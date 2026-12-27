"""Alinha cada vista da folha 2D (ref/<mob>_sheet8.webp) ao render do modelo 3D no mesmo ângulo.

    python tools/register_refs.py [mob ...]      (depois do repaint_mobs.py -- --render)

Lê ref/warp/<mob>_<ang>_model.png, grava ref/warp/<mob>_<ang>.png: cor já no quadro da câmera
do modelo, alfa = confiança (cai onde a pose do desenho não bate com a do modelo).
"""
import sys, pathlib
import numpy as np, cv2
from scipy import ndimage as ni

REF = pathlib.Path(__file__).resolve().parents[1] / "docs/art/mobs_3d/ref"
# ângulo da câmera em volta do modelo (0 = frente, 90 = lado esquerdo dele), célula a célula
CELLS = {"mecawolf": (0, 315, 90, 135, 180, 225, 270, -1), "skeleton_mage": (0, 315, 90, 135, 180, 225, 270, -1),
         "troll": (135, 180, 225, 270, 315, 0, 45, 90)}


def biggest(m):
    lab, n = ni.label(m)
    return lab == 1 + np.argmax(ni.sum(m, lab, range(1, n + 1)))


def feats(rgb, m):
    lab = cv2.cvtColor((rgb * 255).astype(np.uint8), cv2.COLOR_RGB2LAB).astype(np.float32)
    f = np.zeros(rgb.shape[:2] + (4,), np.float32)
    for c, w in enumerate((.8, 1., 1.)):
        v = lab[..., c][m]
        f[..., c] = np.where(m, np.clip((lab[..., c] - v.mean()) / (v.std() + 1e-3), -2.5, 2.5) * w, 0)
    f[..., 3] = m * 3.
    return f


def warp(im, dx, dy):
    h, w = im.shape[:2]
    X, Y = np.meshgrid(np.arange(w, dtype=np.float32), np.arange(h, dtype=np.float32))
    return cv2.remap(im, X + dx, Y + dy, cv2.INTER_CUBIC if min(h, w) > 900 else cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT)


def register(F, M):
    """Deslocamento denso que leva M (desenho) a F (modelo), do grosso ao fino."""
    n = F.shape[0]
    dx = dy = np.zeros((16, 16), np.float32)
    for s, it, sm in ((32, 60, 3.5), (64, 80, 3.0), (128, 100, 3.0), (256, 90, 3.5), (512, 40, 5.0)):
        f, m = (cv2.resize(cv2.GaussianBlur(a, (0, 0), n / s * .7), (s, s), interpolation=cv2.INTER_AREA) for a in (F, M))
        k = s / dx.shape[0]
        dx, dy = cv2.resize(dx, (s, s)) * k, cv2.resize(dy, (s, s)) * k
        for _ in range(it):
            w = warp(m, dx, dy)
            d = f - w
            gy, gx = np.gradient(w, axis=(0, 1))
            fy, fx = np.gradient(f, axis=(0, 1))
            gx, gy = (gx + fx) / 2, (gy + fy) / 2
            q = (gx * gx + gy * gy + .3 * d * d).sum(-1) + 1e-3
            ux, uy = (d * gx).sum(-1) / q, (d * gy).sum(-1) / q
            dx = cv2.GaussianBlur(dx + cv2.GaussianBlur(np.clip(ux, -1, 1), (0, 0), 1.2), (0, 0), sm / 2.2)
            dy = cv2.GaussianBlur(dy + cv2.GaussianBlur(np.clip(uy, -1, 1), (0, 0), 1.2), (0, 0), sm / 2.2)
    k = n / dx.shape[0]
    return cv2.resize(dx, (n, n)) * k, cv2.resize(dy, (n, n)) * k


def run(mob):
    sheet = cv2.cvtColor(cv2.imread(str(REF / f"{mob}_sheet8.webp"), cv2.IMREAD_UNCHANGED), cv2.COLOR_BGRA2RGBA).astype(np.float32) / 255
    if sheet[..., 3].min() > .5:
        sheet[..., 3] = (sheet[..., :3].min(-1) < .93)
    H, W = sheet.shape[0] // 2, sheet.shape[1] // 4
    strip = []
    for i, ang in enumerate(CELLS[mob]):
        if ang < 0:
            continue
        a = sheet[i // 4 * H:(i // 4 + 1) * H, i % 4 * W:(i % 4 + 1) * W]
        model = cv2.cvtColor(cv2.imread(str(REF / f"warp/{mob}_{ang:03d}_model.png"), -1), cv2.COLOR_BGRA2RGBA).astype(np.float32) / 255
        n = model.shape[0]
        mm = model[..., 3] > .5
        rm = biggest(ni.binary_opening(a[..., 3] > .85, iterations=1))
        rm = ni.binary_fill_holes(rm) & (a[..., 3] > .5)
        # cor de dentro para fora: o contorno preto e o fundo nunca entram na pintura
        core = ni.binary_erosion(rm, iterations=3)
        idx = ni.distance_transform_edt(~core, return_distances=False, return_indices=True)
        rgb = a[..., :3][idx[0], idx[1]]
        ys, xs = np.where(rm); my, mx = np.where(mm)
        k = (my.max() - my.min()) / (ys.max() - ys.min())
        kx = np.clip((mx.max() - mx.min()) / (xs.max() - xs.min()), k * .85, k * 1.15)
        A = np.array([[kx, 0, (mx.max() + mx.min()) / 2 - kx * (xs.max() + xs.min()) / 2], [0, k, my.min() - k * ys.min()]], np.float32)
        put = lambda im, fl=cv2.INTER_CUBIC: cv2.warpAffine(im, A, (n, n), flags=fl)
        rgb = np.clip(cv2.warpAffine(rgb, A, (n, n), flags=cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE), 0, 1)
        m2 = put(rm.astype(np.float32), cv2.INTER_LINEAR) > .5
        F, M = feats(model[..., :3], mm), feats(rgb, m2)
        dx, dy = register(F, M)
        out = np.clip(warp(rgb, dx, dy), 0, 1)
        G = feats(out, warp(m2.astype(np.float32), dx, dy) > .5)
        err = np.sqrt((cv2.GaussianBlur(F, (0, 0), 9) - cv2.GaussianBlur(G, (0, 0), 9)) ** 2).sum(-1)
        conf = np.clip((3.0 - err) / 1.4, 0, 1)
        conf = cv2.GaussianBlur(conf.astype(np.float32), (0, 0), 4) * (G[..., 3] > 1)
        res = np.dstack([out, conf])
        cv2.imwrite(str(REF / f"warp/{mob}_{ang:03d}.png"), cv2.cvtColor((res * 255).astype(np.uint8), cv2.COLOR_RGBA2BGRA))
        print(mob, ang, "aproveitado %.0f%%" % (100 * conf[mm].mean()))
        t = np.vstack([model[..., :3] * mm[..., None], out * mm[..., None], out * (mm * (conf > .5))[..., None]])
        strip.append(cv2.resize(t, (300, 900), interpolation=cv2.INTER_AREA))
    cv2.imwrite(str(REF / f"warp/_{mob}.jpg"), cv2.cvtColor((np.hstack(strip) * 255).astype(np.uint8), cv2.COLOR_RGB2BGR))


for m in sys.argv[1:] or CELLS:
    run(m)

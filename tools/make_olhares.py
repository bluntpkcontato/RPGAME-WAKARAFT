"""Recorta os 8 olhares da folha (docs/art/hero_creator/olhares/folha_olhares.webp) em texturas
para shaders/anime_face.gdshader.

Saída em assets/characters/hero/olhares/:
  T_Olhar_NN.png       RGBA: traço e branco dos olhos (nariz fica de fora, é da escultura)
  T_Olhar_NN_mask.png  R = abertura do olho (a íris é desenhada no shader), G = íris da folha, B = sobrancelha

Cada olhar é reescalado para que a distância entre os centros dos olhos seja a da cabeça do
herói (0,10 m) e o ponto médio dos olhos cai em (EYE_MID_X, EYE_MID_Y) da textura.
Uso: python -I tools/make_olhares.py
"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHEET = os.path.join(ROOT, "docs/art/hero_creator/olhares/folha_olhares.webp")
OUT = os.path.join(ROOT, "assets/characters/hero/olhares")
SIZE = 384
EYE_MID = (192.0, 135.0)       # ponto médio dos olhos na textura
SPACING = 185.0                # px entre os centros dos olhos = 0,10 m (1850 px/m)
CELL_W, CELL_H = 384, 512
MANUAL = {6: [(863, 737), (1053, 737)]}   # coordenadas na folha
NOSE_BOTTOM = {6: 172}                     # px abaixo dos olhos onde o nariz da folha termina
NAMES = ["decidido", "carrancudo", "atento", "sereno", "firme", "cicatriz", "arregalado", "lagrima"]


def hull(mask):
    """Casco convexo de uma máscara (preenche a íris que o branco do olho contorna)."""
    from scipy.spatial import ConvexHull, Delaunay
    ys, xs = np.nonzero(mask)
    pts = np.column_stack([xs, ys])
    tri = Delaunay(pts[ConvexHull(pts).vertices])
    yy, xx = np.mgrid[0:mask.shape[0], 0:mask.shape[1]]
    inside = tri.find_simplex(np.column_stack([xx.ravel(), yy.ravel()])) >= 0
    return inside.reshape(mask.shape) | mask


def almond(light, white, iris, outward):
    """Interior do olho: o branco (com a íris dentro) cresce alguns pixels até encostar no cílio."""
    core = ndi.binary_opening(white & (light > 0.62), iterations=1)
    shape = hull(core)
    cols = np.nonzero((iris & ndi.binary_dilation(shape, iterations=6)).any(axis=0))[0]
    room = light >= 0.36          # o traço preto segura o crescimento...
    if len(cols):                 # ...menos onde a íris da folha encosta nele
        middle = int(np.nonzero(shape)[0].mean())
        room[:middle, max(cols.min() - 6, 0):cols.max() + 7] = True
    # Cresce para cima e para os cantos. No olho arregalado o contorno de dentro tem falha e vazaria.
    narrow = np.ptp(np.nonzero(shape)[0]) < 42
    up = np.array([[0, 0, 0], [0, 1, 0], [0, 1, 0]], bool)
    out = np.array([[0, 0, 0], [narrow or outward < 0, 1, narrow or outward > 0], [0, 0, 0]], bool)
    shape = ndi.binary_dilation(shape, up[::-1], iterations=5, mask=room | shape)
    shape = ndi.binary_dilation(shape, out, iterations=9, mask=(light >= 0.36) | shape)
    shape = ndi.binary_closing(ndi.binary_opening(shape, iterations=2), iterations=3)
    return np.clip(ndi.gaussian_filter(shape.astype(np.float32), 1.5) * 1.6 - 0.3, 0.0, 1.0)


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    img = Image.open(SHEET).convert("RGBA")
    bg = Image.new("RGBA", img.size, (255, 255, 255, 255))
    rgb = np.asarray(Image.alpha_composite(bg, img).convert("RGB")).astype(np.float32)
    lum = rgb.mean(axis=2) / 255.0
    for n in range(8):
        col, row = n % 4, n // 4
        x0, y0 = col * CELL_W, row * CELL_H
        cell = rgb[y0:y0 + CELL_H, x0:x0 + CELL_W]
        cl = lum[y0:y0 + CELL_H, x0:x0 + CELL_W]
        ink = cl < 0.55
        ink_h0 = cl < 0.8
        eyes = []
        for it in (0, 2, 4, 6):
            ink_h = ndi.binary_closing(ink_h0, iterations=it) if it else ink_h0
            filled = ndi.binary_fill_holes(ink_h)
            holes = filled & ~ink_h
            lab, count = ndi.label(holes)
            areas = ndi.sum(holes, lab, range(1, count + 1))
            order = np.argsort(areas)[::-1]
            eyes = []
            for k in order:
                cy, cx = ndi.center_of_mass(lab == k + 1)
                if areas[k] > 200 and cy < CELL_H * 0.62:
                    eyes.append((cx, cy, int(k) + 1))
                if len(eyes) == 2:
                    break
            if len(eyes) == 2:
                break
        manual = n in MANUAL
        if manual:      # esclera cinza clara, sem contorno fechado: elipses marcadas à mão
            eyes = [(ex - x0, ey - y0, 0) for ex, ey in MANUAL[n]]
        assert len(eyes) == 2, f"olhar {n + 1}: achei {len(eyes)} olhos"
        eyes.sort()
        (lx, ly, ll), (rx, ry, rl) = eyes
        mx, my = (lx + rx) / 2.0, (ly + ry) / 2.0
        spacing = float(np.hypot(rx - lx, ry - ly))
        # olho inteiro = buraco + íris e contorno colados nele
        eye_full = np.zeros_like(ink)
        yy, xx = np.mgrid[0:CELL_H, 0:CELL_W]
        if manual:
            for ex, ey, _ in eyes:
                eye_full |= (((xx - ex) / 50.0) ** 2 + ((yy - ey) / 27.0) ** 2) < 1.0
        else:
            for k in (ll, rl):
                eye_full |= hull(lab == k)
        iris_dark = ndi.binary_opening(eye_full & (cl < 0.35), iterations=1)
        ilab, icount = ndi.label(iris_dark)
        iris = np.zeros(cl.shape, np.float32)
        radial = np.zeros(cl.shape, np.float32)
        for side_x in (lx, rx):
            best, bd = None, 1e9
            for j in range(1, icount + 1):
                if (ilab == j).sum() < 120:
                    continue
                cy, cx = ndi.center_of_mass(ilab == j)
                if abs(cx - side_x) < bd:
                    best, bd = j, abs(cx - side_x)
            if best is None:
                continue
            comp = ilab == best
            ys, xs = np.nonzero(comp)
            cx, cy = xs.mean(), ys.min()           # a íris continua escondida sob a pálpebra
            dist = np.sqrt(((xx - cx) / 1.0) ** 2 + ((yy - cy) * 1.25) ** 2)
            dist /= max(dist[comp].max(), 1.0)
            iris[comp] = 1.0
            radial[comp] = np.clip(dist[comp], 0, 1)
        # sobrancelha: traços escuros soltos acima dos olhos
        top_of_eyes = np.nonzero(eye_full)[0].min()
        dark = ndi.binary_opening(cl < 0.22, iterations=3)
        blab, bcount = ndi.label(dark)
        core = np.zeros_like(ink)
        for j in range(1, bcount + 1):
            ys, xs = np.nonzero(blab == j)
            if len(ys) > 1500 and ys.mean() < top_of_eyes - 10 and (ys.max() - ys.min()) < 80:
                core |= blab == j
        brow = ndi.binary_dilation(core, iterations=3) & (cl < 0.6)

        # alfa: traço escuro opaco, sombras cinza translúcidas, branco do olho opaco
        alpha = np.clip((0.93 - cl) / 0.55, 0.0, 1.0)
        alpha = np.where(eye_full, 1.0, alpha)
        # nariz é da escultura: apaga o retângulo entre os olhos e a boca
        nose = (np.abs(xx - mx) < spacing * 0.42) & (yy > my + 35) & (yy < my + NOSE_BOTTOM.get(n, 135))
        alpha = np.where(nose, 0.0, alpha)
        # cor desembaçada: tira o branco do fundo do traço translúcido
        a3 = np.maximum(alpha, 0.05)[..., None]
        color = np.clip((cell - 255.0 * (1.0 - a3)) / a3, 0, 255)
        color = np.where(eye_full[..., None], cell, color)
        rgba = np.dstack([color, alpha * 255.0]).astype(np.uint8)
        # abertura do olho sem buracos nem degraus
        opening = np.zeros(cl.shape, np.float32)
        for side_x, side_y in ((lx, ly), (rx, ry)):
            opening = np.maximum(opening, almond(cl, eye_full & (np.abs(xx - side_x) < spacing * 0.36), iris > 0, -1 if side_x < mx else 1))
        mask = np.dstack([opening * 255, iris * 255, brow * 255.0]).astype(np.uint8)

        s = SPACING / spacing
        # mapeia pixel de saída (u,v) -> origem: src = mid + (out - EYE_MID)/s
        coeff = (1 / s, 0, mx - EYE_MID[0] / s, 0, 1 / s, my - EYE_MID[1] / s)
        o = Image.fromarray(rgba, "RGBA").transform((SIZE, SIZE), Image.AFFINE, coeff, Image.BICUBIC)
        m = Image.fromarray(mask, "RGB").transform((SIZE, SIZE), Image.AFFINE, coeff, Image.BILINEAR)
        o.save(os.path.join(OUT, f"T_Olhar_{n + 1:02d}.png"))
        m.save(os.path.join(OUT, f"T_Olhar_{n + 1:02d}_mask.png"))
        print(n + 1, NAMES[n], "espaçamento", round(spacing, 1), "iris px", int(iris.sum()), "brow px", int(brow.sum()))


if __name__ == "__main__":
    main()

"""Pintura do Urso Polar (fase do gelo), usando a malha e as vistas do urso do Druida.

    python tools/frost_polar_bear_paint.py

Lê docs/art/creatures/druida/bear_limpo.glb e docs/art/creatures/novos/vistas/urso_*.png,
projeta a anatomia original (pelagem, garras, focinho, orelhas) para o UV do urso e converte
para uma paleta fiel de urso polar (Ursus maritimus):
  - Pelo branco-marfim cremoso no dorso/flancos com sombras azul-gelo suaves nas dobras e patas;
  - Focinho preto-carvão, lábios escuros e garras escuras e grossas para agarrar gelo;
  - Olhos escuros e expressivos com brilho âmbar-gelo e pálpebra marcada (olhar predador).

Grava docs/art/mobs_3d/frost/polar_bear_basecolor.png (usada por tools/blender/frost_polar_bear.py).
"""
import json, pathlib, struct
import numpy as np
from PIL import Image
from scipy import ndimage as nd

ROOT = pathlib.Path(__file__).resolve().parents[1]
BEAR_GLB = ROOT / "docs/art/creatures/druida/bear_limpo.glb"
VIEWS = ROOT / "docs/art/creatures/novos/vistas"
OUT = ROOT / "docs/art/mobs_3d/frost/polar_bear_basecolor.png"
SIZE = 1024

# Rampa de pelagem de urso polar real (branco-creme quente no sol, azul-gelo nas sombras)
FUR_RAMP = [
    (0.00, "#5e748d"),
    (0.18, "#8fa8c2"),
    (0.38, "#c2d4e6"),
    (0.60, "#e5eef5"),
    (0.82, "#f7f8f4"),
    (1.00, "#fffdf7"),
]


def glb(path):
    b = path.read_bytes()
    n = struct.unpack("<I", b[12:16])[0]
    j, blob = json.loads(b[20:20 + n]), b[28 + n:]

    def acc(i):
        a = j["accessors"][i]
        v = j["bufferViews"][a["bufferView"]]
        t = {5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1"}[a["componentType"]]
        c = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        o = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(blob, t, a["count"] * c, o).reshape(-1, c) if c > 1 else np.frombuffer(blob, t, a["count"], o)

    p = max((q for m in j["meshes"] for q in m["primitives"]), key=lambda q: j["accessors"][q["indices"]]["count"])
    at = p["attributes"]
    to_z = lambda v: np.stack([v[:, 0], -v[:, 2], v[:, 1]], 1).astype(float)
    return to_z(acc(at["POSITION"])), to_z(acc(at["NORMAL"])), acc(at["TEXCOORD_0"]).astype(float), acc(p["indices"]).reshape(-1, 3).astype(int)


def raster(pts, tris, size, vals):
    out, hit = np.zeros((size, size, vals.shape[1])), np.zeros((size, size), bool)
    for t in tris:
        a, b, c = pts[t]
        x0, x1 = max(int(min(a[0], b[0], c[0])), 0), min(int(max(a[0], b[0], c[0])) + 2, size)
        y0, y1 = max(int(min(a[1], b[1], c[1])), 0), min(int(max(a[1], b[1], c[1])) + 2, size)
        d = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(d) < 1e-9 or x1 <= x0 or y1 <= y0:
            continue
        X, Y = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
        w1 = ((X - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (Y - a[1])) / d
        w2 = ((b[0] - a[0]) * (Y - a[1]) - (X - a[0]) * (b[1] - a[1])) / d
        m = (w1 >= -0.02) & (w2 >= -0.02) & (w1 + w2 <= 1.02)
        if m.any():
            v = vals[t[0]] * (1 - w1 - w2)[..., None] + vals[t[1]] * w1[..., None] + vals[t[2]] * w2[..., None]
            out[y0:y1, x0:x1][m] = v[m]
            hit[y0:y1, x0:x1] |= m
    return out, hit


def depth(uv, near, tris, size=420):
    lo, hi = uv.min(0), uv.max(0)
    k = (size - 4) / (hi - lo).max()
    p = (uv - lo) * k + 2
    z = np.full((size, size), -1e9)
    for t in tris:
        a, b, c = p[t]
        x0, x1 = int(min(a[0], b[0], c[0])), int(max(a[0], b[0], c[0])) + 2
        y0, y1 = int(min(a[1], b[1], c[1])), int(max(a[1], b[1], c[1])) + 2
        z[y0:y1, x0:x1] = np.maximum(z[y0:y1, x0:x1], near[t].min())
    return lambda q: z[np.clip(((q[:, 1] - lo[1]) * k + 2).astype(int), 0, size - 1),
                       np.clip(((q[:, 0] - lo[0]) * k + 2).astype(int), 0, size - 1)]


def view(kind):
    im = Image.open(VIEWS / f"urso_{kind}.png").convert("RGBA")
    a = np.asarray(im).astype(float)
    solid = nd.binary_erosion(a[..., 3] > 200, iterations=4)
    y, x = np.where(a[..., 3] > 120)
    box = (x.min(), y.min(), x.max(), y.max())
    i = nd.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    return a[..., :3][i[0], i[1]] / 255.0, box


def ramp(x, stops):
    k = np.array([r[0] for r in stops])
    c = np.array([[int(h[i:i + 2], 16) / 255.0 for i in (1, 3, 5)] for _, h in stops])
    return np.stack([np.interp(x, k, c[:, i]) for i in range(3)], -1)


def sm(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def main():
    OUT.parent.mkdir(parents=True, exist_ok=True)
    P, N, UV, T = glb(BEAR_GLB)
    G, hit = raster(UV * SIZE, T, SIZE, np.concatenate([P, N], 1))
    p, n = G[hit][:, :3], G[hit][:, 3:]
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9

    # Projeta as 4 vistas originais do urso (frente, costas, dois lados)
    rgb, tot = np.zeros((len(p), 3)), np.zeros(len(p))
    kinds = [
        ("frente", (0, -1, 0), lambda q: q[:, [0, 2]]),
        ("costas", (0, 1, 0), lambda q: q[:, [0, 2]] * (-1, 1)),
        ("lado", (1, 0, 0), lambda q: q[:, [1, 2]]),
        ("lado", (-1, 0, 0), lambda q: q[:, [1, 2]]),
    ]
    for kind, d, to in kinds:
        d = np.array(d, float)
        im, box = view(kind)
        q, qv = to(p), to(P)
        lo, hi = qv.min(0), qv.max(0)
        x = box[0] + (q[:, 0] - lo[0]) / (hi[0] - lo[0]) * (box[2] - box[0])
        y = box[3] - (q[:, 1] - lo[1]) / (hi[1] - lo[1]) * (box[3] - box[1])
        col = np.stack([nd.map_coordinates(im[..., c], [y, x], order=1, mode="nearest") for c in range(3)], -1)
        face = np.clip(n @ d, 0.0, 1.0) ** 3 + (0.012 if kind == "lado" else 0.0005)
        seen = p @ d > depth(qv, P @ d, T)(q) - 0.10
        w = face * np.where(seen, 1.0, 0.02)
        rgb += col * w[:, None]
        tot += w
    rgb /= tot[:, None]

    # Analisa a imagem projetada (tons de marrom -> pelagem branca; áreas muito escuras nas patas/focinho -> garras/nariz)
    lum = rgb @ np.array([0.30, 0.59, 0.11])
    sat = (rgb.max(-1) - rgb.min(-1)) / np.maximum(rgb.max(-1), 1e-5)
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    ax = np.abs(x)
    H = P[:, 2].max()

    # Pelagem base de urso polar: normaliza a claridade do pelo marrom para a rampa de neve/marfim
    coat_v = np.interp(lum, np.percentile(lum, [4, 48, 96]), [0.18, 0.62, 0.96])
    # Oclusão suave por altura e normal (dorso mais claro/creme, barriga e parte interna das patas azul-gelo)
    up_shade = np.interp(n[:, 2], [-1.0, 0.0, 1.0], [0.68, 0.92, 1.05])
    height_shade = np.interp(z / H, [0.0, 0.28, 0.65, 1.0], [0.76, 0.90, 0.99, 1.04])
    # Manchas sutis de pelo mais claro no peito e ombros + tom azulado sutil nas patas
    chest_bright = sm(-0.90, -0.35, y) * (1.0 - sm(0.28, 0.55, ax)) * sm(0.35, 0.95, z) * 0.10
    tone = np.clip(coat_v * up_shade * height_shade + chest_bright, 0.0, 1.0)
    col = ramp(tone, FUR_RAMP)

    # Leve toque creme quente nos flancos e dorso (ursos polares têm subtom creme sob a luz)
    warm_mask = sm(0.35, 0.85, n[:, 2]) * sm(0.45, 0.85, z / H)
    col = col * (1.0 - 0.08 * warm_mask[:, None]) + np.array([1.0, 0.975, 0.92]) * (0.08 * warm_mask[:, None])

    # Nariz preto-carvão bem definido na ponta do focinho (y mais negativo, z ~1.18..1.28)
    y_min = P[:, 1].min()
    nose_d = np.sqrt((ax / 0.085) ** 2 + ((y - (y_min + 0.035)) / 0.085) ** 2 + ((z - 1.21) / 0.075) ** 2)
    nose_mask = 1.0 - sm(0.75, 1.15, nose_d)
    # Também preserva pixels realmente pretos/cinza-escuros na área da boca/lábio
    lip_zone = (y < y_min + 0.24) & (ax < 0.16) & (z > 1.02) & (z < 1.24)
    lip_mask = lip_zone.astype(float) * (1.0 - sm(0.14, 0.24, lum)) * (1.0 - sm(0.25, 0.45, sat))
    dark_nose = np.maximum(nose_mask, lip_mask * 0.85)
    nose_col = np.array([0.09, 0.10, 0.13]) + np.array([0.06, 0.07, 0.09]) * np.clip(n[:, 2], 0, 1)[:, None]
    col = col * (1.0 - dark_nose[:, None]) + nose_col * dark_nose[:, None]

    # Interior das orelhas levemente rosado/acinzentado escuro
    ear_zone = (ax > 0.14) & (ax < 0.34) & (y > -1.10) & (y < -0.78) & (z > 1.42) & (n[:, 1] < -0.25)
    ear_mask = ear_zone.astype(float) * (1.0 - sm(0.20, 0.45, lum)) * 0.55
    col = col * (1.0 - ear_mask[:, None]) + np.array([0.48, 0.50, 0.58]) * ear_mask[:, None]

    # Garras escuras e firmes (perto do chão, na frente das patas, onde a imagem original é escura/neutra)
    claw_zone = (z < 0.18) & (lum < 0.24) & (sat < 0.30)
    claw_mask = claw_zone.astype(float) * (1.0 - sm(0.12, 0.24, lum))
    claw_col = np.array([0.14, 0.16, 0.20])
    col = col * (1.0 - claw_mask[:, None]) + claw_col * claw_mask[:, None]

    # Olhos predadores: contorno escuro (pálpebra), íris azul-gelo brilhante + pupila preta + brilho branco
    c_eye, r_eye = np.array([0.115, -1.075, 1.335]), 0.031
    q = np.stack([ax, y, z], 1) - c_eye
    along = q[:, 1] * 0.6 + q[:, 0] * 0.8
    deep = q[:, 1] * 0.8 - q[:, 0] * 0.6
    up = q[:, 2] - along * 0.26
    e = np.sqrt((along / 1.48) ** 2 + (up / 0.78) ** 2 + (deep * 0.3) ** 2) / r_eye
    rim = 1.0 - sm(1.25, 1.75, e)
    iris = 1.0 - sm(0.75, 1.05, e)
    pupil = 1.0 - sm(0.32, 0.52, e)
    spec = 1.0 - sm(0.22, 0.42, np.sqrt(((along - 0.010) / 0.014) ** 2 + ((up - 0.008) / 0.012) ** 2 + (deep * 0.3) ** 2) / r_eye)
    col = col * (1.0 - rim[:, None]) + np.array([0.09, 0.11, 0.15]) * rim[:, None]
    col = col * (1.0 - iris[:, None]) + np.array([0.36, 0.78, 0.96]) * iris[:, None]
    col = col * (1.0 - pupil[:, None]) + np.array([0.04, 0.06, 0.10]) * pupil[:, None]
    col = col * (1.0 - spec[:, None]) + np.array([0.98, 1.0, 1.0]) * spec[:, None]

    # Grava PNG preenchendo margens do UV para evitar costura no mipmap
    out = np.zeros((SIZE, SIZE, 3))
    out[hit] = np.clip(col, 0.0, 1.0)
    idx = nd.distance_transform_edt(~hit, return_distances=False, return_indices=True)
    out = out[idx[0], idx[1]]
    Image.fromarray((out * 255.0).round().astype("uint8")).save(OUT)
    print(f"## OK {OUT} ({len(p)} px pintados)")


if __name__ == "__main__":
    main()

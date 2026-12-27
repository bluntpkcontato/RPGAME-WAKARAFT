"""Formas do Druida, passo 2: pintura espiritual. Projeta as vistas do model sheet na malha (com
teste do que está na frente), passa para tons de jade e grava o brilho no canal alfa.
    python tools/druid_paint.py [tiger bear eagle dolphin]
Sai assets/druid/<forma>_paint.png (RGB = cor, A = quanto acende)."""
import json, pathlib, struct, sys, io
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as nd

ROOT = pathlib.Path(__file__).resolve().parents[1]
DIR, VIEWS = ROOT / "docs/art/creatures/druida", ROOT / "docs/art/creatures/novos/vistas"
SIZE = 1024
SHEET = {"bear": "urso", "eagle": "aguia", "dolphin": "golfinho"}
RAMP = [(0., "#041a18"), (.22, "#0a4236"), (.45, "#1b8261"), (.68, "#4fcf94"), (.86, "#a8f5c6"), (1., "#effff2")]
# olhos: (x, y, z) do lado esquerdo, raio, inclinação; marcas: espirais (y, z, raio, voltas, sentido)
SPEC = {
    "bear": dict(eye=((.115, -1.075, 1.335), .030), spirals=[(-.30, 1.12, .23, 2.0, 1), (.80, 1.05, .22, 1.9, -1)],
                 lines=[[(-.05, 1.50), (.25, 1.36), (.55, 1.32), (.78, 1.36)], [(-.35, .80), (-.42, .60), (-.36, .40)], [(.92, .72), (1.02, .52), (1.10, .34)]]),
    "tiger": dict(eye=None, spirals=[], lines=[]),
    "eagle": dict(eye=((.085, -.60, 1.92), .025), spirals=[], lines=[]),
    "dolphin": dict(eye=((.235, -1.10, .575), .034), spirals=[(-.42, .66, .15, 1.8, 1)],
                    lines=[[(-.25, .62), (.10, .66), (.45, .58), (.95, .50)], [(-.20, .52), (.15, .55), (.50, .50)]]),
}


def glb(path):
    b = path.read_bytes(); n = struct.unpack("<I", b[12:16])[0]
    j, blob = json.loads(b[20:20 + n]), b[28 + n:]
    def acc(i):
        a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]
        t = {5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1"}[a["componentType"]]; c = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        o = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(blob, t, a["count"] * c, o).reshape(-1, c) if c > 1 else np.frombuffer(blob, t, a["count"], o)
    p = max((q for m in j["meshes"] for q in m["primitives"]), key=lambda q: j["accessors"][q["indices"]]["count"])
    at = p["attributes"]; z = lambda v: np.stack([v[:, 0], -v[:, 2], v[:, 1]], 1).astype(float)   # glTF -> Z para cima
    img = None
    if j.get("images"):
        v = j["bufferViews"][j["images"][0]["bufferView"]]
        img = Image.open(io.BytesIO(blob[v.get("byteOffset", 0):][:v["byteLength"]])).convert("RGB")
    return z(acc(at["POSITION"])), z(acc(at["NORMAL"])), acc(at["TEXCOORD_0"]).astype(float), acc(p["indices"]).reshape(-1, 3).astype(int), img


def raster(pts, tris, size, vals):
    """Desenha triângulos em pts (px) interpolando vals; devolve (mapa, máscara)."""
    out, hit = np.zeros((size, size, vals.shape[1])), np.zeros((size, size), bool)
    for t in tris:
        a, b, c = pts[t]
        x0, x1 = max(int(min(a[0], b[0], c[0])), 0), min(int(max(a[0], b[0], c[0])) + 2, size)
        y0, y1 = max(int(min(a[1], b[1], c[1])), 0), min(int(max(a[1], b[1], c[1])) + 2, size)
        d = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(d) < 1e-9 or x1 <= x0 or y1 <= y0: continue
        X, Y = np.meshgrid(np.arange(x0, x1) + .5, np.arange(y0, y1) + .5)
        w1 = ((X - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (Y - a[1])) / d
        w2 = ((b[0] - a[0]) * (Y - a[1]) - (X - a[0]) * (b[1] - a[1])) / d
        m = (w1 >= -.02) & (w2 >= -.02) & (w1 + w2 <= 1.02)
        if m.any():
            v = vals[t[0]] * (1 - w1 - w2)[..., None] + vals[t[1]] * w1[..., None] + vals[t[2]] * w2[..., None]
            out[y0:y1, x0:x1][m] = v[m]; hit[y0:y1, x0:x1] |= m
    return out, hit


def depth(uv, near, tris, size=420):
    lo, hi = uv.min(0), uv.max(0); k = (size - 4) / (hi - lo).max(); p = (uv - lo) * k + 2
    z = np.full((size, size), -1e9)
    for t in tris:
        a, b, c = p[t]; x0, x1 = int(min(a[0], b[0], c[0])), int(max(a[0], b[0], c[0])) + 2; y0, y1 = int(min(a[1], b[1], c[1])), int(max(a[1], b[1], c[1])) + 2
        z[y0:y1, x0:x1] = np.maximum(z[y0:y1, x0:x1], near[t].min())
    return lambda q: z[np.clip(((q[:, 1] - lo[1]) * k + 2).astype(int), 0, size - 1), np.clip(((q[:, 0] - lo[0]) * k + 2).astype(int), 0, size - 1)]


def view(name, kind):
    im = Image.open(VIEWS / f"{SHEET[name]}_{kind}.png").convert("RGBA"); a = np.asarray(im).astype(float)
    solid = nd.binary_erosion(a[..., 3] > 200, iterations=4)          # fora do contorno preto
    y, x = np.where(a[..., 3] > 120); box = (x.min(), y.min(), x.max(), y.max())
    i = nd.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    return a[..., :3][i[0], i[1]] / 255, box


def ramp(l):
    k = np.array([r[0] for r in RAMP]); c = np.array([[int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)] for _, h in RAMP])
    return np.stack([np.interp(l, k, c[:, i]) for i in range(3)], -1)


def marks(spec, y, z):
    """Desenha espirais e linhas na vista de lado e devolve a máscara em cada ponto."""
    K, O = 420, np.array([1.7, .1]); im = Image.new("L", (int(3.4 * K), int(2.4 * K)), 0); d = ImageDraw.Draw(im)
    px = lambda a, b: ((a + O[0]) * K, (b + O[1]) * K)
    for cy, cz, r, turns, s in spec["spirals"]:
        n = 160
        for i in range(n):
            t = i / n; ang = s * turns * 2 * np.pi * t + 1.2; q = r * (.10 + .90 * t); w = K * .013 * (.6 + .9 * np.sin(np.pi * min(1, t * 1.05)))
            X, Y = px(cy + q * np.cos(ang), cz + q * np.sin(ang)); d.ellipse((X - w, Y - w, X + w, Y + w), fill=255)
    for line in spec["lines"]:
        q = np.array(line); s = np.linspace(0, len(q) - 1, 120)
        from scipy.interpolate import make_interp_spline
        c = make_interp_spline(np.arange(len(q)), q, k=min(3, len(q) - 1))(s)
        for i, (a, b) in enumerate(c):
            w = K * .013 * (.25 + 1.1 * np.sin(np.pi * i / 119)); X, Y = px(a, b); d.ellipse((X - w, Y - w, X + w, Y + w), fill=255)
    m = np.asarray(im.filter(ImageFilter.GaussianBlur(1.6))) / 255.
    return nd.map_coordinates(m, [(z + O[1]) * K, (y + O[0]) * K], order=1)


def main(name):
    spec = SPEC[name]
    P, N, UV, T, img = glb(ROOT / "assets/enemies/models/tiger.glb" if name == "tiger" else DIR / f"{name}_limpo.glb")
    size = SIZE
    G, hit = raster(UV * size, T, size, np.concatenate([P, N], 1))
    p, n = G[hit][:, :3], G[hit][:, 3:]; n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9
    if name == "tiger":
        src = np.asarray(img.resize((size, size), Image.LANCZOS)).astype(float) / 255; rgb = src[hit]
    else:
        rgb, tot = np.zeros((len(p), 3)), np.zeros(len(p))
        kinds = [("frente", (0, -1, 0), lambda q: q[:, [0, 2]]), ("costas", (0, 1, 0), lambda q: q[:, [0, 2]] * (-1, 1))]
        if name == "dolphin": kinds.pop()          # as costas da folha mostram a cauda caída; o lado cobre
        if name != "eagle":
            kinds += [("lado", (1, 0, 0), lambda q: q[:, [1, 2]]), ("lado", (-1, 0, 0), lambda q: q[:, [1, 2]])]
        for kind, d, to in kinds:
            d = np.array(d, float); im, box = view(name, kind); q, qv = to(p), to(P); lo, hi = qv.min(0), qv.max(0)
            if kind != "lado" and name == "dolphin": pw = 7
            else: pw = 3
            x = box[0] + (q[:, 0] - lo[0]) / (hi[0] - lo[0]) * (box[2] - box[0]); y = box[3] - (q[:, 1] - lo[1]) / (hi[1] - lo[1]) * (box[3] - box[1])
            col = np.stack([nd.map_coordinates(im[..., c], [y, x], order=1, mode="nearest") for c in range(3)], -1)
            face = np.clip(n @ d, 0, 1) ** pw + (.012 if kind == "lado" or name == "eagle" else .0004)
            seen = p @ d > depth(qv, P @ d, T)(q) - .10
            w = face * np.where(seen, 1, .02); rgb += col * w[:, None]; tot += w
        rgb /= tot[:, None]
    lum = rgb @ (.30, .59, .11); warm = rgb[:, 0] - rgb[:, 2]
    y, z, x = p[:, 1], p[:, 2], p[:, 0]
    if name == "tiger":       # as listras escuras viram luz
        a = np.interp(lum, [np.percentile(lum, 3), np.percentile(lum, 97)], [0, 1]); stripe = 1 - np.clip((a - .16) / .20, 0, 1)
        body = .20 + .42 * a; glow = stripe * (z > .12); tone = body * (1 - glow) + .88 * glow; glow *= .85
    else:
        a = np.interp(lum, np.percentile(lum, [2, 50, 99]), [.10, .40, .86]); tone = a; glow = np.clip((a - .66) / .2, 0, 1) * .32
        side = np.clip((np.abs(n[:, 0]) - .30) / .25, 0, 1)
        mk = marks(spec, y, z) * side
        tone = tone * (1 - mk) + .92 * mk; glow = np.maximum(glow, mk)
    if name == "eagle":       # cabeça dourada e faixa das asas acendem; pontas das penas também
        tip = np.clip((np.abs(x) - 1.45) / .4, 0, 1); glow = np.maximum(glow, tip * .75); tone = np.maximum(tone, tip * .80)
    if spec["eye"]:
        c, r = np.array(spec["eye"][0]), spec["eye"][1]; q = np.stack([np.abs(x), y, z], 1) - c
        along = q[:, 1] * .6 + q[:, 0] * .8; deep = q[:, 1] * .8 - q[:, 0] * .6; up = q[:, 2] - along * .30   # sobe para fora: olhar bravo
        e = np.sqrt((along / 1.55) ** 2 + (up / .72) ** 2 + (deep * .3) ** 2) / r
        rim = np.clip((1.9 - e) / .35, 0, 1); core = np.clip((1.0 - e) / .25, 0, 1)
        tone = tone * (1 - rim) + .02 * rim; glow *= 1 - rim; tone = tone * (1 - core) + 1. * core; glow = np.maximum(glow, core)
    tone = tone * np.interp(z / P[:, 2].max(), [0, .35, 1], [.80, .95, 1.06])
    out = np.zeros((size, size, 4)); out[hit] = np.concatenate([ramp(np.clip(tone, 0, 1)), np.clip(glow, 0, 1)[:, None]], 1)
    i = nd.distance_transform_edt(~hit, return_distances=False, return_indices=True); out = out[i[0], i[1]]
    Image.fromarray((np.clip(out, 0, 1) * 255).astype("uint8")).save(ROOT / f"assets/druid/{name}_paint.png")
    print("OK", name, len(p), "pontos")


for f in sys.argv[1:] or SPEC: main(f)

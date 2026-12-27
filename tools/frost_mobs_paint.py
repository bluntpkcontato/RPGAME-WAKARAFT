"""Pintura dos mobs de gelo, a partir dos mobs que já existem.

    python tools/frost_mobs_paint.py
    blender -b -P tools/blender/frost_sabertooth.py      # depois: dentes e exportação do tigre

Gosma, lobo e dragão: troca só as cores dentro do GLB, sem mexer em malha, ossos ou animação.
Tigre: grava a pintura bege em docs/art/mobs_3d/frost/, que o script do Blender usa.
Se o mob de origem mudar, é só rodar de novo.
"""
import io, json, pathlib, struct
import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[1]
MODELS = ROOT / "assets/enemies/models"
FROST = ROOT / "docs/art/mobs_3d/frost"
IVORY = (640, 368, 64)          # canto (x, y) e lado do quadrado de marfim: área do javali, livre no tigre


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def to_hsv(rgb):
    hi, lo = rgb.max(-1), rgb.min(-1)
    d = np.maximum(hi - lo, 1e-6)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    h = np.where(hi == r, (g - b) / d % 6, np.where(hi == g, (b - r) / d + 2, (r - g) / d + 4)) * 60
    return np.where(hi - lo < 1e-4, 0, h), (hi - lo) / np.maximum(hi, 1e-6), hi


def ramp(x, stops):
    """Cor pela claridade: [(claridade, '#cor'), ...]."""
    at = [s[0] for s in stops]
    cols = np.array([[int(s[1][i:i + 2], 16) / 255 for i in (1, 3, 5)] for s in stops])
    return np.stack([np.interp(x, at, cols[:, i]) for i in range(3)], -1)


def mix(a, b, k):
    return a + (b - a) * k[..., None]


def slime(c):
    """Verde vira azul-gelo; olhos e boca ficam."""
    h, s, v = to_hsv(c)
    green = step(34, 50, h) * (1 - step(170, 190, h)) * step(.12, .3, s)
    return mix(c, ramp(v, [(0, "#0b2348"), (.35, "#1a5aa8"), (.65, "#2b8ce0"), (.88, "#58bcf6"), (1, "#b4ecff")]), green)


def wolf(c):
    """Pelo branco com sombra azulada; focinho e olhos escuros continuam escuros."""
    v = c @ np.array([.3, .55, .15])
    return ramp(v, [(0, "#1d2230"), (.10, "#454f66"), (.22, "#8d9cb8"), (.40, "#c3d0e2"), (.62, "#e9f0f8"), (1, "#ffffff")])


def tiger(c):
    """Laranja vira bege, listra preta vira castanho apagado; olhos amarelos e nariz ficam."""
    h, s, v = to_hsv(c)
    fur = step(12, 20, h) * (1 - step(41, 46, h)) * step(.35, .6, s) * step(.25, .4, v)
    out = mix(c, ramp(v, [(0, "#4a3a2c"), (.35, "#8f7860"), (.6, "#c2a988"), (.85, "#dcc8a8"), (1, "#f0e2c8")]), fur)
    dark = (1 - step(.16, .42, v)) * (1 - fur)
    out = mix(out, ramp(v, [(0, "#4a3b30"), (.2, "#6d5948"), (.42, "#94806a")]), dark * .8)
    pale = (1 - step(.15, .3, s)) * step(.4, .6, v)
    return mix(out, np.clip(out * np.array([1.12, 1.10, 1.06]) + .04, 0, 1), pale)


def dragon(c):
    """Escama vermelha vira azul, membrana laranja vira ciano claro, chifre e placa viram gelo."""
    h, s, v = to_hsv(c)
    h = np.where(h > 300, h - 360, h)
    scale = ramp(v, [(0, "#0e2c58"), (.2, "#2266a8"), (.36, "#4aa2de"), (.52, "#8ed2f4"), (1, "#e4f8ff")])
    skin = ramp(v, [(0, "#1c5288"), (.4, "#5cb0e0"), (.7, "#b0e6fa"), (1, "#f0fdff")])
    horn = ramp(v, [(0, "#24405c"), (.3, "#6d98b8"), (.6, "#c4e4f2"), (1, "#ffffff")])
    out = mix(scale, skin, step(8, 20, h) * step(.45, .65, v))
    return mix(out, horn, step(28, 42, h))


def read(mob):
    raw = (MODELS / f"{mob}.glb").read_bytes()
    n = struct.unpack("<I", raw[12:16])[0]
    return json.loads(raw[20:20 + n]), bytearray(raw[28 + n:])


def write(name, js, body):
    text = json.dumps(js, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    body = bytes(body) + b"\0" * (-len(body) % 4)
    js_len, total = len(text), 28 + len(text) + len(body)
    out = struct.pack("<4sII", b"glTF", 2, total) + struct.pack("<I4s", js_len, b"JSON") + text + struct.pack("<I4s", len(body), b"BIN\0") + body
    (MODELS / f"{name}.glb").write_bytes(out)
    print("OK", name, total)


def vertex_paint(mob, name, fn):
    js, body = read(mob)
    for mesh in js["meshes"]:
        for prim in mesh["primitives"]:
            acc = js["accessors"][prim["attributes"]["COLOR_0"]]
            view = js["bufferViews"][acc["bufferView"]]
            kind, top = {5126: ("<f4", 1.), 5123: ("<u2", 65535.), 5121: ("u1", 255.)}[acc["componentType"]]
            wide = 4 if acc["type"] == "VEC4" else 3
            assert view.get("byteStride", 0) in (0, np.dtype(kind).itemsize * wide)
            at = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
            data = np.frombuffer(body, kind, acc["count"] * wide, at).reshape(-1, wide).copy()
            rgb = np.clip(fn(np.clip(data[:, :3] / top, 0, 1).astype(float)), 0, 1)
            data[:, :3] = np.round(rgb * top) if top > 1 else rgb
            body[at:at + data.nbytes] = data.tobytes()
    write(name, js, body)


def picture(js, body):
    img = next(i for i in js["images"] if "basecolor" in i["name"])
    view = js["bufferViews"][img["bufferView"]]
    at = view.get("byteOffset", 0)
    return img, Image.open(io.BytesIO(bytes(body[at:at + view["byteLength"]]))).convert("RGB")


def repaint(im, fn):
    return Image.fromarray((np.clip(fn(np.asarray(im) / 255.), 0, 1) * 255).round().astype("u1"))


def main():
    FROST.mkdir(parents=True, exist_ok=True)
    vertex_paint("slime", "frost_slime", slime)
    vertex_paint("wolf", "frost_wolf", wolf)

    js, body = read("red_dragon")
    img, im = picture(js, body)
    buf = io.BytesIO()
    repaint(im, dragon).save(buf, "JPEG", quality=95)
    body += b"\0" * (-len(body) % 4)
    js["bufferViews"].append({"buffer": 0, "byteOffset": len(body), "byteLength": buf.tell()})
    img.update(bufferView=len(js["bufferViews"]) - 1, name="basecolor")
    body += buf.getvalue()
    js["buffers"][0]["byteLength"] = len(body)
    write("frost_dragon", js, body)

    js, body = read("tiger")
    coat = np.asarray(repaint(picture(js, body)[1], tiger)).copy()
    x, y, side = IVORY
    fade = np.linspace(0, 1, side)[:, None] * np.ones((1, side))
    coat[y:y + side, x:x + side] = ramp(fade, [(0, "#c9ae7c"), (.25, "#efe2bf"), (1, "#fffaf0")]) * 255
    Image.fromarray(coat).save(FROST / "sabertooth_basecolor.png")
    print("OK pintura do dente de sabre")


if __name__ == "__main__":
    main()

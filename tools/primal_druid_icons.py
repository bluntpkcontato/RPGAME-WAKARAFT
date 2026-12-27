"""Gera os 29 ícones 192x192 das Feras Primais do Druida em assets/ui/skills/druid_*.png
usando o mesmo estilo visual de tools/druid_icons.py e os recortes limpos das 4 criaturas."""
import math, pathlib, random
from PIL import Image, ImageDraw, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parents[1]
PREP = pathlib.Path(r"c:/Users/blunt/OneDrive/Documentos/RPGAME/druid_forms_3d_prep")
OUT = ROOT / "assets/ui/skills"
OUT.mkdir(parents=True, exist_ok=True)

N = 768
CYAN = (56, 232, 255)
AQUA = (44, 214, 218)
PALE = (225, 252, 255)
JADE = (72, 240, 168)
STONE = (128, 150, 164)
MOSS = (118, 210, 96)

VIEWS = {
    "gorilla": PREP / "gorila/gorila_front.png",
    "elephant": PREP / "elefante/elefante_front.png",
    "elephant_side": PREP / "elefante/elefante_left.png",
    "griffin": PREP / "grifo/grifo_front.png",
    "griffin_side": PREP / "grifo/grifo_left.png",
    "shark": PREP / "tubarao/tubarao_3_4.png",
    "shark_front": PREP / "tubarao/tubarao_front.png",
}


def back(tint):
    small = Image.new("RGB", (96, 96))
    p = small.load()
    for y in range(96):
        for x in range(96):
            d = min(1.0, math.hypot(x - 48, y - 48) / 62.0)
            k = (1.0 - d) ** 1.3
            p[x, y] = tuple(int(7 + c * 0.42 * k) for c in tint)
    return small.resize((N, N), Image.Resampling.BICUBIC).convert("RGBA")


def L():
    l = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    return l, ImageDraw.Draw(l)


def glow(im, layer, blur=22, power=1.5):
    a = layer.filter(ImageFilter.GaussianBlur(blur))
    a.putalpha(a.getchannel("A").point(lambda v: min(255, int(v * power))))
    im.alpha_composite(a)
    im.alpha_composite(layer)


def load_sprite(key, crop_top=1.0):
    im = Image.open(VIEWS[key]).convert("RGBA")
    # If shark 3_4 has pure white background, make white transparent cleanly
    if key == "shark":
        px = im.load()
        w, h = im.size
        for y in range(h):
            for x in range(w):
                r, g, b, a = px[x, y]
                if r > 240 and g > 240 and b > 240:
                    px[x, y] = (r, g, b, 0)
    bbox = im.getbbox()
    if bbox:
        im = im.crop(bbox)
    if crop_top < 1.0:
        im = im.crop((0, 0, im.width, int(im.height * crop_top)))
    return im


def place_beast(im, key, w=0.86, cx=0.5, cy=0.52, flip=False, tint=CYAN, crop_top=1.0):
    a = load_sprite(key, crop_top=crop_top)
    if flip:
        a = a.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    s = N * w / max(a.size)
    a = a.resize((max(1, int(a.width * s)), max(1, int(a.height * s))), Image.Resampling.LANCZOS)
    at = (int(N * cx - a.width / 2), int(N * cy - a.height / 2))
    l = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    l.paste(a, at, a)
    halo = Image.new("RGBA", (N, N), tint + (0,))
    halo.putalpha(l.getchannel("A").filter(ImageFilter.GaussianBlur(24)))
    ink = Image.new("RGBA", (N, N), (6, 22, 32, 0))
    ink.putalpha(l.getchannel("A").filter(ImageFilter.MaxFilter(9)))
    im.alpha_composite(halo)
    im.alpha_composite(ink)
    im.alpha_composite(l)


def ring(im, r, col, w=14, squash=1.0, cy=0.5, dash=0):
    l, d = L()
    box = (N / 2 - r, N * cy - r * squash, N / 2 + r, N * cy + r * squash)
    if dash:
        for i in range(dash):
            d.arc(box, 360 * i / dash, 360 * i / dash + 230 / dash, fill=col + (255,), width=w)
    else:
        d.ellipse(box, outline=col + (255,), width=w)
    glow(im, l)


def streak(d, a, b, w, col, bend=0.0):
    (x0, y0), (x1, y1) = a, b
    n = 24
    L1, L2 = [], []
    ln = max(1e-3, math.hypot(x1 - x0, y1 - y0))
    nx, ny = -(y1 - y0) / ln, (x1 - x0) / ln
    for i in range(n + 1):
        t = i / n
        k = (math.sin(math.pi * t) ** 0.8) * w
        o = math.sin(math.pi * t) * bend
        x = x0 + (x1 - x0) * t + nx * o
        y = y0 + (y1 - y0) * t + ny * o
        L1.append((x + nx * k, y + ny * k))
        L2.append((x - nx * k, y - ny * k))
    d.polygon(L1 + L2[::-1], fill=col)


def claws(im, flip=False, col=CYAN, w=26, c=(0.5, 0.5), s=1.0, bend=60.0):
    l, d = L()
    for i in (-1, 0, 1):
        o = i * 120 * s
        k = (1.0 if i == 0 else 0.84) * s
        a = (N * c[0] - 230 * k + o * 0.7, N * c[1] - 230 * k - o * 0.7)
        b = (N * c[0] + 230 * k + o * 0.7, N * c[1] + 230 * k - o * 0.7)
        if flip:
            a = (2 * N * c[0] - a[0], a[1])
            b = (2 * N * c[0] - b[0], b[1])
        streak(d, a, b, w * s * 1.7, col + (255,), bend)
        streak(d, a, b, w * s * 0.8, PALE + (255,), bend)
    glow(im, l)


def rays(im, n, r0, r1, w, col, cy=0.5):
    l, d = L()
    for i in range(n):
        a = math.tau * i / n
        q = r1 * (1.0 if i % 2 == 0 else 0.78)
        streak(d, (N / 2 + math.cos(a) * r0, N * cy + math.sin(a) * r0),
               (N / 2 + math.cos(a) * q, N * cy + math.sin(a) * q), w, col + (255,))
    glow(im, l, 16)


def swirl(im, col, arms=3, r=320, squash=1.0, turn=1.6, w=48):
    l, d = L()
    for k in range(arms):
        for c, s in ((col, 1.0), (PALE, 0.42)):
            A, B = [], []
            for i in range(41):
                t = i / 40.0
                a = math.tau * k / arms + t * math.pi * turn
                q = r * (0.12 + 0.88 * t)
                h = math.sin(math.pi * min(t * 1.02, 1.0)) * w * s
                A.append((N / 2 + math.cos(a) * (q + h), N / 2 + math.sin(a) * (q + h) * squash))
                B.append((N / 2 + math.cos(a) * (q - h), N / 2 + math.sin(a) * (q - h) * squash))
            d.polygon(A + B[::-1], fill=c + (255,))
    glow(im, l)


def save_icon(im, name):
    out_p = OUT / f"druid_{name}.png"
    im.convert("RGB").resize((192, 192), Image.Resampling.LANCZOS).save(out_p)
    return out_p


def make_all():
    made = []

    def build(name, tint, fn):
        im = back(tint)
        fn(im)
        made.append(save_icon(im, name))

    # 1. Human Primal bar (5 icons)
    build("form_gorilla", CYAN, lambda im: (ring(im, 330, CYAN, 14, dash=9), place_beast(im, "gorilla", 0.90, 0.5, 0.56, tint=CYAN, crop_top=0.68)))
    build("form_elephant", AQUA, lambda im: (ring(im, 330, AQUA, 14, dash=9), place_beast(im, "elephant", 0.88, 0.5, 0.54, tint=AQUA)))
    build("form_griffin", CYAN, lambda im: (ring(im, 330, CYAN, 14, dash=9), place_beast(im, "griffin", 0.90, 0.5, 0.54, tint=CYAN, crop_top=0.72)))
    build("form_shark", AQUA, lambda im: (ring(im, 330, AQUA, 14, dash=9), place_beast(im, "shark", 0.92, 0.5, 0.52, tint=AQUA)))
    build("runic_pulse", CYAN, lambda im: (ring(im, 310, CYAN, 16, dash=6), ring(im, 210, PALE, 10), rays(im, 12, 80, 320, 18, CYAN)))

    # 2. Gorilla (attack, special, technique + 3 powers)
    build("attack_gorilla", CYAN, lambda im: (place_beast(im, "gorilla", 0.80, 0.42, 0.56, tint=CYAN, crop_top=0.70), claws(im, False, CYAN, 28, (0.58, 0.48), 0.95, 50)))
    build("special_gorilla", CYAN, lambda im: (ring(im, 300, CYAN, 16, 0.45, 0.74), rays(im, 10, 90, 310, 20, CYAN, 0.70), place_beast(im, "gorilla", 0.76, 0.5, 0.44, tint=CYAN, crop_top=0.75)))
    build("technique_gorilla", CYAN, lambda im: (ring(im, 310, PALE, 14), ring(im, 250, CYAN, 20, dash=8), place_beast(im, "gorilla", 0.78, 0.5, 0.54, tint=CYAN, crop_top=0.65)))
    build("seismic_punch", CYAN, lambda im: (claws(im, False, CYAN, 26, (0.5, 0.5), 1.0, 55), claws(im, True, PALE, 20, (0.5, 0.5), 0.9, -55)))
    build("boulder_toss", STONE, lambda im: (ring(im, 280, CYAN, 16, 0.45, 0.74), rays(im, 12, 60, 290, 22, CYAN, 0.52), ring(im, 145, PALE, 24, 0.9, 0.44)))
    build("chest_drum", CYAN, lambda im: (ring(im, 330, CYAN, 18), ring(im, 230, AQUA, 16), ring(im, 130, PALE, 14), rays(im, 8, 90, 340, 16, CYAN)))

    # 3. Elephant (attack, special, technique + 3 powers)
    build("attack_elephant", MOSS, lambda im: (place_beast(im, "elephant_side", 0.86, 0.46, 0.54, tint=AQUA), claws(im, False, AQUA, 24, (0.62, 0.52), 0.85, 40)))
    build("special_elephant", AQUA, lambda im: (ring(im, 320, AQUA, 18, dash=10), rays(im, 14, 120, 340, 16, CYAN), place_beast(im, "elephant", 0.76, 0.5, 0.54, tint=AQUA)))
    build("technique_elephant", MOSS, lambda im: (ring(im, 320, MOSS, 20), ring(im, 260, CYAN, 14, dash=8), place_beast(im, "elephant", 0.74, 0.5, 0.54, tint=MOSS)))
    build("runic_quake", AQUA, lambda im: (ring(im, 320, CYAN, 16, 0.46, 0.68), ring(im, 200, PALE, 14, 0.46, 0.68), rays(im, 12, 50, 320, 24, CYAN, 0.65)))
    build("behemoth_charge", AQUA, lambda im: (swirl(im, CYAN, 2, 310, 0.55, 0.8, 36), place_beast(im, "elephant_side", 0.88, 0.52, 0.52, flip=True, tint=CYAN)))
    build("tusk_roots", MOSS, lambda im: (rays(im, 7, 40, 330, 28, MOSS, 0.78), rays(im, 7, 60, 300, 14, CYAN, 0.78), ring(im, 260, CYAN, 12, 0.42, 0.78)))

    # 4. Griffin (attack, special, technique + 3 powers)
    build("attack_griffin", CYAN, lambda im: (place_beast(im, "griffin_side", 0.84, 0.42, 0.52, flip=True, tint=CYAN), rays(im, 6, 80, 320, 18, CYAN, 0.48)))
    build("special_griffin", CYAN, lambda im: (ring(im, 300, CYAN, 16, 0.45, 0.75), place_beast(im, "griffin_side", 0.82, 0.50, 0.42, flip=True, tint=CYAN), claws(im, False, PALE, 20, (0.55, 0.66), 0.75, 40)))
    build("technique_griffin", CYAN, lambda im: (swirl(im, CYAN, 3, 330, 0.85, 1.4, 34), place_beast(im, "griffin", 0.74, 0.5, 0.54, tint=CYAN, crop_top=0.72)))
    build("rune_feathers", CYAN, lambda im: (rays(im, 10, 50, 330, 20, CYAN, 0.45), ring(im, 280, PALE, 12, 0.42, 0.76)))
    build("tempest_gale", CYAN, lambda im: (swirl(im, CYAN, 4, 330, 0.75, 1.5, 42), ring(im, 220, PALE, 10)))
    build("storm_talons", CYAN, lambda im: (claws(im, False, CYAN, 30, (0.45, 0.5), 1.05, 65), claws(im, True, PALE, 22, (0.55, 0.5), 0.9, -50)))

    # 5. Shark (attack, special, technique + 3 powers)
    build("attack_shark", AQUA, lambda im: (place_beast(im, "shark", 0.88, 0.48, 0.50, tint=AQUA), ring(im, 240, CYAN, 14, 0.6, 0.56, dash=6)))
    build("special_shark", AQUA, lambda im: (swirl(im, AQUA, 2, 310, 0.6, 1.1, 40), place_beast(im, "shark", 0.86, 0.52, 0.46, tint=CYAN)))
    build("technique_shark", AQUA, lambda im: (ring(im, 320, AQUA, 16), ring(im, 230, JADE, 14, dash=8), place_beast(im, "shark_front", 0.82, 0.5, 0.52, tint=AQUA)))
    build("rending_bite", AQUA, lambda im: (claws(im, False, CYAN, 28, (0.5, 0.5), 1.0, 55), claws(im, True, AQUA, 24, (0.5, 0.5), 0.95, -55)))
    build("hammer_wave", AQUA, lambda im: (swirl(im, AQUA, 3, 330, 0.65, 1.2, 48), ring(im, 250, PALE, 12, 0.55, 0.62)))
    build("abyss_whirl", AQUA, lambda im: (swirl(im, CYAN, 4, 335, 0.95, 1.9, 44), ring(im, 140, PALE, 14)))

    print(f"Generated {len(made)} Primal Druid icons in {OUT}")


if __name__ == "__main__":
    make_all()

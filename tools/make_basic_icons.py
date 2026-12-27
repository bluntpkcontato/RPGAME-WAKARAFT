"""Ícones dos golpes básicos escolhidos na fogueira, montados com a arte pintada que o jogo já tem.
   python tools/make_basic_icons.py"""
import math, os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageChops
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "ui", "skills")
W = 384


def load(n):
    return Image.open(f"{D}/{n}.png").convert("RGB").resize((W, W), Image.LANCZOS)


def cut(n, lo=16, hi=52):
    """Separa a figura do fundo liso: ajusta um fundo suave e guarda o que foge dele."""
    im = np.asarray(load(n)).astype(float)
    y, x = np.mgrid[-1:1:W * 1j, -1:1:W * 1j]
    A = np.stack([np.ones_like(x), x, y, x * x, y * y, x * y, (x * x + y * y) ** 2], -1).reshape(-1, 7)
    P = im.reshape(-1, 3)
    keep = np.ones(len(P), bool)
    for _ in range(12):
        c, *_r = np.linalg.lstsq(A[keep], P[keep], rcond=None)
        off = np.abs(P - A @ c).max(1)
        keep = off < max(np.percentile(off, 45), 9)
    a = np.clip((off - lo) / (hi - lo), 0, 1).reshape(W, W) * 255
    m = Image.fromarray(a.astype("uint8")).filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(5))
    # buracos dentro da figura (partes escuras) voltam a ser opacos
    hole = m.point(lambda v: 255 if v > 90 else 0)
    ImageDraw.floodfill(hole, (0, 0), 128)
    inside = hole.point(lambda v: 255 if v == 0 else 0).filter(ImageFilter.GaussianBlur(1))
    out = Image.fromarray(im.astype("uint8")).convert("RGBA")
    out.putalpha(ImageChops.lighter(m, inside))
    return out


def lit(n, lo, hi):
    """Arte que brilha: o que é claro fica, o fundo escuro some."""
    im = load(n); a = np.asarray(im).max(2).astype(float)
    out = im.convert("RGBA")
    out.putalpha(Image.fromarray((np.clip((a - lo) / (hi - lo), 0, 1) * 255).astype("uint8")))
    return out


def ground(center, edge):
    y, x = np.mgrid[-1:1:W * 1j, -1:1:W * 1j]
    t = np.clip(np.hypot(x, y) / 1.3, 0, 1)[..., None]
    return Image.fromarray((np.array(center) * (1 - t) + np.array(edge) * t).astype("uint8")).convert("RGBA")


def put(base, art, scale=1.0, turn=0.0, at=(0, 0), fade=1.0, stretch=1.0):
    w, h = int(W * scale), int(W * scale * stretch)
    a = art.resize((w, h), Image.LANCZOS).rotate(turn, Image.BICUBIC, expand=True)
    if fade < 1:
        a.putalpha(a.getchannel("A").point(lambda v: int(v * fade)))
    layer = Image.new("RGBA", (W, W))
    layer.paste(a, (int(W / 2 + at[0] * W - a.width / 2), int(W / 2 + at[1] * W - a.height / 2)))
    base.alpha_composite(layer)


def glow(base, draw, color, blur, times=1):
    layer = Image.new("RGBA", (W, W), color[:3] + (0,))
    draw(ImageDraw.Draw(layer))
    layer = layer.filter(ImageFilter.GaussianBlur(blur)) if blur else layer
    for _ in range(times):
        base.alpha_composite(layer)


def save(im, n):
    im.convert("RGB").resize((192, 192), Image.LANCZOS).save(f"{D}/{n}.png")


NAVY, DEEP = (34, 48, 74), (10, 14, 26)
sword, shield = cut("guardian_attack"), cut("guardian_block")

b = ground(NAVY, DEEP)
put(b, sword, 0.86, -8, (0.20, -0.02))
put(b, shield, 0.84, 6, (-0.13, 0.06))
save(b, "guardian_basic_shieldblade")

b = ground((78, 52, 34), (18, 11, 9))
crack = [[(.5, .78), (.36, .83), (.24, .79), (.05, .9)], [(.5, .78), (.63, .84), (.78, .79), (.96, .88)], [(.5, .78), (.46, .9), (.38, 1)], [(.5, .78), (.58, .9), (.64, 1)]]
def lines(width, col):
    def go(d):
        for c in crack:
            for i in range(len(c) - 1):
                k = width * (1 - .25 * i)
                (x0, y0), (x1, y1) = c[i], c[i + 1]
                d.line([(x0 * W, y0 * W), (x1 * W, y1 * W)], fill=col, width=max(int(k), 1))
    return go
glow(b, lines(34, (255, 130, 30, 200)), (255, 130, 30), 12, 2)
glow(b, lines(17, (255, 178, 70, 255)), (255, 178, 70), 1)
glow(b, lines(7, (255, 246, 205, 255)), (255, 246, 205), 1)
def rocks(d):
    for x, y, w, h, s in [(.16, .80, .13, .30, -.09), (.30, .77, .10, .20, -.04), (.70, .77, .10, .22, .05), (.85, .80, .14, .34, .10)]:
        top = ((x + s) * W, (y - h) * W); l = ((x - w / 2) * W, y * W); r = ((x + w / 2) * W, y * W); m = ((x + s * .2) * W, (y + .03) * W)
        d.polygon([top, l, m], fill=(150, 124, 100, 255)); d.polygon([top, m, r], fill=(92, 72, 60, 255))
        d.line([l, top, r, m, l], fill=(32, 21, 17, 255), width=4); d.line([top, m], fill=(202, 176, 142, 255), width=3)
glow(b, rocks, (0, 0, 0), 0)
put(b, sword, 0.98, -47, (0.0, -0.13))
save(b, "guardian_basic_groundbreaker")

b = ground(NAVY, DEEP)
for dx, dy in [(-.13, -.13), (.13, .13)]:
    def streak(d, dx=dx, dy=dy):
        d.polygon([((-.1 + dx) * W, (.0 + dy) * W), ((.0 + dx) * W, (-.1 + dy) * W), ((.86 + dx) * W, (.86 + dy) * W)], fill=(120, 200, 255, 150))
    glow(b, streak, (120, 200, 255), 9)
blade = cut("guardian_attack")
mask = Image.new("L", (W, W)); ImageDraw.Draw(mask).polygon([(0, 0), (.42 * W, 0), (W, .82 * W), (W, W), (.8 * W, W), (0, .42 * W)], fill=255)
blade.putalpha(ImageChops.multiply(blade.getchannel("A"), mask.filter(ImageFilter.GaussianBlur(2))))
put(b, blade, 0.86, 0, (.14, -.10)); put(b, blade, 0.86, 0, (-.10, .14))
save(b, "guardian_basic_thrust")

for el, mid, edge, tone, suffix in [("arcanist_attack", (28, 58, 92), (6, 14, 28), None, ""), ("arcanist_attack_fire", (88, 34, 18), (22, 8, 6), None, "_fire"),
        ("arcanist_attack", (84, 62, 16), (20, 14, 6), (255, 214, 80), "_thunder")]:
    art = lit(el, 120 if suffix != "_fire" else 90, 205 if suffix != "_fire" else 190)
    if suffix == "_thunder":      # o caco de gelo tingido de amarelo
        g = np.asarray(art.convert("RGB").convert("L")).astype(float)[..., None] / 255
        rgb = np.clip(np.array(tone) * g * 1.5 + np.clip(g - .55, 0, 1) * 220, 0, 255).astype("uint8")
        t = Image.fromarray(rgb).convert("RGBA"); t.putalpha(art.getchannel("A")); art = t
    b = ground(mid, edge)      # leque de cinco cacos
    for i, a in enumerate([-46, 46, -23, 23, 0]):
        r = math.radians(45 - a); s = .46 if a else .58; far = .74 if abs(a) > 30 else .80 if a else .72
        put(b, art, s, a, (-.50 + math.cos(r) * far, -.50 + math.sin(r) * far))
    save(b, "arcanist_basic_shards" + suffix)
    b = ground(mid, edge)      # lança: a mesma peça esticada na diagonal, com anéis
    hot = (255, 170, 60) if suffix == "_fire" else (255, 224, 110) if suffix else (130, 220, 255)
    long = art.rotate(-45, Image.BICUBIC)
    long = long.crop(long.point(lambda v: v).getchannel("A").point(lambda v: 255 if v > 60 else 0).getbbox()).resize((int(W * .34), int(W * 1.25)), Image.LANCZOS)
    def beam(d): d.polygon([(0, 0), (.16 * W, 0), (.86 * W, .82 * W), (.82 * W, .86 * W), (0, .16 * W)], fill=hot + (150,))
    glow(b, beam, hot, 14)
    ring = Image.new("RGBA", (W, W)); d = ImageDraw.Draw(ring)
    for k, r in [(.36, .20), (.56, .15), (.74, .10)]:
        d.ellipse([(k - r * .32) * W, (.5 - r) * W, (k + r * .32) * W, (.5 + r) * W], outline=hot + (230,), width=6)
    b.alpha_composite(ring.rotate(-45, Image.BICUBIC))
    turned = long.rotate(45, Image.BICUBIC, expand=True)
    layer = Image.new("RGBA", (W, W)); layer.paste(turned, ((W - turned.width) // 2, (W - turned.height) // 2)); b.alpha_composite(layer)
    save(b, "arcanist_basic_lance" + suffix)

# flecha pintada, tirada do arco: só a diagonal
bow = cut("ranger_attack", 18, 60)
mask = Image.new("L", (W, W)); ImageDraw.Draw(mask).polygon([(.07 * W, .80 * W), (.70 * W, .20 * W), (.72 * W, .08 * W), (.95 * W, .08 * W), (.93 * W, .34 * W), (.80 * W, .31 * W), (.20 * W, .94 * W), (.07 * W, .94 * W)], fill=255)
arrow = bow.copy(); arrow.putalpha(ImageChops.multiply(arrow.getchannel("A"), mask))
b = ground((52, 88, 48), (12, 24, 14))
glow(b, lambda d: d.polygon([(0, W), (0, .84 * W), (.84 * W, .12 * W), (.9 * W, .18 * W), (.16 * W, W)], fill=(255, 210, 110, 170)), (255, 210, 110), 13, 2)
ring = Image.new("RGBA", (W, W)); d = ImageDraw.Draw(ring)
for k, r in [(.22, .30), (.42, .22), (.60, .14)]:
    d.ellipse([(k - r * .3) * W, (.5 - r) * W, (k + r * .3) * W, (.5 + r) * W], outline=(255, 240, 190, 235), width=6)
b.alpha_composite(ring.rotate(45, Image.BICUBIC)); put(b, arrow, 1.06)
save(b, "ranger_basic_longshot")
b = ground((44, 92, 46), (10, 26, 14))
for dx, dy, s in [(-.20, -.18, .56), (.20, .20, .56), (.02, .0, .74)]:
    def trail(d, dx=dx, dy=dy, s=s):
        d.line([((.5 + dx - .62 * s) * W, (.5 + dy + .62 * s) * W), ((.5 + dx + .3 * s) * W, (.5 + dy - .3 * s) * W)], fill=(170, 255, 130, 210), width=14)
    glow(b, trail, (170, 255, 130), 6, 2); put(b, arrow, s, 0, (dx, dy))
save(b, "ranger_basic_swift")

guns = cut("ranger_attack_guns", 16, 50)
b = ground((30, 78, 88), (8, 24, 30))
one = guns.copy(); m = Image.new("L", (W, W)); ImageDraw.Draw(m).polygon([(.03 * W, .5 * W), (.5 * W, .17 * W), (W, 0), (W, .30 * W), (.62 * W, .42 * W), (.24 * W, .64 * W), (.03 * W, .66 * W)], fill=255)
one.putalpha(ImageChops.multiply(one.getchannel("A"), m))
put(b, one, 1.0, 0, (-.02, .40)); put(b, one, 1.0, 0, (-.02, .06))
save(b, "ranger_basic_double")

# druida: mesmo traço liso dos outros ícones dele
def leaf(d, x, y, ang, s, col=(142, 224, 74, 255)):
    c, n = math.cos(ang), math.sin(ang)
    pt = lambda u, v: ((x + (u * c - v * n) * s) * W, (y + (u * n + v * c) * s) * W)
    d.polygon([pt(0, 0), pt(.35, -.24), pt(.7, -.2), pt(1.1, 0), pt(.7, .2), pt(.35, .24)], fill=col)
    d.line([pt(0, 0), pt(1, 0)], fill=(60, 120, 40, 255), width=3)
b = ground((40, 74, 30), (6, 12, 6))
pts = [(.08 + .86 * t + .05 * math.sin(t * 9), .90 - .98 * math.sin(t * 2.35) * .82 - .02 * t) for t in [i / 60 for i in range(61)]]
def sweep(d): d.polygon([(x * W, y * W) for x, y in pts[18:]] + [(.60 * W, .66 * W), (.42 * W, .5 * W)], fill=(120, 230, 90, 70))
glow(b, sweep, (120, 230, 90), 16)
def vine(d):
    for i in range(60):
        r = (.045 * (1 - i / 66)) * W; x, y = pts[i]
        d.ellipse([x * W - r - 4, y * W - r - 4, x * W + r + 4, y * W + r + 4], fill=(28, 46, 18, 255))
    for i in range(60):
        r = (.045 * (1 - i / 66)) * W; x, y = pts[i]
        d.ellipse([x * W - r, y * W - r, x * W + r, y * W + r], fill=(86, 142, 50, 255) if i < 46 else (150, 236, 88, 255))
    for i in range(6, 56, 8):
        (x0, y0), (x1, y1) = pts[i], pts[i + 2]; a = math.atan2(y1 - y0, x1 - x0); s = 1 if i % 16 == 6 else -1
        leaf(d, x0, y0, a + s * 1.2, .13)
        n = a - s * 1.4; d.polygon([(x1 * W - 8, y1 * W), (x1 * W + 8, y1 * W), ((x1 + math.cos(n) * .10) * W, (y1 + math.sin(n) * .10) * W)], fill=(222, 240, 170, 255))
glow(b, vine, (0, 0, 0), 0)
save(b, "druid_basic_vinewhip")
b = ground((40, 74, 30), (6, 12, 6))
glow(b, lambda d: d.ellipse([.2 * W, .2 * W, .8 * W, .8 * W], fill=(200, 255, 110, 150)), (200, 255, 110), 30, 2)
def seed(d):
    for a in (-2.5, -.64): leaf(d, .5, .42, a, .36, (112, 206, 66, 255))
    for g, c in [(0, (40, 62, 20, 255)), (.018, (216, 228, 92, 255))]:
        d.polygon([(( .5 + (.19 - g) * math.sin(t) * (1 - .22 * math.cos(t))) * W, (.60 - (.28 - g) * math.cos(t)) * W) for t in [i / 40 * math.tau for i in range(40)]], fill=c)
    d.ellipse([.40 * W, .46 * W, .48 * W, .64 * W], fill=(255, 255, 214, 255))
    for k in range(6):
        a = k / 6 * math.tau + .3; x, y = .5 + .42 * math.cos(a), .52 + .40 * math.sin(a)
        d.rectangle([x * W - 4, y * W - 12, x * W + 4, y * W + 12], fill=(190, 255, 190, 255)); d.rectangle([x * W - 12, y * W - 4, x * W + 12, y * W + 4], fill=(190, 255, 190, 255))
glow(b, seed, (0, 0, 0), 0)
save(b, "druid_basic_lifeseed")

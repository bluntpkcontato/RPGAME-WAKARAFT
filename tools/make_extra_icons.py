"""Ícones dos poderes à escolha (extra_powers.gd) e dos golpes básicos novos (basics.gd): recortes da
arte pintada que o jogo já tem, com peças desenhadas no mesmo traço.
   python tools/make_extra_icons.py [nome ...]      (sem nomes, faz todos)"""
import math, os, random, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageChops
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "ui", "skills")
W = 384
ONLY = sys.argv[1:]
INK = (22, 16, 12, 255)
GOLD, VIOLET, JADE, MOON = (255, 200, 90), (160, 130, 255), (110, 240, 150), (170, 215, 255)
BROWN, SLATE, NIGHT, WOOD, MOSS = [(66, 48, 32), (16, 11, 8)], [(34, 48, 74), (10, 14, 26)], [(44, 34, 86), (10, 8, 26)], [(40, 62, 38), (10, 18, 11)], [(40, 74, 30), (6, 12, 6)]
TAU = math.tau


def load(n):
    return Image.open(f"{D}/{n}.png").convert("RGB").resize((W, W), Image.LANCZOS)


def cut(n, lo=16, hi=52):
    """Separa a figura do fundo liso (o mesmo de make_basic_icons.py)."""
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
    a[:6], a[-6:], a[:, :6], a[:, -6:] = 0, 0, 0, 0      # moldura da arte
    m = Image.fromarray(a.astype("uint8")).filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(5))
    hole = m.point(lambda v: 255 if v > 90 else 0)
    ImageDraw.floodfill(hole, (0, 0), 128)
    inside = hole.point(lambda v: 255 if v == 0 else 0).filter(ImageFilter.GaussianBlur(1))
    out = Image.fromarray(im.astype("uint8")).convert("RGBA")
    out.putalpha(ImageChops.lighter(m, inside))
    return out


def lit(n, lo=70, hi=170):
    """Arte que brilha: o claro fica, o fundo escuro some."""
    im = load(n); a = np.asarray(im).max(2).astype(float)
    a[:6], a[-6:], a[:, :6], a[:, -6:] = 0, 0, 0, 0
    out = im.convert("RGBA")
    out.putalpha(Image.fromarray((np.clip((a - lo) / (hi - lo), 0, 1) * 255).astype("uint8")))
    return out


def tint(art, tone, mix=1.0, gain=1.5):
    g = np.asarray(art.convert("RGB").convert("L")).astype(float)[..., None] / 255
    rgb = np.array(tone[:3]) * g * gain + np.clip(g - .6, 0, 1) * 260
    old = np.asarray(art.convert("RGB")).astype(float)
    t = Image.fromarray(np.clip(rgb * mix + old * (1 - mix), 0, 255).astype("uint8")).convert("RGBA")
    t.putalpha(art.getchannel("A"))
    return t


def keep(art, polygon):
    m = Image.new("L", (W, W)); ImageDraw.Draw(m).polygon([(x * W, y * W) for x, y in polygon], fill=255)
    out = art.copy(); out.putalpha(ImageChops.multiply(art.getchannel("A"), m.filter(ImageFilter.GaussianBlur(1))))
    return out


def ground(tones, center=(0, 0)):
    y, x = np.mgrid[-1:1:W * 1j, -1:1:W * 1j]
    t = np.clip(np.hypot(x - center[0], y - center[1]) / 1.3, 0, 1)[..., None]
    grain = (np.sin(x * 26 + y * 15) * np.sin(y * 21 - x * 8))[..., None] * 3
    return Image.fromarray(np.clip(np.array(tones[0]) * (1 - t) + np.array(tones[1]) * t + grain, 0, 255).astype("uint8")).convert("RGBA")


def put(base, art, scale=1.0, turn=0.0, at=(0, 0), fade=1.0, stretch=1.0, flip=False):
    a = art.transpose(Image.FLIP_LEFT_RIGHT) if flip else art
    a = a.resize((int(W * scale), max(int(W * scale * stretch), 1)), Image.LANCZOS).rotate(turn, Image.BICUBIC, expand=True)
    if fade < 1:
        a.putalpha(a.getchannel("A").point(lambda v: int(v * fade)))
    layer = Image.new("RGBA", (W, W))
    layer.paste(a, (int(W / 2 + at[0] * W - a.width / 2), int(W / 2 + at[1] * W - a.height / 2)))
    base.alpha_composite(layer)


def glow(base, draw, color, blur=0, times=1):
    layer = Image.new("RGBA", (W, W), color[:3] + (0,))
    draw(ImageDraw.Draw(layer))
    layer = layer.filter(ImageFilter.GaussianBlur(blur)) if blur else layer
    for _ in range(times):
        base.alpha_composite(layer)


def shape(base, points, color, halo=None, line=5, blur=12):
    """Peça chapada com contorno de tinta e, se pedir, brilho em volta."""
    p = [(x * W, y * W) for x, y in points]
    if halo:
        glow(base, lambda d: d.polygon(p, fill=halo[:3] + (230,)), halo, blur, 2)
    def ink(d):
        d.polygon(p, fill=color)
        if line:
            d.line(p + p[:2], fill=INK, width=line, joint="curve")
    glow(base, ink, color)


def ball(base, x, y, r, color, line=5):
    """Esfera pintada: sombra embaixo, luz em cima à esquerda."""
    yy, xx = np.mgrid[0:W, 0:W] / W
    d = np.hypot(xx - x, yy - y) / r
    lum = np.clip(1.25 - np.hypot(xx - x + r * .35, yy - y + r * .4) / r * .75, .25, 1.6)[..., None]
    shine = np.clip(1 - np.hypot(xx - x + r * .38, yy - y + r * .42) / (r * .28), 0, 1)[..., None] * 150
    rgb = np.clip(np.array(color[:3]) * lum + shine, 0, 255)
    a = np.clip((1 - d) * r * W + .5, 0, 1)[..., None] * 255
    glow(base, lambda q: q.ellipse([(x - r) * W - line, (y - r) * W - line, (x + r) * W + line, (y + r) * W + line], fill=INK), INK)
    base.alpha_composite(Image.fromarray(np.concatenate([rgb, a], -1).astype("uint8")))


def crescent(cx, cy, r, a0, a1, wide, flat=1.0, tilt=0.0):
    out, inn = [], []
    for i in range(41):
        t = i / 40; a = math.radians(a0 + (a1 - a0) * t); w = wide * math.sin(math.pi * t) ** .8
        for side, k in ((out, 0.), (inn, w)):
            x, y = (r - k) * math.cos(a), (r - k) * math.sin(a) * flat
            side.append((cx + x * math.cos(tilt) - y * math.sin(tilt), cy + x * math.sin(tilt) + y * math.cos(tilt)))
    return out + inn[::-1]


def blaze(base, points, color, blur=13):
    """Luz: halo colorido, corpo claro e miolo branco."""
    p = [(x * W, y * W) for x, y in points]
    glow(base, lambda d: d.polygon(p, fill=color[:3] + (255,)), color, blur, 2)
    pale = tuple(min(c + 70, 255) for c in color[:3])
    glow(base, lambda d: d.polygon(p, fill=pale + (255,)), pale, 1)
    mask = Image.new("L", (W, W)); ImageDraw.Draw(mask).polygon(p, fill=255)
    core = Image.new("RGBA", (W, W), (255, 255, 250, 255)); core.putalpha(mask.filter(ImageFilter.MinFilter(9)).filter(ImageFilter.GaussianBlur(2)))
    base.alpha_composite(core)


def dash(a, b, w):
    dx, dy = b[0] - a[0], b[1] - a[1]; l = math.hypot(dx, dy); n = (-dy / l * w, dx / l * w); m = (a[0] + dx * .65, a[1] + dy * .65)
    return [a, (m[0] + n[0], m[1] + n[1]), b, (m[0] - n[0], m[1] - n[1])]


def star(cx, cy, r, points, inner=.4, turn=0.0, seed=1, rough=0.0):
    rnd = random.Random(seed)
    return [(cx + math.cos(turn + math.pi * i / points) * r * (1 if i % 2 == 0 else inner) * (1 - rnd.random() * rough),
             cy + math.sin(turn + math.pi * i / points) * r * (1 if i % 2 == 0 else inner) * (1 - rnd.random() * rough)) for i in range(points * 2)]


def rock(base, cx, cy, s, tone=(142, 128, 110)):
    pts = [(-.9, -.15), (-.5, -.8), (.25, -.95), (.85, -.4), (.95, .35), (.4, .9), (-.45, .85), (-.95, .4)]
    mid = [(-.25, -.3), (.35, -.25), (.3, .35), (-.35, .3)]
    at = lambda p: (cx + p[0] * s, cy + p[1] * s)
    lum = [1.0, 1.3, 1.2, .85, .6, .5, .65, .85]
    shape(base, [at(p) for p in pts], tone + (255,), line=9)
    for i in range(8):
        a, b = pts[i], pts[(i + 1) % 8]; m1, m2 = mid[(i // 2) % 4], mid[((i + 1) // 2) % 4]
        shape(base, [at(a), at(b), at(m2), at(m1)] if m1 != m2 else [at(a), at(b), at(m1)], tuple(min(int(c * lum[i]), 255) for c in tone) + (255,), line=2)
    shape(base, [at(p) for p in mid], tuple(min(int(c * 1.12), 255) for c in tone) + (255,), line=2)


def sparks(base, color, count, seed, center=(.5, .5), lo=.25, hi=.48):
    rnd = random.Random(seed)
    def go(d):
        for _ in range(count):
            a, r, s = rnd.random() * TAU, rnd.uniform(lo, hi), rnd.uniform(2, 5)
            x, y = (center[0] + math.cos(a) * r) * W, (center[1] + math.sin(a) * r) * W
            d.polygon([(x, y - s * 1.6), (x + s, y), (x, y + s * 1.6), (x - s, y)], fill=color[:3] + (255,))
    glow(base, go, color, 4); glow(base, go, color)


def save(im, n):
    frame = ImageDraw.Draw(im)
    frame.rectangle([0, 0, W - 1, W - 1], outline=(78, 62, 44, 255), width=4)
    im.convert("RGB").resize((192, 192), Image.LANCZOS).save(f"{D}/{n}.png")


MADE = []
def icon(name):
    def wrap(fn):
        MADE.append((name, fn)); return fn
    return wrap


# --- Guardião: poderes ------------------------------------------------------------------
_s = Image.open(os.path.join(D, "..", "..", "..", "tools", "icons", "guardian_sword.png")).convert("RGBA")      # ponta para baixo
_s = _s.crop(_s.getbbox()); _s = _s.resize((int(_s.width * 1.25 * W / _s.height), W), Image.LANCZOS)
upright = Image.new("RGBA", (W, W)); upright.paste(_s, ((W - _s.width) // 2, 0))
_ink = Image.new("RGBA", (W, W), INK[:3] + (0,)); _ink.putalpha(upright.getchannel("A").filter(ImageFilter.MaxFilter(7)))
upright = Image.alpha_composite(_ink, upright)
blade = upright.rotate(45, Image.BICUBIC)      # punho em cima à esquerda, ponta embaixo à direita

@icon("guardian_shockwave")
def _():
    b = ground(BROWN)
    rift = [(.10, .98), (.22, .74), (.18, .66), (.40, .50), (.38, .42), (.60, .26), (.62, .18), (.90, .02), (.74, .24), (.76, .32), (.56, .46), (.58, .55), (.38, .70), (.40, .78), (.26, .99)]
    blaze(b, rift, (255, 140, 40), 20)
    for x, y, s, side in [(.14, .62, .10, -1), (.33, .38, .11, -1), (.54, .15, .10, -1), (.49, .84, .13, 1), (.68, .60, .12, 1), (.86, .36, .11, 1)]:
        tip = (x + side * s * .7, y - s * 1.7)
        shape(b, [(x - s * .8, y + s * .5), tip, (x + s * .15, y + s * .75)], (166, 142, 116, 255))
        shape(b, [(x + s * .15, y + s * .75), tip, (x + s * .85, y + s * .35)], (104, 84, 68, 255))
    sparks(b, (255, 200, 110), 16, 4)
    return b

@icon("guardian_hook")
def _():
    b = ground(BROWN)
    glow(b, lambda d: d.line([(0, W), (.72 * W, .28 * W)], fill=(255, 190, 80, 200), width=40), (255, 190, 80), 22)
    for i in range(6):
        x, y = .04 + i * .105, .96 - i * .105
        if i % 2 == 0:
            def link(d, x=x, y=y):
                for w, c in [(30, INK), (18, (170, 174, 184, 255))]:
                    d.line([((x - .035) * W, (y + .035) * W), ((x + .035) * W, (y - .035) * W)], fill=c, width=w)
            glow(b, link, INK)
        else:
            ring = Image.new("RGBA", (W, W)); d = ImageDraw.Draw(ring)
            d.ellipse([.40 * W, .425 * W, .60 * W, .575 * W], outline=INK, width=28)
            d.ellipse([.413 * W, .438 * W, .587 * W, .562 * W], outline=(196, 200, 210, 255), width=17)
            put(b, ring, 1, 45, (x - .5, y - .5))
    for turn in (-1, 1):
        c = crescent(.74, .27, .23, 20, 185, .085, 1.0, -.80 + (0 if turn > 0 else math.pi / 2 + math.pi * .55))
        shape(b, c, (214, 218, 226, 255), GOLD, 6)
    shape(b, dash((.60, .41), (.95, .05), .07), (232, 200, 120, 255), GOLD, 6)
    return b

@icon("guardian_hammer")
def _():
    b = ground(BROWN)
    for i in range(12):
        a = TAU * i / 12 + .1
        glow(b, lambda d, a=a: d.polygon([(.56 * W, .40 * W), ((.56 + math.cos(a - .07) * .8) * W, (.40 + math.sin(a - .07) * .8) * W), ((.56 + math.cos(a + .07) * .8) * W, (.40 + math.sin(a + .07) * .8) * W)], fill=(255, 205, 90, 95)), (255, 205, 90), 5)
    t = lambda pts: [(.56 + (x * .77 - y * .64), .40 + (x * .64 + y * .77)) for x, y in pts]
    shape(b, t([(-.035, .10), (.035, .10), (.04, .66), (-.04, .66)]), (126, 78, 44, 255), None, 6)
    for k in range(4):
        shape(b, t([(-.04, .30 + k * .08), (.04, .27 + k * .08), (.04, .31 + k * .08), (-.04, .34 + k * .08)]), (196, 146, 74, 255), None, 2)
    shape(b, t([(-.27, -.17), (.27, -.17), (.27, .13), (-.27, .13)]), (246, 196, 86, 255), GOLD, 7, 24)
    shape(b, t([(-.27, -.17), (.27, -.17), (.22, -.10), (-.22, -.10)]), (255, 238, 180, 255), None, 2)
    for s in (-1, 1):
        shape(b, t([(s * .20, -.21), (s * .30, -.21), (s * .30, .17), (s * .20, .17)]), (206, 142, 48, 255), None, 6)
    blaze(b, star(*t([(0, -.02)])[0], .12, 4, .28, .69), (255, 220, 120), 8)
    sparks(b, GOLD, 14, 8)
    return b

rune = lit("arcanist_wave", 60, 150)

@icon("guardian_hallow")
def _():
    b = ground(BROWN, (0, .2))
    glow(b, lambda d: d.polygon([(.2 * W, .72 * W), (.10 * W, 0), (.90 * W, 0), (.8 * W, .72 * W)], fill=(255, 205, 100, 95)), GOLD, 14, 2)
    put(b, tint(rune, GOLD, 1, 1.9), 1.06, 0, (0, .20), 1, .46)
    put(b, tint(rune, GOLD, 1, 1.9), 1.06, 0, (0, .20), 1, .46)
    blaze(b, [(.5, .06), (.555, .345), (.74, .40), (.555, .455), (.5, .74), (.445, .455), (.26, .40), (.445, .345)], (255, 205, 100), 16)
    sparks(b, (255, 235, 170), 18, 3, (.5, .4))
    return b

@icon("guardian_swordrain")
def _():
    b = ground(BROWN, (0, .5))
    glow(b, lambda d: d.ellipse([.05 * W, .74 * W, .95 * W, 1.02 * W], fill=(255, 190, 70, 170)), GOLD, 16, 2)
    for x, y, s, f in [(-.36, -.22, .55, .75), (.36, -.26, .55, .75), (-.17, .02, .72, 1), (.21, .08, .74, 1), (.02, -.16, .60, .9)]:
        glow(b, lambda d, x=x, y=y, s=s: d.polygon([((.47 + x) * W, 0), ((.53 + x) * W, 0), ((.56 + x) * W, (.5 + y) * W), ((.44 + x) * W, (.5 + y) * W)], fill=(255, 215, 120, 130)), GOLD, 7)
        put(b, tint(upright, (255, 214, 120), .5, 1.6), s, 0, (x, y), f)
    for x, y in [(-.17, .93), (.21, .96)]:
        blaze(b, star(.5 + x, y, .10, 7, .45, .3, 3), (255, 190, 80), 8)
    return b

# --- Arcanista: poderes -------------------------------------------------------------------
# Desenhados em violeta e virados para a cor do elemento ao salvar (violeta é cor de inimigo).
HUES = [("", 200, 1.0), ("_fire", 22, 1.7), ("_thunder", 45, 1.05)]


def element(im, hue, strong):
    h, s, v = [np.asarray(c).astype(float) for c in im.convert("RGB").convert("HSV").split()]
    turn = ((h / 255 * 360 - 252 + 180) % 360 - 180) * .5      # as nuances ficam perto do tom novo
    out = [((hue + turn) % 360) / 360 * 255, np.clip(s * strong, 0, 255), v]
    return Image.merge("HSV", [Image.fromarray(c.astype("uint8")) for c in out]).convert("RGBA")


orb = keep(lit("arcanist_attack", 95, 190), [(.42, .06), (.98, .06), (.98, .62), (.70, .66), (.42, .56)])
gem = lit("arcanist_special", 80, 180)

@icon("arcanist_seekers")
def _():
    b = ground(NIGHT)
    for x, y, bend, s in [(.76, .20, -.30, .15), (.80, .52, .02, .13), (.62, .80, .30, .12)]:
        pts = []
        for i in range(31):
            t = i / 30; mx, my = .30 + bend * .2, .52 - .25 + bend
            pts.append(((1 - t) ** 2 * .06 + 2 * t * (1 - t) * mx + t * t * x, (1 - t) ** 2 * .90 + 2 * t * (1 - t) * my + t * t * y))
        def tail(d, w=26, a=170):
            for i in range(30):
                d.line([(pts[i][0] * W, pts[i][1] * W), (pts[i + 1][0] * W, pts[i + 1][1] * W)], fill=VIOLET + (a,), width=int(3 + w * i / 30))
        glow(b, tail, VIOLET, 8, 2); glow(b, lambda d: tail(d, 9, 255), (225, 215, 255), 1)
        ball(b, x, y, s, (150, 120, 250), 4)
        blaze(b, star(x, y, s * .8, 4, .25), (200, 185, 255), 6)
    sparks(b, (210, 200, 255), 14, 5)
    return b

@icon("arcanist_vortex")
def _():
    b = ground(NIGHT)
    for k in range(3):
        arm = []
        for i in range(46):
            t = i / 45; a = TAU * k / 3 + t * 5.2; r = .50 * (1 - t) ** .8 + .03
            arm.append((r, a, .075 * math.sin(math.pi * min(t * 1.1 + .06, 1)) + .008))
        edge = lambda s: [(.5 + math.cos(a) * (r + s * w), .5 + math.sin(a) * (r + s * w) * .92) for r, a, w in arm]
        blaze(b, edge(1) + edge(-1)[::-1], (128, 96, 245), 14)
    glow(b, lambda d: d.ellipse([.36 * W, .37 * W, .64 * W, .63 * W], fill=(14, 8, 36, 255)), (14, 8, 36), 5, 2)
    blaze(b, star(.5, .5, .10, 4, .3), (200, 180, 255), 10)
    for x, y, s in [(.16, .22, .05), (.86, .30, .045), (.78, .84, .055), (.12, .74, .04)]:
        rock(b, x, y, s, (120, 112, 140))
    return b

@icon("arcanist_rune")
def _():
    b = ground(NIGHT, (0, .3))
    put(b, tint(rune, VIOLET, 1, 1.9), 1.12, 0, (0, .22), 1, .5); put(b, tint(rune, VIOLET, 1, 1.9), 1.12, 0, (0, .22), 1, .5)
    glow(b, lambda d: d.polygon([(.34 * W, .72 * W), (.22 * W, .08 * W), (.78 * W, .08 * W), (.66 * W, .72 * W)], fill=(150, 120, 255, 90)), VIOLET, 14, 2)
    up, l, r, dn, m = (.50, .10), (.34, .42), (.66, .42), (.50, .74), (.47, .46)
    shape(b, [up, r, dn, l], (150, 120, 245, 255), VIOLET, 7, 20)
    shape(b, [up, l, m], (214, 200, 255, 255), None, 2); shape(b, [l, dn, m], (128, 98, 226, 255), None, 2); shape(b, [r, dn, m], (84, 60, 176, 255), None, 2); shape(b, [up, r, m], (170, 146, 252, 255), None, 2)
    sparks(b, (220, 210, 255), 12, 9, (.5, .45))
    return b

@icon("arcanist_disc")
def _():
    b = ground(NIGHT)
    for y, x0 in [(.80, 0), (.90, .12), (.66, -.05)]:
        blaze(b, dash((x0, y + .08), (x0 + .52, y - .36), .018), (130, 105, 240), 8)
    disc = Image.new("RGBA", (W, W))
    for i in range(8):
        a = TAU * i / 8
        q = lambda r, da: (.5 + math.cos(a + da) * r, .5 + math.sin(a + da) * r)
        shape(disc, [q(.30, -.20), q(.49, .32), q(.31, .26)], (206, 194, 255, 255), VIOLET, 5, 8)
    glow(disc, lambda d: d.ellipse([.18 * W, .18 * W, .82 * W, .82 * W], outline=INK, width=54), INK)
    glow(disc, lambda d: d.ellipse([.195 * W, .195 * W, .805 * W, .805 * W], outline=(146, 118, 246, 255), width=42), VIOLET)
    glow(disc, lambda d: d.ellipse([.215 * W, .215 * W, .785 * W, .785 * W], outline=(226, 216, 255, 255), width=8), VIOLET)
    put(b, disc, .94, 28, (.08, -.07), 1, .62)
    x = star(.58, .43, .13, 4, .3, .4); blaze(b, x, (190, 170, 255), 9)
    return b

@icon("arcanist_cataclysm")
def _():
    b = ground(NIGHT)
    for x, y, r, s in [(.16, .82, .15, 2), (.42, .56, .22, 5), (.72, .28, .33, 7)]:
        glow(b, lambda d: d.ellipse([(x - r) * W, (y - r) * W, (x + r) * W, (y + r) * W], fill=(120, 90, 250, 150)), VIOLET, 14)
        blaze(b, star(x, y, r, 11, .5, .2, s, .28), (140, 105, 250), 12)
        put(b, tint(gem, VIOLET, .55, 1.6), r * 2.1, s * 13, (x - .5, y - .5))
    return b

# --- Patrulheiro: poderes -----------------------------------------------------------------
def dagger(base, cx, cy, a, s):
    q = lambda u, v: (cx + (math.cos(a) * u - math.sin(a) * v) * s, cy + (math.sin(a) * u + math.cos(a) * v) * s)
    shape(base, [q(-.62, -.07), q(-.18, -.07), q(-.18, .07), q(-.62, .07)], (120, 76, 44, 255), None, 4)
    shape(base, [q(-.20, -.20), q(-.10, -.20), q(-.10, .20), q(-.20, .20)], (214, 170, 84, 255), None, 4)
    shape(base, [q(-.10, -.13), q(.62, -.10), q(1.0, 0), q(.62, .10), q(-.10, .13)], (168, 178, 192, 255), None, 5)
    shape(base, [q(-.08, -.10), q(.62, -.07), q(.94, 0), q(-.08, 0)], (236, 242, 250, 255), None, 0)

@icon("ranger_knives")
def _():
    b = ground(WOOD)
    blaze(b, crescent(.5, .5, .20, 0, 330, .05), (170, 230, 130), 10)
    for i in range(8):
        a = TAU * i / 8 + .2; x, y = .5 + math.cos(a) * .30, .5 + math.sin(a) * .30
        glow(b, lambda d: d.line([(.5 * W, .5 * W), (x * W, y * W)], fill=(200, 255, 160, 150), width=12), (200, 255, 160), 6)
        dagger(b, x, y, a, .185)
    return b

@icon("ranger_net")
def _():
    b = ground(WOOD)
    glow(b, lambda d: d.ellipse([.12 * W, .12 * W, .88 * W, .88 * W], fill=(160, 210, 110, 70)), (160, 210, 110), 20)
    hub = (.50, .40); knots = [[(hub[0] + math.cos(TAU * s / 10 + .15) * r * (1.0 + .05 * (s % 2)), hub[1] + r * .10 + math.sin(TAU * s / 10 + .15) * r * .96) for s in range(10)] for r in (.13, .25, .36, .45)]
    def ropes(d, w, c):
        for s in range(10):
            d.line([(hub[0] * W, hub[1] * W)] + [(k[s][0] * W, k[s][1] * W) for k in knots], fill=c, width=w)
        for k in knots:
            for s in range(10):
                (x0, y0), (x1, y1) = k[s], k[(s + 1) % 10]; mx, my = (x0 + x1) / 2 * .94 + hub[0] * .06, (y0 + y1) / 2 * .94 + hub[1] * .06
                d.line([(x0 * W, y0 * W), (mx * W, my * W), (x1 * W, y1 * W)], fill=c, width=w, joint="curve")
    glow(b, lambda d: ropes(d, 15, INK), INK); glow(b, lambda d: ropes(d, 8, (206, 172, 112, 255)), (206, 172, 112)); glow(b, lambda d: ropes(d, 2, (246, 224, 170, 255)), (246, 224, 170))
    for x, y in knots[-1]:
        ball(b, min(max(x, .05), .95), min(max(y, .05), .95), .042, (136, 142, 154), 4)
    return b

@icon("ranger_venom")
def _():
    b = ground(WOOD)
    rnd = random.Random(4)
    for _i in range(16):
        x, y, r = rnd.uniform(.05, .95), rnd.uniform(.55, .98), rnd.uniform(.10, .19)
        glow(b, lambda d: d.ellipse([(x - r) * W, (y - r) * W, (x + r) * W, (y + r) * W], fill=(96, 160, 44, 90)), (96, 160, 44), 9)
    t = lambda x, y: (.5 + (x * .94 + y * .34), .52 + (-x * .34 + y * .94))
    glow(b, lambda d: d.ellipse([.24 * W, .30 * W, .82 * W, .88 * W], fill=(150, 240, 60, 150)), (150, 240, 60), 24)
    cx, cy = t(0, .10)
    ball(b, cx, cy, .25, (112, 186, 46), 7)
    shape(b, [t(-.08, -.36), t(.08, -.36), t(.085, -.12), t(-.085, -.12)], (178, 206, 172, 255), None, 6)
    shape(b, [t(-.11, -.40), t(.11, -.40), t(.11, -.34), t(-.11, -.34)], (206, 226, 200, 255), None, 5)
    shape(b, [t(-.065, -.50), t(.065, -.50), t(.075, -.40), t(-.075, -.40)], (150, 104, 62, 255), None, 5)
    for x, y, r in [(-.08, .14, .035), (.06, .04, .025), (.09, .18, .045), (-.02, .24, .025)]:
        ball(b, *t(x, y), r, (200, 250, 110), 2)
    return b

@icon("ranger_falcon")
def _():
    art = load("druid_skyclaw").transpose(Image.FLIP_LEFT_RIGHT)      # a mesma ave, em ferrugem e luz de tarde
    a = np.asarray(art).astype(float); g = a.mean(2, keepdims=True) / 255
    yellow = np.clip((a[..., :1] - a[..., 2:] - 40) / 60, 0, 1)
    warm = np.clip(g ** .85 * np.array([330, 215, 130]) + np.array([10, 8, 4]), 0, 255)
    b = Image.fromarray(np.clip(warm * (1 - yellow) + a * yellow, 0, 255).astype("uint8")).convert("RGBA")
    return b

@icon("ranger_cluster")
def _():
    b = ground([(78, 44, 24), (18, 10, 8)])
    blaze(b, star(.52, .56, .50, 13, .62, .1, 6, .25), (255, 120, 30), 24)
    glow(b, lambda d: d.ellipse([.2 * W, .24 * W, .84 * W, .88 * W], fill=(120, 40, 10, 170)), (120, 40, 10), 26)
    for x, y, r in [(.30, .36, .15), (.70, .38, .14), (.50, .68, .19)]:
        def fuse(d, w, c): d.line([((x + r * .5) * W, (y - r * .8) * W), ((x + r * .9) * W, (y - r * 1.25) * W), ((x + r * 1.3) * W, (y - r * 1.2) * W)], fill=c, width=w, joint="curve")
        glow(b, lambda d: fuse(d, 13, INK), INK); glow(b, lambda d: fuse(d, 6, (214, 178, 116, 255)), (214, 178, 116))
        ball(b, x, y, r, (76, 80, 92), 6)
        blaze(b, star(x + r * 1.3, y - r * 1.2, .06, 6, .4), (255, 190, 70), 7)
    return b

# --- Druida: poderes ----------------------------------------------------------------------
def thorn(base, cx, cy, a, s, bend=.18):
    q = lambda u, v: (cx + (math.cos(a) * u - math.sin(a) * v) * s, cy + (math.sin(a) * u + math.cos(a) * v) * s)
    shape(base, [q(0, -.16), q(.45, -.13 + bend * .5), q(1.0, bend), q(.45, .12 + bend * .5), q(0, .16)], (118, 88, 54, 255), None, 5)
    shape(base, [q(.02, -.12), q(.45, -.09 + bend * .5), q(.96, bend), q(.40, .0 + bend * .4)], (186, 158, 98, 255), None, 0)

def leaf(base, x, y, a, s, col=(134, 210, 78, 255)):
    q = lambda u, v: (x + (math.cos(a) * u - math.sin(a) * v) * s, y + (math.sin(a) * u + math.cos(a) * v) * s)
    shape(base, [q(0, 0), q(.35, -.24), q(.7, -.2), q(1.1, 0), q(.7, .2), q(.35, .24)], col, None, 4)
    glow(base, lambda d: d.line([tuple(c * W for c in q(0, 0)), tuple(c * W for c in q(1, 0))], fill=(58, 112, 40, 255), width=3), (58, 112, 40))

@icon("druid_thornburst")
def _():
    b = ground(MOSS)
    blaze(b, star(.5, .5, .46, 12, .5, .1, 2, .1), (110, 200, 70), 18)
    glow(b, lambda d: d.ellipse([.16 * W, .16 * W, .84 * W, .84 * W], fill=(20, 44, 16, 200)), (20, 44, 16), 22)
    for i in range(12):
        a = TAU * i / 12
        thorn(b, .5 + math.cos(a) * .15, .5 + math.sin(a) * .15, a, .33 if i % 2 == 0 else .25)
    for i in range(6):
        leaf(b, .5, .5, TAU * i / 6 + .3, .15)
    ball(b, .5, .5, .055, (226, 226, 110), 4)
    return b

@icon("druid_swarm")
def _():
    b = ground(MOSS)
    for k in range(3):
        blaze(b, crescent(.5, .5, .46 - k * .13, 40 + k * 120, 250 + k * 120, .022), (170, 220, 90), 7)
    def wasp(x, y, a, s):
        q = lambda u, v: (x + (math.cos(a) * u - math.sin(a) * v) * s, y + (math.sin(a) * u + math.cos(a) * v) * s)
        oval = lambda u, v, ru, rv: [q(u + ru * math.cos(t / 20 * TAU), v + rv * math.sin(t / 20 * TAU)) for t in range(20)]
        for side in (-1, 1):
            wing = [q(.05, 0)] + [q(-.18 + .34 * math.cos(t), side * (.50 + .32 * math.sin(t))) for t in np.linspace(0, TAU, 14)]
            shape(b, wing, (222, 240, 236, 190), None, 3)
        shape(b, oval(-.42, 0, .46, .24), (246, 182, 44, 255), None, 5)
        for u in (-.72, -.50, -.28):
            shape(b, [q(u - .05, -.20), q(u + .05, -.22), q(u + .05, .22), q(u - .05, .20)], (44, 28, 18, 255), None, 0)
        shape(b, [q(-.84, -.06), q(-1.12, 0), q(-.84, .06)], (44, 28, 18, 255), None, 2)
        shape(b, oval(.16, 0, .20, .19), (92, 60, 30, 255), None, 4)
        shape(b, oval(.44, 0, .15, .16), (246, 182, 44, 255), None, 4)
    for x, y, a, s in [(.62, .36, -.6, .27), (.30, .56, .4, .22), (.68, .72, -2.6, .20), (.24, .20, 1.9, .16), (.86, .16, -1.1, .13), (.10, .86, -.8, .13)]:
        wasp(x, y, a, s)
    return b

roots = cut("druid_rootline", 18, 50)

@icon("druid_strangle")
def _():
    b = ground(MOSS)
    glow(b, lambda d: d.ellipse([.26 * W, .22 * W, .74 * W, .78 * W], fill=(130, 240, 110, 150)), (130, 240, 110), 26, 2)
    ball(b, .5, .66, .24, (58, 66, 60), 5); ball(b, .5, .30, .17, (66, 74, 66), 5)      # um bicho preso até o pescoço
    for s in (-1, 1):
        shape(b, [(.5 + s * .07, .17), (.5 + s * .17, .06), (.5 + s * .155, .24)], (58, 66, 60, 255), None, 5)
        shape(b, [(.5 + s * .03, .32), (.5 + s * .12, .26), (.5 + s * .10, .34)], (255, 214, 110, 255), (255, 190, 60), 0, 5)
    for k, (turn, y) in enumerate([(0, .84), (.2, .68), (-.18, .52)]):
        def coil(d, w, c, k=k, y=y, turn=turn):
            pts = [((.5 + .30 * math.cos(t)) * W, (y + .075 * math.sin(t) + turn * .30 * math.cos(t)) * W) for t in np.linspace(.0, math.pi, 30)]
            d.line(pts, fill=c, width=w, joint="curve")
        glow(b, lambda d: coil(d, 44, INK), INK); glow(b, lambda d: coil(d, 32, (92, 126, 54, 255)), (92, 126, 54)); glow(b, lambda d: coil(d, 9, (170, 214, 98, 255)), (170, 214, 98), 1)
        for t in (.5, 1.2, 1.9, 2.6):
            x, yy = .5 + .30 * math.cos(t), y + .075 * math.sin(t) + turn * .30 * math.cos(t)
            thorn(b, x, yy, .9 if t < 1.5 else 2.2, .10, 0)
    for x, s in [(.10, -1), (.90, 1)]:
        for r in range(2):
            thorn(b, x + s * r * .02, 1.02, -math.pi / 2 - s * (.25 + r * .3), .55 - r * .15, -s * .3)
    leaf(b, .20, .40, -2.2, .16); leaf(b, .80, .60, -.6, .16); leaf(b, .74, .28, -.9, .13)
    return b

@icon("druid_moonbeam")
def _():
    b = ground([(30, 48, 76), (8, 12, 26)], (0, -.4))
    glow(b, lambda d: d.polygon([(.40 * W, .22 * W), (.60 * W, .22 * W), (.84 * W, .92 * W), (.16 * W, .92 * W)], fill=(170, 215, 255, 150)), MOON, 12, 2)
    glow(b, lambda d: d.polygon([(.46 * W, .22 * W), (.54 * W, .22 * W), (.64 * W, .92 * W), (.36 * W, .92 * W)], fill=(235, 246, 255, 170)), MOON, 7)
    glow(b, lambda d: d.ellipse([.12 * W, .82 * W, .88 * W, .99 * W], fill=(190, 225, 255, 200)), MOON, 9)
    glow(b, lambda d: d.ellipse([.18 * W, .85 * W, .82 * W, .97 * W], outline=(240, 250, 255, 255), width=6), MOON, 1)
    glow(b, lambda d: d.ellipse([.28 * W, .02 * W, .72 * W, .46 * W], fill=(150, 205, 255, 200)), MOON, 18, 2)
    shape(b, crescent(.52, .24, .20, 60, 300, .15), (238, 246, 255, 255), MOON, 5, 10)
    sparks(b, (230, 244, 255), 20, 11, (.5, .62), .08, .40)
    return b

charge = cut("druid_bullrush", 20, 56)
tiger = cut("druid_form_tiger", 20, 60)

@icon("druid_stampede")
def _():
    b = ground(MOSS)
    for y in (.16, .30, .62, .78):
        blaze(b, dash((-.05, y), (.62, y + .03), .014), (100, 220, 130), 8)
    ghost = lambda art: tint(art, (120, 245, 160), .72, 1.7)
    put(b, ghost(charge), .82, 0, (-.24, -.17), .7, 1, False)
    glow(b, lambda d: d.ellipse([.24 * W, .24 * W, 1.0 * W, .98 * W], fill=(90, 230, 130, 110)), JADE, 26)
    put(b, ghost(charge), 1.0, 0, (.08, .10))
    return b

# --- Golpes básicos -----------------------------------------------------------------------
@icon("guardian_basic_skewer")
def _():
    b = ground(BROWN)
    glow(b, lambda d: d.polygon([(0, 0), (.16 * W, 0), (W, .90 * W), (W, W), (.90 * W, W), (0, .16 * W)], fill=(255, 200, 90, 170)), GOLD, 16, 2)
    ring = Image.new("RGBA", (W, W)); d = ImageDraw.Draw(ring)
    for k, r in [(.34, .28), (.52, .21), (.70, .14)]:
        d.ellipse([(k - r * .3) * W, (.5 - r) * W, (k + r * .3) * W, (.5 + r) * W], outline=(255, 232, 160, 235), width=7)
    b.alpha_composite(ring.rotate(-45, Image.BICUBIC))
    put(b, blade, 1.02, 0, (.02, .02))
    blaze(b, star(.90, .90, .09, 4, .25, .78), GOLD, 8)
    return b

@icon("guardian_basic_windblade")
def _():
    b = ground(BROWN)
    put(b, blade, .62, 90, (-.24, .24))
    for r, w, x in [(.30, .08, .34), (.42, .11, .40), (.56, .14, .46)]:
        blaze(b, crescent(x - .22, 1 - x + .22, r, -100, 10, w), (255, 190, 80), 12)
    return b

@icon("guardian_basic_dervish")
def _():
    b = ground(SLATE)
    blaze(b, crescent(.5, .5, .47, 20, 190, .10), (110, 180, 255), 14); blaze(b, crescent(.5, .5, .47, 200, 370, .10), (110, 180, 255), 14)
    blaze(b, crescent(.5, .5, .30, 100, 260, .05), (110, 180, 255), 8); blaze(b, crescent(.5, .5, .30, 280, 440, .05), (110, 180, 255), 8)
    put(b, blade, .56, 45, (.0, -.17)); put(b, blade, .56, 225, (.0, .17))
    return b

@icon("guardian_basic_crossblade")
def _():
    b = ground(SLATE)
    for x0, y0, k, f in [(.20, .80, .42, 110), (.36, .64, .68, 170), (.60, .40, 1.0, 255)]:      # o X que avança e cresce
        for t in (.785 + .0, -.785):
            c, n = math.cos(t), math.sin(t)
            pts = [(x0 + (x * c - y * n) * k, y0 + (x * n + y * c) * k) for x, y in [(-.44, 0), (.04, -.06), (.44, 0), (.04, .06)]]
            if f == 255:
                blaze(b, pts, (120, 190, 255), 16)
            else:
                glow(b, lambda d: d.polygon([(x * W, y * W) for x, y in pts], fill=(130, 195, 255, f)), (130, 195, 255), 4)
    sparks(b, (220, 238, 255), 14, 6, (.57, .43))
    return b

ELEMENTS = [("", [(28, 58, 92), (6, 14, 28)], (110, 205, 255)), ("_fire", [(88, 34, 18), (22, 8, 6)], (255, 130, 40)), ("_thunder", [(84, 62, 16), (20, 14, 6)], (255, 214, 80))]
for suffix, tones, hot in ELEMENTS:
    @icon("arcanist_basic_dart" + suffix)
    def _(tones=tones, hot=hot):
        b = ground(tones)
        for x, y, s in [(.30, .28, .34), (.76, .60, .34), (.56, .42, .50)]:
            c = s * .7071
            blaze(b, dash((x - c * 1.05, y + c * 1.05), (x + c * .55, y - c * .55), .016), hot, 9)
            q = lambda u, v: (x + (u + v) * .7071 * s, y + (-u + v) * .7071 * s)
            shape(b, [q(-.25, 0), q(.2, -.13), q(.95, 0), q(.2, .13)], tuple(min(k + 60, 255) for k in hot) + (255,), hot, 5, 10)
            shape(b, [q(-.2, 0), q(.2, -.09), q(.88, 0)], (255, 255, 246, 255), None, 0)
        return b

    @icon("arcanist_basic_blast" + suffix)
    def _(tones=tones, hot=hot, suffix=suffix):
        b = ground(tones, (0, .4))
        glow(b, lambda d: d.ellipse([.02 * W, .66 * W, .98 * W, .98 * W], fill=hot + (150,)), hot, 16, 2)
        glow(b, lambda d: d.ellipse([.06 * W, .70 * W, .94 * W, .96 * W], outline=(255, 250, 225, 255), width=7), hot, 1)
        fan = []
        for i in range(9):
            a = math.pi + math.pi * (i + .5) / 9; r = (.62 if i % 2 == 0 else .46) * (1 if suffix else .95)
            fan.append((a, r))
        for a, r in sorted(fan, key=lambda k: k[1]):
            q = lambda u, v: (.5 + math.cos(a) * u * r - math.sin(a) * v * r, .82 + math.sin(a) * u * r + math.cos(a) * v * r)
            if suffix == "_thunder":
                blaze(b, [q(0, -.05), q(.38, -.10), q(.34, .0), q(.70, -.05), q(.64, .03), q(1.05, 0), q(.55, .12), q(.60, .05), q(.22, .12)], hot, 9)
            elif suffix == "_fire":
                blaze(b, [q(0, -.14), q(.35, -.20), q(.70, -.06), q(1.05, -.10), q(.80, .08), q(.45, .20), q(0, .14)], hot, 10)
            else:
                shape(b, [q(0, -.11), q(.60, -.13), q(1.05, 0), q(.60, .13), q(0, .11)], (124, 206, 250, 255), hot, 5, 8)
                shape(b, [q(0, -.09), q(.60, -.10), q(1.0, 0), q(0, 0)], (232, 250, 255, 255), None, 0)
        blaze(b, star(.5, .82, .15, 8, .5), hot, 10)
        return b

bow = cut("ranger_attack", 18, 60)
arrow = keep(bow, [(.07, .80), (.70, .20), (.72, .08), (.95, .08), (.93, .34), (.80, .31), (.20, .94), (.07, .94)])

@icon("ranger_basic_splinter")
def _():
    b = ground(WOOD)
    blaze(b, star(.70, .30, .30, 11, .42, .1, 3, .3), (255, 170, 80), 16)
    put(b, arrow, .92, 0, (-.12, .12))
    rnd = random.Random(8)
    for i in range(9):
        a = TAU * i / 9 + .2; r = rnd.uniform(.24, .34); x, y = .70 + math.cos(a) * r, .30 + math.sin(a) * r
        s = rnd.uniform(.06, .10); q = lambda u, v: (x + (math.cos(a) * u - math.sin(a) * v) * s, y + (math.sin(a) * u + math.cos(a) * v) * s)
        shape(b, [q(-.7, -.25), q(.3, -.35), q(1, 0), q(.1, .35)], (190, 176, 160, 255), None, 4)
    return b

@icon("ranger_basic_piercer")
def _():
    b = ground(WOOD)
    glow(b, lambda d: d.polygon([(0, W), (0, .86 * W), (.86 * W, .10 * W), (.92 * W, .16 * W), (.14 * W, W)], fill=(150, 230, 240, 170)), (150, 230, 240), 12, 2)
    disc = Image.new("RGBA", (W, W)); d = ImageDraw.Draw(disc)
    for k in (.24, .46, .68):
        d.ellipse([(k - .075) * W, .27 * W, (k + .075) * W, .73 * W], fill=(120, 84, 50, 255), outline=INK, width=6)
        d.ellipse([(k - .055) * W, .33 * W, (k + .055) * W, .67 * W], outline=(196, 200, 210, 255), width=6)
        d.ellipse([(k - .03) * W, .43 * W, (k + .03) * W, .57 * W], fill=(24, 16, 12, 255))
    b.alpha_composite(disc.rotate(45, Image.BICUBIC))
    put(b, arrow, 1.12, 0, (.01, -.01))
    return b

guns = cut("ranger_attack_guns", 16, 50)
gun = keep(guns, [(.03, .5), (.5, .17), (.76, .09), (.80, .20), (.62, .42), (.24, .64), (.03, .66)])      # sem o clarão

@icon("ranger_basic_buckshot")
def _():
    b = ground([(30, 78, 88), (8, 24, 30)])
    put(b, gun, .84, 0, (-.18, .40)); put(b, gun, .84, 0, (-.18, .22))
    blaze(b, star(.60, .50, .17, 9, .45, .2, 5, .2), (255, 150, 50), 12)
    for i in range(6):
        a = -.75 - .62 + i * .25; r = .42 if i % 2 else .34; x, y = .55 + math.cos(a) * r, .52 + math.sin(a) * r
        blaze(b, dash((.55 + math.cos(a) * .12, .52 + math.sin(a) * .12), (x, y), .014), (255, 190, 90), 6)
        ball(b, x, y, .04, (200, 170, 120), 4)
    return b

@icon("ranger_basic_deadeye")
def _():
    b = ground([(30, 78, 88), (8, 24, 30)])
    put(b, gun, 1.0, 0, (-.10, .42)); blaze(b, star(.71, .53, .09, 7, .45, .2, 5, .2), (255, 150, 50), 9)
    def reticle(d, w, c):
        d.ellipse([.42 * W, .08 * W, .90 * W, .56 * W], outline=c, width=w)
        d.ellipse([.55 * W, .21 * W, .77 * W, .43 * W], outline=c, width=max(w - 3, 2))
        for x0, y0, x1, y1 in [(.66, .02, .66, .20), (.66, .44, .66, .62), (.36, .32, .54, .32), (.78, .32, .96, .32)]:
            d.line([(x0 * W, y0 * W), (x1 * W, y1 * W)], fill=c, width=w)
    glow(b, lambda d: reticle(d, 14, (255, 90, 50, 255)), (255, 90, 50), 9, 2); glow(b, lambda d: reticle(d, 7, (255, 214, 160, 255)), (255, 214, 160), 1)
    blaze(b, star(.66, .32, .07, 4, .3), (255, 170, 80), 8)
    return b

@icon("druid_basic_thornfan")
def _():
    b = ground(MOSS)
    for i in range(5):
        a = -.785 + (i - 2) * .34
        blaze(b, dash((.10, .90), (.10 + math.cos(a) * .55, .90 + math.sin(a) * .55), .02), (110, 210, 80), 8)
        thorn(b, .10 + math.cos(a) * .42, .90 + math.sin(a) * .42, a, .46 if i == 2 else .40, 0)
    for a in (-.2, -.785, -1.4):
        leaf(b, .08, .92, a, .26)
    return b

@icon("druid_basic_stone")
def _():
    b = ground(MOSS)
    for o in (-.16, 0, .16):
        glow(b, lambda d: d.polygon([((.02 + o) * W, (.98 + o) * W), ((.46 + o) * W, (.42 + o) * W), ((.58 + o) * W, (.54 + o) * W)], fill=(200, 180, 140, 130)), (200, 180, 140), 9)
    rock(b, .60, .40, .30)
    for x, y, a in [(.42, .20, -.3), (.52, .14, .2), (.66, .12, .5), (.40, .32, -.9)]:
        leaf(b, x, y, a, .15)
    for x, y, s in [(.22, .66, .05), (.34, .84, .04), (.12, .84, .03)]:
        rock(b, x, y, s)
    return b


for name, fn in MADE:
    if not ONLY or name in ONLY:
        art = fn()
        if name.startswith("arcanist_") and "_basic_" not in name:
            for suffix, hue, strong in HUES:
                save(element(art, hue, strong), name + suffix)
        else:
            save(art, name)

"""Ícones das duas espadas do Guardião (assets/ui/skills/guardian_*.png), feitos por código.
A espada é um retrato do modelo do jogo (tools/icons/guardian_sword.png, ponta para baixo).
Uso: python tools/make_blade_icons.py"""
import math
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets/ui/skills"
N = 768
BLUE, GOLD = (96, 170, 255), (255, 190, 70)
SWORD = Image.open(ROOT / "tools/icons/guardian_sword.png").convert("RGBA")
SWORD = SWORD.crop(SWORD.getbbox())


def back(glow, center=(.5, .55), power=.75):
    yy, xx = np.mgrid[0:N, 0:N] / N
    d = np.hypot(xx - center[0], yy - center[1])
    v = np.exp(-(d / .33) ** 2)[..., None] * power
    grain = (np.sin(xx * 31 + yy * 17) * np.sin(yy * 23 - xx * 9))[..., None] * 5
    return Image.fromarray(np.clip(np.array([8, 12, 28]) + grain + v * np.array(glow), 0, 255).astype("uint8")).convert("RGBA")


def arc(cx, cy, rx, ry, a0, a1, width, tilt=0.):
    """Meia-lua: larga no meio, afinando nas pontas."""
    out, inn = [], []
    for i in range(61):
        t = i / 60
        a = math.radians(a0 + (a1 - a0) * t)
        w = width * math.sin(math.pi * t) ** .7
        for side, k in ((out, 0.), (inn, w)):
            x, y = (rx - k) * math.cos(a), (ry - k * ry / rx) * math.sin(a)
            side.append((cx + x * math.cos(tilt) - y * math.sin(tilt), cy + x * math.sin(tilt) + y * math.cos(tilt)))
    return out + inn[::-1]


def streak(a, b, width):
    dx, dy = b[0] - a[0], b[1] - a[1]
    l = math.hypot(dx, dy)
    nx, ny = -dy / l * width, dx / l * width
    m = (a[0] + dx * .6, a[1] + dy * .6)
    return [a, (m[0] + nx, m[1] + ny), b, (m[0] - nx, m[1] - ny)]


def light(img, shapes, color, blur=26):
    """Forma branca com brilho colorido em volta."""
    mask = Image.new("L", (N, N))
    d = ImageDraw.Draw(mask)
    for s in shapes:
        d.polygon(s, fill=255)
    halo = np.asarray(mask.filter(ImageFilter.GaussianBlur(blur))).astype(float) / 255
    edge = np.asarray(mask.filter(ImageFilter.GaussianBlur(3))).astype(float) / 255
    core = np.asarray(mask.filter(ImageFilter.MinFilter(15)).filter(ImageFilter.GaussianBlur(5))).astype(float) / 255
    a = np.asarray(img.convert("RGB")).astype(float)
    a += halo[..., None] * np.array(color) * 1.1
    a = a * (1 - edge[..., None] * .9) + np.array([min(c + 60, 255) for c in color]) * edge[..., None] * .9
    a = a * (1 - core[..., None]) + 255 * core[..., None]
    return Image.fromarray(np.clip(a, 0, 255).astype("uint8")).convert("RGBA")


def sword(img, x, y, length, angle, glow=BLUE, ghost=1.):
    """angle: para onde a ponta aponta (0 = baixo, sentido anti-horário)."""
    k = length / SWORD.height
    s = SWORD.resize((int(SWORD.width * k * 1.25), int(length)), Image.LANCZOS)
    rgb = ImageEnhance.Contrast(ImageEnhance.Brightness(s.convert("RGB")).enhance(1.15)).enhance(1.2)
    rgb.putalpha(s.getchannel("A").point(lambda v: int(v * ghost)))
    s = rgb.rotate(angle, expand=True, resample=Image.BICUBIC)
    layer = Image.new("RGBA", (N, N))
    layer.paste(s, (int(x - s.width / 2), int(y - s.height / 2)))
    alpha = layer.getchannel("A")
    halo = Image.new("RGBA", (N, N), glow + (0,))
    halo.putalpha(alpha.filter(ImageFilter.GaussianBlur(22)).point(lambda v: int(v * .7)))
    dark = Image.new("RGBA", (N, N), (6, 9, 22, 0))
    dark.putalpha(alpha.filter(ImageFilter.MaxFilter(11)))
    img = Image.alpha_composite(img, halo)
    if ghost == 1.:
        img = Image.alpha_composite(img, dark)
    return Image.alpha_composite(img, layer)


def sparks(img, seed, color, count=26):
    rng = np.random.default_rng(seed)
    shapes = []
    for _ in range(count):
        a, r = rng.uniform(0, math.tau), rng.uniform(190, 400)
        x, y = N / 2 + math.cos(a) * r, N / 2 + math.sin(a) * r
        l = rng.uniform(14, 44)
        shapes.append(streak((x, y), (x + math.cos(a) * l, y + math.sin(a) * l), rng.uniform(3, 6)))
    return light(img, shapes, color, 10)


def save(img, name):
    img.convert("RGB").resize((192, 192), Image.LANCZOS).save(OUT / f"guardian_{name}.png")


def main():
    # Corte Cruzado
    i = light(back(BLUE), [streak((90, 110), (690, 670), 38), streak((680, 110), (80, 670), 38)], BLUE)
    i = sword(sword(i, 300, 330, 560, 45), 468, 330, 560, -45)
    save(sparks(i, 1, GOLD), "crosscut")

    # Passo Cortante
    i = light(back(BLUE, (.7, .5)), [streak((-40, y), (x, y - 70), w) for y, x, w in ((250, 520, 15), (380, 600, 24), (520, 560, 18), (640, 420, 11))], BLUE)
    i = sword(sword(i, 330, 520, 470, 98, ghost=.35), 430, 330, 640, 98)
    save(sparks(i, 2, BLUE, 14), "bladestep")

    # Ciclone Duplo
    i = light(back(BLUE), [arc(384, 384, 340, 210, 10, 170, 74, -.35), arc(384, 384, 340, 210, 190, 350, 74, -.35), arc(384, 400, 220, 120, 30, 200, 34, -.35)], BLUE)
    i = sword(sword(i, 235, 455, 400, -70), 535, 310, 400, 110)
    save(i, "cyclone")

    # Lâmina Lançada
    i = light(back(GOLD, (.68, .7), .6), [arc(330, 420, 330, 330, 190, 300, 60), streak((40, 90), (560, 580), 26)], BLUE)
    i = sword(i, 440, 450, 620, 45)
    save(sparks(i, 4, GOLD, 18), "bladethrow")

    # Dança das Lâminas
    star = [(384 + 330 * math.cos(math.radians(-90 + 144 * k)), 400 + 330 * math.sin(math.radians(-90 + 144 * k))) for k in range(6)]
    i = light(back(BLUE, power=.9), [streak(star[k], star[k + 1], 19) for k in range(5)], BLUE)
    i = sword(sword(i, 325, 400, 470, 24), 443, 400, 470, -24)
    save(sparks(i, 5, GOLD), "bladedance")

    # Rompante (Q)
    i = light(back(GOLD, power=.95), [streak((384 + 120 * math.cos(a), 384 + 120 * math.sin(a)), (384 + 400 * math.cos(a), 384 + 400 * math.sin(a)), 24)
                                     for a in (math.tau * k / 10 + .16 for k in range(10))], GOLD)
    i = sword(sword(i, 262, 400, 560, -28, GOLD), 506, 400, 560, 28, GOLD)
    save(i, "onslaught")

    # Contra-corte (botão direito)
    i = light(back(BLUE, (.5, .42)), [arc(384, 470, 330, 330, 200, 340, 56)], BLUE)
    i = sword(sword(i, 330, 420, 600, 135), 438, 420, 600, -135)
    i = light(i, [streak((384, 170), (384, 470), 26), streak((230, 330), (540, 330), 20)], GOLD, 40)
    save(sparks(i, 7, GOLD, 16), "counter")


if __name__ == "__main__":
    main()

"""Ícones (assets/ui/skills/arcanist_*.png) e sons do Arcanista de raio, feitos por código.
Uso: python tools/make_thunder_assets.py"""
import math, random, wave
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets/ui/skills"
TEX = ROOT / "assets/vfx/cc0_textures"
SFX = ROOT / "assets/audio/packs/magic_thunder"
RAMP = [(0, (7, 9, 20)), (.2, (26, 32, 62)), (.42, (120, 100, 70)), (.6, (246, 196, 60)), (.8, (255, 236, 140)), (1, (255, 255, 246))]


def ramp(v):
    xs = [r[0] for r in RAMP]
    return Image.fromarray(np.stack([np.interp(v, xs, [r[1][c] for r in RAMP]) for c in range(3)], -1).astype("uint8"))


def recolor(src, dst):
    a = np.asarray(Image.open(OUT / f"arcanist_{src}.png").convert("RGB")).astype(float) / 255
    ramp(np.clip(a @ [.3, .5, .2] * 1.08 - .02, 0, 1)).save(OUT / f"arcanist_{dst}.png")


def zig(a, b, rough=.16):
    pts, push = [a, b], math.dist(a, b) * rough
    for _ in range(3):
        new = []
        for p, q in zip(pts, pts[1:]):
            new += [p, ((p[0] + q[0]) / 2 + random.uniform(-push, push), (p[1] + q[1]) / 2 + random.uniform(-push, push))]
        pts, push = new + [pts[-1]], push * .5
    return pts


def paint(dst, bolts, stamps=()):
    """bolts: (de, até, largura); stamps: (textura, x, y, tamanho, força)"""
    S = 4
    yy, xx = np.mgrid[0:192, 0:192]
    v = .24 * np.exp(-((xx - 96) ** 2 + (yy - 100) ** 2) / 5200)
    for name, x, y, size, gain in stamps:
        a = np.asarray(Image.open(TEX / f"{name}.png").convert("RGBA").resize((size, size), Image.LANCZOS)).astype(float) / 255
        layer = Image.new("L", (192, 192))
        layer.paste(Image.fromarray((a[..., 3] * a[..., :3].mean(-1) * 255).astype("uint8")), (int(x - size / 2), int(y - size / 2)))
        v += np.asarray(layer).astype(float) / 255 * gain
    edge, core = (Image.new("L", (192 * S, 192 * S)) for _ in range(2))
    de, dc = ImageDraw.Draw(edge), ImageDraw.Draw(core)
    for a, b, w in bolts:
        line = zig(a, b)
        for i, (p, q) in enumerate(zip(line, line[1:])):
            k = 1 - .65 * i / len(line)
            for d, m in ((de, 1), (dc, .45)):
                r = w * k * m * S / 2
                d.line([(p[0] * S, p[1] * S), (q[0] * S, q[1] * S)], fill=255, width=max(int(r * 2), 1))
                d.ellipse([q[0] * S - r, q[1] * S - r, q[0] * S + r, q[1] * S + r], fill=255)
    e, c = (np.asarray(i.resize((192, 192), Image.LANCZOS)).astype(float) / 255 for i in (edge, core))
    glow = np.asarray(Image.fromarray((e * 255).astype("uint8")).filter(ImageFilter.GaussianBlur(11))).astype(float) / 255
    v = np.clip(v + glow * .5, 0, .5)
    ramp(np.clip(np.maximum(v, np.maximum(e * .66, c)), 0, 1)).save(OUT / f"arcanist_{dst}.png")


def around(n, r0, r1, w, turn=0.):
    return [((96 + r0 * math.cos(t), 96 + r0 * math.sin(t)), (96 + r1 * math.cos(t), 96 + r1 * math.sin(t)), w)
            for t in (turn + math.tau * i / n for i in range(n))]


random.seed(7)
recolor("beam", "chain")
recolor("barrier", "static")
paint("thunderclap", [((118, -6), (92, 150), 17), ((104, 66), (150, 112), 7), ((100, 84), (52, 118), 7)]
      + [((92, 152), (x, y), 7) for x, y in ((20, 172), (56, 186), (134, 184), (174, 166))], [("star_07", 92, 150, 120, .5)])
paint("boltstep", [((6, 128), (178, 62), 18), ((14, 160), (120, 112), 7), ((40, 84), (150, 40), 7), ((178, 62), (150, 104), 7)],
      [("star_07", 170, 66, 110, .5)])
paint("storm", [((46, 44), (30, 176), 11), ((98, 40), (104, 184), 15), ((150, 46), (164, 172), 11)],
      [("smoke_01", x, 34, 120, .75) for x in (30, 80, 120, 168)])
paint("discharge", around(8, 14, 90, 11, .2) + around(8, 50, 88, 5, .6), [("light_01", 96, 96, 130, .6)])

# --- sons -------------------------------------------------------------------------
RATE = 44100
rng = np.random.default_rng(5)


def low(x, cut):
    f = np.fft.rfft(x)
    f /= 1 + (np.fft.rfftfreq(len(x), 1 / RATE) / cut) ** 4
    return np.fft.irfft(f, len(x))


def save(name, x, peak):
    x = x / np.abs(x).max() * peak
    x[-600:] *= np.linspace(1, 0, 600)
    SFX.mkdir(parents=True, exist_ok=True)
    with wave.open(str(SFX / f"{name}.wav"), "wb") as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE)
        f.writeframes((x * 32767).astype("<i2").tobytes())


for i, (secs, tone) in enumerate([(.28, 95), (.34, 120), (.24, 140)], 1):
    t = np.arange(int(RATE * secs)) / RATE
    gate = np.repeat(rng.random(len(t) // 260 + 1), 260)[:len(t)] ** 2       # estalos irregulares
    buzz = np.sign(np.sin(math.tau * tone * t + 3 * np.sin(math.tau * 31 * t))) * .4
    save(f"zap_{i}", low((rng.normal(size=len(t)) * .7 + buzz) * gate, 6500) * np.exp(-t * 13), .55)
for i, secs in enumerate([1.5, 1.8], 1):
    t = np.arange(int(RATE * secs)) / RATE
    noise = rng.normal(size=len(t))
    crack = low(noise, 7000) * np.exp(-t * 26) * (1 + 2 * (np.repeat(rng.random(len(t) // 400 + 1), 400)[:len(t)] > .6))
    roll = low(noise, 150)
    roll = roll / np.abs(roll).max() * np.exp(-t * 2.6) * (.7 + .3 * np.sin(math.tau * (3 + i) * t))
    save(f"thunder_{i}", crack / np.abs(crack).max() * .8 + roll * .9, .8)

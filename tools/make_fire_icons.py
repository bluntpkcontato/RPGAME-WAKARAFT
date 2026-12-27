"""Ícones do Arcanista de fogo (assets/ui/skills/arcanist_*.png), 192x192.
Os três com a mesma forma do gelo são a arte do usuário recolorida; os outros
são montados com as texturas CC0 de chama. Uso: python tools/make_fire_icons.py"""
import math, random
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets/ui/skills"
TEX = ROOT / "assets/vfx/cc0_textures"
RAMP = [(0, (12, 6, 5)), (.18, (52, 17, 8)), (.42, (196, 70, 12)), (.62, (255, 140, 28)), (.82, (255, 208, 96)), (1, (255, 250, 222))]


def ramp(v):
    xs = [r[0] for r in RAMP]
    return Image.fromarray(np.stack([np.interp(v, xs, [r[1][c] for r in RAMP]) for c in range(3)], -1).astype("uint8"))


def recolor(src, dst):
    a = np.asarray(Image.open(OUT / f"arcanist_{src}.png").convert("RGB")).astype(float) / 255
    # azul puro é escuro aqui: pesa verde e vermelho para guardar os brilhos
    ramp(np.clip(a @ [.3, .5, .2] * 1.08 - .02, 0, 1)).save(OUT / f"arcanist_{dst}.png")


def paint(dst, stamps):
    """stamps: (textura, x, y, tamanho, giro, força)"""
    v = np.zeros((192, 192))
    yy, xx = np.mgrid[0:192, 0:192]
    v += .2 * np.exp(-((xx - 96) ** 2 + (yy - 110) ** 2) / 5200)
    for name, x, y, size, turn, gain in stamps:
        t = Image.open(TEX / f"{name}.png").convert("RGBA")
        a = np.asarray(t).astype(float) / 255
        t = Image.fromarray((a[..., 3] * a[..., :3].mean(-1) * 255).astype("uint8"))
        t = t.resize((size, size), Image.LANCZOS).rotate(turn, expand=True, resample=Image.BICUBIC)
        layer = Image.new("L", (192, 192))
        layer.paste(t, (int(x - t.width / 2), int(y - t.height / 2)))
        v += np.asarray(layer).astype(float) / 255 * gain
    v = np.clip(v, 0, 1)
    # bordas mais desenhadas, como as outras artes
    v = np.where(v > .3, v * .45 + np.round(v * 5) / 5 * .55, v)
    glow = np.asarray(Image.fromarray((v * 255).astype("uint8")).filter(ImageFilter.GaussianBlur(9))).astype(float) / 255
    ramp(np.clip(v + glow * .28, 0, 1)).save(OUT / f"arcanist_{dst}.png")


random.seed(4)
recolor("comet", "meteor")
recolor("barrier", "mantle")
recolor("wave", "flamering")
paint("breath", [("flame_06" if i % 2 else "flame_05", 62 + 34 * i * math.cos(math.radians(a)), 132 - 34 * i * math.sin(math.radians(a)), 120 + 34 * i, a - 90, .34)
                 for i in range(3) for a in (18, 45, 72)] + [("spark_04", 34, 158, 90, 0, .8)])
paint("firewall", [("flame_06" if i % 2 else "flame_05", 16 + 32 * i, 84 + 12 * (i % 2), 250 if i % 2 else 220, 0, .5) for i in range(6)]
      + [("flame_05", 32 * i, 138, 150, 0, .38) for i in range(7)])
paint("combustion", [("flame_05", 96 - 56 * math.sin(math.radians(a)), 96 - 56 * math.cos(math.radians(a)), 170, a, .5) for a in range(0, 360, 45)]
      + [("star_07", 96, 96, 190, 0, .9), ("light_01", 96, 96, 110, 0, .7)])

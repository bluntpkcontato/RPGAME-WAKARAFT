"""Ícones (assets/ui/skills/ranger_*.png) e sons das garruchas e minibestas do Patrulheiro.
As armas são os retratos de assets/ui/icons (tools/blender/sidearms.py --icons).
Uso: python tools/make_gun_assets.py"""
import math, wave
import numpy as np
from PIL import Image, ImageEnhance, ImageFilter
from make_blade_icons import ROOT, N, back, light, streak, arc, sparks

OUT = ROOT / "assets/ui/skills"
SFX = ROOT / "assets/audio/packs/sidearms"
AMBER, TEAL = (255, 160, 60), (90, 190, 170)
TILT = 33          # graus que o cano já sobe no retrato


def art(name):
    im = Image.open(ROOT / f"assets/ui/icons/{name}.png").convert("RGBA")
    return im.crop(im.getbbox())


PISTOL, BOW = art("gilded_pistol"), art("briar_handbow")


def gun(img, pic, x, y, size, angle, flip=False, glow=AMBER):
    """angle: para onde o cano aponta (0 = direita, anti-horário); flip espelha a arma."""
    k = size / max(pic.size)
    s = pic.resize((int(pic.width * k), int(pic.height * k)), Image.LANCZOS)
    s = s.rotate(-TILT, expand=True, resample=Image.BICUBIC)
    if flip:
        s = s.transpose(Image.FLIP_TOP_BOTTOM)
    s = s.rotate(angle, expand=True, resample=Image.BICUBIC)
    rgb = ImageEnhance.Contrast(ImageEnhance.Brightness(s.convert("RGB")).enhance(1.35)).enhance(1.15)
    rgb.putalpha(s.getchannel("A"))
    layer = Image.new("RGBA", (N, N))
    layer.paste(rgb, (int(x - s.width / 2), int(y - s.height / 2)))
    alpha = layer.getchannel("A")
    halo = Image.new("RGBA", (N, N), glow + (0,))
    halo.putalpha(alpha.filter(ImageFilter.GaussianBlur(22)).point(lambda v: int(v * .7)))
    dark = Image.new("RGBA", (N, N), (14, 9, 6, 0))
    dark.putalpha(alpha.filter(ImageFilter.MaxFilter(11)))
    return Image.alpha_composite(Image.alpha_composite(Image.alpha_composite(img, halo), dark), layer)


def star(x, y, r, n=8):
    return [streak((x, y), (x + r * (1 if k % 2 else .6) * math.cos(math.tau * k / n), y + r * (1 if k % 2 else .6) * math.sin(math.tau * k / n)), r * .1) for k in range(n)]


def save(img, name):
    img.convert("RGB").resize((192, 192), Image.LANCZOS).save(OUT / f"ranger_{name}.png")


def icons():
    # Rajada Dupla
    i = light(back(AMBER, (.75, .45)), [streak((330 + 60 * (k % 2), y), (800, y - 26), 13) for k, y in enumerate((190, 270, 350, 450, 530, 610))], AMBER)
    i = gun(gun(i, PISTOL, 250, 260, 440, 4), PISTOL, 270, 530, 440, 4)
    save(sparks(i, 11, AMBER, 16), "doubletap")
    # Ricochete
    pts = [(250, 560), (640, 420), (330, 230), (700, 110)]
    i = light(back(AMBER, (.6, .4)), [streak(a, b, 20) for a, b in zip(pts, pts[1:])] + star(640, 420, 110) + star(330, 230, 110), AMBER)
    save(gun(i, PISTOL, 200, 590, 440, 20), "ricochet")
    # Deslize Cruzado
    i = light(back(TEAL, (.5, .7)), [streak((240, 300), (-20, 250), 26), streak((528, 300), (790, 250), 26), streak((150, 660), (640, 660), 16), streak((90, 580), (520, 590), 10)], AMBER)
    i = gun(gun(i, BOW, 220, 380, 420, 172, True), BOW, 548, 380, 420, 8)
    save(i, "crossfire")
    # Tiro de Quebra
    i = light(back(AMBER, (.65, .5), .95), [streak((330, 384), (330 + 460 * math.cos(math.radians(a)), 384 + 460 * math.sin(math.radians(a))), 24) for a in range(-40, 41, 16)] + star(360, 384, 150), AMBER)
    i = gun(gun(i, PISTOL, 200, 270, 420, -8), PISTOL, 200, 520, 420, 8)
    save(sparks(i, 13, AMBER, 20), "breakshot")
    # Giro da Morte
    i = light(back(AMBER), [arc(384, 384, 345, 345, 200, 330, 52), arc(384, 384, 345, 345, 20, 150, 52)] +
              [streak((384 + 190 * math.cos(a), 384 + 190 * math.sin(a)), (384 + 330 * math.cos(a), 384 + 330 * math.sin(a)), 13) for a in (math.tau * k / 8 + .2 for k in range(8))], AMBER)
    i = gun(gun(i, PISTOL, 510, 300, 380, 40), PISTOL, 258, 468, 380, 220)
    save(i, "deathspin")
    # Tiros Marcados (Q)
    ring = [arc(470, 330, 230, 230, a, a + 74, 34) for a in (8, 98, 188, 278)]
    i = light(back(AMBER, (.6, .42), .9), ring + [streak((470, 60), (470, 230), 16), streak((470, 600), (470, 430), 16), streak((200, 330), (370, 330), 16), streak((740, 330), (570, 330), 16)] + star(470, 330, 80), AMBER)
    save(gun(i, PISTOL, 250, 560, 460, 40), "markshots")
    # Recarregar (botão direito)
    i = light(back(TEAL, power=.8), [arc(384, 384, 320, 320, -70, 215, 46), streak((620, 40), (440, 74), 34), streak((560, 160), (440, 74), 34)], AMBER)
    save(gun(i, PISTOL, 390, 410, 400, 33), "reload")


RATE = 44100
rng = np.random.default_rng(9)


def low(x, cut):
    f = np.fft.rfft(x)
    f /= 1 + (np.fft.rfftfreq(len(x), 1 / RATE) / cut) ** 4
    return np.fft.irfft(f, len(x))


def wav(name, x, peak):
    x = x / np.abs(x).max() * peak
    x[-400:] *= np.linspace(1, 0, 400)
    SFX.mkdir(parents=True, exist_ok=True)
    with wave.open(str(SFX / f"{name}.wav"), "wb") as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE)
        f.writeframes((x * 32767).astype("<i2").tobytes())


def t_of(s):
    return np.arange(int(RATE * s)) / RATE


def click(t, at, tone, decay=90.):
    u = np.clip(t - at, 0, None)
    return (np.sin(math.tau * tone * u) + .6 * np.sin(math.tau * tone * 2.76 * u) + .5 * rng.normal(size=len(t))) * np.exp(-u * decay) * (t >= at)


def sounds():
    for i, tone in enumerate((92, 78, 105), 1):       # estalo da pólvora e corpo grave curto
        t = t_of(.38)
        n = rng.normal(size=len(t))
        wav(f"gun_{i}", low(n, 5200) * np.exp(-t * 48) * 2.2 + low(n, 700) * np.exp(-t * 15) * 3 + np.sin(math.tau * tone * t * (1 - t * .8)) * np.exp(-t * 17) * .9, .72)
    for i, tone in enumerate((210, 245), 1):          # corda e batida da madeira
        t = t_of(.2)
        wav(f"handbow_{i}", np.sin(math.tau * tone * t) * np.exp(-t * 32) + low(rng.normal(size=len(t)), 3500) * np.exp(-t * 60) * 1.6 + click(t, .012, 900, 120) * .4, .55)
    for i, tone in enumerate((2300, 2900), 1):        # zunido que cai
        t = t_of(.34)
        wav(f"ricochet_{i}", np.sin(math.tau * tone * (t - t * t * .9)) * np.exp(-t * 11) + click(t, 0, 1700, 70) * .8, .4)
    t = t_of(.95)
    wav("reload", click(t, .0, 1300) + click(t, .09, 900) * .8 + low(rng.normal(size=len(t)), 2600) * np.exp(-((t - .45) / .07) ** 2) * .5 + click(t, .74, 1100) + click(t, .82, 1600), .45)
    t = t_of(.4)
    wav("reload_snap", click(t, 0, 1500, 60) + np.sin(math.tau * 1320 * t) * np.exp(-t * 9) * .7 + np.sin(math.tau * 1980 * t) * np.exp(-t * 11) * .5 * (t > .05), .5)


if __name__ == "__main__":
    icons()
    sounds()

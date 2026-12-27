"""Gera o brasão do Necromante (assets/ui/art/crest_necromancer.png) e todos os ícones de
habilidades (assets/ui/skills/necromancer_*.png) na paleta espectral verde-alma e osso."""
import math
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SKILLS_DIR = os.path.join(ROOT, "assets", "ui", "skills")
ART_DIR = os.path.join(ROOT, "assets", "ui", "art")
os.makedirs(SKILLS_DIR, exist_ok=True)
os.makedirs(ART_DIR, exist_ok=True)

W = 384
INK = (16, 22, 20, 255)
BONE = (234, 226, 204, 255)
BONE_SHADE = (168, 158, 136, 255)
SOUL = (64, 232, 174, 255)
SOUL_HI = (182, 255, 226, 255)
BILE = (106, 240, 118, 255)
GOLD = (214, 176, 108, 255)
GOLD_DK = (120, 92, 52, 255)


def bg(c0=(22, 54, 46), c1=(8, 16, 16), center=(0.0, 0.0)):
    y, x = np.mgrid[-1:1:W * 1j, -1:1:W * 1j]
    t = np.clip(np.hypot(x - center[0], y - center[1]) / 1.35, 0.0, 1.0)[..., None]
    grain = (np.sin(x * 24 + y * 15) * np.sin(y * 19 - x * 9))[..., None] * 3.0
    rgb = np.array(c0) * (1.0 - t) + np.array(c1) * t + grain
    return Image.fromarray(np.clip(rgb, 0, 255).astype("uint8")).convert("RGBA")


def add_glow(base, cx, cy, rad, color, blur=24, alpha=160):
    layer = Image.new("RGBA", base.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.ellipse([cx - rad, cy - rad, cx + rad, cy + rad], fill=(color[0], color[1], color[2], alpha))
    layer = layer.filter(ImageFilter.GaussianBlur(blur))
    base.alpha_composite(layer)


def frame(im):
    d = ImageDraw.Draw(im)
    d.rectangle([3, 3, W - 4, W - 4], outline=(48, 92, 78, 220), width=5)
    d.rectangle([8, 8, W - 9, W - 9], outline=(16, 24, 22, 255), width=3)
    return im


def draw_skull(d, cx, cy, s, eye_col=SOUL_HI, bone_col=BONE):
    # Cranium
    d.ellipse([cx - 0.56 * s, cy - 0.62 * s, cx + 0.56 * s, cy + 0.34 * s], fill=bone_col, outline=INK, width=max(4, int(s * 0.06)))
    # Jaw
    d.rounded_rectangle([cx - 0.34 * s, cy + 0.14 * s, cx + 0.34 * s, cy + 0.60 * s], radius=int(s * 0.12), fill=BONE_SHADE, outline=INK, width=max(3, int(s * 0.05)))
    # Teeth lines
    for tx in (-0.18, -0.06, 0.06, 0.18):
        d.line([cx + tx * s, cy + 0.34 * s, cx + tx * s, cy + 0.58 * s], fill=INK, width=max(3, int(s * 0.04)))
    # Eyes
    for side in (-1, 1):
        ex = cx + side * 0.22 * s
        ey = cy - 0.08 * s
        d.ellipse([ex - 0.14 * s, ey - 0.13 * s, ex + 0.14 * s, ey + 0.13 * s], fill=INK)
        d.ellipse([ex - 0.08 * s, ey - 0.08 * s, ex + 0.08 * s, ey + 0.08 * s], fill=eye_col)
    # Nose cavity
    d.polygon([(cx, cy + 0.04 * s), (cx - 0.08 * s, cy + 0.20 * s), (cx + 0.08 * s, cy + 0.20 * s)], fill=INK)


def draw_scythe_blade(d, cx, cy, r, a0, a1, col=SOUL, hi=SOUL_HI):
    pts_out, pts_in = [], []
    steps = 18
    for i in range(steps + 1):
        t = i / steps
        ang = a0 + (a1 - a0) * t
        ro = r
        ri = r * (0.58 + 0.34 * t)
        pts_out.append((cx + math.cos(ang) * ro, cy + math.sin(ang) * ro))
        pts_in.append((cx + math.cos(ang) * ri, cy + math.sin(ang) * ri))
    poly = pts_out + list(reversed(pts_in))
    d.polygon(poly, fill=col, outline=INK)
    d.line(pts_out, fill=hi, width=6)


def make_crest():
    sz = 128
    im = Image.new("RGBA", (sz, sz), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = sz * 0.5
    # Outer brass/gold ring + dark interior
    d.ellipse([6, 6, sz - 7, sz - 7], fill=(24, 34, 32, 255), outline=GOLD, width=5)
    d.ellipse([12, 12, sz - 13, sz - 13], outline=GOLD_DK, width=2)
    add_glow(im, c, c, 38, SOUL, blur=14, alpha=140)
    d = ImageDraw.Draw(im)
    draw_skull(d, c, c - 2, 46, eye_col=SOUL_HI)
    im.save(os.path.join(ART_DIR, "crest_necromancer.png"))


def save_icon(name, fn):
    im = fn()
    frame(im).save(os.path.join(SKILLS_DIR, f"necromancer_{name}.png"))


def icon_attack():
    im = bg((24, 62, 52), (8, 16, 16))
    add_glow(im, W * 0.52, W * 0.48, 120, SOUL, blur=30, alpha=170)
    d = ImageDraw.Draw(im)
    for ox, oy, r in [(125, 250, 28), (195, 190, 44), (255, 130, 58)]:
        d.ellipse([ox - r, oy - r, ox + r, oy + r], fill=SOUL, outline=INK, width=6)
        d.ellipse([ox - r * 0.5, oy - r * 0.5, ox + r * 0.5, oy + r * 0.5], fill=SOUL_HI)
    draw_skull(d, 255, 130, 52)
    return im


def icon_reap():
    im = bg((18, 56, 48), (8, 14, 15))
    add_glow(im, W * 0.5, W * 0.5, 130, SOUL, blur=28, alpha=160)
    d = ImageDraw.Draw(im)
    d.line([95, 315, 255, 95], fill=BONE_SHADE, width=18)
    d.line([95, 315, 255, 95], fill=BONE, width=8)
    draw_scythe_blade(d, 195, 190, 145, -2.55, -0.15, SOUL, SOUL_HI)
    return im


def icon_bonebolt():
    im = bg((26, 56, 54), (10, 16, 18))
    add_glow(im, W * 0.5, W * 0.5, 115, SOUL, blur=26, alpha=155)
    d = ImageDraw.Draw(im)
    d.polygon([(315, 72), (240, 115), (272, 146)], fill=SOUL_HI, outline=INK)
    d.line([75, 312, 288, 98], fill=BONE, width=26)
    d.line([75, 312, 288, 98], fill=SOUL_HI, width=8)
    for k in (0.35, 0.55, 0.72):
        px, py = 75 + 213 * k, 312 - 214 * k
        d.arc([px - 44, py - 44, px + 44, py + 44], 20, 220, fill=SOUL, width=6)
    return im


def icon_blightfan():
    im = bg((22, 66, 38), (8, 18, 12))
    add_glow(im, W * 0.5, W * 0.52, 125, BILE, blur=30, alpha=165)
    d = ImageDraw.Draw(im)
    ox, oy = 110, 295
    for ang in (-1.3, -1.02, -0.76, -0.5, -0.24):
        tx, ty = ox + math.cos(ang) * 225, oy + math.sin(ang) * 225
        px, py = -math.sin(ang) * 16, math.cos(ang) * 16
        d.polygon([(tx, ty), (ox + math.cos(ang) * 95 + px, oy + math.sin(ang) * 95 + py),
                   (ox + math.cos(ang) * 95 - px, oy + math.sin(ang) * 95 - py)], fill=BILE, outline=INK)
    return im


def icon_skull():
    im = bg((28, 56, 50), (10, 14, 16))
    add_glow(im, W * 0.5, W * 0.5, 145, SOUL, blur=32, alpha=185)
    d = ImageDraw.Draw(im)
    for i in range(12):
        ang = math.tau * i / 12.0
        d.line([W * 0.5 + math.cos(ang) * 95, W * 0.5 + math.sin(ang) * 95,
                W * 0.5 + math.cos(ang) * 160, W * 0.5 + math.sin(ang) * 160], fill=SOUL_HI, width=7)
    draw_skull(d, W * 0.5, W * 0.5, 140)
    return im


def icon_plague():
    im = bg((20, 68, 42), (8, 18, 12))
    add_glow(im, W * 0.5, W * 0.5, 150, BILE, blur=34, alpha=185)
    d = ImageDraw.Draw(im)
    for r in (152, 114, 76):
        d.ellipse([W * 0.5 - r, W * 0.5 - r, W * 0.5 + r, W * 0.5 + r], outline=BILE, width=7)
    draw_skull(d, W * 0.5, W * 0.5, 108, eye_col=BILE)
    return im


def icon_warrior():
    im = bg((24, 54, 48), (10, 16, 16))
    add_glow(im, W * 0.5, W * 0.5, 130, SOUL, blur=28, alpha=160)
    d = ImageDraw.Draw(im)
    # Shield behind + sword + skull
    d.polygon([(95, 115), (175, 105), (175, 250), (135, 305), (95, 250)], fill=(54, 72, 68, 255), outline=INK)
    d.line([255, 305, 305, 85], fill=BONE, width=18)
    d.line([245, 255, 295, 265], fill=GOLD, width=12)
    draw_skull(d, W * 0.5, W * 0.46, 118)
    return im


def icon_soul_drain():
    im = bg((16, 60, 56), (8, 16, 18))
    add_glow(im, W * 0.5, W * 0.5, 135, SOUL, blur=30, alpha=180)
    d = ImageDraw.Draw(im)
    for w, col in [(42, SOUL), (18, SOUL_HI)]:
        pts = [(48 + i * 24, W * 0.5 + math.sin(i * 0.85) * 34) for i in range(13)]
        d.line(pts, fill=col, width=w, joint="curve")
    d.ellipse([255, 125, 345, 255], fill=SOUL_HI, outline=INK, width=7)
    return im


def icon_mage():
    im = bg((24, 52, 58), (10, 14, 20))
    add_glow(im, W * 0.5, W * 0.42, 135, SOUL_HI, blur=30, alpha=170)
    d = ImageDraw.Draw(im)
    # Hood
    d.polygon([(W * 0.5, 52), (96, 210), (125, 330), (259, 330), (288, 210)], fill=(34, 48, 46, 255), outline=INK)
    draw_skull(d, W * 0.5, 185, 96)
    d.ellipse([255, 85, 330, 160], fill=SOUL_HI, outline=SOUL, width=8)
    return im


def icon_bone_detonate():
    im = bg((36, 58, 46), (12, 16, 14))
    add_glow(im, W * 0.5, W * 0.5, 155, SOUL_HI, blur=34, alpha=190)
    d = ImageDraw.Draw(im)
    for i in range(8):
        ang = math.tau * i / 8.0 + 0.2
        p0 = (W * 0.5 + math.cos(ang) * 45, W * 0.5 + math.sin(ang) * 45)
        p1 = (W * 0.5 + math.cos(ang) * 165, W * 0.5 + math.sin(ang) * 165)
        d.line([p0, p1], fill=BONE, width=20)
        d.line([p0, p1], fill=SOUL_HI, width=6)
    draw_skull(d, W * 0.5, W * 0.5, 92)
    return im


def icon_army():
    im = bg((20, 62, 50), (8, 14, 16))
    add_glow(im, W * 0.5, W * 0.52, 160, SOUL, blur=36, alpha=195)
    d = ImageDraw.Draw(im)
    for cx, cy, s in [(92, 235, 62), (292, 235, 62), (138, 168, 70), (246, 168, 70), (192, 205, 88)]:
        draw_skull(d, cx, cy, s)
    return im


def icon_crypt_hands():
    im = bg((20, 56, 46), (8, 16, 14))
    add_glow(im, W * 0.5, W * 0.62, 130, SOUL, blur=28, alpha=165)
    d = ImageDraw.Draw(im)
    d.rectangle([28, 285, W - 28, 345], fill=(32, 46, 40, 255), outline=INK, width=5)
    for hx, top in [(115, 135), (192, 88), (270, 145)]:
        d.line([hx, 300, hx, top + 60], fill=BONE, width=24)
        for dx, dy in [(-28, -55), (0, -68), (28, -52)]:
            d.line([hx, top + 65, hx + dx, top + 65 + dy], fill=BONE, width=11)
    return im


def icon_soul_spiral():
    im = bg((18, 56, 56), (8, 14, 18))
    add_glow(im, W * 0.5, W * 0.5, 145, SOUL_HI, blur=32, alpha=175)
    d = ImageDraw.Draw(im)
    for i in range(5):
        ang = math.tau * i / 5.0
        cx, cy = W * 0.5 + math.cos(ang) * 96, W * 0.5 + math.sin(ang) * 96
        d.arc([cx - 60, cy - 60, cx + 60, cy + 60], int(math.degrees(ang)), int(math.degrees(ang)) + 160, fill=SOUL, width=10)
        d.ellipse([cx - 26, cy - 26, cx + 26, cy + 26], fill=SOUL_HI, outline=INK, width=5)
    return im


def icon_bone_prison():
    im = bg((24, 52, 48), (10, 16, 16))
    add_glow(im, W * 0.5, W * 0.55, 135, SOUL, blur=28, alpha=155)
    d = ImageDraw.Draw(im)
    d.ellipse([64, 240, W - 64, 324], outline=SOUL, width=8)
    for x in (96, 144, 192, 240, 288):
        d.polygon([(x, 76), (x - 16, 285), (x + 16, 285)], fill=BONE, outline=INK)
    return im


def icon_reaper_scythe():
    im = bg((18, 60, 50), (8, 14, 16))
    add_glow(im, W * 0.5, W * 0.5, 145, SOUL, blur=30, alpha=180)
    d = ImageDraw.Draw(im)
    draw_scythe_blade(d, W * 0.5, W * 0.5, 148, -0.6, 1.8, SOUL, SOUL_HI)
    draw_scythe_blade(d, W * 0.5, W * 0.5, 148, 2.5, 4.9, SOUL, SOUL_HI)
    d.ellipse([W * 0.5 - 32, W * 0.5 - 32, W * 0.5 + 32, W * 0.5 + 32], fill=BONE, outline=INK, width=6)
    return im


def icon_plague_nova():
    im = bg((18, 66, 36), (8, 16, 12))
    add_glow(im, W * 0.5, W * 0.5, 155, BILE, blur=34, alpha=190)
    d = ImageDraw.Draw(im)
    d.ellipse([58, 210, W - 58, 326], fill=(38, 140, 74, 230), outline=BILE, width=8)
    for bx, by, br in [(130, 170, 26), (205, 118, 36), (266, 185, 22), (175, 238, 24)]:
        d.ellipse([bx - br, by - br, bx + br, by + br], fill=BILE, outline=INK, width=5)
        d.ellipse([bx - br * 0.35, by - br * 0.35, bx + br * 0.2, by + br * 0.2], fill=SOUL_HI)
    return im


def icon_dodge():
    im = bg((14, 52, 48), (6, 12, 14))
    add_glow(im, W * 0.62, W * 0.5, 130, SOUL, blur=30, alpha=175)
    d = ImageDraw.Draw(im)
    for ox, alpha_col in [(92, (40, 130, 102, 160)), (162, SOUL), (242, SOUL_HI)]:
        d.ellipse([ox - 24, 92, ox + 24, 140], fill=alpha_col)
        d.polygon([(ox, 140), (ox - 42, 295), (ox + 42, 295)], fill=alpha_col, outline=INK)
    return im


def icon_technique():
    im = bg((18, 62, 54), (8, 16, 16))
    add_glow(im, W * 0.5, W * 0.5, 150, SOUL_HI, blur=32, alpha=190)
    d = ImageDraw.Draw(im)
    d.ellipse([54, 54, W - 54, W - 54], outline=SOUL_HI, width=10)
    d.ellipse([90, 90, W - 90, W - 90], outline=BONE, width=6)
    # Crossed bones + bright soul heart
    d.line([110, 110, 274, 274], fill=BONE, width=22)
    d.line([274, 110, 110, 274], fill=BONE, width=22)
    d.ellipse([W * 0.5 - 48, W * 0.5 - 48, W * 0.5 + 48, W * 0.5 + 48], fill=SOUL, outline=INK, width=7)
    d.ellipse([W * 0.5 - 24, W * 0.5 - 24, W * 0.5 + 24, W * 0.5 + 24], fill=SOUL_HI)
    return im


if __name__ == "__main__":
    make_crest()
    for name, fn in [
        ("attack", icon_attack),
        ("basic_reap", icon_reap),
        ("basic_bonebolt", icon_bonebolt),
        ("basic_blightfan", icon_blightfan),
        ("basic_skull", icon_skull),
        ("special", icon_plague),
        ("dodge", icon_dodge),
        ("technique", icon_technique),
        ("plague", icon_plague),
        ("necro_warrior", icon_warrior),
        ("soul_drain", icon_soul_drain),
        ("necro_mage", icon_mage),
        ("bone_detonate", icon_bone_detonate),
        ("forgotten_army", icon_army),
        ("crypt_hands", icon_crypt_hands),
        ("soul_spiral", icon_soul_spiral),
        ("bone_prison", icon_bone_prison),
        ("reaper_scythe", icon_reaper_scythe),
        ("plague_nova", icon_plague_nova),
    ]:
        save_icon(name, fn)
    print("Generated Necromancer crest and 19 skill icons successfully.")

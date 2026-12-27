"""Desenha os ícones dos lugares (assets/ui/map/map_icons.png), brancos, 64 px cada, 8 por linha.
A ordem de ICONS é a mesma de scripts/ui/map_icons.gd.   python tools/icones_mapa.py
"""
import math
from pathlib import Path
from PIL import Image, ImageDraw

CELL, K = 64, 8
OUT = Path(__file__).resolve().parent.parent / "assets/ui/map/map_icons.png"
W, HALF, NO = 255, 150, 0     # cheio, meio-tom (volume), vazado


class Pen:
    """Desenha numa grade de 64 unidades."""
    def __init__(self):
        self.img = Image.new("L", (CELL * K, CELL * K), 0)
        self.d = ImageDraw.Draw(self.img)
    def poly(self, *p, c=W): self.d.polygon([(x * K, y * K) for x, y in p], fill=c)
    def box(self, x0, y0, x1, y1, c=W): self.d.rectangle([x0 * K, y0 * K, x1 * K - 1, y1 * K - 1], fill=c)
    def disc(self, x, y, r, c=W, ry=None): self.d.ellipse([(x - r) * K, (y - (ry or r)) * K, (x + r) * K, (y + (ry or r)) * K], fill=c)
    def pie(self, x, y, r, a, b, c=W): self.d.pieslice([(x - r) * K, (y - r) * K, (x + r) * K, (y + r) * K], a, b, fill=c)
    def arc(self, x, y, r, a, b, w=5, c=W, ry=None): self.d.arc([(x - r) * K, (y - (ry or r)) * K, (x + r) * K, (y + (ry or r)) * K], a, b, fill=c, width=int(w * K))
    def line(self, *p, w=5, c=W):
        self.d.line([(x * K, y * K) for x, y in p], fill=c, width=int(w * K), joint="curve")
        for x, y in (p[0], p[-1]): self.disc(x, y, w / 2, c)


def village(p):
    p.poly((4, 36), (19, 20), (34, 36)); p.box(8, 36, 30, 54); p.box(16, 43, 22, 54, NO)
    p.poly((25, 30), (43, 10), (61, 30), c=NO); p.poly((27, 31), (43, 13), (60, 31)); p.box(33, 31, 55, 54); p.box(40, 40, 47, 54, NO)
def cave(p):
    p.poly((4, 54), (12, 28), (24, 12), (38, 9), (51, 23), (60, 54)); p.pie(32, 46, 14, 180, 360, NO); p.box(18, 45, 46, 54, NO)
def crypt(p):
    p.pie(32, 28, 17, 180, 360); p.box(15, 27, 49, 52); p.box(9, 50, 55, 56); p.box(29.5, 18, 34.5, 42, NO); p.box(23, 24, 41, 29, NO)
def tree(p):
    p.box(28, 38, 36, 56); p.disc(20, 32, 13); p.disc(44, 32, 13); p.disc(32, 21, 15); p.disc(32, 34, 12)
    for x, y in ((22, 30), (34, 20), (42, 33)): p.disc(x, y, 3.2, NO)
def tower(p):
    p.poly((20, 56), (23, 24), (41, 24), (44, 56)); p.box(16, 14, 48, 25)
    for x in (16, 29, 42): p.box(x, 8, x + 6, 16)
    p.pie(32, 48, 6, 180, 360, NO); p.box(26, 47.5, 38, 56, NO); p.box(29.5, 29, 34.5, 37, NO)
def ruins(p):
    p.box(6, 50, 58, 56); p.box(11, 20, 20, 48); p.box(8, 14, 23, 20); p.poly((28, 48), (28, 32), (32, 28), (37, 33), (37, 48))
    p.box(45, 12, 54, 48); p.box(42, 7, 57, 13)
def drop(p):
    for y, a in ((24, 0), (37, 6), (50, 0)): p.line(*[(8 + i * 2 + a / 2, y + 4 * math.sin(i * .72 + a)) for i in range(24)], w=5.5)
def reeds(p):
    for x, y, b in ((20, 18, 26), (33, 9, 32), (46, 20, 40)):
        p.line((x, y), (b, 54), w=3); p.line((x, y), (x + (b - x) * .28, y + (54 - y) * .28), w=8)
    p.line((8, 55), (56, 55), w=4)
def pines(p):
    for x, y, k in ((20, 20, .8), (42, 8, 1.1)):
        for i in range(3): p.poly((x, y + i * 10 * k), (x + (9 + i * 4) * k, y + (17 + i * 11) * k), (x - (9 + i * 4) * k, y + (17 + i * 11) * k))
        p.box(x - 2.5, y + 36 * k, x + 2.5, 57)
def crystal(p):
    p.poly((32, 5), (43, 20), (39, 56), (25, 56), (21, 20)); p.poly((32, 5), (43, 20), (39, 56), (33, 56), (33, 22), c=HALF)
    p.poly((13, 26), (20, 35), (22, 56), (13, 56), (6, 36)); p.poly((51, 26), (58, 36), (51, 56), (42, 56), (44, 35))
def abbey(p):
    p.poly((8, 38), (32, 22), (56, 38)); p.box(12, 38, 52, 56); p.poly((25, 24), (32, 11), (39, 24)); p.box(26, 22, 38, 40)
    p.box(30.5, 3, 33.5, 14); p.box(27, 6, 37, 9); p.pie(32, 48, 6, 180, 360, NO); p.box(26, 47.5, 38, 56, NO)
def mill(p):
    p.poly((22, 58), (26, 28), (38, 28), (42, 58)); p.pie(32, 29, 7, 180, 360)
    for i in range(4):
        a = math.radians(45 + 90 * i); c, s = math.cos(a), math.sin(a)
        q = lambda d, e: (32 + c * d - s * e, 26 + s * d + c * e)
        p.poly(q(3, -1.4), q(25, -1.4), q(25, 1.4), q(3, 1.4)); p.poly(q(8, 1), q(25, 1), q(25, 9), q(8, 9))
    p.disc(32, 26, 4)
def teapot(p):
    p.disc(30, 38, 17, ry=15); p.line((44, 40), (52, 34), (56, 24), w=6); p.arc(13, 36, 9, 90, 270, 4.5); p.poly((19, 24), (30, 15), (41, 24)); p.disc(30, 14, 3.6); p.box(20, 50, 40, 56)
def palm(p):
    p.line((29, 56), (31, 42), (36, 24), w=5.5)
    for a, b in (((48, 12), (58, 24)), ((54, 22), (52, 38)), ((24, 10), (11, 20)), ((20, 22), (14, 38)), ((36, 8), (28, 5))): p.poly((36, 20), a, b, (37, 27))
    p.disc(28, 57, 18, ry=4.5)
def arch(p):
    p.pie(32, 32, 24, 180, 360); p.box(8, 31, 56, 57); p.pie(32, 34, 13, 180, 360, NO); p.box(19, 33, 45, 57, NO)
def ship(p):
    p.poly((6, 40), (58, 40), (49, 55), (15, 55)); p.box(29.5, 7, 33, 41); p.poly((35, 9), (54, 34), (35, 34)); p.poly((27, 14), (27, 34), (12, 34))
def camp(p):
    p.poly((5, 54), (32, 12), (59, 54)); p.poly((24, 54), (32, 31), (40, 54), c=NO); p.line((32, 14), (27, 6), w=3); p.line((32, 14), (37, 6), w=3)
def mine(p):
    for s in (1, -1):
        p.line((32 - 17 * s, 54), (32 + 14 * s, 20), w=5.5); p.poly((32 + 2 * s, 9), (32 + 18 * s, 13), (32 + 27 * s, 31), (32 + 20 * s, 24), (32 + 12 * s, 19), (32 + 2 * s, 15))
def anchor(p):
    p.disc(32, 12, 7); p.disc(32, 12, 3, NO); p.box(29.3, 18, 34.7, 54); p.box(20, 22, 44, 27); p.arc(32, 34, 21, 15, 165, 5.5)
    p.poly((5, 40), (12, 30), (19, 41)); p.poly((45, 41), (52, 30), (59, 40))
def falls(p):
    p.poly((6, 10), (22, 10), (22, 40), (12, 44), (6, 56)); p.poly((58, 10), (42, 10), (42, 40), (52, 44), (58, 56))
    for x in (27, 32, 37): p.line((x, 11), (x, 42), w=3)
    p.arc(32, 50, 10, 180, 360, 4); p.disc(32, 54, 4)
def sun(p):
    p.disc(32, 32, 13)
    for i in range(8):
        a = math.radians(45 * i); c, s = math.cos(a), math.sin(a)
        p.poly((32 + c * 28, 32 + s * 28), (32 + c * 17 - s * 6, 32 + s * 17 + c * 6), (32 + c * 17 + s * 6, 32 + s * 17 - c * 6))
def antler(p):
    for s in (1, -1):
        X = lambda x: 32 + x * s
        p.line((X(3), 48), (X(9), 36), (X(21), 28), (X(24), 10), w=5); p.line((X(12), 34), (X(10), 15), w=4.5); p.line((X(22), 25), (X(29), 20), w=4.5)
    p.poly((24, 44), (40, 44), (35, 60), (29, 60))
def lantern(p):
    p.box(22, 22, 42, 46); p.box(27, 26, 37, 43, NO); p.poly((32, 28), (36, 37), (32, 42), (28, 37)); p.poly((17, 23), (32, 10), (47, 23)); p.box(17, 46, 47, 53); p.arc(32, 9, 5, 0, 360, 2.6)
def peaks(p):
    p.poly((3, 54), (23, 14), (35, 38), (43, 26), (61, 54)); p.poly((17, 28), (23, 31), (29, 27), (23, 14), c=NO); p.poly((20, 23), (23, 16), (26, 23), c=W)
def altar(p):
    p.box(12, 40, 52, 47); p.box(18, 47, 46, 54); p.box(10, 54, 54, 58); p.poly((32, 6), (42, 22), (38, 34), (26, 34), (22, 22)); p.poly((32, 16), (36, 26), (32, 32), (28, 26), c=NO)
def wagon(p):
    p.pie(32, 30, 23, 180, 360); p.poly((9, 31), (55, 31), (50, 44), (14, 44))
    for x in (20, 44): p.disc(x, 47, 9, NO); p.disc(x, 47, 7.5); p.disc(x, 47, 3, NO)
    for x in (22, 32, 42): p.line((x, 11), (x, 28), w=1.8, c=NO)
def bazaar(p):
    p.poly((8, 12), (56, 12), (60, 28), (4, 28))
    for i in range(4): p.pie(11 + i * 14, 28, 7, 0, 180)
    for x in (18, 32, 46): p.line((32 + (x - 32) * .85, 14), (x, 27), w=2.2, c=NO)
    p.box(9, 34, 13, 56); p.box(51, 34, 55, 56); p.box(9, 43, 55, 49)
def bones(p):
    p.disc(32, 25, 18, ry=17); p.box(22, 36, 42, 50); p.disc(25, 26, 5, NO); p.disc(39, 26, 5, NO); p.poly((32, 31), (35, 38), (29, 38), c=NO)
    for x in (28, 32, 36): p.box(x - .9, 43, x + .9, 50, NO)
def pit(p):
    p.disc(32, 34, 27, ry=21); p.disc(32, 34, 18, NO, ry=13)
    for i in range(10):
        a = math.radians(36 * i); c, s = math.cos(a), math.sin(a)
        p.poly((32 + c * 8, 34 + s * 5), (32 + math.cos(a + .27) * 20, 34 + math.sin(a + .27) * 15), (32 + math.cos(a - .27) * 20, 34 + math.sin(a - .27) * 15))
def pyramid(p):
    p.poly((32, 8), (4, 54), (60, 54)); p.poly((32, 8), (40, 54), (60, 54), c=HALF)
    for y in (22, 33, 44): p.box(4, y, 60, y + 1.6, NO)
def colossus(p):
    p.poly((14, 56), (18, 14), (32, 6), (46, 14), (50, 56), (42, 56), (40, 48), (24, 48), (22, 56)); p.box(22, 23, 29, 27, NO); p.box(35, 23, 42, 27, NO); p.poly((32, 26), (35, 36), (29, 36), c=NO); p.box(26, 40, 38, 42.5, NO)
def waystone(p):
    p.poly((24, 50), (21, 18), (32, 6), (43, 18), (40, 50)); p.box(14, 50, 50, 57); p.poly((32, 17), (37, 27), (32, 37), (27, 27), c=NO)
def flag(p):
    p.box(15, 6, 20, 58); p.poly((21, 8), (55, 14), (43, 24), (55, 34), (21, 38))
def fire(p):
    p.poly((34, 4), (46, 20), (50, 34), (44, 46), (32, 50), (20, 46), (14, 35), (18, 23), (24, 28)); p.poly((33, 25), (40, 37), (32, 45), (25, 38), c=NO)
    p.line((14, 56), (50, 50), w=4.5); p.line((14, 50), (50, 56), w=4.5)
def swords(p):
    for s in (1, -1):
        X = lambda x: 32 + x * s
        p.poly((X(-17), 47), (X(-12), 52), (X(21), 14), (X(25), 6), (X(17), 9)); p.line((X(-21), 41), (X(-8), 54), w=4.5); p.line((X(-15), 48), (X(-22), 56), w=5)
def bag(p):
    p.poly((24, 18), (18, 8), (32, 12), (46, 8), (40, 18)); p.disc(32, 40, 19, ry=17); p.box(23, 20, 41, 24.5); p.disc(32, 41, 6.5, NO); p.disc(32, 41, 3)
def hammer(p):
    p.line((14, 54), (38, 26), w=6.5); p.poly((22, 16), (34, 5), (58, 29), (47, 40), (40, 33), (42, 28), (32, 20))
def chest(p):
    p.pie(32, 28, 25, 180, 360); p.box(7, 28, 57, 53); p.box(7, 27, 57, 30.5, NO); p.box(27, 24, 37, 38); p.box(30.3, 28, 33.7, 34, NO)


ICONS = [village, cave, crypt, tree, tower, ruins, drop, reeds, pines, crystal, abbey, mill, teapot, palm, arch, ship,
         camp, mine, anchor, falls, sun, antler, lantern, peaks, altar, wagon, bazaar, bones, pit, pyramid, colossus, waystone,
         flag, fire, swords, bag, hammer, chest]

if __name__ == "__main__":
    rows = math.ceil(len(ICONS) / 8)
    sheet = Image.new("RGBA", (8 * CELL, rows * CELL), (255, 255, 255, 0))
    for i, draw in enumerate(ICONS):
        pen = Pen()
        draw(pen)
        glyph = pen.img.resize((CELL - 6, CELL - 6), Image.LANCZOS)     # folga para os mipmaps não vazarem
        white = Image.new("RGBA", glyph.size, (255, 255, 255, 255))
        white.putalpha(glyph)
        sheet.paste(white, (i % 8 * CELL + 3, i // 8 * CELL + 3))
    sheet.save(OUT)
    print(", ".join(f'"{d.__name__}"' for d in ICONS))

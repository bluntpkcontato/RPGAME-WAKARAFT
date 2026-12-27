"""Penteados do herói, esculpidos sobre o crânio de verdade (SK_Hero_Modular.glb).

    blender -b --python tools/blender/build_fitted_hair.py            (todos)
    blender -b --python tools/blender/build_fitted_hair.py -- --out=C:/tmp/x.glb chanel curto   (prévia de alguns;
        fotografar com tests/hair_capture.gd, variável de ambiente HAIR_GLB=C:/tmp/x.glb)

Só sai o fitted_hair.glb; corpo, animações e roupas não são tocados. Para criar um penteado:
escrever uma função style_<id>, pôr em STYLES e registrar em fitted_hair.gd + hero_appearance.gd.

Como as mechas são feitas: cada uma é uma folha curva (crista em cima, chata embaixo) que nasce
dentro da touca e segue o caminho do penteado (redemoinho, risca, rabo...). A cor de vértice leva
os dados que o toon_character.gdshader pinta: R = raiz->ponta, G = de um lado ao outro da mecha,
B = número da mecha (0 = touca), A = profundidade (0 = fundo, escuro).

Medidas: metros, Blender (frente = -Y). a = azimute em graus (0 = testa, 90 = orelha esquerda,
180 = nuca); p = ângulo a partir do topo da cabeça.
"""
import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

ROOT = Path(__file__).resolve().parents[2]
HERO = ROOT / "assets/characters/hero"
_args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = [x for x in _args if not x.startswith("--")]
OUT = next((x[6:] for x in _args if x.startswith("--out=")), "")
if ONLY and not OUT:
    sys.exit("Prévia parcial precisa de --out=, para não gravar um fitted_hair.glb incompleto.")

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(HERO / "SK_Hero_Modular.glb"))
body = bpy.data.objects["Body"]
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
material = bpy.data.materials["Mat_Hair"]
pts = [v.co.copy() for v in body.data.shape_keys.key_blocks[0].data]
bvh = BVHTree.FromPolygons(pts, [tuple(f.vertices) for f in body.data.polygons])
kd = KDTree(len(pts))
for _i, _p in enumerate(pts):
    kd.insert(_p, _i)
kd.balance()

CENTER = Vector((0.0, 0.035, 1.635))
TAU = math.tau
RAD = math.radians


def lerp(a, b, t):
    return a + (b - a) * t


def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def dirv(a, p):
    a, p = RAD(a), RAD(p)
    return Vector((math.sin(a) * math.sin(p), -math.cos(a) * math.sin(p), math.cos(p)))


def slerp(u, v, t):
    w = math.acos(max(-1.0, min(1.0, u.dot(v))))
    if w < 1e-4:
        return u.copy()
    s = math.sin(w)
    return ((u * (math.sin((1 - t) * w) / s)) + (v * (math.sin(t * w) / s))).normalized()


# --- crânio liso (sem orelhas) ------------------------------------------------------------
GA, GP = 5, 5
_rows = []
for _p in range(0, 161, GP):
    row = []
    for _a in range(0, 360, GA):
        d = dirv(_a, _p)
        hit = bvh.ray_cast(CENTER, d, 0.6)[3]
        row.append(hit if hit else 0.13)
    if 65 <= _p <= 128:      # a orelha sai da conta: emenda reta entre a têmpora e a nuca
        for side in (1, -1):
            lo, hi = 70 // GA, 125 // GA
            n = len(row)
            r0, r1 = row[(lo * side) % n], row[(hi * side) % n]
            for k in range(lo, hi + 1):
                row[(k * side) % n] = lerp(r0, r1, (k - lo) / (hi - lo))
    _rows.append(row)
for _ in range(2):
    new = []
    for j, row in enumerate(_rows):
        up, dn = _rows[max(0, j - 1)], _rows[min(len(_rows) - 1, j + 1)]
        n = len(row)
        new.append([(row[i] * 2 + row[i - 1] + row[(i + 1) % n] + up[i] + dn[i]) / 6 for i in range(n)])
    _rows = new


def rad(d):
    p = math.degrees(math.acos(max(-1, min(1, d.z)))) / GP
    a = (math.degrees(math.atan2(d.x, -d.y)) % 360) / GA
    p = min(p, len(_rows) - 1.001)
    i, j = int(a), int(p)
    fa, fp = a - i, p - j
    n = 360 // GA
    top = lerp(_rows[j][i % n], _rows[j][(i + 1) % n], fa)
    bot = lerp(_rows[j + 1][i % n], _rows[j + 1][(i + 1) % n], fa)
    return lerp(top, bot, fp)


def on(d, off=0.0):
    return CENTER + d * (rad(d) + off)


def sph(a, p, off=0.0):
    return on(dirv(a, p), off)


def norm180(a):
    return (a + 180) % 360 - 180


# Linha do cabelo: testa à mostra, entrada na têmpora, costeleta, volta da orelha, nuca.
HAIRLINE = [(0, 50), (18, 49.5), (36, 52), (50, 53), (62, 60), (71, 74), (77, 87), (83, 85), (94, 70), (108, 74),
            (120, 92), (140, 110), (160, 116), (180, 117)]
HIGH = [(0, 49), (18, 48.5), (36, 50), (50, 51), (62, 58), (71, 70), (77, 81), (83, 79), (94, 69), (108, 74),
        (120, 90), (140, 107), (160, 113), (180, 114)]


def edge(a, keys=HAIRLINE):
    a = abs(norm180(a))
    for (x, y), (xx, yy) in zip(keys, keys[1:]):
        if a <= xx:
            t = (a - x) / (xx - x)
            return lerp(y, yy, t * t * (3 - 2 * t))
    return keys[-1][1]


def out_normal(p):
    """Para fora da cabeça em cima; para fora do pescoço/tronco embaixo."""
    z = min(p.z, CENTER.z)
    axis = Vector((0, lerp(0.035, 0.02, smooth(1.5, 1.35, p.z)), z))
    v = p - axis
    return v.normalized() if v.length > 1e-5 else Vector((0, 0, 1))


def spline(ctrl, n):
    c = [2 * ctrl[0] - ctrl[1]] + list(ctrl) + [2 * ctrl[-1] - ctrl[-2]]
    # comprimento parecido entre os trechos: amostra pela corda
    seg = [(c[i + 1] - c[i]).length ** 0.6 + 1e-6 for i in range(1, len(c) - 2)]
    total = sum(seg)
    out = []
    for k in range(n):
        s = total * k / (n - 1)
        i = 0
        while i < len(seg) - 1 and s > seg[i]:
            s -= seg[i]
            i += 1
        t = min(1.0, s / seg[i])
        a, b, d, e = c[i], c[i + 1], c[i + 2], c[i + 3]
        out.append(0.5 * ((2 * b) + (d - a) * t + (2 * a - 5 * b + 4 * d - e) * t * t + (3 * b - a - 3 * d + e) * t ** 3))
    return out


def clear(path, head=0.004, torso=0.028, skip=2):
    """Empurra para fora o que entrar no crânio ou no tronco (as raízes ficam dentro)."""
    for i in range(skip, len(path)):
        p = path[i]
        v = p - CENTER
        if p.z > 1.56 and v.length > 1e-5:
            d = v.normalized()
            r = rad(d) + head
            if v.length < r:
                p = CENTER + d * r
        if p.z < 1.56:
            loc, nor, _, dist = bvh.find_nearest(p)
            if loc is not None:
                m = torso * smooth(1.56, 1.48, p.z) + 0.004
                inside = (p - loc).dot(nor)
                if inside < m:
                    p = p + nor * (m - inside)
        path[i] = p
    # amacia os cantos que o empurrão deixou
    for _ in range(2):
        path[skip:-1] = [(path[i - 1] + path[i] * 2 + path[i + 1]) / 4 for i in range(skip, len(path) - 1)]
    return path


def leaf(t):       # mecha comum: raiz estreita, cheia no meio, ponta fina
    return max(0.03, min(1.0, 0.55 + 1.5 * t) * (1 - t ** 3.2) ** 0.8)


def parted(t):     # mecha que nasce na risca: já sai larga
    return max(0.03, min(1.0, 0.85 + t) * (1 - t ** 3.2) ** 0.8)


def spike(t):      # espeto: larga na base, afina reto
    return max(0.03, min(1.0, 0.7 + 1.5 * t) * (1 - t ** 1.7))


def sheet(t):      # mecha comprida: larga quase até o fim
    return max(0.03, min(1.0, 0.45 + 1.8 * t) * (1 - t ** 7) ** 0.9)


def rope(t):       # dread, cacho, trança
    return max(0.12, min(1.0, 0.7 + 2 * t) * (1 - t ** 9) ** 0.5)


class Mesh:
    def __init__(self, seed):
        self.v, self.f, self.c = [], [], []
        self.rng = random.Random(seed)
        self.locks = 0

    def j(self, amount):
        return self.rng.uniform(-amount, amount)

    def ring(self, points, colors):
        i = len(self.v)
        self.v.extend(points)
        self.c.extend(colors)
        return list(range(i, i + len(points)))

    def bridge(self, a, b):
        n = len(a)
        for i in range(n):
            k = (i + 1) % n
            self.f.append((a[i], a[k], b[k], b[i]))

    def next_id(self):
        self.locks += 1
        return 0.06 + 0.93 * ((self.locks * 0.61803) % 1.0)

    # -- touca ---------------------------------------------------------------------------
    def cap(self, origin=(180, 22), keys=HAIRLINE, thick=0.006, ribs=0, rib=0.0, cols=96, rows=16, depth=0.35,
            jag=1.3, f=1.0, bump=None, id_=0.0, line=None):
        """Cobre o couro cabeludo; as linhas correm de `origin` (redemoinho ou nó) até a borda."""
        o = dirv(*origin)
        prev = None
        for r in range(rows + 1):
            t = max(0.02, r / rows)
            pp, cc = [], []
            for i in range(cols):
                a = 360 * i / cols
                e = (line(a) if line else edge(a, keys)) + jag * (math.sin(RAD(a) * 9) * 0.6 + math.sin(RAD(a) * 23) * 0.5)
                d = slerp(o, dirv(a, e), t * f)
                groove = 0.0
                if ribs:
                    groove = abs(math.sin(RAD(a) * ribs * 0.5)) - 0.6
                rim = (1 - t ** 8)
                off = 0.0024 + (thick + rib * groove * min(1, t * 3)) * rim
                if bump:
                    off += bump(a, t, d) * rim
                pp.append(on(d, off))
                u = abs(norm180(a)) / 180
                cc.append((t, u, id_, depth + (groove * 0.35 if ribs else 0)))
            row = self.ring(pp, cc)
            if prev is None:
                self.f.append(tuple(reversed(row)))
            else:
                self.bridge(prev, row)
            prev = row
        inner = []
        for i in range(cols):
            a = 360 * i / cols
            e = (line(a) if line else edge(a, keys)) + jag * (math.sin(RAD(a) * 9) * 0.6 + math.sin(RAD(a) * 23) * 0.5)
            inner.append(on(slerp(o, dirv(a, e), f), -0.004))
        self.bridge(prev, self.ring(inner, [(1, 0.5, id_, depth)] * cols))

    # -- mecha ---------------------------------------------------------------------------
    def lock(self, path, width, thick, shape=leaf, depth=(0.35, 1.0), normal=None, crest=0.25, round_=False, sides=None,
             twist=0.0):
        """Folha curva ao longo de `path`. round_ = corda (seção redonda)."""
        lid = self.next_id()
        n = len(path)
        # poucos pontos por seção: 6 em cima (com sulco), 2 embaixo
        k = sides or (7 if round_ else 9)
        prev = None
        last_n = None
        for i, p in enumerate(path):
            t = i / (n - 1)
            tan = (path[min(i + 1, n - 1)] - path[max(0, i - 1)])
            tan = tan.normalized() if tan.length > 1e-7 else Vector((0, 0, -1))
            nn = (normal(p, t) if normal else out_normal(p))
            nn = nn - tan * nn.dot(tan)
            if nn.length < 0.25 and last_n is not None:
                nn = last_n - tan * last_n.dot(tan)
            if nn.length < 1e-5:
                nn = tan.orthogonal()
            nn.normalize()
            if last_n is not None:      # a folha não vira de lado de repente
                nn = (nn + last_n * 0.8)
                nn = (nn - tan * nn.dot(tan)).normalized()
            last_n = nn
            side = tan.cross(nn).normalized()
            if twist:
                ang = twist * t
                nn, side = nn * math.cos(ang) + side * math.sin(ang), side * math.cos(ang) - nn * math.sin(ang)
            s = shape(t)
            w, h = width * s, thick * max(0.10, s ** 0.8)
            pp, cc = [], []
            dep = lerp(depth[0], depth[1], smooth(0.0, 0.45, t))
            for q in range(k):
                if round_:
                    ang = TAU * q / k
                    x, y = math.cos(ang), math.sin(ang)
                    u = abs(norm180(math.degrees(ang) - 90)) / 180
                    dd = dep * (0.72 + 0.28 * max(0, y))
                elif q < 7:
                    x = 1 - q / 3
                    y = (1 - abs(x) ** 2.2) * (1 - crest * (1 - abs(2 * abs(x) - 1)))
                    u = 0.5 + 0.5 * x
                    dd = dep * (1.0 - 0.45 * abs(x) ** 3)
                else:
                    x = (-0.5, 0.5)[q - 7]
                    y = -0.45
                    u = 0.5 + 0.5 * x
                    dd = dep * 0.45
                pp.append(p + side * (w * x) + nn * (h * y))
                cc.append((t, u, lid, dd))
            row = self.ring(pp, cc)
            if prev is None:
                self.f.append(tuple(reversed(row)))
            else:
                self.bridge(prev, row)
            prev = row
        self.f.append(tuple(prev))

    # -- caminhos ------------------------------------------------------------------------
    def comb(self, origin, a, f0, f1, off, width, thick, shape=leaf, keys=HAIRLINE, twist=0.0, tip=None, n=10,
             depth=(0.4, 1.0), up=0.0, sag=0.0, pull=None):
        """Mecha penteada de `origin` até a linha do cabelo no azimute a (f = fração do caminho).
        off = altura no meio; tip = altura na ponta; twist = graus que ela varre; up = ponta sobe;
        pull = para onde a ponta é puxada, descolando da cabeça."""
        o = dirv(*origin)
        tip = off * 0.6 if tip is None else tip
        ctrl = []
        for k in range(5):
            t = k / 4
            f = lerp(f0, f1, t)
            aa = a - twist * (1 - t)
            d = slerp(o, dirv(aa, edge(aa, keys)), f)
            h = -0.004 if k == 0 else lerp(off, tip, max(0, (t - 0.5) * 2)) * (0.8 if k == 1 else 1.0)
            q = on(d, h)
            q.z += up * t * t - sag * t * t
            if pull:
                q += pull * t ** 2.2
            ctrl.append(q)
        self.lock(clear(spline(ctrl, n)), width, thick, shape, depth)

    def hang(self, ra, rp, a, z, off=0.02, width=0.03, thick=0.012, shape=sheet, flare=0.0, tuck=0.0, wave=0.0,
             waves=2.0, n=16, depth=(0.35, 1.0), torso=0.028, phase=None, out=1.0, back=0.0,
             hug=0.75, crown=False):
        """Cabelo que cai: raiz (ra, rp), passa pelo lado da cabeça no azimute a e desce até z.
        flare abre a ponta, tuck vira a ponta para dentro, wave ondula."""
        o, w = dirv(ra, rp), dirv(a, 78)
        if crown:      # rp conta a partir do redemoinho, não do polo
            o = slerp(dirv(180, 14), w, rp / 78)
        ctrl = [on(o, 0.004 if crown else -0.004)]
        ctrl.append(on(slerp(o, w, 0.33), off * hug))
        ctrl.append(on(slerp(o, w, 0.70), off * 1.05))
        wide = on(w, off * out)
        ctrl.append(wide)
        flat = Vector((math.sin(RAD(a)), -math.cos(RAD(a)), 0))
        drop = wide.z - z
        for t in (0.35, 0.7, 1.0):
            q = wide + flat * (flare * t * t - tuck * max(0, t - 0.45) ** 1.5 * 2.4) + Vector((0, back * t, -drop * t))
            ctrl.append(q)
        path = clear(spline(ctrl, n), 0.005, torso)
        if wave:
            ph = self.rng.uniform(0, TAU) if phase is None else phase
            for i in range(n):
                t = i / (n - 1)
                k = smooth(0.25, 0.6, t) * wave
                nn = out_normal(path[i])
                sd = Vector((0, 0, 1)).cross(nn).normalized()
                path[i] = path[i] + sd * (k * math.sin(ph + TAU * waves * t)) + nn * (k * 0.55 * (1 + math.cos(ph + TAU * waves * t)))
        self.lock(path, width, thick, shape, depth)

    def curl(self, path, r, turns, width, depth=(0.35, 1.0), sides=6, r0=0.35, per=9):
        """Cacho: corda que gira em volta do caminho."""
        n = max(14, int(turns * per))
        base = spline(path, n) if len(path) < n else path
        ph = self.rng.uniform(0, TAU)
        out = []
        for i, p in enumerate(base):
            t = i / (len(base) - 1)
            tan = (base[min(i + 1, len(base) - 1)] - base[max(i - 1, 0)]).normalized()
            nn = out_normal(p)
            nn = nn - tan * nn.dot(tan)
            nn = nn.normalized() if nn.length > 0.1 else tan.orthogonal().normalized()
            sd = tan.cross(nn)
            k = r * lerp(r0, 1, smooth(0, 0.35, t)) * (1 - 0.35 * t)
            ang = ph + TAU * turns * t
            out.append(p + nn * (k * math.sin(ang)) + sd * (k * math.cos(ang)))
        self.lock(out, width, width * 0.85, rope, depth, round_=True, sides=sides)

    def braid(self, path, width, pitch, taper=0.35, sides=6, depth=(0.5, 1.0), per=7, normal=None):
        """Trança de três pernas de verdade ao longo do caminho."""
        length = sum((path[i + 1] - path[i]).length for i in range(len(path) - 1))
        turns = length / pitch
        n = max(12, int(turns * per))
        base = spline(path, n) if len(path) != n else path
        frames = []
        for i, p in enumerate(base):
            tan = (base[min(i + 1, n - 1)] - base[max(i - 1, 0)]).normalized()
            nn = normal(p) if normal else out_normal(p)
            nn = (nn - tan * nn.dot(tan)).normalized()
            frames.append((p, nn, tan.cross(nn).normalized()))
        for leg in range(3):
            out = []
            for i, (p, nn, sd) in enumerate(frames):
                t = i / (n - 1)
                s = width * (1 - taper * t)
                ang = TAU * (turns * t + leg / 3)
                out.append(p + sd * (s * 0.62 * math.sin(ang)) + nn * (s * 0.34 * math.sin(2 * ang)))
            self.lock(out, width * 0.60, width * 0.46, lambda t: 1 - taper * t, depth, round_=True, sides=sides)
        return base

    def blob(self, c, r, squash=(1, 1, 1), rows=8, cols=14, depth=0.8):
        prev = None
        lid = self.next_id()
        for j in range(rows + 1):
            p = lerp(0.12, math.pi - 0.12, j / rows)
            pp, cc = [], []
            for i in range(cols):
                a = TAU * i / cols
                pp.append(c + Vector((math.cos(a) * math.sin(p) * squash[0], math.sin(a) * math.sin(p) * squash[1],
                                      math.cos(p) * squash[2])) * r)
                cc.append((j / rows, i / cols, lid, depth))
            row = self.ring(pp, cc)
            if prev is None:
                self.f.append(tuple(reversed(row)))
            else:
                self.bridge(prev, row)
            prev = row
        self.f.append(tuple(prev))

    def band(self, c, axis, r, h=0.010):
        """Amarração: anel grosso e escuro em volta de um rabo."""
        axis = axis.normalized()
        s = axis.orthogonal().normalized()
        q = axis.cross(s)
        path = [c + s * (r * math.cos(TAU * i / 14)) + q * (r * math.sin(TAU * i / 14)) for i in range(15)]
        self.lock(path, h, h * 0.8, lambda t: 1.0, (0.12, 0.12), normal=lambda p, t: (p - c), round_=True, sides=6)

    def tail(self, tie, ctrl, spread, count, width, thick, n=14, wave=0.0, waves=1.5, shape=sheet, torso=0.03, ends=0.06):
        """Rabo: feixe de mechas que sai do nó, abre no meio e fecha na ponta."""
        base = spline([tie] + ctrl, n)
        for k in range(count):
            ang = TAU * k / count
            rr = spread * (1.0 if k % 3 else 0.55)
            cut = self.rng.uniform(1 - ends * 3, 1.0)
            ph = self.rng.uniform(0, TAU) if wave else 0
            path = []
            for i in range(n):
                t = i / (n - 1) * cut
                x = t * (n - 1)
                j0 = min(int(x), n - 2)
                p = base[j0].lerp(base[j0 + 1], x - j0)
                tan = (base[j0 + 1] - base[j0]).normalized()
                sd = Vector((1, 0, 0))
                sd = (sd - tan * sd.dot(tan)).normalized()
                nn = tan.cross(sd)
                fat = (0.30 + 0.70 * smooth(0, 0.35, t)) * (1 - 0.65 * smooth(0.55, 1.0, t))
                off = sd * (math.cos(ang) * rr * fat) + nn * (math.sin(ang) * rr * fat * 0.8)
                if wave:
                    off += sd * (wave * smooth(0.15, 0.5, t) * math.sin(ph * 0.25 + TAU * waves * t))
                path.append(p + off)
            clear(path, 0.006, torso, 1)
            c0 = base

            def nrm(p, t, c0=c0, n=n):
                q = c0[min(n - 1, int(round(t * (n - 1))))]
                v = p - q
                return v if v.length > 1e-4 else Vector((0, 1, 0.2))
            self.lock(path, width, thick, shape, (0.55, 1.0), normal=nrm)


CROWN = (180, 24)
LEFT, RIGHT = 1, -1
BUZZ = 0.02      # número de mecha reservado: cabelo raspado (o shader pinta pontilhado)
PUFF = 0.035     # idem: cabelo crespo


def top(x, y, off=0.0):
    """Ponto do alto da cabeça visto de cima (x para o lado, y para trás)."""
    z = 0.17
    for _ in range(8):
        d = Vector((x, y - CENTER.y, z)).normalized()
        z = max(0.03, (d * rad(d)).z)
    return on(d, off)


def around(n, start=-180, stop=180, shift=0.0):
    step = (stop - start) / n
    return [start + step * (i + 0.5 + shift) for i in range(n)]


# --- curtos -------------------------------------------------------------------------------
def style_raspado(m):
    m.cap(CROWN, HIGH, 0.0032, jag=0.15, depth=0.75, rows=16, cols=128, id_=BUZZ)


def side_crop(m, keys=HAIRLINE, w=0.022, off=0.006, full=True):
    """Laterais e nuca curtas, penteadas para baixo e para trás."""
    for row, (f0, f1, n) in enumerate([(0.46, 1.03, 18), (0.22, 0.84, 16), (0.02, 0.56, 12)][:3 if full else 2]):
        for a in around(n, 60, 300, 0.5 * (row % 2)):
            back = -14 if a < 180 else 14
            m.comb(CROWN, a + m.j(3), f0 + m.j(0.03), f1 + m.j(0.05), off + 0.002 * row, w, 0.006, keys=keys, twist=back, tip=0.004,
                   n=8, depth=(0.4, 0.9))


def style_topete(m):
    m.cap(CROWN, HIGH, 0.005, depth=0.4)
    side_crop(m, keys=HIGH)
    # nasce na testa, sobe, vira e deita para trás
    for layer, (count, half, lift, back) in enumerate([(8, 0.078, 0.0, 0.100), (7, 0.066, 0.010, 0.066), (5, 0.046, 0.019, 0.030)]):
        for i in range(count):
            x = lerp(-half, half, i / (count - 1)) + m.j(0.002)
            s = (abs(x) / 0.078) ** 2
            h = lerp(0.050, 0.020, s) + lift
            y0 = -0.099 + 0.030 * s + 0.013 * layer
            sweep = 0.012
            ctrl = [top(x * 0.95, y0 + 0.003, -0.006), top(x * 0.98, y0 - 0.006, h * 0.45), top(x + sweep * 0.3, y0 + 0.022, h),
                    top(x * 0.95 + sweep, lerp(y0, back, 0.55), h * 0.95), top(x * 0.85 + sweep, back + m.j(0.008), h * 0.50 + 0.004)]
            m.lock(spline(ctrl, 12), 0.019, 0.012, leaf if layer < 2 else spike, (0.5, 1.0))


def style_curto(m):
    m.cap(CROWN, HAIRLINE, 0.006, depth=0.35)
    for row, (f0, f1, n, off) in enumerate([(0.50, 1.02, 20, 0.010), (0.30, 0.82, 17, 0.015), (0.12, 0.60, 12, 0.020), (0.0, 0.40, 7, 0.024)]):
        for a in around(n, shift=0.5 * (row % 2)):
            front = 1 - smooth(45, 80, abs(norm180(a)))
            m.comb(CROWN, a + m.j(5), f0, f1 + m.j(0.05) + 0.06 * front, off + m.j(0.003), 0.021, 0.010, twist=18 + m.j(10),
                   tip=off * 0.75 + 0.006 + 0.004 * front, n=8)


def style_atras(m):
    m.cap(CROWN, HIGH, 0.005, depth=0.35)
    # tudo corre da testa para a nuca, em mechas longas e baixas
    for s in (LEFT, RIGHT):
        for (a, dp, pm, pe, ae) in [(77, 9, 66, 112, 146), (70, 5, 60, 106, 152), (63, 3, 52, 100, 158), (55, 1, 42, 94, 163)]:
            ctrl = [sph(s * a, edge(a, HIGH) - dp, -0.005), sph(s * (a + 14), pm - 1, 0.008), sph(s * 112, pm + 4, 0.013), sph(s * 134, lerp(pm, pe, 0.5), 0.014),
                    sph(s * (ae + m.j(3)), pe, 0.014)]
            m.lock(clear(spline(ctrl, 12)), 0.021, 0.010, sheet)
    for i in range(11):
        x = lerp(-0.088, 0.088, i / 10)
        lat = abs(x) / 0.088
        s = 1 if x > 0 else -1
        h = lerp(0.026, 0.013, lat ** 1.5)
        y0 = -0.098 + 0.040 * lat ** 2
        ctrl = [top(x * 0.94, y0 + 0.002, -0.005), top(x * 0.96, y0 + 0.004, h * 0.42), top(x, y0 + 0.045, h), top(x * 1.02, 0.045, h),
                top(x * 0.98, 0.115, h * 0.9), sph(180 - s * lat * 50, 74, h * 0.8), sph(180 - s * lat * 40, 103 + m.j(5), 0.016)]
        m.lock(clear(spline(ctrl, 16)), 0.021, 0.012, sheet, (0.5, 1.0))
    for a in (-38, -19, 0, 19, 38):     # pontinhas viradas na nuca
        ctrl = [sph(180 + a, 72, 0.004), sph(180 + a, 94, 0.016), sph(180 + a * 1.1, 112, 0.020), sph(180 + a * 1.2, 119, 0.034)]
        m.lock(spline(ctrl, 8), 0.022, 0.010, leaf)


def spikes(m, rows, width, thick, back=0.0, skip_front=0):
    """Mechas que correm com o cabelo e descolam em ponta, em camadas de baixo para cima.
    rows: (f0, f1, quantas, altura no meio, altura da ponta, puxão da ponta)."""
    for r, (f0, f1, n, off, tip, pull) in enumerate(rows):
        for a in around(n, shift=0.5 * (r % 2)):
            aa = a + m.j(6)
            if abs(norm180(aa)) < skip_front and r < 2:
                continue
            k = 1 + m.j(0.22)
            m.comb(CROWN, aa, f0, f1 + m.j(0.05), off, width, thick, spike, twist=m.j(16), tip=tip * k, n=9, pull=Vector(pull) * k, depth=(0.32, 1.0))


def bangs(m, specs, width=0.021, thick=0.010, off=0.014):
    """Franja: (raiz_a, raiz_p, ponta_a, ponta_p, altura da ponta)."""
    for ra, rp, a, p, tip in specs:
        o, e = dirv(ra, rp), dirv(a, p)
        ctrl = [on(o, -0.004), on(slerp(o, e, 0.36), off * 1.15), on(slerp(o, e, 0.7), off * 1.1), on(e, tip)]
        m.lock(clear(spline(ctrl, 10), 0.005), width, thick, leaf)


def crest(m, xs, ys, length, lean, width, thick, spread=0.45, n=9):
    """Tufos plantados em grade no alto da cabeça, todos penteados para o mesmo lado (`lean`)."""
    for j, y in enumerate(ys):
        for i in range(len(xs) - (j % 2)):
            x = xs[i] if j % 2 == 0 else (xs[i] + xs[i + 1]) / 2
            x, yy = x + m.j(0.005), y + m.j(0.005)
            root = top(x, yy, -0.008)
            d = (root - CENTER).normalized()
            if math.degrees(math.acos(d.z)) > edge(math.degrees(math.atan2(d.x, -d.y))) - 1.5:
                continue        # fora da linha do cabelo viraria chifre na têmpora
            L = length(x, yy) * (1 + m.j(0.13))
            way = (d * spread + lean(x, yy)).normalized()
            mid = root + (d * 0.75 + way * 0.6).normalized() * L * 0.45
            m.lock(spline([root, mid, mid + way * L * 0.6], n), width, thick, spike, (0.35, 1.0), normal=lambda q, t, d=d, w=way: (d - w * d.dot(w)) + Vector((0, -0.05, 0.1)))


def style_espetado(m):
    m.cap(CROWN, HAIRLINE, 0.007, depth=0.3)
    # lados e nuca: curtos, com a ponta solta
    spikes(m, [(0.50, 1.02, 17, 0.013, 0.020, (0, 0.006, 0)), (0.28, 0.86, 16, 0.019, 0.036, (0, 0.012, 0.010)),
               (0.06, 0.62, 13, 0.021, 0.040, (0, 0.012, 0.016))], 0.026, 0.014)
    crest(m, [-0.080, -0.048, -0.016, 0.016, 0.048, 0.080], [0.125, 0.090, 0.055, 0.020, -0.015, -0.050, -0.078, -0.094],
          lambda x, y: 0.092 - 4.0 * x * x, lambda x, y: Vector((x * 3.0, (y - 0.02) * 4.5, 0.75)), 0.025, 0.017)


def style_heroi(m):
    m.cap(CROWN, HAIRLINE, 0.007, depth=0.28)
    spikes(m, [(0.52, 1.12, 15, 0.016, 0.036, (0, 0.045, -0.012)), (0.26, 0.98, 15, 0.026, 0.062, (0, 0.085, 0.004)),
               (0.05, 0.74, 12, 0.030, 0.070, (0, 0.090, 0.014))], 0.031, 0.018, skip_front=50)
    crest(m, [-0.080, -0.040, 0.0, 0.040, 0.080], [0.125, 0.088, 0.048, 0.008, -0.032, -0.064],
          lambda x, y: 0.150 - 4.0 * x * x, lambda x, y: Vector((x * 4.5, 0.62 + (y - 0.02) * 2.2, 0.42)), 0.031, 0.020, spread=0.35, n=10)
    for s in (LEFT, RIGHT):       # mechas que emolduram o rosto
        ctrl = [sph(s * 34, 22, -0.004), sph(s * 48, 42, 0.028), sph(s * 64, 64, 0.026), sph(s * 72, 88, 0.018), sph(s * 66, 103, 0.012)]
        m.lock(clear(spline(ctrl, 12)), 0.025, 0.013, leaf)
    bangs(m, [(-26, 24, -48, 66, 0.022), (-12, 22, -29, 69, 0.019), (4, 22, -7, 71, 0.016), (14, 22, 15, 66, 0.018), (28, 24, 38, 68, 0.021)], 0.028, 0.014, 0.028)


def style_moicano(m):
    m.cap(CROWN, HIGH, 0.0030, jag=0.15, depth=0.72, rows=16, cols=128, id_=BUZZ)     # lados raspados
    seq = [(0, 46), (0, 36), (0, 25), (0, 13), (180, 0), (180, 13), (180, 26), (180, 39), (180, 52), (180, 65), (180, 78), (180, 90), (180, 101)]
    for i, (a, p) in enumerate(seq):       # crista: mechas de lado, uma por cima da outra, em três camadas
        d = dirv(a, p)
        size = (0.066, 0.092, 0.108, 0.116, 0.118, 0.114, 0.106, 0.096, 0.085, 0.074, 0.062, 0.050, 0.038)[i]
        for x in (0, -1, 1):
            k = size * (1.0 if x == 0 else 0.80) * (1 + m.j(0.08))
            root = on(d, -0.010) + Vector((x * 0.017, 0, 0))
            back = Vector((0, 0.55, 0.12))
            mid = root + (d + back * 0.20).normalized() * k * 0.55 + Vector((x * 0.003, 0, 0))
            tip = mid + (d + back * 0.85).normalized() * k * 0.52 - Vector((x * 0.006, 0, 0))
            m.lock(spline([root, mid, tip], 9), 0.030, 0.013, spike, (0.4, 1.0), normal=lambda q, t, x=x: Vector((x or 1, 0, 0.1)))


# --- riscas e franjas -----------------------------------------------------------------------
def part_comb(m, part, a, a_end, p_end, off, width, thick=0.011, tip=0.012, shape=leaf, n=12):
    """Do ponto `part` da risca até (a_end, p_end), subindo primeiro para dar volume."""
    o = dirv(*part)
    if shape is leaf:
        shape = parted
    e = dirv(a_end, p_end)
    mid = dirv(a, lerp(part[1], p_end, 0.5))
    ctrl = [on(o, 0.005), on(slerp(o, mid, 0.55), off), on(mid, off * 1.15), on(slerp(mid, e, 0.55), off * 0.95), on(e, tip)]
    m.lock(clear(spline(ctrl, n), 0.005), width, thick, shape)


def back_layers(m, z=None, off=0.018):
    for row, (f0, f1, n) in enumerate([(0.46, 1.05, 12), (0.18, 0.86, 11), (0.0, 0.58, 9)]):
        for a in around(n, 88, 272, 0.4 * (row % 2)):
            m.comb(CROWN, a + m.j(4), f0, f1 + m.j(0.04), off + 0.003 * row, 0.026, 0.011, twist=(8 if a < 180 else -8), tip=off * 0.6, n=9)


def style_cortina(m):
    m.cap((0, 18), HAIRLINE, 0.006, depth=0.32)
    back_layers(m)
    for s in (LEFT, RIGHT):
        # a cortina abre na risca do meio e desce curvando pela têmpora
        for (rp, a, ae, pe, off, tip) in [(2, 104, 118, 72, 0.022, 0.016), (11, 90, 106, 74, 0.024, 0.018), (20, 74, 95, 76, 0.026, 0.022), (28, 58, 82, 82, 0.028, 0.022),
                                          (36, 42, 69, 85, 0.029, 0.018), (43, 30, 58, 76, 0.028, 0.020)]:
            part_comb(m, (s * 3, rp), s * a, s * ae, pe + m.j(2), off, 0.026, 0.012, tip)
        part_comb(m, (s * 2, 47), s * 20, s * 47, 65, 0.022, 0.015, 0.009, 0.020)


def style_lateral(m):
    part = 32       # risca do lado esquerdo; a franja varre para a direita
    m.cap((part, 20), HAIRLINE, 0.006, depth=0.32)
    back_layers(m)
    for (rp, a, ae, pe, off, tip) in [(4, 118, 126, 72, 0.020, 0.012), (14, 96, 106, 70, 0.020, 0.012), (26, 72, 88, 74, 0.018, 0.012), (36, 58, 72, 78, 0.016, 0.010)]:
        part_comb(m, (part + 4, rp), a, ae, pe, off, 0.024, 0.010, tip)
    for (rp, a, ae, pe, off, tip) in [(2, -112, -122, 70, 0.024, 0.014), (11, -90, -104, 74, 0.027, 0.018), (20, -66, -86, 80, 0.030, 0.020), (28, -46, -72, 82, 0.034, 0.020), (35, -28, -58, 78, 0.036, 0.020),
                                      (41, -12, -44, 70, 0.034, 0.020), (46, 4, -28, 65, 0.028, 0.018), (49, 14, -10, 61, 0.020, 0.014)]:
        part_comb(m, (part, rp), a, ae, pe + m.j(1.5), off, 0.025, 0.012, tip, n=13)


# --- médios e longos --------------------------------------------------------------------------
def style_medio(m):
    m.cap(CROWN, HAIRLINE, 0.007, depth=0.3)
    for row, (rp, n, z, off) in enumerate([(50, 13, 1.475, 0.016), (24, 13, 1.505, 0.023), (3, 12, 1.550, 0.029)]):
        for a in around(n, 78, 282, 0.45 * (row % 2)):
            m.hang(0, rp, a + m.j(4), z + m.j(0.020), off, 0.030, 0.013, flare=0.020 + m.j(0.012), n=14, crown=True)
    for s in (LEFT, RIGHT):
        m.hang(s * 40, 14, s * 74, 1.530, 0.024, 0.022, 0.011, flare=0.006, n=13, shape=leaf)
        m.hang(s * 30, 18, s * 62, 1.575, 0.025, 0.019, 0.011, n=12, shape=leaf)
    bangs(m, [(-120, 10, -50, 69, 0.016), (-150, 10, -33, 67, 0.014), (-165, 11, -17, 66, 0.013), (180, 11, 0, 63, 0.014), (165, 11, 17, 65, 0.014), (150, 10, 34, 66, 0.015), (120, 10, 50, 69, 0.016)],
          0.026, 0.013, 0.025)


def style_chanel(m):
    m.cap(CROWN, HAIRLINE, 0.008, depth=0.3)
    for row, (rp, n, off) in enumerate([(36, 15, 0.020), (3, 15, 0.030)]):
        for a in around(n, 66, 294, 0.5 * row):
            z = lerp(1.548, 1.520, smooth(150, 80, abs(norm180(a))))      # mais comprido na frente
            m.hang(0, rp, a, z + 0.006 * row + m.j(0.003), off, 0.032, 0.014, tuck=0.030, n=14, out=1.12, crown=True)
    for s in (LEFT, RIGHT):
        m.hang(s * 40, 10, s * 63, 1.526, 0.027, 0.021, 0.012, tuck=0.016, n=13)
    for layer, (half, n, pe) in enumerate([(50, 8, 67), (42, 6, 65)]):     # franja cheia, reta
        for i in range(n):
            a = lerp(-half, half, i / (n - 1))
            ctrl = [sph(180 - a * 1.2, 13, 0.006), sph(a * 0.95, 24, 0.022 + 0.004 * layer), sph(a * 0.95, 47, 0.025 + 0.003 * layer), sph(a, pe + abs(a) * 0.07 + m.j(0.8), 0.013 + 0.003 * layer)]
            m.lock(clear(spline(ctrl, 12), 0.005), 0.022, 0.011, sheet)


def long_hair(m, z, wave=0.0, waves=2.0, vol=1.0, part=2, width=0.031):
    m.cap((0, 16), HAIRLINE, 0.007, depth=0.3)
    # camadas das costas: caem juntas, sem abrir por cima dos braços
    for row, (rp, n, dz, off) in enumerate([(46, 9, 0.0, 0.016), (22, 9, 0.035, 0.024), (2, 8, 0.085, 0.031)]):
        for a in around(n, 104, 256, 0.45 * (row % 2)):
            aa = a + m.j(3)
            lat = abs(180 - aa) / 76
            m.hang(0, rp, aa, z + dz + 0.10 * lat ** 2 + m.j(0.022), off * vol, width, 0.012, wave=wave, waves=waves,
                   flare=-0.030 * lat + 0.012, n=20 if wave else 17, torso=0.050 + 0.006 * row, back=0.03 * lat,
                   crown=True)
    for s in (LEFT, RIGHT):
        for rp in (0, 9, 18, 27, 36):         # fecha o alto dos dois lados da risca
            part_comb(m, (s * part, rp), s * lerp(112, 62, rp / 36), s * lerp(118, 74, rp / 36), 56, 0.015 * vol, 0.024, 0.010, 0.010, n=9)
        # lados: da risca, por cima da orelha, para a frente do ombro
        for (rp, a, zz, off, w) in [(3, 110, 1.47, 0.030, 0.026), (13, 97, 1.45, 0.028, 0.026), (24, 84, 1.42, 0.026, 0.024), (34, 72, 1.385, 0.023, 0.021)]:
            m.hang(s * part, rp, s * a, zz + m.j(0.012), off * vol, w, 0.011, wave=wave, waves=waves * 0.8, n=20 if wave else 16, flare=0.004, torso=0.022)
        part_comb(m, (s * part, 44), s * 34, s * 62, 76, 0.024 * vol, 0.016, 0.009, 0.018)


def style_longo(m):
    long_hair(m, 1.16)


def style_ondulado(m):
    long_hair(m, 1.20, 0.013, 2.6, 1.25, width=0.029)


# --- presos -----------------------------------------------------------------------------------
def wisps(m, long_=True):
    for s in (LEFT, RIGHT):
        ctrl = [sph(s * 24, 47, -0.003), sph(s * 42, 50, 0.018), sph(s * 60, 66, 0.020), sph(s * 66, 86, 0.016), sph(s * 60, 104 if long_ else 92, 0.012)]
        m.lock(clear(spline(ctrl, 12)), 0.012, 0.008, leaf)


def pulled(m, tie, n=22, width=0.021, thick=0.008, off=0.006, keys=HIGH):
    """Cabelo esticado da linha do cabelo até o nó."""
    m.cap(CROWN if tie[1] > 60 else tie, keys, 0.007, depth=0.42)
    t = dirv(*tie)
    for a in around(n):
        e = dirv(a, edge(a, keys) - 1)
        ctrl = []
        for f, h in ((0, -0.004), (0.25, off + 0.004), (0.55, off + 0.006), (0.80, off + 0.005), (0.97, off + 0.003)):
            d = slerp(e, t, f)
            aa, pp = math.degrees(math.atan2(d.x, -d.y)), math.degrees(math.acos(d.z))
            if 78 < abs(aa) < 122 and f > 0:       # passa por cima da orelha, não por dentro
                pp = min(pp, 66 + 0.5 * max(0, abs(aa) - 104))
            ctrl.append(sph(aa, pp, h))
        m.lock(spline(ctrl, 10), width, thick, lambda x: 0.55 + 0.45 * math.sin(math.pi * min(1, x * 1.1 + 0.15)) if x < 0.8 else 0.6, (0.6, 0.9))


def style_coque(m):
    tie = (180, 42)
    pulled(m, tie)
    d = dirv(*tie)
    c = on(d, 0.045)
    s = Vector((1, 0, 0))
    q = d.cross(s).normalized()
    m.blob(c, 0.044, depth=0.35)
    for k in range(9):             # mechas enroladas em volta do coque
        a0 = TAU * k / 9
        path = []
        for i in range(12):
            t = i / 11
            lat = lerp(-1.05, 1.25, t)
            ang = a0 + 2.1 * t
            path.append(c + (s * math.cos(ang) + q * math.sin(ang)) * (0.047 * math.cos(lat)) + d * (0.046 * math.sin(lat)))
        m.lock(path, 0.018, 0.010, lambda t: 0.35 + 0.65 * math.sin(math.pi * lerp(0.12, 0.92, t)), (0.7, 1.0), normal=lambda p, t: p - c)
    m.band(on(d, 0.008), d, 0.036, 0.007)
    wisps(m)


def style_rabo(m):
    tie = (180, 40)
    pulled(m, tie)
    d = dirv(*tie)
    base = on(d, 0.012)
    m.tail(base, [on(d, 0.065) + Vector((0, 0.012, 0.018)), Vector((0, 0.278, 1.715)), Vector((0, 0.282, 1.56)), Vector((0, 0.250, 1.40)), Vector((0, 0.235, 1.25))],
           0.042, 15, 0.027, 0.012, n=16)
    m.band(on(d, 0.022), d, 0.021, 0.008)
    wisps(m)
    bangs(m, [(8, 36, -52, 72, 0.016), (12, 35, -36, 69, 0.016), (14, 36, -18, 65, 0.015), (18, 36, 34, 66, 0.016), (22, 36, 52, 73, 0.016)], 0.018, 0.010, 0.022)     # franja de lado


def style_samurai(m):
    # metade presa no alto, metade solta até os ombros
    tie = (180, 34)
    pulled(m, tie, 22)
    for row, (rp, n, z) in enumerate([(52, 9, 1.40), (36, 8, 1.45)]):
        for a in around(n, 108, 252, 0.4 * row):
            m.hang(a, rp, a, z + m.j(0.02), 0.013 + 0.005 * row, 0.029, 0.011, n=15, hug=0.15)
    d = dirv(*tie)
    m.tail(on(d, 0.012), [on(d, 0.055) + Vector((0, 0.0, 0.016)), Vector((0, 0.225, 1.800)), Vector((0, 0.262, 1.700)), Vector((0, 0.268, 1.600))], 0.026, 11, 0.021, 0.011, n=11, shape=leaf)
    m.band(on(d, 0.020), d, 0.018, 0.008)
    wisps(m)


def style_marias(m):
    m.cap((180, 6), HIGH, 0.006, depth=0.35)
    for s in (LEFT, RIGHT):
        ta, tp = s * 116, 52
        t = dirv(ta, tp)
        # da risca central (testa -> nuca) até o nó de cada lado
        line = [(0, 47), (0, 36), (0, 24), (0, 12), (180, 2), (180, 16), (180, 32), (180, 50), (180, 68), (180, 86), (180, 103)]
        for (a, p) in line:
            o = dirv(a, p)
            m.lock(clear(spline([on(o, -0.002), on(slerp(o, t, 0.3), 0.012), on(slerp(o, t, 0.65), 0.013), on(slerp(o, t, 0.97), 0.008)], 8), 0.004),
                   0.021, 0.009, lambda x: 0.75 if x < 0.7 else 0.6, (0.7, 0.8))
        for (a, p) in [(22, 48), (44, 51), (62, 59), (80, 72), (104, 74), (124, 94), (145, 109), (165, 114)]:
            o = dirv(s * a, p)
            m.lock(clear(spline([on(o, -0.003), on(slerp(o, t, 0.4), 0.010), on(slerp(o, t, 0.95), 0.008)], 7), 0.004), 0.018, 0.008, lambda x: 0.8, (0.7, 0.8))
        x = s * 1.0
        m.tail(on(t, 0.010), [on(t, 0.055) + Vector((0, 0.004, 0.016)), Vector((x * 0.212, 0.088, 1.675)), Vector((x * 0.216, 0.092, 1.55)), Vector((x * 0.205, 0.092, 1.44)),
                              Vector((x * 0.190, 0.088, 1.35))], 0.034, 12, 0.024, 0.011, n=14, wave=0.006)
        m.band(on(t, 0.018), t, 0.019, 0.008)
    wisps(m, False)
    bangs(m, [(a * 0.6, 28, a, 66 + abs(a) * 0.08, 0.013) for a in (-50, -34, -19, -5, 9, 24, 38, 52)], 0.022, 0.011, 0.021)


def style_tranca(m):
    tie = (180, 90)
    pulled(m, tie, 24, 0.029, 0.010)
    d = dirv(*tie)
    base = on(d, 0.010)
    path = clear(spline([base, base + Vector((0, 0.030, -0.018)), Vector((0, 0.205, 1.49)), Vector((0, 0.222, 1.38)), Vector((0, 0.222, 1.27)), Vector((0, 0.205, 1.14))], 24), 0.02, 0.058, 1)
    m.braid(path, 0.034, 0.105)
    end = path[-1]
    m.band(end + Vector((0, 0, 0.004)), Vector((0, 0, 1)), 0.013, 0.007)
    for k in range(5):
        ang = TAU * k / 5
        o = Vector((math.cos(ang), math.sin(ang), 0)) * 0.010
        m.lock(spline([end + o * 0.6, end + o * 1.6 + Vector((0, 0, -0.030)), end + o * 0.7 + Vector((0, 0, -0.072 - m.j(0.01)))], 6), 0.012, 0.009, leaf, (0.8, 1.0), normal=lambda p, t, o=o: o)
    wisps(m)
    bangs(m, [(-10, 28, -50, 71, 0.016), (-6, 28, -33, 68, 0.015), (-2, 28, -15, 64, 0.014), (4, 28, 17, 64, 0.014), (8, 28, 35, 69, 0.015), (12, 28, 51, 72, 0.016)], 0.019, 0.010, 0.022)


# --- crespos, cachos, tranças -----------------------------------------------------------------
def style_black(m):
    rng = m.rng
    seeds = []
    for i in range(420):         # caroços de cabelo crespo espalhados por igual (espiral de Fibonacci)
        z = 1 - 1.62 * (i + 0.5) / 420
        r = math.sqrt(max(0, 1 - z * z))
        a = i * 2.399963
        seeds.append((Vector((r * math.cos(a) + rng.uniform(-.045, .045), r * math.sin(a) + rng.uniform(-.045, .045), z + rng.uniform(-.045, .045))).normalized(),
                      rng.uniform(0.45, 1.2)))
    tree = KDTree(len(seeds))
    for i, (d, _) in enumerate(seeds):
        tree.insert(d, i)
    tree.balance()

    def puff(a, t, d):
        _, i, dist = tree.find(d)
        lump = max(0.0, 1 - (dist / 0.082) ** 2)
        # bola centrada um pouco acima e atrás do crânio; fecha depressa na linha do cabelo
        c = Vector((0, 0.016, 0.076))
        k = d.dot(c)
        ball = k + math.sqrt(max(0, k * k - c.length_squared + 0.198 ** 2))
        full = max(0.012, ball - rad(d))
        grow = math.sin(min(1.0, (1 - t) * 4.2 + 0.02) * math.pi / 2) ** 0.6
        return full * grow + 0.013 * lump * seeds[i][1] * (0.4 + 0.6 * grow)
    keys = [(0, 50), (20, 50), (40, 53), (56, 59), (70, 68), (90, 70), (110, 76), (130, 92), (150, 104), (180, 108)]
    m.cap(CROWN, keys, 0.002, jag=0.0, depth=0.5, rows=10, cols=64, id_=BUZZ)      # couro coberto: é o que fica debaixo de chapéu
    m.cap((180, 12), keys, 0.004, depth=0.80, cols=136, rows=54, bump=puff, jag=0.8, id_=PUFF)
    # profundidade: vale entre os caroços fica escuro
    for i, v in enumerate(m.v):
        d = (v - CENTER).normalized()
        dist = tree.find(d)[2]
        c = m.c[i]
        m.c[i] = (c[0], c[1], c[2], lerp(1.0, 0.30, smooth(0.030, 0.085, dist)))


def style_cachos(m):
    m.cap(CROWN, HAIRLINE, 0.018, depth=0.18)
    for row, (rp, n, z, off) in enumerate([(66, 14, 1.505, 0.020), (44, 14, 1.535, 0.033), (22, 12, 1.580, 0.044)]):
        for a in around(n, 74, 286, 0.5 * (row % 2)):
            o, w = dirv(a, rp), dirv(a + m.j(5), 80)
            wide = on(w, off)
            flat = Vector((w.x, w.y, 0)).normalized()
            zz = z + m.j(0.02)
            m.curl(clear(spline([on(o, 0.002), on(slerp(o, w, 0.5), off * 1.1), wide, wide + flat * 0.010 + Vector((0, 0, (zz - wide.z) * 0.55)),
                                 wide + flat * 0.004 + Vector((0, 0, zz - wide.z))], 26), 0.010, 0.02), 0.0135, 2.9 + m.j(0.4), 0.0145, per=8, sides=5)
    for (ra, rp, a, p, off) in [(-40, 22, -62, 74, 0.030), (-20, 20, -42, 62, 0.030), (0, 18, -20, 58, 0.030), (14, 18, 2, 56, 0.030), (26, 18, 24, 58, 0.030), (40, 20, 45, 62, 0.030), (52, 24, 64, 76, 0.030),
                                (-90, 14, -84, 48, 0.036), (90, 14, 84, 48, 0.036), (-140, 12, -120, 40, 0.036), (140, 12, 120, 40, 0.036), (180, 8, 160, 42, 0.036), (180, 8, -160, 42, 0.036),
                                (0, 4, -50, 36, 0.036), (0, 4, 10, 36, 0.036), (0, 4, 60, 36, 0.036), (0, 6, -30, 48, 0.036), (0, 6, 34, 48, 0.036), (-90, 20, -76, 68, 0.030), (90, 20, 78, 68, 0.030)]:
        o, e = dirv(ra, rp), dirv(a, p)
        m.curl(clear(spline([on(o, 0.004), on(slerp(o, e, 0.35), off), on(slerp(o, e, 0.7), off), on(e, off * 0.62)], 22), 0.012), 0.0130, 2.4 + m.j(0.4), 0.0150, per=8, sides=5)


def dread(m, path, r=0.0122):
    lid = m.rng.uniform(0, 9)
    m.lock(path, r, r, lambda t: max(0.45, (1.0 + 0.13 * math.sin(lid + t * 34)) * (1 - 0.25 * t)) if t < 0.97 else 0.4, (0.45, 1.0), round_=True, sides=6)


def style_dreads(m):
    m.cap(CROWN, HAIRLINE, 0.007, depth=0.22, ribs=30, rib=0.003)
    for row, (rp, n, z, off) in enumerate([(60, 16, 1.44, 0.014), (36, 16, 1.46, 0.026), (12, 14, 1.49, 0.037)]):
        for a in around(n, 80, 280, 0.5 * (row % 2)):
            aa = a + m.j(3)
            o, w = dirv(aa, rp), dirv(aa, 78)
            wide = on(w, off)
            flat = Vector((w.x, w.y, 0)).normalized()
            zz = z + m.j(0.03)
            path = clear(spline([on(o, 0.002), on(slerp(o, w, 0.5), off), wide, wide + flat * (0.008 + m.j(0.006)) + Vector((m.j(0.006), 0, (zz - wide.z) * 0.5)),
                                 wide - flat * 0.004 + Vector((m.j(0.010), m.j(0.008), zz - wide.z))], 18), 0.008, 0.022)
            dread(m, path)
    for (ra, rp, a, z, off) in [(30, 24, 72, 1.50, 0.022), (12, 20, 62, 1.55, 0.026), (-30, 24, -72, 1.49, 0.022), (-12, 20, -62, 1.54, 0.026)]:
        o, w = dirv(ra, rp), dirv(a, 74)
        wide = on(w, off)
        flat = Vector((w.x, w.y, 0)).normalized()
        dread(m, clear(spline([on(o, 0.002), on(slerp(o, w, 0.5), off), wide, wide + flat * 0.003 + Vector((0, 0, (z - wide.z) * 0.6)), wide - flat * 0.004 + Vector((0, 0, z - wide.z))], 16), 0.008))
    for (ra, rp, a, p) in [(-6, 16, -47, 66), (4, 14, 46, 64), (0, 12, -31, 62), (0, 10, 29, 61), (0, 12, -15, 57), (0, 12, 12, 58), (0, 10, -80, 66), (0, 10, 82, 66)]:
        o, e = dirv(ra, rp), dirv(a, p)
        dread(m, clear(spline([on(o, 0.002), on(slerp(o, e, 0.35), 0.022), on(slerp(o, e, 0.7), 0.022), on(e, 0.013)], 13), 0.008))


def style_nago(m):
    m.cap(CROWN, HIGH, 0.0025, jag=0.15, depth=0.45, id_=BUZZ)       # couro entre as tranças
    lanes = (-62, -47, -32, -16, 0, 16, 32, 47, 62)
    for a in lanes:
        s = 1 if a > 0 else -1
        lat = abs(a)
        side_p = lat * 0.86
        ctrl = [sph(a * 0.92, edge(a, HIGH) - 0.5, 0.003), sph(s * lerp(0, 80, lat / 60), lerp(26, 52, lat / 60), 0.007), sph(s * 100, side_p * 0.82 + 2, 0.008),
                sph(180 - s * lat * 0.95, 52 + lat * 0.12, 0.008), sph(180 - s * lat * 0.72, 84, 0.008), sph(180 - s * lat * 0.60, 106, 0.010)]
        path = clear(spline(ctrl, 30), 0.006, 0.02, 0)
        end = path[-1]
        drop = [end + Vector((-s * 0.002, 0.012, -0.035)), end + Vector((-s * 0.004, 0.028, -0.10)), end + Vector((-s * 0.004, 0.030, -0.16 - m.j(0.012)))]
        path += clear(spline([end] + drop, 14), 0.01, 0.026, 0)[1:]
        m.braid(path, 0.0155, 0.050, taper=0.25, sides=4, per=6, depth=(0.9, 1.0))
        tip = path[-1]
        m.blob(tip, 0.0085, (1, 1, 1.3), 5, 8, 0.25)       # conta na ponta


STYLES = {
    # id no criador: (peça, função)
    "topete": ("undercut_topete", style_topete), "medio": ("medio_ombro", style_medio), "atras": ("atras", style_atras),
    "espetado": ("espetado", style_espetado), "chanel": ("chanel", style_chanel), "coque": ("coque", style_coque),
    "raspado": ("raspado", style_raspado), "curto": ("curto", style_curto), "lateral": ("lateral", style_lateral),
    "cortina": ("cortina", style_cortina), "heroi": ("heroi", style_heroi), "moicano": ("moicano", style_moicano),
    "longo": ("longo", style_longo), "ondulado": ("ondulado", style_ondulado), "rabo": ("rabo", style_rabo),
    "samurai": ("samurai", style_samurai), "marias": ("marias", style_marias), "tranca": ("tranca", style_tranca),
    "black": ("black", style_black), "cachos": ("cachos", style_cachos), "dreads": ("dreads", style_dreads), "nago": ("nago", style_nago),
}
MORPHS = ("body_masculine", "body_feminine", "body_muscular", "body_thin", "body_heavy", "head_size", "face_width", "jaw_width", "chin_length",
          "cheeks_full", "brow_ridge", "face_long", "chin_pointed")


def key_points(key):
    co = np.zeros(len(pts) * 3, np.float32)
    key.data.foreach_get("co", co)
    return co.reshape(-1, 3)


_keys = body.data.shape_keys.key_blocks
DELTAS = {k.name: key_points(k) - key_points(_keys[0]) for k in _keys if k.name in MORPHS}


def near(q):
    hits = kd.find_n(q, 5)
    w = [1 / (d + .003) for _, _, d in hits]
    return [(i, x / sum(w)) for (_, i, _), x in zip(hits, w)]


def build(name, m):
    mesh = bpy.data.meshes.new("Sculpt_" + name)
    mesh.from_pydata(m.v, [], m.f)
    mesh.update()
    ob = bpy.data.objects.new("hair__" + name + "_fitted", mesh)
    bpy.context.collection.objects.link(ob)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    mesh.materials.append(material)
    col = mesh.color_attributes.new("strand", "FLOAT_COLOR", "POINT")
    for i, c in enumerate(m.c):
        col.data[i].color = [max(0.0, min(1.0, x)) for x in c]
    mesh.color_attributes.active_color = col
    mesh.color_attributes.render_color_index = 0
    # cabelo comprido: a cabeça leva a raiz, o tronco leva o que cai nas costas
    head = ob.vertex_groups.new(name="head")
    neck = ob.vertex_groups.new(name="neck")
    chest = ob.vertex_groups.new(name="chest")
    for i, v in enumerate(mesh.vertices):
        z = v.co.z
        h = smooth(1.40, 1.57, z)
        c = 1 - smooth(1.28, 1.44, z)
        n = max(0.0, 1 - h - c)
        s = h + c + n
        for g, w in ((head, h / s), (neck, n / s), (chest, c / s)):
            if w > 0.001:
                g.add([i], w, "REPLACE")
    ob.parent = rig
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    ob.shape_key_add(name="Basis")
    # cada vértice copia a deformação dos pontos do corpo mais próximos (crânio em cima, costas embaixo)
    idx, wgt = np.zeros((len(mesh.vertices), 10), int), np.zeros((len(mesh.vertices), 10))
    for i, v in enumerate(mesh.vertices):
        q = v.co
        low = 1 - smooth(1.42, 1.55, q.z)
        for k, (b, w) in enumerate(near(Vector((q.x, q.y, max(q.z, 1.55))))):
            idx[i, k], wgt[i, k] = b, w * (1 - low)
        if low > 0:
            for k, (b, w) in enumerate(near(q)):
                idx[i, 5 + k], wgt[i, 5 + k] = b, w * low
    rest = np.array([v.co for v in mesh.vertices])
    for key_name, delta in DELTAS.items():
        ds = (delta[idx] * wgt[..., None]).sum(axis=1)
        if np.linalg.norm(ds, axis=1).max() < .00001:
            continue
        shape = ob.shape_key_add(name=key_name)
        shape.data.foreach_set("co", (rest + ds).astype(np.float32).ravel())
    tris = sum(len(p.vertices) - 2 for p in mesh.polygons)
    print("FITTED %-16s %6d vertices %6d triângulos" % (name, len(mesh.vertices), tris))
    return ob


objects = []
for index, (style, (name, make)) in enumerate(STYLES.items()):
    if ONLY and style not in ONLY:
        continue
    sculpt = Mesh(524 + index)
    make(sculpt)
    objects.append(build(name, sculpt))

if objects:
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=OUT or str(HERO / "fitted_hair.glb"), use_selection=True, export_animations=False, export_skins=True, export_morph=True,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_image_format="NONE")

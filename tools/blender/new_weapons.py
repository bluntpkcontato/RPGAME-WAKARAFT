"""Armas novas dos heróis: low poly facetado com textura pintada (12 modelos).

    blender -b -P tools/blender/new_weapons.py                      # todas
    blender -b -P tools/blender/new_weapons.py -- ember_blade       # só uma
    blender -b -P tools/blender/new_weapons.py -- --preview <pasta> # contatos para conferir
    blender -b -P tools/blender/new_weapons.py -- --icons           # ícones 128 px da mochila

Convenções (as mesmas das armas de classe, coordenadas já do Godot, export_yup=False):
  espada  : cabo em +Y (centro do punho em y=0.34), lâmina aponta para -Y, largura em X, espessura em Z
  cajado  : origem no meio do punho, +Y sobe até o cristal
  arco    : origem no punho, +X = lado da corda, +Y = lado do polegar
Cada modelo usa 1 textura de 512x512 (8x8 amostras de 64 px) pintada aqui mesmo: degradê,
pinceladas, grão de madeira, couro, brilho nas pedras. Peças que brilham ficam no material
"Mat_<id>_Glow" (o jogo as acende). A cor dos vértices guarda a sombra dos encaixes.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DIR = os.path.join(ROOT, "assets", "weapons")
ART_DIR = os.path.join(ROOT, "docs", "art", "armas_novas")
ICON_DIR = os.path.join(ROOT, "assets", "ui", "icons")
ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = ARGV[ARGV.index("--preview") + 1] if "--preview" in ARGV else ""
ICONS = "--icons" in ARGV
ONLY = [a for a in ARGV if not a.startswith("--") and a != PREVIEW]

CELL, GRID = 64, 8
SIZE = CELL * GRID
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


def V(x, y, z=0.0):
    return Vector((x, y, z))


def H(code):
    code = code.lstrip("#")
    return np.array([int(code[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])


# --- Textura pintada ------------------------------------------------------------------

def _ramp(stops, v):
    pos = [s[0] for s in stops]
    cols = np.array([s[1] for s in stops])
    out = np.zeros(v.shape + (3,))
    for c in range(3):
        out[..., c] = np.interp(v, pos, cols[:, c])
    return out


def _soft(rng, n, size):
    g = rng.random((n, n))
    xs = np.linspace(0, n - 1, size)
    rows = np.array([np.interp(xs, np.arange(n), g[i]) for i in range(n)])
    return np.array([np.interp(xs, np.arange(n), rows[:, j]) for j in range(size)]).T - 0.5


class Atlas:
    """Amostras de 64x64: stops = cores de baixo (0) para cima (1); u=0 é a borda, u=1 o centro/espinha."""

    def __init__(self, name, seed):
        self.name = name
        self.rng = np.random.default_rng(seed)
        self.cells = []
        self.index = {}

    def add(self, key, stops, style="metal", hi="", rim=0.0, noise=1.0):
        self.index[key] = len(self.cells)
        self.cells.append({"stops": [(p, H(c)) for p, c in stops], "style": style, "hi": hi, "rim": rim, "noise": noise})

    def idx(self, key):
        return self.index[key]

    def paint(self):
        img = np.ones((SIZE, SIZE, 4))
        img[..., :3] = 0.5
        ys, xs = np.mgrid[0:CELL, 0:CELL]
        U = (xs + 0.5) / CELL
        Vv = 1.0 - (ys + 0.5) / CELL
        for i, c in enumerate(self.cells):
            col = _ramp(c["stops"], Vv)
            n = c["noise"]
            shade = 1.0 + _soft(self.rng, 5, CELL) * 0.16 * n + (self.rng.random((CELL, CELL)) - 0.5) * 0.04 * n
            st = c["style"]
            if st == "metal":
                shade += np.sin((U * 4 + Vv * 12) * math.pi) * 0.035
            elif st == "wood":
                shade += np.sin(U * 40 + _soft(self.rng, 4, CELL) * 16) * 0.07
            elif st == "leather":
                shade += np.sin(U * 54) * np.sin(Vv * 54) * 0.06
            elif st == "cloth":
                shade += np.sin(Vv * 96) * 0.05
            elif st == "bone":
                shade += _soft(self.rng, 6, CELL) * 0.22
            elif st == "gem":
                shade += np.cos((U + Vv) * math.tau * 1.5) * 0.14
            elif st == "facet":       # 8 faixas de tons diferentes: cada faceta da pedra usa uma
                tones = np.array([1.0, 1.22, 0.72, 0.92, 1.12, 0.62, 1.04, 0.82])
                shade += tones[np.clip((U - 0.05) / 0.90 * 8, 0, 7).astype(int)] - 1.0
            elif st == "stone":
                shade += _soft(self.rng, 9, CELL) * 0.26
            if c["rim"] > 0:
                shade *= 1.0 - c["rim"] * np.abs(2 * U - 1) ** 2.2
            if "l" in c["hi"]:
                shade += 0.32 * np.exp(-U / 0.10)
            if "r" in c["hi"]:
                shade += 0.32 * np.exp(-(1 - U) / 0.10)
            col = col * shade[..., None]
            if st == "glow":
                k = np.exp(-(((U - 0.5) ** 2) + ((Vv - 0.5) ** 2)) * 7.0) * 0.25
                col = col + (1 - col) * k[..., None]
            r, q = divmod(i, GRID)
            img[r * CELL:(r + 1) * CELL, q * CELL:(q + 1) * CELL, :3] = np.clip(col, 0, 1)
        return img


# --- Malha: primitivas facetadas ------------------------------------------------------

def _tri(x):
    return abs(2.0 * x - 1.0)


class Builder:
    def __init__(self, atlas):
        self.atlas = atlas
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.verify()
        self._faces = []
        self._xf = Matrix.Identity(4)

    def begin(self, xf=None):
        self._faces = []
        self._xf = xf if xf is not None else Matrix.Identity(4)

    def P(self, p):
        return self._xf @ Vector(p)

    def poly(self, pts, key, uvs, glow=False):
        pts, uvs = _dedupe(pts, uvs)
        if len(pts) < 3:
            return
        cell = self.atlas.idx(key)
        col, row = cell % GRID, cell // GRID
        verts = [self.bm.verts.new(p) for p in pts]
        face = self.bm.faces.new(verts)
        face.material_index = 1 if glow else 0
        face.smooth = False
        for loop, (cu, cv) in zip(face.loops, uvs):
            cu = 0.05 + 0.90 * min(max(cu, 0.0), 1.0)
            cv = 0.05 + 0.90 * min(max(cv, 0.0), 1.0)
            loop[self.uv].uv = ((col + cu) / GRID, 1.0 - (row + 1.0 - cv) / GRID)
        self._faces.append(face)

    def end(self):
        faces = [f for f in self._faces if f.is_valid]
        verts = list({v for f in faces for v in f.verts})
        bmesh.ops.remove_doubles(self.bm, verts=verts, dist=1e-5)
        faces = [f for f in faces if f.is_valid]
        bmesh.ops.recalc_face_normals(self.bm, faces=faces)
        self._faces = []

    # sólidos de revolução em torno de +Y local
    def lathe(self, path, key, sides=8, xf=None, glow=False, phase=0.0):
        self.begin(xf)
        n = len(path)
        rings = []
        for y, r in path:
            if r <= 1e-6:
                rings.append([self.P((0, y, 0))])
            else:
                rings.append([self.P((r * math.cos(phase + math.tau * k / sides), y, r * math.sin(phase + math.tau * k / sides)))
                              for k in range(sides)])
        for i in range(n - 1):
            a, b = rings[i], rings[i + 1]
            for k in range(sides):
                k2 = (k + 1) % sides
                c0, c1 = _tri(k / sides), _tri((k + 1) / sides)
                v0, v1 = i / (n - 1), (i + 1) / (n - 1)
                if len(a) == 1:
                    self.poly([a[0], b[k], b[k2]], key, [(0.5, v0), (c0, v1), (c1, v1)], glow)
                elif len(b) == 1:
                    self.poly([a[k], a[k2], b[0]], key, [(c0, v0), (c1, v0), (0.5, v1)], glow)
                else:
                    self.poly([a[k], a[k2], b[k2], b[k]], key, [(c0, v0), (c1, v0), (c1, v1), (c0, v1)], glow)
        for ring in (rings[0], rings[-1]):
            if len(ring) > 2:
                self.poly(ring, key, [(0.5, 0.5)] * len(ring), glow)
        self.end()

    def sweep(self, pts, radii, key, sides=6, hint=Z, xf=None, glow=False, caps=(True, True),
              closed=False, phase=0.0, cv_range=(0.0, 1.0)):
        """Tubo elíptico seguindo os pontos. radii[i] = (r na direção do hint, r na outra)."""
        self.begin(xf)
        n = len(pts)
        rings = []
        for i, p in enumerate(pts):
            if closed:
                ahead = pts[(i + 1) % n] - pts[(i - 1) % n]
            else:
                ahead = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]
            ahead = ahead.normalized()
            side = hint - ahead * hint.dot(ahead)
            if side.length < 1e-4:
                side = X - ahead * ahead.x
            side.normalize()
            other = ahead.cross(side)
            rs, ro = radii[i] if isinstance(radii[i], tuple) else (radii[i], radii[i])
            if rs <= 1e-6 and ro <= 1e-6:
                rings.append([self.P(p)])
            else:
                rings.append([self.P(p + side * rs * math.cos(phase + math.tau * k / sides)
                                     + other * ro * math.sin(phase + math.tau * k / sides)) for k in range(sides)])
        last = n if closed else n - 1
        for i in range(last):
            a, b = rings[i], rings[(i + 1) % n]
            c0 = cv_range[0] + (cv_range[1] - cv_range[0]) * i / max(n - 1, 1)
            c1 = cv_range[0] + (cv_range[1] - cv_range[0]) * (i + 1) / max(n - 1, 1)
            for k in range(sides):
                k2 = (k + 1) % sides
                u0, u1 = _tri(k / sides), _tri((k + 1) / sides)
                if len(a) == 1:
                    self.poly([a[0], b[k], b[k2]], key, [(0.5, c0), (u0, c1), (u1, c1)], glow)
                elif len(b) == 1:
                    self.poly([a[k], a[k2], b[0]], key, [(u0, c0), (u1, c0), (0.5, c1)], glow)
                else:
                    self.poly([a[k], a[k2], b[k2], b[k]], key, [(u0, c0), (u1, c0), (u1, c1), (u0, c1)], glow)
        if not closed:
            if caps[0] and len(rings[0]) > 2:
                self.poly(rings[0], key, [(0.5, 0.5)] * sides, glow)
            if caps[1] and len(rings[-1]) > 2:
                self.poly(rings[-1], key, [(0.5, 0.5)] * sides, glow)
        self.end()

    def extrude(self, poly, z0, z1, key, side_key=None, bevel=0.0, xf=None, glow=False):
        """Polígono 2D (x, y) extrudado entre z0 e z1; com bevel as faces das pontas encolhem (facetado)."""
        self.begin(xf)
        side_key = side_key or key
        xs = [p[0] for p in poly]
        ys = [p[1] for p in poly]
        cx, cy = sum(xs) / len(xs), sum(ys) / len(ys)
        w = max(max(xs) - min(xs), 1e-4)
        h = max(max(ys) - min(ys), 1e-4)
        zm = (z0 + z1) * 0.5
        k = 1.0 - bevel
        inner = [(cx + (x - cx) * k, cy + (y - cy) * k) for x, y in poly]

        def uv(p):
            return ((p[0] - min(xs)) / w, (p[1] - min(ys)) / h)

        front = [self.P((x, y, z1)) for x, y in inner]
        back = [self.P((x, y, z0)) for x, y in inner]
        mid = [self.P((x, y, zm)) for x, y in poly]
        n = len(poly)
        self.poly(front, key, [uv(p) for p in inner], glow)
        self.poly(back[::-1], key, [uv(p) for p in inner][::-1], glow)
        for i in range(n):
            j = (i + 1) % n
            if bevel > 0:
                self.poly([front[i], front[j], mid[j], mid[i]], key, [uv(inner[i]), uv(inner[j]), (0.5, 0.5), (0.5, 0.5)], glow)
                self.poly([mid[i], mid[j], back[j], back[i]], side_key, [(0.5, 0.5), (0.5, 0.5), uv(inner[j]), uv(inner[i])], glow)
            else:
                self.poly([front[i], front[j], back[j], back[i]], side_key, [uv(poly[i]), uv(poly[j]), uv(poly[j]), uv(poly[i])], glow)
        self.end()

    def box(self, center, size, key, side_key=None, bevel=0.0, xf=None, glow=False):
        cx, cy, cz = center
        sx, sy, sz = size
        rect = [(cx - sx / 2, cy - sy / 2), (cx + sx / 2, cy - sy / 2), (cx + sx / 2, cy + sy / 2), (cx - sx / 2, cy + sy / 2)]
        self.extrude(rect, cz - sz / 2, cz + sz / 2, key, side_key, bevel, xf, glow)

    def orb(self, center, r, key, sides=8, rings=4, squash=1.0, glow=True, xf=None):
        path = [(r * squash * math.sin(math.radians(-90 + 180 * i / (rings + 1))), r * math.cos(math.radians(-90 + 180 * i / (rings + 1))))
                for i in range(rings + 2)]
        move = Matrix.Translation(center)
        self.lathe(path, key, sides, (xf @ move) if xf is not None else move, glow, phase=math.pi / sides)

    def gem(self, center, r, h, key, sides=6, glow=True, xf=None):
        move = Matrix.Translation(center)
        self.lathe([(-h, 0.0), (-h * 0.18, r), (h * 0.30, r), (h, 0.0)], key, sides, (xf @ move) if xf is not None else move, glow)

    def cone(self, base, tip, r, key, sides=5, glow=False):
        base, tip = Vector(base), Vector(tip)
        axis = tip - base
        self.sweep([base, base + axis * 0.02, tip], [(r, r), (r, r), (0, 0)], key, sides, hint=Z if abs(axis.normalized().z) < 0.9 else X)

    def blade(self, rows, key_l, key_r, glow=False, cap=True):
        """Lâmina facetada: rows = [(y, xl, xr, espessura)] da guarda para a ponta."""
        self.begin()
        ytop, ytip = rows[0][0], rows[-1][0]
        span = max(ytop - ytip, 1e-4)

        def pt(r):
            y, xl, xr, th = r
            cx = (xl + xr) * 0.5
            return {"L": V(xl, y, 0), "R": V(xr, y, 0), "F": V(cx, y, th), "B": V(cx, y, -th), "cv": (y - ytip) / span}

        pr = [pt(r) for r in rows]
        for a, b in zip(pr, pr[1:]):
            for side, key, ridge in (("L", key_l, "F"), ("L", key_l, "B"), ("R", key_r, "F"), ("R", key_r, "B")):
                self.poly([a[side], b[side], b[ridge], a[ridge]], key, [(0, a["cv"]), (0, b["cv"]), (1, b["cv"]), (1, a["cv"])], glow)
        if cap:
            for end, flat in ((pr[0], True), (pr[-1], True)):
                self.poly([end["L"], end["F"], end["R"], end["B"]], key_l, [(0.5, 0.5)] * 4, glow)
        self.end()

    def shade_corners(self):
        """Sombra nos encaixes (oclusão), gravada na cor dos vértices: separa as peças mesmo de longe."""
        bm = self.bm
        bm.normal_update()
        layer = bm.loops.layers.float_color.new("Col")
        tree = BVHTree.FromBMesh(bm)
        rng = np.random.default_rng(5)
        rays = [Vector(v).normalized() for v in rng.normal(size=(20, 3))]
        for face in bm.faces:
            mid, nrm = face.calc_center_median(), face.normal
            for loop in face.loops:
                k = 1.0
                if face.material_index == 0:
                    at = loop.vert.co.lerp(mid, 0.12) + nrm * 0.0012
                    hits = 0.0
                    for d in rays:
                        d = d if d.dot(nrm) > 0 else -d
                        hit = tree.ray_cast(at, d, 0.07)
                        if hit[0] is not None:
                            hits += 1.0 - hit[3] / 0.07 * 0.6
                    k = 1.0 - 0.62 * min(hits / len(rays) * 1.5, 1.0)
                loop[layer] = (k, k, k, 1.0)

    def finish(self, name, solid, glow_mat):
        self.shade_corners()
        bm = self.bm
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(solid)
        me.materials.append(glow_mat)
        for poly in me.polygons:
            poly.use_smooth = False
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def _dedupe(pts, uvs):
    out_p, out_u = [], []
    for p, u in zip(pts, uvs):
        if out_p and (p - out_p[-1]).length < 1e-6:
            continue
        out_p.append(p)
        out_u.append(u)
    if len(out_p) > 1 and (out_p[0] - out_p[-1]).length < 1e-6:
        out_p.pop()
        out_u.pop()
    return out_p, out_u


def translate(x, y, z=0.0):
    return Matrix.Translation((x, y, z))


def rot_z(deg):
    return Matrix.Rotation(math.radians(deg), 4, "Z")


def rot_x(deg):
    return Matrix.Rotation(math.radians(deg), 4, "X")


def rot_y(deg):
    return Matrix.Rotation(math.radians(deg), 4, "Y")


def mirror_x():
    return Matrix.Scale(-1.0, 4, X)


def lerp_table(t, xs, ys):
    return float(np.interp(t, xs, ys))


def path_t(pts):
    d = [0.0]
    for a, b in zip(pts, pts[1:]):
        d.append(d[-1] + (b - a).length)
    return [x / d[-1] for x in d]


# --- Peças detalhadas ------------------------------------------------------------------

BOTH = (1, -1)


def curve(pts, n=4):
    """Curva suave (Catmull-Rom) que passa por todos os pontos; n trechos entre cada par."""
    p = [Vector(q) for q in pts]
    p = [p[0] * 2 - p[1]] + p + [p[-1] * 2 - p[-2]]
    out = []
    for i in range(1, len(p) - 2):
        a, b, c, d = p[i - 1], p[i], p[i + 1], p[i + 2]
        for k in range(n):
            t = k / n
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    out.append(p[-2].copy())
    return out


def along_path(pts, xs, ys):
    return [lerp_table(t, xs, ys) for t in path_t(pts)]


def edge(b, pts, wl, wr, th, edge_key, flat_l, flat_r=None, bevel=0.02, fuller=None, fuller_key=None, fuller_glow=False,
         groove_key=None, side=None, tip_first=True, ridge=1.25, z=0.0):
    """Lâmina em qualquer curva do plano XY: fio chanfrado claro, face e canal central rebaixado, igual dos dois lados.
    wl/wr = largura para cada lado do caminho (listas), th = meia espessura, fuller = meia largura do canal."""
    n = len(pts)
    flat_r = flat_r or flat_l
    th = th if isinstance(th, (list, tuple)) else [th] * n
    fuller = fuller or [0.0] * n
    fmax = max(max(fuller), 1e-6)
    ts = path_t(pts)
    b.begin()
    rows = []
    for i, p in enumerate(pts):
        if side is None:
            d = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
            nrm = V(-d.y, d.x)
        else:
            nrm = side
        L, R = wl[i], -wr[i]
        bv = min(bevel, 0.42 * (L - R))
        B, G = L - bv, R + bv
        f = min(fuller[i], (B - G) * 0.42)
        m = min(max(0.0, G + f), B - f)
        deep = th[i] * (1.0 - 0.6 * fuller[i] / fmax)
        crest = th[i] * (1.0 if max(fuller) > 0 else ridge)
        rows.append([(p + nrm * s, h) for s, h in ((L, 0.0), (B, th[i]), (m + f, crest), (m + f * 0.55, deep), (m - f * 0.55, deep), (m - f, crest), (G, th[i]), (R, 0.0))])
    groove = groove_key or flat_r
    bands = [(edge_key, 0, 1), (flat_l, 0, 1), (groove, 0, 1), (fuller_key or groove, 0, 1), (groove, 1, 0), (flat_r, 1, 0), (edge_key, 1, 0)]
    for i in range(n - 1):
        v0, v1 = (1 - ts[i], 1 - ts[i + 1]) if tip_first else (ts[i], ts[i + 1])
        for k, (key, u0, u1) in enumerate(bands):
            for s in BOTH:
                quad = [rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k]]
                b.poly([q + Z * (h * s + z) for q, h in quad], key, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)], fuller_glow and k == 3)
    for row in (rows[0], rows[-1]):
        ring = [q + Z * (h + z) for q, h in row] + [q + Z * (z - h) for q, h in row[-2:0:-1]]
        b.poly(ring, flat_l, [(0.5, 0.5)] * len(ring))
    b.end()


def sword_blade(b, rows, th, edge_key, flat_l, flat_r, **kw):
    """rows = [(y, largura para -X, largura para +X, canal)] da guarda para a ponta."""
    thick = [th * lerp_table(i / (len(rows) - 1), [0, 0.75, 1], [1.0, 0.85, 0.25]) for i in range(len(rows))]
    if rows[-1][1] + rows[-1][2] < 1e-4:
        thick[-1] = 0.0
    edge(b, [V(0, r[0]) for r in rows], [r[1] for r in rows], [r[2] for r in rows], thick, edge_key, flat_l, flat_r,
         fuller=[r[3] for r in rows], side=-X, **kw)


def _inset(poly, d):
    n = len(poly)
    area = sum(poly[i][0] * poly[(i + 1) % n][1] - poly[(i + 1) % n][0] * poly[i][1] for i in range(n))
    sg = 1.0 if area > 0 else -1.0
    out = []
    for i in range(n):
        p0, p1, p2 = Vector(poly[i - 1]), Vector(poly[i]), Vector(poly[(i + 1) % n])
        a, c = (p1 - p0).normalized(), (p2 - p1).normalized()
        n0, n1 = Vector((-a.y, a.x)) * sg, Vector((-c.y, c.x)) * sg
        m = n0 + n1
        m = m.normalized() if m.length > 1e-4 else n0
        out.append(tuple(p1 + m * min(d / max(m.dot(n0), 0.35), d * 1.8)))
    return out


def plate(b, poly, half, key, rim, inset=0.008, z=0.0, glow=False, xf=None):
    """Chapa com borda chanfrada de outra cor: o chanfro segue o contorno, mesmo côncavo."""
    b.begin(xf)
    n = len(poly)
    inner = _inset(poly, inset)
    ys = [p[1] for p in poly]
    lo, h = min(ys), max(max(ys) - min(ys), 1e-4)
    cv = lambda p: (p[1] - lo) / h
    zc = half * 0.45
    for s in BOTH:
        b.poly([b.P((x, y, z + half * s)) for x, y in inner], key, [(0.5, cv(p)) for p in inner], glow)
        for i in range(n):
            j = (i + 1) % n
            b.poly([b.P((*poly[i], z + zc * s)), b.P((*poly[j], z + zc * s)), b.P((*inner[j], z + half * s)), b.P((*inner[i], z + half * s))],
                   rim, [(0.3, cv(poly[i])), (0.3, cv(poly[j])), (0.6, cv(inner[j])), (0.6, cv(inner[i]))], glow)
    for i in range(n):
        j = (i + 1) % n
        b.poly([b.P((*poly[i], z + zc)), b.P((*poly[j], z + zc)), b.P((*poly[j], z - zc)), b.P((*poly[i], z - zc))], rim, [(0.5, 0.25)] * 4, glow)
    b.end()


def flip(poly, sx):
    return [(x * sx, y) for x, y in poly]


def _stripe(k):
    c = (k % 8 + 0.5) / 8
    return c - 0.03, c + 0.03


def shard(b, base, tip, r, key, sides=6, glow=False, flat=1.0, waist=0.7, belly=0.22, shoulder=0.68, spin=0.0, off=0.12):
    """Cristal lapidado: pé estreito, corpo e ponta quebrada fora do centro. Cada faceta tem o seu tom."""
    base, tip = Vector(base), Vector(tip)
    ax = tip - base
    d = ax.normalized()
    u = Z - d * d.z
    if u.length < 0.05:
        u = X - d * d.x
    u.normalize()
    w = d.cross(u)
    b.begin()
    rings = []
    for t, q in ((0, waist), (belly, 1.0), (shoulder, 0.82)):
        rings.append([base + ax * t + u * (r * q * flat * math.cos(spin + math.tau * k / sides)) + w * (r * q * math.sin(spin + math.tau * k / sides)) for k in range(sides)])
    top = tip + w * r * off
    for k in range(sides):
        j = (k + 1) % sides
        for m in range(2):
            a, c = _stripe(k * 3 + m)
            v0, v1 = (0, belly) if m == 0 else (belly, shoulder)
            b.poly([rings[m][k], rings[m][j], rings[m + 1][j], rings[m + 1][k]], key, [(a, v0), (c, v0), (c, v1), (a, v1)], glow)
        a, c = _stripe(k * 3 + 2)
        b.poly([rings[2][k], rings[2][j], top], key, [(a, shoulder), (c, shoulder), (c, 1)], glow)
    b.poly(rings[0], key, [(0.5, 0)] * sides, glow)
    b.end()


def jewel(b, x, y, z, rx, ry, d, key, bezel=None, sides=8, glow=True, rim=0.006, faces=BOTH):
    """Pedra lapidada (coroa e mesa) nas duas faces da arma, com aro de metal."""
    for s in faces:
        ph = math.pi / sides
        ring = lambda q, h: [V(x + rx * q * math.cos(ph + math.tau * k / sides), y + ry * q * math.sin(ph + math.tau * k / sides), (z + h) * s) for k in range(sides)]
        r0, r1, r2, r3 = ring(1.0, -0.012), ring(1.0, d * 0.25), ring(0.78, d * 0.75), ring(0.48, d)
        b.begin()
        for k in range(sides):
            j = (k + 1) % sides
            for m, (p, q) in enumerate(((r0, r1), (r1, r2), (r2, r3))):
                a, c = _stripe(k * 3 + m)
                v = 0.2 + 0.6 * (0.5 + 0.5 * math.sin(ph + math.tau * (k + 0.5) / sides))
                b.poly([p[k], p[j], q[j], q[k]], key, [(a, v), (c, v), (c, v), (a, v)], glow)
        b.poly(r3, key, [(_stripe(1)[0], 0.85)] * sides, glow)
        b.poly(r0, key, [(0.5, 0.1)] * sides, glow)
        b.end()
        if bezel:
            pts = [V(x + (rx + rim * 0.4) * math.cos(ph + math.tau * k / sides), y + (ry + rim * 0.4) * math.sin(ph + math.tau * k / sides), (z + d * 0.12) * s) for k in range(sides)]
            b.sweep(pts, [(rim * 1.2, rim)] * sides, bezel, 5, hint=Z, closed=True)


def scroll(b, x, y, r, z, key, turns=1.25, start=0.0, turn=1, w=0.0045, tail=None):
    """Arabesco em relevo: caracol achatado sobre a lateral. tail = ponto de onde a haste chega."""
    n = max(int(turns * 9), 5)
    pts = []
    if tail is not None:
        pts.append(V(tail[0], tail[1], z))
    for i in range(n + 1):
        t = i / n
        a = math.radians(start) + turn * math.tau * turns * t
        q = r * (1.0 - 0.78 * t)
        pts.append(V(x + q * math.cos(a), y + q * math.sin(a), z))
    k = len(pts) - 1
    b.sweep(pts, [(w * 0.9, w * (0.45 + 0.75 * math.sin(math.pi * min(0.15 + 0.85 * i / k, 1.0)))) for i in range(k + 1)], key, 4, hint=Z)


def horn(b, pts, r0, key, n=3, sides=6, flat=1.0, belly=0.0, glow=False, hint=Z):
    """Espinho/garra curvo que afina até a ponta."""
    p = curve(pts, n)
    t = path_t(p)
    rad = [r0 * (1 - v) ** 0.75 * (1 + belly * math.sin(math.pi * v)) if v < 0.999 else 0.0 for v in t]
    b.sweep(p, [(q * flat, q) for q in rad], key, sides, hint=hint, glow=glow)


def leaf(b, pts, w, key, rim, th=0.006, n=3, z=0.0):
    p = curve(pts, n)
    ws = along_path(p, [0, 0.35, 0.7, 1], [w * 0.25, w, w * 0.62, 0.0])
    ths = along_path(p, [0, 0.9, 1], [th, th * 0.6, 0.0])
    edge(b, p, ws, ws, ths, rim, key, bevel=w * 0.3, ridge=1.7, tip_first=False, z=z)


def ring(b, y, r, h, key, sides=10):
    b.lathe([(y - h, r - 0.004), (y - h * 0.55, r), (y + h * 0.55, r), (y + h, r - 0.004)], key, sides)


def wrap_grip(b, y0, y1, r, key, strap, turns=5):
    """Cabo com tira de couro em espiral; fica dentro do punho fechado do herói."""
    b.lathe([(y0, r * 0.98), ((y0 + y1) / 2, r * 1.04), (y1, r * 0.96)], key, 8)
    n = turns * 8
    pts = [V((r + 0.0005) * math.cos(math.tau * turns * i / n), y0 + 0.008 + (y1 - y0 - 0.016) * i / n, (r + 0.0005) * math.sin(math.tau * turns * i / n)) for i in range(n + 1)]
    b.sweep(pts, [((y1 - y0) / turns * 0.33, 0.0042)] * (n + 1), strap, 4, hint=Y)


def rune(b, x, y, z, s, key, kind):
    """Runa acesa em traços finos, nas duas faces."""
    marks = {
        0: [[(0, -1), (0, 1)], [(0, 0.3), (0.6, 0.9)], [(0, -0.2), (0.6, 0.4)]],
        1: [[(-0.6, -1), (0, 1), (0.6, -1)], [(-0.3, -0.1), (0.3, -0.1)]],
        2: [[(0, 1), (0.6, 0), (0, -1), (-0.6, 0), (0, 1)]],
        3: [[(-0.5, 1), (0.5, 0.3), (-0.5, -0.3), (0.5, -1)]],
    }[kind % 4]
    for sz in BOTH:
        for line in marks:
            for p, q in zip(line, line[1:]):
                a, c = V(x + p[0] * s, y + p[1] * s, z * sz), V(x + q[0] * s, y + q[1] * s, z * sz)
                b.sweep([a, c], [(0.0022, s * 0.16)] * 2, key, 4, hint=Z, glow=True)


# --- ESPADAS ---------------------------------------------------------------------------

def sword_ember(a):
    a.add("fire_l", [(0.0, "#ffd08a"), (0.22, "#ffa25c"), (0.48, "#f0604a"), (0.72, "#b22e62"), (1.0, "#5a1f78")])
    a.add("fire_r", [(0.0, "#f0a866"), (0.28, "#dc6a48"), (0.58, "#a8325a"), (1.0, "#3c1a5e")])
    a.add("edge", [(0.0, "#fffbe6"), (0.3, "#ffe2a4"), (0.6, "#ffa87c"), (1.0, "#c85a9c")], hi="l")
    a.add("groove", [(0, "#8a2a2a"), (1, "#2a1040")])
    a.add("navy", [(0, "#1b1f40"), (1, "#3d4480")], rim=0.2)
    a.add("navy_l", [(0, "#5a64a8"), (1, "#98a4e4")])
    a.add("gold", [(0, "#a8621c"), (0.5, "#eeae3c"), (1, "#ffe69a")], rim=0.1)
    a.add("wrap", [(0, "#1d1c33"), (1, "#36365c")], "leather")
    a.add("strap", [(0, "#4a2440"), (1, "#8a3c50")], "leather")
    a.add("ember", [(0, "#ff4a10"), (0.6, "#ff8420"), (1, "#ffc04a")], "glow")
    a.add("fire_g", [(0, "#d42a08"), (1, "#ff8c24")], "facet")


def build_ember(b):
    # fio reto à esquerda, línguas de fogo recortadas nas costas, ponta em formão
    rows = [(0.245, .058, .058, .010), (0.185, .070, .070, .014), (0.150, .080, .088, .015), (0.128, .082, .064, .015), (0.080, .085, .086, .015),
            (0.045, .087, .108, .015), (0.020, .088, .074, .015), (-0.06, .092, .088, .014), (-0.13, .094, .112, .013), (-0.155, .095, .084, .013),
            (-0.30, .098, .094, .010), (-0.385, .099, .092, .005), (-0.44, .100, .052, 0), (-0.50, .104, -.050, 0), (-0.525, .108, -.106, 0)]
    sword_blade(b, rows, 0.020, "edge", "fire_l", "fire_r", bevel=0.026, fuller_key="ember", fuller_glow=True, groove_key="groove")
    # guarda: asas em duas camadas viradas para a lâmina, com filete claro
    for sx in BOTH:
        plate(b, flip([(0.0, 0.200), (0.085, 0.212), (0.135, 0.176), (0.172, 0.088), (0.190, 0.176), (0.176, 0.246), (0.130, 0.274), (0.0, 0.262)], sx), 0.034, "navy", "navy_l", 0.010)
        plate(b, flip([(0.045, 0.222), (0.112, 0.226), (0.148, 0.194), (0.156, 0.226), (0.124, 0.254), (0.045, 0.248)], sx), 0.041, "gold", "gold", 0.005)
        horn(b, [V(0.120 * sx, 0.262), V(0.158 * sx, 0.290), V(0.172 * sx, 0.330)], 0.017, "navy_l", sides=5)
        jewel(b, 0.134 * sx, 0.232, 0.040, 0.009, 0.009, 0.007, "fire_g", None, 6)
    plate(b, [(0, 0.150), (0.044, 0.200), (0.040, 0.262), (0, 0.284), (-0.040, 0.262), (-0.044, 0.200)], 0.048, "navy", "gold", 0.008)
    jewel(b, 0, 0.224, 0.048, 0.022, 0.030, 0.016, "fire_g", "gold", 8)
    wrap_grip(b, 0.270, 0.430, 0.0215, "wrap", "strap")
    ring(b, 0.282, 0.030, 0.010, "gold")
    ring(b, 0.430, 0.030, 0.009, "gold")
    b.lathe([(0.434, .022), (0.452, .036), (0.482, .038), (0.505, .024), (0.512, 0)], "navy", 6)
    for k in range(3):
        a = math.tau * k / 3 + math.pi / 2
        c, s = math.cos(a), math.sin(a)
        horn(b, [V(.034 * c, .455, .034 * s), V(.044 * c, .490, .044 * s), V(.024 * c, .530, .024 * s)], 0.010, "gold", sides=4, hint=X)
    shard(b, V(0, .500), V(0, .560), .019, "fire_g", 6, True)


def sword_frost(a):
    a.add("ice_l", [(0.0, "#d6fbff"), (0.25, "#7fe2ea"), (0.55, "#3aa8d8"), (0.8, "#2a68c0"), (1.0, "#2c3a94")])
    a.add("ice_r", [(0.0, "#a8eef4"), (0.3, "#4cbfd8"), (0.62, "#2378b8"), (1.0, "#1f2f7c")])
    a.add("edge", [(0.0, "#ffffff"), (0.4, "#e2fdff"), (0.8, "#9cdcf8"), (1.0, "#7a9ce8")], hi="l")
    a.add("groove", [(0, "#2a88b8"), (1, "#162a68")])
    a.add("obs", [(0, "#3a2a72"), (0.6, "#5e44a8"), (1, "#8a6ce0")], "facet")
    a.add("silver", [(0, "#7c8cb4"), (0.5, "#c0d0ec"), (1, "#f4faff")], rim=0.1)
    a.add("ice_c", [(0, "#4a9ce0"), (0.5, "#8ce4f4"), (1, "#eaffff")], "facet")
    a.add("wrap", [(0, "#241a44"), (1, "#40306e")], "leather")
    a.add("strap", [(0, "#4a5a94"), (1, "#8094cc")], "leather")
    a.add("cyan", [(0, "#0a8cff"), (1, "#5ce0ff")], "glow")
    a.add("cyan_g", [(0, "#0a78e8"), (1, "#5cdcff")], "facet")


def build_frost(b):
    # lâmina de gelo lascado: fio irregular dos dois lados
    rows = [(0.245, .050, .050, .010), (0.17, .066, .064, .013), (0.125, .092, .070, .013), (0.095, .076, .072, .013), (0.02, .084, .082, .013),
            (-0.03, .088, .106, .013), (-0.065, .090, .084, .012), (-0.17, .094, .092, .011), (-0.215, .114, .094, .010), (-0.25, .092, .094, .009),
            (-0.34, .084, .088, .007), (-0.40, .066, .072, .004), (-0.46, .040, .042, 0), (-0.545, 0, 0, 0)]
    sword_blade(b, rows, 0.021, "edge", "ice_l", "ice_r", bevel=0.030, fuller_key="cyan", fuller_glow=True, groove_key="groove")
    # estilhaços que brotam da base da lâmina
    for sx, x, y, tx, ty, r in ((-1, .045, .165, .118, .040, .017), (1, .045, .170, .108, .070, .015), (-1, .050, .185, .140, .118, .012), (1, .050, .190, .136, .140, .012)):
        for sz in BOTH:
            shard(b, V(x * sx, y, .010 * sz), V(tx * sx, ty, .022 * sz), r, "ice_c", 5, spin=.4)
    # guarda: coroa de cristais escuros
    for sx in BOTH:
        for tx, ty, r in ((.205, .185, .030), (.180, .262, .026), (.128, .318, .020)):
            shard(b, V(.012 * sx, .232), V(tx * sx, ty), r, "obs", 6, flat=0.95, shoulder=.62)
        b.sweep(curve([V(.03 * sx, .205, 0), V(.09 * sx, .205, 0), V(.125 * sx, .232, 0)], 3), [(.036, .011)] * 7, "silver", 6, hint=Z)
    plate(b, [(0, 0.158), (0.038, 0.202), (0.038, 0.262), (0, 0.290), (-0.038, 0.262), (-0.038, 0.202)], 0.044, "obs", "silver", 0.008)
    jewel(b, 0, 0.228, 0.044, 0.023, 0.034, 0.018, "cyan_g", "silver", 6)
    wrap_grip(b, 0.275, 0.430, 0.0215, "wrap", "strap")
    ring(b, 0.284, 0.029, 0.009, "silver")
    ring(b, 0.430, 0.029, 0.009, "silver")
    for k in range(5):
        a = math.tau * k / 5
        shard(b, V(.010 * math.cos(a), .438, .010 * math.sin(a)), V(.040 * math.cos(a), .500, .040 * math.sin(a)), .013, "obs", 5)
    shard(b, V(0, .440), V(0, .555), .020, "cyan_g", 6, True)


def sword_venom(a):
    a.add("bone_l", [(0.0, "#f2f8ea"), (0.4, "#ccdcc8"), (0.8, "#8fae9c"), (1.0, "#547a68")])
    a.add("bone_r", [(0.0, "#ccdcc8"), (0.5, "#8caa9a"), (1.0, "#40604f")])
    a.add("edge", [(0.0, "#ffffff"), (0.5, "#f2ffe8"), (1.0, "#c0e4b0")], hi="l")
    a.add("groove", [(0, "#2f6a34"), (1, "#15381f")])
    a.add("leaf", [(0, "#245c2a"), (0.5, "#4f9c38"), (1, "#8ed44c")])
    a.add("leaf_l", [(0, "#79c23c"), (1, "#dcff8c")])
    a.add("vine", [(0, "#1c3a1c"), (1, "#3f7a34")], "wood")
    a.add("thorn", [(0, "#4f7a34"), (1, "#f0ffc8")], "bone")
    a.add("wrap", [(0, "#22321c"), (1, "#3f5a2c")], "leather")
    a.add("toxin", [(0, "#18b810"), (1, "#a4f23c")], "glow")
    a.add("toxin_g", [(0, "#14a010"), (1, "#a0f040")], "facet")


def build_venom(b):
    # presas curvas no fio, costas lisas que se curvam até a ponta
    rows = [(0.245, .052, .054, .010), (0.18, .068, .068, .013)]
    for i in range(6):
        y = 0.150 - i * 0.098
        w = .084 + .003 * i
        back = .072 - .0035 * i * i * .55
        rows += [(y, w - .012, back, .013 - .0012 * i), (y - .052, w + .012, back, .013 - .0012 * i), (y - .072, w + .034, back - .001, .013 - .0012 * i), (y - .080, w - .008, back - .002, .012 - .0012 * i)]
    rows += [(-0.455, .080, .008, .003), (-0.50, .062, -.022, 0), (-0.55, .040, -.040, 0)]
    sword_blade(b, rows, 0.019, "edge", "bone_l", "bone_r", bevel=0.026, fuller_key="toxin", fuller_glow=True, groove_key="groove")
    for sz in BOTH:           # gotas que escorrem do canal
        for x, y, ln in ((.028, .060, .040), (.030, -.080, .050), (.024, -.215, .036)):
            b.sweep([V(.008, y + .020, .0175 * sz), V(x, y, .0185 * sz), V(x + .002, y - ln, .0175 * sz)], [(.003, .003), (.004, .0035), (.005, .006)], "toxin", 5, hint=Z, glow=True)
    # guarda: três folhas por lado, com nervura, e cipó com espinhos
    for sx in BOTH:
        leaf(b, [V(.015 * sx, .235), V(.090 * sx, .278), V(.165 * sx, .245), V(.200 * sx, .150)], .036, "leaf", "leaf_l", .020)
        leaf(b, [V(.015 * sx, .245), V(.070 * sx, .300), V(.135 * sx, .325)], .024, "leaf", "leaf_l", .014)
        leaf(b, [V(.015 * sx, .222), V(.065 * sx, .205), V(.100 * sx, .135)], .024, "leaf", "leaf_l", .026)
        b.sweep(curve([V(.0, .218, .030 * sx), V(.055 * sx, .252, .024), V(.110 * sx, .246, -.020), V(.150 * sx, .275, 0), V(.182 * sx, .268, .012), V(.180 * sx, .240, .014)], 3),
                [(.009 - .0004 * i, .009 - .0004 * i) for i in range(16)], "vine", 5)
        horn(b, [V(.082 * sx, .256, .010), V(.094 * sx, .284, .018), V(.112 * sx, .300, .022)], .009, "thorn", sides=4)
    b.lathe([(.180, .012), (.200, .034), (.232, .042), (.262, .036), (.284, .024)], "vine", 8)
    jewel(b, 0, 0.228, 0.036, 0.021, 0.028, 0.018, "toxin_g", "leaf_l", 8)
    wrap_grip(b, 0.275, 0.430, 0.0215, "wrap", "vine", 4)
    ring(b, 0.428, 0.028, 0.009, "leaf_l")
    b.orb((0, 0.482, 0), 0.032, "toxin_g", 8, 4)
    for k in range(4):        # garras de cipó que seguram a esfera
        a = math.tau * k / 4 + math.pi / 4
        c, s = math.cos(a), math.sin(a)
        horn(b, [V(.020 * c, .432, .020 * s), V(.040 * c, .468, .040 * s), V(.034 * c, .506, .034 * s), V(.012 * c, .532, .012 * s)], .012, "leaf", sides=5, hint=X)


def sword_sun(a):
    a.add("steel_l", [(0.0, "#f4f8fc"), (0.4, "#c8d4e2"), (0.85, "#93a4bc"), (1.0, "#71829e")])
    a.add("steel_r", [(0.0, "#c2cede"), (0.5, "#8c9db6"), (1.0, "#586a88")])
    a.add("edge", [(0.0, "#ffffff"), (1.0, "#f0f6ff")], hi="l")
    a.add("gold", [(0, "#b8741c"), (0.5, "#f0b830"), (1, "#ffe486")], rim=0.1)
    a.add("gold_l", [(0, "#f0bc48"), (1, "#fff6c4")])
    a.add("gold_d", [(0, "#7a4412"), (1, "#c07e22")], rim=0.2)
    a.add("wrap", [(0, "#6e1522"), (1, "#a42a38")], "cloth")
    a.add("strap", [(0, "#b87a24"), (1, "#f0c858")], "cloth")
    a.add("sun", [(0, "#ff7a08"), (1, "#ffc83c")], "glow")
    a.add("sun_g", [(0, "#f05c08"), (1, "#ffc440")], "facet")


def build_sun(b):
    rows = [(0.245, .060, .060, .014), (0.18, .070, .070, .018), (0.135, .098, .098, .018), (0.110, .078, .078, .018), (-0.05, .084, .084, .017), (-0.22, .092, .092, .015),
            (-0.32, .098, .098, .012), (-0.38, .092, .092, .007), (-0.45, .060, .060, 0), (-0.545, 0, 0, 0)]
    sword_blade(b, rows, 0.021, "edge", "steel_l", "steel_r", bevel=0.028, fuller_key="gold_d", groove_key="gold")
    for i, y in enumerate((0.075, 0.005, -0.065, -0.135, -0.205, -0.270)):
        rune(b, 0, y, 0.0125, 0.017 if i < 4 else 0.013, "sun", i)
    # asas douradas: penas em camadas que abrem para a lâmina
    for sx in BOTH:
        for (tx, ty), w, th, z in (((.215, .238), .024, .024, 0), ((.206, .186), .024, .021, 0), ((.176, .138), .022, .018, 0), ((.130, .108), .020, .015, 0)):
            mid = V(tx * .55 * sx, ty * .45 + .268 * .55)
            leaf(b, [V(.020 * sx, .240), mid, V(tx * sx, ty)], w, "gold", "gold_l", th)
        b.sweep(curve([V(.02 * sx, .256), V(.085 * sx, .290), V(.150 * sx, .288), V(.196 * sx, .312), V(.176 * sx, .334), V(.158 * sx, .318)], 3),
                [(.030 * (1 - .05 * i), .013 * (1 - .045 * i)) for i in range(16)], "gold_l", 6)
        for sz in BOTH:
            scroll(b, .082 * sx, .262, .017, .026 * sz, "gold_l", 1.2, 90, sx, .005)
    # disco do sol com raios
    for k in range(12):
        a = math.tau * k / 12
        ln = .066 if k % 2 == 0 else .053
        p, q = V(.030 * math.cos(a), .232 + .030 * math.sin(a)), V(ln * math.cos(a), .232 + ln * math.sin(a))
        for sz in BOTH:
            horn(b, [p + Z * .036 * sz, (p + q) / 2 + Z * .037 * sz, q + Z * .032 * sz], .010, "gold_l", 1, 4)
    b.lathe([(-.044, .034), (-.036, .042), (.036, .042), (.044, .034)], "gold", 12, translate(0, .232) @ rot_x(90))
    jewel(b, 0, 0.232, 0.044, 0.025, 0.025, 0.018, "sun_g", "gold_l", 8)
    wrap_grip(b, 0.275, 0.425, 0.0215, "wrap", "strap", 4)
    ring(b, 0.284, 0.030, 0.010, "gold_l")
    b.lathe([(.418, .024), (.430, .036), (.448, .040), (.460, .030)], "gold", 10)
    b.orb((0, 0.494, 0), 0.030, "sun_g", 8, 4)
    for k in range(4):
        a = math.tau * k / 4
        c, s = math.cos(a), math.sin(a)
        horn(b, [V(.030 * c, .448, .030 * s), V(.040 * c, .485, .040 * s), V(.026 * c, .522, .026 * s), V(.004 * c, .545, .004 * s)], .011, "gold_l", sides=4, hint=X if k % 2 == 0 else Z)


def sword_void(a):
    a.add("slate_l", [(0.0, "#b0b8dc"), (0.35, "#707ab0"), (0.75, "#414a7c"), (1.0, "#2a2c54")])
    a.add("slate_r", [(0.0, "#7c86b8"), (0.5, "#434c80"), (1.0, "#1e2042")])
    a.add("edge", [(0.0, "#f4ecff"), (0.4, "#d2c4ff"), (1.0, "#8c80d8")], hi="l")
    a.add("obs", [(0, "#18122c"), (1, "#3c2e68")], rim=0.15)
    a.add("obs_l", [(0, "#5a3f9c"), (1, "#a084ec")])
    a.add("amethyst", [(0, "#6a22c4"), (0.5, "#a04cf4"), (1, "#dcaaff")], "facet")
    a.add("wrap", [(0, "#181128"), (1, "#30244e")], "leather")
    a.add("strap", [(0, "#46307c"), (1, "#7454b8")], "leather")
    a.add("violet", [(0, "#7a10f0"), (1, "#c060ff")], "glow")
    a.add("violet_g", [(0, "#6a10e0"), (1, "#c46cff")], "facet")


def build_void(b):
    # duas metades separadas por uma fenda: dentro dela, energia e cristais soltos
    for sx in BOTH:
        if sx < 0:            # lado do gancho
            path = [(-.040, .245), (-.046, .15), (-.050, .02), (-.062, -.06), (-.070, -.18), (-.060, -.30), (-.036, -.42), (-.004, -.545)]
            out = [.026, .030, .032, .060, .046, .032, .026, 0]
        else:
            path = [(.040, .245), (.046, .15), (.050, .02), (.052, -.10), (.052, -.22), (.044, -.32), (.026, -.42), (.004, -.50)]
            out = [.026, .028, .030, .032, .030, .028, .022, 0]
        pts = [V(x, y) for x, y in path]
        inn = [.022, .024, .024, .024, .024, .022, .016, 0]
        wl, wr = (out, inn) if sx > 0 else (inn, out)
        edge(b, pts, wl, wr, [.019, .019, .019, .018, .016, .013, .009, 0], "edge", "slate_l" if sx < 0 else "slate_r", bevel=.016, side=X, ridge=1.15)
    horn(b, [V(-.095, -.030), V(-.140, -.070), V(-.150, -.135)], .022, "edge", sides=4, flat=.55)
    horn(b, [V(-.092, -.150), V(-.128, -.185), V(-.134, -.235)], .018, "edge", sides=4, flat=.55)
    b.sweep([V(0, .24), V(0, .10), V(-.004, -.10), V(-.010, -.28), V(-.006, -.44)], [(.007, .015), (.007, .018), (.007, .020), (.006, .016), (.002, .004)], "violet", 6, hint=Z, glow=True)
    for y, r in ((.085, .015), (-.035, .018), (-.165, .016), (-.275, .012)):
        for sz in BOTH:
            shard(b, V(-.004, y + r * 1.5, .012 * sz), V(-.004, y - r * 2.0, .014 * sz), r, "amethyst", 5, flat=.7, spin=.3)
    # guarda em lua crescente, pontas para a lâmina
    for sx in BOTH:
        p = curve([V(0, .246), V(.080 * sx, .258), V(.150 * sx, .222), V(.186 * sx, .140), V(.176 * sx, .065)], 4)
        w = along_path(p, [0, .35, .7, 1], [.026, .032, .024, 0])
        edge(b, p, w, w, along_path(p, [0, .8, 1], [.034, .020, 0]), "obs_l", "obs", bevel=.010, ridge=1.1)
        horn(b, [V(.092 * sx, .272), V(.118 * sx, .312), V(.112 * sx, .352)], .017, "obs_l", sides=5)
        horn(b, [V(.150 * sx, .245), V(.186 * sx, .270), V(.200 * sx, .305)], .014, "obs_l", sides=5)
        jewel(b, .112 * sx, .243, .029, .012, .012, .012, "violet_g", "obs_l", 6, rim=.004)
    plate(b, [(0, .140), (.040, .205), (.046, .250), (0, .292), (-.046, .250), (-.040, .205)], .045, "obs", "obs_l", .008)
    jewel(b, 0, .226, .045, .021, .036, .018, "violet_g", "obs_l", 6)
    wrap_grip(b, .278, .430, .0215, "wrap", "strap")
    ring(b, .286, .029, .009, "obs_l")
    b.lathe([(.424, .024), (.440, .034), (.462, .034), (.478, .022)], "obs", 6)
    ring(b, .450, .038, .007, "obs_l", 6)
    for k in range(4):
        a = math.tau * k / 4 + .5
        shard(b, V(.008 * math.cos(a), .465, .008 * math.sin(a)), V(.034 * math.cos(a), .515, .034 * math.sin(a)), .011, "amethyst", 5)
    shard(b, V(0, .465), V(0, .560), .017, "violet_g", 6, True)


def sword_bone(a):
    a.add("bone_l", [(0.0, "#f8e8c0"), (0.5, "#e2c690"), (1.0, "#b8935c")], "bone")
    a.add("bone_r", [(0.0, "#dcc490"), (0.5, "#bc9a64"), (1.0, "#8c6c40")], "bone")
    a.add("edge", [(0.0, "#fffdf0"), (1.0, "#f6e6bc")], "bone", hi="l")
    a.add("bone_d", [(0, "#8f7044"), (1, "#f0dcae")], "bone")
    a.add("slate", [(0, "#38343e"), (1, "#5c5866")], "stone")
    a.add("slate_l", [(0, "#746e80"), (1, "#a49eb0")], "stone")
    a.add("leather", [(0, "#4c2c1c"), (1, "#7a4a2e")], "leather")
    a.add("strap", [(0, "#6a3a20"), (1, "#a86a3c")], "leather")
    a.add("red", [(0, "#7c1218"), (1, "#c8322e")], "cloth")
    a.add("bronze", [(0, "#8a5420"), (1, "#e8ac54")], rim=0.1)
    a.add("rune", [(0, "#ff5a10"), (1, "#ffb03c")], "glow")


def build_bone(b):
    # cutelo com dentes no gume (lado -X) e nuca grossa, com lascas
    rows = [(0.215, .070, .066, 0), (0.17, .104, .084, 0), (0.10, .118, .098, 0), (0.06, .122, .112, 0), (0.035, .124, .096, 0), (-0.10, .132, .108, 0), (-0.16, .134, .124, 0), (-0.185, .135, .108, 0),
            (-0.31, .144, .118, 0), (-0.36, .148, .092, 0), (-0.43, .154, .018, 0), (-0.50, .162, -.080, 0), (-0.54, .170, -.168, 0)]
    sword_blade(b, rows, 0.027, "edge", "bone_l", "bone_r", bevel=0.032, ridge=1.0)
    # presas curvas no gume
    for y, s in ((.095, .85), (-.010, 1.0), (-.120, 1.1), (-.235, 1.0), (-.345, .85)):
        horn(b, [V(-.084, y + .010), V(-.168 * (1 + .12 * s), y - .006), V(-.180 - .038 * s, y - .070 * s)], .030 * s, "bone_d", 3, 6, flat=.62, belly=.25)
    # chapa de ardósia dos dois lados, com rebites e runas
    slab = [(-.040, .150), (.040, .150), (.046, .02), (.040, -.12), (.046, -.26), (.020, -.345), (-.044, -.375), (-.050, -.20), (-.042, -.05)]
    plate(b, slab, .036, "slate", "slate_l", .009)
    for i, y in enumerate((.090, .010, -.070, -.150, -.230)):
        rune(b, 0, y, .0375, .025, "rune", i)
    for sz in BOTH:
        for x, y in ((-.026, .132), (.026, .132), (.028, -.262), (-.030, -.340)):
            b.lathe([(0, .009), (.004, .008), (.007, 0)], "bronze", 6, translate(x, y, .035 * sz) @ rot_x(90 * sz))
    # amarras de couro que prendem o osso ao cabo
    for y, tilt in ((.172, .020), (.196, -.018), (.150, -.012)):
        pts = [V(-.098, y - tilt, 0), V(-.050, y - tilt * .5, .036), V(.045, y + tilt * .5, .036), V(.090, y + tilt, 0), V(.045, y + tilt * .5, -.036), V(-.050, y - tilt * .5, -.036)]
        b.sweep(pts, [(.011, .007)] * 6, "strap", 4, hint=Y, closed=True)
    # guarda: osso com nós nas pontas
    b.sweep([V(-.108, .232), V(-.090, .240), V(-.045, .240), V(0, .244), V(.045, .240), V(.090, .240), V(.108, .232)],
            [(.022, .020), (.034, .030), (.025, .019), (.034, .024), (.025, .019), (.034, .030), (.022, .020)], "bone_d", 7, hint=Z)
    for sx in BOTH:
        horn(b, [V(.092 * sx, .252), V(.126 * sx, .282), V(.128 * sx, .326)], .019, "bone_l", sides=5)
    ring(b, .270, .033, .012, "red")
    for x, y, ln, sw in ((.020, .262, .115, .030), (.034, .258, .085, .050)):      # tiras de pano rasgado
        for sz in BOTH:
            p = curve([V(x, y, .034 * sz), V(x + sw * .6, y - ln * .5, .042 * sz), V(x + sw, y - ln, .040 * sz)], 3)
            b.sweep(p, [(.003, w) for w in along_path(p, [0, .6, 1], [.010, .015, .003])], "red", 4, hint=Z)
    wrap_grip(b, .278, .452, .021, "leather", "strap", 6)
    ring(b, .456, .032, .011, "bronze")
    # punho: garra de ossos fechada
    b.lathe([(.462, .024), (.480, .032), (.500, .022), (.506, 0)], "bone_d", 7)
    for k in range(4):
        a = math.tau * k / 4 + .4
        c, s = math.cos(a), math.sin(a)
        horn(b, [V(.022 * c, .478, .022 * s), V(.040 * c, .512, .040 * s), V(.026 * c, .556, .026 * s)], .014, "bone_l", sides=5, hint=X)


# --- CAJADOS ---------------------------------------------------------------------------

def staff_shaft(b, bottom, top, key, r=0.0215, sides=8, knots=()):
    """Haste com nós de madeira (knots = alturas) em vez de cano liso."""
    ys = sorted({bottom, bottom + 0.05, -0.13, 0.13, top - 0.1, top} | {k + d for k in knots for d in (-0.03, 0, 0.03)})
    base = lambda y: float(np.interp(y, [bottom, bottom + 0.05, -0.13, 0.13, top - 0.1, top], [r * 0.75, r * 1.05, r, r, r * 1.12, r * 1.2]))
    b.lathe([(y, base(y) * (1.28 if any(abs(y - k) < 1e-6 for k in knots) else 1.0)) for y in ys], key, sides)


def helix(b, y0, y1, turns, R, key, w=0.009, t=0.006, sides=4, phase=0.0, glow=False):
    n = max(int(turns * 10), 6)
    pts = [V(R * math.cos(phase + math.tau * turns * i / n), y0 + (y1 - y0) * i / n, R * math.sin(phase + math.tau * turns * i / n)) for i in range(n + 1)]
    b.sweep(pts, [(w, t)] * (n + 1), key, sides, hint=Y, phase=math.pi / 4, glow=glow)


def staff_horn(a):
    a.add("slate", [(0, "#22404e"), (0.5, "#3c7484"), (1, "#a0dcdc")], "stone")
    a.add("slate_d", [(0, "#16242e"), (1, "#345464")], "stone")
    a.add("slate_l", [(0, "#4c8494"), (1, "#b8ecec")], "stone")
    a.add("shaft", [(0, "#262c3c"), (1, "#485470")], "wood")
    a.add("bronze", [(0, "#8a4f1c"), (0.5, "#d08c34"), (1, "#f8d078")], rim=0.1)
    a.add("wrap", [(0, "#4a2c4a"), (1, "#74487a")], "leather")
    a.add("strap", [(0, "#8a4f1e"), (1, "#d99a42")], "leather")
    a.add("crystal", [(0, "#6410e0"), (0.5, "#9434f8"), (1, "#cc80ff")], "facet")
    a.add("glow", [(0, "#8a20f0"), (1, "#c868ff")], "glow")


def build_horn_staff(b):
    staff_shaft(b, -0.90, 0.58, "shaft", knots=(-0.62, -0.36, 0.30))
    helix(b, -0.80, -0.17, 3.0, 0.0265, "bronze", 0.008, 0.006)
    helix(b, 0.17, 0.56, 2.0, 0.0275, "bronze", 0.008, 0.006)
    wrap_grip(b, -0.12, 0.12, 0.0215, "wrap", "strap", 7)
    for y in (0.14, -0.14):
        ring(b, y, 0.035, 0.014, "bronze")
    # ponteira: ferrão de chifre entre três garras de bronze
    ring(b, -0.80, 0.034, 0.014, "bronze")
    shard(b, V(0, -0.80), V(0, -0.94), 0.027, "slate_d", 6, off=0)
    # gola em taça
    b.lathe([(0.545, .028), (0.565, .040), (0.585, .034), (0.625, .052), (0.665, .064), (0.685, .058), (0.690, .030)], "bronze", 10)
    jewel(b, 0, .628, .050, .014, .020, .012, "crystal", "bronze", 6)
    # chifres com anéis de crescimento, um filete aceso por dentro e um segundo par menor
    for sx in BOTH:
        p = curve([V(.030 * sx, .640), V(.120 * sx, .668), V(.200 * sx, .770), V(.218 * sx, .905), V(.172 * sx, 1.045), V(.085 * sx, 1.150)], 4)
        rad = along_path(p, [0, .25, .5, .8, .96, 1], [.040, .054, .050, .030, .009, 0])
        b.sweep(p, [(r * .95 * (1.07 if i % 2 else .95), r * (1.07 if i % 2 else .95)) for i, r in enumerate(rad)], "slate", 7)
        for i in (4, 7):
            d = (p[i + 1] - p[i - 1]).normalized()
            b.sweep([p[i] - d * .013, p[i] + d * .013], [(rad[i] * 1.10, rad[i] * 1.14)] * 2, "bronze", 7)
        horn(b, [V(.060 * sx, .650, 0), V(.135 * sx, .625, 0), V(.175 * sx, .560, 0)], .022, "slate_l", sides=6)
        for i in (9, 12):     # espinhos nas costas do chifre
            d = V(p[i].x, p[i].y - .86).normalized()
            horn(b, [p[i] + d * rad[i] * .6, p[i] + d * (rad[i] + .022) + V(0, .008), p[i] + d * (rad[i] + .034) + V(0, .030)], .013, "slate_l", 2, 5)
    for sz in BOTH:           # garras que seguram o cristal
        horn(b, [V(0, .670, .045 * sz), V(0, .730, .070 * sz), V(0, .790, .052 * sz)], .014, "bronze", sides=5, hint=X)
    shard(b, V(0, .680), V(0, .975), .062, "crystal", 7, True, shoulder=.62)
    for a, y, ln in ((.5, .690, .110), (2.4, .690, .090), (4.4, .690, .120)):
        c, s = math.cos(a), math.sin(a)
        shard(b, V(.020 * c, y, .020 * s), V(.074 * c, y + ln, .060 * s), .020, "crystal", 5, True)
    for x, y, r in ((.092, .985, .013), (-.080, 1.030, .011), (.010, 1.075, .012)):
        shard(b, V(x, y - r * 1.8), V(x, y + r * 2), r, "crystal", 5, True, belly=.45, waist=.15, shoulder=.6, off=0)


def staff_ring(a):
    a.add("stone", [(0, "#565a68"), (0.5, "#848a98"), (1, "#bcc2cc")], "stone")
    a.add("stone_d", [(0, "#343844"), (1, "#5c6272")], "stone")
    a.add("shaft", [(0, "#2c3444"), (1, "#525e74")], "wood")
    a.add("bronze", [(0, "#8a4f1c"), (0.5, "#d08c34"), (1, "#f8d078")], rim=0.1)
    a.add("gold_l", [(0, "#e0a444"), (1, "#fff0b0")])
    a.add("wrap", [(0, "#1f4a5c"), (1, "#34748a")], "leather")
    a.add("strap", [(0, "#9a5a22"), (1, "#e0a64a")], "leather")
    a.add("turq", [(0, "#0488b0"), (1, "#30e0e4")], "glow")
    a.add("turq_g", [(0, "#0478b0"), (0.5, "#10b4d4"), (1, "#5cf0e8")], "facet")


def build_ring_staff(b):
    staff_shaft(b, -0.86, 0.52, "shaft", knots=(-0.60, 0.32))
    for ph in (0, math.pi):
        helix(b, -0.76, -0.17, 2.2, 0.0265, "bronze", 0.008, 0.006, phase=ph)
    wrap_grip(b, -0.12, 0.12, 0.0215, "wrap", "strap", 7)
    for y in (0.14, -0.14):
        ring(b, y, 0.035, 0.014, "bronze")
    # ponteira de pedra em camadas
    b.lathe([(-0.94, 0), (-0.925, .026), (-0.895, .040), (-0.840, .044), (-0.815, .032)], "stone_d", 8)
    for y in (-0.80, -0.862):
        ring(b, y, .046 if y < -.83 else .038, .012, "bronze", 8)
    # colar com pedras
    b.lathe([(0.48, .028), (0.50, .040), (0.52, .034), (0.555, .052), (0.595, .052), (0.62, .036), (0.665, .030)], "bronze", 10)
    for k in range(5):
        a = math.tau * k / 5 + math.pi / 2
        shard(b, V(.040 * math.cos(a), .575, .040 * math.sin(a)), V(.066 * math.cos(a), .575, .066 * math.sin(a)), .014, "turq_g", 6, True, off=0, shoulder=.5)
    # anel de pedra partido em blocos, com runas e braçadeiras de bronze
    C, R = V(0, .86), .170
    at = lambda a, r=R, z=0.0: C + V(r * math.cos(a), r * math.sin(a), z)
    for k in range(8):
        a0, a1 = math.tau * (k + .06) / 8 + math.pi / 8, math.tau * (k + .94) / 8 + math.pi / 8
        pts = [at(a0 + (a1 - a0) * i / 3) for i in range(4)]
        b.sweep(pts, [(.028, .024), (.034, .031), (.034, .031), (.028, .024)], "stone" if k % 2 else "stone_d", 6, phase=math.pi / 6)
        am = (a0 + a1) / 2
        c = at(am)
        rune(b, c.x, c.y, .0335, .013, "turq", k)
    b.sweep([at(math.tau * i / 24) for i in range(24)], [(.018, .013)] * 24, "bronze", 5, closed=True)
    for k in range(4):
        a = math.tau * k / 4 + math.pi / 8 * (0 if k % 2 else 0) + math.pi / 2
        d = V(math.cos(a), math.sin(a))
        t = V(-d.y, d.x)
        b.sweep([at(a) - t * .020, at(a) - t * .013, at(a) + t * .013, at(a) + t * .020], [(.036, .034), (.044, .042), (.044, .042), (.036, .034)], "bronze", 6, phase=math.pi / 6)
        if k != 2:            # pontas de ouro no alto e nos lados
            horn(b, [at(a, R + .030), at(a, R + .058), at(a, R + .100)], .020, "gold_l", 2, 5)
            for s in BOTH:
                horn(b, [at(a, R + .030) + t * .016 * s, at(a, R + .050) + t * .034 * s, at(a, R + .072) + t * .036 * s], .010, "gold_l", 2, 4)
    # globo lapidado dentro de um aro de bronze inclinado
    b.orb((0, .86, 0), .088, "turq_g", 9, 5)
    tilt = translate(0, .86) @ rot_x(62) @ rot_y(18)
    b.sweep([V(.112 * math.cos(math.tau * i / 20), .112 * math.sin(math.tau * i / 20)) for i in range(20)], [(.008, .005)] * 20, "gold_l", 4, closed=True, xf=tilt)
    horn(b, [V(0, .655), V(0, .715), V(0, .785)], .024, "bronze", 2, 6)
    for sx in BOTH:           # folhas de bronze que abraçam o anel
        leaf(b, [V(.012 * sx, .610), V(.080 * sx, .640), V(.135 * sx, .715)], .024, "bronze", "gold_l", .024)


def staff_crook(a):
    a.add("wood", [(0, "#4a3020"), (0.5, "#7c5434"), (1, "#b4844c")], "wood")
    a.add("wood_d", [(0, "#30200f"), (1, "#5e4028")], "wood")
    a.add("wood_l", [(0, "#8a6038"), (1, "#d8ac6c")], "wood")
    a.add("bronze", [(0, "#8a4f1c"), (0.5, "#d08c34"), (1, "#f8d078")], rim=0.1)
    a.add("leaf", [(0, "#35601f"), (1, "#7cb03a")])
    a.add("leaf_l", [(0, "#76a834"), (1, "#d8f078")])
    a.add("moss", [(0, "#3a5220"), (1, "#88aa40")], "cloth")
    a.add("wrap", [(0, "#4c3420"), (1, "#7a5432")], "leather")
    a.add("strap", [(0, "#3c5a24"), (1, "#74963c")], "leather")
    a.add("turq", [(0, "#0488b0"), (1, "#30e0e4")], "glow")
    a.add("turq_g", [(0, "#0478b0"), (0.5, "#10b4d4"), (1, "#5cf0e8")], "facet")


def build_crook_staff(b):
    # haste de galho levemente torta fora da pegada
    body = curve([V(.012, -.88), V(-.012, -.70), V(.010, -.50), V(-.006, -.30), V(0, -.13), V(0, 0), V(0, .13), V(.010, .30), V(-.008, .46)], 3)
    rad = [(.0215 if abs(p.y) < .14 else .024) * (1.0 if abs(p.y) < .14 else (1.18 if i % 4 == 0 else .98)) for i, p in enumerate(body)]
    b.sweep(body, [(r, r) for r in rad], "wood", 8, cv_range=(0.1, 0.6))
    wrap_grip(b, -0.12, 0.12, 0.0218, "wrap", "strap", 7)
    for y in (0.14, -0.14):
        ring(b, y, 0.035, 0.013, "bronze")
    # raízes na ponta
    b.lathe([(-.94, 0), (-.90, .018), (-.86, .026)], "wood_d", 6)
    for k in range(4):
        a = math.tau * k / 4 + .3
        c, s = math.cos(a), math.sin(a)
        b.sweep(curve([V(.018 * c, -.74, .018 * s), V(.032 * c, -.82, .032 * s), V(.030 * c, -.88, .030 * s), V(.008 * c, -.935, .008 * s)], 2), [(.012, .012), (.013, .013), (.014, .014), (.013, .013), (.011, .011), (.008, .008), (.003, .003)], "wood_d", 5, hint=X)
    # gancho: tronco grosso e um segundo galho trançado
    hook = curve([V(-.008, .44), V(-.012, .58), V(0, .72), V(.065, .845), V(.185, .915), V(.310, .880), V(.372, .775), V(.345, .665), V(.270, .640), V(.250, .690)], 4)
    hr = along_path(hook, [0, .15, .45, .75, .92, 1], [.026, .040, .046, .032, .017, .008])
    hr = [r * (1.08 if i % 3 == 0 else .97) for i, r in enumerate(hr)]
    b.sweep(hook, [(r, r) for r in hr], "wood", 8, cv_range=(0.6, 1.0))
    ring(b, .448, .040, .016, "bronze")
    twine = []
    for i, p in enumerate(hook[:28]):
        d = (hook[i + 1] - hook[max(i - 1, 0)]).normalized()
        nrm, a = V(-d.y, d.x), i * .62
        twine.append(p + (nrm * math.cos(a) + Z * math.sin(a)) * (hr[i] + .004))
    b.sweep(twine, [(q, q) for q in along_path(twine, [0, .2, .8, 1], [.006, .013, .011, .002])], "wood_l", 6)
    for i, ln in ((9, .060), (15, .075), (20, .060)):   # tocos de galho
        d = (hook[i + 1] - hook[i - 1]).normalized()
        o = V(-d.y, d.x)
        horn(b, [hook[i] + o * hr[i] * .6, hook[i] + o * (hr[i] + ln * .5) + d * .008, hook[i] + o * (hr[i] + ln) - d * .016], .015, "wood_d", 2, 5)
    for i, sgn, z in ((7, 1, .018), (12, 1, -.018), (17, 1, .015), (18, 1, -.022), (24, 1, .012), (5, -1, -.010)):   # folhas
        d = (hook[i + 1] - hook[i - 1]).normalized()
        o = V(-d.y, d.x) * sgn
        s = hook[i] + o * hr[i]
        leaf(b, [s, s + o * .035 + d * .022, s + o * .062 + d * .058], .019, "leaf", "leaf_l", .005, z=z)
    # musgo e faixas
    for y, k in ((-.40, "moss"), (.24, "moss"), (.385, "bronze"), (-.58, "bronze")):
        ring(b, y, .036, .018 if k == "moss" else .012, k)
    helix(b, -.38, -.16, 1.6, .0275, "moss", .009, .006)
    helix(b, .16, .37, 1.4, .0275, "moss", .009, .006)
    # lanterna de bronze com o cristal, pendurada por elos
    for i, y in enumerate((.852, .832)):
        b.sweep([V(.20 + (.010 * math.cos(math.tau * j / 6) if i == 0 else 0), y + .015 * math.sin(math.tau * j / 6), 0 if i == 0 else .010 * math.cos(math.tau * j / 6)) for j in range(6)],
                [(.004, .004)] * 6, "bronze", 4, closed=True, hint=Z if i == 0 else X)
    move = translate(.20, .72)
    b.lathe([(.070, .040), (.080, .044), (.092, .026), (.104, .010), (.106, 0)], "bronze", 8, move)
    b.lathe([(-.108, 0), (-.100, .010), (-.088, .026), (-.078, .044), (-.068, .040)], "bronze", 8, move)
    for k in range(6):
        a = math.tau * k / 6
        c, s = math.cos(a), math.sin(a)
        b.sweep([V(.20 + q * c, .72 + y, q * s) for y, q in ((.074, .040), (.040, .066), (0, .076), (-.040, .066), (-.074, .040))], [(.0045, .0045)] * 5, "bronze", 4, hint=Y if k % 3 else X)
    shard(b, V(.20, .650), V(.20, .796), .050, "turq_g", 7, True, off=.05, belly=.35, waist=.5, shoulder=.62)
    horn(b, [V(.20, .615), V(.20, .595), V(.20, .565)], .009, "bronze", 1, 5)


# --- ARCOS -----------------------------------------------------------------------------
# Corda presa em (0.265, ±0.606) nos de lua e (0.266, ±0.598) no de espinhos: WEAPON_RIG.

def _mir(pts, sy):
    return [V(p[0], p[1] * sy, p[2] if len(p) > 2 else 0.0) for p in pts]


def _limb(b, pts, sy, out, inn, th, keys, bevel, fuller=None, n=4):
    """Braço do arco: lâmina curva; out = lado de fora (-X), inn = lado da corda."""
    p = curve(_mir(pts, sy), n)
    tab = lambda ys: along_path(p, [i / (len(ys) - 1) for i in range(len(ys))], ys)
    wl, wr = (tab(out), tab(inn)) if sy > 0 else (tab(inn), tab(out))
    e, fl, fr, gr, gl = keys
    edge(b, p, wl, wr, tab(th), e, fl, fr, bevel, tab(fuller) if fuller else None, gl, bool(gl), gr, tip_first=False)
    return p


def _bow_core(b, core, trim, strap, gem, z=.021):
    b.sweep([V(0, -.10), V(0, -.05), V(0, 0), V(0, .05), V(0, .10)], [(.034, .030), (.030, .026), (.032, .028), (.030, .026), (.034, .030)], core, 8)
    for y in (-.048, -.024, 0, .024, .048):
        b.sweep([V(0, y - .008), V(0, y + .008)], [(.036, .031)] * 2, strap, 8)
    for sy in BOTH:
        b.sweep([V(0, sy * .076), V(0, sy * .084), V(0, sy * .104), V(0, sy * .112)], [(.036, .034), (.043, .041), (.043, .041), (.036, .034)], trim, 8)
        jewel(b, -.004, sy * .128, z, .015, .024, .012, gem, trim, 6)


NOCK = [(.0, .10), (-.030, .19), (-.034, .30), (-.008, .41), (.055, .505), (.150, .575), (.265, .606)]


def _nock(b, x, y, key):
    """Ponteira de metal com o entalhe da corda, bem no ponto em que ela é presa."""
    for sy in BOTH:
        d = V(.96, .26 * sy).normalized()
        p = V(x, y * sy)
        b.sweep([p - d * .040, p - d * .026, p - d * .010, p - d * .004, p + d * .004, p + d * .010, p + d * .034],
                [(.011, .013), (.014, .017), (.014, .016), (.008, .009), (.008, .009), (.012, .013), (0, 0)], key, 6)


def bow_crescent(a):
    a.add("blade", [(0.0, "#1f4c8c"), (0.35, "#2f8cc4"), (0.7, "#70d4e0"), (1.0, "#d0fbf6")])
    a.add("blade_d", [(0.0, "#163668"), (0.4, "#246ca4"), (1.0, "#58b8d0")])
    a.add("edge", [(0.0, "#7cc4f0"), (0.5, "#d4faff"), (1.0, "#ffffff")], hi="l")
    a.add("groove", [(0, "#14305c"), (1, "#2a80a8")])
    a.add("silver", [(0, "#6c80ac"), (0.5, "#b4c8e4"), (1, "#f4faff")], rim=0.1)
    a.add("core", [(0, "#22305c"), (1, "#40589a")], "leather")
    a.add("strap", [(0, "#6884b8"), (1, "#a8c4e8")], "leather")
    a.add("ice", [(0, "#4a9ce0"), (0.5, "#8ce4f4"), (1, "#f0ffff")], "facet")
    a.add("vein", [(0, "#0a8cff"), (1, "#5ce0ff")], "glow")
    a.add("gem", [(0, "#0a78e8"), (1, "#5cdcff")], "facet")


def build_glacial_bow(b):
    _bow_core(b, "core", "silver", "strap", "gem")
    keys = ("edge", "blade", "blade_d", "groove", "vein")
    for sy in BOTH:
        p = _limb(b, NOCK, sy, [.028, .056, .082, .086, .068, .038, .008], [.026, .034, .040, .042, .034, .020, .008],
                  [.024, .022, .019, .016, .013, .010, .006], keys, .024, [0, .008, .010, .009, .006, 0, 0])
        # segunda lâmina atrás, separada, e lascas crescendo nas costas do arco
        _limb(b, [(-.040, .20), (-.092, .32), (-.112, .47), (-.088, .62), (-.030, .755)], sy, [.014, .044, .052, .034, 0], [.012, .030, .032, .022, 0],
              [.014, .014, .012, .009, 0], ("edge", "blade", "blade_d", "groove", None), .020)
        for x, y, tx, ty, r in ((-.030, .165, -.125, .245, .019), (-.030, .150, -.095, .150, .014), (.050, .515, .082, .690, .020), (.130, .572, .190, .690, .015), (-.060, .240, -.150, .330, .013)):
            shard(b, V(x, y * sy), V(tx, ty * sy), r, "ice", 6, flat=.8)
        for sz in BOTH:       # escamas de gelo coladas na raiz
            shard(b, V(-.010, .135 * sy, .020 * sz), V(-.040, .255 * sy, .030 * sz), .017, "ice", 5, flat=.7)
            shard(b, V(.004, .130 * sy, .020 * sz), V(.010, .215 * sy, .030 * sz), .012, "ice", 5, flat=.7)
    _nock(b, .265, .606, "silver")
    shard(b, V(-.020, 0), V(-.085, 0), .018, "ice", 6, off=0)


def bow_amber(a):
    a.add("blade", [(0.0, "#6a3418"), (0.35, "#b0621f"), (0.7, "#e89a34"), (1.0, "#ffd878")])
    a.add("blade_d", [(0.0, "#4a2410"), (0.4, "#8c4a1c"), (1.0, "#c87e2c")])
    a.add("edge", [(0.0, "#d88c3c"), (0.5, "#ffd27c"), (1.0, "#fff6c8")], hi="l")
    a.add("groove", [(0, "#3c1c0c"), (1, "#8a4a1c")])
    a.add("bark", [(0, "#3c2414"), (0.6, "#6c4426"), (1, "#a06c3c")], "wood")
    a.add("leaf", [(0, "#4c7018"), (1, "#a4cc34")])
    a.add("leaf_l", [(0, "#94b82c"), (1, "#ecff90")])
    a.add("strap", [(0, "#56741c"), (1, "#94b43c")], "leather")
    a.add("gold", [(0, "#a8641c"), (0.5, "#eca83c"), (1, "#ffe898")], rim=0.1)
    a.add("vein", [(0, "#ff6a08"), (1, "#ffc030")], "glow")
    a.add("gem", [(0, "#f06408"), (0.5, "#ff9418"), (1, "#ffc848")], "facet")


def build_amber_bow(b):
    _bow_core(b, "bark", "gold", "strap", "gem")
    for sy in BOTH:
        # folha de outono: contorno recortado, com nervura acesa
        _limb(b, NOCK, sy, [.024, .062, .046, .092, .058, .082, .042, .052, .022, .006], [.024, .034, .046, .036, .050, .034, .038, .022, .014, .006],
              [.022, .021, .018, .015, .012, .009, .006], ("edge", "blade", "blade_d", "groove", "vein"), .020, [0, .006, .008, .007, .005, 0, 0], 5)
        _limb(b, [(-.034, .20), (-.090, .30), (-.120, .43), (-.112, .57), (-.060, .690)], sy, [.012, .044, .030, .052, .028, .034, 0], [.012, .028, .034, .024, .024, .012, 0],
              [.012, .013, .011, .008, 0], ("edge", "blade", "blade_d", "groove", None), .016, None, 5)
        # galho que cresce por cima e segura as gotas de âmbar
        v = curve(_mir([(.022, .11, .010), (-.040, .20, .030), (-.020, .29, -.026), (-.030, .38, .026), (.045, .48, .022), (.090, .555, -.018), (.180, .60, .010)], sy), 3)
        b.sweep(v, [(q, q) for q in along_path(v, [0, .5, 1], [.014, .010, .003])], "bark", 6)
        for x, y, z, r in ((-.030, .235, .026, .016), (.000, .425, .024, .013), (-.030, .235, -.026, .016), (.000, .425, -.024, .013)):
            b.orb((x, y * sy, z), r, "gem", 7, 3, 1.35)
        for pts, w in (([(-.030, .160), (-.085, .165), (-.130, .215)], .020), ([(-.020, .145), (-.070, .125), (-.110, .140)], .016), ([(.110, .565), (.130, .625), (.185, .680)], .018), ([(.060, .520), (.050, .590), (.075, .650)], .016)):
            leaf(b, _mir(pts, sy), w, "leaf", "leaf_l", .007)
        horn(b, _mir([(.262, .612), (.300, .625), (.318, .600), (.306, .575)], sy), .010, "gold", 3, 5)
    _nock(b, .265, .606, "gold")


def bow_thorn(a):
    a.add("wood", [(0.0, "#7a5230"), (0.4, "#b88a54"), (0.8, "#dcb880"), (1.0, "#f4deb0")], "wood")
    a.add("wood_d", [(0.0, "#3c2616"), (0.5, "#6c4828"), (1.0, "#94683c")], "wood")
    a.add("thorn", [(0, "#8a4a34"), (0.4, "#d8a878"), (1, "#fff4d8")], "bone")
    a.add("band", [(0, "#4a2f1a"), (1, "#7a4e2a")], "leather")
    a.add("strap", [(0, "#7c2424"), (1, "#b84438")], "leather")
    a.add("bronze", [(0, "#8a4f1c"), (0.5, "#d08c34"), (1, "#f8d078")], rim=0.1)
    a.add("leaf", [(0, "#2c5424"), (1, "#5c9438")])
    a.add("leaf_l", [(0, "#5c9434"), (1, "#bce070")])
    a.add("petal", [(0, "#6c0c1c"), (0.5, "#b81c30"), (1, "#f05858")])
    a.add("rune", [(0, "#ff5a10"), (1, "#ffb03c")], "glow")
    a.add("rune_g", [(0, "#f04c08"), (1, "#ffac38")], "facet")


def rose(b, c, r, sz):
    """Rosa de pétalas dobradas, virada para a face sz."""
    for ringi, (cnt, q, h) in enumerate(((5, 1.0, .0), (4, .66, .35), (3, .34, .65))):
        for k in range(cnt):
            a = math.tau * (k + .5 * ringi) / cnt
            d, t = V(math.cos(a), math.sin(a)), V(-math.sin(a), math.cos(a))
            o = c + Z * sz * h * r
            b.sweep([o, o + d * r * q * .6 + Z * sz * r * .22, o + d * r * q + Z * sz * r * .50], [(r * .16, r * .22), (r * .14, r * q * .62), (r * .05, r * q * .34)], "petal", 5, hint=Z)


def build_thorn_bow(b):
    _bow_core(b, "band", "bronze", "strap", "rune_g", .026)
    main = [(.0, .09), (-.034, .16), (-.055, .26), (-.036, .36), (.018, .455), (.100, .535), (.190, .582), (.266, .598), (.316, .588), (.332, .545), (.305, .508), (.280, .528)]
    for sy in BOTH:
        p = curve(_mir(main, sy), 3)
        r = along_path(p, [0, .2, .55, .8, .93, 1], [.030, .034, .027, .020, .012, .004])
        r = [q * (1.07 if i % 3 == 0 else .97) for i, q in enumerate(r)]
        b.sweep(p, [(q * .95, q) for q in r], "wood", 8)
        # cipó escuro enrolado no braço
        n = 25
        tw = []
        for i in range(n):
            d = (p[i + 1] - p[max(i - 1, 0)]).normalized()
            a = i * .72 + (0 if sy > 0 else math.pi)
            tw.append(p[i] + (V(-d.y, d.x) * math.cos(a) + Z * math.sin(a)) * (r[i] + .003))
        b.sweep(tw, [(q, q) for q in along_path(tw, [0, .3, .85, 1], [.008, .011, .008, .002])], "wood_d", 6)
        # espinhos curvos nas costas, maiores no meio
        for i, ln in ((3, .060), (6, .090), (9, .100), (12, .085), (15, .070), (18, .050)):
            d = (p[i + 1] - p[i - 1]).normalized()
            o = V(-d.y, d.x) * sy
            s = p[i] + o * r[i] * .5
            horn(b, [s, s + o * ln * .55 + d * ln * .10, s + o * ln + d * ln * .55], .019, "thorn", 3, 6)
        for i, ln, z in ((5, .040, 1), (10, .044, -1), (14, .036, 1)):      # espinhos menores nas faces
            horn(b, [p[i] + Z * z * r[i] * .5, p[i] + Z * z * (r[i] + ln * .5), p[i] + Z * z * (r[i] + ln * .8) + V(-.012, .016 * sy)], .011, "thorn", 2, 5, hint=X)
        for i in (8, 16):     # anéis de bronze com runa acesa
            d = (p[i + 1] - p[i - 1]).normalized()
            b.sweep([p[i] - d * .013, p[i] - d * .008, p[i] + d * .008, p[i] + d * .013], [(r[i] * q,) * 2 for q in (1.12, 1.36, 1.36, 1.12)], "bronze", 8)
            jewel(b, p[i].x, p[i].y, r[i] * 1.30, .009, .009, .007, "rune_g", None, 6)
        for i, w in ((4, .017), (11, .016), (17, .014)):
            d = (p[i + 1] - p[i - 1]).normalized()
            o = V(d.y, -d.x) * sy
            s = p[i] + o * r[i] * .8
            leaf(b, [s, s + o * .026 + d * .020, s + o * .040 + d * .056], w, "leaf", "leaf_l", .005, z=.010 if i % 2 else -.010)
        for sz in BOTH:
            rose(b, V(-.040, .178 * sy, .030 * sz), .034, sz)
            leaf(b, [V(-.030, .195 * sy), V(-.070, .215 * sy), V(-.100, .205 * sy)], .015, "leaf", "leaf_l", .005, z=.028 * sz)
        b.sweep([V(.258, .598 * sy), V(.274, .599 * sy)], [(.024, .024)] * 2, "bronze", 7)
    horn(b, [V(-.024, 0), V(-.060, .004), V(-.096, .018)], .018, "thorn", 3, 6)


# --- Catálogo --------------------------------------------------------------------------

WEAPONS = {
    # id: (paleta, construtor, seed)
    "ember_blade": (sword_ember, build_ember, 11),
    "frost_blade": (sword_frost, build_frost, 12),
    "venom_blade": (sword_venom, build_venom, 13),
    "sun_blade": (sword_sun, build_sun, 14),
    "void_blade": (sword_void, build_void, 15),
    "bone_cleaver": (sword_bone, build_bone, 16),
    "horn_staff": (staff_horn, build_horn_staff, 21),
    "ring_staff": (staff_ring, build_ring_staff, 22),
    "crook_staff": (staff_crook, build_crook_staff, 23),
    "glacial_bow": (bow_crescent, build_glacial_bow, 31),
    "amber_bow": (bow_amber, build_amber_bow, 32),
    "thorn_bow": (bow_thorn, build_thorn_bow, 33),
}
KIND_ICON_ROLL = {"blade": 135.0, "cleaver": 135.0, "staff": -45.0, "bow": -18.0}


def kind_of(weapon_id):
    if weapon_id.endswith("staff"):
        return "staff"
    if weapon_id.endswith("bow"):
        return "bow"
    return "blade"


def make_material(name, atlas_image, glow):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    bsdf = nodes["Principled BSDF"]
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = atlas_image
    tex.interpolation = "Linear"
    shade = nodes.new("ShaderNodeVertexColor")      # sombra dos encaixes: vira COLOR_0 no GLB
    shade.layer_name = "Col"
    mix = nodes.new("ShaderNodeMix")
    mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
    mix.inputs[0].default_value = 1.0
    links.new(tex.outputs["Color"], mix.inputs[6])
    links.new(shade.outputs["Color"], mix.inputs[7])
    links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    nodes.active = tex
    bsdf.inputs["Roughness"].default_value = 0.75
    bsdf.inputs["Metallic"].default_value = 0.0
    if glow:
        links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 1.0
    return m


def build_weapon(weapon_id):
    palette, builder, seed = WEAPONS[weapon_id]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    atlas = Atlas(weapon_id, seed)
    palette(atlas)
    pixels = atlas.paint()
    os.makedirs(ART_DIR, exist_ok=True)
    image = bpy.data.images.new("Tex_" + weapon_id, SIZE, SIZE, alpha=False)
    image.pixels.foreach_set(np.flipud(pixels).ravel().astype(np.float32))
    image.filepath_raw = os.path.join(ART_DIR, weapon_id + ".png")
    image.file_format = "PNG"
    image.save()
    image.colorspace_settings.name = "sRGB"
    solid = make_material("Mat_" + weapon_id, image, False)
    glow = make_material("Mat_" + weapon_id + "_Glow", image, True)
    b = Builder(atlas)
    builder(b)
    ob = b.finish(weapon_id, solid, glow)
    me = ob.data
    print("MODELO", weapon_id, len(me.vertices), "vertices", sum(len(p.vertices) - 2 for p in me.polygons), "triangulos")
    return ob


def export(ob, weapon_id):
    os.makedirs(OUT_DIR, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    path = os.path.join(OUT_DIR, weapon_id + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=False,
                              export_image_format="AUTO", export_materials="EXPORT", export_vertex_color="MATERIAL", export_all_vertex_colors=False)
    print("GLB", path, os.path.getsize(path) // 1024, "KB")


def render(ob, path, view, size=512, transparent=False, roll=0.0):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.render.resolution_x = scene.render.resolution_y = size
    scene.render.film_transparent = transparent
    shading = scene.display.shading
    shading.light = "STUDIO"
    shading.color_type = "TEXTURE"
    shading.show_object_outline = True
    shading.object_outline_color = (0.03, 0.02, 0.02)
    shading.show_specular_highlight = False
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA" if transparent else "RGB"
    if not transparent:
        scene.world = bpy.data.worlds.new("W")
        scene.world.color = (0.42, 0.44, 0.48)
    ob.rotation_euler = (0, 0, math.radians(roll))
    bpy.context.view_layer.update()
    corners = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
    lo = Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners)))
    hi = Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners)))
    center = (lo + hi) * 0.5
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = max(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z, 0.3) * 1.12
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    target = bpy.data.objects.new("T", None)
    target.location = center
    scene.collection.objects.link(target)
    direction = {"front": V(0, 0, 1), "side": V(1, 0, 0), "three": V(0.55, 0.25, 0.8),
                 "high": V(0.25, 0.85, 0.6), "back": V(-0.65, 0.5, 0.6)}[view]
    cam.location = center + direction.normalized() * 4.0
    track = cam.constraints.new("TRACK_TO")
    track.target = target
    track.track_axis = "TRACK_NEGATIVE_Z"
    track.up_axis = "UP_Y"
    scene.camera = cam
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    ids = ONLY or list(WEAPONS)
    for weapon_id in ids:
        ob = build_weapon(weapon_id)
        if not PREVIEW and not ICONS:
            export(ob, weapon_id)
        if PREVIEW:
            os.makedirs(PREVIEW, exist_ok=True)
            for view in ("front", "side", "three"):
                render(ob, os.path.join(PREVIEW, "%s_%s.png" % (weapon_id, view)), view)
        if ICONS:
            render(ob, os.path.join(ICON_DIR, weapon_id + ".png"), "front", 128, True, KIND_ICON_ROLL[kind_of(weapon_id)])
            print("ICONE", weapon_id)


if __name__ == "__main__":
    main()

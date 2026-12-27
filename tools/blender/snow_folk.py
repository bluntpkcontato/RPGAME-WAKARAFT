"""Moradores das Terras Nevadas em cima dos modelos que já existem.

    blender -b --factory-startup -P tools/blender/snow_folk.py -- [nome...]

Humanos: rosto, esqueleto e animações (Idle/Walk/Talk) de um morador do Tripo; a roupa dele sai
e entra casaco de pele modelado aqui. Povo-fera: o mesmo corpo com a cabeça de um bicho de gelo
(coruja, morsa, yeti). Vestimenta inspirada nos povos do Ártico (parka com capuz de gola de pele,
amauti, botas kamik, luvas, óculos de neve de osso) e nas faixas geométricas Sámi/Nenets.
Saída: assets/npcs/models/tripo/snow_<nome>.glb
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector as V

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
NPCS = os.path.join(ROOT, "assets", "npcs", "models", "tripo")
BEASTS = os.path.join(ROOT, "assets", "enemies", "models")
TAU = math.tau


def col(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c) + (1.0,)


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(4))


def sm(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def ridge(x):
    """dobra de pano: crista redonda e vale fechado, de 0 (vale) a 1 (crista); repete a cada 1"""
    return abs(math.sin(math.pi * x))


def bell(x, c, w):
    return math.exp(-((x - c) / w) ** 2)


class Body:
    """Junta as peças de pano/pele de um morador numa malha só, com cor e peso por vértice."""

    def __init__(self, rig):
        self.P, self.C, self.W, self.F = [], [], [], []
        self.NR, self.UV, self.K, self.kind = {}, {}, [], "cloth"
        self.sheets = set()      # mechas: folha aberta, já sai virada para fora
        self.J = {b.name: (rig.matrix_world @ b.head_local, rig.matrix_world @ b.tail_local) for b in rig.data.bones}
        self.rnd = random.Random(7)

    def add(self, pts, faces, color, weight):
        n = len(self.P)
        for i, p in enumerate(pts):
            self.P.append(V(p))
            c = color[i] if isinstance(color, list) else color
            k = self.rnd.uniform(-1, 1) * 0.02
            self.C.append(tuple(max(0.0, min(1.0, x * (1 + k))) for x in c[:3]) + (1.0,))
            self.W.append(weight(V(p)) if callable(weight) else weight)
        self.F += [tuple(n + i for i in f) for f in faces]
        self.K += [self.kind] * len(faces)

    # --- formas ------------------------------------------------------------------------
    def loft(self, rings, color, weight, cap0=False, cap1=False, closed=True):
        n = len(rings[0])
        pts = [p for r in rings for p in r]
        cols = [color(p) if callable(color) else color for p in pts]
        F = []
        for i in range(len(rings) - 1):
            for k in range(n if closed else n - 1):
                j = (k + 1) % n
                F.append((i * n + k, i * n + j, (i + 1) * n + j, (i + 1) * n + k))
        if cap0:
            F.append(tuple(range(n - 1, -1, -1)))
        if cap1:
            F.append(tuple((len(rings) - 1) * n + k for k in range(n)))
        self.add(pts, F, cols, weight)

    def ball(self, c, r, color, weight, seg=10, rings=6, squash=(1, 1, 1), basis=None):
        basis = basis or Matrix.Identity(3)
        out = []
        for i in range(rings + 1):
            a = -math.pi / 2 + math.pi * i / rings
            ring = []
            for k in range(seg):
                t = TAU * k / seg
                q = V((math.cos(a) * math.cos(t) * squash[0], math.cos(a) * math.sin(t) * squash[1], math.sin(a) * squash[2])) * r
                ring.append(V(c) + basis @ q)
            out.append(ring)
        self.loft(out, color, weight)

    def tube(self, pts, radii, color, weight, seg=8, caps=True):
        rings = []
        for i, p in enumerate(pts):
            d = (V(pts[min(i + 1, len(pts) - 1)]) - V(pts[max(i - 1, 0)])).normalized()
            a = d.orthogonal().normalized()
            if i:   # sem torcer: aproveita o eixo do anel anterior
                a = (prev - d * prev.dot(d)).normalized()
            prev = a
            b = d.cross(a)
            r = radii[i] if isinstance(radii, list) else radii
            rings.append([V(p) + (a * math.cos(TAU * k / seg) + b * math.sin(TAU * k / seg)) * r for k in range(seg)])
        self.loft(rings, color, weight, caps, caps)

    def limb(self, pts, radii, color, weight, seg=20, rings=30, fold=None, deep=None, caps=True):
        """membro vestido: raio suave ao longo do eixo e dobras esculpidas por fold(u, ângulo) em metros.
        ângulo 0 = frente do corpo; o fundo da dobra escurece para `deep`"""
        pts = [V(q) for q in pts]
        acc = [0.0]
        for a, b in zip(pts, pts[1:]):
            acc.append(acc[-1] + (b - a).length)

        def at(u):
            d = u * acc[-1]
            i = max(0, min(len(pts) - 2, next((k for k in range(len(acc) - 1) if acc[k + 1] >= d), len(pts) - 2)))
            t = (d - acc[i]) / max(acc[i + 1] - acc[i], 1e-6)
            return pts[i].lerp(pts[i + 1], t), radii[i] + (radii[i + 1] - radii[i]) * sm(t)
        out, cols = [], []
        for i in range(rings + 1):
            u = i / rings
            c, rad = at(u)
            d = (at(min(1, u + .04))[0] - at(max(0, u - .04))[0]).normalized()
            a = V((0, -1, 0)) - d * V((0, -1, 0)).dot(d)
            a = a.normalized() if a.length > .2 else d.orthogonal().normalized()
            b = d.cross(a)
            ring = []
            for k in range(seg):
                g = TAU * k / seg
                f = fold(u, g) if fold else 0.0
                q = c + (a * math.cos(g) + b * math.sin(g)) * (rad + f)
                base = color(q) if callable(color) else color
                cols.append(mix(base, deep, max(0.0, min(.6, -f / 0.0045 * .45))) if deep else base)
                ring.append(q)
            out.append(ring)
        F = []
        for i in range(rings):
            for k in range(seg):
                j = (k + 1) % seg
                F.append((i * seg + k, i * seg + j, (i + 1) * seg + j, (i + 1) * seg + k))
        if caps:
            F += [tuple(range(seg - 1, -1, -1)), tuple(rings * seg + k for k in range(seg))]
        self.add([q for ring in out for q in ring], F, cols, weight)

    def strap(self, path, normals, width, color, weight, thick=0.007, kind="leather"):
        """tira de couro com espessura e costura nas bordas"""
        old, self.kind = self.kind, kind
        rings, edge = [], []
        for i, q in enumerate(path):
            d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
            n = (normals[i] - d * normals[i].dot(d)).normalized()
            x = d.cross(n)
            rings.append([q + x * width - n * .004, q + x * width * .92 + n * thick, q - x * width * .92 + n * thick, q - x * width - n * .004])
            edge.append((q, x, n))
        self.loft(rings, color, weight, True, True)
        light = mix(color, col("#e8d9bb"), .55)
        for i in range(len(edge) - 1):
            (q, x, n), (q2, x2, n2) = edge[i], edge[i + 1]
            for sg in (-.72, .72):
                a, b = q + x * width * sg + n * (thick + .0012), q2 + x2 * width * sg + n2 * (thick + .0012)
                m, h = (a + b) / 2, (b - a) * .28
                self.add([m - h - x * .0016, m + h - x * .0016, m + h + x * .0016, m - h + x * .0016], [(0, 1, 2, 3)], light, weight)
        self.kind = old

    def box(self, c, basis, size, color, weight, flap=None):
        """bolsa de couro de cantos arredondados, com aba e botão; basis = (lado, fora, cima)"""
        old, self.kind = self.kind, "leather"
        sx, sy, sz = size

        def shell(c, sx, sy, sz, clr):
            rings = []
            for u, k in ((-1, .80), (-.86, .97), (0, 1.03), (.86, .97), (1, .80)):
                ring = []
                for i in range(16):
                    a = TAU * i / 16
                    x, y = math.cos(a), math.sin(a)
                    e = 1 / max(abs(x) ** 5 + abs(y) ** 5, 1e-6) ** .2
                    ring.append(c + basis @ V((x * e * sx * k, y * e * sy * k, u * sz)))
                rings.append(ring)
            self.loft(rings, clr, weight, True, True)
        shell(V(c), sx, sy, sz, color)
        if flap:
            shell(V(c) + basis @ V((0, .006, sz * .52)), sx * 1.07, sy * 1.04, sz * .56, flap)
            self.ball(V(c) + basis @ V((0, sy * 1.14 + .006, sz * .14)), .008, col("#d9b56a"), weight, seg=8, rings=4)
        self.kind = old

    def spike(self, at, way, length, width, color, weight):
        """tufo de pelo: pirâmide deitada, raiz um pouco escura e ponta clara"""
        d = V(way).normalized()
        a = d.orthogonal().normalized()
        b = d.cross(a)
        at = V(at)
        pts = [at + a * width, at + b * width * 0.55, at - a * width, at - b * width * 0.55, at + d * length]
        low = mix(color, col("#8494b4"), 0.28)
        self.add(pts, [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (3, 2, 1, 0)], [low, low, low, low, color], weight)

    def lock(self, at, way, length, width, color, weight, face=None, curl=0.35, shine=0.32):
        """mecha de pelo: folha curva com vinco no meio, raiz escura e ponta clara, caindo com o peso"""
        d = V(way).normalized()
        f = V(face) if face is not None else V((d.x, d.y, 0.6))
        f = f - d * f.dot(d)
        f = f.normalized() if f.length > 1e-3 else d.orthogonal().normalized()
        side = d.cross(f)
        dark_ = tuple(x * k for x, k in zip(color, (.46, .43, .42))) + (1.0,)
        root = mix(color, dark_, .62 if shine > .1 else .45)
        pts, cols = [], []
        for u, w in ((0, .72), (.42, 1.0)):       # 6 triângulos por mecha: são milhares
            c = V(at) + d * length * u + V((0, 0, -1)) * length * curl * u * u
            pts += [c + side * width * w, c + f * width * 0.55 * w, c - side * width * w]
            k = mix(root, color, min(1.0, u * 1.7))
            cols += [k, mix(k, col("#ffffff"), shine * .30), k]
        pts.append(V(at) + d * length + V((0, 0, -1)) * length * curl)
        cols.append(mix(color, col("#ffffff"), shine * .6))
        F = []
        for k in range(2):
            F.append((k + 3, k + 4, k + 1, k))
        F += [(6, 4, 3), (6, 5, 4)]
        a, n0, old = len(self.F), len(self.P), self.kind
        self.kind = "fur" if shine > .1 else "hair"
        self.add(pts, F, cols, weight)
        self.kind = old
        self.sheets.update(range(a, len(self.F)))
        # normal da superfície de onde o pelo sai: sombra macia, sem facetas
        for i in range(7):
            lean = (0, 0, 0) if i == 6 else side * ((.30, 0, -.30)[i % 3])
            self.NR[n0 + i] = (f + V(lean) + V((0, 0, .15))).normalized()
            self.UV[n0 + i] = (.5, 1.0) if i == 6 else ((.15, .5, .85)[i % 3], (0, .42)[i // 3])

    def fur(self, ring, out, color, weight, length=0.09, width=0.028, count=40, droop=0.0, layers=2):
        """gola/punho/barra de pele: rolo gordo e pelo curto e cerrado por cima, como nas peles de verdade"""
        n = len(ring)
        old, self.kind = self.kind, "fur"
        self.tube([V(p) for p in ring] + [V(ring[0])], width * 1.30, tuple(x * .72 for x in color[:3]) + (1.0,), weight, seg=8, caps=False)
        self.kind = old
        rows = layers + 2
        count = int(count * 1.30)
        for row in range(rows):
            g = -1.15 + 2.3 * row / (rows - 1)          # volta no rolo, de baixo para cima
            for i in range(count):
                u = (i + 0.5 * (row % 2) + self.rnd.uniform(-.25, .25)) / count * n % n
                k = int(u) % n
                a_, b_ = V(ring[k]), V(ring[(k + 1) % n])
                p = a_.lerp(b_, u - int(u))
                run = (b_ - a_).normalized() if (b_ - a_).length > 1e-6 else V((1, 0, 0))
                o = V(out(p)).normalized()
                o = (o - run * o.dot(run)).normalized()
                up = run.cross(o)
                if up.z < 0:
                    up = -up
                nrm = (o * math.cos(g) + up * math.sin(g)).normalized()
                way = nrm * .75 + run * self.rnd.uniform(-.45, .45) - up * .35 + V((0, 0, -droop * .8))
                j = self.rnd.random()
                tone = mix(color, col("#ffffff"), j * .14) if j > .45 else tuple(x * (.58 + j * .7) for x in color[:3]) + (1.0,)
                self.lock(p + nrm * width * 1.0, way, length * self.rnd.uniform(.62, .95), width * self.rnd.uniform(.36, .54), tone, weight, nrm, curl=.25)

    def diamond(self, c, side, up, normal, size, color, inner, weight):
        for s, clr, lift in ((1.0, color, 0.006), (0.45, inner, 0.011)):
            c2 = V(c) + V(normal) * lift
            pts = [c2 + side * size * s, c2 + up * size * 1.25 * s, c2 - side * size * s, c2 - up * size * 1.25 * s]
            self.add(pts, [(0, 1, 2, 3)], clr, weight)

    def mesh(self, name, rig, glow=False):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.P, [], self.F)
        att = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        for i, c in enumerate(self.C):
            att.data[i].color = c
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        kinds = ["cloth"] if glow else sorted(set(self.K))
        for k in kinds:
            me.materials.append(vcolor_material("snow_glow" if glow else "snow_" + k, 1.6 if glow else 0.0))
        me.polygons.foreach_set("material_index", [0 if glow else kinds.index(k) for k in self.K])
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.faces.ensure_lookup_table()
        bmesh.ops.recalc_face_normals(bm, faces=[f for f in bm.faces if f.index not in self.sheets])
        bm.to_mesh(me)
        bm.free()
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        me.set_sharp_from_angle(angle=math.radians(48))
        # UV do grão do tecido: caixa em metros; a mecha tem a dela, ao longo do pelo
        uv = me.uv_layers.new(name="UVMap").data
        for poly in me.polygons:
            n = poly.normal
            ax = max(range(3), key=lambda k: abs(n[k]))
            for li in poly.loop_indices:
                vi = me.loops[li].vertex_index
                if vi in self.UV:
                    uv[li].uv = self.UV[vi]
                else:
                    q = me.vertices[vi].co
                    uv[li].uv = ((q.y, q.z) if ax == 0 else (q.x, q.z) if ax == 1 else (q.x, q.y))
                    uv[li].uv = (uv[li].uv[0] * 5.0, uv[li].uv[1] * 5.0)
        me.normals_split_custom_set([self.NR.get(l.vertex_index, (0, 0, 0)) for l in me.loops])
        groups = {}
        for i, wd in enumerate(self.W):
            tot = sum(wd.values()) or 1.0
            for bone, w in wd.items():
                if w / tot < 0.004:
                    continue
                if bone not in groups:
                    groups[bone] = ob.vertex_groups.new(name=bone)
                groups[bone].add([i], w / tot, "REPLACE")
        ob.parent = rig
        ob.matrix_parent_inverse = rig.matrix_world.inverted()
        ob.modifiers.new("Arm", "ARMATURE").object = rig
        return ob


def vcolor_material(name, emit=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    att = nt.nodes.new("ShaderNodeVertexColor")
    att.layer_name = "Color"
    nt.links.new(att.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.9
    bsdf.inputs["Metallic"].default_value = 0.0
    if emit:
        nt.links.new(att.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = emit
    m.use_backface_culling = False
    return m


# --- casaco ----------------------------------------------------------------------------

def parka(B, look):
    J = B.J
    bulk = look.get("bulk", 1.0)
    coat, dark, trim, accent, fur = (col(look[k]) for k in ("coat", "dark", "trim", "accent", "fur"))
    zn = J["neck"][0].z
    zc = J["chest"][0].z
    zs = J["spine"][0].z
    zh = J["hips"][0].z
    zk = J["lowerleg.l"][0].z
    sw = max(J["upperarm.l"][0].x, 0.178)
    cy = J["upperarm.l"][0].y * 0.35
    hem = zk + look.get("hem", 0.05)
    N = 60
    old_kind, B.kind = B.kind, look.get("stuff", "cloth")
    m = 1 + (bulk - 1) * 0.55

    def torso_w(p):
        if p.z >= zh:
            if p.z >= zc:
                w = {"chest": 1.0}
                s = sm((abs(p.x) - sw * 0.55) / (sw * 0.7)) * 0.45 * sm((p.z - zc) / 0.08)
                if s > 0:
                    w = {"chest": 1.0 - s, "shoulder.l" if p.x > 0 else "shoulder.r": s}
                return w
            if p.z >= zs:
                t = sm((p.z - zs) / max(zc - zs, 0.05))
                return {"spine": 1 - t, "chest": t}
            t = sm((p.z - zh) / max(zs - zh, 0.05))
            return {"hips": 1 - t, "spine": t}
        t = sm((zh - p.z) / max(zh - zk, 0.05))
        leg = min(0.80, t * 1.25) * sm((abs(p.x) + 0.035) / 0.15)
        return {"hips": 1 - leg, "upperleg.l" if p.x > 0 else "upperleg.r": leg}

    zsh = J["upperarm.l"][0].z
    waist = zh + 0.045
    prof = [(zn + 0.045, 0.066, 0.072), (zn + 0.005, 0.092, 0.088), (zsh + 0.018, sw * 0.72 * m, 0.102 * m),
            (zsh - 0.030, (sw - 0.012) * m, 0.124 * m), (zsh - 0.10, (sw + 0.000) * m, 0.142 * bulk),
            (zc - 0.03, (sw - 0.010) * m, 0.142 * bulk), (zs, max(0.150, sw * 0.80) * m, 0.126 * bulk),
            (waist, max(0.142, sw * 0.74) * m, 0.116 * bulk * (1 + (bulk - 1) * .6)), (zh - 0.03, max(0.168, sw * 0.80) * bulk, 0.140 * bulk),
            ((zh + hem) / 2, 0.202 * bulk, 0.182 * bulk), (hem, 0.232 * bulk, 0.214 * bulk)]

    def fold_at(z, th):
        flat = 1 - 0.80 * bell(math.atan2(math.sin(th), math.cos(th)), 0, .26)      # frente abotoada fica lisa
        x = th / TAU
        f = 0.0
        if z < waist:
            k = sm((waist - z) / max(waist - hem, .05))
            f += (0.014 + 0.022 * k) * k * (ridge(x * 11 + .35 * math.sin(th * 2 + 1)) - .62)
            f += 0.006 * bell(z, waist - .045, .035) * (ridge(x * 19) - .6)
        else:
            f += 0.010 * bell(z, waist + .062, .034)
            f += 0.013 * bell(z, waist + .052, .044) * (ridge(x * 17 + (z - waist) * 6) - .6)
            side = sm((abs(math.sin(th)) - .35) / .5)
            f += 0.012 * side * bell(z, zsh - .13, .075) * (ridge((z - zsh) * 15 + abs(math.sin(th)) * 1.1 - math.cos(th) * .5) - .6)
        return f * flat

    def ring_at(z, grow=1.0):
        for (z0, a0, b0), (z1, a1, b1) in zip(prof, prof[1:]):
            if z0 >= z >= z1:
                t = (z0 - z) / max(z0 - z1, 1e-4)
                a, b = a0 + (a1 - a0) * t, b0 + (b1 - b0) * t
                break
        else:
            a, b = prof[-1][1], prof[-1][2]
        # dobras: pregas que nascem no cinto e abrem na barra; pano que sobra e franze logo
        # acima do cinto; repuxado em diagonal saindo da axila
        out = []
        for k in range(N):
            th = TAU * k / N
            f = fold_at(z, th)
            front = 1 + f / max(a, b)
            out.append(V((a * grow * front * math.sin(th), cy - b * grow * front * math.cos(th), z)))
        return out

    def surf(z, th, grow=1.0):
        r = ring_at(z, grow)
        u = (th / TAU * N) % N
        k = int(u)
        return r[k].lerp(r[(k + 1) % N], u - k)

    def paint(p):
        if p.z < hem + 0.13 * (zh - hem) / 0.4:
            return dark
        if p.z > zn - 0.13:
            return dark if look.get("yoke", True) else coat
        th = math.atan2(p.x / 0.21, -(p.y - cy) / 0.16)
        shade = 0.40 * (1 - sm(abs(p.z - waist) / 0.07))          # sombra do cinto
        shade += 0.35 * sm((abs(p.x) - sw * 0.75) / 0.06) * sm((p.z - zs) / 0.08) * sm((zsh - .02 - p.z) / .06)   # debaixo do braço
        shade += max(0.0, min(.55, -fold_at(p.z, th) / .008 * .62))       # fundo da dobra
        return mix(coat, mix(dark, col("#0c1020"), .25), min(0.75, shade))

    top_z = zn + 0.045
    zs_list = [top_z + (hem - top_z) * i / 46 for i in range(47)]
    B.loft([ring_at(z) for z in zs_list], paint, torso_w)
    # forro visto por baixo da barra
    B.loft([ring_at(hem), ring_at(hem + 0.02, 0.93), ring_at(zh - 0.05, 0.86)], mix(dark, col("#000000"), .4), torso_w)

    def band(z0, z1, color, grow=1.016):
        n = max(2, int((z1 - z0) / .012) + 1)
        rows = [ring_at(z1 + (z0 - z1) * i / n, grow) for i in range(n + 1)]
        B.loft([ring_at(z1, 1.0)] + rows + [ring_at(z0, 1.0)], color, torso_w)

    def diamonds(z, count, size, color, inner, gap=None):
        for i in range(count):
            th = TAU * i / count
            if gap and abs(math.atan2(math.sin(th), math.cos(th))) < gap:
                continue
            c = surf(z, th, 1.022)
            side = (surf(z, th + 0.05, 1.022) - surf(z, th - 0.05, 1.022)).normalized()
            up = (surf(z + 0.02, th, 1.022) - surf(z - 0.02, th, 1.022)).normalized()
            B.diamond(c, side, up, side.cross(up), size, color, inner, torso_w)

    hz = hem + 0.085
    plain = look.get("plain")
    if plain:
        band(hem + .030, hem + .058, trim)
        band(hem + .062, hem + .070, dark)
        for i in range(40):
            th = TAU * (i + .5) / 40
            B.diamond(surf(hem + .044, th, 1.024), (surf(hem + .044, th + .05) - surf(hem + .044, th - .05)).normalized(), V((0, 0, 1)),
                      V((math.sin(th), -math.cos(th), 0)), .008, dark, accent, torso_w)
        for sg in (-1, 1):       # bolsos chapados
            for k in range(2):
                rows = [[surf(waist - .075 - dz, sg * (.52 + dx), 1.03 + .012 * k) for dx in (-.26, -.13, 0, .13, .26)] for dz in ((0, .05, .10) if k == 0 else (-.012, .012, .034))]
                B.loft(rows if sg > 0 else [q[::-1] for q in rows], mix(coat, dark, .25 + .4 * k), torso_w, closed=False)
    band(hz + 0.038, hz + 0.055, accent) if not plain else None
    if not plain:
        band(hz - 0.055, hz - 0.038, accent)
        diamonds(hz, 22, 0.028, trim, accent)
        band(zn - 0.150, zn - 0.125, trim)
        band(zn - 0.167, zn - 0.155, accent)
    # painel da frente com losangos
    for side_th in (() if plain else (-0.17, 0.17)):
        steps = 30
        rows = []
        for i in range(steps + 1):
            z = zn - 0.17 + (hz + 0.06 - (zn - 0.17)) * i / steps
            rows.append([surf(z, side_th - 0.03, 1.03), surf(z, side_th + 0.03, 1.03)])
        B.loft(rows, trim, torso_w, closed=False)
    z = zh - 0.06
    while z > hz + 0.10 and not plain:
        c = surf(z, 0.0, 1.035)
        B.diamond(c, V((1, 0, 0)), V((0, 0, 1)), V((0, -1, 0)), 0.030, trim, accent, torso_w)
        z -= 0.095
    # barra de pele
    B.fur(ring_at(hem + 0.005, 1.02), lambda p: V((p.x, p.y - cy, -0.15)), fur, torso_w,
          length=0.052 * look.get("furry", 1.0), width=0.021, count=int(54 * bulk), droop=0.9, layers=1)
    # costura pespontada na pala, ao lado do painel e acima da barra
    thread = mix(trim, col("#ffffff"), .25)

    def stitch(z, th, vertical=False):
        c = surf(z, th, 1.024)
        side = (surf(z, th + 0.05, 1.024) - surf(z, th - 0.05, 1.024)).normalized()
        up = (surf(z + 0.015, th, 1.024) - surf(z - 0.015, th, 1.024)).normalized()
        a_, b_ = (up * 0.011, side * 0.0028) if vertical else (side * 0.011, up * 0.0028)
        n_ = side.cross(up) * 0.004
        B.add([c + a_ + b_ + n_, c - a_ + b_ + n_, c - a_ - b_ + n_, c + a_ - b_ + n_], [(0, 1, 2, 3)], thread, torso_w)

    for i in range(34):
        stitch(zn - 0.182, TAU * i / 34)
        stitch(hz + 0.072, TAU * i / 34)
    z = zn - 0.20
    while z > hz + 0.09:
        for th in (-0.27, 0.27):
            stitch(z, th, True)
        z -= 0.034
    # presilhas de osso com alça de couro
    for z in (zn - 0.215, zn - 0.285, zn - 0.355):
        if z < waist + 0.05:
            continue
        c = surf(z, 0.0, 1.035)
        B.tube([c + V((-0.050, 0.006, 0)), c + V((0, -0.006, 0)), c + V((0.050, 0.006, 0))], 0.005, col("#3d281b"), torso_w, seg=5)
        B.tube([c + V((-0.026, -0.010, 0.004)), c + V((0, -0.014, 0)), c + V((0.026, -0.010, -0.004))], [0.006, 0.010, 0.006], col("#e8dcc0"), torso_w, seg=7)
    # cinto
    if look.get("belt"):
        belt = col(look["belt"])
        hipw = {"hips": 1.0}
        B.kind = "leather"

        def flat_ring(z, grow):
            return [V((x_.x, x_.y, z)) for x_ in (V(((sw_ * grow) * math.sin(TAU * k / N), cy - (sd_ * grow) * math.cos(TAU * k / N), 0)) for k in range(N))]
        sw_ = max(abs(q.x) for q in ring_at(waist)) + .004
        sd_ = max(abs(q.y - cy) for q in ring_at(waist)) + .004
        B.loft([flat_ring(waist + dz, g_) for dz, g_ in ((.030, 1.0), (.028, 1.045), (.020, 1.055), (-.020, 1.055), (-.028, 1.045), (-.030, 1.0))], belt, hipw)
        for dz in (0.021, -0.021):
            for i in range(44):
                th = TAU * i / 44
                q = V((sw_ * 1.062 * math.sin(th), cy - sd_ * 1.062 * math.cos(th), waist + dz))
                t_ = V((math.cos(th), math.sin(th), 0)) * .0075
                B.add([q - t_ - V((0, 0, .0016)), q + t_ - V((0, 0, .0016)), q + t_ + V((0, 0, .0016)), q - t_ + V((0, 0, .0016))], [(0, 1, 2, 3)], mix(belt, col("#e8d9bb"), .5), hipw)

        def on_belt(th, dz=0.0, out=0.0):
            q = V((sw_ * 1.06 * math.sin(th), cy - sd_ * 1.06 * math.cos(th), waist + dz))
            n_ = V((math.sin(th) / sw_, -math.cos(th) / sd_, 0)).normalized()
            up_ = V((0, 0, 1))
            return q + n_ * out, Matrix((up_.cross(n_) * -1, n_, up_)).transposed()
        c, _ = on_belt(0, 0, .010)
        metal = col(look.get("metal", "#c9ccd2"))
        B.kind = "cloth"
        if look.get("round_buckle"):
            for rad, dy, clr in ((.047, 0, metal), (.036, -.006, mix(metal, col("#2a1d10"), .45)), (.027, -.010, metal), (.010, -.016, mix(metal, col("#ffffff"), .3))):
                B.ball(c + V((0, dy, 0)), rad, clr, hipw, seg=20, rings=6, squash=(1, .22, 1))
        else:
            loop = [(-.032, .032), (.032, .032), (.032, -.032), (-.032, -.032), (-.032, .032)]
            B.tube([c + V((x_, -.004, z_)) for x_, z_ in loop], .0065, metal, hipw, seg=6)
            B.tube([c + V((-.030, -.010, 0)), c + V((.024, -.012, 0))], .0045, metal, hipw, seg=6)
        hide, flap = col("#7a5236"), col("#64412a")
        for th, size in look.get("pouches", ((.95, (.040, .024, .044)),)):
            q, bs = on_belt(th, -.045, size[1])
            B.box(q, bs, size, hide, hipw, flap)
        if look.get("teeth"):
            for th in (-.95, -.78, -.61, -.44):
                q, bs = on_belt(th, -.020, .010)
                B.tube([q, q + V((0, 0, -.035))], .006, belt, hipw, seg=5)
                B.tube([q + V((0, 0, -.030)), q + V((0, 0, -.045))], .013, metal, hipw, seg=8)
                B.tube([q + V((0, 0, -.044)), q + V((0, 0, -.080)), q + V((.006, -.004, -.112)), q + V((.016, -.006, -.132))], [.0125, .0125, .008, .002], col("#efe4ca"), hipw, seg=8)
        elif look.get("knife", True):
            q, bs = on_belt(-.80, .020, .014)
            B.tube([q + V((0, 0, .055)), q + V((0, 0, 0))], [.013, .011], col("#e8dcc0"), hipw, seg=8)
            B.kind = "leather"
            B.tube([q + V((0, 0, .006)), q + V((-.003, 0, -.008))], .018, col("#2b1d14"), hipw, seg=8)
            B.tube([q, q + V((-.008, -.004, -.075)), q + V((-.016, -.006, -.150))], [.018, .017, .006], col("#5a3b28"), hipw, seg=8)
        if look.get("harness"):
            lth = col(look.get("strap", "#6b4529"))

            def run_(stops, width, grow=1.05, steps=22):
                pth, nrm = [], []
                for i in range(steps + 1):
                    u = i / steps * (len(stops) - 1)
                    k = min(int(u), len(stops) - 2)
                    z_ = stops[k][0] + (stops[k + 1][0] - stops[k][0]) * (u - k)
                    t_ = stops[k][1] + (stops[k + 1][1] - stops[k][1]) * (u - k)
                    q = surf(z_, t_, grow)
                    pth.append(q)
                    nrm.append((surf(z_, t_ + .06, grow) - surf(z_, t_ - .06, grow)).cross(surf(z_ + .01, t_, grow) - surf(z_ - .01, t_, grow)).normalized())
                if nrm[0].dot(pth[0] - V((0, cy, pth[0].z))) < 0:
                    nrm = [-n_ for n_ in nrm]
                B.strap(pth, nrm, width, lth, torso_w)
            hi = zn - .012
            for sg in (-1, 1):
                run_([(waist + .02, sg * .62), (zc, sg * .66), (zsh - .03, sg * .80), (zsh + .022, sg * 1.25), (hi, sg * 1.57), (zsh + .022, sg * 1.95), (zsh - .03, sg * 2.35)], .017)
                run_([(zsh - .03, sg * 2.35), (zc, math.pi * sg), (waist + .02, sg * (math.pi + .75))], .017, 1.055 + .012 * (sg > 0))
            run_([(zsh - .075, -.74), (zsh - .075, .74)], .013, 1.062, 12)
            if look["harness"] == "bandoleira":
                run_([(zsh - .035, .72), (zc - .02, .1), (waist + .03, -.60)], .021, 1.085, 18)
                q = surf(zc + .02, .20, 1.13)
                B.box(q, Matrix(((1, 0, 0), (0, -1, 0), (0, 0, 1))).transposed(), (.022, .012, .026), metal, torso_w)
    B.kind = old_kind
    return surf, torso_w


def sleeves(B, look, mittens=True):
    J = B.J
    coat, dark, trim, accent, fur = (col(look[k]) for k in ("coat", "dark", "trim", "accent", "fur"))
    g = 1 + (look.get("bulk", 1.0) - 1) * 0.7
    for s, sign in (("l", 1), ("r", -1)):
        sh, el = J["upperarm." + s][0] + V((-sign * 0.012, 0, -0.040)), J["lowerarm." + s][0]
        wr, tip = J["hand." + s]
        up, lo, hd = "upperarm." + s, "lowerarm." + s, "hand." + s
        axis, fore = (el - sh).normalized(), (wr - el).normalized()
        bend = (axis + fore).normalized()

        def w(p, sh=sh, el=el, up=up, lo=lo, s=s, axis=axis, bend=bend):
            t = (p - el).dot(bend)
            if t < -0.07:
                k = sm(1 - ((p - sh).dot(axis) + 0.03) / 0.09)
                return {up: 1 - 0.55 * k, "shoulder." + s: 0.35 * k, "chest": 0.20 * k}
            k = sm((t + 0.07) / 0.14)
            return {up: 1 - k, lo: k}

        # ombro redondo (deltoide), braço, dobras no cotovelo, antebraço
        pts = [sh - axis * 0.040 - V((sign * 0.075, 0, 0)), sh - axis * 0.034 - V((sign * 0.036, 0, 0)), sh - axis * 0.006, sh.lerp(el, 0.14),
               sh.lerp(el, 0.36), sh.lerp(el, 0.60), sh.lerp(el, 0.78), sh.lerp(el, 0.88), sh.lerp(el, 0.96), el.lerp(wr, 0.08),
               el.lerp(wr, 0.20), el.lerp(wr, 0.45), el.lerp(wr, 0.70), el.lerp(wr, 0.90)]
        radii = [r * g for r in (0.040, 0.060, 0.066, 0.068, 0.062, 0.056, 0.052, 0.058, 0.050, 0.056, 0.050, 0.051, 0.046, 0.050)]

        def tone(p, el=el):
            near = 1 - sm((p - el).length / 0.12)
            inner = sm((0.02 - (p.x - el.x) * sign) / 0.09)
            return mix(coat, mix(dark, col("#0c1020"), .25), min(.7, 0.30 * near + 0.38 * inner))

        B.kind = look.get("stuff", "cloth")
        inn = -math.pi / 2 * sign          # lado de dentro do braço

        def fold(u, g):
            f = 0.0135 * bell(u, .60, .115) * (ridge(u * 12 + .55 * math.cos(g - inn)) - .62) * (.55 + .45 * math.cos(g - inn))
            f += 0.0095 * bell(u, .86, .080) * (ridge(u * 21 + .30 * math.cos(g + .8)) - .6)
            f += 0.0065 * bell(u, .36, .20) * (ridge(u * 5 + g / TAU) - .6)
            return f + 0.006 * bell(u, .88, .05)
        B.limb(pts, radii, tone, w, seg=22, rings=44, fold=fold, deep=mix(dark, col("#0c1020"), .3))

        # junta do ombro: enche o vão quando o braço levanta
        B.ball(sh + V((-sign * 0.036, .006, -0.016)), 0.050 * g, coat, {"shoulder." + s: 0.6, "chest": 0.4}, seg=12, rings=8)

        def cuffband(a0, b0, t0, t1, r, clr):
            B.tube([a0.lerp(b0, t0), a0.lerp(b0, t1)], r * g, clr, w, seg=16, caps=False)

        cuffband(sh, el, 0.33, 0.57, 0.0680, dark)
        cuffband(sh, el, 0.315, 0.345, 0.0705, trim)
        cuffband(sh, el, 0.555, 0.585, 0.0665, trim)
        if look.get("patch"):
            B.kind = "leather"
            B.ball(el + V((sign * .012, .030, 0)), .046, col("#6b4529"), {up: .5, lo: .5}, seg=14, rings=8, squash=(.75, .75, 1.15))
            B.kind = "cloth"
        u = axis.orthogonal().normalized()
        v = axis.cross(u)
        for k in range(0 if look.get("bare") else 9):
            n = u * math.cos(TAU * k / 9) + v * math.sin(TAU * k / 9)
            B.diamond(sh.lerp(el, 0.45) + n * 0.0690 * g, axis.cross(n), axis, n, 0.017, trim, accent, w)
        u = fore.orthogonal().normalized()
        v = fore.cross(u)
        c = el.lerp(wr, 0.90)
        cuff = [c + (u * math.cos(TAU * k / 16) + v * math.sin(TAU * k / 16)) * 0.049 * g for k in range(16)]
        B.fur(cuff, lambda p, c=c, d=fore: (p - c).normalized() + d * 0.7, fur, {lo: 1.0},
              length=0.040 * look.get("furry", 1.0), width=0.020, count=24, layers=1)
        if not mittens:
            continue
        # luva: palma, dedos juntos dobrados, polegar para a frente, punho bordado
        way = (tip - wr).normalized()
        front = (V((0, -1, 0)) - way * V((0, -1, 0)).dot(way)).normalized()
        flat = way.cross(front)
        basis = Matrix((front, flat, way)).transposed()
        glove(B, wr, way, front, flat, sign, hd, col(look.get("mitten", "#5b3d2a")), basis)


def glove(B, wr, way, front, flat, sign, hd, clr, basis, bare=False):
    """mão anatômica meio fechada: palma, quatro dedos com juntas, polegar, punho da luva"""
    old, B.kind = B.kind, "skin" if bare else "leather"
    low = mix(clr, col("#0c0a0a"), .35)
    h = {hd: 1.0}
    inn = V((-sign, 0, 0))
    inn = (inn - way * inn.dot(way)).normalized()
    B.limb([wr - way * .012, wr + way * .030, wr + way * .070, wr + way * .098], [.030, .036, .040, .034], clr, h, seg=16, rings=10,
           fold=lambda u, g: (-.013 * abs(math.sin(g)) * sm(u * 2)) + .0025 * bell(u, .1, .12) * (ridge(u * 16) - .5))
    for i, (off, ln) in enumerate(((.029, .92), (.010, 1.0), (-.010, .96), (-.028, .80))):
        k0 = wr + way * (.084 - .003 * abs(i - 1)) + front * off
        a = k0 + (way * .031 + inn * .004) * ln
        b = a + (way * .021 + inn * .013) * ln
        e = b + (way * .010 + inn * .017) * ln
        B.tube([k0 - way * .014, k0, k0.lerp(a, .5), a, a.lerp(b, .5), b, e, e + (e - b) * .25],
               [.0115, .0135, .0118, .0128, .0112, .0118, .0098, .0045], lambda p, k0=k0: mix(clr, low, sm((p - k0).dot(way) / .09) * .8), h, seg=9)
    t0 = wr + way * .026 + front * .026
    B.tube([t0, t0 + way * .022 + front * .017, t0 + way * .046 + front * .022 + inn * .006, t0 + way * .064 + front * .018 + inn * .012, t0 + way * .070 + front * .016 + inn * .014],
           [.0145, .0155, .0135, .0115, .005], clr, h, seg=9)
    B.kind = old


def legs(B, look, boots=True):
    J = B.J
    pants, boot, sole, trim, accent, fur = col(look["pants"]), col(look["boot"]), col("#2c2420"), col(look["trim"]), col(look["accent"]), col(look["fur"])
    deep = mix(boot, col("#140d0a"), .45)
    g = 1 + (look.get("bulk", 1.0) - 1) * 0.5
    robe = look.get("hem", 0.05) < 0
    fat = 1.14
    for s in ("l", "r"):
        hip, kn = J["upperleg." + s][0], J["lowerleg." + s][0]
        an, ball = J["foot." + s][0], J["toes." + s][0]
        toe = J["toes." + s][1]
        up, lo, ft, ts = "upperleg." + s, "lowerleg." + s, "foot." + s, "toes." + s

        def w(p, kn=kn, up=up, lo=lo):
            k = sm((kn.z + 0.07 - p.z) / 0.14)
            return {up: 1 - k, lo: k}

        # coxa, joelho com dobras, panturrilha (manto comprido esconde tudo)
        if not robe:
            B.kind = "cloth"
            B.limb([hip + V((0, 0, 0.02)), hip.lerp(kn, 0.35), hip.lerp(kn, 0.70), hip.lerp(kn, 0.92), kn.lerp(an, 0.08), kn.lerp(an, 0.30)],
                   [r * g * 1.05 for r in (0.074, 0.070, 0.062, 0.061, 0.060, 0.053)], pants, w, seg=16, rings=24,
                   fold=lambda u, a_: .010 * bell(u, .74, .15) * (ridge(u * 13 + .4 * math.cos(a_)) - .6), deep=mix(pants, col("#000000"), .5))
            if look.get("patch"):
                B.kind = "leather"
                B.ball(kn + V((0, -.030, .012)), .050, col("#6b4529"), w, seg=14, rings=8, squash=(.92, .72, 1.15))
        if not boots:
            continue
        t0 = 0.52 if robe else 0.13
        B.kind = "leather"

        def bw(p, an=an, lo=lo, ft=ft):
            k = sm((an.z + 0.045 - p.z) / 0.08)
            return {lo: 1 - k, ft: k}

        tb = [t0] + [t for t in (0.38, 0.55, 0.74, 0.88, 1.0, 1.12) if t > t0]
        B.limb([kn.lerp(an, t) for t in tb], [r * g * fat for r in (0.062, 0.064, 0.060, 0.051, 0.049, 0.052, 0.050)[-len(tb):]],
               lambda p: mix(boot, deep, 0.6 * sm((an.z + 0.12 - p.z) / 0.10)), bw, seg=18, rings=22,
               fold=lambda u_, a_: .0085 * bell(u_, .78, .15) * (ridge(u_ * 9 + .25 * math.cos(a_)) - .6), deep=deep, caps=False)
        d = (an - kn).normalized()
        u = d.orthogonal().normalized()
        v = d.cross(u)
        top = kn.lerp(an, t0)
        if not robe:
            ring = [top + (u * math.cos(TAU * k / 16) + v * math.sin(TAU * k / 16)) * 0.064 * g * fat for k in range(16)]
            B.fur(ring, lambda p, c=top: (p - c).normalized() + V((0, 0, -0.5)), fur, {lo: 1.0}, length=0.046, width=0.023, count=26, layers=1)
        # faixa bordada e tiras de couro cruzadas na canela
        if not robe:
            for a, clr in ((0.40, deep), (0.47, trim)):
                B.tube([kn.lerp(an, a - .02), kn.lerp(an, a + .02)], .0685 * g * fat, clr, {lo: 1.0}, seg=18, caps=False)
        for turn in (1, -1):
            wrap = []
            for i in range(17):
                t = i / 16
                ang = turn * t * TAU * 1.5
                r = (0.0655 - 0.0135 * sm(t * 1.3)) * g * fat
                wrap.append(kn.lerp(an, (0.60 if robe else 0.50) + (0.34 if robe else 0.44) * t) + (u * math.cos(ang) + v * math.sin(ang)) * r)
            B.tube(wrap, 0.0060, col(look.get("lace", "#c9b48a")), bw, seg=6)
        # pé: calcanhar, peito do pé, bico arredondado, sola
        length = an.y - toe.y
        way = V((toe.x - an.x, toe.y - an.y, 0)).normalized()
        side = V((-way.y, way.x, 0))

        def fw(p, ball=ball, ft=ft, ts=ts):
            k = sm((ball.y + 0.03 - p.y) / 0.06)
            return {ft: 1 - k, ts: k}

        rings, soles = [], []
        L = min(max(0.150, length + 0.01), 0.172)
        for t, rx, h in ((-0.40, 0.024, 0.045), (-0.33, 0.040, 0.075), (-0.10, 0.050, 0.150), (0.20, 0.048, 0.118), (0.48, 0.051, 0.076),
                         (0.76, 0.052, 0.060), (0.95, 0.042, 0.050), (1.04, 0.021, 0.036)):
            c = V((an.x, an.y, 0)) + way * L * t
            rx *= 1.10
            rings.append([c + side * rx * g * math.cos(TAU * k / 14) * (1.0 if math.sin(TAU * k / 14) < 0.2 else 0.92)
                          + V((0, 0, 0.012 + (h * g - 0.012) * (0.5 + 0.5 * math.sin(TAU * k / 14)))) for k in range(14)])
            soles.append([c + side * (rx * g + 0.006) * x + V((0, 0, z)) for x, z in ((-1, 0.0), (-1, 0.024), (1, 0.024), (1, 0.0))])
        B.loft(rings, lambda p: mix(boot, deep, 0.7 * sm((0.05 - p.z) / 0.04)), fw, True, True)
        B.loft(soles, sole, fw, True, True)
        B.kind = "cloth"


def hood(B, look, c, r, open_deg=62, ruff=1.0, color=None):
    """capuz em volta de `c` com a abertura para a frente (-Y) e a gola de pele na borda"""
    coat = col(color or look["coat"])
    dark, trim, accent, fur = (col(look[k]) for k in ("dark", "trim", "accent", "fur"))
    R = V((r * 1.10, r * 1.16, r * 1.16))
    N, M = 32, 14
    a0 = math.radians(open_deg)

    def pt(a, t, g=1.0):
        # a = ângulo a partir do eixo da frente; t = volta
        back = max(0.0, -math.cos(a))
        return c + V((R.x * math.sin(a) * math.cos(t) * g,
                      -R.y * math.cos(a) * g + back * r * 0.16,
                      R.z * math.sin(a) * math.sin(t) * g + back * r * 0.10))

    head = lambda p: {"head": 1.0} if p.z > c.z - r * 0.75 else {"head": 0.55, "neck": 0.45}
    B.kind = look.get("stuff", "cloth")

    def crease(i, k):          # gomos de costura e pano que cai na nuca
        a, t = i / M, TAU * k / N
        low = sm((-math.sin(t) - .1) / .6)
        return 1 - .020 * bell(math.cos(t), 0, .10) + low * .030 * (ridge(a * 5) - .6)
    rings = [[pt(a0 + (math.pi - a0) * i / M, TAU * k / N, crease(i, k)) for k in range(N)] for i in range(M + 1)]
    B.loft(rings, lambda p: mix(coat, dark, .35 * sm((c.z - p.z) / (r * 1.1))), head)
    B.kind = "cloth"
    B.loft([[pt(a0 + (math.pi - a0) * i / M, TAU * k / N, 0.945) for k in range(N)] for i in range(M // 2)], dark, head)
    band = [[pt(a0 + d, TAU * k / N, 1.02) for k in range(N)] for d in (0.14, 0.27)]
    B.loft(band, trim, head)
    for k in range(0, N, 3):
        t = TAU * k / N
        p = pt(a0 + 0.42, t, 1.022)
        side = (pt(a0 + 0.42, t + 0.05) - pt(a0 + 0.42, t - 0.05)).normalized()
        up = (pt(a0 + 0.3, t) - pt(a0 + 0.54, t)).normalized()
        n = (p - c).normalized()
        B.diamond(p, side, up, n, 0.022, accent, trim, head)
    seam = [pt(a0 + (math.pi * 1.0 - a0) * i / 12, math.pi / 2, 1.012) for i in range(13)] + [pt(math.pi - 0.75 * i / 5, -math.pi / 2, 1.012) for i in range(1, 6)]
    B.tube(seam, 0.0085, trim, head, seg=6)
    for q in (seam[6], seam[8], seam[10], seam[12]):
        n = (q - c).normalized()
        B.diamond(q + n * .006, V((1, 0, 0)), V((1, 0, 0)).cross(n), n, 0.021, trim, accent, head)
    ring = [pt(a0, TAU * k / N, 1.01) for k in range(N)]
    B.fur(ring, lambda p: (p - c) + V((0, -0.09, 0)), fur, head, length=0.056 * ruff, width=0.026, count=int(46 * min(ruff, 1.3)), layers=2)


def mantle(B, look, size=1.0, layers=2):
    """gola grande de pele que assenta nos ombros: forro fechado e fileiras de mechas por cima"""
    J = B.J
    zn, sh = J["neck"][0].z, J["upperarm.l"][0]
    fur = col(look["fur"])
    m = 1 + (look.get("bulk", 1.0) - 1) * 0.55
    reach = (sh.x + 0.002 + 0.020 * layers) * m * min(size, 1.08)

    def at(u, th, lift=0.0):
        a, b = 0.078 + (reach - 0.078) * u, 0.088 + (0.172 * m - 0.088) * u
        z = zn + 0.064 - 0.060 * u - 0.05 * u * u * layers * 0.6 - 0.055 * u * math.cos(th) ** 2
        return V((a * math.sin(th), 0.004 - b * math.cos(th), z + lift))

    def w(p):
        k = sm((abs(p.x) - sh.x * 0.55) / (sh.x * 0.8)) * 0.55
        return {"chest": 1 - k, "shoulder.l" if p.x > 0 else "shoulder.r": k} if k > 0 else {"chest": 1.0}

    B.loft([[at(u, TAU * k / 28) for k in range(28)] for u in (0, .33, .66, 1.0)], mix(fur, col("#6f82a8"), .40), w)
    rows = 3 + layers
    for r in range(rows, -1, -1):
        u = r / rows
        count = int(22 + 22 * u)
        for i in range(count):
            th = TAU * (i + 0.5 * (r % 2) + B.rnd.uniform(-.2, .2)) / count
            p = at(u, th, 0.010)
            o = V((math.sin(th), -math.cos(th), 0))
            tone = mix(fur, col("#ffffff"), B.rnd.uniform(0, .45)) if B.rnd.random() > .28 else mix(fur, col("#8fa3c6"), .32)
            B.lock(p, o + V((B.rnd.uniform(-.2, .2), B.rnd.uniform(-.2, .2), -0.25 - 0.45 * u)), 0.068 * size * B.rnd.uniform(.85, 1.2),
                   0.023 * B.rnd.uniform(.85, 1.15), tone, w, o * 0.6 + V((0, 0, 1)), curl=0.3 + 0.25 * u)


def collar(B, look, size=1.0):
    """gola gorda de pele em volta do pescoço"""
    J = B.J
    zn, sh = J["neck"][0].z, J["upperarm.l"][0]
    a, b = .118 * size, .112 * size
    ring = [V((a * math.sin(TAU * k / 28), .006 - b * math.cos(TAU * k / 28), zn + .020 + .020 * math.cos(TAU * k / 28) * -1)) for k in range(28)]
    B.fur(ring, lambda p: (p - V((0, .006, zn - .02))), col(look["fur"]), {"chest": .8, "neck": .2}, length=.060 * size, width=.034 * size, count=42, layers=3)


def capelet(B, look, size=1.0):
    """capinha de pano sobre os ombros, bordada e com barra de pele"""
    J = B.J
    zn, sh = J["neck"][0].z, J["upperarm.l"][0]
    m = 1 + (look.get("bulk", 1.0) - 1) * 0.55
    coat, dark, trim, accent = (col(look[k]) for k in ("coat", "dark", "trim", "accent"))
    reach = (sh.x + .062) * m * size

    def at(u, th, lift=0.0):
        a, b = .082 + (reach - .082) * sm(u * .5 + .1 * u) * 1.85 if False else .082 + (reach - .082) * math.sin(u * math.pi / 2), .092 + (.176 * m * size - .092) * math.sin(u * math.pi / 2)
        z = zn + .052 - .150 * u ** 1.9 - .035 * u * math.cos(th) ** 2
        f = .007 * u * (ridge(th / TAU * 13) - .6)
        return V(((a + f + lift) * math.sin(th), .004 - (b + f + lift) * math.cos(th), z + lift))

    def w(p):
        k = sm((abs(p.x) - sh.x * .60) / (sh.x * .7)) * .62
        return {"chest": 1 - k, "shoulder.l" if p.x > 0 else "shoulder.r": k * .5, "upperarm.l" if p.x > 0 else "upperarm.r": k * .5} if k > 0 else {"chest": 1.0}
    N = 48
    B.loft([[at(i / 12, TAU * k / N) for k in range(N)] for i in range(13)], lambda p: coat, w)
    for u0, u1, clr, lf in ((.66, .84, dark, .004), (.64, .67, trim, .006), (.83, .86, trim, .006)):
        B.loft([[at(u0 + (u1 - u0) * i / 3, TAU * k / N, lf) for k in range(N)] for i in range(4)], clr, w)
    for i in range(26):
        th = TAU * i / 26
        n = (at(.75, th, .02) - at(.75, th)).normalized()
        side = (at(.75, th + .05) - at(.75, th - .05)).normalized()
        B.diamond(at(.75, th, .005), side, n.cross(side), n, .015, trim, accent, w)
    rim = [at(1.0, TAU * k / 40) for k in range(40)]
    B.fur(rim, lambda p: V((p.x, p.y, 0)).normalized() + V((0, 0, -.2)), col(look["fur"]), w, length=.050, width=.022, count=56, droop=.7, layers=1)


def lens_goggles(B, c, r, down=None):
    """óculos de couro com lente: na testa, ou nos olhos se vier a altura em `down`"""
    h = {"head": 1.0}
    z = down if down is not None else c.z + r * .50
    y = c.y - r * .80
    hide, brass = col("#4a3020"), col("#b8894a")
    B.kind = "leather"
    N = 24
    B.loft([[V((r * .80 * math.sin(TAU * k / N), c.y - r * .80 * math.cos(TAU * k / N), z + dz)) for k in range(N)] for dz in (-.014, .014)], hide, h)
    for s in (-1, 1):
        q = V((s * .037, y - .006, z))
        d = V((s * .22, -1, .10)).normalized()
        B.kind = "leather"
        B.tube([q - d * .022, q + d * .010], [.036, .033], hide, h, seg=16)
        B.kind = "cloth"
        B.tube([q + d * .008, q + d * .018], [.034, .031], brass, h, seg=16)
        B.ball(q + d * .016, .026, col("#7fb6cc") if s < 0 else col("#94c6d8"), h, seg=14, rings=6, squash=(1, .30, 1))
    B.tube([V((-.012, y - .012, z)), V((.012, y - .012, z))], .008, brass, h, seg=6)
    B.kind = "cloth"


def fur_hat(B, look, c, r):
    """gorro de pano com aba de pele e um fecho de osso"""
    h = {"head": 1.0}
    clr = col(look["coat"])
    B.loft([[c + V((r * k_ * math.cos(TAU * k / 24), r * 1.06 * k_ * math.sin(TAU * k / 24), z)) for k in range(24)]
            for z, k_ in ((0, 1.0), (.035, 1.02), (.070, .92), (.094, .66), (.106, .30), (.109, .04))], clr, h)
    for a in range(6):
        t = TAU * a / 6
        B.tube([c + V((r * k_ * math.cos(t), r * 1.06 * k_ * math.sin(t), z)) for z, k_ in ((.02, 1.03), (.070, .94), (.096, .66), (.111, .06))], .004, col(look["trim"]), h, seg=5)
    ring = [c + V((r * 1.02 * math.cos(TAU * k / 28), r * 1.10 * math.sin(TAU * k / 28), .006)) for k in range(28)]
    B.fur(ring, lambda p: V((p.x - c.x, p.y - c.y, 0)), col(look["fur"]), h, length=.040, width=.031, count=40, layers=3)
    B.ball(c + V((0, 0, .116)), .015, col("#efe4ca"), h, seg=10, rings=6)
    B.ball(c + V((0, -r * 1.36, .012)), .017, col("#9aa3ab"), h, seg=10, rings=5, squash=(1, .4, 1))


def goggles(B, c, r, up=False, face=None):
    """óculos de neve de osso, com a fenda"""
    bone_c, slit, strap = col("#d9cbab"), col("#1a1410"), col("#5a3b28")
    z = c.z + (r * 0.72 if up else r * 0.02)
    y = c.y - (r * 1.12 if up else r * 0.93)
    if face:
        y = c.y - face
    for s in (-1, 1):
        pts = [V((s * x, y + 0.45 * (x / 1.0) ** 2, z)) for x in (0.008, 0.05, 0.095)]
        B.tube(pts, [0.022, 0.029, 0.02], bone_c, {"head": 1.0}, seg=8)
        B.tube([p + V((0, -0.028, 0.0)) for p in pts], [0.004, 0.006, 0.004], slit, {"head": 1.0}, seg=5)
    k = math.sqrt(max(0.05, 1 - ((z - c.z) / (r * 1.16)) ** 2)) * 1.03
    for s in (-1, 1):
        arc = [V((s * 0.095, y + 0.004, z))]
        for d in (range(0) if face else range(50, 181, 13)):
            a = math.radians(d)
            arc.append(V((s * r * 1.10 * k * math.sin(a), c.y - r * 1.16 * k * math.cos(a) + max(0, -math.cos(a)) * r * .13, z)))
        if face:
            arc.append(V((s * 0.125, c.y - 0.02, z)))
        B.tube(arc, 0.009, strap, {"head": 1.0}, seg=5)


def scarf(B, c, r, color, eye_z):
    """lenço que cobre nariz e boca"""
    clr = col(color)
    N = 24
    rows = []
    for z, g in ((eye_z - 0.030, 0.84), (eye_z - 0.075, 0.94), (eye_z - 0.13, 0.74), (eye_z - 0.17, 0.60)):
        rows.append([V((r * 0.88 * g * math.sin(TAU * k / N), c.y - r * 0.98 * g * math.cos(TAU * k / N), z + 0.012 * math.cos(TAU * k / N * 3))) for k in range(N)])
    B.loft(rows, clr, lambda p: {"head": 0.7, "neck": 0.3})


def braids(B, c, r, hair, tie):
    h, t = col(hair), col(tie)
    zc = B.J["chest"][0].z
    for s in (-1, 1):
        top = V((s * r * 0.62, c.y - r * 0.72, c.z - r * 0.15))
        end = V((s * 0.105, -0.168, zc - 0.02))
        for i in range(17):
            u = i / 16
            p = top.lerp(end, u) + V((s * 0.012 * math.sin(u * math.pi), -0.02 * math.sin(u * math.pi), 0))
            w = {"head": 1.0} if i < 3 else ({"head": 0.45, "chest": 0.55} if i < 7 else {"chest": 1.0})
            B.ball(p + V((0.0085 * (-1) ** i, 0, 0)), 0.029 - 0.007 * u, mix(h, col("#000000"), .25 * (i % 2)), w, seg=10, rings=6, squash=(1, .9, 1.0))
        B.tube([end + V((0, 0, -0.02)), end + V((0, 0, -0.045))], 0.022, t, {"chest": 1.0}, seg=8)
        B.spike(end + V((0, 0, -0.04)), (0, 0, -1), 0.08, 0.02, h, {"chest": 1.0})


def amauti(B, look):
    """bolsa de colo nas costas com um bebê espiando, e a aba comprida atrás"""
    J = B.J
    zc, zh, zk = J["chest"][0].z, J["hips"][0].z, J["lowerleg.l"][0].z
    coat, dark, trim, fur = col(look["coat"]), col(look["dark"]), col(look["trim"]), col(look["fur"])
    chest = {"chest": 1.0}
    B.ball(V((0, 0.150, zc + 0.02)), 0.145, coat, chest, seg=14, rings=8, squash=(1.05, 0.82, 1.1))
    c = V((0.0, 0.22, zc + 0.25))
    B.ball(c, 0.078, col("#c98f6b"), chest, seg=12, rings=8)
    for s in (-1, 1):
        B.ball(c + V((s * 0.028, -0.072, 0.006)), 0.010, col("#241712"), chest, seg=6, rings=4)
        B.ball(c + V((s * 0.044, -0.062, -0.022)), 0.014, col("#d9716a"), chest, seg=6, rings=4)
    cap = [[c + V((0.092 * math.sin(a) * math.cos(TAU * k / 14), -0.092 * math.cos(a) + 0.008, 0.092 * math.sin(a) * math.sin(TAU * k / 14))) for k in range(14)]
           for a in (math.radians(d) for d in (68, 100, 132, 164, 180))]
    B.loft(cap, trim, chest)
    B.fur(cap[0], lambda p: (p - c) + V((0, -0.04, 0)), fur, chest, length=0.04, width=0.016, count=20, layers=1)
    rim = [V((0.118 * math.sin(TAU * k / 20), 0.175 - 0.085 * math.cos(TAU * k / 20), zc + 0.155)) for k in range(20)]
    B.tube(rim + [rim[0]], 0.016, dark, chest, seg=6, caps=False)
    # aba de trás
    rows = []
    for u in (0.0, 0.35, 0.7, 1.0):
        z = zh - 0.02 + (zk - 0.14 - (zh - 0.02)) * u
        w = 0.115 * (1 - 0.30 * u * u)
        y = 0.172 + 0.110 * u
        rows.append([V((w * k, y - 0.03 * k * k, z + 0.04 * k * k * u)) for k in (-1, -0.5, 0, 0.5, 1)])
    B.loft(rows, lambda p: dark if p.z < zk + 0.02 else coat, {"hips": 1.0}, closed=False)
    for sx in (0, -1):
        B.tube([r_[sx] + V((0, 0.004, 0)) for r_ in rows], 0.008, trim, {"hips": 1.0}, seg=6)
    for i in range(4):
        z = zh - 0.10 - 0.075 * i
        u = (zh - 0.02 - z) / (zh - 0.02 - (zk - 0.14))
        B.diamond(V((0, 0.180 + 0.110 * u, z)), V((1, 0, 0)), V((0, 0, 1)), V((0, 1, 0)), 0.026, trim, col(look["accent"]), {"hips": 1.0})
    B.fur(rows[-1] + rows[-1][::-1], lambda p: V((p.x, 0.3, -1)), fur, {"hips": 1.0}, length=0.05, width=0.02, count=16, layers=1)


def backpack(B, look, roll=True):
    """mochila de couro com aba, bolsinhas, alças e saco de dormir enrolado"""
    zc = B.J["chest"][0].z
    chest = {"chest": 1.0}
    hide, flap, strap = col("#7a5236"), col("#64412a"), col("#3d281b")
    bs = Matrix(((-1, 0, 0), (0, 1, 0), (0, 0, 1))).transposed()
    k_ = 1.0 if roll else .80
    B.box(V((0, 0.215, zc - .015)), bs, (.128 * k_, .064, .140 * k_), hide, chest, flap)
    for x in (-.062, .062):
        B.box(V((x * k_, .290, zc - .080)), bs, (.044 * k_, .022, .044 * k_), hide, chest, flap)
        pth = [V((x * k_, .286, zc + .120 * k_)), V((x * k_, .300, zc + .03)), V((x * k_, .302, zc - .03))]
        B.strap(pth, [V((0, 1, .1))] * 3, .011, strap, chest)
    if roll:
        z = zc + .175
        B.kind = "cloth"
        B.limb([V((-.200, .215, z)), V((0, .215, z)), V((.200, .215, z))], [.056, .058, .056], col("#c9b08a"), chest, seg=18, rings=24,
               fold=lambda u, g: .003 * (ridge(g / TAU * 5 + .3 * u) - .5), deep=col("#8a7350"))
        for s in (-1, 1):
            for rr in (.044, .028, .012):
                B.tube([V((s * .202, .215 + rr * math.cos(TAU * i / 14), z + rr * math.sin(TAU * i / 14))) for i in range(15)], .0045, col("#8a7350"), chest, seg=5, caps=False)
        B.kind = "leather"
        for x in (-.115, .115):
            B.tube([V((x - .013, .215, z)), V((x + .013, .215, z))], .064, strap, chest, seg=18)
        B.kind = "cloth"
        for x, clr in ((-.165, "#4a86b9"), (.165, "#c0392f")):
            B.ball(V((x, .230, zc - .150)), .030, col(clr), chest, seg=14, rings=8)
            B.tube([V((x, .230, zc - .120)), V((x * .85, .230, zc - .06))], .005, strap, chest, seg=5)


def fish_string(B):
    zh = B.J["hips"][0].z
    hips = {"hips": 1.0}
    for i, x in enumerate((-0.17, -0.235, -0.285)):
        y = -0.20 + 0.055 * i
        top = V((x, y, zh + 0.01))
        B.tube([top, top + V((0, -0.01, -0.07))], 0.005, col("#4a3020"), hips, seg=5)
        B.ball(top + V((0, -0.015, -0.17)), 0.04, col("#9fc3d6"), hips, seg=8, rings=6, squash=(0.8, 0.5, 2.4))
        B.spike(top + V((0, -0.015, -0.25)), (-0.4, 0, -1), 0.055, 0.022, col("#6f98b2"), hips)
        B.spike(top + V((0, -0.015, -0.25)), (0.4, 0, -1), 0.055, 0.022, col("#6f98b2"), hips)


def pickaxe(B):
    """picareta de gelo na mão direita, cabo no sentido do braço"""
    n0 = len(B.P)
    M = B.idle["hand.r"]
    wr, tip = M @ B.J["hand.r"][0], M @ B.J["hand.r"][1]
    g = wr.lerp(tip, .62) + V((.012, -.006, 0))
    hand = {"hand.r": 1.0}
    d = V((0, -.92, -.38)).normalized()
    a, b = g - d * .20, g + d * .34
    B.kind = "cloth"
    B.tube([a, g, b], [.017, .016, .019], col("#7a4f30"), hand, seg=10)
    B.kind = "leather"
    B.tube([g - d * .07, g + d * .07], .0195, col("#3d281b"), hand, seg=10)
    B.kind = "cloth"
    steel, edge = col("#6c757f"), col("#aeb8c2")
    up = V((0, d.z, -d.y)).normalized()
    if up.z < 0:
        up = -up
    h = b - d * .03
    B.tube([h - d * .024, h + d * .024], .027, steel, hand, seg=10)
    B.tube([h, h + up * .09 - d * .006, h + up * .17 - d * .035, h + up * .215 - d * .065], [.020, .017, .011, .002], lambda p: mix(steel, edge, sm((p - h).length / .2)), hand, seg=8)
    B.tube([h, h - up * .08 - d * .004, h - up * .125 - d * .016], [.020, .020, .024], lambda p: mix(steel, edge, sm((p - h).length / .12)), hand, seg=8)
    inv = M.inverted()
    for i in range(n0, len(B.P)):
        B.P[i] = inv @ B.P[i]


def rope_hook(B, look):
    """rolo de corda e anzol de osso no cinto do pescador"""
    J = B.J
    c = V((-.205, -.045, J["hips"][0].z - .045))
    hip = {"hips": 1.0}
    for k in range(4):
        rr = .050 + .004 * (k % 2)
        B.tube([c + V((-.012 * k, rr * math.cos(TAU * i / 18), rr * 1.35 * math.sin(TAU * i / 18))) for i in range(19)], .0075, col("#c9b48a"), hip, seg=6, caps=False)
    q = V((-.150, -.165, J["hips"][0].z))
    B.tube([q, q + V((0, -.004, -.07)), q + V((.010, -.008, -.115)), q + V((.036, -.010, -.128)), q + V((.050, -.010, -.100))], [.009, .009, .008, .006, .002], col("#efe4ca"), hip, seg=8)


def staff(B, gem="#6fe4ff", bone_tip=False):
    """arpão (ponta de osso) ou cajado de cristal, em pé na mão direita"""
    n0 = len(B.P)
    M = B.idle["hand.r"]
    wr = M @ B.J["hand.r"][0]
    tip = M @ B.J["hand.r"][1]
    grip = wr.lerp(tip, 0.6) + V((0, -0.035, 0))
    hand = {"hand.r": 1.0}
    x, y = grip.x, grip.y
    top = 2.02
    B.tube([V((x, y, 0.08)), V((x, y, grip.z)), V((x, y, top))], 0.022, col("#5a3b28"), hand, seg=8)
    for z in (grip.z + 0.09, grip.z - 0.09, top - 0.06):
        B.tube([V((x, y, z - 0.022)), V((x, y, z + 0.022))], 0.031, col("#2b3550"), hand, seg=8)
    if bone_tip:
        ivory = col("#e8dcc0")
        B.spike(V((x, y, top)), (0, 0, 1), 0.34, 0.045, ivory, hand)
        for s in (-1, 1):
            B.spike(V((x, y, top + 0.06)), (s * 0.7, 0, -0.5), 0.11, 0.02, ivory, hand)
    else:
        g_ = col(gem)
        for k in range(5):          # garras de madeira que seguram o cristal
            a = TAU * k / 5
            o = V((math.cos(a), math.sin(a), 0))
            B.tube([V((x, y, top - .05)) + o * .020, V((x, y, top + .01)) + o * .036, V((x, y, top + .07)) + o * .030], [.012, .011, .004], col("#4a3020"), hand, seg=6)
        rings = []
        for z, k_ in ((-.02, .012), (.045, .036), (.10, .040), (.19, .026), (.285, .002)):
            rings.append([V((x + k_ * math.cos(TAU * k / 6), y + k_ * .72 * math.sin(TAU * k / 6), top + z)) for k in range(6)])
        B.loft(rings, lambda p: mix(g_, col("#ffffff"), .55 * sm((p.z - top) / .28)), hand, True, True)
    B.kind = "leather"
    for z0, z1 in ((.30, .62), (grip.z - .10, grip.z + .10), (top - .34, top - .05)):
        n_ = int((z1 - z0) / .012)
        B.tube([V((x + .0235 * math.cos(i * .9), y + .0235 * math.sin(i * .9), z0 + (z1 - z0) * i / (n_ * 2))) for i in range(n_ * 2 + 1)], .0055, col("#3d281b"), hand, seg=5)
    B.kind = "cloth"
    for k, (dx, ln) in enumerate(((-.030, .13), (-.048, .11), (.034, .12))):
        q = V((x + dx * .7, y - .02, top - .20))
        B.lock(q, V((dx * 3, -.1, -1)), ln, .019, col(("#f2f0ea", "#6fa8c9", "#d9d3c4")[k]), hand, (0, -1, .1), curl=.05, shine=.12)
    inv = M.inverted()
    for i in range(n0, len(B.P)):
        B.P[i] = inv @ B.P[i]


def feathers(B, look):
    """capa de penas nas costas e nos braços (povo-coruja)"""
    J = B.J
    zn, zc, zh, zk = J["neck"][0].z, J["chest"][0].z, J["hips"][0].z, J["lowerleg.l"][0].z
    light, mid, deep = col("#f4f2ec"), col("#cfd2d6"), col("#8b93a3")

    def quill(at, way, face, length, width, color, weight):
        d = V(way).normalized()
        f = (V(face) - d * V(face).dot(d)).normalized()
        side = d.cross(f)
        at = V(at)
        pts, cols = [], []
        for u, w in ((0, .55), (.3, 1.0), (.66, 1.0), (.88, .74), (1.0, .10)):
            c = at + d * length * u + f * 0.012 * math.sin(u * math.pi)
            pts += [c + side * width * w, c + f * 0.009, c - side * width * w]
            shade = mix(color, deep, .55 * max(0.0, 1 - u * 2.2) + max(0.0, u - 0.80) * 1.5)
            cols += [shade, mix(shade, light, .45), shade]
        F = []
        for i in range(4):
            for k in range(2):
                F.append((i * 3 + k, i * 3 + k + 1, i * 3 + k + 4, i * 3 + k + 3))
        n0 = len(B.P)
        B.add(pts, F, cols, weight)
        for i in range(15):
            B.NR[n0 + i] = (f + side * (.45, 0, -.45)[i % 3] - d * .25 * (i // 3) / 4).normalized()

    rows = 8
    for row in range(rows):
        u = row / (rows - 1)
        z = zn - 0.02 - u * (zn - zh - 0.02)
        rx, ry = 0.172 + 0.110 * u, 0.125 + 0.085 * u
        count = 19
        for i in range(count):
            th = math.radians(70 + 220 * (i + 0.5 * (row % 2)) / count)
            n = V((math.sin(th) * ry, -math.cos(th) * rx, 0)).normalized()
            at = V((rx * math.sin(th), -ry * math.cos(th), z))
            w = {"chest": 1.0} if z > zc - 0.05 else ({"spine": 1.0} if z > zh + 0.08 else {"hips": 1.0})
            clr = mid if (row + i) % 5 == 0 else mix(light, mid, u * 0.35)
            quill(at, n * 0.22 + V((0, 0, -1)), n, 0.150 + 0.045 * u, 0.044 + 0.010 * u, clr, w)
    for s, sign in (("l", 1), ("r", -1)):
        sh, el, wr = J["upperarm." + s][0], J["lowerarm." + s][0], J["hand." + s][0]
        for a, b, bone, count, ln in ((sh, el, "upperarm." + s, 8, 0.24), (el, wr, "lowerarm." + s, 8, 0.30)):
            for i in range(count):
                p = a.lerp(b, (i + 0.5) / count) + V((sign * 0.052, 0.02, 0))
                quill(p, V((sign * 0.18, 0.35, -1)), V((sign, -0.1, 0)), ln * (0.85 + 0.05 * i), 0.043, mix(light, mid, i / count), {bone: 1.0})


def talons(B):
    for s in ("l", "r"):
        kn, an = B.J["lowerleg." + s]
        ft = {"foot." + s: 1.0}
        skin, claw = col("#c9a15a"), col("#2a2a34")
        B.tube([kn.lerp(an, 0.2), an], [0.055, 0.04], skin, {"lowerleg." + s: 1.0}, seg=8)
        lg = {"lowerleg." + s: 1.0}
        B.kind = "leather"
        B.limb([kn.lerp(an, .38), kn.lerp(an, .7), kn.lerp(an, 1.02)], [.060, .054, .050], col("#6b4a34"), lg, seg=16, rings=12, fold=lambda u, g: .003 * (ridge(u * 5) - .5))
        d_ = (an - kn).normalized()
        u_ = d_.orthogonal().normalized()
        v_ = d_.cross(u_)
        for turn in (1, -1):
            B.tube([kn.lerp(an, .42 + .56 * i / 16) + (u_ * math.cos(turn * i / 16 * TAU * 1.5) + v_ * math.sin(turn * i / 16 * TAU * 1.5)) * (.0625 - .009 * i / 16) for i in range(17)], .0055, col("#c9b48a"), lg, seg=5)
        B.kind = "cloth"
        for t_, rr in ((.05, .062), (.20, .064), (.36, .060)):
            q_ = kn.lerp(an, t_)
            B.fur([q_ + (u_ * math.cos(TAU * k / 16) + v_ * math.sin(TAU * k / 16)) * rr for k in range(16)], lambda p, q_=q_: (p - q_).normalized() + V((0, 0, -.5)),
                  col("#dedbd2"), lg, length=.060, width=.022, count=20, droop=.7, layers=1)
        base = V((an.x, an.y, 0.06))
        B.tube([an, base], [0.04, 0.045], skin, ft, seg=8)
        for dx, dy in ((-0.09, -0.15), (0.0, -0.19), (0.09, -0.15), (0.0, 0.11)):
            end = V((an.x + dx, an.y + dy, 0.028))
            B.tube([base, base.lerp(end, 0.55) + V((0, 0, 0.02)), end], [0.036, 0.028, 0.02], skin, ft, seg=7)
            B.spike(end, V((dx, dy, -0.05)).normalized() + V((0, 0, -0.25)), 0.07, 0.018, claw, ft)


def fur_arms(B):
    """pelagem comprida do povo-yeti nos braços e no tronco"""
    J = B.J
    white = col("#e4ebf6")
    for s, sign in (("l", 1), ("r", -1)):
        sh, el, wr, tip = J["upperarm." + s][0], J["lowerarm." + s][0], J["hand." + s][0], J["hand." + s][1]
        for a, b, bone, count in ((sh, el, "upperarm." + s, 70), (el, wr, "lowerarm." + s, 84)):
            axis = (b - a).normalized()
            u = axis.orthogonal().normalized()
            v = axis.cross(u)
            for i in range(count):
                t = (i + 0.5) / count
                ang = i * 2.4
                n = u * math.cos(ang) + v * math.sin(ang)
                p = a.lerp(b, t) + n * (0.058 if bone.startswith("upper") else 0.052)
                B.lock(p, n * 0.30 + axis + V((0, 0, -0.35)), B.rnd.uniform(0.09, 0.14), 0.034, mix(white, col("#ffffff"), B.rnd.random() * .5), {bone: 1.0}, n, curl=.15)
        way = (tip - wr).normalized()
        skin = col("#5d6b86")
        B.ball(wr + way * 0.07, 0.066, skin, {"hand." + s: 1.0}, squash=(0.95, 0.95, 1.15))
        for k in (-1, 0, 1):
            f = wr + way * 0.12 + V((0, k * 0.036, 0))
            B.tube([f, f + way * 0.065], [0.025, 0.019], skin, {"hand." + s: 1.0}, seg=8)


# --- base: rosto e esqueleto do morador -------------------------------------------------

def load_base(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(NPCS, name + ".glb"))
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    mesh = None
    for o in list(bpy.data.objects):
        if o.type == "MESH":
            if o.vertex_groups and (mesh is None or len(o.data.vertices) > len(mesh.data.vertices)):
                mesh = o
    for o in list(bpy.data.objects):
        if o.type == "MESH" and o is not mesh:
            bpy.data.objects.remove(o, do_unlink=True)
    rig.data.pose_position = "REST"
    for pb in rig.pose.bones:
        pb.matrix_basis.identity()
    bpy.context.view_layer.update()
    return rig, mesh


def idle_pose(rig):
    """matriz de cada osso no primeiro quadro do Idle, em relação à pose de modelagem"""
    act = next(a for a in bpy.data.actions if a.name.startswith("Idle"))
    ad = rig.animation_data
    solo = {t: t.mute for t in ad.nla_tracks}
    for t in ad.nla_tracks:
        t.mute = not any(st.action == act for st in t.strips)
    rig.data.pose_position = "POSE"
    bpy.context.scene.frame_set(int(act.frame_range[0]) + 1)
    bpy.context.view_layer.update()
    W = rig.matrix_world
    out = {pb.name: W @ pb.matrix @ pb.bone.matrix_local.inverted() @ W.inverted() for pb in rig.pose.bones}
    for t, m in solo.items():
        t.mute = m
    rig.data.pose_position = "REST"
    for pb in rig.pose.bones:
        pb.matrix_basis.identity()
    bpy.context.view_layer.update()
    return out


def texture_sampler(mesh):
    img = None
    for mat in mesh.data.materials:
        if mat and mat.use_nodes:
            bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bsdf and bsdf.inputs["Base Color"].links:
                img = getattr(bsdf.inputs["Base Color"].links[0].from_node, "image", None)
    if img is None:
        return lambda poly: (0.5, 0.5, 0.5)
    w, h = img.size
    px = list(img.pixels)
    uv = mesh.data.uv_layers.active.data

    def sample(poly):
        u = sum(uv[i].uv.x for i in poly.loop_indices) / len(poly.loop_indices)
        v = sum(uv[i].uv.y for i in poly.loop_indices) / len(poly.loop_indices)
        x, y = int(u % 1 * (w - 1)), int(v % 1 * (h - 1))
        k = (y * w + x) * img.channels
        return px[k], px[k + 1], px[k + 2]

    return sample


def trim_base(rig, mesh, look, head_c, head_r):
    """fica só o que é da cabeça (e o que o personagem segura); o resto é coberto pela roupa nova"""
    names = [g.name for g in mesh.vertex_groups]
    dom = []
    for v in mesh.data.vertices:
        dom.append(names[max(v.groups, key=lambda g: g.weight).group] if v.groups else "")
    sample = texture_sampler(mesh)
    zn = (rig.matrix_world @ rig.data.bones["neck"].head_local).z
    wr = rig.matrix_world @ rig.data.bones["hand.r"].head_local
    keep = set()
    R = V((head_r * 1.04, head_r * 1.10, head_r * 1.10))
    eye = zn + look.get("eye", 0.1)
    hat = look.get("hat")
    for poly in mesh.data.polygons:
        c = mesh.matrix_world @ poly.center
        bones = [dom[i] for i in poly.vertices]
        main = max(set(bones), key=bones.count)
        d = c - head_c
        inside = (d.x / R.x) ** 2 + (d.y / R.y) ** 2 + (d.z / R.z) ** 2 < 1.0
        front = c.y < head_c.y - head_r * 0.2
        ok = False
        if look.get("face", True) and main in ("head", "neck") and (inside or (front and abs(c.x) < head_r * 0.8 and zn < c.z < head_c.z)):
            ok = True
        if ok and hat:     # chapéu, coroa, capuz verde e elmo antigos saem (pela cor da textura)
            r, g, b = sample(poly)
            sat = max(r, g, b) - min(r, g, b)
            top = max((mesh.matrix_world @ mesh.data.vertices[i].co).z for i in poly.vertices)
            if hat == "azul" and (top > eye + 0.050 or (c.z > eye - 0.012 and r < b * 1.10)):
                ok = False
            elif c.z > eye + (0.022 if hat == "azul" else 0.026 if hat == "elmo" else 0.045):
                ok = False
            elif hat == "azul" and c.z > zn - 0.02 and b > r * 1.0 and (sat > 0.035 or max(r, g, b) < 0.5):
                ok = False
            elif hat == "verde" and g >= r * 0.96:
                ok = False
            elif hat == "elmo" and abs(c.x) > 0.055 and sat < 0.16:
                ok = False
        if look.get("beard") and zn - 0.26 < c.z < eye - 0.03 and abs(c.x) < 0.15 and c.y < head_c.y - 0.07 and main not in ("hand.r", "hand.l"):
            r, g, b = sample(poly)
            if min(r, g, b) > 0.42 and max(r, g, b) - min(r, g, b) < 0.2:
                ok = True
        if look.get("hands") and main in ("hand.r", "hand.l"):
            ok = not (c.z > wr.z - 0.16 and abs(c.x) < abs(wr.x) - 0.075)
        if look.get("item") == "pau" and main == "hand.r" and abs(c.x - wr.x) < 0.13:
            ok = True
        if ok:
            keep.add(poly.index)
    bm = bmesh.new()
    bm.from_mesh(mesh.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in keep], context="FACES")
    for v in [v for v in bm.verts if not v.link_faces]:
        bm.verts.remove(v)
    bm.to_mesh(mesh.data)
    bm.free()
    print("  cabeça/itens mantidos:", len(keep), "faces")


def hair_cap(B, c, eye_z, color, fwd=0.0):
    """cabelo onde ficava o chapéu: calota e franja repartida, em mechas"""
    c = c - V((0, fwd, 0))
    clr = col(color)
    head = {"head": 1.0}
    base = V((0, c.y + 0.014, eye_z + 0.030))
    B.loft([[base + V((0.099 * math.cos(a) * math.cos(TAU * k / 16), 0.106 * math.cos(a) * math.sin(TAU * k / 16), 0.108 * math.sin(a))) for k in range(16)]
            for a in (math.radians(x) for x in (0, 22, 44, 66, 86))], mix(clr, col("#000000"), .25), head, False, True)
    for s in (-1, 1):
        for i in range(5):       # franja solta na testa, comprimentos diferentes
            x = s * (.008 + .019 * i)
            top_ = V((x * .8, c.y - .092 + .10 * x * x / .01 * .30, eye_z + .112))
            low_ = V((x * 1.12 + s * .006, c.y - .112 + .10 * x * x / .01 * .42, eye_z + (.040, .028, .036, .018, -.006)[i]))
            B.lock(top_, low_ - top_, (low_ - top_).length * 1.05, .0155, mix(clr, col("#000000"), .10 * (i % 2)), head, (x * 6, -1, .25), curl=0.03, shine=0.05)
        for i in range(6):
            t = i / 5
            root = V((s * (0.006 + 0.058 * t), c.y - 0.078 + 0.030 * t, eye_z + 0.128 - 0.018 * t))
            end = V((s * (0.040 + 0.062 * t), c.y - 0.112 + 0.045 * t, eye_z + 0.062 - 0.075 * t))
            B.lock(root, end - root, (end - root).length * 1.05, 0.021, mix(clr, col("#ffffff"), .012 * (i % 3)), head, (s * t * .8, -1, .3), curl=0.05, shine=0.05)


def placket(B, look, surf, w):
    """abertura da frente forrada de pele, do cinto à barra"""
    J = B.J
    z1, z0 = J["hips"][0].z, J["lowerleg.l"][0].z + .075
    fur = col(look["fur"])
    for i in range(24):
        z = z1 + (z0 - z1) * i / 23
        for x in (-.034, -.017, 0, .017, .034):
            p = surf(z, x * 4.2, 1.045)
            B.lock(p, V((x * 9 + B.rnd.uniform(-.2, .2), -.35, -1)), .040, .017, mix(fur, col("#ffffff"), B.rnd.random() * .3), w, (x * 8, -1, .2), curl=.1)


def beard(B, c):
    """barba comprida do yeti"""
    clr = col("#e9e6df")
    for row in range(6):
        n = 9 + row
        for i in range(n):
            t = (i + .5 * (row % 2)) / n * 2 - 1
            p = c + V((t * (.100 - .010 * row), .050 * t * t - .012 * row, -.012 * (5 - row) - .020 * (1 - t * t)))
            B.lock(p, V((t * .35, -.22, -1)), .125 * (1.1 - .45 * t * t) * B.rnd.uniform(.85, 1.1), .020, mix(clr, col("#ffffff"), B.rnd.random() * .3), {"head": 1.0}, (t * .8, -1, .1), curl=.05)


def yeti_limbs(B):
    """braço forte de pelo curto, braçadeira de couro, mão azul; perna com polainas de pele e sapato"""
    J = B.J
    hair, skin, hide = col("#d3d4d6"), col("#61748f"), col("#6b4529")
    for s, sign in (("l", 1), ("r", -1)):
        sh, el = J["upperarm." + s][0] + V((-sign * .012, 0, -.030)), J["lowerarm." + s][0]
        wr, tip = J["hand." + s]
        up, lo = "upperarm." + s, "lowerarm." + s
        ax, fo = (el - sh).normalized(), (wr - el).normalized()
        bend = (ax + fo).normalized()

        def w(p):
            k = sm(((p - el).dot(bend) + .06) / .12)
            return {up: 1 - k, lo: k}
        B.kind = "fur"
        pts = [sh - ax * .05, sh, sh.lerp(el, .3), sh.lerp(el, .6), sh.lerp(el, .92), el.lerp(wr, .25), el.lerp(wr, .55), wr]
        rad = [.036, .062, .076, .071, .056, .064, .056, .044]
        B.limb(pts, rad, hair, w, seg=20, rings=26, fold=lambda u, g: .006 * bell(u, .33, .10) * math.cos(g) - .004 * bell(u, .58, .05))
        B.kind = "cloth"
        L = (el - sh).length + (wr - el).length
        for i in range(120):
            u = .17 + .45 * (i + .5) / 120
            p0 = sh.lerp(el, u / .5) if u < .5 else el.lerp(wr, (u - .5) / .5)
            d = ax if u < .5 else fo
            a = d.orthogonal().normalized()
            g = i * 2.39996
            n = a * math.cos(g) + d.cross(a) * math.sin(g)
            rr = .073 - .012 * sm(u / .55)
            B.lock(p0 + n * rr, d + n * .16, .060 * B.rnd.uniform(.8, 1.2), .017, mix(hair, col("#ffffff"), B.rnd.random() * .4), w, n, curl=.05)
        # braçadeira
        B.kind = "leather"
        a, b = el.lerp(wr, .22), el.lerp(wr, .98)
        B.limb([a, a.lerp(b, .5), b], [.067, .062, .054], hide, {lo: 1.0}, seg=20, rings=14, fold=lambda u, g: .0025 * (ridge(u * 4) - .5), deep=col("#2b1d14"))
        for t in (.22, .50, .78):
            q = a.lerp(b, t)
            B.tube([q - fo * .008, q + fo * .008], .070 - .012 * t, col("#3d281b"), {lo: 1.0}, seg=20)
            B.ball(q + V((0, -.068 + .012 * t, 0)), .008, col("#d9b56a"), {lo: 1.0}, seg=8, rings=4)
        B.kind = "cloth"
        u_ = fo.orthogonal().normalized()
        v_ = fo.cross(u_)
        for q, rr in ((a, .062),):
            ring = [q + (u_ * math.cos(TAU * k / 16) + v_ * math.sin(TAU * k / 16)) * rr for k in range(16)]
            B.fur(ring, lambda p, q=q: (p - q).normalized() + fo * .3, col("#b5aa99"), {lo: 1.0}, length=.036, width=.017, count=22, layers=1)
        way = (tip - wr).normalized()
        front = (V((0, -1, 0)) - way * V((0, -1, 0)).dot(way)).normalized()
        k0 = len(B.P)
        glove(B, wr, way, front, way.cross(front), sign, "hand." + s, skin, None, bare=True)
        for i in range(k0, len(B.P)):
            B.P[i] = wr + (B.P[i] - wr) * 1.25
        # perna
        kn, an = J["lowerleg." + s]
        leg = {"lowerleg." + s: 1.0}
        B.kind = "leather"
        B.limb([kn.lerp(an, .10), kn.lerp(an, .5), an + V((0, 0, -.03))], [.066, .066, .060], col("#7a5c43"), leg, seg=18, rings=14, fold=lambda u, g: .004 * (ridge(u * 5) - .5))
        B.kind = "cloth"
        for t in (.12, .42, .70):
            q = kn.lerp(an, t)
            ring = [q + V((.070 * math.cos(TAU * k / 18), .070 * math.sin(TAU * k / 18), 0)) for k in range(18)]
            B.fur(ring, lambda p, q=q: (p - q).normalized() + V((0, 0, -.5)), col("#a99b86"), leg, length=.062, width=.029, count=26, droop=.6, layers=2)
        ft = "foot." + s
        B.kind = "leather"
        rings = []
        for t, rx, h in ((-.075, .030, .055), (-.060, .050, .085), (0, .060, .110), (.07, .060, .090), (.13, .062, .070), (.175, .050, .055), (.195, .024, .035)):
            c = V((an.x, an.y - t, 0))
            rings.append([c + V((rx * math.cos(TAU * k / 16), 0, .006 + h * (.5 + .5 * math.sin(TAU * k / 16)))) for k in range(16)])
        B.loft(rings, col("#5f4735"), {ft: 1.0}, True, True)
        B.kind = "cloth"


def nape(B, c, r, color):
    """crânio e juba atrás da cabeça do yeti (o modelo do bicho é aberto na nuca)"""
    clr = col(color)
    B.ball(c, r * 0.93, mix(clr, col("#6f82a8"), .4), {"head": 1.0}, seg=14, rings=8, squash=(1.0, 0.85, 1.1))
    for i in range(190):
        z = 1 - 2 * (i + .5) / 190
        th = i * 2.39996
        n = V((math.sqrt(1 - z * z) * math.cos(th), math.sqrt(1 - z * z) * math.sin(th), z))
        if n.y < -0.05:
            continue
        p = c + V((n.x * r * .93, n.y * r * .80, n.z * r * 1.03))
        B.lock(p, n * 0.55 + V((0, 0.1, -1)), 0.105 * B.rnd.uniform(.8, 1.2), 0.028, mix(clr, col("#ffffff"), B.rnd.random() * .4), {"head": 1.0}, n, curl=.2)


def beast_head(B, name, head_c, width, drop=0.0, tilt=0.0, eyes="#ffb52e", skip=None, tint=None):
    """cabeça de um bicho de gelo, encolhida e posta no pescoço do humanoide"""
    before = set(bpy.data.objects)
    actions = set(bpy.data.actions)
    bpy.ops.import_scene.gltf(filepath=os.path.join(BEASTS, name + ".glb"))
    new = [o for o in bpy.data.objects if o not in before]
    arm = next(o for o in new if o.type == "ARMATURE")
    arm.data.pose_position = "REST"
    bpy.context.view_layer.update()
    parts = []
    for o in new:
        if o.type != "MESH" or not o.vertex_groups:
            continue
        names = [g.name for g in o.vertex_groups]
        head = [bool(v.groups) and names[max(v.groups, key=lambda g: g.weight).group] == "head" for v in o.data.vertices]
        att = o.data.color_attributes[0] if o.data.color_attributes else None
        pts, cols, remap, faces = [], [], {}, []
        for poly in o.data.polygons:
            if sum(head[i] for i in poly.vertices) * 2 <= len(poly.vertices):
                continue
            f = []
            for li, i in zip(poly.loop_indices, poly.vertices):
                c = tuple(att.data[i if att.domain == "POINT" else li].color) if att else (1, 1, 1, 1)
                key = (i, tuple(round(x, 3) for x in c))
                if key not in remap:
                    remap[key] = len(pts)
                    pts.append(o.matrix_world @ o.data.vertices[i].co)
                    cols.append(c)
                f.append(remap[key])
            faces.append(tuple(f))
        parts.append((o.name, pts, cols, faces))
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    for a in list(bpy.data.actions):
        if a not in actions:
            bpy.data.actions.remove(a)
    main = max(parts, key=lambda p: len(p[1]))[1]
    lo = V(tuple(min(p[i] for p in main) for i in range(3)))
    hi = V(tuple(max(p[i] for p in main) for i in range(3)))
    center = (lo + hi) / 2
    s = width / (hi.x - lo.x)
    at = head_c + V((0, 0, -drop))
    rot = Matrix.Rotation(tilt, 3, "X")
    for oname, pts, cols, faces in parts:
        moved = [at + rot @ ((p - center) * s) for p in pts]
        if tint:
            cols = [tint(q, c) for q, c in zip(moved, cols)]
        if skip:
            faces = [f for f in faces if not skip(sum((moved[i] for i in f), V()) / len(f), cols[f[0]])]
        if "glow" in oname:
            iris = col(eyes)
            B.add(moved, faces, iris, {"head": 1.0})
            for sg in (-1, 1):
                e = [p for p in moved if p.x * sg > 0]
                if not e:
                    continue
                c = sum(e, V()) / len(e)
                f = min(e, key=lambda p: p.y)
                r = max(max(p.z for p in e) - c.z, 0.004)
                B.ball(V((f.x * .5 + c.x * .5, f.y + r * 0.10, c.z)), r * 0.52, col("#0d0c12"), {"head": 1.0}, seg=9, rings=6, squash=(1, .55, 1))
                B.ball(V((f.x * .5 + c.x * .5 + r * 0.18, f.y - r * 0.16, c.z + r * 0.22)), r * 0.14, col("#ffffff"), {"head": 1.0}, seg=6, rings=4)
        else:
            B.add(moved, faces, cols, {"head": 1.0})


# --- os moradores -----------------------------------------------------------------------

FUR, PANTS, BOOT = "#a89880", "#4a3f38", "#6b4a34"
POUCHES = ((.85, (.044, .025, .042)), (-1.35, (.040, .024, .040)))
LOOKS = {
    # o mais velho da vila, conta as auroras
    "elder": dict(base="mage", coat="#354265", dark="#242d47", trim="#c9ad72", accent="#6fb4cc", fur=FUR, pants=PANTS,
                  boot="#5a4232", belt="#5a3b28", hem=-0.22, beard=True, eye=0.05, hat="azul", hair="#dfe0e2", metal="#c9a25c"),
    "chief": dict(base="king", coat="#35534f", dark="#233835", trim="#cfa65a", accent="#a8432f", fur="#86735e", pants=PANTS,
                  boot=BOOT, belt="#5e3422", bulk=1.05, furry=1.15, eye=0.095, hat="ouro", hair="#4a2c1c", metal="#cfa65a",
                  round_buckle=True, teeth=True, pouches=((.85, (.040, .024, .044)),)),
    "seamstress": dict(base="green_hood", coat="#bfa884", dark="#86654a", trim="#476880", accent="#96503f", fur="#cfc4b1",
                       pants="#57443a", boot="#7d5b40", hem=0.10, eye=0.12, hat="verde", hair="#3a2418", belt="#6b4529",
                       pouches=POUCHES, metal="#c9a25c"),
    "hunter": dict(base="king", coat="#6b4a35", dark="#4b3224", trim="#a5835a", accent="#7d4a30", fur=FUR, stuff="leather",
                   pants="#4b3a2d", boot="#4f3828", belt="#7a4f30", eye=0.095, hat="ouro", hair="#2f1e16", plain=True, patch=True,
                   harness="peito", pouches=POUCHES, metal="#b9a27a", mitten="#4f3424"),
    "fisher": dict(base="smith", coat="#3d4b62", dark="#2c3749", trim="#8a6a48", accent="#6b4529", fur="#9f8d74",
                   pants="#343f52", boot="#56402f", belt="#6b4529", eye=0.12, hair="#5a3a26", plain=True, patch=True,
                   harness="bandoleira", pouches=POUCHES, metal="#b9a27a", mitten="#5b3f2c"),
    "owl": dict(base="mage", coat="#e6e2d8", dark="#5f8fb4", trim="#4f8fb8", accent="#d39a45", fur="#f0eee8", pants="#d9d8d4",
                boot="#6b4a34", belt="#3f5f86", hem=0.08, face=False, metal="#c9ccd2", mitten="#a9adb6"),
    "walrus": dict(base="smith", coat="#74382d", dark="#4a231c", trim="#dcbd82", accent="#b9853f", fur="#ab9a83", pants="#4b372b",
                   boot="#5a3f2d", belt="#4a2f20", bulk=1.24, mitten="#4f3424", face=False, round_buckle=True, teeth=True, metal="#c9a869",
                   pouches=((.85, (.044, .026, .046)),)),
    "yeti": dict(base="king", coat="#37435a", dark="#283143", trim="#c98f52", accent="#7a4a30", fur="#b5aa99", pants="#b9bfc8",
                 boot="#5f4735", belt="#6b4529", bulk=1.26, bare=True, hem=0.16, face=False, furry=1.2, teeth=True, metal="#b9a27a",
                 pouches=((.85, (.044, .026, .046)),)),
}


def build(name):
    look = LOOKS[name]
    print("==", name, "sobre", look["base"])
    rig, mesh = load_base(look["base"])
    B = Body(rig)
    B.glow = Body(rig)
    B.idle = idle_pose(rig)
    zn = B.J["neck"][0].z
    head_r = 0.160
    eye_z = zn + look.get("eye", 0.1)
    head_c = V((0, B.J["head"][0].y - 0.015, eye_z + 0.03 if look.get("face", True) else zn + 0.15))
    if not look.get("face", True):
        look = dict(look, hands=look.get("hands", False))
    trim_base(rig, mesh, look, head_c, head_r)
    surf, torso_w = parka(B, look)
    sleeves(B, look, mittens=name != "yeti") if name != "yeti" else None
    legs(B, look, boots=name not in ("owl", "yeti"))

    if look.get("hat"):
        hair_cap(B, head_c, eye_z, look["hair"], 0.024 if look["base"] == "king" else 0.0)
    if name == "elder":
        hood(B, look, head_c, head_r * 1.04, open_deg=68, ruff=0.9)
        capelet(B, look, .96)
        collar(B, look, .98)
        staff(B, "#8ff0ff")
    elif name == "chief":
        hood(B, look, head_c + V((0, 0.012, 0)), head_r * 1.04, open_deg=64, ruff=1.2)
        capelet(B, look, 1.02)
        collar(B, look, 1.05)
    elif name == "seamstress":
        hood(B, look, head_c, head_r, open_deg=66, ruff=0.95)
        collar(B, look, .80)
        braids(B, head_c, head_r, "#3a2418", look["accent"])
        amauti(B, look)
    elif name == "hunter":
        hood(B, look, head_c + V((0, 0.010, 0)), head_r * 1.02, open_deg=62, ruff=1.05)
        nose = [mesh.matrix_world @ v.co for v in mesh.data.vertices]
        brow = min(q.y for q in nose if abs(q.x) < .07 and -.05 < q.z - eye_z < .05)
        lens_goggles(B, V((0, brow + head_r * .80 + .004, head_c.z)), head_r, down=eye_z + .006)
        backpack(B, look, roll=False)
        pickaxe(B)
    elif name == "fisher":
        hood(B, look, head_c, head_r, open_deg=66, ruff=1.0)
        lens_goggles(B, head_c + V((0, -.012, 0)), head_r)
        backpack(B, look, roll=False)
        rope_hook(B, look)
    elif name == "owl":
        beast_head(B, "frost_owl", head_c + V((0, -0.01, 0.0)), 0.53)
        feathers(B, look)
        mantle(B, look, 1.0, 1)
        talons(B)
        staff(B, "#7fcdf0")
    elif name == "walrus":
        beast_head(B, "frost_walrus", head_c + V((0, -0.055, 0.015)), 0.48, eyes="#4a2f1c",
                   skip=lambda q, c: c[2] > c[0] * 1.12 and q.z > head_c.z + .03,
                   tint=lambda q, c: c if c[2] > c[0] * 1.12 else mix(c, (c[0] * .86, c[1] * .74, c[2] * .66, 1), .55))
        B.ball(head_c + V((0, 0.02, -0.09)), 0.125, col("#a07f70"), {"neck": 0.6, "head": 0.4}, seg=18, rings=12)
        used = {i for f in B.F for i in f}
        crown = [q for i, (q, w_) in enumerate(zip(B.P, B.W)) if i in used and w_ == {"head": 1.0} and q.z > head_c.z]
        top = max(q.z for q in crown)
        rim = [q for q in crown if top - .085 < q.z < top - .050]
        ry0, ry1 = min(q.y for q in rim), max(q.y for q in rim)
        fur_hat(B, look, V((0, (ry0 + ry1) / 2 + .034, top - .022)), max(max(abs(q.x) for q in rim), (ry1 - ry0) / 2.12) * .84)
        capelet(B, look, 1.0)
        collar(B, look, 1.22)
        backpack(B, look)
        placket(B, look, surf, torso_w)
    elif name == "yeti":
        horn, face = col("#6b5542"), col("#6d87a8")

        def tint(q, c):
            if q.z > head_c.z + .135 or abs(q.x) > .185:
                return mix(horn, col("#cbb99a"), sm((q.z - head_c.z - .16) / .14)) if c[2] > c[0] * 1.06 else c
            k = min(1.0, max(0.0, (c[2] - c[0]) * 5)) * sm((.62 - c[0]) / .25)
            if abs(q.x) < .102 and -.095 < q.z - head_c.z < .080 and q.y < head_c.y - .085:
                k = 1.0
            if k < .15:
                g_ = sum(c[:3]) / 3
                return (g_ * 1.02, g_ * 1.0, g_ * .95, 1.0)
            lum = .45 + .50 * max(c[:3])
            return mix(c, tuple(x * lum * 1.25 for x in face[:3]) + (1.0,), k * .8)
        beast_head(B, "frost_yeti", head_c + V((0, -0.05, 0.05)), 0.62, eyes="#d8792f", tint=tint)
        nape(B, head_c + V((0, 0.045, 0.045)), 0.165, "#e9e6df")
        capelet(B, look, 1.05)
        beard(B, head_c + V((0, -0.085, -0.075)))
        yeti_limbs(B)

    out = [rig, B.mesh("snow_extras", rig)]
    if B.glow.P:
        out.append(B.glow.mesh("snow_glow", rig, True))
    if len(mesh.data.polygons):
        out.append(mesh)
    rig.data.pose_position = "POSE"
    bpy.ops.object.select_all(action="DESELECT")
    for o in out:
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    path = os.path.join(NPCS, "snow_%s.glb" % name)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=True,
                              export_animation_mode="NLA_TRACKS", export_skins=True, export_morph=False,
                              export_image_format="JPEG", export_vertex_color="MATERIAL")
    print("SNOW_OK", name, os.path.getsize(path) // 1024, "KB", len(B.P), "verts")


args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
for n in args or list(LOOKS):
    build(n)

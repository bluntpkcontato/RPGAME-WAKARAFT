"""Base humanoide universal do Ecos do Ermo (Blender 5.2, headless).

Gera, só com código, o humanoide neutro e andrógino que serve de matriz para heróis,
NPCs e inimigos humanoides:

* malha única em quads, construída por anéis de seção transversal, com edge loops em
  ombros, cotovelos, pulsos, quadris, joelhos e tornozelos, e dedos das mãos e dos pés
  separados;
* rig humanoide (nomes do KayKit + dedos), pesos calculados pelo próprio gerador,
  IK/FK de braços e pernas com chaves de troca e controles com formas próprias;
* shape keys de biótipo, de rosto e de expressão;
* material cel shading (Eevee) e contorno por casco invertido (Solidify);
* animações de teste (idle, caminhada, corrida, ataque, esquiva, dano, agachamento,
  pulo) e as poses T e A;
* exportação GLB e FBX, reimportação de conferência e renders de validação.

Uso (PowerShell, na raiz do projeto):

    & "C:\\Program Files\\Blender Foundation\\Blender 5.2\\blender.exe" -b `
        -P tools\\blender\\build_humanoid_base.py -- [--no-render] [--only=ref,poses,...]

Saídas:
    tools/blender/source/SK_Humanoid_Base.blend
    assets/characters/base/SK_Humanoid_Base.glb
    tools/blender/source/SK_Humanoid_Base.fbx  (pasta ignorada pelo Godot)
    docs/art/humanoid_base/*.png e *.json  (validação; nunca substituem a malha)
"""

import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.normpath(os.path.join(HERE, "..", ".."))
OUT_BLEND = os.path.join(PROJECT, "tools", "blender", "source", "SK_Humanoid_Base.blend")
OUT_GLB = os.path.join(PROJECT, "assets", "characters", "base", "SK_Humanoid_Base.glb")
OUT_FBX = os.path.join(PROJECT, "tools", "blender", "source", "SK_Humanoid_Base.fbx")
RENDER_DIR = os.path.join(PROJECT, "docs", "art", "humanoid_base")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

A_POSE_DEG = 40.0
TAU = math.tau

# Regiões (máscara anti-clipping). O id vai em bits na cor de vértice (RGBA = bits 0..3).
REGIONS = {"head": 1, "neck": 2, "torso": 3, "pelvis": 4, "upperarm": 5,
           "forearm": 6, "hand": 7, "thigh": 8, "calf": 9, "foot": 10}
FACE_PARTS = ("head", "eye", "mouth", "ear", "brow", "lash", "nose")


# --------------------------------------------------------------------------------------
# utilidades
# --------------------------------------------------------------------------------------
def smoothstep(e0, e1, x):
    if e1 == e0:
        return 1.0 if x >= e1 else 0.0
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


def bump(x, a, b):
    """Sino suave: 0 fora de [a, b], 1 no meio."""
    if x <= a or x >= b:
        return 0.0
    return math.sin(math.pi * (x - a) / (b - a)) ** 2


def wrap(a):
    return (a + math.pi) % TAU - math.pi


def ndeg(a):
    return (math.degrees(a) + 180.0) % 360.0 - 180.0


def srgb(hex_color, alpha=1.0):
    h = hex_color.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (out[0], out[1], out[2], alpha)


def rotate_vec(vec, axis, deg):
    return Matrix.Rotation(math.radians(deg), 3, axis.normalized()) @ vec


# --------------------------------------------------------------------------------------
# construtor de malha
# --------------------------------------------------------------------------------------
class MeshBuilder:
    def __init__(self):
        self.bm = bmesh.new()
        self.idl = self.bm.verts.layers.int.new("vid")
        self.meta = [{"part": "none"}]  # id 0 = sem dono
        self.face_mat = {}

    def v(self, co, **meta):
        vert = self.bm.verts.new(co)
        vert[self.idl] = len(self.meta)
        self.meta.append(meta)
        return vert

    def adopt(self, vert, **meta):
        vert[self.idl] = len(self.meta)
        self.meta.append(meta)

    def m(self, vert):
        return self.meta[vert[self.idl]]

    def quad(self, *verts):
        try:
            return self.bm.faces.new(verts)
        except ValueError:
            return None

    def bridge(self, r0, r1, skip=()):
        n = len(r0)
        for k in range(n):
            if k in skip:
                continue
            self.quad(r0[k], r0[(k + 1) % n], r1[(k + 1) % n], r1[k])

    def cap(self, ring, start=0):
        n = len(ring)
        lp = [ring[(start + i) % n] for i in range(n)]
        for i in range(n // 2 - 1):
            self.quad(lp[i], lp[i + 1], lp[n - 2 - i], lp[n - 1 - i])


def extend_tube(mb, base, entries, up_hint, mirror=False, uniform=True, snap=None,
                snap_offset=0.0):
    """Estende um tubo a partir de um laço fechado de vértices.

    entries: dicts com c (centro), ru/rv (raios no quadro u/v), blend (0..1, mistura com a
    forma do laço de origem), shape(a,u,v,t)->Vector, pos(a,u,v,t)->Vector, meta (dict).
    O quadro (u, v, t) é transportado ao longo do caminho; mirror inverte v no lado
    direito, assim cada ângulo significa a mesma coisa dos dois lados.
    """
    n = len(base)
    P = [vert.co.copy() for vert in base]
    c0 = sum(P, Vector()) / n
    t = (entries[0]["c"] - c0).normalized()
    u = (up_hint - t * up_hint.dot(t)).normalized()
    v = t.cross(u) * (-1.0 if mirror else 1.0)
    ang = [math.atan2((p - c0).dot(v), (p - c0).dot(u)) for p in P]
    total = sum(wrap(ang[(i + 1) % n] - ang[i]) for i in range(n))
    dirn = 1.0 if total > 0 else -1.0
    if uniform:
        a0 = ang[0]
        if snap:
            a0 = round((a0 - snap_offset) / snap) * snap + snap_offset
        A = [a0 + dirn * TAU * i / n for i in range(n)]
    else:
        A = ang
    centers = [c0] + [e["c"] for e in entries]
    rings, frames = [], []
    prev = base
    for i, e in enumerate(entries):
        c = e["c"]
        nxt = centers[i + 2] if i + 2 < len(centers) else None
        t = ((nxt - centers[i]) if nxt is not None else (c - centers[i])).normalized()
        u = (u - t * u.dot(t)).normalized()
        v = t.cross(u) * (-1.0 if mirror else 1.0)
        ring = []
        for k in range(n):
            a = A[k]
            if e.get("pos"):
                off = e["pos"](a, u, v, t)
            else:
                off = u * (math.cos(a) * e["ru"]) + v * (math.sin(a) * e["rv"])
                if e.get("shape"):
                    off += e["shape"](a, u, v, t)
            p = c + off
            bl = e.get("blend", 1.0)
            if bl < 1.0:
                p = (P[k] + (c - c0)).lerp(p, bl)
            meta = dict(e["meta"])
            meta.update(c=c.copy(), a=a)
            ring.append(mb.v(p, **meta))
        mb.bridge(prev, ring)
        rings.append(ring)
        frames.append((u.copy(), v.copy(), t.copy()))
        prev = ring
    return rings, frames, A


def angle_index(A, deg):
    target = math.radians(deg)
    return min(range(len(A)), key=lambda k: abs(wrap(A[k] - target)))


def split_digits(mb, ring_by_deg, dorsal_degs, ventral_degs, side_degs, center, u, v, t,
                 col_v, mid_du=0.0):
    """Divide o fim de um tubo (mão ou pé) em laços de 6 vértices, um por dedo.

    dorsal_degs/ventral_degs: ângulos das colunas, do lado -v para o lado +v.
    Retorna a lista de laços [d_c, d_c+1, mid_c+1, p_c+1, p_c, mid_c].
    """
    dors = [ring_by_deg(dg) for dg in dorsal_degs]
    vent = [ring_by_deg(dg) for dg in ventral_degs]
    mids = [ring_by_deg(side_degs[0])]
    for c in range(1, len(col_v) - 1):
        mids.append(mb.v(center + u * mid_du + v * col_v[c] + t * 0.004,
                         **dict(mb.m(dors[c]), c=center.copy(), a=0.0)))
    mids.append(ring_by_deg(side_degs[1]))
    return [[dors[c], dors[c + 1], mids[c + 1], vent[c + 1], vent[c], mids[c]]
            for c in range(len(col_v) - 1)]


# --------------------------------------------------------------------------------------
# proporções (metros, Z para cima, frente em -Y, lado esquerdo do personagem em +X)
# --------------------------------------------------------------------------------------
N_T = 24
#        z      meia-larg  frente  costas  y_centro  expoente
TORSO = [
    (0.880, 0.158, 0.086, 0.108, 0.000, 0.80),   # 0 virilha (abre para as pernas)
    (0.950, 0.163, 0.086, 0.112, 0.000, 0.80),   # 1 quadril / glúteo
    (1.020, 0.152, 0.083, 0.096, 0.000, 0.82),   # 2 pelve
    (1.090, 0.129, 0.080, 0.079, 0.000, 0.85),   # 3 cintura
    (1.160, 0.141, 0.087, 0.082, 0.000, 0.85),   # 4
    (1.240, 0.163, 0.101, 0.090, 0.000, 0.82),   # 5 tórax baixo
    (1.310, 0.180, 0.105, 0.095, 0.000, 0.80),   # 6 axila (furo do braço)
    (1.360, 0.188, 0.099, 0.096, 0.005, 0.80),   # 7
    (1.410, 0.183, 0.082, 0.090, 0.010, 0.80),   # 8 topo do ombro
    (1.445, 0.124, 0.064, 0.074, 0.012, 0.85),   # 9 trapézio
    (1.478, 0.066, 0.055, 0.059, 0.012, 0.95),   # 10 base do pescoço
    (1.512, 0.058, 0.051, 0.055, 0.010, 1.00),   # 11
    (1.545, 0.059, 0.052, 0.056, 0.008, 1.00),   # 12 topo do pescoço
    (1.572, 0.080, 0.094, 0.068, 0.000, 0.95),   # 13 mandíbula / queixo
    (1.610, 0.097, 0.110, 0.094, 0.000, 0.92),   # 14 boca
    (1.650, 0.108, 0.117, 0.111, 0.000, 0.92),   # 15 nariz / bochecha
    (1.690, 0.113, 0.117, 0.121, 0.002, 0.92),   # 16 olhos
    (1.728, 0.114, 0.112, 0.126, 0.004, 0.94),   # 17 sobrancelha
    (1.766, 0.105, 0.097, 0.119, 0.006, 0.96),   # 18
    (1.798, 0.082, 0.073, 0.094, 0.008, 1.00),   # 19
    (1.817, 0.050, 0.044, 0.057, 0.008, 1.00),   # 20 coroa
]
J_ARMPIT = 6
HOLE_L = (4, 5, 6, 7)                    # colunas de faces do furo do braço esquerdo
HOLE_R = tuple(N_T - 1 - k for k in HOLE_L)
HEAD_TOP = 1.830
HEAD_SCALE = 0.90
WITH_BODY_NOSE = False                     # narizes são peças trocáveis (build_hero_parts.py)                          # aplicado no fim: cabeça final ~0,26 m
LEG_SIDES = 14
LEG_STEP = 360.0 / LEG_SIDES

SHOULDER_J = lambda s: Vector((s * 0.170, 0.005, 1.385))
HIP_J = lambda s: Vector((s * 0.092, 0.0, 0.900))
KNEE_J = lambda s: Vector((s * 0.100, -0.012, 0.490))
ANKLE_J = lambda s: Vector((s * 0.106, 0.020, 0.100))
BALL_J = lambda s: Vector((s * 0.110, -0.114, 0.028))
TOE_TIP = lambda s: Vector((s * 0.110, -0.180, 0.018))

ARM_UPPER, ARM_FORE = 0.280, 0.250
S_ELBOW, S_WRIST = ARM_UPPER, ARM_UPPER + ARM_FORE
S_HAND = S_WRIST + 0.035          # início do osso hand (wrist é curto, como no KayKit)
S_KNUCKLE = S_WRIST + 0.105

FINGERS = [  # nome, comprimento, raio, abertura (graus para o lado do indicador)
    ("pinky", 0.068, 0.0086, -7.0),
    ("ring", 0.084, 0.0094, -2.5),
    ("middle", 0.092, 0.0101, 1.5),
    ("index", 0.086, 0.0099, 6.0),
]
SEG = (0.45, 0.30, 0.25)
TOES = [0.034, 0.027, 0.024, 0.021, 0.018]      # do dedão (interno) ao mindinho
TOE_WIDTH = [0.29, 0.19, 0.18, 0.18, 0.16]


def arm_axes(side):
    a = math.radians(A_POSE_DEG)
    d = Vector((side * math.cos(a), 0.0, -math.sin(a)))
    up = Vector((side * math.sin(a), 0.0, math.cos(a)))
    return d, up


def torso_point(prof, a):
    z, hw, df, db, yc, p = prof
    s, c = math.sin(a), math.cos(a)
    x = hw * math.copysign(abs(s) ** p, s)
    y = yc - df * abs(c) ** p if c >= 0 else yc + db * abs(c) ** p
    return Vector((x, y, z))


def torso_part(j):
    if j >= 13:
        return "head"
    if j >= 10:
        return "neck"
    return "torso"


# --------------------------------------------------------------------------------------
# malha do corpo
# --------------------------------------------------------------------------------------
def build_body_mesh():
    mb = MeshBuilder()
    bm = mb.bm
    info = {"bones": {}, "chains": {}}

    # ---- tronco, pescoço e cabeça: um único tubo de 24 lados --------------------------
    T = []
    for j, prof in enumerate(TORSO):
        ring = []
        for k in range(N_T):
            a = TAU * k / N_T
            ring.append(mb.v(torso_point(prof, a), part=torso_part(j), j=j, k=k, a=a,
                             c=Vector((0.0, prof[4], prof[0]))))
        T.append(ring)
    hole_faces = set(HOLE_L) | set(HOLE_R)
    for j in range(len(T) - 1):
        skip = hole_faces if j in (J_ARMPIT, J_ARMPIT + 1) else ()
        mb.bridge(T[j], T[j + 1], skip=skip)
    inner = [k for k in range(min(HOLE_L) + 1, max(HOLE_L) + 1)]
    orphans = [T[J_ARMPIT + 1][k] for k in inner] + \
              [T[J_ARMPIT + 1][N_T - k] for k in inner]
    bmesh.ops.delete(bm, geom=orphans, context="VERTS")

    # feições simples (olhos, boca e sobrancelhas são malhas à parte)
    def push(j, k, dx=0.0, dy=0.0, dz=0.0):
        for kk, sx in ((k, 1.0), ((N_T - k) % N_T, -1.0)):
            T[j][kk].co += Vector((dx * sx, dy, dz))
            if k == 0:
                break
    push(15, 0, dy=-0.010)                      # ponta do nariz
    push(15, 1, dy=-0.002)
    push(14, 0, dy=-0.002)
    push(13, 0, dy=-0.005, dz=-0.004)           # queixo
    for k, f in ((0, 0.5), (1, 0.9), (2, 1.0), (3, 0.7)):
        push(17, k, dy=-0.005 * f)              # arco da sobrancelha
    for k in (2, 3):
        push(16, k, dy=0.004)                   # leve cavidade dos olhos
    push(15, 4, dx=0.003)                       # maçãs do rosto
    push(14, 4, dx=-0.002)

    # topo do crânio: anel interno + fechamento em quads
    prof = TORSO[-1]
    inner_ring = []
    for k in range(N_T):
        a = TAU * k / N_T
        p = torso_point((prof[0], prof[1] * 0.55, prof[2] * 0.55, prof[3] * 0.55,
                         prof[4], 1.0), a)
        p.z = prof[0] + (HEAD_TOP - prof[0]) * 0.72
        inner_ring.append(mb.v(p, part="head", j=len(TORSO), k=k, a=a,
                               c=Vector((0.0, prof[4], prof[0]))))
    mb.bridge(T[-1], inner_ring)
    # fechamento simétrico: degraus ligam cada vértice ao seu espelho (2 triângulos nas pontas)
    ir = inner_ring
    h = N_T // 2
    mb.quad(ir[0], ir[1], ir[N_T - 1])
    for k in range(1, h - 1):
        mb.quad(ir[k], ir[k + 1], ir[N_T - k - 1], ir[N_T - k])
    mb.quad(ir[h - 1], ir[h], ir[h + 1])

    # ---- orelhas: protuberância com concha -------------------------------------------
    for side, k in ((1, 6), (-1, N_T - 7)):
        face = bm.faces.get((T[15][k], T[15][k + 1], T[16][k + 1], T[16][k]))
        res = bmesh.ops.extrude_discrete_faces(bm, faces=[face])
        nf = res["faces"][0]
        cen = nf.calc_center_median()
        base = cen.copy()
        for vert in nf.verts:
            off = vert.co - cen
            vert.co = cen + Vector((off.x * 0.5, off.y * 0.80, off.z * 1.35)) \
                + Vector((side * 0.014, 0.008, 0.002))
            mb.adopt(vert, part="ear", side=side, c=base.copy(), a=0.0)

    # ---- virilha e pernas -------------------------------------------------------------
    T0 = T[0]
    mm = mb.v(Vector((0.0, 0.004, 0.846)), part="crotch", c=Vector((0, 0, 0.85)), a=0.0)
    half = N_T // 2
    for side in (1, -1):
        sfx = "l" if side > 0 else "r"
        if side > 0:
            loop = [T0[k] for k in range(0, half + 1)] + [mm]
        else:
            loop = [T0[0]] + [T0[N_T - k] for k in range(1, half + 1)] + [mm]
        H, K, A = HIP_J(side), KNEE_J(side), ANKLE_J(side)

        def on_leg(z):
            if z >= K.z:
                return H.lerp(K, (H.z - z) / (H.z - K.z))
            return K.lerp(A, (K.z - z) / (K.z - A.z))

        def knee_shape(a, u, v, t, amt=0.012):
            return u * (amt * max(0.0, math.cos(a)) ** 3)

        def calf_shape(a, u, v, t):
            return -u * (0.012 * max(0.0, -math.cos(a)) ** 2)

        def ankle_shape(a, u, v, t):
            return v * (0.006 * math.copysign(abs(math.sin(a)) ** 6, math.sin(a)))

        def heel_shape(a, u, v, t, amt=0.024):
            back = max(0.0, -math.cos(a)) ** 2
            return (-u * amt + t * amt * 0.5) * back

        def sole_shape(a, u, v, t):
            c = math.cos(a)
            return u * (0.0 if c > 0 else 0.010 * abs(c))  # achata a sola (u = dorso)

        lm = {"part": "leg", "side": side}
        fm = {"part": "foot", "side": side}
        E = []
        for z, ru, rv, bl, shape in (
            (0.800, 0.087, 0.090, 0.45, None),
            (0.710, 0.085, 0.086, 0.85, None),
            (0.620, 0.073, 0.073, 1.0, None),
            (0.545, 0.059, 0.059, 1.0, None),
            (0.490, 0.055, 0.057, 1.0, knee_shape),     # joelho
            (0.440, 0.052, 0.053, 1.0, None),
            (0.370, 0.056, 0.052, 1.0, calf_shape),     # panturrilha
            (0.280, 0.049, 0.046, 1.0, calf_shape),
            (0.190, 0.041, 0.038, 1.0, None),
            (0.140, 0.034, 0.032, 1.0, None),
            (0.100, 0.036, 0.034, 1.0,
             lambda a, u, v, t: ankle_shape(a, u, v, t) + heel_shape(a, u, v, t, 0.010)),  # tornozelo
        ):
            E.append(dict(c=on_leg(z), ru=ru, rv=rv, blend=bl, shape=shape, meta=lm))
        for c, ru, rv, shp in (
            (Vector((side * 0.106, -0.004, 0.056)), 0.028, 0.035, lambda a, u, v, t: heel_shape(a, u, v, t, 0.014)),  # calcanhar
            (Vector((side * 0.108, -0.055, 0.036)), 0.029, 0.041, sole_shape),
            (Vector((side * 0.110, -0.114, 0.027)), 0.025, 0.046, sole_shape),  # bola do pé
        ):
            E.append(dict(c=c, ru=ru, rv=rv, shape=shp, meta=fm))
        # base dos dedos do pé: retângulo arredondado com 6 colunas (5 dedos)
        Wt, Tt, Tb = 0.045, 0.016, 0.021
        total = 2 * Wt * 0.90
        col_v = [-Wt * 0.90]
        for w in TOE_WIDTH:
            col_v.append(col_v[-1] + w * total)
        d_degs = [-64.2857 + c * LEG_STEP for c in range(6)]
        s_degs = [-(115.714 + c * LEG_STEP) if c <= 2 else 115.714 + (5 - c) * LEG_STEP
                  for c in range(6)]

        def toe_pos(a, u, v, t):
            deg = ndeg(a)
            if abs(abs(deg) - 90.0) < 2.0:
                return u * ((Tt - Tb) * 0.5) + v * math.copysign(Wt, deg)
            if abs(deg) < 90.0:
                c = int(round((deg + 64.2857) / LEG_STEP))
                return u * Tt + v * col_v[c]
            c = int(round((-deg - 115.714) / LEG_STEP)) if deg < 0 else \
                5 - int(round((deg - 115.714) / LEG_STEP))
            return -u * Tb + v * col_v[c]

        toe_c = Vector((side * 0.110, -0.144, 0.023))
        E.append(dict(c=toe_c, pos=toe_pos, meta=fm))
        s, prev = 0.0, sum((vv.co for vv in loop), Vector()) / len(loop)
        for e in E:
            s += (e["c"] - prev).length
            e["meta"] = dict(e["meta"], s=s)
            prev = e["c"]
        rings, frames, Aang = extend_tube(mb, loop, E, Vector((0, -1, 0)), mirror=(side > 0),
                                          uniform=True, snap=TAU / LEG_SIDES,
                                          snap_offset=TAU / LEG_SIDES / 2)
        s_toe0 = E[-1]["meta"]["s"]
        info["chains"]["leg_" + sfx] = {
            "s_knee": E[4]["meta"]["s"], "s_ankle": E[10]["meta"]["s"],
            "s_ball": E[13]["meta"]["s"]}
        u_f, v_f, t_f = frames[-1]
        ring = rings[-1]
        by_deg = lambda dg, ring=ring, Aang=Aang: ring[angle_index(Aang, dg)]
        loops = split_digits(mb, by_deg, d_degs, s_degs, (-90.0, 90.0), toe_c, u_f, v_f, t_f,
                             col_v, mid_du=(Tt - Tb) * 0.5)
        for ti, (base, L) in enumerate(zip(loops, TOES)):
            B = sum((vv.co for vv in base), Vector()) / 6
            width = TOE_WIDTH[ti] * total
            r = width * 0.5 * 0.94
            tdir = rotate_vec(t_f, u_f.cross(t_f), 10.0)
            tdir = (tdir + v_f * (0.04 * (ti - 1))).normalized()
            tmeta = {"part": "foot", "side": side}
            TE = []
            for st, rs, bl in ((0.004, 1.0, 0.5), (L * 0.45, 0.96, 1.0), (L * 0.78, 0.86, 1.0),
                               (L * 0.97, 0.50, 1.0)):
                TE.append(dict(c=B + tdir * st, ru=r * rs * 0.82, rv=r * rs, blend=bl,
                               meta=dict(tmeta, s=s_toe0 + st)))
            trings, _, _ = extend_tube(mb, base, TE, u_f, mirror=(side > 0), uniform=False)
            mb.cap(trings[-1], start=0)

    # ---- braços e mãos ----------------------------------------------------------------
    for side in (1, -1):
        sfx = "l" if side > 0 else "r"
        hole_k = HOLE_L if side > 0 else HOLE_R
        k_lo, k_hi = min(hole_k), max(hole_k) + 1
        cols = list(range(k_lo, k_hi + 1)) if side > 0 else list(range(k_hi, k_lo - 1, -1))
        j0, j1, j2 = J_ARMPIT, J_ARMPIT + 1, J_ARMPIT + 2
        loop = [T[j0][k % N_T] for k in cols] + [T[j1][cols[-1] % N_T]] + \
               [T[j2][k % N_T] for k in reversed(cols)] + [T[j1][cols[0] % N_T]]
        J = SHOULDER_J(side)
        d, up = arm_axes(side)
        am = {"part": "arm", "side": side}
        hm = {"part": "hand", "side": side}

        def elbow_shape(a, u, v, t):
            return -v * (0.009 * max(0.0, -math.sin(a)) ** 4)

        def palm_pos(W, T_):
            def f(a, u, v, t):
                deg = ndeg(a)
                if abs(deg) <= 61:
                    du, dv = T_ * (1 - 0.12 * (deg / 60) ** 2), W * 0.85 * deg / 60
                elif abs(deg) >= 119:
                    du, dv = -T_ * 0.95, math.copysign(W * 0.85 * (180 - abs(deg)) / 60, deg)
                else:
                    du, dv = 0.0, math.copysign(W, deg)
                return u * du + v * dv
            return f

        E = []
        for s, ru, rv, bl, shape in (
            (0.040, 0.062, 0.063, 0.35, None),     # deltoide
            (0.085, 0.058, 0.058, 0.75, None),
            (0.150, 0.050, 0.052, 1.0, None),      # bíceps
            (0.215, 0.044, 0.045, 1.0, None),
            (0.255, 0.041, 0.042, 1.0, None),
            (S_ELBOW, 0.039, 0.040, 1.0, elbow_shape),   # cotovelo
            (0.305, 0.041, 0.041, 1.0, None),
            (0.360, 0.040, 0.045, 1.0, None),      # antebraço
            (0.430, 0.032, 0.039, 1.0, None),
            (0.500, 0.024, 0.033, 1.0, None),
            (S_WRIST, 0.021, 0.031, 1.0, None),    # pulso
        ):
            E.append(dict(c=J + d * s, ru=ru, rv=rv, blend=bl, shape=shape,
                          meta=dict(am, s=s)))
        for s, W, Th in ((S_WRIST + 0.027, 0.035, 0.017),
                         (S_WRIST + 0.065, 0.041, 0.019),
                         (S_KNUCKLE, 0.043, 0.0155)):
            E.append(dict(c=J + d * s, pos=palm_pos(W, Th), meta=dict(hm, s=s)))
        rings, frames, Aang = extend_tube(mb, loop, E, up, mirror=(side < 0),
                                          uniform=True, snap=TAU / 12)
        H1, H2, KR = rings[-3], rings[-2], rings[-1]
        u_h, v_h, t_h = frames[-1]
        idx = lambda deg, Aang=Aang: angle_index(Aang, deg)
        kc = J + d * S_KNUCKLE
        W_k = 0.043
        col_v = [W_k * 0.85 * (c - 2) / 2 for c in range(5)]
        loops = split_digits(mb, lambda dg, KR=KR: KR[idx(dg)],
                             [-60 + 30 * c for c in range(5)], [240 - 30 * c for c in range(5)],
                             (-90, 90), kc, u_h, v_h, t_h, col_v)
        info["bones"]["hand_" + sfx] = {"u": u_h.copy(), "v": v_h.copy(), "t": t_h.copy()}
        axis_curl = u_h.cross(t_h)                       # dobra para a palma
        for (fname, L, r0, splay), base in zip(FINGERS, loops):
            B = sum((vv.co for vv in base), Vector()) / 6
            dir0 = (t_h * math.cos(math.radians(splay)) +
                    v_h * math.sin(math.radians(splay))).normalized()
            dir0 = rotate_vec(dir0, axis_curl, 4.0)
            dir1 = rotate_vec(dir0, axis_curl, 9.0)
            dir2 = rotate_vec(dir1, axis_curl, 8.0)
            L1, L2, L3 = (L * SEG[0], L * SEG[1], L * SEG[2])
            J1 = B + dir0 * L1
            J2 = J1 + dir1 * L2
            TIP = J2 + dir2 * L3

            def at(s, B=B, J1=J1, J2=J2, d0=dir0, d1=dir1, d2=dir2, L1=L1, L2=L2):
                if s <= L1:
                    return B + d0 * s
                if s <= L1 + L2:
                    return J1 + d1 * (s - L1)
                return J2 + d2 * (s - L1 - L2)

            fmeta = {"part": "finger", "side": side, "finger": fname, "L1": L1, "L2": L2}
            FE = []
            for s, rs, bl in ((0.008, 1.02, 0.5), (L1 * 0.55, 0.97, 1.0), (L1, 0.99, 1.0),
                              (L1 + L2 * 0.5, 0.90, 1.0), (L1 + L2, 0.90, 1.0),
                              (L1 + L2 + L3 * 0.6, 0.82, 1.0), (L1 + L2 + L3 * 0.93, 0.50, 1.0)):
                FE.append(dict(c=at(s), ru=r0 * rs * 0.88, rv=r0 * rs, blend=bl,
                               meta=dict(fmeta, s=s)))
            frings, _, _ = extend_tube(mb, base, FE, u_h, mirror=(side < 0), uniform=False)
            mb.cap(frings[-1], start=0)
            info["bones"][f"{fname}_{sfx}"] = (B, J1, J2, TIP)

        # polegar: sai de um furo 2x1 no lado da palma, perto do indicador
        k90, k120, k150 = idx(90), idx(120), idx(150)
        for a_, b_ in ((k90, k120), (k120, k150)):
            face = bm.faces.get((H1[a_], H1[b_], H2[b_], H2[a_]))
            bmesh.ops.delete(bm, geom=[face], context="FACES_ONLY")
        tloop = [H1[k90], H1[k120], H1[k150], H2[k150], H2[k120], H2[k90]]
        TB = sum((vv.co for vv in tloop), Vector()) / 6
        u1, v1, t1 = frames[-3]
        tdir0 = (t1 * 0.45 + v1 * 0.75 - u1 * 0.42).normalized()
        bend_axis = tdir0.cross(t1).normalized()
        tdir1 = rotate_vec(tdir0, bend_axis, 16.0)
        tdir2 = rotate_vec(tdir1, bend_axis, 10.0)
        TL = (0.040, 0.034, 0.030)
        TJ1 = TB + tdir0 * TL[0]
        TJ2 = TJ1 + tdir1 * TL[1]
        TTIP = TJ2 + tdir2 * TL[2]

        def tat(s):
            if s <= TL[0]:
                return TB + tdir0 * s
            if s <= TL[0] + TL[1]:
                return TJ1 + tdir1 * (s - TL[0])
            return TJ2 + tdir2 * (s - TL[0] - TL[1])

        tmeta = {"part": "thumb", "side": side, "L1": TL[0], "L2": TL[1]}
        TE = []
        for s, r, bl in ((0.010, 0.0165, 0.45), (0.024, 0.0150, 1.0), (TL[0], 0.0135, 1.0),
                         (TL[0] + 0.016, 0.0128, 1.0), (TL[0] + TL[1], 0.0120, 1.0),
                         (TL[0] + TL[1] + 0.016, 0.0108, 1.0), (sum(TL) * 0.97, 0.0062, 1.0)):
            TE.append(dict(c=tat(s), ru=r * 0.9, rv=r, blend=bl, meta=dict(tmeta, s=s)))
        trings, _, _ = extend_tube(mb, tloop, TE, -u1, mirror=(side < 0), uniform=False)
        mb.cap(trings[-1], start=0)
        info["bones"][f"thumb_{sfx}"] = (TB, TJ1, TJ2, TTIP)
        info["bones"][f"handslot_{sfx}"] = J + d * (S_WRIST + 0.072) - u_h * 0.032

    # ---- sola plana ----------------------------------------------------------------
    for vert in bm.verts:
        if mb.m(vert).get("part") == "foot" and vert.co.z < 0.010:
            vert.co.z = 0.0
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return mb, info


# --------------------------------------------------------------------------------------
# rosto: olhos, sobrancelhas e boca (malhas finas presas ao osso da cabeça)
# --------------------------------------------------------------------------------------
MAT_INDEX = {"Mat_Skin": 0, "Mat_EyeWhite": 1, "Mat_EyeIris": 2, "Mat_Pupil": 3,
             "Mat_Lash": 4, "Mat_Brow": 5, "Mat_Mouth": 6, "Mat_Outline": 7}


def add_face_details(mb):
    bm = mb.bm

    def orient(f, n_out):
        if f.normal.dot(n_out) < 0:
            f.normal_flip()

    def disk(center, n_out, right, up, rx, ry, segs, mat, part, curve=0.0, ec=None, extra=None,
             pinch=0.0, tilt=0.0):
        """Disco elíptico; pinch afina os cantos (amêndoa), tilt ergue o canto +right."""
        ring = []
        for i in range(segs):
            a = TAU * i / segs
            ca, sa = math.cos(a), math.sin(a)
            off = right * (ca * rx) + up * (sa * ry * (1.0 - pinch * ca * ca) + tilt * ca)
            meta = dict(part=part, c=center.copy(), ec=(ec or center).copy(), a=a)
            meta.update(extra or {})
            ring.append(mb.v(center + off - n_out * curve, **meta))
        meta = dict(part=part, c=center.copy(), ec=(ec or center).copy(), a=0.0)
        meta.update(extra or {})
        mid = mb.v(center.copy(), **meta)
        for i in range(segs):
            f = bm.faces.new((mid, ring[i], ring[(i + 1) % segs]))
            f.normal_update()
            orient(f, n_out)
            mb.face_mat[f] = mat

    def strip(points_out, points_in, n_out, mat, part, ec, extra=None):
        prev = None
        verts = []
        for po, pi in zip(points_out, points_in):
            meta = dict(part=part, c=ec.copy(), ec=ec.copy(), a=0.0)
            meta.update(extra or {})
            a = mb.v(po, **meta)
            b = mb.v(pi, **dict(meta))
            verts.append((a, b))
        for (a0, b0), (a1, b1) in zip(verts, verts[1:]):
            f = bm.faces.new((a0, a1, b1, b0))
            f.normal_update()
            orient(f, n_out)
            mb.face_mat[f] = mat

    prof = TORSO[16]
    for side in (1, -1):
        a = side * math.radians(24.0)
        p = torso_point(prof, a)
        p.y += 0.004  # acompanha a cavidade dos olhos
        n_out = Vector((math.sin(a) * 0.9, -math.cos(a), 0.08)).normalized()
        right = Vector((math.cos(a), math.sin(a), 0.0)).normalized()
        up = n_out.cross(right).normalized()
        if up.z < 0:
            up = -up
        out_dir = right * side  # para fora do rosto
        ec = p + n_out * 0.0016
        # olho amendoado (mais largo que alto), canto externo levemente erguido
        RX, RY = 0.0240, 0.0168
        tilt = 0.0022 * side                    # positivo ergue o lado +right (externo no esquerdo)
        disk(ec, n_out, right, up, RX, RY, 16, MAT_INDEX["Mat_EyeWhite"], "eye", 0.0030,
             pinch=0.35, tilt=tilt)
        ic = ec + n_out * 0.0007 + out_dir * -0.0010 + up * 0.0008
        disk(ic, n_out, right, up, 0.0130, 0.0155, 14, MAT_INDEX["Mat_EyeIris"], "eye", 0.0018,
             ec=ec)
        pc = ic + n_out * 0.0005
        disk(pc, n_out, right, up, 0.0058, 0.0070, 10, MAT_INDEX["Mat_Pupil"], "eye", 0.0008,
             ec=ec)
        hc = pc + n_out * 0.0006 + out_dir * 0.0040 + up * 0.0055
        disk(hc, n_out, right, up, 0.0026, 0.0030, 8, MAT_INDEX["Mat_EyeWhite"], "eye", 0.0,
             ec=ec)
        # linha da pálpebra superior (grossa, estilo anime), engrossando no canto externo
        po, pi = [], []
        for i in range(11):
            t = i / 10.0
            ang = math.radians(195 - 210 * t) if side > 0 else math.radians(-15 + 210 * t)
            outer = 1.0 + (0.20 if t > 0.75 and side > 0 or t < 0.25 and side < 0 else 0.08)
            ca = math.cos(ang)
            lid = math.sin(ang) * RY * (1.0 - 0.35 * ca * ca) + tilt * ca
            r_o = Vector((ca * RX * outer, 0, lid * 1.10 + 0.0012))
            r_i = Vector((ca * RX * 0.98, 0, lid * 0.92))
            w_tail = smoothstep(0.7, 1.0, t) if side > 0 else smoothstep(0.7, 1.0, 1 - t)
            base = ec + n_out * 0.0024
            po.append(base + right * r_o.x + up * r_o.z + out_dir * 0.004 * w_tail)
            pi.append(base + right * r_i.x + up * r_i.z - n_out * 0.0006)
        strip(po, pi, n_out, MAT_INDEX["Mat_Lash"], "lash", ec)
        # sobrancelha fina (material próprio: pode ser escondida ou tingida)
        po, pi = [], []
        bc = ec + up * 0.028 + n_out * 0.003
        for i in range(7):
            t = i / 6.0
            x = (-0.016 + 0.034 * t)
            arch = 0.004 * math.sin(math.pi * t) - 0.002 * t
            thick = 0.0042 * (1.0 - 0.55 * t)
            xx = x * side
            # t=0 no lado interno (perto do nariz)
            po.append(bc + right * xx + up * (arch + thick * 0.5))
            pi.append(bc + right * xx + up * (arch - thick * 0.5))
        strip(po, pi, n_out, MAT_INDEX["Mat_Brow"], "brow", bc,
              extra={"side": side})
    # nariz: pequena ponta em domo, sem contorno (pele)
    pn = torso_point(TORSO[15], 0.0) + Vector((0.0, -0.0045, -0.006))
    n_nose = Vector((0.0, -1.0, -0.25)).normalized()
    if WITH_BODY_NOSE:
        disk(pn, n_nose, Vector((1, 0, 0)), Vector((0, 0.25, 1)).normalized(), 0.0075, 0.0120,
             10, MAT_INDEX["Mat_Skin"], "nose", 0.0060)
    # boca
    pm = torso_point(TORSO[14], 0.0) + Vector((0.0, -0.0024, -0.006))
    n_out = Vector((0.0, -1.0, 0.05)).normalized()
    disk(pm, n_out, Vector((1, 0, 0)), Vector((0, 0, 1)), 0.0100, 0.0020, 10,
         MAT_INDEX["Mat_Mouth"], "mouth", 0.0015)


# --------------------------------------------------------------------------------------
# pesos
# --------------------------------------------------------------------------------------
def chain_weights(s, bones, bounds):
    U = [1.0] + [smoothstep(t - b, t + b, s) for (t, b) in bounds] + [0.0]
    w = {}
    for j, name in enumerate(bones):
        val = U[j] * (1.0 - U[j + 1])
        if val > 1e-4:
            w[name] = w.get(name, 0.0) + val
    return w


def joint(center, width_flex, width_ext, shift_flex, shift_ext, f_ext):
    """Limite de transição de uma articulação, assimétrico em volta do anel.

    f_ext = 1 no lado extensor (ponta do cotovelo, rótula, glúteo, topo do ombro), onde a
    pele estica e precisa de transição larga; f_ext = 0 no lado flexor (dobra), onde a
    transição curta e puxada para o osso pai evita que o volume colapse.
    """
    return (center + shift_flex + (shift_ext - shift_flex) * f_ext,
            width_flex + (width_ext - width_flex) * f_ext)


def mix(*pairs):
    out = {}
    for fac, w in pairs:
        if fac <= 0:
            continue
        for k, val in w.items():
            out[k] = out.get(k, 0.0) + val * fac
    return out


def vertex_weights(m, co, info):
    part = m.get("part")
    side = m.get("side", 1 if co.x >= 0 else -1)
    sfx = "l" if side > 0 else "r"
    if part in FACE_PARTS:
        return {"head": 1.0}
    if part in ("torso", "neck", "crotch"):
        zc = chain_weights(co.z, ["hips", "spine", "chest", "neck", "head"],
                           [(1.03, 0.05), (1.17, 0.05), (1.465, 0.02), (1.56, 0.018)])
        if part == "crotch":
            return mix((0.6, {"hips": 1.0}), (0.2, {"upperleg.l": 1.0}),
                       (0.2, {"upperleg.r": 1.0}))
        ax = abs(co.x)
        sd = 1 if co.x >= 0 else -1
        ssfx = "l" if sd > 0 else "r"
        f_sh = smoothstep(0.07, 0.15, ax) * smoothstep(1.20, 1.31, co.z) * \
            (1.0 - smoothstep(1.43, 1.47, co.z))
        if f_sh > 0:
            J = SHOULDER_J(sd)
            d, _ = arm_axes(sd)
            s_arm = (co - J).dot(d)
            aw = chain_weights(s_arm, [f"shoulder.{ssfx}", f"upperarm.{ssfx}"], [(0.0, 0.045)])
            sh = mix((0.55, aw), (0.45, {f"shoulder.{ssfx}": 1.0}))
            zc = mix((1.0 - f_sh, zc), (f_sh, sh))
        f_tr = smoothstep(0.05, 0.11, ax) * bump(co.z, 1.38, 1.50) * 0.5
        if f_tr > 0:
            zc = mix((1.0 - f_tr, zc), (f_tr, {f"shoulder.{ssfx}": 1.0}))
        f_leg = (1.0 - smoothstep(0.87, 1.0, co.z)) * smoothstep(0.02, 0.09, ax) * 0.5
        if f_leg > 0:
            zc = mix((1.0 - f_leg, zc), (f_leg, {f"upperleg.{ssfx}": 1.0}))
        return zc
    if part in ("arm", "hand"):
        a = m.get("a", 0.0)
        top = 0.5 + 0.5 * math.cos(a)          # u = topo do ombro
        back = 0.5 - 0.5 * math.sin(a)         # -v = ponta do cotovelo
        return chain_weights(m["s"], [f"shoulder.{sfx}", f"upperarm.{sfx}", f"lowerarm.{sfx}",
                                      f"wrist.{sfx}", f"hand.{sfx}"],
                             [joint(0.0, 0.035, 0.065, 0.0, 0.010, top),
                              joint(S_ELBOW, 0.020, 0.042, -0.006, 0.006, back),
                              (S_WRIST, 0.018), (S_HAND, 0.016)])
    if part == "finger":
        f = m["finger"]
        return chain_weights(m["s"], [f"hand.{sfx}", f"{f}.01.{sfx}", f"{f}.02.{sfx}",
                                      f"{f}.03.{sfx}"],
                             [(0.0, 0.006), (m["L1"], 0.006), (m["L1"] + m["L2"], 0.005)])
    if part == "thumb":
        return chain_weights(m["s"], [f"hand.{sfx}", f"thumb.01.{sfx}", f"thumb.02.{sfx}",
                                      f"thumb.03.{sfx}"],
                             [(0.004, 0.010), (m["L1"], 0.008), (m["L1"] + m["L2"], 0.007)])
    if part in ("leg", "foot"):
        ch = info["chains"]["leg_" + sfx]
        a = m.get("a", 0.0) if part == "leg" else 0.0
        front = 0.5 + 0.5 * math.cos(a)        # u = frente (rótula)
        return chain_weights(m["s"], ["hips", f"upperleg.{sfx}", f"lowerleg.{sfx}",
                                      f"foot.{sfx}", f"toes.{sfx}"],
                             [joint(0.0, 0.070, 0.035, 0.010, -0.005, front),
                              joint(ch["s_knee"], 0.022, 0.048, -0.008, 0.008, front),
                              (ch["s_ankle"], 0.03), (ch["s_ball"], 0.02)])
    return {"hips": 1.0}


def vertex_region(m, co, info):
    part = m.get("part")
    if part in FACE_PARTS:
        return "head"
    if part == "neck":
        return "neck"
    if part == "crotch":
        return "pelvis"
    if part == "torso":
        return "pelvis" if m["j"] <= 1 else "torso"
    if part == "arm":
        return "upperarm" if m["s"] <= S_ELBOW else "forearm"
    if part in ("hand", "finger", "thumb"):
        return "hand"
    if part == "leg":
        ch = info["chains"]["leg_" + ("l" if m["side"] > 0 else "r")]
        return "thigh" if m["s"] <= ch["s_knee"] else "calf"
    if part == "foot":
        return "foot"
    return "torso"


# --------------------------------------------------------------------------------------
# shape keys
# --------------------------------------------------------------------------------------
BODY_KEYS = ["body_masculine", "body_feminine", "body_muscular", "body_thin", "body_heavy",
             "shoulders_wide", "head_size"]
FACE_KEYS = ["face_width", "jaw_width", "chin_length", "cheeks_full", "brow_ridge",
             "eye_height", "eye_size", "ear_size", "ear_pointed",
             # formatos para o criador de personagem
             "face_long", "chin_pointed", "eye_round", "eye_narrow", "eye_tilt_up",
             "eye_tilt_down", "mouth_wide", "mouth_full"]
EXPR_KEYS = ["expr_blink", "expr_angry", "expr_sad", "expr_mouth_open", "expr_smile"]


def key_offset(key, m, co, info):
    part = m.get("part")
    Z = Vector()
    c = m.get("c", co)
    r = co - c
    j = m.get("j", -1)
    s = m.get("s", 0.0)
    is_torso = part in ("torso", "neck", "crotch")
    leg_ch = None
    if part in ("leg", "foot"):
        leg_ch = info["chains"]["leg_" + ("l" if m["side"] > 0 else "r")]

    def front(rr):
        return max(0.0, -rr.y / max(rr.length, 1e-6))

    def back(rr):
        return max(0.0, rr.y / max(rr.length, 1e-6))

    # ---- corpo ----
    if key == "body_muscular":
        if part == "arm":
            return r * (0.17 * bump(s, 0.0, 0.26) + 0.14 * bump(s, 0.29, 0.47))
        if part == "leg":
            f = 0.12 * bump(s, 0.0, leg_ch["s_knee"] - 0.02)
            f += 0.16 * bump(s, leg_ch["s_knee"] + 0.02, leg_ch["s_knee"] + 0.30) * (0.4 + back(r))
            return r * f
        if is_torso:
            fx = 0.07 * bump(co.z, 1.18, 1.47)
            fy = 0.12 * bump(co.z, 1.18, 1.45) * (0.5 + front(r))
            off = Vector((r.x * fx, r.y * fy, 0.0))
            if j == 9:
                off.z += 0.010
            if part == "neck":
                off += Vector((r.x, r.y, 0)) * 0.14
            return off
        return Z
    if key == "body_thin":
        if part in ("arm", "leg"):
            return r * -0.13
        if part in ("finger", "thumb", "hand"):
            return r * -0.05
        if part == "foot":
            return r * -0.04
        if is_torso:
            f = -0.10 * (1.0 - 0.6 * smoothstep(1.40, 1.48, co.z))
            return Vector((r.x * f, r.y * f, 0.0))
        return Z
    if key == "body_heavy":
        if part == "arm":
            return r * (0.17 * (1 - smoothstep(0.2, 0.5, s)) + 0.06)
        if part == "leg":
            return r * (0.18 * (1 - smoothstep(0.1, leg_ch["s_knee"] + 0.2, s)) + 0.07)
        if part in ("hand", "finger", "thumb", "foot"):
            return r * 0.05
        if is_torso:
            belly = bump(co.z, 0.93, 1.34)
            off = Vector((r.x * (0.04 + 0.14 * belly), r.y * 0.06, 0.0))
            off.y += -0.055 * belly * front(r) ** 1.5
            off.y += 0.02 * bump(co.z, 0.86, 1.06) * back(r)
            if part == "neck":
                off += Vector((r.x, r.y, 0)) * 0.16
            return off
        if part == "head" and j in (13, 14):
            return Vector((r.x * 0.07, 0.0, 0.0))
        return Z
    if key == "body_masculine":
        if is_torso:
            fx = 0.075 * bump(co.z, 1.20, 1.50) - 0.045 * bump(co.z, 0.84, 1.08) \
                + 0.03 * bump(co.z, 1.04, 1.20)
            off = Vector((r.x * fx, r.y * 0.04 * bump(co.z, 1.2, 1.45), 0.0))
            if part == "neck":
                off += Vector((r.x, r.y, 0)) * 0.13
            return off
        if part == "arm":
            return r * 0.06
        if part == "head" and j in (13, 14):
            return Vector((r.x * (0.09 if j == 13 else 0.05), 0.0, -0.003 if j == 13 else 0.0))
        if part == "head" and j == 17:
            return Vector((0.0, -0.004 * front(r) ** 2, 0.0))
        return Z
    if key == "body_feminine":
        if is_torso:
            fx = -0.07 * bump(co.z, 1.24, 1.48) - 0.09 * bump(co.z, 1.02, 1.22) \
                + 0.11 * bump(co.z, 0.80, 1.07)
            fy = -0.06 * bump(co.z, 1.02, 1.22)
            off = Vector((r.x * fx, r.y * fy, 0.0))
            off.y += 0.022 * bump(co.z, 0.84, 1.05) * back(r) ** 1.5
            if part == "neck":
                off += Vector((r.x, r.y, 0)) * -0.09
            return off
        if part == "leg":
            return r * 0.08 * bump(s, -0.1, 0.34)
        if part == "arm":
            return r * -0.06
        if part == "head" and j in (13, 14):
            return Vector((r.x * (-0.07 if j == 13 else -0.03), 0.0, 0.0))
        return Z
    if key == "shoulders_wide":
        if part == "arm":
            return r * 0.20 * bump(s, -0.06, 0.19)
        if is_torso and abs(co.x) > 0.06:
            return Vector((r.x * 0.07 * bump(co.z, 1.28, 1.48), 0.0,
                           0.006 * bump(co.z, 1.38, 1.49)))
        return Z
    if key == "head_size":
        w = 1.0 if part in FACE_PARTS else (0.3 if j == 12 else 0.0)
        return (co - Vector((0.0, 0.0, 1.555))) * 0.14 * w

    # ---- rosto ----
    if part not in FACE_PARTS:
        return Z
    ec = m.get("ec")
    if key == "face_width":
        if part == "head" and 13 <= j <= 18:
            return Vector((r.x * 0.09 * (1.0 if j <= 16 else 0.5), 0.0, 0.0))
        if part in ("eye", "lash", "brow", "mouth"):
            return Vector((co.x * 0.06, 0.0, 0.0))
        return Z
    if key == "jaw_width" and part == "head" and j in (13, 14):
        return Vector((r.x * (0.16 if j == 13 else 0.08), 0.0, 0.0))
    if key == "chin_length" and part == "head" and j == 13:
        f = front(r) ** 2
        return Vector((0.0, -0.007 * f, -0.016 * f))
    if key == "cheeks_full" and part == "head" and j in (14, 15):
        a = abs(wrap(m.get("a", 0.0)))
        return r * 0.09 * bump(a, math.radians(15), math.radians(95))
    if key == "brow_ridge" and part == "head" and j in (16, 17, 18):
        return Vector((0.0, -0.009 * front(r) ** 2 * (1.0 if j == 17 else 0.4), 0.0))
    if key == "eye_height" and part in ("eye", "lash", "brow"):
        return Vector((0.0, 0.0, 0.010))
    if key == "eye_size" and part in ("eye", "lash"):
        return (co - ec) * 0.25
    if key in ("ear_size", "ear_pointed") and part == "ear":
        rr = co - m["c"]
        if key == "ear_size":
            return rr * 0.6
        up = max(0.0, rr.z) / 0.02
        return Vector((m["side"] * 0.006 * up, 0.018 * up, 0.042 * up))
    if key == "face_long":
        if part == "head" and 13 <= j <= 15:
            return Vector((0.0, 0.0, -0.012 * {13: 1.0, 14: 0.6, 15: 0.25}[j]))
        if part == "mouth":
            return Vector((0.0, 0.0, -0.007))
        return Z
    if key == "chin_pointed" and part == "head" and j == 13:
        f = front(r)
        return Vector((-r.x * 0.30 * f, -0.004 * f * f, -0.006 * f * f))
    if key in ("eye_round", "eye_narrow") and part in ("eye", "lash"):
        k = 0.32 if key == "eye_round" else -0.38
        return Vector((0.0, 0.0, (co.z - ec.z) * k))
    if key in ("eye_tilt_up", "eye_tilt_down") and part in ("eye", "lash"):
        outward = (co.x - ec.x) * (1.0 if ec.x >= 0 else -1.0)
        n = max(-1.0, min(1.0, outward / 0.024))
        return Vector((0.0, 0.0, (0.0045 if key == "eye_tilt_up" else -0.0045) * n))
    if key == "mouth_wide" and part == "mouth":
        return Vector(((co.x - m["c"].x) * 0.5, 0.0, 0.0))
    if key == "mouth_full" and part == "mouth":
        return Vector((0.0, 0.0, (co.z - m["c"].z) * 1.4))
    # ---- expressões ----
    if key == "expr_blink" and part in ("eye", "lash"):
        target_z = ec.z - 0.006
        return Vector((0.0, 0.0, (target_z - co.z) * 0.92))
    if key == "expr_angry":
        if part == "brow":
            inner = 1.0 - min(1.0, abs(co.x) / 0.06)
            return Vector((0.0, -0.001, -0.008 * inner + 0.002))
        if part == "lash":
            return Vector((0.0, 0.0, -0.004))
        return Z
    if key == "expr_sad" and part == "brow":
        inner = 1.0 - min(1.0, abs(co.x) / 0.06)
        return Vector((0.0, 0.0, 0.007 * inner - 0.002))
    if key == "expr_mouth_open" and part == "mouth":
        return Vector(((co.x - m["c"].x) * -0.25, 0.0, (co.z - m["c"].z) * 3.5 - 0.002))
    if key == "expr_smile" and part == "mouth":
        x = co.x - m["c"].x
        return Vector((x * 0.25, 0.0, 30.0 * x * x))
    return Z


# --------------------------------------------------------------------------------------
# materiais
# --------------------------------------------------------------------------------------
PALETTE = {  # claro, sombra, brilho de borda
    "Mat_Skin": ("#f2c8a2", "#d79a80", "#fff1e0"),
    "Mat_EyeWhite": ("#fbf7f0", "#ddd2c6", None),
    "Mat_EyeIris": ("#7a4b2c", "#4e2e1c", None),
    "Mat_Pupil": ("#2a1a14", "#1d120e", None),
    "Mat_Lash": ("#2e1c17", "#24150f", None),
    "Mat_Brow": ("#5b3a2a", "#45291d", None),
    "Mat_Mouth": ("#9c544a", "#7a3e36", None),
}
OUTLINE_HEX = "#0e0b0a"  # contorno preto (bold outline)


def toon_material(name, lit, shade, rim=None, threshold=0.30):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nodes, links = nt.nodes, nt.links
    nodes.clear()
    out = nodes.new("ShaderNodeOutputMaterial")
    out.location = (1100, 0)
    diff = nodes.new("ShaderNodeBsdfDiffuse")
    diff.location = (-500, 0)
    s2r = nodes.new("ShaderNodeShaderToRGB")
    s2r.location = (-300, 0)
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.label = "Cel (sombra / luz)"
    ramp.location = (-100, 0)
    ramp.color_ramp.interpolation = "CONSTANT"
    e0, e1 = ramp.color_ramp.elements
    ramp.color_ramp.interpolation = "EASE"
    e0.position, e0.color = max(0.0, threshold - 0.06), srgb(shade)
    e1.position, e1.color = threshold + 0.06, srgb(lit)
    links.new(diff.outputs["BSDF"], s2r.inputs["Shader"])
    links.new(s2r.outputs["Color"], ramp.inputs["Fac"])
    color = ramp.outputs["Color"]
    if rim:
        lw = nodes.new("ShaderNodeLayerWeight")
        lw.location = (-100, -260)
        lw.inputs["Blend"].default_value = 0.35
        rr = nodes.new("ShaderNodeValToRGB")
        rr.label = "Brilho de borda"
        rr.location = (100, -260)
        rr.color_ramp.interpolation = "CONSTANT"
        a0, a1 = rr.color_ramp.elements
        a0.position, a0.color = 0.0, (0, 0, 0, 1)
        a1.position, a1.color = 0.66, (1, 1, 1, 1)
        links.new(lw.outputs["Facing"], rr.inputs["Fac"])
        bw = nodes.new("ShaderNodeRGBToBW")
        bw.location = (-100, -120)
        links.new(s2r.outputs["Color"], bw.inputs["Color"])
        lit_mask = nodes.new("ShaderNodeMath")
        lit_mask.operation = "GREATER_THAN"
        lit_mask.location = (100, -80)
        lit_mask.inputs[1].default_value = threshold
        links.new(bw.outputs["Val"], lit_mask.inputs[0])
        sep = nodes.new("ShaderNodeRGBToBW")
        sep.location = (300, -300)
        links.new(rr.outputs["Color"], sep.inputs["Color"])
        mul = nodes.new("ShaderNodeMath")
        mul.operation = "MULTIPLY"
        mul.location = (300, -180)
        links.new(lit_mask.outputs[0], mul.inputs[0])
        links.new(sep.outputs["Val"], mul.inputs[1])
        rim_fac = nodes.new("ShaderNodeMath")
        rim_fac.operation = "MULTIPLY"
        rim_fac.location = (500, -180)
        rim_fac.inputs[1].default_value = 0.40
        links.new(mul.outputs[0], rim_fac.inputs[0])
        mx = nodes.new("ShaderNodeMix")
        mx.data_type = "RGBA"
        mx.location = (700, 0)
        links.new(rim_fac.outputs[0], mx.inputs["Factor"])
        links.new(color, mx.inputs["A"])
        mx.inputs["B"].default_value = srgb(rim)
        color = mx.outputs["Result"]
    tc = nodes.new("ShaderNodeTexCoord")
    tc.location = (300, 300)
    nz = nodes.new("ShaderNodeTexNoise")
    nz.location = (500, 300)
    nz.inputs["Scale"].default_value = 9.0
    nz.inputs["Detail"].default_value = 3.0
    links.new(tc.outputs["Object"], nz.inputs["Vector"])
    paint = nodes.new("ShaderNodeMapRange")
    paint.location = (700, 300)
    paint.inputs["To Min"].default_value = 0.95
    paint.inputs["To Max"].default_value = 1.04
    links.new(nz.outputs["Fac"], paint.inputs["Value"])
    mulc = nodes.new("ShaderNodeMix")
    mulc.data_type = "RGBA"
    mulc.blend_type = "MULTIPLY"
    mulc.location = (800, 120)
    mulc.inputs["Factor"].default_value = 1.0
    links.new(color, mulc.inputs["A"])
    links.new(paint.outputs["Result"], mulc.inputs["B"])
    color = mulc.outputs["Result"]
    emis = nodes.new("ShaderNodeEmission")
    emis.location = (1000, 0)
    links.new(color, emis.inputs["Color"])
    links.new(emis.outputs["Emission"], out.inputs["Surface"])
    m.diffuse_color = srgb(lit)
    m["toon_lit"] = lit
    m["toon_shade"] = shade
    return m


def emission_material(name, hex_color, backface_cull=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    nodes.clear()
    out = nodes.new("ShaderNodeOutputMaterial")
    emis = nodes.new("ShaderNodeEmission")
    emis.inputs["Color"].default_value = srgb(hex_color)
    links.new(emis.outputs["Emission"], out.inputs["Surface"])
    m.use_backface_culling = backface_cull
    m.diffuse_color = srgb(hex_color)
    m["toon_lit"] = hex_color
    return m


# --------------------------------------------------------------------------------------
# rig
# --------------------------------------------------------------------------------------
def signed_angle(a, b, n):
    ang = a.angle(b)
    return -ang if n.dot(a.cross(b)) < 0 else ang


def pole_angle(base_head, base_tail, base_x, ik_tail, pole):
    pole_normal = (ik_tail - base_head).cross(pole - base_head)
    proj = pole_normal.cross(base_tail - base_head)
    return signed_angle(base_x, proj, base_tail - base_head)


def make_widgets(col):
    shapes = {}

    def circle(name, r=1.0, segs=32, axis="Y"):
        me = bpy.data.meshes.new(name)
        verts = []
        for i in range(segs):
            a = TAU * i / segs
            x, z = math.cos(a) * r, math.sin(a) * r
            verts.append((x, 0.0, z) if axis == "Y" else (x, z, 0.0))
        me.from_pydata(verts, [(i, (i + 1) % segs) for i in range(segs)], [])
        ob = bpy.data.objects.new(name, me)
        col.objects.link(ob)
        shapes[name] = ob
        return ob

    circle("WGT_Circle", 1.0, axis="Y")      # anel perpendicular ao osso (eixo Y do osso)
    circle("WGT_Ground", 1.0, axis="Z")
    me = bpy.data.meshes.new("WGT_Box")
    v = [(x, y, z) for x in (-1, 1) for y in (0, 1) for z in (-1, 1)]
    e = [(0, 1), (2, 3), (4, 5), (6, 7), (0, 2), (1, 3), (4, 6), (5, 7), (0, 4), (1, 5), (2, 6),
         (3, 7)]
    me.from_pydata(v, e, [])
    ob = bpy.data.objects.new("WGT_Box", me)
    col.objects.link(ob)
    shapes["WGT_Box"] = ob
    me = bpy.data.meshes.new("WGT_Diamond")
    me.from_pydata([(0, 0, 1), (1, 0, 0), (0, 0, -1), (-1, 0, 0)],
                   [(0, 1), (1, 2), (2, 3), (3, 0)], [])
    ob = bpy.data.objects.new("WGT_Diamond", me)
    col.objects.link(ob)
    shapes["WGT_Diamond"] = ob
    return shapes


def build_rig(info, col, widgets):
    arm = bpy.data.armatures.new("HB_Armature")
    rig = bpy.data.objects.new("HB_Rig", arm)
    col.objects.link(rig)
    rig.show_in_front = True
    arm.display_type = "OCTAHEDRAL"
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.edit_bones
    defs = {}

    def bone(name, head, tail, parent=None, roll_to=None, deform=True, connect=False):
        b = eb.new(name)
        b.head, b.tail = Vector(head), Vector(tail)
        if roll_to is not None:
            b.align_roll(Vector(roll_to))
        if parent:
            b.parent = eb[parent]
            b.use_connect = connect
        b.use_deform = deform
        defs[name] = b
        return b

    front = (0, -1, 0)
    bone("root", (0, 0, 0), (0, -0.25, 0), roll_to=(0, 0, 1))
    bone("hips", (0, 0, 0.93), (0, 0, 1.03), "root", front)
    bone("spine", (0, 0, 1.03), (0, 0, 1.17), "hips", front, connect=True)
    bone("chest", (0, 0, 1.17), (0, 0.004, 1.46), "spine", front, connect=True)
    bone("neck", (0, 0.004, 1.46), (0, 0.0, 1.555), "chest", front, connect=True)
    bone("head", (0, 0.0, 1.555), (0, 0.0, 1.80), "neck", front, connect=True)
    for side in (1, -1):
        sfx = "l" if side > 0 else "r"
        J = SHOULDER_J(side)
        d, up = arm_axes(side)
        bone(f"shoulder.{sfx}", (side * 0.025, -0.002, 1.440), J, "chest", (0, 0, 1))
        # cotovelo 1 cm atrás da linha do braço: pré-dobra que orienta o IK, e eixo Z
        # para a frente, assim o X local é a dobradiça (girar em X dobra para a frente)
        E_ = J + d * S_ELBOW + Vector((0.0, 0.010, 0.0))
        W_ = J + d * S_WRIST
        bone(f"upperarm.{sfx}", J, E_, f"shoulder.{sfx}", front, connect=True)
        bone(f"lowerarm.{sfx}", E_, W_, f"upperarm.{sfx}", front, connect=True)
        bone(f"wrist.{sfx}", W_, J + d * S_HAND, f"lowerarm.{sfx}", up, connect=True)
        bone(f"hand.{sfx}", J + d * S_HAND, J + d * S_KNUCKLE, f"wrist.{sfx}", up, connect=True)
        hf = info["bones"]["hand_" + sfx]
        hs = info["bones"][f"handslot_{sfx}"]
        bone(f"handslot.{sfx}", hs, hs - hf["v"] * 0.06, f"hand.{sfx}", hf["u"])
        for fname in ("thumb", "index", "middle", "ring", "pinky"):
            B, J1, J2, TIP = info["bones"][f"{fname}_{sfx}"]
            bone(f"{fname}.01.{sfx}", B, J1, f"hand.{sfx}", hf["u"])
            bone(f"{fname}.02.{sfx}", J1, J2, f"{fname}.01.{sfx}", hf["u"], connect=True)
            bone(f"{fname}.03.{sfx}", J2, TIP, f"{fname}.02.{sfx}", hf["u"], connect=True)
        H, K, A, BL, TT = HIP_J(side), KNEE_J(side), ANKLE_J(side), BALL_J(side), TOE_TIP(side)
        bone(f"upperleg.{sfx}", H, K, "hips", front)
        bone(f"lowerleg.{sfx}", K, A, f"upperleg.{sfx}", front, connect=True)
        bone(f"foot.{sfx}", A, BL, f"lowerleg.{sfx}", (0, 0, 1), connect=True)
        bone(f"toes.{sfx}", BL, TT, f"foot.{sfx}", (0, 0, 1), connect=True)
        # controles IK (não deformam e não vão para o GLB/FBX)
        bone(f"ik_foot.{sfx}", A, BL, "root", (0, 0, 1), deform=False)
        # pé reverso: calcanhar -> ponta -> bola; o alvo do IK (mch_foot) pendura na bola
        heel = Vector((A.x, A.y + 0.030, 0.0))
        ball = BL.copy()                      # pivô na junta: o dedo não escorrega
        tip = Vector((TT.x, TT.y, 0.0))
        bone(f"foot_heel.{sfx}", heel, heel + Vector((0, -0.06, 0)), f"ik_foot.{sfx}", (0, 0, 1),
             deform=False)
        bone(f"foot_tip.{sfx}", tip, tip + Vector((0, 0.05, 0)), f"foot_heel.{sfx}", (0, 0, 1),
             deform=False)
        bone(f"foot_ball.{sfx}", ball, ball + Vector((0, 0.05, 0)), f"foot_tip.{sfx}", (0, 0, 1),
             deform=False)
        bone(f"mch_foot.{sfx}", A, BL, f"foot_ball.{sfx}", (0, 0, 1), deform=False)
        bone(f"ctrl_toes.{sfx}", BL, TT, f"foot_tip.{sfx}", (0, 0, 1), deform=False)
        bone(f"pole_knee.{sfx}", K + Vector((0, -0.45, 0)), K + Vector((0, -0.55, 0)), "root",
             (0, 0, 1), deform=False)
        bone(f"ik_hand.{sfx}", W_, J + d * S_HAND, "root", up, deform=False)
        bone(f"pole_elbow.{sfx}", E_ + Vector((0, 0.40, 0)), E_ + Vector((0, 0.50, 0)), "root",
             (0, 0, 1), deform=False)
    poles = {}
    for side in ("l", "r"):
        ul, ll = defs[f"upperleg.{side}"], defs[f"lowerleg.{side}"]
        poles[f"leg_{side}"] = pole_angle(ul.head, ul.tail, ul.x_axis, ll.tail,
                                          defs[f"pole_knee.{side}"].head)
        ua, la = defs[f"upperarm.{side}"], defs[f"lowerarm.{side}"]
        poles[f"arm_{side}"] = pole_angle(ua.head, ua.tail, ua.x_axis, la.tail,
                                          defs[f"pole_elbow.{side}"].head)
    bpy.ops.object.mode_set(mode="OBJECT")

    c_def = arm.collections.new("Deform")
    c_ctl = arm.collections.new("Controls_IK")
    c_sock = arm.collections.new("Sockets")
    c_fing = arm.collections.new("Fingers")
    c_mch = arm.collections.new("MCH")
    c_mch.is_visible = False
    for b in arm.bones:
        if b.name.startswith("mch_"):
            c_mch.assign(b)
        elif b.name.startswith(("ik_", "pole_", "foot_", "ctrl_")):
            c_ctl.assign(b)
        elif b.name.startswith("handslot") or b.name == "root":
            c_sock.assign(b)
        elif b.name.split(".")[0] in ("thumb", "index", "middle", "ring", "pinky"):
            c_fing.assign(b)
        else:
            c_def.assign(b)

    for prop in ("foot_roll_l", "foot_roll_r"):
        rig[prop] = 0.0
        rig.id_properties_ui(prop).update(min=-1.0, max=1.0, soft_min=-1.0, soft_max=1.0,
                                          description="-1 apoia no calcanhar, +1 sobe na ponta")
    for prop in ("ik_leg_l", "ik_leg_r", "ik_arm_l", "ik_arm_r"):
        rig[prop] = 0.0
        rig.id_properties_ui(prop).update(min=0.0, max=1.0, soft_min=0.0, soft_max=1.0,
                                          description="0 = FK, 1 = IK")

    def drive(con, prop):
        fc = con.driver_add("influence")
        drv = fc.driver
        drv.type = "AVERAGE"
        var = drv.variables.new()
        var.name = "ik"
        var.type = "SINGLE_PROP"
        var.targets[0].id_type = "OBJECT"
        var.targets[0].id = rig
        var.targets[0].data_path = f'["{prop}"]'

    for side in ("l", "r"):
        pb = rig.pose.bones[f"lowerleg.{side}"]
        ik = pb.constraints.new("IK")
        ik.name = "IK_Leg"
        ik.target, ik.subtarget = rig, f"mch_foot.{side}"
        ik.pole_target, ik.pole_subtarget = rig, f"pole_knee.{side}"
        ik.pole_angle = poles[f"leg_{side}"]
        ik.chain_count = 2
        drive(ik, f"ik_leg_{side}")
        cr = rig.pose.bones[f"foot.{side}"].constraints.new("COPY_ROTATION")
        cr.name = "IK_Foot_Rot"
        cr.target, cr.subtarget = rig, f"mch_foot.{side}"
        drive(cr, f"ik_leg_{side}")
        ct = rig.pose.bones[f"toes.{side}"].constraints.new("COPY_ROTATION")
        ct.name = "IK_Toes_Rot"
        ct.target, ct.subtarget = rig, f"ctrl_toes.{side}"
        drive(ct, f"ik_leg_{side}")
        # roll do pé: um slider gira o calcanhar (negativo) ou a bola (positivo)
        for bname, expr in ((f"foot_heel.{side}", "-min(r, 0.0) * 0.6"),
                            (f"foot_ball.{side}", "max(r, 0.0) * 0.9")):
            pbr = rig.pose.bones[bname]
            pbr.rotation_mode = "XYZ"
            fc = pbr.driver_add("rotation_euler", 0)
            fc.driver.type = "SCRIPTED"
            fc.driver.expression = expr
            var = fc.driver.variables.new()
            var.name = "r"
            var.type = "SINGLE_PROP"
            var.targets[0].id_type = "OBJECT"
            var.targets[0].id = rig
            var.targets[0].data_path = '["foot_roll_' + side + '"]'
        pb = rig.pose.bones[f"lowerarm.{side}"]
        ik = pb.constraints.new("IK")
        ik.name = "IK_Arm"
        ik.target, ik.subtarget = rig, f"ik_hand.{side}"
        ik.pole_target, ik.pole_subtarget = rig, f"pole_elbow.{side}"
        ik.pole_angle = poles[f"arm_{side}"]
        ik.chain_count = 2
        drive(ik, f"ik_arm_{side}")
        cr = rig.pose.bones[f"wrist.{side}"].constraints.new("COPY_ROTATION")
        cr.name = "IK_Hand_Rot"
        cr.target, cr.subtarget = rig, f"ik_hand.{side}"
        drive(cr, f"ik_arm_{side}")

    # confere o ângulo do polo na prática: com IK ligado e controles em repouso, o joelho
    # e o cotovelo têm de ficar exatamente onde estão (senão a cadeia gira 180° no eixo)
    for side in ("l", "r"):
        for chain, mid, cname, prop in (("leg", "lowerleg", "IK_Leg", f"ik_leg_{side}"),
                                        ("arm", "lowerarm", "IK_Arm", f"ik_arm_{side}")):
            con = rig.pose.bones[f"{mid}.{side}"].constraints[cname]
            rest = rig.data.bones[f"{mid}.{side}"].head_local.copy()
            best = None
            for cand in (con.pole_angle, con.pole_angle + math.pi, con.pole_angle - math.pi,
                         con.pole_angle + math.pi / 2, con.pole_angle - math.pi / 2):
                cand = math.atan2(math.sin(cand), math.cos(cand))
                con.pole_angle = cand
                rig[prop] = 1.0
                rig.update_tag()
                bpy.context.scene.frame_set(bpy.context.scene.frame_current)
                ev = rig.evaluated_get(bpy.context.evaluated_depsgraph_get())
                err = (ev.pose.bones[f"{mid}.{side}"].head - rest).length
                if best is None or err < best[0]:
                    best = (err, cand)
            con.pole_angle = best[1]
            rig[prop] = 0.0
            print("HB_POLE", f"{chain}.{side}", round(math.degrees(best[1]), 1),
                  "erro_mm", round(best[0] * 1000, 2))
    rig.update_tag()

    # formas dos controles (só no Blender)
    def shape(name, wgt, scale=(1, 1, 1)):
        pb = rig.pose.bones[name]
        pb.custom_shape = widgets[wgt]
        pb.custom_shape_scale_xyz = scale
    shape("root", "WGT_Ground", (2.2, 2.2, 2.2))
    shape("hips", "WGT_Circle", (2.6, 1, 2.0))
    shape("spine", "WGT_Circle", (1.6, 1, 1.4))
    shape("chest", "WGT_Circle", (0.9, 1, 0.75))
    shape("neck", "WGT_Circle", (0.9, 1, 0.9))
    shape("head", "WGT_Circle", (0.65, 1, 0.65))
    for s in ("l", "r"):
        shape(f"ik_foot.{s}", "WGT_Box", (0.45, 1.0, 0.25))
        shape(f"ik_hand.{s}", "WGT_Box", (1.6, 1.0, 1.0))
        shape(f"pole_knee.{s}", "WGT_Diamond", (0.5, 0.5, 0.5))
        shape(f"pole_elbow.{s}", "WGT_Diamond", (0.5, 0.5, 0.5))
        shape(f"foot_heel.{s}", "WGT_Circle", (0.6, 1, 0.6))
        shape(f"foot_tip.{s}", "WGT_Circle", (0.6, 1, 0.6))
        shape(f"foot_ball.{s}", "WGT_Circle", (0.7, 1, 0.7))
        shape(f"ctrl_toes.{s}", "WGT_Box", (0.6, 1.0, 0.3))
    return rig


# --------------------------------------------------------------------------------------
# objeto final
# --------------------------------------------------------------------------------------
def build_body_object(col, rig):
    mb, info = build_body_mesh()
    add_face_details(mb)
    # cabeça ~10% menor (proporção heroica ~7 cabeças), pivô no topo do pescoço
    pivot = Vector((0.0, 0.0, 1.555))
    for vert in mb.bm.verts:
        meta = mb.m(vert)
        part, j = meta.get("part"), meta.get("j")
        w = HEAD_SCALE if part in FACE_PARTS and not (part == "head" and j is not None and j <= 12) else 1.0
        if part == "head" and j == 12:
            w = 1.0 + (HEAD_SCALE - 1.0) * 0.3
        if w != 1.0:
            vert.co = pivot + (vert.co - pivot) * w
            if isinstance(meta.get("c"), Vector):
                meta["c"] = pivot + (meta["c"] - pivot) * w
            if isinstance(meta.get("ec"), Vector):
                meta["ec"] = pivot + (meta["ec"] - pivot) * w
    bm = mb.bm
    bm.verts.index_update()
    bm.faces.index_update()
    ids = [vert[mb.idl] for vert in bm.verts]
    face_mats = {f.index: mi for f, mi in mb.face_mat.items()}
    face_regions = []
    for f in bm.faces:
        votes = {}
        for vert in f.verts:
            reg = vertex_region(mb.m(vert), vert.co, info)
            votes[reg] = votes.get(reg, 0) + 1
        face_regions.append(max(votes.items(), key=lambda kv: kv[1])[0])
    me = bpy.data.meshes.new("SK_Humanoid_Base")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new("Body", me)
    col.objects.link(obj)

    order = sorted(MAT_INDEX.items(), key=lambda kv: kv[1])
    for name, _ in order:
        if name == "Mat_Outline":
            me.materials.append(emission_material("Mat_Outline", OUTLINE_HEX, True))
        else:
            lit, shade, rim = PALETTE[name]
            me.materials.append(toon_material(name, lit, shade, rim))
    for p in me.polygons:
        p.material_index = face_mats.get(p.index, 0)
        p.use_smooth = True

    attr = me.color_attributes.new("Region", "BYTE_COLOR", "CORNER")
    for p in me.polygons:
        rid = REGIONS[face_regions[p.index]]
        col4 = (float(rid & 1), float((rid >> 1) & 1), float((rid >> 2) & 1),
                float((rid >> 3) & 1))
        for li in p.loop_indices:
            attr.data[li].color = col4
    me.color_attributes.active_color = attr
    me.color_attributes.render_color_index = 0

    metas = [mb.meta[i] for i in ids]
    groups = {b.name: obj.vertex_groups.new(name=b.name) for b in rig.data.bones if b.use_deform}
    for vi, vert in enumerate(me.vertices):
        w = vertex_weights(metas[vi], vert.co, info)
        top = sorted(w.items(), key=lambda kv: -kv[1])[:4]
        tot = sum(val for _, val in top) or 1.0
        for name, val in top:
            if val / tot > 0.005:
                groups[name].add([vi], val / tot, "REPLACE")
    og = obj.vertex_groups.new(name="outline_width")
    for vi, vert in enumerate(me.vertices):
        part = metas[vi].get("part")
        wv = {"eye": 0.0, "mouth": 0.0, "nose": 0.0, "lash": 0.0, "brow": 0.0, "finger": 0.4,
              "thumb": 0.35, "hand": 0.45, "ear": 0.0, "foot": 0.55}.get(part, 1.0)
        og.add([vi], wv, "REPLACE")
    reg_groups = {name: obj.vertex_groups.new(name="region_" + name) for name in REGIONS}
    for vi, vert in enumerate(me.vertices):
        reg_groups[vertex_region(metas[vi], vert.co, info)].add([vi], 1.0, "REPLACE")

    obj.shape_key_add(name="Basis", from_mix=False)
    base_co = [v.co.copy() for v in me.vertices]
    for key in BODY_KEYS + FACE_KEYS + EXPR_KEYS:
        sk = obj.shape_key_add(name=key, from_mix=False)
        sk.slider_min, sk.slider_max = 0.0, 1.0
        sk.value = 0.0
        for vi, co in enumerate(base_co):
            sk.data[vi].co = co + key_offset(key, metas[vi], co, info)

    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.select_set(False)

    obj.parent = rig
    am = obj.modifiers.new("Armature", "ARMATURE")
    am.object = rig
    sol = obj.modifiers.new("Outline", "SOLIDIFY")
    sol.thickness = 0.0062
    sol.offset = 1.0
    sol.use_flip_normals = True
    sol.use_rim = False
    sol.use_even_offset = False  # o "even" estoura em quinas fechadas
    sol.use_quality_normals = True
    sol.material_offset = MAT_INDEX["Mat_Outline"]
    sol.vertex_group = "outline_width"
    sol.thickness_vertex_group = 0.0
    obj["outline_note"] = "Contorno por casco invertido; espessura em Modifiers > Outline"
    return obj, info, metas


# --------------------------------------------------------------------------------------
# poses e animações de teste
# --------------------------------------------------------------------------------------
def upd():
    bpy.context.view_layer.update()


def reset_pose(rig):
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    for prop in ("ik_leg_l", "ik_leg_r", "ik_arm_l", "ik_arm_r"):
        rig[prop] = 0.0
    upd()


def rot(rig, name, axis, deg):
    pb = rig.pose.bones[name]
    M = pb.matrix.copy()
    h = M.translation.copy()
    R = Matrix.Translation(h) @ Matrix.Rotation(math.radians(deg), 4, Vector(axis).normalized()) \
        @ Matrix.Translation(-h)
    pb.matrix = R @ M
    upd()


def aim(rig, name, direction, amount=1.0):
    pb = rig.pose.bones[name]
    cur = (pb.matrix.to_3x3() @ Vector((0, 1, 0))).normalized()
    tgt = Vector(direction).normalized()
    axis = cur.cross(tgt)
    if axis.length < 1e-6:
        return
    rot(rig, name, axis, math.degrees(cur.angle(tgt)) * amount)


def move(rig, name, delta):
    pb = rig.pose.bones[name]
    pb.matrix = Matrix.Translation(Vector(delta)) @ pb.matrix
    upd()


def curl(rig, side, amount=1.0, thumb=0.6):
    """Fecha a mão (1.0 = punho)."""
    for f in ("index", "middle", "ring", "pinky"):
        for seg, deg in (("01", 75), ("02", 90), ("03", 55)):
            name = f"{f}.{seg}.{side}"
            ax = rig.pose.bones[name].matrix.to_3x3() @ Vector((1, 0, 0))
            rot(rig, name, ax, -deg * amount)
    for seg, deg in (("01", 15), ("02", 35), ("03", 35)):
        name = f"thumb.{seg}.{side}"
        ax = rig.pose.bones[name].matrix.to_3x3() @ Vector((1, 0, 0))
        rot(rig, name, ax, -deg * thumb)


def arms_relaxed(rig, swing=0.0, bend=0.15):
    """Braços soltos ao lado do corpo. swing > 0 leva o braço esquerdo para a frente."""
    for s, sg in (("l", 1), ("r", -1)):
        sw = swing * sg
        aim(rig, f"upperarm.{s}", (0.26 * (1 if s == "l" else -1), -0.55 * sw, -0.96))
        aim(rig, f"lowerarm.{s}", (0.16 * (1 if s == "l" else -1), -0.55 * sw - bend, -0.95))
    curl(rig, "l", 0.25, 0.3)
    curl(rig, "r", 0.25, 0.3)


def legs_ik(rig):
    rig["ik_leg_l"] = rig["ik_leg_r"] = 1.0


def p_apose(rig):
    reset_pose(rig)


def p_tpose(rig):
    reset_pose(rig)
    aim(rig, "upperarm.l", (1, 0, 0))
    aim(rig, "upperarm.r", (-1, 0, 0))


def p_idle(rig, breath=0.0):
    reset_pose(rig)
    legs_ik(rig)
    move(rig, "hips", (0, 0, -0.012 - 0.006 * breath))
    move(rig, "ik_foot.l", (0.02, 0, 0))
    move(rig, "ik_foot.r", (-0.02, 0, 0))
    rot(rig, "chest", (1, 0, 0), -2 * breath)
    arms_relaxed(rig, 0.0, 0.18 + 0.03 * breath)
    rot(rig, "head", (1, 0, 0), 2 * breath)


# Passada: cada pé tem uma fase de APOIO (parado no chão, o corpo passa por cima: no jogo
# ele anda para trás na mesma velocidade do herói, então não patina) e uma de BALANÇO.
# speed (m/s) é a velocidade em que a animação casa com o chão; o GDScript usa o mesmo valor.
GAITS = {
    "walk": dict(speed=1.5, frames=24, stance=0.60, front=0.50, lift=0.085,
                 strike=-16.0, push=30.0, flat=(0.16, 0.60), width=0.11,
                 hips=((0.0, -0.052), (0.20, -0.062), (0.55, -0.040), (0.80, -0.045)),
                 sway=0.014, lean=2.0, dip=1.0),
    "run": dict(speed=5.0, frames=18, stance=0.30, front=0.40, lift=0.30,
                strike=-8.0, push=46.0, flat=(0.18, 0.45), width=0.10,
                hips=((0.0, -0.075), (0.28, -0.145), (0.62, -0.070), (0.82, -0.015)),
                sway=0.012, lean=15.0, dip=5.0),
}


def _smooth(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3.0 - 2.0 * t)


def _cyclic(keys, q):
    """Interpola chaves (q, valor) de um ciclo 0..1 com aceleração suave."""
    n = len(keys)
    for i in range(n):
        q0, v0 = keys[i]
        q1, v1 = keys[(i + 1) % n]
        if i == n - 1:
            q1 += 1.0
        if q0 <= q < q1:
            return v0 + (v1 - v0) * _smooth((q - q0) / (q1 - q0))
    return keys[0][1]


def _roll(rig, s, pitch):
    """Deslocamento do tornozelo quando o pé gira no calcanhar (ponta para cima, pitch < 0)
    ou na bola do pé (calcanhar sobe, pitch > 0)."""
    bones = rig.data.bones
    ankle = bones[f"ik_foot.{s}"].head_local
    pivot = bones[f"foot_heel.{s}" if pitch < 0 else f"foot_ball.{s}"].head_local
    return pivot + Matrix.Rotation(math.radians(pitch), 3, "X") @ (ankle - pivot) - ankle


def _foot(rig, g, s, u, stride):
    """u = fase do pé (0 = toca o chão). Devolve (deslocamento, inclinação, dedos)."""
    d = g["stance"]
    front = stride * g["front"]
    back = stride - front
    if u < d:
        t = u / d
        a, b = g["flat"]
        if t < a:
            pitch = g["strike"] * (1.0 - _smooth(t / a))
        elif t < b:
            pitch = 0.0
        else:
            pitch = g["push"] * ((t - b) / (1.0 - b)) ** 1.5
        return Vector((0.0, -(front - stride * t), 0.0)) + _roll(rig, s, pitch), pitch, -max(pitch, 0.0)
    t = (u - d) / (1.0 - d)
    # Hermite: sai e chega com um pouco da velocidade do chão (o pé não "freia" no ar)
    m = -stride / d * (1.0 - d) * 0.30
    t2, t3 = t * t, t * t * t
    fwd = ((2 * t3 - 3 * t2 + 1) * -back + (t3 - 2 * t2 + t) * m
           + (-2 * t3 + 3 * t2) * front + (t3 - t2) * m)
    w = _smooth(t)
    off = _roll(rig, s, g["push"]).lerp(_roll(rig, s, g["strike"]), w)
    lift = g["lift"] * math.sin(math.pi * t ** 0.72) ** 1.4
    pitch = g["push"] + (g["strike"] - g["push"]) * w
    return Vector((0.0, -fwd, lift)) + off, pitch, 0.0


def p_walk(rig, phase, run=False):
    """phase 0 = o pé esquerdo toca o chão à frente; 0.5 = o direito."""
    reset_pose(rig)
    legs_ik(rig)
    g = GAITS["run" if run else "walk"]
    phase %= 1.0
    stride = g["speed"] * (g["frames"] / 30.0) * g["stance"]
    q = (phase * 2.0) % 1.0                       # fase de cada pisada
    cos_p = math.cos(phase * TAU)
    sway = g["sway"] * math.cos(TAU * (phase - g["stance"] * 0.5))
    move(rig, "hips", (sway, -0.02 if run else 0.0, _cyclic(g["hips"], q)))
    rot(rig, "hips", (0, 0, 1), -7 * cos_p)
    feet = {s: _foot(rig, g, s, (phase + off) % 1.0, stride) for s, off in (("l", 0.0), ("r", 0.5))}
    # a escultura descansa de pernas abertas: os pés passam perto um do outro
    for s, sg in (("l", 1), ("r", -1)):
        feet[s][0].x += sg * g["width"] - rig.data.bones[f"ik_foot.{s}"].head_local.x
    # o quadril só desce além da curva se a perna não alcançar o pé
    for _ in range(3):
        short = 0.0
        for s, (delta, _p, _t) in feet.items():
            ankle = rig.data.bones[f"ik_foot.{s}"].head_local + delta
            hip = rig.pose.bones[f"upperleg.{s}"].head
            reach = 0.995 * (rig.data.bones[f"upperleg.{s}"].length
                             + rig.data.bones[f"lowerleg.{s}"].length)
            flat = math.hypot(ankle.x - hip.x, ankle.y - hip.y)
            top = ankle.z + math.sqrt(max(0.0, reach * reach - flat * flat))
            short = max(short, hip.z - top)
        if short < 0.001:
            break
        move(rig, "hips", (0, 0, -short))
    for s, (delta, pitch, toes) in feet.items():
        move(rig, f"ik_foot.{s}", delta)
        rot(rig, f"ik_foot.{s}", (1, 0, 0), pitch)
        if toes:
            rot(rig, f"ctrl_toes.{s}", (1, 0, 0), toes)
    # tronco: inclina para a frente (giro + em X), cede no impacto e gira contra o quadril
    impact = math.sin(math.pi * min(q / 0.55, 1.0))
    rot(rig, "spine", (1, 0, 0), g["lean"] * 0.55)
    rot(rig, "chest", (1, 0, 0), g["lean"] * 0.45 + g["dip"] * impact)
    rot(rig, "chest", (0, 0, 1), 12 * cos_p)
    rot(rig, "head", (1, 0, 0), -g["lean"] * 0.75 - g["dip"] * impact * 0.5)
    rot(rig, "head", (0, 0, 1), -5 * cos_p)
    # braços: cada um balança junto com a perna oposta
    for s, sg in (("l", 1), ("r", -1)):
        sw = -cos_p * sg
        if run:
            a_up = -8 + 42 * sw
            a_low = a_up + 82 + 12 * sw
            lat_up, lat_low = 0.36, -0.04
        else:
            a_up = 2 + 24 * sw
            a_low = a_up + 16 + 12 * max(0.0, sw)
            lat_up, lat_low = 0.30, 0.10
        for name, a, lat in (("upperarm", a_up, lat_up), ("lowerarm", a_low, lat_low)):
            a = math.radians(a)
            aim(rig, f"{name}.{s}", (lat * sg, -math.sin(a), -math.cos(a)))
    curl(rig, "l", 0.85 if run else 0.25, 0.6 if run else 0.3)
    curl(rig, "r", 0.85, 0.6)     # mão da espada


def p_attack(rig, stage):
    """0 = guarda, 1 = preparo acima da cabeça, 2 = golpe, 3 = acompanhamento."""
    reset_pose(rig)
    legs_ik(rig)
    move(rig, "ik_foot.l", (0.04, -0.24, 0.0))
    rot(rig, "ik_foot.l", (0, 0, 1), 12)
    move(rig, "ik_foot.r", (-0.05, 0.22, 0.0))
    rot(rig, "ik_foot.r", (0, 0, 1), 30)
    twist = {0: 10, 1: 28, 2: -22, 3: -34}[stage]
    drop = {0: 0.09, 1: 0.10, 2: 0.16, 3: 0.15}[stage]
    move(rig, "hips", (0, -0.03 - 0.04 * (stage >= 2), -drop))
    rot(rig, "hips", (0, 0, 1), twist * 0.5)
    rot(rig, "chest", (0, 0, 1), twist * 0.6)
    rot(rig, "chest", (1, 0, 0), {0: -4, 1: 6, 2: -16, 3: -20}[stage])
    rot(rig, "head", (0, 0, 1), -twist * 0.6)
    if stage == 0:
        aim(rig, "upperarm.r", (-0.35, -0.55, -0.70))
        aim(rig, "lowerarm.r", (-0.05, -0.90, 0.40))
    elif stage == 1:
        aim(rig, "upperarm.r", (-0.40, 0.10, 0.91))
        aim(rig, "lowerarm.r", (-0.10, 0.70, 0.70))
    elif stage == 2:
        aim(rig, "upperarm.r", (-0.10, -0.95, 0.10))
        aim(rig, "lowerarm.r", (0.15, -0.95, -0.25))
    else:
        aim(rig, "upperarm.r", (0.35, -0.70, -0.55))
        aim(rig, "lowerarm.r", (0.55, -0.40, -0.70))
    aim(rig, "upperarm.l", (0.50, -0.70, -0.45) if stage < 2 else (0.70, 0.30, -0.60))
    aim(rig, "lowerarm.l", (0.15, -0.95, 0.0) if stage < 2 else (0.60, 0.20, -0.75))
    curl(rig, "r", 1.0, 0.9)
    curl(rig, "l", 0.5)


def p_dodge(rig, stage):
    """Esquiva lateral: 0 = guarda, 1 = impulso, 2 = esquiva baixa, 3 = recuperação."""
    reset_pose(rig)
    legs_ik(rig)
    shift = {0: 0.0, 1: 0.10, 2: 0.34, 3: 0.40}[stage]
    drop = {0: 0.05, 1: 0.12, 2: 0.30, 3: 0.10}[stage]
    move(rig, "ik_foot.l", (0.08 + (0.36 if stage >= 2 else 0.0), -0.02, 0))
    move(rig, "ik_foot.r", (-0.08 + (0.22 if stage == 3 else 0.0), 0.03, 0.08 if stage == 2 else 0))
    move(rig, "hips", (shift, 0.02, -drop))
    lean = {0: 0, 1: -8, 2: 22, 3: 6}[stage]
    rot(rig, "spine", (0, 1, 0), lean * 0.5)
    rot(rig, "chest", (0, 1, 0), lean * 0.6)
    rot(rig, "chest", (1, 0, 0), {0: -4, 1: -10, 2: -25, 3: -6}[stage])
    rot(rig, "head", (0, 1, 0), -lean * 0.8)
    arms = {0: 0.2, 1: 0.3, 2: 1.0, 3: 0.4}[stage]
    aim(rig, "upperarm.l", (0.55, -0.35 * arms, -0.75 + 0.6 * arms))
    aim(rig, "lowerarm.l", (0.45, -0.60, 0.20 * arms))
    aim(rig, "upperarm.r", (-0.45, -0.55, -0.70 + 0.3 * arms))
    aim(rig, "lowerarm.r", (0.10, -0.95, 0.10 + 0.3 * arms))
    curl(rig, "l", 0.6)
    curl(rig, "r", 0.6)


def p_hit(rig, amount):
    reset_pose(rig)
    legs_ik(rig)
    move(rig, "ik_foot.l", (0.03, -0.06, 0))
    move(rig, "ik_foot.r", (-0.03, 0.10 * amount, 0))
    move(rig, "hips", (0, 0.06 * amount, -0.03 - 0.05 * amount))
    rot(rig, "hips", (1, 0, 0), 6 * amount)
    rot(rig, "spine", (1, 0, 0), 10 * amount)
    rot(rig, "chest", (1, 0, 0), 14 * amount)
    rot(rig, "chest", (0, 0, 1), 10 * amount)
    rot(rig, "neck", (1, 0, 0), 12 * amount)
    rot(rig, "head", (1, 0, 0), 16 * amount)
    rot(rig, "head", (0, 1, 0), -10 * amount)
    aim(rig, "upperarm.l", (0.35 + 0.25 * amount, -0.30 * amount, -0.90 + 0.5 * amount))
    aim(rig, "lowerarm.l", (0.25 + 0.3 * amount, -0.45 * amount, -0.85 + 0.9 * amount))
    aim(rig, "upperarm.r", (-0.35 - 0.25 * amount, -0.20 * amount, -0.90 + 0.45 * amount))
    aim(rig, "lowerarm.r", (-0.25 - 0.3 * amount, -0.40 * amount, -0.85 + 0.9 * amount))
    curl(rig, "l", 0.2 + 0.2 * amount)
    curl(rig, "r", 0.2 + 0.2 * amount)


def p_crouch(rig, amount):
    reset_pose(rig)
    legs_ik(rig)
    move(rig, "ik_foot.l", (0.05, -0.02, 0.0))
    move(rig, "ik_foot.r", (-0.05, 0.06, 0.0))
    move(rig, "hips", (0, 0.10 * amount, -0.38 * amount))
    rot(rig, "hips", (1, 0, 0), -14 * amount)
    rot(rig, "spine", (1, 0, 0), -14 * amount)
    rot(rig, "chest", (1, 0, 0), -10 * amount)
    rot(rig, "neck", (1, 0, 0), 14 * amount)
    rot(rig, "head", (1, 0, 0), 12 * amount)
    if amount > 0.5:
        aim(rig, "upperarm.l", (0.30, -0.55, -0.78))
        aim(rig, "lowerarm.l", (0.05, -0.96, 0.25))
        aim(rig, "upperarm.r", (-0.30, -0.50, -0.81))
        aim(rig, "lowerarm.r", (-0.05, -0.92, -0.38))
        curl(rig, "l", 0.5)
        curl(rig, "r", 0.5)
    else:
        arms_relaxed(rig)


def p_jump(rig, stage):
    """0 = preparo agachado, 1 = impulso, 2 = no ar (encolhido), 3 = aterrissagem."""
    reset_pose(rig)
    legs_ik(rig)
    if stage == 0:
        move(rig, "hips", (0, 0.06, -0.24))
        rot(rig, "chest", (1, 0, 0), -24)
        aim(rig, "upperarm.l", (0.25, 0.65, -0.70))
        aim(rig, "upperarm.r", (-0.25, 0.65, -0.70))
    elif stage == 1:
        move(rig, "root", (0, 0, 0.12))
        move(rig, "ik_foot.l", (0, 0.02, -0.06))
        rot(rig, "ik_foot.l", (1, 0, 0), -35)
        move(rig, "ik_foot.r", (0, 0.02, -0.06))
        rot(rig, "ik_foot.r", (1, 0, 0), -35)
        aim(rig, "upperarm.l", (0.30, -0.40, 0.86))
        aim(rig, "upperarm.r", (-0.30, -0.40, 0.86))
    elif stage == 2:
        move(rig, "root", (0, 0, 0.45))
        move(rig, "hips", (0, 0.0, -0.05))
        move(rig, "ik_foot.l", (0.0, -0.05, 0.33))
        move(rig, "ik_foot.r", (0.0, 0.08, 0.22))
        rot(rig, "chest", (1, 0, 0), -12)
        aim(rig, "upperarm.l", (0.55, -0.40, 0.35))
        aim(rig, "lowerarm.l", (0.20, -0.30, 0.93))
        aim(rig, "upperarm.r", (-0.55, -0.40, 0.25))
        aim(rig, "lowerarm.r", (-0.20, -0.90, 0.35))
        curl(rig, "l", 0.9)
        curl(rig, "r", 0.9)
    else:
        move(rig, "hips", (0, 0.05, -0.30))
        rot(rig, "chest", (1, 0, 0), -18)
        aim(rig, "upperarm.l", (0.55, -0.30, -0.45))
        aim(rig, "upperarm.r", (-0.55, -0.30, -0.45))
    if stage != 2:
        for s in ("l", "r"):
            aim(rig, f"lowerarm.{s}", (0.2 if s == "l" else -0.2, -0.6, -0.5))


def p_stress(rig):
    """Teste extremo de deformação: braços acima da cabeça, punhos, joelho alto, torção."""
    reset_pose(rig)
    rig["ik_leg_l"] = 1.0
    aim(rig, "shoulder.l", (0.80, 0.0, 0.60))
    aim(rig, "shoulder.r", (-0.80, 0.0, 0.60))
    aim(rig, "upperarm.l", (0.30, 0.05, 0.95))
    aim(rig, "lowerarm.l", (-0.55, -0.20, 0.80))
    aim(rig, "upperarm.r", (-0.85, -0.45, 0.25))
    aim(rig, "lowerarm.r", (0.05, -0.75, 0.66))
    curl(rig, "l", 1.0, 1.0)
    curl(rig, "r", 1.0, 1.0)
    aim(rig, "upperleg.r", (0.0, -0.97, 0.24))
    aim(rig, "lowerleg.r", (0.0, 0.25, -0.97))
    rot(rig, "chest", (0, 0, 1), 25)
    rot(rig, "spine", (0, 1, 0), 8)
    rot(rig, "head", (0, 0, 1), -30)
    rot(rig, "head", (1, 0, 0), 15)


# nome: [(quadro, função)]; ciclos repetem a primeira chave no fim
ANIMS = {
    "Idle": [(1, lambda r: p_idle(r, 0.0)), (25, lambda r: p_idle(r, 1.0)),
             (49, lambda r: p_idle(r, 0.0))],
    # uma pose por quadro: o apoio do pé precisa ser exato para não patinar
    "Walk": [(1 + i, (lambda i: lambda r: p_walk(r, i / 24.0))(i)) for i in range(25)],
    "Run": [(1 + i, (lambda i: lambda r: p_walk(r, i / 18.0, run=True))(i)) for i in range(19)],
    "Attack": [(1, lambda r: p_attack(r, 0)), (9, lambda r: p_attack(r, 1)),
               (13, lambda r: p_attack(r, 2)), (19, lambda r: p_attack(r, 3)),
               (32, lambda r: p_attack(r, 0))],
    "Dodge": [(1, lambda r: p_dodge(r, 0)), (5, lambda r: p_dodge(r, 1)),
              (11, lambda r: p_dodge(r, 2)), (19, lambda r: p_dodge(r, 3)),
              (28, lambda r: p_dodge(r, 0))],
    "Hit": [(1, lambda r: p_hit(r, 0.0)), (4, lambda r: p_hit(r, 1.0)),
            (9, lambda r: p_hit(r, 0.7)), (20, lambda r: p_hit(r, 0.0))],
    "Crouch": [(1, lambda r: p_crouch(r, 0.0)), (10, lambda r: p_crouch(r, 1.0)),
               (30, lambda r: p_crouch(r, 1.0)), (40, lambda r: p_crouch(r, 0.0))],
    "Jump": [(1, lambda r: p_idle(r, 0.0)), (8, lambda r: p_jump(r, 0)),
             (12, lambda r: p_jump(r, 1)), (20, lambda r: p_jump(r, 2)),
             (28, lambda r: p_jump(r, 3)), (38, lambda r: p_idle(r, 0.0))],
    "Pose_TPose": [(1, p_tpose)],
    "Pose_APose": [(1, p_apose)],
}
SHEET_FRAMES = {
    "Idle": [1, 13, 25, 37], "Walk": [1, 5, 9, 13, 17, 21], "Run": [1, 4, 7, 10, 13, 16],
    "Attack": [1, 9, 13, 19, 26], "Dodge": [1, 5, 11, 19, 25], "Hit": [1, 4, 9, 15],
    "Crouch": [1, 5, 10, 35], "Jump": [1, 8, 12, 20, 28, 34],
}


def solve_legs(rig, targets=None):
    """Perna de dois ossos calculada aqui, com o joelho SEMPRE para a frente (-Y). O IK do
    Blender guardava o ângulo do esqueleto antigo e dobrava o joelho para trás no novo.
    targets = {"l"/"r": (tornozelo, giro do pé, giro dos dedos)}; sem ele usa os controles."""
    upd()
    if targets is None:
        targets = {}
        for s in ("l", "r"):
            foot, toes = rig.pose.bones[f"mch_foot.{s}"], rig.pose.bones[f"ctrl_toes.{s}"]
            targets[s] = (foot.matrix.translation.copy(),
                          (foot.matrix @ foot.bone.matrix_local.inverted()).to_quaternion(),
                          (toes.matrix @ toes.bone.matrix_local.inverted()).to_quaternion())
    rig["ik_leg_l"] = rig["ik_leg_r"] = 0.0
    rig.update_tag()
    upd()
    bones = rig.data.bones
    for s, (goal, foot_q, toes_q) in targets.items():
        upper, lower = rig.pose.bones[f"upperleg.{s}"], rig.pose.bones[f"lowerleg.{s}"]
        h, k, a = (bones[f"{n}.{s}"].head_local for n in ("upperleg", "lowerleg", "foot"))
        l1, l2 = (k - h).length, (a - k).length
        hip = upper.matrix.translation.copy()
        to = goal - hip
        dist = min(max(to.length, abs(l1 - l2) + 1e-3), l1 + l2 - 1e-4)
        axis = to.normalized()
        along = (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
        front = Vector((0.0, -1.0, 0.0))
        side = (front - axis * front.dot(axis)).normalized()
        knee = hip + axis * along + side * math.sqrt(max(0.0, l1 * l1 - along * along))
        aim(rig, f"upperleg.{s}", knee - hip)
        aim(rig, f"lowerleg.{s}", hip + axis * dist - lower.matrix.translation)
        for name, q in ((f"foot.{s}", foot_q), (f"toes.{s}", toes_q)):
            pb = rig.pose.bones[name]
            pb.matrix = Matrix.LocRotScale(pb.matrix.translation.copy(),
                                           q @ pb.bone.matrix_local.to_quaternion(), None)
            upd()


def key_all(rig, frame):
    for pb in rig.pose.bones:
        pb.keyframe_insert("location", frame=frame, group=pb.name)
        pb.keyframe_insert("rotation_quaternion", frame=frame, group=pb.name)
    for prop in ("ik_leg_l", "ik_leg_r", "ik_arm_l", "ik_arm_r"):
        rig.keyframe_insert(f'["{prop}"]', frame=frame)


def build_actions(rig, only=None):
    """only = nomes das ações a refazer (as que já existem com esse nome são trocadas)."""
    rig.animation_data_create()
    actions = {}
    for name, keys in ANIMS.items():
        if only and name not in only:
            continue
        rig.animation_data.action = None
        if only and name in bpy.data.actions:
            bpy.data.actions.remove(bpy.data.actions[name])
        for frame, fn in keys:
            fn(rig)
            if rig["ik_leg_l"] > 0.5:
                solve_legs(rig)
            key_all(rig, frame)
        act = rig.animation_data.action
        act.name = name
        act.use_fake_user = True
        if len(keys) > 1:
            act.frame_range = (keys[0][0], keys[-1][0])
            act.use_frame_range = True
        actions[name] = act
    rig.animation_data.action = None
    reset_pose(rig)
    return actions


def play(rig, action, frame):
    rig.animation_data.action = action
    try:
        if action.slots:
            rig.animation_data.action_slot = action.slots[0]
    except AttributeError:
        pass
    bpy.context.scene.frame_set(frame)
    upd()


def stop(rig):
    rig.animation_data.action = None
    reset_pose(rig)
    bpy.context.scene.frame_set(1)


# --------------------------------------------------------------------------------------
# cena, exportação e renders
# --------------------------------------------------------------------------------------
def look_at(obj, target):
    direction = Vector(target) - obj.location
    obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def iso_loc(dist, target=(0, 0, 0.92), pitch_deg=45.0):
    pitch = math.radians(pitch_deg)
    hd = dist * math.cos(pitch)
    return (target[0] + hd * math.sqrt(0.5), target[1] - hd * math.sqrt(0.5),
            target[2] + dist * math.sin(pitch))


def setup_render_scene(col):
    sc = bpy.context.scene
    for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            sc.render.engine = eng
            break
        except TypeError:
            continue
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    try:
        sc.eevee.taa_render_samples = 16
    except AttributeError:
        pass
    sc.render.film_transparent = False
    world = bpy.data.worlds.new("HB_World")
    sc.world = world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputWorld")
    lp = nt.nodes.new("ShaderNodeLightPath")
    bg_cam = nt.nodes.new("ShaderNodeBackground")
    bg_cam.inputs["Color"].default_value = srgb("#a3a3a0")  # estúdio neutro
    bg_light = nt.nodes.new("ShaderNodeBackground")
    bg_light.inputs["Strength"].default_value = 0.0
    mx = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(lp.outputs["Is Camera Ray"], mx.inputs[0])
    nt.links.new(bg_light.outputs["Background"], mx.inputs[1])
    nt.links.new(bg_cam.outputs["Background"], mx.inputs[2])
    nt.links.new(mx.outputs[0], out.inputs["Surface"])

    sun_data = bpy.data.lights.new("HB_Sun", "SUN")
    sun_data.energy = math.pi  # difuso branco ~= cos(N.L)
    sun_data.use_shadow = False
    sun = bpy.data.objects.new("HB_Sun", sun_data)
    col.objects.link(sun)
    sun.rotation_euler = Vector((0.42, 0.55, -0.72)).to_track_quat("-Z", "Y").to_euler()

    for name, radius, hexc, z, sy in (("HB_Ground", 6.0, "#9b9b97", 0.0, 1.0),
                                      ("HB_ContactShadow", 0.34, "#82827e", 0.001, 0.8)):
        me = bpy.data.meshes.new(name)
        bm = bmesh.new()
        bmesh.ops.create_circle(bm, cap_ends=True, radius=radius, segments=48)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(name, me)
        ob.location.z = z
        ob.scale.y = sy
        me.materials.append(emission_material("Mat_" + name, hexc))
        col.objects.link(ob)

    cams = {}

    def cam(name, loc, target, ortho=None, fov=None):
        cd = bpy.data.cameras.new(name)
        co = bpy.data.objects.new(name, cd)
        col.objects.link(co)
        co.location = Vector(loc)
        look_at(co, target)
        if ortho:
            cd.type = "ORTHO"
            cd.ortho_scale = ortho
        else:
            cd.sensor_fit = "VERTICAL"
            cd.angle_y = math.radians(fov)
        cd.clip_end = 200.0
        cams[name] = co
        return co

    tgt = (0, 0, 0.92)
    cam("Cam_Front", (0, -8, 0.92), tgt, ortho=2.15)
    cam("Cam_Back", (0, 8, 0.92), tgt, ortho=2.15)
    cam("Cam_Side", (8, 0, 0.92), tgt, ortho=2.15)
    cam("Cam_Iso", iso_loc(4.8), tgt, fov=30.0)
    cam("Cam_Iso_Game29", iso_loc(29.0, (0, 0, 0.9)), (0, 0, 0.9), fov=30.0)
    cam("Cam_Iso_Game18", iso_loc(18.0, (0, 0, 0.9)), (0, 0, 0.9), fov=30.0)
    return cams


def render(cam, path, res=(1024, 1024), border=None):
    sc = bpy.context.scene
    sc.camera = cam
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.use_border = border is not None
    sc.render.use_crop_to_border = border is not None
    if border:
        (sc.render.border_min_x, sc.render.border_max_x,
         sc.render.border_min_y, sc.render.border_max_y) = border
    sc.render.image_settings.file_format = "PNG"
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def swap_export_materials(body):
    """Troca os materiais toon por PBR simples com o mesmo nome (o cel shading entra no
    Godot pelo shader). Devolve uma função que desfaz a troca."""
    swaps = []
    for i, slot in enumerate(body.material_slots):
        m = slot.material
        if m is None:
            continue
        exp = bpy.data.materials.new(m.name + "__export")
        exp.use_nodes = True
        bsdf = exp.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = srgb(m["toon_lit"])
        bsdf.inputs["Roughness"].default_value = 0.88
        bsdf.inputs["Metallic"].default_value = 0.0
        swaps.append((i, m, exp))
    for i, m, exp in swaps:
        orig = m.name
        m.name = orig + "__toon"
        exp.name = orig
        body.material_slots[i].material = exp
    sol = body.modifiers["Outline"]
    sol.show_viewport = sol.show_render = False

    def undo():
        sol.show_viewport = sol.show_render = True
        for i, m, exp in swaps:
            orig = exp.name
            body.material_slots[i].material = m
            bpy.data.materials.remove(exp)
            m.name = orig
    return undo


def export_all(rig, body):
    os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
    stop(rig)
    undo = swap_export_materials(body)
    try:
        bpy.ops.object.select_all(action="DESELECT")
        rig.select_set(True)
        body.select_set(True)
        bpy.context.view_layer.objects.active = rig
        kwargs = dict(filepath=OUT_GLB, export_format="GLB", use_selection=True,
                      export_apply=False, export_yup=True, export_skins=True,
                      export_def_bones=True, export_morph=True, export_morph_normal=True,
                      export_animations=True, export_animation_mode="ACTIONS",
                      export_materials="EXPORT", export_extras=False)
        try:
            bpy.ops.export_scene.gltf(export_vertex_color="ACTIVE", **kwargs)
        except TypeError:
            bpy.ops.export_scene.gltf(export_colors=True, **kwargs)
        bpy.ops.export_scene.fbx(
            filepath=OUT_FBX, use_selection=True, object_types={"ARMATURE", "MESH"},
            use_mesh_modifiers=False, mesh_smooth_type="FACE", add_leaf_bones=False,
            use_armature_deform_only=True, primary_bone_axis="Y", secondary_bone_axis="X",
            bake_anim=True, bake_anim_use_all_actions=True, bake_anim_use_nla_strips=False,
            bake_anim_force_startend_keying=True, axis_forward="-Z", axis_up="Y",
            apply_scale_options="FBX_SCALE_ALL", path_mode="AUTO")
    finally:
        undo()
        stop(rig)


def verify_exports():
    """Reimporta GLB e FBX num arquivo vazio e confere o que chegou."""
    report = {}
    for label, path, op in (("glb", OUT_GLB, "gltf"), ("fbx", OUT_FBX, "fbx")):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        if op == "gltf":
            bpy.ops.import_scene.gltf(filepath=path)
        else:
            bpy.ops.import_scene.fbx(filepath=path)
        arms = [o for o in bpy.data.objects if o.type == "ARMATURE"]
        meshes = [o for o in bpy.data.objects if o.type == "MESH"]
        me = meshes[0].data if meshes else None
        report[label] = {
            "file_kb": round(os.path.getsize(path) / 1024, 1),
            "armatures": len(arms),
            "bones": len(arms[0].data.bones) if arms else 0,
            "meshes": len(meshes),
            "vertices": len(me.vertices) if me else 0,
            "triangles": sum(len(p.vertices) - 2 for p in me.polygons) if me else 0,
            "shape_keys": (len(me.shape_keys.key_blocks) - 1) if me and me.shape_keys else 0,
            "materials": [m.name for m in me.materials] if me else [],
            "skinned": bool(meshes and any(md.type == "ARMATURE" for md in meshes[0].modifiers)),
            "vertex_groups": len(meshes[0].vertex_groups) if meshes else 0,
            "actions": sorted(a.name for a in bpy.data.actions),
            "height_m": round(max((meshes[0].matrix_world @ v.co).z for v in me.vertices), 3)
            if me else 0,
        }
    return report


def mesh_stats(body, rig):
    me = body.data
    bm = bmesh.new()
    bm.from_mesh(me)
    skin = {f for f in bm.faces if f.material_index == 0}
    nonman_skin = [e for e in bm.edges if not e.is_manifold and e.link_faces and
                   all(f in skin for f in e.link_faces)]
    skin_tris = sum(len(f.verts) - 2 for f in skin)
    bm.free()
    return {
        "vertices": len(me.vertices), "faces": len(me.polygons),
        "quads": sum(1 for p in me.polygons if len(p.vertices) == 4),
        "triangles_total": sum(len(p.vertices) - 2 for p in me.polygons),
        "triangles_skin": skin_tris, "non_manifold_skin_edges": len(nonman_skin),
        "deform_bones": sum(1 for b in rig.data.bones if b.use_deform),
        "control_bones": sum(1 for b in rig.data.bones if not b.use_deform),
        "shape_keys": [kb.name for kb in me.shape_keys.key_blocks[1:]],
        "height_m": round(max(v.co.z for v in me.vertices), 3),
        "materials": [s.material.name for s in body.material_slots],
    }


def skeleton_mesh(rig, col):
    """Malha de octaedros dos ossos que deformam, para renderizar o esqueleto."""
    bm = bmesh.new()
    for b in rig.data.bones:
        if not b.use_deform or b.name.startswith("handslot"):
            continue
        h, t = b.head_local, b.tail_local
        L = (t - h).length
        if L < 1e-4:
            continue
        y = (t - h).normalized()
        x = y.orthogonal().normalized()
        z = y.cross(x)
        w = max(0.004, min(0.03, L * 0.12))
        mid = h + y * L * 0.18
        ring = [bm.verts.new(mid + (x * math.cos(a) + z * math.sin(a)) * w)
                for a in (0, TAU / 4, TAU / 2, 3 * TAU / 4)]
        vh, vt = bm.verts.new(h), bm.verts.new(t)
        for i in range(4):
            bm.faces.new((vh, ring[i], ring[(i + 1) % 4]))
            bm.faces.new((vt, ring[(i + 1) % 4], ring[i]))
        sph = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=w * 0.9)
        bmesh.ops.translate(bm, verts=sph["verts"], vec=h)
    me = bpy.data.meshes.new("HB_SkeletonViz")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("HB_SkeletonViz", me)
    me.materials.append(toon_material("Mat_BoneViz", "#6fe36f", "#2f9a3c"))
    col.objects.link(ob)
    ob.parent = rig
    return ob


def wire_copy(body, col):
    wire = body.copy()
    col.objects.link(wire)
    wire.modifiers.remove(wire.modifiers["Outline"])
    wm = wire.modifiers.new("Wire", "WIREFRAME")
    wm.thickness = 0.0016
    wm.use_replace = True
    wm.material_offset = MAT_INDEX["Mat_Outline"]
    wm.use_even_offset = True
    return wire


def compose(grid, out_path, cell):
    import numpy as np
    W, H = cell
    rows, cols = len(grid), max(len(r) for r in grid)
    canvas = np.zeros((rows * H, cols * W, 4), dtype=np.float32)
    canvas[..., :3] = (0.36, 0.36, 0.35)
    canvas[..., 3] = 1.0
    for ri, row in enumerate(grid):
        for ci, p in enumerate(row):
            img = bpy.data.images.load(p)
            px = np.array(img.pixels[:], dtype=np.float32).reshape(img.size[1], img.size[0], 4)
            y0 = (rows - 1 - ri) * H
            canvas[y0:y0 + H, ci * W:ci * W + W] = px[:H, :W]
            bpy.data.images.remove(img)
    out = bpy.data.images.new("sheet", cols * W, rows * H, alpha=True)
    out.pixels = canvas.ravel()
    out.filepath_raw = out_path
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(out)


def make_lineup(rig, body, col):
    variants = [
        ("base", {}, 1.00), ("masculino", {"body_masculine": 1.0}, 1.0),
        ("feminino", {"body_feminine": 1.0}, 1.0),
        ("musculoso", {"body_muscular": 1.0, "shoulders_wide": 0.7, "body_masculine": 0.5}, 1.0),
        ("magro", {"body_thin": 1.0}, 1.0), ("pesado", {"body_heavy": 1.0}, 1.0),
        ("alto", {"body_thin": 0.3}, 1.10), ("baixo", {"body_heavy": 0.6, "head_size": 0.5}, 0.86),
        ("elfo", {"ear_pointed": 1.0, "ear_size": 0.5, "body_thin": 0.4}, 1.04),
    ]
    made = []
    n = len(variants)
    for i, (label, keys, scale) in enumerate(variants):
        r2 = rig.copy()
        if r2.animation_data:
            r2.animation_data.action = None
        b2 = body.copy()
        b2.data = body.data.copy()
        col.objects.link(r2)
        col.objects.link(b2)
        b2.parent = r2
        b2.modifiers["Armature"].object = r2
        r2.location.x = (i - (n - 1) / 2) * 0.72
        r2.scale = (scale, scale, scale)
        for kb in b2.data.shape_keys.key_blocks[1:]:
            kb.value = keys.get(kb.name, 0.0)
        made.append((r2, b2))
    return made, [v[0] for v in variants]


def face_lineup(rig, body, col):
    exprs = [("neutro", {}), ("piscando", {"expr_blink": 1.0}),
             ("feliz", {"expr_smile": 1.0, "expr_mouth_open": 0.4}),
             ("bravo", {"expr_angry": 1.0}), ("triste", {"expr_sad": 1.0}),
             ("surpreso", {"expr_mouth_open": 1.0, "eye_size": 0.4})]
    made = []
    for i, (label, keys) in enumerate(exprs):
        r2 = rig.copy()
        if r2.animation_data:
            r2.animation_data.action = None
        b2 = body.copy()
        b2.data = body.data.copy()
        col.objects.link(r2)
        col.objects.link(b2)
        b2.parent = r2
        b2.modifiers["Armature"].object = r2
        r2.location.x = (i - (len(exprs) - 1) / 2) * 0.34
        for kb in b2.data.shape_keys.key_blocks[1:]:
            kb.value = keys.get(kb.name, 0.0)
        made.append((r2, b2))
    return made, [e[0] for e in exprs]


def renders(rig, body, cams, val_col, actions):
    os.makedirs(RENDER_DIR, exist_ok=True)
    R = lambda n: os.path.join(RENDER_DIR, n)
    only = [a.split("=", 1)[1] for a in ARGS if a.startswith("--only=")]
    want = lambda tag: not only or tag in only[0].split(",")
    sc = bpy.context.scene

    if want("ref"):
        for view in ("Front", "Back", "Side", "Iso"):
            render(cams[f"Cam_{view}"], R(f"ref_apose_{view.lower()}.png"))
        play(rig, actions["Pose_TPose"], 1)
        cams["Cam_Front"].data.ortho_scale = 2.4
        render(cams["Cam_Front"], R("ref_tpose_front.png"), (1200, 1024))
        cams["Cam_Front"].data.ortho_scale = 2.15
        stop(rig)
    if want("game"):
        render(cams["Cam_Iso_Game29"], R("game_iso_dist29.png"), (1920, 1080),
               (0.445, 0.555, 0.40, 0.62))
        render(cams["Cam_Iso_Game18"], R("game_iso_dist18.png"), (1920, 1080),
               (0.42, 0.58, 0.35, 0.68))
    if want("deform"):
        p_stress(rig)
        render(cams["Cam_Front"], R("deform_stress_front.png"))
        render(cams["Cam_Iso"], R("deform_stress_iso.png"))
        render(cams["Cam_Side"], R("deform_stress_side.png"))
        for name, fn in (("crouch", lambda: p_crouch(rig, 1.0)),
                         ("attack", lambda: p_attack(rig, 1))):
            fn()
            for view in ("Front", "Side", "Iso"):
                render(cams[f"Cam_{view}"], R(f"deform_{name}_{view.lower()}.png"))
        stop(rig)
    if want("anim"):
        grid = []
        tmp = os.path.join(RENDER_DIR, "_frames")
        os.makedirs(tmp, exist_ok=True)
        cams["Cam_Iso"].location = Vector(iso_loc(3.7, (0, 0, 0.95)))
        look_at(cams["Cam_Iso"], (0, 0, 0.95))
        for name, frames in SHEET_FRAMES.items():
            row = []
            for f in frames:
                play(rig, actions[name], f)
                p = os.path.join(tmp, f"{name}_{f:03d}.png")
                render(cams["Cam_Iso"], p, (360, 400))
                row.append(p)
            grid.append(row)
        stop(rig)
        compose(grid, R("anim_tests_iso.png"), (360, 400))
        cams["Cam_Iso"].location = Vector(iso_loc(4.8))
        look_at(cams["Cam_Iso"], (0, 0, 0.92))
        for fn in os.listdir(tmp):
            os.remove(os.path.join(tmp, fn))
        os.rmdir(tmp)
    if want("topo"):
        wire = wire_copy(body, val_col)
        body.hide_render = True
        for view in ("Front", "Back", "Iso"):
            render(cams[f"Cam_{view}"], R(f"topology_{view.lower()}.png"))
        skel = skeleton_mesh(rig, val_col)
        render(cams["Cam_Front"], R("skeleton_front.png"))
        render(cams["Cam_Iso"], R("skeleton_iso.png"))
        bpy.data.objects.remove(skel)
        body.hide_render = False
        cf = cams["Cam_Front"]
        cf.data.ortho_scale = 0.42
        cf.location = Vector((0, -8, 1.67))
        look_at(cf, (0, 0, 1.67))
        render(cf, R("detail_head_front.png"), (768, 768))
        wire.hide_render = True
        render(cf, R("detail_face_shaded.png"), (768, 768))
        wire.hide_render = False
        cs = cams["Cam_Side"]
        cs.data.ortho_scale = 0.42
        cs.location = Vector((8, 0, 1.67))
        look_at(cs, (0, 0, 1.67))
        render(cs, R("detail_head_side.png"), (768, 768))
        hand = rig.data.bones["hand.l"].head_local
        cf.data.ortho_scale = 0.30
        cf.location = Vector((hand.x, hand.y - 6, hand.z - 0.04))
        look_at(cf, (hand.x, hand.y, hand.z - 0.04))
        render(cf, R("detail_hand_left.png"), (768, 768))
        foot = rig.data.bones["foot.l"].head_local
        ci = cams["Cam_Iso"]
        ci.location = Vector(iso_loc(1.4, (foot.x, foot.y - 0.06, 0.05)))
        look_at(ci, (foot.x, foot.y - 0.06, 0.05))
        render(ci, R("detail_foot_left.png"), (768, 768))
        ci.location = Vector(iso_loc(4.8))
        look_at(ci, (0, 0, 0.92))
        cf.data.ortho_scale = cs.data.ortho_scale = 2.15
        cf.location, cs.location = Vector((0, -8, 0.92)), Vector((8, 0, 0.92))
        look_at(cf, (0, 0, 0.92))
        look_at(cs, (0, 0, 0.92))
        bpy.data.objects.remove(wire)
    if want("variants"):
        variants = [
            ("base", {}, 1.00), ("masculino", {"body_masculine": 1.0}, 1.0),
            ("feminino", {"body_feminine": 1.0}, 1.0),
            ("musculoso", {"body_muscular": 1.0, "shoulders_wide": 0.8, "body_masculine": 0.6}, 1.0),
            ("magro", {"body_thin": 1.0}, 1.0), ("pesado", {"body_heavy": 1.0}, 1.0),
            ("alto", {"body_thin": 0.3}, 1.10), ("baixo", {"body_heavy": 0.6, "head_size": 0.5}, 0.86),
            ("elfo", {"ear_pointed": 1.0, "ear_size": 0.5, "body_thin": 0.4}, 1.04),
        ]
        tmp = os.path.join(RENDER_DIR, "_frames")
        os.makedirs(tmp, exist_ok=True)
        keys = body.data.shape_keys.key_blocks
        cf = cams["Cam_Front"]
        cf.data.ortho_scale = 2.3
        cf.location = Vector((0, -8, 1.0))
        look_at(cf, (0, 0, 1.0))
        rows = [[], []]
        p_tpose(rig)
        for label, vals, scale in variants:
            for kb in keys[1:]:
                kb.value = vals.get(kb.name, 0.0)
            rig.scale = (scale, scale, scale)
            upd()
            path = os.path.join(tmp, f"var_{label}.png")
            render(cf, path, (420, 900))
            rows[0].append(path)
        rig.scale = (1, 1, 1)
        exprs = [("neutro", {}), ("piscando", {"expr_blink": 1.0}),
                 ("feliz", {"expr_smile": 1.0, "expr_mouth_open": 0.4}),
                 ("bravo", {"expr_angry": 1.0}), ("triste", {"expr_sad": 1.0}),
                 ("surpreso", {"expr_mouth_open": 1.0, "eye_size": 0.4})]
        reset_pose(rig)
        cf.data.ortho_scale = 0.36
        cf.location = Vector((0, -8, 1.67))
        look_at(cf, (0, 0, 1.67))
        for label, vals in exprs:
            for kb in keys[1:]:
                kb.value = vals.get(kb.name, 0.0)
            path = os.path.join(tmp, f"face_{label}.png")
            render(cf, path, (360, 360))
            rows[1].append(path)
        for kb in keys[1:]:
            kb.value = 0.0
        compose([rows[0]], R("variants_front.png"), (420, 900))
        compose([rows[1]], R("faces_expressions.png"), (360, 360))
        for fn in os.listdir(tmp):
            os.remove(os.path.join(tmp, fn))
        os.rmdir(tmp)
        cf.data.ortho_scale = 2.15
        cf.location = Vector((0, -8, 0.92))
        look_at(cf, (0, 0, 0.92))
        print("HB_VARIANTS", [v[0] for v in variants], [e[0] for e in exprs])


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.unit_settings.system = "METRIC"
    sc.unit_settings.scale_length = 1.0
    sc.render.fps = 30
    root_col = bpy.data.collections.new("Humanoid_Base")
    sc.collection.children.link(root_col)
    rig_col = bpy.data.collections.new("HB_Rig")
    mesh_col = bpy.data.collections.new("HB_Mesh")
    wgt_col = bpy.data.collections.new("HB_Widgets")
    val_col = bpy.data.collections.new("HB_Validation")
    for c in (rig_col, mesh_col, wgt_col):
        root_col.children.link(c)
    sc.collection.children.link(val_col)
    widgets = make_widgets(wgt_col)
    bpy.context.view_layer.layer_collection.children["Humanoid_Base"] \
        .children["HB_Widgets"].exclude = True

    probe, info = build_body_mesh()  # o rig precisa dos pontos da mão e dos dedos
    probe.bm.free()
    rig = build_rig(info, rig_col, widgets)
    body, info, metas = build_body_object(mesh_col, rig)
    actions = build_actions(rig)

    cams = setup_render_scene(val_col)
    stats = mesh_stats(body, rig)
    stats["actions"] = sorted(actions)
    print("HB_STATS", json.dumps(stats))

    os.makedirs(os.path.dirname(OUT_BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND, compress=True)
    try:
        export_all(rig, body)
    except (RuntimeError, PermissionError) as exc:
        # p.ex. o GLB aberto/travado por outro programa: o .blend já está salvo
        print("HB_EXPORT_FAILED", str(exc).splitlines()[-1][:200])
    os.makedirs(RENDER_DIR, exist_ok=True)
    with open(os.path.join(RENDER_DIR, "stats.json"), "w", encoding="utf-8") as fh:
        json.dump(stats, fh, indent=2, ensure_ascii=False)

    if "--no-render" not in ARGS:
        renders(rig, body, cams, val_col, actions)
    if "--no-verify" not in ARGS:
        report = verify_exports()
        print("HB_VERIFY", json.dumps(report))
        with open(os.path.join(RENDER_DIR, "export_check.json"), "w", encoding="utf-8") as fh:
            json.dump(report, fh, indent=2, ensure_ascii=False)


if __name__ == "__main__":
    main()

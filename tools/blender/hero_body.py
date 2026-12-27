"""Anatomia esculpida do corpo do herói (RPG estilizado, atlético e seco).

Mesma ideia da cabeça (hero_head.py): mais resolução na própria malha do corpo e
formas de verdade na geometria, sem textura. Cada músculo é um volume elipsoidal
que empurra a pele ao longo da normal (positivo = volume, negativo = sulco). Os dos
membros são descritos no espaço do osso (ponto ao longo do osso + deslocamento para
frente/fora), então continuam certos na pose A e na animação. O V do tronco (cintura
e quadril estreitos, dorsal larga) é um deslocamento lateral.

Tudo é aplicado igual em todas as camadas de shape key, então as chaves de corpo
(músculo, peso, ombros) continuam funcionando por cima.
"""
import math

import bmesh
import numpy as np
from mathutils import Vector

# ------------------------------------------------------------------------------------
# músculos do tronco: (centro x>=0 espelhado, raios, amplitude m, ossos donos)
# y negativo = frente. Medidas da base: frente do peito y≈-0.105 em z 1.30,
# costas y≈+0.10, largura do peito x≈0.20 (com o braço), cintura x≈0.13 em z 1.10.
# ------------------------------------------------------------------------------------
TORSO = ("chest", "spine", "hips", "neck")
SHOULDER = ("chest", "shoulder", "upperarm")

TORSO_FORMS = [
    # peitoral: placa larga e achatada (não busto), borda de baixo bem marcada
    ((0.078, -0.097, 1.328), (0.090, 0.035, 0.060), 0.0065, TORSO),
    ((0.128, -0.070, 1.352), (0.040, 0.050, 0.045), 0.0070, SHOULDER),   # inserção no ombro
    ((0.078, -0.100, 1.262), (0.090, 0.050, 0.013), -0.0070, TORSO),     # sulco sob o peito
    ((0.000, -0.106, 1.315), (0.012, 0.050, 0.075), -0.0060, TORSO),     # esterno
    ((0.065, -0.060, 1.423), (0.070, 0.040, 0.008), -0.0030, TORSO),     # clavícula
    # abdômen: 3 pares de gomos, linha alba e intersecções
    ((0.028, -0.092, 1.208), (0.021, 0.040, 0.022), 0.0075, TORSO),
    ((0.027, -0.090, 1.150), (0.021, 0.040, 0.022), 0.0075, TORSO),
    ((0.026, -0.088, 1.093), (0.020, 0.040, 0.022), 0.0068, TORSO),
    ((0.000, -0.095, 1.150), (0.0070, 0.050, 0.120), -0.0060, TORSO),    # linha alba
    ((0.028, -0.092, 1.179), (0.040, 0.040, 0.0060), -0.0045, TORSO),
    ((0.027, -0.090, 1.121), (0.040, 0.040, 0.0060), -0.0045, TORSO),
    ((0.058, -0.078, 1.020), (0.012, 0.040, 0.075), -0.0050, TORSO),     # linha do V (inguinal)
    # serrátil
    ((0.118, -0.050, 1.250), (0.018, 0.030, 0.014), 0.0035, TORSO),
    ((0.122, -0.040, 1.218), (0.018, 0.030, 0.014), 0.0035, TORSO),
    # costas: trapézio (inclina do pescoço ao ombro), dorsal, coluna
    ((0.070, 0.030, 1.440), (0.075, 0.065, 0.040), 0.0110, TORSO + ("shoulder",)),
    ((0.060, 0.075, 1.360), (0.045, 0.040, 0.070), 0.0070, TORSO),       # trapézio médio
    ((0.108, 0.060, 1.280), (0.055, 0.055, 0.095), 0.0130, TORSO),       # dorsal
    ((0.000, 0.090, 1.250), (0.011, 0.050, 0.200), -0.0060, TORSO),      # sulco da coluna
    ((0.075, 0.085, 1.330), (0.040, 0.040, 0.050), 0.0045, TORSO),       # escápula
    # pescoço: esternocleidomastoideo
    ((0.032, -0.030, 1.505), (0.012, 0.040, 0.050), 0.0040, ("neck",)),
]

# V do tronco: estreita a cintura e o quadril (fator lateral por altura z).
# (z0, z1, fator no meio da faixa, ossos que entram)
V_TAPER_Z = [0.70, 0.80, 0.90, 1.00, 1.10, 1.20, 1.28, 1.34]
V_TAPER_K = [1.00, 0.92, 0.87, 0.86, 0.87, 0.92, 0.98, 1.00]   # curva única, sem "pneu"
V_TAPER_BONES = TORSO + ("upperleg",)
LAT_FLARE = (1.20, 1.40, 1.08)  # dorsal abre as costas (só y > 0)
NECK_THICK = 1.0                # (o pescoço vem do SDF da cabeça: aqui não mexe)

# ------------------------------------------------------------------------------------
# músculos dos membros, no espaço do osso: (osso sem lado, t ao longo do osso,
# frente m, fora m, raio ao longo, raio através, amplitude)
# frente = -Y do mundo; fora = para longe do centro do corpo.
# ------------------------------------------------------------------------------------
LIMB_FORMS = [
    # ombro e braço
    ("upperarm", 0.04, 0.000, 0.018, 0.120, 0.070, 0.0085),   # deltoide (capa redonda)
    ("upperarm", 0.10, -0.028, 0.010, 0.045, 0.035, 0.0050),   # deltoide anterior
    ("upperarm", 0.55, -0.030, 0.000, 0.095, 0.034, 0.0130),   # bíceps
    ("upperarm", 0.42, 0.032, 0.005, 0.110, 0.036, 0.0130),    # tríceps
    ("upperarm", 0.30, 0.000, 0.034, 0.050, 0.020, -0.0030),   # sulco deltoide/bíceps
    # antebraço: volume perto do cotovelo, afina no pulso
    ("lowerarm", 0.22, -0.018, 0.022, 0.090, 0.036, 0.0150),   # braquiorradial/extensores
    ("lowerarm", 0.25, 0.010, -0.018, 0.085, 0.032, 0.0110),   # flexores
    ("lowerarm", 0.90, 0.000, 0.000, 0.070, 0.050, -0.0035),   # pulso fino
    # coxa
    ("upperleg", 0.42, -0.055, 0.010, 0.170, 0.055, 0.0120),   # reto femoral
    ("upperleg", 0.55, -0.030, 0.048, 0.150, 0.040, 0.0085),   # vasto lateral
    ("upperleg", 0.82, -0.040, -0.040, 0.070, 0.034, 0.0105),  # vasto medial (gota)
    ("upperleg", 0.45, 0.040, 0.000, 0.170, 0.050, 0.0045),    # posterior
    ("upperleg", 0.30, 0.000, -0.045, 0.130, 0.030, 0.0040),   # adutor
    # joelho e perna
    ("lowerleg", 0.00, -0.046, 0.000, 0.030, 0.026, 0.0040),   # patela
    ("lowerleg", 0.08, -0.042, 0.000, 0.022, 0.035, -0.0035),  # sob a patela
    ("lowerleg", 0.26, 0.040, -0.016, 0.120, 0.036, 0.0095),   # gastrocnêmio interno
    ("lowerleg", 0.22, 0.038, 0.018, 0.110, 0.032, 0.0075),    # gastrocnêmio externo
    ("lowerleg", 0.30, -0.030, 0.018, 0.120, 0.020, 0.0040),   # tibial anterior
    ("lowerleg", 0.85, 0.000, 0.000, 0.070, 0.045, -0.0035),   # tornozelo fino
]

# ganho global: a 1ª versão (1.0) ficou rasa demais para o cel shading desenhar
FORM_GAIN = 1.8
GROOVE_GAIN = 1.7

LIMB_BONES = ("shoulder", "upperarm", "lowerarm", "wrist", "upperleg", "lowerleg")


def _bone_frame(rig, name):
    b = rig.data.bones[name]
    h = rig.matrix_world @ b.head_local
    t = rig.matrix_world @ b.tail_local
    a = t - h
    side = 1.0 if h.x >= 0 else -1.0
    f = Vector((0.0, -1.0, 0.0))
    f = (f - a.normalized() * f.dot(a.normalized())).normalized()
    o = a.normalized().cross(f)
    if o.x * side < 0:
        o = -o
    return h, a, f, o


def _weights(ob):
    names = {g.index: g.name for g in ob.vertex_groups}
    return names


def refine_body(body, rig, cuts=2, smooth_iter=4):
    """Subdivide o corpo (sem cabeça, mãos e pés) e esculpe a anatomia."""
    me = body.data
    bm = bmesh.new()
    bm.from_mesh(me)
    deform = bm.verts.layers.deform.active
    shapes = list(bm.verts.layers.shape.values())
    gname = _weights(body)
    gid = {n: i for i, n in gname.items()}
    skip = {i for n, i in gid.items() if n.split(".")[0] in (
        "head", "hand", "handslot", "index", "middle", "ring", "pinky", "thumb",
        "foot", "foot_heel", "foot_tip", "foot_ball", "toes")}

    def owned_by_skip(v):
        dv = v[deform]
        return sum(dv.get(i, 0.0) for i in skip) > 0.5

    faces = [f for f in bm.faces if f.material_index == 0
             and f.calc_center_median().z < 1.53
             and not all(owned_by_skip(v) for v in f.verts)]
    edges = list({e for f in faces for e in f.edges})
        # subdivisão LINEAR: as camadas de shape key são interpoladas linearmente, então a
    # base também precisa ser (senão as chaves desfazem o arredondamento e a malha
    # volta facetada, em listras). O arredondamento vem do alisamento abaixo, que
    # aplica o mesmo delta em todas as camadas.
    bmesh.ops.subdivide_edges(bm, edges=edges, cuts=cuts, use_grid_fill=True, smooth=0.0)
    region = [v for v in bm.verts if v.co.z < 1.53 and not owned_by_skip(v)
              and any(f.material_index == 0 for f in v.link_faces)]
    # suaviza as quinas da malha baixa (só a região nova), guardando o delta
    for _ in range(smooth_iter):
        old = {v: v.co.copy() for v in region}
        bmesh.ops.smooth_vert(bm, verts=region, factor=0.6,
                              use_axis_x=True, use_axis_y=True, use_axis_z=True)
        for v in region:
            d = v.co - old[v]
            for lay in shapes:
                v[lay] += d
    # subdivide_edges já interpola as camadas de shape key nos vértices novos
    bm.normal_update()

    # --------------------------------------------------------------------------------
    co = np.array([tuple(v.co) for v in region])
    nor = np.array([tuple(v.normal) for v in region])
    wmat = {}
    for n, i in gid.items():
        base = n.split(".")[0]
        wmat.setdefault(base, np.zeros(len(region)))
        side = n.endswith(".l"), n.endswith(".r")
        wmat.setdefault(n, np.zeros(len(region)))
    for k, v in enumerate(region):
        for i, w in v[deform].items():
            n = gname.get(i)
            if n is None:
                continue
            wmat[n][k] += w
            wmat[n.split(".")[0]][k] += w
    disp = np.zeros(len(region))

    def bump(p, c, r):
        d2 = (((p - c) / r) ** 2).sum(axis=1)
        return np.where(d2 < 1.0, (1.0 - d2) ** 2, 0.0)

    for c, r, amp, owners in TORSO_FORMS:
        own = sum(wmat.get(o, 0.0) for o in owners)
        own = np.clip(own, 0.0, 1.0)
        for sx in ((1.0, -1.0) if c[0] > 0 else (1.0,)):
            cc = np.array([c[0] * sx, c[1], c[2]])
            disp += amp * (FORM_GAIN if amp > 0 else GROOVE_GAIN) * bump(co, cc, np.array(r)) * own

    for bname, t, fr, out, ra, rc, amp in LIMB_FORMS:
        for sfx in (".l", ".r"):
            name = bname + sfx
            if name not in rig.data.bones:
                continue
            h, a, f, o = _bone_frame(rig, name)
            L = a.length
            an = a.normalized()
            c = h + a * t + f * (-fr) + o * out   # fr negativo = frente (-Y)
            rel = co - np.array(tuple(c))
            along = rel @ np.array(tuple(an))
            perp = rel - along[:, None] * np.array(tuple(an))
            d2 = (along / (ra * 1.0)) ** 2 + (np.linalg.norm(perp, axis=1) / rc) ** 2
            w = np.where(d2 < 1.0, (1.0 - d2) ** 2, 0.0)
            # dono: o osso + vizinhos (o deltoide desce liso para o peito e as costas,
            # sem quina onde o peso do braço termina)
            near = {"upperarm": [("shoulder" + sfx, 1.0), ("chest", 0.6)],
                    "lowerleg": [("upperleg" + sfx, 0.5)],
                    "lowerarm": [("upperarm" + sfx, 0.5)],
                    "upperleg": [("hips", 0.6)]}.get(bname, [])
            own = wmat.get(name, 0.0) + sum(k * wmat.get(n, 0.0) for n, k in near)
            own = np.clip(own, 0.0, 1.0)
            disp += amp * (FORM_GAIN if amp > 0 else GROOVE_GAIN) * w * own

    offset = nor * disp[:, None]
    # V do tronco: aperta x na cintura/quadril e abre a dorsal
    tor = np.clip(sum(wmat.get(n, 0.0) for n in TORSO), 0.0, 1.0)
    z = co[:, 2]
    own = np.clip(sum(wmat.get(n, 0.0) for n in V_TAPER_BONES), 0.0, 1.0)
    kz = np.interp(z, V_TAPER_Z, V_TAPER_K)
    offset[:, 0] += co[:, 0] * (kz - 1.0) * own
    # pescoço: seção mais grossa, sem mexer na altura
    nk = np.clip(wmat.get("neck", 0.0), 0.0, 1.0) * np.clip((1.53 - z) / 0.03, 0.0, 1.0)
    offset[:, 0] += co[:, 0] * (NECK_THICK - 1.0) * nk
    offset[:, 1] += (co[:, 1] - 0.004) * (NECK_THICK - 1.0) * nk
    z0, z1, k = LAT_FLARE
    m = np.clip((z - z0) / (z1 - z0), 0.0, 1.0)
    s = np.sin(np.pi * m) * (co[:, 1] > 0)
    offset[:, 0] += co[:, 0] * (k - 1.0) * s * tor

    for v, d in zip(region, offset):
        dv = Vector(tuple(d))
        v.co += dv
        for lay in shapes:
            v[lay] += dv
    # alisamento final leve: tira quinas (ombro, axila) sem apagar as formas
    for _ in range(2):
        old = {v: v.co.copy() for v in region}
        bmesh.ops.smooth_vert(bm, verts=region, factor=0.25,
                              use_axis_x=True, use_axis_y=True, use_axis_z=True)
        for v in region:
            d = v.co - old[v]
            for lay in shapes:
                v[lay] += d
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    me.update()
    return len(region)


def smooth_neck(body, z0=1.40, z1=1.552, iters=10, factor=0.5):
    """Alisa a faixa do pescoço depois da cabeça (tira os anéis da projeção na malha
    densa). Só a faixa z0..z1 do corpo, com queda suave nas bordas; o delta vai para
    todas as camadas de shape key (as chaves continuam valendo)."""
    me = body.data
    bm = bmesh.new()
    bm.from_mesh(me)
    shapes = list(bm.verts.layers.shape.values())
    band = [v for v in bm.verts if z0 <= v.co.z <= z1 and abs(v.co.x) < 0.11]
    if not band:
        bm.free()
        return 0
    def w(z):
        t = min((z - z0) / 0.03, (z1 - z) / 0.03, 1.0)
        t = t * t * (3 - 2 * t) if t > 0 else 0.0
        return max(t, 0.0)
    wt = {v: w(v.co.z) for v in band}
    for _ in range(iters):
        old = {v: v.co.copy() for v in band}
        bmesh.ops.smooth_vert(bm, verts=band, factor=factor,
                              use_axis_x=True, use_axis_y=True, use_axis_z=True)
        for v in band:
            d = (v.co - old[v]) * wt[v]
            v.co = old[v] + d
            for lay in shapes:
                v[lay] += d
    bm.to_mesh(me)
    bm.free()
    me.update()
    return len(band)

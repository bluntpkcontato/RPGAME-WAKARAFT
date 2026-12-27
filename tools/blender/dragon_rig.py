"""Dragão vermelho: separa o primeiro (da esquerda) dos três dragões do FBX do Tripo,
alinha, abre a cavidade da boca, monta esqueleto (com mandíbula), pesos e animações com
peso/atraso/voo e exporta assets/enemies/models/red_dragon.glb.

    blender -b -P tools/blender/dragon_rig.py -- [pasta_de_previa]   (na raiz do projeto)
"""
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix, Quaternion

SRC = os.path.abspath("docs/art/mobs_3d/dragon/red_dragon_tripo.fbx")
OUT = os.path.abspath("assets/enemies/models/red_dragon.glb")
PREVIEW = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else ""
HEIGHT = 3.8
FPS = 24
V = Vector

# Plano da linha da boca no modelo alinhado: dobradiça em y=-1.44, z=2.435 até ponta em y=-2.00, z=2.265.
MOUTH_HINGE = V((0.0, -1.44, 2.435))
MOUTH_SLOPE = (2.265 - 2.435) / (-2.00 - (-1.44))
MOUTH_NORMAL = V((0.0, -MOUTH_SLOPE, 1.0)).normalized()
UV_MOUTH = V((0.040, 0.782))   # carmesim escuro uniforme na textura do Tripo
UV_IVORY = V((0.411, 0.294))   # marfim quente para as presas


def mouth_z(y):
    return MOUTH_HINGE.z + (y - MOUTH_HINGE.y) * MOUTH_SLOPE


def load():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=SRC)
    obj = next(o for o in bpy.context.scene.objects if o.type == "MESH")
    obj.data.transform(obj.matrix_world)
    obj.matrix_world.identity()
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    # três dragões soltos na mesma malha: fica o da esquerda (menor X)
    seen, parts = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        stack, part = [v], []
        seen.add(v)
        while stack:
            a = stack.pop()
            part.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b not in seen:
                    seen.add(b)
                    stack.append(b)
        parts.append(part)
    left = min(parts, key=lambda p: sum(v.co.x for v in p) / len(p))
    keep = set(left)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v not in keep], context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    obj.name = obj.data.name = "body"
    align(obj.data)
    obj["jaw_verts"] = list(cut_mouth(obj.data))
    return obj


def align(me):
    """Frente para -Y (linha entre as patas de trás e da frente), pés em z=0."""
    co = [v.co.copy() for v in me.vertices]
    zmin = min(c.z for c in co)
    h = max(c.z for c in co) - zmin
    low = [c for c in co if c.z - zmin < 0.05 * h]
    mid = sum(low, V()) / len(low)
    cen = [V((mid.x + sx * 0.05, mid.y + sy * 0.08, 0)) for sy in (-1, 1) for sx in (-1, 1)]
    for _ in range(30):
        groups = [[], [], [], []]
        for c in low:
            groups[min(range(4), key=lambda i: (c.xy - cen[i].xy).length)].append(c)
        cen = [sum(g, V()) / len(g) if g else cen[i] for i, g in enumerate(groups)]
    front, back = (cen[0] + cen[1]) / 2, (cen[2] + cen[3]) / 2
    d = front - back
    yaw = math.atan2(d.x, -d.y)
    c = (front + back) / 2
    me.transform(Matrix.Scale(HEIGHT / h, 4) @ Matrix.Rotation(-yaw, 4, "Z") @ Matrix.Translation((-c.x, -c.y, -zmin)))


def cut_mouth(me):
    """Abre a fenda da boca ao longo da linha dos dentes, fecha palato/língua e cria presas."""
    bm = bmesh.new()
    bm.from_mesh(me)
    uv_layer = bm.loops.layers.uv.active

    geom, seen_e, seen_v = [], set(), set()
    for f in bm.faces:
        ys = [v.co.y for v in f.verts]
        xs = [abs(v.co.x) for v in f.verts]
        zs = [v.co.z for v in f.verts]
        if min(ys) < -1.43 and min(xs) < 0.34 and max(zs) > 2.12 and min(zs) < 2.55:
            ds = [(v.co - MOUTH_HINGE).dot(MOUTH_NORMAL) for v in f.verts]
            if min(ds) <= 0.02 and max(ds) >= -0.02:
                geom.append(f)
                for e in f.edges:
                    if e not in seen_e:
                        seen_e.add(e)
                        geom.append(e)
                for v in f.verts:
                    if v not in seen_v:
                        seen_v.add(v)
                        geom.append(v)

    res = bmesh.ops.bisect_plane(
        bm, geom=geom, dist=1e-5, plane_co=MOUTH_HINGE, plane_no=MOUTH_NORMAL,
        clear_inner=False, clear_outer=False,
    )
    # Pega todas as arestas que ficaram sobre o plano da boca à frente da dobradiça
    # (inclusive arestas originais da malha que já estavam em cima do plano!).
    lip_edges = []
    for e in bm.edges:
        a_co, b_co = e.verts[0].co, e.verts[1].co
        if 0.5 * (a_co.y + b_co.y) < -1.45 and max(abs(a_co.x), abs(b_co.x)) < 0.34:
            da = abs((a_co - MOUTH_HINGE).dot(MOUTH_NORMAL))
            db = abs((b_co - MOUTH_HINGE).dot(MOUTH_NORMAL))
            if da < 1.5e-4 and db < 1.5e-4:
                lip_edges.append(e)
    bmesh.ops.split_edges(bm, edges=lip_edges)

    upper_edges, lower_edges = [], []
    for e in bm.edges:
        if len(e.link_faces) == 1:
            mid = (e.verts[0].co + e.verts[1].co) * 0.5
            if mid.y < -1.43 and 2.15 < mid.z < 2.52:
                fc = e.link_faces[0].calc_center_median()
                if (fc - MOUTH_HINGE).dot(MOUTH_NORMAL) >= 0.0:
                    upper_edges.append(e)
                else:
                    lower_edges.append(e)

    # Fecha céu da boca (palato) e assoalho (língua) numa mesma ilha UV escura.
    lower_set = set()
    upper_set = set()
    for is_upper, bedges in ((True, upper_edges), (False, lower_edges)):
        if not bedges:
            continue
        center = bm.verts.new(V((0.0, -1.70, mouth_z(-1.70) + (0.032 if is_upper else -0.026))))
        (upper_set if is_upper else lower_set).add(center)
        for e in bedges:
            v0, v1 = e.verts[0], e.verts[1]
            if v0.co.y < -1.455:
                (upper_set if is_upper else lower_set).add(v0)
            if v1.co.y < -1.455:
                (upper_set if is_upper else lower_set).add(v1)
            cross = (v0.co - center.co).cross(v1.co - center.co)
            if (cross.z < 0) != is_upper:
                v0, v1 = v1, v0
            try:
                f_in = bm.faces.new((center, v0, v1))
                if uv_layer:
                    for loop in f_in.loops:
                        loop[uv_layer].uv = UV_MOUTH
            except ValueError:
                pass

    # Presas internas (4 superiores e 2 inferiores): escondidas com a boca fechada, visíveis ao abrir.
    fang_specs = [
        (0.068, -1.85, mouth_z(-1.85) + 0.010, -0.056, 0.016, True),
        (-0.068, -1.85, mouth_z(-1.85) + 0.010, -0.056, 0.016, True),
        (0.125, -1.68, mouth_z(-1.68) + 0.010, -0.048, 0.015, True),
        (-0.125, -1.68, mouth_z(-1.68) + 0.010, -0.048, 0.015, True),
        (0.054, -1.81, mouth_z(-1.81) - 0.010, 0.045, 0.014, False),
        (-0.054, -1.81, mouth_z(-1.81) - 0.010, 0.045, 0.014, False),
    ]
    for fx, fy, fz, dz, rad, is_up in fang_specs:
        inward = -0.008 if fx > 0 else 0.008
        tip = bm.verts.new(V((fx + inward, fy - 0.006, fz + dz)))
        ring = [
            bm.verts.new(V((fx + rad * math.cos(a), fy + rad * math.sin(a), fz)))
            for a in (0.0, math.tau / 3.0, 2.0 * math.tau / 3.0)
        ]
        target_set = upper_set if is_up else lower_set
        target_set.add(tip)
        target_set.update(ring)
        for k in range(3):
            a_v, b_v = ring[k], ring[(k + 1) % 3]
            if not is_up:
                a_v, b_v = b_v, a_v
            try:
                ff = bm.faces.new((a_v, b_v, tip))
                if uv_layer:
                    for loop in ff.loops:
                        loop[uv_layer].uv = UV_IVORY
            except ValueError:
                pass

    # Propaga lower_set pela casca inferior da mandíbula (abaixo do plano e à frente da garganta).
    stack = list(lower_set)
    while stack:
        v = stack.pop()
        for e in v.link_edges:
            nb = e.other_vert(v)
            if nb not in lower_set and nb not in upper_set:
                if nb.co.y < -1.35 and abs(nb.co.x) < 0.34 and 1.95 < nb.co.z < 2.52:
                    if (nb.co - MOUTH_HINGE).dot(MOUTH_NORMAL) < 0.005:
                        lower_set.add(nb)
                        stack.append(nb)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.verts.index_update()
    jaw_indices = [v.index for v in lower_set]
    bm.to_mesh(me)
    bm.free()
    return jaw_indices


# --- esqueleto (coordenadas medidas no modelo alinhado) ----------------------
BONES = {  # nome: (início, fim, pai)
    "body": ((0, 0.85, 1.35), (0, 0.15, 1.45), None),
    "chest": ((0, 0.15, 1.45), (0, -0.55, 1.6), "body"),
    "neck1": ((0, -0.55, 1.6), (0, -0.92, 2.12), "chest"),
    "neck2": ((0, -0.92, 2.12), (0, -1.2, 2.5), "neck1"),
    "head": ((0, -1.2, 2.5), (0, -2.05, 2.3), "neck2"),
    "jaw": ((0, -1.44, 2.435), (0, -1.96, 2.18), "head"),
    "tail1": ((0, 1.0, 1.35), (0, 1.75, 0.98), "body"),
    "tail2": ((0, 1.75, 0.98), (0, 2.55, 0.6), "tail1"),
    "tail3": ((0, 2.55, 0.6), (0, 3.5, 0.5), "tail2"),
    "tail4": ((0, 3.5, 0.5), (0, 4.55, 0.45), "tail3"),
}
for side, x in (("L", 1.0), ("R", -1.0)):
    BONES.update({
        "armF" + side: ((0.5 * x, -0.55, 1.5), (0.66 * x, -0.45, 0.85), "chest"),
        "foreF" + side: ((0.66 * x, -0.45, 0.85), (0.66 * x, -0.72, 0.25), "armF" + side),
        "footF" + side: ((0.66 * x, -0.72, 0.25), (0.7 * x, -1.15, 0.05), "foreF" + side),
        "thigh" + side: ((0.5 * x, 0.85, 1.35), (0.74 * x, 0.55, 0.78), "body"),
        "shin" + side: ((0.74 * x, 0.55, 0.78), (0.76 * x, 1.1, 0.38), "thigh" + side),
        "footB" + side: ((0.76 * x, 1.1, 0.38), (0.76 * x, 0.6, 0.06), "shin" + side),
        "wingA" + side: ((0.32 * x, -0.4, 1.85), (0.85 * x, 0.15, 2.42), "chest"),
        "wingB" + side: ((0.85 * x, 0.15, 2.42), (1.1 * x, 0.05, 3.55), "wingA" + side),
        # mão de morcego: dedo de fora (C, três ossos), dedo do meio (D) e a barra de dentro (E)
        "wingC" + side: ((1.1 * x, 0.05, 3.55), (1.42 * x, 0.85, 2.96), "wingB" + side),
        "wingC2" + side: ((1.42 * x, 0.85, 2.96), (1.55 * x, 1.25, 2.07), "wingC" + side),
        "wingC3" + side: ((1.55 * x, 1.25, 2.07), (1.47 * x, 1.19, 0.94), "wingC2" + side),
        "wingD" + side: ((1.1 * x, 0.05, 3.55), (1.17 * x, 0.68, 2.54), "wingB" + side),
        "wingD2" + side: ((1.17 * x, 0.68, 2.54), (1.1 * x, 0.88, 1.39), "wingD" + side),
        "wingE" + side: ((0.85 * x, 0.15, 2.42), (0.9 * x, 0.68, 1.92), "wingA" + side),
    })


def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (p - (a + ab * t)).length


def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def seg(name):
    return V(BONES[name][0]), V(BONES[name][1])


def nearest(c, names):
    return min(names, key=lambda n: seg_dist(c, *seg(n)))


def is_wing(c):
    ax = abs(c.x)
    return (ax > 0.98 and c.z > 0.85) or (c.z > 2.08 and ax > 0.2 and c.y > -0.5) \
        or (ax > 0.62 and c.z > 1.92 and c.y > -0.55)


WING = {"wingA": .17, "wingB": .15, "wingC": .11, "wingC2": .11, "wingC3": .12, "wingD": .08, "wingD2": .10, "wingE": .10}


def refine_wings(obj):
    """Divide a malha das asas para a membrana dobrar em curva (a pintura continua igual)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    edges = [e for e in bm.edges if all(is_wing(v.co) for v in e.verts)]
    bmesh.ops.subdivide_edges(bm, edges=edges, cuts=1, use_grid_fill=True)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.to_mesh(obj.data)
    bm.free()


def wing_weights(me, ws, near):
    """Junto do osso a pele é dele; a membrana entre dois dedos é repartida como um tecido esticado."""
    skin, fixed = {}, {}
    for i, v in enumerate(me.vertices):
        if not is_wing(v.co):
            continue
        side = "L" if v.co.x > 0 else "R"
        dist = {n: seg_dist(v.co, *seg(n + side)) for n in WING}
        best = min(dist, key=lambda n: dist[n] / WING[n])
        root = 1 - smooth(.10, .42, (v.co - seg("wingA" + side)[0]).length)
        if dist[best] < WING[best]:
            fixed[i] = {best + side: 1 - root, "chest": root} if best == "wingA" else {best + side: 1.0}
        skin[i] = fixed.get(i) or {n + side: (WING[n] / max(d, .01)) ** 4 for n, d in dist.items()}
        total = sum(skin[i].values())
        skin[i] = {k: w / total for k, w in skin[i].items()}
    for _ in range(60):
        new = {}
        for i in skin:
            if i in fixed or not near[i]:
                new[i] = skin[i]
                continue
            acc = {}
            for n in near[i]:
                for k, w in skin.get(n, ws[n]).items():
                    acc[k] = acc.get(k, 0) + w / len(near[i])
            new[i] = acc
        skin = new
    for i, w in skin.items():
        ws[i] = w


def weight_of(c, is_jaw):
    side = "L" if c.x > 0 else "R"
    ax = abs(c.x)
    if is_wing(c):
        return {nearest(c, [n + side for n in WING]): 1.0}
    front = -1.45 < c.y < -0.1 and ax > 0.34 and c.z < 1.45
    hind = 0.3 < c.y < 1.45 and ax > 0.34 and c.z < 1.5
    if front or hind:
        names = ("armF", "foreF", "footF") if front else ("thigh", "shin", "footB")
        bone = nearest(c, [n + side for n in names])
        keep = 1.0 - smooth(1.0, 1.5, c.z)
        base = "chest" if front else "body"
        return {bone: keep, base: 1.0 - keep}
    if c.y > 1.05 and c.z < 2.2:
        return {nearest(c, ["tail1", "tail2", "tail3", "tail4"]): 1.0}
    if is_jaw:
        jw = smooth(-1.35, -1.46, c.y)
        return {"jaw": jw, "head": 1.0 - jw} if jw < 0.999 else {"jaw": 1.0}
    if c.y < -0.62 and c.z > 1.75:
        if c.y < -1.38 and c.z < 2.65:
            return {"head": 1.0}
        return {nearest(c, ["neck1", "neck2", "head"]): 1.0}
    return {("chest" if c.y < 0.2 else "body"): 1.0}


def build_rig(obj):
    arm = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (head, tail_pt, parent) in BONES.items():
        b = arm.data.edit_bones.new(name)
        b.head, b.tail = head, tail_pt
        if parent:
            b.parent = arm.data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")

    me = obj.data
    jaw_set = set(obj.get("jaw_verts", []))
    if "jaw_verts" in obj:
        del obj["jaw_verts"]
    ws = [weight_of(v.co, i in jaw_set) for i, v in enumerate(me.vertices)]
    # Vértices rígidos do focinho/presas à frente da dobradiça não misturam peso na suavização.
    rigid = {
        i for i, v in enumerate(me.vertices)
        if v.co.y < -1.48 and abs(v.co.x) < 0.34 and 1.95 < v.co.z < 2.62
    }
    near = [[] for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        near[a].append(b)
        near[b].append(a)
    wing_weights(me, ws, near)
    for _ in range(4):  # alisa as emendas para a pele não quebrar
        out = []
        for i, ns in enumerate(near):
            if i in rigid or not ns:
                out.append(ws[i])
                continue
            acc = {k: v * 0.45 for k, v in ws[i].items()}
            for n in ns:
                for k, v in ws[n].items():
                    acc[k] = acc.get(k, 0.0) + v * 0.55 / len(ns)
            out.append(acc)
        ws = out
    groups = {n: obj.vertex_groups.new(name=n) for n in BONES}
    for i, w in enumerate(ws):
        top = sorted(w.items(), key=lambda kv: -kv[1])[:4]
        total = sum(v for _, v in top)
        for k, v in top:
            groups[k].add([i], v / total, "REPLACE")
    obj.parent = arm
    obj.modifiers.new("Armature", "ARMATURE").object = arm
    return arm


# --- animações ---------------------------------------------------------------
# Pose = {osso: (rx, ry, rz)} em radianos nos eixos do mundo (frente = -Y, cima = Z).
#   rx+ : abaixa o que aponta para a frente (inclusive "jaw" -> abre a boca!),
#         levanta a cauda, leva a pata para trás
#   rz  : vira para os lados (+rz vira a cabeça para a esquerda, +X)
# "_move" = (dx, dy, dz) do corpo inteiro.

def jaw(open_rad=0.0, side_yaw=0.0):
    return {"jaw": (open_rad, 0.0, side_yaw)}


# Asa de morcego em seis números, resolvidos osso a osso em wing_pose():
#   abertura (0 fechada, 1 toda aberta), giro do ombro, do pulso e da ponta (+ desce),
#   varredura (+ para trás) e torção (+ bordo da frente para baixo, a membrana atrás sobe).
WING_ROOT = -0.30        # no chão a asa aberta fica em V, com a ponta longe da terra


def wing(spread, shoulder, wrist, tip, sweep=0.0, twist=0.0):
    return {"_wing": (spread, shoulder, wrist, tip, sweep, twist)}


def wings(open_=0.0, flap=0.0, sweep=0.0, tip=None, lag=None, fold=0.0):
    """Pose no chão: open_ abre, flap desce (negativo ergue), lag é o pulso/ponta atrasados."""
    lag = flap * 0.65 if lag is None else lag
    s = open_ * 0.78 * (1 - 0.55 * fold)
    v = WING_ROOT * s
    return wing(s, v + flap * 0.8, v + 0.45 * flap + 0.5 * lag, v + 0.2 * flap + 0.85 * lag, sweep * 0.7, 0.25 * (flap - lag))


DOWN = 0.46              # parte do ciclo em que a asa desce: golpe rápido, volta mais lenta


def stroke(p):
    """-1 com a asa no alto, +1 embaixo. Desce com força e volta mais devagar."""
    p %= 1.0
    return -math.cos(math.pi * p / DOWN) if p < DOWN else math.cos(math.pi * (p - DOWN) / (1 - DOWN))


def beat(p, amp, spread=1.0, base=-0.12, sweep=0.0, power=1.0):
    """Uma batida: o ombro puxa, o pulso vem atrás e a ponta estala por último; na subida a
    asa recolhe os dedos para não empurrar o ar de volta."""
    q = (p % 1.0 - DOWN) / (1 - DOWN)
    up = math.sin(math.pi * q) ** 1.2 if q > 0 else 0.0
    down = math.sin(math.pi * (p % 1.0) / DOWN) if q <= 0 else 0.0
    return wing(spread * (1 - 0.40 * up * power),
                base + amp * 0.78 * stroke(p), base + amp * (0.92 * stroke(p - 0.07) + 0.10 * up), base + amp * 1.12 * stroke(p - 0.17),
                sweep - 0.16 * down * power + 0.20 * up * power, (0.26 * down - 0.30 * up) * power)


def lift_of(p):
    """O corpo sobe enquanto a asa empurra o ar para baixo, um pouco atrasado."""
    return -math.cos(math.tau * (p - 0.13))


def wings_cycle(t, open_base, amp, sweep=0.2, freq=1.0, phase=0.0):
    full = open_base > 1.0
    return beat(t * freq + phase, amp, 1.0 if full else open_base * 0.72, -0.14 if full else -0.26, sweep)


_wing_rest = None


def wing_pose(params):
    """{osso: rotação relativa ao pai, nos eixos do mundo}. Calcula a asa esquerda e espelha."""
    global _wing_rest
    s, fa, fb, fc, sweep, twist = params
    if _wing_rest is None:
        d = {n: (seg(n + "L")[1] - seg(n + "L")[0]).normalized() for n in WING}
        e1 = d["wingB"]
        e3 = e1.cross(d["wingC2"]).normalized()
        e2 = e3.cross(e1)
        ang = {n: math.atan2(v.dot(e2), v.dot(e1)) % math.tau for n, v in d.items()}
        rest = Matrix((e1, e2, e3)).transposed()
        wide = Matrix((V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1)))).transposed()
        _wing_rest = (e3, ang, (wide @ rest.transposed()).to_quaternion(), d["wingA"].rotation_difference(V((0.86, 0.30, 0.36)).normalized()))
    e3, ang, plane, arm_q = _wing_rest
    one = Quaternion()
    fan = {"wingB": -0.22, "wingC": 0.16, "wingC2": 0.36, "wingC3": 0.62, "wingD": 0.92, "wingD2": 1.20, "wingE": 1.50}
    flap = {"wingA": fa, "wingB": fb, "wingC": fb + (fc - fb) * 0.35, "wingC2": fb + (fc - fb) * 0.7, "wingC3": fc,
            "wingD": fb + (fc - fb) * 0.3, "wingD2": fb + (fc - fb) * 0.7, "wingE": fa}
    turn = {"wingA": 0.2, "wingB": 0.6, "wingC": 0.8, "wingC2": 0.9, "wingC3": 1.0, "wingD": 1.3, "wingD2": 1.7, "wingE": 1.0}
    R = lambda a, ax: Matrix.Rotation(a, 3, ax)
    out, whole = {}, {}
    lay = one.slerp(plane, max(-0.1, min(1.05, s))).to_matrix()
    for n in WING:
        if n == "wingA":
            m = one.slerp(arm_q, max(0.0, min(1.05, s))).to_matrix()
        else:
            bend = (fan[n] - ang[n] + math.pi) % math.tau - math.pi if n == "wingB" else fan[n] - ang[n]
            m = lay @ Matrix.Rotation(bend * s, 3, e3)
        whole[n] = R(sweep * (0.6 if n == "wingA" else 1.0), "Z") @ R(flap[n], "Y") @ R(twist * turn[n], "X") @ m
    flip = Matrix.Diagonal((-1, 1, 1))
    for n in WING:
        up = BONES[n + "L"][2]
        rel = (whole[up[:-1]].transposed() @ whole[n]) if up[:-1] in whole else whole[n]
        out[n + "L"], out[n + "R"] = rel, flip @ rel @ flip
    return out


def tail(t, amp, lift=0.0, freq=1.0, curl=0.0, pitch_wave=0.0):
    """Onda que desce pela cauda: cada segmento atrasa em relação ao anterior (inércia)."""
    out = {}
    for i in range(1, 5):
        lag_phase = t * math.tau * freq - i * 0.95
        w_lat = amp * (0.45 + 0.24 * i) * math.sin(lag_phase) + curl * (0.7 + 0.18 * i)
        w_pit = lift * (1.05 if i < 3 else 0.55) + pitch_wave * (0.4 + 0.22 * i) * math.cos(lag_phase - 0.4)
        out["tail%d" % i] = (w_pit, 0.0, w_lat)
    return out


def neck(a, b, head, yaw=0.0, roll=0.0):
    return {
        "neck1": (a, roll * 0.25, yaw * 0.34),
        "neck2": (b, roll * 0.35, yaw * 0.36),
        "head": (head, roll * 0.40, yaw * 0.30),
    }


def leg(front, side, swing, lift, flex=0.0):
    """Pata: swing leva frente(-)/trás(+), lift dobra no ar, flex amortece o peso no apoio."""
    if front:
        return {
            "armF" + side: (swing - 0.26 * lift + 0.35 * flex, 0, 0),
            "foreF" + side: (0.82 * lift - 0.70 * flex, 0, 0),
            "footF" + side: (0.48 * lift - swing * 0.72 + 0.35 * flex, 0, 0),
        }
    return {
        "thigh" + side: (swing - 0.46 * lift - 0.35 * flex, 0, 0),
        "shin" + side: (0.76 * lift + 0.70 * flex, 0, 0),
        "footB" + side: (-0.32 * lift - swing * 0.72 - 0.35 * flex, 0, 0),
    }


def crouch(k, shift_y=0.0, skip_FL=False):
    """Dobra as patas e baixa o corpo mantendo os pés plantados no chão mesmo se o tronco avançar/recuar."""
    out = {}
    swing_comp = -shift_y * 0.66
    for side in "LR":
        if not (skip_FL and side == "L"):
            out.update(leg(True, side, swing_comp, 0.0, flex=k))
        out.update(leg(False, side, swing_comp, 0.0, flex=k))
    out["_move"] = (0.0, shift_y, -0.28 * k)
    return out


def merge(*parts):
    out = {}
    for p in parts:
        for k, v in p.items():
            old = out.get(k, (0,) * len(v))
            out[k] = tuple(a + b for a, b in zip(old, v))
    return out


def keys(t, frames):
    """Interpola entre poses-chave [(t, pose)] com suavização."""
    for (t0, a), (t1, b) in zip(frames, frames[1:]):
        if t <= t1:
            k = smooth(0.0, 1.0, (t - t0) / max(t1 - t0, 1e-6))
            names = set(a) | set(b)
            return {n: tuple(x + (y - x) * k for x, y in zip(a.get(n, (0,) * 6), b.get(n, (0,) * 6))) for n in names}
    return frames[-1][1]


def idle(t):
    s = math.sin(t * math.tau)
    breath = math.sin(t * math.tau * 2.0)               # duas respirações profundas por ciclo
    breath_lag = math.sin(t * math.tau * 2.0 - 0.65)    # cabeça e asas atrasam em relação ao peito
    look = math.sin(t * math.tau) * 0.26
    stretch = smooth(0.50, 0.66, t) * (1 - smooth(0.80, 0.94, t))       # abre as asas, sacode e recolhe
    shiver = stretch * math.sin(t * math.tau * 9.0)
    shiver_lag = stretch * math.sin(t * math.tau * 9.0 - 1.1)
    # Compensação sutil nas patas para os pés não afundarem nem flutuarem com a respiração
    stance = crouch(0.09 * (0.5 - 0.5 * breath))
    return merge(
        stance,
        {"body": (-0.015 * breath, 0, 0.02 * s), "chest": (-0.04 * breath, 0, 0.03 * s)},
        neck(0.06 * s - 0.03 * breath, -0.04 * breath_lag, 0.07 * breath_lag, look, 0.04 * s),
        jaw(0.045 * max(0.0, breath_lag)),
        wing(0.05 + 0.03 * breath_lag + 0.62 * stretch, -0.03 * breath_lag - 0.30 * stretch - 0.10 * shiver, -0.42 * stretch - 0.16 * shiver,
             -0.50 * stretch - 0.26 * shiver_lag, 0.03 * breath_lag, -0.10 * stretch),
        tail(t, 0.14, lift=0.04, pitch_wave=0.03),
    )


def walk(t):
    """Quadrúpede pesado sem escorregar: apoio linear (72% do ciclo) com amortecimento do peso
    a cada pisada e atraso nas asas e na cauda. Passo calibrado para WALK_MPS = 1.85 m/s."""
    out = []
    # Sequência lateral de réptil pesado: traseira E, dianteira E, traseira D, dianteira D
    for front, side, phase in ((False, "L", 0.0), (True, "L", 0.23), (False, "R", 0.5), (True, "R", 0.73)):
        p = (t + phase) % 1.0
        if p < 0.28:   # fase aérea: ergue dobrando a garra e leva à frente
            u = p / 0.28
            swing = 0.41 - 0.82 * smooth(0.0, 1.0, u)
            lift = math.sin(u * math.pi) ** 0.85
            flex = 0.0
        else:          # fase de apoio: velocidade horizontal constante no chão + flexão de peso
            u = (p - 0.28) / 0.72
            swing = -0.41 + 0.82 * u
            lift = 0.0
            # achata o arco circular nos extremos e cede sob o peso logo após o toque (u ~ 0.22)
            impact = math.sin(min(u / 0.45, 1.0) * math.pi) * 0.18
            arc_flat = (1.0 - 4.0 * (u - 0.5) ** 2) * 0.10
            flex = impact + arc_flat
        out.append(leg(front, side, swing, lift, flex))
    step2 = math.sin(t * math.tau * 2.0 - 0.35)   # duas passadas pesadas por ciclo
    roll = math.sin(t * math.tau)
    wing_lag = math.sin(t * math.tau * 2.0 - 1.15)
    head_lag = math.sin(t * math.tau * 2.0 - 0.95)
    return merge(
        *out,
        {
            "body": (0.03 * step2, 0.055 * roll, 0.075 * roll),
            "chest": (0.025 * step2, -0.075 * roll, -0.11 * roll),
            "_move": (0.05 * roll, 0.0, -0.055 * max(0.0, step2) + 0.02),
        },
        neck(0.16 + 0.05 * head_lag, -0.04 * head_lag, -0.11 + 0.04 * head_lag, 0.07 * roll, -0.05 * roll),
        jaw(0.03),
        wing(0.13 + 0.04 * wing_lag, 0.07 * wing_lag, 0.12 * math.sin(t * math.tau * 2.0 - 1.75), 0.20 * math.sin(t * math.tau * 2.0 - 2.4), 0.05),
        tail(t, 0.22, lift=0.06, pitch_wave=0.05),
    )


def run(t):
    """Galope pesado: apoio linear de 44% sem deslizar o pé, salto impulsionado por uma batida
    ampla de asas com atraso no pulso/ponta. Calibrado para RUN_MPS = 4.8 m/s."""
    out = []
    # Pares assimétricos do galope: dianteira E/D (0.0, 0.11), traseira E/D (0.48, 0.59)
    for front, side, phase in ((True, "L", 0.0), (True, "R", 0.11), (False, "L", 0.48), (False, "R", 0.59)):
        p = (t + phase) % 1.0
        if p < 0.44:   # no chão: empurra linearmente de -0.58 a +0.58 sem escorregar
            u = p / 0.44
            swing = -0.58 + 1.16 * u
            lift = 0.0
            flex = math.sin(u * math.pi) * 0.22
        else:          # recolhe no ar e lança à frente
            u = (p - 0.44) / 0.56
            swing = 0.58 - 1.16 * smooth(0.0, 1.0, u)
            lift = math.sin(u * math.pi) * 1.05
            flex = 0.0
        out.append(leg(front, side, swing, lift, flex))
    s = math.sin(t * math.tau)
    c = math.cos(t * math.tau)
    return merge(
        *out,
        {
            "body": (0.15 * s, 0.0, 0.03 * c),
            "chest": (-0.13 * s, 0.0, -0.03 * c),
            "_move": (0.0, 0.0, 0.24 * max(0.0, c) - 0.07 * max(0.0, -c)),
        },
        neck(0.46 - 0.13 * s, 0.12 - 0.06 * c, -0.44 + 0.14 * s),
        jaw(0.10 + 0.06 * max(0.0, s)),
        wings_cycle(t, open_base=0.82, amp=0.52, sweep=0.22, freq=1.0, phase=-0.12),
        tail(t, 0.14, lift=0.15 + 0.10 * s, pitch_wave=0.09),
    )


# --- Sopro de fogo: inspira fundo inflando o peito, comprime e varre escancarando a mandíbula ---
# Sincronizado com CreatureFx.BREATH_SWEEP (attack_breath = 1.6 s: 0.14->0.224s, 0.45->0.72s, 0.72->1.152s).
BREATH_INHALE = merge(
    crouch(0.22, shift_y=0.26),
    {"body": (-0.15, 0, 0), "chest": (-0.26, 0, 0)},
    neck(-0.60, -0.30, 0.80),
    jaw(0.28),
    wings(0.92, -0.34, -0.14, lag=-0.46),
)
BREATH_COIL = merge(
    crouch(0.38, shift_y=0.18),
    {"body": (-0.08, 0, 0), "chest": (-0.16, 0, -0.08)},
    neck(-0.42, -0.18, 0.56, -0.22),
    jaw(0.16),   # comprime um instante antes de cuspir
    wings(0.98, -0.42, -0.18, lag=-0.52),
)


def breath_pose(sweep, t_tail, mouth=0.62, wing_flap=0.14):
    return merge(
        crouch(0.52, shift_y=-0.32),
        {"body": (0.07, -sweep * 0.06, sweep * 0.08), "chest": (0.16, 0, sweep * 0.30)},
        neck(0.76, 0.36, -0.72, sweep, -sweep * 0.12),
        jaw(mouth),
        wings(0.68, wing_flap, 0.38, lag=wing_flap * 1.25),
        tail(t_tail, 0.18, lift=0.26, curl=-sweep * 0.24, pitch_wave=0.06),
    )


def windup_breath(t):
    pose = keys(t, [(0.0, {}), (0.72, BREATH_INHALE), (0.90, BREATH_INHALE), (1.0, BREATH_COIL)])
    tremble = 0.025 * math.sin(t * 92.0) * smooth(0.52, 0.92, t)
    return merge(
        pose,
        neck(0, 0, tremble),
        {"chest": (-0.06 * smooth(0.45, 0.9, t), 0, 0)},
        tail(t * 0.8, 0.12 * smooth(0.0, 0.7, t), lift=0.16 * smooth(0.0, 0.8, t)),
    )


def attack_breath(t):
    # Tempos normalizados (x 1.6s): 0.00 (0.0s, -0.30), 0.14 (0.224s, -0.58), 0.45 (0.72s, +0.58), 0.72 (1.152s, -0.15)
    exhaust = merge(
        crouch(0.60, shift_y=-0.16),
        {"body": (0.08, 0, 0), "chest": (0.10, 0, -0.05)},
        neck(0.42, 0.18, -0.32, -0.08),
        jaw(0.14),
        wings(0.42, 0.26, 0.28, lag=0.38),
        tail(0.85, 0.10, lift=0.14),
    )
    return keys(t, [
        (0.0, merge(BREATH_COIL, tail(0.0, 0.12, lift=0.16))),
        (0.06, breath_pose(-0.34, 0.10, mouth=0.66, wing_flap=0.24)),
        (0.14, breath_pose(-0.58, 0.22, mouth=0.64, wing_flap=0.16)),
        (0.45, breath_pose(0.58, 0.55, mouth=0.64, wing_flap=0.10)),
        (0.72, breath_pose(-0.15, 0.80, mouth=0.54, wing_flap=0.20)),
        (0.84, exhaust),
        (1.0, {}),
    ])


# --- Mordida: recua armando o bote com a boca aberta, avança fechando as presas no impacto e sacode ---
BITE_READY = merge(
    crouch(0.42, shift_y=0.32),
    {"body": (-0.06, 0, -0.08), "chest": (-0.12, 0.06, -0.12)},
    neck(-0.46, -0.38, 0.62, -0.16, 0.22),
    jaw(0.58),
    wings(0.48, -0.26, -0.08, lag=-0.38),
)
# Instante imediatamente antes do impacto: boca no máximo e pata dianteira lançada
BITE_LUNGE_OPEN = merge(
    crouch(0.52, shift_y=-0.52, skip_FL=True),
    {"body": (0.08, 0, 0.06), "chest": (0.20, 0, 0.10)},
    neck(0.68, 0.30, -0.50, 0.05, -0.14),
    jaw(0.66),
    leg(True, "L", -0.52, 0.32),
    wings(0.62, 0.28, 0.32, lag=0.12),
)
# Estalo da mordida: mandíbula fecha com força e pata crava no chão
BITE_SNAP = merge(
    crouch(0.64, shift_y=-0.68, skip_FL=True),
    {"body": (0.12, 0, 0.08), "chest": (0.24, 0, 0.12)},
    neck(0.74, 0.34, -0.60, 0.0, -0.08),
    jaw(0.02),
    leg(True, "L", -0.56, 0.0, flex=0.45),
    wings(0.56, 0.38, 0.42, lag=0.52),
)


def windup_bite(t):
    pose = keys(t, [(0.0, {}), (0.76, BITE_READY), (1.0, BITE_READY)])
    snarl = 0.03 * math.sin(t * 75.0) * smooth(0.6, 1.0, t)
    return merge(pose, jaw(snarl), tail(t * 0.7, 0.16, lift=0.14 * smooth(0.0, 0.8, t)))


def attack_bite(t):
    shake_l = merge(BITE_SNAP, neck(0, 0, 0.05, 0.26, 0.20), jaw(0.05))
    shake_r = merge(BITE_SNAP, neck(0, 0, 0.04, -0.20, -0.16), jaw(0.0))
    recoil = merge(
        crouch(0.36, shift_y=-0.22),
        {"chest": (0.08, 0, 0)},
        neck(0.25, 0.10, -0.18),
        jaw(0.18),
        wings(0.32, 0.16, 0.20, lag=0.28),
    )
    pose = keys(t, [
        (0.0, BITE_READY),
        (0.10, BITE_LUNGE_OPEN),
        (0.17, BITE_SNAP),
        (0.32, shake_l),
        (0.46, shake_r),
        (0.62, recoil),
        (1.0, {}),
    ])
    # Cauda reage com atraso ao bote para a frente
    whip = math.sin(min(t / 0.75, 1.0) * math.pi)
    return merge(pose, tail(t * 1.1, 0.18 * whip, lift=0.32 * whip, pitch_wave=0.10 * whip))


# --- Chicotada de cauda: torce o corpo, arma a cauda em mola, gira com atraso e pousa pesado ---
TAIL_READY = merge(
    crouch(0.72, shift_y=0.10),
    {"body": (0.04, -0.08, -0.52), "chest": (0.06, 0.06, 0.34)},
    neck(0.24, 0.04, -0.18, 0.56, 0.12),
    jaw(0.26),
    wings(0.55, -0.34, 0.28, lag=-0.46),
    {"tail1": (0.12, 0, -0.36), "tail2": (0.08, 0, -0.44), "tail3": (0.02, 0, -0.50), "tail4": (0.0, 0, -0.54)},
)
TAIL_WHIP = merge(
    crouch(0.38),
    neck(0.38, 0.12, -0.32, -0.48),
    jaw(0.42),
    wings(1.05, 0.16, 0.12, lag=-0.10),
)
TAIL_LAND = merge(
    crouch(0.88),
    {"body": (0.10, 0, 0.08), "chest": (0.14, 0, -0.06)},
    neck(0.42, 0.16, -0.32, -0.12),
    jaw(0.12),
    wings(0.65, 0.42, 0.26, lag=0.58),
    {"tail1": (0.04, 0, 0.18), "tail2": (0.02, 0, 0.26), "tail3": (0.0, 0, 0.34), "tail4": (-0.02, 0, 0.44)},
)


def windup_tail(t):
    return keys(t, [(0.0, {}), (0.78, TAIL_READY), (1.0, TAIL_READY)])


def attack_tail(t):
    # Atraso progressivo nos 4 ossos da cauda durante o chicote giratório
    pose = keys(t, [(0.0, TAIL_READY), (0.18, TAIL_WHIP), (0.48, TAIL_WHIP), (0.64, TAIL_LAND), (1.0, {})])
    if t < 0.64:
        for i in range(1, 5):
            # Cada segmento desenrola um pouco depois do anterior e estala na ponta
            u = smooth(0.02 * (i - 1), 0.20 + 0.05 * i, t)
            fade = 1.0 - smooth(0.46, 0.64, t)
            lat = (-0.36 + (0.60 + 0.10 * i) * u) * fade
            pit = (0.10 - 0.32 * u * (1.1 - 0.15 * i)) * fade
            old = pose.get("tail%d" % i, (0, 0, 0))
            pose["tail%d" % i] = (old[0] * (1.0 - fade) + pit, 0.0, old[2] * (1.0 - fade) + lat)
    spin = math.tau * smooth(0.0, 0.54, t)
    hop = math.sin(math.pi * min(t / 0.54, 1.0)) if t < 0.54 else 0.0
    rx, ry, rz = pose.get("body", (0, 0, 0))
    move = pose.get("_move", (0, 0, 0))
    pose["body"] = (rx, ry, rz + spin)
    pose["_move"] = (move[0], move[1], move[2] + 0.44 * hop)
    pose["_spin"] = (spin, 0, 0)
    return pose


# --- Investida alada (pounce): agacha fundo, bate as asas, voa rasante e aterrissa com impacto ---
def pounce_air(flap, wing_lag, jaw_open=0.48, pitch=-0.20):
    return merge(
        {"body": (pitch, 0, 0), "_move": (0, 0, 1.05)},
        leg(True, "L", -0.88, 0.38), leg(True, "R", -0.88, 0.38),
        leg(False, "L", 0.72, 0.28), leg(False, "R", 0.72, 0.28),
        neck(0.46, 0.16, -0.32),
        jaw(jaw_open),
        wings(1.08, flap, 0.10, lag=wing_lag),
        tail(0.4, 0.08, lift=0.22),
    )


POUNCE_READY = merge(
    crouch(1.08, shift_y=0.20),
    {"body": (0.10, 0, 0), "chest": (0.06, 0, 0)},
    neck(0.38, 0.06, -0.34),
    jaw(0.24),
    wings(0.96, -0.62, -0.18, lag=-0.74),
    tail(0.25, 0.10, lift=0.28),
)
# Toque inicial + compressão máxima de impacto (cabeça, peito e cauda afundam pelo peso)
POUNCE_IMPACT = merge(
    crouch(1.30, shift_y=-0.12),
    {"body": (0.16, 0, 0), "chest": (0.18, 0, 0)},
    neck(0.68, 0.28, -0.52),
    jaw(0.08),
    wings(1.05, 0.58, 0.22, lag=0.76),
    {"tail1": (-0.18, 0, 0.06), "tail2": (-0.22, 0, -0.05), "tail3": (-0.16, 0, 0.04), "tail4": (-0.08, 0, -0.04)},
)
POUNCE_SETTLE = merge(
    crouch(0.85, shift_y=-0.06),
    {"body": (0.08, 0, 0), "chest": (0.08, 0, 0)},
    neck(0.42, 0.14, -0.32),
    jaw(0.14),
    wings(0.72, 0.30, 0.24, lag=0.42),
    tail(0.65, 0.10, lift=0.26),
)


def windup_pounce(t):
    return keys(t, [(0.0, {}), (0.78, POUNCE_READY), (1.0, POUNCE_READY)])


def attack_pounce(t):
    # lunge_time = 0.65s sobre clipe de 1.5s -> aterrissagem ocorre em t = 0.43!
    return keys(t, [
        (0.0, POUNCE_READY),
        (0.12, pounce_air(0.75, 0.35, jaw_open=0.54, pitch=-0.24)),
        (0.28, pounce_air(-0.22, -0.42, jaw_open=0.46, pitch=-0.08)),
        (0.41, pounce_air(0.18, -0.05, jaw_open=0.36, pitch=0.14)),
        (0.47, POUNCE_IMPACT),
        (0.66, POUNCE_SETTLE),
        (1.0, {}),
    ])


# --- Voo (< 50% de vida): decola batendo as asas, paira no alto mirando e mergulha esmagando ---
# Nota: a elevação real no mundo (5.2 m) e o deslocamento do mergulho são feitos no CharacterBody3D
# em enemy.gd, para colisão, sombra/alvo no chão e câmera acompanharem o voo de verdade!
DIVE_CROUCH = merge(
    crouch(1.18, shift_y=0.16),
    {"body": (0.12, 0, 0), "chest": (0.10, 0, 0)},
    neck(0.42, 0.10, -0.36),
    jaw(0.18),
    wings(0.95, -0.68, -0.20, lag=-0.82),
    tail(0.15, 0.08, lift=0.30),
)


def hover_pose(t_cycle, pitch=-0.12, jaw_open=0.32):
    """Pose no ar com patas recolhidas sob o corpo, batida ampla de asas e cauda pendendo."""
    return merge(
        {"body": (pitch, 0, 0), "chest": (pitch * 0.4, 0, 0)},
        leg(True, "L", 0.35, 0.85), leg(True, "R", 0.35, 0.85),
        leg(False, "L", 0.62, 0.65), leg(False, "R", 0.62, 0.65),
        neck(0.32 - pitch * 0.5, 0.18, -0.45 - pitch * 0.4),
        jaw(jaw_open),
        {"_move": (0, 0, 0.16 * lift_of(t_cycle))},
        wings_cycle(t_cycle, open_base=1.08, amp=0.80, sweep=0.04, freq=1.0),
        tail(t_cycle, 0.12, lift=-0.22, pitch_wave=0.12),
    )


DIVE_AIM_AIR = merge(
    {"body": (0.34, 0, 0), "chest": (0.18, 0, 0)},
    leg(True, "L", -0.55, 0.55), leg(True, "R", -0.55, 0.55),
    leg(False, "L", 0.75, 0.40), leg(False, "R", 0.75, 0.40),
    neck(0.45, 0.20, -0.25),
    jaw(0.62),
    wing(1.0, -0.85, -1.0, -1.05, -0.10, -0.20),
    {"tail1": (0.15, 0, 0.05), "tail2": (0.12, 0, -0.05), "tail3": (0.08, 0, 0.04), "tail4": (0.05, 0, 0)},
)

DIVE_PLUNGE = merge(
    {"body": (0.56, 0, 0), "chest": (0.22, 0, 0)},
    leg(True, "L", -0.95, 0.25), leg(True, "R", -0.95, 0.25),
    leg(False, "L", 0.85, 0.25), leg(False, "R", 0.85, 0.25),
    neck(0.48, 0.22, -0.18),
    jaw(0.56),
    wing(0.55, -0.22, -0.28, -0.25, 0.70, 0.10),   # asas recolhidas em flecha no mergulho
    {"tail1": (0.22, 0, 0), "tail2": (0.18, 0, 0), "tail3": (0.14, 0, 0), "tail4": (0.10, 0, 0)},
)

DIVE_CRASH = merge(
    crouch(1.34, shift_y=-0.10),
    {"body": (0.20, 0, 0), "chest": (0.22, 0, 0)},
    neck(0.76, 0.34, -0.58),
    jaw(0.06),
    wings(1.12, 0.64, 0.18, lag=0.88),
    {"tail1": (-0.24, 0, 0.08), "tail2": (-0.28, 0, -0.06), "tail3": (-0.20, 0, 0.06), "tail4": (-0.12, 0, -0.04)},
)


def windup_dive(t):
    """1.45 s: agacha no chão (0..0.20), decola com batida forte (0.20..0.52), paira batendo asas
    no alto (0.52..0.86) e arma o mergulho rugindo lá de cima (0.86..1.0)."""
    if t < 0.20:
        return keys(t / 0.20, [(0.0, {}), (1.0, DIVE_CROUCH)])
    if t < 0.86:
        u = (t - 0.20) / 0.66
        # Duas batidas possantes de asa durante a subida e o pairar
        air = hover_pose(u * 2.1 + 0.18, pitch=-0.22 * (1.0 - u) + 0.08 * u, jaw_open=0.22 + 0.22 * u)
        blend = smooth(0.0, 0.22, u)
        return keys(blend, [(0.0, DIVE_CROUCH), (1.0, air)])
    u = (t - 0.86) / 0.14
    return keys(u, [(0.0, hover_pose(2.28, pitch=0.08, jaw_open=0.44)), (1.0, DIVE_AIM_AIR)])


def attack_dive(t):
    """1.65 s: mergulho em picada (0..0.18 -> 0.30s), impacto devastador na aterrissagem (0.18..0.27),
    recuperação pesada no chão (0.27..0.64) e retorno (0.64..1.0)."""
    return keys(t, [
        (0.0, DIVE_AIM_AIR),
        (0.07, DIVE_PLUNGE),
        (0.17, DIVE_PLUNGE),
        (0.22, DIVE_CRASH),
        (0.32, DIVE_CRASH),
        (0.62, POUNCE_SETTLE),
        (1.0, {}),
    ])


# --- Voo de passeio: decola, atravessa o mapa batendo e planando, e pousa ---
# A subida, o caminho e a descida são do CharacterBody3D (estados takeoff/fly/land em enemy.gd).
FLY_LEGS = merge(leg(True, "L", 0.72, 0.72), leg(True, "R", 0.72, 0.72), leg(False, "L", 1.02, 0.12), leg(False, "R", 1.02, 0.12))


def fly_pose(p, power, t):
    """p conta batidas; power 1 bate, 0 plana com a asa aberta e a ponta tremendo no vento."""
    bob = lift_of(p) * power
    b = beat(p, 0.86, 1.0, -0.10, 0.05)["_wing"]
    quiver = 0.035 * math.sin(t * math.tau * 5)
    g = (1.0, -0.13 + quiver * 0.3, -0.10 + quiver, -0.24 + quiver * 1.8, 0.10, 0.04 + quiver * 0.5)
    return merge(
        {"body": (-0.05 - 0.05 * bob, 0, 0), "chest": (0.05 * bob, 0, 0), "_move": (0, 0, 0.26 * bob), "_wing": tuple(x * power + y * (1 - power) for x, y in zip(b, g))},
        FLY_LEGS,
        neck(0.52 - 0.05 * bob, 0.22 - 0.04 * bob, -0.55 + 0.10 * bob, 0.10 * math.sin(t * math.tau)),
        jaw(0.06),
        tail(t * 1.0, 0.09, lift=0.10, freq=1.0, pitch_wave=0.05 + 0.05 * power),
    )


def fly(t):
    """4,4 s: quatro batidas longas e um planeio."""
    power = smooth(0.0, 0.06, t) * (1 - smooth(0.60, 0.72, t))
    return fly_pose(min(t / 0.70, 1.0) * 4.0, power, t)


def takeoff(t):
    """1,6 s: encolhe com as asas erguidas (até 0,26), salta na primeira batida e sobe batendo."""
    ready = merge(crouch(1.22, shift_y=0.12), {"body": (0.10, 0, 0)}, neck(0.36, 0.06, -0.36), jaw(0.20), tail(0.1, 0.06, lift=0.26),
                  wing(1.0, -0.95, -1.08, -1.0, -0.05, -0.10))
    if t < 0.26:
        return keys(t, [(0.0, {}), (0.19, ready), (0.26, ready)])
    u = (t - 0.26) / 0.74
    p = u * 3.0
    climb = merge(fly_pose(p, 1.0, 0.0), {"body": (-0.42 * (1 - smooth(0.45, 1.0, u)), 0, 0)}, neck(0.20 * (1 - u), 0, 0))
    b = beat(p, 1.0 - 0.14 * u, 1.0, -0.10, 0.05)
    climb["_wing"] = b["_wing"]
    k = smooth(0.0, 0.16, u)
    pose = keys(k, [(0.0, ready), (1.0, climb)])
    pose["_wing"] = keys(smooth(0.0, 0.10, u), [(0.0, ready), (1.0, climb)])["_wing"]
    if u > 0.86:   # emenda no começo do voo
        pose = keys((u - 0.86) / 0.14, [(0.0, pose), (1.0, fly(0.0))])
    return pose


def land(t):
    """1,5 s: empina e freia com batidas curtas, toca o chão em 0,60 e assenta recolhendo as asas."""
    def brake(u):
        p = 0.9 + u * 3.0
        return merge(
            {"body": (-0.55 + 0.25 * u, 0, 0), "chest": (-0.10, 0, 0), "_move": (0, 0, 0.12 * lift_of(p)), "_wing": beat(p, 0.70, 1.0, -0.42, -0.12)["_wing"]},
            leg(True, "L", -0.25, 0.42), leg(True, "R", -0.25, 0.42), leg(False, "L", -0.30 + 0.2 * u, 0.12), leg(False, "R", -0.30 + 0.2 * u, 0.12),
            neck(0.42, 0.16, -0.10), jaw(0.24), tail(u, 0.10, lift=-0.10, pitch_wave=0.08))
    if t < 0.16:
        return keys(t / 0.16, [(0.0, fly(0.0)), (1.0, brake(0.27))])
    if t < 0.56:
        return brake(t / 0.60)
    touch = merge(crouch(1.05), {"body": (0.10, 0, 0), "chest": (0.12, 0, 0)}, neck(0.52, 0.20, -0.42), jaw(0.10), tail(0.4, 0.08, lift=0.16),
                  wing(0.92, 0.02, 0.05, 0.12, 0.10, 0.10))
    settle = merge(crouch(0.45), neck(0.2, 0.05, -0.14), tail(0.6, 0.10, lift=0.10), wing(0.70, -0.50, -0.55, -0.50))
    return keys(t, [(0.56, brake(0.56 / 0.60)), (0.63, touch), (0.80, settle), (1.0, {})])


# nome: (função, duração em segundos)
ANIMS = {
    "idle": (idle, 5.0), "walk": (walk, 1.2), "run": (run, 0.96),
    "windup": (windup_bite, 0.62), "attack": (attack_bite, 0.9),
    "windup_bite": (windup_bite, 0.62), "attack_bite": (attack_bite, 0.9),
    "windup_breath": (windup_breath, 1.3), "attack_breath": (attack_breath, 1.6),
    "windup_tail": (windup_tail, 0.95), "attack_tail": (attack_tail, 1.3),
    "windup_pounce": (windup_pounce, 0.95), "attack_pounce": (attack_pounce, 1.5),
    "windup_dive": (windup_dive, 1.45), "attack_dive": (attack_dive, 1.65),
    "takeoff": (takeoff, 1.6), "fly": (fly, 4.4), "land": (land, 1.5),
}


def animate(arm):
    arm.animation_data_create()
    bpy.context.scene.render.fps = FPS
    for name, (fn, seconds) in ANIMS.items():
        frames = round(seconds * FPS)
        action = bpy.data.actions.new(name)
        arm.animation_data.action = action
        for f in range(frames + 1):
            pose = fn(f / frames)
            folded = wing_pose(pose.get("_wing", (0,) * 6))
            for pb in arm.pose.bones:
                rest = pb.bone.matrix_local.to_3x3()
                rx, ry, rz = pose.get(pb.name, (0, 0, 0))
                world = Matrix.Rotation(rz, 3, "Z") @ Matrix.Rotation(ry, 3, "Y") @ Matrix.Rotation(rx, 3, "X")
                pb.rotation_mode = "QUATERNION"
                world = folded.get(pb.name, world)
                q = (rest.inverted() @ world @ rest).to_quaternion()
                if f and q.dot(pb.rotation_quaternion) < 0:
                    q.negate()
                pb.rotation_quaternion = q
                pb.keyframe_insert("rotation_quaternion", frame=f)
                if pb.name == "body":
                    move = V(pose.get("_move", (0, 0, 0)))
                    spin = pose.get("_spin", (0,))[0]
                    if spin:  # gira em torno do meio do corpo, não do quadril
                        pivot = V((0, 0.2, 0))
                        head = V(BONES["body"][0])
                        rel = head - V((pivot.x, pivot.y, head.z))
                        move += Matrix.Rotation(spin, 3, "Z") @ rel - rel
                    pb.location = rest.inverted() @ move
                    pb.keyframe_insert("location", frame=f)
        track = arm.animation_data.nla_tracks.new()
        track.name = name
        track.strips.new(name, 0, action).name = name
        arm.animation_data.action = None


def preview(arm, folder):
    os.makedirs(folder, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.color_type = "TEXTURE"
    scene.render.resolution_x = scene.render.resolution_y = 480
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 9.0
    d = V((1, -0.75, 0.55)).normalized()
    cam.location = V((0, 0.4, 1.7)) + d * 30
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    shots = {
        "idle": (0.0, 0.7),
        "walk": (0.1, 0.6),
        "run": (0.0, 0.5),
        "windup_bite": (0.95,),
        "attack_bite": (0.10, 0.18),
        "windup_breath": (0.85,),
        "attack_breath": (0.14, 0.45),
        "windup_tail": (0.95,),
        "attack_tail": (0.18, 0.64),
        "windup_pounce": (0.95,),
        "attack_pounce": (0.14, 0.48),
        "windup_dive": (0.18, 0.65, 0.98),
        "attack_dive": (0.10, 0.24),
    }
    for name, times in shots.items():
        for tr in arm.animation_data.nla_tracks:
            tr.mute = tr.name != name
        for i, t in enumerate(times):
            scene.frame_set(round(t * ANIMS[name][1] * FPS))
            scene.render.filepath = os.path.join(folder, f"{name}_{i}.png")
            bpy.ops.render.render(write_still=True)
    # Também renderiza um close-up da boca aberta na mordida e no sopro
    cam.data.ortho_scale = 2.4
    d_close = V((0.75, -0.95, 0.25)).normalized()
    for name, t, focus in (
        ("windup_bite", 0.95, V((0, -1.2, 2.5))),
        ("attack_breath", 0.28, V((0, -2.5, 1.5))),
        ("idle", 0.0, V((0, -1.6, 2.3))),
    ):
        cam.location = focus + d_close * 15
        cam.rotation_euler = (-d_close).to_track_quat("-Z", "Y").to_euler()
        for tr in arm.animation_data.nla_tracks:
            tr.mute = tr.name != name
        scene.frame_set(round(t * ANIMS[name][1] * FPS))
        scene.render.filepath = os.path.join(folder, f"close_{name}.png")
        bpy.ops.render.render(write_still=True)
    for tr in arm.animation_data.nla_tracks:
        tr.mute = False
    scene.frame_set(0)


def main():
    obj = load()
    refine_wings(obj)
    arm = build_rig(obj)
    animate(arm)
    bpy.ops.export_scene.gltf(filepath=OUT, export_animation_mode="NLA_TRACKS", export_yup=True,
                              export_image_format="JPEG")
    print("OK", OUT, len(obj.data.polygons), "faces")
    if PREVIEW:
        preview(arm, PREVIEW)


main()

"""Esqueleto, pesos e animações (idle, walk, windup, attack) do lobo e do goblin.
Usado por mob_finish.py. No Blender a frente é -Y. Gosma não tem esqueleto (anima no jogo)."""
import bpy, bmesh, math, os
from mathutils.kdtree import KDTree
from mathutils import Quaternion, Vector, Matrix

FPS = 24


def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (p - (a + ab * t)).length


def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def mean(pts, fallback):
    return sum(pts, Vector()) / len(pts) if pts else Vector(fallback)


def wolf_layout(co, H):
    low = [c for c in co if c.z < 0.08 * H]
    mid = (min(c.y for c in low) + max(c.y for c in low)) / 2
    feet = {}
    for side, sx in (("L", 1), ("R", -1)):
        for end, sy in (("F", -1), ("B", 1)):
            feet[end + side] = mean([c for c in low if c.x * sx > 0 and (c.y - mid) * sy > 0], (sx * 0.15, mid + sy * 0.4, 0))
    fy = (feet["FL"].y + feet["FR"].y) / 2
    by = (feet["BL"].y + feet["BR"].y) / 2
    ys, ye = min(c.y for c in co), max(c.y for c in co)
    hips = Vector((0, by, 0.62 * H))
    chest = Vector((0, fy, 0.64 * H))
    bones = {  # nome: (início, fim, pai)
        "body": (hips, chest, None),
        "head": (chest + Vector((0, -0.05, 0.05 * H)), Vector((0, ys, 0.72 * H)), "body"),
        "tail": (hips, Vector((0, ye, 0.45 * H)), "body"),
    }
    for k, f in feet.items():
        root = Vector((f.x, fy if k[0] == "F" else by, 0.52 * H))
        knee = Vector((f.x, (root.y + f.y) / 2 + (0.03 if k[0] == "B" else -0.01), 0.27 * H))
        bones["up" + k] = (root, knee, "body")
        bones["lo" + k] = (knee, Vector((f.x, f.y, 0.0)), "up" + k)

    def weights(c):
        leg = min(feet, key=lambda k: math.hypot((c.x - feet[k].x) * 1.5, c.y - (bones["lo" + k][0].y)))
        base = "body"
        if c.y < fy - 0.06 and c.z > 0.42 * H:
            base = "head"
        elif c.y > by + 0.08 and c.z > 0.22 * H:
            base = "tail"
        near = abs(c.y - bones["lo" + leg][0].y) < 0.22 * H + 0.05
        lw = 0.0 if not near or c.y > by + 0.1 * H + 0.04 or base == "tail" and c.z > 0.4 * H else 1.0 - smooth(0.34 * H, 0.55 * H, c.z)
        lo = 1.0 - smooth(0.22 * H, 0.33 * H, c.z)
        return {base: 1 - lw, "up" + leg: lw * (1 - lo), "lo" + leg: lw * lo}

    return bones, weights


def goblin_layout(co, H):
    feet = {s: mean([c for c in co if c.z < 0.06 * H and c.x * sx > 0], (sx * 0.2, 0, 0)) for s, sx in (("L", 1), ("R", -1))}
    hips = Vector((0, 0, 0.36 * H))
    neck = Vector((0, 0, 0.66 * H))
    bones = {"body": (hips, neck, None), "head": (neck, Vector((0, 0, H)), "body")}
    arms = {}
    for s, sx in (("L", 1), ("R", -1)):
        hip = Vector((feet[s].x * 0.6, 0.0, 0.36 * H))
        knee = (hip + feet[s]) / 2 + Vector((0, -0.03, 0))
        bones["up" + s] = (hip, knee, "body")
        bones["lo" + s] = (knee, Vector((feet[s].x, feet[s].y, 0.02)), "up" + s)
        shoulder = Vector((sx * 0.15 * H, 0.02, 0.6 * H))
        hand = mean([c for c in co if c.x * sx > 0.24 * H and 0.28 * H < c.z < 0.5 * H], (sx * 0.3 * H, 0, 0.4 * H))
        bones["arm" + s] = (shoulder, hand, "body")
        arms[s] = (shoulder, hand)

    def weights(c):
        s = "L" if c.x > 0 else "R"
        shoulder, hand = arms[s]
        ax = abs(c.x)
        # braço (e a clava, na mão direita): tudo que passa do tronco para fora
        aw = 1.0 if seg_dist(c, shoulder, hand) < 0.08 * H and ax > 0.17 * H and (c.z > 0.42 * H or ax > 0.25 * H) else 0.0
        if ax > abs(hand.x) - 0.03 * H and 0.3 * H < c.z < 0.68 * H:
            aw = 1.0  # mão e clava
        head = smooth(0.63 * H, 0.69 * H, c.z)
        leg = 1.0 - smooth(0.3 * H, 0.42 * H, c.z)
        lo = 1.0 - smooth(0.15 * H, 0.22 * H, c.z)
        rest = 1 - aw
        return {"arm" + s: aw, "head": rest * head, "up" + s: rest * leg * (1 - lo),
                "lo" + s: rest * leg * lo, "body": rest * (1 - head) * (1 - leg)}

    return bones, weights


def fox_layout(co, H):
    """Como o lobo, mas a cauda de escorpião sobe e passa por cima das costas."""
    Hb = 0.72 * H
    bones, base_w = wolf_layout(co, Hb)
    hips = bones["body"][0]
    ye = max(c.y for c in co)
    bones["tail"] = (hips + Vector((0, 0.05, 0.05)), Vector((0, ye, 0.8 * H)), "body")
    head_y = bones["head"][0].y

    def weights(c):
        if c.z > 0.66 * H and c.y > head_y + 0.12 or c.y > hips.y + 0.12 and c.z > 0.5 * Hb:
            return {"tail": 1.0}
        return base_w(c)

    return bones, weights


def mage_layout(co, H):
    feet = {s: mean([c for c in co if c.z < 0.05 * H and 0 < c.x * sx < 0.2 * H], (sx * 0.08 * H, 0, 0)) for s, sx in (("L", 1), ("R", -1))}
    hips, neck = Vector((0, 0, 0.3 * H)), Vector((0, 0, 0.6 * H))
    bones = {"body": (hips, neck, None), "head": (neck, Vector((0, 0, H)), "body")}
    for s, sx in (("L", 1), ("R", -1)):
        bones["up" + s] = (Vector((feet[s].x, 0, 0.3 * H)), Vector((feet[s].x, -0.02, 0.15 * H)), "body")
        bones["lo" + s] = (bones["up" + s][1], Vector((feet[s].x, feet[s].y, 0.02)), "up" + s)
        bones["arm" + s] = (Vector((sx * 0.12 * H, 0.02, 0.56 * H)), Vector((sx * 0.25 * H, -0.02, 0.38 * H)), "body")
    # o cajado é a coisa mais afastada do lado direito
    staff = min(c.x for c in co if c.z < 0.2 * H)

    def weights(c):
        s = "L" if c.x > 0 else "R"
        if c.x < staff + 0.08 * H:
            return {"armR": 1.0}
        aw = 1.0 if seg_dist(c, bones["arm" + s][0], bones["arm" + s][1]) < 0.08 * H and abs(c.x) > 0.14 * H else 0.0
        head = smooth(0.58 * H, 0.64 * H, c.z)
        leg = 1.0 - smooth(0.12 * H, 0.24 * H, c.z)
        lo = 1.0 - smooth(0.1 * H, 0.15 * H, c.z)
        rest = 1 - aw
        return {"arm" + s: aw, "head": rest * head, "up" + s: rest * leg * (1 - lo),
                "lo" + s: rest * leg * lo, "body": rest * (1 - head) * (1 - leg)}

    return bones, weights


# Cada quadro: {osso: (rot X, rot Z)} em radianos no eixo do mundo, mais "_body": (dy, dz).
# rot X positiva: o que aponta para baixo vai para trás (+Y).
def wolf_pose(anim, t):
    s, c = math.sin(t * math.tau), math.cos(t * math.tau)
    if anim == "idle":
        return {"head": (0.05 * s, 0.06 * c), "tail": (0.04 * s, 0.14 * s)}, (0, 0.008 * s)
    if anim == "walk":  # trote: diagonais juntas
        p = {"head": (0.05 * math.sin(2 * t * math.tau), 0), "tail": (0.08 * c, 0.12 * s)}
        for k, ph in (("FL", 0), ("BR", 0), ("FR", 0.5), ("BL", 0.5)):
            a = (t + ph) * math.tau
            lift = max(0.0, math.cos(a))
            p["up" + k] = (0.45 * math.sin(a), 0)
            p["lo" + k] = ((0.7 if k[0] == "F" else -0.5) * lift, 0)
        return p, (0, 0.025 * abs(c))
    if anim == "run":  # galope: dianteiras juntas, depois as traseiras
        p = {"head": (-0.12 * s, 0), "tail": (-0.2 + 0.15 * s, 0.05 * c), "body": (0.13 * s, 0)}
        for k, ph in (("FL", 0), ("FR", 0.08), ("BL", 0.5), ("BR", 0.58)):
            a = (t + ph) * math.tau
            p["up" + k] = (0.8 * math.sin(a), 0)
            p["lo" + k] = ((1.1 if k[0] == "F" else -0.8) * max(0.0, math.cos(a)), 0)
        return p, (0, 0.09 * max(0.0, c))
    wind = {"head": (0.3, 0), "tail": (-0.35, 0), "upFL": (-0.35, 0), "upFR": (-0.35, 0), "loFL": (0.6, 0), "loFR": (0.6, 0),
            "upBL": (-0.35, 0), "upBR": (-0.35, 0), "loBL": (0.7, 0), "loBR": (0.7, 0)}
    if anim == "windup":
        k = smooth(0, 1, t)
        return {n: (v[0] * k, v[1] * k) for n, v in wind.items()}, (0.08 * k, -0.11 * k)
    k = math.sin(min(t * 1.6, 1.0) * math.pi)
    return {"head": (-0.35 * k, 0), "tail": (0.3 * k, 0), "upFL": (-0.8 * k, 0), "upFR": (-0.8 * k, 0),
            "upBL": (0.6 * k, 0), "upBR": (0.6 * k, 0), "body": (-0.1 * k, 0)}, (-0.35 * k, 0.12 * k)


def goblin_pose(anim, t):
    s, c = math.sin(t * math.tau), math.cos(t * math.tau)
    if anim == "idle":
        return {"head": (0.03 * s, 0.1 * c), "armL": (0.06 * s, 0), "armR": (-0.05 * s, 0), "body": (0.02 * s, 0)}, (0, 0.008 * s)
    if anim == "walk":
        p = {"body": (0.14, 0.08 * s), "head": (-0.08, -0.08 * s), "armL": (0.5 * s, 0), "armR": (-0.3 * s, 0)}
        for side, ph in (("L", 0), ("R", 0.5)):
            a = (t + ph) * math.tau
            p["up" + side] = (-0.55 * math.sin(a), 0)
            p["lo" + side] = (0.8 * max(0.0, math.cos(a)), 0)
        return p, (0, 0.03 * abs(c))
    if anim == "run":
        p = {"body": (0.3, 0.14 * s), "head": (-0.2, -0.12 * s), "armL": (0.9 * s, 0), "armR": (-0.5 * s, 0)}
        for side, ph in (("L", 0), ("R", 0.5)):
            a = (t + ph) * math.tau
            p["up" + side] = (-0.9 * math.sin(a), 0)
            p["lo" + side] = (1.3 * max(0.0, math.cos(a)), 0)
        return p, (0, 0.07 * abs(c))
    if anim == "windup":  # ergue a clava
        k = smooth(0, 1, t)
        return {"armR": (-1.35 * k, 0), "armL": (0.5 * k, 0), "body": (-0.18 * k, -0.3 * k),
                "head": (0.1 * k, 0.2 * k)}, (0.03 * k, -0.02 * k)
    k = smooth(0, 0.35, t)
    back = 1 - smooth(0.6, 1, t)
    return {"armR": ((-1.35 + 0.9 * k) * back, 0), "armL": ((0.5 - 0.9 * k) * back, 0),
            "body": ((-0.18 + 0.58 * k) * back, (-0.3 + 0.55 * k) * back),
            "upL": (-0.35 * k * back, 0), "loL": (0.3 * k * back, 0)}, (-0.1 * k * back, -0.05 * k * back)


def mage_pose(anim, t):
    s, c = math.sin(t * math.tau), math.cos(t * math.tau)
    if anim == "idle":
        return {"head": (0.04 * s, 0.1 * c), "armL": (0.07 * s, 0), "body": (0.02 * s, 0)}, (0, 0.02 * s)
    if anim == "walk":  # o manto esconde as pernas: passos curtos
        p = {"body": (0.1, 0.07 * s), "head": (-0.05, -0.07 * s), "armL": (0.3 * s, 0), "armR": (-0.1 * s, 0)}
        for side, ph in (("L", 0), ("R", 0.5)):
            a = (t + ph) * math.tau
            p["up" + side] = (-0.3 * math.sin(a), 0)
            p["lo" + side] = (0.4 * max(0.0, math.cos(a)), 0)
        return p, (0, 0.025 * abs(c))
    if anim == "run":  # plana inclinado, manto para trás
        p = {"body": (0.28, 0.08 * s), "head": (-0.2, -0.08 * s), "armL": (0.7, 0.15 * s), "armR": (0.25, 0)}
        for side, ph in (("L", 0), ("R", 0.5)):
            a = (t + ph) * math.tau
            p["up" + side] = (-0.45 * math.sin(a), 0)
            p["lo" + side] = (0.6 * max(0.0, math.cos(a)), 0)
        return p, (0, 0.04 * abs(c))
    if anim == "windup":  # ergue o cajado e a mão livre
        k = smooth(0, 1, t)
        return {"armR": (-0.7 * k, 0), "armL": (-1.0 * k, 0), "body": (-0.15 * k, 0), "head": (-0.15 * k, 0)}, (0.02 * k, 0.05 * k)
    k = smooth(0, 0.35, t)
    back = 1 - smooth(0.6, 1, t)
    return {"armR": ((-0.7 - 0.3 * k) * back, 0), "armL": ((-1.0 - 0.4 * k) * back, 0),
            "body": ((-0.15 + 0.4 * k) * back, 0), "head": (-0.15 * (1 - k), 0)}, (-0.08 * k * back, 0.05 * (1 - k) * back)


def brute_layout(co, H):
    """Troll e lobo mecânico: o esqueleto do goblin; a cauda fica presa ao tronco."""
    bones, base_w = goblin_layout(co, H)

    def weights(c):
        if c.y > 0.17 * H and c.z < 0.42 * H and abs(c.x) < 0.14 * H:
            return {"body": 1.0}
        return base_w(c)

    return bones, weights


def brute_pose(anim, t):
    """Passo e golpe do goblin, com menos amplitude: são pesados."""
    rots, (dy, dz) = goblin_pose(anim, t)
    # braços fundidos à roupa rasgam se girarem muito
    return {k: (v[0] * (0.4 if k.startswith("arm") else 0.7), v[1] * 0.7) for k, v in rots.items()}, (dy * 2.5, dz * 2.5)


LAYOUTS = {"troll": (brute_layout, brute_pose), "mecawolf": (brute_layout, brute_pose), "scorpion_fox": (fox_layout, wolf_pose), "skeleton_mage": (mage_layout, mage_pose), "wolf": (wolf_layout, wolf_pose), "goblin": (goblin_layout, goblin_pose)}
ANIMS = {"idle": 48, "walk": 18, "run": 12, "windup": 14, "attack": 14}


def add_elbows(co, H, bones, base_w):
    """Divide cada braço em braço e antebraço (para os golpes do Mixamo)."""
    for s in ("L", "R"):
        shoulder, hand, parent = bones["arm" + s]
        elbow = (shoulder + hand) / 2 + Vector((0, 0.03 * H, 0))
        bones["arm" + s] = (shoulder, elbow, parent)
        bones["fore" + s] = (elbow, hand, "arm" + s)
    full = {s: (bones["arm" + s][0], bones["fore" + s][1]) for s in ("L", "R")}

    def weights(c):
        w = base_w(c)
        # as mãos descem abaixo do pulso, ao lado das coxas: tudo que passa de fora das pernas
        if abs(c.x) > 0.215 * H and 0.18 * H < c.z < 0.55 * H and c.y < 0.08 * H:
            w = {"armL" if c.x > 0 else "armR": 1.0}
        for s, (a, b) in full.items():
            total = w.pop("arm" + s, 0.0)
            if total and abs(c.x) <= 0.215 * H and min(seg_dist(c, a, (a + b) / 2), seg_dist(c, (a + b) / 2, b)) > 0.11 * H:
                w["body"] = w.get("body", 0.0) + total
            elif total:
                t = smooth(0.4, 0.6, (c - a).dot(b - a) / (b - a).length_squared)
                w["arm" + s], w["fore" + s] = total * (1 - t), total * t
        return w

    return bones, weights


# nosso osso: (junta de origem, junta de destino) no Mixamo
AIM = {"upL": ("LeftUpLeg", "LeftLeg"), "loL": ("LeftLeg", "LeftFoot"), "upR": ("RightUpLeg", "RightLeg"),
       "loR": ("RightLeg", "RightFoot"), "armL": ("LeftArm", "LeftForeArm"), "foreL": ("LeftForeArm", "LeftHand"),
       "armR": ("RightArm", "RightForeArm"), "foreR": ("RightForeArm", "RightHand")}
COPY = {"body": "Spine2", "head": "Head"}
ORDER = ["body", "upL", "upR", "head", "armL", "foreL", "armR", "foreR"]
# quanto do giro do Mixamo cada osso copia (braço colado ao corpo rasga se girar tudo)
SHARE = {"body": 0.6, "head": 0.3, "armL": 0.9, "armR": 0.9, "foreL": 1.0, "foreR": 1.0}


def mixamo_attack(arm, fbx):
    """Troca windup/attack pelo golpe do Mixamo: até o braço armar é a preparação."""
    before = set(bpy.data.objects)
    actions = set(bpy.data.actions)
    bpy.ops.import_scene.fbx(filepath=fbx)
    new = [o for o in bpy.data.objects if o not in before]
    src = next(o for o in new if o.type == "ARMATURE")
    f0, f1 = (int(v) for v in src.animation_data.action.frame_range)
    scene = bpy.context.scene
    world = src.matrix_world
    joint = lambda n: world @ src.pose.bones["mixamorig:" + n].head
    rot = lambda m: (world.to_3x3() @ m.to_3x3()).to_quaternion()
    ratio = arm.data.bones["body"].head_local.z / (world @ src.data.bones["mixamorig:Hips"].head_local).z
    frames, reach = [], []
    for f in range(f0, f1 + 1):
        scene.frame_set(f)
        aims = {b: (joint(j[1]) - joint(j[0])).normalized() for b, j in AIM.items()}
        turns = {b: rot(src.pose.bones["mixamorig:" + n].matrix) @ rot(src.data.bones["mixamorig:" + n].matrix_local).inverted()
                 for b, n in COPY.items()}
        dz = (joint("Hips").z - (world @ src.data.bones["mixamorig:Hips"].head_local).z) * ratio
        frames.append((aims, turns, dz))
        reach.append([(joint(h) - joint("Hips")).y for h in ("LeftHand", "RightHand")])  # a frente é -Y
    hand = min((0, 1), key=lambda h: min(r[h] for r in reach))  # a mão que soca
    hit = min(range(len(reach)), key=lambda f: reach[f][hand])
    cock = max(3, max(range(hit + 1), key=lambda f: reach[f][hand]))
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    for a in [a for a in bpy.data.actions if a not in actions]:
        bpy.data.actions.remove(a)

    for name, part in (("windup", frames[:cock + 1]), ("attack", frames[cock:])):
        track = arm.animation_data.nla_tracks[name]
        old = track.strips[0].action
        arm.animation_data.nla_tracks.remove(track)
        bpy.data.actions.remove(old)
        action = bpy.data.actions.new(name)
        arm.animation_data.action = action
        for i, (aims, turns, dz) in enumerate(part):
            for pb in arm.pose.bones:
                pb.matrix_basis.identity()
            for bone in ORDER:
                bpy.context.view_layer.update()
                pb = arm.pose.bones[bone]
                rest = pb.bone.matrix_local
                if bone.startswith("up"):
                    q = Quaternion()  # patas firmes no chão, o tronco gira por cima
                else:
                    q = turns[bone] if bone in turns else (pb.bone.tail_local - pb.bone.head_local).rotation_difference(aims[bone])
                    q = Quaternion().slerp(q, SHARE[bone])
                if bone == "body":
                    pb.location = rest.to_3x3().inverted() @ Vector((0, 0, dz * 0.25))
                    pb.keyframe_insert("location", frame=i)
                    bpy.context.view_layer.update()
                pb.matrix = Matrix.LocRotScale(pb.matrix.translation.copy(), q @ rest.to_quaternion(), None)
                pb.keyframe_insert("rotation_quaternion", frame=i)
        track = arm.animation_data.nla_tracks.new()
        track.name = name
        track.strips.new(name, 0, action).name = name
        arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.matrix_basis.identity()
    print("MIXAMO", len(frames), "quadros, armar", cock, "impacto", hit)


def heat_weights(obj, arm, co, H):
    """Pesos automáticos do Blender, numa cópia remalhada (a original tem furos e
    o cálculo falha nela), passados de volta pelo ponto mais próximo."""
    proxy = obj.copy()
    proxy.data = obj.data.copy()
    bpy.context.scene.collection.objects.link(proxy)
    bpy.ops.object.select_all(action="DESELECT")
    proxy.select_set(True)
    bpy.context.view_layer.objects.active = proxy
    proxy.data.remesh_voxel_size = 0.012 * H
    bpy.ops.object.voxel_remesh()
    proxy.vertex_groups.clear()
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    names = [g.name for g in proxy.vertex_groups]
    pw = [{names[g.group]: g.weight for g in v.groups if g.weight > 0.001} for v in proxy.data.vertices]
    tree = KDTree(len(proxy.data.vertices))
    for i, v in enumerate(proxy.data.vertices):
        tree.insert(v.co, i)
    tree.balance()
    empty = sum(1 for w in pw if not w)
    ws = []
    for c in co:
        acc = {}
        for _, i, d in tree.find_n(c, 4):
            for k, v in pw[i].items():
                acc[k] = acc.get(k, 0.0) + v / (d + 1e-4)
        # a cauda não tem osso: vai com o tronco
        if not acc or (c.y > 0.17 * H and c.z < 0.42 * H and abs(c.x) < 0.14 * H):
            acc = {"body": 1.0}
        total = sum(acc.values())
        ws.append({k: v / total for k, v in acc.items()})
    print("HEAT sem peso:", empty, "de", len(pw))
    bpy.data.objects.remove(proxy, do_unlink=True)
    return ws


def rig(obj, mob):
    layout, pose = LAYOUTS[mob]
    me = obj.data
    co = [v.co.copy() for v in me.vertices]
    H = max(c.z for c in co)
    bones, weights = layout(co, H)
    if mob == "mecawolf":
        bones, weights = add_elbows(co, H, bones, weights)

    arm = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (head, tail, parent) in bones.items():
        b = arm.data.edit_bones.new(name)
        b.head, b.tail = head, tail
        if parent:
            b.parent = arm.data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")

    groups = {n: obj.vertex_groups.new(name=n) for n in bones}
    ws = []
    for c in co:
        w = {k: v for k, v in weights(c).items() if v > 0.001}
        total = sum(w.values())
        ws.append({k: v / total for k, v in w.items()})
    if mob == "mecawolf":
        ws = heat_weights(obj, arm, co, H)
    near = [[] for _ in co]
    part = [0] * len(co)  # 1 = braço, 2 = perna
    if mob == "mecawolf":
        for i, w in enumerate(ws):
            if sum(v for k, v in w.items() if k[:3] in ("arm", "for")) > 0.6:
                part[i] = 1
            elif sum(v for k, v in w.items() if k[:2] in ("up", "lo")) > 0.5:
                part[i] = 2
        # descola a mão da coxa: a escultura veio com as duas fundidas
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.verts.ensure_lookup_table()
        fused = [f for f in bm.faces if {1, 2} <= {part[v.index] for v in f.verts}]
        bmesh.ops.delete(bm, geom=fused, context="FACES_ONLY")
        bm.to_mesh(me)
        bm.free()
        print("DESCOLADAS", len(fused), "faces")
    for e in me.edges:
        a, b = e.vertices
        if {part[a], part[b]} == {1, 2}:
            continue
        near[a].append(b)
        near[b].append(a)
    for _ in range(8):  # alisa as emendas para a pele não rasgar em leque
        out = []
        for i, ns in enumerate(near):
            acc = {k: v * 0.4 for k, v in ws[i].items()}
            for n in ns:
                for k, v in ws[n].items():
                    acc[k] = acc.get(k, 0.0) + v * 0.6 / len(ns)
            out.append(acc)
        ws = out
    for i, w in enumerate(ws):
        top = sorted(w.items(), key=lambda kv: -kv[1])[:4]
        total = sum(v for _, v in top)
        for k, v in top:
            groups[k].add([i], v / total, "REPLACE")
    obj.parent = arm
    obj.modifiers.new("Armature", "ARMATURE").object = arm

    arm.animation_data_create()
    bpy.context.scene.render.fps = FPS
    for anim, frames in ANIMS.items():
        action = bpy.data.actions.new(anim)
        arm.animation_data.action = action
        for f in range(frames + 1):
            rots, (dy, dz) = pose(anim, f / frames)
            for pb in arm.pose.bones:
                rest = pb.bone.matrix_local.to_3x3()
                rx, rz = rots.get(pb.name, (0.0, 0.0))
                world = Matrix.Rotation(rz, 3, "Z") @ Matrix.Rotation(rx, 3, "X")
                pb.rotation_mode = "QUATERNION"
                pb.rotation_quaternion = (rest.inverted() @ world @ rest).to_quaternion()
                pb.keyframe_insert("rotation_quaternion", frame=f)
                if pb.name == "body":
                    pb.location = rest.inverted() @ Vector((0, dy, dz))
                    pb.keyframe_insert("location", frame=f)
        track = arm.animation_data.nla_tracks.new()
        track.name = anim
        track.strips.new(anim, 0, action).name = anim
        arm.animation_data.action = None
    fbx = os.path.join("docs/art/mobs_3d/mixamo", mob + "_attack.fbx")
    if "foreL" in bones and os.path.exists(fbx):
        mixamo_attack(arm, os.path.abspath(fbx))
    return arm


def preview_anim(obj, arm, mob, path):
    """Uma foto de lado (3/4) no meio de cada animação."""
    scene = bpy.context.scene
    cam = scene.camera
    d = Vector((1, -0.6, 0.3)).normalized()
    cam.location = Vector((0, 0, obj.dimensions.z / 2)) + d * 20
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    cam.data.ortho_scale = max(obj.dimensions) * 1.6
    for i, (anim, t) in enumerate((("walk", 0.0), ("windup", 1.0), ("attack", 0.3), ("attack", 0.55))):
        for tr in arm.animation_data.nla_tracks:
            tr.mute = tr.name != anim
        scene.frame_set(int(t * arm.animation_data.nla_tracks[anim].strips[0].frame_end))
        scene.render.filepath = path + f"{mob}_anim{i}.png"
        bpy.ops.render.render(write_still=True)
    for tr in arm.animation_data.nla_tracks:
        tr.mute = False
    scene.frame_set(0)

"""Passa animações do Mixamo (FBX "With Skin", boneco X Bot) para o HB_Rig.

Braços e pernas: cada osso do herói é apontado na mesma direção do osso equivalente do
Mixamo (hb.aim: não depende da pose de descanso, então T-pose x pose do Hunyuan não
importa). Quadril, coluna, pescoço, cabeça e pés: copia o quanto o osso girou desde o
descanso (os dois descansam em pé), senão a inclinação natural dos nossos ossos vira
cabeça baixa e tronco curvado. O quadril também copia a altura. Dedos ficam como estão.
"""
import os

import bpy
from mathutils import Matrix, Quaternion, Vector

# osso do herói: (junta de origem, junta de destino) no Mixamo
SIDES = {"l": "Left", "r": "Right"}
# (osso do herói, osso do Mixamo) copiados por rotação relativa ao descanso
CHAIN = [("spine", "Spine"), ("chest", "Spine2"), ("neck", "Neck"), ("head", "Head")]
LIMBS = [("shoulder", "Shoulder", "Arm"), ("upperarm", "Arm", "ForeArm"), ("lowerarm", "ForeArm", "Hand"),
         ("wrist", "Hand", "HandMiddle1"), ("hand", "Hand", "HandMiddle1"),
         ("upperleg", "UpLeg", "Leg"), ("lowerleg", "Leg", "Foot")]
FEET = [("foot", "Foot"), ("toes", "ToeBase")]


def _pairs():
    out = []
    for s, S in SIDES.items():
        out += [(f"{a}.{s}", S + b, S + c) for a, b, c in LIMBS]
    return out


def finger_axis(rig, side):
    """Para onde os dedos da MALHA apontam no descanso (do punho ao meio dos dedos)."""
    body = bpy.data.objects["Body"]
    names = [g.name for g in body.vertex_groups]
    total, count = Vector(), 0
    for v in body.data.vertices:
        w = sum(g.weight for g in v.groups
                if names[g.group].endswith("." + side) and names[g.group].split(".")[0] in ("index", "middle", "ring", "pinky"))
        if w > 0.5:
            total += v.co
            count += 1
    return (total / count - rig.data.bones["hand." + side].head_local).normalized()


def straight_wrist(hb, rig, side, axis):
    """Os ossos da mão não seguem os dedos esculpidos: alinha pela malha, não pelo osso."""
    for name in ("wrist." + side, "hand." + side):
        if name in rig.pose.bones:
            rig.pose.bones[name].matrix_basis.identity()
    hb.upd()
    pb = rig.pose.bones["hand." + side]
    forearm = (pb.matrix.translation - rig.pose.bones["lowerarm." + side].matrix.translation).normalized()
    now = (pb.matrix.to_quaternion() @ pb.bone.matrix_local.to_quaternion().inverted()) @ axis
    q = now.rotation_difference(forearm) @ pb.matrix.to_quaternion()
    pb.matrix = Matrix.LocRotScale(pb.matrix.translation.copy(), q, None)
    hb.upd()


def retarget(hb, rig, fbx_path, action_name, frames=None, plant=False, travel=False, open_hands=False, sample_step=1,
             names=None, clip=None, rod=None):
    """frames = (início, fim) para usar só um trecho do FBX. travel: o quadril anda como no
    clipe (tombos); sem isso ele só sobe e desce.
    names/clip: outro esqueleto em GLB (osso do Mixamo -> osso dele) e o nome do clipe.
    rod(src): direção da ferramenta na mão; vai gravada no eixo Y do handslot.r."""
    before = set(bpy.data.objects)
    old_actions = set(bpy.data.actions)
    if names:
        bpy.ops.import_scene.gltf(filepath=fbx_path, bone_heuristic="BLENDER")
    else:
        bpy.ops.import_scene.fbx(filepath=fbx_path)
    new = [o for o in bpy.data.objects if o not in before]
    src = next(o for o in new if o.type == "ARMATURE")
    for obj in new:
        if obj.type == "MESH":
            obj.hide_viewport = True
    if clip:
        src.animation_data_create()
        for track in list(src.animation_data.nla_tracks):
            src.animation_data.nla_tracks.remove(track)
        src.animation_data.action = next(a for a in bpy.data.actions if a not in old_actions and a.name.startswith(clip))
    key = (lambda n: names[n]) if names else (lambda n: "mixamorig:" + n)
    has = lambda n: not names or n in names
    sact = src.animation_data.action
    f0, f1 = frames or (int(x) for x in sact.frame_range)
    sc = bpy.context.scene

    def joint(name):
        return src.matrix_world @ src.pose.bones[key(name)].head

    sc.frame_set(f0)
    src_hip0 = src.matrix_world @ src.data.bones[key("Hips")].head_local
    ratio = rig.data.bones["hips"].head_local.z / src_hip0.z
    def delta(name):
        """Rotação (no mundo) do osso do Mixamo desde o descanso."""
        wm = src.matrix_world.to_3x3()
        now = (wm @ src.pose.bones[key(name)].matrix.to_3x3()).to_quaternion()
        rest = (wm @ src.data.bones[key(name)].matrix_local.to_3x3()).to_quaternion()
        return now @ rest.inverted()

    def copy_rot(bone, name):
        pb = rig.pose.bones[bone]
        q = delta(name) @ rig.data.bones[bone].matrix_local.to_quaternion()
        pb.matrix = Matrix.LocRotScale(pb.matrix.translation.copy(), q, None)
        hb.upd()

    rig.animation_data_create()
    rig.animation_data.action = None
    if action_name in bpy.data.actions:
        bpy.data.actions.remove(bpy.data.actions[action_name])
    pairs = [p for p in _pairs() if p[0] in rig.pose.bones and has(p[1]) and has(p[2])]
    fingers = {s_: finger_axis(rig, s_) for s_ in SIDES}
    lift0 = -1e9      # ponto mais alto da respiração no trecho
    if plant:
        for f in range(f0, f1 + 1):
            sc.frame_set(f)
            lift0 = max(lift0, ((joint("Hips") - src_hip0) * ratio).z)
    for f in sorted(set(range(f0, f1 + 1, sample_step)) | {f1}):
        sc.frame_set(f)
        hb.reset_pose(rig)
        copy_rot("hips", "Hips")
        lift = (joint("Hips") - src_hip0) * ratio
        # no lugar: quem anda é o jogo (o combo do Mixamo avança mais de 1 m)
        hb.move(rig, "hips", lift.copy() if travel else Vector((0.0, 0.0, lift.z)))
        for bone, name in CHAIN:
            if has(name):
                copy_rot(bone, name)
        for bone, a, b in pairs:
            hb.aim(rig, bone, joint(b) - joint(a))
        for s_, S in SIDES.items():
            for bone, name in FEET:
                if has(S + name):
                    copy_rot(f"{bone}.{s_}", S + name)
        if plant:
            # parado: os pés ficam fixos (só o quadril e o tronco respiram)
            flat = Quaternion()
            feet = {}
            # Pés quase embaixo do quadril e joelho quase reto: a escultura descansa com os
            # tornozelos 11 cm atrás do quadril, e parado assim o joelho dobrava 35 graus.
            hip0, knee0, ankle0 = (rig.data.bones[f"{n}.l"].head_local for n in ("upperleg", "lowerleg", "foot"))
            reach = ((knee0 - hip0).length + (ankle0 - knee0).length) * 0.9992
            foot_x, foot_y = 0.145, 0.025
            tall = (reach * reach - (foot_x - hip0.x) ** 2 - (foot_y - hip0.y) ** 2) ** 0.5
            breath = max(-0.012, min(0.0, lift.z - lift0)) * 0.3    # respiração leve, sem dobrar o joelho
            now = rig.pose.bones["hips"].matrix.translation.z - rig.data.bones["hips"].head_local.z
            hb.move(rig, "hips", Vector((0.0, 0.0, ankle0.z + tall + breath - hip0.z - now)))
            for s_, sg in (("l", 1), ("r", -1)):
                feet[s_] = (Vector((sg * foot_x, foot_y, ankle0.z)), flat, flat)
            # o quadril inclina ao respirar: sobe até a perna mais dobrada ficar reta
            need = []
            for s_, sg in (("l", 1), ("r", -1)):
                joint_ = rig.pose.bones[f"upperleg.{s_}"].matrix.translation
                flat2 = (sg * foot_x - joint_.x) ** 2 + (foot_y - joint_.y) ** 2
                need.append(ankle0.z + (reach * reach - flat2) ** 0.5 + breath - joint_.z)
            hb.move(rig, "hips", Vector((0.0, 0.0, max(need))))
            hb.solve_legs(rig, feet)
        if frames is None and not travel and not open_hands:
            for s_ in SIDES:
                straight_wrist(hb, rig, s_, fingers[s_])
        hb.curl(rig, "r", 0.0 if open_hands else 0.9, 0.0 if open_hands else 0.7)
        hb.curl(rig, "l", 0.0 if open_hands else 0.6, 0.0 if open_hands else 0.4)
        if rod:
            slot = rig.pose.bones["handslot.r"]
            q = Vector((0, 1, 0)).rotation_difference(rod(src).normalized())
            slot.matrix = Matrix.LocRotScale(slot.matrix.translation.copy(), q, None)
            hb.upd()
        hb.key_all(rig, f - f0 + 1)
    act = rig.animation_data.action
    act.name = action_name
    act.use_fake_user = True
    act.frame_range = (1, f1 - f0 + 1)
    act.use_frame_range = True
    rig.animation_data.action = None
    hb.reset_pose(rig)
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    for a in [a for a in bpy.data.actions if a not in old_actions and a != act]:
        bpy.data.actions.remove(a)        # senão a animação crua do Mixamo vai no GLB
    print("HY_MIXAMO", action_name, os.path.basename(fbx_path), f1 - f0 + 1, "quadros", flush=True)

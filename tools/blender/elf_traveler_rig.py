"""Rig e animações Mixamo (Idle + Walk) para o NPC Elfo Viajante (Tripo3D).

Importa o FBX do Tripo (com texturas PBR embutidas), ajusta escala/centro para
altura humanoide do jogo (~1.82 m), alinha um esqueleto derivado do HB_Rig aos
membros do elfo, fixa mochila/pergaminhos/lanterna rigidamente no osso `chest`
para não deformar, retargeta Breathing_Idle.fbx e Walking.fbx do Mixamo e exporta
assets/npcs/models/elf_traveler.glb + imagens de conferência.

Uso:
    blender -b -P tools/blender/elf_traveler_rig.py
"""
import glob
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "hunyuan"))

import build_humanoid_base as hb  # noqa: E402

SRC_DIR = os.path.join(PROJECT, "tools", "blender", "source", "elf_traveler")
HERO_BLEND = os.path.join(PROJECT, "tools", "blender", "source", "SK_Hero_Tripo.blend")
MIXAMO_DIR = os.path.join(PROJECT, "docs", "art", "hero_creator", "mixamo")
OUT_GLB = os.path.join(PROJECT, "assets", "npcs", "models", "elf_traveler.glb")
OUT_DOC = os.path.join(PROJECT, "docs", "art", "npcs", "elf_traveler")
TARGET_HEIGHT = 1.82

SIDES = {"l": "Left", "r": "Right"}
CHAIN = [("spine", "Spine"), ("chest", "Spine2"), ("neck", "Neck"), ("head", "Head")]
LIMBS = [
    ("shoulder", "Shoulder", "Arm"),
    ("upperarm", "Arm", "ForeArm"),
    ("lowerarm", "ForeArm", "Hand"),
    ("upperleg", "UpLeg", "Leg"),
    ("lowerleg", "Leg", "Foot"),
]
FEET = [("foot", "Foot"), ("toes", "ToeBase")]


def log(*a):
    print("ELF_RIG", *a, flush=True)


def load_elf():
    fbx = glob.glob(os.path.join(SRC_DIR, "*.fbx"))[0]
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=fbx)
    new = [o for o in bpy.data.objects if o not in before]
    ob = next(o for o in new if o.type == "MESH")
    for o in new:
        if o is not ob:
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    ob.name = "ElfTraveler"
    ob.data.name = "ElfTraveler"

    # Centraliza X pelos pés/pernas e Y pelo tronco (sem a mochila atrás), pés em Z=0
    vs = [v.co.copy() for v in ob.data.vertices]
    z0, z1 = min(v.z for v in vs), max(v.z for v in vs)
    scale = TARGET_HEIGHT / max(z1 - z0, 1e-5)
    body_pts = [v for v in vs if v.z < z0 + 0.35 * (z1 - z0)]
    cx = (min(v.x for v in body_pts) + max(v.x for v in body_pts)) * 0.5
    cy = (min(v.y for v in body_pts) + max(v.y for v in body_pts)) * 0.5
    for v in ob.data.vertices:
        v.co = Vector(((v.co.x - cx) * scale, (v.co.y - cy) * scale, (v.co.z - z0) * scale))
    ob.data.update()
    for p in ob.data.polygons:
        p.use_smooth = True

    # Garante texturas embutidas (pack) para o GLB sair autocontido
    for img in bpy.data.images:
        if img.filepath and not img.packed_file:
            try:
                img.pack()
            except RuntimeError:
                pass
    log("elfo carregado:", len(ob.data.vertices), "verts,", len(ob.data.polygons), "faces, escala", round(scale, 3))
    return ob


def align_rig_to_elf(rig, ob):
    """Ajusta o HB_Rig às proporções do Elfo (braços mais baixos, pernas retas, cabeça/tronco)."""
    vs = [v.co.copy() for v in ob.data.vertices]

    def slice_x_y(z_val, side=0, y_max=0.14, h=0.04):
        pts = [v for v in vs if abs(v.z - z_val) < h and v.y < y_max and (side == 0 or v.x * side > 0.01)]
        if not pts:
            return 0.0, 0.0
        return (min(v.x for v in pts) + max(v.x for v in pts)) * 0.5, (min(v.y for v in pts) + max(v.y for v in pts)) * 0.5

    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = rig.data.edit_bones

    # Remove dedos individuais (a mão do elfo tem malha simples de luva)
    for b in list(eb):
        if any(b.name.startswith(p) for p in ("thumb", "index", "middle", "ring", "pinky", "handslot")):
            eb.remove(b)

    # Coluna e cabeça
    hips_z = 0.90
    spine_z = 1.06
    chest_z = 1.24
    neck_z = 1.44
    head_z = 1.54
    top_z = 1.80
    eb["hips"].head = Vector((0, 0.0, hips_z))
    eb["hips"].tail = Vector((0, 0.0, spine_z))
    eb["spine"].head = Vector((0, 0.0, spine_z))
    eb["spine"].tail = Vector((0, 0.0, chest_z))
    eb["chest"].head = Vector((0, 0.0, chest_z))
    eb["chest"].tail = Vector((0, 0.0, neck_z))
    eb["neck"].head = Vector((0, 0.0, neck_z))
    eb["neck"].tail = Vector((0, 0.0, head_z))
    eb["head"].head = Vector((0, 0.0, head_z))
    eb["head"].tail = Vector((0, 0.0, top_z))

    # Braços (pose relaxada quase vertical com leve abertura em A do modelo Tripo)
    for s, sign in (("l", 1), ("r", -1)):
        sh_x, sh_y = sign * 0.14, 0.0
        ua_x, ua_y = sign * 0.25, 0.0
        la_x, la_y = sign * 0.32, 0.01
        ha_x, ha_y = sign * 0.36, -0.01
        tip_x, tip_y = sign * 0.37, -0.02

        eb[f"shoulder.{s}"].head = Vector((sh_x, sh_y, 1.36))
        eb[f"shoulder.{s}"].tail = Vector((ua_x, ua_y, 1.34))
        eb[f"upperarm.{s}"].head = Vector((ua_x, ua_y, 1.34))
        eb[f"upperarm.{s}"].tail = Vector((la_x, la_y, 1.06))
        eb[f"lowerarm.{s}"].head = Vector((la_x, la_y, 1.06))
        eb[f"lowerarm.{s}"].tail = Vector((ha_x, ha_y, 0.80))
        if f"wrist.{s}" in eb:
            eb[f"wrist.{s}"].head = Vector((ha_x, ha_y, 0.80))
            eb[f"wrist.{s}"].tail = Vector((ha_x, ha_y, 0.76))
        eb[f"hand.{s}"].head = Vector((ha_x, ha_y, 0.78))
        eb[f"hand.{s}"].tail = Vector((tip_x, tip_y, 0.66))

        # Pernas
        lx, ly = slice_x_y(0.45, side=sign, y_max=0.14)
        fx, fy = slice_x_y(0.08, side=sign, y_max=0.14)
        if abs(lx) < 0.05:
            lx = sign * 0.14
        if abs(fx) < 0.05:
            fx = sign * 0.16
        eb[f"upperleg.{s}"].head = Vector((sign * 0.13, 0.0, hips_z - 0.04))
        eb[f"upperleg.{s}"].tail = Vector((lx, ly, 0.48))
        eb[f"lowerleg.{s}"].head = Vector((lx, ly, 0.48))
        eb[f"lowerleg.{s}"].tail = Vector((fx, fy + 0.03, 0.11))
        eb[f"foot.{s}"].head = Vector((fx, fy + 0.03, 0.11))
        eb[f"foot.{s}"].tail = Vector((fx, fy - 0.09, 0.035))
        eb[f"toes.{s}"].head = Vector((fx, fy - 0.09, 0.035))
        eb[f"toes.{s}"].tail = Vector((fx, fy - 0.17, 0.025))

    bpy.ops.object.mode_set(mode="OBJECT")
    rig.data.update_tag()
    bpy.context.view_layer.update()
    log("esqueleto alinhado:", len(rig.data.bones), "ossos")


def dist_to_segment(p, a, b):
    ab = b - a
    L2 = ab.length_squared
    if L2 < 1e-8:
        return (p - a).length
    t = max(0.0, min(1.0, (p - a).dot(ab) / L2))
    return (p - (a + ab * t)).length


def assign_weights(rig, ob):
    """Pesos suaves por região:
    - Mochila, pergaminhos, ervas e lanterna (atrás do tronco ou pendurados no alto): 100% `chest`
      para nunca dobrar como borracha quando o elfo mexe os braços ou a cabeça.
    - Cabeça, tronco/saia, braços e pernas: pesos suaves por segmento de osso + suavização topológica."""
    me = ob.data
    ob.vertex_groups.clear()
    deform = [b for b in rig.data.bones if b.use_deform and b.name != "root"]
    groups = {b.name: ob.vertex_groups.new(name=b.name) for b in deform}
    segs = {b.name: (b.head_local.copy(), b.tail_local.copy()) for b in deform}

    torso_bones = ["hips", "spine", "chest", "neck", "head"]
    arm_l = ["shoulder.l", "upperarm.l", "lowerarm.l", "hand.l"]
    arm_r = ["shoulder.r", "upperarm.r", "lowerarm.r", "hand.r"]
    leg_l = ["hips", "upperleg.l", "lowerleg.l", "foot.l", "toes.l"]
    leg_r = ["hips", "upperleg.r", "lowerleg.r", "foot.r", "toes.r"]

    # Detecta vértices da mochila/pergaminhos/lanterna
    pack_count = 0
    weights_per_v = []
    for v in me.vertices:
        p = v.co
        # Mochila atrás do tronco (y > 0.13 e z > 0.72) OU pergaminhos/lanterna nos ombros/alto (z > 1.24 e |x| > 0.22 e y > -0.02)
        is_pack = (p.y > 0.135 and p.z > 0.72) or (p.z > 1.38 and abs(p.x) > 0.21) or (p.z > 1.15 and p.x < -0.32 and p.y > -0.02)
        if is_pack:
            weights_per_v.append({"chest": 1.0})
            pack_count += 1
            continue

        # Classifica região para evitar que o braço grude na túnica/bolsa do cinto ou uma perna na outra
        arm_x_cut = 0.295 if p.z < 1.00 else 0.245
        if p.z >= 1.46 and abs(p.x) < 0.21 and p.y < 0.14:
            cand = ["neck", "head"]
        elif p.z >= 0.62 and abs(p.x) > arm_x_cut and p.z < 1.42:
            cand = (arm_l if p.x > 0 else arm_r) + ["chest"]
        elif p.z < 0.86:
            cand = (leg_l if p.x >= 0 else leg_r)
        elif p.z > 1.12:
            cand = torso_bones + (arm_l if p.x > 0.14 else arm_r if p.x < -0.14 else [])
        else:
            cand = torso_bones

        cand = [b for b in cand if b in segs]
        scores = {}
        for bn in cand:
            a, b = segs[bn]
            d = dist_to_segment(p, a, b)
            # Falloff agudo para articulações limpas
            scores[bn] = 1.0 / ((d + 0.025) ** 4.0)
        tot = sum(scores.values()) or 1.0
        top = sorted(((k, w / tot) for k, w in scores.items()), key=lambda kv: -kv[1])[:4]
        s2 = sum(w for _, w in top) or 1.0
        weights_per_v.append({k: w / s2 for k, w in top})

    # 2 passes leves de suavização de pesos apenas fora da mochila (evita vincos duros nas dobras)
    adj = [[] for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        adj[a].append(b)
        adj[b].append(a)
    for _ in range(2):
        nxt = []
        for i, wd in enumerate(weights_per_v):
            if wd.get("chest", 0.0) == 1.0 and len(wd) == 1:
                nxt.append(wd)
                continue
            acc = {}
            for k, w in wd.items():
                acc[k] = acc.get(k, 0.0) + w * 2.0
            for j in adj[i]:
                for k, w in weights_per_v[j].items():
                    acc[k] = acc.get(k, 0.0) + w * 0.4
            top = sorted(acc.items(), key=lambda kv: -kv[1])[:4]
            tot = sum(w for _, w in top) or 1.0
            nxt.append({k: w / tot for k, w in top})
        weights_per_v = nxt

    for i, wd in enumerate(weights_per_v):
        for bn, w in wd.items():
            if w > 0.005:
                groups[bn].add([i], w, "REPLACE")

    ob.parent = rig
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    log("pesos atribuídos; vértices rígidos na mochila/lanterna:", pack_count)


def retarget_mixamo_npc(rig, fbx_path, action_name, plant=False):
    """Retargeta um FBX Mixamo (Idle ou Walk) para o rig do Elfo Viajante."""
    before = set(bpy.data.objects)
    old_actions = set(bpy.data.actions)
    bpy.ops.import_scene.fbx(filepath=fbx_path)
    new = [o for o in bpy.data.objects if o not in before]
    src = next(o for o in new if o.type == "ARMATURE")
    sact = src.animation_data.action
    f0, f1 = (int(x) for x in sact.frame_range)
    sc = bpy.context.scene

    def joint(name):
        return src.matrix_world @ src.pose.bones["mixamorig:" + name].head

    sc.frame_set(f0)
    src_hip0 = src.matrix_world @ src.data.bones["mixamorig:Hips"].head_local
    ratio = rig.data.bones["hips"].head_local.z / max(src_hip0.z, 1e-5)

    def delta(name):
        wm = src.matrix_world.to_3x3()
        now = (wm @ src.pose.bones["mixamorig:" + name].matrix.to_3x3()).to_quaternion()
        rest = (wm @ src.data.bones["mixamorig:" + name].matrix_local.to_3x3()).to_quaternion()
        return now @ rest.inverted()

    def copy_rot(bone, name, damp=1.0):
        if bone not in rig.pose.bones:
            return
        pb = rig.pose.bones[bone]
        d = Quaternion().slerp(delta(name), damp)
        q = d @ rig.data.bones[bone].matrix_local.to_quaternion()
        pb.matrix = Matrix.LocRotScale(pb.matrix.translation.copy(), q, None)
        hb.upd()

    pairs = []
    for s, S in SIDES.items():
        for a, b, c in LIMBS:
            if f"{a}.{s}" in rig.pose.bones:
                pairs.append((f"{a}.{s}", S + b, S + c))

    rig.animation_data_create()
    rig.animation_data.action = None
    if action_name in bpy.data.actions:
        bpy.data.actions.remove(bpy.data.actions[action_name])

    for f in range(f0, f1 + 1):
        sc.frame_set(f)
        hb.reset_pose(rig)
        copy_rot("hips", "Hips", 0.7 if plant else 0.85)
        lift = (joint("Hips") - src_hip0) * ratio
        hb.move(rig, "hips", Vector((0.0, 0.0, lift.z * (0.35 if plant else 0.75))))
        for bone, name in CHAIN:
            copy_rot(bone, name, 0.65 if plant else 0.8)
        for bone, a, b in pairs:
            if plant and ("leg" in bone):
                continue
            hb.aim(rig, bone, joint(b) - joint(a))
        for s, S in SIDES.items():
            for bone, name in FEET:
                if plant:
                    continue
                copy_rot(f"{bone}.{s}", S + name, 0.75)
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
        bpy.data.actions.remove(a)
    log("Mixamo retargetado:", action_name, f1 - f0 + 1, "quadros")


def render_check(rig, ob):
    os.makedirs(OUT_DOC, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 512, 640
    sc.world = bpy.data.worlds.new("ElfWorld")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.45, 0.45, 0.48, 1.0)
    sc.world.node_tree.nodes["Background"].inputs[1].default_value = 1.2
    sun = bpy.data.objects.new("ElfSun", bpy.data.lights.new("ElfSun", "SUN"))
    sun.data.energy = 2.0
    sun.rotation_euler = (math.radians(45), 0, math.radians(-30))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("ElfCam", bpy.data.cameras.new("ElfCam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 2.25
    sc.collection.objects.link(cam)
    sc.camera = cam
    target = Vector((0, 0, 0.92))

    def shoot(tag, ang):
        a = math.radians(ang)
        cam.location = target + Vector((math.sin(a) * 5, -math.cos(a) * 5, 0.35))
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(OUT_DOC, f"elf_{tag}.png")
        bpy.ops.render.render(write_still=True)

    for act_name, frame, ang, tag in (
        ("Idle", 15, 0, "idle_frente"),
        ("Idle", 15, 40, "idle_34"),
        ("Walk", 8, 55, "walk_passo"),
    ):
        act = bpy.data.actions.get(act_name)
        if act:
            rig.animation_data.action = act
            try:
                rig.animation_data.action_slot = act.slots[0]
            except (AttributeError, IndexError):
                pass
            sc.frame_set(frame)
        shoot(tag, ang)
    rig.animation_data.action = None
    hb.reset_pose(rig)


def main():
    bpy.ops.wm.open_mainfile(filepath=HERO_BLEND)
    rig = bpy.data.objects["HB_Rig"]
    rig.animation_data_clear()
    hb.reset_pose(rig)
    # Remove tudo menos o esqueleto HB_Rig
    for o in list(bpy.data.objects):
        if o is not rig:
            bpy.data.objects.remove(o, do_unlink=True)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)

    ob = load_elf()
    align_rig_to_elf(rig, ob)
    assign_weights(rig, ob)

    retarget_mixamo_npc(rig, os.path.join(MIXAMO_DIR, "Breathing_Idle.fbx"), "Idle", plant=True)
    retarget_mixamo_npc(rig, os.path.join(MIXAMO_DIR, "Walking.fbx"), "Walk", plant=False)

    # Coloca as duas ações em trilhas NLA para o exportador glTF exportar ambas no GLB
    rig.animation_data_create()
    rig.animation_data.action = None
    for act_name in ("Idle", "Walk"):
        act = bpy.data.actions[act_name]
        tr = rig.animation_data.nla_tracks.new()
        tr.name = act_name
        st = tr.strips.new(act_name, 1, act)
        st.name = act_name
        tr.mute = True

    os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in (rig, ob):
        o.hide_set(False)
        o.hide_viewport = False
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
        export_format="GLB",
        use_selection=True,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_skins=True,
        export_morph=False,
        export_def_bones=True,
        export_image_format="JPEG",
    )
    log("exportado:", OUT_GLB, os.path.getsize(OUT_GLB) // 1024, "KB")
    render_check(rig, ob)
    log("pronto")


if __name__ == "__main__":
    main()

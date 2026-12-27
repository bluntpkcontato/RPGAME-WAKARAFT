"""Passa os clipes de pesca (KayKit e Mesh2Motion, ambos CC0) para o HB_Rig.

blender -b -P tools/blender/import_fishing.py -- saida.glb kk|m2m|all [pasta_de_previas]
A direção da vara de cada quadro fica no eixo Y do osso handslot.r (fishing_rig.gd lê).
"""
import importlib.util
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
SRC = HERE.parent.parent / "docs/art/hero_creator/fishing_src"
KK = {"Hips": "hips", "Spine": "spine", "Spine2": "chest", "Head": "head"}
M2M = {"Hips": "pelvis", "Spine": "spine_01", "Spine2": "spine_03", "Neck": "neck_01", "Head": "head"}
for s, S in (("l", "Left"), ("r", "Right")):
    for a, k, m in (("Arm", "upperarm", "upperarm"), ("ForeArm", "lowerarm", "lowerarm"), ("Hand", "wrist", "hand"),
                    ("HandMiddle1", "hand", "middle_01"), ("UpLeg", "upperleg", "thigh"), ("Leg", "lowerleg", "calf"),
                    ("Foot", "foot", "foot"), ("ToeBase", "toes", "ball")):
        KK[S + a] = f"{k}.{s}"
        M2M[S + a] = f"{m}_{s}"
    M2M[S + "Shoulder"] = f"clavicle_{s}"


def kk_rod(src):
    return (src.matrix_world @ src.pose.bones["handslot.r"].matrix).to_3x3() @ Vector((0, 1, 0))


def m2m_rod(src):
    b = src.pose.bones
    return src.matrix_world.to_3x3() @ (b["index_01_r"].head - b["pinky_01_r"].head)


JOBS = [("kk", "kaykit_tools.glb", c, c.replace("_", ""), KK, kk_rod) for c in
        ("Fishing_Cast", "Fishing_Idle", "Fishing_Bite", "Fishing_Struggling", "Fishing_Reeling", "Fishing_Tug", "Fishing_Catch")]
JOBS += [("m2m", f"fishing-{c.lower()}.glb", "Fishing_" + c, "M2MFishing" + c, M2M, m2m_rod) for c in ("Cast", "Reel", "Catch")]


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def previews(rig, folder):
    """Seis quadros de cada clipe, de lado, com um palito no lugar da vara."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.render.resolution_x, sc.render.resolution_y = 260, 300
    cam = bpy.data.objects.new("PrevCam", bpy.data.cameras.new("PrevCam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 3.6
    cam.location = (-5, -4.2, 1.9)
    cam.rotation_euler = (Vector((0, -0.35, 1.15)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(cam)
    sc.camera = cam
    bpy.ops.mesh.primitive_cylinder_add(radius=0.025, depth=1.8)
    stick = bpy.context.object
    for _, _, _, name, _, _ in JOBS:
        act = bpy.data.actions.get(name)
        if act is None:
            continue
        rig.animation_data.action = act
        for i in range(6):
            sc.frame_set(round(1 + (act.frame_range[1] - 1) * i / 5))
            m = rig.matrix_world @ rig.pose.bones["handslot.r"].matrix
            way = m.to_3x3() @ Vector((0, 1, 0))
            stick.matrix_world = __import__("mathutils").Matrix.LocRotScale(m.translation + way * 0.7, way.to_track_quat("Z", "Y"), None)
            sc.render.filepath = f"{folder}/{name}_{i}.png"
            bpy.ops.render.render(write_still=True)
    rig.animation_data.action = None
    bpy.data.objects.remove(stick)


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    out, which = args[0], args[1]
    hp = load("hp", HERE / "build_hero_parts.py")
    mx = load("mx", HERE / "hunyuan/mixamo_retarget.py")
    bpy.ops.wm.open_mainfile(filepath=str(HERE / "source/SK_Hero_Hunyuan.blend"))
    rig, body = bpy.data.objects["HB_Rig"], bpy.data.objects["Body"]
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            obj.hide_viewport = True
            obj.hide_render = obj != body
    rig.animation_data_clear()
    for action in list(bpy.data.actions):
        bpy.data.actions.remove(action)
    for kind, file, clip, name, names, rod in JOBS:
        if which in (kind, "all"):
            mx.retarget(hp.hb, rig, str(SRC / file), name, sample_step=2, names=names, clip=clip, rod=rod)
    if len(args) > 2:
        body.hide_viewport = False
        previews(rig, args[2])
    mesh = bpy.data.meshes.new("AnimationCarrier")
    mesh.from_pydata([(0, 0, 0), (0.001, 0, 0), (0, 0.001, 0)], [], [(0, 1, 2)])
    body.data = mesh
    body.vertex_groups.clear()
    body.vertex_groups.new(name="hips").add([0, 1, 2], 1.0, "REPLACE")
    hp.hb.stop(rig)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in (rig, body):
        obj.hide_set(False)
        obj.hide_viewport = False
        obj.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_yup=True, export_skins=True,
        export_def_bones=False, export_animations=True, export_animation_mode="ACTIONS", export_materials="NONE")
    print("FISHING_IMPORTED", [a.name for a in bpy.data.actions])


main()

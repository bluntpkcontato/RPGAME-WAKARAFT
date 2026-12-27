"""Bake the supplied Mixamo clips into a small, separate HB_Rig animation source.

blender --background --python tools/blender/import_mixamo_water.py
The existing hero mesh and .blend are never overwritten.
"""
import importlib.util
import os
import zipfile
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parent.parent
SOURCES = PROJECT / "docs/art/hero_creator/mixamo/water_gestures"
DOWNLOADS = Path.home() / "Downloads"
CLIPS = {
    "Standing Up.fbx": "StandUp", "Swimming.fbx": "Swim",
    "Treading Water.fbx": "TreadWater", "Jump Attack.fbx": "JumpAttack",
    "Standing Taunt Battlecry.fbx": "Battlecry", "Jumping.fbx": "Jumping",
    "Stable Sword Outward Slash.fbx": "SwordOutwardSlash", "Jump.fbx": "MixamoJump",
}


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def main():
    import shutil
    SOURCES.mkdir(parents=True, exist_ok=True)
    for filename in CLIPS:
        if not (SOURCES / filename).exists():
            shutil.copy2(DOWNLOADS / filename, SOURCES / filename)
    with zipfile.ZipFile(DOWNLOADS / "Gestures Pack Basic.zip") as archive:
        for item in archive.infolist():
            filename = Path(item.filename).name
            if filename.lower().endswith(".fbx") and filename != "X Bot.fbx":
                (SOURCES / filename).write_bytes(archive.read(item))
                CLIPS[filename] = "Gesture_" + Path(filename).stem.replace(" ", "_")
    hp = load("hp", HERE / "build_hero_parts.py")
    mx = load("mx", HERE / "hunyuan/mixamo_retarget.py")
    bpy.ops.wm.open_mainfile(filepath=str(HERE / "source/SK_Hero_Hunyuan.blend"))
    rig, body = bpy.data.objects["HB_Rig"], bpy.data.objects["Body"]
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            obj.hide_viewport = True
    rig.animation_data_clear()
    for action in list(bpy.data.actions):
        bpy.data.actions.remove(action)
    for filename, name in CLIPS.items():
        print("BAKE", name, flush=True)
        mx.retarget(hp.hb, rig, str(SOURCES / filename), name,
                    open_hands=name in ("Swim", "TreadWater"), sample_step=2)
    # A minimal skinned triangle preserves Godot's Skeleton3D hierarchy, without
    # duplicating the hero geometry, outfits, textures or shape keys.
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
    output = PROJECT / "assets/characters/hero/animations/mixamo_water_gestures.glb"
    output.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(output), export_format="GLB", use_selection=True,
        export_yup=True, export_skins=True, export_def_bones=True, export_animations=True,
        export_animation_mode="ACTIONS", export_materials="NONE")
    print("MIXAMO_IMPORTED", len(CLIPS), os.path.getsize(output))


main()

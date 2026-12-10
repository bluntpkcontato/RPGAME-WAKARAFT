"""
Validates any external character/equipment GLB against the Ecos do Ermo
Commercial Modular Character Pipeline before importing into Godot 4.7.

Usage (PowerShell):
  & "C:\\Program Files\\Blender Foundation\\Blender 5.2\\blender.exe" -b -P "tools\\blender\\validate_asset.py" -- `
    --input "assets\\characters\\base\\SK_Human_Male_Ref.glb" --kind base
"""

import argparse
import os
import sys
import bpy
from mathutils import Vector

EXPECTED_KAYKIT_BONES = {
    "root", "hips", "spine", "chest", "head",
    "upperarm.l", "lowerarm.l", "hand.l", "handslot.l",
    "upperarm.r", "lowerarm.r", "hand.r", "handslot.r",
    "upperleg.l", "lowerleg.l", "foot.l",
    "upperleg.r", "lowerleg.r", "foot.r",
}

EXPECTED_MASK_REGIONS = {
    "Body_Head", "Body_Torso", "Body_UpperArms", "Body_Forearms",
    "Body_Hands", "Body_Pelvis", "Body_Thighs", "Body_Calves", "Body_Feet",
}

EXPECTED_BLEND_SHAPES = {
    "face_width", "jaw_width", "chin_length", "cheeks_full",
    "nose_length", "nose_width", "nose_height",
    "eye_height", "eye_open", "eye_tilt",
    "mouth_width", "lip_volume", "brow_ridge", "ear_size",
    "body_muscular", "body_heavy", "shoulders_wide",
}

EXPECTED_MATS = {
    "Mat_Skin", "Mat_EyeWhite", "Mat_EyeIris", "Mat_Brow", "Mat_Mouth",
    "Mat_Hair", "Mat_ClothPrimary", "Mat_ClothSecondary", "Mat_ClothTrim",
    "Mat_Leather", "Mat_Boots", "Mat_Metal", "Mat_Gold",
}

BUDGETS = {
    "base": 4500,
    "hair": 1200,
    "clothing": 2000,
    "armor": 2500,
    "weapon": 900,
    "accessory": 1200,
}


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    else:
        argv = []
    p = argparse.ArgumentParser(description="Validate modular character GLB asset.")
    p.add_argument("--input", required=True, help="Path to .glb/.gltf/.fbx asset")
    p.add_argument("--kind", default="base", choices=list(BUDGETS.keys()))
    return p.parse_args(argv)


def import_asset(path: str):
    ext = os.path.splitext(path)[1].lower()
    if ext in (".glb", ".gltf"):
        bpy.ops.import_scene.gltf(filepath=path)
    elif ext == ".fbx":
        bpy.ops.import_scene.fbx(filepath=path)
    elif ext == ".obj":
        bpy.ops.wm.obj_import(filepath=path)
    else:
        raise ValueError(f"Unsupported extension: {ext}")


def count_tris(obj) -> int:
    depsgraph = bpy.context.evaluated_depsgraph_get()
    eval_obj = obj.evaluated_get(depsgraph)
    mesh = eval_obj.to_mesh()
    mesh.calc_loop_triangles()
    tris = len(mesh.loop_triangles)
    eval_obj.to_mesh_clear()
    return tris


def main():
    args = parse_args()
    path = os.path.abspath(args.input)
    if not os.path.exists(path):
        print(f"FAIL missing file: {path}")
        sys.exit(1)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    import_asset(path)
    bpy.context.view_layer.update()

    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    rigs = [o for o in bpy.data.objects if o.type == "ARMATURE"]

    if not meshes:
        print("FAIL no meshes found")
        sys.exit(1)

    total_tris = sum(count_tris(m) for m in meshes)
    min_z, max_z = float("inf"), float("-inf")
    mesh_names = set()
    shape_names = set()
    mat_names = set()

    for m in meshes:
        mesh_names.add(m.name)
        for corner in m.bound_box:
            w = m.matrix_world @ Vector(corner)
            min_z = min(min_z, w.z)
            max_z = max(max_z, w.z)
        if m.data.shape_keys:
            for kb in m.data.shape_keys.key_blocks:
                if kb.name != "Basis":
                    shape_names.add(kb.name)
        for slot in m.material_slots:
            if slot.material:
                mat_names.add(slot.material.name.split(".")[0])

    height = max_z - min_z
    warnings = []
    failures = []

    budget = BUDGETS[args.kind]
    if total_tris > budget:
        warnings.append(f"Tri count {total_tris} exceeds recommended budget {budget}")

    if args.kind == "base":
        if not rigs:
            failures.append("Base character has no Armature")
        else:
            bones = {b.name for b in rigs[0].data.bones}
            missing_bones = sorted(EXPECTED_KAYKIT_BONES - bones)
            if missing_bones:
                warnings.append(f"Non-KayKit bones (will need SkeletonProfileHumanoid BoneMap in Godot): missing {missing_bones}")
        if abs(min_z) > 0.05:
            warnings.append(f"Feet min_z={min_z:.3f}m (expected ~0.000m)")
        if height < 1.35 or height > 2.15:
            warnings.append(f"Character height={height:.2f}m (expected 1.65m-1.90m)")
        missing_masks = sorted(EXPECTED_MASK_REGIONS - mesh_names)
        if missing_masks:
            warnings.append(f"Missing body-mask meshes: {missing_masks}")
        missing_shapes = sorted(EXPECTED_BLEND_SHAPES - shape_names)
        if missing_shapes:
            warnings.append(f"Missing recommended Blend Shapes: {missing_shapes}")
    elif args.kind in ("clothing", "armor"):
        if not rigs:
            warnings.append("Skinned clothing/armor has no Armature; Godot will attach rigidly unless weighted to skeleton")

    matched_mats = sorted(mat_names & EXPECTED_MATS)
    print(f"ASSET: {os.path.basename(path)} | kind={args.kind}")
    print(f"  Meshes ({len(meshes)}): {sorted(mesh_names)}")
    print(f"  Tris: {total_tris} (budget <= {budget}) | Height: {height:.3f}m | Z: [{min_z:.3f}, {max_z:.3f}]")
    print(f"  Rigs: {len(rigs)} | Blend Shapes ({len(shape_names)}): {sorted(shape_names)}")
    print(f"  Materials ({len(mat_names)}): {sorted(mat_names)} | Palette matches: {matched_mats}")

    for w in warnings:
        print(f"  WARN: {w}")
    for f in failures:
        print(f"  FAIL: {f}")

    if failures:
        sys.exit(1)
    print("VALIDATE OK")


if __name__ == "__main__":
    main()

"""
Stylize & normalize any 3D asset (.glb/.gltf/.fbx/.obj) into Ecos do Ermo's
low-poly flat-shaded style and align its pivot to a KayKit bone slot.

Usage (PowerShell):
  & "C:\\Program Files\\Blender Foundation\\Blender 5.2\\blender.exe" -b -P "tools\\blender\\stylize_asset.py" -- `
    --input "raw_model.glb" `
    --output "assets\\characters\\parts\\my_hat.glb" `
    --slot head `
    --target-tris 900 `
    --target-height 0.65
"""

import argparse
import os
import sys
import bpy
import bmesh
from mathutils import Vector


SLOT_OFFSETS = {
    "ground": (0.0, 0.0, 0.0),      # pivot at bottom-center (props, statues, weapons on floor)
    "head": (0.0, 0.0, 0.0),        # pivot at bottom-center of hat/helmet/hair
    "handslot.r": (0.0, 0.0, 0.0),  # pivot at grip (bottom 25% of weapon height)
    "handslot.l": (0.0, 0.0, 0.0),  # pivot at center (shield / offhand)
    "chest": (0.0, 0.0, 0.0),       # pivot at center
    "shoulder.l": (0.0, 0.0, 0.0),  # pivot at inner-center
    "shoulder.r": (0.0, 0.0, 0.0),  # pivot at inner-center
    "back": (0.0, 0.0, 0.0),        # pivot at front-center (capes, quivers, backpacks)
}


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    else:
        argv = []
    parser = argparse.ArgumentParser(description="Stylize a 3D asset for Ecos do Ermo.")
    parser.add_argument("--input", required=True, help="Input .glb/.gltf/.fbx/.obj file")
    parser.add_argument("--output", required=True, help="Output .glb path")
    parser.add_argument("--slot", default="ground", choices=list(SLOT_OFFSETS.keys()),
                        help="Target attachment slot for pivot placement")
    parser.add_argument("--target-tris", type=int, default=1200,
                        help="Maximum triangle budget after decimation")
    parser.add_argument("--target-height", type=float, default=0.0,
                        help="Optional target height in meters (0 = keep original scale)")
    parser.add_argument("--scale", type=float, default=1.0,
                        help="Uniform scale multiplier applied after normalization")
    parser.add_argument("--roughness", type=float, default=0.92,
                        help="Stylized matte roughness")
    parser.add_argument("--keep-smooth", action="store_true",
                        help="Skip flat-shading enforcement")
    return parser.parse_args(argv)


def import_asset(path: str):
    ext = os.path.splitext(path)[1].lower()
    if ext in (".glb", ".gltf"):
        bpy.ops.import_scene.gltf(filepath=path)
    elif ext == ".fbx":
        bpy.ops.import_scene.fbx(filepath=path)
    elif ext == ".obj":
        bpy.ops.wm.obj_import(filepath=path)
    else:
        raise ValueError(f"Unsupported format: {ext}")


def count_tris(obj) -> int:
    depsgraph = bpy.context.evaluated_depsgraph_get()
    eval_obj = obj.evaluated_get(depsgraph)
    mesh = eval_obj.to_mesh()
    mesh.calc_loop_triangles()
    tris = len(mesh.loop_triangles)
    eval_obj.to_mesh_clear()
    return tris


def align_pivot(obj, slot: str):
    bpy.context.view_layer.update()
    corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    min_x = min(c.x for c in corners)
    max_x = max(c.x for c in corners)
    min_y = min(c.y for c in corners)
    max_y = max(c.y for c in corners)
    min_z = min(c.z for c in corners)
    max_z = max(c.z for c in corners)

    cx = (min_x + max_x) * 0.5
    cy = (min_y + max_y) * 0.5
    cz = (min_z + max_z) * 0.5

    if slot in ("ground", "head"):
        pivot = Vector((cx, cy, min_z))
    elif slot == "handslot.r":
        pivot = Vector((cx, cy, min_z + (max_z - min_z) * 0.22))
    elif slot == "back":
        pivot = Vector((cx, min_y, cz))
    elif slot == "shoulder.l":
        pivot = Vector((min_x, cy, cz))
    elif slot == "shoulder.r":
        pivot = Vector((max_x, cy, cz))
    else:
        pivot = Vector((cx, cy, cz))

    for v in obj.data.vertices:
        v.co -= pivot
    obj.data.update()


def stylize_materials(obj, roughness: float):
    for mat in obj.data.materials:
        if mat is None or not mat.use_nodes:
            continue
        for node in mat.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                if not node.inputs["Roughness"].is_linked:
                    node.inputs["Roughness"].default_value = roughness
                if "Specular IOR Level" in node.inputs and not node.inputs["Specular IOR Level"].is_linked:
                    node.inputs["Specular IOR Level"].default_value = 0.15


def main():
    args = parse_args()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    import_asset(os.path.abspath(args.input))

    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError("No mesh objects found in input file.")

    # Remove non-mesh objects (cameras, lights, empties) for clean rigid part export
    for obj in list(bpy.data.objects):
        if obj.type != "MESH":
            bpy.data.objects.remove(obj, do_unlink=True)

    bpy.ops.object.select_all(action="DESELECT")
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(meshes) > 1:
        bpy.ops.object.join()

    obj = bpy.context.view_layer.objects.active
    obj.name = os.path.splitext(os.path.basename(args.output))[0]

    # Weld close vertices so decimation works cleanly
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bm.to_mesh(obj.data)
    bm.free()

    before_tris = count_tris(obj)
    if args.target_tris > 0 and before_tris > args.target_tris:
        ratio = max(0.02, float(args.target_tris) / float(before_tris))
        mod = obj.modifiers.new(name="LowPolyDecimate", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)

    if not args.keep_smooth:
        for poly in obj.data.polygons:
            poly.use_smooth = False

    # Normalize height if requested
    if args.target_height > 0.0 and obj.dimensions.z > 0.0001:
        factor = args.target_height / obj.dimensions.z
        obj.scale = (factor, factor, factor)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

    if abs(args.scale - 1.0) > 1e-5:
        obj.scale = (args.scale, args.scale, args.scale)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

    align_pivot(obj, args.slot)
    stylize_materials(obj, args.roughness)

    after_tris = count_tris(obj)
    out_path = os.path.abspath(args.output)
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_materials="EXPORT",
        export_normals=True,
    )
    size_kb = os.path.getsize(out_path) / 1024.0
    print(f"STYLIZED OK: {out_path} | tris: {before_tris} -> {after_tris} | {size_kb:.1f} KB | slot={args.slot}")


if __name__ == "__main__":
    main()

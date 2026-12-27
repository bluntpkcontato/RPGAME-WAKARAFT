import bpy
import glob
import os
from mathutils import Vector

root = os.path.join(os.getcwd(), "docs", "art", "incoming_tripo")
for path in glob.glob(os.path.join(root, "*", "*.fbx")):
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    bpy.ops.import_scene.fbx(filepath=path)
    print("ASSET", os.path.basename(os.path.dirname(path)))
    print("ACTIONS", [a.name for a in bpy.data.actions])
    for obj in bpy.context.scene.objects:
        if obj.type in {'MESH', 'ARMATURE'}:
            corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box] if obj.type == 'MESH' else []
            lo = [round(min(v[i] for v in corners), 2) for i in range(3)] if corners else []
            hi = [round(max(v[i] for v in corners), 2) for i in range(3)] if corners else []
            print("OBJECT", obj.name, obj.type, "verts", len(obj.data.vertices) if obj.type == 'MESH' else 0, "lo", lo, "hi", hi)

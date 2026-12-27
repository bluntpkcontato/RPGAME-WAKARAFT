import bpy
import glob
import os
import bmesh
import math
import sys
from mathutils import Vector

root = os.path.join(os.getcwd(), "docs", "art", "incoming_tripo")
out = os.path.join(os.getcwd(), "assets", "world", "incoming_tripo")
os.makedirs(out, exist_ok=True)
groups = {
    "lineup": ["smith", "armored_guard", "mage", "green_hood"],
    "knights": ["royal_guard", "king", "royal_halberd", "royal_crossbow"],
    "fruit_trees": ["apple_tree", "orange_tree", "pear_tree"],
    "unknown": ["horse_wagon"],
    "houses": ["forge_house", "cottage_house"],
}
for category, names in groups.items():
    if '--' in sys.argv and category not in sys.argv[sys.argv.index('--') + 1:]:
        continue
    path = glob.glob(os.path.join(root, category, "*.fbx"))[0]
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    bpy.ops.import_scene.fbx(filepath=path)
    source = next(o for o in bpy.context.scene.objects if o.type == 'MESH')
    mesh = source.data
    for material in mesh.materials:
        if not material or not material.use_nodes:
            continue
        shader = next((n for n in material.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
        if shader is None:
            continue
        for socket_name, value in (("Metallic", 0.0), ("Roughness", 0.86), ("Normal", None)):
            socket = shader.inputs.get(socket_name)
            if socket is None:
                continue
            for link in list(socket.links):
                material.node_tree.links.remove(link)
            if value is not None:
                socket.default_value = value
    bounds = [-0.5 + i / len(names) for i in range(len(names) + 1)]
    for idx, name in enumerate(names):
        selected_faces = [p for p in mesh.polygons if bounds[idx] <= p.center.x < bounds[idx + 1] or (idx == len(names)-1 and p.center.x == bounds[-1])]
        if name == 'horse_wagon':
            # Wheels were fused to the cart. Leave the chassis and replace the
            # four wheel shells with rigid, spoked wheels on independent hubs.
            def wheel(p):
                x, y, z = p.center * 9
                if abs(y) < .80:
                    return False
                return ((x+3.27)**2 + (z-.92)**2 < 1.005**2 or
                        (x+.51)**2 + (z-.79)**2 < .85**2)
            selected_faces = [p for p in selected_faces if not wheel(p)]
        used = sorted({vi for face in selected_faces for vi in face.vertices})
        remap = {vi: j for j, vi in enumerate(used)}
        vertices = [mesh.vertices[vi].co.copy() for vi in used]
        faces = [[remap[vi] for vi in face.vertices] for face in selected_faces]
        new_mesh = bpy.data.meshes.new(name)
        new_mesh.from_pydata(vertices, [], faces)
        new_mesh.update()
        for mat in mesh.materials:
            new_mesh.materials.append(mat)
        for face, original in zip(new_mesh.polygons, selected_faces):
            face.material_index = original.material_index
        for layer in mesh.uv_layers:
            uv = new_mesh.uv_layers.new(name=layer.name)
            for face, original in zip(new_mesh.polygons, selected_faces):
                for a, b in zip(face.loop_indices, original.loop_indices):
                    uv.data[a].uv = layer.data[b].uv
        center_x = (bounds[idx] + bounds[idx + 1]) * 0.5 if len(names) > 1 else 0
        for vertex in new_mesh.vertices:
            vertex.co.x -= center_x
        obj = bpy.data.objects.new(name, new_mesh)
        bpy.context.collection.objects.link(obj)
        bpy.ops.object.select_all(action='DESELECT')
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        # Source characters are ~0.57 m tall; scale to human height.
        factor = 3.2 if category in ("lineup", "knights") else (8.0 if category == "fruit_trees" else 9.0)
        obj.scale = (factor, factor, factor)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        if name == "horse_wagon":
            obj.shape_key_add(name="Basis")
            original = [v.co.copy() for v in new_mesh.vertices]
            # Forward is +X. Alternating diagonals lift only on the return.
            for frame in range(8):
                key = obj.shape_key_add(name='hoof_%d' % frame, from_mix=False)
                for vi, point in enumerate(original):
                    key.data[vi].co = point
                for vi, (x, y, z) in enumerate(original):
                    if x < .85 or z > 1.24 or abs(y) > .68:
                        continue
                    phase = frame / 8 + (.5 if y < 0 else 0) + (.5 if x < 2.2 else 0)
                    t = phase % 1.0
                    weight = min(1, max(0, (1.24-z)/1.12))
                    # 1.6 model metres per cycle, stance lasts half a stride.
                    swing = .4 - 1.6*t if t <= .5 else -.4*math.cos((t-.5)*math.tau)
                    key.data[vi].co.x += swing * weight
                    key.data[vi].co.z += max(0, -math.sin(t*math.tau)) * .22 * weight
            for sign in [-1, 1]:
                key = obj.shape_key_add(name='turn_%s' % sign, from_mix=False)
                for vi, point in enumerate(original):
                    key.data[vi].co = point
                for vi, (x, y, z) in enumerate(original):
                    w = min(1, max(0, (x-.28)/.8))
                    angle = sign * .82 * w
                    dx = x - .38
                    key.data[vi].co.x = .38 + dx*math.cos(angle) - y*math.sin(angle)
                    key.data[vi].co.y = y*math.cos(angle) + dx*math.sin(angle)
            for sign in [-1, 1]:
                key = obj.shape_key_add(name='grade_%s' % sign, from_mix=False)
                for vi, point in enumerate(original):
                    key.data[vi].co = point
                for vi, (x, y, z) in enumerate(original):
                    key.data[vi].co.z += sign * min(1, max(0, (x-.25)/1.0))
        elif category in ("lineup", "knights"):
            obj.shape_key_add(name="Basis")
            original = [v.co.copy() for v in new_mesh.vertices]
            for frame in range(4):
                phase = frame * math.tau / 4.0
                key = obj.shape_key_add(name="walk_%d" % frame)
                for vi, point in enumerate(original):
                    x, y, z = point
                    side = 1.0 if x >= 0.0 else -1.0
                    gait = math.sin(phase + (0.0 if side > 0.0 else math.pi))
                    if z < 0.95 and abs(x) < 0.48:
                        fade = max(0.0, min(1.0, (1.0 - z) / 0.7))
                        key.data[vi].co.y += gait * 0.13 * fade
                        key.data[vi].co.z += max(0.0, gait) * 0.06 * fade
                    elif 0.75 < z < 1.55 and abs(x) > 0.44:
                        key.data[vi].co.y -= gait * 0.045
            attack = obj.shape_key_add(name="attack_pose")
            for vi, point in enumerate(original):
                x, y, z = point
                if x > 0.42 and 0.82 < z < 1.55:
                    attack.data[vi].co.y -= 0.26
                    attack.data[vi].co.z += 0.07
        target = os.path.join(out, name + ".glb")
        bpy.ops.export_scene.gltf(filepath=target, export_format='GLB', use_selection=True, export_apply=True)
        print("EXPORTED", name, len(new_mesh.vertices), len(new_mesh.polygons), [round(max(v.co[i] for v in new_mesh.vertices)-min(v.co[i] for v in new_mesh.vertices), 2) for i in range(3)], os.path.getsize(target))
        bpy.data.objects.remove(obj, do_unlink=True)

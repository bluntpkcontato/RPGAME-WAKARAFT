"""Split the supplied Tripo lineup and export lightweight quadruped morphs."""
import bpy
import glob
import math
import os

project = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
source_path = glob.glob(os.path.join(project, 'docs/art/incoming_tripo/tiger_boar/*.fbx'))[0]
out = os.path.join(project, 'assets/enemies/models')
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
bpy.ops.import_scene.fbx(filepath=source_path)
source = next(o for o in bpy.context.scene.objects if o.type == 'MESH')
mesh = source.data
for material in mesh.materials:
    if not material or not material.use_nodes:
        continue
    shader = next((n for n in material.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
    if shader:
        for socket_name, value in (('Metallic', 0.0), ('Roughness', 0.88), ('Normal', None)):
            socket = shader.inputs.get(socket_name)
            if socket:
                for link in list(socket.links):
                    material.node_tree.links.remove(link)
                if value is not None:
                    socket.default_value = value

for name, predicate, size in (
    ('boar', lambda x: x < 0.0, 3.1),
    ('tiger', lambda x: x > 0.0, 4.2),
):
    faces = [p for p in mesh.polygons if predicate(p.center.x)]
    used = sorted({vi for f in faces for vi in f.vertices})
    remap = {vi: i for i, vi in enumerate(used)}
    new_mesh = bpy.data.meshes.new(name)
    new_mesh.from_pydata([mesh.vertices[vi].co.copy() for vi in used], [],
                         [[remap[vi] for vi in f.vertices] for f in faces])
    new_mesh.update()
    for mat in mesh.materials:
        new_mesh.materials.append(mat)
    for f, original in zip(new_mesh.polygons, faces):
        f.material_index = original.material_index
    for layer in mesh.uv_layers:
        uv = new_mesh.uv_layers.new(name=layer.name)
        for f, original in zip(new_mesh.polygons, faces):
            for a, b in zip(f.loop_indices, original.loop_indices):
                uv.data[a].uv = layer.data[b].uv
    x_mid = (min(v.co.x for v in new_mesh.vertices) + max(v.co.x for v in new_mesh.vertices)) * 0.5
    y_mid = (min(v.co.y for v in new_mesh.vertices) + max(v.co.y for v in new_mesh.vertices)) * 0.5
    for v in new_mesh.vertices:
        v.co.x = (v.co.x - x_mid) * size
        v.co.y = (v.co.y - y_mid) * size
        v.co.z *= size
    obj = bpy.data.objects.new(name, new_mesh)
    bpy.context.collection.objects.link(obj)
    obj.shape_key_add(name='Basis')
    original = [v.co.copy() for v in new_mesh.vertices]
    height = max(v.z for v in original)
    length = max(v.y for v in original) - min(v.y for v in original)
    # Alternating diagonals: the torso stays stable while paws advance.
    for frame in range(4):
        key = obj.shape_key_add(name='walk_%d' % frame)
        phase = math.tau * frame / 4.0
        for i, p in enumerate(original):
            if p.z > height * 0.62:
                continue
            low = max(0.0, min(1.0, (height * 0.65 - p.z) / (height * 0.43)))
            side = 0.0 if p.x >= 0.0 else math.pi
            fore = 0.0 if p.y < 0.0 else math.pi
            swing = math.sin(phase + side + fore)
            key.data[i].co.y += swing * 0.13 * low
            key.data[i].co.z += max(0.0, swing) * 0.09 * low
    attack = obj.shape_key_add(name='attack_pose')
    for i, p in enumerate(original):
        front = max(0.0, min(1.0, (-p.y + length * 0.15) / (length * 0.48)))
        attack.data[i].co.y -= 0.18 * front
        attack.data[i].co.z += 0.08 * front
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    target = os.path.join(out, name + '.glb')
    bpy.ops.export_scene.gltf(filepath=target, export_format='GLB', use_selection=True, export_apply=True)
    print('EXPORTED', name, len(new_mesh.vertices), len(faces), round(height, 2), os.path.getsize(target))
    bpy.data.objects.remove(obj, do_unlink=True)

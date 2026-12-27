"""Junta as peças de inverno do Ultimate Nature Pack (Quaternius, CC0) num GLB só,
com a cor no vértice (valores sRGB, como snow_kit.gd espera).
blender --background --factory-startup --python tools/blender/snow_pack.py -- <pasta FBX> <saida.glb>"""
import bpy, sys
src, out = sys.argv[sys.argv.index("--") + 1:]
# nome: (arquivo, altura em metros no jogo)
PIECES = {
    "dead0": ("CommonTree_Dead_Snow_1", 5.6), "dead1": ("CommonTree_Dead_Snow_2", 6.8),
    "dead2": ("CommonTree_Dead_Snow_5", 5.2), "dead3": ("Willow_Dead_Snow_2", 6.4),
    "dead4": ("Willow_Dead_Snow_4", 5.8), "birch0": ("BirchTree_Dead_Snow_2", 6.2),
    "birch1": ("BirchTree_Dead_Snow_3", 7.2), "birch2": ("BirchTree_Dead_Snow_5", 8.0),
    "boulder0": ("Rock_Snow_1", 2.6), "boulder1": ("Rock_Snow_2", 2.0), "boulder2": ("Rock_Snow_4", 1.9),
    "boulder3": ("Rock_Snow_6", 1.7), "boulder4": ("Rock_Snow_7", 1.9),
    "stump": ("TreeStump_Snow", 0.95),
}
TONES = {"White": "#b9b7bb", "Black": "#2d2c33", "Wood": "#4f4148", "LightWood": "#a38468",
         "Rock": "#5f718c", "Snow": "#eff7ff", "Green": "#2f6f70"}


def tone(name):
    h = TONES[name.split(".")[0]].lstrip("#")
    return [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)] + [1.0]


bpy.ops.wm.read_factory_settings(use_empty=True)
kept = []
for name, (file, tall) in PIECES.items():
    old = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=f"{src}/{file}.fbx")
    new = [o for o in bpy.data.objects if o not in old]
    bpy.context.view_layer.update()
    verts, faces, cols = [], [], []
    for o in new:
        if o.type != "MESH":
            continue
        base = len(verts)
        verts += [o.matrix_world @ v.co for v in o.data.vertices]
        flip = o.matrix_world.determinant() < 0
        for p in o.data.polygons:
            ids = [base + i for i in p.vertices]
            faces.append(ids[::-1] if flip else ids)
            cols.append(tone(o.data.materials[p.material_index].name))
    low = min(v.z for v in verts)
    k = tall / (max(v.z for v in verts) - low)
    foot = [v for v in verts if v.z < low + 0.12 * tall / k]
    cx, cy = sum(v.x for v in foot) / len(foot), sum(v.y for v in foot) / len(foot)
    me = bpy.data.meshes.new(name)
    me.from_pydata([((v.x - cx) * k, (v.y - cy) * k, (v.z - low) * k) for v in verts], [], faces)
    ca = me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    for p, c in zip(me.polygons, cols):
        for li in p.loop_indices:
            ca.data[li].color = c
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    if not name.startswith("boulder"):
        me.shade_smooth()
        bpy.context.view_layer.objects.active = ob
        me.set_sharp_from_angle(angle=0.9)
    kept.append(ob)
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    print("OK", name, len(me.polygons))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_materials="NONE",
                          export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_animations=False)

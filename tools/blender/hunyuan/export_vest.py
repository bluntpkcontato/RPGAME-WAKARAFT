"""Exporta o gibão encaixado (roupas/gibao_encaixe.blend) para o jogo.

blender -b <nome>_encaixe.blend -P export_vest.py -- <id da peça>
Gera assets/characters/hero/outfits/top__<id>.glb: rig + a peça + a pele que sobra
visível (o jogo esconde tronco e braço do corpo e mostra essa pele no lugar).
"""
import os
import sys

import bmesh
import bpy

NAME = sys.argv[sys.argv.index("--") + 1]
HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(PROJECT, "assets", "characters", "hero", "outfits", f"top__{NAME}.glb")
FACES = 60000

vest = next(o for o in bpy.data.objects if o.type == "MESH" and any(m and m.name.startswith(("Mat_Vest", "Mat_Armor")) for m in o.data.materials))
rig = vest.find_armature() or next(o for o in bpy.data.objects if o.type == "ARMATURE")
body = next(o for o in bpy.data.objects if o.type == "MESH" and o.data.color_attributes.get("Region")
            and o.data.shape_keys and len(o.data.vertices) > 3000 and "__" not in o.name)
rig.animation_data_clear()
for pb in rig.pose.bones:
    pb.matrix_basis.identity()

# pele que continua à mostra nas regiões que o jogo vai esconder (3 tronco, 5 braço)
skin = body.copy()
skin.data = body.data.copy()
bpy.context.scene.collection.objects.link(skin)
keys = skin.data.shape_keys.key_blocks
base = [p.co.copy() for p in keys[0].data]
acc = [c.copy() for c in base]
for kb in keys[1:]:
    if kb.value:
        for i, p in enumerate(kb.data):
            acc[i] += (p.co - base[i]) * kb.value
skin.shape_key_clear()
for v, c in zip(skin.data.vertices, acc):
    v.co = c
col = skin.data.color_attributes["Region"]
drop = []
for poly in skin.data.polygons:
    c = col.data[poly.loop_indices[0]].color
    if sum(1 << b for b in range(4) if c[b] > 0.5) not in (3, 5):
        drop.append(poly.index)
bm = bmesh.new()
bm.from_mesh(skin.data)
bm.faces.ensure_lookup_table()
bmesh.ops.delete(bm, geom=[bm.faces[i] for i in drop], context="FACES")
bm.to_mesh(skin.data)
bm.free()
while skin.data.color_attributes:
    skin.data.color_attributes.remove(skin.data.color_attributes[0])
skin.data.materials.clear()
old = bpy.data.materials.get("Mat_Skin")
if old:
    old.name = "Mat_Skin_corpo"   # o jogo reconhece a pele pelo nome exato
skin.data.materials.append(bpy.data.materials.new("Mat_Skin"))
for p in skin.data.polygons:
    p.material_index = 0
skin.name = f"top__{NAME}_pele"
for m in [m for m in skin.modifiers if m.type != "ARMATURE"]:
    skin.modifiers.remove(m)

vest.name = f"top__{NAME}"
vest.data.color_attributes.active_color = vest.data.color_attributes["Tint"]
for m in [m for m in vest.modifiers if m.type != "ARMATURE"]:
    vest.modifiers.remove(m)
tris = sum(len(p.vertices) - 2 for p in vest.data.polygons)
dec = vest.modifiers.new("Dec", "DECIMATE")
dec.ratio = min(1.0, FACES / tris)
bpy.context.view_layer.objects.active = vest
bpy.ops.object.modifier_move_to_index(modifier="Dec", index=0)
bpy.ops.object.modifier_apply(modifier="Dec")

# gola interna (set.json "gorjal": "#cor"): cópia da pele do pescoço cortada RETA abaixo do queixo,
# um pouco para fora, na cor do set. Tapa a emenda dentada entre as regiões do corpo e fecha o decote.
import json
from mathutils import Vector
_cfg_file = os.environ.get("ARMOR_SET_JSON", "")
_cfg = json.load(open(_cfg_file, encoding="utf-8")) if os.path.exists(_cfg_file) else {}
if _cfg.get("gorjal"):
    neck_b = rig.data.bones["neck"]
    z_top = neck_b.head_local.z + _cfg.get("gorjal_alto", 0.065)
    z_bot = neck_b.head_local.z - 0.05   # mais baixo fura as costas do peitoral
    gj = body.copy()
    gj.data = body.data.copy()
    bpy.context.scene.collection.objects.link(gj)
    gj.shape_key_clear()
    for v, c in zip(gj.data.vertices, acc):
        v.co = c
    gcol = gj.data.color_attributes["Region"]
    regs = [sum(1 << b for b in range(4) if gcol.data[p.loop_indices[0]].color[b] > 0.5) for p in gj.data.polygons]
    # eixo do pescoço: meio do corte do pescoço logo abaixo do queixo
    band = [c for c in acc if neck_b.head_local.z + 0.01 < c.z < neck_b.head_local.z + 0.05 and abs(c.x) < 0.09]
    axis = Vector(((max(c.x for c in band) + min(c.x for c in band)) / 2, (max(c.y for c in band) + min(c.y for c in band)) / 2, 0))
    rmax = _cfg.get("gorjal_raio", 0.085)
    bm = bmesh.new()
    bm.from_mesh(gj.data)
    bm.faces.ensure_lookup_table()
    def keep(f, r):
        if r not in (1, 2, 3):
            return False
        for v in f.verts:
            ex, ey = (v.co.x - axis.x) / rmax, (v.co.y - axis.y) / (rmax * 1.5)   # oval: pescoço é fundo
            if ex * ex + ey * ey > 1.0 or not (z_bot - 0.03 < v.co.z < z_top + 0.03):
                return False
        return True
    bmesh.ops.delete(bm, geom=[f for f, r in zip(bm.faces, regs) if not keep(f, r)], context="FACES")
    for z, up in ((z_top, True), (z_bot, False)):
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, z), plane_no=(0, 0, 1),
                               clear_outer=up, clear_inner=not up)
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    ctr = Vector((axis.x, axis.y, 0.0))
    for v in bm.verts:   # para fora a partir do eixo do pescoço (a normal da cópia pode vir invertida)
        d = Vector((v.co.x, v.co.y, 0.0)) - ctr
        if d.length > 1e-6:
            v.co += d.normalized() * 0.005
    bm.normal_update()
    inward = [f for f in bm.faces if f.normal.dot(Vector((f.calc_center_median().x, f.calc_center_median().y, 0.0)) - ctr) < 0]
    # dupla face: o lado que aparece não depende de para onde a cópia da pele aponta
    dup = bmesh.ops.duplicate(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:])
    bmesh.ops.reverse_faces(bm, faces=[g for g in dup["geom"] if isinstance(g, bmesh.types.BMFace)])
    bm.to_mesh(gj.data)
    bm.free()
    print("GORJAL faces", len(gj.data.polygons), "eixo", tuple(round(x, 3) for x in axis))
    while gj.data.color_attributes:
        gj.data.color_attributes.remove(gj.data.color_attributes[0])
    h = _cfg["gorjal"].lstrip("#")
    srgb = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    lin = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in srgb]
    vt = vest.data.color_attributes["Tint"]
    t = gj.data.color_attributes.new("Tint", vt.data_type, vt.domain)
    for d in t.data:
        d.color = (*lin, 1.0)
    gj.data.materials.clear()
    gj.data.materials.append(vest.data.materials[0])
    for m in [m for m in gj.modifiers if m.type != "ARMATURE"]:
        gj.modifiers.remove(m)
    bpy.ops.object.select_all(action="DESELECT")
    gj.select_set(True)
    vest.select_set(True)
    bpy.context.view_layer.objects.active = vest
    bpy.ops.object.join()
    vest.data.color_attributes.active_color = vest.data.color_attributes["Tint"]
    print("GORJAL", round(z_bot, 3), round(z_top, 3))

os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.object.select_all(action="DESELECT")
for o in (rig, vest, skin):
    o.hide_set(False)
    o.hide_viewport = False
    o.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_animations=False,
                          export_vertex_color="ACTIVE", export_active_vertex_color_when_no_material=True,
                          export_skins=True, export_morph=False, export_def_bones=True)
print("VESTEXP", OUT, os.path.getsize(OUT) // 1024, "KB", "pele", len(skin.data.polygons), "peça", len(vest.data.polygons))

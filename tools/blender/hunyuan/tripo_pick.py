"""Modelo do Tripo feito de uma folha com várias figuras: separa as figuras (pedaços soltos agrupados
pela caixa na frente) e exporta UMA, com a textura do Tripo levada para a cor dos vértices (Tint).
    blender -b -P tripo_pick.py -- <tripo.fbx|glb> <saida.glb> [figura=auto] [subdiv=2]
Sem figura: lista as figuras e fotografa cada uma (<saida>_fig<N>.png) para escolher."""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = args[0], args[1]
PICK = int(args[2]) if len(args) > 2 and args[2] != "auto" else None
SUBDIV = int(args[3]) if len(args) > 3 else 2


def log(*a):
    print("TRIPO", *a, flush=True)


bpy.ops.wm.read_factory_settings(use_empty=True)
if SRC.lower().endswith(".fbx"):
    bpy.ops.import_scene.fbx(filepath=SRC)
else:
    bpy.ops.import_scene.gltf(filepath=SRC)
ob = [o for o in bpy.data.objects if o.type == "MESH"][0]
me = ob.data
me.transform(ob.matrix_world)
ob.matrix_world.identity()
# figuras: pedaços soltos, agrupados quando as caixas (x, z) se tocam
bm = bmesh.new()
bm.from_mesh(me)
bm.verts.ensure_lookup_table()
seen, islands = set(), []
for v in bm.verts:
    if v.index in seen:
        continue
    stack, isl = [v], []
    seen.add(v.index)
    while stack:
        x = stack.pop()
        isl.append(x.index)
        for e in x.link_edges:
            o = e.other_vert(x)
            if o.index not in seen:
                seen.add(o.index)
                stack.append(o)
    islands.append(isl)
co = [v.co.copy() for v in bm.verts]
bm.free()


def box(ids):
    xs = [co[i].x for i in ids]
    zs = [co[i].z for i in ids]
    return [min(xs), max(xs), min(zs), max(zs)]


groups = [(box(i), list(i)) for i in islands]
merged = True
while merged:
    merged = False
    for a in range(len(groups)):
        for b in range(a + 1, len(groups)):
            A, B = groups[a][0], groups[b][0]
            m = 0.004
            if A[0] - m < B[1] and B[0] - m < A[1] and A[2] - m < B[3] and B[2] - m < A[3]:
                ids = groups[a][1] + groups[b][1]
                groups[a] = (box(ids), ids)
                groups.pop(b)
                merged = True
                break
        if merged:
            break
groups = [g for g in groups if len(g[1]) > 200]
groups.sort(key=lambda g: (-round(g[0][3], 1), g[0][0]))   # de cima para baixo, esquerda para direita
for k, (b, ids) in enumerate(groups):
    log("figura", k, "vértices", len(ids), "caixa x", round(b[0], 3), round(b[1], 3), "z", round(b[2], 3), round(b[3], 3))

if PICK is None:
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 300, 450
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.6, 0.6, 0.6, 1)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    for k, (b, ids) in enumerate(groups):
        c = Vector(((b[0] + b[1]) / 2, 0, (b[2] + b[3]) / 2))
        cam.data.ortho_scale = max(b[1] - b[0], b[3] - b[2]) * 1.1
        for side, d in (("a", Vector((0, 1, 0))), ("b", Vector((0, -1, 0)))):
            cam.location = c - d * 3
            cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = f"{OUT}_fig{k}{side}.png"
            bpy.ops.render.render(write_still=True)
    sys.exit(0)

# só a figura escolhida
keep = set(groups[PICK][1])
bm = bmesh.new()
bm.from_mesh(me)
bm.verts.ensure_lookup_table()
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.index not in keep], context="VERTS")
bm.to_mesh(me)
bm.free()
# subdivide (a malha do Tripo é leve) e leva a textura para a cor dos vértices
if SUBDIV:
    mod = ob.modifiers.new("Sub", "SUBSURF")
    mod.levels = SUBDIV
    mod.subdivision_type = "SIMPLE"
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier="Sub")
img = None
for n in ob.active_material.node_tree.nodes:
    if n.type == "TEX_IMAGE" and n.image and "base" in n.image.name.lower():
        img = n.image
if img is None:
    for n in ob.active_material.node_tree.nodes:
        if n.type == "TEX_IMAGE" and n.image:
            img = n.image
            break
import numpy as np
W, Hh = img.size
px = np.array(img.pixels[:], dtype=np.float32).reshape(Hh, W, 4)
uv = me.uv_layers.active.data
col = np.zeros((len(me.vertices), 3))
cnt = np.zeros(len(me.vertices))
for poly in me.polygons:
    for li in poly.loop_indices:
        u, v = uv[li].uv
        x = min(W - 1, max(0, int(u % 1.0 * W)))
        y = min(Hh - 1, max(0, int(v % 1.0 * Hh)))
        vi = me.loops[li].vertex_index
        col[vi] += px[y, x, :3]
        cnt[vi] += 1
col /= np.maximum(cnt, 1)[:, None]
# Image.pixels de JPG/PNG vem em sRGB: a cor do vértice (Tint) é linear
col = np.where(col <= 0.04045, col / 12.92, ((col + 0.055) / 1.055) ** 2.4)
attr = me.color_attributes.new("Tint", "FLOAT_COLOR", "POINT")
for i, c in enumerate(col):
    attr.data[i].color = (*c, 1.0)
me.color_attributes.active_color = attr
# GLB em pé, frente da figura para -Y (o encaixe acha o giro sozinho)
lo = Vector([min(v.co[k] for v in me.vertices) for k in range(3)])
hi = Vector([max(v.co[k] for v in me.vertices) for k in range(3)])
me.transform(__import__("mathutils").Matrix.Translation(-Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))))
ob.data.materials.clear()
bpy.ops.object.select_all(action="SELECT")
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_vertex_color="ACTIVE",
                          export_active_vertex_color_when_no_material=True)
log("exportado", OUT, len(me.vertices), "vértices", "altura", round(hi.z - lo.z, 3), "fundo", round(hi.y - lo.y, 3),
    "largura", round(hi.x - lo.x, 3))

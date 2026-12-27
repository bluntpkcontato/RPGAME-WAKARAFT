"""Escudos do Guardião, low poly facetado com cor por vértice (5 modelos).

    blender -b -P tools/blender/new_shields.py                 # todos
    blender -b -P tools/blender/new_shields.py -- iron         # só um
    blender -b -P tools/blender/new_shields.py -- --preview <pasta>

Mesmas medidas do guardian_shield.glb (coordenadas do Godot, export_yup=False):
eixo longo em Y (±0.5, ao longo do antebraço), largura em X (≈0.7), a FACE olha para +Z.
Saída: assets/weapons/shield_<id>.glb
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "weapons")
ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = ARGV[ARGV.index("--preview") + 1] if "--preview" in ARGV else ""
ONLY = [a for a in ARGV if not a.startswith("--") and a != PREVIEW]


def lin(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c) + (1.0,)


def sm(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def new_obj(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def paint(ob, fn):
    m = ob.data
    att = m.color_attributes.get("Tint") or m.color_attributes.new("Tint", "FLOAT_COLOR", "CORNER")
    for poly in m.polygons:
        col = lin(fn(poly.center, poly.normal))
        for li in poly.loop_indices:
            att.data[li].color = col
    m.color_attributes.active_color = att


def body(outline, depth, back, rings, color, ridge=0.0, shape=None):
    """casca do escudo: face abaulada (anéis do contorno até o centro), parede e fundo plano"""
    n = len(outline)
    cx = sum(p[0] for p in outline) / n
    cy = sum(p[1] for p in outline) / n
    bm = bmesh.new()
    layers = []
    for k in range(rings + 1):
        t = k / rings
        s = 1.0 - t * 0.98
        z = depth * sm(t) ** 0.8 * (1.0 if shape is None else 1.0)
        ring = []
        for i, (x, y) in enumerate(outline):
            zz = z + ridge * math.exp(-(x - cx) ** 2 / 0.012) * (1 - t) * 0.5
            ring.append(bm.verts.new(Vector((cx + (x - cx) * s, cy + (y - cy) * s, zz))))
        layers.append(ring)
    for a, b in zip(layers, layers[1:]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
    # parede: do aro (z=0) até o fundo
    wall = [bm.verts.new(Vector((x * 0.97 + cx * 0.03, y * 0.97 + cy * 0.03, -back))) for x, y in outline]
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((wall[i], wall[j], layers[0][j], layers[0][i]))
    bm.faces.new(wall[::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = new_obj("corpo", bm)
    paint(ob, color)
    return ob


def rim(outline, width, height, color, out=0.012):
    """aro de metal: faixa em volta do contorno, um pouco maior que o escudo"""
    n = len(outline)
    cx = sum(p[0] for p in outline) / n
    cy = sum(p[1] for p in outline) / n
    bm = bmesh.new()
    ring_pts = []
    for sc, z in ((1.0 + out, -0.03), (1.0 + out, height), (1.0 - width, height + 0.015), (1.0 - width, 0.0)):
        ring_pts.append([bm.verts.new(Vector((cx + (x - cx) * sc, cy + (y - cy) * sc, z))) for x, y in outline])
    for a, b in zip(ring_pts, ring_pts[1:]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = new_obj("aro", bm)
    paint(ob, color)
    return ob


def cone(c, r, h, color, seg=6, tilt=(0, 0), name="espinho"):
    bm = bmesh.new()
    base = [bm.verts.new(Vector((r * math.cos(a), r * math.sin(a), 0))) for a in [i * 2 * math.pi / seg for i in range(seg)]]
    tip = bm.verts.new(Vector((0, 0, h)))
    for i in range(seg):
        bm.faces.new((base[i], base[(i + 1) % seg], tip))
    bm.faces.new(base[::-1])
    for v in bm.verts:
        v.co = Vector((v.co.x + tilt[0] * v.co.z, v.co.y + tilt[1] * v.co.z, v.co.z)) + Vector(c)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = new_obj(name, bm)
    paint(ob, color)
    return ob


def slab(c, size, color, rot=0.0, name="tira"):
    bm = bmesh.new()
    r = bmesh.ops.create_cube(bm, size=1.0)
    cs, sn = math.cos(rot), math.sin(rot)
    for v in r["verts"]:
        p = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        v.co = Vector((p.x * cs - p.y * sn, p.x * sn + p.y * cs, p.z)) + Vector(c)
    ob = new_obj(name, bm)
    paint(ob, color)
    return ob


def disk(c, r, h, color, seg=8, name="boss"):
    return cone(c, r, h, color, seg=seg, name=name)


def handle(color="#4a3524"):
    """alça e braçadeira na parte de trás"""
    return [slab((0, 0.0, -0.075), (0.30, 0.05, 0.03), lambda c, n: color, name="alca"),
            slab((0, -0.2, -0.075), (0.22, 0.05, 0.03), lambda c, n: color, name="alca2")]


def join(objs, name):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    return ob


def export(ob, sid):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    mat = bpy.data.materials.new(f"Mat_shield_{sid}")
    mat.use_nodes = True
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    bpy.ops.object.shade_flat()
    ob.data.color_attributes.render_color_index = list(ob.data.color_attributes.keys()).index("Tint")
    path = os.path.join(OUT, f"shield_{sid}.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=False,
                              export_vertex_color="ACTIVE", export_active_vertex_color_when_no_material=True,
                              export_materials="EXPORT")
    print("GLB", path, os.path.getsize(path) // 1024, "KB", len(ob.data.polygons), "faces", flush=True)


# --- modelos -------------------------------------------------------------------------

def kite():
    return [(-0.34, 0.44), (-0.22, 0.5), (0.22, 0.5), (0.34, 0.44), (0.34, 0.16), (0.27, -0.14),
            (0.13, -0.38), (0.0, -0.5), (-0.13, -0.38), (-0.27, -0.14), (-0.34, 0.16)]


def iron():
    outline = kite()
    STEEL, DARK, BAND = "#9aa4b1", "#5b6471", "#6e7886"
    parts = [body(outline, 0.075, 0.05, 4,
                  lambda c, n: DARK if abs(c.x) < 0.035 else (BAND if abs(c.x) < 0.07 or abs(c.y - 0.1) < 0.025 else STEEL), ridge=0.03)]
    parts.append(rim(outline, 0.07, 0.03, lambda c, n: DARK))
    parts.append(disk((0, 0.1, 0.1), 0.085, 0.05, lambda c, n: "#d2b25a" if n.z > 0.5 else "#8c7434", seg=8, name="boss"))
    for sx in (-1, 1):
        for sy in (0.4, -0.05):
            parts.append(disk((sx * 0.23, sy, 0.05), 0.022, 0.02, lambda c, n: "#cfd5dc", seg=5, name="rebite"))
    return join(parts + handle(), "shield")


def marsh():
    outline = [(0.30 * math.sin(a), 0.44 * math.cos(a)) for a in [i * 2 * math.pi / 10 for i in range(10)]]
    GREEN = ["#6b8a3a", "#58762f", "#7c9a47"]
    parts = [body(outline, 0.09, 0.05, 5, lambda c, n: GREEN[int((c.y + 0.5) * 7) % 3], ridge=0.02)]
    parts.append(rim(outline, 0.06, 0.03, lambda c, n: "#3f4d24"))
    parts.append(disk((0, 0.0, 0.1), 0.09, 0.06, lambda c, n: "#e8e4d2", seg=7, name="seda"))
    for k in range(6):
        a = k * math.pi / 3
        parts.append(cone((0.20 * math.sin(a), 0.28 * math.cos(a), 0.05), 0.03, 0.07, lambda c, n: "#3f4d24", seg=4,
                          tilt=(0.4 * math.sin(a), 0.4 * math.cos(a))))
    return join(parts + handle("#3b2d1c"), "shield")


def troll():
    outline = [(-0.36, 0.46), (-0.18, 0.5), (0.18, 0.5), (0.36, 0.46), (0.38, 0.1), (0.34, -0.3), (0.16, -0.48),
               (-0.16, -0.48), (-0.34, -0.3), (-0.38, 0.1)]
    HIDE = ["#7a5a3c", "#6a4c31", "#8a6a47"]
    parts = [body(outline, 0.06, 0.06, 3, lambda c, n: HIDE[(int((c.x + 0.4) * 6) + int((c.y + 0.5) * 6)) % 3])]
    parts.append(rim(outline, 0.08, 0.035, lambda c, n: "#4d4a46", out=0.02))
    for sx in (-1, 1):
        parts.append(cone((sx * 0.3, 0.42, 0.04), 0.05, 0.2, lambda c, n: "#ece3c8", seg=5, tilt=(sx * 0.5, 0.9), name="presa"))
        parts.append(cone((sx * 0.32, -0.05, 0.04), 0.04, 0.14, lambda c, n: "#ece3c8", seg=5, tilt=(sx * 0.7, 0.0), name="presa"))
    parts.append(slab((0, 0.0, 0.05), (0.7, 0.07, 0.03), lambda c, n: "#4d4a46", name="faixa"))
    parts.append(slab((0, 0.0, 0.05), (0.07, 0.95, 0.03), lambda c, n: "#4d4a46", name="faixa2"))
    parts.append(disk((0, 0.0, 0.07), 0.09, 0.07, lambda c, n: "#8d8a85", seg=6, name="boss"))
    return join(parts + handle(), "shield")


def runic():
    outline = [(0.0, 0.5), (0.2, 0.46), (0.34, 0.3), (0.34, 0.0), (0.24, -0.26), (0.0, -0.5), (-0.24, -0.26), (-0.34, 0.0),
               (-0.34, 0.3), (-0.2, 0.46)]
    parts = [body(outline, 0.07, 0.05, 4, lambda c, n: "#34408a" if abs(c.x) + abs(c.y - 0.05) * 0.8 > 0.12 else "#2a336e", ridge=0.02)]
    parts.append(rim(outline, 0.06, 0.03, lambda c, n: "#c5ccd8"))
    glow = lambda c, n: "#62f4ff"
    # runa: losango + traços brilhantes
    parts.append(slab((0, 0.05, 0.1), (0.07, 0.34, 0.025), glow, name="runa"))
    parts.append(slab((0, 0.05, 0.1), (0.24, 0.06, 0.025), glow, name="runa"))
    parts.append(slab((0, 0.05, 0.1), (0.07, 0.24, 0.03), glow, rot=math.pi / 4, name="runa"))
    parts.append(slab((0, 0.05, 0.1), (0.07, 0.24, 0.03), glow, rot=-math.pi / 4, name="runa"))
    for sy in (0.33, -0.22):
        parts.append(slab((0, sy, 0.075), (0.14, 0.03, 0.02), glow, name="runa"))
    return join(parts + handle("#2b2236"), "shield")


def dragon():
    outline = [(-0.30, 0.38), (-0.2, 0.5), (-0.1, 0.4), (0.0, 0.46), (0.1, 0.4), (0.2, 0.5), (0.30, 0.38), (0.36, 0.1),
               (0.28, -0.22), (0.12, -0.42), (0.0, -0.5), (-0.12, -0.42), (-0.28, -0.22), (-0.36, 0.1)]
    RED = ["#b42d22", "#9a241b", "#c43a2c"]
    parts = [body(outline, 0.09, 0.05, 5, lambda c, n: RED[int((0.5 - c.y) * 9) % 3] if True else RED[0], ridge=0.03)]
    parts.append(rim(outline, 0.065, 0.035, lambda c, n: "#e0b043", out=0.016))
    parts.append(disk((0, 0.04, 0.115), 0.1, 0.07, lambda c, n: "#e8b947", seg=8, name="olho"))
    parts.append(disk((0, 0.04, 0.17), 0.045, 0.03, lambda c, n: "#2a0f0c", seg=6, name="pupila"))
    for sx in (-1, 1):
        parts.append(cone((sx * 0.27, 0.40, 0.05), 0.04, 0.16, lambda c, n: "#ece0b8", seg=5, tilt=(sx * 0.5, 0.8), name="chifre"))
        for sy in (0.15, -0.12):
            parts.append(cone((sx * (0.3 - abs(sy) * 0.2), sy, 0.05), 0.03, 0.09, lambda c, n: "#e0b043", seg=4, tilt=(sx * 0.8, 0), name="espinho"))
    return join(parts + handle("#3a1c14"), "shield")


MODELS = {"iron": iron, "marsh": marsh, "troll": troll, "runic": runic, "dragon": dragon}


def preview(ob, path, sid):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.color_type = "VERTEX"
    sc.render.resolution_x = sc.render.resolution_y = 400
    sc.world = sc.world or bpy.data.worlds.new("W")
    sc.world.color = (0.3, 0.34, 0.28)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 1.3
    sc.camera = cam
    for ang, nm in ((0, "frente"), (50, "tres")):
        a = math.radians(ang)
        cam.location = Vector((math.sin(a) * 4, -math.cos(a) * 0.0 + 0.0, 0.0)) + Vector((0, 0, 4 * math.cos(a)))
        cam.rotation_euler = (0, a, 0)
        sc.render.filepath = os.path.join(path, f"{sid}_{nm}.png")
        bpy.ops.render.render(write_still=True)
    cam.location = (0, 0, 0)
    bpy.data.objects.remove(cam)


os.makedirs(OUT, exist_ok=True)
for sid, fn in MODELS.items():
    if ONLY and sid not in ONLY:
        continue
    ob = fn()
    if PREVIEW:
        preview(ob, PREVIEW, sid)
    export(ob, sid)
    bpy.data.objects.remove(ob)

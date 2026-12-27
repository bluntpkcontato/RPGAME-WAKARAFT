"""Cajado do Arcanista: madeira torcida, couro no punho, garras douradas e cristal azul.

As coordenadas já são as do Godot (export_yup=False): +Y sobe até o cristal e a origem é
o meio do punho. O raio do cabo (0.0215) é o do punho fechado (hero_grip_hand.py).

blender -b -P tools/blender/arcanist_staff.py
"""
import math
import os

import bmesh
import bpy
from mathutils import Vector

PROJECT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(PROJECT, "assets", "weapons", "arcanist_staff.glb")

BOTTOM = -0.86    # onde a madeira acaba embaixo (depois vem a ponteira)
TOP = 0.60        # onde a madeira acaba em cima (depois vem a cabeça)
CRYSTAL_Y = 0.76  # meio do cristal (o jogo solta os poderes daqui)


def srgb(c):
    return [((v / 255.0) / 12.92 if v / 255.0 <= 0.04045 else (((v / 255.0) + 0.055) / 1.055) ** 2.4) for v in c] + [1.0]


def material(name, color, rough=0.6, glow=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    node = m.node_tree.nodes["Principled BSDF"]
    node.inputs["Base Color"].default_value = srgb(color)
    node.inputs["Roughness"].default_value = rough
    node.inputs["Metallic"].default_value = 0.0
    if glow > 0.0:
        node.inputs["Emission Color"].default_value = srgb(color)
        node.inputs["Emission Strength"].default_value = glow
    return m


bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete()
WOOD = material("Mat_StaffWood", (104, 66, 42))
LEATHER = material("Mat_StaffGrip", (112, 38, 30))
GOLD = material("Mat_StaffGold", (206, 164, 72), 0.4)
CRYSTAL = material("Mat_StaffCrystal", (86, 200, 240), 0.25, 1.0)


def make(name, mat, bm, smooth=True):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = smooth
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def sweep(name, mat, path, sides=10, smooth=True):
    """path = [(ponto, raio)]: tubo com tampas seguindo os pontos."""
    bm = bmesh.new()
    rings = []
    for i, (p, r) in enumerate(path):
        ahead = path[min(i + 1, len(path) - 1)][0] - path[max(i - 1, 0)][0]
        ahead.normalize()
        side = ahead.orthogonal().normalized() if abs(ahead.x) > 0.9 else (Vector((1, 0, 0)) - ahead * ahead.x).normalized()
        other = ahead.cross(side)
        rings.append([bm.verts.new(p + (side * math.cos(a) + other * math.sin(a)) * r)
                      for a in (math.tau * k / sides for k in range(sides))])
    for a, b in zip(rings, rings[1:]):
        for k in range(sides):
            bm.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    return make(name, mat, bm, smooth)


def V(x, y, z):
    return Vector((x, y, z))


# madeira: reta no punho, ondulada fora dele
shaft = []
for i in range(41):
    y = BOTTOM + (TOP - BOTTOM) * i / 40.0
    away = max(0.0, abs(y) - 0.14)
    wave = min(1.0, away * 5.0) * 0.011
    r = 0.0205 if abs(y) < 0.14 else 0.0205 + 0.006 * min(1.0, max(0.0, y - 0.3) * 4.0) + 0.0025 * math.sin(y * 23.0)
    shaft.append((V(math.sin(y * 9.0) * wave, y, math.cos(y * 7.0) * wave), r))
sweep("Staff_Wood", WOOD, shaft, 9, False)

# couro enrolado no punho
wrap = [(V(0, -0.11 + 0.22 * i / 22.0, 0), 0.0222 + (0.0016 if i % 2 else 0.0)) for i in range(23)]
sweep("Staff_Grip", LEATHER, wrap, 12)


def collar(name, y, r, h):
    sweep(name, GOLD, [(V(0, y - h, 0), r * 0.82), (V(0, y - h * 0.5, 0), r),
                       (V(0, y + h * 0.5, 0), r), (V(0, y + h, 0), r * 0.82)], 14)


collar("Staff_RingLow", -0.125, 0.030, 0.016)
collar("Staff_RingHigh", 0.125, 0.030, 0.016)
collar("Staff_Neck", TOP - 0.02, 0.040, 0.030)
collar("Staff_Cup", TOP + 0.04, 0.050, 0.018)
# ponteira
sweep("Staff_Foot", GOLD, [(V(0, BOTTOM + 0.05, 0), 0.024), (V(0, BOTTOM + 0.02, 0), 0.031),
                           (V(0, BOTTOM - 0.02, 0), 0.024), (V(0, BOTTOM - 0.075, 0), 0.004)], 12)

# garras em meia-lua em volta do cristal (duas grandes de lado, duas curtas na frente e atrás)
for angle, reach, height in ((0.0, 0.135, 0.29), (math.pi, 0.135, 0.29),
                             (math.pi * 0.5, 0.082, 0.17), (math.pi * 1.5, 0.082, 0.17)):
    out = V(math.cos(angle), 0.0, math.sin(angle))
    path = []
    for i in range(15):
        t = i / 14.0
        bulge = math.sin(t * math.pi * 0.86)
        p = V(0, TOP + 0.03 + height * t, 0) + out * (0.030 + reach * bulge * 0.85)
        path.append((p, 0.021 * (1.0 - t) ** 0.55 + 0.003))
    sweep("Staff_Claw", GOLD, path, 8)


def crystal(name, center, radius, up, down):
    bm = bmesh.new()
    top = bm.verts.new(center + V(0, up, 0))
    low = bm.verts.new(center - V(0, down, 0))
    ring = [bm.verts.new(center + V(math.cos(a) * radius, 0, math.sin(a) * radius))
            for a in (math.tau * k / 6 for k in range(6))]
    for k in range(6):
        bm.faces.new((ring[k], top, ring[(k + 1) % 6]))
        bm.faces.new((ring[(k + 1) % 6], low, ring[k]))
    make(name, CRYSTAL, bm, False)


crystal("Staff_Crystal", V(0, CRYSTAL_Y, 0), 0.062, 0.14, 0.10)

# uma malha só, com um material por parte
bpy.ops.object.select_all(action="SELECT")
bpy.context.view_layer.objects.active = bpy.context.scene.collection.objects[0]
bpy.ops.object.join()
bpy.context.view_layer.objects.active.name = "ArcanistStaff"
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_yup=False,
                          export_apply=True, export_animations=False)
me = bpy.context.view_layer.objects.active.data
print("STAFF", OUT, len(me.vertices), "vértices", len(me.polygons), "faces")

"""Punho direito fechado em volta do cabo da espada, com o polegar deitado sobre os dedos.

A mão da escultura não fecha direito (o indicador ficou preso aos ossos do polegar), então
o jogo a troca por esta quando há arma na mão. As coordenadas são as do osso hand.r:
+Y = dedos, -X = lado do polegar (onde sai a lâmina), -Z = palma. O cabo segue
SWORD_GRIP_AT / SWORD_TILT de scripts/player/created_hero_visual.gd.

blender -b -P tools/blender/hero_grip_hand.py
"""
import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector

PROJECT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(PROJECT, "assets", "characters", "hero", "grip_hand_r.glb")

GRIP = Vector((0.005, 0.072, -0.012))   # SWORD_GRIP_AT
TILT = math.radians(14.0)               # SWORD_TILT
GRIP_R = 0.0215                         # meia espessura do cabo já na escala do jogo

bm = bmesh.new()


def V(x, y, z):
    return Vector((x, y, z))


def axis_y(x):
    return GRIP.y - (x - GRIP.x) * math.tan(TILT)


def block(center, size, square=2.6, frame=None):
    """Nuvem de pontos de uma bola 'quadrada' (dedo tem faces, não é salsicha)."""
    out = []
    for i in range(9):
        lat = math.pi * (i / 8.0 - 0.5)
        for j in range(16):
            lon = math.tau * j / 16.0
            d = V(math.cos(lat) * math.cos(lon), math.cos(lat) * math.sin(lon), math.sin(lat))
            k = (abs(d.x) ** square + abs(d.y) ** square + abs(d.z) ** square) ** (-1.0 / square)
            q = V(d.x * k * size[0], d.y * k * size[1], d.z * k * size[2])
            out.append(center + (frame @ q if frame else q))
    return out


def hull(*clouds):
    verts = [bm.verts.new(p) for cloud in clouds for p in cloud]
    res = bmesh.ops.convex_hull(bm, input=verts)
    dead = {g for g in res["geom_interior"] + res["geom_unused"] if isinstance(g, bmesh.types.BMVert)}
    bmesh.ops.delete(bm, geom=list(dead), context="VERTS")


# punho e costas da mão: do pulso (por dentro do antebraço) até a linha dos nós
# Pulso: junta redonda em volta do osso da mão, com a elipse de WRIST_TO de
# scripts/player/created_hero_visual.gd (que afina o antebraço esculpido, já alargado para a mão
# aberta). A mão dobra bastante nas poses: por ser redonda, ela gira dentro do braço sem
# mostrar quina.
WRIST = block(V(-0.004, -0.004, 0.011), (0.0496, 0.046, 0.0416), 2.0)
PALM = block(V(-0.005, 0.026, 0.011), (0.055, 0.020, 0.036), 2.3)
hull(WRIST, PALM)
hull(PALM, block(V(-0.026, 0.048, 0.024), (0.026, 0.016, 0.022)),
     block(V(0.044, 0.034, 0.021), (0.023, 0.016, 0.019)))

# quatro dedos de três falanges: nó, meio, ponta. (y, z) em volta do eixo do cabo.
FINGERS = (  # x no nó, x na ponta, meia largura, tamanho
    (-0.0400, -0.0350, 0.0150, 1.00),
    (-0.0105, -0.0085, 0.0155, 1.06),
    (0.0185, 0.0170, 0.0147, 1.00),
    (0.0455, 0.0410, 0.0130, 0.90),
)
JOINTS = ((-0.026, 0.044), (0.036, 0.037), (0.037, -0.029), (-0.004, -0.041))
for x0, x1, w, k in FINGERS:
    pts = []
    for i, (dy, dz) in enumerate(JOINTS):
        x = x0 + (x1 - x0) * i / 3.0
        # o dedo não aperta o cabo: só o que passa da folga cresce com o tamanho
        pts.append(V(x, axis_y(x) + dy * (1.0 + (k - 1.0) * 0.7), GRIP.z + dz * (1.0 + (k - 1.0) * 0.4)))
    thick = 0.0135 * k
    sizes = (1.06, 1.04, 0.95, 0.80)
    for i in range(3):
        run = (pts[i + 1] - pts[i]).normalized()
        side = V(1, 0, 0)
        up = side.cross(run).normalized()
        frame = Matrix((run.cross(up).normalized(), run, up)).transposed()
        ends = [block(pts[j], (w * sizes[j], thick * sizes[j], thick * sizes[j]), 2.7, frame) for j in (i, i + 1)]
        hull(*ends)
    # nó dos dedos saltado nas costas da mão
    hull(block(pts[0] + V(0, 0.001, 0.0035), (w * 0.80, 0.0135 * k, 0.0125 * k), 2.2))

# polegar: base carnuda, dobra e ponta deitada por cima do indicador e do médio
hull(block(V(-0.034, 0.012, -0.010), (0.022, 0.020, 0.022), 2.2),
     block(V(-0.045, 0.032, -0.042), (0.0185, 0.0185, 0.0185), 2.4))
hull(block(V(-0.045, 0.032, -0.042), (0.0180, 0.0180, 0.0180), 2.4),
     block(V(-0.042, 0.064, -0.071), (0.0165, 0.0160, 0.0150), 2.6))
hull(block(V(-0.042, 0.064, -0.071), (0.0168, 0.0160, 0.0150), 2.6),
     block(V(-0.014, 0.092, -0.070), (0.0145, 0.0140, 0.0120), 2.6))

me = bpy.data.meshes.new("GripHand_R")
bm.to_mesh(me)
bm.free()
ob = bpy.data.objects.new("GripHand_R", me)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete()
bpy.context.scene.collection.objects.link(ob)
bpy.context.view_layer.objects.active = ob
ob.select_set(True)

for kind, settings in (("REMESH", {"mode": "VOXEL", "voxel_size": 0.0019}),
                       ("SMOOTH", {"factor": 0.5, "iterations": 14}),
                       ("DECIMATE", {"ratio": 0.12})):
    mod = ob.modifiers.new(kind.lower(), kind)
    for key, value in settings.items():
        setattr(mod, key, value)
    bpy.ops.object.modifier_apply(modifier=mod.name)

for p in ob.data.polygons:
    p.use_smooth = True
mat = bpy.data.materials.new("Mat_GripSkin")
ob.data.materials.clear()
ob.data.materials.append(mat)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_yup=False,
                          export_apply=True, export_animations=False)
print("GRIP_HAND", OUT, len(ob.data.vertices), "vértices", len(ob.data.polygons), "faces")

"""Olhos do herói Hunyuan: órbita na malha do corpo + peças eye__<id>, tudo no espaço CRU
do hunyuan21_forma.glb (Z para cima, olhando para -Y, altura ~1,99).

1. No script que monta o corpo, chamar `carve(obj)` depois do remove_doubles e ANTES do
   decimate e de qualquer escala. Só afunda vértices (não abre buraco na malha).
2. Gerar as peças:
   blender -b -P tools/blender/hunyuan/eyes.py
   -> docs/art/hero_creator/olhos/glb/{padrao,fenda}.glb  (Mat_EyeWhite, Mat_EyeIris, Mat_Pupil)
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

CX, EX, EZ, CY, R = -0.0039, 0.0566, 0.7605, -0.1042, 0.031
A, BUP, BDN = 0.0235, 0.0125, 0.0095      # abertura amendoada
IRIS, PUPIL = 0.57, 0.155                 # raios em fração do raio do globo


def _curve(u):
    return max(0.0, 1.0 - (u / A) ** 2) ** 0.75


def _inside(u, v):
    k = _curve(u)
    return abs(u) < A and -BDN * k < v < BUP * k


def carve(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    total = 0
    for side in (-1, 1):
        x0 = CX + side * EX
        inner = [v for v in bm.verts if v.co.y < CY and _inside(v.co.x - x0, v.co.z - EZ)]
        ring = {e.other_vert(v) for v in inner for e in v.link_edges} - set(inner)
        for v in ring:                      # borda encosta na amêndoa (pálpebra lisa)
            if v.co.y >= CY:
                continue
            u = max(-A, min(A, v.co.x - x0))
            z = EZ + (BUP if v.co.z >= EZ else -BDN) * _curve(u)
            if math.hypot(x0 + u - v.co.x, z - v.co.z) < 0.006:
                v.co.x, v.co.z = x0 + u, z
        for v in inner:
            v.co.y = CY - 0.012             # fica dentro do globo
        total += len(inner)
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    print("HY_EYES órbitas:", total, "vértices afundados")


def _mat(name, rgb, rough=0.2):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Roughness"].default_value = rough
    return m


def _eyeball(bm, uv, side, slit):
    """Esfera com o polo em -Y; índices de material: 0 branco, 1 íris, 2 pupila."""
    c = Vector((CX + side * EX, CY, EZ))
    yaw = math.radians(4 * side)            # olhar levemente para fora
    lats = [2.5 * i for i in range(1, 17)] + [50, 70, 90, 120, 150]
    if not slit:
        lats = sorted(set(lats) | {math.degrees(math.asin(PUPIL)), math.degrees(math.asin(IRIS))})
    seg = 64

    def point(lat, i):
        t, p = math.radians(lat), 2 * math.pi * i / seg
        q = Vector((math.sin(t) * math.cos(p), -math.cos(t), math.sin(t) * math.sin(p))) * R
        return q

    def place(q):
        return c + Vector((q.x * math.cos(yaw) - q.y * math.sin(yaw),
                           q.x * math.sin(yaw) + q.y * math.cos(yaw), q.z))

    front, back = Vector((0, -R, 0)), Vector((0, R, 0))
    local = {}

    def vert(q):
        v = bm.verts.new(place(q))
        local[v] = q
        return v

    vf, vb = vert(front), vert(back)
    rings = [[vert(point(lat, i)) for i in range(seg)] for lat in lats]
    faces = [(vf, rings[0][(i + 1) % seg], rings[0][i]) for i in range(seg)]
    for a, b in zip(rings, rings[1:]):
        faces += [(a[i], a[(i + 1) % seg], b[(i + 1) % seg], b[i]) for i in range(seg)]
    faces += [(rings[-1][i], rings[-1][(i + 1) % seg], vb) for i in range(seg)]
    for fv in faces:
        f = bm.faces.new(fv)
        f.smooth = True
        mid = sum((local[v] for v in fv), Vector()) / len(fv)
        u, w = mid.x / R, mid.z / R
        rad = math.hypot(u, w) if mid.y < 0 else 9.0
        pupil = (u / 0.075) ** 2 + (w / 0.40) ** 2 < 1 if slit else rad < PUPIL
        f.material_index = 2 if (pupil and mid.y < 0) else (1 if rad < IRIS else 0)
        for loop in f.loops:
            q = local[loop.vert]
            loop[uv].uv = (q.x / (2 * R) + 0.5, q.z / (2 * R) + 0.5)


def _lash(bm, bvh, side):
    """Fita escura (tubo afinado) sobre a borda de cima; material 2 (Mat_Pupil)."""
    x0 = CX + side * EX
    n, k = 24, 8
    rings = []
    for i in range(n):
        u = -A * 1.02 + 2.04 * A * i / (n - 1)
        z = EZ + BUP * _curve(u) + 0.0008
        hit = bvh.ray_cast(Vector((x0 + u, -5, z + 0.0025)), Vector((0, 1, 0)))[0]
        y = (hit.y if hit else CY - R) - 0.0004
        outer = (u * side) / A              # mais grosso no canto de fora
        rad = 0.0019 * (0.35 + 0.65 * (1 - min(1.0, abs(outer - 0.35) / 1.35)))
        rings.append([bm.verts.new((x0 + u, y + rad * math.cos(2 * math.pi * j / k),
                                    z + rad * math.sin(2 * math.pi * j / k))) for j in range(k)])
    faces = [(a[j], b[j], b[(j + 1) % k], a[(j + 1) % k]) for a, b in zip(rings, rings[1:]) for j in range(k)]
    faces += [tuple(rings[0]), tuple(reversed(rings[-1]))]
    for fv in faces:
        f = bm.faces.new(fv)
        f.material_index = 2


def build(name, bvh, slit):
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    for side in (-1, 1):
        _eyeball(bm, uv, side, slit)
        _lash(bm, bvh, side)
    bm.normal_update()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for mat in (_mat("Mat_EyeWhite", (0.82, 0.80, 0.77)),
                _mat("Mat_EyeIris", (0.16, 0.06, 0.015)),
                _mat("Mat_Pupil", (0.008, 0.005, 0.004))):
        me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def main():
    """Exporta as peças e confere com o corpo reduzido a 30 mil triângulos."""
    project = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
    art = os.path.join(project, "docs", "art", "hero_creator")
    out = os.path.join(art, "olhos", "glb")
    os.makedirs(out, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    bpy.ops.import_scene.gltf(filepath=os.path.join(art, "triposr_teste", "hunyuan21_forma.glb"))
    body = [o for o in bpy.data.objects if o.type == "MESH"][0]
    mw = body.matrix_world.copy()
    body.parent = None
    body.data.transform(mw)
    body.matrix_world.identity()
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(body.data)
    bm.free()
    # posição dos cílios sai da malha original (antes de afundar a órbita)
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bvh = BVHTree.FromBMesh(bm)
    eyes = {n: build(n, bvh, slit) for n, slit in (("padrao", False), ("fenda", True))}
    bm.free()
    for name, ob in eyes.items():
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + ".glb"), use_selection=True)

    carve(body)
    dec = body.modifiers.new("d", "DECIMATE")
    dec.ratio = 30000 / len(body.data.polygons)
    dec.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    bpy.ops.object.modifier_apply(modifier="d")
    body.data.materials.clear()
    body.data.materials.append(_mat("Mat_Skin", (0.62, 0.36, 0.23), 0.7))
    for p in body.data.polygons:
        p.use_smooth = True
    body.data.update()

    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.18, 0.21, 0.26, 1)
    sun = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(55), 0, math.radians(-25))
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 0.31
    scene.collection.objects.link(sun)
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = 560, 420
    target = Vector((CX, CY - R, EZ - 0.005))
    for name, ob in eyes.items():
        for other in eyes.values():
            other.hide_render = other is not ob
        for view, ang in (("frente", 0), ("tres_quartos", 35), ("perfil", 90)):
            a = math.radians(ang)
            cam.location = target + Vector((math.sin(a) * 3, -math.cos(a) * 3, 0.1))
            cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
            scene.render.filepath = os.path.join(art, "olhos", "render", f"{name}_{view}.png")
            bpy.ops.render.render(write_still=True)
    print("OK")


if __name__ == "__main__":
    main()

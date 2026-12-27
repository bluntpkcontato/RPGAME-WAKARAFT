"""Separa os moradores das fileiras do Tripo (docs/art/incoming_tripo/{lineup,knights}).

Os bonecos se encostam na malha, então o corte reto deixava lascas do vizinho e cortava
pontas. Aqui cada vértice vai para o boneco mais perto andando pela malha (Dijkstra a
partir da coluna do meio de cada um). Saída: um .blend por boneco em altura de jogo, olhando
para -Y, pés em Z=0, e fotos de frente/lado com grade de 10 cm para marcar as juntas.

blender -b -P tools/blender/tripo_npc_cut.py -- pasta_saida
"""
import glob
import heapq
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

GROUPS = (("lineup", ["smith", "armored_guard", "mage", "green_hood"]),
          ("knights", ["royal_guard", "king", "royal_halberd", "royal_crossbow"]))
SCALE = 3.2


def split(o, names):
    me = o.data
    bm = bmesh.new()
    bm.from_mesh(me)
    # Vértices repetidos nas costuras da UV: junta por posição só para medir distância.
    key = {}
    for v in bm.verts:
        key.setdefault(tuple(round(c, 5) for c in v.co), []).append(v.index)
    node = {}
    for i, group in enumerate(key.values()):
        for vi in group:
            node[vi] = i
    pos = {node[v.index]: v.co.copy() for v in bm.verts}
    adj = {}
    for e in bm.edges:
        a, b = node[e.verts[0].index], node[e.verts[1].index]
        d = (pos[a] - pos[b]).length
        adj.setdefault(a, []).append((b, d))
        adj.setdefault(b, []).append((a, d))
    # Uma busca por boneco: sair da faixa dele custa 6 vezes mais (a besta passa da faixa
    # do vizinho, mas está mais perto do dono que da mão do outro).
    owner, cost = {}, {}
    width = 1.0 / len(names)
    for i in range(len(names)):
        cx = -0.5 + (i + 0.5) * width
        best = {n: 0.0 for n, p in pos.items() if abs(p.x - cx) < 0.03 and 0.20 < p.z < 0.40}
        heap = [(0.0, n) for n in best]
        heapq.heapify(heap)
        while heap:
            d, n = heapq.heappop(heap)
            if d > best.get(n, 1e9):
                continue
            for m, w in adj.get(n, []):
                if abs((pos[n].x + pos[m].x) * 0.5 - cx) > width * 0.5:
                    w *= 6.0
                if d + w < best.get(m, 1e9):
                    best[m] = d + w
                    heapq.heappush(heap, (d + w, m))
        for n, d in best.items():
            if d < cost.get(n, 1e9):
                cost[n] = d
                owner[n] = i
    faces = {i: [] for i in range(len(names))}
    for f in bm.faces:
        votes = [owner.get(node[v.index], -1) for v in f.verts]
        faces[max(set(votes), key=votes.count)].append(f.index)
    # Pedaço solto dentro de um boneco (ponta da besta, lasca do braço do vizinho) vai para
    # o boneco que tem o vértice mais perto dele, fora este.
    from mathutils.kdtree import KDTree
    bm.faces.ensure_lookup_table()
    for _ in range(3):
        trees = {}
        for i, ids in faces.items():
            pts = [bm.faces[f].calc_center_median() for f in ids]
            tree = KDTree(len(pts))
            for k, p in enumerate(pts):
                tree.insert(p, k)
            tree.balance()
            trees[i] = tree
        moved = 0
        for i, ids in list(faces.items()):
            parent = {}
            def find(x):
                while parent.setdefault(x, x) != x:
                    parent[x] = parent[parent[x]]
                    x = parent[x]
                return x
            for f in ids:
                ns = [node[v.index] for v in bm.faces[f].verts]
                for n in ns[1:]:
                    parent[find(n)] = find(ns[0])
            parts = {}
            for f in ids:
                parts.setdefault(find(node[bm.faces[f].verts[0].index]), []).append(f)
            main = max(parts.values(), key=len)
            for part in parts.values():
                if part is main or len(part) > 0.25 * len(main):
                    continue
                c = sum((bm.faces[f].calc_center_median() for f in part), Vector()) / len(part)
                other = min((j for j in faces if j != i), key=lambda j: trees[j].find(c)[2])
                if trees[other].find(c)[2] < trees[i].find(c)[2] + 0.02 or True:
                    for f in part:
                        faces[i].remove(f)
                    faces[other] += part
                    moved += len(part)
        print("SOLTOS", moved)
        if moved == 0:
            break
    return faces


def build(o, name, face_ids, slot, count):
    src = o.data
    polys = [src.polygons[i] for i in face_ids]
    used = sorted({vi for p in polys for vi in p.vertices})
    remap = {vi: j for j, vi in enumerate(used)}
    me = bpy.data.meshes.new(name)
    me.from_pydata([src.vertices[vi].co.copy() for vi in used], [], [[remap[vi] for vi in p.vertices] for p in polys])
    for mat in src.materials:
        me.materials.append(mat)
    for layer in src.uv_layers:
        uv = me.uv_layers.new(name=layer.name)
        for face, orig in zip(me.polygons, polys):
            for a, b in zip(face.loop_indices, orig.loop_indices):
                uv.data[a].uv = layer.data[b].uv
    for face, orig in zip(me.polygons, polys):
        face.material_index = orig.material_index
        face.use_smooth = orig.use_smooth
    cx = -0.5 + (slot + 0.5) / count
    for v in me.vertices:
        v.co = Vector(((v.co.x - cx) * SCALE, v.co.y * SCALE, v.co.z * SCALE))
    zs = [v.co.z for v in me.vertices]
    feet = [v.co for v in me.vertices if v.co.z < min(zs) + 0.25]
    c = Vector(((min(p.x for p in feet) + max(p.x for p in feet)) / 2, (min(p.y for p in feet) + max(p.y for p in feet)) / 2, min(zs)))
    for v in me.vertices:
        v.co -= c
    me.update()
    return me


def shoot(obj, path):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "FLAT"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x, sc.render.resolution_y = 500, 560
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 2.2
    sc.collection.objects.link(cam)
    sc.camera = cam
    grid = bpy.data.meshes.new("grid")
    verts, edges = [], []
    for i in range(23):
        for a, b in (((-1.1 + i * 0.1, 0, 0), (-1.1 + i * 0.1, 0, 2.2)), ((-1.1, 0, i * 0.1), (1.1, 0, i * 0.1))):
            verts += [a, b]
            edges.append((len(verts) - 2, len(verts) - 1))
    grid.from_pydata(verts, edges, [])
    g = bpy.data.objects.new("grid", grid)
    sc.collection.objects.link(g)
    mod = g.modifiers.new("w", "WIREFRAME")
    mod.thickness = 0.004
    for tag, rot in (("front", 0.0), ("side", math.pi / 2)):
        g.rotation_euler = (0, 0, rot)
        g.location = (0, 0.6, 0) if tag == "front" else (-0.6, 0, 0)
        cam.location = (0, -5, 1.1) if tag == "front" else (5, 0, 1.1)
        cam.rotation_euler = (math.pi / 2, 0, 0 if tag == "front" else math.pi / 2)
        sc.render.filepath = f"{path}_{tag}.png"
        bpy.ops.render.render(write_still=True)


def main():
    out = sys.argv[sys.argv.index("--") + 1]
    os.makedirs(out, exist_ok=True)
    for cat, names in GROUPS:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.fbx(filepath=glob.glob(f"docs/art/incoming_tripo/{cat}/*.fbx")[0])
        o = next(x for x in bpy.data.objects if x.type == "MESH")
        for img in bpy.data.images:
            if img.filepath and not img.packed_file:
                try:
                    img.pack()
                except RuntimeError:
                    pass
        parts = split(o, names)
        for slot, name in enumerate(names):
            me = build(o, name, parts[slot], slot, len(names))
            for x in list(bpy.data.objects):
                if x.name in ("Cam", "grid") or x.type == "MESH" and x.name != o.name:
                    bpy.data.objects.remove(x)
            obj = bpy.data.objects.new(name, me)
            bpy.context.scene.collection.objects.link(obj)
            o.hide_render = True
            zs = [v.co.z for v in me.vertices]
            print("CUT", name, len(me.vertices), len(me.polygons), "altura", round(max(zs), 3), "x", round(min(v.co.x for v in me.vertices), 2), round(max(v.co.x for v in me.vertices), 2))
            shoot(obj, f"{out}/{name}")
            o.hide_viewport = True
            bpy.ops.wm.save_as_mainfile(filepath=f"{out}/{name}.blend", copy=True)


main()

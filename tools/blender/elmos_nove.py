"""Monta no Blender os nove elmos de tools/pintar_armaduras/elmos.py e exporta com o esqueleto do herói.
    blender -b -P tools/blender/elmos_nove.py -- [set ...]
"""
import glob
import math
import os
import sys

import bmesh
import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fit_tripo_armors as fit  # noqa: E402

SRC = os.path.join(fit.PROJECT, "tools", "pintar_armaduras", "src")
want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
rig = fit.load_hero_state()[0]   # abre o herói uma vez só: é a parte demorada
for path in sorted(glob.glob(os.path.join(SRC, "elmo_*.npz"))):
    sid = os.path.basename(path)[5:-4]
    if want and sid not in want:
        continue
    d = np.load(path)
    name = f"helm__elmo_{sid}"
    me = bpy.data.meshes.new(name)
    me.from_pydata([(float(x), float(-z), float(y)) for x, y, z in d["V"]], [], [tuple(map(int, t)) for t in d["T"]])
    uv = me.uv_layers.new(name="UVMap")
    for lp in me.loops:
        u, v = d["U"][lp.vertex_index]
        uv.data[lp.index].uv = (float(u), 1.0 - float(v))
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0003)
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:   # quina só onde o relevo vira de verdade
        e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(0.0) < math.radians(32)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(bpy.data.materials.get("Mat_ArmorTex") or bpy.data.materials.new("Mat_ArmorTex"))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.vertex_groups.new(name="head").add(list(range(len(me.vertices))), 1.0, "REPLACE")
    ob.parent = rig
    ob.modifiers.new("Armature", "ARMATURE").object = rig
    fit.export_glb(rig, ob, os.path.join(fit.OUTFITS_DIR, name + ".glb"))

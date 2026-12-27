"""Os 9 sets do Tripo (docs/art/hero_creator/roupas/<id>/tripo_figura.glb) com o encaixe de
fit_tripo_armors.py: malha original leve, UV preservado, sem alisar as placas.
A pintura vem de tools/pintar_armaduras (outfits/tex/nove_sets.jpg).

    blender -b -P tools/blender/fit_nove_sets.py -- [set ...]
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fit_tripo_armors as fit  # noqa: E402

ALL = ["sombrio", "carmesim", "safira", "musgo", "violeta", "pelagem", "real", "noturno", "andarilho"]
# frações da figura SEM cabeça e sem mãos (0 = chão, 1 = gola)
F = {
    "top": 1.02, "neck": 1.0, "neck_half": 0.09, "helm_half": 0.0,
    "chest_half": 0.125, "arm_inner": 0.13, "waist_half": 0.235,
    "belt": 0.615, "elbow": 0.695, "wrist": 0.52, "fingers": 0.47,
    "crotch": 0.45, "knee": 0.285, "cuff": 0.095,
}


def load_figure(glb, _island, _flip, name, mat_name):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=glb)
    new = [o for o in bpy.data.objects if o not in before]
    src = next(o for o in new if o.type == "MESH")
    me = src.data.copy()
    me.transform(src.matrix_world)
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    while me.color_attributes:
        me.color_attributes.remove(me.color_attributes[0])
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    n0 = len(bm.faces)
    # tripo_pick.py subdividiu sem mudar a forma: junta de volta os triângulos no mesmo plano
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(0.6), verts=bm.verts, edges=bm.edges, delimit={"UV"})
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    lo = [min(v.co[k] for v in bm.verts) for k in range(3)]
    hi = [max(v.co[k] for v in bm.verts) for k in range(3)]
    s = 1.0 / (hi[2] - lo[2])
    bmesh.ops.transform(bm, verts=bm.verts, matrix=Matrix.Scale(s, 4) @ Matrix.Translation(
        -Vector(((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]))))
    fit.log(name, "faces", n0, "->", len(bm.faces))
    bm.to_mesh(me)
    bm.free()
    me.materials.clear()
    old = bpy.data.materials.get(mat_name)
    if old:
        old.name = mat_name + "_old"
    me.materials.append(bpy.data.materials.new(mat_name))
    for p in me.polygons:
        p.material_index = 0
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob, 1.0


fit.extract_island_mesh = load_figure
_cut_piece = fit.cut_piece


def cut_straight(ob, H, keep, **kw):
    """Risca a malha nas alturas de corte antes de separar as peças: cinto e barra ficam retos, sem serrilhado."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for f in (F["cuff"] - 0.018, F["cuff"] + 0.012, F["belt"] - 0.015, F["belt"] + 0.018):
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-5,
                               plane_co=(0, 0, f * H), plane_no=(0, 0, 1))
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    return _cut_piece(ob, H, keep, **kw)


fit.cut_piece = cut_straight


def dump_neck(path):
    """Pele do pescoço (região 2) para compose.py empurrar a gola para fora dela."""
    import numpy as np
    _rig, _body, cos, polys, regs, _w = fit.load_hero_state()
    ids = [k for k, r in enumerate(regs) if r in (1, 2, 3)]
    p, n = [], []
    for k in ids:
        v = [Vector(cos[i]) for i in polys[k]]
        c = sum(v, Vector()) / len(v)
        nn = (v[1] - v[0]).cross(v[2] - v[0])
        if c.z > 1.3 and nn.length > 1e-9:
            p.append((c.x, c.z, -c.y))
            nn.normalize()
            n.append((nn.x, nn.z, -nn.y))
    np.savez(path, p=np.array(p, "f4"), n=np.array(n, "f4"))

if __name__ == "__main__":
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if want and want[0] == "pescoco":
        dump_neck(want[1])
        sys.exit(0)
    for set_id in want or ALL:
        cfg = {"island": 0, "flip": False, "mat_name": "Mat_ArmorTex", "F": F,
               "gancho_fixo": True, "mistura_pernas": 0.075, "sem_mao": True, "aba_half": 0.182, "sx_max": 1.76}
        glb = os.path.join(fit.PROJECT, "docs", "art", "hero_creator", "roupas", set_id, "tripo_figura.glb")
        for build in (fit.build_top, fit.build_bottom, fit.build_gloves, fit.build_feet):
            build(set_id, cfg, glb)

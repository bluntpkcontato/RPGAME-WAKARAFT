"""Recorta, encaixa e exporta as 2 novas armaduras Tripo (Dragão Espiritual e Ferro Nova)
no corpo atual do herói (SK_Hero_Tripo.blend), preservando 100% da textura UV.

O FBX tools/blender/source/armored_knight/*.fbx traz duas ilhas desconexas:
  - Ilha 0 (X < 0, olhando -Y): dragao_espiritual (Dragão Espiritual verde-jade)
  - Ilha 1 (X > 0, olhando +Y): ferro             (Armadura de Ferro Nova aço-azulado)

Gera os 10 GLBs modulares em assets/characters/hero/outfits/:
  {helm,top,gloves,bottom,feet}__{dragao_espiritual,ferro}.glb

Uso:
    blender -b -P tools/blender/fit_tripo_armors.py
"""
import glob
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.interpolate import poly_3d_calc

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(HERE, "hunyuan"))
import armor_cut as ac  # noqa: E402

SRC_BLEND = os.path.join(PROJECT, "tools", "blender", "source", "SK_Hero_Tripo.blend")
KNIGHT_DIR = os.path.join(PROJECT, "tools", "blender", "source", "armored_knight")
OUTFITS_DIR = os.path.join(PROJECT, "assets", "characters", "hero", "outfits")
LOOK = {"body_masculine": 1.0, "shoulders_wide": 0.8, "body_muscular": 0.3}

# Alturas em fração da figura (0 = chão, 1 = topo), medidas nas ilhas reais
SETS = {
    "dragao_espiritual": {
        "island": 0,
        "flip": False,
        "mat_name": "Mat_ArmorSpirit",
        "F": {
            "top": 0.815, "neck": 0.775, "neck_half": 0.090, "helm_half": 0.130,
            "chest_half": 0.145, "arm_inner": 0.145, "waist_half": 0.158,
            "belt": 0.515, "elbow": 0.595, "wrist": 0.440, "fingers": 0.310,
            "crotch": 0.395, "knee": 0.255, "cuff": 0.105,
        },
        "helm_room": 1.15,
    },
    "ferro": {
        "island": 1,
        "flip": True,
        "mat_name": "Mat_ArmorTex",
        "F": {
            "top": 0.825, "neck": 0.795, "neck_half": 0.088, "helm_half": 0.115,
            "chest_half": 0.142, "arm_inner": 0.142, "waist_half": 0.155,
            "belt": 0.515, "elbow": 0.595, "wrist": 0.445, "fingers": 0.320,
            "crotch": 0.400, "knee": 0.260, "cuff": 0.105,
        },
        "helm_room": 1.14,
    },
}


def log(*a):
    print("TRIPO_ARMOR", *a, flush=True)


def extract_island_mesh(fbx_path, island_idx, flip, name, mat_name):
    """Importa o FBX, isola a ilha escolhida, alinha frente em -Y e pés em Z=0, preserva UV + textura."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=fbx_path)
    new = [o for o in bpy.data.objects if o not in before]
    src = next(o for o in new if o.type == "MESH")
    for o in new:
        if o is not src:
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.context.view_layer.objects.active = src
    bpy.ops.object.select_all(action="DESELECT")
    src.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Encontra a textura basecolor do FBX
    tex_img = None
    for m in src.data.materials:
        if m and m.use_nodes:
            for node in m.node_tree.nodes:
                if node.type == "TEX_IMAGE" and node.image is not None:
                    tex_img = node.image
                    break
    if tex_img is None:
        jpgs = glob.glob(os.path.join(KNIGHT_DIR, "**", "*basecolor*.jpg"), recursive=True)
        if jpgs:
            tex_img = bpy.data.images.load(jpgs[0])
    if tex_img and not tex_img.packed_file:
        try:
            tex_img.pack()
        except RuntimeError:
            pass

    bm = bmesh.new()
    bm.from_mesh(src.data)
    seen, isls = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        st, isl = [v], []
        seen.add(v)
        while st:
            x = st.pop()
            isl.append(x)
            for e in x.link_edges:
                o = e.other_vert(x)
                if o not in seen:
                    seen.add(o)
                    st.append(o)
        isls.append(isl)
    isls.sort(key=len, reverse=True)
    keep_set = set(isls[island_idx])
    drop = [v for v in bm.verts if v not in keep_set]
    bmesh.ops.delete(bm, geom=drop, context="VERTS")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    # Centraliza e orienta frente em -Y, pés em Z=0
    pts = [v.co.copy() for v in bm.verts]
    cx = (min(p.x for p in pts) + max(p.x for p in pts)) * 0.5
    cy = (min(p.y for p in pts) + max(p.y for p in pts)) * 0.5
    z0 = min(p.z for p in pts)
    for v in bm.verts:
        x = v.co.x - cx
        y = v.co.y - cy
        if flip:
            x, y = -x, -y
        v.co = Vector((x, y, v.co.z - z0))

    H = max(v.co.z for v in bm.verts)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    bpy.data.objects.remove(src, do_unlink=True)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)

    # Material limpo com nome exato reconhecido por created_hero_visual.gd
    old = bpy.data.materials.get(mat_name)
    if old:
        old.name = mat_name + "_old"
    mat = bpy.data.materials.new(mat_name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    if tex_img is not None:
        tex_node = nt.nodes.new("ShaderNodeTexImage")
        tex_node.image = tex_img
        nt.links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.55
    me.materials.clear()
    me.materials.append(mat)
    for p in me.polygons:
        p.material_index = 0
        p.use_smooth = True
    me.update()
    return ob, H


def cut_piece(ob, H, keep, min_share=0.05, smooth_passes=4):
    """Recorta a peça pela função keep(co, f, ax) mantendo UV e alisando a borda sem destruir low-poly."""
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    # Mantém faces cujo centro ou maioria dos vértices está dentro (evita buracos em malha low-poly!)
    dead_faces = [f for f in bm.faces if not keep(f.calc_center_median(), f.calc_center_median().z / H, abs(f.calc_center_median().x) / H)]
    bmesh.ops.delete(bm, geom=dead_faces, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")

    seen, islands = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        st, isl = [v], []
        seen.add(v)
        while st:
            x = st.pop()
            isl.append(x)
            for e in x.link_edges:
                o = e.other_vert(x)
                if o not in seen:
                    seen.add(o)
                    st.append(o)
        islands.append(isl)
    if islands:
        big = max(len(i) for i in islands)
        drop = [v for i in islands if len(i) < big * min_share for v in i]
        if drop:
            bmesh.ops.delete(bm, geom=drop, context="VERTS")
    ac.clean_cut_border(bm, passes=smooth_passes, min_share=min_share)
    bm.to_mesh(me)
    bm.free()
    me.update()
    me.set_sharp_from_angle(angle=math.radians(38))
    return ob


def load_hero_state():
    bpy.ops.wm.open_mainfile(filepath=SRC_BLEND)
    rig = bpy.data.objects["HB_Rig"]
    body = bpy.data.objects["Body"]
    rig.animation_data_clear()
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    keys = body.data.shape_keys.key_blocks
    base = [v.co.copy() for v in body.data.vertices]
    bcos = [c.copy() for c in base]
    for kb in keys[1:]:
        kb.value = LOOK.get(kb.name, 0.0)
        if kb.value:
            for i, d in enumerate(kb.data):
                bcos[i] += (d.co - base[i]) * kb.value
    polys = [tuple(p.vertices) for p in body.data.polygons]
    col = body.data.color_attributes["Region"]
    regs = [sum(1 << b for b in range(4) if col.data[p.loop_indices[0]].color[b] > 0.5) for p in body.data.polygons]
    gnames = {vg.index: vg.name for vg in body.vertex_groups}
    weights = [{gnames[x.group]: x.weight for x in v.groups if x.weight > 0.001} for v in body.data.vertices]
    return rig, body, bcos, polys, regs, weights


def skin_pts(bcos, polys, regs, wanted, side=0):
    ids = {i for k, r in enumerate(regs) if r in wanted for i in polys[k]}
    if side != 0:
        return [bcos[i] for i in ids if bcos[i].x * side > 0]
    return [bcos[i] for i in ids]


def transfer_weights(ob, rig, body, bcos, polys, regs, weights, tree_fn):
    ob.vertex_groups.clear()
    groups = {vg.name: ob.vertex_groups.new(name=vg.name) for vg in body.vertex_groups}
    for i, v in enumerate(ob.data.vertices):
        tree, ids = tree_fn(i, v.co)
        loc, _n, fi, _d = tree.find_nearest(v.co)
        poly = polys[ids[fi]]
        acc = {}
        for k, f in zip(poly, poly_3d_calc([bcos[k] for k in poly], loc)):
            for name, w in weights[k].items():
                acc[name] = acc.get(name, 0.0) + w * f
        # Polygon interpolation can extrapolate near a cut elbow. Negative
        # contributions must never cancel the normalization denominator.
        top = sorted(((name, max(0.0, w)) for name, w in acc.items() if w > 0.00001), key=lambda kv: -kv[1])[:4]
        tot = sum(w for _, w in top) or 1.0
        for name, w in top:
            groups[name].add([i], w / tot, "REPLACE")
    ob.parent = rig
    ob.modifiers.new("Armature", "ARMATURE").object = rig


def export_glb(rig, ob, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in (rig, ob):
        o.hide_set(False)
        o.hide_viewport = False
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_animations=False,
        export_skins=True,
        export_morph=False,
        export_def_bones=True,
        export_image_format="JPEG",
    )
    log("exportado", os.path.basename(path), os.path.getsize(path) // 1024, "KB",
        "verts", len(ob.data.vertices), "faces", len(ob.data.polygons))


def centroid(pts):
    return sum(pts, Vector()) / max(len(pts), 1)


def ring_center(pts, z, h):
    sel = []
    while len(sel) < 6 and h < 0.5:
        sel = [p for p in pts if abs(p.z - z) < h]
        h *= 1.4
    return centroid(sel) if sel else centroid(pts)


def tube_radius(pts, a, b, q=0.85):
    ax = (b - a).normalized()
    L = max((b - a).length, 1e-5)
    ds = sorted(((p - a) - ax * (p - a).dot(ax)).length for p in pts if 0.08 < (p - a).dot(ax) / L < 0.92)
    return ds[int(len(ds) * q)] if ds else 0.04


def skin_axis(pts, b0, b1):
    ax = b1 - b0
    L = max(ax.length, 1e-5)
    ax = ax / L
    us = [((p - b0).dot(ax) / L, p) for p in pts]
    c0 = centroid([p for u, p in us if 0.05 < u < 0.35] or pts)
    c1 = centroid([p for u, p in us if 0.65 < u < 0.95] or pts)
    d = (c1 - c0).normalized() if (c1 - c0).length > 1e-5 else ax
    return c0 + d * (b0 - c0).dot(d), c0 + d * (b1 - c0).dot(d)


def smooth_list(vals, passes=4):
    for _ in range(passes):
        vals = [(vals[max(i - 1, 0)] + 2 * vals[i] + vals[min(i + 1, len(vals) - 1)]) / 4 for i in range(len(vals))]
    return vals


def piecewise(x, src, dst):
    for i in range(len(src) - 1):
        if x <= src[i + 1] or i == len(src) - 2:
            return dst[i] + (x - src[i]) * (dst[i + 1] - dst[i]) / max(src[i + 1] - src[i], 1e-6)
    return dst[-1]


def build_helm(set_id, cfg, fbx_path):
    rig, body, bcos, polys, regs, _w = load_hero_state()
    F = cfg["F"]
    ob, H = extract_island_mesh(fbx_path, cfg["island"], cfg["flip"], f"helm__{set_id}", cfg["mat_name"])
    cut_piece(ob, H, lambda p, f, ax: f >= F["neck"] - 0.008 and ax < F["helm_half"], min_share=0.5, smooth_passes=3)

    me = ob.data
    g = [v.co.copy() for v in me.vertices]
    head = skin_pts(bcos, polys, regs, (1,))
    core = [c for c in g if c.z < (F["neck"] + 0.13) * H] or g
    span = lambda pts, k: max(p[k] for p in pts) - min(p[k] for p in pts)
    mid = lambda pts, k: (max(p[k] for p in pts) + min(p[k] for p in pts)) * 0.5
    s = max(span(head, 0) / max(span(core, 0), 1e-4), span(head, 1) / max(span(core, 1), 1e-4)) * cfg["helm_room"]
    # Alinha base do elmo ao queixo/nuca com encaixe para baixo (-0.026m) para fechar bem o pescoço
    a0 = Vector((mid(core, 0), mid(core, 1), min(c.z for c in g)))
    b0 = Vector((mid(head, 0), mid(head, 1), min(c.z for c in head) - 0.026))
    for v, c in zip(me.vertices, g):
        v.co = b0 + (c - a0) * s
    me.update()

    ob.vertex_groups.clear()
    ob.vertex_groups.new(name="head").add(list(range(len(me.vertices))), 1.0, "REPLACE")
    ob.parent = rig
    ob.modifiers.new("Armature", "ARMATURE").object = rig
    export_glb(rig, ob, os.path.join(OUTFITS_DIR, f"helm__{set_id}.glb"))


def build_top(set_id, cfg, fbx_path):
    rig, body, bcos, polys, regs, weights = load_hero_state()
    F = cfg["F"]
    ob, H = extract_island_mesh(fbx_path, cfg["island"], cfg["flip"], f"top__{set_id}", cfg["mat_name"])

    def keep_top(p, f, ax):
        if f < F["belt"] - 0.015 or f > F["top"]:
            return False
        # Corta antebraços/luvas fora do tronco sem cortar as abas da cintura (f próximo de belt)
        if f < F["elbow"] - 0.025 and ax > (cfg.get("aba_half", F["waist_half"] + 0.015) if f < F["belt"] + 0.055 else F["chest_half"]):
            return False
        if ax < F["neck_half"]:
            back_lift = 0.014 * max(0.0, min(1.0, p.y / (0.04 * H)))
            t = ax / max(F["neck_half"], 1e-5)
            neck_line = F["neck"] + back_lift + (F["top"] - F["neck"]) * 0.25 * (t * t)
            if f > neck_line:
                return False
        return True

    cut_piece(ob, H, keep_top, min_share=0.05, smooth_passes=4)
    me = ob.data
    g = [v.co.copy() for v in me.vertices]
    cx = (min(c.x for c in g) + max(c.x for c in g)) * 0.5
    g = [Vector((c.x - cx, c.y, c.z)) for c in g]
    gz0, gz1 = min(c.z for c in g), max(c.z for c in g)
    Hg = max(gz1 - gz0, 1e-5)

    neck = rig.data.bones["neck"]
    z_top = neck.head_local.z + 0.095
    z_hem = rig.data.bones["upperleg.l"].head_local.z - 0.045
    sz = (z_top - z_hem) / Hg

    w_arm = F["chest_half"] * H * 0.96
    # Só considera manga/ombreira acima do cotovelo: abas da cintura ficam 100% no tronco!
    sleeve_z_min = (F["elbow"] - 0.04) * H
    sleeve = [abs(c.x) > w_arm and c.z > sleeve_z_min for c in g]
    torso_b = skin_pts(bcos, polys, regs, (3, 4))
    rx, ry, yg, yb = [], [], [], []
    for k in range(10):
        gz = gz0 + Hg * (0.08 + 0.72 * k / 9)
        z = z_hem + (gz - gz0) * sz
        gp = [c for c, sl in zip(g, sleeve) if not sl and abs(c.z - gz) < Hg * 0.06]
        bp = [c for c in torso_b if abs(c.z - z) < 0.05]
        if len(gp) < 4 or len(bp) < 4:
            continue
        rx.append(max(abs(c.x) for c in bp) / max(max(abs(c.x) for c in gp), 1e-4))
        ga, gb_ = min(c.y for c in gp), max(c.y for c in gp)
        ba, bb = min(c.y for c in bp), max(c.y for c in bp)
        ry.append((bb - ba) / max(gb_ - ga, 1e-4))
        yg.append((ga + gb_) * 0.5)
        yb.append((ba + bb) * 0.5)
    rx.sort()
    ry.sort()
    sx = rx[int(len(rx) * 0.75)] * 1.12
    sy = ry[int(len(ry) * 0.75)] * 1.14
    log("escala", set_id, round(sx, 3), round(sy, 3), round(sz, 3))
    sx, sy = min(sx, cfg.get("sx_max", 99.0)), min(sy, cfg.get("sy_max", 99.0))
    cyg, cyb = sum(yg) / len(yg), sum(yb) / len(yb)
    out = [Vector((c.x * sx, (c.y - cyg) * sy + cyb, z_hem + (c.z - gz0) * sz)) for c in g]

    # Alinha ombreiras/mangas ao eixo dos braços do herói
    upper_arm_pts = {1: skin_pts(bcos, polys, regs, (5,), 1), -1: skin_pts(bcos, polys, regs, (5,), -1)}
    for side in (1, -1):
        ids = [i for i, c in enumerate(g) if sleeve[i] and c.x * side > 0]
        arm = upper_arm_pts[side]
        if len(ids) < 6 or not arm:
            continue
        bone = rig.data.bones["upperarm.l" if side > 0 else "upperarm.r"]
        b0, b1 = skin_axis(arm, bone.head_local.copy(), bone.tail_local.copy())
        ax = (b1 - b0).normalized()
        far = sorted(ids, key=lambda i: -abs(out[i].x))[:max(10, len(ids) // 5)]
        end = centroid([out[i] for i in far])
        pivot = Vector((side * w_arm * sx * 0.9, end.y, z_hem + 0.72 * Hg * sz))
        cur = end - pivot
        q = Vector((cur.x, 0, cur.z)).normalized().rotation_difference(Vector((ax.x, 0, ax.z)).normalized())
        along = (end - b0).dot(ax)
        target = b0 + ax * along
        new_end = q @ (end - pivot) + pivot
        fix = Vector((0, target.y - new_end.y, 0))
        for i in ids:
            w = min(1.0, max(0.0, (out[i].x * side - w_arm * sx * 0.85) / max(w_arm * sx * 0.35, 1e-4)))
            w = w * w * (3 - 2 * w)
            moved = q @ (out[i] - pivot) + pivot + fix
            out[i] = out[i].lerp(moved, w)
        # Garante que a manga não aperta o braço do herói
        rb = tube_radius(arm, b0, b1, 0.85) + 0.018
        rs = tube_radius([out[i] for i in ids], b0, b1, 0.55)
        f_rad = max(1.0, min(1.35, rb / max(rs, 1e-4)))
        for i in ids:
            w = min(1.0, max(0.0, (out[i].x * side - w_arm * sx * 0.85) / max(w_arm * sx * 0.35, 1e-4)))
            d = out[i] - b0
            rad = d - ax * d.dot(ax)
            out[i] = out[i] + rad * ((f_rad - 1.0) * w)

    for v, p in zip(me.vertices, out):
        v.co = p
    # Fecha a nuca suavemente atrás (+Y) para encostar no elmo
    r2_back = [p for p in skin_pts(bcos, polys, regs, (2,)) if abs(p.x) < 0.085 and p.y > 0.05]
    nape_z0 = neck.head_local.z - 0.015
    nape_target_y = max((p.y for p in r2_back), default=0.16) + 0.012
    for v in me.vertices:
        if v.co.y <= 0.06 or v.co.z <= nape_z0 - 0.03:
            continue
        ax_d = max(0.0, abs(v.co.x) - 0.055)
        wx = max(0.0, 1.0 - (ax_d / 0.065) ** 2)
        wz = max(0.0, min(1.0, (v.co.z - (nape_z0 - 0.03)) / 0.07))
        w = wx * (wz * wz)
        need_y = min(0.04, max(0.0, nape_target_y - v.co.y))
        if w > 0.0 and need_y > 0.0:
            v.co.y += need_y * w
            v.co.z += 0.015 * w
    me.update()

    def surface(keep_fn):
        ids = [k for k, r in enumerate(regs) if keep_fn(r, polys[k])]
        return BVHTree.FromPolygons(bcos, [polys[k] for k in ids]), ids

    s_torso = surface(lambda r, p: r in (1, 2, 3, 4, 8))
    s_arm = {
        1: surface(lambda r, p: r in (3, 5, 6) and bcos[p[0]].x > 0.08),
        -1: surface(lambda r, p: r in (3, 5, 6) and bcos[p[0]].x < -0.08),
    }
    transfer_weights(
        ob, rig, body, bcos, polys, regs, weights,
        lambda i, co: s_arm[1 if co.x > 0 else -1] if sleeve[i] and abs(g[i].x) > w_arm * 1.02 else s_torso,
    )
    export_glb(rig, ob, os.path.join(OUTFITS_DIR, f"top__{set_id}.glb"))


def build_bottom(set_id, cfg, fbx_path):
    rig, body, bcos, polys, regs, weights = load_hero_state()
    F = cfg["F"]
    ob, H = extract_island_mesh(fbx_path, cfg["island"], cfg["flip"], f"bottom__{set_id}", cfg["mat_name"])
    cut_piece(
        ob, H,
        lambda p, f, ax: (F["cuff"] - 0.018) <= f <= (F["belt"] + 0.018) and not (f > F["fingers"] - 0.02 and ax > F["waist_half"]),
        min_share=0.05, smooth_passes=4,
    )

    me = ob.data
    g = [v.co.copy() for v in me.vertices]
    cx = (min(c.x for c in g) + max(c.x for c in g)) * 0.5
    g = [Vector((c.x - cx, c.y, c.z)) for c in g]
    gz0, gz1 = min(c.z for c in g), max(c.z for c in g)
    Hg = max(gz1 - gz0, 1e-5)

    legs = skin_pts(bcos, polys, regs, (4, 8, 9, 10))
    hips = skin_pts(bcos, polys, regs, (3, 4, 8))
    b_crotch = min(c.z for c in hips if abs(c.x) < 0.015)
    b_knee = rig.data.bones["lowerleg.l"].head_local.z
    b_cuff = rig.data.bones["foot.l"].head_local.z + 0.014
    b_waist = rig.data.bones["hips"].head_local.z + 0.115

    # tabardo pendurado entre as pernas engana a medida do gancho: "gancho_fixo" usa a altura da folha
    crotch_cand = [] if cfg.get("gancho_fixo") else [c.z for c in g if abs(c.x) < Hg * 0.04]
    g_crotch = min(crotch_cand) if crotch_cand else gz0 + (F["crotch"] - F["cuff"]) / (F["belt"] - F["cuff"]) * Hg
    g_knee = gz0 + (F["knee"] - F["cuff"]) / max(F["belt"] - F["cuff"], 1e-4) * Hg
    g_anchor = [gz0, g_knee, g_crotch, gz1]
    b_anchor = [b_cuff, b_knee, b_crotch, b_waist]

    N = 32
    zs_g = [gz0 + Hg * i / (N - 1) for i in range(N)]
    zs_b = [piecewise(z, g_anchor, b_anchor) for z in zs_g]

    def table(cos, zs, h0):
        rows = []
        for z in zs:
            h, pts = h0, []
            while len(pts) < 6 and h < 0.5:
                pts = [c for c in cos if abs(c.z - z) < h]
                h *= 1.4
            xs, ys = [c.x for c in pts], [c.y for c in pts]
            rows.append(((max(xs) + min(xs)) * 0.5, (max(ys) + min(ys)) * 0.5,
                         max((max(xs) - min(xs)) * 0.5, 1e-4), max((max(ys) - min(ys)) * 0.5, 1e-4)))
        return [smooth_list([r[k] for r in rows], 3) for k in range(4)]

    def at(tab, z):
        i = max(0.0, min(1.0, (z - gz0) / Hg)) * (N - 1)
        a = int(i)
        b = min(a + 1, N - 1)
        return tab[a] + (tab[b] - tab[a]) * (i - a)

    parts = {}
    for key, gp, bp in (
        ("l", [c for c in g if c.x > 0], [c for c in legs if c.x > 0]),
        ("r", [c for c in g if c.x < 0], [c for c in legs if c.x < 0]),
        ("hip", g, hips),
    ):
        gt = table(gp, zs_g, 0.02 * Hg)
        bt = table(bp, zs_b, 0.025)
        scale = []
        for axis in (2, 3):
            need = [(bt[axis][i] + (0.032 if zs_b[i] < 0.44 else 0.018)) / gt[axis][i] for i in range(N)]
            mid = sorted(need)[N // 2]
            scale.append(smooth_list([max(v, mid * 0.92) for v in need], 5))
        parts[key] = (gt, bt, scale)

    def place(c, key):
        gt, bt, (kx, ky) = parts[key]
        z = piecewise(c.z, g_anchor, b_anchor)
        gx, gy = at(gt[0], c.z), at(gt[1], c.z)
        bx, by = at(bt[0], c.z), at(bt[1], c.z)
        return Vector((bx + (c.x - gx) * at(kx, c.z), by + (c.y - gy) * at(ky, c.z), z))

    band = Hg * 0.08
    for v, c in zip(me.vertices, g):
        mix = cfg.get("mistura_pernas", 0.0) * H   # tabardo: passa de uma perna à outra sem rasgar no meio
        if abs(c.x) < mix:
            m = (c.x / mix + 1) * 0.5
            m = m * m * (3 - 2 * m)
            leg = place(c, "r").lerp(place(c, "l"), m)
        else:
            leg = place(c, "l" if c.x >= 0 else "r")
        t = min(1.0, max(0.0, (c.z - (g_crotch - band)) / max(2 * band, 1e-4)))
        t = t * t * (3 - 2 * t)
        v.co = leg.lerp(place(c, "hip"), t) if t > 0 else leg
    me.update()

    bvh_of = {}
    for key, keep_fn in (
        ("l", lambda r, p: r in (4, 8, 9, 10) and bcos[p[0]].x > 0),
        ("r", lambda r, p: r in (4, 8, 9, 10) and bcos[p[0]].x < 0),
        ("hip", lambda r, p: r in (3, 4, 8)),
    ):
        ids = [k for k, r in enumerate(regs) if keep_fn(r, polys[k])]
        bvh_of[key] = (BVHTree.FromPolygons(bcos, [polys[k] for k in ids]), ids)
    transfer_weights(
        ob, rig, body, bcos, polys, regs, weights,
        lambda i, _co: bvh_of["hip" if g[i].z > g_crotch - Hg * 0.02 else ("l" if g[i].x >= 0 else "r")],
    )
    if cfg.get("mistura_pernas"):   # pano do meio segue o quadril e as duas coxas por igual
        mix = cfg["mistura_pernas"] * H
        vg = {n: ob.vertex_groups[n] for n in ("hips", "upperleg.l", "upperleg.r")}
        ys = sorted(c.y for c in g if abs(c.x) > mix and abs(c.z - g_knee) < Hg * 0.08)
        y0, y1 = ys[int(len(ys) * 0.12)], ys[int(len(ys) * 0.88)]
        for i, c in enumerate(g):
            if abs(c.x) < mix and c.z < g_crotch and (c.y < y0 or c.y > y1 or abs(c.x) < mix * 0.5):
                for old in ob.vertex_groups:
                    old.remove([i])
                m = (c.x / mix + 1) * 0.5
                vg["hips"].add([i], 0.4, "REPLACE")
                vg["upperleg.l"].add([i], 0.6 * m, "REPLACE")
                vg["upperleg.r"].add([i], 0.6 * (1 - m), "REPLACE")
    export_glb(rig, ob, os.path.join(OUTFITS_DIR, f"bottom__{set_id}.glb"))


def build_gloves(set_id, cfg, fbx_path):
    rig, body, bcos, polys, regs, weights = load_hero_state()
    F = cfg["F"]
    ob, H = extract_island_mesh(fbx_path, cfg["island"], cfg["flip"], f"gloves__{set_id}", cfg["mat_name"])
    cut_piece(
        ob, H,
        lambda p, f, ax: (F["fingers"] - 0.02) <= f <= (F["elbow"] + 0.032) and ax > (F["arm_inner"] if f > F["belt"] else F["waist_half"]),
        min_share=0.05, smooth_passes=3,
    )
    me = ob.data
    g = [v.co.copy() for v in me.vertices]
    out = [c.copy() for c in g]
    for side in (1, -1):
        ids = [i for i, c in enumerate(g) if c.x * side > 0]
        if len(ids) < 6:
            continue
        pa = [g[i] for i in ids]
        e_a = ring_center(pa, F["elbow"] * H - 0.015 * H, 0.015 * H)
        w_a = ring_center(pa, F["wrist"] * H, 0.015 * H)
        t_a = min(pa, key=lambda p: p.z)
        if cfg.get("sem_mao"):   # braçadeira: a peça termina no punho e a mão do herói aparece
            w_a = ring_center(pa, t_a.z + 0.012 * H, 0.012 * H)
        sfx = ".l" if side > 0 else ".r"
        e_b = rig.data.bones["lowerarm" + sfx].head_local.copy()
        w_b = rig.data.bones["hand" + sfx].head_local.copy()
        hand = skin_pts(bcos, polys, regs, (7,), side)
        fore = skin_pts(bcos, polys, regs, (6,), side)
        hand_dir = (w_b - e_b).normalized()
        t_b = max(hand, key=lambda p: (p - w_b).dot(hand_dir))
        e_b, w_b = skin_axis(fore, e_b, w_b)
        _wb2, t_b = skin_axis(hand, w_b, t_b)
        segs = []
        if cfg.get("sem_mao"):
            t_a = w_a + (w_a - e_a)
        for (a0, a1), (b0, b1), pts in (((e_a, w_a), (e_b, w_b), fore), ((w_a, t_a), (w_b, t_b), hand)):
            q = (a1 - a0).normalized().rotation_difference((b1 - b0).normalized())
            k_len = (b1 - b0).length / max((a1 - a0).length, 1e-4)
            ra = tube_radius(pa, a0, a1, 0.8)
            rb = tube_radius(pts, b0, b1, 0.9) + 0.014
            k_rad = max(rb / max(ra, 1e-4), k_len * 0.82)
            segs.append((a0, a1, b0, q, k_len, k_rad))

        def place(p, s):
            a0, a1, b0, q, k_len, k_rad = s
            ax = (a1 - a0).normalized()
            d = p - a0
            along = ax * d.dot(ax)
            return b0 + q @ (along * k_len + (d - along) * k_rad)

        L0 = max((w_a - e_a).length, 1e-4)
        axis = (w_a - e_a).normalized()
        for i in ids:
            u = (g[i] - e_a).dot(axis) / L0
            p0, p1 = place(g[i], segs[0]), place(g[i], segs[1])
            t = 0.0 if cfg.get("sem_mao") else min(1.0, max(0.0, (u - 0.88) / 0.22))
            t = t * t * (3 - 2 * t)
            out[i] = p0.lerp(p1, t)
    for v, p in zip(me.vertices, out):
        v.co = p
    me.update()

    trees = {}
    for side in (1, -1):
        # Somente antebraço/mão (6, 7): evita esticar a aba do cotovelo quando o braço dobra
        ids = [k for k, r in enumerate(regs) if r in (6, 7) and bcos[polys[k][0]].x * side > 0]
        trees[side] = (BVHTree.FromPolygons(bcos, [polys[k] for k in ids]), ids)
    transfer_weights(ob, rig, body, bcos, polys, regs, weights, lambda i, _co: trees[1 if g[i].x > 0 else -1])
    export_glb(rig, ob, os.path.join(OUTFITS_DIR, f"gloves__{set_id}.glb"))


def build_feet(set_id, cfg, fbx_path):
    rig, body, bcos, polys, regs, weights = load_hero_state()
    F = cfg["F"]
    ob, H = extract_island_mesh(fbx_path, cfg["island"], cfg["flip"], f"feet__{set_id}", cfg["mat_name"])
    cut_piece(ob, H, lambda p, f, ax: f <= F["cuff"] + 0.012, min_share=0.05, smooth_passes=3)
    me = ob.data
    g = [v.co.copy() for v in me.vertices]
    out = [c.copy() for c in g]
    pants_hem = rig.data.bones["foot.l"].head_local.z + 0.042
    for side in (1, -1):
        ids = [i for i, c in enumerate(g) if c.x * side > 0]
        if len(ids) < 6:
            continue
        pa = [g[i] for i in ids]
        foot = skin_pts(bcos, polys, regs, (10,), side) + [p for p in skin_pts(bcos, polys, regs, (9,), side) if p.z < pants_hem + 0.04]
        lo_a = Vector((min(p.x for p in pa), min(p.y for p in pa), 0.0))
        hi_a = Vector((max(p.x for p in pa), max(p.y for p in pa), max(p.z for p in pa)))
        lo_b = Vector((min(p.x for p in foot) - 0.015, min(p.y for p in foot) - 0.015, min(p.z for p in foot)))
        hi_b = Vector((max(p.x for p in foot) + 0.015, max(p.y for p in foot) + 0.015, pants_hem + 0.04))
        for i in ids:
            t = Vector([(g[i][k] - lo_a[k]) / max(hi_a[k] - lo_a[k], 1e-4) for k in range(3)])
            out[i] = Vector([lo_b[k] + t[k] * (hi_b[k] - lo_b[k]) for k in range(3)])
    for v, p in zip(me.vertices, out):
        v.co = p
    me.update()

    trees = {}
    for side in (1, -1):
        ids = [k for k, r in enumerate(regs) if r in (9, 10) and bcos[polys[k][0]].x * side > 0]
        trees[side] = (BVHTree.FromPolygons(bcos, [polys[k] for k in ids]), ids)
    transfer_weights(ob, rig, body, bcos, polys, regs, weights, lambda i, _co: trees[1 if g[i].x > 0 else -1])
    export_glb(rig, ob, os.path.join(OUTFITS_DIR, f"feet__{set_id}.glb"))


def main():
    fbx_path = glob.glob(os.path.join(KNIGHT_DIR, "*.fbx"))[0]
    for set_id, cfg in SETS.items():
        log("=== Set:", set_id, "===")
        build_helm(set_id, cfg, fbx_path)
        build_top(set_id, cfg, fbx_path)
        build_bottom(set_id, cfg, fbx_path)
        build_gloves(set_id, cfg, fbx_path)
        build_feet(set_id, cfg, fbx_path)
    log("TODOS OS 10 GLBS EXPORTADOS")


if __name__ == "__main__":
    main()

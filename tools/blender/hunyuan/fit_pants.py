"""Veste no herói uma calça gerada sozinha (peça oca, de frente) no Hunyuan e exporta.

blender -b -P fit_pants.py -- <malha.glb> <foto_frente.png> <nome>

Só lê SK_Hero_Hunyuan.blend. A forma da peça é mantida: cada altura só é movida para o
eixo da perna do herói e alargada o bastante para a perna caber (nada é empurrado ponto
por ponto). Sai assets/characters/hero/outfits/bottom__<nome>.glb e renders em roupas/.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.interpolate import poly_3d_calc

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
SRC = os.path.join(PROJECT, "tools", "blender", "source", "SK_Hero_Hunyuan.blend")
OUT = os.path.join(PROJECT, "docs", "art", "hero_creator", "roupas")
GLB, PHOTO, NAME = sys.argv[sys.argv.index("--") + 1:][:3]
GAME = os.path.join(PROJECT, "assets", "characters", "hero", "outfits", f"bottom__{NAME}.glb")
LOOK = {"body_masculine": 1.0, "shoulders_wide": 0.8, "body_muscular": 0.3}
FACES = 60000
N = 48


def log(*a):
    print("PANTS", *a, flush=True)


def load_mesh():
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(GLB))
    new = [o for o in bpy.data.objects if o not in before]
    bm = bmesh.new()
    for o in new:
        if o.type == "MESH":
            tmp = o.data.copy()
            tmp.transform(o.matrix_world)
            bm.from_mesh(tmp)
            bpy.data.meshes.remove(tmp)
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(NAME)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("bottom__" + NAME, me)
    bpy.context.scene.collection.objects.link(ob)
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    dec = ob.modifiers.new("Decimate", "DECIMATE")
    dec.ratio = min(1.0, FACES / tris)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier="Decimate")
    log("malha", tris, "->", len(ob.data.polygons))
    return ob


def smooth(vals, passes=5):
    for _ in range(passes):
        vals = [(vals[max(i - 1, 0)] + 2 * vals[i] + vals[min(i + 1, len(vals) - 1)]) / 4 for i in range(len(vals))]
    return vals


def table(cos, zs):
    """por altura: (centro x, centro y, meia largura, meia profundidade)"""
    rows = []
    for z in zs:
        h, pts = 0.012 * max(1.0, (zs[-1] - zs[0])), []
        while len(pts) < 8:
            pts = [c for c in cos if abs(c.z - z) < h]
            h *= 1.5
        xs, ys = [c.x for c in pts], [c.y for c in pts]
        rows.append(((max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2, (max(xs) - min(xs)) / 2, (max(ys) - min(ys)) / 2))
    return [smooth([r[k] for r in rows], 3) for k in range(4)]


def at(tab, z, z0, z1):
    i = max(0.0, min(1.0, (z - z0) / (z1 - z0))) * (N - 1)
    a = int(i)
    b = min(a + 1, N - 1)
    return tab[a] + (tab[b] - tab[a]) * (i - a)


def piecewise(x, src, dst):
    for i in range(len(src) - 1):
        if x <= src[i + 1] or i == len(src) - 2:
            return dst[i] + (x - src[i]) * (dst[i + 1] - dst[i]) / (src[i + 1] - src[i])


def main():
    bpy.ops.wm.open_mainfile(filepath=SRC)
    rig = bpy.data.objects["HB_Rig"]
    body = bpy.data.objects["Body"]
    rig.animation_data.action = None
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
    verts_of = lambda wanted: list({i for k, r in enumerate(regs) if r in wanted for i in polys[k]})
    legs = [bcos[i] for i in verts_of((4, 8, 9, 10))]
    hips = [bcos[i] for i in verts_of((3, 4, 8))]
    b_crotch = min(c.z for c in hips if abs(c.x) < 0.012)
    b_knee = rig.data.bones["lowerleg.l"].head_local.z
    b_cuff = rig.data.bones["foot.l"].head_local.z + 0.045
    b_waist = rig.data.bones["hips"].head_local.z + 0.11

    ob = load_mesh()
    me = ob.data
    g = [v.co.copy() for v in me.vertices]
    normals = [v.normal.copy() for v in me.vertices]
    cx = (max(c.x for c in g) + min(c.x for c in g)) / 2
    g = [Vector((c.x - cx, c.y, c.z)) for c in g]
    gz0, gz1 = min(c.z for c in g), max(c.z for c in g)
    H = gz1 - gz0
    g_crotch = min(c.z for c in g if abs(c.x) < H * 0.008)
    g_knee = gz0 + 0.45 * H                  # meio das joelheiras na foto
    g_anchor = [gz0, g_knee, g_crotch, gz1]
    b_anchor = [b_cuff, b_knee, b_crotch, b_waist]
    log("âncoras peça", [round(v, 3) for v in g_anchor], "herói", [round(v, 3) for v in b_anchor])

    zs_g = [gz0 + H * i / (N - 1) for i in range(N)]
    zs_b = [piecewise(z, g_anchor, b_anchor) for z in zs_g]
    parts = {}
    for key, gp, bp in (("l", [c for c in g if c.x > 0], [c for c in legs if c.x > 0]),
                        ("r", [c for c in g if c.x < 0], [c for c in legs if c.x < 0]),
                        ("hip", g, hips)):
        gt = table(gp, zs_g)
        rows = []
        for z in zs_b:
            h, pts = 0.02, []
            while len(pts) < 6:
                pts = [c for c in bp if abs(c.z - z) < h]
                h *= 1.4
            xs, ys = [c.x for c in pts], [c.y for c in pts]
            rows.append(((max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2, (max(xs) - min(xs)) / 2, (max(ys) - min(ys)) / 2))
        bt = [smooth([r[k] for r in rows], 3) for k in range(4)]
        scale = []
        for axis in (2, 3):
            need = [(bt[axis][i] + (0.04 if zs_b[i] < 0.44 else 0.015)) / gt[axis][i] for i in range(N)]
            mid = sorted(need)[N // 2]
            scale.append(smooth([max(v, mid * 0.92) for v in need], 6))
        parts[key] = (gt, bt, scale)

    def place(c, key):
        gt, bt, (kx, ky) = parts[key]
        z = piecewise(c.z, g_anchor, b_anchor)
        gx, gy = at(gt[0], c.z, gz0, gz1), at(gt[1], c.z, gz0, gz1)
        bx, by = at(bt[0], c.z, gz0, gz1), at(bt[1], c.z, gz0, gz1)
        return Vector((bx + (c.x - gx) * at(kx, c.z, gz0, gz1), by + (c.y - gy) * at(ky, c.z, gz0, gz1), z))

    band = H * 0.07
    for v, c in zip(me.vertices, g):
        leg = place(c, "l" if c.x > 0 else "r")
        t = min(1.0, max(0.0, (c.z - (g_crotch - band)) / (2 * band)))
        t = t * t * (3 - 2 * t)
        v.co = leg.lerp(place(c, "hip"), t) if t > 0 else leg
    me.update()

    # cor: foto projetada na frente, tecido liso atrás e dos lados
    img = bpy.data.images.load(os.path.abspath(PHOTO))
    W, Hh = img.size
    px = list(img.pixels)
    bg = px[0:3]

    def pix(x, y):
        x, y = min(W - 1, max(0, int(x))), min(Hh - 1, max(0, int(y)))
        o = (y * W + x) * 4
        return px[o:o + 3]

    is_bg = lambda c: sum(abs(a - b) for a, b in zip(c, bg)) < 0.10
    fx0, fx1, fy0, fy1 = W, 0, Hh, 0
    for y in range(0, Hh, 3):
        for x in range(0, W, 3):
            if not is_bg(pix(x, y)):
                fx0, fx1, fy0, fy1 = min(fx0, x), max(fx1, x), min(fy0, y), max(fy1, y)
    cs = [pix(fx0 + (0.3 + i * 0.01) * (fx1 - fx0), fy0 + (0.75 + j * 0.01) * (fy1 - fy0)) for i in range(-4, 5) for j in range(-4, 5)]
    cloth = [sorted(c[k] for c in cs)[len(cs) // 2] for k in range(3)]
    lin = lambda c: [(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4) for v in c]
    x0, x1 = min(c.x for c in g), max(c.x for c in g)
    attr = me.color_attributes.new("Tint", "FLOAT_COLOR", "POINT")
    for i in range(len(me.vertices)):
        c = pix(fx0 + (g[i].x - x0) / (x1 - x0) * (fx1 - fx0), fy0 + (g[i].z - gz0) / H * (fy1 - fy0))
        side = min(1.0, max(0.0, (-normals[i].y - 0.45) / 0.35))   # foto some aos poucos na lateral
        if is_bg(c):
            side = 0.0
        c = [a + (b - a) * side for a, b in zip(cloth, c)]
        attr.data[i].color = lin(c) + [1.0]
    me.color_attributes.active_color = attr
    log("cor do tecido", [round(v, 2) for v in cloth])

    # pesos: da pele logo abaixo, cada perna só da própria perna
    bvh_of = {}
    for key, keep in (("l", lambda r, p: r in (4, 8, 9, 10) and bcos[p[0]].x > 0),
                      ("r", lambda r, p: r in (4, 8, 9, 10) and bcos[p[0]].x < 0),
                      ("hip", lambda r, p: r in (3, 4, 8))):
        ids = [k for k, r in enumerate(regs) if keep(r, polys[k])]
        bvh_of[key] = (BVHTree.FromPolygons(bcos, [polys[k] for k in ids]), ids)
    gnames = {vg.index: vg.name for vg in body.vertex_groups}
    weights = [{gnames[x.group]: x.weight for x in v.groups if x.weight > 0.001} for v in body.data.vertices]
    groups = {vg.name: ob.vertex_groups.new(name=vg.name) for vg in body.vertex_groups}
    for i, v in enumerate(me.vertices):
        key = "hip" if g[i].z > g_crotch - H * 0.02 else ("l" if g[i].x > 0 else "r")
        tree, ids = bvh_of[key]
        loc, _n, fi, _d = tree.find_nearest(v.co)
        poly = polys[ids[fi]]
        acc = {}
        for k, f in zip(poly, poly_3d_calc([bcos[k] for k in poly], loc)):
            for name, w in weights[k].items():
                acc[name] = acc.get(name, 0.0) + w * f
        top = sorted(acc.items(), key=lambda kv: -kv[1])[:4]
        tot = sum(w for _, w in top) or 1.0
        for name, w in top:
            groups[name].add([i], w / tot, "REPLACE")
    ob.parent = rig
    ob.modifiers.new("Armature", "ARMATURE").object = rig
    for p in me.polygons:
        p.use_smooth = True
    mat = bpy.data.materials.new("Mat_Vest")      # no jogo: cor nos vértices
    mat.use_nodes = True
    nt = mat.node_tree
    a = nt.nodes.new("ShaderNodeAttribute")
    a.attribute_name = "Tint"
    bsdf = nt.nodes.get("Principled BSDF")
    for socket in ("Base Color", "Emission Color"):
        nt.links.new(a.outputs["Color"], bsdf.inputs[socket])
    bsdf.inputs["Emission Strength"].default_value = 0.22
    bsdf.inputs["Roughness"].default_value = 0.85
    me.materials.clear()
    me.materials.append(mat)

    os.makedirs(os.path.dirname(GAME), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in (rig, ob):
        o.hide_set(False)
        o.hide_viewport = False
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=GAME, export_format="GLB", use_selection=True, export_animations=False,
                              export_vertex_color="ACTIVE", export_active_vertex_color_when_no_material=True,
                              export_skins=True, export_morph=False, export_def_bones=True)
    log("exportado", os.path.getsize(GAME) // 1024, "KB")

    keep = {ob, body} | {o for o in bpy.data.objects if o.name in
                         ("hair__undercut_topete", "eye__padrao", "top__camisa", "feet__botas")}
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = o not in keep
            o.hide_viewport = False
            if o in keep and o.data.shape_keys:
                for kb in o.data.shape_keys.key_blocks[1:]:
                    kb.value = LOOK.get(kb.name, 0.0)
    skin = bmesh.new()
    skin.from_mesh(body.data)
    skin.faces.ensure_lookup_table()
    bmesh.ops.delete(skin, geom=[skin.faces[k] for k, r in enumerate(regs) if r in (4, 8, 9)], context="FACES")
    skin.to_mesh(body.data)
    skin.free()
    scene = bpy.context.scene
    cam = bpy.data.objects.new("PANTS_Cam", bpy.data.cameras.new("PANTS_Cam"))
    scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 2.05
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = 500, 800
    target = Vector((0, 0, 0.93))
    shots = []

    def shoot(tag, ang):
        a = math.radians(ang)
        cam.location = target + Vector((math.sin(a) * 6, -math.cos(a) * 6, 0.4))
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(OUT, f"_p_{len(shots)}.png")
        shots.append(tag)
        bpy.ops.render.render(write_still=True)

    for vname, ang in (("frente", 0), ("tres_quartos", 40), ("perfil", 90), ("costas", 180)):
        shoot(vname, ang)
    for act_name, frame in (("Idle", 30), ("Run", 5), ("Run", 14), ("Walk", 10)):
        act = bpy.data.actions[act_name]
        rig.animation_data.action = act
        try:
            rig.animation_data.action_slot = act.slots[0]
        except (AttributeError, IndexError):
            pass
        scene.frame_set(frame)
        shoot(f"{act_name}_{frame}", 40)
    log("pronto")


main()

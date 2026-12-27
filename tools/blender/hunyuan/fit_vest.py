"""Veste no herói um gibão gerado sozinho (peça oca, de frente) no Hunyuan.

blender -b -P fit_vest.py -- <malha.glb> <foto_frente.png> <nome>

Só lê SK_Hero_Hunyuan.blend. Ajuste por fatia de altura no tronco (mantém a forma da
peça, muda o tamanho), mangas levadas para o eixo do braço, cor projetada da foto e
pesos copiados do ponto do corpo mais perto. Saídas em docs/art/hero_creator/roupas/.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree
from mathutils.interpolate import poly_3d_calc

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
SRC = os.path.join(PROJECT, "tools", "blender", "source", "SK_Hero_Hunyuan.blend")
OUT = os.path.join(PROJECT, "docs", "art", "hero_creator", "roupas")
GLB, PHOTO, NAME = sys.argv[sys.argv.index("--") + 1:][:3]
LOOK = {"body_masculine": 1.0, "shoulders_wide": 0.8, "body_muscular": 0.3}
GAP = 0.016
ARM = {"upperarm", "lowerarm", "wrist", "hand", "thumb", "index", "middle", "ring", "pinky", "handslot"}
TORSO = {"hips", "spine", "chest", "neck", "shoulder"}


def log(*a):
    print("VEST", *a, flush=True)


def load_mesh():
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=GLB)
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
    me = bpy.data.meshes.new(NAME)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("top__" + NAME, me)
    bpy.context.scene.collection.objects.link(ob)
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    dec = ob.modifiers.new("Decimate", "DECIMATE")
    dec.ratio = min(1.0, 140000 / tris)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier="Decimate")
    log("malha", tris, "->", len(ob.data.polygons))
    return ob


def drop_inner(me):
    """A peça oca vem com casca dupla: apaga as faces que não enxergam o lado de fora."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)
    dirs = [Vector((x, y, z)).normalized() for x in (-1, 0, 1) for y in (-1, 0, 1) for z in (-1, 0, 1) if x or y or z]
    dead = []
    for f in bm.faces:
        o = f.calc_center_median() + f.normal * 0.004
        if not any(f.normal.dot(d) > 0.5 and tree.ray_cast(o, d)[0] is None for d in dirs):
            dead.append(f)
    bmesh.ops.delete(bm, geom=dead, context="FACES")
    log("faces de dentro apagadas", len(dead), "ficaram", len(bm.faces))
    bm.to_mesh(me)
    bm.free()


def smooth_table(vals, passes=6):
    for _ in range(passes):
        vals = [(vals[max(i - 1, 0)] + 2 * vals[i] + vals[min(i + 1, len(vals) - 1)]) / 4 for i in range(len(vals))]
    return vals


def lerp_table(tab, t):
    i = max(0.0, min(1.0, t)) * (len(tab) - 1)
    a = int(i)
    b = min(a + 1, len(tab) - 1)
    return tab[a] + (tab[b] - tab[a]) * (i - a)


def slices(cos, z0, z1, n=40):
    """por altura: (meia largura, meia profundidade, centro y)."""
    out = []
    for i in range(n):
        z = z0 + (z1 - z0) * i / (n - 1)
        h = (z1 - z0) / (n - 1)
        pts = []
        while len(pts) < 8:
            pts = [c for c in cos if abs(c.z - z) < h]
            h *= 1.5
        xs = [c.x for c in pts]
        ys = [c.y for c in pts]
        out.append(((max(xs) - min(xs)) / 2, (max(ys) - min(ys)) / 2, (max(ys) + min(ys)) / 2))
    return [smooth_table([o[k] for o in out]) for k in range(3)]


def main():
    bpy.ops.wm.open_mainfile(filepath=SRC)
    rig = bpy.data.objects["HB_Rig"]
    body = bpy.data.objects["Body"]
    rig.animation_data.action = None
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    keys = body.data.shape_keys.key_blocks
    for kb in keys[1:]:
        kb.value = LOOK.get(kb.name, 0.0)
    # corpo na aparência do jogo, SEM os modificadores (contorno duplica os vértices)
    base = [v.co.copy() for v in body.data.vertices]
    bcos = [c.copy() for c in base]
    for kb in keys[1:]:
        w = LOOK.get(kb.name, 0.0)
        if w:
            for i, d in enumerate(kb.data):
                bcos[i] += (d.co - base[i]) * w
    polys = [tuple(p.vertices) for p in body.data.polygons]
    bvh = BVHTree.FromPolygons(bcos, polys)
    gnames = {g.index: g.name for g in body.vertex_groups}
    weights = [{gnames[g.group]: g.weight for g in v.groups if g.weight > 0.001} for v in body.data.vertices]
    main_bone = [max(w, key=w.get).split(".")[0] if w else "chest" for w in weights]
    torso_ids = [i for i, b in enumerate(main_bone) if b in TORSO or b == "upperleg"]
    arm_ids = [i for i, b in enumerate(main_bone) if b in ARM]

    col = body.data.color_attributes["Region"]
    upper_ids = set()
    for poly in body.data.polygons:
        c = col.data[poly.loop_indices[0]].color
        if sum(1 << b for b in range(4) if c[b] > 0.5) == 5:
            upper_ids.update(poly.vertices)

    def regs_of(poly):
        c = col.data[poly.loop_indices[0]].color
        return sum(1 << b for b in range(4) if c[b] > 0.5)

    def tree(ids):
        kd = KDTree(len(ids))
        for i in ids:
            kd.insert(bcos[i], i)
        kd.balance()
        return kd
    kd_torso = tree(torso_ids)
    kd_arm = {1: tree([i for i in arm_ids if bcos[i].x > 0]), -1: tree([i for i in arm_ids if bcos[i].x < 0])}

    ua = rig.data.bones["upperarm.l"]
    neck = rig.data.bones["neck"]
    z_top = neck.head_local.z + 0.095
    z_hem = rig.data.bones["upperleg.l"].head_local.z - 0.05
    z_armpit = ua.head_local.z - 0.14

    ob = load_mesh()
    me = ob.data
    g = [v.co.copy() for v in me.vertices]
    normals = [v.normal.copy() for v in me.vertices]
    xs = [c.x for c in g]
    zs = [c.z for c in g]
    cx = (max(xs) + min(xs)) / 2
    gz0, gz1 = min(zs), max(zs)
    bbox = (min(xs), max(xs), gz0, gz1)
    g = [Vector((c.x - cx, c.y, c.z)) for c in g]
    H = gz1 - gz0

    # largura do tronco da peça abaixo das mangas (a barra até a cava)
    def width_at(rz):
        pts = [abs(c.x) for c in g if abs((c.z - gz0) / H - rz) < 0.03]
        return max(pts) if pts else 0.0
    profile = [(r / 100.0, width_at(r / 100.0)) for r in range(5, 75, 2)]
    # a cava é onde a largura salta por causa das mangas
    r_arm, w_arm = 0.5, width_at(0.4)
    for (r0, w0), (r1, w1) in zip(profile, profile[1:]):
        if r1 > 0.3 and w1 > w0 * 1.12:
            r_arm, w_arm = r0, w0
            break
    gz_arm = gz0 + r_arm * H
    log("cava da peça em", round(r_arm, 2), "meia largura", round(w_arm, 3))

    def is_sleeve(c):
        if c.z <= gz_arm - 0.02 * H:
            return False
        t = min(1.0, max(0.0, (c.z - gz_arm) / (gz1 - gz_arm)))
        return abs(c.x) > w_arm * (1.0 - 0.12 * t)

    sleeve = [is_sleeve(c) for c in g]
    # UMA escala por eixo para a peça inteira: a forma do Hunyuan fica intacta
    sz = (z_top - z_hem) / H
    torso_v = set()
    for poly in body.data.polygons:
        if regs_of(poly) in (3, 4):
            torso_v.update(poly.vertices)
    torso_b = [bcos[i] for i in torso_v]
    log("pontos do tronco", len(torso_b), "altura", round(min(c.z for c in torso_b), 3), round(max(c.z for c in torso_b), 3))
    rx, ry, yg, yb = [], [], [], []
    for k in range(12):
        gz = gz0 + H * (0.04 + r_arm * 0.9 * k / 11)
        z = z_hem + (gz - gz0) * sz
        gp = [c for c, sl in zip(g, sleeve) if not sl and abs(c.z - gz) < H * 0.02]
        bp = [c for c in torso_b if abs(c.z - z) < 0.04]
        if len(gp) < 8 or len(bp) < 4:
            continue
        rx.append(max(abs(c.x) for c in bp) / max(abs(c.x) for c in gp))
        ga, gb_ = min(c.y for c in gp), max(c.y for c in gp)
        ba, bb = min(c.y for c in bp), max(c.y for c in bp)
        ry.append((bb - ba) / (gb_ - ga))
        yg.append((ga + gb_) / 2)
        yb.append((ba + bb) / 2)
    rx.sort()
    ry.sort()
    sx = rx[int(len(rx) * 0.8)] * 1.10
    sy = ry[int(len(ry) * 0.8)] * 1.12
    cyg, cyb = sum(yg) / len(yg), sum(yb) / len(yb)
    log("escala da peça inteira", round(sx, 3), round(sy, 3), round(sz, 3))
    # cresce a peça inteira (só largura e fundo) até o tronco do herói caber dentro
    faces_g = [tuple(p.vertices) for p in me.polygons]
    test = []
    for i in torso_v:
        p = bcos[i]
        if z_hem + 0.08 < p.z < z_armpit + 0.14:
            n = bvh.find_nearest(p)[1]
            if abs(n.z) < 0.6:
                test.append((p, n))
    k = 1.0
    while True:
        out = [Vector((c.x * sx * k, (c.y - cyg) * sy * k + cyb, z_hem + (c.z - gz0) * sz)) for c in g]
        t = BVHTree.FromPolygons(out, faces_g)
        inside = sum(t.ray_cast(p + n * 0.008, n, 0.2)[0] is not None for p, n in test) / len(test)
        if inside >= 0.96 or k >= 1.6:
            break
        k += 0.04
    sx *= k
    sy *= k
    log("escala final", round(sx, 3), round(sy, 3), "corpo dentro", round(inside, 3))

    # mangas: só GIRAM (rígido) para a direção do braço, com transição suave no ombro
    for side in (1, -1):
        ids = [i for i, c in enumerate(g) if sleeve[i] and c.x * side > 0]
        arm = [bcos[k] for k in upper_ids if bcos[k].x * side > 0]
        if not ids or not arm:
            continue
        bone = rig.data.bones["upperarm.l" if side > 0 else "upperarm.r"]
        b0 = bone.head_local.copy()
        bax = (bone.tail_local - b0).normalized()
        blen = bone.length
        us = [(p - b0).dot(bax) / blen for p in arm]
        c0 = [p for p, u in zip(arm, us) if 0.15 < u < 0.4]
        c1 = [p for p, u in zip(arm, us) if 0.55 < u < 0.85]
        c0 = sum(c0, Vector()) / len(c0)
        c1 = sum(c1, Vector()) / len(c1)
        ax = (c1 - c0).normalized()
        far = sorted(ids, key=lambda i: -abs(out[i].x))[:max(20, len(ids) // 10)]
        end = sum((out[i] for i in far), Vector()) / len(far)
        pivot = Vector((side * w_arm * sx * 0.9, end.y, z_hem + (r_arm + 0.75 * (1 - r_arm)) * H * sz))
        cur = end - pivot
        q = Vector((cur.x, 0, cur.z)).normalized().rotation_difference(Vector((ax.x, 0, ax.z)).normalized())
        # leva a boca da manga para o eixo do braço
        along = (end - c0).dot(ax)
        target = c0 + ax * along
        new_end = q @ (end - pivot) + pivot
        fix = target - (pivot + ax * (new_end - pivot).dot(ax)) if False else Vector((0, target.y - new_end.y, 0))
        log("manga", side, "giro", round(math.degrees(q.angle), 1))
        for i in ids:
            w = min(1.0, max(0.0, (out[i].x * side - w_arm * sx * 0.88) / (w_arm * sx * 0.3)))
            w = w * w * (3 - 2 * w)
            moved = q @ (out[i] - pivot) + pivot + fix
            out[i] = out[i].lerp(moved, w)
        # manga: se o braço é mais grosso que a manga, abre a manga por igual
        def radial(p):
            d = p - c0
            return d - ax * d.dot(ax)
        rb = sorted(radial(p).length for p, u in zip(arm, us) if 0.2 < u < 0.7)
        rb = rb[int(len(rb) * 0.85)]
        outer = [radial(out[i]).length for i in ids if out[i].x * side > w_arm * sx * 1.1]
        outer.sort()
        rs = outer[len(outer) // 2] if outer else rb
        f = max(1.0, (rb + 0.014) / max(rs, 1e-4))
        log("manga", side, "abre", round(f, 2))
        for i in ids:
            w = min(1.0, max(0.0, (out[i].x * side - w_arm * sx * 0.88) / (w_arm * sx * 0.3)))
            r = radial(out[i])
            out[i] = out[i] + r * ((f - 1.0) * w)
    for v, p in zip(me.vertices, out):
        v.co = p
    me.update()

    # a pele coberta pela peça some (no jogo o shader faz isso); o que aparece no decote fica
    vest_tree = BVHTree.FromPolygons(out, [tuple(p.vertices) for p in me.polygons])
    hidden = set()
    for poly in body.data.polygons:
        if regs_of(poly) not in (3, 4, 5):
            continue
        # some só se TODOS os cantos da face estão cobertos (senão sobram farrapos no decote)
        if all(vest_tree.ray_cast(bcos[k] + bvh.find_nearest(bcos[k])[1] * 0.004, bvh.find_nearest(bcos[k])[1], 0.14)[0] is not None
               or vest_tree.ray_cast(bcos[k], -bvh.find_nearest(bcos[k])[1], 0.035)[0] is not None
               for k in poly.vertices):
            hidden.add(poly.index)
    skin = bmesh.new()
    skin.from_mesh(body.data)
    skin.faces.ensure_lookup_table()
    dead = [skin.faces[i] for i in hidden]

    # cor: foto projetada na frente; couro/linho liso atrás
    img = bpy.data.images.load(os.path.abspath(PHOTO))
    W, Hh = img.size
    px = list(img.pixels)
    bg = px[0:3]

    def pix(x, y):
        x = min(W - 1, max(0, int(x)))
        y = min(Hh - 1, max(0, int(y)))
        o = (y * W + x) * 4
        return px[o:o + 3]

    def is_bg(c):
        return sum(abs(a - b) for a, b in zip(c, bg)) < 0.10
    fx0, fx1, fy0, fy1 = W, 0, Hh, 0
    for y in range(0, Hh, 3):
        for x in range(0, W, 3):
            if not is_bg(pix(x, y)):
                fx0, fx1, fy0, fy1 = min(fx0, x), max(fx1, x), min(fy0, y), max(fy1, y)
    leather = pix(fx0 + (fx1 - fx0) * 0.3, fy0 + (fy1 - fy0) * 0.45)
    linen = pix(fx0 + (fx1 - fx0) * 0.07, fy0 + (fy1 - fy0) * 0.68)

    # amostra: mediana de uma área (um ponto só cai em costura ou sombra)
    def patch(u0, v0):
        cs = [pix(fx0 + (u0 + i * 0.01) * (fx1 - fx0), fy0 + (v0 + j * 0.01) * (fy1 - fy0)) for i in range(-4, 5) for j in range(-4, 5)]
        return [sorted(c[k] for c in cs)[len(cs) // 2] for k in range(3)]
    leather = patch(0.3, 0.4)
    linen = patch(0.1, 0.7)
    log("foto", W, Hh, "bbox", fx0, fx1, fy0, fy1, "couro", [round(v, 2) for v in leather], "linho", [round(v, 2) for v in linen])

    def lin(c):
        return [(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4) for v in c]
    attr = me.color_attributes.new("Tint", "FLOAT_COLOR", "POINT")
    for i, v in enumerate(me.vertices):
        u = (g[i].x + cx - bbox[0]) / (bbox[1] - bbox[0])
        t = (g[i].z - gz0) / H
        c = pix(fx0 + u * (fx1 - fx0), fy0 + t * (fy1 - fy0))
        front = normals[i].y < -0.25
        if not front or is_bg(c):
            c = linen if sleeve[i] else leather
        attr.data[i].color = lin(c) + [1.0]

    # pesos do ponto da PELE logo abaixo (interpolado na face), para dobrar junto com ela
    regs = []
    for poly in body.data.polygons:
        c = col.data[poly.loop_indices[0]].color
        regs.append(sum(1 << b for b in range(4) if c[b] > 0.5))

    def surface(keep):
        ids = [k for k, r in enumerate(regs) if keep(r, polys[k])]
        return BVHTree.FromPolygons(bcos, [polys[k] for k in ids]), ids
    s_torso = surface(lambda r, p: r in (1, 2, 3, 4, 8))
    s_arm = {1: surface(lambda r, p: r in (3, 5, 6) and bcos[p[0]].x > 0.08),
             -1: surface(lambda r, p: r in (3, 5, 6) and bcos[p[0]].x < -0.08)}
    groups = {vg.name: ob.vertex_groups.new(name=vg.name) for vg in body.vertex_groups}
    for i, v in enumerate(me.vertices):
        side = 1 if v.co.x > 0 else -1
        tree_, ids = s_arm[side] if sleeve[i] and abs(g[i].x) > w_arm * 1.05 else s_torso
        loc, nrm, fi, d = tree_.find_nearest(v.co)
        poly = polys[ids[fi]]
        fac = poly_3d_calc([bcos[k] for k in poly], loc)
        acc = {}
        for k, f in zip(poly, fac):
            for name, wv in weights[k].items():
                acc[name] = acc.get(name, 0.0) + wv * f
        tot = sum(acc.values()) or 1.0
        for name, wv in acc.items():
            groups[name].add([v.index], wv / tot, "REPLACE")
    ob.parent = rig
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True

    mat = bpy.data.materials.new("Mat_Vest")
    mat.use_nodes = True
    nt = mat.node_tree
    a = nt.nodes.new("ShaderNodeAttribute")
    a.attribute_name = "Tint"
    bsdf = nt.nodes.get("Principled BSDF")
    nt.links.new(a.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(a.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 0.22
    bsdf.inputs["Roughness"].default_value = 0.85
    me.materials.clear()
    me.materials.append(mat)

    bmesh.ops.delete(skin, geom=dead, context="FACES")
    skin.to_mesh(body.data)
    skin.free()
    log("pele escondida", len(dead), "faces")

    keep = {body, ob} | {o for o in bpy.data.objects if o.type == "MESH" and o.name in
                         ("hair__undercut_topete", "eye__padrao", "bottom__calca", "feet__botas")}
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = o not in keep
            if o in keep and o.data.shape_keys:
                for kb in o.data.shape_keys.key_blocks[1:]:
                    kb.value = LOOK.get(kb.name, 0.0)
    scene = bpy.context.scene
    cam = bpy.data.objects.new("VEST_Cam", bpy.data.cameras.new("VEST_Cam"))
    scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 2.15
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = 600, 800
    target = Vector((0, 0, 0.93))

    def shoot(tag, ang):
        a = math.radians(ang)
        cam.location = target + Vector((math.sin(a) * 6, -math.cos(a) * 6, 0.4))
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(OUT, f"{NAME}_{tag}.png")
        bpy.ops.render.render(write_still=True)

    for vname, ang in (("frente", 0), ("tres_quartos", 40), ("perfil", 90), ("costas", 180)):
        shoot(vname if vname != "frente" else "frente_r", ang)
    for act_name, frame in (("Idle", 30), ("Run", 5), ("Run", 14), ("Attack", 13)):
        act = bpy.data.actions.get(act_name)
        if act is None:
            continue
        rig.animation_data.action = act
        try:
            rig.animation_data.action_slot = act.slots[0]
        except (AttributeError, IndexError):
            pass
        scene.frame_set(frame)
        shoot(f"anim_{act_name}_{frame}", 30)
    rig.animation_data.action = None
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, f"{NAME}_encaixe.blend"), copy=True, compress=True)
    log("pronto")


main()

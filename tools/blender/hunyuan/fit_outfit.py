"""Encaixa uma roupa gerada no Hunyuan (manequim vestido, de frente) no corpo do herói.

blender -b -P fit_outfit.py -- <roupa.glb> <nome> [--anim]

Só lê tools/blender/source/SK_Hero_Hunyuan.blend (não salva nele). Saídas em
docs/art/hero_creator/roupas/:
  <nome>_encaixe.blend     peças prontas, com pesos dos ossos (para levar ao GLB depois)
  <nome>_<vista>.png       herói vestido em 4 vistas (+ quadros de animação com --anim)

Passos: alinha o manequim ao corpo por marcos (sola, virilha, axila; largura das
pernas e do tronco), gira os braços para a direção dos braços do herói, apaga o que
é pele do manequim (cabeça, mãos e trechos nus do braço), empurra tudo para fora da
pele com folga, separa em peças pelo pedaço do corpo que cada ponto cobre e copia os
pesos dos ossos do ponto do corpo mais perto.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
SRC = os.path.join(PROJECT, "tools", "blender", "source", "SK_Hero_Hunyuan.blend")
OUT = os.path.join(PROJECT, "docs", "art", "hero_creator", "roupas")
ARGS = sys.argv[sys.argv.index("--") + 1:]
GLB, NAME = ARGS[0], ARGS[1]
LOOK = {"body_masculine": 1.0, "shoulders_wide": 0.8, "body_muscular": 0.55}
TARGET_TRIS = 40000
GAP = 0.006          # folga mínima entre roupa e pele
REG = {1: "head", 2: "neck", 3: "torso", 4: "pelvis", 5: "upperarm", 6: "forearm", 7: "hand",
       8: "thigh", 9: "calf", 10: "foot"}

# peça -> (material, cor)
PIECES = {
    "top": ("Mat_Leather", "#6b4329"),
    "arms": ("Mat_Leather", "#6b4329"),
    "bottom": ("Mat_Pants", "#3a2a22"),
    "feet": ("Mat_Leather", "#5a3a24"),
}


def log(*a):
    print("FIT", *a, flush=True)


# --------------------------------------------------------------------------------------
def load_outfit():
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
    me = bpy.data.meshes.new("Outfit")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("Outfit", me)
    bpy.context.scene.collection.objects.link(ob)
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    dec = ob.modifiers.new("Decimate", "DECIMATE")
    dec.ratio = min(1.0, TARGET_TRIS / tris)
    dec.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier="Decimate")
    log("malha", tris, "->", len(ob.data.polygons), "faces")
    return ob


def slice_x(cos, z, half=0.006):
    return sorted(c.x for c in cos if abs(c.z - z) < half)


def clusters(xs, gap=0.025):
    out = []
    for x in xs:
        if out and x - out[-1][1] < gap:
            out[-1][1] = x
        else:
            out.append([x, x])
    return out


def landmarks(cos):
    """sola, virilha, axila, centro x, largura das pernas, largura e centro y do tronco."""
    zs = [c.z for c in cos]
    sole, top = min(zs), max(zs)
    h = top - sole
    cx = sum(c.x for c in cos) / len(cos)
    crotch = min((c.z for c in cos if abs(c.x - cx) < 0.012 and c.z > sole + 0.25 * h), default=sole + 0.45 * h)
    armpit = None
    z = crotch + 0.12 * h
    while z < sole + 0.95 * h:
        if len(clusters(slice_x(cos, z))) == 1:
            armpit = z
            break
        z += 0.004 * h
    armpit = armpit or crotch + 0.3 * h
    # largura das pernas: centros das duas pernas no meio da coxa
    zt = crotch - 0.12 * h
    cl = clusters(slice_x(cos, zt))
    legs = [(a + b) / 2 for a, b in cl]
    leg_sep = (max(legs) - min(legs)) if len(legs) >= 2 else 0.2 * h
    # tronco: aglomerado do meio na cintura
    zw = crotch + 0.45 * (armpit - crotch)
    cl = clusters(slice_x(cos, zw))
    mid = min(cl, key=lambda c: abs((c[0] + c[1]) / 2 - cx))
    torso_w = mid[1] - mid[0]
    ys = [c.y for c in cos if abs(c.z - zw) < 0.01 and mid[0] <= c.x <= mid[1]]
    torso_d = max(ys) - min(ys)
    torso_y = (max(ys) + min(ys)) / 2
    return dict(sole=sole, top=top, crotch=crotch, armpit=armpit, cx=cx, leg_sep=leg_sep,
                torso_w=torso_w, torso_d=torso_d, torso_y=torso_y, waist=zw)


def piecewise(z, src, dst):
    for i in range(len(src) - 1):
        if z <= src[i + 1] or i == len(src) - 2:
            t = (z - src[i]) / (src[i + 1] - src[i])
            return dst[i] + t * (dst[i + 1] - dst[i])


def arm_axis(cos, L, side):
    """direção média do braço (do ombro ao punho) no manequim, pelo meio dos aglomerados laterais."""
    pts = []
    z = L["armpit"] - 0.02
    while z > L["crotch"] - 0.05:
        cl = clusters(slice_x(cos, z))
        if len(cl) >= 3:
            c = cl[-1] if side > 0 else cl[0]
            pts.append(Vector(((c[0] + c[1]) / 2, 0, z)))
        z -= 0.01
    if len(pts) < 4:
        return None
    a, b = pts[0], pts[-1]
    return (b - a).normalized(), a


# --------------------------------------------------------------------------------------
def main():
    bpy.ops.wm.open_mainfile(filepath=SRC)
    rig = bpy.data.objects["HB_Rig"]
    body = bpy.data.objects["Body"]
    rig.animation_data.action = None
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    if body.data.shape_keys:
        for kb in body.data.shape_keys.key_blocks[1:]:
            kb.value = LOOK.get(kb.name, 0.0)
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    bev = body.evaluated_get(dg)
    bme = bev.to_mesh()
    bcos = [body.matrix_world @ v.co for v in bme.vertices]
    bvh = BVHTree.FromPolygons(bcos, [tuple(p.vertices) for p in bme.polygons])
    col = body.data.color_attributes["Region"]
    vreg = [3] * len(bcos)
    for poly in body.data.polygons:
        c = col.data[poly.loop_indices[0]].color
        r = sum(1 << b for b in range(4) if c[b] > 0.5)
        for vi in poly.vertices:
            vreg[vi] = r
    kd = KDTree(len(bcos))
    for i, c in enumerate(bcos):
        kd.insert(c, i)
    kd.balance()
    B = landmarks(bcos)
    log("corpo", {k: round(v, 3) for k, v in B.items()})

    ob = load_outfit()
    me = ob.data
    cos = [v.co.copy() for v in me.vertices]
    M = landmarks(cos)
    log("manequim", {k: round(v, 3) for k, v in M.items()})

    # 1. vertical por marcos; horizontal por zona (pernas / tronco)
    zsrc = (M["sole"], M["crotch"], M["armpit"], M["top"])
    zdst = (B["sole"], B["crotch"], B["armpit"], B["armpit"] + (M["top"] - M["armpit"]) * (B["armpit"] - B["crotch"]) / (M["armpit"] - M["crotch"]))
    sx_leg = B["leg_sep"] / M["leg_sep"]
    sx_torso = B["torso_w"] / M["torso_w"]
    sy_torso = B["torso_d"] / M["torso_d"]
    log("escalas pernas", round(sx_leg, 3), "tronco", round(sx_torso, 3), round(sy_torso, 3))
    arms = {s: arm_axis(cos, M, s) for s in (1, -1)}
    out = []
    for c in cos:
        z = piecewise(c.z, zsrc, zdst)
        t = min(1.0, max(0.0, (c.z - M["crotch"] + 0.03) / 0.06))     # pernas -> tronco
        sx = sx_leg + (sx_torso - sx_leg) * t
        x = (c.x - M["cx"]) * sx
        y = (c.y - M["torso_y"]) * sy_torso + B["torso_y"]
        out.append(Vector((x, y, z)))

    # 2. braços: gira em torno do ombro para a direção do braço do herói
    for side in (1, -1):
        if arms[side] is None:
            continue
        mdir, mtop = arms[side]
        s = ".l" if side > 0 else ".r"
        ua = rig.data.bones["upperarm" + s]
        hand = rig.data.bones["hand" + s]
        bdir = (hand.head_local - ua.head_local).normalized()
        # pivô: ombro do manequim levado para o espaço do herói
        piv_m = Vector(((mtop.x - M["cx"]) * sx_torso, 0, piecewise(mtop.z, zsrc, zdst)))
        mdir2 = Vector((mdir.x * sx_torso, 0, mdir.z * (zdst[2] - zdst[1]) / (zsrc[2] - zsrc[1]))).normalized()
        bdir2 = Vector((bdir.x, 0, bdir.z)).normalized()
        q = mdir2.rotation_difference(bdir2)
        piv_b = Vector((ua.head_local.x, 0, ua.head_local.z))
        half_w = M["torso_w"] * 0.5 * sx_torso
        for i, c in enumerate(cos):
            p = out[i]
            if side * p.x <= half_w * 0.95 or c.z < M["crotch"] - 0.02:
                continue
            w = min(1.0, max(0.0, (side * p.x - half_w * 0.95) / 0.04))
            w *= min(1.0, max(0.0, (zdst[2] + 0.06 - p.z) / 0.08))     # ombreira gira menos
            local = Vector((p.x - piv_m.x, 0, p.z - piv_m.z))
            moved = q @ local + piv_b
            tgt = Vector((moved.x, p.y, moved.z))
            out[i] = p.lerp(tgt, w)
        log("braço", s, "giro", round(math.degrees(q.angle), 1), "graus")

    for v, p in zip(me.vertices, out):
        v.co = p
    me.update()

    # 3. cada ponto: osso mais perto (eixo), peça, e projeção na pele do herói na mesma
    #    direção, com o relevo que tinha sobre o "corpo liso" do manequim
    segs = []
    for b in rig.data.bones:
        n = b.name.split(".")[0]
        if b.use_deform and n in ("hips", "spine", "chest", "neck", "head", "shoulder", "upperarm",
                                  "lowerarm", "hand", "upperleg", "lowerleg", "foot", "toes"):
            segs.append((b.name, b.head_local.copy(), b.tail_local.copy()))

    def seg_of(p):
        best = None
        for name, h, t in segs:
            ax = t - h
            u = max(0.0, min(1.0, (p - h).dot(ax) / ax.length_squared))
            c = h + ax * u
            d = (p - c).length
            if best is None or d < best[0]:
                best = (d, name, u, c)
        return best

    knee = rig.data.bones["lowerleg.l"].head_local.z

    def part_for(name, u, p):
        n = name.split(".")[0]
        if n in ("head", "hand"):
            return None
        if n == "neck":
            return None if u > 0.35 else "top"
        if n == "upperarm":
            return "top" if u < 0.55 else None
        if n == "lowerarm":
            return "arms" if u > 0.2 else None
        if n in ("hips", "spine", "chest", "shoulder"):
            return "top" if p.z > B["crotch"] + 0.10 else "bottom"
        if n in ("foot", "toes") or (n == "lowerleg" and p.z < knee + 0.03):
            return "feet"
        return "bottom"

    verts = me.vertices
    info, rad = [], []
    for v in verts:
        d, name, u, c = seg_of(v.co)
        info.append([part_for(name, u, v.co), c, name])
        rad.append(d)
    # relevo = raio do ponto - raio médio da vizinhança larga (ombreira, cinto, bolsa, dobra da bota)
    nb = [[] for _ in verts]
    for e in me.edges:
        a, b = e.vertices
        nb[a].append(b)
        nb[b].append(a)
    smooth = rad[:]
    for _ in range(40):
        smooth = [sum(smooth[k] for k in nb[i]) / len(nb[i]) if nb[i] else smooth[i] for i in range(len(verts))]
    moved = 0
    for i, v in enumerate(verts):
        part, c, name = info[i]
        if part is None:
            continue
        dirv = v.co - c
        if dirv.length < 1e-6:
            continue
        dirv.normalize()
        hit, nrm, fi, dist = bvh.ray_cast(c, dirv, 0.6)
        if hit is None:
            loc, nrm, fi, dist = bvh.find_nearest(v.co)
            hit = loc
        relief = max(0.0, min(0.06, rad[i] - smooth[i]))
        v.co = hit + dirv * (GAP + relief * 1.2)
        moved += 1
    me.update()
    info = [(x[0],) for x in info]
    log("pontos levados para a pele do herói", moved, "de", len(verts))

    # 5. separa em peças (por face: maioria dos vértices)
    bkey = {i: {} for i in range(len(bcos))}
    gnames = {g.index: g.name for g in body.vertex_groups}
    for v in body.data.vertices:
        for g in v.groups:
            if g.weight > 0.001:
                bkey[v.index][gnames[g.group]] = g.weight
    pieces = []
    for pname, (mat_name, hexc) in PIECES.items():
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.verts.ensure_lookup_table()
        kill = []
        for f in bm.faces:
            parts = [info[v.index][0] for v in f.verts]
            if max(set(parts), key=parts.count) != pname:
                kill.append(f)
        bmesh.ops.delete(bm, geom=kill, context="FACES")
        loose = [v for v in bm.verts if not v.link_faces]
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
        # pedacinhos soltos (ilhas pequenas) saem
        idx_map = {}
        for v in bm.verts:
            idx_map[v.index] = v
        nm = bpy.data.meshes.new(f"{NAME}_{pname}")
        bm.to_mesh(nm)
        bm.free()
        if not nm.vertices:
            continue
        po = bpy.data.objects.new(f"{pname}__{NAME}", nm)
        bpy.context.scene.collection.objects.link(po)
        mat = bpy.data.materials.get(mat_name) or bpy.data.materials.new(mat_name)
        nm.materials.append(mat)
        po["fit_color"] = hexc
        # pesos do ponto do corpo mais perto
        for vg in body.vertex_groups:
            po.vertex_groups.new(name=vg.name)
        for v in nm.vertices:
            vi = kd.find(v.co)[1]
            for g, w in bkey[vi].items():
                po.vertex_groups[g].add([v.index], w, "REPLACE")
        po.parent = rig
        arm = po.modifiers.new("Armature", "ARMATURE")
        arm.object = rig
        for p in nm.polygons:
            p.use_smooth = True
        pieces.append(po)
        log("peça", po.name, len(nm.vertices), "vértices")
    bpy.data.objects.remove(ob, do_unlink=True)
    bev.to_mesh_clear()

    # 6. renders
    os.makedirs(OUT, exist_ok=True)
    keep = set(pieces) | {body} | {o for o in bpy.data.objects if o.type == "MESH" and o.name in ("hair__undercut_topete", "eye__padrao")}
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = o not in keep
    for o in pieces:
        m = o.data.materials[0]
        m.use_nodes = True
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            h = o["fit_color"].lstrip("#")
            bsdf.inputs["Base Color"].default_value = tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)) + (1,)
            bsdf.inputs["Roughness"].default_value = 0.8
    scene = bpy.context.scene
    cam = bpy.data.objects.new("FIT_Cam", bpy.data.cameras.new("FIT_Cam"))
    scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 2.15
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = 600, 800
    target = Vector((0, 0, 0.93))

    def shoot(tag):
        for vname, ang in (("frente", 0), ("tres_quartos", 40), ("perfil", 90), ("costas", 180)):
            a = math.radians(ang)
            cam.location = target + Vector((math.sin(a) * 6, -math.cos(a) * 6, 0.4))
            cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
            scene.render.filepath = os.path.join(OUT, f"{NAME}_{tag}_{vname}.png")
            bpy.ops.render.render(write_still=True)

    shoot("parado")
    if "--anim" in ARGS:
        for act_name, frame in (("Run", 5), ("Run", 14), ("Attack", 13), ("Jump", 12)):
            act = bpy.data.actions.get(act_name)
            if act is None:
                continue
            rig.animation_data.action = act
            try:
                rig.animation_data.action_slot = act.slots[0]
            except (AttributeError, IndexError):
                pass
            scene.frame_set(frame)
            a = math.radians(40)
            cam.location = target + Vector((math.sin(a) * 6, -math.cos(a) * 6, 0.4))
            cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
            scene.render.filepath = os.path.join(OUT, f"{NAME}_anim_{act_name}_{frame}.png")
            bpy.ops.render.render(write_still=True)
        rig.animation_data.action = None
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, f"{NAME}_encaixe.blend"), copy=True, compress=True)
    log("pronto", [o.name for o in pieces])


main()

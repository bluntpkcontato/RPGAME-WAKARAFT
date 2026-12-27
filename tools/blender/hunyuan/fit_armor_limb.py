"""Luvas ou botas de armadura recortadas da armadura INTEIRA gerada no Hunyuan.

blender -b -P fit_armor_limb.py -- <armadura_inteira.glb> <pasta_vistas> <nome> <luva|bota|elmo>

luva: braçadeira + manopla, do cotovelo à ponta dos dedos. Cada lado vai do eixo do braço da
      armadura para o do herói em dois trechos (cotovelo→punho, punho→ponta dos dedos): gira,
      estica no comprimento e abre o bastante para o braço caber, sem mexer na forma em volta.
bota: do chão à boca da bota; a caixa de cada pé da armadura vai para a caixa do pé do herói.
elmo: do queixo para cima; uma escala só (largura/fundo da cabeça do herói com folga), queixo
      no queixo, peso todo no osso da cabeça (peça rígida; a cabeça some no jogo).
Pesos da pele logo abaixo (cada lado só do próprio membro). Cor: dourado pela forma.
Sai assets/characters/hero/outfits/{gloves,feet}__<nome>.glb e renders em roupas/dragao/pecas.
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.interpolate import poly_3d_calc

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import armor_cut as ac  # noqa: E402

PROJECT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
SRC = os.environ.get("HERO_BLEND") or os.path.join(PROJECT, "tools", "blender", "source", "SK_Hero_Tripo.blend")
GLB, VIEWS_DIR, NAME, KIND = sys.argv[sys.argv.index("--") + 1:][:4]
DOC = ac.doc_dir(NAME, "pecas")
SLOT = {"luva": "gloves", "bota": "feet", "elmo": "helm"}[KIND]
GAME = os.path.join(PROJECT, "assets", "characters", "hero", "outfits", f"{SLOT}__{NAME}.glb")
LOOK = {"body_masculine": 1.0, "shoulders_wide": 0.8, "body_muscular": 0.3}
GAP = 0.012
BOOT_TOP_OVER = 0.035    # a boca da bota sobe isto acima da barra da calça
HELM_ROOM = 1.12         # folga do elmo em volta da cabeça
HAND = bool(ac.F.get("luva_mao", 1))   # set.json "alturas": {"luva_mao": 0} = braçadeira, mão do herói à mostra


def log(*a):
    print("LIMB", *a, flush=True)


def centroid(pts):
    return sum(pts, Vector()) / len(pts)


def ring(pts, z, h):
    sel = []
    while len(sel) < 8:
        sel = [p for p in pts if abs(p.z - z) < h]
        h *= 1.4
    return centroid(sel)


def radius(pts, a, b, q=0.85):
    ax = (b - a).normalized()
    ds = sorted(((p - a) - ax * (p - a).dot(ax)).length for p in pts if 0.1 < (p - a).dot(ax) / (b - a).length < 0.9)
    return ds[int(len(ds) * q)] if ds else 0.04


def skin_axis(pts, b0, b1):
    """Eixo pelo MEIO da pele (o osso não passa no centro do braço): centros de duas fatias."""
    ax = b1 - b0
    L = ax.length
    ax = ax / L
    us = [((p - b0).dot(ax) / L, p) for p in pts]
    c0 = centroid([p for u, p in us if 0.05 < u < 0.3])
    c1 = centroid([p for u, p in us if 0.7 < u < 0.95])
    d = (c1 - c0).normalized()
    return c0 + d * (b0 - c0).dot(d), c0 + d * (b1 - c0).dot(d)


def main():
    os.makedirs(DOC, exist_ok=True)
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

    def skin(wanted, side):
        return [bcos[i] for i in {i for k, r in enumerate(regs) if r in wanted for i in polys[k]} if bcos[i].x * side > 0]

    ob, H = ac.load_armor(GLB, VIEWS_DIR, f"{SLOT}__{NAME}")
    ac.paint_from_sheet(ob, H, VIEWS_DIR)
    F = ac.F
    if KIND == "luva":
        low = F["fingers"] - 0.02 if HAND else F["wrist"] - 0.012   # sem mão: braçadeira até o pulso
        ac.cut(ob, H, lambda p, f, ax: low <= f <= F["elbow"]
               and ax > (F["arm_inner"] if f > F["belt"] else F.get("luva_dentro", F["waist_half"])))
    elif KIND == "elmo":
        ac.cut(ob, H, lambda p, f, ax: f >= F["neck"] - 0.008 and ax < F["helm_half"], min_share=0.5)
    else:
        ac.cut(ob, H, lambda p, f, ax: f <= F["cuff"])
    ac.mark_sharp(ob)
    me = ob.data
    g = [v.co.copy() for v in me.vertices]
    out = [c.copy() for c in g]
    pants_hem = ac.boot_top(rig)   # barra da calça (a mesma conta de fit_armor_pants)

    if KIND == "elmo":
        head = [bcos[i] for i in {i for k, r in enumerate(regs) if r == 1 for i in polys[k]}]
        core = [c for c in g if c.z < (F["neck"] + 0.1) * H]
        span = lambda pts, k: max(p[k] for p in pts) - min(p[k] for p in pts)
        mid = lambda pts, k: (max(p[k] for p in pts) + min(p[k] for p in pts)) / 2
        s = max(span(head, 0) / span(core, 0), span(head, 1) / span(core, 1)) * HELM_ROOM
        a0 = Vector((mid(core, 0), mid(core, 1), min(c.z for c in g)))
        b0 = Vector((mid(head, 0), mid(head, 1), min(c.z for c in head)))
        out = [b0 + (c - a0) * s for c in g]
        log("elmo escala", round(s, 3), "tamanho", tuple(round(span(out, k), 3) for k in range(3)))
    for side in (() if KIND == "elmo" else (1, -1)):
        ids = [i for i, c in enumerate(g) if c.x * side > 0]
        pa = [g[i] for i in ids]
        if KIND == "bota":
            foot = skin((10,), side) + [p for p in skin((9,), side) if p.z < pants_hem + BOOT_TOP_OVER]
            lo_a = Vector((min(p.x for p in pa), min(p.y for p in pa), 0.0))
            hi_a = Vector((max(p.x for p in pa), max(p.y for p in pa), max(p.z for p in pa)))
            lo_b = Vector((min(p.x for p in foot) - GAP, min(p.y for p in foot) - GAP, min(p.z for p in foot)))
            hi_b = Vector((max(p.x for p in foot) + GAP, max(p.y for p in foot) + GAP, pants_hem + BOOT_TOP_OVER))
            for i in ids:
                t = Vector([(g[i][k] - lo_a[k]) / (hi_a[k] - lo_a[k]) for k in range(3)])
                out[i] = Vector([lo_b[k] + t[k] * (hi_b[k] - lo_b[k]) for k in range(3)])
            log("bota", side, "armadura", tuple(round(v, 3) for v in hi_a - lo_a),
                "herói", tuple(round(v, 3) for v in hi_b - lo_b))
            continue
        # luva: eixo da armadura (cotovelo, punho, ponta) e do herói
        e_a = ring(pa, F["elbow"] * H - 0.02 * H, 0.01 * H)
        w_a = ring(pa, F["wrist"] * H, 0.01 * H)
        t_a = min(pa, key=lambda p: p.z)
        if not HAND:   # braçadeira: a linha do braço passa pelo meio das metades de cima e de baixo da peça
            zs = sorted(p.z for p in pa)
            zm = zs[len(zs) // 2]
            up = centroid([p for p in pa if p.z >= zm])
            dn = centroid([p for p in pa if p.z < zm])
            line = lambda z: up + (dn - up) * ((z - up.z) / (dn.z - up.z))
            e_a, w_a = line(e_a.z), line(w_a.z)
        sfx = ".l" if side > 0 else ".r"
        e_b = rig.data.bones["lowerarm" + sfx].head_local.copy()
        w_b = rig.data.bones["hand" + sfx].head_local.copy()
        hand = skin((7,), side)
        hand_dir = (w_b - e_b).normalized()
        t_b = max(hand, key=lambda p: (p - w_b).dot(hand_dir))
        fore = skin((6,), side)
        segs = []
        e_b, w_b = skin_axis(fore, e_b, w_b)
        w_b2, t_b = skin_axis(hand, w_b, t_b)
        for (a0, a1), (b0, b1), pts in (((e_a, w_a), (e_b, w_b), fore), ((w_a, t_a), (w_b, t_b), hand)):
            q = (a1 - a0).normalized().rotation_difference((b1 - b0).normalized())
            k_len = (b1 - b0).length / (a1 - a0).length
            ra = radius([g[i] for i in ids], a0, a1, 0.8)
            rb = radius(pts, b0, b1, 0.9) + GAP
            k_rad = max(rb / ra, k_len * 0.8)
            segs.append((a0, a1, b0, q, k_len, k_rad))
            log("luva", side, "trecho giro", round(math.degrees(q.angle), 1), "comprimento", round(k_len, 3),
                "abre", round(k_rad, 3))

        def place(p, s):
            a0, a1, b0, q, k_len, k_rad = s
            ax = (a1 - a0).normalized()
            d = p - a0
            along = ax * d.dot(ax)
            return b0 + q @ (along * k_len + (d - along) * k_rad)
        L0 = (w_a - e_a).length
        axis = (w_a - e_a).normalized()
        for i in ids:
            u = (g[i] - e_a).dot(axis) / L0          # 0 cotovelo, 1 punho
            p0, p1 = place(g[i], segs[0]), place(g[i], segs[1])
            if not HAND:
                out[i] = p0
                continue
            t = min(1.0, max(0.0, (u - 0.9) / 0.2))
            t = t * t * (3 - 2 * t)
            out[i] = p0.lerp(p1, t)
    for v, p in zip(me.vertices, out):
        v.co = p
    me.update()

    # pesos da pele logo abaixo, cada lado só do próprio membro
    wanted = {"luva": (5, 6, 7) if HAND else (5, 6), "bota": (9, 10), "elmo": (1,)}[KIND]
    gnames = {vg.index: vg.name for vg in body.vertex_groups}
    weights = [{gnames[x.group]: x.weight for x in v.groups if x.weight > 0.001} for v in body.data.vertices]
    trees = {}
    for side in (1, -1):
        ids = [k for k, r in enumerate(regs) if r in wanted and bcos[polys[k][0]].x * side > 0]
        trees[side] = (BVHTree.FromPolygons(bcos, [polys[k] for k in ids]), ids)
    groups = {vg.name: ob.vertex_groups.new(name=vg.name) for vg in body.vertex_groups}
    for i, v in enumerate(me.vertices):
        if KIND == "elmo":
            groups["head"].add([i], 1.0, "REPLACE")
            continue
        tree, ids = trees[1 if g[i].x > 0 else -1]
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
    ac.armor_material(ob)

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
    log("exportado", GAME, os.path.getsize(GAME) // 1024, "KB")

    keep = {ob, body} | {o for o in bpy.data.objects if o.name in ("hair__undercut_topete", "eye__padrao", "bottom__bermuda")}
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = o not in keep
            if o in keep and o.data.shape_keys:
                for kb in o.data.shape_keys.key_blocks[1:]:
                    kb.value = LOOK.get(kb.name, 0.0)
    scene = bpy.context.scene
    cam = bpy.data.objects.new("LIMB_Cam", bpy.data.cameras.new("LIMB_Cam"))
    scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = {"luva": 1.1, "bota": 0.8, "elmo": 0.9}[KIND]
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = 600, 600
    target = Vector((0.0, 0, {"luva": 1.0, "bota": 0.2, "elmo": 1.62}[KIND]))

    def shoot(tag, ang):
        a = math.radians(ang)
        cam.location = target + Vector((math.sin(a) * 6, -math.cos(a) * 6, 0.3))
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(DOC, f"{KIND}_{tag}.png")
        bpy.ops.render.render(write_still=True)

    for vname, ang in (("frente", 0), ("tres_quartos", 40), ("perfil", 90), ("costas", 180)):
        shoot(vname, ang)
    for act_name, frame in (("Run", 5), ("Attack", 13)):
        act = bpy.data.actions.get(act_name)
        if act is None:
            continue
        rig.animation_data.action = act
        try:
            rig.animation_data.action_slot = act.slots[0]
        except (AttributeError, IndexError):
            pass
        scene.frame_set(frame)
        shoot(f"{act_name}_{frame}", 30)
    log("pronto")


main()

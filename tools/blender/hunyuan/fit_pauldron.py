"""Encaixa uma ombreira gerada no Hunyuan (peça rígida) nos dois ombros do herói e exporta.

blender -b -P fit_pauldron.py -- <ombreira.glb> <vista_de_fora_rgba.png> <nome> [giro_graus]

A imagem é a ombreira ESQUERDA vista de fora (perfil do herói, frente dele à esquerda da
imagem); o Hunyuan devolve essa vista olhando para -Y, e <giro_graus> (90) a leva para +X.
Sem deformar a peça: um giro de inclinação, uma escala e um deslocamento, escolhidos para o
alto do ombro ficar no vão da casca. O lado direito é o espelho. Pesos fixos por peça
(metade ombro, metade braço: acompanha o braço sem entrar no pescoço).
Saídas: assets/characters/hero/outfits/shoulder__<nome>.glb e renders em roupas/dragao/.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fit_helm as fh  # noqa: E402  (Art, pintura por material, limpeza de pedaços)

args = sys.argv[sys.argv.index("--") + 1:]
GLB, VIEW_PNG, NAME = args[:3]
YAW = float(args[3]) if len(args) > 3 else 90.0
OUT = os.path.join(fh.PROJECT, "assets", "characters", "hero", "outfits", f"shoulder__{NAME}.glb")
DOC = os.path.join(fh.OUT_DOC, "dragao")
FACES = 9000
GAP = 0.012          # folga da pele: a ombreira assenta no ombro nu (gibão também é armadura)
WRAP = 1.45          # largura da ombreira (frente-trás) em relação à espessura do braço no ombro
INSIDE = 0.7
ARM_SHARE = 0.6      # quanto a ombreira segue o braço (o resto segue a clavícula)
# + leva as lâminas (que o Hunyuan põe para fora e para baixo) a descer pelo braço
TILTS = (0, 12, 24, 36)
GOLD_SHARE = 0.15    # fração da peça que vira dourado (bordas, espinhos, rebite)
# vermelho do set (o mesmo do elmo, tirado da folha) para as peças combinarem (sRGB)
SET_RED = (0.63, 0.29, 0.23)
# o alto do ombro precisa de casca por cima, na frente e atrás; a casca é um arco aberto
# nas duas pontas em X (o braço passa por ele), então dentro, fora e embaixo ficam livres
COVER = [Vector(d).normalized() for d in ((0, 0, 1), (0, -1, 0), (0, 1, 0), (0, -1, 1), (0, 1, 1))]


def log(*a):
    print("PAULDRON", *a, flush=True)


def load_piece():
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
    me = bpy.data.meshes.new(f"shoulder__{NAME}")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(f"shoulder__{NAME}", me)
    bpy.context.scene.collection.objects.link(ob)
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    dec = ob.modifiers.new("Decimate", "DECIMATE")
    dec.ratio = min(1.0, FACES / tris)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier="Decimate")
    fh.drop_bits(me)
    me.transform(Matrix.Rotation(math.radians(YAW), 4, "Z"))
    lo = Vector([min(v.co[k] for v in me.vertices) for k in range(3)])
    hi = Vector([max(v.co[k] for v in me.vertices) for k in range(3)])
    me.transform(Matrix.Translation(-(lo + hi) / 2))
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.update()
    log("malha", tris, "->", len(me.polygons), "tamanho", tuple(round(v, 3) for v in (hi - lo)))
    return ob


def view_angle(ob, png):
    """O Hunyuan pode girar a peça em relação à foto: acha o giro (em Z) da câmera em que a
    silhueta da malha mais coincide com a da imagem. Devolve (direção, eixo direita)."""
    import numpy as np
    img = bpy.data.images.load(png)
    w, h = img.size
    alpha = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1, :, 3] > 0.5
    ys, xs = np.nonzero(alpha)
    G = 64

    def grid(mask_pts_u, mask_pts_v):
        u0, u1, v0, v1 = mask_pts_u.min(), mask_pts_u.max(), mask_pts_v.min(), mask_pts_v.max()
        g = np.zeros((G, G), bool)
        iu = ((mask_pts_u - u0) / (u1 - u0 + 1e-9) * (G - 1)).astype(int)
        iv = ((mask_pts_v - v0) / (v1 - v0 + 1e-9) * (G - 1)).astype(int)
        g[iv, iu] = True
        return g, (u1 - u0) / (v1 - v0 + 1e-9)
    target, t_aspect = grid(xs.astype(float), (h - ys).astype(float))
    me = ob.data
    pts = np.array([list(p.center) for p in me.polygons] + [list(v.co) for v in me.vertices])
    best = None
    for deg in range(-90, 91, 5):
        r = Matrix.Rotation(math.radians(deg), 3, "Z")
        d, right = r @ Vector((-1, 0, 0)), r @ Vector((0, 1, 0))
        u = pts @ np.array(right)
        g, aspect = grid(u, pts[:, 2])
        g = g | np.roll(g, 1, 0) | np.roll(g, 1, 1) | np.roll(g, -1, 0) | np.roll(g, -1, 1)
        iou = (g & target).sum() / (g | target).sum() - abs(np.log(aspect / t_aspect)) * 0.3
        if best is None or iou > best[0]:
            best = (iou, deg, d, right)
    log("vista da foto: giro", best[1], "coincidência", round(float(best[0]), 3))
    return best[2], best[3]


def gold_by_shape(ob, share=GOLD_SHARE):
    """Numa foto em 3/4 as bordas finas não caem no lugar com projeção reta. O dourado vai
    onde a forma salta da superfície alisada (bordas das placas, espinhos, rebite); o resto
    fica com a cor da placa. As duas cores vêm da pintura projetada."""
    import numpy as np
    me = ob.data
    col = me.color_attributes["Tint"]
    cols = np.array([list(c.color[:3]) for c in col.data])
    uniq = np.unique(cols.round(4), axis=0)
    gold = min(uniq, key=lambda c: c[0] - c[1])
    lin = lambda x: x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4
    red = np.array([lin(v) for v in SET_RED])
    co = np.array([list(v.co) for v in me.vertices])
    near = [[] for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        near[a].append(b)
        near[b].append(a)
    sm = co.copy()
    for _ in range(12):
        sm = np.array([sm[ns].mean(0) if ns else sm[i] for i, ns in enumerate(near)])
    disp = np.linalg.norm(co - sm, axis=1)
    lab = disp > np.percentile(disp, 100 * (1 - share))
    for _ in range(4):   # voto dos vizinhos: sem pontinhos soltos
        cur = lab.copy()
        for i, ns in enumerate(near):
            if ns:
                k = cur[ns].sum() + cur[i]
                lab[i] = k * 2 > len(ns) + 1
    for i, c in enumerate(col.data):
        c.color = (*(gold if lab[i] else red), 1.0)
    log("dourado pela forma", int(lab.sum()), "de", len(lab))


def shoulder_points(body, joint):
    keys = body.data.shape_keys.key_blocks
    base = [v.co.copy() for v in body.data.vertices]
    cos = [c.copy() for c in base]
    for kb in keys[1:]:
        w = fh.LOOK.get(kb.name, 0.0)
        if w:
            for i, d in enumerate(kb.data):
                cos[i] += (d.co - base[i]) * w
    pts = [c for c in cos if (c - joint).length < 0.13 and c.z > joint.z - 0.05 and c.x > joint.x - 0.05]
    return pts


def covered(tree, q, s):
    loc, nrm, _i, _d = tree.find_nearest(q)
    if loc is None or (q - loc).length * s < GAP or (q - loc).dot(nrm) < 0:
        return False
    return all(tree.ray_cast(q, d)[0] is not None for d in COVER)


def body_coords(body):
    keys = body.data.shape_keys.key_blocks
    base = [v.co.copy() for v in body.data.vertices]
    cos = [c.copy() for c in base]
    for kb in keys[1:]:
        w = fh.LOOK.get(kb.name, 0.0)
        if w:
            for i, d in enumerate(kb.data):
                cos[i] += (d.co - base[i]) * w
    return cos


def fit(ob, body, rig):
    """Encaixe guiado pela anatomia, sem deformar a peça:
    1. gira (em Y) para as lâminas descerem na direção do braço;
    2. escala para a largura frente-trás abraçar o braço no ombro (WRAP);
    3. põe a cúpula sobre o deltoide e empurra para fora, perpendicular ao braço, até a
       peça não tocar a pele (folga GAP)."""
    import numpy as np
    me = ob.data
    bone = rig.data.bones["upperarm.l"]
    joint, tail = bone.head_local.copy(), bone.tail_local.copy()
    arm = (tail - joint).normalized()
    arm_xz = Vector((arm.x, 0, arm.z)).normalized()
    out = Vector((-arm_xz.z, 0, arm_xz.x))          # perpendicular ao braço, para fora e para cima
    co = np.array([list(v.co) for v in me.vertices])
    z0, z1 = co[:, 2].min(), co[:, 2].max()
    h = z1 - z0
    dome = co[(co[:, 2] > z0 + h * 0.5) & (co[:, 2] < z1 - h * 0.2)].mean(0)
    plates = co[co[:, 2] < z0 + h * 0.3].mean(0)
    down = Vector(plates - dome)
    down_xz = Vector((down.x, 0, down.z)).normalized()
    ang = math.atan2(down_xz.x, -down_xz.z) - math.atan2(arm_xz.x, -arm_xz.z)
    rot = Matrix.Rotation(ang, 4, "Y")
    me.transform(rot)
    dome = rot @ Vector(dome)
    # espessura do braço (frente-trás) logo abaixo do ombro
    bcos = body_coords(body)
    band = [c for c in bcos if 0.04 < (c - joint).dot(arm) < 0.12
            and ((c - joint) - arm * (c - joint).dot(arm)).length < 0.12 and c.x > joint.x - 0.02]
    depth = max(c.y for c in band) - min(c.y for c in band)
    ys = [v.co.y for v in me.vertices]
    s = (depth + 2 * GAP) * WRAP / (max(ys) - min(ys))
    me.transform(Matrix.Scale(s, 4))
    dome = dome * s
    # cúpula sobre o ombro; varre de dentro para fora até a peça sair da pele
    bvh = BVHTree.FromPolygons(bcos, [p.vertices[:] for p in body.data.polygons])
    base = joint + arm * 0.03
    pts = [v.co.copy() for v in me.vertices][::3]

    def hits(k):
        off = base + out * k - dome
        n = 0
        for p in pts:
            q = p + off
            loc, nrm, _i, d = bvh.find_nearest(q)
            if loc is not None and (d < GAP or (q - loc).dot(nrm) < 0) and d < 0.08:
                n += 1
        return n / len(pts)
    log("eixo braço", tuple(round(v, 2) for v in arm_xz), "lâminas", tuple(round(v, 2) for v in down_xz),
        "fora", tuple(round(v, 2) for v in out))
    for kk in (-0.04, 0.0, 0.04, 0.08, 0.12, 0.2):
        log("toque em", kk, round(hits(kk), 3))
    k = -0.06
    while k < 0.3 and hits(k) > 0.004:
        k += 0.004
    me.transform(Matrix.Translation(base + out * k - dome))
    me.update()
    bpy.context.view_layer.update()
    log("giro", round(math.degrees(ang), 1), "braço frente-trás", round(depth, 3), "escala", round(s, 4),
        "para fora", round(k, 3), "toque", round(hits(0) if False else 0, 3),
        "tamanho", tuple(round(v, 3) for v in ob.dimensions))


def main():
    bpy.ops.wm.open_mainfile(filepath=fh.SRC)
    rig = bpy.data.objects["HB_Rig"]
    body = bpy.data.objects["Body"]
    rig.animation_data.action = None
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    for kb in body.data.shape_keys.key_blocks[1:]:
        kb.value = fh.LOOK.get(kb.name, 0.0)
    joint = rig.data.bones["upperarm.l"].head_local.copy()
    ob = load_piece()
    # pinta ANTES de inclinar: a imagem é a vista de fora (câmera em +X olhando -X,
    # direita = costas), exatamente a direção em que o Hunyuan reconstruiu a peça
    d, right = view_angle(ob, VIEW_PNG)
    fh.paint(ob, {"fora": (d, right, VIEW_PNG)})
    gold_by_shape(ob)
    fit(ob, body, rig)
    n = len(ob.data.vertices)
    for bone, w in (("upperarm.l", ARM_SHARE), ("shoulder.l", 1 - ARM_SHARE)):
        ob.vertex_groups.new(name=bone).add(list(range(n)), w, "REPLACE")
    # lado direito: espelho em X, pesos nos ossos .r
    right = ob.copy()
    right.data = ob.data.copy()
    bpy.context.scene.collection.objects.link(right)
    right.data.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
    right.data.flip_normals()
    for vg in right.vertex_groups:
        vg.name = vg.name[:-2] + ".r"
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    right.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.join()
    ob.name = f"shoulder__{NAME}"
    ob.parent = rig
    ob.modifiers.new("Armature", "ARMATURE").object = rig

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in (rig, ob):
        o.hide_set(False)
        o.hide_viewport = False
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_animations=False,
                              export_vertex_color="ACTIVE", export_active_vertex_color_when_no_material=True,
                              export_skins=True, export_morph=False, export_def_bones=True)
    log("exportado", OUT, os.path.getsize(OUT) // 1024, "KB")

    keep = {body, ob} | {o for o in bpy.data.objects if o.type == "MESH" and o.name in ("bottom__calca", "feet__botas")}
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = o not in keep
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.world = bpy.data.worlds.new("P_World")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.75, 0.75, 1)
    scene.render.resolution_x, scene.render.resolution_y = 600, 600
    cam = bpy.data.objects.new("P_Cam", bpy.data.cameras.new("P_Cam"))
    scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 1.0
    scene.camera = cam
    target = Vector((0, 0, joint.z - 0.12))
    shots = [("frente", 0, None), ("tres_quartos", 40, None), ("perfil", 90, None), ("costas", 180, None)]
    for act_name, frame in (("Attack", 13), ("Run", 5)):
        if bpy.data.actions.get(act_name):
            shots.append((f"anim_{act_name}_{frame}", 30, (act_name, frame)))
    for vname, ang, anim in shots:
        if anim:
            act = bpy.data.actions[anim[0]]
            rig.animation_data.action = act
            try:
                rig.animation_data.action_slot = act.slots[0]
            except (AttributeError, IndexError):
                pass
            scene.frame_set(anim[1])
        a = math.radians(ang)
        cam.location = target + Vector((math.sin(a) * 6, -math.cos(a) * 6, 0.3))
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(DOC, f"ombreira_{NAME}_{vname}.png")
        bpy.ops.render.render(write_still=True)
    rig.animation_data.action = None
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(DOC, f"ombreira_{NAME}_encaixe.blend"), copy=True, compress=True)
    log("pronto")


main()

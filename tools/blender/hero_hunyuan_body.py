"""Troca a malha do corpo do herói pela escultura gerada no Hunyuan3D-2.1.

Uso (depois de build_hero_parts.py ter salvo source/SK_Hero_Modular.blend):
    blender -b -P tools/blender/hero_hunyuan_body.py [-- --no-export] [-- --no-render]

Etapas:
  1. importa docs/art/hero_creator/hunyuan/hunyuan21_forma.glb, reduz para ~30k tris e põe
     na altura/posição do corpo atual;
  (a escultura NÃO é deformada nem recortada; pesos calculados nela; roupa feita da pele)
  2. o Hunyuan vem com os braços mais baixos: gira os braços do rig até casar, copia pesos
     provisórios, "despõe" a malha para a pose de descanso do rig e corta só as pontes de
     malha onde o cotovelo estava fundido na cintura (longe do ombro), fechando os buracos;
  3. correspondência corpo antigo <-> Hunyuan:
       - membros e tronco: raio do eixo do osso para fora (a pele nova pode ser bem mais
         grossa que a antiga; o ponto mais próximo erraria o lado);
       - cabeça e pescoço: mapa pelos pontos do rosto medidos nas duas malhas (queixo, boca,
         olhos, topo), porque a cabeça do Hunyuan é ~40% maior e o rosto fica mais baixo;
  4. pela correspondência: pesos, grupos region_*/outline_width, cor de região (o shader
     esconde regiões sob a roupa) e shape keys de corpo/rosto amplas. A escultura vira o
     visual PADRÃO do jogo (masculino + reforço de ombro/músculo);
  5. roupas reajustadas à pele nova pelo mesmo mapa; cabelo/barba antigos saem (os cabelos
     e olhos do Hunyuan são feitos à parte);
  6. o esqueleto vai para dentro da escultura (que não é deformada) e as animações são geradas de novo;
  7. salva source/SK_Hero_Hunyuan.blend e exporta assets/characters/hero/SK_Hero_Modular.glb
     (o GLB anterior fica em source/backup/).
"""
import importlib.util
import math
import os
import shutil
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree
from mathutils.interpolate import poly_3d_calc

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "hunyuan"))
import eyes  # noqa: E402  (órbitas e peças dos olhos)
spec = importlib.util.spec_from_file_location("hp", os.path.join(HERE, "build_hero_parts.py"))
hp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hp)
hb = hp.hb

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PROJECT = hb.PROJECT
SRC_BLEND = hp.OUT_BLEND
OUT_BLEND = os.path.join(PROJECT, "tools", "blender", "source", "SK_Hero_Hunyuan.blend")
HUNYUAN_GLB = os.path.join(PROJECT, "docs", "art", "hero_creator", "hunyuan", "hunyuan21_forma.glb")
RENDER_DIR = os.path.join(PROJECT, "docs", "art", "hero_creator", "hunyuan")
TARGET_TRIS = 30000

# visual padrão do jogo (hero_appearance.gd: masculino + STYLE_BASE + músculo 0,2)
DEFAULT_LOOK = {"body_masculine": 1.0, "shoulders_wide": 0.8, "body_muscular": 0.3}
# shape keys copiadas (deformações amplas); olho/boca/orelha/expressão ficam neutras
TRANSFER_KEYS = {
    "body_masculine", "body_feminine", "body_muscular", "body_thin", "body_heavy",
    "shoulders_wide", "head_size", "face_width", "jaw_width", "chin_length",
    "cheeks_full", "brow_ridge", "face_long", "chin_pointed",
}
OLD_HEAD_PARTS = ("hair__", "beard__", "mustache__", "brow__", "nose__")

# Pontos do rosto (z), medidos nas duas malhas já na mesma escala (Hunyuan em descanso,
# visual padrão; corpo antigo pelos materiais de olho/boca). Abaixo de 1,25 nada muda.
#            ombro  base do pescoço  queixo  boca   olhos  topo
HY_KNOTS = (1.25, 1.400, 1.467, 1.542, 1.628, 1.832)
BASE_KNOTS = (1.25, 1.460, 1.565, 1.610, 1.694, 1.832)
# largura (x, com orelhas) e profundidade (y) da cabeça: antigo / Hunyuan
HEAD_SX = 0.114 / 0.149
HEAD_SY = (0.141 + 0.132) / (0.180 + 0.144)
HEAD_CY_BASE, HEAD_CY_HY = (0.141 - 0.132) / 2, (0.180 - 0.144) / 2

FINGERS = ("thumb", "index", "middle", "ring", "pinky")
BONES = set()


# --------------------------------------------------------------------------------------
# cadeias: 0 = tronco/pernas/cabeça, 1 = braço esquerdo, 2 = braço direito
# --------------------------------------------------------------------------------------
def chain_of(bone):
    base = bone.split(".")[0]
    if base in ("upperarm", "lowerarm", "wrist", "hand", "handslot") + FINGERS:
        return 1 if bone.endswith(".l") else 2
    return 0


def vert_chain(wd):
    acc = [0.0, 0.0, 0.0]
    for k, x in wd.items():
        if k in BONES:
            acc[chain_of(k)] += x
    return max(range(3), key=lambda c: acc[c])


def bone_segments(rig, posed):
    segs = []
    for pb in rig.pose.bones:
        if not pb.bone.use_deform or pb.name in ("root", "handslot.l", "handslot.r"):
            continue
        if posed:
            h, t = pb.head.copy(), pb.tail.copy()
        else:
            h, t = pb.bone.head_local.copy(), pb.bone.tail_local.copy()
        segs.append((chain_of(pb.name), pb.name, h, t))
    return segs


def closest_on_seg(p, h, t):
    ax = t - h
    u = max(0.0, min(1.0, (p - h).dot(ax) / max(ax.length_squared, 1e-12)))
    return h + ax * u


def classify(cos, segs):
    out = []
    for p in cos:
        best, bc = 1e9, 0
        for c, _n, h, t in segs:
            d = (p - closest_on_seg(p, h, t)).length
            if d < best:
                best, bc = d, c
        out.append(bc)
    return out


class Surface:
    """Malha triangulada com BVH por cadeia."""

    def __init__(self, cos, tris, vchain, tri_loops=None):
        self.cos = cos
        self.tris = tris
        self.tri_loops = tri_loops
        self.sub = []
        for c in range(3):
            ids = [i for i, t in enumerate(tris) if max(range(3), key=lambda k: sum(vchain[j] == k for j in t)) == c]
            self.sub.append((ids, BVHTree.FromPolygons(cos, [tris[i] for i in ids]) if ids else None))

    def nearest(self, p, chain):
        ids, bvh = self.sub[chain]
        loc, _n, k, _d = bvh.find_nearest(p)
        return ids[k], loc

    def ray(self, a, d, chain, dist=0.4):
        ids, bvh = self.sub[chain]
        loc, _n, k, _d = bvh.ray_cast(a, d, dist)
        return (ids[k], loc) if loc is not None else (None, None)

    def bary(self, idx, loc):
        tri = self.tris[idx]
        return tri, poly_3d_calc([self.cos[i] for i in tri], loc)


def surface_from_mesh(me, cos, vchain):
    me.calc_loop_triangles()
    return Surface(cos, [tuple(t.vertices) for t in me.loop_triangles], vchain,
                   [tuple(t.loops) for t in me.loop_triangles])


# --------------------------------------------------------------------------------------
# mapa da cabeça/pescoço pelos pontos do rosto
# --------------------------------------------------------------------------------------
def piecewise(z, src, dst):
    if z <= src[0]:
        return z + (dst[0] - src[0])
    for i in range(len(src) - 1):
        if z <= src[i + 1]:
            t = (z - src[i]) / (src[i + 1] - src[i])
            return dst[i] + (dst[i + 1] - dst[i]) * t
    return z + (dst[-1] - src[-1])


def head_blend(z, knots):
    """0 abaixo da base do pescoço, 1 a partir do queixo (escala de largura/profundidade)."""
    return max(0.0, min(1.0, (z - knots[1]) / (knots[2] - knots[1])))


def hy_to_base(p):
    if p.z <= HY_KNOTS[0]:
        return p.copy()
    t = head_blend(p.z, HY_KNOTS)
    sx = 1.0 + (HEAD_SX - 1.0) * t
    sy = 1.0 + (HEAD_SY - 1.0) * t
    cy0 = HEAD_CY_HY * t
    cy1 = HEAD_CY_BASE * t
    return Vector((p.x * sx, cy1 + (p.y - cy0) * sy, piecewise(p.z, HY_KNOTS, BASE_KNOTS)))


def base_to_hy(p):
    if p.z <= BASE_KNOTS[0]:
        return p.copy()
    t = head_blend(p.z, BASE_KNOTS)
    sx = 1.0 + (1.0 / HEAD_SX - 1.0) * t
    sy = 1.0 + (1.0 / HEAD_SY - 1.0) * t
    cy0 = HEAD_CY_BASE * t
    cy1 = HEAD_CY_HY * t
    return Vector((p.x * sx, cy1 + (p.y - cy0) * sy, piecewise(p.z, BASE_KNOTS, HY_KNOTS)))


# --------------------------------------------------------------------------------------
# correspondência: raio do eixo do osso (membros/tronco), mapa do rosto (cabeça/pescoço)
# --------------------------------------------------------------------------------------
def nearest_seg(p, chain, segs):
    best, out = 1e9, None
    for c, name, h, t in segs:
        if c != chain:
            continue
        ax = t - h
        u = max(0.0, min(1.0, (p - h).dot(ax) / max(ax.length_squared, 1e-12)))
        d = (p - (h + ax * u)).length
        if d < best:
            best, out = d, (name, u, h + ax * u)
    return out


def correspond(p, chain, src_segs, dst_segs, dst, to_base):
    """Ponto de `dst` que corresponde a `p` (na outra malha). Devolve (idx_tri, loc).
    Membros/tronco: sai do osso de origem, entra no MESMO osso do esqueleto de destino, na
    mesma fração do comprimento, e segue na mesma direção até a pele. Cabeça/pescoço: mapa
    pelos pontos do rosto."""
    if chain == 0 and p.z > (HY_KNOTS[0] if to_base else BASE_KNOTS[0]):
        q = hy_to_base(p) if to_base else base_to_hy(p)
        return dst.nearest(q, chain)
    hit = nearest_seg(p, chain, src_segs)
    if hit is None:
        return dst.nearest(p, chain)
    name, u, a_src = hit
    h, t = dst_segs[name]
    a_dst = h + (t - h) * u
    d = p - a_src
    if d.length > 1e-4:
        idx, loc = dst.ray(a_dst, d.normalized(), chain)
        if loc is not None and (loc - a_dst).length < max(0.25, d.length * 3.0):
            return idx, loc
    return dst.nearest(p + (a_dst - a_src), chain)


# --------------------------------------------------------------------------------------
# Hunyuan: importar, limpar, reduzir, encaixar
# --------------------------------------------------------------------------------------
def load_hunyuan():
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=HUNYUAN_GLB)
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
    me = bpy.data.meshes.new("Hunyuan_tmp")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("Hunyuan_tmp", me)
    bpy.context.scene.collection.objects.link(ob)
    eyes.carve(ob)
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    dec = ob.modifiers.new("Decimate", "DECIMATE")
    dec.ratio = min(1.0, TARGET_TRIS / tris)
    dec.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier="Decimate")
    print("HY_LOAD", tris, "->", len(ob.data.polygons), "faces")
    return ob


def fit_to_body(hy, base_cos):
    zs = [c.z for c in base_cos]
    me = hy.data
    hz = [v.co.z for v in me.vertices]
    s = (max(zs) - min(zs)) / (max(hz) - min(hz))
    hx = [v.co.x for v in me.vertices]
    cx = (max(hx) + min(hx)) / 2

    def torso_y(cos):
        ys = [c.y for c in cos if 1.0 < c.z < 1.35 and abs(c.x) < 0.15]
        return sum(ys) / len(ys)
    for v in me.vertices:
        v.co = Vector(((v.co.x - cx) * s, v.co.y * s, (v.co.z - min(hz)) * s + min(zs)))
    dy = torso_y(base_cos) - torso_y([v.co for v in me.vertices])
    for v in me.vertices:
        v.co.y += dy
    me.update()
    print("HY_FIT escala", round(s, 4), "dy", round(dy, 4))
    return s, cx, min(hz), min(zs), dy


# --------------------------------------------------------------------------------------
# cabelos e olhos (espaço cru do Hunyuan): mesma transformação do corpo, presos ao osso head
# --------------------------------------------------------------------------------------
HEAD_PIECES = (
    ("hair__undercut_topete", os.path.join("cabelos_hunyuan", "glb", "undercut_topete.glb"), True),
    ("hair__medio_ombro", os.path.join("cabelos_hunyuan", "glb", "medio_ombro.glb"), True),
    ("hair__coque", os.path.join("cabelos_hunyuan", "glb", "coque.glb"), True),
    ("hair__curto", os.path.join("cabelos_hunyuan", "glb", "curto_baguncado.glb"), True),
    ("eye__padrao", os.path.join("olhos", "glb", "padrao.glb"), False),
    ("eye__fenda", os.path.join("olhos", "glb", "fenda.glb"), False),
)


def load_piece(name, path):
    before = set(bpy.data.objects)
    mats_before = set(bpy.data.materials)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    bm = bmesh.new()
    mats = []
    for o in [o for o in new if o.type == "MESH"]:
        tmp = o.data.copy()
        tmp.transform(o.matrix_world)
        remap = []
        for m in tmp.materials:
            base = m.name.split(".")[0]
            real = next((x for x in mats_before if x.name == base), None) or m
            real.name = base
            if real not in mats:
                mats.append(real)
            remap.append(mats.index(real))
        idx = [remap[p.material_index] if remap else 0 for p in tmp.polygons]
        tmp.materials.clear()
        for m in mats:
            tmp.materials.append(m)
        tmp.polygons.foreach_set("material_index", idx)
        bm.from_mesh(tmp)
        bpy.data.meshes.remove(tmp)
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    return bpy.data.objects.new(name, me), mats


def add_head_pieces(rig, body, fit, col):
    """As peças ganham as mesmas shape keys do corpo (delta do ponto de pele mais próximo),
    para acompanhar tamanho/largura da cabeça; no visual padrão ficam como foram feitas."""
    s, cx, minz, base_minz, dy = fit
    keys = body.data.shape_keys.key_blocks
    base = [x.co.copy() for x in keys[0].data]
    deltas = {k.name: [k.data[i].co - base[i] for i in range(len(base))] for k in keys[1:] if k.name in TRANSFER_KEYS}
    skin = [base[i] + sum((deltas[k][i] * x for k, x in DEFAULT_LOOK.items() if k in deltas), Vector())
            for i in range(len(base))]
    kd = KDTree(len(skin))
    for i, p in enumerate(skin):
        kd.insert(p, i)
    kd.balance()
    out = []
    for name, rel, outline in HEAD_PIECES:
        path = os.path.join(PROJECT, "docs", "art", "hero_creator", rel)
        if not os.path.exists(path):
            print("HY_PIECE ausente:", path)
            continue
        ob, mats = load_piece(name, path)
        for v in ob.data.vertices:
            v.co = Vector(((v.co.x - cx) * s, v.co.y * s + dy, (v.co.z - minz) * s + base_minz))
        vg = ob.vertex_groups.new(name="head")
        vg.add(list(range(len(ob.data.vertices))), 1.0, "REPLACE")
        near = []
        for v in ob.data.vertices:
            hits = kd.find_n(v.co, 6)
            w = [1.0 / (d + 0.004) for _co, _i, d in hits]
            near.append([(i, x / sum(w)) for (_co, i, _d), x in zip(hits, w)])
        dk = {k: [sum((d[i] * x for i, x in nn), Vector()) for nn in near] for k, d in deltas.items()}
        sculpt = [v.co.copy() for v in ob.data.vertices]
        rest = [p - sum((dk[k][i] * x for k, x in DEFAULT_LOOK.items() if k in dk), Vector())
                for i, p in enumerate(sculpt)]
        for v, c in zip(ob.data.vertices, rest):
            v.co = c
        ob.shape_key_add(name=keys[0].name, from_mix=False)
        for kname, d in dk.items():
            if max(x.length for x in d) > 1e-5:
                nk = ob.shape_key_add(name=kname, from_mix=False)
                for i, x in enumerate(d):
                    nk.data[i].co = rest[i] + x
        ob.data.update()
        hp.finish_part(ob, rig, col, mats, outline=outline)
        print("HY_PIECE", name, len(ob.data.vertices), "vértices", [m.name for m in mats])
        out.append(ob)
    return out


# --------------------------------------------------------------------------------------
# braços: pose do rig que casa com o Hunyuan, e volta ao descanso
# --------------------------------------------------------------------------------------
HAND_SET = ("hand", "wrist", "thumb", "index", "middle", "ring", "pinky", "handslot")


def body_weights(body):
    names = {g.index: g.name for g in body.vertex_groups}
    return [{names[g.group]: g.weight for g in v.groups if g.group in names and g.weight > 0}
            for v in body.data.vertices]


def blend_dicts(dicts, ws):
    acc = {}
    for d, w in zip(dicts, ws):
        for k, x in d.items():
            acc[k] = acc.get(k, 0.0) + x * w
    return acc


def limit_bones(wd, n=4):
    bones = sorted(((k, x) for k, x in wd.items() if k in BONES), key=lambda kv: -kv[1])[:n]
    tot = sum(x for _k, x in bones) or 1.0
    out = {k: x / tot for k, x in bones if x / tot > 0.01}
    for k, x in wd.items():
        if k not in BONES:
            out[k] = x
    return out


def hand_points(base_cos, wts, hy, side):
    sign = 1 if side == ".l" else -1
    pts = [c for c, wd in zip(base_cos, wts)
           if sum(x for k, x in wd.items() if k.endswith(side) and k.split(".")[0] in HAND_SET) > 0.5]
    hand_b = sum(pts, Vector()) / len(pts)
    cos = [v.co for v in hy.data.vertices if v.co.x * sign > 0]
    mx = max(abs(c.x) for c in cos)
    pts = [c for c in cos if abs(c.x) > mx - 0.09]
    return hand_b, sum(pts, Vector()) / len(pts)


def repose_to_sculpt(rig, body, parts, hy):
    """A escultura NÃO é deformada: o esqueleto, o corpo antigo (referência de pesos) e as
    roupas é que vão para a pose dela. Devolve a rotação de cada braço."""
    base_cos = [v.co.copy() for v in body.data.vertices]
    wts = body_weights(body)
    skel = hy_skeleton(rig, base_cos, [v.co.copy() for v in hy.data.vertices])
    heads = {b.name: b.head_local.copy() for b in rig.data.bones}
    mesh_m, bone_m, arm_rot = {}, {}, {}
    for b in rig.data.bones:
        bone_m[b.name] = Matrix.Translation(skel[b.name][0] - heads[b.name])
    for side in (".l", ".r"):
        sh = heads["upperarm" + side]
        hand_b, hand_h = hand_points(base_cos, wts, hy, side)
        q = (hand_b - sh).rotation_difference(hand_h - sh)
        rot = Matrix.Translation(sh) @ q.to_matrix().to_4x4() @ Matrix.Translation(-sh)
        d = hand_h - rot @ hand_b
        arm_rot[side] = rot
        print("HY_ARM", side, "ângulo", round(math.degrees(q.angle), 1), "ajuste da mão", tuple(round(x, 3) for x in d))
        low = Matrix.Translation(d * 0.5) @ rot
        end = Matrix.Translation(d) @ rot
        mesh_m["upperarm" + side] = rot
        mesh_m["lowerarm" + side] = low
        for n in [b.name for b in rig.data.bones if b.name.endswith(side) and b.name.split(".")[0] in HAND_SET]:
            mesh_m[n] = end
        bone_m["upperarm" + side] = Matrix.Translation(skel["upperarm" + side][0] - sh) @ rot
        for n, m in mesh_m.items():
            if n.endswith(side) and n != "upperarm" + side:
                bone_m[n] = m
        bone_m["ik_hand" + side] = end
        bone_m["pole_elbow" + side] = low
        for n in ("lowerleg", "foot", "toes"):
            mesh_m[n + side] = bone_m[n + side]

    for ob in [body] + parts:
        names = {g.index: g.name for g in ob.vertex_groups}
        me = ob.data
        layers = [k.data for k in me.shape_keys.key_blocks] if me.shape_keys else []
        for i, v in enumerate(me.vertices):
            wd = [(names[g.group], g.weight) for g in v.groups if names.get(g.group) in BONES and g.weight > 0]
            tot = sum(x for _n, x in wd)
            if tot <= 0:
                continue
            m = Matrix(((0,) * 4,) * 4)
            for n, x in wd:
                m = m + mesh_m.get(n, Matrix.Identity(4)) * (x / tot)
            v.co = m @ v.co
            for lay in layers:
                lay[i].co = m @ lay[i].co
        me.update()

    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    old = {e.name: (e.head.copy(), e.tail.copy(), e.z_axis.copy()) for e in rig.data.edit_bones}
    kids = {n: next((c for c, (h, _t, _z) in old.items() if (h - t).length < 1e-4 and c != n), None)
            for n, (_h, t, _z) in old.items()}
    for e in rig.data.edit_bones:
        e.use_connect = False
    for e in rig.data.edit_bones:
        h, t, z = old[e.name]
        c = kids[e.name]
        e.head = bone_m[e.name] @ h
        e.tail = bone_m[c] @ old[c][0] if c else bone_m[e.name] @ t
        e.align_roll(bone_m[e.name].to_3x3() @ z)
    head = rig.data.edit_bones["head"]
    head.tail = Vector((head.head.x, head.head.y, max(v.co.z for v in hy.data.vertices)))
    bpy.ops.object.mode_set(mode="OBJECT")
    hb.reset_pose(rig)
    bpy.context.view_layer.update()
    return arm_rot


# --------------------------------------------------------------------------------------
# corpo novo
# --------------------------------------------------------------------------------------
def build_body_mesh(body, hy, base_surf, base_me, base_wts, segs, hsegs):
    hme = hy.data
    sculpt = [v.co.copy() for v in hme.vertices]
    faces = [tuple(p.vertices) for p in hme.polygons]
    chains = classify(sculpt, hsegs)
    bmap = {n: (h, t) for _c, n, h, t in segs}
    queries = []
    for p, c in zip(sculpt, chains):
        idx, loc = correspond(p, c, hsegs, bmap, base_surf, to_base=True)
        queries.append((idx,) + base_surf.bary(idx, loc))
    keys = base_me.shape_keys.key_blocks
    base_layer = [x.co.copy() for x in keys[0].data]
    deltas = {}
    for kb in keys[1:]:
        if kb.name in TRANSFER_KEYS:
            kd = [x.co for x in kb.data]
            deltas[kb.name] = [sum(((kd[j] - base_layer[j]) * x for j, x in zip(tri, w)), Vector())
                               for (_i, tri, w) in queries]
    # a escultura é o visual padrão: base neutra = escultura menos esses deltas
    cos = [p - sum((deltas[k][i] * x for k, x in DEFAULT_LOOK.items() if k in deltas), Vector())
           for i, p in enumerate(sculpt)]
    new = bpy.data.meshes.new("Body_Hunyuan")
    new.from_pydata(cos, [], faces)
    for m in base_me.materials:
        new.materials.append(m)
    for p in new.polygons:
        p.use_smooth = True
        p.material_index = 0          # rosto esculpido: pele; olhos entram como peça
    new.uv_layers.new(name="UVMap")
    src_col = base_me.color_attributes["Region"]
    reg = new.color_attributes.new("Region", "BYTE_COLOR", "CORNER")
    vcol = []
    for (idx, tri, w) in queries:
        k = max(range(3), key=lambda t: w[t])
        vcol.append(tuple(src_col.data[base_surf.tri_loops[idx][k]].color))
    for li, lp in enumerate(new.loops):
        reg.data[li].color = vcol[lp.vertex_index]
    new.color_attributes.active_color = reg
    # os grupos de vértices moram na malha: trocar body.data os apaga
    gnames = [g.name for g in body.vertex_groups]
    body.data = new
    for n in gnames:
        if n not in body.vertex_groups:
            body.vertex_groups.new(name=n)
    body.shape_key_add(name=keys[0].name, from_mix=False)
    for kb in keys[1:]:
        nk = body.shape_key_add(name=kb.name, from_mix=False)
        nk.slider_min, nk.slider_max = kb.slider_min, kb.slider_max
        for i, dv in enumerate(deltas.get(kb.name, ())):
            nk.data[i].co = cos[i] + dv
    groups = {g.name: g for g in body.vertex_groups}
    for i, (_idx, tri, w) in enumerate(queries):
        for k, x in limit_bones(blend_dicts([base_wts[j] for j in tri], w)).items():
            if x > 0.001 and k in groups:
                groups[k].add([i], min(1.0, x), "REPLACE")
    loose = sum(1 for v in new.vertices if not len(v.groups))
    assert not loose, f"{loose} vértices do corpo ficaram sem peso"
    body["hunyuan_body"] = True
    return chains


# --------------------------------------------------------------------------------------
# pesos calculados na própria escultura; a roupa copia os da pele
# --------------------------------------------------------------------------------------
NO_HEAT = ("root", "handslot")


def heat_weights(rig, body):
    tmp = bpy.data.objects.new("heat_tmp", body.data.copy())
    bpy.context.scene.collection.objects.link(tmp)
    tmp.shape_key_clear()
    tmp.vertex_groups.clear()
    was = {b.name: b.use_deform for b in rig.data.bones}
    for b in rig.data.bones:
        b.use_deform = was[b.name] and b.name.split(".")[0] not in NO_HEAT
    bpy.ops.object.select_all(action="DESELECT")
    tmp.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    for b in rig.data.bones:
        b.use_deform = was[b.name]
    wts = body_weights(tmp)
    loose = [i for i, w in enumerate(wts) if not any(k in BONES for k in w)]
    print("HY_HEAT vértices sem peso:", len(loose), "de", len(wts))
    assert len(loose) < len(wts) * 0.02, "o cálculo automático de pesos falhou"
    if loose:
        kd = KDTree(len(wts))
        for i, v in enumerate(tmp.data.vertices):
            if i not in set(loose):
                kd.insert(v.co, i)
        kd.balance()
        for i in loose:
            wts[i] = wts[kd.find(tmp.data.vertices[i].co)[1]]
    bpy.data.objects.remove(tmp, do_unlink=True)
    set_bone_weights(body, [limit_bones({k: x for k, x in w.items() if k in BONES}) for w in wts])


def relabel_regions(body):
    """Região de cada ponto = osso que mais manda nele (o shader esconde a pele sob a roupa)."""
    by_bone = {"head": "head", "neck": "neck", "hips": "pelvis", "spine": "torso", "chest": "torso",
               "shoulder": "torso", "upperarm": "upperarm", "lowerarm": "forearm", "wrist": "hand",
               "hand": "hand", "upperleg": "thigh", "lowerleg": "calf", "foot": "foot", "toes": "foot"}
    by_bone.update({f: "hand" for f in FINGERS})
    ids = []
    for wd in body_weights(body):
        bones = {k: x for k, x in wd.items() if k in BONES}
        ids.append(hb.REGIONS[by_bone.get(max(bones, key=bones.get).split(".")[0], "torso")] if bones else 3)
    col = body.data.color_attributes["Region"]
    for poly in body.data.polygons:
        vals = [ids[i] for i in poly.vertices]
        r = max(set(vals), key=vals.count)          # uma região por face (sem cor misturada)
        rgba = tuple(float((r >> b) & 1) for b in range(4))
        for li in poly.loop_indices:
            col.data[li].color = rgba


def set_bone_weights(ob, weights):
    for g in [g for g in ob.vertex_groups if g.name in BONES]:
        ob.vertex_groups.remove(g)
    groups = {}
    for i, wd in enumerate(weights):
        for k, x in wd.items():
            if x > 0.001:
                if k not in groups:
                    groups[k] = ob.vertex_groups.new(name=k)
                groups[k].add([i], min(1.0, x), "REPLACE")


# --------------------------------------------------------------------------------------
# ossos na anatomia do Hunyuan
# --------------------------------------------------------------------------------------
def slice_center(cos, z, side, half=0.012):
    if side > 0:
        pts = [c for c in cos if abs(c.z - z) < half and c.x > 0.015]
    elif side < 0:
        pts = [c for c in cos if abs(c.z - z) < half and c.x < -0.015]
    else:
        pts = [c for c in cos if abs(c.z - z) < half and abs(c.x) < 0.07]
    if len(pts) < 6:
        return None
    return Vector(((max(c.x for c in pts) + min(c.x for c in pts)) / 2,
                   (max(c.y for c in pts) + min(c.y for c in pts)) / 2, z))


def hy_skeleton(rig, base_cos, hy_cos):
    """Cabeça/ponta de cada osso no Hunyuan: cada articulação anda o quanto o centro da
    seção do membro andou (pernas, tronco), pescoço/cabeça/ombro pelo mapa do rosto."""
    shift = {}
    for b in rig.data.bones:
        name, hd = b.name, b.head_local
        side = 1 if name.endswith(".l") else -1 if name.endswith(".r") else 0
        base_name = name.split(".")[0]
        d = Vector()
        if base_name in ("lowerleg", "foot"):
            z = hd.z if base_name == "lowerleg" else 0.14
            cb, ch = slice_center(base_cos, z, side), slice_center(hy_cos, z, side)
            if cb and ch:
                d = Vector((ch.x - cb.x, ch.y - cb.y, 0.0))
        elif base_name in ("hips", "spine", "chest"):
            cb, ch = slice_center(base_cos, hd.z, 0), slice_center(hy_cos, hd.z, 0)
            if cb and ch:
                d = Vector((0.0, ch.y - cb.y, 0.0))
        elif base_name in ("neck", "head", "shoulder", "upperarm"):
            zn = piecewise(hd.z, BASE_KNOTS, HY_KNOTS)
            d = Vector((0.0, 0.0, zn - hd.z))
            if base_name in ("neck", "head"):
                cb, ch = slice_center(base_cos, hd.z, 0), slice_center(hy_cos, zn, 0)
                if cb and ch:
                    d.y = ch.y - cb.y
        shift[name] = d
    for side in (".l", ".r"):
        shift["toes" + side] = shift["foot" + side].copy()
        # os controles de IK têm de acompanhar a perna, senão puxam o pé para o lugar antigo
        for n in ("ik_foot", "foot_heel", "foot_tip", "foot_ball", "mch_foot", "ctrl_toes"):
            shift[n + side] = shift["foot" + side].copy()
        shift["pole_knee" + side] = shift["lowerleg" + side].copy()
    heads = {b.name: b.head_local.copy() for b in rig.data.bones}
    out = {}
    for b in rig.data.bones:
        h = b.head_local + shift[b.name]
        t_old = b.tail_local
        child = next((c.name for c in rig.data.bones if (c.head_local - t_old).length < 1e-4), None)
        t = t_old + (shift[child] if child else shift[b.name])
        out[b.name] = (h, t)
    out["head"] = (out["head"][0], Vector((out["head"][0].x, out["head"][0].y, max(c.z for c in hy_cos))))
    for k in ("neck", "head", "lowerleg.l", "foot.l", "chest", "upperarm.l"):
        print("HY_BONE", k, tuple(round(x, 3) for x in heads[k]), "->", tuple(round(x, 3) for x in out[k][0]))
    return out


# --------------------------------------------------------------------------------------
# roupa: cópia da própria pele, afastada. Veste justo e anima igual ao corpo.
# --------------------------------------------------------------------------------------
TORSO, PELVIS, UPPERARM, THIGH, CALF, FOOT = 3, 4, 5, 8, 9, 10
# peça -> (folga, regra(região, centro da face, fração ao longo do braço))
OUTFIT = {
    "bottom__calca": (0.007, lambda r, c, u: r in (PELVIS, THIGH, CALF)),
    "bottom__bermuda": (0.007, lambda r, c, u: r == PELVIS or (r == THIGH and c.z > 0.62)),
    "feet__sapatos": (0.011, lambda r, c, u: r == FOOT),
    "feet__botas": (0.013, lambda r, c, u: r == FOOT or (r == CALF and c.z < 0.36)),
    "top__camisa": (0.012, lambda r, c, u: r == TORSO or (r == PELVIS and c.z > 1.0) or (r == UPPERARM and u < 0.6)),
    "top__colete": (0.016, lambda r, c, u: r == TORSO),
    "top__tunica": (0.015, lambda r, c, u: r in (TORSO, PELVIS, UPPERARM) or (r == THIGH and c.z > 0.66)),
}


def dress(rig, body, parts):
    src = body.data
    col = src.color_attributes["Region"]
    region = []
    for poly in src.polygons:
        c = col.data[poly.loop_start].color
        region.append(int(c[0] > 0.5) | int(c[1] > 0.5) << 1 | int(c[2] > 0.5) << 2 | int(c[3] > 0.5) << 3)
    arms = [(b.head_local.copy(), b.tail_local.copy()) for b in (rig.data.bones["upperarm.l"], rig.data.bones["upperarm.r"])]

    def along(c):
        h, t = arms[0] if c.x > 0 else arms[1]
        return max(0.0, (c - h).dot(t - h) / (t - h).length_squared)

    keys = src.shape_keys.key_blocks
    skin = [v.co.copy() for v in src.vertices]
    for ob in parts:
        if ob.name not in OUTFIT:
            continue
        off, keep = OUTFIT[ob.name]
        me = src.copy()
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.faces.ensure_lookup_table()
        drop = [f for f in bm.faces if not keep(region[f.index], f.calc_center_median(),
                                                along(f.calc_center_median()))]
        bmesh.ops.delete(bm, geom=drop, context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bm.normal_update()
        layers = list(bm.verts.layers.shape.values())
        push = {v: v.normal * off for v in bm.verts}
        border = {v: [e.other_vert(v) for e in v.link_edges if e.is_boundary] for v in bm.verts}
        border = {v: n for v, n in border.items() if len(n) == 2}
        for _ in range(8):   # barra, gola e punho sem serrilhado
            move = {v: (n[0].co + n[1].co) * 0.25 - v.co * 0.5 for v, n in border.items()}
            for v, d in move.items():
                v.co += d
                for lay in layers:
                    v[lay] = v[lay] + d
        for v in bm.verts:
            v.co += push[v]
            for lay in layers:
                v[lay] = v[lay] + push[v]
        bm.to_mesh(me)
        bm.free()
        mat = next(m for m in ob.data.materials if m.name != "Mat_Outline")
        me.materials.clear()
        me.materials.append(mat)
        me.materials.append(bpy.data.materials["Mat_Outline"])
        me.polygons.foreach_set("material_index", [0] * len(me.polygons))
        me.color_attributes.remove(me.color_attributes["Region"])
        old = ob.data
        ob.data = me
        me.name = ob.name
        bpy.data.meshes.remove(old)
        sol = ob.modifiers.get("Outline")
        if sol:
            sol.material_offset = 1
        print("HY_DRESS", ob.name, len(me.polygons), "faces")


# --------------------------------------------------------------------------------------
# renders de conferência
# --------------------------------------------------------------------------------------
def polish_anatomy(rig, body):
    """Acabamento da escultura, sem mudar o desenho: alisa os vincos de braço e coxa e
    reduz um pouco mãos e pés. O mesmo deslocamento vale para todas as shape keys."""
    me = body.data
    base = [v.co.copy() for v in me.vertices]
    col = me.color_attributes["Region"]
    region = [0] * len(base)
    for poly in me.polygons:
        c = col.data[poly.loop_indices[0]].color
        r = sum(1 << b for b in range(4) if c[b] > 0.5)
        for i in poly.vertices:
            region[i] = r
    near = [[] for _ in base]
    for e in me.edges:
        a, b = e.vertices
        near[a].append(b)
        near[b].append(a)
    # peito e abdômen ficam como foram esculpidos; alisa membros e o vinco da axila
    armpit = [rig.data.bones["upperarm." + side].head_local for side in ("l", "r")]
    soft = [{5: 0.7, 6: 0.6, 8: 1.0, 9: 0.8}.get(r, 0.0) for r in region]
    for i, p in enumerate(base):
        if region[i] in (3, 5) and min((p - a).length for a in armpit) < 0.1:
            soft[i] = 1.0
    cos = [c.copy() for c in base]
    def average(values, i):
        ns = near[i]
        return sum((values[n] for n in ns), values[i] * 0.0) / len(ns) if ns else values[i]
    for _ in range(9):                      # tira os calombos...
        cos = [cos[i].lerp(average(cos, i), 0.6 * soft[i]) if soft[i] else cos[i] for i in range(len(cos))]
    normals = [v.normal.copy() for v in me.vertices]
    lost = [(base[i] - cos[i]).dot(normals[i]) for i in range(len(cos))]
    for _ in range(40):                     # ...e devolve o volume, sem devolver o detalhe miúdo
        lost = [(lost[i] + average(lost, i)) * 0.5 for i in range(len(lost))]
    cos = [cos[i] + normals[i] * (lost[i] * soft[i]) for i in range(len(cos))]
    names = [g.name for g in body.vertex_groups]
    for side in ("l", "r"):
        wrist = rig.data.bones["hand." + side].head_local.copy()
        ankle = rig.data.bones["foot." + side].head_local.copy()
        hand = {"hand", "thumb", "index", "middle", "ring", "pinky"}
        for i, v in enumerate(me.vertices):
            wh = wf = 0.0
            for g in v.groups:
                n = names[g.group]
                if not n.endswith("." + side):
                    continue
                root = n.split(".")[0]
                if root in hand:
                    wh += g.weight
                elif root in ("foot", "toes"):
                    wf += g.weight
            if wh:
                cos[i] = cos[i].lerp(wrist + (cos[i] - wrist) * 0.92, min(1.0, wh))
            if wf:
                pivot = Vector((ankle.x, ankle.y, 0.0))      # a sola continua no chão
                cos[i] = cos[i].lerp(pivot + (cos[i] - pivot) * 0.93, min(1.0, wf))
    delta = [a - b for a, b in zip(cos, base)]
    if me.shape_keys:
        for kb in me.shape_keys.key_blocks:
            for i, p in enumerate(kb.data):
                p.co += delta[i]
    for i, v in enumerate(me.vertices):
        v.co = cos[i]
    me.update()
    print("HY_ANATOMIA", sum(1 for d in delta if d.length > 1e-4), "vértices ajustados")


def masked_copy(body, mask):
    """Cópia do corpo sem as faces das regiões escondidas (como o shader faz no Godot)."""
    ob = body.copy()
    ob.data = body.data.copy()
    bpy.context.scene.collection.objects.link(ob)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    lay = bm.loops.layers.color.get("Region") or bm.loops.layers.float_color.get("Region")
    kill = []
    for f in bm.faces:
        c = f.loops[0][lay]
        r = int(c[0] > 0.5) | int(c[1] > 0.5) << 1 | int(c[2] > 0.5) << 2 | int(c[3] > 0.5) << 3
        if (mask >> r) & 1:
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def render_views(objs, tag, keyvals, views=None, scale=2.15, target=Vector((0, 0, 0.93))):
    scene = bpy.context.scene
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = o not in objs
    for o in objs:
        o.hide_set(False)
        if o.data.shape_keys:
            for kb in o.data.shape_keys.key_blocks[1:]:
                kb.value = keyvals.get(kb.name, 0.0)
    cam = bpy.data.objects.get("HY_Cam") or bpy.data.objects.new("HY_Cam", bpy.data.cameras.new("HY_Cam"))
    if cam.name not in scene.collection.objects:
        scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = scale
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = 600, 800
    os.makedirs(RENDER_DIR, exist_ok=True)
    for name, ang in (views or (("frente", 0), ("tres_quartos", 40), ("perfil", 90), ("costas", 180))):
        a = math.radians(ang)
        cam.location = target + Vector((math.sin(a) * 6, -math.cos(a) * 6, 0.4 * scale / 2.15))
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(RENDER_DIR, f"{tag}_{name}.png")
        bpy.ops.render.render(write_still=True)


def main():
    global BONES
    bpy.ops.wm.open_mainfile(filepath=SRC_BLEND)
    rig = bpy.data.objects["HB_Rig"]
    body = bpy.data.objects["Body"]
    hb.reset_pose(rig)
    bpy.context.view_layer.update()
    BONES = {b.name for b in rig.data.bones}
    hy = load_hunyuan()
    fit = fit_to_body(hy, [v.co.copy() for v in body.data.vertices])
    clothes = [o for o in bpy.data.objects if o.type == "MESH" and "__" in o.name and o.parent == rig
               and not o.name.startswith(OLD_HEAD_PARTS)]
    repose_to_sculpt(rig, body, clothes, hy)

    base_me = body.data
    base_me.use_fake_user = True
    base_cos = [v.co.copy() for v in base_me.vertices]
    base_wts = body_weights(body)

    segs = bone_segments(rig, posed=False)
    hsegs = segs
    base_surf = surface_from_mesh(base_me, base_cos, [vert_chain(wd) for wd in base_wts])
    build_body_mesh(body, hy, base_surf, base_me, base_wts, segs, hsegs)
    bpy.data.objects.remove(hy, do_unlink=True)

    # cabelo/barba/peças de rosto antigas não servem no rosto do Hunyuan
    for o in [o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith(OLD_HEAD_PARTS)]:
        bpy.data.objects.remove(o, do_unlink=True)
    parts = [o for o in bpy.data.objects if o.type == "MESH" and "__" in o.name and o.parent == rig]
    base_me.use_fake_user = False
    heat_weights(rig, body)
    relabel_regions(body)
    polish_anatomy(rig, body)
    dress(rig, body, parts)

    col = parts[0].users_collection[0]
    heads = add_head_pieces(rig, body, fit, col)
    hb.build_actions(rig, only=set(hb.ANIMS))   # poses apontam direções: valem no esqueleto novo
    # parado, andar, corrida e golpes vem do Mixamo (docs/art/hero_creator/mixamo), por cima das procedurais
    spec = importlib.util.spec_from_file_location("mixamo_retarget", os.path.join(HERE, "hunyuan", "mixamo_retarget.py"))
    mx = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mx)
    mdir = os.path.join(PROJECT, "docs", "art", "hero_creator", "mixamo")
    # (ação, arquivo, trecho em quadros): os 3 golpes do combo do Guardião
    for act_name, fname, frames in (("Idle", "Breathing_Idle.fbx", None), ("Walk", "Walking.fbx", None), ("Run", "Running.fbx", None),
                                    ("Attack1", "One_Hand_Sword_Combo.fbx", (27, 43)),
                                    ("Attack2", "One_Hand_Sword_Combo.fbx", (55, 71)),
                                    ("Attack3", "Sword_And_Shield_Slash.fbx", (34, 52)),
                                    # magias do Arcanista (Magic Spell Pack): 3 golpes, batida no
                                    # chão (nova de gelo) e cajado ao céu (passo glacial)
                                    ("Cast1", "magic/Standing 1H Magic Attack 01.fbx", (19, 39)),
                                    ("Cast2", "magic/Standing 1H Magic Attack 02.fbx", (11, 29)),
                                    ("Cast3", "magic/Standing 1H Magic Attack 03.fbx", (17, 41)),
                                    ("CastArea", "magic/Standing 2H Magic Area Attack 01.fbx", (27, 49)),
                                    ("CastTech", "magic/standing 1H cast spell 01.fbx", (13, 33)),
                                    # poderes das teclas 1 a 5 (scripts/game/mage_powers.gd)
                                    ("Comet", "magic/Standing 2H Magic Attack 01.fbx", (17, 45)),
                                    ("Beam", "magic/Standing 2H Magic Attack 03.fbx", (23, 77)),
                                    ("Barrier", "magic/Standing 2H Magic Attack 04.fbx", (13, 45)),
                                    ("Wave", "magic/Standing 2H Magic Area Attack 02.fbx", (33, 65)),
                                    ("Spikes", "magic/Standing 2H Cast Spell 01.fbx", (13, 45)),
                                    # Patrulheiro: arco (Pro Longbow Pack)
                                    ("BowIdle", "bow/standing idle 01.fbx", None),
                                    ("BowWalk", "bow/standing walk forward.fbx", None),
                                    ("BowRun", "bow/standing run forward.fbx", None),
                                    ("BowShot", "bow/standing aim recoil.fbx", (4, 16)),
                                    ("BowDraw", "bow/standing draw arrow.fbx", (15, 31)),
                                    ("BowCharge", "bow/standing aim overdraw.fbx", (1, 30)),
                                    ("BowKick", "bow/standing melee kick.fbx", (8, 34)),
                                    ("BowLeap", "bow/standing dodge backward.fbx", (6, 30)),
                                    ("BowRoll", "bow/standing dive forward.fbx", (4, 46)),
                                    # Guerreiro: espada e escudo (Pro Sword and Shield Pack)
                                    ("GuardIdle", "sword/sword and shield idle.fbx", None),
                                    ("GuardWalk", "sword/sword and shield walk.fbx", None),
                                    ("GuardRun", "sword/sword and shield run.fbx", None),
                                    ("LeapSlam", "sword/sword and shield slash (4).fbx", (16, 56)),
                                    ("Whirl", "sword/sword and shield attack (2).fbx", (4, 32)),
                                    ("Charge", "sword/sword and shield attack (3).fbx", (10, 28)),   # arrancada com o corpo inclinado (quadris avançam)
                                    ("WarCry", "sword/sword and shield power up.fbx", (6, 36)),    # sobe os braços e segura pouco; sem a pose parada
                                    ("Judgment", "sword/sword and shield casting.fbx", (18, 62)),
                                    # queda (ver também tools/blender/hero_add_clips.py)
                                    ("Death", "bow/standing death backward 01.fbx", None),
                                    ("GuardDeath", "sword/sword and shield death.fbx", None)):
        if os.path.exists(os.path.join(mdir, fname)):
            mx.retarget(hb, rig, os.path.join(mdir, fname), act_name, frames, plant=act_name == "Idle",
                        travel=act_name.endswith("Death"))
    print("HY_BODY", len(body.data.vertices), "vértices", len(body.data.polygons), "faces; peças",
          [o.name for o in parts])
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND, compress=True)

    if "--no-export" not in ARGS:
        bdir = os.path.join(PROJECT, "tools", "blender", "source", "backup")
        os.makedirs(bdir, exist_ok=True)
        bak = os.path.join(bdir, "SK_Hero_Modular_pre_hunyuan.glb")
        if os.path.exists(hp.OUT_GLB) and not os.path.exists(bak):
            shutil.copy2(hp.OUT_GLB, bak)
        hp.export(rig, body, parts + heads)
        print("HY_EXPORT", hp.OUT_GLB, round(os.path.getsize(hp.OUT_GLB) / 1024), "KB")

    if "--no-render" not in ARGS:
        look = dict(DEFAULT_LOOK)
        pick = {o.name: o for o in heads}
        face = [pick["hair__undercut_topete"], pick["eye__padrao"]]
        face2 = [pick["hair__medio_ombro"], pick["eye__fenda"]]
        render_views([body] + face, "hy_corpo", look)
        outfit = [o for o in parts if o.name in ("top__camisa", "bottom__calca", "feet__botas")]
        cut = masked_copy(body, (1 << 3) | (1 << 4) | (1 << 8) | (1 << 9) | (1 << 10))
        render_views([cut] + outfit + face, "hy_roupa", look)
        bpy.data.objects.remove(cut, do_unlink=True)
        for tag, ps in (("hy_cabeca", face), ("hy_cabeca_b", face2)):
            render_views([body] + ps, tag, look, views=(("frente", 0), ("tres_quartos", 40), ("perfil", 90), ("costas", 180)),
                         scale=0.55, target=Vector((0, 0, 1.64)))


if __name__ == "__main__":
    main()

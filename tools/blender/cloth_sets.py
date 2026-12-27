"""Roupas de pano feitas à mão no Blender, a partir do corpo do herói (sem Hunyuan).

    blender -b tools/blender/source/SK_Hero_Tripo.blend -P tools/blender/cloth_sets.py -- feiticeiro patrulheiro

Cada peça nasce da pele do herói (regiões do corpo afastadas da pele, alisadas, sem entrar no corpo),
ou de laços (saia, capa, chapéu), pesada pelos mesmos ossos. Por isso acompanha o corpo sem esticar.
Saída: assets/characters/hero/outfits/{helm,top,bottom,feet}__<id>.glb (mesmo esqueleto do herói).
Cores ficam no atributo Tint (material Mat_Vest, como o gibão).
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "characters", "hero", "outfits")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
LOOK = {"body_masculine": 1.0, "shoulders_wide": 0.8, "body_muscular": 0.3}
JOFF = float(os.environ.get("JOFF", "0.03"))
FLAT = "--suave" not in ARGS
PREVIEW = ARGS[ARGS.index("--preview") + 1] if "--preview" in ARGS else ""

rig = bpy.data.objects["HB_Rig"]
body = bpy.data.objects["Body"]
rig.animation_data_clear()
rig.data.pose_position = "REST"
for pb in rig.pose.bones:
    pb.matrix_basis.identity()
BONES = {b.name for b in rig.data.bones}
for _o in list(bpy.data.objects):   # roupas básicas do arquivo: fora da cena (só atrapalham a conferência)
    if _o.type == "MESH" and _o.name.split("__")[0] in ("top", "bottom", "feet", "helm", "gloves"):
        bpy.data.objects.remove(_o, do_unlink=True)
COL = bpy.context.scene.collection


def srgb(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c) + (1.0,)


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


# --- corpo "assado" com o visual padrão ------------------------------------------------
me = body.data
keys = me.shape_keys.key_blocks
base = [p.co.copy() for p in keys[0].data]
acc = [c.copy() for c in base]
for name, val in LOOK.items():
    for i, p in enumerate(keys[name].data):
        acc[i] += (p.co - base[i]) * val
bake = bmesh.new()
bake.from_mesh(me)
bake.verts.ensure_lookup_table()
for i, v in enumerate(bake.verts):
    v.co = acc[i]
bake.normal_update()
reg_layer = me.color_attributes["Region"]
REGION = {}
for poly in me.polygons:
    c = reg_layer.data[poly.loop_indices[0]].color
    REGION[poly.index] = sum(1 << b for b in range(4) if c[b] > 0.5)
BVH = BVHTree.FromBMesh(bake)
KD = KDTree(len(acc))
for i, c in enumerate(acc):
    KD.insert(c, i)
KD.balance()
GROUPS = {g.index: g.name for g in body.vertex_groups}
WEIGHTS = []
for v in me.vertices:
    w = {GROUPS[g.group]: g.weight for g in v.groups if GROUPS[g.group] in BONES and g.weight > 1e-4}
    WEIGHTS.append(w)
BODY_VERTS = acc


def bone(name):
    b = rig.data.bones[name]
    return Vector(b.head_local), Vector(b.tail_local)


def section(z0, skip=(5, 6, 7, 1, 2), half=0.02):
    """caixa (xmin, xmax, ymin, ymax) do corpo na altura z0, sem braços nem cabeça"""
    ok = set()
    for poly in me.polygons:
        if REGION[poly.index] not in skip:
            ok.update(poly.vertices)
    pts = [acc[i] for i in ok if abs(acc[i].z - z0) < half and abs(acc[i].x) < 0.3]
    return (min(p.x for p in pts), max(p.x for p in pts), min(p.y for p in pts), max(p.y for p in pts))


# --- geometria -------------------------------------------------------------------------

def region_bm(regions):
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    for i, v in enumerate(bm.verts):
        v.co = acc[i]
    bm.faces.ensure_lookup_table()
    drop = [f for f in bm.faces if REGION[f.index] not in regions]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    for v in [v for v in bm.verts if not v.link_faces]:
        bm.verts.remove(v)
    while bm.verts.layers.shape.keys():
        bm.verts.layers.shape.remove(bm.verts.layers.shape[bm.verts.layers.shape.keys()[0]])
    for name in list(me.color_attributes.keys()):
        pass
    return bm


SEGS = [(Vector(b.head_local), Vector(b.tail_local)) for b in rig.data.bones
        if b.name.split(".")[0] in ("hips", "spine", "chest", "neck", "head", "upperarm", "lowerarm",
                                    "upperleg", "lowerleg", "foot", "shoulder")]


def face_out(bm):
    """a pele do corpo tem faces de sentido misto (o jogo esconde isso); o pano precisa de todas
    virando para fora: compara a normal com a direção do osso mais próximo até o centro da face"""
    bm.normal_update()
    flip = []
    for f in bm.faces:
        c = f.calc_center_median()
        best, rad = 1e9, None
        for a, b in SEGS:
            d = b - a
            t = max(0.0, min(1.0, (c - a).dot(d) / d.length_squared))
            r = c - (a + d * t)
            if r.length < best:
                best, rad = r.length, r
        if f.normal.dot(rad) < 0:
            flip.append(f)
    if flip:
        bmesh.ops.reverse_faces(bm, faces=flip)
    bm.normal_update()
    return len(flip)


def inflate(bm, off, iters=10, gap=0.008):
    print("FACES VIRADAS", face_out(bm), "de", len(bm.faces), flush=True)
    for v in bm.verts:
        v.co += v.normal * (off(v.co) if callable(off) else off)
    for _ in range(iters):
        new = {}
        for v in bm.verts:
            if any(e.is_boundary for e in v.link_edges):
                continue
            nb = [e.other_vert(v).co for e in v.link_edges]
            new[v] = v.co.lerp(sum(nb, Vector()) / len(nb), 0.5)
        for v, c in new.items():
            v.co = c


def clear(bm, gap):
    for v in bm.verts:
        loc, nor, _, _ = BVH.find_nearest(v.co)
        if loc is None:
            continue
        if (v.co - loc).dot(nor) < gap:
            v.co = loc + nor * gap


def clear_faces(bm, gap, rounds=8):
    """empurra para fora as faces que cortam o corpo (decimar corta os músculos): amostra o meio
    da face e o meio de cada aresta"""
    for _ in range(rounds):
        push = {}
        for f in bm.faces:
            vs = f.verts
            pts = [f.calc_center_median()] + [(vs[i].co + vs[(i + 1) % len(vs)].co) / 2 for i in range(len(vs))]
            for c in pts:
                loc, nor, _, _ = BVH.find_nearest(c)
                if loc is None:
                    continue
                d = (c - loc).dot(nor)
                if d < gap:
                    for v in vs:
                        push.setdefault(v, []).append(nor * (gap - d))
        if not push:
            break
        for v, ds in push.items():
            v.co += sum(ds, Vector()) / len(ds) * 1.5


def decimate_bm(bm, ratio):
    if os.environ.get("NODEC"):
        return bm
    """reduz antes de cortar: o corte final cai na borda exata (decimar encolhe bordas abertas)"""
    if ratio >= 1.0:
        return bm
    me2 = bpy.data.meshes.new("tmp")
    bm.to_mesh(me2)
    bm.free()
    ob = bpy.data.objects.new("tmp", me2)
    COL.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    d = ob.modifiers.new("Dec", "DECIMATE")
    d.ratio = ratio
    bpy.ops.object.modifier_apply(modifier="Dec")
    out = bmesh.new()
    out.from_mesh(ob.data)
    bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.meshes.remove(me2)
    return out


def cut(bm, co, no, keep_neg=True):
    no = Vector(no).normalized()
    co = Vector(co)
    geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
    bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-6, plane_co=co, plane_no=no)
    side = 1 if keep_neg else -1
    rem = [f for f in bm.faces if (f.calc_center_median() - co).dot(no) * side > 0]
    bmesh.ops.delete(bm, geom=rem, context="FACES")
    for e in [e for e in bm.edges if not e.link_faces]:
        bm.edges.remove(e)
    for v in [v for v in bm.verts if not v.link_faces]:
        bm.verts.remove(v)


def drop_faces(bm, pred):
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if pred(f.calc_center_median())], context="FACES")
    for e in [e for e in bm.edges if not e.link_faces]:
        bm.edges.remove(e)
    for v in [v for v in bm.verts if not v.link_faces]:
        bm.verts.remove(v)


def loft(rings, closed=True, bm=None):
    """liga laços consecutivos (listas de pontos); a normal é acertada depois por orient()"""
    bm = bm or bmesh.new()
    vs = [[bm.verts.new(p) for p in ring] for ring in rings]
    for a, b in zip(vs, vs[1:]):
        n = len(a)
        for j in range(n if closed else n - 1):
            k = (j + 1) % n
            try:
                bm.faces.new((a[j], a[k], b[k], b[j]))
            except ValueError:
                pass
    return bm


def orient(bm, axis_xy=(0.0, 0.04), flip=False):
    """vira todas as faces para fora do eixo vertical (votação das faces mais verticais)"""
    bm.normal_update()
    vote = 0.0
    for f in bm.faces:
        n = f.normal
        if abs(n.z) < 0.8:
            c = f.calc_center_median()
            vote += n.x * (c.x - axis_xy[0]) + n.y * (c.y - axis_xy[1])
    if (vote < 0) != flip:
        bmesh.ops.reverse_faces(bm, faces=list(bm.faces))
    bm.normal_update()


def box(c, size, bm=None, rot_z=0.0):
    bm = bm or bmesh.new()
    r = bmesh.ops.create_cube(bm, size=1.0)
    verts = r["verts"]
    cs, sn = math.cos(rot_z), math.sin(rot_z)
    for v in verts:
        p = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        v.co = Vector((p.x * cs - p.y * sn, p.x * sn + p.y * cs, p.z)) + Vector(c)
    return bm


# --- acabamento: decimar, afastar do corpo, espessura, cor, pesos -----------------------

def finish(bm, name, radial=False, ratio=1.0, thick=0.007, gap=0.007, paint=None, weigh=None, orient_to=None, shell=True):
    me2 = bpy.data.meshes.new(name)
    bm.to_mesh(me2)
    bm.free()
    for k in list(me2.color_attributes.keys()):
        me2.color_attributes.remove(me2.color_attributes[k])
    ob = bpy.data.objects.new(name, me2)
    COL.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.selected_objects:
        o.select_set(False)
    ob.select_set(True)
    if ratio < 1.0:
        d = ob.modifiers.new("Dec", "DECIMATE")
        d.ratio = ratio
        bpy.ops.object.modifier_apply(modifier="Dec")
    b2 = bmesh.new()
    b2.from_mesh(ob.data)
    if gap is not None:
        clear(b2, gap)
        clear_faces(b2, gap * 0.9)
        clear(b2, gap)
    if radial:
        face_out(b2)
    b2.to_mesh(ob.data)
    b2.free()
    if shell and thick:
        s = ob.modifiers.new("Sol", "SOLIDIFY")
        s.thickness = thick
        s.offset = 1.0
        s.use_rim = True
        s.use_even_offset = False
        bpy.ops.object.modifier_apply(modifier="Sol")
    if FLAT:
        bpy.ops.object.shade_flat()
    m = ob.data
    att = m.color_attributes.new("Tint", "FLOAT_COLOR", "CORNER")
    for poly in m.polygons:
        c = poly.center
        col = srgb(paint(c, poly.normal)) if paint else (0.5, 0.5, 0.5, 1.0)
        for li in poly.loop_indices:
            att.data[li].color = col
    m.color_attributes.active_color = att
    m.color_attributes.render_color_index = list(m.color_attributes.keys()).index("Tint")
    ob.vertex_groups.clear()   # sobra de pesos do corpo, herdada de region_bm
    for bn in sorted(BONES):   # mesma ordem de grupos em todas as peças: o join casa por índice
        ob.vertex_groups.new(name=bn)
    for i, v in enumerate(m.vertices):
        w = weigh(v.co) if weigh else nearest_weights(v.co)
        tot = sum(w.values()) or 1.0
        top = sorted(w.items(), key=lambda kv: -kv[1])[:4]
        t4 = sum(x for _, x in top) or 1.0
        for bn, bw in top:
            vg = ob.vertex_groups[bn]
            vg.add([i], bw / t4, "REPLACE")
    return ob


def nearest_weights(p):
    if os.environ.get("SIMPLEW") and p.z > 1.0 and abs(p.x) < 0.17:
        return {"chest": 1.0}
    _, idx, _ = KD.find(p)
    return dict(WEIGHTS[idx])


def only(bone_name):
    return lambda p: {bone_name: 1.0}


def join(objs, name):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    ob.data.name = name
    return ob


def export(ob, kind, sid):
    ob.name = f"{kind}__{sid}"
    ob.parent = rig
    ob.matrix_parent_inverse = rig.matrix_world.inverted()
    mod = ob.modifiers.new("Arm", "ARMATURE")
    mod.object = rig
    mat = bpy.data.materials.get("Mat_Vest") or bpy.data.materials.new("Mat_Vest")
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    for o in bpy.context.selected_objects:
        o.select_set(False)
    rig.select_set(True)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = rig
    path = os.path.join(OUT, f"{kind}__{sid}.glb")
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=False,
                              export_vertex_color="ACTIVE", export_active_vertex_color_when_no_material=True,
                              export_skins=True, export_morph=False, export_def_bones=True)
    print("EXPORT", path, os.path.getsize(path) // 1024, "KB", len(ob.data.polygons), "faces", flush=True)
    if not PREVIEW:
        ob.hide_set(True)
    return path


# --- peças comuns ----------------------------------------------------------------------

def arm_param(c):
    side = "l" if c.x > 0 else "r"
    h, t = bone(f"lowerarm.{side}")
    d = t - h
    return (c - h).dot(d) / d.length_squared


def sleeve_cut(bm, t=0.97):
    for side in "lr":
        h, tl = bone(f"lowerarm.{side}")
        cut(bm, h + (tl - h) * t, tl - h, keep_neg=True)


def jacket(off, hem_z, paint, ratio, name="jaqueta", neck=0.10, regions=(3, 5, 6, 7)):
    bm = region_bm(set(regions))
    inflate(bm, off)
    bm = decimate_bm(bm, ratio)
    drop_faces(bm, lambda c: c.z < hem_z and abs(c.x) < 0.25)   # barra só no tronco: os braços descem mais
    sleeve_cut(bm)
    drop_faces(bm, lambda c: abs(c.x) < neck and c.z > 1.37 and Vector((c.x, c.y - 0.05, 0)).length < neck + 0.02)
    return finish(bm, name, radial=True, ratio=1.0, paint=paint, thick=0.008, gap=0.014)


def collar(paint, off=0.016, z0=1.385, z1=1.47):
    bm = region_bm({2})
    inflate(bm, off, iters=3)
    bm = decimate_bm(bm, 0.6)
    cut(bm, (0, 0, z1), (0, 0, 1), keep_neg=True)
    cut(bm, (0, 0, z0), (0, 0, 1), keep_neg=False)
    return finish(bm, "gola", radial=True, ratio=1.0, paint=paint, thick=0.008, gap=0.008)


def trousers(off, z_top, z_bot, paint, ratio=0.22, name="calca"):
    bm = region_bm({4, 8, 9})
    inflate(bm, off, iters=4)
    bm = decimate_bm(bm, ratio)
    cut(bm, (0, 0, z_top), (0, 0, 1), keep_neg=True)
    cut(bm, (0, 0, z_bot), (0, 0, 1), keep_neg=False)
    # o corpo tem a "braguilha" entre as pernas: a peça fica só nas pernas
    return finish(bm, name, radial=True, ratio=1.0, paint=paint, thick=0.006, gap=0.012)


def boots(off, z_top, paint, name="botas", ratio=0.22):
    bm = region_bm({9, 10})
    inflate(bm, lambda p: off + (0.012 if p.z < 0.1 else 0.0), iters=4)
    bm = decimate_bm(bm, ratio)
    cut(bm, (0, 0, z_top), (0, 0, 1), keep_neg=True)
    ob = finish(bm, name, radial=True, ratio=1.0, paint=paint, thick=0.008, gap=0.012)
    return ob


def cuff_ring(z, h, grow, paint, name, side):
    """aba da bota: anel em volta da perna na altura z"""
    sx = 1 if side == "l" else -1
    rings = []
    box_ = section(z, skip=(), half=0.03)
    pts = [p for p in acc if abs(p.z - z) < 0.03 and p.x * sx > 0.02 and p.x * sx < 0.3]
    cx = sum(p.x for p in pts) / len(pts)
    cy = sum(p.y for p in pts) / len(pts)
    ra = max(abs(p.x - cx) for p in pts) + grow
    rb = max(abs(p.y - cy) for p in pts) + grow
    for zz, k in ((z - h / 2, 1.0), (z + h / 2, 1.04)):
        rings.append([Vector((cx + ra * k * math.cos(a), cy + rb * k * math.sin(a), zz))
                      for a in [i * 2 * math.pi / 14 for i in range(14)]])
    bm = loft(rings)
    orient(bm, (cx, cy))
    return finish(bm, name, ratio=1.0, paint=paint, thick=0.008, gap=0.004)


def ellipse_ring(z, a, b, cx, cy, n=16, phi0=0.0, phi1=2 * math.pi, closed=True, tilt=0.0):
    pts = []
    steps = n if closed else n + 1
    for i in range(steps):
        phi = phi0 + (phi1 - phi0) * i / n
        pts.append(Vector((cx + a * math.sin(phi), cy - b * math.cos(phi), z + tilt * math.sin(phi) * 0)))
    return pts


def belt(z, h, paint, name="cinto", grow=0.05):
    x0, x1, y0, y1 = section(z, half=0.03)
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    a, b = (x1 - x0) / 2 + grow, (y1 - y0) / 2 + grow
    rings = [ellipse_ring(z - h / 2, a, b, cx, cy, 20), ellipse_ring(z + h / 2, a * 1.01, b * 1.01, cx, cy, 20)]
    bm = loft(rings)
    orient(bm, (cx, cy))
    return finish(bm, name, paint=paint, thick=0.01, gap=0.01)


def hat(z0, paint, crown=0.44, brim=0.36, base=0.238, bend=0.10):
    cx, cy = 0.0, 0.035
    prof = []  # (raio, altura relativa) de baixo da aba para a ponta
    prof += [(brim, -0.005), (brim * 0.78, 0.0), (base + 0.02, 0.012), (base, 0.03)]
    n = 7
    for i in range(1, n + 1):
        t = i / n
        prof.append((base * (1 - t) ** 0.6 + 0.012, 0.03 + (crown - 0.03) * t))
    rings = []
    N = 14
    for k, (r, h) in enumerate(prof):
        t = max(0.0, (h - 0.2) / (crown - 0.2)) if crown > 0.22 else 0.0
        ccx = cx + 0.045 * t * t * 3.0
        ccy = cy + bend * t * t * 1.6
        ring = []
        for j in range(N):
            a = j * 2 * math.pi / N
            rr = r * (1 + 0.045 * math.sin(a * 3 + h * 9))
            x, y = ccx + rr * math.cos(a), ccy + rr * math.sin(a)
            tilt = 0.20 * (y - cy) if r > base else 0.0     # aba mais baixa na frente, mais alta atrás
            ring.append(Vector((x, y, z0 + h + tilt + (0.05 * (r / brim) ** 3 if r > base else 0.0))))
        rings.append(ring)
    bm = loft(rings)
    orient(bm, (cx, cy))
    return finish(bm, "chapeu", ratio=1.0, thick=0.01, gap=None, paint=paint, weigh=only("head"))


# --- Feiticeiro ------------------------------------------------------------------------
RED, RED_D, BLUE, CREAM, GOLD = "#b04632", "#80301f", "#40629f", "#e6d3a3", "#cf9f3b"
BRN, BRN_D, HAT_C = "#6e4529", "#3e2918", "#7e3a28"


def paint_coat(c, n):
    if abs(c.x) < 0.028 and c.y < 0.05 and c.z < 1.40:
        return CREAM
    if abs(c.x) > 0.16 and c.z > 1.31:
        return BRN_D if abs(c.x) < 0.33 else RED
    if abs(c.x) > 0.17 and c.z < 1.12:
        t = arm_param(c)
        return CREAM if t > 0.78 else (BLUE if t > 0.02 else RED)
    return RED if c.z > 1.03 else RED_D


def feiticeiro():
    top = join([
        jacket(JOFF, 0.99, paint_coat, 0.35),
        collar(lambda c, n: CREAM if c.z > 1.435 else GOLD),
        belt(1.015, 0.085, lambda c, n: GOLD if abs(c.x) < 0.03 and c.y < 0 else BRN_D),
    ], "top")
    export(top, "top", "feiticeiro")
    sk = []
    x0, x1, y0, y1 = section(0.98, half=0.04)
    cx, cy, a0, b0 = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2, (y1 - y0) / 2
    zt, zb, zs = 1.05, 0.27, 0.62
    levels = [1.05, 0.98, 0.88, 0.74, 0.60, 0.46, 0.36, 0.27]
    parts = []
    for side in (1, -1):
        rings = []
        for z in levels:
            f = smooth((0.95 - z) / 0.75)
            a = a0 + 0.045 + 0.20 * f
            b = b0 + 0.04 + 0.12 * f
            g = 0.03 + 0.34 * max(0.0, (zs - z) / (zs - zb))
            p0, p1 = (g, math.pi - g) if side > 0 else (-g, -(math.pi - g))
            ring = ellipse_ring(z + (0.03 * math.sin(side * 5.0 + z * 20) if z < 0.4 else 0.0), a, b, cx, cy, 8, p0, p1, closed=False)
            rings.append(ring)
        bm = loft(rings, closed=False)
        orient(bm, (cx, cy))

        def wgt(p, side=side):
            s = "l" if p.x > 0 else "r"
            u = smooth((0.86 - p.z) / 0.30) * 0.78
            h = nearest_weights(p) if p.z > 0.86 else {"hips": 1.0}
            out = {k: v * (1 - u) for k, v in h.items()}
            out[f"upperleg.{s}"] = out.get(f"upperleg.{s}", 0.0) + u
            return out

        parts.append(finish(bm, f"saia{side}", ratio=1.0, thick=0.009, gap=0.01, weigh=wgt,
                            paint=lambda c, n: GOLD if c.z < 0.34 else (RED_D if c.z < 0.55 else RED)))
    parts.append(trousers(0.008, 1.02, 0.30, lambda c, n: BRN_D, name="calca"))
    export(join(parts, "bottom"), "bottom", "feiticeiro")
    bt = [boots(0.012, 0.40, lambda c, n: BRN_D if c.z < 0.03 else (BRN if c.z < 0.37 else CREAM), ratio=0.2)]
    for s in "lr":
        bt.append(cuff_ring(0.385, 0.06, 0.03, lambda c, n: CREAM, f"aba{s}", s))
    export(join(bt, "feet"), "feet", "feiticeiro")
    h = hat(1.735, lambda c, n: GOLD if (0.0 < c.z - 1.735 < 0.05 and Vector((c.x, c.y - 0.035)).length < 0.24)
            else (BRN_D if n.z < -0.3 else HAT_C))
    export(h, "helm", "feiticeiro")


# --- Patrulheiro -----------------------------------------------------------------------
SLATE, SLATE_D, LEA, LEA_D, ORG = "#52718f", "#33465c", "#7b4e2c", "#45301c", "#d97b2e"


def paint_jerkin(c, n):
    if c.z < 1.03:
        return ORG
    if abs(c.x) > 0.17 and c.z < 1.12:
        t = arm_param(c)
        return LEA if t > 0.28 else SLATE
    if abs(c.x) > 0.17 and c.z > 1.30:
        return SLATE_D
    if abs(c.x) < 0.03 and c.y < 0.05:
        return ORG
    return LEA_D if c.z > 1.05 else SLATE


def hood_front_open(c):
    return c.y < 0.035 and c.z < 1.79


def patrulheiro():
    parts = [jacket(0.028, 0.985, paint_jerkin, 0.35, name="gibao")]
    parts.append(belt(1.0, 0.07, lambda c, n: ORG if abs(c.x) < 0.03 and c.y < 0 else LEA_D, name="cinto"))
    # bolsinha no quadril direito
    pouch = box((-0.215, 0.03, 0.95), (0.06, 0.1, 0.09))
    parts.append(finish(pouch, "bolsa", thick=0, gap=None, paint=lambda c, n: LEA, shell=False))
    # capa curta nas costas, presa aos ombros
    x0, x1, y0, y1 = section(1.2, half=0.05)
    cx, cy, a0, b0 = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2, (y1 - y0) / 2
    rings = []
    for z in (1.40, 1.33, 1.22, 1.08, 0.94, 0.80, 0.66):
        f = smooth((1.4 - z) / 0.74)
        a, b = a0 + 0.055 + 0.06 * f, b0 + 0.05 + 0.07 * f
        span = 1.0 - 0.15 * f
        rings.append(ellipse_ring(z - 0.03 * math.sin(f * 6.0), a, b, cx, cy, 8, math.pi - span, math.pi + span, closed=False))
    bm = loft(rings, closed=False)
    orient(bm, (cx, cy))

    def cape_w(p):
        if p.z > 1.25:
            return {"chest": 1.0}
        u = smooth((1.25 - p.z) / 0.4)
        return {"chest": 1 - u, "spine": u * 0.6, "hips": u * 0.4}
    parts.append(finish(bm, "capa", ratio=1.0, thick=0.01, gap=0.012, weigh=cape_w,
                        paint=lambda c, n: ORG if c.z < 0.72 else (SLATE_D if c.z > 1.3 else SLATE)))
    # aljava
    qb = bmesh.new()
    for k in range(10):
        a = k * 2 * math.pi / 10
        qb.verts.new(Vector((0.05 * math.cos(a), 0.05 * math.sin(a), -0.28)))
        qb.verts.new(Vector((0.058 * math.cos(a), 0.058 * math.sin(a), 0.26)))
    qb.verts.ensure_lookup_table()
    for k in range(10):
        j = (k + 1) % 10
        qb.faces.new((qb.verts[2 * k], qb.verts[2 * j], qb.verts[2 * j + 1], qb.verts[2 * k + 1]))
    bmesh.ops.contextual_create(qb, geom=[e for e in qb.edges if len(e.link_faces) == 1])
    tilt = 0.28
    for v in qb.verts:
        x, z = v.co.x, v.co.z
        v.co = Vector((-0.09 + x * math.cos(tilt) + z * math.sin(tilt), 0.30 + v.co.y, 1.16 - x * math.sin(tilt) + z * math.cos(tilt)))
    orient(qb, (-0.04, 0.30))
    parts.append(finish(qb, "aljava", thick=0, gap=None, shell=False, weigh=only("chest"),
                        paint=lambda c, n: LEA if c.z < 1.37 else LEA_D))
    for k, (dx, dz) in enumerate(((0.0, 0.0), (0.035, 0.02), (-0.03, 0.03))):
        f = box((-0.075 + dx, 0.30 + dx, 1.42 + dz), (0.018, 0.018, 0.12), rot_z=0.4)
        for v in f.verts:
            v.co.x += 0.03
        parts.append(finish(f, f"flecha{k}", thick=0, gap=None, shell=False, weigh=only("chest"),
                            paint=lambda c, n: ORG if c.z > 1.45 else LEA_D))
    # gola alta
    parts.append(collar(lambda c, n: SLATE_D, off=0.02, z0=1.37, z1=1.52))
    export(join(parts, "top"), "top", "patrulheiro")

    bot = [trousers(0.009, 1.0, 0.30, lambda c, n: SLATE_D if c.z < 0.95 else LEA_D, name="calca")]
    # saiote curto à frente e atrás
    x0, x1, y0, y1 = section(0.98, half=0.04)
    cx, cy, a0, b0 = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2, (y1 - y0) / 2
    for fr in (1, -1):
        rings = []
        for z in (1.0, 0.92, 0.82, 0.72):
            f = smooth((1.0 - z) / 0.28)
            rings.append(ellipse_ring(z, a0 + 0.04 + 0.04 * f, b0 + 0.035 + 0.05 * f, cx, cy, 6,
                                      (math.pi * 0.0 - 0.7) if fr > 0 else (math.pi - 0.7),
                                      (0.7) if fr > 0 else (math.pi + 0.7), closed=False))
        bm = loft(rings, closed=False)
        orient(bm, (cx, cy))

        def wgt(p):
            s = "l" if p.x > 0 else "r"
            u = smooth((0.96 - p.z) / 0.25) * 0.7
            return {"hips": 1 - u, f"upperleg.{s}": u}
        bot.append(finish(bm, f"saiote{fr}", thick=0.008, gap=0.01, weigh=wgt,
                          paint=lambda c, n: ORG if c.z < 0.76 else SLATE))
    export(join(bot, "bottom"), "bottom", "patrulheiro")

    bt = [boots(0.012, 0.47, lambda c, n: LEA_D if c.z < 0.03 else (LEA if c.z < 0.42 else ORG), ratio=0.2, name="botas")]
    for s in "lr":
        bt.append(cuff_ring(0.455, 0.055, 0.03, lambda c, n: LEA_D, f"aba{s}", s))
    export(join(bt, "feet"), "feet", "patrulheiro")

    # capuz: casca da cabeça aberta no rosto, com ponta caída atrás
    bm = region_bm({1})
    inflate(bm, 0.034, iters=4)
    bm = decimate_bm(bm, 0.35)
    drop_faces(bm, hood_front_open)
    cut(bm, (0, 0, 1.455), (0, 0, 1), keep_neg=False)
    bm.normal_update()
    for v in bm.verts:   # ponta do capuz
        d = (v.co - Vector((0.0, 0.17, 1.66))).length
        k = math.exp(-(d / 0.07) ** 2)
        v.co += Vector((0.0, 0.11, -0.05)) * k
    hood = finish(bm, "capuz", radial=True, ratio=1.0, thick=0.012, gap=0.02, weigh=only("head"),
                  paint=lambda c, n: ORG if (c.y < 0.05 and c.z < 1.84) or c.z < 1.5 else (SLATE_D if c.z > 1.8 else SLATE))
    export(hood, "helm", "patrulheiro")


# --- peças compartilhadas pelos sets novos ---------------------------------------------
def mantle(spec, paint, tuft=0.0, name="manto"):
    """manto de ombros: anéis (z, a, b) em volta do tronco; tuft > 0 dá borda de pele"""
    x0, x1, y0, y1 = section(1.3, half=0.05)
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    rings = []
    for z, a, b in spec:
        ring = []
        for j in range(20):
            ph = j * 2 * math.pi / 20
            k = 1.0 + tuft * math.sin(j * 3.0 + z * 50.0)
            ring.append(Vector((cx + a * k * math.sin(ph), cy - b * k * math.cos(ph), z)))
        rings.append(ring)
    bm = loft(rings)
    orient(bm, (cx, cy))
    return finish(bm, name, ratio=1.0, thick=0.01, gap=0.01, paint=paint)


def robe(zs, flare, paint, g0=0.04, g1=0.16, tag="robe"):
    """saia longa em duas metades (fenda atrás e na frente); flare = abertura da barra"""
    x0, x1, y0, y1 = section(0.98, half=0.04)
    cx, cy, a0, b0 = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2, (y1 - y0) / 2
    levels = sorted({1.05, 0.98, 0.88, 0.74, 0.62, zs + 0.36, zs + 0.26, zs + 0.17, zs + 0.09, zs}, reverse=True)
    out = []
    for side in (1, -1):
        rings = []
        for z in levels:
            f = smooth((0.95 - z) / 0.75)
            a = a0 + 0.045 + flare * f
            b = b0 + 0.04 + 0.6 * flare * f
            g = g0 + (g1 - g0) * max(0.0, (0.62 - z) / (0.62 - zs))
            p0, p1 = (g, math.pi - g) if side > 0 else (-g, -(math.pi - g))
            ring = ellipse_ring(z + (0.02 * math.sin(side * 5.0 + z * 20) if z < 0.4 else 0.0), a, b, cx, cy, 14, p0, p1, closed=False)
            for q in ring:   # pregas: o raio ondula, mais forte na barra
                ang = math.atan2(q.x - cx, cy - q.y)
                k = 1.0 + 0.05 * f * math.sin(ang * 7.0)
                q.x, q.y = cx + (q.x - cx) * k, cy + (q.y - cy) * k
            rings.append(ring)
        bm = loft(rings, closed=False)
        orient(bm, (cx, cy))

        def wgt(p):
            sd = "l" if p.x > 0 else "r"
            u = smooth((0.86 - p.z) / 0.30) * 0.78
            h = nearest_weights(p) if p.z > 0.86 else {"hips": 1.0}
            o = {k: v * (1 - u) for k, v in h.items()}
            o[f"upperleg.{sd}"] = o.get(f"upperleg.{sd}", 0.0) + u
            return o
        out.append(finish(bm, f"{tag}{side}", ratio=1.0, thick=0.009, gap=0.01, weigh=wgt, paint=paint))
    return out


def flaps(tag, zs, paint, span=0.7):
    x0, x1, y0, y1 = section(0.98, half=0.04)
    cx, cy, a0, b0 = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2, (y1 - y0) / 2
    out = []
    for fr in (1, -1):
        rings = []
        for z in zs:
            f = smooth((1.0 - z) / 0.28)
            rings.append(ellipse_ring(z, a0 + 0.04 + 0.04 * f, b0 + 0.035 + 0.05 * f, cx, cy, 6,
                                      (-span) if fr > 0 else (math.pi - span), span if fr > 0 else (math.pi + span), closed=False))
        bm = loft(rings, closed=False)
        orient(bm, (cx, cy))

        def wgt(p):
            sd = "l" if p.x > 0 else "r"
            u = smooth((0.96 - p.z) / 0.25) * 0.7
            return {"hips": 1 - u, f"upperleg.{sd}": u}
        out.append(finish(bm, f"{tag}{fr}", thick=0.008, gap=0.01, weigh=wgt, paint=paint))
    return out


def bracers(paint, off=0.02, t0=0.2, t1=0.9):
    out = []
    for side in "lr":
        bm = region_bm({6})
        drop_faces(bm, lambda c, side=side: (c.x > 0) != (side == "l"))
        inflate(bm, off, iters=3)
        bm = decimate_bm(bm, 0.5)
        h, tl = bone(f"lowerarm.{side}")
        cut(bm, h + (tl - h) * t1, tl - h, keep_neg=True)
        cut(bm, h + (tl - h) * t0, tl - h, keep_neg=False)
        out.append(finish(bm, f"braco{side}", radial=True, ratio=1.0, paint=paint, thick=0.008, gap=0.01))
    return out


def strap(off, paint, name="bandoleira"):
    """tira diagonal que segue o peito: do ombro direito ao quadril esquerdo"""
    bm = region_bm({3})
    inflate(bm, off, iters=4)
    p1, p2 = Vector((-0.15, 1.38)), Vector((0.18, 1.02))
    d = (p2 - p1).normalized()

    def off_band(c):
        q = Vector((c.x, c.z)) - p1
        return abs(q.x * d.y - q.y * d.x) > 0.032 or not (-0.05 < q.dot(d) < (p2 - p1).length + 0.05)
    drop_faces(bm, off_band)
    return finish(bm, name, radial=True, ratio=1.0, paint=paint, thick=0.008, gap=0.012)


def circlet(z0, paint, grow=0.05):
    x0, x1, y0, y1 = section(z0, skip=(), half=0.03)
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    a, b = (x1 - x0) / 2 + grow, (y1 - y0) / 2 + grow
    N = 24
    bot, top = [], []
    for j in range(N):
        ph = j * 2 * math.pi / N
        w = min(ph, 2 * math.pi - ph)
        peak = 0.06 * math.exp(-(w / 0.22) ** 2) + 0.028 * math.exp(-((w - 0.85) / 0.16) ** 2)
        x, y = cx + a * math.sin(ph), cy - b * math.cos(ph)
        bot.append(Vector((x, y, z0)))
        top.append(Vector((x, y, z0 + 0.03 + peak)))
    bm = loft([bot, top])
    orient(bm, (cx, cy))
    ring = finish(bm, "diadema", ratio=1.0, thick=0.008, gap=None, paint=paint, weigh=only("head"))
    gem = box((cx, cy - b - 0.004, z0 + 0.06), (0.03, 0.014, 0.04))
    gem = finish(gem, "gema", thick=0, gap=None, shell=False, weigh=only("head"), paint=lambda c, n: TEAL)
    return [ring, gem]


# --- detalhes: peças pequenas coladas ao corpo -----------------------------------------
def front_y(x, z, back=False):
    """superfície do corpo (frente por padrão) no ponto (x, z), ou None"""
    o = Vector((x, 1.0 if back else -1.0, z))
    hit = BVH.ray_cast(o, Vector((0, -1 if back else 1, 0)))
    return None if hit[0] is None else hit[0].y


def bx(c, size, paint, name="detalhe", euler=(0.0, 0.0, 0.0), weigh=None):
    """caixinha girada (fivela, laço, bolso): sem casca, pesos do corpo ao lado"""
    bm = bmesh.new()
    r = bmesh.ops.create_cube(bm, size=1.0)
    mt = Euler(euler).to_matrix()
    for v in r["verts"]:
        v.co = mt @ Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) + Vector(c)
    return finish(bm, name, thick=0, gap=None, shell=False, paint=paint, weigh=weigh)


def gem(c, r, color, name="gema", weigh=None):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r)
    for v in bm.verts:
        v.co = Vector((v.co.x, v.co.y * 0.7, v.co.z * 1.15)) + Vector(c)
    return finish(bm, name, thick=0, gap=None, shell=False, paint=lambda cc, n: color, weigh=weigh)


def skirt_w(p):
    sd = "l" if p.x > 0 else "r"
    u = smooth((0.86 - p.z) / 0.30) * 0.78
    h = nearest_weights(p) if p.z > 0.86 else {"hips": 1.0}
    o = {k: v * (1 - u) for k, v in h.items()}
    o[f"upperleg.{sd}"] = o.get(f"upperleg.{sd}", 0.0) + u
    return o


def panel(zs, xc, w, flare, off, paint, name):
    """tira vertical colada à frente da saia (faixa, tabardo): segue a mesma curva da saia"""
    x0, x1, y0, y1 = section(0.98, half=0.04)
    cx, cy, a0, b0 = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2, (y1 - y0) / 2
    bm = bmesh.new()
    rows = []
    for z in zs:
        f = smooth((0.95 - z) / 0.75)
        a = a0 + 0.045 + flare * f
        b = b0 + 0.04 + 0.6 * flare * f + off
        row = []
        for u in (-1.0, -0.5, 0.0, 0.5, 1.0):
            x = xc + u * w
            k = math.sqrt(max(0.0, 1.0 - ((x - cx) / a) ** 2))
            row.append(bm.verts.new(Vector((x, cy - b * k, z))))
        rows.append(row)
    for r0, r1 in zip(rows, rows[1:]):
        for i in range(4):
            bm.faces.new((r0[i], r0[i + 1], r1[i + 1], r1[i]))
    orient(bm, (cx, cy))
    return finish(bm, name, ratio=1.0, thick=0.009, gap=0.004, weigh=skirt_w, paint=paint)


def cape_shell(off, z_cut, paint, tuft=0.0, name="manto"):
    """gola de ombros: casca do tronco/ombro acima de z_cut (cola no corpo, sem 'guarda-chuva')"""
    bm = region_bm({3, 5})
    inflate(bm, off, iters=6)
    bm = decimate_bm(bm, 0.3)
    cut(bm, (0, 0, z_cut), (0, 0, 1), keep_neg=False)
    if tuft:
        for v in bm.verts:
            if v.is_boundary and v.co.z < z_cut + 0.03:
                v.co.z -= tuft * (0.5 + 0.5 * math.sin(15.0 * math.atan2(v.co.x, -(v.co.y - 0.04))))
    return finish(bm, name, radial=True, ratio=1.0, thick=0.01, gap=0.012, paint=paint)


def cuffs(paint, off=0.05, t0=0.74, t1=0.985, name="punho"):
    """punho largo: cobre a barra serrilhada da manga e acaba o braço limpo"""
    out = []
    for side in "lr":
        bm = region_bm({6})
        drop_faces(bm, lambda c, side=side: (c.x > 0) != (side == "l"))
        inflate(bm, off, iters=3)
        bm = decimate_bm(bm, 0.8)
        h, tl = bone(f"lowerarm.{side}")
        cut(bm, h + (tl - h) * t1, tl - h, keep_neg=True)
        cut(bm, h + (tl - h) * t0, tl - h, keep_neg=False)
        out.append(finish(bm, f"{name}{side}", radial=True, ratio=1.0, paint=paint, thick=0.01, gap=0.012))
    return out


def sleeve_flare(base, extra):
    return lambda p: base + (extra * smooth((arm_param(p) - 0.1) / 0.9) if abs(p.x) > 0.2 and p.z < 1.25 else 0.0)


def pleat_paint(cx, cy, light, dark, hem, hem_z, band=None):
    def f(c, n):
        if c.z < hem_z:
            return hem
        if band and band[0] < c.z < band[1]:
            return band[2]
        ang = math.atan2(c.x - cx, cy - c.y)
        return light if math.sin(ang * 7.0) > -0.2 else dark
    return f


# --- Arcano (mago 2): manto índigo e dourado, diadema ----------------------------------
IND, IND_D, VIO, VIO_D, GLD, GLD_D, TEAL = "#2c2b6b", "#1b1a45", "#6a47ad", "#3f2a73", "#dcb040", "#9c7424", "#62e6d2"


def paint_arch(c, n):
    if abs(c.x) < 0.03 and c.y < 0.05 and c.z < 1.40:
        return GLD
    if abs(c.x) > 0.17 and c.z > 1.31:
        return VIO
    if abs(c.x) > 0.17 and c.z < 1.12:
        t = arm_param(c)
        return VIO if t > 0.45 else IND
    return IND if c.z > 1.03 else IND_D


def circlet(z0, paint, grow=0.05):
    x0, x1, y0, y1 = section(z0, skip=(), half=0.03)
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    a, b = (x1 - x0) / 2 + grow, (y1 - y0) / 2 + grow
    N = 24
    bot, top = [], []
    for j in range(N):
        ph = j * 2 * math.pi / N
        w = min(ph, 2 * math.pi - ph)
        peak = 0.065 * math.exp(-(w / 0.2) ** 2) + 0.03 * math.exp(-((w - 0.85) / 0.15) ** 2)
        x, y = cx + a * math.sin(ph), cy - b * math.cos(ph)
        bot.append(Vector((x, y, z0)))
        top.append(Vector((x, y, z0 + 0.034 + peak)))
    bm = loft([bot, top])
    orient(bm, (cx, cy))
    ring = finish(bm, "diadema", ratio=1.0, thick=0.008, gap=None, paint=lambda c, n: GLD if c.z - z0 > 0.012 else GLD_D, weigh=only("head"))
    out = [ring, gem((cx, cy - b - 0.006, z0 + 0.05), 0.017, TEAL, "gema", only("head"))]
    for sgn in (-1, 1):   # contas laterais
        ph = sgn * 0.85
        out.append(gem((cx + a * math.sin(ph), cy - b * math.cos(ph) - 0.004, z0 + 0.052), 0.009, TEAL, "conta", only("head")))
    return out


def arcano():
    cx0 = 0.0
    top = [jacket(sleeve_flare(0.03, 0.03), 0.99, paint_arch, 0.4),
           collar(lambda c, n: GLD if c.z > 1.465 else VIO_D, off=0.03, z0=1.37, z1=1.5),
           cape_shell(0.052, 1.29, lambda c, n: GLD if c.z < 1.315 else (VIO_D if c.z < 1.34 else VIO), tuft=0.0)]
    top += cuffs(lambda c, n: GLD if (arm_param(c) > 0.93 or arm_param(c) < 0.8) else VIO_D)
    # cinto largo com fivela e fio de ouro
    yb = front_y(0.0, 1.015) or -0.1
    top.append(belt(1.015, 0.115, lambda c, n: GLD if c.z > 1.063 or c.z < 0.968 else VIO_D, grow=0.055))
    top.append(bx((0, yb - 0.075, 1.015), (0.085, 0.02, 0.085), lambda c, n: GLD, "fivela", weigh=only("hips")))
    top.append(gem((0, yb - 0.09, 1.015), 0.02, TEAL, "fivelagema", only("hips")))
    # broche do manto e fecho
    yc = front_y(0.0, 1.31) or -0.1
    top.append(gem((0, yc - 0.075, 1.31), 0.026, TEAL, "broche", only("chest")))
    top.append(bx((0, yc - 0.066, 1.31), (0.07, 0.014, 0.012), lambda c, n: GLD, "fecho", euler=(0, 0.6, 0), weigh=only("chest")))
    top.append(bx((0, yc - 0.066, 1.31), (0.07, 0.014, 0.012), lambda c, n: GLD, "fecho2", euler=(0, -0.6, 0), weigh=only("chest")))
    # botões dourados no peito
    for k, z in enumerate((1.22, 1.15, 1.08)):
        yz = front_y(0.0, z) or -0.1
        top.append(gem((0, yz - 0.036, z), 0.011, GLD, f"botao{k}", only("chest")))
    # fitas de runa nas mangas: gema no punho
    for sd, sg in (("l", 1), ("r", -1)):
        h, tl = bone(f"lowerarm.{sd}")
        q = h + (tl - h) * 0.78
        top.append(gem((q.x, q.y - 0.088, q.z), 0.012, TEAL, f"runa{sd}", only(f"lowerarm.{sd}")))
    export(join(top, "top"), "top", "arcano")

    x0, x1, y0, y1 = section(0.98, half=0.04)
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    bot = robe(0.2, 0.30, pleat_paint(cx, cy, IND, IND_D, GLD, 0.255, band=(0.33, 0.37, GLD_D)), g0=0.05, g1=0.2)
    bot.append(panel([1.0, 0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.3, 0.215], 0.0, 0.06, 0.30, 0.012,
                     lambda c, n: GLD if c.z < 0.26 or abs(c.x) > 0.05 else VIO, "faixa"))
    bot.append(trousers(0.008, 1.02, 0.30, lambda c, n: IND_D, name="calca"))
    export(join(bot, "bottom"), "bottom", "arcano")
    bt = [boots(0.012, 0.36, lambda c, n: VIO_D if c.z < 0.03 else (GLD if (c.y < -0.07 and c.z < 0.11) else IND_D), ratio=0.2)]
    for sd in "lr":
        bt.append(cuff_ring(0.18, 0.04, 0.025, lambda c, n: GLD, f"aba{sd}", sd))
    export(join(bt, "feet"), "feet", "arcano")
    export(join(circlet(1.735, lambda c, n: GLD), "helm"), "helm", "arcano")


# --- Caçador (patrulheiro 2): colete de couro, pele nos ombros, chapéu com pena --------
GRN, GRN_D, TAN, BRW, BRW_D, FUR, FUR_D, FEA = "#46603a", "#2c3f26", "#b08a54", "#6a4528", "#3b2615", "#e2d9c8", "#938570", "#c8452c"
STEEL, OLV = "#9aa3ab", "#5c5a34"


def paint_vest(c, n):
    if abs(c.x) < 0.03 and c.y < 0.05:
        return TAN
    if c.z < 1.07:
        return BRW
    if abs(c.x) > 0.17 and c.z > 1.30:
        return GRN_D
    return GRN


def cacador():
    top = [jacket(0.026, 0.95, paint_vest, 0.4, name="colete", regions=(3,)),
           strap(0.042, lambda c, n: BRW_D),
           cape_shell(0.05, 1.29, lambda c, n: FUR if c.z < 1.33 else FUR_D, tuft=0.035, name="pele"),
           belt(1.0, 0.075, lambda c, n: BRW_D if c.z > 1.03 or c.z < 0.965 else TAN, grow=0.04, name="cinto")]
    top += cuffs(lambda c, n: BRW_D if abs(arm_param(c) - 0.86) > 0.1 else TAN, off=0.028, t0=0.2, t1=0.9, name="braco")
    # cadarço do peito
    for k, z in enumerate((1.33, 1.27, 1.21, 1.15, 1.09)):
        yz = front_y(0.0, z) or -0.1
        top.append(bx((0, yz - 0.036, z), (0.075, 0.01, 0.011), lambda c, n: TAN, f"cadarco{k}",
                      euler=(0, 0.35 if k % 2 else -0.35, 0), weigh=only("chest")))
    # estojos de cartucho/flecha na bandoleira
    d = Vector((0.33, -0.36)).normalized()
    for k in range(5):
        t = 0.1 + 0.16 * k
        x, z = -0.15 + 0.33 * t * 1.0, 1.38 - 0.36 * t * 1.0
        yz = front_y(x, z) or -0.1
        top.append(bx((x, yz - 0.058, z), (0.026, 0.024, 0.07), lambda c, n: TAN if c.z > 0 else TAN, f"estojo{k}",
                      euler=(0, math.atan2(0.33, 0.36), 0), weigh=only("chest")))
    # fivela da bandoleira + bolsos
    yb = front_y(0.0, 1.0) or -0.1
    top.append(bx((0, yb - 0.06, 1.0), (0.05, 0.016, 0.05), lambda c, n: STEEL, "fivela", weigh=only("hips")))
    for sgn, nm in ((1, "e"), (-1, "d")):
        top.append(bx((sgn * 0.215, 0.02, 0.93), (0.065, 0.11, 0.09), lambda c, n: TAN, f"bolsa{nm}", weigh=only("hips")))
        top.append(bx((sgn * 0.215, 0.02, 0.975), (0.07, 0.115, 0.03), lambda c, n: BRW, f"aba{nm}", weigh=only("hips")))
        top.append(gem((sgn * 0.215, -0.04, 0.965), 0.008, STEEL, f"botao{nm}", only("hips")))
    # faca na cintura (direita)
    top.append(bx((-0.19, -0.09, 0.9), (0.03, 0.02, 0.22), lambda c, n: BRW_D, "bainha", euler=(0.0, -0.18, 0.0), weigh=only("hips")))
    top.append(bx((-0.19, -0.09, 1.0), (0.034, 0.024, 0.07), lambda c, n: TAN, "cabo", euler=(0.0, -0.18, 0.0), weigh=only("hips")))
    export(join(top, "top"), "top", "cacador")

    bot = [trousers(0.009, 1.04, 0.30, lambda c, n: OLV if c.z < 0.95 else BRW_D, name="calca")]
    bot += flaps("pano", (1.0, 0.94, 0.87, 0.80), lambda c, n: TAN if c.z > 0.84 else GRN_D, span=0.55)
    for sd in "lr":   # joelheiras de couro
        bot.append(cuff_ring(0.53, 0.09, 0.03, lambda c, n: BRW, f"joelho{sd}", sd))
        bot.append(cuff_ring(0.66, 0.035, 0.022, lambda c, n: BRW_D, f"tira{sd}", sd))
    export(join(bot, "bottom"), "bottom", "cacador")
    bt = [boots(0.012, 0.36, lambda c, n: BRW_D if c.z < 0.03 else BRW, ratio=0.2)]
    for sd in "lr":
        bt.append(cuff_ring(0.35, 0.08, 0.035, lambda c, n: FUR, f"pele{sd}", sd))
        bt.append(cuff_ring(0.26, 0.032, 0.02, lambda c, n: BRW_D, f"cinta{sd}", sd))
        bt.append(cuff_ring(0.18, 0.032, 0.02, lambda c, n: BRW_D, f"cintb{sd}", sd))
    export(join(bt, "feet"), "feet", "cacador")
    h = hat(1.735, lambda c, n: BRW_D if n.z < -0.3 else (TAN if 0.0 < c.z - 1.735 < 0.05 and Vector((c.x, c.y - 0.035)).length < 0.25 else GRN),
            crown=0.19, brim=0.31)
    f = box((0, 0, 0), (0.022, 0.008, 0.22))
    for v in f.verts:
        y, z = v.co.y, v.co.z
        v.co.y, v.co.z = y * math.cos(-0.5) - z * math.sin(-0.5), y * math.sin(-0.5) + z * math.cos(-0.5)
        x, z = v.co.x, v.co.z
        v.co.x, v.co.z = x * math.cos(-0.4) + z * math.sin(-0.4), -x * math.sin(-0.4) + z * math.cos(-0.4)
        v.co += Vector((-0.2, 0.06, 1.84))
    parts = [h, finish(f, "pena", thick=0, gap=None, shell=False, weigh=only("head"), paint=lambda c, n: FEA)]
    parts.append(gem((-0.185, 0.02, 1.775), 0.014, STEEL, "insignia", only("head")))
    export(join(parts, "helm"), "helm", "cacador")


def preview(path, tag):
    """contatos: corpo cinza + peças com a cor Tint, frente / 3/4 / costas / lado"""
    import mathutils
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "VERTEX"
    sc.display.shading.show_backface_culling = True
    sc.render.resolution_x, sc.render.resolution_y = (700, 700) if "PV_SCALE" in os.environ else (420, 760)
    sc.world = sc.world or bpy.data.worlds.new("W")
    sc.world.color = (0.36, 0.42, 0.3)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    COL.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = float(os.environ.get("PV_SCALE", "2.35"))
    sc.camera = cam
    for k in body.data.shape_keys.key_blocks[1:]:
        k.value = LOOK.get(k.name, 0.0)
    for m in body.modifiers:
        if m.type == "SOLIDIFY":
            m.show_render = False
    body.hide_render = False
    body.color = (0.8, 0.62, 0.5, 1.0)
    for ang, nm in ((0, "frente"), (40, "tres"), (180, "costas"), (90, "lado")):
        a = math.radians(ang)
        cam.location = Vector((math.sin(a) * 6, -math.cos(a) * 6, float(os.environ.get("PV_Z", "0.95"))))
        cam.rotation_euler = (math.pi / 2, 0, a)
        sc.render.filepath = os.path.join(path, f"{tag}_{nm}.png")
        bpy.ops.render.render(write_still=True)


names = [a for a in ARGS if not a.startswith("--") and a != PREVIEW]
for sid in (names or ["feiticeiro", "patrulheiro"]) if __name__ == "__main__" else []:
    {"feiticeiro": feiticeiro, "patrulheiro": patrulheiro, "arcano": arcano, "cacador": cacador}[sid]()
    if PREVIEW:
        for o in bpy.data.objects:
            if o.type == "MESH" and "__" in o.name:
                o.hide_set(False)
                o.hide_render = False
        body.data.color_attributes.active_color = body.data.color_attributes["Region"]
        preview(PREVIEW, sid)

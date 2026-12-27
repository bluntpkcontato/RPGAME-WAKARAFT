"""Peças trocáveis do criador de personagem, sobre a base humanoide.

Uso (depois de gerar a base com build_humanoid_base.py):
    blender -b -P tools/blender/build_hero_parts.py [-- --no-render]

Abre tools/blender/source/SK_Humanoid_Base.blend, cria as peças e exporta
assets/characters/hero/SK_Hero_Modular.glb (rig + corpo + todas as peças).

Cada peça é um objeto "<categoria>__<id>" (o Godot liga uma por categoria):
  nose__*      nariz em relevo sobre o rosto (sem costura: a borda some na pele)
  brow__*      sobrancelhas (a "fina" é a do próprio corpo)
  hair__*      cabelos: casca copiada da cabeça + volumes (rabo, coque, mechas)
  beard__*     barbas: casca copiada do queixo/mandíbula
  mustache__*  bigodes
  top__*, bottom__*, feet__*  roupa: cascas copiadas do corpo

As cascas são cópias das faces do corpo empurradas pela normal: herdam os pesos dos ossos
e TODAS as shape keys do corpo, então acompanham magro/forte/feminino/etc. sem retrabalho.
As peças independentes (nariz, sobrancelha, bigode, coque, rabo) recebem as shape keys de
rosto que as afetam (head_size, face_width, eye_height, face_long).
"""
import importlib.util
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("hb", os.path.join(HERE, "build_humanoid_base.py"))
hb = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hb)
sys.path.insert(0, HERE)
import hero_body  # noqa: E402
import hero_head  # noqa: E402  cabeça anatômica (SDF) sobre a malha da base
import hero_hair  # noqa: E402  cabelo e barba esculpidos

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT_BLEND = os.path.join(hb.PROJECT, "tools", "blender", "source", "SK_Hero_Modular.blend")
OUT_GLB = os.path.join(hb.PROJECT, "assets", "characters", "hero", "SK_Hero_Modular.glb")
RENDER_DIR = os.path.join(hb.PROJECT, "docs", "art", "hero_creator")

PIVOT_HEAD = Vector((0.0, 0.0, 1.555))
PREVIEW = {  # cor clara, sombra (só para os renders do Blender; o Godot tinge por uniform)
    "Mat_Hair": ("#5a3a2a", "#3d261b"),
    "Mat_BrowPart": ("#4a2f22", "#36211a"),
    "Mat_Beard": ("#5a3a2a", "#3d261b"),
    "Mat_Stubble": ("#a58670", "#8a6c58"),
    "Mat_Cloth": ("#3f7a66", "#2b5547"),
    "Mat_Pants": ("#5d4a3a", "#433528"),
    "Mat_Leather": ("#5a3c2c", "#3d281d"),
    "Mat_NoseSkin": ("#f2c8a2", "#d79a80"),
}


# --------------------------------------------------------------------------------------
# utilidades
# --------------------------------------------------------------------------------------
def mat(name):
    m = bpy.data.materials.get(name)
    if m is None:
        lit, shade = PREVIEW[name]
        m = hb.toon_material(name, lit, shade)
    return m


def skin_bvh(body):
    me = body.data
    polys = [list(p.vertices) for p in me.polygons if p.material_index == 0]
    return BVHTree.FromPolygons([v.co.copy() for v in me.vertices], polys)


def surface(bvh, x, z, depth=0.0):
    """Ponto da pele visto de frente em (x, z), e a normal."""
    hit = bvh.ray_cast(Vector((x, -0.6, z)), Vector((0, 1, 0)))
    if hit[0] is None:
        return None, None
    return hit[0], hit[1]


def finish_part(obj, rig, col, mats, outline=True):
    col.objects.link(obj)
    obj.parent = rig
    am = obj.modifiers.new("Armature", "ARMATURE")
    am.object = rig
    for m in mats:
        obj.data.materials.append(m)
    if outline:
        obj.data.materials.append(bpy.data.materials["Mat_Outline"])
        sol = obj.modifiers.new("Outline", "SOLIDIFY")
        sol.thickness = 0.0050
        sol.offset = 1.0
        sol.use_flip_normals = True
        sol.use_rim = False
        sol.use_even_offset = False
        sol.use_quality_normals = True
        sol.material_offset = len(mats)
    obj.hide_render = True
    obj.hide_set(True)
    return obj


def rigid_head_part(name, verts, faces, rig, col, material, keys=("head_size",), outline=True):
    """Peça presa à cabeça (peso 1 no osso head) com as shape keys de rosto pedidas."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.validate()
    obj = bpy.data.objects.new(name, me)
    vg = obj.vertex_groups.new(name="head")
    vg.add(list(range(len(me.vertices))), 1.0, "REPLACE")
    for p in me.polygons:
        p.use_smooth = True
    obj.shape_key_add(name="Basis", from_mix=False)
    for key in keys:
        sk = obj.shape_key_add(name=key, from_mix=False)
        sk.value = 0.0
        for i, v in enumerate(me.vertices):
            co = v.co.copy()
            if key == "head_size":
                d = (co - PIVOT_HEAD) * 0.14
            elif key == "face_width":
                d = Vector((co.x * 0.06, 0, 0))
            elif key == "eye_height":
                d = Vector((0, 0, 0.010))
            elif key == "face_long":
                d = Vector((0, 0, -0.007))
            else:
                d = Vector()
            sk.data[i].co = co + d
    return finish_part(obj, rig, col, [material], outline)


def add_locks(bm, lock_len, drop=None):
    """Mechas pontudas (estilo anime) na borda aberta de uma casca de cabelo.

    lock_len(mid) -> comprimento em metros (0 = sem mecha). Cada par de arestas da borda vira
    um triângulo que desce pela superfície; a ponta herda pesos e shape keys dos vizinhos.
    """
    bm.verts.ensure_lookup_table()
    bm.normal_update()
    deform = bm.verts.layers.deform.active
    layers = list(bm.verts.layers.shape.values())
    border = [e for e in bm.edges if len(e.link_faces) == 1]
    # encadeia a borda em laços para fazer dentes de 2 arestas
    for e in border:
        a, b = e.verts
        mid = (a.co + b.co) * 0.5
        length = lock_len(mid)
        if length <= 0.0:
            continue
        n = (a.normal + b.normal).normalized()
        down = Vector((0, 0, -1))
        down = (down - n * down.dot(n))
        if down.length < 1e-4:
            continue
        down.normalize()
        jitter = 0.75 + 0.5 * ((hash((round(mid.x, 3), round(mid.y, 3))) % 97) / 96.0)
        d = down * length * jitter + n * 0.0035
        tip = bm.verts.new(mid + d)
        if deform is not None:
            dw = dict(a[deform])
            for k, w in b[deform].items():
                dw[k] = (dw.get(k, 0.0) + w) * 0.5 if k in dw else w * 0.5
            for k, w in dw.items():
                tip[deform][k] = w
        for lay in layers:
            tip[lay] = (a[lay] + b[lay]) * 0.5 + d
        face_in = e.link_faces[0]
        # mesma orientação da face vizinha
        loop = [l for l in face_in.loops if l.edge == e][0]
        f = bm.faces.new((b, a, tip) if loop.vert == a else (a, b, tip))
        f.smooth = True
        f.material_index = 0


def shell(name, body, rig, col, keep, offset, material, outline=True, post=None, locks=None,
          subdiv=0, field=None):
    """Casca: cópia das faces do corpo escolhidas por keep(center, regions) e empurradas
    pela normal em offset(co, normal) metros. Herda pesos e shape keys do corpo."""
    me = body.data.copy()
    me.name = name
    obj = bpy.data.objects.new(name, me)
    for g in body.vertex_groups:
        obj.vertex_groups.new(name=g.name)
    reg_idx = {g.index: g.name[7:] for g in body.vertex_groups if g.name.startswith("region_")}
    bm = bmesh.new()
    bm.from_mesh(me)
    deform = bm.verts.layers.deform.active
    if subdiv:
        # rosto tem poucos polígonos: subdivide cabeça/pescoço para o recorte ficar liso
        head_ids = {i for i, n in reg_idx.items() if n in ("head", "neck")}
        faces = [f for f in bm.faces if f.material_index == 0 and
                 all(any(k in head_ids and w > 0.5 for k, w in v[deform].items()) for v in f.verts)]
        edges = list({e for f in faces for e in f.edges})
        bmesh.ops.subdivide_edges(bm, edges=edges, cuts=subdiv, use_grid_fill=True)
    bm.verts.ensure_lookup_table()

    def vreg(v):
        best = max(((w, reg_idx[k]) for k, w in v[deform].items() if k in reg_idx),
                   default=(0.0, ""))
        return best[1]
    drop = []
    kept = []
    for f in bm.faces:
        regs = {vreg(v) for v in f.verts}
        ok = f.material_index == 0 and keep(f.calc_center_median(), regs)
        if ok and field is not None:
            ok = any(field(v.co) >= 0.0 for v in f.verts)
        (kept if ok else drop).append(f)
    if field is not None:
        # recorte liso: os vértices de fora deslizam pela aresta até o contorno g = 0
        shp = list(bm.verts.layers.shape.values())
        kv = {v for f in kept for v in f.verts}
        g = {v: field(v.co) for v in kv}
        moves = []
        for v in kv:
            if g[v] >= 0.0:
                continue
            ins = [e.other_vert(v) for e in v.link_edges if e.other_vert(v) in kv
                   and g[e.other_vert(v)] >= 0.0]
            if not ins:
                continue
            u = max(ins, key=lambda w: g[w])
            t = g[v] / (g[v] - g[u])
            moves.append((v, u, t))
        for v, u, t in moves:
            v.co = v.co.lerp(u.co, t)
            for lay in shp:
                v[lay] = v[lay].lerp(u[lay], t)
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.normal_update()
    layers = list(bm.verts.layers.shape.values())
    for v in bm.verts:
        d = v.normal * offset(v.co, v.normal)
        if post is not None:
            d = d + post(v.co)
        v.co += d
        for lay in layers:
            v[lay] += d
    if locks is not None:
        add_locks(bm, locks)
    for f in bm.faces:
        f.material_index = 0
        f.smooth = True
    bm.to_mesh(me)
    bm.free()
    me.materials.clear()
    for a in list(me.color_attributes):
        me.color_attributes.remove(a)
    for g in [g for g in obj.vertex_groups if g.name.startswith(("region_", "outline"))]:
        obj.vertex_groups.remove(g)
    return finish_part(obj, rig, col, [material], outline)


def tube(points, radii, sides=8):
    verts, faces = [], []
    for i, (p, r) in enumerate(zip(points, radii)):
        t = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
        u = t.cross(Vector((1, 0, 0))).normalized()
        w = t.cross(u).normalized()
        for k in range(sides):
            a = math.tau * k / sides
            verts.append(p + (u * math.cos(a) + w * math.sin(a)) * r)
    n = len(points)
    for i in range(n - 1):
        for k in range(sides):
            a, b = i * sides + k, i * sides + (k + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    verts.append(points[0])
    verts.append(points[-1])
    c0, c1 = len(verts) - 2, len(verts) - 1
    for k in range(sides):
        faces.append((c0, (k + 1) % sides, k))
        faces.append((c1, (n - 1) * sides + k, (n - 1) * sides + (k + 1) % sides))
    return verts, faces


def blob(center, radii, rings=6, segs=10):
    verts, faces = [], []
    for i in range(1, rings):
        th = math.pi * i / rings
        for k in range(segs):
            ph = math.tau * k / segs
            verts.append(center + Vector((math.sin(th) * math.cos(ph) * radii.x,
                                          math.sin(th) * math.sin(ph) * radii.y,
                                          math.cos(th) * radii.z)))
    top, bot = len(verts), len(verts) + 1
    verts += [center + Vector((0, 0, radii.z)), center - Vector((0, 0, radii.z))]
    for i in range(rings - 2):
        for k in range(segs):
            a, b = i * segs + k, i * segs + (k + 1) % segs
            faces.append((a, b, b + segs, a + segs))
    for k in range(segs):
        faces.append((top, (k + 1) % segs, k))
        last = (rings - 2) * segs
        faces.append((bot, last + k, last + (k + 1) % segs))
    return verts, faces


# --------------------------------------------------------------------------------------
# rosto: referências tiradas do próprio corpo
# --------------------------------------------------------------------------------------
def face_refs(body):
    me = body.data
    names = [m.name for m in me.materials]

    def center_of(mat_name, side=0):
        idx = names.index(mat_name)
        vs = {vi for p in me.polygons if p.material_index == idx for vi in p.vertices}
        cos = [me.vertices[i].co for i in vs if side == 0 or me.vertices[i].co.x * side > 0]
        return sum(cos, Vector()) / len(cos)
    return {"eye_l": center_of("Mat_EyeWhite", 1), "eye_r": center_of("Mat_EyeWhite", -1),
            "mouth": center_of("Mat_Mouth")}


# --------------------------------------------------------------------------------------
# narizes: relevo sobre a pele (borda afundada 0,5 mm, sem costura)
# --------------------------------------------------------------------------------------
NOSES = {
    #             raiz_z, base_z, saliência, larg_ponte, larg_narinas, ponta_t, gancho, ponta_redonda
    "reto":       (0.040, -0.004, 0.0150, 0.0060, 0.0125, 0.80, 0.000, 0.5),
    "pequeno":    (0.030, -0.001, 0.0095, 0.0050, 0.0105, 0.78, 0.000, 0.9),
    "pontudo":    (0.044, -0.006, 0.0200, 0.0050, 0.0110, 0.84, 0.000, 0.2),
    "largo":      (0.038, -0.004, 0.0130, 0.0085, 0.0165, 0.78, 0.000, 0.9),
    "aquilino":   (0.044, -0.005, 0.0175, 0.0062, 0.0125, 0.82, 0.0045, 0.4),
    "arrebitado": (0.034, -0.002, 0.0125, 0.0055, 0.0120, 0.72, -0.002, 0.8),
}


def build_nose(variant, bvh, refs, rig, col):
    zr_off, zb_off, prot, wb, wn, t_tip, hook, round_tip = NOSES[variant]
    eye_z = (refs["eye_l"].z + refs["eye_r"].z) * 0.5
    zr = eye_z + zr_off * 0.15            # raiz entre os olhos
    zb = (eye_z + refs["mouth"].z) * 0.5 + zb_off  # base, acima da boca
    nu, nv = 9, 9
    verts, faces = [], []
    for iu in range(nu):
        t = iu / (nu - 1)                 # 0 raiz -> 1 base
        z = zr + (zb - zr) * t
        half = wb + (wn - wb) * t ** 2.2
        if t < t_tip:
            f = (t / t_tip) ** 1.35
        else:
            f = max(0.0, 1.0 - ((t - t_tip) / (1.0 - t_tip)) ** (0.55 + round_tip * 0.6))
        f += hook * math.sin(math.pi * min(1.0, t / t_tip)) / max(prot, 1e-4) * (t < t_tip)
        for iv in range(nv):
            v = -1.0 + 2.0 * iv / (nv - 1)
            x = v * half * 1.25
            p, n = surface(bvh, x, z)
            if p is None:
                p, n = Vector((x, -0.10, z)), Vector((0, -1, 0))
            g = max(0.0, 1.0 - abs(v) ** (1.6 + round_tip)) if iu not in (0,) else 0.0
            h = prot * f * g
            border = iu == 0 or iu == nu - 1 or iv == 0 or iv == nv - 1
            verts.append(p + n * (h if not border else -0.0005))
    for iu in range(nu - 1):
        for iv in range(nv - 1):
            a = iu * nv + iv
            faces.append((a, a + nv, a + nv + 1, a + 1))
    return rigid_head_part(f"nose__{variant}", verts, faces, rig, col, mat("Mat_NoseSkin"),
                           keys=("head_size", "face_long"), outline=False)


# --------------------------------------------------------------------------------------
# sobrancelhas
# --------------------------------------------------------------------------------------
BROWS = {
    #            arco, z_interno, z_externo, grossura_int, grossura_ext, compr, falha
    "reta":      (0.0010, 0.000, 0.000, 0.0048, 0.0036, 0.040, None),
    "grossa":    (0.0030, 0.000, 0.001, 0.0072, 0.0050, 0.044, None),
    "arqueada":  (0.0065, -0.001, -0.001, 0.0036, 0.0020, 0.041, None),
    "brava":     (0.0010, -0.0045, 0.0035, 0.0060, 0.0036, 0.042, None),
    "triste":    (0.0020, 0.0045, -0.0025, 0.0042, 0.0028, 0.040, None),
    "falhada":   (0.0030, 0.000, 0.001, 0.0066, 0.0046, 0.044, (0.55, 0.70)),
}


def build_brow(variant, bvh, refs, rig, col):
    arch, z_in, z_out, th_in, th_out, length, gap = BROWS[variant]
    verts, faces = [], []
    segs = 10
    for side, ec in ((1, refs["eye_l"]), (-1, refs["eye_r"])):
        base = len(verts)
        for i in range(segs + 1):
            t = i / segs
            x = ec.x + side * (-0.019 + length * t)
            z = ec.z + 0.027 + arch * math.sin(math.pi * t) + z_in + (z_out - z_in) * t
            th = th_in + (th_out - th_in) * t
            th *= 1.0 if 0.08 < t < 0.92 else 0.55
            for dz in (th * 0.5, -th * 0.5):
                p, n = surface(bvh, x, z + dz)
                verts.append(p + n * 0.0013)
        for i in range(segs):
            t = (i + 0.5) / segs
            if gap and gap[0] < t < gap[1]:
                continue
            a = base + i * 2
            faces.append((a, a + 1, a + 3, a + 2) if side > 0 else (a, a + 2, a + 3, a + 1))
    return rigid_head_part(f"brow__{variant}", verts, faces, rig, col, mat("Mat_BrowPart"),
                           keys=("head_size", "face_width", "eye_height"), outline=False)


# --------------------------------------------------------------------------------------
# bigodes
# --------------------------------------------------------------------------------------
def build_mustache(variant, bvh, refs, rig, col):
    mc = refs["mouth"]
    half, th, droop = {"fino": (0.020, 0.0035, 0.004), "cheio": (0.026, 0.0075, 0.009)}[variant]
    verts, faces = [], []
    segs = 12
    for i in range(segs + 1):
        t = -1.0 + 2.0 * i / segs
        x = t * half
        z = mc.z + 0.010 - droop * abs(t) ** 1.6
        thick = th * (1.0 - 0.55 * abs(t) ** 2)
        for dz in (thick * 0.5, -thick * 0.5):
            p, n = surface(bvh, x, z + dz)
            verts.append(p + n * (0.0020 + 0.0016 * (1.0 - abs(t))))
    for i in range(segs):
        a = i * 2
        faces.append((a, a + 2, a + 3, a + 1))
    return rigid_head_part(f"mustache__{variant}", verts, faces, rig, col, mat("Mat_Beard"),
                           keys=("head_size", "face_long"), outline=True)


# --------------------------------------------------------------------------------------
# cabelos
# --------------------------------------------------------------------------------------
HEAD_C = Vector((0.0, 0.005, 1.675))


def hairline(c, front_z=1.728, side_z=1.676, back_z=1.590, sweep=0.0):
    rel = c - HEAD_C
    lr = math.hypot(rel.x, rel.y) or 1e-6
    fr = -rel.y / lr                       # 1 frente, -1 nuca
    if fr > 0:
        z = side_z + (front_z - side_z) * fr ** 1.4
    else:
        z = side_z + (back_z - side_z) * (-fr) ** 0.9
    return z - sweep * max(0.0, rel.x) * 2.5 * max(0.0, fr)


def is_ear(c):
    return abs(c.x) > 0.100 and 1.60 < c.z < 1.715 and abs(c.y) < 0.045


def hair_cap(name, body, rig, col, base, volume, spikes=0.0, locks=(0.016, 0.012, 0.010),
             **line):
    def keep(c, regs):
        return "head" in regs and not is_ear(c) and c.z > hairline(c, **line)

    def offset(co, n):
        top = max(0.0, min(1.0, (co.z - 1.66) / 0.13))
        o = base + volume * top
        if spikes:
            k = (math.floor(math.atan2(co.y, co.x) / (math.tau / 12)) % 2)
            o += spikes * k * top ** 1.5
        return o
    lf, ls, lb = locks

    def lock_len(mid):
        rel = mid - HEAD_C
        lr = math.hypot(rel.x, rel.y) or 1e-6
        fr = -rel.y / lr
        if abs(mid.x) > 0.085 and 1.60 < mid.z < 1.705 and abs(rel.y) < 0.05:
            return ls * 0.35           # sobre a orelha: mecha curta
        return ls + (lf - ls) * fr ** 2 if fr > 0 else ls + (lb - ls) * (-fr)
    return shell(name, body, rig, col, keep, offset, mat("Mat_Hair"), locks=lock_len)


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = name
    obj.data.name = name
    obj.hide_set(True)
    return obj


CROWN = Vector((0.0, 0.040, 1.805))


def scalp_tris(body, **line):
    """Triângulos da pele da cabeça acima da linha do cabelo (posição de repouso)."""
    me = body.data
    head_g = body.vertex_groups.get("region_head")
    hv = set()
    for v in me.vertices:
        for g in v.groups:
            if g.group == head_g.index and g.weight > 0.5:
                hv.add(v.index)
    me.calc_loop_triangles()
    tris = []
    for lt in me.loop_triangles:
        if me.polygons[lt.polygon_index].material_index != 0:
            continue
        if not all(i in hv for i in lt.vertices):
            continue
        cs = [me.vertices[i].co.copy() for i in lt.vertices]
        c = (cs[0] + cs[1] + cs[2]) / 3
        if is_ear(c) or c.z < hairline(c, **line) - 0.004:
            continue
        tris.append((cs, lt.area, me.polygons[lt.polygon_index].normal.copy()))
    return tris


def sample_scalp(tris, n, rng):
    total = sum(t[1] for t in tris)
    out = []
    for _ in range(n):
        r = rng.random() * total
        for cs, area, nrm in tris:
            r -= area
            if r <= 0:
                break
        a, b = rng.random(), rng.random()
        if a + b > 1:
            a, b = 1 - a, 1 - b
        p = cs[0] + (cs[1] - cs[0]) * a + (cs[2] - cs[0]) * b
        out.append((p, nrm))
    return out


def lock_mesh(verts, faces, pts, widths, thick, normals, round_=False):
    """Mecha afunilada: anéis de 4 (achatada) ou 6 (redonda) lados até uma ponta."""
    sides = 6 if round_ else 4
    base = len(verts)
    n = len(pts)
    for i in range(n - 1):
        t = (pts[i + 1] - pts[i]).normalized() if i < n - 1 else (pts[i] - pts[i - 1]).normalized()
        s = t.cross(normals[i])
        if s.length < 1e-5:
            s = t.orthogonal()
        s.normalize()
        u = s.cross(t).normalized()
        w = widths[i]
        for k in range(sides):
            a = math.tau * k / sides
            verts.append(pts[i] + s * math.cos(a) * w + u * math.sin(a) * w * (1.0 if round_ else thick))
    tip = len(verts)
    verts.append(pts[-1])
    rings = n - 1
    for i in range(rings - 1):
        for k in range(sides):
            a = base + i * sides + k
            b = base + i * sides + (k + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    last = base + (rings - 1) * sides
    for k in range(sides):
        faces.append((last + k, last + (k + 1) % sides, tip))
    faces.append(tuple(base + k for k in reversed(range(sides))))


# estilo: (contagem, comprimento mín/máx, largura, levante, gravidade, redondo, linha do cabelo,
#          função extra de comprimento por posição)
def _len_fringe(p, fr):
    return 1.0 + 0.55 * max(0.0, fr) ** 2


def _len_bob(p, fr):
    return 1.0 + 1.6 * max(0.0, -fr + 0.3)


HAIR_STYLES = {
    "baguncado": dict(n=70, length=(0.035, 0.060), width=0.024, lift=0.55, grav=0.30, line={}),
    "espetado": dict(n=60, length=(0.040, 0.068), width=0.024, lift=1.10, grav=0.05, line={}),
    "franja": dict(n=75, length=(0.040, 0.060), width=0.024, lift=0.30, grav=0.70,
                   line={}, extra=_len_fringe),
    "ondulado": dict(n=60, length=(0.035, 0.055), width=0.028, lift=0.75, grav=0.40, line={},
                     curl=0.010),
    "dreads": dict(n=55, length=(0.080, 0.150), width=0.0075, lift=0.55, grav=1.30, round_=True,
                   line={}),
    "chanel": dict(n=85, length=(0.050, 0.068), width=0.026, lift=0.20, grav=1.20,
                   line={"side_z": 1.650}, extra=_len_bob),
    "longo": dict(n=95, length=(0.055, 0.080), width=0.026, lift=0.20, grav=1.30,
                  line={"side_z": 1.650}, extra=lambda p, fr: 1.0 + 2.6 * max(0.0, -fr + 0.4)),
}


def hair_locks(name, body, bvh_full, rig, col, style, seed=7):
    import random
    st = HAIR_STYLES[style]
    rng = random.Random(seed)
    line = dict(front_z=1.735)
    line.update(st.get("line", {}))
    tris = scalp_tris(body, **line)
    roots = sample_scalp(tris, st["n"], rng)
    verts, faces = [], []
    for p, nrm in roots:
        rel = p - HEAD_C
        lr = math.hypot(rel.x, rel.y) or 1e-6
        fr = -rel.y / lr
        radial = p - CROWN
        radial -= nrm * radial.dot(nrm)
        if radial.length < 1e-4:
            radial = Vector((rng.uniform(-1, 1), -1, 0))
            radial -= nrm * radial.dot(nrm)
        radial.normalize()
        jitter = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * 0.35
        jitter -= nrm * jitter.dot(nrm)
        lift = st["lift"] * rng.uniform(0.7, 1.3)
        d = (radial + jitter + nrm * lift).normalized()
        L = rng.uniform(*st["length"])
        if "extra" in st:
            L *= st["extra"](p, fr)
        segs = 5
        pts, nrms, widths = [], [], []
        top = max(0.0, min(1.0, (p.z - 1.66) / 0.13))
        min_off = 0.011 + 0.010 * top
        root = p + nrm * (min_off * 0.55)
        curl = st.get("curl", 0.0)
        side = Vector((d.y, -d.x, 0)).normalized() if abs(d.z) < 0.99 else Vector((1, 0, 0))
        for i in range(segs + 1):
            t = i / segs
            q = root + d * L * t + Vector((0, 0, -1)) * st["grav"] * L * t * t
            if curl:
                q += side * math.sin(t * math.pi * 2.0 + rng.random() * 3) * curl * t
            # não atravessar a cabeça/rosto: empurra para fora da pele
            if i > 0:
                loc, sn, _, _ = bvh_full.find_nearest(q)
                if loc is not None:
                    h = (q - loc).dot(sn)
                    want = min_off * (0.75 + 0.25 * (1 - t)) + 0.002 * t
                    if h < want:
                        q = q + sn * (want - h)
                    nn = sn
                else:
                    nn = nrm
            else:
                nn = nrm
            # franja não cobre os olhos
            pts.append(q)
            nrms.append(nn)
            widths.append(st["width"] * rng.uniform(0.8, 1.2) * (1.0 - 0.85 * t ** 1.6))
        # franja nunca passa da linha da sobrancelha: encurta a mecha inteira
        if fr > 0.1:
            low = min(range(len(pts)), key=lambda i: pts[i].z)
            if pts[low].z < 1.712 and abs(pts[low].x) < 0.09:
                k = max(0.15, (root.z - 1.712) / max(1e-4, root.z - pts[low].z))
                pts = [root + (q - root) * k for q in pts]
        lock_mesh(verts, faces, pts, widths, 0.50, nrms, st.get("round_", False))
    return rigid_head_part(name + "_locks", verts, faces, rig, col, mat("Mat_Hair"))


def build_hairs(body, rig, col):
    bvh_full = skin_bvh(body)
    out = []
    no_locks = (0.0, 0.0, 0.0)
    # raspado: só a casca curta (degradê)
    out.append(hair_cap("hair__raspado", body, rig, col, 0.0030, 0.0020, locks=no_locks,
                        front_z=1.742))
    for i, style in enumerate(HAIR_STYLES):
        line = {"front_z": 1.735, **HAIR_STYLES[style].get("line", {})}
        cap = hair_cap(f"hair__{style}_cap", body, rig, col, 0.0100, 0.0110, locks=no_locks,
                       **line)
        locks = hair_locks(f"hair__{style}", body, bvh_full, rig, col, style, seed=11 + i)
        out.append(join([cap, locks], f"hair__{style}"))
    # rabo de cavalo e coque: casca + mechas curtas na frente + volume preso à cabeça
    cap = hair_cap("hair__rabo_cap", body, rig, col, 0.0070, 0.0090, locks=no_locks,
                   front_z=1.735)
    pts = [Vector((0, 0.098, 1.700)), Vector((0, 0.128, 1.672)), Vector((0, 0.140, 1.610)),
           Vector((0, 0.132, 1.540)), Vector((0, 0.120, 1.475))]
    v, f = tube(pts, [0.024, 0.030, 0.026, 0.019, 0.006])
    tail = rigid_head_part("hair__rabo_tail", v, f, rig, col, mat("Mat_Hair"))
    out.append(join([cap, tail], "hair__rabo"))
    cap = hair_cap("hair__coque_cap", body, rig, col, 0.0070, 0.0100, locks=no_locks,
                   front_z=1.740)
    v, f = blob(Vector((0, 0.070, 1.792)), Vector((0.036, 0.032, 0.030)))
    bun = rigid_head_part("hair__coque_bun", v, f, rig, col, mat("Mat_Hair"))
    out.append(join([cap, bun], "hair__coque"))
    return out


# --------------------------------------------------------------------------------------
# barbas
# --------------------------------------------------------------------------------------
def beard_field(refs, top=None, only_chin=False):
    """Campo contínuo (positivo dentro da barba) para o recorte liso."""
    mc = refs["mouth"]

    def g(c):
        lim = (mc.z + 0.010 + 0.030 * min(1.0, abs(c.x) / 0.075) ** 2) if top is None else top
        vals = [lim - c.z, 0.035 - c.y]
        if c.y < 0.0:
            vals.append(math.hypot(c.x - mc.x, (c.z - mc.z) * 1.6) - 0.014)
        if only_chin:
            vals.append(0.030 - abs(c.x) - max(0.0, mc.z - c.z) * 0.2)
        return min(vals)
    return g


def beard_zone(refs, top=None, only_chin=False):
    mc = refs["mouth"]

    def keep(c, regs):
        lim = (mc.z + 0.010 + 0.030 * min(1.0, abs(c.x) / 0.075) ** 2) if top is None else top
        if not ("head" in regs or "neck" in regs) or is_ear(c):
            return False
        if "neck" in regs and not (c.z > 1.525 and c.y < 0.01):
            return False
        return c.z < lim + 0.03
    return keep


def build_beards(body, refs, rig, col):
    out = []
    out.append(shell("beard__rala", body, rig, col, beard_zone(refs), lambda co, n: 0.0012,
                     mat("Mat_Stubble"), outline=False, subdiv=2, field=beard_field(refs)))
    out.append(shell("beard__cavanhaque", body, rig, col,
                     beard_zone(refs, top=refs["mouth"].z + 0.004, only_chin=True),
                     lambda co, n: 0.0055, mat("Mat_Beard"), subdiv=2,
                     field=beard_field(refs, top=refs["mouth"].z + 0.004, only_chin=True)))
    out.append(shell("beard__curta", body, rig, col, beard_zone(refs),
                     lambda co, n: 0.0065, mat("Mat_Beard"), subdiv=2,
                     field=beard_field(refs)))

    def long_post(co):
        low = max(0.0, min(1.0, (1.600 - co.z) / 0.035))
        frontal = max(0.0, min(1.0, -co.y / 0.06))
        return Vector((0.0, -0.010 * low * frontal, -0.045 * low * frontal))
    out.append(shell("beard__longa", body, rig, col, beard_zone(refs),
                     lambda co, n: 0.0085, mat("Mat_Beard"), post=long_post, subdiv=2,
                     field=beard_field(refs)))
    return out


# --------------------------------------------------------------------------------------
# roupa básica (cascas do corpo)
# --------------------------------------------------------------------------------------
def build_clothes(body, rig, col):
    out = []
    S_cuff = hb.ARM_UPPER + 0.09

    def arm_s(c):
        side = 1 if c.x >= 0 else -1
        d, _ = hb.arm_axes(side)
        return (c - hb.SHOULDER_J(side)).dot(d)

    def top_keep(sleeve, hem_z):
        def keep(c, regs):
            if regs & {"torso", "neck"} and c.z < 1.47:
                return True
            if "pelvis" in regs and c.z > hem_z:
                return True
            if regs & {"upperarm", "forearm"} and arm_s(c) < sleeve:
                return True
            if "thigh" in regs and c.z > hem_z:
                return True
            return False
        return keep
    out.append(shell("top__camisa", body, rig, col, top_keep(hb.ARM_UPPER * 0.55, 0.96),
                     lambda co, n: 0.0060, mat("Mat_Cloth")))
    out.append(shell("top__tunica", body, rig, col, top_keep(S_cuff, 0.70),
                     lambda co, n: 0.0080 + 0.010 * max(0.0, min(1.0, (0.95 - co.z) / 0.2)),
                     mat("Mat_Cloth")))
    out.append(shell("top__colete", body, rig, col, top_keep(-1.0, 0.98),
                     lambda co, n: 0.0095, mat("Mat_Cloth")))

    def bottom_keep(low_z):
        def keep(c, regs):
            if "pelvis" in regs or "crotch" in regs:
                return c.z < 1.045
            if "torso" in regs:
                return c.z < 1.045
            return bool(regs & {"thigh", "calf"}) and c.z > low_z
        return keep
    out.append(shell("bottom__calca", body, rig, col, bottom_keep(0.105),
                     lambda co, n: 0.0050, mat("Mat_Pants")))
    out.append(shell("bottom__bermuda", body, rig, col, bottom_keep(0.56),
                     lambda co, n: 0.0060, mat("Mat_Pants")))

    def feet_keep(top_z):
        def keep(c, regs):
            return bool(regs & {"foot", "calf"}) and c.z < top_z
        return keep
    out.append(shell("feet__botas", body, rig, col, feet_keep(0.34),
                     lambda co, n: 0.0075, mat("Mat_Leather")))
    out.append(shell("feet__sapatos", body, rig, col, feet_keep(0.115),
                     lambda co, n: 0.0045, mat("Mat_Leather")))
    return out


# --------------------------------------------------------------------------------------
# renders de validação
# --------------------------------------------------------------------------------------
LOOKS = [  # (rótulo, peças, shape keys)
    ("andarilho", ["hair__baguncado", "nose__reto", "beard__rala", "top__tunica", "bottom__calca",
                   "feet__botas"], {"jaw_width": 0.4, "brow_ridge": 0.5}),
    ("batedora", ["hair__rabo", "nose__arrebitado", "brow__arqueada", "top__camisa",
                  "bottom__calca", "feet__botas"],
     {"body_feminine": 1.0, "eye_round": 0.6, "chin_pointed": 0.6, "mouth_full": 0.5}),
    ("ferreiro", ["nose__largo", "brow__grossa", "beard__longa", "mustache__cheio",
                  "top__colete", "bottom__calca", "feet__botas"],
     {"body_muscular": 1.0, "body_heavy": 0.4, "jaw_width": 1.0, "eye_narrow": 0.5,
      "face_width": 0.6}),
    ("arcanista", ["hair__chanel", "nose__aquilino", "brow__brava", "beard__cavanhaque",
                   "top__tunica", "bottom__calca", "feet__sapatos"],
     {"body_thin": 0.8, "face_long": 1.0, "eye_tilt_up": 1.0, "cheeks_full": 0.0}),
    ("sorridente", ["hair__franja", "nose__pequeno", "brow__triste", "top__camisa",
                    "bottom__bermuda", "feet__sapatos"],
     {"cheeks_full": 1.0, "eye_round": 1.0, "eye_tilt_down": 0.6, "expr_smile": 1.0,
      "mouth_wide": 0.6}),
    ("guerreira", ["hair__coque", "nose__pontudo", "brow__falhada", "top__tunica",
                   "bottom__calca", "feet__botas"],
     {"body_feminine": 1.0, "body_muscular": 0.6, "eye_tilt_up": 0.5, "chin_pointed": 0.3}),
    ("espinhento", ["hair__espetado", "nose__reto", "brow__reta", "mustache__fino",
                    "top__camisa", "bottom__calca", "feet__botas"],
     {"eye_size": 0.4, "face_width": -0.0}),
]


def apply_look(objs, body, parts, keys):
    for o in objs:
        o.hide_render = o.name not in parts
    for ob in [body] + objs:
        sk = ob.data.shape_keys
        if sk is None:
            continue
        for kb in sk.key_blocks[1:]:
            kb.value = keys.get(kb.name, 0.0)
    hide_brow = any(p.startswith("brow__") for p in parts)
    brow_mat = bpy.data.materials["Mat_Brow"]
    brow_mat.diffuse_color[3] = 1.0
    body["hide_body_brow"] = hide_brow
    # some com a sobrancelha fina do corpo quando outra é escolhida (só nos renders)
    for slot in body.material_slots:
        if slot.material and slot.material.name.startswith("Mat_Brow"):
            slot.material = bpy.data.materials["Mat_Skin"] if hide_brow else brow_mat


def render_hairs(rig, body, objs):
    tmp = os.path.join(RENDER_DIR, "_hair")
    os.makedirs(tmp, exist_ok=True)
    cams = {o.name: o for o in bpy.data.objects if o.type == "CAMERA"}
    cf = cams["Cam_Front"]
    hairs = [o.name for o in objs if o.name.startswith("hair__")]
    row1, row2 = [], []
    for h in hairs:
        apply_look(objs, body, [h, "nose__reto", "brow__grossa", "top__camisa"], {})
        hb.upd()
        cf.data.ortho_scale = 0.46
        for row, loc in ((row1, (0, -8, 1.70)), (row2, (-5.4, -5.4, 2.4))):
            cf.location = Vector(loc)
            hb.look_at(cf, (0, 0, 1.68))
            p = os.path.join(tmp, f"{h}_{len(row)}_{loc[0]}.png")
            hb.render(cf, p, (360, 360))
            row.append(p)
    hb.compose([row1, row2], os.path.join(RENDER_DIR, "hairs.png"), (360, 360))
    for fn in os.listdir(tmp):
        os.remove(os.path.join(tmp, fn))
    os.rmdir(tmp)


def renders(rig, body, objs):
    os.makedirs(RENDER_DIR, exist_ok=True)
    tmp = os.path.join(RENDER_DIR, "_frames")
    os.makedirs(tmp, exist_ok=True)
    hb.p_tpose(rig) if False else hb.reset_pose(rig)
    cams = {o.name: o for o in bpy.data.objects if o.type == "CAMERA"}
    cf, ci = cams["Cam_Front"], cams["Cam_Iso"]
    bpy.data.materials["Mat_Brow"]["keep"] = True
    rows = {"full": [], "face": [], "iso": []}
    for label, parts, keys in LOOKS:
        apply_look(objs, body, parts, keys)
        hb.upd()
        cf.data.ortho_scale = 2.05
        cf.location = Vector((0, -8, 0.95))
        hb.look_at(cf, (0, 0, 0.95))
        p = os.path.join(tmp, f"full_{label}.png")
        hb.render(cf, p, (420, 900))
        rows["full"].append(p)
        cf.data.ortho_scale = 0.40
        cf.location = Vector((0.35 * 8 / 8, -8, 1.67))
        hb.look_at(cf, (0, 0, 1.66))
        p = os.path.join(tmp, f"face_{label}.png")
        hb.render(cf, p, (420, 420))
        rows["face"].append(p)
        ci.location = Vector(hb.iso_loc(3.6, (0, 0, 0.95)))
        hb.look_at(ci, (0, 0, 0.95))
        p = os.path.join(tmp, f"iso_{label}.png")
        hb.render(ci, p, (420, 600))
        rows["iso"].append(p)
    hb.compose([rows["full"]], os.path.join(RENDER_DIR, "looks_front.png"), (420, 900))
    hb.compose([rows["face"]], os.path.join(RENDER_DIR, "looks_faces.png"), (420, 420))
    hb.compose([rows["iso"]], os.path.join(RENDER_DIR, "looks_iso.png"), (420, 600))
    for fn in os.listdir(tmp):
        os.remove(os.path.join(tmp, fn))
    os.rmdir(tmp)
    apply_look(objs, body, [], {})


# --------------------------------------------------------------------------------------
def export(rig, body, objs):
    os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
    hb.stop(rig)
    undo = hb.swap_export_materials(body)
    mods = [o.modifiers["Outline"] for o in objs if "Outline" in o.modifiers]
    for m in mods:
        m.show_viewport = m.show_render = False
    try:
        bpy.ops.object.select_all(action="DESELECT")
        for o in [rig, body] + objs:
            o.hide_set(False)
            o.hide_viewport = False
            o.select_set(True)
        bpy.context.view_layer.objects.active = rig
        kwargs = dict(filepath=OUT_GLB, export_format="GLB", use_selection=True,
                      export_apply=False, export_yup=True, export_skins=True,
                      export_def_bones=True, export_morph=True, export_morph_normal=True,
                      export_animations=True, export_animation_mode="ACTIONS",
                      export_materials="EXPORT", export_extras=False)
        try:
            bpy.ops.export_scene.gltf(export_vertex_color="ACTIVE", **kwargs)
        except TypeError:
            bpy.ops.export_scene.gltf(export_colors=True, **kwargs)
    finally:
        undo()
        for m in mods:
            m.show_viewport = m.show_render = True
        for o in objs:
            o.hide_set(True)


# Proporção de RPG estilizado gravada na malha (todas as shape keys juntas):
# cabeça +22% (≈6,3 cabeças de altura), mãos +35%, pés +24% (referência de RPG
# estilizado: cabeça expressiva, mãos e pés grandes). Cada região cresce em
# volta da própria articulação, ponderada pelo peso dos ossos, então a junção com o
# pescoço, o pulso e o tornozelo continua lisa e a animação não muda.
STYLE_SCALE = [
    ("head", ["head"], 1.22),
    ("hand.l", ["hand.l", "index", "middle", "ring", "pinky", "thumb"], 1.35),
    ("hand.r", ["hand.r", "index", "middle", "ring", "pinky", "thumb"], 1.35),
    ("foot.l", ["foot.l", "toes.l"], 1.24),
    ("foot.r", ["foot.r", "toes.r"], 1.24),
]


def stylize(objs, rig):
    bones = rig.data.bones
    for ob in objs:
        if ob.type != "MESH":
            continue
        groups = {g.index: g.name for g in ob.vertex_groups}
        me = ob.data
        weights = []
        for v in me.vertices:
            weights.append({groups[g.group]: g.weight for g in v.groups if g.group in groups})
        layers = [k.data for k in me.shape_keys.key_blocks] if me.shape_keys else []
        for pivot_bone, names, s in STYLE_SCALE:
            side = pivot_bone[-2:] if pivot_bone[-2:] in (".l", ".r") else ""
            pivot = rig.matrix_world @ bones[pivot_bone].head_local
            for i, wd in enumerate(weights):
                w = 0.0
                for g, x in wd.items():
                    if any(g == n or (g.startswith(n) and g.endswith(side)) for n in names):
                        w += x
                if w <= 0.0:
                    continue
                f = (s - 1.0) * min(w, 1.0)
                for lay in layers + [me.vertices]:
                    co = lay[i].co
                    lay[i].co = co + (co - pivot) * f
        me.update()


# Volume de perfil (profundidade): de lado o corpo base era raso. Cada linha empurra
# a frente (-Y no Blender) e as costas (+Y) para longe do eixo do osso, numa faixa
# do comprimento dele (t de 0 = cabeça do osso a 1 = ponta), ponderado pelo peso.
#   (osso, t0, t1, fator frente, fator costas)
STYLE_DEPTH = [
    ("chest", 0.05, 0.95, 1.08, 1.14),       # peitoral (placa, não busto) e dorsal
    ("spine", 0.0, 1.0, 1.04, 1.10),         # lombar
    ("hips", 0.0, 1.0, 1.02, 1.14),          # glúteo (parte de cima)
    ("upperleg.l", -0.05, 0.35, 1.04, 1.12), # glúteo e posterior da coxa
    ("upperleg.r", -0.05, 0.35, 1.04, 1.12),
    ("upperleg.l", 0.2, 0.85, 1.06, 1.04),   # quadríceps
    ("upperleg.r", 0.2, 0.85, 1.06, 1.04),
    ("lowerleg.l", 0.08, 0.6, 1.0, 1.10),    # panturrilha (a forma vem de hero_body)
    ("lowerleg.r", 0.08, 0.6, 1.0, 1.10),
    ("upperarm.l", 0.1, 0.9, 1.10, 1.10),    # bíceps e tríceps (braço redondo de lado)
    ("upperarm.r", 0.1, 0.9, 1.10, 1.10),
]


def _bump(t, t0, t1):
    if t <= t0 or t >= t1:
        return 0.0
    x = (t - t0) / (t1 - t0)
    return math.sin(math.pi * x) ** 0.7


def stylize_depth(objs, rig):
    bones = rig.data.bones
    for ob in objs:
        if ob.type != "MESH":
            continue
        groups = {g.index: g.name for g in ob.vertex_groups}
        me = ob.data
        wmap = [{groups[g.group]: g.weight for g in v.groups if g.group in groups} for v in me.vertices]
        rest = [v.co.copy() for v in me.vertices]
        layers = ([k.data for k in me.shape_keys.key_blocks] if me.shape_keys else []) + [me.vertices]
        for name, t0, t1, kf, kb in STYLE_DEPTH:
            b = bones.get(name)
            if b is None:
                continue
            h = rig.matrix_world @ b.head_local
            tl = rig.matrix_world @ b.tail_local
            axis = tl - h
            L2 = max(axis.length_squared, 1e-9)
            for i, wd in enumerate(wmap):
                w = wd.get(name, 0.0)
                if w <= 0.0:
                    continue
                t = (rest[i] - h).dot(axis) / L2
                f = _bump(t, t0, t1) * min(w, 1.0)
                if f <= 0.0:
                    continue
                ay = h.y + axis.y * max(0.0, min(1.0, t))
                for lay in layers:
                    co = lay[i].co
                    r = co.y - ay
                    k = kf if r < 0.0 else kb
                    lay[i].co = Vector((co.x, ay + r * (1.0 + (k - 1.0) * f), co.z))
        me.update()


def main():
    bpy.ops.wm.open_mainfile(filepath=hb.OUT_BLEND)
    rig = bpy.data.objects["HB_Rig"]
    body = bpy.data.objects["Body"]
    hb.reset_pose(rig)
    root = bpy.data.collections["Humanoid_Base"]
    col = bpy.data.collections.new("HB_Parts")
    root.children.link(col)
    # Cabeça aprovada (personagem de teste): anatomia esculpida na própria malha do corpo,
    # olhos na órbita, nariz e lábios na superfície, orelhas esculpidas. As peças antigas
    # (nariz/sobrancelha/bigode avulsos, cabelos em cascas e pontas) saíram do jogo; as
    # funções continuam aqui só como referência até as novas variações.
    # Corpo: anatomia esculpida (peito, abdômen, V, braços, pernas) antes da cabeça.
    print("HP_BODY", hero_body.refine_body(body, rig), "vértices esculpidos")
    head = hero_head.refine_head(body)
    print("HP_NECK", hero_body.smooth_neck(body))
    body["hero_head_refined"] = True
    objs = []
    v, f = hero_hair.hair_mesh(head)
    objs.append(rigid_head_part("hair__baguncado", v, f, rig, col, mat("Mat_Hair")))
    v, f = hero_hair.beard_mesh(head)
    objs.append(rigid_head_part("beard__cheia", v, f, rig, col, mat("Mat_Beard")))
    objs += build_clothes(body, rig, col)
    stylize_depth([body] + objs, rig)
    stylize([body] + objs, rig)
    for o in objs:
        o.hide_render = True
    stats = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs}
    print("HP_PARTS", len(objs), stats)
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND, compress=True)
    try:
        export(rig, body, objs)
        print("HP_EXPORT", OUT_GLB, round(os.path.getsize(OUT_GLB) / 1024), "KB")
    except (RuntimeError, PermissionError) as exc:
        print("HP_EXPORT_FAILED", str(exc).splitlines()[-1][:200])
    if "--hairs" in ARGS:
        hb.reset_pose(rig)
        render_hairs(rig, body, objs)
    elif "--no-render" not in ARGS:
        renders(rig, body, objs)


if __name__ == "__main__":
    main()

"""Cabeça anatômica do herói, esculpida por campo de distância (SDF) sobre a malha base.

A malha da base humanoide tem a cabeça em anéis de 24 lados (bom para o rig, pobre em
anatomia). Aqui a região da cabeça é subdividida e cada vértice é projetado na superfície
de uma cabeça descrita por volumes anatômicos (crânio, face média, maçãs, maxilar, queixo,
arco das sobrancelhas, órbitas, nariz, lábios, orelhas), unidos com transição suave.

Tudo continua na mesma malha "Body": pesos do rig, máscara de regiões e shape keys são
preservados (as shape keys recebem o mesmo deslocamento que a pele). Olhos, pálpebras,
sobrancelhas e boca são refeitos sobre a superfície nova:
  - olho = globo ocular encaixado na órbita (só aparece pela abertura das pálpebras);
  - pálpebra superior = faixa escura que segue a borda real da abertura;
  - sobrancelha = faixa com volume colada ao arco da sobrancelha;
  - boca = vinco entre os lábios esculpidos + linha escura.

Medidas em metros, frente em -Y, esquerda do personagem em +X (iguais à base).
"""
import math

import bmesh
import numpy as np
from mathutils import Vector
from mathutils.kdtree import KDTree

# --------------------------------------------------------------------------------------
# primitivas de distância (vetorizadas: p é (N, 3))
# --------------------------------------------------------------------------------------


def _ell(p, c, r):
    r = np.asarray(r, float)
    q = (p - np.asarray(c, float)) / r
    k0 = np.linalg.norm(q, axis=-1)
    k1 = np.linalg.norm(q / r, axis=-1)
    return k0 * (k0 - 1.0) / np.maximum(k1, 1e-9)


def _cone(p, a, b, ra, rb):
    a = np.asarray(a, float)
    ba = np.asarray(b, float) - a
    pa = p - a
    h = np.clip((pa @ ba) / (ba @ ba), 0.0, 1.0)
    return np.linalg.norm(pa - h[:, None] * ba, axis=-1) - (ra + (rb - ra) * h)


def _smin(a, b, k):
    if k <= 0:
        return np.minimum(a, b)
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b * (1 - h) + a * h - k * h * (1 - h)


def _prim(p, spec):
    kind = spec[0]
    if kind == "ell":
        return _ell(p, spec[1], spec[2])
    if kind == "cone":
        return _cone(p, spec[1], spec[2], spec[3], spec[4])
    raise ValueError(kind)


def _mirror(spec):
    def mx(v):
        return (-v[0], v[1], v[2])
    if spec[0] == "ell":
        return ("ell", mx(spec[1]), spec[2])
    return ("cone", mx(spec[1]), mx(spec[2]), spec[3], spec[4])


# --------------------------------------------------------------------------------------
# anatomia: lista de operações (op, primitiva, suavidade, espelhar)
#   "u" = soma o volume, "s" = escava
# --------------------------------------------------------------------------------------
# Rosto masculino de teste: adulto jovem, maxilar marcado, nariz reto com ponte definida.
HEAD_MALE = {
    "skull": [
        ("u", ("ell", (0.0, 0.018, 1.712), (0.091, 0.104, 0.088)), 0.0, False),
        # parietal: crânio um pouco mais largo atrás e em cima (ovo visto de cima)
        ("u", ("ell", (0.0, 0.038, 1.728), (0.088, 0.080, 0.064)), 0.025, False),
        # osso frontal: testa mais vertical
        ("u", ("ell", (0.0, -0.034, 1.736), (0.068, 0.056, 0.054)), 0.025, False),
        ("u", ("ell", (0.0, -0.012, 1.650), (0.088, 0.084, 0.066)), 0.030, False),
        # pescoço (casa com a malha do pescoço da base)
        ("u", ("cone", (0.0, 0.014, 1.440), (0.0, 0.012, 1.596), 0.066, 0.060), 0.014, False),
        # occipital: a nuca projeta para trás antes do pescoço
        ("u", ("ell", (0.0, 0.050, 1.665), (0.070, 0.070, 0.060)), 0.020, False),
        # maxilar: ângulo sob a orelha até o queixo
        ("u", ("cone", (0.066, 0.008, 1.622), (0.028, -0.070, 1.582), 0.012, 0.012), 0.026, True),
        # maxila: base onde os lábios assentam (sem ela a boca vira focinho)
        ("u", ("ell", (0.0, -0.058, 1.612), (0.038, 0.036, 0.030)), 0.028, False),
        # queixo
        ("u", ("ell", (0.0, -0.079, 1.584), (0.027, 0.020, 0.019)), 0.014, False),
        # maçãs do rosto
        ("u", ("ell", (0.057, -0.052, 1.660), (0.030, 0.027, 0.018)), 0.030, True),
        # testa: arco das sobrancelhas
        ("u", ("ell", (0.0, -0.077, 1.704), (0.068, 0.026, 0.013)), 0.014, False),
        ("u", ("ell", (0.030, -0.080, 1.702), (0.026, 0.022, 0.010)), 0.010, True),
    ],
    "sockets": [
        # têmporas levemente afundadas (tira o aspecto de esfera)
        ("s", ("ell", (0.098, -0.030, 1.700), (0.016, 0.034, 0.026)), 0.020, True),
        # órbitas (o globo ocular aparece por elas)
        ("s", ("ell", (0.034, -0.0905, 1.6795), (0.0185, 0.0100, 0.0076)), 0.005, True),
    ],
    "nose": [
        ("u", ("cone", (0.0, -0.089, 1.700), (0.0, -0.1075, 1.646), 0.0074, 0.0095), 0.008, False),
        ("u", ("ell", (0.0, -0.1075, 1.6385), (0.0108, 0.0098, 0.0098)), 0.007, False),
        ("u", ("ell", (0.0122, -0.0975, 1.6350), (0.0088, 0.0090, 0.0080)), 0.007, True),
        ("s", ("ell", (0.0064, -0.1050, 1.6290), (0.0034, 0.0040, 0.0020)), 0.003, True),
    ],
    "mouth": [
        ("u", ("ell", (0.0, -0.0880, 1.6105), (0.0205, 0.0100, 0.0058)), 0.006, False),
        ("u", ("ell", (0.0, -0.0860, 1.5985), (0.0170, 0.0100, 0.0062)), 0.006, False),
        ("s", ("ell", (0.0, -0.0990, 1.6045), (0.0195, 0.0110, 0.0010)), 0.0015, False),
    ],
    "ears": [],   # orelhas são peças próprias (ver _ear)
    # laterais planas acima da orelha (têmporas/parietal) e topo levemente achatado
    "flats": [],
}

# olhos: centro do globo, raio, direção do olhar (leve divergência para fora)
EYE = {"center": (0.034, -0.0762, 1.6790), "radius": 0.0134, "gaze_out": 0.08,
       "iris": 0.64, "pupil": 0.30}
MOUTH_Z = 1.6045


def head_sdf(spec):
    ops = []
    for group in ("skull", "sockets", "nose", "mouth", "ears"):
        for op, prim, k, mirror in spec.get(group, []):
            ops.append((op, prim, k))
            if mirror:
                ops.append((op, _mirror(prim), k))

    flats = spec.get("flats", [])

    def f(p):
        p = np.atleast_2d(np.asarray(p, float))
        d = None
        for op, prim, k in ops:
            v = _prim(p, prim)
            if d is None:
                d = v
            elif op == "u":
                d = _smin(d, v, k)
            else:
                d = -_smin(-d, v, k)
        for kind, val, k, zr in flats:
            if kind == "side":
                plane = np.abs(p[:, 0]) - val
            else:
                plane = p[:, 2] - val
            if zr:
                w = np.clip((p[:, 2] - zr[0]) / (zr[1] - zr[0]), 0, 1)
                w = w * w * (3 - 2 * w)
                plane = plane + (1 - w) * 0.05
            d = -_smin(-d, -plane, k)
        return d
    return f


# --------------------------------------------------------------------------------------
# projeção
# --------------------------------------------------------------------------------------
def ray_centers(co):
    c = np.zeros_like(co)
    c[:, 1] = 0.012
    zc = np.clip(co[:, 2], 1.598, 1.728)
    # pescoço (abaixo do queixo): raio horizontal, senão a malha densa do corpo
    # escorrega em diagonal e forma anéis
    t = np.clip((co[:, 2] - 1.53) / 0.05, 0.0, 1.0)
    c[:, 2] = co[:, 2] + (zc - co[:, 2]) * t * t * (3 - 2 * t)
    return c


def project(co, sdf, step=0.0012, reach=0.24):
    """Primeiro cruzamento da superfície saindo do centro (interno) na direção do vértice."""
    cen = ray_centers(co)
    d = co - cen
    n = np.linalg.norm(d, axis=-1, keepdims=True)
    d = d / np.maximum(n, 1e-9)
    ts = np.arange(0.0, reach, step)
    out = co.copy()
    chunk = 2000
    for s in range(0, len(co), chunk):
        cc, dd = cen[s:s + chunk], d[s:s + chunk]
        pts = cc[:, None, :] + dd[:, None, :] * ts[None, :, None]
        vals = sdf(pts.reshape(-1, 3)).reshape(len(cc), len(ts))
        pos = vals > 0
        idx = np.argmax(pos, axis=1)
        ok = pos[np.arange(len(cc)), idx] & (idx > 0)
        i1 = np.maximum(idx, 1)
        v0 = vals[np.arange(len(cc)), i1 - 1]
        v1 = vals[np.arange(len(cc)), i1]
        t = ts[i1 - 1] + step * (-v0) / np.maximum(v1 - v0, 1e-12)
        res = cc + dd * t[:, None]
        out[s:s + chunk][ok] = res[ok]
    return out


def _smooth(z, a, b):
    t = np.clip((z - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


# --------------------------------------------------------------------------------------
# operação principal
# --------------------------------------------------------------------------------------
FACE_MATS = ("Mat_EyeWhite", "Mat_EyeIris", "Mat_Pupil", "Mat_Lash", "Mat_Brow", "Mat_Mouth")


def refine_head(body, spec=HEAD_MALE, cuts=3, face_cuts=2):
    me = body.data
    names = [m.name for m in me.materials]
    mi = {n: names.index(n) for n in names}
    sdf = head_sdf(spec)
    head_gi = body.vertex_groups["head"].index
    bm = bmesh.new()
    bm.from_mesh(me)
    deform = bm.verts.layers.deform.active
    shapes = list(bm.verts.layers.shape.values())

    # 1) tira os detalhes antigos do rosto (discos de olho, sobrancelha, boca)
    old = [f for f in bm.faces if f.material_index in [mi[n] for n in FACE_MATS]]
    bmesh.ops.delete(bm, geom=old, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")

    ear_v = [v for v in bm.verts if abs(v.co.x) > 0.104 and 1.62 < v.co.z < 1.72
             and -0.04 < v.co.y < 0.06]
    bmesh.ops.delete(bm, geom=ear_v, context="VERTS")
    holes = [e for e in bm.edges if e.is_boundary and abs(e.verts[0].co.x) > 0.08
             and 1.60 < e.verts[0].co.z < 1.74]
    bmesh.ops.holes_fill(bm, edges=holes, sides=8)
    for f in bm.faces:
        if f.material_index != 0 and all(f2.material_index == 0 for e in f.edges
                                         for f2 in e.link_faces if f2 != f):
            pass

    def head_faces(zmin, box=None):
        out = []
        for f in bm.faces:
            if f.material_index != 0:
                continue
            c = f.calc_center_median()
            if c.z < zmin:
                continue
            if box and not (abs(c.x) < box[0] and c.y < box[1] and box[2] < c.z < box[3]):
                continue
            out.append(f)
        return out

    # 2) mais resolução na cabeça e, de novo, no rosto
    edges = list({e for f in head_faces(1.548) for e in f.edges})
    bmesh.ops.subdivide_edges(bm, edges=edges, cuts=cuts, use_grid_fill=True, smooth=0.0)
    _project_bm(bm, sdf, shapes)
    edges = list({e for f in head_faces(1.575, box=(0.075, -0.035, 1.585, 1.722))
                  for e in f.edges})
    bmesh.ops.subdivide_edges(bm, edges=edges, cuts=face_cuts, use_grid_fill=True, smooth=0.0)
    _project_bm(bm, sdf, shapes)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])

    skin = [v for v in bm.verts if v.co.z > 1.55 and any(f.material_index == 0
                                                         for f in v.link_faces)]
    kd = KDTree(len(skin))
    for i, v in enumerate(skin):
        kd.insert(v.co, i)
    kd.balance()

    ctx = _Ctx(bm, deform, shapes, head_gi, body, skin, kd)
    # 3) olhos, pálpebras, sobrancelhas, boca
    for side in (1, -1):
        _eye(ctx, sdf, side, mi)
        _brow(ctx, sdf, side, mi)
    _mouth_line(ctx, sdf, mi)
    for side in (1, -1):
        _ear(ctx, sdf, side, mi)
    thin_face_outline(bm, body)

    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    me.update()
    face_shading_normals(body, sdf)
    return sdf


def _project_bm(bm, sdf, shapes):
    vs = [v for v in bm.verts if v.co.z > 1.47 and any(f.material_index == 0
                                                      for f in v.link_faces)]
    co = np.array([tuple(v.co) for v in vs])
    new = project(co, sdf)
    w = _smooth(co[:, 2], 1.47, 1.545)[:, None]   # transição longa: sem anel no pescoço
    new = co + (new - co) * w
    for v, p in zip(vs, new):
        d = Vector(p) - v.co
        v.co += d
        for lay in shapes:
            v[lay] += d


class _Ctx:
    def __init__(self, bm, deform, shapes, head_gi, body, skin, kd):
        self.bm, self.deform, self.shapes, self.head_gi = bm, deform, shapes, head_gi
        self.body, self.skin, self.kd = body, skin, kd
        self.region = (bm.loops.layers.float_color.get("Region")
                       or bm.loops.layers.color.get("Region"))
        og = body.vertex_groups.get("outline_width")
        self.outline_gi = og.index if og else None

    def vert(self, co, outline=0.0):
        v = self.bm.verts.new(co)
        v[self.deform][self.head_gi] = 1.0
        if self.outline_gi is not None:
            v[self.deform][self.outline_gi] = outline
        # shape keys: acompanha o vértice de pele mais próximo
        _, i, _ = self.kd.find(co)
        near = self.skin[i]
        for lay in self.shapes:
            v[lay] = co + (near[lay] - near.co)
        return v

    def face(self, verts, mat, n_out=None):
        f = self.bm.faces.new(verts)
        f.material_index = mat
        f.smooth = True
        f.normal_update()
        if n_out is not None and f.normal.dot(n_out) < 0:
            f.normal_flip()
        if self.region is not None:
            for loop in f.loops:
                loop[self.region] = (1.0, 0.0, 0.0, 0.0)   # região 1 = cabeça
        return f


def _eye(ctx, sdf, side, mi):
    c = Vector(EYE["center"])
    c.x *= side
    r = EYE["radius"]
    gaze = Vector((side * EYE["gaze_out"], -1.0, 0.0)).normalized()
    ax_r = Vector((0, 0, 1)).cross(gaze).normalized()      # lateral
    ax_u = gaze.cross(ax_r).normalized()                   # cima
    if ax_u.z < 0:
        ax_u = -ax_u
    rings, segs = 12, 20
    phis = [math.pi * 0.62 * (i / rings) ** 1.0 for i in range(1, rings + 1)]
    pole = ctx.vert(c + gaze * r)
    ring_verts = []
    for ph in phis:
        row = []
        for k in range(segs):
            th = math.tau * k / segs
            dirv = gaze * math.cos(ph) + (ax_r * math.cos(th) + ax_u * math.sin(th)) * math.sin(ph)
            row.append(ctx.vert(c + dirv * r))
        ring_verts.append(row)
    ip, ii = EYE["pupil"], EYE["iris"]

    def mat_for(ph):
        if ph <= ip + 1e-6:
            return mi["Mat_Pupil"]
        if ph <= ii + 1e-6:
            return mi["Mat_EyeIris"]
        return mi["Mat_EyeWhite"]
    for k in range(segs):
        ctx.face((pole, ring_verts[0][k], ring_verts[0][(k + 1) % segs]), mat_for(phis[0]), gaze)
    for i in range(rings - 1):
        m = mat_for((phis[i] + phis[i + 1]) * 0.5)
        for k in range(segs):
            a, b = ring_verts[i][k], ring_verts[i][(k + 1) % segs]
            a2, b2 = ring_verts[i + 1][k], ring_verts[i + 1][(k + 1) % segs]
            n = ((a.co + b2.co) * 0.5 - c).normalized()
            ctx.face((a, b, b2, a2), m, n)
    # brilho no olho (pequeno disco)
    hl = c + (gaze * math.cos(0.30) + (ax_r * -side * 0.6 + ax_u * 0.8).normalized()
              * math.sin(0.30)) * (r + 0.0003)
    hv = [ctx.vert(hl + (ax_r * math.cos(t) + ax_u * math.sin(t)) * 0.0017)
          for t in [math.tau * j / 6 for j in range(6)]]
    hc = ctx.vert(hl + gaze * 0.0001)
    for j in range(6):
        ctx.face((hc, hv[j], hv[(j + 1) % 6]), mi["Mat_EyeWhite"], gaze)

    # pálpebra superior: segue a borda real da abertura (onde o globo encontra a pele)
    def dirs(th, ph):
        return gaze * math.cos(ph) + (ax_r * math.cos(th) + ax_u * math.sin(th)) * math.sin(ph)

    def covered(th, ph):
        return sdf(np.array([tuple(c + dirs(th, ph) * r)]))[0] < 0

    def opening(th):
        prev, top = 0.0, math.pi * 0.62
        for j in range(1, 61):
            ph = top * j / 60
            if covered(th, ph):
                lo, hi = prev, ph
                break
            prev = ph
        else:
            return None
        for _ in range(12):
            mid = (lo + hi) * 0.5
            if covered(th, mid):
                hi = mid
            else:
                lo = mid
        return lo
    lid_rows = []
    n_lid = 17
    for j in range(n_lid):
        t = j / (n_lid - 1)                 # 0 canto interno -> 1 canto externo
        th = math.pi * (1.0 - t) if side > 0 else math.pi * t
        ph = opening(th)
        if ph is None:
            continue
        nrm = dirs(th, ph)
        p = c + nrm * (r + 0.0004)
        inward = (c + dirs(th, max(0.0, ph - 0.8)) * r) - p
        inward = (inward - nrm * inward.dot(nrm)).normalized()
        wing = max(0.0, (t - 0.70) / 0.30)
        thick = 0.0011 + 0.0010 * math.sin(math.pi * t) + 0.0016 * wing
        a = ctx.vert(p + nrm * 0.0006 - inward * 0.0009)
        b = ctx.vert(p + nrm * 0.0008 + inward * thick)
        lid_rows.append((a, b, nrm))
    for (a0, b0, n0), (a1, b1, n1) in zip(lid_rows, lid_rows[1:]):
        ctx.face((a0, a1, b1, b0), mi["Mat_Lash"], (n0 + n1).normalized())


def _surface_point(sdf, x, z, y_from=-0.20):
    """Ponto da pele visto de frente em (x, z)."""
    ys = np.arange(y_from, 0.05, 0.0006)
    pts = np.stack([np.full_like(ys, x), ys, np.full_like(ys, z)], axis=1)
    vals = sdf(pts)
    i = int(np.argmax(vals < 0))
    if i == 0:
        return None
    y0, y1, v0, v1 = ys[i - 1], ys[i], vals[i - 1], vals[i]
    y = y0 + (y1 - y0) * v0 / (v0 - v1)
    p = Vector((x, y, z))
    e = 0.0004
    g = Vector((sdf(np.array([(x + e, y, z)]))[0] - sdf(np.array([(x - e, y, z)]))[0],
                sdf(np.array([(x, y + e, z)]))[0] - sdf(np.array([(x, y - e, z)]))[0],
                sdf(np.array([(x, y, z + e)]))[0] - sdf(np.array([(x, y, z - e)]))[0]))
    return p, g.normalized()


BROW = {"x0": 0.014, "x1": 0.060, "z": 1.7015, "arch": 0.0030, "tail_drop": 0.0030,
        "th_in": 0.0064, "th_out": 0.0030, "height": 0.0022}


def _brow(ctx, sdf, side, mi, spec=BROW):
    rows = []
    n = 12
    for i in range(n + 1):
        t = i / n
        x = side * (spec["x0"] + (spec["x1"] - spec["x0"]) * t)
        zc = spec["z"] + spec["arch"] * math.sin(math.pi * min(1.0, t * 1.25)) \
            - spec["tail_drop"] * max(0.0, t - 0.6) / 0.4
        th = spec["th_in"] + (spec["th_out"] - spec["th_in"]) * t ** 0.8
        if t < 0.08:
            th *= 0.7
        top = _surface_point(sdf, x, zc + th * 0.5)
        bot = _surface_point(sdf, x, zc - th * 0.5)
        if top is None or bot is None:
            continue
        h = spec["height"] * (1.0 - 0.5 * t)
        (pt, nt), (pb, nb) = top, bot
        rows.append([ctx.vert(pt - nt * 0.0005), ctx.vert(pt + nt * h),
                     ctx.vert(pb + nb * h), ctx.vert(pb - nb * 0.0005), (nt + nb).normalized()])
    for r0, r1 in zip(rows, rows[1:]):
        n_out = r0[4]
        up = Vector((0, 0, 1))
        ctx.face((r0[0], r1[0], r1[1], r0[1]), mi["Mat_Brow"], (n_out + up).normalized())
        ctx.face((r0[1], r1[1], r1[2], r0[2]), mi["Mat_Brow"], n_out)
        ctx.face((r0[2], r1[2], r1[3], r0[3]), mi["Mat_Brow"], (n_out - up).normalized())
    for r, sgn in ((rows[0], -1), (rows[-1], 1)):
        ctx.face((r[0], r[1], r[2], r[3]), mi["Mat_Brow"], Vector((sgn * side, 0, 0)))


def _mouth_line(ctx, sdf, mi, half=0.0195, z=MOUTH_Z):
    rows = []
    n = 14
    for i in range(n + 1):
        t = -1.0 + 2.0 * i / n
        x = t * half
        zc = z - 0.0010 * t * t
        th = 0.0011 * (1.0 - 0.55 * t * t)
        a = _surface_point(sdf, x, zc + th * 0.5)
        b = _surface_point(sdf, x, zc - th * 0.5)
        if a is None or b is None:
            continue
        rows.append((ctx.vert(a[0] + a[1] * 0.0003), ctx.vert(b[0] + b[1] * 0.0003), a[1]))
    for (a0, b0, n0), (a1, b1, _n1) in zip(rows, rows[1:]):
        ctx.face((a0, a1, b1, b0), mi["Mat_Mouth"], n0)


EAR = {"z": 1.652, "y": 0.018, "a": 0.0150, "b": 0.0270, "flare": 0.011, "turn": 0.42,
       "tilt": 0.22}


def _ear(ctx, sdf, side, mi, spec=EAR):
    """Orelha esculpida: concha com borda (hélice), lóbulo e verso, presa à lateral da cabeça."""
    root = Vector(project(np.array([[side * 0.20, spec["y"], spec["z"]]]), sdf)[0])
    root -= Vector((side * 0.0015, 0, 0))
    n = Vector((side * math.cos(spec["turn"]), -math.sin(spec["turn"]) * 0.35, 0)).normalized()
    v = Vector((0, math.sin(spec["tilt"]), math.cos(spec["tilt"]))).normalized()
    u = n.cross(v).normalized()
    if u.y > 0:
        u = -u                                     # u aponta para o rosto
    v = u.cross(n).normalized() * (1 if u.cross(n).z > 0 else -1)
    a, b = spec["a"], spec["b"]
    rings, segs = 7, 28

    def front(rho, th):
        uu, vv = math.cos(th) * rho, math.sin(th) * rho
        back = max(0.0, min(1.0, (0.55 - uu) / 1.5))
        h = 0.0022 + spec["flare"] * back
        lobe = max(0.0, -vv - 0.45) / 0.55            # 0..1 na parte de baixo
        rim = 0.0032 * math.exp(-((rho - 0.84) / 0.11) ** 2) * (1.0 - 0.7 * lobe) \
            * (0.35 if uu > 0.55 and vv > -0.2 else 1.0)
        concha = -0.0034 * math.exp(-((uu + 0.05) ** 2 + (vv + 0.12) ** 2) / 0.16)
        anti = 0.0012 * math.exp(-((rho - 0.55) / 0.10) ** 2) * (1.0 if uu < 0.2 else 0.3)
        k = 1.0 - 0.25 * lobe
        return root + u * (uu * a * k) + v * (vv * b) + n * (h + rim + concha + anti)

    def backp(rho, th):
        uu, vv = math.cos(th) * rho, math.sin(th) * rho
        back = max(0.0, min(1.0, (0.55 - uu) / 1.5))
        lobe = max(0.0, -vv - 0.45) / 0.55
        k = 1.0 - 0.25 * lobe
        return root + u * (uu * a * k * 0.97) + v * (vv * b * 0.97) \
            + n * (spec["flare"] * back * 0.55 - 0.0030)
    th_list = [math.tau * k / segs for k in range(segs)]
    rhos = [(i / rings) for i in range(1, rings + 1)]
    fc = ctx.vert(front(0.0, 0.0), 0.5)
    bc = ctx.vert(backp(0.0, 0.0), 0.5)
    F = [[ctx.vert(front(r, t), 0.5) for t in th_list] for r in rhos[:-1]]
    rim_ring = [ctx.vert(front(1.0, t) * 0.5 + backp(1.0, t) * 0.5, 0.5) for t in th_list]
    F.append(rim_ring)
    B = [[ctx.vert(backp(r, t), 0.5) for t in th_list] for r in rhos[:-1]]
    B.append(rim_ring)
    skin = 0
    for center, rows, nd in ((fc, F, n), (bc, B, -n)):
        for k in range(segs):
            ctx.face((center, rows[0][k], rows[0][(k + 1) % segs]), skin, nd)
        for i in range(len(rows) - 1):
            for k in range(segs):
                q = (rows[i][k], rows[i][(k + 1) % segs], rows[i + 1][(k + 1) % segs],
                     rows[i + 1][k])
                ctx.face(q, skin, nd)


def thin_face_outline(bm, body, weight=0.30):
    og = body.vertex_groups.get("outline_width")
    if og is None:
        return
    deform = bm.verts.layers.deform.active
    def ss(x, a, b):
        t = max(0.0, min(1.0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    for v in bm.verts:
        p = v.co
        if p.z < 1.55:
            continue
        # 1 dentro do rosto, 0 fora, com transição larga (sem degrau no contorno)
        k = (1 - ss(abs(p.x), 0.045, 0.085)) * (1 - ss(p.y, -0.07, -0.02)) \
            * ss(p.z, 1.565, 1.59) * (1 - ss(p.z, 1.715, 1.74))
        if k > 0:
            cur = v[deform].get(og.index, 1.0)
            v[deform][og.index] = cur + (weight - cur) * k


# --------------------------------------------------------------------------------------
# normais de sombreamento do rosto (cel shading limpo)
# --------------------------------------------------------------------------------------
SHADE_FORMS = [
    ("u", ("ell", (0.0, 0.018, 1.712), (0.091, 0.104, 0.088)), 0.0, False),
    ("u", ("ell", (0.0, -0.012, 1.650), (0.088, 0.084, 0.066)), 0.045, False),
    ("u", ("ell", (0.0, -0.058, 1.612), (0.040, 0.036, 0.032)), 0.045, False),
    ("u", ("ell", (0.0, -0.074, 1.588), (0.030, 0.024, 0.022)), 0.035, False),
    ("u", ("cone", (0.0, 0.014, 1.440), (0.0, 0.012, 1.596), 0.066, 0.060), 0.030, False),
]


def face_shading_normals(body, sdf_detail):
    """Normais customizadas: no rosto, a sombra segue a forma grande da cabeça.

    Mistura a normal real com a normal de uma cabeça simplificada (sem nariz, maçãs, lábios,
    órbitas). Peso alto nas bochechas e testa; menor no nariz e nos lábios, que ainda
    precisam ler volume. Técnica comum em cel shading de rostos estilizados.
    """
    shade = head_sdf({"skull": SHADE_FORMS})
    me = body.data
    co = np.array([tuple(v.co) for v in me.vertices])
    e = 0.0006
    def grad(f, p):
        g = np.zeros_like(p)
        for k in range(3):
            d = np.zeros(3)
            d[k] = e
            g[:, k] = f(p + d) - f(p - d)
        n = np.linalg.norm(g, axis=1, keepdims=True)
        return g / np.maximum(n, 1e-9)
    names = [m.name for m in me.materials]
    skin_v = np.zeros(len(co), bool)
    for poly in me.polygons:
        if poly.material_index == 0:
            skin_v[list(poly.vertices)] = True
    x, y, z = co[:, 0], co[:, 1], co[:, 2]
    def ss(v, a, b):
        t = np.clip((v - a) / (b - a), 0, 1)
        return t * t * (3 - 2 * t)
    w = ss(z, 1.56, 1.585) * (1 - ss(z, 1.74, 1.77)) * (1 - ss(y, -0.02, 0.03)) * skin_v
    w *= 1 - ss(np.abs(x), 0.085, 0.10)          # não mexe nas orelhas/laterais
    nose = np.exp(-((x / 0.014) ** 2 + ((z - 1.655) / 0.030) ** 2)) * (y < -0.085)
    lips = np.exp(-((x / 0.022) ** 2 + ((z - 1.605) / 0.010) ** 2)) * (y < -0.08)
    w *= 0.85 * (1 - 0.65 * nose) * (1 - 0.5 * lips)
    sel = w > 0.01
    g_true = grad(sdf_detail, co[sel])
    g_shade = grad(shade, co[sel])
    me_normals = np.array([tuple(v.normal) for v in me.vertices])
    n = me_normals.copy()
    blend = g_true * (1 - w[sel, None]) + g_shade * w[sel, None]
    n[sel] = blend / np.maximum(np.linalg.norm(blend, axis=1, keepdims=True), 1e-9)
    me.normals_split_custom_set_from_vertices([tuple(v) for v in n])

"""Peixes e corais modelados no Blender 5.2 para os rios, recifes e Costa das Marés.

    blender -b --factory-startup -P tools/blender/marine_props.py -- [--preview pasta]

Gera em assets/world/marine/:
  - coral_staghorn.glb  : coral galhado (Acropora) com bifurcações orgânicas e pontas claras
  - coral_tube.glb      : colônia de esponjas/corais tubulares ocos com bocas chanfradas
  - coral_table.glb     : coral mesa/prato em camadas onduladas sobre base de rocha
  - coral_fan.glb       : gorgônia / coral-leque com ramos em abanico
  - fish_river.glb      : peixe fusiforme de cardume (truta/lambarí), nariz em -Y (glTF -Z? ver nota)
  - fish_reef.glb       : peixe tropical de recife (borboleta/anjo), corpo alto e nadadeiras longas
  - fish_jumper.glb     : peixe saltador prateado de costa (tainha/cavala), corpo hidrodinâmico

Convenção de orientação (glTF -> Godot):
  - Blender +Y exporta para Godot -Z (frente usada por water_life.gd e coastal_life.gd: cabeça em -Z,
    cauda em +Z, para o shader water_life.gdshader ondular VERTEX.z > 0 e look_at apontar o focinho!).
  - Base dos corais em Z = 0, altura ~0.65 m (compatível com water_life.gd).
  - Cores por vértice em sRGB (Color attribute "Color"), neutro/branco-tonalizado nos corais e peixes
    que recebem tinta por instância no MultiMesh, e já colorido no fish_jumper.
"""
import bpy, bmesh, math, random, sys, pathlib
from mathutils import Vector as V, Matrix

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/world/marine"
TAU = math.tau


def hexc(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def mixc(a, b, t):
    t = max(0.0, min(1.0, t))
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def sm(a, b, x):
    t = max(0.0, min(1.0, (x - a) / max(b - a, 1e-6)))
    return t * t * (3.0 - 2.0 * t)


def spline(pts, n):
    out, last = [], len(pts) - 1
    for i in range(n):
        x = i / max(n - 1, 1) * last
        k = min(int(x), max(last - 1, 0))
        t = x - k
        p = [pts[max(0, min(last, k + j))] for j in (-1, 0, 1, 2)]
        out.append(tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t
                                + (3 * b - a - 3 * c + d) * t ** 3) for a, b, c, d in zip(*p)))
    return out


class Builder:
    def __init__(self):
        self.verts = []
        self.faces = []
        self.cols = []

    def add(self, pts, faces, cols):
        off = len(self.verts)
        self.verts.extend(pts)
        self.cols.extend(cols)
        self.faces.extend(tuple(off + i for i in f) for f in faces)

    def tube(self, path, radii, sides, col_fn, cap_start=True, cap_end=True, open_cup=False):
        n = len(path)
        P, C, F = [], [], []
        prev_u = None
        for i, pt in enumerate(path):
            u = i / max(n - 1, 1)
            p = V(pt)
            a = V(path[max(0, i - 1)])
            b = V(path[min(n - 1, i + 1)])
            t = (b - a)
            t = t.normalized() if t.length > 1e-6 else V((0, 0, 1))
            if prev_u is None:
                ref = V((1, 0, 0)) if abs(t.x) < 0.85 else V((0, 1, 0))
                uvec = (ref - t * ref.dot(t)).normalized()
            else:
                uvec = (prev_u - t * prev_u.dot(t))
                uvec = uvec.normalized() if uvec.length > 1e-6 else V((1, 0, 0))
            vvec = t.cross(uvec).normalized()
            prev_u = uvec
            r = radii[i] if isinstance(radii, (list, tuple)) else radii
            rx, ry = (r[0], r[1]) if isinstance(r, (list, tuple)) else (r, r)
            for k in range(sides):
                ang = TAU * k / sides
                off = uvec * (math.cos(ang) * rx) + vvec * (math.sin(ang) * ry)
                P.append(p + off)
                C.append(col_fn(u, ang, p + off))
        for i in range(n - 1):
            for k in range(sides):
                j = (k + 1) % sides
                F.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
        if cap_start:
            c_idx = len(P)
            P.append(V(path[0]))
            C.append(col_fn(0.0, 0.0, V(path[0])))
            for k in range(sides):
                F.append((c_idx, (k + 1) % sides, k))
        if open_cup:
            # Borda grossa entrando para dentro do tubo (coral tubo oco)
            end_p = V(path[-1])
            prev_p = V(path[-2])
            t = (end_p - prev_p).normalized()
            r_end = radii[-1] if isinstance(radii, (list, tuple)) else radii
            rx, ry = (r_end[0], r_end[1]) if isinstance(r_end, (list, tuple)) else (r_end, r_end)
            rim_off = len(P)
            for k in range(sides):
                ring_p = P[(n - 1) * sides + k]
                inner = end_p + (ring_p - end_p) * 0.62 + t * 0.012
                P.append(inner)
                C.append(mixc(col_fn(1.0, TAU * k / sides, inner), (1.0, 1.0, 1.0), 0.35))
            deep_off = len(P)
            for k in range(sides):
                ring_p = P[rim_off + k]
                deep = ring_p - t * min(0.18, (end_p - V(path[0])).length * 0.42)
                P.append(deep)
                C.append((0.18, 0.14, 0.16))
            for k in range(sides):
                j = (k + 1) % sides
                F.append(((n - 1) * sides + k, (n - 1) * sides + j, rim_off + j, rim_off + k))
                F.append((rim_off + k, rim_off + j, deep_off + j, deep_off + k))
            c_idx = len(P)
            P.append(end_p - t * min(0.20, (end_p - V(path[0])).length * 0.46))
            C.append((0.12, 0.10, 0.12))
            for k in range(sides):
                F.append((deep_off + k, deep_off + (k + 1) % sides, c_idx))
        elif cap_end:
            # Ponta arredondada (domo)
            end_p = V(path[-1])
            prev_p = V(path[-2])
            t = (end_p - prev_p).normalized()
            r_end = radii[-1] if isinstance(radii, (list, tuple)) else radii
            r_avg = (r_end[0] + r_end[1]) * 0.5 if isinstance(r_end, (list, tuple)) else r_end
            c_idx = len(P)
            tip = end_p + t * (r_avg * 0.85)
            P.append(tip)
            C.append(mixc(col_fn(1.0, 0.0, tip), (1.0, 1.0, 1.0), 0.25))
            for k in range(sides):
                F.append(((n - 1) * sides + k, (n - 1) * sides + (k + 1) % sides, c_idx))
        self.add(P, F, C)

    def blob(self, center, shape_fn, col_fn, u_seg=14, v_seg=10):
        P, C, F = [], [], []
        c = V(center)
        P.append(c + shape_fn(V((0, 0, 1))))
        C.append(col_fn(V((0, 0, 1))))
        for j in range(1, v_seg):
            phi = math.pi * j / v_seg
            sp, cp = math.sin(phi), math.cos(phi)
            for i in range(u_seg):
                th = TAU * i / u_seg
                d = V((sp * math.cos(th), sp * math.sin(th), cp))
                P.append(c + shape_fn(d))
                C.append(col_fn(d))
        bot_idx = len(P)
        P.append(c + shape_fn(V((0, 0, -1))))
        C.append(col_fn(V((0, 0, -1))))
        for i in range(u_seg):
            j = (i + 1) % u_seg
            F.append((0, 1 + i, 1 + j))
            F.append((bot_idx, 1 + (v_seg - 2) * u_seg + j, 1 + (v_seg - 2) * u_seg + i))
        for j in range(v_seg - 2):
            for i in range(u_seg):
                n = (i + 1) % u_seg
                a = 1 + j * u_seg + i
                b = 1 + j * u_seg + n
                F.append((a, a + u_seg, b + u_seg, b))
        self.add(P, F, C)

    def fin(self, profile_pts, thickness_fn, col_fn):
        """Nadadeira volumosa em forma de aerofólio a partir de contorno 2D em (y, z) ou 3D (x, y, z).
        profile_pts: lista de (base_p, tip_p, thick) ao longo da corda da nadadeira."""
        # Cria uma malha fechada fina entre raiz e ponta, com espessura no meio
        n = len(profile_pts)
        P, C, F = [], [], []
        # 3 faixas transversais: raiz (0), meio (1), borda livre (2) — dois lados (+norm, -norm)
        for i, (bp, tp, side_n) in enumerate(profile_pts):
            u = i / max(n - 1, 1)
            th = thickness_fn(u)
            mid = bp.lerp(tp, 0.45)
            pts_row = [bp, mid + side_n * th, tp, mid - side_n * th]
            for k, pt in enumerate(pts_row):
                P.append(pt)
                C.append(col_fn(u, 0.0 if k == 0 else (1.0 if k == 2 else 0.5), pt))
        for i in range(n - 1):
            for k in range(4):
                kn = (k + 1) % 4
                F.append((i * 4 + k, i * 4 + kn, (i + 1) * 4 + kn, (i + 1) * 4 + k))
        # Fecha as pontas (borda de ataque e fuga)
        F.append((0, 3, 2, 1))
        b = (n - 1) * 4
        F.append((b, b + 1, b + 2, b + 3))
        self.add(P, F, C)

    def build_object(self, name, smooth=True):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v) for v in self.verts], [], self.faces)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        me.polygons.foreach_set("use_smooth", [smooth] * len(me.polygons))
        col_attr = me.color_attributes.new("Color", "BYTE_COLOR", "POINT")
        for i, c in enumerate(self.cols):
            col_attr.data[i].color = (max(0.0, min(1.0, c[0])),
                                      max(0.0, min(1.0, c[1])),
                                      max(0.0, min(1.0, c[2])), 1.0)
        obj = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(obj)
        mat = bpy.data.materials.new(f"mat_{name}")
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        vc = mat.node_tree.nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "Color"
        mat.node_tree.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.72
        me.materials.append(mat)
        return obj


# ==============================================================================
# 1. CORAIS (cor neutra/luminosa por vértice para aceitar tinta no MultiMesh!)
# ==============================================================================

def build_coral_staghorn():
    """Coral galhado (Acropora): tronco curto e ramos bifurcados em leque com pontas claras."""
    b = Builder()
    rng = random.Random(101)
    # Base calcária
    b.blob((0, 0, 0.04), lambda d: V((d.x * 0.16, d.y * 0.15, d.z * 0.07)),
           lambda d: (0.48, 0.45, 0.44), 10, 6)

    def branch(p0, direction, length, r0, depth):
        steps = 5 if depth == 0 else 4
        pts = [p0]
        cur = p0.copy()
        d = direction.normalized()
        for s in range(1, steps + 1):
            u = s / steps
            d = (d + V((rng.uniform(-0.22, 0.22), rng.uniform(-0.22, 0.22), 0.18))).normalized()
            cur = cur + d * (length / steps)
            pts.append(cur.copy())
        radii = [r0 * (1.0 - 0.55 * (i / steps)) for i in range(steps + 1)]
        b.tube(pts, radii, 6,
               lambda u, ang, pt, d0=depth: mixc((0.52, 0.48, 0.50), (1.0, 0.98, 0.96), sm(0.0, 0.68, pt.z)),
               cap_start=False, cap_end=True)
        if depth < 1:
            # Bifurca em 2 sub-ramos
            fork_pt = pts[-2]
            side = d.cross(V((0, 0, 1)))
            if side.length < 0.1:
                side = V((1, 0, 0))
            side.normalize()
            for sgn in (-1.0, 1.0):
                sub_d = (d * 0.75 + side * (0.55 * sgn) + V((0, 0, 0.35))).normalized()
                branch(fork_pt, sub_d, length * rng.uniform(0.55, 0.72), r0 * 0.58, depth + 1)

    for i in range(6):
        ang = TAU * i / 6.0 + rng.uniform(-0.18, 0.18)
        tilt = 0.55 if i > 0 else 0.18
        d = V((math.cos(ang) * tilt, math.sin(ang) * tilt, 1.0)).normalized()
        p0 = V((math.cos(ang) * 0.04, math.sin(ang) * 0.04, 0.02))
        branch(p0, d, rng.uniform(0.32, 0.44), rng.uniform(0.052, 0.068), 0)
    return b.build_object("coral_staghorn", smooth=True)


def build_coral_tube():
    """Coral tubular / esponja-órgão: feixe de tubos orgânicos curvos, estriados e ocos no topo."""
    b = Builder()
    rng = random.Random(202)
    b.blob((0, 0, 0.04), lambda d: V((d.x * 0.22, d.y * 0.20, d.z * 0.08)),
           lambda d: (0.42, 0.40, 0.42), 10, 6)
    specs = [
        (0.00, 0.00, 0.62, 0.072, 0.00, 0.00),
        (0.11, 0.04, 0.50, 0.064, 0.12, 0.04),
        (-0.10, 0.06, 0.46, 0.060, -0.11, 0.07),
        (0.03, -0.11, 0.42, 0.056, 0.05, -0.12),
        (-0.08, -0.09, 0.35, 0.052, -0.10, -0.10),
        (0.13, -0.07, 0.31, 0.048, 0.14, -0.07),
        (-0.02, 0.13, 0.38, 0.050, -0.02, 0.13),
    ]
    for ox, oy, h, r, lx, ly in specs:
        pts = spline([
            (ox * 0.5, oy * 0.5, 0.0),
            (ox * 0.9 + lx * 0.25, oy * 0.9 + ly * 0.25, h * 0.42),
            (ox + lx * 0.72, oy + ly * 0.72, h * 0.78),
            (ox + lx, oy + ly, h),
        ], 7)
        radii = [r * (0.78 + 0.24 * math.sin(math.pi * (i / 6.0)) + 0.06 * math.sin(i * 2.5)) for i in range(7)]
        b.tube(pts, radii, 8,
               lambda u, ang, pt: mixc((0.46, 0.42, 0.45), (0.98, 0.96, 0.95), sm(0.0, 0.85, u))
                                  * 1.0 if False else mixc((0.46, 0.42, 0.45), (1.0, 0.97, 0.94),
                                  sm(0.0, 0.92, u) * (0.92 + 0.08 * math.sin(ang * 4.0))),
               cap_start=False, cap_end=False, open_cup=True)
    return b.build_object("coral_tube", smooth=True)


def build_coral_table():
    """Coral mesa / prato em 3 andares ondulados + domo estriado de coral cérebro na base."""
    b = Builder()
    # Pedestal central
    b.tube([(0, 0, 0.0), (0.01, -0.01, 0.16), (0.02, 0.0, 0.34)], [0.14, 0.09, 0.07], 8,
           lambda u, ang, pt: mixc((0.45, 0.42, 0.42), (0.72, 0.68, 0.68), u), cap_start=False, cap_end=False)
    # 3 pratos ondulados em alturas diferentes
    tiers = [
        (V((-0.11, 0.06, 0.18)), 0.24, 0.065, 5, 0.0),
        (V((0.09, -0.08, 0.30)), 0.29, 0.070, 6, 1.1),
        (V((0.0, 0.02, 0.44)), 0.33, 0.075, 7, 2.3),
    ]
    for center, rad, thick, lobes, ph in tiers:
        def dish(d, rad=rad, thick=thick, lobes=lobes, ph=ph):
            ang = math.atan2(d.y, d.x)
            r_xy = math.hypot(d.x, d.y)
            ruffle = 1.0 + 0.08 * math.sin(ang * lobes + ph) * sm(0.25, 1.0, r_xy)
            cup = 0.060 * (r_xy ** 1.7) + 0.018 * math.sin(ang * lobes + ph) * r_xy
            z = d.z * thick * (1.0 - 0.45 * r_xy) + cup
            return V((d.x * rad * ruffle, d.y * rad * ruffle, z))
        b.blob(center, dish,
               lambda d: mixc((0.50, 0.46, 0.48), (1.0, 0.99, 0.95),
                              sm(-0.2, 0.85, math.hypot(d.x, d.y)) * (0.78 + 0.22 * max(0.0, d.z))),
               28, 10)
    # Pequeno domo coral-cérebro ao lado da base (ranhuras suaves sem pinça no polo)
    b.blob((0.18, 0.14, 0.09),
           lambda d: V((d.x * 0.14, d.y * 0.14, d.z * 0.105)) * (1.0 + 0.055 * math.sin(d.x * 14.0 + d.z * 8.0) * math.cos(d.y * 14.0)),
           lambda d: mixc((0.56, 0.50, 0.52), (0.98, 0.96, 0.93), 0.5 + 0.5 * math.sin(d.x * 14.0 + d.z * 8.0) * math.cos(d.y * 14.0)),
           18, 12)
    return b.build_object("coral_table", smooth=True)


def build_coral_fan():
    """Gorgônia / coral-leque: haste curva que abre em frondes delicadas no mesmo plano."""
    b = Builder()
    b.blob((0, 0, 0.03), lambda d: V((d.x * 0.11, d.y * 0.11, d.z * 0.05)),
           lambda d: (0.45, 0.42, 0.45), 8, 5)
    # Leque principal + 2 leques menores em ângulo para volume 3D visto de cima
    for yaw, scale, zoff in ((0.0, 1.0, 0.0), (0.95, 0.72, 0.02), (-0.85, 0.68, 0.01)):
        rot = Matrix.Rotation(yaw, 3, "Z")
        for i in range(7):
            s = (i / 6.0) * 2.0 - 1.0
            h = (0.64 - 0.18 * abs(s)) * scale
            span = 0.34 * s * scale
            bow = 0.06 * (1.0 - abs(s)) * scale
            pts = spline([
                rot @ V((0.0, 0.0, 0.02 + zoff)),
                rot @ V((span * 0.32, bow * 0.5, h * 0.36)),
                rot @ V((span * 0.74, bow, h * 0.72)),
                rot @ V((span, bow * 0.6, h)),
            ], 6)
            radii = [0.026 * scale * (1.0 - 0.55 * (k / 5.0)) for k in range(6)]
            b.tube(pts, radii, 5,
                   lambda u, ang, pt: mixc((0.50, 0.44, 0.48), (1.0, 0.96, 0.94), sm(0.0, 0.95, u)),
                   cap_start=False, cap_end=True)
            # Pequenos brotos laterais em cada fronde
            if abs(s) < 0.85:
                p_mid = V(pts[3])
                twig_tip = p_mid + rot @ V((math.copysign(0.09, s if s != 0 else 1.0) * scale, 0.0, 0.11 * scale))
                b.tube([p_mid, p_mid.lerp(twig_tip, 0.5), twig_tip], [0.015 * scale, 0.012 * scale, 0.007 * scale], 4,
                       lambda u, ang, pt: mixc((0.78, 0.74, 0.76), (1.0, 0.98, 0.96), u), cap_start=False, cap_end=True)
    return b.build_object("coral_fan", smooth=True)


# ==============================================================================
# 2. PEIXES ESCULPIDOS (frente = +Y no Blender -> -Z no Godot; cauda = -Y -> +Z)
# ==============================================================================

def _build_fish(name, slices, dorsal_pts, anal_pts, tail_upper, tail_lower, pec_pts,
                eye_pos, eye_r, color_fn, fin_color_fn):
    """Construtor genérico de peixe hidrodinâmico com olhos esculpidos, guelras e nadadeiras 3D.
    slices: lista de (y_blender, half_w_x, top_z, bot_z) indo do nariz (+Y) para a cauda (-Y)."""
    b = Builder()
    rows = spline(slices, 16)
    S = 14
    P, C, F = [], [], []
    n = len(rows)
    for i, (y, rx, tz, bz) in enumerate(rows):
        u = i / (n - 1)   # 0 = nariz, 1 = pedúnculo
        for k in range(S):
            ang = TAU * k / S
            ca, sa = math.cos(ang), math.sin(ang)
            # Perfil ligeiramente mais gordo no dorso e afilado na quilha ventral
            z = sa * (tz if sa >= 0.0 else -bz)
            x = ca * rx * (1.0 - 0.12 * abs(sa))
            p = V((x, y, z))
            P.append(p)
            C.append(color_fn(u, ang, p))
    for i in range(n - 1):
        for k in range(S):
            kn = (k + 1) % S
            F.append((i * S + k, i * S + kn, (i + 1) * S + kn, (i + 1) * S + k))
    # Fecha nariz
    nose_idx = len(P)
    nose_p = V((0.0, rows[0][0] + 0.025, 0.0))
    P.append(nose_p); C.append(color_fn(0.0, 0.0, nose_p))
    for k in range(S):
        F.append((nose_idx, (k + 1) % S, k))
    # Fecha pedúnculo
    tail_idx = len(P)
    tail_p = V((0.0, rows[-1][0] - 0.015, 0.0))
    P.append(tail_p); C.append(color_fn(1.0, 0.0, tail_p))
    for k in range(S):
        F.append(((n - 1) * S + k, (n - 1) * S + (k + 1) % S, tail_idx))
    b.add(P, F, C)

    # Nadadeira dorsal
    b.fin([(V((0, by, bz)), V((0, ty, tz)), V((1, 0, 0))) for by, bz, ty, tz in dorsal_pts],
          lambda u: 0.012 * (1.0 - 0.5 * u),
          lambda u, v, pt: fin_color_fn("dorsal", u, v, pt))
    # Nadadeira anal
    if anal_pts:
        b.fin([(V((0, by, bz)), V((0, ty, tz)), V((1, 0, 0))) for by, bz, ty, tz in anal_pts],
              lambda u: 0.010 * (1.0 - 0.5 * u),
              lambda u, v, pt: fin_color_fn("anal", u, v, pt))
    # Cauda bifurcada (lóbulo superior e inferior com volume central)
    for lobe in (tail_upper, tail_lower):
        b.fin([(V((0, by, bz)), V((0, ty, tz)), V((1, 0, 0))) for by, bz, ty, tz in lobe],
              lambda u: 0.011 * (1.0 - 0.55 * u),
              lambda u, v, pt: fin_color_fn("tail", u, v, pt))
    # Nadadeiras peitorais (esquerda e direita)
    for sx in (-1.0, 1.0):
        pts3 = []
        for bx, by, bz, tx, ty, tz in pec_pts:
            bp = V((sx * bx, by, bz))
            tp = V((sx * tx, ty, tz))
            pts3.append((bp, tp, V((0, 0, 1))))
        b.fin(pts3, lambda u: 0.008 * (1.0 - 0.5 * u),
              lambda u, v, pt: fin_color_fn("pec", u, v, pt))
    # Olhos (anel claro + pupila escura brilhante)
    ex, ey, ez = eye_pos
    for sx in (-1.0, 1.0):
        c = V((sx * ex, ey, ez))
        b.blob(c, lambda d, r=eye_r: V((d.x * r * 0.55, d.y * r, d.z * r)),
               lambda d, sx=sx: (0.07, 0.08, 0.11) if d.x * sx > 0.35 else (0.95, 0.97, 1.0), 10, 8)
    return b.build_object(name, smooth=True)


def build_fish_river():
    """Peixe de rio / cardume (truta/dourado estilizado): corpo alongado, dorso marcante, cauda bifurcada.
    Comprimento total ~0.95 m (escala no jogo ~0.55)."""
    slices = [
        (0.42, 0.025, 0.030, -0.026),
        (0.32, 0.078, 0.088, -0.074),
        (0.16, 0.118, 0.132, -0.112),
        (-0.02, 0.112, 0.128, -0.108),
        (-0.20, 0.074, 0.086, -0.074),
        (-0.34, 0.032, 0.044, -0.040),
    ]
    dorsal = [
        (0.10, 0.115, 0.04, 0.24),
        (0.00, 0.115, -0.08, 0.23),
        (-0.10, 0.100, -0.19, 0.18),
        (-0.18, 0.078, -0.24, 0.12),
    ]
    anal = [
        (-0.14, -0.078, -0.18, -0.155),
        (-0.24, -0.056, -0.29, -0.135),
    ]
    tail_u = [
        (-0.27, 0.022, -0.56, 0.18),
        (-0.30, 0.008, -0.50, 0.075),
        (-0.32, 0.000, -0.45, 0.00),
    ]
    tail_l = [
        (-0.32, 0.000, -0.45, 0.00),
        (-0.30, -0.008, -0.50, -0.075),
        (-0.27, -0.022, -0.56, -0.18),
    ]
    pec = [
        (0.09, 0.14, -0.04, 0.26, -0.02, -0.11),
        (0.08, 0.08, -0.05, 0.22, -0.08, -0.12),
        (0.07, 0.02, -0.06, 0.14, -0.10, -0.10),
    ]

    def body_col(u, ang, p):
        top = sm(-0.25, 0.65, math.sin(ang))
        # Tons neutros de alta nitidez (multiplicados pela cor da instância no MultiMesh!)
        base = mixc((0.96, 0.97, 0.99), (0.72, 0.74, 0.78), top)
        # Faixa lateral sutil e opérculo
        stripe = math.exp(-((p.z - 0.01) / 0.04) ** 2) * 0.16
        gill = math.exp(-((u - 0.24) / 0.03) ** 2) * 0.18
        return tuple(max(0.15, min(1.0, c + stripe - gill)) for c in base)

    def fin_col(kind, u, v, p):
        return mixc((0.68, 0.70, 0.74), (0.98, 0.98, 1.0), v * 0.75)

    return _build_fish("fish_river", slices, dorsal, anal, tail_u, tail_l, pec,
                       (0.068, 0.29, 0.026), 0.030, body_col, fin_col)


def build_fish_reef():
    """Peixe tropical de recife (peixe-borboleta / acará): corpo alto, listras suaves e nadadeiras elegantes."""
    slices = [
        (0.36, 0.022, 0.032, -0.028),
        (0.24, 0.068, 0.145, -0.120),
        (0.08, 0.095, 0.215, -0.185),
        (-0.08, 0.086, 0.195, -0.170),
        (-0.22, 0.052, 0.110, -0.098),
        (-0.32, 0.024, 0.044, -0.042),
    ]
    dorsal = [
        (0.16, 0.185, 0.06, 0.34),
        (0.02, 0.195, -0.10, 0.35),
        (-0.12, 0.155, -0.26, 0.28),
        (-0.23, 0.085, -0.32, 0.16),
    ]
    anal = [
        (0.02, -0.165, -0.08, -0.31),
        (-0.12, -0.140, -0.25, -0.26),
        (-0.23, -0.075, -0.31, -0.14),
    ]
    tail_u = [
        (-0.26, 0.028, -0.54, 0.19),
        (-0.29, 0.010, -0.49, 0.075),
        (-0.31, 0.000, -0.46, 0.00),
    ]
    tail_l = [
        (-0.31, 0.000, -0.46, 0.00),
        (-0.29, -0.010, -0.49, -0.075),
        (-0.26, -0.028, -0.54, -0.19),
    ]
    pec = [
        (0.075, 0.12, -0.03, 0.24, -0.02, -0.07),
        (0.070, 0.06, -0.05, 0.20, -0.08, -0.10),
        (0.060, 0.00, -0.07, 0.13, -0.10, -0.09),
    ]

    def body_col(u, ang, p):
        top = sm(-0.3, 0.7, math.sin(ang))
        base = mixc((0.98, 0.99, 1.0), (0.78, 0.80, 0.84), top)
        # Duas listras tropicais verticais (valor tonal que brilha com qualquer cor de instância!)
        band1 = math.exp(-((p.y - 0.10) / 0.045) ** 2)
        band2 = math.exp(-((p.y + 0.10) / 0.048) ** 2)
        stripe = max(band1, band2) * 0.34
        return tuple(max(0.22, min(1.0, c * (1.0 - stripe) + 0.12 * stripe)) for c in base)

    def fin_col(kind, u, v, p):
        return mixc((0.72, 0.74, 0.78), (1.0, 1.0, 0.98), v * 0.85)

    return _build_fish("fish_reef", slices, dorsal, anal, tail_u, tail_l, pec,
                       (0.058, 0.22, 0.045), 0.034, body_col, fin_col)


def build_fish_jumper():
    """Peixe saltador prateado (tainha / cavala): azul-aço no dorso, prata reluzente nas laterais."""
    slices = [
        (0.48, 0.022, 0.024, -0.022),
        (0.35, 0.068, 0.076, -0.068),
        (0.16, 0.096, 0.108, -0.095),
        (-0.06, 0.090, 0.102, -0.088),
        (-0.26, 0.054, 0.064, -0.056),
        (-0.40, 0.022, 0.030, -0.028),
    ]
    dorsal = [
        (0.10, 0.095, 0.02, 0.22),
        (-0.02, 0.092, -0.12, 0.19),
        (-0.14, 0.078, -0.22, 0.12),
    ]
    anal = [
        (-0.18, -0.065, -0.24, -0.14),
        (-0.28, -0.045, -0.34, -0.11),
    ]
    tail_u = [
        (-0.34, 0.020, -0.64, 0.21),
        (-0.37, 0.006, -0.54, 0.075),
        (-0.39, 0.000, -0.49, 0.00),
    ]
    tail_l = [
        (-0.39, 0.000, -0.49, 0.00),
        (-0.37, -0.006, -0.54, -0.075),
        (-0.34, -0.020, -0.64, -0.21),
    ]
    pec = [
        (0.075, 0.18, -0.03, 0.27, -0.02, -0.08),
        (0.070, 0.10, -0.04, 0.22, -0.09, -0.09),
        (0.058, 0.04, -0.05, 0.14, -0.11, -0.08),
    ]
    back = hexc("2c648f")
    mid = hexc("78b5d2")
    belly = hexc("eef6fa")
    fin_c = hexc("467fa3")

    def body_col(u, ang, p):
        s = math.sin(ang)
        if s > 0.15:
            return mixc(mid, back, sm(0.15, 0.85, s))
        return mixc(belly, mid, sm(-0.75, 0.15, s))

    def fin_col(kind, u, v, p):
        return mixc(fin_c, hexc("cfe6f2"), v * 0.6)

    return _build_fish("fish_jumper", slices, dorsal, anal, tail_u, tail_l, pec,
                       (0.058, 0.34, 0.022), 0.026, body_col, fin_col)


def export_one(builder_fn, name, preview_dir=None):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    obj = builder_fn()
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    dst = OUT / f"{name}.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(dst), export_format="GLB", use_selection=True,
        export_yup=True, export_vertex_color="ACTIVE", export_materials="EXPORT"
    )
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    print(f"## OK {name}.glb  verts={len(obj.data.vertices)}  tris={tris}  dims={[round(x, 3) for x in obj.dimensions]}")
    if preview_dir:
        sc = bpy.context.scene
        sc.render.engine = "BLENDER_WORKBENCH"
        sc.display.shading.light = "STUDIO"
        sc.display.shading.color_type = "VERTEX"
        sc.display.shading.show_cavity = True
        sc.view_settings.view_transform = "Standard"
        sc.world = bpy.data.worlds.new("w")
        sc.world.color = (0.10, 0.22, 0.30)
        sc.render.resolution_x = sc.render.resolution_y = 480
        cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
        sc.collection.objects.link(cam)
        sc.camera = cam
        cam.data.type = "ORTHO"
        bbox = [obj.matrix_world @ V(c) for c in obj.bound_box]
        lo = V([min(p[i] for p in bbox) for i in range(3)])
        hi = V([max(p[i] for p in bbox) for i in range(3)])
        mid = (lo + hi) * 0.5
        cam.data.ortho_scale = max(hi - lo) * 1.45
        d = V((0.85, 0.55, 0.42)).normalized()
        cam.location = mid + d * 10.0
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = str(pathlib.Path(preview_dir) / f"prop_{name}.png")
        bpy.ops.render.render(write_still=True)


# Os peixes agora saem de marine_fish.py; as versões daqui ficaram só como histórico.
def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    preview_dir = args[args.index("--preview") + 1] if "--preview" in args else None
    if preview_dir:
        pathlib.Path(preview_dir).mkdir(parents=True, exist_ok=True)
    for fn, name in [
        (build_coral_staghorn, "coral_staghorn"),
        (build_coral_tube, "coral_tube"),
        (build_coral_table, "coral_table"),
        (build_coral_fan, "coral_fan"),
    ]:
        export_one(fn, name, preview_dir)


if __name__ == "__main__":
    main()

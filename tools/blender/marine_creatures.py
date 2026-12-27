"""Grandes criaturas marinhas da Costa das Marés: Baleia Jubarte (Hunyuan3D-2.1),
Tubarão e Peixe-Espada — preparo, pintura estilizada, esqueleto e animações baseadas
em vídeos reais e biomecânica marinha.

    blender -b --factory-startup -P tools/blender/marine_creatures.py -- [whale shark swordfish] [--preview pasta]

Convenção de orientação (glTF -> Godot):
  - Blender +Y exporta para Godot -Z (frente usada por look_at() em coastal_life.gd).
  - Blender -Y exporta para Godot +Z (cauda).
  - Blender +Z exporta para Godot +Y (dorso para cima).
  - Origem no centro de massa (meio do corpo em Y, linha central em X/Z).

Fontes:
  - Baleia Jubarte: docs/art/marine/raw/whale_hunyuan.glb (gerada no Hunyuan3D-2.1).
  - Tubarão / Peixe-Espada: se docs/art/marine/raw/<nome>_hunyuan.glb existir, usa a malha
    do Hunyuan3D-2.1 automaticamente; senão, usa malha esculpida de alta definição em Blender
    (com anatomia fiel aos vídeos e concepts em docs/art/marine/concepts/).

Exporta para assets/world/marine/{whale,shark,swordfish}.glb com animações em NLA tracks.
"""
import bpy, bmesh, math, sys, pathlib, tempfile
from mathutils import Vector as V, Matrix, Quaternion
from mathutils.kdtree import KDTree

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
RAW = ROOT / "docs/art/marine/raw"
OUT = ROOT / "assets/world/marine"
FPS = 30
TAU = math.tau


def hexc(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def mixc(a, b, t):
    t = max(0.0, min(1.0, t))
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def sm(a, b, x):
    d = b - a
    if abs(d) < 1e-9:
        return 1.0 if x >= a else 0.0
    t = max(0.0, min(1.0, (x - a) / d))
    return t * t * (3.0 - 2.0 * t)


def rot(x=0.0, y=0.0, z=0.0):
    return Matrix.Rotation(z, 3, "Z") @ Matrix.Rotation(y, 3, "Y") @ Matrix.Rotation(x, 3, "X")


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


# ==============================================================================
# AUXILIARES DE MALHA, PINTURA, ESQUELETO E BAKE
# ==============================================================================

class Sculpt:
    def __init__(self):
        self.verts = []
        self.faces = []
        self.cols = []

    def add(self, pts, faces, cols):
        off = len(self.verts)
        self.verts.extend(pts)
        self.cols.extend(cols)
        self.faces.extend(tuple(off + i for i in f) for f in faces)

    def loft_body(self, slices, segs_len, segs_ring, col_fn, nose_ext=0.04, tail_ext=0.03):
        """slices: lista de (y, rx, tz, bz, keel) do focinho (+Y) até a cauda (-Y)."""
        rows = spline(slices, segs_len)
        P, C, F = [], [], []
        n = len(rows)
        for i, row in enumerate(rows):
            y, rx, tz, bz = row[0], row[1], row[2], row[3]
            keel = row[4] if len(row) > 4 else 0.0
            u = i / (n - 1)
            for k in range(segs_ring):
                ang = TAU * k / segs_ring
                ca, sa = math.cos(ang), math.sin(ang)
                z = sa * (tz if sa >= 0.0 else -bz)
                # Perfil hidrodinâmico (flanco levemente cheio, quilha sutil em cima/baixo)
                x = ca * rx * (1.0 - keel * (sa * sa))
                p = V((x, y, z))
                P.append(p)
                C.append(col_fn(u, ang, p))
        for i in range(n - 1):
            for k in range(segs_ring):
                kn = (k + 1) % segs_ring
                F.append((i * segs_ring + k, i * segs_ring + kn, (i + 1) * segs_ring + kn, (i + 1) * segs_ring + k))
        # Fecha focinho
        ni = len(P)
        np_ = V((0.0, rows[0][0] + nose_ext, (rows[0][2] + rows[0][3]) * 0.25))
        P.append(np_); C.append(col_fn(0.0, 0.0, np_))
        for k in range(segs_ring):
            F.append((ni, (k + 1) % segs_ring, k))
        # Fecha pedúnculo
        ti = len(P)
        tp = V((0.0, rows[-1][0] - tail_ext, (rows[-1][2] + rows[-1][3]) * 0.25))
        P.append(tp); C.append(col_fn(1.0, 0.0, tp))
        for k in range(segs_ring):
            F.append(((n - 1) * segs_ring + k, (n - 1) * segs_ring + (k + 1) % segs_ring, ti))
        self.add(P, F, C)

    def fin(self, strips, thick_fn, col_fn):
        """strips: lista de (base_p, tip_p, side_normal) formando aerofólio com espessura real."""
        # Interpola para ficar bem curvo
        n_in = len(strips)
        dense = []
        steps = max(n_in * 2 - 1, 6)
        b_pts = spline([tuple(s[0]) for s in strips], steps)
        t_pts = spline([tuple(s[1]) for s in strips], steps)
        n_pts = spline([tuple(s[2]) for s in strips], steps)
        for i in range(steps):
            dense.append((V(b_pts[i]), V(t_pts[i]), V(n_pts[i]).normalized()))
        P, C, F = [], [], []
        # 6 pontos por seção de aerofólio (raiz, terço frente +, dois terços +, ponta, dois terços -, terço -)
        for i, (bp, tp, sn) in enumerate(dense):
            u = i / (steps - 1)
            th = thick_fn(u)
            p0 = bp
            p1 = bp.lerp(tp, 0.30) + sn * th
            p2 = bp.lerp(tp, 0.68) + sn * (th * 0.55)
            p3 = tp
            p4 = bp.lerp(tp, 0.68) - sn * (th * 0.55)
            p5 = bp.lerp(tp, 0.30) - sn * th
            for k, pt in enumerate((p0, p1, p2, p3, p4, p5)):
                v = (0.0, 0.30, 0.68, 1.0, 0.68, 0.30)[k]
                side = 1.0 if k in (1, 2) else (-1.0 if k in (4, 5) else 0.0)
                P.append(pt)
                C.append(col_fn(u, v, side, pt))
        for i in range(steps - 1):
            for k in range(6):
                kn = (k + 1) % 6
                F.append((i * 6 + k, i * 6 + kn, (i + 1) * 6 + kn, (i + 1) * 6 + k))
        F.append((0, 5, 4, 3, 2, 1))
        b = (steps - 1) * 6
        F.append((b, b + 1, b + 2, b + 3, b + 4, b + 5))
        self.add(P, F, C)

    def blob(self, center, shape_fn, col_fn, u_seg=14, v_seg=10):
        P, C, F = [], [], []
        c = V(center)
        P.append(c + shape_fn(V((0, 0, 1)))); C.append(col_fn(V((0, 0, 1))))
        for j in range(1, v_seg):
            phi = math.pi * j / v_seg
            sp, cp = math.sin(phi), math.cos(phi)
            for i in range(u_seg):
                th = TAU * i / u_seg
                d = V((sp * math.cos(th), sp * math.sin(th), cp))
                P.append(c + shape_fn(d)); C.append(col_fn(d))
        bot = len(P)
        P.append(c + shape_fn(V((0, 0, -1)))); C.append(col_fn(V((0, 0, -1))))
        for i in range(u_seg):
            j = (i + 1) % u_seg
            F.append((0, 1 + i, 1 + j))
            F.append((bot, 1 + (v_seg - 2) * u_seg + j, 1 + (v_seg - 2) * u_seg + i))
        for j in range(v_seg - 2):
            for i in range(u_seg):
                n = (i + 1) % u_seg
                a = 1 + j * u_seg + i
                b = 1 + j * u_seg + n
                F.append((a, a + u_seg, b + u_seg, b))
        self.add(P, F, C)

    def to_object(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v) for v in self.verts], [], self.faces)
        bm = bmesh.new(); bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me); bm.free()
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        col_attr = me.color_attributes.new("Color", "BYTE_COLOR", "POINT")
        for i, c in enumerate(self.cols):
            col_attr.data[i].color = (max(0.0, min(1.0, c[0])), max(0.0, min(1.0, c[1])), max(0.0, min(1.0, c[2])), 1.0)
        obj = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(obj)
        _attach_vc_material(obj, name)
        return obj


def _attach_vc_material(obj, name):
    obj.data.materials.clear()
    mat = bpy.data.materials.new(f"mat_{name}")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    vc = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Color"
    mat.node_tree.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.58
    obj.data.materials.append(mat)


def import_hunyuan_mesh(path, name, target_len, target_faces, turn_z_deg=-90.0):
    """Importa malha crua do Hunyuan3D-2.1, alinha nariz em +Y, limpa, dizima e centraliza."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    o = next(x for x in bpy.data.objects if x.type == "MESH")
    w = o.matrix_world.copy(); o.parent = None; o.matrix_world.identity()
    o.data.transform(Matrix.Rotation(math.radians(turn_z_deg), 4, "Z") @ w)
    for x in list(bpy.data.objects):
        if x is not o:
            bpy.data.objects.remove(x, do_unlink=True)
    bm = bmesh.new(); bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(o.data); bm.free()
    bpy.context.view_layer.objects.active = o; o.select_set(True)
    cur_tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    if cur_tris > target_faces:
        m = o.modifiers.new("dec", "DECIMATE")
        m.ratio = target_faces / cur_tris
        m.use_symmetry = False
        bpy.ops.object.modifier_apply(modifier="dec")
    co = [v.co for v in o.data.vertices]
    lo = V([min(p[i] for p in co) for i in range(3)])
    hi = V([max(p[i] for p in co) for i in range(3)])
    # Escala pelo comprimento no eixo Y (nariz -> cauda)
    length = max(hi.y - lo.y, 1e-4)
    k = target_len / length
    mid = (lo + hi) * 0.5
    o.data.transform(Matrix.Scale(k, 4) @ Matrix.Translation(-mid))
    for p in o.data.polygons:
        p.use_smooth = True
    o.name = o.data.name = name
    return o


def import_textured(name, target_len, target_faces, size=2048):
    """Malha do Hunyuan reduzida, com a arte projetada na textura e o relevo da escultura cheia."""
    import marine_texture as mt
    high = import_hunyuan_mesh(RAW / f"{name}_hunyuan.glb", "alta", target_len, 10 ** 9)
    low = high.copy(); low.data = high.data.copy()
    low.name = low.data.name = name
    bpy.context.scene.collection.objects.link(low)
    dec = low.modifiers.new("dec", "DECIMATE")
    dec.ratio = target_faces / sum(len(p.vertices) - 2 for p in low.data.polygons)
    bpy.context.view_layer.objects.active = low
    bpy.ops.object.modifier_apply(modifier="dec")
    mt.unwrap(low)
    tmp = pathlib.Path(tempfile.mkdtemp())
    if any(n.type == "TEX_IMAGE" for m in high.data.materials if m and m.use_nodes for n in m.node_tree.nodes):
        # O site do Hunyuan já entrega o bicho pintado: assa a pintura dele na malha leve
        base = mt.bake_color(high, low, tmp / f"{name}_cor.png", f"{name}_cor", size, target_len * 0.01)
    else:
        tex, hit = mt.paint(low, ROOT / f"docs/art/marine/concepts/{name}_rgba.png", size)[:2]
        base = mt.save_image(f"{name}_cor", mt.grow(tex, hit, 10), tmp / f"{name}_cor.png")
    relief = mt.bake_normal(high, low, tmp / f"{name}_relevo.png", size, target_len * 0.01)
    mt.material(low, name, base, relief)
    bpy.data.objects.remove(high)
    return low


def build_armature(obj, bones):
    arm_data = bpy.data.armatures.new(f"{obj.name}_arm")
    arm = bpy.data.objects.new(f"{obj.name}_rig", arm_data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones
    created = {}
    for n, (h, t, par) in bones.items():
        b = eb.new(n)
        b.head, b.tail = V(h), V(t)
        if (b.tail - b.head).length < 0.02:
            b.tail = b.head + V((0, -0.05, 0))
        created[n] = b
    for n, (_, _, par) in bones.items():
        if par:
            created[n].parent = created[par]
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def assign_weights(obj, arm, bones, weight_fn):
    groups = {n: obj.vertex_groups.new(name=n) for n in bones}
    ws = [weight_fn(v.co) for v in obj.data.vertices]
    # 2 passadas de suavização topológica nas emendas
    near = [[] for _ in ws]
    for e in obj.data.edges:
        a, b = e.vertices
        near[a].append(b); near[b].append(a)
    for _ in range(2):
        ws = [{k: ws[i].get(k, 0.0) * 0.5 + sum(ws[j].get(k, 0.0) for j in ns) * 0.5 / len(ns)
               for k in set(ws[i]).union(*[ws[j] for j in ns])} if ns else ws[i] for i, ns in enumerate(near)]
    for i, w in enumerate(ws):
        top = sorted(w.items(), key=lambda kv: -kv[1])[:4]
        tot = sum(v for _, v in top)
        if tot > 1e-6:
            for n, v in top:
                if v > 1e-4:
                    groups[n].add([i], v / tot, "REPLACE")
    obj.parent = arm
    obj.modifiers.new("Armature", "ARMATURE").object = arm


def bake_clips(arm, clip_table, pose_fn, loc_bones):
    bpy.context.scene.render.fps = FPS
    rest = {b.name: b.matrix_local.copy() for b in arm.data.bones}
    parent = {b.name: b.parent.name if b.parent else None for b in arm.data.bones}
    arm.animation_data_create()
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    for name, (pose_name, seconds, _loop) in clip_table.items():
        action = bpy.data.actions.new(name)
        arm.animation_data.action = action
        frames = max(2, round(seconds * FPS))
        last = {}
        for f in range(frames + 1):
            D, P = pose_fn(pose_name, f / frames)
            M = {n: Matrix.Translation(P[n]) @ (D[n] @ rest[n].to_3x3()).to_4x4() for n in rest}
            for pb in arm.pose.bones:
                n, p = pb.name, parent[pb.name]
                local = rest[n].inverted() @ M[n] if p is None else (rest[p].inverted() @ rest[n]).inverted() @ (M[p].inverted() @ M[n])
                q = local.to_quaternion()
                if n in last and q.dot(last[n]) < 0:
                    q.negate()
                last[n] = q
                pb.rotation_quaternion = q
                pb.keyframe_insert("rotation_quaternion", frame=f)
                if n in loc_bones:
                    pb.location = local.to_translation()
                    pb.keyframe_insert("location", frame=f)
        track = arm.animation_data.nla_tracks.new()
        track.name = name
        track.strips.new(name, 0, action).name = name
        arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.matrix_basis.identity()


def render_preview(arm, obj, name, folder, clip_table):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "VERTEX" if obj.data.color_attributes else "TEXTURE"
    sc.display.shading.show_cavity = True
    sc.view_settings.view_transform = "Standard"
    sc.world = bpy.data.worlds.new("w")
    sc.world.color = (0.08, 0.22, 0.34)
    sc.render.resolution_x, sc.render.resolution_y = 640, 440
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    sc.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = max(obj.dimensions) * 1.25
    arm.animation_data.use_nla = False
    act = arm.animation_data.nla_tracks["swim"].strips[0].action
    arm.animation_data.action = act
    arm.animation_data.action_slot = act.slots[0]
    sc.frame_set(0)
    for vname, d in (("iso", V((0.85, 0.55, 0.38))), ("side", V((1.0, 0.0, 0.06))), ("top", V((0.0, 0.0, 1.0)))):
        d = d.normalized()
        cam.location = d * 25.0
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler() if vname != "top" else (0.0, 0.0, 0.0)
        sc.render.filepath = str(pathlib.Path(folder) / f"marine_{name}_{vname}.png")
        bpy.ops.render.render(write_still=True)


# ==============================================================================
# 1. BALEIA JUBARTE (Hunyuan3D-2.1 -> pintura anatômica + rig cetáceo vertical)
# ==============================================================================

class WhaleRig:
    # Cabeça em +Y (~+6.0), cauda em -Y (~-6.0)
    Y = [5.8, 3.6, 1.5, -0.4, -2.2, -4.1, -5.2, -6.1]
    Z = [0.0, 0.05, 0.08, 0.02, -0.10, -0.12, 0.05, 0.22]
    NAMES = ["head", "neck", "chest", "body", "tail1", "tail2", "fluke"]

    def __init__(self, obj):
        co = [v.co for v in obj.data.vertices]
        y_min, y_max = min(p.y for p in co), max(p.y for p in co)
        # Re-escala os cortes Y proporcionalmente ao bounding box real da malha do Hunyuan
        t_pos = [0.02, 0.20, 0.38, 0.54, 0.70, 0.84, 0.92, 0.99]
        self.Y = [y_max - t * (y_max - y_min) for t in t_pos]
        p = [V((0.0, y, z)) for y, z in zip(self.Y, self.Z)]
        b = self.bones = {
            "body": (p[3], p[4], None),
            "chest": (p[3], p[2], "body"),
            "neck": (p[2], p[1], "chest"),
            "head": (p[1], p[0], "neck"),
            "tail1": (p[4], p[5], "body"),
            "tail2": (p[5], p[6], "tail1"),
            "fluke": (p[6], p[7], "tail2"),
        }
        for k, s in (("L", 1.0), ("R", -1.0)):
            b["fin" + k] = (V((1.25 * s, self.Y[2], -0.45)), V((3.65 * s, self.Y[2] - 1.6, -1.25)), "chest")

    def weights(self, c):
        x, y, z = c
        Y = self.Y
        cuts = Y[1:-1]
        w, left = {}, 1.0
        for i, yc in enumerate(cuts):
            # y decresce da cabeça (+Y) para a cauda (-Y)
            s = sm(yc + 0.65, yc - 0.65, y)
            w[self.NAMES[i]] = left * (1.0 - s)
            left *= s
        w[self.NAMES[-1]] = left
        # Peitorais longas: fora da largura do tronco na região do peito
        f = sm(1.20, 1.85, abs(x)) * sm(Y[4], Y[3] + 0.4, y) * sm(Y[1] + 0.4, Y[2] + 0.6, y)
        if f > 0.01:
            k = "finL" if x > 0 else "finR"
            w = {a: v * (1.0 - f) for a, v in w.items()}
            w[k] = f
        return w

    def pose(self, com=(0, 0, 0), pitch=0.0, roll=0.0, yaw=0.0, bend=None, fin=(0.0, 0.0)):
        b, D, P = self.bones, {}, {}
        bend = bend or {}
        base = rot(0, 0, yaw) @ rot(pitch) @ rot(0, roll, 0)
        for n in b:
            if not n.startswith("fin"):
                D[n] = base @ rot(bend.get(n, 0.0))
        P["body"] = b["body"][0] + V(com)
        for n in ("chest", "neck", "head", "tail1", "tail2", "fluke"):
            par = b[n][2]
            P[n] = P[par] + D[par] @ (b[n][0] - b[par][0])
        for k, s in (("L", 1.0), ("R", -1.0)):
            D["fin" + k] = D["chest"] @ rot(fin[1], fin[0] * s, 0.0)
            P["fin" + k] = P["chest"] + D["chest"] @ (b["fin" + k][0] - b["chest"][0])
        return D, P

    def swim(self, t):
        """Propulsão dorso-ventral real de baleia jubarte: onda vertical lenta e poderosa."""
        s = lambda d: math.sin(TAU * (t - d))
        return self.pose(
            com=(0, 0, 0.14 * s(0.10)),
            pitch=0.03 * s(0.28),
            bend={
                "head": 0.03 * s(0.62), "neck": 0.04 * s(0.56), "chest": 0.03 * s(0.45),
                "body": 0.04 * s(0.10),
                "tail1": -0.18 * s(0.18), "tail2": -0.32 * s(0.28), "fluke": -0.44 * s(0.42),
            },
            fin=(0.12 * s(0.22), 0.08 * s(0.35)),
        )

    def dive(self, t):
        """Mergulho profundo com arqueamento do dorso e cauda erguida fora d'água (fluke-up)."""
        arc = math.sin(math.pi * t)
        return self.pose(
            com=(0, 0, 0.22 * arc),
            pitch=-0.12 * arc,
            bend={
                "head": -0.14 * arc, "neck": -0.12 * arc, "chest": -0.08 * arc,
                "body": 0.05 * arc,
                "tail1": 0.24 * arc, "tail2": 0.34 * arc, "fluke": 0.42 * arc,
            },
            fin=(0.24 * arc, -0.15 * arc),
        )

    def breach(self, t):
        """Salto completo (breach) com giro majestoso e abertura das nadadeiras peitorais."""
        arc = math.sin(math.pi * t)
        kick = math.sin(TAU * t * 1.5)
        return self.pose(
            com=(0, 0, 0.20 * arc),
            pitch=0.06 * kick,
            roll=0.55 * arc,
            bend={
                "head": 0.14 * arc, "neck": 0.12 * arc, "chest": 0.10 * arc,
                "body": 0.04 * arc,
                "tail1": -0.22 * arc - 0.14 * kick,
                "tail2": -0.34 * arc - 0.20 * kick,
                "fluke": -0.42 * arc - 0.24 * kick,
            },
            fin=(-0.38 * arc, 0.22 * arc),
        )


def build_whale(preview_dir=None):
    raw_path = RAW / "whale_hunyuan.glb"
    assert raw_path.exists(), f"Falta {raw_path}"
    obj = import_textured("whale", 12.0, 5800)
    rig = WhaleRig(obj)
    arm = build_armature(obj, rig.bones)
    assign_weights(obj, arm, rig.bones, rig.weights)
    clips = {"swim": ("swim", 3.2, True), "dive": ("dive", 3.4, False), "breach": ("breach", 2.8, False)}
    bake_clips(arm, clips, lambda pose, t: getattr(rig, pose)(t), {"body"})
    _export_marine(obj, arm, "whale", preview_dir, clips)


# ==============================================================================
# 2. TUBARÃO (Hunyuan se disponível, ou escultura anatômica de alta definição)
#    Baseado em shark.webm: dorso ardósia, barriga creme, 5 brânquias, peitorais
#    em asa reta e cauda heterocerca assimétrica com onda lateral carangiforme!
# ==============================================================================

def sculpt_shark():
    s = Sculpt()
    back = hexc("466173")
    mid = hexc("6c8899")
    belly = hexc("e8eef2")
    fin_dark = hexc("314857")
    fin_tip = hexc("1e2c36")
    gill_col = hexc("23303a")
    mouth_col = hexc("4f272e")

    # Comprimento ~4.4 m: focinho cônico robusto em +2.15, pedúnculo em -1.45, ponta da cauda em -2.25
    slices = [
        (2.12, 0.10, 0.07, -0.04, 0.04),
        (1.88, 0.24, 0.17, -0.10, 0.05),
        (1.52, 0.36, 0.26, -0.20, 0.07),
        (1.05, 0.45, 0.36, -0.29, 0.08),
        (0.45, 0.48, 0.43, -0.34, 0.08),
        (-0.15, 0.41, 0.39, -0.30, 0.08),
        (-0.75, 0.27, 0.26, -0.20, 0.10),
        (-1.25, 0.14, 0.14, -0.11, 0.12),
        (-1.52, 0.075, 0.085, -0.075, 0.12),
    ]

    def body_col(u, ang, p):
        sa = math.sin(ang)
        # Countershading clássico de tubarão: transição nítida ao longo dos flancos
        c = mixc(mid, back, sm(0.08, 0.78, sa))
        belly_k = sm(0.05, -0.28, sa) * (1.0 - 0.35 * sm(0.72, 0.96, u))
        c = mixc(c, belly, belly_k)
        # 5 fendas branquiais bem visíveis dos dois lados (entre y = 0.82 e 1.24)
        if 0.80 < p.y < 1.24 and -0.16 < p.z < 0.12 and abs(p.x) > 0.32:
            g = math.exp(-((math.sin((p.y - 0.82) * math.pi * 5.0 / 0.42)) / 0.24) ** 2)
            # 5 riscos finos
            stripe = max(math.exp(-((p.y - (0.84 + k * 0.09)) / 0.015) ** 2) for k in range(5))
            c = mixc(c, gill_col, stripe * 0.85 * sm(-0.16, -0.05, p.z) * sm(0.12, 0.03, p.z))
        # Boca escura arqueada embaixo do focinho
        if 1.48 < p.y < 1.88 and p.z < -0.10 and abs(p.x) < 0.22:
            jaw = math.exp(-((p.y - (1.74 - abs(p.x) * 0.95)) / 0.045) ** 2)
            c = mixc(c, mouth_col, jaw * 0.92)
        return c

    s.loft_body(slices, 36, 22, body_col, nose_ext=0.06, tail_ext=0.02)

    # Barbatana dorsal triangular alta e curvada para trás (raiz embutida no dorso)
    dorsal = [
        (V((0, 0.56, 0.30)), V((0, 0.04, 1.08)), V((1, 0, 0))),
        (V((0, 0.34, 0.30)), V((0, -0.06, 1.03)), V((1, 0, 0))),
        (V((0, 0.10, 0.28)), V((0, -0.12, 0.72)), V((1, 0, 0))),
        (V((0, -0.12, 0.25)), V((0, -0.26, 0.42)), V((1, 0, 0))),
    ]
    s.fin(dorsal, lambda u: 0.048 * (1.0 - 0.55 * u),
          lambda u, v, side, pt: mixc(mixc(back, fin_dark, v * 0.7), fin_tip, sm(0.72, 1.0, v)))

    # Segunda dorsal pequena perto da cauda (embutida)
    dorsal2 = [
        (V((0, -0.92, 0.10)), V((0, -1.10, 0.36)), V((1, 0, 0))),
        (V((0, -1.16, 0.08)), V((0, -1.26, 0.22)), V((1, 0, 0))),
    ]
    s.fin(dorsal2, lambda u: 0.022 * (1.0 - 0.5 * u),
          lambda u, v, side, pt: mixc(back, fin_dark, v))

    # Cauda heterocerca assimétrica: lóbulo superior ~1.8x mais comprido que o inferior!
    tail_up = [
        (V((0, -1.28, 0.05)), V((0, -2.26, 0.90)), V((1, 0, 0))),
        (V((0, -1.42, 0.02)), V((0, -2.18, 0.75)), V((1, 0, 0))),
        (V((0, -1.48, -0.01)), V((0, -1.94, 0.28)), V((1, 0, 0))),
        (V((0, -1.50, -0.02)), V((0, -1.82, 0.02)), V((1, 0, 0))),
    ]
    tail_lo = [
        (V((0, -1.50, -0.02)), V((0, -1.82, 0.02)), V((1, 0, 0))),
        (V((0, -1.44, -0.05)), V((0, -1.94, -0.22)), V((1, 0, 0))),
        (V((0, -1.28, -0.06)), V((0, -1.98, -0.52)), V((1, 0, 0))),
    ]
    for lobe in (tail_up, tail_lo):
        s.fin(lobe, lambda u: 0.034 * (1.0 - 0.55 * u),
              lambda u, v, side, pt: mixc(mixc(mid, fin_dark, v * 0.65), fin_tip, sm(0.75, 1.0, v)))

    # Nadadeiras peitorais largas em asa com ligeiro diedro negativo (raiz embutida no torso)
    for sx in (-1.0, 1.0):
        pec = [
            (V((sx * 0.30, 0.74, -0.15)), V((sx * 1.26, 0.06, -0.44)), V((0, 0, 1))),
            (V((sx * 0.32, 0.54, -0.17)), V((sx * 1.20, -0.06, -0.42)), V((0, 0, 1))),
            (V((sx * 0.30, 0.34, -0.18)), V((sx * 0.84, -0.08, -0.34)), V((0, 0, 1))),
            (V((sx * 0.28, 0.16, -0.17)), V((sx * 0.54, -0.02, -0.26)), V((0, 0, 1))),
        ]
        s.fin(pec, lambda u: 0.038 * (1.0 - 0.55 * u),
              lambda u, v, side, pt: mixc(belly if side < 0 else back, fin_tip, sm(0.68, 1.0, v)))
        # Nadadeiras pélvicas (bem encaixadas na barriga)
        pelv = [
            (V((sx * 0.12, -0.46, -0.16)), V((sx * 0.48, -0.76, -0.34)), V((0, 0, 1))),
            (V((sx * 0.10, -0.68, -0.14)), V((sx * 0.36, -0.84, -0.29)), V((0, 0, 1))),
        ]
        s.fin(pelv, lambda u: 0.020 * (1.0 - 0.5 * u),
              lambda u, v, side, pt: belly if side < 0 else mid)

    # Anal pequena (embutida)
    anal = [
        (V((0, -0.96, -0.08)), V((0, -1.14, -0.28)), V((1, 0, 0))),
        (V((0, -1.16, -0.06)), V((0, -1.25, -0.20)), V((1, 0, 0))),
    ]
    s.fin(anal, lambda u: 0.018 * (1.0 - 0.5 * u), lambda u, v, side, pt: mixc(belly, fin_dark, v * 0.7))

    # Olhos negros penetrantes
    for sx in (-1.0, 1.0):
        s.blob((sx * 0.27, 1.66, 0.045), lambda d: V((d.x * 0.046, d.y * 0.062, d.z * 0.062)),
               lambda d, sx=sx: (0.03, 0.04, 0.06) if d.x * sx > 0.05 else (0.18, 0.22, 0.28), 10, 8)
    return s.to_object("shark")


class SharkRig:
    """Natação sub-carangiforme real: tronco dianteiro estável, onda lateral cresce até a cauda heterocerca."""
    Y = [2.15, 1.45, 0.65, 0.0, -0.65, -1.35, -1.78, -2.28]
    NAMES = ["head", "neck", "chest", "body", "tail1", "tail2", "caudal"]

    def __init__(self, obj):
        co = [v.co for v in obj.data.vertices]
        y_min, y_max = min(p.y for p in co), max(p.y for p in co)
        t_pos = [0.02, 0.17, 0.35, 0.50, 0.65, 0.79, 0.88, 0.99]
        self.Y = [y_max - t * (y_max - y_min) for t in t_pos]
        p = [V((0.0, y, 0.0)) for y in self.Y]
        b = self.bones = {
            "body": (p[3], p[4], None),
            "chest": (p[3], p[2], "body"),
            "neck": (p[2], p[1], "chest"),
            "head": (p[1], p[0], "neck"),
            "tail1": (p[4], p[5], "body"),
            "tail2": (p[5], p[6], "tail1"),
            "caudal": (p[6], p[7], "tail2"),
        }
        for k, s in (("L", 1.0), ("R", -1.0)):
            b["fin" + k] = (V((0.36 * s, self.Y[2] - 0.1, -0.20)), V((1.15 * s, self.Y[2] - 0.65, -0.42)), "chest")

    def weights(self, c):
        x, y, z = c
        cuts = self.Y[1:-1]
        w, left = {}, 1.0
        for i, yc in enumerate(cuts):
            s = sm(yc + 0.28, yc - 0.28, y)
            w[self.NAMES[i]] = left * (1.0 - s)
            left *= s
        w[self.NAMES[-1]] = left
        f = sm(0.42, 0.62, abs(x)) * (z < -0.08) * sm(-0.25, 0.10, y) * sm(1.10, 0.75, y)
        if f > 0.01:
            k = "finL" if x > 0 else "finR"
            w = {a: v * (1.0 - f) for a, v in w.items()}
            w[k] = f
        return w

    def wave(self, t, amp):
        """Onda lateral (em torno de Z) com atraso de fase da cabeça para a cauda."""
        s = lambda d: math.sin(TAU * (t - d))
        b, D, P = self.bones, {}, {}
        yaw = {
            "head": -0.045 * amp * s(0.55),
            "neck": -0.030 * amp * s(0.45),
            "chest": -0.020 * amp * s(0.32),
            "body": 0.045 * amp * s(0.10),
            "tail1": 0.16 * amp * s(0.18),
            "tail2": 0.30 * amp * s(0.30),
            "caudal": 0.44 * amp * s(0.44),
        }
        roll = 0.04 * amp * s(0.15)
        for n in b:
            if not n.startswith("fin"):
                D[n] = rot(0.0, roll, yaw[n])
        P["body"] = b["body"][0] + V((0.035 * amp * s(0.08), 0.0, 0.0))
        for n in ("chest", "neck", "head", "tail1", "tail2", "caudal"):
            par = b[n][2]
            P[n] = P[par] + D[par] @ (b[n][0] - b[par][0])
        for k, sgn in (("L", 1.0), ("R", -1.0)):
            # Peitorais rígidas de planador com micro-ajuste de sustentação
            D["fin" + k] = D["chest"] @ rot(0.04 * s(0.25) * sgn, 0.03 * s(0.18), 0.0)
            P["fin" + k] = P["chest"] + D["chest"] @ (b["fin" + k][0] - b["chest"][0])
        return D, P

    def swim(self, t):
        return self.wave(t, 1.0)

    def surge(self, t):
        return self.wave(t, 1.45)


def build_shark(preview_dir=None):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    raw_path = RAW / "shark_hunyuan.glb"
    if raw_path.exists():
        obj = import_textured("shark", 4.4, 6000)
    else:
        obj = sculpt_shark()
    rig = SharkRig(obj)
    arm = build_armature(obj, rig.bones)
    assign_weights(obj, arm, rig.bones, rig.weights)
    clips = {"swim": ("swim", 1.65, True), "surge": ("surge", 0.95, True)}
    bake_clips(arm, clips, lambda pose, t: getattr(rig, pose)(t), {"body"})
    _export_marine(obj, arm, "shark", preview_dir, clips)


# ==============================================================================
# 3. PEIXE-ESPADA (Xiphias gladius)
#    Baseado na biomecânica tuniforme: torpedo cilíndrico, espada achatada longa,
#    barbatana dorsal alta em foice rígida, pedúnculo estreito e cauda lunada!
# ==============================================================================

def sculpt_swordfish():
    s = Sculpt()
    indigo = hexc("1d3b66")
    cobalt = hexc("356496")
    silver = hexc("b6d0e0")
    belly = hexc("eef5fa")
    sword_col = hexc("223045")
    fin_col = hexc("264266")

    # Comprimento total ~3.65 m: ponta da espada em +1.95, cabeça em +0.78, pedúnculo em -1.25, cauda em -1.72
    slices = [
        (1.92, 0.010, 0.008, -0.007, 0.0),   # ponta da espada achatada
        (1.42, 0.032, 0.018, -0.014, 0.0),   # meio da espada
        (0.92, 0.068, 0.044, -0.028, 0.02),  # raiz do rostro
        (0.66, 0.145, 0.135, -0.105, 0.04),  # região dos olhos
        (0.32, 0.215, 0.245, -0.205, 0.06),  # ombro / barbatana dorsal
        (-0.12, 0.205, 0.235, -0.195, 0.06), # meio do torpedo
        (-0.62, 0.145, 0.165, -0.135, 0.08), # afunilamento
        (-1.02, 0.075, 0.082, -0.072, 0.10), # pedúnculo fino com quilha lateral
        (-1.26, 0.048, 0.045, -0.042, 0.05), # encaixe da cauda lunada
    ]

    def body_col(u, ang, p):
        sa = math.sin(ang)
        if p.y > 0.85:
            # Rostro (espada): azul-ardósia escuro no topo, prata embaixo
            return mixc(silver, sword_col, sm(-0.4, 0.3, sa))
        c = mixc(cobalt, indigo, sm(0.20, 0.82, sa))
        c = mixc(silver, c, sm(-0.08, 0.42, sa))
        c = mixc(c, belly, sm(-0.20, -0.78, sa))
        # Listras iridescentes sutis nos flancos (visíveis no concept!)
        if -0.7 < p.y < 0.35 and -0.10 < p.z < 0.18:
            bar = 0.5 + 0.5 * math.sin(p.y * 16.0)
            c = mixc(c, hexc("6da4cc"), bar * 0.16 * sm(-0.1, 0.05, p.z))
        # Mandíbula inferior curta escura
        if 0.62 < p.y < 0.90 and p.z < -0.04:
            c = mixc(c, hexc("2a3444"), 0.45 * sm(-0.04, -0.10, p.z))
        return c

    s.loft_body(slices, 40, 22, body_col, nose_ext=0.05, tail_ext=0.02)

    # Barbatana dorsal alta e rígida em foice (raiz embutida no dorso)
    dorsal = [
        (V((0, 0.40, 0.15)), V((0, 0.06, 0.86)), V((1, 0, 0))),
        (V((0, 0.24, 0.16)), V((0, 0.02, 0.82)), V((1, 0, 0))),
        (V((0, 0.06, 0.15)), V((0, -0.08, 0.52)), V((1, 0, 0))),
        (V((0, -0.14, 0.14)), V((0, -0.26, 0.28)), V((1, 0, 0))),
    ]
    s.fin(dorsal, lambda u: 0.026 * (1.0 - 0.55 * u),
          lambda u, v, side, pt: mixc(cobalt, indigo, v * 0.85))

    # Segunda dorsal pequena perto da cauda
    dorsal2 = [
        (V((0, -0.84, 0.06)), V((0, -0.96, 0.22)), V((1, 0, 0))),
        (V((0, -0.98, 0.05)), V((0, -1.04, 0.14)), V((1, 0, 0))),
    ]
    s.fin(dorsal2, lambda u: 0.014 * (1.0 - 0.5 * u), lambda u, v, side, pt: fin_col)

    # Cauda lunada (crescente alta, fina e potente para propulsão tuniforme!)
    tail_up = [
        (V((0, -1.10, 0.03)), V((0, -1.72, 0.74)), V((1, 0, 0))),
        (V((0, -1.18, 0.01)), V((0, -1.64, 0.56)), V((1, 0, 0))),
        (V((0, -1.24, 0.00)), V((0, -1.46, 0.22)), V((1, 0, 0))),
        (V((0, -1.26, 0.00)), V((0, -1.38, 0.00)), V((1, 0, 0))),
    ]
    tail_lo = [
        (V((0, -1.26, 0.00)), V((0, -1.38, 0.00)), V((1, 0, 0))),
        (V((0, -1.24, 0.00)), V((0, -1.46, -0.22)), V((1, 0, 0))),
        (V((0, -1.18, -0.01)), V((0, -1.64, -0.56)), V((1, 0, 0))),
        (V((0, -1.10, -0.03)), V((0, -1.72, -0.74)), V((1, 0, 0))),
    ]
    for lobe in (tail_up, tail_lo):
        s.fin(lobe, lambda u: 0.022 * (1.0 - 0.55 * u),
              lambda u, v, side, pt: mixc(cobalt, sword_col, sm(0.25, 0.95, v)))

    # Peitorais baixas em foice, varridas para trás (embutidas)
    for sx in (-1.0, 1.0):
        pec = [
            (V((sx * 0.12, 0.26, -0.11)), V((sx * 0.58, -0.24, -0.44)), V((0, 0, 1))),
            (V((sx * 0.12, 0.14, -0.12)), V((sx * 0.50, -0.28, -0.40)), V((0, 0, 1))),
            (V((sx * 0.10, 0.02, -0.12)), V((sx * 0.30, -0.18, -0.28)), V((0, 0, 1))),
        ]
        s.fin(pec, lambda u: 0.018 * (1.0 - 0.5 * u),
              lambda u, v, side, pt: mixc(silver, fin_col, v * 0.85))

    # Nadadeira anal em foice (embutida)
    anal = [
        (V((0, -0.48, -0.09)), V((0, -0.70, -0.38)), V((1, 0, 0))),
        (V((0, -0.66, -0.08)), V((0, -0.78, -0.26)), V((1, 0, 0))),
    ]
    s.fin(anal, lambda u: 0.015 * (1.0 - 0.5 * u), lambda u, v, side, pt: mixc(silver, fin_col, v * 0.7))

    # Olhos grandes e brilhantes (peixes-espada têm olhos grandes para caça em alta velocidade!)
    for sx in (-1.0, 1.0):
        s.blob((sx * 0.135, 0.64, 0.028), lambda d: V((d.x * 0.032, d.y * 0.056, d.z * 0.056)),
               lambda d, sx=sx: (0.04, 0.06, 0.10) if d.x * sx > 0.22 else (0.78, 0.88, 0.96), 12, 8)
    return s.to_object("swordfish")


class SwordfishRig:
    """Locomoção tuniforme real: espada e torso dianteiro rígidos como flecha; cauda lunada vibra rápido!"""
    NAMES = ["bill", "head", "chest", "body", "tail1", "tail2", "caudal"]

    def __init__(self, obj):
        co = [v.co for v in obj.data.vertices]
        y_min, y_max = min(p.y for p in co), max(p.y for p in co)
        t_pos = [0.02, 0.28, 0.42, 0.56, 0.72, 0.84, 0.90, 0.99]
        self.Y = [y_max - t * (y_max - y_min) for t in t_pos]
        p = [V((0.0, y, 0.0)) for y in self.Y]
        b = self.bones = {
            "body": (p[3], p[4], None),
            "chest": (p[3], p[2], "body"),
            "head": (p[2], p[1], "chest"),
            "bill": (p[1], p[0], "head"),
            "tail1": (p[4], p[5], "body"),
            "tail2": (p[5], p[6], "tail1"),
            "caudal": (p[6], p[7], "tail2"),
        }
        for k, s in (("L", 1.0), ("R", -1.0)):
            b["fin" + k] = (V((0.15 * s, self.Y[2] - 0.1, -0.14)), V((0.52 * s, self.Y[2] - 0.5, -0.40)), "chest")

    def weights(self, c):
        x, y, z = c
        cuts = self.Y[1:-1]
        w, left = {}, 1.0
        for i, yc in enumerate(cuts):
            s = sm(yc + 0.18, yc - 0.18, y)
            w[self.NAMES[i]] = left * (1.0 - s)
            left *= s
        w[self.NAMES[-1]] = left
        f = sm(0.22, 0.34, abs(x)) * (z < -0.10) * sm(-0.35, 0.0, y) * sm(0.40, 0.15, y)
        if f > 0.01:
            k = "finL" if x > 0 else "finR"
            w = {a: v * (1.0 - f) for a, v in w.items()}
            w[k] = f
        return w

    def pose_wave(self, t, amp, arch=0.0):
        s = lambda d: math.sin(TAU * (t - d))
        b, D, P = self.bones, {}, {}
        # Tuniforme: cabeça/espada quase imóveis; força concentrada em tail1/tail2/caudal!
        yaw = {
            "bill": -0.012 * amp * s(0.45),
            "head": -0.018 * amp * s(0.40),
            "chest": -0.015 * amp * s(0.30),
            "body": 0.035 * amp * s(0.10),
            "tail1": 0.18 * amp * s(0.16),
            "tail2": 0.36 * amp * s(0.26),
            "caudal": 0.54 * amp * s(0.38),
        }
        pitch = {
            "bill": -0.06 * arch, "head": -0.05 * arch, "chest": -0.04 * arch,
            "body": 0.0, "tail1": 0.08 * arch, "tail2": 0.14 * arch, "caudal": 0.18 * arch,
        }
        for n in b:
            if not n.startswith("fin"):
                D[n] = rot(pitch[n], 0.0, yaw[n])
        P["body"] = b["body"][0] + V((0.015 * amp * s(0.05), 0.0, 0.0))
        for n in ("chest", "head", "bill", "tail1", "tail2", "caudal"):
            par = b[n][2]
            P[n] = P[par] + D[par] @ (b[n][0] - b[par][0])
        for k, sgn in (("L", 1.0), ("R", -1.0)):
            D["fin" + k] = D["chest"] @ rot(0.12 * arch, 0.04 * s(0.2) * sgn, -0.25 * arch * sgn)
            P["fin" + k] = P["chest"] + D["chest"] @ (b["fin" + k][0] - b["chest"][0])
        return D, P

    def swim(self, t):
        return self.pose_wave(t, 1.0, 0.0)

    def leap(self, t):
        return self.pose_wave(t * 2.0, 1.35, math.sin(math.pi * t))


def build_swordfish(preview_dir=None):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    raw_path = RAW / "swordfish_hunyuan.glb"
    if raw_path.exists():
        obj = import_textured("swordfish", 3.65, 6000)
    else:
        obj = sculpt_swordfish()
    rig = SwordfishRig(obj)
    arm = build_armature(obj, rig.bones)
    assign_weights(obj, arm, rig.bones, rig.weights)
    clips = {"swim": ("swim", 1.05, True), "leap": ("leap", 1.0, False)}
    bake_clips(arm, clips, lambda pose, t: getattr(rig, pose)(t), {"body"})
    _export_marine(obj, arm, "swordfish", preview_dir, clips)


def _export_marine(obj, arm, name, preview_dir, clips):
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True); arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    dst = OUT / f"{name}.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(dst), export_format="GLB", use_selection=True,
        export_animation_mode="NLA_TRACKS", export_yup=True,
        export_vertex_color="ACTIVE", export_all_influences=False, export_materials="EXPORT",
    )
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    print(f"## OK {name}.glb  verts={len(obj.data.vertices)}  tris={tris}  dims={[round(x, 2) for x in obj.dimensions]}")
    if preview_dir:
        pathlib.Path(preview_dir).mkdir(parents=True, exist_ok=True)
        render_preview(arm, obj, name, preview_dir, clips)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    preview_dir = args[args.index("--preview") + 1] if "--preview" in args else None
    targets = [a for a in args if a in ("whale", "shark", "swordfish")] or ["whale", "shark", "swordfish"]
    for t in targets:
        {"whale": build_whale, "shark": build_shark, "swordfish": build_swordfish}[t](preview_dir)


if __name__ == "__main__":
    main()

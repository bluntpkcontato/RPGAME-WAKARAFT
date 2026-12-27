"""Encaixa cabelos gerados no Hunyuan3D na cabeça do avatar (corpo Hunyuan) e renderiza 4 vistas.

blender -b -P fit_hair.py -- avatar.glb cru_dir out_dir nome1 nome2 ...

Saida: out_dir/glb/<nome>.glb no espaco cru do avatar (sem escala), material Mat_Hair.
"""
import bpy, bmesh, sys, math, os
import numpy as np
from mathutils import Vector, Matrix, kdtree

argv = sys.argv[sys.argv.index("--") + 1:]
avatar_glb, hair_dir, out_dir = argv[:3]
names = argv[3:]
os.makedirs(out_dir, exist_ok=True)

# ajuste fino por corte: largura relativa ao crânio, folga no topo, deslocamento p/ trás
PARAMS = {
    "curto_baguncado": dict(width=1.22, top=0.10, back=0.03),
    "undercut_topete": dict(width=1.19, top=0.20, back=0.02, trim=0.245),
    "medio_ombro":     dict(width=1.36, top=0.09, back=0.03, yaw=0, nape=True),
    "coque":           dict(width=1.12, top=0.05, back=0.02),
}
TARGET_TRIS = 16000

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def import_glb(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    objs = [o for o in bpy.data.objects if o not in before and o.type == 'MESH']
    for o in objs:
        o.select_set(False)
    if len(objs) > 1:
        bpy.ops.object.select_all(action='DESELECT')
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.join()
    o = objs[0]
    # aplica transformações (remove pais/empties do glTF)
    mw = o.matrix_world.copy()
    o.parent = None
    o.matrix_world = mw
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    o.select_set(False)
    return o


def verts(o):
    n = len(o.data.vertices)
    a = np.empty(n * 3)
    o.data.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def set_verts(o, a):
    o.data.vertices.foreach_set("co", a.reshape(-1))
    o.data.update()


# ---------------- avatar: medidas da cabeça ----------------
body = import_glb(avatar_glb)
body.name = "Avatar_Corpo"
V = verts(body)
zt = V[:, 2].max()
H = zt - V[:, 2].min()
cran = V[(V[:, 2] > zt - 0.075 * H) & (V[:, 2] < zt - 0.02 * H)]
# só o miolo (sem orelhas): faixa central em y
head_cx = np.median(cran[:, 0])
head_cy = (cran[:, 1].min() + cran[:, 1].max()) / 2
head_w = np.percentile(cran[:, 0], 99) - np.percentile(cran[:, 0], 1)
head_d = cran[:, 1].max() - cran[:, 1].min()
print(f"avatar H={H:.3f} topo={zt:.3f} cabeca w={head_w:.3f} d={head_d:.3f} c=({head_cx:.3f},{head_cy:.3f})")


# ---------------- orientação do cabelo ----------------
def rotz(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def best_yaw(P):
    rng = np.random.default_rng(0)
    S = P[rng.choice(len(P), min(4000, len(P)), replace=False)]
    S = S - S.mean(0)
    best = (1e9, 0)
    for deg in range(0, 180, 3):
        R = S @ rotz(math.radians(deg)).T
        kd = kdtree.KDTree(len(R))
        for i, p in enumerate(R):
            kd.insert(p, i)
        kd.balance()
        M = R * np.array([-1, 1, 1])
        d = np.mean([kd.find(p)[2] for p in M[::4]])
        if d < best[0]:
            best = (d, deg)
    deg = best[1]
    # desambigua frente/trás: no miolo central, a frente termina mais alto (rosto aberto)
    R = S @ rotz(math.radians(deg)).T
    w = R[:, 0].max() - R[:, 0].min()
    mid = R[np.abs(R[:, 0]) < 0.2 * w]
    front = mid[mid[:, 1] < 0]
    back = mid[mid[:, 1] > 0]
    f_low = np.percentile(front[:, 2], 3)
    b_low = np.percentile(back[:, 2], 3)
    if f_low < b_low:  # frente desce mais que a nuca → está virado
        deg += 180
    print(f"   yaw={deg} simetria={best[0]:.4f} frente_baixo={f_low:.3f} nuca_baixo={b_low:.3f}")
    return math.radians(deg)


def decimate(o, tris):
    cur = sum(len(p.vertices) - 2 for p in o.data.polygons)
    if cur <= tris:
        return
    m = o.modifiers.new("dec", 'DECIMATE')
    m.ratio = tris / cur
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier=m.name)


hair_mat = bpy.data.materials.new("Mat_Hair")
hair_mat.use_nodes = True
hb = hair_mat.node_tree.nodes["Principled BSDF"]
hb.inputs["Base Color"].default_value = (0.16, 0.09, 0.05, 1)
hb.inputs["Roughness"].default_value = 0.55
skin = bpy.data.materials.new("Mat_Skin")
skin.use_nodes = True
sb = skin.node_tree.nodes["Principled BSDF"]
sb.inputs["Base Color"].default_value = (0.78, 0.6, 0.47, 1)
sb.inputs["Roughness"].default_value = 0.7
body.data.materials.clear()
body.data.materials.append(skin)
for p in body.data.polygons:
    p.use_smooth = True

def add_nape(o):
    """Nuca: copia as mechas de baixo de cada lado e gira para trás da cabeça."""
    from mathutils.bvhtree import BVHTree
    bmb = bmesh.new(); bmb.from_mesh(body.data); bmb.normal_update()
    bvh = BVHTree.FromBMesh(bmb)
    center = Vector((head_cx, head_cy, 0))
    copies = []
    # (lado, giro, encolhe para dentro, desce)
    for side, turn, shrink, drop in ((1, 78, 0.95, 0.0), (-1, 78, 0.93, 0.008), (1, 45, 0.93, 0.012),
                                     (-1, 45, 0.92, 0.014)):
        c = o.copy(); c.data = o.data.copy(); scene.collection.objects.link(c)
        bm = bmesh.new(); bm.from_mesh(c.data)

        def keep(f):
            m = f.calc_center_median()
            al = math.degrees(math.atan2(m.x - head_cx, -(m.y - head_cy)))
            return 55 < al * side < 135 and m.z < zt - 0.10
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if not keep(f)], context='FACES')
        rot = Matrix.Rotation(math.radians(turn * side), 3, 'Z')
        for v in bm.verts:
            q = rot @ (v.co - center)
            v.co = center + Vector((q.x * shrink, q.y * shrink, q.z - drop))
            loc, nor, _i, _d = bvh.find_nearest(v.co)
            if (v.co - loc).dot(nor) < 0.006:      # não atravessa pescoço/costas
                v.co = loc + nor * 0.006
        bm.to_mesh(c.data); bm.free()
        copies.append(c)
    bmb.free()
    bpy.ops.object.select_all(action='DESELECT')
    for c in copies:
        c.select_set(True)
    o.select_set(True); bpy.context.view_layer.objects.active = o
    bpy.ops.object.join()
    decimate(o, TARGET_TRIS + 4000)


hairs = {}
for n in names:
    path = os.path.join(hair_dir, n + ".glb")
    if not os.path.exists(path):
        print("sem", path)
        continue
    print("==", n)
    o = import_glb(path)
    o.name = f"Hair_{n}"
    decimate(o, TARGET_TRIS)
    P = verts(o)
    yw = PARAMS.get(n, {}).get("yaw")
    P = P @ rotz(best_yaw(P) if yw is None else math.radians(yw)).T
    prm = PARAMS.get(n, dict(width=1.2, top=0.08, back=0.03))
    # largura do cabelo medida na faixa do crânio (terço superior, sem mechas longas)
    ztop = P[:, 2].max()
    hz = ztop - P[:, 2].min()
    band = P[(P[:, 2] > ztop - 0.45 * hz) & (P[:, 2] < ztop - 0.15 * hz)]
    hw = np.percentile(band[:, 0], 99) - np.percentile(band[:, 0], 1)
    s = head_w * prm["width"] / hw
    P = P * s
    band = band * s
    cx = (np.percentile(band[:, 0], 99) + np.percentile(band[:, 0], 1)) / 2
    cy = (band[:, 1].max() + band[:, 1].min()) / 2
    P[:, 0] += head_cx - cx
    P[:, 1] += head_cy - cy + prm["back"] * head_d
    P[:, 2] += (zt + prm["top"] * head_w) - P[:, 2].max()
    set_verts(o, P)
    if prm.get("trim"):  # corta o que passa da linha da orelha
        zc = zt - prm["trim"]
        bm = bmesh.new(); bm.from_mesh(o.data)
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
                               plane_co=(0, 0, zc), plane_no=(0, 0, 1), clear_inner=True)
        bm.to_mesh(o.data); bm.free()
    o.data.materials.clear()
    o.data.materials.append(hair_mat)
    for p in o.data.polygons:
        p.use_smooth = True
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    print(f"   escala={s:.3f} tris={tris}")
    # tira mechas que entram na area dos olhos
    bm = bmesh.new(); bm.from_mesh(o.data)
    bmesh.ops.delete(bm, context='FACES', geom=[f for f in bm.faces if (lambda c: abs(c.x - head_cx) < 0.085
                     and c.y < head_cy - 0.2 * head_d and 0.70 < c.z < 0.792)(f.calc_center_median())])
    bm.to_mesh(o.data); bm.free()
    if prm.get("nape"):
        add_nape(o)
    # base de couro cabeludo: casca da própria cabeça, preenche nuca e furos
    cap = body.copy(); cap.data = body.data.copy(); scene.collection.objects.link(cap)
    bm = bmesh.new(); bm.from_mesh(cap.data); bm.normal_update()
    line = prm.get("cap", [(0, 0.052), (45, 0.062), (70, 0.095), (95, 0.130), (125, 0.190), (180, 0.215)])
    def inside(c):
        al = abs(math.degrees(math.atan2(c.x - head_cx, -(c.y - head_cy))))
        depth = np.interp(al, [k[0] for k in line], [k[1] for k in line])
        return c.z > zt - depth and abs(c.x - head_cx) < head_w * 0.56
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not inside(f.calc_center_median())], context='FACES')
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * 0.005
    bm.to_mesh(cap.data); bm.free()
    cap.data.materials.clear(); cap.data.materials.append(hair_mat)
    decimate(cap, 2500)
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True); cap.select_set(True); bpy.context.view_layer.objects.active = o
    bpy.ops.object.join()
    hairs[n] = o

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out_dir, "cabelos_no_avatar.blend"))

# exporta cada cabelo no espaco cru do avatar
os.makedirs(os.path.join(out_dir, "glb"), exist_ok=True)
for n, o in hairs.items():
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, "glb", f"{n}.glb"),
                              use_selection=True, export_apply=True)

# ---------------- renders de cabeça em 4 vistas ----------------
scene.render.resolution_x = 520
scene.render.resolution_y = 600
world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.18, 0.21, 0.26, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
sun.data.energy = 3.0
sun.rotation_euler = (math.radians(50), 0, math.radians(-30))
scene.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.type = 'ORTHO'
cam.data.ortho_scale = head_w * 3.4
scene.collection.objects.link(cam)
scene.camera = cam
target = Vector((head_cx, head_cy, zt - 0.09 * H))
for n, o in hairs.items():
    for other in hairs.values():
        other.hide_render = other is not o
    for vname, ang in {"frente": 0, "tres_quartos": 40, "perfil": 90, "costas": 180}.items():
        a = math.radians(ang)
        cam.location = target + Vector((math.sin(a) * 3, -math.cos(a) * 3, 0.25))
        cam.rotation_euler = (target - cam.location).to_track_quat('-Z', 'Y').to_euler()
        scene.render.filepath = os.path.join(out_dir, "render", f"{n}_{vname}.png")
        bpy.ops.render.render(write_still=True)
print("OK")

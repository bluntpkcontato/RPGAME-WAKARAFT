"""Encaixa um elmo gerado no Hunyuan (peça rígida) na cabeça do herói e exporta para o jogo.

blender -b -P fit_helm.py -- <elmo.glb> <pasta_vistas> <nome> [giro_graus]

<pasta_vistas> tem elmo_frente_rgba.png, elmo_esquerda_rgba.png, elmo_costas_rgba.png e
elmo_direita_rgba.png (fundo transparente). <giro_graus> leva o focinho para -Y (o Hunyuan
devolve o perfil olhando para -X: 90).

Só lê SK_Hero_Hunyuan.blend. A peça não é deformada: uma escala uniforme e um deslocamento,
escolhidos para a cabeça inteira ficar dentro do elmo com folga. Cor projetada das vistas
(atributo Tint), todo o peso no osso head. Saídas:
  assets/characters/hero/outfits/helm__<nome>.glb
  docs/art/hero_creator/roupas/<nome>_*.png (conferência)
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
SRC = os.path.join(PROJECT, "tools", "blender", "source", "SK_Hero_Hunyuan.blend")
OUT_DOC = os.path.join(PROJECT, "docs", "art", "hero_creator", "roupas")
args = sys.argv[sys.argv.index("--") + 1:]
REPAINT = len(args) > 0 and args[0] == "--repintar"
if REPAINT:
    GLB = ""
    VIEWS_DIR, NAME = args[1:3]
    YAW = 90.0
else:
    GLB, VIEWS_DIR, NAME = args[:3]
    YAW = float(args[3]) if len(args) > 3 else 90.0
OUT = os.path.join(PROJECT, "assets", "characters", "hero", "outfits", f"helm__{NAME}.glb")
LOOK = {"body_masculine": 1.0, "shoulders_wide": 0.8, "body_muscular": 0.3}
FACES = 24000
GAP = 0.005          # folga mínima entre a cabeça e a parede do elmo (m)
# fração da cabeça que precisa ficar no vão: no jogo a cabeça some sob o elmo (região 1),
# então a gola estreita de baixo não pode inflar o elmo para a cabeça inteira passar
INSIDE = 0.88
# direção para onde a câmera olha e eixo "direita" da imagem, por vista (frente em -Y)
VIEWS = {
    "frente": (Vector((0, 1, 0)), Vector((1, 0, 0))), "costas": (Vector((0, -1, 0)), Vector((-1, 0, 0))),
    "esquerda": (Vector((-1, 0, 0)), Vector((0, 1, 0))), "direita": (Vector((1, 0, 0)), Vector((0, -1, 0))),
}


def log(*a):
    print("HELM", *a, flush=True)


def region_of(col, poly):
    c = col.data[poly.loop_indices[0]].color
    return sum(1 << b for b in range(4) if c[b] > 0.5)


def head_points(body):
    keys = body.data.shape_keys.key_blocks
    base = [v.co.copy() for v in body.data.vertices]
    cos = [c.copy() for c in base]
    for kb in keys[1:]:
        w = LOOK.get(kb.name, 0.0)
        if w:
            for i, d in enumerate(kb.data):
                cos[i] += (d.co - base[i]) * w
    col = body.data.color_attributes["Region"]
    ids = set()
    for p in body.data.polygons:
        if region_of(col, p) == 1:
            ids.update(p.vertices)
    return [cos[i] for i in sorted(ids)]


def load_helm():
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
    me = bpy.data.meshes.new(f"helm__{NAME}")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(f"helm__{NAME}", me)
    bpy.context.scene.collection.objects.link(ob)
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    dec = ob.modifiers.new("Decimate", "DECIMATE")
    dec.ratio = min(1.0, FACES / tris)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier="Decimate")
    drop_bits(me)
    me.transform(Matrix.Rotation(math.radians(YAW), 4, "Z"))
    lo = Vector([min(v.co[k] for v in me.vertices) for k in range(3)])
    hi = Vector([max(v.co[k] for v in me.vertices) for k in range(3)])
    me.transform(Matrix.Translation(-(lo + hi) / 2))   # centro da caixa na origem
    me.update()
    log("malha", tris, "->", len(me.polygons), "tamanho", tuple(round(v, 3) for v in (hi - lo)))
    return ob


def drop_bits(me):
    """Apaga pedaços soltos pequenos (restos da ombreira que vieram no recorte)."""
    bm = bmesh.new()
    bm.from_mesh(me)
    seen, islands = set(), []
    for f in bm.faces:
        if f in seen:
            continue
        isl, stack = [], [f]
        seen.add(f)
        while stack:
            g = stack.pop()
            isl.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h not in seen:
                        seen.add(h)
                        stack.append(h)
        islands.append(isl)
    dead = [f for isl in islands if len(isl) < len(bm.faces) * 0.03 for f in isl]
    bmesh.ops.delete(bm, geom=dead, context="FACES")
    bm.to_mesh(me)
    bm.free()
    log("pedaços", len(islands), "faces soltas apagadas", len(dead))


def fit(ob, head):
    """Menor escala (com o melhor deslocamento) em que a cabeça cabe dentro do elmo."""
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)
    bm.free()
    pts = head[::max(1, len(head) // 1500)]
    hc = Vector([(min(p[k] for p in head) + max(p[k] for p in head)) / 2 for k in range(3)])
    hsize = max(max(p[k] for p in head) - min(p[k] for p in head) for k in range(3))
    dims = ob.dimensions

    def ok(s, off):
        return sum(covered(tree, (p - hc - off) / s, s) for p in pts) / len(pts)

    def min_scale(off):
        lo, hi = hsize / max(dims) * 0.6, hsize / max(dims) * 4.0
        if ok(hi, off) < INSIDE:
            return None
        for _ in range(14):
            mid = (lo + hi) / 2
            if ok(mid, off) >= INSIDE:
                hi = mid
            else:
                lo = mid
        return hi

    best = None
    step = max(dims) * 0.06
    for dz in (-3, -2, -1, 0, 1, 2):
        for dy in (-2, -1, 0, 1, 2, 3):
            # off = onde o centro do elmo fica em relação ao centro da cabeça, em escala de elmo
            off_unit = Vector((0, dy * step, dz * step))
            s = min_scale(off_unit * (hsize / max(dims)))
            if s is not None and (best is None or s < best[0]):
                best = (s, off_unit)
    if best is None:
        raise SystemExit("HELM a cabeça não coube no elmo")
    # refina o deslocamento com a escala achada
    s, off_unit = best
    off = off_unit * (hsize / max(dims))
    s = min_scale(off)
    me.transform(Matrix.Translation(hc + off) @ Matrix.Scale(s, 4))
    me.update()
    bpy.context.view_layer.update()
    log("escala", round(s, 4), "desloc", tuple(round(v, 3) for v in off), "dentro", round(ok_final(me, head), 3),
        "elmo", tuple(round(v, 3) for v in ob.dimensions), "cabeca", round(hsize, 3))


# a frente fica livre: o rosto aparece pela boca aberta do elmo, como na folha
COVER = [Vector(d).normalized() for d in ((0, 0, 1), (1, 0, 0), (-1, 0, 0), (0, 1, 0),
                                       (1, 0, 1), (-1, 0, 1), (0, 1, 1))]


def covered(tree, q, s):
    """Ponto da cabeça no vão do elmo: fora da parede, com folga, e com elmo por cima,
    pelos lados e atrás (a frente e a abertura de baixo ficam livres)."""
    loc, nrm, _i, _d = tree.find_nearest(q)
    if loc is None or (q - loc).length * s < GAP or (q - loc).dot(nrm) < 0:
        return False
    return all(tree.ray_cast(q, d)[0] is not None for d in COVER)


def ok_final(me, head):
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)
    bm.free()
    return sum(covered(tree, p, 1.0) for p in head) / len(head)


class Art:
    def __init__(self, path):
        img = bpy.data.images.load(path)
        self.w, self.h = img.size
        self.px = list(img.pixels)
        xs, ys = [], []
        for y in range(self.h):
            for x in range(self.w):
                if self.solid(x, y):
                    xs.append(x)
                    ys.append(y)
        self.box = (min(xs), min(ys), max(xs), max(ys))

    def solid(self, x, y):
        return self.px[(y * self.w + x) * 4 + 3] > 0.9

    def inside(self, x, y, m=3):
        return all(self.solid(min(max(x + dx, 0), self.w - 1), min(max(y + dy, 0), self.h - 1))
                   for dx, dy in ((0, 0), (m, 0), (-m, 0), (0, m), (0, -m)))

    def sample(self, u, v):
        x0, y0, x1, y1 = self.box
        x = int(round(x0 + u * (x1 - x0)))
        y = int(round(y0 + v * (y1 - y0)))
        for r in range(0, 24, 2):
            for dx, dy in ((0, 0), (r, 0), (-r, 0), (0, r), (0, -r), (r, r), (-r, -r), (r, -r), (-r, r)):
                px = min(max(x + dx, 0), self.w - 1)
                py = min(max(y + dy, 0), self.h - 1)
                if self.inside(px, py):
                    i = (py * self.w + px) * 4
                    return self.px[i:i + 3]
        return None


def material_of(c):
    """0 = placa vermelha, 1 = chifre bege (matiz 17-60°, pouca saturação), -1 = traço escuro."""
    import colorsys
    h, sat, v = colorsys.rgb_to_hsv(*c)
    if v < 0.22:
        return -1
    return 1 if 17 / 360 < h < 60 / 360 and sat < 0.6 else 0


def flat_colors(cols, near, arts):
    """Cada vértice vira o material do desenho (placa ou chifre), com a cor mediana dele;
    a maioria dos vizinhos decide (some o salpicado e ficam manchas limpas de cel shading)."""
    import numpy as np
    groups = {0: [], 1: []}
    for a in arts.values():
        px = np.array(a.px, dtype=np.float32).reshape(-1, 4)
        for c in px[px[:, 3] > 0.9][::9, :3]:
            m = material_of(c)
            if m >= 0:
                groups[m].append(c)
    def lit(g):   # tom iluminado do desenho (a sombra vem do cel shading do jogo)
        g = np.array(g)
        g = g[np.argsort(g @ np.array([0.3, 0.6, 0.1]))]
        return Vector(g[int(len(g) * 0.6):int(len(g) * 0.85)].mean(0))
    pal = {m: lit(g) for m, g in groups.items()}
    log("cores", {m: tuple(round(v, 2) for v in c) for m, c in pal.items()},
        {m: len(g) for m, g in groups.items()})
    lab = [material_of(c) for c in cols]
    for _ in range(6):
        cur = lab[:]
        for i, ns in enumerate(near):
            votes = {}
            for n in list(ns) + [i]:
                if cur[n] >= 0:
                    votes[cur[n]] = votes.get(cur[n], 0) + 1
            if votes:
                best = max(votes, key=votes.get)
                if cur[i] < 0 or votes[best] > votes.get(cur[i], 0):
                    lab[i] = best
    log("chifre", sum(1 for x in lab if x == 1), "placa", sum(1 for x in lab if x == 0))
    return [pal[max(j, 0)].copy() for j in lab]


def paint(ob, views=None):
    """Cor de cada vértice projetada das vistas que o enxergam de frente (sem oclusão).
    views: nome -> (direção da câmera, eixo direita da imagem, png); padrão = as 4 do elmo."""
    me = ob.data
    if views is None:
        views = {v: (d, r, os.path.join(VIEWS_DIR, f"elmo_{v}_rgba.png")) for v, (d, r) in VIEWS.items()}
    arts = {v: Art(p) for v, (_d, _r, p) in views.items()}
    co = [v.co.copy() for v in me.vertices]
    bvh = BVHTree.FromPolygons(co, [p.vertices[:] for p in me.polygons])
    size = max(ob.dimensions)
    bounds = {n: (min(c.dot(r) for c in co), max(c.dot(r) for c in co)) for n, (d, r, _p) in views.items()}
    z0, z1 = min(c.z for c in co), max(c.z for c in co)
    cols = []
    for i, v in enumerate(me.vertices):
        total, col, fallback = 0.0, Vector((0, 0, 0)), None
        for name, (d, right, _p) in views.items():
            facing = -v.normal.dot(d)
            u0, u1 = bounds[name]
            c = arts[name].sample((co[i].dot(right) - u0) / (u1 - u0), (co[i].z - z0) / (z1 - z0))
            if c is None:
                continue
            if fallback is None or facing > fallback[0]:
                fallback = (facing, c)
            if facing <= 0.05 or bvh.ray_cast(co[i] - d * size * 0.004, -d, size * 3)[0] is not None:
                continue
            w = facing ** 6
            col += Vector(c) * w
            total += w
        cols.append(col / total if total > 0 else Vector(fallback[1] if fallback else (0.5, 0.2, 0.2)))
    # tira o traço preto do desenho: ponto bem mais escuro que a mediana dos vizinhos
    near = [set() for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        near[a].add(b)
        near[b].add(a)
    lum = lambda c: 0.3 * c[0] + 0.6 * c[1] + 0.1 * c[2]
    for _ in range(3):
        cur = [c.copy() for c in cols]
        for i, ns in enumerate(near):
            ring = set(ns)
            for n in ns:
                ring |= near[n]
            if ring:
                med = sorted((cur[n] for n in ring), key=lum)[len(ring) // 2]
                if lum(cur[i]) < lum(med) * 0.72:
                    cols[i] = med.copy()
    cols = flat_colors(cols, near, arts)
    lin =lambda x: x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4
    attr = me.color_attributes.new("Tint", "FLOAT_COLOR", "POINT")
    for i, c in enumerate(cols):
        attr.data[i].color = (lin(c[0]), lin(c[1]), lin(c[2]), 1.0)
    me.color_attributes.active_color = attr
    mat = bpy.data.materials.new("Mat_Armor")
    mat.use_nodes = True
    nt = mat.node_tree
    a = nt.nodes.new("ShaderNodeAttribute")
    a.attribute_name = "Tint"
    bsdf = nt.nodes["Principled BSDF"]
    nt.links.new(a.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.7
    me.materials.clear()
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = True


def main():
    bpy.ops.wm.open_mainfile(filepath=SRC)
    rig = bpy.data.objects["HB_Rig"]
    body = bpy.data.objects["Body"]
    rig.animation_data.action = None
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    for kb in body.data.shape_keys.key_blocks[1:]:
        kb.value = LOOK.get(kb.name, 0.0)
    head = head_points(body)
    log("cabeça", len(head), "pontos")
    ob = load_helm()
    fit(ob, head)
    paint(ob)
    ob.vertex_groups.new(name="head").add(list(range(len(ob.data.vertices))), 1.0, "REPLACE")
    ob.parent = rig
    ob.modifiers.new("Armature", "ARMATURE").object = rig

    # exporta só o rig e o elmo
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

    # conferência: corpo + elmo, sem cabelo e sem olhos
    keep = {body, ob} | {o for o in bpy.data.objects if o.type == "MESH" and o.name in ("bottom__calca", "feet__botas")}
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = o not in keep
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.world = bpy.data.worlds.new("HELM_World")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.75, 0.75, 1)
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    scene.render.resolution_x, scene.render.resolution_y = 600, 600
    cam = bpy.data.objects.new("HELM_Cam", bpy.data.cameras.new("HELM_Cam"))
    scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 1.5
    scene.camera = cam
    target = Vector((0, 0, (min(v.co.z for v in ob.data.vertices) + max(v.co.z for v in ob.data.vertices)) / 2 - 0.2))
    for vname, ang in (("frente", 0), ("tres_quartos", 40), ("perfil", 90), ("costas", 180)):
        a = math.radians(ang)
        cam.location = target + Vector((math.sin(a) * 6, -math.cos(a) * 6, 0.3))
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(OUT_DOC, "dragao", f"elmo_{NAME}_{vname}.png")
        bpy.ops.render.render(write_still=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DOC, "dragao", f"elmo_{NAME}_encaixe.blend"), copy=True, compress=True)
    log("pronto")


def paint_filetes(ob, views_dir):
    """Repinta o elmo já encaixado com o mesmo sistema de filetes de armor_cut.py:
    placa vermelha (SET_RED), chifres + presas + filetes dourados (SET_GOLD) e olhos/narinas/sulcos
    escuros (SET_LINE), com quinas vivas (mark_sharp)."""
    import colorsys
    import numpy as np
    sys.path.insert(0, HERE)
    import armor_cut as ac

    def helm_class(c):
        h, s, v = colorsys.rgb_to_hsv(*c)
        if v < 0.24:
            return 2
        if 17 / 360 < h < 62 / 360 and v > 0.28 and (s > 0.14 or (v > 0.45 and s > 0.08)):
            return 1
        return 0

    me = ob.data
    co = np.array([list(v.co) for v in me.vertices])
    nrm = np.array([list(v.normal) for v in me.vertices])
    n = len(co)
    z0, z1 = float(co[:, 2].min()), float(co[:, 2].max())
    H = max(z1 - z0, 1e-5)
    bvh = BVHTree.FromPolygons([v.co.copy() for v in me.vertices], [p.vertices[:] for p in me.polygons])
    best = np.full(n, -1.0)
    cls = np.zeros(n, int)
    for name, (d, r) in ac.SHEET_VIEWS.items():
        path = os.path.abspath(os.path.join(views_dir, f"elmo_{name}_rgba.png"))
        if not os.path.exists(path):
            continue
        img = bpy.data.images.load(path)
        w, h = img.size
        px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1]
        solid = px[:, :, 3] > 0.5
        rows = np.nonzero(solid.any(1))[0]
        cols_s = np.nonzero(solid.any(0))[0]
        y0, y1 = int(rows[0]), int(rows[-1])
        x0, x1 = int(cols_s[0]), int(cols_s[-1])
        d_arr, r_arr = np.array(d, float), np.array(r, float)
        u = co @ r_arr
        u0, u1 = float(u.min()), float(u.max())
        facing = -(nrm @ d_arr)
        for i in np.nonzero(facing > 0.12)[0]:
            if facing[i] <= best[i]:
                continue
            p = me.vertices[i].co
            if bvh.ray_cast(p - Vector(d) * 0.004 * H, -Vector(d), H * 3)[0] is not None:
                continue
            y = int(round(y0 + (1.0 - (co[i, 2] - z0) / H) * (y1 - y0)))
            x = int(round(x0 + (u[i] - u0) / max(u1 - u0, 1e-6) * (x1 - x0)))
            patch = px[max(y - 2, 0):min(y + 3, h), max(x - 2, 0):min(x + 3, w)]
            ok = patch[:, :, 3] > 0.5
            if not ok.any():
                continue
            c = np.median(patch[ok][:, :3], axis=0)
            best[i] = facing[i]
            cls[i] = helm_class(c)

    ed = np.array([e.vertices[:] for e in me.edges])
    deg = np.bincount(ed.ravel(), minlength=n).astype(float)
    # quem nenhuma vista viu (vão interno da boca/olhos) herda vizinhos
    for _ in range(4):
        votes = np.zeros((n, 3))
        np.add.at(votes, (ed[:, 0], cls[ed[:, 1]]), 1)
        np.add.at(votes, (ed[:, 1], cls[ed[:, 0]]), 1)
        votes[np.arange(n), cls] += 1.5
        cls = votes.argmax(1)

    def avg(x):
        acc = np.zeros_like(x, dtype=float)
        np.add.at(acc, ed[:, 0], x[ed[:, 1]])
        np.add.at(acc, ed[:, 1], x[ed[:, 0]])
        return acc / np.maximum(deg, 1).reshape((-1,) + (1,) * (x.ndim - 1))

    sm = co.copy()
    for _ in range(4):
        sm = avg(sm)
    disp = ((co - sm) * nrm).sum(1)
    disp = 0.5 * disp + 0.5 * avg(disp)

    def components(mask):
        nb = [[] for _ in range(n)]
        for a, b in ed:
            if mask[a] and mask[b]:
                nb[a].append(b)
                nb[b].append(a)
        seen = np.zeros(n, bool)
        comps = []
        for i in np.nonzero(mask)[0]:
            if seen[i]:
                continue
            stack, isl = [i], []
            seen[i] = True
            while stack:
                x = stack.pop()
                isl.append(x)
                for o in nb[x]:
                    if not seen[o]:
                        seen[o] = True
                        stack.append(o)
            comps.append(isl)
        return comps

    # chifres inteiros: componentes grandes de cls==1 + pontas que saem além do crânio (|x| > 0.185)
    horns = np.zeros(n, bool)
    for isl in components(cls == 1):
        if len(isl) >= 150:
            horns[isl] = True
    horns |= (np.abs(co[:, 0]) > 0.185) & (co[:, 2] > z0 + 0.62 * H)
    # fecha a transição limpa dos chifres sem deixar borrão vermelho nas pontas
    for _ in range(3):
        nbr = np.zeros(n, bool)
        nbr[ed[:, 0]] |= horns[ed[:, 1]]
        nbr[ed[:, 1]] |= horns[ed[:, 0]]
        horns |= nbr & (np.abs(co[:, 0]) > 0.14) & (co[:, 2] > z0 + 0.60 * H)
    # filetes dourados nas presas/bordas douradas da folha + cristas bem vivas da testa/borda inferior
    gold_trim = ((cls == 1) & (~horns) & (disp > np.quantile(disp, 0.35)))
    # traço escuro nos olhos, narinas, interior da boca e sulcos fundos entre placas
    line_mask = ((cls == 2) & (disp < np.quantile(disp, 0.62))) | (disp < np.quantile(disp, 0.08))
    line_mask &= ~horns
    for m, lim in ((gold_trim, 10), (line_mask, 10)):
        for isl in components(m):
            if len(isl) < lim:
                m[isl] = False

    out_cls = np.zeros(n, int)
    out_cls[horns | gold_trim] = 1
    out_cls[line_mask] = 2

    lin = lambda x: x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4
    sp = {0: ac.SET_RED, 1: ac.SET_GOLD, 2: ac.SET_LINE}
    pal = [[lin(v) for v in sp[k]] + [1.0] for k in (0, 1, 2)]
    attr = me.color_attributes.get("Tint") or me.color_attributes.new("Tint", "FLOAT_COLOR", "POINT")
    for i in range(n):
        attr.data[i].color = pal[out_cls[i]]
    me.color_attributes.active_color = attr
    ac.mark_sharp(ob, angle=38)
    ac.armor_material(ob)
    log("repintura filetes: placa", int((out_cls == 0).sum()), "chifre/friso", int((out_cls == 1).sum()),
        "traço", int((out_cls == 2).sum()))


def repaint_main():
    rig = bpy.data.objects["HB_Rig"]
    ob = bpy.data.objects[f"helm__{NAME}"]
    rig.animation_data_clear()
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    paint_filetes(ob, VIEWS_DIR)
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
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DOC, NAME, f"elmo_{NAME}_encaixe.blend"), copy=True, compress=True)
    log("pronto")


if __name__ == "__main__" and os.path.basename(sys.argv[sys.argv.index("-P") + 1]) == "fit_helm.py":
    repaint_main() if REPAINT else main()

"""Peixes pequenos (rio, recife, saltador) modelados a partir da arte de docs/art/marine/concepts.

    blender -b --factory-startup -P tools/blender/marine_fish.py -- [fish_river fish_reef fish_jumper]

O contorno da malha é o do desenho; o corpo ganha volume de seção oval (tabela "body": x, dorso e
ventre em pixels da arte), as nadadeiras ficam finas e as peitorais saem do corpo como peças
próprias. A textura é a arte, com a peitoral pintada apagada do corpo e guardada numa faixa embaixo.
Focinho em +Y no Blender (-Z no Godot), como os outros bichos marinhos.
"""
import bpy, bmesh, math, pathlib, sys, tempfile
import numpy as np
from mathutils import Vector as V
from mathutils.geometry import delaunay_2d_cdt

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import marine_texture as mt

FISH = {
    "fish_river": {
        "len": 1.0, "wide": 0.56,
        "body": [(38, 455, 503), (100, 405, 550), (200, 365, 590), (300, 340, 606), (400, 322, 628), (550, 314, 643),
                 (700, 318, 645), (850, 345, 636), (1000, 375, 603), (1100, 392, 558), (1200, 418, 547),
                 (1270, 425, 556), (1340, 470, 510)],
        "pec": [(362, 562), (385, 547), (440, 533), (500, 529), (548, 540), (540, 580), (520, 625), (498, 674),
                (460, 660), (415, 620), (385, 590)], "fill": "both"},
    "fish_reef": {
        "len": 0.93, "wide": 0.36,
        "body": [(118, 512, 540), (200, 410, 610), (300, 310, 695), (400, 240, 750), (500, 205, 780), (600, 198, 793),
                 (700, 202, 795), (800, 225, 770), (900, 275, 722), (1000, 360, 640), (1060, 415, 605),
                 (1100, 430, 588), (1160, 480, 535)],
        "pec": [(475, 560), (560, 490), (640, 440), (700, 420), (730, 440), (742, 490), (725, 570), (690, 640),
                (620, 697), (560, 680), (485, 632)], "fill": "right"},
    "fish_jumper": {
        "len": 1.14, "wide": 0.60,
        "body": [(30, 462, 505), (100, 425, 550), (200, 390, 590), (300, 366, 605), (450, 345, 628), (600, 340, 637),
                 (750, 346, 632), (900, 365, 607), (1000, 385, 580), (1100, 415, 553), (1200, 448, 527),
                 (1260, 465, 520), (1340, 490, 505)],
        "pec": [(362, 490), (420, 473), (500, 470), (570, 484), (530, 520), (495, 555), (455, 567), (420, 552),
                (395, 530)], "fill": "both"},
}
FIN = 0.0055          # meia espessura das nadadeiras, em fração do comprimento
OPEN = math.radians(42)


def outline(mask):
    """Maior contorno da máscara, em ordem, nos cantos dos pixels."""
    m = np.pad(mask, 1)
    nxt = {}
    ys, xs = np.where(m)
    for y, x in zip(ys, xs):
        for dy, dx, a, b in ((-1, 0, (x, y), (x + 1, y)), (0, 1, (x + 1, y), (x + 1, y + 1)),
                             (1, 0, (x + 1, y + 1), (x, y + 1)), (0, -1, (x, y + 1), (x, y))):
            if not m[y + dy, x + dx]:
                nxt.setdefault(a, []).append(b)
    best = []
    while nxt:
        start = next(iter(nxt)); loop, cur = [], start
        while cur in nxt:
            loop.append(cur)
            opts = nxt[cur]; step = opts.pop()
            if not opts:
                del nxt[cur]
            cur = step
        if len(loop) > len(best):
            best = loop
    return np.array(best, float) - 1


def simplify(p, eps):
    keep = np.zeros(len(p), bool); far = int(np.argmax(((p - p[0]) ** 2).sum(1)))
    keep[[0, far, len(p) - 1]] = True
    stack = [(0, far), (far, len(p) - 1)]
    while stack:
        a, b = stack.pop()
        if b <= a + 1:
            continue
        d = p[b] - p[a]; q = p[a + 1:b] - p[a]
        dist = np.abs(d[0] * q[:, 1] - d[1] * q[:, 0]) / max(np.hypot(*d), 1e-6)
        i = int(np.argmax(dist))
        if dist[i] > eps:
            keep[a + 1 + i] = True
            stack += [(a, a + 1 + i), (a + 1 + i, b)]
    return p[keep][:-1]


def inside(poly, x, y):
    hit = np.zeros(np.shape(x), bool); j = len(poly) - 1
    for i in range(len(poly)):
        (ax, ay), (bx, by) = poly[i], poly[j]
        if ay != by:
            hit ^= ((ay > y) != (by > y)) & (x < (bx - ax) * (y - ay) / (by - ay) + ax)
        j = i
    return hit


def build(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cfg = FISH[name]
    art, solid, _ = mt.load_art(ROOT / f"docs/art/marine/concepts/{name}_rgba.png")
    for _ in range(3):      # come a franja clara do recorte, sem perder o traço preto
        solid &= mt.shift(solid, 1, 0) & mt.shift(solid, -1, 0) & mt.shift(solid, 0, 1) & mt.shift(solid, 0, -1)
    art = mt.grow(art, solid, 14)
    H, W = solid.shape
    edge = simplify(outline(solid), 3.2)
    x0, x1, y0, y1 = edge[:, 0].min(), edge[:, 0].max(), edge[:, 1].min(), edge[:, 1].max()
    k = cfg["len"] / (x1 - x0)
    cx, cy = (x0 + x1) / 2, float(np.mean([(t + b) / 2 for _, t, b in cfg["body"]]))
    B = np.array(cfg["body"], float)

    def section(x):
        return np.interp(x, B[:, 0], B[:, 1]), np.interp(x, B[:, 0], B[:, 2])

    def half(x, y):
        """Meia largura do corpo neste ponto da arte (só a nadadeira fora dele)."""
        fin = FIN * cfg["len"]
        if not B[0, 0] <= x <= B[-1, 0]:
            return fin
        top, bot = section(x)
        q = (y - (top + bot) / 2) / max((bot - top) / 2, 1.0)
        if abs(q) >= 1:
            return fin
        return max(fin, (bot - top) / 2 * k * cfg["wide"] * (1 - abs(q) ** 2.2) ** 0.5)

    # Pontos de dentro: fileiras no corpo (mais juntas perto da borda) e uma malha solta nas nadadeiras
    pts = []
    for x in np.concatenate([[B[0, 0] + 22], np.linspace(B[0, 0] + 55, B[-1, 0] - 25, 17)]):
        top, bot = section(x)
        for q in (-0.96, -0.78, -0.42, 0.0, 0.42, 0.78, 0.96):
            pts.append((x, (top + bot) / 2 + q * (bot - top) / 2))
    for x in np.arange(x0, x1, 95):
        for y in np.arange(y0, y1, 95):
            if abs(half(x, y) - FIN * cfg["len"]) < 1e-9:
                pts.append((x, y))
    seg = np.roll(edge, -1, 0) - edge
    good = []
    for p in pts:
        if not inside(edge, np.array(p[0]), np.array(p[1])):
            continue
        t = np.clip(((np.array(p) - edge) * seg).sum(1) / (seg ** 2).sum(1), 0, 1)
        if np.hypot(*(edge + seg * t[:, None] - p).T).min() > 7:
            good.append(p)
    n = len(edge)
    co, _, tris, _, _, _ = delaunay_2d_cdt([V(p) for p in edge] + [V(p) for p in good], [], [list(range(n))], 1, 1e-4)
    rim = set()
    for i, p in enumerate(co):
        if np.hypot(*(edge - np.array(p)).T).min() < 0.01:
            rim.add(i)

    # Atlas: arte em cima, peitoral original numa faixa embaixo
    pec = np.array(cfg["pec"], float)
    px0, px1, py0, py1 = [int(v) for v in (pec[:, 0].min() - 6, pec[:, 0].max() + 6, pec[:, 1].min() - 6, pec[:, 1].max() + 6)]
    atlas = np.zeros((H + (py1 - py0) + 8, W, 3), np.float32)
    clean = art.copy()
    gx, gy = np.meshgrid(np.arange(px0, px1), np.arange(py0, py1))
    grown = pec.mean(0) + (pec - pec.mean(0)) * 1.10
    m = inside(grown, gx, gy).astype(np.float32)[..., None]
    m = np.clip(mt.blur(m, 5) * 1.6, 0, 1) * solid[py0:py1, px0:px1, None]
    left = art[py0:py1, px0 - 16:px0 - 4].mean(1); right = art[py0:py1, px1 + 8:px1 + 24].mean(1)
    if cfg["fill"] == "right":
        left = right
    u = np.linspace(0, 1, px1 - px0)[None, :, None]
    clean[py0:py1, px0:px1] = art[py0:py1, px0:px1] * (1 - m) + (left[:, None] * (1 - u) + right[:, None] * u) * m
    atlas[:H] = clean
    atlas[H + 8:, px0:px1] = art[py0:py1, px0:px1]
    AH = atlas.shape[0]

    bm = bmesh.new(); uvl = bm.loops.layers.uv.new("UVMap"); uv_of = {}

    def vert(x, y, side, off=None, drop=0.0):
        v = bm.verts.new((side, (cx - x) * k, (cy - y) * k) if off is None else off)
        uv_of[v] = (x / W, 1 - (y + drop) / AH)
        return v
    plus = [vert(p[0], p[1], 0.0 if i in rim else half(*p)) for i, p in enumerate(co)]
    minus = [plus[i] if i in rim else vert(p[0], p[1], -half(*p)) for i, p in enumerate(co)]
    for t in tris:
        for vs in ([plus[i] for i in t], [minus[i] for i in reversed(t)]):
            if len(set(vs)) == 3 and not bm.faces.get(vs):
                bm.faces.new(vs)
    # Peitorais: chapa da própria arte, aberta para o lado a partir da raiz
    root_x = pec[:, 0].min(); drop = H + 8 - py0
    ry = pec[np.argmin(pec[:, 0])][1]
    for s in (1, -1):
        base = half(root_x + 8, ry) * 0.90
        ring = []
        for x, y in pec:
            d = (x - root_x) * k
            ring.append((x, y, (s * (base + d * math.sin(OPEN)), (cx - root_x) * k - d * math.cos(OPEN), (cy - y) * k)))
        for flip in (0, 1):
            vs = [vert(x, y, 0, V(o) + V((0, 0, -0.002 * flip)), drop) for x, y, o in ring]
            bm.faces.new(vs if flip else vs[::-1])
    for f in bm.faces:
        f.smooth = True
        for l in f.loops:
            l[uvl].uv = uv_of[l.vert]
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    bmesh.ops.recalc_face_normals(bm, faces=[f for f in bm.faces])
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    obj = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(obj)

    # A arte já vem pronta e saturada: só aprofunda um pouco para o sol do jogo
    tex = np.clip(atlas, 0, 1) ** 1.18
    img = mt.save_image("cor", tex, pathlib.Path(tempfile.mkdtemp()) / "cor.png")
    img.scale(768, round(768 * AH / W)); img.pack()
    mat = bpy.data.materials.new(f"mat_{name}"); mat.use_nodes = True
    nt = mat.node_tree; node = nt.nodes.new("ShaderNodeTexImage"); node.image = img
    nt.links.new(node.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.55
    me.materials.append(mat)
    bpy.ops.object.select_all(action="DESELECT"); obj.select_set(True); bpy.context.view_layer.objects.active = obj
    dst = ROOT / f"assets/world/marine/{name}.glb"
    bpy.ops.export_scene.gltf(filepath=str(dst), export_format="GLB", use_selection=True, export_yup=True)
    print(f"## OK {name} tris={len(me.polygons)} contorno={n} dims={[round(v, 2) for v in obj.dimensions]}")


for a in [a for a in (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []) if a in FISH] or list(FISH):
    build(a)

"""Textura das criaturas marinhas a partir da própria arte (docs/art/marine/concepts).

1. fit_camera: acha de que ângulo a arte foi desenhada, comparando a silhueta da malha com a da arte.
2. paint: projeta a arte desse ângulo, espelha no lado que não aparece e completa o resto
   com as cores vizinhas (dorso com dorso, ventre com ventre).
3. bake_normal: assa o relevo da escultura cheia do Hunyuan na malha leve do jogo.

Usado por marine_creatures.py. Focinho em +Y, dorso em +Z.
"""
import bpy, math, pathlib
import numpy as np
from mathutils.kdtree import KDTree


def load_art(path):
    img = bpy.data.images.load(str(path))
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1]   # linha 0 = topo
    solid = px[..., 3] > 0.5
    ys, xs = np.where(solid)
    return px[..., :3].copy(), solid, (xs.min(), xs.max(), ys.min(), ys.max())


def mesh_arrays(obj):
    me = obj.data
    me.calc_loop_triangles()
    co = np.array([v.co[:] for v in me.vertices])
    nor = np.array([v.normal[:] for v in me.vertices])
    tri = np.array([t.vertices[:] for t in me.loop_triangles])
    loops = np.array([t.loops[:] for t in me.loop_triangles])
    return co, nor, tri, loops


def view(p, cam):
    """Ponto -> (direita, baixo, fundo). az=0 olha a baleia de lado, com o focinho à esquerda."""
    az, el, roll, persp = cam
    ca, sa, ce, se = math.cos(az), math.sin(az), math.cos(el), math.sin(el)
    # Lado visto: x negativo (focinho +Y à esquerda, dorso para cima)
    back = np.array([-ca * ce, sa * ce, se])          # do objeto para a câmera
    right = np.array([-sa, -ca, 0.0])
    up = np.cross(back, right)
    cr, sr = math.cos(roll), math.sin(roll)
    right, up = right * cr + up * sr, up * cr - right * sr
    x, y, d = p @ right, p @ up, p @ back
    k = 1.0 / (1.0 - persp * d / 12.0)
    return np.stack([x * k, -y * k, d], 1), back


def to_box(q, box, ref):
    x0, x1, y0, y1 = box
    lo, hi = ref
    out = q.copy()
    s = (hi - lo)
    out[:, 0] = x0 + (q[:, 0] - lo[0]) / s[0] * (x1 - x0)
    out[:, 1] = y0 + (q[:, 1] - lo[1]) / s[1] * (y1 - y0)
    return out


def fit_camera(co, tri, solid, box):
    rng = np.random.default_rng(3)
    a, b, c = co[tri[:, 0]], co[tri[:, 1]], co[tri[:, 2]]
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1)
    pick = rng.choice(len(tri), 60000, p=area / area.sum())
    r = rng.random((60000, 2)); f = r.sum(1) > 1; r[f] = 1 - r[f]
    pts = a[pick] + (b - a)[pick] * r[:, :1] + (c - a)[pick] * r[:, 1:]
    x0, x1, y0, y1 = box
    W = 180
    H = max(8, round(W * (y1 - y0) / (x1 - x0)))
    gy = np.linspace(y0, y1, H).round().astype(int); gx = np.linspace(x0, x1, W).round().astype(int)
    goal = solid[np.ix_(gy, gx)]
    ratio = (x1 - x0) / (y1 - y0)

    def score(cam):
        q, _ = view(pts, cam)
        lo, hi = q[:, :2].min(0), q[:, :2].max(0)
        u = ((q[:, :2] - lo) / (hi - lo) * (W - 1, H - 1)).round().astype(int)
        m = np.zeros((H, W), bool); m[u[:, 1], u[:, 0]] = True
        iou = (m & goal).sum() / (m | goal).sum()
        return iou - 0.5 * abs(math.log((hi - lo)[0] / (hi - lo)[1] / ratio))
    best = max(((score((math.radians(az), math.radians(el), 0.0, 0.3)), (math.radians(az), math.radians(el), 0.0, 0.3))
                for az in range(-60, 61, 6) for el in range(-30, 49, 6)), key=lambda t: t[0])
    step = np.array([0.10, 0.10, 0.08, 0.25])
    for i in range(700):
        cam = tuple(np.array(best[1]) + rng.normal(size=4) * step * (0.994 ** i))
        if not 0.0 <= cam[3] <= 1.2:
            continue
        s = score(cam)
        if s > best[0]:
            best = (s, cam)
    print("## camera nota=%.3f az=%.1f el=%.1f giro=%.1f persp=%.2f" % (best[0], *[math.degrees(v) for v in best[1][:3]], best[1][3]))
    return best[1]


def raster(xy, attrs, w, h, depth=None):
    """Desenha triângulos (n,3,2) interpolando attrs (n,3,k). Com depth, fica o mais perto."""
    out = np.zeros((h, w, attrs.shape[2]), np.float32)
    hit = np.zeros((h, w), bool)
    zbuf = np.full((h, w), -1e9, np.float32)
    for t in range(len(xy)):
        p = xy[t]
        x0, y0 = np.floor(p.min(0)).astype(int); x1, y1 = np.ceil(p.max(0)).astype(int)
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, w - 1), min(y1, h - 1)
        if x1 < x0 or y1 < y0:
            continue
        (ax, ay), (bx, by), (cx, cy) = p
        den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(den) < 1e-9:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        u = ((by - cy) * (gx - cx) + (cx - bx) * (gy - cy)) / den
        v = ((cy - ay) * (gx - cx) + (ax - cx) * (gy - cy)) / den
        s = 1 - u - v
        m = (u >= -0.002) & (v >= -0.002) & (s >= -0.002)
        if depth is not None:
            z = u * depth[t, 0] + v * depth[t, 1] + s * depth[t, 2]
            m &= z > zbuf[y0:y1 + 1, x0:x1 + 1]
            zbuf[y0:y1 + 1, x0:x1 + 1][m] = z[m]
        if m.any():
            val = u[m, None] * attrs[t, 0] + v[m, None] * attrs[t, 1] + s[m, None] * attrs[t, 2]
            out[y0:y1 + 1, x0:x1 + 1][m] = val
            hit[y0:y1 + 1, x0:x1 + 1][m] = True
    return out, hit, zbuf


def blur(a, n):
    for _ in range(n):
        p = np.pad(a, ((1, 1), (1, 1), (0, 0)), mode="edge")
        a = (p[1:-1, 1:-1] * 2 + p[:-2, 1:-1] + p[2:, 1:-1] + p[1:-1, :-2] + p[1:-1, 2:]) / 6
    return a


def shift(a, dy, dx):
    return np.roll(np.roll(a, dy, 0), dx, 1)


def grow(col, ok, n):
    """Estende a cor para fora da área válida (margem de UV e borda da arte)."""
    col, ok = col.copy(), ok.copy()
    for _ in range(n):
        s, k = np.zeros_like(col), np.zeros(ok.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            o = shift(ok, dy, dx)
            s += shift(col, dy, dx) * o[..., None]; k += o
        new = ~ok & (k > 0)
        col[new] = s[new] / k[new][:, None]
        ok |= new
    return col


def unwrap(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True); bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(72), island_margin=0.006, area_weight=0.4)
    bpy.ops.object.mode_set(mode="OBJECT")


def smooth01(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def paint(obj, art_path, size=2048, cam=None):
    art, solid, box = load_art(art_path)
    co, nor, tri, loops = mesh_arrays(obj)
    cam = cam or fit_camera(co, tri, solid, box)
    # Tira o traço preto da silhueta e estende a pintura para fora
    inner = solid.copy()
    for _ in range(max(4, art.shape[1] // 200)):
        inner &= shift(inner, 1, 0) & shift(inner, -1, 0) & shift(inner, 0, 1) & shift(inner, 0, -1)
    art = grow(art, inner, 40)
    h, w = solid.shape
    q, back = view(co, cam)
    ref = (q[:, :2].min(0), q[:, :2].max(0))
    s = to_box(q, box, ref)
    _, _, zbuf = raster(s[tri][..., :2], s[tri][..., 2:3], w, h, s[tri][..., 2])

    uv = np.array([l.uv[:] for l in obj.data.uv_layers.active.data])[loops]
    uv = np.stack([uv[..., 0] * size - 0.5, (1 - uv[..., 1]) * size - 0.5], -1)
    maps, hit, _ = raster(uv, np.concatenate([co[tri], nor[tri]], 2), size, size)
    P, N = maps[hit][:, :3].astype(float), maps[hit][:, 3:].astype(float)
    N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9

    def look(p, n):
        v, _ = view(p, cam)
        v = to_box(v, box, ref)
        x, y = np.clip(v[:, 0], 0, w - 1.001), np.clip(v[:, 1], 0, h - 1.001)
        xi, yi = x.astype(int), y.astype(int)
        fx, fy = (x - xi)[:, None], (y - yi)[:, None]
        c = (art[yi, xi] * (1 - fx) + art[yi, xi + 1] * fx) * (1 - fy) + (art[yi + 1, xi] * (1 - fx) + art[yi + 1, xi + 1] * fx) * fy
        near = v[:, 2] > zbuf[yi, xi] - 0.16
        return c, smooth01(0.10, 0.45, n @ back) * near
    flip = np.array([-1.0, 1.0, 1.0])
    c1, w1 = look(P, N)
    c2, w2 = look(P * flip, N * flip)
    w2 = w2 * (1 - w1)
    sure = np.maximum(w1, w2)
    col = (c1 * w1[:, None] + c2 * w2[:, None]) / np.maximum(w1 + w2, 1e-6)[:, None]

    # O que a arte não mostra copia de quem está perto e virado para o mesmo lado
    good = np.where(sure > 0.8)[0]
    good = good[:: max(1, len(good) // 30000)]
    span = np.ptp(co[:, 1])
    key = lambda p, n: np.concatenate([np.abs(p[:, :1]), p[:, 1:], n[:, 2:] * span * 0.10], 1)
    K = key(P, N)
    import mathutils
    # KDTree do Blender é 3D: junta altura e direção da face num eixo só
    pack = lambda k: (k[0] * 0.6, k[1], k[2] * 0.6 + k[3])
    tree = KDTree(len(good))
    for j, g in enumerate(good):
        tree.insert(pack(K[g]), j)
    tree.balance()
    need = np.where(sure < 0.98)[0]
    cell = {}
    fill = np.zeros((len(need), 3))
    for a, i in enumerate(need):
        k = pack(K[i])
        ck = (round(k[0] * 14), round(k[1] * 14), round(k[2] * 14))
        if ck not in cell:
            near = tree.find_n(k, 24)
            ws = np.array([1 / (d + 0.05) for _, _, d in near])
            cs = col[good[[j for _, j, _ in near]]]
            cell[ck] = (cs * ws[:, None]).sum(0) / ws.sum()
        fill[a] = cell[ck]
    t = smooth01(0.0, 0.98, sure[need])[:, None]
    col[need] = col[need] * t + fill * (1 - t)

    # O sol do jogo é forte e a arte já traz brilho pintado no dorso: aprofunda o tom geral
    # e segura o claro de quem está virado para cima, senão o bicho fica lavado.
    col = np.clip(col, 0, 1) ** 1.45
    top = smooth01(0.15, 0.85, N[:, 2])
    lum = col.mean(1)
    cap = 0.17 + 0.06 * lum
    col *= (1 - top * (1 - np.minimum(1.0, cap / np.maximum(lum, 1e-4))) * 0.85)[:, None]

    tex = np.zeros((size, size, 3), np.float32)
    tex[hit] = col
    print("## visivel na arte: %.0f%%" % (100 * (sure > 0.5).mean()))
    return tex, hit, P, N, cam


def save_image(name, rgb, path, data=False):
    h, w = rgb.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=False)
    if data:
        img.colorspace_settings.name = "Non-Color"
    buf = np.ones((h, w, 4), np.float32); buf[..., :3] = np.clip(rgb, 0, 1)
    img.pixels.foreach_set(buf[::-1].ravel())
    img.filepath_raw = str(path); img.file_format = "PNG"; img.save()
    return img


def material(obj, name, base, normal, roughness=0.68):
    obj.data.materials.clear()
    for a in list(obj.data.color_attributes):
        obj.data.color_attributes.remove(a)
    mat = bpy.data.materials.new(f"mat_{name}"); mat.use_nodes = True
    nt = mat.node_tree; bsdf = nt.nodes["Principled BSDF"]
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = base
    nt.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    n = nt.nodes.new("ShaderNodeTexImage"); n.image = normal
    m = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(n.outputs["Color"], m.inputs["Color"]); nt.links.new(m.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Roughness"].default_value = roughness
    obj.data.materials.append(mat)


def bake_color(high, low, path, name, size=2048, dist=0.12, deepen=1.3):
    img = bake_normal(high, low, path, size, dist, "DIFFUSE")
    px = np.empty(size * size * 4, np.float32); img.pixels.foreach_get(px)
    rgb = px.reshape(size, size, 4)[::-1, :, :3] ** deepen      # segura o claro no sol do jogo
    return save_image(name, rgb, path)


def bake_normal(high, low, path, size=2048, dist=0.12, kind="NORMAL"):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"; sc.cycles.samples = 1; sc.cycles.device = "CPU"
    img = bpy.data.images.new("relevo", size, size, alpha=False)
    if kind == "NORMAL":
        img.colorspace_settings.name = "Non-Color"
    low.data.materials.clear()
    mat = bpy.data.materials.new("assar"); mat.use_nodes = True
    node = mat.node_tree.nodes.new("ShaderNodeTexImage"); node.image = img
    mat.node_tree.nodes.active = node
    low.data.materials.append(mat)
    bpy.ops.object.select_all(action="DESELECT")
    high.select_set(True); low.select_set(True); bpy.context.view_layer.objects.active = low
    sc.render.bake.use_selected_to_active = True
    sc.render.bake.cage_extrusion = dist; sc.render.bake.max_ray_distance = dist * 2.5; sc.render.bake.margin = 12
    if kind == "DIFFUSE":
        for m in high.data.materials:       # metal não tem cor difusa: zera para não sair preto
            bsdf = m.node_tree.nodes.get("Principled BSDF") if m and m.use_nodes else None
            if bsdf:
                for link in list(bsdf.inputs["Metallic"].links):
                    m.node_tree.links.remove(link)
                bsdf.inputs["Metallic"].default_value = 0.0
        bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"})
    else:
        bpy.ops.object.bake(type="NORMAL")
    img.filepath_raw = str(path); img.file_format = "PNG"; img.save()
    return img

"""Pintura em textura (2048) para troll, lobo mecânico e mago, a partir das folhas 2D de 8 vistas.

    blender -b -P tools/blender/repaint_mobs.py -- --render          (1) fotos do modelo
    python tools/register_refs.py                                    (2) alinha o desenho ao modelo
    blender -b -P tools/blender/repaint_mobs.py -- [mob] [--preview pasta]   (3) pinta

Grava gait_src/painted/<mob>.glb, que o biped_rig.py usa no lugar do gait_src/<mob>.glb.
"""
import bpy, sys, math, pathlib
import numpy as np
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import quadruped_rig as Q

REF = Q.ROOT / "docs/art/mobs_3d/ref"
SIZE = 2048
RES, FRAME = 1024, 1.25     # quadro da câmera: 1.25 alturas do modelo
USE = {"troll": (0, 45, 90, 135, 180, 225, 270, 315), "mecawolf": (0, 90, 135, 180, 225, 270, 315), "skeleton_mage": (0, 90, 135, 180, 225, 270)}
# saturação, contraste, brilho (a luz do jogo lava um pouco)
GRADE = {"troll": (1.15, 1.06, 1.0), "mecawolf": (1.12, 1.06, 1.0), "skeleton_mage": (1.18, 1.05, 1.12)}


def image(path):
    im = bpy.data.images.load(str(path))
    w, h = im.size
    a = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(a)
    return a.reshape(h, w, 4)      # linha 0 = embaixo


def raster(uv, attr, w, h, depth=None):
    """Preenche triângulos (n,3,2) em pixels com atributos (n,3,k). depth: fica o maior."""
    out = np.zeros((h, w, attr.shape[2]), np.float32)
    zb = np.full((h, w), -1e9, np.float32)
    hit = np.zeros((h, w), bool)
    for t in range(len(uv)):
        a, b, c = uv[t]
        x0, x1 = max(int(min(a[0], b[0], c[0])), 0), min(int(max(a[0], b[0], c[0])) + 1, w - 1)
        y0, y1 = max(int(min(a[1], b[1], c[1])), 0), min(int(max(a[1], b[1], c[1])) + 1, h - 1)
        if x1 < x0 or y1 < y0:
            continue
        d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(d) < 1e-9:
            continue
        X, Y = np.meshgrid(np.arange(x0, x1 + 1) + .5, np.arange(y0, y1 + 1) + .5)
        l0 = ((b[1] - c[1]) * (X - c[0]) + (c[0] - b[0]) * (Y - c[1])) / d
        l1 = ((c[1] - a[1]) * (X - c[0]) + (a[0] - c[0]) * (Y - c[1])) / d
        l2 = 1 - l0 - l1
        ok = (l0 > -.02) & (l1 > -.02) & (l2 > -.02)
        if not ok.any():
            continue
        s = (slice(y0, y1 + 1), slice(x0, x1 + 1))
        if depth is not None:
            z = l0 * depth[t, 0] + l1 * depth[t, 1] + l2 * depth[t, 2]
            ok &= z > zb[s]
            zb[s][ok] = z[ok]
        v = l0[..., None] * attr[t, 0] + l1[..., None] * attr[t, 1] + l2[..., None] * attr[t, 2]
        out[s][ok] = v[ok]
        hit[s][ok] = True
    return out, hit, zb


def wrong(mob, ang, P, c):
    """Cor que caiu na peça errada: presa do troll na bochecha, osso do crânio na aba do chapéu."""
    bone = (c.min(-1) > .42) & (c[:, 0] > .55)
    if mob == "troll":
        return bone & (P[:, 2] > .62) & (ang not in (0, 180))
    if mob == "skeleton_mage":
        out = np.hypot(P[:, 0], P[:, 1] + .02) > .125
        brim = (P[:, 2] > .665) & (P[:, 2] < .80) & out & (P[:, 0] > -.21) & (P[:, 1] < .10)
        return brim & (c[:, 0] > .33) & (c[:, 0] > c[:, 2] * 1.12)
    return np.zeros(len(P), bool)


class View:
    def __init__(self, mob, ang, tri):
        a = math.radians(ang)
        self.d = np.array((-math.sin(a), math.cos(a), 0), np.float32)     # para onde a câmera olha
        self.r = np.array((math.cos(a), math.sin(a), 0), np.float32)
        self.im = image(REF / f"warp/{mob}_{ang:03d}.png")
        self.H = tri[..., 2].max()
        self.mob, self.ang = mob, ang
        px = np.stack(self.pix(tri), -1)
        self.zb = raster(px, np.zeros((len(tri), 3, 1), np.float32), RES, RES, -(tri @ self.d))[2]
        # beirada de profundidade: ali a cor pode ser da peça da frente
        z = self.zb
        lo = np.minimum.reduce([np.roll(z, s, ax) for ax in (0, 1) for s in (-4, 4)])
        hi = np.maximum.reduce([np.roll(z, s, ax) for ax in (0, 1) for s in (-4, 4)])
        self.near = np.where(hi - z > .06 * self.H, 0, 1).astype(np.float32)     # tem algo bem à frente colado
        self.prior = 1.0 if ang in (0, 180) else .55

    def pix(self, P):
        k = RES / (FRAME * self.H)
        return (P @ self.r) * k + RES / 2, (P[..., 2] - .5 * self.H) * k + RES / 2

    def sample(self, P, Nn):
        """Cor e confiança de cada ponto (posição, normal)."""
        u, v = self.pix(P)
        iu, iv = np.clip(u.astype(int), 0, RES - 1), np.clip(v.astype(int), 0, RES - 1)
        seen = (-(P @ self.d) > self.zb[iv, iu] - .012 * self.H) * self.near[iv, iu]
        x, y = np.clip(u - .5, 0, RES - 1.01), np.clip(v - .5, 0, RES - 1.01)
        x0, y0 = x.astype(int), y.astype(int)
        fx, fy = (x - x0)[:, None], (y - y0)[:, None]
        c = self.im
        q = (c[y0, x0] * (1 - fx) + c[y0, x0 + 1] * fx) * (1 - fy) + (c[y0 + 1, x0] * (1 - fx) + c[y0 + 1, x0 + 1] * fx) * fy
        seen = seen * ~wrong(self.mob, self.ang, P / self.H, q[:, :3])
        f = -(Nn @ self.d)
        conf = np.clip((f - .15) / .30, 0, 1)
        return q[:, :3], conf * conf * (3 - 2 * conf) * seen * q[:, 3], f * self.prior ** .15


def mix(views, P, Nn):
    rgb, tot, best = np.zeros((len(P), 3), np.float32), np.zeros(len(P), np.float32), np.zeros(len(P), np.float32)
    for v in views:
        c, k, f = v.sample(P, Nn)
        w = k * np.clip(f, 0, 1) ** 10 + 1e-9 * (k > 0)   # quase só a vista de frente para o ponto: nítido
        rgb += c * w[:, None]
        tot += w
        best = np.maximum(best, k)
    return rgb / np.maximum(tot, 1e-12)[:, None], best


def render_views(mob):
    """Render reto (sem luz) do modelo com a cor antiga, nos 8 ângulos da folha."""
    o = Q.load(mob, original=True)
    H = max(v.co.z for v in o.data.vertices)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light, sc.display.shading.color_type = "FLAT", "VERTEX"
    sc.view_settings.view_transform = "Standard"
    sc.render.film_transparent = True
    sc.render.resolution_x = sc.render.resolution_y = RES
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type, cam.data.ortho_scale = "ORTHO", FRAME * H
    for a in range(0, 360, 45):
        d = Q.V((math.sin(math.radians(a)), -math.cos(math.radians(a)), 0))
        cam.location = Q.V((0, 0, .5 * H)) + d * 20
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = str(REF / f"warp/{mob}_{a:03d}_model.png")
        bpy.ops.render.render(write_still=True)


def paint(mob, folder):
    obj = Q.load(mob, original=True)
    me = obj.data
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    # emenda os vértices repetidos: sem isso o desdobramento vira milhares de ilhas
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=1e-5)
    bpy.ops.mesh.quads_convert_to_tris()
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    bpy.ops.uv.smart_project(angle_limit=math.radians(70), island_margin=.0015)
    bpy.ops.object.mode_set(mode="OBJECT")
    n = len(me.vertices)
    co = np.empty(n * 3, np.float32); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
    no = np.empty(n * 3, np.float32); me.vertices.foreach_get("normal", no); no = no.reshape(-1, 3)
    ed = np.empty(len(me.edges) * 2, np.int32); me.edges.foreach_get("vertices", ed); ed = ed.reshape(-1, 2)
    deg = np.bincount(ed.ravel(), minlength=n).astype(np.float32)

    def spread(a):
        out = np.zeros_like(a)
        np.add.at(out, ed[:, 0], a[ed[:, 1]])
        np.add.at(out, ed[:, 1], a[ed[:, 0]])
        return out
    for _ in range(4):       # normais alisadas: a escultura é rugosa e pontilharia a pintura
        no = no + spread(no)
        no /= np.maximum(np.linalg.norm(no, axis=1, keepdims=True), 1e-9)
    me.calc_loop_triangles()
    lt = me.loop_triangles
    vi = np.empty(len(lt) * 3, np.int32); lt.foreach_get("vertices", vi); vi = vi.reshape(-1, 3)
    li = np.empty(len(lt) * 3, np.int32); lt.foreach_get("loops", li); li = li.reshape(-1, 3)
    uv = np.empty(len(me.loops) * 2, np.float32); me.uv_layers[0].data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
    views = [View(mob, v, co[vi]) for v in USE[mob]]
    # cor por vértice, espalhada pela pele para onde nenhuma vista chega
    vc, vk = mix(views, co, no)
    known = vk > .6
    col, wt = vc * known[:, None], known.astype(np.float32)
    for _ in range(160):
        nw = spread(wt)
        nc = spread(col)
        fill = ~known
        col[fill] = nc[fill] / np.maximum(deg[fill], 1)[:, None]
        wt[fill] = nw[fill] / np.maximum(deg[fill], 1)
    vcol = np.where((wt > 1e-6)[:, None], col / np.maximum(wt, 1e-6)[:, None], .35)
    at = np.concatenate([co[vi], no[vi], vcol[vi]], -1)
    T, hit, _ = raster(uv[li] * SIZE, at, SIZE, SIZE)
    ys, xs = np.where(hit)
    p = T[ys, xs]
    nn = p[:, 3:6] / np.maximum(np.linalg.norm(p[:, 3:6], axis=1, keepdims=True), 1e-9)
    rgb, k = mix(views, p[:, :3], nn)
    c = rgb * k[:, None] + p[:, 6:9] * (1 - k[:, None])
    sat, con, gain = GRADE[mob]
    lum = c @ np.array([.3, .59, .11], np.float32)
    c = lum[:, None] + (c - lum[:, None]) * sat
    c = np.clip(((c - .4) * con + .4) * gain, 0, 1)
    tex = np.zeros((SIZE, SIZE, 4), np.float32)
    tex[ys, xs, :3] = c
    tex[..., 3] = 1
    for _ in range(6):        # sangra as bordas das ilhas
        acc, cnt = np.zeros_like(tex), np.zeros(hit.shape, np.float32)
        for ax, s in ((0, 1), (0, -1), (1, 1), (1, -1)):
            q = np.roll(hit, s, ax)
            acc += np.roll(tex, s, ax) * q[..., None]
            cnt += q
        new = ~hit & (cnt > 0)
        tex[new] = acc[new] / cnt[new][:, None]
        hit = hit | new
    img = bpy.data.images.new(f"{mob}_basecolor", SIZE, SIZE)
    img.pixels.foreach_set(tex.ravel())
    out = Q.SRC / "painted"
    out.mkdir(exist_ok=True)
    img.filepath_raw = str(out / f"{mob}_basecolor.png")
    img.file_format = "PNG"
    img.save()
    while me.color_attributes:
        me.color_attributes.remove(me.color_attributes[0])
    mat = bpy.data.materials.new(f"Mat_{mob}")
    mat.use_nodes = True
    nt = mat.node_tree
    node = nt.nodes.new("ShaderNodeTexImage")
    node.image = img
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = .85
    nt.links.new(node.outputs["Color"], bsdf.inputs["Base Color"])
    me.materials.clear()
    me.materials.append(mat)
    for poly in me.polygons:
        poly.use_smooth = True
    bpy.ops.export_scene.gltf(filepath=str(out / f"{mob}.glb"), export_format="GLB", export_image_format="JPEG", export_image_quality=90)
    print("## pintado", mob, n, "vértices; visto por alguma vista: %.0f%%" % (100 * (k > .5).mean()))
    if folder:
        sc = bpy.context.scene
        sc.render.engine = "BLENDER_WORKBENCH"
        sc.display.shading.light, sc.display.shading.color_type = "FLAT", "TEXTURE"
        sc.view_settings.view_transform = "Standard"
        sc.render.resolution_x = sc.render.resolution_y = 520
        cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
        sc.collection.objects.link(cam)
        sc.camera = cam
        H = co[:, 2].max()
        cam.data.type, cam.data.ortho_scale = "ORTHO", 1.12 * H
        for i, d in enumerate(((0, -1, .05), (1, -.8, .7), (1, 0, .05), (0, 1, .05))):
            d = Q.V(d).normalized()
            cam.location = Q.V((0, 0, .5 * H)) + d * 20
            cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = f"{folder}/p_{mob}_{i}.png"
            bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    f = a[a.index("--preview") + 1] if "--preview" in a else ""
    for m in [x for x in a if x in USE] or list(USE):
        render_views(m) if "--render" in a else paint(m, f)

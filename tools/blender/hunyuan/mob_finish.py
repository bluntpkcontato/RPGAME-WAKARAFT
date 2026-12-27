"""Reduz a malha Hunyuan de cada mob, alinha, pinta (cor por vértice, projetada das 4 vistas
da folha original), exporta assets/enemies/models/<mob>.glb e renderiza uma prévia.

    blender -b -P tools/blender/hunyuan/mob_finish.py -- [mob ...]   (na raiz do projeto)
"""
import bpy, os, sys, math
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mob_rig

ROOT = os.getcwd()
ART = os.path.join(ROOT, "docs/art/mobs_3d")
OUT = os.path.join(ROOT, "assets/enemies/models")
# altura em metros, faces finais, giro (graus) para a frente ficar em -Y
MOBS = {
    "wolf": (1.15, 30000, 0), "goblin": (1.25, 30000, 0), "skeleton_mage": (1.9, 40000, 0),
    "slime": (0.8, 0, 0), "scorpion_fox": (1.35, 30000, 0), "mecawolf": (2.2, 40000, 0),
    "zoifly": (1.1, 10000, 0), "troll": (3.8, 40000, 0),
}
# direção para onde a câmera olha e eixo "direita" da imagem, por vista
VIEWS = {
    "front": (Vector((0, 1, 0)), Vector((1, 0, 0))), "back": (Vector((0, -1, 0)), Vector((-1, 0, 0))),
    "left": (Vector((-1, 0, 0)), Vector((0, 1, 0))), "right": (Vector((1, 0, 0)), Vector((0, -1, 0))),
}


class Art:
    def __init__(self, path):
        img = bpy.data.images.load(path)
        self.w, self.h = img.size
        self.px = list(img.pixels)
        # fundo = transparente; folha sem alfa (troll) usa distância do cinza claro
        xs, ys = [], []
        for y in range(self.h):
            for x in range(self.w):
                if self.solid(x, y):
                    xs.append(x); ys.append(y)
        self.box = (min(xs), min(ys), max(xs), max(ys))

    def solid(self, x, y):
        i = (y * self.w + x) * 4
        r, g, b, a = self.px[i:i + 4]
        if a < 0.9:
            return False
        return not (max(r, g, b) - min(r, g, b) < 0.06 and r > 0.55)

    def inside(self, x, y, m=3):
        """Sólido e longe da borda: evita pintar com o contorno preto do desenho."""
        return all(self.solid(min(max(x + dx, 0), self.w - 1), min(max(y + dy, 0), self.h - 1))
                   for dx, dy in ((0, 0), (m, 0), (-m, 0), (0, m), (0, -m)))

    def sample(self, u, v):
        x0, y0, x1, y1 = self.box
        x = int(round(x0 + u * (x1 - x0)))
        y = int(round(y0 + v * (y1 - y0)))
        # vértice fora da silhueta: procura o pixel sólido mais perto
        for r in range(0, 24, 2):
            for dx, dy in ((0, 0), (r, 0), (-r, 0), (0, r), (0, -r), (r, r), (-r, -r), (r, -r), (-r, r)):
                px = min(max(x + dx, 0), self.w - 1)
                py = min(max(y + dy, 0), self.h - 1)
                if self.inside(px, py):
                    i = (py * self.w + px) * 4
                    return self.px[i:i + 3]
        return None


def paint(obj, mob):
    me = obj.data
    arts = {v: Art(os.path.join(ART, "ref", f"{mob}_{v}.png")) for v in VIEWS}
    co = [v.co.copy() for v in me.vertices]
    bvh = BVHTree.FromPolygons(co, [p.vertices[:] for p in me.polygons])
    size = max(obj.dimensions)
    bounds = {}
    for name, (d, right) in VIEWS.items():
        us = [c.dot(right) for c in co]
        bounds[name] = (min(us), max(us))
    z0, z1 = min(c.z for c in co), max(c.z for c in co)
    while me.color_attributes:  # a malha pode chegar com cor própria (TripoSR)
        me.color_attributes.remove(me.color_attributes[0])
    attr = me.color_attributes.new("Col", "BYTE_COLOR", "POINT")
    for i, v in enumerate(me.vertices):
        total, col = 0.0, Vector((0, 0, 0))
        fallback = None
        for name, (d, right) in VIEWS.items():
            facing = -v.normal.dot(d)
            u0, u1 = bounds[name]
            c = arts[name].sample((co[i].dot(right) - u0) / (u1 - u0), (co[i].z - z0) / (z1 - z0))
            if c is None:
                continue
            if fallback is None or facing > fallback[0]:
                fallback = (facing, c)
            if facing <= 0.05:
                continue
            if bvh.ray_cast(co[i] - d * size * 0.004, -d, size * 3)[0] is not None:
                continue
            w = facing ** 6
            col += Vector(c) * w
            total += w
        rgb = col / total if total > 0 else Vector(fallback[1] if fallback else (0.5, 0.5, 0.5))
        attr.data[i].color_srgb = (*rgb, 1.0)
    mat = bpy.data.materials.new(f"Mat_{mob}")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.85
    node = nt.nodes.new("ShaderNodeVertexColor")
    node.layer_name = "Col"
    nt.links.new(node.outputs["Color"], bsdf.inputs["Base Color"])
    me.materials.clear()
    me.materials.append(mat)


def despeckle(obj, passes=3):
    """Troca pela mediana dos vizinhos os pontos bem mais escuros (traço do desenho)."""
    me = obj.data
    col = me.color_attributes["Col"]
    near = [[] for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        near[a].append(b)
        near[b].append(a)
    lum = lambda c: 0.3 * c[0] + 0.6 * c[1] + 0.1 * c[2]
    for _ in range(passes):
        cur = [tuple(d.color_srgb) for d in col.data]
        for i, ns in enumerate(near):
            ring = set(ns)
            for n in ns:
                ring.update(near[n])
            if not ring:
                continue
            ordered = sorted((cur[n] for n in ring), key=lum)
            med = ordered[len(ordered) // 2]
            if lum(cur[i]) < lum(med) * 0.72:
                col.data[i].color_srgb = med


def preview(obj, mob):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.color_type = "VERTEX"
    scene.display.shading.light = "FLAT"
    scene.render.film_transparent = True
    scene.render.resolution_x = scene.render.resolution_y = 420
    scene.view_settings.view_transform = "Standard"
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = max(obj.dimensions) * 1.25
    center = Vector((0, 0, obj.dimensions.z / 2))
    for i, yaw in enumerate((0, 45, 90, 180)):
        d = Matrix.Rotation(math.radians(yaw), 3, "Z") @ Vector((0, -1, 0.25)).normalized()
        cam.location = center + d * 20
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(ART, "preview", f"{mob}_{i}.png")
        bpy.ops.render.render(write_still=True)


def delete_verts(obj, pred):
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if pred(v.co)], context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()


def cut_floor(obj):
    """O Hunyuan às vezes transforma a sombra do desenho num chão sob os pés."""
    zs = [v.co.z for v in obj.data.vertices]
    limit = min(zs) + (max(zs) - min(zs)) * 0.028
    delete_verts(obj, lambda c: c.z < limit)


def carve_tail(obj):
    """Abre o laço da cauda da raposa (veio como disco) pelo contorno de perfil."""
    art = Art(os.path.join(ART, "ref", "scorpion_fox_left.png"))
    co = [v.co for v in obj.data.vertices]
    y0, y1 = min(c.y for c in co), max(c.y for c in co)
    z0, z1 = min(c.z for c in co), max(c.z for c in co)
    x0, by0, x1, by1 = art.box

    def outside(c):
        u, v = (c.y - y0) / (y1 - y0), (c.z - z0) / (z1 - z0)
        if v < 0.55 or u < 0.42:
            return False
        px, py = int(x0 + u * (x1 - x0)), int(by0 + v * (by1 - by0))
        return not any(art.solid(min(max(px + dx, 0), art.w - 1), min(max(py + dy, 0), art.h - 1))
                       for dx in (-5, 0, 5) for dy in (-5, 0, 5))

    delete_verts(obj, outside)


LOCAL = {"troll", "mecawolf"}


def slime_mesh(height):
    art = Art(os.path.join(ART, "ref", "slime_front.png"))
    x0, y0, x1, y1 = art.box
    rows = []
    for y in range(y0, y1 + 1):
        xs = [x for x in range(x0, x1 + 1) if art.solid(x, y)]
        rows.append((xs[-1] - xs[0]) / 2 if xs else 0)
    # a folha fica acima do corpo: o corpo começa onde a largura passa de 45% da máxima
    top = max(i for i, r in enumerate(rows) if r > max(rows) * 0.45)
    while top < len(rows) - 1 and rows[top] > max(rows) * 0.25:
        top += 1
    px = height / (y1 - y0)
    rings, seg = 110, 160
    verts, faces = [], []
    for k in range(rings):
        t = k / (rings - 1)
        i = int(t * top)
        r = max(sum(rows[max(i - 4, 0):i + 5]) / len(rows[max(i - 4, 0):i + 5]), 1) * px
        r *= min(1.0, 0.82 + t * 3) * (1.0 if t < 0.9 else max(0.03, (1 - t) / 0.1) ** 0.5)
        for j in range(seg):
            a = j / seg * math.tau
            verts.append((math.cos(a) * r, math.sin(a) * r * 0.9, i * px))
    for k in range(rings - 1):
        for j in range(seg):
            a, b = k * seg + j, k * seg + (j + 1) % seg
            faces.append((a, b, b + seg, a + seg))
    faces.append(tuple(range(seg))[::-1])
    faces.append(tuple(range((rings - 1) * seg, rings * seg)))
    me = bpy.data.meshes.new("slime")
    me.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new("slime", me)
    bpy.context.scene.collection.objects.link(obj)
    for p in me.polygons:
        p.use_smooth = True
    me.update()
    bpy.context.view_layer.update()
    paint(obj, "slime")
    return obj


def finish(obj, mob):
    if mob != "slime":
        despeckle(obj, 1 if mob == "skeleton_mage" else 3)
    if mob in LOCAL:  # tom um pouco mais sóbrio, como na arte
        for d in obj.data.color_attributes["Col"].data:
            c = list(d.color_srgb[:3])
            g = 0.3 * c[0] + 0.6 * c[1] + 0.1 * c[2]
            d.color_srgb = (*[min(1.0, max(0.0, g + (v - g) * 0.95)) for v in c], 1.0)
    preview(obj, mob)
    arm = None
    if mob in mob_rig.LAYOUTS:
        arm = mob_rig.rig(obj, mob)
        mob_rig.preview_anim(obj, arm, mob, os.path.join(ART, "preview") + os.sep)
    # o renderizador do jogo (Compatibility) lê a cor do vértice como sRGB
    for d in obj.data.color_attributes["Col"].data:
        d.color = tuple(d.color_srgb)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    if arm:
        arm.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, f"{mob}.glb"), use_selection=True, export_format="GLB",
                              export_animation_mode="NLA_TRACKS", export_force_sampling=True)
    print("FEITO", mob, len(obj.data.polygons), "faces")


def build(mob):
    height, faces, yaw = MOBS[mob]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if mob == "slime":
        finish(slime_mesh(height), mob)
        return
    bpy.ops.import_scene.gltf(filepath=os.path.join(ART, "raw", f"{mob}_gen.glb"))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    obj = meshes[0]
    bpy.context.view_layer.objects.active = obj
    if len(meshes) > 1:
        bpy.ops.object.join()
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0001)
    bpy.ops.object.mode_set(mode="OBJECT")
    if mob == "skeleton_mage":
        cut_floor(obj)
    if mob in LOCAL:  # TripoSR: vem deitado, olhando para -X, e encaroçado
        obj.data.transform(Matrix.Rotation(math.radians(-90), 4, "Z") @ Matrix.Rotation(math.radians(-90), 4, "X"))
        soft = obj.modifiers.new("soft", "SMOOTH")
        soft.factor, soft.iterations = 0.6, 8
        bpy.ops.object.modifier_apply(modifier=soft.name)
    mod = obj.modifiers.new("dec", "DECIMATE")
    mod.ratio = min(1.0, faces / len(obj.data.polygons))
    bpy.ops.object.modifier_apply(modifier=mod.name)
    me = obj.data
    me.transform(Matrix.Rotation(math.radians(yaw), 4, "Z"))
    lo = Vector([min(v.co[k] for v in me.vertices) for k in range(3)])
    hi = Vector([max(v.co[k] for v in me.vertices) for k in range(3)])
    s = height / (hi.z - lo.z)
    me.transform(Matrix.Scale(s, 4) @ Matrix.Translation((-(lo.x + hi.x) / 2, -(lo.y + hi.y) / 2, -lo.z)))
    for p in me.polygons:
        p.use_smooth = True
    me.update()
    bpy.context.view_layer.update()
    obj.name = mob
    if mob == "scorpion_fox":
        carve_tail(obj)
        bpy.context.view_layer.update()
    paint(obj, mob)
    finish(obj, mob)


os.makedirs(OUT, exist_ok=True)
names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
for mob in names or MOBS:
    if os.path.exists(os.path.join(ART, "raw", f"{mob}_gen.glb")):
        build(mob)
    else:
        print("sem malha", mob)

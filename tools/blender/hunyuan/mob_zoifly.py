"""Zoifly montado só por código, a partir da arte: olho (esfera pintada), asas e tentáculos
(recortes da vista de frente). Sem Hunyuan. Objetos: zoifly, wingL, wingR (o jogo bate as asas).

    blender -b -P tools/blender/hunyuan/mob_zoifly.py     (na raiz do projeto)
"""
import bpy, math, os, sys
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
ROOT = os.getcwd()
ART = os.path.join(ROOT, "docs/art/mobs_3d")
R = 0.34          # raio do olho (m)
CENTER_Z = 0.85   # altura do voo


class Art:
    def __init__(self, view):
        img = bpy.data.images.load(os.path.join(ART, "ref", f"zoifly_{view}.png"))
        self.w, self.h = img.size
        self.px = list(img.pixels)
        # o olho é a parte clara: o retângulo dela dá centro e raio no desenho
        xs, ys = [], []
        for y in range(0, self.h, 2):
            for x in range(0, self.w, 2):
                r, g, b, a = self.get(x, y)
                if a > 0.9 and r > 0.68 and g > 0.55:
                    xs.append(x)
                    ys.append(y)
        xs.sort()
        ys.sort()
        cut = len(xs) // 100
        self.cx = (xs[cut] + xs[-1 - cut]) / 2
        self.r = (xs[-1 - cut] - xs[cut]) / 2
        self.cy = ys[-1 - cut] - self.r

    def get(self, x, y):
        x = min(max(int(x), 0), self.w - 1)
        y = min(max(int(y), 0), self.h - 1)
        i = (y * self.w + x) * 4
        return self.px[i:i + 4]


def material():
    mat = bpy.data.materials.new("Mat_zoifly")
    mat.use_nodes = True
    mat.use_backface_culling = False
    nt = mat.node_tree
    node = nt.nodes.new("ShaderNodeVertexColor")
    node.layer_name = "Col"
    nt.links.new(node.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    return mat


def make(name, verts, faces, colors, mat):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    attr = me.color_attributes.new("Col", "BYTE_COLOR", "POINT")
    for i, c in enumerate(colors):
        attr.data[i].color_srgb = (*c[:3], 1.0)
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = True
    return obj


def eyeball(front, back, mat):
    seg, rings = 192, 128
    verts, faces, colors = [], [], []
    for k in range(rings + 1):
        lat = math.pi * k / rings - math.pi / 2
        for j in range(seg):
            a = j / seg * math.tau
            n = Vector((math.cos(lat) * math.sin(a), -math.cos(lat) * math.cos(a), math.sin(lat)))
            verts.append((n.x * R, n.y * R, CENTER_Z + n.z * R))
            # frente e costas se misturam na lateral, sem emenda
            t = max(0.0, min(1.0, (n.y + 0.45) / 0.9))
            t = t * t * (3 - 2 * t)
            pale = (0.86, 0.79, 0.74)
            def look(art, u):
                c = art.get(art.cx + u * art.r * 0.8, art.cy + min(n.z, 0.55) * art.r * 0.8)
                return c[:3] if c[3] > 0.9 else pale
            f, g = look(front, n.x), look(back, -n.x)
            top = max(0.0, min(1.0, (n.z - 0.4) / 0.18))  # alto do olho: esclera lisa
            colors.append([(f[i] * (1 - t) + g[i] * t) * (1 - top) + pale[i] * top for i in range(3)])
    for k in range(rings):
        for j in range(seg):
            a, b = k * seg + j, k * seg + (j + 1) % seg
            faces.append((a, b, b + seg, a + seg))
    return make("zoifly", verts, faces, colors, mat)


def cutout(name, art, keep, mat, step=3, plane="xz", depth=0.0):
    """Recorte chato do desenho: um quadradinho para cada pedaço sólido que 'keep' aceitar."""
    s = R / art.r
    index, verts, faces, colors = {}, [], [], []

    def corner(x, y):
        if (x, y) not in index:
            u, v = (x - art.cx) * s, CENTER_Z + (y - art.cy) * s
            index[(x, y)] = len(verts)
            verts.append((u, depth, v) if plane == "xz" else (depth, u, v))
            colors.append(art.get(x, y))
        return index[(x, y)]

    for y in range(0, art.h - step, step):
        for x in range(0, art.w - step, step):
            mx, my = x + step / 2, y + step / 2
            if art.get(mx, my)[3] < 0.5 or not keep((mx - art.cx) / art.r, (my - art.cy) / art.r):
                continue
            quad = [corner(x, y), corner(x + step, y), corner(x + step, y + step), corner(x, y + step)]
            faces.append(quad)
    for i, c in enumerate(colors):
        if c[3] < 0.9:  # borda: traço escuro do desenho
            colors[i] = (0.14, 0.08, 0.1, 1)
    return make(name, verts, faces, colors, mat)


def preview(obj_list):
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
    cam.data.ortho_scale = 1.9
    for i, yaw in enumerate((0, 45, 90, 180)):
        a = math.radians(yaw)
        d = Vector((math.sin(a), -math.cos(a), 0.25)).normalized()
        cam.location = Vector((0, 0, CENTER_Z)) + d * 20
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(ART, "preview", f"zoifly_{i}.png")
        bpy.ops.render.render(write_still=True)


bpy.ops.wm.read_factory_settings(use_empty=True)
front, back, side = Art("front"), Art("back"), Art("left")
mat = material()
parts = [eyeball(front, back, mat)]
# asas: fora do olho e acima do meio de baixo
parts.append(cutout("wingL", front, lambda u, v: u > 0.8 and v > -0.6 and u * u + v * v > 1.0, mat, depth=0.08))
parts.append(cutout("wingR", front, lambda u, v: u < -0.8 and v > -0.6 and u * u + v * v > 1.0, mat, depth=0.08))
# chifres (acima do olho) e tentáculos (abaixo), em dois planos cruzados
def horn(side):
    """Chifre curvo: cone em anéis, do tom escuro na base ao claro na ponta."""
    base = Vector((side * 0.5, -0.25, 0.83)).normalized()
    seg, rings = 12, 10
    verts, faces, colors = [], [], []
    for k in range(rings + 1):
        t = k / rings
        c = Vector((0, 0, CENTER_Z)) + base * (R * 0.95 + 0.17 * t) + Vector((side * 0.07 * t * t, 0, 0.02 * t))
        ax = base.orthogonal().normalized()
        ay = base.cross(ax)
        rad = 0.055 * (1 - t) + 0.004
        for j in range(seg):
            a = j / seg * math.tau
            verts.append(c + (ax * math.cos(a) + ay * math.sin(a)) * rad)
            colors.append((0.3 + 0.4 * t, 0.1 + 0.22 * t, 0.11 + 0.18 * t))
    for k in range(rings):
        for j in range(seg):
            a, b = k * seg + j, k * seg + (j + 1) % seg
            faces.append((a, b, b + seg, a + seg))
    return make("horn", verts, faces, colors, mat)


horns = [horn(1), horn(-1)]
tent = cutout("tent", front, lambda u, v: abs(u) < 1.0 and v < -1.12, mat, depth=0.02)
tent2 = cutout("tent2", side, lambda u, v: abs(u) < 1.2 and v < -1.25, mat, plane="yz")
bpy.ops.object.select_all(action="DESELECT")
for o in (*horns, tent, tent2, parts[0]):
    o.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
preview(parts)
for o in parts:
    for d in o.data.color_attributes["Col"].data:
        d.color = tuple(d.color_srgb)  # o jogo lê a cor do vértice como sRGB
bpy.ops.object.select_all(action="DESELECT")
for o in parts:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "assets/enemies/models/zoifly.glb"),
                          use_selection=True, export_format="GLB")
print("FEITO zoifly", [len(o.data.polygons) for o in parts])

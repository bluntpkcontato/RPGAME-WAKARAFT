"""Vara de pescar: bambu em gomos, cabo de cortiça, carretilha de latão com manivela.
Comprimento em +Z (vira +Y no Godot), com a forma "Bend" para envergar.
blender -b -P tools/blender/fishing_rod.py -- saida.glb
"""
import bpy, math, sys
from mathutils import Vector

OUT = sys.argv[sys.argv.index("--") + 1]
LENGTH = 2.15
bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, hex_color, rough=0.6, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    rgb = [pow(int(hex_color[i:i + 2], 16) / 255.0, 2.2) for i in (1, 3, 5)]
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    return m


CANE = material("Cane", "#b9823f")
CANE_DARK = material("CaneDark", "#7d4f24")
CORK = material("Cork", "#d8ad75", 0.9)
LEATHER = material("Leather", "#5a3524", 0.8)
THREAD = material("Thread", "#c23a2e", 0.7)
BRASS = material("Brass", "#e0b04c", 0.35, 0.2)
IRON = material("Iron", "#4a4d55", 0.5, 0.2)
LINE = material("Line", "#eef3f5", 0.6)


class Build:
    def __init__(self):
        self.v, self.f, self.m, self.mats = [], [], [], []

    def slot(self, mat):
        if mat not in self.mats:
            self.mats.append(mat)
        return self.mats.index(mat)

    def lathe(self, mat, profile, at=(0, 0, 0), axis="z", sides=14):
        s = self.slot(mat)
        base = len(self.v)
        for r, h in profile:
            for k in range(sides):
                a = math.tau * k / sides
                p = (math.cos(a) * r, math.sin(a) * r, h)
                if axis == "x":
                    p = (h, p[0], p[1])
                self.v.append(tuple(p[i] + at[i] for i in range(3)))
        for i in range(len(profile) - 1):
            for k in range(sides):
                a, b = base + i * sides + k, base + i * sides + (k + 1) % sides
                self.f.append((a, b, b + sides, a + sides)); self.m.append(s)
        for row, flip in ((0, True), (len(profile) - 1, False)):
            ring = [base + row * sides + k for k in range(sides)]
            self.f.append(tuple(reversed(ring)) if flip else tuple(ring)); self.m.append(s)

    def torus(self, mat, at, radius, tube, normal="z", sides=14, seg=6):
        s = self.slot(mat)
        base = len(self.v)
        for k in range(sides):
            a = math.tau * k / sides
            for j in range(seg):
                b = math.tau * j / seg
                r = radius + math.cos(b) * tube
                p = (math.cos(a) * r, math.sin(a) * r, math.sin(b) * tube)
                if normal == "x":
                    p = (p[2], p[0], p[1])
                self.v.append(tuple(p[i] + at[i] for i in range(3)))
        for k in range(sides):
            for j in range(seg):
                q = lambda kk, jj: base + (kk % sides) * seg + jj % seg
                self.f.append((q(k, j), q(k + 1, j), q(k + 1, j + 1), q(k, j + 1))); self.m.append(s)

    def finish(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.v, [], self.f)
        for mat in self.mats:
            mesh.materials.append(mat)
        for poly, i in zip(mesh.polygons, self.m):
            poly.material_index = i
            poly.use_smooth = len(poly.vertices) == 4
        mesh.update()
        ob = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(ob)
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        ob.select_set(False)
        return ob


def radius(z):
    return 0.0235 + (0.0062 - 0.0235) * ((z - 0.5) / (LENGTH - 0.5)) ** 0.8 if z > 0.5 else 0.0235


rod = Build()
# Pomo, cabo de cortiça com cintura e punho de couro.
rod.lathe(BRASS, [(0.012, -0.012), (0.030, -0.006), (0.036, 0.012), (0.030, 0.032), (0.024, 0.036)])
rod.lathe(CORK, [(0.027, 0.034), (0.034, 0.06), (0.035, 0.12), (0.029, 0.20), (0.028, 0.30), (0.033, 0.38), (0.034, 0.41), (0.026, 0.43)], sides=18)
for z in (0.085, 0.13, 0.345):
    rod.torus(CANE_DARK, (0, 0, z), 0.0335 if z < 0.2 else 0.031, 0.0022, sides=18)
for i in range(7):
    rod.torus(LEATHER, (0, 0, 0.20 + i * 0.014), 0.0285, 0.0062, sides=16)
# Assento da carretilha.
rod.lathe(BRASS, [(0.027, 0.425), (0.029, 0.432), (0.029, 0.452), (0.025, 0.458)])
rod.lathe(LEATHER, [(0.0255, 0.455), (0.0265, 0.47), (0.0265, 0.57), (0.0245, 0.585)])
rod.lathe(BRASS, [(0.025, 0.583), (0.028, 0.588), (0.028, 0.606), (0.024, 0.612)])
# Bambu: gomos com nó saliente, muitos anéis para envergar liso.
joints = [0.60, 0.86, 1.09, 1.30, 1.49, 1.66, 1.82, 1.96, 2.08, LENGTH]
for i in range(len(joints) - 1):
    a, b = joints[i], joints[i + 1]
    prof = []
    for k in range(7):
        t = k / 6.0
        z = a + (b - a) * t
        prof.append((radius(z) * (1.0 + 0.10 * (abs(t * 2 - 1) ** 3)), z))
    rod.lathe(CANE, prof, sides=10)
    if i:
        r = radius(a)
        rod.lathe(CANE_DARK, [(r * 1.05, a - 0.008), (r * 1.38, a - 0.003), (r * 1.38, a + 0.003), (r * 1.05, a + 0.008)], sides=10)
# Passadores de latão amarrados com linha vermelha, do lado da carretilha (+Y = costas).
for z, size in ((0.80, 0.026), (1.19, 0.021), (1.57, 0.017), (1.89, 0.013)):
    r = radius(z)
    rod.lathe(THREAD, [(r * 1.04, z - 0.034), (r * 1.26, z - 0.030), (r * 1.26, z + 0.030), (r * 1.04, z + 0.034)], sides=10)
    rod.torus(BRASS, (0, r + size * 0.95, z), size, 0.0032, sides=14)
rod.lathe(THREAD, [(0.0066, 2.10), (0.0092, 2.105), (0.0092, 2.14), (0.0066, 2.145)], sides=10)
rod.torus(BRASS, (0, 0.008, LENGTH + 0.006), 0.010, 0.0028)
# Corpo da carretilha, preso às costas do cabo.
rod.lathe(IRON, [(0.010, 0.0), (0.010, 0.05)], at=(0, 0.0, 0.52), axis="z", sides=8)
cy = 0.088
for x in (-0.034, 0.034):
    rod.lathe(BRASS, [(0.012, -0.004), (0.056, -0.004), (0.060, 0.0), (0.056, 0.004), (0.012, 0.004)], at=(x, cy, 0.52), axis="x", sides=22)
for k in range(4):
    a = math.tau * k / 4 + 0.78
    rod.lathe(IRON, [(0.005, -0.036), (0.005, 0.036)], at=(0, cy + math.cos(a) * 0.050, 0.52 + math.sin(a) * 0.050), axis="x", sides=6)
rod.lathe(IRON, [(0.007, -0.004), (0.007, 0.004)], at=(0, 0.04, 0.52), axis="x", sides=6)
for z in (0.50, 0.54):
    rod.lathe(BRASS, [(0.006, -0.02), (0.006, 0.02)], at=(0, 0.034, z), axis="x", sides=6)
body = rod.finish("Rod")
body.shape_key_add(name="Basis")
key = body.shape_key_add(name="Bend", from_mix=False)
for i, v in enumerate(body.data.vertices):
    t = max(0.0, v.co.z / LENGTH)
    bend = t * t * LENGTH * 0.55
    key.data[i].co = Vector((v.co.x, v.co.y - bend, v.co.z - t * t * LENGTH * 0.16))

crank = Build()
crank.lathe(LINE, [(0.018, -0.028), (0.040, -0.026), (0.043, 0.0), (0.040, 0.026), (0.018, 0.028)], axis="x", sides=20)
crank.lathe(IRON, [(0.008, -0.042), (0.008, 0.062)], axis="x", sides=8)
crank.lathe(BRASS, [(0.014, 0.046), (0.014, 0.060)], axis="x", sides=12)
for k in range(9):
    crank.lathe(BRASS, [(0.0075, -0.005), (0.0075, 0.005)], at=(0.056, 0, k * 0.0075), axis="x", sides=8)
crank.lathe(CANE_DARK, [(0.006, 0.058), (0.013, 0.066), (0.016, 0.085), (0.013, 0.102), (0.005, 0.106)], at=(0, 0, 0.062), axis="x", sides=12)
handle = crank.finish("Crank")
handle.location = (0, cy, 0.52)
handle.parent = body

bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_morph=True, export_morph_normal=True, export_animations=False)
print("VARA OK", len(body.data.polygons), len(handle.data.polygons))

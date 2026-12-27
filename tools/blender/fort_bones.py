"""Crânio e osso soltos do Forte Caído: leves, em cor de vértice.

    blender -b -P tools/blender/fort_bones.py [-- --preview arquivo.png]
"""
import bpy, sys, math, pathlib
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import fort_guard as F
import beast_kit as K
from beast_kit import hexc, mixc, sm
from mathutils import Vector as V

bpy.ops.wm.read_factory_settings(use_empty=True)
bone, dark, pit = hexc("dccfae"), hexc("7a6650"), hexc("120c10")
none = {"x": 1.0}
bump = lambda q, c, r: math.exp(-((q - V(c)).length / r) ** 2)
EYE, NOSE = (.36, -.84, .02), (0, -.96, -.26)


def face(d):
    """Crânio num volume só: calota larga atrás, têmporas fundas, órbitas, maçãs e maxila."""
    e = max(bump(d, EYE, .25), bump(d, (-EYE[0], EYE[1], EYE[2]), .25))
    x = d.x * .150 * (1 - .30 * sm(.1, .9, -d.z) - .16 * sm(.2, .9, -d.y) * sm(.5, -.3, abs(d.z)))
    y = d.y * (.180 if d.y > 0 else .158)
    z = d.z * (.138 if d.z > 0 else .125) + .02 * max(0, d.y)
    y += .062 * e + .035 * bump(d, NOSE, .13)
    y -= .020 * (bump(d, (.34, -.86, .34), .20) + bump(d, (-.34, -.86, .34), .20))      # arcada
    x += .020 * (bump(d, (.62, -.74, -.24), .22) - bump(d, (-.62, -.74, -.24), .22))    # maçãs
    y -= .026 * bump(d, (0, -.80, -.60), .34)                                           # maxila
    return V((x, y, z))


def shade(d):
    e = max(bump(d, EYE, .21), bump(d, (-EYE[0], EYE[1], EYE[2]), .21), bump(d, NOSE, .10) * 1.1)
    c = mixc(bone, dark, .55 * sm(.1, .95, -d.z) + .25 * sm(.4, 1, d.y))
    return mixc(c, pit, sm(.38, .62, e))


m = K.Mesh()
m.blob(V((0, 0, .215)), face, shade, none, 26, 22)
jaw = [V((.112, .030, .150)), V((.108, .012, .085)), V((.082, -.070, .050)), V((.040, -.138, .040)), V((0, -.150, .040)),
       V((-.040, -.138, .040)), V((-.082, -.070, .050)), V((-.108, .012, .085)), V((-.112, .030, .150))]
m.tube(jaw, [.012, .020, .022, .024, .026, .024, .022, .020, .012], 6, lambda u, t: mixc(bone, dark, .35 + .25 * t), lambda u: none)
for k in range(9):                    # dentes de cima e de baixo
    a = (k - 4) * .23
    for z, h in ((.098, .030), (.066, .024)):
        at = V((math.sin(a) * .088, -.055 - math.cos(a) * .096, z))
        m.tube([at + V((0, 0, h * .5)), at - V((0, 0, h * .5))], [.0105, .0085], 4, lambda u, t: hexc("efe6cc"), lambda u: none)
head = m.object("skull")
head.vertex_groups.clear()
size = head.dimensions
low = min(v.co.z for v in head.data.vertices)
for v in head.data.vertices:
    v.co.z -= low

b = K.Mesh()
b.tube([V((x, 0, .035)) for x in (-.21, -.15, .0, .15, .21)], [.030, .022, .019, .022, .030], 6, lambda u, t: mixc(bone, dark, .35 * abs(t)), lambda u: none)
for s in (-1, 1):
    for y in (-.024, .024):
        b.blob(V((s * .225, y, .036)), lambda d: d * .034, lambda d: mixc(bone, dark, max(0, -d.z) * .7), none, 7, 5)
o = b.object("bone")
o.vertex_groups.clear()
out = F.ROOT / "assets/props/fort/fort_bones.glb"
bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB", export_animations=False, export_skins=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False)
print("## OK", len(head.data.polygons), "faces no crânio", size)
if "--preview" in sys.argv:
    o.location = (0, -.45, 0)
    sc = bpy.context.scene
    mat = bpy.data.materials.new("p"); mat.use_nodes = True
    n = mat.node_tree.nodes.new("ShaderNodeVertexColor"); n.layer_name = "Color"
    mat.node_tree.links.new(n.outputs[0], mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    for ob in (head, o):
        ob.data.materials.clear(); ob.data.materials.append(mat)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam)
    cam.location = (.7, -1.5, .9); cam.rotation_euler = (V((0, -.1, .15)) - cam.location).to_track_quat("-Z", "Y").to_euler(); sc.camera = cam
    sun = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN")); sun.data.energy = 3; sun.rotation_euler = (.7, .3, .5); sc.collection.objects.link(sun)
    sc.world = bpy.data.worlds.new("w"); sc.world.use_nodes = True
    sc.render.resolution_x = sc.render.resolution_y = 480
    sc.render.filepath = sys.argv[sys.argv.index("--preview") + 1]
    bpy.ops.render.render(write_still=True)

"""Tigre dente de sabre: o tigre do jogo com pintura bege e duas presas modeladas aqui.

    python tools/frost_mobs_paint.py                     # antes: pintura bege
    blender -b -P tools/blender/frost_sabertooth.py

Usa o mesmo esqueleto e as mesmas animações do tigre (quadruped_rig.py). As presas são
soldadas ao osso da cabeça. Frente = -Y, medidas em metros.
"""
import bpy, math, sys, pathlib
from mathutils import Vector as V

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import quadruped_rig as Q

COAT = Q.ROOT / "docs/art/mobs_3d/frost/sabertooth_basecolor.png"
IVORY = (640, 368, 64)      # o mesmo quadrado de frost_mobs_paint.py, em pixels de 1024
ROOT_AT, TIP_AT, BOW = V((.098, -1.580, .985)), V((.088, -1.530, .655)), V((.012, -.050, 0))
WIDE, DEEP = .024, .036     # meia largura e meia profundidade na raiz
RINGS, SIDES = 9, 10


def fang(side):
    """Sabre curvo: anéis ovais que afinam da gengiva até a ponta."""
    flip = V((side, 1, 1))
    verts, faces, tall = [], [], []
    for i in range(RINGS):
        u = i / RINGS
        at = ROOT_AT.lerp(TIP_AT, u) + BOW * math.sin(math.pi * u)
        r = (1 - u ** 2.2) * (1 + .12 * math.sin(math.pi * u))
        for k in range(SIDES):
            a = math.tau * k / SIDES
            verts.append((at + V((math.cos(a) * WIDE * r, math.sin(a) * DEEP * r, 0))) * flip)
            tall.append(u)
    verts.append(TIP_AT * flip)
    tall.append(1.)
    for i in range(RINGS - 1):
        for k in range(SIDES):
            n = (k + 1) % SIDES
            faces.append((i * SIDES + k, (i + 1) * SIDES + k, (i + 1) * SIDES + n, i * SIDES + n))
    faces += [((RINGS - 1) * SIDES + k, RINGS * SIDES, (RINGS - 1) * SIDES + (k + 1) % SIDES) for k in range(SIDES)]
    faces.append(tuple(range(SIDES)))
    me = bpy.data.meshes.new("presa")
    me.from_pydata([tuple(v[i] for i in range(3)) for v in verts], [], faces)
    return me, tall


def add_fangs(obj):
    uv_name = obj.data.uv_layers.active.name
    parts = []
    for side in (1, -1):
        me, tall = fang(side)
        o = bpy.data.objects.new("presa", me)
        bpy.context.scene.collection.objects.link(o)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        x, y, size = IVORY
        layer = me.uv_layers.new(name=uv_name)
        for loop in me.loops:
            v = (y + 6 + (size - 12) * tall[loop.vertex_index]) / 1024
            layer.data[loop.index].uv = ((x + size / 2) / 1024, 1 - v)
        me.materials.append(obj.data.materials[0])
        o.vertex_groups.new(name="head").add(list(range(len(me.vertices))), 1., "REPLACE")
        parts.append(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts + [obj]:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.join()


def main():
    obj = Q.load("tiger")
    rig = Q.Rig("tiger", [v.co for v in obj.data.vertices])
    arm = Q.build(obj, rig.bones)
    Q.skin(obj, arm, rig)
    coat = bpy.data.images.load(str(COAT))
    coat.name = "basecolor"
    for node in obj.data.materials[0].node_tree.nodes:
        if node.type == "TEX_IMAGE":
            node.image = coat
    add_fangs(obj)
    Q.bake(arm, Q.clips("tiger"), lambda pose, t: getattr(rig, pose)(t), {"body", "scapFL", "scapFR"})
    Q.export("frost_sabertooth")
    print("## OK dente de sabre", len(obj.data.vertices), "vértices")


if __name__ == "__main__":
    main()

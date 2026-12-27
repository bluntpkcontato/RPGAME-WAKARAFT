"""Yeti: o corpo do troll espelhado (sai o porrete, os dois pés ficam no chão), braços
alongados, pelo branco em tufos, chifres e olhos acesos.

    blender -b -P tools/blender/frost_yeti.py -- [--preview pasta]     -> frost_yeti.glb
"""
import bpy, bmesh, math, random, sys, pathlib
from mathutils import Vector as V
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import beast_kit as K
import biped_rig as B
import quadruped_rig as Q
from beast_kit import hexc, mixc, sm

NAME = "frost_yeti"
LONGER = (.20, .26)                 # quanto braço e antebraço crescem
rnd = random.Random(11)
FUR = [(0, hexc("5f7b9c")), (.16, hexc("94aecb")), (.34, hexc("c9d8ea")), (.6, hexc("eff5fb")), (1, (1., 1., 1.))]
SKIN = [(0, hexc("1b2a40")), (.2, hexc("35506f")), (.42, hexc("5f82a4")), (.7, hexc("93b4cd")), (1, hexc("dfeaf2"))]
ROOT_FUR, TIP_FUR = hexc("9db6d2"), hexc("fbfdff")

J = {k: v for k, v in B.JOINTS["troll"].items() if not k.endswith("R")}
B.STYLE[NAME] = {**B.STYLE["troll"], "arm": .40, "lean": .06}


def ramp(x, stops):
    for (a, ca), (b, cb) in zip(stops, stops[1:]):
        if x <= b:
            return mixc(ca, cb, (x - a) / (b - a))
    return stops[-1][1]


def half(obj):
    """Metade esquerda espelhada; cor de cada ponto lida da pintura."""
    me = obj.data
    img = next(n.image for n in me.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
    w, h = img.size
    px = img.pixels[:]
    uv = me.uv_layers.active.data
    paint = [None] * len(me.vertices)
    for loop in me.loops:
        u, v = uv[loop.index].uv
        i = (min(h - 1, int(v % 1 * h)) * w + min(w - 1, int(u % 1 * w))) * 4
        paint[loop.vertex_index] = px[i:i + 3]
    col = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    for i, c in enumerate(paint):
        col.data[i].color = (*(c or (.3, .3, .3)), 1)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, 0), plane_no=(1, 0, 0), clear_inner=True)
    scrap = [v for v in bm.verts if v.co.z < 1.42 and (v.co.x < .10 or v.co.y > .42)]      # resto da perna direita
    bmesh.ops.delete(bm, geom=scrap, context="VERTS")
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=.0008)
    bmesh.ops.mirror(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], axis="X", merge_dist=.004)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    me.materials.clear()
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))


def is_skin(c, fore):
    """Rosto, mãos e pés ficam sem pelo (medidas antes de alongar o braço); fore = peso do antebraço."""
    face = (1 - sm(.27, .36, abs(c.x))) * (1 - sm(-1.12, -1.02, c.y)) * sm(2.28, 2.38, c.z) * (1 - sm(3.08, 3.16, c.z))
    hand = sm(.4, .7, fore) * (1 - sm(1.38, 1.50, c.z))
    foot = 1 - sm(.38, .48, c.z)
    return max(face, hand, foot)


def paint(obj, skin):
    for i, d in enumerate(obj.data.color_attributes["Color"].data):
        r, g, b = d.color[:3]
        lum = .3 * r + .55 * g + .15 * b
        pale = sm(.42, .55, lum) * (1 - sm(.25, .45, (max(r, g, b) - min(r, g, b)) / max(r, g, b, .01)))
        bare = mixc(ramp(min(1, lum * 1.5), SKIN), hexc("f3ead2"), pale)
        d.color = (*mixc(ramp(min(1, .12 + lum * 1.6), FUR), bare, skin[i]), 1)


def lengthen(obj):
    """Estica braço e antebraço ao longo do osso, pelos pesos; o punho só acompanha."""
    names = {g.index: g.name for g in obj.vertex_groups}
    H = max(v.co.z for v in obj.data.vertices)
    out = {}
    for s, sx in (("L", 1), ("R", -1)):
        a, b, c = [V((q[0] * sx, q[1], q[2])) * H for q in J["arm"]]
        out[s] = (a, b, c, (b - a) * LONGER[0], (c - b) * LONGER[1])
    for v in obj.data.vertices:
        w = {names[g.group]: g.weight for g in v.groups}
        go = V((0, 0, 0))
        for s, (a, b, c, e1, e2) in out.items():
            along = lambda p, q: max(0., min(1., (v.co - p).dot(q - p) / (q - p).length_squared))
            go += e1 * along(a, b) * w.get("arm" + s, 0) + (e1 + e2 * along(b, c)) * w.get("fore" + s, 0)
        v.co += go
    a, b, c, e1, e2 = out["L"]
    return [tuple(p / H) for p in (a, b + e1, c + e1 + e2)]


class Yeti(B.Biped):
    """Anda e bate como o troll; o arremesso é próprio."""
    SCOOP = {"z": -.13, "y": -.03, "lean": .52, "nod": -.30, "tw": .30, "roll": -.10, "rax": -.62, "ray": .05, "re": -.10, "lax": .35, "lay": -.25, "le": -.35, "ly": -.16, "ry": .14, "rp": .35}
    LOAD = {"z": .00, "y": .08, "lean": -.24, "nod": .14, "tw": -.62, "rax": -2.35, "ray": .45, "re": -.95, "lax": -1.25, "lay": -.15, "le": -.10, "ly": -.24, "ry": .16, "rp": .10}
    HURL = {"z": -.08, "y": -.10, "lean": .42, "nod": -.24, "tw": .62, "rax": -1.15, "ray": -.10, "re": -.05, "lax": .65, "lay": -.20, "le": -.45, "ly": -.26, "ry": .20, "rp": .60}

    def windup_aim(self, t):
        k = B.keys(t, [(0, {}), (.30, self.SCOOP), (.42, self.SCOOP), (.80, self.LOAD), (1, {**self.LOAD, "tw": -.70, "lean": -.28})])
        return self.acted(k)

    def attack_aim(self, t):
        return self.acted(B.keys(t, [(0, self.LOAD), (.13, self.HURL), (.34, {**self.HURL, "tw": .70, "rax": -.85}), (1, {})]))


    # urro que chama a avalanche: bate no peito, abre os braços e urra para o alto
    def windup_roar(self, t):
        puff = {"z": .01, "y": .03, "lean": -.10, "nod": -.05, "rax": -.75, "ray": -.30, "re": -1.55, "lax": -.75, "lay": .30, "le": -1.55, "ly": -.08, "ry": .08}
        a, b = {**puff, "tw": .20, "rax": -.95, "re": -1.95}, {**puff, "tw": -.20, "lax": -.95, "le": -1.95}
        coil = {"z": -.10, "y": .02, "lean": .30, "nod": .10, "rax": -.45, "re": -.9, "lax": -.45, "le": -.9, "ly": -.10, "ry": .10}
        return self.acted(B.keys(t, [(0, {}), (.18, a), (.32, b), (.46, a), (.60, b), (.80, coil), (1, coil)]))

    def attack_roar(self, t):
        cry = {"z": .02, "y": .05, "lean": -.42, "nod": -.42, "rax": -.55, "ray": 1.15, "re": -.35, "lax": -.55, "lay": -1.15, "le": -.35, "ly": -.16, "ry": .16}
        k = B.keys(t, [(0, {"z": -.10, "lean": .30, "rax": -.45, "re": -.9, "lax": -.45, "le": -.9, "ly": -.10, "ry": .10}), (.12, cry), (.72, cry), (1, {})])
        k["tw"] = k.get("tw", 0) + .05 * math.sin(t * 70) * (.1 < t < .72)
        return self.acted(k)


def fur(m, obj, skin):
    """Tufos espetados na malha: caem para baixo e para trás, com os pesos do lugar onde nascem."""
    me = obj.data
    names = {g.index: g.name for g in obj.vertex_groups}
    faces, area = [], []
    for p in me.polygons:
        if sum(skin[i] for i in p.vertices) / len(p.vertices) < .25:
            faces.append(p)
            area.append((area[-1] if area else 0) + p.area)
    for _ in range(1500):
        p = rnd.choices(faces, cum_weights=area)[0]
        at, n = p.center, p.normal
        ws = {}
        for g in me.vertices[p.vertices[0]].groups:
            ws[names[g.group]] = g.weight
        fore = sum(x for b, x in ws.items() if b.startswith("fore"))
        crown = at.z > 3.05 and at.y < -.55
        back = sm(-.2, .4, at.y) * sm(1.6, 2.4, at.z)
        size = rnd.uniform(.20, .32) * (1 + .5 * back + .45 * fore)
        way = n * (.75 if crown else .42) + (V((0, .7, .35)) if crown else V((0, .25 * back + .12, -1)))
        shade = mixc(ROOT_FUR, TIP_FUR, .25 + .75 * sm(-.6, .8, n.z) * rnd.uniform(.7, 1))
        K.tuft(m, at, way, size, rnd.uniform(.055, .09), shade, TIP_FUR, ws, n * -.35 + V((0, 0, -.2)))
    # barba e sobrancelha
    for k in range(34):
        x = rnd.uniform(-1, 1)
        K.tuft(m, V((x * .30, -1.18 + .20 * x * x + rnd.uniform(0, .12), 2.42 + .22 * x * x)), V((x * .25, -.18, -1)), rnd.uniform(.24, .40), .055, ROOT_FUR, TIP_FUR, {"head": 1.}, V((0, .3, 0)))


def front(obj, x, z):
    hit, at, n, _ = obj.ray_cast(V((x, -4, z)), V((0, 1, 0)))
    return at


def soles(obj):
    """O troll não tem sola: fecha os buracos junto ao chão, que aparecem quando o pé sobe."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    low = lambda: [e for e in bm.edges if e.is_boundary and max(v.co.z for v in e.verts) < .6]
    bmesh.ops.remove_doubles(bm, verts=list({v for e in low() for v in e.verts}), dist=.002)
    rim = low()
    done = bmesh.ops.holes_fill(bm, edges=rim, sides=0)["faces"]
    if not done and rim:      # borda irregular: um leque até o meio de cada pé
        for s in (1, -1):
            mine = [e for e in rim if sum(v.co.x for v in e.verts) * s > 0]
            pts = {v for e in mine for v in e.verts}
            if pts:
                hub = bm.verts.new(sum((v.co for v in pts), V((0, 0, 0))) / len(pts))
                for e in mine:
                    done.append(bm.faces.new((*e.verts, hub)))
    bmesh.ops.triangulate(bm, faces=done)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    print("## solas", len(rim), "bordas", len(done), "buracos")
    bm.to_mesh(obj.data)
    bm.free()


def main():
    folder = sys.argv[sys.argv.index("--preview") + 1] if "--preview" in sys.argv else ""
    obj = Q.load("troll")
    half(obj)
    soles(obj)
    B.JOINTS[NAME] = J
    rig = B.Biped(NAME, [v.co for v in obj.data.vertices], None)
    arm = Q.build(obj, rig.bones)
    B.skin(obj, arm, rig)
    fore = {g.index for g in obj.vertex_groups if g.name.startswith("fore")}
    skin = [is_skin(v.co, sum(g.weight for g in v.groups if g.group in fore)) for v in obj.data.vertices]
    paint(obj, skin)
    J["arm"] = lengthen(obj)
    H = rig.H
    obj.modifiers.clear()
    obj.parent = None
    bpy.data.objects.remove(arm, do_unlink=True)
    rig = Yeti(NAME, [v.co for v in obj.data.vertices], None)
    rig.mob = "troll"                    # poses de bicho grande, com os dois braços
    assert abs(rig.H - H) < .01
    arm = Q.build(obj, rig.bones)

    m, g = K.Mesh(), K.Mesh()
    fur(m, obj, skin)
    for s in (1, -1):
        path = K.spline([(.22, -.92, 3.20), (.50, -.88, 3.36), (.80, -.94, 3.60), (.93, -1.12, 3.92), (.84, -1.36, 4.16)], 18)
        rad = [(.150 * (1 - .93 * (i / 17) ** 1.5)) * (1 + .07 * (i % 2)) for i in range(18)]
        m.tube([V((x * s, y, z)) for x, y, z in path], rad, 9, lambda u, t: mixc(mixc(hexc("2b3f5c"), hexc("6f97b8"), u + t * .15), hexc("d9f3ff"), sm(.62, 1, u)), lambda u: {"head": 1.})
        at = front(obj, .185 * s, 2.93)
        print("## olho", at)
        g.blob(at + V((0, .012, 0)), lambda d: V((d.x * .062, d.y * .035, d.z * .040 + .016 * d.x * s)), lambda d: mixc(hexc("38c8ff"), (1, 1, 1), sm(.80, .95, -d.y)), {"head": 1.}, 14, 10)
    extra, glow = m.object("pelo"), g.object("glow")
    K.attach(obj, arm)
    K.attach(glow, arm)
    bpy.ops.object.select_all(action="DESELECT")
    for o in (extra, obj):
        o.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.join()
    obj.name = obj.data.name = NAME
    table = {**B.clips("troll"), "windup_aim": ("windup_aim", 1.0, False), "attack_aim": ("attack_aim", .85, False),
             "windup_roar": ("windup_roar", 1.25, False), "attack_roar": ("attack_roar", 1.45, False)}
    Q.bake(arm, table, lambda pose, t: getattr(rig, pose)(t), {"body"})
    Q.export(NAME)
    print("## OK", NAME, len(obj.data.vertices), "vértices", sum(len(p.vertices) - 2 for p in obj.data.polygons), "triângulos")
    if folder:
        K.sheet(arm, table, folder, "yeti", (0, -.2, 2.0), 5.4, only=("windup_roar", "attack_roar"))


if __name__ == "__main__":
    main()

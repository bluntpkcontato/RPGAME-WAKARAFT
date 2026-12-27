"""Pássaros de ambiente: gaivota, pombo e gralha-azul, cada um em duas malhas (voando e pousado).

    blender -b --factory-startup -P tools/blender/birds.py -- [gull pigeon jay] [--preview pasta]

Frente = +Y (vira -Z no Godot), direita = +X, metros. Cor por vértice. Não há esqueleto: a pose é
feita em shaders/bird.gdshaderinc, que lê no UV de cada vértice a peça (UV.x) e o peso (UV.y):
0 corpo, 1 asa, 2 cabeça, 3 perna. As juntas vão para assets/world/birds/birds.json.
"""
import bpy, json, math, pathlib, sys
from mathutils import Vector as V

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/world/birds"
TAU = math.tau
BODY, WING, HEAD, LEG = 0, 1, 2, 3


def rgb(h):
    c = [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return tuple(x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4 for x in c)


def mix(a, b, t):
    t = max(0., min(1., t))
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def sm(a, b, x):
    t = max(0., min(1., (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def spline(pts, n):
    out, last = [], len(pts) - 1
    for i in range(n):
        x = i / (n - 1) * last
        k = min(int(x), last - 1); t = x - k
        q = [pts[max(0, min(last, k + j))] for j in (-1, 0, 1, 2)]
        out.append(tuple(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3) for a, b, c, d in zip(*q)))
    return out


class Mesh:
    def __init__(self):
        self.p, self.f, self.c, self.w = [], [], [], []

    def rings(self, rings, color, tag, caps=True):
        """rings = lista de anéis (listas de pontos); color(i, k, p); tag(i, p) = (peça, peso)."""
        base, n = len(self.p), len(rings[0])
        for i, ring in enumerate(rings):
            for k, p in enumerate(ring):
                self.p.append(V(p)); self.c.append(color(i, k, p)); self.w.append(tag(i, p))
        for i in range(len(rings) - 1):
            for k in range(n):
                j = (k + 1) % n
                self.f.append((base + i * n + k, base + i * n + j, base + (i + 1) * n + j, base + (i + 1) * n + k))
        if caps:
            self.f.append(tuple(base + k for k in reversed(range(n))))
            self.f.append(tuple(base + (len(rings) - 1) * n + k for k in range(n)))

    def tube(self, pts, radii, sides, color, tag, flat=1.0):
        rings = []
        for i, p in enumerate(pts):
            d = (V(pts[min(i + 1, len(pts) - 1)]) - V(pts[max(i - 1, 0)])).normalized()
            a = d.cross(V((0, 0, 1)) if abs(d.z) < .9 else V((0, 1, 0))).normalized(); b = a.cross(d)
            rings.append([V(p) + (a * math.cos(TAU * k / sides) + b * math.sin(TAU * k / sides) * flat) * radii[i] for k in range(sides)])
        self.rings(rings, color if callable(color) else (lambda i, k, p: color), lambda i, p: tag)

    def ball(self, at, r, color, tag, squash=(1, 1, 1), seg=10):
        rings = []
        for i in range(1, 7):
            a = math.pi * i / 7
            rings.append([V(at) + V((math.sin(a) * math.cos(TAU * k / seg) * squash[0], math.sin(a) * math.sin(TAU * k / seg) * squash[1], -math.cos(a) * squash[2])) * r for k in range(seg)])
        self.rings(rings, lambda i, k, p: color, lambda i, p: tag)

    def feather(self, root, way, normal, length, width, base, tip, tag, tip_from=.6, thick=.008, droop=0., blunt=.45, edge=None):
        """Pena: lâmina fechada, com nervura saliente e ponta arredondada."""
        d = V(way).normalized(); n = V(normal); n = (n - d * n.dot(d)).normalized(); s = d.cross(n)
        rings, st = [], [(0, .6), (.4, .96), (.78, .95), (.94, blunt + .14), (1., blunt * .5)]
        for t, w in st:
            c = V(root) + d * length * t - n * droop * t * t * length
            h = width * .5 * w
            e = n * thick * (1.1 - .7 * t)       # topo quase plano e beirada fina: pena, não salsicha
            rings.append([c - s * h, c - s * h * .72 + e * .55, c + e * .75, c + s * h * .72 + e * .55, c + s * h, c - e * .45])

        def paint(i, k, p):
            c = mix(base, tip, sm(tip_from - .12, tip_from + .12, st[i][0]))
            return mix(c, edge, .8) if edge and k in (0, 4) else c
        self.rings(rings, paint, lambda i, p: tag if not callable(tag) else tag(p))

    def build(self, name, scale):
        me = bpy.data.meshes.new(name)
        me.from_pydata([p * scale for p in self.p], [], self.f)
        col = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        for i, c in enumerate(self.c):
            col.data[i].color = (*c, 1)
        uv = me.uv_layers.new(name="UVMap")
        for loop in me.loops:
            part, weight = self.w[loop.vertex_index]
            uv.data[loop.index].uv = (part / 4 + .125, 1 - weight)
        me.color_attributes.active_color = col
        me.validate()
        import bmesh
        bm = bmesh.new(); bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        for f in bm.faces:
            f.smooth = True
        bm.to_mesh(me); bm.free()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


# (y, z, meia largura, meia altura) do rabo ao bico; mesma ordem nas duas poses
REST = [(-.42, .345, .03, .025), (-.31, .365, .095, .085), (-.13, .405, .158, .148), (.05, .46, .178, .172), (.175, .545, .142, .142),
        (.235, .645, .102, .104), (.28, .735, .104, .104), (.335, .765, .084, .082), (.385, .762, .036, .038)]
FLY = [(-.42, .015, .03, .022), (-.31, .01, .092, .07), (-.13, -.005, .15, .125), (.05, -.012, .165, .142), (.19, .0, .128, .122),
       (.29, .022, .096, .096), (.385, .042, .098, .098), (.45, .045, .08, .078), (.50, .038, .036, .036)]

SPECIES = {
    "gull": {
        "scale": .86, "fat": .94, "head": .96, "span": 1.16, "chord": .27, "reach": .56, "point": .9, "tail": .22, "tail_w": .075, "leg": .30, "leg_r": .017,
        "beak": (.128, .032, .55), "beak_c": "#f0a81e", "beak_tip": "#d8402a", "leg_c": "#f09a5c", "web": True,
        "back": "#8fa3b8", "belly": "#fbfaf4", "head_c": "#ffffff", "covert": "#9db0c3", "covert2": "#8497ac", "flight": "#a9bac9", "flight_tip": "#f4f6f8",
        "prim": "#8296aa", "prim_tip": "#1f242e", "tail_c": "#ffffff", "tail_tip": "#ffffff", "eye": "#f6d765", "under": "#eef2f4"},
    "pigeon": {
        "scale": .60, "fat": 1.10, "head": .86, "span": .98, "chord": .31, "reach": .40, "point": .62, "tail": .27, "tail_w": .085, "leg": .24, "leg_r": .02,
        "beak": (.095, .024, .35), "beak_c": "#3b3a44", "beak_tip": "#26252c", "leg_c": "#e0523f", "web": False,
        "back": "#8d9bb0", "belly": "#a3aec0", "head_c": "#55637e", "covert": "#a9b6c8", "covert2": "#b4c0d0", "flight": "#98a6ba", "flight_tip": "#39404f",
        "prim": "#7f8da3", "prim_tip": "#333a49", "tail_c": "#76849b", "tail_tip": "#262c39", "eye": "#f2762a", "under": "#d5dce6"},
    "jay": {
        "scale": .64, "fat": .92, "head": 1.12, "span": .96, "chord": .31, "reach": .38, "point": .5, "tail": .46, "tail_w": .085, "leg": .27, "leg_r": .018,
        "beak": (.145, .042, .3), "beak_c": "#23222b", "beak_tip": "#15141b", "leg_c": "#2a2933", "web": False,
        "back": "#2f6fd6", "belly": "#4b93ea", "head_c": "#1b1b28", "covert": "#3f86ea", "covert2": "#2c69cf", "flight": "#2559bd", "flight_tip": "#163a8a",
        "prim": "#2152b2", "prim_tip": "#122a63", "tail_c": "#2f74dc", "tail_tip": "#173f96", "eye": "#e9b23c", "under": "#5c9ae6"},
}


def body(m, sp, rows, paint, neck_u):
    n, sides = 24, 16
    raw = [(y, z, a * (sp["head"] if i >= 5 else sp["fat"]), b * (sp["head"] if i >= 5 else sp["fat"])) for i, (y, z, a, b) in enumerate(rows)]
    fine = spline(raw, n)
    rings = []
    for i, (y, z, a, b) in enumerate(fine):
        p, q = fine[max(i - 1, 0)], fine[min(i + 1, n - 1)]
        d = V((0, q[0] - p[0], q[1] - p[1])).normalized(); up = V((0, -d.z, d.y))
        rings.append([V((0, y, z)) + V((1, 0, 0)) * math.cos(TAU * k / sides) * a + up * math.sin(TAU * k / sides) * b for k in range(sides)])
    m.rings(rings, lambda i, k, p: paint(i / (n - 1), math.sin(TAU * k / sides), abs(math.cos(TAU * k / sides))),
            lambda i, p: (HEAD, sm(neck_u - .13, neck_u + .10, i / (n - 1))))
    return fine


def paint_for(name, sp):
    back, belly, head = rgb(sp["back"]), rgb(sp["belly"]), rgb(sp["head_c"])

    def gull(u, up, side):
        return mix(mix(mix(belly, rgb("#d3dbe2"), sm(-.2, -.95, up) * .5), back, sm(.15, .5, up)), head, max(sm(.52, .62, u), sm(.12, .04, u)))

    def pigeon(u, up, side):
        c = mix(mix(belly, rgb("#7f8ca3"), sm(-.3, -1, up) * .5), back, sm(-.1, .6, up))
        c = mix(c, rgb("#e9edf2"), sm(.24, .14, u) * sm(.1, .6, up))            # uropígio claro
        c = mix(c, rgb("#8a4fa8"), sm(.44, .52, u))                              # colar que muda de cor
        c = mix(c, rgb("#2fa08a"), sm(.54, .61, u))
        return mix(c, head, sm(.66, .72, u))

    def jay(u, up, side):
        c = mix(belly, back, sm(-.2, .5, up))
        bib = sm(.44, .54, u - .09 * max(up, 0) + .07 * max(-up, 0))             # capuz preto que desce no peito
        return mix(c, head, bib)
    return {"gull": gull, "pigeon": pigeon, "jay": jay}[name]


def head_bits(m, sp, name, end, rise):
    """Bico, olhos e topete. `end` = última seção do corpo (y, z)."""
    y, z = end; h = sp["head"]; tag = (HEAD, 1.)
    L, r, hook = sp["beak"]; col, tip = rgb(sp["beak_c"]), rgb(sp["beak_tip"])
    top = [V((0, y - .035, z + .006)), V((0, y + L * .35, z + .008)), V((0, y + L * .75, z - .002)), V((0, y + L, z - r * (.5 + hook)))]
    m.tube(top, [r * 1.25, r * 1.0, r * .66, r * .10], 8, lambda i, k, p: tip if i == 3 or (i == 2 and name != "gull") else col, tag, .85)
    low = [V((0, y - .03, z - r * .62)), V((0, y + L * .4, z - r * .66)), V((0, y + L * .8, z - r * .72))]
    m.tube(low, [r * .9, r * .72, r * .12], 6, lambda i, k, p: mix(tip if name == "gull" and i else col, (0, 0, 0), .25), tag, .7)
    if name == "pigeon":
        for s in (-1, 1):
            m.ball((s * .012, y + .018, z + .026), .021, rgb("#f7f4ee"), tag, (.9, 1.35, .8), 8)
    ey, ez, ex = y - .098, z + .024, .083 * h
    for s in (-1, 1):
        if name == "gull":
            m.ball((s * (ex - .006), ey, ez), .0285, rgb("#d8442c"), tag, (.6, 1, 1))
        elif name == "pigeon":
            m.ball((s * (ex - .006), ey, ez), .033, rgb("#c9d2dd"), tag, (.6, 1, 1))
        else:
            m.ball((s * (ex - .006), ey, ez), .034, rgb("#3a4d8c"), tag, (.6, 1, 1))
        m.ball((s * ex, ey, ez), .027, rgb(sp["eye"]), tag, (.72, 1, 1))
        m.ball((s * (ex + .010), ey + .002, ez), .018, rgb("#08080c"), tag, (.72, 1, 1))
        m.ball((s * (ex + .021), ey + .008, ez + .009), .0065, (1, 1, 1), tag, (.7, 1, 1), 6)
    if name == "jay":
        for i, (dy, ln, lean) in enumerate([(-.035, .070, .55), (-.055, .100, .05), (-.080, .125, -.45), (-.110, .135, -.95), (-.145, .125, -1.7)]):
            for s in (0, -1, 1):
                m.feather((s * .026, y + dy, z + .058 * h - abs(s) * .012 + rise), (s * .16, lean, 1), (1, 0, 0) if s == 0 else (s, .8, 0), ln * (1 if s == 0 else .78), .058, rgb("#1b1b28"), rgb("#2b4796"), tag, .75, .012, 0, .25)


def tail(m, sp, at, way, up, spread):
    n = 7
    for i in sorted(range(n), key=lambda i: -abs(i - 3)):
        k = (i - 3) / 3
        d = V(way) + V((k * spread, 0, 0))
        m.feather(V(at) + V((k * .035, 0, .006 * (1 - abs(k)))) , d, up, sp["tail"] * (1 - .10 * abs(k)) + .10, sp["tail_w"], rgb(sp["tail_c"]), rgb(sp["tail_tip"]), (BODY, 0.), .72, .009, 0, .6)


def leg(m, sp, hip, s, drop):
    x, y, z = hip; col = rgb(sp["leg_c"]); dark = mix(col, (0, 0, 0), .35); r = sp["leg_r"]; tag = (LEG, 1.)
    thigh = rgb(sp["belly"])
    m.tube([(s * x * .85, y + .01, z + .07), (s * x, y + .012, z), (s * x, y - .012, z - drop * .30)], [.062, .050, .020], 8, thigh, tag)
    foot = z - drop
    m.tube([(s * x, y - .010, z - drop * .22), (s * x, y - .024, z - drop * .5), (s * x, y, foot + r * .9)], [r, r * .95, r * 1.1], 6, col, tag)
    for a in (-.52, 0, .52):
        d = V((math.sin(a), math.cos(a), 0)); L = .105 if a == 0 else .092
        o = V((s * x, y, foot + r * .75))
        m.tube([o, o + d * L * .55 + V((0, 0, r * .15)), o + d * L + V((0, 0, -r * .35))], [r * .95, r * .75, r * .28], 6, lambda i, k, p: dark if i == 2 else col, tag)
    o = V((s * x, y, foot + r * .75))
    m.tube([o, o + V((0, -.05, -r * .3))], [r * .8, r * .25], 5, dark, tag)
    if sp["web"]:
        ring = lambda dz: [o + V((0, 0, dz)), o + V((math.sin(-.52) * .08, math.cos(.52) * .08, dz * .5)), o + V((0, .092, dz * .5)), o + V((math.sin(.52) * .08, math.cos(.52) * .08, dz * .5))]
        m.rings([ring(-.006), ring(.005)], lambda i, k, p: mix(col, (1, 1, 1), .12), lambda i, p: tag)


def fly(name, sp):
    m = Mesh()
    fine = body(m, sp, FLY, paint_for(name, sp), .56)
    head_bits(m, sp, name, (fine[-1][0], fine[-1][1]), 0)
    tail(m, sp, (0, -.36, .022), (0, -1, .02), (0, 0, 1), .42)
    span, chord, reach = sp["span"], sp["chord"], sp["reach"]
    sh, wr, ht = V((.095, .13, .055)), V((span * .44, .205, .062)), V((span * .63, .150, .058))
    cov, cov2, fl, flt, pr, prt = (rgb(sp[k]) for k in ("covert", "covert2", "flight", "flight_tip", "prim", "prim_tip"))
    for s in (-1, 1):
        f = lambda p: V((p.x * s, p.y, p.z)); tag = (WING, 1.)
        up = V((0, 0, 1))
        for i in range(8):                       # secundárias
            t = (i + .3) / 8
            o = sh.lerp(wr, t) + V((0, -.03, -.008 + .0016 * i))
            m.feather(f(o), (s * .10 * t, -1, 0), up, chord * (1.12 - .10 * t), .088, fl, mix(fl, flt, 1 if name != "jay" else .8), tag, .78, .008, .05)
        for i in range(8):                       # primárias, em leque até a ponta
            t = i / 7
            o = wr.lerp(ht, t) + V((0, -.02, -.004 + .0016 * i))
            a = math.radians(-82 + (72 if sp["point"] < .8 else 63) * t ** 1.05)
            ln = chord * 1.0 + (reach * (1.0 if sp["point"] > .8 else .92 - .12 * max(0, t - .75) * 4) - chord) * t ** .8
            black = sm(.0, .6, t) if name == "gull" else 1
            m.feather(f(o), (s * math.cos(a), math.sin(a), 0), up, ln, .092 - .022 * t, pr, mix(pr, prt, max(black, .15)), tag, .62 - .25 * t if name == "gull" else .55, .008, .04, .32 + .15 * (1 - t))
        if name == "gull":                      # pérolas brancas nas pontas
            pass
        for row, (n, back, ln, w, c) in enumerate([(10, -.045, chord * .56, .098, cov2), (10, -.012, chord * .34, .088, cov)]):
            for i in range(n):
                t = (i + .2) / (n - .6)
                k = t * 1.45
                o = (sh.lerp(wr, k) if k < 1 else wr.lerp(ht, (k - 1) / .5)) + V((0, back, .008 + .008 * row + .001 * i))
                a = math.radians(-90 + max(0, k - .8) * 62)
                tipc = mix(c, (1, 1, 1), .16)
                if name == "pigeon" and k < 1.0 and row == 0:
                    tipc = rgb("#2b3240")        # as duas faixas escuras do pombo
                if name == "jay" and row == 0:
                    tipc = rgb("#7fc0ff")
                m.feather(f(o), (s * math.cos(a), math.sin(a), -.03), up, ln, w, c, tipc, tag, .60 if name == 'pigeon' else .74, .010, .04, .6)
        edge = [f(p) for p in (sh + V((-.05, .0, -.004)), sh.lerp(wr, .5) + V((0, .006, .004)), wr + V((0, .004, 0)), ht, ht + V((.07, -.035, 0)))]
        m.tube(edge, [.052, .042, .034, .024, .007], 8, lambda i, k, p: mix(cov, rgb(sp["belly"]), .25), tag, .62)
        leg(m, sp, (.062, -.12, -.095), s, sp["leg"] * .72)
    return m, {"shoulder": [.10, .055], "wrist": span * .44, "neck": [.22, .0], "hip": [-.12, -.07]}


def rest(name, sp):
    m = Mesh()
    lift = sp["leg"] - .30                       # perna curta ou comprida muda a altura do corpo inteiro
    rows = [(y, z + lift, a, b) for y, z, a, b in REST]
    fine = body(m, sp, rows, paint_for(name, sp), .56)
    head_bits(m, sp, name, (fine[-1][0], fine[-1][1]), 0)
    tail(m, sp, (0, -.35, .36 + lift), (0, -1, -.16), (0, -.16, 1), .10)
    cov, cov2, fl, flt, pr, prt = (rgb(sp[k]) for k in ("covert", "covert2", "flight", "flight_tip", "prim", "prim_tip"))

    def skin(y, z, out):
        row = min(fine, key=lambda r: abs(r[0] - y) + (9 if r[1] > .62 + lift else 0))
        k = (z - row[1]) / max(row[3], .02)
        return row[2] * math.sqrt(max(.10, 1 - min(1, k * k) * .9)) + out
    for s in (-1, 1):
        tag = (BODY, 0.)

        def quill(y, z, ln, w, base, tipc, out, slope, tf=.7, blunt=.5, edge=None):
            x0 = skin(y, z, out); y1 = y - ln * .9
            x1 = skin(y1, z - slope * ln * .5, out) if y1 > -.30 else .034 + out * .4
            n = V((s, 0, .30 + max(0, (z - .43 - lift)) * 5))
            m.feather((s * x0, y, z), (s * (x1 - x0) / ln, -1, -slope), n, ln, w, base, tipc, tag, tf, .012, 0, blunt, edge)
        # ombro cheio: base da asa dobrada
        ring = spline([(.165, .535, .016, .035), (.10, .515, .032, .095), (-.04, .470, .036, .122), (-.18, .430, .030, .098), (-.30, .400, .014, .045)], 9)
        rings = []
        for y, z, a, b in ring:
            z += lift; x = skin(y, z, -.012)
            rings.append([V((s * (x + math.cos(TAU * k / 10) * a - math.sin(TAU * k / 10) * b * .32), y, z + math.sin(TAU * k / 10) * b)) for k in range(10)])
        m.rings(rings, lambda i, k, p: mix(cov2, cov, .5), lambda i, p: tag)
        for i in range(4):                       # primárias cruzando sobre o rabo
            c = mix(pr, prt, 1 if name != "jay" else .7)
            quill(-.13 - .02 * i, .412 + .013 * i + lift, .38 - .045 * i + (.07 if name == "gull" else 0) - (.02 if name == "jay" else 0), .062, c, prt, .022 + .004 * i, .13, .4, .28, mix(prt, (1, 1, 1), .75) if name == "gull" else None)
        for i in range(5):                       # secundárias
            quill(-.02 - .012 * i, .392 + .033 * i + lift, .27 - .012 * i, .072, fl, flt if name != "gull" else rgb("#f7f9fa"), .026 + .003 * i, .12 + .05 * i, .62 if name == 'pigeon' else .80)
        for i in range(5):                       # coberteiras grandes
            tipc = {"pigeon": rgb("#2b3240"), "jay": rgb("#7fc0ff")}.get(name, mix(cov2, (1, 1, 1), .25))
            quill(.055 - .004 * i, .412 + .036 * i + lift, .185, .072, cov2, tipc, .034 + .002 * i, .12 + .07 * i, .62 if name == 'pigeon' else .80, .6)
        for i in range(4):                       # coberteiras pequenas
            tipc = mix(cov, (1, 1, 1), .22)
            quill(.125 - .002 * i, .452 + .036 * i + lift, .135, .070, cov, tipc, .036, .16 + .07 * i, .82, .6)
        leg(m, sp, (.072, -.02, sp["leg"]), s, sp["leg"])
    return m, {"neck": [.17, .53 + lift], "hip": [-.02, sp["leg"] + .02]}


def shot(obs, path, d, at, size, res=(700, 520)):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading; sh.light, sh.color_type, sh.show_cavity, sh.show_object_outline = "STUDIO", "VERTEX", True, True
    sc.view_settings.view_transform = "Standard"; sc.render.resolution_x, sc.render.resolution_y = res
    if sc.world is None:
        sc.world = bpy.data.worlds.new("w")
    sc.world.color = (.20, .30, .18)
    cam = sc.camera
    if cam is None:
        cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam
        cam.data.type = "ORTHO"
    cam.data.ortho_scale = size
    d = V(d).normalized(); cam.location = V(at) + d * 8; cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    for o in sc.collection.objects:
        if o.type == "MESH":
            o.hide_render = o not in obs
    sc.render.filepath = path; bpy.ops.render.render(write_still=True)


args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
preview = args[args.index("--preview") + 1] if "--preview" in args else None
bpy.ops.wm.read_factory_settings(use_empty=True)
OUT.mkdir(parents=True, exist_ok=True)
table = OUT / "birds.json"
rigs = json.loads(table.read_text()) if table.exists() else {}
mat = bpy.data.materials.new("bird")
for name in [a for a in args if a in SPECIES] or list(SPECIES):
    sp = SPECIES[name]; k = sp["scale"]; rigs[name] = {}
    for pose, make in (("fly", fly), ("rest", rest)):
        m, joints = make(name, sp)
        ob = m.build(f"{name}_{pose}", k); ob.data.materials.append(mat)
        rigs[name][pose] = {j: [round(x * k, 4) for x in v] if isinstance(v, list) else round(v * k, 4) for j, v in joints.items()}
        bpy.ops.object.select_all(action="DESELECT"); ob.select_set(True); bpy.context.view_layer.objects.active = ob
        bpy.ops.export_scene.gltf(filepath=str(OUT / f"{name}_{pose}.glb"), export_format="GLB", use_selection=True, export_yup=True,
                                  export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_materials="PLACEHOLDER")
        print(f"## {name}_{pose} tris={len(ob.data.polygons)} dims={[round(v, 2) for v in ob.dimensions]}")
        if preview:
            at = (0, 0, .4 * k) if pose == "rest" else (0, -.05, 0)
            for i, d in enumerate(((1, .05, .15), (.75, 1, .55), (-.6, -1, .9), (0, 0.01, 1))):
                shot([ob], f"{preview}/{name}_{pose}_{i}.png", d, at, (1.35 if pose == "rest" else 2.5) * k)
table.write_text(json.dumps(rigs, indent=1))

"""Guarnição do Forte Caído: soldado e comandante congelados.

Corpo, esqueleto e animações do Saqueador (hood_raider.glb), caveira do Mago Esqueleto e,
por cima, elmo, ombreiras, escudo, capa e gelo modelados aqui. Tudo em cor de vértice.

    blender -b -P tools/blender/fort_guard.py -- frost_guard|frost_commander [--preview pasta]
"""
import bpy, bmesh, math, random, sys, pathlib
from mathutils import Vector as V, Matrix
HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import beast_kit as K
import quadruped_rig as Q
from beast_kit import hexc, mixc, sm, TAU

ROOT = HERE.parents[1]
MOBS = ROOT / "assets" / "enemies" / "models"
IRON, IRON_L, IRON_D = hexc("8a9ab4"), hexc("d6e4f4"), hexc("4e5c76")
BRASS, BRASS_D = hexc("dba85a"), hexc("8e6636")
CLOTH, CLOTH_D = hexc("a8323f"), hexc("5a1c2a")
ICE, ICE_L = hexc("5fb4e6"), hexc("e2fbff")
SNOW = hexc("eef6ff")
rnd = random.Random(7)


def bring(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    new = [o for o in bpy.data.objects if o not in before]
    mesh = max((o for o in new if o.type == "MESH"), key=lambda o: len(o.data.vertices))
    rig = next((o for o in new if o.type == "ARMATURE"), None)
    for o in new:
        if o is not mesh and o is not rig:
            bpy.data.objects.remove(o, do_unlink=True)
    return mesh, rig


def colors(obj):
    """Cor da textura em cada ponto (em sRGB, como o jogo espera)."""
    me = obj.data
    uv = me.uv_layers.active.data
    images = []
    for m in me.materials:
        img = next((n.image for n in m.node_tree.nodes if n.type == "TEX_IMAGE"), None)
        images.append((img.size[0], img.size[1], img.pixels[:]) if img else None)
    out = [(.4, .4, .4)] * len(me.vertices)
    for p in me.polygons:
        src = images[p.material_index]
        c = sum((V(uv[i].uv) for i in p.loop_indices), V((0, 0))) / len(p.loop_indices)
        for i in p.loop_indices:
            u, v = V(uv[i].uv).lerp(c, .12)          # um pouco para dentro da face: não pega a cor do vizinho
            w, h, px = src
            k = (min(h - 1, int(v % 1 * h)) * w + min(w - 1, int(u % 1 * w))) * 4
            out[me.loops[i].vertex_index] = tuple(px[k:k + 3])
    return out


def split_faces(obj, cuts):
    """Mais pontos para a cor da pintura não borrar; cada face continua plana."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    if cuts:
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True)
    bm.to_mesh(obj.data)
    bm.free()


def frozen(c, p):
    """Verde vira pano gelado, couro vira ferro velho, pele vira osso; geada por cima."""
    r, g, b = c
    lum = .3 * r + .59 * g + .11 * b
    if g > r * 1.08 and g > b * 1.05:
        out = mixc(hexc("1d2740"), hexc("5f7ca6"), min(1, lum * 2.4))
    elif r > .50 and r > b * 1.35:
        out = mixc(hexc("7e8ba0"), hexc("dfe6ea"), min(1, lum * 1.3))
    elif r > b * 1.12:
        out = mixc(hexc("1f2532"), hexc("7d8799"), min(1, lum * 2.2))
    else:
        out = mixc(hexc("28324a"), hexc("aebdd2"), min(1, lum * 1.9))
    out = tuple(min(1, x * 1.12) for x in out)
    rime = sm(.66, 1.0, math.sin(p.x * 31 + p.z * 17) * .5 + math.sin(p.y * 23 - p.z * 29) * .5) * .55
    return mixc(out, SNOW, max(rime, .75 * sm(.20, .02, p.z)))


def paint(obj, cols):
    me = obj.data
    while me.color_attributes:
        me.color_attributes.remove(me.color_attributes[0])
    at = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    for i, c in enumerate(cols):
        at.data[i].color = (*c, 1)
    me.color_attributes.active_color = at
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    me.materials.clear()


def cut(obj, gone):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if gone(v)], context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()


def rigid(obj, bone):
    obj.vertex_groups.clear()
    obj.vertex_groups.new(name=bone).add(range(len(obj.data.vertices)), 1.0, "REPLACE")


def turn(m, at, prof, col, ws, sides=16, axis=V((0, 0, 1)), front=V((0, -1, 0)), squash=1.0, arc=None):
    """Peça torneada: prof = [(altura, raio)]; arc = (de, até) deixa aberta."""
    side = axis.cross(front).normalized()
    P, C, W, F = [], [], [], []
    if arc:
        prof = list(prof) + [(h, q - .010) for h, q in reversed(prof)] + [prof[0]]
    n = sides + (1 if arc else 0)
    a0, a1 = arc or (0, TAU)
    for i, (h, r) in enumerate(prof):
        for k in range(n):
            a = a0 + (a1 - a0) * k / sides
            p = at + axis * h + front * math.cos(a) * r + side * math.sin(a) * r * squash
            P.append(p); C.append(col(i / max(1, len(prof) - 1), a)); W.append(ws)
    for i in range(len(prof) - 1):
        for k in range(sides):
            j = k + 1 if arc else (k + 1) % n
            F.append((i * n + k, i * n + j, (i + 1) * n + j, (i + 1) * n + k))
    m.add(P, F, C, W)


def spike(m, at, way, long, r, ws, sides=5):
    """Lasca de gelo facetada."""
    d = way.normalized()
    m.tube([at - d * r, at + d * long * .25, at + d * long * .7, at + d * long], [r * .6, r, r * .7, r * .04], sides,
           lambda u, t: mixc(ICE, ICE_L, min(1, u * 1.1 + .35 * (int(t * sides) % 2))), lambda u: ws, cap=False)


def plate(m, pts, thick, col, ws, up):
    """Chapa grossa pelo contorno."""
    n = len(pts)
    c = sum(pts, V((0, 0, 0))) / n
    P = [p + up * thick for p in pts] + [p - up * thick for p in pts] + [c + up * thick * 1.5, c - up * thick * 1.5]
    F = []
    for i in range(n):
        j = (i + 1) % n
        F += [(i, j, n + j, n + i), (2 * n, j, i), (2 * n + 1, n + i, n + j)]
    m.add(P, F, [col(p) for p in P], [ws] * len(P))


def skull(rig, scale, at):
    """Caveira do mago, sem o chapéu."""
    obj, old = bring(MOBS / "skeleton_mage.glb")
    head = obj.vertex_groups["head"].index
    cols = colors(obj)
    keep = []
    for v in obj.data.vertices:
        w = sum(g.weight for g in v.groups if g.group == head)
        p = v.co
        bone = sum(cols[v.index]) / 3 > .30 or p.y < -.02
        keep.append(w > .5 and abs(p.x) < .175 and 1.145 < p.z < 1.475 and -.285 < p.y < .15 and bone)
    mine = [c for c, k in zip(cols, keep) if k]
    cut(obj, lambda v: not keep[v.index])
    ps = [v.co.copy() for v in obj.data.vertices]
    lo = V([min(p[i] for p in ps) for i in range(3)]); hi = V([max(p[i] for p in ps) for i in range(3)])
    mid = (lo + hi) / 2
    print("## caveira", len(ps), [round(x, 2) for x in lo], [round(x, 2) for x in hi])
    for v in obj.data.vertices:
        v.co = at + (v.co - mid) * scale
    paint(obj, [mixc(tuple(min(1, x * 1.35) for x in c), hexc("d6ecfa"), .34) for c in mine])
    rigid(obj, "head")
    bpy.data.objects.remove(old, do_unlink=True)
    return obj, (hi - lo) * scale


def main():
    name = next(a for a in sys.argv if a in ("frost_guard", "frost_commander"))
    folder = sys.argv[sys.argv.index("--preview") + 1] if "--preview" in sys.argv else ""
    boss = name == "frost_commander"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body, rig = bring(MOBS / "hood_raider.glb")
    for b in rig.pose.bones:
        b.custom_shape = None
    split_faces(body, 1)
    cols = colors(body)
    gone = lambda v: v.co.z > 1.445 or (v.co.z > 1.37 and v.co.y < -.06)
    kept = [c for c, v in zip(cols, body.data.vertices) if not gone(v)]
    cut(body, gone)
    paint(body, [frozen(c, v.co) for c, v in zip(kept, body.data.vertices)])
    H = V((0, .015, 1.515))
    head, size = skull(rig, .70 if not boss else .74, H)
    m, g = K.Mesh(), K.Mesh()
    hw, cw = {"head": 1.0}, {"chest": 1.0}
    iron = lambda u, a: mixc(mixc(IRON_D, IRON, u), IRON_L, .55 * max(0, math.cos(a * 2 + .6)) ** 3)
    brass = lambda u, a: mixc(BRASS_D, BRASS, .5 + .5 * math.cos(a * 3))
    r = size.x / 2 + .020
    brow = H.z + .062
    for s in (-1, 1):                     # brasa fria no fundo da órbita
        g.blob(V((s * size.x * .235, H.y - size.y * .345, H.z + .012)), lambda d: d * .021, lambda d: mixc(hexc("38c8ff"), (1, 1, 1), sm(.5, .95, -d.y)), hw)

    # --- elmo: casco, aba, nasal e protetor de nuca
    top = [(0, r * 1.06), (.045, r * 1.05), (.10, r * .93), (.145, r * .66), (.170, r * .30), (.176, .004)]
    turn(m, V((0, H.y, brow)), top, iron, hw, 18)
    turn(m, V((0, H.y, brow)), [(-.012, r * 1.05), (-.014, r * 1.14), (.018, r * 1.14), (.022, r * 1.05)], brass if boss else iron, hw, 18)
    m.tube([V((0, H.y - r * 1.08, brow + .11)), V((0, H.y - r * 1.12, brow + .02)), V((0, H.y - r * 1.16, brow - .045))], [.010, .013, .008], 4, iron, lambda u: hw)
    turn(m, V((0, H.y, brow)), [(-.155, r * 1.16), (-.08, r * 1.09), (0, r * 1.04)], iron, hw, 14, arc=(TAU * .26, TAU * .74))
    for k in range(5):                    # crista
        a = math.pi * (.16 + .17 * k)
        m.tube([V((0, H.y - r * 1.0 * math.cos(a), brow + .17 * math.sin(a))), V((0, H.y - r * 1.0 * math.cos(a + .5), brow + .17 * math.sin(a + .5) + .004))], [.013, .013], 4, brass, lambda u: hw)
    if boss:
        for s in (-1, 1):                 # chifres de gelo e coroa
            path = K.spline([(s * r * .85, H.y, brow + .05), (s * r * 1.7, H.y + .01, brow + .10), (s * r * 2.15, H.y - .01, brow + .24), (s * r * 1.95, H.y - .05, brow + .39)], 10)
            m.tube([V(p) for p in path], [.046 * (1 - .95 * (i / 9) ** 1.1) for i in range(10)], 7, lambda u, t: mixc(mixc(hexc("2d4a70"), ICE, u * 1.3), ICE_L, sm(.55, 1, u)), lambda u: hw)
        for k in range(7):
            a = (k - 3) * .36
            spike(m, V((math.sin(a) * r * 1.05, H.y - math.cos(a) * r * 1.05, brow + .015)), V((math.sin(a) * .35, -math.cos(a) * .35, 1)), .15 - abs(k - 3) * .022, .019, hw)
    else:
        for a, h in ((.9, .10), (1.5, .13), (2.3, .08)):
            spike(m, V((math.sin(a) * r * .8, H.y - math.cos(a) * r * .8, brow + .09)), V((math.sin(a), -math.cos(a), 1.1)), h, .021, hw)
    # barba de gelo pingando do queixo
    for k in range(5 if boss else 3):
        x = (k - (2 if boss else 1)) * .034
        spike(m, V((x, H.y - size.y * .36, H.z - size.z * .44)), V((x * .6, -.14, -1)), (.15 if boss else .08) - abs(x) * 1.1, .014, hw, 4)

    # --- gola de ferro e ombreiras em lâminas
    turn(m, V((0, .035, 1.345)), [(-.045, .200), (0, .165), (.045, .132), (.060, .140)], iron, cw, 18, squash=1.12)
    for s in (-1, 1):
        ws = {"armL" if s > 0 else "armR": .65, "chest": .35}
        at = V((s * .235, .03, 1.315))
        n_plate = 3 if boss else 2
        big = 1.14 if boss else .94
        out = V((s * .80, 0, .60)).normalized()
        for k in range(n_plate):
            q = at + V((s * .010 * k * big, 0, -.052 * k * big))
            turn(m, q, [(-.040 * big, .092 * big), (-.034 * big, .104 * big), (-.022 * big, .098 * big), (.016 * big, .082 * big), (.034 * big, .046 * big), (.040 * big, .003)],
                 (lambda u, a: mixc(iron(u, a), BRASS, .85 * (u < .3))) if k == 0 or boss else iron, ws, 14, axis=out, front=V((0, -1, 0)))
        for j in range(5 if boss else (3 if s < 0 else 1)):
            y = (j - 2) * .042
            spike(m, at + out * .045 * big + V((0, y, 0)), V((s * (.5 + .1 * j), y * 5, 1)), rnd.uniform(.10, .15) * (1.55 if boss else .9), .022 * big, ws)

    # --- cinturão, saiote de lâminas
    turn(m, V((0, .035, .955)), [(-.032, .172), (-.026, .184), (.026, .180), (.032, .166)], brass if boss else lambda u, a: mixc(hexc("2a2028"), hexc("5c4640"), u), {"body": 1.0}, 18, squash=1.14)
    m.blob(V((0, -.150, .955)), lambda d: V((d.x * .040, d.y * .018, d.z * .036)), lambda d: mixc(BRASS_D, BRASS, .5 - .5 * d.y), {"body": 1.0})
    for k in range(9 if boss else 7):
        n = 9 if boss else 7
        a = (k - (n - 1) / 2) * TAU / (n + 1.5)
        way = V((math.sin(a) * 1.14, -math.cos(a), 0))
        side = V((way.y, -way.x, 0)).normalized()
        c = V((0, .035, .925)) + way * .176
        leg = "upL" if way.x > .25 else ("upR" if way.x < -.25 else "body")
        long = .25 if boss else .16
        pts = [c - side * .050, c + side * .050, c + side * .060 + way * .045 - V((0, 0, long * .8)), c + way * .055 - V((0, 0, long)), c - side * .060 + way * .045 - V((0, 0, long * .8))]
        plate(m, pts, .008, lambda p, c=c: mixc(IRON_L, IRON_D, sm(0, long, c.z - p.z) * .8), {"body": .55, leg: .45} if leg != "body" else {"body": 1.0}, way)

    if boss:
        # peitoral com brasão e capa rasgada
        turn(m, V((0, .030, 1.02)), [(0, .158), (.08, .168), (.17, .186), (.25, .176), (.31, .135)], iron, {"chest": .7, "spine": .3}, 20, squash=1.18)
        plate(m, [V((x, -.170 - .012 * (1 - abs(x) / .07), z)) for x, z in ((-.062, 1.255), (.062, 1.255), (.062, 1.165), (0, 1.090), (-.062, 1.165))], .010, lambda p: BRASS, cw, V((0, -1, 0)))
        plate(m, [V((x, -.192, z)) for x, z in ((-.040, 1.238), (.040, 1.238), (.040, 1.172), (0, 1.118), (-.040, 1.172))], .006, lambda p: CLOTH, cw, V((0, -1, 0)))
        P, C, W, F = [], [], [], []
        cols_n, rows_n = 17, 9
        for i in range(rows_n):
            t = i / (rows_n - 1)
            for k in range(cols_n):
                u = k / (cols_n - 1) * 2 - 1
                half = .23 + .10 * t
                fold = math.sin(u * 13) * .018 * (.3 + t)
                drop = .98 * t * (1 - (.10 * abs(math.sin(k * 2.7)) + .05 * (k % 3)) * sm(.7, 1, t))
                P.append(V((u * half, .175 + .16 * t ** .8 - .11 * u * u * (1 - .3 * t) + fold, 1.355 - drop)))
                C.append(mixc(mixc(CLOTH, CLOTH_D, .35 + .4 * t + .35 * math.sin(u * 13)), SNOW, .7 * sm(.80, 1.0, t)))
                low = sm(.25, .9, t)
                W.append({"chest": 1 - low, "body": low} if low < 1 else {"body": 1.0})
        for i in range(rows_n - 1):
            for k in range(cols_n - 1):
                a, b, c, d = i * cols_n + k, i * cols_n + k + 1, (i + 1) * cols_n + k + 1, (i + 1) * cols_n + k
                F.append((a, b, c, d))
        n = len(P)
        back = [(d + n, c + n, b + n, a + n) for a, b, c, d in F]
        P += [p + V((0, .012, 0)) for p in P]
        rim = [i * cols_n for i in range(rows_n)] + [(rows_n - 1) * cols_n + k for k in range(1, cols_n)] + [i * cols_n + cols_n - 1 for i in range(rows_n - 2, -1, -1)]
        m.add(P, F + back + [(i, j, j + n, i + n) for i, j in zip(rim, rim[1:])], C + [mixc(c, CLOTH_D, .15) for c in C], W + W)
        for k in range(11):               # gola de pelo congelada
            a = TAU * (k / 10 - .5) * .62 + math.pi
            way = V((math.sin(a) * 1.15, -math.cos(a), 0))
            for j in range(3):
                K.tuft(m, V((0, .035, 1.36)) + way * (.150 + .02 * j), way + V((0, 0, .35 - .5 * j)), .11, .034, hexc("9fb4cc"), SNOW, cw, V((0, 0, -.4)))
    parts = [body, head]

    # --- espada na mão direita
    hand = V((-.362, -.045, .745))
    aim = V((0, -.86, -.50)).normalized()
    hw2 = {"foreR": 1.0}
    if boss:                              # a mesma espada que o baú entrega
        blade, _ = bring(ROOT / "assets" / "weapons" / "garrison_blade.glb")
        cl = [mixc(c, (1, 1, 1), .10) for c in colors(blade)]
        lit = blade.data.materials.find(next(x.name for x in blade.data.materials if "Glow" in x.name))
        blade.data.transform(blade.matrix_world)
        blade.matrix_world = Matrix()
        blade.parent = None
        raw = [v.co.copy() for v in blade.data.vertices]
        # o GLB sai em eixos do jogo sem conversão: a importação gira; acha o eixo comprido
        span = [max(p[i] for p in raw) - min(p[i] for p in raw) for i in range(3)]
        ax = span.index(max(span)); wide = sorted(range(3), key=lambda i: -span[i])[1]; thin = 3 - ax - wide
        lo, hi = min(p[ax] for p in raw), max(p[ax] for p in raw)
        near_lo = max(abs(p[wide]) for p in raw if p[ax] < lo + .03 * (hi - lo))
        tip_low = near_lo < max(abs(p[wide]) for p in raw if p[ax] > hi - .03 * (hi - lo))
        k = 1.12
        across = V((0, 0, 1)) - aim * aim.z
        across.normalize()
        flat = aim.cross(across)
        for v, p in zip(blade.data.vertices, raw):
            along = (p[ax] - lo) if tip_low else (hi - p[ax])      # 0 = ponta
            back = (hi - lo) - along                               # 0 = pomo
            v.co = hand + (aim * (back - .20) + across * p[wide] + flat * p[thin]) * k
        glowing = {i for f in blade.data.polygons if f.material_index == lit for i in f.vertices}
        paint(blade, [mixc(hexc("2fb8ff"), ICE_L, .45) if i in glowing else c for i, c in enumerate(cl)])
        rigid(blade, "foreR")
        parts.append(blade)
    else:
        up = V((1, 0, 0)).cross(aim).normalized()
        rows = [(.07, .030), (.09, .034), (.42, .030), (.56, .024), (.64, .002)]
        P, C, W, F = [], [], [], []
        for d, w in rows:
            for q in (up * w, V((.010, 0, 0)), up * -w, V((-.010, 0, 0))):
                P.append(hand + aim * d + q); C.append(IRON_L if abs(q.x) < .001 else mixc(IRON, IRON_L, .45)); W.append(hw2)
        for i in range(len(rows) - 1):
            for k in range(4):
                j = (k + 1) % 4
                F.append((i * 4 + k, i * 4 + j, i * 4 + 4 + j, i * 4 + 4 + k))
        m.add(P, F, C, W)
        m.tube([hand - aim * .10, hand + aim * .06], [.015, .015], 6, lambda u, t: hexc("4a2c30"), lambda u: hw2)
        m.blob(hand - aim * .115, lambda d: d * .024, lambda d: BRASS, hw2)
        m.tube([hand + aim * .062 - up * .085, hand + aim * .068, hand + aim * .062 + up * .085], [.013, .018, .013], 6, lambda u, t: BRASS, lambda u: hw2)
        for d, s in ((.16, 1), (.27, -1), (.36, 1)):
            spike(m, hand + aim * d + up * s * .018, aim * .8 + up * s * .7, .075, .014, hw2, 4)
        # escudo redondo no antebraço esquerdo
        lw = {"foreL": 1.0}
        c = V((.395, -.02, .90))
        ax = V((.93, -.34, .05)).normalized()
        wood = lambda u, a: mixc(hexc("2d3a55"), hexc("5b76a2"), (.5 + .5 * math.sin(a * 2)) * .8) if int((a / TAU) * 4) % 2 else mixc(CLOTH_D, CLOTH, .8)
        turn(m, c, [(-.012, .02), (-.016, .215), (.010, .222), (.022, .190), (.034, .100), (.036, .075)], wood, lw, 20, axis=ax, front=V((0, 0, 1)))
        turn(m, c, [(-.020, .200), (-.020, .236), (.020, .234), (.026, .200)], iron, lw, 20, axis=ax, front=V((0, 0, 1)))
        turn(m, c, [(.030, .078), (.056, .060), (.074, .030), (.080, .002)], brass, lw, 12, axis=ax, front=V((0, 0, 1)))
        low = V((0, 0, -1)); wide = ax.cross(low).normalized()
        for k in range(6):
            a = (k - 2.5) * .24
            spike(m, c + (low * math.cos(a) + wide * math.sin(a)) * .222, low * 1.0 + wide * a * .3, rnd.uniform(.07, .15), .015, lw, 4)

    parts.append(m.object("armadura"))
    glow = g.object("glow")
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.parent = None
        o.modifiers.clear()
        o.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    body.name = body.data.name = name
    K.attach(body, rig)
    K.attach(glow, rig)
    for a in list(bpy.data.armatures):
        if a is not rig.data:
            bpy.data.armatures.remove(a)
    mine = {st.action for tr in rig.animation_data.nla_tracks for st in tr.strips}
    for a in list(bpy.data.actions):
        if a not in mine:
            bpy.data.actions.remove(a)
    tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
    if folder:
        clips = {t.name: (0, 0, t.name in ("idle", "walk", "run")) for t in rig.animation_data.nla_tracks}
        print("## clipes", list(clips))
        K.sheet(rig, clips, folder, name, (0, -.05, .95), 2.5, only=("walk", "attack", "attack_sweep"))
    else:
        Q.export(name)
    print("## OK", name, len(body.data.vertices), "vértices", tris, "triângulos")


if __name__ == "__main__":
    main()

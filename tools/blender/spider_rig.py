"""Aranha peçonhenta: modelada, pintada (cor de vértice), com esqueleto e animações.

    blender -b -P tools/blender/spider_rig.py -- [--preview pasta]     -> assets/enemies/models/spider.glb

Frente = -Y, esquerda = +X. As patas são resolvidas por IK, em dois grupos alternados
(E1 D2 E3 D4 / D1 E2 D3 E4), como aranha de verdade: sempre quatro no chão.
"""
import bpy, sys, math, random, pathlib
from mathutils import Vector as V, Matrix, Quaternion
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import quadruped_rig as Q

TAU = math.tau
rnd = random.Random(7)
hexc = lambda h: tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
SHELL, DARK, EDGE = hexc("46305f"), hexc("1f162c"), hexc("8064a6")
BAND, HAIR, BELLY = hexc("d0913c"), hexc("5a4870"), hexc("6b4a35")
VENOM, MARK, IVORY = hexc("8dff5a"), hexc("b6f23c"), hexc("d9c9a0")
EYE, EYE2 = hexc("ff3a22"), hexc("ff8a2a")
mixc = lambda a, b, t: tuple(x + (y - x) * max(0., min(1., t)) for x, y in zip(a, b))
sm = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(max(0., min(1., (x - a) / (b - a))))

BODY = V((0, 0, .56))
HIP = [(.17, -.24), (.21, -.11), (.21, .03), (.17, .15)]                 # x, y de cada pata (lado esquerdo)
FOOT = [(.66, -.98), (.98, -.40), (.98, .30), (.68, .92)]
SEG = [(.50, .56, .44), (.47, .52, .42), (.47, .52, .42), (.52, .58, .46)]   # fêmur, tíbia, metatarso


class Mesh:
    def __init__(self):
        self.v, self.f, self.c, self.w = [], [], [], []

    def add(self, pts, faces, cols, ws):
        n = len(self.v)
        self.v += pts
        self.f += [tuple(i + n for i in f) for f in faces]
        self.c += cols
        self.w += ws

    def tube(self, pts, radii, sides, color, weight, cap=True):
        """Tubo por pontos; color(u, ang) e weight(u) com u de 0 a 1."""
        n, P, C, W, F = len(pts), [], [], [], []
        up = None
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
            up = V((0, 0, 1)) if up is None and abs(d.z) < .9 else (up or V((0, 1, 0)))
            a = d.cross(up).normalized()
            b = a.cross(d).normalized()
            up = b
            for k in range(sides):
                t = TAU * k / sides
                P.append(p + (a * math.cos(t) + b * math.sin(t)) * radii[i])
                C.append(color(i / (n - 1), math.sin(t)))
                W.append(weight(i / (n - 1)))
        for i in range(n - 1):
            for k in range(sides):
                j = (k + 1) % sides
                F.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
        if cap:
            for i, flip in ((0, True), (n - 1, False)):
                P.append(pts[i]); C.append(color(i / (n - 1), 0)); W.append(weight(i / (n - 1)))
                m = len(P) - 1
                for k in range(sides):
                    j = (k + 1) % sides
                    F.append((i * sides + j, i * sides + k, m) if flip else (i * sides + k, i * sides + j, m))
        self.add(P, F, C, W)

    def spike(self, at, d, length, r, color, weight, tip=None, sides=5, bend=V((0, 0, 0))):
        d = d.normalized()
        pts = [at - d * r * .5, at + d * length * .5 + bend * length * .15, at + d * length + bend * length * .5]
        self.tube(pts, [r, r * .6, r * .06], sides, lambda u, s: mixc(color, tip or color, u), lambda u: weight, cap=False)

    def blob(self, center, shape, color, weight, nu=36, nv=24):
        """Superfície fechada: shape(dir) -> deslocamento a partir do centro (dir unitário)."""
        P, C, W, F = [], [], [], []
        for j in range(nv + 1):
            th = math.pi * j / nv
            for i in range(nu):
                ph = TAU * i / nu
                d = V((math.sin(th) * math.cos(ph), -math.cos(th), math.sin(th) * math.sin(ph)))   # polos em Y
                P.append(center + shape(d)); C.append(color(d)); W.append(weight)
        for j in range(nv):
            for i in range(nu):
                k = (i + 1) % nu
                F.append((j * nu + i, j * nu + k, (j + 1) * nu + k, (j + 1) * nu + i))
        self.add(P, F, C, W)

    def object(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        col = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        for i, c in enumerate(self.c):
            col.data[i].color = (*c, 1)
        me.color_attributes.active_color = col
        for b in {b for w in self.w for b in w}:
            ob.vertex_groups.new(name=b)
        for i, w in enumerate(self.w):
            for b, x in w.items():
                if x > .001:
                    ob.vertex_groups[b].add([i], x, "REPLACE")
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        for p in me.polygons:
            p.use_smooth = True
        return ob


# --- pata por IK -----------------------------------------------------------------

def leg_joints(i, side, hip, foot, lift_bias=0.):
    """Quadril, joelho, tornozelo e ponta. O metatarso desce quase a prumo, com a ponta para fora."""
    a, b, c = SEG[i]
    flat = V((foot.x - hip.x, foot.y - hip.y, 0))
    reach = max(flat.length, .05)
    out = flat / reach
    k = max(.10, min(.62, .30 + (reach - .85) * .55 + lift_bias))
    ankle = foot + (V((0, 0, 1)) * math.cos(k) - out * math.sin(k)) * c
    d = ankle - hip
    L = min(d.length, (a + b) * .995)
    if d.length > L:
        ankle = hip + d.normalized() * L
        foot = ankle + (foot - ankle).normalized() * c
        d = ankle - hip
    x = (a * a - b * b + L * L) / (2 * L)
    h = math.sqrt(max(a * a - x * x, 1e-6))
    e = d.normalized()
    n = (V((0, 0, 1)) - e * e.z).normalized()
    return hip, hip + e * x + n * h, ankle, foot


def hip_of(i, s):
    return V((HIP[i][0] * s, HIP[i][1], BODY.z - .02))


def foot_of(i, s):
    return V((FOOT[i][0] * s, FOOT[i][1], .012))


LEGS = [(i, s, "%d%s" % (i + 1, "L" if s > 0 else "R")) for i in range(4) for s in (1, -1)]
ABD, HEAD = V((0, .20, .60)), V((0, -.26, .58))


def bones():
    b = {"body": (BODY + V((0, .1, 0)), BODY + V((0, -.2, 0)), None),
         "abdomen": (ABD, ABD + V((0, .75, .06)), "body"),
         "head": (HEAD, HEAD + V((0, -.25, 0)), "body")}
    for s, n in ((1, "L"), (-1, "R")):
        b["fang" + n] = (V((.075 * s, -.46, .52)), V((.07 * s, -.56, .33)), "head")
        b["palp" + n] = (V((.15 * s, -.44, .52)), V((.21 * s, -.74, .34)), "head")
    for i, s, n in LEGS:
        h, k, a, f = leg_joints(i, s, hip_of(i, s), foot_of(i, s))
        b["fem" + n], b["tib" + n], b["met" + n] = (h, k, "body"), (k, a, "fem" + n), (a, f, "tib" + n)
    return b


def model():
    m, g = Mesh(), Mesh()
    # --- abdômen: gota larga atrás, gomos no dorso e o desenho verde de aviso ---
    c = V((0, .62, .70))
    def abd(d):
        u = (d.y + 1) / 2                       # 0 na cintura, 1 atrás
        fat = .72 + .42 * sm(0, .62, u) - .10 * sm(.75, 1, u)
        seg = 1 + .030 * math.sin(u * 30) * max(d.z, 0) + .018 * math.sin(d.x * 23 + u * 9) * math.sin(u * 27 + d.z * 11)
        return V((d.x * .40 * fat * seg, d.y * .50, d.z * (.36 if d.z > 0 else .30) * fat * seg + .05 * u))
    def abd_col(d):
        u = (d.y + 1) / 2
        col = mixc(SHELL, DARK, .5 + .5 * math.sin(u * 30 + 1.4) * .7 + (.35 if d.z < .2 else 0))
        col = mixc(col, BELLY, sm(.25, .7, -d.z) * .8)
        if d.z > .15:
            x = abs(d.x)
            v = (u * 5.2 + x * 2.4) % 1.0       # espinhas de peixe em V
            line = sm(.30, .42, v) * (1 - sm(.56, .68, v)) * (1 - sm(.36, .50, x)) * sm(.22, .30, u) * (1 - sm(.86, .93, u))
            heart = 1 - sm(.045, .085, x - .05 * math.sin(u * 15.5)) if .18 < u < .92 else 0
            col = mixc(col, MARK, max(line, heart * .9))
        return col
    m.blob(c, abd, abd_col, {"abdomen": 1.}, 72, 54)
    for k in range(6):                          # crista de espinhos
        u = .30 + k * .115
        for sx in ((0,) if k % 2 == 0 else (-.34, .34)):
            d = V((sx, u * 2 - 1, math.sqrt(max(.02, 1 - (u * 2 - 1) ** 2)))).normalized()
            m.spike(c + abd(d) * .97, V((sx * .9, .55, 1)), .17 - .012 * k, .038, DARK, {"abdomen": 1.}, IVORY)
    for k in range(120):                        # pelos
        d = V((rnd.uniform(-1, 1), rnd.uniform(-.7, 1), rnd.uniform(-.5, 1))).normalized()
        m.spike(c + abd(d) * .985, d + V((0, .9, 0)), rnd.uniform(.05, .10), .009, HAIR, {"abdomen": 1.}, sides=3)
    for s in (1, -1):                           # bolsas de veneno e fiandeiras
        for k, (y, z, r) in enumerate(((.52, .66, .085), (.72, .70, .070), (.88, .74, .052))):
            x = (.385 + .03 * (k == 0) - .055 * (k == 2)) * s
            g.blob(V((x, y, z)), lambda d, r=r: V((d.x * r * .7, d.y * r, d.z * r)), lambda d: mixc(VENOM, hexc("3aa83a"), .5 - d.z * .6), {"abdomen": 1.}, 12, 8)
        m.spike(V((.05 * s, 1.08, .62)), V((.15 * s, 1, -.35)), .14, .036, DARK, {"abdomen": 1.}, BAND)
    m.tube([V((0, .10, .57)), V((0, .20, .60)), V((0, .30, .63))], [.10, .075, .12], 10, lambda u, s: DARK, lambda u: {"body": 1 - u, "abdomen": u})
    # --- cefalotórax: carapaça com sulcos em raio e borda clara ---
    c2 = V((0, -.10, .57))
    def car(d):
        ang = math.atan2(d.x, -d.y)
        groove = 1 - .045 * (.5 + .5 * math.cos(ang * 8)) * sm(.2, .8, d.z) * sm(.12, .4, math.hypot(d.x, d.y))
        dip = .035 * math.exp(-((d.x / .22) ** 2 + ((d.y - .25) / .3) ** 2)) * (d.z > 0)
        return V((d.x * .275 * groove, d.y * .33, d.z * (.185 if d.z > 0 else .13) * groove - dip))
    def car_col(d):
        ang = math.atan2(d.x, -d.y)
        r = .5 + .5 * math.cos(ang * 8)
        col = mixc(mixc(SHELL, EDGE, .35), DARK, r * sm(.2, .8, d.z))
        col = mixc(col, BAND, (1 - sm(.05, .16, abs(d.z - .12))) * .8)
        return mixc(col, DARK, sm(.05, .5, -d.z))
    m.blob(c2, car, car_col, {"body": 1.}, 40, 20)
    # --- cabeça ---
    c3 = V((0, -.36, .60))
    head = lambda d: V((d.x * .175, d.y * .17, d.z * (.155 if d.z > 0 else .12)))
    m.blob(c3, head, lambda d: mixc(mixc(SHELL, EDGE, sm(.3, 1, d.z) * .5), DARK, sm(0, .6, -d.z)), {"head": 1.}, 24, 16)
    H = {"head": 1.}
    def eye(x, y, z, r, col):
        g.blob(V((x, y, z)), lambda d: d * r, lambda d: mixc(col, (1, 1, .85), sm(.86, .93, V((.25, -.75, .6)).normalized().dot(d))), H, 12, 8)
        m.blob(V((x, y + r * .55, z)), lambda d: d * r * 1.25, lambda d: DARK, H, 12, 8)
    for s in (1, -1):
        eye(.062 * s, -.505, .630, .044, EYE)
        eye(.135 * s, -.462, .655, .030, EYE)
        eye(.045 * s, -.478, .705, .022, EYE2)
        eye(.120 * s, -.420, .718, .022, EYE2)
        # sobrancelha de quitina: olhar bravo
        m.tube([V((.015 * s, -.535, .655)), V((.075 * s, -.535, .692)), V((.165 * s, -.475, .715)), V((.215 * s, -.40, .735))], [.018, .028, .026, .006], 6, lambda u, t: mixc(EDGE, DARK, .4 - t * .4), lambda u: H)
        # quelíceras grossas e presas curvas
        n = "L" if s > 0 else "R"
        F = {"fang" + n: 1.}
        m.tube([V((.07 * s, -.42, .56)), V((.08 * s, -.52, .53)), V((.085 * s, -.57, .45)), V((.08 * s, -.575, .38))], [.055, .078, .072, .046], 10,
               lambda u, t: mixc(mixc(SHELL, EDGE, .4 + t * .4), BAND, 1 - sm(.04, .10, abs(u - .7))), lambda u: {"head": 1 - sm(0, .3, u), "fang" + n: sm(0, .3, u)})
        m.tube([V((.085 * s, -.575, .40)), V((.095 * s, -.625, .33)), V((.075 * s, -.62, .25)), V((.045 * s, -.575, .19))], [.036, .032, .021, .003], 7,
               lambda u, t: mixc(hexc("1d1712"), IVORY, sm(.05, .6, u)), lambda u: F)
        g.blob(V((.048 * s, -.578, .185)), lambda d: V((d.x * .014, d.y * .014, d.z * .022)), lambda d: VENOM, F, 8, 6)
        for k in range(9):
            m.spike(V(((.05 + .06 * rnd.random()) * s, -.575 - .02 * rnd.random(), .40 + .1 * rnd.random())), V((.3 * s, -1, -.5)), .07, .007, HAIR, F, sides=3)
        # pedipalpos
        L = {"palp" + n: 1.}
        m.tube([V((.13 * s, -.42, .54)), V((.21 * s, -.55, .60)), V((.24 * s, -.68, .52)), V((.22 * s, -.75, .40)), V((.20 * s, -.77, .33))], [.036, .034, .030, .036, .010], 8,
               lambda u, t: mixc(SHELL, BAND, 1 - sm(.04, .12, abs(u - .5))) if u < .75 else mixc(SHELL, DARK, .6), lambda u: L)
        for k in range(8):
            u = rnd.random()
            m.spike(V((.21 * s, -.55, .60)).lerp(V((.22 * s, -.75, .40)), u), V((rnd.uniform(-.4, .8) * s, -.6, rnd.uniform(-.6, .8))), .06, .007, HAIR, L, sides=3)
    for k in range(40):
        d = V((rnd.uniform(-1, 1), rnd.uniform(-.6, 1), rnd.uniform(.1, 1))).normalized()
        m.spike(c2 + car(d) * .985, d + V((0, .5, 0)), rnd.uniform(.03, .06), .007, HAIR, {"body": 1.}, sides=3)
    # --- patas: coxa, fêmur, patela, tíbia, metatarso e garra ---
    for i, s, n in LEGS:
        h, k, a, f = leg_joints(i, s, hip_of(i, s), foot_of(i, s))
        fat = 1.12 if i in (0, 3) else 1.
        A, B, C = "fem" + n, "tib" + n, "met" + n
        pts, rad, tag = [], [], []
        base = V((HIP[i][0] * .45 * s, HIP[i][1] * .8, BODY.z - .02))
        for u, r in ((0, .055), (.5, .068), (1, .058)):
            pts.append(base.lerp(h, u)); rad.append(r); tag.append((0, u))
        for u, r in ((.10, .050), (.25, .066), (.5, .070), (.75, .056), (.92, .042)):
            pts.append(h.lerp(k, u) + V((0, 0, .025 * math.sin(math.pi * u)))); rad.append(r); tag.append((1, u))
        pts.append(k + V((0, 0, .008))); rad.append(.054); tag.append((2, 0))
        for u, r in ((.10, .046), (.22, .040), (.45, .050), (.72, .040), (.92, .030)):
            pts.append(k.lerp(a, u)); rad.append(r); tag.append((3, u))
        pts.append(a); rad.append(.037); tag.append((4, 0))
        for u, r in ((.12, .028), (.40, .027), (.70, .020), (.88, .016), (1., .004)):
            pts.append(a.lerp(f, u)); rad.append(r); tag.append((5, u))
        T = len(pts) - 1
        def col(u, t, tag=tag):
            q, w = tag[round(u * T)]
            if q in (2, 4):
                return BAND
            base = mixc(SHELL, EDGE, .25 + .35 * t) if q in (0, 1) else (mixc(SHELL, DARK, .35 - .3 * t) if q == 3 else mixc(DARK, SHELL, .2 + .3 * t))
            if q == 1 and w in (.5,) or q == 3 and w in (.45,):
                return mixc(base, MARK, .55 if t > .3 else 0)
            return mixc(base, hexc("15101c"), 1.) if q == 5 and w > .8 else base
        def wt(u, tag=tag):
            q, w = tag[round(u * T)]
            if q == 0:
                return {"body": 1 - .5 * w, A: .5 * w}
            if q == 1:
                return {A: 1.}
            if q == 2:
                return {A: .5, B: .5}
            if q == 3:
                return {B: 1.}
            return {B: .5, C: .5} if q == 4 else {C: 1.}
        m.tube(pts, [r * fat for r in rad], 9, col, wt)
        side = (k - h).cross(a - k).normalized()
        for p0, p1, bone, cnt, r in ((h, k, A, 15, .06), (k, a, B, 15, .043), (a, f, C, 9, .024)):
            ax = (p1 - p0).normalized()
            nn = ax.cross(side).normalized()
            for q in range(cnt):
                u, t = rnd.uniform(.12, .9), rnd.uniform(0, TAU)
                d = side * math.cos(t) + nn * math.sin(t)
                m.spike(p0.lerp(p1, u) + d * r * .8 * fat, d + ax * .7, rnd.uniform(.045, .085), .007, HAIR, {bone: 1.}, sides=3)
            for u in (.35, .62, .85) if bone != C else ():          # espinhos grossos por cima
                up = nn if nn.z > 0 else -nn
                m.spike(p0.lerp(p1, u) + up * r * .8 * fat, up + ax * .5, .095, .016, DARK, {bone: 1.}, IVORY, sides=4)
    return m.object("spider"), g.object("glow")


# --- poses -----------------------------------------------------------------------

def R(x=0., y=0., z=0.):
    return Matrix.Rotation(z, 3, "Z") @ Matrix.Rotation(y, 3, "Y") @ Matrix.Rotation(x, 3, "X")


class Spider:
    def __init__(self):
        self.b = bones()

    def solve(self, body=(0, 0, 0), move=(0, 0, 0), abdomen=(0, 0, 0), head=(0, 0, 0), fang=0., palp=(0., 0.), feet=None, bias=None):
        D, P = {}, {}
        bh = self.b["body"][0]
        D["body"], P["body"] = R(*body), bh + V(move)
        at = lambda p: P["body"] + D["body"] @ (p - bh)
        for n, r in (("abdomen", abdomen), ("head", head)):
            D[n], P[n] = D["body"] @ R(*r), at(self.b[n][0])
        for k, (s, n) in enumerate(((1, "L"), (-1, "R"))):
            for bone, r in (("fang", R(-fang, 0, fang * .5 * s)), ("palp", R(palp[k], 0, 0))):
                D[bone + n] = D["head"] @ r
                P[bone + n] = P["head"] + D["head"] @ (self.b[bone + n][0] - self.b["head"][0])
        for i, s, n in LEGS:
            rest = [self.b["fem" + n][0], self.b["tib" + n][0], self.b["met" + n][0], self.b["met" + n][1]]
            now = leg_joints(i, s, at(rest[0]), V((feet or {}).get(n, rest[3])), (bias or {}).get(n, 0.))
            r_n, n_n = ((q[1] - q[0]).cross(q[2] - q[1]).normalized() for q in (rest, now))
            for bone, j in (("fem", 0), ("tib", 1), ("met", 2)):
                def frame(q, nn):
                    d = (q[j + 1] - q[j]).normalized()
                    x = (nn - d * nn.dot(d)).normalized()
                    return Matrix((x, d, x.cross(d))).transposed()
                D[bone + n] = frame(now, n_n) @ frame(rest, r_n).transposed()
                P[bone + n] = now[j]
        return D, P

    def gait(self, t, T, speed, duty, lift):
        feet, S = {}, speed * T * duty
        for i, s, n in LEGS:
            ph = (t + (.5 if (i + (s < 0)) % 2 else 0.) + .045 * i) % 1.0      # leve onda de trás para a frente
            f = foot_of(i, s)
            if ph < duty:
                y, z = -S / 2 + S * ph / duty, 0.
            else:
                u = (ph - duty) / (1 - duty)
                y, z = S / 2 - S * (u * u * (3 - 2 * u)), lift * math.sin(math.pi * u) ** .8
            pull = 1 - .10 * (z / max(lift, .001))
            feet[n] = V((f.x * pull, f.y * (.92) + y, f.z + z))
        return feet

    def move(self, t, T, speed, duty, lift, k):
        w = lambda f, p=0.: math.sin(TAU * (f * t + p))
        return self.solve((.02 * k * w(2, .1) - .03 * k, .035 * k * w(1), .05 * k * w(1, .2)), (.018 * k * w(1, .1), 0, .018 * k * w(2) - .02 * k),
                          (.06 * k * w(2, -.15) + .05 * k, 0, -.13 * k * w(1, .05)), (.05 * k * w(2, .3), 0, -.05 * k * w(1, .2)),
                          .06 + .05 * w(2), (.18 * w(2), .18 * w(2, .5)), self.gait(t, T, speed, duty, lift))

    def walk(self, t):
        return self.move(t, .62, 1.5, .62, .15, .8)

    def run(self, t):
        return self.move(t, .34, 3.4, .52, .20, 1.3)

    def idle(self, t):
        w = lambda f, p=0.: math.sin(TAU * (f * t + p))
        feet = {}
        for n, a, b in (("1L", .10, .34), ("1R", .55, .80)):      # tateia o chão com as patas da frente
            u = max(0., min(1., (t - a) / (b - a)))
            z = math.sin(math.pi * u)
            i, s = 0, 1 if n[1] == "L" else -1
            feet[n] = foot_of(i, s) + V((-.06 * s * z, -.16 * z, .26 * z + .05 * math.sin(u * TAU * 3) * z))
        return self.solve((.015 * w(1), 0, .03 * w(1, .3)), (0, 0, .014 * w(2)), (.045 * w(2, .1), 0, .06 * w(1, .1)), (.04 * w(1, .4), 0, .08 * w(1, .55)),
                          .07 + .07 * w(3), (.25 * w(4), .25 * w(4, .5)), feet)

    def rear(self, k, shake=0.):
        """Postura de ameaça: frente erguida, dois pares de patas no alto, presas abertas."""
        feet, bias = {}, {}
        for i, s, n in LEGS:
            f = foot_of(i, s)
            up = V((.60 * s, -.86, 1.42)) if i == 0 else V((.92 * s, -.52, 1.06))
            if i < 2:
                feet[n] = f.lerp(up + V((0, 0, .05 * math.sin(shake * 9 + i + s))), k)
            else:
                feet[n] = f + V((.10 * s * k, .06 * k, 0))
        return dict(body=(-.62 * k, 0, 0), move=(0, .16 * k, .06 * k), abdomen=(.50 * k, 0, .04 * math.sin(shake * 7) * k), head=(-.05 * k, 0, 0), fang=.10 + .60 * k,
                    palp=(-.7 * k, -.7 * k), feet=feet, bias=bias)

    @staticmethod
    def blend(a, b, u):
        out = {}
        for key in ("body", "move", "abdomen", "head", "palp"):
            x, y = a.get(key, (0,) * (2 if key == "palp" else 3)), b.get(key, (0,) * (2 if key == "palp" else 3))
            out[key] = tuple(p + (q - p) * u for p, q in zip(x, y))
        out["fang"] = a.get("fang", .07) * (1 - u) + b.get("fang", .07) * u
        rest = {n: foot_of(i, s) for i, s, n in LEGS}
        out["feet"] = {n: V(a.get("feet", {}).get(n, rest[n])).lerp(V(b.get("feet", {}).get(n, rest[n])), u) for n in rest}
        return out

    def keys(self, t, frames):
        for (t0, a), (t1, b) in zip(frames, frames[1:]):
            if t <= t1:
                return self.solve(**self.blend(a, b, sm(0, 1, (t - t0) / max(t1 - t0, 1e-6))))
        return self.solve(**frames[-1][1])

    def crouch(self, k, back=0.):
        feet = {n: foot_of(i, s) + V((.05 * s, .0, 0)) for i, s, n in LEGS}
        return dict(body=(.10 * k, 0, 0), move=(0, back, -.17 * k), abdomen=(-.18 * k, 0, 0), head=(-.15 * k, 0, 0), fang=.25 * k, palp=(-.3 * k, -.3 * k), feet=feet)

    # bote (padrão e "charge"): encolhe com as patas recolhidas, salta aberta e crava as presas
    def windup(self, t):
        return self.keys(t, [(0, {}), (.45, self.rear(.55, t * 3)), (.85, self.crouch(1., .16)), (1, self.crouch(1.1, .20))])

    def attack(self, t):
        air = dict(body=(-.30, 0, 0), move=(0, -.12, .30), abdomen=(.25, 0, 0), head=(-.1, 0, 0), fang=.85, palp=(-.8, -.8),
                   feet={n: foot_of(i, s) + V((.04 * s, (-.34, -.22, .22, .34)[i], (.62, .42, .26, .22)[i])) for i, s, n in LEGS})
        bite = dict(body=(.26, 0, 0), move=(0, -.24, -.12), abdomen=(.30, 0, 0), head=(.22, 0, 0), fang=-.15, palp=(.3, .3),
                    feet={n: foot_of(i, s) + V((-.08 * s if i == 0 else .06 * s, -.12 if i < 2 else .02, 0)) for i, s, n in LEGS})
        return self.keys(t, [(0, self.crouch(1.1, .20)), (.12, air), (.26, air), (.36, bite), (.52, bite), (1, {})])

    # cuspe de ácido ("aim"): empina o abdômen por cima da cabeça e dispara
    def windup_aim(self, t):
        a = dict(body=(.20, 0, 0), move=(0, .10, .02), abdomen=(.80, 0, .05 * math.sin(t * 40) * t), head=(-.35, 0, 0), fang=.7, palp=(-.5, -.5))
        return self.keys(t, [(0, {}), (.7, a), (1, a)])

    def attack_aim(self, t):
        a = dict(body=(.20, 0, 0), move=(0, .10, .02), abdomen=(.80, 0, 0), head=(-.35, 0, 0), fang=.7, palp=(-.5, -.5))
        b = dict(body=(-.08, 0, 0), move=(0, -.14, .02), abdomen=(.55, 0, 0), head=(.16, 0, 0), fang=1.0, palp=(.4, .4))
        c = dict(body=(-.14, 0, 0), move=(0, .06, 0), abdomen=(-.12, 0, 0), head=(-.05, 0, 0), fang=.3)
        return self.keys(t, [(0, a), (.10, b), (.24, b), (.50, c), (1, {})])

    # explosão de veneno em volta ("venom"): ameaça de pé e crava as quatro patas da frente
    def windup_venom(self, t):
        return self.keys(t, [(0, {}), (.55, self.rear(1., t * 3)), (1, self.rear(1.08, t * 3))])

    def attack_venom(self, t):
        slam = dict(body=(.24, 0, 0), move=(0, -.10, -.20), abdomen=(-.30, 0, 0), head=(.10, 0, 0), fang=.9, palp=(.4, .4),
                    feet={n: foot_of(i, s) + V((.10 * s, -.10 if i < 2 else .05, 0)) for i, s, n in LEGS})
        return self.keys(t, [(0, self.rear(1.08)), (.12, slam), (.42, slam), (1, {})])


CLIPS = {"idle": ("idle", 3.2, True), "walk": ("walk", .62, True), "run": ("run", .34, True), "windup": ("windup", .65, False), "attack": ("attack", .85, False),
         "windup_aim": ("windup_aim", .68, False), "attack_aim": ("attack_aim", .8, False), "windup_venom": ("windup_venom", .78, False), "attack_venom": ("attack_venom", .9, False)}


def main():
    folder = sys.argv[sys.argv.index("--preview") + 1] if "--preview" in sys.argv else ""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    obj, glow = model()
    print("## vértices", len(obj.data.vertices), "+", len(glow.data.vertices), "triângulos", sum(len(p.vertices) - 2 for o in (obj, glow) for p in o.data.polygons))
    arm = bpy.data.objects.new("Armature", bpy.data.armatures.new("Armature"))
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for n, (h, t, p) in bones().items():
        b = arm.data.edit_bones.new(n)
        b.head, b.tail = h, t
        b.parent = arm.data.edit_bones[p] if p else None
    bpy.ops.object.mode_set(mode="OBJECT")
    for o in (obj, glow):
        o.parent = arm
        o.modifiers.new("Armature", "ARMATURE").object = arm
    rig = Spider()
    Q.bake(arm, CLIPS, lambda pose, t: getattr(rig, pose)(t), {"body"})
    Q.export("spider")
    if folder:
        sc = bpy.context.scene
        sc.render.engine = "BLENDER_WORKBENCH"
        sc.display.shading.light, sc.display.shading.color_type = "STUDIO", "VERTEX"
        sc.view_settings.view_transform = "Standard"
        cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
        sc.collection.objects.link(cam)
        sc.camera = cam
        cam.data.type, cam.data.ortho_scale = "ORTHO", 2.7
        def shot(d, path):
            d = V(d).normalized()
            cam.location = V((0, .05, .55)) + d * 9
            cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = path
            bpy.ops.render.render(write_still=True)
        sc.render.resolution_x, sc.render.resolution_y = 760, 560
        for i, d in enumerate(((.5, -1, .45), (1, 0, .1), (.02, -.05, 1), (-.7, 1, .7))):
            shot(d, f"{folder}/spider_v{i}.png")
        sc.render.resolution_x, sc.render.resolution_y = 300, 220
        for name, tr in [(t.name, t) for t in arm.animation_data.nla_tracks]:
            arm.animation_data.use_nla = False
            arm.animation_data.action = tr.strips[0].action
            arm.animation_data.action_slot = tr.strips[0].action.slots[0]
            for i in range(8):
                u = i / (8 if CLIPS[name][2] else 7) * tr.strips[0].frame_end
                sc.frame_set(int(u), subframe=u % 1)
                shot((1, -.55, .4), f"{folder}/spider_{name}_x_{i}.png")
    print("## OK")


if __name__ == "__main__":
    main()

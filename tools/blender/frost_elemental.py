"""Elemental de Gelo: peças soltas de cristal em volta de um núcleo aceso, com um punho de pedra,
uma garra de gelo e fitas de espírito. Nada toca o chão.

    blender -b -P tools/blender/frost_elemental.py -- [--preview pasta]     -> frost_elemental.glb
"""
import bpy, math, random, sys, pathlib
from mathutils import Vector as V
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import beast_kit as K
import quadruped_rig as Q
from beast_kit import hexc, mixc, sm, TAU

NAME = "frost_elemental"
rnd = random.Random(21)
DEEP, BLUE, SKY, LIT = hexc("12309a"), hexc("2467dc"), hexc("55b4f8"), hexc("c9f4ff")
ROCK, ROCK_D, ROCK_L = hexc("7a5a4c"), hexc("41303a"), hexc("ab8468")
CORE, MINT, WHITE = hexc("5fe9ff"), hexc("8ff5d8"), (1., 1., 1.)
HEART = V((0, -.10, 1.52))

B = {
    "body": (V((0, .02, 1.50)), V((0, .02, 1.95)), None),
    "head": (V((0, -.22, 2.36)), V((0, -.30, 2.80)), "body"),
    "crown": (V((0, -.15, 2.62)), V((0, -.15, 3.00)), "head"),
    "tail1": (V((0, .02, 1.22)), V((0, .06, .88)), "body"),
    "tail2": (V((0, .06, .88)), V((0, .10, .45)), "tail1"),
    "orbit": (V((0, .02, 1.75)), V((0, .02, 2.05)), "body"),
    "padL": (V((.72, .04, 2.20)), V((1.05, .04, 2.10)), "body"),
    "handL": (V((1.12, -.12, 1.52)), V((1.14, -.24, .95)), "body"),
    "padR": (V((-.66, .04, 2.16)), V((-.95, .04, 2.10)), "body"),
    "handR": (V((-1.02, -.18, 1.50)), V((-1.04, -.30, 1.10)), "body"),
    "clawR": (V((-1.04, -.32, 1.16)), V((-1.04, -.48, .72)), "handR"),
}

OUT = {}      # malha -> primeiro ponto de cada face solta -> para onde ela olha


def face_out(obj, mesh):
    """O recálculo de normais não sabe o lado de uma face solta: vira as que ficaram do avesso."""
    want = OUT.get(id(mesh), {})
    for p in obj.data.polygons:
        n = want.get(min(p.vertices))
        if n is not None and p.normal.dot(n) < 0:
            p.flip()
    obj.data.update()


def facet(m, rings, tips, color, ws):
    """Sólido de faces lisas: cada face tem os seus pontos, para a cor mudar na quina."""
    faces = []
    for a, b in zip(rings, rings[1:]):
        n = len(a)
        faces += [(a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]) for k in range(n)]
    for ring, tip, flip in ((rings[0], tips[0], True), (rings[-1], tips[1], False)):
        for k in range(len(ring)):
            p, q = ring[k], ring[(k + 1) % len(ring)]
            faces.append((q, p, tip) if flip else (p, q, tip))
    mid = sum((p for r in rings for p in r), V((0, 0, 0))) / sum(len(r) for r in rings)
    for f in faces:
        c = sum(f, V((0, 0, 0))) / len(f)
        nrm = (f[1] - f[0]).cross(f[2] - f[0])
        nrm = nrm.normalized() if nrm.length > 1e-9 else V((0, 0, 1))
        if nrm.dot(c - mid) < 0:
            nrm = -nrm
        jit = rnd.uniform(-.12, .12)
        OUT.setdefault(id(m), {})[len(m.v)] = nrm
        m.add(list(f), [tuple(range(len(f)))], [color(p, nrm, jit) for p in f], [ws] * len(f))


def ice(p, n, jit):
    """Azul fundo na sombra, claro em cima, ciano perto do núcleo."""
    near = 1 - sm(.20, .85, (p - HEART).length)
    c = mixc(mixc(DEEP, BLUE, .75 + .5 * n.z + jit * 2), SKY, sm(.15, .95, n.z * .7 - n.y * .35 + n.x * .25 + jit))
    return mixc(mixc(c, CORE, near * .75), LIT, .5 * sm(.75, 1, n.z + jit))


def stone(p, n, jit):
    return mixc(mixc(ROCK_D, ROCK, .55 + .45 * n.z + jit * 2), ROCK_L, sm(.3, 1, n.z * .8 - n.y * .4 + jit))


def crystal(m, base, tip, r, ws, color=ice, sides=6, flat=.7, cut=.72, foot=.18):
    """Prisma irregular: corpo reto, ponta chanfrada fora do centro e base quebrada."""
    base, tip = V(base), V(tip)
    d = (tip - base).normalized()
    a = d.cross(V((0, 1, .01))).normalized()
    b = d.cross(a)
    L = (tip - base).length
    ph = rnd.uniform(0, TAU)
    ang = [ph + TAU * (k + rnd.uniform(-.22, .22)) / sides for k in range(sides)]
    rad = [r * rnd.uniform(.86, 1.10) for _ in ang]
    def ring(u, s, wob=0.):
        return [base + d * L * (u + rnd.uniform(-wob, wob)) + (a * math.cos(t) + b * math.sin(t) * flat) * q * s for t, q in zip(ang, rad)]
    lean = (a * rnd.uniform(-.3, .3) + b * rnd.uniform(-.2, .2)) * r
    facet(m, [ring(foot, .82, .03), ring(cut, 1., .05)], (base, tip + lean), color, ws)


def rock(m, at, size, ws, color=stone, turn=0., sides=7, rows=3):
    """Pedregulho facetado em caixa."""
    at, size = V(at), V(size)
    R = Q.rot(rnd.uniform(-.15, .15), rnd.uniform(-.15, .15), turn)
    rings = []
    for j in range(rows):
        v = (j + .5) / rows * 2 - 1
        w = (1 - abs(v) ** 3 * .45)
        rings.append([at + R @ V((math.cos(TAU * k / sides) * size.x * w * rnd.uniform(.88, 1.08), math.sin(TAU * k / sides) * size.y * w * rnd.uniform(.88, 1.08), v * size.z)) for k in range(sides)])
    facet(m, rings, (at - R @ V((0, 0, size.z)), at + R @ V((0, 0, size.z))), color, ws)


def ribbon(g, pts, width, ws):
    """Fita de espírito: tira fina que ondula e afina nas pontas."""
    path = [V(p) for p in K.spline(pts, 30)]
    n = len(path)
    P, C, W, F = [], [], [], []
    for i, p in enumerate(path):
        u = i / (n - 1)
        d = (path[min(n - 1, i + 1)] - path[max(0, i - 1)]).normalized()
        side = d.cross(V((0, -1, .25))).normalized()
        thin = d.cross(side)
        w = width * math.sin(math.pi * min(1, .08 + u * .92)) ** .6 * (1 + .25 * math.sin(u * 17))
        for q in (side * w, thin * .010, -side * w, -thin * .010):
            P.append(p + q); W.append(ws(u))
            C.append(mixc(hexc("3fc7b4"), MINT, .35 + .65 * math.sin(math.pi * u)))
    for i in range(n - 1):
        F += [(i * 4 + k, i * 4 + (k + 1) % 4, i * 4 + 4 + (k + 1) % 4, i * 4 + 4 + k) for k in range(4)]
    g.add(P, F, C, W)


def model():
    m, g = K.Mesh(), K.Mesh()
    BODY = {"body": 1.}
    # --- tronco: lajes grandes para cima e para fora, abertas no peito ---
    for b, t, r in (((.10, .10, 1.42), (.44, -.02, 2.62), .34), ((-.12, .10, 1.42), (-.42, .02, 2.50), .32), ((0, .22, 1.40), (.02, .30, 2.78), .36),
                    ((.26, -.12, 1.50), (.52, -.28, 2.16), .21), ((-.26, -.12, 1.50), (-.52, -.26, 2.10), .20), ((0, -.16, 1.84), (.02, -.34, 2.34), .20),
                    ((.34, .12, 1.48), (.74, .16, 1.86), .17), ((-.34, .12, 1.48), (-.72, .16, 1.82), .16)):
        crystal(m, b, t, r, BODY)
    # coroa de lascas abaixo do núcleo e cauda que se desfaz em pedaços
    for k in range(11):
        a = TAU * k / 11 + .2
        o = V((math.cos(a), math.sin(a) * .85, 0))
        crystal(m, V((0, .02, 1.42)) + o * .13, V((0, .02, 1.18 - .10 * (k % 2))) + o * (.42 + .06 * (k % 3)), .11, BODY, foot=.05)
    for k in range(9):
        a = TAU * k / 9
        o = V((math.cos(a), math.sin(a), 0))
        crystal(m, V((0, .04, 1.30)) + o * .14, V((0, .05, .74 - .10 * (k % 3))) + o * (.20 - .04 * (k % 2)), .095, {"tail1": 1.})
    for k, (x, y, z, s) in enumerate(((-.15, 0, .78, .26), (.14, .10, .70, .30), (.02, -.08, .56, .20), (-.08, .12, .42, .15), (.10, .02, .36, .11), (.0, .06, .22, .08))):
        crystal(m, (x, y, z), (x * .8, y, z - s * 1.2), s * .30, {"tail2": 1.}, cut=.5, foot=.25)
    # núcleo
    g.blob(HEART + V((0, -.10, 0)), lambda d: V((d.x * .17, d.y * .15, d.z * .20)) * (1 + .12 * math.sin(d.x * 9) * math.cos(d.z * 8)), lambda d: mixc(CORE, WHITE, sm(.1, .8, -d.y)), BODY, 18, 12)
    for k in range(7):
        a = TAU * k / 7 + .3
        o = V((math.cos(a), 0, math.sin(a)))
        crystal(g, HEART + V((0, -.10, 0)) + o * .10, HEART + V((0, -.20, 0)) + o * (.29 + .05 * (k % 2)), .034, BODY, color=lambda p, n, j: mixc(CORE, WHITE, .4 + j * 2), sides=4)
    # --- cabeça: elmo facetado com fenda em cruz ---
    H = {"head": 1.}
    crystal(m, (0, -.20, 2.24), (0, -.22, 2.94), .27, H, sides=8, flat=.95, cut=.70, foot=.30)
    for s in (1, -1):
        crystal(m, (.17 * s, -.30, 2.30), (.25 * s, -.26, 2.82), .115, H, flat=.8)       # faces do elmo
        crystal(m, (.10 * s, -.40, 2.27), (.13 * s, -.44, 2.52), .080, H, flat=.7)       # queixo partido
        crystal(m, (.09 * s, -.42, 2.67), (.22 * s, -.40, 2.86), .085, H, flat=.6)       # testa
    rock(m, (0, -.36, 2.56), (.17, .10, .27), H, color=lambda p, n, j: mixc(hexc("0a1130"), hexc("1a2a66"), .4 + n.z * .4 + j), sides=8)
    front = -.480
    g.blob(V((0, front, 2.600)), lambda d: V((d.x * .050, d.y * .030, d.z * .050)), lambda d: WHITE, H, 12, 8)
    for a, b, w in (((0, 2.60), (0, 2.80), .016), ((0, 2.60), (0, 2.34), .018), ((0, 2.60), (.150, 2.625), .020), ((0, 2.60), (-.150, 2.625), .020)):
        g.tube([V((a[0], front + .008, a[1])), V(((a[0] + b[0]) / 2, front + .002, (a[1] + b[1]) / 2)), V((b[0], front + .035, b[1]))], [w, w, w * .3], 6, lambda u, t: mixc(WHITE, CORE, u), lambda u: H)
    for k in range(7):                                       # lascas soltas por cima da cabeça
        a = -.4 + k * .66
        o = V((math.sin(a) * .34, .10 + .22 * math.cos(a), 0))
        z = 2.86 + .10 * (k % 3)
        crystal(m, V((0, -.15, z)) + o, V((0, -.10, z + .20 + .07 * (k % 2))) + o * 1.45, .062, {"crown": 1.}, sides=5)
    # --- lascas em órbita ---
    for k in range(8):
        a = TAU * k / 8 + rnd.uniform(-.2, .2)
        o = V((math.cos(a), math.sin(a), 0)) * rnd.uniform(.86, 1.0)
        z, h = rnd.uniform(1.45, 2.05), rnd.uniform(.26, .46)
        crystal(m, V((0, .02, z)) + o, V((0, .02, z + h)) + o * 1.03, h * .24, {"orbit": 1.}, sides=5, foot=.3)
    # --- ombro e punho de pedra (esquerda) ---
    P, F = {"padL": 1.}, {"handL": 1.}
    crystal(m, (.62, .06, 2.02), (1.02, .02, 2.04), .17, P)
    for at, size, turn in (((.80, .04, 2.36), (.30, .33, .19), .2), ((.96, .04, 2.14), (.26, .35, .19), -.1), ((.62, .06, 2.52), (.17, .24, .12), .4)):
        rock(m, at, size, P, turn=turn)
    for k in range(3):                                       # runas em anel no ombro
        c, r = V((.80 + .15 * k, -.330 + .020 * k, 2.32 - .10 * k)), .055 + .008 * k
        g.tube([c + V((math.cos(TAU * q / 12) * r, 0, math.sin(TAU * q / 12) * r)) for q in range(13)], [.011] * 13, 5, lambda u, t: CORE, lambda u: P, cap=False)
    for at, size, turn in (((1.10, -.08, 1.62), (.19, .20, .15), .3), ((1.12, -.10, 1.44), (.25, .26, .09), .0), ((1.13, -.13, 1.31), (.21, .22, .09), .5)):
        rock(m, at, size, F, turn=turn)
    rock(m, (1.14, -.20, 1.04), (.27, .24, .23), F, sides=8)
    for k in range(4):                                       # dedos fechados
        rock(m, (.99 + .105 * k, -.40, 1.00 - .02 * abs(k - 1.5)), (.060, .11, .15), F, sides=6)
    rock(m, (.88, -.30, 1.10), (.085, .15, .085), F, sides=6)
    for a, b in (((1.02, -.435, 1.20), (1.12, -.44, 1.13)), ((1.12, -.44, 1.13), (1.20, -.43, 1.19)), ((1.12, -.365, 1.30), (1.16, -.36, 1.44))):
        g.tube([V(a), V(b)], [.012, .007], 5, lambda u, t: CORE, lambda u: F)
    # --- ombro e garra de cristal (direita) ---
    P, F, W = {"padR": 1.}, {"handR": 1.}, {"clawR": 1.}
    for b, t, r in (((-.52, .06, 2.02), (-1.06, .04, 2.42), .20), ((-.58, -.12, 2.00), (-1.10, -.18, 2.16), .15), ((-.58, .20, 2.02), (-1.00, .30, 2.24), .14)):
        crystal(m, b, t, r, P)
    for at, size, turn in (((-1.00, -.14, 1.62), (.15, .15, .15), .2), ((-1.03, -.20, 1.44), (.19, .18, .13), .6), ((-1.02, -.24, 1.30), (.21, .15, .11), .1)):
        rock(m, at, size, F, turn=turn)
    for k, x in enumerate((-.20, -.07, .07, .20)):
        reach = (.92, 1., 1., .88)[k]
        a = V((-1.03 + x, -.30, 1.22))
        j = a + V((x * .5, -.20, -.12)) * reach
        e = j + V((x * .10, -.04, -.66)) * reach
        crystal(m, a, j + V((0, -.03, -.05)), .090, W, foot=.0)
        crystal(m, j + V((0, .02, .08)), e, .088, W, sides=5, cut=.42, foot=.05)
    crystal(m, (-.84, -.24, 1.30), (-.66, -.44, .98), .060, W, sides=5, cut=.4, foot=.05)
    # --- fitas de espírito, dos ombros às mãos e pela cauda ---
    def tie(a, b):
        return lambda u: {x: y for x, y in ((a, 1 - sm(.15, .85, u)), (b, sm(.15, .85, u))) if y > .01}
    ribbon(g, [(.70, .10, 2.05), (1.02, .30, 1.96), (1.28, .16, 1.78), (1.10, -.02, 1.64)], .040, tie("padL", "handL"))
    ribbon(g, [(-.62, .10, 2.05), (-.98, .30, 1.98), (-1.24, .14, 1.82), (-.98, -.06, 1.66)], .045, tie("padR", "handR"))
    ribbon(g, [(-.10, -.10, 1.24), (-.46, -.32, 1.02), (.06, -.42, .82), (.42, -.10, .64), (.02, .22, .46), (-.26, .10, .30), (-.10, -.02, .10)], .055, tie("tail1", "tail2"))
    ribbon(g, [(.16, .18, 1.22), (.48, .32, 1.00), (.10, .46, .78), (-.28, .28, .60), (-.02, .08, .40)], .040, tie("tail1", "tail2"))
    return m, g


# --- poses -----------------------------------------------------------------------------

LOOSE = ("head", "crown", "tail1", "tail2", "orbit", "padL", "handL", "padR", "handR")


class Elemental:
    """r_<osso> = giro, s_<osso> = deslocamento; cada peça ainda respira no seu próprio tempo."""
    def pose(self, k, t, calm=1., spin=1, beat=1):
        w = lambda f, p=0.: math.sin(TAU * (f * t + p))
        z3 = lambda n: k.get(n, (0., 0., 0.))
        add = lambda a, b: tuple(x + y for x, y in zip(a, b))
        own = {"head": (0, 0, .030 * w(beat, .10)), "crown": (0, 0, .045 * w(beat, .28)), "tail1": (0, 0, -.025 * w(beat, .20)), "tail2": (0, 0, -.060 * w(beat, .34)), "orbit": (0, 0, .05 * w(beat, .5)),
               "padL": (.020 * w(beat, .15), 0, .035 * w(beat, .15)), "padR": (-.020 * w(beat, .35), 0, .035 * w(beat, .35)), "handL": (.02 * w(beat, .4), 0, .060 * w(beat, .32)), "handR": (-.02 * w(beat, .1), 0, .060 * w(beat, .55))}
        shift = {n: add(z3("s_" + n), tuple(calm * v for v in own[n])) for n in LOOSE}
        rot = {n: z3("r_" + n) for n in B}
        rot["orbit"] = add(rot["orbit"], (0, 0, TAU / 8 * spin * t))
        rot["crown"] = add(rot["crown"], (0, 0, .25 * calm * w(beat, .1)))
        rot["tail2"] = add(rot["tail2"], (.10 * calm * w(beat, .1), 0, .25 * calm * w(beat, .3)))
        return K.bend(B, rot, add(z3("move"), (0, 0, .24 + .07 * calm * w(beat))), shift=shift)

    def idle(self, t):
        look = .30 * (sm(.12, .22, t) - sm(.40, .52, t)) - .30 * (sm(.58, .68, t) - sm(.86, .97, t))
        return self.pose({"r_head": (0, 0, look), "r_body": (0, 0, look * .15), "r_clawR": (.12 * math.sin(TAU * 2 * t), 0, 0)}, t, beat=2, spin=2)

    LEAN = {"r_body": (.22, 0, 0), "r_head": (-.12, 0, 0), "r_tail1": (.35, 0, 0), "r_tail2": (.35, 0, 0), "s_handL": (.04, .16, .04), "s_handR": (-.04, .16, .04), "r_handL": (.35, 0, 0), "r_handR": (.35, 0, 0)}

    def walk(self, t):
        return self.pose({**self.LEAN, "s_handL": (.04, .16 + .10 * math.sin(TAU * t), .04), "s_handR": (-.04, .16 - .10 * math.sin(TAU * t), .04)}, t)

    def run(self, t):
        k = {n: tuple(1.7 * x for x in v) for n, v in self.LEAN.items()}
        return self.pose({**k, "move": (0, -.05, .04)}, t, 1.2)

    @staticmethod
    def mix(a, b, u):
        return {n: tuple(x + (y - x) * u for x, y in zip(a.get(n, (0, 0, 0)), b.get(n, (0, 0, 0)))) for n in set(a) | set(b)}

    def seq(self, t, frames, calm=.4, spin=1):
        for (t0, a), (t1, b) in zip(frames, frames[1:]):
            if t <= t1:
                return self.pose(self.mix(a, b, sm(0, 1, (t - t0) / max(t1 - t0, 1e-6))), t, calm, spin)
        return self.pose(frames[-1][1], t, calm, spin)

    # punho de pedra de cima para baixo ("slam", padrão)
    UP = {"move": (0, .10, .16), "r_body": (-.20, 0, .30), "r_head": (.12, 0, -.20), "s_padL": (.02, .04, .22), "r_padL": (0, -.45, 0), "s_handL": (-.10, .10, 1.62), "r_handL": (-2.5, 0, 0),
          "s_handR": (.02, -.18, .05), "r_handR": (-.5, 0, 0), "r_tail1": (-.20, 0, 0), "r_tail2": (-.25, 0, 0), "s_crown": (0, 0, .10)}
    DOWN = {"move": (0, -.20, -.46), "r_body": (.34, 0, -.22), "r_head": (-.22, 0, .16), "s_padL": (-.06, -.24, -.10), "s_handL": (-.48, -.86, -.28), "r_handL": (-.45, 0, 0), "s_handR": (-.18, .30, .16), "r_handR": (.6, 0, 0),
            "r_tail1": (.45, 0, 0), "r_tail2": (.40, 0, 0), "s_crown": (0, 0, .22), "s_tail2": (0, .06, .20), "s_tail1": (0, .04, .10)}

    def windup(self, t):
        return self.seq(t, [(0, {}), (.70, self.UP), (1, {**self.UP, "s_handL": (-.10, .16, 1.70)})])

    def attack(self, t):
        return self.seq(t, [(0, self.UP), (.13, self.DOWN), (.42, self.DOWN), (1, {})])

    # garra de cristal na horizontal ("sweep")
    BACK = {"r_body": (.02, 0, -.62), "r_head": (0, 0, .45), "s_handR": (-.26, .34, .38), "r_handR": (-.9, 0, -.6), "r_clawR": (-.55, 0, 0), "s_padR": (-.06, .08, .06), "s_handL": (.0, -.14, .06), "move": (0, .08, .02)}
    ACROSS = {"r_body": (.12, 0, .72), "r_head": (0, 0, -.50), "s_handR": (.72, -.78, .22), "r_handR": (-1.0, 0, .9), "r_clawR": (.25, 0, 0), "s_padR": (.10, -.16, 0), "s_handL": (.10, .20, .06), "move": (0, -.14, -.05), "r_tail1": (0, 0, -.4)}

    def windup_sweep(self, t):
        return self.seq(t, [(0, {}), (.70, self.BACK), (1, {**self.BACK, "r_body": (.02, 0, -.70)})])

    def attack_sweep(self, t):
        return self.seq(t, [(0, self.BACK), (.08, self.mix(self.BACK, self.ACROSS, .45)), (.18, self.ACROSS), (.38, self.ACROSS), (1, {})])

    # rajada de lascas ("aim"): as peças se afastam, o núcleo aparece e as lascas giram depressa
    WIDE = {"move": (0, .10, .18), "r_body": (-.14, 0, 0), "s_padL": (.20, .04, .12), "s_padR": (-.20, .04, .12), "s_handL": (.10, -.30, .52), "s_handR": (-.10, -.30, .52), "r_handL": (-1.3, 0, .2), "r_handR": (-1.3, 0, -.2), "r_clawR": (-.5, 0, 0),
            "s_head": (0, .02, .10), "s_crown": (0, 0, .20), "s_tail1": (0, 0, -.06), "s_tail2": (0, 0, -.10)}
    PUSH = {"move": (0, -.16, .06), "r_body": (.20, 0, 0), "r_head": (-.12, 0, 0), "s_handL": (-.22, -.66, .50), "s_handR": (.22, -.66, .50), "r_handL": (-1.7, 0, 0), "r_handR": (-1.7, 0, 0), "r_clawR": (-.8, 0, 0), "r_tail1": (.3, 0, 0), "r_tail2": (.3, 0, 0)}

    def windup_aim(self, t):
        return self.seq(t, [(0, {}), (.60, self.WIDE), (1, {**self.WIDE, "move": (0, .14, .22)})], .5, 8)

    def attack_aim(self, t):
        return self.seq(t, [(0, self.WIDE), (.12, self.PUSH), (.40, self.PUSH), (1, {})], .4, 2)


    # explosão ("nova"): encolhe tudo em volta do núcleo, girando, e estoura para fora
    TIGHT = {"move": (0, 0, .30), "s_padL": (-.22, -.02, -.12), "s_padR": (.22, -.02, -.12), "s_handL": (-.62, -.30, .20), "s_handR": (.58, -.24, .22), "r_handL": (-.5, 0, -.5), "r_handR": (-.5, 0, .5), "s_head": (0, .04, -.16), "s_crown": (0, 0, -.16),
             "s_tail1": (0, 0, .10), "s_tail2": (0, 0, .20), "r_body": (.10, 0, 0)}
    BLAST = {"move": (0, 0, .10), "s_padL": (.42, .06, .20), "s_padR": (-.42, .06, .20), "s_handL": (.55, .10, .42), "s_handR": (-.55, .10, .42), "r_handL": (0, -1.3, 0), "r_handR": (0, 1.3, 0), "s_head": (0, .02, .26), "s_crown": (0, 0, .36),
             "s_tail1": (0, 0, -.10), "s_tail2": (0, 0, -.16), "r_body": (-.16, 0, 0), "r_head": (-.15, 0, 0), "s_orbit": (0, 0, .25)}

    def windup_nova(self, t):
        return self.seq(t, [(0, {}), (.70, self.TIGHT), (1, self.TIGHT)], .3, 16)

    def attack_nova(self, t):
        return self.seq(t, [(0, self.TIGHT), (.10, self.BLAST), (.48, self.BLAST), (1, {})], .3, 8)


CLIPS = {"idle": ("idle", 4.8, True), "walk": ("walk", 1.8, True), "run": ("run", 1.2, True), "windup": ("windup", .95, False), "attack": ("attack", .95, False),
         "windup_sweep": ("windup_sweep", .65, False), "attack_sweep": ("attack_sweep", .80, False), "windup_aim": ("windup_aim", .85, False), "attack_aim": ("attack_aim", .80, False),
         "windup_nova": ("windup_nova", 1.1, False), "attack_nova": ("attack_nova", 1.0, False)}


def main():
    folder = sys.argv[sys.argv.index("--preview") + 1] if "--preview" in sys.argv else ""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m, g = model()
    obj, glow = m.object(NAME), g.object("glow")
    face_out(obj, m)
    face_out(glow, g)
    obj.data.polygons.foreach_set("use_smooth", [False] * len(obj.data.polygons))
    arm = Q.build(obj, B)
    K.attach(obj, arm)
    K.attach(glow, arm)
    rig = Elemental()
    Q.bake(arm, CLIPS, lambda pose, t: getattr(rig, pose)(t), {"body", *LOOSE})
    Q.export(NAME)
    print("## OK", NAME, len(obj.data.vertices), "vértices", sum(len(p.vertices) - 2 for p in obj.data.polygons), "triângulos")
    if folder:
        K.sheet(arm, CLIPS, folder, "elem", (0, 0, 1.6), 4.2, only=("windup_nova", "attack_nova"))


if __name__ == "__main__":
    main()

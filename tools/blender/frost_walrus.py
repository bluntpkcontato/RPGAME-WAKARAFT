"""Morsa Couraçada: corpo gordo com dobras, presas grandes e placas de gelo no dorso.

    blender -b -P tools/blender/frost_walrus.py -- [--preview pasta]     -> frost_walrus.glb

Anda aos trancos, com as duas nadadeiras da frente juntas (presas ao chão por IK); a
investida ("charge") é de barriga, deslizando.
"""
import bpy, math, random, sys, pathlib
from mathutils import Vector as V
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import beast_kit as K
import quadruped_rig as Q
from beast_kit import hexc, mixc, sm, TAU

NAME = "frost_walrus"
rnd = random.Random(5)
HIDE, FOLD, BELLY, PINK = hexc("9a6a58"), hexc("553a3c"), hexc("c79a80"), hexc("b98474")
ICE, ICE_D, ICE_L = hexc("5fa6d2"), hexc("2a5480"), hexc("d8f4ff")
IVORY, IVORY_D, DARK, BRISTLE = hexc("fbf3dc"), hexc("c3a877"), hexc("221a1e"), hexc("e9dcbf")

# corpo da cauda à nuca: y, z do centro, meia largura, meia altura, inclinação da seção
BODY = [(1.62, .20, .10, .08, 0), (1.42, .27, .24, .20, 0), (1.10, .42, .43, .38, 0), (.65, .60, .62, .57, .05), (.15, .72, .72, .69, .05),
        (-.32, .84, .70, .72, -.10), (-.70, 1.06, .56, .60, -.45), (-.96, 1.32, .42, .44, -.75), (-1.10, 1.50, .34, .34, -.70)]
B = {
    "body": (V((0, .55, .60)), V((0, .05, .68)), None),
    "chest": (V((0, .05, .68)), V((0, -.62, 1.00)), "body"),
    "neck": (V((0, -.62, 1.00)), V((0, -1.02, 1.42)), "chest"),
    "head": (V((0, -1.02, 1.42)), V((0, -1.62, 1.44)), "neck"),
    "tail1": (V((0, .55, .60)), V((0, 1.08, .42)), "body"),
    "tail2": (V((0, 1.08, .42)), V((0, 1.62, .20)), "tail1"),
}
for n, s in (("L", 1), ("R", -1)):
    B["arm" + n] = (V((.52 * s, -.42, .74)), V((.74 * s, -.26, .42)), "chest")
    B["fore" + n] = (V((.74 * s, -.26, .42)), V((.82 * s, -.50, .10)), "arm" + n)
    B["hand" + n] = (V((.82 * s, -.50, .10)), V((1.02 * s, -.92, .03)), "fore" + n)
    B["fin" + n] = (V((.10 * s, 1.50, .20)), V((.42 * s, 2.05, .06)), "tail2")
SPINE = ("tail2", "tail1", "body", "chest", "neck", "head")


def along(p):
    """Pesos do tronco: mistura suave entre os ossos vizinhos, pelo comprimento."""
    cuts = [(1.08, .22), (.55, .22), (.05, .25), (-.62, .22), (-1.04, .14)]     # y da junta, meia faixa
    y = p.y + (p.z - .8) * (.35 if p.y < -.3 else 0)
    w, left = {}, 1.
    for (at, band), bone in zip(cuts, SPINE):
        k = sm(at - band, at + band, y)
        w[bone] = left * k
        left *= 1 - k
    w["head"] = left
    return {b: x for b, x in w.items() if x > .01}


def rows():
    out = []
    for i, (y, z, a, b, tilt) in enumerate(K.spline(BODY, 64)):
        u = i / 63
        fold = .5 + .5 * math.sin(u * 62)
        deep = .030 * sm(.35, .75, u) + .010        # dobras de gordura, mais fundas no pescoço
        out.append((y, max(z, b * .98 + .01), a * (1 - deep * fold * 1.6), b * (1 - deep * fold), tilt))
    return out


def skin_color(u, t, p):
    fold = .5 + .5 * math.sin(u * 62)
    up = math.sin(t)
    c = mixc(HIDE, FOLD, fold * .55 * sm(.25, .8, u) + .22 * sm(.2, 1, up))
    c = mixc(c, BELLY, sm(.1, .85, -up) * .85)
    return mixc(c, PINK, .35 * (.5 + .5 * math.sin(p.x * 13 + p.y * 7) * math.sin(p.y * 11 - p.z * 9)))


def plate(m, u, ang, wide, long, thick, body):
    """Placa grossa por cima do dorso: contorno de escudo, quina no meio e borda clara."""
    n = len(body)
    def at(uu, a, lift):
        i = max(0., min(n - 1.001, uu * (n - 1)))
        k, f = int(i), i % 1
        y, z, rx, rz, tilt = (body[k][q] * (1 - f) + body[k + 1][q] * f for q in range(5))
        up = math.sin(a) * (rz + lift)
        return V((math.cos(a) * (rx + lift), y - up * math.sin(tilt), z + up * math.cos(tilt)))
    P, C, W, F = [], [], [], []
    GX, GY = 8, 6
    ws = along(at(u, ang, 0))
    for layer in (0, 1):
        for j in range(GY + 1):
            v = j / GY * 2 - 1                                   # -1 atrás, 1 na frente
            half = math.sqrt(max(0, 1 - abs(v) ** 2.6)) * (1 - .22 * v)
            for i in range(GX + 1):
                x = i / GX * 2 - 1
                rim = max(abs(x), abs(v)) ** 4
                ridge = (1 - abs(x)) * .75
                lift = -.04 if layer == 0 else thick * (.62 + ridge) * (1 - .55 * rim) + thick * .9 * sm(.2, -1, v)
                P.append(at(u + v * long, ang + x * half * wide, lift))
                C.append(mixc(mixc(ICE_D, ICE, .3 + ridge), ICE_L, rim * .75 + .5 * sm(.8, 1, 1 - abs(x))))
                W.append(ws)
    off = (GX + 1) * (GY + 1)
    for j in range(GY):
        for i in range(GX):
            a, b = j * (GX + 1) + i, j * (GX + 1) + i + 1
            c, d = a + GX + 1, b + GX + 1
            F += [(a, b, d, c), (a + off, c + off, d + off, b + off)]
    edge = [i for i in range(GX + 1)] + [j * (GX + 1) + GX for j in range(1, GY + 1)] + [GY * (GX + 1) + i for i in range(GX - 1, -1, -1)] + [j * (GX + 1) for j in range(GY - 1, 0, -1)]
    F += [(a, b, b + off, a + off) for a, b in zip(edge, edge[1:] + edge[:1])]
    m.add(P, F, C, W)
    return at, ws


def flipper(m, pts, wide, thick, weight, claws, claw_bone):
    """Nadadeira: tira chata que abre em leque, com unhas."""
    P, C, W, F = [], [], [], []
    path = K.spline([tuple(p) for p in pts], 12)
    n, S = len(path), 12
    for i, p in enumerate(path):
        u = i / (n - 1)
        a, b = V(path[max(0, i - 1)]), V(path[min(n - 1, i + 1)])
        d = (b - a).normalized()
        side = d.cross(V((0, 0, 1))).normalized()
        up = side.cross(d).normalized()
        wd, th = (K.spline([(x,) for x in wide], n)[i][0], K.spline([(x,) for x in thick], n)[i][0])
        for k in range(S):
            t = TAU * k / S
            groove = 1 + .16 * math.sin(math.cos(t) * 8) * sm(.55, .9, u)
            P.append(V(p) + side * math.cos(t) * wd + up * math.sin(t) * th * groove)
            C.append(mixc(mixc(HIDE, FOLD, .25 + .55 * u), BELLY, .4 * sm(0, 1, -math.sin(t))))
            W.append(weight(u))
    for i in range(n - 1):
        for k in range(S):
            j = (k + 1) % S
            F.append((i * S + k, i * S + j, (i + 1) * S + j, (i + 1) * S + k))
    F += [tuple(range(S)), tuple((n - 1) * S + k for k in range(S))]
    m.add(P, F, C, W)
    end, d = V(path[-1]), (V(path[-1]) - V(path[-2])).normalized()
    side = d.cross(V((0, 0, 1))).normalized()
    for k in range(claws):
        x = (k / (claws - 1) - .5) * 1.7
        m.spike(end + side * x * wide[-1] - d * .03 + V((0, 0, .015)), d + side * x * .3, .11, .026, DARK, {claw_bone: 1.}, IVORY_D)


def model():
    m, g = K.Mesh(), K.Mesh()
    body = rows()
    K.loft(m, body, 40, skin_color, lambda u, t, p: along(p))
    # --- couraça: fileira central, duas de lado, cada placa por cima da de trás ---
    for k in range(6):
        u = .25 + k * .108
        at, ws = plate(m, u, TAU / 4, .46, .078, .085, body)
        m.spike(at(u - .03, TAU / 4, .10), V((0, .55, 1)), .20 + .10 * math.sin(math.pi * (k + 1) / 7), .075, ICE_D, ws, ICE_L, sides=6, bend=V((0, .5, 0)))
        for s in (1, -1):
            if k < 5:
                a = TAU / 4 - s * .92
                at, ws = plate(m, u + .045, a, .40, .066, .065, body)
                m.spike(at(u + .03, a, .06), V((s * .9, .45, .5)), .15, .052, ICE_D, ws, ICE_L, sides=5)
    # --- cabeça ---
    H = {"head": 1.}
    c = V((0, -1.24, 1.55))
    def skull(d):
        return V((d.x * (.33 - .05 * max(0, -d.y)), d.y * .37, d.z * (.29 if d.z > 0 else .27)))
    m.blob(c, skull, lambda d: mixc(mixc(HIDE, FOLD, .35 * sm(0, 1, d.z) + .15 * math.sin(d.y * 14)), BELLY, .7 * sm(.1, .8, -d.z)), H, 36, 24)
    for s in (1, -1):               # bochechas de bigode
        pad = V((.150 * s, -1.545, 1.455))
        fat = lambda d, s=s: V((d.x * .185, d.y * .165, d.z * .165))
        m.blob(pad, fat, lambda d: mixc(BELLY, PINK, .5 + .5 * math.sin(d.x * 17) * math.sin(d.z * 17)), H, 24, 16)
        for r in range(3):
            for q in range(6):
                a, e = -.75 + q * .34, .38 - r * .42
                d = V((s * (.28 + .5 * (a + .75) / 1.7), -math.cos(a) * math.cos(e), math.sin(e) - .15)).normalized()
                m.spike(pad + fat(d) * .97, d + V((s * .35, 0, -.55)), rnd.uniform(.15, .24), .013, BRISTLE, H, IVORY, sides=4, bend=V((0, 0, -.6)))
        # presas: descem, abrem de leve e voltam para trás
        path = K.spline([(.135, -1.56, 1.40), (.160, -1.64, 1.16), (.185, -1.665, .86), (.180, -1.59, .54)], 14)
        m.tube([V((x * s, y, z)) for x, y, z in path], [.086 * (1 - .93 * (i / 13) ** 2.4) for i in range(14)], 10,
               lambda u, t: mixc(mixc(IVORY_D, IVORY, sm(0, .35, u)), (1, 1, 1), .5 * sm(.7, 1, u)), lambda u: H)
        # olho pequeno, pálpebra pesada
        eye = V((.232 * s, -1.475, 1.660))
        m.blob(eye - V((.012 * s, -.012, 0)), lambda d: d * .066, lambda d: FOLD, H, 14, 10)
        g.blob(eye + V((.012 * s, -.018, -.004)), lambda d: d * .043, lambda d: mixc(hexc("2a1210"), hexc("ff9a3c"), sm(.45, .75, V((.55 * s, -.8, .1)).normalized().dot(d))) if d.z < .75 else (1, 1, 1), H, 14, 10)
        m.tube([V((.150 * s, -1.575, 1.685)), V((.225 * s, -1.525, 1.735)), V((.300 * s, -1.42, 1.742)), V((.330 * s, -1.32, 1.700))], [.020, .040, .038, .012], 8, lambda u, t: mixc(HIDE, FOLD, .6 - t * .3), lambda u: H)
        m.blob(V((.045 * s, -1.690, 1.555)), lambda d: V((d.x * .024, d.y * .02, d.z * .034)), lambda d: DARK, H, 10, 8)
    m.blob(V((0, -1.625, 1.555)), lambda d: V((d.x * .115, d.y * .085, d.z * .075)), lambda d: mixc(FOLD, DARK, .35), H, 18, 12)
    m.blob(V((0, -1.50, 1.300)), lambda d: V((d.x * .135, d.y * .12, d.z * .085)), lambda d: mixc(BELLY, PINK, .5), H, 18, 12)
    # testeira de gelo
    for k, (y, z, r) in enumerate(((-1.44, 1.80, .15), (-1.26, 1.87, .19), (-1.05, 1.86, .20))):
        m.blob(V((0, y, z)), lambda d, r=r: V((d.x * r * 1.15, d.y * r * .85 + .03 * d.z, d.z * r * .36 + r * .22 * (1 - abs(d.x)) * (d.z > 0))), lambda d: mixc(mixc(ICE_D, ICE, .4 + d.z * .5), ICE_L, sm(.55, .95, abs(d.x)) + .6 * sm(.93, 1, d.z)), H, 16, 10)
        m.spike(V((0, y + .02, z + r * .45)), V((0, .35, 1)), .10 + .05 * k, .05, ICE_D, H, ICE_L, sides=6)
    # --- nadadeiras ---
    for n, s in (("L", 1), ("R", -1)):
        a, f, h, fin = B["arm" + n], B["fore" + n], B["hand" + n], B["fin" + n]
        def front(u, n=n):
            k1, k2, k3 = sm(.05, .28, u), sm(.34, .50, u), sm(.60, .74, u)
            return {b: x for b, x in (("chest", 1 - k1), ("arm" + n, k1 * (1 - k2)), ("fore" + n, k2 * (1 - k3)), ("hand" + n, k3)) if x > .01}
        flipper(m, [a[0] - V((.14 * s, 0, -.02)), a[1], f[1], (h[0] + h[1]) / 2, h[1]], [.24, .20, .17, .22, .20], [.20, .15, .09, .045, .022], front, 5, "hand" + n)
        flipper(m, [fin[0] - V((0, .15, 0)), fin[0].lerp(fin[1], .4), fin[1]], [.13, .17, .25], [.12, .06, .025], lambda u, n=n: {"tail2": 1 - sm(0, .3, u), "fin" + n: sm(0, .3, u)}, 5, "fin" + n)
    return m.object(NAME), g.object("glow")


# --- poses -----------------------------------------------------------------------------

REST = {n: B["fore" + n][1] for n in "LR"}


class Walrus:
    def pose(self, k, plant=None, hands=(0, 0, 0)):
        """k: ângulos por osso, "move" do corpo; plant: deslocamento do punho por lado (None = solto)."""
        ik = {}
        for n, s in (("L", 1), ("R", -1)):
            off = V((plant or {}).get(n, (0, 0, 0)))
            ik[("arm" + n, "fore" + n, (s, .7, .35))] = REST[n] + off
        k = dict(k)
        for _ in range(40):              # a cauda nunca entra no chão
            D, P = K.bend(B, {b: v for b, v in k.items() if b != "move"}, k.get("move", (0, 0, 0)), ik)
            low1 = P["tail2"].z < .38
            if not low1 and (P["tail2"] + D["tail2"] @ (B["tail2"][1] - B["tail2"][0])).z > .185:
                break
            b = "tail1" if low1 else "tail2"
            x, y, z = k.get(b, (0, 0, 0))
            k[b] = (x + .03, y, z)
        for n, s in (("L", 1), ("R", -1)):
            D["hand" + n] = Q.rot(hands[0], hands[1] * s, hands[2] * s)
        return D, P

    def gallop(self, t, T, stride, lift, k):
        """As duas nadadeiras plantam juntas, o peito passa por cima e a barriga vem atrás em onda."""
        duty = .58
        w = lambda p: math.sin(TAU * (t + p))
        plant = {}
        for n, late in (("L", 0.), ("R", .05)):
            ph = (t + late) % 1
            if ph < duty:
                y, z = -stride * duty / 2 + stride * ph, 0.
            else:
                u = (ph - duty) / (1 - duty)
                y, z = stride * duty / 2 - stride * duty * (u * u * (3 - 2 * u)), lift * math.sin(math.pi * u)
            plant[n] = (0, y, z)
        up = w(.02)
        return self.pose({"move": (0, .03 * k * w(.3), .05 * k * (1 + w(-.28))), "body": (.075 * k * w(-.22), .03 * k * math.sin(TAU * t), 0), "chest": (-.13 * k * up, 0, 0), "neck": (.05 * k * w(-.12), 0, 0),
                          "head": (.10 * k * w(-.2), 0, 0), "tail1": (.15 * k * w(-.38), 0, 0), "tail2": (.20 * k * w(-.52), 0, 0),
                          "finL": (.2 * k * w(-.6), 0, .10), "finR": (.2 * k * w(-.6), 0, -.10)}, plant, (-.5 * max(0, math.sin(math.pi * max(0, (t % 1 - duty) / (1 - duty)))), 0, 0))

    def walk(self, t):
        return self.gallop(t, .95, 1.05, .14, 1.)

    def run(self, t):
        return self.gallop(t, .58, 1.70, .22, 1.7)

    def idle(self, t):
        w = lambda f, p=0.: math.sin(TAU * (f * t + p))
        look = .32 * (sm(.15, .25, t) - sm(.42, .52, t)) - .28 * (sm(.60, .70, t) - sm(.86, .96, t))
        return self.pose({"move": (0, 0, .012 * w(2)), "body": (.010 * w(2), 0, 0), "chest": (-.025 * w(2, -.05), .03 * w(1), look * .15), "neck": (.02 * w(2, -.1), 0, look * .35), "head": (.03 * w(2, -.2), .05 * w(1, .2), look * .6),
                          "tail1": (0, 0, .05 * w(1)), "tail2": (.03 * w(2), 0, .10 * w(1, -.1)), "finL": (0, 0, .12 + .10 * w(2, .2)), "finR": (0, 0, -.12 + .10 * w(2, .4))})

    @staticmethod
    def mix(a, b, u):
        return {n: tuple(x + (y - x) * u for x, y in zip(a.get(n, (0, 0, 0)), b.get(n, (0, 0, 0)))) for n in set(a) | set(b)}

    def seq(self, t, frames):
        for (t0, a), (t1, b) in zip(frames, frames[1:]):
            if t <= t1:
                k = self.mix(a, b, sm(0, 1, (t - t0) / max(t1 - t0, 1e-6)))
                break
        else:
            k = dict(frames[-1][1])
        hands = k.pop("hands", (0, 0, 0))
        p = {n: k.pop("p" + n, (0, 0, 0)) for n in "LR"}
        return self.pose(k, p, hands)

    # cravada de presas ("slam"): empina o peito inteiro e despenca
    UP = {"move": (0, .16, .04), "body": (-.16, 0, 0), "chest": (-.52, 0, 0), "neck": (-.28, 0, 0), "head": (.20, 0, 0), "tail1": (.24, 0, 0), "tail2": (.14, 0, 0), "pL": (.06, -.06, .62), "pR": (-.06, -.06, .62), "hands": (.7, .3, 0)}
    HIT = {"move": (0, -.16, -.03), "body": (.08, 0, 0), "chest": (.17, 0, 0), "neck": (.26, 0, 0), "head": (.02, 0, 0), "tail1": (-.10, 0, 0), "tail2": (-.24, 0, 0), "pL": (.12, .02, 0), "pR": (-.12, .02, 0), "hands": (0, 0, .15)}

    def windup(self, t):
        dip = {"chest": (.08, 0, 0), "neck": (.14, 0, 0), "head": (.1, 0, 0), "move": (0, .05, 0)}
        return self.seq(t, [(0, {}), (.22, dip), (.75, self.UP), (1, {**self.UP, "chest": (-.57, 0, 0)})])

    def attack(self, t):
        return self.seq(t, [(0, self.UP), (.14, self.HIT), (.24, {**self.HIT, "neck": (.20, 0, 0)}), (.48, self.HIT), (1, {})])

    # varrida de presas ("sweep")
    def side(self, s, low=0.):
        return {"move": (.05 * s, 0, 0), "body": (0, 0, .06 * s), "chest": (.02 + low, 0, .22 * s), "neck": (.06 + low, 0, .38 * s), "head": (.10, -.42 * s, .42 * s), "tail1": (0, 0, -.16 * s), "tail2": (0, 0, -.22 * s)}

    def windup_sweep(self, t):
        return self.seq(t, [(0, {}), (.7, self.side(-1)), (1, self.side(-1.1))])

    def attack_sweep(self, t):
        return self.seq(t, [(0, self.side(-1.1)), (.10, self.side(0, .10)), (.22, self.side(1.1, .05)), (.42, self.side(1.05)), (1, {})])

    # investida deslizando ("charge"): recolhe, joga o peito no chão e vai de barriga
    COIL = {"move": (0, .26, .02), "body": (-.05, 0, 0), "chest": (-.24, 0, 0), "neck": (.05, 0, 0), "head": (.10, 0, 0), "tail1": (.10, 0, 0), "tail2": (.40, 0, 0), "pL": (0, -.10, 0), "pR": (0, -.10, 0)}
    SLIDE = {"move": (0, -.10, -.07), "body": (.10, 0, 0), "chest": (.20, 0, 0), "neck": (-.26, 0, 0), "head": (-.30, 0, 0), "tail1": (-.20, 0, 0), "tail2": (-.30, 0, 0), "pL": (.22, .72, .16), "pR": (-.22, .72, .16),
             "hands": (0, .25, 2.5), "finL": (-.2, 0, -.3), "finR": (-.2, 0, .3)}

    def windup_charge(self, t):
        c = self.COIL
        stomp = {**c, "chest": (-.32, 0, 0), "pL": (0, -.10, .16), "pR": (0, -.10, .16)}
        return self.seq(t, [(0, {}), (.30, c), (.45, stomp), (.58, c), (.75, stomp), (.88, c), (1, c)])

    def attack_charge(self, t):
        a, b = {**self.SLIDE, "body": (.10, .05, 0)}, {**self.SLIDE, "body": (.10, -.05, 0)}
        return self.seq(t, [(0, self.COIL), (.12, a), (.30, b), (.48, a), (.60, self.SLIDE), (1, {})])


CLIPS = {"idle": ("idle", 4.0, True), "walk": ("walk", .95, True), "run": ("run", .58, True), "windup": ("windup", .95, False), "attack": ("attack", .90, False),
         "windup_sweep": ("windup_sweep", .60, False), "attack_sweep": ("attack_sweep", .80, False), "windup_charge": ("windup_charge", .95, False), "attack_charge": ("attack_charge", 1.25, False)}


def main():
    folder = sys.argv[sys.argv.index("--preview") + 1] if "--preview" in sys.argv else ""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    obj, glow = model()
    arm = Q.build(obj, B)
    K.attach(obj, arm)
    K.attach(glow, arm)
    rig = Walrus()
    Q.bake(arm, CLIPS, lambda pose, t: getattr(rig, pose)(t), {"body"})
    Q.export(NAME)
    print("## OK", NAME, len(obj.data.vertices), "vértices", sum(len(p.vertices) - 2 for p in obj.data.polygons), "triângulos")
    if folder:
        K.sheet(arm, CLIPS, folder, "walrus", (0, 0, .95), 4.6, only=("walk", "windup", "attack", "attack_charge"))


if __name__ == "__main__":
    main()

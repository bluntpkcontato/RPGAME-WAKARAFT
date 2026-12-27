"""Coruja das Neves: penas modeladas uma a uma, sempre no ar; mergulha com as garras.

    blender -b -P tools/blender/frost_owl.py -- [--preview pasta]     -> frost_owl.glb

O corpo do jogo fica no chão; a altura do voo (HOVER) está na própria malha.
"""
import bpy, math, random, sys, pathlib
from mathutils import Vector as V
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import beast_kit as K
import quadruped_rig as Q
from beast_kit import hexc, mixc, sm, TAU

NAME = "frost_owl"
rnd = random.Random(3)
WHITE, SHADE, BAR, ICE = hexc("fbfdff"), hexc("b9cbe0"), hexc("2b3550"), hexc("7cc4ea")
DARK, BEAK, SKIN = hexc("1b1f2b"), hexc("2f3648"), hexc("d9b98a")
B = {
    "body": (V((0, .10, 1.05)), V((0, .02, 1.50)), None),
    "head": (V((0, -.02, 1.56)), V((0, -.30, 1.74)), "body"),
    "tail1": (V((0, .22, 1.02)), V((0, .66, .82)), "body"),
}
for n, s in (("L", 1), ("R", -1)):
    B["wing1" + n] = (V((.20 * s, .06, 1.46)), V((.60 * s, .10, 1.52)), "body")
    B["wing2" + n] = (V((.60 * s, .10, 1.52)), V((1.02 * s, -.06, 1.52)), "wing1" + n)
    B["wing3" + n] = (V((1.02 * s, -.06, 1.52)), V((1.62 * s, .10, 1.50)), "wing2" + n)
    B["leg" + n] = (V((.12 * s, .04, 1.02)), V((.13 * s, -.03, .76)), "body")
    B["claw" + n] = (V((.13 * s, -.03, .76)), V((.14 * s, -.22, .68)), "leg" + n)


def feather(m, at, way, face, length, width, color, ws, droop=0., thick=.012, bars=0):
    """Pena: lâmina fina com nervura, larga no meio, ponta redonda e barras escuras."""
    d = way.normalized()
    f = (face - d * face.dot(d)).normalized()
    side = d.cross(f)
    prof = [(0, .35), (.12, .70), (.30, .95), (.45, 1.), (.60, 1.), (.74, .92), (.87, .70), (.96, .38), (1, .05)]
    P, C, W, F = [], [], [], []
    for i, (u, w) in enumerate(prof):
        c = at + d * length * u - f * droop * length * u * u
        dark = bars and (i % 2 == 0) and 0 < i < 8
        col = mixc(color, BAR, .95) if dark else mixc(mixc(color, SHADE, .55 * (1 - u)), color, u)
        for q, tint in ((side * width * w, 0), (f * thick, .25), (-side * width * w, 0), (-f * thick, 0)):
            P.append(c + q)
            C.append(mixc(col, WHITE, tint))
            W.append(ws)
    n = len(prof)
    for i in range(n - 1):
        for k in range(4):
            j = (k + 1) % 4
            F.append((i * 4 + k, i * 4 + j, (i + 1) * 4 + j, (i + 1) * 4 + k))
    F += [(0, 1, 2, 3), tuple((n - 1) * 4 + k for k in range(4))]
    m.add(P, F, C, W)


def lay(way, n, lift):
    """Direção da pena deitada sobre a pele, com a ponta levantada."""
    return (way - n * way.dot(n)).normalized() + n * lift


def wing(m, s, n):
    up = V((0, 0, 1))
    b1, b2, b3 = (B["wing%d%s" % (i, n)] for i in (1, 2, 3))
    pts = [b1[0] - V((.10 * s, 0, .02)), b1[0], b1[1], b2[1], b3[0].lerp(b3[1], .35)]
    names = ["body", "wing1" + n, "wing2" + n, "wing3" + n]
    def arm(u):
        x = u * 4
        a, b, c = sm(.6, 1.2, x), sm(1.7, 2.3, x), sm(2.7, 3.3, x)
        return {k: v for k, v in zip(names, (1 - a, a * (1 - b), b * (1 - c), c)) if v > .01}
    path = [V(p) for p in K.spline([tuple(p) for p in pts], 17)]
    m.tube(path, [.10, .10, .095, .09, .085, .08, .075, .07, .066, .062, .058, .055, .05, .046, .04, .03, .012], 8, lambda u, t: mixc(SHADE, WHITE, .5 + .5 * t), arm)
    # rêmiges: secundárias no antebraço, primárias em leque na mão
    for k in range(7):
        u = k / 6
        base = b1[0].lerp(b1[1], .25 + u * 1.5) if u < .5 else b2[0].lerp(b2[1], (u - .5) * 1.9)
        bone = "wing1" + n if u < .5 else "wing2" + n
        feather(m, base + V((0, .02, -.012 * k / 6)), V((.10 * s + .10 * s * u, 1, -.03)), up, .50 + .08 * u, .085, WHITE, {bone: 1.}, .10, bars=1)
    for k in range(9):
        u = k / 8
        a = 1.38 - u * 1.22                                   # 0 = para fora, pi/2 = para trás
        base = b3[0].lerp(b3[1], .02 + .52 * u)
        feather(m, base + V((0, .01, .010 - .010 * u)), V((math.cos(a) * s, math.sin(a), 0)), up, .60 + .26 * math.sin(u * 2.4), .078 - .016 * u, mixc(WHITE, ICE, .15 + .35 * u), {"wing3" + n: 1.}, .08, bars=1)
    # coberteiras em cima e embaixo
    for row, (back, size, lift) in enumerate(((.13, .30, .030), (.03, .24, .055))):
        for k in range(12):
            u = (k + .5 * row) / 12
            x = .5 + u * 3.1
            seg = min(2, int(x - .5)) if x < 3.3 else 2
            p = path[min(16, int((x / 4) * 16) + 1)]
            bone = names[1 + min(2, max(0, int((x - .9))))]
            way = V((s * (.15 + .55 * sm(.6, 1, u)), 1, -.02))
            feather(m, p + V((0, back - .04, lift)), way, up, size, .070, mixc(WHITE, SHADE, .15 * row), {bone: 1.}, .12, bars=1 - row)
            if row == 0:
                feather(m, p + V((0, .02, -.045)), way, -up, size, .070, SHADE, {bone: 1.}, .05)


def model():
    m, g = K.Mesh(), K.Mesh()
    BODY, H = {"body": 1.}, {"head": 1.}
    c = V((0, .06, 1.26))
    egg = lambda d: V((d.x * .27 * (1 + .10 * d.z), d.y * .25 + .05 * d.z * d.z * (d.y < 0) * d.y, d.z * .37)) + V((0, -.10 * d.z, 0))
    m.blob(c, egg, lambda d: mixc(SHADE, WHITE, .55 + .4 * d.z), BODY, 28, 20)
    # peito e dorso: fileiras de penas de cima para baixo, com barrinhas
    for r in range(9):
        z = .92 - r * .215
        ring = math.sqrt(max(.02, 1 - z * z))
        cnt = max(5, int(17 * ring))
        for k in range(cnt):
            a = TAU * (k + .5 * (r % 2)) / cnt
            d = V((math.cos(a) * ring, math.sin(a) * ring, z)).normalized()
            p, nrm = c + egg(d), V((d.x, d.y, d.z * .6)).normalized()
            dark = d.y > -.2 or (r % 2 and rnd.random() < .7)
            feather(m, p * 1 + nrm * .004, lay(V((0, .25 * d.z, -1)), nrm, .20), nrm, rnd.uniform(.17, .21), .068, WHITE if d.y < .1 else mixc(WHITE, SHADE, .3), BODY, .15, .014, bars=int(dark))
    # cauda em leque
    for k in range(7):
        a = (k - 3) * .19
        feather(m, V((.045 * (k - 3), .20, 1.03 - .008 * abs(k - 3))), V((math.sin(a), 1, -.42)), V((0, .4, 1)), .56 - .03 * abs(k - 3), .075, WHITE, {"tail1": 1.}, .05, bars=1)
    # --- cabeça: grande, disco facial fundo e testa franzida ---
    hc = V((0, -.09, 1.76))
    skull = lambda d: V((d.x * .285, d.y * .245, d.z * .245))
    m.blob(hc, skull, lambda d: mixc(SHADE, WHITE, .6 + .5 * d.z), H, 28, 20)
    for r in range(6):
        z = .95 - r * .27
        ring = math.sqrt(max(.03, 1 - z * z))
        cnt = max(6, int(18 * ring))
        for k in range(cnt):
            a = TAU * (k + .5 * (r % 2)) / cnt
            d = V((math.cos(a) * ring, math.sin(a) * ring, z)).normalized()
            if d.y < -.45 and z < .72:
                continue
            nrm = V((d.x, d.y, d.z))
            feather(m, hc + skull(d) + nrm * .004, lay(V((0, 1.0, -.7)), nrm, .18), nrm, rnd.uniform(.13, .17), .060, WHITE, H, .15, .013, bars=int(rnd.random() < .45))
    for s in (1, -1):
        disc = V((.115 * s, -.285, 1.745))
        look = V((.30 * s, -1, .02)).normalized()
        right = look.cross(V((0, 0, 1))).normalized()
        up = right.cross(look)
        for q in range(16):                                   # raios de penas do disco
            a = TAU * q / 16
            out = right * math.cos(a) + up * math.sin(a)
            feather(m, disc + out * .045, out + look * .10, look, .115, .034, mixc(WHITE, SHADE, .25 + .35 * (q % 2)), H, .10, .010)
        m.blob(disc - look * .010, lambda d: d * .085, lambda d: DARK, H, 16, 12)
        eye = disc + look * .020
        aim = V((.12 * s, -1, .0)).normalized()
        g.blob(eye, lambda d: d * .074, lambda d, aim=aim, s=s: (1., 1., 1.) if d.dot((aim + V((-.28 * s, 0, .30))).normalized()) > .972 else (mixc(DARK, hexc("ffb21e"), sm(.90, .885, d.dot(aim))) if d.dot(aim) > .5 else hexc("e07a10")), H, 28, 20)
        # sobrancelha: três penas para fora e para cima, com ponta de gelo
        for q in range(4):
            feather(m, V(((.035 + .050 * q) * s, -.365 + .014 * q, 1.795 + .024 * q)), V((s * 1.0, .20 + .05 * q, .42 + .12 * q)), V((0, -1, .55)), .20 + .035 * q, .036, mixc(WHITE, ICE, .25 * q), H, -.10, .016)
    m.tube([V((0, -.330, 1.735)), V((0, -.400, 1.705)), V((0, -.425, 1.655)), V((0, -.405, 1.600))], [.034, .036, .024, .003], 8, lambda u, t: mixc(BEAK, hexc("7d8aa3"), .35 + .4 * t), lambda u: H)
    for k in range(9):                                        # barbicha
        feather(m, V(((k - 4) * .030, -.325 + .006 * abs(k - 4), 1.640)), V(((k - 4) * .10, -.15, -1)), V((0, -1, 0)), .13, .034, WHITE, H, .1, .010)
    # --- asas e pernas ---
    for n, s in (("L", 1), ("R", -1)):
        wing(m, s, n)
        leg, claw = B["leg" + n], B["claw" + n]
        L, F = {"leg" + n: 1.}, {"claw" + n: 1.}
        m.tube([leg[0] + V((0, 0, .06)), leg[0], leg[0].lerp(leg[1], .5), leg[1]], [.09, .105, .085, .055], 10, lambda u, t: mixc(SHADE, WHITE, .6 + .4 * t), lambda u: L)
        for k in range(14):
            a, z = TAU * k / 7, (k // 7) * .11
            o = V((math.cos(a), math.sin(a), 0))
            feather(m, leg[0] + o * (.095 - z * .2) - V((0, 0, .02 + z)), V((0, 0, -1)) + o * .12, o, .16, .042, WHITE, L, .1, .010)
        foot = claw[0]
        m.blob(foot, lambda d: V((d.x * .055, d.y * .06, d.z * .05)), lambda d: SHADE, F, 10, 8)
        for a, ln in ((-.55, .15), (0, .17), (.55, .15), (math.pi, .11)):
            d = V((math.sin(a) + .06 * s, -math.cos(a), 0)).normalized()
            m.tube([foot, foot + d * ln * .5 + V((0, 0, .012)), foot + d * ln + V((0, 0, -.018))], [.032, .032, .026], 7, lambda u, t: mixc(SKIN, WHITE, .35 * (1 - u)), lambda u: F)
            e = foot + d * ln + V((0, 0, -.018))
            m.tube([e - d * .01, e + d * .045 + V((0, 0, .004)), e + d * .080 + V((0, 0, -.035)), e + d * .082 + V((0, 0, -.085))], [.024, .024, .016, .002], 7, lambda u, t: mixc(DARK, hexc("66718a"), .4 * t), lambda u: F)
    return m.object(NAME), g.object("glow")


# --- poses -----------------------------------------------------------------------------

class Owl:
    """up1..3: quanto cada parte da asa sobe; back1..3: quanto recolhe para trás; leg: garras para a frente."""
    def pose(self, k):
        g = lambda n: k.get(n, 0.)
        j = {"body": (g("pitch"), g("roll"), g("yaw")), "head": (-g("pitch") * .85 + g("nod"), -g("roll") * .8, g("look")), "tail1": (g("tail"), 0, g("tside"))}
        for n, s in (("L", 1), ("R", -1)):
            for i in "123":
                j["wing" + i + n] = (g("twist") if i == "1" else 0, -s * g("up" + i), s * g("back" + i))
            j["leg" + n], j["claw" + n] = (-g("leg"), 0, 0), (-g("claw"), 0, 0)
        return K.bend(B, j, (g("x"), g("y"), g("z")))

    def flap(self, p, power, **more):
        """Uma batida: desce esticada e forte, sobe dobrada; a ponta sempre atrasada."""
        p = p % 1
        beat = lambda q: math.cos(TAU * (lambda x: x / .46 * .5 if x < .46 else .5 + (x - .46) / .54 * .5)(q % 1))
        fold = max(0., math.sin(TAU * (p - .50)))
        k = {"up1": .10 + .62 * power * beat(p), "up2": -.05 + .40 * power * beat(p - .09), "up3": .02 + .46 * power * beat(p - .17),
             "back1": -.10 * power + .10 * fold, "back2": -.30 * fold * power, "back3": .55 * fold * power, "z": -.075 * power * beat(p - .20), "tail": .10 * math.sin(TAU * (p - .1))}
        for n, v in more.items():
            k[n] = k.get(n, 0.) + v
        return k

    def idle(self, t):
        look = .75 * (sm(.10, .18, t) - sm(.40, .48, t)) - .65 * (sm(.55, .63, t) - sm(.88, .96, t))
        return self.pose(self.flap(t * 5, .85, pitch=.06, look=look, roll=.03 * math.sin(TAU * t), leg=.12, claw=-.7, x=.04 * math.sin(TAU * t)))

    def walk(self, t):
        return self.pose(self.flap(t, 1., pitch=.36, tail=-.15, leg=-.55, claw=-.9))

    def run(self, t):
        return self.pose(self.flap(t, 1.15, pitch=.72, tail=-.30, leg=-1.0, claw=-1.1, z=-.05))

    def seq(self, t, frames):
        for (t0, a), (t1, b) in zip(frames, frames[1:]):
            if t <= t1:
                u = sm(0, 1, (t - t0) / max(t1 - t0, 1e-6))
                return self.pose({n: a.get(n, 0.) + (b.get(n, 0.) - a.get(n, 0.)) * u for n in set(a) | set(b)})
        return self.pose(frames[-1][1])

    OPEN = {"up1": .85, "up2": .30, "up3": .35, "back1": .10, "pitch": -.38, "nod": .05, "leg": .95, "claw": .55, "tail": .35, "z": .22, "y": .22}
    TUCK = {"up1": -1.02, "up2": -.22, "up3": -.12, "back1": .22, "back2": -.10, "back3": .30, "pitch": 1.05, "tail": -.25, "leg": .15, "claw": -.2, "nod": .15}
    GRAB = {"up1": .60, "up2": .25, "up3": .30, "back1": .25, "back2": -.10, "pitch": -.55, "nod": .10, "leg": 1.15, "claw": .35, "tail": .45, "z": -.62, "y": -.10}

    # rasante ("swoop"): abre as asas no alto e passa com as garras à frente
    def windup(self, t):
        return self.seq(t, [(0, {"up1": .1}), (.55, self.OPEN), (1, {**self.OPEN, "up1": .98, "z": .28})])

    def attack(self, t):
        rush = {"up1": .28, "up2": -.12, "up3": -.18, "back1": .30, "back2": -.25, "back3": .35, "pitch": .30, "leg": 1.35, "claw": .30, "tail": -.05, "z": -.48, "y": -.05}
        after = self.flap(.10, 1.1, pitch=-.15, leg=.4)
        return self.seq(t, [(0, self.OPEN), (.16, rush), (.42, {**rush, "up1": .20}), (.62, {**self.GRAB, "z": -.25}), (.80, {**after, "up1": -.45, "z": .05}), (1, {"up1": .1})])

    # mergulho ("dive"): sobe batendo forte, paira, recolhe tudo e despenca
    def windup_dive(self, t):
        if t < .70:
            return self.pose(self.flap(t * 5.7, 1.25 * sm(0, .12, t) + .1, pitch=-.12, leg=-.3, claw=-.6, nod=.25 * sm(.3, .6, t)))
        high = {"up1": 1.05, "up2": .25, "up3": .20, "pitch": .20, "nod": .45, "leg": .2, "tail": .3}
        return self.seq(t, [(.70, self.flap(.70 * 5.7, 1.35, pitch=-.12, leg=-.3, claw=-.6, nod=.25)), (.84, high), (.92, high), (1, self.TUCK)])

    def attack_dive(self, t):
        slam = {**self.GRAB, "up1": .95, "up2": .35, "up3": .45}
        return self.seq(t, [(0, self.TUCK), (.20, self.TUCK), (.30, slam), (.46, {**self.GRAB, "up1": .30, "pitch": -.10, "z": -.66}), (.60, {**self.GRAB, "up1": .85, "pitch": -.05}), (.74, {"up1": -.45, "up3": -.3, "z": -.20, "leg": .5}), (.88, {"up1": .55, "z": .05, "back3": .3}), (1, {"up1": .1})])


    # leque de penas ("gust"): joga as asas para trás e as fecha com força à frente
    def windup_gust(self, t):
        back = {"up1": .55, "up2": .20, "up3": .25, "back1": .55, "back2": .25, "back3": .25, "pitch": -.42, "nod": -.05, "leg": .5, "tail": .3, "z": .15, "y": .16}
        return self.seq(t, [(0, {"up1": .1}), (.65, back), (1, {**back, "back1": .66})])

    def attack_gust(self, t):
        back = {"up1": .55, "up2": .20, "up3": .25, "back1": .66, "back2": .25, "back3": .25, "pitch": -.42, "leg": .5, "tail": .3, "z": .15, "y": .16}
        clap = {"up1": -.12, "up2": -.05, "up3": 0, "back1": -.95, "back2": -.35, "back3": -.30, "pitch": .18, "nod": .05, "leg": .2, "tail": -.1, "y": -.10}
        return self.seq(t, [(0, back), (.15, clap), (.36, clap), (.65, {"up1": .70, "up2": .2, "up3": .2}), (.82, {"up1": -.40, "z": .05}), (1, {"up1": .1})])


CLIPS = {"idle": ("idle", 3.2, True), "walk": ("walk", .58, True), "run": ("run", .46, True), "windup": ("windup", .62, False), "attack": ("attack", .95, False),
         "windup_dive": ("windup_dive", 1.35, False), "attack_dive": ("attack_dive", 1.15, False),
         "windup_gust": ("windup_gust", .75, False), "attack_gust": ("attack_gust", .90, False)}


def main():
    folder = sys.argv[sys.argv.index("--preview") + 1] if "--preview" in sys.argv else ""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    obj, glow = model()
    arm = Q.build(obj, B)
    K.attach(obj, arm)
    K.attach(glow, arm)
    rig = Owl()
    Q.bake(arm, CLIPS, lambda pose, t: getattr(rig, pose)(t), {"body"})
    Q.export(NAME)
    print("## OK", NAME, len(obj.data.vertices), "vértices", sum(len(p.vertices) - 2 for p in obj.data.polygons), "triângulos")
    if folder:
        K.sheet(arm, CLIPS, folder, "owl", (0, 0, 1.35), 3.5, only=("windup_gust", "attack_gust"))


if __name__ == "__main__":
    main()

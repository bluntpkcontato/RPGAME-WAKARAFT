"""Formas do Druida, passo 3: esqueleto e animações (tigre, urso, águia, golfinho).

    blender -b --factory-startup -P tools/blender/druid_rig.py -- tiger|bear|eagle|dolphin [--preview pasta]

Grava assets/druid/<forma>.glb. Frente = -Y, esquerda = +X. Todo golpe acerta em HIT (fração do
clipe, ver o fim do arquivo); o jogo acelera o clipe para o acerto cair na hora do dano.
Base real: passo lateral do urso (traseira, dianteira do mesmo lado, outro lado), galope, batida
de asa com a ponta atrasada, e a onda vertical do golfinho (cauda com 1/5 do comprimento)."""
import bpy, sys, pathlib, math
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import quadruped_rig as q
from quadruped_rig import V, TAU, rot, smooth, keys
ROOT = pathlib.Path(__file__).resolve().parents[2]
DIR = ROOT / "docs/art/creatures/druida"
q.OUT = ROOT / "assets/druid"

q.JOINTS["bear"] = dict(
    spine=[(.72, 1.05), (.32, 1.10), (-.12, 1.14), (-.55, 1.18), (-.84, 1.30), (-1.24, 1.20)],
    tail=[(1.04, 1.14), (1.09, 1.11), (1.13, 1.08), (1.16, 1.05), (1.19, 1.02)],
    fore=[(-.18, 1.45), (-.42, 1.00), (-.22, .62), (-.38, .20), (-.46, .07), (-.66, .04)],
    hind=[(.76, .92), (.66, .56), (1.04, .28), (.98, .07), (.84, .04)])
q.STYLE["bear"] = dict(walk="lateral", walk_T=1.05, walk_stride=1.35, run_T=.62, run_stride=2.9,
    flex=.24, sway=.26, shoulder=.05, head_low=.16, tail=.0, lift=.12, crouch=.14, swish=.05)

LEFT = {"fly": "fry", "flz": "frz", "flp": "frp", "flt": "frt", "bly": "bry", "blz": "brz", "blp": "brp", "blt": "brt", "sfl": "sfr", "flc": "frc"}
LEFT.update({v: k for k, v in list(LEFT.items())})
TURN = ("twist", "roll", "tilt", "tside", "wig", "x", "look")


class Beast(q.Rig):
    """Tigre e urso: os golpes do quadruped_rig mais os de pé nas traseiras."""
    flip = False

    def acted(self, c):
        if self.flip:
            m = {LEFT.get(k, k): v for k, v in c.items()}
            for k in TURN:
                if k in m: m[k] = -m[k]
            for a, b in (("flx", "frx"), ("blx", "brx")): m[a], m[b] = -c.get(b, 0.), -c.get(a, 0.)
            c = m
        self.held = {"FL": c.get("flc", 0.), "FR": c.get("frc", 0.)}
        return super().acted(c)

    def pose(self, body, feet):
        """flc/frc = quanto a pata da frente vai junto com o peito em vez de ficar no chão."""
        held = getattr(self, "held", None)
        if held and max(held.values()) > 0:
            D, P = super().pose(dict(body), feet)
            for k, w in held.items():
                ball, a, b = feet[k]
                on = P["chest"] + D["chest"] @ (ball - self.bones["chest"][0])
                pitch = body["chest"][0]
                feet[k] = (ball.lerp(on, w), a + pitch * w, b + pitch * w)
        self.held = None
        return super().pose(body, feet)

    def swipe(self, t):
        return self.windup_swipe(t / .38) if t < .38 else self.attack_swipe((t - .38) / .62)

    def claw_r(self, t):
        self.flip = False
        return self.swipe(t)

    def claw_l(self, t):
        self.flip = True
        out = self.swipe(t)
        self.flip = False
        return out

    def frenzy(self, t):
        """Três patadas emendadas, sem voltar ao repouso entre elas."""
        i = min(2, int(t * 3)); u = t * 3 - i
        self.flip = i == 1
        out = self.swipe(.20 + u * .52 if i < 2 else .20 + u * .80)
        self.flip = False
        return out

    def rear(self, up, arms, extra=None):
        """De pé nas traseiras: up 0..1, arms = quanto as patas sobem à frente do peito."""
        big = self.mob == "bear"
        c = {"pitch": (-.98 if big else -.62) * up, "z": (.26 if big else .20) * up, "y": (.30 if big else .22) * up, "hip": .10 * up, "neck": .50 * up, "head": .10 * up,
             "flc": up, "frc": up, "fly": -.25 * arms, "fry": -.25 * arms, "flz": .30 * arms, "frz": .30 * arms, "flx": .18 * arms, "frx": -.18 * arms,
             "flp": .45 * arms, "frp": .45 * arms, "bly": -.10 * up, "bry": .06 * up, "tail": .35 * up}
        for k, v in (extra or {}).items(): c[k] = c.get(k, 0.) + v
        return c

    def slam(self, t):
        """Ergue-se e despenca com as duas patas; o peso afunda o peito e volta."""
        low = {"z": -.12, "y": -.10, "pitch": .10, "hip": -.10, "sho": .16, "neck": .16, "head": .06, "blade": .05, "fly": -.34, "fry": -.34, "flp": -.1, "frp": -.1, "tail": .3}
        return self.acted(keys(t, [(0, {}), (.10, {"z": -.06, "hip": -.06, "neck": .1}), (.32, self.rear(1, 1)), (.40, self.rear(1, 1.25, {"head": -.12})),
                                   (.50, low), (.60, {**low, "z": -.14}), (.76, {**low, "z": -.06, "pitch": .03}), (1, {})]))

    def roar(self, t):
        k = smooth(.28, .36, t) * (1 - smooth(.72, .84, t)); shake = k * math.sin(TAU * t * 15)
        if self.mob == "bear":
            wide = {"flx": .45, "frx": -.45, "flz": .15, "frz": .15, "head": -.34}
            c = keys(t, [(0, {}), (.10, {"z": -.06, "neck": .15}), (.32, self.rear(1, 1, wide)), (.74, self.rear(1, 1.05, wide)), (.90, {"z": -.07, "sho": .1, "neck": .1}), (1, {})])
        else:
            out = {"z": -.03, "y": -.05, "sho": -.10, "neck": -.34, "head": -.30, "fly": -.18, "fry": -.08, "bly": .08, "bry": .16, "tail": .75, "blade": .03}
            c = keys(t, [(0, {}), (.18, {"z": -.10, "y": .06, "sho": .12, "neck": .28, "head": .22, "blade": .03}), (.33, out), (.74, out), (1, {})])
        c["tilt"], c["head"], c["look"] = .05 * shake, c.get("head", 0.) + .035 * shake, .06 * k * math.sin(TAU * t * 5)
        return self.acted(c)

    def pounce(self, t):
        return self.windup(.45 + t / .22 * .10) if False else (self.acted({n: v * smooth(0, .8, t / .20) for n, v in self.coil().items()}) if t < .20 else self.attack((t - .20) / .80))

    def swim(self, t):
        feet = {}
        for i, k in enumerate(("BL", "FL", "BR", "FR")):
            a = TAU * (t - .25 * i); F = k[0] == "F"
            feet[k] = self.foot(k, .20 * math.sin(a) - (.05 if F else -.18), .26 + .10 * math.cos(a), .8 + .5 * math.sin(a), .5)
        w = math.sin(TAU * t)
        body = {"com": (0, 0, .02 * math.sin(2 * TAU * t)), "body": (.02 - .16, .04 * w, .05 * w), "spine": (-.14, 0, 0), "chest": (-.10, -.04 * w, -.05 * w),
                "neck": (-.22, 0, .02 * w), "head": (.04, 0, 0)}
        body.update(self.tail_wave(t, .28, .05, (.45, .15, 0, 0)))
        return self.pose(body, feet)


class Eagle:
    """Sempre no ar. O corpo de repouso está em pé: pitch ~.95 deita o corpo e abre as asas no plano."""
    def __init__(self, mob, co):
        self.mob, self.H = mob, max(c.z for c in co)
        b = self.bones = {"body": (V((0, .02, .98)), V((0, -.18, 1.32)), None), "chest": (V((0, -.18, 1.32)), V((0, -.32, 1.62)), "body"),
            "neck": (V((0, -.32, 1.62)), V((0, -.44, 1.82)), "chest"), "head": (V((0, -.44, 1.82)), V((0, -.80, 1.84)), "neck"),
            "tail1": (V((0, .10, .94)), V((0, .42, .52)), "body"), "tail2": (V((0, .42, .52)), V((0, .80, .12)), "tail1")}
        for k, s in (("L", 1), ("R", -1)):
            b["wing" + k] = (V((.22 * s, -.12, 1.62)), V((.86 * s, -.10, 1.88)), "chest")
            b["hand" + k] = (V((.86 * s, -.10, 1.88)), V((1.36 * s, .0, 1.72)), "wing" + k)
            b["tip" + k] = (V((1.36 * s, .0, 1.72)), V((1.92 * s, .1, 1.50)), "hand" + k)
            b["thigh" + k] = (V((.20 * s, -.16, 1.0)), V((.21 * s, -.12, .50)), "body")
            b["shin" + k] = (V((.21 * s, -.12, .50)), V((.24 * s, -.20, .24)), "thigh" + k)
            b["claw" + k] = (V((.24 * s, -.20, .24)), V((.27 * s, -.48, .06)), "shin" + k)

    def pose(self, com=(0, 0, 0), pitch=.95, roll=0., yaw=0., neck=0., head=0., look=0., tail=0., fan=0., flap=0., hand=0., tip=0., sweep=0., twist=0., tuck=1.0, reach=0.):
        b, D, P = self.bones, {}, {}
        D["body"] = rot(0, 0, yaw) @ rot(0, roll, 0) @ rot(pitch)
        P["body"] = b["body"][0] + V(com)
        at = lambda n, p: P[p] + D[p] @ (b[n][0] - b[p][0])
        D["chest"], P["chest"] = D["body"], at("chest", "body")
        # a cabeça fica firme, nivelada, enquanto o corpo sobe e desce
        P["neck"] = at("neck", "chest"); D["neck"] = rot(0, roll * .4, yaw + look * .5) @ rot(pitch * .45 + neck)
        P["head"] = at("head", "neck"); D["head"] = rot(0, roll * .15, yaw + look) @ rot(head)
        P["tail1"] = at("tail1", "body"); D["tail1"] = D["body"] @ rot(tail, 0, 0)
        P["tail2"] = at("tail2", "tail1"); D["tail2"] = D["body"] @ rot(tail * 1.7 + fan, 0, 0)
        for k, s in (("L", 1), ("R", -1)):
            # no corpo de repouso a asa está aberta em X, a corda em Z: bater = girar em torno do eixo do corpo (Z local)
            up = lambda f, sw: D["chest"] @ rot(0, 0, f * s) @ rot(0, sw * s, 0) @ rot(twist)
            D["wing" + k], P["wing" + k] = up(flap, sweep), at("wing" + k, "chest")
            D["hand" + k], P["hand" + k] = up(flap + hand, sweep * 2.3), at("hand" + k, "wing" + k)
            D["tip" + k], P["tip" + k] = up(flap + hand + tip, sweep * 3.1), at("tip" + k, "hand" + k)
            P["thigh" + k] = at("thigh" + k, "body"); D["thigh" + k] = D["body"] @ rot(tuck * .55 - reach * 1.5)
            P["shin" + k] = at("shin" + k, "thigh" + k); D["shin" + k] = D["body"] @ rot(tuck * .75 - reach * 1.1)
            P["claw" + k] = at("claw" + k, "shin" + k); D["claw" + k] = D["body"] @ rot(tuck * .9 - reach * 1.0)
        return D, P

    @staticmethod
    def beat(t):
        """Desce rápido e aberta, sobe mais devagar com mão e ponta atrasadas."""
        w = lambda d: math.cos(TAU * (t - d) + .40 * math.sin(TAU * (t - d)))
        return w(0), w(.09), w(.17)

    def flight(self, t, amp, pitch, bob, tuck, lift=.12):
        a, b, c = self.beat(t)
        up = max(0., -math.sin(TAU * t + .4 * math.sin(TAU * t)))      # 1 no meio da subida: recolhe um pouco
        return dict(com=(0, 0, -bob * math.cos(TAU * (t - .12))), pitch=pitch + .04 * b, neck=-.03 * a, tail=-.10 + .10 * b, fan=.05 * c,
            flap=lift + amp * a, hand=amp * .62 * (b - a) - .22 * up, tip=amp * .60 * (c - b) - .14 * up, sweep=.16 * up, twist=.10 * math.sin(TAU * t), tuck=tuck)

    def hover(self, t):
        return self.pose(**self.flight(t, .74, .50, .10, .55))

    def fly(self, t):
        return self.pose(**self.flight(t, .62, .98, .07, 1.0))

    def glide(self, t):
        w, v = math.sin(TAU * t), math.sin(TAU * (t - .2))
        return self.pose(com=(0, 0, .03 * w), pitch=1.02, roll=.05 * v, look=.10 * w, tail=-.08 + .03 * v, flap=.16 + .03 * w, hand=-.10 + .04 * v, tip=.12 + .05 * v, tuck=1.05)

    ARMED = dict(com=(0, .10, .12), pitch=.30, flap=.95, hand=-.10, tip=-.12, sweep=.05, twist=.15, tuck=.5, tail=.10, neck=-.05)
    FLAT = dict(pitch=.62, flap=.10, tuck=.75)

    def mix(self, t, table):
        n = {}
        for u, d in table:
            n[u] = {**{k: v for k, v in d.items() if k != "com"}, "cx": d.get("com", (0, 0, 0))[0], "cy": d.get("com", (0, 0, 0))[1], "cz": d.get("com", (0, 0, 0))[2]}
        c = keys(t, sorted(n.items()))
        return self.pose(com=(c.pop("cx"), c.pop("cy"), c.pop("cz")), **c)

    def gust(self, t):
        """Asas para trás e um só golpe para a frente: lança penas e vento."""
        hit = dict(com=(0, -.14, -.05), pitch=.72, flap=-.72, hand=-.22, tip=-.30, twist=-.18, tuck=.7, tail=-.18)
        return self.mix(t, [(0, self.FLAT), (.32, self.ARMED), (.46, hit), (.62, {**hit, "flap": -.60}), (1, self.FLAT)])

    def talon(self, t):
        """Recolhe, joga as garras para a frente e agarra."""
        arm = dict(com=(0, .12, .16), pitch=.35, flap=.80, tuck=.8, sweep=.05, neck=-.05)
        hit = dict(com=(0, -.22, -.10), pitch=.02, flap=.62, hand=.12, tip=.18, tuck=.2, reach=.62, tail=.30, neck=.10)
        return self.mix(t, [(0, self.FLAT), (.28, arm), (.46, hit), (.60, hit), (1, self.FLAT)])

    def dive(self, t):
        """Mergulho: asas fechadas junto ao corpo, só um tremor nas pontas."""
        s = math.sin(TAU * t)
        return self.pose(pitch=1.62, neck=.18, head=.55, flap=.34, hand=.20, tip=.22 + .03 * s, sweep=.40, tuck=1.15, tail=-.02 + .02 * s, roll=.03 * s)


class Dolphin:
    Y = [-1.45, -.98, -.52, -.05, .36, .74, 1.05, 1.42]
    Z = [.46, .60, .62, .60, .55, .49, .46, .46]
    NAMES = ["head", "neck", "chest", "body", "tail1", "tail2", "fluke"]

    def __init__(self, mob, co):
        self.mob, self.H = mob, 1.2
        p = self.pts = [V((0, y, z)) for y, z in zip(self.Y, self.Z)]
        b = self.bones = {"body": (p[3], p[4], None), "chest": (p[3], p[2], "body"), "neck": (p[2], p[1], "chest"), "head": (p[1], p[0], "neck"),
            "tail1": (p[4], p[5], "body"), "tail2": (p[5], p[6], "tail1"), "fluke": (p[6], p[7], "tail2")}
        for k, s in (("L", 1), ("R", -1)):
            b["fin" + k] = (V((.24 * s, -.62, .42)), V((.58 * s, -.40, .03)), "chest")

    def pose(self, com=(0, 0, 0), pitch=0., roll=0., yaw=0., bend=None, side=None, fin=(0., 0.)):
        """bend = giro em X de cada peça (nuca a cauda), somado ao do corpo."""
        b, D, P = self.bones, {}, {}
        bend, side = bend or {}, side or {}
        base = rot(0, 0, yaw) @ rot(pitch) @ rot(0, roll, 0)
        for n in b:
            if not n.startswith("fin"): D[n] = base @ rot(0, 0, side.get(n, 0.)) @ rot(bend.get(n, 0.))
        P["body"] = b["body"][0] + V(com)
        for n in ("chest", "neck", "head", "tail1", "tail2", "fluke"):
            p = b[n][2]; P[n] = P[p] + D[p] @ (b[n][0] - b[p][0])
        for k, s in (("L", 1), ("R", -1)):
            D["fin" + k] = D["chest"] @ rot(fin[1], fin[0] * s, 0)
            P["fin" + k] = P["chest"] + D["chest"] @ (b["fin" + k][0] - b["chest"][0])
        return D, P

    def wave(self, t, amp, lean=0.):
        """Onda vertical que nasce no peito e cresce até a cauda; a nadadeira caudal arrasta."""
        s = lambda d: math.sin(TAU * (t - d))
        return dict(com=(0, 0, .045 * amp * s(.10)), pitch=lean + .06 * amp * s(.30),
            bend={"head": .05 * amp * s(.62), "neck": .06 * amp * s(.58), "chest": .05 * amp * s(.50), "body": .03 * amp * s(.10),
                  "tail1": -.26 * amp * s(.16), "tail2": -.44 * amp * s(.25), "fluke": -.62 * amp * s(.40)}, fin=(.10 * s(.2), .10 * s(.3)))

    def idle(self, t):
        c = self.wave(t, .38); w = math.sin(TAU * t)
        c["roll"], c["side"] = .05 * w, {"head": .10 * w, "neck": .06 * w}
        return self.pose(**c)

    def swim(self, t):
        return self.pose(**self.wave(t, 1.))

    def dash(self, t):
        c = self.wave(t * 2, 1.15); u = q.smooth(.08, .80, t)
        c["roll"], c["fin"] = TAU * u, (-.35, .5)                     # parafuso
        return self.pose(**c)

    def sonar(self, t):
        """Recolhe a cabeça e dispara o som pela testa."""
        c = keys(t, [(0, {}), (.30, {"p": -.16, "h": -.22, "t": .30, "y": .14}), (.46, {"p": .10, "h": .16, "t": -.42, "y": -.20}), (.62, {"p": .06, "h": .10, "t": -.25, "y": -.14}), (1, {})])
        return self.pose((0, c.get("y", 0), 0), c.get("p", 0), bend={"neck": c.get("h", 0) * .6, "head": c.get("h", 0), "tail1": c.get("t", 0) * .5, "tail2": c.get("t", 0), "fluke": c.get("t", 0) * 1.5}, fin=(-.3 * abs(c.get("t", 0)), 0))

    def slap(self, t):
        """Gira de lado e desce a cauda como um chicote."""
        c = keys(t, [(0, {}), (.30, {"p": .42, "t": -.62, "z": .16}), (.46, {"p": -.30, "t": .60, "z": -.02}), (.60, {"p": -.20, "t": .42, "z": 0.}), (1, {})])
        return self.pose((0, 0, c.get("z", 0)), c.get("p", 0), bend={"tail1": c.get("t", 0) * .5, "tail2": c.get("t", 0), "fluke": c.get("t", 0) * 1.4, "head": -c.get("p", 0) * .5}, fin=(-.3 * abs(c.get("t", 0)), 0))

    def leap(self, t):
        """Salto em arco: sobe de bico, encurva no alto e entra de bico."""
        p = keys(t, [(0, {"p": -.1}), (.18, {"p": -.75, "t": .3}), (.50, {"p": .0, "t": .35}), (.82, {"p": .75, "t": .25}), (1, {"p": 0.})])
        h = 1.15 * math.sin(math.pi * t); k = p.get("t", 0)
        return self.pose((0, 0, h), p["p"], bend={"head": k * .5, "neck": k * .4, "tail1": -k * .5, "tail2": -k, "fluke": -k * 1.4}, fin=(-.3, .3))


def eagle_weights(c):
    x, y, z = c; ax, S = abs(x), smooth; k = "L" if x > 0 else "R"
    up = S(1.60, 1.72, z) * (1 - S(.20, .30, ax)) * (y < -.12)
    hd = S(1.76, 1.86, z)
    w = {"head": up * hd, "neck": up * (1 - hd)}; left = 1 - up
    chest = S(1.15, 1.45, z); w["chest"], w["body"] = left * chest, left * (1 - chest)
    def over(k_, want):
        nonlocal w
        w = {n: v * (1 - k_) for n, v in w.items()}
        for n, v in want.items(): w[n] = w.get(n, 0.) + v * k_
    leg = (1 - S(.88, 1.12, z)) * S(.03, .10, ax) * (1 - S(.02, .12, y)) * (ax < .55)
    if z < .45 and y < .10: leg = 1.
    lo, cl = 1 - S(.44, .56, z), 1 - S(.20, .30, z)
    over(leg, {"thigh" + k: 1 - lo, "shin" + k: lo * (1 - cl), "claw" + k: lo * cl})
    fan = z < 1.0 - .72 * ax
    if fan and z >= .10:
        tl = S(.04, .16, y); t2 = S(.30, .55, y); over(tl, {"tail1": 1 - t2, "tail2": t2})
    if not fan or ax > .75:
        g = S(.20, .34, ax) * S(-.34, -.22, y); h, tp = S(.72, 1.02, ax), S(1.22, 1.52, ax)
        over(g, {"wing" + k: 1 - h, "hand" + k: h * (1 - tp), "tip" + k: h * tp})
    return w


def dolphin_weights(c):
    x, y, z = c; Y = Dolphin.Y; w = {}
    n, cut = Dolphin.NAMES, Y[1:-1]; left = 1.
    for i, yc in enumerate(cut):
        s = smooth(yc - .16, yc + .16, y); w[n[i]] = left * (1 - s); left *= s
    w[n[-1]] = left
    f = smooth(.27, .36, abs(x)) * (z < .50) * (-.90 < y < -.20)
    k = "finL" if x > 0 else "finR"
    w = {a: v * (1 - f) for a, v in w.items()}; w[k] = f
    return w


def set_weights(obj, arm, bones, fn):
    g = {n: obj.vertex_groups.new(name=n) for n in bones}
    ws = [fn(v.co) for v in obj.data.vertices]
    near = [[] for _ in ws]
    from mathutils.kdtree import KDTree                    # emendas do UV são vértices repetidos: alisa por posição
    for e in obj.data.edges:
        a, b = e.vertices; near[a].append(b); near[b].append(a)
    for _ in range(2):
        ws = [{k: ws[i].get(k, 0) * .5 + sum(ws[j].get(k, 0) for j in ns) * .5 / len(ns) for k in set(ws[i]).union(*[ws[j] for j in ns])} if ns else ws[i] for i, ns in enumerate(near)]
    seen = {}
    for i, v in enumerate(obj.data.vertices): ws[i] = seen.setdefault(tuple(round(x, 4) for x in v.co), ws[i])
    for i, w in enumerate(ws):
        top = sorted(w.items(), key=lambda kv: -kv[1])[:4]; tot = sum(v for _, v in top)
        for n, v in top:
            if v > 1e-4: g[n].add([i], v / tot, "REPLACE")
    obj.parent = arm; obj.modifiers.new("Armature", "ARMATURE").object = arm


def load(name):
    if name == "tiger": return q.load("tiger")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(DIR / f"{name}_limpo.glb"))
    o = next(x for x in bpy.data.objects if x.type == "MESH"); w = o.matrix_world.copy(); o.parent = None; o.matrix_world.identity(); o.data.transform(w)
    for x in list(bpy.data.objects):
        if x is not o: bpy.data.objects.remove(x, do_unlink=True)
    o.name = o.data.name = name
    return o


G = lambda n: {"idle": ("idle", 5.0, True), "walk": ("walk", q.STYLE[n]["walk_T"], True), "run": ("run", q.STYLE[n]["run_T"], True), "swim": ("swim", .9, True),
    "claw_r": ("claw_r", .70, False), "claw_l": ("claw_l", .70, False), "slam": ("slam", .95 if n == "bear" else .80, False), "roar": ("roar", 1.4, False),
    "pounce": ("pounce", .95, False), "frenzy": ("frenzy", 1.2, False)}
CLIPS = {"tiger": G, "bear": G,
    "eagle": lambda n: {"hover": ("hover", .72, True), "fly": ("fly", .62, True), "glide": ("glide", 2.4, True), "gust": ("gust", .70, False), "talon": ("talon", .75, False), "dive": ("dive", .5, True)},
    "dolphin": lambda n: {"idle": ("idle", 2.0, True), "swim": ("swim", .80, True), "dash": ("dash", .70, False), "sonar": ("sonar", .60, False), "slap": ("slap", .70, False), "leap": ("leap", .90, False)}}
# fração do clipe em que o golpe acerta (repetida em druid_form_visual.gd)
HIT = {"claw_r": .45, "claw_l": .45, "slam": .50, "pounce": .53, "gust": .46, "talon": .46, "sonar": .46, "slap": .46}


def main():
    args = sys.argv[sys.argv.index("--") + 1:]; name = args[0]
    obj = load(name); co = [v.co for v in obj.data.vertices]
    rig = {"eagle": Eagle, "dolphin": Dolphin}.get(name, Beast)(name, co)
    arm = q.build(obj, rig.bones)
    if name in ("eagle", "dolphin"): set_weights(obj, arm, rig.bones, eagle_weights if name == "eagle" else dolphin_weights)
    else: q.skin(obj, arm, rig)
    paint = bpy.data.images.load(str(ROOT / f"assets/druid/{name}_paint.png")); paint.alpha_mode = "CHANNEL_PACKED"
    obj.data.materials.clear(); m = bpy.data.materials.new("espirito"); obj.data.materials.append(m)   # a pintura entra no jogo pelo shader
    table = CLIPS[name](name)
    q.bake(arm, table, lambda pose, t: getattr(rig, pose)(t), {"body", "scapFL", "scapFR"} & set(rig.bones))
    q.export(name); print("## OK", name, len(obj.data.polygons), "faces")
    if "--preview" in args:
        m.use_nodes = True; t = m.node_tree.nodes.new("ShaderNodeTexImage"); t.image = paint; m.node_tree.nodes.active = t
        q.preview(arm, obj, name, args[args.index("--preview") + 1], table)


main()

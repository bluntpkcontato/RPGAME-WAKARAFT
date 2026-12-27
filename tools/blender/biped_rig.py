"""Esqueleto e animações dos bípedes (goblin, troll, lobo mecânico, mago, saqueador).

    blender -b -P tools/blender/biped_rig.py -- [mob ...] [--preview pasta]

Mesma ideia do quadruped_rig.py: pés presos ao chão, bacia que carrega o peso de uma
perna para a outra, ombros girando contra a bacia, cabeça estável, braços com atraso.
"""
import bpy, bmesh, math, sys, pathlib
from mathutils import Vector as V, Matrix
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import quadruped_rig as Q
from quadruped_rig import rot, smooth, keys, TAU
from mathutils.kdtree import KDTree

# Tudo em frações da altura, lado esquerdo (+X); "R" troca o que for diferente do espelho.
# spine: bacia, lombo, peito, pescoço, topo da cabeça | arm: ombro, cotovelo, mão | leg: quadril, joelho, tornozelo
JOINTS = {
    "hood_raider": dict(spine=[(0, .02, .52), (0, .02, .60), (0, .02, .68), (0, .02, .80), (0, 0, 1.0)],
        arm=[(.14, .02, .75), (.17, .02, .60), (.21, -.03, .41)], leg=[(.07, .02, .50), (.08, .0, .27), (.11, .03, .07)]),
    "goblin": dict(spine=[(0, .20, .42), (0, .20, .50), (0, .20, .58), (0, .12, .68), (0, .02, .95)],
        arm=[(.20, .18, .66), (.28, .17, .50), (.35, .05, .33)], armR=[(-.20, .18, .66), (-.24, .18, .50), (-.25, .02, .38)],
        leg=[(.10, .17, .38), (.17, .11, .25), (.18, .19, .09)]),
    "troll": dict(spine=[(0, .10, .46), (0, .10, .56), (0, .08, .68), (0, -.10, .80), (0, -.35, .72)],
        arm=[(.25, .0, .80), (.38, -.06, .56), (.34, -.16, .33)], armR=[(-.25, .0, .80), (-.40, -.06, .55), (-.29, -.18, .28)],
        leg=[(.08, .08, .47), (.10, -.06, .29), (.10, -.04, .11)], ball=(.10, -.18, .03), toe=(.10, -.28, .03),
        legR=[(-.08, .08, .47), (-.09, .14, .33), (-.09, .30, .30)], ballR=(-.09, .30, .19), toeR=(-.09, .27, .13), flatR=-1.25),
    "mecawolf": dict(spine=[(0, -.06, .46), (0, -.08, .54), (0, -.08, .64), (0, -.16, .78), (0, -.42, .72)],
        arm=[(.20, -.08, .73), (.30, -.10, .57), (.31, -.36, .36)], leg=[(.10, -.08, .43), (.16, -.21, .28), (.17, -.10, .13)],
        tail=[(0, .03, .45), (0, .15, .26), (0, .28, .11), (0, .46, .17)]),
    "skeleton_mage": dict(spine=[(0, .06, .36), (0, .06, .45), (0, .06, .54), (0, .03, .64), (0, .05, .95)],
        arm=[(.13, .05, .58), (.18, .05, .46), (.25, -.10, .35)], armR=[(-.13, .05, .58), (-.19, .02, .48), (-.24, -.19, .50)],
        leg=[(.07, .05, .30), (.07, .02, .18), (.08, .06, .06)],
        tail=[(0, .14, .50), (0, .20, .34), (0, .26, .20), (0, .32, .06)]),
}
def staff(c):
    """Cajado do mago: beirada da frente do lado direito, inclinada (medida em frações da altura)."""
    if c.z > .47:
        return c.x < -.17 and c.y < -.07
    front = -.079 if c.z < .06 else -.079 - max(0., c.z - .06) * .13 - max(0., c.z - .17) * .36
    return c.x < -.205 and c.y < front + .058


# arma dura presa à mão direita
WEAPON = {"goblin": lambda c: c.x < -.18 and c.y < -.02, "skeleton_mage": lambda c: staff(c)}

STYLE = {
    "hood_raider": dict(walk_T=.95, walk_stride=1.35, run_T=.60, run_stride=2.45, lean=.10, run_lean=.34, hunch=.05, sway=.025, bob=.016, twist=.16, arm=.38, elbow=.35, hips=.05),
    "goblin": dict(walk_T=.58, walk_stride=.80, run_T=.40, run_stride=1.35, lean=.10, run_lean=.26, hunch=.04, sway=.040, bob=.030, twist=.26, arm=.50, elbow=.45, hips=.09),
    "troll": dict(walk_T=1.30, walk_stride=2.7, run_T=.85, run_stride=3.5, lean=.03, run_lean=.14, hunch=0., sway=.050, bob=.022, twist=.17, arm=.32, elbow=.18, hips=.08),
    "mecawolf": dict(walk_T=.90, walk_stride=1.65, run_T=.54, run_stride=2.45, lean=.05, run_lean=.24, hunch=0., sway=.034, bob=.022, twist=.20, arm=.42, elbow=.30, hips=.07),
    "skeleton_mage": dict(walk_T=1.00, walk_stride=.95, run_T=.62, run_stride=1.50, lean=.06, run_lean=.22, hunch=.03, sway=.022, bob=.014, twist=.13, arm=.26, elbow=.25, hips=.05),
}


class Biped:
    def __init__(self, mob, co, old):
        self.mob, self.s, self.old = mob, STYLE[mob], old
        H = self.H = max(c.z for c in co)
        j = JOINTS[mob]
        p = lambda q, sx=1: V((q[0] * sx, q[1], q[2])) * H
        sp = [p(q) for q in j["spine"]]
        b = self.bones = {"body": (sp[0], sp[1], None), "spine": (sp[1], sp[2], "body"), "chest": (sp[2], sp[3], "spine"), "head": (sp[3], sp[4], "chest")}
        self.chain, self.flat = {}, {"L": 0., "R": j.get("flatR", 0.)}
        for s, sx in (("L", 1), ("R", -1)):
            own = lambda k: [p(q) for q in j[k + s]] if k + s in j else [p(q, sx) for q in j[k]]
            sh, el, ha = own("arm")
            b["arm" + s], b["fore" + s] = (sh, el, "chest"), (el, ha, "arm" + s)
            hip, knee, ank = own("leg")
            if "ball" in j:
                ball, toe = (p(j["ball" + s]), p(j["toe" + s])) if "ball" + s in j else (p(j["ball"], sx), p(j["toe"], sx))
            else:   # mede o pé na própria malha
                foot = [c for c in co if c.z < .05 * H and 0 < c.x * sx and (mob != "skeleton_mage" or .03 * H < c.x * sx < .14 * H)]
                y0, y1, fx = min(c.y for c in foot), max(c.y for c in foot), sum(c.x for c in foot) / len(foot)
                ball, toe = V((fx, y0 + .35 * (y1 - y0), .02 * H)), V((fx, y0, .02 * H))
                ank = V((fx, max(ank.y, y1 - .35 * (y1 - y0)) if mob != "mecawolf" else ank.y, ank.z))
            self.chain[s] = [hip, knee, ank, ball, toe]
            b["up" + s], b["lo" + s] = (hip, knee, "body"), (knee, ank, "up" + s)
            b["foot" + s], b["toe" + s] = (ank, ball, "lo" + s), (ball, toe, "foot" + s)
        self.tails = 0
        if "tail" in j:
            tl = [p(q) for q in j["tail"]]
            self.tails = 3
            for i in range(3):
                b[f"tail{i + 1}"] = (tl[i], tl[i + 1], ("body" if mob == "mecawolf" else "chest") if i == 0 else f"tail{i}")
        self.L = sum((self.chain["L"][i + 1] - self.chain["L"][i]).length for i in (0, 1))

    def pose(self, c, feet):
        b, D, P = self.bones, {}, {}
        seg = lambda n: b[n][1] - b[n][0]
        for n in ("body", "spine", "chest", "head"):
            D[n] = rot(*c.get(n, (0, 0, 0)))
        P["body"] = b["body"][0] + V(c.get("com", (0, 0, 0)))
        P["spine"] = P["body"] + D["body"] @ seg("body")
        P["chest"] = P["spine"] + D["spine"] @ seg("spine")
        P["head"] = P["chest"] + D["chest"] @ seg("chest")
        for s in "LR":
            P["arm" + s] = P["chest"] + D["chest"] @ (b["arm" + s][0] - b["chest"][0])
            D["arm" + s] = D["chest"] @ rot(*c.get("arm" + s, (0, 0, 0)))
            P["fore" + s] = P["arm" + s] + D["arm" + s] @ seg("arm" + s)
            D["fore" + s] = D["arm" + s] @ rot(*c.get("fore" + s, (0, 0, 0)))
            hip, knee, ank, ball, _ = self.chain[s]
            at, pitch, toe = feet[s]
            root = P["body"] + D["body"] @ (hip - b["body"][0])
            Df = rot(pitch + self.flat[s])
            goal = at + Df @ (ank - ball)
            a, l = (knee - hip).length, (ank - knee).length
            n = goal - root
            d = max(abs(a - l) * 1.05, min(n.length, (a + l) * .997))
            n.normalize()
            goal = root + n * d
            bend = V((.15 if s == "L" else -.15, -1, 0))
            bend = (bend - n * bend.dot(n)).normalized()
            k = (a * a - l * l + d * d) / (2 * d)
            kn = root + n * k + bend * math.sqrt(max(a * a - k * k, 0.))
            D["up" + s] = (knee - hip).rotation_difference(kn - root).to_matrix()
            D["lo" + s] = (ank - knee).rotation_difference(goal - kn).to_matrix()
            P["up" + s], P["lo" + s], P["foot" + s] = root, kn, goal
            D["foot" + s] = Df
            P["toe" + s] = goal + Df @ (ball - ank)
            D["toe" + s] = rot(toe + self.flat[s])
        if self.tails:
            base = b["tail1"][2]
            up, at = D[base], P[base] + D[base] @ (b["tail1"][0] - b[base][0])
            for i in range(3):
                n = f"tail{i + 1}"
                D[n] = up @ rot(*c.get(n, (0, 0, 0)))
                P[n] = at
                at, up = at + D[n] @ seg(n), D[n]
        return D, P

    def rest_ball(self, s):
        """Apoio de descanso: os dois pés planos e lado a lado, mesmo se a escultura veio andando."""
        ball = self.chain[s][3]
        y = (self.chain["L"][3].y + self.chain["R"][3].y) / 2 if self.mob != "troll" else -.08 * self.H
        return V((ball.x, y, self.chain["L"][3].z))

    def step(self, s, p, duty, reach, lift, center, roll, flick):
        p %= 1.
        base = self.rest_ball(s) + V((0, center, 0))
        if p < duty:
            u = p / duty
            r = roll * smooth(.6, 1., u) - .32 * (1 - smooth(0., .22, u))     # calcanhar, sola, ponta
            at = base + V((0, reach * (u - .5), 0))
            if r < 0:
                at.z += math.sin(-r) * (self.chain["L"][3] - self.chain["L"][2]).length * .75
            return (at, r, min(r, 0.)), 1 - 2 * u, 1.
        q = (p - duty) / (1 - duty)
        m = reach / duty * (1 - duty) * .5
        h00, h10, h01, h11 = 2*q**3 - 3*q*q + 1, q**3 - 2*q*q + q, -2*q**3 + 3*q*q, q**3 - q*q
        y = (h00 - h01) * reach / 2 + (h10 + h11) * m
        r = roll * (1 - smooth(0., .55, q)) + flick * math.sin(math.pi * q ** .6) - .32 * smooth(.65, 1., q)
        z = lift * math.sin(math.pi * q ** .8) + max(0., math.sin(max(0., r)) * .03 * self.H)
        if r < 0:
            z += math.sin(-r) * (self.chain["L"][3] - self.chain["L"][2]).length * .75
        return (base + V((0, y, z)), r, r * smooth(0, .2, q)), -1 + 2 * smooth(0., 1., q), 0.

    def cycle(self, t, run):
        s, H = self.s, self.H
        duty = .36 if run else .60
        stride = s["run_stride" if run else "walk_stride"]
        feet, fwd, load = {}, {}, {}
        for k, ph in (("L", 0.), ("R", .5)):
            feet[k], fwd[k], load[k] = self.step(k, t - ph, duty, stride * duty, (.24 if run else .10) * self.L,
                .02 * self.L if run else 0., .95 if run else .6, .75 if run else .35)
        mid = t - duty / 2                       # meio do apoio da esquerda
        beat = math.cos(2 * TAU * mid)
        side = math.cos(TAU * mid)               # +1 = peso na perna esquerda
        yaw = -(fwd["L"] - fwd["R"]) / 2
        k = 1.35 if run else 1.
        tw = s["twist"] * k
        lag = lambda d: math.cos(TAU * (t - d))  # braços repetem a perna oposta com atraso
        lean = s["run_lean"] if run else s["lean"]
        c = {
            "com": (s["sway"] * H * side * (.6 if run else 1), -.02 * H * (1 if run else 0), H * (-s["bob"] * 1.7 * beat - .02 if run else s["bob"] * beat - .022)),
            "body": (lean * .4 + (.04 * beat if run else 0), s["hips"] * side, yaw * tw * .8),
            "spine": (lean * .8, 0, 0),
            "chest": (lean + s["hunch"] + .035 * k * beat, -s["hips"] * .7 * side, -yaw * tw),
            "head": (lean * .3 + .03 * math.cos(2 * TAU * (mid - .12)), -.03 * side, -yaw * tw * .15),
        }
        a, e = s["arm"] * k, s["elbow"] * (2. if run else 1.)
        sw = lag(.05)                            # +1: perna esquerda à frente
        c["armL"], c["armR"] = (a * sw - .05, -.05, 0), (-a * sw * (.6 if self.mob in WEAPON else 1.) - .05, .05, 0)
        fl = lambda x: (-e * (.6 + .5 * x), 0, 0)
        c["foreL"], c["foreR"] = fl(-lag(.13)), (0, 0, 0) if self.mob in WEAPON else fl(lag(.13))
        if self.mob == "hood_raider" and run:    # corrida de ladino: braços para trás
            c["armL"], c["armR"] = (.75 + .15 * sw, -.25, 0), (.75 - .15 * sw, .25, 0)
            c["foreL"] = c["foreR"] = (-.25, 0, 0)
        for i in range(self.tails):
            if self.mob == "mecawolf":
                c[f"tail{i+1}"] = ((.22 if run else .05) * (1 - .3 * i) + .06 * math.cos(2 * TAU * (mid - .1 * i)), 0, .20 * math.sin(TAU * (t - .13 * i)))
            else:   # manto arrastado pelo ar
                c[f"tail{i+1}"] = ((.24 if run else .10) + .06 * math.cos(2 * TAU * (mid - .12 * i)), 0, .06 * math.sin(TAU * (t - .13 * i)))
        return self.pose(c, feet)

    def walk(self, t):
        return self.cycle(t, False)

    def run(self, t):
        return self.cycle(t, True)

    def stand(self, ly=0., lz=0., lp=0., ry=0., rz=0., rp=0., lx=0., rx=0.):
        L = self.L
        return {"L": (self.rest_ball("L") + V((lx * L, ly * L, lz * L)), lp, min(0, lp)), "R": (self.rest_ball("R") + V((rx * L, ry * L, rz * L)), rp, min(0, rp))}

    def idle(self, t):
        s, H = self.s, self.H
        br, w = math.sin(TAU * 2 * t), math.sin(TAU * t)
        look = .38 * (smooth(.15, .24, t) - smooth(.40, .50, t)) - .32 * (smooth(.58, .67, t) - smooth(.84, .94, t))
        c = {
            "com": (.022 * H * w, 0, -.018 * H - .005 * H * br),
            "body": (0, .04 * w, .03 * w), "spine": (.02 * br, 0, .02 * w + look * .1),
            "chest": (s["hunch"] + .035 * br, -.045 * w, look * .22), "head": (-.02 * br + .03, .04 * w, look),
            "armL": (.05 * math.sin(TAU * (2 * t - .12)), -.03 - .03 * br, 0), "armR": (.05 * math.sin(TAU * (2 * t - .2)), .03 + .03 * br, 0),
            "foreL": (-.10 - .06 * math.sin(TAU * (2 * t - .2)), 0, 0),
        }
        for i in range(self.tails):
            c[f"tail{i+1}"] = (.03 * br, 0, (.22 if self.mob == "mecawolf" else .04) * math.sin(TAU * (2 * t - .13 * i)))
        return self.pose(c, self.stand())

    # --- golpes ---------------------------------------------------------------
    def acted(self, k):
        g, H = (lambda n: k.get(n, 0.)), self.H
        tw = g("tw")
        c = {
            "com": (g("x") * H, g("y") * H, g("z") * H), "body": (g("lean") * .35 + g("hip"), g("roll") * .3, tw * .35),
            "spine": (g("lean") * .75, g("roll") * .6, tw * .7), "chest": (g("lean"), g("roll"), tw), "head": (g("lean") * .35 + g("nod"), g("roll") * .3, tw * .3),
        }
        for s in "LR":
            q = s.lower()
            c["arm" + s], c["fore" + s] = (g(q + "ax"), g(q + "ay"), g(q + "az")), (g(q + "e"), 0, 0)
        for i in range(self.tails):
            c[f"tail{i+1}"] = (g("tail") * (1 - .2 * i), 0, g("tside") * (.5 + .4 * i))
        return self.pose(c, self.stand(**{n: g(n) for n in ("ly", "lz", "lp", "ry", "rz", "rp", "lx", "rx")}))

    # pancada de cima para baixo (goblin com a clava, troll com os dois braços)
    def slam(self):
        two = self.mob == "troll"
        return {"z": .015, "y": .06, "lean": -.26, "nod": .16, "tw": -.10 if two else -.30, "rax": -2.0 if two else -1.9, "ray": .15, "re": -.35 if two else -.2,
                "lax": -2.0 if two else -.5, "lay": -.15, "le": -.35 if two else -.5, "ly": -.12, "ry": .14, "rp": .15, "tail": .1}

    def windup(self, t):
        if self.mob == "hood_raider":      # estocada: recolhe, joelhos dobrados, faca atrás
            return self.acted(keys(t, [(0, {}), (.7, self.THRUST), (1, self.THRUST)]))
        if self.mob == "mecawolf":         # bote: agacha, garras abertas atrás
            c = keys(t, [(0, {}), (.7, self.LEAP), (1, self.LEAP)])
            c["tside"] = .2 * math.sin(TAU * 2 * t)
            return self.acted(c)
        if self.mob == "skeleton_mage":    # recua o corpo e ergue o cajado
            return self.acted(keys(t, [(0, {}), (.75, self.CAST), (1, {**self.CAST, "z": .015})]))
        up = self.slam()
        dip = {"z": -.05, "lean": .16, "rax": .2, "lax": .2, "nod": -.05}   # abaixa antes de erguer
        return self.acted(keys(t, [(0, {}), (.22, dip), (.72, up), (1, {**up, "lean": up["lean"] - .05, "z": .025})]))

    def attack(self, t):
        if self.mob == "hood_raider":
            hit = {"z": -.10, "y": -.10, "lean": .42, "nod": -.30, "tw": .55, "rax": -1.45, "re": -.05, "lax": .9, "lay": -.3, "le": -.3, "ly": .30, "lp": .7, "ry": -.42}
            return self.acted(keys(t, [(0, self.THRUST), (.13, hit), (.38, hit), (.7, {"z": -.03, "lean": .1, "ry": -.12}), (1, {})]))
        if self.mob == "mecawolf":
            fly = {"z": .07, "y": -.08, "lean": .30, "nod": -.30, "rax": -1.7, "ray": .35, "re": -.4, "lax": -1.7, "lay": -.35, "le": -.4, "ly": .45, "lz": .25, "lp": 1., "ry": .1, "rz": .35, "rp": .8, "tail": .45}
            hit = {"z": -.10, "y": -.10, "lean": .48, "nod": -.25, "rax": -.5, "ray": -.2, "re": -.3, "lax": -.5, "lay": .2, "le": -.3, "ly": -.25, "ry": .25, "rp": .6, "tail": .2}
            return self.acted(keys(t, [(0, self.LEAP), (.15, fly), (.27, fly), (.38, hit), (.55, hit), (1, {})]))
        if self.mob == "skeleton_mage":
            hit = {"z": -.02, "y": -.05, "lean": .22, "nod": -.12, "tw": .25, "rax": -1.0, "re": 0., "lax": -1.35, "lay": -.1, "le": -.1, "ry": -.2, "ly": .12, "lp": .3, "tail": .35}
            return self.acted(keys(t, [(0, self.CAST), (.14, hit), (.42, {**hit, "lean": .18}), (1, {})]))
        two = self.mob == "troll"
        hit = {"z": -.10, "y": -.09, "lean": .62 if not two else .50, "nod": -.24, "tw": .06 if two else .18, "rax": -.75, "re": -.05, "lax": -.75 if two else .5, "le": -.05 if two else -.4,
               "ly": -.30, "ry": .20, "rp": .55, "roll": 0. if two else -.05}
        sunk = {**hit, "z": -.115, "lean": hit["lean"] + .05}
        return self.acted(keys(t, [(0, self.slam()), (.14, hit), (.22, sunk), (.45, hit), (1, {})]))

    THRUST = {"z": -.08, "y": .07, "lean": .16, "nod": -.12, "tw": -.55, "rax": .55, "ray": .25, "re": -1.3, "lax": -.7, "lay": -.1, "le": -.7, "ly": -.20, "ry": .22, "rp": .15}
    LEAP = {"z": -.12, "y": .07, "lean": .30, "nod": -.24, "rax": .55, "ray": .45, "re": -.3, "lax": .55, "lay": -.45, "le": -.3, "ly": -.10, "ry": .14, "rp": .2, "tail": .3}
    CAST = {"z": 0., "y": .05, "lean": -.18, "nod": .10, "tw": -.22, "rax": -.75, "ray": .1, "lax": -1.1, "lay": -.45, "le": -.5, "ly": -.08, "ry": .08, "tail": -.05}

    def windup_grave(self, t):   # mago: gira o cajado no alto para bater no chão
        up = {**self.CAST, "lean": -.26, "rax": -1.05, "z": .02, "tw": -.05}
        return self.acted(keys(t, [(0, {}), (.3, {"z": -.03, "lean": .1, "rax": .1}), (.8, up), (1, {**up, "z": .035})]))

    def attack_grave(self, t):
        up = {**self.CAST, "lean": -.26, "rax": -1.05, "z": .035, "tw": -.05}
        hit = {"z": -.07, "y": -.04, "lean": .30, "nod": -.15, "rax": -.25, "lax": -.4, "lay": -.7, "le": -.3, "ry": -.15, "ly": .1, "tail": .3}
        return self.acted(keys(t, [(0, up), (.13, hit), (.45, hit), (1, {})]))

    def side(self):
        big = 1. if self.mob != "troll" else .8
        return {"z": -.05, "y": .04, "lean": .02, "nod": .02, "tw": -.85 * big, "roll": .10, "rax": -.15, "ray": 1.0 * big, "raz": -.35, "re": -.45, "lax": -.55, "lay": -.1, "le": -.8,
                "ly": -.18, "ry": .16, "rp": .1, "tside": .3}

    def windup_sweep(self, t):
        if self.old:
            return self.sampled("windup", t)
        return self.acted(keys(t, [(0, {}), (.2, {"tw": .15, "z": -.02}), (.8, self.side()), (1, {**self.side(), "tw": self.side()["tw"] - .07})]))

    def attack_sweep(self, t):
        if self.old:
            return self.sampled("attack", t)
        a = self.side()
        mid = {**a, "tw": .05, "ray": .75, "rax": -1.0, "raz": 0., "re": -.1, "z": -.08, "y": -.06, "lean": .18, "ry": -.10, "rp": 0., "roll": -.04, "tside": -.3}
        end = {**mid, "tw": .80, "ray": .15, "rax": -.95, "raz": .35, "re": -.35, "roll": -.10, "lax": .5, "ly": .12, "lp": .35, "ry": -.24}
        return self.acted(keys(t, [(0, a), (.10, mid), (.22, end), (.42, {**end, "tw": .74}), (1, {})]))

    def sampled(self, clip, t):
        """Soco do Mixamo que o lobo mecânico já tinha, agora com bacia, passo e cauda."""
        fr = self.old[clip]
        f = t * (len(fr) - 1)
        i = min(int(f), len(fr) - 2)
        q = {n: fr[i][0][n].slerp(fr[i + 1][0][n], f - i) for n in fr[0][0]}
        at = fr[i][1].lerp(fr[i + 1][1], f - i)
        e = lambda x: tuple(x.to_euler("XYZ"))
        inv = lambda a, b: e(q[a].inverted() @ q[b])
        full = e(q["body"])
        k = smooth(0, 1, t) if clip == "windup" else 1 - smooth(.55, 1., t)
        push = smooth(0, .3, t) if clip == "attack" else 0.
        c = {"com": (at.x, at.y - .05 * self.H * push * k, at.z - .05 * self.H * k), "body": tuple(v * .35 for v in full), "spine": tuple(v * .7 for v in full), "chest": full, "head": e(q["head"]),
             "armL": inv("body", "armL"), "armR": inv("body", "armR"), "foreL": inv("armL", "foreL"), "foreR": inv("armR", "foreR")}
        for i in range(self.tails):
            c[f"tail{i+1}"] = (.15 * k, 0, -full[2] * .5 + .12 * math.sin(TAU * (t - .15 * i)))
        return self.pose(c, self.stand(ly=-.16 * k - .1 * push * k, ry=.16 * k, rp=.4 * push * k))


def clips(mob):
    s = STYLE[mob]
    out = {"idle": ("idle", 4.2, True), "walk": ("walk", s["walk_T"], True), "run": ("run", s["run_T"], True), "windup": ("windup", .75, False), "attack": ("attack", .85, False)}
    extra = "grave" if mob == "skeleton_mage" else "sweep"
    out["windup_" + extra], out["attack_" + extra] = ("windup_" + extra, .7, False), ("attack_" + extra, .8, False)
    return out


def sample_old(mob):
    """Lê o golpe antigo antes de trocar o esqueleto (só o lobo mecânico: veio do Mixamo)."""
    if mob != "mecawolf":
        return None
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(Q.SRC / f"{mob}.glb"))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    out = {}
    for tr in list(arm.animation_data.nla_tracks):
        tr.mute = True
    for name in ("windup", "attack"):
        act = next(a for a in bpy.data.actions if a.name.split("_")[0].split(".")[0] == name)
        arm.animation_data.action = act
        arm.animation_data.action_slot = act.slots[0]
        f0, f1 = (int(round(v)) for v in act.frame_range)
        rows = []
        for f in range(f0, f1 + 1):
            bpy.context.scene.frame_set(f)
            w = arm.matrix_world.to_3x3()
            row = {}
            for n in ("body", "head", "armL", "armR", "foreL", "foreR"):
                pb = arm.pose.bones[n]
                row[n] = ((w @ pb.matrix.to_3x3()) @ (w @ pb.bone.matrix_local.to_3x3()).inverted()).to_quaternion()
            pb = arm.pose.bones["body"]
            rows.append((row, arm.matrix_world @ pb.matrix.translation - arm.matrix_world @ pb.bone.matrix_local.translation))
        out[name] = rows
    print("## golpe antigo", {k: len(v) for k, v in out.items()})
    return out


def drop_scraps(obj, share=.02):
    """Tira os cacos soltos (menos de 2% da malha) que sobraram do vizinho na folha do Tripo."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    at = {}
    for v in bm.verts:
        at.setdefault(tuple(round(x, 4) for x in v.co), []).append(v)
    seen, bad = set(), []
    for v0 in bm.verts:
        if v0 in seen:
            continue
        todo, part = [v0], []
        seen.add(v0)
        while todo:
            v = todo.pop()
            part.append(v)
            for o in [e.other_vert(v) for e in v.link_edges] + at[tuple(round(x, 4) for x in v.co)]:
                if o not in seen:
                    seen.add(o)
                    todo.append(o)
        if len(part) < share * len(bm.verts):
            bad += part
    print("## cacos", len(bad))
    bmesh.ops.delete(bm, geom=bad, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()


def cut_web(obj, H, held):
    """Abaixo da mão, solta o cajado do pano que o escaneamento colou nele."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bad = [f for f in bm.faces if max(v.co.z for v in f.verts) < .43 * H and len({bool(held(v.co / H)) for v in f.verts}) > 1]
    print("## emendas cortadas", len(bad))
    bmesh.ops.delete(bm, geom=bad, context="FACES")
    bm.to_mesh(obj.data)
    bm.free()


def skin(obj, arm, rig):
    held = WEAPON.get(rig.mob, lambda c: False)
    if rig.mob == "skeleton_mage":
        cut_web(obj, rig.H, held)
        drop_scraps(obj, .004)
    H, co = rig.H, [v.co.copy() for v in obj.data.vertices]
    for voxel in (.012, .018, .025, .009):   # o calor falha em algumas malhas; muda a resolução até dar certo
        proxy = obj.copy()
        proxy.data = obj.data.copy()
        bpy.context.scene.collection.objects.link(proxy)
        bpy.ops.object.select_all(action="DESELECT")
        proxy.select_set(True)
        bpy.context.view_layer.objects.active = proxy
        proxy.data.remesh_voxel_size = voxel * H
        bpy.ops.object.voxel_remesh()
        # só a peça maior: farrapos soltos travam o cálculo
        bm = bmesh.new()
        bm.from_mesh(proxy.data)
        bm.verts.ensure_lookup_table()
        seen, parts = set(), []
        for v in bm.verts:
            if v.index in seen:
                continue
            todo, part = [v], []
            seen.add(v.index)
            while todo:
                x = todo.pop()
                part.append(x)
                for e in x.link_edges:
                    o = e.other_vert(x)
                    if o.index not in seen:
                        seen.add(o.index)
                        todo.append(o)
            parts.append(part)
        parts.sort(key=len)
        bmesh.ops.delete(bm, geom=[v for part in parts if len(part) < .05 * len(bm.verts) for v in part], context="VERTS")
        bm.to_mesh(proxy.data)
        bm.free()
        arm.select_set(True)
        bpy.context.view_layer.objects.active = arm
        bpy.ops.object.parent_set(type="ARMATURE_AUTO")
        names = [g.name for g in proxy.vertex_groups]
        pc = [v.co.copy() for v in proxy.data.vertices]
        ws = [{names[g.group]: g.weight for g in v.groups if g.weight > .002} for v in proxy.data.vertices]
        if sum(not w for w in ws) < .5 * len(ws):
            break
        print("## calor falhou com", voxel)
        bpy.data.objects.remove(proxy, do_unlink=True)
    else:
        raise RuntimeError("sem pesos para " + rig.mob)
    empty = 0
    near_bone = lambda c, ns: min(ns, key=lambda b: Q.seg(c, rig.bones[b][0], rig.bones[b][1]))
    for i, c in enumerate(pc):
        w = ws[i]
        for n in list(w):
            leg = n[:-1] in ("up", "lo", "foot", "toe")
            if n[-1] in "LR" and c.x * (1 if n[-1] == "L" else -1) < -.03 * H:
                del w[n]
            elif leg and c.z > rig.chain["L"][0].z + .06 * H:
                del w[n]
        if not w:
            empty += 1
            w = {near_bone(c, ("body", "spine", "chest", "head")): 1.}
        tot = sum(w.values())
        ws[i] = {n: v / tot for n, v in w.items()}
    near = [[] for _ in pc]
    for e in proxy.data.edges:
        a, b = e.vertices
        near[a].append(b)
        near[b].append(a)
    for _ in range(4):
        new = []
        for i, ns in enumerate(near):
            acc = {n: v * .5 for n, v in ws[i].items()}
            for j in ns:
                for n, v in ws[j].items():
                    acc[n] = acc.get(n, 0.) + v * .5 / len(ns)
            new.append(acc)
        ws = new
    tree = KDTree(len(pc))
    for i, c in enumerate(pc):
        tree.insert(c, i)
    tree.balance()
    groups = {n: obj.vertex_groups.new(name=n) for n in rig.bones}
    for i, c in enumerate(co):
        if held(c / H):
            groups["foreR"].add([i], 1., "REPLACE")
            continue
        acc = {}
        for _, j, d in tree.find_n(c, 4):
            for n, v in ws[j].items():
                acc[n] = acc.get(n, 0.) + v / (d + 1e-4)
        top = sorted(acc.items(), key=lambda kv: -kv[1])[:4]
        tot = sum(v for _, v in top)
        for n, v in top:
            groups[n].add([i], v / tot, "REPLACE")
    bpy.data.objects.remove(proxy, do_unlink=True)
    obj.parent = arm
    obj.modifiers.new("Armature", "ARMATURE").object = arm
    print("## pesos", rig.mob, "vazios", empty, "de", len(pc))


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    folder = args[args.index("--preview") + 1] if "--preview" in args else ""
    for mob in [a for a in args if a in JOINTS] or list(JOINTS):
        old = sample_old(mob)
        obj = Q.load(mob)
        if mob == "hood_raider":
            obj.name = obj.data.name = "green_hood"
            drop_scraps(obj)
        rig = Biped(mob, [v.co for v in obj.data.vertices], old)
        arm = Q.build(obj, rig.bones)
        skin(obj, arm, rig)
        table = clips(mob)
        Q.bake(arm, table, lambda pose, t: getattr(rig, pose)(t), {"body"})
        Q.export(mob)
        s = STYLE[mob]
        print("## OK", mob, "andar %.2f m/s, correr %.2f m/s" % (s["walk_stride"] / s["walk_T"], s["run_stride"] / s["run_T"]))
        if folder:
            Q.preview(arm, obj, mob, folder, table, ("jogo",))


if __name__ == "__main__":
    main()

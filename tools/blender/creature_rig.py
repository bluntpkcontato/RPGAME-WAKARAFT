"""Esqueleto e animações dos bichinhos (parado, andar, correr), com o mesmo método do
quadruped_rig.py.

    blender -b --factory-startup -P tools/blender/creature_rig.py -- umbralisk [--preview pasta]

Lê docs/art/creatures/<nome>_pintado.glb e grava assets/creatures/<nome>.glb.
"""
import bpy, sys, pathlib, math
import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import quadruped_rig as q

ROOT = pathlib.Path(__file__).resolve().parents[2]
DIR = ROOT / "docs/art/creatures"
q.OUT = ROOT / "assets/creatures"
smooth = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))

q.JOINTS["umbralisk"] = dict(
    spine=[(.46, .93), (.13, .96), (-.21, 1.0), (-.52, 1.17), (-.83, 1.45), (-1.26, 1.08)],
    tail=[(.60, 1.0), (.80, 1.06), (1.01, 1.02), (1.25, .98), (1.40, 1.45)],
    fore=[(-.25, 1.34), (-.42, .91), (-.28, .66), (-.60, .19), (-.68, .05), (-.80, .02)],
    hind=[(.40, .86), (.30, .54), (.68, .38), (.60, .05), (.47, .02)])
q.STYLE["umbralisk"] = dict(walk="trot", walk_T=.66, walk_stride=1.40, run_T=.46, run_stride=3.25,
    flex=.26, sway=.10, shoulder=.03, head_low=.03, tail=.16, lift=.14, crouch=.15, swish=.18)


SOFT = dict(walk="trot", walk_T=.62, walk_stride=1.25, run_T=.46, run_stride=3.0,
    flex=.24, sway=.10, shoulder=.02, head_low=.03, tail=.16, lift=.12, crouch=.12, swish=.18)
q.JOINTS["vulpixor"] = dict(
    spine=[(.42, .72), (.12, .76), (-.15, .78), (-.42, .92), (-.55, 1.30), (-.95, 1.36)],
    tail=[(.52, .82), (.75, .95), (1.05, 1.05), (1.35, 1.15), (1.68, 1.20)],
    fore=[(-.25, 1.0), (-.42, .72), (-.28, .50), (-.45, .17), (-.50, .04), (-.62, .02)],
    hind=[(.42, .68), (.28, .38), (.62, .26), (.55, .05), (.40, .02)])
q.STYLE["vulpixor"] = {**SOFT, "tail": .20, "swish": .24}
q.JOINTS["lumira"] = dict(
    spine=[(.42, .62), (.15, .66), (-.10, .68), (-.32, .85), (-.25, 1.26), (-.80, 1.32)],
    tail=[(.60, .66), (.75, .65), (.95, .72), (1.08, .90), (1.12, 1.15)],
    fore=[(-.15, .86), (-.36, .60), (-.26, .40), (-.46, .14), (-.52, .04), (-.62, .02)],
    hind=[(.35, .52), (.14, .30), (.58, .18), (.45, .04), (.30, .02)])
q.STYLE["lumira"] = {**SOFT, "walk_T": .52, "walk_stride": .95, "run_T": .42, "run_stride": 2.6, "flex": .30, "tail": .22}
q.JOINTS["floragon"] = dict(
    spine=[(.25, .98), (.02, 1.0), (-.22, 1.02), (-.45, 1.18), (-.55, 1.70), (-1.02, 1.72)],
    tail=[(.34, 1.08), (.55, 1.02), (.85, .90), (1.15, .68), (1.42, .46)],
    fore=[(-.28, 1.20), (-.45, .90), (-.34, .60), (-.44, .20), (-.52, .05), (-.62, .02)],
    hind=[(.22, .92), (.10, .60), (.46, .44), (.43, .06), (.33, .02)])
q.STYLE["floragon"] = {**SOFT, "walk_T": .72, "walk_stride": 1.45, "run_T": .50, "run_stride": 3.4, "flex": .18, "lift": .17}
q.JOINTS["voltzir"] = dict(
    spine=[(.45, .66), (.15, .70), (-.12, .74), (-.34, 1.02), (-.50, 1.42), (-1.30, 1.42)],
    tail=[(.60, .72), (.75, .74), (.90, .78), (1.0, .92), (1.05, 1.12)],
    fore=[(-.05, 1.02), (-.30, .72), (-.08, .50), (-.45, .14), (-.55, .05), (-.72, .03)],
    hind=[(.42, .56), (.25, .36), (.52, .24), (.42, .05), (.30, .02)])
q.STYLE["voltzir"] = {**SOFT, "walk_T": .56, "walk_stride": 1.10, "run_T": .42, "run_stride": 3.0, "head_low": .10, "flex": .28}
q.JOINTS["aquorim"] = dict(
    spine=[(.65, .85), (.40, .88), (.15, .90), (-.15, .92), (-.42, .98), (-.88, .92)],
    tail=[(.90, 1.08), (.98, 1.10), (1.06, 1.13), (1.14, 1.17), (1.22, 1.20)],
    fore=[(.10, .95), (.12, .72), (.22, .50), (.05, .22), (-.05, .06), (-.14, .02)],
    hind=[(.68, .62), (.62, .42), (.72, .26), (.68, .05), (.60, .02)])
q.STYLE["aquorim"] = {**SOFT, "walk_T": .90, "walk_stride": .75, "run_T": .46, "run_stride": 1.70, "flex": .0, "sway": .10,
    "tail": 0., "swish": 0., "lift": .10, "head_low": .02}
SPLIT = {"umbralisk": -.05, "vulpixor": 0., "lumira": 0., "floragon": -.05, "voltzir": -.05, "aquorim": .45}


class Turtle(q.Rig):
    """O casco não dobra: correr é o mesmo trote, mais aberto e mais rápido."""
    def pose(self, body, feet):
        body["spine"] = body["chest"] = body["body"]
        return super().pose(body, feet)

    def run(self, t):
        self.s = {**self.s, "walk_stride": self.s["run_stride"], "lift": .16, "sway": .07}
        out = self.walk(t)
        self.s = q.STYLE[self.mob]
        return out

    def swim(self, t):
        """Remada de tartaruga marinha: as da frente empurram juntas, as de trás batem alternadas."""
        beat = math.sin(q.TAU * t)
        glide = math.sin(q.TAU * (t - .18))
        feet = {}
        for k in self.legs:
            sx = 1 if k[1] == "L" else -1
            if k[0] == "F":
                feet[k] = self.foot(k, .06 + .24 * beat, .20 + .13 * math.cos(q.TAU * t), .75 + .35 * beat, .3, .13 * sx)
            else:
                kick = math.sin(q.TAU * t + (0 if sx > 0 else math.pi))
                feet[k] = self.foot(k, .12 + .11 * kick, .20 + .05 * kick, .8 + .25 * kick, .3, .05 * sx)
        body = {"com": (0, -.05 * glide, .03 * glide), "body": (-.04 + .035 * glide, .02 * math.sin(q.TAU * t), 0),
            "neck": (-.10 - .05 * glide, 0, 0), "head": (-.05 - .02 * glide, 0, 0)}
        body.update(self.tail_wave(t, .16, .05))
        return self.pose(body, feet)


def limb(root, rest, target, bend):
    """Dois ossos até o alvo. rest = (raiz, meio, ponta) no repouso. Devolve giros e a junta do meio."""
    a, c = (rest[1] - rest[0]).length, (rest[2] - rest[1]).length
    line = target - root
    d = max(abs(a - c) * 1.05, min(line.length, (a + c) * .998))
    n = line.normalized()
    end = root + n * d
    side = (bend - n * bend.dot(n)).normalized()
    along = (a * a - c * c + d * d) / (2 * d)
    mid = root + n * along + side * math.sqrt(max(a * a - along * along, 0.))
    up = (rest[1] - rest[0]).rotation_difference(mid - root).to_matrix()
    lo = (rest[2] - rest[1]).rotation_difference(end - mid).to_matrix()
    return up, lo, mid, end


def stride_foot(p, duty, reach, lift):
    """Pé na fase p: (para trás, altura, giro). Apoio na velocidade do chão."""
    p %= 1.
    if p < duty:
        u = p / duty
        return reach * (u - .5), 0., .35 * q.smooth(.7, 1., u)
    u = (p - duty) / (1 - duty)
    return reach * (.5 - q.smooth(0., 1., u)), lift * math.sin(math.pi * u), .7 * math.sin(math.pi * min(1., u * 1.3)) * (1 - u) + .35 * (1 - q.smooth(0, .3, u))


class Bird:
    """Aeralon: anda como ave de rapina e, para correr, voa rasante batendo as asas."""
    def __init__(self, mob, co):
        self.mob, self.H = mob, max(c.z for c in co)
        V = q.V
        b = self.bones = {
            "body": (V((0, .10, .72)), V((0, -.08, 1.02)), None), "chest": (V((0, -.08, 1.02)), V((0, -.22, 1.28)), "body"),
            "neck": (V((0, -.22, 1.28)), V((0, -.36, 1.50)), "chest"), "head": (V((0, -.36, 1.50)), V((0, -.82, 1.45)), "neck"),
            "tail1": (V((0, .22, .74)), V((0, .65, .52)), "body"), "tail2": (V((0, .65, .52)), V((0, 1.3, .32)), "tail1")}
        for k, sx in (("L", 1), ("R", -1)):
            b["wingF" + k] = (V((.20 * sx, .0, 1.25)), V((.50 * sx, .02, 1.70)), "chest")
            b["handF" + k] = (V((.50 * sx, .02, 1.70)), V((1.2 * sx, .15, 1.95)), "wingF" + k)
            low = [c for c in co if c.z < .16 and c.x * sx > 0]
            fx, fy = (min(c.x for c in low) + max(c.x for c in low)) / 2, (min(c.y for c in low) + max(c.y for c in low)) / 2
            hip, hock, ankle = V((.20 * sx, .06, .80)), V((.27 * sx, .12, .47)), V((fx * .95, fy + .02, .20))
            b["upB" + k], b["loB" + k] = (hip, hock, "body"), (hock, ankle, "upB" + k)
            b["pawB" + k] = (ankle, V((fx, fy - .22, .03)), "loB" + k)

    def pose(self, com, pitch, neck, head, tail, wing, feet=None, tuck=0., yaw=0., roll=0.):
        b, D, P, rot = self.bones, {}, {}, q.rot
        D["body"] = rot(pitch, roll, yaw)
        P["body"] = b["body"][0] + q.V(com)
        at = lambda n, base: P[base] + D[base] @ (b[n][0] - b[base][0])
        D["chest"], P["chest"] = D["body"], at("chest", "body")
        P["neck"] = at("neck", "chest")
        D["neck"] = rot(neck[0], 0, neck[1])
        P["head"] = at("head", "neck")
        D["head"] = rot(head[0], 0, head[1])
        P["tail1"], D["tail1"] = at("tail1", "body"), rot(tail[0], 0, tail[1])
        P["tail2"], D["tail2"] = at("tail2", "tail1"), rot(tail[2], 0, tail[1] * 1.6)
        for k, sx in (("L", 1), ("R", -1)):
            flap, sweep, bend, twist = wing
            D["wingF" + k] = D["chest"] @ rot(twist, 0, sweep * sx) @ rot(0, flap * sx, 0)
            P["wingF" + k] = at("wingF" + k, "chest")
            D["handF" + k] = D["chest"] @ rot(twist, 0, sweep * sx * 1.15) @ rot(0, (flap + bend) * sx, 0)
            P["handF" + k] = at("handF" + k, "wingF" + k)
            u, l, w = "upB" + k, "loB" + k, "pawB" + k
            root = at(u, "body")
            if feet is None:
                D[u], D[l], D[w] = rot(tuck), rot(tuck * 1.25), rot(tuck * 1.1)
                P[u] = root
                P[l] = at(l, u)
                P[w] = at(w, l)
            else:
                dy, dz, turn = feet[k]
                tgt = b[w][0] + q.V((0, dy, dz))
                D[u], D[l], P[l], P[w] = limb(root, (b[u][0], b[l][0], b[w][0]), tgt, q.V((0, 1, 0)))
                P[u], D[w] = root, rot(turn)
        return D, P

    def idle(self, t):
        br, w = math.sin(q.TAU * t * 2), math.sin(q.TAU * t)
        look = .45 * (q.smooth(.15, .20, t) - q.smooth(.40, .45, t)) - .40 * (q.smooth(.60, .65, t) - q.smooth(.85, .90, t))
        shake = q.smooth(.46, .49, t) * (1 - q.smooth(.55, .59, t)) * math.sin(q.TAU * t * 26)
        return self.pose((.02 * w, 0, -.03 + .012 * br), .34 + .012 * br, (.05 + .02 * br, look * .4), (.06, look), (.10 + .02 * br, .05 * w, .12),
            (.50 + .03 * br + .10 * shake, .85, .12, -.1), {k: (0., 0., 0.) for k in "LR"}, roll=.02 * w)

    def walk(self, t):
        l, r = stride_foot(t, .60, .60, .20), stride_foot(t + .5, .60, .60, .20)
        beat, sw = math.cos(2 * q.TAU * (t - .05)), math.cos(q.TAU * (t - .05))
        return self.pose((.04 * math.sin(q.TAU * (t + .05)), -.02 * beat, -.04 - .025 * beat), .36 + .02 * beat, (.08 + .05 * beat, 0), (.06 - .03 * beat, 0),
            (.12 - .03 * beat, .10 * sw, .14), (.50 + .05 * beat, .85, .12, -.1), {"L": l, "R": r}, yaw=-.08 * sw, roll=.05 * math.sin(q.TAU * (t + .05)))

    def run(self, t):
        # desce rápido com a asa aberta, sobe com a ponta dobrada
        f = math.sin(q.TAU * t + .45 * math.sin(q.TAU * t))
        lag = math.sin(q.TAU * (t - .13) + .45 * math.sin(q.TAU * (t - .13)))
        return self.pose((0, 0, .42 - .10 * math.cos(q.TAU * (t - .30))), .86 + .05 * lag, (.42 + .04 * f, 0), (.12 - .03 * f, 0), (-.28 + .10 * lag, 0, -.34 + .16 * lag),
            (.72 - .72 * f, .12, -.10 + .42 * -lag * .8, .06 * f), None, tuck=1.05 + .06 * lag)

    def hover(self, t):
        """Parado no ar: corpo mais em pé, batidas largas e pés soltos."""
        f = math.sin(q.TAU * t + .45 * math.sin(q.TAU * t))
        lag = math.sin(q.TAU * (t - .13) + .45 * math.sin(q.TAU * (t - .13)))
        return self.pose((0, .02 * lag, .42 - .11 * math.cos(q.TAU * (t - .30))), .48 + .05 * lag, (.10 + .04 * f, 0), (.06 - .03 * f, 0), (.02 + .10 * lag, 0, -.05 + .14 * lag),
            (.66 - .68 * f, .22, -.08 - .34 * lag, .10 * f), None, tuck=.42 + .06 * lag)

    def glide(self, t):
        """Planando: asas abertas, só a ponta trabalha."""
        w, v = math.sin(q.TAU * t), math.sin(q.TAU * (t - .2))
        return self.pose((0, 0, .42 + .03 * w), .88 + .02 * v, (.42, .04 * w), (.12, .05 * w), (-.30 + .04 * v, 0, -.36 + .06 * v),
            (.70 + .05 * w, .10, -.12 + .07 * v, .02 * w), None, tuck=1.08, roll=.05 * v)


class Golem:
    """Terragorn: anda pesado sobre as pernas; corre apoiando os punhos, como gorila."""
    def __init__(self, mob, co):
        self.mob, self.H = mob, max(c.z for c in co)
        V = q.V
        self.bones = b = {"body": (V((0, .16, .62)), V((0, .16, .90)), None), "chest": (V((0, .16, .90)), V((0, .20, 1.55)), "body"),
             "head": (V((0, .20, 1.60)), V((0, .20, 2.25)), "chest"), "tail1": (V((0, .30, .62)), V((0, .40, .62)), "body")}
        arm = {"L": ((.62, .30, 1.50), (.80, .26, 1.12), (.98, .14, .20)), "R": ((-.70, .24, 1.36), (-.84, .18, .96), (-1.0, .06, .14))}
        for k, sx in (("L", 1), ("R", -1)):
            s, e, h = (V(v) for v in arm[k])
            b["upF" + k], b["loF" + k] = (s, e, "chest"), (e, h, "upF" + k)
            low = [c for c in co if c.z < .10 and .15 < c.x * sx < .72]
            fy = (min(c.y for c in low) + max(c.y for c in low)) / 2
            hip, knee, ankle = V((.30 * sx, .18, .66)), V((.40 * sx, .12, .40)), V((.44 * sx, fy + .04, .15))
            b["upB" + k], b["loB" + k] = (hip, knee, "body"), (knee, ankle, "upB" + k)
            b["pawB" + k] = (ankle, V((.44 * sx, fy - .16, .03)), "loB" + k)

    def pose(self, com, body, chest, head, arms, feet, hands=None):
        b, D, P, rot = self.bones, {}, {}, q.rot
        D["body"], P["body"] = rot(*body), b["body"][0] + q.V(com)
        at = lambda n, base: P[base] + D[base] @ (b[n][0] - b[base][0])
        D["chest"], P["chest"] = rot(*chest), at("chest", "body")
        D["head"], P["head"] = rot(*head), at("head", "chest")
        D["tail1"], P["tail1"] = D["body"], at("tail1", "body")
        for k, sx in (("L", 1), ("R", -1)):
            u, l, w = "upF" + k, "loF" + k, "pawB" + k
            P[u] = at(u, "chest")
            if hands:
                dy, dz, _ = hands[k]
                D[u], D[l], P[l], _ = limb(P[u], (b[u][0], b[l][0], b[l][1]), q.V((b[l][1].x, b[l][1].y + dy, b[l][1].z + dz)), q.V((.5 * sx, 1, 0)))
            else:
                sw, bend, out = arms[k]
                D[u] = rot(sw, -out * sx, 0) 
                P[l] = at(l, u)
                D[l] = rot(sw + bend, -out * sx * .6, 0)
            u, l = "upB" + k, "loB" + k
            P[u] = at(u, "body")
            dy, dz, turn = feet[k]
            D[u], D[l], P[l], P[w] = limb(P[u], (b[u][0], b[l][0], b[w][0]), b[w][0] + q.V((0, dy, dz)), q.V((.15 * sx, -1, 0)))
            D[w] = rot(turn)
        return D, P

    def idle(self, t):
        br, w = math.sin(q.TAU * t * 2), math.sin(q.TAU * t)
        look = .35 * (q.smooth(.15, .28, t) - q.smooth(.42, .54, t)) - .3 * (q.smooth(.60, .72, t) - q.smooth(.84, .95, t))
        return self.pose((.03 * w, 0, -.02 + .008 * br), (0, .02 * w, 0), (.05 + .025 * br, .01 * w, look * .2), (.02 * br, 0, look),
            {"L": (.02 * br, -.06, .05 + .015 * br), "R": (.02 * br, -.06, .05 + .015 * br)}, {k: (0., 0., 0.) for k in "LR"})

    def walk(self, t):
        l, r = stride_foot(t, .60, .57, .13), stride_foot(t + .5, .60, .57, .13)
        beat, sw = math.cos(2 * q.TAU * (t - .06)), math.cos(q.TAU * (t - .02))
        roll = .09 * math.sin(q.TAU * (t + .02))
        return self.pose((.06 * math.sin(q.TAU * (t + .02)), 0, -.04 - .03 * beat), (.03, roll * .6, -.14 * sw), (.10 + .03 * beat, -roll * .5, .20 * sw), (.04 - .03 * beat, 0, 0),
            {"L": (.42 * sw, -.16, .10), "R": (-.42 * sw, -.16, .10)}, {"L": (l[0], l[1], l[2] * .6), "R": (r[0], r[1], r[2] * .6)})

    def run(self, t):
        hands = {"L": stride_foot(t + .04, .34, 1.05, .34), "R": stride_foot(t - .06, .34, 1.05, .34)}
        hands = {k: (v[0] - .42, v[1], 0) for k, v in hands.items()}
        feet = {"L": stride_foot(t - .48, .30, .92, .20), "R": stride_foot(t - .56, .30, .92, .20)}
        feet = {k: (v[0] - .02, v[1], v[2]) for k, v in feet.items()}
        c, s = math.cos(q.TAU * (t - .17)), math.sin(q.TAU * (t - .17))
        return self.pose((0, .06 * s, .02 + .07 * math.cos(q.TAU * (t - .45)) ), (.42 + .16 * c, 0, 0), (.62 + .12 * c, 0, .03 * s), (.16 - .05 * c, 0, 0), None, feet, hands)


BODY = {"aeralon": Bird, "terragorn": Golem, "aquorim": Turtle}
# velocidade natural (m/s) dos que não usam q.STYLE: tempo do ciclo e metros por ciclo
PACE = {"aeralon": dict(walk_T=.72, walk_stride=1.0, run_T=.56, run_stride=4.2),
        "terragorn": dict(walk_T=1.0, walk_stride=.95, run_T=.56, run_stride=3.07)}

# clipes a mais: Aeralon no ar, Aquorim na água
EXTRA = {"aeralon": {"hover": ("hover", .62, True), "glide": ("glide", 2.4, True)}, "aquorim": {"swim": ("swim", 1.3, True)}}


def reshape(name, v):
    """Correções de forma em metros (x, y, z), com o bicho já olhando para -Y."""
    if name in SPLIT:
        # um lado veio com as patas mais à frente que o outro: mede e centraliza
        H, cut = v[:, 2].max(), SPLIT[name]
        a, b = (.30, .85) if name == "umbralisk" else (.10 * H, .38 * H)
        if name == "aquorim":                              # patas de trás não chegavam ao chão
            back = (v[:, 1] > .5) & (v[:, 2] < .6)
            v[back, 2] -= (v[back & (v[:, 2] < .3), 2].min() - .005) * (1 - smooth(.15, .55, v[back, 2]))
        low = v[v[:, 2] < (.12 if name == "umbralisk" else .055 * H)]
        for front in (True, False):
            s = low[(low[:, 1] < (0 if name == "umbralisk" else cut)) == front]
            l, r = s[s[:, 0] > 0][:, 1], s[s[:, 0] < 0][:, 1]
            off = ((l.min() + l.max()) - (r.min() + r.max())) / 2
            print("## diferença entre as patas", "frente" if front else "trás", round(float(off), 3))
            legs = (v[:, 1] < cut) if front else (v[:, 1] > cut)
            w = legs * (1 - smooth(a, b, v[:, 2])) * np.tanh(v[:, 0] / .05)
            v[:, 1] -= off / 2 * w
    if name == "umbralisk":
        # pontas da juba recolhidas: é ali que o herói senta
        k = smooth(1.13, 1.27, v[:, 2]) * (1 - smooth(.46, .52, v[:, 1]))
        y = v[:, 1]
        short = np.where(y > -.42, -.42 + (y + .42) * .44, y)
        v[:, 1] = y * (1 - k) + short * k
    if name == "aeralon":                                  # cauda torta para um lado: alinha com o corpo
        t = (v[:, 1] > .55) & (v[:, 2] < .85)
        ang = math.atan2(v[t, 0].mean(), v[t, 1].mean() - .15)
        print("## cauda virada %.0f graus" % math.degrees(ang))
        k = ang * smooth(.18, .55, v[:, 1]) * (v[:, 2] < .95)
        x, y = v[:, 0].copy(), v[:, 1] - .15
        v[:, 0], v[:, 1] = x * np.cos(k) - y * np.sin(k), x * np.sin(k) + y * np.cos(k) + .15
    return v


def fix_weights(name, obj):
    """A juba inteira segue o pescoço e o peito, para não esticar com o lombo."""
    if name != "umbralisk":
        return firm(name, obj)
    ids = {g.index: g.name for g in obj.vertex_groups}
    g = {n: obj.vertex_groups[n] for n in ("neck", "chest", "head")}
    for vt in obj.data.vertices:
        c = vt.co
        k = float(smooth(1.20, 1.36, c.z) * smooth(-.80, -.62, c.y) * (c.y < .5) * (abs(c.x) < .6))
        if k <= 0:
            continue
        old = {ids[e.group]: e.weight for e in vt.groups}
        neck = float(1 - smooth(-.55, -.05, c.y)) * .75 + .1
        want = {"neck": neck, "chest": 1 - neck}
        mix = {n: old.get(n, 0) * (1 - k) + want.get(n, 0) * k for n in set(old) | set(want)}
        top = sorted(mix.items(), key=lambda kv: -kv[1])[:4]
        tot = sum(w for _, w in top)
        for n in old:
            obj.vertex_groups[n].remove([vt.index])
        for n, w in top:
            if w > 1e-4:
                obj.vertex_groups[n].add([vt.index], w / tot, "REPLACE")


def want_weights(name, c):
    """Pesos decididos por região: [(quanto, {osso: parte})], o último manda mais."""
    x, y, z = c
    ax, S = abs(x), lambda a, b, t: float(smooth(a, b, t))
    side = "L" if x > 0 else "R"
    if name == "vulpixor":
        return [(S(1.16, 1.32, z) * (y < .2), {"head": 1}), (S(.58, .72, y) * S(.40, .46, z), None), (S(.98, 1.1, z) * S(.25, .35, y), None)]
    if name == "lumira":
        return [(S(1.10, 1.24, z) * (y < .55 or z > 1.5), {"head": 1}), (S(.62, .72, y) * S(.30, .36, z) * (z < 1.4), None)]
    if name == "floragon":
        return [(max(S(1.50, 1.66, z), S(.42, .48, ax) * (z > 1.5)) * (y < .2 or z > 1.75), {"head": 1}), (S(.50, .62, y) * (z < 1.6 and (z > .62 or y > .75)), None)]
    if name == "voltzir":
        return [(S(1.22, 1.34, z), {"head": 1}), (S(.70, .80, y) * (z > .42), None)]
    if name == "aquorim":
        shell = S(-.03, .04, y - (-.30 + (1.32 - z) * .48)) * S(-.06, .0, z - (.78 - .28 * y))
        if y < .15 and ax < .34 and z < 1.24:
            shell *= S(-.05, .15, y)
        return [(shell, {"spine": 1})]
    if name == "aeralon":
        out = [(S(.30, .55, y) * (z < .92 and z > .22 or y > .5), None)]
        w = S(.17, .32, ax) * S(.84, .98, z + max(0., ax - .4) * .3) * (y > -.22)
        h = S(.42, .74, ax)
        return out + [(w, {"wingF" + side: 1 - h, "handF" + side: h})]
    if name == "terragorn":
        edge = .40 - .10 * S(1.4, 1.7, z) if x > 0 else .46
        fore = ax > (.75 if z < .17 else .635)
        elbow = 1.10 if x > 0 else (1.02 if x < -.98 else .94)
        low = 1 - S(elbow - .05, elbow + .05, z)
        arm = S(edge - .02, edge + .05, ax) if z > .88 else float(fore)
        out = [(1, {"body": 1 - S(.78, .88, z), "chest": S(.78, .88, z)})]
        leg = (1 - S(.60, .76, z)) * S(.15, .24, ax) * (not fore)
        knee = S(.34, .46, z)
        out.append((leg, {"upB" + side: knee, "loB" + side: (1 - knee) * S(.13, .2, z), "pawB" + side: (1 - knee) * (1 - S(.13, .2, z))}))
        out.append((S(1.56, 1.66, z) * (ax < .46), {"head": 1}))
        out.append((arm * (not (z > 1.62 and ax < .30)), {"upF" + side: 1 - low, "loF" + side: low}))
        return out
    return []


def firm(name, obj):
    ids = {g.index: g.name for g in obj.vertex_groups}
    g = {n: obj.vertex_groups[n] for n in ids.values()}
    for vt in obj.data.vertices:
        old = {ids[e.group]: e.weight for e in vt.groups}
        mix = dict(old)
        for k, want in want_weights(name, vt.co):
            if k <= 0:
                continue
            if want is None:                               # só a cauda
                tail = {n: w for n, w in mix.items() if n.startswith("tail")}
                tot = sum(tail.values())
                want = {n: w / tot for n, w in tail.items()} if tot > .02 else {"tail1": 1}
            mix = {n: mix.get(n, 0) * (1 - k) + want.get(n, 0) * k for n in set(mix) | set(want)}
        top = sorted(mix.items(), key=lambda kv: -kv[1])[:4]
        tot = sum(w for _, w in top)
        for n in old:
            g[n].remove([vt.index])
        for n, w in top:
            if w > 1e-4:
                g[n].add([vt.index], w / tot, "REPLACE")


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    name = args[0]
    folder = args[args.index("--preview") + 1] if "--preview" in args else ""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(DIR / f"{name}_pintado.glb"))
    obj = next(o for o in bpy.data.objects if o.type == "MESH")
    world = obj.matrix_world.copy()
    obj.parent = None
    obj.matrix_world.identity()
    obj.data.transform(world)
    for o in list(bpy.data.objects):
        if o is not obj:
            bpy.data.objects.remove(o, do_unlink=True)
    obj.name = obj.data.name = name
    n = len(obj.data.vertices)
    v = np.empty(n * 3, np.float32)
    obj.data.vertices.foreach_get("co", v)
    v = reshape(name, v.reshape(-1, 3).astype(float))
    obj.data.vertices.foreach_set("co", v.astype(np.float32).ravel())
    obj.data.update()
    rig = BODY.get(name, q.Rig)(name, [x.co for x in obj.data.vertices])
    arm = q.build(obj, rig.bones)
    q.skin(obj, arm, rig)
    fix_weights(name, obj)
    s = q.STYLE.get(name) or PACE[name]
    table = {"idle": ("idle", 5.0, True), "walk": ("walk", s["walk_T"], True), "run": ("run", s["run_T"], True)}
    table.update(EXTRA.get(name, {}))
    q.bake(arm, table, lambda pose, t: getattr(rig, pose)(t), {"body", "scapFL", "scapFR"} & set(rig.bones))
    q.export(name)
    print("## OK", name, "andar %.2f m/s, correr %.2f m/s" % (s["walk_stride"] / s["walk_T"], s["run_stride"] / s["run_T"]))
    if folder:
        q.preview(arm, obj, name, folder, table, ("jogo",))


main()

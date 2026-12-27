"""Esqueleto e animações dos quadrúpedes (tigre, javali, lobo, raposa-escorpião),
feitos a partir de vídeos de animais reais (ver docs/MOVIMENTO_MOBS.md).

    blender -b -P tools/blender/quadruped_rig.py -- [mob ...] [--preview pasta]

Lê a malha de docs/art/mobs_3d/gait_src/<mob>.glb e grava assets/enemies/models/<mob>.glb.
Frente = -Y, esquerda = +X. As patas são resolvidas de baixo para cima: o apoio anda
para trás na velocidade do chão e o resto da perna acompanha, então não escorrega.
Rotação X positiva = nariz para baixo; Z negativa = lado esquerdo para a frente.
"""
import bpy, math, os, sys, pathlib
from mathutils import Vector as V, Matrix, Quaternion
from mathutils.kdtree import KDTree

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC, OUT = ROOT / "docs/art/mobs_3d/gait_src", ROOT / "assets/enemies/models"
FPS = 30
TAU = math.tau

# Juntas em (y, z), medidas no perfil de cada modelo.
# spine: bacia, lombo, peito, base do pescoço, nuca, focinho
# fore: topo da escápula, ombro, cotovelo, punho, almofada, dedos | hind: quadril, joelho, jarrete, almofada, dedos
JOINTS = {
    "tiger": dict(
        spine=[(.52, 1.10), (.08, 1.12), (-.42, 1.12), (-.86, 1.10), (-1.24, 1.20), (-1.68, 1.05)],
        tail=[(.64, 1.12), (.86, .90), (1.00, .52), (1.18, .25), (1.68, .28)],
        fore=[(-.62, 1.34), (-.84, .86), (-.62, .57), (-.74, .21), (-.80, .05), (-1.0, .03)],
        hind=[(.42, .98), (.28, .60), (.58, .33), (.42, .06), (.28, .03)]),
    "boar": dict(
        spine=[(.48, .76), (.14, .78), (-.18, .78), (-.45, .76), (-.64, .74), (-1.17, .58)],
        tail=[(.63, .83), (.76, .72), (.90, .57), (1.02, .47), (1.19, .36)],
        fore=[(-.32, 1.02), (-.42, .68), (-.23, .47), (-.25, .23), (-.29, .05), (-.42, .02)],
        hind=[(.44, .70), (.35, .43), (.58, .25), (.50, .05), (.38, .02)]),
    "wolf": dict(
        spine=[(.42, .85), (.08, .85), (-.28, .83), (-.60, .80), (-.84, .82), (-1.20, .72)],
        tail=[(.52, .84), (.64, .64), (.78, .46), (.95, .33), (1.20, .27)],
        fore=[(-.46, .92), (-.59, .64), (-.42, .45), (-.51, .17), (-.55, .05), (-.70, .03)],
        hind=[(.34, .77), (.19, .56), (.47, .31), (.39, .06), (.22, .03)]),
    "scorpion_fox": dict(
        spine=[(.25, .55), (.06, .56), (-.13, .56), (-.31, .57), (-.42, .64), (-.82, .65)],
        tail=[(.30, .54), (.66, .66), (.75, .98), (.52, 1.24), (.12, 1.16)],
        fore=[(-.25, .69), (-.37, .47), (-.25, .33), (-.45, .14), (-.50, .05), (-.60, .03)],
        hind=[(.22, .49), (.11, .34), (.34, .24), (.265, .05), (.12, .03)]),
}

# walk: "lateral" (gato: uma pata de cada vez) ou "trot" (lobo, javali: diagonais juntas).
# T = segundos por ciclo, stride = metros por ciclo (natural = stride / T).
STYLE = {
    "tiger": dict(walk="lateral", walk_T=1.00, walk_stride=1.45, run_T=.60, run_stride=3.2,
        flex=.42, sway=.22, shoulder=.075, head_low=.12, tail=.24, lift=.13, crouch=.24, swish=.35),
    "wolf": dict(walk="trot", walk_T=.60, walk_stride=1.12, run_T=.46, run_stride=2.25,
        flex=.36, sway=.11, shoulder=.035, head_low=.10, tail=.14, lift=.11, crouch=.15, swish=.16),
    "scorpion_fox": dict(walk="trot", walk_T=.50, walk_stride=.80, run_T=.42, run_stride=1.85,
        flex=.32, sway=.11, shoulder=.015, head_low=.05, tail=.10, lift=.08, crouch=.10, swish=.12),
    "boar": dict(walk="trot", walk_T=.52, walk_stride=.88, run_T=.44, run_stride=1.75,
        flex=.16, sway=.06, shoulder=.012, head_low=.08, tail=.30, lift=.09, crouch=.09, swish=.45),
}


def smooth(a, b, x):
    t = max(0., min(1., (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def rot(x=0., y=0., z=0.):
    return Matrix.Rotation(z, 3, "Z") @ Matrix.Rotation(y, 3, "Y") @ Matrix.Rotation(x, 3, "X")


def keys(t, table):
    """Interpola dicionários de números por tempo; o que falta vale 0."""
    prev = table[0]
    for cur in table[1:]:
        if t <= cur[0] or cur is table[-1]:
            u = smooth(prev[0], cur[0], t)
            return {k: prev[1].get(k, 0.) * (1 - u) + cur[1].get(k, 0.) * u for k in set(prev[1]) | set(cur[1])}
        prev = cur


class Rig:
    def __init__(self, mob, co):
        self.mob, self.s, j = mob, STYLE[mob], JOINTS[mob]
        self.H = max(c.z for c in co)
        p = lambda yz, x=0.: V((x, yz[0], yz[1]))
        sp, tl = [p(q) for q in j["spine"]], [p(q) for q in j["tail"]]
        b = self.bones = {}
        b["body"] = (sp[0], sp[1], None)
        b["spine"] = (sp[1], sp[2], "body")
        b["chest"] = (sp[2], sp[3], "spine")
        b["neck"] = (sp[3], sp[4], "chest")
        b["head"] = (sp[4], sp[5], "neck")
        for i in range(4):
            b[f"tail{i + 1}"] = (tl[i], tl[i + 1], "body" if i == 0 else f"tail{i}")
        self.legs = ("FL", "FR", "BL", "BR")
        self.chain = {}
        for k in self.legs:
            sx = 1 if k[1] == "L" else -1
            fore = k[0] == "F"
            pts = j["fore" if fore else "hind"]
            ball = pts[-2]
            near = [c.x for c in co if c.z < .09 * self.H and c.x * sx > 0 and abs(c.y - ball[0]) < .14 * self.H]
            fx = sum(near) / len(near)
            # a perna desce quase reta: o quadril fica um pouco mais para dentro
            top = pts[0][1]
            q = [p(yz, fx * (.55 if fore and i == 0 else 1. - .16 * smooth(.35 * top, .9 * top, yz[1]))) for i, yz in enumerate(pts)]
            names = (["scap", "up", "lo", "paw", "toe"] if fore else ["up", "lo", "paw", "toe"])
            parent = "chest" if fore else "body"
            for i, n in enumerate(names):
                b[n + k] = (q[i], q[i + 1], parent)
                parent = n + k
            self.chain[k] = q[1:] if fore else q   # ombro/quadril, cotovelo/joelho, punho/jarrete, almofada, dedo
        self.leg_len = {k: (q[1] - q[0]).length + (q[2] - q[1]).length for k, q in self.chain.items()}

    # --- corpo: cada peça da coluna recebe a rotação no mundo; o centro fica em `com` ---
    def pose(self, body, feet):
        """body: rot. (x, y, z) por peça + 'com'. feet: {pata: (almofada, giro do punho, giro dos dedos)}."""
        b, D, P = self.bones, {}, {}
        D["body"], D["spine"], D["chest"] = (rot(*body.get(n, (0, 0, 0))) for n in ("body", "spine", "chest"))
        P["body"] = b["body"][0].copy()
        seg = lambda n: b[n][1] - b[n][0]
        P["spine"] = P["body"] + D["body"] @ seg("body")
        P["chest"] = P["spine"] + D["spine"] @ seg("spine")
        mid = (P["body"] + P["chest"] + D["chest"] @ seg("chest")) / 2
        rest = (b["body"][0] + b["chest"][1]) / 2
        shift = rest + V(body.get("com", (0, 0, 0))) - mid
        for n in ("body", "spine", "chest"):
            P[n] = P[n] + shift
        D["neck"], D["head"] = rot(*body.get("neck", (0, 0, 0))), rot(*body.get("head", (0, 0, 0)))
        P["neck"] = P["chest"] + D["chest"] @ seg("chest")
        P["head"] = P["neck"] + D["neck"] @ seg("neck")
        up, at = D["body"], P["body"] + D["body"] @ (b["tail1"][0] - b["body"][0])
        for i in range(1, 5):
            n = f"tail{i}"
            D[n] = up @ rot(*body.get(n, (0, 0, 0)))
            P[n] = at
            at, up = at + D[n] @ seg(n), D[n]
        for k in self.legs:
            q = self.chain[k]
            ball, paw, toe = feet[k]
            fore = k[0] == "F"
            base = "chest" if fore else "body"
            root = P[base] + D[base] @ (q[0] - b[base][0])
            if fore:
                # escápula: desliza com a passada e sobe quando a pata carrega o peso
                slide, rise = body.get("scap" + k, (0., 0.))
                top0 = b["scap" + k][0]
                top = P[base] + D[base] @ (top0 - b[base][0] + V((0, -slide * .35, rise)))
                root = root + D[base] @ V((0, slide, rise * .6))
                D["scap" + k] = (D[base] @ (q[0] - top0)).rotation_difference(root - top).to_matrix() @ D[base]
                P["scap" + k] = top
                root = top + (root - top).normalized() * (q[0] - top0).length
            Dp = rot(paw)
            wrist = ball + Dp @ (q[2] - q[3])
            a, c = (q[1] - q[0]).length, (q[2] - q[1]).length
            line = wrist - root
            d = max(abs(a - c) * 1.05, min(line.length, (a + c) * .995))
            n = line.normalized()
            wrist = root + n * d
            bend = D[base] @ (q[1] - q[0])
            bend = V((0, 1 if fore else -1, 0)) * .6 + bend * .4 / a
            bend = (bend - n * bend.dot(n)).normalized()
            along = (a * a - c * c + d * d) / (2 * d)
            mid_j = root + n * along + bend * math.sqrt(max(a * a - along * along, 0.))
            D["up" + k] = (q[1] - q[0]).rotation_difference(mid_j - root).to_matrix()
            D["lo" + k] = (q[2] - q[1]).rotation_difference(wrist - mid_j).to_matrix()
            P["up" + k], P["lo" + k], P["paw" + k] = root, mid_j, wrist
            D["paw" + k] = Dp
            P["toe" + k] = wrist + Dp @ (q[3] - q[2])
            D["toe" + k] = rot(toe)
        return D, P

    def foot(self, k, dy=0., dz=0., paw=0., toe=0., dx=0.):
        return (self.chain[k][3] + V((dx, dy, dz)), paw, toe)

    # --- passadas ------------------------------------------------------------
    def step(self, k, p, duty, reach, lift, center, flick, roll, narrow=0.):
        """Uma pata na fase p (0 = tocou o chão). Devolve alvo e quanto ela está à frente (-1..1)."""
        p %= 1.
        if p < duty:
            u = p / duty
            y = center + reach * (u - .5)
            # fim do apoio: o calcanhar sobe e os dedos ficam
            r = roll * smooth(.55, 1., u)
            return self.foot(k, y, 0., r - .16 * (1 - smooth(0., .25, u)), 0., narrow), 1 - 2 * u, 1.
        s = (p - duty) / (1 - duty)
        m = reach / duty * (1 - duty) * .55          # sai e chega na velocidade do chão
        h00, h10, h01, h11 = 2*s**3 - 3*s*s + 1, s**3 - 2*s*s + s, -2*s**3 + 3*s*s, s**3 - s*s
        y = center + h00 * reach / 2 + h10 * m - h01 * reach / 2 + h11 * m
        z = lift * math.sin(math.pi * min(1., s ** .8)) ** 1.15
        # o punho dobra logo que sai do chão e estica antes de pousar
        bendy = flick * math.sin(math.pi * s ** .62) + roll * (1 - smooth(0., .3, s)) - .16 * smooth(.75, 1., s)
        toe = bendy + .35 * flick * math.sin(math.pi * s ** .7) * (1 - s)
        toe *= smooth(0., .15, s)
        tip = (self.chain[k][4] - self.chain[k][3]).length * 1.25
        z = max(z, math.sin(max(0., min(1.5, toe))) * tip)
        return self.foot(k, y, z, bendy, toe, narrow), -1 + 2 * smooth(0., 1., s), 0.

    def gait(self, t, phases, duty, stride, lift, center, flick, roll):
        feet, fwd, load = {}, {}, {}
        for k in self.legs:
            e = k[0]
            sx = -1 if k[1] == "L" else 1
            narrow = sx * abs(self.chain[k][3].x) * (.22 if self.mob == "tiger" else .12)
            feet[k], fwd[k], load[k] = self.step(k, t - phases[k], duty[e], stride * duty[e], lift[e], center[e], flick[e], roll[e], narrow)
        return feet, fwd, load

    def tail_wave(self, t, yaw, pitch=0., lift=(0, 0, 0, 0), lag=.13, freq=1):
        """Onda que percorre a cauda: cada pedaço repete o anterior com atraso e mais força."""
        out = {}
        if self.mob == "scorpion_fox":
            pitch *= .8
        for i in range(4):
            a = TAU * (t * freq - lag * i)
            out[f"tail{i + 1}"] = (lift[i] + pitch * (.5 + .3 * i) * math.sin(2 * a), 0., yaw * (.45 + .3 * i) * math.sin(a))
        return out

    def walk(self, t):
        s, L = self.s, self.leg_len["BL"]
        lateral = s["walk"] == "lateral"
        if lateral:   # traseira pousa, a dianteira do mesmo lado sai logo depois
            ph, duty = {"BL": 0., "FL": .25, "BR": .5, "FR": .75}, {"F": .62, "B": .63}
        else:
            ph, duty = {"FL": 0., "BR": .02, "FR": .5, "BL": .52}, {"F": .46, "B": .48}
        feet, fwd, load = self.gait(t, ph, duty, s["walk_stride"], {"F": s["lift"], "B": s["lift"] * .75},
            {"F": 0. if self.mob != "scorpion_fox" else .07, "B": -.02}, {"F": 1.15, "B": .7}, {"F": .5, "B": .62})
        hip, sho = (fwd["BL"] - fwd["BR"]) / 2, (fwd["FL"] - fwd["FR"]) / 2
        k = s["sway"]
        sw = lambda a, b: smooth(0, 1, max(0., math.sin(TAU * (t - a) + b)))
        # quadril cai do lado da pata que está no ar
        air = lambda a, b: (1 - load[a]) * math.sin(math.pi * min(1., max(0., self.air_u(t - ph[a], duty[a[0]])))) - (1 - load[b]) * math.sin(math.pi * min(1., max(0., self.air_u(t - ph[b], duty[b[0]]))))
        roll_b, roll_f = air("BL", "BR") * k * .55, air("FL", "FR") * k * .4
        beat = math.cos(2 * TAU * (t - (.12 if lateral else duty["F"] / 2)))
        bob = (.010 if lateral else .028) * self.H
        nod = math.cos(2 * TAU * (t - .33)) if lateral else -beat
        body = {
            "com": (k * .22 * L * math.sin(TAU * (t - .32)), 0, -bob * beat - .02 * self.H),
            "body": (.02 * beat, roll_b, -k * hip),
            "spine": (-.015 * beat, (roll_b + roll_f) / 2, -k * .1 * (hip + sho)),
            "chest": (.025 * nod, roll_f, -k * .8 * sho),
            "neck": (s["head_low"] + .045 * nod, roll_f * .3, -k * .25 * sho),
            "head": (s["head_low"] * .35 - .03 * nod, 0., .05 * k * sho),
        }
        for q in ("FL", "FR"):
            loaded = smooth(0., .25, (t - ph[q]) % 1.) * (1 - smooth(duty["F"] * .75, duty["F"] + .1, (t - ph[q]) % 1.))
            body["scap" + q] = (-fwd[q] * .10 * L, s["shoulder"] * (loaded * 1.5 - .5))
        lift = {"boar": (.5, .25, .1, 0), "tiger": (.1, .05, -.05, -.1)}.get(self.mob, (.05, 0, 0, 0))
        body.update(self.tail_wave(t - .1, s["tail"], .05, lift))
        return self.pose(body, feet)

    @staticmethod
    def air_u(p, duty):
        p %= 1.
        return 0. if p < duty else (p - duty) / (1 - duty)

    def run(self, t):
        """Galope: traseiras empurram, coluna estica no voo, dianteiras recebem uma após a
        outra, coluna arredonda e as traseiras passam por fora delas (chita a 1200 qps)."""
        s, L = self.s, self.leg_len["BL"]
        heavy = self.mob == "boar"
        ph = {"BL": 0., "BR": .09, "FR": .42, "FL": .53}
        duty = {"F": .27, "B": .29}
        feet, fwd, load = self.gait(t, ph, duty, s["run_stride"], {"F": .26 * L, "B": .24 * L},
            {"F": .02 * L, "B": -.06 * L}, {"F": 1.7, "B": 1.05}, {"F": .8, "B": .85})
        f = math.cos(TAU * (t - .90))
        bend = s["flex"] * (f if f > 0 else f * .55)
        pitch = (.07 if heavy else .10) * math.cos(TAU * (t - .60))
        rise = .035 * self.H * math.cos(2 * TAU * (t - .90)) + .015 * self.H * f
        lean = .06 * math.sin(TAU * (t - .45))
        body = {
            "com": (0, 0, rise - .03 * self.H),
            "body": (-bend + pitch, 0, lean * .6), "spine": (-bend * .1 + pitch, 0, 0),
            "chest": (bend * .75 + pitch, 0, -lean * .6),
            # a cabeça quase não balança: compensa o tronco
            "neck": (s["head_low"] * .9 + pitch * .25 - .05 + bend * .2, 0, 0),
            "head": (.02 + pitch * .12, 0, 0),
        }
        for q in ("FL", "FR"):
            body["scap" + q] = (-fwd[q] * .20 * L, s["shoulder"] * .6 * load[q])
        base = {"tiger": (.45, .25, .1, .05), "wolf": (.6, .25, .1, 0), "boar": (.8, .3, .1, 0)}.get(self.mob, (0, 0, 0, 0))
        for i in range(4):   # chicote vertical atrasado em relação à bacia
            body[f"tail{i + 1}"] = (base[i] + (.10 + .05 * i) * (.5 if self.mob == "scorpion_fox" else 1.) * math.sin(TAU * (t - .05 - .11 * i)), 0, .06 * math.sin(TAU * (t - .1 * i)))
        return self.pose(body, feet)

    def idle(self, t):
        """Parado: respira, passa o peso de um lado para o outro, olha em volta. Patas fixas."""
        s, H = self.s, self.H
        br = math.sin(TAU * t * 2)
        w = math.sin(TAU * t)
        look = .28 * (smooth(.18, .30, t) - smooth(.42, .54, t)) - .24 * (smooth(.60, .70, t) - smooth(.84, .95, t))
        sniff = smooth(.30, .36, t) * (1 - smooth(.42, .48, t))
        body = {
            "com": (.022 * H * w, .006 * H * math.sin(TAU * t + 1), -.02 * H + .006 * H * br),
            "body": (.012 * br, .035 * w, -.03 * w), "spine": (-.012 * br, .015 * w, 0),
            "chest": (-.022 * br, -.02 * w, .03 * w + look * .12),
            "neck": (s["head_low"] * .4 - .03 * br + .05 * sniff, 0, look * .5),
            "head": (.02 * br + .08 * sniff * math.sin(TAU * t * 12), look * -.15, look),
            "scapFL": (0, .012 * H * w), "scapFR": (0, -.012 * H * w),
        }
        tail = {"boar": (.1, 0, 0, 0)}.get(self.mob, (0, 0, 0, 0))
        body.update(self.tail_wave(t, s["swish"], .06, tail, .10, 3 if self.mob == "boar" else 2))
        return self.pose(body, {k: self.foot(k) for k in self.legs})

    # --- golpes: tabelas de poses com as patas no chão (dy, dz, punho) ---------
    def acted(self, c):
        H, L = self.H, self.leg_len["BL"]
        if self.mob == "scorpion_fox" and "tail" in c:
            c = {**c, "tail": c["tail"] * .22}
        g = lambda k: c.get(k, 0.)
        tw = g("twist")
        body = {
            "com": (g("x") * H, g("y") * H, g("z") * H),
            "body": (g("hip") + g("pitch"), g("roll") * .4, -tw * .35 + g("wig")), "spine": (g("pitch"), g("roll") * .7, tw * .2),
            "chest": (g("sho") + g("pitch"), g("roll"), tw), "neck": (g("neck") + g("pitch") * .5, g("tilt") * .5, tw * .6 + g("look") * .5),
            "head": (g("head"), g("tilt"), tw * .3 + g("look")),
            "scapFL": (g("sfl") * L, g("blade") * H), "scapFR": (g("sfr") * L, g("blade") * H),
        }
        for i in range(4):
            body[f"tail{i + 1}"] = (g("tail") * (1 - .15 * i) + g(f"tp{i + 1}"), 0, g("tside") * (.5 + .25 * i))
        feet = {}
        for k in self.legs:
            q = k.lower()
            feet[k] = self.foot(k, g(q + "y") * L, g(q + "z") * L, g(q + "p"), g(q + "t"), g(q + "x") * L)
        return self.pose(body, feet)

    def coil(self):
        """Pose armada do bote: baixo atrás, peito colado no chão, cabeça mirando."""
        c = self.s["crouch"] / .24
        return {"z": -.15 * c, "y": .09, "hip": -.10 * c, "sho": .10 * c, "neck": .12 * c, "head": -.05,
                "blade": .035 * c, "tail": .25, "fly": -.06, "fry": .06, "bly": -.10, "bry": .02}

    def windup(self, t):
        """Bote: agacha, junta as traseiras e rebola a anca antes de soltar (gatos fazem isso)."""
        k = smooth(0, .55, t)
        c = {n: v * k for n, v in self.coil().items()}
        wig = smooth(.4, .6, t) * (1 - smooth(.92, 1, t)) * (1.4 if self.mob == "tiger" else .6)
        w = math.sin(TAU * t * 5) * wig
        c["wig"], c["x"], c["tside"] = .07 * w, .012 * w, .25 * math.sin(TAU * t * 2.5) * k
        if self.mob == "boar":   # javali: cabeça baixa e casco raspando o chão
            scrape = max(0., math.sin(TAU * t * 2.5 - .6)) * smooth(.15, .3, t)
            c.update(neck=.32 * k, head=.30 * k, fry=.05 + .28 * scrape - .16 * math.sin(TAU * t * 2.5) * k,
                     frz=.12 * max(0., math.cos(TAU * t * 2.5 - .6)) * k, frp=.7 * scrape, sho=.12 * k, z=-.06 * k)
        return self.acted(c)

    def attack(self, t):
        """Bote: estoura das traseiras, voa esticado, cai nas dianteiras e recolhe."""
        a = self.coil()
        fly = {"z": .16, "y": -.10, "pitch": -.22, "hip": .16, "sho": -.10, "neck": -.02, "head": .05, "tail": .55,
               "fly": -.62, "flz": .42, "flp": -.35, "fry": -.50, "frz": .52, "frp": -.25,
               "bly": .62, "blz": .10, "blp": 1.1, "bry": .74, "brz": .06, "brp": 1.2, "sfl": -.18, "sfr": -.18}
        land = {"z": -.10, "y": -.14, "pitch": .16, "hip": -.20, "sho": .14, "neck": .10, "head": .16, "tail": .15, "blade": .04,
                "fly": -.40, "fry": -.28, "bly": .06, "blz": .22, "blp": .9, "bry": .18, "brz": .16, "brp": .9}
        squat = {"z": -.13, "y": -.05, "hip": -.16, "sho": .08, "neck": .08, "head": .02, "tail": .1, "blade": .03,
                 "fly": -.22, "fry": -.12, "bly": -.24, "bry": -.10}
        if self.mob == "boar":  # investida de ombro: fica no chão e fisga para cima com as presas
            fly.update(z=.02, pitch=.02, neck=.30, head=.30, flz=.16, frz=.10, fly=-.42, fry=-.2, bly=.42, bry=.5)
            land.update(z=-.02, pitch=-.10, neck=-.22, head=-.42, roll=.10, blz=0, brz=0, bly=.2, bry=.32, blp=.5, brp=.6)
        return self.acted(keys(t, [(0, a), (.16, fly), (.30, fly), (.42, land), (.62, squat), (1, {})]))

    def windup_swipe(self, t):
        """Patada: senta nas traseiras, gira o peito para fora e ergue a pata direita."""
        up = {"z": -.05, "y": .06, "pitch": -.14, "hip": .02, "sho": -.08, "twist": -.34, "roll": .16, "neck": .04, "head": .10, "tilt": .10, "tail": .2,
              "tside": -.3, "fry": -.22, "frz": .72, "frp": .75, "frx": -.34, "sfr": -.06, "fly": -.05, "bly": -.08, "bry": .08}
        c = keys(t, [(0, {}), (.35, {"z": -.07, "twist": .10, "head": .05, "neck": .08}), (.85, up), (1, {**up, "twist": -.40, "frz": .78})])
        return self.acted(c)

    def attack_swipe(self, t):
        up = {"z": -.05, "y": .06, "pitch": -.14, "sho": -.08, "twist": -.40, "roll": .16, "neck": .04, "head": .10, "tilt": .10, "tail": .2,
              "tside": -.3, "fry": -.22, "frz": .78, "frp": .75, "frx": -.34, "sfr": -.06, "fly": -.05, "bly": -.08, "bry": .08}
        hit = {"z": -.05, "y": -.12, "pitch": .02, "sho": .06, "twist": .20, "roll": -.12, "neck": .10, "head": .02, "tilt": -.10, "tside": .4,
               "fry": -.62, "frz": .34, "frp": -.45, "frx": .10, "sfr": -.22, "fly": .02, "bly": .06, "bry": .20, "brp": .5}
        thru = {"z": -.10, "y": -.11, "pitch": .07, "sho": .10, "twist": .40, "roll": -.16, "neck": .14, "head": .06, "tilt": -.05, "tside": .5, "blade": .03,
                "fry": -.34, "frz": .0, "frp": .1, "frx": .34, "sfr": -.08, "fly": .08, "bly": .06, "bry": .20, "brp": .5}
        return self.acted(keys(t, [(0, up), (.12, hit), (.24, thru), (.45, {**thru, "twist": .34}), (.72, {"z": -.05, "twist": .08, "frz": .12, "frp": .5, "fry": -.1, "frx": .1}), (1, {})]))

    STING = {"z": -.09, "y": .07, "hip": .05, "sho": .10, "neck": .10, "head": -.06, "tp1": -.10, "tp2": -.26, "tp3": -.24, "tp4": -.10,
             "fly": -.12, "fry": -.02, "bly": -.08, "bry": .06}

    def windup_sting(self, t):
        """Ferrão: abaixa o corpo e puxa a cauda para trás, tremendo."""
        k = smooth(0, .75, t)
        c = {n: v * k for n, v in self.STING.items()}
        c["tp3"] += .05 * math.sin(TAU * t * 7) * smooth(.5, .8, t)
        c["tside"] = .10 * math.sin(TAU * t * 2)
        return self.acted(c)

    def attack_sting(self, t):
        hit = {"z": -.11, "y": -.12, "hip": -.16, "sho": .14, "neck": .22, "head": -.05, "tp1": .30, "tp2": .38, "tp3": .30, "tp4": -.35,
               "fly": -.30, "fry": -.12, "bly": .10, "bry": .20, "brp": .4}
        return self.acted(keys(t, [(0, self.STING), (.13, hit), (.30, {**hit, "tp2": .32, "tp4": -.28}), (.65, {"z": -.03, "tp2": -.06, "fly": -.1}), (1, {})]))

    def windup_bite(self, t):
        """Mordida (lobo, raposa) ou fisgada de presa (javali): recolhe o pescoço e baixa a cabeça."""
        b = self.mob == "boar"
        c = {"z": -.05, "y": .09, "hip": -.05, "sho": .08, "neck": .38 if b else -.16, "head": .42 if b else .26, "twist": -.16 if b else 0.,
             "tail": .3, "blade": .02, "fly": -.08, "fry": .04, "bly": -.08, "bry": .04}
        k = smooth(0, .8, t)
        c = {n: v * k for n, v in c.items()}
        c["tside"] = .2 * math.sin(TAU * t * 2)
        return self.acted(c)

    def attack_bite(self, t):
        b = self.mob == "boar"
        a = {"z": -.05, "y": .09, "hip": -.05, "sho": .08, "neck": .38 if b else -.16, "head": .42 if b else .26, "twist": -.16 if b else 0.,
             "tail": .3, "blade": .02, "fly": -.08, "fry": .04, "bly": -.08, "bry": .04}
        hit = {"z": .02 if b else -.04, "y": -.20, "hip": .05, "sho": -.10 if b else .06, "neck": -.34 if b else .20, "head": -.50 if b else -.12, "twist": .20 if b else 0.,
               "tilt": .25 if b else .12, "tail": .4, "fly": -.30, "fry": -.04, "bly": .14, "bry": .26, "blp": .3, "brp": .6}
        c = keys(t, [(0, a), (.14, hit), (.38, {**hit, "y": -.17}), (.7, {"z": -.03, "neck": .05, "fly": -.1}), (1, {})])
        shake = smooth(.12, .2, t) * (1 - smooth(.42, .6, t))   # sacode a presa
        c["look"] = c.get("look", 0.) + (.0 if b else .30) * shake * math.sin(TAU * t * 5)
        return self.acted(c)


def clips(mob):
    s = STYLE[mob]
    out = {"idle": ("idle", 5.0, True), "walk": ("walk", s["walk_T"], True), "run": ("run", s["run_T"], True),
           "windup": ("windup", .72, False), "attack": ("attack", .85, False)}
    # "sweep" é o aviso ("cue") do golpe em arco no game_data; o jogo escolhe o clipe por ele
    n = {"tiger": "swipe", "scorpion_fox": "sting"}.get(mob, "bite")
    out["windup_sweep"], out["attack_sweep"] = (f"windup_{n}", .55, False), (f"attack_{n}", .70, False)
    return out


def load(mob, original=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    painted = SRC / "painted" / f"{mob}.glb"      # pintura nova (repaint_mobs.py), se houver
    bpy.ops.import_scene.gltf(filepath=str(painted if painted.exists() and not original else SRC / f"{mob}.glb"))
    obj = max((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
    world = obj.matrix_world.copy()
    obj.parent = None
    obj.modifiers.clear()
    obj.vertex_groups.clear()
    if obj.data.shape_keys:
        obj.shape_key_clear()
    obj.matrix_world = Matrix()
    obj.data.transform(world)
    for o in list(bpy.data.objects):
        if o is not obj:
            bpy.data.objects.remove(o, do_unlink=True)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    for a in list(bpy.data.armatures):
        bpy.data.armatures.remove(a)
    obj.name = obj.data.name = mob
    if mob == "boar":   # o javali veio torto na folha: endireita o eixo do corpo
        cut = []
        for i in range(12):
            y0 = -1.0 + i * .13
            xs = [v.co.x for v in obj.data.vertices if y0 <= v.co.y < y0 + .13 and v.co.z > .45]
            cut.append((y0 + .065, (min(xs) + max(xs)) / 2))
        my, mx = sum(c[0] for c in cut) / 12, sum(c[1] for c in cut) / 12
        k = sum((a - my) * (b - mx) for a, b in cut) / sum((a - my) ** 2 for a, b in cut)
        for v in obj.data.vertices:
            v.co.x -= mx + k * (v.co.y - my)
        print("## javali endireitado", round(k, 3))
    return obj


def build(obj, bones):
    arm = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for n, (h, t, parent) in bones.items():
        b = arm.data.edit_bones.new(n)
        b.head, b.tail = h, t
        if parent:
            b.parent = arm.data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def seg(p, a, b):
    ab = b - a
    t = max(0., min(1., (p - a).dot(ab) / ab.length_squared))
    return (p - a - ab * t).length


def skin(obj, arm, rig):
    """Pesos por calor numa cópia remalhada fechada, corrigidos por região e alisados."""
    H, co = rig.H, [v.co.copy() for v in obj.data.vertices]
    proxy = obj.copy()
    proxy.data = obj.data.copy()
    bpy.context.scene.collection.objects.link(proxy)
    bpy.ops.object.select_all(action="DESELECT")
    proxy.select_set(True)
    bpy.context.view_layer.objects.active = proxy
    proxy.data.remesh_voxel_size = .016 * H
    bpy.ops.object.voxel_remesh()
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    names = [g.name for g in proxy.vertex_groups]
    pc = [v.co.copy() for v in proxy.data.vertices]
    ws = [{names[g.group]: g.weight for g in v.groups if g.weight > .002} for v in proxy.data.vertices]
    empty = sum(not w for w in ws)
    tail0 = rig.bones["tail1"][0]
    over = lambda c: rig.mob == "scorpion_fox" and c.z > .78 and c.y > -.05
    for i, c in enumerate(pc):
        w = ws[i]
        if not w:
            n = min(rig.bones, key=lambda b: seg(c, rig.bones[b][0], rig.bones[b][1]))
            w = {n: 1.}
        for n in list(w):
            side = n[-1] if n[-1] in "LR" and n[-2] in "FB" else ""
            if side and c.x * (1 if side == "L" else -1) < -.02 * H:
                del w[n]            # perna de um lado nunca puxa o outro
            elif over(c):               # cauda de escorpião por cima do dorso
                if not n.startswith("tail"):
                    del w[n]
            elif n.startswith("tail") and c.y < tail0.y - .03 * H:
                del w[n]
            elif side and n[-2] == "B" and c.y > tail0.y + .10 * H and c.z > .3 * H:
                del w[n]
        if not w and over(c):
            w = {min(("tail2", "tail3", "tail4"), key=lambda b: seg(c, rig.bones[b][0], rig.bones[b][1])): 1.}
        if not w:
            w = {min(("body", "spine", "chest"), key=lambda b: seg(c, rig.bones[b][0], rig.bones[b][1])): 1.}
        tot = sum(w.values())
        ws[i] = {n: v / tot for n, v in w.items()}
    near = [[] for _ in pc]
    for e in proxy.data.edges:
        a, b = e.vertices
        near[a].append(b)
        near[b].append(a)
    for _ in range(5):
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
    print("## pesos", rig.mob, "sem calor:", empty, "de", len(pc))


def bake(arm, clip_table, fn, loc_bones):
    """fn(nome, t) -> (giro no mundo, posição) por osso; grava cada quadro."""
    bpy.context.scene.render.fps = FPS
    rest = {b.name: b.matrix_local.copy() for b in arm.data.bones}
    parent = {b.name: b.parent.name if b.parent else None for b in arm.data.bones}
    arm.animation_data_create()
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    for name, (pose, seconds, _loop) in clip_table.items():
        action = bpy.data.actions.new(name)
        arm.animation_data.action = action
        frames = max(2, round(seconds * FPS))
        last = {}
        for f in range(frames + 1):
            D, P = fn(pose, f / frames)
            M = {n: Matrix.Translation(P[n]) @ (D[n] @ rest[n].to_3x3()).to_4x4() for n in rest}
            for pb in arm.pose.bones:
                n, p = pb.name, parent[pb.name]
                local = M[n] if p is None else (rest[p].inverted() @ rest[n]).inverted() @ (M[p].inverted() @ M[n])
                if p is None:
                    local = rest[n].inverted() @ M[n]
                q = local.to_quaternion()
                if n in last and q.dot(last[n]) < 0:
                    q.negate()
                last[n] = q
                pb.rotation_quaternion = q
                pb.keyframe_insert("rotation_quaternion", frame=f)
                if n in loc_bones:
                    pb.location = local.to_translation()
                    pb.keyframe_insert("location", frame=f)
        track = arm.animation_data.nla_tracks.new()
        track.name = name
        track.strips.new(name, 0, action).name = name
        arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.matrix_basis.identity()


def export(mob):
    bpy.ops.export_scene.gltf(filepath=str(OUT / f"{mob}.glb"), export_format="GLB", export_animation_mode="NLA_TRACKS",
        export_yup=True, export_vertex_color="ACTIVE", export_all_influences=False, export_image_format="AUTO")


def preview(arm, obj, mob, folder, clip_table, extra=()):
    """Tira de quadros de lado (e do chão andando) para comparar com os vídeos."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "FLAT"
    sc.display.shading.color_type = "TEXTURE" if obj.data.materials and any(n.type == "TEX_IMAGE" for n in obj.data.materials[0].node_tree.nodes) else "VERTEX"
    sc.render.resolution_x, sc.render.resolution_y = 400, 260
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    size = max(obj.dimensions)
    cam.data.ortho_scale = size * 1.45
    me = bpy.data.meshes.new("chao")
    me.from_pydata([(-3, -9, -.03), (3, -9, -.03), (3, 9, -.03), (-3, 9, -.03)], [], [(0, 1, 2, 3)])
    sc.collection.objects.link(bpy.data.objects.new("chao", me))
    views = {"lado": V((1, 0, .06)), "topo": V((.02, 0, 1)), "jogo": V((.75, -.55, .75))}
    for name, tr in ((t.name, t) for t in arm.animation_data.nla_tracks):
        arm.animation_data.use_nla = False
        arm.animation_data.action = tr.strips[0].action
        arm.animation_data.action_slot = tr.strips[0].action.slots[0]
        end = tr.strips[0].frame_end
        for view in (("lado", "topo") if name == "walk" else ("lado",)) + tuple(extra):
            d = views[view].normalized()
            cam.location = V((0, 0, obj.dimensions.z * .52)) + d * 20
            cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler() if view != "topo" else (0, 0, math.pi / 2)
            for i in range(8):
                u = i / (8 if clip_table[name][2] else 7)
                sc.frame_set(int(u * end), subframe=u * end % 1)
                sc.render.filepath = f"{folder}/{mob}_{name}_{view}_{i}.png"
                bpy.ops.render.render(write_still=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    folder = args[args.index("--preview") + 1] if "--preview" in args else ""
    mobs = [a for a in args if a in JOINTS] or list(JOINTS)
    for mob in mobs:
        obj = load(mob)
        rig = Rig(mob, [v.co for v in obj.data.vertices])
        arm = build(obj, rig.bones)
        skin(obj, arm, rig)
        table = clips(mob)
        bake(arm, table, lambda pose, t: getattr(rig, pose)(t), {"body", "scapFL", "scapFR"})
        export(mob)
        s = STYLE[mob]
        print("## OK", mob, "andar %.2f m/s, correr %.2f m/s" % (s["walk_stride"] / s["walk_T"], s["run_stride"] / s["run_T"]))
        if folder:
            preview(arm, obj, mob, folder, table)


if __name__ == "__main__":
    main()

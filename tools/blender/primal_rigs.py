"""Esqueleto, pesos e movimento das Feras Primais (gorila, elefante, grifo, tubarão-martelo).

Usado por primal_druid_build.py. Frente = -Y, esquerda = +X; giro X positivo = nariz para baixo.
Base real:
  gorila    quadrúpede, apoiado nos nós dos dedos em ~90% dos passos, passada longa e apoio demorado;
            só fica de pé para bater no peito e esmagar.
  elefante  traseira, dianteira do mesmo lado, outro lado, 1/4 de ciclo entre patas; nunca tira as
            quatro do chão, nem correndo (Hutchinson 2003/2006). Pernas em coluna, orelha e tromba soltas.
  grifo     ave grande: a águia-dourada bate ~2,5 vezes/s e plana quase o tempo todo; ele, bem mais pesado,
            bate ~1,3 em cruzeiro e ~1,5 pairando. Desce aberta, sobe com o punho dobrado, mão e ponta
            atrasadas; patas da frente recolhidas e as de leão esticadas para trás.
  martelo   onda lateral que cresce até a cauda, e a cabeça varre mais rápido que o corpo.
"""
import bpy, heapq, math
from mathutils import Vector as V, Matrix, Quaternion
from quadruped_rig import rot, smooth, keys, TAU


def frame(d, pole):
    z = d.normalized()
    x = (pole - z * pole.dot(z)).normalized()
    y = z.cross(x)
    return Matrix((x, y, z)).transposed()


def turn(d0, p0, d1, p1):
    """Giro que leva a direção d0 (dobra p0) para d1 (dobra p1), sem torção solta."""
    return frame(d1, p1) @ frame(d0, p0).transposed()


def mix(a, b, u):
    return a.to_quaternion().slerp(b.to_quaternion(), u).to_matrix()


def two_bone(root, target, a, c, pole):
    line = target - root
    d = max(abs(a - c) * 1.05, min(line.length, (a + c) * .997))
    n = line.normalized()
    side = (pole - n * pole.dot(n)).normalized()
    along = (a * a - c * c + d * d) / (2 * d)
    mid = root + n * along + side * math.sqrt(max(a * a - along * along, 0.))
    return mid, root + n * d


def heat(obj, arm, allow, fix=None, soft=2):
    """Pesos por calor na própria malha (fechada); `allow(osso, ponto, cor)` corta o que não pode puxar."""
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    names = [g.name for g in obj.vertex_groups]
    bones = {b.name: (b.head_local.copy(), b.tail_local.copy()) for b in arm.data.bones}
    me = obj.data
    tint = paint_of(obj)
    near = [[] for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        near[a].append(b); near[b].append(a)

    def away(p, n):
        a, b = bones[n]
        ab = b - a
        t = max(0., min(1., (p - a).dot(ab) / ab.length_squared))
        return (p - a - ab * t).length

    ws, cold = [], 0
    for v in me.vertices:
        w = {names[g.group]: g.weight for g in v.groups if g.weight > .003}
        cold += not w
        w = {n: x for n, x in w.items() if allow(n, v.co, tint[v.index])}
        if sum(w.values()) < .02:
            ok = [n for n in bones if allow(n, v.co, tint[v.index])]
            w = {min(ok, key=lambda n: away(v.co, n)): 1.}
        ws.append(norm(w))
    for _ in range(soft):
        ws = [blend([(w, .5)] + [(ws[j], .5 / len(near[i])) for j in near[i]]) for i, w in enumerate(ws)]
        ws = [norm({n: x for n, x in w.items() if allow(n, me.vertices[i].co, tint[i])} or w) for i, w in enumerate(ws)]
    if fix:
        ws = [fix(me.vertices[i].co, tint[i], w) or w for i, w in enumerate(ws)]
        ws = [blend([(w, .7)] + [(ws[j], .3 / len(near[i])) for j in near[i]]) for i, w in enumerate(ws)]
    ws = [norm(dict(sorted(w.items(), key=lambda kv: -kv[1])[:4])) for w in ws]
    print("## pesos", obj.name, "sem calor", cold, "de", len(ws))
    return ws


def norm(w):
    t = sum(w.values())
    return {n: x / t for n, x in w.items()}


def blend(parts):
    out = {}
    for w, k in parts:
        for n, x in w.items():
            out[n] = out.get(n, 0.) + x * k
    return out


def store(obj, arm, ws):
    obj.vertex_groups.clear()
    g = {b.name: obj.vertex_groups.new(name=b.name) for b in arm.data.bones}
    for i, w in enumerate(ws):
        for n, x in w.items():
            if x > 1e-4:
                g[n].add([i], x, "REPLACE")


def paint_of(obj):
    """Cor da pintura em cada vértice (para separar pedra, corda e cristal da pele)."""
    me = obj.data
    im = obj.get("_paint") and bpy.data.images.load(obj["_paint"], check_existing=True)
    if not im:
        return [(0., 0., 0.)] * len(me.vertices)
    w, h = im.size
    px = im.pixels[:]
    uv = me.uv_layers.active.data
    out = [(0., 0., 0.)] * len(me.vertices)
    for l in me.loops:
        u, v = uv[l.index].uv
        k = (min(h - 1, int(v % 1 * h)) * w + min(w - 1, int(u % 1 * w))) * 4
        out[l.vertex_index] = px[k:k + 3]
    return out


def key(c):
    return round(c.x, 5), round(c.y, 5), round(c.z, 5)


def split_mesh(obj, source, sink, rings):
    """Corte mínimo (fluxo máximo) entre dois conjuntos de vértices; o peso é o comprimento da aresta."""
    me = obj.data
    co = [v.co for v in me.vertices]
    cap = [{} for _ in co]
    for e in me.edges:
        a, b = e.vertices
        w = max(1, int(1000 * (co[a] - co[b]).length))
        cap[a][b] = cap[a].get(b, 0) + w
        cap[b][a] = cap[b].get(a, 0) + w
    whole = [set(d) for d in cap]
    S, T = [i for i, c in enumerate(co) if source(c)], {i for i, c in enumerate(co) if sink(c)}
    while True:
        back, line, end = {i: -1 for i in S}, list(S), None
        for i in line:
            if i in T:
                end = i
                break
            for j, w in cap[i].items():
                if w > 0 and j not in back:
                    back[j] = i
                    line.append(j)
        if end is None:
            break
        path = []
        while back[end] >= 0:
            path.append((back[end], end)); end = back[end]
        push = min(cap[a][b] for a, b in path)
        for a, b in path:
            cap[a][b] -= push; cap[b][a] += push
    out = [1 if i in back else -1 for i in range(len(co))]
    edge = {i for i in range(len(co)) if any(out[j] != out[i] for j in whole[i])}
    print("## corte", len(edge), "vertices; x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f" % tuple(f(abs(co[i].x) if k == 0 else co[i][k] for i in edge) for k in range(3) for f in (min, max)))
    for _ in range(rings):
        edge |= {j for i in edge for j in whole[i]}
    return {key(c): 0 if i in edge else out[i] for i, c in enumerate(co)}


class Beast:
    """bones: nome -> (início, fim, pai), na ordem pai antes de filho."""
    soft = 2
    fix = None

    def at(self, n, D, P):
        p = self.bones[n][2]
        return P[p] + D[p] @ (self.bones[n][0] - self.bones[p][0])

    def follow(self, D, P, names, turns):
        """Pendura uma corrente: cada osso gira em relação ao pai."""
        for n in names:
            D[n] = D[self.bones[n][2]] @ rot(*turns.get(n, (0, 0, 0)))
            P[n] = self.at(n, D, P)

    def limb(self, D, P, up, lo, end, tip, Dend, pole, rest_pole):
        """IK: `tip` é onde a ponta do osso `end` encosta, com o giro Dend no mundo."""
        b = self.bones
        P[up] = self.at(up, D, P)
        hinge = tip - Dend @ (b[end][1] - b[end][0])
        r1, r2 = b[lo][0] - b[up][0], b[end][0] - b[lo][0]
        mid, wrist = two_bone(P[up], hinge, r1.length, r2.length, pole)
        D[up] = turn(r1, rest_pole, mid - P[up], pole)
        D[lo] = turn(r2, rest_pole, wrist - mid, pole)
        P[lo], P[end], D[end] = mid, wrist, Dend

    @staticmethod
    def step(p, duty, reach, lift):
        """Fase 0 = encostou. Devolve (y, z, u de apoio ou -1, s do balanço ou -1)."""
        p %= 1.
        if p < duty:
            return reach * (p / duty - .5), 0., p / duty, -1.
        s = (p - duty) / (1 - duty)
        m = reach / duty * (1 - duty) * .5         # sai e chega na velocidade do chão
        h = 2*s**3 - 3*s*s + 1, s**3 - 2*s*s + s, -2*s**3 + 3*s*s, s**3 - s*s
        return (h[0] - h[2]) * reach / 2 + (h[1] + h[3]) * m, lift * math.sin(math.pi * s ** .85) ** 1.2, -1., s


# ==============================================================================
class Gorilla(Beast):
    """O modelo veio de pé, com corpo de homem: os braços crescem, as pernas encolhem e ele anda
    de quatro sobre os nós dos dedos."""
    K = 1.08
    STRETCH = {"shdL": (1.05, 1.08), "armL": (1.15, 1.12), "foreL": (1.32, 1.16), "handL": (1.18, 1.22), "fingL": (1.05, 1.22),
               "upL": (.92, 1.04), "loL": (.86, 1.04), "footL": (1.0, 1.05), "chest": (1.0, 1.08), "spine": (1.0, 1.03)}

    def __init__(self, co):
        b = self.bones = {
            "body": (V((0, .10, .85)), V((0, .08, 1.08)), None), "spine": (V((0, .08, 1.08)), V((0, .08, 1.32)), "body"),
            "chest": (V((0, .08, 1.32)), V((0, .08, 1.60)), "spine"), "neck": (V((0, .06, 1.62)), V((0, .02, 1.78)), "chest"),
            "head": (V((0, .02, 1.78)), V((0, -.05, 2.10)), "neck")}
        for s, x in (("L", 1), ("R", -1)):
            p = lambda a, y, z: V((a * x, y, z))
            b["shd" + s] = (p(.16, .08, 1.56), p(.40, .08, 1.56), "chest")
            b["arm" + s] = (p(.42, .08, 1.54), p(.58, .08, 1.12), "shd" + s)
            b["fore" + s] = (p(.58, .08, 1.12), p(.68, -.05, .79), "arm" + s)
            b["hand" + s] = (p(.68, -.05, .79), p(.70, -.11, .645), "fore" + s)
            b["fing" + s] = (p(.70, -.11, .645), p(.64, -.12, .525), "hand" + s)
            b["up" + s] = (p(.24, .08, .80), p(.30, -.01, .45), "body")
            b["lo" + s] = (p(.30, -.01, .45), p(.33, .10, .13), "up" + s)
            b["foot" + s] = (p(.33, .10, .13), p(.33, -.14, .02), "lo" + s)

    def allow(self, n, c, tint):
        x, z = abs(c.x), c.z
        side = n[-1] if n[-1] in "LR" else ""
        if side and c.x * (1 if side == "L" else -1) < -.03:
            return False
        kind = n[:-1] if side else n
        lim = .46 if z < .80 else .38          # o antebraço passa rente ao quadril
        if .48 < z < 1.10:
            if x > lim:
                return kind in ("fore", "hand", "fing", "arm")
            if kind in ("fore", "hand", "fing", "arm"):
                return False
        if kind in ("hand", "fing", "fore"):
            return x > .40 and z > .46
        if kind == "arm":
            return x > .26 and z > .95
        if kind in ("up", "lo", "foot"):
            return z < 1.0 and x > .03 and x < (.5 if z > .46 else .7)
        if kind in ("head", "neck"):
            return x < .27 and z > 1.5
        return True

    def fix(self, c, tint, w):
        """Pedra no ombro e cristal no peito são rígidos: não esticam com o braço."""
        x = abs(c.x)
        s = "L" if c.x > 0 else "R"
        if c.z > 1.36 and x > .20 and tint[0] - tint[2] > .015:
            return {"shd" + s: 1.}
        if x < .10 and c.y < -.22 and 1.28 < c.z < 1.56:
            return {"chest": 1.}
        return None

    def reshape(self, obj, ws):
        """Muda a proporção osso por osso e devolve o repouso novo (os pesos valem igual)."""
        S, N = {}, {}
        for n, (h, t, p) in self.bones.items():
            ax, side = self.STRETCH.get(n[:-1] + "L" if n[-1] in "LR" else n, (1., 1.))
            a = (t - h).normalized()
            S[n] = Matrix([[(ax - side) * a[i] * a[j] + (side if i == j else 0.) for j in range(3)] for i in range(3)])
            N[n] = h.copy() if p is None else N[p] + S[p] @ (h - self.bones[p][0])
        old = {n: b[0] for n, b in self.bones.items()}
        for i, v in enumerate(obj.data.vertices):
            c = v.co.copy()
            v.co = sum(((N[n] + S[n] @ (c - old[n])) * x for n, x in ws[i].items()), V())
        low = min(v.co.z for v in obj.data.vertices)
        for v in obj.data.vertices:
            v.co = (v.co - V((0, 0, low))) * self.K
        self.bones = {n: ((N[n] - V((0, 0, low))) * self.K, (N[n] + S[n] @ (t - h) - V((0, 0, low))) * self.K, p)
                      for n, (h, t, p) in self.bones.items()}

    # quadrúpede parado; tudo em metros de repouso (vezes K)
    BASE = dict(x=0., y=.0, z=.66, pb=.62, ps=.88, pc=1.02, pn=.52, ph=.10, yb=0., yc=0., roll=0., look=0., tilt=0.,
                LX=.40, LY=-.66, LZ=.055, LP=0., LA=0., LC=1.25, LT=1.25, RX=.40, RY=-.66, RZ=.055, RP=0., RA=0., RC=1.25, RT=1.25,
                lY=.02, lZ=0., lP=0., lX=.30, rY=.02, rZ=0., rP=0., rX=.30, ex=.55, ey=.80, ez=0.)

    def pose(self, c):
        c = {**self.BASE, **c}
        K, D, P = self.K, {}, {}
        b = self.bones
        yb, yc, r = c["yb"], c["yc"], c["roll"]
        D["body"] = rot(0, r, yb) @ rot(c["pb"])
        P["body"] = V((c["x"], c["y"] + .10, c["z"] + .03)) * K
        for n, pt, yw, rl in (("spine", "ps", (yb + yc) / 2, r * .5), ("chest", "pc", yc, 0.),
                          ("neck", "pn", (yc + c["look"]) / 2, c["tilt"] * .4), ("head", "ph", c["look"], c["tilt"])):
            D[n] = rot(0, rl, yw) @ rot(c[pt])
            P[n] = self.at(n, D, P)
        for s, x in (("L", 1), ("R", -1)):
            g = lambda k: c[s + k]
            tip = V((g("X") * x, g("Y"), g("Z"))) * K
            pole = V((c["ex"] * x, c["ey"], c["ez"]))
            rest = V((.25 * x, 1., 0))
            # ombro acompanha o braço em parte: a pedra desliza sem cravar no peito
            arm0 = b["fore" + s][0] - b["arm" + s][0]
            S0 = D["chest"]
            root = P["chest"] + S0 @ (b["arm" + s][0] - b["chest"][0])
            aim = S0.transposed() @ (tip - root).normalized()
            q = arm0.normalized().rotation_difference(aim)
            D["shd" + s] = S0 @ Quaternion().slerp(q, .30).to_matrix()
            P["shd" + s] = self.at("shd" + s, D, P)
            world = rot(0, 0, -g("T") * x) @ rot(g("P"))
            Dh = world
            hv = b["hand" + s][1] - b["hand" + s][0]
            straight = turn(hv, V((-x, 0, 0)), V((0, 0, -1)), V((-x, 0, 0)))     # mão a prumo sobre os nós
            Dh = rot(g("P")) @ rot(0, 0, -g("T") * x) @ straight
            ground = Dh
            for _ in range(3):
                self.limb(D, P, "arm" + s, "fore" + s, "hand" + s, tip, Dh, pole, rest)
                Dh = mix(ground, D["fore" + s] @ rot(0, 0, -.5 * x), g("A"))
            self.limb(D, P, "arm" + s, "fore" + s, "hand" + s, tip, Dh, pole, rest)
            D["fing" + s] = Dh @ rot(0, g("C") * x, 0)
            P["fing" + s] = self.at("fing" + s, D, P)
            k = s.lower()
            sole = b["foot" + s][1]
            foot = V((c[k + "X"] * x, c[k + "Y"] - .14, sole.z / K + c[k + "Z"])) * K
            self.limb(D, P, "up" + s, "lo" + s, "foot" + s, foot, rot(0, 0, .22 * x) @ rot(c[k + "P"]), V((.45 * x, -1, 0)), V((.2 * x, -1, 0)))
        return D, P

    def steps(self, t, ph, duty, stride, lift, base):
        """Quatro apoios. Mão cai sobre os nós, pé cai de planta e sai pela ponta."""
        c, fw = {}, {}
        for k in ("L", "R"):
            y, z, u, s = self.step(t - ph["F" + k], duty[0], stride * duty[0], lift[0])
            c[k + "Y"], c[k + "Z"] = base[0] + y, .055 + z
            c[k + "P"] = .32 * (u - .5) if u >= 0 else .16 + .75 * math.sin(math.pi * s ** .7) - .32 * smooth(.6, 1, s)
            c[k + "C"] = 1.25 - (.35 * math.sin(math.pi * s) if s >= 0 else 0)
            fw["F" + k] = -y / (stride * duty[0])
            q = k.lower()
            y, z, u, s = self.step(t - ph["B" + k], duty[1], stride * duty[1], lift[1])
            off = .62 * smooth(.62, 1, u) if u >= 0 else .62 * (1 - smooth(0, .45, s)) - .18 * smooth(.55, 1, s) + 0.
            c[q + "Y"], c[q + "Z"] = base[1] + y, z
            c[q + "P"] = off if u < 0 or u > .2 else -.18 * (1 - u / .2)
            fw["B" + k] = -y / (stride * duty[1])
        return c, fw

    WALK, RUN = (1.10, 1.00), (2.55, .54)     # metros por ciclo (vezes K), segundos

    def walk(self, t):
        c, f = self.steps(t, {"BL": 0., "FR": .36, "BR": .5, "FL": .86}, (.64, .64), self.WALK[0], (.13, .10), (-.62, -.02))
        w, v = math.sin(TAU * (t - .07)), math.cos(2 * TAU * (t - .12))
        hip, sho = (f["BL"] - f["BR"]) / 2, (f["FL"] - f["FR"]) / 2
        c.update(x=.045 * w, z=.645 - .016 * v, yb=-.26 * hip, yc=-.26 * sho, roll=.07 * math.sin(TAU * (t - .2)),
                 pb=.62 + .02 * v, ps=.88, pc=1.02 - .025 * v, pn=.54 + .03 * v, ph=.12 - .03 * v, look=-.05 * sho, tilt=.03 * w)
        return self.pose(c)

    def run(self, t):
        """Carga: as duas mãos batem quase juntas, o tronco passa por cima e os pés entram entre elas."""
        c, f = self.steps(t, {"FL": 0., "FR": .11, "BL": .47, "BR": .57}, (.32, .30), self.RUN[0], (.26, .20), (-.74, -.10))
        a = math.cos(TAU * (t - .12))          # 1 = mãos no apoio, tronco deitado
        e = math.cos(TAU * (t - .95))          # 1 = esticado, mãos à frente
        c.update(y=-.03 + .05 * a, z=.70 + .05 * a - .03 * math.cos(2 * TAU * (t - .15)), pb=.86 + .26 * a - .10 * e, ps=1.02 + .16 * a, pc=1.10 + .10 * a + .04 * e,
                 pn=.62 + .05 * a, ph=.16 + .04 * a, yb=.10 * math.sin(TAU * (t - .1)), yc=.14 * math.sin(TAU * (t - .05)), lX=.36, rX=.36, LX=.36, RX=.36)
        return self.pose(c)

    def idle(self, t):
        """Respira fundo, passa o peso entre os braços e olha para os lados."""
        w, r = math.sin(TAU * t), math.sin(2 * TAU * t)
        look = .42 * (smooth(.14, .24, t) - smooth(.40, .50, t)) - .36 * (smooth(.60, .70, t) - smooth(.86, .96, t))
        return self.pose(dict(x=.030 * w, z=.655 + .007 * r, pb=.60, ps=.86 - .015 * r, pc=1.0 - .035 * r, pn=.50 - .02 * r, ph=.08 + .02 * r,
                              yc=.05 * w + look * .10, look=look, tilt=-.10 * look, LY=-.70, RY=-.60, lY=.07, rY=-.05))

    def swim(self, t):
        w = math.sin(TAU * t)
        c = dict(z=.52 + .02 * math.sin(2 * TAU * t), pb=1.00, ps=1.05, pc=1.05, pn=.35, ph=.0, yc=.16 * w, yb=-.08 * w, roll=.05 * w)
        for k, a in (("L", TAU * t), ("R", TAU * t + math.pi)):
            c.update({k + "Y": -.95 - .32 * math.cos(a), k + "Z": .62 + .26 * math.sin(a), k + "X": .44, k + "A": 1., k + "C": .2})
            q = k.lower()
            c.update({q + "Y": .62 + .16 * math.cos(a), q + "Z": .22 + .12 * math.sin(a), q + "P": 1.1})
        return self.pose(c)

    # --- golpes ---
    def play(self, t, table):
        return self.pose(keys(t, [(u, {**self.BASE, **d}) for u, d in table]))

    @staticmethod
    def swap(d):
        """Espelha uma pose."""
        o = {}
        for k, v in d.items():
            n = {"L": "R", "R": "L", "l": "r", "r": "l"}.get(k[0], k[0]) + k[1:] if len(k) == 2 and k[0] in "LRlr" and k[1] in "XYZPACT" else k
            o[n] = -v if k in ("x", "yb", "yc", "roll", "look", "tilt") else v
        return o

    def hook(self, t, right):
        """Marretada de lado: apoia num braço, gira o tronco e o outro vem de trás, por cima."""
        arm = dict(z=.70, y=.08, pb=.35, ps=.48, pc=.55, pn=.25, ph=.05, yb=-.18, yc=-.62, look=.12, x=.05,
                   RX=.95, RY=.10, RZ=1.35, RA=1., RC=1.35, LX=.42, LY=-.52, rY=.22, lY=-.10)
        hit = dict(z=.60, y=-.16, pb=.62, ps=.82, pc=.92, pn=.45, ph=.06, yb=.16, yc=.45, look=-.05, x=.02,
                   RX=.05, RY=-1.16, RZ=.62, RA=1., RC=1.4, LX=.46, LY=-.58, rY=.26, rP=.5, lY=-.18)
        thru = dict(hit, RX=-.36, RY=-.98, RZ=.42, yc=.66, z=.58)
        tb = [(0, {}), (.30, arm), (.45, hit), (.60, thru), (.80, dict(z=.64, RY=-.60, RZ=.24, RA=.4, yc=.15)), (1, {})]
        return self.play(t, tb if right else [(u, self.swap(d)) for u, d in tb])

    def claw_r(self, t): return self.hook(t, True)
    def claw_l(self, t): return self.hook(t, False)

    UP = dict(z=.755, y=.02, pb=.02, ps=.02, pc=.00, pn=.04, ph=.02, lX=.36, rX=.36, lY=-.02, rY=-.02)
    HIGH = dict(UP, pc=-.16, ps=-.08, ph=-.10, LX=.24, RX=.24, LY=-.10, RY=-.10, LZ=2.35, RZ=2.35, LA=1., RA=1., LC=1.4, RC=1.4, ex=.9, ey=-.25)
    DOWN = dict(z=.55, y=-.10, pb=.85, ps=1.08, pc=1.22, pn=.75, ph=.18, LX=.22, RX=.22, LY=-1.0, RY=-1.0, LZ=.07, RZ=.07, LC=1.4, RC=1.4, lY=.06, rY=.06, lX=.38, rX=.38, lP=.15, rP=.15)

    def slam(self, t):
        """Fica de pé, ergue os dois punhos e desaba com o corpo todo."""
        return self.play(t, [(0, {}), (.12, dict(z=.58, pb=.7)), (.33, self.HIGH), (.40, dict(self.HIGH, pc=-.24, LZ=2.38, RZ=2.38)),
                             (.50, self.DOWN), (.64, dict(self.DOWN, z=.53)), (1, {})])

    def pounce(self, t):
        """Agacha, salta com os braços abertos e cai de punhos."""
        coil = dict(z=.48, y=.10, pb=.80, ps=.98, pc=1.08, LY=-.55, RY=-.55, lY=.08, rY=.08)
        air = dict(self.HIGH, z=1.10, y=-.05, pb=.30, ps=.32, pc=.25, ph=.05, LX=.55, RX=.55, LY=-.55, RY=-.55, LZ=2.30, RZ=2.30,
                   lZ=.42, rZ=.50, lY=.26, rY=.10, lP=.9, rP=.7)
        return self.play(t, [(0, {}), (.16, coil), (.36, air), (.42, air), (.53, self.DOWN), (.70, dict(self.DOWN, z=.54)), (1, {})])

    def roar(self, t):
        """De pé, peito estufado, mãos em concha batendo alternadas, cabeça para o alto."""
        up = dict(self.UP, pc=-.14, ps=-.06, pn=-.12, ph=-.30, ex=1., ey=.25, ez=-.35, LA=.85, RA=.85, LC=.35, RC=.35, LT=.2, RT=.2,
                  LX=.42, RX=.42, LY=-.50, RY=-.50, LZ=1.42, RZ=1.42)
        c = keys(t, [(u, {**self.BASE, **d}) for u, d in [(0, {}), (.10, dict(z=.60)), (.26, up), (.78, up), (1, {})]])
        on = smooth(.22, .30, t) * (1 - smooth(.72, .80, t))
        beat = math.sin(TAU * 6.5 * t)
        for k, s in (("L", 1), ("R", -1)):
            hit = max(0., s * beat) ** .6
            c[k + "Y"] += on * (.20 * hit - .06)
            c[k + "X"] += on * (-.26 * hit + .06)
        c["yc"] += .05 * beat * on
        c["tilt"] += .05 * math.sin(TAU * 13 * t) * on
        return self.pose(c)

    def frenzy(self, t):
        """Três socos no chão, um punho de cada vez, sem parar entre eles."""
        def blow(k):
            o = "L" if k == "R" else "R"
            q = 1 if k == "R" else -1
            up = dict(z=.70, pb=.30, ps=.42, pc=.48, pn=.25, ph=.05, yc=-.38 * q, lX=.36, rX=.36)
            up.update({k + "X": .50, k + "Y": -.30, k + "Z": 1.95, k + "A": 1., k + "C": 1.4, o + "Y": -.80, o + "X": .30})
            dn = dict(z=.58, y=-.08, pb=.72, ps=.95, pc=1.08, pn=.6, ph=.12, yc=.26 * q, lX=.36, rX=.36)
            dn.update({k + "X": .22, k + "Y": -1.02, k + "Z": .07, k + "C": 1.4, o + "Y": -.70, o + "X": .36})
            return up, dn
        r, l = blow("R"), blow("L")
        return self.play(t, [(0, {}), (.12, r[0]), (.26, r[1]), (.42, l[0]), (.55, l[1]), (.69, r[0]), (.82, r[1]), (1, {})])

    def clips(self):
        return {"idle": ("idle", 4.6, True), "walk": ("walk", self.WALK[1], True), "run": ("run", self.RUN[1], True), "swim": ("swim", 1.0, True),
                "claw_r": ("claw_r", .72, False), "claw_l": ("claw_l", .72, False), "slam": ("slam", 1.0, False), "roar": ("roar", 1.4, False),
                "pounce": ("pounce", .95, False), "frenzy": ("frenzy", 1.25, False)}


# ==============================================================================
class Elephant(Beast):
    K = 1.
    WALK, RUN = (1.55, 1.45), (2.35, .62)
    LEGS = {"FL": (1, "chest"), "FR": (-1, "chest"), "BL": (1, "body"), "BR": (-1, "body")}

    def __init__(self, co):
        p = lambda x, y, z: V((x, y, z))
        b = self.bones = {"body": (p(0, .88, 1.15), p(0, .40, 1.20), None), "spine": (p(0, .40, 1.20), p(0, .02, 1.25), "body"),
            "chest": (p(0, .02, 1.25), p(0, -.28, 1.35), "spine"), "head": (p(0, -.30, 1.42), p(0, -.80, 1.45), "chest")}
        tk = [(-.88, 1.30), (-.96, 1.02), (-.97, .74), (-.93, .47), (-.80, .24), (-.55, .27)]
        for i in range(5):
            b[f"tk{i + 1}"] = (p(0, *tk[i]), p(0, *tk[i + 1]), "head" if i == 0 else f"tk{i}")
        tl = [(1.20, 1.22), (1.25, .86), (1.28, .45)]
        for i in range(2):
            b[f"tail{i + 1}"] = (p(0, *tl[i]), p(0, *tl[i + 1]), "body" if i == 0 else "tail1")
        for s, x in (("L", 1), ("R", -1)):
            b["ear" + s] = (p(.34 * x, -.34, 1.60), p(.68 * x, -.06, 1.55), "head")
        for k, (x, par) in self.LEGS.items():
            q = [(.27, .02, 1.05), (.28, .09, .62), (.28, .02, .22), (.28, -.03, 0.)] if k[0] == "F" else [(.27, .92, 1.05), (.27, .83, .62), (.28, .96, .22), (.28, .92, 0.)]
            q = [p(a * x, y, z) for a, y, z in q]
            for i, n in enumerate(("up", "lo", "foot")):
                b[n + k] = (q[i], q[i + 1], par if i == 0 else ("up", "lo")[i - 1] + k)

    def allow(self, n, c, tint):
        x, y, z = abs(c.x), c.y, c.z
        side = n[-1] if n[-1] in "LR" else ""
        if side and c.x * (1 if side == "L" else -1) < -.01:
            return False
        if y < -.50 and z < 1.24:
            if x > (.195 if z > .95 else .165):                       # presa e cipó da presa: vão com a cabeça
                return n == "head"
            return n == "head" or n[:2] == "tk"
        if n[:2] == "tk":
            return y < -.42 and z < 1.45 and x < .24
        if n[:4] == "tail":
            return x < .13 and y > 1.10
        if n[:3] == "ear":
            return x > .31 and y < .03 and z > 1.05 and tint[2] > tint[0]
        if n[:2] in ("up", "lo", "fo"):
            if (x < .085 and z > .42) or (n[:2] != "up" and z > .95): return False
            return z < 1.30 and ((y < .48) if n[-2] == "F" else (y > .42))
        if n == "head":
            return y < .06
        if n == "chest":
            return y < .5
        return True

    def fix(self, c, tint, w):
        """Sela e cipós: uma peça só, sem amassar."""
        if c.z > .55 and .10 < c.y < .95 and tint[0] - tint[2] > .05 and tint[0] >= tint[1]:
            return {"spine": 1.}
        return None

    def pose(self, c, feet=None):
        g = lambda k: c.get(k, 0.)
        D, P = {}, {}
        D["body"] = rot(0, g("roll"), g("yaw") * -.5) @ rot(g("pitch"))
        P["body"] = self.bones["body"][0] + V((g("x"), g("y"), g("z")))
        self.follow(D, P, ("spine", "chest"), {"spine": (g("sp"), -g("roll") * .5, g("yaw") * .5), "chest": (g("ch"), -g("roll") * .4, g("yaw") * .5)})
        D["head"] = rot(0, g("tilt"), g("look")) @ rot(g("head") + g("pitch") * .35)
        P["head"] = self.at("head", D, P)
        wave = lambda i, lag, f: math.sin(TAU * (g("t") * f - lag * i))
        self.follow(D, P, [f"tk{i}" for i in range(1, 6)], {f"tk{i}": (g(f"t{i}") + g("trunk") * (.10 + .05 * i) * wave(i, .10, g("tf") or 1.), 0,
                    g("sway") * (.10 + .04 * i) * wave(i, .09, g("sf") or 1.) + g("side") * .2) for i in range(1, 6)})
        self.follow(D, P, ("tail1", "tail2"), {"tail1": (g("tail"), .20 * g("swish") * wave(0, .1, 2), 0), "tail2": (g("tail") * .4, .30 * g("swish") * wave(1, .12, 2), 0)})
        for s, x in (("L", 1), ("R", -1)):
            D["ear" + s] = D["head"] @ rot(0, 0, -g("ear") * x)
            P["ear" + s] = self.at("ear" + s, D, P)
        for k, (x, par) in self.LEGS.items():
            sole = self.bones["foot" + k][1]
            dy, dz, pt, hold = (feet or {}).get(k, (0., 0., 0., 0.))
            tip = sole + V((0, dy, dz))
            if hold:
                tip = tip.lerp(P[par] + D[par] @ (tip - self.bones[par][0]), hold)
                pt += hold * g("pitch")
            back = V((0, 1 if k[0] == "F" else -1, 0))
            self.limb(D, P, "up" + k, "lo" + k, "foot" + k, tip, rot(pt), back, back)
        return D, P

    def gait(self, t, ph, duty, stride, lift):
        """Coluna: a perna de apoio fica esticada; no balanço o punho/joelho dobra e a sola some para trás."""
        feet, f = {}, {}
        for k in self.LEGS:
            d = duty[0 if k[0] == "F" else 1]
            y, z, u, s = self.step(t - ph[k], d, stride * d, lift[0 if k[0] == "F" else 1])
            if u >= 0:
                pt = .34 * smooth(.72, 1., u) - .06 * (1 - smooth(0, .15, u))
            else:
                pt = (.34 * (1 - smooth(0, .5, s)) + (.75 if k[0] == "F" else .5) * math.sin(math.pi * s ** .75)) * (1 - smooth(.75, 1, s)) - .06 * smooth(.8, 1, s)
            z = max(z, .20 * math.sin(max(0., pt)) * .55)
            feet[k] = (y, z, pt, 0.)
            f[k] = -y / (stride * d)
        return feet, f

    def walk(self, t):
        feet, f = self.gait(t, {"BL": 0., "FL": .21, "BR": .5, "FR": .71}, (.70, .68), self.WALK[0], (.13, .10))
        w, v = math.sin(TAU * (t - .10)), math.cos(2 * TAU * (t - .16))
        return self.pose({"t": t, "x": .035 * w, "z": -.035 - .010 * v, "roll": .030 * w, "yaw": .05 * (f["BL"] - f["BR"]), "pitch": .008 * v, "head": .06 + .035 * v, "look": -.03 * w,
                          "tilt": .02 * w, "ear": .10 + .16 * math.sin(TAU * (t - .2)), "trunk": .35, "tf": 2., "sway": 1.1, "sf": 1., "swish": 1., "t3": .05}, feet)

    def run(self, t):
        """Rápido sem voo: mesmas batidas, uma a cada 1/4, cabeça erguida e quadril quicando."""
        feet, f = self.gait(t, {"BL": 0., "FL": .25, "BR": .5, "FR": .75}, (.50, .44), self.RUN[0], (.20, .17))
        w, v = math.sin(TAU * (t - .10)), math.cos(2 * TAU * (t - .22))
        return self.pose({"t": t, "x": .02 * w, "z": -.085 - .025 * v, "roll": .035 * w, "yaw": .06 * (f["BL"] - f["BR"]), "pitch": .02 * v + .015, "head": -.10 + .05 * v, "ear": -.45 + .10 * v,
                          "t1": -.12, "t2": -.16, "t3": -.10, "trunk": .5, "tf": 2., "sway": .8, "sf": 1., "swish": .6, "tail": .55}, feet)

    def swim(self, t):
        """Anda no fundo com a tromba de respiro para cima."""
        feet, _ = self.gait(t, {"BL": 0., "FL": .25, "BR": .5, "FR": .75}, (.5, .5), 1.2, (.22, .20))
        w = math.sin(TAU * t)
        return self.pose({"t": t, "z": -.06 + .02 * math.sin(2 * TAU * t), "roll": .03 * w, "head": -.28, "ear": .1, "t1": -.55, "t2": -.75, "t3": -.55, "t4": -.2, "t5": .3, "sway": .5, "tail": .3}, feet)

    def idle(self, t):
        w = math.sin(TAU * t)
        flap = .5 - .5 * math.cos(TAU * 3 * t)
        look = .16 * (smooth(.15, .28, t) - smooth(.42, .55, t)) - .14 * (smooth(.62, .74, t) - smooth(.86, .97, t))
        curl = smooth(.30, .42, t) * (1 - smooth(.56, .70, t))
        return self.pose({"t": t, "x": .035 * w, "z": -.02 + .006 * math.sin(2 * TAU * t), "roll": .018 * w, "head": .04 + .025 * w, "look": look, "ear": .05 + .34 * flap,
                          "sway": 1.3, "sf": 1., "trunk": .4, "tf": 1., "t3": -.18 * curl, "t4": .35 * curl, "t5": .55 * curl, "swish": 1.2})

    def play(self, t, table):
        """Quadros com patas: chaves '<pata>y/z/p/h' (avanço, altura, giro, presa ao peito)."""
        c = keys(t, table)
        return self.pose({"t": t, **c}, {k: tuple(c.get(k + q, 0.) for q in "yzph") for k in self.LEGS})

    def gore(self, t, s):
        """Presada: recua o peso, baixa a cabeça de lado e fisga para cima com o passo à frente."""
        a, b = ("FL", "FR") if s > 0 else ("FR", "FL")
        arm = {"y": .14, "z": -.07, "pitch": .05, "head": .34, "look": -.26 * s, "tilt": -.16 * s, "ear": -.25, "t2": .20, "t3": .25, a + "y": -.05, a + "z": .10, a + "p": .5}
        hit = {"y": -.24, "z": -.06, "pitch": -.05, "head": -.36, "look": .30 * s, "tilt": .22 * s, "ear": -.55, "t1": -.25, "t2": -.35, "t3": -.2, a + "y": -.42, b + "y": .10, "BLp": .2, "BRp": .2, "BLz": .02, "BRz": .02}
        return self.play(t, [(0, {}), (.28, arm), (.45, hit), (.62, {**hit, "head": -.28}), (1, {})])

    def claw_r(self, t): return self.gore(t, 1)
    def claw_l(self, t): return self.gore(t, -1)

    def slam(self, t):
        """Empina nas traseiras e desaba com as duas mãos."""
        up = {"pitch": -.52, "z": .02, "y": .14, "sp": -.05, "head": .02, "ear": -.55, "t1": -.5, "t2": -.6, "t3": -.45, "t4": -.2, "tail": .4,
              "FLh": 1., "FRh": 1., "FLy": -.22, "FRy": -.10, "FLz": .30, "FRz": .20, "FLp": .5, "FRp": .4}
        down = {"pitch": .07, "z": -.14, "y": -.10, "head": .22, "ear": .30, "t1": .1, "t2": .1, "FLy": -.18, "FRy": -.18, "tail": .2}
        return self.play(t, [(0, {}), (.10, {"z": -.10, "pitch": .05, "head": .15}), (.34, up), (.40, {**up, "pitch": -.55}), (.50, down), (.64, {**down, "z": -.12}), (1, {})])

    def roar(self, t):
        """Barrido: cabeça alta, tromba em S para o céu, orelhas abertas."""
        k = smooth(.28, .34, t) * (1 - smooth(.74, .84, t))
        up = {"pitch": -.07, "z": -.02, "head": -.34, "ear": -.70, "t1": -.70, "t2": -.80, "t3": -.62, "t4": -.30, "t5": .15, "tail": .5, "FLy": -.12}
        c = keys(t, [(0, {}), (.14, {"z": -.07, "head": .20, "t2": .2}), (.32, up), (.76, up), (1, {})])
        c["tilt"] = .03 * k * math.sin(TAU * 11 * t)
        c["t4"] = c.get("t4", 0.) + .10 * k * math.sin(TAU * 7 * t)
        return self.pose({"t": t, **c}, {"FL": (c.get("FLy", 0.), 0., 0., 0.)})

    def pounce(self, t):
        """Investida: cabeça baixa e ombro à frente."""
        a = {"z": -.10, "y": .16, "head": .30, "pitch": .05, "ear": -.3, "t2": .3, "t3": .4}
        hit = {"z": -.10, "y": -.30, "pitch": .02, "head": .14, "ear": -.6, "t2": .35, "t3": .5, "FLy": -.42, "FRy": -.10, "BLy": -.10, "BRy": .22, "BRp": .3}
        return self.play(t, [(0, {}), (.25, a), (.53, hit), (.70, {**hit, "head": -.20}), (1, {})])

    def frenzy(self, t):
        """Três pisões alternados com a cabeça acompanhando."""
        def st(k, s):
            o = "FR" if k == "FL" else "FL"
            return ({"z": -.02, "pitch": -.10, "roll": .05 * s, "head": -.12, "ear": -.4, "t2": -.3, k + "z": .42, k + "y": -.16, k + "p": .8},
                    {"z": -.10, "pitch": .05, "roll": -.03 * s, "head": .16, "ear": .1, k + "y": -.26, o + "y": .04})
        a, b = st("FR", -1), st("FL", 1)
        return self.play(t, [(0, {}), (.13, a[0]), (.26, a[1]), (.41, b[0]), (.54, b[1]), (.69, a[0]), (.82, a[1]), (1, {})])

    def clips(self):
        return {"idle": ("idle", 5.0, True), "walk": ("walk", self.WALK[1], True), "run": ("run", self.RUN[1], True), "swim": ("swim", 1.3, True),
                "claw_r": ("claw_r", .80, False), "claw_l": ("claw_l", .80, False), "slam": ("slam", 1.1, False), "roar": ("roar", 1.5, False),
                "pounce": ("pounce", .95, False), "frenzy": ("frenzy", 1.3, False)}


# ==============================================================================
class Griffin(Beast):
    """A asa veio dobrada sobre as costas: abre no ombro e no punho até as penas ficarem de lado."""
    K = 1.
    soft = 3

    def __init__(self, co):
        p = lambda x, y, z: V((x, y, z))
        b = self.bones = {"body": (p(0, .18, .98), p(0, -.35, 1.05), None), "chest": (p(0, -.35, 1.05), p(0, -.80, 1.15), "body"),
            "neck": (p(0, -.78, 1.30), p(0, -.95, 1.60), "chest"), "head": (p(0, -.95, 1.62), p(0, -1.36, 1.66), "neck")}
        tl = [(.30, .88), (.62, .45), (.95, .26), (1.38, .24)]
        for i in range(3):
            b[f"tail{i + 1}"] = (p(0, *tl[i]), p(0, *tl[i + 1]), "body" if i == 0 else f"tail{i}")
        for s, x in (("L", 1), ("R", -1)):
            b["wing" + s] = (p(.24 * x, -.58, 1.36), p(.45 * x, -.68, 1.84), "chest")
            b["hand" + s] = (p(.45 * x, -.68, 1.84), p(.57 * x, -.05, 1.34), "wing" + s)
            b["tip" + s] = (p(.57 * x, -.05, 1.34), p(.66 * x, .62, .72), "hand" + s)
            for k, par, q in (("F", "chest", [(.25, -.86, 1.02), (.28, -.74, .60), (.26, -.84, .26), (.26, -.94, .02)]),
                              ("B", "body", [(.24, .10, .95), (.27, .03, .56), (.27, .33, .36), (.27, .18, .02)])):
                q = [p(a * x, y, z) for a, y, z in q]
                for i, n in enumerate(("up", "lo", "paw")):
                    b[n + k + s] = (q[i], q[i + 1], par if i == 0 else ("up", "lo")[i - 1] + k + s)
        self.open = {}
        for s, x in (("L", 1), ("R", -1)):
            f = (b["tip" + s][1] - b["hand" + s][0]).normalized()
            wide = V((x, 0, 0))
            up = b["hand" + s][0] - b["wing" + s][0]
            # aberta: penas para fora, borda de fora vira borda de ataque (frente)
            self.open["hand" + s] = turn(f, wide, V((.955 * x, .29, .03)), V((.2 * x, -1, 0)))
            self.open["wing" + s] = turn(up, f, V((.88 * x, -.30, .36)), V((.35 * x, 1, -.1)))

    def allow(self, n, c, tint):
        x, y, z = abs(c.x), c.y, c.z
        side = n[-1] if n[-1] in "LR" else ""
        if side and c.x * (1 if side == "L" else -1) < 0:
            return False
        wing = n[:-1] in ("wing", "hand", "tip") and side
        k = self.side.get(key(c), 0)              # 1 asa, -1 corpo, 0 nascimento da asa (os dois)
        if wing:
            return k >= 0
        if k > 0:
            return False
        if n[:4] == "tail":
            return x < .14 and y > .22
        if n[:3] in ("upF", "loF", "paw", "upB", "loB"):
            fore = n[-2] == "F"
            return z < (1.15 if fore else 1.05) and (y < -.45 if fore else y > -.25) and x > .06
        if n in ("neck", "head"):
            return y < -.55 and z > 1.15 and x < .30
        return True

    def prepare(self, obj):
        """Separa asa e corpo pelo menor corte da malha: a pena encosta na anca, mas só nasce no ombro."""
        co = [v.co.copy() for v in obj.data.vertices]
        # certeza de pena: por fora do corpo, atrás da anca ou acima do lombo
        plume = lambda c: (abs(c.x) > .47 and c.z > .62) or (abs(c.x) > .16 and c.y > .42 and c.z > .45) or (abs(c.x) > .25 and c.y > -.35 and c.z > 1.32)
        self.side = split_mesh(obj, plume, lambda c: abs(c.x) < .16 or c.z < .55, rings=2)
        # distância da raiz andando pela malha: o osso do ombro cede aos poucos para o da mão
        near = [[] for _ in co]
        for e in obj.data.edges:
            a, b = e.vertices
            d = (co[a] - co[b]).length
            near[a].append((b, d)); near[b].append((a, d))
        far = {i: 0. for i, c in enumerate(co) if self.side[key(c)] == 0}
        heap = [(0., i) for i in far]
        while heap:
            d, i = heapq.heappop(heap)
            if d > far[i]:
                continue
            for j, w in near[i]:
                if d + w < far.get(j, 1e9):
                    far[j] = d + w
                    heapq.heappush(heap, (d + w, j))
        self.far = {key(co[i]): d for i, d in far.items()}
        n = [sum(1 for c in co if self.side.get(key(c), 0) == q) for q in (1, 0, -1)]
        print("## asa/nascimento/corpo", n)

    def fix(self, c, tint, w):
        k = key(c)
        if self.side.get(k, -1) <= 0:
            return None
        s, u = "L" if c.x > 0 else "R", smooth(-.05, .62, self.far[k])
        tip = w.get("tip" + s, 0.) / max(w.get("tip" + s, 0.) + w.get("hand" + s, 0.), 1e-6)
        return {"wing" + s: 1. - u, "hand" + s: u * (1. - tip), "tip" + s: u * tip}

    def pose(self, com=(0, 0, 0), pitch=0., roll=0., neck=0., head=0., look=0., tail=0., wag=0., lift=0., hand=0., tip=0., open=1., wrist=0., twist=0.,
             fup=.55, flo=-1.55, fpaw=.9, bup=.75, blo=.35, bpaw=.8, split=0.):
        D, P = {}, {}
        D["body"] = rot(0, roll, 0) @ rot(pitch)
        P["body"] = self.bones["body"][0] + V(com)
        D["chest"], P["chest"] = D["body"] @ rot(-pitch * .08), None
        P["chest"] = self.at("chest", D, P)
        D["neck"] = rot(0, roll * .4, look * .5) @ rot(pitch * .45 + neck); P["neck"] = self.at("neck", D, P)
        D["head"] = rot(0, roll * .15, look) @ rot(head); P["head"] = self.at("head", D, P)
        self.follow(D, P, ("tail1", "tail2", "tail3"), {f"tail{i + 1}": (tail * (1, .5, .3)[i], 0, wag * (.5, .8, 1.)[i]) for i in range(3)})
        for s, x in (("L", 1), ("R", -1)):
            up = lambda a: rot(0, -a * x, 0)
            one = Matrix.Identity(3)
            D["wing" + s] = D["chest"] @ up(lift) @ rot(twist) @ mix(one, self.open["wing" + s], open)
            P["wing" + s] = self.at("wing" + s, D, P)
            full = D["chest"] @ up(lift + hand) @ rot(twist) @ mix(one, self.open["hand" + s], open) 
            D["hand" + s] = D["chest"] @ up(lift + hand) @ rot(twist) @ rot(0, 0, wrist * x) @ mix(one, self.open["hand" + s], open)
            P["hand" + s] = self.at("hand" + s, D, P)
            D["tip" + s] = D["chest"] @ up(lift + hand + tip) @ rot(twist * 1.3) @ rot(0, 0, wrist * 1.5 * x) @ mix(one, self.open["hand" + s], open)
            P["tip" + s] = self.at("tip" + s, D, P)
            e = split * x
            self.follow(D, P, [n + "F" + s for n in ("up", "lo", "paw")], {"upF" + s: (fup + e, 0, 0), "loF" + s: (flo, 0, 0), "pawF" + s: (fpaw, 0, 0)})
            self.follow(D, P, [n + "B" + s for n in ("up", "lo", "paw")], {"upB" + s: (bup - e, 0, 0), "loB" + s: (blo, 0, 0), "pawB" + s: (bpaw, 0, 0)})
        return D, P

    @staticmethod
    def beat(t):
        """Desce mais rápido do que sobe, com punho e ponta atrasados."""
        w = lambda d: math.cos(TAU * (t - d) + .38 * math.sin(TAU * (t - d)))
        return w(0), w(.08), w(.16)

    def flight(self, t, amp, pitch, bob, **o):
        a, b, c = self.beat(t)
        up = max(0., -math.sin(TAU * t + .38 * math.sin(TAU * t)))
        return dict(dict(com=(0, .03 * math.sin(TAU * t), -bob * math.cos(TAU * (t - .14))), pitch=pitch + .04 * b, neck=-.04 * a, head=-.02 * b, tail=.35 + .10 * b, wag=.05 * math.sin(TAU * t),
                    lift=.14 + amp * a, hand=amp * .50 * (b - a) - .30 * up, tip=amp * .50 * (c - b) - .24 * up, wrist=.50 * up, open=1. - .16 * up, twist=.12 * math.sin(TAU * t)), **o)

    HANG = dict(fup=.30, flo=-1.05, fpaw=.75, bup=.10, blo=.25, bpaw=.55)

    def hover(self, t):
        w = .07 * math.sin(TAU * t)
        h = self.HANG
        return self.pose(**self.flight(t, .72, -.42, .11, **{**h, "fup": h["fup"] + w, "bup": h["bup"] - w, "split": .10}))

    def fly(self, t):
        return self.pose(**self.flight(t, .58, .03, .07))

    def glide(self, t):
        w, v = math.sin(TAU * t), math.sin(TAU * (t - .2))
        return self.pose(com=(0, 0, .03 * w), pitch=.05, roll=.05 * v, look=.10 * w, tail=.40 + .04 * v, wag=.08 * v, lift=.15 + .03 * w, hand=-.10 + .04 * v, tip=.12 + .05 * v)

    def play(self, t, table):
        base = dict(cx=0., cy=0., cz=0., pitch=-.12, open=1., lift=.14, tail=.35, fup=.45, flo=-1.35, fpaw=.8, bup=.45, blo=.3, bpaw=.7)
        c = keys(t, [(u, {**base, **d}) for u, d in table])
        return self.pose(com=(c.pop("cx"), c.pop("cy"), c.pop("cz")), **c)

    def gust(self, t):
        """Arma as asas atrás e varre para a frente num golpe só."""
        arm = dict(cy=.10, cz=.10, pitch=-.45, lift=.98, hand=.05, tip=.05, twist=-.15, neck=.05)
        hit = dict(cy=-.14, cz=-.05, pitch=.02, lift=-.62, hand=-.22, tip=-.28, twist=.30, tail=.15)
        return self.play(t, [(0, {}), (.32, arm), (.46, hit), (.62, {**hit, "lift": -.50}), (1, {})])

    def talon(self, t):
        """Freia no ar e joga as garras da frente."""
        arm = dict(cy=.12, cz=.14, pitch=-.30, lift=.80, fup=.60, flo=-1.8, bup=.3)
        hit = dict(cy=-.22, cz=-.10, pitch=-.55, lift=.55, hand=.10, tip=.16, fup=-.75, flo=-.45, fpaw=-.35, bup=-.15, blo=.1, bpaw=.2, split=.12, head=.18)
        return self.play(t, [(0, {}), (.28, arm), (.46, hit), (.62, hit), (1, {})])

    def dive(self, t):
        """Mergulho: asas recolhidas em flecha, só as pontas tremem."""
        s = math.sin(TAU * t)
        return self.pose(pitch=.68, neck=-.10, head=.22, open=.42, lift=.02 + .02 * s, tip=.03 * math.sin(2 * TAU * t), roll=.03 * s, tail=.55, wag=.05 * s, fup=.75, flo=-1.9, bup=1.05)

    def clips(self):
        return {"hover": ("hover", .68, True), "fly": ("fly", .76, True), "glide": ("glide", 2.8, True), "gust": ("gust", .70, False),
                "talon": ("talon", .75, False), "dive": ("dive", .50, True)}


def finish(obj, rig, build):
    """Esqueleto + pesos (e proporção nova, no gorila). Devolve a armação pronta para as animações."""
    if hasattr(rig, "prepare"):
        rig.prepare(obj)
    arm = build(obj, rig.bones)
    ws = heat(obj, arm, rig.allow, rig.fix, rig.soft)
    if hasattr(rig, "reshape"):
        rig.reshape(obj, ws)
        for m in list(obj.modifiers):
            obj.modifiers.remove(m)
        bpy.data.objects.remove(arm, do_unlink=True)
        arm = build(obj, rig.bones)
    store(obj, arm, ws)
    obj.modifiers.clear()
    obj.parent = arm
    obj.matrix_parent_inverse.identity()
    obj.modifiers.new("Armature", "ARMATURE").object = arm
    return arm

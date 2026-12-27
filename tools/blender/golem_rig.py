"""Golem de Cristal: esqueleto de pedra e animações com peso.

    blender -b -P tools/blender/golem_rig.py -- [--preview pasta]

Lê o FBX do Tripo (docs/art/mobs_3d/golem) e grava assets/enemies/models/crystal_golem.glb.
Pedra não dobra: cada bloco gira inteiro e só uma faixa estreita na junta mistura dois ossos.
O braço é separado do corpo e da perna pela ligação da malha, não pela distância (antes o punho
seguia a coxa e esticava). Pés, bacia e tronco vêm do biped_rig.py; aqui muda o ritmo: o peso
cai em cada passo, o tronco chega depois da bacia, o braço depois do tronco.
"""
import bpy, bmesh, math, pathlib, sys
from mathutils import Vector as V
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import quadruped_rig as Q
import biped_rig as B
from quadruped_rig import rot, smooth, TAU

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = next((ROOT / "docs/art/mobs_3d/golem").glob("*.fbx"))
OUT = ROOT / "assets/enemies/models/crystal_golem.glb"
MOB = "crystal_golem"
HEIGHT = 1.85

B.JOINTS[MOB] = dict(
    spine=[(0, .02, .44), (0, .02, .52), (0, .02, .61), (0, -.05, .77), (0, -.12, .95)],
    arm=[(.215, .02, .735), (.275, .01, .58), (.325, -.03, .27)],
    leg=[(.115, .01, .43), (.155, -.015, .245), (.170, .025, .095)],
    ball=(.175, -.055, .02), toe=(.175, -.12, .02))
# natural em m/s (sem a escala do jogo) = stride / T
B.STYLE[MOB] = dict(walk_T=1.20, walk_stride=1.12, run_T=.84, run_stride=1.46)


def load():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=str(SRC))
    obj = next(o for o in bpy.context.scene.objects if o.type == "MESH")
    obj.name = obj.data.name = MOB
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    co = [v.co for v in obj.data.vertices]
    lo = [min(c[i] for c in co) for i in range(3)]
    hi = [max(c[i] for c in co) for i in range(3)]
    s = HEIGHT / (hi[2] - lo[2])
    mid = V(((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]))
    for v in obj.data.vertices:
        v.co = (v.co - mid) * s
    obj.data.update()
    return obj


def flow(t, table):
    """Como keys(), mas cada trecho diz como chega: "s" suave, "in" acelera até bater, "out" chega freando."""
    prev = table[0]
    for cur in table[1:]:
        if t <= cur[0] or cur is table[-1]:
            u = max(0., min(1., (t - prev[0]) / (cur[0] - prev[0])))
            how = cur[2] if len(cur) > 2 else "s"
            u = u ** 2.4 if how == "in" else 1 - (1 - u) ** 2.4 if how == "out" else u * u * (3 - 2 * u)
            return {k: prev[1].get(k, 0.) * (1 - u) + cur[1].get(k, 0.) * u for k in set(prev[1]) | set(cur[1])}
        prev = cur


# quem puxa e quem vem atrás, em fração do clipe
LATE = {"nod": .07, "rax": .03, "ray": .03, "raz": .03, "lax": .045, "lay": .045, "laz": .045, "re": .065, "le": .08, "tw": .015, "lean": .015, "roll": .015}


class Golem(B.Biped):
    def __init__(self, co):
        super().__init__(MOB, co, None)
        for s in "LR":       # ombreira: acompanha boa parte do giro do braço, para o ombro não amassar
            sh = self.bones["arm" + s][0]
            root = V((sh.x * .55, sh.y, sh.z + .02 * self.H))
            self.bones["pad" + s] = (root, sh, "chest")
            self.bones["arm" + s] = (sh, self.bones["arm" + s][1], "pad" + s)
        order = ("body", "spine", "chest", "head", "padL", "padR")
        self.bones = {n: self.bones[n] for n in order} | {n: b for n, b in self.bones.items() if n not in order}

    def pose(self, c, feet):
        D, P = super().pose(c, feet)
        b = self.bones
        for s in "LR":
            ax, ay, az = c.get("arm" + s, (0, 0, 0))
            D["pad" + s] = D["chest"] @ rot(ax * .75, ay * .6, az * .75)
            P["pad" + s] = P["chest"] + D["chest"] @ (b["pad" + s][0] - b["chest"][0])
            P["arm" + s] = P["pad" + s] + D["pad" + s] @ (b["arm" + s][0] - b["pad" + s][0])
            P["fore" + s] = P["arm" + s] + D["arm" + s] @ (b["arm" + s][1] - b["arm" + s][0])
        return D, P

    # --- andar ------------------------------------------------------------------
    def cycle(self, t, run):
        st, H, L = self.s, self.H, self.L
        duty = .54 if run else .66
        stride = st["run_stride" if run else "walk_stride"]
        feet, fwd = {}, {}
        for k, ph in (("L", 0.), ("R", .5)):
            feet[k], fwd[k], _ = self.step(k, t - ph, duty, stride * duty, (.30 if run else .20) * L, 0., .5, .15)
        hit = lambda late: sum(math.exp(-9. * ((t - ph - late) % 1.)) * min(1., ((t - ph - late) % 1.) * 14.) for ph in (0., .5))   # tranco de cada pisada
        side = math.cos(TAU * (t - duty / 2))            # +1 = peso na perna esquerda
        late = lambda d: math.cos(TAU * (t - duty / 2 - d))
        beat = math.cos(2 * TAU * (t - duty / 2))
        yaw = -(fwd["L"] - fwd["R"]) / 2
        k = 1.25 if run else 1.
        lean = .20 if run else .09
        sw = lambda d: math.cos(TAU * (t - d))           # +1: perna esquerda à frente
        c = {
            "com": (.050 * H * side * (.75 if run else 1), -.015 * H * (1 if run else 0), H * (.012 * beat - .034 - .020 * k * hit(.0))),
            "body": (lean * .4 + .03 * hit(.02), .055 * side, yaw * .16 * k),
            "spine": (lean * .8 + .05 * k * hit(.04), .02 * late(.06), yaw * .02),
            "chest": (lean + .085 * k * hit(.07), -.075 * late(.08), -.19 * k * sw(.06)),
            "head": (lean * .35 + .07 * k * hit(.13), -.02 * late(.12), -.03 * sw(.1)),
        }
        a = .34 * k
        c["armL"], c["armR"] = (a * sw(.09) - .06 - .05 * hit(.10), -.05 - .03 * hit(.10), 0), (-a * sw(.09) - .06 - .05 * hit(.10), .05 + .03 * hit(.10), 0)
        c["foreL"] = (-(.34 if run else .20) - .16 * k * (.5 - .5 * sw(.17)) - .06 * hit(.14), 0, 0)
        c["foreR"] = (-(.34 if run else .20) - .16 * k * (.5 + .5 * sw(.17)) - .06 * hit(.14), 0, 0)
        return self.pose(c, feet)

    def idle(self, t):
        """Montanha que respira: o peso passa de uma perna para a outra e a cabeça varre devagar."""
        H = self.H
        br = lambda d=0.: math.sin(TAU * (2 * t - d))
        w = lambda d=0.: math.sin(TAU * (t - d))
        look = .34 * (smooth(.10, .24, t) - smooth(.40, .54, t)) - .30 * (smooth(.58, .72, t) - smooth(.84, .97, t))
        c = {
            "com": (.028 * H * w(), .004 * H * br(.1), -.024 * H + .004 * H * br()),
            "body": (.015 * br(), .035 * w(), .03 * w(.05)), "spine": (.03 + .015 * br(.06), .01 * w(.08), .02 * w(.08) + look * .08),
            "chest": (.05 - .035 * br(.12), -.045 * w(.1), look * .20), "head": (.05 + .03 * br(.2), .03 * w(.14), look),
            "armL": (-.06 + .035 * br(.2), -.05 - .035 * br(.16), 0), "armR": (-.06 + .035 * br(.24), .05 + .035 * br(.18), 0),
            "foreL": (-.16 - .05 * br(.3), 0, 0), "foreR": (-.16 - .05 * br(.34), 0, 0),
        }
        return self.pose(c, self.stand(lx=.08, rx=-.08))

    # --- golpes -----------------------------------------------------------------
    def play(self, t, table):
        k = {}
        names = set().union(*(row[1] for row in table))
        for n in names:
            d = LATE.get(n, 0.)
            k[n] = flow(max(0., (t - d) / (1 - d)), table).get(n, 0.)
        return self.acted(k)

    REST = {"lx": .08, "rx": -.08, "z": -.02, "lean": .04, "rax": -.05, "lax": -.05, "re": -.15, "le": -.15}

    # os dois punhos no chão
    UP = {**REST, "z": .012, "y": .05, "lean": -.17, "nod": .20, "rax": -2.15, "ray": -.10, "re": -.75, "lax": -2.15, "lay": .10, "le": -.75, "ly": -.12, "ry": .16, "rp": .10}
    DOWN = {**REST, "z": -.165, "y": -.075, "lean": .72, "hip": .20, "nod": -.12, "rax": -.98, "ray": -.06, "re": -.06, "lax": -.98, "lay": .06, "le": -.06, "ly": -.30, "ry": .30, "rp": .55}

    def windup(self, t):
        dip = {**self.REST, "z": -.07, "lean": .24, "nod": -.05, "rax": .35, "ray": .12, "re": -.35, "lax": .35, "lay": -.12, "le": -.35}
        hang = {**self.UP, "z": .02, "lean": -.22, "rax": -2.28, "lax": -2.28}
        tip = {**self.UP, "z": -.01, "y": .0, "lean": -.02, "rax": -2.05, "lax": -2.05, "nod": .05}
        return self.play(t, [(0, self.REST), (.24, dip), (.68, self.UP, "out"), (.88, hang), (1, tip, "in")])

    def attack(self, t):
        tip = {**self.UP, "z": -.01, "y": .0, "lean": -.02, "rax": -2.05, "lax": -2.05, "nod": .05}
        jolt = {**self.DOWN, "z": -.150, "lean": .67, "nod": .04}
        deep = {**self.DOWN, "z": -.170, "lean": .74, "nod": -.10}
        half = {**self.REST, "z": -.075, "y": -.03, "lean": .30, "nod": -.12, "rax": -.45, "lax": -.30, "re": -.45, "le": -.40, "ly": -.16, "ry": .16, "rp": .2}
        return self.acted(flow(t, [(0, tip), (.09, self.DOWN, "in"), (.16, jolt, "out"), (.28, deep), (.48, {**deep, "lean": .71}), (.74, half), (1, self.REST)]))

    # braçada: torce tudo para trás e o punho direito varre a frente
    COIL = {**REST, "z": -.055, "y": .03, "x": -.03, "lean": .06, "tw": -.72, "roll": .10, "rax": -.10, "ray": .72, "raz": -.36, "re": -.55, "lax": -.55, "lay": -.10, "le": -.85, "ly": -.20, "ry": .18, "rp": .10}

    def windup_sweep(self, t):
        pre = {**self.REST, "tw": .18, "z": -.035, "x": .02, "ray": -.05, "lean": .08}
        far = {**self.COIL, "tw": -.88, "ray": .80}
        go = {**self.COIL, "tw": -.62, "x": -.01, "y": .01}
        return self.play(t, [(0, self.REST), (.22, pre), (.72, self.COIL, "out"), (.90, far), (1, go, "in")])

    def attack_sweep(self, t):
        go = {**self.COIL, "tw": -.62, "x": -.01, "y": .01}
        mid = {**go, "tw": .10, "x": .02, "y": -.06, "z": -.075, "lean": .24, "nod": -.08, "ray": .70, "rax": -1.05, "raz": .05, "re": -.12, "roll": -.04, "ry": -.12, "rp": 0.}
        end = {**mid, "tw": .80, "x": .04, "roll": -.10, "ray": .10, "rax": -1.0, "raz": .30, "re": -.40, "lax": .42, "le": -.35, "ly": .10, "lp": .35, "ry": -.24}
        over = {**end, "tw": .92, "raz": .40, "re": -.62, "lean": .20}
        back = {**self.REST, "tw": .28, "z": -.045, "lean": .14, "rax": -.45, "re": -.40, "ry": -.10, "ly": .05}
        return self.acted(flow(t, [(0, go), (.10, mid, "in"), (.24, end, "out"), (.42, over), (.72, back), (1, self.REST)]))

    # pisão: joga o peso na esquerda, ergue o joelho e desce a perna inteira
    KNEE = {**REST, "x": .085, "y": .02, "z": -.01, "lean": -.10, "nod": .22, "roll": .13, "tw": -.10, "rax": .30, "ray": .55, "re": -.60, "lax": -.35, "lay": -.58, "le": -.55, "rz": .66, "ry": -.22, "rp": -.10}

    def windup_quake(self, t):
        load_ = {**self.REST, "x": -.03, "z": -.055, "lean": .12, "nod": -.05, "roll": -.05, "rax": .1, "lax": .1}
        shift = {**self.REST, "x": .07, "z": -.03, "lean": .05, "roll": .06, "ray": .25, "lay": -.35, "rp": .5, "rz": .06}
        top = {**self.KNEE, "rz": .74, "z": .0, "lean": -.14}
        fall = {**self.KNEE, "rz": .60, "x": .06, "z": -.01, "lean": -.02, "ry": -.24}
        return self.play(t, [(0, self.REST), (.18, load_), (.40, shift), (.72, self.KNEE, "out"), (.90, top), (1, fall, "in")])

    def attack_quake(self, t):
        fall = {**self.KNEE, "rz": .60, "x": .06, "z": -.01, "lean": -.02, "ry": -.24}
        hit = {**self.REST, "x": -.035, "y": -.03, "z": -.105, "lean": .34, "nod": .10, "roll": -.10, "tw": .12, "rax": -.10, "ray": .55, "re": -.55, "lax": -.15, "lay": -.60, "le": -.55, "ry": -.24}
        jolt = {**hit, "z": -.085, "lean": .27, "nod": -.05, "ray": .38, "lay": -.42}
        sit = {**hit, "z": -.11, "lean": .38, "nod": -.12, "ray": .22, "lay": -.22}
        back = {**self.REST, "z": -.05, "lean": .16, "ry": -.10, "rax": -.12, "lax": -.10, "re": -.3, "le": -.3}
        return self.acted(flow(t, [(0, fall), (.09, hit, "in"), (.17, jolt, "out"), (.32, sit), (.50, {**sit, "lean": .35}), (.76, back), (1, self.REST)]))


CLIPS = {
    "idle": ("idle", 5.4, True), "walk": ("walk", 1.20, True), "run": ("run", .84, True),
    "windup": ("windup", .95, False), "attack": ("attack", 1.10, False),
    "windup_sweep": ("windup_sweep", .85, False), "attack_sweep": ("attack_sweep", .95, False),
    "windup_quake": ("windup_quake", 1.05, False), "attack_quake": ("attack_quake", 1.05, False),
}


def cut_arms(obj, rig):
    """Solta cada braço do tronco como um bloco e tampa os dois lados da junta: pedra encaixada, não pele.
    O braço é achado seguindo a malha a partir do punho. Devolve nada; marca os vértices na camada "arm"."""
    H = rig.H
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    tag, uv = bm.verts.layers.int.new("arm"), bm.loops.layers.uv.active
    dark = min(bm.verts, key=lambda v: (v.co - V((0, .30, .60 * H))).length).link_loops[0][uv].uv.copy()    # pedra escura das costas
    for mark, s, sx in ((1, "L", 1), (2, "R", -1)):
        seed = min(bm.verts, key=lambda v: (v.co - rig.bones["fore" + s][1]).length)
        todo, seen = [seed], {seed}
        while todo:
            for e in todo.pop().link_edges:
                for v in e.verts:
                    if v not in seen and v.co.x * sx > .165 * H + .035 * H * smooth(.70 * H, .59 * H, v.co.z) + .075 * H * smooth(.765 * H, .80 * H, v.co.z):
                        seen.add(v)
                        todo.append(v)
        if min(v.co.z for v in seen) < .12 * H:
            raise RuntimeError("o braço continua ligado à perna")
        faces = [f for f in bm.faces if sum(v in seen for v in f.verts) * 2 > len(f.verts)]
        loose = bmesh.ops.split(bm, geom=list({x for f in faces for x in (*f.verts, *f.edges, f)}))["geom"]
        for f in (x for x in loose if isinstance(x, bmesh.types.BMFace)):
            for v in f.verts:
                v[tag] = mark
        rims = [e for e in bm.edges if e.is_boundary and abs(e.verts[0].co.x - sx * .165 * H) < .12 * H and e.verts[0].co.x * sx > 0]
        for side in (True, False):
            left = {e for e in rims if (e.verts[0][tag] == mark) == side}
            while left:       # cada volta aberta vira um leque até um ponto enterrado no outro bloco
                e = left.pop()
                loop, todo = [e], list(e.verts)
                while todo:
                    for o in todo.pop().link_edges:
                        if o in left:
                            left.discard(o)
                            loop.append(o)
                            todo += o.verts
                ring = {v for o in loop for v in o.verts}
                mid = sum((v.co for v in ring), V()) / len(ring) + V((sx * (-.05 if side else .05) * H, 0, 0))
                hub = bm.verts.new(mid)
                hub[tag] = mark if side else 0
                for o in loop:
                    old = o.link_loops[0]
                    f = bm.faces.new((old.link_loop_next.vert, old.vert, hub))
                    f.material_index, f.smooth = old.face.material_index, False

                    for l in f.loops:
                        l[uv].uv = dark
                print("## tampa", s, "do braço" if side else "do tronco", len(loop), "lados")
    bm.to_mesh(obj.data)
    bm.free()


def skin(obj, arm, rig):
    """Pesos por bloco: as juntas são cortadas por plano, com faixa estreita."""
    H = rig.H
    marks = [d.value for d in obj.data.attributes["arm"].data]
    groups = {n: obj.vertex_groups.new(name=n) for n in rig.bones}
    for i, v0 in enumerate(obj.data.vertices):
        c, w = v0.co, {}
        if marks[i]:
            s, sx = ("L", 1) if marks[i] == 1 else ("R", -1)
            sh, el = rig.bones["arm" + s][:2]
            low = smooth(.05 * H, -.095 * H, (c.z - sh.z) + .25 * (sh.x * sx - c.x * sx))
            bend = smooth(-.032 * H, .032 * H, (c - el).dot((el - sh).normalized()))
            w = {"pad" + s: (1 - low) * (1 - bend), "arm" + s: low * (1 - bend), "fore" + s: bend}
        else:
            up1, up2 = smooth(.50 * H, .56 * H, c.z), smooth(.585 * H, .645 * H, c.z)
            chin = .035 * H * smooth(.76 * H, .73 * H, c.z)     # abaixo do rosto só o queixo é cabeça
            head = smooth(.115 * H, .085 * H, abs(c.x)) * smooth(-.105 * H - chin, -.135 * H - chin * .6, c.y - max(0., c.z - .86 * H) * 1.2) * smooth(.672 * H, .695 * H, c.z)
            leg = smooth(.465 * H, .385 * H, c.z + .22 * abs(c.x) - .02 * H)
            if c.z > .30 * H:            # o meio das pernas é da bacia
                leg *= smooth(.005 * H, .055 * H, abs(c.x))
            for n, v in {"body": 1 - up1, "spine": up1 * (1 - up2), "chest": up2 * (1 - head), "head": head * up2}.items():
                w[n] = v * (1 - leg)
            if leg > 0.:
                s = "L" if c.x > 0 else "R"
                _, knee, ank, ball, _ = rig.chain[s]
                k1 = smooth(knee.z + .030 * H, knee.z - .030 * H, c.z)
                k2 = smooth(ank.z + .020 * H, ank.z - .020 * H, c.z)
                k3 = smooth(ball.y + .02 * H, ball.y - .02 * H, c.y) * k2
                for n, v in (("up", 1 - k1), ("lo", k1 * (1 - k2)), ("foot", k1 * k2 * (1 - k3)), ("toe", k1 * k2 * k3)):
                    w[n + s] = v * leg
        top = sorted(((v, n) for n, v in w.items() if v > .004), reverse=True)[:4]
        tot = sum(v for v, _ in top)
        for v, n in top:
            groups[n].add([i], v / tot, "REPLACE")
    obj.data.attributes.remove(obj.data.attributes["arm"])
    obj.parent = arm
    obj.modifiers.new("Armature", "ARMATURE").object = arm


def measure(obj, arm):
    """Quanto cada aresta estica no pior quadro de cada clipe; pedra não pode esticar."""
    sc = bpy.context.scene
    rest = [(obj.data.vertices[e.vertices[0]].co - obj.data.vertices[e.vertices[1]].co).length for e in obj.data.edges]
    for tr in arm.animation_data.nla_tracks:
        arm.animation_data.use_nla = False
        arm.animation_data.action = tr.strips[0].action
        arm.animation_data.action_slot = tr.strips[0].action.slots[0]
        end, worst, many, low = int(tr.strips[0].frame_end), 0., 0, 9.
        for f in range(0, end + 1, 2):
            sc.frame_set(f)
            ev = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
            me = ev.to_mesh()
            pos = [v.co.copy() for v in me.vertices]
            grow = [(pos[e.vertices[0]] - pos[e.vertices[1]]).length - r for e, r in zip(obj.data.edges, rest)]
            worst, many, low = max(worst, max(grow)), max(many, sum(g > .08 for g in grow)), min(low, min(p.z for p in pos))
            ev.to_mesh_clear()
        print("## %-13s estica no máximo %.3f m, arestas acima de 8 cm: %d, ponto mais baixo %.3f" % (tr.name, worst, many, low))
    arm.animation_data.action = None


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    obj = load()
    rig = Golem([v.co for v in obj.data.vertices])
    cut_arms(obj, rig)
    arm = Q.build(obj, rig.bones)
    skin(obj, arm, rig)
    Q.bake(arm, CLIPS, lambda pose, t: getattr(rig, pose)(t), {"body"})
    arm.animation_data.use_nla = True
    if "--dry" not in args:
        bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_animation_mode="NLA_TRACKS", export_yup=True, export_image_format="JPEG")
    st = B.STYLE[MOB]
    print("## OK andar %.2f m/s, correr %.2f m/s" % (st["walk_stride"] / st["walk_T"], st["run_stride"] / st["run_T"]))
    for clip, u in (("attack", .09), ("attack", .3), ("windup", .9), ("attack_quake", .09)):
        D, P = getattr(rig, clip)(u)
        tip = lambda s: P["fore" + s] + D["fore" + s] @ (rig.bones["fore" + s][1] - rig.bones["fore" + s][0])
        print("##", clip, u, "punhos", [tuple(round(x, 2) for x in tip(s)) for s in "LR"])
    measure(obj, arm)
    if "--preview" in args:
        only = args[args.index("--clips") + 1].split(",") if "--clips" in args else list(CLIPS)
        for tr in list(arm.animation_data.nla_tracks):
            if tr.name not in only:
                arm.animation_data.nla_tracks.remove(tr)
        Q.preview(arm, obj, MOB, args[args.index("--preview") + 1], CLIPS, ("jogo",))


if __name__ == "__main__":
    main()

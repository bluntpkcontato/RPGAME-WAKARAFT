"""Urso Polar (fase do gelo): aproveita a malha do urso do Druida (bear_limpo.glb) com
proporções sutis de urso polar (pescoço ligeiramente mais alongado e cabeça mais baixa),
pintura de pelagem ártica (tools/frost_polar_bear_paint.py) e animações de inimigo
baseadas em comportamento real de Ursus maritimus:

    python tools/frost_polar_bear_paint.py
    blender -b --factory-startup -P tools/blender/frost_polar_bear.py -- [--preview pasta]

Grava assets/enemies/models/frost_bear.glb.
Animações (interface de mob_model_visual.gd):
  - idle         : respiro pesado, cabeça baixa farejando o ar gelado
  - walk         : passo lateral pesado com balanço de quadril e cabeça baixa (como nos vídeos)
  - run          : galope transverso poderoso no gelo
  - windup/attack: investida predatória direta de cabeça baixa (lunge)
  - windup_sweep / attack_sweep: patada lateral pesada com giro de ombro
  - windup_slam  / attack_slam : golpe clássico de quebra-gelo — ergue-se alto nas traseiras
                                 e despenca com as duas patas dianteiras juntas no gelo!
"""
import bpy, math, sys, pathlib
from mathutils import Vector as V

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import quadruped_rig as Q
from quadruped_rig import TAU, smooth, keys

ROOT = pathlib.Path(__file__).resolve().parents[2]
BEAR_GLB = ROOT / "docs/art/creatures/druida/bear_limpo.glb"
COAT = ROOT / "docs/art/mobs_3d/frost/polar_bear_basecolor.png"
Q.OUT = ROOT / "assets/enemies/models"

# Mesmo esqueleto validado do urso do druida, ajustado para marcha pesada de urso polar
Q.JOINTS["frost_bear"] = dict(
    spine=[(.72, 1.05), (.32, 1.10), (-.12, 1.14), (-.55, 1.18), (-.84, 1.30), (-1.24, 1.20)],
    tail=[(1.04, 1.14), (1.09, 1.11), (1.13, 1.08), (1.16, 1.05), (1.19, 1.02)],
    fore=[(-.18, 1.45), (-.42, 1.00), (-.22, .62), (-.38, .20), (-.46, .07), (-.66, .04)],
    hind=[(.76, .92), (.66, .56), (1.04, .28), (.98, .07), (.84, .04)],
)
# Passo lateral lento e pesado com balanço de quadril (sway alto) e cabeça mais baixa (head_low)
Q.STYLE["frost_bear"] = dict(
    walk="lateral", walk_T=1.10, walk_stride=1.35, run_T=0.62, run_stride=2.85,
    flex=0.22, sway=0.30, shoulder=0.06, head_low=0.24, tail=0.0, lift=0.11, crouch=0.14, swish=0.03,
)


class PolarBear(Q.Rig):
    """Urso Polar: herda locomoção e IK do quadruped_rig + postura de quebra-gelo nas traseiras."""

    def acted(self, c):
        self.held = {"FL": c.get("flc", 0.0), "FR": c.get("frc", 0.0)}
        return super().acted(c)

    def pose(self, body, feet):
        held = getattr(self, "held", None)
        if held and max(held.values()) > 0.0:
            D, P = super().pose(dict(body), feet)
            for k, w in held.items():
                ball, a, b = feet[k]
                on = P["chest"] + D["chest"] @ (ball - self.bones["chest"][0])
                pitch = body["chest"][0]
                feet[k] = (ball.lerp(on, w), a + pitch * w, b + pitch * w)
        self.held = None
        return super().pose(body, feet)

    def rear(self, up, arms, extra=None):
        """Ergue-se alto nas patas traseiras (como ao quebrar gelo marinho)."""
        c = {
            "pitch": -0.96 * up, "z": 0.25 * up, "y": 0.28 * up,
            "hip": 0.10 * up, "neck": 0.48 * up, "head": 0.12 * up,
            "flc": up, "frc": up,
            "fly": -0.26 * arms, "fry": -0.26 * arms,
            "flz": 0.32 * arms, "frz": 0.32 * arms,
            "flx": 0.16 * arms, "frx": -0.16 * arms,
            "flp": 0.42 * arms, "frp": 0.42 * arms,
            "bly": -0.10 * up, "bry": 0.06 * up, "tail": 0.30 * up,
        }
        for k, v in (extra or {}).items():
            c[k] = c.get(k, 0.0) + v
        return c

    def windup_slam(self, t):
        """Preparação do golpe quebra-gelo: agacha de leve, empina alto e segura no pico."""
        peak = self.rear(1.0, 1.18, {"head": -0.15})
        tremor = smooth(0.68, 0.85, t) * math.sin(TAU * t * 6.0)
        c = keys(t, [
            (0.0, {}),
            (0.18, {"z": -0.07, "hip": -0.06, "neck": 0.12}),
            (0.72, self.rear(1.0, 1.0)),
            (1.0, peak),
        ])
        c["tilt"] = c.get("tilt", 0.0) + 0.03 * tremor
        return self.acted(c)

    def attack_slam(self, t):
        """Despenca com todo o peso sobre as duas patas dianteiras, esmagando o gelo."""
        peak = self.rear(1.0, 1.18, {"head": -0.15})
        impact = {
            "z": -0.14, "y": -0.12, "pitch": 0.12, "hip": -0.12, "sho": 0.18,
            "neck": 0.18, "head": 0.08, "blade": 0.06,
            "fly": -0.36, "fry": -0.36, "flp": -0.12, "frp": -0.12, "tail": 0.25,
        }
        return self.acted(keys(t, [
            (0.0, peak),
            (0.11, impact),   # bate junto com o estouro do gelo no jogo
            (0.24, {**impact, "z": -0.16}),
            (0.58, {**impact, "z": -0.07, "pitch": 0.04}),
            (1.0, {}),
        ]))


def load_bear():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(BEAR_GLB))
    o = next(x for x in bpy.data.objects if x.type == "MESH")
    w = o.matrix_world.copy()
    o.parent = None
    o.matrix_world.identity()
    o.data.transform(w)
    for x in list(bpy.data.objects):
        if x is not o:
            bpy.data.objects.remove(x, do_unlink=True)
    # Leve ajuste anatômico de urso polar: pescoço/focinho 6% mais esguio e comprido
    for v in o.data.vertices:
        if v.co.y < -0.75:
            k = smooth(-0.75, -1.35, v.co.y)
            v.co.y -= 0.08 * k
            v.co.x *= 1.0 - 0.06 * k
    o.data.update()
    o.name = o.data.name = "frost_bear"
    return o


def apply_polar_material(obj):
    obj.data.materials.clear()
    mat = bpy.data.materials.new("polar_bear_fur")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tex = nt.nodes.new("ShaderNodeTexImage")
    img = bpy.data.images.load(str(COAT))
    img.name = "basecolor"
    tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.85
    obj.data.materials.append(mat)


def clips():
    s = Q.STYLE["frost_bear"]
    return {
        "idle": ("idle", 5.0, True),
        "walk": ("walk", s["walk_T"], True),
        "run": ("run", s["run_T"], True),
        "windup": ("windup", 0.72, False),
        "attack": ("attack", 0.85, False),
        "windup_sweep": ("windup_swipe", 0.58, False),
        "attack_sweep": ("attack_swipe", 0.74, False),
        "windup_slam": ("windup_slam", 0.95, False),
        "attack_slam": ("attack_slam", 0.90, False),
    }


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    folder = args[args.index("--preview") + 1] if "--preview" in args else ""
    obj = load_bear()
    rig = PolarBear("frost_bear", [v.co for v in obj.data.vertices])
    arm = Q.build(obj, rig.bones)
    Q.skin(obj, arm, rig)
    apply_polar_material(obj)
    table = clips()
    Q.bake(arm, table, lambda pose, t: getattr(rig, pose)(t), {"body", "scapFL", "scapFR"})
    Q.export("frost_bear")
    s = Q.STYLE["frost_bear"]
    print("## OK frost_bear  verts=%d  andar=%.2f m/s  correr=%.2f m/s"
          % (len(obj.data.vertices), s["walk_stride"] / s["walk_T"], s["run_stride"] / s["run_T"]))
    if folder:
        pathlib.Path(folder).mkdir(parents=True, exist_ok=True)
        Q.preview(arm, obj, "frost_bear", folder, table)


if __name__ == "__main__":
    main()

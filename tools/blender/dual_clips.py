"""Clipes de duas espadas do Guardião, a partir do que já está no projeto.

- KayKit (Knight.glb, CC0): Dualwield_* passados para o HB_Rig.
- Mixamo (docs/art/hero_creator/mixamo/sword): golpes de uma mão; o espelho deles é o
  golpe da esquerda, e o braço espelhado sobre o golpe normal é o golpe das duas.

blender -b -P tools/blender/dual_clips.py -- saida.glb [previas=pasta] [so=Nome,Nome]
"""
import importlib.util
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
KNIGHT = ROOT / "assets/third_party/kaykit/guardian/Knight.glb"
MIX = ROOT / "docs/art/hero_creator/mixamo"
KK = {"Hips": "hips", "Spine": "spine", "Spine2": "chest", "Head": "head"}
for s, S in (("l", "Left"), ("r", "Right")):
    for a, k in (("Arm", "upperarm"), ("ForeArm", "lowerarm"), ("Hand", "wrist"), ("HandMiddle1", "hand"),
                 ("UpLeg", "upperleg"), ("Leg", "lowerleg"), ("Foot", "foot"), ("ToeBase", "toes")):
        KK[S + a] = f"{k}.{s}"
ARM = ("shoulder", "upperarm", "lowerarm", "wrist", "hand")

# nome -> ("kk", clipe, trecho) | ("mx", arquivo, trecho) | ("mirror", clipe) | ("both", clipe do corpo e da direita)
#         | ("plant", arquivo): parado, com os pés fixos
#         | ("arms", clipe do corpo, clipe dos braços, quadro): braços parados sobre o corpo em movimento
# Os que começam com "_" só alimentam outros e não são exportados.
JOBS = {
    "Dual1": ("mx", "sword/sword and shield slash.fbx", (11, 30)),
    "Dual2": ("mirror", "Dual1"),
    "Dual3": ("kk", "Dualwield_Melee_Attack_Slice", (9, 32)),
    "DualCross": ("both", "Dual1"),
    "DualDash": ("kk", "Dualwield_Melee_Attack_Stab", (6, 34)),
    "_Spin": ("kk", "2H_Melee_Attack_Spinning", None),
    "DualSpin": ("arms", "_Spin", "Dual3", 18),
    "_Throw": ("kk", "Throw", None),
    "DualThrow": ("mirror", "_Throw"),
    "DualDance": ("mx", "sword/sword and shield slash (2).fbx", (8, 62)),
    "DualGuard": ("kk", "Dualwield_Melee_Attack_Slice", (5, 16)),
    "_Idle": ("plant", "Breathing_Idle.fbx"),
    "DualIdle": ("arms", "_Idle", "DualThrow", 1),
}


EXTRA = {}         # outros tipos de clipe, de quem usa este arquivo (gun_clips.py)
GUNS = False       # nas prévias, palito na direção dos dedos (cano) em vez do polegar (espada)


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def other(bone):
    return bone[:-1] + ("r" if bone.endswith("l") else "l") if bone[-2:] in (".l", ".r") else bone


def mirror(hb, rig, source, name):
    """Reflete o giro de cada osso no plano X=0 e grava no osso do outro lado."""
    act = bpy.data.actions[source]
    flip = Matrix.Diagonal((-1, 1, 1))
    order = [b.name for b in rig.data.bones]      # pais antes dos filhos
    rest = {n: rig.data.bones[n].matrix_local.to_3x3() for n in order}
    first, last = (int(x) for x in act.frame_range)
    poses = []
    rig.animation_data.action = act
    for f in range(first, last + 1):
        bpy.context.scene.frame_set(f)
        poses.append({n: rig.pose.bones[n].matrix.copy() for n in order})
    rig.animation_data.action = None
    for i, pose in enumerate(poses):
        hb.reset_pose(rig)
        for n in order:
            src = pose[other(n)]
            turn = flip @ (src.to_3x3() @ rest[other(n)].inverted()) @ flip
            pb = rig.pose.bones[n]
            at = pb.matrix.translation.copy()
            if n == "hips":
                at = src.translation.copy()
                at.x = -at.x
            pb.matrix = Matrix.LocRotScale(at, (turn @ rest[n]).to_quaternion(), None)
            hb.upd()
        hb.key_all(rig, i + 1)
    finish(rig, name, len(poses))


def finish(rig, name, frames):
    act = rig.animation_data.action
    act.name = name
    act.use_fake_user = True
    act.frame_range = (1, frames)
    act.use_frame_range = True
    rig.animation_data.action = None


def both(hb, rig, source, name):
    """Corpo e braço direito do golpe; o esquerdo faz o espelho do direito, preso ao mesmo peito."""
    mirror(hb, rig, source, "_m")
    first, last = (int(x) for x in bpy.data.actions[source].frame_range)
    left = [f"{a}.l" for a in ARM if f"{a}.l" in rig.pose.bones]
    arms, bodies = [], []
    for act, out, bones in (("_m", arms, left), (source, bodies, [b.name for b in rig.data.bones])):
        rig.animation_data.action = bpy.data.actions[act]
        for f in range(first, last + 1):
            bpy.context.scene.frame_set(f)
            out.append({n: rig.pose.bones[n].matrix_basis.copy() for n in bones})
    rig.animation_data.action = None
    for i in range(len(bodies)):
        for n, m in {**bodies[i], **arms[i]}.items():
            rig.pose.bones[n].matrix_basis = m
        hb.upd()
        hb.key_all(rig, i + 1)
    finish(rig, name, len(bodies))
    bpy.data.actions.remove(bpy.data.actions["_m"])


def arms(hb, rig, base, name, source, frame):
    """Cópia de `base` com os braços parados num quadro de `source`."""
    bones = [f"{a}.{s}" for a in ARM for s in "lr" if f"{a}.{s}" in rig.pose.bones]
    rig.animation_data.action = bpy.data.actions[source]
    bpy.context.scene.frame_set(frame)
    held = {n: rig.pose.bones[n].matrix_basis.copy() for n in bones}
    act = bpy.data.actions[base]
    first, last = (int(x) for x in act.frame_range)
    rig.animation_data.action = act
    poses = []
    for f in range(first, last + 1):
        bpy.context.scene.frame_set(f)
        poses.append({b.name: b.matrix_basis.copy() for b in rig.pose.bones})
    rig.animation_data.action = None
    for i, pose in enumerate(poses):
        for n, m in {**pose, **held}.items():
            rig.pose.bones[n].matrix_basis = m
        hb.upd()
        hb.key_all(rig, i + 1)
    finish(rig, name, len(poses))


def previews(rig, names, folder, shots=8):
    """Uma tira de quadros por clipe, do ângulo da câmera do jogo, com palitos no lugar das espadas."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.render.resolution_x, sc.render.resolution_y = 250, 270
    cam = bpy.data.objects.new("PrevCam", bpy.data.cameras.new("PrevCam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 3.3
    cam.location = (-3.4, -6.0, 4.4)
    cam.rotation_euler = (Vector((0, -0.1, 0.95)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.display.shading.color_type = "OBJECT"
    sticks = {}
    for s, color in (("r", (1, 0.35, 0.1, 1)), ("l", (0.1, 0.5, 1, 1))):
        bpy.ops.mesh.primitive_cube_add(size=1)
        sticks[s] = bpy.context.object
        sticks[s].color = color
    for name in names:
        act = bpy.data.actions[name]
        rig.animation_data.action = act
        for i in range(shots):
            sc.frame_set(round(1 + (act.frame_range[1] - 1) * i / (shots - 1)))
            for s, stick in sticks.items():
                bone = rig.pose.bones["hand." + s]
                m = bone.matrix
                way = (m.to_3x3() @ Vector((-1 if s == "r" else 1, 0.25, 0))).normalized()   # lado do polegar
                if GUNS:
                    way = (m.to_3x3() @ Vector((0, 1, 0))).normalized()
                stick.matrix_world = rig.matrix_world @ Matrix.LocRotScale(m.translation + m.to_3x3() @ Vector((0, 0.07, 0)) + way * 0.42,
                        way.to_track_quat("Z", "Y"), Vector((0.03, 0.07, 1.1)))
            sc.render.filepath = f"{folder}/{name}_{i}_{sc.frame_current:03d}.png"
            bpy.ops.render.render(write_still=True)
    rig.animation_data.action = None
    for o in (*sticks.values(), cam):
        bpy.data.objects.remove(o)


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    opts = dict(a.split("=", 1) for a in args[1:])
    names = opts["so"].split(",") if "so" in opts else list(JOBS)
    hp = load("hp", HERE / "build_hero_parts.py")
    mx = load("mx", HERE / "hunyuan/mixamo_retarget.py")
    hb = hp.hb
    bpy.ops.wm.open_mainfile(filepath=str(HERE / "source/SK_Hero_Hunyuan.blend"))
    rig, body = bpy.data.objects["HB_Rig"], bpy.data.objects["Body"]
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            obj.hide_viewport = True
            obj.hide_render = obj != body
    rig.animation_data_create()
    for name in names:
        kind, source, *rest = JOBS[name]
        if kind == "kk":
            mx.retarget(hb, rig, str(KNIGHT), name, rest[0], names=KK, clip=source)
        elif kind == "mx":
            mx.retarget(hb, rig, str(MIX / source), name, rest[0])
        elif kind == "mirror":
            mirror(hb, rig, source, name)
        elif kind == "arms":
            arms(hb, rig, source, name, *rest)
        elif kind == "plant":
            mx.retarget(hb, rig, str(MIX / source), name, plant=True)
        elif kind in EXTRA:
            EXTRA[kind](hb, rig, source, name, *rest)
        else:
            both(hb, rig, source, name)
        print("DUAL", name, bpy.data.actions[name].frame_range[1], flush=True)
    if "previas" in opts:
        body.hide_viewport = False
        previews(rig, names, opts["previas"])
    if args[0] == "-":
        return
    for action in list(bpy.data.actions):
        if action.name not in names or action.name.startswith("_"):
            bpy.data.actions.remove(action)
    mesh = bpy.data.meshes.new("AnimationCarrier")
    mesh.from_pydata([(0, 0, 0), (0.001, 0, 0), (0, 0.001, 0)], [], [(0, 1, 2)])
    body.data = mesh
    body.vertex_groups.clear()
    body.vertex_groups.new(name="hips").add([0, 1, 2], 1.0, "REPLACE")
    hb.stop(rig)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in (rig, body):
        obj.hide_set(False)
        obj.hide_viewport = False
        obj.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=args[0], export_format="GLB", use_selection=True, export_yup=True, export_skins=True,
        export_def_bones=False, export_animations=True, export_animation_mode="ACTIONS", export_materials="NONE")
    print("DUAL_EXPORT", args[0])


if __name__ == "__main__":
    main()

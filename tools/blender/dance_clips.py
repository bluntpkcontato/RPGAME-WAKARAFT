"""Danças do herói (tecla O): as feitas aqui, quadro a quadro, e as do Mixamo.

As do Mixamo entram sozinhas: baixar em FBX, "With Skin", 30 fps, com "In Place" quando houver,
e pôr em docs/art/hero_creator/mixamo/dances. "Hip Hop Dancing.fbx" vira o clipe
"Dance_Hip_Hop_Dancing" e aparece no menu (scripts/game/emotes.gd lista os Dance_*).

blender -b -P tools/blender/dance_clips.py -- saida.glb [previas=pasta] [so=Nome,Nome]
"""
import importlib.util
import math
from pathlib import Path

import bpy
from mathutils import Matrix, Quaternion, Vector

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("dual", HERE / "dual_clips.py")
dual = importlib.util.module_from_spec(spec)
spec.loader.exec_module(dual)

BEAT = 15                       # quadros por tempo da música: 120 bpm a 30 fps
FOOT_X = 0.145
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))     # esquerda, costas, cima


def wave(b, period=2.0, late=0.0):
    return math.sin(2 * math.pi * (b - late) / period)


def snap(b, poses, hold=0.7):
    """Pula de pose em pose, uma por tempo: parado em `hold` do tempo, troca no resto."""
    i = int(b) % len(poses)
    k = max(0.0, (b % 1.0 - hold) / (1.0 - hold))
    k = k * k * (3 - 2 * k)
    return [Vector(p).lerp(Vector(q), k) if hasattr(p, "__len__") else p + (q - p) * k
            for p, q in zip(poses[i], poses[(i + 1) % len(poses)])]


# Cada dança recebe o tempo b (em batidas) e devolve só o que sai do normal:
#   hip (x, y, z), turn/tilt/pitch do quadril, chest (giro, lado, frente), head (giro, lado, frente),
#   arm_l/arm_r (direção do braço, direção do antebraço), foot_l/foot_r (x, y, altura), spin, fist
def passinho(b):
    side = wave(b, 4, 0) * 1.35
    side = max(-1, min(1, side))
    dip = 0.035 + 0.03 * (0.5 + 0.5 * math.cos(2 * math.pi * b))
    out = {"hip": (0.11 * side, 0, -dip), "tilt": 5 * side, "turn": 8 * wave(b, 4),
           "chest": (-14 * wave(b, 4), -7 * side, 4), "head": (8 * wave(b, 4), 5 * side, 5 * math.cos(2 * math.pi * b))}
    tap = max(0.0, math.sin(math.pi * (b % 2.0)))
    first = b % 4 < 2
    for s, sg, mine in (("l", 1, not first), ("r", -1, first)):
        k = tap if mine else 0.0
        out["foot_" + s] = (sg * (0.09 - 0.13 * k), -0.07 * k, 0.085 * k)
        sw = wave(b, 2) * sg
        out["arm_" + s] = ((sg * 0.55, -0.35 * sw + 0.1, -0.85), (sg * (0.15 - 0.25 * sw), -0.8, 0.35 + 0.35 * sw))
    return out


ROBO = [      # braço e. | antebraço e. | braço d. | antebraço d. | giro do peito | giro da cabeça | lado
    ((1, 0, 0), (0, -0.15, 1), (-1, 0, 0), (0, -0.15, -1), 0, 0, 0),
    ((1, 0, 0), (0, -0.15, -1), (-1, 0, 0), (0, -0.15, 1), 0, 38, 0),
    ((0.35, 0, -1), (0, -1, 0.02), (-0.35, 0, -1), (0, -1, 0.02), 26, 26, 6),
    ((0.35, 0, -1), (0, -1, 0.9), (-0.35, 0, -1), (0, -1, -0.5), -26, -26, -6),
    ((1, 0, 0), (0, -1, 0), (-0.35, 0, -1), (0, -1, 0.02), -26, 20, -6),
    ((0.35, 0, -1), (0, -1, 0.02), (-1, 0, 0), (0, -1, 0), 26, -20, 6),
    ((1, 0, 0.05), (1, 0, 0.05), (-1, 0, 0.05), (-1, 0, 0.05), 0, 0, 0),
    ((1, 0, 0), (0, -0.15, 1), (-1, 0, 0), (0, -0.15, 1), 0, -38, 0),
]


def robo(b):
    la, lf, ra, rf, turn, head, lean = snap(b, ROBO)
    drop = 0.03 + 0.035 * (1 - abs(2 * (b % 1.0) - 1)) * (b % 1.0 > 0.7)
    return {"hip": (0.004 * lean, 0, -drop), "turn": turn * 0.25, "chest": (turn, lean, 0), "head": (head - turn, 0, 0),
            "arm_l": (la, lf), "arm_r": (ra, rf), "foot_l": (0.05, 0, 0), "foot_r": (-0.05, 0, 0), "fist": 0.0}


def gangorra(b):
    """Braços esticados varrendo para um lado e o quadril para o outro."""
    w = max(-1, min(1, 1.5 * wave(b, 2)))
    front = 1 if (b % 4) < 2 else -1       # a cada volta troca o braço que passa pela frente
    front *= min(1, abs(w) * 1.6)
    return {"hip": (-0.12 * w, 0, -0.045 - 0.025 * abs(w)), "tilt": -9 * w, "turn": 6 * w, "chest": (4 * w, 9 * w, 5),
            "head": (0, -6 * w, 2 + 3 * abs(w)),
            "arm_l": ((0.62 * w + 0.22, -0.42 * front, -0.8), (0.68 * w + 0.12, -0.5 * front, -0.72)),
            "arm_r": ((0.62 * w - 0.22, 0.42 * front, -0.8), (0.68 * w - 0.12, 0.5 * front, -0.72)),
            "foot_l": (0.05, 0, 0), "foot_r": (-0.05, 0, 0), "fist": 0.9}


def festa(b):
    """Pula com os braços para cima."""
    air = max(0.0, math.sin(math.pi * (b % 1.0) * 1.35)) if b % 1.0 < 0.741 else 0.0
    land = max(0.0, math.sin(math.pi * ((b % 1.0) - 0.741) / 0.259)) if b % 1.0 >= 0.741 else 0.0
    pump = 0.5 - 0.5 * math.cos(2 * math.pi * b)
    side = wave(b, 4)
    out = {"hip": (0.03 * side, 0, 0.16 * air - 0.03 - 0.08 * land), "turn": 14 * side, "chest": (8 * side, -5 * side, -4 + 9 * land),
           "head": (0, 6 * side, -10 + 14 * land), "fist": 0.95}
    for s, sg in (("l", 1), ("r", -1)):
        out["foot_" + s] = (sg * 0.03, 0.10 * air * (0.6 + 0.4 * sg * side), 0.17 * air)
        out["arm_" + s] = ((sg * (0.75 - 0.35 * pump), -0.25, 0.35 + 0.65 * pump), (sg * (0.1 - 0.05 * pump), -0.2, 1))
    return out


def giro(b):
    """Quatro tempos girando de braços abertos, quatro marcando palma."""
    t = b % 8
    k = min(1, t / 4)
    k = k * k * (3 - 2 * k)
    opened = max(0.0, math.sin(math.pi * min(t, 4) / 4)) ** 0.6 if t < 4 else 0.0
    out = {"spin": 360 * k if t < 4 else 0.0, "fist": 0.1}
    step = wave(b, 2)
    clap = 0.5 + 0.5 * math.cos(2 * math.pi * b)      # mãos juntas em cada tempo cheio
    side = wave(b, 4)
    out["hip"] = (0.07 * side * (1 - opened), 0, -0.04 - 0.02 * clap + 0.03 * opened)
    out["tilt"], out["chest"], out["head"] = 4 * side * (1 - opened), (0, -5 * side * (1 - opened), 3), (0, 6 * side, 4 * clap - 6 * opened)
    for s, sg in (("l", 1), ("r", -1)):
        up = max(0.0, step * sg)
        out["foot_" + s] = (sg * 0.03, -0.03 * up, (0.06 + 0.03 * opened) * up)
        shut = Vector((sg * 0.42, -0.5, -0.6)), Vector((-sg * (0.52 - 0.65 * (1 - clap)), -0.75, 0.45))
        wide = Vector((sg * 1, -0.05, 0.12)), Vector((sg * 0.75, -0.1, 0.65))
        out["arm_" + s] = tuple(a.normalized().lerp(c.normalized(), opened) for a, c in zip(shut, wide))
    return out


def acenar(b):
    """Tchau com a mão direita."""
    w = wave(b, 1)
    return {"hip": (-0.02, 0, -0.01), "tilt": -2, "chest": (6, 3, -2), "head": (0, 5 + 2 * w, -3), "fist": 0.0,
            "arm_r": ((-0.8, -0.3, 0.42), (-0.12 - 0.42 * w, -0.25, 1)), "arm_l": ((0.24, 0.05, -1), (0.16, -0.25, -1))}


JOBS = {
    "Dance_Passinho": ("dance", passinho, 8),
    "Dance_Robo": ("dance", robo, 8),
    "Dance_Gangorra": ("dance", gangorra, 4),
    "Dance_Festa": ("dance", festa, 4),
    "Dance_Giro": ("dance", giro, 8),
    "Dance_Acenar": ("dance", acenar, 2),
}
for path in sorted((HERE.parent.parent / "docs/art/hero_creator/mixamo/dances").glob("*.fbx")):
    JOBS["Dance_" + "_".join(path.stem.split())] = ("mx", "dances/" + path.name, None)


def pose(hb, rig, p):
    hb.reset_pose(rig)
    turn, tilt = p.get("turn", 0), p.get("tilt", 0)
    hb.move(rig, "hips", Vector(p.get("hip", (0, 0, 0))))
    hb.rot(rig, "hips", Z, turn)
    hb.rot(rig, "hips", Y, tilt)
    yaw, side, front = p.get("chest", (0, 0, 0))
    for bone, part in (("spine", 0.45), ("chest", 0.55)):
        hb.rot(rig, bone, Z, (yaw - turn) * part)
        hb.rot(rig, bone, Y, (side - tilt) * part)
        hb.rot(rig, bone, X, front * part)
    yaw, side, front = p.get("head", (0, 0, 0))
    for bone, part in (("neck", 0.4), ("head", 0.6)):
        hb.rot(rig, bone, Z, yaw * part)
        hb.rot(rig, bone, Y, side * part)
        hb.rot(rig, bone, X, front * part)
    face = Matrix.Rotation(math.radians(p.get("chest", (0,))[0]), 3, "Z")      # os braços giram com o peito
    for s, sg in (("l", 1), ("r", -1)):
        upper, fore = p.get("arm_" + s, ((sg * 0.25, 0, -1), (sg * 0.2, -0.2, -1)))
        upper, fore = face @ Vector(upper), face @ Vector(fore)
        if upper.normalized().z > 0.2:          # a clavícula sobe com o braço
            hb.rot(rig, "shoulder." + s, Y, -sg * 16 * upper.normalized().z)
        hb.aim(rig, "upperarm." + s, upper)
        for bone in ("lowerarm", "wrist", "hand"):
            hb.aim(rig, f"{bone}.{s}", fore)
        hb.curl(rig, s, p.get("fist", 0.35), p.get("fist", 0.35) * 0.7)
    feet = {}
    flat = Quaternion()
    for s, sg in (("l", 1), ("r", -1)):
        x, y, z = p.get("foot_" + s, (0, 0, 0))
        toe = Quaternion(X, math.radians(min(1, z / 0.1) * 24))      # no ar a ponta do pé cai
        out = Quaternion(Z, math.radians(sg * 8))
        feet[s] = (Vector((sg * FOOT_X + x, 0.025 + y, rig.data.bones["foot." + s].head_local.z + z)), out @ toe, out @ flat if z < 0.01 else out @ toe)
    hb.solve_legs(rig, feet)
    if p.get("spin"):
        hb.rot(rig, "root", Z, p["spin"])


def dance(hb, rig, make, name, beats):
    frames = beats * BEAT + 1          # o último quadro repete o primeiro: a volta não dá tranco
    for i in range(frames):
        p = make((i / BEAT) % beats)
        pose(hb, rig, p)
        hb.key_all(rig, i + 1)
    dual.finish(rig, name, frames)


dual.JOBS = JOBS
dual.EXTRA["dance"] = dance
dual.GUNS = True
if __name__ == "__main__":
    dual.main()

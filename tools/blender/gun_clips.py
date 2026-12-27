"""Clipes das garruchas e minibestas do Patrulheiro.

O Mixamo não tem duas armas de fogo e o clipe de pistola do KayKit usa uma mão só: aqui o
corpo vem do que o herói já tem (dual_clips.py) e os braços são postos por ângulo.

blender -b -P tools/blender/gun_clips.py -- saida.glb [previas=pasta] [so=Nome,Nome]
"""
import importlib.util
import math
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("dual", HERE / "dual_clips.py")
dual = importlib.util.module_from_spec(spec)
spec.loader.exec_module(dual)

# Pose de um braço em graus: (braço para fora, braço para cima, antebraço para fora, antebraço para cima)
READY = (30, -66, 16, -14)          # armas na altura da cintura
AIM = (24, -20, 5, 2)               # esticado, um pouco aberto: as minibestas não se cruzam
KICK = (28, -14, 8, 34)             # coice
SIDE = (78, -6, 88, 4)
UP = (26, -30, 4, 62)
LOW = (22, -72, -28, -4)            # recolhe junto do peito para carregar
LOAD = (20, -58, -52, 22)

# nome -> (tipo, clipe do corpo, quadros, [(tempo 0..1, direita, esquerda)])
JOBS = {
    "_Idle": ("plant", "Breathing_Idle.fbx"),
    "GunIdle": ("guns", "_Idle", 0, [(0, READY, READY)]),
    "GunShotR": ("guns", "_Idle", 13, [(0, AIM, AIM), (.22, AIM, AIM), (.38, KICK, AIM), (1, AIM, AIM)]),
    "GunShotL": ("guns", "_Idle", 13, [(0, AIM, AIM), (.22, AIM, AIM), (.38, AIM, KICK), (1, AIM, AIM)]),
    "GunVolley": ("guns", "_Idle", 25, [(0, AIM, AIM), (.2, AIM, AIM), (.27, KICK, AIM), (.36, AIM, KICK), (.45, KICK, AIM),
                                        (.54, AIM, KICK), (.63, KICK, AIM), (.72, AIM, KICK), (1, AIM, AIM)]),
    "GunBoth": ("guns", "_Idle", 19, [(0, READY, READY), (.34, AIM, AIM), (.42, AIM, AIM), (.52, KICK, KICK), (.7, KICK, KICK), (1, AIM, AIM)]),
    "GunCross": ("guns", "_Idle", 17, [(0, READY, READY), (.3, SIDE, SIDE), (.75, SIDE, SIDE), (1, READY, READY)]),
    "GunReload": ("guns", "_Idle", 31, [(0, AIM, AIM), (.2, LOW, LOW), (.38, LOAD, LOW), (.55, LOW, LOAD), (.72, LOW, LOW), (.86, UP, UP), (1, READY, READY)]),
    "_Spin": ("kk", "2H_Melee_Attack_Spinning", None),
    "GunSpin": ("guns", "_Spin", 0, [(0, SIDE, SIDE)]),
}


def way(out, up, side):
    out, up = math.radians(out), math.radians(up)
    return Vector((side * math.sin(out) * math.cos(up), -math.cos(out) * math.cos(up), math.sin(up)))   # frente = -Y


def blend(keys, t, index):
    for a, b in zip(keys, keys[1:]):
        if t <= b[0]:
            k = (t - a[0]) / max(b[0] - a[0], 1e-6)
            k = k * k * (3 - 2 * k)
            return [x + (y - x) * k for x, y in zip(a[index], b[index])]
    return list(keys[-1][index])


def guns(hb, rig, base, name, frames, keys):
    """Corpo de `base` (os primeiros `frames` quadros, ou todos) com os braços pelas poses de `keys`,
    presas ao peito: se o tronco gira, as armas giram junto."""
    act = bpy.data.actions[base]
    first, last = (int(x) for x in act.frame_range)
    frames = frames or last - first + 1
    rig.animation_data.action = act
    poses = []
    for i in range(frames):
        bpy.context.scene.frame_set(min(first + i, last))
        poses.append({b.name: b.matrix_basis.copy() for b in rig.pose.bones})
    rig.animation_data.action = None
    chest = rig.pose.bones["upperarm.r"].parent.parent or rig.pose.bones["upperarm.r"].parent
    rest = rig.data.bones[chest.name].matrix_local.to_3x3()
    follow = base != "_Idle"
    for i, pose in enumerate(poses):
        for n, m in pose.items():
            rig.pose.bones[n].matrix_basis = m
        hb.upd()
        turn = chest.matrix.to_3x3() @ rest.inverted() if follow else Matrix.Identity(3)
        if follow:       # só o giro em volta do eixo: as armas ficam na horizontal
            face = turn @ Vector((0, -1, 0))
            turn = Matrix.Rotation(math.atan2(face.x, -face.y), 3, "Z")
        for index, (s, side) in enumerate((("r", -1), ("l", 1)), 1):
            uo, uu, fo, fu = blend(keys, i / max(frames - 1, 1), index)
            for part, out, up in (("upperarm", uo, uu), ("lowerarm", fo, fu), ("hand", fo, fu)):
                pb = rig.pose.bones["%s.%s" % (part, s)]
                y = (turn @ way(out, up, side)).normalized()
                top = Vector((0, 0, 1)) - y * y.z
                x = top.normalized() * side          # polegar para cima
                z = x.cross(y)
                pb.matrix = Matrix.LocRotScale(pb.matrix.translation.copy(), Matrix((x, y, z)).transposed().to_quaternion(), None)
                hb.upd()
        hb.key_all(rig, i + 1)
    dual.finish(rig, name, frames)


dual.JOBS = JOBS
dual.EXTRA["guns"] = guns
dual.GUNS = True
if __name__ == "__main__":
    dual.main()

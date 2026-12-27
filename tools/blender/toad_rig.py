"""Sapo-Espinho do Brejo (marsh_toad): isola o sapo central do FBX do Tripo,
alinha, monta esqueleto (corpo, cabeca, patas dianteiras e traseiras), pesos
suaves e animacoes (idle, walk/pulo, run/salto, windup, attack) e exporta
assets/enemies/models/marsh_toad.glb.

    blender -b -P tools/blender/toad_rig.py
"""
import bpy, bmesh, math, os, pathlib
from mathutils import Vector, Matrix

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = next((ROOT / "docs/art/mobs_3d/toad").glob("*.fbx"))
OUT = ROOT / "assets/enemies/models/marsh_toad.glb"
HEIGHT = 0.72
FPS = 24
V = Vector


def load():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=str(SRC))
    obj = next(o for o in bpy.context.scene.objects if o.type == "MESH")
    obj.name = obj.data.name = "marsh_toad"
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Isola apenas o sapo central do model sheet (entre X=-0.145 e X=0.165)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    to_del = [v for v in bm.verts if v.co.x < -0.145 or v.co.x > 0.165]
    bmesh.ops.delete(bm, geom=to_del, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()

    # Centraliza em X/Y, apoia em Z=0 e escala para HEIGHT
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    cx = (min(xs) + max(xs)) * 0.5
    cy = (min(ys) + max(ys)) * 0.5
    min_z = min(zs)
    s = HEIGHT / max(max(zs) - min_z, 0.001)
    for v in obj.data.vertices:
        v.co.x = (v.co.x - cx) * s
        v.co.y = (v.co.y - cy) * s
        v.co.z = (v.co.z - min_z) * s
    obj.data.update()
    bpy.context.view_layer.update()
    return obj


# Esqueleto do sapo (frente = -Y, cima = +Z, altura = 0.72m)
BONES = {
    "body": ((0.0, 0.08, 0.34), (0.0, -0.08, 0.42), None),
    "head": ((0.0, -0.08, 0.42), (0.0, -0.32, 0.46), "body"),
    "armL": ((0.18, -0.12, 0.32), (0.22, -0.24, 0.04), "body"),
    "armR": ((-0.18, -0.12, 0.32), (-0.22, -0.24, 0.04), "body"),
    "legL": ((0.18, 0.14, 0.28), (0.24, 0.22, 0.04), "body"),
    "legR": ((-0.18, 0.14, 0.28), (-0.24, 0.22, 0.04), "body"),
}


def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (p - (a + ab * t)).length


def build_rig(obj):
    arm_data = bpy.data.armatures.new("ToadRig")
    arm = bpy.data.objects.new("ToadRig", arm_data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    ebones = {}
    for name, (head, tail, parent) in BONES.items():
        eb = arm_data.edit_bones.new(name)
        eb.head = V(head)
        eb.tail = V(tail)
        ebones[name] = eb
    for name, (_, _, parent) in BONES.items():
        if parent:
            ebones[name].parent = ebones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")

    obj.parent = arm
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm

    # Pesos suaves por proximidade + regiao anatomica
    groups = {name: obj.vertex_groups.new(name=name) for name in BONES}
    segs = {name: (V(h), V(t)) for name, (h, t, _) in BONES.items()}
    for v in obj.data.vertices:
        p = v.co
        w = {}
        for name, (a, b) in segs.items():
            d = seg_dist(p, a, b)
            bias = 1.0
            if name == "head" and p.y > -0.05:
                bias = 0.25
            elif name == "armL" and (p.x < 0.04 or p.y > 0.04):
                bias = 0.05
            elif name == "armR" and (p.x > -0.04 or p.y > 0.04):
                bias = 0.05
            elif name == "legL" and (p.x < 0.04 or p.y < -0.04):
                bias = 0.05
            elif name == "legR" and (p.x > -0.04 or p.y < -0.04):
                bias = 0.05
            w[name] = bias / ((d + 0.06) ** 3.2)
        total = sum(w.values())
        for name, val in w.items():
            nw = val / total
            if nw > 0.01:
                groups[name].add([v.index], nw, "REPLACE")
    return arm


def lerp(a, b, t):
    return a + (b - a) * t


def keys(t, table):
    for i in range(len(table) - 1):
        t0, p0 = table[i]
        t1, p1 = table[i + 1]
        if t <= t1 or i == len(table) - 2:
            u = max(0.0, min(1.0, (t - t0) / max(t1 - t0, 1e-6)))
            u = u * u * (3.0 - 2.0 * u)
            out = {}
            for k in set(p0) | set(p1):
                a = p0.get(k, (0.0, 0.0, 0.0))
                b = p1.get(k, (0.0, 0.0, 0.0))
                out[k] = tuple(lerp(a[j], b[j], u) for j in range(3))
            return out
    return {}


def idle(t):
    s = math.sin(t * math.tau)
    s2 = math.sin(t * math.tau * 2.0)
    return {
        "_move": (0.0, 0.0, 0.025 * s),
        "body": (0.04 * s, 0.0, 0.03 * math.sin(t * math.tau * 0.5)),
        "head": (-0.08 * s + 0.03 * s2, 0.0, 0.05 * math.sin(t * math.tau)),
        "armL": (-0.06 * s, 0.04 * s, 0.0),
        "armR": (-0.06 * s, -0.04 * s, 0.0),
        "legL": (0.05 * s, 0.0, 0.0),
        "legR": (0.05 * s, 0.0, 0.0),
    }


def hop_cycle(t, height=0.22, pitch=0.32):
    # Pulo de sapo: agacha -> impulsiona no ar -> aterrissa
    return keys(t, [
        (0.00, {"_move": (0, 0.02, -0.07), "body": (0.14, 0, 0), "head": (-0.12, 0, 0),
                "armL": (-0.28, 0.14, 0), "armR": (-0.28, -0.14, 0),
                "legL": (0.35, 0.10, 0), "legR": (0.35, -0.10, 0)}),
        (0.24, {"_move": (0, -0.04, height * 0.72), "body": (-pitch, 0, 0), "head": (0.12, 0, 0),
                "armL": (0.42, 0.06, 0), "armR": (0.42, -0.06, 0),
                "legL": (-0.68, 0.05, 0), "legR": (-0.68, -0.05, 0)}),
        (0.52, {"_move": (0, -0.06, height), "body": (0.08, 0, 0), "head": (-0.06, 0, 0),
                "armL": (0.55, 0.05, 0), "armR": (0.55, -0.05, 0),
                "legL": (-0.52, 0.06, 0), "legR": (-0.52, -0.06, 0)}),
        (0.76, {"_move": (0, 0.01, -0.09), "body": (0.20, 0, 0), "head": (-0.18, 0, 0),
                "armL": (-0.36, 0.18, 0), "armR": (-0.36, -0.18, 0),
                "legL": (0.42, 0.12, 0), "legR": (0.42, -0.12, 0)}),
        (1.00, {"_move": (0, 0.02, -0.07), "body": (0.14, 0, 0), "head": (-0.12, 0, 0),
                "armL": (-0.28, 0.14, 0), "armR": (-0.28, -0.14, 0),
                "legL": (0.35, 0.10, 0), "legR": (0.35, -0.10, 0)}),
    ])


def walk(t):
    return hop_cycle(t, height=0.18, pitch=0.26)


def run(t):
    return hop_cycle(t, height=0.30, pitch=0.40)


def windup(t):
    # Agacha fundo estufando a cabeca para tras antes do cuspe/bote
    return keys(t, [
        (0.0, {}),
        (0.65, {"_move": (0, 0.08, -0.12), "body": (0.26, 0, 0), "head": (-0.42, 0, 0),
                "armL": (-0.45, 0.22, 0), "armR": (-0.45, -0.22, 0),
                "legL": (0.52, 0.16, 0), "legR": (0.52, -0.16, 0)}),
        (1.0, {"_move": (0, 0.10, -0.14), "body": (0.30, 0, 0), "head": (-0.50, 0, 0),
               "armL": (-0.52, 0.25, 0), "armR": (-0.52, -0.25, 0),
               "legL": (0.58, 0.18, 0), "legR": (0.58, -0.18, 0)}),
    ])


def attack(t):
    # Bote/cuspe violento para frente e retorno
    return keys(t, [
        (0.00, {"_move": (0, 0.10, -0.14), "body": (0.30, 0, 0), "head": (-0.50, 0, 0),
                "armL": (-0.52, 0.25, 0), "armR": (-0.52, -0.25, 0),
                "legL": (0.58, 0.18, 0), "legR": (0.58, -0.18, 0)}),
        (0.24, {"_move": (0, -0.22, 0.14), "body": (-0.34, 0, 0), "head": (0.48, 0, 0),
                "armL": (0.58, 0.10, 0), "armR": (0.58, -0.10, 0),
                "legL": (-0.65, 0.08, 0), "legR": (-0.65, -0.08, 0)}),
        (0.55, {"_move": (0, -0.06, -0.06), "body": (0.14, 0, 0), "head": (-0.12, 0, 0),
                "armL": (-0.20, 0.12, 0), "armR": (-0.20, -0.12, 0),
                "legL": (0.24, 0.08, 0), "legR": (0.24, -0.08, 0)}),
        (1.00, {}),
    ])


ANIMS = {
    "idle": (idle, 2.4),
    "walk": (walk, 0.75),
    "run": (run, 0.55),
    "windup": (windup, 0.70),
    "attack": (attack, 0.75),
}


def animate(arm):
    arm.animation_data_create()
    bpy.context.scene.render.fps = FPS
    for name, (fn, seconds) in ANIMS.items():
        frames = round(seconds * FPS)
        action = bpy.data.actions.new(name)
        arm.animation_data.action = action
        for f in range(frames + 1):
            pose = fn(f / frames)
            for pb in arm.pose.bones:
                rest = pb.bone.matrix_local.to_3x3()
                rx, ry, rz = pose.get(pb.name, (0.0, 0.0, 0.0))
                world = Matrix.Rotation(rz, 3, "Z") @ Matrix.Rotation(ry, 3, "Y") @ Matrix.Rotation(rx, 3, "X")
                pb.rotation_mode = "QUATERNION"
                pb.rotation_quaternion = (rest.inverted() @ world @ rest).to_quaternion()
                pb.keyframe_insert("rotation_quaternion", frame=f)
                if pb.name == "body":
                    move = V(pose.get("_move", (0.0, 0.0, 0.0)))
                    pb.location = rest.inverted() @ move
                    pb.keyframe_insert("location", frame=f)
        track = arm.animation_data.nla_tracks.new()
        track.name = name
        track.strips.new(name, 0, action).name = name
        arm.animation_data.action = None


def main():
    obj = load()
    arm = build_rig(obj)
    animate(arm)
    bpy.ops.export_scene.gltf(
        filepath=str(OUT),
        export_format="GLB",
        export_animation_mode="NLA_TRACKS",
        export_yup=True,
        export_image_format="JPEG",
    )
    print("OK", OUT, len(obj.data.polygons), "faces", list(ANIMS.keys()))


if __name__ == "__main__":
    main()

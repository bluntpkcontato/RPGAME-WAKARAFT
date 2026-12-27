"""Peças comuns dos mobs de gelo modelados em código (frost_yeti, frost_walrus, frost_owl).

Frente = -Y, esquerda = +X, metros. A malha vem do construtor da aranha (spider_rig.Mesh):
tubos, bolhas e espinhos com cor de vértice e pesos.
"""
import bpy, math, sys, pathlib
from mathutils import Vector as V, Matrix
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import quadruped_rig as Q
from spider_rig import Mesh, hexc, mixc, sm

TAU = math.tau


def spline(pts, n):
    """Curva suave (Catmull-Rom) por pontos de qualquer dimensão, com n amostras."""
    out, last = [], len(pts) - 1
    for i in range(n):
        x = i / (n - 1) * last
        k = min(int(x), last - 1)
        t = x - k
        p = [pts[max(0, min(last, k + j))] for j in (-1, 0, 1, 2)]
        out.append(tuple(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3) for a, b, c, d in zip(*p)))
    return out


def loft(m, rows, sides, color, weight):
    """Corpo por seções ovais: rows = (y, z, meia largura, meia altura, inclinação)."""
    P, C, W, F = [], [], [], []
    n = len(rows)
    for i, (y, z, a, b, tilt) in enumerate(rows):
        for k in range(sides):
            t = TAU * k / sides
            up = math.sin(t) * b
            p = V((math.cos(t) * a, y - up * math.sin(tilt), z + up * math.cos(tilt)))
            P.append(p); C.append(color(i / (n - 1), t, p)); W.append(weight(i / (n - 1), t, p))
    for i in range(n - 1):
        for k in range(sides):
            j = (k + 1) % sides
            F.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
    for i in (0, n - 1):
        F.append(tuple(i * sides + k for k in range(sides)))
    m.add(P, F, C, W)


def bend(bones, pose, move=(0, 0, 0), ik=None, shift=None):
    """Cinemática simples: pose = {osso: (x, y, z)}. ik = {(a, b): alvo da ponta de b}.
    shift = {osso: deslocamento} para peças soltas, no espaço do osso pai."""
    D, P = {}, {}
    for n, (head, tail, parent) in bones.items():
        r = Q.rot(*pose.get(n, (0, 0, 0)))
        if parent is None:
            D[n], P[n] = r, head + V(move)
        else:
            D[n], P[n] = D[parent] @ r, P[parent] + D[parent] @ (head - bones[parent][0] + V((shift or {}).get(n, (0, 0, 0))))
        for (a, b, pole), goal in (ik or {}).items():
            if n == b:
                p0, l1, l2 = P[a], (bones[a][1] - bones[a][0]), (bones[b][1] - bones[b][0])
                d = V(goal) - p0
                L = max(abs(l1.length - l2.length) * 1.05, min(d.length, (l1.length + l2.length) * .995))
                d.normalize()
                x = (l1.length ** 2 - l2.length ** 2 + L * L) / (2 * L)
                h = math.sqrt(max(l1.length ** 2 - x * x, 1e-6))
                side = (V(pole) - d * V(pole).dot(d)).normalized()
                mid = p0 + d * x + side * h
                D[a] = l1.rotation_difference(mid - p0).to_matrix()
                P[b] = mid
                D[b] = l2.rotation_difference(p0 + d * L - mid).to_matrix()
    return D, P


def tuft(m, at, way, length, r, root, tip, ws, droop=V((0, 0, 0)), sides=4):
    """Mecha de pelo: raiz fina enterrada, barriga cheia e ponta afiada."""
    d = way.normalized()
    pts = [at - d * r * 1.2, at + d * length * .22, at + d * length * .6 + droop * length * .2, at + d * length + droop * length * .5]
    m.tube(pts, [r * .15, r, r * .62, r * .04], sides, lambda u, t: mixc(root, tip, u * 1.1 + t * .15), lambda u: ws, cap=False)


def attach(obj, arm):
    obj.parent = arm
    obj.modifiers.new("Armature", "ARMATURE").object = arm


def sheet(arm, clips, folder, name, at, size, walk_dirs=((1, -.5, .35),), only=()):
    """Fotos paradas em 4 vistas e 8 quadros de cada clipe."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light, sc.display.shading.color_type = "STUDIO", "VERTEX"
    sc.display.shading.show_cavity = True
    sc.view_settings.view_transform = "Standard"
    sc.world = bpy.data.worlds.new("w")
    sc.world.color = (.13, .17, .22)
    me = bpy.data.meshes.new("chao")
    me.from_pydata([(-4, -4, -.01), (4, -4, -.01), (4, 4, -.01), (-4, 4, -.01)], [], [(0, 1, 2, 3)])
    col = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    for c in col.data:
        c.color = (.30, .36, .42, 1)
    sc.collection.objects.link(bpy.data.objects.new("chao", me))
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type, cam.data.ortho_scale = "ORTHO", size

    def shot(d, path):
        d = V(d).normalized()
        cam.location = V(at) + d * 15
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = path
        bpy.ops.render.render(write_still=True)

    arm.animation_data.use_nla = False
    rest = arm.animation_data.nla_tracks["idle"].strips[0].action
    arm.animation_data.action, arm.animation_data.action_slot = rest, rest.slots[0]
    sc.frame_set(0)
    sc.render.resolution_x = sc.render.resolution_y = 620
    for i, d in enumerate(((0, -1, .08), (1, 0, .06), (.6, -.8, .5), (-.6, .8, .7))):
        shot(d, f"{folder}/{name}_v{i}.png")
    sc.render.resolution_x = sc.render.resolution_y = 260
    for tr in arm.animation_data.nla_tracks:
        if only and tr.name not in only:
            continue
        act = tr.strips[0].action
        arm.animation_data.action = act
        arm.animation_data.action_slot = act.slots[0]
        for i in range(8):
            u = i / (8 if clips[tr.name][2] else 7) * act.frame_range[1]
            sc.frame_set(int(u), subframe=u % 1)
            shot(walk_dirs[0], f"{folder}/{name}_{tr.name}_x_{i}.png")

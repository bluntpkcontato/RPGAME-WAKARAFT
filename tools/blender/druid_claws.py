"""Garras do Druida: um par de manoplas com lâminas, uma em cada mão (5 modelos).

    blender -b -P tools/blender/druid_claws.py                        # exporta os GLB
    blender -b -P tools/blender/druid_claws.py -- --preview <pasta>   # vistas com o punho dentro
    blender -b -P tools/blender/druid_claws.py -- --icons             # ícones 128 px
    (um id no fim faz só aquela garra)

Convenção (mão direita; a esquerda é o espelho em Y): origem no meio do punho fechado,
+X = para onde os dedos apontam, +Y = lado do polegar, +Z = costas da mão.
Punho medido em grip_hand_r.glb: X -0,121 a 0,061, Y -0,062 a 0,068, Z -0,074 a 0,064.
A placa pousa nas costas da mão e a correia dá a volta no punho: nada pode entrar nele.
Textura e primitivas: new_weapons.py. O jogo prende em created_hero_visual.gd (_build_claws).
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import new_weapons as nw
from new_weapons import V, X, Y, Z, rot_y, rot_z, translate, curve, along_path

BACK = 0.066          # costas da mão
ON_BACK = translate(0, 0, 0)


FIST = []             # arestas do punho no espaço da garra (load_fist)


def load_fist():
    bpy = nw.bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(nw.ROOT, "assets", "characters", "hero", "grip_hand_r.glb"))
    for ob in bpy.data.objects:
        if ob.type == "MESH":
            pts = [ob.matrix_world @ v.co for v in ob.data.vertices]
            pts = [(p.z - 0.072, -(p.x - 0.005), -p.y + 0.012) for p in pts]
            FIST.extend((pts[a], pts[b]) for a, b in (e.vertices for e in ob.data.edges))


def contour(x, half, gap, sides=18):
    """Volta do punho entre x-half e x+half, afastada gap da pele: [(ponto, normal)]."""
    cut = []
    for at in (x - half, x, x + half):
        for a, b in FIST:
            if (a[0] - at) * (b[0] - at) < 0:
                t = (at - a[0]) / (b[0] - a[0])
                cut.append((a[1] + t * (b[1] - a[1]), a[2] + t * (b[2] - a[2])))
    # casca convexa pela função de apoio: cada ponto é o encontro de duas tangentes vizinhas
    reach = lambda a: max(p[0] * math.cos(a) + p[1] * math.sin(a) for p in cut) + gap
    out = []
    for k in range(sides):
        a, b = math.tau * (k - 0.5) / sides, math.tau * (k + 0.5) / sides
        ha, hb, d = reach(a), reach(b), math.sin(b - a)
        mid = math.tau * k / sides
        out.append((V(x, (ha * math.sin(b) - hb * math.sin(a)) / d, (hb * math.cos(a) - ha * math.cos(b)) / d), V(0, math.cos(mid), math.sin(mid))))
    return out


def band(b, x, key, wide=0.013, gap=0.0, thick=0.0055, glow=False):
    """Correia justa em volta do punho, na altura x."""
    pts = [p for p, _n in contour(x, wide * 0.7, thick * 0.7 + 0.001 + gap)]
    b.sweep(pts, [(wide, thick)] * len(pts), key, 4, hint=X, closed=True, phase=math.pi / 4, glow=glow)


def cuff(b, key, trim, bar):
    """Pulseira justa sobre a junta do pulso (é onde o antebraço dobra) e o cabo que a mão segura."""
    band(b, CUFF, key, 0.0125, thick=0.0060)
    for x in (CUFF - 0.009, CUFF + 0.009):
        band(b, x, trim, 0.0050, 0.0015, 0.0065)
    b.lathe([(-0.060, 0.0), (-0.060, 0.021), (-0.052, 0.018), (0.058, 0.018), (0.066, 0.021), (0.066, 0.0)], bar, 8)


CUFF = -0.080


def back_plate(b, key, rim, outline=None, lift=0.0, thick=0.017, bevel=0.14):
    """Placa sobre as costas da mão, com a borda embaixo."""
    outline = outline or [(-0.078, -0.040), (-0.056, -0.052), (0.020, -0.056), (0.050, -0.040), (0.058, 0.004), (0.050, 0.048), (0.020, 0.062), (-0.056, 0.056), (-0.078, 0.044)]
    z = BACK + lift
    b.extrude([(x * 1.06, y * 1.08) for x, y in outline], z - 0.008, z + thick * 0.45, rim, bevel=0.06)
    b.extrude(outline, z, z + thick, key, bevel=bevel)


def claw(b, y, key, root=0.012, tip=0.345, thin=0.0085, wide=0.030, hook=0.075, splay=0.0, z=None, glow=False, edge=None, belly=1.0):
    """Lâmina curva: nasce sobre os nós dos dedos, sobe um pouco e desce em gancho para a palma."""
    z = BACK + 0.012 if z is None else z
    span = tip - root
    pts = curve([V(root, y, z), V(root + span * 0.30, y + splay * 0.30, z + 0.016), V(root + span * 0.66, y + splay * 0.70, z - 0.004), V(tip, y + splay, z - hook)], 4)
    w = along_path(pts, [0, 0.18, 0.55, 0.85, 1], [wide * 0.78, wide, wide * 0.80 * belly, wide * 0.40, 0])
    t = along_path(pts, [0, 0.18, 0.7, 1], [thin * 1.25, thin * 1.15, thin * 0.75, 0])
    b.sweep(pts, list(zip(t, w)), key, 4, hint=Y, glow=glow)
    if edge:       # fio aceso por dentro da curva
        low = [p + V(0, 0, -ww * 0.72) for p, ww in zip(pts[2:-1], w[2:-1])] + [pts[-1] + V(-0.004, 0, 0)]
        b.sweep(low, [(tt * 0.62, max(ww * 0.34, 0.0015)) for tt, ww in zip(t[2:-1], w[2:-1])] + [(0, 0)], edge, 4, hint=Y, glow=True)
    return pts


def socket(b, y, key, x=0.016, r=0.019, long=0.040, z=None):
    """Encaixe de onde a lâmina sai."""
    z = BACK + 0.013 if z is None else z
    b.lathe([(-long * 0.5, r * 0.80), (-long * 0.2, r), (long * 0.35, r * 0.96), (long * 0.5, r * 0.74)], key, 6, translate(x, y, z) @ rot_z(-90))


def stone(b, x, y, r, h, key, bezel, sides=8):
    z = BACK + 0.016
    b.lathe([(-0.004, r * 1.30), (0.004, r * 1.34), (0.009, r * 1.05)], bezel, sides, translate(x, y, z) @ nw.rot_x(90))
    b.lathe([(0.002, r), (h * 0.55, r * 0.78), (h, 0)], key, sides, translate(x, y, z) @ nw.rot_x(90), glow=True)


# --- Garras de Raiz (as do começo): galho torcido, cipó, folhas e semente acesa ---------------

def pal_root(a):
    a.add("wood", [(0, "#4a2f1c"), (0.5, "#86592f"), (1, "#c08d50")], "wood", rim=0.2)
    a.add("wood_d", [(0, "#2f1d11"), (1, "#694426")], "wood", rim=0.2)
    a.add("claw", [(0, "#b98a52"), (0.45, "#e3c692"), (1, "#fff3d2")], "bone", rim=0.15)
    a.add("vine", [(0, "#38561f"), (0.6, "#639136"), (1, "#9cc75a")], "leather", rim=0.2)
    a.add("leaf", [(0, "#3f7a2a"), (0.6, "#6fb23f"), (1, "#b2e070")], rim=0.1)
    a.add("seed", [(0, "#3fe07a"), (0.6, "#8dffa6"), (1, "#eafff0")], "glow")


def leaf_on(b, at, yaw, size, key="leaf"):
    pts = [(0, 0), (size * 0.35, size * 0.26), (size * 0.72, size * 0.20), (size, 0), (size * 0.72, -size * 0.20), (size * 0.35, -size * 0.26)]
    b.extrude(pts, -0.003, 0.003, key, bevel=0.22, xf=translate(*at) @ rot_z(yaw) @ rot_y(-22))


def build_root(b):
    cuff(b, "wood", "vine", "wood_d")
    back_plate(b, "wood", "wood_d")
    for y, tip, splay in ((-0.040, 0.300, -0.016), (0.003, 0.335, 0.0), (0.046, 0.305, 0.016)):
        # raiz que sai da munhequeira, passa pela placa e vira garra
        b.sweep(curve([V(-0.080, y * 0.80, BACK + 0.006), V(-0.050, y * 0.92, BACK + 0.022), V(0.004, y, BACK + 0.018), V(0.034, y, BACK + 0.014)], 3),
                [(r, r) for r in along_path(curve([V(0, 0), V(1, 0), V(2, 0), V(3, 0)], 3), [0, 0.5, 1], [0.010, 0.015, 0.020])], "wood_d", 6, hint=Y)
        claw(b, y, "claw", tip=tip, splay=splay, edge="seed")
    band(b, -0.052, "vine")
    band(b, -0.036, "vine")
    stone(b, -0.046, 0.003, 0.016, 0.018, "seed", "wood")
    leaf_on(b, (-0.062, 0.052, BACK + 0.016), 78, 0.056)
    leaf_on(b, (-0.050, 0.054, BACK + 0.012), 112, 0.046)


# --- Garras de Presa: couro, corda vermelha e quatro presas de lobo ----------------------------

def pal_fang(a):
    a.add("leather", [(0, "#3c2418"), (0.5, "#704528"), (1, "#a8713f")], "leather", rim=0.25)
    a.add("leather_d", [(0, "#24150e"), (1, "#533320")], "leather", rim=0.2)
    a.add("fang", [(0, "#b7a27c"), (0.4, "#eadcb8"), (1, "#fffbee")], "bone", rim=0.18)
    a.add("cord", [(0, "#7a1d18"), (0.6, "#b93a2b"), (1, "#e56f52")], "cloth", rim=0.15)
    a.add("fur", [(0, "#6d6a68"), (0.6, "#a9a5a0"), (1, "#e8e4dc")], "bone", noise=0.8)
    a.add("amber", [(0, "#ff9a2a"), (0.6, "#ffc860"), (1, "#fff3c4")], "glow")


def build_fang(b):
    cuff(b, "leather", "cord", "leather_d")
    for p, n in contour(CUFF, 0.008, 0.006, 14):       # gola de pelo; nas costas não, que o antebraço dobra para lá
        if n.z < 0.45:
            b.cone(p, p + n * 0.026 + V(-0.016, 0, 0), 0.012, "fur", 4)
    back_plate(b, "leather", "leather_d")
    for y, tip, splay in ((-0.045, 0.285, -0.022), (-0.014, 0.325, -0.007), (0.020, 0.330, 0.007), (0.052, 0.290, 0.022)):
        claw(b, y, "fang", root=-0.010, tip=tip, splay=splay, wide=0.027, thin=0.0100, hook=0.088)
        socket(b, y, "cord", x=0.022, r=0.018, long=0.020)
        socket(b, y, "leather_d", x=0.002, r=0.019, long=0.022)
    band(b, -0.040, "cord", 0.011)
    band(b, -0.058, "leather_d", 0.011)
    stone(b, -0.050, 0.003, 0.015, 0.015, "amber", "fang", 6)


# --- Garras Peçonhentas: carapaça roxa e lâminas verdes que pingam ------------------------------

def pal_venom(a):
    a.add("shell", [(0, "#21142e"), (0.5, "#4a2c66"), (1, "#8a5fb0")], rim=0.2, hi="l")
    a.add("shell_d", [(0, "#120b1a"), (1, "#36204a")], rim=0.2)
    a.add("blade", [(0, "#1d5a2c"), (0.5, "#3f9f43"), (1, "#a6e868")], rim=0.12, hi="l")
    a.add("spike", [(0, "#5a3f78"), (1, "#c9a6e6")], "bone", rim=0.1)
    a.add("ooze", [(0, "#7dff3a"), (0.6, "#b8ff70"), (1, "#f4ffd8")], "glow")


def build_venom(b):
    cuff(b, "shell", "shell_d", "shell_d")
    # três placas de carapaça, uma por cima da outra
    for i, (x0, x1, w) in enumerate(((-0.080, -0.036, 0.052), (-0.058, 0.006, 0.058), (-0.016, 0.054, 0.056))):
        z = BACK + 0.001 + 0.004 * i
        b.extrude([(x0, -w * 0.7), (x1 - 0.014, -w), (x1, -w * 0.45), (x1 - 0.010, 0.003), (x1, w * 0.55), (x1 - 0.014, w + 0.006), (x0, w * 0.75)],
                  z - 0.006, z + 0.016, "shell", "shell_d", bevel=0.16)
    for y, tip, splay in ((-0.042, 0.310, -0.024), (0.003, 0.350, 0.0), (0.048, 0.315, 0.024)):
        claw(b, y, "blade", tip=tip, splay=splay, wide=0.032, thin=0.0080, hook=0.100, edge="ooze")
        socket(b, y, "shell_d", x=0.022, r=0.021, long=0.034)
    for y, s in ((-0.050, -1), (0.058, 1)):       # espinhos de lado
        for x in (-0.062, -0.034):
            b.cone(V(x, y, BACK - 0.004), V(x - 0.022, y + s * 0.034, BACK + 0.016), 0.010, "spike", 5)
    for x, r in ((-0.060, 0.009), (-0.024, 0.012)):
        stone(b, x, 0.003, r, 0.014, "ooze", "shell_d", 6)
    band(b, -0.046, "shell_d", 0.014)


# --- Garras Glaciais: aço azul e lascas de gelo -------------------------------------------------

def pal_frost(a):
    a.add("steel", [(0, "#33507a"), (0.5, "#6f97c4"), (1, "#d8ecfb")], rim=0.12, hi="l")
    a.add("steel_d", [(0, "#1b2b46"), (1, "#476795")], rim=0.2)
    a.add("silver", [(0, "#7f95ab"), (0.5, "#c3d3e2"), (1, "#ffffff")], rim=0.1)
    a.add("ice", [(0, "#4fb4ea"), (0.5, "#9be2ff"), (1, "#f2fdff")], "facet")
    a.add("glow", [(0, "#58d4ff"), (0.6, "#a6f0ff"), (1, "#ffffff")], "glow")


def build_frost(b):
    cuff(b, "steel", "silver", "steel_d")
    back_plate(b, "steel", "silver", [(-0.078, -0.036), (-0.050, -0.056), (0.030, -0.058), (0.056, -0.030), (0.046, 0.004), (0.056, 0.038), (0.030, 0.064), (-0.050, 0.062), (-0.078, 0.042)])
    for y, tip, splay in ((-0.042, 0.315, -0.012), (0.003, 0.360, 0.0), (0.048, 0.320, 0.012)):
        claw(b, y, "ice", tip=tip, splay=splay, wide=0.034, thin=0.0110, hook=0.058, edge="glow")
        socket(b, y, "silver", x=0.020, r=0.022, long=0.036)
    # cristais que brotam da placa para trás
    for x, y, lx, ly, h, r in ((-0.056, -0.030, -0.006, -0.022, 0.048, 0.011), (-0.060, 0.004, -0.008, 0.0, 0.062, 0.013), (-0.056, 0.038, -0.006, 0.024, 0.046, 0.011)):
        base = V(x, y, BACK + 0.008)
        end = base + V(lx, ly, h)
        b.sweep([base, base.lerp(end, 0.62), end], [(r, r), (r * 0.9, r * 0.9), (0, 0)], "ice", 5, hint=Y)
    stone(b, -0.028, 0.003, 0.015, 0.018, "glow", "silver", 6)
    band(b, -0.048, "steel_d", 0.014)


# --- Garras do Dragão: escamas negras, ouro e lâminas em brasa ----------------------------------

def pal_dragon(a):
    a.add("scale", [(0, "#2a0d10"), (0.5, "#6e1c1e"), (1, "#b8443a")], rim=0.25, hi="l")
    a.add("scale_d", [(0, "#130708"), (1, "#3f1416")], rim=0.2)
    a.add("gold", [(0, "#8a5312"), (0.4, "#d6952a"), (0.8, "#ffd05a"), (1, "#fff0ae")], rim=0.1, hi="l")
    a.add("talon", [(0, "#17110f"), (0.5, "#43332c"), (1, "#94796a")], "stone", rim=0.12, hi="l")
    a.add("ember", [(0, "#ff5a14"), (0.55, "#ffa02e"), (1, "#fff0b0")], "glow")


def build_dragon(b):
    cuff(b, "scale", "gold", "scale_d")
    back_plate(b, "scale_d", "gold")
    for row, (x, count) in enumerate(((-0.060, 3), (-0.042, 4), (-0.024, 3), (-0.006, 4))):      # escamas em fileiras
        for k in range(count):
            y = 0.003 + (k - (count - 1) / 2) * 0.027
            z = BACK + 0.014 + 0.001 * row
            b.extrude([(x - 0.014, y - 0.012), (x + 0.008, y - 0.013), (x + 0.022, y), (x + 0.008, y + 0.013), (x - 0.014, y + 0.012)], z, z + 0.010, "scale", bevel=0.28)
    for y, tip, splay in ((-0.047, 0.315, -0.026), (-0.014, 0.365, -0.008), (0.020, 0.370, 0.008), (0.054, 0.320, 0.026)):
        claw(b, y, "talon", tip=tip, splay=splay, wide=0.034, thin=0.0095, hook=0.098, edge="ember")
        socket(b, y, "gold", x=0.026, r=0.019, long=0.030)
    ring = contour(CUFF, 0.008, 0.004, 18)
    for k, long in ((17, 0.050), (0, 0.062), (10, 0.050), (9, 0.062)):     # esporões dos dois lados do pulso
        p, n = ring[k]
        nw.horn(b, [p, p + n * long * 0.55 + V(-0.008, 0, 0), p + n * long + V(-0.034, 0, 0)], 0.011, "gold")
    band(b, -0.050, "gold", 0.012)
    stone(b, -0.044, 0.003, 0.017, 0.030, "ember", "gold")


CLAWS = {
    "root_claws": (pal_root, build_root, 51),
    "fang_claws": (pal_fang, build_fang, 52),
    "venom_claws": (pal_venom, build_venom, 53),
    "frost_claws": (pal_frost, build_frost, 54),
    "dragon_claws": (pal_dragon, build_dragon, 55),
}


def add_fist():
    """O punho do herói dentro da garra, só para a prévia."""
    bpy = nw.bpy
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(nw.ROOT, "assets", "characters", "hero", "grip_hand_r.glb"))
    skin = bpy.data.materials.new("Pele")
    skin.diffuse_color = (0.80, 0.55, 0.40, 1)
    for ob in set(bpy.data.objects) - before:
        if ob.type != "MESH":
            continue
        to = ob.matrix_world.copy()
        for v in ob.data.vertices:
            p = to @ v.co
            v.co = (p.z - 0.072, -(p.x - 0.005), -p.y + 0.012)
        ob.parent = None
        ob.matrix_world = nw.Matrix.Identity(4)
        ob.data.materials.clear()
        ob.data.materials.append(skin)


def main():
    nw.WEAPONS.update(CLAWS)
    load_fist()
    nw.ART_DIR = os.path.join(nw.ROOT, "docs", "art", "garras_druida")
    for wid in nw.ONLY or list(CLAWS):
        ob = nw.build_weapon(wid)
        if nw.PREVIEW:
            add_fist()
            os.makedirs(nw.PREVIEW, exist_ok=True)
            for view in ("front", "three", "high", "back"):
                nw.render(ob, os.path.join(nw.PREVIEW, "%s_%s.png" % (wid, view)), view, 420)
        elif nw.ICONS:
            nw.render(ob, os.path.join(nw.ICON_DIR, wid + ".png"), "front", 128, True, 45.0)
        else:
            nw.export(ob, wid)


if __name__ == "__main__":
    main()

"""Armas de uma mão do Patrulheiro: duas garruchas e duas minibestas medievais.

    blender -b -P tools/blender/sidearms.py                        # exporta os GLB
    blender -b -P tools/blender/sidearms.py -- --preview <pasta>   # vistas para conferir
    blender -b -P tools/blender/sidearms.py -- --icons             # ícones 128 px
    (um id no fim faz só aquela arma)

Convenção: origem no meio do punho fechado, +X = para onde atira, +Y = cima, Z = espessura.
O jogo segura uma em cada mão (created_hero_visual.gd). Ponta do cano/virote: ver MUZZLE.
Referências do usuário: docs/art/pistolas/referencias/. Textura e primitivas: new_weapons.py.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import new_weapons as nw
from new_weapons import V, X, Y, Z, rot_x, rot_y, rot_z, translate, lerp_table, path_t, scroll

ALONG = rot_z(-90)      # deita o torno: +Y do perfil vira +X
MUZZLE = {"gilded_pistol": (0.50, 0.137), "flare_pistol": (0.40, 0.135), "bronze_handbow": (0.47, 0.142), "briar_handbow": (0.45, 0.142)}


def along(y, z=0.0):
    return translate(0, y, z) @ ALONG


def tube(b, rows, key, sides=8, hint=Z, phase=math.pi / 8, glow=False):
    """rows = [(x, y, raio em Z, raio no plano)]"""
    b.sweep([V(r[0], r[1]) for r in rows], [(r[2], r[3]) for r in rows], key, sides, hint=hint, phase=phase, glow=glow)


def both(fn):
    for s in (1, -1):
        fn(s)


# --- Garrucha ornamentada: cano azul-aço, madeira com arabescos dourados, pederneira -------------

def pal_gilded(a):
    a.add("steel", [(0, "#2a3a63"), (0.45, "#4a68a4"), (0.8, "#8fafdc"), (1, "#d3e5f8")], rim=0.1)
    a.add("steel_d", [(0, "#141b30"), (1, "#3a4c78")], rim=0.2)
    a.add("wood", [(0, "#4a2413"), (0.5, "#86451f"), (1, "#b96a30")], "wood", rim=0.25)
    a.add("gold", [(0, "#9a5a16"), (0.4, "#e0a02f"), (0.8, "#ffd768"), (1, "#fff2b8")], rim=0.1)
    a.add("iron", [(0, "#4b5268"), (0.5, "#8d96ad"), (1, "#d9e0ec")], rim=0.15, hi="l")
    a.add("bore", [(0, "#07080d"), (1, "#10131d")], noise=0.2)
    a.add("flint", [(0, "#3c3a3c"), (1, "#8b8680")], "stone")


def build_gilded(b):
    tube(b, [(-0.092, -0.118, .022, .026), (-0.080, -0.096, .031, .038), (-0.060, -0.058, .029, .034), (-0.036, -0.018, .026, .029),
             (-0.016, 0.028, .027, .032), (0.014, 0.070, .031, .042), (0.070, 0.092, .033, .042), (0.16, 0.100, .031, .034),
             (0.27, 0.104, .029, .030), (0.345, 0.110, .022, .020)], "wood", 8)
    b.lathe([(0.030, 0.030), (0.045, 0.036), (0.19, 0.034), (0.30, 0.030), (0.475, 0.027), (0.480, 0.033), (0.50, 0.033)], "steel", 8, along(0.137), phase=math.pi / 8)
    b.lathe([(0.47, 0.019), (0.5015, 0.019)], "bore", 8, along(0.137), phase=math.pi / 8)
    for x0, x1, r in ((0.050, 0.064, 0.041), (0.072, 0.080, 0.039), (0.300, 0.316, 0.035)):
        b.lathe([(x0, r - .003), (x0 + .003, r), (x1 - .003, r), (x1, r - .003)], "gold", 8, along(0.137), phase=math.pi / 8)
    b.sweep([V(0.300, 0.113), V(0.322, 0.110), V(0.350, 0.111)], [(.028, .026), (.028, .025), (.016, .014)], "gold", 8, hint=Z, phase=math.pi / 8)
    b.lathe([(0.34, 0.006), (0.455, 0.006), (0.458, 0.010), (0.470, 0.008)], "steel_d", 6, along(0.103))
    b.box((0.462, 0.171, 0), (0.030, 0.014, 0.008), "gold", bevel=0.25)
    # ponta do cabo
    b.lathe([(-0.022, 0), (-0.016, .012), (-0.006, .015), (0.0, .030), (0.012, .034), (0.024, .031)], "gold", 8, translate(-0.094, -0.121) @ rot_z(-28))
    # guarda do gatilho e gatilho
    b.sweep([V(0.012, 0.034), V(0.022, 0.010), V(0.050, -0.008), V(0.085, -0.004), V(0.107, 0.020), V(0.112, 0.055), V(0.135, 0.069)],
            [(.011, .006)] * 6 + [(.009, .003)], "gold", 6, hint=Z)
    b.sweep([V(0.052, 0.060), V(0.060, 0.032), V(0.052, 0.012)], [(.007, .006), (.006, .005), (.004, .003)], "iron", 5, hint=Z)

    def side(s):
        plate = [(-0.022, 0.094), (0.002, 0.118), (0.060, 0.122), (0.118, 0.112), (0.150, 0.098), (0.112, 0.082), (0.050, 0.072), (0.0, 0.070)]
        b.extrude(plate, s * 0.026, s * 0.041, "iron", bevel=0.10)
        scroll(b, 0.098, 0.099, 0.013, s * 0.042, "steel_d", 1.1, 180, -1, .0028)
        for px, py in ((0.004, 0.084), (0.120, 0.098)):
            b.lathe([(0.0, .006), (0.005, .005), (0.007, 0)], "gold", 6, translate(px, py, s * 0.038) @ rot_x(90 * s))
        # arabescos da madeira: três caracóis na frente, dois no cabo
        scroll(b, 0.180, 0.100, 0.017, s * 0.0325, "gold", 1.3, 200, -1, tail=(0.140, 0.080))
        scroll(b, 0.222, 0.107, 0.015, s * 0.0315, "gold", 1.2, 160, 1, tail=(0.196, 0.120))
        scroll(b, 0.262, 0.100, 0.014, s * 0.0310, "gold", 1.2, 200, -1, tail=(0.232, 0.088))
        scroll(b, -0.066, -0.076, 0.019, s * 0.0320, "gold", 1.3, 60, 1, tail=(-0.034, -0.040))
        scroll(b, -0.012, 0.058, 0.014, s * 0.0290, "gold", 1.2, 250, -1, tail=(-0.030, 0.012))
        # brasão no cano
        scroll(b, 0.158, 0.141, 0.013, s * 0.0335, "gold", 1.2, 0, 1, .0036, tail=(0.190, 0.130))
        scroll(b, 0.222, 0.141, 0.013, s * 0.0325, "gold", 1.2, 180, -1, .0036, tail=(0.190, 0.130))
        b.gem((0.190, 0.143, s * 0.033), .007, .013, "gold", 4, glow=False)
    both(side)
    # cão com a pedra, para um lado só como nas de verdade
    b.lathe([(-0.006, .016), (0.006, .016)], "iron", 8, translate(0.028, 0.100, 0.047) @ rot_x(90))
    b.sweep([V(0.028, 0.100, .048), V(0.014, 0.130, .046), V(-0.004, 0.158, .034), V(-0.010, 0.186, .020), V(0.008, 0.206, .008), V(0.034, 0.204, 0)],
            [(.009, .013), (.009, .014), (.010, .015), (.010, .014), (.010, .012), (.011, .011)], "iron", 6, hint=Z)
    b.sweep([V(-0.008, 0.184, .020), V(-0.026, 0.206, .016), V(-0.028, 0.230, .012)], [(.008, .009), (.007, .008), (.004, .004)], "iron", 6, hint=Z)
    b.box((0.048, 0.200, 0), (0.024, 0.012, 0.018), "flint", bevel=0.3)
    # fuzil dourado, a peça alta em que a pedra bate
    b.sweep([V(0.098, 0.168), V(0.094, 0.196), V(0.102, 0.224), V(0.122, 0.254)], [(.013, .010), (.015, .009), (.013, .008), (.002, .002)], "gold", 6, hint=Z)
    b.box((0.082, 0.172, 0), (0.050, 0.012, 0.030), "gold", bevel=0.2)


# --- Garrucha de boca larga: laca telha, ouro facetado, cabo azul, faixa com medalhão e penas ----

def pal_flare(a):
    a.add("lacquer", [(0, "#6e2418"), (0.5, "#b5482c"), (1, "#e4825a")], rim=0.15)
    a.add("gold", [(0, "#8a5312"), (0.4, "#d6952a"), (0.8, "#ffd05a"), (1, "#fff0ae")], rim=0.1, hi="l")
    a.add("blue", [(0, "#232c5a"), (0.6, "#44539a"), (1, "#7f91d2")], rim=0.2)
    a.add("sash", [(0, "#26348a"), (1, "#5a72dc")], "cloth", rim=0.15)
    a.add("sash_y", [(0, "#c98a1c"), (1, "#ffdf6a")], "cloth")
    a.add("feather", [(0, "#2f9fae"), (0.5, "#79dcd8"), (1, "#dafff4")], "bone", noise=0.6)
    a.add("bore", [(0, "#120b08"), (1, "#2a1a10")], noise=0.2)


def build_flare(b):
    # cabo azul, facetado, com tiras de ouro
    tube(b, [(-0.058, -0.128, .028, .032), (-0.050, -0.090, .028, .032), (-0.030, -0.030, .026, .029), (-0.010, 0.030, .027, .032), (0.012, 0.078, .031, .042)], "blue", 6, phase=0)
    tube(b, [(0.0, 0.074, .034, .044), (0.050, 0.096, .036, .046), (0.12, 0.100, .036, .040)], "gold", 6, phase=0)
    tube(b, [(0.10, 0.100, .038, .034), (0.20, 0.102, .042, .034), (0.29, 0.104, .048, .036), (0.325, 0.108, .044, .028)], "blue", 6, phase=0)
    b.extrude([(-0.100, -0.150), (-0.020, -0.150), (-0.012, -0.112), (-0.034, -0.120), (-0.050, -0.092), (-0.066, -0.116), (-0.094, -0.104)], -.037, .037, "gold", bevel=0.14)
    b.sweep([V(-0.079, -0.118), V(-0.066, -0.060), V(-0.046, -0.002), V(-0.030, 0.052)], [(.017, .009)] * 4, "gold", 4, hint=Z, phase=math.pi / 4)
    # cano que abre
    b.lathe([(0.020, .034), (0.045, .040), (0.19, .040), (0.28, .047), (0.335, .057)], "lacquer", 8, along(0.135), phase=math.pi / 8)
    b.lathe([(0.325, .056), (0.332, .066), (0.352, .068), (0.362, .076), (0.392, .080), (0.400, .072), (0.4005, .060)], "gold", 8, along(0.135), phase=math.pi / 8)
    b.lathe([(0.33, .058), (0.4020, .058)], "bore", 8, along(0.135), phase=math.pi / 8)
    b.lathe([(0.012, .030), (0.018, .043), (0.040, .044), (0.046, .040)], "gold", 8, along(0.135), phase=math.pi / 8)
    for ang in (90, 210, 330):        # garras de ouro que seguram a boca
        b.sweep([V(0.345, .066), V(0.300, .056), V(0.262, .050), V(0.225, .0415)], [(.016, .008), (.020, .007), (.013, .006), (.001, .001)], "gold", 4,
                hint=Z, phase=math.pi / 4, xf=translate(0, 0.135) @ rot_x(ang - 90))
    b.sweep([V(0.372, .076), V(0.352, .092), V(0.318, .086)], [(.008, .009), (.008, .010), (.004, .004)], "gold", 5, hint=Z, xf=translate(0, 0.135))

    def side(s):
        # friso dourado em onda entre a laca e o azul
        b.sweep([V(0.095, 0.118, s * .040), V(0.150, 0.112, s * .043), V(0.215, 0.124, s * .045), V(0.268, 0.112, s * .051), V(0.330, 0.094, s * .050)],
                [(.006, .008), (.006, .009), (.006, .009), (.006, .009), (.006, .012)], "gold", 4, hint=Z, phase=math.pi / 4)
        b.extrude([(-0.030, 0.052), (-0.014, 0.106), (0.010, 0.086), (0.026, 0.120), (0.046, 0.070), (0.020, 0.040)], s * .030, s * .046, "gold", bevel=0.16)
        b.gem((0.010, 0.078, s * .045), .010, .010, "gold", 4, glow=False)
        # medalhão octogonal com a chama
        c = (0.145, 0.137)
        for r0, z0, z1, key in ((.041, .040, .054, "gold"), (.029, .050, .057, "sash_y")):
            b.extrude([(c[0] + r0 * math.cos(math.radians(22.5 + 45 * i)), c[1] + r0 * math.sin(math.radians(22.5 + 45 * i))) for i in range(8)], s * z0, s * z1, key, "gold", bevel=0.12)
        b.extrude([(c[0], c[1] - .018), (c[0] + .015, c[1] - .004), (c[0] + .010, c[1] + .015), (c[0] + .002, c[1] + .004), (c[0], c[1] + .020), (c[0] - .008, c[1] + .004), (c[0] - .014, c[1] + .012), (c[0] - .014, c[1] - .006)],
                  s * .055, s * .061, "gold")
    both(side)
    # faixa amarrada
    for x0, x1, r, key in ((0.112, 0.150, .0475, "sash"), (0.146, 0.182, .0485, "sash"), (0.140, 0.152, .0500, "sash_y")):
        b.sweep([V(x0, 0.122), V(x1, 0.122)], [(r, r + .018)] * 2, key, 8, hint=Z, phase=math.pi / 8)
    # penas
    for dx, h, lean in ((0.0, .085, -.020), (-0.020, .068, -.045), (0.018, .070, .012)):
        base = V(0.142 + dx, 0.180)
        tip = base + V(lean, h)
        mid = base.lerp(tip, 0.55) + V(-0.010, 0)
        b.sweep([base, mid, tip], [(.004, .007), (.004, .017), (.001, .002)], "feather", 4, hint=Z)
    # dois cães em chama
    b.sweep([V(0.020, 0.150), V(0.008, 0.186), V(0.022, 0.214), V(0.012, 0.246), V(0.034, 0.272)], [(.013, .018), (.012, .016), (.010, .013), (.008, .009), (.001, .002)], "gold", 4, hint=Z)
    b.cone(V(0.016, 0.212), V(-0.016, 0.232), .010, "gold", 4)
    b.sweep([V(0.074, 0.166), V(0.066, 0.190), V(0.084, 0.212)], [(.012, .014), (.010, .011), (.002, .002)], "gold", 4, hint=Z)
    # guarda angulosa
    b.sweep([V(0.014, 0.036), V(0.034, 0.004), V(0.070, -0.010), V(0.112, 0.022), V(0.108, 0.066)], [(.012, .008)] * 5, "gold", 4, hint=Z, phase=math.pi / 4)
    b.sweep([V(0.050, 0.058), V(0.062, 0.034), V(0.054, 0.016)], [(.007, .006), (.006, .006), (.003, .003)], "gold", 5, hint=Z)


# --- Minibestas ----------------------------------------------------------------------------------

def limb(b, rows, key, sides=6, phase=0.0):
    """Braço do arco no plano XZ: rows = [(x, z, raio em Y, raio no plano)], nos dois lados."""
    for s in (1, -1):
        b.sweep([V(r[0], LIMB_Y, s * r[1]) for r in rows], [(r[2], r[3]) for r in rows], key, sides, hint=Y, phase=phase)


LIMB_Y = 0.118


def string(b, tip, nut, key, r=.0042):
    for s in (1, -1):
        b.sweep([V(tip[0], LIMB_Y + .004, s * tip[1]), V(nut[0], nut[1], s * .006)], [(r, r)] * 2, key, 5, hint=Y)


def bolt(b, x0, x1, y, shaft, head):
    b.lathe([(x0, .007), (x1 - .070, .007)], shaft, 6, along(y))
    b.lathe([(x1 - .080, .008), (x1 - .068, .020), (x1 - .046, .015), (x1, 0)], head, 4, along(y))


def pal_bronze(a):
    a.add("wood", [(0, "#4a2320"), (0.5, "#84443a"), (1, "#b5705a")], "wood", rim=0.2)
    a.add("wood_d", [(0, "#331816"), (1, "#6a352c")], "wood", rim=0.2)
    a.add("bronze", [(0, "#8a6222"), (0.4, "#cf9c3c"), (0.8, "#f4d27a"), (1, "#fff0b8")], rim=0.12, hi="l")
    a.add("bronze_d", [(0, "#4f3512"), (1, "#a1742a")], rim=0.15)
    a.add("teal", [(0, "#0c5a5e"), (0.6, "#17989a"), (1, "#56d8cf")], "cloth", rim=0.2)
    a.add("iron", [(0, "#33353f"), (0.5, "#666b7c"), (1, "#b4bccb")], "stone", rim=0.15, noise=0.6)
    a.add("cord", [(0, "#5e2a20"), (1, "#a85c44")], "leather")


def build_bronze(b):
    # cabo com pano turquesa enrolado
    tube(b, [(-0.056, -0.100, .026, .030), (-0.034, -0.040, .024, .027), (-0.012, 0.030, .025, .030), (0.010, 0.074, .030, .040)], "wood", 6)
    for i in range(6):
        t = i / 5
        p = V(-0.050 + .044 * t, -0.084 + .118 * t)
        d = V(0.35, 1).normalized() * .014
        tw = V(0.004 if i % 2 else -0.004, 0)
        b.sweep([p - d + tw, p, p + d - tw], [(.0285, .032), (.0325, .036), (.0285, .032)], "teal", 7, hint=Z)
    b.extrude([(-0.092, -0.128), (-0.028, -0.134), (-0.020, -0.098), (-0.084, -0.088)], -.036, .036, "bronze", bevel=0.14)
    both(lambda s: scroll(b, -0.056, -0.112, .014, s * .034, "bronze_d", 1.2, 90, 1, .0032))
    # tronco
    tube(b, [(-0.040, 0.092, .022, .024), (0.0, 0.096, .030, .036), (0.10, 0.100, .031, .034), (0.22, 0.104, .030, .030), (0.33, 0.106, .028, .026)], "wood", 6)
    b.box((0.165, 0.131, 0), (0.33, 0.012, 0.030), "bronze", "bronze_d", bevel=0.10)
    b.box((-0.040, 0.094, 0), (0.026, 0.060, 0.052), "bronze", bevel=0.18)
    # placas de bronze da frente, com o vão do virote
    for s in (1, -1):
        plate = [(0.255, 0.020), (0.300, 0.012), (0.372, 0.016), (0.392, 0.050), (0.374, 0.098), (0.318, 0.122), (0.262, 0.104), (0.240, 0.060)]
        flat = [(x, -z * s) for x, z in plate]
        b.extrude(flat, LIMB_Y - .034, LIMB_Y + .040, "bronze", "bronze_d", bevel=0.13, xf=rot_x(-90) @ translate(0, 0, 0))
        inner = [(0.285, .040), (0.340, .036), (0.362, .058), (0.334, .088), (0.288, .082)]
        b.extrude([(x, -z * s) for x, z in inner], LIMB_Y + .036, LIMB_Y + .045, "bronze_d", bevel=0.10, xf=rot_x(-90))
        for x, z in ((0.268, .038), (0.352, .098)):
            b.lathe([(0, .008), (.006, .007), (.008, 0)], "bronze", 6, translate(x, LIMB_Y + .038, s * z))
    b.box((0.322, 0.090, 0), (0.075, 0.030, 0.050), "bronze_d", bevel=0.2)
    limb(b, [(0.318, .095, .024, .036), (0.306, .135, .024, .034), (0.280, .175, .022, .030), (0.246, .208, .019, .025)], "wood", 6)
    for s in (1, -1):
        b.sweep([V(0.258, LIMB_Y, s * .197), V(0.232, LIMB_Y, s * .222)], [(.027, .031)] * 2, "bronze", 6, hint=Y)
    string(b, (0.236, .212), (0.082, 0.150), "cord")
    # noz de ferro, virote, gatilho
    b.box((0.066, 0.152, 0), (0.044, 0.044, 0.034), "iron", bevel=0.2)
    b.lathe([(-.022, .011), (.022, .011)], "iron", 6, translate(0.066, 0.152) @ rot_x(90))
    bolt(b, 0.086, 0.470, 0.150, "iron", "iron")
    b.lathe([(0.088, .012), (0.110, .012)], "bronze", 6, along(0.150))
    b.sweep([V(0.014, 0.040), V(0.030, 0.012), V(0.062, 0.004), V(0.092, 0.024), V(0.098, 0.068)], [(.009, .006)] * 5, "iron", 5, hint=Z)
    b.sweep([V(0.048, 0.064), V(0.058, 0.038), V(0.050, 0.020)], [(.006, .006), (.005, .005), (.003, .003)], "iron", 5, hint=Z)
    # punho da frente, com pano
    ring = [V(0.300, 0.078), V(0.290, 0.044), V(0.300, 0.016), V(0.335, 0.012), V(0.356, 0.036), V(0.350, 0.076)]
    b.sweep(ring, [(.011, .009)] * 6, "bronze", 5, hint=Z)
    b.sweep([V(0.296, 0.019), V(0.318, 0.011), V(0.341, 0.017)], [(.015, .013)] * 3, "teal", 6, hint=Z)


def pal_briar(a):
    a.add("wood", [(0, "#3d2415"), (0.45, "#7a4e2b"), (0.85, "#b9834c"), (1, "#dcae72")], "wood", rim=0.2)
    a.add("wood_d", [(0, "#2c190f"), (1, "#5f3b20")], "wood", rim=0.2)
    a.add("wood_l", [(0, "#8a5c34"), (1, "#e2b878")], "wood", rim=0.15)
    a.add("steel", [(0, "#6b6470"), (0.5, "#a9a4ae"), (1, "#eeecf0")], rim=0.12, hi="l")
    a.add("steel_d", [(0, "#3b3640"), (1, "#7d7784")], rim=0.15)
    a.add("straw", [(0, "#8f8a58"), (0.6, "#cbc78e"), (1, "#f0edc2")], "cloth", rim=0.15)


def build_briar(b):
    # cabo de madeira que ondula até a soleira de ferro
    tube(b, [(-0.066, -0.112, .026, .036), (-0.046, -0.062, .024, .029), (-0.024, -0.008, .024, .027), (-0.012, 0.040, .026, .031), (0.012, 0.080, .029, .038)], "wood", 7)
    b.extrude([(-0.112, -0.112), (-0.028, -0.142), (-0.018, -0.112), (-0.032, -0.096), (-0.096, -0.076)], -.034, .034, "steel", "steel_d", bevel=0.16)
    # veios entalhados e o nó do galho
    both(lambda s: scroll(b, -0.040, -0.052, .015, s * .0265, "wood_d", 1.3, 40, 1, .0034, tail=(-0.018, 0.004)))
    both(lambda s: b.sweep([V(-0.020, 0.052, s * .026), V(0.030, 0.082, s * .029), V(0.110, 0.080, s * .029), V(0.190, 0.092, s * .028)], [(.003, .001), (.004, .004), (.004, .004), (.002, .001)], "wood_l", 4, hint=Z))
    b.sweep([V(-0.030, 0.076), V(-0.052, 0.098), V(-0.052, 0.112)], [(.016, .015), (.012, .012), (.013, .013)], "wood", 6, hint=Z)
    b.lathe([(0, .009), (.003, .009)], "wood_l", 6, translate(-0.052, 0.112))
    # tronco com a canaleta
    tube(b, [(-0.036, 0.088, .020, .020), (0.0, 0.096, .029, .034), (0.10, 0.092, .029, .032), (0.19, 0.098, .028, .024), (0.31, 0.100, .028, .024)], "wood", 7)
    for s in (1, -1):
        b.box((0.180, 0.128, s * .016), (0.27, 0.018, 0.014), "wood_l", "wood", bevel=0.12)
    b.box((0.180, 0.123, 0), (0.27, 0.010, 0.022), "wood_d")
    # duas chapas grossas na frente
    for x in (0.300, 0.346):
        b.extrude([(-.056, .064), (-.038, .046), (.038, .046), (.056, .064), (.056, .142), (.036, .162), (-.036, .162), (-.056, .142)], -.013, .013, "steel", "steel_d", bevel=0.14,
                  xf=translate(x, 0) @ rot_y(90))
    b.box((0.323, 0.104, 0), (0.030, 0.080, 0.084), "steel_d")
    limb(b, [(0.323, .040, .021, .021), (0.334, .078, .022, .022), (0.322, .116, .021, .021), (0.288, .146, .018, .018), (0.256, .170, .017, .017),
             (0.236, .204, .016, .016), (0.246, .236, .013, .013), (0.274, .244, .011, .011), (0.288, .224, .009, .009), (0.274, .210, .007, .007), (0.264, .220, .004, .004)], "wood", 6)
    for s in (1, -1):       # amarração de palha e o toco do galho
        for d in (-.011, .0, .011):
            b.sweep([V(0.246 + d * .6 - .003, LIMB_Y, s * (.187 + d - .005)), V(0.246 + d * .6 + .001, LIMB_Y, s * (.187 + d + .005))], [(.0215, .0215)] * 2, "straw", 6, hint=Y)
        b.cone(V(0.326, LIMB_Y, s * .108), V(0.352, LIMB_Y + .004, s * .136), .011, "wood", 5)
    string(b, (0.238, .188), (0.074, 0.146), "straw", .0055)
    # noz, chapa do gatilho e gatilho em gancho
    b.extrude([(0.040, 0.124), (0.062, 0.170), (0.084, 0.162), (0.092, 0.124)], -.020, .020, "steel", bevel=0.18)
    b.extrude([(0.006, 0.030), (0.020, 0.066), (0.060, 0.082), (0.104, 0.078), (0.118, 0.058), (0.092, 0.052), (0.070, 0.036), (0.052, 0.040), (0.036, 0.012), (0.016, 0.004)], -.020, .020, "steel", "steel_d", bevel=0.12)
    b.sweep([V(0.074, 0.050), V(0.080, 0.022), V(0.098, 0.014), V(0.104, 0.028), V(0.095, 0.032)], [(.006, .006), (.006, .006), (.005, .005), (.004, .004), (.002, .002)], "steel_d", 5, hint=Z)
    bolt(b, 0.080, 0.450, 0.147, "wood_l", "steel")
    for ang in (90, 210, 330):
        b.extrude([(0.092, .004), (0.100, .022), (0.128, .022), (0.146, .004)], -.0018, .0018, "straw", xf=translate(0, 0.147) @ rot_x(ang - 90))


SIDEARMS = {
    "gilded_pistol": (pal_gilded, build_gilded, 41),
    "flare_pistol": (pal_flare, build_flare, 42),
    "bronze_handbow": (pal_bronze, build_bronze, 43),
    "briar_handbow": (pal_briar, build_briar, 44),
}


def main():
    nw.WEAPONS.update(SIDEARMS)
    nw.ART_DIR = os.path.join(nw.ROOT, "docs", "art", "pistolas")
    for wid in nw.ONLY or list(SIDEARMS):
        ob = nw.build_weapon(wid)
        bow = wid.endswith("handbow")
        if nw.PREVIEW:
            os.makedirs(nw.PREVIEW, exist_ok=True)
            for view in ("front", "three", "high", "back"):
                nw.render(ob, os.path.join(nw.PREVIEW, "%s_%s.png" % (wid, view)), view, 640)
        elif nw.ICONS:
            path = os.path.join(nw.ICON_DIR, wid + ".png")
            nw.render(ob, path, "high" if bow else "front", 128, True, 25.0)
            if bow:             # vista de cima sai virada para baixo: gira 180 graus, ponta para o alto
                image = nw.bpy.data.images.load(path)
                px = nw.np.array(image.pixels[:]).reshape(-1, 4)[::-1]
                image.pixels.foreach_set(px.ravel().astype(nw.np.float32))
                image.save()
        else:
            nw.export(ob, wid)


if __name__ == "__main__":
    main()

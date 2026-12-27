"""Armas da Masmorra do Forte Caído: espada, cajado e arco da antiga guarnição.
Usa as peças de new_weapons.py (mesmas convenções e opções de linha de comando).

    blender -b -P tools/blender/fort_weapons.py -- [id] [--preview pasta] [--icons]
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import new_weapons as W
from new_weapons import V, X, Z, BOTH, curve, plate, flip, jewel, horn, ring, wrap_grip, rune, shard, sword_blade, staff_shaft, helix, _limb, _bow_core, _nock, NOCK


def steel(a):
    a.add("steel_l", [(0.0, "#e4edf6"), (0.3, "#a9b9cc"), (0.7, "#6d7f98"), (1.0, "#46556e")])
    a.add("steel_r", [(0.0, "#b4c2d2"), (0.4, "#7788a0"), (1.0, "#34425a")])
    a.add("edge", [(0.0, "#ffffff"), (0.5, "#dcecfa"), (1.0, "#9fb6d0")], hi="l")
    a.add("groove", [(0, "#2c3c58"), (1, "#1c2438")])
    a.add("iron", [(0, "#262c3a"), (0.5, "#454f63"), (1, "#77849a")], rim=0.15)
    a.add("iron_l", [(0, "#6b788e"), (1, "#c2d0e2")])
    a.add("brass", [(0, "#7c5426"), (0.5, "#bd8a40"), (1, "#f2d48c")], rim=0.1)
    a.add("wrap", [(0, "#3c1a20"), (1, "#6e2c32")], "leather")
    a.add("strap", [(0, "#8a6a44"), (1, "#c8a670")], "leather")
    a.add("wood", [(0, "#2c2430"), (0.6, "#4c3c44"), (1, "#7a6258")], "wood")
    a.add("ice", [(0, "#4a9ce0"), (0.5, "#8ce4f4"), (1, "#f0ffff")], "facet")
    a.add("cold", [(0, "#0a8cff"), (1, "#7ce8ff")], "glow")
    a.add("cold_g", [(0, "#0a78e8"), (1, "#6ce4ff")], "facet")


def build_garrison_blade(b):
    # montante de guarda: lâmina reta e larga, ombros quadrados e canal curto com runas
    rows = [(0.225, .046, .046, .012), (0.16, .050, .050, .013), (0.150, .078, .078, .014), (0.05, .080, .080, .014), (-0.10, .078, .078, .013),
            (-0.25, .075, .075, .011), (-0.36, .072, .072, .004), (-0.45, .062, .062, 0), (-0.53, .034, .034, 0), (-0.585, 0, 0, 0)]
    sword_blade(b, rows, 0.020, "edge", "steel_l", "steel_r", bevel=0.022, fuller_key="cold", fuller_glow=True, groove_key="groove")
    # gelo que subiu pela lâmina, só de um lado
    for x, y, tx, ty, r in ((-.050, .130, -.128, .040, .022), (-.060, .060, -.120, -.060, .018), (-.062, -.030, -.108, -.140, .014), (.050, .140, .108, .078, .015)):
        for sz in BOTH:
            shard(b, V(x, y, .010 * sz), V(tx, ty, .020 * sz), r, "ice", 5, spin=.4)
    # guarda reta de ferro com pontas quadradas, como uma muralha
    for sx in BOTH:
        plate(b, flip([(0, .205), (.150, .212), (.158, .192), (.205, .192), (.212, .232), (.205, .272), (.158, .272), (.150, .252), (0, .258)], sx), .030, "iron", "iron_l", .008)
        plate(b, flip([(.166, .206), (.197, .206), (.197, .258), (.166, .258)], sx), .037, "brass", "brass", .005)
        horn(b, [V(.182 * sx, .195), V(.186 * sx, .165), V(.176 * sx, .125)], .016, "iron_l", 2, 5)
    plate(b, [(0, .150), (.046, .188), (.046, .262), (0, .288), (-.046, .262), (-.046, .188)], .046, "iron", "brass", .008)
    jewel(b, 0, .226, .046, .022, .028, .016, "cold_g", "brass", 6)
    wrap_grip(b, 0.275, 0.440, 0.0215, "wrap", "strap", 6)
    ring(b, .284, .030, .009, "brass")
    ring(b, .440, .030, .009, "brass")
    b.lathe([(.446, .020), (.458, .040), (.500, .044), (.520, .032), (.530, .014), (.545, .012), (.552, 0)], "iron", 8)
    jewel(b, 0, .482, .036, .018, .018, .010, "cold_g", "brass", 6)


def build_vigil_staff(b):
    staff_shaft(b, -0.88, 0.60, "wood", knots=(-0.58, 0.30))
    helix(b, -0.74, -0.17, 2.4, 0.0265, "iron_l", 0.008, 0.006)
    wrap_grip(b, -0.12, 0.12, 0.0215, "wrap", "strap", 7)
    for y in (.14, -.14, -.78):
        ring(b, y, .035, .014, "brass")
    b.lathe([(-.94, 0), (-.90, .018), (-.84, .034), (-.80, .032)], "iron", 6)
    # lanterna do vigia: base, grade de ferro, telhado de torre e a chama azul
    b.lathe([(.56, .028), (.59, .046), (.61, .040), (.635, .088), (.665, .100), (.680, .092)], "iron", 6)
    ring(b, .672, .104, .010, "brass", 6)
    for k in range(6):
        a = math.tau * k / 6
        c, s = math.cos(a), math.sin(a)
        b.sweep([V(.086 * c, .675, .086 * s), V(.104 * c, .765, .104 * s), V(.084 * c, .870, .084 * s)], [(.0085, .0085)] * 3, "iron_l", 5, hint=Y_)
    b.lathe([(.862, .098), (.878, .122), (.892, .116), (.955, .062), (.985, .046), (1.005, .050), (1.015, .040), (1.075, .012), (1.13, 0)], "iron", 6)
    ring(b, .880, .126, .009, "brass", 6)
    ring(b, .995, .053, .008, "brass", 6)
    shard(b, V(0, .665), V(0, .860), .046, "cold_g", 7, True, shoulder=.45, belly=.3)
    for a, h in ((.6, .10), (2.7, .13), (4.7, .11)):
        c, s = math.cos(a), math.sin(a)
        shard(b, V(.022 * c, .675, .022 * s), V(.050 * c, .675 + h, .050 * s), .018, "cold_g", 5, True)
    # pingentes de gelo na beirada do telhado
    for k in range(7):
        a = math.tau * k / 7 + .3
        c, s = math.cos(a), math.sin(a)
        shard(b, V(.116 * c, .872, .116 * s), V(.120 * c, .872 - (.055, .090, .040)[k % 3], .120 * s), .011, "ice", 5, off=0)
    # gancho de alabarda e bico, para lembrar que era arma de guarda
    for sx, w in ((1, 1.0), (-1, .8)):
        plate(b, [(sx * x * w, y) for x, y in ((.030, .500), (.085, .520), (.150, .480), (.190, .410), (.170, .520), (.110, .575), (.030, .560))], .012, "steel_l", "edge", .010)


def build_sentry_bow(b):
    _bow_core(b, "wood", "brass", "strap", "cold_g")
    keys = ("edge", "steel_l", "steel_r", "groove", "cold")
    for sy in BOTH:
        p = _limb(b, NOCK, sy, [.026, .046, .058, .056, .046, .028, .008], [.026, .032, .036, .036, .030, .018, .008],
                  [.026, .024, .021, .018, .014, .010, .006], ("iron_l", "wood", "wood", "groove", None), .014)
        # reforço de aço nas costas, preso por cintas
        _limb(b, [(-.050, .16), (-.078, .28), (-.070, .40), (-.010, .52)], sy, [.012, .026, .024, 0], [.012, .020, .018, 0], [.014, .014, .012, 0], keys, .014,
              [0, .006, .005, 0])
        for i in (5, 11, 17):
            d = (p[i + 1] - p[i - 1]).normalized()
            b.sweep([p[i] - d * .016, p[i] - d * .010, p[i] + d * .010, p[i] + d * .016], [(.026, .052), (.032, .060), (.032, .060), (.026, .052)], "brass" if i == 11 else "iron", 6)
        for x, y, tx, ty, r in ((-.050, .170, -.140, .225, .020), (-.060, .235, -.128, .320, .015), (.060, .520, .070, .650, .018), (.120, .560, .165, .665, .013)):
            shard(b, V(x, y * sy), V(tx, ty * sy), r, "ice", 6, flat=.8)
    _nock(b, .265, .606, "brass")
    horn(b, [V(-.024, 0), V(-.060, .004), V(-.100, 0)], .020, "iron_l", 2, 6)


Y_ = W.Y
W.WEAPONS.clear()
W.WEAPONS.update({
    "garrison_blade": (steel, build_garrison_blade, 41),
    "vigil_staff": (steel, build_vigil_staff, 42),
    "sentry_bow": (steel, build_sentry_bow, 43),
})
if __name__ == "__main__":
    W.main()

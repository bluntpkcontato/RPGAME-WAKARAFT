"""Gera os efeitos próprios do jogo em vfx/*.vfx.json (motor: addons/maneki_vfx).

    python tools/vfx/make_specs.py

Cada efeito é uma pilha de camadas de peças low poly (vfx/meshes). Metros e segundos; o -Z é a
direção do golpe. O código escala o conjunto (scripts/combat/game_vfx.gd). Poeira e pedra que
precisam da luz da cena ficam no vfx_pool.gd; aqui entra o que brilha.
"""
import json, os

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "vfx")
MESHES = ["puff", "rock", "chip", "needle", "splinter", "crystal", "spike", "flame", "star", "drop"]

FIRE = [[0, "#ffe28a"], [0.12, "#ffb020"], [0.34, "#f56c08"], [0.58, "#b83c06"], [0.78, "#46281a"], [1, "#2a211c"]]
FIRE_TIP = [[0, "#ffd866"], [0.3, "#ff9a18"], [0.7, "#f56c08"], [1, "#a83a06"]]
SOOT = [[0, "#6a4a34"], [0.3, "#4a3c34"], [1, "#6b625b"]]
ICE = [[0, "#e4f8ff"], [0.25, "#86d2fa"], [1, "#3a96dc"]]
FROST = [[0, "#d8f0fc"], [0.5, "#a4d2ec"], [1, "#7ab4d8"]]
VOLT = [[0, "#ffffff"], [0.3, "#fff0a0"], [1, "#ffc428"]]
GOLD = [[0, "#fffbe0"], [0.35, "#ffd870"], [1, "#f0a028"]]
STEEL = [[0, "#ffffff"], [0.4, "#fff0c8"], [1, "#ffb860"]]
ARCANE = [[0, "#f4ecff"], [0.35, "#b49cff"], [1, "#6c54e0"]]
LEAF = [[0, "#f8ffd8"], [0.4, "#b8ec70"], [1, "#58a838"]]
POP = [[0, 0.35], [0.18, 1], [0.6, 0.82], [1, 0]]
SINK = [[0, 0], [0.12, 1.12], [0.2, 1], [0.7, 1], [1, 0]]
SHRINK = [[0, 1], [0.6, 0.85], [1, 0]]


def mesh(id, kind, count, size, speed, lifetime, color, **k):
    """Peças sólidas de malha: não ficam transparentes, somem encolhendo."""
    layer = {"id": id, "type": "burst", "role": "core", "count": count, "mesh": kind, "size": size, "speed": speed,
             "lifetime": lifetime, "color": color, "blend": "mix", "shade": 0.62, "emission": 1.05,
             "alpha_over_life": [[0, 1], [1, 1]], "size_over_life": SHRINK, "orient": "tumble", "spin": [-160, 160],
             "seed": len(id) + count, "life": 0.0}
    layer.update(k)
    return layer


def sparks(id, count, speed, color, **k):
    layer = {"id": id, "type": "burst", "role": "sparks", "count": count, "mesh": "needle", "orient": "velocity",
             "size": [0.22, 0.5], "speed": speed, "drag": 4.5, "gravity": -5, "lifetime": [0.14, 0.38], "color": color,
             "blend": "mix", "emission": 2.2, "alpha_over_life": [[0, 1], [1, 1]], "size_over_life": SHRINK,
             "shade": 0.15, "seed": 7 + count, "life": 0.0}
    layer.update(k)
    return layer


def flash(size, color, life=0.09, y=0.0, emission=2.4):
    """Estrela facetada que estala no contato."""
    return {"id": "flash", "type": "sprite", "role": "flash", "life": life, "position": [0, y, 0],
            "size": {"curve": [[0, size * 0.5], [0.35, size], [1, size * 0.25]]},
            "material": {"nodes": [{"id": "s", "op": "shape", "shape": "star", "points": 6, "radius": 0.95, "thickness": 0.24, "softness": 0.02}],
                         "color": color, "alpha": "s", "emission": emission, "blend": "mix"}}


def decal(id, size, color, life, shape="burn", start=0.0, emission=1.0, blend="mix", top=0.85, seed=4):
    """Marca projetada: acompanha ladeira e degrau."""
    nodes = [{"id": "wob", "op": "noise", "scale": [5, 5], "octaves": 2, "seed": seed},
             {"id": "warp", "op": "distort", "by": "wob", "amount": 0.14},
             {"id": "disc", "op": "shape", "uv": "warp", "shape": "circle", "radius": 0.72, "softness": 0.2},
             {"id": "rays", "op": "shape", "uv": "warp", "shape": "rays", "points": 11, "radius": 0.95, "thickness": 0.3, "softness": 0.05, "seed": seed}]
    if shape == "burn":
        nodes += [{"id": "fall", "op": "mask", "axis": "radial", "start": -1, "end": 1.05, "feather_start": 0.01, "feather_end": 0.8},
                  {"id": "streak", "op": "math", "fn": "multiply", "a": "rays", "b": "fall"},
                  {"id": "body", "op": "math", "fn": "max", "a": "disc", "b": "streak"}]
    else:
        nodes += [{"id": "body", "op": "math", "fn": "multiply", "a": "disc", "b": "rays"}]
    nodes += [{"id": "rag", "op": "noise", "scale": [7, 7], "octaves": 2, "seed": seed + 3},
              {"id": "grain", "op": "remap", "in": "rag", "from": [0.25, 0.7], "to": [0.45, 1]},
              {"id": "out", "op": "math", "fn": "multiply", "a": "body", "b": "grain"}]
    return {"id": id, "type": "decal", "role": "ground", "start": start, "life": life, "size": [size, 0.9, size],
            "opacity": {"curve": [[0, 0], [0.06, top], [0.6, top], [1, 0]]},
            "material": {"nodes": nodes, "color": color, "alpha": "out", "blend": blend, "emission": emission}}


def flames(id, count, size, lifetime, **k):
    base = dict(orient="camera", spin=[0, 0], size_over_life=[[0, 0.2], [0.25, 1], [0.7, 0.75], [1, 0]], shade=0.55, emission=1.2)
    base.update(k)
    return mesh(id, "flame", count, size, base.pop("speed", [0.6, 1.6]), lifetime, FIRE_TIP, **base)


E = {}

# ---- Fogo ----
E["fire_burst"] = (1.5, [
    decal("scorch", 5.4, "#120b07", 1.5, start=0.05),
    decal("coals", 3.6, "#ff7a18", 0.9, shape="rays", start=0.05, emission=2.4, blend="add", seed=9),
    flash(3.4, "#fff2c0", 0.1, 0.7, 3.0),
    mesh("stones", "rock", 10, [0.14, 0.3], [4.5, 8.5], [0.8, 1.25], [[0, "#ffb040"], [0.3, "#8a4420"], [0.6, "#4a3a30"], [1, "#4a3a30"]], spread=0.33, gravity=-15,
         ground=0.0, on_ground="bounce", bounce=0.35, friction=0.45, spin=[200, 600], position=[0, 0.3, 0], emission=1.0),
    sparks("spark", 22, [7, 15], FIRE_TIP, position=[0, 0.4, 0], spread=0.5),
])
E["fire_hit"] = (0.6, [
    flash(1.0, "#fff2c0", 0.08),
    sparks("spark", 9, [4, 9], FIRE_TIP, direction=[0, 0.3, -1], spread=0.35),
])
E["fire_spark"] = (0.3, [mesh("puffs", "puff", 3, [0.08, 0.16], [0.3, 0.9], [0.16, 0.28], FIRE_TIP, gravity=2, drag=3, size_over_life=POP, emission=1.8)])
E["fire_blink"] = (0.9, [
    decal("scorch", 2.0, "#140c08", 0.9),
    sparks("spark", 10, [3, 6.5], FIRE_TIP, spread=0.22, gravity=-1, position=[0, 0.3, 0]),
])

# ---- Gelo ----
E["ice_burst"] = (1.6, [
    decal("frost", 5.2, "#b4def4", 1.6, top=0.45, start=0.04),
    flash(3.0, "#eafaff", 0.1, 0.6),
    mesh("shards", "splinter", 22, [0.3, 0.75], [4.5, 9.5], [0.6, 1.15], ICE, spread=0.38, gravity=-15, ground=0.0, on_ground="bounce", bounce=0.3,
         friction=0.5, spin=[200, 620], position=[0, 0.35, 0], shade=0.72, emission=1.05),
    mesh("mist", "puff", 16, [0.45, 0.95], [3.2, 6.0], [0.55, 1.0], FROST, emit_shape="ring", emit_size=[0.5, 0, 0], radial=0.95, drag=3.6, gravity=0.3,
         position=[0, 0.2, 0], size_over_life=POP, emission=0.95, shade=0.5),
    sparks("spark", 18, [6, 12], ICE, position=[0, 0.4, 0], spread=0.5),
])
E["ice_crown"] = (1.2, [
    decal("frost", 6.8, "#b4def4", 1.2, top=0.38),
    mesh("inner", "crystal", 12, [0.55, 0.95], [0, 0], [0.7, 0.95], ICE, emit_shape="ring", emit_size=[1.6, 0, 0], emit_sweep=True, life=0.05, orient="camera",
         spin=[0, 0], size_over_life=SINK, shade=0.72, emission=1.05),
    mesh("outer", "crystal", 20, [0.8, 1.5], [0, 0], [0.65, 0.95], ICE, start=0.08, emit_shape="ring", emit_size=[2.7, 0, 0], orient="camera",
         spin=[0, 0], size_over_life=SINK, shade=0.72, emission=1.05),
    mesh("mist", "puff", 18, [0.35, 0.7], [4.5, 6.5], [0.45, 0.8], FROST, emit_shape="ring", emit_size=[0.5, 0, 0], radial=0.97, drag=3.0, gravity=0.3,
         position=[0, 0.2, 0], size_over_life=POP, emission=0.95, shade=0.5),
    sparks("spark", 14, [4, 9], ICE, position=[0, 0.4, 0]),
])
E["ice_hit"] = (0.6, [
    flash(1.0, "#eafaff", 0.08),
    mesh("shards", "splinter", 8, [0.16, 0.34], [2.2, 5.0], [0.3, 0.55], ICE, direction=[0, 0.5, -1], spread=0.45, gravity=-10, spin=[200, 600], shade=0.72),
    mesh("mist", "puff", 4, [0.18, 0.34], [0.5, 1.4], [0.25, 0.45], FROST, drag=3, size_over_life=POP, emission=1.0, shade=0.5),
    sparks("spark", 6, [4, 8], ICE, direction=[0, 0.3, -1], spread=0.4),
])
E["ice_spark"] = (0.3, [mesh("bits", "chip", 3, [0.06, 0.12], [0.3, 0.9], [0.18, 0.3], ICE, gravity=0.6, drag=3, emission=1.6)])
E["ice_blink"] = (0.8, [
    decal("frost", 2.0, "#b4def4", 0.8, top=0.4),
    mesh("crown", "crystal", 9, [0.4, 0.8], [0, 0], [0.35, 0.55], ICE, emit_shape="ring", emit_size=[0.55, 0, 0], orient="camera", spin=[0, 0], size_over_life=SINK, shade=0.72),
    mesh("mist", "puff", 9, [0.25, 0.5], [1.4, 2.8], [0.3, 0.55], FROST, emit_shape="ring", emit_size=[0.3, 0, 0], radial=0.8, drag=4, gravity=0.6,
         size_over_life=POP, position=[0, 0.15, 0], shade=0.5, emission=0.95),
    sparks("spark", 9, [3, 6], ICE, spread=0.22, gravity=-1, position=[0, 0.3, 0]),
])
E["ice_charge"] = (0.5, [mesh("gather", "chip", 14, [0.1, 0.22], [0, 0], [0.25, 0.45], ICE, emit_shape="sphere", emit_size=[1.1, 0, 0], attract=1, attract_power=1.8,
                              life=0.12, size_over_life=[[0, 0], [0.4, 1], [1, 0.5]], emission=1.6)])
E["flakes"] = (1.0, [mesh("snow", "chip", 16, [0.07, 0.16], [0.2, 0.8], [0.6, 1.1], FROST, emit_shape="sphere", emit_size=[1.1, 0, 0], gravity=-0.8, sway=0.2, emission=1.3)])

# ---- Raio ----
E["volt_hit"] = (0.5, [
    flash(1.15, "#fffbe0", 0.08, emission=3.0),
    sparks("spark", 13, [5, 12], VOLT, spread=0.85, size=[0.3, 0.7], lifetime=[0.1, 0.26], gravity=-2),
    mesh("bits", "chip", 5, [0.08, 0.16], [1.5, 3.5], [0.2, 0.4], VOLT, gravity=-9, emission=2.0),
])
E["volt_spark"] = (0.25, [sparks("spark", 4, [1.5, 3.5], VOLT, size=[0.12, 0.25], spread=1, lifetime=[0.08, 0.18])])
E["volt_burst"] = (1.3, [
    decal("scorch", 5.0, "#17120a", 1.3, start=0.03),
    decal("veins", 4.2, "#ffd850", 0.45, shape="rays", emission=2.6, blend="add", seed=12),
    flash(3.4, "#fffbe0", 0.09, 0.5, 3.2),
    mesh("stones", "rock", 13, [0.16, 0.36], [4.5, 9.0], [0.7, 1.15], [[0, "#fff0a0"], [0.2, "#a08c60"], [1, "#6c6254"]], spread=0.35, gravity=-16, ground=0.0,
         on_ground="bounce", bounce=0.32, friction=0.5, spin=[200, 620], position=[0, 0.2, 0], emission=1.0),
    mesh("smoke", "puff", 9, [0.4, 0.8], [2.4, 4.6], [0.5, 0.95], [[0, "#fff0b0"], [0.15, "#8c8272"], [1, "#6e675d"]], emit_shape="ring", emit_size=[0.4, 0, 0], radial=0.85,
         drag=3.6, gravity=0.8, size_over_life=POP, position=[0, 0.2, 0], emission=0.85),
    sparks("spark", 24, [7, 15], VOLT, spread=0.5, size=[0.35, 0.8], position=[0, 0.3, 0]),
])
E["volt_blink"] = (0.6, [
    decal("scorch", 1.7, "#17120a", 0.6),
    flash(1.7, "#fffbe0", 0.08, 0.5, 3.0),
    sparks("rise", 14, [4, 9], VOLT, spread=0.2, size=[0.4, 0.9], emit_shape="ring", emit_size=[0.4, 0, 0], gravity=-1),
    sparks("rim", 10, [4, 7], VOLT, emit_shape="ring", emit_size=[0.3, 0, 0], radial=0.95, position=[0, 0.12, 0], gravity=0),
])

# ---- Aço, pedra e ouro ----
E["steel_hit"] = (0.4, [
    flash(0.95, "#fffbe8", 0.08),
    sparks("spark", 9, [5, 11], STEEL, direction=[0, 0.25, -1], spread=0.32),
    mesh("bits", "chip", 4, [0.08, 0.16], [2, 4], [0.25, 0.45], STEEL, direction=[0, 0.5, -1], spread=0.4, gravity=-11, spin=[200, 700]),
])
E["steel_crit"] = (0.6, [
    flash(1.9, "#fffbe8", 0.11, emission=2.8),
    sparks("spark", 20, [7, 16], STEEL, direction=[0, 0.25, -1], spread=0.4, size=[0.35, 0.85]),
    mesh("bits", "chip", 9, [0.12, 0.26], [3, 6.5], [0.35, 0.7], STEEL, direction=[0, 0.6, -1], spread=0.42, gravity=-13, spin=[200, 700]),
    mesh("puffs", "puff", 5, [0.22, 0.42], [1, 2.6], [0.2, 0.4], [[0, "#fff4d0"], [0.4, "#ffc068"], [1, "#a87848"]], direction=[0, 0.3, -1], spread=0.5, drag=4, size_over_life=POP),
])
E["block"] = (0.5, [
    flash(1.35, "#ffffff", 0.1, emission=2.8),
    sparks("spark", 14, [6, 13], [[0, "#ffffff"], [0.4, "#dcecff"], [1, "#ffcf70"]], direction=[0, 0.35, -1], spread=0.5, size=[0.25, 0.6]),
    mesh("plates", "chip", 7, [0.14, 0.24], [2.5, 4.5], [0.22, 0.4], GOLD, emit_shape="ring", emit_size=[0.35, 0, 0], radial=0.9, rotation=[90, 0, 0], drag=3),
])
E["hurt"] = (0.5, [
    flash(0.9, "#ffd8c8", 0.07),
    mesh("bits", "chip", 9, [0.1, 0.2], [2, 4.6], [0.28, 0.5], [[0, "#ffb8a0"], [0.3, "#e84c38"], [1, "#8c2018"]], spread=0.6, gravity=-10, spin=[200, 700]),
])
E["arrow_hit"] = (0.45, [
    flash(0.75, "#fff8dc", 0.07),
    sparks("spark", 8, [4, 9], STEEL, direction=[0, 0.3, -1], spread=0.35),
    mesh("wood", "splinter", 4, [0.14, 0.28], [1.5, 3.5], [0.3, 0.55], "#a8784a", gravity=-11, spread=0.6, spin=[200, 700], emission=0.9),
])
E["thorn_hit"] = (0.45, [
    flash(0.75, "#f0ffd0", 0.07),
    mesh("leaves", "chip", 9, [0.12, 0.24], [2, 4.4], [0.3, 0.55], LEAF, direction=[0, 0.4, -1], spread=0.5, gravity=-7, spin=[200, 700]),
])
E["gold_slam"] = (1.4, [
    decal("crack", 5.6, "#1a120a", 1.4, shape="rays", start=0.02),
    decal("glow", 4.6, "#ffb030", 0.5, shape="rays", emission=2.4, blend="add", seed=12),
    flash(2.8, "#fff4cc", 0.1, 0.4, 2.8),
    mesh("teeth", "spike", 15, [0.6, 1.15], [0, 0], [0.5, 0.85], [[0, "#ffe8a0"], [0.15, "#b09470"], [1, "#8a7a68"]], emit_shape="ring", emit_size=[1.7, 0, 0], orient="camera",
         spin=[0, 0], size_over_life=SINK, emission=0.85, shade=0.72),
    sparks("spark", 24, [7, 14], GOLD, spread=0.42, size=[0.35, 0.8], position=[0, 0.3, 0]),
])
E["gold_rise"] = (1.0, [
    sparks("rays", 18, [5, 9], GOLD, emit_shape="ring", emit_size=[0.75, 0, 0], spread=0.03, gravity=0, drag=2.2, size=[0.6, 1.3], lifetime=[0.35, 0.65]),
    mesh("motes", "chip", 16, [0.1, 0.22], [1.6, 4.0], [0.5, 1.0], GOLD, emit_shape="ring", emit_size=[0.9, 0, 0], spread=0.06, orbit=[70, 170], emission=2.0),
])
E["gold_charge"] = (0.5, [mesh("gather", "chip", 14, [0.1, 0.22], [0, 0], [0.25, 0.45], GOLD, emit_shape="sphere", emit_size=[1.1, 0, 0], attract=1, attract_power=1.8,
                               life=0.12, size_over_life=[[0, 0], [0.4, 1], [1, 0.5]], emission=1.9)])
E["holy_burst"] = (0.8, [
    flash(2.4, "#fffbe0", 0.12, 0.4, 2.8),
    sparks("rays", 20, [5, 10], GOLD, emit_shape="ring", emit_size=[0.35, 0, 0], radial=0.55, gravity=0, drag=3, size=[0.5, 1.1], lifetime=[0.25, 0.5]),
    mesh("motes", "chip", 12, [0.1, 0.2], [1.5, 4.5], [0.5, 0.8], GOLD, spread=0.25, gravity=1, emission=2.0),
])
E["arcane_burst"] = (1.0, [
    decal("glow", 6.0, "#7a5cff", 0.55, shape="rays", emission=1.8, blend="add", seed=3),
    flash(2.6, "#f0e8ff", 0.1, 0.5, 2.6),
    mesh("shards", "chip", 26, [0.22, 0.5], [6.5, 9.5], [0.4, 0.75], ARCANE, emit_shape="ring", emit_size=[0.4, 0, 0], radial=0.96, drag=2.6, orbit=[50, 110],
         position=[0, 0.5, 0], spin=[200, 700], emission=1.6, shade=0.72),
    mesh("rim", "puff", 16, [0.3, 0.65], [6.0, 8.0], [0.35, 0.6], ARCANE, emit_shape="ring", emit_size=[0.4, 0, 0], radial=0.97, drag=3, position=[0, 0.2, 0],
         size_over_life=POP, emission=1.0),
    sparks("spark", 20, [7, 13], ARCANE, emit_shape="ring", emit_size=[0.4, 0, 0], radial=0.8, position=[0, 0.5, 0], gravity=0),
])

# ---- Coleta, morte, atordoado ----
E["collect"] = (0.7, [mesh("motes", "chip", 10, [0.09, 0.18], [1.0, 2.4], [0.35, 0.65], GOLD, emit_shape="ring", emit_size=[0.35, 0, 0], spread=0.06, orbit=[160, 320], emission=1.9)])
E["bless"] = (0.9, [mesh("motes", "chip", 16, [0.1, 0.22], [1.2, 2.8], [0.45, 0.85], LEAF, emit_shape="ring", emit_size=[0.5, 0, 0], spread=0.05, orbit=[140, 280], emission=1.7)])
E["death"] = (1.0, [
    flash(1.3, "#e8d8ff", 0.09, emission=2.0),
    mesh("ash", "puff", 11, [0.3, 0.62], [1.2, 3.2], [0.4, 0.8], [[0, "#cbb0f0"], [0.25, "#6c4e90"], [1, "#2e2438"]], drag=3.6, gravity=1.2, size_over_life=POP, emission=1.0),
    mesh("bits", "chip", 9, [0.12, 0.26], [2.4, 5.0], [0.4, 0.75], [[0, "#d8b8ff"], [1, "#5c3c88"]], spread=0.6, gravity=-9, spin=[200, 700]),
    mesh("soul", "drop", 6, [0.14, 0.26], [1.0, 2.4], [0.6, 1.0], [[0, "#ffffff"], [0.4, "#dcc0ff"], [1, "#9868e0"]], spread=0.12, orient="velocity", emission=1.8,
         emit_shape="sphere", emit_size=[0.3, 0, 0]),
])
E["water"] = (0.6, [
    mesh("drops", "drop", 11, [0.1, 0.24], [1.8, 3.8], [0.3, 0.55], [[0, "#f4fcff"], [1, "#8cc4e0"]], spread=0.2, gravity=-10, orient="velocity", emission=1.0),
    mesh("rim", "puff", 7, [0.12, 0.24], [0.8, 1.6], [0.25, 0.45], [[0, "#f4fcff"], [1, "#a8d4e8"]], emit_shape="ring", emit_size=[0.15, 0, 0], radial=0.95, drag=3, size_over_life=POP, emission=0.95),
])
E["stun"] = (1.0, [mesh("stars", "star", 3, [0.24, 0.3], [0, 0], [1.0, 1.0], GOLD, emit_shape="ring", emit_size=[0.45, 0, 0], emit_sweep=True, orbit=[540, 540],
                        orient="camera", spin=[0, 0], size_over_life=[[0, 0], [0.1, 1], [0.88, 1], [1, 0]], emission=1.5, shade=0.55)])

for name, (duration, layers) in E.items():
    spec = {"format": "maneki-vfx/0", "name": name, "space": "3d", "duration": duration, "layers": layers}
    with open(os.path.join(OUT, name + ".vfx.json"), "w", encoding="utf8", newline="\n") as f:
        json.dump(spec, f, ensure_ascii=False, indent=1)
with open(os.path.join(OUT, "assets.json"), "w", encoding="utf8", newline="\n") as f:
    json.dump({"assets": {m: {"path": "meshes/%s.res" % m, "kind": "mesh", "description": "Peça low poly (tools/vfx/make_meshes.gd)"} for m in MESHES}}, f, ensure_ascii=False, indent=1)
print(len(E), "efeitos")

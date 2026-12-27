extends RefCounted
## Organic, layered combat effects built by code: irregular weapon arcs
## (Catmull-Rom curves drawn as dissolving ribbons), velocity streak sparks,
## bouncing fragments, dust that spreads and erodes, ground shockwaves with
## ragged fronts, projectiles with trails and crackling beams.
##
## Every effect is thought in layers: motion -> trail -> secondary particles ->
## impact -> dissipation. Each peer builds them locally from the combat events
## it already receives; nothing here travels over the network or touches
## gameplay. Particles live in one shared pool (vfx_pool.gd).
##
## `enabled = false` restores the previous geometric effects (VFX lab compare).

const VfxPool = preload("res://scripts/combat/vfx_pool.gd")
const Ribbon = preload("res://scripts/combat/vfx_ribbon.gd")
const GameVfx = preload("res://scripts/combat/game_vfx.gd")
const SHOCK_SHADER := preload("res://shaders/vfx_shock.gdshader")
const MAX_SHOCKS := 18

static var enabled := true

## Weapon and attack arcs. core/edge: ribbon colours. width: band width as a
## share of the reach. arc: degrees swept. time: seconds for the head to
## travel. rise: height (m) at the start and at the end of the cut, so every
## swing is a diagonal, never a flat disc. sparks/embers/dust: what the head
## sheds while it travels.
const SWINGS := {
	"guardian": {"core": "fffaf0", "edge": "f0b347", "width": 0.34, "arc": 150.0, "time": 0.12,
		"rise": [1.3, 0.55], "ragged": 0.4, "sparks": "ffd27a", "rate": 9.0},
	"guardian_spin": {"core": "fffaf0", "edge": "f0b347", "width": 0.2, "arc": 330.0, "time": 0.2,
		"rise": [0.95, 0.75], "ragged": 0.6, "sparks": "ffd27a", "rate": 5.0, "opacity": 0.8},
	"dual": {"core": "ffffff", "edge": "8ec2ff", "width": 0.24, "arc": 155.0, "time": 0.09,
		"rise": [1.55, 0.4], "ragged": 0.3, "sparks": "e4f2ff", "rate": 9.0},
	"dual_spin": {"core": "ffffff", "edge": "8ec2ff", "width": 0.2, "arc": 300.0, "time": 0.16,
		"rise": [1.05, 0.7], "ragged": 0.4, "sparks": "e4f2ff", "rate": 6.0, "opacity": 0.85},
	"club": {"core": "f6ecd8", "edge": "a08058", "width": 0.3, "arc": 125.0, "time": 0.15,
		"rise": [1.35, 0.4], "ragged": 0.6, "dust": "b39a7a", "rate": 4.0},
	"claw": {"core": "ffffff", "edge": "d8d0c0", "width": 0.1, "arc": 70.0, "time": 0.09,
		"rise": [0.95, 0.5], "ragged": 0.3, "claws": 3},
	"ice_claw": {"core": "ffffff", "edge": "7cc8f0", "width": 0.1, "arc": 70.0, "time": 0.09,
		"rise": [0.95, 0.5], "ragged": 0.3, "claws": 3},
	"venom_claw": {"core": "f2ffd8", "edge": "9ad04a", "width": 0.11, "arc": 75.0, "time": 0.1,
		"rise": [0.8, 0.4], "ragged": 0.35, "claws": 2, "embers": "b8ec6a", "rate": 6.0},
	"flame": {"core": "fff4b8", "edge": "ff6a1c", "width": 0.32, "arc": 120.0, "time": 0.13,
		"rise": [1.2, 0.45], "ragged": 0.75, "embers": "ff9a3c", "rate": 14.0},
	"arc": {"core": "f0ffff", "edge": "34c4ff", "width": 0.26, "arc": 125.0, "time": 0.1,
		"rise": [1.15, 0.55], "ragged": 0.55, "sparks": "8ff4ff", "rate": 12.0, "jitter": 0.07},
	"troll": {"core": "eee4d2", "edge": "8c7c68", "width": 0.36, "arc": 160.0, "time": 0.2,
		"rise": [2.6, 0.5], "ragged": 0.7, "dust": "a89578", "rate": 5.0},
	"ice_sweep": {"core": "ffffff", "edge": "8ccdf0", "width": 0.36, "arc": 160.0, "time": 0.2,
		"rise": [2.6, 0.5], "ragged": 0.7, "dust": "d8f4ff", "rate": 5.0},
	# formas do Druida (spirit_fx.gd)
	"tiger": {"core": "f2fff6", "edge": "3fe08a", "width": 0.13, "arc": 105.0, "time": 0.09,
		"rise": [1.15, 0.4], "ragged": 0.3, "claws": 3, "embers": "6cf0a8", "rate": 5.0},
	"bear": {"core": "f4ffe6", "edge": "74cf52", "width": 0.2, "arc": 125.0, "time": 0.14,
		"rise": [1.7, 0.4], "ragged": 0.45, "claws": 3, "embers": "a4e87a", "rate": 5.0},
	"primal": {"core": "f0fdff", "edge": "35d2ff", "width": 0.27, "arc": 120.0, "time": 0.13,      # punho do Gorila, presa do Elefante
		"rise": [1.7, 0.4], "ragged": 0.5, "embers": "8cecff", "rate": 5.0},
	"sentinel": {"core": "fff2cc", "edge": "ff9a40", "width": 0.34, "arc": 106.0, "time": 0.17,
		"rise": [2.2, 0.6], "ragged": 0.6, "embers": "ffb760", "rate": 10.0},
	"bone_sword": {"core": "f4fff3", "edge": "1be0bc", "width": 0.18, "arc": 108.0, "time": 0.2,
		"rise": [1.55, 0.52], "ragged": 0.25, "embers": "a4ffe7", "rate": 4.0},
	# Necromante: foice espectral
	"reap": {"core": "d8fff0", "edge": "2ad894", "width": 0.28, "arc": 145.0, "time": 0.12,
		"rise": [1.3, 0.5], "ragged": 0.45, "embers": "6ff5c0", "rate": 10.0},
	"reap_spin": {"core": "d8fff0", "edge": "2ad894", "width": 0.22, "arc": 340.0, "time": 0.2,
		"rise": [1.0, 0.75], "ragged": 0.55, "embers": "6ff5c0", "rate": 8.0, "opacity": 0.85},
}

## Projectile and dash trails: ribbon colours, width (m), how long each point
## lives, and what the head sheds.
const TRAILS := {
	"arrow": {"core": "ffffff", "edge": "e8d6a8", "width": 0.07, "life": 0.13},
	"tower_arrow": {"core": "fff2d0", "edge": "ff9a40", "width": 0.08, "life": 0.15, "embers": "ffb060", "rate": 3.0},
	"bullet": {"core": "ffffff", "edge": "ffcf7a", "width": 0.09, "life": 0.08},
	"bullet_hot": {"core": "fff6d8", "edge": "ff9a30", "width": 0.15, "life": 0.12, "embers": "ffb450", "rate": 5.0},
	"quarrel": {"core": "ffffff", "edge": "e8d6a8", "width": 0.055, "life": 0.09},
	"quarrel_hot": {"core": "fff6d8", "edge": "ff9a30", "width": 0.1, "life": 0.12, "embers": "ffb450", "rate": 4.0},
	"bolt": {"core": "f4ffff", "edge": "4ab8f0", "width": 0.2, "life": 0.18, "embers": "9ae6ff", "rate": 7.0},
	"orb": {"core": "d8f0ff", "edge": "4a8cf0", "width": 0.32, "life": 0.24, "embers": "a8dcff", "rate": 9.0},
	"fire_bolt": {"core": "fff6d0", "edge": "ff8a24", "width": 0.2, "life": 0.2, "embers": "ffb450", "rate": 9.0},
	"fire_orb": {"core": "fff0b8", "edge": "ff7a18", "width": 0.36, "life": 0.28, "embers": "ffb450", "rate": 13.0},
	"thunder_bolt": {"core": "ffffff", "edge": "ffd84a", "width": 0.17, "life": 0.13, "sparks": "fff2a8", "rate": 6.0},
	"thunder_orb": {"core": "ffffff", "edge": "ffd84a", "width": 0.3, "life": 0.18, "sparks": "fff2a8", "rate": 9.0},
	# golpes escolhidos na fogueira (basic_fx.gd)
	"ice_shard": {"core": "f4ffff", "edge": "4ab8f0", "width": 0.09, "life": 0.1},
	"fire_shard": {"core": "fff6d0", "edge": "ff8a24", "width": 0.1, "life": 0.12, "embers": "ffb450", "rate": 3.0},
	"thunder_shard": {"core": "ffffff", "edge": "ffd84a", "width": 0.08, "life": 0.08, "sparks": "fff2a8", "rate": 3.0},
	"ice_lance": {"core": "f4ffff", "edge": "4ab8f0", "width": 0.34, "life": 0.22, "embers": "9ae6ff", "rate": 12.0},
	"fire_lance": {"core": "fff0b8", "edge": "ff7a18", "width": 0.4, "life": 0.24, "embers": "ffb450", "rate": 14.0},
	"thunder_lance": {"core": "ffffff", "edge": "ffd84a", "width": 0.3, "life": 0.16, "sparks": "fff2a8", "rate": 12.0},
	"long_arrow": {"core": "fffbe8", "edge": "ffc860", "width": 0.2, "life": 0.24, "embers": "ffe0a0", "rate": 5.0},
	"swift_arrow": {"core": "f4ffe8", "edge": "8ae06a", "width": 0.07, "life": 0.1},
	"ice_dart": {"core": "f4ffff", "edge": "4ab8f0", "width": 0.08, "life": 0.12},
	"fire_dart": {"core": "fff6d0", "edge": "ff8a24", "width": 0.09, "life": 0.13, "embers": "ffb450", "rate": 2.0},
	"thunder_dart": {"core": "ffffff", "edge": "ffd84a", "width": 0.08, "life": 0.1, "sparks": "fff2a8", "rate": 2.0},
	"wind_blade": {"core": "fff8dc", "edge": "f0b347", "width": 0.6, "life": 0.13, "embers": "ffd97a", "rate": 5.0, "opacity": 0.45},
	"cross_blade": {"core": "ffffff", "edge": "8ec2ff", "width": 0.5, "life": 0.12, "sparks": "e4f2ff", "rate": 6.0, "opacity": 0.45},
	"splinter_arrow": {"core": "fff2d0", "edge": "d08a4a", "width": 0.12, "life": 0.16, "shards": "9a6a3c", "rate": 2.0},
	"pierce_arrow": {"core": "ffffff", "edge": "9adfe8", "width": 0.16, "life": 0.2, "opacity": 0.85},
	"deadeye": {"core": "ffffff", "edge": "ffcf7a", "width": 0.13, "life": 0.18},
	"deadeye_hot": {"core": "fff6d8", "edge": "ff9a30", "width": 0.19, "life": 0.2, "embers": "ffb450", "rate": 6.0},
	"stone": {"core": "d8c8ae", "edge": "8c7a62", "width": 0.34, "life": 0.2, "dust": "b39a7a", "rate": 3.0, "opacity": 0.5},
	"life_seed": {"core": "fbffd8", "edge": "9ae04a", "width": 0.16, "life": 0.22, "embers": "d8ff8a", "rate": 6.0},
	"vine": {"core": "eaffc8", "edge": "6cc43c", "width": 0.42, "life": 0.16, "shards": "6cc44c", "rate": 4.0, "opacity": 0.75},
	"thorn": {"core": "eaffc8", "edge": "4fa83c", "width": 0.11, "life": 0.16, "shards": "6cc44c", "rate": 2.5},
	"feather": {"core": "f4fff8", "edge": "46e29a", "width": 0.13, "life": 0.16, "embers": "8cf5c0", "rate": 3.0},
	"rune_feather": {"core": "f2fdff", "edge": "35d2ff", "width": 0.13, "life": 0.16, "embers": "8cecff", "rate": 3.0},
	"spirit_rune": {"core": "ecfcff", "edge": "2cc6f5", "width": 0.26, "life": 0.3, "embers": "8cecff", "rate": 6.0, "opacity": 0.85},
	"rune_gale": {"core": "f4fdff", "edge": "7fdcf5", "width": 0.2, "life": 0.26, "opacity": 0.8},
	"sonar": {"core": "eafffb", "edge": "2fc9c0", "width": 0.24, "life": 0.16, "embers": "9af0e6", "rate": 5.0, "opacity": 0.75},
	"spirit": {"core": "eafff2", "edge": "34d884", "width": 0.26, "life": 0.3, "embers": "7cf2b0", "rate": 6.0, "opacity": 0.85},
	"spirit_water": {"core": "f0fffd", "edge": "2bb8c4", "width": 0.3, "life": 0.32, "drips": "9af0e6", "rate": 4.0, "opacity": 0.9},
	"gale": {"core": "f6fffa", "edge": "8ff0c4", "width": 0.2, "life": 0.26, "opacity": 0.8},
	"blade": {"core": "ffffff", "edge": "8ec2ff", "width": 0.5, "life": 0.16, "sparks": "e4f2ff", "rate": 8.0},
	"soul": {"core": "eafff4", "edge": "7a52c4", "width": 0.34, "life": 0.26, "embers": "7cf2c0", "rate": 12.0},
	"acid": {"core": "f2ffcc", "edge": "6fae36", "width": 0.2, "life": 0.2, "drips": "9fd65a", "rate": 6.0},
	# Ground trails lie flat on the floor: a streak of scuffed dust, not a beam.
	"dash": {"core": "e8dcc4", "edge": "a89070", "width": 0.6, "life": 0.3, "dust": "d6c3a5", "rate": 3.5, "flat": true, "opacity": 0.6},
	"lunge": {"core": "d8c8ae", "edge": "8c7a62", "width": 0.6, "life": 0.3, "dust": "b39a7a", "rate": 3.0, "flat": true, "opacity": 0.6},
	"ice_lunge": {"core": "f2faff", "edge": "9cc8e4", "width": 0.6, "life": 0.3, "dust": "e4f0fa", "rate": 3.0, "flat": true, "opacity": 0.6},
	"ember_lunge": {"core": "ffe0a0", "edge": "ff6a1c", "width": 0.55, "life": 0.3, "embers": "ff9a3c", "rate": 8.0, "flat": true, "opacity": 0.75},
	"spark_lunge": {"core": "e0fcff", "edge": "34c4ff", "width": 0.55, "life": 0.28, "sparks": "8ff4ff", "rate": 7.0, "flat": true, "opacity": 0.75},
	# rastro da ponta da arma durante um poder (created_hero_visual.gd)
	"power_gold": {"core": "fff4cc", "edge": "ffa51e", "width": 0.26, "life": 0.2, "embers": "ffc860", "rate": 7.0, "opacity": 0.9},
	"power_steel": {"core": "ffffff", "edge": "6fb4ff", "width": 0.24, "life": 0.18, "sparks": "e4f2ff", "rate": 6.0, "opacity": 0.9},
	"power_ice": {"core": "f4ffff", "edge": "35a8f5", "width": 0.24, "life": 0.26, "embers": "9ae6ff", "rate": 9.0, "opacity": 0.9},
	"power_fire": {"core": "fff0b8", "edge": "ff6a14", "width": 0.26, "life": 0.26, "embers": "ffb450", "rate": 11.0, "opacity": 0.9},
	"power_volt": {"core": "ffffff", "edge": "ffcf3a", "width": 0.2, "life": 0.18, "sparks": "fff2a8", "rate": 9.0, "opacity": 0.9},
	"rain_arrow": {"core": "fbffe8", "edge": "9be04c", "width": 0.1, "life": 0.12, "opacity": 0.9},
	"power_leaf": {"core": "f6ffd8", "edge": "7fd63c", "width": 0.22, "life": 0.24, "embers": "c8ff8a", "rate": 7.0, "opacity": 0.85},
	"power_necro": {"core": "d8fff0", "edge": "2ad894", "width": 0.24, "life": 0.26, "embers": "6ff5c0", "rate": 9.0, "opacity": 0.9},
	"necro_bolt": {"core": "d8fff0", "edge": "2ad894", "width": 0.2, "life": 0.18, "embers": "6ff5c0", "rate": 8.0},
	"necro_plague": {"core": "d8fff0", "edge": "44e672", "width": 0.34, "life": 0.24, "embers": "78f59a", "rate": 11.0},
	"bone_bolt": {"core": "f4efe2", "edge": "2ad894", "width": 0.22, "life": 0.18, "embers": "6ff5c0", "rate": 7.0},
	"blight_shard": {"core": "d8fff0", "edge": "44e672", "width": 0.1, "life": 0.12, "embers": "78f59a", "rate": 3.0},
	"necro_skull": {"core": "f4efe2", "edge": "2ad894", "width": 0.32, "life": 0.22, "embers": "6ff5c0", "rate": 9.0},
	# Airborne swoop: a thin streak that follows the flyer in the air.
	"swoop": {"core": "ffe8e0", "edge": "a04a6a", "width": 0.22, "life": 0.22, "embers": "ff8a5c", "rate": 4.0, "opacity": 0.7},
	"ice_swoop": {"core": "ffffff", "edge": "8ccdf0", "width": 0.26, "life": 0.24, "embers": "d8f4ff", "rate": 4.0, "opacity": 0.75},
}

## Impacts: sparks / shards / dust / embers counts, colours and a small ground
## shock for the heavy ones. Always in addition to the GameVfx piece.
const IMPACTS := {
	"impact": {"sparks": [7, "ffe7a8", 5.5], "embers": [3, "fff4cc"]},
	"impact_big": {"sparks": [13, "ffd27a", 7.0], "shards": [5, "d8c8a8", 4.0], "dust": [3, "c8b494"], "shock": [1.3, "ffe0a0"]},
	"block": {"sparks": [12, "e8f6ff", 8.0], "embers": [3, "ffffff"]},
	"hurt": {"sparks": [6, "ff8a70", 4.0], "shards": [5, "c8302a", 3.0]},
	"arrow_hit": {"sparks": [6, "fff0c8", 5.0], "shards": [3, "8a6a44", 3.0]},
	"spell_hit": {"sparks": [6, "bff0ff", 4.5], "embers": [9, "9ae6ff"]},
	"fire_hit": {"sparks": [8, "ffd27a", 5.5], "embers": [10, "ffa040"]},
	"thunder_hit": {"sparks": [12, "fff2a8", 7.5], "embers": [4, "fffbe0"]},
	"spirit_hit": {"sparks": [8, "b8ffd8", 5.0], "embers": [7, "4fe89a"]},
	"thorn_hit": {"shards": [6, "6cc44c", 3.5], "sparks": [4, "e0ffb0", 4.0]},
	"perfect_dodge": {"sparks": [10, "aef6ff", 5.0], "embers": [8, "ffe08a"]},
	"enemy_death": {"embers": [14, "c99aff"], "dust": [5, "4a3a58"], "shards": [6, "6b4a8a", 3.5]},
	"boss_death": {"embers": [30, "e8c2ff"], "dust": [10, "4a3a58"], "shards": [14, "6b4a8a", 5.0], "shock": [4.5, "d8b0ff"]},
}


static func _c(hex: Variant) -> Color:
	return hex if hex is Color else Color(str(hex))


static func _pool(parent: Node) -> Node3D:
	return VfxPool.get_pool(parent) if parent != null else null


static func night(parent: Node) -> float:
	if parent == null or not parent.is_inside_tree():
		return 0.0
	var scene := parent.get_tree().current_scene
	var dn := scene.get_node_or_null("DayNight") if scene != null else null
	return float(dn.call("night_amount")) if dn != null and dn.has_method("night_amount") else 0.0


## A poeira é malha iluminada pela cena: a noite já escurece sozinha.
static func _lit(_parent: Node, color: Color) -> Color:
	return color


static func _flat(v: Vector3) -> Vector3:
	v.y = 0.0
	return v.normalized() if v.length_squared() > 0.0001 else Vector3.FORWARD


static func _rand_dir(up_bias := 0.3) -> Vector3:
	var d := Vector3(randf_range(-1, 1), randf_range(-0.2, 1.0) + up_bias, randf_range(-1, 1))
	return d.normalized() if d.length_squared() > 0.0001 else Vector3.UP


# --- Particle layers ---------------------------------------------------------

## Streak sparks thrown along `dir` (any direction if zero), with mixed speeds
## and sizes so they never read as one uniform burst.
static func sparks(parent: Node, pos: Vector3, dir: Vector3, color: Color, count: int, speed := 5.0, spread := 0.75, gravity := -9.0) -> void:
	var pool := _pool(parent)
	if pool == null:
		return
	for i in count:
		var d := _rand_dir(0.4)
		if dir.length_squared() > 0.001:
			d = dir.normalized().lerp(d, spread).normalized()
		var fast := randf() < 0.3
		var v := d * speed * (randf_range(0.9, 1.3) if fast else randf_range(0.3, 0.8))
		var tone := color.lerp(Color.WHITE, randf() * 0.5)
		pool.emit(VfxPool.SPARK, pos, v, randf_range(0.12, 0.22) if fast else randf_range(0.2, 0.42),
				randf_range(0.04, 0.07) if fast else randf_range(0.06, 0.11), tone, gravity, 3.0, 1.0, 0.0, 0.05)


## Fragments that fly, tumble, fall and bounce on the ground.
static func shards(parent: Node, pos: Vector3, dir: Vector3, color: Color, count: int, speed := 3.5, size := 1.0) -> void:
	var pool := _pool(parent)
	if pool == null:
		return
	for i in count:
		var d := _rand_dir(0.7)
		if dir.length_squared() > 0.001:
			d = (d + dir.normalized() * 0.6).normalized()
		# Mixed sizes: a few chunks, many chips.
		var chunk := randf() < 0.25
		var tone := color.lightened(0.12).lerp(color.darkened(0.25), randf())
		pool.emit(VfxPool.SHARD, pos, d * speed * randf_range(0.45, 1.1) * (0.7 if chunk else 1.0), randf_range(0.6, 1.1),
				(randf_range(0.16, 0.24) if chunk else randf_range(0.08, 0.14)) * size, tone, -15.0, 0.5, 1.0, 0.38)


## Dust that billows out low, grows, rises a little and erodes away.
static func dust(parent: Node, pos: Vector3, count: int, radius: float, color: Color, speed := 1.2, size := 1.0) -> void:
	if pos.z < -600.0:   # Terras Nevadas: levanta neve, não terra
		color = Color(0.90, 0.95, 0.99, color.a)
	var pool := _pool(parent)
	if pool == null:
		return
	var tone := _lit(parent, color)
	for i in count:
		var a := randf() * TAU
		var r := sqrt(randf()) * radius * 0.6
		var out := Vector3(cos(a), 0, sin(a))
		var v := out * speed * randf_range(0.5, 1.2) + Vector3(0, randf_range(0.15, 0.6), 0)
		pool.emit(VfxPool.DUST, pos + out * r + Vector3(0, 0.08, 0), v, randf_range(0.6, 1.15),
				randf_range(0.22, 0.42) * size * (0.7 + radius * 0.25), tone.lerp(tone.lightened(0.15), randf()), 0.35, 2.6, 2.3)


## Bolas de fogo facetadas: brancas, laranja e depois fuligem, encolhendo.
static func fire(parent: Node, pos: Vector3, dir: Vector3, count: int, speed := 3.0, size := 0.4, spread := 0.6, rise := 2.0) -> void:
	var pool := _pool(parent)
	if pool == null:
		return
	for i in count:
		var d := _rand_dir(0.2)
		if dir.length_squared() > 0.001:
			d = dir.normalized().lerp(d, spread).normalized()
		pool.emit(VfxPool.FIRE, pos + d * randf() * size * 0.4, d * speed * randf_range(0.35, 1.1), randf_range(0.28, 0.6),
				size * randf_range(0.6, 1.15), Color.WHITE, rise, 3.2, 1.35)


## Glowing motes that drift upward and wink out.
static func embers(parent: Node, pos: Vector3, color: Color, count: int, rise := 1.4, spread := 0.7, size := 1.0) -> void:
	var pool := _pool(parent)
	if pool == null:
		return
	for i in count:
		var v := Vector3(randf_range(-1, 1) * spread, randf_range(0.4, 1.0) * rise, randf_range(-1, 1) * spread)
		pool.emit(VfxPool.EMBER, pos + Vector3(randf_range(-0.15, 0.15), 0, randf_range(-0.15, 0.15)), v,
				randf_range(0.4, 0.85), randf_range(0.05, 0.1) * size, color.lerp(Color.WHITE, randf() * 0.35), 0.5, 1.4, 0.4)


## Motes drawn in from all around toward `center`, arriving after `time`:
## energy gathering before a spell or a heavy blow.
static func converge(parent: Node, center: Vector3, color: Color, count: int, radius := 1.4, time := 0.6) -> void:
	var pool := _pool(parent)
	if pool == null:
		return
	time = maxf(time, 0.12)
	for i in count:
		var a := randf() * TAU
		var from := center + Vector3(cos(a) * radius, randf_range(-0.3, 0.7) * radius * 0.6, sin(a) * radius) * randf_range(0.6, 1.0)
		var life := time * randf_range(0.55, 1.0)
		pool.emit(VfxPool.EMBER, from, (center - from) / life, life, randf_range(0.05, 0.09),
				color.lerp(Color.WHITE, randf() * 0.4), 0.0, 0.0, 0.35)


# --- Ground ------------------------------------------------------------------

## A shockwave on the ground: ragged front, scuffed wash, optional cracks,
## breaking apart as it fades. opts: time, cracks, scorch, thickness, wobble, dark.
static func shockwave(parent: Node, pos: Vector3, radius: float, color: Color, opts := {}) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	if parent.get_tree().get_nodes_in_group("organic_shock").size() >= MAX_SHOCKS:
		return
	var time := float(opts.get("time", 0.42))
	var mat := ShaderMaterial.new()
	mat.shader = SHOCK_SHADER
	mat.set_shader_parameter("color", color)
	mat.set_shader_parameter("dark_color", _c(opts.get("dark", Color(0.16, 0.12, 0.08, 0.55))))
	mat.set_shader_parameter("thickness", float(opts.get("thickness", 0.16)))
	mat.set_shader_parameter("wobble", float(opts.get("wobble", 0.24)))
	mat.set_shader_parameter("cracks", float(opts.get("cracks", 0.0)))
	mat.set_shader_parameter("scorch", float(opts.get("scorch", 0.3)))
	mat.set_shader_parameter("seed", randf() * 50.0)
	mat.render_priority = 1
	var node := MeshInstance3D.new()
	node.add_to_group("organic_shock")
	node.mesh = GameVfx.ground_sheet(pos, radius * 2.2, randf() * TAU)
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	var gy := WorldTerrain.height_at(pos.x, pos.z)
	var y := gy if absf(pos.y - gy) < 1.2 else pos.y
	node.global_position = Vector3(pos.x, y + 0.14, pos.z)  # above the dirt trail mesh
	var tween := node.create_tween()
	tween.set_parallel(true)
	tween.tween_method(func(v: float) -> void: mat.set_shader_parameter("progress", v), 0.05, 1.0, time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	tween.tween_method(func(v: float) -> void: mat.set_shader_parameter("fade", v), 1.0, 0.0, time * 1.25).set_delay(time * 0.35).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(node.queue_free)


## Heavy blow on the ground: shock, cracks, dust, flying stones, a Pixel FX
## landing effect left to the caller.
static func slam(parent: Node, pos: Vector3, radius: float, ring: Color, rock: Color, dust_color: Color, heavy := 1.0) -> void:
	shockwave(parent, pos, radius, ring, {"time": 0.38 + 0.12 * heavy, "cracks": clampf(heavy - 0.3, 0.0, 1.0), "scorch": 0.4, "thickness": 0.14 + 0.05 * heavy})
	dust(parent, pos, int(4 + 5 * heavy), radius * 0.9, dust_color, 1.4 + heavy, 0.9 + heavy * 0.3)
	shards(parent, pos + Vector3(0, 0.15, 0), Vector3.UP, rock, int(4 + 6 * heavy), 3.0 + 1.8 * heavy, 0.9 + heavy * 0.3)


# --- Ribbons -----------------------------------------------------------------

## A weapon or claw arc in front of `origin` (feet), facing `yaw`. The curve is
## jittered control points through a Catmull-Rom spline, diagonal (rise), wider
## toward the end of the cut, dissolving from its tail.
static func swing(parent: Node, origin: Vector3, yaw: float, reach: float, style := "guardian", flip := false) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var spec: Dictionary = SWINGS.get(style, SWINGS["guardian"])
	var claws := int(spec.get("claws", 1))
	var forward := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	for c in claws:
		var lateral := (c - (claws - 1) * 0.5) * 0.2
		_arc(parent, origin + right * lateral, forward, reach * (1.0 - absf(lateral) * 0.4), spec, flip, c * 0.018)


## Terceiro golpe do Guardião: a lâmina desce reta na frente e a pancada no chão se abre em
## volta até `reach`, que é até onde o golpe fere.
static func smash(parent: Node, origin: Vector3, yaw: float, reach: float) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var forward := Vector3(-sin(yaw), 0, -cos(yaw))
	var front := origin + forward * reach * 0.55
	if Ribbon.can_spawn():
		var spec: Dictionary = SWINGS["guardian"]
		var hub := origin + forward * 0.25 + Vector3(0, 1.25, 0)
		var points := PackedVector3Array()
		for k in 6:
			var turn := lerpf(2.0, -0.75, k / 5.0)      # de trás da cabeça até o chão
			points.append(hub + (forward * cos(turn) + Vector3.UP * sin(turn)) * reach * lerpf(0.55, 0.72, k / 5.0))
		var curve := Ribbon.catmull_rom(points, 7)
		var widths := PackedFloat32Array()
		var sides := PackedVector3Array()
		for i in curve.size():
			var u := float(i) / (curve.size() - 1)
			widths.append(reach * 0.36 * (0.3 + 0.7 * pow(sin(PI * minf(u * 1.05, 1.0)), 0.6)))
			sides.append((curve[i] - hub).normalized())
		var ribbon: MeshInstance3D = Ribbon.new()
		ribbon.set_depth_tested()
		ribbon.sides = sides
		ribbon.sweep_time = 0.06
		ribbon.trail = 0.85
		ribbon.dissolve_time = 0.2
		ribbon.set_colors(_c(spec["core"]), _c(spec["edge"]))
		ribbon.set_param("raggedness", 0.35)
		ribbon.set_param("core_bias", 0.6)
		_head_emission(ribbon, spec)
		ribbon.start_sweep(parent, curve, widths)
	shockwave(parent, origin, reach, Color("ffd79a"), {"time": 0.3, "thickness": 0.13, "scorch": 0.0})
	shockwave(parent, front, reach * 0.5, Color("fff0cf"), {"time": 0.24, "cracks": 0.9, "scorch": 0.35, "thickness": 0.18})
	dust(parent, front, 7, reach * 0.4, Color("b39a7a"), 2.6, 1.1)
	shards(parent, front + Vector3(0, 0.1, 0), (Vector3.UP + forward * 0.5).normalized(), Color("9a8f80"), 7, 4.6, 1.0)
	sparks(parent, front + Vector3(0, 0.15, 0), (forward + Vector3.UP * 0.6).normalized(), Color("ffd27a"), 10, 7.0, 0.7)


static func _arc(parent: Node, origin: Vector3, forward: Vector3, reach: float, spec: Dictionary, flip: bool, delay: float) -> void:
	if not Ribbon.can_spawn():
		return
	var arc := deg_to_rad(float(spec["arc"]))
	var turn := -1.0 if flip else 1.0
	var rise: Array = spec["rise"]
	var h0 := float(rise[1] if flip else rise[0])
	var h1 := float(rise[0] if flip else rise[1])
	var ctrl := PackedVector3Array()
	var count := 5 if arc < PI else 9
	var lean := randf_range(-0.12, 0.12)
	for k in count:
		var u := float(k) / (count - 1)
		var ang := (0.5 - u) * arc * turn + lean
		var dir := forward.rotated(Vector3.UP, ang)
		# Asymmetric: the cut starts tight and opens up; small random dents.
		# A full spin stays round: it draws the circle that hurts.
		var spin := arc > PI
		var r := reach * lerpf(0.92 if spin else 0.72, 1.0, pow(u, 0.55)) * (randf_range(0.97, 1.03) if spin else randf_range(0.93, 1.07))
		var y := lerpf(h0, h1, u * u * (3.0 - 2.0 * u)) + randf_range(-0.05, 0.05)
		ctrl.append(origin + dir * r + Vector3(0, y, 0))
	var curve := Ribbon.catmull_rom(ctrl, 7)
	var widths := PackedFloat32Array()
	var sides := PackedVector3Array()
	var n := curve.size()
	var w := float(spec["width"]) * reach
	for i in n:
		var u := float(i) / (n - 1)
		widths.append(w * (0.35 + 0.65 * pow(sin(PI * minf(u * 1.12, 1.0)), 0.6)))
		var radial := curve[i] - origin
		radial.y = 0.0
		sides.append((radial.normalized() + Vector3.UP * 0.35).normalized())
	var ribbon: MeshInstance3D = Ribbon.new()
	ribbon.set_depth_tested()
	ribbon.sides = sides
	ribbon.sweep_time = float(spec["time"])
	ribbon.trail = 0.8
	ribbon.dissolve_time = 0.16 + float(spec["time"]) * 0.6
	ribbon.jitter = float(spec.get("jitter", 0.0))
	ribbon.set_colors(_c(spec["core"]), _c(spec["edge"]))
	ribbon.set_param("raggedness", float(spec.get("ragged", 0.45)))
	ribbon.set_param("opacity", float(spec.get("opacity", 1.0)))
	ribbon.set_param("core_bias", 0.55)
	ribbon.set_param("noise_scale", 4.0 + arc)
	_head_emission(ribbon, spec)
	if delay > 0.0:
		ribbon.sweep_time += delay
	ribbon.start_sweep(parent, curve, widths)


static func _head_emission(ribbon: Node, spec: Dictionary) -> void:
	var rate := float(spec.get("rate", 0.0))
	if rate <= 0.0:
		return
	if spec.has("sparks"):
		ribbon.emit_layer = VfxPool.SPARK
		ribbon.emit_color = _c(spec["sparks"])
		ribbon.emit_speed = Vector2(1.2, 3.4)
		ribbon.emit_life = Vector2(0.14, 0.3)
		ribbon.emit_size = Vector2(0.04, 0.08)
		ribbon.emit_gravity = -7.0
	elif spec.has("embers"):
		ribbon.emit_layer = VfxPool.EMBER
		ribbon.emit_color = _c(spec["embers"])
		ribbon.emit_speed = Vector2(0.3, 1.4)
		ribbon.emit_life = Vector2(0.3, 0.6)
		ribbon.emit_size = Vector2(0.05, 0.09)
		ribbon.emit_gravity = 1.2
	elif spec.has("drips"):
		ribbon.emit_layer = VfxPool.SHARD
		ribbon.emit_color = _c(spec["drips"])
		ribbon.emit_speed = Vector2(0.2, 0.9)
		ribbon.emit_life = Vector2(0.4, 0.7)
		ribbon.emit_size = Vector2(0.05, 0.09)
		ribbon.emit_gravity = -9.0
	elif spec.has("shards"):
		ribbon.emit_layer = VfxPool.SHARD
		ribbon.emit_color = _c(spec["shards"])
		ribbon.emit_speed = Vector2(0.4, 1.2)
		ribbon.emit_life = Vector2(0.4, 0.7)
		ribbon.emit_size = Vector2(0.05, 0.09)
		ribbon.emit_gravity = -6.0
	elif spec.has("dust"):
		ribbon.emit_layer = VfxPool.DUST
		ribbon.emit_color = _lit(ribbon, _c(spec["dust"])) if ribbon.is_inside_tree() else _c(spec["dust"])
		ribbon.emit_speed = Vector2(0.2, 0.8)
		ribbon.emit_life = Vector2(0.45, 0.8)
		ribbon.emit_size = Vector2(0.16, 0.28)
		ribbon.emit_gravity = 0.4
	ribbon.emit_rate = rate


## A trail glued to a moving node (projectile, dash, lunge).
static func trail(parent: Node, node: Node3D, style: String, offset := Vector3.ZERO) -> Node:
	if parent == null or node == null or not Ribbon.can_spawn():
		return null
	var spec: Dictionary = TRAILS.get(style, TRAILS["arrow"])
	var ribbon: MeshInstance3D = Ribbon.new()
	ribbon.follow_life = float(spec["life"])
	ribbon.set_colors(_c(spec["core"]), _c(spec["edge"]))
	ribbon.set_param("raggedness", 0.5)
	ribbon.set_param("tail_fade", 0.8)
	ribbon.set_param("opacity", float(spec.get("opacity", 1.0)))
	ribbon.set_flat(bool(spec.get("flat", false)))
	_head_emission(ribbon, spec)
	ribbon.emit_spread = 0.85
	ribbon.start_follow(parent, node, float(spec["width"]), offset)
	return ribbon


## A crackling beam from `origin` along `dir`: shoots out, holds, frays away,
## shedding sparks along its length.
static func beam(parent: Node, origin: Vector3, dir: Vector3, length: float, core: Color, edge: Color, width := 0.3) -> void:
	if parent == null or not parent.is_inside_tree() or not Ribbon.can_spawn() or length < 0.3:
		return
	dir = dir.normalized()
	var side := dir.cross(Vector3.UP).normalized()
	var ctrl := PackedVector3Array()
	var count := maxi(3, int(length / 1.4) + 2)
	for k in count:
		var u := float(k) / (count - 1)
		var wob := 0.0 if k == 0 or k == count - 1 else randf_range(-0.12, 0.12)
		ctrl.append(origin + dir * length * u + side * wob)
	var curve := Ribbon.catmull_rom(ctrl, 5)
	for layer in 2:
		var ribbon: MeshInstance3D = Ribbon.new()
		var widths := PackedFloat32Array()
		for i in curve.size():
			widths.append(width * (1.0 if layer == 0 else 0.4))
		ribbon.sweep_time = 0.07
		ribbon.trail = 1.0
		ribbon.hold = 0.1
		ribbon.dissolve_time = 0.22
		ribbon.ease_power = 3.0
		ribbon.jitter = 0.035 if layer == 0 else 0.015
		ribbon.set_colors(core if layer == 1 else core.lerp(edge, 0.3), edge if layer == 0 else core)
		ribbon.set_param("flow", 9.0)
		ribbon.set_param("raggedness", 0.6 if layer == 0 else 0.2)
		if layer == 0:
			ribbon.emit_layer = VfxPool.SPARK
			ribbon.emit_color = edge.lerp(Color.WHITE, 0.4)
			ribbon.emit_rate = 2.4
			ribbon.emit_speed = Vector2(0.8, 2.6)
			ribbon.emit_life = Vector2(0.15, 0.3)
		ribbon.start_sweep(parent, curve, widths)


## A jagged electric arc from a to b (mid points pushed off the line).
static func lightning(parent: Node, a: Vector3, b: Vector3, color: Color) -> void:
	if parent == null or not parent.is_inside_tree() or not Ribbon.can_spawn():
		return
	var pts := PackedVector3Array()
	var segs := 7
	var dir := b - a
	var side := dir.cross(Vector3.UP).normalized()
	for k in segs + 1:
		var u := float(k) / segs
		var off := Vector3.ZERO if k == 0 or k == segs else side * randf_range(-0.25, 0.25) + Vector3.UP * randf_range(-0.2, 0.2)
		pts.append(a + dir * u + off * dir.length() * 0.35)
	var widths := PackedFloat32Array()
	for i in pts.size():
		widths.append(0.09)
	var ribbon: MeshInstance3D = Ribbon.new()
	ribbon.sweep_time = 0.05
	ribbon.trail = 1.0
	ribbon.hold = 0.05
	ribbon.dissolve_time = 0.12
	ribbon.jitter = 0.03
	ribbon.set_colors(Color.WHITE, color)
	ribbon.set_param("raggedness", 0.2)
	ribbon.start_sweep(parent, pts, widths)


## A glowing projectile that flies from origin along dir (a gravity arc when
## `arc` > 0), trailed by a ribbon; `on_arrive` runs at the end.
static func bolt(parent: Node, origin: Vector3, dir: Vector3, length: float, style: String, speed := 32.0, arc := 0.0, on_arrive := Callable()) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.global_position = origin
	trail(parent, holder, style)
	var spec: Dictionary = TRAILS.get(style, TRAILS["bolt"])
	var glow := _c(spec.get("embers", spec.get("drips", spec["edge"])))
	var end := origin + dir.normalized() * length
	var time := maxf(length / maxf(speed, 1.0), 0.06)
	var fly := func(t: float) -> void:
		if not is_instance_valid(holder):
			return
		var p := origin.lerp(end, t) + Vector3(0, arc * 4.0 * t * (1.0 - t), 0)
		holder.global_position = p
		var pool := _pool(holder)
		if pool != null:
			# A bright core that lives a blink (it reads as the orb) and motes shed behind.
			pool.emit(VfxPool.EMBER, p, Vector3.ZERO, 0.05, 0.34, glow.lerp(Color.WHITE, 0.35), 0.0, 0.0, 0.8)
			if randf() < 0.6:
				pool.emit(VfxPool.EMBER, p, Vector3(randf_range(-0.4, 0.4), randf_range(0, 0.6), randf_range(-0.4, 0.4)), 0.3, 0.1, glow, 0.0, 2.0, 0.3)
	var tween := holder.create_tween()
	tween.tween_method(fly, 0.0, 1.0, time)
	tween.tween_callback(func() -> void:
		if on_arrive.is_valid():
			on_arrive.call(end)
		holder.queue_free())


# --- Camadas dos acertos (pixel_fx.gd) ------------------------------------------------------

## Tipos feitos só com estas camadas; os outros somam uma peça do GameVfx.
const REPLACES := ["dash_trail", "perfect_dodge", "brado", "grove", "trap_snap", "shield_dash", "rally",
	"ranger_roll", "ranger_mark", "smoke", "leaf_roll", "roots", "bear", "acid_spit", "soul_fire",
	"grave_burst", "arc_slash", "eye_beam", "flame_sting", "sentinel_rupture",
	"step_dust", "jump_dust", "land_dust", "dodge", "wood", "stone", "ore", "build", "enemy_slam", "boss_slam", "puff", "chips_wood"]


## Camadas de um tipo do PixelFx. Devolve true quando elas são o efeito inteiro.
static func companion(parent: Node, at: Vector3, kind: String, facing: Vector3) -> bool:
	if not enabled or parent == null:
		return false
	match kind:
		"impact", "impact_big", "block", "hurt", "arrow_hit", "spell_hit", "fire_hit", "thunder_hit", "thorn_hit", "spirit_hit", "enemy_death", "boss_death":
			impact(parent, at, kind, facing)
		"perfect_dodge":
			impact(parent, at, kind, facing)
			shockwave(parent, at - Vector3(0, 0.85, 0), 1.6, Color("aef6ff"), {"time": 0.3, "scorch": 0.0, "thickness": 0.1})
		"frost_nova":
			shockwave(parent, at, 3.2, Color("bff0ff"), {"time": 0.45, "cracks": 0.7, "scorch": 0.25, "dark": Color(0.3, 0.5, 0.7, 0.35)})
			embers(parent, at, Color("9ae6ff"), 10, 1.4, 1.6)
		"blink":
			embers(parent, at, Color("9ae6ff"), 8, 1.6, 0.5)
		"step_dust":
			dust(parent, at, 1, 0.1, Color("c9b48f"), 0.5, 0.5)
		"jump_dust":
			dust(parent, at, 4, 0.5, Color("c9b48f"), 1.4, 0.65)
		"dodge":
			dust(parent, at - Vector3(0, 0.1, 0), 5, 0.6, Color("c9b48f"), 1.8, 0.75)
		"land_dust":
			dust(parent, at, 6, 0.6, Color("c9b48f"), 2.0, 0.7)
		"enemy_slam":
			dust(parent, at, 9, 1.1, Color("b39a7a"), 3.0, 0.95)
			shards(parent, at + Vector3(0, 0.1, 0), Vector3.UP, Color("8a7a66"), 6, 3.6, 0.9)
		"boss_slam":
			dust(parent, at, 16, 2.2, Color("a08c70"), 4.6, 1.3)
			shards(parent, at + Vector3(0, 0.2, 0), Vector3.UP, Color("7d7062"), 14, 6.0, 1.5)
			shockwave(parent, at, 3.4, Color("e8d0a8"), {"time": 0.45, "cracks": 0.8, "scorch": 0.4})
		"wood":
			shards(parent, at, facing, Color("c39b61"), 8, 3.0, 1.0)
			shards(parent, at + Vector3(0, 0.4, 0), Vector3.ZERO, Color("6fa84a"), 7, 1.6, 0.9)
		"chips_wood":
			shards(parent, at + Vector3(0, 0.2, 0), Vector3.UP, Color("8a6a42"), 9, 3.0, 1.0)
		"puff":
			dust(parent, at, 6, 0.6, Color("8fbf4a"), 1.2, 0.6)
			embers(parent, at, Color("b8ec6a"), 6, 1.4, 0.5)
		"stone":
			shards(parent, at, facing, Color("9aa4ab"), 10, 3.4, 1.1)
			dust(parent, at - Vector3(0, 0.6, 0), 3, 0.5, Color("b8b8b0"), 0.9, 0.6)
			sparks(parent, at, facing, Color("fff0c8"), 4, 4.0)
		"ore":
			shards(parent, at, facing, Color("8f9ca6"), 6, 3.2, 1.0)
			shards(parent, at, facing, Color("6ce6d4"), 5, 3.4, 0.9)
			sparks(parent, at, facing, Color("fff4cc"), 8, 4.6)
		"build":
			sparks(parent, at, facing, Color("ffdf8a"), 7, 3.6)
			shards(parent, at, Vector3.UP, Color("d49c5d"), 6, 2.4, 0.8)
		"dash_trail":
			dust(parent, at, 4, 0.6, Color("d6c3a5"), 1.6, 0.8)
		"brado":
			shockwave(parent, at, 4.4, Color("ffd463"), {"time": 0.5, "scorch": 0.2, "thickness": 0.18})
			embers(parent, at, Color("ffe08a"), 18, 2.4, 1.6)
			dust(parent, at, 6, 2.2, Color("d6c3a5"), 2.2, 1.0)
		"grove":
			embers(parent, at, Color("b4f07a"), 10, 1.6, 0.5)
			shards(parent, at + Vector3(0, 0.3, 0), Vector3.UP, Color("72e06e"), 3, 1.4, 0.6)
		"trap_snap":
			sparks(parent, at, Vector3.UP, Color("e8eef2"), 10, 4.5)
			shards(parent, at, Vector3.UP, Color("6aa84f"), 6, 2.6, 0.7)
		"shield_dash":
			sparks(parent, at, facing, Color("ffd463"), 8, 4.0, 0.5)
			dust(parent, at, 4, 0.8, Color("d6c3a5"), 1.8, 0.8)
		"rally":
			embers(parent, at, Color("ffe08a"), 12, 2.2, 0.25)
		"ranger_roll":
			dust(parent, at, 3, 0.6, Color("d6c3a5"), 1.4, 0.7)
			shards(parent, at + Vector3(0, 0.3, 0), facing, Color("9ad86a"), 3, 1.6, 0.6)
		"ranger_mark":
			sparks(parent, at, facing, Color("c9f59c"), 8, 4.5, 0.4)
		"smoke":
			dust(parent, at - Vector3(0, 0.4, 0), 14, 1.6, Color("3a3f45"), 1.0, 1.6)
			embers(parent, at, Color("8a8f96"), 4, 0.6, 0.8)
		"leaf_roll":
			shards(parent, at, facing, Color("8ccc5a"), 7, 2.2, 0.7)
			dust(parent, at, 3, 0.6, Color("b39a7a"), 1.2, 0.7)
		"roots":
			shockwave(parent, at, 1.8, Color("a9d66b"), {"time": 0.4, "cracks": 0.8, "scorch": 0.4, "dark": Color(0.25, 0.17, 0.08, 0.6)})
			shards(parent, at + Vector3(0, 0.1, 0), Vector3.UP, Color("6b4a2c"), 8, 2.6, 0.9)
			shards(parent, at + Vector3(0, 0.1, 0), Vector3.UP, Color("8ccc5a"), 4, 2.0, 0.6)
		"bear":
			shockwave(parent, at, 2.6, Color("e0b47a"), {"time": 0.4, "cracks": 0.5, "scorch": 0.35})
			dust(parent, at, 8, 1.6, Color("a07850"), 2.0, 1.1)
			shards(parent, at, Vector3.UP, Color("8a5f36"), 8, 3.2, 0.9)
		"acid_spit":
			shards(parent, at, facing, Color("8fd45a"), 4, 1.6, 0.6)
		"soul_fire":
			embers(parent, at, Color("7cf2c0"), 6, 1.0, 0.4)
		"grave_burst":
			embers(parent, at, Color("7cf2c0"), 12, 2.0, 1.0)
			shards(parent, at, Vector3.UP, Color("e8e0c8"), 6, 3.0, 0.8)
		"arc_slash":
			sparks(parent, at, facing, Color("8ff4ff"), 10, 4.5)
		"eye_beam":
			sparks(parent, at, facing, Color("ff8a3c"), 5, 3.0)
		"flame_sting":
			embers(parent, at, Color("ff9a3c"), 10, 1.8, 0.8)
		"sentinel_rupture":
			slam(parent, at, 3.0, Color("ffd090"), Color("5b6563"), Color("9a9480"), 1.0)
		_:
			return false
	return kind in REPLACES


# --- Composite impacts -------------------------------------------------------

## Layered impact recipe at `pos`, thrown along `dir` (from attacker to target).
static func impact(parent: Node, pos: Vector3, kind: String, dir := Vector3.ZERO) -> void:
	var r: Dictionary = IMPACTS.get(kind, {})
	if r.is_empty():
		return
	if r.has("sparks"):
		var s: Array = r["sparks"]
		sparks(parent, pos, dir, _c(s[1]), int(s[0]), float(s[2]))
	if r.has("shards"):
		var s: Array = r["shards"]
		shards(parent, pos, dir, _c(s[1]), int(s[0]), float(s[2]))
	if r.has("embers"):
		var s: Array = r["embers"]
		embers(parent, pos, _c(s[1]), int(s[0]))
	if r.has("dust"):
		var s: Array = r["dust"]
		dust(parent, Vector3(pos.x, pos.y - 0.6, pos.z), int(s[0]), 0.8, _c(s[1]))
	if r.has("shock"):
		var s: Array = r["shock"]
		shockwave(parent, pos, float(s[0]), _c(s[1]), {"time": 0.3, "scorch": 0.2, "thickness": 0.12})

extends RefCounted
## Crisp world-space pixel squares (billboards) for hits, blocks, dodges, dashes,
## spells, gathering, deaths and specials. Every peer spawns them locally from
## small RPC events: no particles travel over the network, and game time is never scaled.
##
## Tuning: each RECIPE row is one effect. `size` is in world units; at the default
## isometric zoom one unit is about 51 px, so 0.1 ≈ 5 px. Keep sizes multiples of
## PIXEL so every effect shares the same apparent resolution.

const PIXEL := 0.05
const MAX_ALIVE := 48
const RECIPES := {
	# Small hit: a few bright pixels and a short flash.
	"impact": {"colors": ["fffbe8", "ffd27a", "e0773c"], "amount": 10, "size": 2.5, "speed": [2.5, 4.5],
		"life": 0.32, "gravity": -7.0, "spread": 180.0, "flat": 0.55, "flash": 6.0},
	# Combo finisher: more pixels, longer, plus a camera shake (see emit()).
	"impact_big": {"colors": ["ffffff", "ffd27a", "ff8b3d"], "amount": 22, "size": 3.0, "speed": [3.2, 6.4],
		"life": 0.42, "gravity": -8.0, "spread": 180.0, "flat": 0.5, "flash": 9.0},
	# Shield block: fast, bright, slightly blue-white sparks.
	"block": {"colors": ["ffffff", "cfefff", "ffcc63"], "amount": 14, "size": 2.0, "speed": [4.0, 7.0],
		"life": 0.24, "gravity": -3.0, "spread": 70.0, "flat": 0.2, "flash": 7.0},
	# Dodge: soft dust at the feet, low and slow.
	"dodge": {"colors": ["e3d1ae", "b39778", "7d6852"], "amount": 12, "size": 3.0, "speed": [0.9, 2.0],
		"life": 0.48, "gravity": 0.6, "spread": 180.0, "flat": 0.9, "flash": 0.0, "grow": true},
	"jump_dust": {"colors": ["ded3b5", "a49376", "7d6852"], "amount": 6, "size": 1.8, "speed": [0.75, 1.45],
		"life": 0.30, "gravity": 0.7, "spread": 180.0, "flat": 0.85, "flash": 0.0},
	"land_dust": {"colors": ["ded3b5", "a49376", "746851"], "amount": 9, "size": 1.9, "speed": [1.0, 2.1],
		"life": 0.36, "gravity": 0.7, "spread": 180.0, "flat": 1.0, "flash": 0.0},
	"water": {"colors": ["e8f6ff", "9fd3ea", "5c9fbd"], "amount": 10, "size": 1.8, "speed": [1.2, 2.4],
		"life": 0.42, "gravity": 1.2, "spread": 60.0, "flat": 0.0, "flash": 0.0},
	"food": {"colors": ["f09562", "f2c45a", "9dcc68"], "amount": 8, "size": 1.8, "speed": [1.0, 2.1],
		"life": 0.38, "gravity": 0.4, "spread": 180.0, "flat": 0.6, "flash": 0.0},
	# Directional dash streak: crisp speed-dust pixels kicking back behind the hero.
	"dash_trail": {"colors": ["fff5dc", "d9c6a0", "9e8569"], "amount": 10, "size": 2.0, "speed": [1.8, 3.8],
		"life": 0.26, "gravity": 0.2, "spread": 32.0, "flat": 0.75, "flash": 0.0, "damping": 3.5},
	# Arcanist blink: ice-white pixel ring + column (violet belongs to enemies).
	"blink": {"colors": ["ffffff", "9ae6ff", "4aa3e8"], "amount": 20, "size": 2.5, "speed": [2.4, 4.6],
		"life": 0.34, "gravity": 1.2, "spread": 180.0, "flat": 0.85, "flash": 7.0, "ring": 0.45, "damping": 4.0},
	# Perfect i-frame dodge flash: bright cyan-gold sparks.
	"perfect_dodge": {"colors": ["ffffff", "7ef0ff", "ffd86b"], "amount": 18, "size": 2.5, "speed": [3.5, 6.2],
		"life": 0.32, "gravity": -1.5, "spread": 180.0, "flat": 0.7, "flash": 8.0, "ring": 0.4},
	# Tree chop: leaves that drift and wood chips that drop.
	"wood": {"colors": ["9ccc65", "5f9a3e", "c39b61"], "amount": 12, "size": 2.0, "speed": [1.5, 3.2],
		"life": 0.7, "gravity": -4.0, "spread": 120.0, "flat": 0.3, "flash": 0.0, "damping": 2.5},
	# Mining: grey chunks with heavy gravity.
	"stone": {"colors": ["c9d0d3", "8f9ca6", "5f6b73"], "amount": 11, "size": 2.5, "speed": [2.0, 4.0],
		"life": 0.5, "gravity": -12.0, "spread": 110.0, "flat": 0.3, "flash": 0.0},
	# Ore / crystal mining: metallic glint + sparks.
	"ore": {"colors": ["fff4cc", "6ce6d4", "e09356"], "amount": 14, "size": 2.5, "speed": [2.4, 4.8],
		"life": 0.42, "gravity": -8.0, "spread": 130.0, "flat": 0.35, "flash": 5.0},
	# Building & repairing: warm hammer sparks + sawdust.
	"build": {"colors": ["ffdf8a", "d49c5d", "9c6f42"], "amount": 12, "size": 2.0, "speed": [1.6, 3.4],
		"life": 0.38, "gravity": -6.0, "spread": 140.0, "flat": 0.4, "flash": 4.0},
	# Brado: a wide golden ring of pixels plus a rising column.
	"brado": {"colors": ["fff0a8", "ffc53d", "e8902a"], "amount": 34, "size": 3.0, "speed": [5.0, 6.5],
		"life": 0.55, "gravity": 0.0, "spread": 180.0, "flat": 1.0, "flash": 0.0, "damping": 6.0, "ring": 0.5},
	# Arcanist Frost Nova: icy crystal pixel ring + upward frost shards.
	"frost_nova": {"colors": ["ffffff", "8ce8ff", "4aa3e8"], "amount": 36, "size": 3.0, "speed": [4.5, 6.8],
		"life": 0.52, "gravity": -1.5, "spread": 180.0, "flat": 0.95, "flash": 8.0, "damping": 4.5, "ring": 0.65},
	# Druid Grove & Heal: emerald-gold rising life pixels.
	"grove": {"colors": ["e6ffba", "72e06e", "3ba856"], "amount": 12, "size": 2.0, "speed": [1.4, 2.8],
		"life": 0.55, "gravity": 1.8, "spread": 40.0, "flat": 0.15, "flash": 0.0, "damping": 1.5},
	# Ranger Snare Trap snap: steel teeth sparks + scattered leaves.
	"trap_snap": {"colors": ["fff3cc", "c2cdd6", "6aa84f"], "amount": 18, "size": 2.5, "speed": [2.8, 5.2],
		"life": 0.36, "gravity": -7.0, "spread": 150.0, "flat": 0.5, "flash": 6.0},
	# Ranged hits themed by class projectile.
	"spell_hit": {"colors": ["ffffff", "9eeaff", "5fb4f0"], "amount": 14, "size": 2.5, "speed": [2.4, 4.8],
		"life": 0.34, "gravity": -2.0, "spread": 180.0, "flat": 0.45, "flash": 7.0},
	"arrow_hit": {"colors": ["ffffff", "ffe39e", "d49c54"], "amount": 10, "size": 2.0, "speed": [3.0, 5.5],
		"life": 0.28, "gravity": -6.0, "spread": 95.0, "flat": 0.35, "flash": 5.5},
	"thorn_hit": {"colors": ["d8ff99", "69d65a", "3c8f3e"], "amount": 12, "size": 2.0, "speed": [2.2, 4.4],
		"life": 0.34, "gravity": -5.0, "spread": 140.0, "flat": 0.45, "flash": 5.0},
	# --- One look per ability (design: progressao_e_classes.md, section 5) ---
	# Guardian shield dash: heavy gold sparks low to the ground.
	"shield_dash": {"colors": ["fff3c4", "ffc53d", "b8862f"], "amount": 14, "size": 2.5, "speed": [2.2, 4.0],
		"life": 0.34, "gravity": -5.0, "spread": 50.0, "flat": 0.85, "flash": 4.0, "damping": 3.0},
	# Battle Shout / rally: gold pixels rising around an ally.
	"rally": {"colors": ["fff6cf", "ffd463", "e8a33a"], "amount": 14, "size": 2.0, "speed": [1.4, 2.6],
		"life": 0.6, "gravity": 2.2, "spread": 30.0, "flat": 0.1, "flash": 3.0, "damping": 1.2},
	# Ranger roll: thin, straight light-green streaks.
	"ranger_roll": {"colors": ["f4ffe0", "b9f08a", "6fbf4a"], "amount": 10, "size": 1.5, "speed": [3.0, 5.0],
		"life": 0.22, "gravity": 0.0, "spread": 12.0, "flat": 0.9, "flash": 0.0, "damping": 5.0},
	# Ranger shot / snare: a quick light-green flick.
	"ranger_mark": {"colors": ["ffffff", "c9f59c", "78c850"], "amount": 12, "size": 2.0, "speed": [2.6, 4.6],
		"life": 0.28, "gravity": -2.0, "spread": 60.0, "flat": 0.6, "flash": 5.0, "damping": 3.0},
	# Assassin smoke: dark, slow, spreading puffs.
	"smoke": {"colors": ["4a4f55", "2f3338", "1b1e22"], "amount": 22, "size": 4.0, "speed": [1.0, 2.4],
		"life": 0.8, "gravity": 0.8, "spread": 180.0, "flat": 0.7, "flash": 0.0, "damping": 1.8, "grow": true},
	# Druid roll: leaves and earth kicked up.
	"leaf_roll": {"colors": ["b4dc6c", "5f9a3e", "8a6a42"], "amount": 12, "size": 2.0, "speed": [1.4, 3.0],
		"life": 0.5, "gravity": -3.0, "spread": 150.0, "flat": 0.6, "flash": 0.0, "damping": 2.0},
	# Druid roots: brown and moss pixels rising out of the ground.
	"roots": {"colors": ["a9d66b", "6b4a2c", "4a3320"], "amount": 16, "size": 2.5, "speed": [1.6, 3.2],
		"life": 0.55, "gravity": -2.5, "spread": 35.0, "flat": 0.05, "flash": 0.0, "damping": 1.5},
	# Druid bear form: brown fur and earth bursting out.
	"bear": {"colors": ["c79a62", "8a5f36", "4f3520"], "amount": 30, "size": 3.0, "speed": [3.0, 5.6],
		"life": 0.5, "gravity": -4.0, "spread": 180.0, "flat": 0.7, "flash": 4.0, "damping": 2.5, "ring": 0.5},
	# Player hurt splash.
	"hurt": {"colors": ["ffdfd6", "ff5a47", "a82020"], "amount": 14, "size": 2.5, "speed": [2.2, 4.8],
		"life": 0.34, "gravity": -8.0, "spread": 180.0, "flat": 0.45, "flash": 6.0},
	# Enemy ground slam / strike.
	# Slime acid spit.
	"acid_spit": {"colors": ["d9f78a", "8fd45a", "4f8f2e"], "amount": 8, "size": 2.4, "speed": [0.8, 2.2],
		"life": 0.32, "gravity": 4.0, "spread": 160.0, "flat": 0.4, "flash": 1.5},
	# Skeleton mage spells: soul fire (pale green core, violet edge = enemy magic).
	"soul_fire": {"colors": ["e9fff4", "7cf2c0", "8a5cc7"], "amount": 9, "size": 2.2, "speed": [0.8, 2.0],
		"life": 0.34, "gravity": -1.6, "spread": 180.0, "flat": 0.3, "flash": 3.0},
	"grave_burst": {"colors": ["d8ffec", "5fd39a", "6b3f9e"], "amount": 22, "size": 2.6, "speed": [2.0, 4.4],
		"life": 0.5, "gravity": -2.4, "spread": 40.0, "flat": 0.0, "flash": 5.0},
	"enemy_slam": {"colors": ["d6c3a5", "967e63", "594b3d"], "amount": 14, "size": 2.5, "speed": [2.0, 4.2],
		"life": 0.40, "gravity": -6.5, "spread": 180.0, "flat": 0.85, "flash": 0.0, "ring": 0.35},
	"boss_slam": {"colors": ["f0d8ff", "b678ff", "756152"], "amount": 32, "size": 3.5, "speed": [4.2, 7.2],
		"life": 0.52, "gravity": -5.0, "spread": 180.0, "flat": 0.9, "flash": 9.0, "ring": 0.8},
	"sentinel_rupture": {"colors": ["ffeeaf", "f3a761", "626d58"], "amount": 26, "size": 3.1, "speed": [4.1, 7.1],
		"life": 0.56, "gravity": -5.0, "spread": 180.0, "flat": 0.88, "flash": 6.5, "damping": 2.0},
	# Enemy death burst (dark rift ash + essence).
	"enemy_death": {"colors": ["e5c2ff", "8e4ec6", "2e2336"], "amount": 22, "size": 3.0, "speed": [2.2, 5.2],
		"life": 0.50, "gravity": 1.2, "spread": 180.0, "flat": 0.5, "flash": 7.0, "damping": 2.5},
	"boss_death": {"colors": ["fff3b0", "c77dff", "4a286b"], "amount": 42, "size": 3.5, "speed": [3.8, 7.5],
		"life": 0.65, "gravity": 1.6, "spread": 180.0, "flat": 0.6, "flash": 11.0, "ring": 0.9, "damping": 2.5},
}


static func emit(parent: Node, at: Vector3, kind: String, facing := Vector3.ZERO) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	if parent.get_tree().get_nodes_in_group("pixel_fx").size() >= MAX_ALIVE:
		return
	var recipe: Dictionary = RECIPES.get(kind, RECIPES["impact"])
	_spawn(parent, at, recipe, facing)
	if kind == "brado":
		var column := recipe.duplicate()
		column.merge({"amount": 14, "speed": [2.0, 3.5], "flat": 0.0, "spread": 18.0, "ring": 0.0, "gravity": -1.0, "size": 2.0}, true)
		_spawn(parent, at + Vector3(0, 0.3, 0), column, Vector3.ZERO)
	elif kind == "frost_nova":
		var shards := recipe.duplicate()
		shards.merge({"amount": 16, "speed": [2.8, 5.0], "flat": 0.1, "spread": 32.0, "ring": 0.0, "gravity": -5.0, "size": 2.0, "flash": 0.0}, true)
		_spawn(parent, at + Vector3(0, 0.25, 0), shards, Vector3.ZERO)
	elif kind == "blink":
		var sparks := recipe.duplicate()
		sparks.merge({"amount": 10, "speed": [1.8, 3.2], "flat": 0.0, "spread": 24.0, "ring": 0.0, "gravity": 1.6, "size": 2.0, "flash": 0.0}, true)
		_spawn(parent, at + Vector3(0, 0.4, 0), sparks, Vector3.ZERO)


static func _spawn(parent: Node, at: Vector3, recipe: Dictionary, facing: Vector3) -> void:
	var particles := CPUParticles3D.new()
	particles.add_to_group("pixel_fx")
	particles.emitting = false
	particles.one_shot = true
	particles.amount = int(recipe["amount"])
	particles.lifetime = float(recipe["life"])
	particles.explosiveness = 1.0
	particles.local_coords = false
	# Direction: up for fountains, along `facing` for directional sparks; `flat`
	# squashes the cone toward the ground plane so bursts read from the iso camera.
	var dir := Vector3.UP
	if facing.length_squared() > 0.01 and float(recipe["spread"]) < 180.0:
		dir = (facing.normalized() + Vector3.UP * 0.4).normalized()
	particles.direction = dir
	particles.spread = float(recipe["spread"])
	particles.flatness = float(recipe["flat"])
	var speed: Array = recipe["speed"]
	particles.initial_velocity_min = float(speed[0])
	particles.initial_velocity_max = float(speed[1])
	particles.gravity = Vector3(0, float(recipe["gravity"]), 0)
	particles.damping_min = float(recipe.get("damping", 0.0))
	particles.damping_max = float(recipe.get("damping", 0.0))
	if float(recipe.get("ring", 0.0)) > 0.0:
		particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		particles.emission_ring_axis = Vector3.UP
		particles.emission_ring_radius = float(recipe["ring"])
		particles.emission_ring_inner_radius = float(recipe["ring"]) * 0.9
		particles.emission_ring_height = 0.05
		particles.direction = Vector3(1, 0, 0)
		particles.spread = 180.0
		particles.flatness = 1.0
	# Pixels pop in, hold their size, then shrink in steps (no smooth blur).
	var curve := Curve.new()
	if recipe.get("grow", false):
		curve.add_point(Vector2(0.0, 0.6))
		curve.add_point(Vector2(0.5, 1.0))
		curve.add_point(Vector2(1.0, 0.7))
	else:
		curve.add_point(Vector2(0.0, 1.0))
		curve.add_point(Vector2(0.6, 1.0))
		curve.add_point(Vector2(1.0, 0.35))
	particles.scale_amount_curve = curve
	particles.scale_amount_min = 0.8
	particles.scale_amount_max = 1.2
	# Each pixel picks one palette color at birth (hard steps, no blending)…
	var colors: Array = recipe["colors"]
	var pick := Gradient.new()
	pick.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	pick.offsets = PackedFloat32Array([0.0, 0.34, 0.67])
	pick.colors = PackedColorArray([Color(colors[0]), Color(colors[1]), Color(colors[2])])
	particles.color_initial_ramp = pick
	# …then dims in two steps near the end of its life.
	var fade := Gradient.new()
	fade.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	fade.offsets = PackedFloat32Array([0.0, 0.65, 0.85])
	fade.colors = PackedColorArray([Color.WHITE, Color(0.82, 0.82, 0.82), Color(0.62, 0.62, 0.62)])
	particles.color_ramp = fade

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	# Draw over the character that caused them, like classic hit sparks.
	mat.no_depth_test = true
	mat.render_priority = 2
	var flash := float(recipe.get("flash", 0.0))
	if flash > 0.0:
		mat.emission_enabled = true
		mat.emission = Color(colors[0])
		mat.emission_energy_multiplier = flash * 0.15
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * PIXEL * float(recipe["size"])
	mesh.material = mat
	particles.mesh = mesh
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(particles)
	particles.global_position = at
	particles.finished.connect(particles.queue_free)
	particles.emitting = true
	if flash > 0.0:
		_flash(parent, at, Color(colors[0]), PIXEL * flash)


## One big square that blinks for two frames at the impact point.
static func _flash(parent: Node, at: Vector3, color: Color, size: float) -> void:
	var quad := MeshInstance3D.new()
	quad.add_to_group("pixel_fx")
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = color
	mat.no_depth_test = true
	mat.render_priority = 3
	mesh.material = mat
	quad.mesh = mesh
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(quad)
	quad.global_position = at
	var tween := quad.create_tween()
	tween.tween_property(quad, "scale", Vector3.ONE * 0.5, 0.06).set_trans(Tween.TRANS_LINEAR)
	tween.tween_callback(quad.queue_free)

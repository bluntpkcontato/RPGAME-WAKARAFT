extends RefCounted
## Crisp world-space pixel squares (billboards) for hits, blocks, dodges, gathering
## and the Guardian's Brado. Every peer spawns them locally from small RPC events:
## no particles travel over the network, and game time is never scaled.
##
## Tuning: each RECIPE row is one effect. `size` is in world units; at the default
## isometric zoom one unit is about 51 px, so 0.1 ≈ 5 px. Keep sizes multiples of
## PIXEL so every effect shares the same apparent resolution.

const PIXEL := 0.05
const MAX_ALIVE := 28
const RECIPES := {
	# Small hit: a few bright pixels and a short flash.
	"impact": {"colors": ["fffbe8", "ffd27a", "e0773c"], "amount": 10, "size": 2.5, "speed": [2.5, 4.5],
		"life": 0.32, "gravity": -7.0, "spread": 180.0, "flat": 0.55, "flash": 6.0},
	# Combo finisher: more pixels, longer, plus a camera shake (see emit()).
	"impact_big": {"colors": ["ffffff", "ffd27a", "ff8b3d"], "amount": 20, "size": 3.0, "speed": [3.0, 6.0],
		"life": 0.42, "gravity": -8.0, "spread": 180.0, "flat": 0.5, "flash": 9.0},
	# Shield block: fast, bright, slightly blue-white sparks.
	"block": {"colors": ["ffffff", "cfefff", "ffcc63"], "amount": 12, "size": 2.0, "speed": [4.0, 7.0],
		"life": 0.24, "gravity": -3.0, "spread": 70.0, "flat": 0.2, "flash": 7.0},
	# Dodge: soft dust at the feet, low and slow.
	"dodge": {"colors": ["d9c6a0", "ad9274", "7d6852"], "amount": 10, "size": 3.0, "speed": [0.8, 1.8],
		"life": 0.5, "gravity": 0.6, "spread": 180.0, "flat": 0.9, "flash": 0.0, "grow": true},
	# Tree chop: leaves that drift and wood chips that drop.
	"wood": {"colors": ["9ccc65", "5f9a3e", "c39b61"], "amount": 12, "size": 2.0, "speed": [1.5, 3.2],
		"life": 0.7, "gravity": -4.0, "spread": 120.0, "flat": 0.3, "flash": 0.0, "damping": 2.5},
	# Mining: grey chunks with heavy gravity.
	"stone": {"colors": ["c9d0d3", "8f9ca6", "5f6b73"], "amount": 11, "size": 2.5, "speed": [2.0, 4.0],
		"life": 0.5, "gravity": -12.0, "spread": 110.0, "flat": 0.3, "flash": 0.0},
	# Brado: a wide golden ring of pixels plus a rising column.
	"brado": {"colors": ["fff0a8", "ffc53d", "e8902a"], "amount": 34, "size": 3.0, "speed": [5.0, 6.5],
		"life": 0.55, "gravity": 0.0, "spread": 180.0, "flat": 1.0, "flash": 0.0, "damping": 6.0, "ring": 0.5},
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

extends RefCounted
## Procedural props: the clearing hearth, the players' campfire, loot chests and the
## lookout ramp. With ghost = true no lights or particles are added.

const LowPoly = preload("res://scripts/core/low_poly.gd")
const Data = preload("res://scripts/game/game_data.gd")
const Props = preload("res://scripts/world/prop_models.gd")


## Returns {"shape": Shape3D or null, "offset": Vector3, "light": OmniLight3D or null}.
static func build(kind: String, root: Node3D, _data: Dictionary, ghost: bool) -> Dictionary:
	match kind:
		"ramp":
			return _ramp(root)
		"hearth":
			return _hearth(root)
		"campfire":
			return _campfire(root, ghost)
		"chest":
			return _chest(root)
	return {"shape": null, "offset": Vector3.ZERO, "light": null}


static func _ramp(root: Node3D) -> Dictionary:
	var wood := LowPoly.material("#aa8054")
	var weathered := LowPoly.material("#8d6848")
	var beam := LowPoly.material("#5b4230")
	var height := Data.RAMP_HEIGHT
	var length := Data.RAMP_LENGTH
	var angle := rad_to_deg(atan2(height, length))
	# Local +Z is the low entrance; -Z meets the ledge. Smooth collision
	# underneath the planks lets the controller walk up without jumping steps.
	for i in 20:
		var t := (float(i) + 0.5) / 20.0
		LowPoly.box(root, weathered if i % 3 == 0 else wood, Vector3(2.4, 0.09, length / 20.0 * 1.06), Vector3(0, height * t - 0.04, length * (0.5 - t)), Vector3(angle, 0, 0))
	for side: float in [-1.0, 1.0]:
		LowPoly.box(root, beam, Vector3(0.14, 0.16, Vector2(length, height).length()), Vector3(side * 1.07, height * 0.5 - 0.15, 0), Vector3(angle, 0, 0))
		for t: float in [0.33, 0.66, 1.0]:
			LowPoly.box(root, beam, Vector3(0.15, height * t, 0.15), Vector3(side * 1.07, height * t * 0.5, length * (0.5 - t)))
	var shape := ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array([
		Vector3(-1.2, 0, length * 0.5), Vector3(1.2, 0, length * 0.5),
		Vector3(-1.2, 0, -length * 0.5), Vector3(1.2, 0, -length * 0.5),
		Vector3(-1.2, height, -length * 0.5), Vector3(1.2, height, -length * 0.5),
	])
	return {"shape": shape, "offset": Vector3.ZERO, "light": null}


## Baú de tábuas com tampa abaulada e ferragens (modelo em prop_models.gd).
static func _chest(root: Node3D) -> Dictionary:
	Props.chest(root)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.1, 0.85, 0.72)
	return {"shape": shape, "offset": Vector3(0, 0.42, 0), "light": null}


static func _hearth(root: Node3D) -> Dictionary:
	var stone_a := LowPoly.material("#8b8f93")
	var stone_b := LowPoly.material("#6f7377")
	var log_mat := LowPoly.material("#6b4a30")
	for i in 12:
		var a := i * TAU / 12.0
		var size := Vector3(0.34, 0.24 + 0.06 * sin(i * 2.7), 0.26)
		LowPoly.box(root, stone_a if i % 2 == 0 else stone_b, size,
			Vector3(cos(a) * 0.82, size.y * 0.5 - 0.02, sin(a) * 0.82), Vector3(sin(i) * 6.0, -rad_to_deg(a), 0))
	for i in 3:
		var a := i * TAU / 3.0 + 0.4
		LowPoly.limb(root, log_mat, Vector3(cos(a) * 0.55, 0.05, sin(a) * 0.55), Vector3(cos(a) * -0.05, 0.42, sin(a) * -0.05), 0.07, 0.05, 6)
	# Two log benches for resting by the fire.
	for a: float in [2.2, -0.65]:
		var center := Vector3(cos(a) * 1.85, 0.16, sin(a) * 1.85)
		var tangent := Vector3(-sin(a), 0, cos(a)) * 0.62
		LowPoly.limb(root, log_mat, center - tangent, center + tangent, 0.17, 0.16, 7)
	return {"shape": null, "offset": Vector3.ZERO, "light": null}


## Pedras, lenha, um caldeirão no tripé e a esteira de quem descansa.
static func _campfire(root: Node3D, ghost: bool) -> Dictionary:
	var stone_a := LowPoly.material("#8b8f93")
	var stone_b := LowPoly.material("#6f7377")
	var log_mat := LowPoly.material("#6b4a30")
	for i in 9:
		var a := i * TAU / 9.0
		LowPoly.box(root, stone_a if i % 2 == 0 else stone_b, Vector3(0.26, 0.18 + 0.04 * sin(i * 2.7), 0.2),
			Vector3(cos(a) * 0.52, 0.07, sin(a) * 0.52), Vector3(sin(i) * 6.0, -rad_to_deg(a), 0))
	for i in 3:
		var a := i * TAU / 3.0 + 0.4
		LowPoly.limb(root, log_mat, Vector3(cos(a) * 0.4, 0.05, sin(a) * 0.4), Vector3(cos(a) * -0.04, 0.3, sin(a) * -0.04), 0.06, 0.045, 6)
	cauldron(root, 0.62)
	# Esteira enrolada ao lado do fogo.
	LowPoly.box(root, LowPoly.material("#7d5a44"), Vector3(0.62, 0.05, 1.3), Vector3(-1.25, 0.04, 0.1), Vector3(0, 14, 0))
	LowPoly.limb(root, LowPoly.material("#a8895c"), Vector3(-1.4, 0.12, -0.45), Vector3(-0.85, 0.12, -0.58), 0.1, 0.1, 7)
	if ghost:
		return {"shape": null, "offset": Vector3.ZERO, "light": null}
	_flame(root, Vector3(0, 0.12, 0), 0.62)
	_embers(root, Vector3(0, 0.35, 0), 12, 0.16)
	var light := OmniLight3D.new()
	light.light_color = Color("#ff8a38")
	light.light_energy = 2.4
	light.omni_range = 8.5
	light.omni_attenuation = 1.5
	light.position = Vector3(0, 0.9, 0)
	root.add_child(light)
	return {"shape": null, "offset": Vector3.ZERO, "light": light}


## Caldeirão pendurado num tripé; `y` é a altura da boca do fogo.
static func cauldron(root: Node3D, y: float) -> void:
	var pole := LowPoly.material("#4b372c")
	var iron := LowPoly.material("#34373b", 0.35)
	var top := Vector3(0, y + 0.85, 0)
	for i in 3:
		var a := i * TAU / 3.0 + 1.1
		LowPoly.limb(root, pole, Vector3(cos(a) * 0.72, 0, sin(a) * 0.72), top + Vector3(cos(a), 0, sin(a)) * -0.06, 0.04, 0.03, 5)
	LowPoly.limb(root, iron, top, Vector3(0, y + 0.3, 0), 0.012, 0.012, 4)
	LowPoly.loft(root, iron, [Vector4(y - 0.05, 0.12, 0.12, 0), Vector4(y + 0.06, 0.25, 0.25, 0), Vector4(y + 0.2, 0.26, 0.26, 0), Vector4(y + 0.28, 0.22, 0.22, 0), Vector4(y + 0.31, 0.25, 0.25, 0)], 9)
	var brew := CylinderMesh.new()
	brew.top_radius = 0.21
	brew.bottom_radius = 0.21
	brew.height = 0.02
	brew.radial_segments = 9
	var surface := MeshInstance3D.new()
	surface.mesh = brew
	surface.material_override = LowPoly.material("#6fcf6a", 0.0, 0.7)
	surface.position = Vector3(0, y + 0.31, 0)
	root.add_child(surface)


static func _flame(root: Node3D, pos: Vector3, size: float) -> void:
	var outer := LowPoly.material(Color(1.0, 0.42, 0.08), 0.0, 2.5)
	var inner := LowPoly.material(Color(1.0, 0.8, 0.25), 0.0, 3.0)
	for i in 2:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = size * (0.32 if i == 0 else 0.2)
		cone.height = size * (0.9 if i == 0 else 0.65)
		cone.radial_segments = 5
		cone.rings = 0
		var flame := MeshInstance3D.new()
		flame.name = "Flame%d" % i
		flame.mesh = cone
		flame.material_override = outer if i == 0 else inner
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.position = pos + Vector3(0, cone.height * 0.5, 0)
		root.add_child(flame)


static func _embers(root: Node3D, pos: Vector3, amount: int, spread: float) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = 1.4
	particles.position = pos
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particles.emission_sphere_radius = spread
	particles.direction = Vector3.UP
	particles.spread = 18.0
	particles.gravity = Vector3(0, 0.6, 0)
	particles.initial_velocity_min = 0.4
	particles.initial_velocity_max = 1.0
	particles.scale_amount_min = 0.5
	particles.scale_amount_max = 1.0
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.05
	mesh.material = LowPoly.material(Color(1.0, 0.6, 0.2), 0.0, 4.0)
	particles.mesh = mesh
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	particles.color_ramp = fade
	root.add_child(particles)
	return particles

extends RefCounted
## Procedural camp structures: palisade walls, torches, the watchtower and the
## stone hearth upgrade. With ghost = true no lights or particles are added so
## the same shape can be reused as a blueprint.

const LowPoly = preload("res://scripts/core/low_poly.gd")


## Returns {"shape": Shape3D or null, "offset": Vector3, "light": OmniLight3D or null}.
static func build(kind: String, root: Node3D, data: Dictionary, ghost: bool) -> Dictionary:
	match kind:
		"wall":
			return _wall(root, float(data.get("length", 4.0)))
		"torch":
			return _torch(root, ghost)
		"tower":
			return _tower(root, ghost)
		"hearth":
			return _hearth(root)
	return {"shape": null, "offset": Vector3.ZERO, "light": null}


static func _wall(root: Node3D, length: float) -> Dictionary:
	var bark := LowPoly.material("#5e412a")
	var bark_light := LowPoly.material("#7a5a3a")
	var stone := LowPoly.material("#6d6a62")
	var iron := LowPoly.material("#333539", 0.35)
	var rope := LowPoly.material("#b39b6b")
	var count := maxi(int(round(length / 0.3)), 2)
	for i in count:
		var x := -length * 0.5 + (i + 0.5) * length / count
		var h := 1.55 + sin(i * 1.73) * 0.14
		var mat := bark if i % 3 != 1 else bark_light
		LowPoly.limb(root, mat, Vector3(x, -0.05, sin(i * 2.3) * 0.02), Vector3(x, h, 0), 0.155, 0.14, 6)
		LowPoly.limb(root, mat, Vector3(x, h, 0), Vector3(x, h + 0.3, 0), 0.14, 0.012, 6)
	# Heavy end posts + stone footing blocks for a fortified silhouette.
	for side: float in [-1.0, 1.0]:
		var ex := side * (length * 0.5 + 0.02)
		LowPoly.box(root, stone, Vector3(0.46, 0.32, 0.46), Vector3(ex, 0.16, 0))
		LowPoly.limb(root, bark, Vector3(ex, 0.2, 0), Vector3(ex, 1.95, 0), 0.19, 0.17, 6)
		LowPoly.box(root, iron, Vector3(0.36, 0.08, 0.36), Vector3(ex, 1.45, 0))
	for y: float in [0.45, 1.2]:
		LowPoly.box(root, bark_light, Vector3(length + 0.1, 0.12, 0.1), Vector3(0, y, -0.18))
		LowPoly.box(root, rope, Vector3(length * 0.98, 0.05, 0.34), Vector3(0, y + 0.08, 0))
	var shape := BoxShape3D.new()
	shape.size = Vector3(length, 1.9, 0.42)
	return {"shape": shape, "offset": Vector3(0, 0.95, 0), "light": null}


static func _torch(root: Node3D, ghost: bool) -> Dictionary:
	var wood := LowPoly.material("#5c3f29")
	var iron := LowPoly.material("#3c3f44", 0.3)
	LowPoly.limb(root, wood, Vector3(0, -0.05, 0), Vector3(0, 1.6, 0), 0.09, 0.07, 6)
	LowPoly.box(root, iron, Vector3(0.24, 0.05, 0.05), Vector3(0, 1.3, 0))
	LowPoly.loft(root, iron, [
		Vector4(1.55, 0.08, 0.08, 0), Vector4(1.68, 0.2, 0.2, 0), Vector4(1.78, 0.22, 0.22, 0),
	], 7)
	for i in 4:
		var a := i * TAU / 4.0
		LowPoly.box(root, iron, Vector3(0.12, 0.05, 0.05), Vector3(cos(a) * 0.15, 0.25, sin(a) * 0.15), Vector3(0, -rad_to_deg(a), 0))
	var light: OmniLight3D = null
	if not ghost:
		_flame(root, Vector3(0, 1.78, 0), 0.55)
		light = OmniLight3D.new()
		light.light_color = Color(1.0, 0.62, 0.3)
		light.light_energy = 1.4
		light.omni_range = 6.5
		light.position = Vector3(0, 2.1, 0)
		light.shadow_enabled = false
		root.add_child(light)
		_embers(root, Vector3(0, 1.95, 0), 10, 0.12)
	var shape := CylinderShape3D.new()
	shape.radius = 0.22
	shape.height = 1.8
	return {"shape": shape, "offset": Vector3(0, 0.9, 0), "light": light}


static func _tower(root: Node3D, ghost: bool) -> Dictionary:
	var wood := LowPoly.material("#6b4b31")
	var plank := LowPoly.material("#8a6a45")
	var roof := LowPoly.material("#88362a")
	var cloth := LowPoly.material("#8c2b25")
	var emblem := LowPoly.material("#e0b553")
	var iron := LowPoly.material("#2e3034", 0.35)
	var corners := [Vector3(-0.75, 0, -0.75), Vector3(0.75, 0, -0.75), Vector3(0.75, 0, 0.75), Vector3(-0.75, 0, 0.75)]
	for c: Vector3 in corners:
		LowPoly.limb(root, wood, c * 1.08 + Vector3(0, -0.05, 0), c * 0.92 + Vector3(0, 3.05, 0), 0.13, 0.11, 6)
		LowPoly.limb(root, wood, c * 0.92 + Vector3(0, 3.0, 0), c * 0.92 + Vector3(0, 3.85, 0), 0.08, 0.08, 5)
	for i in 4:
		var a: Vector3 = corners[i] * 1.02
		var b: Vector3 = corners[(i + 1) % 4] * 1.02
		LowPoly.limb(root, plank, a + Vector3(0, 0.55, 0), b + Vector3(0, 1.95, 0), 0.05, 0.05, 4)
		LowPoly.limb(root, plank, b + Vector3(0, 0.55, 0), a + Vector3(0, 1.95, 0), 0.05, 0.05, 4)
		LowPoly.limb(root, plank, a * 0.92 + Vector3(0, 3.55, 0), b * 0.92 + Vector3(0, 3.55, 0), 0.05, 0.05, 4)
	LowPoly.box(root, plank, Vector3(2.0, 0.16, 2.0), Vector3(0, 3.05, 0))
	LowPoly.loft(root, roof, [
		Vector4(3.85, 1.35, 1.35, 0), Vector4(4.05, 1.2, 1.2, 0), Vector4(4.95, 0.05, 0.05, 0),
	], 4, PI / 4.0)
	# Ladder on the camp side.
	for side: float in [-1.0, 1.0]:
		LowPoly.limb(root, wood, Vector3(side * 0.25, 0, 1.15), Vector3(side * 0.25, 3.05, 0.85), 0.04, 0.04, 4)
	for i in 8:
		var y := 0.35 + i * 0.36
		var z := lerpf(1.15, 0.85, y / 3.05)
		LowPoly.box(root, plank, Vector3(0.55, 0.05, 0.06), Vector3(0, y, z))
	var banner := LowPoly.box(root, cloth, Vector3(0.04, 0.92, 0.52), Vector3(-1.05, 3.05, 0))
	banner.rotation_degrees.z = 4.0
	LowPoly.box(root, emblem, Vector3(0.05, 0.18, 0.18), Vector3(-1.06, 3.16, 0), Vector3(45, 0, 4))
	var light: OmniLight3D = null
	if not ghost:
		var lantern := LowPoly.material(Color(1.0, 0.72, 0.32), 0.0, 3.0)
		LowPoly.box(root, iron, Vector3(0.24, 0.04, 0.24), Vector3(0.6, 3.70, -0.6))
		LowPoly.box(root, lantern, Vector3(0.18, 0.24, 0.18), Vector3(0.6, 3.55, -0.6))
		LowPoly.box(root, iron, Vector3(0.22, 0.04, 0.22), Vector3(0.6, 3.41, -0.6))
		light = OmniLight3D.new()
		light.light_color = Color(1.0, 0.7, 0.38)
		light.light_energy = 1.1
		light.omni_range = 7.5
		light.position = Vector3(0.6, 3.4, -0.6)
		root.add_child(light)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.75, 3.2, 1.75)
	return {"shape": shape, "offset": Vector3(0, 1.6, 0), "light": light}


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

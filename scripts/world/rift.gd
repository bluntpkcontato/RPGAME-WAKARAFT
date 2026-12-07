extends Node3D
## Arcane rift on the edge of the clearing. Opens at dusk, spawns the night
## wave and closes at dawn. Purely visual; the GameDirector spawns creatures.

const LowPoly = preload("res://scripts/core/low_poly.gd")

var _root: Node3D
var _light: OmniLight3D
var _particles: CPUParticles3D
var _open := 0.0
var _target := 0.0
var _time := 0.0


func _ready() -> void:
	_root = LowPoly.group("Crack", self)
	var core := LowPoly.material(Color(0.78, 0.45, 1.0), 0.0, 3.5)
	var edge := LowPoly.material(Color(0.25, 0.12, 0.35), 0.0, 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(position.x * 131.0 + position.z * 17.0))
	# Jagged vertical shards around a glowing seam.
	for i in 7:
		var x := lerpf(-0.9, 0.9, i / 6.0)
		var h := 1.2 + rng.randf_range(0.0, 1.3) * (1.0 - absf(x))
		LowPoly.box(_root, core, Vector3(0.08, h, 0.06), Vector3(x, h * 0.5, rng.randf_range(-0.05, 0.05)), Vector3(0, 0, rng.randf_range(-14, 14)))
	for i in 9:
		var a := i * TAU / 9.0
		var size := Vector3(0.3, rng.randf_range(0.2, 0.7), 0.3)
		LowPoly.box(_root, edge, size, Vector3(cos(a) * 1.25, size.y * 0.5, sin(a) * 0.7), Vector3(rng.randf_range(-15, 15), rad_to_deg(-a), rng.randf_range(-20, 20)))
	var pool := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.25
	disc.bottom_radius = 1.25
	disc.height = 0.02
	disc.radial_segments = 14
	pool.mesh = disc
	pool.material_override = LowPoly.unshaded(Color(0.55, 0.25, 0.85, 0.55))
	pool.position.y = 0.03
	pool.scale = Vector3(1, 1, 0.6)
	_root.add_child(pool)

	_light = OmniLight3D.new()
	_light.light_color = Color(0.7, 0.4, 1.0)
	_light.omni_range = 7.0
	_light.position = Vector3(0, 1.2, 0)
	_light.light_energy = 0.0
	add_child(_light)

	_particles = CPUParticles3D.new()
	_particles.amount = 26
	_particles.lifetime = 1.8
	_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_particles.emission_box_extents = Vector3(1.0, 0.1, 0.5)
	_particles.direction = Vector3.UP
	_particles.spread = 25.0
	_particles.gravity = Vector3(0, 0.8, 0)
	_particles.initial_velocity_min = 0.4
	_particles.initial_velocity_max = 1.2
	_particles.angular_velocity_min = -90.0
	_particles.angular_velocity_max = 90.0
	var mote := BoxMesh.new()
	mote.size = Vector3.ONE * 0.08
	mote.material = LowPoly.material(Color(0.8, 0.5, 1.0), 0.0, 4.0)
	_particles.mesh = mote
	_particles.emitting = false
	add_child(_particles)
	_root.scale = Vector3(0.01, 0.01, 0.01)
	visible = false


func set_open(value: bool) -> void:
	_target = 1.0 if value else 0.0
	if value:
		visible = true
	_particles.emitting = value


func _process(delta: float) -> void:
	_time += delta
	_open = move_toward(_open, _target, delta * 0.8)
	if _open <= 0.001 and _target == 0.0:
		visible = false
		return
	var pulse := 1.0 + sin(_time * 3.0) * 0.06
	_root.scale = Vector3(_open, _open * pulse, _open)
	_root.rotation.y = sin(_time * 0.4) * 0.1
	_light.light_energy = _open * (1.8 + sin(_time * 7.0) * 0.3)

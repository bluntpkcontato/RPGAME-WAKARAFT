extends StaticBody3D
## The camp hearth: flickering light, animated flames, embers and smoke. The
## GameDirector feeds it the hearth health and whether the stone ring is built.

const LowPoly = preload("res://scripts/core/low_poly.gd")

@export var base_energy := 3.0
@export var base_range := 10.5

var _strength := 1.0
var _night := 0.0
var _time := 0.0

@onready var _light: OmniLight3D = $Firelight
@onready var _flame: MeshInstance3D = $Flame
@onready var _ember: MeshInstance3D = $Ember
var _sparks: CPUParticles3D
var _smoke: CPUParticles3D


func _ready() -> void:
	_light.shadow_enabled = true
	# duas passadas de sombra em vez das seis do cubo, quase sem diferença à vista
	_light.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
	_light.shadow_blur = 2.2
	_light.omni_attenuation = 1.55
	_light.light_color = Color("#ff8a38")
	_light.light_volumetric_fog_energy = 0.5
	_sparks = CPUParticles3D.new()
	_sparks.amount = 22
	_sparks.lifetime = 1.3
	_sparks.position = Vector3(0, 0.55, 0)
	_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_sparks.emission_sphere_radius = 0.18
	_sparks.direction = Vector3.UP
	_sparks.spread = 22.0
	_sparks.gravity = Vector3(0, 1.2, 0)
	_sparks.initial_velocity_min = 0.5
	_sparks.initial_velocity_max = 1.4
	_sparks.scale_amount_min = 0.4
	_sparks.scale_amount_max = 1.0
	var spark := BoxMesh.new()
	spark.size = Vector3.ONE * 0.05
	spark.material = LowPoly.material(Color(1.0, 0.65, 0.2), 0.0, 2.4)
	_sparks.mesh = spark
	add_child(_sparks)

	_smoke = CPUParticles3D.new()
	_smoke.amount = 10
	_smoke.lifetime = 3.2
	_smoke.position = Vector3(0, 1.0, 0)
	_smoke.direction = Vector3.UP
	_smoke.spread = 12.0
	_smoke.gravity = Vector3(0.25, 0.35, 0)
	_smoke.initial_velocity_min = 0.3
	_smoke.initial_velocity_max = 0.6
	_smoke.scale_amount_min = 0.8
	_smoke.scale_amount_max = 1.8
	var puff := SphereMesh.new()
	puff.radius = 0.16
	puff.height = 0.32
	puff.radial_segments = 6
	puff.rings = 3
	var smoke_mat := LowPoly.unshaded(Color(0.55, 0.55, 0.58, 0.22))
	smoke_mat.vertex_color_use_as_albedo = true
	puff.material = smoke_mat
	_smoke.mesh = puff
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.8))
	fade.set_color(1, Color(1, 1, 1, 0))
	_smoke.color_ramp = fade
	add_child(_smoke)


## strength: 0 (out) .. 1 (healthy). upgraded makes it larger.
func set_state(strength: float, upgraded: bool) -> void:
	_strength = clampf(strength, 0.0, 1.0) * (1.25 if upgraded else 1.0)


func set_night(amount: float) -> void:
	_night = amount


func _process(delta: float) -> void:
	_time += delta
	var flicker := 0.86 + 0.09 * sin(_time * 11.0) + 0.06 * sin(_time * 23.7 + 1.3) + 0.04 * sin(_time * 5.1)
	var s := maxf(_strength, 0.08)
	_light.light_energy = base_energy * s * flicker * lerpf(0.45, 1.6, _night)
	_light.omni_range = base_range * lerpf(0.75, 1.0, s) * lerpf(0.95, 1.3, _night)
	_light.light_volumetric_fog_energy = lerpf(0.15, 0.9, _night) * s
	var sway := sin(_time * 6.0) * 0.08
	_flame.scale = Vector3(1.0, flicker * s * 1.1, 1.0) * lerpf(0.5, 1.15, s)
	_flame.rotation.z = deg_to_rad(12.0) + sway
	_ember.scale = Vector3(1.0, (1.9 - flicker) * s, 1.0) * lerpf(0.5, 1.2, s)
	_ember.rotation.x = deg_to_rad(12.0) - sway
	_sparks.emitting = _strength > 0.12

@tool
extends StaticBody3D
## Sculpted low-poly adventurer shelter: timber A-frame, weathered khaki canvas,
## warm hanging camp lantern (synced with DayNight), supply crates and stakes.

const LowPoly = preload("res://scripts/core/low_poly.gd")

@export var canvas_color := Color("#9d8a68")
@export var canvas_shade := Color("#7d6c50")
@export var wood_color := Color("#533925")
@export var lantern_color := Color(1.0, 0.65, 0.28)
@export var lantern_day_energy := 0.35
@export var lantern_night_energy := 2.2

var _visual: Node3D
var _light: OmniLight3D
var _glass_mat: StandardMaterial3D
var _night := 0.0


func _ready() -> void:
	add_to_group("night_lights")
	_build()
	set_night(_night)


func set_night(amount: float) -> void:
	_night = amount
	if is_instance_valid(_light):
		_light.light_energy = lerpf(lantern_day_energy, lantern_night_energy, amount)
	if _glass_mat != null:
		_glass_mat.emission_energy_multiplier = lerpf(1.2, 3.2, amount)


func _build() -> void:
	var old := get_node_or_null("ProceduralShelter")
	if old != null:
		old.queue_free()

	_visual = LowPoly.group("ProceduralShelter", self)
	var wood := LowPoly.material(wood_color)
	var wood_dark := LowPoly.material(wood_color.darkened(0.24))
	var iron := LowPoly.material("#323438", 0.35)
	var canvas := LowPoly.material(canvas_color)
	var canvas_dark := LowPoly.material(canvas_shade)
	var interior := LowPoly.material("#241d17")
	var rope := LowPoly.material("#bca477")
	var banner := LowPoly.material("#8c2b25")
	var gold := LowPoly.material("#e0b553")

	# Timber A-frame poles (front and back) + ridge beam.
	var half_w := 1.18
	var half_d := 1.28
	var ridge_y := 1.88
	for z_sign: float in [-1.0, 1.0]:
		var z := z_sign * half_d
		LowPoly.limb(_visual, wood, Vector3(-half_w - 0.08, -0.05, z), Vector3(0.08, ridge_y + 0.22, z), 0.075, 0.055, 6)
		LowPoly.limb(_visual, wood, Vector3(half_w + 0.08, -0.05, z), Vector3(-0.08, ridge_y + 0.22, z), 0.075, 0.055, 6)
	LowPoly.limb(_visual, wood_dark, Vector3(0, ridge_y, -half_d - 0.3), Vector3(0, ridge_y, half_d + 0.36), 0.065, 0.065, 6)

	# Ground timber base rails and stakes.
	for x_sign: float in [-1.0, 1.0]:
		LowPoly.box(_visual, wood_dark, Vector3(0.14, 0.14, half_d * 2.0 + 0.2), Vector3(x_sign * half_w, 0.07, 0))
		for z: float in [-0.95, 0.0, 0.95]:
			LowPoly.limb(_visual, wood_dark, Vector3(x_sign * (half_w + 0.38), -0.04, z), Vector3(x_sign * (half_w + 0.26), 0.22, z), 0.04, 0.02, 5)
			LowPoly.limb(_visual, rope, Vector3(x_sign * (half_w + 0.32), 0.16, z), Vector3(x_sign * half_w, 0.18, z), 0.014, 0.014, 4)

	# Sloped low-poly canvas panels (two layered tones for crisp facets).
	var slope_len := Vector2(half_w + 0.08, ridge_y).length()
	var slope_angle := rad_to_deg(atan2(half_w + 0.08, ridge_y))
	for x_sign: float in [-1.0, 1.0]:
		var panel := LowPoly.box(
			_visual,
			canvas if x_sign > 0.0 else canvas_dark,
			Vector3(0.09, slope_len, half_d * 2.04),
			Vector3(x_sign * (half_w * 0.52), ridge_y * 0.5, 0),
			Vector3(0, 0, x_sign * slope_angle)
		)
		panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		# Stitched leather trim bands across the roof.
		for z: float in [-0.72, 0.0, 0.72]:
			LowPoly.box(
				_visual,
				canvas_dark if x_sign > 0.0 else wood_dark,
				Vector3(0.11, slope_len * 0.98, 0.12),
				Vector3(x_sign * (half_w * 0.52), ridge_y * 0.5 + 0.01, z),
				Vector3(0, 0, x_sign * slope_angle)
			)

	# Ridge cap cloth.
	LowPoly.box(_visual, canvas_dark, Vector3(0.28, 0.12, half_d * 2.08), Vector3(0, ridge_y + 0.02, 0))

	# Back wall + dark interior depth.
	LowPoly.box(_visual, canvas_dark, Vector3(half_w * 1.65, ridge_y * 0.62, 0.08), Vector3(0, ridge_y * 0.31, -half_d + 0.04))
	LowPoly.box(_visual, interior, Vector3(half_w * 1.45, ridge_y * 0.56, 0.06), Vector3(0, ridge_y * 0.28, half_d - 0.14))

	# Rolled front entrance flaps.
	for x_sign: float in [-1.0, 1.0]:
		LowPoly.limb(
			_visual,
			canvas,
			Vector3(x_sign * 0.85, 0.12, half_d + 0.04),
			Vector3(x_sign * 0.36, ridge_y * 0.76, half_d + 0.06),
			0.14,
			0.11,
			6
		)

	# Small crimson pennant near the entrance pole.
	LowPoly.box(_visual, banner, Vector3(0.26, 0.56, 0.03), Vector3(-half_w - 0.04, 1.12, half_d + 0.12), Vector3(0, 0, 5))
	LowPoly.box(_visual, gold, Vector3(0.09, 0.09, 0.04), Vector3(-half_w - 0.04, 1.18, half_d + 0.13), Vector3(0, 0, 45))

	# Hanging camp lantern on the front ridge overhang.
	var lz := half_d + 0.28
	LowPoly.box(_visual, iron, Vector3(0.03, 0.24, 0.03), Vector3(0, ridge_y - 0.14, lz))
	LowPoly.box(_visual, iron, Vector3(0.24, 0.05, 0.24), Vector3(0, ridge_y - 0.26, lz))
	LowPoly.box(_visual, iron, Vector3(0.22, 0.04, 0.22), Vector3(0, ridge_y - 0.52, lz))
	_glass_mat = LowPoly.material(lantern_color, 0.0, 2.2)
	LowPoly.box(_visual, _glass_mat, Vector3(0.16, 0.22, 0.16), Vector3(0, ridge_y - 0.39, lz))
	_light = OmniLight3D.new()
	_light.name = "ShelterLanternLight"
	_light.light_color = lantern_color
	_light.omni_range = 6.2
	_light.omni_attenuation = 1.4
	_light.position = Vector3(0, ridge_y - 0.42, lz)
	_visual.add_child(_light)

	# Two banded wooden supply crates tucked next to the tent entrance.
	_crate(_visual, Vector3(half_w + 0.42, 0.32, half_d - 0.32), 0.64, 12.0, wood, iron)
	_crate(_visual, Vector3(half_w + 0.36, 0.24, half_d - 0.98), 0.48, -18.0, wood_dark, iron)


func _crate(parent: Node3D, pos: Vector3, s: float, yaw_deg: float, wood: Material, iron: Material) -> void:
	var holder := LowPoly.group("Crate", parent, pos)
	holder.rotation_degrees.y = yaw_deg
	LowPoly.box(holder, wood, Vector3(s, s, s), Vector3.ZERO)
	LowPoly.box(holder, iron, Vector3(s + 0.03, s * 0.12, s + 0.03), Vector3(0, s * 0.34, 0))
	LowPoly.box(holder, iron, Vector3(s + 0.03, s * 0.12, s + 0.03), Vector3(0, -s * 0.34, 0))

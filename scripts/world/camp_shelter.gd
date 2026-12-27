@tool
extends StaticBody3D
## Sculpted low-poly adventurer shelter: timber A-frame, weathered khaki canvas,
## warm hanging camp lantern (synced with DayNight), supply crates and stakes.

const LowPoly = preload("res://scripts/core/low_poly.gd")
const Craft = preload("res://scripts/world/village_craft.gd")
const Tent = preload("res://scripts/world/tent_model.gd")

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
	var wood := LowPoly.wood_material(wood_color)
	var wood_dark := LowPoly.wood_material(wood_color.darkened(0.24))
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

	# Lona com caimento, abas abertas e fundo fechado (tent_model.gd).
	canvas.cull_mode = BaseMaterial3D.CULL_DISABLED
	canvas_dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	interior.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cover := Node3D.new()
	_visual.add_child(cover)
	Tent.canvas(cover, half_w * 2.0 + 0.1, ridge_y + 0.03, half_d * 2.04, canvas, canvas_dark, interior, wood_dark)
	Craft.tube(cover, LowPoly.material("#8c2b25"), [Vector3(-0.5, 0.2, -0.8), Vector3(-0.5, 0.2, 0.55)], 0.15, 9)
	Craft.ball(cover, LowPoly.material("#d8c9a8"), Vector3(-0.5, 0.27, -0.72), 0.17, Vector3(1.2, 0.6, 0.8))
	Craft.bake(cover)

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
	_crate(_visual, Vector3(half_w + 0.42, 0.32, half_d - 0.32), 0.64, 12.0)
	_crate(_visual, Vector3(half_w + 0.36, 0.24, half_d - 0.98), 0.48, -18.0)


func _crate(parent: Node3D, pos: Vector3, s: float, yaw_deg: float) -> void:
	var holder := LowPoly.group("Crate", parent, pos - Vector3(0, s * 0.5, 0))
	holder.rotation_degrees.y = yaw_deg
	preload("res://scripts/world/prop_models.gd").crate(holder, s)

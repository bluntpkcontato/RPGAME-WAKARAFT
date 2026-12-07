extends Node3D
class_name IsometricCamera

@export_node_path("Node3D") var target_path: NodePath
@export var offset := Vector3(10.0, 12.0, 10.0)
@export var focus_offset := Vector3(0.0, 1.0, 0.0)
@export_range(1.0, 20.0, 0.5) var follow_speed: float = 8.0

@export_group("Bounds / Limites")
@export var use_bounds: bool = true
@export var bounds_min := Vector2(-12.0, -12.0)
@export var bounds_max := Vector2(12.0, 12.0)

var _target: Node3D
var _focus_position := Vector3.ZERO


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

	if not target_path.is_empty():
		var resolved_target := get_node_or_null(target_path) as Node3D
		if resolved_target == null:
			push_error("IsometricCamera: target_path does not point to a Node3D.")
			return
		set_target(resolved_target, true)
	else:
		_focus_position = focus_offset
		_apply_rig_transform()


func set_target(new_target: Node3D, snap: bool = false) -> void:
	_target = new_target
	if not is_instance_valid(_target):
		return

	if snap:
		_focus_position = _get_desired_focus_position(false)
		_apply_rig_transform()


func _process(delta: float) -> void:
	if not is_instance_valid(_target):
		return

	var desired_focus := _get_desired_focus_position(true)
	var smoothing := 1.0 - exp(-follow_speed * delta)
	_focus_position = _focus_position.lerp(desired_focus, smoothing)
	_apply_rig_transform()


func _get_desired_focus_position(use_interpolated: bool = true) -> Vector3:
	var target_origin := (
		_target.get_global_transform_interpolated().origin
		if use_interpolated
		else _target.global_position
	)
	var focus := target_origin + focus_offset
	if use_bounds:
		focus.x = clampf(focus.x, bounds_min.x, bounds_max.x)
		focus.z = clampf(focus.z, bounds_min.y, bounds_max.y)
	return focus


func _apply_rig_transform() -> void:
	global_position = _focus_position + offset
	if not offset.is_zero_approx():
		look_at(_focus_position, Vector3.UP)

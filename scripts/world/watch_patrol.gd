extends "res://scripts/world/village_guard.gd"
## Host controls patrol and combat; remote peers receive the resulting pose.
var day_route: Array = []
var night_route: Array = []
var _night_shift := false
var _sync_elapsed := 0.0
var _remote_position := Vector3.ZERO
var _remote_yaw := 0.0
var _remote_speed := 0.0
var _director: Node

func _ready() -> void:
	route = day_route.duplicate()
	super()
	_remote_position = position

func _physics_process(delta: float) -> void:
	if _director == null or not is_instance_valid(_director):
		_director = get_tree().get_first_node_in_group("director")
	var director := _director
	if director == null or not director.call("is_running"):
		_visual.set("ground_speed", 0.0)
		return
	if not multiplayer.is_server():
		position = position.lerp(_remote_position, minf(delta * 10.0, 1.0))
		rotation.y = lerp_angle(rotation.y, _remote_yaw, minf(delta * 10.0, 1.0))
		_visual.set("ground_speed", _remote_speed)
		return
	var night := str(director.get("phase")) in ["dusk", "night"]
	if night != _night_shift:
		_night_shift = night
		route = (night_route if night else day_route).duplicate()
		_leg = 0
		_wait = 0.0
	super(delta)
	_sync_elapsed += delta
	if _sync_elapsed >= 0.15:
		_sync_elapsed = 0.0
		if not multiplayer.get_peers().is_empty():
			_sync_pose.rpc(position, rotation.y, float(_visual.get("ground_speed")))

@rpc("authority", "call_remote", "unreliable_ordered")
func _sync_pose(at: Vector3, yaw: float, speed: float) -> void:
	_remote_position = at
	_remote_yaw = yaw
	_remote_speed = speed

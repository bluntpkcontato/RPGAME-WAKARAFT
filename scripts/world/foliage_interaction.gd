extends Node
## Cosmetic only: a short grass wake, independent of harvesting and saved state.
## Reset on teleports and on leaving a session. No plant nodes/process loops.

const KEYS := [&"foliage_track_0", &"foliage_track_1", &"foliage_track_2", &"foliage_track_3"]
var tracks: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
var _previous := Vector3.ZERO
var _last_step := Vector3.ZERO
var _has_target := false
var _next := 0

func _process(delta: float) -> void:
	var camera := get_parent()
	var player := camera.get("_target") as Node3D
	if not is_instance_valid(player):
		reset()
		return
	var feet := player.get_global_transform_interpolated().origin
	if not _has_target or feet.distance_to(_previous) > 5.0:
		reset()
		_last_step = feet
		_has_target = true
	for i in tracks.size():
		tracks[i].w = maxf(0.0, tracks[i].w - delta / 1.15)
	if feet.distance_to(_last_step) > 0.42 and (not player is CharacterBody3D or player.is_on_floor()):
		tracks[_next] = Vector4(feet.x, feet.y, feet.z, 1.0)
		_next = (_next + 1) % tracks.size()
		_last_step = feet
	_previous = feet
	for i in KEYS.size():
		RenderingServer.global_shader_parameter_set(KEYS[i], tracks[i])

func reset() -> void:
	for i in KEYS.size():
		tracks[i] = Vector4.ZERO
		RenderingServer.global_shader_parameter_set(KEYS[i], Vector4.ZERO)
	_has_target = false

func _exit_tree() -> void:
	reset()

extends Node
## Drives the sun/moon, ambient light, background and fog from the
## GameDirector clock. Runs on every peer; purely visual.

@export var sun_path: NodePath
@export var environment_path: NodePath
@export var campfire_path: NodePath

# Keyframes over the cycle (0.25 sunrise, 0.5 noon, 0.75 sunset, 1.0 midnight).
const KEYS := [
	# time, light color, energy, pitch, ambient color, ambient energy, background, fog color, fog density
	[0.20, Color(1.0, 0.72, 0.62), 0.55, -14.0, Color(0.62, 0.55, 0.62), 0.55, Color(0.45, 0.38, 0.45), Color(0.55, 0.45, 0.5), 0.012],
	[0.32, Color(1.0, 0.88, 0.72), 0.95, -40.0, Color(0.7, 0.76, 0.74), 0.6, Color(0.42, 0.55, 0.5), Color(0.6, 0.7, 0.66), 0.006],
	[0.50, Color(1.0, 0.93, 0.8), 1.0, -52.0, Color(0.72, 0.8, 0.76), 0.62, Color(0.45, 0.6, 0.54), Color(0.65, 0.75, 0.7), 0.004],
	[0.66, Color(1.0, 0.84, 0.62), 0.92, -38.0, Color(0.74, 0.72, 0.66), 0.58, Color(0.44, 0.52, 0.46), Color(0.66, 0.66, 0.6), 0.006],
	[0.74, Color(1.0, 0.55, 0.32), 0.7, -14.0, Color(0.66, 0.48, 0.5), 0.6, Color(0.42, 0.26, 0.28), Color(0.55, 0.36, 0.38), 0.012],
	[0.82, Color(0.6, 0.72, 1.0), 0.4, -50.0, Color(0.3, 0.38, 0.55), 0.52, Color(0.07, 0.1, 0.17), Color(0.11, 0.15, 0.25), 0.015],
	[1.00, Color(0.58, 0.7, 1.0), 0.44, -62.0, Color(0.28, 0.36, 0.54), 0.5, Color(0.05, 0.07, 0.13), Color(0.09, 0.12, 0.21), 0.016],
	[1.16, Color(0.6, 0.72, 1.0), 0.4, -50.0, Color(0.3, 0.38, 0.55), 0.52, Color(0.07, 0.1, 0.17), Color(0.11, 0.15, 0.25), 0.015],
	[1.25, Color(1.0, 0.72, 0.62), 0.55, -14.0, Color(0.62, 0.55, 0.62), 0.55, Color(0.45, 0.38, 0.45), Color(0.55, 0.45, 0.5), 0.012],
]

var _sun: DirectionalLight3D
var _environment: Environment
var _campfire: Node
var _director: Node
var _shown := 0.45


func _ready() -> void:
	_sun = get_node_or_null(sun_path) as DirectionalLight3D
	var world_env := get_node_or_null(environment_path) as WorldEnvironment
	if world_env != null:
		_environment = world_env.environment
	_campfire = get_node_or_null(campfire_path)


func _process(delta: float) -> void:
	if _director == null:
		_director = get_tree().get_first_node_in_group("director")
	var target := 0.45
	if _director != null and _director.call("is_running"):
		target = float(_director.call("cycle"))
	# Smooth jumps (late joins, phase skips) without lagging the normal flow.
	var diff := target - _shown
	_shown = target if absf(diff) < 0.0005 else _shown + diff * (1.0 - exp(-delta * 2.5))
	_apply(_shown)


func night_amount() -> float:
	return clampf(remap(_shown, 0.72, 0.84, 0.0, 1.0), 0.0, 1.0) * (1.0 - clampf(remap(_shown, 1.14, 1.24, 0.0, 1.0), 0.0, 1.0))


func _apply(t: float) -> void:
	var a: Array = KEYS[0]
	var b: Array = KEYS[KEYS.size() - 1]
	for i in KEYS.size() - 1:
		if t >= float(KEYS[i][0]) and t <= float(KEYS[i + 1][0]):
			a = KEYS[i]
			b = KEYS[i + 1]
			break
	var span := maxf(float(b[0]) - float(a[0]), 0.0001)
	var k := smoothstep(0.0, 1.0, clampf((t - float(a[0])) / span, 0.0, 1.0))
	if _sun != null:
		_sun.light_color = (a[1] as Color).lerp(b[1], k)
		_sun.light_energy = lerpf(a[2], b[2], k)
		# The moon crosses on the opposite side so night shadows fall differently.
		var yaw := lerpf(-60.0, 40.0, fposmod(t - 0.25, 0.5) * 2.0)
		_sun.rotation_degrees = Vector3(lerpf(a[3], b[3], k), yaw, 0.0)
	if _environment != null:
		_environment.ambient_light_color = (a[4] as Color).lerp(b[4], k)
		_environment.ambient_light_energy = lerpf(a[5], b[5], k)
		_environment.background_color = (a[6] as Color).lerp(b[6], k)
		_environment.fog_light_color = (a[7] as Color).lerp(b[7], k)
		_environment.fog_density = lerpf(a[8], b[8], k)
	if _campfire != null and _campfire.has_method("set_night"):
		_campfire.call("set_night", night_amount())
	# Lanterns, candles and other warm lights brighten as night falls.
	get_tree().call_group("night_lights", "set_night", night_amount())

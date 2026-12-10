extends Node
## Drives the sun/moon, ambient light, background and fog from the
## GameDirector clock. Runs on every peer; purely visual.

const GameData = preload("res://scripts/game/game_data.gd")

@export var sun_path: NodePath
@export var environment_path: NodePath
@export var campfire_path: NodePath

# Keyframes over the cycle (0.25 sunrise, 0.5 noon, 0.75 sunset, 1.0 midnight).
const KEYS := [
	# time, light color, energy, pitch, ambient color, ambient energy, background, fog color, fog density
	[0.25, Color("#ffc88f"), 0.50, -18.0, Color("#b0b3bc"), 0.56, Color("#a6a8b0"), Color("#b6b7a8"), 0.0068],
	[0.32, Color("#ffe4bb"), 0.81, -39.0, Color("#afc4b6"), 0.53, Color("#9cb9b2"), Color("#b0c4b4"), 0.0034],
	[0.50, Color("#fff1d4"), 0.88, -56.0, Color("#aebdb2"), 0.52, Color("#a0bbb2"), Color("#bccfc2"), 0.0022],
	[0.66, Color("#ffe0ae"), 0.77, -35.0, Color("#a8b5ad"), 0.49, Color("#9faeaa"), Color("#bcbca8"), 0.0036],
	[0.74, Color("#ffbb86"), 0.62, -17.0, Color("#a9a6b2"), 0.55, Color("#8b7785"), Color("#9e8d96"), 0.011],
	[0.82, Color("#b6c8ed"), 0.40, -44.0, Color("#8399bb"), 0.47, Color("#34465e"), Color("#526984"), 0.012],
	[1.00, Color("#b2c9ef"), 0.35, -57.0, Color("#8298b9"), 0.46, Color("#263952"), Color("#456079"), 0.013],
	[1.16, Color("#b9c8ea"), 0.39, -43.0, Color("#8697b6"), 0.49, Color("#42516d"), Color("#64758e"), 0.012],
	[1.25, Color("#ffc88f"), 0.50, -18.0, Color("#b0b3bc"), 0.56, Color("#a6a8b0"), Color("#b6b7a8"), 0.0068],
]

var _sun: DirectionalLight3D
var _environment: Environment
var _sky_mat: ProceduralSkyMaterial
var _campfire: Node
var _director: Node
var _shown := 0.45
var _cave := 0.0
var _ruins := 0.0


func _ready() -> void:
	_sun = get_node_or_null(sun_path) as DirectionalLight3D
	var world_env := get_node_or_null(environment_path) as WorldEnvironment
	if world_env != null:
		_environment = world_env.environment
		if _environment != null and _environment.sky == null:
			_sky_mat = ProceduralSkyMaterial.new()
			_sky_mat.sky_curve = 0.22
			_sky_mat.ground_bottom_color = Color("#24332a")
			_sky_mat.ground_horizon_color = Color("#708c7a")
			var sky := Sky.new()
			sky.sky_material = _sky_mat
			_environment.sky = sky
			_environment.background_mode = Environment.BG_SKY
	_campfire = get_node_or_null(campfire_path)


func _process(delta: float) -> void:
	if _director == null:
		_director = get_tree().get_first_node_in_group("director")
	var target := 0.45
	if _director != null and _director.call("is_running"):
		target = float(_director.call("cycle"))
	# Smooth jumps (late joins, phase skips) without lagging the normal flow.
	var diff := wrapf(target - _shown, -0.5, 0.5)
	_shown = wrapf(_shown + diff * (1.0 - exp(-delta * 2.5)), 0.25, 1.25)
	var local_player: Node3D = _director.call("player_for_peer", multiplayer.get_unique_id()) if _director != null else null
	var cave_mix := 0.0
	var ruins_mix := 0.0
	if local_player != null:
		var center := local_player.global_position
		var distance := Vector2((center.x - 39.0) / 8.9, (center.z + 37.0) / 12.6).length()
		cave_mix = 1.0 - smoothstep(0.64, 1.10, distance)
		ruins_mix = 1.0 - smoothstep(14.0, 24.0, center.distance_to(GameData.WAYSTONE_CENTER))
	_cave = lerpf(_cave, cave_mix, 1.0 - exp(-delta * 4.0))
	_ruins = lerpf(_ruins, ruins_mix, 1.0 - exp(-delta * 2.9))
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
	var ruin_night := _ruins * night_amount()
	if _sun != null:
		_sun.light_color = (a[1] as Color).lerp(b[1], k).lerp(Color("#7e9cda"), ruin_night * 0.64)
		_sun.light_energy = lerpf(a[2], b[2], k) * lerpf(1.0, 0.47, _cave) * lerpf(1.0, 0.79, ruin_night)
		var yaw := -8.0 + sin((t - 0.34) * TAU) * 56.0
		_sun.rotation_degrees = Vector3(lerpf(a[3], b[3], k), yaw, 0.0)
	if _environment != null:
		_environment.ambient_light_color = (a[4] as Color).lerp(b[4], k).lerp(Color("#7f91ac"), _cave * 0.52)
		_environment.ambient_light_energy = lerpf(a[5], b[5], k) * lerpf(1.0, 0.77, _cave) * lerpf(1.0, 0.70, ruin_night)
		var bg: Color = (a[6] as Color).lerp(b[6], k)
		var fog_col: Color = (a[7] as Color).lerp(b[7], k)
		_environment.background_color = bg
		_environment.fog_light_color = fog_col
		_environment.fog_density = lerpf(a[8], b[8], k)
		if _sky_mat != null:
			_sky_mat.sky_top_color = bg.lerp(Color("#4c86b8"), (1.0 - night_amount()) * 0.55)
			_sky_mat.sky_horizon_color = fog_col.lightened(0.08)
			_sky_mat.ground_horizon_color = fog_col.darkened(0.18)
	if _campfire != null and _campfire.has_method("set_night"):
		_campfire.call("set_night", night_amount())
	# Lanterns, candles and other warm lights brighten as night falls.
	get_tree().call_group("night_lights", "set_night", night_amount())

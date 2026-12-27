extends Node
## Drives the sun/moon, ambient light, background and fog from the
## GameDirector clock. Runs on every peer; purely visual.

const GameData = preload("res://scripts/game/game_data.gd")
const CaveMaps = preload("res://scripts/world/cave_maps.gd")

@export var sun_path: NodePath
@export var environment_path: NodePath
@export var campfire_path: NodePath

# Keyframes over the cycle (0.25 sunrise, 0.5 noon, 0.75 sunset, 1.0 midnight).
# High key-to-fill contrast: crisp warm sunlight against cool woodland shadows,
# luminous golden-hour dusk, and a moonlit night where the fight stays readable.
const KEYS := [
	# time, light color, energy, pitch, ambient color, ambient energy, sky top, fog color, fog density, vol fog density
	[0.25, Color("#ffb06a"), 2.05, -26.0, Color("#8fa3d6"), 0.80, Color("#567299"), Color("#d4a482"), 0.0012, 0.0030],
	[0.32, Color("#ffe6bd"), 1.72, -41.0, Color("#96b6cc"), 0.72, Color("#4284ba"), Color("#a5c9c7"), 0.0006, 0.0016],
	[0.50, Color("#fff4de"), 1.85, -52.0, Color("#93b3c8"), 0.74, Color("#3a80bd"), Color("#aed0cf"), 0.0004, 0.0012],
	[0.64, Color("#ffd08a"), 1.95, -36.0, Color("#90a5c8"), 0.72, Color("#4677a6"), Color("#c9b08e"), 0.0006, 0.0016],
	[0.735, Color("#ffab60"), 2.35, -28.0, Color("#93a6dc"), 0.86, Color("#5a6296"), Color("#c49384"), 0.0009, 0.0024],
	[0.82, Color("#aecbff"), 0.76, -42.0, Color("#7f9dd8"), 0.56, Color("#27406a"), Color("#3c5888"), 0.0012, 0.0030],
	[1.00, Color("#aecbff"), 0.72, -54.0, Color("#7c9ad4"), 0.52, Color("#22395f"), Color("#37527f"), 0.0012, 0.0032],
	[1.16, Color("#b4cffa"), 0.76, -46.0, Color("#829fd2"), 0.56, Color("#2b466e"), Color("#43608c"), 0.0011, 0.0028],
	[1.25, Color("#ffb06a"), 2.05, -26.0, Color("#8fa3d6"), 0.80, Color("#567299"), Color("#d4a482"), 0.0012, 0.0030],
]

var _sun: DirectionalLight3D
var _environment: Environment
var _sky_mat: ProceduralSkyMaterial
var _campfire: Node
var _director: Node
var _shown := 0.45
var _cave := 0.0
var _ruins := 0.0
var _snow := 0.0
var _swamp := 0.0      # Brejo: ar parado e esverdeado, sol coado
const SnowWeather = preload("res://scripts/world/snow_weather.gd")
const DesertStorm = preload("res://scripts/world/desert_storm.gd")
var _ice_cave := false
## Soft cool fill that follows the local hero after dark (no shadows, cheap).
var _hero_fill: OmniLight3D


func _ready() -> void:
	_sun = get_node_or_null(sun_path) as DirectionalLight3D
	var world_env := get_node_or_null(environment_path) as WorldEnvironment
	if world_env != null:
		_environment = world_env.environment
		if _environment != null:
			_environment.tonemap_mode = Environment.TONE_MAPPER_AGX
			if _environment.sky == null:
				_sky_mat = ProceduralSkyMaterial.new()
				_sky_mat.sky_curve = 0.20
				_sky_mat.sun_angle_max = 28.0
				_sky_mat.sun_curve = 0.14
				_sky_mat.ground_bottom_color = Color("#18241d")
				_sky_mat.ground_horizon_color = Color("#576e60")
				var sky := Sky.new()
				sky.radiance_size = Sky.RADIANCE_SIZE_64
				sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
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
		cave_mix = 1.0 if CaveMaps.is_underground(center) else 0.0
		var below := CaveMaps.cave_at(center)
		_ice_cave = not below.is_empty() and bool(CaveMaps.CAVES[below].get("ice", false))
		ruins_mix = 1.0 - smoothstep(14.0, 24.0, center.distance_to(GameData.WAYSTONE_CENTER))
	_snow = 1.0 if local_player != null and WorldTerrain.SnowMap.holds(local_player.global_position.z) else 0.0
	var bog := WorldTerrain.FarPlaces.swamp_at(local_player.global_position.x, local_player.global_position.z) if local_player != null else 0.0
	_swamp = lerpf(_swamp, bog, 1.0 - exp(-delta * 1.6))
	_light_hero(local_player)
	_cave = cave_mix   # a troca acontece com a tela escura
	_ruins = lerpf(_ruins, ruins_mix, 1.0 - exp(-delta * 2.9))
	# O sol anda devagar: refazer céu, névoa e as centenas de lanternas a cada quadro não muda
	# nada na tela. Na neve o tempo fecha e abre depressa, lá segue quadro a quadro.
	var place := Vector4(_snow, _cave, float(_ice_cave), snappedf(_ruins, 0.004) + 2.0 * snappedf(_swamp, 0.004))
	var snow_gloom := SnowWeather.gloom if _snow > 0.5 else DesertStorm.force
	_apply_wait -= delta
	if place == _applied_place and absf(_shown - _applied) < 0.0004 and absf(snow_gloom - _applied_gloom) < 0.015 and _apply_wait > 0.0:
		return
	_applied_place = place
	_applied = _shown
	_applied_gloom = snow_gloom
	_apply_wait = 0.25 if _snow > 0.5 or DesertStorm.force > 0.0 else 0.5
	_apply(_shown)


var _applied := -1.0
var _applied_place := Vector4.INF
var _applied_gloom := -1.0
var _apply_wait := 0.0


## Lá embaixo não há céu nem sol: só um resto de claridade fria, e quem ilumina
## são os braseiros e os cristais.
func _apply_underground() -> void:
	if _sun != null:
		_sun.light_energy = 0.0
	if _environment != null:
		_environment.ambient_light_sky_contribution = 0.0
		_environment.ambient_light_color = Color("#7d86a8")
		_environment.ambient_light_energy = 0.92
		_environment.background_color = Color("#04040a")
		_environment.fog_light_color = Color("#06060c")
		_environment.fog_density = 0.0
		_environment.fog_sun_scatter = 0.0
		_environment.fog_height_density = 0.0
		_environment.volumetric_fog_density = 0.0
		_environment.tonemap_exposure = 1.32
		if _sky_mat != null:
			_sky_mat.sky_top_color = Color("#04040a")
			_sky_mat.sky_horizon_color = Color("#04040a")
			_sky_mat.ground_horizon_color = Color("#04040a")
			_sky_mat.ground_bottom_color = Color("#04040a")


## Na masmorra de gelo o próprio gelo deixa passar luz: claridade azul de lado, para as faces lerem.
func _apply_ice_cave() -> void:
	if _sun != null:
		_sun.light_color = Color("#b4ccff")
		_sun.light_energy = 0.72
		_sun.rotation_degrees = Vector3(-52.0, -28.0, 0.0)
	if _environment != null:
		_environment.ambient_light_color = Color("#7f92cc")
		_environment.ambient_light_energy = 0.72
		_environment.background_color = Color("#050a1c")


## Nas Terras Nevadas o branco devolve luz: menos exposição, sombra azul e ar frio.
func _apply_snow(night: float) -> void:
	var storm := SnowWeather.gloom      # onde neva o tempo fecha: o floco branco só aparece assim
	if _sun != null:
		_sun.light_color = _sun.light_color.lerp(Color("#fff3e2"), 0.6 * (1.0 - night))
		_sun.light_color = _sun.light_color.lerp(Color("#b9cdf0"), 0.7 * storm * (1.0 - night))
		_sun.light_energy *= lerpf(1.06, 1.15, night) * lerpf(1.0, lerpf(0.52, 0.85, night), storm)
	if _environment != null:
		_environment.ambient_light_color = _environment.ambient_light_color.lerp(Color("#5f9bea"), 0.75)
		_environment.ambient_light_energy *= lerpf(0.70, 1.36, night)
		_environment.fog_light_color = Color("#bfe0f4").lerp(Color("#2c4a78"), night)
		_environment.fog_density = 0.0010
		_environment.volumetric_fog_density *= lerpf(0.45, 0.8, night)
		_environment.volumetric_fog_albedo = Color("#d6ecfa").lerp(Color("#4a6aa0"), night)
		_environment.tonemap_exposure *= lerpf(0.90, 1.0, night) * lerpf(1.0, 0.84, storm * (1.0 - night))
		_environment.background_color = _environment.fog_light_color
		if _sky_mat != null:
			_sky_mat.sky_horizon_color = _environment.fog_light_color
			_sky_mat.ground_horizon_color = _environment.fog_light_color
			_sky_mat.ground_bottom_color = _environment.fog_light_color.darkened(0.2)


## A areia no ar tapa o sol e deixa tudo cor de cobre, sem esconder os avisos de golpe no chão.
func _apply_sandstorm(force: float) -> void:
	var air := Color("#d58a48")
	if _sun != null:
		_sun.light_color = _sun.light_color.lerp(Color("#ffb066"), 0.7 * force)
		_sun.light_energy *= lerpf(1.0, 0.58, force)
	if _environment != null:
		_environment.ambient_light_color = _environment.ambient_light_color.lerp(Color("#c98a5e"), 0.65 * force)
		_environment.fog_light_color = _environment.fog_light_color.lerp(air, force)
		_environment.fog_density = lerpf(_environment.fog_density, 0.0105, force)
		_environment.background_color = _environment.background_color.lerp(air, force)


## No Brejo o sol chega coado pela copa e a umidade fica no ar.
func _apply_swamp(night: float) -> void:
	var day := _swamp * (1.0 - night)
	if _sun != null:
		_sun.light_color = _sun.light_color.lerp(Color("#e6e3a4"), 0.55 * day)
		_sun.light_energy *= lerpf(1.0, 0.74, day)
	if _environment != null:
		_environment.ambient_light_color = _environment.ambient_light_color.lerp(Color("#8fae86").lerp(Color("#6f9c94"), night), 0.65 * _swamp)
		var air := Color("#8d9f6c").lerp(Color("#2f5450"), night)
		_environment.fog_light_color = _environment.fog_light_color.lerp(air, 0.85 * _swamp)
		_environment.fog_density = lerpf(_environment.fog_density, 0.0026, _swamp)
		_environment.volumetric_fog_albedo = _environment.volumetric_fog_albedo.lerp(air, 0.7 * _swamp)


func _light_hero(hero: Node3D) -> void:
	if _hero_fill == null:
		_hero_fill = OmniLight3D.new()
		_hero_fill.name = "HeroNightFill"
		_hero_fill.light_color = Color("#c4d6ff")
		_hero_fill.omni_range = 7.5
		_hero_fill.omni_attenuation = 1.1
		_hero_fill.shadow_enabled = false
		_hero_fill.light_volumetric_fog_energy = 0.0
		_hero_fill.light_specular = 0.15
		add_child(_hero_fill)
	var amount := maxf(night_amount(), _cave * 0.85)
	_hero_fill.visible = hero != null and amount > 0.02
	if _hero_fill.visible:
		_hero_fill.global_position = hero.global_position + Vector3(0.6, 2.6, 1.4)
		_hero_fill.light_energy = 1.1 * amount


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
	var night := night_amount()
	var ruin_night := _ruins * night
	if _sun != null:
		_sun.light_color = (a[1] as Color).lerp(b[1], k).lerp(Color("#6b8fd8"), ruin_night * 0.58)
		_sun.light_energy = lerpf(a[2], b[2], k) * lerpf(1.0, 1.36, ruin_night)
		var yaw := -12.0 + sin((t - 0.34) * TAU) * 58.0
		var pitch := lerpf(a[3], b[3], k)
		_sun.rotation_degrees = Vector3(pitch, yaw, 0.0)
		# Sol rasante riscava o chão com a própria sombra: mais folga quanto mais baixo ele está.
		_sun.shadow_normal_bias = remap(clampf(pitch, -45.0, -26.0), -45.0, -26.0, 1.35, 2.6)
	if _environment != null:
		var amb: Color = (a[4] as Color).lerp(b[4], k)
		# The procedural sky is dim at dusk and night: lean on the flat fill colour
		# then, so the hero and the creatures never sink into black.
		_environment.ambient_light_sky_contribution = lerpf(0.34, 0.10, night)
		_environment.ambient_light_color = amb
		_environment.ambient_light_energy = lerpf(a[5], b[5], k) * lerpf(1.0, 1.64, ruin_night)
		var bg: Color = (a[6] as Color).lerp(b[6], k)
		var fog_col: Color = (a[7] as Color).lerp(b[7], k)
		var fog_d: float = lerpf(a[8], b[8], k)
		var vol_d: float = lerpf(a[9], b[9], k)
		_environment.background_color = bg
		_environment.fog_light_color = fog_col
		_environment.fog_density = fog_d
		_environment.fog_sun_scatter = lerpf(0.28, 0.08, night)
		_environment.fog_height_density = lerpf(0.012, 0.030, night)
		_environment.volumetric_fog_density = vol_d
		_environment.volumetric_fog_albedo = fog_col.lerp(Color.WHITE, 0.25)
		_environment.volumetric_fog_emission = fog_col.darkened(0.80)
		_environment.volumetric_fog_emission_energy = lerpf(0.16, 0.10, night)
		_environment.tonemap_exposure = lerpf(1.22, 1.36, night)
		if _sky_mat != null:
			_sky_mat.sky_top_color = bg
			_sky_mat.sky_horizon_color = fog_col.lightened(lerpf(0.14, 0.04, night))
			_sky_mat.ground_horizon_color = fog_col.darkened(lerpf(0.24, 0.42, night))
			_sky_mat.ground_bottom_color = bg.darkened(0.65)
	if _snow > 0.5:
		_apply_snow(night)
	elif _swamp > 0.004:
		_apply_swamp(night)
	elif DesertStorm.force > 0.0:
		_apply_sandstorm(DesertStorm.force)
	if _cave > 0.5:
		_apply_underground()
		if _ice_cave:
			_apply_ice_cave()
	if _campfire != null and _campfire.has_method("set_night"):
		_campfire.call("set_night", night)
	# Lanterns, candles and other warm lights brighten as night falls.
	get_tree().call_group("night_lights", "set_night", night)

extends Node3D
## Procedural low-poly adventurer shared by the character creator and the game.
## Builds every race and class outfit once and toggles them from the profile,
## then layers locomotion and short action poses (attacks, dodges, chopping).

const Catalog = preload("res://scripts/player/character_catalog.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const GuardianVisual = preload("res://scripts/player/guardian_visual.gd")
const ModularHeroVisual = preload("res://scripts/player/modular_hero_visual.gd")
const SpriteHeroVisual = preload("res://scripts/player/sprite_hero_visual.gd")
const ArtFlags = preload("res://scripts/core/art_flags.gd")
const CreatedHeroVisual = preload("res://scripts/player/created_hero_visual.gd")
const HeroAppearance = preload("res://scripts/player/hero_appearance.gd")
const GameData = preload("res://scripts/game/game_data.gd")
## Experimental rigged Guardian (KayKit). Project Settings > ecos_do_ermo/visual/guardian_pilot,
## `-- --guardian-pilot` on the command line, or F6 in game to compare with the procedural avatar.
var pilot_enabled: bool = bool(ProjectSettings.get_setting("ecos_do_ermo/visual/guardian_pilot", false)) or OS.get_cmdline_user_args().has("--guardian-pilot")
var _pilot: Node3D
## Modular Blender 5.2 rigged hero (all 4 races/classes + facial customization + fitted armor).
## Toggle via Project Settings > ecos_do_ermo/visual/modular_hero, `--no-modular-hero`, or F7.
var modular_enabled: bool = (bool(ProjectSettings.get_setting("ecos_do_ermo/visual/modular_hero", true)) or OS.get_cmdline_user_args().has("--modular-hero")) and not OS.get_cmdline_user_args().has("--no-modular-hero")
var _modular: Node3D
## 2D sprite preview (Runa for the Arcanist, Haldor for the Guardian). Only heroes in
## the world allow it (the player sets sprite_allowed); it is on by default for classes
## that have a hero sprite and F8 toggles it for any class.
var sprite_allowed := false
var sprite_override := -1 # -1 auto (classes with a hero), 0 off, 1 on
var _sprite_hero: Node3D
## Herói 3D montado no criador de personagem (profile["appearance"]). Quando existe,
## substitui todos os outros visuais.
var _created: Node3D
## Horizontal speed in m/s, used by the rigged pilot to keep feet planted.
var ground_speed := 0.0
var airborne := false
var swimming := false
var water_level := -1000.0   # altura da água onde o herói está (-1000 = seco)
var guarding := false   # escudo erguido (bloqueio)
var riding := false     # sentado na montaria (companion.gd)
var turn_lean := 0.0
var _hold := 0.0

const ROLL_PIVOT := Vector3(0, 0.55, 0)
const ACTION_LENGTHS := {
	"attack": 0.42, "shoot": 0.36, "cast": 0.42, "special": 0.6, "chop": 0.52, "mine": 0.52,
	"build": 0.6, "hit": 0.28, "dodge_roll": 0.32, "dodge_dash": 0.26, "dodge_blink": 0.2,
	"revive": 0.6, "cheer": 0.9,
	"jump": 0.60, "land": 0.20,
}

@export_group("Proportions / Proporções")
@export var dwarf_proportions := Vector3(1.18, 0.82, 1.11)
@export var elf_proportions := Vector3(0.93, 1.07, 0.93)
@export var orc_proportions := Vector3(1.15, 1.07, 1.13)
@export var guardian_shoulders := 1.06

@export_group("Locomotion / Locomoção")
@export_range(0.25, 2.0, 0.05) var stride_exaggeration := 1.0
@export_range(0.25, 2.0, 0.05) var cape_sway := 1.0

var profile: Dictionary = {}
var _body: Node3D
var _torso: Node3D
var _head: Node3D
var _arms: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _knees: Array[Node3D] = []
var _capes: Array[Node3D] = []
var _class_gear: Dictionary = {}   # class id -> Array[Node3D] shown for that class
var _torso_gear: Array[Node3D] = [] # groups that follow the torso lean
var _armor_layers: Array[Node3D] = []
var _armor_tier := 0
var _class_gear_enabled := true
var _equipment_overrides: Dictionary = {}
var _hair: Dictionary = {}
var _beard: Dictionary = {}
var _ears: Dictionary = {}
var _tusks: Node3D
var _orc_brow: Node3D
var _hood: Node3D
var _axe: Node3D
var _pick: Node3D
var _pick_head := LowPoly.material("#8c8c8e")
var _hammer: Node3D
var _shield: Node3D
var _staff: Node3D
var _right_weapons: Array[Node3D] = []
var _body_scale := Vector3.ONE
var _motion_ratio := 0.0
## Movement relative to facing: +1 forward / -1 backwards; side +1 = right.
var move_forward := 1.0
var move_side := 0.0
var _gait_ratio := 0.0
var _step_phase := 0.0
var _idle_phase := 0.0

var _action := ""
var _action_step := 0
var _action_time := 0.0
var _action_length := 0.0
var _downed := false
var _down_blend := 0.0
var _flash := 0.0
var _flash_color := Color(1, 0.2, 0.15)
var _flash_materials: Array[StandardMaterial3D] = []

var _skin := _material("#c98c61")
var _cloth := _material("#3c7660")
var _cloth_dark := _material("#284b42")
var _trim := _material("#83a993")
var _party_color := _material("#cc9a62")
var _leather := _material("#54382b")
var _boots := _material("#302c2a")
var _hair_material := _material("#48312a")
var _eye_material := _material("#302c2a")
var _brass := _material("#bc9254", 0.18)
var _steel := _material("#859ba7", 0.24)
var _steel_dark := _material("#435460", 0.18)
var _canvas := _material("#baa47e")
var _wood := _material("#6e4b2f")
var _leaf := _material("#5d8f3e")
var _leaf_dark := _material("#3f6a2f")
var _bone := _material("#e6dcc4")


func _ready() -> void:
	_body = LowPoly.group("Body", self)
	_torso = LowPoly.group("Torso", _body, Vector3(0, 0.72, 0))
	_head = LowPoly.group("Head", _torso, Vector3(0, 0.58, -0.025))
	_build_torso()
	_build_head()
	_build_limbs()
	_build_tools()
	_build_guardian_gear()
	_build_arcanist_gear()
	_build_ranger_gear()
	_build_druid_gear()
	_build_necromancer_gear()
	_build_armor_layers()
	_apply_profile()
	set_armor_tier(0)


func set_equipment(equipment: Dictionary) -> void:
	_equipment_overrides.merge(equipment, true)
	if _modular != null:
		_modular.set_equipment(equipment)


func set_class_gear_enabled(enabled: bool) -> void:
	_class_gear_enabled = enabled
	if _created != null:
		_created.set_class_gear_enabled(enabled)
	if _modular != null:
		_modular.set_class_gear_enabled(enabled)


func set_armor_tier(tier: int) -> void:
	_armor_tier = clampi(tier, 0, _armor_layers.size())
	for i in _armor_layers.size():
		_armor_layers[i].visible = i + 1 == _armor_tier
	if _modular != null:
		_modular.set_armor_tier(_armor_tier)
	if _sprite_hero != null:
		_sprite_hero.set_armor_tier(_armor_tier)


func _build_armor_layers() -> void:
	var runes := LowPoly.material("#6ad4be", 0.18, 0.65)
	for tier in range(1, 4):
		var shell := LowPoly.group(["LeatherArmor", "IronArmor", "RunicArmor"][tier - 1], _torso)
		_armor_layers.append(shell)
		var plate: Material = [_leather, _steel, _steel_dark][tier - 1]
		var trim: Material = [_canvas, _steel_dark, runes][tier - 1]
		var width := 0.24 + float(tier) * 0.023
		_loft(shell, plate, [Vector4(0.07, 0.20, 0.161, -0.008), Vector4(0.25, width, 0.188, -0.012), Vector4(0.43, width, 0.166, -0.017), Vector4(0.47, 0.18, 0.14, -0.012)], 8)
		_box(shell, trim, Vector3(0.36, 0.042, 0.29), Vector3(0, 0.121, -0.01))
		var clasp := _box(shell, trim, Vector3(0.086, 0.086, 0.03), Vector3(0, 0.31, -0.205))
		clasp.rotation_degrees.z = 45
		for side: float in [-1.0, 1.0]:
			if tier == 1:
				_box(shell, trim, Vector3(0.05, 0.30, 0.027), Vector3(side * 0.116, 0.27, -0.192), Vector3(0, 0, side * 19.0))
				continue
			var shoulder := _loft(shell, plate, [Vector4(0.29, 0.12, 0.144, 0), Vector4(0.41, 0.147, 0.144, 0), Vector4(0.51, 0.078, 0.089, 0)], 6)
			shoulder.position.x = side * 0.29
			var edge := _box(shell, trim, Vector3(0.088, 0.045, 0.046), Vector3(side * 0.28, 0.413, -0.133))
			edge.rotation_degrees.z = side * 24.0
			if tier == 3:
				LowPoly.limb(shell, runes, Vector3(side * 0.33, 0.44, 0.015), Vector3(side * 0.405, 0.58, 0.01), 0.044, 0.004, 4)


func _process(delta: float) -> void:
	var use_pilot: bool = pilot_enabled and profile.get("race") == "human" and profile.get("class") == "guardian"
	var use_sprite := _sprite_active()
	if use_sprite:
		use_pilot = false
	var use_modular: bool = modular_enabled and not use_pilot and not use_sprite
	var use_created := profile.has("appearance") or swimming or riding
	if use_created:
		use_pilot = false
		use_sprite = false
		use_modular = false
		if _created == null:
			_created = CreatedHeroVisual.new()
			_created.name = "CreatedHero"
			add_child(_created)
			_created.apply_profile(profile)
			_created.set_class_gear_enabled(_class_gear_enabled)
			_created.set_party_color(_party_color.albedo_color)
	if _created != null:
		_created.visible = use_created
		_created.ratio = _motion_ratio
		_created.ground_speed = ground_speed
		_created.move_forward = move_forward
		_created.move_side = move_side
		_created.airborne = airborne
		_created.swimming = swimming
		_created.water_level = water_level
		_created.guarding = guarding
		_created.riding = riding
		_created.turn_lean = turn_lean
		_created.fallen = _downed
	if use_sprite and _sprite_hero == null:
		_sprite_hero = SpriteHeroVisual.new()
		_sprite_hero.name = "SpriteHero"
		add_child(_sprite_hero)
		_sprite_hero.set_armor_tier(_armor_tier)
	if _sprite_hero != null:
		_sprite_hero.visible = use_sprite
		if use_sprite:
			_sprite_hero.set_hero(SpriteHeroVisual.hero_for_class(str(profile.get("class", ""))))
			var kit: Dictionary = GameData.class_kit(str(profile.get("class", "")))
			_sprite_hero.roll_distance = float(kit.get("dodge", {}).get("distance", 4.5))
		_sprite_hero.ratio = _motion_ratio
		_sprite_hero.ground_speed = ground_speed
		_sprite_hero.airborne = airborne
		_sprite_hero.fallen = _downed
	if use_pilot and _pilot == null:
		_pilot = GuardianVisual.new()
		_pilot.name = "GuardianPilot"
		add_child(_pilot)
	if use_modular and _modular == null:
		_modular = ModularHeroVisual.new()
		_modular.name = "ModularHero"
		add_child(_modular)
		_modular.set_class_gear_enabled(_class_gear_enabled)
		_modular.apply_profile(profile)
		if not _equipment_overrides.is_empty():
			_modular.set_equipment(_equipment_overrides)
		_modular.set_armor_tier(_armor_tier)
		_modular.set_party_color(_party_color.albedo_color)
	_body.visible = not use_pilot and not use_modular and not use_sprite and not use_created
	if _pilot != null:
		_pilot.visible = use_pilot
		_pilot.ratio = _motion_ratio
		_pilot.ground_speed = ground_speed
		_pilot.fallen = _downed
	if _modular != null:
		_modular.visible = use_modular
		_modular.ratio = _motion_ratio
		_modular.ground_speed = ground_speed
		_modular.move_forward = move_forward
		_modular.move_side = move_side
		_modular.airborne = airborne
		_modular.turn_lean = turn_lean
		_modular.fallen = _downed
	_tick_recoil(delta)
	_hold = maxf(0.0, _hold - delta)
	if not is_visible_in_tree():
		return

	_gait_ratio = lerpf(_gait_ratio, _motion_ratio, 1.0 - exp(-delta * 12.0))
	var moving := smoothstep(0.04, 0.48, _gait_ratio)
	var running := smoothstep(0.52, 0.95, _gait_ratio)
	_step_phase = fposmod(_step_phase + delta * TAU * lerpf(0.65, 1.7, _gait_ratio), TAU)
	_idle_phase = fposmod(_idle_phase + delta * 2.6, TAU)
	var breath := sin(_idle_phase)

	var stride := lerpf(0.31, 0.64, running) * moving * stride_exaggeration
	var holds_right := _staff.visible or _class_visible("druid") or _class_visible("necromancer")
	for side in 2:
		var phase := _step_phase + side * PI
		var swing := sin(phase)
		_legs[side].rotation.x = swing * stride
		_knees[side].rotation.x = -maxf(0.0, cos(phase)) * stride * 1.05
		_arms[side].rotation.x = -swing * stride * (0.33 if side == 1 and holds_right else 0.73)
		_arms[side].rotation.z = (-1.0 if side == 0 else 1.0) * deg_to_rad(11.0)

	var lean := -lerpf(0.028, 0.13, running) * moving
	_torso.rotation = Vector3(lean + breath * 0.016 * (1.0 - moving), 0.0, 0.0)
	_head.rotation.x = -_torso.rotation.x * 0.7
	var bob := sin(_step_phase) ** 2.0 * lerpf(0.023, 0.084, running) * moving
	bob += (1.0 + breath) * 0.005 * (1.0 - moving)

	var roll := 0.0
	var spin := 0.0
	var squash := Vector3.ONE
	_axe.visible = false
	_pick.visible = false
	_hammer.visible = false
	for weapon: Node3D in _right_weapons:
		weapon.set_meta("hidden_by_tool", false)

	if not _action.is_empty():
		_action_time += delta if _hold <= 0.0 else 0.0
		var t := clampf(_action_time / _action_length, 0.0, 1.0)
		match _action:
			"attack":
				spin = _pose_melee(t)
			"shoot":
				_pose_shoot(t)
			"cast":
				_pose_cast(t)
			"special":
				bob += _pose_special(t)
			"chop":
				_pose_harvest(t, _axe)
			"mine":
				_pose_harvest(t, _pick)
			"build":
				_pose_build(t)
			"hit":
				_torso.rotation.x += sin(t * PI) * 0.32
				_head.rotation.x += sin(t * PI) * 0.2
			"dodge_roll":
				roll = -TAU * _ease_out(t)
				bob -= sin(t * PI) * 0.18
				for side in 2:
					_legs[side].rotation.x = 1.1 * sin(t * PI)
					_knees[side].rotation.x = -1.6 * sin(t * PI)
					_arms[side].rotation.x = 1.2 * sin(t * PI)
			"dodge_dash":
				_torso.rotation.x = -0.45 * sin(t * PI)
				_arms[0].rotation.x = 1.35
				_arms[1].rotation.x = -0.4
				for side in 2:
					_legs[side].rotation.x = (0.7 if side == 0 else -0.6) * sin(t * PI)
			"dodge_blink":
				var s := absf(cos(t * PI))
				squash = Vector3(lerpf(1.6, 1.0, s), lerpf(0.05, 1.0, s), lerpf(1.6, 1.0, s))
			"jump", "land":
				var pose := sin(t * PI)
				for side in 2:
					_knees[side].rotation.x = -0.85 * pose
					_arms[side].rotation.x = 0.75 * pose
				bob -= pose * (0.06 if _action == "jump" else 0.12)
			"revive":
				_torso.rotation.x = -0.5
				_arms[0].rotation.x = 1.0 + sin(t * TAU * 2.0) * 0.2
				_arms[1].rotation.x = 1.0 + cos(t * TAU * 2.0) * 0.2
				for side in 2:
					_knees[side].rotation.x = -0.9
				bob -= 0.15
			"cheer":
				_arms[0].rotation.x = 2.9
				_arms[1].rotation.x = 2.9
				bob += absf(sin(t * TAU)) * 0.14
		if _action_time >= _action_length:
			_action = ""

	for weapon: Node3D in _right_weapons:
		var tool_out := _axe.visible or _pick.visible or _hammer.visible
		if weapon.has_meta("class_visible"):
			weapon.visible = bool(weapon.get_meta("class_visible")) and not tool_out

	# Downed: lie on the back, blended so it can be interrupted by a revive.
	_down_blend = move_toward(_down_blend, 1.0 if _downed else 0.0, delta * 4.0)
	if _down_blend > 0.0:
		roll = lerpf(roll, PI * 0.5, _down_blend)
		bob = lerpf(bob, -0.4, _down_blend)
		for side in 2:
			_arms[side].rotation.x = lerpf(_arms[side].rotation.x, 0.25, _down_blend)
			_legs[side].rotation.x = lerpf(_legs[side].rotation.x, 0.1, _down_blend)

	var rotation_basis := Basis(Vector3.UP, spin) * Basis(Vector3.RIGHT, roll)
	_body.transform = Transform3D(
		rotation_basis * Basis.from_scale(_body_scale * squash),
		ROLL_PIVOT - rotation_basis * ROLL_PIVOT + Vector3(0, bob, 0)
	)

	# Gear that sits on the body must follow the torso pivot.
	var torso_basis := _torso.basis
	var anchored_turn := Transform3D(torso_basis, _torso.position - torso_basis * _torso.position)
	for gear: Node3D in _torso_gear:
		gear.transform = anchored_turn
	_staff.rotation.x = deg_to_rad(-5.0) - _arms[1].rotation.x * 0.78 * (0.0 if _action == "cast" else 1.0)
	var flutter := sin(_step_phase + 0.8) * 0.047 * moving + breath * 0.028
	for cape: Node3D in _capes:
		cape.rotation.x = -(running * 0.19 + flutter) * cape_sway
		cape.rotation.z = sin(_step_phase - 0.35) * moving * 0.061 * cape_sway

	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 4.0)
		for mat: StandardMaterial3D in _flash_materials:
			mat.emission_enabled = _flash > 0.0
			mat.emission = _flash_color
			mat.emission_energy_multiplier = _flash * 1.6


func set_movement_ratio(ratio: float) -> void:
	_motion_ratio = clampf(ratio, 0.0, 1.0)


func set_profile(requested: Dictionary) -> void:
	profile = Catalog.normalize(requested)
	_base_look = {}
	if requested.has("appearance"):
		profile["appearance"] = HeroAppearance.normalize(requested["appearance"])
		if _created != null:
			_created.apply_profile(profile)
	if is_node_ready():
		_apply_profile()


## Aparência escolhida no criador, sem o equipamento por cima.
var _base_look: Dictionary = {}


## Veste o equipamento sobre a aparência escolhida (worn: vaga -> item).
func wear(worn: Dictionary) -> void:
	if not profile.has("appearance"):
		return
	if _base_look.is_empty():
		_base_look = (profile["appearance"] as Dictionary).duplicate()
	var look: Dictionary = GameData.worn_look(_base_look, worn)
	if look == profile["appearance"]:
		return
	profile["appearance"] = look
	if _created != null:
		_created.apply_appearance(look)


func set_weapon_enchant(enchant_id: String) -> void:
	if _created != null:
		_created.call("set_weapon_enchant", enchant_id)


func set_style(style: String) -> void:
	if _created != null:
		_created.call("set_style", style)


## Ritmo das duas espadas: acelera os golpes; `spent` é o que o último poder gastou.
func set_rhythm(points: int, spent := -1) -> void:
	if _created != null:
		_created.call("set_rhythm", points, spent)


func rhythm_spent() -> int:
	return int(_created.get("rhythm_spent")) if _created != null else 0


## A espada da esquerda some da mão enquanto está voando.
func throw_offhand(seconds: float) -> void:
	if _created != null:
		_created.call("throw_offhand", seconds)


## Caminho do modelo da espada da esquerda.
func offhand_model() -> String:
	return str(_created.call("offhand_model")) if _created != null else ""


## Ponta do cano da arma de mão; Vector3.INF sem ela.
func muzzle(left: bool) -> Vector3:
	return _created.call("muzzle", left) if _created != null else Vector3.INF


func set_weapon_skin(item_id: String) -> void:
	if _created != null:
		_created.call("set_weapon_skin", item_id)


func set_shield_skin(item_id: String) -> void:
	if _created != null:
		_created.call("set_shield_skin", item_id)


func set_party_color(color: Color) -> void:
	_party_color.albedo_color = color
	if _created != null:
		_created.set_party_color(color)
	if _modular != null:
		_modular.set_party_color(color)


## Plays a short pose layered over the walk cycle. step selects combo variants.
func fish(mode: String, at: Vector3) -> void:
	if _created != null:
		_created.fish(mode, at)


func set_dance(clip: String) -> void:
	if _created != null:
		_created.set("dance", clip)


## Animações que o corpo atual sabe fazer (o menu de danças lê as Dance_*).
func clip_names() -> Array:
	return _created.call("clip_names") if _created != null else []


func set_riding(value: bool) -> void:
	riding = value
	if _created != null:
		_created.set_riding(value)


## Altura do quadril em pé, para o sentar encostar no lombo.
func hips_height() -> float:
	return _created.hips_height() if _created != null else 0.9


## Clipe do próximo golpe: [animação, começo, fim, fração do contato] (basics.gd).
func set_blow(clip: Array) -> void:
	if _created != null and _created.visible:
		_created.set("next_blow", clip)


func play_action(action: String, step := 0, length := -1.0) -> void:
	var resolved_len := length if length > 0.0 else float(ACTION_LENGTHS.get(action, 0.5))
	if _created != null and _created.visible:
		_created.action(action, step, resolved_len)
	if _sprite_hero != null and _sprite_hero.visible:
		_sprite_hero.action(action, step, resolved_len)
	if _pilot != null and _pilot.visible:
		_pilot.action(action, step, resolved_len)
	elif _modular != null and _modular.visible:
		_modular.action(action, step, resolved_len)
	if action == "mine":
		_pick_head.albedo_color = [Color("#888f98"), Color("#bd733c"), Color("#b3c0c9")][clampi(step, 0, 2)]
	if not ACTION_LENGTHS.has(action):
		return
	_action = action
	_action_step = step
	_action_time = 0.0
	_action_length = length if length > 0.0 else float(ACTION_LENGTHS[action])


## Empurrão do escudo na aparada.
func parry(seconds: float) -> void:
	if _created != null and _created.visible:
		_created.parry(seconds)


## Short visual freeze on impact. Never touches Engine.time_scale (shared by 4 players).
func hit_stop(seconds: float) -> void:
	_hold = maxf(_hold, seconds)
	if _created != null and _created.visible:
		_created.hit_stop(seconds)
	if _pilot != null and _pilot.visible:
		_pilot.hit_stop(seconds)
	if _modular != null and _modular.visible:
		_modular.hit_stop(seconds)
	if _sprite_hero != null and _sprite_hero.visible:
		_sprite_hero.hit_stop(seconds)


func set_downed(value: bool) -> void:
	_downed = value


## Tranco do golpe levado: o corpo inteiro é jogado e inclina para `way` (mundo), e volta.
## Vai por cima de qualquer animação e não tira o herói do lugar.
const RECOIL_TIME := 0.3
var _recoil_way := Vector3.ZERO
var _recoil_power := 0.0
var _recoil_t := 1.0


func recoil(way: Vector3, power: float) -> void:
	if way.length_squared() < 0.001:
		return
	_recoil_way = way.normalized()
	_recoil_power = power
	_recoil_t = 0.0


func _tick_recoil(delta: float) -> void:
	if _recoil_t >= 1.0 or _created == null:
		return
	_recoil_t = minf(_recoil_t + delta / RECOIL_TIME, 1.0)
	var k := smoothstep(0.0, 0.16, _recoil_t) * pow(1.0 - _recoil_t, 1.5) * _recoil_power
	var way := global_basis.orthonormalized().inverse() * _recoil_way
	_created.transform = Transform3D(Basis(Vector3.UP.cross(way).normalized(), 0.3 * k), way * 0.2 * k)
	if _recoil_t >= 1.0:
		_created.transform = Transform3D.IDENTITY


func flash(color := Color(1, 0.2, 0.15), strength := 1.0) -> void:
	_flash_color = color
	_flash = strength
	if _created != null and _created.visible:
		_created.flash(color, strength)
	if _modular != null and _modular.visible:
		_modular.flash(color, strength)
	if _sprite_hero != null and _sprite_hero.visible:
		_sprite_hero.flash(color, strength)


func get_action() -> String:
	return _action

func _unhandled_key_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F6:
			pilot_enabled = not pilot_enabled
			if not pilot_enabled:
				modular_enabled = false
		elif event.keycode == KEY_F8 and sprite_allowed:
			sprite_override = 0 if _sprite_active() else 1
		elif event.keycode == KEY_F7:
			modular_enabled = not modular_enabled
			if modular_enabled:
				pilot_enabled = false


func _sprite_active() -> bool:
	if not ArtFlags.SPRITES_2D or not sprite_allowed:
		return false
	if sprite_override >= 0:
		return sprite_override == 1
	return SpriteHeroVisual.CLASS_HERO.has(str(profile.get("class", ""))) or OS.get_cmdline_user_args().has("--sprite-hero")


# --- Poses -------------------------------------------------------------------

func _pose_melee(t: float) -> float:
	var arm := _arms[1]
	_arms[0].rotation.x = 0.7 # keep the shield up while swinging
	match _action_step % 3:
		0: # overhead chop
			arm.rotation.x = lerpf(2.9, 0.55, _ease_in(clampf((t - 0.3) / 0.3, 0.0, 1.0))) if t > 0.3 else lerpf(0.0, 2.9, t / 0.3)
			_torso.rotation.x = -0.18 * sin(t * PI)
		1: # horizontal sweep
			arm.rotation.x = 1.45
			arm.rotation.z = 0.9
			_torso.rotation.y = lerpf(0.9, -0.95, _ease_out(clampf((t - 0.2) / 0.45, 0.0, 1.0)))
		_: # spinning finisher
			arm.rotation.x = 1.45
			arm.rotation.z = 1.35
			_arms[0].rotation.z = -1.0
			return -TAU * _ease_out(clampf((t - 0.15) / 0.6, 0.0, 1.0))
	return 0.0


func _pose_shoot(t: float) -> void:
	_arms[0].rotation.x = 1.55
	_arms[0].rotation.z = -0.15
	_arms[1].rotation.x = 1.45 if t < 0.55 else lerpf(1.45, 0.9, (t - 0.55) / 0.45)
	_arms[1].rotation.z = 0.35
	_torso.rotation.y = 0.35 * sin(t * PI)


func _pose_cast(t: float) -> void:
	var raise := clampf(t / 0.35, 0.0, 1.0)
	var thrust := clampf((t - 0.35) / 0.3, 0.0, 1.0)
	_arms[1].rotation.x = lerpf(lerpf(0.3, 2.4, raise), 1.35, _ease_out(thrust))
	_arms[0].rotation.x = 0.9 * sin(t * PI)
	_torso.rotation.x = -0.12 * thrust


func _pose_special(t: float) -> float:
	var up := clampf(t / 0.45, 0.0, 1.0)
	var slam := clampf((t - 0.45) / 0.2, 0.0, 1.0)
	for arm: Node3D in _arms:
		arm.rotation.x = lerpf(lerpf(0.0, 2.95, up), 0.7, _ease_in(slam))
	_torso.rotation.x = 0.12 * up - 0.3 * slam * (1.0 - t)
	return 0.12 * up * (1.0 - slam) - 0.1 * slam * (1.0 - t)


func _pose_harvest(t: float, tool: Node3D) -> void:
	tool.visible = true
	var lift := clampf(t / 0.45, 0.0, 1.0)
	var strike := clampf((t - 0.45) / 0.22, 0.0, 1.0)
	var angle := lerpf(lerpf(0.4, 2.7, lift), 0.55, _ease_in(strike))
	_arms[1].rotation.x = angle
	_arms[0].rotation.x = angle * 0.85
	_arms[0].rotation.z = 0.25
	_torso.rotation.x = -0.22 * strike


func _pose_build(t: float) -> void:
	_hammer.visible = true
	_arms[1].rotation.x = 1.1 + sin(t * TAU * 2.0) * 0.6
	_arms[0].rotation.x = 0.9
	_torso.rotation.x = -0.25


func _ease_out(t: float) -> float:
	return 1.0 - pow(1.0 - t, 3.0)


func _ease_in(t: float) -> float:
	return t * t


# --- Profile -----------------------------------------------------------------

func _apply_profile() -> void:
	if profile.is_empty():
		profile = Catalog.normalize({})
	var race: String = profile["race"]
	var class_id: String = profile["class"]
	match race:
		"dwarf":
			_body_scale = dwarf_proportions
		"elf":
			_body_scale = elf_proportions
		"orc":
			_body_scale = orc_proportions
		_:
			_body_scale = Vector3.ONE
	var morphs: Dictionary = profile.get("morphs", {})
	var h_scale := float(morphs.get("height_scale", 1.0))
	var heavy := float(morphs.get("body_heavy", 0.0))
	var muscular := float(morphs.get("body_muscular", 0.2))
	var shoulders := float(morphs.get("shoulders_wide", 0.0))
	_body_scale = Vector3(
		_body_scale.x * (1.0 + heavy * 0.14 + muscular * 0.06),
		_body_scale.y * h_scale,
		_body_scale.z * (1.0 + heavy * 0.14)
	)
	_body.scale = _body_scale
	_torso.scale.x = (guardian_shoulders if class_id == "guardian" else 1.0) * (1.0 + shoulders * 0.18)
	_skin.albedo_color = Catalog.skin_color(profile)
	_eye_material.albedo_color = Catalog.eye_color(profile)
	_hair_material.albedo_color = Catalog.HAIR_COLORS.get(profile.get("hair_color", "chestnut"), Color("#48312a"))
	_cloth.albedo_color = Catalog.OUTFIT_COLORS[profile["outfit"]]
	_cloth_dark.albedo_color = _cloth.albedo_color.darkened(0.39)
	_trim.albedo_color = _cloth.albedo_color.lightened(0.38)
	var hooded := class_id == "ranger"
	for option: String in _hair:
		_hair[option].visible = option == profile["hair"] and not (hooded and option != "long")
	for option: String in _beard:
		_beard[option].visible = option == profile["beard"]
	var ear_kind := Catalog.resolved_ears(profile)
	for option: String in _ears:
		_ears[option].visible = option == ("pointed" if ear_kind == "long" else "orc" if ear_kind == "pointed" else "round")
	_tusks.visible = race == "orc" or profile.get("mouth") == "fangs"
	_orc_brow.visible = race == "orc" or profile.get("eyes") == "fierce"
	for id: String in _class_gear:
		for node: Node3D in _class_gear[id]:
			node.visible = id == class_id
			node.set_meta("class_visible", id == class_id)
	if _modular != null:
		_modular.apply_profile(profile)


func _class_visible(class_id: String) -> bool:
	return profile.get("class", "") == class_id


func _register_class(class_id: String, node: Node3D, right_hand := false) -> void:
	if not _class_gear.has(class_id):
		_class_gear[class_id] = []
	_class_gear[class_id].append(node)
	if right_hand:
		_right_weapons.append(node)


# --- Body --------------------------------------------------------------------

func _build_torso() -> void:
	_loft(_torso, _cloth, [
		Vector4(-0.15, 0.23, 0.15, 0), Vector4(0.05, 0.18, 0.135, 0),
		Vector4(0.37, 0.235, 0.158, 0), Vector4(0.47, 0.265, 0.133, 0),
		Vector4(0.53, 0.145, 0.104, 0),
	])
	_loft(_torso, _trim, [
		Vector4(-0.157, 0.235, 0.154, 0), Vector4(-0.126, 0.232, 0.153, 0),
	])
	_loft(_torso, _leather, [
		Vector4(-0.006, 0.193, 0.143, 0), Vector4(0.08, 0.193, 0.143, 0),
	])
	_box(_torso, _brass, Vector3(0.10, 0.09, 0.034), Vector3(0, 0.038, -0.152))
	_box(_torso, _boots, Vector3(0.057, 0.045, 0.02), Vector3(0, 0.04, -0.173))
	_loft(_torso, _skin, [Vector4(0.51, 0.08, 0.083, -0.018), Vector4(0.61, 0.083, 0.08, -0.025)])

	var pouch := LowPoly.group("BeltPouch", _torso, Vector3(0.18, -0.03, -0.079))
	pouch.rotation_degrees.y = -25.0
	_loft(pouch, _leather, [
		Vector4(-0.075, 0.054, 0.041, 0), Vector4(-0.04, 0.079, 0.052, 0),
		Vector4(0.073, 0.073, 0.055, 0), Vector4(0.095, 0.058, 0.044, 0),
	])
	_box(pouch, _brass, Vector3(0.022, 0.022, 0.014), Vector3(0, 0.027, -0.055))


func _build_head() -> void:
	_loft(_head, _skin, [
		Vector4(0.005, 0.083, 0.108, -0.014), Vector4(0.045, 0.142, 0.144, -0.008),
		Vector4(0.14, 0.174, 0.167, 0), Vector4(0.27, 0.169, 0.161, 0.011),
		Vector4(0.348, 0.112, 0.108, 0.018), Vector4(0.367, 0.044, 0.057, 0.014),
	], 10)
	_loft(_head, _skin, [Vector4(0.111, 0.027, 0.034, -0.155), Vector4(0.188, 0.017, 0.015, -0.164)], 5)
	var round_ears := LowPoly.group("RoundEars", _head)
	var pointed_ears := LowPoly.group("PointedEars", _head)
	var orc_ears := LowPoly.group("OrcEars", _head)
	_ears = {"round": round_ears, "pointed": pointed_ears, "orc": orc_ears}
	for side: float in [-1.0, 1.0]:
		var ear := _loft(round_ears, _skin, [Vector4(0.104, 0.027, 0.042, 0), Vector4(0.175, 0.031, 0.036, 0)], 5)
		ear.position.x = side * 0.164
		# Long elven ears sweep up and back.
		var elf_ear := LowPoly.limb(pointed_ears, _skin, Vector3(side * 0.16, 0.13, 0.01), Vector3(side * 0.34, 0.33, 0.1), 0.04, 0.008, 4)
		elf_ear.scale = Vector3(1.0, 1.0, 0.45)
		var orc_ear := LowPoly.limb(orc_ears, _skin, Vector3(side * 0.16, 0.12, 0.02), Vector3(side * 0.27, 0.22, 0.06), 0.045, 0.01, 4)
		orc_ear.scale = Vector3(1.0, 1.0, 0.55)
		var eye := _box(_head, _eye_material, Vector3(0.032, 0.023, 0.027), Vector3(side * 0.068, 0.184, -0.151))
		eye.rotation_degrees.y = -side * 21.0
		var brow := _box(_head, _hair_material, Vector3(0.052, 0.013, 0.02), Vector3(side * 0.069, 0.218, -0.147))
		brow.rotation_degrees = Vector3(0, -side * 21.0, side * 8.0)

	_tusks = LowPoly.group("Tusks", _head)
	for side: float in [-1.0, 1.0]:
		LowPoly.limb(_tusks, _bone, Vector3(side * 0.06, 0.04, -0.13), Vector3(side * 0.075, 0.13, -0.17), 0.022, 0.004, 4)
	_orc_brow = LowPoly.group("OrcBrow", _head)
	_box(_orc_brow, _skin, Vector3(0.25, 0.04, 0.05), Vector3(0, 0.225, -0.145), Vector3(-12, 0, 0))

	var short := LowPoly.group("ShortHair", _head)
	var tied := LowPoly.group("TiedHair", _head)
	var long_hair := LowPoly.group("LongHair", _head)
	for hair_root: Node3D in [short, tied, long_hair]:
		# A rear-biased scalp keeps the eyes clear under the angled camera.
		_loft(hair_root, _hair_material, [
			Vector4(0.138, 0.153, 0.086, 0.084), Vector4(0.248, 0.178, 0.123, 0.052),
			Vector4(0.284, 0.177, 0.165, 0.008), Vector4(0.355, 0.128, 0.128, 0.014),
			Vector4(0.388, 0.06, 0.064, 0.028),
		], 10)
	var fringe := _loft(short, _hair_material, [
		Vector4(0.239, 0.079, 0.036, -0.132), Vector4(0.301, 0.100, 0.052, -0.119),
		Vector4(0.353, 0.065, 0.034, -0.082),
	], 7)
	fringe.position.x = -0.047
	fringe.rotation_degrees.z = -12
	_loft(tied, _hair_material, [
		Vector4(0.075, 0.022, 0.033, 0.229), Vector4(0.172, 0.047, 0.055, 0.221),
		Vector4(0.284, 0.054, 0.057, 0.184), Vector4(0.32, 0.035, 0.047, 0.165),
	], 6)
	_loft(tied, _brass, [Vector4(0.244, 0.055, 0.056, 0.196), Vector4(0.272, 0.054, 0.054, 0.187)], 6)
	# Long hair falls behind the shoulders in a flat sheet.
	_loft(long_hair, _hair_material, [
		Vector4(-0.32, 0.12, 0.04, 0.17), Vector4(-0.12, 0.16, 0.06, 0.16),
		Vector4(0.12, 0.18, 0.08, 0.12), Vector4(0.3, 0.17, 0.1, 0.07),
	], 8)
	var side_lock := _loft(long_hair, _hair_material, [
		Vector4(-0.06, 0.04, 0.03, -0.05), Vector4(0.12, 0.05, 0.04, -0.07), Vector4(0.3, 0.07, 0.05, -0.09),
	], 6)
	side_lock.position.x = -0.16
	_hair = {"short": short, "tied": tied, "long": long_hair}

	var trimmed := LowPoly.group("TrimmedBeard", _head)
	_loft(trimmed, _hair_material, [
		Vector4(-0.037, 0.059, 0.046, -0.088), Vector4(0.01, 0.123, 0.071, -0.089),
		Vector4(0.10, 0.138, 0.058, -0.108),
	], 8)
	var long_beard := LowPoly.group("LongBeard", _head)
	_loft(long_beard, _hair_material, [
		Vector4(-0.202, 0.03, 0.034, -0.201), Vector4(-0.146, 0.07, 0.049, -0.188),
		Vector4(-0.035, 0.111, 0.067, -0.127), Vector4(0.102, 0.139, 0.061, -0.103),
	], 8)
	_loft(long_beard, _brass, [
		Vector4(-0.159, 0.068, 0.051, -0.19), Vector4(-0.127, 0.079, 0.055, -0.183),
	], 8)
	_beard = {"trimmed": trimmed, "long": long_beard}


func _build_limbs() -> void:
	for side: float in [-1.0, 1.0]:
		var suffix := "Left" if side < 0 else "Right"
		var leg := LowPoly.group(suffix + "Leg", _body, Vector3(side * 0.116, 0.655, 0))
		_legs.append(leg)
		_loft(leg, _cloth_dark, [
			Vector4(-0.265, 0.078, 0.087, -0.009), Vector4(-0.19, 0.086, 0.095, -0.017),
			Vector4(-0.045, 0.10, 0.117, 0.01), Vector4(0.065, 0.104, 0.108, 0.01),
		])
		var knee := LowPoly.group("Knee", leg, Vector3(0, -0.215, -0.012))
		_knees.append(knee)
		_loft(knee, _cloth_dark, [
			Vector4(-0.192, 0.073, 0.077, 0.024), Vector4(-0.035, 0.081, 0.085, -0.003),
			Vector4(0.055, 0.078, 0.086, -0.005),
		])
		_loft(knee, _boots, [
			Vector4(-0.436, 0.088, 0.141, -0.036), Vector4(-0.385, 0.094, 0.146, -0.038),
			Vector4(-0.31, 0.089, 0.13, -0.032), Vector4(-0.262, 0.077, 0.086, 0.012),
			Vector4(-0.101, 0.084, 0.093, 0.019),
		])
		_loft(knee, _leather, [
			Vector4(-0.15, 0.088, 0.091, 0.017), Vector4(-0.098, 0.09, 0.098, 0.018),
		])

		var arm := LowPoly.group(suffix + "Arm", _torso, Vector3(side * 0.25, 0.436, 0))
		arm.rotation_degrees.z = side * 11.0
		_loft(arm, _cloth_dark, [
			Vector4(-0.423, 0.049, 0.063, -0.026), Vector4(-0.255, 0.066, 0.073, -0.008),
			Vector4(-0.105, 0.083, 0.088, 0), Vector4(0.025, 0.084, 0.079, 0.005),
			Vector4(0.06, 0.046, 0.061, 0.003),
		])
		_loft(arm, _leather, [
			Vector4(-0.416, 0.062, 0.079, -0.023), Vector4(-0.294, 0.073, 0.079, -0.012),
		])
		_loft(arm, _skin, [
			Vector4(-0.515, 0.04, 0.041, -0.036), Vector4(-0.48, 0.061, 0.058, -0.039),
			Vector4(-0.398, 0.054, 0.055, -0.023),
		], 6)
		_arms.append(arm)


## Tools are visible only during their associated action.
func _build_tools() -> void:
	_axe = LowPoly.group("ToolAxe", _arms[1], Vector3(0, -0.48, -0.03))
	_axe.rotation_degrees.x = 80.0
	LowPoly.limb(_axe, _wood, Vector3(0, -0.12, 0), Vector3(0, 0.42, 0), 0.025, 0.022, 5)
	_box(_axe, _steel, Vector3(0.03, 0.13, 0.17), Vector3(0, 0.36, -0.08))
	_pick = LowPoly.group("ToolPick", _arms[1], Vector3(0, -0.48, -0.03))
	_pick.rotation_degrees.x = 80.0
	LowPoly.limb(_pick, _wood, Vector3(0, -0.13, 0), Vector3(0, 0.48, 0), 0.025, 0.024, 5)
	LowPoly.limb(_pick, _pick_head, Vector3(0, 0.46, 0), Vector3(0, 0.34, -0.24), 0.059, 0.009, 5)
	LowPoly.limb(_pick, _pick_head, Vector3(0, 0.46, 0), Vector3(0, 0.38, 0.14), 0.056, 0.018, 5)
	_hammer = LowPoly.group("ToolHammer", _arms[1], Vector3(0, -0.48, -0.03))
	_hammer.rotation_degrees.x = 80.0
	LowPoly.limb(_hammer, _wood, Vector3(0, -0.08, 0), Vector3(0, 0.34, 0), 0.022, 0.02, 5)
	_box(_hammer, _steel_dark, Vector3(0.09, 0.09, 0.2), Vector3(0, 0.34, 0))
	_axe.visible = false
	_pick.visible = false
	_hammer.visible = false


# --- Class gear --------------------------------------------------------------

func _build_guardian_gear() -> void:
	var gear := LowPoly.group("GuardianGear", _body)
	_torso_gear.append(gear)
	_register_class("guardian", gear)
	_cape(gear, "ShortCape", 0.67, 0.69)
	var clasp := _box(gear, _party_color, Vector3(0.106, 0.102, 0.031), Vector3(0, 1.135, -0.162))
	clasp.rotation_degrees.z = 45

	# Sword held in the right hand, blade forward and down.
	var sword := LowPoly.group("Sword", _arms[1], Vector3(0, -0.709, -0.348))
	sword.rotation_degrees.x = 55.0
	_register_class("guardian", sword, true)
	_loft(sword, _steel, [
		Vector4(-0.44, 0.009, 0.009, 0), Vector4(-0.345, 0.046, 0.021, 0),
		Vector4(0.295, 0.061, 0.023, 0),
	], 4, PI / 4.0)
	_box(sword, _brass, Vector3(0.183, 0.043, 0.066), Vector3(0, 0.31, 0))
	_loft(sword, _leather, [Vector4(0.325, 0.024, 0.027, 0), Vector4(0.475, 0.026, 0.027, 0)], 6)
	_loft(sword, _brass, [Vector4(0.462, 0.04, 0.037, 0), Vector4(0.504, 0.029, 0.029, 0)], 6)

	_shield = LowPoly.group("Shield", _arms[0], Vector3(-0.123, -0.335, -0.086))
	_shield.rotation_degrees = Vector3(0, 28, -10)
	_register_class("guardian", _shield)
	var rim := _loft(_shield, _steel_dark, [
		Vector4(-0.252, 0.025, 0.025, 0), Vector4(-0.128, 0.155, 0.041, 0),
		Vector4(0.095, 0.192, 0.047, 0), Vector4(0.202, 0.16, 0.032, 0),
	], 8, PI / 8.0)
	rim.name = "Rim"
	var face := _loft(_shield, _cloth, [
		Vector4(-0.217, 0.024, 0.019, -0.030), Vector4(-0.12, 0.129, 0.038, -0.030),
		Vector4(0.088, 0.158, 0.040, -0.030), Vector4(0.175, 0.133, 0.025, -0.027),
	], 8, PI / 8.0)
	face.name = "Face"
	var boss := _box(_shield, _brass, Vector3(0.093, 0.093, 0.058), Vector3(0, 0.016, -0.073))
	boss.rotation_degrees.z = 45


func _build_arcanist_gear() -> void:
	var gear := LowPoly.group("ArcanistGear", _body)
	_torso_gear.append(gear)
	_register_class("arcanist", gear)
	_cape(gear, "LongMantle", 0.36, 0.57)
	_loft(gear, _trim, [
		Vector4(1.01, 0.24, 0.163, 0), Vector4(1.17, 0.292, 0.183, 0.022),
		Vector4(1.27, 0.157, 0.136, 0.025),
	])
	var hood := _loft(gear, _cloth_dark, [
		Vector4(1.15, 0.072, 0.072, 0.151), Vector4(1.234, 0.157, 0.115, 0.152),
		Vector4(1.325, 0.136, 0.097, 0.123), Vector4(1.349, 0.08, 0.062, 0.112),
	], 8)
	hood.name = "FoldedHood"
	var sash := _box(gear, _party_color, Vector3(0.067, 0.369, 0.029), Vector3(0.017, 0.952, -0.151))
	sash.rotation_degrees.z = -34.0
	var pack := LowPoly.group("Satchel", gear, Vector3(0.179, 0.9, 0.205))
	pack.rotation_degrees.z = -13
	_loft(pack, _leather, [
		Vector4(-0.119, 0.077, 0.072, 0), Vector4(-0.073, 0.115, 0.085, 0),
		Vector4(0.110, 0.109, 0.088, 0), Vector4(0.149, 0.079, 0.071, 0),
	], 8)
	_loft(pack, _canvas, [Vector4(0.062, 0.112, 0.091, 0.008), Vector4(0.138, 0.112, 0.086, 0.004)], 8)
	_box(pack, _brass, Vector3(0.046, 0.051, 0.025), Vector3(0, 0.046, 0.095))

	_staff = LowPoly.group("Staff", _arms[1], Vector3(0.048, -0.444, -0.062))
	_staff.rotation_degrees = Vector3(-5.0, 21.0, -14.0)
	_register_class("arcanist", _staff, true)
	_loft(_staff, _leather, [
		Vector4(-0.58, 0.026, 0.031, 0), Vector4(0.22, 0.028, 0.026, -0.007),
		Vector4(0.74, 0.04, 0.033, 0.025), Vector4(0.92, 0.046, 0.036, 0.036),
	], 6)
	_loft(_staff, _brass, [Vector4(0.82, 0.07, 0.057, 0.029), Vector4(0.93, 0.071, 0.067, 0.035)], 6)
	var crystal := _material("#76cfc5", 0.15, false)
	crystal.emission_enabled = true
	crystal.emission = Color("#49a99e")
	crystal.emission_energy_multiplier = 0.9
	_loft(_staff, crystal, [
		Vector4(0.91, 0.043, 0.047, 0.039), Vector4(1.014, 0.105, 0.085, 0.033),
		Vector4(1.115, 0.064, 0.068, 0.02), Vector4(1.198, 0.01, 0.014, 0.013),
	], 5)


func _build_ranger_gear() -> void:
	var gear := LowPoly.group("RangerGear", _body)
	_torso_gear.append(gear)
	_register_class("ranger", gear)
	_cape(gear, "RangerCloak", 0.6, 0.62)
	var strap := _box(gear, _leather, Vector3(0.06, 0.48, 0.03), Vector3(0.0, 0.98, -0.158))
	strap.rotation_degrees.z = 38.0
	# Quiver with fletchings over the right shoulder.
	var quiver := LowPoly.group("Quiver", gear, Vector3(0.12, 0.98, 0.2))
	quiver.rotation_degrees = Vector3(12, 0, -22)
	_loft(quiver, _leather, [Vector4(-0.25, 0.06, 0.055, 0), Vector4(0.22, 0.075, 0.065, 0)], 7)
	_loft(quiver, _brass, [Vector4(0.18, 0.08, 0.07, 0), Vector4(0.22, 0.08, 0.07, 0)], 7)
	for i in 4:
		var x := -0.035 + 0.025 * i
		LowPoly.limb(quiver, _wood, Vector3(x, 0.2, 0.0), Vector3(x, 0.36, 0.01), 0.008, 0.008, 4)
		_box(quiver, _bone if i % 2 == 0 else _party_color, Vector3(0.012, 0.09, 0.05), Vector3(x, 0.33, 0.01))
	# The hood belongs to the head so it turns with it.
	_hood = LowPoly.group("RangerHood", _head)
	_register_class("ranger", _hood)
	_loft(_hood, _cloth_dark, [
		Vector4(0.02, 0.19, 0.17, 0.07), Vector4(0.17, 0.215, 0.2, 0.06),
		Vector4(0.3, 0.205, 0.19, 0.06), Vector4(0.41, 0.14, 0.15, 0.08),
		Vector4(0.46, 0.05, 0.07, 0.11),
	], 9)
	LowPoly.limb(_hood, _cloth_dark, Vector3(0, 0.32, 0.2), Vector3(0, 0.12, 0.38), 0.07, 0.015, 5)
	# Bow in the left hand: vertical when the arm is raised to shoot.
	var bow := LowPoly.group("Bow", _arms[0], Vector3(0, -0.5, -0.02))
	_register_class("ranger", bow)
	var points: Array[Vector3] = [
		Vector3(0, 0.13, -0.56), Vector3(0, 0.03, -0.3), Vector3(0, 0, 0),
		Vector3(0, 0.03, 0.3), Vector3(0, 0.13, 0.56),
	]
	for i in points.size() - 1:
		var r0 := 0.03 if i in [1, 2] else 0.02
		var r1 := 0.03 if i in [0, 1] else 0.02
		LowPoly.limb(bow, _wood, points[i], points[i + 1], r0, r1, 5)
	LowPoly.limb(bow, _canvas, points[0], points[4], 0.006, 0.006, 3)
	_box(bow, _leather, Vector3(0.07, 0.07, 0.12), Vector3(0, 0, 0))


func _build_druid_gear() -> void:
	var gear := LowPoly.group("DruidGear", _body)
	_torso_gear.append(gear)
	_register_class("druid", gear)
	# Long robe skirt over the legs.
	var robe := LowPoly.group("Robe", _body)
	_register_class("druid", robe)
	_loft(robe, _cloth, [
		Vector4(0.22, 0.33, 0.24, 0.01), Vector4(0.42, 0.28, 0.2, 0), Vector4(0.62, 0.235, 0.165, 0),
	], 9)
	_loft(robe, _trim, [Vector4(0.2, 0.335, 0.245, 0.01), Vector4(0.25, 0.33, 0.24, 0.01)], 9)
	# Leaf mantle across the shoulders.
	for i in 9:
		var angle := lerpf(-2.2, 2.2, i / 8.0)
		var leaf := _box(gear, _leaf if i % 2 == 0 else _leaf_dark, Vector3(0.13, 0.03, 0.2),
			Vector3(sin(angle) * 0.25, 1.18 - absf(angle) * 0.03, cos(angle) * 0.17 - 0.02))
		leaf.rotation = Vector3(-0.5 * cos(angle), angle, 0.45 * sin(angle))
	var belt := _box(gear, _leaf_dark, Vector3(0.43, 0.05, 0.3), Vector3(0, 0.76, 0))
	belt.rotation_degrees.z = 6.0
	# Antler circlet on the head.
	var crown := LowPoly.group("AntlerCrown", _head)
	_register_class("druid", crown)
	_loft(crown, _wood, [Vector4(0.29, 0.182, 0.172, 0.01), Vector4(0.32, 0.18, 0.17, 0.012)], 10)
	for side: float in [-1.0, 1.0]:
		var base := Vector3(side * 0.12, 0.33, 0.02)
		var tip := Vector3(side * 0.26, 0.56, 0.08)
		LowPoly.limb(crown, _bone, base, tip, 0.022, 0.01, 4)
		LowPoly.limb(crown, _bone, base.lerp(tip, 0.5), base.lerp(tip, 0.5) + Vector3(side * 0.02, 0.11, -0.07), 0.014, 0.006, 4)
		_box(crown, _leaf, Vector3(0.07, 0.02, 0.09), Vector3(side * 0.15, 0.31, -0.14), Vector3(0, side * 30.0, side * 20.0))
	# Living wood staff with a glowing seed.
	var staff := LowPoly.group("DruidStaff", _arms[1], Vector3(0.048, -0.444, -0.062))
	staff.rotation_degrees = Vector3(-5.0, 21.0, -14.0)
	_register_class("druid", staff, true)
	LowPoly.limb(staff, _wood, Vector3(0, -0.58, 0), Vector3(0.02, 0.4, 0.0), 0.03, 0.028, 6)
	LowPoly.limb(staff, _wood, Vector3(0.02, 0.4, 0), Vector3(-0.06, 0.86, 0.04), 0.028, 0.024, 6)
	LowPoly.limb(staff, _wood, Vector3(-0.06, 0.86, 0.04), Vector3(0.1, 1.0, 0.0), 0.022, 0.01, 5)
	LowPoly.limb(staff, _wood, Vector3(-0.06, 0.86, 0.04), Vector3(-0.16, 1.02, -0.02), 0.02, 0.008, 5)
	var seed_mat := _material("#9be36b", 0.0, false)
	seed_mat.emission_enabled = true
	seed_mat.emission = Color("#6fd14a")
	seed_mat.emission_energy_multiplier = 1.0
	var seed_mesh := SphereMesh.new()
	seed_mesh.radius = 0.075
	seed_mesh.height = 0.15
	seed_mesh.radial_segments = 6
	seed_mesh.rings = 3
	var seed_node := MeshInstance3D.new()
	seed_node.mesh = seed_mesh
	seed_node.material_override = seed_mat
	seed_node.position = Vector3(-0.03, 0.96, 0.02)
	staff.add_child(seed_node)
	for i in 4:
		var angle := i * TAU / 4.0
		_box(staff, _leaf, Vector3(0.1, 0.015, 0.06), Vector3(cos(angle) * 0.08 - 0.03, 0.9, sin(angle) * 0.08), Vector3(0, -rad_to_deg(angle), 25))


func _build_necromancer_gear() -> void:
	var gear := LowPoly.group("NecroGear", _body)
	_torso_gear.append(gear)
	_register_class("necromancer", gear)
	var robe := LowPoly.group("NecroRobe", _body)
	_register_class("necromancer", robe)
	var dark_cloth := _material("#1e2625", 0.0, true)
	var soul_mat := _material("#58f0b8", 0.0, false)
	soul_mat.emission_enabled = true
	soul_mat.emission = Color("#34e2a4")
	soul_mat.emission_energy_multiplier = 1.3
	_loft(robe, dark_cloth, [
		Vector4(0.20, 0.34, 0.25, 0.01), Vector4(0.42, 0.28, 0.20, 0), Vector4(0.62, 0.24, 0.17, 0),
	], 9)
	_loft(robe, soul_mat, [Vector4(0.18, 0.345, 0.255, 0.01), Vector4(0.22, 0.34, 0.25, 0.01)], 9)
	# Ombreiras ósseas
	for side: float in [-1.0, 1.0]:
		LowPoly.limb(gear, _bone, Vector3(side * 0.18, 1.18, 0.0), Vector3(side * 0.36, 1.24, -0.04), 0.045, 0.02, 5)
		LowPoly.limb(gear, _bone, Vector3(side * 0.22, 1.12, 0.06), Vector3(side * 0.34, 1.16, 0.12), 0.035, 0.015, 5)
	# Cajado das Ossadas na mão direita
	var staff := LowPoly.group("NecroStaff", _arms[1], Vector3(0.048, -0.444, -0.062))
	staff.rotation_degrees = Vector3(-5.0, 21.0, -14.0)
	_register_class("necromancer", staff, true)
	LowPoly.limb(staff, dark_cloth, Vector3(0, -0.58, 0), Vector3(0.0, 0.88, 0.0), 0.03, 0.025, 6)
	_box(staff, _bone, Vector3(0.16, 0.16, 0.16), Vector3(0.0, 0.96, 0.0))
	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 0.085
	orb_mesh.height = 0.17
	orb_mesh.radial_segments = 6
	orb_mesh.rings = 3
	var orb := MeshInstance3D.new()
	orb.mesh = orb_mesh
	orb.material_override = soul_mat
	orb.position = Vector3(0.0, 1.14, 0.0)
	staff.add_child(orb)


func _cape(parent: Node3D, node_name: String, hem: float, breadth: float) -> void:
	var cape := LowPoly.group(node_name, parent, Vector3(0, 1.17, 0.146))
	_capes.append(cape)
	var cloth := _loft(cape, _cloth, [
		Vector4(hem - 1.17, breadth * 0.5, 0.039, 0.106),
		Vector4(hem - 1.13, breadth * 0.5 - 0.007, 0.044, 0.102),
		Vector4(-0.21, 0.25, 0.054, 0.043),
		Vector4(-0.04, 0.242, 0.052, 0.016), Vector4(0.026, 0.16, 0.038, 0.002),
	], 8, PI / 8.0)
	cloth.name = "Cloth"
	_loft(cape, _trim, [
		Vector4(hem - 1.165, breadth * 0.5 + 0.003, 0.040, 0.107),
		Vector4(hem - 1.115, breadth * 0.5 - 0.003, 0.046, 0.099),
	], 8, PI / 8.0)
	var clasp := _box(cape, _party_color, Vector3(0.139, 0.153, 0.026), Vector3(0, -0.102, 0.087))
	clasp.rotation_degrees.z = 45.0


# --- Helpers -----------------------------------------------------------------

func _box(parent: Node3D, mat: StandardMaterial3D, size: Vector3, center: Vector3, euler_deg := Vector3.ZERO) -> MeshInstance3D:
	return LowPoly.box(parent, mat, size, center, euler_deg)


func _loft(parent: Node3D, mat: StandardMaterial3D, sections: Array[Vector4], sides := 8, phase := 0.0) -> MeshInstance3D:
	return LowPoly.loft(parent, mat, sections, sides, phase)


func _material(hex: String, metallic := 0.0, flashes := true) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.roughness = 0.82 if metallic == 0.0 else 0.56
	mat.metallic = metallic
	if flashes:
		_flash_materials.append(mat)
	return mat

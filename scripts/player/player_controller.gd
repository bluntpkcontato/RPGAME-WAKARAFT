extends CharacterBody3D
class_name PlayerController
## Local input, movement, combat and interaction for one adventurer. The owning
## peer simulates it; health and the downed state replicate to everyone. The
## server resolves hits through the GameDirector.

const Avatar = preload("res://scripts/player/character_avatar.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const Talents = preload("res://scripts/game/talents.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const SLOT_COLORS: Array[Color] = [
	Color(0.16, 0.55, 0.92, 1.0),
	Color(0.18, 0.76, 0.45, 1.0),
	Color(0.95, 0.58, 0.16, 1.0),
	Color(0.84, 0.30, 0.72, 1.0),
]
const DOWN_TIME := 12.0
const REVIVE_TIME := 1.6
const INPUT_BUFFER_TIME := 0.14
const COYOTE_TIME := 0.10
const JUMP_RISE_GRAVITY := 17.0
const JUMP_FALL_GRAVITY := 25.0
const TARGET_RANGE := 18.0
const TARGET_BREAK_RANGE := 23.0

signal action_used(kind: String)

@export_category("Movement / Movimento")
@export_range(1.0, 12.0, 0.1) var move_speed: float = 5.0
@export_range(1.0, 40.0, 0.5) var acceleration: float = 22.0
@export_range(1.0, 30.0, 0.5) var turn_speed: float = 14.0
@export_range(0.4, 2.5, 0.05) var jump_height := 1.42

@export_category("Multiplayer")
@export var player_slot: int = 0:
	set(value):
		player_slot = clampi(value, 0, SLOT_COLORS.size() - 1)
		_apply_visual_identity()

@export var display_name: String = "Jogador":
	set(value):
		display_name = value
		_apply_visual_identity()

# Replicated from the owner.
@export var health := 100.0
@export var max_health := 100.0
@export var downed := false
@export var airborne := false

var character_profile: Dictionary = {}
var class_id := "guardian"
var race_id := "human"
var kit: Dictionary = {}
var perks: Dictionary = {}

# Cooldowns and timers read by the HUD (owner only).
var attack_cooldown := 0.0
## Dodge charges: each dodge spends one; they come back one at a time.
## dodge_cooldown is the wait until the next dodge is possible (0 while a charge
## is left); dodge_recharge is the time until the next charge returns.
var dodge_cooldown := 0.0
var dodge_cooldown_max := 1.0
var dodge_charges := 2
var dodge_charges_max := 2
var dodge_recharge := 0.0
var special_cooldown := 0.0
var special_cooldown_max := 10.0
var _base_special_cooldown := 10.0
# Class/race values before powers (talents.gd), reapplied by _refresh_powers.
var _base_speed := 5.0
var _base_dodge_charges := 2
var _base_dodge_recharge := 2.0
var _dodge_distance_mult := 1.0
var _damage_taken_mult := 1.0
var _powers_timer := 0.0
var _bear := 0.0
var technique_cooldown := 0.0
var technique_window := 0.0
var inventory_open := false
var down_timer := 0.0
var interaction: Dictionary = {}
## True while this player has build mode (B) open: movement only, no combat.
var building := false
## Max health before crafted gear (leather armor adds on top of it).
var _base_max_health := 100.0
var _gear_health := 0.0
var interaction_progress := 0.0
var interaction_hold := 1.0

@onready var visual_root: Node3D = %VisualRoot
@onready var avatar: Avatar = $VisualRoot/CharacterAvatar
@onready var name_label: Label3D = %NameLabel

var camera_ground_height := 0.0
var _jump_buffer := 0.0
var _coyote := 0.0
var _jump_active := false
var _air_dash_used := false
var _combo_step := 0
var _combo_timer := 0.0
var _attack_lock := 0.0
var _dodge_time := 0.0
var _dodge_duration := 0.26
var _dodge_style := "roll"
var _dodge_trail_sent := false
var _dodge_landed := false
var _dodge_dir := Vector3.ZERO
## Mouse look: once the mouse moves (or clicks) the hero turns to face the cursor
## on the ground, walking with WASD while looking at it; touching a gamepad hands
## the facing back to the movement direction.
var mouse_look := false
const MOUSE_LOOK_MIN := 0.45
## Shots aim at the chest height above the ground under the cursor.
const AIM_HEIGHT := 1.1
## Physics layers the cursor ray meets: scenery (1) and enemies (4).
const AIM_RAY_MASK := 1 | 4
## Gamepad right stick: aim distance from the hero at a light and a full push.
const PAD_AIM_RANGE := Vector2(2.5, 10.0)
const PAD_AIM_DEADZONE := 0.28
const MOUSE_TURN_SPEED := 22.0
## Speed multiplier when walking straight away from where the hero looks.
const BACKPEDAL_SPEED := 0.72
## Remembered horizontal aim direction for mouse-directed W movement in top-down
## mode so walking over the cursor never spins the hero in place.
var _mouse_move_forward := Vector3.ZERO
var _dodge_distance := 0.0
var _invulnerable := 0.0
var _guard := 0.0
var _knock := Vector3.ZERO
## Walking velocity without knockback, so a hit pushes once instead of piling
## up every physics frame.
var _walk := Vector3.ZERO
var _interact_target: Node
var _harvest_timer := 0.0
var _door_interacted := false
var _regen_timer := 0.0
var _dodge_buffer := 0.0
var _special_buffer := 0.0
## A left click is remembered for a moment: a quick tap that presses and
## releases between two physics frames still shoots.
var _attack_buffer := 0.0
var _bar: ShaderMaterial
var _ground_ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _last_health := -1.0
var _previous_visual_yaw := 0.0
var locked_target: Node3D
var _target_ring: Node3D
var _target_ring_time := 0.0
var _visual_armor := -1
var _director: Node


func _enter_tree() -> void:
	if name.is_valid_int():
		set_multiplayer_authority(name.to_int())


func _ready() -> void:
	avatar.sprite_allowed = true
	add_to_group("players")
	collision_layer = 2
	collision_mask = 1
	camera_ground_height = global_position.y
	avatar.set_profile(character_profile)
	var normalized: Dictionary = avatar.profile
	class_id = normalized.get("class", "guardian")
	race_id = normalized.get("race", "human")
	kit = GameData.class_kit(class_id)
	perks = GameData.race_perks(race_id)
	move_speed = float(kit["speed"]) * float(perks.get("speed_mult", 1.0))
	_base_speed = move_speed
	max_health = float(kit["max_health"]) + float(perks.get("health_bonus", 0.0))
	_base_max_health = max_health
	health = max_health
	dodge_cooldown_max = float(kit["dodge"].get("recharge", kit["dodge"].get("cooldown", 1.0)))
	dodge_charges_max = int(kit["dodge"].get("charges", 1))
	dodge_charges = dodge_charges_max
	_base_dodge_charges = dodge_charges_max
	_base_dodge_recharge = dodge_cooldown_max
	special_cooldown_max = float(kit["special"]["cooldown"]) * float(perks.get("special_cooldown", 1.0))
	_base_special_cooldown = special_cooldown_max
	_bar = LowPoly.health_bar(self, 2.55, SLOT_COLORS[player_slot].lightened(0.2), 0.8)
	_bar.set_shader_parameter("visible_alpha", 0.0 if is_multiplayer_authority() else 1.0)
	_build_ground_ring()
	_apply_visual_identity()
	reset_physics_interpolation()


func is_alive() -> bool:
	return not downed and is_inside_tree()


func peer_id() -> int:
	return name.to_int() if name.is_valid_int() else 1


func _get_director() -> Node:
	if _director == null:
		_director = get_tree().get_first_node_in_group("director")
	return _director


func _process(delta: float) -> void:
	var director := _get_director()
	if director != null:
		var tier: int = director.call("armor_tier", peer_id())
		if tier != _visual_armor:
			_visual_armor = tier
			avatar.set_armor_tier(tier)
	# MultiplayerSynchronizer already reproduces velocity on remote avatars.
	var ground := Vector2(velocity.x, velocity.z).length() if _dodge_time <= 0.0 else 0.0
	avatar.set_movement_ratio(ground / move_speed)
	# Movement relative to where the hero looks (+1 forward, -1 backwards;
	# side +1 = to the hero's right) for backpedal / strafe animations.
	var flat_vel := Vector3(velocity.x, 0.0, velocity.z)
	if ground > 0.3:
		var fwd := _facing()
		fwd.y = 0.0
		fwd = fwd.normalized()
		avatar.move_forward = flat_vel.normalized().dot(fwd)
		avatar.move_side = flat_vel.normalized().dot(fwd.cross(Vector3.UP))
	else:
		avatar.move_forward = 1.0
		avatar.move_side = 0.0
	avatar.ground_speed = ground
	avatar.airborne = airborne
	var yaw := visual_root.rotation.y
	avatar.turn_lean = clampf(angle_difference(_previous_visual_yaw, yaw) / maxf(delta * 8.0, 0.001), -1.0, 1.0)
	_previous_visual_yaw = yaw
	avatar.set_downed(downed)
	_bar.set_shader_parameter("ratio", clampf(health / maxf(max_health, 1.0), 0.0, 1.0))
	if _last_health >= 0.0 and health < _last_health - 0.5 and not is_multiplayer_authority():
		avatar.flash()
	_last_health = health
	name_label.modulate.a = 0.55 if downed else 1.0
	if is_multiplayer_authority():
		_apply_gear()
		_update_target_lock(delta)
	if is_multiplayer_authority() and not downed and not inventory_open and not _is_ui_text_focused():
		if Input.is_action_just_pressed("dodge") and not building:
			_dodge_buffer = INPUT_BUFFER_TIME
		if Input.is_action_just_pressed("special") and not building:
			_special_buffer = INPUT_BUFFER_TIME
		if Input.is_action_just_pressed("jump") and not building:
			_jump_buffer = INPUT_BUFFER_TIME


func _input(event: InputEvent) -> void:
	if not is_multiplayer_authority():
		return
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		mouse_look = true
	elif event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.4):
		mouse_look = false
	if downed or inventory_open or building or _is_ui_text_focused():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R or event.keycode == KEY_X:
			cycle_target()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_C and is_instance_valid(locked_target):
			clear_target()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _topdown_aiming()):
			var over := get_viewport().gui_get_hovered_control()
			if not (over is BaseButton):
				_attack_buffer = INPUT_BUFFER_TIME
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				target_enemy_in_crosshair()
			else:
				target_enemy_under_cursor()
	elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_MIDDLE:
		# Dragging with the middle button turns the camera; a plain click
		# still cycles the target.
		var rig := get_tree().get_first_node_in_group("game_camera")
		if rig == null or float(rig.get("last_orbit_drag")) < 8.0:
			cycle_target()


func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority():
		return
	_tick_timers(delta)

	var input_vector := Vector2.ZERO
	var typing := _is_ui_text_focused()
	if not typing and not downed and not inventory_open:
		input_vector = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var move_direction := _get_move_direction(input_vector)
	# Hold Alt: walk to the mouse cursor (picks up fruit drops on the way).
	if move_direction == Vector3.ZERO and not typing and not downed and not inventory_open and Input.is_physical_key_pressed(KEY_ALT):
		move_direction = _cursor_direction(0.8)
		if move_direction != Vector3.ZERO:
			mouse_look = true
	var can_act := not typing and not downed and not building and not inventory_open
	var grounded := is_on_floor()
	if can_act:
		_update_jump_input(grounded)
		if (_dodge_buffer > 0.0 or Input.is_action_just_pressed("dodge")) and _try_dodge(move_direction):
			_dodge_buffer = 0.0
		if Input.is_action_just_pressed("eat"):
			var director := _get_director()
			if director != null:
				director.get_node("Survival").rpc_id(1, "request_eat", "")
		if Input.is_action_just_pressed("aid"):
			var director := _get_director()
			if director != null:
				director.get_node("Survival").rpc_id(1, "request_aid", "")
		if Input.is_action_just_pressed("potion"):
			var director := _get_director()
			if director != null:
				director.get_node("Survival").rpc_id(1, "request_potion")
	else:
		_jump_buffer = 0.0

	if downed:
		down_timer -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		_walk = Vector3.ZERO
		if down_timer <= 0.0:
			_respawn_at_hearth()
	elif _dodge_time > 0.0:
		_advance_dodge(delta, move_direction)
	else:
		var look := Vector3.ZERO
		if not inventory_open and not downed and interaction_progress <= 0.0:
			var pad := _pad_aim_offset()
			if pad != Vector3.ZERO:
				look = pad.normalized()
			elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				look = _captured_view_forward()
			elif mouse_look or _topdown_aiming():
				look = _cursor_direction()
		var speed := move_speed * (0.35 if _attack_lock > 0.0 else 1.0)
		if interaction_progress > 0.0:
			speed = 0.0
		# Twin-stick feel: the hero keeps looking at the cursor, so walking
		# away from it is a slower backpedal and sideways a slight strafe.
		if look != Vector3.ZERO and move_direction.length_squared() > 0.001:
			var along := move_direction.normalized().dot(look)
			speed *= lerpf(BACKPEDAL_SPEED, 1.0, clampf((along + 1.0) * 0.5, 0.0, 1.0) ** 0.6)
		var target := move_direction * speed
		var turning := _walk.length_squared() > 0.1 and _walk.dot(target) < 0.0
		var traction := 1.65 if turning or target.length_squared() < _walk.length_squared() else 1.12
		_walk = _walk.move_toward(target, acceleration * traction * delta * (1.0 if grounded else 0.66))
		velocity.x = _walk.x + _knock.x
		velocity.z = _walk.z + _knock.z
		# Top-down mode: the hero always faces where the mouse aims, even while
		# walking — the view direction when the mouse is captured, the cursor
		# while Alt frees it. Without a mouse (gamepad) or in the 3rd-person
		# camera the hero faces the run direction.
		if _attack_lock > 0.0:
			pass
		elif look != Vector3.ZERO:
			visual_root.rotation.y = lerp_angle(visual_root.rotation.y, atan2(-look.x, -look.z), 1.0 - exp(-MOUSE_TURN_SPEED * delta))
		elif move_direction.length_squared() > 0.001:
			_face(move_direction, delta)

	if grounded:
		if velocity.y < 0.0:
			velocity.y = 0.0
	else:
		if _jump_active and velocity.y > 0.0 and not Input.is_action_pressed("jump"):
			velocity.y = minf(velocity.y, 2.6)
		velocity.y -= (JUMP_RISE_GRAVITY if velocity.y > 0.0 else JUMP_FALL_GRAVITY) * delta

	var vertical_speed := velocity.y
	move_and_slide()
	var min_terrain_y := WorldTerrain.height_at(global_position.x, global_position.z)
	if global_position.y < min_terrain_y - 0.12:
		global_position.y = min_terrain_y + 0.02
		if velocity.y < 0.0:
			velocity.y = 0.0
	airborne = not is_on_floor()
	if is_on_floor():
		camera_ground_height = global_position.y
		_air_dash_used = false
		_coyote = COYOTE_TIME
		if not grounded and vertical_speed < -3.4 and not downed:
			_rpc_action.rpc("land", 0)
		if velocity.y <= 0.0:
			_jump_active = false
	if _dodge_time > 0.0:
		for i in get_slide_collision_count():
			if get_slide_collision(i).get_normal().dot(_dodge_dir) < -0.60:
				_dodge_time = 0.0
				_walk = Vector3.ZERO
				_invulnerable = minf(_invulnerable, 0.045)
				break

	if not can_act or _dodge_time > 0.0 or not is_on_floor():
		_update_interaction(delta, false)
	if not can_act:
		_dodge_buffer = 0.0
		_special_buffer = 0.0
		return
	var left_click_attack := (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _topdown_aiming()) and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if _dodge_time <= 0.0 and (Input.is_action_pressed("attack") or left_click_attack or _attack_buffer > 0.0):
		_try_attack()
	if _special_buffer > 0.0 or Input.is_action_just_pressed("special"):
		if _try_special():
			_special_buffer = 0.0
	if Input.is_action_just_pressed("technique"):
		_try_technique()
	if _dodge_time <= 0.0 and is_on_floor():
		_update_interaction(delta, Input.is_action_pressed("interact"))
	_hearth_regen(delta)


func _update_jump_input(grounded: bool) -> void:
	if Input.is_action_just_pressed("jump"):
		_jump_buffer = INPUT_BUFFER_TIME
	if _jump_buffer <= 0.0 or _jump_active or (not grounded and _coyote <= 0.0):
		return
	_jump_buffer = 0.0
	_coyote = 0.0
	_jump_active = true
	velocity.y = sqrt(2.0 * JUMP_RISE_GRAVITY * jump_height)
	interaction_progress = 0.0
	_rpc_action.rpc("jump", 0)
	action_used.emit("jump")


func _advance_dodge(delta: float, direction: Vector3) -> void:
	var start := 1.0 - _dodge_time / _dodge_duration
	_dodge_time = maxf(_dodge_time - delta, 0.0)
	var end := 1.0 - _dodge_time / _dodge_duration
	var displacement := (_dodge_curve(end) - _dodge_curve(start)) * _dodge_distance
	var burst := _dodge_dir * (displacement / delta)
	velocity.x = burst.x
	velocity.z = burst.z
	if not _dodge_trail_sent and end >= 0.45:
		_dodge_trail_sent = true
		_rpc_dodge_pulse.rpc(_dodge_style, _dodge_dir)
	# Rolls land at 86% (sprite_hero_visual.ROLL_LAND): a small shake for the owner.
	if not _dodge_landed and end >= 0.86 and _dodge_style != "blink":
		_dodge_landed = true
		get_tree().call_group("game_camera", "shake", 0.16)
	_walk = direction * move_speed * 0.72 if _dodge_time <= 0.0 else Vector3.ZERO


func _dodge_curve(t: float) -> float:
	if _dodge_style == "blink":
		return 0.20 * t + 0.80 * (1.0 - pow(1.0 - t, 3.0))
	if _dodge_style == "roll":
		return lerpf(t, smoothstep(0.0, 1.0, t), 0.47)
	return t + 0.75 * t * (1.0 - t)


func _tick_timers(delta: float) -> void:
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	if dodge_charges < dodge_charges_max:
		dodge_recharge = maxf(0.0, dodge_recharge - delta)
		if dodge_recharge <= 0.0:
			dodge_charges += 1
			dodge_recharge = dodge_cooldown_max if dodge_charges < dodge_charges_max else 0.0
	dodge_cooldown = 0.0 if dodge_charges > 0 else dodge_recharge
	special_cooldown = maxf(0.0, special_cooldown - delta)
	technique_cooldown = maxf(0.0, technique_cooldown - delta)
	technique_window = maxf(0.0, technique_window - delta)
	_dodge_buffer = maxf(0.0, _dodge_buffer - delta)
	_special_buffer = maxf(0.0, _special_buffer - delta)
	_attack_buffer = maxf(0.0, _attack_buffer - delta)
	_combo_timer = maxf(0.0, _combo_timer - delta)
	_attack_lock = maxf(0.0, _attack_lock - delta)
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	_coyote = maxf(0.0, _coyote - delta)
	_invulnerable = maxf(0.0, _invulnerable - delta)
	_guard = maxf(0.0, _guard - delta)
	_bear = maxf(0.0, _bear - delta)
	_knock = _knock.move_toward(Vector3.ZERO, delta * 18.0)


func _face(direction: Vector3, delta: float, instant := false) -> void:
	var target_yaw := atan2(-direction.x, -direction.z)
	visual_root.rotation.y = target_yaw if instant else lerp_angle(visual_root.rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))


## Where the view points while the mouse is captured (both over-the-shoulder
## TPS camera and legacy captured top-down); ZERO otherwise.
func _captured_view_forward() -> Vector3:
	var rig := get_tree().get_first_node_in_group("game_camera")
	if rig == null or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return Vector3.ZERO
	if rig.has_method("view_forward"):
		return rig.call("view_forward")
	return Vector3.ZERO


func _is_action_camera() -> bool:
	var rig := get_tree().get_first_node_in_group("game_camera")
	return rig != null and bool(rig.get("action_camera"))


## Where the view points while the mouse is captured in the top-down view
## (legacy steering); ZERO otherwise.
func _topdown_view_forward() -> Vector3:
	var rig := get_tree().get_first_node_in_group("game_camera")
	if rig == null or not rig.has_method("is_topdown_captured") or not bool(rig.call("is_topdown_captured")) \
			or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return Vector3.ZERO
	return rig.call("view_forward")


## Top-down view with the game's hidden, free cursor: the hero aims at it.
func _topdown_aiming() -> bool:
	var rig := get_tree().get_first_node_in_group("game_camera")
	return rig != null and rig.has_method("is_topdown_aiming") and bool(rig.call("is_topdown_aiming"))


## Right stick on a gamepad: a flat offset from the hero to the aim point,
## ZERO in the dead zone. The stick follows the camera like the left one.
func _pad_aim_offset() -> Vector3:
	if not is_multiplayer_authority() or Input.get_connected_joypads().is_empty():
		return Vector3.ZERO
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if stick.length() < PAD_AIM_DEADZONE:
		return Vector3.ZERO
	var dir := _get_camera_relative_direction(stick.normalized())
	if dir == Vector3.ZERO:
		return Vector3.ZERO
	var push := clampf((stick.length() - PAD_AIM_DEADZONE) / (1.0 - PAD_AIM_DEADZONE), 0.0, 1.0)
	return dir.normalized() * lerpf(PAD_AIM_RANGE.x, PAD_AIM_RANGE.y, push)


## What lies under the mouse cursor: {"point", "normal", "enemy"} from a ray
## through the camera against the scenery (terrain, trees, rocks, structures)
## and the enemies; {} when the ray meets nothing (sky, outside the map).
## `screen` overrides the mouse position (tests).
func cursor_hit(screen := Vector2.INF) -> Dictionary:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not is_inside_tree():
		return {}
	var mouse := get_viewport().get_mouse_position() if not screen.is_finite() else screen
	var from := camera.project_ray_origin(mouse)
	var query := PhysicsRayQueryParameters3D.create(from, from + camera.project_ray_normal(mouse) * 400.0, AIM_RAY_MASK)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {}
	var enemy: Node3D = null
	var collider: Object = hit.get("collider")
	if collider is Node3D and (collider as Node).is_in_group("enemies"):
		enemy = collider as Node3D
	return {"point": hit["position"], "normal": hit["normal"], "enemy": enemy}


## Shoulder camera: what the crosshair in the middle of the screen covers —
## an enemy, a ledge, a tree, the ground or the sky — so shots always converge
## dead-on through the center reticle with zero shoulder-parallax drift.
const CROSSHAIR_RANGE := 80.0
func crosshair_aim_point() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not is_inside_tree():
		return Vector3.INF
	var centre := get_viewport().get_visible_rect().size * 0.5
	var from := camera.project_ray_origin(centre)
	var dir := camera.project_ray_normal(centre).normalized()
	var muzzle := global_position + Vector3(0, AIM_HEIGHT, 0)
	var hero_depth := maxf((muzzle - from).dot(dir), 0.0)
	var weapon_range := clampf(float(kit.get("basic", {}).get("range", 14.0)), 12.0, 26.0)
	var space := get_world_3d().direct_space_state

	# 1) Find nearest blocking scenery in front of the hero's depth plane so
	#    walls or trunks behind the hero never steal the crosshair ray.
	var scenery_hit_pos := Vector3.INF
	var scenery_t := CROSSHAIR_RANGE
	var exclude: Array[RID] = [get_rid()]
	for _attempt in 5:
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * (hero_depth + CROSSHAIR_RANGE), 1)
		q.exclude = exclude
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			break
		var hit_pos: Vector3 = hit["position"]
		var along := (hit_pos - from).dot(dir)
		if along < hero_depth + 0.15:
			exclude.append(hit["rid"])
			continue
		scenery_hit_pos = hit_pos
		scenery_t = along
		break

	# 2) Direct enemy physics ray along the crosshair up to the blocking wall.
	var enemy_start := from + dir * maxf(hero_depth - 0.35, 0.0)
	var enemy_end := from + dir * minf(scenery_t + 0.25, hero_depth + CROSSHAIR_RANGE)
	var eq := PhysicsRayQueryParameters3D.create(enemy_start, enemy_end, 4)
	eq.exclude = [get_rid()]
	var ehit := space.intersect_ray(eq)
	if not ehit.is_empty():
		var col: Object = ehit.get("collider")
		if col is Node3D and (col as Node).is_in_group("enemies"):
			var enemy := col as Node3D
			return enemy.global_position + Vector3(0, 0.6 + float(enemy.get("radius")) * 0.6, 0)

	# 3) Silhouette-matched enemy aim check along the crosshair ray (2D sprites
	#    read slightly wider than their 0.8*r physics capsule).
	var best_enemy: Node3D = null
	var best_miss := INF
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		if not (node is Node3D) or not node.call("is_alive"):
			continue
		var enemy := node as Node3D
		var r := maxf(float(enemy.get("radius")), 0.45)
		var body_pos := enemy.global_position + Vector3(0, 0.6 + r * 0.6, 0)
		var t := (body_pos - from).dot(dir)
		if t < hero_depth - 0.2 or t > minf(scenery_t + 0.35, hero_depth + weapon_range + 6.0):
			continue
		var miss := (body_pos - (from + dir * t)).length()
		if miss <= maxf(r * 1.15, 0.58) and miss < best_miss:
			best_miss = miss
			best_enemy = enemy
	if best_enemy != null:
		return best_enemy.global_position + Vector3(0, 0.6 + float(best_enemy.get("radius")) * 0.6, 0)

	# 4) Scenery point directly under the crosshair, or converge cleanly at
	#    weapon range on the crosshair ray when aiming at open sky/horizon.
	if scenery_hit_pos.is_finite():
		var from_muzzle := scenery_hit_pos - muzzle
		if Vector2(from_muzzle.x, from_muzzle.z).length() >= 1.1:
			return scenery_hit_pos
	return from + dir * (hero_depth + weapon_range)


## The world point the mouse aims at: an enemy's body, or chest height above
## the ground / ledge / slope under the cursor (so arrows fly over the ground
## toward it instead of diving into it). Falls back to the hero's ground plane.
func cursor_aim_point(screen := Vector2.INF) -> Vector3:
	var hit := cursor_hit(screen)
	if not hit.is_empty():
		var enemy: Node3D = hit["enemy"]
		if enemy != null:
			return enemy.global_position + Vector3(0, 0.6 + float(enemy.get("radius")) * 0.6, 0)
		var point: Vector3 = hit["point"]
		var normal: Vector3 = hit["normal"]
		# Ground-like surfaces get the shot height on top; walls and trunks are
		# aimed at where the cursor touches them.
		return point + Vector3(0, AIM_HEIGHT, 0) if normal.y > 0.5 else point
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return Vector3.INF
	var mouse := get_viewport().get_mouse_position() if not screen.is_finite() else screen
	var from := camera.project_ray_origin(mouse)
	var dir := camera.project_ray_normal(mouse)
	if absf(dir.y) < 0.001:
		return Vector3.INF
	var plane_y := global_position.y
	var on_plane := from + dir * ((plane_y - from.y) / dir.y)
	if (on_plane - from).dot(dir) < 0.0:
		return Vector3.INF
	return on_plane + Vector3(0, AIM_HEIGHT, 0)


## The world point attacks go to (sent to the host with every shot):
## locked target, then the action camera's centre line, the gamepad stick, the
## mouse cursor, and finally where the hero walks or faces.
func aim_point() -> Vector3:
	var chest := global_position + Vector3(0, AIM_HEIGHT, 0)
	var in_action := _is_action_camera()
	if is_instance_valid(locked_target) and locked_target.call("is_alive"):
		var lock_body := locked_target.global_position + Vector3(0, 0.6 + float(locked_target.get("radius")) * 0.6, 0)
		# In over-the-shoulder mode, only curve to a locked target if it is
		# still roughly in front of the crosshair; otherwise always shoot where
		# the player is aiming.
		if not in_action:
			return lock_body
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var cam_fwd := -cam.global_basis.z.normalized()
			var to_lock := (lock_body - cam.global_position).normalized()
			if cam_fwd.dot(to_lock) > 0.88:
				return lock_body
	if in_action or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var centre := crosshair_aim_point()
		if centre.is_finite():
			return centre
	var pad := _pad_aim_offset()
	if pad != Vector3.ZERO:
		var spot := global_position + pad
		return Vector3(spot.x, WorldTerrain.height_at(spot.x, spot.z) + AIM_HEIGHT, spot.z)
	if _topdown_aiming() or mouse_look or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		var at_cursor := cursor_aim_point()
		if at_cursor.is_finite():
			var flat := at_cursor - global_position
			flat.y = 0.0
			if flat.length() > 0.2:
				return at_cursor
	var input_vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var moving := _get_camera_relative_direction(input_vector)
	var ahead := moving.normalized() if moving.length_squared() > 0.01 else _facing()
	ahead.y = 0.0
	return chest + ahead.normalized() * 8.0


func _facing() -> Vector3:
	return -visual_root.global_basis.z.normalized()


## Flat direction from the hero to what the mouse cursor points at (terrain,
## ledge, enemy), or ZERO when the cursor sits on the hero.
func _cursor_direction(min_distance := MOUSE_LOOK_MIN) -> Vector3:
	var point := cursor_aim_point()
	if not point.is_finite():
		return Vector3.ZERO
	var flat := point - global_position
	flat.y = 0.0
	return flat.normalized() if flat.length() > min_distance else Vector3.ZERO


## Locked target takes priority (Tab-Target); in captured 3rd-person Action
## mode (Black Desert / Aion 2), aim follows the center camera reticle;
## in isometric mode mouse aims at cursor on the ground.
func _aim_direction() -> Vector3:
	return _flat_toward(aim_point())


## Flat direction from the hero to `point`, or the facing when it is on top of
## the hero (or not a point).
func _flat_toward(point: Vector3) -> Vector3:
	if point.is_finite():
		var flat := point - global_position
		flat.y = 0.0
		if flat.length_squared() > 0.01:
			return flat.normalized()
	var facing := _facing()
	facing.y = 0.0
	return facing.normalized() if facing.length_squared() > 0.0001 else Vector3.FORWARD


## Locks the enemy closest to the center camera aim line (Action 3rd-person).
func target_enemy_in_crosshair() -> Node3D:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return cycle_target()
	var cam_fwd := -cam.global_transform.basis.z
	cam_fwd.y = 0.0
	cam_fwd = cam_fwd.normalized() if cam_fwd.length_squared() > 0.001 else _facing()
	var best: Node3D = null
	var best_score := -INF
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		if not (enemy is Node3D) or not enemy.call("is_alive"):
			continue
		var e3 := enemy as Node3D
		var delta := e3.global_position - global_position
		delta.y = 0.0
		var dist := delta.length()
		if dist > TARGET_RANGE or dist < 0.05:
			continue
		var align := delta.normalized().dot(cam_fwd)
		if align < 0.35:
			continue
		var score := align * 12.0 - dist * 0.35
		if score > best_score:
			best_score = score
			best = e3
	if best != null:
		locked_target = best
		_ensure_target_ring()
	else:
		clear_target()
	return best


func cycle_target() -> Node3D:
	var candidates: Array[Node3D] = []
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		if not (enemy is Node3D) or not enemy.call("is_alive"):
			continue
		var e3 := enemy as Node3D
		if global_position.distance_to(e3.global_position) <= TARGET_RANGE:
			candidates.append(e3)
	if candidates.is_empty():
		clear_target()
		return null
	candidates.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return global_position.distance_squared_to(a.global_position) < global_position.distance_squared_to(b.global_position)
	)
	var idx := candidates.find(locked_target)
	locked_target = candidates[(idx + 1) % candidates.size()]
	_ensure_target_ring()
	return locked_target


func target_enemy_under_cursor() -> Node3D:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return null
	var mouse := get_viewport().get_mouse_position()
	var from := camera.project_ray_origin(mouse)
	var dir := camera.project_ray_normal(mouse)
	if absf(dir.y) < 0.001:
		return null
	var ground_hit := from + dir * ((global_position.y - from.y) / dir.y)
	var under := cursor_hit()
	if not under.is_empty() and under["enemy"] != null and global_position.distance_to((under["enemy"] as Node3D).global_position) <= TARGET_RANGE:
		locked_target = under["enemy"]
		_ensure_target_ring()
		return locked_target
	if not under.is_empty():
		ground_hit = under["point"]
	var best: Node3D = null
	var best_dist := 2.4
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		if not (enemy is Node3D) or not enemy.call("is_alive"):
			continue
		var e3 := enemy as Node3D
		if global_position.distance_to(e3.global_position) > TARGET_RANGE:
			continue
		var d := Vector2(e3.global_position.x - ground_hit.x, e3.global_position.z - ground_hit.z).length()
		if d < best_dist:
			best_dist = d
			best = e3
	if best != null:
		locked_target = best
		_ensure_target_ring()
	else:
		clear_target()
	return best


func clear_target() -> void:
	locked_target = null
	if is_instance_valid(_target_ring):
		_target_ring.visible = false


func _ensure_target_ring() -> void:
	if is_instance_valid(_target_ring):
		_target_ring.visible = true
		return
	var ring_root := Node3D.new()
	ring_root.name = "TargetLockRing"
	ring_root.top_level = true
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#f4c254")
	mat.emission_enabled = true
	mat.emission = Color("#f27938")
	mat.emission_energy_multiplier = 1.6
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var torus := TorusMesh.new()
	torus.inner_radius = 0.72
	torus.outer_radius = 0.84
	torus.rings = 24
	torus.ring_segments = 6
	var mi := MeshInstance3D.new()
	mi.mesh = torus
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_root.add_child(mi)
	for i in 4:
		var ang := float(i) * PI * 0.5
		var pip := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.14, 0.05, 0.24)
		pip.mesh = box
		pip.material_override = mat
		pip.position = Vector3(sin(ang) * 0.96, 0.02, cos(ang) * 0.96)
		pip.rotation.y = ang
		pip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring_root.add_child(pip)
	add_child(ring_root)
	_target_ring = ring_root


func _update_target_lock(delta: float) -> void:
	if locked_target != null:
		if not is_instance_valid(locked_target) or not locked_target.call("is_alive") \
				or global_position.distance_to(locked_target.global_position) > TARGET_BREAK_RANGE:
			clear_target()
			return
		_ensure_target_ring()
		_target_ring_time += delta
		var radius := maxf(float(locked_target.get("radius")), 0.55) * 1.45
		var pulse := 1.0 + sin(_target_ring_time * 5.0) * 0.05
		_target_ring.global_position = Vector3(locked_target.global_position.x, locked_target.global_position.y + 0.07, locked_target.global_position.z)
		_target_ring.rotation.y += delta * 1.4
		_target_ring.scale = Vector3(radius * pulse, 1.0, radius * pulse)
	elif is_instance_valid(_target_ring):
		_target_ring.visible = false


# --- Combat ---------------------------------------------------------------------

func _try_attack() -> void:
	if attack_cooldown > 0.0 or _dodge_time > 0.0 or interaction_progress > 0.0:
		return
	_attack_buffer = 0.0
	var basic: Dictionary = kit["basic"]
	var steps: Array = basic["steps"]
	if _combo_timer <= 0.0:
		_combo_step = 0
	var step: Dictionary = steps[_combo_step]
	var target := aim_point()
	var aim := _flat_toward(target)
	_face(aim, 0.0, true)
	attack_cooldown = float(step["time"])
	_attack_lock = float(step["time"]) * 0.8
	_combo_timer = float(step["time"]) + float(basic["combo_window"])
	var action := "attack"
	if basic["type"] == "projectile":
		action = "shoot" if class_id == "ranger" else "cast"
	else:
		# Action RPG step-in lunge on melee swings for crisp impact feel.
		_walk = aim * (move_speed * 0.65)
	_rpc_action.rpc(action, _combo_step)
	_server_attack.rpc_id(1, _combo_step, global_position, aim, target)
	action_used.emit("attack")
	_combo_step = (_combo_step + 1) % steps.size()


func _try_dodge(move_direction: Vector3) -> bool:
	if dodge_charges <= 0 or _dodge_time > 0.0 or _air_dash_used:
		return false
	var dodge: Dictionary = kit["dodge"]
	var dir := move_direction if move_direction.length_squared() > 0.01 else _facing()
	dir.y = 0.0
	_dodge_dir = dir.normalized()
	_dodge_duration = float(dodge["time"])
	_dodge_time = _dodge_duration
	_dodge_style = str(dodge["style"])
	_dodge_trail_sent = false
	_dodge_landed = false
	_dodge_distance = float(dodge["distance"]) * _dodge_distance_mult * (0.88 if not is_on_floor() else 1.0)
	_air_dash_used = not is_on_floor() or _jump_active
	_invulnerable = minf(_dodge_duration * 0.83, 0.225)
	dodge_charges -= 1
	if dodge_recharge <= 0.0:
		dodge_recharge = dodge_cooldown_max
	dodge_cooldown = 0.0 if dodge_charges > 0 else dodge_recharge
	# Dodge-cancel: dodging immediately frees the player from attack recovery.
	_attack_lock = 0.0
	attack_cooldown = minf(attack_cooldown, 0.08)
	_face(_dodge_dir, 0.0, true)
	_combo_timer = 0.0
	interaction_progress = 0.0
	var action := "dodge_roll"
	if _dodge_style == "shield_dash":
		action = "dodge_dash"
	elif _dodge_style == "blink":
		action = "dodge_blink"
	if class_id in ["ranger", "arcanist"]:
		technique_window = 2.0
	_rpc_action.rpc(action, 0)
	get_tree().call_group("game_camera", "punch_zoom", 0.55)
	action_used.emit("dodge")
	return true


func _try_special() -> bool:
	if special_cooldown > 0.0 or _dodge_time > 0.0:
		return false
	# Powers (Caçador) shorten the recharge; read when used so it is always current.
	var director := _get_director()
	var faster: float = director.call("talent_stat", peer_id(), "special_cd_pct") if director != null else 0.0
	special_cooldown_max = _base_special_cooldown * (1.0 - faster)
	special_cooldown = special_cooldown_max
	var aim := _aim_direction()
	_face(aim, 0.0, true)
	_attack_lock = 0.45
	_rpc_action.rpc("special", 0)
	_server_special.rpc_id(1, global_position, aim)
	action_used.emit("special")
	return true


func _try_technique() -> void:
	var director := _get_director()
	if director == null or technique_cooldown > 0.0 or _dodge_time > 0.05:
		return
	if not director.get_node("Survival").call("status", peer_id())["technique"]:
		return
	if class_id in ["ranger", "arcanist"] and technique_window <= 0.0:
		return
	var target := aim_point()
	var aim := _flat_toward(target)
	_face(aim, 0.0, true)
	director.rpc_id(1, "request_technique", aim, target)


@rpc("any_peer", "call_local", "reliable")
func _technique_started(cooldown: float) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority():
		return
	technique_cooldown = cooldown
	technique_window = 0.0
	_attack_lock = 0.21
	_rpc_action.rpc("technique", 0)
	action_used.emit("technique")


@rpc("any_peer", "call_local", "reliable")
func _server_attack(step: int, origin: Vector3, aim: Vector3, target := Vector3.INF) -> void:
	if not multiplayer.is_server() or multiplayer.get_remote_sender_id() != get_multiplayer_authority() or downed:
		return
	if not origin.is_finite() or not aim.is_finite():
		return
	# The shot starts where the host sees the hero, not anywhere the client says.
	if origin.distance_to(global_position) > 3.0:
		origin = global_position
	var director := _get_director()
	if director != null:
		director.call("resolve_attack", self, step, origin, aim, target)


@rpc("any_peer", "call_local", "reliable")
func _server_special(origin: Vector3, aim: Vector3) -> void:
	if not multiplayer.is_server() or multiplayer.get_remote_sender_id() != get_multiplayer_authority() or downed:
		return
	var director := _get_director()
	if director != null:
		director.call("resolve_special", self, origin, aim)


## Animation and small local FX for an action, played on every peer.
@rpc("authority", "call_local", "reliable")
func _rpc_action(action: String, step: int) -> void:
	var duration := float(kit["dodge"]["time"]) if action.begins_with("dodge_") else -1.0
	if action == "jump" and avatar.modular_enabled and not avatar.pilot_enabled:
		duration = 0.17
	if action == "technique":
		var clip := "shoot" if class_id == "ranger" else "special"
		avatar.play_action(clip, 0, 0.32)
	else:
		avatar.play_action(action, step, duration)
	if multiplayer.is_server() and action.begins_with("dodge_"):
		var director := _get_director()
		if director != null:
			director.call("note_evade", self, action)
	var parent := get_parent()
	match action:
		"jump", "land":
			PixelFx.emit(parent, global_position + Vector3(0, 0.08, 0), "jump_dust" if action == "jump" else "land_dust")
		"dodge_roll", "dodge_dash":
			PixelFx.emit(parent, global_position + Vector3(0, 0.15, 0), "dodge")
			# Each class leaves its own trail (design section 5).
			var trail := {"guardian": "shield_dash", "ranger": "ranger_roll", "druid": "leaf_roll"}.get(class_id, "dash_trail") as String
			PixelFx.emit(parent, global_position + Vector3(0, 0.25, 0), trail, -_facing())
		"dodge_blink":
			PixelFx.emit(parent, global_position + Vector3(0, 0.35, 0), "blink")
			avatar.flash(Color(0.6, 0.88, 1.0), 0.75)
		"build":
			PixelFx.emit(parent, global_position + _facing() * 0.6 + Vector3(0, 0.65, 0), "build", _facing())
		"special":
			if class_id == "guardian":
				PixelFx.emit(parent, global_position + Vector3(0, 0.25, 0), "brado")
				if is_multiplayer_authority():
					get_tree().call_group("game_camera", "shake", 0.55)
			elif class_id == "arcanist":
				PixelFx.emit(parent, global_position + Vector3(0, 0.25, 0), "frost_nova")
				if is_multiplayer_authority():
					get_tree().call_group("game_camera", "shake", 0.35)
			elif class_id == "druid":
				PixelFx.emit(parent, global_position + Vector3(0, 0.25, 0), "grove")
				PixelFx.emit(parent, global_position + Vector3(0, 0.1, 0), "roots")
			else:
				PixelFx.emit(parent, global_position + _facing() * 0.5 + Vector3(0, 0.6, 0), "ranger_mark", _facing())


@rpc("authority", "call_local", "unreliable")
func _rpc_dodge_pulse(style: String, dir: Vector3) -> void:
	var parent := get_parent()
	if style == "blink":
		PixelFx.emit(parent, global_position + Vector3(0, 0.35, 0), "blink")
		avatar.flash(Color(0.55, 0.9, 1.0), 0.55)
	else:
		PixelFx.emit(parent, global_position + Vector3(0, 0.18, 0), "dash_trail", -dir)


# --- Damage, healing and buffs ---------------------------------------------------------

## Server: forwards an enemy hit to the owner, who decides about i-frames.
func deal_damage_from_server(amount: float, from: Vector3, poison := 0.0) -> void:
	_receive_hit.rpc_id(get_multiplayer_authority(), amount, from, poison)


func poison_from_server(amount: float) -> void:
	_receive_poison.rpc_id(get_multiplayer_authority(), amount)


func heal_from_server(amount: float) -> void:
	_receive_heal.rpc_id(get_multiplayer_authority(), amount)


func buff_from_server(buff: String, seconds: float) -> void:
	_receive_buff.rpc_id(get_multiplayer_authority(), buff, seconds)


@rpc("any_peer", "call_local", "reliable")
func _receive_hit(amount: float, from: Vector3, poison := 0.0) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority() or downed:
		return
	if _invulnerable > 0.0:
		_rpc_feedback.rpc("dodged", 0.0)
		return
	if _guard > 0.0:
		amount *= 0.5
		_rpc_feedback.rpc("blocked", 0.0)
	amount *= _damage_taken_mult * (1.0 - Talents.BEAR_TAKEN if _bear > 0.0 else 1.0)
	health = maxf(0.0, health - amount)
	var away := global_position - from
	away.y = 0.0
	if away.length_squared() > 0.001:
		_knock = away.normalized() * 6.0
	_rpc_feedback.rpc("hurt", amount)
	if health <= 0.0:
		_go_down()
	elif poison > 0.0:
		var director := _get_director()
		if director != null:
			director.rpc_id(1, "report_poison", poison)


## Venom ticks hurt but never down: they stop at 1 health.
@rpc("any_peer", "call_local", "reliable")
func _receive_poison(amount: float) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority() or downed:
		return
	amount = minf(maxf(health - 1.0, 0.0), amount)
	health -= amount
	if amount > 0.0:
		_rpc_feedback.rpc("poison", amount)


@rpc("any_peer", "call_local", "reliable")
func _receive_heal(amount: float) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority() or downed:
		return
	var before := health
	health = minf(max_health, health + amount)
	if health - before >= 1.0:
		_rpc_feedback.rpc("heal", health - before)


@rpc("any_peer", "call_local", "reliable")
func _receive_starvation() -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority() or downed:
		return
	var amount := minf(maxf(health - 1.0, 0.0), 3.0)
	health -= amount
	if amount > 0.0:
		_rpc_feedback.rpc("hungry", amount)


@rpc("any_peer", "call_local", "reliable")
func _receive_buff(buff: String, seconds: float) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority():
		return
	if buff == "guard":
		_guard = maxf(_guard, seconds)
	elif buff == "bear":
		_bear = maxf(_bear, seconds)
		_rpc_feedback.rpc("bear", seconds)


@rpc("authority", "call_local", "unreliable")
func _rpc_feedback(kind: String, amount: float) -> void:
	var at := global_position + Vector3(0, 2.0, 0)
	match kind:
		"blocked":
			PixelFx.emit(get_parent(), global_position + _facing() * 0.45 + Vector3(0, 1.0, 0), "block", _facing())
			avatar.hit_stop(0.06)
			avatar.play_action("block", 0, 0.3)
		"hurt":
			avatar.flash()
			avatar.play_action("hit")
			PixelFx.emit(get_parent(), global_position + Vector3(0, 0.95, 0), "hurt")
			if is_multiplayer_authority():
				get_tree().call_group("game_camera", "shake", 0.25)
			Fx.floating_text(get_parent(), at, "-%d" % int(round(amount)), Fx.COLORS["hurt"], 42)
		"heal":
			avatar.flash(Color(0.4, 1.0, 0.45), 0.7)
			PixelFx.emit(get_parent(), global_position + Vector3(0, 0.4, 0), "grove")
			Fx.floating_text(get_parent(), at, "+%d" % int(round(amount)), Fx.COLORS["heal"], 36)
		"hungry":
			Fx.floating_text(get_parent(), at, "Fome / Hunger", Color("#ecab6a"), 32)
		"poison":
			avatar.flash(Color(0.55, 1.0, 0.3), 0.5)
			Fx.floating_text(get_parent(), at, "-%d" % int(round(amount)), Color("#9be05a"), 30)
		"dodged":
			PixelFx.emit(get_parent(), global_position + Vector3(0, 0.9, 0), "perfect_dodge")
			avatar.flash(Color(0.55, 0.95, 1.0), 0.75)
			avatar.hit_stop(0.04)
			Fx.floating_text(get_parent(), at, "Esquiva!", Color(0.7, 0.95, 1.0), 36)
		"down":
			Fx.floating_text(get_parent(), at, "Caído! / Down!", Fx.COLORS["hurt"], 40)
		"revived":
			Fx.ring(get_parent(), global_position, 1.8, Color(0.6, 1.0, 0.6, 0.9))
		"bear":
			# Bear form reads at a glance: a bigger, heavier silhouette.
			PixelFx.emit(get_parent(), global_position + Vector3(0, 0.6, 0), "bear")
			var grow := create_tween()
			grow.tween_property(avatar, "scale", Vector3.ONE * 1.22, 0.25).set_trans(Tween.TRANS_BACK)
			grow.tween_interval(maxf(amount - 0.5, 0.1))
			grow.tween_property(avatar, "scale", Vector3.ONE, 0.25)


func _go_down() -> void:
	downed = true
	_dodge_time = 0.0
	_jump_active = false
	down_timer = DOWN_TIME
	interaction_progress = 0.0
	_rpc_feedback.rpc("down", 0.0)


## Hammer swing seen by everyone when this player places a structure.
func play_build_swing() -> void:
	_rpc_action.rpc("build", 0)


func _respawn_at_hearth() -> void:
	downed = false
	health = max_health * 0.5
	# Back at the nearest tent the group pitched, else beside the hearth.
	var director := _get_director()
	var home: Vector3 = director.call("respawn_point", global_position) if director != null else GameData.HEARTH_POS
	var offset := Vector3(cos(peer_id() * 1.7), 0, sin(peer_id() * 1.7)) * (0.7 if home != GameData.HEARTH_POS else 1.8)
	global_position = home + offset + Vector3(0, 0.1, 0)
	velocity = Vector3.ZERO
	camera_ground_height = global_position.y
	_air_dash_used = false
	airborne = false
	reset_physics_interpolation()
	_rpc_feedback.rpc("revived", 0.0)


## Any ally may call this after holding Interact next to a downed player.
@rpc("any_peer", "call_local", "reliable")
func revive() -> void:
	if not is_multiplayer_authority() or not downed:
		return
	downed = false
	health = max_health * 0.45
	_rpc_feedback.rpc("revived", 0.0)


## Crafted armor raises max health; the host owns the gear list, each player
## applies it to its own (synced) health.
func _apply_gear() -> void:
	var director := _get_director()
	if director == null:
		return
	_refresh_powers(director)
	var bonus: float = director.call("gear_stat", self, "health_bonus", 0.0)
	if is_equal_approx(bonus, _gear_health):
		return
	_gear_health = bonus
	max_health = _base_max_health + bonus
	health = clampf(health, 0.0, max_health)


func _hearth_regen(delta: float) -> void:
	_regen_timer -= delta
	if _regen_timer > 0.0:
		return
	_regen_timer = 0.5
	if health >= max_health:
		return
	var director := _get_director()
	if director == null or not director.call("is_running"):
		return
	var needs: Dictionary = director.get_node("Survival").call("status", peer_id())
	if float(needs["hunger"]) < GameData.HUNGER_LOW:
		return
	var rate: float = director.call("shelter_healing", global_position)
	health = minf(max_health, health + rate)


# --- Interaction ---------------------------------------------------------------------

func _update_interaction(delta: float, holding: bool) -> void:
	if not holding:
		_door_interacted = false
	if downed:
		_interact_target = null
		interaction = {}
		interaction_progress = 0.0
		return
	# While the button is held, stay on the same target so a blueprint that
	# just became affordable does not steal the swing.
	if holding and _interact_target != null and is_instance_valid(_interact_target):
		if interaction.get("kind", "") == "wild_harvest" and _interact_target.has_method("interaction_info_for"):
			var key := str(interaction.get("key", ""))
			var hmap: Dictionary = _interact_target.get("_harvestables")
			var entry: Dictionary = hmap.get(key, {})
			var still_w: Dictionary = _interact_target.call("interaction_info_for", entry)
			var near_w := not still_w.is_empty() and global_position.distance_to(still_w["pos"] as Vector3) <= float(still_w["radius"]) + 0.3
			if near_w:
				interaction = still_w
				_run_interaction(delta)
				return
		elif _interact_target.has_method("interaction_info"):
			var still: Dictionary = _interact_target.call("interaction_info", self)
			var near := float(_interact_target.call("distance_to", global_position)) <= float(_interact_target.call("interaction_radius")) + 0.3
			if near and not still.is_empty() and still["kind"] == interaction.get("kind", ""):
				interaction = still
				_run_interaction(delta)
				return
	_interact_target = null
	interaction = {}
	var best_priority := -1
	var best_dist := INF
	var candidates := get_tree().get_nodes_in_group("interactable")
	var director := _get_director()
	if director != null:
		candidates.append_array(director.call("nearby_resources", global_position))
	for node: Node in candidates:
		var dist := float(node.call("distance_to", global_position))
		if dist > float(node.call("interaction_radius")):
			continue
		var info: Dictionary = node.call("interaction_info", self)
		if info.is_empty():
			continue
		# Something you can do right now beats a blueprint you cannot afford.
		var priority := int(info["priority"]) if info.get("ok", true) else -1
		if priority > best_priority or (priority == best_priority and dist < best_dist):
			best_priority = priority
			best_dist = dist
			_interact_target = node
			interaction = info
	# All batched wild trees, logs, boulders and stones are also harvestable.
	var wilds := get_tree().get_first_node_in_group("wilds")
	if wilds != null and wilds.has_method("nearest_harvestable"):
		var wild_entry: Dictionary = wilds.call("nearest_harvestable", global_position)
		if not wild_entry.is_empty():
			var winfo: Dictionary = wilds.call("interaction_info_for", wild_entry)
			if not winfo.is_empty():
				var wdist := global_position.distance_to(winfo["pos"] as Vector3)
				var wprio := int(winfo["priority"])
				if wprio > best_priority or (wprio == best_priority and wdist < best_dist):
					best_priority = wprio
					best_dist = wdist
					_interact_target = wilds
					interaction = winfo
	# Downed allies come first.
	for player: Node in get_tree().get_nodes_in_group("players"):
		if player == self or not player.get("downed"):
			continue
		if (player as Node3D).global_position.distance_to(global_position) <= 1.8:
			_interact_target = player
			interaction = {"kind": "revive", "priority": 9, "hold": REVIVE_TIME, "text": "Reerguer %s / Revive" % player.get("display_name"), "ok": true}
			break

	if _interact_target == null or not holding or not interaction.get("ok", true):
		interaction_progress = 0.0
		_harvest_timer = 0.0
		return
	_run_interaction(delta)


func _run_interaction(delta: float) -> void:
	if not interaction.get("ok", true):
		interaction_progress = 0.0
		return
	var kind: String = interaction["kind"]
	if kind == "door" and _door_interacted:
		return
	interaction_hold = float(interaction["hold"])
	var target_pos: Vector3 = interaction["pos"] if kind == "wild_harvest" and interaction.has("pos") else (_interact_target as Node3D).global_position
	var to_target := target_pos - global_position
	to_target.y = 0.0
	if to_target.length() > 0.1:
		_face(to_target.normalized(), delta)
	match kind:
		"harvest":
			_harvest_timer -= delta
			interaction_progress = 1.0 - clampf(_harvest_timer / interaction_hold, 0.0, 1.0)
			if _harvest_timer <= 0.0:
				_harvest_timer = interaction_hold
				var resource: String = _interact_target.get("resource")
				if resource == "wood":
					_rpc_action.rpc("chop", 0)
				elif resource not in ["fiber", "fruit"]:
					var director := _get_director()
					var tier: int = director.call("pick_visual_tier", peer_id()) if director != null else 0
					_rpc_action.rpc("mine", tier)
				_interact_target.rpc_id(1, "request_harvest")
		"wild_harvest":
			_harvest_timer -= delta
			interaction_progress = 1.0 - clampf(_harvest_timer / interaction_hold, 0.0, 1.0)
			if _harvest_timer <= 0.0:
				_harvest_timer = interaction_hold
				var wres := str(interaction.get("resource", "wood"))
				if wres == "wood":
					_rpc_action.rpc("chop", 0)
				else:
					var director := _get_director()
					var tier: int = director.call("pick_visual_tier", peer_id()) if director != null else 0
					_rpc_action.rpc("mine", tier)
				_interact_target.rpc_id(1, "request_wild_harvest", str(interaction.get("key", "")))
		"craft":
			interaction_progress += delta
			if interaction_progress >= interaction_hold:
				interaction_progress = 0.0
				get_tree().call_group("craft_menu", "open_for", self, str(interaction.get("station", "")))
		"fish":
			interaction_progress += delta
			if interaction_progress >= interaction_hold:
				interaction_progress = 0.0
				_interact_target.call("start_fishing", self)
		"waystone":
			interaction_progress += delta
			if interaction_progress >= interaction_hold:
				interaction_progress = 0.0
				_interact_target.rpc_id(1, "request_use")
		"repair":
			_harvest_timer -= delta * float(GameData.class_perks(class_id).get("repair_speed", 1.0))
			interaction_progress = 1.0 - clampf(_harvest_timer / interaction_hold, 0.0, 1.0)
			if _harvest_timer <= 0.0:
				_harvest_timer = interaction_hold
				_rpc_action.rpc("build", 0)
				_interact_target.rpc_id(1, "request", "repair")
		_:
			var speed := float(perks.get("build_speed", 1.0)) * float(GameData.class_perks(class_id).get("build_speed", 1.0)) if kind == "build" else 1.0
			if interaction_progress <= 0.0:
				_rpc_action.rpc("revive" if kind == "revive" else "build", 0)
			interaction_progress += delta * speed
			if avatar.get_action().is_empty():
				avatar.play_action("revive" if kind == "revive" else "build")
			if interaction_progress >= interaction_hold:
				interaction_progress = 0.0
				match kind:
					"revive":
						_interact_target.rpc_id((_interact_target as Node).get_multiplayer_authority(), "revive")
					"build":
						_interact_target.rpc_id(1, "request", "build")
						_rpc_action.rpc("cheer", 0)
					"call_night":
						_interact_target.rpc_id(1, "request", "call_night")
					"door":
						_door_interacted = true
						_interact_target.rpc_id(1, "request", "door")


# --- Movement helpers -------------------------------------------------------------

## Resolves WASD / stick movement. In top-down mouse mode (not building), W
## walks straight toward where the mouse reticle points (S retreats, A/D strafe);
## in over-the-shoulder, build mode, or gamepad play it moves camera-relative.
func _get_move_direction(input_vector: Vector2) -> Vector3:
	if input_vector.is_zero_approx():
		return Vector3.ZERO
	if not _is_action_camera() and not building and (mouse_look or _topdown_aiming()) and _pad_aim_offset() == Vector3.ZERO:
		var cur := _cursor_direction(0.55)
		if cur != Vector3.ZERO:
			_mouse_move_forward = cur
		if _mouse_move_forward != Vector3.ZERO:
			var forward := _mouse_move_forward
			var right := forward.cross(Vector3.UP).normalized()
			var dir := right * input_vector.x - forward * input_vector.y
			return dir.normalized() if dir.length_squared() > 1.0 else dir
	return _get_camera_relative_direction(input_vector)


func _get_camera_relative_direction(input_vector: Vector2) -> Vector3:
	if input_vector.is_zero_approx():
		return Vector3.ZERO

	var camera := get_viewport().get_camera_3d()
	if camera == null:
		var fallback := Vector3(input_vector.x, 0.0, input_vector.y)
		return fallback.normalized() if fallback.length_squared() > 1.0 else fallback

	var cam_basis := camera.global_transform.basis
	var forward := -cam_basis.z
	forward.y = 0.0
	var right := cam_basis.x
	right.y = 0.0

	if forward.is_zero_approx() or right.is_zero_approx():
		var fallback := Vector3(input_vector.x, 0.0, input_vector.y)
		return fallback.normalized() if fallback.length_squared() > 1.0 else fallback

	forward = forward.normalized()
	right = right.normalized()

	var direction := right * input_vector.x - forward * input_vector.y
	if direction.length_squared() > 1.0:
		direction = direction.normalized()
	return direction


func _build_ground_ring() -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.46
	torus.outer_radius = 0.56
	torus.rings = 24
	torus.ring_segments = 4
	_ring_mat = LowPoly.unshaded(SLOT_COLORS[player_slot])
	_ring_mat.albedo_color.a = 0.72
	_ground_ring = MeshInstance3D.new()
	_ground_ring.name = "GroundRing"
	_ground_ring.mesh = torus
	_ground_ring.material_override = _ring_mat
	_ground_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ground_ring.position = Vector3(0.0, 0.04, 0.0)
	_ground_ring.scale = Vector3(1.0, 0.06, 1.0)
	add_child(_ground_ring)


func _apply_visual_identity() -> void:
	if not is_node_ready():
		return

	name_label.text = "J%d · %s" % [player_slot + 1, display_name]
	name_label.modulate = SLOT_COLORS[player_slot].lightened(0.55)
	avatar.set_party_color(SLOT_COLORS[player_slot].lerp(Color("#ba9a69"), 0.38))
	if _ring_mat != null:
		var ring_col := SLOT_COLORS[player_slot].lightened(0.15)
		ring_col.a = 0.72
		_ring_mat.albedo_color = ring_col


func _is_ui_text_focused() -> bool:
	var focus_owner := get_viewport().gui_get_focus_owner()
	return focus_owner is LineEdit or focus_owner is TextEdit


## Powers that act on this player's own movement and defense (talents.gd).
## Read twice a second from the synced progress, so they follow respecs too.
func _refresh_powers(director: Node) -> void:
	_powers_timer -= get_physics_process_delta_time()
	if _powers_timer > 0.0:
		return
	_powers_timer = 0.5
	var me := peer_id()
	var speed_aura := 0.0
	for other: Node in get_tree().get_nodes_in_group("players"):
		if (other as Node3D).global_position.distance_to(global_position) <= Talents.AURA_RADIUS:
			speed_aura = maxf(speed_aura, float(director.call("talent_stat", int(other.call("peer_id")), "ally_speed_pct")))
	move_speed = _base_speed * (1.0 + float(director.call("talent_stat", me, "speed_pct")) + speed_aura)
	_dodge_distance_mult = 1.0 + float(director.call("talent_stat", me, "dodge_distance_pct"))
	dodge_cooldown_max = _base_dodge_recharge * (1.0 - minf(float(director.call("talent_stat", me, "dodge_cd_pct")), 0.6))
	var charges := _base_dodge_charges + int(director.call("talent_stat", me, "dodge_charges"))
	if charges != dodge_charges_max:
		dodge_charges = clampi(dodge_charges + charges - dodge_charges_max, 0, charges)
		dodge_charges_max = charges
	_damage_taken_mult = 1.0 - minf(float(director.call("talent_stat", me, "damage_taken_pct")), 0.6)
	if float(director.call("buff_left", me, "defense")) > 0.0:
		_damage_taken_mult *= GameData.DEFENSE_TAKEN

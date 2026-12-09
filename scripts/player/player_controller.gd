extends CharacterBody3D
class_name PlayerController
## Local input, movement, combat and interaction for one adventurer. The owning
## peer simulates it; health and the downed state replicate to everyone. The
## server resolves hits through the GameDirector.

const Avatar = preload("res://scripts/player/character_avatar.gd")
const GameData = preload("res://scripts/game/game_data.gd")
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

signal action_used(kind: String)

@export_category("Movement / Movimento")
@export_range(1.0, 12.0, 0.1) var move_speed: float = 5.0
@export_range(1.0, 40.0, 0.5) var acceleration: float = 22.0
@export_range(1.0, 30.0, 0.5) var turn_speed: float = 14.0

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

var character_profile: Dictionary = {}
var class_id := "guardian"
var race_id := "human"
var kit: Dictionary = {}
var perks: Dictionary = {}

# Cooldowns and timers read by the HUD (owner only).
var attack_cooldown := 0.0
var dodge_cooldown := 0.0
var dodge_cooldown_max := 1.0
var special_cooldown := 0.0
var special_cooldown_max := 10.0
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

var _gravity: float = 9.8
var _combo_step := 0
var _combo_timer := 0.0
var _attack_lock := 0.0
var _dodge_time := 0.0
var _dodge_duration := 0.26
var _dodge_style := "roll"
var _dodge_trail_sent := false
var _dodge_dir := Vector3.ZERO
var _dodge_speed := 0.0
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
var _bar: ShaderMaterial
var _ground_ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _last_health := -1.0
var _visual_armor := -1
var _director: Node


func _enter_tree() -> void:
	if name.is_valid_int():
		set_multiplayer_authority(name.to_int())


func _ready() -> void:
	add_to_group("players")
	collision_layer = 2
	collision_mask = 1
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	avatar.set_profile(character_profile)
	var normalized: Dictionary = avatar.profile
	class_id = normalized.get("class", "guardian")
	race_id = normalized.get("race", "human")
	kit = GameData.class_kit(class_id)
	perks = GameData.race_perks(race_id)
	move_speed = float(kit["speed"]) * float(perks.get("speed_mult", 1.0))
	max_health = float(kit["max_health"]) + float(perks.get("health_bonus", 0.0))
	_base_max_health = max_health
	health = max_health
	dodge_cooldown_max = float(kit["dodge"]["cooldown"])
	special_cooldown_max = float(kit["special"]["cooldown"]) * float(perks.get("special_cooldown", 1.0))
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
	avatar.ground_speed = ground
	avatar.set_downed(downed)
	_bar.set_shader_parameter("ratio", clampf(health / maxf(max_health, 1.0), 0.0, 1.0))
	if _last_health >= 0.0 and health < _last_health - 0.5 and not is_multiplayer_authority():
		avatar.flash()
	_last_health = health
	name_label.modulate.a = 0.55 if downed else 1.0
	if is_multiplayer_authority():
		_apply_gear()
	if is_multiplayer_authority() and not downed and not _is_ui_text_focused():
		if Input.is_action_just_pressed("dodge") and not building:
			_dodge_buffer = INPUT_BUFFER_TIME
		if Input.is_action_just_pressed("special") and not building:
			_special_buffer = INPUT_BUFFER_TIME


func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority():
		return
	_tick_timers(delta)

	var input_vector := Vector2.ZERO
	var typing := _is_ui_text_focused()
	if not typing and not downed:
		input_vector = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var move_direction := _get_camera_relative_direction(input_vector)

	if downed:
		down_timer -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		_walk = Vector3.ZERO
		if down_timer <= 0.0:
			_respawn_at_hearth()
	elif _dodge_time > 0.0:
		var progress := 1.0 - clampf(_dodge_time / maxf(_dodge_duration, 0.01), 0.0, 1.0)
		# Snappy burst out of the gate that eases smoothly into run momentum (no jerky dead-stop).
		var curve_mult := lerpf(1.62, 0.42, progress * progress)
		if _dodge_style == "blink":
			curve_mult = 2.1 if progress < 0.48 else 0.25
		var speed_now := _dodge_speed * curve_mult
		velocity.x = _dodge_dir.x * speed_now
		velocity.z = _dodge_dir.z * speed_now
		if not _dodge_trail_sent and progress >= 0.45:
			_dodge_trail_sent = true
			_rpc_dodge_pulse.rpc(_dodge_style, _dodge_dir)
		if _dodge_time - delta <= 0.0:
			# Carry residual momentum smoothly into walking/running.
			var exit_dir := move_direction if move_direction.length_squared() > 0.01 else _dodge_dir
			_walk = exit_dir.normalized() * move_speed * (0.88 if move_direction.length_squared() > 0.01 else 0.42)
		else:
			_walk = _dodge_dir * minf(speed_now, move_speed)
	else:
		var speed := move_speed * (0.35 if _attack_lock > 0.0 else 1.0)
		if interaction_progress > 0.0:
			speed *= 0.0
		_walk.x = move_toward(_walk.x, move_direction.x * speed, acceleration * delta)
		_walk.z = move_toward(_walk.z, move_direction.z * speed, acceleration * delta)
		velocity.x = _walk.x + _knock.x
		velocity.z = _walk.z + _knock.z
		if move_direction.length_squared() > 0.001 and _attack_lock <= 0.0:
			_face(move_direction, delta)

	if is_on_floor():
		if velocity.y < 0.0:
			velocity.y = 0.0
	else:
		velocity.y -= _gravity * delta

	move_and_slide()

	if typing or downed or building:
		_dodge_buffer = 0.0
		_special_buffer = 0.0
		_update_interaction(delta, false)
		return
	if _dodge_buffer > 0.0 or Input.is_action_just_pressed("dodge"):
		if _try_dodge(move_direction):
			_dodge_buffer = 0.0
	elif Input.is_action_pressed("attack"):
		_try_attack()
	if _special_buffer > 0.0 or Input.is_action_just_pressed("special"):
		if _try_special():
			_special_buffer = 0.0
	_update_interaction(delta, Input.is_action_pressed("interact"))
	_hearth_regen(delta)


func _tick_timers(delta: float) -> void:
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	dodge_cooldown = maxf(0.0, dodge_cooldown - delta)
	special_cooldown = maxf(0.0, special_cooldown - delta)
	_dodge_buffer = maxf(0.0, _dodge_buffer - delta)
	_special_buffer = maxf(0.0, _special_buffer - delta)
	_combo_timer = maxf(0.0, _combo_timer - delta)
	_attack_lock = maxf(0.0, _attack_lock - delta)
	_dodge_time = maxf(0.0, _dodge_time - delta)
	_invulnerable = maxf(0.0, _invulnerable - delta)
	_guard = maxf(0.0, _guard - delta)
	_knock = _knock.move_toward(Vector3.ZERO, delta * 18.0)


func _face(direction: Vector3, delta: float, instant := false) -> void:
	var target_yaw := atan2(-direction.x, -direction.z)
	visual_root.rotation.y = target_yaw if instant else lerp_angle(visual_root.rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))


func _facing() -> Vector3:
	return -visual_root.global_basis.z.normalized()


## Mouse aims at the cursor on the ground; keyboard/gamepad use the facing.
func _aim_direction() -> Vector3:
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			var mouse := get_viewport().get_mouse_position()
			var from := camera.project_ray_origin(mouse)
			var dir := camera.project_ray_normal(mouse)
			if absf(dir.y) > 0.001:
				var t := -from.y / dir.y
				var point := from + dir * t
				var flat := point - global_position
				flat.y = 0.0
				if flat.length() > 0.2:
					return flat.normalized()
	var input_vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var moving := _get_camera_relative_direction(input_vector)
	if moving.length_squared() > 0.01:
		return moving.normalized()
	return _facing()


# --- Combat ---------------------------------------------------------------------

func _try_attack() -> void:
	if attack_cooldown > 0.0 or _dodge_time > 0.0 or interaction_progress > 0.0:
		return
	var basic: Dictionary = kit["basic"]
	var steps: Array = basic["steps"]
	if _combo_timer <= 0.0:
		_combo_step = 0
	var step: Dictionary = steps[_combo_step]
	var aim := _aim_direction()
	_face(aim, 0.0, true)
	attack_cooldown = float(step["time"])
	_attack_lock = float(step["time"]) * 0.8
	_combo_timer = float(step["time"]) + float(basic["combo_window"])
	var action := "attack"
	if basic["type"] == "projectile":
		action = "shoot" if class_id == "ranger" else "cast"
	_rpc_action.rpc(action, _combo_step)
	_server_attack.rpc_id(1, _combo_step, global_position, aim)
	action_used.emit("attack")
	_combo_step = (_combo_step + 1) % steps.size()


func _try_dodge(move_direction: Vector3) -> bool:
	if dodge_cooldown > 0.0 or _dodge_time > 0.0:
		return false
	var dodge: Dictionary = kit["dodge"]
	var dir := move_direction if move_direction.length_squared() > 0.01 else _facing()
	dir.y = 0.0
	_dodge_dir = dir.normalized()
	_dodge_duration = float(dodge["time"])
	_dodge_time = _dodge_duration
	_dodge_style = str(dodge["style"])
	_dodge_trail_sent = false
	# Divided by 1.22 (integral of ease-out curve 1.62 - 1.2*p^2) so total travel matches dodge.distance.
	_dodge_speed = (float(dodge["distance"]) / _dodge_duration) / 1.22
	_invulnerable = _dodge_duration + 0.14
	dodge_cooldown = dodge_cooldown_max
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
	_rpc_action.rpc(action, 0)
	action_used.emit("dodge")
	return true


func _try_special() -> bool:
	if special_cooldown > 0.0 or _dodge_time > 0.0:
		return false
	special_cooldown = special_cooldown_max
	var aim := _aim_direction()
	_face(aim, 0.0, true)
	_attack_lock = 0.45
	_rpc_action.rpc("special", 0)
	_server_special.rpc_id(1, global_position, aim)
	action_used.emit("special")
	return true


@rpc("any_peer", "call_local", "reliable")
func _server_attack(step: int, origin: Vector3, aim: Vector3) -> void:
	if not multiplayer.is_server() or multiplayer.get_remote_sender_id() != get_multiplayer_authority() or downed:
		return
	var director := _get_director()
	if director != null:
		director.call("resolve_attack", self, step, origin, aim)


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
	avatar.play_action(action, step)
	var parent := get_parent()
	match action:
		"dodge_roll", "dodge_dash":
			PixelFx.emit(parent, global_position + Vector3(0, 0.15, 0), "dodge")
			PixelFx.emit(parent, global_position + Vector3(0, 0.25, 0), "dash_trail", -_facing())
		"dodge_blink":
			PixelFx.emit(parent, global_position + Vector3(0, 0.35, 0), "blink")
			avatar.flash(Color(0.68, 0.52, 1.0), 0.75)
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
			else:
				Fx.burst(parent, global_position + Vector3(0, 1.0, 0), SLOT_COLORS[player_slot].lightened(0.3), 14, 3.0, 0.08, 0.0)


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
func deal_damage_from_server(amount: float, from: Vector3) -> void:
	_receive_hit.rpc_id(get_multiplayer_authority(), amount, from)


func heal_from_server(amount: float) -> void:
	_receive_heal.rpc_id(get_multiplayer_authority(), amount)


func buff_from_server(buff: String, seconds: float) -> void:
	_receive_buff.rpc_id(get_multiplayer_authority(), buff, seconds)


@rpc("any_peer", "call_local", "reliable")
func _receive_hit(amount: float, from: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority() or downed:
		return
	if _invulnerable > 0.0:
		_rpc_feedback.rpc("dodged", 0.0)
		return
	if _guard > 0.0:
		amount *= 0.5
		_rpc_feedback.rpc("blocked", 0.0)
	health = maxf(0.0, health - amount)
	var away := global_position - from
	away.y = 0.0
	if away.length_squared() > 0.001:
		_knock = away.normalized() * 6.0
	_rpc_feedback.rpc("hurt", amount)
	if health <= 0.0:
		_go_down()


@rpc("any_peer", "call_local", "reliable")
func _receive_heal(amount: float) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority() or downed:
		return
	var before := health
	health = minf(max_health, health + amount)
	if health - before >= 1.0:
		_rpc_feedback.rpc("heal", health - before)


@rpc("any_peer", "call_local", "reliable")
func _receive_buff(buff: String, seconds: float) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority():
		return
	if buff == "guard":
		_guard = seconds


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
		"dodged":
			PixelFx.emit(get_parent(), global_position + Vector3(0, 0.9, 0), "perfect_dodge")
			avatar.flash(Color(0.55, 0.95, 1.0), 0.75)
			avatar.hit_stop(0.04)
			Fx.floating_text(get_parent(), at, "Esquiva!", Color(0.7, 0.95, 1.0), 36)
		"down":
			Fx.floating_text(get_parent(), at, "Caído! / Down!", Fx.COLORS["hurt"], 40)
		"revived":
			Fx.ring(get_parent(), global_position, 1.8, Color(0.6, 1.0, 0.6, 0.9))


func _go_down() -> void:
	downed = true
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
	var bonus: float = director.call("gear_stat", self, "health_bonus", 0.0)
	if is_equal_approx(bonus, _gear_health):
		return
	var gained := bonus - _gear_health
	_gear_health = bonus
	max_health = _base_max_health + bonus
	health = clampf(health + maxf(gained, 0.0), 0.0, max_health)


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
	if holding and _interact_target != null and is_instance_valid(_interact_target) and _interact_target.has_method("interaction_info"):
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
	for node: Node in get_tree().get_nodes_in_group("interactable"):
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
	var to_target := (_interact_target as Node3D).global_position - global_position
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
				elif resource != "fiber":
					var director := _get_director()
					var tier: int = director.call("pick_visual_tier", peer_id()) if director != null else 0
					_rpc_action.rpc("mine", tier)
				_interact_target.rpc_id(1, "request_harvest")
		"craft":
			interaction_progress += delta
			if interaction_progress >= interaction_hold:
				interaction_progress = 0.0
				get_tree().call_group("craft_menu", "open_for", self)
		"repair":
			_harvest_timer -= delta
			interaction_progress = 1.0 - clampf(_harvest_timer / interaction_hold, 0.0, 1.0)
			if _harvest_timer <= 0.0:
				_harvest_timer = interaction_hold
				_rpc_action.rpc("build", 0)
				_interact_target.rpc_id(1, "request", "repair")
		_:
			var speed := float(perks.get("build_speed", 1.0)) if kind == "build" else 1.0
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

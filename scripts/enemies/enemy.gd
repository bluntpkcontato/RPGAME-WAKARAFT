extends CharacterBody3D
## Night creature. The server runs the AI and the hits; every peer animates the
## replicated position/state and draws the ground warnings it receives.

const GameData = preload("res://scripts/game/game_data.gd")
const Models = preload("res://scripts/enemies/enemy_models.gd")
const Telegraph = preload("res://scripts/combat/telegraph.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const SpriteVisual = preload("res://scripts/enemies/sprite_enemy_visual.gd")

@export var kind := "wolf"
var roam_origin := Vector3.ZERO
var raid_target := ""
var encounter := ""
const WAYSTONE_LEASH := 14.5
# Replicated by the MultiplayerSynchronizer.
@export var health := 1.0
@export var max_health := 1.0
@export var state := "chase"

var data: Dictionary
var radius := 0.5

var _model: Dictionary
var _model_root: Node3D
var _sprite_visual: Node3D
var _bar: ShaderMaterial
var _walk_phase := 0.0
var _last_position := Vector3.ZERO
var _speed_visual := 0.0
var _last_health := -1.0
var _flash := 0.0
var _bar_timer := 0.0
var _visual_attack_shape := ""

# Server-only AI state.
var _director: Node
var _target_pos := Vector3.ZERO
var _target_player: Node3D
var _target_structure := ""
var _retarget := 0.0
## A player who vanished (Assassin smoke) is ignored for a moment.
var _ignore_player: Node3D = null
var _ignore_time := 0.0
var _state_time := 0.0
var _attack_index := 0
var _attack: Dictionary
var _attack_origin := Vector3.ZERO
var _attack_yaw := 0.0
var _attack_cd := 0.35
var _slow := 0.0
var _rooted := 0.0
var _taunt_player: Node3D
var _taunt_time := 0.0
var _knock := Vector3.ZERO
var _blocked_structure := ""
var _blocked_time := 0.0
var _lunge_hits: Dictionary = {}
## Length of the current projectile line (soul bolt, acid spit) after trees,
## rocks and walls cut it short; -1 when the attack is not a projectile.
var _line_length := -1.0
const PROJECTILE_FX := ["soul_bolt", "acid_spit"]
var _backing := false
# Tactical AI memory: aggro persistence when hit from afar, obstacle steering, flanking.
var _provoked_player: Node3D = null
var _provoked_time := 0.0
var _flank_sign := 1.0
var _avoid_sign := 0.0
var _avoid_timer := 0.0
var _stuck_timer := 0.0
var _last_progress_pos := Vector3.ZERO
var _strafe_timer := 0.0


func _ready() -> void:
	data = GameData.ENEMIES.get(kind, GameData.ENEMIES["wolf"])
	radius = float(data["radius"])
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = 1
	var shape := CapsuleShape3D.new()
	shape.radius = radius * 0.8
	shape.height = maxf(radius * 2.2, 1.0)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = shape.height * 0.5
	add_child(collider)

	_model_root = LowPoly.group("Model", self)
	var bar_y := 1.5
	if SpriteVisual.has_sprites(kind):
		var sv := SpriteVisual.new()
		sv.enemy_kind = kind
		_model_root.add_child(sv)
		_sprite_visual = sv
		bar_y = sv.bar_height()
	else:
		_model = Models.build(kind, _model_root)
		bar_y = float(_model.get("bar", 1.5))
	_bar = LowPoly.health_bar(self, bar_y, Color(0.9, 0.25, 0.2), 1.6 if data.get("boss", false) else 0.85)
	_bar.set_shader_parameter("visible_alpha", 0.0)
	_last_position = global_position
	_last_progress_pos = global_position
	_flank_sign = -1.0 if (name.hash() & 1) == 0 else 1.0
	_director = get_tree().get_first_node_in_group("director")

	if multiplayer.is_server():
		var roster := get_tree().get_nodes_in_group("players")
		var players := roster.size()
		if encounter == "waystone":
			players = 0
			for player: Node3D in roster:
				if player.call("is_alive") and player.global_position.distance_to(roam_origin) < 24.0:
					players += 1
		var scale_hp := 1.0 + 0.45 * maxf(players - 1, 0) if data.get("boss", false) else 1.0 + 0.25 * maxf(players - 1, 0)
		max_health = float(data["health"]) * scale_hp
		health = max_health
	# Spawn rising from the rift.
	_model_root.scale = Vector3.ONE * 0.2
	var tween := create_tween()
	tween.tween_property(_model_root, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func is_alive() -> bool:
	return health > 0.0 and is_inside_tree()


# --- Visuals (every peer) ------------------------------------------------------

func _process(delta: float) -> void:
	var moved := global_position - _last_position
	moved.y = 0.0
	_last_position = global_position
	_speed_visual = lerpf(_speed_visual, moved.length() / maxf(delta, 0.0001), 1.0 - exp(-delta * 10.0))
	var stride := clampf(_speed_visual / float(data["speed"]), 0.0, 1.3)
	if _sprite_visual != null:
		_sprite_visual.set("stride", stride)
		_sprite_visual.set("ai_state", state)
		if _last_health >= 0.0 and health < _last_health - 0.01:
			_sprite_visual.call("trigger_hit")
			_bar_timer = 3.0
		_last_health = health
		_bar_timer = maxf(0.0, _bar_timer - delta)
		var show_sprite_bar := 1.0 if data.get("boss", false) or _bar_timer > 0.0 or health < max_health * 0.999 else 0.0
		_bar.set_shader_parameter("visible_alpha", 0.0 if encounter == "waystone" else show_sprite_bar)
		_bar.set_shader_parameter("ratio", clampf(health / maxf(max_health, 1.0), 0.0, 1.0))
		return
	_walk_phase = fposmod(_walk_phase + delta * (5.0 + _speed_visual * 2.2), TAU)
	var spider: bool = _model.get("spider", false)
	for entry: Array in _model["legs"]:
		var leg: Node3D = entry[0]
		var swing := sin(_walk_phase + float(entry[1])) * 0.55 * stride
		if spider:
			leg.rotation.y = swing * 0.6
			leg.rotation.z = absf(cos(_walk_phase + float(entry[1]))) * 0.25 * stride
		else:
			leg.rotation.x = swing
	var body: Node3D = _model["body"]
	var base_y: float = body.get_meta("base_y", body.position.y)
	body.set_meta("base_y", base_y)
	var bob := absf(sin(_walk_phase)) * 0.05 * stride
	var lean := 0.0
	var arm_raise := 0.0
	match state:
		"windup":
			lean = 0.22
			arm_raise = 2.4
			bob += sin(Time.get_ticks_msec() * 0.04) * 0.015
		"strike", "lunge":
			lean = -0.35
			arm_raise = 0.6
	body.rotation.x = lerpf(body.rotation.x, lean, 1.0 - exp(-delta * 14.0))
	body.position.y = base_y + bob
	var arm_index := 0
	for arm: Node3D in _model["arms"]:
		var pose := Vector3(arm_raise, 0.0, 0.0)
		if encounter == "waystone":
			pose = _sentinel_arm_pose(arm_index, pose)
		arm.rotation = arm.rotation.lerp(pose, 1.0 - exp(-delta * 12.0))
		arm_index += 1
	if _model.has("heart"):
		var heart: StandardMaterial3D = _model["heart"]
		var enraged := health <= max_health * 0.45
		heart.emission_energy_multiplier = (2.30 if enraged else 1.10) + (0.42 if state == "windup" else 0.10) * sin(_walk_phase * 1.5)

	if _last_health >= 0.0 and health < _last_health - 0.01:
		_flash = 1.0
		_bar_timer = 3.0
	_last_health = health
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 5.0)
		for mat: StandardMaterial3D in _model["materials"]:
			mat.emission_enabled = _flash > 0.0
			mat.emission = Color(1, 1, 1)
			mat.emission_energy_multiplier = _flash * 1.4
	_bar_timer = maxf(0.0, _bar_timer - delta)
	var show_bar := 1.0 if data.get("boss", false) or _bar_timer > 0.0 or health < max_health * 0.999 else 0.0
	_bar.set_shader_parameter("visible_alpha", 0.0 if encounter == "waystone" else show_bar)
	_bar.set_shader_parameter("ratio", clampf(health / maxf(max_health, 1.0), 0.0, 1.0))


func _sentinel_arm_pose(index: int, pose: Vector3) -> Vector3:
	var side := -1.0 if index == 0 else 1.0
	if state == "windup":
		match _visual_attack_shape:
			"line":
				return Vector3(pose.x if index == 1 else -0.38, 0.0, -side * 0.24)
			"cone":
				return Vector3(0.65 if index == 1 else 0.12, side * 0.26, -side * (0.86 if index == 1 else 0.16))
	elif state == "strike" and _visual_attack_shape == "cone":
		return Vector3(1.2 if index == 1 else 0.28, -side * 0.31, side * 0.36)
	pose.z = -side * 0.16
	return pose


@rpc("authority", "call_local", "reliable")
func _rpc_telegraph(shape: String, origin: Vector3, yaw: float, params: Dictionary, duration: float) -> void:
	_visual_attack_shape = shape
	var parent := get_parent().get_parent()
	Telegraph.spawn(parent, shape, origin, yaw, params, duration)


## Spell effects of caster attacks ("fx" in the attack): a bolt of soul fire
## running down the whole line, or a grave bursting open under the circle.
@rpc("authority", "call_local", "unreliable")
func _rpc_spell_fx(fx: String, origin: Vector3, forward: Vector3, length: float, offset: float, impact_radius: float) -> void:
	var parent := get_parent().get_parent()
	match fx:
		"soul_bolt":
			var d := 0.8
			while d <= length:
				PixelFx.emit(parent, origin + forward * d + Vector3(0, 0.7, 0), "soul_fire", forward)
				d += 1.4
			PixelFx.emit(parent, origin + forward * length + Vector3(0, 0.5, 0), "grave_burst")
		"acid_spit":
			var d := 0.6
			while d <= length:
				PixelFx.emit(parent, origin + forward * d + Vector3(0, 0.35, 0), "acid_spit", forward)
				d += 1.2
		"grave_burst":
			var at := origin + forward * offset
			PixelFx.emit(parent, at + Vector3(0, 0.15, 0), "grave_burst")
			Fx.ring(parent, at, impact_radius, Color(0.55, 0.95, 0.75, 0.75))
			var player: Node3D = _director.call("player_for_peer", multiplayer.get_unique_id()) if _director != null else null
			if player != null and player.global_position.distance_to(at) < impact_radius + 4.0:
				get_tree().call_group("game_camera", "shake", 0.2)


@rpc("authority", "call_local", "unreliable")
func _rpc_strike_fx(origin: Vector3, big: bool, impact_radius: float) -> void:
	var parent := get_parent().get_parent()
	if encounter == "waystone":
		PixelFx.emit(parent, origin + Vector3.UP * 0.15, "sentinel_rupture" if impact_radius > 0.0 else "impact_big")
		if impact_radius > 0.0:
			Fx.ring(parent, origin, impact_radius, Color("#ffbc7070"), 0.44)
			var player: Node3D = _director.call("player_for_peer", multiplayer.get_unique_id())
			if player != null and player.global_position.distance_to(origin) < impact_radius + 5.0:
				get_tree().call_group("game_camera", "shake", 0.33)
		return
	PixelFx.emit(parent, origin + Vector3(0, 0.15, 0), "boss_slam" if big else "enemy_slam")
	if big:
		Fx.ring(parent, origin, 3.0, Color(0.9, 0.6, 1.0, 0.8))
		get_tree().call_group("game_camera", "shake", 0.38)


# --- Server AI ----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or not is_alive():
		return
	_state_time += delta
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_slow = maxf(0.0, _slow - delta)
	_rooted = maxf(0.0, _rooted - delta)
	_ignore_time = maxf(0.0, _ignore_time - delta)
	_taunt_time = maxf(0.0, _taunt_time - delta)
	_blocked_time = maxf(0.0, _blocked_time - delta)
	_provoked_time = maxf(0.0, _provoked_time - delta)
	_avoid_timer = maxf(0.0, _avoid_timer - delta)
	_strafe_timer = maxf(0.0, _strafe_timer - delta)
	_knock = _knock.move_toward(Vector3.ZERO, delta * 14.0)

	var desired := Vector3.ZERO
	_backing = false
	var look_override := Vector3.ZERO
	match state:
		"chase":
			_retarget -= delta
			if _retarget <= 0.0:
				_retarget = 0.22
				_pick_target()
			if is_instance_valid(_target_player) and _target_player.call("is_alive"):
				_target_pos = _target_player.global_position
			var to_target := _target_pos - global_position
			to_target.y = 0.0
			var reach := _distance_to_target()
			var attack: Dictionary = _choose_attack(reach)
			var keep := float(data.get("keep_distance", 0.0))
			var has_los := _target_player == null or _has_clear_attack_line(_target_player)
			var pack_busy := _target_player != null and not bool(data.get("boss", false)) and _allies_attacking(_target_player) >= 2
			if (_target_player != null or not _target_structure.is_empty()) and reach <= float(attack.get("trigger", 1.6)) and _attack_cd <= 0.0 and has_los and not pack_busy:
				var aim_vec := _aim_vector_for_attack(attack, to_target)
				_begin_attack(attack, aim_vec)
			elif pack_busy and _target_player != null and reach <= float(attack.get("trigger", 1.6)) + 1.4 and to_target.length() > 0.05:
				# Pack pacing: while two packmates are mid-strike, circle at the
				# flank and wait for an opening instead of dogpiling on one tick.
				var fwd_b := to_target.normalized()
				var orbit := (fwd_b.cross(Vector3.UP) * _flank_sign * 0.85 - fwd_b * 0.25).normalized()
				desired = _steer_around_obstacles(orbit) * 0.72
				look_override = fwd_b
			elif keep > 0.0 and _target_player != null and reach < keep and to_target.length() > 0.05:
				# Casters kite smoothly away and diagonally around obstacles, eyes on hero.
				var away := -to_target.normalized()
				var side := to_target.normalized().cross(Vector3.UP) * _flank_sign
				var kite := (away + side * 0.42).normalized()
				desired = _steer_around_obstacles(kite) * 0.92
				_backing = true
				look_override = to_target.normalized()
			elif to_target.length() > 0.05:
				var base_dir := to_target.normalized()
				var side := base_dir.cross(Vector3.UP)
				# If cover blocks our shot/swipe, actively flank around it to open line of sight.
				if _target_player != null and not has_los and reach <= float(attack.get("trigger", 1.6)) + 2.5:
					var side_dir := (base_dir * 0.45 + side * _flank_sign * 0.89).normalized()
					desired = _steer_around_obstacles(side_dir)
				elif keep > 0.0 and _target_player != null and reach <= float(attack.get("trigger", 8.0)) and _attack_cd > 0.0:
					# Casters circle-strafe at casting range while recharging instead of freezing.
					desired = _steer_around_obstacles(side * _flank_sign) * 0.65
					look_override = base_dir
				else:
					# Pack flanking: agile melee mobs fan out around the hero's sides
					# when packmates are already pressuring the same target.
					var move_dir := base_dir
					if _target_player != null and kind in ["wolf", "goblin", "spider"] and reach > 2.2 and reach < 9.5 and _allies_on_target(_target_player) > 0:
						var flank_weight := clampf((reach - 2.0) / 5.0, 0.2, 0.55)
						move_dir = (base_dir + side * _flank_sign * flank_weight).normalized()
					desired = _steer_around_obstacles(move_dir)
			# Unstick check: if blocked on terrain/prop while chasing, flip detour side.
			if desired.length_squared() > 0.04:
				_stuck_timer += delta
				if _stuck_timer >= 0.45:
					if Vector2(global_position.x - _last_progress_pos.x, global_position.z - _last_progress_pos.z).length() < 0.28:
						_flank_sign = -_flank_sign
						_avoid_sign = _flank_sign
						_avoid_timer = 0.95
					_last_progress_pos = global_position
					_stuck_timer = 0.0
		"windup":
			if _state_time >= float(_attack.get("windup", 0.8)):
				if _attack.get("lunge", false):
					state = "lunge"
					_state_time = 0.0
				else:
					_strike()
		"lunge":
			var forward := Vector3(-sin(_attack_yaw), 0, -cos(_attack_yaw))
			var previous := global_position
			var step_time := minf(delta, maxf(GameData.LUNGE_TIME - (_state_time - delta), 0.0))
			velocity = forward * float(_attack.get("length", 4.0)) / GameData.LUNGE_TIME * step_time / delta
			velocity.y = -3.0 if not is_on_floor() else 0.0
			move_and_slide()
			_hit_lunge_segment(previous, global_position)
			if _state_time >= GameData.LUNGE_TIME or _lunge_blocked():
				_strike()
			return
		"strike", "recover":
			# Agile predators take a short cautious sidestep during recovery while
			# keeping their eyes on the hero (recovery punish window stays active).
			if kind in ["wolf", "spider", "goblin"] and is_instance_valid(_target_player) and _target_player.call("is_alive") and _state_time > 0.14:
				var to_p := _target_player.global_position - global_position
				to_p.y = 0.0
				if to_p.length_squared() > 0.1:
					var fwd_p := to_p.normalized()
					desired = fwd_p.cross(Vector3.UP) * _flank_sign * 0.34
					look_override = fwd_p
			if _state_time >= float(_attack.get("recover", 0.7)):
				state = "chase"
				_state_time = 0.0
				if randf() < 0.35:
					_flank_sign = -_flank_sign

	# Separation so packs fan out cleanly instead of stacking into one blob.
	for other: Node in get_tree().get_nodes_in_group("enemies"):
		if other == self or state != "chase":
			continue
		var away: Vector3 = global_position - (other as Node3D).global_position
		away.y = 0.0
		var min_dist := radius + float(other.get("radius")) + 0.35
		if away.length() < min_dist and away.length() > 0.001:
			desired += away.normalized() * (min_dist - away.length()) * 1.8

	var speed := float(data["speed"])
	if _slow > 0.0:
		speed *= 0.45
	if _rooted > 0.0:
		speed = 0.0
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(42.0)
	if desired.length_squared() > 1.0:
		desired = desired.normalized()
	velocity.x = desired.x * speed + _knock.x
	velocity.z = desired.z * speed + _knock.z
	velocity.y = maxf(velocity.y - 18.0 * delta, -12.0) if not is_on_floor() else 0.0
	if look_override.length_squared() > 0.01:
		var lyaw := atan2(-look_override.x, -look_override.z)
		rotation.y = lerp_angle(rotation.y, lyaw, 1.0 - exp(-delta * 12.0))
	elif state == "chase" and desired.length() > 0.1:
		var look := -desired if _backing else desired
		var yaw := atan2(-look.x, -look.z)
		rotation.y = lerp_angle(rotation.y, yaw, 1.0 - exp(-delta * 10.0))
	move_and_slide()
	var terrain_y := WorldTerrain.height_at(global_position.x, global_position.z)
	global_position.y = maxf(global_position.y, terrain_y)

	for i in get_slide_collision_count():
		var collider := get_slide_collision(i).get_collider()
		if collider is Node and (collider as Node).has_meta("structure_id"):
			_blocked_structure = str((collider as Node).get_meta("structure_id"))
			_blocked_time = 1.5


func _pick_target() -> void:
	_target_player = null
	_target_structure = ""
	if _taunt_time > 0.0 and is_instance_valid(_taunt_player) and _taunt_player.call("is_alive"):
		if _inside_chase_area(_taunt_player):
			_target_player = _taunt_player
			_target_pos = _taunt_player.global_position
			return
	var aggro := float(data["aggro"])
	var best_dist := aggro
	for player: Node in get_tree().get_nodes_in_group("players"):
		if not player.call("is_alive") or not _inside_chase_area(player as Node3D):
			continue
		if player == _ignore_player and _ignore_time > 0.0:
			continue
		var dist := (player as Node3D).global_position.distance_to(global_position)
		if dist < best_dist:
			best_dist = dist
			_target_player = player
	# Remember who sniped or alerted us even beyond base aggro radius.
	if _target_player == null and _provoked_time > 0.0 and is_instance_valid(_provoked_player) and _provoked_player.call("is_alive"):
		if not (_provoked_player == _ignore_player and _ignore_time > 0.0) and _inside_chase_area(_provoked_player):
			if _provoked_player.global_position.distance_to(global_position) <= aggro * 2.1:
				_target_player = _provoked_player
	if _target_player != null:
		_target_pos = _target_player.global_position
		return
	if encounter == "waystone":
		_target_pos = roam_origin
		return
	if _director == null:
		_target_pos = GameData.HEARTH_POS
		return
	var structures: Array = _director.call("structure_targets")
	if _blocked_time > 0.0:
		for s: Dictionary in structures:
			if s["id"] == _blocked_structure:
				_target_structure = s["id"]
				_target_pos = _closest_point(s)
				return
	if data.get("prefers_structures", false):
		var best := 9.0
		for s: Dictionary in structures:
			var dist := _closest_point(s).distance_to(global_position)
			if dist < best:
				best = dist
				_target_structure = s["id"]
				_target_pos = _closest_point(s)
		if not _target_structure.is_empty():
			return
	if bool(_director.get("expedition")):
		for s: Dictionary in structures:
			if s["id"] == raid_target:
				_target_structure = raid_target
				_target_pos = _closest_point(s)
				return
		_target_pos = roam_origin
		return
	_target_structure = "hearth"
	_target_pos = GameData.HEARTH_POS


func _inside_chase_area(player: Node3D) -> bool:
	return encounter != "waystone" or player.global_position.distance_to(roam_origin) <= WAYSTONE_LEASH


func _closest_point(s: Dictionary) -> Vector3:
	var a: Vector3 = s["a"]
	var b: Vector3 = s["b"]
	var ab := b - a
	var t := 0.0
	if ab.length_squared() > 0.0001:
		t = clampf((global_position - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return a + ab * t


func _distance_to_target() -> float:
	var flat := _target_pos - global_position
	flat.y = 0.0
	var extra := 0.0
	if _target_structure == "hearth":
		extra = 0.7
	elif not _target_structure.is_empty():
		extra = 0.3
	return flat.length() - extra


func _next_attack() -> Dictionary:
	var attacks: Array = data["attacks"]
	if encounter == "waystone" and health <= max_health * 0.45 and _attack_index % attacks.size() == 2:
		return data["rupture"]
	return attacks[_attack_index % attacks.size()]


## Picks the best attack for the current distance: honours the normal rotation
## when in range so every creature cycles all its moves, or opportunistically
## uses a longer-reach attack (like a wolf's lunge) while closing in.
func _choose_attack(reach: float) -> Dictionary:
	var scheduled := _next_attack()
	if reach <= float(scheduled.get("trigger", 1.6)):
		return scheduled
	var attacks: Array = data["attacks"]
	for i in attacks.size():
		var cand: Dictionary = attacks[(i + _attack_index) % attacks.size()]
		if reach <= float(cand.get("trigger", 1.6)):
			return cand
	return scheduled


func _has_clear_attack_line(target: Node3D) -> bool:
	if _director == null or not _director.has_method("clear_line"):
		return true
	return bool(_director.call("clear_line", global_position + Vector3(0, 1.0, 0), target))


## Subtle target-leading against a moving hero for lunges, bolts and ground
## blasts — sharp enough to punish walking in a straight line while staying
## fair and rewarding to dodge or juke.
func _aim_vector_for_attack(attack: Dictionary, to_target: Vector3) -> Vector3:
	if _target_player == null or not is_instance_valid(_target_player):
		return to_target
	var shape := str(attack.get("shape", ""))
	var leads := shape == "line" or (shape == "circle" and float(attack.get("offset", 0.0)) > 0.5)
	if not leads or not (_target_player is CharacterBody3D):
		return to_target
	var pvel := (_target_player as CharacterBody3D).velocity
	pvel.y = 0.0
	if pvel.length_squared() < 0.25:
		return to_target
	var lead_t := clampf(float(attack.get("windup", 0.7)) * 0.36, 0.0, 0.34)
	var predicted := to_target + (pvel * lead_t).limit_length(1.85)
	predicted.y = 0.0
	return predicted if predicted.length_squared() > 0.04 else to_target


func _allies_on_target(player: Node3D) -> int:
	var count := 0
	for other: Node in get_tree().get_nodes_in_group("enemies"):
		if other != self and other.get("_target_player") == player:
			count += 1
	return count


func _allies_attacking(player: Node3D) -> int:
	var count := 0
	for other: Node in get_tree().get_nodes_in_group("enemies"):
		if other != self and other.get("_target_player") == player and str(other.get("state")) in ["windup", "lunge"]:
			count += 1
	return count


## Multi-feeler obstacle steering: tests the desired heading at chest height
## and smoothly routes left or right around trees, boulders, houses and walls.
func _steer_around_obstacles(desired_dir: Vector3) -> Vector3:
	if desired_dir.length_squared() < 0.001 or not is_inside_tree():
		return desired_dir
	var dir := desired_dir.normalized()
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0, 0.75, 0)
	var probe_len := radius + 1.55
	var center_q := PhysicsRayQueryParameters3D.create(origin, origin + dir * probe_len, 1)
	var center_hit := space.intersect_ray(center_q)
	if center_hit.is_empty():
		if _avoid_timer <= 0.0:
			_avoid_sign = 0.0
		return dir
	# Don't steer away from a structure we are intentionally attacking.
	var col: Object = center_hit.get("collider")
	if not _target_structure.is_empty() and col is Node and str((col as Node).get_meta("structure_id", "")) == _target_structure:
		return dir
	# Test left and right feelers (35° and 72°); pick the side with more clearance.
	var best_dir := dir
	var best_score := -1.0
	var pref := _avoid_sign if _avoid_timer > 0.0 and _avoid_sign != 0.0 else _flank_sign
	for angle_deg: float in [35.0, 72.0]:
		for s: float in [pref, -pref]:
			var cand := dir.rotated(Vector3.UP, deg_to_rad(angle_deg * s))
			var q := PhysicsRayQueryParameters3D.create(origin, origin + cand * (probe_len * 1.1), 1)
			var h := space.intersect_ray(q)
			var clear_dist := (probe_len * 1.1) if h.is_empty() else origin.distance_to(h["position"] as Vector3)
			var score := clear_dist + (0.25 if s == pref else 0.0) - (0.18 if angle_deg > 50.0 else 0.0)
			if score > best_score:
				best_score = score
				best_dir = cand
				_avoid_sign = s
	_avoid_timer = 0.65
	return best_dir.normalized()


func _begin_attack(attack: Dictionary, to_target: Vector3) -> void:
	_attack = attack
	_lunge_hits.clear()
	_knock = Vector3.ZERO
	_attack_index += 1
	state = "windup"
	_state_time = 0.0
	if to_target.length() > 0.05:
		rotation.y = atan2(-to_target.x, -to_target.z)
	_attack_yaw = rotation.y
	_attack_origin = global_position
	var params := {}
	for key: String in ["radius", "offset", "range", "angle", "length", "width"]:
		if attack.has(key):
			params[key] = attack[key]
	_line_length = -1.0
	if str(attack.get("shape", "")) == "line" and str(attack.get("fx", "")) in PROJECTILE_FX:
		# Spit and bolts stop at the first tree, rock or wall: the warning too.
		_line_length = projectile_reach(_attack_origin, _forward(), float(attack["length"]))
		params["length"] = _line_length
	_rpc_telegraph.rpc(str(attack["shape"]), _attack_origin, _attack_yaw, params, float(attack["windup"]))


func _strike() -> void:
	state = "strike"
	_state_time = 0.0
	_attack_cd = 0.28
	var damage := float(_attack["damage"])
	if not multiplayer.is_server():
		return
	var big: bool = data.get("boss", false)
	var radius_fx := float(_attack.get("radius", 0.0))
	var impact_offset := float(_attack.get("offset", 0.0 if encounter == "waystone" and radius_fx > 0.0 else 0.8))
	if _attack.has("fx"):
		var fx_length := _line_length if _line_length >= 0.0 else float(_attack.get("length", 0.0))
		_rpc_spell_fx.rpc(str(_attack["fx"]), _attack_origin, _forward(), fx_length, float(_attack.get("offset", 0.0)), radius_fx)
	else:
		_rpc_strike_fx.rpc(global_position if _attack.get("lunge", false) else _attack_origin + _forward() * impact_offset, big, radius_fx)
	for player: Node in get_tree().get_nodes_in_group("players"):
		if not player.call("is_alive") or _attack.get("lunge", false):
			continue
		if _in_shape((player as Node3D).global_position, 0.35) and _reaches(player as Node3D):
			player.call("deal_damage_from_server", damage, _attack_origin, float(_attack.get("poison", 0.0)))
	if _director == null:
		return
	for s: Dictionary in _director.call("structure_targets"):
		if _attack.get("lunge", false):
			if _closest_point_from(s, global_position).distance_to(global_position) <= radius + 0.6:
				_director.call("damage_structure", s["id"], damage)
			continue
		if _in_shape(_closest_point_from(s, _attack_origin + _forward() * 0.8), 0.25):
			_director.call("damage_structure", s["id"], damage)
	if not bool(_director.get("expedition")) and not _attack.get("lunge", false) and _in_shape(GameData.HEARTH_POS, 0.6):
		_director.call("damage_hearth", damage)
	elif not bool(_director.get("expedition")) and _attack.get("lunge", false) and global_position.distance_to(GameData.HEARTH_POS) < radius + 1.3:
		_director.call("damage_hearth", damage)


## The charge ends against a wall, tree or rock, not on touching the floor
## (the ground is a triangle mesh whose edges also report contacts).
func _lunge_blocked() -> bool:
	for i in get_slide_collision_count():
		if absf(get_slide_collision(i).get_normal().y) < 0.55:
			return true
	return false


## Swipes, slams and breaths stop at trees, rocks and walls too: a hero
## behind cover (or behind the wall they built) is not hit through it.
func _reaches(player: Node3D) -> bool:
	if _director == null or not _director.has_method("clear_line"):
		return true
	return bool(_director.call("clear_line", _attack_origin + Vector3(0, 1.2, 0), player))


## Sweep only the distance actually travelled, once per target. Walls stop the
## charge; nobody gets hit retroactively along the entire warning after it ends.
func _hit_lunge_segment(start: Vector3, finish: Vector3) -> void:
	var segment := finish - start
	segment.y = 0.0
	for player: Node3D in get_tree().get_nodes_in_group("players"):
		if not player.call("is_alive") or _lunge_hits.has(player.get_instance_id()):
			continue
		var relative := player.global_position - start
		if absf(relative.y) > 1.65:
			continue
		relative.y = 0.0
		var t := clampf(relative.dot(segment) / maxf(segment.length_squared(), 0.0001), 0.0, 1.0)
		if (relative - segment * t).length() <= float(_attack.get("width", 1.2)) * 0.5 + 0.35:
			_lunge_hits[player.get_instance_id()] = true
			player.call("deal_damage_from_server", float(_attack["damage"]), start, float(_attack.get("poison", 0.0)))


func _closest_point_from(s: Dictionary, from: Vector3) -> Vector3:
	var a: Vector3 = s["a"]
	var b: Vector3 = s["b"]
	var ab := b - a
	var t := 0.0
	if ab.length_squared() > 0.0001:
		t = clampf((from - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return a + ab * t


## How far a projectile fired from `from` along `forward` flies before the
## scenery stops it (the director's physics check; full length without one).
func projectile_reach(from: Vector3, forward: Vector3, length: float) -> float:
	if _director == null or not _director.has_method("scenery_hit"):
		return length
	# Same height as the hit test in _reaches: low props don't stop it, cover does.
	var hit: Dictionary = _director.call("scenery_hit", from + Vector3(0, 1.2, 0), forward, length)
	return length if hit.is_empty() else float(hit["distance"])


func _forward() -> Vector3:
	return Vector3(-sin(_attack_yaw), 0, -cos(_attack_yaw))


func _in_shape(point: Vector3, extra: float) -> bool:
	if absf(point.y - _attack_origin.y) > 1.65:
		return false
	var rel := point - _attack_origin
	rel.y = 0.0
	var forward := _forward()
	match str(_attack["shape"]):
		"circle":
			var center := _attack_origin + forward * float(_attack.get("offset", 0.0))
			var flat := point - center
			flat.y = 0.0
			return flat.length() <= float(_attack["radius"]) + extra
		"cone":
			var dist := rel.length()
			if dist > float(_attack["range"]) + extra:
				return false
			if dist < 0.6:
				return true
			return rad_to_deg(forward.angle_to(rel)) <= float(_attack["angle"]) * 0.5 + 8.0
		"line":
			var right := forward.cross(Vector3.UP)
			var along := rel.dot(forward)
			# The lunge moved the spider: test against the whole path.
			var length := _line_length if _line_length >= 0.0 else float(_attack["length"])
			return along >= -0.5 and along <= length + extra and absf(rel.dot(right)) <= float(_attack["width"]) * 0.5 + extra
	return false


# --- Server API used by the director and players ----------------------------

func take_damage(amount: float, source: Node3D = null, knock := Vector3.ZERO) -> bool:
	if not is_alive():
		return false
	if state in ["strike", "recover"]:
		amount *= GameData.RECOVERY_DAMAGE_MULT
	health = maxf(0.0, health - amount)
	if not data.get("boss", false) and state == "chase":
		_knock += knock
	if source != null and source.is_in_group("players") and _inside_chase_area(source):
		_provoked_player = source
		_provoked_time = 7.5
		if _target_player == null:
			_target_player = source
			_target_pos = source.global_position
		_alert_pack(source)
	if health <= 0.0:
		if _director != null:
			_director.call("enemy_killed", self)
		queue_free()
		return true
	return false


## Nearby allies hear a packmate take damage and join the fight instead of
## idling obliviously while one creature gets picked off.
func _alert_pack(source: Node3D) -> void:
	for other: Node in get_tree().get_nodes_in_group("enemies"):
		if other == self or not other.call("is_alive"):
			continue
		if (other as Node3D).global_position.distance_to(global_position) <= 9.5:
			other.call("receive_pack_alert", source)


func receive_pack_alert(source: Node3D) -> void:
	if not is_instance_valid(source) or not source.call("is_alive") or not _inside_chase_area(source):
		return
	if _provoked_time <= 0.0:
		_provoked_player = source
		_provoked_time = 5.5
	if _target_player == null:
		_target_player = source
		_target_pos = source.global_position


## Drops the chase on this player and ignores them for a while (taunts too).
func lose_player(player: Node3D, seconds: float) -> void:
	_ignore_player = player
	_ignore_time = seconds
	if _target_player == player:
		_target_player = null
	if _taunt_player == player:
		_taunt_time = 0.0
	_retarget = 0.0


func apply_slow(seconds: float) -> void:
	_slow = maxf(_slow, seconds)


func apply_root(seconds: float) -> void:
	_rooted = maxf(_rooted, seconds)


func apply_taunt(player: Node3D, seconds: float) -> void:
	_taunt_player = player
	_taunt_time = seconds
	_retarget = 0.0

extends CharacterBody3D
## Night creature. The server runs the AI and the hits; every peer animates the
## replicated position/state and draws the ground warnings it receives.

const GameData = preload("res://scripts/game/game_data.gd")
const Models = preload("res://scripts/enemies/enemy_models.gd")
const Telegraph = preload("res://scripts/combat/telegraph.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")

@export var kind := "wolf"
var roam_origin := Vector3.ZERO
var raid_target := ""
# Replicated by the MultiplayerSynchronizer.
@export var health := 1.0
@export var max_health := 1.0
@export var state := "chase"

var data: Dictionary
var radius := 0.5

var _model: Dictionary
var _model_root: Node3D
var _bar: ShaderMaterial
var _walk_phase := 0.0
var _last_position := Vector3.ZERO
var _speed_visual := 0.0
var _last_health := -1.0
var _flash := 0.0
var _bar_timer := 0.0

# Server-only AI state.
var _director: Node
var _target_pos := Vector3.ZERO
var _target_player: Node3D
var _target_structure := ""
var _retarget := 0.0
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
	_model = Models.build(kind, _model_root)
	_bar = LowPoly.health_bar(self, float(_model.get("bar", 1.5)), Color(0.9, 0.25, 0.2), 1.6 if data.get("boss", false) else 0.85)
	_bar.set_shader_parameter("visible_alpha", 0.0)
	_last_position = global_position
	_director = get_tree().get_first_node_in_group("director")

	if multiplayer.is_server():
		var players := get_tree().get_nodes_in_group("players").size()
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
	for arm: Node3D in _model["arms"]:
		arm.rotation.x = lerpf(arm.rotation.x, arm_raise, 1.0 - exp(-delta * 12.0))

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
	_bar.set_shader_parameter("visible_alpha", show_bar)
	_bar.set_shader_parameter("ratio", clampf(health / maxf(max_health, 1.0), 0.0, 1.0))


@rpc("authority", "call_local", "reliable")
func _rpc_telegraph(shape: String, origin: Vector3, yaw: float, params: Dictionary, duration: float) -> void:
	var parent := get_parent().get_parent()
	Telegraph.spawn(parent, shape, origin, yaw, params, duration)


@rpc("authority", "call_local", "unreliable")
func _rpc_strike_fx(origin: Vector3, big: bool) -> void:
	var parent := get_parent().get_parent()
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
	_taunt_time = maxf(0.0, _taunt_time - delta)
	_blocked_time = maxf(0.0, _blocked_time - delta)
	_knock = _knock.move_toward(Vector3.ZERO, delta * 14.0)

	var desired := Vector3.ZERO
	match state:
		"chase":
			_retarget -= delta
			if _retarget <= 0.0:
				_retarget = 0.24
				_pick_target()
			var to_target := _target_pos - global_position
			to_target.y = 0.0
			var reach := _distance_to_target()
			var attack: Dictionary = _next_attack()
			if (_target_player != null or not _target_structure.is_empty()) and reach <= float(attack.get("trigger", 1.6)) and _attack_cd <= 0.0:
				_begin_attack(attack, to_target)
			elif to_target.length() > 0.05:
				desired = to_target.normalized()
		"windup":
			if _state_time >= float(_attack.get("windup", 0.8)):
				if _attack.get("lunge", false):
					state = "lunge"
					_state_time = 0.0
				else:
					_strike()
		"lunge":
			var forward := Vector3(-sin(_attack_yaw), 0, -cos(_attack_yaw))
			velocity = forward * float(_attack.get("length", 4.0)) / 0.22
			velocity.y = 0.0
			move_and_slide()
			if _state_time >= 0.22:
				_strike()
			return
		"strike", "recover":
			if _state_time >= float(_attack.get("recover", 0.7)):
				state = "chase"
				_state_time = 0.0

	# Light separation so packs do not merge into one blob.
	for other: Node in get_tree().get_nodes_in_group("enemies"):
		if other == self:
			continue
		var away: Vector3 = global_position - (other as Node3D).global_position
		away.y = 0.0
		var min_dist := radius + float(other.get("radius")) + 0.1
		if away.length() < min_dist and away.length() > 0.001:
			desired += away.normalized() * (min_dist - away.length()) * 1.5

	var speed := float(data["speed"])
	if _slow > 0.0:
		speed *= 0.45
	if _rooted > 0.0:
		speed = 0.0
	velocity.x = desired.x * speed + _knock.x
	velocity.z = desired.z * speed + _knock.z
	velocity.y = -2.0 if not is_on_floor() else 0.0
	if state == "chase" and desired.length() > 0.1:
		var yaw := atan2(-desired.x, -desired.z)
		rotation.y = lerp_angle(rotation.y, yaw, 1.0 - exp(-delta * 10.0))
	move_and_slide()
	global_position.y = maxf(global_position.y, 0.0)

	for i in get_slide_collision_count():
		var collider := get_slide_collision(i).get_collider()
		if collider is Node and (collider as Node).has_meta("structure_id"):
			_blocked_structure = str((collider as Node).get_meta("structure_id"))
			_blocked_time = 1.5


func _pick_target() -> void:
	_target_player = null
	_target_structure = ""
	if _taunt_time > 0.0 and is_instance_valid(_taunt_player) and _taunt_player.call("is_alive"):
		_target_player = _taunt_player
		_target_pos = _taunt_player.global_position
		return
	var aggro := float(data["aggro"])
	var best_dist := aggro
	for player: Node in get_tree().get_nodes_in_group("players"):
		if not player.call("is_alive"):
			continue
		var dist := (player as Node3D).global_position.distance_to(global_position)
		if dist < best_dist:
			best_dist = dist
			_target_player = player
	if _target_player != null:
		_target_pos = _target_player.global_position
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
	return attacks[_attack_index % attacks.size()]


func _begin_attack(attack: Dictionary, to_target: Vector3) -> void:
	_attack = attack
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
	_rpc_telegraph.rpc(str(attack["shape"]), _attack_origin, _attack_yaw, params, float(attack["windup"]))


func _strike() -> void:
	state = "strike"
	_state_time = 0.0
	_attack_cd = 0.28
	var damage := float(_attack["damage"])
	if not multiplayer.is_server():
		return
	var big: bool = data.get("boss", false)
	_rpc_strike_fx.rpc(_attack_origin + _forward() * float(_attack.get("offset", 0.8)), big)
	for player: Node in get_tree().get_nodes_in_group("players"):
		if not player.call("is_alive"):
			continue
		if _in_shape((player as Node3D).global_position, 0.35):
			player.call("deal_damage_from_server", damage, _attack_origin)
	if _director == null:
		return
	for s: Dictionary in _director.call("structure_targets"):
		if _in_shape(_closest_point_from(s, _attack_origin + _forward() * 0.8), 0.25):
			_director.call("damage_structure", s["id"], damage)
	if not bool(_director.get("expedition")) and _in_shape(GameData.HEARTH_POS, 0.6):
		_director.call("damage_hearth", damage)


func _closest_point_from(s: Dictionary, from: Vector3) -> Vector3:
	var a: Vector3 = s["a"]
	var b: Vector3 = s["b"]
	var ab := b - a
	var t := 0.0
	if ab.length_squared() > 0.0001:
		t = clampf((from - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return a + ab * t


func _forward() -> Vector3:
	return Vector3(-sin(_attack_yaw), 0, -cos(_attack_yaw))


func _in_shape(point: Vector3, extra: float) -> bool:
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
			return along >= -0.5 and along <= float(_attack["length"]) + extra and absf(rel.dot(right)) <= float(_attack["width"]) * 0.5 + extra
	return false


# --- Server API used by the director and players ----------------------------

func take_damage(amount: float, source: Node3D = null, knock := Vector3.ZERO) -> bool:
	if not is_alive():
		return false
	health = maxf(0.0, health - amount)
	if not data.get("boss", false):
		_knock += knock
	if source != null and _target_player == null and source.is_in_group("players"):
		_target_player = source
		_target_pos = source.global_position
	if health <= 0.0:
		if _director != null:
			_director.call("enemy_killed", self)
		queue_free()
		return true
	return false


func apply_slow(seconds: float) -> void:
	_slow = maxf(_slow, seconds)


func apply_root(seconds: float) -> void:
	_rooted = maxf(_rooted, seconds)


func apply_taunt(player: Node3D, seconds: float) -> void:
	_taunt_player = player
	_taunt_time = seconds
	_retarget = 0.0

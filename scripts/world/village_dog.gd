extends "res://scripts/world/village_npc.gd"
## Caramelo, the village dog. Talk to him (E) and he follows you; talk again and
## he goes home. While following he barks at enemies before you see them and,
## out in the wild, now and then digs something up for the group stash.
##
## Who he follows is decided by the host and broadcast; his walk is simulated
## on every peer toward that player (cosmetic, so no position sync is needed).
## Only the host's dig adds resources.

const HOME_RADIUS := 9.0
const BARK_RANGE := 14.0
const DIG_EVERY := 75.0
const DIG_LOOT := [["fiber", 2], ["stone", 2], ["wood", 2], ["essence", 1], ["fiber", 3]]

var follow_peer := 0
var _home := Vector3.ZERO
var _goal := Vector3.ZERO
var _wander_left := 0.0
var _speed := 0.0
var _bark_left := 0.0
var _dig_left := DIG_EVERY
var _hop := 0.0
var _rng := RandomNumberGenerator.new()
var _stride := 0.0


func _ready() -> void:
	role = "dog"
	super._ready()
	_home = global_position
	_goal = _home
	_rng.randomize()


func interaction_info(player: Node) -> Dictionary:
	if _get_director() == null or not bool(_director.call("is_running")):
		return {}
	var mine := follow_peer != 0 and player != null and int(player.call("peer_id")) == follow_peer
	var text := "Mandar o Caramelo para casa / Send Caramelo home" if mine else "Chamar o Caramelo / Call Caramelo"
	return {"kind": "waystone", "priority": 2, "hold": 0.3, "text": text, "ok": true}


## Same entry point the waystone uses: the player asks the host on hold.
@rpc("any_peer", "call_local", "reliable")
func request_use() -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = 1
	_set_follow.rpc(0 if follow_peer == sender else sender)


@rpc("authority", "call_local", "reliable")
func _set_follow(peer: int) -> void:
	follow_peer = peer
	_dig_left = DIG_EVERY
	_hop = 0.35
	var scene := get_tree().current_scene
	if scene != null:
		Fx.floating_text(scene, global_position + Vector3(0, 1.0, 0), "♥" if peer != 0 else "Au!", Color("#ff9db0"), 34)


func _process(delta: float) -> void:
	_clock += delta
	_hop = maxf(0.0, _hop - delta)
	_bark_left = maxf(0.0, _bark_left - delta)
	var leader := _leader()
	if follow_peer != 0 and leader == null and multiplayer.is_server():
		_set_follow.rpc(0)
	var target := _goal
	var run := 1.7
	if leader != null:
		var to_leader := leader.global_position - global_position
		to_leader.y = 0.0
		if to_leader.length() > 40.0:
			global_position = leader.global_position + leader.global_basis.z * 2.0
			to_leader = Vector3.ZERO
		target = leader.global_position - to_leader.normalized() * 2.2
		run = clampf(to_leader.length() * 2.2, 0.0, 9.0)
		_dig(delta, leader)
	else:
		_wander_left -= delta
		if _wander_left <= 0.0 or global_position.distance_to(_goal) < 0.4:
			_wander_left = _rng.randf_range(3.0, 7.0)
			var a := _rng.randf() * TAU
			_goal = _home + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(0.0, HOME_RADIUS)
			target = _goal
	var step := target - global_position
	step.y = 0.0
	var moving := step.length() > 0.35
	_speed = lerpf(_speed, run if moving else 0.0, minf(1.0, delta * 6.0))
	if moving:
		global_position += step.normalized() * minf(_speed * delta, step.length())
		rotation.y = lerp_angle(rotation.y, atan2(-step.x, -step.z), minf(1.0, delta * 10.0))
	global_position.y = WorldTerrain.height_at(global_position.x, global_position.z)
	_watch_enemies(leader)
	_animate(delta)
	_label.visible = _nearest_player(8.0) != null and leader == null


## Trote, rabo abanando (mais rápido com alguém por perto) e o pulinho do latido.
func _animate(delta: float) -> void:
	var model := get_node_or_null("Model") as Node3D
	if model == null:
		return
	var moving := clampf(_speed / 1.7, 0.0, 1.0)
	_stride += delta * (6.0 + _speed * 2.2)
	for entry: Array in model.get_meta("legs"):
		(entry[0] as Node3D).rotation.x = sin(_stride + float(entry[1])) * 0.55 * moving
	var happy := _hop > 0.0 or follow_peer != 0 or _label.visible
	(model.get_meta("tail") as Node3D).rotation.y = sin(_clock * (13.0 if happy else 5.0)) * (0.55 if happy else 0.22)
	(model.get_meta("head") as Node3D).rotation.z = sin(_clock * 0.7) * 0.12 * (1.0 - moving)
	model.position.y = absf(sin(_stride)) * 0.035 * moving + (sin(_hop / 0.35 * PI) * 0.25 if _hop > 0.0 else 0.0)


func _leader() -> Node3D:
	if follow_peer == 0:
		return null
	for p: Node in get_tree().get_nodes_in_group("players"):
		if p.has_method("peer_id") and int(p.call("peer_id")) == follow_peer:
			return p as Node3D
	return null


## Bark at the closest enemy in range: a heads-up on every screen.
func _watch_enemies(leader: Node3D) -> void:
	if _bark_left > 0.0 or _get_director() == null:
		return
	var closest: Node3D = null
	var best := BARK_RANGE if leader != null else BARK_RANGE * 0.7
	for enemy: Node in _director.call("get_enemies"):
		if not is_instance_valid(enemy) or enemy.get("dead") == true:
			continue
		var d := distance_to((enemy as Node3D).global_position)
		if d < best:
			best = d
			closest = enemy
	if closest == null:
		return
	_bark_left = 5.0
	_hop = 0.35
	var to := closest.global_position - global_position
	rotation.y = atan2(-to.x, -to.z)
	var scene := get_tree().current_scene
	if scene != null:
		Fx.floating_text(scene, global_position + Vector3(0, 1.0, 0), "Au! Au!", Color("#ffcf6e"), 34)


## Host only: out of the village, every so often he digs up a little loot.
func _dig(delta: float, leader: Node3D) -> void:
	if not multiplayer.is_server():
		return
	if Vector2(global_position.x - _home.x, global_position.z - _home.z).length() < 30.0:
		return
	_dig_left -= delta
	if _dig_left > 0.0 or _speed > 0.5:
		return
	_dig_left = DIG_EVERY
	var loot: Array = DIG_LOOT[_rng.randi() % DIG_LOOT.size()]
	_set_follow.rpc(follow_peer)
	_director.set("_actor", follow_peer)
	_director.call("add_resource", str(loot[0]), int(loot[1]), global_position + Vector3(0, 1.2, 0))
	_director.call("tell", "craft", "Caramelo cavou algo para %s! / Caramelo dug something up!" % str(leader.get("display_name")))
	_director.set("_actor", 0)

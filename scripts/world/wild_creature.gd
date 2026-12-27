extends Node3D
## Bicho selvagem que dá para domar: chegar andando devagar (Ctrl), com a isca dele, e segurar E.
## Correr por perto assusta, e ele foge. O anfitrião decide o susto; o "!" cada um calcula.

const CreatureVisual = preload("res://scripts/player/creature_visual.gd")
const ALERT := 13.0          # daqui para dentro, correr assusta
const QUIET := 2.2           # m/s: andar com Ctrl fica abaixo disso
const HOLD := 2.6

var _pets: Node
var _state := {}
var _visual: Node3D
var _mark: Label3D
var _alarm := 0.0
var _flee_way := Vector3.ZERO
var _flee_left := 0.0


func setup(pets: Node, state: Dictionary) -> void:
	_pets = pets
	_state = state


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var data: Dictionary = _pets.get("LIST")[_state["id"]]
	global_position = _state["pos"]
	rotation.y = float(_state["yaw"])
	_visual = CreatureVisual.new()
	_visual.call("setup", _state["id"], float(data["wild_scale"]))
	add_child(_visual)
	_mark = Label3D.new()
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.font_size = 72
	_mark.outline_size = 16
	_mark.pixel_size = 0.008
	_mark.position.y = 2.6
	_mark.visible = false
	add_child(_mark)
	add_to_group("interactable")


func distance_to(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


func interaction_radius() -> float:
	return 2.6


func interaction_info(player: Node) -> Dictionary:
	if _flee_left > 0.0 or player == null:
		return {}
	if not _state.get("quest", false) and str(_state["id"]) in (_pets.call("owned", player.call("peer_id")) as Array):
		return {"kind": "waystone", "priority": 3, "hold": 1.0, "text": "Você já tem um destes / You already have one", "ok": false}
	var called := str(_pets.get("LIST")[_state["id"]]["name"])
	var fed: Dictionary = _pets.call("treat", _state)
	var director := get_tree().get_first_node_in_group("director")
	if not bool(director.call("can_afford", fed)):
		var lack := str(_pets.call("treat_text", fed)).split(" / ")
		return {"kind": "waystone", "priority": 6, "hold": 1.0, "text": "%s quer %s / %s wants %s" % [called, lack[0], called, lack[1]], "ok": false}
	var gift := str(_pets.call("treat_text", fed, false)).split(" / ")
	return {"kind": "waystone", "priority": 6, "hold": HOLD, "text": "Domar %s · dar %s / Tame %s · give %s" % [called, gift[0], called, gift[1]], "ok": true}


@rpc("any_peer", "call_local", "reliable")
func request_use() -> void:
	if not multiplayer.is_server() or _flee_left > 0.0:
		return
	var peer := maxi(multiplayer.get_remote_sender_id(), 1)
	for player: Node3D in get_tree().get_nodes_in_group("players"):
		if int(player.call("peer_id")) == peer and distance_to(player.global_position) < interaction_radius() + 1.0:
			_pets.call("tame", peer)
			return


func _physics_process(delta: float) -> void:
	if _flee_left > 0.0:
		_flee_left -= delta
		global_position += _flee_way * 9.0 * delta
		global_position.y = WorldTerrain.height_at(global_position.x, global_position.z)
		if _flee_left <= 0.0:
			visible = false
			vanish()
			_pets.call_deferred("gone")
			set_physics_process(false)
		return
	var noise := 0.0
	var who: Node3D
	for player: CharacterBody3D in get_tree().get_nodes_in_group("players"):
		var gap := distance_to(player.global_position)
		var pace := Vector2(player.velocity.x, player.velocity.z).length()
		if gap < ALERT and pace > QUIET:
			var loud := lerpf(0.5, 1.7, 1.0 - gap / ALERT) * minf(pace / 5.0, 1.6)
			if loud > noise:
				noise = loud
				who = player
		if gap < ALERT and who == null:
			who = player
	_alarm = clampf(_alarm + (noise if noise > 0.0 else -0.45) * delta, 0.0, 1.0)
	_mark.visible = _alarm > 0.12
	_mark.text = "!" if _alarm > 0.55 else "?"
	_mark.modulate = Color("#ff6b5e") if _alarm > 0.55 else Color("#ffe08a")
	if who != null and _alarm > 0.2:      # encara quem fez barulho
		var to := who.global_position - global_position
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-delta * 4.0))
	if _alarm >= 1.0 and multiplayer.is_server():
		_pets.call("scare", who.global_position if who != null else global_position + Vector3.BACK)


func flee(from: Vector3) -> void:
	if _flee_left > 0.0:
		return
	_flee_way = global_position - from
	_flee_way.y = 0.0
	_flee_way = _flee_way.normalized() if _flee_way.length() > 0.1 else Vector3.FORWARD
	_flee_left = 1.8
	rotation.y = atan2(-_flee_way.x, -_flee_way.z)
	_mark.visible = false
	_visual.set("ground_speed", 9.0)


func vanish() -> void:
	if is_inside_tree():
		CreatureVisual.smoke(get_tree().current_scene, global_position, _pets.get("LIST")[_state["id"]]["smoke"])

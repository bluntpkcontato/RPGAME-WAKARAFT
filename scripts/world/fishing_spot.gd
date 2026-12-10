extends Node3D
## A fishing spot on a river or pond bank, marked by a small plank jetty and
## rings on the water. With a fishing rod, hold E to cast; when the float
## dips ("!") press E again in time to strike. The cast and the float are
## local to the fisher; the host only checks the rod and pays the fish.

const Fx = preload("res://scripts/combat/fx.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const REACH := 2.0
const ROD := "fishing_rod"

## Direction from the bank toward the water (flat, unit).
var water_dir := Vector3.FORWARD
var water_y := 0.046

var state := "idle"  # idle, wait, bite
var _fisher: Node3D
var _timer := 0.0
var _rest := 0.0
var _stand := Vector3.ZERO
var _bobber: Node3D
var _mark: Label3D
var _rings: MeshInstance3D
var _clock := 0.0
var _rng := RandomNumberGenerator.new()
var _catch_ready := {}  # host: peer -> earliest msec for the next catch


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("fishing_spots")
	_rng.randomize()
	rotation.y = atan2(-water_dir.x, -water_dir.z)
	var plank := LowPoly.material("#7a5233")
	var post := LowPoly.material("#4f3522")
	for i in 4:
		LowPoly.box(self, plank, Vector3(1.3, 0.07, 0.36), Vector3(0, 0.16, -0.2 - float(i) * 0.4))
	for x: float in [-0.55, 0.55]:
		LowPoly.limb(self, post, Vector3(x, -0.3, -1.6), Vector3(x, 0.32, -1.6), 0.07, 0.06, 5)
	_rings = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.42
	ring.outer_radius = 0.5
	ring.rings = 16
	ring.ring_segments = 4
	_rings.mesh = ring
	_rings.material_override = LowPoly.unshaded(Color(0.85, 0.95, 1.0, 0.35))
	_rings.position = Vector3(0, water_y - global_position.y + 0.02, -3.3)
	_rings.scale = Vector3(1, 0.05, 1)
	_rings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rings)


func interaction_radius() -> float:
	return REACH


func distance_to(at: Vector3) -> float:
	return Vector2(global_position.x - at.x, global_position.z - at.z).length()


func interaction_info(player: Node) -> Dictionary:
	var director := get_tree().get_first_node_in_group("director")
	if director == null or not bool(director.call("is_running")) or state != "idle" or _rest > 0.0:
		return {}
	if not bool(director.call("has_gear", int(player.call("peer_id")), ROD)):
		return {"kind": "fish", "priority": 1, "hold": 0.4, "text": "Pescar · requer Vara de Pesca / Fish · requires Fishing Rod", "ok": false}
	return {"kind": "fish", "priority": 1, "hold": 0.4, "text": "Lançar a linha / Cast the line", "ok": true}


## Local: the player's own client starts the cast.
func start_fishing(player: Node3D) -> void:
	if state != "idle" or not player.is_multiplayer_authority():
		return
	_fisher = player
	_stand = player.global_position
	state = "wait"
	_timer = _rng.randf_range(GameData.FISH_BITE_WAIT.x, GameData.FISH_BITE_WAIT.y)
	_bobber = LowPoly.group("Bobber", self)
	_bobber.position = Vector3(_rng.randf_range(-0.6, 0.6), water_y - global_position.y, -3.3)
	var white := LowPoly.material("#f4efe2")
	var red := LowPoly.material("#d8473a")
	LowPoly.loft(_bobber, white, [Vector4(-0.02, 0.05, 0.05, 0), Vector4(0.04, 0.09, 0.09, 0), Vector4(0.08, 0.05, 0.05, 0)], 7)
	LowPoly.loft(_bobber, red, [Vector4(0.08, 0.05, 0.05, 0), Vector4(0.13, 0.06, 0.06, 0), Vector4(0.2, 0.01, 0.01, 0)], 7)
	PixelFx.emit(get_parent(), _bobber.global_position + Vector3(0, 0.1, 0), "water")
	_say("Esperando... / Waiting...", Color("#cfe6ff"))


func _process(delta: float) -> void:
	_clock += delta
	_rest = maxf(0.0, _rest - delta)
	if _rings != null:
		var pulse := fmod(_clock * 0.45, 1.0)
		_rings.scale = Vector3(0.6 + pulse * 1.2, 0.05, 0.6 + pulse * 1.2)
		(_rings.material_override as StandardMaterial3D).albedo_color.a = 0.38 * (1.0 - pulse)
	if state == "idle":
		return
	if not is_instance_valid(_fisher) or _fisher.global_position.distance_to(_stand) > 1.3 or bool(_fisher.get("downed")) \
			or Input.is_action_just_pressed("attack") or Input.is_action_just_pressed("dodge"):
		_end("A linha soltou / Line reeled in", Color("#cfd6dc"))
		return
	_timer -= delta
	match state:
		"wait":
			_bobber.position.y = water_y - global_position.y + sin(_clock * 3.0) * 0.02
			# A nibble or two before the real bite.
			if _timer < 1.2 and fmod(_timer, 0.55) < 0.08:
				_bobber.position.y -= 0.04
			if _timer <= 0.0:
				state = "bite"
				_timer = GameData.FISH_STRIKE_WINDOW
				_bobber.position.y = water_y - global_position.y - 0.12
				PixelFx.emit(get_parent(), _bobber.global_position + Vector3(0, 0.1, 0), "water")
				_mark = Label3D.new()
				_mark.text = "!  E"
				_mark.font_size = 64
				_mark.outline_size = 14
				_mark.modulate = Color("#ffd75e")
				_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				_mark.no_depth_test = true
				_mark.pixel_size = 0.01
				_mark.position = _bobber.position + Vector3(0, 0.8, 0)
				add_child(_mark)
		"bite":
			_bobber.position.y = water_y - global_position.y - 0.12 + sin(_clock * 30.0) * 0.03
			if Input.is_action_just_pressed("interact"):
				rpc_id(1, "request_catch")
				PixelFx.emit(get_parent(), _bobber.global_position + Vector3(0, 0.2, 0), "water")
				_end("", Color.WHITE)
			elif _timer <= 0.0:
				_end("Escapou! / It got away!", Color("#ff9d8a"))


func _end(text: String, color: Color) -> void:
	if not text.is_empty():
		_say(text, color)
	state = "idle"
	_rest = 0.6
	_fisher = null
	if _bobber != null:
		_bobber.queue_free()
		_bobber = null
	if _mark != null:
		_mark.queue_free()
		_mark = null


func _say(text: String, color: Color) -> void:
	if is_instance_valid(_fisher):
		Fx.floating_text(get_parent(), _fisher.global_position + Vector3(0, 2.1, 0), text.get_slice(" / ", 0), color, 28)


## Host: a well-timed strike. Pays one fish (sometimes two) to the stash.
@rpc("any_peer", "call_local", "reliable")
func request_catch() -> void:
	if not multiplayer.is_server():
		return
	var director := get_tree().get_first_node_in_group("director")
	var peer := multiplayer.get_remote_sender_id()
	var player: Node3D = director.call("player_for_peer", peer) if director != null else null
	if player == null or not bool(director.call("is_running")) or not bool(director.call("has_gear", peer, ROD)):
		return
	if distance_to(player.global_position) > REACH + 1.5 or Time.get_ticks_msec() < int(_catch_ready.get(peer, 0)):
		return
	_catch_ready[peer] = Time.get_ticks_msec() + int(GameData.FISH_BITE_WAIT.x * 1000.0)
	var amount := 2 if _rng.randf() < 0.2 else 1
	director.call("add_resource", "raw_fish", amount, player.global_position + Vector3(0, 1.8, 0))
	director.rpc("_fx_loot", global_position + water_dir * 3.0 + Vector3(0, 0.4, 0), "raw_fish")

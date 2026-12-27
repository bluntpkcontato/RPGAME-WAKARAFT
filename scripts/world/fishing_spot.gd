extends Node3D
## A fishing spot on a river or pond bank, marked by a small plank jetty and
## rings on the water. With a fishing rod, hold E to cast; when the float
## dips ("!") press E again in time to strike, then reel it in without
## snapping the line. The timing is local to the fisher; the host only checks the rod and pays the fish.

const Fx = preload("res://scripts/combat/fx.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const VisualSleep = preload("res://scripts/world/visual_sleep.gd")
const REACH := 2.0
const ROD := "fishing_rod"

## Direction from the bank toward the water (flat, unit).
var water_dir := Vector3.FORWARD
var water_y := 0.046

var state := "idle"  # idle, wait, bite, fight
var _fisher: Node3D
var _reel := 0.0
var _timer := 0.0
var _rest := 0.0
var _stand := Vector3.ZERO
var _float_at := Vector3.ZERO
var _panel: CanvasLayer
var _pull_bar: Control
var _strain_bar: Control
var _pulled := 0.0
var _strain := 0.0
var _strength := 1.0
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


## Local: the player's own client starts the cast. A vara, a linha e a boia ficam
## no corpo do herói (fishing_rig.gd), para todos os jogadores verem.
func start_fishing(player: Node3D) -> void:
	if state != "idle" or not player.is_multiplayer_authority():
		return
	_fisher = player
	_stand = player.global_position
	state = "wait"
	_timer = 1.35 + _rng.randf_range(GameData.FISH_BITE_WAIT.x, GameData.FISH_BITE_WAIT.y)
	_float_at = to_global(Vector3(_rng.randf_range(-0.6, 0.6), 0, -3.3))
	_float_at.y = water_y
	player.call("fish", "cast", _float_at)
	_say("Esperando... / Waiting...", Color("#cfe6ff"))


func _process(delta: float) -> void:
	_clock += delta
	_rest = maxf(0.0, _rest - delta)
	if state == "idle":
		if _rings != null and not VisualSleep.can_sleep(self, 4.0):
			var pulse := fmod(_clock * 0.45, 1.0)
			_rings.scale = Vector3(0.6 + pulse * 1.2, 0.05, 0.6 + pulse * 1.2)
			(_rings.material_override as StandardMaterial3D).albedo_color.a = 0.38 * (1.0 - pulse)
		return
	if _rings != null:
		var pulse := fmod(_clock * 0.45, 1.0)
		_rings.scale = Vector3(0.6 + pulse * 1.2, 0.05, 0.6 + pulse * 1.2)
		(_rings.material_override as StandardMaterial3D).albedo_color.a = 0.38 * (1.0 - pulse)
	if not is_instance_valid(_fisher):
		_end("", Color.WHITE)
		return
	if _fisher.global_position.distance_to(_stand) > 0.6 or bool(_fisher.get("downed")) or bool(_fisher.get("swimming")) \
			or Input.is_action_just_pressed("attack") or Input.is_action_just_pressed("dodge") or Input.is_action_just_pressed("guard"):
		_end("A linha soltou / Line reeled in", Color("#cfd6dc"))
		return
	_timer -= delta
	match state:
		"wait":
			if _timer <= 0.0:
				state = "bite"
				_timer = GameData.FISH_STRIKE_WINDOW
				_fisher.call("fish", "bite", _float_at)
				PixelFx.emit(get_parent(), _float_at + Vector3(0, 0.1, 0), "water")
				_mark = Label3D.new()
				_mark.text = "!  E"
				_mark.font_size = 64
				_mark.outline_size = 14
				_mark.modulate = Color("#ffd75e")
				_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				_mark.no_depth_test = true
				_mark.pixel_size = 0.01
				add_child(_mark)
				_mark.global_position = _float_at + Vector3(0, 0.8, 0)
		"bite":
			if Input.is_action_just_pressed("interact"):
				_start_fight()
			elif _timer <= 0.0:
				_end("Escapou! / It got away!", Color("#ff9d8a"))
		"fight":
			_fight(delta)


## Fisgou: segure E para recolher e solte quando a linha ficar vermelha.
func _start_fight() -> void:
	state = "fight"
	_pulled = 0.12
	_strain = 0.3
	_strength = _rng.randf_range(0.8, 1.25)
	_fisher.call("fish", "fight", _float_at)
	if _mark != null:
		_mark.queue_free()
		_mark = null
	_panel = CanvasLayer.new()
	add_child(_panel)
	var plate := Kit.hud_frame()
	plate.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	plate.grow_horizontal = Control.GROW_DIRECTION_BOTH
	plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	plate.offset_top = -190
	plate.offset_bottom = -190
	_panel.add_child(plate)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 330
	box.add_theme_constant_override("separation", 6)
	plate.add_child(box)
	box.add_child(Kit.label("Segure E para puxar · solte se a linha ficar vermelha", UiTheme.FONT_SMALL))
	_pull_bar = Kit.meter(UiTheme.INFO, 14.0, _pulled, "Peixe")
	box.add_child(_pull_bar)
	_strain_bar = Kit.meter(UiTheme.OK, 14.0, _strain, "Linha")
	box.add_child(_strain_bar)


func _fight(delta: float) -> void:
	# O peixe arranca de tempos em tempos: nessa hora puxar cansa bem mais a linha.
	var rush := maxf(0.0, sin(_clock * 2.4 * _strength)) * 0.45
	if Input.is_action_pressed("interact"):
		_reel -= delta
		if _reel <= 0.0:
			_reel = 0.42
			_sound("fish_reel", _fisher.global_position)
		_pulled += delta * 0.36 / _strength
		_strain += delta * (0.34 + rush) * _strength
	else:
		_pulled -= delta * 0.07 * _strength
		_strain -= delta * 0.62
	_pulled = clampf(_pulled, 0.0, 1.0)
	_strain = clampf(_strain, 0.0, 1.0)
	_pull_bar.value = _pulled
	_strain_bar.value = _strain
	_strain_bar.color = UiTheme.DANGER if _strain > 0.72 else (UiTheme.WARN if _strain > 0.5 else UiTheme.OK)
	if _pulled >= 1.0:
		rpc_id(1, "request_catch")
		PixelFx.emit(get_parent(), _float_at + Vector3(0, 0.2, 0), "water")
		_fisher.call("fish", "land", _float_at)
		_end("Pegou! / Got it!", Color("#bfe6a0"), true)
	elif _strain >= 1.0:
		_sound("line_snap", _fisher.global_position)
		_end("A linha arrebentou! / The line snapped!", Color("#ff9d8a"))
	elif _pulled <= 0.0:
		_end("Escapou! / It got away!", Color("#ff9d8a"))


func _end(text: String, color: Color, caught := false) -> void:
	if not text.is_empty():
		_say(text, color)
	if is_instance_valid(_fisher) and not caught:
		_fisher.call("fish", "lost", _float_at)
	state = "idle"
	_rest = 1.4
	_fisher = null
	if _panel != null:
		_panel.queue_free()
		_panel = null
	if _mark != null:
		_mark.queue_free()
		_mark = null


func _sound(key: String, at: Vector3) -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("play_3d", key, at, 20.0)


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
	var amount := 2 if _rng.randf() < 0.08 else 1
	director.call("add_resource", "raw_fish", amount, player.global_position + Vector3(0, 1.8, 0))
	director.rpc("_fx_loot", global_position + water_dir * 3.0 + Vector3(0, 0.4, 0), "raw_fish")

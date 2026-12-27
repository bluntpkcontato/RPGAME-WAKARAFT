extends Node3D
class_name IsometricCamera
## Isometric real-time camera (one fixed view, no camera modes):
##  - Fixed 45° diagonal and a fixed downward pitch with a narrow lens, so the
##    picture reads almost orthographic and every fight is read the same way.
##  - The game keeps a hidden cursor inside the window and the HUD draws a
##    reticle on it; the hero aims at whatever is under it (ground, ledge,
##    enemy). WASD moves relative to the screen. The mouse wheel zooms.
##  - Menus and the backpack hand the system cursor back.

const CaveMaps = preload("res://scripts/world/cave_maps.gd")

@export_node_path("Node3D") var target_path: NodePath
@export var offset := Vector3(10.0, 12.0, 10.0)
@export var focus_offset := Vector3(0.0, 1.0, 0.0)
@export_range(1.0, 20.0, 0.5) var follow_speed: float = 11.0
@export_group("Isometric view / Vista isométrica")
## Downward pitch of the view, in degrees from horizontal (fixed).
@export_range(35.0, 70.0, 1.0) var topdown_pitch_deg := 45.0
## Narrow lens: almost no perspective, like an isometric picture.
@export var topdown_fov := 30.0
## Camera distance from the hero (the wheel changes it).
## 22 m (era 29): o herói tinha ~100 px e a customização sumia. A roda chega a 10 m,
## onde cabelo, roupa e pele se leem bem.
@export var exploration_size := 22.0
@export var min_zoom_size := 7.0
## Vitrine: abaixo de close_start_size a câmera desce até close_pitch_deg e mira o peito,
## para ver de frente o que foi customizado (rosto, olhos, roupa); o nome some.
@export var close_start_size := 15.0
@export_range(10.0, 45.0, 1.0) var close_pitch_deg := 24.0
@export var close_focus_height := 0.15
@export var max_zoom_size := 46.0
## Distance used inside the cave (closer, so the walls do not fill the screen).
@export var cave_size := 27.0
## How far (world units) the view leans toward the mouse cursor.
@export_range(0.0, 6.0, 0.1) var cursor_lean := 1.6
## Keep the game's hidden aiming cursor (reticle) inside the window. Off = the
## normal system cursor (it still aims at what it points at).
@export var capture_mouse_topdown := true
@export_range(0.0, 2.5, 0.05) var look_ahead_distance := 1.25
@onready var _view: Camera3D = $Camera3D

@export_group("Bounds / Limites")
@export var use_bounds: bool = true
@export var bounds_min := Vector2(-12.0, -12.0)
@export var bounds_max := Vector2(12.0, 12.0)

@export_group("Shake / Tremor")
@export var shake_amount := 0.3      # metros no zoom normal; cresce com a distância para tremer igual na tela
@export var shake_decay := 2.2

const KICK_RATE := 26.0      # mola do tranco: vai em ~40 ms e volta com um leve passar do ponto
const KICK_DAMP := 0.55

const ZOOM_STEP := 2.5

var _target: Node3D
var _focus_position := Vector3.ZERO
var _look_ahead := Vector3.ZERO
var _trauma := 0.0
var _shake_time := 0.0
var _user_zoom := 0.0
var _zoom_punch := 0.0
var _zoom_now := 0.0
var _kick := Vector3.ZERO
var _kick_speed := Vector3.ZERO
var _topdown_dist := 29.0
## Vista do castelo: na subida real a câmera recua e desce um pouco, para as torres caberem na
## tela. Só quando a pessoa não escolheu o próprio zoom, e nunca com inimigo travado na mira.
@export var vista_size := 36.0
@export var vista_pitch_deg := 34.0
var _vista := 0.0
var _mount_zoom := 0.0
var _window_focused := true
var _hud_cache: Node   # GameHud guardado: procurar na cena toda a cada quadro custava ~5 ms


func _ready() -> void:
	var foliage_interaction := Node.new()
	foliage_interaction.set_script(preload("res://scripts/world/foliage_interaction.gd"))
	foliage_interaction.name = "FoliageInteraction"
	add_child(foliage_interaction)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_to_group("game_camera")
	_topdown_dist = exploration_size
	_view.projection = Camera3D.PROJECTION_PERSPECTIVE
	_view.fov = topdown_fov

	if not target_path.is_empty():
		var resolved_target := get_node_or_null(target_path) as Node3D
		if resolved_target == null:
			push_error("IsometricCamera: target_path does not point to a Node3D.")
			return
		set_target(resolved_target, true)
	else:
		_focus_position = focus_offset
		_apply_rig_transform()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_window_focused = false
		_release_mouse()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_window_focused = true


func set_target(new_target: Node3D, snap: bool = false) -> void:
	_target = new_target
	if not is_instance_valid(_target):
		RenderingServer.global_shader_parameter_set(&"occlusion_focus", Vector3(0, -100, 0))
		for key: StringName in THREAT_KEYS:
			RenderingServer.global_shader_parameter_set(key, Vector4(0, -100, 0, 0))
		_release_mouse()
		return

	if snap:
		_look_ahead = Vector3.ZERO
		_focus_position = _get_desired_focus_position(false)
		_topdown_dist = _user_zoom if _user_zoom > 0.0 else exploration_size
		_apply_rig_transform()


## The game's hidden aiming cursor is active: the reticle follows the mouse
## and the hero aims at what is under it.
func is_topdown_aiming() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CONFINED


## Whether the game (not the system cursor) owns the mouse right now.
static func game_owns_mouse() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CONFINED


## Flat direction the view points to (up on the screen).
func view_forward() -> Vector3:
	var fwd := -_view.global_basis.z
	fwd.y = 0.0
	return fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD


func _should_capture_mouse() -> bool:
	if not capture_mouse_topdown or not _window_focused:
		return false
	if DisplayServer.get_name() == "headless":
		return false
	if not NetworkManager.is_session_active():
		return false
	if not is_instance_valid(_target) or not (_target is PlayerController):
		return false
	var p := _target as PlayerController
	if p.downed or p.inventory_open or p.building:
		return false
	if not is_instance_valid(_hud_cache) and get_tree().current_scene != null:
		_hud_cache = get_tree().current_scene.find_child("GameHud", true, false)
	var hud := _hud_cache if is_instance_valid(_hud_cache) else null
	if hud != null:
		if hud.has_method("is_menu_open") and bool(hud.call("is_menu_open")):
			return false
		for child_name: String in ["Inventory", "CraftMenu", "QuestBoard", "Talents"]:
			var node := hud.get_node_or_null(child_name)
			if node != null and ((node is Control and (node as Control).visible) or node.get("active") == true):
				return false
	return true


func _release_mouse() -> void:
	if game_owns_mouse():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


const THREAT_KEYS := [&"threat_0", &"threat_1", &"threat_2", &"threat_3"]
## Enemies closer than this (m) to the hero count as "in combat" for see-through canopies.
const THREAT_RANGE := 16.0


## During combat the canopy opens over the nearest enemies, exactly as it does over
## the hero (shaders/threat_fade.gdshaderinc), so a monster is never hidden by a tree.
func _update_threat_focus(hero_origin: Vector3) -> void:
	var found: Array[Vector4] = []
	var candidates: Array = []
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Node3D
		if enemy == null or not is_instance_valid(enemy) or not enemy.is_inside_tree():
			continue
		if enemy.has_method("is_alive") and not bool(enemy.call("is_alive")):
			continue
		var pos := enemy.global_position
		var dist := Vector2(pos.x - hero_origin.x, pos.z - hero_origin.z).length()
		if dist <= THREAT_RANGE:
			candidates.append([dist, pos, maxf(enemy.scale.y, 1.0)])
	candidates.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in mini(candidates.size(), THREAT_KEYS.size()):
		var entry: Array = candidates[i]
		var pos: Vector3 = entry[1]
		# Bigger monsters (troll) get a bigger hole.
		found.append(Vector4(pos.x, pos.y + 1.0, pos.z, 2.3 * minf(float(entry[2]), 1.6)))
	for i in THREAT_KEYS.size():
		RenderingServer.global_shader_parameter_set(THREAT_KEYS[i], found[i] if i < found.size() else Vector4(0, -100, 0, 0))


func _input(event: InputEvent) -> void:
	if not is_instance_valid(_target) or not (_target is PlayerController):
		return
	var p := _target as PlayerController
	# With the game's aiming cursor the wheel zooms first; with the system
	# cursor (menus) it waits for the UI (_unhandled_input), so lists scroll.
	if game_owns_mouse() and not p.building and not p.inventory_open and _zoom_input(event):
		get_viewport().set_input_as_handled()


## Mouse wheel zoom; true when the event was used (consumed).
func _zoom_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var step := -ZOOM_STEP if mb.button_index == MOUSE_BUTTON_WHEEL_UP else ZOOM_STEP
			_user_zoom = clampf((exploration_size if _user_zoom <= 0.0 else _user_zoom) + step, min_zoom_size, max_zoom_size)
			return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(_target) or not (_target is PlayerController):
		return
	var p := _target as PlayerController
	if p.building or p.inventory_open or p.downed:
		return
	# Clicking back into the world hands the mouse back to the game.
	if capture_mouse_topdown and not game_owns_mouse():
		if event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			if _should_capture_mouse():
				Input.mouse_mode = Input.MOUSE_MODE_CONFINED
				get_viewport().set_input_as_handled()
				return
	if not game_owns_mouse() and _zoom_input(event):
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_instance_valid(_target):
		_release_mouse()
		return

	# Sync the aiming cursor with menus / window focus / headless tests.
	if _should_capture_mouse():
		if Input.mouse_mode != Input.MOUSE_MODE_CONFINED:
			Input.mouse_mode = Input.MOUSE_MODE_CONFINED
	else:
		_release_mouse()

	# Canopies dither away around the local player (shaders/foliage_fade.gdshader).
	var hero_origin := _target.get_global_transform_interpolated().origin
	RenderingServer.global_shader_parameter_set(&"occlusion_focus", hero_origin + Vector3(0, 0.9, 0))
	_update_threat_focus(hero_origin)

	var combat_locked := false
	var mount_extra_zoom := 0.0
	if _target is PlayerController:
		var p := _target as PlayerController
		var motion := Vector3(p.velocity.x, 0, p.velocity.z)
		var riding := not p.mount.is_empty()
		var gallop := clampf(p.mount_gallop, 0.0, 1.25) if riding else 0.0
		var lead_reach := look_ahead_distance
		if riding:
			lead_reach *= 2.35 if p.flying else lerpf(1.55, 2.25, clampf(gallop, 0.0, 1.0))
			if _user_zoom <= 0.0:
				mount_extra_zoom = (3.8 if p.flying else 1.2) + 1.8 * clampf(gallop, 0.0, 1.0)
			else:
				mount_extra_zoom = 1.4 * clampf(gallop, 0.0, 1.0)
		var lead_ref := maxf(p.move_speed * (1.45 if riding else 1.0), 0.01)
		var desired_lead := (motion / lead_ref).limit_length() * lead_reach
		var locked: Node3D = p.get("locked_target")
		if is_instance_valid(locked) and locked.call("is_alive"):
			combat_locked = true
			var to_enemy := locked.global_position - p.global_position
			to_enemy.y = 0.0
			desired_lead += (to_enemy * 0.22).limit_length(3.2)
		# The view leans toward the cursor, except while a menu is open.
		if not combat_locked and not p.building:
			desired_lead += _cursor_lean_offset()
		_look_ahead = _look_ahead.lerp(desired_lead, 1.0 - exp(-delta * 4.0))

	_zoom_punch = lerpf(_zoom_punch, 0.0, 1.0 - exp(-delta * 9.0))
	var desired_focus := _get_desired_focus_position(true)
	# Descer ou subir de uma caverna é um salto: a câmera vai junto, sem deslizar.
	if _focus_position.distance_to(desired_focus) > 60.0:
		_focus_position = desired_focus
	_focus_position = _focus_position.lerp(desired_focus, 1.0 - exp(-follow_speed * delta))

	_view.projection = Camera3D.PROJECTION_PERSPECTIVE
	_view.fov = lerpf(_view.fov, topdown_fov, 1.0 - exp(-delta * 8.0))
	var in_cave := CaveMaps.is_underground(desired_focus)
	var base_size := _user_zoom if _user_zoom > 0.0 else exploration_size
	_mount_zoom = lerpf(_mount_zoom, 0.0 if (in_cave or combat_locked) else mount_extra_zoom, 1.0 - exp(-delta * 2.8))
	var desired_size := (minf(base_size, cave_size) if in_cave else (base_size * 0.92 if combat_locked else base_size + _mount_zoom))
	var castle := get_tree().get_first_node_in_group("castle")
	var open := 0.0
	if castle != null and _user_zoom <= 0.0 and not combat_locked and not in_cave and is_instance_valid(_target):
		open = float(castle.call("vista", _target.global_position))
	_vista = lerpf(_vista, open, 1.0 - exp(-delta * 1.8))
	desired_size = lerpf(desired_size, vista_size, _vista)
	_topdown_dist = lerpf(_topdown_dist, clampf(desired_size, min_zoom_size * 0.8, max_zoom_size), 1.0 - exp(-delta * 4.5))

	_trauma = maxf(0.0, _trauma - shake_decay * delta)
	_shake_time += delta
	_zoom_now = lerpf(_zoom_now, _zoom_punch, 1.0 - exp(-delta * 40.0))
	_tick_kick(delta)
	_apply_rig_transform()
	_fit_sun_shadow()


## A sombra do sol vai só até onde a câmera enxerga chão. Ia sempre até 75 m, em duas camadas, e no
## zoom normal a segunda (metade do custo) cobria só o que fica fora da tela.
const SHADOW_STEP := 4.0      # muda aos saltos: a cada centímetro a borda da sombra tremeria
const SHADOW_DROP := 8.0      # chão até tantos metros abaixo do herói ainda recebe sombra
var _sun: DirectionalLight3D

func _fit_sun_shadow() -> void:
	if not is_instance_valid(_sun):
		_sun = get_node_or_null("../Sun") as DirectionalLight3D
		if _sun == null:
			return
	var half := deg_to_rad(_view.fov * 0.5)
	var lowest := maxf(deg_to_rad(current_pitch_deg()) - half, deg_to_rad(8.0))
	var height := _topdown_dist * sin(deg_to_rad(current_pitch_deg())) + SHADOW_DROP
	var reach := minf(height / sin(lowest) * cos(half) / 0.9, 110.0)
	reach = ceilf(reach / SHADOW_STEP) * SHADOW_STEP
	# encolhe só com folga de um passo, para não ficar indo e voltando na beira
	if reach > _sun.directional_shadow_max_distance or reach < _sun.directional_shadow_max_distance - SHADOW_STEP:
		_sun.directional_shadow_max_distance = reach


## Downward pitch of the view right now, in degrees.
func current_pitch_deg() -> float:
	return lerpf(lerpf(topdown_pitch_deg, vista_pitch_deg, _vista), close_pitch_deg, _close_amount())


## 0 na distância normal, 1 no zoom mais perto (vitrine).
func _close_amount() -> float:
	return smoothstep(close_start_size, min_zoom_size, _topdown_dist)


## Local-only screen shake (0..1). Call with get_tree().call_group("game_camera", "shake", x).
func shake(strength: float) -> void:
	if not RenderQuality.screen_shake:
		return
	_trauma = clampf(maxf(_trauma, strength), 0.0, 1.0)


## Tranco num sentido do mundo (o do golpe). `reach` = metros no zoom normal. Vários acertos no
## mesmo instante não somam: vale o mais forte.
func kick(way: Vector3, reach: float) -> void:
	if not RenderQuality.screen_shake or way.length_squared() < 0.001:
		return
	var push := way.normalized() * reach * KICK_RATE * 1.92      # 1,92: a mola chega a `reach`
	_kick_speed = (_kick_speed + push).limit_length(maxf(_kick_speed.length(), push.length()))


func _tick_kick(delta: float) -> void:
	if _kick == Vector3.ZERO and _kick_speed == Vector3.ZERO:
		return
	var left := minf(delta, 0.1)
	while left > 0.0:      # passos curtos: a mola fica igual a 30 ou a 120 quadros
		var step := minf(left, 0.004)
		left -= step
		_kick_speed += (-_kick * KICK_RATE * KICK_RATE - _kick_speed * 2.0 * KICK_DAMP * KICK_RATE) * step
		_kick += _kick_speed * step
	if _kick.length() < 0.001 and _kick_speed.length() < 0.02:
		_kick = Vector3.ZERO
		_kick_speed = Vector3.ZERO


## Brief elastic zoom-in pulse for dodges / heavy hits.
func punch_zoom(amount := 0.55) -> void:
	if not RenderQuality.screen_shake:
		return
	_zoom_punch = maxf(_zoom_punch, clampf(amount, 0.0, 2.0))


## Resets the zoom back to default.
func reset_zoom() -> void:
	_user_zoom = 0.0


## Screen-space cursor offset turned into a flat world lean, so the view
## shows more of where the hero aims (stable: it does not chase itself).
func _cursor_lean_offset() -> Vector3:
	if cursor_lean <= 0.0 or not _window_focused or DisplayServer.get_name() == "headless":
		return Vector3.ZERO
	var vp := get_viewport()
	var rect := vp.get_visible_rect()
	if rect.size.x < 1.0 or rect.size.y < 1.0:
		return Vector3.ZERO
	var mouse := vp.get_mouse_position()
	if not rect.has_point(mouse):
		return Vector3.ZERO
	var n := (mouse - rect.size * 0.5) / (rect.size * 0.5)
	n.x *= rect.size.x / rect.size.y
	n = n.limit_length(1.0)
	# Dead zone around the hero so small mouse moves do not sway the view.
	var strength := smoothstep(0.18, 1.0, n.length())
	if strength <= 0.0:
		return Vector3.ZERO
	var right := _view.global_basis.x
	right.y = 0.0
	var fwd := -_view.global_basis.z
	fwd.y = 0.0
	var world := right.normalized() * n.x - fwd.normalized() * n.y
	return world.normalized() * strength * cursor_lean


func _get_desired_focus_position(use_interpolated: bool = true) -> Vector3:
	var target_origin := (
		_target.get_global_transform_interpolated().origin
		if use_interpolated
		else _target.global_position
	)
	var focus := target_origin + focus_offset + _look_ahead
	if _target is PlayerController:
		focus.y = _target.camera_ground_height + focus_offset.y
	if use_bounds and not CaveMaps.is_underground(focus) and not WorldTerrain.Desert.holds(focus.x) and focus.z > WorldTerrain.SnowMap.EDGE_Z:
		# Mar adentro o limite lateral abre aos poucos: quem nada para longe continua no centro.
		var open_sea := clampf((focus.z - 340.0) * 6.0, 0.0, 600.0)
		focus.x = clampf(focus.x, bounds_min.x - open_sea, bounds_max.x + open_sea)
		focus.z = clampf(focus.z, bounds_min.y, bounds_max.y)
	return focus


func _apply_rig_transform() -> void:
	# Fixed 45° diagonal at a fixed pitch.
	var pitch := deg_to_rad(current_pitch_deg())
	var far := _topdown_dist / exploration_size
	var dist := _topdown_dist - _zoom_now * far
	var flat_dir := Vector3(offset.x, 0.0, offset.z).normalized()
	var dir := (flat_dir * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
	var close := _close_amount()
	var aim := _focus_position + Vector3.UP * close_focus_height * close
	global_position = aim + dir * dist
	look_at(aim, Vector3.UP)
	# de perto o nome flutuante cobria o próprio herói
	var tag: Variant = _target.get("name_label") if is_instance_valid(_target) else null
	if tag is Node3D:
		(tag as Node3D).visible = close < 0.35

	global_position += _kick * far
	if _trauma > 0.0:
		var power := pow(_trauma, 1.6) * shake_amount * far
		var jitter := Vector2(sin(_shake_time * 71.0) + sin(_shake_time * 37.0) * 0.5, cos(_shake_time * 63.0) + sin(_shake_time * 29.0) * 0.5) * 0.67
		global_position += global_basis.x * jitter.x * power + global_basis.y * jitter.y * power

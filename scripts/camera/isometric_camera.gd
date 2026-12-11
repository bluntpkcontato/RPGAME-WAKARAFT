extends Node3D
class_name IsometricCamera
## Dual-mode RPG Camera Rig:
##  - Top-down ARPG (default — Diablo / Minecraft Dungeons framing): high
##    perspective view; the game keeps a hidden cursor inside the window and
##    the HUD draws a reticle on it. The hero faces and attacks whatever is
##    under the reticle (ground, ledge, enemy). Drag with the middle mouse
##    button to turn (left/right) and tilt (up/down) the view, `,` / `.` turn
##    it by 45°, scroll zooms. Hold Alt for the normal cursor (UI, walk to it).
##  - Action 3rd-Person Orbit (toggle with V — Black Desert / Aion 2 style):
##    Mouse is captured during gameplay; moving the mouse orbits 360° yaw + pitch
##    around the hero, W runs where the camera looks, Scroll zooms in/out,
##    holding Alt (or opening any menu/inventory/build mode) releases the cursor.

@export_node_path("Node3D") var target_path: NodePath
@export var action_camera := false
@export var offset := Vector3(10.0, 12.0, 10.0)
@export var focus_offset := Vector3(0.0, 1.0, 0.0)
@export_range(1.0, 20.0, 0.5) var follow_speed: float = 11.0
@export_group("Top-down ARPG / Câmera Diablo")
## Downward pitch of the top-down camera, in degrees from horizontal.
@export_range(35.0, 80.0, 1.0) var topdown_pitch_deg := 48.0
@export var topdown_fov := 40.0
## Camera distance from the hero (scroll changes it).
@export var exploration_size := 21.5
@export var min_zoom_size := 13.5
@export var max_zoom_size := 34.0
## How far (world units) the view leans toward the mouse cursor.
@export_range(0.0, 6.0, 0.1) var cursor_lean := 1.6
## Top-down view keeps the game's hidden aiming cursor (reticle) inside the
## window. Off = the normal system cursor (still aims at what it points at).
@export var capture_mouse_topdown := true
## Middle-drag: view turn per pixel (radians) and tilt per pixel (degrees).
@export var drag_turn_speed := 0.0055
@export var drag_tilt_speed := 0.09
## Mouse up/down tilt range around topdown_pitch_deg, in degrees.
@export var topdown_tilt_range := Vector2(-26.0, 22.0)
## Distance multiplier at the lowest tilt (the view closes in as it drops).
@export_range(0.4, 1.0, 0.05) var low_tilt_distance := 0.62
@export_range(0.0, 2.5, 0.05) var look_ahead_distance := 1.25
@export_group("Build view / Vista de obra")
## While the build mode (B) is open the view eases into a high site view that
## shows the hero and the whole build reach, then back to the player's own
## tilt and zoom (which it never changes).
@export_range(40.0, 82.0, 1.0) var build_pitch_deg := 67.0
@export var build_distance := 30.0
## The site view slides the hero this far toward the top of the screen, so the
## build bar at the bottom covers less of the reach.
@export_range(0.0, 5.0, 0.1) var build_screen_lift := 2.8
@export_group("Action 3rd-Person / Câmera Action")
@export var mouse_sensitivity := 0.0026
@export var action_distance := 4.8
@export var action_min_distance := 3.0
@export var action_max_distance := 11.5
@export var action_fov := 58.0
@export var shoulder_height := 1.56
## How far the shoulder camera looks up (degrees above level): enough to aim
## at a ledge, a mesa top or a flier, like in any third-person shooter.
@export_range(10.0, 70.0, 1.0) var action_look_up_deg := 50.0
## Above this pitch the shoulder camera rotates in place instead of moving lower.
const ACTION_SEAT_MAX_DEG := 4.0
## Over-the-shoulder right-offset scale (1.0 = 0.66m close, tapering to 0.22m far)
## so the hero stands left of centre with clean sightlines and minimal aim parallax.
@export_range(0.0, 0.4, 0.01) var shoulder_side := 0.16
@onready var _view: Camera3D = $Camera3D

@export_group("Bounds / Limites")
@export var use_bounds: bool = true
@export var bounds_min := Vector2(-12.0, -12.0)
@export var bounds_max := Vector2(12.0, 12.0)

@export_group("Shake / Tremor")
@export var shake_amount := 0.22
@export var shake_decay := 3.2

var _target: Node3D
var _focus_position := Vector3.ZERO
var _look_ahead := Vector3.ZERO
var _trauma := 0.0
var _shake_time := 0.0
# Isometric orbit/zoom state
var _orbit_yaw := 0.0
var _target_orbit_yaw := 0.0
var _user_zoom := 0.0
var _zoom_punch := 0.0
var _topdown_dist := 23.0
var _tilt_deg := 0.0
var _dragging_orbit := false
## Pixels the last middle-button drag moved (the player tells a click, which
## cycles the target, from a camera drag).
var last_orbit_drag := 0.0
# Action 3rd-person orbit state (yaw around Y, pitch downward negative)
var _action_yaw := 0.78
var _action_pitch := -0.18
var _action_dist := 4.8
var _target_action_dist := 4.8
var _current_action_dist := 4.8
var _mouse_idle_timer := 0.0
## 0 = the player's view, 1 = the site view of the build mode (eased).
var _build_view := 0.0
var _was_building := false
var _action_before_build := false
var _window_focused := true


func _ready() -> void:
	var foliage_interaction := Node.new()
	foliage_interaction.set_script(preload("res://scripts/world/foliage_interaction.gd"))
	foliage_interaction.name = "FoliageInteraction"
	add_child(foliage_interaction)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_to_group("game_camera")
	_action_dist = action_distance
	_topdown_dist = exploration_size
	_target_action_dist = action_distance
	_current_action_dist = action_distance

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
		_release_mouse()
		return

	if snap:
		_look_ahead = Vector3.ZERO
		_focus_position = _get_desired_focus_position(false)
		_current_action_dist = _target_action_dist
		_apply_rig_transform()


func set_action_camera(enabled: bool) -> void:
	var changed := action_camera != enabled
	if changed and enabled and not _action_before_build and is_instance_valid(_target):
		# Align over-the-shoulder yaw cleanly behind where the hero/camera was looking.
		var fwd := Vector3.ZERO
		if _target is PlayerController:
			var vr := _target.get_node_or_null("VisualRoot") as Node3D
			if vr != null:
				fwd = -vr.global_basis.z
		if fwd.length_squared() < 0.0001 and is_instance_valid(_view):
			fwd = -_view.global_basis.z
		fwd.y = 0.0
		if fwd.length_squared() > 0.0001:
			fwd = fwd.normalized()
			_action_yaw = atan2(-fwd.x, -fwd.z)
		_action_pitch = clampf(_action_pitch, deg_to_rad(-28.0), deg_to_rad(12.0))
	action_camera = enabled
	if not action_camera:
		_release_mouse()
	_apply_rig_transform()


func is_action_camera() -> bool:
	return action_camera


func is_action_captured() -> bool:
	return action_camera and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


## Top-down view with the mouse captured (legacy steering; no longer used by
## the top-down view, kept for callers that check it).
func is_topdown_captured() -> bool:
	return not action_camera and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


## Top-down view with the game's hidden aiming cursor: the reticle follows the
## mouse and the hero aims at what is under it.
func is_topdown_aiming() -> bool:
	return not action_camera and Input.mouse_mode == Input.MOUSE_MODE_CONFINED_HIDDEN


## Whether the game (not the system cursor) owns the mouse right now.
static func game_owns_mouse() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or Input.mouse_mode == Input.MOUSE_MODE_CONFINED_HIDDEN


## Mouse mode while playing: captured orbit for the 3rd-person camera, a
## hidden cursor confined to the window for top-down aiming.
func _playing_mouse_mode() -> Input.MouseMode:
	return Input.MOUSE_MODE_CAPTURED if action_camera else Input.MOUSE_MODE_CONFINED_HIDDEN


## Flat direction the view points to (where W runs and attacks go).
func view_forward() -> Vector3:
	var fwd := -_view.global_basis.z
	fwd.y = 0.0
	return fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD


func _capture_enabled() -> bool:
	return action_camera or capture_mouse_topdown


func _should_capture_mouse() -> bool:
	if not _capture_enabled() or not _window_focused:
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
	if Input.is_key_pressed(KEY_ALT):
		return false
	var hud := get_tree().current_scene.find_child("GameHud", true, false) if get_tree().current_scene != null else null
	if hud != null:
		if hud.has_method("is_menu_open") and bool(hud.call("is_menu_open")):
			return false
		for child_name: String in ["Inventory", "CraftMenu", "Talents", "BuildMode"]:
			var node := hud.get_node_or_null(child_name)
			if node != null and ((node is Control and (node as Control).visible) or node.get("active") == true):
				return false
	return true


func _release_mouse() -> void:
	if game_owns_mouse():
		_dragging_orbit = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	if not is_instance_valid(_target) or not (_target is PlayerController):
		return
	var p := _target as PlayerController
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_V and not p.inventory_open and not p.building:
			var focus_owner := get_viewport().gui_get_focus_owner()
			if not (focus_owner is LineEdit or focus_owner is TextEdit):
				set_action_camera(not action_camera)
				get_viewport().set_input_as_handled()
				return

	# Top-down view: the mouse moves the reticle freely (the hero aims at it).
	# The middle button dragged turns and tilts the view, `,` / `.` turn it by
	# 45° and the wheel zooms. With the game's aiming cursor this runs first;
	# with the system cursor (Alt, menus) it waits for the UI (_unhandled_input),
	# so the wheel still scrolls lists.
	if not action_camera:
		if game_owns_mouse() and not p.building and not p.inventory_open and _topdown_view_input(event):
			get_viewport().set_input_as_handled()
		return

	# Captured 3rd-person mouse look (screen_relative = resolution-independent!)
	if action_camera and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			var rel := mm.screen_relative if not mm.screen_relative.is_zero_approx() else mm.relative
			_action_yaw -= rel.x * mouse_sensitivity
			_action_pitch = clampf(_action_pitch - rel.y * mouse_sensitivity, deg_to_rad(-55.0), deg_to_rad(action_look_up_deg))
			_mouse_idle_timer = 0.0
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.pressed:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				_target_action_dist = clampf(_target_action_dist - 0.75, action_min_distance, action_max_distance)
				get_viewport().set_input_as_handled()
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_target_action_dist = clampf(_target_action_dist + 0.75, action_min_distance, action_max_distance)
				get_viewport().set_input_as_handled()


## Top-down camera controls; true when the event was used (consumed).
func _topdown_view_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			# Not consumed: the player still sees the release (a plain click
			# cycles the locked target).
			_dragging_orbit = mb.pressed
			if mb.pressed:
				last_orbit_drag = 0.0
			return false
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var step := -2.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 2.0
			_user_zoom = clampf((exploration_size if _user_zoom <= 0.0 else _user_zoom) + step, min_zoom_size, max_zoom_size)
			return true
	elif event is InputEventMouseMotion and _dragging_orbit:
		var mm := event as InputEventMouseMotion
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			_dragging_orbit = false
			return false
		var rel := mm.screen_relative if not mm.screen_relative.is_zero_approx() else mm.relative
		last_orbit_drag += rel.length()
		_target_orbit_yaw -= rel.x * drag_turn_speed
		_tilt_deg = clampf(_tilt_deg + rel.y * drag_tilt_speed, topdown_tilt_range.x, topdown_tilt_range.y)
		_mouse_idle_timer = 0.0
		return true
	elif event is InputEventKey and event.pressed and not event.echo:
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner is LineEdit or focus_owner is TextEdit:
			return false
		if event.keycode == KEY_COMMA:
			_target_orbit_yaw += PI * 0.25
			return true
		if event.keycode == KEY_PERIOD:
			_target_orbit_yaw -= PI * 0.25
			return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(_target) or not (_target is PlayerController):
		return
	var p := _target as PlayerController
	if p.building or p.inventory_open or p.downed:
		_dragging_orbit = false
		return
	# Clicking back into the world hands the mouse back to the game.
	if _capture_enabled() and not game_owns_mouse() and not Input.is_key_pressed(KEY_ALT):
		if event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			if _should_capture_mouse():
				Input.mouse_mode = _playing_mouse_mode()
				get_viewport().set_input_as_handled()
				return
	if not action_camera and not game_owns_mouse() and _topdown_view_input(event):
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_instance_valid(_target):
		_release_mouse()
		return

	# Sync mouse capture state cleanly with menus / Alt key / headless tests.
	if _should_capture_mouse():
		var wanted := _playing_mouse_mode()
		if Input.mouse_mode != wanted:
			Input.mouse_mode = wanted
	else:
		_release_mouse()

	# Canopies dither away around the local player (shaders/foliage_fade.gdshader).
	var hero_origin := _target.get_global_transform_interpolated().origin
	RenderingServer.global_shader_parameter_set(&"occlusion_focus", hero_origin + Vector3(0, 0.9, 0))

	_mouse_idle_timer += delta
	_update_build_view(delta)
	var combat_locked := false
	if _target is PlayerController:
		var motion := Vector3(_target.velocity.x, 0, _target.velocity.z)
		var desired_lead := (motion / maxf(_target.move_speed, 0.01)).limit_length() * (0.45 if action_camera else look_ahead_distance)
		var locked: Node3D = _target.get("locked_target")
		if is_instance_valid(locked) and locked.call("is_alive"):
			combat_locked = true
			var to_enemy := locked.global_position - _target.global_position
			to_enemy.y = 0.0
			if not action_camera:
				desired_lead += (to_enemy * 0.22).limit_length(3.2)
			elif _mouse_idle_timer > 0.25 and to_enemy.length_squared() > 0.5:
				# Gentle soft-assist yaw toward locked target when mouse isn't actively turning
				var target_yaw := atan2(to_enemy.x, to_enemy.z) + PI
				_action_yaw = lerp_angle(_action_yaw, target_yaw, 1.0 - exp(-delta * 2.8))
		# The view leans toward the cursor, except while placing a building
		# (the piece would run away from the cursor) or dragging the view.
		if not action_camera and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not combat_locked \
				and not _target.building and not _dragging_orbit:
			desired_lead += _cursor_lean_offset()
		_look_ahead = _look_ahead.lerp(desired_lead, 1.0 - exp(-delta * 4.0))

	_orbit_yaw = lerp_angle(_orbit_yaw, _target_orbit_yaw, 1.0 - exp(-delta * 10.0))
	_zoom_punch = lerpf(_zoom_punch, 0.0, 1.0 - exp(-delta * 9.0))
	var desired_focus := _get_desired_focus_position(true)
	var smoothing := 1.0 - exp(-(16.0 if action_camera else follow_speed) * delta)
	_focus_position = _focus_position.lerp(desired_focus, smoothing)

	if action_camera:
		_view.projection = Camera3D.PROJECTION_PERSPECTIVE
		_view.fov = lerpf(_view.fov, action_fov - _zoom_punch * 2.5, 1.0 - exp(-delta * 8.0))
		_action_dist = lerpf(_action_dist, _target_action_dist, 1.0 - exp(-delta * 10.0))
	else:
		_view.projection = Camera3D.PROJECTION_PERSPECTIVE
		_view.fov = lerpf(_view.fov, topdown_fov, 1.0 - exp(-delta * 8.0))
		var in_cave := Rect2(30, -49, 18, 24).has_point(Vector2(desired_focus.x, desired_focus.z))
		var base_size := _user_zoom if _user_zoom > 0.0 else exploration_size
		var desired_size := (minf(base_size, 20.0) if in_cave else (base_size * 0.92 if combat_locked else base_size)) - _zoom_punch * 1.5
		_topdown_dist = lerpf(_topdown_dist, clampf(desired_size, min_zoom_size * 0.8, max_zoom_size), 1.0 - exp(-delta * 4.5))

	_trauma = maxf(0.0, _trauma - shake_decay * delta)
	_shake_time += delta
	_apply_rig_transform(delta)


## Eases the site view in while the build mode is open and out after it. The
## 3rd-person camera steps aside for the build mode and comes back after.
func _update_build_view(delta: float) -> void:
	var building: bool = _target is PlayerController and bool((_target as PlayerController).building)
	if building != _was_building:
		_was_building = building
		if building and action_camera:
			_action_before_build = true
			set_action_camera(false)
		elif not building and _action_before_build:
			_action_before_build = false
			set_action_camera(true)
	_build_view = move_toward(_build_view, 1.0 if building else 0.0, delta * 3.2)


## 0..1 weight of the build mode's site view (eased).
func build_view_weight() -> float:
	return smoothstep(0.0, 1.0, _build_view)


## Downward pitch of the top-down view right now, in degrees.
func current_pitch_deg() -> float:
	var own := clampf(topdown_pitch_deg + _tilt_deg, 15.0, 82.0)
	return lerpf(own, build_pitch_deg, build_view_weight())


## Local-only screen shake (0..1). Call with get_tree().call_group("game_camera", "shake", x).
func shake(strength: float) -> void:
	_trauma = clampf(maxf(_trauma, strength), 0.0, 1.0)


## Brief elastic zoom-in pulse for dodges / heavy hits.
func punch_zoom(amount := 0.55) -> void:
	_zoom_punch = maxf(_zoom_punch, clampf(amount, 0.0, 2.0))


## Resets camera orbit & zoom back to default.
func reset_orbit() -> void:
	_target_orbit_yaw = 0.0
	_user_zoom = 0.0
	_tilt_deg = 0.0
	_target_action_dist = action_distance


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
	var base_off := Vector3(0.0, shoulder_height, 0.0) if action_camera else focus_offset
	var focus := target_origin + base_off + _look_ahead
	if _target is PlayerController and not action_camera:
		focus.y = _target.camera_ground_height + focus_offset.y
		var lift := build_view_weight() * build_screen_lift
		if lift > 0.0 and is_instance_valid(_view):
			focus -= view_forward() * lift
	if use_bounds:
		focus.x = clampf(focus.x, bounds_min.x, bounds_max.x)
		focus.z = clampf(focus.z, bounds_min.y, bounds_max.y)
	return focus


func _apply_rig_transform(delta := 0.016) -> void:
	if action_camera:
		var rot := Basis(Vector3.UP, _action_yaw) * Basis(Vector3.RIGHT, _action_pitch)
		# Looking up only turns the camera; its position stops dropping a bit
		# above level, so it never slides under the hero (who would then fill
		# the screen) and the hero stays low in the frame while the view climbs.
		var seat := Basis(Vector3.UP, _action_yaw) * Basis(Vector3.RIGHT, minf(_action_pitch, deg_to_rad(ACTION_SEAT_MAX_DEG)))
		var back_dir := seat.z.normalized()
		var right_dir := rot.x.normalized()
		# Subtle right-shoulder offset in world meters: clear sightline close up,
		# centering smoothly as the player zooms out so aim parallax stays tiny.
		var zoom_t := clampf((_action_dist - action_min_distance) / maxf(action_max_distance - action_min_distance, 0.1), 0.0, 1.0)
		var shoulder_world := lerpf(0.66, 0.22, zoom_t) * (shoulder_side / 0.16)
		var pivot := _focus_position + right_dir * shoulder_world
		var desired_dist := maxf(_action_dist - _zoom_punch * 0.45, 2.2)

		# 3D Camera Collision push-in against world geometry (walls/ground/cave).
		var space := get_world_3d().direct_space_state if is_inside_tree() and get_world_3d() != null else null
		if space != null:
			var ray_end := pivot + back_dir * desired_dist
			var query := PhysicsRayQueryParameters3D.create(pivot, ray_end, 1)
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				var hit_dist := pivot.distance_to(hit["position"] as Vector3) - 0.35
				desired_dist = clampf(hit_dist, 1.4, desired_dist)

		var pull_rate := 24.0 if desired_dist < _current_action_dist else 8.0
		_current_action_dist = lerpf(_current_action_dist, desired_dist, 1.0 - exp(-delta * pull_rate))
		var cam_pos := pivot + back_dir * _current_action_dist
		# Looking up drops the camera below the shoulder (as in any third-person
		# view); it only has to stay above the ground. It always looks along the
		# player's view direction, so the screen centre is where shots go even
		# when the ground pushes the camera up.
		var terrain_cam_y := WorldTerrain.height_at(cam_pos.x, cam_pos.z)
		cam_pos.y = maxf(cam_pos.y, terrain_cam_y + 0.45)
		global_position = cam_pos
		global_basis = rot.orthonormalized()
	else:
		# Fixed 45° diagonal (like the old isometric offset) at a steep pitch.
		var pitch := deg_to_rad(current_pitch_deg())
		var low := clampf(_tilt_deg / minf(topdown_tilt_range.x, -0.01), 0.0, 1.0)
		var dist := lerpf(_topdown_dist * lerpf(1.0, low_tilt_distance, low), build_distance, build_view_weight())
		var flat_dir := Vector3(offset.x, 0.0, offset.z).normalized()
		var dir := (flat_dir * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
		var rotated_offset := (dir * dist).rotated(Vector3.UP, _orbit_yaw)
		global_position = _focus_position + rotated_offset
		if not rotated_offset.is_zero_approx():
			look_at(_focus_position, Vector3.UP)

	if _trauma > 0.0:
		var power := _trauma * _trauma * shake_amount
		var jitter := Vector2(sin(_shake_time * 71.0) + sin(_shake_time * 37.0) * 0.5, cos(_shake_time * 63.0) + sin(_shake_time * 29.0) * 0.5) * 0.67
		global_position += global_basis.x * jitter.x * power + global_basis.y * jitter.y * power

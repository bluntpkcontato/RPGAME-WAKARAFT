extends RefCounted
## Visual-only conservative frustum. Expand it by 100 m so a model just
## behind the camera can still project shadows (sun cascades reach 75 m).
## Screen-space reflections depend on the visible frame. No reflection
## probes in main world currently; if added, keep the affected actors awake.
const Online := preload("res://scripts/multiplayer/online_state.gd")
const SHADOW_MARGIN := 100.0
static var enabled := true # benchmark can disable culling without touching simulation
static var _frame := -1
static var _camera_id := 0
static var _planes: Array[Plane] = []
static var _camera_transform := Transform3D.IDENTITY
static var _sun: DirectionalLight3D

static func can_sleep(node: Node3D, extra_radius := 4.0) -> bool:
	if Online.serving:      # o servidor não tem tela: ninguém vê o corpo dos moradores
		return true
	if not enabled or not node.is_inside_tree() or DisplayServer.get_name() == "headless":
		return false
	var camera := node.get_viewport().get_camera_3d()
	if camera == null:
		return false
	var frame := Engine.get_process_frames()
	if _frame != frame or _camera_id != camera.get_instance_id() or _camera_transform != camera.global_transform:
		_frame = frame
		_camera_id = camera.get_instance_id()
		_planes = camera.get_frustum()
		_camera_transform = camera.global_transform
		var scene := node.get_tree().current_scene
		_sun = scene.get_node_or_null("Sun") as DirectionalLight3D if scene != null else null
	var at := node.global_position
	var margin := SHADOW_MARGIN + extra_radius
	var shadow_end := at
	if is_instance_valid(_sun):
		# Current world has one shadowed sun plus the 10.5 m hearth.
		# Test the entire potential shadow segment against each frustum plane,
		# down to below the lowest terrain (-9.1 m seabed). Keep a generous
		# local-light and interpolation margin. Low sun uses conservative fallback.
		var ray := -_sun.global_basis.z.normalized()
		if ray.y < -0.15:
			shadow_end = at + ray * maxf(0.0, (at.y + extra_radius + 12.0) / -ray.y)
			margin = extra_radius + 12.0
	# A single separating plane for the entire caster/receiver capsule gives
	# a conservative rejection, including off-camera directional shadows.
	for plane in _planes:
		if plane.distance_to(at) > margin and plane.distance_to(shadow_end) > margin:
			return true
	return false

## Morador acordado que pode pular este quadro: longe do herói anima até 22 vezes por segundo;
## fora da tela, onde só a sombra aparece, 5. Perto, todo quadro. Chamar logo depois de can_sleep.
const NEAR := 8.0
const FAR_STEP := 0.066
const UNSEEN_STEP := 0.25
static var _pace_frame := -1
static var _now := 0.0
static var _before := 0.0
static var _hero := Vector3.INF

static func skip_frame(node: Node3D) -> bool:
	if not enabled or DisplayServer.get_name() == "headless" or _planes.is_empty() or not node.is_inside_tree():
		return false
	var frame := Engine.get_process_frames()
	if _pace_frame != frame:
		_pace_frame = frame
		_before = _now
		_now = Time.get_ticks_usec() / 1000000.0
		_hero = Vector3.INF
		for player: Node3D in node.get_tree().get_nodes_in_group("players"):
			if player.is_multiplayer_authority():
				_hero = player.global_position
	if not _hero.is_finite():      # sem herói (criação, capturas, conversa de abertura): tudo liso
		return false
	var at := node.global_position + Vector3.UP
	var step := 0.0 if at.distance_to(_hero) < NEAR else FAR_STEP
	for plane in _planes:
		if plane.distance_to(at) > 2.5:
			step = UNSEEN_STEP
			break
	if step == 0.0:
		return false
	var phase := float(node.get_instance_id() % 97) / 97.0 * step      # cada um no seu tempo
	return floorf((_now + phase) / step) == floorf((_before + phase) / step)


## Advance only the clock of an AnimationPlayer without evaluating tracks.
## Call for looping locomotion/idle; never use for method tracks or combat poses.
static func tick_animation(player: AnimationPlayer, delta: float, sleep: bool) -> void:
	if player == null:
		return
	if not sleep:
		if player.has_meta("visual_sleep_callback"):
			var mode: int = player.get_meta("visual_sleep_callback")
			player.remove_meta("visual_sleep_callback")
			player.callback_mode_process = mode as AnimationMixer.AnimationCallbackModeProcess
			var owed: float = player.get_meta("visual_sleep_owed", 0.0)
			player.set_meta("visual_sleep_owed", 0.0)
			if player.is_playing():
				_catch_up(player, owed, true)
		return
	if not player.has_meta("visual_sleep_callback"):
		player.set_meta("visual_sleep_callback", player.callback_mode_process)
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		player.set_meta("visual_sleep_owed", 0.0)
	if not player.is_playing():
		return
	# Ninguém vê o corpo: o relógio soma e só é acertado de vez em quando (ou ao acordar).
	var waiting: float = float(player.get_meta("visual_sleep_owed", 0.0)) + player.get_playing_speed() * delta
	if absf(waiting) < OWED_STEP:
		player.set_meta("visual_sleep_owed", waiting)
		return
	player.set_meta("visual_sleep_owed", 0.0)
	_catch_up(player, waiting, false)


const OWED_STEP := 0.3

static func _catch_up(player: AnimationPlayer, owed: float, show: bool) -> void:
	if not player.has_animation(player.assigned_animation):
		return
	var clip := player.get_animation(player.assigned_animation)
	if clip.length <= 0.0:
		return
	var at := player.current_animation_position + owed
	if clip.loop_mode == Animation.LOOP_LINEAR:
		at = fposmod(at, clip.length)
	else:
		at = clampf(at, 0.0, clip.length)
	player.seek(at, show)


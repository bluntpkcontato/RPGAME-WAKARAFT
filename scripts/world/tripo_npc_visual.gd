extends Node3D
const PerfCounters = preload("res://scripts/core/perf_counters.gd")
## Morador do Tripo. Com esqueleto (assets/npcs/models/tripo, tools/blender/tripo_npc_rig.py)
## toca Idle, Walk e Talk do Mixamo; sem ele, cai nas 4 poses de forma antigas.
const Ink = preload("res://scripts/combat/anime_ink.gd")
const VisualSleep = preload("res://scripts/world/visual_sleep.gd")
const HeadLift = preload("res://scripts/player/head_lift.gd")
var _stride := 0.0
var model_id := "smith"
var ground_speed := 0.0
var _model: Node3D
var _morph: MeshInstance3D
var _clock := 0.0
var _attack := 0.0
var _attack_length := 0.5
var _stride_length := 1.12
var _sway := 1.0
var _gesture := 0
var _gesture_kind := ""
var _anim: AnimationPlayer
var _sleeping := false
var _sleep_position := 0.0
var _sleep_clip := ""
const RIGGED := "res://assets/npcs/models/tripo/%s.glb"
const GRAIN := "res://assets/npcs/models/tripo/grain_%s.png"    # trama, couro e pelo dos casacos
const WALK_REF := 1.25    # m/s do Walking do Mixamo nesta altura

func _ready() -> void:
	var rigged := ResourceLoader.exists(RIGGED % model_id)
	_model = (load(RIGGED % model_id if rigged else "res://assets/world/incoming_tripo/%s.glb" % model_id) as PackedScene).instantiate()
	add_child(_model)
	_model.rotation.y = PI
	if model_id.begins_with("snow_"):
		_use_vertex_colors()
	Ink.ink(_model, Ink.HERO, 4.2)
	Ink.ensure_inner_lines(self)
	add_to_group("npc_bodies")
	var meshes := _model.find_children("*", "MeshInstance3D", true, false)
	for found: Node in meshes:
		var mi := found as MeshInstance3D
		if mi != null:
			mi.lod_bias = 1.5
			mi.visibility_range_end = 95.0
	if model_id.begins_with("snow_"):
		# roupa feita em código (tools/blender/snow_folk.py): capuz e cajado não mudam a altura
		_model.scale = Vector3.ONE * 1.12
	elif not meshes.is_empty():
		_morph = meshes[0] as MeshInstance3D
		var box := _morph.get_aabb()
		var factor := (2.16 if model_id == "king" else 2.04) / maxf(box.size.y, 0.1)
		_model.scale = Vector3.ONE * factor
		_model.position.x = box.get_center().x * factor
		_model.position.z = box.get_center().z * factor
	var players := _model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_anim = players[0]
		for clip: String in ["Idle", "Walk"]:
			if _anim.has_animation(clip):
				_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		_anim.play("Idle")
		var skeleton := _model.find_child("Skeleton3D", true, false) as Skeleton3D
		if skeleton != null:
			var head_lift := HeadLift.new()
			head_lift.name = "HeadLift"
			skeleton.add_child(head_lift)
	var seed_value: int = absi(name.hash())
	_clock = float(seed_value % 100) * 0.1
	_stride = float(seed_value % 100) * 0.01
	_stride_length = 0.98 + float(seed_value % 27) * 0.01
	_sway = 0.78 + float((seed_value / 7) % 45) * 0.01

## Casacos de neve: a cor está nos vértices.
func _use_vertex_colors() -> void:
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if mat != null and mat.resource_name.begins_with("snow_"):
				mat.vertex_color_use_as_albedo = true
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED
				var grain := GRAIN % mat.resource_name.trim_prefix("snow_")
				if ResourceLoader.exists(grain):
					mat.albedo_texture = load(grain)


func _process(delta: float) -> void:
	if not PerfCounters.enabled:
		_update_visual(delta)
		return
	var t0 := Time.get_ticks_usec()
	_update_visual(delta)
	PerfCounters.record(t0)


func _update_visual(delta: float) -> void:
	_clock += delta
	_stride = fposmod(_stride + ground_speed * delta / _stride_length, 1.0)
	_attack = maxf(_attack - delta, 0.0)
	var sleeping := VisualSleep.can_sleep(self) or VisualSleep.skip_frame(self)
	var walk_phase := _stride * TAU
	var action_weight := sin(_attack / _attack_length * PI) if _attack > 0.0 else 0.0
	var walking := ground_speed > 0.1
	if _anim != null:
		var talking := _attack > 0.0 or str(get_parent().get("activity")) == "talk"
		var clip := "Walk" if walking else ("Talk" if talking else "Idle")
		var rate := clampf(ground_speed / WALK_REF, 0.6, 1.8) if walking else 1.0
		if not _anim.has_animation(clip):
			clip = "Idle"
		if sleeping:
			if not _sleeping:
				_sleeping = true
				_sleep_clip = str(_anim.assigned_animation)
				_sleep_position = _anim.current_animation_position
				_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
				_model.process_mode = Node.PROCESS_MODE_DISABLED
			var duration := maxf(_anim.get_animation(clip).length, 0.001)
			if _sleep_clip != clip:
				_sleep_clip = clip
				_sleep_position = fposmod(_clock, duration) if clip == "Idle" else 0.0
			_sleep_position = fposmod(_sleep_position + delta * rate, duration)
			return
		if _sleeping:
			_sleeping = false
			_model.process_mode = Node.PROCESS_MODE_INHERIT
			_anim.play(clip, 0.0)
			_anim.seek(_sleep_position if _sleep_clip == clip else (fposmod(_clock, _anim.current_animation_length) if clip == "Idle" else 0.0), true)
			_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
		_model.rotation.y = PI
		if _anim.current_animation != clip:
			_anim.play(clip, 0.25)
			if clip == "Idle":     # cada morador respira num tempo
				_anim.seek(fmod(_clock, _anim.current_animation_length), true)
		_anim.speed_scale = rate
		return
	if sleeping:
		return
	_model.position.y = absf(sin(walk_phase)) * 0.026 * _sway if walking else sin(_clock * 1.7 + _stride) * 0.008
	_model.rotation.z = sin(walk_phase) * 0.018 * _sway if walking else sin(_clock * 0.8 + _stride) * 0.009
	_model.rotation.x = -0.14 * action_weight if _gesture_kind in ["attack", "build", "cast"] else 0.025 * sin(_clock * 0.65 + _stride)
	_model.rotation.y = PI + 0.025 * sin(_clock * 0.43 + _stride) + (0.035 * _gesture * action_weight)
	if _morph != null and _morph.mesh.get_blend_shape_count() >= 5:
		var phase := fposmod(_stride * (3.0 + _sway), 4.0)
		var first := floori(phase)
		var blend := fposmod(phase, 1.0)
		var motion := clampf(ground_speed / (1.05 + _sway * 0.45), 0.0, 1.0)
		for i in 4:
			var weight := (1.0 - blend if i == first else (blend if i == (first + 1) % 4 else 0.0)) * motion
			_morph.set_blend_shape_value(i, weight)
		_morph.set_blend_shape_value(4, action_weight * (0.72 if _gesture_kind == "study" else 1.0))

func action(action_name: String, variant := 0, duration := 0.5) -> void:
	if _anim != null:      # Talk serve para todos os gestos
		duration = maxf(duration, 1.6)
	_attack_length = maxf(duration, 0.2)
	_attack = _attack_length
	_gesture_kind = action_name
	_gesture = (variant % 3) - 1

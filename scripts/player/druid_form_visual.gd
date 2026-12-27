extends Node3D
## Corpo do bicho em que o Druida se transformou (assets/druid/<forma>.glb) e a aura espiritual
## que fica acesa o tempo todo: labaredas em volta do corpo, folhas de luz subindo, círculo de
## runas no chão e rastro ao correr. Fica no lugar do herói, dentro do VisualRoot.

const ShaderKeep = preload("res://scripts/core/shader_keep.gd")
const DruidData = preload("res://scripts/game/druid_data.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const AnimeInk = preload("res://scripts/combat/anime_ink.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const BODY := preload("res://shaders/spirit_beast.gdshader")
const SHELL := preload("res://shaders/spirit_shell.gdshader")
const GROUND := preload("res://shaders/power_ground.gdshader")
const TINT := {
	"tiger": Color(0.28, 1.0, 0.52), "bear": Color(0.42, 0.95, 0.38), "eagle": Color(0.45, 1.0, 0.78), "dolphin": Color(0.25, 0.92, 0.86),
	"gorilla": Color(0.22, 0.92, 1.0), "elephant": Color(0.26, 0.94, 0.96), "griffin": Color(0.28, 0.96, 1.0), "shark": Color(0.18, 0.90, 1.0),
}
## m/s que o passo cobre sem o pé escorregar (tools/blender/druid_rig.py / primal_rigs.py).
const WALK := {"tiger": 1.45, "bear": 1.29, "gorilla": 1.19, "elephant": 1.07}
const RUN := {"tiger": 5.33, "bear": 4.68, "gorilla": 5.10, "elephant": 3.79}
## Fração do clipe em que o golpe encosta.
const HIT := {"claw_r": 0.45, "claw_l": 0.45, "slam": 0.50, "pounce": 0.53, "gust": 0.46, "talon": 0.46, "sonar": 0.46, "slap": 0.46}
const LOOPS := ["idle", "walk", "run", "swim", "hover", "fly", "glide", "dive"]
## Altura do modelo sobre os pés do herói: em terra e nadando.
const LIFT := {
	"tiger": [0.0, 0.05], "bear": [0.0, -0.1], "eagle": [0.0, 0.3], "dolphin": [0.45, 0.35],
	"gorilla": [0.0, 0.0], "elephant": [0.0, -0.1], "griffin": [0.2, 0.4], "shark": [0.45, 0.35],
}
const SHELL_POWER := {"tiger": 0.3, "dolphin": 0.7, "gorilla": 0.13, "elephant": 0.16, "griffin": 0.09, "shark": 0.30}
const DODGE := {
	"tiger": "pounce", "bear": "run", "eagle": "dive", "dolphin": "dash",
	"gorilla": "pounce", "elephant": "run", "griffin": "dive", "shark": "dash",
}

var form := ""
var player: CharacterBody3D
var _model: Node3D
var _anim: AnimationPlayer
var _mat: ShaderMaterial
var _shell: ShaderMaterial
var _rune: MeshInstance3D
var _light: OmniLight3D
var _left := 0.0             # tempo do golpe em andamento
var _to_hit := 0.0           # até encostar
var _after := 1.0            # ritmo depois do contato
var _hold := 0.0             # trava do impacto
var _flash := 0.0
var _born := 0.0
var _wisp := 0.0
var _tilt := Vector2.ZERO    # x = subida, y = inclinação na curva
var _yaw := 0.0
var _size := 1.0
var _soar := 0.0


func setup(id: String, owner_player: CharacterBody3D) -> void:
	form = id
	player = owner_player
	_size = float(DruidData.FORM[id]["scale"])
	_model = (load("res://assets/druid/%s.glb" % id) as PackedScene).instantiate() as Node3D
	_model.rotation.y = PI      # o GLB olha para +Z; no jogo a frente é -Z
	add_child(_model)
	_mat = ShaderMaterial.new()
	_mat.shader = BODY
	_mat.set_shader_parameter("paint", load("res://assets/druid/%s_paint.png" % id))
	_mat.set_shader_parameter("spirit", TINT[id])
	if id == "tiger":
		_mat.set_shader_parameter("glow", 0.8)
		_mat.set_shader_parameter("gain", 0.68)
	elif DruidData.is_primal_form(id):
		_mat.set_shader_parameter("glow", 1.35)
		_mat.set_shader_parameter("gain", 0.80)
		_mat.set_shader_parameter("edge", 0.16)
	_shell = ShaderMaterial.new()
	_shell.shader = SHELL
	_shell.set_shader_parameter("spirit", Color(0.75, 1.0, 0.96) if DruidData.is_swimmer(id) else TINT[id])      # na água o jade some
	_shell.render_priority = 2
	_mat.next_pass = _shell
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = _mat
		mesh.material_overlay = AnimeInk.line(AnimeInk.MOB, 3.4)
	_anim = _model.find_children("*", "AnimationPlayer", true, false)[0]
	for clip: String in _anim.get_animation_list():
		if clip in LOOPS:
			_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_anim.play("hover" if DruidData.is_flyer(id) else "idle")
	_anim.advance(0.0)
	_build_aura()


func _ready() -> void:
	AnimeInk.ensure_inner_lines(self)
	_yaw = global_rotation.y


func _build_aura() -> void:
	var tint: Color = TINT[form]
	_rune = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 2.7 * maxf(_size, 0.85)
	_rune.mesh = plane
	var ground := ShaderMaterial.new()
	ground.shader = GROUND
	ground.set_shader_parameter("color", Color(tint, 0.34))
	ground.set_shader_parameter("mode", 0)
	ground.set_shader_parameter("spin", 0.5)
	_rune.material_override = ground
	_rune.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rune.top_level = true
	add_child(_rune)
	_light = OmniLight3D.new()
	_light.light_color = tint
	_light.light_energy = 0.55
	_light.omni_range = 3.2
	_light.position.y = 0.9
	add_child(_light)
	# folhas de luz que sobem em volta do corpo
	var leaves := GPUParticles3D.new()
	leaves.amount = 14
	leaves.lifetime = 1.7
	leaves.local_coords = false
	leaves.visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 8, 8))
	leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var flow := ShaderKeep.particles(&"druid_form_visual._build_aura")
	flow.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	flow.emission_box_extents = Vector3(0.55, 0.35, 1.0) * _size
	flow.direction = Vector3.UP
	flow.spread = 30.0
	flow.initial_velocity_min = 0.35
	flow.initial_velocity_max = 0.9
	flow.gravity = Vector3(0, 0.35, 0)
	flow.angular_velocity_min = -160.0
	flow.angular_velocity_max = 160.0
	flow.angle_max = 360.0
	flow.particle_flag_rotate_y = false
	flow.scale_min = 0.6
	flow.scale_max = 1.25
	var fade := Curve.new()
	fade.add_point(Vector2(0, 0))
	fade.add_point(Vector2(0.2, 1))
	fade.add_point(Vector2(1, 0))
	var fade_map := CurveTexture.new()
	fade_map.curve = fade
	flow.scale_curve = fade_map
	leaves.process_material = flow
	leaves.draw_pass_1 = leaf_mesh(0.15, tint)
	leaves.position.y = 0.6
	add_child(leaves)


## Folha/pena low poly: losango dobrado no meio, dos dois lados.
static func leaf_mesh(length: float, tint: Color) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tip := Vector3(0, 0, -length * 0.5)
	var tail := Vector3(0, 0, length * 0.5)
	for side: float in [-1.0, 1.0]:
		var wing := Vector3(side * length * 0.24, length * 0.1, 0.04 * length)
		var tone := tint.lerp(Color(0.9, 1.0, 0.92), 0.55 if side > 0.0 else 0.15)
		for corner: Vector3 in [tip, wing, tail]:
			surface.set_color(tone)
			surface.add_vertex(corner)
	var mat := ShaderKeep.standard(&"druid_form_visual.leaf_mesh")
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(mat)
	return surface.commit()


# --- Golpes ------------------------------------------------------------------------

## Toca um clipe inteiro em `seconds`, com o contato em `contact` (-1 = ritmo igual).
func strike(clip: String, seconds: float, contact := -1.0) -> void:
	if _anim == null or not _anim.has_animation(clip):
		return
	var length := _anim.get_animation(clip).length
	_left = seconds
	_anim.play(clip, 0.07)
	_anim.seek(0.0)
	if clip in LOOPS:
		_to_hit = 0.0
		_after = 1.35
	elif contact > 0.0 and HIT.has(clip):
		_to_hit = contact
		_after = length * (1.0 - float(HIT[clip])) / maxf(seconds - contact, 0.08)
		_anim.speed_scale = length * float(HIT[clip]) / contact
		return
	else:
		_to_hit = 0.0
		_after = length / maxf(seconds, 0.1)
	_anim.speed_scale = _after


## Mesmo nome das ações do herói (player_controller._rpc_action).
func action(kind: String, step: int) -> void:
	var kit: Dictionary = DruidData.KITS[form]
	match kind:
		"attack", "cast", "shoot":
			var steps: Array = kit["basic"]["steps"]
			var blow: Dictionary = steps[clampi(step, 0, steps.size() - 1)]
			strike(blow["clip"], float(blow["time"]) * 1.12, float(blow["contact"]))
		"special":
			var data: Dictionary = kit["special"]
			strike(data["clip"], float(data["time"]), float(data["at"]) + float(data["fly"]) if data.has("fly") else float(data["delay"]))
		"technique":
			strike(kit["technique"]["clip"], float(kit["technique"]["time"]))
		"power":
			var powers: Array = DruidData.POWERS[form]
			if step >= 0 and step < powers.size() and not str(powers[step]["clip"]).is_empty():
				strike(powers[step]["clip"], float(powers[step]["cast"]), float(powers[step]["delay"]))
		"chop", "mine", "gather", "build":
			if not DruidData.is_flyer(form) and not DruidData.is_swimmer(form):
				strike("claw_r", 0.5)
		_:
			if kind.begins_with("dodge"):
				strike(DODGE[form], 0.42)


func flash(color := Color.WHITE, power := 0.8) -> void:
	_mat.set_shader_parameter("flash", Color(color, power))
	_flash = power


func hit_stop(seconds: float) -> void:
	_hold = maxf(_hold, seconds)


# --- Quadro a quadro ----------------------------------------------------------------

func _process(delta: float) -> void:
	if _anim == null or player == null:
		return
	_born += delta
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 4.5)
		var now: Color = _mat.get_shader_parameter("flash")
		_mat.set_shader_parameter("flash", Color(now, _flash))
	# surge crescendo com um estalo
	var grow := clampf(_born / 0.28, 0.0, 1.0)
	var pop := 1.0 + 2.2 * pow(grow - 1.0, 3.0) + 1.2 * pow(grow - 1.0, 2.0)
	_model.scale = Vector3.ONE * _size * maxf(pop, 0.05)
	var flat := Vector2(player.velocity.x, player.velocity.z).length()
	var wet := bool(player.get("swimming"))
	if _hold > 0.0:
		_hold -= delta
		_anim.speed_scale = 0.0
	elif _left > 0.0:
		_left -= delta
		if _to_hit > 0.0:
			_to_hit -= delta
			if _to_hit <= 0.0:
				_anim.speed_scale = _after
		elif _anim.speed_scale <= 0.0:
			_anim.speed_scale = _after
	else:
		_move(delta, flat, wet)
	_pose(delta, flat, wet)
	_aura(delta, flat)


func _move(delta: float, flat: float, wet: bool) -> void:
	var clip := "idle"
	var rate := 1.0
	if DruidData.is_flyer(form):
		# bate as asas, plana um pouco e bate de novo; parada, paira
		_soar = fmod(_soar + delta, 4.2)
		var rising := player.velocity.y > 1.0
		clip = "hover" if flat < 1.6 else ("glide" if (_soar > 2.5 or player.velocity.y < -2.0) and not rising else "fly")
		rate = 1.25 if rising else 1.0
	elif DruidData.is_swimmer(form):
		clip = "swim" if flat > 0.6 else "idle"
		rate = clampf(0.55 + flat / 6.5, 0.6, 1.9) if clip == "swim" else 1.0
	else:
		if wet:
			clip = "swim"
			rate = clampf(0.6 + flat / 5.0, 0.6, 1.5)
		elif not player.is_on_floor() and absf(player.velocity.y) > 2.5:
			clip = "run"
			rate = 0.35
		elif flat > 0.25:
			var walk := float(WALK[form]) * _size
			var run := float(RUN[form]) * _size
			var running := flat > walk * (1.5 if _anim.assigned_animation == "run" else 1.85)
			clip = "run" if running else "walk"
			rate = clampf(flat / (run if running else walk), 0.6, 2.0)
	if _anim.assigned_animation != clip:
		_anim.play(clip, 0.3 if DruidData.is_flyer(form) else 0.16)
	_anim.speed_scale = rate


## Acompanha a ladeira, a curva e a subida do voo.
func _pose(delta: float, flat: float, wet: bool) -> void:
	var yaw := global_rotation.y
	var turn := clampf(angle_difference(_yaw, yaw) / maxf(delta, 0.001), -6.0, 6.0)
	_yaw = yaw
	var wanted := Vector2.ZERO
	var at := player.global_position
	var ahead := Vector3(-sin(yaw), 0, -cos(yaw))
	if DruidData.is_flyer(form):
		wanted = Vector2(clampf(player.velocity.y * 0.09, -0.6, 0.5), turn * 0.13)
	elif DruidData.is_swimmer(form):
		wanted = Vector2(clampf(player.velocity.y * 0.06, -0.3, 0.3), turn * 0.09)
	elif not wet and player.is_on_floor() and absf(WorldTerrain.height_at(at.x, at.z) - at.y) < 0.4:
		var span := 0.7 * _size
		var front := at + ahead * span
		var back := at - ahead * span
		wanted = Vector2(clampf(atan2(WorldTerrain.height_at(front.x, front.z) - WorldTerrain.height_at(back.x, back.z), span * 2.0), -0.6, 0.6),
				turn * 0.03 * clampf(flat / 5.0, 0.0, 1.0))
	_tilt = _tilt.lerp(wanted, 1.0 - exp(-9.0 * delta))
	rotation.x = _tilt.x
	rotation.z = _tilt.y
	position.y = lerpf(position.y, float(LIFT[form][1 if wet else 0]), 1.0 - exp(-10.0 * delta))


func _aura(delta: float, flat: float) -> void:
	var at := player.global_position
	var ground: float = at.y if player.is_on_floor() else maxf(player.call("_flight_ground", at), at.y - 7.0)
	_rune.global_position = Vector3(at.x, ground + 0.13, at.z)
	_rune.global_rotation = Vector3.ZERO
	_light.light_energy = 0.5 + 0.12 * sin(_born * 3.0)
	# o tempo acabando: a aura pisca mais rápido
	var left := float(player.get("form_left"))
	var strength := float(SHELL_POWER.get(form, 0.55))
	if left > 0.0 and left < 4.0:
		strength = 0.3 + 0.45 * absf(sin(_born * 7.0))
	_shell.set_shader_parameter("strength", strength)
	_wisp -= delta
	if flat > 3.0 and _wisp <= 0.0:      # rastro de luz ao correr, voar e nadar
		_wisp = 0.07
		var back := global_basis.z.normalized()
		OrganicFx.embers(player.get_parent(), global_position + Vector3(0, 0.55 * _size, 0) + back * 0.7 * _size, TINT[form], 1, 0.5, 0.25, 1.5)

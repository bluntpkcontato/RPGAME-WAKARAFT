extends Node3D
const PerfCounters = preload("res://scripts/core/perf_counters.gd")
## Modelo 3D de inimigo (assets/enemies/models/<kind>.glb) com a mesma interface do
## visual de sprite: stride, ai_state, trigger_hit, begin_windup, bar_height.
## Lobo e goblin usam as animações do GLB; a gosma (sem esqueleto) estica e pula aqui.

const ROOT := "res://assets/enemies/models/"
const GameData = preload("res://scripts/game/game_data.gd")
const EnemyMotion = preload("res://scripts/enemies/enemy_motion.gd")
const MobFace = preload("res://scripts/enemies/mob_face.gd")
const AnimeInk = preload("res://scripts/combat/anime_ink.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const DragonFeet = preload("res://scripts/enemies/dragon_feet.gd")
const OUTLINE_FLAT := preload("res://shaders/toon_outline_mob_flat.gdshader")
const VisualSleep = preload("res://scripts/world/visual_sleep.gd")
const LINE_PX := 4.0
const HOP_HEIGHT := 0.6
## Metros por segundo que o passo de cada clipe cobre sem o pé escorregar.
const WALK_MPS := {"tiger": 1.45, "boar": 1.69, "wolf": 1.87, "scorpion_fox": 1.6, "hood_raider": 1.42, "goblin": 1.38, "troll": 2.08, "mecawolf": 1.83, "skeleton_mage": 0.95, "spider": 1.5, "red_dragon": 1.29, "marsh_toad": 1.6, "crystal_golem": 0.93, "frost_walrus": 1.1, "frost_owl": 2.0, "frost_elemental": 1.6, "frost_bear": 1.23}
const RUN_MPS := {"tiger": 5.33, "boar": 3.98, "wolf": 4.89, "scorpion_fox": 4.4, "hood_raider": 4.08, "goblin": 3.38, "troll": 4.12, "mecawolf": 4.54, "skeleton_mage": 2.42, "spider": 3.4, "red_dragon": 3.15, "marsh_toad": 3.2, "crystal_golem": 1.74, "frost_walrus": 2.93, "frost_owl": 4.8, "frost_elemental": 3.4, "frost_bear": 4.6}
## Clipes feitos quadro a quadro a partir de vídeo de bicho de verdade (quadruped_rig.py,
## biped_rig.py, spider_rig.py): quique, respiro e agachar já estão no clipe, o pé não escorrega.
const RIGGED := ["tiger", "boar", "wolf", "scorpion_fox", "hood_raider", "goblin", "troll", "mecawolf", "skeleton_mage", "spider", "frost_walrus", "frost_owl", "frost_elemental", "frost_bear", "red_dragon", "crystal_golem"]
## Corpo pesado (tem "weight" em game_data): anda para trás com o passo ao contrário e troca de clipe sem corte.
const HEAVY := ["red_dragon", "crystal_golem"]
## Sempre no ar: a altura do voo está na malha, não no corpo do jogo.
const AFLOAT := ["frost_owl", "frost_elemental"]
## O corpo vira devagar atrás da cabeça em vez de saltar para a nova direção.
const TURN_SMOOTH := {"red_dragon": 9.0, "crystal_golem": 6.5, "troll": 6.5, "boar": 8.0, "mecawolf": 9.0, "tiger": 9.0, "wolf": 10.0, "scorpion_fox": 11.0, "spider": 11.0, "hood_raider": 12.0, "goblin": 13.0, "skeleton_mage": 9.0, "marsh_toad": 10.0, "frost_walrus": 6.0, "frost_owl": 10.0, "frost_elemental": 7.0, "frost_bear": 6.8}
const TEXTURED := ["red_dragon", "marsh_toad", "crystal_golem", "hood_raider", "tiger", "boar", "troll", "mecawolf", "skeleton_mage", "frost_bear"]
## Pintura já escura no desenho 2D: quase sem o desconto que as outras levam por causa do sol.
const GAIN := {"troll": Color(0.95, 0.99, 1.0), "mecawolf": Color(0.97, 0.98, 1.0), "skeleton_mage": Color(1.0, 0.98, 1.0), "hood_raider": Color(0.88, 0.88, 0.86), "frost_bear": Color(0.68, 0.71, 0.76)}
const MobFollow = preload("res://scripts/enemies/mob_follow.gd")

var enemy_kind := "wolf"
var _base := "wolf"
var stride := 0.0
var ai_state := "chase"
var move_speed := 4.0
## "anim" do golpe (game_data): usa windup_<anim> / attack_<anim> se o GLB tiver.
var attack_anim := ""
var _yaw := INF

var _model: Node3D
var _follow: MobFollow
var _cue := ""              # "cue" do golpe: escolhe windup_<cue> / attack_<cue>
var _stride_scale := 1.0    # variante maior dá passada maior
var _yaw_rate := 0.0
# Dragão: o corpo acompanha a ladeira, embala e freia, olha para o herói e pisa pesado.
var _ground_tilt := Vector2.ZERO   # x = frente para cima, y = lado
var _surge := 0.0
var _speed_was := 0.0
var _rise := 0.0
var _way := 1.0                    # -1 recuando: o passo toca ao contrário
var _gaze_at: Node3D
var _gaze_next := 0.0
var _feet: DragonFeet
var _bank := 0.0            # no ar: tomba para dentro da curva
const AIR := ["takeoff", "fly", "land"]
var _anim: AnimationPlayer
var _skeleton: Skeleton3D
var _head_bone := -1
var _jaw_bone := -1
var _height := 1.0
var _windup := 0.5
var _clock := 0.0
var _hit := 0.0
var _lunge := 0.0
var _motion := EnemyMotion.new()
var _speed := 0.0
var _last := Vector3.INF
var _face: ShaderMaterial
var _blink := 0.0
var _next_blink := 2.0
var _mouth := 0.0
var _wings: Array[Node] = []
var _painted := {}          # malha -> pintura de sempre (o clarão do golpe troca por um instante)
var _flashing := false
var _flash_at := -1.0
var _hold := 0.0            # segundos travado no golpe
var _held := false
var _hold_way := Vector3.ZERO
var _reel := 0.0            # 1 -> 0: o corpo inteiro tomba no sentido do golpe e se recompõe
var _reel_power := 1.0
var _upright := Basis.IDENTITY
var _visual_asleep := false
const REEL_ANGLE := 0.24    # rad num bicho comum; troll, golem e chefes tombam menos
const REEL_TIME := 0.38


static func has_model(kind: String) -> bool:
	return ResourceLoader.exists(ROOT + GameData.base_kind(kind) + ".glb")


func _ready() -> void:
	AnimeInk.ensure_inner_lines(self)   # linhas internas (uma passada por viewport)
	_base = GameData.base_kind(enemy_kind)
	var variant: Dictionary = GameData.ENEMIES.get(enemy_kind, {})
	_motion.set_kind(_base)
	_motion.rigged = _base in RIGGED
	if _motion.rigged:
		_stride_scale = float(variant.get("scale", 1.0))
	# "model": mesmo esqueleto e clipes da base com malha ou pintura próprias (mobs de gelo).
	_model = (load(ROOT + str(variant.get("model", _base)) + ".glb") as PackedScene).instantiate()
	# O GLB olha para +Z; o inimigo anda para -Z.
	_model.rotation.y = PI
	_model.scale = Vector3.ONE * float(variant.get("scale", 1.0))
	add_child(_model)
	if _base == "zoifly":
		_wings = _model.find_children("wing*", "MeshInstance3D", true, false)
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		_height = maxf(_height if _height != 1.0 else 0.0, (mesh.get_aabb().end.y if _base in AFLOAT else mesh.get_aabb().size.y) * float(variant.get("scale", 1.0)))
		var flat := _base == "zoifly"   # asas e tentáculos são planos: dois lados
		var painted := mesh.mesh.surface_get_material(0) as BaseMaterial3D
		if str(mesh.name).begins_with("glow"):   # olhos e veneno acesos
			mesh.material_override = _glow()
		elif painted != null and painted.albedo_texture != null and _base in TEXTURED:
			mesh.material_override = _textured(painted.albedo_texture, variant.get("tint", Color.WHITE), GAIN.get(_base, Color(0.7, 0.64, 0.64)))
		else:
			mesh.material_override = _toon(flat, variant.get("tint", Color.WHITE))
		_painted[mesh] = mesh.material_override
		var line := AnimeInk.line(AnimeInk.MOB, LINE_PX)
		if flat:
			line = _flat_line()
		mesh.material_overlay = line
		if _face == null and mesh.name == _base and not _base in TEXTURED:   # na textura o rosto já vem pintado
			var patch := MobFace.build(mesh, enemy_kind if MobFace.has_face(enemy_kind) else _base)
			if patch != null:
				_face = patch.material_override as ShaderMaterial
	var skels := _model.find_children("*", "Skeleton3D", true, false)
	if not skels.is_empty():
		_skeleton = skels[0] as Skeleton3D
		_head_bone = _skeleton.find_bone("head")
		_jaw_bone = _skeleton.find_bone("jaw")
		_follow = MobFollow.new()
		_follow.name = "MobFollow"
		_skeleton.add_child(_follow)
		_follow.setup(_skeleton)
		if _base == "red_dragon":      # depois da coluna: as patas compensam o que ela mexeu
			_feet = DragonFeet.new()
			_feet.name = "DragonFeet"
			_skeleton.add_child(_feet)
			if _feet.setup(_skeleton):
				_feet.touched.connect(_on_step)
			else:
				_feet.queue_free()
				_feet = null
	var players := _model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_anim = players[0]
		for anim_name in ["idle", "walk", "run", "fly"]:
			if _anim.has_animation(anim_name):
				_anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
		_anim.play("idle")


## A pintura está nas cores dos vértices (gravada em sRGB, ver mob_finish.py). Luz em
## faixas (toon) e stencil do contorno (anime_ink.gd).
static var _toons := {}
static var _flat_line_mat: ShaderMaterial


static func _toon(flat: bool, tint := Color.WHITE) -> Material:
	var key := "%s|%s" % [flat, tint]
	if not _toons.has(key):
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 0.9
		mat.albedo_color = Color(0.86, 0.84, 0.84) * tint  # o sol do jogo clareia a pintura
		mat.metallic_specular = 0.2
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		mat.rim_enabled = true
		mat.rim = 0.25
		mat.rim_tint = 0.5
		if flat:
			mat.albedo_color = Color(0.7, 0.68, 0.68) * tint  # o branco do olho estoura no sol
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED  # asas e tentáculos são planos
		_toons[key] = AnimeInk.mark(mat, AnimeInk.MOB)
	return _toons[key]


## Peças acesas (malha "glow" do GLB): a cor do vértice sai pura, sem sombra.
static func _glow() -> Material:
	if not _toons.has("glow"):
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.25, 1.25, 1.25)
		_toons["glow"] = AnimeInk.mark(mat, AnimeInk.MOB)
	return _toons["glow"]


## Modelos com pintura em textura (dragão do Tripo): mesma luz em faixas dos outros.
static func _textured(texture: Texture2D, tint := Color.WHITE, gain := Color(0.7, 0.64, 0.64)) -> Material:
	var key := "tex|%d|%s" % [texture.get_instance_id(), tint]
	if not _toons.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = texture
		mat.albedo_color = gain * tint  # o sol do jogo clareia a pintura
		mat.roughness = 0.8
		mat.metallic_specular = 0.25
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED  # membranas das asas
		mat.rim_enabled = true
		mat.rim = 0.18
		mat.rim_tint = 0.8
		_toons[key] = AnimeInk.mark(mat, AnimeInk.MOB)
	return _toons[key]


static func _flat_line() -> ShaderMaterial:
	if _flat_line_mat == null:
		_flat_line_mat = ShaderMaterial.new()
		_flat_line_mat.shader = OUTLINE_FLAT
		_flat_line_mat.set_shader_parameter("outline_px", LINE_PX)
		_flat_line_mat.render_priority = 1
	return _flat_line_mat


func bar_height() -> float:
	return _height + 0.3


## Posição 3D dentro da boca aberta e direção do focinho, acompanhando o osso da cabeça.
func mouth_pose() -> Dictionary:
	if _skeleton == null or _head_bone < 0 or not is_inside_tree():
		return {}
	var head_xf := _skeleton.global_transform * _skeleton.get_bone_global_pose(_head_bone)
	var base := head_xf.origin
	var tip := head_xf * Vector3(0.0, 0.85, 0.0)
	var palate := head_xf * Vector3(0.0, 0.48, 0.0)
	var pos := palate
	if _jaw_bone >= 0:
		var jaw_xf := _skeleton.global_transform * _skeleton.get_bone_global_pose(_jaw_bone)
		pos = palate.lerp(jaw_xf * Vector3(0.0, 0.38, 0.0), 0.5)
	var dir := tip - base
	return {
		"pos": pos,
		"dir": dir.normalized() if dir.length_squared() > 0.0001 else -global_basis.z,
	}


func trigger_hit(from_dir := Vector3.ZERO) -> void:
	_motion.hit(from_dir)


## O corpo trava no quadro do golpe, treme e pisca claro; depois vem o coice (EnemyMotion).
func feel_hit(way: Vector3, hold: float, power := 1.0) -> void:
	_motion.hit(way, power)
	if _follow != null and is_inside_tree():
		_follow.kick((_model.global_basis.orthonormalized().inverse() * way).normalized(), power)
	_reel = 1.0
	_reel_power = power * (1.0 if _height < 2.0 else 0.55)
	_hold = maxf(_hold, hold)
	_hold_way = way
	if _clock - _flash_at > 0.34:
		_flash_at = _clock
		_paint(true)


## Tombo em volta dos pés. Preparando ou dando o golpe tomba menos: o aviso do ataque continua legível.
func _reel_basis(around: Basis) -> Basis:
	var way := around.inverse() * _hold_way
	way.y = 0.0
	if way.length_squared() < 0.001:
		return Basis.IDENTITY
	var calm := 1.0 if ai_state == "chase" else 0.5
	return Basis(Vector3.UP.cross(way).normalized(), REEL_ANGLE * _reel_power * calm * _reel * _reel)


## Acende a pintura do corpo inteiro por um instante (o desenho continua aparecendo).
func _paint(lit: bool) -> void:
	for mesh: MeshInstance3D in _painted:
		if is_instance_valid(mesh):
			mesh.material_override = _bright(_painted[mesh], 0.55 if _height < 2.0 else 0.2) if lit else _painted[mesh]
	_flashing = lit


static var _brights := {}


static func _bright(paint: Material, glow: float) -> Material:
	if not paint is StandardMaterial3D:
		return paint
	if not _brights.has(paint):
		var copy := paint.duplicate() as StandardMaterial3D
		copy.emission_enabled = true
		copy.emission = Color("#ffdca8")
		copy.emission_energy_multiplier = glow
		_brights[paint] = copy
	return _brights[paint]


func begin_windup(duration: float, recover := 0.7, style := "") -> void:
	if _visual_asleep and _model != null:
		_visual_asleep = false
		_model.process_mode = Node.PROCESS_MODE_INHERIT
	VisualSleep.tick_animation(_anim, 0.0, false)
	_windup = maxf(duration, 0.1)
	_motion.begin_windup(duration, recover, style)
	_cue = style
	# o dragão passa da corrida para o preparo sem corte; os outros recomeçam do zero
	if _anim != null and (_base not in HEAVY or String(_anim.assigned_animation).begins_with("windup")):
		_anim.stop()


func _process(delta: float) -> void:
	if not PerfCounters.enabled:
		_update_visual(delta)
		return
	var t0 := Time.get_ticks_usec()
	_update_visual(delta)
	PerfCounters.record(t0)


func _update_visual(delta: float) -> void:
	_clock += delta
	if _flashing and _clock - _flash_at > 0.09:
		_paint(false)
	if _hold > 0.0:
		_hold -= delta
		if _anim != null and not _held:
			_held = true
			_anim.speed_scale = 0.0
		var side := _hold_way.cross(Vector3.UP) * sin(_clock * 110.0) * 0.035
		var around := (get_parent() as Node3D).global_basis.orthonormalized()
		position = around.inverse() * (_motion.offset + _hold_way * 0.09 * _reel_power + side)
		basis = _reel_basis(around) * _upright
		return
	_held = false
	# Fora da tela (com folga para a sombra) e só andando/parado: nada de quique, rosto,
	# esqueleto e ossos vivos, só o relógio do clipe anda. À noite são ~100 bichos e isso custava ~5 ms.
	if _anim != null and ai_state == "chase" and VisualSleep.can_sleep(self, _height + 4.0):
		_last = Vector3.INF
		if not _visual_asleep:
			_visual_asleep = true
			if _follow != null:
				_follow.active = false
			if _feet != null:
				_feet.active = false
				_feet.forget()
			if _model != null:
				_model.process_mode = Node.PROCESS_MODE_DISABLED
		VisualSleep.tick_animation(_anim, delta, true)
		return
	if _visual_asleep:
		_visual_asleep = false
		if _model != null:
			_model.process_mode = Node.PROCESS_MODE_INHERIT
	if _follow != null and not _follow.active:
		_follow.active = true
	_lunge = _lunge + delta if ai_state == "lunge" else 0.0
	_measure_speed(delta)
	_reel = maxf(0.0, _reel - delta / REEL_TIME)
	_body_language(delta)
	_upright = basis
	if _reel > 0.0:
		basis = _reel_basis((get_parent() as Node3D).global_basis.orthonormalized()) * _upright
	_animate_face(delta)
	if _anim != null:
		_play_clip()
		# Only locomotion/idle may skip skeleton evaluation. Attacks and
		# windups still provide exact bone positions to the combat effects.
		if _feet != null:
			_plant_feet(delta)
		elif _base == "crystal_golem":
			_golem_steps()
		VisualSleep.tick_animation(_anim, delta, ai_state == "chase" and VisualSleep.can_sleep(self, _height + 4.0))
	elif _base == "zoifly":
		_flap()


## Piscada de tempos em tempos; a boca abre ao preparar e dar o golpe.
func _animate_face(delta: float) -> void:
	if _face == null:
		return
	_next_blink -= delta
	if _next_blink <= 0.0:
		_blink = 1.0
		_next_blink = randf_range(2.2, 5.0)
	_blink = maxf(_blink - delta * 7.0, 0.0)
	var wide := 1.0 if ai_state in ["windup", "strike", "lunge"] else 0.0
	_mouth = move_toward(_mouth, wide, delta * 8.0)
	_face.set_shader_parameter("blink", sin(clampf(_blink, 0.0, 1.0) * PI) if _blink > 0.0 else 0.0)
	_face.set_shader_parameter("mouth_open", _mouth)


## Velocidade real no chão: o passo acompanha o que o bicho andou.
func _measure_speed(delta: float) -> void:
	var here := (get_parent() as Node3D).global_position
	var moved := Vector3.ZERO if _last == Vector3.INF else here - _last
	_rise = lerpf(_rise, moved.y / maxf(delta, 0.0001), 1.0 - exp(-delta * 6.0))
	moved.y = 0.0
	if _base in HEAVY and moved.length() > 0.2 * delta:
		_way = -1.0 if moved.dot((get_parent() as Node3D).global_basis.z) > 0.0 else 1.0
	_last = here
	_speed = lerpf(_speed, moved.length() / maxf(delta, 0.0001), 1.0 - exp(-delta * 10.0))


## Quique, inclinação na curva, coice do golpe e tranco do dano (enemy_motion.gd).
func _body_language(delta: float) -> void:
	var parent := get_parent() as Node3D
	var around := parent.global_basis.orthonormalized()
	var camera := get_viewport().get_camera_3d()
	var right := camera.global_basis.x if camera != null else Vector3.RIGHT
	var view := camera.global_basis.z.normalized() if camera != null else Vector3.BACK
	right.y = 0.0
	_motion.update(delta, ai_state, parent.global_position, -around.z, right.normalized(), _height)
	var offset := _motion.offset
	var tall := _motion.scale.y
	var wide := _motion.scale.x
	if attack_anim == "dive" and ai_state in ["windup", "dive"]:
		var gy := WorldTerrain.height_at(parent.global_position.x, parent.global_position.z)
		var air_k := clampf((parent.global_position.y - gy - 0.15) / 1.2, 0.0, 1.0)
		offset = offset.lerp(Vector3.ZERO, air_k)
		tall = lerpf(tall, 1.0, air_k)
		wide = lerpf(wide, 1.0, air_k)
	if ai_state in AIR:
		offset = Vector3.ZERO
		tall = 1.0
		wide = 1.0
	if _base in ["slime", "marsh_toad"] and ai_state == "lunge":
		offset.y += HOP_HEIGHT * sin(PI * clampf(_lunge / GameData.LUNGE_TIME, 0.0, 1.0))
	position = around.inverse() * offset
	if _feet != null and ai_state not in AIR:
		position.y -= _feet.sink
	_bank = lerpf(_bank, clampf(_yaw_rate * 0.62, -0.6, 0.6) if ai_state == "fly" else 0.0, 1.0 - exp(-delta * 3.0))
	var turn := 0.0
	if TURN_SMOOTH.has(_base):
		var facing := parent.global_rotation.y
		var before := facing if _yaw == INF else _yaw
		# preparando ou dando o golpe o corpo já tem de apontar para onde ele vai cair
		var quick := 1.0 if ai_state in ["chase", "takeoff", "fly", "land"] or _base in HEAVY else 2.5
		_yaw = lerp_angle(before, facing, 1.0 - exp(-delta * quick * float(TURN_SMOOTH[_base])))
		turn = angle_difference(facing, _yaw)
		_yaw_rate = lerpf(_yaw_rate, angle_difference(before, _yaw) / maxf(delta, 0.0001), 1.0 - exp(-delta * 14.0))
	if _base == "red_dragon" and _follow != null:
		_look_at_hero(delta, parent)
	if _follow != null:
		_follow.lag = -turn
		_follow.turn_rate = _yaw_rate
		_follow.calm = 1.0 if ai_state in ["chase", "takeoff", "fly", "land"] else 0.0
		_follow.lift = move_toward(_follow.lift, 1.0 if attack_anim == "howl" and ai_state in ["windup", "strike"] else 0.0, delta * 3.2)
		_follow.step(delta)
	# inclina em torno do eixo da câmera, e para a frente conforme corre
	var tilt := Basis((around.inverse() * view).normalized(), _motion.lean)
	var pitch := -0.1 * clampf(_speed / maxf(move_speed, 1.0), 0.0, 1.0) if _base != "slime" and not _motion.rigged else 0.0
	basis = Basis(Vector3.UP, turn) * tilt * Basis(Vector3.RIGHT, pitch) * Basis.from_scale(Vector3(wide, tall, wide))
	if _base == "red_dragon":
		basis = basis * _ground_basis(delta, parent, turn)
	if absf(_bank) > 0.002:   # em torno do peito, não dos pés
		var roll := Basis(Vector3.BACK, _bank)
		var chest := Vector3(0.0, _height * 0.45, 0.0)
		position += basis * (chest - roll * chest)
		basis = basis * roll


## Inclinação do corpo do dragão: a ladeira sob as patas, o embalo e a freada, a curva; no ar, sobe e desce de nariz.
func _ground_basis(delta: float, parent: Node3D, turn: float) -> Basis:
	var want := Vector2.ZERO
	var grounded := ai_state not in AIR and not (attack_anim == "dive" and ai_state in ["windup", "dive"])
	_surge = lerpf(_surge, clampf((_speed - _speed_was) / maxf(delta, 0.0001), -14.0, 14.0), 1.0 - exp(-delta * 7.0))
	_speed_was = _speed
	if grounded:
		var at := parent.global_position
		var ahead := -parent.global_basis.orthonormalized().rotated(Vector3.UP, turn).z
		var side := ahead.cross(Vector3.UP)
		var nose := WorldTerrain.height_at(at.x + ahead.x * 1.7, at.z + ahead.z * 1.7) - WorldTerrain.height_at(at.x - ahead.x * 1.7, at.z - ahead.z * 1.7)
		var hip := WorldTerrain.height_at(at.x + side.x, at.z + side.z) - WorldTerrain.height_at(at.x - side.x, at.z - side.z)
		want = Vector2(clampf(atan2(nose, 3.4), -0.32, 0.32) + _surge * 0.009 * _way, clampf(atan2(hip, 2.0) * 0.7, -0.22, 0.22) + clampf(_yaw_rate * _speed * 0.012, -0.12, 0.12))
	elif ai_state in AIR:
		want.x = clampf(atan2(_rise, maxf(_speed, 4.0)) * 0.6, -0.4, 0.4)
	_ground_tilt = _ground_tilt.lerp(want, 1.0 - exp(-delta * 5.5))
	return Basis(Vector3.RIGHT, _ground_tilt.x) * Basis(Vector3.BACK, _ground_tilt.y)


## Cabeça e pescoço seguem o herói mais próximo; no golpe quem manda é o clipe.
func _look_at_hero(delta: float, parent: Node3D) -> void:
	_gaze_next -= delta
	if _gaze_next <= 0.0:
		_gaze_next = 0.25
		_gaze_at = null
		var near := 20.0
		for hero: Node3D in get_tree().get_nodes_in_group("players"):
			var far := hero.global_position.distance_to(parent.global_position)
			if far < near and hero.visible and hero.call("is_alive"):
				near = far
				_gaze_at = hero
	var want := 0.0
	if is_instance_valid(_gaze_at):
		var to := _gaze_at.global_position - parent.global_position
		var off := angle_difference(_yaw if _yaw != INF else parent.global_rotation.y, atan2(-to.x, -to.z))
		# atrás demais do corpo ele desiste de olhar por cima do ombro
		want = clampf(off, -1.15, 1.15) * (1.0 - smoothstep(2.2, 2.9, absf(off)))
	want *= float({"chase": 1.0, "windup": 0.45, "recover": 0.6}.get(ai_state, 0.0))
	_follow.gaze = lerpf(_follow.gaze, want, 1.0 - exp(-delta * (5.0 if ai_state != "strike" else 14.0)))


## Pata no chão: baque, poeira e um tremor leve para quem está perto.
func _on_step(at: Vector3, running: bool) -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("step", at, _height, 0.0 if running else -5.0)
	if OrganicFx.enabled and running:
		OrganicFx.dust(get_parent().get_parent(), at, 2, 0.45, Color("8a7152"), 1.0, 0.5)
	if running and is_instance_valid(_gaze_at) and _gaze_at.is_multiplayer_authority() and _gaze_at.global_position.distance_to(at) < 11.0:
		get_tree().call_group("game_camera", "shake", 0.05)


## Patas cravadas enquanto anda, encara ou sopra; bote, mordida, rabo e voo são do clipe.
func _plant_feet(delta: float) -> void:
	_feet.active = true
	_feet.wanted = 1.0 if ai_state == "chase" or (attack_anim in ["breath", "roar", "rain"] and ai_state in ["windup", "strike", "recover"]) else 0.0
	var body := Transform3D(Basis(Vector3.UP, (_yaw if _yaw != INF else 0.0) + PI) * Basis.from_scale(_model.scale), (get_parent() as Node3D).global_position)
	var clip := String(_anim.assigned_animation)
	var length := maxf(_anim.current_animation_length, 0.01) if _anim.is_playing() else 1.0
	var phase := _anim.current_animation_position / length if _anim.is_playing() else 0.0
	_feet.step(delta, body, clip, phase, _anim.speed_scale / length, _way)


## Golem de Cristal: o pé esquerdo assenta no começo do ciclo e o direito na metade (golem_rig.py).
var _beat := 0


func _golem_steps() -> void:
	var clip := String(_anim.assigned_animation)
	if clip not in ["walk", "run"] or not _anim.is_playing():
		_beat = -1
		return
	var beat := int(fposmod(_anim.current_animation_position / maxf(_anim.current_animation_length, 0.01), 1.0) * 2.0)
	if beat != _beat and _beat >= 0:
		var foot := _skeleton.find_bone("footL" if beat == 0 else "footR")
		if foot >= 0:
			_on_step(WorldTerrain.snap((_skeleton.global_transform * _skeleton.get_bone_global_pose(foot)).origin), true)
	_beat = beat


func _play_clip() -> void:
	var clip := "idle"
	var speed := 1.0
	if attack_anim == "howl" and ai_state in ["windup", "strike", "recover"]:
		pass      # parado, de focinho para o alto (mob_follow.gd ergue o pescoço)
	elif ai_state == "windup":
		clip = _attack_clip("windup")
		speed = _anim.get_animation(clip).length / _windup
	elif ai_state == "strike" or ai_state == "lunge" or ai_state == "dive":
		clip = _attack_clip("attack")
	elif ai_state == "recover" and String(_anim.assigned_animation).begins_with("attack") and _anim.is_playing():
		return  # o golpe termina antes de voltar a andar
	elif ai_state in AIR and _anim.has_animation(ai_state):
		clip = ai_state
	else:
		var walk := float(WALK_MPS.get(_base, 1.5)) * _stride_scale
		# girando parado ele também pisa: o pé percorre o arco da virada
		var ground := maxf(_speed, absf(_yaw_rate) * _height * 0.32 if absf(_yaw_rate) > 0.7 else 0.0)
		if ground > 0.25:
			var running := _anim.has_animation("run") and _speed > walk * (1.3 if _anim.assigned_animation == "run" else 1.55)
			clip = "run" if running else "walk"
			speed = clampf(ground / (float(RUN_MPS.get(_base, 3.5)) * _stride_scale if running else walk), 0.6, 1.8)
			if _base in HEAVY:
				speed *= _way
	if clip == "fly":   # bate forte subindo, plana descendo
		speed = clampf(1.0 + _rise * 0.11, 0.55, 1.6)
	if _anim.assigned_animation != clip:
		var previous := String(_anim.assigned_animation)
		var moving_pair := previous in ["walk", "run"] and clip in ["walk", "run"]
		var phase := _anim.current_animation_position / maxf(_anim.get_animation(previous).length, 0.01) if moving_pair else 0.0
		var blend := 0.07 if clip.begins_with("attack") or clip.begins_with("windup") else 0.18
		if _base in HEAVY:      # corpo grande: junta as patas antes do golpe e volta devagar
			blend = 0.2 if clip.begins_with("windup") else (0.08 if clip.begins_with("attack") else 0.34)
		_anim.play(clip, blend)
		if moving_pair:
			_anim.seek(fposmod(phase, 1.0) * _anim.get_animation(clip).length, true)
	elif not _anim.is_playing() and clip in ["idle", "walk", "run", "fly"]:
		_anim.play(clip, 0.15)
	_anim.speed_scale = speed


## Golpes sem clipe próprio usam o de outro: rugir e chamar a chuva erguem o pescoço como no sopro.
const CLIP_OF := {"roar": "breath", "rain": "breath"}


func _attack_clip(phase: String) -> String:
	var own := "%s_%s" % [phase, attack_anim]
	if not _anim.has_animation(own) and CLIP_OF.has(attack_anim):
		own = "%s_%s" % [phase, CLIP_OF[attack_anim]]
	if not attack_anim.is_empty() and _anim.has_animation(own):
		return own
	own = "%s_%s" % [phase, _cue]
	return own if not _cue.is_empty() and _anim.has_animation(own) else phase


## Zoifly: bate as asas (mais rápido ao preparar o raio e no bote).
func _flap() -> void:
	var fast := ai_state in ["windup", "lunge", "strike"]
	var flap := sin(_clock * (22.0 if fast else 11.0)) * 0.55
	for wing: Node3D in _wings:
		var side := 1.0 if wing.name == "wingL" else -1.0
		# gira em torno do ombro; asas em V para trás: planas, sumiriam de fio
		var pivot := Vector3(side * 0.3, 0.9, 0.0)
		var turn := Basis(Vector3.UP, side * 0.65) * Basis(Vector3.BACK, side * flap)
		wing.transform = Transform3D(turn, pivot - turn * pivot)

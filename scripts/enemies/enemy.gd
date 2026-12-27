extends CharacterBody3D
## Night creature. The server runs the AI and the hits; every peer animates the
## replicated position/state and draws the ground warnings it receives.

const Online := preload("res://scripts/multiplayer/online_state.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const Models = preload("res://scripts/enemies/enemy_models.gd")
const DesertBeasts = preload("res://scripts/enemies/desert_beasts.gd")
const AnimeInk = preload("res://scripts/combat/anime_ink.gd")
const Telegraph = preload("res://scripts/combat/telegraph.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const MobModelVisual = preload("res://scripts/enemies/mob_model_visual.gd")
const SpriteVisual = preload("res://scripts/enemies/sprite_enemy_visual.gd")
const CreatureFx = preload("res://scripts/combat/creature_fx.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const EnemyMotion = preload("res://scripts/enemies/enemy_motion.gd")
const MobPowers = preload("res://scripts/combat/mob_powers_fx.gd")
const SentinelMotion = preload("res://scripts/enemies/sentinel_motion.gd")
const VisualSleep = preload("res://scripts/world/visual_sleep.gd")

@export var kind := "wolf"
var roam_origin := Vector3.ZERO
var raid_target := ""
var encounter := ""
const WAYSTONE_LEASH := 14.5
# Replicated by the MultiplayerSynchronizer.
@export var health := 1.0
@export var max_health := 1.0
@export var state := "chase"
## Marcas do combo (0..GameData.MARK_MAX): o servidor põe e estoura, todos veem.
@export var marks := 0
## Elemento da última marca: 0 = comum (azul), 1 = Brasa (laranja), 2 = Carga (amarelo).
@export var mark_kind := 0
## Um golpe pesado agora quebra a preparação (o anel de trava pisca).
@export var interruptible := false

var data: Dictionary
var radius := 0.5

var _model: Dictionary
var _model_root: Node3D
var _sprite_visual: Node3D
var _bar: ShaderMaterial
var _walk_phase := 0.0
var _last_position := Vector3.ZERO
var _speed_visual := 0.0
var _last_health := -1.0
var _flash := 0.0
var _bar_timer := 0.0
var _visual_attack_shape := ""
## Body language of the low-poly creatures (sprites keep their own).
var _poly_motion: EnemyMotion
var _spawned := false
var _seen_state := ""
## Diegetic warning style of the attack being shown ("" = painted marker).
var _visual_cue := ""
var _sfx_cd := 0.0
var _alert_sfx_at := 0
var _visual_recover := 0.7
var _active_cue: Node3D
var _last_blow_dir := Vector3.ZERO

# Server-only AI state.
var _director: Node
var _target_pos := Vector3.ZERO
var _target_player: Node3D
var _target_structure := ""
var _retarget := 0.0
## A player who vanished (Assassin smoke) is ignored for a moment.
var _ignore_player: Node3D = null
var _ignore_time := 0.0
var _state_time := 0.0
var _attack_index := 0
var _attack: Dictionary
var _attack_origin := Vector3.ZERO
var _attack_yaw := 0.0
var _attack_cd := 0.35
## Bosses tied to a lair recover after the party disengages, preventing
## repeated ranged attacks from outside the encounter area.
var _lair_reset_time := 0.0
var _slow := 0.0
var _rooted := 0.0
var _taunt_player: Node3D
var _taunt_time := 0.0
var _knock := Vector3.ZERO
var _stagger := 0.0          # tropeça um instante ao apanhar: anda devagar, o golpe "pesa"
var _interrupt_ready := 0.0  # depois de interrompido, fica um tempo sem poder ser de novo
const INTERRUPT_COOLDOWN := 3.0
## Quem apanha de longe (mago e patrulheiro) tropeça uma vez e aguenta os tiros seguintes por
## um tempo, quase sem ser empurrado, e corre para alcançar quem atirou. Poder que empurra
## de propósito (knock a partir de PUSH_POWER) continua inteiro.
const FAR_POISE := 1.6
const FAR_STAGGER := 0.12
const FAR_KNOCK := 0.25
const BIG_BODY := 0.85      # bicho grande nem se mexe com tiro comum
const PUSH_POWER := 4.9
const RUSH_SPEED := 1.3
const RUSH_SECONDS := 1.6
const RUSH_GAP := 3.5
var _poise := 0.0
var _rush := 0.0
var _mark_time := 0.0
var _pips: MeshInstance3D
var _bar_y := 1.5
var _blocked_structure := ""
var _blocked_time := 0.0
var _lunge_hits: Dictionary = {}
var _dive_offset := 0.0
var _dive_target := Vector3.ZERO
var _dive_air_pos := Vector3.ZERO
var _dive_from := Vector3.ZERO
var _enrage_dive_done := false
var _fury_done := false
# --- Corpo pesado ("weight" em game_data): dragões ---
var _gait := 0.0            # m/s para a frente do corpo (negativo = recuando)
var _spin := 0.0            # rad/s
var _plan: Dictionary = {}  # golpe que ele resolveu dar
var _plan_time := 0.0
var _turn_wait := 0.0       # segundos virando para o alvo antes do golpe
var _brake_from := Vector3.ZERO
var _last_anims: Array[String] = []
var _prowl := 0.0           # segundos rondando o herói
var _blows_to_prowl := 4
const FACE_FIRST := 0.55    # rad: só ataca de frente; antes disso vira o corpo
const TURN_PATIENCE := 1.3
const GRACE_STOP := 2.6     # m: freando para o golpe, não encosta mais que isto no herói
var _burns: Array[Dictionary] = []      # chão em chamas deste bicho (só no anfitrião)
## Fúria dos chefes com "fury_at" nos dados (dragões): mais rápido, e se recompõe mais cedo.
const FURY_SPEED := 1.12
const FURY_RECOVER := 0.85
## Length of the current projectile line (soul bolt, acid spit) after trees,
## rocks and walls cut it short; -1 when the attack is not a projectile.
var _line_length := -1.0
const PROJECTILE_FX := ["soul_bolt", "acid_spit", "frost_spit", "eye_beam", "snowball", "ice_shards", "web_shot", "tongue"]
var _backing := false
# Tactical AI memory: aggro persistence when hit from afar, obstacle steering, flanking.
var _provoked_player: Node3D = null
var _provoked_time := 0.0
var _flank_sign := 1.0
var _angle_time := 0.0
var _angled_for: Node3D
var _avoid_sign := 0.0
var _avoid_timer := 0.0
var _stuck_timer := 0.0
var _last_progress_pos := Vector3.ZERO
var _strafe_timer := 0.0
var _los_ok := true
var _los_wait := 0.0
var _los_target: Node3D = null
var _steer_dir := Vector3.ZERO
var _steer_in := Vector3.ZERO
var _steer_pos := Vector3.ZERO
var _steer_wait := 0.0


## Nível vindo da região (0 bônus no nível 1); definido no nascimento.
var level := 1
var _base := ""
## Golem das runas (Sentinela): animação local e fase de fúria.
const SENTINEL_ENRAGE_AT := 0.45
const SENTINEL_ROAR_TIME := 1.15
var _anim_state := ""
var _anim_t := 0.0
var _visual_windup := 0.9
var _roar_t := 0.0
var _was_enraged := false
var _sentinel_motion: SentinelMotion
var _roar_hold := 0.0   # servidor: parado enquanto ruge
## Na fúria anda mais rápido e se recupera mais cedo; o preparo continua igual (legível).
const SENTINEL_ENRAGE_SPEED := 1.22
const SENTINEL_ENRAGE_RECOVER := 0.78   # espécie base (goblin_dark -> goblin)


## Níveis que multiplicam vida e dano; com "fixed_level" a tabela já traz os números finais.
func _levels_up() -> float:
	return 0.0 if data.has("fixed_level") else GameData.power_levels(level)


func _damage_of(attack: Dictionary) -> float:
	return float(attack["damage"]) * (1.0 + GameData.ENEMY_DAMAGE_PER_LEVEL * _levels_up()) * (1.0 + GameData.PARTY_DAMAGE * (power - 1))


## Servidor online: quem luta contra este bicho. Ele fica mais forte a cada pessoa, sem perder a
## proporção da vida, e só volta ao normal quando a luta esfria.
const FIGHT_REACH := 45.0
const FIGHT_COLD_MS := 20000
var power := 1
var fighters := {}      # quem bateu nele nesta luta
var _last_fight := 0


func _join_fight(source: Node3D) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_fight > FIGHT_COLD_MS:
		fighters.clear()
		_set_power(1)
	_last_fight = now
	fighters[int(source.call("peer_id"))] = true
	_set_power(maxi(power, credited().size()))


## Quem bateu nele e o grupo de cada um, se estiver por perto: contam na força e dividem o prêmio.
func credited() -> Array[int]:
	var found: Array[int] = []
	var party: Node = _director.get("party")
	for peer: int in fighters:
		var body: Node3D = _director.call("player_for_peer", peer)
		if body == null or body.global_position.distance_to(global_position) > FIGHT_REACH:
			continue
		for other: int in party.call("near", peer, global_position, FIGHT_REACH):
			if not other in found:
				found.append(other)
	return found


func _set_power(value: int) -> void:
	value = clampi(value, 1, GameData.PARTY_POWER_MOST)
	if value == power:
		return
	var each := float(data.get("party_health", GameData.PARTY_BOSS_HEALTH if data.get("boss", false) or encounter == "waystone" else GameData.PARTY_HEALTH))
	var grow := (1.0 + each * (value - 1)) / (1.0 + each * (power - 1))
	power = value
	max_health *= grow
	health *= grow


func _ready() -> void:
	data = GameData.ENEMIES.get(kind, GameData.ENEMIES["wolf"])
	_base = GameData.base_kind(kind)
	radius = float(data["radius"])
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = 1
	var shape := CapsuleShape3D.new()
	shape.radius = radius * 0.8
	shape.height = maxf(radius * 2.2, 1.0)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = shape.height * 0.5
	add_child(collider)

	_model_root = LowPoly.group("Model", self)
	var bar_y := 1.5
	if kind in DesertBeasts.KINDS:
		_model = DesertBeasts.build(kind,_model_root)
		bar_y = float(_model.bar)
		_poly_motion = EnemyMotion.new()
		_poly_motion.set_kind(_base)
		_poly_motion.rigged = true
	elif MobModelVisual.has_model(kind):
		var mv := MobModelVisual.new()
		mv.enemy_kind = kind
		mv.move_speed = float(data["speed"])
		_model_root.add_child(mv)
		_sprite_visual = mv
		bar_y = mv.bar_height()
	elif SpriteVisual.has_sprites(kind):
		var sv := SpriteVisual.new()
		sv.enemy_kind = kind
		sv.move_speed = float(data["speed"])
		_model_root.add_child(sv)
		_sprite_visual = sv
		bar_y = sv.bar_height()
	else:
		_model = Models.build(_base, _model_root)
		AnimeInk.ensure_inner_lines(self)
		bar_y = float(_model.get("bar", 1.5))
		_poly_motion = EnemyMotion.new()
		_poly_motion.set_kind(_base)
		_poly_motion.rigged = _model.has("runes")      # os pés dele ficam cravados: nada de quique
	_bar_y = bar_y
	_bar = LowPoly.health_bar(self, bar_y, Color(0.9, 0.25, 0.2), 1.6 if data.get("boss", false) else 0.85)
	_bar.set_shader_parameter("visible_alpha", 0.0)
	if (not data.get("boss", false) or data.has("fixed_level")) and encounter != "waystone":
		_add_level_tag(bar_y)
	_last_position = global_position
	_last_progress_pos = global_position
	_flank_sign = -1.0 if (name.hash() & 1) == 0 else 1.0
	_director = get_tree().get_first_node_in_group("director")

	if multiplayer.is_server():
		var roster := get_tree().get_nodes_in_group("players")
		var players := roster.size()
		if encounter == "waystone":
			players = 0
			for player: Node3D in roster:
				if player.call("is_alive") and player.global_position.distance_to(roam_origin) < 24.0:
					players += 1
		if Online.serving:      # aqui a força vem de quem luta (_join_fight)
			players = 1
		var scale_hp := 1.0 + float(data.get("party_health", 0.45)) * maxf(players - 1, 0) if data.get("boss", false) else 1.0 + 0.25 * maxf(players - 1, 0)
		max_health = float(data["health"]) * GameData.ENEMY_HEALTH * scale_hp * (1.0 + GameData.ENEMY_HEALTH_PER_LEVEL * _levels_up())
		health = max_health
	# Spawn rising from the rift.
	_model_root.scale = Vector3.ONE * 0.2
	var tween := create_tween()
	tween.tween_property(_model_root, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void: _spawned = true)


func is_alive() -> bool:
	return health > 0.0 and is_inside_tree()


## Mob comum: sente empurrão, tropeça e tem a preparação quebrada.
func is_small() -> bool:
	return not bool(data.get("boss", false)) and encounter != "waystone"


## Todas as máquinas: o golpe encostou. `way` é o lado para onde ele empurra e `hold` quantos
## segundos o corpo trava (só na aparência; a IA segue igual).
func feel_hit(way: Vector3, hold: float, power := 1.0) -> void:
	if _sprite_visual != null and _sprite_visual.has_method("feel_hit"):
		_sprite_visual.call("feel_hit", way, hold if is_small() else hold * 0.5, power)
	elif _poly_motion != null:
		_poly_motion.hit(way, power)


## Servidor: um acerto do combo básico marca o inimigo e renova o prazo.
func add_mark(kind := 0) -> void:
	if not is_alive():
		return
	mark_kind = kind
	marks = mini(marks + 1, GameData.MARK_MAX)
	_mark_time = GameData.MARK_SECONDS


## Servidor: tira todas as marcas e devolve quantas eram.
func consume_marks() -> int:
	var count := marks
	marks = 0
	_mark_time = 0.0
	return count


func _update_mark_pips() -> void:
	var shown := marks if is_alive() else 0
	if _pips == null:
		if shown <= 0:
			return
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/mark_pips.gdshader")
		mat.set_shader_parameter("total", GameData.MARK_MAX)
		mat.render_priority = 11
		var quad := QuadMesh.new()
		quad.size = Vector2(1.08, 0.38)
		_pips = MeshInstance3D.new()
		_pips.name = "MarkPips"
		_pips.mesh = quad
		_pips.material_override = mat
		_pips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pips.position = Vector3(0, _bar_y + 0.58, 0)
		_pips.extra_cull_margin = 2.0
		add_child(_pips)
	_pips.visible = shown > 0
	(_pips.material_override as ShaderMaterial).set_shader_parameter("count", shown)
	(_pips.material_override as ShaderMaterial).set_shader_parameter("lit_color",
			[Color(0.42, 0.89, 1.0), Color(1.0, 0.5, 0.14), Color(1.0, 0.96, 0.6)][mark_kind])


# --- Visuals (every peer) ------------------------------------------------------

func _exit_tree() -> void:
	if is_instance_valid(_active_cue):
		_active_cue.queue_free()
	_active_cue = null


var _last_bar_alpha := -1.0
var _last_bar_ratio := -1.0


func _set_bar(alpha: float, ratio: float) -> void:
	if absf(alpha - _last_bar_alpha) > 0.001:
		_last_bar_alpha = alpha
		_bar.set_shader_parameter("visible_alpha", alpha)
	if alpha > 0.0 and absf(ratio - _last_bar_ratio) > 0.001:
		_last_bar_ratio = ratio
		_bar.set_shader_parameter("ratio", ratio)


func _process(delta: float) -> void:
	if Online.serving or _model_root == null:
		return
	if _sprite_visual != null and state == "chase" and _seen_state == "chase" and marks == 0 and _last_health >= 0.0 and absf(health - _last_health) <= 0.01 and _bar_timer <= 0.0 and VisualSleep.can_sleep(self, 6.0):
		_last_position = global_position
		return
	_update_mark_pips()
	var moved := global_position - _last_position
	moved.y = 0.0
	_last_position = global_position
	_speed_visual = lerpf(_speed_visual, moved.length() / maxf(delta, 0.0001), 1.0 - exp(-delta * 10.0))
	var stride := clampf(_speed_visual / float(data["speed"]), 0.0, 1.3)
	if state != _seen_state:
		# A charge starts: a ribbon of dust / embers / sparks follows the body.
		if state == "lunge":
			CreatureFx.lunge_start(get_parent().get_parent(), self, _base)
		elif state == "dive":
			CreatureFx.dive_start(get_parent().get_parent(), self, _base)
		_seen_state = state
	if _sprite_visual != null:
		_sprite_visual.set("stride", stride)
		_sprite_visual.set("ai_state", state)
		if _last_health >= 0.0 and health < _last_health - 0.01:
			_sprite_visual.call("trigger_hit")
			_bar_timer = 3.0
		_last_health = health
		_bar_timer = maxf(0.0, _bar_timer - delta)
		var show_sprite_bar := 1.0 if data.get("boss", false) or _bar_timer > 0.0 or health < max_health * 0.999 else 0.0
		_set_bar(0.0 if encounter == "waystone" else show_sprite_bar, clampf(health / maxf(max_health, 1.0), 0.0, 1.0))
		return
	_walk_phase = fposmod(_walk_phase + delta * (5.0 + _speed_visual * 2.2), TAU)
	if kind in DesertBeasts.KINDS:
		DesertBeasts.animate(_model,state,delta,stride,_walk_phase)
	elif _model.has("runes"):
		_animate_sentinel(delta)
	else:
		_animate_generic(delta, stride)
	if _poly_motion != null and _spawned:
		if EnemyMotion.enabled:
			var cam := get_viewport().get_camera_3d()
			var right := cam.global_basis.x if cam != null else Vector3.RIGHT
			right.y = 0.0
			_poly_motion.update(delta, state, global_position, -global_basis.z, right.normalized(), float(_model.get("bar", 1.5)) - 0.3)
			# Low-poly bodies take the offset in their own space and squash along Y.
			_model_root.position = global_basis.orthonormalized().inverse() * _poly_motion.offset
			var sq := _poly_motion.scale
			_model_root.scale = Vector3(sq.x, sq.y, sq.x)
		else:
			_model_root.position = Vector3.ZERO
			_model_root.scale = Vector3.ONE

	if _last_health >= 0.0 and health < _last_health - 0.01:
		_flash = 1.0
		_bar_timer = 3.0
		if _poly_motion != null:
			_poly_motion.hit()
	_last_health = health
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 5.0)
		for mat: StandardMaterial3D in _model["materials"]:
			mat.emission_enabled = _flash > 0.0
			mat.emission = Color(1, 1, 1)
			mat.emission_energy_multiplier = _flash * 1.4
	_bar_timer = maxf(0.0, _bar_timer - delta)
	var show_bar := 1.0 if data.get("boss", false) or _bar_timer > 0.0 or health < max_health * 0.999 else 0.0
	_set_bar(0.0 if encounter == "waystone" else show_bar, clampf(health / maxf(max_health, 1.0), 0.0, 1.0))


func _animate_generic(delta: float, stride: float) -> void:
	var spider: bool = _model.get("spider", false)
	for entry: Array in _model["legs"]:
		var leg: Node3D = entry[0]
		var swing := sin(_walk_phase + float(entry[1])) * 0.55 * stride
		if spider:
			leg.rotation.y = swing * 0.6
			leg.rotation.z = absf(cos(_walk_phase + float(entry[1]))) * 0.25 * stride
		else:
			leg.rotation.x = swing
	var body: Node3D = _model["body"]
	var base_y: float = body.get_meta("base_y", body.position.y)
	body.set_meta("base_y", base_y)
	var bob := absf(sin(_walk_phase)) * 0.05 * stride
	var lean := 0.0
	var arm_raise := 0.0
	match state:
		"windup":
			lean = 0.22
			arm_raise = 2.4
			bob += sin(Time.get_ticks_msec() * 0.04) * 0.015
		"strike", "lunge":
			lean = -0.35
			arm_raise = 0.6
	body.rotation.x = lerpf(body.rotation.x, lean, 1.0 - exp(-delta * 14.0))
	body.position.y = base_y + bob
	var arm_index := 0
	for arm: Node3D in _model["arms"]:
		var pose := Vector3(arm_raise, 0.0, 0.0)
		arm.rotation = arm.rotation.lerp(pose, 1.0 - exp(-delta * 12.0))
		arm_index += 1
	if _model.has("heart"):
		var heart: StandardMaterial3D = _model["heart"]
		var enraged := health <= max_health * 0.45
		heart.emission_energy_multiplier = (2.30 if enraged else 1.10) + (0.42 if state == "windup" else 0.10) * sin(_walk_phase * 1.5)


## Golem das runas: o corpo é de sentinel_motion.gd; aqui ficam as runas (acendem até o
## impacto e apagam na recuperação, a hora de bater), as pedras em volta e o rugido da fúria.
func _animate_sentinel(delta: float) -> void:
	if state != _anim_state:
		_anim_state = state
		_anim_t = 0.0
	_anim_t += delta
	var enraged := health <= max_health * SENTINEL_ENRAGE_AT
	if enraged and not _was_enraged and _spawned and health > 0.0:
		_roar_t = SENTINEL_ROAR_TIME
		_sentinel_roar_fx()
	_was_enraged = enraged
	_roar_t = maxf(0.0, _roar_t - delta)
	if _sentinel_motion == null:
		_sentinel_motion = SentinelMotion.new(_model_root, _model)
		_sentinel_motion.stepped.connect(_on_sentinel_step)
	_sentinel_motion.update(delta, state, _visual_attack_shape, _anim_t, _visual_windup, _roar_t / SENTINEL_ROAR_TIME)
	var orbit: Node3D = _model["orbit"]
	var now := Time.get_ticks_msec() * 0.001
	var u := clampf(_anim_t / maxf(_visual_windup, 0.1), 0.0, 1.0)
	var eased := u * u * (3.0 - 2.0 * u)
	var glow := 2.3 if enraged else 1.1
	if _roar_t > 0.0:
		glow = 2.3 + 4.0 * sin((1.0 - _roar_t / SENTINEL_ROAR_TIME) * PI)
	elif state == "windup":
		glow += 3.2 * u * u
	elif state == "strike" and _anim_t < 0.4:
		glow += 4.0 * (1.0 - _anim_t * 2.5)
	elif state in ["strike", "recover"]:
		glow *= 0.35
	# Pedras rúnicas: giram, se fecham no preparo e disparam na fúria.
	var spin := 2.6 if enraged else 0.8
	if state == "windup":
		spin += 3.5 * u
	orbit.rotation.y += delta * spin
	var pull := 1.0 - 0.4 * eased if state == "windup" else 1.0
	orbit.scale = orbit.scale.lerp(Vector3(pull, 1.0, pull), 1.0 - exp(-delta * 8.0))
	orbit.position.y = 1.55 + sin(now * 1.3) * 0.08
	# Brilho: âmbar no normal, brasa vermelha na fúria.
	var heart: StandardMaterial3D = _model["heart"]
	var crystal: StandardMaterial3D = _model["crystal"]
	var hue := Color("#ff4a24") if enraged else Color("#ffb760")
	heart.albedo_color = heart.albedo_color.lerp(hue, 1.0 - exp(-delta * 4.0))
	heart.emission = heart.albedo_color
	var flicker := 0.12 * sin(now * (9.0 if enraged else 3.0))
	heart.emission_energy_multiplier = lerpf(heart.emission_energy_multiplier, glow + flicker, 1.0 - exp(-delta * 18.0))
	crystal.emission = heart.albedo_color
	crystal.emission_energy_multiplier = 0.35 + heart.emission_energy_multiplier * 0.3


func _sentinel_enraged() -> bool:
	return _base == "waystone_sentinel" and health <= max_health * SENTINEL_ENRAGE_AT


func _recover_time() -> float:
	var recover := float(_attack.get("recover", 0.7))
	if night_fierce():
		recover *= GameData.NIGHT_RECOVER
	if in_fury():
		recover *= FURY_RECOVER
	if _frenzy > 0.0:
		recover *= FRENZY_RECOVER
	return recover * SENTINEL_ENRAGE_RECOVER if _sentinel_enraged() else recover


## Segunda fase; vale em todas as máquinas, porque só depende da vida.
func in_fury() -> bool:
	return data.has("fury_at") and health <= max_health * float(data["fury_at"])


func _sentinel_roar_fx() -> void:
	var parent := get_parent().get_parent() if get_parent() != null else null
	if parent == null:
		return
	var ground := WorldTerrain.snap(global_position)
	if OrganicFx.enabled:
		OrganicFx.shockwave(parent, ground, 5.2, Color(1.0, 0.42, 0.2, 0.7), {"time": 0.6, "scorch": 0.0, "thickness": 0.2})
		OrganicFx.dust(parent, ground, 16, 3.0, Color("9a9480"), 2.4, 1.4)
		OrganicFx.embers(parent, global_position + Vector3(0, 2.4, 0), Color("ff5a2a"), 22, 1.8, 1.2, 1.2)
	get_tree().call_group("game_camera", "shake", 0.3)
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("creature", kind, "idle", global_position, 4.0)


## Pisada da Sentinela: baque, poeira e tremor para quem está perto.
func _on_sentinel_step(at: Vector3, power: float) -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("step", at, 3.4, lerpf(-7.0, 0.0, clampf(power, 0.0, 1.0)))
	if OrganicFx.enabled:
		OrganicFx.dust(get_parent().get_parent(), at, 3, 0.4, Color("857a64"), 0.6, 0.6)
	var me: Node3D = _director.call("player_for_peer", multiplayer.get_unique_id()) if _director != null else null
	if power > 0.7 and me != null and me.global_position.distance_to(at) < 9.0:
		get_tree().call_group("game_camera", "shake", 0.04)


## Voz do bicho (SoundManager.VOICES): "idle", "hurt"... ou "wing", a batida de asas.
@rpc("authority", "call_local", "unreliable")
func _rpc_mob_sfx(what: String) -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		if what == "wing":
			sm.call("play_3d", "wing", global_position, 40.0, 3.0)
		else:
			sm.call("creature", kind, what, global_position)


## Percebeu alguém agora: avisa com a voz, no máximo uma vez a cada 9 s.
func _announce() -> void:
	if Time.get_ticks_msec() > _alert_sfx_at:
		_alert_sfx_at = Time.get_ticks_msec() + 9000
		_rpc_mob_sfx.rpc("idle")


@rpc("authority", "call_local", "reliable")
func _rpc_telegraph(shape: String, origin: Vector3, yaw: float, params: Dictionary, duration: float) -> void:
	if Online.serving:
		return
	_visual_attack_shape = shape
	if kind in DesertBeasts.KINDS:
		_model["shape"] = shape
		_model["dive"] = str(params.get("anim","")) == "dive"
		_model["prepare"] = maxf(.01,duration)
		_model["elapsed"] = 0.
	if is_instance_valid(_active_cue):
		_active_cue.queue_free()
	_active_cue = null
	var parent := get_parent().get_parent()
	# Attacks with their own diegetic warning ("cue") skip the painted marker;
	# the old look keeps it.
	_visual_cue = str(params.get("cue", "")) if OrganicFx.enabled else ""
	var harmless := bool(params.get("harmless", false))      # o perigo vem depois, com aviso próprio
	if not _visual_cue.is_empty() and not harmless:
		_active_cue = CreatureFx.spawn_cue(parent, self, _base, _visual_cue, shape, origin, yaw, params, duration)
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("creature", kind, "attack", global_position)
	if data.has("cries") and randf() < 0.3:
		Fx.floating_text(parent, global_position + Vector3.UP * (_bar_y + 0.5), str((data["cries"] as Array).pick_random()), Color("#c9b2ff"), 26)
	if _active_cue == null and not harmless:
		_visual_cue = ""
		_active_cue = Telegraph.spawn(parent, shape, origin, yaw, params, duration)
	# The body and the scene announce the blow for exactly as long as the warning.
	var recover := float(params.get("recover", 0.7))
	var clip_dur := float(params.get("windup_clip", duration))
	_anim_state = ""      # Sentinela: o preparo recomeça do zero
	_visual_recover = recover
	_visual_windup = clip_dur
	if _sprite_visual != null:
		_sprite_visual.set("attack_anim", str(params.get("anim", "")))
		_sprite_visual.call("begin_windup", clip_dur, recover, _visual_cue)
	elif _poly_motion != null:
		_poly_motion.begin_windup(clip_dur, recover, _visual_cue)
	CreatureFx.windup(parent, self, _base, shape, origin, yaw, params, clip_dur)


@rpc("authority", "call_local", "reliable")
func _rpc_cancel_telegraph(from_dir: Vector3) -> void:
	if Online.serving:
		return
	if is_instance_valid(_active_cue):
		_active_cue.queue_free()
	_active_cue = null
	_visual_cue = ""
	if _sprite_visual != null:
		_sprite_visual.call("trigger_hit", from_dir)
	elif _poly_motion != null:
		_poly_motion.hit()
		_flash = 1.0
	var parent := get_parent().get_parent() if get_parent() != null else null
	if parent != null and OrganicFx.enabled:
		OrganicFx.sparks(parent, global_position + Vector3(0.0, 0.9, 0.0), from_dir, Color("ffe29a"), 6, 3.2)


## Spell effects of caster attacks ("fx" in the attack): a bolt of soul fire
## running down the whole line, or a grave bursting open under the circle.
@rpc("authority", "call_local", "unreliable")
func _rpc_spell_fx(fx: String, origin: Vector3, forward: Vector3, length: float, offset: float, impact_radius: float) -> void:
	if Online.serving:
		return
	var parent := get_parent().get_parent()
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("creature_spell", fx, origin + forward * (offset if impact_radius > 0.0 else 1.0))
	if CreatureFx.spell(parent, self, fx, origin, forward, length, offset, impact_radius):
		if fx == "grave_burst":
			var at := origin + forward * offset
			var me: Node3D = _director.call("player_for_peer", multiplayer.get_unique_id()) if _director != null else null
			if me != null and me.global_position.distance_to(at) < impact_radius + 4.0:
				get_tree().call_group("game_camera", "shake", 0.2)
		return
	match fx:
		"soul_bolt":
			var d := 0.8
			while d <= length:
				PixelFx.emit(parent, origin + forward * d + Vector3(0, 0.7, 0), "soul_fire", forward)
				d += 1.4
			PixelFx.emit(parent, origin + forward * length + Vector3(0, 0.5, 0), "grave_burst")
		"acid_spit":
			var d := 0.6
			while d <= length:
				PixelFx.emit(parent, origin + forward * d + Vector3(0, 0.35, 0), "acid_spit", forward)
				d += 1.2
		"eye_beam":
			var d := 0.7
			while d <= length:
				PixelFx.emit(parent, origin + forward * d + Vector3(0, 0.9, 0), "eye_beam", forward)
				d += 1.2
		"arc_slash":
			PixelFx.emit(parent, origin + forward * 1.4 + Vector3(0, 0.85, 0), "arc_slash", forward)
			Fx.ring(parent, origin + forward * 1.2, 1.8, Color(0.36, 0.92, 1.0, 0.7))
		"flame_sting":
			PixelFx.emit(parent, origin + forward * 1.3 + Vector3(0, 0.75, 0), "flame_sting", forward)
			Fx.ring(parent, origin + forward * 1.1, 1.6, Color(1.0, 0.48, 0.12, 0.75))
		"grave_burst":
			var at := origin + forward * offset
			PixelFx.emit(parent, at + Vector3(0, 0.15, 0), "grave_burst")
			Fx.ring(parent, at, impact_radius, Color(0.55, 0.95, 0.75, 0.75))
			var player: Node3D = _director.call("player_for_peer", multiplayer.get_unique_id()) if _director != null else null
			if player != null and player.global_position.distance_to(at) < impact_radius + 4.0:
				get_tree().call_group("game_camera", "shake", 0.2)


@rpc("authority", "call_local", "unreliable")
func _rpc_strike_fx(origin: Vector3, big: bool, impact_radius: float, shape := "", forward := Vector3.ZERO, reach := 0.0, angle := 0.0, lunge := false) -> void:
	if Online.serving:
		return
	var parent := get_parent().get_parent()
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("creature_blow", kind, shape, big, bool(CreatureFx.look(self, _base).get("ice", false)), origin)
	if OrganicFx.enabled and not shape.is_empty():
		CreatureFx.strike(parent, self, _base, shape, origin, forward, reach, angle, impact_radius, lunge)
		if not _visual_cue.is_empty():
			CreatureFx.cue_impact(parent, self, _base, _visual_cue, origin, impact_radius, _visual_recover)
			_visual_cue = ""
		# No "heavy-landing" sheet here: it is drawn side-on (debris flying along
		# a horizontal line) and reads as a row of dashes from the 2.5D camera.
		# The ground answers with the shock, cracks, dust and stones instead.
		var me: Node3D = _director.call("player_for_peer", multiplayer.get_unique_id()) if _director != null else null
		var near := me != null and me.global_position.distance_to(origin) < maxf(impact_radius, 2.0) + 5.0
		if big and near and (shape == "circle" or shape == "line"):
			get_tree().call_group("game_camera", "shake", 0.38 if encounter != "waystone" else 0.33)
		elif big and near:
			get_tree().call_group("game_camera", "shake", 0.18)
		return
	if encounter == "waystone":
		PixelFx.emit(parent, origin + Vector3.UP * 0.15, "sentinel_rupture" if impact_radius > 0.0 else "impact_big")
		if impact_radius > 0.0:
			Fx.ring(parent, origin, impact_radius, Color("#ffbc7070"), 0.44)
			var player: Node3D = _director.call("player_for_peer", multiplayer.get_unique_id())
			if player != null and player.global_position.distance_to(origin) < impact_radius + 5.0:
				get_tree().call_group("game_camera", "shake", 0.33)
		return
	PixelFx.emit(parent, origin + Vector3(0, 0.15, 0), "boss_slam" if big else "enemy_slam")
	if big:
		Fx.ring(parent, origin, 3.0, Color(0.9, 0.6, 1.0, 0.8))
		get_tree().call_group("game_camera", "shake", 0.38)


# --- Server AI ----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or not is_alive():
		return
	if _far_ai_skip(delta):
		return
	delta += _far_ai_banked
	_far_ai_banked = 0.0
	# Ground mobs cannot swim. Recover legacy spawns/knockback on dry ground,
	# and guard every movement path (including lunges) before crossing a bank.
	if WorldTerrain.is_deep_water(global_position) \
			and global_position.y < WorldTerrain.water_surface_at(global_position) + 0.25:
		global_position = WorldTerrain.nearest_dry_position(global_position)
		velocity = Vector3.ZERO
		_knock = Vector3.ZERO
		state = "chase"
		_state_time = 0.0
	_state_time += delta
	if not _burns.is_empty():
		_tick_burns()
	if not _traps.is_empty():
		_tick_traps()
	_mark_time = maxf(0.0, _mark_time - delta)
	if marks > 0 and _mark_time <= 0.0:
		marks = 0
	interruptible = state == "windup" and _interrupt_ready <= 0.0 and is_small()
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_slow = maxf(0.0, _slow - delta)
	_rooted = maxf(0.0, _rooted - delta)
	_ignore_time = maxf(0.0, _ignore_time - delta)
	_taunt_time = maxf(0.0, _taunt_time - delta)
	_blocked_time = maxf(0.0, _blocked_time - delta)
	_provoked_time = maxf(0.0, _provoked_time - delta)
	_avoid_timer = maxf(0.0, _avoid_timer - delta)
	_strafe_timer = maxf(0.0, _strafe_timer - delta)
	_los_wait = maxf(0.0, _los_wait - delta)
	_steer_wait = maxf(0.0, _steer_wait - delta)
	_knock = _knock.move_toward(Vector3.ZERO, delta * 14.0)

	if state in ["takeoff", "fly", "land"]:
		_fly(delta)
		return
	if state == "chase" and _wants_to_fly(delta):
		_take_off()
		return

	var desired := Vector3.ZERO
	_backing = false
	var look_override := Vector3.ZERO
	match state:
		"chase":
			_retarget -= delta
			if _retarget <= 0.0:
				_retarget = 0.22
				_pick_target()
			if data.get("lair", false) and data.get("boss", false):
				if _target_player == null and health < max_health:
					_lair_reset_time += delta
					if _lair_reset_time >= 6.0 and global_position.distance_to(roam_origin) < 3.0:
						health = max_health
						_enrage_dive_done = false
						_fury_done = false
						marks = 0
						_lair_reset_time = 0.0
				else:
					_lair_reset_time = 0.0
			if is_instance_valid(_target_player) and _target_player.call("is_alive"):
				_target_pos = _target_player.global_position
			var to_target := _target_pos - global_position
			to_target.y = 0.0
			var reach := _distance_to_target()
			var attack: Dictionary = _choose_attack(reach)
			var keep := float(data.get("keep_distance", 0.0))
			var has_los := _target_player == null or _has_clear_attack_line(_target_player)
			var attackers := _allies_attacking(_target_player) if _target_player != null and not data.get("boss", false) else 0
			var pack_busy := attackers >= (GameData.NIGHT_ATTACKERS if night_fierce() else 2)
			var ready := (_target_player != null or not _target_structure.is_empty()) and _can_start_at(attack, reach) and _attack_cd <= 0.0 and has_los and not pack_busy
			if kind in ["dune_scorpion","azhar_warden","sun_mummy","mirage_djinn","bone_vulture"] and _target_player != null and has_los and reach>1.3 and reach<10.0 and _taunt_time<=0 and _state_time < (.59 if kind=="dune_scorpion" else .42):
				var facing := to_target.normalized()
				var sign_side := _flank_sign * (1.0 if _attack_index%2==0 else -1.0)
				var step_in := -.76 if kind=="sun_mummy" and reach<5.4 else .38
				desired = _steer_around_obstacles(facing.cross(Vector3.UP)*sign_side + facing*step_in)
				look_override = facing
			elif _take_angle(reach, attackers, delta, has_los) and to_target.length_squared() > 0.01:
				var facing := to_target.normalized()
				var lateral := facing.cross(Vector3.UP) * _flank_sign
				var advance := 0.18 if kind == "zoifly" else 0.52
				desired = _steer_around_obstacles(lateral + facing * advance)
				look_override = facing
			elif data.has("weight") and _target_player != null and to_target.length() > 0.05 and (ready or (has_los and (_prowl > 0.0 or (_attack_cd > 0.0 and reach < 7.0)))):
				if ready and _prowl <= 0.0 and _faces(attack, to_target, delta):
					_begin_attack(attack, _aim_vector_for_attack(attack, to_target))
				else:
					desired = _stalk(to_target, reach, ready, delta)
					look_override = Vector3.ZERO if _prowl > 0.0 else to_target.normalized()
			elif ready:
				var aim_vec := _aim_vector_for_attack(attack, to_target)
				_begin_attack(attack, aim_vec)
			elif pack_busy and _target_player != null and reach <= float(attack.get("trigger", 1.6)) + 1.4 and to_target.length() > 0.05:
				# Pack pacing: while two packmates are mid-strike, circle at the
				# flank and wait for an opening instead of dogpiling on one tick.
				var fwd_b := to_target.normalized()
				var close_in := clampf((reach - 1.8) * 0.25, 0.0, 0.6)
				var orbit := (fwd_b.cross(Vector3.UP) * _flank_sign + fwd_b * close_in).normalized()
				desired = _steer_around_obstacles(orbit) * 0.72
				look_override = fwd_b
			elif keep > 0.0 and _target_player != null and reach < keep and to_target.length() > 0.05:
				# Casters kite smoothly away and diagonally around obstacles, eyes on hero.
				var away := -to_target.normalized()
				var side := to_target.normalized().cross(Vector3.UP) * _flank_sign
				var kite := (away + side * 0.42).normalized()
				desired = _steer_around_obstacles(kite) * 0.92
				_backing = true
				look_override = to_target.normalized()
			elif to_target.length() > (1.5 if data.get("lair", false) and _target_player == null else 0.05):
				var base_dir := to_target.normalized()
				var side := base_dir.cross(Vector3.UP)
				# If cover blocks our shot/swipe, actively flank around it to open line of sight.
				if _target_player != null and not has_los and reach <= float(attack.get("trigger", 1.6)) + 2.5:
					var side_dir := (base_dir * 0.45 + side * _flank_sign * 0.89).normalized()
					desired = _steer_around_obstacles(side_dir)
				elif keep > 0.0 and _target_player != null and reach <= float(attack.get("trigger", 8.0)) and _attack_cd > 0.0:
					# Casters circle-strafe at casting range while recharging instead of freezing.
					desired = _steer_around_obstacles(side * _flank_sign) * 0.65
					look_override = base_dir
				else:
					# Pack flanking: agile melee mobs fan out around the hero's sides
					# when packmates are already pressuring the same target.
					var move_dir := base_dir
					if _target_player != null and _base in ["wolf", "goblin", "spider"] and reach > 2.2 and reach < 9.5 and _allies_on_target(_target_player) > 0:
						var flank_weight := clampf((reach - 2.0) / 5.0, 0.2, 0.55)
						move_dir = (base_dir + side * _flank_sign * flank_weight).normalized()
					desired = _steer_around_obstacles(move_dir)
			# Unstick check: if blocked on terrain/prop while chasing, flip detour side.
			if desired.length_squared() > 0.04 and not (data.has("weight") and absf(_gait) < 1.0):
				_stuck_timer += delta
				if _stuck_timer >= 0.45:
					if Vector2(global_position.x - _last_progress_pos.x, global_position.z - _last_progress_pos.z).length() < 0.28:
						_flank_sign = -_flank_sign
						_avoid_sign = _flank_sign
						_avoid_timer = 0.95
					_last_progress_pos = global_position
					_stuck_timer = 0.0
		"windup":
			if bool(_attack.get("dive", false)):
				var w_dur := maxf(float(_attack.get("windup", 1.45)), 0.1)
				var u := clampf(_state_time / w_dur, 0.0, 1.0)
				if u < 0.20:
					global_position = _brake_from.lerp(_attack_origin, 1.0 - pow(1.0 - u / 0.20, 2.0)) if data.has("weight") else _attack_origin
				elif _base == "tiger":
					# O tigre espera no chão até o salto.
					global_position = _attack_origin
				elif u < 0.68:
					var rise := smoothstep(0.20, 0.68, u)
					global_position = _attack_origin.lerp(_dive_air_pos, rise)
				else:
					var hover := 0.22 * sin((u - 0.68) * 16.0)
					global_position = _dive_air_pos + Vector3(0.0, hover, 0.0)
				var to_drop := _dive_target - global_position
				to_drop.y = 0.0
				if to_drop.length_squared() > 0.05:
					rotation.y = lerp_angle(rotation.y, atan2(-to_drop.x, -to_drop.z), 1.0 - exp(-delta * 6.0))
				velocity = Vector3.ZERO
				if _state_time >= w_dur:
					_dive_from = global_position
					state = "dive"
					_state_time = 0.0
				return
			if _state_time >= float(_attack.get("windup", 0.8)):
				if _attack.get("lunge", false):
					state = "lunge"
					_state_time = 0.0
				else:
					_strike()
		"dive":
			var dive_time := maxf(float(_attack.get("dive_time", 0.30)), 0.06)
			var u := clampf(_state_time / dive_time, 0.0, 1.0)
			var plunge := u * u * (2.2 - 1.2 * u)
			global_position = _dive_from.lerp(_dive_target, plunge)
			if _base == "tiger":
				global_position.y += float(_attack["dive_height"]) * sin(PI * u)
			velocity = Vector3.ZERO
			if _state_time >= dive_time:
				global_position = _dive_target
				_strike()
			return
		"lunge":
			var forward := Vector3(-sin(_attack_yaw), 0, -cos(_attack_yaw))
			var previous := global_position
			var lunge_time := float(_attack.get("lunge_time", GameData.LUNGE_TIME))
			var step_time := minf(delta, maxf(lunge_time - (_state_time - delta), 0.0))
			velocity = forward * float(_attack.get("length", 4.0)) / lunge_time * step_time / delta
			if data.has("weight"):
				velocity *= _leap_ease(clampf(_state_time / lunge_time, 0.0, 1.0)) - _leap_ease(clampf((_state_time - delta) / lunge_time, 0.0, 1.0))
				velocity *= lunge_time / maxf(step_time, 0.0001)
			velocity.y = -3.0 if not is_on_floor() else 0.0
			_guard_water_edge(delta)
			var uphill := WorldTerrain.ride(self)
			move_and_slide()
			if uphill:
				WorldTerrain.settle(self)
			_hit_lunge_segment(previous, global_position)
			if state != "lunge":
				return   # a investida foi aparada
			if _state_time >= lunge_time or _lunge_blocked():
				_strike()
			return
		"strike", "recover":
			# Agile predators take a short cautious sidestep during recovery while
			# keeping their eyes on the hero (recovery punish window stays active).
			if kind in ["wolf", "spider", "goblin", "scorpion_fox", "hood_raider", "zoifly"] and _stagger <= 0.0 and is_instance_valid(_target_player) and _target_player.call("is_alive") and _state_time > 0.14:
				var to_p := _target_player.global_position - global_position
				to_p.y = 0.0
				if to_p.length_squared() > 0.1:
					var fwd_p := to_p.normalized()
					var side_step := fwd_p.cross(Vector3.UP) * _flank_sign
					match kind:
						"scorpion_fox", "zoifly":
							desired = side_step * 0.79
						"hood_raider":
							desired = fwd_p * 0.48 if to_p.length() > 1.6 else Vector3.ZERO
						"goblin":
							desired = side_step * 0.52 + fwd_p * 0.24
						_:
							desired = side_step * 0.34
					look_override = fwd_p
			if state == "strike" and _attack.has("follow") and _state_time >= float(_attack.get("follow_at", 0.3)) and _start_follow():
				return
			if _state_time >= _recover_time():
				state = "chase"
				_state_time = 0.0
				if not data.get("boss", false):
					_angled_for = null
				if data.has("weight"):
					_breathe()
				if randf() < 0.35:
					_flank_sign = -_flank_sign

	# Separation so packs fan out cleanly instead of stacking into one blob.
	if state == "chase":
		desired += _separation_push()

	var speed := float(data["speed"])
	if night_fierce() and _target_player != null:
		speed *= GameData.NIGHT_SPEED
	if _sentinel_enraged():
		speed *= SENTINEL_ENRAGE_SPEED
	if in_fury():
		speed *= FURY_SPEED
	_frenzy = maxf(0.0, _frenzy - delta)
	if _frenzy > 0.0:
		speed *= FRENZY_SPEED
	_roar_hold = maxf(0.0, _roar_hold - delta)
	if _roar_hold > 0.0:
		speed = 0.0
	if _slow > 0.0:
		speed *= 0.45
	_interrupt_ready = maxf(0.0, _interrupt_ready - delta)
	_poise = maxf(0.0, _poise - delta)
	_rush = maxf(0.0, _rush - delta)
	if _rush > 0.0 and state == "chase" and not _backing and _target_player != null and _distance_to_target() > RUSH_GAP:
		speed *= RUSH_SPEED
	if _stagger > 0.0:
		_stagger = maxf(0.0, _stagger - delta)
		speed *= 0.25
	if _rooted > 0.0:
		speed = 0.0
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(64.0 if data.has("weight") else WorldTerrain.WALK_ANGLE)      # o corpo pesado passa por cima de toco e pedrinha
	if desired.length_squared() > 1.0:
		desired = desired.normalized()
	velocity.x = desired.x * speed + _knock.x
	velocity.z = desired.z * speed + _knock.z
	velocity.y = maxf(velocity.y - 18.0 * delta, -12.0) if not is_on_floor() else 0.0
	if data.has("weight"):
		_heavy_step(desired, speed, look_override, delta)
	elif look_override.length_squared() > 0.01:
		var lyaw := atan2(-look_override.x, -look_override.z)
		rotation.y = lerp_angle(rotation.y, lyaw, 1.0 - exp(-delta * float(data.get("turn_rate", 12.0))))
	elif state == "chase" and desired.length() > 0.1:
		var look := -desired if _backing else desired
		var yaw := atan2(-look.x, -look.z)
		rotation.y = lerp_angle(rotation.y, yaw, 1.0 - exp(-delta * float(data.get("turn_rate", 10.0))))
	_guard_water_edge(delta)
	# parado no chão (a maioria dos bichos à noite, esperando no seu canto): sem
	# move_and_slide, que custava ~25 µs por bicho por tick mesmo sem sair do lugar
	if velocity.length_squared() < 0.0004 and is_on_floor():
		return
	var uphill := WorldTerrain.ride(self)
	move_and_slide()
	if uphill:
		WorldTerrain.settle(self)
	var terrain_y := WorldTerrain.height_at(global_position.x, global_position.z)
	global_position.y = maxf(global_position.y, terrain_y)

	for i in get_slide_collision_count():
		var collider := get_slide_collision(i).get_collider()
		if collider is Node and (collider as Node).has_meta("structure_id"):
			_blocked_structure = str((collider as Node).get_meta("structure_id"))
			_blocked_time = 1.5


# --- Bicho longe de todos os jogadores --------------------------------------------
# Sem alvo, sem ferimento e com todo jogador a mais de FAR_AI_DIST, o bicho pensa e anda
# só a cada FAR_AI_EVERY ticks (o tempo não perdido vai junto). Quem decide é o anfitrião,
# pela distância dos jogadores (não pela câmera); qualquer provocação o acorda na hora.
const FAR_AI_DIST := 22.0
const VERY_FAR_AI_DIST := 65.0
const FAR_AI_EVERY := 8
const VERY_FAR_AI_EVERY := 16
var _far_ai := false
var _very_far_ai := false
var _far_ai_check := 0.0
var _far_ai_count := 0
var _far_ai_banked := 0.0
@onready var _motion_sync := get_node_or_null("MultiplayerSynchronizer") as MultiplayerSynchronizer

static var _players_tick := -1
static var _players_cache: Array[Node] = []


func _cached_players() -> Array[Node]:
	var tick := Engine.get_physics_frames()
	if tick != _players_tick:
		_players_tick = tick
		_players_cache = get_tree().get_nodes_in_group("players")
	return _players_cache


func _far_ai_skip(delta: float) -> bool:
	_far_ai_check -= delta
	if _far_ai_check <= 0.0:
		_far_ai_check = 0.5
		var calm := state == "chase" and _target_player == null and _provoked_time <= 0.0 \
				and _taunt_time <= 0.0 and _knock.length_squared() < 0.01 and _stagger <= 0.0 \
				and health >= max_health and not bool(data.get("boss", false)) and not bool(data.get("lair", false))
		var nearest := INF
		if calm:
			for player: Node in _cached_players():
				if is_instance_valid(player):
					nearest = minf(nearest, (player as Node3D).global_position.distance_to(global_position))
		_far_ai = calm and nearest > FAR_AI_DIST
		_very_far_ai = calm and nearest > VERY_FAR_AI_DIST
		# Não reenviar a mesma posição a cada tick enquanto a IA está adormecida.
		# Vida, marcas e estado usam o canal de mudanças, sem este intervalo.
		if _motion_sync != null and Online.serving:
			_motion_sync.replication_interval = 0.25 if _very_far_ai else (0.125 if _far_ai else 0.0)
	if not _far_ai or _target_player != null or _provoked_time > 0.0 or health < max_health:
		if _far_ai and _motion_sync != null and Online.serving:
			_motion_sync.replication_interval = 0.0
		_far_ai = false
		_very_far_ai = false
		return false
	_far_ai_count += 1
	var stride := VERY_FAR_AI_EVERY if _very_far_ai else FAR_AI_EVERY
	if _far_ai_count % stride != 0:
		_far_ai_banked += delta
		return true
	return false


# --- Separação dos bandos -------------------------------------------------------
# Antes cada bicho media a distância até todos os outros a cada tick físico: com ~100
# bichos de noite eram 10 mil contas por tick (~6 ms) e o jogo caía para 9 FPS. Agora
# posição e raio de todos são guardados uma vez por tick numa grade de 4 m, e cada um
# só olha as casas vizinhas. O empurrão é o mesmo de antes.
const SEP_CELL := 4.0
static var _sep_tick := -1
static var _sep_grid := {}                     # Vector2i -> Array de índices
static var _sep_pos := PackedVector3Array()
static var _sep_rad := PackedFloat32Array()
static var _sep_ids := PackedInt64Array()
static var _sep_max_rad := 0.0


func _separation_push() -> Vector3:
	var tick := Engine.get_physics_frames()
	if tick != _sep_tick:
		_sep_tick = tick
		_sep_grid.clear()
		_sep_pos.clear()
		_sep_rad.clear()
		_sep_ids.clear()
		_sep_max_rad = 0.0
		for other: Node in get_tree().get_nodes_in_group("enemies"):
			var body := other as Node3D
			if body == null:
				continue
			var r: Variant = other.get("radius")
			var rad := float(r) if r != null else 0.0
			var at := body.global_position
			var cell := Vector2i(floori(at.x / SEP_CELL), floori(at.z / SEP_CELL))
			if not _sep_grid.has(cell):
				_sep_grid[cell] = []
			(_sep_grid[cell] as Array).append(_sep_pos.size())
			_sep_pos.append(at)
			_sep_rad.append(rad)
			_sep_ids.append(other.get_instance_id())
			_sep_max_rad = maxf(_sep_max_rad, rad)
	var push := Vector3.ZERO
	var me := global_position
	var my_id := get_instance_id()
	var span := ceili((radius + _sep_max_rad + 0.35) / SEP_CELL)
	var home := Vector2i(floori(me.x / SEP_CELL), floori(me.z / SEP_CELL))
	for dx in range(-span, span + 1):
		for dz in range(-span, span + 1):
			var list: Variant = _sep_grid.get(home + Vector2i(dx, dz))
			if list == null:
				continue
			for i: int in list:
				if _sep_ids[i] == my_id:
					continue
				var away := me - _sep_pos[i]
				away.y = 0.0
				var len := away.length()
				var min_dist := radius + _sep_rad[i] + 0.35
				if len < min_dist and len > 0.001:
					push += away / len * (min_dist - len) * 1.8
	return push


# --- Voo de passeio (dragão) ----------------------------------------------------
# Sem ninguém no covil ele decola de tempos em tempos, passa por cima de um herói que
# esteja por perto (ou de um canto do mapa), dá uma volta no ar e retorna. Se alguém entra
# no covil ou o fere, ele volta e pousa para a luta.
const FLY_SPEED := 13.0
const FLY_HEIGHT := 9.5
const FLY_REST := Vector2(40.0, 75.0)   # segundos no chão entre um voo e outro
const FLY_TAKEOFF := 1.6
const FLY_LAND := 1.5
const FLY_TOUCH := 0.9                  # segundo do pouso em que as patas tocam o chão
var _fly_rest := randf_range(20.0, 40.0)
var _fly_goal := Vector3.ZERO
var _fly_circle := 0.0
var _fly_home := false
var _fly_from := Vector3.ZERO
var _fly_look := 0.0
var _air_speed := 0.0
var _air_rise := 0.0


func _wants_to_fly(delta: float) -> bool:
	if _base != "red_dragon" or not bool(data.get("lair", false)):
		return false
	if _target_player != null or _provoked_time > 0.0 or health < max_health:
		_fly_rest = maxf(_fly_rest, 12.0)
		return false
	_fly_rest -= delta
	return _fly_rest <= 0.0 and global_position.distance_to(roam_origin) < 6.0


func _take_off() -> void:
	state = "takeoff"
	_state_time = 0.0
	_fly_home = false
	_fly_circle = 9.0
	_fly_from = global_position
	var spots: Array[Vector3] = []
	for player: Node in get_tree().get_nodes_in_group("players"):
		var at := (player as Node3D).global_position
		if player.call("is_alive") and Vector2(at.x - roam_origin.x, at.z - roam_origin.z).length() < 170.0 and absf(at.y - WorldTerrain.height_at(at.x, at.z)) < 6.0:
			spots.append(at)
	if spots.is_empty():
		var turn := randf() * TAU
		_fly_goal = roam_origin + Vector3(sin(turn), 0.0, cos(turn)) * randf_range(45.0, 80.0)
	else:
		_fly_goal = spots.pick_random()
	_rpc_mob_sfx.rpc("wing")
	_rpc_flight_fx.rpc(global_position, false)


func _fly(delta: float) -> void:
	velocity = Vector3.ZERO
	_knock = Vector3.ZERO
	var forward := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
	if state == "takeoff":
		var u := clampf((_state_time - 0.42) / (FLY_TAKEOFF - 0.42), 0.0, 1.0)
		global_position += forward * FLY_SPEED * 0.75 * u * delta
		global_position.y = maxf(WorldTerrain.height_at(global_position.x, global_position.z), _fly_from.y + 5.0 * smoothstep(0.0, 1.0, u))
		_air_speed = FLY_SPEED * 0.75 * u
		_air_rise = 0.0
		if _state_time >= FLY_TAKEOFF:
			_spin = 0.0
			state = "fly"
			_state_time = 0.0
		return
	if state == "land":
		var u := clampf(_state_time / FLY_TOUCH, 0.0, 1.0)
		var before := global_position.y
		# Hermite: entra com a velocidade do voo e chega parado
		var glide := (forward * _air_speed + Vector3.UP * _air_rise) * FLY_TOUCH
		if u < 1.0:
			var u2 := u * u
			global_position = _fly_from * (2.0 * u2 * u - 3.0 * u2 + 1.0) + glide * (u2 * u - 2.0 * u2 + u) + _fly_goal * (3.0 * u2 - 2.0 * u2 * u)
			global_position.y = maxf(global_position.y, WorldTerrain.height_at(global_position.x, global_position.z))
		else:
			global_position = _fly_goal
		if u >= 1.0 and before > _fly_goal.y + 0.001:
			_rpc_flight_fx.rpc(_fly_goal, true)
		if _state_time >= FLY_LAND:
			state = "chase"
			_state_time = 0.0
			_gait = 0.0
			_spin = 0.0
			_attack_cd = maxf(_attack_cd, 0.6)
			_fly_rest = randf_range(FLY_REST.x, FLY_REST.y)
		return
	# Alguém no covil, ou um golpe à distância: acabou o passeio.
	_fly_look -= delta
	if _fly_look <= 0.0:
		_fly_look = 0.4
		var intruder := _lair_intruder()
		if intruder != null:
			_fly_home = true
			var away := global_position - intruder.global_position
			away.y = 0.0
			_fly_goal = _landing_spot(intruder.global_position + away.normalized() * 6.0)
		elif _fly_home or _state_time > 45.0:
			_fly_home = true
			_fly_goal = _landing_spot(roam_origin)
	var to_goal := _fly_goal - global_position
	to_goal.y = 0.0
	var far := to_goal.length()
	var want := atan2(-to_goal.x, -to_goal.z)
	var speed := FLY_SPEED
	var height := FLY_HEIGHT
	if _fly_home:
		speed = clampf(far * 0.6, 5.0, FLY_SPEED)
		height = clampf(far * 0.4, 3.6, FLY_HEIGHT)
		if far < 4.5:
			global_position += (forward * _air_speed + Vector3.UP * _air_rise) * delta
			state = "land"
			_state_time = 0.0
			_fly_from = global_position
			return
	elif far < 15.0:   # chegou: volta larga em torno do ponto
		if _fly_circle >= 9.0:
			_rpc_mob_sfx.rpc("idle")
		_fly_circle -= delta
		want = atan2(-to_goal.x, -to_goal.z) + PI * 0.5 * clampf(1.6 - far / 15.0, 0.0, 1.25)
		if _fly_circle <= 0.0:
			_fly_home = true
			_fly_goal = _landing_spot(roam_origin)
	var agile := 0.95 if speed > 9.0 else 1.9
	_spin = move_toward(_spin, clampf(angle_difference(rotation.y, want) * 1.6, -agile, agile), 2.4 * delta)
	rotation.y += _spin * delta
	forward = Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
	_air_speed = move_toward(_air_speed, speed, 6.5 * delta)
	global_position += forward * _air_speed * delta
	# sobe antes do morro: olha o chão embaixo e à frente
	var ground := WorldTerrain.height_at(global_position.x, global_position.z)
	for step: float in [6.0, 12.0]:
		var ahead := global_position + forward * step
		ground = maxf(ground, WorldTerrain.height_at(ahead.x, ahead.z))
	_air_rise = move_toward(_air_rise, clampf((ground + height - global_position.y) * 1.3, -5.5, 6.5), 11.0 * delta)
	global_position.y = maxf(global_position.y + _air_rise * delta, WorldTerrain.height_at(global_position.x, global_position.z) + 1.5)


func _lair_intruder() -> Node3D:
	if _provoked_time > 0.0 and is_instance_valid(_provoked_player) and _provoked_player.call("is_alive") and _inside_chase_area(_provoked_player):
		return _provoked_player
	for player: Node in get_tree().get_nodes_in_group("players"):
		if player.call("is_alive") and (player as Node3D).global_position.distance_to(roam_origin) < float(data["aggro"]):
			return player
	return null


## Chão firme para pousar: o ponto pedido, se for seco; senão, o ninho.
func _landing_spot(at: Vector3) -> Vector3:
	var spot := WorldTerrain.snap(at)
	return WorldTerrain.snap(roam_origin) if WorldTerrain.is_deep_water(spot) else spot


@rpc("authority", "call_local", "unreliable")
func _rpc_flight_fx(at: Vector3, landing: bool) -> void:
	if Online.serving:
		return
	var parent := get_parent().get_parent()
	if parent == null or not OrganicFx.enabled:
		return
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and landing:
		sm.call("play_3d", "slam_big", at, 40.0)
	OrganicFx.dust(parent, at, 14 if landing else 10, 2.6, OrganicFx._c(CreatureFx.look(self, _base)["dust"]), 3.0, 1.3)
	var me: Node3D = _director.call("player_for_peer", multiplayer.get_unique_id()) if _director != null else null
	if landing and me != null and me.global_position.distance_to(at) < 14.0:
		get_tree().call_group("game_camera", "shake", 0.25)


func _guard_water_edge(delta: float) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length_squared() < 0.001:
		return
	var probe := global_position + flat * delta + flat.normalized() * (radius + 0.45)
	if WorldTerrain.is_deep_water(probe):
		velocity.x = 0.0
		velocity.z = 0.0
		_knock = Vector3.ZERO


## De noite, os bichos soltos do mundo ficam mais agressivos (quem decide é o anfitrião).
func night_fierce() -> bool:
	return _director != null and encounter.is_empty() and not bool(data.get("boss", false)) \
			and not bool(data.get("lair", false)) and str(_director.get("phase")) == "night"


func _pick_target() -> void:
	var before := _target_player
	_target_player = null
	_target_structure = ""
	if _taunt_time > 0.0 and is_instance_valid(_taunt_player) and _taunt_player.call("is_alive"):
		if _inside_chase_area(_taunt_player):
			_target_player = _taunt_player
			_target_pos = _taunt_player.global_position
			return
	var aggro := float(data["aggro"]) * (GameData.NIGHT_AGGRO if night_fierce() else 1.0)
	var best_dist := aggro
	for player: Node in get_tree().get_nodes_in_group("players"):
		if not player.call("is_alive") or not _inside_chase_area(player as Node3D):
			continue
		if player == _ignore_player and _ignore_time > 0.0:
			continue
		var dist := (player as Node3D).global_position.distance_to(global_position)
		if dist < best_dist:
			best_dist = dist
			_target_player = player
	# Remember who sniped or alerted us even beyond base aggro radius.
	if _target_player == null and _provoked_time > 0.0 and is_instance_valid(_provoked_player) and _provoked_player.call("is_alive"):
		if not (_provoked_player == _ignore_player and _ignore_time > 0.0) and _inside_chase_area(_provoked_player):
			if _provoked_player.global_position.distance_to(global_position) <= aggro * 2.1:
				_target_player = _provoked_player
	if _target_player != null:
		if before == null:
			_announce()
		_target_pos = _target_player.global_position
		return
	if encounter == "waystone" or encounter == "cave" or data.get("lair", false):
		_target_pos = roam_origin
		return
	if _director == null:
		_target_pos = GameData.HEARTH_POS
		return
	var structures: Array = _director.call("structure_targets")
	if _blocked_time > 0.0:
		for s: Dictionary in structures:
			if s["id"] == _blocked_structure:
				_target_structure = s["id"]
				_target_pos = _closest_point(s)
				return
	if data.get("prefers_structures", false):
		var best := 9.0
		for s: Dictionary in structures:
			var dist := _closest_point(s).distance_to(global_position)
			if dist < best:
				best = dist
				_target_structure = s["id"]
				_target_pos = _closest_point(s)
		if not _target_structure.is_empty():
			return
	if bool(_director.get("expedition")):
		for s: Dictionary in structures:
			if s["id"] == raid_target:
				_target_structure = raid_target
				_target_pos = _closest_point(s)
				return
		_target_pos = roam_origin
		return
	_target_structure = "hearth"
	_target_pos = GameData.HEARTH_POS


func _inside_chase_area(player: Node3D) -> bool:
	if player.has_method("out_of_reach") and bool(player.call("out_of_reach")):
		return false
	if data.get("lair", false):   # guarda o covil: não persegue para longe
		return player.global_position.distance_to(roam_origin) <= 34.0
	if encounter == "cave":
		return player.global_position.distance_to(roam_origin) <= 24.0
	return encounter != "waystone" or player.global_position.distance_to(roam_origin) <= WAYSTONE_LEASH


func _closest_point(s: Dictionary) -> Vector3:
	var a: Vector3 = s["a"]
	var b: Vector3 = s["b"]
	var ab := b - a
	var t := 0.0
	if ab.length_squared() > 0.0001:
		t = clampf((global_position - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return a + ab * t


func _distance_to_target() -> float:
	var flat := _target_pos - global_position
	flat.y = 0.0
	var extra := 0.0
	if _target_structure == "hearth":
		extra = 0.7
	elif not _target_structure.is_empty():
		extra = 0.3
	return flat.length() - extra


func _attack_available(cand: Dictionary) -> bool:
	if cand.has("under_hp") and health > max_health * float(cand["under_hp"]):
		return false
	if cand.has("below_hp") and health > max_health * float(cand["below_hp"]):
		return false
	if cand.get("harmless", false) and _target_player == null:      # poder de herói não se gasta em parede
		return false
	if cand.has("every") and Time.get_ticks_msec() < int(_rested.get(str(cand.get("key", cand["cue"])), 0)):
		return false
	return true


func _next_attack() -> Dictionary:
	var attacks: Array = data["attacks"]
	if (encounter == "waystone" or _base == "waystone_sentinel") and data.has("rupture") and health <= max_health * SENTINEL_ENRAGE_AT and _attack_index % attacks.size() == 2:
		return data["rupture"]
	for step in attacks.size():
		var cand: Dictionary = attacks[(_attack_index + step) % attacks.size()]
		if _attack_available(cand):
			return cand
	return attacks[_attack_index % attacks.size()]


## Picks the best attack for the current distance: honours the normal rotation
## when in range so every creature cycles all its moves, or opportunistically
## uses a longer-reach attack (like a wolf's lunge) while closing in.
func _choose_attack(reach: float) -> Dictionary:
	var attacks: Array = data["attacks"]
	if data.has("fury") and not _fury_done and in_fury():
		return data["fury"]
	if not _enrage_dive_done:
		for cand: Dictionary in attacks:
			if cand.has("below_hp") and _attack_available(cand) and reach <= float(cand.get("trigger", 1.6)):
				return cand
	if data.has("weight") and _target_player != null:
		return _heavy_choice(reach)
	var scheduled := _next_attack()
	# Prioriza a defesa de área sem forçar o mesmo golpe duas vezes seguidas.
	if kind == "zoifly" and _can_start_at(attacks[1], reach) and _attack != attacks[1]:
		return attacks[1]
	if kind == "spider" and _can_start_at(attacks[2], reach) and _attack != attacks[2]:
		return attacks[2]
	if kind == "skeleton_mage" and reach < 3.25:
		return attacks[0]
	if _can_start_at(scheduled, reach):
		return scheduled
	for i in attacks.size():
		var cand: Dictionary = attacks[(i + _attack_index) % attacks.size()]
		# A Sentinela avança em vez de repetir de longe a mesma ruptura; quem foge dela leva outra depois de um tempo.
		if _base == "waystone_sentinel" and cand == _attack and _state_time < 2.4:
			continue
		if _can_start_at(cand, reach):
			return cand
	return scheduled


func _can_start_at(move: Dictionary, reach: float) -> bool:
	var minimum := float(move.get("min_reach", 0.0))
	return _attack_available(move) and reach >= minimum and reach <= float(move.get("trigger", 1.6)) + 0.0001


func _has_clear_attack_line(target: Node3D) -> bool:
	if _director == null or not _director.has_method("clear_line"):
		return true
	if target == _los_target and _los_wait > 0.0:
		return _los_ok
	_los_target = target
	_los_ok = bool(_director.call("clear_line", global_position + Vector3(0, 1.0, 0), target))
	_los_wait = 0.14 + float(get_instance_id() % 7) * 0.01
	return _los_ok


## Subtle target-leading against a moving hero for lunges, bolts and ground
## blasts — sharp enough to punish walking in a straight line while staying
## fair and rewarding to dodge or juke.
func _aim_vector_for_attack(attack: Dictionary, to_target: Vector3) -> Vector3:
	if _target_player == null or not is_instance_valid(_target_player):
		return to_target
	var shape := str(attack.get("shape", ""))
	var leads := shape == "line" or bool(attack.get("dive", false)) or (shape == "circle" and float(attack.get("offset", 0.0)) > 0.5)
	if not leads or not (_target_player is CharacterBody3D):
		return to_target
	var pvel := (_target_player as CharacterBody3D).velocity
	pvel.y = 0.0
	if pvel.length_squared() < 0.25:
		return to_target
	var lead_t := clampf(float(attack.get("windup", 0.7)) * 0.36, 0.0, 0.34)
	if kind in ["tiger", "mecawolf", "scorpion_fox"]:
		lead_t = minf(0.5, float(attack["windup"]) * 0.6)
	var predicted := to_target + (pvel * lead_t).limit_length(1.85)
	predicted.y = 0.0
	return predicted if predicted.length_squared() > 0.04 else to_target


# Uma manobra por golpe. Encostar no inimigo encerra a manobra imediatamente.
func _take_angle(reach: float, attackers: int, delta: float, visible: bool) -> bool:
	if not is_instance_valid(_target_player) or not visible or _taunt_time > 0.0 or reach < 2.1:
		_angle_time = 0.0
		_angled_for = _target_player
		return false
	if _angled_for != _target_player:
		match kind:
			"wolf":
				if reach > 6.5 or attackers == 0:
					return false
				_angle_time = 0.56
			"tiger":
				if reach > 7.0:
					return false
				_angle_time = 0.42
			"zoifly":
				if reach > 8.0:
					return false
				_angle_time = 0.48
			"scorpion_fox":
				if reach > 5.6:
					return false
				_angle_time = 0.32
			_:
				return false
		_angled_for = _target_player
	_angle_time = maxf(0.0, _angle_time - delta)
	return _angle_time > 0.0


static var _pack_tick := -1
static var _pack_targeting := {}
static var _pack_attacking := {}


func _refresh_pack_cache() -> void:
	var tick := Engine.get_physics_frames()
	if tick == _pack_tick:
		return
	_pack_tick = tick
	_pack_targeting.clear()
	_pack_attacking.clear()
	for other: Node in get_tree().get_nodes_in_group("enemies"):
		var target: Variant = other.get("_target_player")
		if target == null or not is_instance_valid(target):
			continue
		var tid := (target as Object).get_instance_id()
		_pack_targeting[tid] = int(_pack_targeting.get(tid, 0)) + 1
		var st := str(other.get("state"))
		if st == "windup" or st == "lunge" or st == "dive":
			_pack_attacking[tid] = int(_pack_attacking.get(tid, 0)) + 1


func _allies_on_target(player: Node3D) -> int:
	if player == null:
		return 0
	_refresh_pack_cache()
	var total := int(_pack_targeting.get(player.get_instance_id(), 0))
	return maxi(0, total - (1 if _target_player == player else 0))


func _allies_attacking(player: Node3D) -> int:
	if player == null:
		return 0
	_refresh_pack_cache()
	var total := int(_pack_attacking.get(player.get_instance_id(), 0))
	var me := 1 if _target_player == player and (state == "windup" or state == "lunge" or state == "dive") else 0
	return maxi(0, total - me)


## Multi-feeler obstacle steering: tests the desired heading at chest height
## and smoothly routes left or right around trees, boulders, houses and walls.
func _steer_around_obstacles(desired_dir: Vector3) -> Vector3:
	if desired_dir.length_squared() < 0.001 or not is_inside_tree():
		return desired_dir
	var dir := desired_dir.normalized()
	if _steer_wait > 0.0 and dir.dot(_steer_in) > 0.85 and global_position.distance_squared_to(_steer_pos) < 1.44:
		return _steer_dir
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0, 0.75, 0)
	var probe_len := radius + 1.55
	var center_q := PhysicsRayQueryParameters3D.create(origin, origin + dir * probe_len, 1)
	var center_hit := space.intersect_ray(center_q)
	if center_hit.is_empty() and data.has("weight"):      # corpo largo: os ombros também batem
		center_hit = _wall_ahead(dir, probe_len + 1.0)
	var result := dir
	if center_hit.is_empty():
		if _avoid_timer <= 0.0:
			_avoid_sign = 0.0
	else:
		# Don't steer away from a structure we are intentionally attacking.
		var col: Object = center_hit.get("collider")
		if not (not _target_structure.is_empty() and col is Node and str((col as Node).get_meta("structure_id", "")) == _target_structure):
			# Test left and right feelers (35° and 72°); pick the side with more clearance.
			var best_dir := dir
			var best_score := -1.0
			var pref := _avoid_sign if _avoid_timer > 0.0 and _avoid_sign != 0.0 else _flank_sign
			for angle_deg: float in [35.0, 72.0]:
				for s: float in [pref, -pref]:
					var cand := dir.rotated(Vector3.UP, deg_to_rad(angle_deg * s))
					var q := PhysicsRayQueryParameters3D.create(origin, origin + cand * (probe_len * 1.1), 1)
					var h := space.intersect_ray(q)
					var clear_dist := (probe_len * 1.1) if h.is_empty() else origin.distance_to(h["position"] as Vector3)
					var score := clear_dist + (0.25 if s == pref else 0.0) - (0.18 if angle_deg > 50.0 else 0.0)
					if score > best_score:
						best_score = score
						best_dir = cand
						_avoid_sign = s
			_avoid_timer = 0.65
			result = best_dir.normalized()
	_steer_in = dir
	_steer_dir = result
	_steer_pos = global_position
	_steer_wait = 0.09 + float(get_instance_id() % 5) * 0.01
	return result


func _begin_attack(attack: Dictionary, to_target: Vector3) -> void:
	_attack = attack
	if attack.get("fury", false):
		_fury_done = true
	if attack.has("every"):
		_rested[str(attack.get("key", attack["cue"]))] = Time.get_ticks_msec() + int(float(attack["every"]) * 1000.0)
	_lunge_hits.clear()
	_knock = Vector3.ZERO
	_attack_index += 1
	state = "windup"
	_state_time = 0.0
	_attack_origin = global_position
	if data.has("weight"):
		_plant(attack, to_target)
	else:
		if to_target.length() > 0.05:
			rotation.y = atan2(-to_target.x, -to_target.z)
		_attack_yaw = rotation.y
	var params := {}
	for key: String in ["radius", "offset", "range", "angle", "length", "width", "recover", "cue", "anim", "harmless"]:
		if attack.has(key):
			params[key] = attack[key]
	if night_fierce():
		params["recover"] = float(attack.get("recover", 0.7)) * GameData.NIGHT_RECOVER
	_line_length = -1.0
	var telegraph_duration := float(attack["windup"])
	if bool(attack.get("dive", false)):
		if attack.has("below_hp"):
			_enrage_dive_done = true
		var flat_dist := clampf(Vector2(to_target.x, to_target.z).length(), 0.0, float(attack.get("range", 10.5)))
		_dive_offset = lunge_reach(flat_dist)
		_dive_target = WorldTerrain.snap(_attack_origin + _forward() * _dive_offset)
		if WorldTerrain.is_deep_water(_dive_target):
			_dive_target = _attack_origin
		var hover_xz := _attack_origin.lerp(_dive_target, 0.14)
		var air_h := float(attack.get("dive_height", 5.2))
		_dive_air_pos = Vector3(hover_xz.x, maxf(_attack_origin.y, _dive_target.y) + air_h, hover_xz.z)
		params["offset"] = _dive_offset
		params["windup_clip"] = float(attack["windup"])
		telegraph_duration += float(attack.get("dive_time", 0.30))
	elif str(attack.get("shape", "")) == "line" and str(attack.get("fx", "")) in PROJECTILE_FX:
		# Spit and bolts stop at the first tree, rock or wall: the warning too.
		_line_length = projectile_reach(_attack_origin, _forward(), float(attack["length"]))
		params["length"] = _line_length
	elif bool(attack.get("lunge", false)):
		# Charges stop at trees, rocks and walls (_lunge_blocked): the warning
		# shows where this one will really end.
		params["length"] = lunge_reach(float(attack.get("length", 4.0)))
	_rpc_telegraph.rpc(str(attack["shape"]), _attack_origin, _attack_yaw, params, telegraph_duration)


# --- Corpo pesado ("weight" em game_data) --------------------------------------------
# O dragão anda para onde o corpo aponta: ganha velocidade, freia, faz curva larga correndo
# e pisa no lugar para virar parado. Antes do golpe ele se vira; entre golpes, encara o herói,
# recua se estiver colado e de vez em quando ronda. Tudo decidido no anfitrião.

func _heavy_step(desired: Vector3, speed: float, look: Vector3, delta: float) -> void:
	var w: Dictionary = data["weight"]
	var forward := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
	if state == "windup":
		# Escorrega o que falta da freada até o ponto do golpe e termina de se alinhar.
		var gap := _attack_origin - global_position
		gap.y = 0.0
		var pull := minf(sqrt(2.0 * float(w["brake"]) * gap.length()), gap.length() / delta)
		velocity.x = gap.normalized().x * pull + _knock.x
		velocity.z = gap.normalized().z * pull + _knock.z
		_gait = pull
		_turn_to(_attack_yaw, 4.2, 30.0, delta)
		return
	if state != "chase":
		_gait = 0.0
		_spin = move_toward(_spin, 0.0, 30.0 * delta)
		rotation.y += _spin * delta
		return
	var want := 0.0
	if desired.length() > 0.02 and speed > 0.0:
		var align := forward.dot(desired.normalized())
		want = -desired.length() * speed * maxf(0.0, -align) if _backing else desired.length() * speed * smoothstep(0.15, 0.92, align)
	if absf(_gait) > 1.4:
		# freia antes da pedra ou da árvore em vez de parar com a cara nela
		if not _wall_ahead(forward * signf(_gait), radius + _gait * _gait / (2.0 * float(w["brake"])) + 0.5).is_empty():
			want = clampf(want, -1.2, 1.2)
	var gaining := absf(want) > absf(_gait) and signf(want) != -signf(_gait)
	_gait = move_toward(_gait, want, float(w["accel" if gaining else "brake"]) * delta)
	velocity.x = forward.x * _gait + _knock.x
	velocity.z = forward.z * _gait + _knock.z
	var face := look if look.length_squared() > 0.01 else (-desired if _backing else desired)
	if face.length() > 0.1:
		_turn_to(atan2(-face.x, -face.z), float(w["spin"]) * (FURY_SPEED if in_fury() else 1.0), float(w["spin_accel"]), delta)
	else:
		_turn_to(rotation.y, float(w["spin"]), float(w["spin_accel"]), delta)


## Pedra, tronco ou parede na largura do corpo, do joelho para cima (toco e pedrinha ele pisa por cima); ladeira que dá para subir não conta.
func _wall_ahead(way: Vector3, reach: float) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var side := way.cross(Vector3.UP)
	for shift: float in [0.0, 0.95, -0.95]:
		for tall: float in [0.9, 1.4]:
			var from := global_position + side * shift + Vector3.UP * tall
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * reach, 1))
			if not hit.is_empty() and (hit["normal"] as Vector3).y < 0.62:
				return hit
	return {}


## Giro com inércia: embala, e solta antes de chegar para não passar do ponto.
func _turn_to(yaw: float, top: float, push: float, delta: float) -> void:
	var left := angle_difference(rotation.y, yaw)
	var want := clampf(signf(left) * minf(sqrt(1.5 * push * absf(left)), absf(left) * 5.0), -top, top)
	_spin = move_toward(_spin, want, push * delta)
	rotation.y += _spin * delta


## Crava as patas: o golpe sai do ponto onde a freada termina.
func _plant(attack: Dictionary, to_target: Vector3) -> void:
	_brake_from = global_position
	_turn_wait = 0.0
	_plan = {}
	_prowl = 0.0
	_last_anims.push_front(_move_name(attack))
	_last_anims.resize(mini(_last_anims.size(), 2))
	var forward := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
	if _gait > 0.5:
		var slide := minf(_gait * _gait / (2.0 * float((data["weight"] as Dictionary)["brake"])), maxf(0.0, to_target.length() - GRACE_STOP))
		if slide > 0.05 and projectile_reach(global_position, forward, slide + radius) >= slide + radius - 0.05:
			var stop := WorldTerrain.snap(global_position + forward * slide)
			if not WorldTerrain.is_deep_water(stop):
				_attack_origin = stop
	var aim := to_target - (_attack_origin - _brake_from)
	aim.y = 0.0
	# rabo, rugido e chuva valem em volta toda: não precisa se virar para o alvo
	_attack_yaw = rotation.y if _all_around(attack) or aim.length() < 0.05 else atan2(-aim.x, -aim.z)


func _all_around(attack: Dictionary) -> bool:
	return str(attack.get("shape", "")) == "circle" and not bool(attack.get("dive", false)) and float(attack.get("offset", 0.0)) < 0.1


## De frente para o alvo? Se não, espera o corpo virar; quem fica correndo em volta leva o golpe assim mesmo.
func _faces(attack: Dictionary, to_target: Vector3, delta: float) -> bool:
	if _all_around(attack):
		return true
	_turn_wait += delta
	return absf(angle_difference(rotation.y, atan2(-to_target.x, -to_target.z))) <= FACE_FIRST or _turn_wait >= TURN_PATIENCE


## Entre um golpe e outro: ronda, recua ou só encara.
func _stalk(to_target: Vector3, reach: float, ready: bool, delta: float) -> Vector3:
	var toward := to_target.normalized()
	if _prowl > 0.0:
		_prowl = maxf(0.0, _prowl - delta)
		var around := toward.cross(Vector3.UP) * _flank_sign
		return _steer_around_obstacles((around + toward * clampf((reach - 6.0) * 0.35, -0.7, 0.7)).normalized()) * 0.36
	if ready:
		return Vector3.ZERO      # só está virando
	if reach < float((data["weight"] as Dictionary).get("room", 3.0)):
		_backing = true
		return -toward * 0.32
	return toward * 0.36 if reach > 4.6 else Vector3.ZERO


## Fim do golpe: às vezes emenda, às vezes toma fôlego; de tantos em tantos, ronda o herói.
func _breathe() -> void:
	var w: Dictionary = data["weight"]
	var span: Array = w["pause_fury" if in_fury() else "pause"]
	_attack_cd = maxf(_attack_cd, 0.0 if randf() < 0.25 else randf_range(float(span[0]), float(span[1])))
	_blows_to_prowl -= 1
	if _blows_to_prowl <= 0 and not in_fury() and bool(w.get("prowls", true)):
		_blows_to_prowl = randi_range(4, 6)
		_prowl = randf_range(1.3, 2.1)
		_attack_cd = maxf(_attack_cd, _prowl)
		_rpc_mob_sfx.rpc("idle")


func _move_name(move: Dictionary) -> String:
	return str(move.get("anim", move.get("cue", "")))


## Escolhe pelo que está vendo: rabo em quem está atrás, dentes em quem está perto, bote e sopro
## em quem está longe. Não repete o último golpe e sustenta a decisão por meio segundo.
func _heavy_choice(reach: float) -> Dictionary:
	_plan_time -= get_physics_process_delta_time()
	if not _plan.is_empty() and _plan_time > 0.0 and _attack_available(_plan):
		return _plan
	var to := _target_pos - global_position
	var behind := absf(angle_difference(rotation.y, atan2(-to.x, -to.z)))
	var options: Array[Dictionary] = []
	var weights: Array[float] = []
	var total := 0.0
	for cand: Dictionary in data["attacks"]:
		if not _attack_available(cand) or reach > float(cand.get("trigger", 1.6)):
			continue
		var score := 1.0
		match str(cand.get("anim", "")):
			"bite": score = 1.5 if behind < 1.2 else 0.3
			"tail": score = 2.6 if behind > 1.7 else 0.55
			"breath": score = 1.2 if reach > 4.0 else 0.45
			"pounce": score = 1.1 if reach > 5.5 else 0.15
			"dive": score = 0.7 if reach > 4.5 else 0.3
			"rain": score = 0.8
			"": score = float(cand.get("likes", 1.0)) * (1.0 if reach >= float(cand.get("best_from", 0.0)) else 0.35)
		if behind > 1.7 and not _all_around(cand):
			score *= 0.5
		var used := _last_anims.find(_move_name(cand))
		if used == 0:
			continue      # nunca o mesmo golpe duas vezes seguidas
		elif used == 1:
			score *= 0.6
		options.append(cand)
		weights.append(score)
		total += score
	_plan_time = 0.5
	_plan = data["attacks"][0]      # sem nada ao alcance (ou por escolha): chega perto para morder
	var roll := randf() * maxf(total, 1.4 if reach > 4.6 else 0.0)
	for i in options.size():
		roll -= weights[i]
		if roll <= 0.0:
			_plan = options[i]
			break
	return _plan


## Fração do bote percorrida: arranca, voa, freia. Vai de 0 a 1 no mesmo tempo de antes.
func _leap_ease(u: float) -> float:
	const IN := 0.2
	const OUT := 0.28
	var area := 1.0 - IN * 0.5 - OUT * 0.5
	if u < IN:
		return u * u / (2.0 * IN) / area
	if u < 1.0 - OUT:
		return (IN * 0.5 + u - IN) / area
	var left := 1.0 - u
	return 1.0 - left * left / (2.0 * OUT) / area


## Golpe emendado ("follow" em game_data): sai logo depois do primeiro, com aviso próprio,
## só se o alvo ainda estiver ao alcance dele. Não entra no rodízio dos golpes.
func _start_follow() -> bool:
	var next: Dictionary = _attack["follow"]
	if not is_instance_valid(_target_player) or not _target_player.call("is_alive") or _stagger > 0.0 or _rooted > 0.0:
		return false
	if _distance_to_target() > float(next["trigger"]) or not _has_clear_attack_line(_target_player):
		return false
	var to_target := _target_player.global_position - global_position
	to_target.y = 0.0
	_begin_attack(next, _aim_vector_for_attack(next, to_target))
	_attack_index -= 1
	return true


func _strike() -> void:
	state = "strike"
	_state_time = 0.0
	_attack_cd = 0.28
	var damage := _damage_of(_attack)
	if not multiplayer.is_server():
		return
	if _attack.get("harmless", false):
		_cast_power(damage)
		return
	var big: bool = data.get("boss", false)
	var radius_fx := float(_attack.get("radius", 0.0))
	var diving := bool(_attack.get("dive", false))
	var impact_offset := _dive_offset if diving else float(_attack.get("offset", 0.0 if encounter == "waystone" and radius_fx > 0.0 else 0.8))
	var shape := str(_attack.get("shape", ""))
	var lunging := bool(_attack.get("lunge", false))
	var reach := float(_attack.get("range", _attack.get("length", 0.0)))
	if _attack.has("fx") and not lunging and not diving:
		var fx_length := _line_length if _line_length >= 0.0 else float(_attack.get("length", 0.0))
		if _attack.has("root") or _attack.has("shove"):      # a teia abre e a língua gruda em quem elas pegam
			for player: Node3D in get_tree().get_nodes_in_group("players"):
				if player.call("is_alive") and _in_shape(player.global_position, 0.35):
					fx_length = minf(fx_length, maxf((player.global_position - _attack_origin).dot(_forward()), 1.2))
		_rpc_spell_fx.rpc(str(_attack["fx"]), _attack_origin, _forward(), fx_length, float(_attack.get("offset", 0.0)), radius_fx)
	elif _attack.has("fx") and str(_attack["fx"]) in ["arc_slash", "flame_sting"]:
		# Charged lunges finish with their element at the landing point.
		_rpc_spell_fx.rpc(str(_attack["fx"]), global_position - _forward() * 1.2, _forward(), 0.0, 0.0, 0.0)
	else:
		var center := _dive_target if diving else (global_position if lunging else _attack_origin + _forward() * impact_offset)
		_rpc_strike_fx.rpc(center, big, radius_fx, shape, _forward(), reach, float(_attack.get("angle", 0.0)), lunging)
	if _attack.has("echo"):
		var heart := _dive_target if diving else (global_position if lunging else _attack_origin + _forward() * (_line_length if _line_length >= 0.0 else impact_offset))
		_start_echo(_attack["echo"], heart, damage)
	if _attack.has("burn"):
		_start_burn(_attack["burn"], damage)
	if _attack.has("pool"):
		_start_pool(_attack["pool"], damage)
	for player: Node in get_tree().get_nodes_in_group("players"):
		if not player.call("is_alive") or _attack.get("lunge", false):
			continue
		if _in_shape((player as Node3D).global_position, 0.35) and _reaches(player as Node3D):
			player.call("deal_damage_from_server", damage, _attack_origin, float(_attack.get("poison", 0.0)), self)
			if _attack.has("root"):
				player.call("hinder_from_server", "root", 0.0, float(_attack["root"]), _attack_origin)
			if _attack.has("shove"):
				player.call("hinder_from_server", "shove", float(_attack["shove"]), 0.0, _attack_origin)
	# Lacaio tanque do Necromante provocando: absorve o golpe no lugar do herói
	if is_instance_valid(_taunt_player) and _taunt_player.has_method("minion_take_hit") and _taunt_player.call("is_alive"):
		if _in_shape(_taunt_player.global_position, 0.45):
			_taunt_player.call("minion_take_hit", damage)
	if _director == null:
		return
	for s: Dictionary in _director.call("structure_targets"):
		if _attack.get("lunge", false):
			if _closest_point_from(s, global_position).distance_to(global_position) <= radius + 0.6:
				_director.call("damage_structure", s["id"], damage)
			continue
		if _in_shape(_closest_point_from(s, _attack_origin + _forward() * 0.8), 0.25):
			_director.call("damage_structure", s["id"], damage)
	if not bool(_director.get("expedition")) and not _attack.get("lunge", false) and _in_shape(GameData.HEARTH_POS, 0.6):
		_director.call("damage_hearth", damage)
	elif not bool(_director.get("expedition")) and _attack.get("lunge", false) and global_position.distance_to(GameData.HEARTH_POS) < radius + 1.3:
		_director.call("damage_hearth", damage)


# --- Chão em chamas ("burn" em game_data) -------------------------------------------
## Fila de poças de fogo à frente do golpe: queimam em pulsos e empurram para fora.
func _start_burn(spec: Dictionary, full: float) -> void:
	var points := PackedVector3Array()
	for i in int(spec["count"]):
		_echo_point(points, PackedFloat32Array(), _attack_origin, _forward(), float(spec["from"]) + float(spec["step"]) * i, 0.0, true)
	if points.is_empty():
		return
	var now := Time.get_ticks_msec()
	_burns.append({"points": points, "radius": float(spec["radius"]), "hurt": full * float(spec["damage"]),
		"tick": int(float(spec["tick"]) * 1000.0), "until": now + int(float(spec["seconds"]) * 1000.0), "next": {}, "from": now + int(float(spec["tick"]) * 1000.0)})
	_rpc_burn.rpc(points, float(spec["radius"]), float(spec["seconds"]))


static var _gel_next := {}               # herói -> quando a gosma pode ferir de novo, seja de quem for


func _tick_burns() -> void:
	var now := Time.get_ticks_msec()
	for burn: Dictionary in _burns.duplicate():
		if now >= int(burn["until"]):
			_burns.erase(burn)
			continue
		for player: Node3D in get_tree().get_nodes_in_group("players"):
			var id := player.get_instance_id()
			if not player.call("is_alive") or now < int((burn["next"] as Dictionary).get(id, burn["from"])):
				continue
			for at: Vector3 in burn["points"]:
				var gap := player.global_position - at
				if absf(gap.y) <= 1.65 and Vector2(gap.x, gap.z).length() <= float(burn["radius"]):
					burn["next"][id] = now + int(burn["tick"])
					if burn.has("slow"):      # várias poças de gosma juntas ferem como uma só
						if now < int(_gel_next.get(id, 0)):
							break
						_gel_next[id] = now + int(burn["tick"])
					player.call("deal_damage_from_server", float(burn["hurt"]), at)
					if burn.has("slow"):
						player.call("hinder_from_server", "slow", 0.0, float(burn["slow"]), at, false)
					break


@rpc("authority", "call_local", "reliable")
func _rpc_burn(points: PackedVector3Array, zone: float, seconds: float) -> void:
	if Online.serving:
		return
	CreatureFx.burning_ground(get_parent().get_parent(), points, zone, seconds)


# --- Poderes próprios de cada mob ---------------------------------------------------
# "harmless": o golpe em si não fere; quem fere é o que ele deixa, sempre com aviso no chão.
const FRENZY_SPEED := 1.25
const FRENZY_RECOVER := 0.72
var _frenzy := 0.0
var _rested := {}                        # "key" (ou "cue") do golpe com "every" -> quando pode repetir (ms)
var _traps: Array[Dictionary] = []       # só no anfitrião
var _trap_nodes := {}                    # número da armadilha -> nó (todas as máquinas)
var _trap_count := 0


func _cast_power(damage: float) -> void:
	if _attack.has("call"):
		_howl(_attack["call"])
	if _attack.has("trap"):
		_set_traps(_attack["trap"], damage)
	if _attack.has("blink"):
		_blink(float(_attack["blink"]))
	if _attack.has("echo"):
		_start_echo(_attack["echo"], global_position, damage)


## Uivo: ele e os da mesma matilha correm mais e atacam de novo mais cedo.
func _howl(spec: Dictionary) -> void:
	var seconds := float(spec["seconds"])
	var pack: Array[NodePath] = [get_path()]
	_frenzy = seconds
	for other: Node in get_tree().get_nodes_in_group("enemies"):
		if other != self and other.get("kind") == kind and other.call("is_alive") and (other as Node3D).global_position.distance_to(global_position) <= float(spec["reach"]):
			other.set("_frenzy", seconds)
			if is_instance_valid(_target_player):
				other.call("receive_pack_alert", _target_player)
			pack.append(other.get_path())
	_rpc_mob_sfx.rpc("idle")
	_rpc_howl.rpc(pack, seconds)


@rpc("authority", "call_local", "unreliable")
func _rpc_howl(pack: Array[NodePath], seconds: float) -> void:
	if Online.serving:
		return
	var wolves: Array[Node3D] = []
	for path in pack:
		var wolf := get_node_or_null(path) as Node3D
		if wolf != null:
			wolves.append(wolf)
	if OrganicFx.enabled:
		MobPowers.howl(get_parent().get_parent(), wolves, seconds)


## Some e reaparece atrás do herói; o golpe vem no "follow", com aviso.
func _blink(gap: float) -> void:
	if not is_instance_valid(_target_player):
		return
	var hero := _target_player.global_position
	var way := (hero - global_position) * Vector3(1, 0, 1)
	if way.length_squared() < 0.01:
		return
	way = way.normalized()
	var from := global_position
	for turn: float in [0.0, 0.9, -0.9, 1.7, -1.7]:
		var side := way.rotated(Vector3.UP, turn)
		var spot := WorldTerrain.snap(hero + side * gap)
		if WorldTerrain.is_deep_water(spot) or absf(spot.y - hero.y) > 1.4 or projectile_reach(hero, side, gap + radius) < gap + radius - 0.05:
			continue
		global_position = spot + Vector3.UP * 0.05
		_target_pos = hero
		rotation.y = atan2(side.x, side.z)
		_rpc_blink.rpc(from, spot)
		return


@rpc("authority", "call_local", "unreliable")
func _rpc_blink(from: Vector3, to: Vector3) -> void:
	if Online.serving:
		return
	if OrganicFx.enabled:
		MobPowers.blink(get_parent().get_parent(), from, to)
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("creature_spell", "rift", to)


## Uma no caminho do herói e as outras dos lados: fecham no primeiro que pisar.
func _set_traps(spec: Dictionary, full: float) -> void:
	if not is_instance_valid(_target_player):
		return
	var hero := _target_player.global_position
	var run := (_target_player as CharacterBody3D).velocity * Vector3(1, 0, 1) if _target_player is CharacterBody3D else Vector3.ZERO
	var ahead := run.normalized() if run.length() > 1.0 else (global_position - hero).normalized() * Vector3(1, 0, 1)
	var points := PackedVector3Array()
	for i in int(spec["count"]):
		var side := 0.0 if i == 0 else (1.15 if i % 2 == 1 else -1.15)
		_echo_point(points, PackedFloat32Array(), hero, ahead.rotated(Vector3.UP, side), float(spec["from"]), 0.0, true)
	var now := Time.get_ticks_msec()
	for at in points:
		_trap_count += 1
		_traps.append({"id": _trap_count, "at": at, "radius": float(spec["radius"]), "hurt": full, "root": float(spec["root"]),
			"from": now + int(float(spec["arm"]) * 1000.0), "until": now + int(float(spec["seconds"]) * 1000.0)})
		_rpc_trap.rpc(_trap_count, at, float(spec["radius"]), float(spec["arm"]), float(spec["seconds"]))


@rpc("authority", "call_local", "reliable")
func _rpc_trap(id: int, at: Vector3, zone: float, arm: float, seconds: float) -> void:
	if Online.serving:
		return
	_trap_nodes[id] = MobPowers.trap(get_parent().get_parent(), self, at, zone, arm, seconds)


@rpc("authority", "call_local", "reliable")
func _rpc_trap_snap(id: int, at: Vector3) -> void:
	if Online.serving:
		return
	var node: Variant = _trap_nodes.get(id)
	MobPowers.trap_snap(get_parent().get_parent(), node if is_instance_valid(node) else null, at)
	_trap_nodes.erase(id)
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("play_3d", "parry", at, 24.0)


func _tick_traps() -> void:
	var now := Time.get_ticks_msec()
	for trap: Dictionary in _traps.duplicate():
		if now >= int(trap["until"]):
			_traps.erase(trap)
			continue
		if now < int(trap["from"]):
			continue
		for player: Node3D in get_tree().get_nodes_in_group("players"):
			var gap := player.global_position - (trap["at"] as Vector3)
			if player.call("is_alive") and absf(gap.y) <= 1.2 and Vector2(gap.x, gap.z).length() <= float(trap["radius"]) + 0.15:
				player.call("deal_damage_from_server", float(trap["hurt"]), trap["at"])
				player.call("hinder_from_server", "root", 0.0, float(trap["root"]), trap["at"])
				_rpc_trap_snap.rpc(int(trap["id"]), trap["at"])
				_traps.erase(trap)
				break


## Poça que fica no chão: "self" embaixo dele, "path" ao longo da investida.
func _start_pool(spec: Dictionary, full: float) -> void:
	var points := PackedVector3Array()
	var count := int(spec.get("count", 1))
	for i in count:
		var at := global_position if str(spec["spots"]) == "self" else _attack_origin.lerp(global_position, (i + 0.5) / count)
		at = WorldTerrain.snap(at)
		if not WorldTerrain.is_deep_water(at):
			points.append(at)
	if points.is_empty():
		return
	var now := Time.get_ticks_msec()
	var tick := int(float(spec["tick"]) * 1000.0)
	var burn := {"points": points, "radius": float(spec["radius"]), "hurt": full * float(spec["damage"]), "tick": tick,
		"until": now + int(float(spec["seconds"]) * 1000.0), "next": {}, "from": now + tick}
	if spec.has("slow"):
		burn["slow"] = float(spec["slow"])
	_burns.append(burn)
	_rpc_pool.rpc(str(spec["fx"]), points, float(spec["radius"]), float(spec["seconds"]))


@rpc("authority", "call_local", "reliable")
func _rpc_pool(fx: String, points: PackedVector3Array, zone: float, seconds: float) -> void:
	if Online.serving:
		return
	MobPowers.pool(get_parent().get_parent(), self, fx, points, zone, seconds)


# --- Segunda etapa do golpe ("echo" em game_data) -----------------------------------
var _echo_hits := {}      # herói -> até quando as zonas deste golpe não o acertam de novo


func _start_echo(spec: Dictionary, heart: Vector3, full: float) -> void:
	var points := PackedVector3Array()
	var delays := PackedFloat32Array()
	var count := int(spec["count"])
	var first := float(spec["delay"])
	var gap := float(spec.get("gap", 0.0))
	var hurt := full * float(spec["damage"])
	var venom := float(spec.get("poison", 0.0))
	var zone := float(spec["radius"])
	var pattern := str(spec["pattern"])
	if pattern == "chase":
		for i in count:
			get_tree().create_timer(0.05 + gap * i).timeout.connect(_echo_chase.bind(str(spec["fx"]), zone, first, hurt, venom))
		return
	if pattern == "sweep":      # o raio corre de um lado ao outro: cada coluna estoura depois da anterior
		var from_left := 1.0 if randf() < 0.5 else -1.0
		for i in count:
			var turn := deg_to_rad(float(spec["spread"])) * (float(i) / maxf(count - 1, 1) - 0.5) * from_left
			for row in int(spec.get("rows", 1)):
				_echo_point(points, delays, _attack_origin, _forward().rotated(Vector3.UP, turn), float(spec["from"]) + float(spec.get("step", 0.0)) * row, first + gap * i, true)
	elif pattern == "cage":     # fecha em volta do herói e por último estoura no meio
		var middle := WorldTerrain.snap(_target_player.global_position if is_instance_valid(_target_player) else heart)
		for i in count:
			_echo_point(points, delays, middle, Vector3.FORWARD.rotated(Vector3.UP, TAU * i / count), float(spec["from"]), first, false)
		_echo_point(points, delays, middle, Vector3.FORWARD, 0.0, first + gap, false)
	elif pattern == "trail":    # por onde a investida passou
		for i in count:
			_echo_point(points, delays, _attack_origin.lerp(heart, float(i) / maxf(count - 1, 1)), Vector3.FORWARD, 0.0, first + gap * i, false)
	elif pattern == "rain":
		var middle := _target_player.global_position if is_instance_valid(_target_player) else heart
		for i in count:   # uma em cada três cai em cima do alvo; o resto, espalhado em volta
			var far := 0.6 if i % 3 == 0 else lerpf(zone * 1.4, float(spec["from"]), randf())
			_echo_point(points, delays, middle, Vector3.FORWARD.rotated(Vector3.UP, i * 2.4 + randf() * 0.5), far, first + gap * i, false)
	else:
		for row in int(spec.get("rows", 1)):
			for i in count:
				var turn := TAU * (i + 0.5 * (row % 2)) / count
				if pattern == "fan":
					turn = deg_to_rad(float(spec["spread"])) * (float(i) / maxf(count - 1, 1) - 0.5)
				var from_pos := _attack_origin if pattern == "fan" else heart
				_echo_point(points, delays, from_pos, _forward().rotated(Vector3.UP, turn), float(spec["from"]) + float(spec.get("step", 0.0)) * row, first + gap * row, true)
	if points.is_empty():
		return
	_rpc_echo.rpc(str(spec["fx"]), heart, points, delays, zone)
	for i in points.size():
		get_tree().create_timer(delays[i]).timeout.connect(_echo_hit.bind(points[i], zone, hurt, venom))


## Uma zona, se houver chão seco e nada de parede entre ela e o centro.
func _echo_point(points: PackedVector3Array, delays: PackedFloat32Array, from_pos: Vector3, way: Vector3, far: float, delay: float, walls: bool) -> void:
	var at := WorldTerrain.snap(from_pos + way * far)
	if WorldTerrain.is_deep_water(at) or absf(at.y - from_pos.y) > 2.5:
		return
	if walls and projectile_reach(from_pos, way, far) < far - 0.1:
		return
	points.append(at)
	delays.append(delay)


func _echo_chase(fx: String, zone: float, delay: float, hurt: float, venom := 0.0) -> void:
	if not is_alive() or not is_instance_valid(_target_player) or not _target_player.call("is_alive"):
		return
	if _target_player.global_position.distance_to(global_position) > 16.0:
		return
	var at := WorldTerrain.snap(_target_player.global_position)
	if WorldTerrain.is_deep_water(at):
		return
	_rpc_echo.rpc(fx, global_position, PackedVector3Array([at]), PackedFloat32Array([delay]), zone)
	get_tree().create_timer(delay).timeout.connect(_echo_hit.bind(at, zone, hurt, venom))


func _echo_hit(at: Vector3, zone: float, hurt: float, venom := 0.0) -> void:
	if not is_alive():
		return
	var now := Time.get_ticks_msec()
	for player: Node3D in get_tree().get_nodes_in_group("players"):
		if not player.call("is_alive") or now < int(_echo_hits.get(player.get_instance_id(), 0)):
			continue
		var gap := player.global_position - at
		if absf(gap.y) <= 1.65 and Vector2(gap.x, gap.z).length() <= zone + 0.25:
			_echo_hits[player.get_instance_id()] = now + 350
			player.call("deal_damage_from_server", hurt, at, venom, self)


@rpc("authority", "call_local", "reliable")
func _rpc_echo(fx: String, heart: Vector3, points: PackedVector3Array, delays: PackedFloat32Array, zone: float) -> void:
	if Online.serving:
		return
	CreatureFx.echo(get_parent().get_parent(), self, _base, fx, heart, points, delays, zone)
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		for i in mini(points.size(), delays.size()):
			sm.call("_later", delays[i], sm.call.bind("creature_spell", fx, points[i]))


## The charge ends against a wall, tree or rock, not on touching the floor
## (the ground is a triangle mesh whose edges also report contacts).
func _lunge_blocked() -> bool:
	for i in get_slide_collision_count():
		if absf(get_slide_collision(i).get_normal().y) < 0.55:
			return true
	return false


## Swipes, slams and breaths stop at trees, rocks and walls too: a hero
## behind cover (or behind the wall they built) is not hit through it.
func _reaches(player: Node3D) -> bool:
	if _director == null or not _director.has_method("clear_line"):
		return true
	var from_pos := _dive_target if bool(_attack.get("dive", false)) else _attack_origin
	return bool(_director.call("clear_line", from_pos + Vector3(0, 1.2, 0), player))


## Sweep only the distance actually travelled, once per target. Walls stop the
## charge; nobody gets hit retroactively along the entire warning after it ends.
func _hit_lunge_segment(start: Vector3, finish: Vector3) -> void:
	var segment := finish - start
	segment.y = 0.0
	for player: Node3D in get_tree().get_nodes_in_group("players"):
		if not player.call("is_alive") or _lunge_hits.has(player.get_instance_id()):
			continue
		var relative := player.global_position - start
		if not WorldTerrain.level_with(player.global_position, start, 1.65):
			continue
		relative.y = 0.0
		var t := clampf(relative.dot(segment) / maxf(segment.length_squared(), 0.0001), 0.0, 1.0)
		if (relative - segment * t).length() <= float(_attack.get("width", 1.2)) * 0.5 + 0.35:
			_lunge_hits[player.get_instance_id()] = true
			player.call("deal_damage_from_server", _damage_of(_attack), start, float(_attack.get("poison", 0.0)), self)


func _closest_point_from(s: Dictionary, from: Vector3) -> Vector3:
	var a: Vector3 = s["a"]
	var b: Vector3 = s["b"]
	var ab := b - a
	var t := 0.0
	if ab.length_squared() > 0.0001:
		t = clampf((from - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return a + ab * t


## How far a projectile fired from `from` along `forward` flies before the
## scenery stops it (the director's physics check; full length without one).
func projectile_reach(from: Vector3, forward: Vector3, length: float) -> float:
	if _director == null or not _director.has_method("scenery_hit"):
		return length
	# Same height as the hit test in _reaches: low props don't stop it, cover does.
	var hit: Dictionary = _director.call("scenery_hit", from + Vector3(0, 1.2, 0), forward, length)
	return length if hit.is_empty() else float(hit["distance"])


## How far a charge along the attack facing gets before the body meets
## scenery (the same collision move_and_slide stops on); slopes don't stop it.
func lunge_reach(length: float) -> float:
	var forward := _forward()
	var from := global_transform
	from.origin += Vector3(0, 0.12, 0)
	var travelled := 0.0
	for _attempt in 3:
		var hit := KinematicCollision3D.new()
		var left := length - travelled
		if left <= 0.05 or not test_move(from, forward * left, hit, 0.02):
			return length
		travelled += hit.get_travel().length()
		if absf(hit.get_normal().y) < 0.55:
			return clampf(travelled, 0.5, length)
		from.origin += hit.get_travel() + Vector3(0, 0.08, 0)
	return length


func _forward() -> Vector3:
	return Vector3(-sin(_attack_yaw), 0, -cos(_attack_yaw))


func _in_shape(point: Vector3, extra: float) -> bool:
	var diving := bool(_attack.get("dive", false))
	if not diving and not WorldTerrain.level_with(point, _attack_origin, 1.65):
		return false
	var rel := point - _attack_origin
	rel.y = 0.0
	var forward := _forward()
	match str(_attack["shape"]):
		"circle":
			var off := _dive_offset if diving else float(_attack.get("offset", 0.0))
			var center := _dive_target if diving else _attack_origin + forward * off
			if diving and not WorldTerrain.level_with(point, _dive_target, 1.85):
				return false
			var flat := point - center
			flat.y = 0.0
			return flat.length() <= float(_attack["radius"]) + extra
		"cone":
			var dist := rel.length()
			if dist > float(_attack["range"]) + extra:
				return false
			if dist < 0.6:
				return true
			return rad_to_deg(forward.angle_to(rel)) <= float(_attack["angle"]) * 0.5 + 8.0
		"line":
			var right := forward.cross(Vector3.UP)
			var along := rel.dot(forward)
			# The lunge moved the spider: test against the whole path.
			var length := _line_length if _line_length >= 0.0 else float(_attack["length"])
			return along >= -0.5 and along <= length + extra and absf(rel.dot(right)) <= float(_attack["width"]) * 0.5 + extra
	return false


# --- Server API used by the director and players ----------------------------

func take_damage(amount: float, source: Node3D = null, knock := Vector3.ZERO, heavy := false) -> bool:
	if not is_alive():
		return false
	if data.get("lair", false) and data.get("boss", false) and source != null and source.is_in_group("players") and not _inside_chase_area(source):
		return false
	if Online.serving and source != null and source.is_in_group("players"):
		_join_fight(source)
	if state in ["strike", "recover"]:
		amount *= GameData.RECOVERY_DAMAGE_MULT
	# O escudo só cobre a frente. Pesados, flancos e a recuperação passam sem redução.
	elif kind=="azhar_warden" and state=="chase" and not heavy and source!=null and _stagger<=0.:
		var incoming := source.global_position-global_position
		incoming.y = 0
		if (-global_basis.z).dot(incoming.normalized())>.56:
			amount *= .54
	var blow := Vector3(knock.x, 0.0, knock.z)
	if blow.length_squared() < 0.001 and source != null and is_instance_valid(source):
		blow = global_position - source.global_position
		blow.y = 0.0
	if blow.length_squared() > 0.001:
		_last_blow_dir = blow.normalized()
	var was_calm := _base == "waystone_sentinel" and not _sentinel_enraged()
	health = maxf(0.0, health - amount)
	if was_calm and _sentinel_enraged() and health > 0.0:
		# Entra na fúria: interrompe o preparo, ruge parado e volta mais rápido.
		_roar_hold = SENTINEL_ROAR_TIME
		_attack_cd = maxf(_attack_cd, SENTINEL_ROAR_TIME + 0.25)
		if state == "windup":
			state = "chase"
			_state_time = 0.0
			_rpc_cancel_telegraph.rpc(_last_blow_dir)
	if health > 0.0 and data.has("fury") and not _fury_done and in_fury():
		# Metade da vida: larga o golpe que preparava e ruge.
		_attack_cd = 0.0
		if state == "windup":
			state = "chase"
			_state_time = 0.0
			_rpc_cancel_telegraph.rpc(_last_blow_dir)
	if health > 0.0 and Time.get_ticks_msec() > int(_sfx_cd):      # a morte toca com o corpo caindo
		_sfx_cd = float(Time.get_ticks_msec() + 550)
		_rpc_mob_sfx.rpc("hurt")
	if is_small() and health > 0.0:
		# Força de quem bateu: o inimigo demora mais para se recompor.
		var hold := 1.0
		if _director != null and source != null and source.is_in_group("players"):
			hold += float(_director.call("talent_stat", int(source.call("peer_id")), "stagger_pct"))
		if state == "chase":
			var far: bool = source != null and source.is_in_group("players") and str(source.get("class_id")) != "guardian"
			if far:
				_knock += knock if knock.length() >= PUSH_POWER else (Vector3.ZERO if radius >= BIG_BODY else knock * FAR_KNOCK)
				if _poise <= 0.0 or knock.length() >= PUSH_POWER:
					_poise = FAR_POISE
					_stagger = maxf(_stagger, FAR_STAGGER * hold)
				if global_position.distance_to(source.global_position) > RUSH_GAP:
					_rush = RUSH_SECONDS
			else:
				_knock += knock
				_stagger = 0.22 * hold
		elif heavy and state == "windup" and _interrupt_ready <= 0.0:
			_interrupt_ready = INTERRUPT_COOLDOWN
			interruptible = false
			# Golpe pesado (finalizador do combo ou poder pesado) quebra a preparação de mobs pequenos.
			state = "chase"
			_state_time = 0.0
			_attack_cd = maxf(_attack_cd, 0.72)
			_stagger = 0.45 * hold
			_knock += knock if knock.length_squared() > 0.01 else _last_blow_dir * 3.2
			_rpc_cancel_telegraph.rpc(_last_blow_dir)
	if source != null and source.is_in_group("players") and _inside_chase_area(source):
		_provoked_player = source
		_provoked_time = 7.5
		if _target_player == null:
			_target_player = source
			_target_pos = source.global_position
			_announce()
		_alert_pack(source)
	if health <= 0.0:
		if _director != null:
			_director.call("enemy_killed", self)
		queue_free()
		return true
	return false


## Servidor: o golpe foi aparado. O inimigo fica aberto na recuperação, onde já
## sofre RECOVERY_DAMAGE_MULT. Quem atacou de longe não se desequilibra.
func parried(by: Node3D) -> void:
	if not is_alive() or global_position.distance_to(by.global_position) > radius + 4.5:
		return
	var seconds := GameData.PARRY_STUN if is_small() else GameData.PARRY_STUN_BOSS
	state = "recover"
	_state_time = minf(_state_time, float(_attack.get("recover", 0.7)) - seconds)
	interruptible = false
	_stagger = maxf(_stagger, seconds)
	if is_small():
		var away := global_position - by.global_position
		away.y = 0.0
		_knock += away.normalized() * 5.0


## Nearby allies hear a packmate take damage and join the fight instead of
## idling obliviously while one creature gets picked off.
func _alert_pack(source: Node3D) -> void:
	for other: Node in get_tree().get_nodes_in_group("enemies"):
		if other == self or not other.call("is_alive"):
			continue
		if (other as Node3D).global_position.distance_to(global_position) <= 9.5:
			other.call("receive_pack_alert", source)


func receive_pack_alert(source: Node3D) -> void:
	if not is_instance_valid(source) or not source.call("is_alive") or not _inside_chase_area(source):
		return
	if _provoked_time <= 0.0:
		_provoked_player = source
		_provoked_time = 5.5
	if _target_player == null:
		_target_player = source
		_target_pos = source.global_position


## Drops the chase on this player and ignores them for a while (taunts too).
func lose_player(player: Node3D, seconds: float) -> void:
	_ignore_player = player
	_ignore_time = seconds
	if _target_player == player:
		_target_player = null
	if _taunt_player == player:
		_taunt_time = 0.0
	_retarget = 0.0


func apply_slow(seconds: float) -> void:
	_slow = maxf(_slow, seconds)


func apply_root(seconds: float) -> void:
	_rooted = maxf(_rooted, seconds)


func apply_taunt(player: Node3D, seconds: float) -> void:
	_taunt_player = player
	_taunt_time = seconds
	_retarget = 0.0


## "Nv N" sobre a barra: cinza fácil, branco igual, laranja +2, vermelho +3.
func _add_level_tag(bar_y: float) -> void:
	var tag := Label3D.new()
	tag.name = "LevelTag"
	tag.text = "Nv %d" % level
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.font_size = 40
	tag.outline_size = 10
	tag.pixel_size = 0.006
	tag.position = Vector3(0, bar_y + 0.24, 0)
	var mine := 1
	var director := get_tree().get_first_node_in_group("director")
	if director != null:
		mine = int(director.call("level_of", multiplayer.get_unique_id()))
	var gap := level - mine
	tag.modulate = Color("#ff5a4a") if gap >= 3 else Color("#ffa640") if gap >= 2 \
			else Color("#9aa0a6") if gap <= -3 else Color("#f2ead8")
	add_child(tag)

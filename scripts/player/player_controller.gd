extends CharacterBody3D
class_name PlayerController
## Local input, movement, combat and interaction for one adventurer. The owning
## peer simulates it; health and the downed state replicate to everyone. The
## server resolves hits through the GameDirector.

const ImpactFeel = preload("res://scripts/combat/impact_feel.gd")
const Online := preload("res://scripts/multiplayer/online_state.gd")
const Avatar = preload("res://scripts/player/character_avatar.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const CreatorCaves = preload("res://scripts/world/cave_maps.gd")
const GunFx = preload("res://scripts/combat/gun_fx.gd")
const Talents = preload("res://scripts/game/talents.gd")
const Attributes = preload("res://scripts/game/attributes.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const SLOT_COLORS: Array[Color] = [
	Color(0.16, 0.55, 0.92, 1.0),
	Color(0.18, 0.76, 0.45, 1.0),
	Color(0.95, 0.58, 0.16, 1.0),
	Color(0.84, 0.30, 0.72, 1.0),
]
const DOWN_TIME := 5.0
const REVIVE_TIME := 1.6
const INPUT_BUFFER_TIME := 0.14
const COYOTE_TIME := 0.10
const JUMP_RISE_GRAVITY := 17.0
const JUMP_FALL_GRAVITY := 25.0
const TARGET_RANGE := 18.0
## Ao abater o alvo travado, a trava salta para o inimigo mais próximo até aqui.
const AUTO_RETARGET_RANGE := 9.0
## Duração do "estalo" do anel ao travar num alvo novo.
const RING_SNAP_TIME := 0.2
const TARGET_BREAK_RANGE := 23.0

signal action_used(kind: String)

@export_category("Movement / Movimento")
@export_range(1.0, 12.0, 0.1) var move_speed: float = 5.0
## Snappy action-crawler feel: full speed in ~0.1 s, a stop in ~0.08 s.
@export_range(1.0, 120.0, 0.5) var acceleration: float = 50.0
@export_range(1.0, 160.0, 0.5) var deceleration: float = 64.0
## How fast the run direction bends toward a new input (rad/s): short curves
## that keep the speed instead of braking through the turn.
@export_range(1.0, 40.0, 0.5) var steer_rate: float = 16.0
@export_range(1.0, 40.0, 0.5) var turn_speed: float = 18.0
@export_range(0.4, 2.5, 0.05) var jump_height := 1.42
## Top-down: WASD follows the screen (W = up on screen). True brings back the
## old steering where W walks toward the mouse cursor.
@export var move_toward_cursor := false
## Top-down: true makes the hero always face the cursor (twin-stick); false
## faces the run direction and turns to the aim only while attacking.
@export var topdown_face_cursor := false

@export_category("Multiplayer")
@export var player_slot: int = 0:
	set(value):
		player_slot = posmod(value, SLOT_COLORS.size())
		_apply_visual_identity()

@export var display_name: String = "Jogador":
	set(value):
		display_name = value
		_apply_visual_identity()

# Replicated from the owner.
@export var health := 100.0
@export var max_health := 100.0
@export var mana := 80.0
@export var max_mana := 80.0
@export var downed := false
var _was_downed := false
@export var airborne := false
@export var swimming := false
@export var flying := false      # no ar com uma montaria que voa

var character_profile: Dictionary = {}
var class_id := "guardian"
var race_id := "human"
var kit: Dictionary = {}
var perks: Dictionary = {}

# Cooldowns and timers read by the HUD (owner only).
var attack_cooldown := 0.0
## Dodge charges: each dodge spends one; they come back one at a time.
## dodge_cooldown is the wait until the next dodge is possible (0 while a charge
## is left); dodge_recharge is the time until the next charge returns.
var dodge_cooldown := 0.0
var dodge_cooldown_max := 1.0
var dodge_charges := 2
var dodge_charges_max := 2
var dodge_recharge := 0.0
## Escudo (Guardião): segurar "guard" bloqueia; dois toques dentro de
## parry_double_click aparam o que chegar durante parry_window.
@export_range(0.1, 0.6, 0.01) var parry_double_click := 0.28
@export_range(0.05, 0.6, 0.01) var parry_window := 0.25
@export_range(0.0, 5.0, 0.1) var parry_cooldown_time := 1.2
const BLOCK_SPEED := 0.45      # andar com o escudo erguido
var blocking := false
var parry_cooldown := 0.0
var _parry_left := 0.0
var _guard_click := 0.0
var _hit_sources := {}         # servidor: caminho do inimigo -> quando o golpe saiu
var special_cooldown := 0.0
var special_cooldown_max := 10.0
var _base_special_cooldown := 10.0
# Class/race values before powers (talents.gd), reapplied by _refresh_powers.
var _base_speed := 5.0
var _base_dodge_charges := 2
var _base_dodge_recharge := 2.0
var _dodge_distance_mult := 1.0
var _damage_taken_mult := 1.0
var _powers_timer := 0.0
var technique_cooldown := 0.0
## Recarga dos poderes das teclas 1 a 5 (Arcanista).
var power_cooldowns: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _cast_lock := 0.0       # parado enquanto faz a pose do poder
# Deslocamento de um poder (salto, investida, recuo): espera, depois percorre.
var _power_move := Vector3.ZERO
var _power_move_wait := 0.0
var _power_move_left := 0.0
var _power_move_time := 0.0
var _power_asked := 0.0     # espera a resposta do servidor antes de pedir outro
var technique_window := 0.0
var immortal := false          # /imortal: só o anfitrião liga (chat.gd)
var unseen := false            # invisível (Modo Criador): ver set_unseen
var watching := 0             # quem o criador invisível acompanha de cima (0 = ninguém)
var creator_fly := false       # voo livre do Modo Criador: atravessa tudo (só o dono do corpo sabe)
const CREATOR_SPEED := 13.0
const CREATOR_RUSH := 3.0
var inventory_open := false
var down_timer := 0.0
var interaction: Dictionary = {}
## True while a menu (craft, shop, smith, journal...) is open: movement only, no combat.
var building := false
## Max health before crafted gear (leather armor adds on top of it).
var _base_max_health := 100.0
var _gear_health := 0.0
var _base_max_mana := 80.0
var _base_mana_regen := 1.8
var _mana_regen := 1.8
var interaction_progress := 0.0
var interaction_hold := 1.0

@onready var visual_root: Node3D = %VisualRoot
@onready var avatar: Avatar = $VisualRoot/CharacterAvatar
@onready var name_label: Label3D = %NameLabel

var camera_ground_height := 0.0
var _jump_buffer := 0.0
var _coyote := 0.0
var _jump_active := false
var _air_dash_used := false
var _combo_step := 0
var _combo_timer := 0.0
var _attack_lock := 0.0
var _dodge_time := 0.0
var _dodge_duration := 0.26
var _dodge_style := "roll"
var _dodge_trail_sent := false
var _dodge_landed := false
var _dodge_dir := Vector3.ZERO
## Mouse look: once the mouse moves (or clicks) the hero turns to face the cursor
## on the ground, walking with WASD while looking at it; touching a gamepad hands
## the facing back to the movement direction.
var mouse_look := false
const MOUSE_LOOK_MIN := 0.45
## Shots aim at the chest height above the ground under the cursor.
const AIM_HEIGHT := 1.1
## Physics layers the cursor ray meets: scenery (1) and enemies (4).
const AIM_RAY_MASK := 1 | 4
## Gamepad right stick: aim distance from the hero at a light and a full push.
const PAD_AIM_RANGE := Vector2(2.5, 10.0)
const PAD_AIM_DEADZONE := 0.28
const MOUSE_TURN_SPEED := 22.0
## Speed multiplier when walking straight away from where the hero looks.
const BACKPEDAL_SPEED := 0.72
const WALK_PACE := 1.35  # m/s segurando a tecla de andar (Ctrl); sem ela o herói corre
## Remembered horizontal aim direction for mouse-directed W movement in top-down
## mode so walking over the cursor never spins the hero in place.
var _mouse_move_forward := Vector3.ZERO
## Seconds the hero keeps facing the aim after an attack / while attack is held.
const AIM_HOLD_TIME := 0.42
var _aim_hold := 0.0
## Wall-corner assist: sideways probe offsets and how fast the hero is eased
## around a corner it walks into almost head-on.
const CORNER_PROBES: Array[float] = [0.12, 0.24, 0.36, 0.48]
var _dodge_distance := 0.0
var _invulnerable := 0.0
var _guard := 0.0
var _knock := Vector3.ZERO
## Walking velocity without knockback, so a hit pushes once instead of piling
## up every physics frame.
var _walk := Vector3.ZERO
var _interact_target: Node
var _harvest_timer := 0.0
var _regen_timer := 0.0
var _calm_time := 0.0          # segundos desde o último golpe dado ou recebido
var _dodge_buffer := 0.0
## Montaria: id do bicho em que o herói está ("" = a pé). Replicado; o visual é do companion.gd.
var mount := "":
	set(value):
		if mount == value:
			return
		mount = value
		if is_inside_tree():
			var sm := get_node_or_null("/root/SoundManager")
			if sm != null:
				sm.call("play_3d", "mount", global_position, 22.0)
		if _companion != null:
			_companion.call("ride", value)
## Forma de bicho do Druida ("" = humano): quem manda é o anfitrião (druid_forms.gd). Replicada
## para quem entrar depois; o corpo é `beast` (druid_form_visual.gd), no lugar do avatar.
const DruidData = preload("res://scripts/game/druid_data.gd")
var form := "":
	set(value):
		if form == value or (not value.is_empty() and not DruidData.is_form(value)):
			return
		form = value
		if is_node_ready():
			_wear_form()
## Dança em andamento ("" = nenhuma): quem manda é o dono. Replicada, para quem entrar depois ver.
const Emotes = preload("res://scripts/game/emotes.gd")
var dance := "":
	set(value):
		if dance == value or not (value.is_empty() or value.begins_with("Dance_")):
			return
		dance = value
		if is_node_ready():
			avatar.set_dance(value)
var _emoji_at := -10000
var beast: Node3D
var form_left := 0.0           # segundos até a forma se desfazer (dono)
var _dive := 0.0               # águia mergulhando: vai rente ao chão
var _haste := 0.0
var _haste_pct := 0.0
var _label_home := Vector2.ZERO
const Pets = preload("res://scripts/game/pets.gd")
const MOUNT_RADIUS := 0.65
var _companion: Node
var _gallop := 0.0
var mount_gallop := 0.0        # intensidade atual do galope (0..1.25) para visual e câmera
var _mount_block := 0.0
var _foot_radius := 0.0
## Voo: altura sobre o chão (ou a água), sobe no Espaço, desce no Ctrl.
const FLY_START := 3.2
const FLY_TOP := 9.0
const FLY_CLIMB := 6.5
const FLY_WEST := -250.0      # a serra em volta do mapa continua sendo o limite
const FLY_EAST := 152.0
const FLY_NORTH := -230.0
var _fly_height := 0.0
var _fly_leave := false      # G no ar: pousa e desce
## Nado: fração da corrida; a arrancada (tecla da esquiva) multiplica e vai cedendo.
const SWIM_SPEED := 0.90
const SWIM_DASH_BOOST := 2.4
const SWIM_DASH_TIME := 0.6
var _swim_dash := 0.0
## Fôlego (segundos de nado): regras em swimming.gd. Só a máquina do dono conta.
const Swimming = preload("res://scripts/game/swimming.gd")
var breath := Swimming.BASE_BREATH
var max_breath := Swimming.BASE_BREATH
var swim_level := 1
var _drown_beat := 0.0
var _breath_warned := false
var _special_buffer := 0.0
## A left click is remembered for a moment: a quick tap that presses and
## releases between two physics frames still shoots.
var _attack_buffer := 0.0
var _bar: ShaderMaterial
var _ground_ring: MeshInstance3D
var _ring_mat: ShaderMaterial
var _last_health := -1.0
var _previous_visual_yaw := 0.0
var locked_target: Node3D
var _target_ring: Node3D
var _target_ring_time := 0.0
var _target_ring_material: StandardMaterial3D
var _ring_target_id := 0        # alvo em que o anel já "estalou"
var _ring_snap := 0.0
var _lock_held := false         # havia um alvo vivo: se ele morrer, salta para outro
var _visual_armor := -1
var style := ""
var _voice_at := 0
var _director: Node


func _enter_tree() -> void:
	if name.is_valid_int():
		set_multiplayer_authority(name.to_int())


func _ready() -> void:
	avatar.sprite_allowed = true
	add_to_group("players")
	collision_layer = 2
	collision_mask = 1
	floor_max_angle = deg_to_rad(WorldTerrain.WALK_ANGLE)
	camera_ground_height = global_position.y
	avatar.set_profile(character_profile)
	var normalized: Dictionary = avatar.profile
	class_id = normalized.get("class", "guardian")
	race_id = normalized.get("race", "human")
	kit = GameData.class_kit(class_id)
	perks = GameData.race_perks(race_id)
	move_speed = float(kit["speed"]) * float(perks.get("speed_mult", 1.0))
	_base_speed = move_speed
	max_health = float(kit["max_health"]) + float(perks.get("health_bonus", 0.0))
	_base_max_health = max_health
	health = max_health
	_base_max_mana = float(kit.get("max_mana", 80.0))
	max_mana = _base_max_mana
	mana = max_mana
	_base_mana_regen = float(kit.get("mana_regen", 1.8))
	_mana_regen = _base_mana_regen
	dodge_cooldown_max = float(kit["dodge"].get("recharge", kit["dodge"].get("cooldown", 1.0)))
	dodge_charges_max = int(kit["dodge"].get("charges", 1))
	dodge_charges = dodge_charges_max
	_base_dodge_charges = dodge_charges_max
	_base_dodge_recharge = dodge_cooldown_max
	special_cooldown_max = float(kit["special"]["cooldown"]) * float(perks.get("special_cooldown", 1.0))
	_base_special_cooldown = special_cooldown_max
	if DisplayServer.get_name() != "headless":
		_bar = LowPoly.health_bar(self, 2.55, SLOT_COLORS[player_slot].lightened(0.2), 0.8)
		_bar.set_shader_parameter("visible_alpha", 0.0 if is_multiplayer_authority() else 1.0)
		_build_ground_ring()
	_apply_visual_identity()
	_companion = preload("res://scripts/player/companion.gd").new()
	_companion.name = "Companion"
	add_child(_companion)
	if not mount.is_empty():      # entrou na partida com alguém já montado
		_companion.call("ride", mount)
	if not form.is_empty():
		_wear_form()
	avatar.set_dance(dance)
	reset_physics_interpolation()


## Lampejo de cada elemento (sem entrada = gelo).
const BLINK_FX := {"fire": "fire_blink", "thunder": "thunder_blink"}
const BLINK_GLOW := {"fire": Color(1.0, 0.66, 0.3), "thunder": Color(1.0, 0.95, 0.65), "shadow": Color(0.28, 0.96, 0.72)}


## Estilo em uso (GameDirector.style_of): troca ataque básico, especial e aparência da magia.
func _set_style(new_style: String, weapon := "", picked := []) -> void:
	avatar.set_style(new_style)
	var new_gun := GameData.gun_kind(weapon) if new_style == "guns" else ""
	if style == new_style:
		if gun != new_gun or basics != picked:      # garrucha por minibesta, ou outro golpe no botão
			gun = new_gun
			basics = picked.duplicate()
			kit = GameData.kit_for(class_id, style, weapon, basics)
			_combo_step = 0
			_set_blocking(false)
		return
	basics = picked.duplicate()
	gun = new_gun
	if is_multiplayer_authority():
		# cada estilo tem a sua barra; a recarga da outra continua correndo guardada
		_resting_bars[style] = {"left": power_cooldowns.duplicate(), "at": Time.get_ticks_msec(), "q": special_cooldown, "t": technique_cooldown}
		var kept: Dictionary = _resting_bars.get(new_style, {})
		for i in power_cooldowns.size():
			power_cooldowns[i] = maxf(0.0, float(kept["left"][i]) - (Time.get_ticks_msec() - int(kept["at"])) / 1000.0) if not kept.is_empty() else 0.0
		if class_id == "druid":      # cada forma tem o seu Q e a sua técnica
			var gone := (Time.get_ticks_msec() - int(kept.get("at", 0))) / 1000.0
			special_cooldown = maxf(0.0, float(kept.get("q", 0.0)) - gone)
			technique_cooldown = maxf(0.0, float(kept.get("t", 0.0)) - gone)
			_powers_timer = 0.0
		_set_blocking(false)
	style = new_style
	kit = GameData.kit_for(class_id, style, weapon, basics)
	special_cooldown_max = float(kit["special"]["cooldown"]) * float(perks.get("special_cooldown", 1.0))
	_base_special_cooldown = special_cooldown_max
	_combo_step = 0


var _resting_bars := {}      # estilo -> recargas da barra quando ele saiu de uso


# --- Armas de mão do Patrulheiro (regras em scripts/game/sidearms.gd) -----------------

var gun := ""                # "pistol", "handbow" ou "" (arco)
var ammo := 0
var ammo_max := 0
var hot_shots := 0           # próximos tiros carregados
var reload_left := 0.0
var reload_missed := false   # já errou a faixa nesta recarga
var reload_hit := false      # acertou agora: o anel da mira brilha e apaga isto
var _reload_asked := 0.0


@rpc("any_peer", "call_local", "reliable")
func _rpc_ammo(n: int, most: int, hot: int, refill: bool) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	ammo = n if refill else mini(ammo, n)
	ammo_max = most
	hot_shots = hot
	if refill:
		reload_left = 0.0


@rpc("any_peer", "call_local", "reliable")
func _rpc_reload(seconds: float) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	reload_left = seconds
	reload_missed = false
	_combo_step = 0
	if _dodge_time <= 0.0:
		avatar.play_action("reload", 0, seconds)
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("play_3d", "reload", global_position, 16.0)


## Acertou a faixa: todos veem o brilho.
@rpc("any_peer", "call_local", "reliable")
func _rpc_reload_snap() -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	reload_left = 0.0
	reload_hit = true
	avatar.play_action("reload_snap", 0, 0.2)
	avatar.flash(Color(1.0, 0.82, 0.45), 0.4)
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("play_3d", "reload_snap", global_position, 20.0, 0.0)


## Botão direito: começa a recarga; durante ela, tenta a faixa clara (uma vez só).
func _press_reload() -> void:
	var director := _get_director()
	if director == null:
		return
	var at := -1.0
	if reload_left > 0.0:
		if reload_missed:
			return
		at = 1.0 - reload_left / GameData.RELOAD_SECONDS
		reload_missed = true
		if at < GameData.RELOAD_ZONE[0] or at > GameData.RELOAD_ZONE[1]:
			var sm := get_node_or_null("/root/SoundManager")
			if sm != null:
				sm.call("play_ui", "ui_error", -3.0)
	elif ammo >= ammo_max or _reload_asked > 0.0:
		return
	_reload_asked = 0.25
	director.get_node("Sidearms").rpc_id(1, "request_reload", at)


# --- Duas espadas (regras em GameDirector: Ritmo e Contra-corte) ---------------------

var rhythm := 0              # pontos acesos (0 a GameData.RHYTHM_MAX)
var _rhythm_pips: Node3D
var _exposed := 0.0          # errou o Contra-corte: recebe mais dano
var _countered := false
var _hops := PackedVector3Array()    # paradas da Dança das Lâminas
var _hop_from := Vector3.ZERO
var _hop_beat := 0.2
var _hop_left := 0.0
var _hop_wait := 0.0


## `spent`: pontos gastos agora por um poder (-1 = nenhum poder).
@rpc("any_peer", "call_local", "reliable")
func _rpc_rhythm(points: int, spent: int) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	if _rhythm_pips == null:
		_rhythm_pips = preload("res://scripts/player/rhythm_pips.gd").new()
		add_child(_rhythm_pips)
	_rhythm_pips.call("show_points", points, spent > 0)
	rhythm = points
	avatar.set_rhythm(points, spent)


## Velocidade de ataque: +5% por ponto de Ritmo.
func attack_tempo() -> float:
	if _swift > 0 and bool(basic_of(_combo_button).get("roam", false)) and style == "bow":
		return 1.0 + GameData.Basics.SWIFT_SPEED * _swift
	return 1.0 + GameData.RHYTHM_SPEED * rhythm if style == "dual" else 1.0


# --- Passiva da classe (scripts/game/passives.gd) ---------------------------------------

var passive_points := 0      # pontos acesos; só o servidor muda
var passive_wait := 0.0      # descanso do Passo do Caçador, para a tela
signal passive_used


@rpc("any_peer", "call_local", "reliable")
func _rpc_passive(points: int, used: bool) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	passive_points = points
	if used:
		passive_wait = GameData.Passives.STEP_REST
		passive_used.emit()


# --- Golpe de cada botão do mouse (scripts/game/basics.gd) ------------------------------

## Ação de entrada de cada botão: 0 = esquerdo, 1 = direito.
const BUTTONS := ["attack", "guard"]
var basics: Array = []       # [esquerdo, direito] em uso
var _combo_button := 0       # botão do combo atual
var _buffer_button := 0
var _swift := 0              # Flecha Ligeira: acertos seguidos no mesmo alvo
var _swift_left := 0.0
var _ward := 0.0             # Escudo e Lâmina: defesa automática reforçada


## Ataque do botão; {} quando ele bloqueia, contra-corta ou recarrega.
func basic_of(button: int) -> Dictionary:
	return kit.get("basic2" if button == 1 else "basic", {})


func _button_held(button: int) -> bool:
	return Input.is_action_pressed(BUTTONS[button])


## Botão que ataca e está apertado agora (-1 = nenhum).
func _attack_button() -> int:
	for button in 2:
		if not basic_of(button).is_empty() and _button_held(button):
			return button
	return -1


## Ação de entrada do bloqueio, contra-corte ou recarga ("" = não está em nenhum botão).
func guard_action() -> String:
	for button in 2:
		if basic_of(button).is_empty():
			return BUTTONS[button]
	return ""


@rpc("any_peer", "call_local", "reliable")
func _rpc_swift(hits: int) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	_swift = clampi(hits, 0, GameData.Basics.SWIFT_MAX)
	_swift_left = GameData.Basics.SWIFT_SECONDS


## Impulso do golpe: passo à frente ou coice, na hora em que ele pesa.
func _basic_push(push: Array, aim: Vector3, tempo: float) -> void:
	get_tree().create_timer(maxf(float(push[1]) / tempo, 0.01)).timeout.connect(func() -> void:
		if is_inside_tree() and not downed and not swimming and _dodge_time <= 0.0 and _power_move_left <= 0.0:
			_knock = aim * float(push[0]))


## O golpe matou alguém: o poder volta a ficar pronto.
@rpc("any_peer", "call_local", "reliable")
func _power_ready(power_id: String) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority():
		return
	var director := _get_director()
	var index: int = (director.call("equipped_powers", peer_id(), class_id) as Array).find(power_id) if director != null else -1
	if index >= 0:
		power_cooldowns[index] = 0.0


@rpc("any_peer", "call_local", "reliable")
func _blade_hops(stops: PackedVector3Array, wait: float, beat: float) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority() or downed:
		return
	_hops = stops
	_hop_wait = wait
	_hop_beat = maxf(beat, 0.05)
	_hop_left = _hop_beat
	_hop_from = global_position
	_invulnerable = maxf(_invulnerable, wait + beat * stops.size() + 0.15)


## Atravessa de uma parada à outra; o servidor já conferiu o caminho.
func _advance_hops(delta: float) -> void:
	velocity = Vector3.ZERO
	_walk = Vector3.ZERO
	if _hop_wait > 0.0:
		_hop_wait -= delta
		_hop_from = global_position
		return
	_hop_left -= delta
	var stop := _hops[0]
	var way := stop - _hop_from
	way.y = 0.0
	if way.length_squared() > 0.01:
		_face(way.normalized(), 0.0, true)
	# a maior parte do compasso correndo, o resto cortando
	global_position = _hop_from.lerp(stop, smoothstep(0.0, 0.7, 1.0 - _hop_left / _hop_beat)) + Vector3.UP * 0.05
	if _hop_left <= 0.0:
		_hop_from = stop
		_hop_left = _hop_beat
		_hops.remove_at(0)


func is_alive() -> bool:
	return not downed and is_inside_tree()


func peer_id() -> int:
	return name.to_int() if name.is_valid_int() else 1


func _get_director() -> Node:
	if _director == null:
		_director = get_tree().get_first_node_in_group("director")
	return _director


var _gear_check := 0.0
var _gear_sum_at := 0
var _look_wait := 0.0              # próxima procura do que dá para usar por perto
var _look_from := Vector3.INF


func _show_gear(director: Node) -> void:
	var tier: int = director.call("armor_tier", peer_id())
	if tier != _visual_armor:
		_visual_armor = tier
		avatar.set_armor_tier(tier)
	var worn := {}
	for slot: String in GameData.ARMOR_FIELDS:
		worn[slot] = str(director.call("equipped_item", peer_id(), slot))
	avatar.wear(worn)
	avatar.set_weapon_enchant(str(director.call("equipped_enchant", peer_id())))
	avatar.set_weapon_skin(str(director.call("equipped_item", peer_id(), "weapon")))
	avatar.set_shield_skin(str(director.call("equipped_item", peer_id(), "shield")))
	_set_style(str(director.call("style_of_player", self)), str(director.call("equipped_item", peer_id(), "weapon")), director.call("basics_of", peer_id()))


func _process(delta: float) -> void:
	var director := _get_director()
	if director != null:
		if downed != _was_downed and multiplayer.has_multiplayer_peer() and multiplayer.is_server():
			_was_downed = downed
			if downed and director.get("progress").has(peer_id()):
				var record: Dictionary = director.get("progress")[peer_id()]
				var weapon := str(director.call("equipped_item", peer_id(), "weapon"))
				if not weapon.is_empty() and str(record.get("worn_weapon", "")).is_empty():
					record["worn_weapon"] = weapon
					director.set("_dirty", true)
					director.rpc_id(peer_id(), "_rpc_event", "warning", "Arma danificada (-5%). Bruno repara por 5 moedas. / Damaged weapon (-5%). Bruno repairs for 5 gold.")
		# A roupa dos outros é conferida cinco vezes por segundo; a sua, quinze (a troca parece na hora).
		_gear_check -= delta
		if _gear_check <= 0.0:
			_gear_check = 0.066 if is_multiplayer_authority() else 0.2
			_show_gear(director)
	# MultiplayerSynchronizer already reproduces velocity on remote avatars.
	var ground := Vector2(velocity.x, velocity.z).length() if _dodge_time <= 0.0 else 0.0
	avatar.set_movement_ratio(ground / move_speed)
	# Movement relative to where the hero looks (+1 forward, -1 backwards;
	# side +1 = to the hero's right) for backpedal / strafe animations.
	var flat_vel := Vector3(velocity.x, 0.0, velocity.z)
	if ground > 0.3:
		var fwd := _facing()
		fwd.y = 0.0
		fwd = fwd.normalized()
		avatar.move_forward = flat_vel.normalized().dot(fwd)
		avatar.move_side = flat_vel.normalized().dot(fwd.cross(Vector3.UP))
	else:
		avatar.move_forward = 1.0
		avatar.move_side = 0.0
	avatar.ground_speed = ground
	avatar.airborne = airborne
	avatar.swimming = swimming and mount.is_empty()      # montado, quem nada é o bicho
	var surface := WorldTerrain.water_surface_at(global_position)
	avatar.water_level = -1000.0 if is_nan(surface) else surface
	if _ground_ring != null:
		_ground_ring.position.y = 0.80 if swimming else 0.02   # na água o anel fica rente à superfície, não no fundo
		if flying:      # no ar ele marca o chão embaixo
			_ground_ring.position.y = _flight_ground(global_position) + 0.10 - global_position.y
	var yaw := visual_root.rotation.y
	avatar.turn_lean = clampf(angle_difference(_previous_visual_yaw, yaw) / maxf(delta * 8.0, 0.001), -1.0, 1.0)
	_previous_visual_yaw = yaw
	avatar.set_downed(downed)
	if _bar != null:
		_bar.set_shader_parameter("ratio", clampf(health / maxf(max_health, 1.0), 0.0, 1.0))
	if _last_health >= 0.0 and health < _last_health - 0.5 and not is_multiplayer_authority():
		avatar.flash()
	_last_health = health
	name_label.modulate.a = 0.55 if downed else 1.0
	if is_multiplayer_authority():
		_apply_gear()
		_update_target_lock(delta)
	if is_multiplayer_authority() and not downed and not inventory_open and not _is_ui_text_focused():
		if Input.is_action_just_pressed("dodge") and not building:
			_dodge_buffer = INPUT_BUFFER_TIME
		if Input.is_action_just_pressed("special") and not building:
			_special_buffer = INPUT_BUFFER_TIME
		if Input.is_action_just_pressed("jump") and not building:
			_jump_buffer = INPUT_BUFFER_TIME


func _input(event: InputEvent) -> void:
	if not is_multiplayer_authority():
		return
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		mouse_look = true
	elif event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.4):
		mouse_look = false
	if downed or inventory_open or building or _is_ui_text_focused():
		return
	if KeyBinds.hit(event, "cycle_target"):
		cycle_target()
		get_viewport().set_input_as_handled()
	elif KeyBinds.hit(event, "clear_target") and is_instance_valid(locked_target):
		clear_target()
		get_viewport().set_input_as_handled()
	elif KeyBinds.hit(event, "loot") and _interact_target != null \
			and interaction.get("kind", "") == "loot" and not _interact_target.has_method("request_open") \
			and Time.get_ticks_msec() >= int(get_meta("loot_block", 0)):
		get_tree().call_group("loot_menu", "open_for", self, _interact_target)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		# Clicar numa estação ao alcance abre a tela dela.
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and _click_station():
			get_viewport().set_input_as_handled()
			return
		var button := 0 if event.is_action_pressed("attack") else 1 if event.is_action_pressed("guard") else -1
		if button >= 0 and _topdown_aiming():
			var over := get_viewport().gui_get_hovered_control()
			if not (over is BaseButton) and not basic_of(button).is_empty():
				_attack_buffer = INPUT_BUFFER_TIME
				_buffer_button = button
		if button == 1:
			target_enemy_under_cursor(can_parry())
		elif event.button_index == MOUSE_BUTTON_MIDDLE and not KeyBinds.uses(KeyBinds.MIDDLE):
			cycle_target()


func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority():
		return
	_tick_timers(delta)
	if creator_fly:
		_tick_creator(delta)
		return

	var input_vector := Vector2.ZERO
	var typing := _is_ui_text_focused()
	if not typing and not downed and not inventory_open:
		input_vector = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var move_direction := _get_move_direction(input_vector)
	_update_swimming()
	if not dance.is_empty() and (input_vector.length_squared() > 0.01 or not can_dance() or _attack_lock > 0.0 or _cast_lock > 0.0 \
			or _dodge_time > 0.0 or _power_move_left > 0.0 or blocking or interaction_progress > 0.0):
		dance = ""
	_tick_breath(delta, move_direction.length_squared() > 0.01)
	var can_act := not typing and not downed and not building and not inventory_open and (not swimming or DruidData.is_swimmer(form))
	var grounded := is_on_floor()
	if swimming and not typing and not downed and not building and not inventory_open \
			and (_dodge_buffer > 0.0 or Input.is_action_just_pressed("dodge")):
		_try_swim_dash(move_direction)
	var free_hands := not typing and not downed and not building and not inventory_open
	if free_hands and swimming and class_id == "druid" and not DruidData.is_swimmer(form):      # na água ele só vira forma aquática ou volta a si
		for i in power_cooldowns.size():
			if Input.is_action_just_pressed("power_%d" % (i + 1)):
				_try_power(i)
	if free_hands and Input.is_action_just_pressed("swap_style") and _cast_lock <= 0.0 and _get_director() != null:
		_get_director().rpc_id(1, "request_swap_style")
	if free_hands and form.is_empty() and Input.is_action_just_pressed("mount"):
		if mount.is_empty():
			_try_mount()
		elif flying:
			_fly_leave = true
		else:
			dismount()
	if not mount.is_empty():
		_tick_mount(delta, can_act)
	if can_act:
		if Pets.can(mount, "fly"):
			_tick_flight(delta, grounded)
		elif DruidData.is_flyer(form):
			_tick_eagle(delta)
		elif not swimming:
			_update_jump_input(grounded)
		if mount.is_empty() and not swimming and (_dodge_buffer > 0.0 or Input.is_action_just_pressed("dodge")) and _try_dodge(move_direction):
			_dodge_buffer = 0.0
		if not flying:
			_update_guard()
		if Input.is_action_just_pressed("campfire"):
			light_campfire()
		if Input.is_action_just_pressed("aid"):
			var director := _get_director()
			if director != null:
				director.get_node("Survival").rpc_id(1, "request_aid", "")
		if Input.is_action_just_pressed("potion"):
			var director := _get_director()
			if director != null:
				director.get_node("Survival").rpc_id(1, "request_potion")
		if Input.is_action_just_pressed("mana_potion"):
			var director := _get_director()
			if director != null:
				director.get_node("Survival").rpc_id(1, "request_mana_potion")
	else:
		_jump_buffer = 0.0
		_guard_click = 0.0
		_parry_left = 0.0
		_set_blocking(false)

	if downed:
		down_timer -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		_walk = Vector3.ZERO
		_hops.clear()
		if down_timer <= 0.0:
			_respawn_at_hearth()
	elif not _hops.is_empty():
		_advance_hops(delta)
	elif _dodge_time > 0.0:
		_advance_dodge(delta, move_direction)
	else:
		var look := Vector3.ZERO
		if not inventory_open and not downed and interaction_progress <= 0.0:
			var pad := _pad_aim_offset()
			if pad != Vector3.ZERO:
				look = pad.normalized()
			elif (mouse_look or _topdown_aiming()) and (topdown_face_cursor or _aim_hold > 0.0 or blocking \
					or (can_act and _attack_held())):
				# Action-crawler feel: the hero faces the run direction and only
				# turns to the cursor while attacking (and a beat after).
				look = _cursor_direction()
		var speed := move_speed * (0.75 if _attack_lock > 0.0 and style != "guns" and not bool(basic_of(_combo_button).get("roam", false)) else 1.0)
		if _haste > 0.0:
			speed *= 1.0 + _haste_pct
		if swimming:
			speed *= _swim_pace()
		elif not mount.is_empty():
			speed *= (Pets.can(mount, "fly") if flying else Pets.speed(mount)) * Pets.gallop_multiplier(_gallop)
		if blocking:
			speed *= BLOCK_SPEED
		if _mire_left > 0.0 and not flying:
			speed *= MIRE_PACE
		if _cast_lock > 0.0 or _root_left > 0.0:
			speed = 0.0
		if Input.is_action_pressed("walk") and not flying and not swimming:
			speed = minf(speed, WALK_PACE)
		if interaction_progress > 0.0:
			speed = 0.0
		# While facing the aim, walking away from it is a slower backpedal and
		# sideways a slight strafe.
		if look != Vector3.ZERO and move_direction.length_squared() > 0.001:
			var along := move_direction.normalized().dot(look)
			speed *= lerpf(BACKPEDAL_SPEED, 1.0, clampf((along + 1.0) * 0.5, 0.0, 1.0) ** 0.6)
		if swimming and _swim_dash > 0.0:
			if move_direction.length_squared() > 0.01:
				_dodge_dir = _dodge_dir.slerp(move_direction.normalized(), minf(6.0 * delta, 1.0)).normalized() \
						if _dodge_dir.dot(move_direction) > -0.9 else move_direction.normalized()
			_walk = _dodge_dir * move_speed * _swim_pace() * lerpf(1.0, SWIM_DASH_BOOST if mount.is_empty() else Pets.GALLOP_BOOST * 1.25, _swim_dash / SWIM_DASH_TIME)
			_swim_dash = maxf(0.0, _swim_dash - delta)
			move_direction = _dodge_dir
		else:
			_walk = _steer_walk(_walk, move_direction * speed, delta, grounded or flying)
		velocity.x = _walk.x + _knock.x
		velocity.z = _walk.z + _knock.z
		if _power_move_wait > 0.0:
			_power_move_wait -= delta
		elif _power_move_left > 0.0:
			var step := minf(delta, _power_move_left)
			_power_move_left -= step
			var burst := _power_move * (step / _power_move_time / delta)
			velocity.x = burst.x
			velocity.z = burst.z
			_walk = Vector3.ZERO
		# The hero turns to the aim (cursor or right stick) while attacking and
		# a beat after; otherwise it faces the run direction.
		if _attack_lock > 0.0:
			pass
		elif look != Vector3.ZERO:
			visual_root.rotation.y = lerp_angle(visual_root.rotation.y, atan2(-look.x, -look.z), 1.0 - exp(-MOUSE_TURN_SPEED * delta))
		elif move_direction.length_squared() > 0.001:
			# Sliding along a wall: face where the hero really goes.
			var real := get_real_velocity()
			real.y = 0.0
			if is_on_wall() and real.length() > 1.2 and real.normalized().dot(move_direction.normalized()) > 0.2:
				_face(real.normalized(), delta)
			else:
				_face(move_direction, delta)

	if swimming:
		var surface := WorldTerrain.water_surface_at(global_position)
		velocity.y = clampf((surface - (0.85 if mount.is_empty() else Pets.DRAFT) - global_position.y) * 6.0, -3.0, 3.0)
	elif flying:
		var ahead := _flight_ground(global_position + Vector3(velocity.x, 0.0, velocity.z) * 0.35)
		var wanted := maxf(_flight_ground(global_position), ahead) + (0.5 if _dive > 0.0 else _fly_height) - global_position.y
		velocity.y = move_toward(velocity.y, clampf(wanted * 3.5, -9.0, 8.0), 34.0 * delta)
	elif grounded:
		if velocity.y < 0.0:
			velocity.y = 0.0
	else:
		if _jump_active and velocity.y > 0.0 and not Input.is_action_pressed("jump"):
			velocity.y = minf(velocity.y, 2.6)
		velocity.y -= (JUMP_RISE_GRAVITY if velocity.y > 0.0 else JUMP_FALL_GRAVITY) * delta

	var vertical_speed := velocity.y
	var wanted_flat := Vector3(velocity.x, 0.0, velocity.z)
	var climbing := grounded and not swimming and not flying and WorldTerrain.ride(self)
	move_and_slide()
	if climbing:
		WorldTerrain.settle(self)
	if not downed and _dodge_time <= 0.0:
		_corner_assist(wanted_flat, delta)
	var min_terrain_y := WorldTerrain.height_at(global_position.x, global_position.z)
	if global_position.y < min_terrain_y - 0.12:
		global_position.y = min_terrain_y + 0.02
		if velocity.y < 0.0:
			velocity.y = 0.0
	if flying:
		_hold_flight_inside()
		camera_ground_height = global_position.y
	airborne = not swimming and not flying and not is_on_floor()
	if swimming:
		camera_ground_height = WorldTerrain.water_surface_at(global_position)
	if is_on_floor():
		camera_ground_height = global_position.y
		_air_dash_used = false
		_coyote = COYOTE_TIME
		if not grounded and vertical_speed < -3.4 and not downed:
			if mount.is_empty():
				_rpc_action.rpc("land", 0)
			else:
				_rpc_action.rpc("mount_land", int(clampf(absf(vertical_speed) * 10.0, 20.0, 140.0)))
		if velocity.y <= 0.0:
			_jump_active = false
	if _dodge_time > 0.0:
		for i in get_slide_collision_count():
			var normal := get_slide_collision(i).get_normal()
			normal.y = 0.0
			if normal.length_squared() < 0.04:
				continue
			normal = normal.normalized()
			var hit := normal.dot(_dodge_dir)
			if hit < -0.88:
				# Straight into a wall: the roll stops there.
				_dodge_time = 0.0
				_walk = Vector3.ZERO
				_invulnerable = minf(_invulnerable, 0.045)
				break
			elif hit < -0.05:
				# Glancing hit: the roll slides along the wall instead of dying.
				_dodge_dir = _dodge_dir.slide(normal).normalized()
				break

	_hearth_regen(delta)
	_regen_mana(delta)
	if not can_act or _dodge_time > 0.0 or not is_on_floor():
		_update_interaction(delta, false)
	if not can_act or (flying and not DruidData.is_flyer(form)):
		_dodge_buffer = 0.0
		_special_buffer = 0.0
		_attack_buffer = 0.0 if flying else _attack_buffer
		return
	if _dodge_time <= 0.0 and (_attack_held() or _attack_buffer > 0.0):
		_try_attack(_buffer_button if _attack_buffer > 0.0 else _attack_button())
	if _special_buffer > 0.0 or Input.is_action_just_pressed("special"):
		if _try_special():
			_special_buffer = 0.0
	if Input.is_action_just_pressed("technique"):
		_try_technique()
	for i in power_cooldowns.size():
		if Input.is_action_just_pressed("power_%d" % (i + 1)) and not building:
			_try_power(i)
	if _dodge_time <= 0.0 and is_on_floor() and not swimming:
		_update_interaction(delta, Input.is_action_pressed("interact"))


func _update_swimming() -> void:
	var surface := WorldTerrain.water_surface_at(global_position)
	var wet := not is_nan(surface) and not downed
	if wet:
		var bed := WorldTerrain.height_at(global_position.x, global_position.z)
		wet = surface - bed > 1.05 and global_position.y < surface - (0.30 if swimming else 0.55)
	if wet and not swimming:
		if Pets.can(mount, "swim") <= 0.0:
			dismount()
		_dodge_time = 0.0
		_power_move_left = 0.0
		_power_move_wait = 0.0
		_cast_lock = 0.0
		_attack_lock = 0.0
		_jump_active = false
		_coyote = 0.0
		_attack_buffer = 0.0
		PixelFx.emit(get_parent(), Vector3(global_position.x, surface, global_position.z), "water")
		var sm := get_node_or_null("/root/SoundManager")
		if sm != null:
			sm.call("play_3d", "splash_in", global_position, 24.0)
	swimming = wet
	if not wet:
		_swim_dash = 0.0
	floor_snap_length = 0.0 if swimming or flying else 0.3


## Nadando com o próprio corpo o fôlego cai; em terra, voando ou montado ele volta. No zero o
## herói quase não avança e perde vida até achar onde pisar. De golfinho o fôlego fica parado.
func _tick_breath(delta: float, moving: bool) -> void:
	var director := _get_director()
	if director != null:
		var level := int(director.call("swim_level", peer_id()))
		if level != swim_level:
			swim_level = level
			breath += maxf(Swimming.breath_for(level) - max_breath, 0.0)      # subiu de nível: o ganho já vale
		max_breath = Swimming.breath_for(level)
	breath = clampf(breath, 0.0, max_breath)
	if downed or immortal:
		breath = max_breath
		return
	if swimming and DruidData.is_swimmer(form):
		return
	if not swimming or not mount.is_empty():
		breath = minf(max_breath, breath + max_breath / Swimming.REST_TIME * delta)
		_drown_beat = 0.0
		return
	var had := breath
	breath = maxf(0.0, breath - delta * (1.0 if moving else Swimming.IDLE_DRAIN))
	var low := max_breath * Swimming.LOW
	if breath > low:
		_breath_warned = false
	elif not _breath_warned:
		_breath_warned = true
		Fx.floating_text(get_parent(), global_position + Vector3(0, 2.0, 0), "Fôlego acabando!", Color("#ffd766"), 34)
	if breath > 0.0:
		_drown_beat = 0.0
		return
	_calm_time = 0.0      # engolindo água ninguém descansa
	if had > 0.0:
		Fx.floating_text(get_parent(), global_position + Vector3(0, 2.4, 0), "Sem fôlego!", Fx.COLORS["hurt"], 40)
	_drown_beat += delta
	if _drown_beat < 1.0:
		return
	_drown_beat -= 1.0
	var lost := max_health * Swimming.DROWN_PCT
	health = maxf(0.0, health - lost)
	_rpc_feedback.rpc("drown", lost)
	if health <= 0.0:
		_go_down()


func _update_jump_input(grounded: bool) -> void:
	if Input.is_action_just_pressed("jump"):
		_jump_buffer = INPUT_BUFFER_TIME
	if _jump_buffer <= 0.0 or _jump_active or (not grounded and _coyote <= 0.0):
		return
	_jump_buffer = 0.0
	_coyote = 0.0
	_jump_active = true
	velocity.y = sqrt(2.0 * JUMP_RISE_GRAVITY * jump_height)
	interaction_progress = 0.0
	_rpc_action.rpc("jump", 0)
	action_used.emit("jump")


func _advance_dodge(delta: float, direction: Vector3) -> void:
	var start := 1.0 - _dodge_time / _dodge_duration
	_dodge_time = maxf(_dodge_time - delta, 0.0)
	if _dodge_style == "shield_dash" and _dodge_time < 0.0005:  # resto de ponto flutuante: um quadro parado no fim
		_dodge_time = 0.0
	var end := 1.0 - _dodge_time / _dodge_duration
	var displacement := (_dodge_curve(end) - _dodge_curve(start)) * _dodge_distance
	var burst := _dodge_dir * (displacement / delta)
	velocity.x = burst.x
	velocity.z = burst.z
	# O lampejo só acende onde o herói chega: no meio do caminho o efeito ficaria para trás.
	if not _dodge_trail_sent and end >= (0.92 if _dodge_style == "blink" else 0.45):
		_dodge_trail_sent = true
		_rpc_dodge_pulse.rpc(_dodge_style, _dodge_dir)
	# Rolls land at 86% (sprite_hero_visual.ROLL_LAND): a small shake for the owner.
	if not _dodge_landed and end >= 0.86 and _dodge_style != "blink":
		_dodge_landed = true
		get_tree().call_group("game_camera", "shake", 0.16)
	# Rolling out keeps the momentum when a direction is still held.
	var carry := direction * move_speed if direction.length_squared() > 0.01 else _dodge_dir * move_speed * 0.55
	_walk = carry if _dodge_time <= 0.0 else Vector3.ZERO


## Algum botão com golpe de ataque está apertado.
func _attack_held() -> bool:
	return _attack_button() >= 0


## Moves the walking velocity toward `target`: quick start, quicker stop, and a
## run direction that bends toward the new input (keeping the speed) instead
## of braking through every turn. A full reversal brakes and restarts.
func _steer_walk(walk: Vector3, target: Vector3, delta: float, grounded: bool) -> Vector3:
	var mount_factor := float(Pets.motion(mount)["steer"]) if not mount.is_empty() else 1.0
	if flying and not mount.is_empty():
		mount_factor *= 0.90      # voo: curvas amplas e fluidas no ar
	var air := (1.0 if grounded else 0.66) * mount_factor   # montado: peso próprio do bicho
	if target.length_squared() < 0.0001:
		return walk.move_toward(Vector3.ZERO, deceleration * air * delta)
	var cur_speed := walk.length()
	if cur_speed > 0.4:
		var dir := walk / cur_speed
		var want := target.normalized()
		var ang := dir.signed_angle_to(want, Vector3.UP)
		if absf(ang) < deg_to_rad(150.0):
			var step := steer_rate * air * delta
			walk = dir.rotated(Vector3.UP, clampf(ang, -step, step)) * cur_speed
	var rate := deceleration if target.length_squared() < walk.length_squared() or walk.dot(target) < 0.0 else acceleration
	return walk.move_toward(target, rate * air * delta)


## After move_and_slide: when the hero walks almost head-on into the edge of a
## wall, prop or fence post and barely moves, ease it sideways around the
## corner instead of leaving it stuck against the edge.
func _corner_assist(wanted: Vector3, delta: float) -> void:
	var want_speed := wanted.length()
	if want_speed < 1.0 or get_slide_collision_count() == 0:
		return
	var moved := Vector3(get_real_velocity().x, 0.0, get_real_velocity().z)
	if moved.length() > want_speed * 0.55:
		return
	var dir := wanted / want_speed
	var blocked := false
	for i in get_slide_collision_count():
		var n := get_slide_collision(i).get_normal()
		if absf(n.y) < 0.7 and Vector3(n.x, 0.0, n.z).normalized().dot(dir) < -0.6:
			blocked = true
			break
	if not blocked:
		return
	var side := dir.cross(Vector3.UP).normalized()
	var probe := dir * maxf(want_speed * delta * 3.0, 0.12)
	for offset in CORNER_PROBES:
		for sign_side in [1.0, -1.0]:
			var shift: Vector3 = side * offset * sign_side
			var from := global_transform.translated(shift)
			if test_move(global_transform, shift) or test_move(from, probe):
				continue
			var nudge := minf(want_speed * delta * 0.85, offset)
			move_and_collide(side * sign_side * nudge)
			return


func _dodge_curve(t: float) -> float:
	if _dodge_style == "blink":
		return 0.20 * t + 0.80 * (1.0 - pow(1.0 - t, 3.0))
	# Sai rápido e termina perto da velocidade de corrida, sem tranco no fim.
	return t + 0.35 * t * (1.0 - t)


func _tick_timers(delta: float) -> void:
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	if dodge_charges < dodge_charges_max:
		dodge_recharge = maxf(0.0, dodge_recharge - delta)
		if dodge_recharge <= 0.0:
			dodge_charges += 1
			dodge_recharge = dodge_cooldown_max if dodge_charges < dodge_charges_max else 0.0
	dodge_cooldown = 0.0 if dodge_charges > 0 else dodge_recharge
	special_cooldown = maxf(0.0, special_cooldown - delta)
	technique_cooldown = maxf(0.0, technique_cooldown - delta)
	technique_window = maxf(0.0, technique_window - delta)
	for i in power_cooldowns.size():
		power_cooldowns[i] = maxf(0.0, power_cooldowns[i] - delta)
	_cast_lock = maxf(0.0, _cast_lock - delta)
	_power_asked = maxf(0.0, _power_asked - delta)
	_dodge_buffer = maxf(0.0, _dodge_buffer - delta)
	_special_buffer = maxf(0.0, _special_buffer - delta)
	_attack_buffer = maxf(0.0, _attack_buffer - delta)
	_combo_timer = maxf(0.0, _combo_timer - delta)
	_attack_lock = maxf(0.0, _attack_lock - delta)
	_aim_hold = maxf(0.0, _aim_hold - delta)
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	_coyote = maxf(0.0, _coyote - delta)
	_invulnerable = maxf(0.0, _invulnerable - delta)
	_root_left = maxf(0.0, _root_left - delta)
	_mire_left = maxf(0.0, _mire_left - delta)
	_guard = maxf(0.0, _guard - delta)
	_guard_click = maxf(0.0, _guard_click - delta)
	_exposed = maxf(0.0, _exposed - delta)
	reload_left = maxf(0.0, reload_left - delta)
	_reload_asked = maxf(0.0, _reload_asked - delta)
	if _parry_left > 0.0 and _parry_left <= delta and style == "dual" and not _countered:
		# errou o tempo: fica aberto por um instante
		_exposed = GameData.COUNTER_EXPOSED
		attack_cooldown = maxf(attack_cooldown, 0.35)
		_rpc_feedback.rpc("exposed", 0.0)
	_parry_left = maxf(0.0, _parry_left - delta)
	parry_cooldown = maxf(0.0, parry_cooldown - delta)
	form_left = maxf(0.0, form_left - delta)
	_dive = maxf(0.0, _dive - delta)
	_haste = maxf(0.0, _haste - delta)
	passive_wait = maxf(0.0, passive_wait - delta)
	_ward = maxf(0.0, _ward - delta)
	_swift_left = maxf(0.0, _swift_left - delta)
	if _swift_left <= 0.0:
		_swift = 0
	_mount_block = maxf(0.0, _mount_block - delta)
	_knock = _knock.move_toward(Vector3.ZERO, delta * 18.0)


func _face(direction: Vector3, delta: float, instant := false) -> void:
	var target_yaw := atan2(-direction.x, -direction.z)
	var turn_factor := float(Pets.motion(mount)["turn"]) if not mount.is_empty() else 1.0
	visual_root.rotation.y = target_yaw if instant else lerp_angle(visual_root.rotation.y, target_yaw, 1.0 - exp(-turn_speed * turn_factor * delta))


## The game's hidden aiming cursor is active: the hero aims at it.
func _topdown_aiming() -> bool:
	var rig := get_tree().get_first_node_in_group("game_camera")
	return rig != null and rig.has_method("is_topdown_aiming") and bool(rig.call("is_topdown_aiming"))


## Right stick on a gamepad: a flat offset from the hero to the aim point,
## ZERO in the dead zone. The stick follows the camera like the left one.
func _pad_aim_offset() -> Vector3:
	if not is_multiplayer_authority() or Input.get_connected_joypads().is_empty():
		return Vector3.ZERO
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if stick.length() < PAD_AIM_DEADZONE:
		return Vector3.ZERO
	var dir := _get_camera_relative_direction(stick.normalized())
	if dir == Vector3.ZERO:
		return Vector3.ZERO
	var push := clampf((stick.length() - PAD_AIM_DEADZONE) / (1.0 - PAD_AIM_DEADZONE), 0.0, 1.0)
	return dir.normalized() * lerpf(PAD_AIM_RANGE.x, PAD_AIM_RANGE.y, push)


## What lies under the mouse cursor: {"point", "normal", "enemy"} from a ray
## through the camera against the scenery (terrain, trees, rocks, structures)
## and the enemies; {} when the ray meets nothing (sky, outside the map).
## `screen` overrides the mouse position (tests).
func cursor_hit(screen := Vector2.INF) -> Dictionary:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not is_inside_tree():
		return {}
	var mouse := get_viewport().get_mouse_position() if not screen.is_finite() else screen
	var from := camera.project_ray_origin(mouse)
	var query := PhysicsRayQueryParameters3D.create(from, from + camera.project_ray_normal(mouse) * 400.0, AIM_RAY_MASK)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var enemy: Node3D = null
	if not hit.is_empty():
		var collider: Object = hit.get("collider")
		if collider is Node3D and (collider as Node).is_in_group("enemies"):
			enemy = collider as Node3D
	if enemy == null:
		# Sprite mobs are drawn wider and taller than their collision capsule:
		# the cursor over the drawing aims at the mob too.
		enemy = _enemy_drawn_under(camera, mouse)
		if enemy != null:
			return {"point": enemy.global_position + Vector3(0, 0.6 + float(enemy.get("radius")) * 0.6, 0), "normal": Vector3.UP, "enemy": enemy}
	if hit.is_empty():
		return {}
	return {"point": hit["position"], "normal": hit["normal"], "enemy": enemy}


## The living mob whose drawn body (the box the host hits) covers the screen
## point `mouse`, nearest to the camera; null when none does.
func _enemy_drawn_under(camera: Camera3D, mouse: Vector2) -> Node3D:
	var director := _get_director()
	if director == null or not director.has_method("hit_radius"):
		return null
	var best: Node3D = null
	var best_depth := INF
	var cam_right := camera.global_basis.x
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		if not (node is Node3D) or not node.call("is_alive"):
			continue
		var enemy := node as Node3D
		var feet := enemy.global_position
		if feet.distance_to(global_position) > 40.0:
			continue
		# Quase no plano da câmera a projeção explode e a caixa cobre a tela inteira:
		# um bicho atrás da câmera roubava a mira.
		if (feet - camera.global_position).dot(-camera.global_basis.z) < 4.0:
			continue
		var half := float(director.call("hit_radius", enemy))
		var top := feet + Vector3(0, float(director.call("hit_height", enemy)), 0)
		var a := camera.unproject_position(feet - cam_right * half)
		var b := camera.unproject_position(top + cam_right * half)
		var box := Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)), (b - a).abs()).grow(3.0)
		if not box.has_point(mouse):
			continue
		var depth := camera.global_position.distance_to(feet)
		if depth < best_depth:
			best_depth = depth
			best = enemy
	return best


## The world point the mouse aims at: an enemy's body, or chest height above
## the ground / ledge / slope under the cursor (so arrows fly over the ground
## toward it instead of diving into it). Falls back to the hero's ground plane.
func cursor_aim_point(screen := Vector2.INF) -> Vector3:
	var hit := cursor_hit(screen)
	if not hit.is_empty():
		var enemy: Node3D = hit["enemy"]
		if enemy != null:
			return enemy.global_position + Vector3(0, 0.6 + float(enemy.get("radius")) * 0.6, 0)
		var point: Vector3 = hit["point"]
		var normal: Vector3 = hit["normal"]
		# Ground-like surfaces get the shot height on top; walls and trunks are
		# aimed at where the cursor touches them.
		return point + Vector3(0, AIM_HEIGHT, 0) if normal.y > 0.5 else point
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return Vector3.INF
	var mouse := get_viewport().get_mouse_position() if not screen.is_finite() else screen
	var from := camera.project_ray_origin(mouse)
	var dir := camera.project_ray_normal(mouse)
	if absf(dir.y) < 0.001:
		return Vector3.INF
	var plane_y := global_position.y
	var on_plane := from + dir * ((plane_y - from.y) / dir.y)
	if (on_plane - from).dot(dir) < 0.0:
		return Vector3.INF
	return on_plane + Vector3(0, AIM_HEIGHT, 0)


## The world point attacks go to (sent to the host with every shot):
## locked target, then the gamepad stick, the mouse cursor, and finally where
## the hero walks or faces.
func aim_point() -> Vector3:
	var chest := global_position + Vector3(0, AIM_HEIGHT, 0)
	if is_instance_valid(locked_target) and locked_target.call("is_alive"):
		return locked_target.global_position + Vector3(0, 0.6 + float(locked_target.get("radius")) * 0.6, 0)
	var pad := _pad_aim_offset()
	if pad != Vector3.ZERO:
		var spot := global_position + pad
		return Vector3(spot.x, WorldTerrain.height_at(spot.x, spot.z) + AIM_HEIGHT, spot.z)
	if _topdown_aiming() or mouse_look or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		var at_cursor := cursor_aim_point()
		if at_cursor.is_finite():
			var flat := at_cursor - global_position
			flat.y = 0.0
			if flat.length() > 0.2:
				return at_cursor
	var input_vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var moving := _get_camera_relative_direction(input_vector)
	var ahead := moving.normalized() if moving.length_squared() > 0.01 else _facing()
	ahead.y = 0.0
	return chest + ahead.normalized() * 8.0


func _facing() -> Vector3:
	return -visual_root.global_basis.z.normalized()


## Flat direction from the hero to what the mouse cursor points at (terrain,
## ledge, enemy), or ZERO when the cursor sits on the hero.
func _cursor_direction(min_distance := MOUSE_LOOK_MIN) -> Vector3:
	var point := cursor_aim_point()
	if not point.is_finite():
		return Vector3.ZERO
	var flat := point - global_position
	flat.y = 0.0
	return flat.normalized() if flat.length() > min_distance else Vector3.ZERO


## Locked target takes priority (Tab-Target); in captured 3rd-person Action
## mode (Black Desert / Aion 2), aim follows the center camera reticle;
## in isometric mode mouse aims at cursor on the ground.
func _aim_direction() -> Vector3:
	return _flat_toward(aim_point())


## Flat direction from the hero to `point`, or the facing when it is on top of
## the hero (or not a point).
func _flat_toward(point: Vector3) -> Vector3:
	if point.is_finite():
		var flat := point - global_position
		flat.y = 0.0
		if flat.length_squared() > 0.01:
			return flat.normalized()
	var facing := _facing()
	facing.y = 0.0
	return facing.normalized() if facing.length_squared() > 0.0001 else Vector3.FORWARD


func cycle_target() -> Node3D:
	var candidates: Array[Node3D] = []
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		if not (enemy is Node3D) or not enemy.call("is_alive"):
			continue
		var e3 := enemy as Node3D
		if global_position.distance_to(e3.global_position) <= TARGET_RANGE:
			candidates.append(e3)
	if candidates.is_empty():
		clear_target()
		return null
	candidates.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return global_position.distance_squared_to(a.global_position) < global_position.distance_squared_to(b.global_position)
	)
	var idx := candidates.find(locked_target)
	locked_target = candidates[(idx + 1) % candidates.size()]
	_ensure_target_ring()
	return locked_target


## keep: sem inimigo sob o cursor, mantém o alvo travado (o clique ergueu o escudo).
func target_enemy_under_cursor(keep := false) -> Node3D:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return null
	var mouse := get_viewport().get_mouse_position()
	var from := camera.project_ray_origin(mouse)
	var dir := camera.project_ray_normal(mouse)
	if absf(dir.y) < 0.001:
		return null
	var ground_hit := from + dir * ((global_position.y - from.y) / dir.y)
	var under := cursor_hit()
	if not under.is_empty() and under["enemy"] != null and global_position.distance_to((under["enemy"] as Node3D).global_position) <= TARGET_RANGE:
		locked_target = under["enemy"]
		_ensure_target_ring()
		return locked_target
	if not under.is_empty():
		ground_hit = under["point"]
	var best: Node3D = null
	var best_dist := 2.4
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		if not (enemy is Node3D) or not enemy.call("is_alive"):
			continue
		var e3 := enemy as Node3D
		if global_position.distance_to(e3.global_position) > TARGET_RANGE:
			continue
		var d := Vector2(e3.global_position.x - ground_hit.x, e3.global_position.z - ground_hit.z).length()
		if d < best_dist:
			best_dist = d
			best = e3
	if best != null:
		locked_target = best
		_ensure_target_ring()
	elif not keep:
		clear_target()
	return best


func clear_target() -> void:
	locked_target = null
	_lock_held = false
	_ring_target_id = 0
	if is_instance_valid(_target_ring):
		_target_ring.visible = false


func _ensure_target_ring() -> void:
	if is_instance_valid(_target_ring):
		_target_ring.visible = true
		return
	var ring_root := Node3D.new()
	ring_root.name = "TargetLockRing"
	ring_root.top_level = true
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#f4c254")
	mat.emission_enabled = true
	mat.emission = Color("#f27938")
	mat.emission_energy_multiplier = 1.6
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var torus := TorusMesh.new()
	torus.inner_radius = 0.72
	torus.outer_radius = 0.84
	torus.rings = 24
	torus.ring_segments = 6
	var mi := MeshInstance3D.new()
	mi.mesh = torus
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_root.add_child(mi)
	_target_ring_material = mat
	for i in 4:
		var ang := float(i) * PI * 0.5
		var pip := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.14, 0.05, 0.24)
		pip.mesh = box
		pip.material_override = mat
		pip.position = Vector3(sin(ang) * 0.96, 0.02, cos(ang) * 0.96)
		pip.rotation.y = ang
		pip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring_root.add_child(pip)
	add_child(ring_root)
	_target_ring = ring_root


func _update_target_lock(delta: float) -> void:
	if not is_instance_valid(locked_target) or not locked_target.call("is_alive"):
		if _lock_held and not downed:
			_retarget_after_kill()
		else:
			clear_target()
		return
	if global_position.distance_to(locked_target.global_position) > TARGET_BREAK_RANGE:
		clear_target()
		return
	_lock_held = true
	_ensure_target_ring()
	if locked_target.get_instance_id() != _ring_target_id:
		_ring_target_id = locked_target.get_instance_id()
		_ring_snap = RING_SNAP_TIME
	_target_ring_time += delta
	_ring_snap = maxf(0.0, _ring_snap - delta)
	var snap := _ring_snap / RING_SNAP_TIME
	var radius := maxf(float(locked_target.get("radius")), 0.55) * 1.45
	var pulse := 1.0 + sin(_target_ring_time * 5.0) * 0.05
	var grow := radius * pulse * (1.0 + 0.75 * snap * snap)
	_target_ring.global_position = locked_target.global_position + Vector3(0, 0.13, 0)
	_target_ring.rotation.y += delta * (1.4 + 9.0 * snap)
	_target_ring.scale = Vector3(grow, 1.0, grow)
	_paint_target_ring()


## Dourado = travado; piscando = um golpe pesado quebra o ataque agora;
## vermelho = pouca vida (a mesma faixa dos talentos de execução).
func _paint_target_ring() -> void:
	var color := Color("#f4c254")
	var glow := Color("#f27938")
	var energy := 1.6
	var ratio := float(locked_target.get("health")) / maxf(float(locked_target.get("max_health")), 1.0)
	if ratio < Talents.EXECUTE_BELOW:
		color = Color("#ff3b30")
		glow = Color("#ff1f14")
		energy = 2.4
	if bool(locked_target.get("interruptible")) and fmod(_target_ring_time, 0.16) < 0.08:
		color = Color("#ffffff")
		glow = Color("#9be8ff")
		energy = 3.2
	_target_ring_material.albedo_color = color
	_target_ring_material.emission = glow
	_target_ring_material.emission_energy_multiplier = energy


func _retarget_after_kill() -> void:
	clear_target()
	var director := _get_director()
	var best: Node3D = null
	var best_dist := AUTO_RETARGET_RANGE
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		if not (enemy is Node3D) or not enemy.call("is_alive"):
			continue
		var e3 := enemy as Node3D
		var dist := global_position.distance_to(e3.global_position)
		if dist >= best_dist:
			continue
		# não trava através de parede, rocha ou árvore
		if director != null and not director.call("clear_line", global_position + Vector3(0, 1.0, 0), e3):
			continue
		best = e3
		best_dist = dist
	if best != null:
		locked_target = best
		_lock_held = true
		_ensure_target_ring()

# --- Combat ---------------------------------------------------------------------

func _try_attack(button := 0) -> void:
	if attack_cooldown > 0.0 or _dodge_time > 0.0 or interaction_progress > 0.0:
		return
	_attack_buffer = 0.0
	var basic := basic_of(button)
	if basic.is_empty():
		return
	if button != _combo_button:
		_combo_button = button
		_combo_step = 0
	if style == "guns":
		if reload_left > 0.0 or ammo <= 0:
			if reload_left <= 0.0:
				_press_reload()
			return
		ammo = maxi(ammo - int((basic["steps"][0] as Dictionary).get("ammo", 1)), 0)      # desconta já na tela; o servidor confirma
	var steps: Array = basic["steps"]
	if _combo_timer <= 0.0:
		_combo_step = 0
	_combo_step = mini(_combo_step, steps.size() - 1)
	var step: Dictionary = steps[_combo_step]
	var target := aim_point()
	var aim := _flat_toward(target)
	_face(aim, 0.0, true)
	_aim_hold = AIM_HOLD_TIME
	var tempo := attack_tempo()
	attack_cooldown = float(step["time"]) / tempo
	_attack_lock = attack_cooldown * 0.6
	_combo_timer = attack_cooldown + float(basic["combo_window"])
	var action := "attack"
	if basic["type"] == "projectile":
		action = "shoot" if class_id == "ranger" else "cast"
	elif step.has("push") or class_id != "guardian" and beast == null:
		pass      # o golpe tem o próprio impulso, ou é chicote: não avança
	else:
		# Action RPG step-in lunge on melee swings for crisp impact feel.
		_walk = aim * (move_speed * 0.65)
	if step.has("push"):
		_basic_push(step["push"], aim, tempo)
	_rpc_action.rpc(action, _combo_step, button)
	var contact := float(step.get("contact", 0.0)) / tempo
	if contact > 0.02:
		# o dano e o projétil saem no instante em que a animação encosta, não no clique
		var swing := _combo_step
		get_tree().create_timer(contact).timeout.connect(func() -> void:
			if is_inside_tree() and not downed:
				_server_attack.rpc_id(1, swing, global_position, aim, target, button))
	else:
		_server_attack.rpc_id(1, _combo_step, global_position, aim, target, button)
	action_used.emit("attack")
	_combo_step = (_combo_step + 1) % steps.size()


## Só o Guardião carrega escudo (o de madeira inicial ou o da vaga "shield").
func has_shield() -> bool:
	return class_id == "guardian" and style != "dual"


## Escudo apara com dois cliques; duas espadas, com um (Contra-corte).
func can_parry() -> bool:
	return class_id == "guardian" and not guard_action().is_empty()


## Primeiro clique já ergue o escudo; o segundo, rápido, apara. Atacar, rolar ou
## usar poder baixa a guarda, que volta sozinha se o botão seguir apertado.
func _update_guard() -> void:
	var key := guard_action()
	if key.is_empty():
		_set_blocking(false)
		return
	if style == "dual" and Input.is_action_just_pressed(key):
		_try_parry()
	elif style == "guns" and Input.is_action_just_pressed(key):
		_press_reload()
	if not has_shield():
		return
	if Input.is_action_just_pressed(key):
		if _guard_click > 0.0:
			_guard_click = 0.0
			_try_parry()
		else:
			_guard_click = parry_double_click
	_set_blocking(Input.is_action_pressed(key) and not _attack_held() and attack_cooldown <= 0.0 \
			and _attack_lock <= 0.0 and _cast_lock <= 0.0 and _dodge_time <= 0.0 \
			and _power_move_left <= 0.0 and interaction_progress <= 0.0)


func _try_parry() -> void:
	if parry_cooldown > 0.0 or _dodge_time > 0.0 or _cast_lock > 0.0 or _power_move_left > 0.0:
		return
	_countered = false
	_parry_left = GameData.COUNTER_WINDOW if style == "dual" else parry_window
	parry_cooldown = GameData.COUNTER_COOLDOWN if style == "dual" else parry_cooldown_time
	interaction_progress = 0.0
	_face(_aim_direction(), 0.0, true)
	_aim_hold = AIM_HOLD_TIME
	_rpc_parry.rpc()
	action_used.emit("parry")


func _set_blocking(on: bool) -> void:
	if blocking == on:
		return
	blocking = on
	_rpc_guard.rpc(on)


@rpc("authority", "call_local", "reliable")
func _rpc_guard(on: bool) -> void:
	avatar.guarding = on


@rpc("authority", "call_local", "reliable")
func _rpc_parry() -> void:
	if style == "dual":
		avatar.play_action("counter_guard", 0, GameData.COUNTER_WINDOW)
	else:
		avatar.parry(parry_window)
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("play_3d", "swing_light", global_position, 18.0, -4.0)


## Servidor: o dono aparou um golpe que este servidor acabou de mandar.
@rpc("any_peer", "call_local", "reliable")
func _server_parried(source: NodePath) -> void:
	if not multiplayer.is_server() or multiplayer.get_remote_sender_id() != get_multiplayer_authority() or not can_parry():
		return
	if Time.get_ticks_msec() - int(_hit_sources.get(source, -10000)) > 1500:
		return
	_hit_sources.erase(source)
	var enemy := get_node_or_null(source)
	if enemy != null and enemy.has_method("parried"):
		enemy.call("parried", self)
		if style == "dual":
			_get_director().call("counter_blow", self, enemy)


func _try_dodge(move_direction: Vector3) -> bool:
	if dodge_charges <= 0 or _dodge_time > 0.0 or _air_dash_used:
		return false
	var dodge: Dictionary = kit["dodge"]
	var dir := move_direction if move_direction.length_squared() > 0.01 else _facing()
	dir.y = 0.0
	_dodge_dir = dir.normalized()
	_dodge_duration = float(dodge["time"])
	_dodge_time = _dodge_duration
	_dodge_style = str(dodge["style"])
	_dodge_trail_sent = false
	_dodge_landed = false
	_dodge_distance = float(dodge["distance"]) * _dodge_distance_mult * (0.88 if not is_on_floor() else 1.0)
	_air_dash_used = not is_on_floor() or _jump_active
	_invulnerable = minf(_dodge_duration * 0.83, 0.225)
	_root_left = 0.0
	dodge_charges -= 1
	if dodge_recharge <= 0.0:
		dodge_recharge = dodge_cooldown_max
	dodge_cooldown = 0.0 if dodge_charges > 0 else dodge_recharge
	# Dodge-cancel: dodging immediately frees the player from attack recovery.
	_attack_lock = 0.0
	attack_cooldown = minf(attack_cooldown, 0.08)
	_face(_dodge_dir, 0.0, true)
	_combo_timer = 0.0
	interaction_progress = 0.0
	var action := "dodge_roll"
	if _dodge_style == "shield_dash":
		action = "dodge_dash"
	elif _dodge_style == "blink":
		action = "dodge_blink"
	if class_id in ["ranger", "arcanist"]:
		technique_window = 2.0
	_rpc_action.rpc(action, 0)
	get_tree().call_group("game_camera", "punch_zoom", 0.55)
	action_used.emit("dodge")
	return true


## Arrancada na água: gasta a mesma carga da esquiva.
func _try_swim_dash(move_direction: Vector3) -> void:
	_dodge_buffer = 0.0
	if dodge_charges <= 0 or _swim_dash > 0.0:
		return
	if mount.is_empty() and not DruidData.is_swimmer(form):
		if breath <= 0.0:      # sem fôlego não há arrancada
			return
		breath = maxf(0.001, breath - Swimming.DASH_COST)
	var dir := move_direction if move_direction.length_squared() > 0.01 else _facing()
	dir.y = 0.0
	_dodge_dir = dir.normalized()
	_swim_dash = SWIM_DASH_TIME
	dodge_charges -= 1
	if dodge_recharge <= 0.0:
		dodge_recharge = dodge_cooldown_max
	dodge_cooldown = 0.0 if dodge_charges > 0 else dodge_recharge
	_face(_dodge_dir, 0.0, true)
	_rpc_swim_dash.rpc()
	get_tree().call_group("game_camera", "punch_zoom", 0.4)
	action_used.emit("dodge")


## Espirros da arrancada, vistos por todos: um na saída e dois na esteira.
@rpc("authority", "call_local", "unreliable")
func _rpc_swim_dash() -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("play_3d", "swim_dash", global_position, 22.0)
	for wait: float in [0.0, 0.16, 0.34]:
		if wait > 0.0:
			await get_tree().create_timer(wait - (0.0 if wait < 0.2 else 0.16)).timeout
		if not is_inside_tree() or not swimming:
			return
		PixelFx.emit(get_parent(), Vector3(global_position.x, global_position.y + 0.88, global_position.z), "water")


func _try_special() -> bool:
	if special_cooldown > 0.0 or _dodge_time > 0.0:
		return false
	var director := _get_director()
	var mana_cost := float(kit.get("special", {}).get("mana", 0.0))
	if director != null:
		mana_cost = director.call("power_mana", peer_id(), kit.get("special", {}))
	if mana_cost > 0.0 and mana + 0.5 < mana_cost:
		var sm := get_node_or_null("/root/SoundManager")
		if sm != null:
			sm.call("play_ui", "ui_error")
		return false
	# Powers (Caçador) shorten the recharge; read when used so it is always current.
	var faster: float = director.call("talent_stat", peer_id(), "special_cd_pct") if director != null else 0.0
	special_cooldown_max = _base_special_cooldown * (1.0 - faster) * (float(director.call("stone_factor", peer_id(), "cooldown")) if director != null else 1.0)
	special_cooldown = special_cooldown_max
	var aim := _aim_direction()
	_face(aim, 0.0, true)
	_aim_hold = AIM_HOLD_TIME
	_attack_lock = 0.45
	_rpc_action.rpc("special", 0)
	_server_special.rpc_id(1, global_position, aim)
	action_used.emit("special")
	return true


func _try_power(index: int) -> void:
	if swimming and class_id != "druid":
		return
	var director := _get_director()
	if director == null or _dodge_time > 0.0 or _cast_lock > 0.0 \
			or _power_asked > 0.0 or power_cooldowns[index] > 0.0 or interaction_progress > 0.0:
		return
	var bar: Array = director.call("equipped_powers", peer_id(), class_id)
	if index < 0 or index >= bar.size():
		return
	var power_id := str(bar[index])
	if power_id.is_empty() or not bool(director.call("power_unlocked", peer_id(), class_id, power_id)):
		return
	for entry: Dictionary in GameData.class_powers(class_id, style):
		if str(entry["id"]) == power_id:
			var mana_cost := float(director.call("power_mana", peer_id(), entry))
			if mana_cost > 0.0 and mana + 0.5 < mana_cost:
				var sm := get_node_or_null("/root/SoundManager")
				if sm != null:
					sm.call("play_ui", "ui_error")
				return
			break
	var target := aim_point()
	var aim := _flat_toward(target)
	_face(aim, 0.0, true)
	_aim_hold = AIM_HOLD_TIME
	_power_asked = 0.3
	director.get_node("Powers").rpc_id(1, "request", index, aim, target)


@rpc("any_peer", "call_local", "reliable")
func _power_started(index: int, cooldown: float, travel := Vector3.ZERO) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority():
		return
	var director := _get_director()
	var bar: Array = director.call("equipped_powers", peer_id(), class_id) if director != null else []
	var power_id := str(bar[index]) if index >= 0 and index < bar.size() else ""
	var power: Dictionary = {}
	var pose := -1      # lugar do poder na lista do estilo (a barra pode estar em outra ordem)
	for entry: Dictionary in GameData.class_powers(class_id, style):
		pose += 1
		if str(entry["id"]) == power_id:
			power = entry
			break
	if power.is_empty():
		return
	power_cooldowns[index] = cooldown
	if power_id == "cyclone":
		attack_cooldown = float(power["cast"]) + float(power["beat"]) * avatar.rhythm_spent()
	if style == "guns":
		attack_cooldown = maxf(attack_cooldown, float(power["cast"]))
	_cast_lock = float(power.get("lock", float(power["cast"]) * 0.7))
	_attack_lock = float(power["cast"])
	if _cast_lock > 0.0:
		_walk = Vector3.ZERO
	if DruidData.is_form(style):
		attack_cooldown = maxf(attack_cooldown, float(power["cast"]))
	if power.has("move") and travel.length_squared() > 0.01:
		var move: Dictionary = power["move"]
		_power_move = travel
		_power_move_wait = float(move["at"])
		_power_move_time = float(move["time"])
		_power_move_left = _power_move_time
		# o salto e o recuo não podem ser interrompidos por um golpe recebido
		_invulnerable = maxf(_invulnerable, _power_move_wait + _power_move_time)
	_rpc_action.rpc("power", pose)
	action_used.emit("special")


func _try_technique() -> void:
	var director := _get_director()
	if director == null or technique_cooldown > 0.0 or _dodge_time > 0.05:
		return
	if not director.get_node("Survival").call("status", peer_id())["technique"]:
		return
	if class_id in ["ranger", "arcanist"] and technique_window <= 0.0:
		return
	var target := aim_point()
	var aim := _flat_toward(target)
	_face(aim, 0.0, true)
	_aim_hold = AIM_HOLD_TIME
	director.rpc_id(1, "request_technique", aim, target)


@rpc("any_peer", "call_local", "reliable")
func _technique_started(cooldown: float) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority():
		return
	technique_cooldown = cooldown
	technique_window = 0.0
	_attack_lock = 0.21
	_rpc_action.rpc("technique", 0)
	action_used.emit("technique")


@rpc("any_peer", "call_local", "reliable")
func _server_attack(step: int, origin: Vector3, aim: Vector3, target := Vector3.INF, button := 0) -> void:
	if not multiplayer.is_server() or multiplayer.get_remote_sender_id() != get_multiplayer_authority() or downed:
		return
	if not origin.is_finite() or not aim.is_finite():
		return
	# The shot starts where the host sees the hero, not anywhere the client says.
	if origin.distance_to(global_position) > 3.0:
		origin = global_position
	var director := _get_director()
	if director != null:
		director.call("resolve_attack", self, step, origin, aim, target, button)


@rpc("any_peer", "call_local", "reliable")
func _server_special(origin: Vector3, aim: Vector3) -> void:
	if not multiplayer.is_server() or multiplayer.get_remote_sender_id() != get_multiplayer_authority() or downed:
		return
	var director := _get_director()
	if director != null:
		director.call("resolve_special", self, origin, aim)


## Animation and small local FX for an action, played on every peer.
@rpc("authority", "call_local", "reliable")
func _rpc_action(action: String, step: int, button := 0) -> void:
	if unseen and not is_multiplayer_authority():
		return
	if beast != null:
		_beast_action(action, 2 if button == 1 else step)
		return
	if action in ["mount_gallop", "mount_land", "mount_takeoff"]:
		if _companion != null:
			_companion.call("on_mount_event", action, step)
		return
	if action == "jump" and not mount.is_empty():
		if _companion != null:
			_companion.call("on_mount_event", "mount_jump", step)
		return
	var blow: Dictionary = {}
	if action in ["attack", "shoot", "cast"]:
		var steps: Array = basic_of(button).get("steps", [])
		blow = steps[clampi(step, 0, steps.size() - 1)] if not steps.is_empty() else {}
	var duration := float(kit["dodge"]["time"]) if action.begins_with("dodge_") else -1.0
	if action == "jump" and avatar.modular_enabled and not avatar.pilot_enabled:
		duration = 0.17
	if action == "technique":
		var clip := "volley" if class_id == "ranger" else "special"
		# passo 1: o Arcanista, Druida, Necromante e as duas espadas usam a pose da técnica
		avatar.play_action(clip, 1 if class_id in ["arcanist", "druid", "necromancer"] or style == "dual" else 0, 0.32)
	elif blow.get("clip") is Array:      # golpe da fogueira: clipe, corte e contato próprios
		avatar.set_blow([blow["clip"][0], blow["clip"][1], blow["clip"][2], float(blow["contact"]) / float(blow["time"])])
		avatar.play_action(action, step, float(blow["time"]) / attack_tempo())
		if blow.get("fx") == "bash":      # o braço do escudo empurra à frente no contato
			avatar.parry(float(blow["contact"]) * 2.0)
	else:
		avatar.play_action(action, step, duration)
	if action == "shoot" and style == "guns" and not blow.is_empty():
		# clarão e estampido na ponta da arma, na hora em que o tiro sai
		get_tree().create_timer(float(blow["contact"])).timeout.connect(func() -> void:
			if is_inside_tree() and not downed:
				GunFx.flash(get_parent(), self, step % 2 == 1, _facing())
				if blow.has("count"):      # os dois canos
					GunFx.flash(get_parent(), self, true, _facing()))
	if multiplayer.is_server() and action.begins_with("dodge_"):
		var director := _get_director()
		if director != null:
			director.call("note_evade", self, action)
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		match action:
			"attack", "cast":
				sm.call("swing", self, action, blow, attack_tempo())
			"shoot" when style != "guns":
				sm.call("swing", self, action, blow, attack_tempo())
			"chop", "mine":      # a batida em si vem do que foi golpeado (SoundManager.harvest)
				sm.call("play_3d", "swing_light", global_position, 18.0, -6.0)
			"jump", "land":
				sm.call("play_3d", action, global_position, 16.0)
				if action == "land":
					sm.call("gear", self, "gearmove", -2.0)
			"dodge_roll", "dodge_dash":
				sm.call("gear", self, "gearmove")
				sm.call("play_3d", "dodge_roll" if action == "dodge_roll" else "dash", global_position, 20.0)
			"dodge_blink":
				sm.call("play_3d", "blink", global_position, 22.0)
	var parent := get_parent()
	match action:
		"jump", "land":
			PixelFx.emit(parent, global_position + Vector3(0, 0.08, 0), "jump_dust" if action == "jump" else "land_dust")
		"dodge_roll", "dodge_dash":
			PixelFx.emit(parent, global_position + Vector3(0, 0.15, 0), "dodge")
			# Each class leaves its own trail (design section 5).
			var trail := {"guardian": "shield_dash", "ranger": "ranger_roll", "druid": "leaf_roll"}.get(class_id, "dash_trail") as String
			PixelFx.emit(parent, global_position + Vector3(0, 0.25, 0), trail, -_facing())
			# A low ribbon of dust follows the body for the whole evade.
			if OrganicFx.enabled:
				var ribbon: Node = OrganicFx.trail(parent, self, "dash", Vector3(0, 0.06, 0))
				if ribbon != null:
					ribbon.set("max_time", maxf(duration, 0.2))
		"dodge_blink":
			# Na saída, só um sopro na altura do peito; a coroa no chão nasce na chegada.
			PixelFx.emit(parent, global_position + Vector3(0, 0.9, 0), {"fire": "fire_hit", "thunder": "thunder_hit"}.get(style, "spell_hit"))
			avatar.flash(BLINK_GLOW.get(style, Color(0.6, 0.88, 1.0)), 0.75)
		"build":
			PixelFx.emit(parent, global_position + _facing() * 0.6 + Vector3(0, 0.65, 0), "build", _facing())
		"special":
			if style == "guns":      # Tiros Marcados: efeito em gun_fx.gd
				pass
			elif style == "dual":      # Rompante: efeito em blade_fx.gd
				if is_multiplayer_authority():
					get_tree().call_group("game_camera", "shake", 0.45)
			elif class_id == "guardian":
				PixelFx.emit(parent, global_position + Vector3(0, 0.25, 0), "brado")
				if is_multiplayer_authority():
					get_tree().call_group("game_camera", "shake", 0.55)
			elif class_id == "arcanist":
				if style not in BLINK_FX:     # Combustão e Descarga têm efeito próprio
					PixelFx.emit(parent, global_position + Vector3(0, 0.25, 0), "frost_nova")
				if is_multiplayer_authority():
					get_tree().call_group("game_camera", "shake", 0.35)
			elif class_id == "druid":
				PixelFx.emit(parent, global_position + Vector3(0, 0.25, 0), "grove")
				PixelFx.emit(parent, global_position + Vector3(0, 0.1, 0), "roots")
			elif class_id == "necromancer":
				if is_multiplayer_authority():
					get_tree().call_group("game_camera", "shake", 0.35)
			else:
				PixelFx.emit(parent, global_position + _facing() * 0.5 + Vector3(0, 0.6, 0), "ranger_mark", _facing())


@rpc("authority", "call_local", "unreliable")
func _rpc_dodge_pulse(style: String, dir: Vector3) -> void:
	var parent := get_parent()
	if style == "blink":
		PixelFx.emit(parent, global_position, BLINK_FX.get(self.style, "blink"))
		avatar.flash(BLINK_GLOW.get(self.style, Color(0.55, 0.9, 1.0)), 0.55)
	else:
		PixelFx.emit(parent, global_position + Vector3(0, 0.18, 0), "dash_trail", -dir)


# --- Damage, healing and buffs ---------------------------------------------------------


func owner_connected() -> bool:
	# O nó ainda existe até o fim do quadro em que o jogador saiu.
	if is_queued_for_deletion() or not multiplayer.has_multiplayer_peer():
		return false
	return is_multiplayer_authority() or get_multiplayer_authority() in multiplayer.get_peers()


## Server: forwards an enemy hit to the owner, who decides about i-frames.
func deal_damage_from_server(amount: float, from: Vector3, poison := 0.0, source: Node3D = null) -> void:
	if not owner_connected():
		return
	var path := NodePath()
	var director := _get_director()
	if director != null:
		director.call("note_fight", peer_id())
	if source != null and can_parry():
		path = source.get_path()
		_hit_sources[path] = Time.get_ticks_msec()
	_receive_hit.rpc_id(get_multiplayer_authority(), amount, from, poison, path)


## Poder de mob que mexe no corpo: "root" prende, "slow" pesa o passo, "shove" empurra (amount em metros,
## negativo = puxa para `from`). `after_hit`: só vale se o golpe que veio junto entrou (nem esquiva, nem defesa).
func hinder_from_server(what: String, amount: float, seconds: float, from: Vector3, after_hit := true) -> void:
	if not owner_connected():
		return
	_receive_hinder.rpc_id(get_multiplayer_authority(), what, amount, seconds, from, after_hit)


var _root_left := 0.0       # preso: não anda, mas a esquiva solta
var _mire_left := 0.0
var _hit_landed_at := -1000
const MIRE_PACE := 0.6


@rpc("any_peer", "call_local", "reliable")
func _receive_hinder(what: String, amount: float, seconds: float, from: Vector3, after_hit: bool) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority() or downed or immortal or _invulnerable > 0.0:
		return
	if after_hit and Time.get_ticks_msec() - _hit_landed_at > 120:
		return
	match what:
		"root":
			_root_left = maxf(_root_left, seconds)
			Fx.floating_text(get_parent(), global_position + Vector3(0, 2.3, 0), "Preso! Esquive", Color("#e8ecf2"), 34)
		"slow":
			_mire_left = maxf(_mire_left, seconds)
		"shove":
			var way := (global_position - from) * Vector3(1, 0, 1)
			if way.length_squared() > 0.001:
				var far := minf(absf(amount), maxf(way.length() - 1.3, 0.0)) if amount < 0.0 else amount
				_knock = way.normalized() * signf(amount) * sqrt(36.0 * far)      # _knock freia a 18 m/s²


func poison_from_server(amount: float) -> void:
	if not owner_connected():
		return
	_receive_poison.rpc_id(get_multiplayer_authority(), amount)


## Server: este herói deu ou levou um golpe; a vida para de voltar sozinha.
func fight_from_server() -> void:
	if not owner_connected():
		return
	_receive_fight.rpc_id(get_multiplayer_authority())


@rpc("any_peer", "call_local", "reliable")
func _receive_fight() -> void:
	if multiplayer.get_remote_sender_id() == 1 and is_multiplayer_authority():
		_calm_time = 0.0


func heal_from_server(amount: float) -> void:
	if not owner_connected():
		return
	_receive_heal.rpc_id(get_multiplayer_authority(), amount)


func spend_mana_from_server(amount: float) -> bool:
	if amount <= 0.0:
		return true
	if not owner_connected() or mana + 0.5 < amount:
		return false
	var auth := get_multiplayer_authority()
	if auth != 1:
		mana = maxf(0.0, mana - amount)
	_receive_mana.rpc_id(auth, -amount)
	return true


func restore_mana_from_server(amount: float) -> void:
	if not owner_connected():
		return
	if amount <= 0.0:
		return
	var auth := get_multiplayer_authority()
	if auth != 1:
		mana = minf(max_mana, mana + amount)
	_receive_mana.rpc_id(auth, amount)


@rpc("any_peer", "call_local", "reliable")
func _receive_mana(delta_mana: float) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority() or downed:
		return
	mana = clampf(mana + delta_mana, 0.0, max_mana)


func buff_from_server(buff: String, seconds: float) -> void:
	if not owner_connected():
		return
	_receive_buff.rpc_id(get_multiplayer_authority(), buff, seconds)


var _blow_way := Vector3.ZERO      # para onde o último golpe levado empurra (só na máquina do dono)


@rpc("any_peer", "call_local", "reliable")
func _receive_hit(amount: float, from: Vector3, poison := 0.0, source := NodePath()) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority() or downed:
		return
	if immortal:
		return
	dance = ""
	_blow_way = (global_position - from) * Vector3(1, 0, 1)
	_blow_way = _blow_way.normalized() if _blow_way.length_squared() > 0.001 else Vector3.ZERO
	if _invulnerable > 0.0:
		_rpc_feedback.rpc("dodged", 0.0)
		return
	if _parry_left > 0.0:
		# Nada passa, o inimigo fica aberto e a próxima aparada já está pronta.
		parry_cooldown = 0.0
		_countered = true
		_rpc_feedback.rpc("parried", 0.0)
		if not source.is_empty():
			_server_parried.rpc_id(1, source)
		return
	# Só golpe de inimigo (tem "source"): armadilha de masmorra sempre machuca.
	if not source.is_empty() and has_shield() and _auto_blocks():
		_rpc_feedback.rpc("auto_blocked", 0.0)
		return
	_hit_landed_at = Time.get_ticks_msec() if not blocking else -1000
	if blocking:
		var director := _get_director()
		amount *= 1.0 - (float(director.call("shield_block", peer_id())) if director != null else float(GameData.SHIELD_BLOCK[0]))
		_rpc_feedback.rpc("blocked", 0.0)
	if _guard > 0.0:
		amount *= 0.5
		_rpc_feedback.rpc("blocked", 0.0)
	if _exposed > 0.0:
		amount *= GameData.COUNTER_EXPOSED_TAKEN
	amount *= _damage_taken_mult
	health = maxf(0.0, health - amount)
	_mount_block = Pets.HIT_BLOCK
	dismount()
	var away := global_position - from
	away.y = 0.0
	if away.length_squared() > 0.001:
		_knock = away.normalized() * (2.0 if blocking else 6.0)
	_rpc_feedback.rpc("shielded" if blocking else "hurt", amount)
	if health <= 0.0:
		_go_down()
	elif poison > 0.0:
		var director := _get_director()
		if director != null:
			director.rpc_id(1, "report_poison", poison)


## Sorteio da defesa automática do escudo (GameData.AUTO_BLOCK).
func _auto_blocks() -> bool:
	var director := _get_director()
	return director != null and randf() < float(director.call("auto_block_chance", peer_id())) \
			+ (GameData.Basics.WARD_CHANCE if _ward > 0.0 else 0.0)


## Venom ticks hurt but never down: they stop at 1 health.
@rpc("any_peer", "call_local", "reliable")
func _receive_poison(amount: float) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority() or downed:
		return
	if immortal:
		return
	amount = minf(maxf(health - 1.0, 0.0), amount)
	health -= amount
	_calm_time = 0.0
	if amount > 0.0:
		_rpc_feedback.rpc("poison", amount)


## Areia no rosto: tira um tico de vida e nunca derruba.
func sand_from_server(amount: float) -> void:
	if not owner_connected():
		return
	_receive_sand.rpc_id(get_multiplayer_authority(), amount)


@rpc("any_peer", "call_local", "reliable")
func _receive_sand(amount: float) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority() or downed or immortal:
		return
	amount = minf(maxf(health - 1.0, 0.0), amount)
	health -= amount
	_calm_time = 0.0
	if amount > 0.0:
		Fx.floating_text(get_parent(), global_position + Vector3(0, 2.0, 0), "-%d areia" % maxi(1, roundi(amount)), Color("#f0c27a"), 24)


@rpc("any_peer", "call_local", "reliable")
func _receive_heal(amount: float) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority() or downed:
		return
	var before := health
	health = minf(max_health, health + amount)
	if health - before >= 1.0:
		_rpc_feedback.rpc("heal", health - before)


@rpc("any_peer", "call_local", "reliable")
func _receive_buff(buff: String, seconds: float) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority():
		return
	if buff == "guard":
		_guard = maxf(_guard, seconds)
	elif buff == "ward":
		_ward = maxf(_ward, seconds)
	elif buff == "evade":      # Passo do Caçador: devolve uma esquiva
		if dodge_charges < dodge_charges_max:
			dodge_charges += 1
			if dodge_charges == dodge_charges_max:
				dodge_recharge = 0.0
			dodge_cooldown = 0.0
	elif buff.begins_with("haste"):      # "haste25" = corre 25% mais
		var pct := float(buff.trim_prefix("haste")) / 100.0
		if _haste > 0.0 and _haste_pct > pct:
			return      # já corre mais do que isso
		_haste = maxf(_haste if is_equal_approx(_haste_pct, pct) else 0.0, seconds)
		_haste_pct = pct


@rpc("authority", "call_local", "unreliable")
func _rpc_feedback(kind: String, amount: float) -> void:
	if unseen and not is_multiplayer_authority():
		return
	var at := global_position + Vector3(0, 2.0, 0)
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		match kind:
			"blocked", "auto_blocked":
				sm.call("play_3d", "block", global_position, 22.0)
				sm.call("gear", self, "gearmove", -2.0)
			"parried":
				sm.call("play_3d", "parry", global_position, 28.0)
			"hurt":
				sm.call("play_3d", "hurt", global_position, 22.0)
				sm.call("gear", self, "gearmove", -3.0)
				if Time.get_ticks_msec() > _voice_at:      # geme, mas não a cada golpe
					_voice_at = Time.get_ticks_msec() + 900
					sm.call("voice", self, "hurt")
			"drown":
				sm.call("play_3d", "swim_tread", global_position, 20.0)
			"down":
				sm.call("play_3d", "downed", global_position, 30.0)
			"revived":
				sm.call("play_3d", "revive", global_position, 26.0)
			"heal":
				sm.call("play_3d", "heal", global_position, 20.0, -2.0)
			"dodged":
				sm.call("play_3d", "swing_light", global_position, 18.0)
	if kind == "hurt" and multiplayer.is_server() and style == "dual":
		_get_director().call("add_rhythm", self, -GameData.RHYTHM_LOSS)
	if multiplayer.is_server() and _get_director() != null:
		_get_director().get("passives").call("felt", self, kind)
	match kind:
		"exposed":
			Fx.floating_text(get_parent(), at, "Exposto!", Color("#cfd6dd"), 30)
		"blocked":
			PixelFx.emit(get_parent(), global_position + _facing() * 0.45 + Vector3(0, 1.0, 0), "block", _facing())
			avatar.hit_stop(0.06)
			avatar.play_action("block", 0, 0.3)
		"auto_blocked":
			# Só o braço do escudo sobe: o ataque em andamento não é interrompido.
			avatar.parry(0.35)
			PixelFx.emit(get_parent(), global_position + _facing() * 0.45 + Vector3(0, 1.0, 0), "block", _facing())
			avatar.flash(Color(0.62, 0.82, 1.0), 0.6)
			if is_multiplayer_authority():
				ImpactFeel.guarded(get_tree(), _blow_way, 0.7)
			Fx.floating_text(get_parent(), at, "Defendeu!", Color("#9fd0ff"), 38)
		"shielded":
			if is_multiplayer_authority():
				avatar.recoil(_blow_way, 0.35)
				ImpactFeel.guarded(get_tree(), _blow_way, 1.0)
			Fx.floating_text(get_parent(), at, "-%d" % int(round(amount)), Color("#cfe2f2"), 34)
		"parried":
			PixelFx.emit(get_parent(), global_position + _facing() * 0.6 + Vector3(0, 1.1, 0), "block", _facing())
			PixelFx.emit(get_parent(), global_position + _facing() * 0.6 + Vector3(0, 1.1, 0), "impact_big", _facing())
			Fx.ring(get_parent(), global_position, 1.6, Color(1.0, 0.84, 0.4, 0.9))
			avatar.flash(Color(1.0, 0.86, 0.45), 0.8)
			avatar.hit_stop(0.09)
			if is_multiplayer_authority():
				ImpactFeel.guarded(get_tree(), _blow_way, 1.4)
			Fx.floating_text(get_parent(), at, "Contra-corte!" if style == "dual" else "Aparou!", Color("#ffd766"), 44)
			if style == "dual":
				avatar.play_action("counter", 0, 0.36)
		"hurt":
			var heft := ImpactFeel.weight(amount, max_health)
			avatar.flash()
			if beast != null:
				beast.call("flash", Color(1.0, 0.42, 0.36), 0.8)
			if OrganicFx.enabled:
				# The weight of the blow: a heavier hit freezes the body longer.
				avatar.hit_stop(lerpf(0.06, 0.14, heft))
			avatar.play_action("hit")
			PixelFx.emit(get_parent(), global_position + Vector3(0, 0.95, 0), "hurt")
			if is_multiplayer_authority():
				avatar.recoil(_blow_way, lerpf(0.55, 1.0, heft))
				ImpactFeel.taken(get_tree(), _blow_way, heft)
			if heft > 0.6 and sm != null:
				sm.call("play_3d", "hit_big", global_position, 24.0, -3.0)
			Fx.floating_text(get_parent(), at, "-%d" % int(round(amount)), Fx.COLORS["hurt"], int(lerpf(42.0, 58.0, heft)), lerpf(1.4, 1.9, heft))
		"heal":
			avatar.flash(Color(0.4, 1.0, 0.45), 0.7)
			if beast != null:
				beast.call("flash", Color(0.6, 1.0, 0.7), 0.4)
			PixelFx.emit(get_parent(), global_position + Vector3(0, 0.4, 0), "grove")
			Fx.floating_text(get_parent(), at, "+%d" % int(round(amount)), Fx.COLORS["heal"], 36)
		"poison":
			avatar.flash(Color(0.55, 1.0, 0.3), 0.5)
			Fx.floating_text(get_parent(), at, "-%d" % int(round(amount)), Color("#9be05a"), 30)
		"drown":
			avatar.flash(Color(0.45, 0.75, 1.0), 0.6)
			PixelFx.emit(get_parent(), global_position + Vector3(0, 0.88, 0), "water")
			Fx.floating_text(get_parent(), at, "-%d" % int(round(amount)), Color("#8fd0ff"), 32)
		"dodged":
			PixelFx.emit(get_parent(), global_position + Vector3(0, 0.9, 0), "perfect_dodge")
			avatar.flash(Color(0.55, 0.95, 1.0), 0.75)
			avatar.hit_stop(0.04)
			Fx.floating_text(get_parent(), at, "Esquiva!", Color(0.7, 0.95, 1.0), 36)
		"down":
			Fx.floating_text(get_parent(), at, "Caído! / Down!", Fx.COLORS["hurt"], 40)
		"revived":
			Fx.ring(get_parent(), global_position, 1.8, Color(0.6, 1.0, 0.6, 0.9))


## Pescaria vista por todos: vara, linha, boia e peixe (fishing_rig.gd).
@rpc("authority", "call_local", "reliable")
func _rpc_fish(mode: String, at: Vector3) -> void:
	avatar.fish(mode, at)
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and mode in ["cast", "bite", "land"]:
		sm.call("play_3d", "fish_" + mode, global_position if mode == "cast" else at, 22.0)


func sounds_feminine() -> bool:
	return preload("res://scripts/player/hero_appearance.gd").is_feminine(avatar.profile.get("appearance", {}))


func fish(mode: String, at: Vector3) -> void:
	var way := (at - global_position) * Vector3(1, 0, 1)
	if way.length() > 0.1:
		_face(way.normalized(), 0.0, true)
	_rpc_fish.rpc(mode, at)


# --- Danças e emojis (emote_menu.gd) ----------------------------------------------------

func can_dance() -> bool:
	return not downed and not swimming and not airborne and not flying and mount.is_empty() and form.is_empty()


## Começa a dança de frente para a câmera; a mesma de novo para.
func start_dance(clip: String) -> void:
	if not can_dance():
		return
	if dance == clip:
		dance = ""
		return
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var way := (camera.global_position - global_position) * Vector3(1, 0, 1)
		if way.length() > 0.1:
			_face(way.normalized(), 0.0, true)
	dance = clip


func send_emoji(id: String) -> void:
	if unseen:
		return
	var now := Time.get_ticks_msec()
	if Emotes.is_emoji(id) and now - _emoji_at >= Emotes.PAUSE_MS:
		_emoji_at = now
		_rpc_emoji.rpc(id)


@rpc("authority", "call_local", "reliable")
func _rpc_emoji(id: String) -> void:
	if DisplayServer.get_name() == "headless" or not Emotes.is_emoji(id):
		return
	Emotes.pop(self, id)
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("play_3d", "ui_equip", global_position, 18.0, -8.0)


## G: chama a montaria. O bicho precisa de espaço em volta; o problema aparece sobre o herói.
func _try_mount() -> void:
	var director := _get_director()
	if director == null or not (is_on_floor() or swimming) or _dodge_time > 0.0 or _cast_lock > 0.0 or interaction_progress > 0.0 \
			or not _hops.is_empty() or _power_move_left > 0.0:
		return
	var pets: Node = director.get("pets")
	var problem := str(pets.call("mount_problem", self))
	if problem.is_empty() and _mount_block > 0.0:
		problem = "Você acabou de apanhar / You were just hit"
	if problem.is_empty() and swimming and Pets.can(str(pets.call("active", peer_id())), "swim") <= 0.0:
		problem = "Esse bicho não nada / This creature can't swim"
	if problem.is_empty() and not _room_to_mount():
		problem = "Sem espaço aqui / No room here"
	if not problem.is_empty():
		Fx.floating_text(get_parent(), global_position + Vector3(0, 2.2, 0), problem.get_slice(" / ", 0), Fx.COLORS["hurt"], 30)
		return
	_set_blocking(false)
	_attack_buffer = 0.0
	_gallop = 0.0
	mount_gallop = 0.0
	_set_body_radius(MOUNT_RADIUS)
	mount = str(pets.call("active", peer_id()))
	action_used.emit("mount")


func dismount() -> void:
	if mount.is_empty():
		return
	_gallop = 0.0
	mount_gallop = 0.0
	flying = false
	_fly_leave = false
	mount = ""
	_set_body_radius(_foot_radius)


## Montado: galope no Shift; golpe, poder, escudo ou interação longa fazem descer na hora.
func _tick_mount(delta: float, can_act: bool) -> void:
	_gallop = maxf(0.0, _gallop - delta)
	mount_gallop = clampf((Pets.gallop_multiplier(_gallop) - 1.0) / maxf(Pets.GALLOP_BOOST - 1.0, 0.01), 0.0, 1.3)
	var director := _get_director()
	if downed or (director != null and bool((director.get("pets") as Node).call("indoors", self))):
		dismount()
		return
	if not can_act:
		return
	var fights := _attack_held() or _attack_buffer > 0.0 or _special_buffer > 0.0 or interaction_progress > 0.0
	for action: String in ["guard", "special", "technique", "campfire", "power_1", "power_2", "power_3", "power_4", "power_5"]:
		fights = fights or Input.is_action_just_pressed(action)
	if flying:      # no ar não se luta: um clique sem querer não derruba ninguém
		fights = false
	if fights:
		dismount()
	elif (_dodge_buffer > 0.0 or Input.is_action_just_pressed("dodge")) and _gallop <= 0.0 and dodge_charges > 0:
		_dodge_buffer = 0.0
		_gallop = Pets.GALLOP_TIME
		mount_gallop = 1.25
		dodge_charges -= 1
		if dodge_recharge <= 0.0:
			dodge_recharge = dodge_cooldown_max
		_rpc_action.rpc("mount_gallop", 0)
		var weight := float(Pets.motion(mount)["weight"])
		get_tree().call_group("game_camera", "punch_zoom", 0.34)
		get_tree().call_group("game_camera", "shake", clampf(0.075 * weight, 0.06, 0.16))


## Modo Criador: liga ou desliga o voo livre. false = aqui não dá para pousar.
func set_creator_fly(on: bool, force := false) -> bool:
	if on == creator_fly:
		return true
	if not on and unseen and not force:      # no chão ele voltaria a lutar e os outros notariam
		return false
	if on:
		dismount()
		dance = ""
		_hops.clear()
		_dodge_time = 0.0
		_power_move_left = 0.0
		_knock = Vector3.ZERO
		_walk = Vector3.ZERO
		swimming = false
		_set_blocking(false)
	elif not force:
		var caves := CreatorCaves.is_underground(global_position)
		if not caves and not GameData.in_world(Vector2(global_position.x, global_position.z), 1.0):
			return false
		var body := $CollisionShape3D as CollisionShape3D
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = body.shape
		query.transform = body.global_transform.translated(Vector3(0, 0.15, 0))
		query.collision_mask = 1
		for hit: Dictionary in get_world_3d().direct_space_state.intersect_shape(query, 8):
			if not WorldTerrain.is_relief(hit["collider"]):
				return false
	creator_fly = on
	flying = on or DruidData.is_flyer(form)
	_jump_active = false
	velocity = Vector3.ZERO
	return true


## Some para os outros. Fora do grupo "players", inimigos, mapas, listas e efeitos não o contam;
## o dono do corpo para de mandar a posição a quem não é o servidor.
func set_unseen(on: bool) -> void:
	unseen = on
	watching = 0
	if is_multiplayer_authority():
		var sync := $MultiplayerSynchronizer as MultiplayerSynchronizer
		sync.set_visibility_for(1, true)
		sync.public_visibility = not on
		visible = true
		if on:
			set_creator_fly(true)
		return
	collision_layer = 0 if on else 2
	if on:
		remove_from_group("players")
	else:
		add_to_group("players")
	if not multiplayer.is_server():
		visible = not on
		process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT


## Acompanha alguém de cima. Andar ou subir solta. Devolve false quando não há quem seguir.
func _tick_watch(delta: float) -> bool:
	if watching == 0:
		return false
	var other := get_parent().get_node_or_null(str(watching)) as Node3D
	var moved := not _is_ui_text_focused() and (Input.get_vector("move_left", "move_right", "move_forward", "move_back") != Vector2.ZERO or Input.is_action_pressed("jump"))
	if other == null or not unseen or moved:
		watching = 0
		visible = true
		return false
	visible = false      # a câmera segue este corpo: na frente do outro ele atrapalharia
	velocity = Vector3.ZERO
	var goal := other.global_position
	if goal.distance_to(global_position) > 25.0:      # viagem, caverna: vai junto na hora
		global_position = goal
		reset_physics_interpolation()
	else:
		global_position = global_position.lerp(goal, 1.0 - exp(-12.0 * delta))
	return true


## Espaço sobe, Ctrl desce, Shift corre. Sem parede, sem gravidade.
func _tick_creator(delta: float) -> void:
	var way := Vector3.ZERO
	var follows := _tick_watch(delta)
	if not follows and not _is_ui_text_focused():
		way = _get_move_direction(Input.get_vector("move_left", "move_right", "move_forward", "move_back"))
		way.y = Input.get_axis("walk", "jump")
	var rush := CREATOR_RUSH if Input.is_action_pressed("dodge") and not _is_ui_text_focused() else 1.0
	velocity = velocity.lerp(way * CREATOR_SPEED * rush, 1.0 - exp(-10.0 * delta))
	var flat := Vector3(way.x, 0, way.z)
	if flat.length_squared() > 0.01:
		_face(flat, delta)
	global_position += velocity * delta
	if not follows and not CreatorCaves.is_underground(global_position):
		global_position.y = clampf(global_position.y, WorldTerrain.height_at(global_position.x, global_position.z) + 0.05, 90.0)
	flying = true
	airborne = true
	camera_ground_height = global_position.y
	health = max_health
	mana = max_mana
	_jump_buffer = 0.0
	_dodge_buffer = 0.0
	_special_buffer = 0.0
	_attack_buffer = 0.0
	if unseen:
		return      # sem mexer em baús e portas enquanto ninguém o vê
	_update_interaction(delta, false)


## Aeralon: Espaço decola e sobe, Ctrl desce até pousar, G pousa e desmonta.
func _tick_flight(delta: float, grounded: bool) -> void:
	if not flying:
		if _fly_leave or not grounded or not Input.is_action_just_pressed("jump"):
			return
		flying = true
		_fly_height = FLY_START
		velocity.y = 4.0
		floor_snap_length = 0.0
		_rpc_action.rpc("mount_takeoff", 0)
		action_used.emit("jump")
		return
	var down := _fly_leave or Input.is_action_pressed("walk")
	if down:
		_fly_height -= FLY_CLIMB * delta
		if not is_nan(WorldTerrain.water_surface_at(global_position)) and not _fly_leave:
			_fly_height = maxf(_fly_height, 1.2)      # rente à água, sem mergulhar
	elif Input.is_action_pressed("jump") or (is_on_wall() and _walk.length() > 1.0):      # sobe sozinho diante de um muro
		_fly_height += FLY_CLIMB * delta
	# segurar a tecla não acumula altura que o corpo ainda não alcançou
	var now := global_position.y - _flight_ground(global_position)
	_fly_height = clampf(_fly_height, maxf(now - 2.5, -1.0), minf(now + 3.5, FLY_TOP))
	if grounded and down:
		flying = false
		velocity.y = 0.0
		if _fly_leave:
			dismount()


# --- Formas do Druida ----------------------------------------------------------------

## Do anfitrião para todos: entra na forma ou volta a humano. `resting` é o poder que
## começa a recarregar por `rest` segundos.
@rpc("any_peer", "call_local", "reliable")
func _rpc_form(new_form: String, seconds: float, resting: String, rest: float) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	form = new_form
	form_left = seconds
	var director := _get_director()
	if not is_multiplayer_authority() or director == null:
		return
	_set_style(new_form if not new_form.is_empty() else str(director.call("human_style_of", peer_id())), str(director.call("equipped_item", peer_id(), "weapon")), director.call("basics_of", peer_id()))
	var slot: int = (director.call("equipped_powers", peer_id(), class_id) as Array).find(resting)
	if slot >= 0:
		power_cooldowns[slot] = rest


## Troca o corpo: some o herói e entra o bicho, ou o contrário.
func _wear_form() -> void:
	if beast != null:
		beast.queue_free()
		beast = null
	var bar := get_node_or_null("HealthBar") as Node3D
	if _label_home == Vector2.ZERO:
		_label_home = Vector2(name_label.position.y, bar.position.y if bar != null else 0.0)
	var drop := 0.0
	if not form.is_empty():
		beast = preload("res://scripts/player/druid_form_visual.gd").new()
		beast.name = "Beast"
		beast.call("setup", form, self)
		visual_root.add_child(beast)
		drop = _label_home.y - float(DruidData.FORM[form]["label"])
	avatar.visible = beast == null
	name_label.position.y = _label_home.x - drop
	if bar != null:
		bar.position.y = _label_home.y - drop
	if not is_multiplayer_authority():
		return
	_combo_step = 0
	_attack_lock = 0.0
	_powers_timer = 0.0
	_dive = 0.0
	if not form.is_empty():
		dismount()
		interaction_progress = 0.0
	flying = DruidData.is_flyer(form)
	if flying:
		_dodge_time = 0.0
		_jump_active = false
		_fly_height = DruidData.EAGLE_START
		velocity.y = 3.0
		floor_snap_length = 0.0


## Águia: sempre no ar. Espaço sobe, Ctrl desce até rente ao chão.
func _tick_eagle(delta: float) -> void:
	flying = true
	_jump_active = false
	_air_dash_used = false
	_jump_buffer = 0.0
	if Input.is_action_pressed("walk"):
		_fly_height -= FLY_CLIMB * delta
	elif Input.is_action_pressed("jump"):
		_fly_height += FLY_CLIMB * delta
	_fly_height = clampf(_fly_height, DruidData.EAGLE_LOW, DruidData.EAGLE_TOP)


## Bote, mergulho e salto: o anfitrião diz até onde.
@rpc("any_peer", "call_local", "reliable")
func _form_move(travel: Vector3, wait: float, seconds: float) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority() or downed:
		return
	_power_move = travel
	_power_move_wait = wait
	_power_move_time = maxf(seconds, 0.05)
	_power_move_left = _power_move_time
	_cast_lock = wait + seconds
	_attack_lock = wait + seconds + 0.1
	attack_cooldown = maxf(attack_cooldown, wait + seconds + 0.12)
	_invulnerable = maxf(_invulnerable, wait + seconds)
	if DruidData.is_flyer(form):
		_dive = wait + seconds + 0.12
	elif not swimming and is_on_floor():
		velocity.y = 9.8 * 0.5 * seconds      # um arco baixo, sem depender do pulo


## As mesmas ações do herói, no corpo do bicho.
func _beast_action(action: String, step: int) -> void:
	beast.call("action", action, step)
	if multiplayer.is_server() and action.begins_with("dodge_"):
		var director := _get_director()
		if director != null:
			director.call("note_evade", self, action)
	var sm := get_node_or_null("/root/SoundManager")
	var sound: Array = []
	match action:
		"attack":
			sound = ["swing_claw", 0.0]
			if step == 2 and sm != null:
				sm.call("voice", self, "effort")
		"cast":
			sound = ["gale" if DruidData.is_flyer(form) else "cast_spirit", -2.0]
		"dodge_roll", "dodge_dash":
			sound = ["dash", 0.0]
			OrganicFx.trail(get_parent(), self, "spirit_water" if DruidData.is_swimmer(form) else "spirit", Vector3(0, 0.6, 0))
			if is_on_floor():
				PixelFx.emit(get_parent(), global_position + Vector3(0, 0.15, 0), "dodge")
		"jump", "land":
			sound = [action, 0.0]
			PixelFx.emit(get_parent(), global_position + Vector3(0, 0.08, 0), "jump_dust" if action == "jump" else "land_dust")
	if sm != null and not sound.is_empty():
		sm.call("play_3d", sound[0], global_position, 20.0, sound[1])


## Borda do voo: cada mapa tem a sua. As Terras Nevadas ficam muito ao norte do limite do Ermo.
func _hold_flight_inside() -> void:
	if WorldTerrain.Desert.holds(global_position.x):
		var bounds := WorldTerrain.Desert.PLAY - Vector2.ONE*(MOUNT_RADIUS + .15)
		var center := WorldTerrain.Desert.CENTER
		global_position.x = clampf(global_position.x, center.x-bounds.x,center.x+bounds.x)
		global_position.z = clampf(global_position.z, center.y-bounds.y,center.y+bounds.y)
		return
	var snow := WorldTerrain.SnowMap
	if snow.holds(global_position.z):
		var reach: Vector2 = snow.PLAY - Vector2.ONE * (MOUNT_RADIUS + 0.15)      # antes da parede invisível
		global_position.x = clampf(global_position.x, snow.CENTER.x - reach.x, snow.CENTER.x + reach.x)
		global_position.z = clampf(global_position.z, snow.CENTER.y - reach.y, snow.CENTER.y + reach.y)
		return
	global_position.x = clampf(global_position.x, FLY_WEST, FLY_EAST)
	global_position.z = maxf(global_position.z, FLY_NORTH)


## Chão embaixo de quem voa: o terreno ou a superfície da água.
func _flight_ground(at: Vector3) -> float:
	var ground := WorldTerrain.height_at(at.x, at.z)
	var surface := WorldTerrain.water_surface_at(at)
	return ground if is_nan(surface) else maxf(ground, surface)


func _swim_pace() -> float:
	if DruidData.is_swimmer(form):
		return float(DruidData.FORM[form]["swim"])
	if not mount.is_empty():
		return Pets.can(mount, "swim")
	return SWIM_SPEED * Swimming.pace_for(swim_level) * (Swimming.TIRED_PACE if breath <= 0.0 else 1.0)


## Nadando ou voando alto: os inimigos do chão não alcançam.
func out_of_reach() -> bool:
	return swimming or (flying and global_position.y - _flight_ground(global_position) > 2.2)


func _set_body_radius(radius: float) -> void:
	var body := $CollisionShape3D as CollisionShape3D
	if _foot_radius <= 0.0:
		body.shape = body.shape.duplicate()      # a forma da cena é a mesma para todos os heróis
		_foot_radius = (body.shape as CapsuleShape3D).radius
	(body.shape as CapsuleShape3D).radius = radius


func _room_to_mount() -> bool:
	var ball := SphereShape3D.new()
	ball.radius = MOUNT_RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * (MOUNT_RADIUS + 0.35))
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _go_down() -> void:
	dismount()
	downed = true
	_dodge_time = 0.0
	_power_move_left = 0.0
	_jump_active = false
	down_timer = DOWN_TIME
	interaction_progress = 0.0
	_rpc_feedback.rpc("down", 0.0)


## Hammer swing seen by everyone when this player crafts something.
func play_build_swing() -> void:
	_rpc_action.rpc("build", 0)


## B: acende uma fogueira no primeiro lugar livre em volta, começando pela frente.
## Devolve o motivo quando não dá ("" quando o pedido foi feito).
func light_campfire() -> String:
	var director := _get_director()
	if director == null or not is_on_floor():
		return "?"
	var problem := ""
	for turn: float in [0.0, 45.0, -45.0, 90.0, -90.0, 135.0, -135.0, 180.0]:
		var at := global_position + _facing().rotated(Vector3.UP, deg_to_rad(turn)) * 1.7
		var why: String = director.call("campfire_problem", at, global_position)
		if why.is_empty():
			_rpc_action.rpc("build", 0)
			director.rpc_id(1, "request_campfire", at)
			return ""
		if problem.is_empty():
			problem = why
	Fx.floating_text(get_parent(), global_position + Vector3(0, 2.2, 0), problem.get_slice(" / ", 0), Fx.COLORS["hurt"], 30)
	return problem


func _respawn_at_hearth() -> void:
	downed = false
	health = max_health * 0.5
	mana = max_mana
	# Back at the nearest campfire, else in the village.
	var director := _get_director()
	var home: Vector3 = director.call("respawn_point", global_position) if director != null else GameData.HEARTH_POS
	var offset := Vector3(cos(peer_id() * 1.7), 0, sin(peer_id() * 1.7)) * (0.7 if home != GameData.HEARTH_POS else 1.8)
	global_position = home + offset + Vector3(0, 0.1, 0)
	velocity = Vector3.ZERO
	camera_ground_height = global_position.y
	_air_dash_used = false
	airborne = false
	reset_physics_interpolation()
	_rpc_feedback.rpc("revived", 0.0)


## Any ally may call this after holding Interact next to a downed player.
@rpc("any_peer", "call_local", "reliable")
func revive() -> void:
	if not is_multiplayer_authority() or not downed:
		return
	downed = false
	health = max_health * 0.45
	_rpc_feedback.rpc("revived", 0.0)


## Crafted armor raises max health; the host owns the gear list, each player
## applies it to its own (synced) health.
func _apply_gear() -> void:
	var director := _get_director()
	if director == null:
		return
	_refresh_powers(director)
	# Dez vezes por segundo bastam: somar todas as peças a cada quadro pesava na luta.
	var now := Time.get_ticks_msec()
	if now < _gear_sum_at:
		return
	_gear_sum_at = now + 100
	var bonus: float = director.call("gear_stat", self, "health_bonus", 0.0)
	if is_equal_approx(bonus, _gear_health):
		return
	_gear_health = bonus
	max_health = _base_max_health + bonus
	health = clampf(health, 0.0, max_health)


## Vida que volta sozinha: devagar fora de combate, mais rápido ao lado do fogo.
func _hearth_regen(delta: float) -> void:
	_calm_time += delta
	_regen_timer -= delta
	if _regen_timer > 0.0:
		return
	_regen_timer = 0.5
	if downed or health >= max_health:
		return
	var director := _get_director()
	if director == null or not director.call("is_running"):
		return
	var rate: float = director.call("rest_rate", self)
	if _calm_time >= GameData.CALM_REST_DELAY and not director.call("danger_near", global_position):
		rate += max_health * GameData.CALM_REST_PCT * 0.5
	health = minf(max_health, health + rate)


func _regen_mana(delta: float) -> void:
	if downed or mana >= max_mana or not form.is_empty():      # de bicho a mana só desce
		return
	var mult := 1.0
	var director := _get_director()
	if director != null:
		if float(director.call("shelter_healing", global_position)) > 0.0 \
				or Vector2(global_position.x - GameData.VILLAGE_CENTER.x, global_position.z - GameData.VILLAGE_CENTER.z).length() < 24.0:
			mult = 4.0
	mana = minf(max_mana, mana + _mana_regen * mult * delta)


# --- Interaction ---------------------------------------------------------------------

func _update_interaction(delta: float, holding: bool) -> void:
	if downed:
		_interact_target = null
		interaction = {}
		interaction_progress = 0.0
		return
	# While the button is held, stay on the same target so a blueprint that
	# just became affordable does not steal the swing.
	if holding and _interact_target != null and is_instance_valid(_interact_target):
		if interaction.get("kind", "") == "wild_harvest" and _interact_target.has_method("interaction_info_for"):
			var key := str(interaction.get("key", ""))
			var hmap: Dictionary = _interact_target.get("_harvestables")
			var entry: Dictionary = hmap.get(key, {})
			var still_w: Dictionary = _interact_target.call("interaction_info_for", entry)
			var near_w := not still_w.is_empty() and global_position.distance_to(still_w["pos"] as Vector3) <= float(still_w["radius"]) + 0.3
			if near_w:
				interaction = still_w
				_run_interaction(delta)
				return
		elif _interact_target.has_method("interaction_info"):
			var still: Dictionary = _interact_target.call("interaction_info", self)
			var near := float(_interact_target.call("distance_to", global_position)) <= float(_interact_target.call("interaction_radius")) + 0.3
			if near and not still.is_empty() and still["kind"] == interaction.get("kind", ""):
				interaction = still
				_run_interaction(delta)
				return
	# Sem o botão apertado, procurar dez vezes por segundo basta para o aviso na tela.
	_look_wait -= delta
	if not holding and _look_wait > 0.0 and global_position.distance_to(_look_from) < 0.4 \
			and (interaction.is_empty() or is_instance_valid(_interact_target)):
		interaction_progress = 0.0
		_harvest_timer = 0.0
		return
	_look_wait = 0.1
	_look_from = global_position
	_interact_target = null
	interaction = {}
	var best_priority := -1
	var best_dist := INF
	var candidates := get_tree().get_nodes_in_group("interactable")
	var director := _get_director()
	if director != null:
		candidates.append_array(director.call("nearby_resources", global_position))
	for node: Node in candidates:
		var dist := float(node.call("distance_to", global_position))
		if dist > float(node.call("interaction_radius")):
			continue
		var info: Dictionary = node.call("interaction_info", self)
		if info.is_empty():
			continue
		# Something you can do right now beats a blueprint you cannot afford.
		var priority := int(info["priority"]) if info.get("ok", true) else -1
		if priority > best_priority or (priority == best_priority and dist < best_dist):
			best_priority = priority
			best_dist = dist
			_interact_target = node
			interaction = info
	# All batched wild trees, logs, boulders and stones are also harvestable.
	var wilds := get_tree().get_first_node_in_group("wilds")
	if wilds != null and wilds.has_method("nearest_harvestable"):
		var wild_entry: Dictionary = wilds.call("nearest_harvestable", global_position)
		if not wild_entry.is_empty():
			var winfo: Dictionary = wilds.call("interaction_info_for", wild_entry)
			if not winfo.is_empty():
				var wdist := global_position.distance_to(winfo["pos"] as Vector3)
				var wprio := int(winfo["priority"])
				if wprio > best_priority or (wprio == best_priority and wdist < best_dist):
					best_priority = wprio
					best_dist = wdist
					_interact_target = wilds
					interaction = winfo
	# Downed allies come first.
	for player: Node in get_tree().get_nodes_in_group("players"):
		if player == self or not player.get("downed"):
			continue
		if (player as Node3D).global_position.distance_to(global_position) <= 1.8:
			_interact_target = player
			interaction = {"kind": "revive", "priority": 9, "hold": REVIVE_TIME, "text": "Reerguer %s / Revive" % player.get("display_name"), "ok": true}
			break

	if _interact_target == null or not holding or not interaction.get("ok", true):
		interaction_progress = 0.0
		_harvest_timer = 0.0
		return
	_run_interaction(delta)


## Ferramenta melhor colhe mais rápido: +20% por nível.
func _tool_speed(resource: String) -> float:
	var director := _get_director()
	if director == null:
		return 1.0
	var slot := "axe" if resource == "wood" else "pick"
	return 1.0 + 0.2 * float(director.call("equipped_tier", peer_id(), slot)) \
			+ float(director.call("talent_stat", peer_id(), "harvest_pct"))


## Abre a estação sob o cursor, se o herói estiver perto.
func _click_station() -> bool:
	if get_viewport().gui_get_hovered_control() is BaseButton:
		return false
	var under := cursor_hit()
	if under.is_empty():
		return false
	var point: Vector3 = under["point"]
	for node: Node in get_tree().get_nodes_in_group("interactable"):
		if not node.has_method("interaction_info") or float(node.call("distance_to", point)) > 1.4:
			continue
		if float(node.call("distance_to", global_position)) > float(node.call("interaction_radius")) + 0.8:
			continue
		var info: Dictionary = node.call("interaction_info", self)
		if info.get("kind", "") in ["craft", "board", "elf_shop", "captain", "mage", "side_quest", "resident"]:
			_attack_buffer = 0.0
			_open_menu(node, info)
			return true
	return false


func _open_menu(target: Node, info: Dictionary) -> void:
	if (target.has_meta("contact") and info.get("kind") != "board") or info.get("kind") in ["resident", "elf_shop"]:
		get_tree().call_group("journal", "talk", self, target, info)
		return
	if info.get("kind", "") == "board":
		get_tree().call_group("quest_board", "open_for", self)
		return
	var station := str(info.get("station", ""))
	var allowed: Array = []
	var npc_stations: Variant = target.get("stations") if is_instance_valid(target) else null
	if npc_stations is Array:
		allowed = (npc_stations as Array).duplicate()
	elif not station.is_empty():
		allowed = [station]
	if "workbench" in allowed:
		allowed.append("materials")
	get_tree().call_group("craft_menu", "open_for", self, station, allowed)


func _run_interaction(delta: float) -> void:
	if not interaction.get("ok", true):
		interaction_progress = 0.0
		return
	var kind: String = interaction["kind"]
	# o baú de caverna também é "loot", mas se abre segurando E (mais abaixo)
	if kind == "loot" and not _interact_target.has_method("request_open"):
		# Sacolinha: um toque só. E leva tudo, V abre a escolha.
		if Input.is_action_just_pressed("interact") and Time.get_ticks_msec() >= int(get_meta("loot_block", 0)):
			_interact_target.get_parent().call("take", int(_interact_target.get("id")))
		return
	interaction_hold = float(interaction["hold"])
	var target_pos: Vector3 = interaction["pos"] if kind == "wild_harvest" and interaction.has("pos") else (_interact_target as Node3D).global_position
	var to_target := target_pos - global_position
	to_target.y = 0.0
	if to_target.length() > 0.1:
		_face(to_target.normalized(), delta)
	match kind:
		"harvest":
			_harvest_timer -= delta * _tool_speed(str(_interact_target.get("resource") if kind == "harvest" else interaction.get("resource", "wood")))
			interaction_progress = 1.0 - clampf(_harvest_timer / interaction_hold, 0.0, 1.0)
			if _harvest_timer <= 0.0:
				_harvest_timer = interaction_hold
				var resource: String = _interact_target.get("resource")
				if resource == "wood":
					_rpc_action.rpc("chop", 0)
				elif resource not in ["fiber", "fruit", "essence"]:
					var director := _get_director()
					var tier: int = director.call("pick_visual_tier", peer_id()) if director != null else 0
					_rpc_action.rpc("mine", tier)
				_interact_target.rpc_id(1, "request_harvest")
		"wild_harvest":
			_harvest_timer -= delta * _tool_speed(str(_interact_target.get("resource") if kind == "harvest" else interaction.get("resource", "wood")))
			interaction_progress = 1.0 - clampf(_harvest_timer / interaction_hold, 0.0, 1.0)
			if _harvest_timer <= 0.0:
				_harvest_timer = interaction_hold
				var wres := str(interaction.get("resource", "wood"))
				if wres == "wood":
					_rpc_action.rpc("chop", 0)
				else:
					var director := _get_director()
					var tier: int = director.call("pick_visual_tier", peer_id()) if director != null else 0
					_rpc_action.rpc("mine", tier)
				_interact_target.rpc_id(1, "request_wild_harvest", str(interaction.get("key", "")))
		"craft":
			interaction_progress += delta
			if interaction_progress >= interaction_hold:
				interaction_progress = 0.0
				_open_menu(_interact_target, interaction)
		"board", "elf_shop":
			interaction_progress += delta
			if interaction_progress >= interaction_hold:
				interaction_progress = 0.0
				_open_menu(_interact_target, interaction)
		"captain", "mage", "side_quest", "resident":
			interaction_progress += delta
			if interaction_progress >= interaction_hold:
				interaction_progress = 0.0
				_open_menu(_interact_target, interaction)
		"side_quest_search":
			interaction_progress += delta
			if interaction_progress >= interaction_hold:
				interaction_progress = 0.0
				_interact_target.rpc_id(1, "request_search")
		"rescue":
			interaction_progress += delta
			if interaction_progress >= interaction_hold:
				interaction_progress = 0.0
				_interact_target.rpc_id(1, "request_free")
				_rpc_action.rpc("cheer", 0)
		"fish":
			interaction_progress += delta
			if interaction_progress >= interaction_hold:
				interaction_progress = 0.0
				_interact_target.call("start_fishing", self)
		"waystone":
			interaction_progress += delta
			if interaction_progress >= interaction_hold:
				interaction_progress = 0.0
				_interact_target.rpc_id(1, "request_use")
		"fast_travel":
			interaction_progress += delta
			if interaction_progress >= interaction_hold:
				interaction_progress = 0.0
				_interact_target.rpc_id(1, "request_use")
		"north_pass", "church_altar", "sun_gate":
			interaction_progress += delta
			if interaction_progress >= interaction_hold:
				interaction_progress = 0.0
				_interact_target.rpc_id(1, "request_use")
		"orchard_fruit":
			interaction_progress += delta
			if interaction_progress >= interaction_hold:
				interaction_progress = 0.0
				_interact_target.rpc_id(1, "request_pick")
		"repair":
			_harvest_timer -= delta
			interaction_progress = 1.0 - clampf(_harvest_timer / interaction_hold, 0.0, 1.0)
			if _harvest_timer <= 0.0:
				_harvest_timer = interaction_hold
				_rpc_action.rpc("build", 0)
				_interact_target.rpc_id(1, "request", "repair")
		_:
			if interaction_progress <= 0.0:
				_rpc_action.rpc("revive" if kind == "revive" else "build", 0)
			interaction_progress += delta
			if avatar.get_action().is_empty():
				avatar.play_action("revive" if kind == "revive" else "build")
			if interaction_progress >= interaction_hold:
				interaction_progress = 0.0
				match kind:
					"revive":
						_interact_target.rpc_id((_interact_target as Node).get_multiplayer_authority(), "revive")
					"call_night":
						_interact_target.rpc_id(1, "request", "call_night")
					"loot":
						_interact_target.rpc_id(1, "request_open")
						_rpc_action.rpc("cheer", 0)


# --- Movement helpers -------------------------------------------------------------

## Resolves WASD / stick movement: camera-relative (W = up on the screen) in
## the view. With move_toward_cursor on, it goes back to the old steering where W walks toward the mouse reticle (S retreats, A/D strafe).
func _get_move_direction(input_vector: Vector2) -> Vector3:
	if input_vector.is_zero_approx():
		return Vector3.ZERO
	if move_toward_cursor and not building and (mouse_look or _topdown_aiming()) and _pad_aim_offset() == Vector3.ZERO:
		var cur := _cursor_direction(0.55)
		if cur != Vector3.ZERO:
			_mouse_move_forward = cur
		if _mouse_move_forward != Vector3.ZERO:
			var forward := _mouse_move_forward
			var right := forward.cross(Vector3.UP).normalized()
			var dir := right * input_vector.x - forward * input_vector.y
			return dir.normalized() if dir.length_squared() > 1.0 else dir
	return _get_camera_relative_direction(input_vector)


func _get_camera_relative_direction(input_vector: Vector2) -> Vector3:
	if input_vector.is_zero_approx():
		return Vector3.ZERO

	var camera := get_viewport().get_camera_3d()
	if camera == null:
		var fallback := Vector3(input_vector.x, 0.0, input_vector.y)
		return fallback.normalized() if fallback.length_squared() > 1.0 else fallback

	var cam_basis := camera.global_transform.basis
	var forward := -cam_basis.z
	forward.y = 0.0
	var right := cam_basis.x
	right.y = 0.0

	if forward.is_zero_approx() or right.is_zero_approx():
		var fallback := Vector3(input_vector.x, 0.0, input_vector.y)
		return fallback.normalized() if fallback.length_squared() > 1.0 else fallback

	forward = forward.normalized()
	right = right.normalized()

	var direction := right * input_vector.x - forward * input_vector.y
	if direction.length_squared() > 1.0:
		direction = direction.normalized()
	return direction


func _build_ground_ring() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 1.12
	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = preload("res://shaders/ground_ring.gdshader")
	_ground_ring = MeshInstance3D.new()
	_ground_ring.name = "GroundRing"
	_ground_ring.mesh = plane
	_ground_ring.material_override = _ring_mat
	_ground_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ground_ring.position = Vector3(0.0, 0.02, 0.0)
	add_child(_ground_ring)


func _apply_visual_identity() -> void:
	if not is_node_ready():
		return

	name_label.text = display_name if Online.mmo else "J%d · %s" % [player_slot + 1, display_name]
	name_label.modulate = SLOT_COLORS[player_slot].lightened(0.55)
	avatar.set_party_color(SLOT_COLORS[player_slot].lerp(Color("#ba9a69"), 0.38))
	if _ring_mat != null:
		var ring_col := SLOT_COLORS[player_slot].lightened(0.15)
		ring_col.a = 0.5
		_ring_mat.set_shader_parameter("color", ring_col)


func _is_ui_text_focused() -> bool:
	var focus_owner := get_viewport().gui_get_focus_owner()
	return (focus_owner is LineEdit or focus_owner is TextEdit) and focus_owner.is_visible_in_tree()


## Powers that act on this player's own movement and defense (talents.gd).
## Read twice a second from the synced progress, so they follow respecs too.
func _refresh_powers(director: Node) -> void:
	_powers_timer -= get_physics_process_delta_time()
	if _powers_timer > 0.0:
		return
	_powers_timer = 0.5
	var me := peer_id()
	var speed_aura := 0.0
	for other: Node in get_tree().get_nodes_in_group("players"):
		if (other as Node3D).global_position.distance_to(global_position) <= Talents.AURA_RADIUS:
			speed_aura = maxf(speed_aura, float(director.call("talent_stat", int(other.call("peer_id")), "ally_speed_pct")))
	move_speed = _base_speed * (1.0 + float(director.call("talent_stat", me, "speed_pct")) + speed_aura)
	_dodge_distance_mult = 1.0 + float(director.call("talent_stat", me, "dodge_distance_pct"))
	dodge_cooldown_max = _base_dodge_recharge * (1.0 - minf(float(director.call("talent_stat", me, "dodge_cd_pct")), 0.6))
	var charges := _base_dodge_charges + int(director.call("talent_stat", me, "dodge_charges"))
	if charges != dodge_charges_max:
		dodge_charges = clampi(dodge_charges + charges - dodge_charges_max, 0, charges)
		dodge_charges_max = charges
	_damage_taken_mult = 1.0 - minf(float(director.call("talent_stat", me, "damage_taken_pct")), 0.6)
	if class_id == "necromancer" and director.get("minions") != null and int(director.get("minions").call("count_for", me)) > 0:
		_damage_taken_mult *= 1.0 - minf(float(director.call("talent_stat", me, "minion_guard_pct")), 0.3)
	if not form.is_empty():
		move_speed *= float(DruidData.FORM[form]["speed"])
		_damage_taken_mult *= float(DruidData.FORM[form]["taken"]) * (1.0 - float(director.call("talent_stat", me, "form_taken")))
	var levels := maxi(int(director.call("level_of", me)) - 1, 0)
	var new_max_mana := _base_max_mana * (1.0 + Attributes.LEVEL_MANA_PCT * levels) + float(director.call("talent_stat", me, "mana_bonus")) + float(director.call("gear_stat", self, "mana_bonus", 0.0))
	if not is_equal_approx(new_max_mana, max_mana):
		var delta_m := new_max_mana - max_mana
		max_mana = new_max_mana
		mana = clampf(mana + maxf(delta_m, 0.0), 0.0, max_mana)
	_mana_regen = _base_mana_regen * (1.0 + Attributes.LEVEL_MANA_REGEN_PCT * levels) + float(director.call("talent_stat", me, "mana_regen")) + float(director.call("gear_stat", self, "mana_regen", 0.0))
	if float(director.call("buff_left", me, "defense")) > 0.0:
		_damage_taken_mult *= GameData.DEFENSE_TAKEN
	if float(director.call("buff_left", me, "fire_ward")) > 0.0:
		_damage_taken_mult *= GameData.FIRE_WARD_TAKEN

extends Node3D
## Guarda ou cavaleiro da vila: o mesmo herói 3D dos jogadores (espada e escudo).
## Patrulha a rota; quando um monstro entra na vila, vai até ele e ataca.
## Cada máquina anima sozinha; só o anfitrião aplica dano.

const CreatedHeroVisual = preload("res://scripts/player/created_hero_visual.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const NpcUniform = preload("res://scripts/player/npc_uniform.gd")

const WALK := 1.6
const RUN := 4.2
const GUARD_RADIUS := 32.0   # a partir do centro da vila
const REACH := 1.8

var title := "Guarda"
var model_id := ""
var route: Array = []
var start := 0
var appearance := {}
var knight := false
var role := "guard"   # guard, knight ou captain
var rest_dir := Vector3(1, 0, 0)   # para onde olha parado
var damage_mult := 1.0

var _motion := preload("res://scripts/world/resident_motion.gd").new()
var _visual: Node3D
var _leg := 0
var _wait := 0.0
var _swing := 0.0
var _home := Vector3.ZERO
var _was_talking := false
var _threat: Node3D
var _threat_wait := 0.0


func _ready() -> void:
	add_to_group("village_guards")
	if knight and role == "guard":
		role = "knight"
	_leg = start % maxi(route.size(), 1)
	if not route.is_empty():
		position = route[_leg]
	_home = position
	if model_id.is_empty():
		_visual = CreatedHeroVisual.new()
	else:
		_visual = preload("res://scripts/world/tripo_npc_visual.gd").new()
		_visual.set("model_id", model_id)
	add_child(_visual)
	if model_id.is_empty():
		var look := {"top_color": "ardosia" if not knight else "anil", "bottom_color": "carvao"}
		look.merge(appearance, true)
		_visual.apply_profile({"class": "guardian", "appearance": look})
		_visual.set_class_gear_enabled(true)
		NpcUniform.dress(_visual, role, NpcUniform.TEAL_DEEP if knight else NpcUniform.TEAL)
	var tag := Label3D.new()
	tag.text = title
	tag.font_size = 25 if role == "captain" else 34
	tag.outline_size = 8
	tag.pixel_size = 0.006
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = NpcUniform.GOLD
	tag.position = Vector3(0, 2.25, 0)
	add_child(tag)
	_motion.setup(self)


func _physics_process(delta: float) -> void:
	if _motion.talking(self, delta):
		if not _was_talking:
			_visual.call("action", "cheer", start % 3, 0.6)
		_was_talking = true
		_visual.set("ground_speed", 0.0)
		return
	_was_talking = false
	_swing = maxf(_swing - delta, 0.0)
	_threat_wait -= delta
	if _threat_wait <= 0.0 or (_threat != null and (not is_instance_valid(_threat) or not bool(_threat.call("is_alive")))):
		_threat_wait = 0.25
		_threat = _nearest_threat()
	var foe := _threat
	var goal := position
	var speed := WALK
	if foe != null:
		goal = get_parent().to_local(foe.global_position)
		speed = RUN
		if position.distance_to(goal) <= REACH + float(foe.get("radius")):
			_face(goal - position, delta)
			_visual.set("ground_speed", 0.0)
			if _swing <= 0.0:
				_swing = 1.0 if knight else 1.2
				_visual.call("action", "attack", randi() % 3, 0.5)
				if multiplayer.is_server():
					foe.call("take_damage", (26.0 if knight else 18.0) * damage_mult, null, (foe.global_position - global_position).normalized() * 2.0)
			return
	elif route.size() > 1:
		goal = route[_leg]
		if position.distance_to(goal) < 0.4:
			_wait -= delta
			_visual.set("ground_speed", 0.0)
			if _wait <= 0.0:
				_leg = (_leg + 1) % route.size()
				_wait = 2.5
			return
	else:
		goal = _home
		if position.distance_to(goal) < 0.4:
			_visual.set("ground_speed", 0.0)
			_face(rest_dir, delta)   # cavaleiros olham para fora do portão
			return
	_visual.set("ground_speed", _motion.advance(self, get_parent().to_global(goal), speed, delta))
	if _motion.blocked > 1.5 and route.size() > 1:
		_leg = (_leg + 1) % route.size()
		_motion.blocked = 0.0


func _face(dir: Vector3, delta: float) -> void:
	if dir.length_squared() < 0.001:
		return
	# O herói 3D olha para -Z (como o jogador): sem os sinais ele anda de costas.
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-10.0 * delta))


func _nearest_threat() -> Node3D:
	var center: Vector3 = (get_parent() as Node3D).global_position
	var best: Node3D = null
	var best_d := 14.0
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		var e := enemy as Node3D
		if e == null or not e.call("is_alive") or e.global_position.distance_to(center) > GUARD_RADIUS:
			continue
		var d := e.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = e
	return best

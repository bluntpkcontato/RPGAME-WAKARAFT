extends Node3D
## Lightweight world resident: walks a fixed local route by day and returns to camp at night.

const CreatedHeroVisual = preload("res://scripts/player/created_hero_visual.gd")
var display_name := ""
var stops: Array[Vector3] = []
var appearance: Dictionary = {}
var model_path := ""
## Com roupa de ofício: ["sailor", cor]. Só para quem usa o corpo do herói.
var uniform: Array = []
## Fala própria; vazia = a fala padrão do modelo.
var story := ""
## Virado para cá e parado fora do chão do terreno (em cima do píer, por exemplo).
var deck_yaw := NAN
## Pesca sem parar neste ponto da água (só o corpo do herói).
var fishing_at := Vector3.INF
var _fish_left := 2.0
var _fish_step := 2
var _visual: Node3D
var _motion := preload("res://scripts/world/resident_motion.gd").new()
var activity := "work"
var _goal := 0
var _wait := 0.0
var _was_talking := false
var _was_resting := false
var _director: Node

func _ready() -> void:
	if model_path.is_empty():
		_visual = CreatedHeroVisual.new()
		add_child(_visual)
		_visual.call("apply_appearance", appearance)
		_visual.call("set_class_gear_enabled", false)
		if not uniform.is_empty():
			preload("res://scripts/player/npc_uniform.gd").dress(_visual, uniform[0], uniform[1])
	else:
		_visual = preload("res://scripts/world/tripo_npc_visual.gd").new()
		_visual.set("model_id", model_path.get_file().get_basename())
		add_child(_visual)
	var label := Label3D.new()
	label.text = display_name.get_slice(" / ", 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 31
	label.position.y = 2.2
	add_child(label)
	if not stops.is_empty():
		global_position = WorldTerrain.snap(stops[0]) if is_nan(deck_yaw) else stops[0]
	if not is_nan(deck_yaw):
		rotation.y = deck_yaw
	_motion.setup(self, not model_path.ends_with("king.glb"))
	add_to_group("interactable")
	set_meta("story", story if not story.is_empty() else {
		"smith": "Conto os fardos para Lia. Perdemos uma carga a sudoeste da lagoa. / I count Lia's bundles. We lost a load southwest of the pond.",
		"mage": "O santuário ao norte guarda um livro de vigílias. / The northern shrine holds a vigil book.",
		"royal_guard": "A Vigia precisa de suprimentos. Procure Rovan. / The Watch needs supplies. Find Rovan.",
		"royal_crossbow": "Um mensageiro sumiu na estrada da lagoa. / A courier vanished on the pond road."
	}.get(model_path.get_file().get_basename(), "O capitão procura voluntários no quartel. / The captain seeks volunteers by the barracks."))
	_wait = 1.5

func interaction_radius() -> float:
	return 2.1

func distance_to(point: Vector3) -> float:
	return global_position.distance_to(point)

func interaction_info(_player: Node) -> Dictionary:
	return {"kind": "resident", "hold": 0.22, "priority": 1, "ok": true, "text": display_name} if is_visible_in_tree() else {}

func _physics_process(delta: float) -> void:
	if _director == null or not is_instance_valid(_director):
		_director = get_tree().get_first_node_in_group("director")
	var director := _director
	if not is_visible_in_tree() or director == null or not director.call("is_running"):
		_visual.set("ground_speed", 0.0)
		return
	if _motion.talking(self, delta):
		if not _was_talking:
			_visual.call("action", "cheer", int(name.hash()) % 3, 0.65)
		_was_talking = true
		activity = "talk"
		_visual.set("ground_speed", 0.0)
		return
	_was_talking = false
	if stops.size() < 2:
		_visual.set("ground_speed", 0.0)
		if fishing_at != Vector3.INF:
			_fish_left -= delta
			if _fish_left <= 0.0:
				_fish_step = (_fish_step + 1) % 3
				_visual.call("fish", ["cast", "bite", "land"][_fish_step], fishing_at)
				_fish_left = [9.0, 1.4, 4.0][_fish_step]
		if not is_nan(deck_yaw):
			rotation.y = lerp_angle(rotation.y, deck_yaw, 1.0 - exp(-delta * 4.0))
		return
	var resting := str(director.get("phase")) in ["dusk", "night"]
	if resting != _was_resting:
		_was_resting = resting
		_wait = 0.0
		_motion.blocked = 0.0
		if resting:
			_goal = 0
	if resting:
		_goal = 0
	if _wait > 0.0:
		_wait -= delta
		_visual.set("ground_speed", 0.0)
		return
	var target := WorldTerrain.snap(stops[_goal])
	var dist := Vector2(target.x - global_position.x, target.z - global_position.z).length()
	if dist < 0.35:
		_motion.speed = 0.0
		_motion.blocked = 0.0
		_visual.set("ground_speed", 0.0)
		activity = "rest" if resting else ("study" if model_path.ends_with("mage.glb") else "work")
		if resting:
			_wait = 2.5
		else:
			_visual.call("action", "build", 0, 0.7)
			_goal = (_goal + 1) % stops.size()
			_wait = 2.0 + float(_goal % 3)
		return
	if _motion.blocked > 1.6:
		_motion.speed = 0.0
		_motion.blocked = 0.0
		_visual.set("ground_speed", 0.0)
		if resting:
			# Se bloqueado na volta para casa, aguarda um instante e tenta novamente em vez de desistir no meio da estrada.
			_wait = 0.85
		else:
			_goal = (_goal + 1) % stops.size()
			_wait = 1.2
		return
	activity = "walk"
	_visual.set("ground_speed", _motion.advance(self, target, 1.4, delta))

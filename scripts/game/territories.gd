extends Node
## Territórios: acampamentos inimigos com nível próprio. Matar todos conquista o
## território (para sempre, salvo no mundo) e destranca o baú dele, que paga uma vez.
## O anfitrião decide; os clientes recebem o estado e desenham baú e mapa.

const Online := preload("res://scripts/multiplayer/online_state.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const StructureModels = preload("res://scripts/world/structure_models.gd")
const Props = preload("res://scripts/world/prop_models.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const CreatedHeroVisual = preload("res://scripts/player/created_hero_visual.gd")
const Fx = preload("res://scripts/combat/fx.gd")

signal changed

const WAKE_RADIUS := 30.0
const CAMPS := {
	"goblin_camp": {"name": "Acampamento Goblin", "pos": Vector3(-58, 0, -48), "level": 3,
		"enemies": ["goblin", "goblin", "goblin", "goblin_dark"],
		"cages": [Vector3(5.8, 0, 3.4), Vector3(8.6, 0, 0.4)],
		"loot": {"essence": 6, "copper": 6, "hide": 4}, "xp": 85},
	"goblin_warren": {"name": "Covil Goblin", "pos": Vector3(-110, 0, -40), "level": 6,
		"enemies": ["goblin", "goblin", "goblin_dark", "goblin_dark"],
		"cages": [Vector3(5.8, 0, 3.6), Vector3(8.8, 0, 1.0), Vector3(8.0, 0, -2.6)],
		"loot": {"essence": 14, "iron": 6, "crystal": 3}, "xp": 210},
	"lowland_fort": {"name": "Forte da Baixada", "pos": Vector3(66, 0, 236), "level": 9,
		"enemies": ["goblin_dark", "goblin_dark", "goblin_dark", "goblin", "wolf"],
		"loot": {"essence": 22, "iron": 8, "crystal": 5}, "xp": 295},
	"spider_nest": {"name": "Ninho das Aranhas", "pos": Vector3(68, 0, 24), "level": 5,
		"enemies": ["spider", "spider", "spider", "zoifly", "slime"],
		"loot": {"essence": 10, "iron": 6, "crystal": 2}, "xp": 155},
	"bone_keep": {"name": "Forte das Ossadas", "pos": Vector3(-24, 0, 116), "level": 8,
		"enemies": ["skeleton_mage", "skeleton_mage", "mecawolf", "mecawolf", "scorpion_fox"],
		"loot": {"essence": 16, "iron": 8, "crystal": 6}, "xp": 295},
}

## Conquista, baú e jaulas: do grupo em sala comum, de cada personagem no mundo online.
const BLANK := {"cleared": {}, "looted": {}, "freed": {}}
var _solo := BLANK.duplicate(true)
var cleared: Dictionary:   # id -> true
	get: return _me()["cleared"]
	set(value): _me()["cleared"] = value
var looted: Dictionary:    # id -> true
	get: return _me()["looted"]
	set(value): _me()["looted"] = value
var freed: Dictionary:     # id -> {índice da jaula: true}
	get: return _me()["freed"]
	set(value): _me()["freed"] = value
var _alive := {}    # id -> Array[Node] (anfitrião)
var _chests := {}   # id -> Node3D
var _instant_sync := false


func _me() -> Dictionary:
	var director := get_parent()
	return director.call("own", "territories", _solo, BLANK) if director != null and director.has_method("own") else _solo


func _publish(animate := false) -> void:
	if not Online.serving:
		_sync_state.rpc(cleared.keys(), looted.keys(), freed_snapshot(), animate)
	elif int(get_parent().call("actor")) in multiplayer.get_peers():
		_sync_state.rpc_id(int(get_parent().call("actor")), cleared.keys(), looted.keys(), freed_snapshot(), animate)


func _ready() -> void:
	# O mundo já existe quando o diretor entra: os baús vão para a cena.
	_build_camps.call_deferred()


func _build_camps() -> void:
	var world := get_parent().get_parent()
	for id: String in CAMPS:
		var camp: Dictionary = CAMPS[id]
		var root := Node3D.new()
		root.name = "Territory_" + id
		world.add_child(root)
		root.global_position = WorldTerrain.snap(camp["pos"])
		for prop: Array in [["tent-canvas.glb", Vector3(-3.2, 0, -2.0), 30.0], ["campfire-pit.glb", Vector3(2.4, 0, -1.6), 0.0]]:
			var node := (load("res://assets/third_party/kenney/survival-kit/" + prop[0]) as PackedScene).instantiate() as Node3D
			node.scale = Vector3.ONE * 3.0
			node.rotation_degrees.y = prop[2]
			root.add_child(node)
			node.position = prop[1]
		var chest := TerritoryChest.new()
		chest.name = "Chest"   # nome igual em todos os PCs: sem ele o pedido de abrir nao chega ao servidor
		chest.territory = id
		chest.territories = self
		root.add_child(chest)
		StructureModels.build("chest", chest, {}, false)
		_chests[id] = chest
		var spots: Array = camp.get("cages", [])
		for i in spots.size():
			var cage := RescueCage.new()
			cage.name = "Cage_%d" % i
			cage.territory = id
			cage.index = i
			cage.territories = self
			root.add_child(cage)
			cage.position = spots[i]
			var toward := -(spots[i] as Vector3)
			cage.rotation.y = atan2(toward.x, toward.z)   # a porta olha para o centro do acampamento


var _pending := {}


## Anfitrião: acorda o acampamento quando alguém chega e conquista quando todos caem.
func process_camps(director: Node, staggered := false) -> void:
	if Online.serving:
		_process_online(director, staggered)
		return
	var players := get_tree().get_nodes_in_group("players")
	for id: String in CAMPS:
		if cleared.has(id):
			continue
		var at: Vector3 = WorldTerrain.snap(CAMPS[id]["pos"])
		if not _alive.has(id):
			for player: Node3D in players:
				if player.call("is_alive") and player.global_position.distance_to(at) < WAKE_RADIUS:
					_wake(director, id, at, staggered)
					break
			continue
		var left := (_alive[id] as Array).filter(func(n: Variant) -> bool: return is_instance_valid(n) and n.call("is_alive"))
		_alive[id] = left
		if left.is_empty() and int(_pending.get(id, 0)) <= 0:
			_conquer(director, id)


## Mundo online: o acampamento acorda para quem ainda não o conquistou; os que já
## conquistaram seguem com o baú e as jaulas como deixaram.
func _process_online(director: Node, staggered := false) -> void:
	for id: String in CAMPS:
		var at: Vector3 = WorldTerrain.snap(CAMPS[id]["pos"])
		if _alive.has(id):
			_alive[id] = (_alive[id] as Array).filter(func(n: Variant) -> bool: return is_instance_valid(n) and n.call("is_alive"))
			if not (_alive[id] as Array).is_empty() or int(_pending.get(id, 0)) > 0:
				continue
			for peer: int in director.call("sharers", at):
				director.set("_actor", peer)
				if not cleared.has(id):
					_conquer(director, id)
			director.set("_actor", 0)
			_alive.erase(id)
			continue
		for peer: int in director.call("sharers", at, WAKE_RADIUS):
			var player: Node3D = director.call("player_for_peer", peer)
			if player == null or not player.call("is_alive"):
				continue
			director.set("_actor", peer)
			if not cleared.has(id):
				_wake(director, id, at, staggered)
				break
		director.set("_actor", 0)


func _wake(director: Node, id: String, at: Vector3, staggered := false) -> void:
	var camp: Dictionary = CAMPS[id]
	var nodes: Array = []
	var kinds: Array = camp["enemies"]
	_alive[id] = nodes
	_pending[id] = 0
	for i in kinds.size():
		var angle := TAU * i / kinds.size()
		var spot := WorldTerrain.snap(at + Vector3(cos(angle), 0, sin(angle)) * 4.5)
		if staggered:
			_pending[id] = int(_pending[id]) + 1
			director.call("queue_wild_spawn", kinds[i], spot, int(camp["level"]), nodes, false, func() -> void:
				_pending[id] = maxi(0, int(_pending.get(id, 0)) - 1))
		else:
			nodes.append(director.call("_spawn_creature", kinds[i], spot, "", "", int(camp["level"])))
	director.call("tell", "warning", "%s · nível %d · derrote todos para abrir o baú" % [camp["name"], int(camp["level"])])


func _conquer(director: Node, id: String) -> void:
	_alive.erase(id)
	_pending.erase(id)
	cleared[id] = true
	director.call("grant_xp", int(CAMPS[id]["xp"]))
	var jaulas := int((CAMPS[id].get("cages", []) as Array).size())
	director.call("tell", "victory", "Território conquistado: %s! O baú está aberto%s." % [CAMPS[id]["name"], " e há %d jaula(s) para abrir" % jaulas if jaulas > 0 else ""])
	_publish()
	director.set("_dirty", true)


## Pedido de abrir o baú (validado no anfitrião).
func open_chest(id: String, peer: int) -> void:
	if not multiplayer.is_server() or not cleared.has(id) or looted.has(id):
		return
	var director := get_parent()
	var player: Node3D = director.call("player_for_peer", peer)
	if player == null or player.global_position.distance_to(_chests[id].global_position) > 4.0:
		return
	looted[id] = true
	director.get("quests").call("pay_reward", CAMPS[id]["loot"], director, player.global_position, 1.2)
	_publish()
	director.set("_dirty", true)


## Pedido de abrir uma jaula (validado no anfitrião): só depois do acampamento limpo.
func free_prisoner(id: String, index: int, peer: int) -> void:
	if not multiplayer.is_server() or not cleared.has(id) or (freed.get(id, {}) as Dictionary).has(index):
		return
	var cage: Node3D = (get_parent().get_parent().get_node_or_null("Territory_%s/Cage_%d" % [id, index])) as Node3D
	var director := get_parent()
	var player: Node3D = director.call("player_for_peer", peer)
	if cage == null or player == null or player.global_position.distance_to(cage.global_position) > 4.5:
		return
	if not freed.has(id):
		freed[id] = {}
	(freed[id] as Dictionary)[index] = true
	director.call("grant_xp", 40)
	director.call("tell", "victory", "Aldeão libertado! (%d/%d)" % [rescued_count(), rescue_total()])
	_publish(true)
	director.set("_dirty", true)


func rescued_count() -> int:
	var n := 0
	for id: String in freed:
		n += (freed[id] as Dictionary).size()
	return n


func rescue_total() -> int:
	var n := 0
	for id: String in CAMPS:
		n += (CAMPS[id].get("cages", []) as Array).size()
	return n


func is_freed(id: String, index: int) -> bool:
	return (freed.get(id, {}) as Dictionary).has(index)


func freed_snapshot() -> Dictionary:
	var out := {}
	for id: String in freed:
		out[id] = (freed[id] as Dictionary).keys()
	return out


func status(id: String) -> String:
	return "looted" if looted.has(id) else "cleared" if cleared.has(id) else "held"


func snapshot() -> Dictionary:
	return {"cleared": cleared.keys(), "looted": looted.keys(), "freed": freed_snapshot()}


func restore(data: Variant, instant := true) -> void:
	cleared = {}
	looted = {}
	freed = {}
	if data is Dictionary:
		var fd: Variant = data.get("freed", {})
		if fd is Dictionary:
			for key: Variant in fd:
				if CAMPS.has(str(key)):
					freed[str(key)] = {}
					for idx: Variant in fd[key]:
						(freed[str(key)] as Dictionary)[int(idx)] = true
		for key: Variant in data.get("cleared", []):
			if CAMPS.has(str(key)):
				cleared[str(key)] = true
		for key: Variant in data.get("looted", []):
			if CAMPS.has(str(key)):
				looted[str(key)] = true
	_instant_sync = instant
	changed.emit()
	_instant_sync = false


func reset_state() -> void:
	_alive = {}   # só aqui: esquecer quem está vivo a cada sincronia duplicava os outros acampamentos
	restore({}, true)


func complete_all() -> void:
	for id: String in (_alive if not Online.serving else {}):
		for enemy: Variant in _alive[id]:
			if is_instance_valid(enemy):
				enemy.queue_free()
	if not Online.serving:
		_alive.clear()
		_pending.clear()
	for id: String in CAMPS:
		cleared[id] = true
		looted[id] = true
		var cages: Array = CAMPS[id].get("cages", [])
		if not cages.is_empty():
			freed[id] = {}
			for i in cages.size():
				(freed[id] as Dictionary)[i] = true
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_publish()
	else:
		_instant_sync = true
		changed.emit()
		_instant_sync = false


func send_to(peer_id: int) -> void:
	_sync_state.rpc_id(peer_id, cleared.keys(), looted.keys(), freed_snapshot(), false)


@rpc("authority", "call_local", "reliable")
func _sync_state(new_cleared: Array, new_looted: Array, new_freed: Dictionary, animate := false) -> void:
	restore({"cleared": new_cleared, "looted": new_looted, "freed": new_freed}, not animate)


## Jaula de goblins com um aldeão dentro. Trancada enquanto o acampamento estiver
## de pé; depois de limpo, segurar E abre a porta e o aldeão corre para a vila.
class RescueCage extends Node3D:
	const PRISONERS := [
		{"hair": "medio", "hair_color": "castanho", "skin": "clara", "top": "camisa", "top_color": "linho", "bottom": "calca", "bottom_color": "areia"},
		{"hair": "topete", "hair_color": "loiro", "skin": "oliva", "top": "tunica", "top_color": "ocre", "bottom": "calca", "bottom_color": "terra"},
		{"body_type": "feminino", "hair": "medio", "hair_color": "ruivo", "skin": "pessego", "top": "tunica", "top_color": "ameixa", "bottom": "calca", "bottom_color": "castanho"},
		{"hair": "careca", "skin": "morena", "top": "colete", "top_color": "ardosia", "bottom": "bermuda", "bottom_color": "oliva"},
		{"body_type": "feminino", "hair": "topete", "hair_color": "preto", "skin": "escura", "top": "camisa", "top_color": "pinho", "bottom": "calca", "bottom_color": "carvao"},
	]
	const PRISONER_HOME := Vector3(0, 0.14, -0.15)
	var territory := ""
	var index := 0
	var territories: Node
	var _door: Node3D
	var _prisoner: Node3D
	var _door_tween: Tween
	var _run_tween: Tween
	var _opened := false

	func _ready() -> void:
		add_to_group("interactable")
		var iron := LowPoly.material("#2a2c31", 0.55)
		var wood := LowPoly.material("#5a3b23")
		LowPoly.box(self, wood, Vector3(2.2, 0.14, 2.2), Vector3(0, 0.07, 0))
		LowPoly.box(self, iron, Vector3(2.3, 0.1, 2.3), Vector3(0, 2.32, 0))
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				LowPoly.box(self, iron, Vector3(0.12, 2.3, 0.12), Vector3(sx * 1.05, 1.2, sz * 1.05))
		for k in 6:
			var t := -0.84 + k * 0.336
			LowPoly.box(self, iron, Vector3(0.06, 2.1, 0.06), Vector3(t, 1.2, -1.05))
			LowPoly.box(self, iron, Vector3(0.06, 2.1, 0.06), Vector3(-1.05, 1.2, t))
			LowPoly.box(self, iron, Vector3(0.06, 2.1, 0.06), Vector3(1.05, 1.2, t))
		for y: float in [0.5, 1.7]:
			LowPoly.box(self, iron, Vector3(2.1, 0.07, 0.07), Vector3(0, y, -1.05))
			LowPoly.box(self, iron, Vector3(0.07, 0.07, 2.1), Vector3(-1.05, y, 0))
			LowPoly.box(self, iron, Vector3(0.07, 0.07, 2.1), Vector3(1.05, y, 0))
		_door = Node3D.new()
		_door.position = Vector3(-1.0, 0, 1.05)
		add_child(_door)
		for k in 5:
			LowPoly.box(_door, iron, Vector3(0.06, 2.1, 0.06), Vector3(0.1 + k * 0.4, 1.2, 0))
		for y: float in [0.5, 1.7]:
			LowPoly.box(_door, iron, Vector3(2.0, 0.07, 0.07), Vector3(1.0, y, 0))
		LowPoly.box(_door, LowPoly.material("#c9a227", 0.4), Vector3(0.16, 0.2, 0.1), Vector3(1.86, 1.0, 0.04))
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(2.3, 2.4, 2.3)
		col.shape = shape
		col.position = Vector3(0, 1.2, 0)
		body.add_child(col)
		add_child(body)
		_prisoner = Node3D.new()
		_prisoner.position = PRISONER_HOME
		add_child(_prisoner)
		var hero: Node3D = CreatedHeroVisual.new()
		_prisoner.add_child(hero)
		var look: Dictionary = {"hair": "topete", "bottom": "calca"}
		look.merge(PRISONERS[(index + territory.length()) % PRISONERS.size()], true)
		hero.call("apply_appearance", look)
		hero.call("set_class_gear_enabled", false)
		territories.connect("changed", _refresh)
		_refresh(true)

	func _kill_tweens() -> void:
		if _door_tween != null and _door_tween.is_valid():
			_door_tween.kill()
		_door_tween = null
		if _run_tween != null and _run_tween.is_valid():
			_run_tween.kill()
		_run_tween = null

	func _hide_prisoner() -> void:
		if not is_instance_valid(_prisoner):
			return
		_prisoner.visible = false
		_prisoner.process_mode = Node.PROCESS_MODE_DISABLED
		for visual: Node in _prisoner.get_children():
			visual.set("ground_speed", 0.0)

	func _reset_prisoner() -> void:
		if not is_instance_valid(_prisoner):
			return
		_prisoner.position = PRISONER_HOME
		_prisoner.rotation = Vector3.ZERO
		_prisoner.visible = true
		_prisoner.process_mode = Node.PROCESS_MODE_INHERIT
		for visual: Node in _prisoner.get_children():
			visual.set("ground_speed", 0.0)

	func _refresh(instant := false) -> void:
		var freed_now := bool(territories.call("is_freed", territory, index))
		if not freed_now:
			_kill_tweens()
			_opened = false
			_door.rotation_degrees.y = 0.0
			_reset_prisoner()
			return
		if _opened:
			return
		_opened = true
		_kill_tweens()
		var snap := instant or bool(territories.get("_instant_sync"))
		if snap:
			_door.rotation_degrees.y = -105.0
			_hide_prisoner()
			return
		_reset_prisoner()
		_door_tween = create_tween()
		_door_tween.tween_property(_door, "rotation_degrees:y", -105.0, 0.6)
		var scene := get_tree().current_scene
		if scene != null:
			Fx.floating_text(scene, global_position + Vector3(0, 2.6, 0), "Obrigado!", Color("#f2c14e"), 30)
		# O aldeão sai correndo na direção da vila (oeste).
		var away: Vector3 = global_basis.inverse() * Vector3(-0.93, 0, 0.36)
		_prisoner.rotation.y = atan2(-away.x, -away.z)   # o herói 3D olha para -Z
		for visual: Node in _prisoner.get_children():
			visual.set("ground_speed", 3.2)
		_run_tween = create_tween()
		_run_tween.tween_property(_prisoner, "position", PRISONER_HOME + away * 14.0, 4.5)
		_run_tween.tween_callback(_hide_prisoner)

	func distance_to(point: Vector3) -> float:
		return Vector2(point.x - global_position.x, point.z - global_position.z).length()

	func interaction_radius() -> float:
		return 2.8

	func interaction_info(_player: Node) -> Dictionary:
		if territories.call("is_freed", territory, index):
			return {}
		if territories.call("status", territory) == "held":
			return {"kind": "rescue", "priority": 1, "hold": 0.4, "text": "Jaula trancada: derrote os captores", "ok": false}
		return {"kind": "rescue", "priority": 3, "hold": 1.0, "text": "Libertar aldeão", "ok": true}

	@rpc("any_peer", "call_local", "reliable")
	func request_free() -> void:
		if multiplayer.is_server():
			territories.call("free_prisoner", territory, index, maxi(multiplayer.get_remote_sender_id(), 1))


class TerritoryChest extends Node3D:
	var territory := ""
	var territories: Node

	func _ready() -> void:
		add_to_group("interactable")

	func _process(_delta: float) -> void:
		# Cobre todos os caminhos: abrir, carregar o save e a caverna se refazer.
		Props.set_chest_open(self, territories.call("status", territory) == "looted")

	func distance_to(point: Vector3) -> float:
		return Vector2(point.x - global_position.x, point.z - global_position.z).length()

	func interaction_radius() -> float:
		return 2.5

	func interaction_info(_player: Node) -> Dictionary:
		var camp: Dictionary = CAMPS[territory]
		match territories.call("status", territory):
			"held":
				return {"kind": "loot", "priority": 1, "hold": 0.3, "text": "Trancado: conquiste %s" % camp["name"], "ok": false}
			"cleared":
				return {"kind": "loot", "priority": 3, "hold": 0.6, "text": "Abrir baú do território", "ok": true}
		return {}

	@rpc("any_peer", "call_local", "reliable")
	func request_open() -> void:
		if multiplayer.is_server():
			territories.call("open_chest", territory, maxi(multiplayer.get_remote_sender_id(), 1))

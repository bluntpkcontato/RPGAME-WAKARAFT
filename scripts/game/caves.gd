extends Node3D
## Cavernas: monta o cenário, leva o herói local para baixo e de volta, acorda
## os monstros conforme o grupo avança (anfitrião) e guarda o tesouro de cada
## uma. Os monstros comuns voltam no dia seguinte; o guardião precisa cair para o
## baú destrancar. Aberto o baú, a caverna fecha por REST_DAYS dias de jogo para
## cada personagem que participou e se refaz inteira assim que todos saem.

const WorldBuild = preload("res://scripts/core/world_build.gd")
const Online := preload("res://scripts/multiplayer/online_state.gd")
const Maps = preload("res://scripts/world/cave_maps.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const CaveScene = preload("res://scripts/world/cave_scene.gd")
const CaveTrials = preload("res://scripts/world/cave_trials.gd")
const StructureModels = preload("res://scripts/world/structure_models.gd")
const Props = preload("res://scripts/world/prop_models.gd")
## Distância em que um monstro acorda lá embaixo.
const WAKE := 17.0
## Dias de jogo até o mesmo personagem poder refazer a caverna.
const REST_DAYS := 3

## O que já se fez alguma vez é de cada personagem no mundo online; a rodada é de quem está lá.
const BLANK := {"cleared": {}, "looted": {}}
var _solo := BLANK.duplicate(true)
var cleared: Dictionary:   # id -> true: o guardião já caiu alguma vez (missões e boatos)
	get: return _me()["cleared"]
	set(value): _me()["cleared"] = value
var looted: Dictionary:    # id -> true: o tesouro já foi levado alguma vez
	get: return _me()["looted"]
	set(value): _me()["looted"] = value
var beaten := {}    # id -> true: o guardião caiu nesta rodada
var opened := {}    # id -> true: o baú foi aberto nesta rodada
var party := {}     # id -> {personagem: true}: quem estava lá quando o guardião caiu (anfitrião)
var rest := {}      # id -> {personagem: dia em que pode voltar} (anfitrião)
var _my_rest := {}  # id -> dia em que o herói deste jogador pode voltar (convidado)
var _signs := {}    # id -> Label3D na boca
var _sign_timer := 0.0
var trials: Node3D
var _spawned := {}  # id -> {índice do marcador: inimigo} (anfitrião)
var _spawn_day := {}
var _galleries := {}
var _chests := {}
var _markers := {}  # id -> [{kind, pos, boss}]
var _timer := 0.0
var _shown := ""
var _armed := false
var _travelling := false
var _fade: ColorRect


func _me() -> Dictionary:
	var director := get_parent()
	return director.call("own", "caves", _solo, BLANK) if director != null and director.has_method("own") else _solo


func personal_snapshot() -> Dictionary:
	return {"cleared": cleared.keys(), "looted": looted.keys()}


func restore_personal(data: Variant) -> void:
	cleared = _known(data.get("cleared", []) if data is Dictionary else [])
	looted = _known(data.get("looted", []) if data is Dictionary else [])


func _peers_below(id: String) -> Array[int]:
	var found: Array[int] = []
	for player: Node3D in get_tree().get_nodes_in_group("players"):
		if Maps.cave_at(player.global_position) == id:
			found.append(int(player.call("peer_id")))
	return found


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fade)
	trials = CaveTrials.new()
	trials.name = "Trials"
	add_child(trials)
	_read_markers()
	WorldBuild.begin(self)
	_build.call_deferred()


func _read_markers() -> void:
	for id: String in Maps.ORDER:
		var list: Array[Dictionary] = []
		for row in Maps.rows(id):
			for col in Maps.cols(id):
				var mark := Maps.tile(id, col, row)
				if Maps.MONSTERS.has(mark):
					list.append({"kind": Maps.MONSTERS[mark], "pos": Maps.to_world(id, col, row), "boss": false})
				elif mark == "B":
					list.append({"kind": Maps.CAVES[id]["boss"], "pos": Maps.to_world(id, col, row), "boss": true})
		_markers[id] = list


func _build() -> void:
	for id: String in Maps.ORDER:
		var gallery :Node3D = await CaveScene.build_underground(self, id)
		gallery.visible = false
		gallery.process_mode = Node.PROCESS_MODE_DISABLED
		await WorldBuild.breathe()
		_galleries[id] = gallery
		trials.call("build_for_cave", gallery, id)
		await WorldBuild.breathe()
		CaveScene.build_mouth(self, id)
		await WorldBuild.breathe()
		_signs[id] = _build_sign(id)
		var chest := CaveChest.new()
		chest.name = "Chest_%s" % id
		chest.cave = id
		chest.caves = self
		add_child(chest)
		chest.position = Maps.spot(id, "C")
		StructureModels.build("chest", chest, {}, false)
		chest.scale = Vector3.ONE * 1.25
		chest.visibility_parent = NodePath("")
		chest.visible = false
		_chests[id] = chest
		await WorldBuild.breathe()
	WorldBuild.done(self)


func markers(id: String) -> Array:
	return _markers.get(id, [])


func _build_sign(id: String) -> Label3D:
	var board := Label3D.new()
	board.name = "RestSign_%s" % id
	board.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	board.font_size = 40
	board.outline_size = 12
	board.pixel_size = 0.008
	board.modulate = Color("#ffcf8a")
	board.visible = false
	add_child(board)
	board.position = Maps.mouth_point(id, Vector3(0, 3.6, 0.6))
	return board


# --- Descanso (por personagem) ---------------------------------------------------

## Dias que faltam para o personagem deste jogador poder refazer a caverna.
func days_left(id: String, peer := 0) -> int:
	var director := get_parent()
	var who := peer if peer > 0 else (multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1)
	if director != null and bool(director.call("is_gm_account", who)):
		return 0
	var ready := int(_my_rest.get(id, 0))
	if multiplayer.is_server():
		ready = int((rest.get(id, {}) as Dictionary).get(_hero(peer if peer > 0 else 1), 0))
	return maxi(0, ready - int(director.get("day")))


func _hero(peer: int) -> String:
	return str((get_parent().get("_player_keys") as Dictionary).get(peer, ""))


func _heroes_below(id: String) -> Array[String]:
	var found: Array[String] = []
	for player: Node3D in get_tree().get_nodes_in_group("players"):
		var key := _hero(int(player.call("peer_id")))
		if not key.is_empty() and Maps.cave_at(player.global_position) == id:
			found.append(key)
	return found


func _wait_text(days: int) -> String:
	return "volte amanhã" if days == 1 else "volte em %d dias" % days


func _refresh_signs() -> void:
	for id: String in _signs:
		var left := days_left(id)
		var board: Label3D = _signs[id]
		board.visible = left > 0
		if left > 0:
			board.text = "Fechada: %s" % _wait_text(left)


## Anfitrião: todos saíram depois do baú; a caverna se refaz para a próxima rodada.
func _renew(id: String) -> void:
	for enemy: Variant in (_spawned.get(id, {}) as Dictionary).values():
		if is_instance_valid(enemy) and enemy.call("is_alive"):
			enemy.queue_free()
	_spawned[id] = {}
	_spawn_day.erase(id)
	beaten.erase(id)
	opened.erase(id)
	party.erase(id)
	if trials != null:
		trials.call("reset_cave", id)
	_broadcast()
	get_parent().set("_dirty", true)


# --- Descer e subir (cada jogador cuida do próprio herói) ------------------------

func _process(delta: float) -> void:
	var director := get_parent()
	_sign_timer -= delta
	if _sign_timer <= 0.0:
		_sign_timer = 0.5
		_refresh_signs()
	var player: Node3D = director.call("player_for_peer", multiplayer.get_unique_id())
	if player == null:
		_show_gallery("")
		return
	var at := player.global_position
	var inside := Maps.cave_at(at)
	_show_gallery(inside)
	if _travelling or bool(player.get("downed")):
		return
	var near := false
	for id: String in Maps.ORDER:
		if not inside.is_empty() and id != inside:
			continue
		var trigger := Maps.mouth_trigger(id) if inside.is_empty() else Maps.exit_trigger(id)
		var gap := Vector2(at.x - trigger.x, at.z - trigger.z).length()
		if gap < 2.6:
			near = true
		if _armed and gap < 1.4 and absf(at.y - trigger.y) < 2.5:
			var left := days_left(id) if inside.is_empty() else 0
			if left > 0:
				_armed = false
				director.call("_rpc_event", "warning", "%s está fechada para você: %s" % [Maps.CAVES[id]["name"], _wait_text(left)])
				return
			_travel(player, id, inside.is_empty())
			return
	# Só volta a disparar depois que o herói se afasta da passagem.
	if not near:
		_armed = true


func _show_gallery(id: String) -> void:
	if id == _shown:
		return
	_shown = id
	for key: String in _galleries:
		var active_cave := key == id
		var g := _galleries[key] as Node3D
		g.visible = active_cave
		g.process_mode = Node.PROCESS_MODE_INHERIT if active_cave else Node.PROCESS_MODE_DISABLED
		(_chests[key] as Node3D).visible = active_cave


## Escurece, leva o herói e clareia.
func _travel(player: Node3D, id: String, going_down: bool) -> void:
	_travelling = true
	_armed = false
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", 1.0, 0.22)
	tween.tween_callback(func() -> void:
		if not is_instance_valid(player):
			return
		place(player, Maps.entry_point(id) if going_down else Maps.surface_exit(id))
		var cave: Dictionary = Maps.CAVES[id]
		var text := "%s · nível %d" % [cave["name"], int(cave["level"])] if going_down else "De volta à superfície"
		get_parent().call("_rpc_event", "warning", text))
	tween.tween_interval(0.15)
	tween.tween_property(_fade, "color:a", 0.0, 0.4)
	tween.tween_callback(func() -> void: _travelling = false)


func place(player: Node3D, at: Vector3) -> void:
	player.global_position = at
	player.set("velocity", Vector3.ZERO)
	player.set("camera_ground_height", at.y)
	player.set("locked_target", null)
	player.reset_physics_interpolation()
	_show_gallery(Maps.cave_at(at))


# --- Monstros (anfitrião) --------------------------------------------------------

func _physics_process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.5
	var director := get_parent()
	if not multiplayer.is_server() or not bool(director.call("is_running")):
		return
	var players := get_tree().get_nodes_in_group("players")
	for id: String in Maps.ORDER:
		var below: Array = players.filter(func(p: Node) -> bool: return p.call("is_alive") and Maps.cave_at((p as Node3D).global_position) == id)
		var spawned: Dictionary = _spawned.get_or_add(id, {})
		var day := int(director.get("day"))
		if below.is_empty():
			if opened.has(id) and _heroes_below(id).is_empty():
				_renew(id)
				continue
			# Dia novo e ninguém lá embaixo: os mortos voltam na próxima descida.
			if int(_spawn_day.get(id, day)) != day:
				for index: int in spawned.keys():
					var enemy: Variant = spawned[index]
					if not is_instance_valid(enemy) or not enemy.call("is_alive"):
						spawned.erase(index)
				_spawn_day[id] = day
			continue
		var list: Array = _markers[id]
		for i in list.size():
			if spawned.has(i):
				continue
			# Um guardião por rodada: ele só volta quando a caverna se refaz.
			if list[i]["boss"] and beaten.has(id):
				continue
			# O guardião só desperta quando o selo do portão é rompido.
			if list[i]["boss"] and trials != null and not trials.call("is_solved", id):
				continue
			var spot: Vector3 = list[i]["pos"]
			if not below.any(func(p: Node3D) -> bool: return p.global_position.distance_to(spot) < WAKE):
				continue
			var fixed := int(GameData.ENEMIES[list[i]["kind"]].get("fixed_level", 1))
			var level := fixed if list[i]["boss"] else int(Maps.CAVES[id]["level"])
			spawned[i] = director.call("_spawn_creature", list[i]["kind"], spot + Vector3(0, 0.05, 0), "", "cave", level)
			_spawn_day[id] = day


func guardian_fallen(id: String) -> void:
	if not multiplayer.is_server():
		return
	var director := get_parent()
	beaten[id] = true
	for peer: int in (_peers_below(id) if Online.serving else [0]):
		director.set("_actor", peer)
		cleared[id] = true
		director.call("tell", "victory", "O guardião de %s caiu! O baú está aberto." % Maps.CAVES[id]["name"])
	director.set("_actor", 0)
	var fighters: Dictionary = party.get_or_add(id, {})
	for key: String in _heroes_below(id):
		fighters[key] = true
	_broadcast()
	director.set("_dirty", true)


# --- Tesouro ---------------------------------------------------------------------

func status(id: String) -> String:
	if looted.has(id):
		return "looted"
	return "cleared" if cleared.has(id) else "held"


## Situação do baú nesta rodada: "held", "cleared" ou "looted".
func chest_state(id: String) -> String:
	if opened.has(id):
		return "looted"
	return "cleared" if beaten.has(id) else "held"


## Pedido de abrir o baú (validado no anfitrião).
func open_chest(id: String, peer: int) -> void:
	if not multiplayer.is_server() or chest_state(id) != "cleared":
		return
	var director := get_parent()
	var player: Node3D = director.call("player_for_peer", peer)
	var chest: Node3D = _chests.get(id)
	if player == null or chest == null or player.global_position.distance_to(chest.global_position) > 4.5:
		return
	opened[id] = true
	# Descansa quem lutou e quem está lá embaixo agora.
	var heroes: Dictionary = (party.get(id, {}) as Dictionary).duplicate()
	for key: String in _heroes_below(id):
		heroes[key] = true
	var resting: Dictionary = rest.get_or_add(id, {})
	for key: String in heroes:
		resting[key] = int(director.get("day")) + REST_DAYS
	var cave: Dictionary = Maps.CAVES[id]
	# No mundo online cada um que está lá embaixo leva a sua parte inteira.
	for member: int in (_peers_below(id) if Online.serving else [0]):
		director.set("_actor", member)
		looted[id] = true
		var who: Node3D = director.call("player_for_peer", member) if member > 0 else player
		director.get("quests").call("pay_reward", cave["loot"], director, who.global_position, 1.2)
		director.call("grant_class_weapon", cave["weapon"])
		director.call("grant_xp", int(cave["xp"]))
		director.call("tell", "victory", "Tesouro de %s! A caverna fecha por %d dias." % [cave["name"], REST_DAYS])
	director.set("_actor", 0)
	_broadcast()
	director.set("_dirty", true)


# --- Salvar e sincronizar --------------------------------------------------------

func snapshot() -> Dictionary:
	return {
		"cleared": cleared.keys(),
		"looted": looted.keys(),
		"beaten": beaten.keys(),
		"opened": opened.keys(),
		"party": party.duplicate(true),
		"rest": rest.duplicate(true),
		"solved": trials.call("snapshot") if trials != null else [],
	}


func restore(data: Variant) -> void:
	party = {}
	rest = {}
	_my_rest = {}
	if data is Dictionary:
		# Mundos salvos antes do descanso: a rodada atual é a única que houve.
		_read_progress(data.get("cleared", []), data.get("looted", []),
				data.get("beaten", data.get("cleared", [])), data.get("opened", data.get("looted", [])))
		for id: String in Maps.ORDER:
			for entry: Array in [["party", party], ["rest", rest]]:
				var saved: Variant = data.get(entry[0], {})
				if saved is Dictionary and saved.get(id) is Dictionary:
					entry[1][id] = (saved[id] as Dictionary).duplicate()
	else:
		_read_progress([], [], [], [])
	if trials != null and data is Dictionary and data.has("solved"):
		trials.call("restore", data["solved"])
	_open_beaten_seals()


func _read_progress(new_cleared: Array, new_looted: Array, new_beaten: Array, new_opened: Array) -> void:
	cleared = _known(new_cleared)
	looted = _known(new_looted)
	beaten = _known(new_beaten)
	opened = _known(new_opened)


func _known(ids: Array) -> Dictionary:
	var out := {}
	for key: Variant in ids:
		if Maps.CAVES.has(str(key)):
			out[str(key)] = true
	return out


## Guardião já caído implica selo aberto (mundos salvos antes dos portões).
func _open_beaten_seals() -> void:
	if trials != null:
		for id: String in beaten:
			trials.call("open_seal", id)


func reset_state() -> void:
	restore({})
	if trials != null:
		trials.call("reset_state")
	_spawned.clear()
	_spawn_day.clear()


## Marca todas as cavernas como vencidas, abre os selos rúnicos e limpa descansos.
func complete_all() -> void:
	rest.clear()
	_my_rest.clear()
	for id: String in Maps.ORDER:
		cleared[id] = true
		looted[id] = true
		if trials != null:
			trials.call("open_seal", id)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_broadcast()
		if trials != null:
			trials.call("_broadcast_state")


func send_to(peer_id: int) -> void:
	_sync_state.rpc_id(peer_id, cleared.keys(), looted.keys(), beaten.keys(), opened.keys())
	_send_rest(peer_id)
	if trials != null:
		trials.call("send_to", peer_id)


## Cada convidado recebe só o descanso do próprio personagem.
func _send_rest(peer_id: int) -> void:
	var mine := {}
	for id: String in rest:
		mine[id] = int((rest[id] as Dictionary).get(_hero(peer_id), 0))
	_sync_rest.rpc_id(peer_id, mine)


func _broadcast() -> void:
	if Online.serving:
		var director := get_parent()
		var was: int = director.get("_actor")
		for peer_id: int in (director.get("people") as Dictionary):
			if peer_id in multiplayer.get_peers():
				director.set("_actor", peer_id)
				_sync_state.rpc_id(peer_id, cleared.keys(), looted.keys(), beaten.keys(), opened.keys())
				_send_rest(peer_id)
		director.set("_actor", was)
		_open_beaten_seals()
		return
	_sync_state.rpc(cleared.keys(), looted.keys(), beaten.keys(), opened.keys())
	for peer_id: int in multiplayer.get_peers():
		_send_rest(peer_id)


@rpc("authority", "call_local", "reliable")
func _sync_state(new_cleared: Array, new_looted: Array, new_beaten: Array, new_opened: Array) -> void:
	_read_progress(new_cleared, new_looted, new_beaten, new_opened)
	_open_beaten_seals()


@rpc("authority", "call_remote", "reliable")
func _sync_rest(mine: Dictionary) -> void:
	_my_rest = mine


class CaveChest extends Node3D:
	var cave := ""
	var caves: Node

	func _ready() -> void:
		add_to_group("interactable")

	func _process(_delta: float) -> void:
		# Cobre todos os caminhos: abrir, carregar o save e a caverna se refazer.
		Props.set_chest_open(self, caves.call("chest_state", cave) == "looted")

	func distance_to(point: Vector3) -> float:
		return Vector2(point.x - global_position.x, point.z - global_position.z).length()

	func interaction_radius() -> float:
		return 2.6

	func interaction_info(_player: Node) -> Dictionary:
		match caves.call("chest_state", cave):
			"held":
				return {"kind": "loot", "priority": 1, "hold": 0.3, "text": "Trancado: derrote o guardião", "ok": false}
			"cleared":
				return {"kind": "loot", "priority": 3, "hold": 0.8, "text": "Abrir o tesouro", "ok": true}
		return {}

	@rpc("any_peer", "call_local", "reliable")
	func request_open() -> void:
		if multiplayer.is_server():
			caves.call("open_chest", cave, maxi(multiplayer.get_remote_sender_id(), 1))

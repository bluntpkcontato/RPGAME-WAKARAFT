extends Node3D
## Modo Criador: só a conta criadora (chat.is_gm) muda o mundo, e quem confere é sempre o
## anfitrião. O que muda fica em `state`, vai para todos os jogadores e para um arquivo ao lado do
## mundo salvo. A tela é scripts/ui/creator_panel.gd; as peças, scripts/world/creator_catalog.gd.
##
##  pieces  id -> {k: peça ou "copia:<chave>", p: lugar, y: giro, s: tamanho, o: pé da cópia}
##  world   chave de algo do mapa -> {gone: true} ou {o: pé, p: lugar, y: giro, s: tamanho}
##  mobs    id -> {k: bicho, p: lugar, l: nível (0 = o da região), n: quantos}
##  quiet   número do encontro (GameData.WILD_ENCOUNTERS) que não nasce mais

const Catalog = preload("res://scripts/world/creator_catalog.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const Talents = preload("res://scripts/game/talents.gd")
const LIMITS := {"pieces": 1500, "world": 1500, "mobs": 200, "quiet": 1000}
const MAX_BATCH := 60
const MAX_PACK := 6
const FAR := 4000.0
const BIGGEST := 60.0        # maior conjunto do mapa que se pega de uma vez, em metros
const LONGEST := 130.0       # um lance de muralha é uma peça só
## Partes do mapa que nunca saem inteiras.
const FIXED := ["Ground", "StarterClearing", "Frontier", "GameDirector", "Players", "SpawnPoints", "CameraRig", "Interface", "Village", "Wilds"]

signal changed
signal mode_changed(on: bool)
signal unseen_changed
## Uma mudança pedida daqui foi feita; `inverse` a desfaz.
signal done(inverse: Array, was_undo: bool)

var state := blank()
var on_here := false
var unseen_here := false      # neste computador: eu estou invisível?
var _unseen := {}             # quem está invisível, para esconder o corpo assim que ele chegar
var director: Node
var _on := {}            # servidor: quem está com o modo ligado
var _built := {}         # id da peça -> nó
var _touched := {}       # chave do mapa -> como era antes
var _packs := {}         # id do bicho -> {nodes, back}
var _shapes := {}        # lugar -> [colisões], do mapa como ele nasceu
var _spots := {}         # colisão -> lugar
var _todo: Array = []
var _save_in := -1.0
var _tick := 0.0


static func blank() -> Dictionary:
	return {"pieces": {}, "world": {}, "mobs": {}, "quiet": {}}


func _ready() -> void:
	add_to_group("creator")
	director = get_parent()
	NetworkManager.session_started.connect(_on_started)
	NetworkManager.session_ended.connect(_on_ended)
	NetworkManager.session_ending.connect(_flush)
	NetworkManager.player_left.connect(_on_left)
	NetworkManager.player_joined.connect(_on_joined)
	multiplayer.peer_connected.connect(func(peer: int) -> void:      # antes de o corpo aparecer para quem chega
		if NetworkManager.serving and not NetworkManager.hidden.is_empty():
			for other: int in NetworkManager.hidden:
				_show_unseen.rpc_id(peer, other, true))
	(func() -> void:
		get_tree().current_scene.get_node("Players").child_entered_tree.connect(_on_body)).call_deferred()


func _exit_tree() -> void:
	_flush()
	Catalog.forget()


# --- Quem pode ---------------------------------------------------------------------------

## O modo está ligado para esta pessoa? No computador de quem joga, só sabe de si mesmo.
func is_on(peer: int) -> bool:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		return _on.has(peer)
	return on_here and peer == multiplayer.get_unique_id()


func ask_mode(on: bool) -> void:
	if NetworkManager.is_session_active():
		_request_mode.rpc_id(1, on)


@rpc("any_peer", "call_local", "reliable")
func _request_mode(on: bool) -> void:
	var peer := _sender()
	if peer == 0:
		return
	if on:
		_on[peer] = true
	else:
		if NetworkManager.hidden.has(peer):      # sair do modo mostra de novo
			_set_unseen(peer, false)
		_on.erase(peer)
	director.get("chat").call("record", peer, "[modo criador %s]" % ("ligado" if on else "desligado"))
	_set_mode.rpc_id(peer, on)


@rpc("authority", "call_local", "reliable")
func _set_mode(on: bool) -> void:
	on_here = on
	mode_changed.emit(on)


## Pede para sumir da vista dos outros, ou voltar.
func ask_unseen(on: bool) -> void:
	if NetworkManager.is_session_active():
		_request_unseen.rpc_id(1, on)


@rpc("any_peer", "call_local", "reliable")
func _request_unseen(on: bool) -> void:
	var peer := _sender()
	if peer == 0 or on == NetworkManager.hidden.has(peer):
		return
	var chat: Node = director.get("chat")
	if not NetworkManager.serving:
		chat.call("tell", peer, "error", "Ficar invisível só existe no mundo online.")
		return
	if on and not _on.has(peer):
		_on[peer] = true
		_set_mode.rpc_id(peer, true)
	chat.call("record", peer, "[invisível %s]" % ("ligado" if on else "desligado"))
	_set_unseen(peer, on)


## Para os outros é como se ele tivesse saído do mundo, ou entrado agora.
func _set_unseen(peer: int, on: bool) -> void:
	var chat: Node = director.get("chat")
	var who := str(NetworkManager.get_player_info(peer).get("name", "Jogador"))
	if on:
		director.get("party").call("leave", peer)
		NetworkManager.hidden[peer] = true
		NetworkManager.hidden_accounts[NetworkManager.player_uid(peer)] = true
	else:
		NetworkManager.hidden.erase(peer)
		NetworkManager.hidden_accounts.erase(NetworkManager.player_uid(peer))
	_save_in = 1.0
	_show_unseen.rpc(peer, on)
	NetworkManager.send_roster()
	for other: int in multiplayer.get_peers():
		if other != peer:
			chat.call("tell", other, "info", "%s %s." % [who, "saiu" if on else "entrou"])


@rpc("authority", "call_local", "reliable")
func _show_unseen(peer: int, on: bool) -> void:
	if on:
		_unseen[peer] = true
	else:
		_unseen.erase(peer)
	var body := get_tree().current_scene.get_node_or_null("Players/%d" % peer)
	if body != null:
		body.call("set_unseen", on)
	if peer == multiplayer.get_unique_id():
		unseen_here = on
		unseen_changed.emit()


## O corpo chegou depois do aviso: some antes do primeiro quadro.
func _on_body(node: Node) -> void:
	if _unseen.has(int(str(node.name))):
		if not node.is_node_ready():
			await node.ready
		if _unseen.has(int(str(node.name))):
			node.call("set_unseen", true)


## Quem saiu invisível volta invisível, sem "entrou" para ninguém.
func _on_joined(peer: int, _info: Dictionary) -> void:
	if not NetworkManager.hidden.has(peer):
		return
	_on[peer] = true
	_set_mode.rpc_id(peer, true)
	_show_unseen.rpc(peer, true)


func _on_left(peer: int) -> void:
	_on.erase(peer)
	_unseen.erase(peer)


## Quem mandou o pedido, ou 0 se não é a conta criadora.
func _sender() -> int:
	if not multiplayer.is_server() or not bool(director.call("is_running")):
		return 0
	var peer := maxi(multiplayer.get_remote_sender_id(), 1)
	return peer if bool(director.get("chat").call("is_gm", peer)) else 0


# --- Pedidos -----------------------------------------------------------------------------

static func fresh_id() -> String:
	return "%x%04x" % [int(Time.get_unix_time_from_system() * 1000.0), randi() % 65536]


## changes: [[parte, chave, valor ou null], ...]
func ask(changes: Array, undo := false) -> void:
	if NetworkManager.is_session_active() and not changes.is_empty():
		_request.rpc_id(1, changes, undo)


@rpc("any_peer", "call_local", "reliable")
func _request(changes: Array, undo: bool) -> void:
	var peer := _sender()
	if peer == 0 or not _on.has(peer):
		return
	_commit(peer, changes, undo)


func _commit(peer: int, changes: Array, undo: bool) -> void:
	if changes.size() > MAX_BATCH:
		return
	var good: Array = []
	var inverse: Array = []
	for change: Variant in changes:
		if not change is Array or change.size() != 3 or not change[0] is String or not change[1] is String or not state.has(change[0]):
			continue
		var part: String = change[0]
		var key: String = change[1]
		var value: Variant = null if change[2] == null else clean(part, key, change[2])
		if change[2] != null and value == null:
			director.get("chat").call("tell", peer, "error", "Isso não pode ser mudado.")
			return
		if value != null and not state[part].has(key) and state[part].size() >= int(LIMITS[part]):
			director.get("chat").call("tell", peer, "error", "Limite de %d alcançado." % int(LIMITS[part]))
			return
		if part == "world" and resolve(key) == null:
			director.get("chat").call("tell", peer, "error", "O servidor não encontrou essa parte do mapa. Nada mudou.")
			return
		good.append([part, key, value])
		inverse.push_front([part, key, state[part].get(key)])
	if good.is_empty():
		return
	_apply.rpc(good, inverse, peer, undo)
	_save_in = 1.0


## Só passa o que tem forma e tamanho certos. null = recusado.
static func clean(part: String, key: String, raw: Variant) -> Variant:
	if key.is_empty() or key.length() > 300:
		return null
	if part == "quiet":
		return true if key.is_valid_int() and int(key) >= 0 and int(key) < GameData.WILD_ENCOUNTERS.size() else null
	if not raw is Dictionary:
		return null
	var e: Dictionary = raw
	if part == "world" and e.get("gone") == true:
		return {"gone": true}
	var out := {}
	if not _is_spot(e.get("p")):
		return null
	out["p"] = _round3(e["p"])
	if part == "mobs":
		if not GameData.ENEMIES.has(str(e.get("k", ""))):
			return null
		out["k"] = str(e["k"])
		out["l"] = clampi(int(_num(e.get("l"), 0.0)), 0, Talents.MAX_LEVEL)
		out["n"] = clampi(int(_num(e.get("n"), 1.0)), 1, MAX_PACK)
		return out
	out["y"] = snappedf(wrapf(_num(e.get("y"), 0.0), -PI, PI), 0.0001)
	out["s"] = clampf(snappedf(_num(e.get("s"), 1.0), 0.001), 0.2, 5.0)
	if part == "world" or str(e.get("k", "")).begins_with("copia:"):
		if not _is_spot(e.get("o")):
			return null
		out["o"] = _round3(e["o"])
	if part == "pieces":
		var kind := str(e.get("k", ""))
		if kind.length() > 300 or (not kind.begins_with("copia:") and Catalog.row(kind).is_empty()):
			return null
		out["k"] = kind
	return out


static func _num(value: Variant, other: float) -> float:
	return float(value) if (value is float or value is int) and is_finite(float(value)) else other


static func _is_spot(value: Variant) -> bool:
	return value is Array and value.size() == 3 and value.all(func(v: Variant) -> bool: return (v is float or v is int) and is_finite(float(v)) and absf(float(v)) < FAR)


static func _round3(p: Array) -> Array:
	return p.map(func(v: Variant) -> float: return snappedf(float(v), 0.001))


static func pack(at: Vector3) -> Array:
	return [at.x, at.y, at.z]


static func spot(p: Array) -> Vector3:
	return Vector3(p[0], p[1], p[2])


@rpc("authority", "call_local", "reliable")
func _apply(changes: Array, inverse: Array, by: int, undo: bool) -> void:
	for change: Array in changes:
		_put(change[0], change[1], change[2])
	_work(INF)
	changed.emit()
	if by == multiplayer.get_unique_id():
		done.emit(inverse, undo)


func _put(part: String, key: String, value: Variant) -> void:
	if value == null:
		state[part].erase(key)
	else:
		state[part][key] = value
	_todo.append([part, key])


# --- Bichos que já estão no mundo --------------------------------------------------------

## Tira um bicho para sempre, ou o leva para `to`. O computador só conhece o nome do nó.
func ask_mob(enemy_name: String, to := Vector3.INF) -> void:
	_request_mob.rpc_id(1, enemy_name, to)


@rpc("any_peer", "call_local", "reliable")
func _request_mob(enemy_name: String, to: Vector3) -> void:
	var peer := _sender()
	if peer == 0 or not _on.has(peer) or enemy_name.contains("/"):
		return
	var enemy := director.get("_enemies_root").get_node_or_null(enemy_name) as Node3D
	if enemy == null:
		return
	var moving := to.is_finite()
	if enemy.has_meta("creator_id"):
		var id := str(enemy.get_meta("creator_id"))
		var entry: Variant = state["mobs"].get(id)
		if entry != null and moving:
			entry = (entry as Dictionary).duplicate()
			entry["p"] = pack(to)
		_commit(peer, [["mobs", id, entry if moving else null]], false)
		return
	var wild: Dictionary = director.get("_wild_spawned")
	for i: int in wild:
		if not enemy in wild[i]["nodes"]:
			continue
		var changes: Array = [["quiet", str(i), true]]
		if moving:
			changes.append(["mobs", fresh_id(), {"k": enemy.get("kind"), "p": pack(to), "l": enemy.get("level"), "n": mini((wild[i]["nodes"] as Array).size(), MAX_PACK)}])
		_commit(peer, changes, false)
		return
	var guards: Array = []
	for camp: Array in (director.get("territories").get("_alive") as Dictionary).values():
		guards.append_array(camp)
	if enemy in guards or str(enemy.get("encounter")) in ["waystone", "cave"]:
		director.get("chat").call("tell", peer, "error", "Este é guarda de acampamento, caverna ou marco: faz parte de uma missão e fica.")
		return
	if moving:
		enemy.global_position = to
		enemy.set("roam_origin", to)
	else:
		enemy.queue_free()


func is_quiet(encounter: int) -> bool:
	return state["quiet"].has(str(encounter))


func _physics_process(delta: float) -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server() or not bool(director.call("is_running")):
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.5
	var now := Time.get_ticks_msec() / 1000.0
	for id: String in state["mobs"]:
		var entry: Dictionary = state["mobs"][id]
		var at := spot(entry["p"])
		var near := INF
		for player: Node3D in get_tree().get_nodes_in_group("players"):
			near = minf(near, player.global_position.distance_to(at))
		var row: Dictionary = _packs.get_or_add(id, {"nodes": [], "back": 0.0, "born": false})
		row["nodes"] = (row["nodes"] as Array).filter(func(n: Variant) -> bool: return is_instance_valid(n) and not n.is_queued_for_deletion() and bool(n.call("is_alive")))
		if not (row["nodes"] as Array).is_empty():
			if near > GameData.WILD_ACTIVATION_RADIUS * 2.0:      # ninguém por perto: descansa e volta inteiro
				_free_pack(id)
				_packs.erase(id)
			continue
		if row["born"]:
			row["born"] = false
			row["back"] = now + GameData.respawn_time(str(entry["k"]))
		if now < float(row["back"]) or near > GameData.WILD_ACTIVATION_RADIUS:
			continue
		row["born"] = true
		for i in int(entry["n"]):
			var step := Vector3.ZERO if i == 0 else Vector3(1.8, 0, 0).rotated(Vector3.UP, TAU * i / float(entry["n"]))
			# "gm": a morte deste não abre baú de caverna
			var enemy: Node3D = director.call("_spawn_creature", str(entry["k"]), at + step, "", "gm", int(entry["l"]))
			enemy.set_meta("creator_id", id)
			(row["nodes"] as Array).append(enemy)


func _free_pack(id: String) -> void:
	for enemy: Variant in _packs.get(id, {}).get("nodes", []):
		if is_instance_valid(enemy):
			(enemy as Node).queue_free()


# --- Fazer aparecer ----------------------------------------------------------------------

func _process(delta: float) -> void:
	if not _todo.is_empty():
		_work(6000.0)      # quem entra num mundo cheio de peças monta aos poucos
	if _save_in > 0.0:
		_save_in = maxf(_save_in - delta, 0.0)      # negativo quer dizer nada a gravar
		if _save_in == 0.0:
			_flush()


func _work(budget: float) -> void:
	var start := Time.get_ticks_usec()
	while not _todo.is_empty() and Time.get_ticks_usec() - start < budget:
		var job: Array = _todo.pop_front()
		var value: Variant = state[job[0]].get(job[1])
		match str(job[0]):
			"pieces": _show_piece(job[1], value)
			"world": _edit(job[1], value)
			"mobs":
				_free_pack(job[1])
				_packs.erase(job[1])
			"quiet":
				if value != null and multiplayer.is_server():
					_silence(int(job[1]))


func _silence(i: int) -> void:
	var wild: Dictionary = director.get("_wild_spawned")
	if not wild.has(i):
		return
	var nodes: Array = wild[i]["nodes"]
	director.set("_wild_spawn_queue", (director.get("_wild_spawn_queue") as Array).filter(func(job: Dictionary) -> bool: return not is_same(job["bucket"], nodes)))
	for enemy: Variant in nodes:
		if is_instance_valid(enemy):
			(enemy as Node).queue_free()
	wild.erase(i)


func _show_piece(id: String, value: Variant) -> void:
	if is_instance_valid(_built.get(id)):
		(_built[id] as Node).queue_free()
	_built.erase(id)
	if value == null:
		return
	var node := make(value)
	if node == null:
		push_warning("Modo Criador: peça %s não montou (%s)" % [id, value["k"]])
		return
	node.set_meta("creator_piece", id)
	add_child(node)
	node.global_transform = frame_of(value)
	_built[id] = node


## O nó de uma peça, na origem e ainda fora da árvore.
func make(value: Dictionary) -> Node3D:
	var kind := str(value["k"])
	if not kind.begins_with("copia:"):
		return Catalog.build(kind, self)
	var source := resolve(kind.trim_prefix("copia:")) as Node3D
	if source == null:
		return null
	var root := Node3D.new()
	var twin := source.duplicate(0) as Node3D      # sem roteiro, sinal nem grupo: só a forma
	if twin == null:
		return null
	for extra: Node in twin.find_children("*", "", true, false):
		if is_instance_valid(extra) and (extra is Label3D or extra is Area3D or extra is AudioStreamPlayer3D or extra is MultiplayerSynchronizer):
			extra.free()
	twin.visible = true
	twin.process_mode = Node.PROCESS_MODE_INHERIT
	var home: Transform3D = _touched[kind.trim_prefix("copia:")]["frame"] if _touched.has(kind.trim_prefix("copia:")) else source.global_transform
	twin.transform = Transform3D(Basis.IDENTITY, -spot(value["o"])) * home
	root.add_child(twin)
	return root


static func frame_of(value: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, float(value.get("y", 0.0))).scaled(Vector3.ONE * float(value.get("s", 1.0))), spot(value["p"]))


func node_of(id: String) -> Node3D:
	return _built.get(id) as Node3D if is_instance_valid(_built.get(id)) else null


# --- O que já estava no mapa -------------------------------------------------------------
# Chaves iguais em todos os computadores:  n:<caminho com nome fixo>
#   f:<lugar da colisão>|<ordem>|<quantos pais acima>     w:<árvore ou pedra do mato>

func _scene() -> Node:
	return get_tree().current_scene


func _map_shapes() -> void:
	if not _spots.is_empty():
		return
	for shape: CollisionShape3D in _scene().find_children("*", "CollisionShape3D", true, false):
		if is_ancestor_of(shape) or shape.has_meta("wild_key") or not shape.get_parent() is StaticBody3D or shape.get_parent() is AnimatableBody3D:
			continue
		var at := shape.global_position
		var key := "%.2f,%.2f,%.2f" % [at.x + 0.001, at.y + 0.001, at.z + 0.001]
		_spots[shape] = key
		(_shapes.get_or_add(key, []) as Array).append(shape)


func resolve(key: String) -> Variant:
	if key.begins_with("w:"):
		var wilds := get_tree().get_first_node_in_group("wilds")
		return wilds if wilds != null and (wilds.get("_harvestables") as Dictionary).has(key.substr(2)) else null
	var node: Node = null
	if key.begins_with("n:"):
		node = _scene().get_node_or_null(key.substr(2))
	elif key.begins_with("f:"):
		_map_shapes()
		var bits := key.substr(2).split("|")
		if bits.size() == 3:
			var same: Array = _shapes.get(bits[0], [])
			var i := int(bits[1])
			if i >= 0 and i < same.size() and is_instance_valid(same[i]):
				node = same[i]
				for step in clampi(int(bits[2]), 0, 12):
					node = node.get_parent() if node != null else null
	return node if node is Node3D and may_touch(node) else null


## O chão, os jogadores e as partes grandes do mapa ficam onde estão.
func may_touch(node: Node) -> bool:
	var scene := _scene()
	if node == scene or not scene.is_ancestor_of(node) or str(node.name) in FIXED or node == self or is_ancestor_of(node):
		return false
	if node.is_ancestor_of(self) or node.is_in_group("players") or node.is_in_group("enemies"):
		return false
	for body: Node in [node] + node.find_children("*", "StaticBody3D", true, false):
		if WorldTerrain.is_relief(body):
			return false
	return true


func key_of(unit: Node3D, collider: Node) -> String:
	var path := str(_scene().get_path_to(unit))
	if not path.contains("@"):
		return "n:" + path
	_map_shapes()
	for shape: Node in collider.find_children("*", "CollisionShape3D", true, false):
		if not _spots.has(shape):
			continue
		var up := 0
		var node := shape
		while node != null and node != unit:
			node = node.get_parent()
			up += 1
		if node == unit:
			return "f:%s|%d|%d" % [_spots[shape], (_shapes[_spots[shape]] as Array).find(shape), up]
	return ""


## Do pedaço clicado até o conjunto maior que ainda dá para pegar.
func chain(collider: Node) -> Array[Node3D]:
	var found: Array[Node3D] = []
	var node := collider as Node3D
	var last := Vector3.ZERO
	while node != null and may_touch(node):
		var size := Catalog.bounds(node, true).size
		var wide := maxf(size.x, size.z)
		if wide > (LONGEST if found.is_empty() else BIGGEST):
			break
		if size.length() > 0.05 and not size.is_equal_approx(last):
			found.append(node)
			last = size
		node = node.get_parent() as Node3D
	return found


func _edit(key: String, value: Variant) -> void:
	_map_shapes()      # antes da primeira mudança: as chaves falam do mapa original
	if key.begins_with("w:"):
		var wilds := get_tree().get_first_node_in_group("wilds")
		if wilds != null:
			wilds.call("creator_hide", key.substr(2), value != null)
			if value != null:
				_touched[key] = {}
			else:
				_touched.erase(key)
		return
	var node := resolve(key) as Node3D
	if node == null:
		push_warning("Modo Criador: parte do mapa não encontrada (%s)" % key)
		return
	if not _touched.has(key):
		if value == null:
			return
		_touched[key] = {"frame": node.global_transform, "seen": node.visible, "mode": node.process_mode, "groups": []}
	var was: Dictionary = _touched[key]
	node.visible = was["seen"]
	node.process_mode = was["mode"]
	node.global_transform = was["frame"]
	for pair: Array in was["groups"]:
		if is_instance_valid(pair[0]):
			(pair[0] as Node).add_to_group(pair[1])
	was["groups"] = []
	if value == null:
		_touched.erase(key)
	elif value.get("gone", false):
		node.visible = false
		node.process_mode = Node.PROCESS_MODE_DISABLED      # tira também a colisão
		for part: Node in [node] + node.find_children("*", "", true, false):
			if part.is_in_group("interactable"):      # o que não se vê não se usa
				part.remove_from_group("interactable")
				was["groups"].append([part, "interactable"])
	else:
		node.global_transform = frame_of(value) * Transform3D(Basis.IDENTITY, -spot(value["o"])) * (was["frame"] as Transform3D)


# --- Partida e arquivo -------------------------------------------------------------------

func file_path() -> String:
	return str(director.get("save_path")).get_basename() + ".criador.json"


func _on_started(is_host: bool) -> void:
	_clear()
	if not is_host:
		return
	var saved := _read(file_path())
	if saved.is_empty():
		saved = _read(file_path() + ".bak")
	var accounts: Variant = saved.get("unseen")
	NetworkManager.hidden_accounts = accounts if accounts is Dictionary else {}
	for part: String in state:
		var rows: Variant = saved.get(part)
		if rows is Dictionary:
			for key: String in rows:
				var value: Variant = clean(part, key, rows[key])
				if value != null:
					_put(part, key, value)
	_work.call_deferred(INF)


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return raw if raw is Dictionary else {}


func _flush() -> void:
	if _save_in < 0.0:
		return
	_save_in = -1.0
	var path := file_path()
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		push_error("Modo Criador: não gravou %s" % path)
		director.call("tell", "warning", "As construções não foram salvas! / Builds were not saved!")
		return
	file.store_string(JSON.stringify(state.merged({"unseen": NetworkManager.hidden_accounts})))
	file.close()
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(path, path + ".bak")
	DirAccess.rename_absolute(path + ".tmp", path)


## Quem acabou de entrar recebe tudo de uma vez.
func send_to(peer: int) -> void:
	if state.values().any(func(rows: Dictionary) -> bool: return not rows.is_empty()):
		_sync.rpc_id(peer, JSON.stringify(state).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))


@rpc("authority", "call_remote", "reliable")
func _sync(data: PackedByteArray) -> void:
	var raw: Variant = JSON.parse_string(data.decompress_dynamic(16 * 1024 * 1024, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
	if not raw is Dictionary:
		return
	for part: String in state:
		for key: String in raw.get(part, {}):
			_put(part, key, raw[part][key])
	changed.emit()


func _on_ended(_reason: String) -> void:
	_on.clear()
	_unseen.clear()
	NetworkManager.hidden.clear()
	unseen_here = false
	unseen_changed.emit()
	if on_here:
		_set_mode(false)
	_clear()


## Devolve o mapa a como ele nasceu.
func _clear() -> void:
	_todo.clear()
	for key: String in _touched.keys():
		_edit(key, null)
	for node: Variant in _built.values():
		if is_instance_valid(node):
			(node as Node).queue_free()
	_built.clear()
	_packs.clear()
	state = blank()
	_save_in = -1.0
	changed.emit()

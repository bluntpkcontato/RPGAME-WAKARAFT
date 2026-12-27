extends Node
## Munição do Patrulheiro de duas armas de mão. Filho do GameDirector com o nome "Sidearms" em
## todas as máquinas: o servidor conta os tiros e a recarga; o dono só mostra (ammo_ring.gd).

const GameData = preload("res://scripts/game/game_data.gd")
## Folga da rede ao conferir em que ponto da recarga o dono apertou o botão.
const SNAP_SLACK := 0.35

var director: Node
var _time := 0.0
var _state := {}      # peer -> {"gun", "n", "max", "hot", "start" (-1 = não recarrega), "tried",
                      #          "rest": até quando a recarga sozinha espera (durante o giro)}


func _physics_process(delta: float) -> void:
	if director == null or not multiplayer.has_multiplayer_peer() or not multiplayer.is_server() or not director.running:
		return
	_time += delta
	for player: Node in get_tree().get_nodes_in_group("players"):
		var peer := int(player.call("peer_id"))
		if str(director.call("style_of_player", player)) != "guns":
			_state.erase(peer)
			continue
		var gun := GameData.gun_kind(str(director.call("equipped_item", peer, "weapon")))
		if not _state.has(peer) or _state[peer]["gun"] != gun:
			var full := int(GameData.GUNS[gun]["ammo"])
			_state[peer] = {"gun": gun, "n": full, "max": full, "hot": 0, "start": -1.0, "tried": false, "rest": 0.0}
			_send(player, true)
		var state: Dictionary = _state[peer]
		if float(state["start"]) >= 0.0 and _time - float(state["start"]) >= GameData.RELOAD_SECONDS:
			fill(player)
		elif int(state["n"]) <= 0 and float(state["start"]) < 0.0 and _time >= float(state["rest"]) and player.call("is_alive"):
			start_reload(player)


func ammo_of(peer: int) -> int:
	return int((_state.get(peer, {}) as Dictionary).get("n", 0))


func is_reloading(peer: int) -> bool:
	return float((_state.get(peer, {}) as Dictionary).get("start", -1.0)) >= 0.0


## Gasta um tiro: 0 = não há, 1 = comum, 2 = carregado (+30%).
func take(player: Node3D) -> int:
	var state: Dictionary = _state.get(int(player.call("peer_id")), {})
	if state.is_empty() or int(state["n"]) <= 0 or float(state["start"]) >= 0.0:
		return 0
	state["n"] = int(state["n"]) - 1
	var hot := int(state["hot"]) > 0
	state["hot"] = maxi(int(state["hot"]) - 1, 0)
	_send(player, false)
	return 2 if hot else 1


## Gasta tudo (Giro da Morte) e devolve quantos tiros havia; só recarrega depois de `busy` segundos.
func take_all(player: Node3D, busy: float) -> int:
	var state: Dictionary = _state.get(int(player.call("peer_id")), {})
	if state.is_empty():
		return 0
	var had := int(state["n"])
	state["n"] = 0
	state["hot"] = 0
	state["start"] = -1.0
	state["rest"] = _time + busy
	_send(player, true)
	return had


func start_reload(player: Node3D) -> void:
	var state: Dictionary = _state.get(int(player.call("peer_id")), {})
	if state.is_empty() or float(state["start"]) >= 0.0 or int(state["n"]) >= int(state["max"]):
		return
	state["start"] = _time
	state["tried"] = false
	player.rpc("_rpc_reload", GameData.RELOAD_SECONDS)


## Enche tudo; `hot` = quantos dos próximos tiros saem carregados.
func fill(player: Node3D, hot := 0) -> void:
	var state: Dictionary = _state.get(int(player.call("peer_id")), {})
	if state.is_empty():
		return
	state["n"] = state["max"]
	state["hot"] = maxi(int(state["hot"]), hot)
	state["start"] = -1.0
	_send(player, true)


## Rolar devolve alguns tiros e larga a recarga pela metade.
func on_roll(player: Node3D) -> void:
	var state: Dictionary = _state.get(int(player.call("peer_id")), {})
	if state.is_empty():
		return
	state["n"] = mini(int(state["n"]) + GameData.ROLL_AMMO, int(state["max"]))
	state["start"] = -1.0
	_send(player, true)


## `refill`: a conta subiu ou zerou por decisão do servidor. Sem ele o dono só aceita baixar,
## porque já descontou na tela tiros que ainda estão a caminho.
func _send(player: Node3D, refill: bool) -> void:
	var state: Dictionary = _state[int(player.call("peer_id"))]
	player.rpc_id(player.get_multiplayer_authority(), "_rpc_ammo", int(state["n"]), int(state["max"]), int(state["hot"]), refill)


## O dono apertou o botão direito. `at` = em que ponto da recarga (0 a 1), -1 se não recarregava.
@rpc("any_peer", "call_local", "reliable")
func request_reload(at: float) -> void:
	if not multiplayer.is_server() or director == null or not director.running or not is_finite(at):
		return
	var player: Node3D = director.player_for_peer(multiplayer.get_remote_sender_id())
	if player == null or not player.call("is_alive"):
		return
	var state: Dictionary = _state.get(int(player.call("peer_id")), {})
	if state.is_empty():
		return
	if float(state["start"]) < 0.0:
		if at < 0.0:
			if int(state["n"]) >= int(state["max"]):
				_send(player, true)      # a conta do dono se perdeu: acerta
			start_reload(player)
		return
	if at < 0.0 or bool(state["tried"]):
		return
	state["tried"] = true
	var done := (_time - float(state["start"])) / GameData.RELOAD_SECONDS
	if at >= GameData.RELOAD_ZONE[0] and at <= GameData.RELOAD_ZONE[1] and absf(done - at) <= SNAP_SLACK:
		fill(player, GameData.HOT_SHOTS)
		player.rpc("_rpc_reload_snap")

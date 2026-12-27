extends Node
## Grupo de jogadores do mundo online. O servidor guarda quem está com quem; cada computador
## só sabe do próprio grupo. O grupo divide XP, missões e ouro dos abates, e os monstros que
## ele enfrenta ficam mais fortes a cada membro por perto (enemy.gd, _join_fight).

const MOST := 5
const INVITE_REACH := 9.0        # tecla Y chama quem está perto
const INVITE_MS := 30000

signal changed

## Neste computador: os outros membros e o convite que espera resposta.
var mates: Array = []
var invited_by := ""

# Só no servidor.
var _groups: Array[Array] = []   # o primeiro de cada grupo é o líder
var _invites := {}               # convidado -> {"from": peer, "until": ms}

@onready var director: Node = get_parent()


func _ready() -> void:
	NetworkManager.player_left.connect(_on_left)
	NetworkManager.session_ended.connect(_on_ended)


func _on_ended(_reason: String) -> void:
	_groups.clear()
	_invites.clear()
	mates = []
	invited_by = ""
	changed.emit()


func _on_left(peer: int) -> void:
	if NetworkManager.serving:
		_invites.erase(peer)
		leave(peer, true)


## Todos do grupo de `peer`, com ele junto; sozinho, só ele.
func group_of(peer: int) -> Array:
	for group: Array in _groups:
		if peer in group:
			return group
	return [peer]


## O grupo de `peer` que está perto de `at`; quem pergunta sempre conta.
func near(peer: int, at: Vector3, radius: float) -> Array:
	return group_of(peer).filter(func(other: int) -> bool:
		if other == peer:
			return true
		var body: Node3D = director.call("player_for_peer", other)
		return body != null and body.global_position.distance_to(at) <= radius)


## Todas as respostas abaixo são {"ok": bool, "text": String} para quem pediu.
func invite(peer: int, other: int) -> Dictionary:
	var group := group_of(peer)
	if other == peer:
		return _no("Você já está com você mesmo.")
	if other in group:
		return _no("%s já está no seu grupo." % _name(other))
	if group.size() > 1 and group[0] != peer:
		return _no("Só o líder (%s) chama gente." % _name(group[0]))
	if group.size() >= MOST:
		return _no("O grupo está cheio (%d)." % MOST)
	if group_of(other).size() > 1:
		return _no("%s já está em outro grupo." % _name(other))
	var waiting: Dictionary = _invites.get(other, {})
	if not waiting.is_empty() and int(waiting["until"]) > Time.get_ticks_msec():
		return _no("%s já tem um convite esperando resposta." % _name(other))
	_invites[other] = {"from": peer, "until": Time.get_ticks_msec() + INVITE_MS}
	_rpc_invite.rpc_id(other, _name(peer))
	return {"ok": true, "text": "Convite enviado para %s." % _name(other)}


func answer(peer: int, yes: bool) -> Dictionary:
	var waiting: Dictionary = _invites.get(peer, {})
	_invites.erase(peer)
	if peer in multiplayer.get_peers():
		_rpc_invite.rpc_id(peer, "")
	if waiting.is_empty() or int(waiting["until"]) < Time.get_ticks_msec() or not NetworkManager.players.has(int(waiting["from"])):
		return _no("Nenhum convite esperando.")
	var from := int(waiting["from"])
	if not yes:
		_say(from, "%s não quis entrar no grupo." % _name(peer))
		return {"ok": true, "text": "Convite recusado."}
	if group_of(peer).size() > 1:
		return _no("Você já está em um grupo. /sairgrupo primeiro.")
	var group := group_of(from)
	if group.size() >= MOST:
		return _no("O grupo já está cheio.")
	if group.size() == 1:
		group = [from]
		_groups.append(group)
	group.append(peer)
	for other: int in group:
		if other != peer:
			_say(other, "%s entrou no grupo. Os monstros ficam mais fortes!" % _name(peer))
	_publish(group)
	return {"ok": true, "text": "Você entrou no grupo de %s. Os monstros ficam mais fortes!" % _name(group[0])}


func leave(peer: int, gone := false) -> Dictionary:
	var group := group_of(peer)
	if group.size() <= 1:
		return _no("Você não está em um grupo.")
	group.erase(peer)
	for other: int in group:
		_say(other, "%s saiu do grupo." % _name(peer))
	if group.size() <= 1:
		_groups.erase(group)
	_publish(group)
	if not gone:
		_publish([peer])
	return {"ok": true, "text": "Você saiu do grupo."}


func _publish(group: Array) -> void:
	for peer: int in group:
		if peer in multiplayer.get_peers():
			_rpc_mates.rpc_id(peer, group.filter(func(other: int) -> bool: return other != peer))


func _no(text: String) -> Dictionary:
	return {"ok": false, "text": text}


func _say(peer: int, text: String) -> void:
	director.get("chat").call("tell", peer, "info", text)


func _name(peer: int) -> String:
	return str(NetworkManager.get_player_info(peer).get("name", "Jogador"))


@rpc("authority", "call_remote", "reliable")
func _rpc_mates(others: Array) -> void:
	mates = others
	changed.emit()


@rpc("authority", "call_remote", "reliable")
func _rpc_invite(from: String) -> void:
	invited_by = from
	changed.emit()
	if not from.is_empty():
		await get_tree().create_timer(INVITE_MS / 1000.0).timeout
		if invited_by == from:
			invited_by = ""
			changed.emit()


## Tecla Y: aceita o convite que espera; sem convite, chama o jogador mais perto.
func press() -> void:
	if not NetworkManager.mmo or not NetworkManager.is_session_active():
		return
	if not invited_by.is_empty():
		director.get("chat").call("send", "/aceitar")
		return
	var other := closest()
	director.get("chat").call("send", "/convidar " + str(other.get("display_name")) if other != null else "/grupo")


## Neste computador: o jogador de fora do grupo mais perto, para o aviso e a tecla Y.
func closest() -> Node3D:
	var own: Node3D = director.get("chat").call("own_player")
	var best: Node3D = null
	if own == null or mates.size() >= MOST - 1:
		return null
	for player: Node3D in get_tree().get_nodes_in_group("players"):
		if player == own or int(player.call("peer_id")) in mates:
			continue
		var gap := player.global_position.distance_to(own.global_position)
		if gap < INVITE_REACH and (best == null or gap < best.global_position.distance_to(own.global_position)):
			best = player
	return best

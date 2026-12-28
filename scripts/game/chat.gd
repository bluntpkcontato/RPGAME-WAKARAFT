extends Node
## Conversa da sala e porta de entrada dos comandos (/). Todo texto passa pelo
## anfitrião, que confere quem mandou, o tamanho e o ritmo. Os comandos ficam em
## gm_commands.gd e só rodam no anfitrião.

const GmAccess = preload("res://scripts/game/gm_access.gd")
const GmCommands = preload("res://scripts/game/gm_commands.gd")

const MAX_LENGTH := 200
## No máximo BURST mensagens a cada WINDOW_MS.
const BURST := 6
const WINDOW_MS := 5000

## kind: "say" (fala), "info" (aviso), "ok" (comando feito) ou "error".
signal line_added(kind: String, who: String, slot: int, text: String)
signal gm_changed(on: bool)

## Este computador pode usar comandos de GM (só para a interface; quem confere é o anfitrião).
var gm_here := false
var log_path := "user://gm_registro.txt"
var _commands: RefCounted
var _recent := {}      # peer -> horas das últimas mensagens
var _names := {}       # peer -> nome, para avisar a saída


func _ready() -> void:
	add_to_group("chat")
	_commands = GmCommands.new(self, get_parent())
	NetworkManager.player_joined.connect(_on_joined)
	NetworkManager.player_left.connect(_on_left)
	NetworkManager.session_ended.connect(_on_ended)


func is_gm(peer: int) -> bool:
	if NetworkManager.serving:
		return GmAccess.has(NetworkManager.player_uid(peer))
	return peer == 1 and OS.has_feature("editor")      # sala comum no jogo exportado: ninguém


## Envia o que foi digitado neste computador.
func send(text: String) -> void:
	text = clean(text)
	if not text.is_empty() and NetworkManager.is_session_active():
		_submit.rpc_id(1, text)


static func clean(raw: String) -> String:
	var out := ""
	for i in mini(raw.length(), MAX_LENGTH):
		var code := raw.unicode_at(i)
		# quebras de linha, controles e marcas que invertem o texto ficam de fora
		if code < 32 or code == 127 or (code >= 0x200B and code <= 0x200F) or (code >= 0x2028 and code <= 0x202E) or (code >= 0x2066 and code <= 0x2069):
			out += " "
		else:
			out += raw[i]
	return out.strip_edges()


@rpc("any_peer", "call_local", "reliable")
func _submit(raw: String) -> void:
	if not multiplayer.is_server() or not bool(get_parent().call("is_running")):
		return
	var peer := maxi(multiplayer.get_remote_sender_id(), 1)
	var info := NetworkManager.get_player_info(peer)
	var text := clean(raw)
	if info.is_empty() or text.is_empty():
		return
	var now := Time.get_ticks_msec()
	var times: Array = (_recent.get(peer, []) as Array).filter(func(t: int) -> bool: return now - t < WINDOW_MS)
	if times.size() >= BURST:
		tell(peer, "error", "Calma! Espere uns segundos para escrever de novo.")
		return
	times.append(now)
	_recent[peer] = times
	if text.begins_with("/"):
		_commands.call("run", peer, text)
	elif NetworkManager.hidden.has(peer):
		tell(peer, "error", "Você está invisível: falar mostraria seu nome. Use /aviso para falar sem nome.")
	else:
		_line.rpc("say", clean(str(info.get("name", "Jogador"))), int(info.get("slot", 0)), text)


## Resposta só para um jogador.
func tell(peer: int, kind: String, text: String) -> void:
	if peer == 1 or peer in multiplayer.get_peers():
		_line.rpc_id(peer, kind, "", 0, text)


func tell_all(kind: String, text: String) -> void:
	_line.rpc(kind, "", 0, text)


@rpc("authority", "call_local", "reliable")
func _line(kind: String, who: String, slot: int, text: String) -> void:
	line_added.emit(kind, who, slot, text)


## Diz ao computador do jogador se ele é GM, para o Tab e a ajuda.
func refresh_gm(peer: int) -> void:
	_set_gm.rpc_id(peer, is_gm(peer))


@rpc("authority", "call_local", "reliable")
func _set_gm(on: bool) -> void:
	gm_here = on
	gm_changed.emit(on)


## Guarda quem usou cada comando.
func record(peer: int, text: String) -> void:
	var file := FileAccess.open(log_path, FileAccess.READ_WRITE if FileAccess.file_exists(log_path) else FileAccess.WRITE)
	if file == null:
		push_warning("Registro de GM não abriu: %s" % log_path)
		return
	file.seek_end()
	file.store_line("%s  %s  %s" % [Time.get_datetime_string_from_system(false, true), clean(str(NetworkManager.get_player_info(peer).get("name", "?"))), text])


func _on_joined(peer: int, info: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	_names[peer] = clean(str(info.get("name", "Jogador")))
	refresh_gm(peer)
	if peer == 1:
		tell(1, "info", "U ou Enter abre a conversa. /ajuda mostra os comandos.")
	elif not NetworkManager.hidden.has(peer):
		tell_all("info", "%s entrou." % _names[peer])
	if is_gm(peer):
		tell(peer, "ok", "Conta criadora: F10 abre o Modo Criador, F9 voa e F4 deixa invisível.")


func _on_left(peer: int) -> void:
	var who := str(_names.get(peer, "Jogador"))
	var unseen: bool = NetworkManager.hidden.has(peer)
	_names.erase(peer)
	_recent.erase(peer)
	_commands.call("forget", peer)
	# O aviso sai depois que a rede tira quem caiu da lista.
	(func() -> void:
		if not unseen and NetworkManager.is_session_active() and multiplayer.is_server():
			tell_all("info", "%s saiu." % who)).call_deferred()


func _on_ended(_reason: String) -> void:
	_names.clear()
	_recent.clear()
	_commands.call("forget_all")
	_set_gm(false)


# --- O que os comandos pedem ao computador de cada jogador -------------------------

func own_player() -> Node3D:
	for player: Node in get_tree().get_nodes_in_group("players"):
		if player.is_multiplayer_authority():
			return player as Node3D
	return null


@rpc("authority", "call_local", "reliable")
func arrive(at: Vector3) -> void:
	var player := own_player()
	if player != null:
		player.call("dismount")
		get_parent().get("caves").call("place", player, at)


@rpc("authority", "call_local", "reliable")
func set_immortal(on: bool) -> void:
	var player := own_player()
	if player != null:
		player.set("immortal", on)


@rpc("authority", "call_local", "reliable")
func restore() -> void:
	var player := own_player()
	if player != null:
		if player.get("downed"):
			player.call("revive")
		player.set("health", player.get("max_health"))
		player.set("mana", player.get("max_mana"))


@rpc("authority", "call_remote", "reliable")
func kicked() -> void:
	NetworkManager.leave_game("Você foi expulso da sala.")

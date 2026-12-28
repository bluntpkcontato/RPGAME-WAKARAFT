extends Node

const WorldBuild = preload("res://scripts/core/world_build.gd")
const CharacterCatalog = preload("res://scripts/player/character_catalog.gd")
const GmAccess = preload("res://scripts/game/gm_access.gd")
const DEFAULT_PORT: int = 7000
const MAX_PLAYERS: int = 4
const AccountStore = preload("res://scripts/game/account_store.gd")

# --- Mundo online (scripts/multiplayer/online_server.gd atende as contas) --------------
## Quantas pessoas cabem no mundo ao mesmo tempo.
const ONLINE_CAPACITY := 24
## Jogo e servidor só conversam se este número for igual: suba a cada beta incompatível.
const PROTOCOL := 2
## Tudo do servidor fica aqui, longe das contas e dos mundos deste computador.
const SERVER_DIR := "user://servidor"
## Each computer keeps one random id, so a world can recognize the player
## behind a character even after a rename. Only the host ever sees it.
const PLAYER_ID_PATH := "user://player_id.cfg"

signal session_started(is_host: bool)
## Emitted while the connection is still open, right before leaving: the host
## saves the world here.
signal session_ending
signal session_ended(reason: String)
signal connection_failed(reason: String)
signal player_joined(peer_id: int, info: Dictionary)
signal player_left(peer_id: int)
signal players_changed(players: Dictionary)

var players: Dictionary = {}
## Servidor online: quem está invisível (Modo Criador). A lista enviada aos outros não o traz.
var hidden := {}
var hidden_accounts := {}     # contas que já entram invisíveis
var local_player_name: String = "Aventureiro"
var _local_character: Dictionary = {}
var current_port: int = DEFAULT_PORT
var _is_session_active: bool = false
var _player_uids: Dictionary = {} # host only: {peer_id: uid}
var _local_uid := ""

## O jogo entra num servidor em vez de abrir a própria sala. Jogo exportado: sempre.
## No editor e nos testes, só com `-- --online`; `-- --solo` desliga.
var online := false
## Este processo é o servidor (`-- --servidor`).
var dedicated := false
## Sessão atual é do mundo online (no servidor e no jogo).
var mmo := false:
	set(value):
		mmo = value
		preload("res://scripts/multiplayer/online_state.gd").mmo = value
## Sou o servidor do mundo online, no ar.
var serving := false:
	set(value):
		serving = value
		preload("res://scripts/multiplayer/online_state.gd").serving = value
var server_address := "127.0.0.1"
var server_port := DEFAULT_PORT
var _user := ""
var _secret := ""          # resumo da senha: a senha digitada nunca sai deste computador
var _enter_class := ""
var _refusal := ""
var _desk: RefCounted      # contas (só no servidor)


func _ready() -> void:
	var flags := OS.get_cmdline_user_args()
	dedicated = flags.has("--servidor")
	online = not dedicated and not flags.has("--solo") and (flags.has("--online") or not OS.has_feature("editor"))
	var api := multiplayer as SceneMultiplayer
	api.peer_authenticating.connect(_on_authenticating)
	api.peer_authentication_failed.connect(_on_authentication_failed)
	if dedicated:
		_open_world.call_deferred()
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func is_session_active() -> bool:
	return _is_session_active


## Última coisa ao fechar o jogo (a cena já saiu e tudo já foi salvo). O Godot 4.7 exportado para
## Windows cai enquanto desmonta o desenho 3D; aqui o processo termina antes dessa parte.
func _exit_tree() -> void:
	if OS.has_feature("editor") or not OS.has_feature("windows"):
		return
	var peer := multiplayer.multiplayer_peer
	if peer != null and not (peer is OfflineMultiplayerPeer):
		peer.poll()       # manda o que ainda estava na fila
		peer.close()      # e avisa o outro lado que saiu
	OS.kill(OS.get_process_id())


# --- Servidor do mundo online ------------------------------------------------------------

func capacity() -> int:
	return ONLINE_CAPACITY if mmo else MAX_PLAYERS


func _open_world() -> void:
	while get_tree().get_first_node_in_group("director") == null:
		await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout    # o cenário termina de se montar
	Engine.max_fps = 60      # sem tela não há vsync: sem teto, comeria um núcleo inteiro à toa
	var err := start_server()
	if err != OK:
		printerr("O servidor não abriu: %s. Já existe outro aberto nesta porta?" % error_string(err))
		get_tree().quit(1)


func start_server() -> Error:
	_desk = load("res://scripts/multiplayer/online_server.gd").new()
	_desk.call("setup", self)
	var port := int(_desk.get("port"))
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, ONLINE_CAPACITY + 16)   # folga para quem está só entrando na conta
	if err != OK:
		return err
	err = peer.host.dtls_server_setup(_desk.call("tls"))
	if err != OK:
		return err
	var api := multiplayer as SceneMultiplayer
	api.auth_callback = _on_auth_at_server
	api.auth_timeout = AUTH_SECONDS
	multiplayer.multiplayer_peer = peer
	current_port = port
	mmo = true
	serving = true
	players.clear()
	_player_uids.clear()
	_is_session_active = true
	var director := get_tree().get_first_node_in_group("director")
	director.set("save_path", SERVER_DIR + "/mundo.save")
	director.set("account_save_dir", SERVER_DIR + "/contas")
	director.set("character_save_dir", SERVER_DIR + "/avulsos")
	director.get("chat").set("log_path", SERVER_DIR + "/gm_registro.txt")
	_desk.call("apply_gms")
	director.call("prepare_saved_world")
	session_started.emit(true)
	print("Ecos do Ermo: servidor no ar na porta %d (UDP), versão %s, até %d jogadores." % [port, version(), ONLINE_CAPACITY])
	print("Dados em: ", ProjectSettings.globalize_path(SERVER_DIR))
	_watch_stop_file(director)
	return OK


## Desligar com calma: quem cuida do servidor cria o arquivo "desligar" na pasta de dados; o mundo e
## os personagens são salvos antes de fechar.
func _watch_stop_file(director: Node) -> void:
	var path := SERVER_DIR + "/desligar"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	while serving:
		await get_tree().create_timer(1.0).timeout
		if not FileAccess.file_exists(path):
			continue
		DirAccess.remove_absolute(path)
		director.call("_autosave")      # personagens e mundo
		print("Desligando: %s" % ("FALHOU ao salvar o mundo!" if director.get("_save_warned") else "tudo salvo."))
		get_tree().quit()
		return


static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "dev"))


## Servidor: chegou um pedido de quem ainda não entrou no mundo.
func _on_auth_at_server(peer_id: int, data: PackedByteArray) -> void:
	var api := multiplayer as SceneMultiplayer
	var answer: Dictionary = _desk.call("answer", peer_id, data)
	api.send_auth(peer_id, var_to_bytes(answer))
	if answer.get("enter", false):
		api.complete_auth(peer_id)


# --- Conta e entrada (no jogo) -----------------------------------------------------------

## O servidor nunca vê a senha: recebe um resumo dela.
static func secret_of(user: String, password: String) -> String:
	return ("ecos-do-ermo:%s:%s" % [AccountStore.slug(user), password]).sha256_text()


func set_login(user: String, password: String) -> void:
	_user = user.strip_edges()
	_secret = secret_of(user, password)


func forget_login() -> void:
	_user = ""
	_secret = ""


## Um pedido de conta ("login", "register", "create", "delete"): conecta, pergunta e desliga.
func ask(op: String, extra := {}) -> Dictionary:
	var answer := {}
	for attempt in TRIES:
		answer = await _ask_once(op, extra)
		if not answer.has("unreached"):
			break
	answer.erase("unreached")
	return answer


func _ask_once(op: String, extra: Dictionary) -> Dictionary:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(server_address, server_port) != OK \
			or peer.host.dtls_client_setup(server_address, TLSOptions.client_unsafe()) != OK:
		return {"ok": false, "error": "Endereço do servidor inválido. / Invalid server address."}
	var api := SceneMultiplayer.new()
	var got := []
	var question := var_to_bytes(_question(op, extra))
	api.auth_callback = func(_id: int, data: PackedByteArray) -> void: got.append(bytes_to_var(data))
	api.peer_authenticating.connect(func(id: int) -> void: api.send_auth(id, question))
	api.auth_timeout = AUTH_SECONDS
	api.multiplayer_peer = peer
	# Um engasgo da tela (efeitos sendo compilados) não pode gastar o prazo de uma vez.
	var left := 10.0
	while got.is_empty() and left > 0.0 and peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		WorldBuild.typing()      # a conversa com o servidor passa na frente da montagem do mundo
		await get_tree().process_frame
		left -= minf(get_process_delta_time(), 0.1)
		if left < 10.0 - KNOCK_SECONDS and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING:
			break
		api.poll()
	var unreached := got.is_empty() and peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED
	peer.close()
	if unreached:
		return {"ok": false, "unreached": true, "error": "O servidor não respondeu. Confira o endereço e se ele está ligado. / The server did not answer."}
	if got.is_empty() or not got[0] is Dictionary:
		return {"ok": false, "error": "O servidor não respondeu. Confira o endereço e se ele está ligado. / The server did not answer."}
	return got[0]


func _question(op: String, extra := {}) -> Dictionary:
	var out := {"op": op, "v": PROTOCOL, "user": _user, "secret": _secret}
	out.merge(extra, true)
	return out


## O aperto de mãos da conexão segura às vezes se perde no caminho e ninguém avisa. Quem ainda está
## batendo na porta depois de KNOCK_SECONDS desiste e bate de novo, até TRIES vezes.
const TRIES := 4
const KNOCK_SECONDS := 5.0
var _knock := 0      # qual tentativa de entrar está valendo


## Entra no mundo com o personagem daquela classe.
func enter_world(class_id: String) -> Error:
	if _is_session_active:
		leave_game("")
	_knock += 1
	var err := _open_door(class_id)
	if err == OK:
		_knock_again(class_id, _knock)
	return err


func _knock_again(class_id: String, mine: int) -> void:
	for attempt in TRIES - 1:
		var left := KNOCK_SECONDS
		while left > 0.0:
			await get_tree().process_frame
			left -= minf(get_process_delta_time(), 0.1)      # um engasgo da tela não gasta o prazo
			if mine != _knock or not mmo or multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTING:
				return
		var old := multiplayer.multiplayer_peer
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		old.close()
		if _open_door(class_id) != OK:
			return


func _open_door(class_id: String) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(server_address, server_port)
	if err == OK:
		err = peer.host.dtls_client_setup(server_address, TLSOptions.client_unsafe())
	if err != OK:
		connection_failed.emit("Endereço do servidor inválido. / Invalid server address.")
		return err
	_enter_class = class_id
	_refusal = ""
	mmo = true
	var api := multiplayer as SceneMultiplayer
	api.auth_callback = _on_auth_at_client
	api.auth_timeout = AUTH_SECONDS
	multiplayer.multiplayer_peer = peer
	current_port = server_port
	players.clear()
	return OK


## Quem abre o jogo pela primeira vez para vários segundos compilando efeitos: não é queda.
const AUTH_SECONDS := 25.0
func _be_patient(peer_id: int) -> void:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet != null and enet.get_peer(peer_id) != null:
		enet.get_peer(peer_id).set_timeout(32, 20000, 45000)


func _on_authenticating(peer_id: int) -> void:
	if mmo:
		_be_patient(peer_id)
	if mmo and not serving:
		(multiplayer as SceneMultiplayer).send_auth(peer_id, var_to_bytes(_question("enter", {"class": _enter_class})))


func _on_auth_at_client(peer_id: int, data: PackedByteArray) -> void:
	var answer: Variant = bytes_to_var(data)
	if answer is Dictionary and answer.get("enter", false):
		(multiplayer as SceneMultiplayer).complete_auth(peer_id)
		return
	_refusal = str(answer.get("error", "")) if answer is Dictionary else ""
	_on_connection_failed.call_deferred()


func _on_authentication_failed(peer_id: int) -> void:
	if serving:
		_desk.call("forget", peer_id)
	elif mmo and not _is_session_active:
		_on_connection_failed.call_deferred()


func host_game(
	port: int = DEFAULT_PORT,
	player_name: String = "Host",
	character: Dictionary = {}
) -> Error:
	if _is_session_active:
		leave_game("")

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		var msg := "Não foi possível abrir a porta %d (erro %d)." % [port, err]
		connection_failed.emit(msg)
		return err

	multiplayer.multiplayer_peer = peer
	current_port = port
	local_player_name = _sanitize_name(player_name, "Host")
	_is_session_active = true
	players.clear()
	_player_uids.clear()
	_player_uids[1] = local_uid()

	var host_info := {
		"name": local_player_name,
		"slot": 0,
		"character": CharacterCatalog.normalize(character),
	}
	players[1] = host_info

	session_started.emit(true)
	player_joined.emit(1, host_info)
	players_changed.emit(players.duplicate(true))
	return OK


func join_game(
	address: String = "127.0.0.1",
	port: int = DEFAULT_PORT,
	player_name: String = "Jogador",
	character: Dictionary = {}
) -> Error:
	if _is_session_active:
		leave_game("")

	var clean_address := address.strip_edges()
	if clean_address.is_empty():
		clean_address = "127.0.0.1"

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(clean_address, port)
	if err != OK:
		var msg := "Não foi possível iniciar conexão com %s:%d (erro %d)." % [clean_address, port, err]
		connection_failed.emit(msg)
		return err

	multiplayer.multiplayer_peer = peer
	current_port = port
	local_player_name = _sanitize_name(player_name, "Jogador")
	_local_character = CharacterCatalog.normalize(character)
	players.clear()
	return OK


func leave_game(reason: String = "") -> void:
	var was_active := _is_session_active
	if was_active:
		session_ending.emit()
	_is_session_active = false
	serving = false
	(multiplayer as SceneMultiplayer).auth_callback = Callable()

	if multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

	players.clear()
	_player_uids.clear()
	players_changed.emit({})
	if was_active:
		session_ended.emit(reason)
	mmo = false


func get_player_info(peer_id: int) -> Dictionary:
	return players.get(peer_id, {})


## The computer id a peer sent when it joined (host only; "" if unknown).
func player_uid(peer_id: int) -> String:
	return _player_uids.get(peer_id, "")


## This computer's id, created on first use and kept in user://.
func local_uid() -> String:
	if not _local_uid.is_empty():
		return _local_uid
	var config := ConfigFile.new()
	if config.load(PLAYER_ID_PATH) == OK:
		_local_uid = _clean_uid(str(config.get_value("player", "id", "")))
	if _local_uid.is_empty():
		_local_uid = Crypto.new().generate_random_bytes(16).hex_encode()
		config.set_value("player", "id", _local_uid)
		config.save(PLAYER_ID_PATH)
	return _local_uid


static func _clean_uid(raw: String) -> String:
	var uid := raw.strip_edges().to_lower()
	if uid.length() < 8 or uid.length() > 64:
		return ""
	for c in uid:
		if not c in "0123456789abcdef":
			return ""
	return uid


func _on_peer_disconnected(peer_id: int) -> void:
	if not multiplayer.is_server():
		return

	if players.has(peer_id):
		# Avisa antes de esquecer: salvar o personagem precisa do nome e da conta dele.
		player_left.emit(peer_id)
		players.erase(peer_id)
		hidden.erase(peer_id)
		_player_uids.erase(peer_id)
		_sync_after_disconnect.call_deferred()


func _sync_after_disconnect() -> void:
	# ENet can report several disconnects in one poll. Send after the closed peers are removed.
	if not _is_session_active or not multiplayer.is_server():
		return
	if multiplayer.get_peers().is_empty():
		players_changed.emit(players.duplicate(true))
	else:
		send_roster()


func _on_connected_to_server() -> void:
	_is_session_active = true
	session_started.emit(false)
	if mmo:
		_register_player_on_server.rpc_id(1, "", {}, "")    # quem é, o servidor já sabe pela conta
		return
	_register_player_on_server.rpc_id(1, local_player_name, _local_character, local_uid())


func _on_connection_failed() -> void:
	if mmo and multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return    # a recusa e a queda chegam as duas; basta um aviso
	_is_session_active = false
	var online_try := mmo
	mmo = false
	if multiplayer.multiplayer_peer != null and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	(multiplayer as SceneMultiplayer).auth_callback = Callable()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players.clear()
	if online_try:
		connection_failed.emit(_refusal if not _refusal.is_empty() else "O servidor não respondeu. / The server did not answer.")
		return
	connection_failed.emit("Falha ao conectar ao host / Connection failed.")


func _on_server_disconnected() -> void:
	leave_game("O servidor caiu ou reiniciou. Seu personagem está salvo. / The server went down." if mmo else "Host desconectado / Host disconnected.")


@rpc("any_peer", "call_remote", "reliable")
func _register_player_on_server(requested_name: String, requested_character: Dictionary, uid := "") -> void:
	if not multiplayer.is_server():
		return

	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 1 or players.has(sender_id):
		return

	if serving:
		var entry: Dictionary = _desk.call("take", sender_id)
		if entry.is_empty() or players.size() >= capacity():
			multiplayer.multiplayer_peer.disconnect_peer(sender_id)
			return
		entry["slot"] = _allocate_free_slot()
		entry["character"] = CharacterCatalog.normalize(entry["character"])
		_player_uids[sender_id] = entry["uid"]
		entry.erase("uid")
		players[sender_id] = entry
		if hidden_accounts.has(player_uid(sender_id)) and GmAccess.has(player_uid(sender_id)):
			hidden[sender_id] = true
		player_joined.emit(sender_id, entry)
		send_roster()
		print("%s  entrou: %s (%d no mundo)" % [Time.get_time_string_from_system(), entry["name"], players.size()])
		return

	if players.size() >= MAX_PLAYERS:
		multiplayer.multiplayer_peer.disconnect_peer(sender_id)
		return

	var slot := _allocate_free_slot()
	var clean_name := _sanitize_name(requested_name, "Jogador %d" % (slot + 1))
	if GmAccess.reserved_name(clean_name):
		clean_name = "Jogador %d" % (slot + 1)   # o nome GM não dá poder a ninguém
	var info := {
		"name": clean_name,
		"slot": slot,
		"character": CharacterCatalog.normalize(requested_character),
	}
	players[sender_id] = info
	_player_uids[sender_id] = _clean_uid(uid)
	player_joined.emit(sender_id, info)
	send_roster()


## Cada um recebe a lista sem quem está invisível; o invisível recebe a lista inteira.
func send_roster() -> void:
	if hidden.is_empty():
		_sync_players.rpc(players)
		return
	var seen := players.duplicate()
	for peer_id: int in hidden:
		seen.erase(peer_id)
	for peer_id: int in multiplayer.get_peers():
		_sync_players.rpc_id(peer_id, players if hidden.has(peer_id) else seen)
	_sync_players(players)


@rpc("authority", "call_local", "reliable")
func _sync_players(synced_players: Dictionary) -> void:
	players = synced_players.duplicate(true)
	players_changed.emit(players.duplicate(true))


func _allocate_free_slot() -> int:
	var used: Dictionary = {}
	for peer_id in players:
		var info: Dictionary = players[peer_id]
		used[int(info.get("slot", 0))] = true

	for slot in range(capacity()):
		if not used.has(slot):
			return slot
	return 0


func _sanitize_name(raw_name: String, fallback: String) -> String:
	var trimmed := raw_name.strip_edges().left(20)
	return fallback if trimmed.is_empty() else trimmed

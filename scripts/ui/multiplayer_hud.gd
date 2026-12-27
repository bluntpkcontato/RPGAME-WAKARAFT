extends Control
class_name MultiplayerHud
## Fluxo inicial unificado (sem tela de criar sala toda vez):
##   1. Login       — entrar (ou modo convidado); "Criar conta" abre uma tela só dela.
##   2. Lobby       — seus personagens criados em 3D (character_lobby.gd), com
##                    botão direto "Entrar no Mundo" (sala única) e "+ Novo personagem".
##   3. Criação     — criar novo herói (hero_select.gd), que já salva na conta
##                    e entra direto no mundo.
## Mantém os métodos diretos (start_host, start_join, start_resume) e controles
## de compatibilidade para testes automatizados e co-op por IP.

const WorldBuild = preload("res://scripts/core/world_build.gd")
const CharacterCreator = preload("res://scripts/ui/character_creator.gd")
const CharacterLobby = preload("res://scripts/ui/character_lobby.gd")
const HeroSelect = preload("res://scripts/ui/hero_select.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Style = preload("res://scripts/ui/front_style.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const HeroAppearance = preload("res://scripts/player/hero_appearance.gd")
const AccountStore = preload("res://scripts/game/account_store.gd")
const CharacterSave = preload("res://scripts/game/character_save.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const WoodlandArt = preload("res://scripts/ui/woodland_art.gd")

@onready var front: Control = %Front
@onready var character_creator: CharacterCreator = %CharacterCreator
@onready var controls_label: Label = %ControlsLabel
@onready var session_panel: PanelContainer = %SessionPanel
@onready var session_title: Label = %SessionTitle
@onready var players_list_label: Label = %PlayersListLabel
@onready var leave_button: Button = %LeaveButton

var name_input: LineEdit
var dice_button: Button
var address_input: LineEdit
var port_input: LineEdit
## Mantidos para compatibilidade com scripts/testes legados.
var host_button: Button
var join_button: Button
var resume_button: Button
var status_label: Label

var _start_screen: Control
var _backdrop: TextureRect
var _studio_bg: ColorRect
var _mode := "host"
var _step := 1
var _lang_buttons: Dictionary = {}
var _front_options: Control
var _resume_prepared := false
var _was_in_session := false
var _guest_mode := false
var character_lobby: Control
var hero_select: Control
var account_dir := AccountStore.DIR
var account_user_input: LineEdit
var account_pass_input: LineEdit
var login_button: Button
var register_button: Button
var logout_button: Button
var guest_button: Button
var _account_status_label: Label
## Tela de criar conta (irmã da de login).
var _register_screen: Control
var new_user_input: LineEdit
var new_pass_input: LineEdit
var new_pass_again_input: LineEdit
var create_account_button: Button
var register_back_button: Button
var _register_status_label: Label
var _registering := false
## Aparência 3D do personagem selecionado/criado (hero_appearance.gd).
var appearance: Dictionary = {}


const ONLINE_DIR := "user://online"
const ONLINE_CFG := "user://online/servidor.cfg"
var server_input: LineEdit
var _server_popover: PanelContainer
var _online_pill: PanelContainer
var _online_dot: ColorRect
var _online_status_text: Label


func _ready() -> void:
	if NetworkManager.dedicated:      # servidor: nenhuma tela
		hide()
		set_process_unhandled_input(false)
		return
	if NetworkManager.online:
		account_dir = ONLINE_DIR
	var built := UiTheme.build()
	Style.popup_theme(built)
	theme = built
	name_input = character_creator.name_input
	dice_button = character_creator.dice_button
	_build_backdrop()

	character_lobby = CharacterLobby.new()
	character_lobby.name = "CharacterLobby"
	front.add_child(character_lobby)
	character_lobby.visible = false
	character_lobby.enter_world_requested.connect(_on_lobby_enter_world)
	character_lobby.create_character_requested.connect(_on_lobby_create_character)
	character_lobby.join_friend_requested.connect(_on_lobby_join_friend)
	character_lobby.logout_requested.connect(_on_logout_pressed)
	character_lobby.delete_requested.connect(_on_lobby_delete)

	hero_select = HeroSelect.new()
	hero_select.name = "HeroSelect"
	front.add_child(hero_select)
	hero_select.visible = false
	hero_select.hero_changed.connect(_on_hero_changed)
	hero_select.name_changed.connect(func(t: String) -> void: name_input.text = t)
	hero_select.back_requested.connect(_on_creator_back)
	hero_select.start_requested.connect(_on_creator_start_requested)

	_build_login_screen()
	_build_register_screen()
	_build_online_footer()
	_build_language_toggle()
	_build_status()
	_style_session_panel()
	for i in [_backdrop, _studio_bg, _start_screen, _register_screen, character_lobby, character_creator, hero_select]:
		front.move_child(i, front.get_child_count() - 1)
	if _online_pill != null:
		front.move_child(_online_pill, front.get_child_count() - 1)
	if _server_popover != null:
		front.move_child(_server_popover, front.get_child_count() - 1)
	front.move_child(front.get_node("FrontOptionsButton"), front.get_child_count() - 1)
	front.move_child(front.get_node("StatusHolder"), front.get_child_count() - 1)
	front.move_child(_front_options, front.get_child_count() - 1)

	character_creator.back_requested.connect(_on_creator_back)
	character_creator.continue_requested.connect(_on_creator_continue)
	character_creator.start_requested.connect(_on_creator_start_requested)
	leave_button.pressed.connect(_on_leave_pressed)

	NetworkManager.session_started.connect(_on_session_started)
	NetworkManager.session_ended.connect(_on_session_ended)
	NetworkManager.connection_failed.connect(_on_connection_failed)
	NetworkManager.players_changed.connect(_on_players_changed)

	_show_lobby("")
	_build_progress()


# --- Mundo sendo montado -----------------------------------------------------------

var _progress: Control


## Barra diegética no pé das telas enquanto o mundo termina de ser montado atrás delas.
func _build_progress() -> void:
	if not WorldBuild.sliced:
		return
	var holder := Kit.hud_frame(8)
	holder.name = "WorldProgress"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress = holder
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 5)
	holder.add_child(stack)
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 6)
	stack.add_child(head)
	var star := TextureRect.new()
	star.texture = WoodlandArt.four_star_icon(14, UiTheme.PARCHMENT, UiTheme.CHARCOAL)
	star.custom_minimum_size = Vector2(14, 14)
	star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(star)
	var line := Style.label("", 13, Style.TEXT_SOFT)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(line)
	var bar := Kit.Meter.new()
	bar.color = UiTheme.ACCENT
	bar.ticks = 0
	bar.value = 0.0
	bar.custom_minimum_size = Vector2(300, 5)
	stack.add_child(bar)
	front.add_child(holder)
	holder.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 14)
	holder.grow_horizontal = Control.GROW_DIRECTION_BOTH
	while WorldBuild.sliced:
		bar.value = move_toward(bar.value, WorldBuild.progress, 0.01)
		line.text = "Preparando o Ermo… %d%%" % roundi(bar.value * 100.0)
		await get_tree().process_frame
	holder.queue_free()
	if _step == 2 and not NetworkManager.is_session_active():      # agora dá para saber se há mundo salvo
		var director := get_tree().get_first_node_in_group("director")
		character_lobby.call("refresh", director != null and bool(director.call("has_saved_world")), address_input.text, port_input.text)


## Digitando nome ou senha, a montagem espera a mão parar: as letras saem na hora.
func _input(event: InputEvent) -> void:
	if WorldBuild.sliced and event is InputEventKey and event.is_pressed():
		WorldBuild.typing()


func _world_ready() -> void:
	if not WorldBuild.sliced:
		return
	_set_busy(true)
	_set_status("Terminando de montar o mundo. Você entra assim que ficar pronto.")
	await WorldBuild.ready_to_play()
	_set_status("")
	_set_busy(false)


# --- Mundo online -----------------------------------------------------------------

## Endereço que veio com o jogo (servidor.cfg ao lado do executável).
static func _shipped_address() -> String:
	var config := ConfigFile.new()
	if config.load(OS.get_executable_path().get_base_dir().path_join("servidor.cfg")) == OK:
		return str(config.get_value("jogo", "endereco", "127.0.0.1:7000")).strip_edges()
	return "127.0.0.1:7000"


## O último digitado vale até chegar um endereço novo junto com o jogo.
static func _server_address() -> String:
	var shipped := _shipped_address()
	var config := ConfigFile.new()
	if config.load(ONLINE_CFG) == OK and str(config.get_value("servidor", "original", "")) == shipped:
		return str(config.get_value("servidor", "endereco", shipped))
	return shipped


func _use_server() -> void:
	var typed := server_input.text.strip_edges().trim_prefix("http://").trim_prefix("https://")
	if typed.is_empty():
		typed = _shipped_address()
		server_input.text = typed
	var port_text := typed.get_slice(":", 1) if typed.count(":") == 1 else ""
	NetworkManager.server_address = typed.get_slice(":", 0) if typed.count(":") == 1 else typed
	NetworkManager.server_port = port_text.to_int() if port_text.is_valid_int() and port_text.to_int() > 0 and port_text.to_int() < 65536 else NetworkManager.DEFAULT_PORT
	DirAccess.make_dir_recursive_absolute(ONLINE_DIR)
	var config := ConfigFile.new()
	config.set_value("servidor", "endereco", typed)
	config.set_value("servidor", "original", _shipped_address())
	config.save(ONLINE_CFG)


func _sign_in(op: String, user: String, password: String, ok_msg: String) -> void:
	user = user.strip_edges()
	var problem := AccountStore.valid_username(user)
	if not problem.is_empty() or password.is_empty():
		_apply_account_result({"ok": false, "error": problem if not problem.is_empty() else "Preencha usuário e senha."}, "")
		return
	_use_server()
	NetworkManager.set_login(user, password)
	_set_busy(true)
	_say("Falando com o servidor… / Contacting the server…", Style.MUTED)
	var res: Dictionary = await NetworkManager.ask(op)
	_set_busy(false)
	if res.get("ok", false):
		AccountStore.mirror(str(res["user"]), res["characters"], account_dir)
		ok_msg = ok_msg % AccountStore.active_username
	_apply_account_result(res, ok_msg)


## Pede ao servidor a lista em dia (nível e itens mudam enquanto se joga).
func _refresh_roster() -> void:
	var who := AccountStore.active_username
	var res: Dictionary = await NetworkManager.ask("login")
	if res.get("ok", false) and AccountStore.active_username == who and not AccountStore.active_username.is_empty() and not NetworkManager.is_session_active():
		AccountStore.mirror(str(res["user"]), res["characters"], account_dir)
		if _step == 2:
			character_lobby.call("refresh")


func _on_lobby_delete(class_id: String) -> void:
	_set_busy(true)
	var res: Dictionary = await NetworkManager.ask("delete", {"class": class_id})
	_set_busy(false)
	if res.get("ok", false):
		AccountStore.mirror(str(res["user"]), res["characters"], account_dir)
	character_lobby.call("refresh")
	_set_status("" if res.get("ok", false) else str(res["error"]))


func _create_online(cname: String, cls: String) -> void:
	_set_busy(true)
	_set_status("Criando personagem… / Creating character…")
	var res: Dictionary = await NetworkManager.ask("create", {"class": cls, "name": cname, "appearance": appearance, "style": _new_style})
	_set_busy(false)
	if not res.get("ok", false):
		_set_status(str(res["error"]))
		return
	AccountStore.mirror(str(res["user"]), res["characters"], account_dir)
	enter_single_world()


# --- Entradas diretas (usadas pelo Lobby e pelos testes automatizados) ----------

func start_host() -> void:
	_mode = "host"
	_begin()


func start_join() -> void:
	_mode = "join"
	_begin()


func start_resume() -> void:
	_mode = "resume"
	_begin()


## Entra na sala única do mundo: continua o mundo salvo automaticamente se existir,
## mantendo sempre o personagem escolhido no Lobby de Personagens.
func enter_single_world() -> void:
	if WorldBuild.rush:      # já esperando o mundo para entrar
		return
	await _world_ready()
	if NetworkManager.online:
		_set_busy(true)
		_set_status("Entrando no mundo… / Entering world…")
		NetworkManager.enter_world(str(character_creator.get_profile().get("class", "")))
		return
	var director := get_tree().get_first_node_in_group("director")
	if director != null:
		director.call("use_character_world", _profile(), _display_name())
	var has_save: bool = director != null and bool(director.call("has_saved_world"))
	_mode = "resume" if has_save else "host"
	_begin(true)


func _begin(keep_selected_character := false) -> void:
	if WorldBuild.rush:
		return
	await _world_ready()
	var port := _parse_port()
	if port <= 0:
		return
	var director := get_tree().get_first_node_in_group("director")
	match _mode:
		"join":
			var address := address_input.text.strip_edges()
			if address.is_empty():
				address = "127.0.0.1"
				address_input.text = address
			_set_busy(true)
			_set_status("Conectando em %s:%d… / Connecting to %s:%d…" % [address, port, address, port])
			if NetworkManager.join_game(address, port, _display_name(), _profile()) != OK:
				_set_busy(false)
		_:
			var resume := _mode == "resume"
			if resume and not _resume_prepared and (director == null or not director.call("prepare_saved_world")):
				if keep_selected_character:
					resume = false
				else:
					_set_status("Nenhum mundo salvo pôde ser aberto. / No saved world could be loaded.")
					return
			_set_busy(true)
			_set_status("Entrando no mundo… / Entering world…")
			var chosen_name := _display_name()
			var chosen_profile := _profile()
			if resume and not keep_selected_character and director != null:
				var saved_host: Dictionary = director.call("saved_host_info")
				if not saved_host.is_empty():
					chosen_name = str(saved_host.get("name", chosen_name))
					chosen_profile = saved_host.get("character", chosen_profile)
			var err := NetworkManager.host_game(port, chosen_name, chosen_profile)
			# Se a porta padrão estiver ocupada no modo sala única, tenta portas vizinhas
			if err != OK and keep_selected_character:
				for alt_port: int in [port + 1, port + 2, port + 3]:
					err = NetworkManager.host_game(alt_port, chosen_name, chosen_profile)
					if err == OK:
						port_input.text = str(alt_port)
						break
			if err != OK:
				if director != null:
					director.call("cancel_saved_world")
				_resume_prepared = false
				_set_busy(false)


## Estilo inicial do personagem recém-criado (hero_select.gd); o salvo manda depois.
var _new_style := ""


## Perfil enviado ao servidor: classe + aparência 3D + conta ativa.
func _profile() -> Dictionary:
	var profile: Dictionary = character_creator.get_profile()
	profile["race"] = "human"
	if appearance.is_empty():
		var saved := HeroAppearance.load_saved()
		appearance = saved.get("appearance", HeroAppearance.defaults())
	profile["appearance"] = appearance
	profile["account"] = AccountStore.active_username
	profile["style"] = _new_style
	return profile


func _display_name() -> String:
	var n := name_input.text.strip_edges()
	return n if not n.is_empty() else "Aventureiro"


# --- Navegação: 1 = Login, 2 = Lobby de Personagens, 3 = Criar Personagem -------

func _go_to(step: int) -> void:
	_step = step
	_registering = false
	_start_screen.visible = step == 1
	_register_screen.visible = false
	character_lobby.visible = step == 2
	character_creator.visible = false
	hero_select.visible = step >= 3
	_studio_bg.visible = false
	_backdrop.visible = true
	_backdrop.texture = WoodlandArt.LOGIN_BACKDROP if step == 1 else WoodlandArt.SANCTUARY_BACKDROP
	if _online_pill != null:
		_online_pill.visible = step == 1
	if _server_popover != null:
		_server_popover.visible = false

	if step == 2:
		character_lobby.account_dir = account_dir
		var director := get_tree().get_first_node_in_group("director")
		var has_save: bool = director != null and bool(director.call("has_saved_world"))
		character_lobby.call("refresh", has_save, address_input.text, port_input.text)
	elif step >= 3:
		hero_select.set_session_text("Novo herói para o seu lobby / New hero for your lobby")
		hero_select.set_editable(true)
		var typed := name_input.text.strip_edges()
		hero_select.name_input.text = "" if typed == "Aventureiro" else typed
		_on_hero_changed(hero_select.selected_hero()["id"])

	_set_status("")
	await get_tree().process_frame
	if step == 1:
		if account_user_input != null and account_user_input.text.strip_edges().is_empty():
			account_user_input.grab_focus()
		elif account_pass_input != null:
			account_pass_input.grab_focus()
	elif step >= 3:
		hero_select.focus_first()


func _apply_character_record(rec: Dictionary) -> void:
	var cname := str(rec.get("name", "Aventureiro")).strip_edges()
	name_input.text = cname if not cname.is_empty() else "Aventureiro"
	var cls := str(rec.get("class", "guardian"))
	_new_style = ""
	var profile: Dictionary = character_creator.get_profile()
	profile["class"] = cls
	profile["race"] = "human"
	character_creator.set_profile(profile)
	var app: Variant = rec.get("appearance", {})
	if app is Dictionary and not (app as Dictionary).is_empty():
		appearance = (app as Dictionary).duplicate(true)
	else:
		appearance = HeroAppearance.defaults()


func _on_lobby_enter_world(rec: Dictionary) -> void:
	_apply_character_record(rec)
	enter_single_world()


func _on_lobby_join_friend(rec: Dictionary, address: String, port: int) -> void:
	_apply_character_record(rec)
	address_input.text = address
	port_input.text = str(port)
	start_join()


func _on_lobby_create_character(preferred_class: String) -> void:
	name_input.text = ""
	appearance = HeroAppearance.defaults()
	if hero_select != null and hero_select.has_method("set_account_dir"):
		hero_select.call("set_account_dir", account_dir)
	hero_select.select_class(preferred_class)
	_go_to(3)


func _on_hero_changed(_id: String) -> void:
	var hero: Dictionary = hero_select.selected_hero()
	var profile: Dictionary = character_creator.get_profile()
	profile["class"] = hero["class"]
	profile["race"] = "human"
	character_creator.set_profile(profile)


func _on_creator_back() -> void:
	if _resume_prepared:
		var director := get_tree().get_first_node_in_group("director")
		if director != null:
			director.call("cancel_saved_world")
		_resume_prepared = false
	_go_to(2)


func _on_creator_continue() -> void:
	if name_input.text.strip_edges().is_empty():
		_set_status("Dê um nome ao personagem. / Give your character a name.")
		return
	_on_creator_start_requested()


## Ao criar um personagem novo no Passo 3: salva imediatamente na conta/disco e entra no mundo.
func _on_creator_start_requested() -> void:
	var cname := name_input.text.strip_edges()
	if cname.is_empty():
		_set_status("Dê um nome ao personagem. / Give your character a name.")
		if hero_select != null and hero_select.name_input != null:
			hero_select.name_input.grab_focus()
		return
	# Puxa a aparência atual do LookPanel (se o jogador personalizou)
	var look_val: Variant = hero_select.get("_look") if hero_select != null else null
	if look_val is Dictionary and not (look_val as Dictionary).is_empty():
		appearance = (look_val as Dictionary).duplicate(true)
	var cls := str(hero_select.selected_hero().get("class", "guardian")) if hero_select != null else "guardian"
	var profile: Dictionary = character_creator.get_profile()
	profile["class"] = cls
	profile["race"] = "human"
	character_creator.set_profile(profile)

	_new_style = str(hero_select.get("style")) if hero_select != null else ""
	if NetworkManager.online:
		_create_online(cname, cls)
		return
	# Persiste o novo personagem já no lobby antes mesmo de entrar no mundo
	var initial_rec := {
		"name": cname,
		"class": cls,
		"race": "human",
		"appearance": appearance.duplicate(true),
		"level": 1,
		"progress": {"xp": 0, "talents": {}, "attrs": {}, "style": _new_style},
		"gear": [],
		"equipped_armor": 0,
		"equipped_gear": {},
		"survival": {},
	}
	if not AccountStore.active_username.is_empty():
		if AccountStore.get_character(AccountStore.active_username, cls, account_dir).is_empty():
			AccountStore.save_character(AccountStore.active_username, initial_rec, account_dir)
	else:
		if CharacterSave.load_character(cname).is_empty():
			CharacterSave.save_character(initial_rec)
	enter_single_world()


func _unhandled_input(event: InputEvent) -> void:
	if not front.visible or WorldBuild.rush:
		return
	if event.is_action_pressed("ui_cancel") and _front_options != null and _front_options.visible:
		_front_options.hide()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and _registering and not create_account_button.disabled:
		_close_register()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and _step >= 3:
		_on_creator_back()
		get_viewport().set_input_as_handled()


# --- Eventos de sessão ----------------------------------------------------------

func _on_leave_pressed() -> void:
	NetworkManager.leave_game("Você voltou ao lobby de personagens. / Returned to character lobby.")


func _on_session_started(is_host: bool) -> void:
	front.visible = false
	controls_label.visible = false
	session_panel.visible = false
	_resume_prepared = false
	_was_in_session = true
	_set_busy(false)
	_release_focus()
	_update_session_header(is_host, NetworkManager.players.size())


## Chamado pelo menu Esc do HUD de jogo.
func set_room_panel_visible(open: bool) -> void:
	session_panel.visible = open and NetworkManager.is_session_active()
	if session_panel.visible:
		session_panel.anchor_left = 0.5
		session_panel.anchor_right = 0.5
		session_panel.anchor_top = 0.0
		session_panel.anchor_bottom = 0.0
		session_panel.offset_left = 20.0
		session_panel.offset_right = 360.0
		session_panel.offset_top = 150.0
		session_panel.offset_bottom = 290.0


func _on_session_ended(reason: String) -> void:
	_show_lobby(reason)


func _on_connection_failed(reason: String) -> void:
	_show_lobby(reason)


func _on_players_changed(players: Dictionary) -> void:
	if not NetworkManager.is_session_active():
		return
	_update_session_header(multiplayer.is_server(), players.size())
	var entries: Array[Dictionary] = []
	for peer_id in players:
		var info: Dictionary = players[peer_id]
		entries.append({"peer_id": int(peer_id), "slot": int(info.get("slot", 0)), "name": str(info.get("name", "Jogador"))})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["slot"]) < int(b["slot"]))
	var lines: PackedStringArray = []
	var local_id := multiplayer.get_unique_id()
	for entry in entries:
		var tag := " (Você)" if int(entry["peer_id"]) == local_id else ""
		var role := " [Host]" if int(entry["peer_id"]) == 1 else ""
		lines.append("P%d: %s%s%s" % [int(entry["slot"]) + 1, str(entry["name"]), role, tag])
	players_list_label.text = "\n".join(lines)


func _update_session_header(is_host: bool, count: int) -> void:
	var mode_label := "Mundo :%d" % NetworkManager.current_port if is_host else "Conectado"
	session_title.text = "%s — %d/%d" % [mode_label, count, NetworkManager.capacity()]


func _show_lobby(message: String) -> void:
	front.visible = true
	controls_label.visible = false
	session_panel.visible = false
	players_list_label.text = ""
	_set_busy(false)
	_was_in_session = false
	# Se já estiver logado (ou no modo convidado), vai direto pro Lobby de Personagens!
	var logged := not AccountStore.active_username.is_empty() or _guest_mode
	_go_to(2 if logged else 1)
	_set_status(message)
	if NetworkManager.online and logged:
		_refresh_roster()


func _set_busy(busy: bool) -> void:
	if login_button != null:
		login_button.disabled = busy
	if register_button != null:
		register_button.disabled = busy
	if create_account_button != null:
		create_account_button.disabled = busy
		register_back_button.disabled = busy
	if guest_button != null:
		guest_button.disabled = busy
	if character_lobby != null:
		character_lobby.call("set_editable", not busy)
	character_creator.set_editable(not busy)
	if hero_select != null:
		hero_select.set_editable(not busy)


func _set_status(message: String) -> void:
	status_label.text = message
	status_label.get_parent().visible = not message.is_empty()


func _parse_port() -> int:
	var raw := port_input.text.strip_edges()
	if not raw.is_valid_int() or raw.to_int() < 1024 or raw.to_int() > 65535:
		port_input.text = "7000"
		return 7000
	return raw.to_int()


func _release_focus() -> void:
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner != null:
		focus_owner.release_focus()


# --- Passo 1: Tela de Login limpa ----------------------------------------------

func _build_login_screen() -> void:
	_start_screen = Control.new()
	_start_screen.name = "StartScreen"
	_start_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_start_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	front.add_child(_start_screen)
	front.move_child(_start_screen, 1)

	# Campos ocultos de rede mantidos para compatibilidade com scripts/testes
	address_input = LineEdit.new()
	address_input.name = "AddressInput"
	address_input.text = "127.0.0.1"
	address_input.visible = false
	_start_screen.add_child(address_input)
	port_input = LineEdit.new()
	port_input.name = "PortInput"
	port_input.text = "7000"
	port_input.visible = false
	_start_screen.add_child(port_input)
	host_button = Button.new()
	host_button.visible = false
	_start_screen.add_child(host_button)
	join_button = Button.new()
	join_button.visible = false
	_start_screen.add_child(join_button)
	resume_button = Button.new()
	resume_button.visible = false
	_start_screen.add_child(resume_button)
	logout_button = Button.new()
	logout_button.visible = false
	logout_button.pressed.connect(_on_logout_pressed)
	_start_screen.add_child(logout_button)

	var box := _account_card(_start_screen, "Entrar na Conta / Sign In")
	account_user_input = _account_field(box, "AccountUserInput", "Usuário / Username", "ex: seu_nome")
	account_pass_input = _account_field(box, "AccountPassInput", "Senha / Password", "", true)
	account_pass_input.text_submitted.connect(func(_t: String) -> void:
		if not login_button.disabled:
			_on_login_pressed())

	login_button = Style.button("Entrar / Sign in", "primary", 46)
	login_button.name = "LoginButton"
	login_button.pressed.connect(_on_login_pressed)
	box.add_child(login_button)
	register_button = Style.button("Criar conta / Create account", "secondary", 40)
	register_button.name = "RegisterButton"
	register_button.pressed.connect(_open_register)
	box.add_child(register_button)

	_account_status_label = Style.label("", 13, Style.MUTED)
	_account_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_account_status_label)

	if not NetworkManager.online:
		box.add_child(Style.separator())
	guest_button = Style.button("Jogar como convidado / Play as guest", "ghost", 32)
	guest_button.name = "GuestButton"
	guest_button.pressed.connect(_on_guest_pressed)
	box.add_child(guest_button)
	guest_button.visible = not NetworkManager.online      # no mundo online todo mundo tem conta

	var last := AccountStore.last_account_name(account_dir)
	if not last.is_empty():
		account_user_input.text = last


## Pílula inferior esquerda com status do servidor online, engrenagem recolhível
## para o endereço do servidor (mantendo `server_input` vivo para testes/usuários)
## e versão do cliente.
func _build_online_footer() -> void:
	_online_pill = Kit.hud_frame(6)
	_online_pill.name = "OnlineStatusPill"
	_online_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	front.add_child(_online_pill)
	_online_pill.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	_online_pill.offset_left += 48
	_online_pill.offset_right += 48
	_online_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_online_pill.add_child(row)

	_online_dot = ColorRect.new()
	_online_dot.custom_minimum_size = Vector2(8, 8)
	_online_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_online_dot.color = UiTheme.OK if NetworkManager.online else UiTheme.ACCENT
	row.add_child(_online_dot)

	_online_status_text = Style.label(
		"Servidor do Ermo · Online" if NetworkManager.online else "Ecos Online · Modo Local",
		13,
		Style.TEXT_SOFT
	)
	row.add_child(_online_status_text)

	if NetworkManager.online:
		var gear := Button.new()
		gear.name = "ServerConfigToggle"
		gear.icon = Kit.line_icon("settings")
		gear.expand_icon = true
		gear.custom_minimum_size = Vector2(26, 26)
		gear.tooltip_text = "Configurar endereço do servidor / Configure server address"
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			gear.add_theme_stylebox_override(state, UiTheme.compact_button("secondary", state))
		gear.add_theme_color_override("icon_normal_color", Style.TEXT_SOFT)
		gear.add_theme_color_override("icon_hover_color", Style.GOLD_BRIGHT)
		gear.pressed.connect(func() -> void:
			if _server_popover != null:
				_server_popover.visible = not _server_popover.visible
				if _server_popover.visible and server_input != null:
					server_input.grab_focus())
		row.add_child(gear)

	var vsep := VSeparator.new()
	vsep.custom_minimum_size = Vector2(4, 16)
	row.add_child(vsep)

	var beta := Style.label("Ecos Online · %s" % NetworkManager.version(), 12, Style.MUTED)
	beta.name = "BetaLabel"
	row.add_child(beta)

	if NetworkManager.online:
		_server_popover = PanelContainer.new()
		_server_popover.name = "ServerPopover"
		_server_popover.add_theme_stylebox_override("panel", Style.sanctuary_panel(16))
		_server_popover.visible = false
		front.add_child(_server_popover)
		_server_popover.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		_server_popover.offset_left = 16
		_server_popover.offset_right = 340
		_server_popover.offset_bottom = -64
		_server_popover.offset_top = -170
		var pbox := VBoxContainer.new()
		pbox.add_theme_constant_override("separation", 6)
		_server_popover.add_child(pbox)
		pbox.add_child(Style.caption("Endereço do Servidor / Server Address"))
		server_input = LineEdit.new()
		server_input.name = "ServerInput"
		server_input.text = _server_address()
		server_input.placeholder_text = "endereço:porta"
		server_input.custom_minimum_size = Vector2(0, 34)
		Style.style_field(server_input)
		pbox.add_child(server_input)


## Coluna central com a logo ECOS ONLINE e o painel de ferro/carvalho; devolve a caixa dos campos.
func _account_card(screen: Control, heading: String) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.name = "Column"
	column.anchor_left = 0.5
	column.anchor_right = 0.5
	column.anchor_top = 0.5
	column.anchor_bottom = 0.5
	column.custom_minimum_size = Vector2(420, 0)
	column.offset_left = -210
	column.offset_right = 210
	column.offset_top = -315
	column.offset_bottom = 315
	column.grow_vertical = Control.GROW_DIRECTION_BOTH
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 4)
	screen.add_child(column)

	var logo := WoodlandArt.plate("logo")
	logo.custom_minimum_size = Vector2(0, 178)
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	column.add_child(logo)

	var card := PanelContainer.new()
	card.name = "AccountPanel"
	card.add_theme_stylebox_override("panel", Style.sanctuary_panel(22))
	column.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	card.add_child(box)

	var title := Style.label(heading, 22, Style.TEXT, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	box.add_child(Kit.Rule.new())
	return box


func _account_field(box: VBoxContainer, field_name: String, caption: String, hint: String, secret := false) -> LineEdit:
	box.add_child(Style.caption(caption))
	var field := LineEdit.new()
	field.name = field_name
	field.placeholder_text = hint
	field.secret = secret
	field.custom_minimum_size = Vector2(0, 40)
	Style.style_field(field)
	box.add_child(field)
	return field


# --- Tela de criar conta ---------------------------------------------------------

func _build_register_screen() -> void:
	_register_screen = Control.new()
	_register_screen.name = "RegisterScreen"
	_register_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_register_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_register_screen.visible = false
	front.add_child(_register_screen)

	var box := _account_card(_register_screen, "Criar Conta / Create Account")
	new_user_input = _account_field(box, "NewUserInput", "Usuário / Username", "ex: seu_nome")
	new_pass_input = _account_field(box, "NewPassInput", "Senha / Password", "mínimo %d caracteres" % _min_password(), true)
	new_pass_again_input = _account_field(box, "NewPassAgainInput", "Repita a senha / Repeat password", "", true)
	new_user_input.text_submitted.connect(func(_t: String) -> void: new_pass_input.grab_focus())
	new_pass_input.text_submitted.connect(func(_t: String) -> void: new_pass_again_input.grab_focus())
	new_pass_again_input.text_submitted.connect(func(_t: String) -> void:
		if not create_account_button.disabled:
			_on_create_account_pressed())

	create_account_button = Style.button("Criar conta / Create account", "primary", 46)
	create_account_button.name = "CreateAccountButton"
	create_account_button.pressed.connect(_on_create_account_pressed)
	box.add_child(create_account_button)
	register_back_button = Style.button("‹ Voltar ao login / ‹ Back to login", "secondary", 40)
	register_back_button.name = "RegisterBackButton"
	register_back_button.pressed.connect(_close_register)
	box.add_child(register_back_button)

	_register_status_label = Style.label("", 13, Style.MUTED)
	_register_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_register_status_label)


func _min_password() -> int:
	return 6 if NetworkManager.online else 3


func _open_register() -> void:
	_registering = true
	for field: LineEdit in [new_user_input, new_pass_input, new_pass_again_input]:
		field.text = ""
	_say("", Style.MUTED)
	_set_status("")
	_start_screen.visible = false
	_register_screen.visible = true
	new_user_input.grab_focus()


func _close_register() -> void:
	new_pass_input.text = ""
	new_pass_again_input.text = ""
	_go_to(1)


func _on_create_account_pressed() -> void:
	var user := new_user_input.text.strip_edges()
	var password := new_pass_input.text
	var problem := AccountStore.valid_username(user)
	if problem.is_empty() and password.length() < _min_password():
		problem = "A senha precisa ter pelo menos %d caracteres." % _min_password()
	if problem.is_empty() and password != new_pass_again_input.text:
		problem = "As senhas não são iguais. / Passwords do not match."
	if not problem.is_empty():
		_apply_account_result({"ok": false, "error": problem}, "")
		return
	if NetworkManager.online:
		_sign_in("register", user, password, "Conta %s criada!")
		return
	var res := AccountStore.register(user, password, account_dir)
	_apply_account_result(res, "Conta %s criada!" % AccountStore.active_username)


## Recado na tela aberta: login ou criar conta.
func _say(text: String, color: Color) -> void:
	var label := _register_status_label if _registering else _account_status_label
	label.text = text
	label.add_theme_color_override("font_color", color)


func _on_login_pressed() -> void:
	if NetworkManager.online:
		_sign_in("login", account_user_input.text, account_pass_input.text, "Bem-vindo de volta, %s!")
		return
	var res := AccountStore.login(account_user_input.text, account_pass_input.text, account_dir)
	_apply_account_result(res, "Bem-vindo de volta, %s!" % AccountStore.active_username)


func _on_guest_pressed() -> void:
	_guest_mode = true
	_go_to(2)


func _on_logout_pressed() -> void:
	AccountStore.logout(account_dir)
	NetworkManager.forget_login()
	_guest_mode = false
	account_pass_input.text = ""
	_go_to(1)
	_say("Você saiu da conta. / Signed out.", Style.MUTED)


func _apply_account_result(res: Dictionary, ok_msg: String) -> void:
	if bool(res.get("ok", false)):
		_guest_mode = false
		for field: LineEdit in [account_pass_input, new_pass_input, new_pass_again_input]:
			field.text = ""
		account_user_input.text = AccountStore.active_username
		_say(ok_msg, UiTheme.OK)
		if hero_select != null and hero_select.has_method("set_account_dir"):
			hero_select.call("set_account_dir", account_dir)
		_go_to(2)
	else:
		_say(str(res.get("error", "Erro na conta. / Account error.")), UiTheme.DANGER)


func _build_language_toggle() -> void:
	var options := Style.button("Opções / Options", "secondary", 36)
	options.name = "FrontOptionsButton"
	front.add_child(options)
	options.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	options.offset_left = -160
	options.offset_right = -24
	options.offset_top = 14
	options.offset_bottom = 50
	options.pressed.connect(func() -> void: _front_options.show())

	_front_options = ColorRect.new()
	_front_options.name = "FrontOptionsOverlay"
	(_front_options as ColorRect).color = Color(0.03, 0.045, 0.035, 0.46)
	_front_options.mouse_filter = Control.MOUSE_FILTER_STOP
	front.add_child(_front_options)
	_front_options.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_front_options.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 880
	panel.add_theme_stylebox_override("panel", Style.sanctuary_panel(26))
	center.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	panel.add_child(body)
	var head := HBoxContainer.new()
	body.add_child(head)
	var title := Style.label("Opções / Options", 30, Style.TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Style.button("Fechar / Close", "secondary", 36)
	close.pressed.connect(func() -> void: _front_options.hide())
	head.add_child(close)
	body.add_child(Style.separator())
	body.add_child(preload("res://scripts/ui/settings_panel.gd").new())
	_front_options.hide()
	_front_options.visibility_changed.connect(func() -> void:
		var opened := _front_options.visible
		_start_screen.visible = not opened and _step == 1 and not _registering
		_register_screen.visible = not opened and _registering
		character_lobby.visible = not opened and _step == 2
		hero_select.visible = not opened and _step >= 3
		if _online_pill != null:
			_online_pill.visible = not opened and _step == 1
		if _server_popover != null and opened:
			_server_popover.visible = false
		options.visible = not opened
		if opened:
			close.grab_focus()
		elif front.visible:
			options.grab_focus())

func _style_language() -> void:
	for lang: String in _lang_buttons:
		var b: Button = _lang_buttons[lang]
		var active: bool = GameLocale.language == lang
		b.set_pressed_no_signal(active)
		var normal := Style.box(Color(0, 0, 0, 0), Style.GOLD if active else Color(0, 0, 0, 0), 0, 0, 4)
		normal.border_width_bottom = 2 if active else 0
		var focus := normal.duplicate() as StyleBoxFlat
		focus.border_color = Style.GOLD_BRIGHT
		focus.set_border_width_all(2)
		for pair: Array in [["normal", normal], ["pressed", normal], ["hover", normal], ["hover_pressed", normal], ["focus", focus]]:
			b.add_theme_stylebox_override(pair[0], pair[1])
		var fc := Style.TEXT if active else Style.MUTED
		for k: String in ["font_color", "font_pressed_color", "font_hover_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(k, fc)
		b.add_theme_font_override("font", UiTheme.label_font())
		b.add_theme_font_size_override("font_size", 14)


func _build_status() -> void:
	var holder := PanelContainer.new()
	holder.name = "StatusHolder"
	var status_box := Style.box(Color(UiTheme.SURFACE, 0.96), Color(0, 0, 0, 0), 0, UiTheme.RADIUS_S, 10)
	status_box.border_color = Style.WARN
	status_box.border_width_left = 2
	holder.add_theme_stylebox_override("panel", status_box)
	holder.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	holder.offset_left = -330
	holder.offset_right = 330
	holder.offset_top = 22
	holder.grow_horizontal = Control.GROW_DIRECTION_BOTH
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	front.add_child(holder)
	status_label = Style.label("", 14, Style.WARN)
	status_label.name = "StatusLabel"
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	holder.add_child(status_label)
	holder.visible = false


func _build_backdrop() -> void:
	_backdrop = TextureRect.new()
	_backdrop.name = "LobbyBackdrop"
	_backdrop.texture = WoodlandArt.LOGIN_BACKDROP
	_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	front.add_child(_backdrop)
	front.move_child(_backdrop, 0)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_studio_bg = ColorRect.new()
	_studio_bg.name = "StudioBackground"
	_studio_bg.color = Style.INK
	_studio_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	front.add_child(_studio_bg)
	front.move_child(_studio_bg, 1)
	_studio_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _style_session_panel() -> void:
	var small := UiTheme.panel(UiTheme.SURFACE, UiTheme.LINE_SOFT, UiTheme.RADIUS_M, 1)
	session_panel.add_theme_stylebox_override("panel", small)
	session_title.add_theme_font_override("font", UiTheme.title_font())

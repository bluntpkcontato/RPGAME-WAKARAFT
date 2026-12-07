extends Control
class_name MultiplayerHud

const CharacterCreator = preload("res://scripts/ui/character_creator.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")

@onready var lobby_center: CenterContainer = %LobbyCenter
@onready var name_input: LineEdit = %NameInput
@onready var character_creator: CharacterCreator = %CharacterCreator
@onready var address_input: LineEdit = %AddressInput
@onready var port_input: LineEdit = %PortInput
@onready var host_button: Button = %HostButton
@onready var join_button: Button = %JoinButton
@onready var status_label: Label = %StatusLabel

@onready var controls_label: Label = %ControlsLabel
@onready var session_panel: PanelContainer = %SessionPanel
@onready var session_title: Label = %SessionTitle
@onready var players_list_label: Label = %PlayersListLabel
@onready var leave_button: Button = %LeaveButton


func _ready() -> void:
	_apply_theme()
	host_button.pressed.connect(_on_host_pressed)
	join_button.pressed.connect(_on_join_pressed)
	leave_button.pressed.connect(_on_leave_pressed)

	NetworkManager.session_started.connect(_on_session_started)
	NetworkManager.session_ended.connect(_on_session_ended)
	NetworkManager.connection_failed.connect(_on_connection_failed)
	NetworkManager.players_changed.connect(_on_players_changed)

	_show_lobby("")


func _on_host_pressed() -> void:
	var port := _parse_port()
	if port <= 0:
		return

	_set_lobby_buttons_disabled(true)
	status_label.text = "Criando sala na porta %d... / Hosting on port %d..." % [port, port]
	var err := NetworkManager.host_game(port, name_input.text, character_creator.get_profile())
	if err != OK:
		_set_lobby_buttons_disabled(false)


func _on_join_pressed() -> void:
	var port := _parse_port()
	if port <= 0:
		return

	var address := address_input.text.strip_edges()
	if address.is_empty():
		address = "127.0.0.1"
		address_input.text = address

	_set_lobby_buttons_disabled(true)
	status_label.text = "Conectando em %s:%d... / Connecting..." % [address, port]
	var err := NetworkManager.join_game(address, port, name_input.text, character_creator.get_profile())
	if err != OK:
		_set_lobby_buttons_disabled(false)


func _on_leave_pressed() -> void:
	NetworkManager.leave_game("Você saiu da sala / Left session.")


func _on_session_started(is_host: bool) -> void:
	lobby_center.visible = false
	# The in-game HUD shows the controls now.
	controls_label.visible = false
	session_panel.visible = true
	_set_lobby_buttons_disabled(false)
	_release_focus()
	_update_session_header(is_host, NetworkManager.players.size())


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
		entries.append({
			"peer_id": int(peer_id),
			"slot": int(info.get("slot", 0)),
			"name": str(info.get("name", "Jogador")),
		})

	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["slot"]) < int(b["slot"])
	)

	var lines: PackedStringArray = []
	var local_id := multiplayer.get_unique_id()
	for entry in entries:
		var tag := " (Você)" if int(entry["peer_id"]) == local_id else ""
		var role := " [Host]" if int(entry["peer_id"]) == 1 else ""
		lines.append("P%d: %s%s%s" % [int(entry["slot"]) + 1, str(entry["name"]), role, tag])

	players_list_label.text = "\n".join(lines)


func _update_session_header(is_host: bool, count: int) -> void:
	var mode_label := "Host :%d" % NetworkManager.current_port if is_host else "Cliente"
	session_title.text = "%s — %d/%d" % [mode_label, count, NetworkManager.MAX_PLAYERS]


func _show_lobby(message: String) -> void:
	lobby_center.visible = true
	controls_label.visible = false
	session_panel.visible = false
	_set_lobby_buttons_disabled(false)
	status_label.text = message
	players_list_label.text = ""
	name_input.grab_focus()


func _set_lobby_buttons_disabled(disabled: bool) -> void:
	host_button.disabled = disabled
	join_button.disabled = disabled
	name_input.editable = not disabled
	character_creator.set_editable(not disabled)


func _parse_port() -> int:
	var raw := port_input.text.strip_edges()
	if not raw.is_valid_int():
		status_label.text = "Porta inválida (use 1024-65535) / Invalid port."
		return -1

	var port := raw.to_int()
	if port < 1024 or port > 65535:
		status_label.text = "Porta fora do intervalo (1024-65535) / Port out of range."
		return -1
	return port


func _release_focus() -> void:
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner != null:
		focus_owner.release_focus()


func _apply_theme() -> void:
	theme = UiTheme.build()
	var lobby_panel := lobby_center.get_child(0) as PanelContainer
	var frame := UiTheme.panel(UiTheme.TEAL, UiTheme.GOLD, 14, 3)
	frame.set_content_margin_all(24)
	lobby_panel.add_theme_stylebox_override("panel", frame)
	var small := UiTheme.panel(UiTheme.TEAL, UiTheme.GOLD, 10, 2)
	session_panel.add_theme_stylebox_override("panel", small)
	session_panel.offset_top = 190.0
	session_panel.offset_bottom = 330.0
	var gold := UiTheme.button(UiTheme.AMBER)
	for state: String in gold:
		join_button.add_theme_stylebox_override(state, gold[state])
	for button: Button in [host_button, join_button]:
		button.custom_minimum_size.y = 48
		button.add_theme_font_size_override("font_size", 20)
	var title := lobby_panel.find_child("Title", true, false) as Label
	if title != null:
		title.add_theme_font_override("font", UiTheme.title_font())
		title.add_theme_font_size_override("font_size", 30)
		title.add_theme_color_override("font_color", UiTheme.GOLD)
	var heading := lobby_panel.find_child("CharacterHeading", true, false) as Label
	if heading != null:
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		heading.add_theme_font_override("font", UiTheme.title_font())
		heading.add_theme_font_size_override("font_size", 18)
		heading.add_theme_color_override("font_color", UiTheme.TEXT)
	session_title.add_theme_font_override("font", UiTheme.title_font())
	session_title.add_theme_color_override("font_color", UiTheme.GOLD)

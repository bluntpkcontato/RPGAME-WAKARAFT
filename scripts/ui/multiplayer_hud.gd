extends Control
class_name MultiplayerHud

const CharacterCreator = preload("res://scripts/ui/character_creator.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const LobbyArt = preload("res://scripts/ui/lobby_art.gd")
const RANDOM_NAMES := [
	"Aventureiro", "Torvin", "Lia Folhaverde", "Grom Pedra-Viva", "Elara", "Duran Martelo",
	"Kael Vento-Norte", "Mira Cinzenta", "Borin", "Sylas", "Rhea do Ermo", "Thalia", "Ulfar", "Nyra",
]

@onready var lobby_center: CenterContainer = %LobbyCenter
@onready var name_input: LineEdit = %NameInput
@onready var character_creator: CharacterCreator = %CharacterCreator
@onready var address_input: LineEdit = %AddressInput
@onready var port_input: LineEdit = %PortInput
@onready var host_button: Button = %HostButton
@onready var join_button: Button = %JoinButton
@onready var resume_button: Button = %ResumeButton
@onready var status_label: Label = %StatusLabel

@onready var controls_label: Label = %ControlsLabel
@onready var session_panel: PanelContainer = %SessionPanel
@onready var session_title: Label = %SessionTitle
@onready var players_list_label: Label = %PlayersListLabel
@onready var leave_button: Button = %LeaveButton
@onready var dice_button: Button = %DiceButton

var _backdrop: TextureRect


func _ready() -> void:
	_apply_theme()
	# The name field sits at the top of the creator's right column.
	name_input.get_parent().get_parent().reparent(character_creator.name_slot, false)
	dice_button.pressed.connect(_on_dice_pressed)
	host_button.pressed.connect(_on_host_pressed)
	resume_button.pressed.connect(_on_host_pressed.bind(true))
	join_button.pressed.connect(_on_join_pressed)
	leave_button.pressed.connect(_on_leave_pressed)

	NetworkManager.session_started.connect(_on_session_started)
	NetworkManager.session_ended.connect(_on_session_ended)
	NetworkManager.connection_failed.connect(_on_connection_failed)
	NetworkManager.players_changed.connect(_on_players_changed)

	_show_lobby("")


func _on_host_pressed(resume := false) -> void:
	var port := _parse_port()
	if port <= 0:
		return
	var director := get_tree().get_first_node_in_group("director")
	if resume and (director == null or not director.call("prepare_saved_world")):
		_set_status("Nenhum mundo salvo pôde ser aberto / No saved world could be loaded")
		return

	_set_lobby_buttons_disabled(true)
	_set_status("Criando sala na porta %d... / Hosting on port %d..." % [port, port])
	var saved_host: Dictionary = director.call("saved_host_info") if resume else {}
	var err := NetworkManager.host_game(port, saved_host.get("name", name_input.text), saved_host.get("character", character_creator.get_profile()))
	if err != OK:
		if director != null:
			director.call("cancel_saved_world")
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
	_set_status("Conectando em %s:%d... / Connecting..." % [address, port])
	var err := NetworkManager.join_game(address, port, name_input.text, character_creator.get_profile())
	if err != OK:
		_set_lobby_buttons_disabled(false)


func _on_dice_pressed() -> void:
	var pick := name_input.text
	while pick == name_input.text:
		pick = RANDOM_NAMES[randi() % RANDOM_NAMES.size()]
	name_input.text = pick


func _on_leave_pressed() -> void:
	NetworkManager.leave_game("Você saiu da sala / Left session.")


func _on_session_started(is_host: bool) -> void:
	lobby_center.visible = false
	_backdrop.visible = false
	# The in-game HUD shows the controls now.
	controls_label.visible = false
	# The room (players, leave) lives in the in-game menu: Esc / Start.
	session_panel.visible = false
	_set_lobby_buttons_disabled(false)
	var director := get_tree().get_first_node_in_group("director")
	resume_button.visible = director != null and director.call("has_saved_world")
	_release_focus()
	_update_session_header(is_host, NetworkManager.players.size())


## Called by the game HUD's room menu.
func set_room_panel_visible(open: bool) -> void:
	session_panel.visible = open and NetworkManager.is_session_active()
	if session_panel.visible:
		# Sits to the right of the objectives column of the menu.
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
	_backdrop.visible = true
	controls_label.visible = false
	session_panel.visible = false
	_set_lobby_buttons_disabled(false)
	_set_status(message)
	players_list_label.text = ""
	name_input.grab_focus()


func _set_lobby_buttons_disabled(disabled: bool) -> void:
	host_button.disabled = disabled
	join_button.disabled = disabled
	resume_button.disabled = disabled
	name_input.editable = not disabled
	character_creator.set_editable(not disabled)


func _set_status(message: String) -> void:
	status_label.text = message
	status_label.visible = not message.is_empty()


func _parse_port() -> int:
	var raw := port_input.text.strip_edges()
	if not raw.is_valid_int():
		_set_status("Porta inválida (use 1024-65535) / Invalid port.")
		return -1

	var port := raw.to_int()
	if port < 1024 or port > 65535:
		_set_status("Porta fora do intervalo (1024-65535) / Port out of range.")
		return -1
	return port


func _release_focus() -> void:
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner != null:
		focus_owner.release_focus()


func _apply_theme() -> void:
	var built := UiTheme.build()
	_lobby_theme(built)
	theme = built
	_build_backdrop()

	var stack := lobby_center.get_node("LobbyStack")
	var plaque := stack.get_node("TitlePlaque") as PanelContainer
	var panel := stack.get_node("LobbyPanel") as PanelContainer
	var inner := panel.get_node("LobbyInner") as PanelContainer

	# Outer frame of dark stone and iron, inner teal field with a gold line.
	var stone := UiTheme.panel(Color(0.22, 0.23, 0.22, 0.98), Color(0.09, 0.09, 0.09), 18, 3)
	stone.set_content_margin_all(7)
	stone.shadow_size = 16
	stone.shadow_color = Color(0, 0, 0, 0.5)
	panel.add_theme_stylebox_override("panel", stone)
	var field := UiTheme.panel(Color(0.07, 0.16, 0.16, 0.98), UiTheme.GOLD, 13, 2)
	field.content_margin_left = 28
	field.content_margin_right = 28
	field.content_margin_top = 30
	field.content_margin_bottom = 16
	field.shadow_size = 0
	inner.add_theme_stylebox_override("panel", field)
	panel.add_child(LobbyArt.PanelDecor.new())

	# Wood-and-iron title plaque with a gold ribbon.
	var wood := UiTheme.panel(LobbyArt.WOOD, LobbyArt.WOOD_DARK, 12, 4)
	wood.content_margin_left = 40
	wood.content_margin_right = 40
	wood.content_margin_top = 12
	wood.content_margin_bottom = 12
	wood.shadow_size = 10
	plaque.add_theme_stylebox_override("panel", wood)
	plaque.add_child(LobbyArt.PlaqueDecor.new())
	var title := plaque.find_child("Title", true, false) as Label
	title.add_theme_font_override("font", UiTheme.title_font())
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", Color(0.96, 0.84, 0.58))
	title.add_theme_color_override("font_outline_color", Color(0.16, 0.09, 0.04))
	title.add_theme_constant_override("outline_size", 8)
	var badge := plaque.find_child("CoopBadge", true, false) as PanelContainer
	badge.add_theme_stylebox_override("panel", LobbyArt.ChevronBox.new(Color(0.86, 0.66, 0.24), Color(0.45, 0.3, 0.12), 12.0))
	var coop := badge.get_child(0) as Label
	coop.add_theme_font_override("font", UiTheme.title_font())
	coop.add_theme_font_size_override("font_size", 18)
	coop.add_theme_color_override("font_color", Color(0.2, 0.12, 0.05))
	coop.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))

	# "Seu personagem" heading between two gold lines.
	var heading_row := inner.find_child("HeadingRow", true, false) as HBoxContainer
	var heading := heading_row.get_node("CharacterHeading") as Label
	heading.add_theme_font_override("font", UiTheme.title_font())
	heading.add_theme_font_size_override("font_size", 20)
	heading.add_theme_color_override("font_color", UiTheme.TEXT)
	var left := LobbyArt.Divider.new(18.0)
	heading_row.add_child(left)
	heading_row.move_child(left, 0)
	heading_row.add_child(LobbyArt.Divider.new(18.0))

	# Labels with icons, a brighter name field and the dice button.
	_iconize(inner.find_child("NameLabel", true, false), "name")
	_iconize(inner.find_child("AddressLabel", true, false), "ip")
	_iconize(inner.find_child("PortLabel", true, false), "port")
	var name_style := (built.get_stylebox("normal", "LineEdit") as StyleBoxFlat).duplicate() as StyleBoxFlat
	name_style.border_color = UiTheme.GOLD
	name_style.set_border_width_all(2)
	name_input.add_theme_stylebox_override("normal", name_style)
	name_input.add_theme_font_size_override("font_size", 18)
	var dice := LobbyArt.Icon.new("dice", 26.0)
	dice_button.add_child(dice)
	dice.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)

	# Ornament between the character and the connection rows.
	var vbox := inner.get_node("LobbyVBox")
	var divider := LobbyArt.Divider.new(12.0)
	vbox.add_child(divider)
	vbox.move_child(divider, vbox.get_node("AddressRow").get_index())

	# Big chevron buttons with icons.
	_big_button(host_button, "host", UiTheme.GREEN)
	_big_button(join_button, "join", Color(0.8, 0.56, 0.17))

	var small := UiTheme.panel(UiTheme.TEAL, UiTheme.GOLD, 10, 2)
	session_panel.add_theme_stylebox_override("panel", small)
	session_panel.offset_top = 190.0
	session_panel.offset_bottom = 330.0
	session_title.add_theme_font_override("font", UiTheme.title_font())
	session_title.add_theme_color_override("font_color", UiTheme.GOLD)


## Lobby-only tweaks: darker fields with gold arrows for the pickers.
func _lobby_theme(built: Theme) -> void:
	var picker := UiTheme.button(Color(0.04, 0.1, 0.1))
	for state: String in picker:
		var box := picker[state] as StyleBoxFlat
		box.border_color = UiTheme.GOLD_DIM if state == "normal" or state == "disabled" else UiTheme.GOLD
		box.content_margin_top = 3
		box.content_margin_bottom = 3
		box.content_margin_left = 12
		box.shadow_size = 0
		built.set_stylebox(state, "OptionButton", box)
	built.set_font_size("font_size", "OptionButton", 15)
	built.set_icon("arrow", "OptionButton", _arrow_texture())
	# Open dropdown list: dark teal with a gold rim and a soft highlight.
	var popup := StyleBoxFlat.new()
	popup.bg_color = Color(0.035, 0.085, 0.085, 0.98)
	popup.border_color = UiTheme.GOLD_DIM
	popup.set_border_width_all(2)
	popup.set_corner_radius_all(4)
	popup.set_content_margin_all(6)
	popup.shadow_color = Color(0, 0, 0, 0.45)
	popup.shadow_size = 6
	built.set_stylebox("panel", "PopupMenu", popup)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(0.17, 0.3, 0.24)
	hover.border_color = UiTheme.GOLD
	hover.border_width_left = 3
	hover.set_corner_radius_all(2)
	built.set_stylebox("hover", "PopupMenu", hover)
	built.set_font_size("font_size", "PopupMenu", 15)
	built.set_color("font_color", "PopupMenu", Color(0.88, 0.85, 0.74))
	built.set_color("font_hover_color", "PopupMenu", Color(1, 0.93, 0.7))
	built.set_constant("v_separation", "PopupMenu", 6)
	built.set_constant("item_start_padding", "PopupMenu", 8)
	var line := built.get_stylebox("normal", "LineEdit") as StyleBoxFlat
	line.content_margin_top = 7
	line.content_margin_bottom = 7


func _arrow_texture() -> ImageTexture:
	var image := Image.create(14, 9, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for y in 9:
		for x in 14:
			var half := 7.0 - float(y) * 0.78
			if absf(float(x) - 6.5) <= half:
				image.set_pixel(x, y, UiTheme.GOLD)
	return ImageTexture.create_from_image(image)


func _iconize(label: Label, kind: String) -> void:
	if label == null:
		return
	var parent := label.get_parent()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	parent.move_child(row, label.get_index())
	label.reparent(row, false)
	row.add_child(LobbyArt.Icon.new(kind, 22.0))
	row.move_child(row.get_child(1), 0)
	label.add_theme_font_size_override("font_size", 15)


func _big_button(button: Button, kind: String, fill: Color) -> void:
	var states := {
		"normal": LobbyArt.ChevronBox.new(fill, UiTheme.GOLD, 18.0),
		"hover": LobbyArt.ChevronBox.new(fill.lightened(0.14), UiTheme.GOLD.lightened(0.3), 18.0),
		"pressed": LobbyArt.ChevronBox.new(fill.darkened(0.2), UiTheme.GOLD, 18.0),
		"disabled": LobbyArt.ChevronBox.new(fill.darkened(0.5), UiTheme.GOLD_DIM, 18.0),
		"focus": LobbyArt.ChevronBox.new(fill.lightened(0.14), UiTheme.GOLD.lightened(0.3), 18.0),
	}
	for state: String in states:
		button.add_theme_stylebox_override(state, states[state])
	var caption := button.text
	button.text = ""
	button.tooltip_text = caption
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_child(LobbyArt.Icon.new(kind, 30.0, Color(0.98, 0.94, 0.84)))
	var label := Label.new()
	label.text = caption
	label.add_theme_font_override("font", UiTheme.title_font())
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", Color(0.99, 0.96, 0.88))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.45))
	label.add_theme_constant_override("outline_size", 4)
	row.add_child(label)


## Soft dark vignette over the 3D world while the lobby is open.
func _build_backdrop() -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0, 0, 0, 0.0))
	gradient.set_color(1, Color(0.0, 0.03, 0.03, 0.62))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.05, 1.05)
	_backdrop = TextureRect.new()
	_backdrop.name = "LobbyBackdrop"
	_backdrop.texture = texture
	_backdrop.stretch_mode = TextureRect.STRETCH_SCALE
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)
	move_child(_backdrop, 0)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

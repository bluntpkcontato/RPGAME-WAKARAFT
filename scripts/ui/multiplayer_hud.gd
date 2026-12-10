extends Control
class_name MultiplayerHud
## Front-end flow before a session, in two steps:
##   1. Partida — create a room, join one, or continue a saved world
##                (connection settings only when the choice needs them).
##   2. Herói   — pick one of the ready heroes (hero_select.gd): lore, abilities,
##                the match summary and "Iniciar aventura".
## The old character creator stays in the scene, hidden: it still holds the
## profile sent to the server (class, race, 3D look for the F8 fallback).
## In a session it keeps the room panel (players, leave) for the Esc menu.

const CharacterCreator = preload("res://scripts/ui/character_creator.gd")
const HeroSelect = preload("res://scripts/ui/hero_select.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const LobbyArt = preload("res://scripts/ui/lobby_art.gd")
const Style = preload("res://scripts/ui/front_style.gd")

const MODES := {
	"host": {"title": "Criar sala / Create room", "text": "Você hospeda o mundo. Amigos entram pelo seu IP. / You host the world. Friends join with your IP.", "icon": "host"},
	"join": {"title": "Entrar em sala / Join room", "text": "Conecte-se ao mundo de um amigo. / Connect to a friend's world.", "icon": "join"},
	"resume": {"title": "Continuar mundo salvo / Continue saved world", "text": "Retome o último mundo salvo neste computador. / Resume the last world saved on this computer.", "icon": "port"},
}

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
## Mode cards of step 1 (they choose; "Continuar" goes on).
var host_button: Button
var join_button: Button
var resume_button: Button
var status_label: Label

var _start_screen: Control
var _backdrop: TextureRect
var _studio_bg: ColorRect
var _mode := "host"
var _step := 1
var _address_block: Control
var _port_block: Control
var _connection_box: Control
var _continue_button: Button
var _lang_buttons: Dictionary = {}
var _resume_prepared := false
var _was_in_session := false
var hero_select: Control


func _ready() -> void:
	var built := UiTheme.build()
	Style.popup_theme(built)
	theme = built
	name_input = character_creator.name_input
	dice_button = character_creator.dice_button
	_build_backdrop()
	hero_select = HeroSelect.new()
	hero_select.name = "HeroSelect"
	front.add_child(hero_select)
	hero_select.visible = false
	hero_select.hero_changed.connect(_on_hero_changed)
	hero_select.back_requested.connect(_on_creator_back)
	hero_select.start_requested.connect(_on_start_requested)
	_build_start_screen()
	_build_language_toggle()
	_build_status()
	_style_session_panel()
	for i in [_backdrop, _studio_bg, _start_screen, character_creator, hero_select]:
		front.move_child(i, front.get_child_count() - 1)
	front.move_child(front.get_node("LanguageToggle"), front.get_child_count() - 1)
	front.move_child(front.get_node("StatusHolder"), front.get_child_count() - 1)

	character_creator.back_requested.connect(_on_creator_back)
	character_creator.continue_requested.connect(_on_creator_continue)
	character_creator.start_requested.connect(_on_start_requested)
	leave_button.pressed.connect(_on_leave_pressed)

	NetworkManager.session_started.connect(_on_session_started)
	NetworkManager.session_ended.connect(_on_session_ended)
	NetworkManager.connection_failed.connect(_on_connection_failed)
	NetworkManager.players_changed.connect(_on_players_changed)

	_show_lobby("")


# --- Direct starts (the confirmation step and the tests use these) -------------

func start_host() -> void:
	_mode = "host"
	_begin()


func start_join() -> void:
	_mode = "join"
	_begin()


func start_resume() -> void:
	_mode = "resume"
	_begin()


func _begin() -> void:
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
			if NetworkManager.join_game(address, port, _display_name(), character_creator.get_profile()) != OK:
				_set_busy(false)
		_:
			var resume := _mode == "resume"
			if resume and not _resume_prepared and (director == null or not director.call("prepare_saved_world")):
				_set_status("Nenhum mundo salvo pôde ser aberto. / No saved world could be loaded.")
				return
			_set_busy(true)
			_set_status("Criando sala na porta %d… / Hosting on port %d…" % [port, port])
			var saved_host: Dictionary = director.call("saved_host_info") if resume else {}
			var err := NetworkManager.host_game(port, saved_host.get("name", _display_name()), saved_host.get("character", character_creator.get_profile()))
			if err != OK:
				if director != null:
					director.call("cancel_saved_world")
				_resume_prepared = false
				_set_busy(false)


func _display_name() -> String:
	var n := name_input.text.strip_edges()
	return n if not n.is_empty() else "Aventureiro"


# --- Step navigation ------------------------------------------------------------

func _go_to(step: int) -> void:
	_step = step
	# Step 3 (the old confirmation) is folded into the hero choice.
	_start_screen.visible = step == 1
	character_creator.visible = false
	hero_select.visible = step >= 2
	_studio_bg.visible = false
	_backdrop.visible = true
	if step >= 2:
		hero_select.set_session_text(_session_summary())
		hero_select.set_editable(true)
		_on_hero_changed(hero_select.selected_hero()["id"])
	_set_status("")
	await get_tree().process_frame
	if step == 1:
		(_mode_card(_mode) if not _mode_card(_mode).disabled else host_button).grab_focus()
	else:
		hero_select.focus_first()


## The chosen hero becomes the profile sent to the server: its class and race,
## and its name as the player name.
func _on_hero_changed(_id: String) -> void:
	var hero: Dictionary = hero_select.selected_hero()
	var profile: Dictionary = character_creator.get_profile()
	profile["class"] = hero["class"]
	profile["race"] = hero["race"]
	character_creator.set_profile(profile)
	name_input.text = str(hero["name"]).get_slice(" ", 0)


func _on_continue_pressed() -> void:
	if _parse_port() <= 0:
		return
	if _mode == "resume":
		var director := get_tree().get_first_node_in_group("director")
		if director == null or not director.call("prepare_saved_world"):
			_set_status("Nenhum mundo salvo pôde ser aberto. / No saved world could be loaded.")
			return
		_resume_prepared = true
		var saved: Dictionary = director.call("saved_host_info")
		character_creator.set_profile(saved.get("character", {}))
		hero_select.select_class(str(saved.get("character", {}).get("class", "arcanist")))
		_go_to(2)
		return
	_go_to(2)


func _on_creator_back() -> void:
	if _resume_prepared:
		var director := get_tree().get_first_node_in_group("director")
		if director != null:
			director.call("cancel_saved_world")
		_resume_prepared = false
	_go_to(1)


func _on_creator_continue() -> void:
	if name_input.text.strip_edges().is_empty():
		character_creator.call("_set_tab", "identity")
		name_input.grab_focus()
		_set_status("Dê um nome ao personagem. / Give your character a name.")
		return
	_go_to(3)


func _on_start_requested() -> void:
	_begin()


func _session_summary() -> String:
	var port := port_input.text.strip_edges()
	match _mode:
		"join":
			return "Entrar na sala %s:%s / Join room %s:%s" % [address_input.text.strip_edges(), port, address_input.text.strip_edges(), port]
		"resume":
			return "Continuar o mundo salvo (porta %s) / Continue the saved world (port %s)" % [port, port]
	return "Criar sala na porta %s, até 4 jogadores / Host a room on port %s, up to 4 players" % [port, port]


func _unhandled_input(event: InputEvent) -> void:
	if not front.visible:
		return
	if event.is_action_pressed("ui_cancel") and _step >= 2:
		_on_creator_back()
		get_viewport().set_input_as_handled()


# --- Session events -------------------------------------------------------------

func _on_leave_pressed() -> void:
	NetworkManager.leave_game("Você saiu da sala. / You left the room.")


func _on_session_started(is_host: bool) -> void:
	front.visible = false
	controls_label.visible = false
	session_panel.visible = false
	_resume_prepared = false
	_was_in_session = true
	_set_busy(false)
	_release_focus()
	_update_session_header(is_host, NetworkManager.players.size())


## Called by the game HUD's room menu.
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
	var mode_label := "Host :%d" % NetworkManager.current_port if is_host else "Cliente"
	session_title.text = "%s — %d/%d" % [mode_label, count, NetworkManager.MAX_PLAYERS]


func _show_lobby(message: String) -> void:
	front.visible = true
	controls_label.visible = false
	session_panel.visible = false
	players_list_label.text = ""
	_set_busy(false)
	_refresh_resume_card()
	# A failed attempt stays on the confirmation step so it can be retried;
	# leaving a session (or the first boot) returns to the match setup.
	var step := 3 if _step == 3 and not _was_in_session else 1
	_was_in_session = false
	_go_to(step)
	_set_status(message)


func _refresh_resume_card() -> void:
	var director := get_tree().get_first_node_in_group("director")
	var has_save: bool = director != null and director.call("has_saved_world")
	resume_button.disabled = not has_save
	resume_button.tooltip_text = "" if has_save else "Nenhum mundo salvo neste computador. / No world saved on this computer."
	if not has_save and _mode == "resume":
		_select_mode("host")


func _set_busy(busy: bool) -> void:
	for b: Button in [host_button, join_button, _continue_button]:
		b.disabled = busy
	if not busy:
		_refresh_resume_card()
	else:
		resume_button.disabled = true
	character_creator.set_editable(not busy)
	if hero_select != null:
		hero_select.set_editable(not busy)


func _set_status(message: String) -> void:
	status_label.text = message
	status_label.get_parent().visible = not message.is_empty()


func _parse_port() -> int:
	var raw := port_input.text.strip_edges()
	if not raw.is_valid_int() or raw.to_int() < 1024 or raw.to_int() > 65535:
		_set_status("Porta inválida: use um número de 1024 a 65535. / Invalid port: use a number from 1024 to 65535.")
		if _step != 1:
			_go_to(1)
		port_input.grab_focus()
		return -1
	return raw.to_int()


func _release_focus() -> void:
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner != null:
		focus_owner.release_focus()


# --- Step 1: match setup -----------------------------------------------------------

func _build_start_screen() -> void:
	_start_screen = Control.new()
	_start_screen.name = "StartScreen"
	_start_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_start_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	front.add_child(_start_screen)
	front.move_child(_start_screen, 1)

	var column := VBoxContainer.new()
	column.name = "Column"
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	column.custom_minimum_size = Vector2(540, 0)
	column.offset_left = -270
	column.offset_right = 270
	column.offset_top = -318
	column.offset_bottom = 318
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 12)
	_start_screen.add_child(column)

	var title := Style.label("Ecos do Ermo", 56, Style.GOLD_BRIGHT, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.add_theme_constant_override("shadow_outline_size", 8)
	column.add_child(title)
	var sub := Style.label("Sobrevivência cooperativa · 1 a 4 jogadores / Cooperative survival · 1 to 4 players", 16, Style.TEXT_SOFT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 14)
	column.add_child(gap)

	var step := Style.caption("Passo 1 de 2 · Partida / Step 1 of 2 · Match")
	step.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(step)
	for mode: String in MODES:
		var card := _mode_card_node(mode)
		column.add_child(card)
		match mode:
			"host":
				host_button = card
			"join":
				join_button = card
			"resume":
				resume_button = card

	_connection_box = PanelContainer.new()
	_connection_box.name = "Connection"
	_connection_box.add_theme_stylebox_override("panel", Style.box(Color(0.04, 0.055, 0.05, 0.85), Style.LINE, 1, 8, 16))
	column.add_child(_connection_box)
	var conn := HBoxContainer.new()
	conn.add_theme_constant_override("separation", 12)
	_connection_box.add_child(conn)
	_address_block = VBoxContainer.new()
	_address_block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address_block.add_theme_constant_override("separation", 6)
	_address_block.add_child(Style.caption("Endereço do anfitrião / Host address"))
	address_input = LineEdit.new()
	address_input.name = "AddressInput"
	address_input.text = "127.0.0.1"
	address_input.placeholder_text = "127.0.0.1"
	address_input.custom_minimum_size = Vector2(0, 40)
	Style.style_field(address_input)
	_address_block.add_child(address_input)
	conn.add_child(_address_block)
	_port_block = VBoxContainer.new()
	_port_block.custom_minimum_size = Vector2(130, 0)
	_port_block.add_theme_constant_override("separation", 6)
	_port_block.add_child(Style.caption("Porta / Port"))
	port_input = LineEdit.new()
	port_input.name = "PortInput"
	port_input.text = "7000"
	port_input.placeholder_text = "7000"
	port_input.max_length = 5
	port_input.custom_minimum_size = Vector2(0, 40)
	Style.style_field(port_input)
	_port_block.add_child(port_input)
	conn.add_child(_port_block)

	_continue_button = Style.button("Continuar / Continue", "primary", 50)
	_continue_button.name = "ContinueButton"
	_continue_button.pressed.connect(_on_continue_pressed)
	column.add_child(_continue_button)
	address_input.text_submitted.connect(func(_t: String) -> void: _on_continue_pressed())
	port_input.text_submitted.connect(func(_t: String) -> void: _on_continue_pressed())
	_select_mode("host")


func _mode_card_node(mode: String) -> Button:
	var spec: Dictionary = MODES[mode]
	var card := Button.new()
	card.name = mode.capitalize() + "Card"
	card.toggle_mode = true
	card.focus_mode = Control.FOCUS_ALL
	card.custom_minimum_size = Vector2(0, 74)
	card.pressed.connect(_select_mode.bind(mode))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 16)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 20
	row.offset_right = -20
	card.add_child(row)
	var icon := LobbyArt.Icon.new(spec["icon"], 28.0, Style.GOLD)
	icon.name = "Icon"
	row.add_child(icon)
	var texts := VBoxContainer.new()
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 2)
	row.add_child(texts)
	var t := Style.label(spec["title"], 19, Style.TEXT, true)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_child(t)
	var d := Style.label(spec["text"], 13, Style.MUTED)
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	texts.add_child(d)
	return card


func _mode_card(mode: String) -> Button:
	return {"host": host_button, "join": join_button, "resume": resume_button}[mode]


func _select_mode(mode: String) -> void:
	_mode = mode
	for m: String in MODES:
		var card := _mode_card(m)
		if card == null:
			continue
		var active := m == mode
		card.set_pressed_no_signal(active)
		var normal := Style.box(Color(0.1, 0.13, 0.12, 0.92) if active else Color(0.055, 0.07, 0.065, 0.82), Style.GOLD if active else Style.LINE, 2 if active else 1, 10, 0)
		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = Color(0.12, 0.155, 0.145, 0.95)
		hover.border_color = Style.GOLD if active else Style.LINE_STRONG
		var focus := normal.duplicate() as StyleBoxFlat
		focus.border_color = Style.GOLD_BRIGHT
		focus.set_border_width_all(2)
		var disabled := normal.duplicate() as StyleBoxFlat
		disabled.bg_color = Color(0.04, 0.05, 0.05, 0.6)
		for pair: Array in [["normal", normal], ["pressed", normal], ["hover", hover], ["hover_pressed", hover], ["focus", focus], ["disabled", disabled]]:
			card.add_theme_stylebox_override(pair[0], pair[1])
		card.modulate.a = 0.5 if card.disabled else 1.0
	if _address_block != null:
		_address_block.visible = mode == "join"
		_continue_button.text = "Continuar / Continue" if mode == "resume" else "Criar personagem / Create character"


func _build_language_toggle() -> void:
	var row := HBoxContainer.new()
	row.name = "LanguageToggle"
	row.add_theme_constant_override("separation", 0)
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	row.offset_left = -132
	row.offset_right = -24
	row.offset_top = 22
	row.offset_bottom = 54
	front.add_child(row)
	for lang: String in ["pt", "en"]:
		var b := Button.new()
		b.name = "Lang_" + lang
		b.text = lang.to_upper()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_ALL
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = "Português" if lang == "pt" else "English"
		b.pressed.connect(func() -> void:
			GameLocale.set_language(lang)
			_style_language())
		row.add_child(b)
		_lang_buttons[lang] = b
	GameLocale.language_changed.connect(func(_l: String) -> void: _style_language())
	_style_language()


func _style_language() -> void:
	var first := true
	for lang: String in _lang_buttons:
		var b: Button = _lang_buttons[lang]
		var active: bool = GameLocale.language == lang
		b.set_pressed_no_signal(active)
		var normal := Style.box(Style.GOLD if active else Color(0.05, 0.065, 0.06, 0.85), Style.GOLD if active else Style.LINE_STRONG, 1, 0, 4)
		normal.corner_radius_top_left = 6 if first else 0
		normal.corner_radius_bottom_left = 6 if first else 0
		normal.corner_radius_top_right = 0 if first else 6
		normal.corner_radius_bottom_right = 0 if first else 6
		var focus := normal.duplicate() as StyleBoxFlat
		focus.border_color = Style.GOLD_BRIGHT
		focus.set_border_width_all(2)
		for pair: Array in [["normal", normal], ["pressed", normal], ["hover", normal], ["hover_pressed", normal], ["focus", focus]]:
			b.add_theme_stylebox_override(pair[0], pair[1])
		var fc := Style.ON_GOLD if active else Style.TEXT_SOFT
		for k: String in ["font_color", "font_pressed_color", "font_hover_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(k, fc)
		b.add_theme_font_size_override("font_size", 14)
		first = false


func _build_status() -> void:
	var holder := PanelContainer.new()
	holder.name = "StatusHolder"
	holder.add_theme_stylebox_override("panel", Style.box(Color(0.05, 0.06, 0.055, 0.94), Style.WARN.darkened(0.3), 1, 6, 10))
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


## Step 1 dims the living world behind the menu; steps 2-3 sit on a neutral
## studio background so nothing competes with the character.
func _build_backdrop() -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.0, 0.02, 0.02, 0.55))
	gradient.set_color(1, Color(0.0, 0.015, 0.015, 0.86))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 1.0)
	_backdrop = TextureRect.new()
	_backdrop.name = "LobbyBackdrop"
	_backdrop.texture = texture
	_backdrop.stretch_mode = TextureRect.STRETCH_SCALE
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
	var small := UiTheme.panel(UiTheme.TEAL, UiTheme.GOLD, 10, 2)
	session_panel.add_theme_stylebox_override("panel", small)
	session_title.add_theme_font_override("font", UiTheme.title_font())
	session_title.add_theme_color_override("font_color", UiTheme.GOLD)

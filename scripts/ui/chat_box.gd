extends Control
## Conversa no canto de baixo, à esquerda. Fechada, as linhas novas aparecem sobre o
## jogo, poucas e pequenas, e somem; aberta (Enter, U ou /), mostra o histórico e o campo de digitar.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const GmCommands = preload("res://scripts/game/gm_commands.gd")

const WIDTH := 340.0
const LOG_HEIGHT := 140.0
## Fechada: só as últimas linhas, num quadro estreito.
const SMALL_WIDTH := 280.0
const SMALL_LINES := 3
const MAX_LINES := 120
const HOLD := 8.0            # segundos na tela depois da última linha
const FADE := 1.2

## O HUD responde se dá para abrir agora (nenhuma outra tela aberta).
var may_open := Callable()
var typing := false
var _chat: Node
var _panel: PanelContainer
var _log: RichTextLabel
var _hint: Label
var _entry_frame: PanelContainer
var _entry: LineEdit
var _quiet := 999.0
var _sent: Array[String] = []
var _sent_at := 0
var _options: Array = []
var _option := -1
var _head := ""
var _completing := false


func _ready() -> void:
	name = "ChatBox"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED      # " / " digitado não é troca de idioma
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	offset_left = 16
	offset_right = 16 + WIDTH
	offset_top = -340
	offset_bottom = -112
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_END
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", UiTheme.SPACE_XS)
	add_child(column)
	_panel = PanelContainer.new()
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(_panel)
	_log = RichTextLabel.new()
	_log.custom_minimum_size = Vector2(WIDTH - 20, LOG_HEIGHT)
	_log.bbcode_enabled = false      # o que as pessoas escrevem é sempre só texto
	_log.scroll_following = true
	_log.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_log.focus_mode = Control.FOCUS_NONE
	_log.add_theme_font_size_override("normal_font_size", UiTheme.FONT_SMALL)
	_log.add_theme_color_override("font_outline_color", Color(UiTheme.CHARCOAL, 0.9))
	_log.add_theme_constant_override("outline_size", 6)
	_panel.add_child(_log)
	_hint = Kit.label("", UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.max_lines_visible = 2
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.add_theme_color_override("font_outline_color", Color(UiTheme.CHARCOAL, 0.9))
	column.add_child(_hint)
	_entry = LineEdit.new()
	_entry.max_length = 200
	_entry.placeholder_text = "Escreva para a sala (use / para comandos)"
	_entry.add_theme_font_size_override("font_size", UiTheme.FONT_SMALL)
	_entry.text_submitted.connect(_on_submitted)
	_entry.text_changed.connect(func(_t: String) -> void: _reset_options())
	column.add_child(_entry)
	_show_open(false)


func _process(delta: float) -> void:
	if _chat == null:
		_chat = get_tree().get_first_node_in_group("chat")
		if _chat != null:
			_chat.connect("line_added", _on_line)
			_chat.connect("gm_changed", func(_on: bool) -> void: _update_hint())
			NetworkManager.session_ended.connect(_on_session_ended)
	if typing and not _entry.has_focus():
		close()
	_quiet += delta
	if not typing:
		var line := _log.get_theme_font("normal_font").get_height(UiTheme.FONT_SMALL)
		_log.custom_minimum_size.y = clampf(_log.get_content_height(), line, line * SMALL_LINES)
		_panel.visible = _quiet < HOLD + FADE
	_panel.modulate.a = 1.0 if typing else clampf(1.0 - (_quiet - HOLD) / FADE, 0.0, 1.0)


func open(start := "") -> void:
	typing = true
	_show_open(true)
	_entry.text = start
	_entry.grab_focus()
	_entry.edit()
	_entry.caret_column = start.length()
	_sent_at = _sent.size()
	_reset_options()


func close() -> void:
	typing = false
	_entry.release_focus()
	_quiet = 0.0
	_show_open(false)


func _show_open(on: bool) -> void:
	_entry.visible = on
	_hint.visible = on
	_log.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE
	_log.scroll_active = on
	_log.custom_minimum_size = Vector2((WIDTH if on else SMALL_WIDTH) - 16, LOG_HEIGHT if on else 20.0)
	_panel.visible = on or _quiet < HOLD + FADE
	var glass := StyleBoxFlat.new()
	glass.bg_color = Color(UiTheme.CHARCOAL, 0.62 if on else 0.3)
	glass.set_corner_radius_all(UiTheme.RADIUS_M)
	glass.set_content_margin_all(UiTheme.SPACE_S)
	glass.content_margin_top = UiTheme.SPACE_XS
	glass.content_margin_bottom = UiTheme.SPACE_XS
	_panel.add_theme_stylebox_override("panel", glass)
	if not on:
		_log.scroll_to_line(maxi(0, _log.get_line_count() - 1))


func _on_submitted(text: String) -> void:
	text = text.strip_edges()
	if not text.is_empty():
		if _sent.is_empty() or _sent[-1] != text:
			_sent.append(text)
			if _sent.size() > 30:
				_sent.pop_front()
		_chat.call("send", text)
	if text == "/ajuda":      # a lista é comprida: continua aberta para ler
		_set_text("")
		_entry.edit.call_deferred()
		return
	close()


func _on_line(kind: String, who: String, slot: int, text: String) -> void:
	if _log.get_paragraph_count() > MAX_LINES:
		_log.remove_paragraph(0)
	if not _log.get_parsed_text().is_empty():
		_log.newline()
	if kind == "say":
		_log.push_color(UiTheme.PARTY_COLORS[clampi(slot, 0, UiTheme.PARTY_COLORS.size() - 1)])
		_log.add_text(who + ": ")
		_log.pop()
		_log.add_text(text)
	else:
		_log.push_color({"ok": UiTheme.OK, "error": UiTheme.DANGER}.get(kind, UiTheme.WARN))
		_log.add_text(text)
		_log.pop()
	# texto comprido fica mais tempo
	_quiet = -minf(text.length() / 40.0, 12.0)


func _on_session_ended(_reason: String) -> void:
	_log.clear()
	_sent.clear()
	if typing:
		close()
	_quiet = 999.0


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if typing and event is InputEventMouseButton and event.pressed and not get_global_rect().has_point(event.position):
		close()   # clicar no mundo volta ao jogo
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed:
		return
	var key: Key = event.keycode
	if not typing:
		if event.echo or event.alt_pressed or event.ctrl_pressed or not (key in [KEY_ENTER, KEY_KP_ENTER] or KeyBinds.hit(event, "chat") or event.unicode == 47):
			return
		# a tela de entrada, já escondida, às vezes ainda guarda o foco: esse não conta
		var focused := get_viewport().gui_get_focus_owner()
		if (focused is LineEdit or focused is TextEdit) and focused.is_visible_in_tree():
			return
		if not may_open.is_valid() or not may_open.call():
			return
		open("/" if event.unicode == 47 else "")
		get_viewport().set_input_as_handled()
		return
	match key:
		KEY_ESCAPE:
			close()
		KEY_TAB:
			_complete(-1 if event.shift_pressed else 1)
		KEY_UP, KEY_DOWN:
			_recall(-1 if key == KEY_UP else 1)
		_:
			return
	get_viewport().set_input_as_handled()


func _recall(way: int) -> void:
	_sent_at = clampi(_sent_at + way, 0, _sent.size())
	_set_text(_sent[_sent_at] if _sent_at < _sent.size() else "")
	_reset_options()


func _set_text(text: String) -> void:
	_entry.text = text
	_entry.caret_column = text.length()


func _reset_options() -> void:
	var found: Array = GmCommands.suggest(_entry.text, _chat != null and bool(_chat.get("gm_here")))
	_head = found[0]
	_options = found[1]
	_option = -1
	_update_hint()


## Tab passa pelas opções.
func _complete(way: int) -> void:
	if _options.is_empty():
		return
	_option = posmod(_option + way, _options.size()) if _option >= 0 else (0 if way > 0 else _options.size() - 1)
	_set_text(_head + str(_options[_option]))
	if _options.size() == 1:
		_set_text(_entry.text + " ")
		_reset_options()
	else:
		_update_hint()


func _update_hint() -> void:
	var text := _entry.text
	if not text.begins_with("/"):
		_hint.text = "Enter envia · Esc fecha"
		return
	var command := GmCommands.slug(text.substr(1).get_slice(" ", 0))
	if text.contains(" ") and GmCommands.COMMANDS.has(command) and (_options.is_empty() or text.ends_with(" ") and _options.size() > 40):
		_hint.text = str(GmCommands.COMMANDS[command]["use"])
	elif _options.is_empty():
		_hint.text = "Nenhum comando com esse nome. /ajuda mostra todos."
	else:
		var from := maxi(_option, 0)
		_hint.text = "Tab: " + "  ".join(_options.slice(from, from + 8))

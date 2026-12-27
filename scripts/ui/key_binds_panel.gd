extends VBoxContainer
## Personalizar teclas (Configurações > Controles): clicar na vaga e apertar a tecla ou o botão do mouse.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const Style = preload("res://scripts/ui/front_style.gd")

var _buttons := {}       # ação -> [botão, botão]
var _rows: VBoxContainer
var _note: Label
var _reset: Button
var _asking := ""        # ação que espera a tecla
var _slot := 0


func _ready() -> void:
	name = "KeyBindsPanel"
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_theme_constant_override("separation", 6)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	add_child(head)
	_note = Style.label("", 14, Style.TEXT_SOFT)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.custom_minimum_size.y = 48
	head.add_child(_note)
	_reset = Kit.button("Voltar ao padrão / Reset to default", "secondary")
	_reset.name = "ResetKeys"
	_reset.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_reset.pressed.connect(func() -> void:
		_stop()
		KeyBinds.reset()
		_say("As teclas voltaram ao padrão. / Keys are back to default."))
	head.add_child(_reset)
	# a lista rola sozinha: o aviso de cima fica sempre à vista
	var scroll := ScrollContainer.new()
	scroll.name = "KeyList"
	scroll.custom_minimum_size.y = 252
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_right", 12)
	scroll.add_child(pad)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 6)
	pad.add_child(_rows)
	for group: Array in KeyBinds.GROUPS:
		_rows.add_child(Style.label(group[0], 16, Style.GOLD, true))
		for row: Array in group[1]:
			_add_row(row[0], row[1])
	_rows.add_child(Style.label("Esc, Enter e F11 não mudam. O controle continua igual. / Esc, Enter and F11 stay fixed. Gamepad is unchanged.", 13, Style.TEXT_SOFT))
	KeyBinds.changed.connect(refresh)
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree():
			_stop())
	_help()
	refresh()


func _add_row(action: String, title: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_rows.add_child(row)
	var text := Style.label(title, 15, Style.TEXT)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(text)
	_buttons[action] = []
	for slot in 2:
		var b := Button.new()
		b.name = "%s_%d" % [action, slot]
		b.custom_minimum_size = Vector2(104, 34)
		b.focus_mode = Control.FOCUS_NONE      # Espaço e setas têm de virar tecla, não clique
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.clip_text = true
		b.pressed.connect(_ask.bind(action, slot))
		row.add_child(b)
		_buttons[action].append(b)


func refresh() -> void:
	_reset.disabled = KeyBinds.is_default()
	for action: String in _buttons:
		var none: bool = KeyBinds.binds[action] == [0, 0]
		for slot in 2:
			var b := _buttons[action][slot] as Button
			var code: int = KeyBinds.binds[action][slot]
			var waiting := action == _asking and slot == _slot
			b.text = ("Press..." if GameLocale.language == "en" else "Aperte...") if waiting else {KeyBinds.LEFT: "Clique esq.", KeyBinds.RIGHT: "Clique dir.", KeyBinds.MIDDLE: "Botão do meio"}.get(code, KeyBinds.key_name(code))
			if GameLocale.language == "en" and not waiting:
				b.text = {KeyBinds.LEFT: "Left click", KeyBinds.RIGHT: "Right click", KeyBinds.MIDDLE: "Middle click", KEY_SPACE: "Space"}.get(code, b.text)
			var mine: bool = code != KeyBinds.defaults[action][slot]
			var edge := Style.GOLD_BRIGHT if waiting else UiTheme.DANGER if none and slot == 0 else Style.GOLD if mine else UiTheme.LINE_SOFT
			for state: String in ["normal", "hover", "pressed"]:
				b.add_theme_stylebox_override(state, Style.box(Color(Style.RAISED, 0.95 if waiting or state != "normal" else 0.5), edge, 2 if waiting else 1, 4, 6))
			b.add_theme_color_override("font_color", Style.GOLD_BRIGHT if waiting or mine else Style.TEXT if code != 0 else Style.TEXT_SOFT)


func _help() -> void:
	_say("Clique em uma tecla para trocar. Cada ação pode ter duas. / Click a key to change it. Each action can have two.")


func _say(text: String) -> void:
	_note.text = text


func _ask(action: String, slot: int) -> void:
	_asking = action
	_slot = slot
	var parts: PackedStringArray = str(KeyBinds.titles[action]).split(" / ")
	_say("%s: aperte a tecla ou o botão do mouse. Backspace deixa vazio, Esc cancela. / %s: press a key or mouse button. Backspace clears it, Esc cancels." % [parts[0], parts[1]])
	refresh()


func _stop() -> void:
	if _asking.is_empty():
		return
	_asking = ""
	_help()
	refresh()


func _input(event: InputEvent) -> void:
	if _asking.is_empty() or not (event is InputEventKey or event is InputEventMouseButton):
		return
	get_viewport().set_input_as_handled()      # nada passa para a tela enquanto espera
	if not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey and KEY_ESCAPE in [event.physical_keycode, event.keycode]:
		_stop()
		return
	var code := KeyBinds.code_of(event)
	if event is InputEventKey and KEY_BACKSPACE in [event.physical_keycode, event.keycode]:
		code = 0
	elif code == 0:
		if event is InputEventMouseButton:
			_say("A roda do mouse é do zoom. Escolha outra. / The mouse wheel is for zoom. Pick another.")
		else:
			_say("Essa tecla é fixa. Escolha outra. / That key is fixed. Pick another.")
		return
	var action := _asking
	_asking = ""
	var gave := KeyBinds.assign(action, _slot, code)
	refresh()
	if gave.is_empty():
		_say("Pronto, já está valendo. / Done, it works now.")
		return
	var other: PackedStringArray = str(KeyBinds.titles[gave]).split(" / ")
	if KeyBinds.binds[gave] == [0, 0]:
		_say("Pronto. \"%s\" usava essa tecla e ficou sem nenhuma. / Done. \"%s\" used that key and now has none." % [other[0], other[1]])
	else:
		_say("Pronto. \"%s\" usava essa tecla e agora usa %s. / Done. \"%s\" used that key and now uses %s." % [other[0], KeyBinds.label(gave), other[1], KeyBinds.label(gave)])

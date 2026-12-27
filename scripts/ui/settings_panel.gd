extends VBoxContainer
## Painel de Configurações estilo RPG (Vídeo, Áudio, Idioma e Atalhos).
## Conecta diretamente aos autoloads RenderQuality, SoundManager e GameLocale,
## salvando cada ajuste automaticamente em disco.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const Style = preload("res://scripts/ui/front_style.gd")

const DISPLAY_MODES := [
	["windowed", "Janela / Windowed"],
	["fullscreen", "Tela Cheia / Fullscreen"],
	["exclusive", "Exclusiva / Exclusive"],
]
const QUALITY_LEVELS := [
	["low", "Baixo / Low"],
	["medium", "Médio / Medium"],
	["high", "Alto / High"],
]
const FPS_OPTIONS := [
	[0, "Auto"],
	[30, "30"],
	[60, "60"],
	[90, "90"],
	[120, "120"],
]
const AUDIO_BUSES := [
	["Master", "Volume Geral / Master"],
	["Music", "Música / Music"],
	["SFX", "Efeitos / SFX"],
	["Ambience", "Ambiente / Ambience"],
]
var _pages: Array[ScrollContainer] = []
var _nav: Array[Button] = []
var _display_picker: OptionButton
var _quality_picker: OptionButton
var _fps_picker: OptionButton
var _lang_btns := {}
var _vsync_btn: Button
var _show_fps_btn: Button
var _shake_btn: Button
var _audio_sliders := {}
var _audio_labels := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_theme_constant_override("separation", UiTheme.SPACE_S)
	_build()
	if RenderQuality.has_signal("settings_changed"):
		RenderQuality.settings_changed.connect(refresh)
	GameLocale.language_changed.connect(func(_l: String) -> void: refresh())
	refresh()


func refresh() -> void:
	_select_value(_display_picker, RenderQuality.display_mode)
	_select_value(_quality_picker, RenderQuality.quality)
	_select_value(_fps_picker, RenderQuality.fps_cap)
	for lang: String in _lang_btns:
		_set_pill(_lang_btns[lang], GameLocale.language == lang)
	if _vsync_btn != null:
		_vsync_btn.set_pressed_no_signal(RenderQuality.vsync)
	if _show_fps_btn != null:
		_show_fps_btn.set_pressed_no_signal(RenderQuality.show_fps)
	if _shake_btn != null:
		_shake_btn.set_pressed_no_signal(RenderQuality.screen_shake)
	for bus: String in _audio_sliders:
		var val := SoundManager.get_bus_volume(bus)
		var sl := _audio_sliders[bus] as HSlider
		if sl != null:
			sl.set_value_no_signal(val)
		var lbl := _audio_labels.get(bus) as Label
		if lbl != null:
			lbl.text = "%d%%" % roundi(val * 100.0)


func _build() -> void:
	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation", 22)
	add_child(layout)
	var nav := VBoxContainer.new()
	nav.custom_minimum_size.x = 165
	nav.add_theme_constant_override("separation", 6)
	layout.add_child(nav)
	var divider := VSeparator.new()
	layout.add_child(divider)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(content)
	for title: String in ["Vídeo / Video", "Áudio / Audio", "Idioma / Language", "Controles / Controls"]:
		var tab := Style.button(title, "ghost", 40)
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab.pressed.connect(_select_page.bind(_nav.size()))
		nav.add_child(tab)
		_nav.append(tab)
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size = Vector2(0, 360)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.follow_focus = true
		content.add_child(scroll)
		_pages.append(scroll)
		var pad := MarginContainer.new()
		pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pad.add_theme_constant_override("margin_right", 14)
		pad.add_theme_constant_override("margin_bottom", 8)
		scroll.add_child(pad)
		var section := VBoxContainer.new()
		section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		section.add_theme_constant_override("separation", 8)
		pad.add_child(section)
	var body := _pages[0].get_child(0).get_child(0) as VBoxContainer
	body.add_child(Style.label("Vídeo / Video", 22, Style.TEXT, true))
	_display_picker = _setting_picker(body, "Modo de tela / Display mode", DISPLAY_MODES, "DisplayMode", func(value: Variant) -> void: RenderQuality.set_display_mode(str(value)))
	_quality_picker = _setting_picker(body, "Qualidade gráfica / Graphics", QUALITY_LEVELS, "GraphicsQuality", func(value: Variant) -> void: RenderQuality.set_quality(str(value)))
	_fps_picker = _setting_picker(body, "Limite de FPS / FPS cap", FPS_OPTIONS, "FpsCap", func(value: Variant) -> void: RenderQuality.set_fps_cap(int(value)))
	_vsync_btn = _setting_toggle(body, "V-Sync", "VsyncToggle", func(value: bool) -> void: RenderQuality.set_vsync(value))
	_show_fps_btn = _setting_toggle(body, "Mostrar FPS / Show FPS", "ShowFpsToggle", func(value: bool) -> void: RenderQuality.set_show_fps(value))
	_shake_btn = _setting_toggle(body, "Tremor da câmera / Camera shake", "ShakeToggle", func(value: bool) -> void: RenderQuality.set_screen_shake(value))

	# --- Áudio ---
	body = _pages[1].get_child(0).get_child(0) as VBoxContainer
	body.add_child(Style.label("Áudio / Audio", 22, Style.TEXT, true))
	for pair: Array in AUDIO_BUSES:
		var bus: String = pair[0]
		var arow := HBoxContainer.new()
		arow.add_theme_constant_override("separation", 10)
		body.add_child(arow)
		var name_l := Kit.label(str(pair[1]), UiTheme.FONT_SMALL, UiTheme.TEXT)
		name_l.custom_minimum_size.x = 165
		arow.add_child(name_l)
		var slider := HSlider.new()
		slider.name = "Slider_" + bus
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		Style.style_slider(slider)
		slider.value_changed.connect(func(v: float) -> void:
			SoundManager.set_bus_volume(bus, v, true)
			(_audio_labels[bus] as Label).text = "%d%%" % roundi(v * 100.0))
		arow.add_child(slider)
		var pct := Kit.figure("80%", UiTheme.FONT_SMALL, UiTheme.GOLD)
		pct.custom_minimum_size.x = 42
		pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		arow.add_child(pct)
		_audio_sliders[bus] = slider
		_audio_labels[bus] = pct

	# --- Idioma ---
	body = _pages[2].get_child(0).get_child(0) as VBoxContainer
	body.add_child(Style.label("Idioma do jogo / Game language", 22, Style.TEXT, true))
	var lang_row := HFlowContainer.new()
	lang_row.add_theme_constant_override("h_separation", 8)
	lang_row.add_theme_constant_override("v_separation", 8)
	body.add_child(lang_row)
	for pair: Array in [["pt", "Português (PT)"], ["en", "English (EN)"]]:
		var code: String = pair[0]
		var btn := Kit.button(str(pair[1]), "secondary")
		btn.name = "LangBtn_" + code
		btn.pressed.connect(func() -> void: GameLocale.set_language(code))
		lang_row.add_child(btn)
		_lang_btns[code] = btn

	# --- Controles: cada um escolhe as teclas ---
	body = _pages[3].get_child(0).get_child(0) as VBoxContainer
	body.add_child(Style.label("Controles / Controls", 22, Style.TEXT, true))
	body.add_child(preload("res://scripts/ui/key_binds_panel.gd").new())
	_select_page(0)


func _labeled_row(parent: VBoxContainer, title: String) -> HFlowContainer:
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", 5)
	parent.add_child(group)
	group.add_child(Style.label(title, 14, Style.TEXT_SOFT))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	group.add_child(row)
	return row


func _setting_row(parent: VBoxContainer, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 40
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var label := Style.label(title, 16, Style.TEXT)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	return row


func _setting_picker(parent: VBoxContainer, title: String, options: Array, node_name: String, change: Callable) -> OptionButton:
	var row := _setting_row(parent, title)
	var picker := OptionButton.new()
	picker.name = node_name
	picker.custom_minimum_size = Vector2(190, 38)
	Style.style_field(picker)
	for pair: Array in options:
		picker.add_item(str(pair[1]))
		picker.set_item_metadata(picker.item_count - 1, pair[0])
	picker.item_selected.connect(func(index: int) -> void: change.call(picker.get_item_metadata(index)))
	row.add_child(picker)
	return picker


func _setting_toggle(parent: VBoxContainer, title: String, node_name: String, change: Callable) -> CheckButton:
	var row := _setting_row(parent, title)
	var toggle := CheckButton.new()
	toggle.name = node_name
	toggle.custom_minimum_size = Vector2(64, 40)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		toggle.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	toggle.add_theme_stylebox_override("focus", Style.box(Color.TRANSPARENT, Style.GOLD, 1, 4, 0))
	toggle.toggled.connect(change)
	row.add_child(toggle)
	return toggle


func _select_value(picker: OptionButton, value: Variant) -> void:
	if picker == null:
		return
	for i in picker.item_count:
		if picker.get_item_metadata(i) == value:
			picker.select(i)
			return


func _set_pill(btn: Button, active: bool) -> void:
	Style.style_button(btn, "primary" if active else "secondary")
	btn.set_pressed_no_signal(active)


func _select_page(index: int) -> void:
	for i in _pages.size():
		_pages[i].visible = i == index
		var active := i == index
		var normal := Style.box(Color("#361513", 0.94) if active else Color(0, 0, 0, 0), Style.GOLD if active else Color(0, 0, 0, 0), 1 if active else 0, 3, 10)
		if active:
			normal.border_width_left = 3
		normal.content_margin_left = 14
		normal.content_margin_right = 12
		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = Color("#4a1d1a", 0.96) if active else Color(Style.RAISED, 0.55)
		var focus := normal.duplicate() as StyleBoxFlat
		focus.border_color = Style.GOLD_BRIGHT
		focus.set_border_width_all(1)
		for pair: Array in [["normal", normal], ["hover", hover], ["pressed", hover], ["hover_pressed", hover], ["disabled", normal], ["focus", focus]]:
			_nav[i].add_theme_stylebox_override(pair[0], pair[1])
		_nav[i].add_theme_color_override("font_color", Style.GOLD_BRIGHT if active else Style.TEXT_SOFT)
		_nav[i].add_theme_color_override("font_hover_color", Style.TEXT)
		_nav[i].add_theme_font_override("font", UiTheme.label_font())
		_nav[i].add_theme_font_size_override("font_size", 15)

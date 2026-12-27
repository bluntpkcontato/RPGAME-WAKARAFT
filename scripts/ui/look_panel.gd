extends PanelContainer
## Aparência do personagem, sem raça: abas Rosto / Cabelo / Corpo / Roupa / Ajustes finos,
## montadas a partir de HeroAppearance (TABS, CHOICES, COLORS, SLIDERS). Cada mudança vale
## na hora no boneco 3D girando ao lado e fica salva em user://hero_appearance.cfg.

signal look_changed(look: Dictionary)
signal tab_selected(id: String)

const HeroAppearance = preload("res://scripts/player/hero_appearance.gd")
const WoodlandArt = preload("res://scripts/ui/woodland_art.gd")
const Style = preload("res://scripts/ui/front_style.gd")

var look: Dictionary = HeroAppearance.defaults()
var _tab := 0
var _tabs_row: HFlowContainer
var _fields: VBoxContainer
var _tab_buttons: Array[Button] = []


func _init() -> void:
	add_theme_stylebox_override("panel", Style.sanctuary_panel(18))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	add_child(col)
	col.add_child(Style.label("Aparência / Appearance", 24, Style.TEXT, true))
	_tabs_row = HFlowContainer.new()
	_tabs_row.add_theme_constant_override("separation", 4)
	col.add_child(_tabs_row)
	for i in HeroAppearance.TABS.size():
		var tab: Dictionary = HeroAppearance.TABS[i]
		var button := Button.new()
		button.text = str({"rosto": "Rosto / Face", "cabelo": "Cabelo / Hair", "corpo": "Corpo / Body", "roupa": "Roupa / Outfit", "ajustes": "Ajustes / Details"}.get(tab["id"], tab["label"]))
		var tiles := {"rosto": 1, "cabelo": 2, "corpo": 3, "roupa": 4, "ajustes": 0}
		var index: int = tiles[tab["id"]]
		var icon := AtlasTexture.new()
		icon.atlas = preload("res://assets/ui/art/character_tabs.png")
		icon.region = Rect2((index % 3) * 96, floori(index / 3.0) * 96, 96, 96)
		button.icon = icon
		button.add_theme_constant_override("icon_max_width", 20)
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_ALL
		button.add_theme_font_size_override("font_size", 13)
		button.pressed.connect(_select_tab.bind(i))
		_tabs_row.add_child(button)
		_tab_buttons.append(button)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_fields = VBoxContainer.new()
	_fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fields.add_theme_constant_override("separation", 12)
	scroll.add_child(_fields)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	col.add_child(bar)
	var random := Style.button("Aleatório / Random", "secondary", 38)
	random.name = "RandomLook"
	random.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	random.pressed.connect(func() -> void: set_look(HeroAppearance.randomized(), true))
	bar.add_child(random)
	var reset := Style.button("Padrão / Default", "secondary", 38)
	reset.name = "ResetLook"
	reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset.pressed.connect(func() -> void: set_look(HeroAppearance.defaults(), true))
	bar.add_child(reset)
	_select_tab(0)


func set_look(value: Dictionary, announce := false) -> void:
	look = HeroAppearance.normalize(value)
	_rebuild_fields()
	if announce:
		look_changed.emit(look)


func _select_tab(index: int) -> void:
	_tab = index
	tab_selected.emit(str(HeroAppearance.TABS[index]["id"]))
	for i in _tab_buttons.size():
		_tab_buttons[i].button_pressed = i == index
		Style.style_tab(_tab_buttons[i], i == index)
	_rebuild_fields()


func _rebuild_fields() -> void:
	for child in _fields.get_children():
		_fields.remove_child(child)
		child.queue_free()
	var fields: Array = HeroAppearance.TABS[_tab]["fields"]
	for field: String in fields:
		if field in HeroAppearance.FEMININE_FIELDS and not HeroAppearance.is_feminine(look):
			continue
		match HeroAppearance.kind(field):
			"choice":
				if HeroAppearance.creator_options(field).size() > 1:
					_add_choice(field)
			"color":
				_add_color(field)
			"slider":
				_add_slider(field)


func _title(field: String) -> Label:
	var en := {"face_shape": "Face shape", "skin": "Skin tone", "look": "Expression", "eyes": "Pupil", "eye_color": "Eye color", "hair": "Hairstyle", "hair_color": "Hair color", "body_type": "Body type", "nose": "Nose", "nose_size": "Nose size", "ears": "Ears", "bust": "Bust", "hips": "Hips", "top_color": "Top color", "height": "Height", "weight": "Weight", "muscle": "Muscle", "helm": "Helmet", "top": "Top", "gloves": "Gloves", "bottom": "Bottom", "bottom_color": "Bottom color", "feet": "Footwear", "jaw_width": "Jaw width", "chin_length": "Chin length", "cheeks_full": "Cheeks", "brow_ridge": "Brow", "face_width": "Face width"}
	var title := str(HeroAppearance.LABELS.get(field, field))
	if en.has(field):
		title += " / " + str(en[field])
	return Style.label(title, 15, Style.TEXT_SOFT)


func _add_choice(field: String) -> void:
	_fields.add_child(_title(field))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	_fields.add_child(flow)
	for option: Array in HeroAppearance.creator_options(field):
		var button := Button.new()
		button.text = str(option[1])
		button.toggle_mode = true
		button.button_pressed = look.get(field) == option[0]
		Style.style_chip(button, button.button_pressed)
		button.focus_mode = Control.FOCUS_ALL
		button.add_theme_font_size_override("font_size", 14)
		button.pressed.connect(_pick.bind(field, option[0]))
		flow.add_child(button)


func _add_color(field: String) -> void:
	_fields.add_child(_title(field))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	_fields.add_child(flow)
	for option: Array in HeroAppearance.creator_options(field):
		var swatch := Button.new()
		swatch.custom_minimum_size = Vector2(30, 30)
		swatch.tooltip_text = str(option[1])
		swatch.focus_mode = Control.FOCUS_ALL
		var chosen: bool = look.get(field) == option[0]
		var fill := HeroAppearance.color(field, option[0])
		for state: String in ["normal", "hover", "pressed"]:
			swatch.add_theme_stylebox_override(state, Style.box(fill, Style.GOLD_BRIGHT if chosen else Style.LINE_STRONG, 3 if chosen else 1, 15, 0))
		swatch.pressed.connect(_pick.bind(field, option[0]))
		flow.add_child(swatch)


func _add_slider(field: String) -> void:
	_fields.add_child(_title(field))
	var limits: Array = HeroAppearance.SLIDERS[field]
	var slider := HSlider.new()
	slider.min_value = limits[0]
	slider.max_value = limits[1]
	slider.step = 0.01
	slider.value = float(look.get(field, limits[2]))
	slider.custom_minimum_size = Vector2(0, 24)
	slider.focus_mode = Control.FOCUS_ALL
	Style.style_slider(slider)
	slider.value_changed.connect(func(v: float) -> void:
		look[field] = v
		look_changed.emit(look))
	_fields.add_child(slider)


func _pick(field: String, id: String) -> void:
	look[field] = id
	_rebuild_fields()
	look_changed.emit(look)

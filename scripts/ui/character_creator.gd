extends HBoxContainer

const Catalog = preload("res://scripts/player/character_catalog.gd")
const Avatar = preload("res://scripts/player/character_avatar.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const LobbyArt = preload("res://scripts/ui/lobby_art.gd")
const FIELD_LABELS := {
	"race": "Raça / Race",
	"class": "Classe / Class",
	"hair": "Cabelo / Hair",
	"hair_color": "Cor do cabelo / Hair color",
	"beard": "Barba / Beard",
	"skin": "Pele / Skin",
	"outfit": "Roupa / Outfit",
	"eyes": "Olhos / Eyes",
	"eye_color": "Cor dos olhos / Eye color",
	"ears": "Orelhas / Ears",
	"nose": "Nariz / Nose",
	"mouth": "Boca / Mouth",
}
const BODY_FIELDS := ["race", "class", "hair", "hair_color", "beard", "skin", "outfit"]
const FACE_FIELDS := ["eyes", "eye_color", "ears", "nose", "mouth"]

@onready var _fields: GridContainer = %Fields
@onready var _avatar: Avatar = %CharacterAvatar
@onready var _camera: Camera3D = %PreviewCamera
@onready var _rotate_left: Button = %RotateLeft
@onready var _rotate_right: Button = %RotateRight
@onready var name_slot: VBoxContainer = %NameSlot

var _pickers: Dictionary = {}
var _rows: Dictionary = {}
var _tab_buttons: Dictionary = {}
var _active_tab := "body"
var _info: Label


func _ready() -> void:
	_camera.look_at(Vector3(0, 0.78, 0))
	_rotate_left.pressed.connect(_avatar.rotate_y.bind(TAU / 8.0))
	_rotate_right.pressed.connect(_avatar.rotate_y.bind(-TAU / 8.0))
	_frame_preview()
	for button: Button in [_rotate_left, _rotate_right]:
		var icon := LobbyArt.Icon.new("rotate_left" if button == _rotate_left else "rotate_right", 22.0)
		button.add_child(icon)
		icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_build_tabs()
	for field: String in FIELD_LABELS:
		_add_picker(field)
	_set_tab("body")
	_info = Label.new()
	_info.name = "BuildInfo"
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(0, 36)
	_info.add_theme_font_size_override("font_size", 13)
	_info.add_theme_color_override("font_color", Color(0.85, 0.82, 0.7))
	$RightColumn.add_child(_info)
	_update_preview()


func get_profile() -> Dictionary:
	var profile := {}
	for field: String in _pickers:
		var picker: OptionButton = _pickers[field]
		profile[field] = picker.get_selected_metadata()
	return Catalog.normalize(profile)


func set_editable(editable: bool) -> void:
	for picker: OptionButton in _pickers.values():
		picker.disabled = not editable


## Puts the 3D preview inside the stone arch.
func _frame_preview() -> void:
	var frame := $PreviewColumn/PreviewFrame as Control
	var arch := LobbyArt.ArchFrame.new()
	arch.name = "PreviewArch"
	$PreviewColumn.add_child(arch)
	$PreviewColumn.move_child(arch, 0)
	frame.reparent(arch, false)


func _build_tabs() -> void:
	var tabs := HBoxContainer.new()
	tabs.name = "AppearanceTabs"
	tabs.add_theme_constant_override("separation", 8)
	var specs := [
		["body", "Corpo / Body"],
		["face", "Rosto / Face"],
	]
	for spec in specs:
		var key: String = spec[0]
		var button := Button.new()
		button.name = key.capitalize() + "Tab"
		button.text = spec[1]
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0, 30)
		button.add_theme_font_size_override("font_size", 14)
		button.pressed.connect(_set_tab.bind(key))
		tabs.add_child(button)
		_tab_buttons[key] = button
	var fields_idx := _fields.get_index()
	$RightColumn.add_child(tabs)
	$RightColumn.move_child(tabs, fields_idx)


func _set_tab(tab: String) -> void:
	_active_tab = tab
	for key: String in _tab_buttons:
		var btn: Button = _tab_buttons[key]
		var active := key == tab
		btn.set_pressed_no_signal(active)
		btn.modulate = Color(1.0, 0.96, 0.82) if active else Color(0.62, 0.68, 0.66)
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#b88635") if active else Color("#1c3234")
		style.border_color = Color("#f2d07b") if active else Color("#3c5b59")
		style.set_border_width_all(2 if active else 1)
		style.set_corner_radius_all(6)
		btn.add_theme_stylebox_override("normal", style)
		btn.add_theme_stylebox_override("pressed", style)
		btn.add_theme_stylebox_override("hover", style)
		btn.add_theme_color_override("font_color", Color("#19130b") if active else Color("#c8d6d0"))
		btn.add_theme_color_override("font_pressed_color", Color("#19130b") if active else Color("#c8d6d0"))
		btn.add_theme_color_override("font_hover_color", Color("#19130b") if active else Color("#e6f0ec"))
	var visible_fields: Array = BODY_FIELDS if tab == "body" else FACE_FIELDS
	for field: String in _pickers:
		var show := field in visible_fields
		(_rows[field] as Control).visible = show
		(_pickers[field] as Control).visible = show
	# Smoothly frame the head on the Face tab (orthogonal camera faces +Z from -Z).
	if tab == "face":
		_camera.position = Vector3(0.55, 1.52, -3.6)
		_camera.size = 0.92
		_camera.look_at(Vector3(0.0, 1.24, 0.0))
	else:
		_camera.position = Vector3(2.0, 2.15, -4.0)
		_camera.size = 2.05
		_camera.look_at(Vector3(0.0, 0.78, 0.0))


func _add_picker(field: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(LobbyArt.Icon.new(field, 22.0))
	var label := Label.new()
	label.text = FIELD_LABELS[field]
	label.add_theme_font_size_override("font_size", 15)
	row.add_child(label)
	_fields.add_child(row)

	var picker := OptionButton.new()
	picker.name = field.capitalize() + "Picker"
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.custom_minimum_size = Vector2(250, 29)
	var options: Dictionary = Catalog.OPTIONS[field]
	for option: String in options:
		picker.add_item(options[option])
		picker.set_item_metadata(picker.item_count - 1, option)
	picker.select(0)
	picker.item_selected.connect(_update_preview)
	_fields.add_child(picker)
	_rows[field] = row
	_pickers[field] = picker


## Colored squares next to skin, hair color, eye color and outfit options.
func _refresh_swatches(profile: Dictionary) -> void:
	var tables := {
		"skin": Catalog.ORC_SKIN_COLORS if profile.get("race") == "orc" else Catalog.SKIN_COLORS,
		"hair_color": Catalog.HAIR_COLORS,
		"eye_color": Catalog.EYE_COLORS,
		"outfit": Catalog.OUTFIT_COLORS,
	}
	for field: String in tables:
		var picker: OptionButton = _pickers.get(field)
		if picker == null:
			continue
		var table: Dictionary = tables[field]
		for i in picker.item_count:
			var key: String = picker.get_item_metadata(i)
			if table.has(key):
				picker.set_item_icon(i, _swatch(table[key]))


func _swatch(color: Color) -> Texture2D:
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.85, 0.68, 0.35))
	image.fill_rect(Rect2i(2, 2, 12, 12), color)
	return ImageTexture.create_from_image(image)


func _update_preview(_index: int = 0) -> void:
	var profile := get_profile()
	_avatar.set_profile(profile)
	_refresh_swatches(profile)
	if _info != null:
		var kit := GameData.class_kit(profile["class"])
		var perks := GameData.race_perks(profile["race"])
		_info.text = "%s · Vida %d · Especial: %s\n%s" % [
			str(kit["name"]).split(" / ")[0],
			int(float(kit["max_health"]) + float(perks.get("health_bonus", 0.0))),
			str(kit["special"]["name"]).split(" / ")[0],
			str(perks["perk"]).split(" / ")[0],
		]

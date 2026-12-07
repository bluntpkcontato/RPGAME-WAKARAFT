extends HBoxContainer

const Catalog = preload("res://scripts/player/character_catalog.gd")
const Avatar = preload("res://scripts/player/character_avatar.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const FIELD_LABELS := {
	"race": "Raça / Race",
	"class": "Classe / Class",
	"hair": "Cabelo / Hair",
	"hair_color": "Cor do cabelo / Hair color",
	"beard": "Barba / Beard",
	"skin": "Pele / Skin",
	"outfit": "Roupa / Outfit",
}

@onready var _fields: GridContainer = %Fields
@onready var _avatar: Avatar = %CharacterAvatar
@onready var _camera: Camera3D = %PreviewCamera
@onready var _rotate_left: Button = %RotateLeft
@onready var _rotate_right: Button = %RotateRight

var _pickers: Dictionary = {}
var _info: Label


func _ready() -> void:
	_camera.look_at(Vector3(0, 0.87, 0))
	_rotate_left.pressed.connect(_avatar.rotate_y.bind(TAU / 8.0))
	_rotate_right.pressed.connect(_avatar.rotate_y.bind(-TAU / 8.0))
	for field: String in FIELD_LABELS:
		_add_picker(field)
	_info = Label.new()
	_info.name = "BuildInfo"
	_info.custom_minimum_size = Vector2(220, 0)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.add_theme_font_size_override("font_size", 13)
	_info.add_theme_color_override("font_color", Color(0.85, 0.82, 0.7))
	$PreviewColumn.add_child(_info)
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


func _add_picker(field: String) -> void:
	var label := Label.new()
	label.text = FIELD_LABELS[field]
	_fields.add_child(label)

	var picker := OptionButton.new()
	picker.name = field.capitalize() + "Picker"
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var options: Dictionary = Catalog.OPTIONS[field]
	for option: String in options:
		picker.add_item(options[option])
		picker.set_item_metadata(picker.item_count - 1, option)
	picker.select(0)
	picker.item_selected.connect(_update_preview)
	_fields.add_child(picker)
	_pickers[field] = picker


func _update_preview(_index: int = 0) -> void:
	var profile := get_profile()
	_avatar.set_profile(profile)
	if _info != null:
		var kit := GameData.class_kit(profile["class"])
		var perks := GameData.race_perks(profile["race"])
		_info.text = "%s\n%s · Vida %d\nEspecial: %s" % [
			str(perks["perk"]).split(" / ")[0],
			str(kit["name"]).split(" / ")[0],
			int(float(kit["max_health"]) + float(perks.get("health_bonus", 0.0))),
			str(kit["special"]["name"]).split(" / ")[0],
		]

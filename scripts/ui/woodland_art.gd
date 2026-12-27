extends RefCounted
## Camadas de arte pintada da nova direção madeira, metal gasto e pergaminho.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")

const KEY_SHADER := preload("res://shaders/ui_magenta_key.gdshader")
const LOGO := preload("res://assets/ui/art/ecos_logo.png")
const LOGIN_BACKDROP := preload("res://assets/ui/art/login_backdrop.png")
const SANCTUARY_BACKDROP := preload("res://assets/ui/art/sanctuary_backdrop.png")
const QUEST_BANNER := preload("res://assets/ui/art/quest_banner.png")
const LOGIN := preload("res://assets/ui/art/login_board.png")
const PAUSE := preload("res://assets/ui/art/pause_board.png")
const MISSION := preload("res://assets/ui/art/mission_board.png")

const CREATOR_FRAME := preload("res://assets/ui/art/creator_frame.png")
const VITALS_FRAME := preload("res://assets/ui/art/vitals_frame.png")

const CLASS_CRESTS := {
	"guardian": preload("res://assets/ui/art/crest_guardian.png"),
	"arcanist": preload("res://assets/ui/art/crest_arcanist.png"),
	"ranger": preload("res://assets/ui/art/crest_ranger.png"),
	"druid": preload("res://assets/ui/art/crest_druid.png"),
	"necromancer": preload("res://assets/ui/art/crest_necromancer.png"),
}


static func class_crest(class_id: String) -> Texture2D:
	return CLASS_CRESTS.get(class_id, CLASS_CRESTS["guardian"]) as Texture2D


static func four_star_icon(size := 16, fill := Color("#e3c79a"), outline := Color("#120e0c")) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(size - 1, size - 1) * 0.5
	var r_out := float(size) * 0.44
	var r_in := float(size) * 0.14
	for y in size:
		for x in size:
			var p := Vector2(x, y) - c
			var ax := absf(p.x)
			var ay := absf(p.y)
			# Superellipse/astroid-like 4-pointed star distance in first quadrant
			var d_fill := (ax / r_out) + (ay / r_in) if ax >= ay else (ay / r_out) + (ax / r_in)
			var d_cross := maxf(ax + ay, 0.0) / (r_in * 2.2)
			var inside := d_fill <= 1.0 or d_cross <= 1.0
			var border := (d_fill <= 1.18 or d_cross <= 1.18) and not inside
			if inside:
				img.set_pixel(x, y, fill)
			elif border:
				img.set_pixel(x, y, outline)
	return ImageTexture.create_from_image(img)

static func frame(texture: Texture2D, border: int, padding: int) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = texture
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		box.set_texture_margin(side, border)
	box.set_content_margin_all(padding)
	return box


static func plate(kind: String, mouse := Control.MOUSE_FILTER_IGNORE) -> TextureRect:
	var texture: Texture2D = {
		"logo": LOGO,
		"login": LOGIN,
		"pause": PAUSE,
		"mission": MISSION,
	}.get(kind, null)
	var plate := TextureRect.new()
	plate.name = "WoodlandArt_" + kind.capitalize()
	plate.texture = texture
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	plate.mouse_filter = mouse
	plate.material = _key_material() if kind != "logo" else null
	return plate


static func _key_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = KEY_SHADER
	return mat


static func transparent_style() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0)
	box.border_color = Color(0, 0, 0, 0)
	box.set_border_width_all(0)
	box.set_content_margin_all(0)
	return box


static func text_field(placeholder := "") -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = placeholder
	field.add_theme_stylebox_override("normal", transparent_style())
	field.add_theme_stylebox_override("focus", transparent_style())
	field.add_theme_stylebox_override("read_only", transparent_style())
	field.add_theme_color_override("font_color", Color("#f4dfad"))
	field.add_theme_color_override("font_placeholder_color", Color(0.88, 0.78, 0.58, 0.72))
	field.add_theme_color_override("caret_color", Color("#f7cf70"))
	field.add_theme_font_override("font", UiTheme.label_font())
	field.add_theme_font_size_override("font_size", 18)
	field.add_theme_constant_override("minimum_character_width", 0)
	return field


static func hit_button(name: String, rect: Rect2, callback: Callable) -> Button:
	var button := Button.new()
	button.name = name
	button.set_anchors_preset(Control.PRESET_CENTER)
	button.position = rect.position
	button.size = rect.size
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.text = ""
	for state: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		button.add_theme_stylebox_override(state, transparent_style())
	var focus := transparent_style()
	focus.border_color = Color("#f1c967")
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)
	button.pressed.connect(callback)
	return button

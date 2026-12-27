extends RefCounted
## Woodland front-end: carved walnut and metal brackets from the original
## login/pause mockups, gold for the primary action and quiet wooden chips.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")

const INK := Color("#120e0c")
const PANEL := Color("#1c1410")
const RAISED := Color("#291d16")
const RAISED_HOVER := Color("#3a281e")
const FIELD := Color("#110d0b")
const LINE := Color("#4e4842")
const LINE_STRONG := Color("#8a7961")
const GOLD := Color("#e3c79a")
const GOLD_BRIGHT := Color("#f5e0bc")
const TEXT := Color("#efe0c2")
const TEXT_SOFT := Color("#c6b69d")
const MUTED := Color("#9e907c")
const ON_GOLD := UiTheme.CHARCOAL
const WARN := UiTheme.WARN
const DANGER := UiTheme.DANGER
const PRIMARY := Color("#8b2b26")
const PRIMARY_HOVER := Color("#a83831")

const SPACE := 8


static func box(fill: Color, border := Color(0, 0, 0, 0), width := 0, radius := 6, margin := 12) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.border_color = border
	b.set_border_width_all(width)
	b.set_corner_radius_all(radius)
	b.set_content_margin_all(margin)
	b.anti_aliasing = true
	return b


static func label(text: String, size := 15, color := TEXT, title := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	if title:
		l.add_theme_font_override("font", UiTheme.title_font())
	return l


static func caption(text: String) -> Label:
	var l := label(text, 12, MUTED)
	l.add_theme_font_override("font", UiTheme.label_font())
	l.uppercase = true
	return l


## kind: "primary" (moss plate), "secondary" (outlined), "ghost" (text only).
static func button(text: String, kind := "primary", height := 44) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, height)
	b.focus_mode = Control.FOCUS_ALL
	style_button(b, kind)
	return b


static func style_button(b: Button, kind := "primary") -> void:
	var fill := PRIMARY if kind == "primary" else RAISED if kind == "secondary" else Color(0, 0, 0, 0)
	var border := LINE_STRONG if kind == "primary" else LINE_STRONG if kind == "secondary" else Color(0, 0, 0, 0)
	var normal := box(fill, border, 0 if kind == "ghost" else 1, UiTheme.RADIUS_S, 10)
	normal.content_margin_left = 22
	normal.content_margin_right = 22
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = PRIMARY_HOVER if kind == "primary" else RAISED_HOVER
	if kind == "secondary":
		hover.border_color = GOLD
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = fill.darkened(0.15) if kind != "ghost" else RAISED
	var focus := box(Color(0, 0, 0, 0), GOLD_BRIGHT, 1, UiTheme.RADIUS_S, 0)
	focus.expand_margin_left = 3
	focus.expand_margin_right = 3
	focus.expand_margin_top = 3
	focus.expand_margin_bottom = 3
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = RAISED if kind == "primary" else fill
	disabled.border_color = LINE
	for pair: Array in [["normal", normal], ["hover", hover], ["pressed", pressed], ["focus", focus], ["disabled", disabled], ["hover_pressed", hover]]:
		b.add_theme_stylebox_override(pair[0], pair[1] if kind == "ghost" else UiTheme.woodland_button(kind, pair[0], 16, 6))
	var text_color := UiTheme.TEXT_ON_FILL if kind == "primary" else TEXT
	b.add_theme_color_override("font_color", text_color)
	b.add_theme_color_override("font_hover_color", UiTheme.TEXT_ON_FILL)
	b.add_theme_color_override("font_pressed_color", text_color)
	b.add_theme_color_override("font_focus_color", text_color)
	b.add_theme_color_override("font_disabled_color", MUTED)
	b.add_theme_color_override("font_outline_color", Color("#2a160d"))
	b.add_theme_constant_override("outline_size", 2)
	b.add_theme_font_override("font", UiTheme.label_font())
	b.add_theme_font_size_override("font_size", 17 if kind == "primary" else 15)


## Flat tab with an underline when active.
static func style_tab(b: Button, active: bool) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.content_margin_top = 8
	normal.content_margin_bottom = 9
	normal.content_margin_left = 4
	normal.content_margin_right = 4
	normal.border_color = GOLD if active else Color(0, 0, 0, 0)
	normal.border_width_bottom = 2
	var hover := normal.duplicate() as StyleBoxFlat
	hover.border_color = GOLD if active else LINE_STRONG
	var focus := normal.duplicate() as StyleBoxFlat
	focus.border_color = GOLD if active else Color(GOLD_BRIGHT, 0.55)
	for pair: Array in [["normal", normal], ["hover", hover], ["pressed", normal], ["hover_pressed", hover], ["focus", focus]]:
		b.add_theme_stylebox_override(pair[0], pair[1])
	var color := TEXT if active else MUTED
	for key: String in ["font_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(key, color)
	b.add_theme_color_override("font_hover_color", TEXT)
	b.add_theme_font_override("font", UiTheme.label_font())
	b.add_theme_font_size_override("font_size", 14)


## Dense choice chips stay compact: the elaborate forged buttons are reserved
## for primary actions and class cards, not every tiny face/hair option.
static func style_chip(b: Button, active := false) -> void:
	var normal := box(Color("#6b221e") if active else Color("#201814"), GOLD if active else LINE, 1, 3, 6)
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = normal.bg_color.lightened(0.14)
	hover.border_color = GOLD_BRIGHT if active else LINE_STRONG
	var focus := box(Color.TRANSPARENT, GOLD_BRIGHT, 1, 3, 0)
	for pair: Array in [["normal", normal], ["hover", hover], ["pressed", normal], ["hover_pressed", hover], ["disabled", normal], ["focus", focus]]:
		b.add_theme_stylebox_override(pair[0], pair[1])
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_pressed_color", TEXT)
	b.add_theme_color_override("font_hover_color", GOLD_BRIGHT)
	b.add_theme_font_override("font", UiTheme.label_font())


static func style_field(c: Control) -> void:
	var normal := box(FIELD, LINE_STRONG, 1, UiTheme.RADIUS_S, 10)
	normal.content_margin_top = 8
	normal.content_margin_bottom = 8
	var hover := normal.duplicate() as StyleBoxFlat
	hover.border_color = LINE_STRONG
	var focus := normal.duplicate() as StyleBoxFlat
	focus.border_color = GOLD
	if c is LineEdit:
		c.add_theme_stylebox_override("normal", normal)
		c.add_theme_stylebox_override("focus", focus)
		c.add_theme_stylebox_override("read_only", normal)
		c.add_theme_color_override("font_color", TEXT)
		c.add_theme_color_override("font_placeholder_color", MUTED)
		c.add_theme_color_override("caret_color", GOLD_BRIGHT)
		c.add_theme_font_size_override("font_size", 16)
	elif c is Button:
		for pair: Array in [["normal", normal], ["hover", hover], ["pressed", hover], ["focus", focus], ["disabled", normal], ["hover_pressed", hover]]:
			c.add_theme_stylebox_override(pair[0], pair[1])
		c.add_theme_color_override("font_color", TEXT)
		c.add_theme_color_override("font_hover_color", Color.WHITE)
		c.add_theme_color_override("font_focus_color", TEXT)
		c.add_theme_color_override("font_pressed_color", TEXT)
		c.add_theme_font_size_override("font_size", 15)


static func style_slider(s: HSlider) -> void:
	var track := box(LINE, Color(0, 0, 0, 0), 0, 2, 0)
	track.content_margin_top = 2
	track.content_margin_bottom = 2
	var filled := box(GOLD, Color(0, 0, 0, 0), 0, 2, 0)
	filled.content_margin_top = 2
	filled.content_margin_bottom = 2
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", filled)
	s.add_theme_stylebox_override("grabber_area_highlight", filled)
	s.add_theme_icon_override("grabber", _knob(GOLD_BRIGHT))
	s.add_theme_icon_override("grabber_highlight", _knob(Color.WHITE))
	s.add_theme_icon_override("grabber_disabled", _knob(LINE_STRONG))


static func _knob(color: Color) -> Texture2D:
	var size := 16
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(size, size) * 0.5 - Vector2(0.5, 0.5)
	for y in size:
		for x in size:
			var d := Vector2(x, y).distance_to(c)
			if d <= 6.6:
				img.set_pixel(x, y, color)
			elif d <= 7.6:
				img.set_pixel(x, y, Color(color.darkened(0.6), 0.9))
	return ImageTexture.create_from_image(img)


static func popup_theme(theme: Theme) -> void:
	var popup := box(Color("#121413"), LINE_STRONG, 1, UiTheme.RADIUS_S, 6)
	theme.set_stylebox("panel", "PopupMenu", popup)
	var hover := box(RAISED_HOVER, Color(0, 0, 0, 0), 0, 4, 0)
	hover.border_color = GOLD
	hover.border_width_left = 2
	theme.set_stylebox("hover", "PopupMenu", hover)
	theme.set_color("font_color", "PopupMenu", TEXT_SOFT)
	theme.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	theme.set_font_size("font_size", "PopupMenu", 15)
	theme.set_constant("v_separation", "PopupMenu", 8)
	theme.set_constant("item_start_padding", "PopupMenu", 10)
	theme.set_icon("arrow", "OptionButton", arrow_texture())
	theme.set_color("font_color", "TooltipLabel", TEXT)
	theme.set_stylebox("panel", "TooltipPanel", box(Color("#121413"), LINE_STRONG, 1, UiTheme.RADIUS_S, 8))


static func arrow_texture() -> ImageTexture:
	var image := Image.create(12, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for y in 7:
		for x in 12:
			if absf(float(x) - 5.5) <= 5.5 - float(y) * 0.85 and absf(float(x) - 5.5) >= 3.6 - float(y) * 0.85:
				image.set_pixel(x, y, MUTED)
	return ImageTexture.create_from_image(image)


static func separator() -> HSeparator:
	var s := HSeparator.new()
	var line := StyleBoxLine.new()
	line.color = LINE
	line.thickness = 1
	s.add_theme_stylebox_override("separator", line)
	s.add_theme_constant_override("separation", 1)
	return s


static func sanctuary_panel(padding := 20) -> StyleBoxTexture:
	return UiTheme.woodland_panel(padding)

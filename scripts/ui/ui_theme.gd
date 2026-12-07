extends RefCounted
## Dark-teal and gold fantasy theme shared by the lobby and the in-game HUD.

const TEAL := Color(0.09, 0.19, 0.19, 0.94)
const TEAL_LIGHT := Color(0.13, 0.26, 0.25, 0.96)
const GOLD := Color(0.83, 0.68, 0.36)
const GOLD_DIM := Color(0.55, 0.45, 0.26)
const TEXT := Color(0.96, 0.93, 0.84)
const TEXT_DIM := Color(0.76, 0.8, 0.74)
const GREEN := Color(0.33, 0.56, 0.22)
const AMBER := Color(0.78, 0.55, 0.16)


static func title_font() -> Font:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Cinzel", "Trajan Pro", "Georgia", "Palatino Linotype", "Book Antiqua", "serif"])
	font.font_weight = 600
	return font


static func body_font() -> Font:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Segoe UI", "Noto Sans", "Helvetica", "Arial", "sans-serif"])
	return font


static func panel(fill := TEAL, border := GOLD, radius := 10, border_width := 2) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(14)
	box.shadow_color = Color(0, 0, 0, 0.45)
	box.shadow_size = 6
	box.shadow_offset = Vector2(0, 3)
	return box


static func button(fill: Color) -> Dictionary:
	var normal := panel(fill, GOLD, 8, 2)
	normal.set_content_margin_all(10)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = fill.lightened(0.15)
	hover.border_color = GOLD.lightened(0.25)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = fill.darkened(0.2)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = fill.darkened(0.45)
	disabled.border_color = GOLD_DIM
	return {"normal": normal, "hover": hover, "pressed": pressed, "disabled": disabled, "focus": hover}


static func build() -> Theme:
	var theme := Theme.new()
	theme.default_font = body_font()
	theme.default_font_size = 16
	theme.set_stylebox("panel", "PanelContainer", panel())
	theme.set_stylebox("panel", "Panel", panel())
	theme.set_color("font_color", "Label", TEXT)
	theme.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.6))
	theme.set_constant("shadow_offset_x", "Label", 1)
	theme.set_constant("shadow_offset_y", "Label", 1)
	var green := button(GREEN)
	for state: String in green:
		theme.set_stylebox(state, "Button", green[state])
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_font("font", "Button", title_font())
	theme.set_font_size("font_size", "Button", 17)
	var option := button(TEAL_LIGHT)
	for state: String in option:
		theme.set_stylebox(state, "OptionButton", option[state])
	theme.set_font("font", "OptionButton", body_font())
	theme.set_color("font_color", "OptionButton", TEXT)
	var field := panel(Color(0.05, 0.11, 0.11, 0.95), GOLD_DIM, 6, 1)
	field.set_content_margin_all(8)
	theme.set_stylebox("normal", "LineEdit", field)
	var field_focus := field.duplicate() as StyleBoxFlat
	field_focus.border_color = GOLD
	theme.set_stylebox("focus", "LineEdit", field_focus)
	theme.set_color("font_color", "LineEdit", TEXT)
	var bar_bg := panel(Color(0.03, 0.06, 0.06, 0.9), GOLD_DIM, 4, 1)
	bar_bg.set_content_margin_all(0)
	bar_bg.shadow_size = 0
	theme.set_stylebox("background", "ProgressBar", bar_bg)
	var bar_fill := panel(GREEN, Color(0, 0, 0, 0), 4, 0)
	bar_fill.set_content_margin_all(0)
	bar_fill.shadow_size = 0
	theme.set_stylebox("fill", "ProgressBar", bar_fill)
	theme.set_color("font_color", "ProgressBar", TEXT)
	var popup := panel(TEAL, GOLD, 6, 1)
	theme.set_stylebox("panel", "PopupMenu", popup)
	theme.set_color("font_color", "PopupMenu", TEXT)
	var sep := StyleBoxLine.new()
	sep.color = GOLD_DIM
	sep.thickness = 1
	theme.set_stylebox("separator", "HSeparator", sep)
	return theme


static func fill_style(color: Color) -> StyleBoxFlat:
	var box := panel(color, Color(0, 0, 0, 0), 4, 0)
	box.set_content_margin_all(0)
	box.shadow_size = 0
	return box

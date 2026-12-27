extends RefCounted
## Ermo UI tokens. Woodland direction: walnut, weathered iron, antique gold,
## parchment type, moss for life and rust for alarms. Full menu windows and
## main buttons use the illustrated nine-slice art; dense cells stay subdued.

# --- Legacy lobby palette ------------------------------------------------------
# The front-end (multiplayer_hud.gd, front_style.gd) still uses these; the HUD
# and the menus use the semantic tokens below. Move the lobby later.
const TEAL := Color(0.09, 0.19, 0.19, 0.94)
const TEAL_LIGHT := Color(0.13, 0.26, 0.25, 0.96)
const GOLD := Color(0.83, 0.68, 0.36)
const GOLD_DIM := Color(0.55, 0.45, 0.26)
const GREEN := Color(0.33, 0.56, 0.22)
const AMBER := Color(0.78, 0.55, 0.16)
const WOOD := Color(0.35, 0.23, 0.14)
const WOOD_DARK := Color(0.19, 0.12, 0.07)

# --- Raw palette (Ecos Online: ink, smoked oak, wrought iron, bone, crimson) ---
const CHARCOAL := Color("#120e0c")
const GRAPHITE := Color("#1c1410")
const GRAPHITE_RAISED := Color("#2a1d16")
const IRON := Color("#4e4842")
const IRON_LIGHT := Color("#746b60")
const BONE := Color("#efe0c2")
const PARCHMENT := Color("#e3c79a")
const ASH := Color("#a89984")
const CRIMSON := Color("#8b2b26")
const CRIMSON_DEEP := Color("#5e1a17")
const MOSS := Color("#667a42")
const MOSS_DEEP := Color("#3d4a28")
const RUST := Color("#c8563c")
const RUST_DEEP := Color("#782e20")
const OCHRE := Color("#c79c5a")

# --- Design tokens -------------------------------------------------------------------
# One vocabulary for the HUD, the menus and the floating texts. New screens
# use these names (and the components in ui_kit.gd), never raw colors.
# Sheet with every token and component: tests/ui_sheet.gd -> docs/ui/.

## Surfaces, from the deepest (fields, bar tracks) to raised rows.
const SURFACE_DEEP := Color(0.07, 0.055, 0.047, 0.95)
const SURFACE_HUD := Color(0.095, 0.072, 0.058, 0.90) # always-on HUD plates
const SURFACE := Color(0.11, 0.08, 0.064, 0.97) # menu windows
const SURFACE_RAISED := Color(0.175, 0.125, 0.096, 0.98) # rows, hovered cells

## Lines: parchment marks what matters, wrought-iron hairlines separate and group.
const ACCENT := PARCHMENT
const LINE := PARCHMENT
const LINE_SOFT := Color(0.56, 0.50, 0.43, 0.42)
const LINE_FAINT := Color(0.56, 0.50, 0.43, 0.18)

## Text.
const TEXT := BONE
const TEXT_DIM := Color("#c6b69d")
const TEXT_MUTED := ASH
const TEXT_ON_FILL := Color("#f7ecd6")

## States.
const OK := Color("#7c9653")
const WARN := Color("#d8a65a")
const DANGER := Color("#d85e47")
const INFO := Color("#8cb0c9")
const ESSENCE := Color("#a08cca")

## Meters.
const HEALTH := Color("#a8342d")
const HEALTH_LOW := Color("#dc4c3e")
const HUNGER := OCHRE
const BOSS := Color("#a62f29")
const PROGRESS := PARCHMENT

## Class identity: each class owns one muted hue, used by its abilities, its
## slot highlight and its tree. Nobody else uses it.
const CLASS_COLORS := {
	"guardian": Color("#cfa964"), # weathered brass
	"arcanist": Color("#8fb6cc"), # frost slate
	"ranger": Color("#a3c07c"), # lichen
	"druid": Color("#8e9d5c"), # bark green
	"necromancer": Color("#5bc9a6"), # spectral jade
}
## Party slots J1..J4 (minimap, frames, name tags).
const PARTY_COLORS: Array[Color] = [
	Color("#72a6cc"), Color("#7fba8c"), Color("#d79c5c"), Color("#bb88b6"),
]

## Type scale (px). Display serif for titles and names, a condensed grotesk
## for labels and numbers, a humanist sans for reading.
const FONT_CAPTION := 12
const FONT_SMALL := 14
const FONT_BODY := 16
const FONT_HEADING := 20
const FONT_TITLE := 28
const FONT_DISPLAY := 40

## Spacing scale and shape. Corners stay almost square.
const SPACE_XS := 4
const SPACE_S := 8
const SPACE_M := 12
const SPACE_L := 16
const SPACE_XL := 24
const RADIUS_S := 2 # cells, fields, bars
const RADIUS_M := 3 # windows and HUD plates

static var _title: Font
static var _body: Font
static var _label: Font


## Display serif: titles, names, big numbers.
static func title_font() -> Font:
	if _title == null:
		var font := SystemFont.new()
		font.font_names = PackedStringArray(["Sitka Display", "Sitka Banner", "Sitka Heading", "Sitka", "Constantia", "Georgia", "serif"])
		font.font_weight = 600
		_title = font
	return _title


## Reading text.
static func body_font() -> Font:
	if _body == null:
		var font := SystemFont.new()
		font.font_names = PackedStringArray(["Segoe UI", "Noto Sans", "Helvetica", "Arial", "sans-serif"])
		_body = font
	return _body


## Labels, keys and numbers: condensed grotesk with open spacing.
static func label_font() -> Font:
	if _label == null:
		var base := SystemFont.new()
		base.font_names = PackedStringArray(["Bahnschrift", "DIN Alternate", "Roboto Condensed", "Segoe UI", "sans-serif"])
		base.font_weight = 500
		var spaced := FontVariation.new()
		spaced.base_font = base
		spaced.spacing_glyph = 1
		_label = spaced
	return _label


static func panel(fill := SURFACE, border := LINE_SOFT, radius := RADIUS_M, border_width := 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(14)
	box.shadow_color = Color(0, 0, 0, 0.3)
	box.shadow_size = 4
	box.shadow_offset = Vector2(0, 2)
	return box


## The original carved-wood mockups become native nine-slice surfaces.
## Keep compact HUD frames on the existing lightweight art, not the heavy window trim.
static func woodland_panel(padding := 24, compact := false) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = load("res://assets/ui/art/vitals_frame.png" if compact else "res://assets/ui/art/woodland_panel.png") as Texture2D
	for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_texture_margin(side, 9 if compact else 35)
		style.set_content_margin(side, padding if compact else maxi(padding, 26))
	style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT if not compact else StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	style.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT if not compact else StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	return style


## Small glyph controls cannot fit the 34px carved ends of the illustrated button.
static func compact_button(kind: String, state: String) -> StyleBox:
	if state == "focus":
		return woodland_button(kind, state)
	var fill := Color("#752420") if kind in ["primary", "accent"] else Color("#231c17")
	if kind == "danger":
		fill = Color("#63201c")
	if state in ["hover", "hover_pressed"]:
		fill = fill.lightened(0.16)
	elif state == "pressed":
		fill = fill.darkened(0.16)
	elif state == "disabled":
		fill = Color(fill.darkened(0.45), 0.72)
	var style := panel(fill, LINE_SOFT, 3, 1)
	style.shadow_size = 0
	style.set_content_margin_all(5)
	return style


static func woodland_button(kind: String, state: String, pad_x := 16, pad_y := 6) -> StyleBox:
	if state == "focus":
		var focus := StyleBoxFlat.new()
		focus.bg_color = Color.TRANSPARENT
		focus.border_color = Color("#ecd1a4")
		focus.set_border_width_all(1)
		focus.set_corner_radius_all(4)
		focus.set_content_margin_all(0)
		return focus
	var is_crimson := kind in ["primary", "accent", "danger"]
	var style := StyleBoxTexture.new()
	style.texture = load("res://assets/ui/art/woodland_button_crimson.png" if is_crimson else "res://assets/ui/art/woodland_button.png") as Texture2D
	style.set_texture_margin(SIDE_LEFT, 34)
	style.set_texture_margin(SIDE_RIGHT, 34)
	style.set_texture_margin(SIDE_TOP, 8)
	style.set_texture_margin(SIDE_BOTTOM, 8)
	style.content_margin_left = maxi(pad_x, 32)
	style.content_margin_right = maxi(pad_x, 32)
	style.content_margin_top = maxi(pad_y, 7)
	style.content_margin_bottom = maxi(pad_y, 7)
	var tint := Color.WHITE if is_crimson else Color(0.94, 0.92, 0.89)
	if kind == "danger":
		tint = Color(1.0, 0.76, 0.70)
	if state in ["hover", "hover_pressed"]:
		tint = tint.lightened(0.16)
	elif state == "pressed":
		tint = tint.darkened(0.16)
	elif state == "disabled":
		tint = Color(tint.darkened(0.42), 0.72)
	style.modulate_color = tint
	return style


static func button(fill: Color) -> Dictionary:
	var normal := panel(fill, LINE_SOFT, RADIUS_S, 1)
	normal.set_content_margin_all(10)
	normal.shadow_size = 0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = fill.lightened(0.08)
	hover.border_color = LINE
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = fill.darkened(0.2)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(fill.darkened(0.4), 0.6)
	disabled.border_color = LINE_FAINT
	return {"normal": normal, "hover": hover, "pressed": pressed, "disabled": disabled, "focus": hover}


static func build() -> Theme:
	var theme := Theme.new()
	theme.default_font = body_font()
	theme.default_font_size = 16
	theme.set_stylebox("panel", "PanelContainer", panel())
	theme.set_stylebox("panel", "Panel", panel())
	theme.set_color("font_color", "Label", TEXT)
	theme.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.45))
	theme.set_constant("shadow_offset_x", "Label", 0)
	theme.set_constant("shadow_offset_y", "Label", 1)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		theme.set_stylebox(state, "Button", woodland_button("secondary", state))
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", TEXT_ON_FILL)
	theme.set_font("font", "Button", label_font())
	theme.set_font_size("font_size", "Button", 16)
	var option := button(SURFACE_RAISED)
	for state: String in option:
		theme.set_stylebox(state, "OptionButton", option[state])
	theme.set_font("font", "OptionButton", body_font())
	theme.set_color("font_color", "OptionButton", TEXT)
	var field := panel(SURFACE_DEEP, LINE_SOFT, RADIUS_S, 1)
	field.set_content_margin_all(8)
	field.shadow_size = 0
	theme.set_stylebox("normal", "LineEdit", field)
	var field_focus := field.duplicate() as StyleBoxFlat
	field_focus.border_color = LINE
	theme.set_stylebox("focus", "LineEdit", field_focus)
	theme.set_color("font_color", "LineEdit", TEXT)
	var bar_bg := panel(SURFACE_DEEP, LINE_FAINT, RADIUS_S, 1)
	bar_bg.set_content_margin_all(0)
	bar_bg.shadow_size = 0
	theme.set_stylebox("background", "ProgressBar", bar_bg)
	theme.set_stylebox("fill", "ProgressBar", fill_style(MOSS))
	theme.set_color("font_color", "ProgressBar", TEXT)
	var popup := panel(SURFACE, LINE_SOFT, RADIUS_S, 1)
	theme.set_stylebox("panel", "PopupMenu", popup)
	theme.set_color("font_color", "PopupMenu", TEXT)
	var tip := panel(Color(CHARCOAL, 0.96), LINE_SOFT, RADIUS_S, 1)
	tip.set_content_margin_all(8)
	tip.shadow_size = 0
	theme.set_stylebox("panel", "TooltipPanel", tip)
	theme.set_color("font_color", "TooltipLabel", TEXT_DIM)
	theme.set_font_size("font_size", "TooltipLabel", FONT_SMALL)
	var sep := StyleBoxLine.new()
	sep.color = LINE_FAINT
	sep.thickness = 1
	theme.set_stylebox("separator", "HSeparator", sep)
	var vsep := StyleBoxLine.new()
	vsep.color = LINE_FAINT
	vsep.thickness = 1
	vsep.vertical = true
	theme.set_stylebox("separator", "VSeparator", vsep)
	# Thin scrollbars, a hairline grabber.
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0, 0, 0, 0)
	track.content_margin_left = 3
	track.content_margin_right = 3
	var grab := StyleBoxFlat.new()
	grab.bg_color = LINE_SOFT
	grab.set_corner_radius_all(1)
	grab.content_margin_left = 3
	grab.content_margin_right = 3
	theme.set_stylebox("scroll", "VScrollBar", track)
	theme.set_stylebox("grabber", "VScrollBar", grab)
	var grab_hi := grab.duplicate() as StyleBoxFlat
	grab_hi.bg_color = LINE
	theme.set_stylebox("grabber_highlight", "VScrollBar", grab_hi)
	theme.set_stylebox("grabber_pressed", "VScrollBar", grab_hi)
	return theme


static func fill_style(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(RADIUS_S)
	box.set_content_margin_all(0)
	return box

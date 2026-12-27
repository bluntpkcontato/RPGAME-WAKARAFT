extends RefCounted
## Ermo UI components ("Cinza & Osso", see docs/ui/DIRECAO_DE_ARTE.md). Every
## screen builds from these so the game speaks one visual language. Tokens
## (colors, type, spacing) live in ui_theme.gd; the review captures come from
## tests/ui_direction_capture.gd.
##
##   Two surfaces:  window()     menus you open (Esc, workbench, backpack)
##                  hud_frame()  what stays on screen, lighter and plain
##   Inside them:   eyebrow, figure, card, tag, button, tabs, meter, resource
##                  chips, cost line, ability slot (radial cooldown), key badge,
##                  prompt, toast.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const GameData = preload("res://scripts/game/game_data.gd")


# --- Text -------------------------------------------------------------------

static func label(text: String, size := UiTheme.FONT_BODY, color := UiTheme.TEXT, title := false) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if title:
		l.add_theme_font_override("font", UiTheme.title_font())
	return l


## Section heading in the display serif.
static func heading(text: String, size := UiTheme.FONT_HEADING) -> Label:
	return label(text, size, UiTheme.PARCHMENT, true)


## Small spaced capitals that name a section or a field ("ARMA", "OBJETIVO").
static func eyebrow(text: String, color := UiTheme.TEXT_MUTED, size := UiTheme.FONT_CAPTION - 1) -> Label:
	var l := label(text, size, color)
	l.add_theme_font_override("font", UiTheme.label_font())
	l.uppercase = true
	return l


## Numbers and short values (129 / 150, 3:32, x4) in the label font.
static func figure(text: String, size := UiTheme.FONT_SMALL, color := UiTheme.TEXT) -> Label:
	var l := label(text, size, color)
	l.add_theme_font_override("font", UiTheme.label_font())
	return l


# --- Surfaces ---------------------------------------------------------------

static func _box(fill: Color, border: Color, width: int, radius: int, margin: int, shadow := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(margin)
	box.shadow_size = shadow
	box.shadow_color = Color(0, 0, 0, 0.35)
	box.shadow_offset = Vector2(0, 2)
	box.anti_aliasing = true
	return box


## A menu window: flat graphite, hairline rim, parchment corner ticks, a serif
## title and a notched rule. Returns {"root": PanelContainer, "body":
## VBoxContainer, "title": Label}.
static func window(title: String, subtitle := "") -> Dictionary:
	var root := PanelContainer.new()
	root.add_theme_stylebox_override("panel", UiTheme.woodland_panel(UiTheme.SPACE_XL))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", UiTheme.SPACE_S)
	root.add_child(body)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", UiTheme.SPACE_M)
	body.add_child(head)
	var title_label := heading(title, UiTheme.FONT_TITLE - 2)
	title_label.name = "Title"
	var long_subtitle := subtitle.length() > 35
	if long_subtitle:
		title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(title_label)
	var sub: Label = null
	if not subtitle.is_empty():
		sub = label(subtitle, UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
		sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if long_subtitle:
			sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			body.add_child(sub)
		else:
			var grow := Control.new()
			grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			head.add_child(grow)
			head.add_child(sub)
	body.add_child(Rule.new())
	return {"root": root, "body": body, "title": title_label, "subtitle": sub}


## Always-on HUD plate: translucent graphite, one hairline, no ornament.
static func hud_frame(margin := UiTheme.SPACE_M) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# moldura escura com fio dourado fosco, como as placas dos RPGs de referência
	frame.add_theme_stylebox_override("panel", UiTheme.woodland_panel(margin, true))
	return frame


## Visually separate the active window from HUD elements without consuming
## the existing right-click / Escape shortcuts used by interaction menus.
static func modal_shade(parent: Control) -> void:
	var shade := ColorRect.new()
	shade.name = "ModalShade"
	shade.color = Color(0.02, 0.015, 0.01, 0.40)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(shade)
	# Some gameplay HUD controls intentionally have no own size. Use the viewport.
	shade.size = parent.get_viewport_rect().size
	parent.get_viewport().size_changed.connect(func() -> void:
		if is_instance_valid(shade):
			shade.size = shade.get_viewport_rect().size)


## Card states: normal, selected, done (crafted/owned), locked (needs a station
## or a level), missing (cannot afford).
static func card_style(state := "normal") -> StyleBoxFlat:
	match state:
		"selected":
			return _box(UiTheme.SURFACE_RAISED, UiTheme.LINE, 1, UiTheme.RADIUS_S, UiTheme.SPACE_S + 2)
		"done":
			return _box(Color(UiTheme.SURFACE_DEEP, 0.6), UiTheme.LINE_FAINT, 1, UiTheme.RADIUS_S, UiTheme.SPACE_S + 2)
		"locked":
			return _box(Color(UiTheme.SURFACE_DEEP, 0.8), Color(UiTheme.TEXT_MUTED, 0.2), 1, UiTheme.RADIUS_S, UiTheme.SPACE_S + 2)
		"flat":
			return _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 0)
	return _box(Color(UiTheme.SURFACE_RAISED, 0.55), UiTheme.LINE_FAINT, 1, UiTheme.RADIUS_S, UiTheme.SPACE_S + 2)


static func card(state := "normal", min_size := Vector2(220, 0)) -> PanelContainer:
	var c := PanelContainer.new()
	c.custom_minimum_size = min_size
	c.add_theme_stylebox_override("panel", card_style(state))
	return c


## Tag style shared by tag() and HUD code that recolors a tag at runtime.
static func tag_style(color: Color) -> StyleBoxFlat:
	var box := _box(Color(color, 0.08), Color(color, 0.45), 1, UiTheme.RADIUS_S, 0)
	box.content_margin_left = 6
	box.content_margin_right = 6
	box.content_margin_top = 1
	box.content_margin_bottom = 1
	return box


## Small label in a hairline box: station required, level, status words.
static func tag(text: String, color := UiTheme.ACCENT) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_theme_stylebox_override("panel", tag_style(color))
	pill.add_child(eyebrow(text, color, UiTheme.FONT_CAPTION - 1))
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return pill


# --- Buttons and tabs ---------------------------------------------------------

## kind: primary (moss plate), secondary (hairline), accent (parchment line),
## danger (rust line). size: big (lobby actions) or normal (menus).
static func button(text: String, kind := "primary", big := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	var pad_x := 22 if big else 14
	var pad_y := 10 if big else 6
	var compact := text.strip_edges().length() <= 2
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(state, UiTheme.compact_button(kind, state) if compact else UiTheme.woodland_button(kind, state, pad_x, pad_y))
	if compact:
		b.custom_minimum_size = Vector2(36, 30)
	b.add_theme_font_override("font", UiTheme.label_font())
	b.add_theme_font_size_override("font_size", 20 if big else UiTheme.FONT_SMALL + 1)
	b.add_theme_color_override("font_color", UiTheme.TEXT if kind != "danger" else Color("#ffe1c9"))
	b.add_theme_color_override("font_hover_color", UiTheme.TEXT_ON_FILL)
	b.add_theme_color_override("font_focus_color", UiTheme.TEXT_ON_FILL)
	b.add_theme_color_override("font_pressed_color", UiTheme.TEXT)
	b.add_theme_color_override("font_disabled_color", Color(UiTheme.TEXT_MUTED, 0.7))
	b.add_theme_color_override("font_outline_color", Color("#24150c"))
	b.add_theme_constant_override("outline_size", 2)
	return b


## Tab strip for windows with sections (room menu: Objetivos / Estoque / Sala).
## Restyle with select_tab(row, index) when the section changes.
static func tabs(names: Array, selected := 0) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiTheme.SPACE_L)
	for i in names.size():
		var b := Button.new()
		b.text = str(names[i])
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", UiTheme.label_font())
		b.add_theme_font_size_override("font_size", UiTheme.FONT_BODY)
		b.add_theme_color_override("font_hover_color", UiTheme.TEXT)
		row.add_child(b)
	select_tab(row, selected)
	return row


## The selected tab gets the parchment notch underneath; the others are text.
static func select_tab(row: HBoxContainer, selected: int) -> void:
	for i in row.get_child_count():
		var b := row.get_child(i) as Button
		var on := i == selected
		var style := _box(Color(0, 0, 0, 0), UiTheme.LINE if on else Color(0, 0, 0, 0), 0, 0, 0)
		style.border_width_bottom = 2 if on else 0
		style.content_margin_left = 0
		style.content_margin_right = 0
		style.content_margin_top = 4
		style.content_margin_bottom = 6
		for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(state, style)
		b.add_theme_color_override("font_color", UiTheme.TEXT if on else UiTheme.TEXT_MUTED)
		b.add_theme_color_override("font_disabled_color", Color(UiTheme.TEXT_MUTED, 0.6))


# --- Meters, resources and costs ---------------------------------------------

static func meter(color: Color, height := 10.0, value := 1.0, text := "") -> Meter:
	var m := Meter.new()
	m.color = color
	m.value = value
	m.text = text
	m.custom_minimum_size = Vector2(60, height)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return m


static func resource_color(res: String) -> Color:
	if res == "essence":
		return UiTheme.ESSENCE
	var info: Dictionary = GameData.RESOURCES.get(res, {})
	return info.get("color", UiTheme.TEXT_DIM)


static func resource_name(res: String) -> String:
	var info: Dictionary = GameData.RESOURCES.get(res, {})
	return str(info.get("name", res)).split(" / ")[0]


## Diamond swatch + amount (+ "/cap"). Full stacks turn the number amber.
static func resource_chip(res: String, amount: int, cap := -1, show_name := false) -> HBoxContainer:
	var chip := HBoxContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_theme_constant_override("separation", 5)
	chip.add_child(resource_mark(res, 12.0))
	var text := ("%s " % resource_name(res) if show_name else "") + str(amount) + ("" if cap < 0 else "/%d" % cap)
	chip.add_child(label(text, UiTheme.FONT_SMALL, UiTheme.WARN if cap >= 0 and amount >= cap else UiTheme.TEXT))
	return chip


## Painted icon of a resource (assets/ui/icons/res_<id>.png, or the processed
## material's recipe icon) when there is one, else its color swatch.
const RESOURCE_ICON := {"plank": "planks", "fruit": "fruit", "leather": "tanned_leather",
	"raw_fish": "raw_fish", "mushroom": "mushroom", "honey": "honeycomb"}


## Painted icon file of a resource, or "" when it has none yet.
static func resource_icon_path(res: String) -> String:
	var path := "res://assets/ui/icons/%s.png" % RESOURCE_ICON.get(res, "res_" + res)
	return path if ResourceLoader.exists(path) else ""


static func resource_mark(res: String, edge: float) -> Control:
	var path := "res://assets/ui/icons/%s.png" % RESOURCE_ICON.get(res, "res_" + res)
	if not ResourceLoader.exists(path):
		return Swatch.new(resource_color(res), edge)
	var icon := TextureRect.new()
	icon.texture = load(path)
	icon.custom_minimum_size = Vector2.ONE * (edge * 1.7)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


## A recipe or building cost; each part turns red when the stash is short.
## flow = wrap onto several lines in narrow cards.
static func cost_line(cost: Dictionary, stash := {}, flow := false) -> Container:
	var row: Container = HFlowContainer.new() if flow else HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", UiTheme.SPACE_S + 2)
	row.add_theme_constant_override("h_separation", UiTheme.SPACE_S)
	for res: String in cost:
		var need := int(cost[res])
		var short := not stash.is_empty() and int(stash.get(res, 0)) < need
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 4)
		chip.add_child(resource_mark(res, 9.0))
		chip.add_child(label("%d %s" % [need, resource_name(res).to_lower()], UiTheme.FONT_CAPTION + 1, UiTheme.DANGER if short else UiTheme.TEXT_DIM))
		row.add_child(chip)
	return row


# --- Abilities, keys, prompts, toasts ----------------------------------------

static func ability_slot(icon: Texture2D, key: String, title: String, accent := UiTheme.TEXT) -> AbilitySlot:
	var slot := AbilitySlot.new()
	slot.icon = icon
	slot.key = key
	slot.title = title
	slot.accent = accent
	return slot


static func key_badge(key: String) -> KeyBadge:
	var badge := KeyBadge.new()
	badge.key = key
	return badge


## "[E] Fabricar" with a hold bar underneath.
static func prompt(key: String, text: String, progress := 0.0) -> Dictionary:
	var frame := hud_frame(UiTheme.SPACE_S + 2)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	frame.add_child(box)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", UiTheme.SPACE_S)
	box.add_child(row)
	row.add_child(key_badge(key))
	var text_label := label(text, UiTheme.FONT_BODY)
	row.add_child(text_label)
	var bar := meter(UiTheme.PROGRESS, 6.0, progress)
	box.add_child(bar)
	return {"root": frame, "label": text_label, "bar": bar}


## Event toast (top center): kind picks the accent (info, ok, warn, danger, essence).
static func toast(text: String, kind := "info") -> PanelContainer:
	var colors := {"info": UiTheme.INFO, "ok": UiTheme.OK, "warn": UiTheme.WARN, "danger": UiTheme.DANGER, "essence": UiTheme.ESSENCE}
	var accent: Color = colors.get(kind, UiTheme.INFO)
	var frame := PanelContainer.new()
	var box := _box(UiTheme.SURFACE_HUD, UiTheme.LINE_FAINT, 1, UiTheme.RADIUS_M, UiTheme.SPACE_S + 2)
	box.border_color = Color(accent, 0.9)
	box.border_width_left = 2
	box.border_width_top = 0
	box.border_width_right = 0
	box.border_width_bottom = 0
	frame.add_theme_stylebox_override("panel", box)
	frame.add_child(label(text, UiTheme.FONT_BODY, UiTheme.TEXT))
	return frame


# --- Line icons --------------------------------------------------------------

## Outline glyphs that are not in assets/third_party/tabler yet, drawn from
## the same Tabler Icons set (MIT, Paweł Kuna) and rasterized at runtime so
## they need no import step. White stroke: tint with modulate or draw tint.
const LINE_ICONS := {
	"skull": '<circle cx="9" cy="12" r="1"/><circle cx="15" cy="12" r="1"/><path d="M8 20v2h8v-2"/><path d="M12.5 17l-.5 -1l-.5 1h1z"/><path d="M16 20a2 2 0 0 0 1.56 -3.25a8 8 0 1 0 -11.12 0a2 2 0 0 0 1.56 3.25"/>',
	"flask": '<path d="M6.1 15h11.8"/><path d="M14 3v7.342a6 6 0 0 1 1.318 10.658h-6.635a6 6 0 0 1 1.317 -10.66v-7.34h4z"/><path d="M9 3h6"/>',
	"bandage": '<path d="M14 12l0 .01"/><path d="M10 12l0 .01"/><path d="M12 10l0 .01"/><path d="M12 14l0 .01"/><path d="M4.5 12.5l8 -8a4.94 4.94 0 0 1 7 7l-8 8a4.94 4.94 0 0 1 -7 -7"/>',
	"lock": '<path d="M5 13a2 2 0 0 1 2 -2h10a2 2 0 0 1 2 2v6a2 2 0 0 1 -2 2h-10a2 2 0 0 1 -2 -2v-6z"/><path d="M11 16a1 1 0 1 0 2 0a1 1 0 0 0 -2 0"/><path d="M8 11v-4a4 4 0 1 1 8 0v4"/>',
	"check": '<path d="M5 12l5 5l10 -10"/>',
	"users": '<path d="M9 7m-4 0a4 4 0 1 0 8 0a4 4 0 1 0 -8 0"/><path d="M3 21v-2a4 4 0 0 1 4 -4h4a4 4 0 0 1 4 4v2"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/><path d="M21 21v-2a4 4 0 0 0 -3 -3.85"/>',
	"user-plus": '<path d="M8 7a4 4 0 1 0 8 0a4 4 0 0 0 -8 0"/><path d="M16 19h6"/><path d="M19 16v6"/><path d="M6 21v-2a4 4 0 0 1 4 -4h4"/>',
	"world": '<path d="M3 12a9 9 0 1 0 18 0a9 9 0 0 0 -18 0"/><path d="M3.6 9h16.8"/><path d="M3.6 15h16.8"/><path d="M11.5 3a17 17 0 0 0 0 18"/><path d="M12.5 3a17 17 0 0 1 0 18"/>',
	"arrow-right": '<path d="M5 12l14 0"/><path d="M13 18l6 -6"/><path d="M13 6l6 6"/>',
	"backpack": '<path d="M5 18v-6a6 6 0 0 1 6 -6h2a6 6 0 0 1 6 6v6a3 3 0 0 1 -3 3h-8a3 3 0 0 1 -3 -3z"/><path d="M10 6v-1a2 2 0 1 1 4 0v1"/><path d="M9 21v-4a2 2 0 0 1 2 -2h2a2 2 0 0 1 2 2v4"/><path d="M11 10h2"/>',
	"settings": '<path d="M10.325 4.317c.426 -1.756 2.924 -1.756 3.35 0a1.724 1.724 0 0 0 2.573 1.066c1.543 -.94 3.31 .826 2.37 2.37a1.724 1.724 0 0 0 1.065 2.572c1.756 .426 1.756 2.924 0 3.35a1.724 1.724 0 0 0 -1.066 2.573c.94 1.543 -.826 3.31 -2.37 2.37a1.724 1.724 0 0 0 -2.572 1.065c-.426 1.756 -2.924 1.756 -3.35 0a1.724 1.724 0 0 0 -2.573 -1.066c-1.543 .94 -3.31 -.826 -2.37 -2.37a1.724 1.724 0 0 0 -1.065 -2.572c-1.756 -.426 -1.756 -2.924 0 -3.35a1.724 1.724 0 0 0 1.066 -2.573c-.94 -1.543 .826 -3.31 2.37 -2.37c1 .608 2.296 .07 2.572 -1.065z"/><path d="M9 12a3 3 0 1 0 6 0a3 3 0 0 0 -6 0"/>',
}
static var _line_cache := {}


static func line_icon(id: String) -> Texture2D:
	if _line_cache.has(id):
		return _line_cache[id]
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#ffffff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">%s</svg>' % LINE_ICONS.get(id, "")
	var image := Image.new()
	image.load_svg_from_string(svg, 4.0)
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	_line_cache[id] = texture
	return texture


# --- Drawn controls ------------------------------------------------------------

## Signature rule under window titles: wrought-iron hairline across with a
## weathered bone-gold 4-pointed ECOS star centered on the rule.
class Rule:
	extends Control

	func _init(height := 12.0) -> void:
		custom_minimum_size = Vector2(0, height)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var y := roundf(size.y * 0.5)
		var cx := roundf(size.x * 0.5)
		draw_line(Vector2(0, y), Vector2(maxf(0.0, cx - 10.0), y), UiTheme.LINE_SOFT, 1.0)
		draw_line(Vector2(minf(size.x, cx + 10.0), y), Vector2(size.x, y), UiTheme.LINE_SOFT, 1.0)
		draw_rect(Rect2(Vector2(0, y - 1.0), Vector2(20, 2)), Color(UiTheme.CRIMSON, 0.9))
		var pts := PackedVector2Array()
		for i in 8:
			var ang := float(i) * PI * 0.25 - PI * 0.5
			var r := 5.2 if i % 2 == 0 else 1.8
			pts.append(Vector2(cx + cos(ang) * r, y + sin(ang) * r))
		draw_colored_polygon(pts, UiTheme.PARCHMENT)


## Registration-mark corners for windows: small parchment Ls on the real corners.
class CornerTicks:
	extends Control

	## The window's content margin: the ticks sit on the real corners.
	var inset := 0.0
	var arm := 10.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := Color(UiTheme.PARCHMENT, 0.85)
		var a := Vector2.ONE * (-inset - 0.5)
		var b := size + Vector2.ONE * (inset - 0.5)
		for corner: Array in [[a, Vector2(1, 1)], [Vector2(b.x, a.y), Vector2(-1, 1)], [Vector2(a.x, b.y), Vector2(1, -1)], [b, Vector2(-1, -1)]]:
			var p: Vector2 = corner[0]
			var d: Vector2 = corner[1]
			draw_line(p, p + Vector2(d.x * arm, 0), c, 2.0)
			draw_line(p, p + Vector2(0, d.y * arm), c, 2.0)


## Little square of a resource color (also the objective check box).
class Swatch:
	extends Control

	var color := Color.WHITE

	func _init(tint := Color.WHITE, edge := 12.0) -> void:
		color = tint
		custom_minimum_size = Vector2.ONE * edge
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ONE * 1.5, size - Vector2.ONE * 3.0)
		draw_rect(r, color)
		draw_rect(r, Color(UiTheme.BONE, 0.35), false, 1.0)


## Flat meter: dark track, one hairline, a solid fill and ruler ticks every
## quarter so a glance reads the fraction. Optional value text at the right.
class Meter:
	extends Control

	var color := Color.WHITE:
		set(v):
			if color != v:
				color = v
				queue_redraw()
	var value := 1.0:
		set(v):
			v = clampf(v, 0.0, 1.0)
			if value != v:
				value = v
				queue_redraw()
	var text := "":
		set(v):
			if text != v:
				text = v
				queue_redraw()
	var ticks := 4
	## Ponto da barra em que o chefe muda de fase (-1 = nenhum).
	var mark := -1.0:
		set(v):
			if mark != v:
				mark = v
				queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var full := Rect2(Vector2.ZERO, size)
		draw_rect(full, UiTheme.SURFACE_DEEP)
		_draw_fill()
		if mark > 0.0:
			var mx := roundf(size.x * mark)
			draw_rect(Rect2(Vector2(mx - 1.0, -2.0), Vector2(2.0, size.y + 4.0)), UiTheme.BONE)

	func _draw_fill() -> void:
		var full := Rect2(Vector2.ZERO, size)
		if value > 0.0:
			var w := maxf((size.x - 2.0) * value, 1.0)
			draw_rect(Rect2(Vector2(1, 1), Vector2(w, size.y - 2.0)), color)
			# Lit edge where the fill ends: the current value, crisp.
			if value < 0.999 and size.y >= 4.0:
				draw_rect(Rect2(Vector2(w, 1), Vector2(1, size.y - 2.0)), color.lightened(0.45))
		# Ticks stop short of the value text so the number stays clean.
		var text_room := size.x
		if not text.is_empty() and size.y >= 13.0:
			text_room = size.x - UiTheme.label_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(minf(size.y - 3.0, 13.0))).x - 14.0
		if ticks > 1 and size.y >= 6.0:
			for i in range(1, ticks):
				var x := roundf(size.x * float(i) / ticks) + 0.5
				if x > text_room:
					break
				draw_line(Vector2(x, size.y - minf(size.y * 0.45, 5.0)), Vector2(x, size.y - 1.0), Color(0, 0, 0, 0.55), 1.0)
		draw_rect(full, UiTheme.LINE_FAINT, false, 1.0)
		if not text.is_empty() and size.y >= 13.0:
			var font := UiTheme.label_font()
			var fs := int(minf(size.y - 3.0, 13.0))
			var y := size.y * 0.5 + fs * 0.36
			draw_string_outline(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 6.0, fs, 3, Color(0, 0, 0, 0.55))
			draw_string(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 6.0, fs, UiTheme.TEXT)


## Keyboard / gamepad key: hairline box, condensed letter.
class KeyBadge:
	extends Control

	var key := "E":
		set(v):
			key = v
			_fit()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_fit()

	func _fit() -> void:
		var w := UiTheme.label_font().get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		custom_minimum_size = Vector2(maxf(20.0, w + 10.0), 20)
		queue_redraw()

	func _draw() -> void:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(UiTheme.CHARCOAL, 0.7)
		box.border_color = UiTheme.LINE_SOFT
		box.set_border_width_all(1)
		box.set_corner_radius_all(UiTheme.RADIUS_S)
		draw_style_box(box, Rect2(Vector2.ZERO, size))
		draw_string(UiTheme.label_font(), Vector2(0, size.y * 0.5 + 4.5), key, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, UiTheme.TEXT_DIM)


## Ability slot: square tile, line icon, key in the corner, radial cooldown
## (clockwise reveal with seconds), charge marks and a short bone flash when it
## is ready again. Feed it with set_cooldown(remaining, total) every frame.
class AbilitySlot:
	extends Control

	const EDGE := 54.0

	var icon: Texture2D
	## Arte pintada do poder: preenche o quadrado inteiro, sem tingir (o ícone de linha fica de reserva).
	var art: Texture2D
	var key := ""
	var title := ""
	var accent := UiTheme.TEXT
	var remaining := 0.0
	var total := 1.0
	var charges := -1 # -1 = no charges
	var max_charges := 0
	var charge_progress := 0.0 # 0..1, how far the next charge is
	var active := false # toggled modes (build mode on)
	var disabled := false # cannot be used right now (downed, no target)
	var show_seconds := true # off for the short attack recovery
	## Belt items (potion, first aid): stock shown in the corner; at 0
	## the tile goes quiet. -1 = not a consumable.
	var count := -1
	## Draws the eye without glowing: the item that would help right now.
	var suggested := false
	var edge := EDGE
	var _flash := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_edge(EDGE)

	func set_edge(value: float) -> void:
		edge = value
		custom_minimum_size = Vector2(edge + 14.0, edge + 22.0)
		queue_redraw()

	func set_cooldown(left: float, full: float) -> void:
		if remaining > 0.0 and left <= 0.0:
			_flash = 1.0
		remaining = maxf(left, 0.0)
		total = maxf(full, 0.01)

	func set_charges(count: int, maximum: int, progress := 0.0) -> void:
		charges = count
		max_charges = maximum
		charge_progress = clampf(progress, 0.0, 1.0)

	## O painel escreve nos campos a cada quadro; só redesenha quando algum deles muda de fato.
	var _drawn := 0

	func _process(delta: float) -> void:
		if _flash > 0.0:
			_flash = maxf(0.0, _flash - delta * 3.0)
		if not is_visible_in_tree():
			return
		var now := hash([icon, art, key, title, accent, remaining, total, charges, max_charges, charge_progress, active, disabled, show_seconds, count, suggested, _flash])
		if now != _drawn or suggested:      # "suggested" pulsa
			_drawn = now
			queue_redraw()

	func _draw() -> void:
		var tile := Rect2(Vector2((size.x - edge) * 0.5, 0), Vector2(edge, edge))
		var center := tile.get_center()
		var tinted := accent != UiTheme.TEXT
		draw_rect(tile, UiTheme.SURFACE_HUD if not active else Color(UiTheme.SURFACE_RAISED, 0.9))
		var empty := count == 0
		var tint := accent if not disabled and not empty else Color(UiTheme.TEXT_MUTED, 0.45)
		if remaining > 0.0 and show_seconds:
			tint = Color(tint, 0.35) # the seconds lead while it recharges
		if art != null:
			var shade := Color.WHITE
			if disabled or empty:
				shade = Color(0.45, 0.45, 0.5, 0.8)
			elif remaining > 0.0:
				shade = Color(0.55, 0.55, 0.62)
			draw_texture_rect(art, tile.grow(-1.0), false, shade)
		elif icon != null:
			var glyph := roundf(edge * 0.48)
			draw_texture_rect(icon, Rect2(center - Vector2.ONE * glyph * 0.5, Vector2.ONE * glyph), false, tint)
		# Radial cooldown: the dark wedge shrinks clockwise from 12 o'clock.
		if remaining > 0.0:
			var ratio := clampf(remaining / total, 0.0, 1.0)
			var pts := PackedVector2Array([center])
			var start := -PI * 0.5 + (1.0 - ratio) * TAU
			var steps := 32
			for i in steps + 1:
				var a := start + (TAU * ratio) * float(i) / steps
				pts.append(center + Vector2(cos(a), sin(a)) * edge * 0.75)
			var clip := tile.grow(-1.0)
			var clipped := Geometry2D.intersect_polygons(pts, PackedVector2Array([clip.position, Vector2(clip.end.x, clip.position.y), clip.end, Vector2(clip.position.x, clip.end.y)]))
			for poly: PackedVector2Array in clipped:
				draw_colored_polygon(poly, Color(UiTheme.CHARCOAL, 0.8))
			draw_line(center, center + Vector2(cos(start), sin(start)) * edge * 0.5, Color(UiTheme.PARCHMENT, 0.75), 1.5, true)
			var secs := "" if not show_seconds else str(ceili(remaining)) if remaining >= 1.0 else "%.1f" % remaining
			var font := UiTheme.label_font()
			draw_string_outline(font, Vector2(tile.position.x, center.y + 7), secs, HORIZONTAL_ALIGNMENT_CENTER, edge, 20, 4, Color(0, 0, 0, 0.6))
			draw_string(font, Vector2(tile.position.x, center.y + 7), secs, HORIZONTAL_ALIGNMENT_CENTER, edge, 20, UiTheme.BONE)
		# Rim: hairline; active modes get the accent line and a notch below.
		var rim := UiTheme.LINE_SOFT
		if suggested and not empty:
			rim = UiTheme.DANGER
			draw_rect(Rect2(Vector2(tile.position.x, tile.end.y - 2.0), Vector2(edge, 2.0)), rim)
		if active:
			rim = accent if tinted else UiTheme.PARCHMENT
		draw_rect(tile.grow(-0.5), rim, false, 1.0)
		if active:
			draw_rect(Rect2(Vector2(tile.position.x, tile.end.y - 2.0), Vector2(edge, 2.0)), rim)
		elif tinted and not disabled:
			# Class abilities carry a short class-colored notch.
			draw_rect(Rect2(Vector2(tile.position.x, tile.end.y - 2.0), Vector2(14.0, 2.0)), accent)
		if _flash > 0.0:
			draw_rect(tile.grow(1.0 + 2.0 * _flash), Color(UiTheme.BONE, 0.8 * _flash), false, 1.0)
		# Charges: small squares along the top edge.
		if charges >= 0:
			for i in max_charges:
				var p := Vector2(tile.end.x - 8.0 - (max_charges - 1 - i) * 9.0, tile.position.y + 5.0)
				var mark := Rect2(p, Vector2(5, 5))
				draw_rect(mark, accent if i < charges else Color(UiTheme.CHARCOAL, 0.9))
				draw_rect(mark, Color(UiTheme.BONE, 0.5), false, 1.0)
				if i == charges and charge_progress > 0.0:
					draw_rect(Rect2(p + Vector2(0, 5.0 * (1.0 - charge_progress)), Vector2(5, 5.0 * charge_progress)), Color(accent, 0.6))
		# Key in the top-left corner of the tile, stock in the bottom-right, name underneath.
		var label_font := UiTheme.label_font()
		if count >= 0:
			var stock := str(count)
			draw_string_outline(label_font, Vector2(tile.position.x, tile.end.y - 5), stock, HORIZONTAL_ALIGNMENT_RIGHT, edge - 5.0, 13, 3, Color(0, 0, 0, 0.7))
			draw_string(label_font, Vector2(tile.position.x, tile.end.y - 5), stock, HORIZONTAL_ALIGNMENT_RIGHT, edge - 5.0, 13, UiTheme.TEXT_MUTED if empty else UiTheme.BONE)
		draw_string(label_font, tile.position + Vector2(5, 13), key, HORIZONTAL_ALIGNMENT_LEFT, edge - 10.0, 10, Color(UiTheme.TEXT_MUTED, 0.95))
		var title_size := 12
		while title_size > 9 and label_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x > size.x - 2.0:
			title_size -= 1
		draw_string_outline(label_font, Vector2(0, size.y - 3), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, title_size, 3, Color(0, 0, 0, 0.55))
		draw_string(label_font, Vector2(0, size.y - 3), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, title_size, UiTheme.TEXT_DIM if not disabled else UiTheme.TEXT_MUTED)

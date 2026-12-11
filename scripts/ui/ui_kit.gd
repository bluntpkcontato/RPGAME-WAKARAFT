extends RefCounted
## Ermo UI components. Every screen (lobby, HUD, menus) builds from these so the
## game speaks one visual language. Tokens (colors, type, spacing) live in
## ui_theme.gd; the sheet with everything side by side is tests/ui_sheet.gd.
##
##   Two surfaces:  window()     menus you open (Esc, B, workbench, backpack)
##                  hud_frame()  what stays on screen, lighter and without rivets
##   Inside them:   card, tag, button, tabs, meter, resource chips, cost line,
##                  ability slot (radial cooldown), key badge, prompt, toast.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const LobbyArt = preload("res://scripts/ui/lobby_art.gd")
const Draw = preload("res://scripts/ui/lobby_draw.gd")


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


static func heading(text: String, size := UiTheme.FONT_HEADING) -> Label:
	return label(text, size, UiTheme.GOLD, true)


# --- Surfaces ---------------------------------------------------------------

static func _box(fill: Color, border: Color, width: int, radius: int, margin: int, shadow := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(margin)
	box.shadow_size = shadow
	box.shadow_color = Color(0, 0, 0, 0.45)
	box.shadow_offset = Vector2(0, 3)
	box.anti_aliasing = true
	return box


## A menu window: gold rim, corner rivets, title and a gem divider. Returns
## {"root": PanelContainer, "body": VBoxContainer, "title": Label}.
static func window(title: String, subtitle := "") -> Dictionary:
	var root := PanelContainer.new()
	root.add_theme_stylebox_override("panel", _box(UiTheme.SURFACE, UiTheme.LINE, 2, UiTheme.RADIUS_M, UiTheme.SPACE_L + 4, 8))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", UiTheme.SPACE_S)
	root.add_child(body)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", UiTheme.SPACE_M)
	body.add_child(head)
	var title_label := heading(title, UiTheme.FONT_HEADING + 2)
	head.add_child(title_label)
	if not subtitle.is_empty():
		var grow := Control.new()
		grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(grow)
		var sub := label(subtitle, UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
		sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(sub)
	body.add_child(LobbyArt.Divider.new(14.0))
	var rivets := Rivets.new()
	rivets.inset = UiTheme.SPACE_L + 4
	root.add_child(rivets)
	return {"root": root, "body": body, "title": title_label}


## Always-on HUD frame: lighter surface, soft rim, no ornaments.
static func hud_frame(margin := UiTheme.SPACE_M) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", _box(UiTheme.SURFACE_HUD, UiTheme.LINE_SOFT, 1, UiTheme.RADIUS_M, margin, 4))
	return frame


## Card states: normal, selected, done (crafted/owned), locked (needs a station
## or a level), missing (cannot afford).
static func card_style(state := "normal") -> StyleBoxFlat:
	match state:
		"selected":
			return _box(UiTheme.SURFACE_RAISED.lightened(0.04), UiTheme.LINE, 2, UiTheme.RADIUS_S, UiTheme.SPACE_S + 1)
		"done":
			return _box(Color(UiTheme.SURFACE_DEEP, 0.7), UiTheme.LINE_FAINT, 1, UiTheme.RADIUS_S, UiTheme.SPACE_S + 1)
		"locked":
			return _box(Color(UiTheme.SURFACE_DEEP, 0.85), Color(UiTheme.TEXT_MUTED, 0.35), 1, UiTheme.RADIUS_S, UiTheme.SPACE_S + 1)
	return _box(UiTheme.SURFACE_RAISED, UiTheme.LINE_FAINT, 1, UiTheme.RADIUS_S, UiTheme.SPACE_S + 1)


static func card(state := "normal", min_size := Vector2(220, 0)) -> PanelContainer:
	var c := PanelContainer.new()
	c.custom_minimum_size = min_size
	c.add_theme_stylebox_override("panel", card_style(state))
	return c


## Small pill: station required, level, "Fabricado", status words.
static func tag(text: String, color := UiTheme.GOLD) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := _box(Color(color, 0.16), Color(color, 0.7), 1, 9, 0)
	box.content_margin_left = 7
	box.content_margin_right = 7
	box.content_margin_top = 1
	box.content_margin_bottom = 1
	pill.add_theme_stylebox_override("panel", box)
	pill.add_child(label(text, UiTheme.FONT_CAPTION, color))
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return pill


# --- Buttons and tabs ---------------------------------------------------------

## kind: primary (green), secondary (teal), accent (amber), danger. size: big
## (lobby actions) or normal (menus).
static func button(text: String, kind := "primary", big := false) -> Button:
	var fills := {"primary": UiTheme.GREEN, "secondary": UiTheme.SURFACE_RAISED.lightened(0.05), "accent": UiTheme.AMBER, "danger": Color(0.62, 0.24, 0.2)}
	var fill: Color = fills.get(kind, UiTheme.GREEN)
	var tip := 18.0 if big else 11.0
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_stylebox_override("normal", LobbyArt.ChevronBox.new(fill, UiTheme.GOLD, tip))
	b.add_theme_stylebox_override("hover", LobbyArt.ChevronBox.new(fill.lightened(0.14), UiTheme.GOLD.lightened(0.3), tip))
	b.add_theme_stylebox_override("focus", LobbyArt.ChevronBox.new(fill.lightened(0.14), UiTheme.GOLD.lightened(0.3), tip))
	b.add_theme_stylebox_override("pressed", LobbyArt.ChevronBox.new(fill.darkened(0.2), UiTheme.GOLD, tip))
	b.add_theme_stylebox_override("disabled", LobbyArt.ChevronBox.new(fill.darkened(0.5), UiTheme.GOLD_DIM, tip))
	b.add_theme_font_override("font", UiTheme.title_font())
	b.add_theme_font_size_override("font_size", 24 if big else UiTheme.FONT_BODY + 1)
	b.add_theme_color_override("font_color", UiTheme.TEXT_ON_FILL)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", UiTheme.TEXT_MUTED)
	return b


## Tab strip for windows with sections (room menu: Objetivos / Estoque / Sala).
## Restyle with select_tab(row, index) when the section changes.
static func tabs(names: Array, selected := 0) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	for i in names.size():
		var b := Button.new()
		b.text = str(names[i])
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", UiTheme.title_font())
		b.add_theme_font_size_override("font_size", UiTheme.FONT_BODY)
		b.add_theme_color_override("font_hover_color", UiTheme.TEXT)
		row.add_child(b)
	select_tab(row, selected)
	return row


static func select_tab(row: HBoxContainer, selected: int) -> void:
	for i in row.get_child_count():
		var b := row.get_child(i) as Button
		var on := i == selected
		var style := _box(UiTheme.SURFACE_RAISED if on else Color(0, 0, 0, 0), UiTheme.LINE if on else UiTheme.LINE_FAINT, 0, UiTheme.RADIUS_S, 0)
		style.border_width_bottom = 2 if on else 1
		style.content_margin_left = UiTheme.SPACE_M
		style.content_margin_right = UiTheme.SPACE_M
		style.content_margin_top = 5
		style.content_margin_bottom = 5
		style.corner_radius_bottom_left = 0
		style.corner_radius_bottom_right = 0
		for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(state, style)
		b.add_theme_color_override("font_color", UiTheme.GOLD if on else UiTheme.TEXT_DIM)
		b.add_theme_color_override("font_disabled_color", UiTheme.TEXT_MUTED)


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
const RESOURCE_ICON := {"plank": "planks", "block": "blocks", "leather": "tanned_leather",
	"raw_fish": "raw_fish", "mushroom": "mushroom", "honey": "honeycomb", "grilled_fish": "grilled_fish", "roasted_meat": "roasted_meat"}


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

static func ability_slot(icon: Texture2D, key: String, title: String, accent := UiTheme.GOLD) -> AbilitySlot:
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
	var box := _box(UiTheme.SURFACE_HUD, Color(accent, 0.8), 1, UiTheme.RADIUS_M, UiTheme.SPACE_S + 2)
	box.border_width_left = 4
	frame.add_theme_stylebox_override("panel", box)
	frame.add_child(label(text, UiTheme.FONT_BODY, UiTheme.TEXT))
	return frame


# --- Drawn controls ------------------------------------------------------------

## Gold corner rivets for windows (same as the lobby panel, without banners).
class Rivets:
	extends Control

	## The window's content margin: the rivets sit on the real corners.
	var inset := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var gold := Color(0.83, 0.68, 0.36)
		var a := Vector2.ONE * (9.0 - inset)
		var b := size + Vector2.ONE * (inset - 9.0)
		for corner: Vector2 in [a, Vector2(b.x, a.y), Vector2(a.x, b.y), b]:
			Draw.diamond(self, corner, Vector2(5, 5), gold.darkened(0.1), gold.lightened(0.2))
			draw_circle(corner, 1.6, Color(0.08, 0.16, 0.15))


## Little diamond of a resource color.
class Swatch:
	extends Control

	var color := Color.WHITE

	func _init(tint := Color.WHITE, edge := 12.0) -> void:
		color = tint
		custom_minimum_size = Vector2.ONE * edge
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		Draw.diamond(self, c, c, color.darkened(0.25))
		Draw.diamond(self, c - Vector2(0, c.y * 0.15), c * 0.7, color)


## Rounded meter with a soft gold rim, a highlight and optional text inside.
class Meter:
	extends Control

	var color := Color.WHITE:
		set(v):
			color = v
			queue_redraw()
	var value := 1.0:
		set(v):
			value = clampf(v, 0.0, 1.0)
			queue_redraw()
	var text := "":
		set(v):
			text = v
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := minf(size.y * 0.5, 4.0)
		var track := StyleBoxFlat.new()
		track.bg_color = UiTheme.SURFACE_DEEP
		track.border_color = UiTheme.LINE_FAINT
		track.set_border_width_all(1)
		track.set_corner_radius_all(int(r))
		draw_style_box(track, Rect2(Vector2.ZERO, size))
		if value > 0.0:
			var fill := StyleBoxFlat.new()
			fill.bg_color = color
			fill.set_corner_radius_all(int(r))
			var w := maxf((size.x - 2.0) * value, r * 2.0)
			draw_style_box(fill, Rect2(Vector2(1, 1), Vector2(w, size.y - 2.0)))
			draw_rect(Rect2(Vector2(1 + r, 1), Vector2(maxf(w - r * 2.0, 0.0), maxf(size.y * 0.22, 1.0))), Color(1, 1, 1, 0.22))
		if not text.is_empty() and size.y >= 13.0:
			var font := ThemeDB.fallback_font
			var fs := int(minf(size.y - 3.0, 13.0))
			var y := size.y * 0.5 + fs * 0.36
			draw_string_outline(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, 3, Color(0, 0, 0, 0.6))
			draw_string(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, UiTheme.TEXT)


## Keyboard / gamepad key in a small gold-rimmed box.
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
		var w := ThemeDB.fallback_font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		custom_minimum_size = Vector2(maxf(22.0, w + 12.0), 22)
		queue_redraw()

	func _draw() -> void:
		var box := StyleBoxFlat.new()
		box.bg_color = UiTheme.SURFACE_DEEP
		box.border_color = UiTheme.LINE
		box.set_border_width_all(1)
		box.border_width_bottom = 3
		box.set_corner_radius_all(4)
		draw_style_box(box, Rect2(Vector2.ZERO, size))
		draw_string(ThemeDB.fallback_font, Vector2(0, size.y * 0.5 + 3), key, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, UiTheme.GOLD)


## Ability slot: icon, name, key badge, radial cooldown (clockwise reveal with
## seconds), charge pips (e.g. dodge 2 charges) and a flash when it is ready.
## Feed it with set_cooldown(remaining, total) every frame.
class AbilitySlot:
	extends Control

	const EDGE := 58.0

	var icon: Texture2D
	var key := ""
	var title := ""
	var accent := Color(0.83, 0.68, 0.36)
	var remaining := 0.0
	var total := 1.0
	var charges := -1 # -1 = no charges
	var max_charges := 0
	var charge_progress := 0.0 # 0..1, how far the next charge is
	var active := false # toggled modes (build mode on)
	var disabled := false # cannot be used right now (downed, no target)
	var show_seconds := true # off for the short attack recovery
	var _flash := 0.0
	var _title_font: Font = UiTheme.title_font()

	func _init() -> void:
		custom_minimum_size = Vector2(EDGE + 18.0, EDGE + 27.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_cooldown(left: float, full: float) -> void:
		if remaining > 0.0 and left <= 0.0:
			_flash = 1.0
		remaining = maxf(left, 0.0)
		total = maxf(full, 0.01)
		queue_redraw()

	func set_charges(count: int, maximum: int, progress := 0.0) -> void:
		charges = count
		max_charges = maximum
		charge_progress = clampf(progress, 0.0, 1.0)
		queue_redraw()

	func _process(delta: float) -> void:
		if _flash > 0.0:
			_flash = maxf(0.0, _flash - delta * 2.5)
			queue_redraw()

	func _draw() -> void:
		var tile := Rect2(Vector2((size.x - EDGE) * 0.5, 0), Vector2(EDGE, EDGE))
		var center := tile.get_center()
		var box := StyleBoxFlat.new()
		box.bg_color = UiTheme.SURFACE_HUD.lightened(0.04)
		box.border_color = accent if active else UiTheme.LINE_SOFT
		box.set_border_width_all(2 if active else 1)
		box.set_corner_radius_all(UiTheme.RADIUS_S + 2)
		box.shadow_size = 3
		box.shadow_color = Color(0, 0, 0, 0.4)
		draw_style_box(box, tile)
		var tint := accent if not disabled else UiTheme.TEXT_MUTED
		if icon != null:
			var edge := 28.0
			draw_texture_rect(icon, Rect2(center - Vector2.ONE * edge * 0.5 - Vector2(0, 3), Vector2.ONE * edge), false, tint)
		# Radial cooldown: the dark wedge shrinks clockwise from 12 o'clock.
		if remaining > 0.0:
			var ratio := clampf(remaining / total, 0.0, 1.0)
			var pts := PackedVector2Array([center])
			var start := -PI * 0.5 + (1.0 - ratio) * TAU
			var steps := 32
			for i in steps + 1:
				var a := start + (TAU * ratio) * float(i) / steps
				pts.append(center + Vector2(cos(a), sin(a)) * EDGE * 0.72)
			var clip := tile.grow(-1.5)
			var clipped := Geometry2D.intersect_polygons(pts, PackedVector2Array([clip.position, Vector2(clip.end.x, clip.position.y), clip.end, Vector2(clip.position.x, clip.end.y)]))
			for poly: PackedVector2Array in clipped:
				draw_colored_polygon(poly, Color(0.01, 0.03, 0.03, 0.74))
			# Bright edge on the sweep so the remaining time reads at a glance.
			var edge_a := start
			draw_line(center, center + Vector2(cos(edge_a), sin(edge_a)) * EDGE * 0.48, Color(accent, 0.9), 2.0, true)
			var secs := "" if not show_seconds else str(ceili(remaining)) if remaining >= 1.0 else "%.1f" % remaining
			var font := _title_font
			draw_string_outline(font, Vector2(tile.position.x, center.y + 7), secs, HORIZONTAL_ALIGNMENT_CENTER, EDGE, 20, 4, Color(0, 0, 0, 0.7))
			draw_string(font, Vector2(tile.position.x, center.y + 7), secs, HORIZONTAL_ALIGNMENT_CENTER, EDGE, 20, UiTheme.TEXT)
		if _flash > 0.0:
			var glow := StyleBoxFlat.new()
			glow.bg_color = Color(accent, 0.25 * _flash)
			glow.border_color = Color(accent.lightened(0.4), _flash)
			glow.set_border_width_all(2)
			glow.set_corner_radius_all(UiTheme.RADIUS_S + 2)
			draw_style_box(glow, tile.grow(2.0 * _flash))
		# Charges: pips on the top edge.
		if charges >= 0:
			for i in max_charges:
				var p := Vector2(center.x + (i - (max_charges - 1) * 0.5) * 11.0, tile.position.y + 6)
				Draw.diamond(self, p, Vector2(4.5, 4.5), accent if i < charges else UiTheme.SURFACE_DEEP, UiTheme.LINE)
				if i == charges and charge_progress > 0.0:
					Draw.diamond(self, p, Vector2(3.5, 3.5) * charge_progress, Color(accent, 0.75))
		# Key badge on the bottom edge, name underneath.
		var font_body := ThemeDB.fallback_font
		var kw := maxf(20.0, font_body.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 10.0)
		var kr := Rect2(Vector2(center.x - kw * 0.5, tile.end.y - 10), Vector2(kw, 17))
		var kb := StyleBoxFlat.new()
		kb.bg_color = UiTheme.SURFACE_DEEP
		kb.border_color = UiTheme.LINE
		kb.set_border_width_all(1)
		kb.set_corner_radius_all(4)
		draw_style_box(kb, kr)
		draw_string(font_body, Vector2(kr.position.x, kr.position.y + 12.5), key, HORIZONTAL_ALIGNMENT_CENTER, kw, 11, UiTheme.GOLD)
		var title_size := 12
		while title_size > 9 and font_body.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x > size.x - 2.0:
			title_size -= 1
		draw_string_outline(font_body, Vector2(0, size.y - 2), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, title_size, 3, Color(0, 0, 0, 0.6))
		draw_string(font_body, Vector2(0, size.y - 2), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, title_size, UiTheme.TEXT if not disabled else UiTheme.TEXT_MUTED)

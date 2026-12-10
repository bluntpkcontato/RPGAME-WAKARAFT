extends RefCounted
## Hand-drawn lobby art: line icons, the stone arch around the 3D preview, the
## wood-and-metal title plaque, banners, ornamental dividers and the chevron
## buttons. Everything is vector drawing, so it stays crisp at any scale and
## needs no image assets. Colors come from ui_theme.gd.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Draw = preload("res://scripts/ui/lobby_draw.gd")

const STONE := Color(0.36, 0.37, 0.35)
const STONE_DARK := Color(0.2, 0.21, 0.2)
const STONE_LIGHT := Color(0.47, 0.48, 0.45)
const WOOD := Color(0.35, 0.23, 0.14)
const WOOD_DARK := Color(0.19, 0.12, 0.07)
const IRON := Color(0.17, 0.17, 0.17)
const EMERALD := Color(0.18, 0.78, 0.47)
const BANNER_GREEN := Color(0.13, 0.36, 0.22)


# ----------------------------------------------------------------------------

## A 24x24 line icon in gold. kind: name, race, class, hair, hair_color, beard,
## skin, outfit, ip, port, host, join, dice.
class Icon:
	extends Control

	var kind := "name"
	var color := Color(0.88, 0.72, 0.38)

	func _init(icon_kind := "name", icon_size := 24.0, tint := Color(0.88, 0.72, 0.38)) -> void:
		kind = icon_kind
		color = tint
		custom_minimum_size = Vector2.ONE * icon_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var s := minf(size.x, size.y) / 24.0
		var o := (size - Vector2.ONE * 24.0 * s) * 0.5
		var c := color
		var dark := Color(0.05, 0.1, 0.1)
		var p := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * s
		match kind:
			"name":
				draw_circle(p.call(12, 8), 4.2 * s, c)
				draw_colored_polygon(_pts(p, [[4, 21], [5, 16], [8, 13.5], [16, 13.5], [19, 16], [20, 21]]), c)
			"host":
				draw_circle(p.call(9, 8), 3.8 * s, c)
				draw_colored_polygon(_pts(p, [[2, 21], [3, 16], [6, 13.5], [12, 13.5], [15, 16], [16, 21]]), c)
				draw_line(p.call(19.5, 6), p.call(19.5, 14), c, 2.4 * s)
				draw_line(p.call(15.5, 10), p.call(23.5, 10), c, 2.4 * s)
			"join":
				draw_circle(p.call(15.5, 7.5), 3.4 * s, c.darkened(0.2))
				draw_colored_polygon(_pts(p, [[10, 19], [11, 14.5], [13.5, 12.5], [18, 12.5], [20.5, 14.5], [22, 19]]), c.darkened(0.2))
				draw_circle(p.call(8.5, 9), 3.8 * s, c)
				draw_colored_polygon(_pts(p, [[1.5, 21.5], [2.5, 16.5], [5, 14.5], [12, 14.5], [14.5, 16.5], [15.5, 21.5]]), c)
			"race":
				# Helmet with cheek guards and a nose bar.
				var dome := []
				for i in 9:
					var a := PI + PI * i / 8.0
					dome.append([12 + cos(a) * 8, 12 + sin(a) * 8])
				dome.append_array([[20, 19], [16, 20], [15, 14], [13, 14], [13, 20], [11, 20], [11, 14], [9, 14], [8, 20], [4, 19]])
				draw_colored_polygon(_pts(p, dome), c)
				draw_line(p.call(4.5, 11), p.call(19.5, 11), dark, 1.2 * s)
			"class":
				for flip: float in [1.0, -1.0]:
					var a: Vector2 = p.call(12 - 8 * flip, 20)
					var b: Vector2 = p.call(12 + 7 * flip, 3.5)
					draw_line(a, b, c, 2.4 * s)
					var dir := (b - a).normalized()
					var side := Vector2(-dir.y, dir.x)
					var guard := a + dir * 4.5 * s
					draw_line(guard - side * 3.2 * s, guard + side * 3.2 * s, c, 2.2 * s)
					draw_circle(a - dir * 1.0 * s, 1.6 * s, c)
			"hair":
				var arc := []
				for i in 11:
					var a := PI + PI * i / 10.0
					arc.append([12 + cos(a) * 8.5, 13 + sin(a) * 9])
				arc.append_array([[20.5, 20], [17.5, 15], [14, 11.5], [9, 12.5], [6.5, 15], [3.5, 20]])
				draw_colored_polygon(_pts(p, arc), c)
			"hair_color":
				var drop := [[12, 3]]
				for i in 13:
					var a := -0.35 + (PI + 0.7) * i / 12.0
					drop.append([12 + cos(a) * 6.5, 14.5 + sin(a) * 6.5])
				draw_colored_polygon(_pts(p, drop), c)
				draw_circle(p.call(9.5, 15), 1.6 * s, dark)
			"beard":
				var beard := [[4, 6], [8, 9], [16, 9], [20, 6], [20, 12]]
				for i in 9:
					var a := PI * i / 8.0
					beard.append([12 + cos(a) * 8, 13 + sin(a) * 9])
				beard.append([4, 12])
				draw_colored_polygon(_pts(p, beard), c)
				draw_colored_polygon(_pts(p, [[9, 12.5], [15, 12.5], [12, 14.5]]), dark)
			"skin":
				draw_rect(Rect2(p.call(7, 11), Vector2(10, 10) * s), c)
				for i in 4:
					var h: float = [6.0, 8.0, 7.5, 5.5][i]
					draw_rect(Rect2(p.call(7.2 + i * 2.5, 11 - h), Vector2(2.1, h + 1) * s), c)
				draw_colored_polygon(_pts(p, [[7, 17], [3, 12], [4.5, 10.5], [8, 13]]), c)
			"outfit":
				draw_colored_polygon(_pts(p, [[8, 3], [10, 5], [14, 5], [16, 3], [22, 7], [19.5, 11.5], [17, 10], [17, 21], [7, 21], [7, 10], [4.5, 11.5], [2, 7]]), c)
				draw_line(p.call(7, 15), p.call(17, 15), dark, 1.4 * s)
			"eyes", "eye_color":
				draw_colored_polygon(_pts(p, [[2, 12], [7, 7], [17, 7], [22, 12], [17, 17], [7, 17]]), c)
				draw_circle(p.call(12, 12), 4.0 * s, dark)
				draw_circle(p.call(12, 12), 2.1 * s, c if kind == "eye_color" else EMERALD)
			"ears":
				draw_colored_polygon(_pts(p, [[6, 19], [6, 9], [11, 5], [21, 5], [15, 13], [12, 19]]), c)
				draw_line(p.call(9, 14), p.call(14, 9), dark, 1.4 * s)
			"nose":
				draw_colored_polygon(_pts(p, [[11, 4], [14, 4], [17, 16], [13, 19], [8, 17]]), c)
			"mouth":
				draw_line(p.call(5, 11), p.call(9, 15), c, 2.2 * s)
				draw_line(p.call(9, 15), p.call(15, 15), c, 2.2 * s)
				draw_line(p.call(15, 15), p.call(19, 11), c, 2.2 * s)
			"body_type":
				draw_circle(p.call(12, 6.5), 3.2 * s, c)
				draw_colored_polygon(_pts(p, [[7, 11], [17, 11], [15.5, 20.5], [8.5, 20.5]]), c)
			"eyebrows":
				draw_line(p.call(4, 13), p.call(11, 9.5), c, 2.8 * s)
				draw_line(p.call(13, 9.5), p.call(20, 13), c, 2.8 * s)
			"starter_shirt":
				draw_colored_polygon(_pts(p, [[8, 4], [10, 6], [14, 6], [16, 4], [21, 7], [19, 11.5], [16.5, 10], [16.5, 20], [7.5, 20], [7.5, 10], [5, 11.5], [3, 7]]), c)
			"starter_pants":
				draw_colored_polygon(_pts(p, [[7, 4], [17, 4], [18, 20], [13.5, 20], [12, 11], [10.5, 20], [6, 20]]), c)
			"starter_boots":
				draw_colored_polygon(_pts(p, [[7, 5], [13, 5], [13, 15], [19, 16], [19, 20], [7, 20]]), c)
			"zoom_in":
				draw_arc(p.call(10.5, 10.5), 5.6 * s, 0.0, TAU, 16, c, 2.0 * s)
				draw_line(p.call(14.8, 14.8), p.call(20.5, 20.5), c, 2.4 * s)
				draw_line(p.call(7.8, 10.5), p.call(13.2, 10.5), c, 2.0 * s)
				draw_line(p.call(10.5, 7.8), p.call(10.5, 13.2), c, 2.0 * s)
			"zoom_out":
				draw_arc(p.call(10.5, 10.5), 5.6 * s, 0.0, TAU, 16, c, 2.0 * s)
				draw_line(p.call(14.8, 14.8), p.call(20.5, 20.5), c, 2.4 * s)
				draw_line(p.call(7.8, 10.5), p.call(13.2, 10.5), c, 2.0 * s)
			"ip":
				for pair: Array in [[[12, 6], [5, 18]], [[12, 6], [19, 18]], [[5, 18], [19, 18]]]:
					draw_line(p.call(pair[0][0], pair[0][1]), p.call(pair[1][0], pair[1][1]), c, 1.8 * s)
				for pt: Array in [[12, 6], [5, 18], [19, 18]]:
					draw_circle(p.call(pt[0], pt[1]), 3.2 * s, c)
			"port":
				for row in 3:
					var y := 4.0 + row * 6.0
					draw_rect(Rect2(p.call(3, y), Vector2(18, 4.6) * s), c)
					draw_circle(p.call(6.5, y + 2.3), 1.0 * s, dark)
					draw_line(p.call(10, y + 2.3), p.call(18, y + 2.3), dark, 1.0 * s)
			"dice":
				draw_rect(Rect2(p.call(3, 3), Vector2(18, 18) * s), Color(0.95, 0.9, 0.78))
				draw_rect(Rect2(p.call(3, 3), Vector2(18, 18) * s), c, false, 1.6 * s)
				for pt: Array in [[7.5, 7.5], [12, 12], [16.5, 16.5], [16.5, 7.5], [7.5, 16.5]]:
					draw_circle(p.call(pt[0], pt[1]), 1.6 * s, Color(0.25, 0.15, 0.1))
			"rotate_left", "rotate_right":
				var dir_sign := -1.0 if kind == "rotate_left" else 1.0
				draw_arc(p.call(12, 12.5), 7.0 * s, -PI * 0.15 if dir_sign > 0 else PI * 1.15, PI * 1.25 if dir_sign > 0 else -PI * 0.25, 18, c, 2.4 * s)
				var tip: Vector2 = p.call(12 + 7.6 * dir_sign, 8.0)
				draw_colored_polygon(Draw.polygon([tip + Vector2(-4.5 * dir_sign, -1) * s, tip + Vector2(2.5 * dir_sign, -3.5) * s, tip + Vector2(1.5 * dir_sign, 4) * s]), c)

	static func _pts(p: Callable, coords: Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for xy: Array in coords:
			out.append(p.call(float(xy[0]), float(xy[1])))
		return out


## Stone arch with banners and a keystone gem framing the 3D preview. Use it
## as a MarginContainer: the preview goes inside.
class ArchFrame:
	extends MarginContainer

	func _init() -> void:
		add_theme_constant_override("margin_left", 30)
		add_theme_constant_override("margin_right", 30)
		add_theme_constant_override("margin_top", 46)
		add_theme_constant_override("margin_bottom", 26)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var pillar := 24.0
		var arch_r := (w - pillar * 2.0) * 0.5
		var top := 14.0
		var spring := top + arch_r * 0.55
		# Interior: dark teal glow.
		var inner := PackedVector2Array()
		for i in 17:
			var a := PI + PI * i / 16.0
			inner.append(Vector2(w * 0.5 + cos(a) * arch_r, spring + sin(a) * arch_r * 0.55))
		inner.append(Vector2(w - pillar, h - 16))
		inner.append(Vector2(pillar, h - 16))
		draw_colored_polygon(inner, Color(0.06, 0.13, 0.13))
		for k in 5:
			var r := (5 - k) * 0.19
			draw_circle(Vector2(w * 0.5, h * 0.52), arch_r * r, Color(0.16, 0.32, 0.29, 0.16))
		# Pillars of stacked blocks.
		for side in 2:
			var x := 0.0 if side == 0 else w - pillar
			var y := spring
			var row := 0
			while y < h - 16:
				var bh := minf(26.0, h - 16 - y)
				var tone := STONE if row % 2 == 0 else STONE_LIGHT
				draw_rect(Rect2(x + 1, y + 1, pillar - 2, bh - 2), tone)
				draw_rect(Rect2(x + 1, y + 1, pillar - 2, bh - 2), STONE_DARK, false, 1.5)
				y += bh
				row += 1
		# Arch voussoirs.
		var stones := 9
		for i in stones:
			var a0 := PI + PI * i / stones
			var a1 := PI + PI * (i + 1) / stones
			var o0 := Vector2(cos(a0), sin(a0) * 0.55)
			var o1 := Vector2(cos(a1), sin(a1) * 0.55)
			var c := Vector2(w * 0.5, spring)
			var pts := PackedVector2Array([c + o0 * arch_r, c + o0 * (arch_r + pillar), c + o1 * (arch_r + pillar), c + o1 * arch_r])
			draw_colored_polygon(pts, STONE_LIGHT if i % 2 == 0 else STONE)
			pts.append(pts[0])
			draw_polyline(pts, STONE_DARK, 1.5, true)
		# Plinth and moss.
		draw_rect(Rect2(-6, h - 18, w + 12, 18), STONE_DARK)
		draw_rect(Rect2(-6, h - 18, w + 12, 4), STONE)
		for x in [6.0, w - 18.0, 26.0, w - 40.0]:
			draw_circle(Vector2(x, h - 18), 6.0, Color(0.27, 0.42, 0.2))
		# Banners hanging from the pillars and the keystone gem.
		Draw.banner(self, Vector2(-2, spring + 6), Vector2(26, 58))
		Draw.banner(self, Vector2(w - 24, spring + 6), Vector2(26, 58))
		Draw.gem(self, Vector2(w * 0.5, top + 4), 11.0)


## Gold line with a diamond in the middle.
class Divider:
	extends Control

	var gem_color := Color(0.18, 0.78, 0.47)

	func _init(height := 16.0) -> void:
		custom_minimum_size = Vector2(0, height)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var y := size.y * 0.5
		var gold := Color(0.83, 0.68, 0.36)
		var fade := Color(gold, 0.0)
		draw_polyline_colors(PackedVector2Array([Vector2(0, y), Vector2(size.x * 0.44, y)]), PackedColorArray([fade, gold]), 1.6)
		draw_polyline_colors(PackedVector2Array([Vector2(size.x * 0.56, y), Vector2(size.x, y)]), PackedColorArray([gold, fade]), 1.6)
		Draw.gem(self, Vector2(size.x * 0.5, y), 6.0, gem_color)


## Panel overlay: corner rivets, top banners and the gem on the bottom edge.
class PanelDecor:
	extends Control

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var gold := Color(0.83, 0.68, 0.36)
		for corner: Vector2 in [Vector2(14, 14), Vector2(w - 14, 14), Vector2(14, h - 14), Vector2(w - 14, h - 14)]:
			Draw.diamond(self, corner, Vector2(7, 7), gold.darkened(0.1), gold.lightened(0.2))
			draw_circle(corner, 2.2, Color(0.08, 0.16, 0.15))
		Draw.banner(self, Vector2(40, -6), Vector2(34, 74))
		Draw.banner(self, Vector2(w - 74, -6), Vector2(34, 74))
		Draw.gem(self, Vector2(w * 0.5, h + 1), 13.0)


## Wood-and-iron plaque behind the title, with a mountain crest.
class PlaqueDecor:
	extends Control

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## The plaque's content margins, so the art reaches the real edges.
	var pad := Vector2(40, 12)

	func _draw() -> void:
		draw_set_transform(-pad)
		var w := size.x + pad.x * 2.0
		var full_h := size.y + pad.y * 2.0
		var gold := Color(0.83, 0.68, 0.36)
		# Mountain crest on the top edge.
		var c := Vector2(w * 0.5, 2)
		draw_colored_polygon(Draw.polygon([c + Vector2(-44, 4), c + Vector2(-16, -12), c + Vector2(-4, -5), c + Vector2(10, -18), c + Vector2(44, 4)]), WOOD_DARK)
		draw_colored_polygon(Draw.polygon([c + Vector2(-37, 0), c + Vector2(-16, -8), c + Vector2(-5, -2), c + Vector2(10, -13), c + Vector2(37, 0)]), gold)
		draw_colored_polygon(Draw.polygon([c + Vector2(5, -9), c + Vector2(10, -13), c + Vector2(15, -9), c + Vector2(10, -10)]), Color(0.98, 0.94, 0.85))
		# Iron bands and rivets on both ends.
		for x: float in [14.0, w - 14.0]:
			draw_rect(Rect2(x - 7, 6, 14, full_h - 12), IRON)
			for y: float in [14.0, full_h - 14.0]:
				draw_circle(Vector2(x, y), 3.0, Color(0.55, 0.55, 0.52))
				draw_circle(Vector2(x - 0.8, y - 0.8), 1.2, Color(0.8, 0.8, 0.76))


## Button and badge shape with chevron ends, a gold rim and a top highlight.
class ChevronBox:
	extends StyleBox

	var fill := Color(0.33, 0.56, 0.22)
	var rim := Color(0.83, 0.68, 0.36)
	var point := 14.0

	func _init(fill_color := Color(0.33, 0.56, 0.22), rim_color := Color(0.83, 0.68, 0.36), tip := 14.0) -> void:
		fill = fill_color
		rim = rim_color
		point = tip
		content_margin_left = tip + 12.0
		content_margin_right = tip + 12.0
		content_margin_top = 8.0
		content_margin_bottom = 8.0

	func _draw(to_canvas_item: RID, rect: Rect2) -> void:
		var r := rect
		var mid := r.position.y + r.size.y * 0.5
		var shadow := PackedVector2Array([
			Vector2(r.position.x + 2, mid + 4), Vector2(r.position.x + point + 2, r.position.y + 4),
			Vector2(r.end.x - point + 2, r.position.y + 4), Vector2(r.end.x + 2, mid + 4),
			Vector2(r.end.x - point + 2, r.end.y + 4), Vector2(r.position.x + point + 2, r.end.y + 4),
		])
		RenderingServer.canvas_item_add_polygon(to_canvas_item, shadow, PackedColorArray([Color(0, 0, 0, 0.45)]))
		var outer := _shape(r, 0.0)
		RenderingServer.canvas_item_add_polygon(to_canvas_item, outer, PackedColorArray([rim]))
		var body := _shape(r, 3.0)
		RenderingServer.canvas_item_add_polygon(to_canvas_item, body, PackedColorArray([fill]))
		var top := PackedVector2Array([body[0], body[1], body[2], body[3]])
		RenderingServer.canvas_item_add_polygon(to_canvas_item, top, PackedColorArray([fill.lightened(0.12)]))

	func _shape(r: Rect2, inset: float) -> PackedVector2Array:
		var mid := r.position.y + r.size.y * 0.5
		var full_mid := mid
		return PackedVector2Array([
			Vector2(r.position.x + inset, full_mid), Vector2(r.position.x + point + inset * 0.5, r.position.y + inset),
			Vector2(r.end.x - point - inset * 0.5, r.position.y + inset), Vector2(r.end.x - inset, full_mid),
			Vector2(r.end.x - point - inset * 0.5, r.end.y - inset), Vector2(r.position.x + point + inset * 0.5, r.end.y - inset),
		])

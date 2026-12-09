extends RefCounted
## Static drawing helpers shared by the lobby art classes (lobby_art.gd).

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const EMERALD := Color(0.18, 0.78, 0.47)
const BANNER_GREEN := Color(0.13, 0.36, 0.22)


static func polygon(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in points:
		out.append(p)
	return out


static func diamond(canvas: CanvasItem, center: Vector2, radius: Vector2, fill: Color, rim := Color.TRANSPARENT) -> void:
	var pts := polygon([center + Vector2(0, -radius.y), center + Vector2(radius.x, 0), center + Vector2(0, radius.y), center + Vector2(-radius.x, 0)])
	canvas.draw_colored_polygon(pts, fill)
	if rim.a > 0.0:
		pts.append(pts[0])
		canvas.draw_polyline(pts, rim, 1.5, true)


## A faceted gem: gold setting, colored body and a highlight facet.
static func gem(canvas: CanvasItem, center: Vector2, size: float, color := EMERALD) -> void:
	diamond(canvas, center, Vector2(size * 0.9, size * 1.15), UiTheme.GOLD.darkened(0.15))
	diamond(canvas, center, Vector2(size * 0.68, size * 0.9), color.darkened(0.25))
	canvas.draw_colored_polygon(polygon([center + Vector2(0, -size * 0.9), center + Vector2(size * 0.68, 0), center, center + Vector2(-size * 0.3, -size * 0.3)]), color)
	canvas.draw_colored_polygon(polygon([center + Vector2(-size * 0.25, -size * 0.45), center + Vector2(-size * 0.05, -size * 0.6), center + Vector2(-size * 0.12, -size * 0.25)]), color.lightened(0.6))


## Hanging pennant with a gold rim and a small emblem.
static func banner(canvas: CanvasItem, top_left: Vector2, size: Vector2, color := BANNER_GREEN) -> void:
	var w := size.x
	var h := size.y
	var pts := polygon([top_left, top_left + Vector2(w, 0), top_left + Vector2(w, h), top_left + Vector2(w * 0.5, h - w * 0.45), top_left + Vector2(0, h)])
	canvas.draw_colored_polygon(pts, color)
	pts.append(pts[0])
	canvas.draw_polyline(pts, UiTheme.GOLD, 2.0, true)
	canvas.draw_line(top_left + Vector2(-4, 1), top_left + Vector2(w + 4, 1), UiTheme.GOLD.darkened(0.2), 4.0)
	diamond(canvas, top_left + Vector2(w * 0.5, h * 0.42), Vector2(w * 0.2, w * 0.26), UiTheme.GOLD)
	diamond(canvas, top_left + Vector2(w * 0.5, h * 0.42), Vector2(w * 0.09, w * 0.12), color.lightened(0.15))

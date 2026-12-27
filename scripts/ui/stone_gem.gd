extends Control
## Desenho facetado de uma pedra de poder; apagada enquanto o personagem não a tem.

const CROWN := [Vector2(-0.55, -0.62), Vector2(0.55, -0.62), Vector2(0.95, -0.14), Vector2(0, 0.96), Vector2(-0.95, -0.14)]

var color := Color.WHITE
var lit := true


static func make(tint: Color, on: bool, edge := 52.0) -> Control:
	var gem: Control = new()
	gem.color = tint
	gem.lit = on
	gem.custom_minimum_size = Vector2(edge, edge)
	gem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gem


func _draw() -> void:
	var base := color if lit else Color(0.36, 0.37, 0.38)
	var mid := size * 0.5
	var r := minf(size.x, size.y) * 0.44
	var at := func(p: Vector2) -> Vector2: return mid + p * r
	if lit:
		draw_circle(mid, r * 1.12, Color(base, 0.13))
	var left := Vector2(-0.4, -0.14)
	var right := Vector2(0.4, -0.14)
	for facet: Array in [
			[[CROWN[0], CROWN[1], right, left], 0.42],
			[[CROWN[4], CROWN[0], left], 0.12],
			[[CROWN[1], CROWN[2], right], 0.02],
			[[CROWN[4], left, CROWN[3]], -0.12],
			[[left, right, CROWN[3]], 0.16],
			[[right, CROWN[2], CROWN[3]], -0.3]]:
		var points := PackedVector2Array()
		for p: Vector2 in facet[0]:
			points.append(at.call(p))
		var light := float(facet[1])
		draw_colored_polygon(points, base.lightened(light) if light > 0.0 else base.darkened(-light))
	var edge := PackedVector2Array()
	for p: Vector2 in CROWN + [CROWN[0]]:
		edge.append(at.call(p))
	draw_polyline(edge, base.darkened(0.55), 2.0, true)

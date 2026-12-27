extends Control
## Medalhão da passiva, ao lado da vida: o emblema da classe vai enchendo de baixo para cima e
## brilha quando está pronto. Regras e textos em scripts/game/passives.gd.

const Passives = preload("res://scripts/game/passives.gd")
const COLORS := {"guardian": Color("#f2bd4b"), "arcanist": Color("#7fdcff"), "ranger": Color("#a8dc62"), "druid": Color("#5fc98a"), "necromancer": Color("#46e8b2")}
const RIM := Color("#8a6a3c")
const RIM_LIGHT := Color("#d8b476")
const INK := Color("#17130f")
const EDGE := 50.0

var _class := ""
var _fill := 0.0
var _goal := 0.0
var _burst := 0.0
var _clock := 0.0
var _shape: PackedVector2Array


func _init() -> void:
	name = "PassiveBadge"
	custom_minimum_size = Vector2(EDGE, EDGE)
	mouse_filter = Control.MOUSE_FILTER_PASS


## Emblema de cada classe, em volta do centro, com raio 1.
static func emblem(class_id: String) -> PackedVector2Array:
	match class_id:
		"guardian":      # escudo
			return PackedVector2Array([Vector2(0, -0.95), Vector2(0.35, -0.75), Vector2(0.8, -0.68), Vector2(0.78, 0.0),
					Vector2(0.55, 0.5), Vector2(0, 0.98), Vector2(-0.55, 0.5), Vector2(-0.78, 0.0), Vector2(-0.8, -0.68), Vector2(-0.35, -0.75)])
		"arcanist":      # estrela de quatro pontas
			var star := PackedVector2Array()
			for i in 8:
				var far := 1.05 if i % 4 == 0 else 0.8 if i % 2 == 0 else 0.3
				star.append(Vector2.UP.rotated(TAU * i / 8.0) * far)
			return star
		"ranger":        # ponta de flecha com penas
			return PackedVector2Array([Vector2(0, -1.02), Vector2(0.62, -0.22), Vector2(0.2, -0.3), Vector2(0.2, 0.3), Vector2(0.55, 0.62),
					Vector2(0.55, 1.0), Vector2(0, 0.62), Vector2(-0.55, 1.0), Vector2(-0.55, 0.62), Vector2(-0.2, 0.3), Vector2(-0.2, -0.3), Vector2(-0.62, -0.22)])
		"necromancer":   # crânio estilizado
			return PackedVector2Array([
				Vector2(0, -0.96), Vector2(0.55, -0.82), Vector2(0.82, -0.38), Vector2(0.76, 0.14),
				Vector2(0.46, 0.36), Vector2(0.42, 0.90), Vector2(-0.42, 0.90), Vector2(-0.46, 0.36),
				Vector2(-0.76, 0.14), Vector2(-0.82, -0.38), Vector2(-0.55, -0.82),
			])
	# folha
	var leaf := PackedVector2Array()
	for i in 13:
		var down := i / 12.0
		leaf.append(Vector2(0.72 * sin(PI * pow(down, 0.8)) + 0.07 * down, -1.0 + 1.65 * down))
	leaf.append(Vector2(0.07, 1.0))
	for i in range(leaf.size() - 1, 0, -1):
		leaf.append(Vector2(-leaf[i].x, leaf[i].y))
	return leaf


func show_player(player: Node) -> void:
	var class_id := str(player.get("class_id"))
	if class_id != _class:
		_class = class_id
		visible = Passives.INFO.has(class_id)
		if not visible:
			return
		_shape = emblem(class_id)
		tooltip_text = "%s\n%s" % [Passives.INFO[class_id]["name"], Passives.INFO[class_id]["info"]]
		_fill = 0.0
	if class_id == "ranger":      # sem pontos: enche enquanto descansa
		_goal = 1.0 - clampf(float(player.get("passive_wait")) / Passives.STEP_REST, 0.0, 1.0)
	else:
		_goal = float(player.get("passive_points")) / maxf(Passives.most(class_id), 1.0)


func ready_now() -> bool:
	return _goal >= 0.999


## Gastou: um clarão no medalhão.
func burst() -> void:
	_burst = 1.0


var _drawn := 0

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock += delta
	_burst = maxf(0.0, _burst - delta * 2.2)
	_fill = move_toward(_fill, _goal, delta * 3.0)
	# parado, o medalhão não muda: só redesenha com brilho, clarão ou enchimento em curso
	var now := hash([_class, _goal, _fill, _burst, size, ready_now()])
	if now != _drawn or (ready_now() and _fill > 0.98):
		_drawn = now
		queue_redraw()


func _draw() -> void:
	if _shape.is_empty():
		return
	var color: Color = COLORS.get(_class, Color.WHITE)
	var mid := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - 3.0
	var pulse := 0.5 + 0.5 * sin(_clock * 4.0)
	var lit := ready_now() and _fill > 0.98
	if lit:
		for i in 3:
			draw_circle(mid, radius + 3.0 - i, Color(color, 0.10 + 0.10 * pulse))
	draw_circle(mid, radius, INK)
	draw_circle(mid, radius - 1.5, RIM)
	draw_arc(mid, radius - 2.0, PI * 1.05, PI * 1.85, 20, RIM_LIGHT, 1.6, true)
	draw_circle(mid, radius - 4.0, INK)
	draw_circle(mid, radius - 5.0, Color(color.darkened(0.82), 1.0))
	var span := radius - 9.0
	var whole := PackedVector2Array()
	for point: Vector2 in _shape:
		whole.append(mid + point * span)
	draw_colored_polygon(whole, color.darkened(0.62))
	if _fill > 0.01:
		var line := mid.y + span - 2.0 * span * _fill
		var water := PackedVector2Array([Vector2(0, line), Vector2(size.x, line), Vector2(size.x, size.y), Vector2(0, size.y)])
		for piece: PackedVector2Array in Geometry2D.intersect_polygons(whole, water):
			if piece.size() >= 3:
				draw_colored_polygon(piece, color.lightened(0.25 * pulse) if lit else color)
	var outline := whole.duplicate()
	outline.append(whole[0])
	if _class == "druid":      # nervura
		draw_line(mid + Vector2(0, -0.6) * span, mid + Vector2(0, 0.7) * span, Color(INK, 0.6), 1.2, true)
	elif _class == "necromancer":      # órbitas do crânio
		draw_circle(mid + Vector2(-0.28, -0.1) * span, 0.16 * span, INK)
		draw_circle(mid + Vector2(0.28, -0.1) * span, 0.16 * span, INK)
		draw_line(mid + Vector2(-0.15, 0.56) * span, mid + Vector2(-0.15, 0.84) * span, INK, 1.4, true)
		draw_line(mid + Vector2(0.15, 0.56) * span, mid + Vector2(0.15, 0.84) * span, INK, 1.4, true)
	draw_polyline(outline, INK, 2.2, true)
	draw_polyline(outline, Color(color.lightened(0.45), 1.0 if lit else 0.55), 1.0, true)
	# um risco no aro para cada ponto que falta ou já veio
	var most := Passives.most(_class)
	if most > 1:
		var have := roundi(_goal * most)
		for i in most:
			var from := -PI * 0.5 + TAU * (i + 0.12) / most
			draw_arc(mid, radius - 2.6, from, from + TAU * 0.76 / most, 8, color.lightened(0.2) if i < have else Color(INK, 0.75), 2.4, true)
	if _burst > 0.0:
		draw_circle(mid, radius - 4.0, Color(1, 1, 1, 0.6 * _burst))
		draw_arc(mid, radius + 4.0 * (1.0 - _burst), 0.0, TAU, 32, Color(color, _burst), 2.5, true)

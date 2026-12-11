extends Control
class_name Minimap
## Stylized circular minimap with north compass badge: draws the clearing,
## trail, hearth, built structures, open rifts, enemies and players (J1..J4).

const GameData = preload("res://scripts/game/game_data.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")

const WORLD_RADIUS := 225.0
const PLAYER_COLORS: Array[Color] = [
	Color(0.24, 0.65, 1.0, 1.0),
	Color(0.26, 0.85, 0.52, 1.0),
	Color(0.98, 0.64, 0.22, 1.0),
	Color(0.88, 0.38, 0.78, 1.0),
]

var _director: Node
var _trail_points: PackedVector3Array = PackedVector3Array()
var _routes: Array[PackedVector3Array] = []
var _north_label: Label


func _ready() -> void:
	custom_minimum_size = Vector2(168, 168)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_north_label = Label.new()
	_north_label.text = "N"
	_north_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_north_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_north_label.add_theme_font_override("font", UiTheme.title_font())
	_north_label.add_theme_font_size_override("font_size", 12)
	_north_label.add_theme_color_override("font_color", UiTheme.GOLD)
	_north_label.size = Vector2(20, 20)
	_north_label.position = Vector2(74, -2)
	add_child(_north_label)


func _process(_delta: float) -> void:
	if not visible:
		return
	if _director == null:
		_director = get_tree().get_first_node_in_group("director")
	if _trail_points.is_empty():
		var trail := get_tree().current_scene.find_child("DirtTrail", true, false) if get_tree().current_scene != null else null
		if trail != null:
			var pts: Variant = trail.get("centerline")
			if pts is PackedVector3Array:
				_trail_points = pts
	if _routes.is_empty() and get_tree().current_scene != null:
		var frontier := get_tree().current_scene.get_node_or_null("Frontier")
		if frontier != null:
			_routes = frontier.call("map_routes")
	queue_redraw()


func _world_to_map(pos: Vector3, center: Vector2, map_radius: float) -> Vector2:
	# Rotate by +45 deg around Y so the minimap matches the isometric camera (+10, 12, +10) screen orientation.
	var rel := Vector2(pos.x, pos.z) / WORLD_RADIUS
	var angle := -PI * 0.25
	var rx := rel.x * cos(angle) - rel.y * sin(angle)
	var ry := rel.x * sin(angle) + rel.y * cos(angle)
	var mapped := Vector2(rx, ry)
	if mapped.length() > 0.92:
		mapped = mapped.normalized() * 0.92
	return center + mapped * map_radius


func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - 8.0
	if radius <= 8.0:
		return

	# Outer shadow and forest backdrop.
	draw_circle(center + Vector2(0, 3), radius + 4.0, Color(0.0, 0.0, 0.0, 0.45))
	draw_circle(center, radius + 3.0, Color(0.10, 0.16, 0.14, 0.96))
	draw_circle(center, radius, Color(0.16, 0.26, 0.17, 0.96))
	draw_circle(center, radius * 0.78, Color(0.22, 0.34, 0.19, 0.96))

	# Topographic relief highlights: mountain massif, terraces & pond.
	for plateau: Array in [
		[Vector3(-196, 2.6, 4), 10.5, Color(0.32, 0.38, 0.24, 0.85)],
		[Vector3(28, 2.8, 113), 7.5, Color(0.35, 0.39, 0.29, 0.85)],
		[Vector3(105, 4.5, -92), 8.0, Color(0.42, 0.41, 0.39, 0.9)],
		[Vector3(42, 6.0, -64), 14.0, Color(0.34, 0.35, 0.38, 0.75)],
	]:
		var p_mp := _world_to_map(plateau[0], center, radius)
		draw_circle(p_mp, plateau[1], plateau[2])
	draw_circle(_world_to_map(Vector3(105, 0, 52), center, radius), 4.2, Color("#4b8896"))
	for climb: Dictionary in WorldTerrain.CLIMB_FORMATIONS:
		var cp := _world_to_map(Vector3(climb["center"].x, float(climb["summit_h"]), climb["center"].y), center, radius)
		var tri := PackedVector2Array([cp + Vector2(0, -4.2), cp + Vector2(3.8, 2.8), cp + Vector2(-3.8, 2.8)])
		draw_colored_polygon(tri, Color(0.68, 0.64, 0.56, 0.92))
		draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(0.92, 0.88, 0.78, 0.9), 1.0, true)

	# Dirt trail silhouette: dark casing + bright sand core so routes pop on the minimap.
	var paths := _routes.duplicate()
	if _trail_points.size() >= 2:
		paths.append(_trail_points)
	for path: PackedVector3Array in paths:
		var poly := PackedVector2Array()
		for p: Vector3 in path:
			poly.append(_world_to_map(p, center, radius))
		draw_polyline(poly, Color(0.18, 0.14, 0.09, 0.85), 4.0, true)
		draw_polyline(poly, Color(0.86, 0.75, 0.50, 0.94), 2.4, true)
	var bank := GameData.WORLD_HALF_EXTENTS.y
	var river := PackedVector2Array([_world_to_map(Vector3(-45, 0, -bank), center, radius), _world_to_map(Vector3(-45, 0, bank), center, radius)])
	draw_polyline(river, Color("#54949f"), 4.0, true)
	var placed_labels: Array[Rect2] = []
	var label_font := get_theme_default_font()
	for landmark: String in GameData.MAP_LANDMARKS:
		if landmark.begins_with("Ponte"):
			continue
		var icon := _world_to_map(GameData.MAP_LANDMARKS[landmark], center, radius)
		draw_circle(icon, 2.8, UiTheme.GOLD)
		var short_name := landmark.get_slice(" / ", 0)
		var text_sz := label_font.get_string_size(short_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
		var best_pos := icon + Vector2(-text_sz.x * 0.5, -5.0)
		var offsets: Array[Vector2] = [
			Vector2(-text_sz.x * 0.5, -5.0),
			Vector2(-text_sz.x * 0.5, 12.0),
			Vector2(5.0, 3.0),
			Vector2(-text_sz.x - 5.0, 3.0),
			Vector2(-text_sz.x * 0.5, -14.0),
			Vector2(-text_sz.x * 0.5, 21.0),
		]
		for off: Vector2 in offsets:
			var cand := icon + off
			var rect := Rect2(cand.x - 2.0, cand.y - text_sz.y, text_sz.x + 4.0, text_sz.y + 2.0)
			if rect.get_center().distance_to(center) > radius - 6.0:
				continue
			var hits := false
			for prev: Rect2 in placed_labels:
				if prev.intersects(rect):
					hits = true
					break
			if not hits:
				best_pos = cand
				break
		placed_labels.append(Rect2(best_pos.x - 2.0, best_pos.y - text_sz.y, text_sz.x + 4.0, text_sz.y + 2.0))
		draw_string_outline(label_font, best_pos, short_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 3, Color(0.03, 0.05, 0.04, 0.9))
		draw_string(label_font, best_pos, short_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UiTheme.TEXT)

	# Built structures.
	if _director != null:
		var structures: Dictionary = _director.get("structures")
		for id: String in structures:
			if id == "hearth" or not bool(structures[id].get("built", false)):
				continue
			var data: Dictionary = GameData.structure_data(structures[id])
			var mp := _world_to_map(data.get("pos", Vector3.ZERO), center, radius)
			var col := Color(0.95, 0.82, 0.42, 0.95) if data.get("kind") == "torch" else Color(0.76, 0.68, 0.52, 0.95)
			var sz := 3.2 if data.get("kind") == "tower" else 2.4
			draw_rect(Rect2(mp - Vector2(sz, sz), Vector2(sz * 2.0, sz * 2.0)), col)

		# Open rifts during dusk/night.
		var phase: String = str(_director.get("phase"))
		if phase in ["dusk", "night"] and (not _director.get("expedition") or not str(_director.get("raid_target")).is_empty()):
			for rpos: Vector3 in _director.call("rift_positions"):
				var rp := _world_to_map(rpos, center, radius)
				draw_circle(rp, 5.2, Color(0.68, 0.35, 1.0, 0.35))
				draw_circle(rp, 3.0, Color(0.84, 0.55, 1.0, 0.95))
		elif _local_perks().get("rift_sense", false):
			# Arcanists feel where the rifts will tear open, even by day.
			for rpos: Vector3 in _director.call("rift_positions"):
				var rp := _world_to_map(rpos, center, radius)
				draw_arc(rp, 4.2, 0.0, TAU, 16, Color(0.84, 0.55, 1.0, 0.55), 1.4, true)

	# Camp hearth.
	var hp := _world_to_map(GameData.HEARTH_POS, center, radius)
	draw_circle(hp, 5.5, Color(1.0, 0.55, 0.15, 0.35))
	draw_circle(hp, 3.2, Color(1.0, 0.72, 0.24, 1.0))

	# Enemies.
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		if not (enemy is Node3D) or not bool(enemy.call("is_alive")):
			continue
		var ep := _world_to_map((enemy as Node3D).global_position, center, radius)
		var is_boss := str(enemy.get("kind")) == "troll"
		draw_circle(ep, 4.6 if is_boss else 2.6, Color(0.92, 0.26, 0.95, 1.0) if is_boss else Color(0.95, 0.26, 0.24, 0.95))
		if _tracked(enemy as Node3D):
			# Rangers track prey close by: a pale ring that pulses.
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
			draw_arc(ep, 5.0 + pulse * 1.5, 0.0, TAU, 14, Color(0.78, 1.0, 0.62, 0.5 + pulse * 0.4), 1.3, true)

	# Players (J1..J4).
	for player: Node in get_tree().get_nodes_in_group("players"):
		if not (player is Node3D):
			continue
		var pp := _world_to_map((player as Node3D).global_position, center, radius)
		var slot := clampi(int(player.get("player_slot")), 0, PLAYER_COLORS.size() - 1)
		var col := PLAYER_COLORS[slot]
		var is_local := player.is_multiplayer_authority()
		if is_local:
			draw_circle(pp, 5.4, Color(1.0, 1.0, 1.0, 0.95))
		draw_circle(pp, 3.8 if is_local else 3.2, col)

	# Ornate gold bezel.
	draw_arc(center, radius + 1.0, 0.0, TAU, 48, UiTheme.GOLD, 2.8, true)
	draw_arc(center, radius - 2.0, 0.0, TAU, 48, UiTheme.GOLD_DIM, 1.2, true)

	# North badge on top rim (label child renders crisp "N" glyph).
	var n_pos := center + Vector2(-1, -1).normalized() * (radius + 1.0)
	draw_circle(n_pos, 10.0, Color(0.11, 0.16, 0.18, 0.98))
	draw_arc(n_pos, 10.0, 0.0, TAU, 24, UiTheme.GOLD, 1.8, true)
	if _north_label != null:
		_north_label.position = n_pos - Vector2(10.0, 10.0)


func _local_player() -> Node3D:
	for player: Node in get_tree().get_nodes_in_group("players"):
		if player.is_multiplayer_authority():
			return player as Node3D
	return null


func _local_perks() -> Dictionary:
	var me := _local_player()
	return GameData.class_perks(str(me.get("class_id"))) if me != null else {}


func _tracked(enemy: Node3D) -> bool:
	var me := _local_player()
	if me == null:
		return false
	var reach := float(GameData.class_perks(str(me.get("class_id"))).get("track_radius", 0.0))
	return reach > 0.0 and enemy.global_position.distance_to(me.global_position) <= reach

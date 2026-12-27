extends Node3D
## Coisa para examinar num dos lugares novos: achado de missão ou texto solto.
## O anfitrião valida e guarda (quests.far_search); quem examinou recebe o texto para ler.

const Craft = preload("res://scripts/world/village_craft.gd")
const FarQuests = preload("res://scripts/game/far_quests.gd")
## Some do chão quando é recolhido.
const TAKEN := ["letter", "book", "sack", "barrel", "crate", "bottle", "valve", "compass", "gauge"]

var quest_id := ""      # vazio = texto solto
var step := 0
var lore_id := ""
var data := {}
var display_name := ""
var _before: Node3D
var _after: Node3D
var _solid: Node3D
var _mark: Label3D
var _light: OmniLight3D
var _done := false
var _clock := 0.0
var _director: Node


static func spot(find: Dictionary) -> Vector3:
	var at: Vector2 = find["at"]
	return Vector3(at.x, float(find["y"]) if find.has("y") else WorldTerrain.height_at(at.x, at.y) + float(find.get("up", 0.0)), at.y)


func _ready() -> void:
	data = FarQuests.LORE[lore_id] if quest_id.is_empty() else FarQuests.QUESTS[quest_id]["finds"][step]
	display_name = str(data["name"])
	position = spot(data)
	rotation.y = float(data.get("yaw", 0.4))
	add_to_group("interactable")
	add_to_group("far_finds")
	set_meta("face_height", 0.55)
	_before = Craft.node(self)
	_after = Craft.node(self)
	_model(str(data["model"]))
	Craft.bake(_before)
	Craft.bake(_after)
	_after.visible = false
	for g: Node in find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).visibility_range_end = 70.0
	_mark = Label3D.new()
	_mark.text = "?"
	_mark.font_size = 58
	_mark.outline_size = 14
	_mark.modulate = Color("#ffd96a")
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.no_depth_test = true
	_mark.visible = false
	_mark.position.y = 1.75 if str(data["model"]) in ["lantern", "ribbon", "sign"] else 1.35
	add_child(_mark)
	if quest_id.is_empty():
		set_process(false)
	else:
		_clock = float(get_instance_id() % 41) * 0.01


func distance_to(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


func interaction_radius() -> float:
	return 2.2


func _quests() -> Node:
	if _director == null or not is_instance_valid(_director):
		_director = get_tree().get_first_node_in_group("director")
	return _director.get("quests") if _director != null and bool(_director.call("is_running")) else null


func interaction_info(player: Node) -> Dictionary:
	var quests := _quests()
	if quests == null or absf((player as Node3D).global_position.y - global_position.y) > 2.2:
		return {}
	var verb := "Ler / Read"
	if not quest_id.is_empty():
		match str(quests.call("far_state", quest_id, step)):
			"open":
				verb = str(data["do"])
			"unknown":
				verb = "Examinar / Examine"
			"done":
				if not data.has("read") or str(data["model"]) in TAKEN:
					return {}
			_:
				return {}
	elif data["model"] in ["backpack", "barrel_note", "crate_note"]:
		verb = "Examinar / Examine"
	var words := verb.split(" / ")
	var names := display_name.split(" / ")
	return {"kind": "side_quest_search", "priority": 3, "hold": 0.45, "ok": true, "text": "%s: %s / %s: %s" % [words[0], names[0], words[1], names[1]]}


func _process(delta: float) -> void:
	_clock -= delta
	if _clock > 0.0:
		return
	_clock = 0.40
	var quests := _quests()
	if quests == null or quest_id.is_empty() or has_meta("talking_to"):   # aberto na mão: some só ao fechar
		return
	var state := str(quests.call("far_state", quest_id, step))
	_mark.visible = state == "open" and FarQuests.close_by(self)
	if _done == (state == "done"):
		return
	_done = state == "done"
	_after.visible = _done
	if str(data["model"]) in TAKEN:
		_before.visible = not _done
		if _solid != null:
			for shape: CollisionShape3D in _solid.find_children("*", "CollisionShape3D", true, false):
				shape.set_deferred("disabled", _done)
	if _light != null:
		_light.visible = _done


@rpc("any_peer", "call_local", "reliable")
func request_search() -> void:
	if not multiplayer.is_server():
		return
	var director := get_tree().get_first_node_in_group("director")
	if director == null or not director.call("is_running"):
		return
	var sender := maxi(multiplayer.get_remote_sender_id(), 1)
	var player: Node3D = director.call("player_for_peer", sender)
	if player == null or player.get("downed") or player.global_position.distance_to(global_position) > 3.6:
		return
	var words := str(director.get("quests").call("far_search", self, director))
	if not words.is_empty():
		_open_reading.rpc_id(sender, words)


## Abre o texto na mesma caixa das conversas, só para quem examinou.
@rpc("authority", "call_local", "reliable")
func _open_reading(words: String) -> void:
	set_meta("story", words)
	for player: Node in get_tree().get_nodes_in_group("players"):
		if player.is_multiplayer_authority():
			get_tree().call_group("journal", "talk", player, self, {"kind": "reading"})
			return


# --- Modelos ----------------------------------------------------------------------

func _block(size: Vector3) -> void:
	_solid = Craft.node(self)
	Craft.solid(_solid, Vector3(0, size.y * 0.5, 0), size)


func _lit(at: Vector3, hex: String, reach: float) -> void:
	_light = OmniLight3D.new()
	_light.position = at
	_light.light_color = Color(hex)
	_light.light_energy = 2.4
	_light.omni_range = reach
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 38.0
	_light.distance_fade_length = 14.0
	_light.visible = false
	add_child(_light)


func _model(kind: String) -> void:
	var b := _before
	var wood := Craft.mat("wood", "#8a5e38")
	var dark := Craft.mat("wood", "#54361f")
	var stone := Craft.mat("stone", "#a3a49c")
	var iron := Craft.mat("iron", "#3f3b38")
	var paper := Craft.mat("cloth", "#f3e6c4")
	var brass := Craft.mat("", "#d9a03a")
	match kind:
		"letter":
			Craft.block(b, paper, Vector3(0.62, 0.03, 0.44), Vector3(0, 0.16, 0), Vector3(8, 12, 4), 0.01)
			Craft.block(b, paper, Vector3(0.58, 0.03, 0.42), Vector3(0.05, 0.12, 0.05), Vector3(3, -9, 0), 0.01)
			Craft.ball(b, Craft.mat("", "#b3322c"), Vector3(0.12, 0.2, 0.08), 0.07, Vector3(1, 0.4, 1))
			Craft.block(b, stone, Vector3(0.5, 0.12, 0.4), Vector3(0, 0.05, 0), Vector3(0, 30, 0), 0.05)
		"book":
			Craft.block(b, Craft.mat("cloth", "#7a3324"), Vector3(0.66, 0.06, 0.86), Vector3(0, 0.08, 0), Vector3.ZERO, 0.02)
			Craft.block(b, paper, Vector3(0.58, 0.12, 0.78), Vector3(0.02, 0.16, 0), Vector3.ZERO, 0.02)
			Craft.block(b, Craft.mat("cloth", "#8a3c2a"), Vector3(0.66, 0.05, 0.86), Vector3(0, 0.25, 0), Vector3(0, 0, 3), 0.02)
			Craft.block(b, brass, Vector3(0.12, 0.28, 0.14), Vector3(0.32, 0.16, 0), Vector3.ZERO, 0.02)
		"sack":
			Craft.sack(b, Vector3.ZERO, 1.35)
			_block(Vector3(0.6, 0.8, 0.6))
		"barrel", "barrel_note":
			Craft.barrel(b, Vector3.ZERO)
			_block(Vector3(0.75, 0.92, 0.75))
			if kind == "barrel_note":
				Craft.block(b, paper, Vector3(0.4, 0.02, 0.3), Vector3(0, 0.95, 0), Vector3(0, 20, 0), 0.005)
		"crate", "crate_note":
			Craft.block(b, wood, Vector3(0.86, 0.74, 0.86), Vector3(0, 0.38, 0), Vector3.ZERO, 0.03)
			for x: float in [-0.4, 0.4]:
				for z: float in [-0.4, 0.4]:
					Craft.block(b, dark, Vector3(0.14, 0.82, 0.14), Vector3(x, 0.4, z), Vector3.ZERO, 0.02)
			Craft.block(b, dark, Vector3(0.94, 0.08, 0.14), Vector3(0, 0.78, 0), Vector3(0, 45, 0), 0.02)
			_block(Vector3(0.9, 0.8, 0.9))
			if kind == "crate_note":
				Craft.block(b, paper, Vector3(0.4, 0.3, 0.03), Vector3(0, 0.45, 0.46), Vector3(0, 0, 5), 0.005)
		"bottle":
			var bottle := Craft.lathe(b, Craft.mat("", "#3f9a72"), [Vector2(0.0, 0.0), Vector2(0.17, 0.02), Vector2(0.19, 0.1), Vector2(0.19, 0.42), Vector2(0.07, 0.58), Vector2(0.07, 0.72), Vector2(0.1, 0.74), Vector2(0.0, 0.78)], Vector3(-0.3, 0.19, 0), 12)
			bottle.rotation.z = -PI * 0.5
			var cork := Craft.lathe(b, wood, [Vector2(0.0, 0.0), Vector2(0.065, 0.0), Vector2(0.055, 0.13), Vector2(0.0, 0.13)], Vector3(0.46, 0.19, 0), 8)
			cork.rotation.z = -PI * 0.5
			Craft.block(b, paper, Vector3(0.24, 0.03, 0.16), Vector3(-0.05, 0.385, 0), Vector3.ZERO, 0.005)
		"plaque":
			Craft.block(b, stone, Vector3(1.15, 0.8, 0.7), Vector3(0, 0.36, 0), Vector3(0, 0, 0), 0.08)
			Craft.block(b, Craft.mat("stone", "#c3c2ba"), Vector3(1.0, 0.1, 0.72), Vector3(0, 0.84, 0.04), Vector3(28, 0, 0), 0.03)
			for i in 3:
				Craft.block(b, brass, Vector3(0.7 - i * 0.14, 0.02, 0.05), Vector3(0, 0.95 - i * 0.085, -0.1 + i * 0.16), Vector3(28, 0, 0), 0.005)
			_block(Vector3(1.1, 0.95, 0.75))
		"sign":
			Craft.tube(b, dark, [Vector3(0, -0.3, 0), Vector3(0, 1.5, 0)], [0.09, 0.07], 7)
			Craft.block(b, wood, Vector3(1.25, 0.3, 0.09), Vector3(0.05, 1.32, 0.08), Vector3(0, 0, 3), 0.03)
			Craft.block(b, wood, Vector3(1.05, 0.28, 0.09), Vector3(-0.05, 0.98, 0.08), Vector3(0, 0, -4), 0.03)
			for i in 2:
				Craft.block(b, paper, Vector3(0.75 - i * 0.15, 0.05, 0.02), Vector3(0, 1.32 - i * 0.34, 0.135), Vector3(0, 0, 3 - i * 7), 0.004)
			_block(Vector3(0.35, 1.4, 0.35))
		"tomb", "tomb_bird", "tomb_sea":
			_tomb(kind)
		"backpack":
			Craft.ball(b, Craft.mat("cloth", "#7a5a34"), Vector3(0, 0.34, 0), 0.38, Vector3(1.0, 0.95, 0.72))
			Craft.block(b, Craft.mat("cloth", "#8f6b3f"), Vector3(0.66, 0.2, 0.52), Vector3(0, 0.6, 0.03), Vector3(12, 0, 0), 0.07)
			Craft.block(b, brass, Vector3(0.1, 0.12, 0.05), Vector3(0, 0.46, 0.3), Vector3.ZERO, 0.01)
			var roll := Craft.lathe(b, Craft.mat("cloth", "#4f7a68"), [Vector2(0.0, -0.45), Vector2(0.15, -0.45), Vector2(0.15, 0.45), Vector2(0.0, 0.45)], Vector3(0, 0.78, -0.04), 12)
			roll.rotation.z = PI * 0.5
			Craft.block(b, paper, Vector3(0.34, 0.02, 0.26), Vector3(0.5, 0.05, 0.25), Vector3(0, 25, 0), 0.005)
		"basket":
			Craft.lathe(b, Craft.mat("wood", "#c08a4a"), [Vector2(0.0, 0.0), Vector2(0.34, 0.0), Vector2(0.46, 0.5), Vector2(0.52, 0.52), Vector2(0.52, 0.6), Vector2(0.42, 0.6), Vector2(0.38, 0.4), Vector2(0.0, 0.4)], Vector3.ZERO, 14)
			Craft.tube(b, dark, Craft.arc_points(Vector3(-0.47, 0.55, 0), Vector3(0, 1.35, 0), Vector3(0.47, 0.55, 0), 10), 0.04, 5)
			Craft.ball(b, Craft.mat("cloth", "#c8473a"), Vector3(0, 0.46, 0), 0.32, Vector3(1.1, 0.5, 1.1))
		"lantern":
			Craft.block(b, stone, Vector3(0.7, 0.22, 0.7), Vector3(0, 0.1, 0), Vector3.ZERO, 0.06)
			Craft.lathe(b, stone, [Vector2(0.17, 0.2), Vector2(0.12, 0.5), Vector2(0.14, 0.82), Vector2(0.32, 0.9), Vector2(0.32, 0.98), Vector2(0.0, 0.98)], Vector3.ZERO, 10)
			for x: float in [-0.2, 0.2]:
				for z: float in [-0.2, 0.2]:
					Craft.block(b, dark, Vector3(0.06, 0.42, 0.06), Vector3(x, 1.18, z), Vector3.ZERO, 0.01)
			Craft.lathe(b, Craft.mat("stone", "#5f6a5c"), [Vector2(0.48, 1.38), Vector2(0.4, 1.46), Vector2(0.12, 1.66), Vector2(0.06, 1.8), Vector2(0.0, 1.84)], Vector3.ZERO, 6)
			Craft.lathe(_after, Craft.mat("glow", "#ffd66a", 2.8), [Vector2(0.0, 0.98), Vector2(0.13, 1.06), Vector2(0.09, 1.22), Vector2(0.0, 1.36)], Vector3.ZERO, 8)
			_block(Vector3(0.65, 1.7, 0.65))
			_lit(Vector3(0, 1.3, 0), "#ffc26a", 9.0)
		"ribbon":
			# Estaca com o laço: antes só a corda velha, depois a fita azul no vento.
			Craft.tube(b, wood, [Vector3(0, -0.3, 0), Vector3(0, 2.1, 0)], [0.1, 0.07], 7)
			Craft.tube(b, Craft.mat("cloth", "#b99f72"), Craft.circle_points(Vector3(0, 1.85, 0), 0.11, 0.0, TAU, 10), 0.035, 5)
			var blue := Craft.mat("cloth", "#3f74c8")
			for side: float in [-1.0, 1.0]:
				var rows: Array = []
				for i in 9:
					var t := i / 8.0
					var mid := Vector3(side * (0.1 + t * 1.15), 1.95 - t * t * 0.9 + sin(t * 7.0) * 0.08, 0.1 + sin(t * 5.0) * 0.16)
					rows.append([mid + Vector3(0, 0.15, 0), mid, mid - Vector3(0, 0.15, 0)])
				Craft.cloth(_after, blue, rows)
				Craft.ball(_after, blue, Vector3(side * 0.2, 1.98, 0.1), 0.17, Vector3(1.2, 0.8, 0.5))
			_block(Vector3(0.3, 2.0, 0.3))
		"bonfire":
			for i in 9:
				var a := TAU * i / 9.0
				Craft.ball(b, stone, Vector3(cos(a) * 0.85, 0.08, sin(a) * 0.85), 0.2, Vector3(1.1, 0.8, 0.9))
			for i in 6:
				var a := TAU * i / 6.0
				Craft.tube(b, wood, [Vector3(cos(a) * 0.62, 0.0, sin(a) * 0.62), Vector3(-cos(a) * 0.08, 1.25, -sin(a) * 0.08)], [0.1, 0.07], 6)
			for layer: Array in [["#ff7a1e", 0.5, 1.75, 2.0], ["#ffc64a", 0.3, 1.25, 2.8]]:
				Craft.lathe(_after, Craft.mat("glow", layer[0], layer[3]), [Vector2(0.0, 0.15), Vector2(layer[1], 0.4), Vector2(float(layer[1]) * 0.8, 0.8), Vector2(float(layer[1]) * 0.25, float(layer[2]) * 0.85), Vector2(0.0, layer[2])], Vector3(0, 0, 0.1), 8)
			_smoke()
			_block(Vector3(1.2, 1.0, 1.2))
			_lit(Vector3(0, 1.4, 0), "#ff9d42", 12.0)
		"valve":
			Craft.lathe(b, brass, [Vector2(0.0, 0.0), Vector2(0.3, 0.0), Vector2(0.3, 0.12), Vector2(0.14, 0.18), Vector2(0.14, 0.42), Vector2(0.24, 0.5), Vector2(0.18, 0.68), Vector2(0.0, 0.74)], Vector3.ZERO, 14)
			Craft.tube(b, Craft.mat("", "#c8473a"), Craft.circle_points(Vector3(0, 0.34, 0), 0.32, 0.0, TAU, 16), 0.05, 6)
			Craft.tube(b, iron, [Vector3(-0.32, 0.34, 0), Vector3(0.32, 0.34, 0)], 0.035, 5)
		"compass", "gauge":
			var dial := Craft.node(b, Vector3(0, 0.3, 0))
			dial.rotation.x = 0.7
			Craft.lathe(dial, brass, [Vector2(0.0, -0.08), Vector2(0.36, -0.08), Vector2(0.4, 0.0), Vector2(0.36, 0.09), Vector2(0.3, 0.05), Vector2(0.0, 0.05)], Vector3.ZERO, 20)
			Craft.lathe(dial, paper, [Vector2(0.0, 0.07), Vector2(0.29, 0.07), Vector2(0.29, 0.05)], Vector3.ZERO, 20)
			Craft.block(dial, Craft.mat("", "#c8473a"), Vector3(0.05, 0.03, 0.26), Vector3(0, 0.09, -0.1), Vector3(0, 25, 0), 0.005)
			if kind == "gauge":
				Craft.tube(b, iron, [Vector3(0, 0.0, -0.2), Vector3(0, 0.3, -0.12)], 0.08, 7)
			else:
				Craft.block(dial, iron, Vector3(0.05, 0.03, 0.24), Vector3(0.05, 0.09, 0.11), Vector3(0, 25, 0), 0.005)


func _tomb(kind: String) -> void:
	var b := _before
	var sea := kind == "tomb_sea"
	var soil := Craft.mat("", "#c9ac78" if sea else "#5b4a33")
	Craft.ball(b, soil, Vector3(0, 0.02, 0.75), 0.75, Vector3(0.85, 0.3, 1.35))
	if sea:
		# Cruz de tábuas do naufrágio, com o chapéu do capitão e pedras em volta.
		var plank := Craft.mat("wood", "#a87b4c")
		Craft.block(b, plank, Vector3(0.18, 1.7, 0.1), Vector3(0, 0.75, -0.25), Vector3(0, 0, 3), 0.03)
		Craft.block(b, plank, Vector3(0.95, 0.18, 0.1), Vector3(0, 1.15, -0.2), Vector3(0, 0, -4), 0.03)
		Craft.lathe(b, Craft.mat("cloth", "#26364f"), [Vector2(0.42, 1.58), Vector2(0.44, 1.62), Vector2(0.25, 1.66), Vector2(0.21, 1.86), Vector2(0.0, 1.9)], Vector3(0, 0, -0.25), 14)
	else:
		var slab := Craft.mat("stone", "#9b9c9a")
		Craft.block(b, slab, Vector3(1.05, 0.22, 0.5), Vector3(0, 0.08, -0.25), Vector3.ZERO, 0.05)
		Craft.block(b, slab, Vector3(0.85, 0.85, 0.24), Vector3(0, 0.55, -0.25), Vector3(-3, 0, 1.5), 0.05)
		var cap := Craft.lathe(b, slab, [Vector2(0.0, -0.12), Vector2(0.42, -0.12), Vector2(0.42, 0.12), Vector2(0.0, 0.12)], Vector3(0, 0.97, -0.27), 18)
		cap.rotation.x = PI * 0.5
		for i in 3:
			Craft.block(b, Craft.mat("stone", "#6c6e6c"), Vector3(0.5 - i * 0.1, 0.04, 0.03), Vector3(0, 0.88 - i * 0.16, -0.12), Vector3.ZERO, 0.005)
		for i in 5:
			Craft.ball(b, Craft.mat("", "#6f8f3a"), Vector3(-0.5 + i * 0.25, 0.12, 0.02), 0.13, Vector3(1.3, 0.6, 1))
	if kind == "tomb_bird":
		var gold := Craft.mat("", "#e2ab35")
		Craft.ball(b, gold, Vector3(0, 1.56, -0.25), 0.17, Vector3(0.85, 0.95, 1.35))
		Craft.ball(b, gold, Vector3(0, 1.77, -0.08), 0.12)
		Craft.block(b, Craft.mat("", "#bd8424"), Vector3(0.13, 0.04, 0.34), Vector3(0, 1.54, -0.56), Vector3(-18, 0, 0), 0.01)
	if sea:
		for i in 5:
			Craft.ball(_after, Craft.mat("stone", "#c9c6bb"), Vector3(-0.1 + (i % 2) * 0.12, 0.3 + i * 0.13, 0.7), 0.24 - i * 0.035, Vector3(1.2, 0.55, 1))
	elif kind == "tomb_bird":
		for i in 5:
			var a := TAU * i / 5.0
			Craft.tube(_after, Craft.mat("", "#5f8330"), [Vector3(0, 0.25, 0.7), Vector3(cos(a) * 0.2, 0.55, 0.7 + sin(a) * 0.2)], 0.02, 4)
			Craft.ball(_after, Craft.mat("", ["#f4f1e6", "#6fa8ec"][i % 2]), Vector3(cos(a) * 0.2, 0.58, 0.7 + sin(a) * 0.2), 0.1, Vector3(1, 0.6, 1))
	_solid = Craft.node(self)
	Craft.solid(_solid, Vector3(0, 0.6, -0.25), Vector3(1.0, 1.2, 0.45))


func _smoke() -> void:
	var smoke := CPUParticles3D.new()
	smoke.amount = 18
	smoke.lifetime = 4.5
	smoke.position.y = 1.6
	smoke.direction = Vector3(0.15, 1, 0)
	smoke.spread = 8.0
	smoke.gravity = Vector3.ZERO
	smoke.initial_velocity_min = 1.3
	smoke.initial_velocity_max = 2.0
	smoke.scale_amount_min = 0.5
	smoke.scale_amount_max = 1.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.4))
	grow.add_point(Vector2(1, 1.0))
	smoke.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(0.78, 0.76, 0.72, 0.5))
	fade.set_color(1, Color(0.85, 0.86, 0.86, 0.0))
	smoke.color_ramp = fade
	var puff := SphereMesh.new()
	puff.radius = 0.8
	puff.height = 1.6
	puff.radial_segments = 10
	puff.rings = 6
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.material = m
	smoke.mesh = puff
	smoke.set_meta("live", true)
	_after.add_child(smoke)

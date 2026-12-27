extends SceneTree
## Verifica os novos pontos da Costa das Marés (Enseada do Naufrágio, Acampamento das Marés,
## Mirante dos Rochedos) e os micro-cenários extras do bioma da Terra: trilhas caminháveis,
## píer sobre o mar, subida do mirante, baús alcançáveis, marcos no mapa e lugares gerados.
## godot --headless --path . --script res://tests/coast_expansion_smoke.gd

const Data = preload("res://scripts/game/game_data.gd")
const WildPlaces = preload("res://scripts/world/wild_places.gd")

const WALKS := {
	"moinho -> enseada do naufrágio": [Vector2(-168, 210), Vector2(-160, 232), Vector2(-152, 256), Vector2(-154, 282), Vector2(-158, 304), Vector2(-166, 309)],
	"enseada -> acampamento das marés": [Vector2(-154, 304), Vector2(-136, 303), Vector2(-118, 303), Vector2(-104, 304)],
	"acampamento -> ponta do píer": [Vector2(-104, 310), Vector2(-104, 314), Vector2(-104, 320), Vector2(-104, 325.2)],
	"porto -> mirante dos rochedos (subida ao topo)": [Vector2(50, 311.5), Vector2(64, 312.5), Vector2(82, 312), Vector2(96, 309), Vector2(102.5, 307.5), Vector2(102.5, 314.5), Vector2(106.0, 320.0)],
	"colinas -> mirante dos rochedos": [Vector2(112, 216), Vector2(119, 224), Vector2(118, 248), Vector2(112, 276), Vector2(106, 296), Vector2(102.5, 307.5)],
	"estrada -> mina desabada (até o baú)": [Vector2(39, -24), Vector2(39.5, -31), Vector2(36.0, -37.5), Vector2(33.5, -40.5)],
	"serra cinza -> vila dos mineiros -> passagem gélida": [Vector2(28, -64), Vector2(31, -80), Vector2(33, -94), Vector2(34, -108), Vector2(36.5, -118), Vector2(31, -130), Vector2(29, -152)],
}
const CHESTS := ["ShipwreckCoveCache", "TideCampCache", "SeaStackCache", "CollapsedMineCache", "ShatteredRidgeCache"]
const LANDMARKS := [
	"Enseada do Naufrágio / Shipwreck Cove",
	"Acampamento das Marés / Tide Camp",
	"Mirante dos Rochedos / Sea-Stack Overlook",
	"Mina Desabada / Collapsed Mine",
	"Vila dos Mineiros (Ruínas) / Miners' Ruins",
]

var _failed := 0


func _check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	_failed += 0 if ok else 1


func _initialize() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("coast-exp-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Teste"
	hud.port_input.text = str(47600 + OS.get_process_id() % 300)
	hud.start_host()
	for i in 10:
		await physics_frame
	var player := current_scene.get_node("Players/1") as CharacterBody3D

	var walkers: Array = []
	for title: String in WALKS:
		var body := CharacterBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = (player.find_children("*", "CollisionShape3D", true, false)[0] as CollisionShape3D).shape
		shape.transform = (player.find_children("*", "CollisionShape3D", true, false)[0] as CollisionShape3D).transform
		body.add_child(shape)
		body.collision_layer = 0
		body.collision_mask = player.collision_mask
		body.floor_max_angle = player.floor_max_angle
		body.floor_snap_length = player.floor_snap_length
		current_scene.add_child(body)
		var from: Vector2 = WALKS[title][0]
		body.global_position = WorldTerrain.snap(Vector3(from.x, 0, from.y), 0.3)
		walkers.append({"title": title, "body": body, "leg": 1, "low": INF, "high": -INF, "stuck": 0.0})

	for tick in 60 * 50:
		await physics_frame
		var busy := false
		for w: Dictionary in walkers:
			var path: Array = WALKS[w.title]
			if w.leg >= path.size() or w.stuck > 3.0:
				continue
			busy = true
			var body: CharacterBody3D = w.body
			var goal: Vector2 = path[w.leg]
			var flat := goal - Vector2(body.global_position.x, body.global_position.z)
			if flat.length() < 0.55:
				w.leg += 1
				w.stuck = 0.0
				continue
			var before := body.global_position
			var push := flat.normalized() * 5.0
			body.velocity = Vector3(push.x, 0.0 if body.is_on_floor() else body.velocity.y - 0.4, push.y)
			body.move_and_slide()
			w.low = minf(w.low, body.global_position.y)
			w.high = maxf(w.high, body.global_position.y)
			w.stuck = float(w.stuck) + 1.0 / 60.0 if before.distance_to(body.global_position) < 0.02 else 0.0
		if not busy:
			break

	for w: Dictionary in walkers:
		var at: Vector3 = w.body.global_position
		_check(w.leg >= WALKS[w.title].size(), "%s (trecho %d/%d, parou em %.1f %.1f %.1f)" % [w.title, w.leg, WALKS[w.title].size(), at.x, at.y, at.z])
	# Confere altura do píer do Acampamento das Marés e do topo do Mirante dos Rochedos.
	_check(walkers[2].low > 0.4, "píer da praia mantém o herói seco (y min %.2f)" % walkers[2].low)
	_check(walkers[3].high > 2.3, "escadaria alcança o topo do Mirante dos Rochedos (y max %.2f)" % walkers[3].high)

	for title: String in CHESTS:
		var chest := current_scene.find_child(title, true, false) as Node3D
		_check(chest != null, title + " existe")
		if chest == null:
			continue
		var stand := chest.global_position + chest.global_basis.z * 1.3
		player.global_position = stand + Vector3(0, 0.25, 0)
		player.velocity = Vector3.ZERO
		for i in 25:
			await physics_frame
		var info: Dictionary = chest.call("interaction_info", player)
		_check(not info.is_empty() and bool(info.get("ok", false)), "%s ao alcance (y herói %.2f, baú %.2f)" % [title, player.global_position.y, chest.global_position.y])

	for title: String in LANDMARKS:
		_check(Data.MAP_LANDMARKS.has(title) and title in Data.FAR_LANDMARKS, title + " registrado no mapa")

	var wilds := current_scene.find_child("Wilds", true, false)
	var all_places: Array = wilds.get("places")
	var extra_count := all_places.size() - WildPlaces.PLACES.size()
	_check(extra_count >= 16, "micro-cenários extras no bioma da Terra (%d/%d colocados)" % [extra_count, WildPlaces.EXTRA_PLACES.size()])
	for entry: Array in all_places.slice(WildPlaces.PLACES.size()):
		print("   extra: ", entry[0], " em ", entry[1])

	# Confere a fauna costeira (gaivotas, siris, peixes e golfinhos).
	var coastal_life := current_scene.find_child("CoastalLife", true, false) as Node3D
	_check(coastal_life != null, "CoastalLife existe na costa")
	if coastal_life != null:
		var gulls := 0
		for colony: Object in current_scene.find_child("BirdLife", true, false).get("colonies"):
			gulls += (colony.get("birds") as Array).size() if colony.get("kind") == "gull" else 0
		_check(gulls >= 16, "gaivotas na costa (%d)" % gulls)
		_check((coastal_life.get("_crabs") as Array).size() >= 20, "siris na praia (%d)" % (coastal_life.get("_crabs") as Array).size())
		_check((coastal_life.get("_reef_schools") as Array).size() >= 5 and (coastal_life.get("_jump_fish") as Array).size() >= 6, "peixes costeiros e saltadores")
		_check((coastal_life.get("_dolphins") as Array).size() >= 6, "golfinhos no mar (%d)" % (coastal_life.get("_dolphins") as Array).size())
		# Simula 15 frames perto da costa para garantir atualização sem erros.
		player.global_position = Vector3(-104.0, 1.0, 310.0)
		var cam := current_scene.get_viewport().get_camera_3d()
		if cam != null:
			cam.global_position = Vector3(-92.0, 14.0, 326.0)
			cam.look_at(Vector3(-104.0, 0.5, 314.0))
		for i in 15:
			await process_frame
		_check(coastal_life.visible, "CoastalLife ativa quando câmera olha a praia")

	# Confere os 8 novos pontos de lore (costa e bioma da Terra).
	var new_lore := [
		"coast_wreck_log", "coast_wreck_sign", "coast_camp_bottle",
		"coast_overlook_plaque", "coast_overlook_crate",
		"earth_tower_plaque", "earth_courtyard_plaque", "earth_waystation_sign",
		"quarry_collapse_log", "quarry_warning_sign",
		"ridge_miners_ledger", "ridge_crater_plaque",
	]
	for lid: String in new_lore:
		var node := current_scene.find_child("Lore_" + lid, true, false) as Node3D
		_check(node != null, "Lore_" + lid + " existe")
		if node == null:
			continue
		var reachable := false
		for k in 8:
			var a := TAU * float(k) / 8.0
			var stand := node.global_position + Vector3(cos(a) * 1.4, 0.0, sin(a) * 1.4)
			stand.y = WorldTerrain.height_at(stand.x, stand.z) + 0.1
			player.global_position = stand
			player.velocity = Vector3.ZERO
			var info: Dictionary = node.call("interaction_info", player)
			if not info.is_empty() and bool(info.get("ok", false)):
				reachable = true
				break
		_check(reachable, "Lore_" + lid + " legível ao alcance")

	print("RESULT failed=", _failed)
	quit(1 if _failed else 0)

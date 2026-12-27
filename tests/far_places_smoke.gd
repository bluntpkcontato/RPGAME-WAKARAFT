extends SceneTree
## Lugares novos: um corpo do tamanho do herói anda da trilha até cada baú, as pontes
## seguram, os baús abrem uma vez só e o mapa conhece os seis nomes.
## godot --headless --path . --script res://tests/far_places_smoke.gd

const Data = preload("res://scripts/game/game_data.gd")
const FarPlaces = preload("res://scripts/world/far_places.gd")
const WALKS := {
	"bosque: trilha, ponte longa, lajes, ponte do altar": [Vector2(-151, -148), Vector2(-151.6, -160), Vector2(-151, -168.8), Vector2(-156, -169.8), Vector2(-165, -171), Vector2(-174, -172.2), Vector2(-179.5, -173), Vector2(-181.4, -184), Vector2(-180.6, -194.6), Vector2(-173, -196), Vector2(-167.5, -196.8), Vector2(-165.6, -195.8)],
	"torre: trilha, dois lances, salão": [Vector2(114, -149), Vector2(112, -162), Vector2(112, -171.5), Vector2(112, -179), Vector2(112, -187.6)],
	"abadia: trilha, escadaria, relicário": [Vector2(-160, 95), Vector2(-168, 104), Vector2(-178, 113), Vector2(-184, 118.8), Vector2(-189, 120), Vector2(-189, 111), Vector2(-189, 102)],
	"moinho: trilha, praça, cais": [Vector2(-150, 209), Vector2(-172, 207), Vector2(-180.6, 206.6), Vector2(-176.2, 211.4), Vector2(-176, 222)],
	"moinho: porta do moinho": [Vector2(-181.4, 207), Vector2(-183.0, 201.0), Vector2(-188, 199.8), Vector2(-193.4, 198), Vector2(-197.6, 194.2)],
	"moinho até a abadia": [Vector2(-165.6, 204), Vector2(-165, 186), Vector2(-173, 164), Vector2(-184, 144), Vector2(-190, 123)],
	"colinas: trilha, guincho, mirante": [Vector2(83, 180), Vector2(92, 187), Vector2(108, 194), Vector2(116.4, 205), Vector2(112, 216), Vector2(107, 224.6), Vector2(103.4, 229), Vector2(103.6, 231.6)],
	"ilha: praia, trilha, baú": [Vector2(63, 394), Vector2(74, 398), Vector2(77, 394), Vector2(79, 386), Vector2(84.2, 386.4)],
	"ilha: degraus do tablado, ida e volta": [Vector2(76, 402), Vector2(75, 408), Vector2(74.4, 415.4), Vector2(74.6, 408), Vector2(76, 402)],
	"colinas: subir no tablado": [Vector2(117.5, 217), Vector2(117.5, 212.6), Vector2(116.4, 211)],
}
const CHESTS := ["MistwoodCache", "CrystalTowerCache", "RibbonAbbeyCache", "TeapotHillsCache", "CastawayCache"]
var _failed := 0


func _check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	_failed += 0 if ok else 1


func _initialize() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("lugares-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Teste"
	hud.port_input.text = str(47100 + OS.get_process_id() % 300)
	hud.start_host()
	for i in 10:
		await physics_frame
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	# Todas as caminhadas ao mesmo tempo, cada uma com o seu corpo.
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
		walkers.append({"title": title, "body": body, "leg": 1, "low": INF, "stuck": 0.0})
	for tick in 60 * 45:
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
			if flat.length() < 0.5:
				w.leg += 1
				w.stuck = 0.0
				continue
			var before := body.global_position
			var push := flat.normalized() * 5.0
			body.velocity = Vector3(push.x, 0.0 if body.is_on_floor() else body.velocity.y - 0.4, push.y)
			body.move_and_slide()
			w.low = minf(w.low, body.global_position.y)
			w.stuck = float(w.stuck) + 1.0 / 60.0 if before.distance_to(body.global_position) < 0.02 else 0.0
		if not busy:
			break
	for w: Dictionary in walkers:
		var at: Vector3 = w.body.global_position
		_check(w.leg >= WALKS[w.title].size(), "%s (trecho %d/%d, parou em %.1f %.1f %.1f)" % [w.title, w.leg, WALKS[w.title].size(), at.x, at.y, at.z])
	_check(walkers[0].low > 3.3, "ninguém cai da ponte (mais baixo %.2f)" % walkers[0].low)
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
		_check(not info.is_empty() and bool(info.get("ok", false)), "%s ao alcance (y herói %.2f, baú %.2f) %s" % [title, player.global_position.y, chest.global_position.y, info.get("text", "")])
	for title: String in Data.FAR_LANDMARKS:
		_check(Data.MAP_LANDMARKS.has(title), title + " no mapa")
	for e: Dictionary in Data.WILD_ENCOUNTERS:
		if e.get("far", false):
			var p: Vector3 = e.pos
			_check(WorldTerrain.slope_deg(p.x, p.z) < 30.0 and is_nan(FarPlaces.water_at(p)), "%s em chão firme %s" % [e.kind, p])
	print("RESULT failed=", _failed)
	quit(1 if _failed else 0)

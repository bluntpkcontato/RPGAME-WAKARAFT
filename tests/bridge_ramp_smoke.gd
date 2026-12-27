extends SceneTree
## Anda de verdade: cruza as cinco pontes do rio (no meio e rente ao pilar) e sobe a rampa do mirante.

const Data = preload("res://scripts/game/game_data.gd")
var bad := 0


func _walk(hero: CharacterBody3D, from: Vector3, to: Vector3, label: String, end_y: float) -> void:
	hero.global_position = from
	hero.velocity = Vector3.ZERO
	var low := from.y
	for i in 260:
		await physics_frame
		var way := (to - hero.global_position) * Vector3(1, 0, 1)
		if way.length() < 0.25:
			break
		way = way.normalized() * 5.0
		hero.velocity = Vector3(way.x, 0.0 if hero.is_on_floor() else hero.velocity.y - 0.42, way.z)
		hero.move_and_slide()
		low = minf(low, hero.global_position.y)
	var gap := ((to - hero.global_position) * Vector3(1, 0, 1)).length()
	var ok := gap < 0.3 and absf(hero.global_position.y - end_y) < 0.25 and low > -0.15
	bad += int(not ok)
	print("  OK  " if ok else "  FAIL  ", label, " chegou a ", hero.global_position.snapped(Vector3.ONE * 0.01), " ponto mais baixo ", snappedf(low, 0.01))


func _initialize() -> void:
	create_timer(100).timeout.connect(func(): quit(2))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Teste"
	hud.port_input.text = str(47500 + OS.get_process_id() % 300)
	hud.start_host()
	for i in 10:
		await process_frame
	var hero := current_scene.get_node("Players/1") as CharacterBody3D
	hero.set_physics_process(false)
	for z: float in [-76.0, 4.0, 32.0, 96.0, 200.0]:
		await _walk(hero, Vector3(-38.4, 0.3, z), Vector3(-51.4, 0, z), "Ponte z=%d" % int(z), WorldTerrain.height_at(-51.2, z))
		await _walk(hero, Vector3(-51.4, 0.3, z + 0.9), Vector3(-38.4, 0, z + 0.9), "Ponte z=%d pela beirada" % int(z), WorldTerrain.height_at(-38.6, z + 0.9))
	var at := WorldTerrain.snap(Data.BUILDER_LOOKOUT)
	await _walk(hero, at + Vector3(0, 0.3, 9.2), at + Vector3(0, 0, 1.6), "Rampa do mirante", at.y + Data.RAMP_HEIGHT)
	await _walk(hero, at + Vector3(-0.8, 0.3, 9.2), at + Vector3(-0.8, 0, 1.6), "Rampa rente ao corrimao", at.y + Data.RAMP_HEIGHT)
	print("BRIDGE_RAMP ", "PASS" if bad == 0 else "FAIL")
	root.get_node("NetworkManager").call("leave_game")
	quit(int(bad > 0))

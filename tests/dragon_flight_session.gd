extends SceneTree
## Passeio do dragão no mundo real: decola, passa por cima do herói, dá a volta e pousa em casa;
## depois, com alguém no covil, interrompe o voo e desce para a luta.
##   godot --path . --script res://tests/dragon_flight_session.gd -- <pasta>     (com janela)

var _failed := 0
var _cam: Camera3D
var _sheet: Image
var _shots := 0
const CELL := Vector2i(400, 260)
const COLS := 6
const ROWS := 6


func _check(ok: bool, text: String) -> void:
	print("PASS: " if ok else "FAIL: ", text)
	_failed += int(not ok)


func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	root.size = Vector2i(1200, 780)
	create_timer(100.0).timeout.connect(func() -> void:
		print("FAIL: tempo esgotado")
		quit(2))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	root.get_node("NetworkManager").call("host_game", 47950 + randi() % 40, "Voo", {"class": "guardian"})
	await create_timer(1.0).timeout
	var player: Node3D = get_nodes_in_group("players")[0]
	player.set("invulnerable", true)
	var lair := WorldTerrain.snap(Vector3(-14, 0, 234))
	player.global_position = WorldTerrain.snap(lair + Vector3(4, 0, -52))
	var mob: Node3D
	for i in 80:
		await create_timer(0.1).timeout
		for enemy: Node in get_nodes_in_group("enemies"):
			if enemy.get("kind") == "red_dragon":
				mob = enemy
		if mob != null:
			break
	_check(mob != null, "o dragão está no covil")
	if mob == null:
		quit(1)
		return
	_sheet = Image.create(CELL.x * COLS, CELL.y * ROWS, false, Image.FORMAT_RGB8)
	_cam = Camera3D.new()
	_cam.fov = 34.0
	current_scene.add_child(_cam)
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	await create_timer(1.0).timeout
	mob.set("_fly_rest", 0.0)
	var seen := {}
	var top := 0.0
	var near := INF
	var t := 0.0
	var next := 0.0
	while t < 50.0:
		await process_frame
		t += root.get_process_delta_time()
		var state := str(mob.get("state"))
		seen[state] = float(seen.get(state, 0.0)) + root.get_process_delta_time()
		top = maxf(top, mob.global_position.y - WorldTerrain.height_at(mob.global_position.x, mob.global_position.z))
		near = minf(near, Vector2(mob.global_position.x - player.global_position.x, mob.global_position.z - player.global_position.z).length())
		_look(mob, 1 if state == "fly" and int(t / 1.4) % 3 == 2 else 0, player)
		if t >= next:
			next = t + (0.25 if state in ["takeoff", "land"] else 1.4)
			await _shot()
		if seen.has("land") and state == "chase":
			break
	print("estados ", seen, " altura %.1f  perto do herói %.1f" % [top, near])
	_check(seen.has("takeoff") and seen.has("fly") and seen.has("land"), "decola, voa e pousa")
	_check(top > 6.0, "voa alto (%.1f m)" % top)
	_check(near < 16.0, "passa por cima do herói (%.1f m)" % near)
	_check(mob.global_position.distance_to(lair) < 4.0, "pousa no ninho (%.1f m)" % mob.global_position.distance_to(lair))
	_check(float(mob.get("_fly_rest")) > 30.0, "descansa antes do próximo voo")
	# Segundo voo: o herói entra no covil.
	mob.set("_fly_rest", 0.0)
	await create_timer(3.5).timeout
	_check(str(mob.get("state")) == "fly", "decola de novo")
	player.global_position = WorldTerrain.snap(lair + Vector3(7, 0, -5))
	t = 0.0
	while t < 20.0 and str(mob.get("state")) in ["fly", "land"]:
		await process_frame
		t += root.get_process_delta_time()
		_look(mob, 0, player)
		if t >= 3.0 and _shots < COLS * ROWS and int(t * 4) != int((t - root.get_process_delta_time()) * 4) and str(mob.get("state")) == "land":
			await _shot()
	print("desceu em %.1f s" % t)
	_check(str(mob.get("state")) not in ["fly", "land"], "com alguém no covil ele pousa para a luta")
	await create_timer(2.5).timeout
	_check(mob.get("_target_player") == player, "e ataca o herói")
	_check(mob.global_position.y - WorldTerrain.height_at(mob.global_position.x, mob.global_position.z) < 6.0, "volta ao chão")
	_sheet.save_png(out.path_join("voo_dragao.png"))
	quit(1 if _failed else 0)


func _look(mob: Node3D, view: int, player: Node3D) -> void:
	var focus := mob.global_position + Vector3.UP * 2.0
	if view == 1:   # como quem joga: câmera alta atrás do herói
		_cam.global_position = player.global_position + Vector3(0, 19, 17)
		_cam.look_at(player.global_position + Vector3.UP * 2.0)
	else:
		_cam.global_position = focus + (-mob.global_basis.z * 0.55 + mob.global_basis.x * 0.9 + Vector3.UP * 0.30).normalized() * 21.0
		_cam.global_position.y = maxf(_cam.global_position.y, WorldTerrain.height_at(_cam.global_position.x, _cam.global_position.z) + 1.0)
		_cam.look_at(focus)
	_cam.make_current()


func _shot() -> void:
	if _shots >= COLS * ROWS:
		return
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
	_sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i(CELL.x * (_shots % COLS), CELL.y * (_shots / COLS)))
	_shots += 1

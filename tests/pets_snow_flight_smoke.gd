extends SceneTree
## Aeralon nas Terras Nevadas: decola, cruza o mapa, para na borda e pousa sem dar tranco.
##   godot --headless --path . --script res://tests/pets_snow_flight_smoke.gd

const Snow = preload("res://scripts/world/snow_map.gd")
var failures := 0
var hero: PlayerController


func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1


func frames(count: int) -> void:
	for i in count:
		for enemy: Node in get_nodes_in_group("enemies"):
			enemy.free()
		await physics_frame


func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)
	await frames(2)


func above() -> float:
	return hero.global_position.y - WorldTerrain.height_at(hero.global_position.x, hero.global_position.z)


## Voa numa direção; devolve o maior salto num quadro, o caminho andado e os quadros parado.
func cruise(keys: Array, count: int) -> Dictionary:
	var out := {"jump": 0.0, "path": 0.0, "stuck": 0, "low": 99.0}
	for i in count:
		for key: String in keys:
			Input.action_press(key)
		var before := hero.global_position
		await frames(1)
		var went := hero.global_position.distance_to(before)
		out["jump"] = maxf(out["jump"], went)
		out["path"] += went
		out["low"] = minf(out["low"], above())
		if went < 0.02:
			out["stuck"] += 1
	for key: String in keys:
		Input.action_release(key)
	return out


func _initialize() -> void:
	run.call_deferred()
	create_timer(240.0).timeout.connect(func() -> void:
		print("PETS SNOW FLIGHT FAIL: tempo esgotado")
		quit(1))


func run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.port_input.text = str(47600 + OS.get_process_id() % 300)
	hud.start_host()
	await frames(20)
	var focus := root.gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	hero = get_first_node_in_group("players") as PlayerController
	var pets: Node = director.get("pets")
	pets.grant(1, "aeralon")
	pets.request_active("aeralon")
	hero.global_position = Snow.arrival()
	await frames(20)
	await tap("mount")
	check(hero.mount == "aeralon", "monta na neve")
	var start := hero.global_position
	await tap("jump")
	await frames(70)
	check(hero.flying and hero.global_position.distance_to(start) < 6.0, "decola e fica no lugar (saiu %.1f m)" % hero.global_position.distance_to(start))
	check(above() > 2.4 and above() < 4.2, "altura de voo (%.2f m)" % above())

	var sides := [["move_left"], ["move_right"], ["move_forward"], ["move_back"],
		["move_left", "move_forward"], ["move_right", "move_forward"], ["move_left", "move_back"], ["move_right", "move_back"]]
	for keys: Array in sides:
		hero.global_position = Snow.world(Vector2(30, -20)) + Vector3.UP * 7.0
		hero.velocity = Vector3.ZERO
		await frames(20)
		var r := await cruise(keys, 420)
		var p := hero.global_position
		check(hero.flying and Snow.holds(p.z) and Snow.in_play(Vector2(p.x, p.z)) and r["jump"] < 0.8,
			"%s: andou %.0f m, maior salto %.2f, parado %d, mais baixo %.1f, fim (%.0f, %.0f)" % ["+".join(keys), r["path"], r["jump"], r["stuck"], r["low"], p.x, p.z + 860.0])

	# borda: chega perto de cada lado e insiste contra ela
	for side: Array in [["oeste", Vector2(-122, 20), ["move_left", "move_back"]], ["leste", Vector2(122, -30), ["move_right", "move_forward"]],
			["norte", Vector2(20, -143), ["move_left", "move_forward"]], ["norte", Vector2(-20, -143), ["move_right", "move_forward"]],
			["sul", Vector2(50, 143), ["move_right", "move_back"]], ["sul", Vector2(-20, 143), ["move_left", "move_back"]],
			["oeste", Vector2(-122, -40), ["move_left"]], ["norte", Vector2(0, -143), ["move_forward"]],
			["leste", Vector2(122, 60), ["move_right"]], ["sul", Vector2(20, 143), ["move_back"]]]:
		hero.global_position = Snow.world(side[1]) + Vector3.UP * 6.0
		hero.velocity = Vector3.ZERO
		await frames(20)
		var r := await cruise(side[2], 200)
		var p := Vector2(hero.global_position.x, hero.global_position.z)
		check(hero.flying and Snow.in_play(p) and r["jump"] < 0.8, "borda %s %s: fim (%.1f, %.1f), maior salto %.2f, altura %.1f" % [side[0], "+".join(side[2]), p.x, p.y + 860.0, r["jump"], above()])

	for spot: Array in [["lago", Snow.LAKE], ["enseada", Snow.BAY], ["vila", Snow.VILLAGE], ["picos", Snow.CRYSTALS + Vector2(10, 12)]]:
		hero.global_position = Snow.world(spot[1]) + Vector3.UP * 5.0
		hero.velocity = Vector3.ZERO
		await frames(180)
		var seen := hero.global_position
		await frames(60)
		check(hero.flying and Snow.holds(seen.z) and hero.global_position.distance_to(seen) < 0.15, "%s: paira firme (%.2f m)" % [spot[0], hero.global_position.distance_to(seen)])

	hero.global_position = Snow.world(Vector2(-60, 34)) + Vector3.UP * 5.0
	hero.velocity = Vector3.ZERO
	await frames(10)
	for i in 160:
		Input.action_press("walk")
		await frames(1)
	Input.action_release("walk")
	await frames(3)
	check(not hero.flying and hero.mount == "aeralon" and hero.is_on_floor(), "Ctrl pousa na neve")
	await tap("jump")
	await frames(40)
	await tap("mount")
	await frames(160)
	check(hero.mount.is_empty() and hero.is_on_floor() and Snow.holds(hero.global_position.z), "G pousa e desmonta na neve")
	root.get_node("NetworkManager").call("leave_game")
	print("PETS SNOW FLIGHT ", "PASS" if failures == 0 else "FAIL %d" % failures)
	quit(0 if failures == 0 else 1)

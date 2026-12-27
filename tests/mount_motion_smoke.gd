extends SceneTree
## Testa as melhorias de movimentação das montarias: perfis por criatura, inclinação no relevo,
## banking nas curvas, mola de salto/pouso, curva suave de galope, voo do Aeralon e reset ao descer.
##   godot --headless --path . --script res://tests/mount_motion_smoke.gd

const Pets = preload("res://scripts/game/pets.gd")
var failures := 0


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


func hold(actions: Array, count: int) -> void:
	for i in count:
		for a: String in actions:
			Input.action_press(a)
		await frames(1)
	for a: String in actions:
		Input.action_release(a)


func _initialize() -> void:
	run.call_deferred()
	create_timer(180.0).timeout.connect(func() -> void:
		print("MOUNT MOTION SMOKE FAIL: tempo esgotado")
		quit(1))


func run() -> void:
	# 1. Perfis de personalidade e curva suave do galope
	check(float(Pets.motion("lumira")["steer"]) > float(Pets.motion("terragorn")["steer"]),
		"Lumira tem steering mais ágil que Terragorn")
	check(float(Pets.motion("aeralon")["bank"]) > float(Pets.motion("terragorn")["bank"]),
		"Aeralon inclina mais nas curvas que Terragorn")
	var g_start := Pets.gallop_multiplier(Pets.GALLOP_TIME - 0.02)
	var g_mid := Pets.gallop_multiplier(Pets.GALLOP_TIME * 0.5)
	var g_end := Pets.gallop_multiplier(0.15)
	check(g_start > g_mid and absf(g_mid - Pets.GALLOP_BOOST) < 0.01 and g_end > 1.0 and g_end < g_mid,
		"Curva do galope: pico %.2f -> cruzeiro %.2f -> saída %.2f" % [g_start, g_mid, g_end])

	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.port_input.text = str(48900 + OS.get_process_id() % 300)
	hud.start_host()
	await frames(20)
	var focus := root.gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	var hero := get_first_node_in_group("players") as PlayerController
	var pets: Node = director.get("pets")
	pets._look = 1.0e9
	pets._sync_wild.rpc({})
	for id: String in ["lumira", "terragorn", "aeralon"]:
		pets.grant(1, id)
	var comp: Node = hero.get_node("Companion")

	# 2. Banking em curva + arrancada de galope na Lumira
	pets.request_active("lumira")
	hero.global_position = WorldTerrain.snap(Vector3(0, 0, 20)) + Vector3.UP * 0.1
	await frames(15)
	await tap("mount")
	check(hero.mount == "lumira" and comp.steed != null, "Montou Lumira")
	await hold(["move_right"], 35)
	await tap("dodge")
	var max_bank := 0.0
	for i in 30:
		Input.action_press("move_forward")
		await frames(1)
		max_bank = maxf(max_bank, absf((comp.steed as Node3D).rotation.z))
	Input.action_release("move_forward")
	check(max_bank > deg_to_rad(2.5), "Lumira deita na curva (max bank %.1f°)" % rad_to_deg(max_bank))
	check(hero.mount_gallop > 0.2, "mount_gallop ativo no galope (%.2f)" % hero.mount_gallop)
	await frames(30)

	# 3. Salto e pouso montado acionando mola _dip
	await tap("jump")
	var saw_air_pitch := false
	var saw_land_dip := false
	for i in 90:
		await frames(1)
		if hero.airborne and absf((comp.steed as Node3D).rotation.x) > deg_to_rad(3.0):
			saw_air_pitch = true
		if not hero.airborne and float(comp.get("_dip")) > 0.02:
			saw_land_dip = true
	check(saw_air_pitch, "Montaria acompanha arco vertical no salto")
	check(saw_land_dip, "Pouso montado aciona mola de impacto (_dip)")

	# 4. Inclinação real no relevo (encosta)
	var slope_pos := Vector3(132, 0, -112)      # encosta da Vigia
	hero.global_position = WorldTerrain.snap(slope_pos) + Vector3.UP * 0.1
	hero.velocity = Vector3.ZERO
	await frames(30)
	var terrain_tilt := Vector2((comp.steed as Node3D).rotation.x, (comp.steed as Node3D).rotation.z).length()
	check(terrain_tilt > deg_to_rad(1.0) or WorldTerrain.slope_deg(slope_pos.x, slope_pos.z) < 2.0,
		"Montaria acompanha relevo na encosta (tilt %.1f°, relevo %.1f°)" % [rad_to_deg(terrain_tilt), WorldTerrain.slope_deg(slope_pos.x, slope_pos.z)])

	# 5. Aeralon: decolagem, subida/descida com pitch e banking no voo
	await tap("mount")
	check(hero.mount.is_empty() and hero.avatar.rotation.length() < 0.001 and hero.avatar.position.length() < 0.001,
		"Desmontar zera posição e rotação do avatar")
	pets.request_active("aeralon")
	hero.global_position = WorldTerrain.snap(Vector3(0, 0, 20)) + Vector3.UP * 0.1
	await frames(15)
	await tap("mount")
	await tap("jump")
	var climb_pitch := -99.0
	for i in 25:
		Input.action_press("jump")
		Input.action_press("move_right")
		await frames(1)
		climb_pitch = maxf(climb_pitch, (comp.steed as Node3D).rotation.x)
	Input.action_release("jump")
	Input.action_release("move_right")
	var air_bank := 0.0
	for i in 30:
		Input.action_press("move_forward")
		await frames(1)
		air_bank = maxf(air_bank, absf((comp.steed as Node3D).rotation.z))
	Input.action_release("move_forward")
	check(hero.flying and climb_pitch > deg_to_rad(4.0), "Aeralon ergue o nariz ao subir (%.1f°)" % rad_to_deg(climb_pitch))
	check(air_bank > deg_to_rad(4.0), "Aeralon faz banking expressivo na curva aérea (%.1f°)" % rad_to_deg(air_bank))

	root.get_node("NetworkManager").call("leave_game")
	print("MOUNT MOTION SMOKE ", "PASS" if failures == 0 else "FAIL %d" % failures)
	quit(0 if failures == 0 else 1)

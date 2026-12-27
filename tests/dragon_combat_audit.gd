extends SceneTree
## A luta com a IA de verdade, sem empurrão do teste: um herói que anda em volta do dragão por um minuto.
## Confere golpes variados, corpo de frente para o golpe, pausas que mudam, nada de teletransporte, e que cada golpe acerta.
##   godot --headless --path . --script res://tests/dragon_combat_audit.gd      ("-- <pasta>" com janela tira fotos)

const GameData = preload("res://scripts/game/game_data.gd")
var fails := 0
var out := ""


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	print("  ok  " if ok else "FAIL  ", label)
	fails += int(not ok)


func shot(label: String) -> void:
	if not out.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out + "/" + label + ".png")


func _run() -> void:
	create_timer(170).timeout.connect(func() -> void: print("TEMPO ESGOTADO"); quit(2))
	if not OS.get_cmdline_user_args().is_empty():
		out = OS.get_cmdline_user_args()[0]
		root.size = Vector2i(1280, 720)
	seed(7)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	await process_frame
	root.get_node("NetworkManager").host_game(47796 if out.is_empty() else 47797, "Haldor", {"class": "guardian"})
	await create_timer(1.0).timeout
	var p: Variant = current_scene.get_node("Players/1")
	var lair := WorldTerrain.snap(Vector3(-14, 0, 234))
	p.global_position = lair + Vector3(0, 0.2, -11)
	p.max_health = 1e6
	p.health = 1e6
	var mob: Variant = null
	while mob == null:
		await create_timer(0.1).timeout
		for e: Variant in get_nodes_in_group("enemies"):
			if e.kind == "red_dragon":
				mob = e
	var tick := 1.0 / Engine.physics_ticks_per_second
	for phase: String in ["calmo", "fúria"]:
		mob.health = mob.max_health * (1.0 if phase == "calmo" else 0.49)
		var seen: Array[String] = []
		var hits := {}
		var off_front := 0.0
		var pauses: Array[float] = []
		var pause := 0.0
		var jump := 0.0
		var turn := 0.0
		var was := str(mob.state)
		var last: Vector3 = mob.global_position
		var yaw: float = mob.rotation.y
		var hp: float = p.health
		var circle := 0.0
		var t := 0.0
		var photo := 0
		while t < (34.0 if phase == "calmo" else 26.0):
			await physics_frame
			t += tick
			# o herói anda em volta a 3 m/s, ora perto, ora longe; some para as costas de vez em quando
			var want := 3.4 if fmod(t, 14.0) < 8.0 else 8.0
			circle += 3.0 / want * tick * (0.0 if fmod(t, 9.0) < 4.0 else 1.0)
			var at := WorldTerrain.snap(lair + Vector3(sin(circle), 0, cos(circle)) * want)
			var flat: Vector3 = p.global_position.move_toward(at, 4.5 * tick)
			p.global_position = Vector3(flat.x, WorldTerrain.height_at(flat.x, flat.z) + 0.05, flat.z)
			p.velocity = Vector3.ZERO
			p.health = maxf(p.health, 5e5)
			var state := str(mob.state)
			if state not in ["lunge", "dive"] and not bool(mob._attack.get("dive", false)):
				jump = maxf(jump, (mob.global_position - last).length() / tick)
			turn = maxf(turn, absf(angle_difference(yaw, mob.rotation.y)) / tick)
			last = mob.global_position
			yaw = mob.rotation.y
			var anim := str(mob._attack.get("anim", ""))
			if state == "windup" and was != "windup":
				seen.append(anim)
				if pause > 0.0:
					pauses.append(pause)
				if not mob._all_around(mob._attack):
					off_front = maxf(off_front, absf(angle_difference(mob.rotation.y, mob._attack_yaw)))
			if state in ["strike", "lunge", "dive"] and was == "windup" and not mob._all_around(mob._attack):
				check(absf(angle_difference(mob.rotation.y, mob._attack_yaw)) < 0.12, "%s: corpo alinhado na hora do golpe" % anim) if absf(angle_difference(mob.rotation.y, mob._attack_yaw)) >= 0.12 else null
				if photo < 6 and not out.is_empty():
					photo += 1
					shot("%s_%d_%s" % [phase, photo, anim])
			if state == "chase":
				pause = 0.0 if was != "chase" else pause + tick
			if p.health < hp - 0.5:
				hits[anim] = int(hits.get(anim, 0)) + 1
			hp = p.health
			was = state
		var kinds := {}
		var repeats := 0
		for i in seen.size():
			kinds[seen[i]] = int(kinds.get(seen[i], 0)) + 1
			repeats += int(i > 0 and seen[i] == seen[i - 1])
		print("-- %s: %d golpes em %.0f s; %s" % [phase, seen.size(), t, " ".join(seen)])
		print("   pausas ", pauses.map(func(x: float) -> float: return snappedf(x, 0.01)), "  acertos ", hits)
		check(seen.size() >= int(t / 5.0), "bate com frequência")
		check(kinds.size() >= (3 if phase == "calmo" else 4), "%d golpes diferentes" % kinds.size())
		check(repeats <= seen.size() / 5, "quase não repete o mesmo golpe (%d)" % repeats)
		check(pauses.max() - pauses.min() > 0.3, "pausas variam de %.2f a %.2f s" % [pauses.min(), pauses.max()])
		check(rad_to_deg(off_front) < 180.0, "começa o golpe a no máximo %.0f graus do alvo" % rad_to_deg(off_front))
		check(jump < 14.0, "sem teletransporte (%.1f m/s fora do bote e do mergulho)" % jump)
		check(turn < 4.6, "sem giro de uma vez (%.1f rad/s)" % turn)
		if phase == "fúria":
			check(seen[0] == "roar" and "dive" in seen, "abre a fúria com o rugido e mergulha")

	# Cada golpe acerta quem fica parado no alcance.
	var reach := {"bite": 3.4, "breath": 6.0, "tail": 3.4, "pounce": 7.4, "rain": 2.6, "dive": 7.0}
	mob._fury_done = true
	for a: Dictionary in mob.data["attacks"]:
		mob.state = "chase"
		mob._gait = 0.0
		mob._attack_cd = 999.0
		mob.global_position = lair
		mob.rotation.y = 0.0
		var stand := WorldTerrain.snap(lair + Vector3(0, 0, -float(reach[a["anim"]]))) + Vector3.UP * 0.05
		p.global_position = stand
		await physics_frame
		mob._begin_attack(a, stand - mob.global_position)
		mob._attack_cd = 999.0
		var lost := 0.0
		var t := 0.0
		p.health = 9e5
		while t < float(a["windup"]) + 1.0:
			await physics_frame
			t += tick
			p.global_position = stand
			p.velocity = Vector3.ZERO
			mob._attack_cd = 999.0
			lost = maxf(lost, 9e5 - p.health)
		check(lost > 5.0, "%s acerta quem fica parado (%.0f; altura do herói %+.2f)" % [a["anim"], lost, p.global_position.y - mob.global_position.y])
	print("DRAGON_COMBAT ", "PASS" if fails == 0 else "FAIL %d" % fails)
	quit(0 if fails == 0 else 1)

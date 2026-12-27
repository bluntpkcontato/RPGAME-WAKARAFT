extends SceneTree
## Segunda fase dos dragões: rugido na metade da vida, mergulho, fogo no chão, chuva, barra e música.
##   godot --headless --path . --script res://tests/dragon_fury_smoke.gd
##   com janela e "-- <pasta>" também tira fotos.

const GameData = preload("res://scripts/game/game_data.gd")
var fails := 0
var out := ""
var blows: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	print("  ok  " if ok else "FAIL  ", label)
	fails += int(not ok)


func shot(label: String) -> void:
	print("     fps ", Engine.get_frames_per_second(), " em ", label)
	if out.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + label + ".png")


func attack_of(mob: Variant, anim: String) -> Dictionary:
	for a: Dictionary in mob.data["attacks"]:
		if a["anim"] == anim:
			return a
	return {}


## Dano que o herói leva parado num ponto durante "seconds".
func stand(p: Variant, at: Vector3, seconds: float) -> float:
	var lost := 0.0
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	p.health = p.max_health
	while Time.get_ticks_msec() < until:
		p.global_position = Vector3(at.x, p.global_position.y if absf(p.global_position.y - at.y) < 1.2 else at.y + 0.1, at.z)
		p.velocity = Vector3.ZERO
		await physics_frame
		lost += maxf(0.0, p.max_health - p.health)
		p.health = p.max_health
	return lost


func _run() -> void:
	create_timer(150).timeout.connect(func() -> void: print("TEMPO ESGOTADO"); quit(2))
	if not OS.get_cmdline_user_args().is_empty():
		out = OS.get_cmdline_user_args()[0]
		root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	await process_frame
	check(root.get_node("NetworkManager").host_game(47791 if out.is_empty() else 47792, "Haldor", {"class": "guardian"}) == OK, "mundo aberto")
	await create_timer(1.0).timeout
	var p: Variant = current_scene.get_node("Players/1")
	var lair := Vector3.ZERO
	for spot: Dictionary in GameData.WILD_ENCOUNTERS:
		if spot["kind"] == "red_dragon":
			lair = WorldTerrain.snap(spot["pos"])
	p.global_position = lair + Vector3(7, 0.3, -5)
	var natural: Variant = null
	for i in 80:
		await create_timer(0.1).timeout
		p.health = p.max_health
		for e: Variant in get_nodes_in_group("enemies"):
			if e.kind == "red_dragon":
				natural = e
		if natural != null:
			break
	check(natural != null, "o dragão está no covil")
	if natural == null:
		quit(1)
		return
	await fight(natural, d, p, lair, false)
	natural.queue_free()
	await create_timer(0.5).timeout
	await fight(d._spawn_creature("frost_dragon", lair), d, p, lair, true)
	print("DRAGON_FURY ", "PASS" if fails == 0 else "FAIL %d" % fails)
	quit(0 if fails == 0 else 1)


func fight(mob: Variant, d: Variant, p: Variant, lair: Vector3, ice: bool) -> void:
	var tag := "gelo" if ice else "fogo"
	print("-- ", mob.data["name"])
	mob._attack_cd = 999.0
	mob.global_position = lair
	mob.state = "chase"
	p.global_position = lair + Vector3(6, 0.3, 0)
	await create_timer(1.0).timeout
	mob.health = mob.max_health * 0.52
	check(not mob.in_fury(), "sem fúria acima da metade")
	check(str(mob._choose_attack(8.0).get("anim")) not in ["dive", "rain", "roar"], "mergulho, chuva e rugido guardados")
	mob._attack = attack_of(mob, "bite")
	var calm_recover: float = mob._recover_time()

	# Cruza a metade no meio do preparo: larga o golpe, ruge, e o próximo é o mergulho.
	mob._begin_attack(attack_of(mob, "breath"), p.global_position - mob.global_position)
	await create_timer(0.3).timeout
	mob.take_damage(mob.max_health * 0.06, p)
	check(mob.in_fury() and mob.state != "windup", "a fúria interrompe o preparo")
	blows.clear()
	var roar_photo := false
	var until := Time.get_ticks_msec() + 14000
	var was := ""
	while Time.get_ticks_msec() < until and blows.size() < 3:
		await physics_frame
		if mob.state == "windup" and was != "windup":
			blows.append(str(mob._attack["anim"]))
		if mob.state in ["strike", "recover"] and was == "windup" and blows.size() == 1:
			if not roar_photo:
				roar_photo = true
				await create_timer(0.2).timeout
				await shot(tag + "_1_rugido")
				var bar: Variant = current_scene.find_child("GameHud", true, false)
				if bar != null and bar.get("_boss_name") != null:
					check(str(bar._boss_name.text).contains("Fúria") and is_equal_approx(bar._boss_bar.mark, 0.5), "barra do chefe: %s" % bar._boss_name.text)
				else:
					check(false, "achou a barra do chefe")
		was = mob.state
		if blows.size() > 1 or mob.state != "windup":
			p.health = p.max_health
		p.global_position = Vector3(mob.global_position.x + (4.6 if blows.size() < 2 else 9.0), p.global_position.y, mob.global_position.z)
	check(blows.size() >= 2 and blows[0] == "roar" and blows[1] == "dive", "ordem: rugido e depois mergulho %s" % [blows])
	check(blows.count("roar") == 1, "ruge uma vez só")
	var sound: Variant = root.get_node("SoundManager")
	check(str(sound._current_track) == "dragon", "música da luta: %s" % sound._current_track)

	mob._attack = attack_of(mob, "bite")
	check(mob._recover_time() < calm_recover, "na fúria se recompõe antes (%.2f contra %.2f s)" % [mob._recover_time(), calm_recover])
	mob._attack_cd = 999.0
	mob.state = "chase"
	await create_timer(3.0).timeout

	# Chuva: cai em cima de quem fica parado.
	mob._attack_cd = 999.0
	mob.state = "chase"
	mob.global_position = lair
	var spot := WorldTerrain.snap(lair + Vector3(9, 0, 0))
	p.global_position = spot + Vector3.UP * 0.1
	await create_timer(0.3).timeout
	mob._begin_attack(attack_of(mob, "rain"), spot - mob.global_position)
	mob._attack_cd = 999.0
	photo_later(tag + "_2_chuva_aviso", 2.0)
	photo_later(tag + "_3_chuva", 2.9)
	var rain := await stand(p, spot, 5.0)
	check(rain > 10.0, "chuva pega quem fica parado (%.0f)" % rain)

	mob._attack_cd = 999.0
	mob.state = "chase"
	mob.global_position = lair
	p.global_position = WorldTerrain.snap(lair + Vector3(6, 0, 0)) + Vector3.UP * 0.1
	await create_timer(0.4).timeout
	mob._begin_attack(attack_of(mob, "breath"), Vector3(1, 0, 0))
	mob._attack_cd = 999.0
	if ice:
		photo_later(tag + "_4_espinhos", float(attack_of(mob, "breath")["windup"]) + 0.8)
		await create_timer(3.0).timeout
		check(mob._burns.is_empty(), "sopro de gelo não deixa fogo")
	else:
		p.global_position = WorldTerrain.snap(lair + Vector3(0, 0, 9)) + Vector3.UP * 0.1
		while mob._burns.is_empty() and mob.state in ["windup", "strike"]:
			await physics_frame
		check(mob._burns.size() == 1, "o sopro deixa o chão em chamas")
		if mob._burns.size() == 1:
			var burn: Dictionary = mob._burns[0]
			var pools: PackedVector3Array = burn["points"]
			check(pools.size() >= 2, "%d poças" % pools.size())
			mob.state = "chase"
			mob.global_position = lair + Vector3(-9, 0, 0)
			mob._attack_cd = 999.0
			var side := pools[0] + Vector3(0, 0, float(burn["radius"]) + 0.5)
			var safe := await stand(p, side, 1.0)
			await shot(tag + "_4_chao")
			check(is_zero_approx(safe), "ao lado da poça não queima (%.1f)" % safe)
			var hot := await stand(p, pools[0], 1.5)
			check(hot > 0.0 and hot <= float(burn["hurt"]) * 3.5, "dentro da poça queima em pulsos (%.1f, pulso de %.1f)" % [hot, burn["hurt"]])
			await create_timer(2.4).timeout
			check(mob._burns.is_empty(), "o fogo apaga")


func photo_later(label: String, wait: float) -> void:
	await create_timer(wait).timeout
	await shot(label)

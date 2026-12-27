extends SceneTree
## Dragão Vermelho no jogo real: nasce no covil, anda, e faz os quatro golpes;
## confere o clipe e o dano de cada um e salva fotos. Precisa de janela:
##   godot --path . --script res://tests/dragon_session.gd -- <pasta>

const GameData = preload("res://scripts/game/game_data.gd")

var _failures := 0
var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("dragon")
	DirAccess.make_dir_recursive_absolute(_out)
	await _run()
	print("DRAGON ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures, " -> ", _out)
	quit(0 if _failures == 0 else 1)


func _check(ok: bool, msg: String) -> void:
	print(("PASS " if ok else "FAIL ") + msg)
	if not ok:
		_failures += 1


func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out.path_join(file + ".png"))


func _run() -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	for i in 6:
		await process_frame
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud.character_creator.set_profile({"class": "guardian", "race": "human"})
	hud.name_input.text = "Haldor"
	hud.port_input.text = "57643"
	hud.start_host()
	var players := current_scene.get_node("Players")
	var deadline := Time.get_ticks_msec() + 10000
	while players.get_child_count() == 0 and Time.get_ticks_msec() < deadline:
		await create_timer(0.05).timeout
	var player: CharacterBody3D = players.get_child(0)
	await create_timer(1.0).timeout

	var lair := Vector3.ZERO
	for entry: Dictionary in GameData.WILD_ENCOUNTERS:
		if entry["kind"] == "red_dragon":
			lair = WorldTerrain.snap(entry["pos"])
	player.global_position = WorldTerrain.snap(lair + Vector3(7.0, 0, -5.0))
	var mob: CharacterBody3D = null
	deadline = Time.get_ticks_msec() + 8000
	while mob == null and Time.get_ticks_msec() < deadline:
		await process_frame
		player.set("health", 9999.0)
		for enemy: Node in get_nodes_in_group("enemies"):
			if enemy.get("kind") == "red_dragon":
				mob = enemy
	_check(mob != null, "o dragão nasce no covil quando o herói chega perto")
	if mob == null:
		return
	mob.set("_attack_cd", 999.0)
	var lair_hp := float(mob.get("max_health"))
	player.global_position = WorldTerrain.snap(lair + Vector3(36.0, 0, 0))
	mob.call("take_damage", 100.0, player)
	_check(is_equal_approx(float(mob.get("health")), lair_hp), "ataque de fora do covil não causa dano")
	mob.set("health", lair_hp - 100.0)
	mob.global_position = lair
	await create_timer(6.4).timeout
	_check(is_equal_approx(float(mob.get("health")), lair_hp), "dragão recupera a vida após abandono do covil")
	player.global_position = WorldTerrain.snap(lair + Vector3(7.0, 0, -5.0))
	_check(lair_hp >= 4600.0 and GameData.WILD_BOSS_RESPAWN_TIME > GameData.WILD_RESPAWN_TIME,
		"dragão reforçado e espera de chefe maior que a de monstros comuns")
	if OS.get_cmdline_user_args().has("--balance-only"):
		return
	var visual: Node3D = mob.get("_sprite_visual")
	var anim: AnimationPlayer = visual.get("_anim")
	_check(anim != null and anim.has_animation("attack_breath") and anim.has_animation("windup_dive") and anim.has_animation("attack_dive"),
		"GLB importado com todos os clipes (incluindo voo)")
	var skel: Skeleton3D = visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var jaw_idx := skel.find_bone("jaw") if skel != null else -1
	_check(jaw_idx >= 0, "esqueleto possui osso de mandíbula (jaw=%d)" % jaw_idx)
	var jaw_rest := skel.get_bone_rest(jaw_idx).basis.get_rotation_quaternion() if jaw_idx >= 0 else Quaternion.IDENTITY
	var m_pose: Dictionary = visual.call("mouth_pose")
	_check(not m_pose.is_empty(), "mouth_pose retorna posição e direção reais da boca")

	await create_timer(0.8).timeout
	await _shot("1_correndo")
	var clips := {}
	deadline = Time.get_ticks_msec() + 2500
	while Time.get_ticks_msec() < deadline:
		await process_frame
		player.set("health", 9999.0)
		mob.set("_attack_cd", 999.0)
		clips[String(anim.assigned_animation)] = true
	_check(clips.has("run") or clips.has("walk"), "persegue andando/correndo %s" % [clips.keys()])
	await _shot("2_perto")

	var attacks: Array = (mob.get("data") as Dictionary)["attacks"]
	var dive_atk := {}
	for cand: Dictionary in attacks:
		if str(cand.get("anim", "")) == "dive":
			dive_atk = cand
	_check(not dive_atk.is_empty(), "golpe aéreo dive configurado em game_data.gd")
	var max_hp := float(mob.get("max_health"))
	mob.set("health", max_hp)
	_check(not bool(mob.call("_attack_available", dive_atk)), "voo bloqueado com vida acima de 50%")
	mob.set("health", max_hp * 0.42)
	_check(bool(mob.call("_attack_available", dive_atk)), "voo liberado com vida abaixo de 50%")
	_check(str((mob.call("_choose_attack", 8.0) as Dictionary).get("anim", "")) == "roar", "na metade da vida ruge primeiro")
	mob.set("_fury_done", true)
	_check(str((mob.call("_choose_attack", 8.0) as Dictionary).get("anim", "")) == "dive", "IA prioriza o voo ao entrar abaixo de 50% de vida")

	var reach := {"bite": 3.4, "breath": 6.4, "tail": 3.6, "pounce": 7.4, "dive": 7.2, "rain": 3.0}
	var clip_of := {"rain": "breath"}      # sem clipe próprio
	for attack: Dictionary in attacks:
		var id := str(attack["anim"])
		mob.set("health", max_hp * 0.42 if id in ["dive", "rain"] else max_hp * 0.85)
		mob.set("state", "chase")
		mob.global_position = lair
		await physics_frame
		var toward := Vector3(1, 0, -0.55).normalized()
		player.global_position = WorldTerrain.snap(lair + toward * float(reach[id]))
		player.set("health", 9999.0)
		await create_timer(0.5).timeout
		player.global_position = WorldTerrain.snap(mob.global_position + toward * float(reach[id]))
		mob.call("_begin_attack", attack, player.global_position - mob.global_position)
		mob.set("_attack_cd", 999.0)
		var before := 9999.0
		player.set("health", before)
		await create_timer(float(attack["windup"]) * 0.86).timeout
		_check(String(anim.assigned_animation) == "windup_" + str(clip_of.get(id, id)), "%s: clipe de preparo (%s)" % [id, anim.assigned_animation])
		if id == "bite" and jaw_idx >= 0:
			var jaw_deg := rad_to_deg(jaw_rest.angle_to(skel.get_bone_pose_rotation(jaw_idx)))
			_check(jaw_deg > 14.0, "bite: mandíbula abre no preparo (%.1f°)" % jaw_deg)
		if id == "dive":
			var air_h := mob.global_position.y - lair.y
			_check(air_h > 3.8, "dive: dragão decola e paira de verdade no ar (+%.2fm)" % air_h)
		await _shot("3_%s_a_preparo" % id)
		while str(mob.get("state")) == "windup":
			await process_frame
		if id == "dive":
			await create_timer(0.14).timeout
			await _shot("3_dive_m_mergulho")
			while str(mob.get("state")) == "dive":
				await process_frame
			await create_timer(0.14).timeout
		else:
			await create_timer(0.28).timeout
		_check(String(anim.assigned_animation) == "attack_" + str(clip_of.get(id, id)), "%s: clipe do golpe (%s)" % [id, anim.assigned_animation])
		if id == "breath" and jaw_idx >= 0:
			var jaw_b_deg := rad_to_deg(jaw_rest.angle_to(skel.get_bone_pose_rotation(jaw_idx)))
			_check(jaw_b_deg > 18.0, "breath: mandíbula aberta durante o sopro (%.1f°)" % jaw_b_deg)
		await _shot("3_%s_b_golpe" % id)
		await create_timer(0.35).timeout
		await _shot("3_%s_c_depois" % id)
		_check(float(player.get("health")) < before, "%s: acerta o herói (%.0f de dano)" % [id, before - float(player.get("health"))])
		mob.set("_attack_cd", 999.0)
		await create_timer(float(attack["recover"])).timeout

	var fx_alive: int = load("res://scripts/combat/vfx_pool.gd").live_count()
	print("partículas vivas no fim: ", fx_alive)
	var director := current_scene.get_node("GameDirector")
	var loot_node := director.get_node("Loot")
	var death_pos := mob.global_position
	mob.call("take_damage", 99999.0, player)
	await create_timer(0.45).timeout
	await _shot("4_queda")
	_check(not is_instance_valid(mob) or not mob.call("is_alive"), "o dragão cai")

	var bags: Dictionary = loot_node.get("bags")
	var dragon_bag_id := -1
	for bid: int in bags:
		var bloot: Dictionary = bags[bid].get("loot", {})
		if bloot.has("dragon_heart"):
			dragon_bag_id = bid
			_check(int(bloot.get("dragon_scale", 0)) >= 6 and int(bloot.get("dragon_fang", 0)) >= 1 and int(bloot.get("dragon_heart", 0)) >= 1,
				"sacolinha rara contém escama, presa e coração de dragão (%s)" % [bloot])
	_check(dragon_bag_id != -1, "dragão derruba sacolinha com seus drops próprios")
	if dragon_bag_id != -1:
		player.global_position = WorldTerrain.snap(death_pos + Vector3(0.8, 0, 0.8))
		await physics_frame
		loot_node.call("take", dragon_bag_id)
		await create_timer(0.35).timeout
		var stash: Dictionary = director.get("stash")
		_check(int(stash.get("dragon_scale", 0)) >= 6 and int(stash.get("dragon_fang", 0)) >= 1 and int(stash.get("dragon_heart", 0)) >= 1,
			"drops próprios recolhidos no estoque: scale=%d fang=%d heart=%d" % [
				int(stash.get("dragon_scale", 0)), int(stash.get("dragon_fang", 0)), int(stash.get("dragon_heart", 0))])
		await _shot("5_drops")

extends SceneTree
## A noite no mundo aberto: bandos maiores e mais agressivos, sem onda na fogueira.
##   godot --headless --path . --script res://tests/night_smoke.gd [-- pasta_das_fotos]

const Data = preload("res://scripts/game/game_data.gd")

var _failures := 0
var _finished := false
var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else ""
	await _run()
	_expect(_finished, "o teste chegou ao fim")
	print("NIGHT ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures)
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	if not _out.is_empty():
		root.size = Vector2i(1600, 900)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d := current_scene.get_node("GameDirector")
	d.set("autosave", false)
	d.set("character_save_enabled", false)
	await process_frame
	root.get_node("NetworkManager").call("host_game", 47537, "NoiteQA",
			{"class": "guardian", "appearance": preload("res://scripts/player/hero_appearance.gd").defaults()})
	await _frames(14)
	var player: Node3D = d.call("player_for_peer", 1)
	var index := -1
	for i in Data.WILD_ENCOUNTERS.size():
		var e: Dictionary = Data.WILD_ENCOUNTERS[i]
		if e["kind"] == "wolf" and not e["at_night"] and not bool(e.get("solo", false)):
			index = i
			break
	var den := WorldTerrain.snap(Data.WILD_ENCOUNTERS[index]["pos"])
	player.set("max_health", 99999.0)
	player.set("health", 99999.0)
	player.global_position = den + Vector3(0, 0.1, 27)
	player.reset_physics_interpolation()
	current_scene.get_node("CameraRig").call("set_target", player, true)
	await create_timer(1.6).timeout
	var spawned: Dictionary = d.get("_wild_spawned")
	_expect(spawned.has(index) and spawned[index]["nodes"].size() == 2, "de dia o bando de lobos tem 2")
	var wolf: Node3D = spawned[index]["nodes"][0]
	wolf.set_physics_process(false)
	var gap := float(Data.ENEMIES["wolf"]["aggro"]) * 1.25
	wolf.global_position = player.global_position + Vector3(0, 0, -gap)
	wolf.call("_pick_target")
	_expect(wolf.get("_target_player") == null, "de dia, a %.0f m, o lobo não liga" % gap)

	d.call("_enter_phase", "night")
	_expect((d.get("_spawn_queue") as Array).is_empty() and str(d.get("raid_target")).is_empty(), "nenhuma onda vai para a fogueira")
	wolf.call("_pick_target")
	_expect(wolf.get("_target_player") == player, "à noite, a %.0f m, ele parte para cima" % gap)
	await create_timer(1.6).timeout
	var pack: Array = spawned[index]["nodes"]
	_expect(pack.size() == 2 + Data.NIGHT_EXTRA_PACK, "o bando cresce para %d" % pack.size())
	await create_timer(2.5).timeout
	_expect((spawned[index]["nodes"] as Array).size() == 2 + Data.NIGHT_EXTRA_PACK, "o reforço vem uma vez só por noite")
	wolf.set_physics_process(true)
	var before := float(player.get("health"))
	await create_timer(5.0).timeout
	_expect(float(player.get("health")) < before, "eles chegam e mordem")
	if not _out.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_out.path_join("noite.png"))
	d.call("_enter_phase", "dawn")
	await _frames(6)
	var left: Array = d.call("get_enemies").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
	var kept: Array = pack.filter(func(n: Variant) -> bool: return is_instance_valid(n) and not n.is_queued_for_deletion())
	_expect(kept.size() == 2 and not kept.any(func(n: Node) -> bool: return n.has_meta("night_extra")), "o bando de dia ao lado do jogador fica, sem o reforço (%d)" % kept.size())
	var night_only := false
	for i: int in spawned:
		if Data.WILD_ENCOUNTERS[i]["at_night"]:
			night_only = night_only or (spawned[i]["nodes"] as Array).any(func(n: Variant) -> bool: return is_instance_valid(n) and n in left)
	_expect(not night_only, "os bichos só da noite vão embora")
	d.call("_enter_phase", "day")
	_expect((d.get("_night_packs") as Dictionary).is_empty(), "na noite seguinte tem reforço de novo")
	_finished = true


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
	await process_frame


func _expect(ok: bool, what: String) -> void:
	print("  OK  " if ok else "  FAIL  ", what)
	if not ok:
		_failures += 1

extends SceneTree
## Sapo-Espinho, Golem de Cristal e Dragao Vermelho: modelos 3D com esqueleto,
## animacoes (idle, walk, run, windup, attack), encontro no mapa e drop raro.
## Precisa de janela:
##   godot --path . --script res://tests/new_mobs_smoke.gd -- [pasta das fotos]

const GameData = preload("res://scripts/game/game_data.gd")
const MobModelVisual = preload("res://scripts/enemies/mob_model_visual.gd")

var _failed := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else ""
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Runa"
	hud.port_input.text = "47481"
	hud.start_host()
	await _frames(12)
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("running", true)
	var player := current_scene.get_node("Players/1") as Node3D
	player.global_position = Vector3(0, 0.05, 11)

	for kind: String in ["marsh_toad", "crystal_golem", "red_dragon"]:
		_check(MobModelVisual.has_model(kind), "%s has its own .glb" % kind)
		_check(GameData.ENEMIES.has(kind) and not GameData.ENEMIES[kind].has("base"), "%s is its own species" % kind)
		var in_wild := GameData.WILD_ENCOUNTERS.any(func(e: Dictionary) -> bool: return str(e.get("kind", "")) == kind)
		_check(in_wild, "%s is placed in WILD_ENCOUNTERS" % kind)

	var toad: Node3D = director.call("_spawn_creature", "marsh_toad", Vector3(-2.6, 0.05, 6.2))
	var golem: Node3D = director.call("_spawn_creature", "crystal_golem", Vector3(2.4, 0.05, 6.2))
	var dragon: Node3D = director.call("_spawn_creature", "red_dragon", Vector3(0.0, 0.05, 2.2))
	await create_timer(0.8).timeout
	for enemy: Node3D in [toad, golem, dragon]:
		var kind := str(enemy.get("kind"))
		var visuals := enemy.find_children("*", "Node3D", true, false).filter(
				func(n: Node) -> bool: return n.get_script() == MobModelVisual)
		_check(not visuals.is_empty(), "%s draws its 3D model" % kind)
		var skels := enemy.find_children("*", "Skeleton3D", true, false)
		_check(not skels.is_empty(), "%s has a Skeleton3D" % kind)
		var players := enemy.find_children("*", "AnimationPlayer", true, false)
		var anim_ok := false
		if not players.is_empty():
			var ap := players[0] as AnimationPlayer
			anim_ok = true
			for clip: String in ["idle", "walk", "run", "windup", "attack"]:
				if not ap.has_animation(clip):
					anim_ok = false
					break
		_check(anim_ok, "%s has idle/walk/run/windup/attack animations" % kind)
	await _shot(out, "mobs_trio")

	var loot: Node = director.get("loot")
	for kind: String in ["marsh_toad", "crystal_golem", "red_dragon"]:
		var rare_seen := false
		for i in 200:
			var enemy: Node3D = director.call("_spawn_creature", kind, Vector3(0, 0.05, 22))
			await process_frame
			director.call("enemy_killed", enemy)
			enemy.queue_free()
			for bag: Dictionary in (loot.get("bags") as Dictionary).values():
				for res: String in bag["loot"]:
					if res in loot.RARE:
						rare_seen = true
			loot.call("reset")
			if rare_seen:
				break
		_check(rare_seen, "%s can drop a rare item" % kind)
	print("NEW_MOBS %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)


func _shot(folder: String, name: String) -> void:
	if folder.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))


func _check(ok: bool, what: String) -> void:
	print(("  PASS " if ok else "  FAIL ") + what)
	if not ok:
		_failed += 1


func _frames(count: int) -> void:
	for i in count:
		await process_frame

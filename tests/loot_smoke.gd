extends SceneTree
## Creature loot: each kind drops its own items into the stash and its icons
## pop out of the body. Optional picture of the pop:
##   godot --path . --script tests/loot_smoke.gd -- [picture.png]

const GameData = preload("res://scripts/game/game_data.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")

var _failed := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Runa"
	hud.port_input.text = "57464"
	hud.start_host()
	await _frames(12)
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("running", true)
	var player := current_scene.get_node("Players/1") as Node3D
	player.global_position = Vector3(-8, 0.05, 12)
	for icon: String in ["essence", "stone", "raw_fish", "honey", "roasted_meat"]:
		_check(not Kit.resource_icon_path(icon).is_empty(), "painted icon for %s" % icon)
	var expected := {"wolf": ["hide", "meat", "essence"], "goblin": ["goblin_ear", "essence"], "spider": ["essence"]}
	var at := Vector3(-8, 0.05, 9.5)
	for kind: String in expected:
		var before: Dictionary = (director.get("stash") as Dictionary).duplicate()
		var pops_before := _pops(director)
		var enemy: Node3D = director.call("_spawn_creature", kind, at)
		await _frames(2)
		if enemy == null:
			_check(false, "%s spawned" % kind)
			continue
		director.call("enemy_killed", enemy)
		enemy.queue_free()
		await _frames(3)
		var stash: Dictionary = director.get("stash")
		for res: String in expected[kind]:
			_check(int(stash.get(res, 0)) > int(before.get(res, 0)), "%s drops %s" % [kind, res])
		_check(_pops(director) > pops_before, "%s loot icons pop out" % kind)
		if kind == "wolf" and args.size() > 0:
			await create_timer(0.3).timeout
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(args[0])
		await _frames(90)
	print("LOOT %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)


func _pops(director: Node) -> int:
	var count := 0
	for child: Node in director.get_children():
		if child is Sprite3D:
			count += 1
	return count


func _check(ok: bool, what: String) -> void:
	print(("  PASS " if ok else "  FAIL ") + what)
	if not ok:
		_failed += 1


func _frames(count: int) -> void:
	for i in count:
		await process_frame

extends SceneTree
## Check real projectile gameplay using a temporary world, no player save.
const Catalog = preload("res://scripts/player/character_catalog.gd")
const Terrain = preload("res://scripts/world/world_terrain.gd")

func _initialize() -> void:
	call_deferred("_run")

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _run() -> void:
	create_timer(90.0).timeout.connect(func(): quit(1))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("ecos-bow-audit-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var picker := hud.character_creator.find_child("ClassPicker", true, false) as OptionButton
	picker.select(Catalog.OPTIONS["class"].keys().find("ranger"))
	picker.item_selected.emit(picker.selected)
	hud.name_input.text = "BowAudit"
	hud.port_input.text = "57648"
	hud.start_host()
	await _frames(20)
	var player := current_scene.get_node_or_null("Players/1") as CharacterBody3D
	if player == null or player.get("class_id") != "ranger":
		printerr("FAIL: test ranger not created")
		quit(1)
		return
	for enemy: Node3D in director.call("get_enemies"):
		enemy.queue_free()
	var base := Terrain.snap(Vector3(60, 0, 30), 0.08)
	player.global_position = base
	player.set_physics_process(false)
	await _frames(4)
	var wolf := director.call("_spawn_creature", "wolf", Terrain.snap(base + Vector3(0, 0, -5.0), 0.05)) as Node3D
	wolf.set_physics_process(false)
	wolf.set("max_health", 999.0)
	wolf.set("health", 999.0)
	await _frames(3)
	var target := wolf.global_position + Vector3.UP * 0.9
	var before := float(wolf.get("health"))
	director.call("resolve_attack", player, 0, base, Vector3.FORWARD, target)
	var count: int = director.get("_flying").size()
	await _frames(40)
	var after := float(wolf.get("health"))
	var ok := count > 0 and after < before
	print("BOW PROJECTILE ", "PASS" if ok else "FAIL", "; spawned=", count, "; wolf: ", before, " -> ", after)
	quit(0 if ok else 1)

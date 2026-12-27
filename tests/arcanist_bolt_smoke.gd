extends SceneTree
## The Arcanist's bolts are real projectiles: they hurt whatever they touch in
## flight, from any angle — a mob that walks into a bolt after it was cast, a
## shot that grazes the edge of a wide sprite, a mob seen side-on, and a shot
## aimed at a spot on the ground behind the mob. A bolt that hits stops there.
##   godot --headless --path . --script res://tests/arcanist_bolt_smoke.gd

const Catalog = preload("res://scripts/player/character_catalog.gd")
const WorldTerrain = preload("res://scripts/world/world_terrain.gd")

var failures := 0
var director: Node
var player: Node3D
var base := Vector3.ZERO


func _initialize() -> void:
	await process_frame
	create_timer(120.0).timeout.connect(func(): push_error("Arcanist bolt timeout"); quit(1))
	await run_checks()
	print("ARCANIST BOLT ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)


func check(ok: bool, label: String) -> void:
	print("  OK  " if ok else "  FAIL  ", label)
	if not ok:
		failures += 1


func frames(count: int) -> void:
	for i in count:
		await physics_frame


func run_checks() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("ecos-bolt-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var picker := hud.character_creator.find_child("ClassPicker", true, false) as OptionButton
	picker.select(Catalog.OPTIONS["class"].keys().find("arcanist"))
	picker.item_selected.emit(picker.selected)
	hud.name_input.text = "Arcanista"
	hud.port_input.text = "57647"
	hud.start_host()
	await frames(20)
	player = current_scene.get_node("Players/1")
	check(str(player.get("class_id")) == "arcanist", "The lobby starts an Arcanist")
	for enemy: Node3D in director.call("get_enemies"):
		enemy.queue_free()
	# Open meadow east of the camp, away from trees and rocks.
	base = WorldTerrain.snap(Vector3(60, 0, 30), 0.08)
	player.global_position = base
	player.set_physics_process(false)
	await frames(4)

	# 1. A wolf walks across the bolt's path after it was cast.
	var wolf := await _still("wolf", base + Vector3(2.6, 0, -6.0))
	var hp: float = wolf.get("health")
	director.call("resolve_attack", player, 0, base, Vector3.FORWARD, Vector3.INF)
	for i in 30:
		wolf.global_position.x = move_toward(wolf.global_position.x, base.x, 5.2 / 60.0)
		await physics_frame
	check(float(wolf.get("health")) < hp, "A wolf that steps into the bolt after the cast is hurt (%.0f -> %.0f)" % [hp, float(wolf.get("health"))])
	wolf.queue_free()
	await frames(2)

	# 2. A bolt grazing the drawn edge of each mob hurts it, from four sides.
	for kind: String in ["wolf", "goblin", "spider", "slime", "zoifly", "scorpion_fox"]:
		for side: float in [-1.0, 1.0]:
			for heading: Vector3 in [Vector3.FORWARD, Vector3.RIGHT]:
				var mob := await _still(kind, base + heading * 7.0)
				var edge := float(director.call("hit_radius", mob)) * 0.9
				var lateral := heading.cross(Vector3.UP).normalized() * side * edge
				var before: float = mob.get("health")
				director.call("resolve_attack", player, 0, base + lateral, heading, Vector3.INF)
				await frames(50)
				check(float(mob.get("health")) < before, "%s grazed at %.2f m (%s, side %d) is hurt" % [kind, edge, "N" if heading == Vector3.FORWARD else "E", int(side)])
				mob.queue_free()
				await frames(2)

	# 3. Aiming at the ground behind a small mob still hits it on the way.
	var slime := await _still("slime", base + Vector3(0, 0, -5.0))
	var hp_slime: float = slime.get("health")
	var behind := base + Vector3(0, 0, -11.0)
	behind.y = WorldTerrain.height_at(behind.x, behind.z) + 1.1
	director.call("resolve_attack", player, 0, base, Vector3.FORWARD, behind)
	await frames(50)
	check(float(slime.get("health")) < hp_slime, "A slime between the hero and the cursor is hit")
	slime.queue_free()
	await frames(2)

	# 4. A bolt stops at the first mob (no pierce): the one behind is untouched.
	var front := await _still("goblin", base + Vector3(0, 0, -4.0))
	var back := await _still("goblin", base + Vector3(0, 0, -8.0))
	var hp_back: float = back.get("health")
	director.call("resolve_attack", player, 0, base, Vector3.FORWARD, Vector3.INF)
	await frames(60)
	check(float(front.get("health")) < float(front.get("max_health")) and is_equal_approx(float(back.get("health")), hp_back), "The bolt stops at the first mob it meets")


func _still(kind: String, at: Vector3) -> Node3D:
	# Bichos soltos do mapa entravam na frente do tiro e o recebiam no lugar do alvo.
	for other: Node3D in director.call("get_enemies"):
		if other.is_physics_processing():
			other.queue_free()
	var mob: Node3D = director.call("_spawn_creature", kind, WorldTerrain.snap(at, 0.05))
	mob.set_physics_process(false)
	mob.set("health", 999.0)
	mob.set("max_health", 999.0)
	await frames(3)
	return mob

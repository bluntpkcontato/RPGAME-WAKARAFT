extends SceneTree
## Projectiles stop at the first tree, rock or wall: the hero's arrows (with and
## without pierce), the tower's line of sight and the enemies' bolts and spit.
## Blades, novas and enemy swipes stop at cover too; heroes bump into rocks,
## trees and houses and stand on the drawn ground, never inside it.
##   godot --headless --path . --script res://tests/projectile_block_smoke.gd

const Catalog = preload("res://scripts/player/character_catalog.gd")
const Data = preload("res://scripts/game/game_data.gd")
const WorldTerrain = preload("res://scripts/world/world_terrain.gd")

var failures := 0
var director: Node
var player: Node3D


func _initialize() -> void:
	await process_frame
	create_timer(150.0).timeout.connect(func(): push_error("Projectile block timeout"); quit(1))
	await run_checks()
	print("PROJECTILE BLOCK ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)


func check(ok: bool, label: String) -> void:
	print("  OK  " if ok else "  FAIL  ", label)
	if not ok:
		failures += 1


func frames(count: int) -> void:
	for i in count:
		await physics_frame


func make_wall(at: Vector3, size: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	wall.add_child(collision)
	current_scene.add_child(wall)
	wall.global_position = at
	return wall


func run_checks() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("ecos-projectile-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var picker := hud.character_creator.find_child("ClassPicker", true, false) as OptionButton
	picker.select(Catalog.OPTIONS["class"].keys().find("ranger"))
	picker.item_selected.emit(picker.selected)
	hud.name_input.text = "Arqueira"
	hud.port_input.text = "57491"
	hud.start_host()
	await frames(12)
	player = current_scene.get_node("Players/1")
	# Never confine the real mouse when this runs with a window.
	current_scene.get_node("CameraRig").set("capture_mouse_topdown", false)
	check(player.get("class_id") == "ranger", "Hosting as a Ranger")
	var base := WorldTerrain.snap(Vector3(2, 0, 2), 0.08)
	player.global_position = base
	player.velocity = Vector3.ZERO
	await frames(6)
	player.set_physics_process(false)

	# --- Hero arrow against a wall ---------------------------------------------
	var wolf: Node3D = director.call("_spawn_creature", "wolf", WorldTerrain.snap(base + Vector3(0, 0, 8), 0.08))
	wolf.set_physics_process(false)
	var wall := make_wall(base + Vector3(0, 1.25, 4), Vector3(3, 2.5, 0.3))
	await frames(3)
	var muzzle: Vector3 = base + Vector3(0, 1.1, 0)
	var hit: Dictionary = director.call("scenery_hit", muzzle, Vector3.BACK, 14.0)
	check(not hit.is_empty() and absf(float(hit.get("distance", 0.0)) - 3.85) < 0.1, "Physics ray finds the wall 3.85 m ahead (%s)" % hit.get("distance"))
	var hp: float = wolf.get("health")
	director.call("resolve_attack", player, 0, base, Vector3.BACK)
	await frames(60)
	check(is_equal_approx(float(wolf.get("health")), hp), "Arrow stops at the wall and the wolf behind it is untouched")
	# Piercing arrows go through enemies, never through scenery.
	director.call("resolve_attack", player, 2, base, Vector3.BACK)
	await frames(60)
	check(is_equal_approx(float(wolf.get("health")), hp), "Volley arrows also stop at the wall")
	# Aiming beside the wall hits normally.
	wolf.global_position = WorldTerrain.snap(base + Vector3(4.5, 0, 8), 0.08)
	await frames(2)
	director.call("resolve_attack", player, 0, base, (wolf.global_position - base) * Vector3(1, 0, 1))
	await frames(60)
	check(float(wolf.get("health")) < hp, "Arrow beside the wall reaches the wolf")
	hp = wolf.get("health")
	wolf.global_position = WorldTerrain.snap(base + Vector3(0, 0, 8), 0.08)
	wall.queue_free()
	await frames(3)
	check((director.call("scenery_hit", muzzle, Vector3.BACK, 14.0) as Dictionary).is_empty(), "Without the wall the line is clear")
	director.call("resolve_attack", player, 0, base, Vector3.BACK)
	await frames(60)
	check(float(wolf.get("health")) < hp, "Without the wall the arrow hits the wolf")

	# --- Aim point: shots climb to a ledge and dive below a bank ----------------
	var high := base + Vector3(0, 2.6, 8)
	wolf.global_position = high
	await frames(2)
	hp = wolf.get("health")
	director.call("resolve_attack", player, 0, base, Vector3.BACK)
	await frames(60)
	check(is_equal_approx(float(wolf.get("health")), hp), "A flat shot passes under a wolf standing 2.6 m up")
	var body: Vector3 = high + Vector3(0, 0.6 + float(wolf.get("radius")) * 0.6, 0)
	director.call("resolve_attack", player, 0, base, Vector3.BACK, body)
	await frames(60)
	check(float(wolf.get("health")) < hp, "Aiming at the wolf on the ledge hits it")
	var dir: Vector3 = director.call("shot_direction", muzzle, Vector3.BACK, body)
	check(dir.y > 0.1 and dir.z > 0.9, "Shot toward the ledge climbs (%s)" % dir)
	var low := base + Vector3(0, -2.2, 8)
	var dive: Vector3 = director.call("shot_direction", muzzle, Vector3.BACK, low)
	check(dive.y < -0.2, "Shot toward a lower bank dives (%s)" % dive)
	var flat_far: Vector3 = director.call("shot_direction", muzzle, Vector3.BACK, base + Vector3(0, 0, 500))
	check(flat_far.is_finite() and Vector3(flat_far.x, 0, flat_far.z).normalized().is_equal_approx(Vector3.BACK) and absf(rad_to_deg(asin(flat_far.y))) < 25.0, "A target beyond the aim limit falls back to the facing, following the ground (%.1f°)" % rad_to_deg(asin(flat_far.y)))
	var sky: Vector3 = director.call("shot_direction", muzzle, Vector3.BACK, muzzle + Vector3(0, 30, 1))
	check(rad_to_deg(asin(sky.y)) <= 50.5, "Pitch is limited to 50 degrees (%.1f)" % rad_to_deg(asin(sky.y)))
	var invalid: Vector3 = director.call("shot_direction", muzzle, Vector3.BACK, Vector3(NAN, 0, 0))
	check(invalid.is_finite() and Vector3(invalid.x, 0, invalid.z).normalized().is_equal_approx(Vector3.BACK), "A NaN target is ignored")
	# Client side: a locked enemy is the aim point, wherever it stands.
	player.set("locked_target", wolf)
	var aim_at: Vector3 = player.call("aim_point")
	check(aim_at.distance_to(body) < 0.05, "The locked wolf is the aim point (%s)" % aim_at)
	player.call("clear_target")
	# The cursor ray meets the wolf on its ledge (enemy layer), wherever it is.
	var cam := root.get_camera_3d()
	# Um bicho quase atrás da câmera não rouba a mira (a caixa dele cobria a tela toda).
	var lurker: Node3D = director.call("_spawn_creature", "wolf", cam.global_position)
	lurker.set_physics_process(false)
	lurker.global_position = cam.global_position + cam.global_basis.z * -0.3 - cam.global_basis.y * 20.0
	var open_ground := WorldTerrain.snap(base + Vector3(-3, 0, 3))
	check(player.call("cursor_hit", cam.unproject_position(open_ground)).get("enemy") != lurker, "A mob beside the camera plane never steals the aim")
	lurker.queue_free()
	await frames(2)
	var on_screen := cam.unproject_position(body)
	var under: Dictionary = player.call("cursor_hit", on_screen)
	check(not under.is_empty() and under.get("enemy") == wolf, "The cursor ray finds the wolf on the ledge")
	var cursor_aim: Vector3 = player.call("cursor_aim_point", on_screen)
	check(cursor_aim.distance_to(body) < 0.05, "Aiming at the wolf under the cursor targets its body")
	# Cursor on open ground: chest height above the ground under it.
	var ground_spot := WorldTerrain.snap(base + Vector3(-3, 0, 3))
	var ground_aim: Vector3 = player.call("cursor_aim_point", cam.unproject_position(ground_spot))
	check(Vector2(ground_aim.x - ground_spot.x, ground_aim.z - ground_spot.z).length() < 0.6 and absf(ground_aim.y - ground_spot.y - 1.1) < 0.3, "Cursor on the ground aims at chest height above it (%s)" % ground_aim)
	wolf.global_position = WorldTerrain.snap(base + Vector3(0, 0, 8), 0.08)
	hp = wolf.get("health")

	# --- Real tree of the starting woodland ------------------------------------
	var tree := current_scene.get_node_or_null("StarterClearing/Woodland/Harvest_Tree_00") as Node3D
	if tree != null:
		var from := tree.global_position + Vector3(-5, 1.1, 0)
		var tree_hit: Dictionary = director.call("scenery_hit", from, Vector3.RIGHT, 10.0)
		check(not tree_hit.is_empty() and float(tree_hit["distance"]) < 5.0, "A real tree trunk blocks a shot (%s)" % tree_hit.get("distance"))
	else:
		check(false, "Starter tree Harvest_Tree_00 exists")

	# --- Enemy soul bolt and acid spit ------------------------------------------
	wolf.queue_free()
	var mage_at := WorldTerrain.snap(base + Vector3(0, 0, 8), 0.08)
	var mage: Node3D = director.call("_spawn_creature", "skeleton_mage", mage_at)
	mage.set_physics_process(false)
	var bolt: Dictionary = {}
	for attack: Dictionary in Data.ENEMIES["skeleton_mage"]["attacks"]:
		if attack.get("fx", "") == "soul_bolt":
			bolt = attack
	var shield := make_wall(base + Vector3(0, 1.25, 4), Vector3(3, 2.5, 0.3))
	await frames(3)
	player.set("_invulnerable", 0.0)
	player.set("_guard", 0.0)
	var health: float = player.get("health")
	mage.call("_begin_attack", bolt, base - mage_at)
	check(float(mage.get("_line_length")) < 4.5, "Soul bolt warning is cut at the wall (%.2f m)" % float(mage.get("_line_length")))
	mage.call("_strike")
	await frames(4)
	check(is_equal_approx(float(player.get("health")), health), "Soul bolt does not reach the hero behind the wall")
	shield.queue_free()
	await frames(3)
	mage.call("_begin_attack", bolt, base - mage_at)
	check(is_equal_approx(float(mage.get("_line_length")), float(bolt["length"])), "Clear line keeps the full bolt length")
	mage.call("_strike")
	await frames(4)
	check(float(player.get("health")) < health, "Without the wall the soul bolt hits the hero")
	mage.queue_free()

	# --- Blades, novas and swipes stop at cover ------------------------------------
	var foe: Node3D = director.call("_spawn_creature", "wolf", WorldTerrain.snap(base + Vector3(0, 0, 1.9), 0.08))
	foe.set_physics_process(false)
	var cover := make_wall(base + Vector3(0, 1.25, 0.95), Vector3(3, 2.5, 0.2))
	await frames(3)
	player.set("class_id", "guardian")
	var foe_hp: float = foe.get("health")
	director.call("resolve_attack", player, 0, base, Vector3.BACK)
	await frames(2)
	check(is_equal_approx(float(foe.get("health")), foe_hp), "A sword swing does not cut through a wall")
	player.set("class_id", "arcanist")
	director.call("resolve_special", player, base, Vector3.BACK)
	await frames(2)
	check(is_equal_approx(float(foe.get("health")), foe_hp), "Frost Nova does not reach through a wall")
	var swipe: Dictionary = Data.ENEMIES["wolf"]["attacks"][0]
	player.set("_invulnerable", 0.0)
	player.set("_guard", 0.0)
	var hero_hp: float = player.get("health")
	foe.call("_begin_attack", swipe, base - foe.global_position)
	foe.call("_strike")
	await frames(3)
	check(is_equal_approx(float(player.get("health")), hero_hp), "A wolf's bite does not reach through the wall")
	cover.queue_free()
	await frames(3)
	# Plenty of health: a critical sword + Nova must not kill it mid-check.
	foe.set("health", 999.0)
	foe_hp = 999.0
	player.set("class_id", "guardian")
	director.call("resolve_attack", player, 0, base, Vector3.BACK)
	await frames(2)
	check(float(foe.get("health")) < foe_hp, "Without the wall the sword hits")
	foe_hp = foe.get("health")
	player.set("class_id", "arcanist")
	director.call("resolve_special", player, base, Vector3.BACK)
	await frames(2)
	check(float(foe.get("health")) < foe_hp, "Without the wall Frost Nova hits")
	player.set("_invulnerable", 0.0)
	player.set("_guard", 0.0)
	hero_hp = player.get("health")
	foe.call("_begin_attack", swipe, base - foe.global_position)
	foe.call("_strike")
	await frames(3)
	check(float(player.get("health")) < hero_hp, "Without the wall the wolf's bite lands")
	player.set("class_id", "ranger")
	foe.queue_free()

	# --- Heroes bump into the world -----------------------------------------------
	var rock: Node3D = null
	for node: Node in current_scene.get_node("Frontier").get_children():
		if node.has_meta("rock") and absf((node as Node3D).global_position.x) < 140.0 and absf((node as Node3D).global_position.z) < 140.0:
			rock = node
			break
	check(rock != null, "The map has solid rocks")
	if rock != null:
		check(await _walk_into(rock.global_position, true), "The hero stops at a rock instead of walking through it")
	var trunk := current_scene.get_node_or_null("StarterClearing/Woodland/Harvest_Tree_00") as Node3D
	if trunk != null:
		check(await _walk_into(trunk.global_position), "The hero stops at a tree trunk")
	var house: Node3D = null
	for node: Node in current_scene.get_node("Frontier/Village").get_children():
		if str(node.name).begins_with("Casa"):
			house = node
			break
	if house != null:
		check(await _walk_into(house.global_position), "The hero stops at a village house")

	# --- Standing on the drawn ground, also on the steepest slopes ----------------
	for spot: Vector3 in [Vector3(51, 0, -63), Vector3(-138, 0, -84), Vector3(12, 0, 6)]:
		player.global_position = WorldTerrain.snap(spot, 1.2)
		player.velocity = Vector3.ZERO
		for i in 50:
			await physics_frame
			player.velocity = Vector3(0, player.velocity.y - 30.0 * get_physics_frame_time(), 0)
			player.move_and_slide()
		var drawn := WorldTerrain.height_at(player.global_position.x, player.global_position.z)
		# Never below the drawn ground (a rock may hold them higher up).
		check(player.is_on_floor() and player.global_position.y > drawn - 0.08, "Feet rest on solid ground at %s, not sunk (%.2f vs ground %.2f)" % [spot, player.global_position.y, drawn])
	player.set_physics_process(true)


func get_physics_frame_time() -> float:
	return 1.0 / float(Engine.physics_ticks_per_second)


## Starts 4 m from `target` and runs at it for two seconds: true when the
## hero ends up still short of its centre (something solid stopped them).
## With `around`, sliding past its side counts too (a rock is round): only
## crossing its middle at ground level is a failure.
func _walk_into(target: Vector3, around := false) -> bool:
	var start := WorldTerrain.snap(target + Vector3(-4.0, 0, 0.3), 0.1)
	player.global_position = start
	player.velocity = Vector3.ZERO
	await physics_frame
	var dir := Vector3(target.x - start.x, 0, target.z - start.z).normalized()
	var closest := INF
	for i in 120:
		await physics_frame
		closest = minf(closest, Vector2(player.global_position.x - target.x, player.global_position.z - target.z).length())
		player.velocity = Vector3(dir.x * 6.0, player.velocity.y - 30.0 * get_physics_frame_time(), dir.z * 6.0)
		player.move_and_slide()
	var advanced := Vector3(player.global_position.x - start.x, 0, player.global_position.z - start.z).dot(dir)
	var to_centre := Vector3(target.x - start.x, 0, target.z - start.z).length()
	return advanced < to_centre - 0.3 or (around and closest > 0.7)

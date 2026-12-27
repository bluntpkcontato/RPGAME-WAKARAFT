extends SceneTree
## Verifies all 6 gameplay & engine fixes:
##  1. Bridge deck + railing collision and upright 2D sprites (zero rail clipping)
##  2. Isometric cursor aiming accuracy (one fixed view, no camera modes)
##  3. Top-down mouse-directed W/A/S/D movement & optimized camera framing
##  4. Connected, readable paths with border stones
##  5. All Wilds & Village trees and rocks are destructible (interact + attacks)
##   godot --headless --path . --script res://tests/gamedev_fixes_smoke.gd

const Catalog = preload("res://scripts/player/character_catalog.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const WorldTerrain = preload("res://scripts/world/world_terrain.gd")

var failures := 0
var director: Node
var player: CharacterBody3D


func _initialize() -> void:
	await process_frame
	create_timer(120.0).timeout.connect(func(): push_error("Gamedev fixes smoke timeout"); quit(1))
	await run_checks()
	print("GAMEDEV FIXES ", "PASS" if failures == 0 else "FAIL")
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
	director.set("save_path", OS.get_environment("TEMP").path_join("ecos-fixes-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var picker := hud.character_creator.find_child("ClassPicker", true, false) as OptionButton
	picker.select(Catalog.OPTIONS["class"].keys().find("ranger"))
	picker.item_selected.emit(picker.selected)
	hud.name_input.text = "Bjorn"
	hud.port_input.text = "57561"
	hud.start_host()
	await frames(14)
	player = current_scene.get_node("Players/1") as CharacterBody3D
	var rig := current_scene.get_node("CameraRig")
	rig.set("capture_mouse_topdown", false)

	# --- 1. Bridge deck, railing collision & upright sprite ---------------------
	player.set_physics_process(false)
	player.global_position = Vector3(-45.0, 0.8, 4.0)
	player.velocity = Vector3.ZERO
	for i in 45:
		await physics_frame
		player.velocity = Vector3(0.0, player.velocity.y - 25.0 / 60.0, 0.0)
		player.move_and_slide()
	check(player.is_on_floor() and player.global_position.y >= 0.04, "Hero stands on bridge planks, not sunken riverbed (y=%.3f)" % player.global_position.y)

	# Walk north into the bridge railing (z = 2.3): hero must stop cleanly inside the bridge.
	for i in 90:
		await physics_frame
		player.velocity = Vector3(0.0, player.velocity.y - 25.0 / 60.0, -5.0)
		player.move_and_slide()
	check(player.global_position.z >= 2.65, "Bridge railing stops hero cleanly without clipping (z=%.2f)" % player.global_position.z)

	# Upright depth in perspective top-down view: either the Sprite3D stands
	# upright (non-painted) or painted camera-facing sprites write upright DEPTH
	# so the hero never tilts backward through bridge railings, walls or trees.
	await process_frame
	await process_frame
	var sprite_hero := player.find_child("HeroSprite", true, false) as Sprite3D
	if sprite_hero != null:
		var up_dot := sprite_hero.global_basis.y.normalized().dot(Vector3.UP)
		var smat := sprite_hero.material_override as ShaderMaterial
		var depth_upright := smat != null and smat.shader != null and smat.shader.code.contains("DEPTH") and float(smat.get_shader_parameter("upright_depth")) >= 0.5
		check(up_dot > 0.99 or depth_upright, "Hero sprite prevents railing clipping via upright billboard or upright DEPTH (up_dot=%.3f, depth_upright=%s)" % [up_dot, str(depth_upright)])
	else:
		check(false, "HeroSprite node exists")

	# --- 2. Isometric cursor aiming accuracy -------------------------------------
	var base := WorldTerrain.snap(Vector3(4.0, 0.0, 4.0), 0.08)
	player.global_position = base
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	await frames(2)
	rig.call("set_target", player, true)
	await frames(10)
	await process_frame
	var cam := root.get_camera_3d()
	var wolf_spot := WorldTerrain.snap(base + Vector3(5.0, 0.0, -3.0), 0.05)
	var wolf: Node3D = director.call("_spawn_creature", "wolf", wolf_spot)
	wolf.set_physics_process(false)
	await frames(4)
	var expected_body := wolf.global_position + Vector3(0, 0.6 + float(wolf.get("radius")) * 0.6, 0)
	var cursor_at := cam.unproject_position(expected_body)
	var cursor_target: Vector3 = player.call("cursor_aim_point", cursor_at)
	var flat_err := Vector2(cursor_target.x - expected_body.x, cursor_target.z - expected_body.z).length()
	check(flat_err < 0.9, "Cursor over the enemy aims at its body (err=%.2f)" % flat_err)
	var hp_before: float = wolf.get("health")
	var aim_dir: Vector3 = player.call("_flat_toward", cursor_target)
	director.call("resolve_attack", player, 0, player.global_position, aim_dir, cursor_target)
	await frames(45)
	check(float(wolf.get("health")) < hp_before, "The shot hits the enemy under the cursor")
	wolf.queue_free()
	await frames(3)
	var pitch := rad_to_deg(asin(cam.global_basis.z.normalized().y))
	check(absf(pitch - float(rig.get("topdown_pitch_deg"))) < 1.5 and not rig.has_method("set_action_camera"), "One fixed isometric view, no camera modes (pitch %.1f°)" % pitch)

	# --- 3. Top-down WASD follows the screen, even with the mouse aiming -------
	player.set("mouse_look", true)
	player.set("_mouse_move_forward", Vector3.RIGHT) # mouse pointing East must not steer W
	var move_w: Vector3 = player.call("_get_move_direction", Vector2(0, -1))
	var move_s: Vector3 = player.call("_get_move_direction", Vector2(0, 1))
	var move_d: Vector3 = player.call("_get_move_direction", Vector2(1, 0))
	var expected_fwd: Vector3 = player.call("_get_camera_relative_direction", Vector2(0, -1))
	check(move_w.dot(expected_fwd) > 0.98, "Top-down W moves up the screen (camera-relative, dot=%.2f)" % move_w.dot(expected_fwd))
	check(move_s.dot(-expected_fwd) > 0.98, "Top-down S moves down the screen (dot=%.2f)" % move_s.dot(-expected_fwd))
	check(move_d.dot(expected_fwd.cross(Vector3.UP).normalized()) > 0.98, "Top-down D moves right on screen")
	player.set("mouse_look", false)

	# --- 4. Trail clarity & wayfinding ------------------------------------------
	var frontier := current_scene.get_node("Frontier")
	var routes: Array = frontier.call("map_routes")
	var has_curbs := frontier.get_node_or_null("TrailBorderStones") != null
	check(routes.size() >= 10 and has_curbs, "Frontier has connected routes (%d) and trail border stones" % routes.size())

	# --- 5. All trees & rocks destructible (Wilds + Village + attacks) ----------
	var wilds := get_first_node_in_group("wilds")
	check(wilds != null, "Wilds node exists")
	if wilds != null:
		var hmap: Dictionary = wilds.get("_harvestables")
		var wild_tree_key := ""
		var wild_rock_key := ""
		for k: String in hmap:
			var e: Dictionary = hmap[k]
			if wild_tree_key.is_empty() and str(e["resource"]) == "wood" and not bool(e["fallen"]) and e["collider"] != null:
				wild_tree_key = k
			elif wild_rock_key.is_empty() and str(e["resource"]) == "stone" and e["collider"] != null:
				wild_rock_key = k
		check(hmap.size() > 400 and not wild_tree_key.is_empty() and not wild_rock_key.is_empty(), "Wilds registers destructible trees & rocks (%d total)" % hmap.size())
		# Destroy a wild tree by harvesting until depleted.
		var tree_entry: Dictionary = hmap[wild_tree_key]
		var tree_pos: Vector3 = tree_entry["pos"]
		player.global_position = tree_pos + Vector3(0.9, 0.1, 0.0)
		var wood_before := int(director.get("stash")["wood"])
		var nearest: Dictionary = wilds.call("nearest_harvestable", player.global_position)
		check(str(nearest.get("key", "")) == wild_tree_key, "Wild tree detected as harvestable target")
		var max_h := int(tree_entry["max_hits"])
		for _s in max_h:
			wilds.rpc_id(1, "request_wild_harvest", wild_tree_key)
		await frames(3)
		check(bool(tree_entry["depleted"]) and int(director.get("stash")["wood"]) > wood_before, "Wild tree destroyed and granted wood (%d -> %d)" % [wood_before, int(director.get("stash")["wood"])])
		check(bool((tree_entry["collider"] as CollisionShape3D).disabled), "Destroyed wild tree disables its collider")
		# Destroy a wild boulder via melee weapon attack!
		var rock_entry: Dictionary = hmap[wild_rock_key]
		var rock_pos: Vector3 = rock_entry["pos"]
		player.set("class_id", "guardian")
		player.global_position = rock_pos + Vector3(0.0, 0.1, 1.1)
		var stone_before := int(director.get("stash")["stone"])
		var rock_hits := int(rock_entry["max_hits"])
		for _s in rock_hits:
			director.call("resolve_attack", player, 0, player.global_position, Vector3.FORWARD)
		await frames(3)
		check(bool(rock_entry["depleted"]) and int(director.get("stash")["stone"]) > stone_before, "Wild boulder shattered by melee attacks (%d -> %d stone)" % [stone_before, int(director.get("stash")["stone"])])
		player.set("class_id", "ranger")

	var village_trees := get_nodes_in_group("resource_nodes").filter(func(n: Node) -> bool: return str(n.name).begins_with("VillageTree_"))
	check(village_trees.size() >= 10, "Village perimeter trees are destructible resource nodes (%d)" % village_trees.size())

	# --- 7. Discreet reticle & elegant telegraphs -------------------------------
	var game_hud := current_scene.find_child("GameHud", true, false)
	var reticle: Control = game_hud.get("_reticle") if game_hud != null else null
	check(reticle != null and reticle.size.x <= 32.0, "Reticle is compact and discreet (%.0f px)" % (reticle.size.x if reticle != null else -1.0))
	var Telegraph = preload("res://scripts/combat/telegraph.gd")
	var tg := Telegraph.spawn(current_scene, "cone", base, 0.0, {"range": 3.0, "angle": 90.0}, 0.8)
	var tg_mat: ShaderMaterial = tg.get("_material")
	var has_elegant := tg_mat != null and tg_mat.shader != null and tg_mat.shader.code.contains("crest_color") and tg_mat.shader.code.contains("inner_etch")
	check(has_elegant, "Telegraph shader compiles with anti-aliased subtle wash & timing crest")
	tg.queue_free()

	# --- 8. Smarter Enemy AI (aggro memory, pack alert, steering, attack pick) --
	player.global_position = WorldTerrain.snap(Vector3(0.0, 0.0, 3.0), 0.08)
	player.velocity = Vector3(5.0, 0.0, 0.0)
	player.reset_physics_interpolation()
	var w1: Node3D = director.call("_spawn_creature", "wolf", WorldTerrain.snap(Vector3(0.0, 0.0, 20.5), 0.08))
	var w2: Node3D = director.call("_spawn_creature", "wolf", WorldTerrain.snap(Vector3(2.8, 0.0, 20.5), 0.08))
	await frames(4)
	w1.call("take_damage", 5.0, player)
	await frames(24) # past retarget interval (0.22s): both wolves must remember player despite > 14m aggro
	check(w1.get("_target_player") == player and w2.get("_target_player") == player, "Sniped wolf remembers attacker beyond aggro range and alerts nearby packmate")
	# Smart attack selection: at 3.8 m (> 2.3 bite, <= 4.6 lunge), wolf picks lunge immediately.
	w1.set("_attack_index", 0)
	var picked: Dictionary = w1.call("_choose_attack", 3.8)
	check(bool(picked.get("lunge", false)), "Wolf opportunistically selects lunge at 3.8 m instead of waiting for melee range")
	# Predictive aim leads a horizontally moving player.
	var raw_to := player.global_position - w1.global_position
	raw_to.y = 0.0
	var lead_vec: Vector3 = w1.call("_aim_vector_for_attack", picked, raw_to)
	check(lead_vec.x > raw_to.x + 0.5, "Predictive aim leads moving hero (raw_x=%.2f -> lead_x=%.2f)" % [raw_to.x, lead_vec.x])
	# Obstacle steering around a blocking wall.
	var obstacle := StaticBody3D.new()
	var ocol := CollisionShape3D.new()
	var obox := BoxShape3D.new()
	obox.size = Vector3(2.2, 2.2, 0.5)
	ocol.shape = obox
	obstacle.add_child(ocol)
	current_scene.add_child(obstacle)
	obstacle.global_position = w1.global_position + Vector3(0.0, 1.1, -1.4)
	await frames(3)
	var steered: Vector3 = w1.call("_steer_around_obstacles", Vector3.FORWARD)
	check(absf(steered.x) > 0.35, "Enemy actively steers laterally around blocking obstacles (%s)" % steered)
	obstacle.queue_free()
	w1.queue_free()
	w2.queue_free()
	player.velocity = Vector3.ZERO
	player.set_physics_process(true)

extends SceneTree
## Build mode camera: B eases the view into a high site view from any tilt
## (even the lowest, near the shoulder), the 3rd-person camera steps aside, and
## leaving the mode gives the player's own view back.
##   godot --headless --path . --script res://tests/build_view_smoke.gd
## With a window it also saves pictures (low view, site view at night in the
## woods, both screen sizes) to the folder after `--`.

const WorldTerrain = preload("res://scripts/world/world_terrain.gd")

var failures := 0
var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else ""
	await process_frame
	create_timer(60.0).timeout.connect(func(): push_error("Build view timeout"); quit(1))
	await run_checks()
	print("BUILD VIEW ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)


func check(ok: bool, label: String) -> void:
	print("  OK  " if ok else "  FAIL  ", label)
	if not ok:
		failures += 1


func seconds(value: float) -> void:
	await create_timer(value).timeout


func picture(label: String) -> void:
	if _out.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(label + ".png"))


func camera_pitch(cam: Camera3D) -> float:
	var fwd := -cam.global_basis.z
	return rad_to_deg(asin(-fwd.y))


func run_checks() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("ecos-buildview-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Obra"
	hud.port_input.text = "57493"
	hud.start_host()
	for i in 12:
		await physics_frame
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var rig := current_scene.get_node("CameraRig")
	var cam := rig.get_node("Camera3D") as Camera3D
	rig.set("capture_mouse_topdown", false)
	# In the woods, at night, with the view at its lowest tilt.
	var tree := current_scene.get_node_or_null("StarterClearing/Woodland/Harvest_Tree_00") as Node3D
	var spot := WorldTerrain.snap((tree.global_position if tree != null else Vector3(4, 0, 4)) + Vector3(2.5, 0, 2.5), 0.08)
	player.global_position = spot
	player.velocity = Vector3.ZERO
	player.call("reset_physics_interpolation")
	director.call("_enter_phase", "night")
	var low: float = (rig.get("topdown_tilt_range") as Vector2).x
	rig.set("_tilt_deg", low)
	rig.set("_user_zoom", 30.0)
	rig.call("set_target", player, true)
	await seconds(1.2)
	var own_pitch := camera_pitch(cam)
	check(own_pitch < 30.0, "Starts from the lowest view (%.1f°)" % own_pitch)
	await picture("build_before")

	var build := get_first_node_in_group("build_mode")
	build.call("set_active", true)
	check(bool(build.get("active")) and bool(player.get("building")), "B opens the build mode")
	await seconds(1.2)
	var site_pitch := camera_pitch(cam)
	check(site_pitch > 60.0, "The build mode eases into a high site view (%.1f°)" % site_pitch)
	check(is_equal_approx(float(rig.get("_tilt_deg")), low) and is_equal_approx(float(rig.get("_user_zoom")), 30.0), "The player's own tilt and zoom stay untouched")
	# The whole build reach fits on screen around the hero.
	var size := root.get_visible_rect().size
	var reach := 7.0
	var bar := ((build as Control).get_child(0) as Control).get_global_rect()
	check(bar.size.y > 60.0 and bar.size.y < 200.0, "The build bar is compact (%.0f px tall)" % bar.size.y)
	var fits := true
	var covered := 0
	for angle in range(0, 360, 15):
		var edge: Vector3 = player.global_position + Vector3(cos(deg_to_rad(angle)), 0, sin(deg_to_rad(angle))) * reach
		var at := cam.unproject_position(edge)
		if cam.is_position_behind(edge) or at.x < 0 or at.y < 0 or at.x > size.x or at.y > size.y:
			fits = false
		if bar.has_point(at):
			covered += 1
	check(fits, "The 7 m build reach is on screen")
	check(covered <= 2, "The build bar covers at most a sliver of the reach (%d of 24 points, bar %s)" % [covered, bar])
	check(not bar.has_point(cam.unproject_position(player.global_position)), "The bar never covers the hero")
	var hero_at := cam.unproject_position(player.global_position)
	check(hero_at.y < size.y * 0.5, "The hero sits above the middle, clear of the build bar (%.0f of %.0f)" % [hero_at.y, size.y])
	await picture("build_site_view")
	build.call("set_active", false)
	await seconds(1.4)
	check(absf(camera_pitch(cam) - own_pitch) < 1.0, "Leaving the build mode gives the old view back (%.1f°)" % camera_pitch(cam))

	# The 3rd-person camera steps aside while building and comes back after.
	rig.call("set_action_camera", true)
	await seconds(0.3)
	build.call("set_active", true)
	await seconds(0.2)
	check(not bool(rig.get("action_camera")), "Building switches the shoulder camera to the site view")
	build.call("set_active", false)
	await seconds(0.2)
	check(bool(rig.get("action_camera")), "Leaving the build mode returns to the shoulder camera")
	rig.call("set_action_camera", false)

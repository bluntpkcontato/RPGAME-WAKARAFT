extends SceneTree
## Walks the camera through fixed spots of the map and saves a picture of
## each, HUD hidden, to compare the world before and after art passes.
##   godot --path . --script tests/world_tour.gd -- <out_dir> [night]
## Also prints the frame time of each spot (rough GPU cost check).

const SPOTS := {
	"01_camp": Vector3(-1, 0.05, 6),
	"02_bridge": Vector3(-41, 0.05, 6),
	"03_river_south": Vector3(-41, 0.05, -40),
	"04_grove": Vector3(12, 0.05, 30),
	"05_mine_road": Vector3(30, 0.05, -40),
	"06_orchard": Vector3(-100, 0.05, 10),
	"07_pond": Vector3(96, 0.05, 50),
	"08_lookout": Vector3(96, 0.05, -86),
	"09_ruins": Vector3(22, 0.05, 100),
	"10_wild_west": Vector3(-80, 0.05, -30),
	"11_wild_east": Vector3(75, 0.05, -20),
	"12_wild_north": Vector3(-40, 0.05, 70),
	"13_wild_south": Vector3(-60, 0.05, -110),
	"14_wild_far": Vector3(130, 0.05, 20),
	"15_village_hill": Vector3(-172, 0.05, 4),
	"16_wind_spire": Vector3(-138, 0.05, -74),
}

var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("world_tour")
	var night := args.size() > 1 and args[1] == "night"
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Runa"
	hud.port_input.text = "57462"
	hud.start_host()
	await _frames(12)
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	var player := current_scene.get_node("Players/1") as Node3D
	current_scene.get_node("Interface").set("visible", false)
	for layer in current_scene.get_node("Interface").get_children():
		layer.set("visible", false)
	if night:
		director.set("phase", "night")
		director.set("phase_time", director.get("phase_length") * 0.5)
	else:
		director.set("phase_time", director.get("phase_length") * 0.4)
	# No fights in the pictures.
	director.set("running", true)
	DirAccess.make_dir_recursive_absolute(_out)
	var times := []
	var spots := SPOTS.duplicate()
	# "places" visits the little wild places instead (where they ended up).
	if args.size() > 2 and args[2] == "places":
		spots.clear()
		var wilds := current_scene.get_node("Frontier/Wilds")
		for entry: Array in wilds.get("places"):
			var at: Vector3 = entry[1]
			spots["p%02d_%s" % [spots.size(), entry[0]]] = at + Vector3(2.5, 0.05, 4.0)
	for spot: String in spots:
		player.global_position = WorldTerrain.snap(spots[spot], 0.08)
		(player as CharacterBody3D).velocity = Vector3.ZERO
		player.call("reset_physics_interpolation")
		current_scene.get_node("CameraRig").call("set_target", player, true)
		for enemy: Node in director.call("get_enemies"):
			enemy.queue_free()
		await _frames(50)
		var start := Time.get_ticks_usec()
		await _frames(30)
		var ms := float(Time.get_ticks_usec() - start) / 30000.0
		times.append(ms)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_out.path_join(spot + ".png"))
		print("  %s  %.1f ms/frame" % [spot, ms])
	var total := 0.0
	for t: float in times:
		total += t
	print("WORLD TOUR DONE -> %s  (mean %.1f ms/frame)" % [_out, total / times.size()])
	quit(0)


func _frames(count: int) -> void:
	for i in count:
		await process_frame

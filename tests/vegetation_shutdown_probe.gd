extends SceneTree

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := args[0] if args.size() > 0 else "empty"
	if mode == "asset":
		var library = load("res://scripts/world/stylized_nature.gd")
		var mesh = library.mesh("CommonTree_1", 4.0)
		print(mesh.get_surface_count())
		mesh = null
		library._cache.clear()
	if mode == "world":
		change_scene_to_file("res://scenes/world/main.tscn")
		await scene_changed
		await process_frame
		current_scene.queue_free()
		await process_frame
		await process_frame
	print("PROBE ", mode, " DONE")
	if mode == "unregister":
		TranslationServer.remove_translation(root.get_node("GameLocale").get("_translation"))
	quit(0)

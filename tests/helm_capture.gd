extends SceneTree
## Janela real: herói com o elmo e as ombreiras de dragão, parado, andando e atacando.
##   godot --path . --resolution 1280x720 --script res://tests/helm_capture.gd -- <pasta>


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else OS.get_user_data_dir()
	var armor_set: String = args[1] if args.size() > 1 else "dragao"
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("ecos-elmo-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.port_input.text = "57548"
	hud.call("_on_continue_pressed")
	await create_timer(1.0).timeout
	var sel: Control = hud.hero_select
	sel.name_input.text = "Torvin"
	sel.name_input.text_changed.emit("Torvin")
	sel.call("select_hero", "guardian")
	await create_timer(0.6).timeout
	var preview: Node = _find_visual(sel)
	if preview:
		var papp: Dictionary = preview.get("appearance").duplicate()
		papp["helm"] = armor_set
		for f: String in ["top", "bottom", "gloves", "feet"]:
			papp[f] = armor_set
		preview.call("apply_appearance", papp)
		await create_timer(0.5).timeout
		await _save(out, "elmo_criador")
	else:
		print("SEM PREVIA NO CRIADOR")
	hud.start_host()
	for i in 40:
		await physics_frame
	var player: Node3D = current_scene.get_node("Players/1")
	var visual: Node = _find_visual(player)
	if visual == null:
		print("SEM VISUAL")
		quit(1)
		return
	var app: Dictionary = visual.get("appearance").duplicate()
	app["helm"] = armor_set
	for f: String in ["top", "bottom", "gloves", "feet"]:
		app[f] = armor_set
	visual.call("apply_appearance", app)
	var helm: Node = visual.find_child("helm__" + armor_set, true, false)
	print("ELMO ", helm != null, " VISIVEL ", helm.is_visible_in_tree() if helm else false)
	var cam_rig: Node = current_scene.get_node("CameraRig")
	cam_rig.set("_user_zoom", 3.0)
	await create_timer(2.0).timeout
	await _save(out, "elmo_parado")
	for action: String in ["move_back", "move_right", "move_forward"]:
		Input.action_press(action)
		for i in 2:
			await create_timer(0.3).timeout
			await _save(out, "elmo_%s_%d" % [action, i])
		Input.action_release(action)
		await create_timer(0.3).timeout
	Input.action_press("move_back")
	await create_timer(0.15).timeout
	Input.action_release("move_back")
	await create_timer(0.4).timeout
	if InputMap.has_action("attack"):
		Input.action_press("attack")
		await create_timer(0.12).timeout
		Input.action_release("attack")
		await create_timer(0.1).timeout
		await _save(out, "elmo_ataque")
	quit(0)


func _find_visual(node: Node) -> Node:
	if node.has_method("apply_appearance") and node.get("appearance") is Dictionary:
		return node
	for c in node.get_children():
		var r := _find_visual(c)
		if r:
			return r
	return null


func _save(out: String, label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(label + ".png"))
	print("SHOT ", label)

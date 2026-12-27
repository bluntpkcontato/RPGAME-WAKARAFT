extends SceneTree
## Lugar e foto de quem entrega os sets de classe (precisa de janela). Diz se o ponto está livre
## e, se não, o ponto livre mais perto.
##   godot --path . --script res://tests/set_givers_capture.gd -- <pasta> <porta> contato,contato [x,z,yaw]

const M = preload("res://scripts/game/masteries.gd")

var p: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(110).timeout.connect(func() -> void: quit(2))
	var args := OS.get_cmdline_user_args()
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	await process_frame
	root.get_node("NetworkManager").host_game(int(args[1]), "Viajante", {"class": "druid"})
	await create_timer(0.5).timeout
	p = current_scene.get_node("Players/1")
	d.progress[1]["xp"] = 9000000
	for contact: String in args[2].split(","):
		var npc := _person(contact)
		if npc == null:
			print("SEM NPC ", contact)
			continue
		p.global_position = npc.global_position + Vector3(0, 0.2, 3)
		await create_timer(1.6).timeout
		if args.size() > 3:      # experimenta outro ponto sem mudar os dados
			var spot := args[3].split_floats(",")
			npc.global_position = WorldTerrain.snap(Vector3(spot[0], 0, spot[1]), 0.03)
			npc.rotation.y = spot[2]
			npc.set("rest_yaw", spot[2])
		var here := npc.global_position
		print(contact, " em ", here, " livre: ", _free(npc, here), " frente: ", _free(npc, here - npc.global_basis.z * 1.8))
		if not _free(npc, here):
			_nearest(npc, here)
		p.global_position = here - npc.global_basis.z * 3.0 + Vector3(0, 0.2, 0)
		await create_timer(1.8).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/npc_%s.png" % [args[0], contact])
	quit()


func _nearest(npc: Node3D, here: Vector3) -> void:
	for ring in range(1, 16):
		for i in 16:
			var at := here + Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * ring * 0.5
			at.y = WorldTerrain.height_at(at.x, at.z) + 0.03
			if _free(npc, at):
				print("  livre em ", at)
				return


func _free(npc: Node3D, at: Vector3) -> bool:
	var shape := SphereShape3D.new()
	shape.radius = 0.75
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform.origin = at + Vector3(0, 1.15, 0)
	for hit: Dictionary in npc.get_world_3d().direct_space_state.intersect_shape(query):
		if not hit["collider"] is CharacterBody3D and not npc.is_ancestor_of(hit["collider"]):
			return false
	return true


func _person(contact: String) -> Node3D:
	for node: Node in get_nodes_in_group("journal_contacts"):
		if node.get_meta("contact", "") == contact:
			return node
	return null

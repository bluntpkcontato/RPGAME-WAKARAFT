extends SceneTree
## Fotos dos mestres de classe, da conversa, da encomenda e do diário (precisa de janela).
##   godot --path . --script res://tests/masteries_capture.gd -- <pasta de saída> guardian|arcanist|ranger

const M = preload("res://scripts/game/masteries.gd")

var out := ""
var d: Variant
var q: Variant
var p: Variant


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(100).timeout.connect(func() -> void: quit(2))
	var args := OS.get_cmdline_user_args()
	out = args[0]
	var class_id: String = args[1]
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	d = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	await process_frame
	root.get_node("NetworkManager").host_game(47620 + ["guardian", "arcanist", "ranger"].find(class_id), "Viajante", {"class": class_id})
	await create_timer(0.5).timeout
	p = current_scene.get_node("Players/1")
	q = d.quests
	var journal: Variant = current_scene.find_child("QuestJournal", true, false)
	d.progress[1]["xp"] = 9000000
	d.stash["gold"] = 90
	var master := "master_" + class_id
	var npc := _person(master)
	for other: String in M.MASTERS:
		_stand(_person(other), 2.8)
		await create_timer(2.0).timeout
		await _shot(other)
	var free := true
	var shape := SphereShape3D.new()
	shape.radius = 0.35
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform.origin = npc.global_position + Vector3(0, 1.0, 0)
	for hit: Dictionary in npc.get_world_3d().direct_space_state.intersect_shape(query):
		if not hit["collider"] is CharacterBody3D and not npc.is_ancestor_of(hit["collider"]):
			free = false
			print("ENCOSTA EM ", hit["collider"].get_path())
	print(class_id, " lugar livre: ", free)
	_stand(npc, 1.6)
	p._open_menu(npc, npc.interaction_info(p))
	await create_timer(2.5).timeout
	await _shot(class_id + "_conversa")
	var id: String = M.quests_of(master)[0]
	q.rpc_id(1, "request_journal", "accept", id, master)
	journal.close()
	for goal: Dictionary in M.QUESTS[id]["goals"]:
		if goal["type"] != "fetch":
			continue
		var seller := _person(goal["from"])
		_stand(seller, 1.6)
		await create_timer(1.5).timeout
		p._open_menu(seller, seller.interaction_info(p))
		await create_timer(2.5).timeout
		await _shot(class_id + "_encomenda")
		journal.close()
	journal.open_for(p)
	await create_timer(0.8).timeout
	await _shot(class_id + "_diario")
	quit()


func _person(contact: String) -> Node3D:
	for node: Node in get_nodes_in_group("journal_contacts"):
		if node.get_meta("contact", "") == contact:
			return node
	return null


func _stand(npc: Node3D, far: float) -> void:
	p.global_position = npc.global_position - npc.global_basis.z * far + Vector3(0, 0.1, 0)


func _shot(title: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, title])

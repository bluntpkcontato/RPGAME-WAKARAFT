extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	create_timer(90).timeout.connect(func(): quit(2))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Variant = current_scene.get_node("GameDirector")
	director.autosave = false
	director.character_save_enabled = false
	await process_frame
	root.get_node("NetworkManager").host_game(47584, "Services", {"class": "guardian", "appearance": preload("res://scripts/player/hero_appearance.gd").defaults()})
	await create_timer(1.0).timeout
	var p: Variant = current_scene.get_node("Players/1")
	var journal: Variant = current_scene.find_child("QuestJournal", true, false)
	var passed := 0
	var total := 0
	for npc in get_nodes_in_group("village_npcs"):
		if npc.get("role") not in ["blacksmith", "merchant", "keeper"]:
			continue
		p.global_position = npc.global_position + Vector3(0, 0.1, -1.9).rotated(Vector3.UP, npc.rest_yaw)   # pela frente: balcão e estrado
		p.velocity = Vector3.ZERO
		await create_timer(0.35).timeout
		p._update_interaction(0.016, false)
		var ok: bool = p._interact_target == npc
		if ok:
			p._run_interaction(0.4)
			var chest: Variant = current_scene.find_child("ChestMenu", true, false)
			if npc.role == "keeper":
				ok = chest.active and not journal.active and director.chest.near(p.global_position)
				chest.close()
				ok = ok and not p.building
			else:
				ok = journal.active and journal._source == npc.get_meta("contact")
				var smith: bool = npc.role == "blacksmith"
				ok = ok and director.near_craft_station(p.global_position, "smith" if smith else "alchemy")
				if smith:
					ok = ok and director._near_smith_or_mage(p.global_position)
				var found := false
				for btn in journal._list.get_children():
					if btn is Button and btn.text.begins_with("Forjar" if smith else "Poções"):
						found = true
				ok = ok and found
			journal.close()
		print("PASS " if ok else "FAIL ", npc.get_path(), " ", p.global_position, " ", p._interact_target)
		passed += int(ok)
		total += 1
	print("SERVICES ", passed, "/", total)
	quit(0 if passed == total and total >= 9 else 1)

extends SceneTree
## Rumores: sorteados, sem repetir em seguida, ligados ao estado das missões.
##   godot --headless --path . --script res://tests/rumors_smoke.gd
##   com janela e "-- <pasta>" também tira uma foto.

const Rumors = preload("res://scripts/game/rumors.gd")
var fails := 0


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	print("  ok  " if ok else "FAIL  ", label)
	fails += int(not ok)


func _run() -> void:
	create_timer(75).timeout.connect(func() -> void: quit(2))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	await process_frame
	check(root.get_node("NetworkManager").host_game(47741, "Rumores", {"class": "guardian"}) == OK, "mundo aberto")
	await create_timer(0.8).timeout
	var p: Variant = current_scene.get_node("Players/1")
	var q: Variant = d.quests

	for rumor: Dictionary in Rumors.POOL:
		var about := str(rumor.get("quest", ""))
		if not about.is_empty() and q.stage_of(about, d, 1) == -1 and not about.begins_with("arc_") and not about.begins_with("ranger_") and about != "guard_dual":
			check(false, "rumor aponta para missão que não existe: " + about)
		var text := str(rumor.get("text", ""))
		if not rumor.has("clue") and text.split(" / ").size() != 2:
			check(false, "rumor sem par PT / EN: " + text)

	var heard: Array = []
	var seen := {}
	var repeats := 0
	var last := -1
	for i in 120:
		var r: Dictionary = Rumors.pick(d, 1, "merchant", heard)
		repeats += int(r.key == last)
		last = r.key
		seen[r.key] = true
	check(seen.size() >= 15 and repeats == 0, "variedade: %d rumores diferentes, %d repetições seguidas" % [seen.size(), repeats])

	var about := func(source: String) -> Array:
		return Rumors.eligible(d, 1, source).map(func(r: Dictionary) -> String: return r.quest)
	check("axle" in about.call("merchant") and not "axle" in about.call("blacksmith"), "oferta do eixo, menos na boca do Bruno")
	check(not "stripes" in about.call("merchant") and not "mage1" in about.call("merchant"), "não adianta atos futuros")
	q.side_quest_stage["axle"] = 1
	var doing: Array = Rumors.eligible(d, 1, "merchant").filter(func(r: Dictionary) -> bool: return r.quest == "axle")
	check(doing.size() == 1 and doing[0].text.begins_with("Couro bom"), "rumor muda quando a missão está em andamento")
	q.side_quest_stage.erase("axle")

	# Ouvir na conversa anota a pista no diário.
	var merchant: Node3D
	for node: Node3D in get_nodes_in_group("journal_contacts"):
		if node.get_meta("contact", "") == "merchant":
			merchant = node
	var j: Variant = current_scene.find_child("QuestJournal", true, false)
	p.global_position = merchant.global_position + Vector3(0, 0.1, 1.6)
	await create_timer(0.3).timeout
	j.talk(p, merchant, {"kind": "merchant"})
	await create_timer(0.3).timeout
	var noted := false
	for i in 30:
		j._hear_rumor()
		await process_frame
		var id := str(j._rumor.quest)
		if not id.is_empty() and q.stage_of(id, d, 1) == 0:
			noted = q.discovered.has(id)
			break
	check(noted, "missão ouvida em rumor entra no diário: " + str(j._rumor.get("quest", "")))
	if not OS.get_cmdline_user_args().is_empty():
		await create_timer(1.5).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0] + "/rumor.png")
	j.close()

	print("RUMORS SMOKE: ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(mini(fails, 1))

extends SceneTree
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool, label: String) -> void:
	print("PASS " if value else "FAIL ", label)
	if not value:
		failures += 1

func _run() -> void:
	create_timer(105).timeout.connect(func(): quit(2))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	await process_frame
	check(root.get_node("NetworkManager").host_game(47519, "JournalQA", {"class": "guardian"}) == OK, "host")
	await physics_frame
	await process_frame
	var p: Variant = current_scene.get_node("Players/1")
	var q: Variant = d.quests
	var journal: Variant = current_scene.find_child("QuestJournal", true, false)
	var smith: Variant = current_scene.find_child("Npc_blacksmith", true, false)
	var mage: Variant = current_scene.find_child("Mage", true, false)
	var resident: Variant = null
	for node in get_nodes_in_group("interactable"):
		if node.get_script() == preload("res://scripts/world/route_villager.gd") and node.display_name.begins_with("Mira"):
			resident = node
			break
	check(resident != null, "caravan hand")
	p.global_position = resident.global_position + Vector3.LEFT * 1.6
	var start: Vector3 = resident.global_position
	resident._wait = 0
	resident._goal = 1
	for i in 40:
		resident._physics_process(0.025)
	var travel: Vector3 = resident.global_position - start
	check(travel.length() > 0.45 and resident._visual._model.global_basis.z.normalized().dot(travel.normalized()) > 0.7, "resident faces stride")
	p.global_position = resident.global_position + Vector3.LEFT
	p._open_menu(resident, resident.interaction_info(p))
	start = resident.global_position
	for i in 15:
		resident._physics_process(0.025)
	check(resident.global_position == start and resident.activity == "talk" and resident._visual.ground_speed == 0.0, "conversation stops resident")
	journal.close()
	resident._physics_process(0.1)
	check(resident.activity == "walk", "route resumed")
	check(not q.known("echo", d), "secret hidden")
	q.request_journal("accept", "axle", "blacksmith")
	check(q.side_quest_stage.is_empty(), "remote request rejected")
	p.global_position = smith.global_position + Vector3.RIGHT * 1.35
	p._open_menu(smith, smith.interaction_info(p))
	await process_frame
	check(journal.active and q.known("axle", d) and q.side_quest_stage.is_empty(), "dialogue reveals without accepting")
	check(smith.activity == "talk", "smith pauses work")
	var model: Variant = smith.get_node("Model")
	check(model._morph.material_overlay != null and is_equal_approx(model._model.scale.y * model._morph.get_aabb().size.y, 2.04), "outline and normalized size")
	journal._select("axle")
	journal._detail.get_child(-1).pressed.emit()
	check(q.side_quest_stage.get("axle") == 1 and journal._tracked() == "axle", "accept and track")
	journal._service("smith_menu")
	var shop: Variant = current_scene.find_child("SmithMenu", true, false)
	check(shop.active and not journal.active, "smith service")
	shop.close()
	d.stash["hide"] = 2
	d.stash["plank"] = 2
	d.rpc_id(1, "request_craft", "tanned_leather")
	check(q.tanned and q.stage_of("axle", d) == 2, "real craft enables turn in")
	await create_timer(0.32).timeout
	check(not journal.tracker.is_empty() and smith.activity != "talk", "tracker and resume")
	q.request_journal("deliver", "axle", "blacksmith")
	var gold: int = d.stash.gold
	q.request_journal("deliver", "axle", "blacksmith")
	check(q.reputation() == 1 and d.stash.gold == gold and q.contact_ids("blacksmith").has("stripes"), "single payout and reputation gate")
	d.gear[1].append("voltaic_hammer")
	p.downed = true
	p._process(0.01)
	p.downed = false
	p._process(0.01)
	check(d.progress[1].get("worn_weapon") == "voltaic_hammer", "equipped weapon wear")
	q.request_journal("repair", "", "blacksmith")
	q.request_journal("repair", "", "blacksmith")
	check(d.stash.gold == gold - 5 and not d.progress[1].has("worn_weapon"), "repair charged once")
	q.request_journal("accept", "stripes", "blacksmith")
	q.request_journal("abandon", "stripes")
	check(q.stage_of("stripes", d) == 0, "abandon and reopen")
	q.request_journal("accept", "stripes", "blacksmith")
	q.on_kill("tiger")
	check(q.stage_of("stripes", d) == 2, "hunt objective")
	p.global_position = mage.global_position + Vector3.RIGHT
	p._open_menu(mage, mage.interaction_info(p))
	check(journal.active and q.mage_stage == 0, "mage gives choice")
	journal._select("mage0")
	journal._detail.get_child(-1).pressed.emit()
	check(q.mage_stage == 1, "mage quest")
	journal._service("upgrade_menu")
	var upgrades: Variant = current_scene.find_child("UpgradeMenu", true, false)
	check(upgrades.active, "enchant service")
	upgrades.close()
	var key: Variant = current_scene.find_child("SigridLostKey", true, false)
	p.global_position = key.global_position
	key.request_search()
	check(q.side_quest_stage.get("ridge_scout") == 2, "find key before meeting scout")
	for i in 3:
		var spot: Variant = current_scene.find_child("CourierClue%d" % i, true, false)
		check(spot != null, "clue %d in world" % i)
		if spot == null:
			continue
		p.global_position = spot.global_position
		if i == 2:
			d.phase = "day"
			spot.request_search()
			check(q.mystery == 2, "daytime lock")
			d.phase = "night"
		spot.request_search()
		check(q.mystery == i + 1, "investigation step %d" % i)
	d.save_path = "user://journal_test_%d.save" % Time.get_ticks_usec()
	check(d.save_world() == OK, "write isolated world")
	var disk := preload("res://scripts/game/world_save.gd").read(d.save_path)
	check(not disk.is_empty() and disk.characters.values()[0].progress.get("tracked_quest") == "mage0", "tracking on disk")
	var saved: Dictionary = disk.quests
	DirAccess.remove_absolute(ProjectSettings.globalize_path(d.save_path))
	q.restore({})
	q.restore(saved)
	check(q.mystery == 3 and q.known("echo", d) and q.reputation() == 1 and q.mage_stage == 1, "restore progress")
	p.global_position = mage.global_position + Vector3.RIGHT
	q.request_journal("deliver", "echo", "mage")
	check(q.stage_of("echo", d) == 3, "artifact delivered")
	d.phase = "day"
	var hud: Variant = current_scene.find_child("GameHud", true, false)
	var key_event := InputEventKey.new()
	key_event.physical_keycode = KEY_L
	key_event.pressed = true
	hud._input(key_event)
	check(journal.active and journal._ids().has("mage0"), "journal shortcut and active tab")
	journal._switch(2)
	check(journal._ids().has("echo"), "completed tab")
	journal.close()
	hud.set_menu_open(true)
	hud._open_journal()
	check(journal.active and not paused, "pause menu")
	journal.close()
	print("JOURNAL_WORLD ", failures)
	quit(0 if failures == 0 else 1)

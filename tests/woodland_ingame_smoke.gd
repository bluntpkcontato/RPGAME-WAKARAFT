extends SceneTree
## Uses the real world, but disables autosave and does not modify character data.
var failed := 0
var folder := ""

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	folder = args[0] if not args.is_empty() else ""
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("woodland-ui-%d.save" % OS.get_process_id()))
	var front: Variant = current_scene.get_node("Interface/MultiplayerHud")
	front.name_input.text = "UX Test"
	front.port_input.text = "57688" if "populate" in args else "57687"
	front.start_host()
	await frames(18)
	var hero := current_scene.get_node_or_null("Players/1") as Node3D
	check(hero != null, "host player spawned")
	if hero == null:
		quit(1)
		return
	if "populate" in args:
		# Exercise full gear/skill lists without persisting anything to the player's save.
		director.call("_grant_gm_account", 1)
		await frames(4)
	var hud := current_scene.get_node("Interface/GameHud")
	hud.call("set_menu_open", true)
	await frames(5)
	check(paused, "solo pause works")
	verify_panel(hud.get("_menu"), "pause")
	await shot("woodland_pause")
	hud.call("_select_menu_tab", 1)
	await frames(4)
	check(hud.get("_settings_panel").visible, "pause options")
	await shot("woodland_pause_options")
	for i in range(2, 5):
		(hud.get("_menu_tabs").get_child(i) as Button).pressed.emit()
		await frames(3)
		verify_panel(hud.get("_menu"), "pause_tab_%d" % i)
	(hud.get("_menu_tabs").get_child(0) as Button).pressed.emit()
	(hud.find_child("ResumeGameButton", true, false) as Button).pressed.emit()
	check(not paused, "resume works")
	var inventory := hud.get_node("Inventory") as Control
	inventory.call("open_for", hero, director)
	await frames(5)
	check(inventory.visible, "inventory open")
	verify_first_panel(inventory, "inventory")
	await shot("woodland_inventory")
	var slots: Dictionary = inventory.get("_slots")
	for slot in slots:
		(slots[slot]["worn"] as Button).pressed.emit()
		check(inventory.get("_open_slot") == slot, "inventory slot " + slot)
	inventory.call("close_inventory")
	check(not inventory.visible, "inventory close")
	var talents := hud.get_node("Talents") as Control
	talents.call("open_for", hero, director)
	await frames(4)
	check(talents.visible, "talents open")
	verify_panel(talents.get("_window"), "talents")
	await shot("woodland_talents")
	for i in [1, 2, 0]:
		(talents.get("_tabs").get_child(i) as Button).pressed.emit()
		await frames(4)
		verify_panel(talents.get("_window"), "talents_tab_%d" % i)
		await shot("woodland_talents_tab_%d" % i)
	talents.call("close_window")
	var journal := hud.get_node("QuestJournal") as Control
	journal.call("open_for", hero)
	await frames(4)
	check(journal.visible, "journal open")
	verify_panel(journal.get("_window"), "journal")
	await shot("woodland_journal")
	journal.call("close")
	for name: String in ["CraftMenu", "SmithMenu", "UpgradeMenu", "ElfShopMenu", "QuestBoard"]:
		var menu: Control = hud.get_node(name)
		if name == "CraftMenu":
			var station := get_first_node_in_group("npc_station") as Node3D
			if station != null:
				hero.global_position = station.global_position + Vector3(0.8, 0, 0)
		elif name == "ElfShopMenu":
			var elf := get_first_node_in_group("traveling_elf") as Node3D
			if elf != null:
				hero.global_position = elf.global_position + Vector3(0.8, 0, 0)
		menu.call("open_for", hero)
		await frames(5)
		check(menu.visible, name + " opens")
		verify_first_panel(menu, name)
		await shot("layout_" + name)
		if name == "ElfShopMenu":
			(menu.get("_tab_sell") as Button).pressed.emit()
			await frames(3)
			check(menu.get("_mode") == "sell", "shop sell tab")
			verify_first_panel(menu, "Shop sell")
		if menu.has_method("close"):
			menu.call("close")
		else:
			menu.call("set_open", false)
		check(not menu.visible, name + " closes")
	var loot: Node = director.get("loot")
	loot.call("begin")
	loot.call("add_item", "health_potion", 3)
	loot.call("end", hero.global_position + Vector3(0.5, 0, 0))
	await frames(4)
	var loot_menu: Control = hud.get_node("LootMenu")
	var bags: Dictionary = loot.get("_nodes")
	check(not bags.is_empty(), "loot spawned")
	if not bags.is_empty():
		loot_menu.call("open_for", hero, bags.values()[0])
		await frames(3)
		check(loot_menu.visible, "LootMenu opens")
		verify_first_panel(loot_menu, "LootMenu")
		await shot("layout_LootMenu")
		loot_menu.call("close")
		check(not loot_menu.visible, "LootMenu closes")
	var map: Control = hud.get("_world_map")
	map.call("open_for", hero, director)
	await frames(4)
	check(map.visible and map.get_viewport_rect().grow(2).encloses(map.get_global_rect()), "world map opens and fits viewport")
	await shot("layout_WorldMap")
	map.call("close_map")
	check(not map.visible, "world map closes")
	var travel: Control = get_first_node_in_group("fast_travel_menu")
	travel.call("open_for", "")
	await frames(4)
	check(travel.visible, "fast travel opens")
	verify_panel(travel.get("panel"), "fast travel")
	var travel_panel: Control = travel.get("panel")
	check(travel_panel.get_global_rect().get_center().distance_to(travel.get_viewport_rect().get_center()) < 3.0, "fast travel centered")
	await shot("layout_FastTravel")
	travel.call("close_menu")
	check(not travel.visible, "fast travel closes")
	print("WOODLAND_INGAME ", "PASS" if failed == 0 else "FAIL")
	quit(0 if failed == 0 else 1)

func verify_first_panel(node: Node, label: String) -> void:
	for item in node.find_children("*", "PanelContainer", true, false):
		var panel := item as PanelContainer
		var style := panel.get_theme_stylebox("panel")
		if style is StyleBoxTexture and style.texture != null and style.texture.resource_path.ends_with("woodland_panel.png"):
			verify_panel(panel, label)
			return
	check(false, label + " has shared wood panel")

func verify_panel(panel: PanelContainer, label: String) -> void:
	var style := panel.get_theme_stylebox("panel")
	check(style is StyleBoxTexture and style.texture != null and style.texture.resource_path.ends_with("woodland_panel.png"), label + " uses wood frame")
	if panel.is_visible_in_tree():
		check(panel.get_viewport_rect().grow(2).encloses(panel.get_global_rect()), label + " fits viewport")

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	failed += 0 if ok else 1

func frames(count: int) -> void:
	for i in count:
		await process_frame

func shot(name: String) -> void:
	if folder.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))

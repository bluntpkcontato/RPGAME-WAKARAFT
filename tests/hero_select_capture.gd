extends SceneTree
## Drives the hero choice (step 2 of the front-end) in the real game: saves a
## screenshot of every hero in both languages and at several window sizes,
## checks that nothing leaves the screen, that no "PT / EN" pair shows, that
## picking a hero sets its class and name, and that the match starts with it.
## Needs a window:  godot --path . --script res://tests/hero_select_capture.gd -- <folder>

const MAIN_SCENE := "res://scenes/world/main.tscn"
const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1366, 768), Vector2i(1024, 768)]

var _out := ""
var _failures := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("hero_select")
	DirAccess.make_dir_recursive_absolute(_out)
	await _run()
	print("HERO SELECT ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures, " -> ", _out)
	quit(0 if _failures == 0 else 1)


func _check(ok: bool, msg: String) -> void:
	print("PASS " if ok else "FAIL ", msg)
	if not ok:
		_failures += 1


func _run() -> void:
	root.size = SIZES[0]
	change_scene_to_file(MAIN_SCENE)
	await scene_changed
	await _frames(6)
	var locale: Node = root.get_node("GameLocale")
	var start_lang: String = locale.get("language")
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	var pick: Control = hud.hero_select
	hud.port_input.text = "57624"
	hud.call("_on_continue_pressed")
	await _frames(4)
	_check(pick.is_visible_in_tree(), "Continue opens the hero choice")
	_check(not hud.character_creator.is_visible_in_tree(), "the old creator stays hidden")
	_check(root.get_viewport().gui_get_focus_owner() != null, "hero choice has keyboard/gamepad focus")

	for lang: String in ["pt", "en"]:
		locale.call("set_language", lang)
		for hero: Dictionary in pick.call("heroes"):
			pick.call("select_hero", hero["id"])
			await create_timer(0.25).timeout
			var profile: Dictionary = hud.character_creator.get_profile()
			_check(profile["class"] == hero["class"], "%s sets class %s" % [hero["id"], hero["class"]])
			_check(hud.name_input.text == str(hero["name"]).get_slice(" ", 0), "%s sets the player name" % hero["id"])
			_check((pick.find_child("Abilities", true, false) as Control).get_child_count() >= 4, "%s lists attack, dodge, special, technique" % hero["id"])
			_check(not (pick.find_child("Lore", true, false) as Label).text.is_empty(), "%s has lore" % hero["id"])
			await _frames(2)
			await _shot("heroi_%s_%s" % [hero["id"], lang])
			_check(not _visible_text_has_pair(pick), "%s %s: no pair text visible" % [hero["id"], lang])
	locale.call("set_language", "pt")

	pick.call("select_hero", "ranger")
	for size: Vector2i in SIZES:
		root.size = size
		await _frames(4)
		_check_bounds(pick, "hero choice %dx%d" % [size.x, size.y])
		await _shot("heroi_ranger_%dx%d" % [size.x, size.y])
	root.size = SIZES[0]
	await _frames(3)

	# Back returns to step 1, Continue comes back with the same hero.
	hud.call("_on_creator_back")
	await _frames(3)
	_check(hud.get("_step") == 1, "Back returns to the match setup")
	hud.call("_on_continue_pressed")
	await _frames(3)
	_check(pick.call("selected_hero")["id"] == "ranger", "the chosen hero is kept")

	(pick.find_child("StartButton", true, false) as Button).pressed.emit()
	var players: Node = current_scene.get_node("Players")
	var deadline := Time.get_ticks_msec() + 10000
	while players.get_child_count() == 0 and Time.get_ticks_msec() < deadline:
		await create_timer(0.05).timeout
	_check(players.get_child_count() == 1, "Start adventure hosts the match")
	await create_timer(1.0).timeout
	if players.get_child_count() == 1:
		var player: Node = players.get_child(0)
		var avatar: Node = player.get("avatar")
		var sprite: Node = avatar.get_node_or_null("SpriteHero")
		_check(sprite != null and sprite.get("hero") == "sigrid", "the ranger sprite enters the world")
		await _shot("heroi_em_jogo")
	locale.call("set_language", start_lang)


func _check_bounds(node: Control, where: String) -> void:
	var screen := Rect2(Vector2.ZERO, node.get_viewport_rect().size).grow(1.0)
	var bad := PackedStringArray()
	_bounds(node, screen, bad)
	_check(bad.is_empty(), "%s: every visible control inside the screen %s" % [where, "" if bad.is_empty() else str(bad)])


func _bounds(node: Node, screen: Rect2, bad: PackedStringArray) -> void:
	if node is Control:
		var c := node as Control
		if not c.is_visible_in_tree():
			return
		var r := c.get_global_rect()
		if r.size.x > 0 and r.size.y > 0 and not screen.encloses(r) and not _inside_scroll(c):
			bad.append("%s %s" % [c.name, str(r)])
	for child in node.get_children():
		_bounds(child, screen, bad)


func _inside_scroll(c: Control) -> bool:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false


func _visible_text_has_pair(node: Node) -> bool:
	if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree():
		return false
	var text := ""
	if node is Label:
		text = (node as Label).get_parent().tr((node as Label).text) if (node as Label).auto_translate_mode != Node.AUTO_TRANSLATE_MODE_DISABLED else (node as Label).text
	elif node is Button:
		text = (node as Button).tr((node as Button).text)
	if text.contains(" / "):
		print("  pair still visible: ", node.get_path(), " -> ", text)
		return true
	for child in node.get_children():
		if _visible_text_has_pair(child):
			return true
	return false


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	var path := _out.path_join(file + ".png")
	root.get_viewport().get_texture().get_image().save_png(path)
	print("SHOT ", path)

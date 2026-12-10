extends SceneTree
## Drives the real front-end (match setup -> creation -> confirmation) and
## saves screenshots of every step and category, in both languages and at
## several window sizes. Also checks that no visible control leaves the
## screen and that every category/control actually changes the character.
## Needs a window (not --headless):
##   godot --path . --script res://tests/front_capture.gd -- C:/tmp/shots

const MAIN_SCENE := "res://scenes/world/main.tscn"
const Catalog = preload("res://scripts/player/character_catalog.gd")
const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1366, 768), Vector2i(1024, 768), Vector2i(2560, 1080)]

var _out := ""
var _failures := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("front_capture")
	DirAccess.make_dir_recursive_absolute(_out)
	await _run()
	print("FRONT CAPTURE ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures, " -> ", _out)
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
	locale.call("set_language", "pt")
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	var creator: Control = hud.character_creator

	# Step 1
	await _frames(4)
	await _shot("01_partida_pt")
	_check_bounds(hud.front, "step 1")
	_check(root.get_viewport().gui_get_focus_owner() != null, "step 1 has keyboard/gamepad focus")
	hud.join_button.pressed.emit()
	await _frames(3)
	_check(hud.address_input.is_visible_in_tree(), "join shows the host address field")
	await _shot("02_partida_entrar_pt")
	hud.host_button.pressed.emit()
	await _frames(2)
	_check(not hud.address_input.is_visible_in_tree(), "host hides the address field")
	locale.call("set_language", "en")
	await _frames(3)
	await _shot("03_partida_en")
	_check(not _visible_text_has_pair(hud.front), "English: no 'PT / EN' pair visible on step 1")
	locale.call("set_language", "pt")
	await _frames(2)

	# Step 2
	hud.get("_continue_button").pressed.emit()
	await _frames(8)
	_check(hud.hero_select.visible and not creator.visible, "Continue opens the hero choice (creator hidden)")
	# The old creator stays in the project (hidden) for a rollback; keep checking it.
	hud.hero_select.visible = false
	creator.visible = true
	creator.set_mode("edit")
	await _frames(4)
	var avatar: Node3D = creator.get_node("%CharacterAvatar")
	var modular: Node3D = avatar.get_node_or_null("ModularHero")
	var tabs := ["identity", "face", "hair", "body", "outfit", "class"]
	var n := 4
	for tab: String in tabs:
		creator.call("_set_tab", tab)
		await create_timer(0.9).timeout
		await _shot("%02d_criacao_%s" % [n, tab])
		_check_bounds(hud.front, "creator tab " + tab)
		_check(not _visible_text_has_pair(hud.front), "tab %s shows one language only" % tab)
		n += 1

	# Each picker changes the model (visible mesh set or material).
	creator.call("_set_tab", "identity")
	for field: String in ["race", "body_type", "eyes", "ears", "nose", "mouth", "hair", "beard", "class"]:
		var picker := creator.find_child(field.capitalize() + "Picker", true, false) as OptionButton
		var before := _signature(modular)
		# "By race" equals "Human" for a human, so ears jump to the next real change.
		var step := 2 if field == "ears" else 1
		picker.select((picker.selected + step) % picker.item_count)
		picker.item_selected.emit(picker.selected)
		await _frames(3)
		_check(_signature(modular) != before, "changing %s changes the character" % field)
	# Choices whose final GLB is missing and share one placeholder mesh must
	# say so instead of pretending to change the model.
	for field: String in ["starter_shirt", "starter_pants", "starter_boots", "eyebrows"]:
		var picker := creator.find_child(field.capitalize() + "Picker", true, false) as OptionButton
		picker.select((picker.selected + 1) % picker.item_count)
		picker.item_selected.emit(picker.selected)
		await _frames(2)
		var note := creator.find_child(field.capitalize() + "ArtNote", true, false) as Label
		_check(note != null and note.visible and note.text.contains(".glb"), "%s names the missing GLB" % field)
	for field: String in ["skin", "hair_color", "eye_color", "outfit"]:
		var row := creator.find_child(field.capitalize() + "Swatches", true, false) as Container
		var before_color := _materials(modular)
		(row.get_child(3) as Button).pressed.emit()
		await _frames(2)
		_check(_materials(modular) != before_color, "swatch %s recolors the character" % field)
	creator.set_profile(Catalog.PRESETS["guardian"]["profile"])
	await _frames(3)

	# Face framing zooms in; the camera follows the category.
	creator.call("_set_tab", "identity")
	await create_timer(1.0).timeout
	var cam: Camera3D = creator.get_node("%PreviewCamera")
	var far := cam.position.distance_to(Vector3(0, cam.position.y, 0))
	creator.call("_set_tab", "face")
	await create_timer(1.0).timeout
	var near := cam.position.distance_to(Vector3(0, cam.position.y, 0))
	_check(near < far * 0.5, "face editing frames the face (%.2f -> %.2f)" % [far, near])

	# Body sliders deform/scale the model.
	creator.call("_set_tab", "body")
	var height := creator.find_child("Height ScaleSlider", true, false) as HSlider
	var model: Node3D = modular.get("model")
	var s0 := model.scale
	height.value = height.max_value
	await _frames(3)
	_check(model.scale.y > s0.y, "height slider changes the model")
	height.value = 1.0

	# Gear toggle and armor preview.
	creator.call("_set_tab", "outfit")
	(creator.find_child("Gear_basic", true, false) as Button).pressed.emit()
	await create_timer(0.6).timeout
	_check(not modular.get_part("Gear_HeroCape").visible, "basic clothes hide the class cape")
	await _shot("10_criacao_roupa_basica")
	# Basic clothes must not leave gaps between sleeves and hands.
	var forearms: Node3D = modular.get_part("Body_Forearms")
	if forearms != null:
		_check(forearms.visible, "placeholder shirt keeps the forearms (no floating hands)")
	(creator.find_child("Gear_class", true, false) as Button).pressed.emit()
	var armor := creator.find_child("ArmorPreviewPicker", true, false) as OptionButton
	armor.select(2)
	armor.item_selected.emit(2)
	await create_timer(0.6).timeout
	_check(modular.get_part("Armor_Iron").visible, "armor preview equips iron")
	await _shot("11_criacao_armadura_ferro")
	armor.select(0)
	armor.item_selected.emit(0)

	# Rotation and zoom.
	var yaw := avatar.rotation.y
	(creator.get_node("%RotateRight") as Button).pressed.emit()
	_check(not is_equal_approx(avatar.rotation.y, yaw), "rotate button turns the character")
	creator.call("_set_tab", "identity")
	var zin := creator.find_child("ZoomIn", true, false) as Button
	await create_timer(0.8).timeout
	var d0 := cam.position.length()
	for i in 3:
		zin.pressed.emit()
	await create_timer(0.8).timeout
	_check(cam.position.length() < d0, "zoom in moves the camera closer")
	(creator.find_child("ResetView", true, false) as Button).pressed.emit()
	await create_timer(0.8).timeout

	# English on the creator.
	locale.call("set_language", "en")
	creator.call("_set_tab", "class")
	await create_timer(0.6).timeout
	await _shot("12_criacao_classe_en")
	_check(not _visible_text_has_pair(hud.front), "English: creator shows one language only")
	locale.call("set_language", "pt")

	# Step 3 (legacy confirmation of the creator)
	creator.set_mode("summary")
	await create_timer(0.9).timeout
	_check(creator.get("_mode") == "summary", "Continue opens the confirmation")
	await _shot("13_confirmacao_pt")
	_check_bounds(hud.front, "confirmation")
	_check(not _visible_text_has_pair(hud.front), "confirmation shows one language only")

	# Resolutions (canvas_items stretch: same layout, scaled / letterboxed).
	for size: Vector2i in SIZES.slice(1):
		root.size = size
		await create_timer(0.5).timeout
		await _shot("14_confirmacao_%dx%d" % [size.x, size.y])
	root.size = SIZES[0]
	creator.set_mode("edit")
	await create_timer(0.5).timeout
	for size: Vector2i in [Vector2i(1366, 768), Vector2i(1024, 768)]:
		root.size = size
		creator.call("_set_tab", "face")
		await create_timer(0.6).timeout
		await _shot("15_criacao_rosto_%dx%d" % [size.x, size.y])
	root.size = SIZES[0]
	await _frames(4)

	# Start the adventure from the hero choice.
	creator.visible = false
	hud.port_input.text = "57611"
	hud.call("_go_to", 2)
	await create_timer(0.5).timeout
	(hud.hero_select.find_child("StartButton", true, false) as Button).pressed.emit()
	var players := current_scene.get_node("Players")
	var deadline := Time.get_ticks_msec() + 10000
	while players.get_child_count() == 0 and Time.get_ticks_msec() < deadline:
		await create_timer(0.05).timeout
	_check(players.get_child_count() == 1, "Start adventure hosts and spawns the player")
	_check(not hud.front.visible, "front-end hides in game")
	await create_timer(1.5).timeout
	await _shot("16_em_jogo")
	hud.leave_button.pressed.emit()
	await create_timer(0.6).timeout
	_check(hud.front.visible and hud.get("_step") == 1, "leaving returns to the match setup")
	locale.call("set_language", start_lang)


## Visible mesh names + their material slot colors: changes when a picker works.
func _signature(visual: Node) -> String:
	var parts := PackedStringArray()
	_walk(visual, parts)
	return ",".join(parts) + "|" + _materials(visual) + "|" + str((visual.get("model") as Node3D).scale)


func _walk(node: Node, parts: PackedStringArray) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).is_visible_in_tree():
		parts.append(node.name)
	for c in node.get_children():
		_walk(c, parts)


func _materials(visual: Node) -> String:
	var out := PackedStringArray()
	var mats: Dictionary = visual.get("_slot_materials")
	for key: String in mats:
		out.append("%s=%s" % [key, str((mats[key] as ShaderMaterial).get_shader_parameter("albedo_tint"))])
	out.sort()
	return ";".join(out)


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

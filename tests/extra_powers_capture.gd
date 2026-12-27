extends SceneTree
## Fotos dos 5 poderes à escolha de uma classe (uma linha por poder, cinco instantes, câmera
## lenta) e das abas Barra 1–5 e Golpes. Precisa de janela.
##   godot --path . --script res://tests/extra_powers_capture.gd -- <pasta> shield|dual|ice|fire|thunder|bow|guns|grove|shadow [ids]

const GameData = preload("res://scripts/game/game_data.gd")
const CLASS := {"shield": "guardian", "dual": "guardian", "ice": "arcanist", "fire": "arcanist", "thunder": "arcanist", "bow": "ranger", "guns": "ranger", "grove": "druid", "shadow": "necromancer"}
var _out := ""


func _initialize() -> void:
	create_timer(260).timeout.connect(func() -> void: print("TEMPO"); quit(2))
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	var style := args[1]
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	await process_frame
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud.hero_select.select_class(CLASS[style])
	hud._on_hero_changed(CLASS[style])
	hud.name_input.text = "Foto"
	hud.port_input.text = str(57670 + CLASS.keys().find(style))
	hud.start_host()
	await create_timer(1.5).timeout
	var player: Variant = current_scene.get_node("Players/1")
	director.progress[1]["xp"] = 200000
	director.call("_enter_phase", "day")
	director.set("phase_time", float(director.get("phase_length")) * 0.45)
	if style not in ["shield", "ice", "bow", "grove", "shadow"]:
		director.call("learn_style", 1, style)
	if style == "dual":
		director.gear[1] = ["tempered_weapon", "ember_blade", "frost_blade"]
		director.rpc_id(1, "request_equip", "weapon", "ember_blade")
		director.rpc_id(1, "request_equip", "shield", "frost_blade")
	elif style == "guns":
		director.gear[1] = ["gilded_pistol"]
		director.rpc_id(1, "request_equip", "weapon", "gilded_pistol")
	elif style in ["fire", "thunder"]:
		director.stash["essence"] = 99
		player.global_position = GameData.HEARTH_POS + Vector3(1.5, 0, 1.5)
		director.rpc_id(1, "request_style", style)
	await create_timer(1.0).timeout
	print("estilo ", player.style)
	var home := WorldTerrain.snap(Vector3(0, 0, 9)) + Vector3.UP * 0.05
	var foes: Array = []
	for i in 3:
		director.call("_queue_spawn", "wolf", 0.0, 0)
	while foes.size() < 3:
		await process_frame
		foes = director.call("get_enemies").filter(func(e: Node) -> bool: return e.get("kind") == "wolf")
	for f: Node3D in foes:
		f.set_physics_process(false)
	var aim := Vector3.RIGHT
	var all: Array = GameData.class_powers(CLASS[style], player.style)
	var mine := all.filter(func(p: Dictionary) -> bool: return p.has("extra"))
	var only := args[2].split(",") if args.size() > 2 else PackedStringArray()
	if not only.is_empty():
		mine = mine.filter(func(p: Dictionary) -> bool: return str(p["id"]) in only)
	var sheet := Image.create(400 * 5, 250 * mine.size(), false, Image.FORMAT_RGB8)
	for row in mine.size():
		var power: Dictionary = mine[row]
		var near := float(power.get("range", 9.0)) < 4.0 or not power.has("range")
		player.global_position = home
		for k in 3:
			foes[k].global_position = WorldTerrain.snap(home + aim * ((2.0 if near else 4.6) + 0.8 * absf(k - 1)) + Vector3(0, 0, (k - 1) * 1.3))
			foes[k].set("max_health", 90000.0)
			foes[k].set("health", 90000.0)
			foes[k].call("consume_marks")
		player.set("mana", 999.0)
		player.set("health", 100.0)
		player.call("_face", aim, 0.0, true)
		await create_timer(0.5).timeout
		var land := float(power.get("delay", 0.4)) + float(power.get("flight", 0.0))
		var late := land + maxf(float(power.get("duration", 0.0)) * 0.7, 0.95)
		Engine.time_scale = 0.3
		player.call("_rpc_action", "power", all.find(power))
		director.get_node("Powers").call("_cast", power, player, 1, aim, foes[1].global_position, Vector3.ZERO)
		var passed := 0.0
		for shot in 5:
			var when: float = [land * 0.65, land + 0.06, land + 0.24, land + 0.55, late][shot]
			while passed < when:
				await process_frame
				passed += root.get_process_delta_time()
			await RenderingServer.frame_post_draw
			var full := root.get_texture().get_image()
			full.convert(Image.FORMAT_RGB8)
			var mid := root.get_camera_3d().unproject_position(home + aim * (1.2 if near else 3.0) + Vector3.UP) * (Vector2(full.get_size()) / root.get_visible_rect().size)
			var wide := Vector2i(1120, 700) * full.get_height() / 1080
			var piece := full.get_region(Rect2i((Vector2i(mid) - wide / 2).clamp(Vector2i.ZERO, full.get_size() - wide), wide))
			piece.resize(400, 250, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(piece, Rect2i(0, 0, 400, 250), Vector2i(400 * shot, 250 * row))
		Engine.time_scale = 1.0
		await create_timer(1.0).timeout
		sheet.save_png(_out.path_join("poderes_%s.png" % style))
		print("foto ", power["id"])
	sheet.save_png(_out.path_join("poderes_%s.png" % style))
	director.power_bar[1] = [mine[0]["id"], mine[mine.size() - 1]["id"], all[0]["id"], "", ""]
	player.global_position = GameData.HEARTH_POS + Vector3(1.5, 0, 1.5)
	await create_timer(1.2).timeout
	var window: Variant = get_first_node_in_group("talent_window")
	window.open_for(player, director)
	for page: int in [2, 4]:
		window.show_page(page)
		await create_timer(0.4).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_out.path_join("tela%d_%s.png" % [page, style]))
	window.close_window()
	print("FOTOS OK")
	quit()

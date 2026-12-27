extends SceneTree
## Fotos dos golpes básicos novos e da aba Golpes (precisa de janela). Cada golpe vira uma folha
## com vários instantes lado a lado (câmera lenta: o instante sai certo em máquina ocupada).
##   godot --path . --script res://tests/basics_capture.gd -- <pasta> shield|dual|ice|fire|thunder|bow|guns|grove|shadow

const GameData = preload("res://scripts/game/game_data.gd")
const Basics = preload("res://scripts/game/basics.gd")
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
	hud.port_input.text = str(57630 + CLASS.keys().find(style))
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
	for item: Dictionary in Basics.LIST[Basics.key_of(style)]:
		if not item.has("basic") or (args.size() > 2 and str(item["id"]) not in args[2].split(",")):
			continue
		player.global_position = GameData.HEARTH_POS + Vector3(1.5, 0, 1.5)
		director.rpc_id(1, "request_basic", 1, item["id"])
		await create_timer(0.8).timeout
		var steps: Array = player.basic_of(1)["steps"]
		player.global_position = home
		player.set("health", 60.0)
		await create_timer(0.7).timeout
		var sheet := Image.create(400 * 4, 330 * steps.size(), false, Image.FORMAT_RGB8)
		for i in steps.size():
			var step: Dictionary = steps[i]
			for k in 3:
				foes[k].global_position = WorldTerrain.snap(home + aim * ((1.9 if player.basic_of(1)["type"] == "melee" else 4.2) + 0.8 * absf(k - 1)) + Vector3(0, 0, (k - 1) * 1.1))
				foes[k].set("max_health", 90000.0)
				foes[k].set("health", 90000.0)
			player.global_position = home
			player._knock = Vector3.ZERO
			player.call("_face", aim, 0.0, true)
			player.locked_target = foes[1]
			player.attack_cooldown = 0.0
			player._combo_button = 1
			player._combo_step = i
			player._combo_timer = 9.0
			Engine.time_scale = 0.12
			player.call("_try_attack", 1)
			var hit := float(step["contact"])
			var passed := 0.0
			var flies: bool = player.basic_of(1)["type"] != "melee"
			for shot in 4:
				var when: float = [hit * 0.7, hit + 0.035, hit + 0.085, hit + 0.16][shot] if flies else [hit * 0.6, hit + 0.05, hit + 0.12, hit + 0.26][shot]
				while passed < when:
					await process_frame
					passed += root.get_process_delta_time()
				await RenderingServer.frame_post_draw
				var full := root.get_texture().get_image()
				full.convert(Image.FORMAT_RGB8)
				var cam := root.get_camera_3d()
				var mid := cam.unproject_position(home + aim * (2.4 if flies else 1.0) + Vector3(0, 0.9, 0)) * (Vector2(full.get_size()) / root.get_visible_rect().size)
				var wide := Vector2i(640, 528) if flies else Vector2i(440, 363)
				var at := (Vector2i(mid) - wide / 2).clamp(Vector2i.ZERO, full.get_size() - wide)
				var piece := full.get_region(Rect2i(at, wide))
				piece.resize(400, 330, Image.INTERPOLATE_LANCZOS)
				sheet.blit_rect(piece, Rect2i(0, 0, 400, 330), Vector2i(400 * shot, 330 * i))
			Engine.time_scale = 1.0
			await create_timer(0.75).timeout
		sheet.save_png(_out.path_join("%s_%s.png" % [style, item["id"]]))
		print("foto ", item["id"])
	player.global_position = GameData.HEARTH_POS + Vector3(1.5, 0, 1.5)
	await create_timer(1.2).timeout
	var window: Variant = get_first_node_in_group("talent_window")
	window.open_for(player, director)
	window.show_page(4)
	await create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join("tela_%s.png" % style))
	window.close_window()
	print("FOTOS OK")
	quit()

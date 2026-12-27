extends SceneTree
## Fotos de todos os poderes de um estilo no jogo (precisa de janela):
##   godot --path . --script res://tests/power_capture.gd -- <pasta> <classe> <estilo> [x,z]
## Estilos: arcanist ice|fire|thunder, guardian sword|dual, ranger bow|guns, necromancer shadow. x,z: outro lugar
## (uma ladeira, por exemplo). Acaba com a galeria de acertos.

const GameData = preload("res://scripts/game/game_data.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const HITS := ["impact", "impact_big", "block", "hurt", "arrow_hit", "spell_hit", "fire_hit", "thunder_hit", "enemy_death",
		"collect", "stone", "wood", "land_dust", "boss_slam", "blink", "fire_blink", "thunder_blink", "frost_nova", "water"]
var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	var class_id := args[1]
	var style := args[2]
	DirAccess.make_dir_recursive_absolute(_out)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud._go_to(3)
	hud.hero_select.select_class(class_id)
	await create_timer(0.3).timeout
	if class_id == "arcanist" and style != "ice":
		hud._new_style = style
	hud.name_input.text = "Foto"
	hud.port_input.text = str(57850 + hash(class_id + style) % 40)
	hud.start_host()
	while current_scene.get_node("Players").get_child_count() == 0:
		await process_frame
	var player: Node3D = current_scene.get_node("Players").get_child(0)
	director.progress[1]["xp"] = 90000
	director.call("_enter_phase", "day")
	director.set("phase_time", float(director.get("phase_length")) * 0.45)
	var place := Vector3(0, 0, 9)
	if args.size() > 3:
		var parts := args[3].split(",")
		place = Vector3(float(parts[0]), 0, float(parts[1]))
	player.global_position = WorldTerrain.snap(place) + Vector3.UP * 0.1
	await create_timer(2.0).timeout
	var wolves: Array = []
	for i in 3:
		director.call("_queue_spawn", "wolf", 0.0, 0)
	while wolves.size() < 3:
		await process_frame
		wolves = director.call("get_enemies").filter(func(e: Node) -> bool: return e.get("kind") == "wolf")
	var aim := Vector3(1, 0, -0.35).normalized()
	for i in 3:
		wolves[i].set_physics_process(false)
		wolves[i].set("max_health", 90000.0)
		wolves[i].set("health", 90000.0)
		wolves[i].global_position = WorldTerrain.snap(player.global_position + aim * 3.6 + Vector3(i * 0.5, 0, (i - 1) * 1.6))
	await create_timer(0.4).timeout
	var spot: Vector3 = wolves[1].global_position
	var powers: Array = GameData.class_powers(class_id, style)
	var only: PackedStringArray = args[4].split(",") if args.size() > 4 else PackedStringArray()   # ids, para ir rápido
	for i in powers.size():
		var power: Dictionary = powers[i]
		if not only.is_empty() and str(power["id"]) not in only:
			continue
		player.global_position = WorldTerrain.snap(place) + Vector3.UP * 0.1
		player.set("mana", 999.0)
		player.call("_rpc_action", "power", i)
		director.get_node("Powers").call("_cast", power, player, 1, aim, spot, Vector3.ZERO)
		var land := float(power.get("delay", 0.4)) + float(power.get("flight", 0.0))
		var passed := 0.0
		for t: float in [land * 0.6, land + 0.07, land + 0.22, land + 0.6]:
			await create_timer(maxf(t - passed, 0.01)).timeout
			await _shot("p%d_%s_%.2f" % [i, power["id"], t])
			passed = t
		await create_timer(float(power.get("duration", 0.8)) + 0.9).timeout
	if not only.is_empty():
		print("FOTOS OK")
		quit()
		return
	player.set("mana", 999.0)
	director.call("resolve_special", player, player.global_position, aim)
	await create_timer(0.14).timeout
	await _shot("q_especial")
	await create_timer(1.2).timeout
	for w: Node3D in wolves:
		w.visible = false
	var parent: Node = director.get("_fx_root")
	for page in ceili(HITS.size() / 6.0):
		for i in 6:
			var k := page * 6 + i
			if k < HITS.size():
				var at := WorldTerrain.snap(player.global_position + Vector3((i % 3 - 1) * 3.6, 0, -2.6 + 5.2 * (i / 3)))
				PixelFx.emit(parent, at + Vector3(0, 0.1 if HITS[k] in ["land_dust", "boss_slam", "blink", "fire_blink", "thunder_blink", "frost_nova", "water"] else 0.9, 0), HITS[k], Vector3.RIGHT)
		await create_timer(0.09).timeout
		await _shot("z%d_acertos_a" % page)
		await create_timer(0.16).timeout
		await _shot("z%d_acertos_b" % page)
		await create_timer(1.4).timeout
	print("SOBRAS ", get_nodes_in_group("pixel_fx").size())
	print("FOTOS OK")
	quit()


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(label + ".png"))

extends SceneTree
## Formas do Druida no jogo real (precisa de janela), com fotos e checagens:
##   godot --path . --script res://tests/druid_forms_capture.gd -- <pasta> <tiger|bear|eagle|dolphin|gorilla|elephant|griffin|shark|human>

const DruidData = preload("res://scripts/game/druid_data.gd")
var _out := ""
var _tag := ""
var director: Node
var player: Node3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	_tag = args[1]
	DirAccess.make_dir_recursive_absolute(_out)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud.hero_select.select_class("druid")
	hud._on_hero_changed("druid")
	if _tag == "human":
		await create_timer(0.6).timeout
		for b: Button in root.find_children("*", "Button", true, false):
			if b.is_visible_in_tree() and b.text.begins_with("Continuar sem conta"):
				b.pressed.emit()
				break
		await create_timer(1.2).timeout
		await _shot("0_selecao")
	hud.name_input.text = "Metamorfo"
	hud.port_input.text = str(57840 + (DruidData.FORMS + ["human"]).find(_tag))
	hud.start_host()
	while current_scene.get_node("Players").get_child_count() == 0:
		await process_frame
	player = current_scene.get_node("Players").get_child(0)
	if _tag == "human":      # começa só com tigre e urso
		await create_timer(0.5).timeout
		check(director.call("equipped_powers", 1, "druid").filter(func(p: String) -> bool: return not p.is_empty()) == ["form_tiger", "form_bear", "lifebreath"], "nível 1: tigre, urso e cura")
	director.call("grant_xp", 200000)
	if DruidData.is_primal_form(_tag):
		director.call("learn_style", 1, "primal")
		director.call("set_style", 1, "primal")
	director.call("_enter_phase", "day")
	director.set("phase_time", float(director.get("phase_length")) * 0.45)
	var home: Vector3 = WorldTerrain.snap(Vector3(0, 0, 9)) + Vector3.UP * 0.1
	if DruidData.is_swimmer(_tag):
		home = _water()
	player.global_position = home
	await create_timer(2.0).timeout
	print("BARRA ", director.call("equipped_powers", 1, "druid"))
	if _tag == "human":
		await _human(home)
	else:
		await _form(home)
	print("FIM ", _tag)
	quit()


func check(ok: bool, text: String) -> void:
	print("PASS " if ok else "FAIL ", _tag, ": ", text)


func _water() -> Vector3:
	for r in range(10, 260, 6):
		for i in 24:
			var a := TAU * i / 24.0
			var at := Vector3(cos(a) * r, 3.0, sin(a) * r)
			var deep := true
			for off: Vector3 in [Vector3.ZERO, Vector3(5, 0, 0), Vector3(-5, 0, 0), Vector3(0, 0, 5), Vector3(0, 0, -5)]:
				var s := WorldTerrain.water_surface_at(at + off)
				if is_nan(s) or s - WorldTerrain.height_at(at.x + off.x, at.z + off.z) < 1.3:
					deep = false
			if deep:
				return Vector3(at.x, WorldTerrain.water_surface_at(at) - 0.8, at.z)
	print("SEM AGUA")
	return at_origin()


func at_origin() -> Vector3:
	return WorldTerrain.snap(Vector3(0, 0, 9))


func _press(key: String, seconds := 0.05) -> void:
	Input.action_press(key)
	await create_timer(seconds).timeout
	Input.action_release(key)


func _wolves(home: Vector3, aim: Vector3) -> Array:
	var wolves: Array = []
	for i in 3:
		director.call("_queue_spawn", "wolf", 0.0, 0)
	while wolves.size() < 3:
		await process_frame
		wolves = director.call("get_enemies").filter(func(e: Node) -> bool: return e.get("kind") == "wolf")
	for w: Node3D in wolves:
		w.set_physics_process(false)
		w.set("max_health", 90000.0)
		w.set("health", 90000.0)
	_place(wolves, home, aim, 2.2)
	return wolves


func _place(wolves: Array, home: Vector3, aim: Vector3, ahead: float) -> void:
	for i in 3:
		var at := home + aim * (ahead + 0.5 * absf(i - 1)) + Vector3(0, 0, (i - 1) * 1.3)
		wolves[i].global_position = Vector3(at.x, home.y, at.z) if DruidData.is_swimmer(_tag) else WorldTerrain.snap(at)


func _hurt(wolves: Array) -> float:
	var sum := 0.0
	for w: Node3D in wolves:
		sum += 90000.0 - float(w.get("health"))
		w.set("health", 90000.0)
	return sum


func _form(home: Vector3) -> void:
	var aim := Vector3.RIGHT
	var slot: int = (director.call("equipped_powers", 1, "druid") as Array).find("form_" + _tag)
	check(slot >= 0, "forma na barra")
	player.set("mana", 80.0)
	player.call("_try_power", slot)
	await create_timer(0.3).timeout
	await _shot("0_virando")
	await create_timer(0.6).timeout
	check(player.get("form") == _tag and player.get("beast") != null and not player.get("avatar").visible, "virou o bicho")
	var before := float(player.get("mana"))
	await create_timer(2.0).timeout
	print("MANA/s ", (before - float(player.get("mana"))) / 2.0, " resta ", player.get("form_left"))
	await _shot("1_parado")
	Input.action_press("move_right")
	await create_timer(0.8).timeout
	await _shot("2_correndo")
	await create_timer(0.25).timeout
	await _shot("2_correndo_b")
	print("VELOCIDADE ", Vector2(player.velocity.x, player.velocity.z).length())
	Input.action_release("move_right")
	if DruidData.is_flyer(_tag):
		await _press("jump", 0.9)
		await _shot("2_alto")
		print("ALTURA ", player.global_position.y - WorldTerrain.height_at(player.global_position.x, player.global_position.z), " fora do alcance ", player.call("out_of_reach"))
		await _press("walk", 1.2)
	player.global_position = home
	director.forms._forms[1]["until"] += 600.0
	var wolves := await _wolves(home, aim)
	await create_timer(0.4).timeout
	_hurt(wolves)
	for step in 3:
		player.set("mana", 150.0)
		player.call("_face", aim, 0.0, true)
		player.set("attack_cooldown", 0.0)
		player.set("_attack_lock", 0.0)
		player.set("_combo_step", step)
		player.call("_rpc_action", "cast" if DruidData.is_flyer(_tag) or DruidData.is_swimmer(_tag) else "attack", step)
		var blow: Dictionary = DruidData.KITS[_tag]["basic"]["steps"][step]
		await create_timer(float(blow["contact"])).timeout
		director.call("resolve_attack", player, step, player.global_position, aim)
		await create_timer(0.06).timeout
		await _shot("3_golpe_%d" % step)
		await create_timer(0.45).timeout
	check(_hurt(wolves) > 0.0, "o básico fere")
	var powers: Array = DruidData.POWERS[_tag]
	for i in 3:
		player.global_position = home
		if DruidData.is_flyer(_tag):
			player.global_position.y += 1.5
		_place(wolves, home, aim, 2.6)
		player.set("mana", 150.0)
		player.call("_face", aim, 0.0, true)
		await create_timer(0.5).timeout
		_hurt(wolves)
		director.get_node("Powers").rpc_id(1, "request", i, aim, wolves[1].global_position)
		await create_timer(float(powers[i]["delay"]) + 0.12).timeout
		await _shot("4_%s_a" % powers[i]["id"])
		await create_timer(0.22).timeout
		await _shot("4_%s_b" % powers[i]["id"])
		await create_timer(1.7).timeout
		check(_hurt(wolves) > 0.0, "%s fere" % powers[i]["id"])
	player.global_position = home
	_place(wolves, home, aim, 3.4)
	player.call("_face", aim, 0.0, true)
	await create_timer(0.5).timeout
	_hurt(wolves)
	var data: Dictionary = DruidData.KITS[_tag]["special"]
	director.call("resolve_special", player, player.global_position, aim)
	player.call("_rpc_action", "special", 0)
	var land := float(data["at"]) + float(data["fly"]) if data.has("fly") else float(data["delay"])
	await create_timer(land * 0.75).timeout
	await _shot("5_q_a")
	await create_timer(land * 0.25 + 0.1).timeout
	await _shot("5_q_b")
	await create_timer(1.0).timeout
	check(_hurt(wolves) > 0.0, "Q fere")
	director.call("_cast_technique", "druid", player, aim, {})
	player.call("_rpc_action", "technique", 0)
	await create_timer(0.35).timeout
	await _shot("6_tecnica")
	await create_timer(0.8).timeout
	player.set("mana", 1.0)
	for w: Node3D in wolves:
		w.global_position += Vector3(0, 0, 40)
	await create_timer(1.6).timeout
	check(player.get("form") == "" and player.get("avatar").visible, "sem mana volta a humano")
	var rest: Array = player.get("power_cooldowns")
	check(float(rest[slot]) > 5.0, "a forma entra em recarga (%.1f s)" % float(rest[slot]))
	player.set("mana", 150.0)
	player.call("_try_power", slot)
	director.get_node("Powers").rpc_id(1, "request", slot, aim, home)
	await create_timer(0.6).timeout
	check(player.get("form") == "", "não vira de novo antes da recarga")
	await _shot("7_humano")


func _human(home: Vector3) -> void:
	await _shot("1_parado")
	var slot: int = (director.call("equipped_powers", 1, "druid") as Array).find("lifebreath")
	player.set("health", 30.0)
	player.call("_face", Vector3.RIGHT, 0.0, true)
	player.call("_try_power", slot)
	await create_timer(0.75).timeout
	await _shot("2_cura")
	await create_timer(0.5).timeout
	await _shot("2_cura_b")
	check(float(player.get("health")) > 58.0, "o sopro cura (%.0f)" % float(player.get("health")))
	director.forms._shift(player, 1, "tiger")
	await create_timer(0.3).timeout
	player.call("_try_power", 4)
	await create_timer(0.6).timeout
	check(player.get("form") == "", "a tecla 5 volta a humano")
	director.forms._shift(player, 1, "bear")
	await create_timer(0.3).timeout
	director.forms._forms[1]["until"] = 0.0
	await create_timer(0.3).timeout
	check(player.get("form") == "", "acabou o tempo, volta a humano")
	director.forms._shift(player, 1, "tiger")
	await create_timer(0.3).timeout
	player.call("deal_damage_from_server", 9999.0, home, 0.0, null)
	await create_timer(0.4).timeout
	check(player.get("form") == "" and player.get("avatar").visible, "caiu: volta a humano")


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(_tag + "_" + label + ".png"))

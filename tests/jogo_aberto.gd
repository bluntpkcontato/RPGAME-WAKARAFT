extends SceneTree
## Jogo de teste que fica aberto e recebe comandos (não abrir direto: usar tools/jogo.py, que explica tudo).
## Os pedidos chegam por arquivo na pasta passada em `--`; sem pedido o jogo fica pausado e quase não gasta.
const GameData = preload("res://scripts/game/game_data.gd")
const Talents = preload("res://scripts/game/talents.gd")

var director: Node
var player: Node3D
var hud: Variant
var rig: Node
var free_cam: Camera3D
var aim := Vector3.RIGHT
var out := ""            # pasta das fotos do pedido atual
var lines: PackedStringArray = []

var _box := ""
var _turn := 0           # pedido em andamento; um pedido estourado perde a vez
var _busy := false
var _failed := false
var _show_hud := false
var _freeze := false     # bichos parados
var _was_paused := false


func _initialize() -> void:
	_box = OS.get_cmdline_user_args()[0]
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	root.unfocusable = true
	process_frame.connect(_keep_quiet)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	director.set("save_path", _box.path_join("mundo-de-teste.save"))
	hud = current_scene.get_node("Interface/MultiplayerHud")
	rig = current_scene.get_node("CameraRig")
	rig.set_process_unhandled_input(false)
	rig.set_process_input(false)
	free_cam = Camera3D.new()
	free_cam.far = 600.0
	current_scene.add_child(free_cam)
	await _match("guardian", "")
	_write("pronto.json", {"pid": OS.get_process_id(), "ms": Time.get_ticks_msec()})
	print("PRONTO ", Time.get_ticks_msec(), " ms")
	_listen()


## O usuário está usando o PC: nada de prender o mouse, tocar som ou aparecer na tela dele.
func _keep_quiet() -> void:
	AudioServer.set_bus_mute(0, true)
	if root.mode != Window.MODE_WINDOWED or root.position.x > -2000:
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1280, 720)
		root.position = Vector2i(-4000, 100)
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(rig):
		rig.set("_window_focused", false)
	if _freeze and is_instance_valid(director):
		for e: Node in director.call("get_enemies"):
			e.set_physics_process(false)


func _listen() -> void:
	_sleep(true)
	while true:
		await process_frame
		var path := _box.path_join("pedido.json")
		if not FileAccess.file_exists(path):
			continue
		var ask: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		DirAccess.remove_absolute(path)
		if not ask is Dictionary:
			continue
		_sleep(false)
		_turn += 1
		_busy = true
		_failed = false
		lines = []
		out = str(ask["pasta"])
		DirAccess.make_dir_recursive_absolute(out)
		_serve(_turn, ask["comandos"])
		var limit := Time.get_ticks_msec() + int(float(ask["limite"]) * 1000.0)
		while _busy and Time.get_ticks_msec() < limit:
			await process_frame
		if _busy:
			_turn += 1
			_failed = true
			lines.append("FALHOU: o comando não terminou no limite (erro de script no log?)")
		for key: String in ["move_left", "move_right", "move_forward", "move_back", "jump", "walk"]:
			Input.action_release(key)
		_write("resposta-%s.json" % ask["id"], {"ok": not _failed, "linhas": lines})
		_sleep(true)


func _sleep(on: bool) -> void:
	if on:
		_was_paused = paused
	paused = true if on else _was_paused
	Engine.max_fps = 10 if on else 60


func _write(file: String, data: Dictionary) -> void:
	var path := _box.path_join(file)
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(path + ".tmp", path)


func _serve(turn: int, commands: Array) -> void:
	for c: Array in commands:
		await _do(str(c[0]), c.slice(1))
		if turn != _turn:
			return
		if _failed:
			break
	_busy = false


func say(text: Variant) -> void:
	lines.append(str(text))


func fail(text: String) -> void:
	_failed = true
	lines.append("FALHOU: " + text)


func check(ok: bool, text: String) -> void:
	lines.append(("PASS " if ok else "FAIL ") + text)
	if not ok:
		_failed = true


func wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _need(a: Array, n: int, usage: String) -> bool:
	if a.size() < n:
		fail("uso: " + usage)
	return a.size() >= n


func _do(name: String, a: Array) -> void:
	match name:
		"zera":
			await _match(str(a[0]) if a.size() > 0 else str(player.get("class_id")), str(a[1]) if a.size() > 1 else "")
		"classe":
			if _need(a, 1, "classe <id> [estilo]"):
				await _match(str(a[0]), str(a[1]) if a.size() > 1 else "")
		"nivel":
			if _need(a, 1, "nivel <n>"):
				_level(int(a[0]))
		"estilo":
			if _need(a, 1, "estilo <id>"):
				_style(str(a[0]))
		"vai":
			if _need(a, 2, "vai <x> <z>"):
				await _go(Vector3(float(a[0]), 0, float(a[1])))
		"vila":
			if _need(a, 2, "vila <x> <z>  (medidas a partir do centro da vila)"):
				await _go(GameData.VILLAGE_CENTER + Vector3(float(a[0]), 0, float(a[1])))
		"mira":
			if _need(a, 2, "mira <x> <z>  (direção)"):
				aim = Vector3(float(a[0]), 0, float(a[1])).normalized()
				player.call("_face", aim, 0.0, true)
		"bicho":
			if _need(a, 1, "bicho <tipo> [distância] [quantos]"):
				await _creature(str(a[0]), float(a[1]) if a.size() > 1 else 3.0, int(a[2]) if a.size() > 2 else 1)
		"parados":
			_freeze = a.is_empty() or str(a[0]) != "nao"
			if not _freeze:
				for e: Node in director.call("get_enemies"):
					e.set_physics_process(true)
		"limpa":
			for e: Node in director.call("get_enemies"):
				e.queue_free()
			await process_frame
		"golpe":
			await _blow(int(a[0]) if a.size() > 0 else 0)
		"poder":
			if _need(a, 1, "poder <1 a 5>"):
				await _power(int(a[0]) - 1)
		"segura":
			if _need(a, 2, "segura <ação> <segundos>"):
				if not InputMap.has_action(str(a[0])):
					fail("ação desconhecida: %s" % a[0])
					return
				Input.action_press(str(a[0]))
				await wait(float(a[1]))
				Input.action_release(str(a[0]))
		"espera":
			await wait(float(a[0]) if a.size() > 0 else 0.5)
		"hora":
			if _need(a, 1, "hora <dia|tarde|noite>"):
				_hour(str(a[0]))
		"hud":
			_show_hud = a.is_empty() or str(a[0]) != "nao"
		"zoom":
			if _need(a, 1, "zoom <distância>"):
				rig.set("_user_zoom", float(a[0]))
				rig.set("_topdown_dist", float(a[0]))
				rig.call("set_target", player, true)
		"foto":
			if _need(a, 1, "foto <nome>"):
				(rig.get_node("Camera3D") as Camera3D).make_current()
				await shot(str(a[0]))
		"perto":
			if _need(a, 1, "perto <nome> [graus em volta] [distância] [altura]"):
				var turn := deg_to_rad(float(a[1]) if a.size() > 1 else 0.0)
				var front := -(player.get("visual_root") as Node3D).global_basis.z
				var from := front.rotated(Vector3.UP, turn) * (float(a[2]) if a.size() > 2 else 4.0)
				var middle := player.global_position + Vector3.UP * 1.0
				await _air(middle + from + Vector3.UP * (float(a[3]) if a.size() > 3 else 0.6), middle, 40.0, str(a[0]))
		"ar":
			if _need(a, 7, "ar <nome> <x> <y> <z> <alvo x> <alvo y> <alvo z> [abertura]"):
				await _air(Vector3(float(a[1]), float(a[2]), float(a[3])), Vector3(float(a[4]), float(a[5]), float(a[6])),
						float(a[7]) if a.size() > 7 else 40.0, str(a[0]))
		"estado":
			_state()
		"recarrega":
			if _need(a, 1, "recarrega <res://arquivo.gd ou .gdshader>"):
				_reload(str(a[0]))
		"roda":
			if _need(a, 1, "roda <arquivo.gd com func run(j)>"):
				await _run_file(str(a[0]), a.slice(1))
		_:
			fail("comando desconhecido: " + name)


## Partida nova sem recarregar o mundo: bichos, missões, mochila e nível voltam ao começo.
func _match(class_id: String, style: String) -> void:
	if not GameData.CLASSES.has(class_id):
		fail("classe desconhecida: %s (%s)" % [class_id, ", ".join(GameData.CLASSES.keys())])
		return
	var net := root.get_node("NetworkManager")
	paused = false
	if bool(net.call("is_session_active")):
		net.call("leave_game")
		for i in 4:
			await process_frame
	_freeze = false
	hud.hero_select.select_class(class_id)
	hud._on_hero_changed(class_id)
	hud.name_input.text = "Teste"
	hud.port_input.text = str(47600 + OS.get_process_id() % 300)
	hud.start_host()
	var limit := Time.get_ticks_msec() + 60000
	while current_scene.get_node("Players").get_child_count() == 0:
		await process_frame
		if Time.get_ticks_msec() > limit:
			fail("a partida não abriu")
			return
	player = current_scene.get_node("Players").get_child(0)
	(rig.get_node("Camera3D") as Camera3D).make_current()
	aim = Vector3.RIGHT
	_hour("dia")
	if not style.is_empty():
		_style(style)
	await _go(Vector3(0, 0, 9))
	if str(player.get("class_id")) != class_id:
		fail("pedi %s e veio %s" % [class_id, player.get("class_id")])


func _level(level: int) -> void:
	var xp := 0
	for i in range(1, level):
		xp += Talents.xp_to_next(i)
	var missing: int = xp - int(director.call("xp_of", 1))
	if missing > 0:
		director.call("grant_xp", missing)
	if int(director.call("level_of", 1)) != level:
		fail("nível ficou em %s (para baixar, use zera antes)" % director.call("level_of", 1))


func _style(style: String) -> void:
	var known: Array = GameData.CLASS_STYLES.get(str(player.get("class_id")), [])
	if not style in known:
		fail("estilo desconhecido: %s (%s)" % [style, ", ".join(known)])
		return
	director.call("learn_style", 1, style)
	director.call("set_style", 1, style)


func _hour(which: String) -> void:
	var phase: String = {"dia": "day", "tarde": "dusk", "noite": "night"}.get(which, "")
	if phase.is_empty():
		fail("hora desconhecida: " + which)
		return
	if str(director.get("phase")) != phase:
		director.call("_enter_phase", phase)
	director.set("phase_time", float(director.get("phase_length")) * 0.4)


func _go(at: Vector3) -> void:
	player.global_position = WorldTerrain.snap(at) + Vector3.UP * 0.1
	player.set("velocity", Vector3.ZERO)
	player.reset_physics_interpolation()
	player.call("_face", aim, 0.0, true)
	rig.call("set_target", player, true)
	await wait(0.3)


func _creature(kind: String, away: float, count: int) -> void:
	if not GameData.ENEMIES.has(kind):
		fail("bicho desconhecido: %s (%s)" % [kind, ", ".join(GameData.ENEMIES.keys())])
		return
	var side := aim.cross(Vector3.UP)
	for i in count:
		var at := player.global_position + aim * away + side * (i - (count - 1) * 0.5) * 1.6
		if director.call("_spawn_creature", kind, WorldTerrain.snap(at)) == null:
			fail("não nasceu: " + kind)
	await wait(0.2)


func _health() -> float:
	var sum := 0.0
	for e: Node in director.call("get_enemies"):
		sum += float(e.get("health"))
	return sum


func _blow(button: int) -> void:
	var before := _health()
	player.call("_face", aim, 0.0, true)
	player.set("attack_cooldown", 0.0)
	player.call("_try_attack", button)
	await wait(0.05)
	say("golpe %d: espera %.2f s, vida dos bichos %.0f" % [button, player.get("attack_cooldown"), before])


func _power(slot: int) -> void:
	var bar: Array = director.call("equipped_powers", 1, player.get("class_id"))
	if slot < 0 or slot >= bar.size() or str(bar[slot]).is_empty():
		fail("não há poder na casa %d: %s" % [slot + 1, bar])
		return
	player.set("mana", 9999.0)
	player.get("power_cooldowns")[slot] = 0.0
	player.set("_cast_lock", 0.0)
	player.set("_power_asked", 0.0)
	player.call("_face", aim, 0.0, true)
	player.call("_try_power", slot)
	await wait(0.1)
	var started: bool = float(player.get("power_cooldowns")[slot]) > 0.0 or not str(player.get("form")).is_empty()
	say("poder %d (%s): %s" % [slot + 1, bar[slot], "saiu" if started else "NÃO saiu"])
	if not started:
		_failed = true


func _air(from: Vector3, to: Vector3, fov: float, name: String) -> void:
	free_cam.global_position = from
	free_cam.look_at(to)
	free_cam.fov = fov
	free_cam.make_current()
	await shot(name)
	(rig.get_node("Camera3D") as Camera3D).make_current()


## A foto sai já no próximo quadro, para pegar o golpe no ar. A interface é religada pelo jogo a cada quadro,
## por isso some só na hora de desenhar.
func shot(name: String) -> void:
	var hidden: Array = []
	var hide := func() -> void:
		var things: Array = current_scene.get_node("Interface").get_children()
		if free_cam.current:
			things.append(player.get_node_or_null("NameLabel"))
		for thing: Variant in things:
			if thing != null and thing.get("visible") == true:
				thing.set("visible", false)
				if not thing in hidden:
					hidden.append(thing)
	if not _show_hud:
		RenderingServer.frame_pre_draw.connect(hide)
	await process_frame
	await RenderingServer.frame_post_draw
	var path := out.path_join(name + ".png")
	var error := root.get_texture().get_image().save_png(path)
	if not _show_hud:
		RenderingServer.frame_pre_draw.disconnect(hide)
	for thing: Variant in hidden:
		thing.set("visible", true)
	if error != OK:
		fail("foto não gravada: " + path)
	else:
		say("foto " + path)


func _state() -> void:
	var near: Array = director.call("get_enemies")
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(player.global_position) < b.global_position.distance_squared_to(player.global_position))
	var enemies: Array = near.map(func(e: Node3D) -> String:
		return "%s %.0f/%.0f a %.1f m" % [e.get("kind"), e.get("health"), e.get("max_health"), e.global_position.distance_to(player.global_position)])
	say("classe %s, estilo %s, forma '%s', nível %s" % [player.get("class_id"), player.get("style"), player.get("form"), director.call("level_of", 1)])
	say("lugar %s, vida %s, mana %s, hora %s" % [player.global_position, player.get("health"), player.get("mana"), director.get("phase")])
	say("barra %s" % [director.call("equipped_powers", 1, player.get("class_id"))])
	say("bichos %d: %s" % [enemies.size(), "; ".join(enemies.slice(0, 12))])


## Troca o código de um arquivo com o jogo aberto. Vale para corpo de função e sombreador; constante copiada
## por outro arquivo, cena, textura e mapa só mudam reabrindo.
func _reload(path: String) -> void:
	if not ResourceLoader.exists(path):
		fail("não existe: " + path)
		return
	var res := load(path)
	var text := FileAccess.get_file_as_string(path)
	if res is Shader:
		res.code = text
	elif res is GDScript:
		res.source_code = text
		var error: Error = res.reload(true)
		if error != OK:
			fail("%s não compilou: %s" % [path, error_string(error)])
			return
	else:
		fail("só .gd e .gdshader trocam com o jogo aberto; reabra para " + path)
		return
	say("trocado " + path)


## Para o que não tem comando: um .gd qualquer com `func run(j)`; `j` é este arquivo (j.player, j.director, j.shot, j.check).
func _run_file(path: String, args: Array) -> void:
	var script := GDScript.new()
	script.source_code = FileAccess.get_file_as_string(path)
	if script.source_code.is_empty() or script.reload() != OK:
		fail("não abriu ou não compilou: " + path)
		return
	var thing: Variant = script.new()
	if args.is_empty():
		await thing.run(self)
	else:
		await thing.run(self, args)
	if thing is Node:
		thing.queue_free()

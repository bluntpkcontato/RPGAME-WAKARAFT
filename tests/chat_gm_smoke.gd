extends SceneTree
## Conversa e comandos de GM, sozinho, com teclado de verdade.
##   godot [--headless] --path . --script res://tests/chat_gm_smoke.gd -- [pasta das fotos]
var GmCommands: GDScript     # depois do autoload: usa NetworkManager
const Data = preload("res://scripts/game/game_data.gd")
const CaveMaps = preload("res://scripts/world/cave_maps.gd")

var failed := 0
var lines: Array = []
var director: Node
var chat: Node
var box: Control
var me: Variant


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, text: String) -> void:
	print("PASS " if ok else "FAIL ", text)
	failed += int(not ok)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func key(code: Key, unicode := 0, shift := false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.unicode = unicode if down else 0
		e.shift_pressed = shift
		e.pressed = down
		root.push_input(e)
	await process_frame


func write(text: String) -> void:
	for letter: String in text:
		await key(OS.find_keycode_from_string(letter.to_upper()), letter.unicode_at(0))


func say(text: String) -> String:
	lines.clear()
	chat.get("_recent").clear()
	chat.call("send", text)
	await frames(2)
	return "" if lines.is_empty() else str(lines[-1][0]) + "|" + str(lines[-1][3])


func shot(out: String, title: String) -> void:
	if out.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(title + ".png"))


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else ""
	var temp := OS.get_environment("TEMP").path_join("ecos-chat-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp)
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	GmCommands = load("res://scripts/game/gm_commands.gd")
	director = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	director.set("save_path", temp.path_join("mundo.save"))
	director.set("character_save_dir", temp)
	director.set("account_save_dir", temp)
	chat = director.get("chat")
	chat.set("log_path", temp.path_join("registro.txt"))
	chat.connect("line_added", func(k: String, w: String, s: int, t: String) -> void: lines.append([k, w, s, t]))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Lúcio Teste"
	hud.port_input.text = str(57400 + OS.get_process_id() % 90)
	hud.start_host()
	await frames(40)
	me = current_scene.get_node("Players/1")
	box = current_scene.find_child("ChatBox", true, false)
	check(box != null and box.is_visible_in_tree(), "a conversa está na tela")

	# Teclado
	await key(KEY_ENTER)
	check(box.typing, "Enter abre")
	var at: Vector3 = me.global_position
	var field: LineEdit = box.get("_entry")
	await write("mil wasd")
	Input.action_press("move_forward")
	Input.action_press("jump")
	await frames(20)
	Input.action_release("move_forward")
	Input.action_release("jump")
	check(field.text == "mil wasd", "o texto entra no campo (%s)" % field.text)
	check((me.global_position - at).length() < 0.2, "o herói não anda nem pula")
	check(not current_scene.find_child("Inventory", true, false).visible and not current_scene.find_child("Talents", true, false).visible, "as letras não abrem telas")
	await key(KEY_ENTER)
	await frames(2)
	check(not box.typing and lines[-1].slice(0, 2) == ["say", "Lúcio Teste"], "Enter envia com o nome e fecha")
	await key(KEY_ENTER)
	await key(KEY_ESCAPE)
	check(not box.typing and not box.get_parent().call("is_menu_open"), "Esc fecha sem abrir o menu")
	await key(KEY_U, 117)
	check(box.typing and field.text.is_empty(), "U abre sem escrever a letra")
	await write("uau")
	check(box.typing and field.text == "uau", "a letra U escreve com a conversa aberta")
	await key(KEY_ESCAPE)
	await key(KEY_I, 105)
	await key(KEY_ENTER)
	check(not box.typing, "com a mochila aberta Enter não abre a conversa")
	await key(KEY_I, 105)
	await key(KEY_SLASH, 47)
	await write("cri")
	await key(KEY_TAB)
	check(field.text == "/criar ", "Tab completa o comando (%s)" % field.text)
	await write("golem")
	await shot(out, "sugestoes")
	await key(KEY_TAB)
	check(field.text.begins_with("/criar golem"), "Tab completa o monstro (%s)" % field.text)
	await key(KEY_ESCAPE)

	# Texto malicioso e excesso
	await say("[color=red]oi[/color]\nGM: falso")
	check(not str(lines[-1][3]).contains("\n") and (box.get("_log") as RichTextLabel).get_parsed_text().contains("[color=red]"), "código e quebra de linha viram texto comum")
	chat.get("_recent").clear()
	for i in 9:
		chat.call("send", "eco %d" % i)
	await frames(2)
	check(lines.filter(func(l: Array) -> bool: return l[0] == "say" and str(l[3]).begins_with("eco")).size() == 6, "excesso de mensagens é barrado")

	# Comandos
	check((await say("/voar")).begins_with("error"), "comando que não existe")
	await say("/nivel 20")
	check(director.call("level_of", 1) == 20, "nível 20")
	await say("/nivel 5")
	check(director.call("level_of", 1) == 5, "nível desce para 5")
	for bad: String in ["/nivel", "/nivel 99", "/nivel -3", "/nivel 99999999999999999999", "/item", "/item xyzxyz", "/ouro muito", "/criar", "/criar lobo 0", "/criar lobo 500", "/ir", "/ir lugarnenhum", "/hora", "/hora almoco", "/gm", "/expulsar Lúcio Teste", "/trazer todos", "/limpar -1", "/aviso", "/item ferro -5"]:
		var answer: String = await say(bad)
		check(answer.begins_with("error"), "recusa %s: %s" % [bad, answer])
	var gold := int(director.get("stash").get("gold", 0))
	await say("/ouro 500")
	check(int(director.get("stash")["gold"]) == gold + 500, "ouro +500")
	await say("/ouro -9999999")
	await say("/ouro -999999")
	check(int(director.get("stash")["gold"]) == 0, "ouro não fica negativo")
	var had := int(director.get("stash").get("iron", 0))
	await say("/item ferro 5")
	check(int(director.get("stash").get("iron", 0)) == had + 5, "5 de ferro")
	print(await say("/item bandagem 2"))
	check((await say("/item iron_armor")).begins_with("ok") and director.call("has_gear", 1, "iron_armor"), "armadura pelo código")
	me.health = 5.0
	await say("/curar")
	check(me.health == me.max_health, "curar")
	me.call("_go_down")
	await say("/curar")
	check(not me.downed and me.health == me.max_health, "curar levanta quem caiu")
	await say("/imortal")
	me.call("deal_damage_from_server", 50.0, me.global_position + Vector3.ONE)
	await frames(2)
	check(me.health == me.max_health and me.immortal, "imortal não perde vida")
	await say("/imortal")
	me.set("_invulnerable", 0.0)
	me.call("deal_damage_from_server", 20.0, me.global_position + Vector3.ONE)
	await frames(2)
	check(me.health < me.max_health, "desligado volta a doer")

	# Lugares: todos em chão firme, sem ficar preso
	await say("/imortal")
	var stuck: Array = []
	for place: String in GmCommands.places():
		var answer: String = await say("/ir " + place)
		await frames(6)
		var goal: Vector3 = GmCommands.places()[place]
		var p: Vector3 = me.global_position
		if not answer.begins_with("ok") or Vector2(p.x - goal.x, p.z - goal.z).length() > 22.0 or me.swimming or me.test_move(me.global_transform, Vector3.UP * 0.3):
			stuck.append("%s %s -> %s" % [place, goal, p])
	check(stuck.is_empty(), "%d lugares sem prender o herói %s" % [GmCommands.places().size(), stuck])

	# Monstros
	await say("/ir vila")
	await say("/limpar 200")
	await frames(2)
	var before := get_nodes_in_group("enemies").size()
	await say("/criar lobo 3 7")
	var mine := get_nodes_in_group("enemies").filter(func(e: Node) -> bool: return str(e.get("encounter")) == "gm")
	check(mine.size() == 3 and mine.all(func(e: Node) -> bool: return int(e.get("level")) == 7), "3 lobos de nível 7 (%d antes)" % before)
	await shot(out, "lobos")
	var xp := int(director.call("xp_of", 1))
	await say("/limpar")
	await frames(2)
	check(get_nodes_in_group("enemies").filter(func(e: Node) -> bool: return str(e.get("encounter")) == "gm").is_empty() and int(director.call("xp_of", 1)) == xp, "limpar tira sem dar experiência")
	for kind: String in GmCommands.monsters():
		if get_nodes_in_group("enemies").size() > 60:      # há mais espécies do que o limite de vivos
			await say("/limpar 200")
			await frames(2)
		var made: String = await say("/criar %s 1 1" % kind)
		if not made.begins_with("ok"):
			check(false, "criar %s: %s" % [kind, made])
	await say("/limpar 200")
	await frames(2)
	await say("/criar cave_troll")
	for e: Node in get_nodes_in_group("enemies"):
		if e.get("kind") == "cave_troll":
			e.call("take_damage", 99999.0, me)
	await frames(2)
	check((director.get("caves").get("beaten") as Dictionary).is_empty(), "chefe criado não abre o baú da caverna")

	# Hora
	var day := int(director.get("day"))
	for pair: Array in [["noite", "night"], ["dia", "day"], ["tarde", "dusk"], ["amanhecer", "dawn"]]:
		await say("/hora " + pair[0])
		check(director.get("phase") == pair[1], "hora " + pair[0])
	await frames(80)
	check((director.get("territories").get("cleared") as Dictionary).is_empty(), "limpar e amanhecer não conquistam acampamentos")
	check(int(director.get("day")) == day + 1, "o dia avança ao pular a noite")
	await say("/hora dia")
	check((await say("/salvar")).begins_with("ok") and FileAccess.file_exists(temp.path_join("mundo.save")), "salvar")
	await say("/quem")
	await say("/ajuda")
	check(str(lines[-1][3]).contains("/criar"), "ajuda lista os comandos")
	check(FileAccess.get_file_as_string(temp.path_join("registro.txt")).contains("/criar lobo 3 7"), "o registro guarda os comandos")
	await frames(10)
	await key(KEY_ENTER)
	await frames(10)
	await shot(out, "aberta")
	await key(KEY_ESCAPE)
	await say("Vamos para a cripta / crypt?")
	check((box.get("_log") as RichTextLabel).get_parsed_text().ends_with("cripta / crypt?"), "barra no meio da fala continua inteira")
	await frames(20)
	var panel: Control = box.get("_panel")
	check(panel.size.x <= 285.0 and panel.size.y <= 80.0, "fechada ocupa pouco (%s)" % panel.size)
	await shot(out, "fechada")
	print("CHAT_GM %s" % ("PASS" if failed == 0 else "FAIL (%d)" % failed))
	quit(int(failed > 0))

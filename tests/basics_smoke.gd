extends SceneTree
## Golpes básicos dos dois botões do mouse: dano, regras de cada um, troca na fogueira, nível e salvamento.
##   godot --headless --path . --script res://tests/basics_smoke.gd -- shield|dual|ice|bow|guns|grove|shadow [ids]
## ids (separados por vírgula): só esses golpes, para ir rápido.

const GameData = preload("res://scripts/game/game_data.gd")
const Basics = preload("res://scripts/game/basics.gd")
const CharacterSave = preload("res://scripts/game/character_save.gd")
const CLASS := {"shield": "guardian", "dual": "guardian", "ice": "arcanist", "bow": "ranger", "guns": "ranger", "grove": "druid", "shadow": "necromancer"}

var _failures := 0
var _director: Node
var _player: Node3D


func _initialize() -> void:
	create_timer(150).timeout.connect(func() -> void: print("BASICS FAIL tempo"); quit(2))
	await _run()
	print("BASICS ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var style := args[0] if not args.is_empty() else "shield"
	var key := Basics.key_of(style)
	_expect(Basics.clean({"shield": ["", ""], "x": ["", ""], "bow": ["swift", ""], "dual": 3}) == {"shield": ["", "block"], "bow": ["swift", ""], "dual": ["", "counter"]}, "Bad save is cleaned")
	_expect(Basics.clean(null) == {} and Basics.clean("lance") == {}, "Old characters start with the usual pair")
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	_director = current_scene.get_node("GameDirector")
	_director.set("autosave", false)
	_director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.hero_select.select_class(CLASS[style])
	hud._on_hero_changed(CLASS[style])
	hud.name_input.text = "Golpe"
	hud.port_input.text = str(57610 + CLASS.keys().find(style))
	hud.start_host()
	await _frames(10)
	_player = current_scene.get_node_or_null("Players/1") as Node3D
	_expect(_player != null, "Host spawned")
	if _player == null:
		return
	var fire := GameData.HEARTH_POS + Vector3(1.5, 0, 1.5)
	var last: Dictionary = Basics.LIST[key].filter(func(i: Dictionary) -> bool: return i.has("level"))[0] if style not in ["dual", "guns"] else {}
	if not last.is_empty():
		_player.global_position = fire
		_director.rpc_id(1, "request_basic", 1, last["id"])
		_expect(_director.call("basics_of", 1)[1] != last["id"], "%s waits for level %d" % [last["id"], last["level"]])
	_director.progress[1]["xp"] = 200000
	if style in ["dual", "guns"]:
		_director.call("learn_style", 1, style)
		if style == "dual":
			_director.gear[1] = ["tempered_weapon", "ember_blade", "frost_blade"]
			_director.rpc_id(1, "request_equip", "weapon", "ember_blade")
			_director.rpc_id(1, "request_equip", "shield", "frost_blade")
		else:
			_director.gear[1] = ["gilded_pistol"]
			_director.rpc_id(1, "request_equip", "weapon", "gilded_pistol")
	await create_timer(0.8).timeout
	_expect(str(_player.style) == style, "Style %s in use (%s)" % [style, _player.style])
	_expect(_player.basics == Basics.START[key], "Starts with %s" % [_player.basics])
	var here := WorldTerrain.snap(Vector3(0, 0, 9)) + Vector3.UP * 0.05
	var foes := [await _spawn([]), null]
	foes[1] = await _spawn(foes)
	var only := args[1].split(",") if args.size() > 1 else PackedStringArray()
	for item: Dictionary in Basics.LIST[key]:
		var id := str(item["id"])
		if not only.is_empty() and id not in only:
			continue
		if style == "guns":
			_director.get_node("Sidearms").call("fill", _player)
		for button in 2:
			if _director.call("basics_of", 1)[button] != id:
				_player.global_position = Vector3(60, WorldTerrain.height_at(60, 60), 60)
				_director.rpc_id(1, "request_basic", button, id)
				_expect(_director.call("basics_of", 1)[button] != id, "%s: no swap away from a fire" % id)
				_player.global_position = fire
				_director.rpc_id(1, "request_basic", button, id)
			var pair: Array = _director.call("basics_of", 1)
			_expect(pair[button] == id and pair[0] != pair[1], "'%s' on button %d (%s)" % [id, button, pair])
		await create_timer(0.7).timeout
		if bool(item.get("guard", false)):
			_expect(_player.guard_action() == "guard" and _player.basic_of(1).is_empty(), "%s answers to the right button" % id)
			continue
		var steps: Array = _player.basic_of(1)["steps"]
		var near := float(steps[0].get("slam", 1.9 if _player.basic_of(1)["type"] == "melee" else 3.0))
		_place(foes, here, near)
		var hurt := [0.0, 0.0]
		var spent := 0.0
		var hits := 0
		_player.set("health", 40.0)
		for i in maxi(steps.size(), 2):
			_player.global_position = here
			_player._knock = Vector3.ZERO
			_place(foes, here, near)
			_player.attack_cooldown = 0.0
			_player.locked_target = foes[0]
			_player.call("_face", Vector3.FORWARD, 0.0, true)
			var step: Dictionary = steps[i % steps.size()]
			_player.call("_try_attack", 1)
			spent += float(step["time"])
			await create_timer(float(step["contact"]) + 0.35).timeout
			for k in 2:
				var lost := 90000.0 - float(foes[k].get("health"))
				hurt[k] += lost
				if k == 0 and lost > 0.0:
					hits += 1
		_expect(hits == maxi(steps.size(), 2), "'%s': every blow landed (%d of %d), %.0f damage/s, second foe %.0f" % [id, hits, maxi(steps.size(), 2), hurt[0] / spent, hurt[1]])
		if id in ["groundbreaker", "lance", "vinewhip", "thrust", "rake", "skewer", "windblade", "dervish", "crossblade", "blast", "splinter", "piercer", "stone", "reap", "bonebolt", "skull"]:      # leques (shards, thornfan, blightfan) param no primeiro da fila
			_expect(hurt[1] > 0.0, "%s also hits the second foe" % id)
		if id == "shieldblade":
			_expect(float(_player._ward) > 2.0, "The bash raises auto-block")
		if id == "swift":
			_expect(int(_player._swift) == 2 and _player.attack_tempo() > 1.05, "Swift arrows speed up (%d)" % _player._swift)
		if id == "lifeseed":
			_expect(float(_player.get("health")) >= 58.0, "Seeds heal the most hurt (%.0f)" % float(_player.get("health")))
		if id == "longshot":
			var close: float = hurt[0] / 2.0
			var far := 0.0
			for turn in 6:      # procura uma direção sem obstáculo
				var way := Vector3.FORWARD.rotated(Vector3.UP, turn * TAU / 6.0)
				_player.global_position = here
				_place(foes, here, 3.0)
				foes[0].global_position = WorldTerrain.snap(here + way * 13.0)
				_player.attack_cooldown = 0.0
				_player.call("_face", way, 0.0, true)
				_player.call("_try_attack", 1)
				await create_timer(1.2).timeout
				far = 90000.0 - float(foes[0].get("health"))
				if far > 0.0:
					break
			_expect(far > close * 1.3, "Long shot grows with distance (%.0f -> %.0f)" % [close, far])
	if style == "shield":      # sem o bloqueio em nenhum botão, o direito não levanta o escudo
		_player.global_position = fire
		_director.rpc_id(1, "request_basic", 0, "")
		_director.rpc_id(1, "request_basic", 1, "shieldblade")
		await create_timer(0.7).timeout
		Input.action_press("guard")
		await create_timer(0.3).timeout
		_expect(not _player.blocking and _player.guard_action() == "", "No block option, no blocking")
		_expect(_player._combo_button == 1 and _player.attack_cooldown > 0.0, "Holding the right button attacks with its blow")
		Input.action_release("guard")
		_director.rpc_id(1, "request_basic", 1, "block")
		await create_timer(1.2).timeout
		Input.action_press("guard")
		await create_timer(0.3).timeout
		_expect(_player.blocking, "Block on the right button blocks")
		Input.action_release("guard")
	else:
		var second_id := str(Basics.LIST[key][1]["id"])
		_player.global_position = fire
		_director.rpc_id(1, "request_basic", 1, second_id)
		await create_timer(0.9).timeout
		_player._combo_button = 0
		_player.attack_cooldown = 0.0
		if style == "guns":
			_player.ammo = 4
			_player.reload_left = 0.0
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_RIGHT
		press.pressed = true
		Input.parse_input_event(press)
		await create_timer(0.15).timeout
		_expect(_player._combo_button == 1 and _player.attack_cooldown > 0.0, "The real right mouse button fires %s" % second_id)
		press = press.duplicate()
		press.pressed = false
		Input.parse_input_event(press)
		await create_timer(0.5).timeout
	# tela
	var window: Variant = get_first_node_in_group("talent_window")
	window.open_for(_player, _director)
	window.show_page(4)
	_expect(window._basic_box.visible and window._basic_box.find_children("Basic_*", "Control", true, false).size() == Basics.LIST[key].size(), "Tab shows every option")
	var second := str(Basics.LIST[key][1]["id"])
	_player.global_position = fire
	_director.rpc_id(1, "request_basic", 1, second)      # começa no direito, para a tela pôr no esquerdo
	_player.global_position = Vector3(60, WorldTerrain.height_at(60, 60), 60)
	_expect(not window.pick_basic(0, second), "Tab: closed away from the fire")
	_player.global_position = fire
	_expect(window.pick_basic(0, second) and _director.call("basics_of", 1)[0] == second, "Tab: by the fire it swaps")
	window.close_window()
	var dir := "user://basics_test_" + style
	_director.character_save_dir = dir
	_expect(_director.call("save_character", 1) == OK, "The game saves the character")
	_expect(Basics.clean(CharacterSave.load_character("Golpe", dir).get("progress", {}).get("basic")).get(key, [""])[0] == second, "The choice survives the save file")
	CharacterSave.delete_character("Golpe", dir)


func _place(foes: Array, here: Vector3, ahead: float) -> void:
	for i in 2:
		foes[i].global_position = WorldTerrain.snap(here + Vector3(0.05 * i, 0, -ahead - 0.75 * i))
		foes[i].set("max_health", 90000.0)
		foes[i].set("health", 90000.0)


func _spawn(skip: Array) -> Node3D:
	_director.call("_queue_spawn", "wolf", 0.0, 0)
	for i in 300:
		for enemy: Node in _director.call("get_enemies"):
			if enemy not in skip and str(enemy.get("kind")) == "wolf":
				enemy.set_physics_process(false)
				return enemy
		await process_frame
	return null


func _expect(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
	print("  ok  " if ok else "FAIL  ", label)


func _frames(count: int) -> void:
	for i in count:
		await process_frame

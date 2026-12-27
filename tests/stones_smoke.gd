extends SceneTree
## Pedras de poder: recarga, mana e dano do Q e dos poderes, troca só na fogueira, aba e salvamento.
##   godot --headless --path . --script res://tests/stones_smoke.gd -- guardian|arcanist|ranger

const GameData = preload("res://scripts/game/game_data.gd")
const Stones = preload("res://scripts/game/stones.gd")
const CharacterSave = preload("res://scripts/game/character_save.gd")

var _failures := 0
var _director: Node
var _player: Node3D


func _initialize() -> void:
	await _run()
	print("STONES ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var hero := args[0] if not args.is_empty() else "guardian"
	_expect(Stones.clean({"owned": ["x", "colosso", "colosso", 3], "worn": "tormenta"}) == {"owned": ["colosso"], "worn": ""}, "Bad save is cleaned")
	_expect(Stones.clean(null) == {"owned": [], "worn": ""}, "Old characters start without stones")
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	_director = current_scene.get_node("GameDirector")
	_director.set("autosave", false)
	_director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.hero_select.select_class(hero)
	hud._on_hero_changed(hero)
	hud.name_input.text = "Pedra"
	hud.port_input.text = str(57551 + ["guardian", "arcanist", "ranger"].find(hero))
	hud.start_host()
	await _frames(10)
	_player = current_scene.get_node_or_null("Players/1") as Node3D
	_expect(_player != null, "Host spawned")
	if _player == null:
		return
	_player.set_physics_process(false)
	_player.global_position = Vector3(0, WorldTerrain.height_at(0, 9), 9)
	var here := _player.global_position
	var foe: Node3D = await _spawn("troll")
	foe.set_physics_process(false)
	foe.set("max_health", 99999.0)
	foe.global_position = Vector3(0, WorldTerrain.height_at(0, 6.8), 6.8)
	var power: Dictionary = GameData.class_powers(hero, _director.call("style_of", 1))[0]
	var special: Dictionary = _player.kit["special"]
	var plain := await _cast(foe, power, here)
	_director.rpc_id(1, "request_stone", "colosso")
	_expect(_director.call("stone_of", 1) == "", "Cannot wear a stone one does not have")
	for id: String in Stones.ORDER:
		_expect(_director.call("give_stone", 1, id) and not _director.call("give_stone", 1, id), id + ": given once")
	_expect(_director.call("stone_of", 1) == Stones.ORDER[0], "Only the first goes on by itself")
	for id: String in Stones.ORDER:
		var info: Dictionary = Stones.STONES[id]
		if _director.call("stone_of", 1) != id:
			_player.global_position = Vector3(60, WorldTerrain.height_at(60, 60), 60)
			_director.rpc_id(1, "request_stone", id)
			_expect(_director.call("stone_of", 1) != id, id + ": no swap away from a fire")
			_player.global_position = GameData.HEARTH_POS + Vector3(1.5, 0, 1.5)
			_director.rpc_id(1, "request_stone", id)
			_expect(_director.call("stone_of", 1) == id, id + ": swaps by the fire")
			_player.global_position = here
		var got := await _cast(foe, power, here)
		for i in 2:
			var what: String = ["cooldown", "mana"][i]
			_expect(absf(got[i] / plain[i] - float(info[what])) < 0.01, "%s: power %s x%.2f" % [id, what, got[i] / plain[i]])
		_expect(absf(got[2] / plain[2] - float(info["damage"])) < 0.12, "%s: power damage %.1f -> %.1f (x%.2f)" % [id, plain[2], got[2], got[2] / plain[2]])
		_set_mana(500.0)
		_player.special_cooldown = 0.0
		_player.call("_try_special")
		_expect(is_equal_approx(float(_player.special_cooldown), float(special["cooldown"]) * float(info["cooldown"])), "%s: Q recharge %.1f s" % [id, float(_player.special_cooldown)])
		_expect(absf(500.0 - float(_player.mana) - float(special["mana"]) * float(info["mana"])) < 0.05, "%s: Q costs %.1f" % [id, 500.0 - float(_player.mana)])
		await create_timer(0.8).timeout
	# aba Pedras
	var window: Variant = get_first_node_in_group("talent_window")
	window.open_for(_player, _director)
	window.show_page(3)
	var card: Node = window._stone_box.get_node("Stone_colosso").find_child("Use", true, false)
	_expect(card is Button and (card as Button).disabled, "Tab: away from the fire the button is locked")
	_player.global_position = GameData.HEARTH_POS + Vector3(1.5, 0, 1.5)
	window._refresh()
	card = window._stone_box.get_node("Stone_tormenta").find_child("Use", true, false)
	_expect(not (card as Button).disabled, "Tab: by the fire it opens")
	(card as Button).pressed.emit()
	_expect(_director.call("stone_of", 1) == "tormenta", "Tab: the button swaps")
	_expect(window.wear_stone("") and _director.call("stone_of", 1) == "", "Tab: the stone can come off")
	window.wear_stone("colosso")
	window.close_window()
	# salvamento em arquivo
	var dir := "user://stones_test"
	_director.character_save_dir = dir
	_expect(_director.call("save_character", 1) == OK, "The game saves the character")
	var back: Dictionary = CharacterSave.load_character("Pedra", dir)
	_expect(Stones.clean(back.get("progress", {}).get("stones")) == {"owned": ["tormenta", "colosso"], "worn": "colosso"}, "Stones survive the save file")
	CharacterSave.delete_character("Pedra", dir)


## [recarga, mana gasta, dano médio] de um poder no alvo parado.
func _cast(foe: Node3D, power: Dictionary, here: Vector3) -> Array:
	var id := str(power["id"])
	_director.power_bar[1] = [id, "", "", "", ""]
	var total := 0.0
	var out := [0.0, 0.0, 0.0]
	for i in 2:
		_player.global_position = here
		foe.set("health", 99999.0)
		foe.set("marks", 0)
		_director.get_node("Powers")._ready_at.clear()
		_set_mana(500.0)
		_player.power_cooldowns[0] = 0.0
		_director._rpg_rng.seed = 11 + i     # mesmos dados para todas as pedras
		seed(11 + i)
		_director.get_node("Powers").rpc_id(1, "request", 0, Vector3.FORWARD, foe.global_position)
		out[0] = float(_player.power_cooldowns[0])
		out[1] = 500.0 - float(_player.mana)
		await create_timer(2.6 if id == "rain" else 1.3).timeout
		total += 99999.0 - float(foe.get("health"))
	out[2] = total / 2.0
	return out


func _set_mana(value: float) -> void:
	_player.passive_points = 0      # sem o Eco Arcano, que tem teste próprio (passives_smoke)
	_player.max_mana = 500.0
	_player.mana = value


func _clean(list: Array) -> void:
	for e: Node3D in list:
		e.call("consume_marks")
		e.set("_rooted", 0.0)
	_director._weapon_dots.clear()
	_heal(list)


func _heal(list: Array) -> void:
	for e: Node3D in list:
		e.set("max_health", 5000.0)
		e.set("health", 5000.0)


func _lost(e: Node3D) -> float:
	return 5000.0 - float(e.get("health"))


func _spawn(kind: String, skip: Array = []) -> Node3D:
	_director.call("_queue_spawn", kind, 0.0, 0)
	var found: Array = [null]
	await _wait(func() -> bool:
		for enemy: Node in _director.call("get_enemies"):
			if enemy not in skip and str(enemy.get("kind")) == kind:
				found[0] = enemy
				return true
		return false, 3.0)
	if found[0] != null:
		(found[0] as Node).set_physics_process(false)
	return found[0]


func _expect(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
	print("  ok  " if ok else "FAIL  ", label)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _wait(pred: Callable, seconds: float) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit:
		if pred.call():
			return true
		await process_frame
	return pred.call()

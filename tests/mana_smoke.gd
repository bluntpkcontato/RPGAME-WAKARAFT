extends SceneTree
## Mana: só o golpe básico devolve (uma vez por golpe), regeneração por nível e Inteligência nos poderes.
##   godot --headless --path . --script res://tests/mana_smoke.gd -- guardian|ranger

const GameData = preload("res://scripts/game/game_data.gd")

var _failures := 0
var _director: Node
var _player: Node3D


func _initialize() -> void:
	await _run()
	print("MANA ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var hero := args[0] if not args.is_empty() else "guardian"
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	_director = current_scene.get_node("GameDirector")
	_director.set("autosave", false)
	_director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.hero_select.select_class(hero)
	hud._on_hero_changed(hero)
	hud.name_input.text = "Mana"
	hud.port_input.text = "57533"
	hud.start_host()
	await _frames(10)
	_player = current_scene.get_node_or_null("Players/1") as Node3D
	_expect(_player != null, "Host spawned")
	if _player == null:
		return
	# regeneração por nível
	await create_timer(0.7).timeout
	var base := float(_player.get("_mana_regen"))
	_director.progress[1]["xp"] = 9000000
	await create_timer(0.7).timeout
	var levels := int(_director.call("level_of", 1)) - 1
	_expect(levels > 0 and absf(float(_player.get("_mana_regen")) / base - (1.0 + 0.04 * levels)) < 0.01, "Regen grows with level (%.1f -> %.1f)" % [base, float(_player.get("_mana_regen"))])

	_player.set_physics_process(false)      # sem regeneração no meio das medidas
	_player.global_position = Vector3(0, WorldTerrain.height_at(0, 6), 6)
	var here := _player.global_position
	var foes: Array = []
	for i in 3:
		var e: Node3D = await _spawn("wolf", foes)
		foes.append(e)
		e.set_physics_process(false)
		e.set("health", 99999.0)
		var spot := here + Vector3((i - 1) * 0.7, 0, -1.3)
		e.global_position = Vector3(spot.x, WorldTerrain.height_at(spot.x, spot.z), spot.z)
	var steps: Array = _player.kit["basic"]["steps"]
	for i in 3:
		var want: float = GameData.BASIC_MANA_RATE * float(steps[i]["time"])
		var before := _set_mana(10.0)
		_director.call("resolve_attack", _player, i, here, Vector3.FORWARD, foes[1].global_position + Vector3(0, 0.7, 0))
		await create_timer(0.5).timeout
		_expect(_hurt(foes) and absf(float(_player.mana) - before - want) < 0.05, "Basic %d gives %.2f once (got %.2f)" % [i + 1, want, float(_player.mana) - before])
	# poder de vários acertos: gasta e não devolve
	var id := "whirl" if hero == "guardian" else "rain"
	var power: Dictionary = {}
	for p: Dictionary in GameData.class_powers(hero, str(_director.call("style_of", 1))):
		if str(p["id"]) == id:
			power = p
	_director.power_bar[1] = [id, "", "", "", ""]
	for e: Node3D in foes:
		e.set("health", 99999.0)
	_set_mana(60.0)
	_director.get_node("Powers").rpc_id(1, "request", 0, Vector3.FORWARD, foes[1].global_position)
	_expect(is_equal_approx(float(_player.power_cooldowns[0]), float(power["cooldown"])), "Full recharge without Intelligence")
	await create_timer(3.0).timeout
	_expect(_hurt(foes) and absf(float(_player.mana) - (60.0 - float(power["mana"]))) < 0.05, "%s costs %d and gives nothing back (%.1f left)" % [id, int(power["mana"]), float(_player.mana)])
	# Inteligência
	_director.progress[1]["attrs"] = {"int": 10}
	var got := float(_director.call("power_cooldown", 1, power))
	_expect(is_equal_approx(got, float(power["cooldown"]) * 0.8), "10 Intelligence: %.1f s -> %.1f s" % [float(power["cooldown"]), got])
	_director.get_node("Powers")._ready_at.clear()
	_set_mana(60.0)
	_director.get_node("Powers").rpc_id(1, "request", 0, Vector3.FORWARD, foes[1].global_position)
	_expect(is_equal_approx(float(_player.power_cooldowns[0]), got), "The hero receives the shorter recharge")


func _set_mana(value: float) -> float:
	_player.mana = value
	return value


func _hurt(list: Array) -> bool:
	return list.any(func(e: Node3D) -> bool: return float(e.get("health")) < 99999.0)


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

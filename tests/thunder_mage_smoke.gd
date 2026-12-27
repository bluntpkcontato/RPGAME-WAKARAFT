extends SceneTree
## Arcanista de raio: Carga (salto e raio do céu), Descarga e os cinco poderes.
##   godot --headless --path . --script res://tests/thunder_mage_smoke.gd

const GameData = preload("res://scripts/game/game_data.gd")

var _failures := 0
var _director: Node
var _player: Node3D


func _initialize() -> void:
	var ok := await _run()
	if not ok:
		_failures += 1
	print("THUNDER MAGE ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> bool:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	_director = current_scene.get_node("GameDirector")
	_director.set("autosave", false)
	_director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.hero_select.select_class("arcanist")
	hud.hero_select.select_element("thunder")
	_expect(hud.hero_select._title.text.contains("Raio"), "Creator shows the lightning texts")
	hud._on_hero_changed("arcanist")
	hud._new_style = hud.hero_select.style
	hud.name_input.text = "Faisca"
	hud.port_input.text = "57484"
	hud.start_host()
	await _frames(10)
	_player = current_scene.get_node_or_null("Players/1") as Node3D
	_expect(_player != null, "Host spawned")
	if _player == null:
		return false
	_expect(_director.call("style_of", 1) == "thunder" and _player.kit["special"]["id"] == "discharge", "Starts with the lightning kit")
	_expect(_director.call("equipped_powers", 1, "arcanist")[0] == "thunderclap", "First power on the bar is the Thunderclap")
	_director.progress[1]["xp"] = 9000000
	_player.global_position = Vector3(0, WorldTerrain.height_at(0, 6), 6)
	var here := _player.global_position

	var a := await _spawn("troll")
	var b := await _spawn("troll", [a])
	var c := await _spawn("troll", [a, b])
	if a == null or b == null or c == null:
		return false
	var trio := [a, b, c]
	a.global_position = here + Vector3(0, 0, -3)
	b.global_position = here + Vector3(3, 0, -3)
	c.global_position = here + Vector3(-3.4, 0, -3)
	_heal(trio)
	await _frames(2)
	_director.call("resolve_attack", _player, 0, here, Vector3.FORWARD, a.global_position + Vector3(0, 0.9, 0))
	await _wait(func() -> bool: return int(a.get("marks")) > 0, 2.0)
	_expect(int(a.get("marks")) == 1 and int(a.get("mark_kind")) == 2, "Spark leaves a Charge")
	_expect(_lost(b) > 3.0 and _lost(c) == 0.0, "Charge leaps to one neighbour only (%.0f)" % _lost(b))
	_expect(int(b.get("marks")) == 0, "The leap does not mark, so it cannot loop")
	_heal(trio)
	a.call("apply_slow", 3.0)
	_director.call("_mark_enemy", a, _player)
	_expect(_lost(b) > 3.0 and _lost(c) > 3.0, "On a slowed enemy the Charge leaps to two")
	a.set("_slow", 0.0)
	_director.call("_mark_enemy", a, _player)
	_expect(int(a.get("marks")) == 3, "Three Charges fit")
	_heal(trio)
	_director.call("_mark_enemy", a, _player)
	_expect(int(a.get("marks")) == 0, "The next blow spends the Charges")
	await create_timer(0.3).timeout
	_expect(_lost(a) >= 23.0 and float(a.get("_rooted")) > 0.0, "and calls lightning from the sky (%.0f)" % _lost(a))
	await create_timer(0.5).timeout
	_expect(int(a.get("marks")) == 0, "The sky bolt does not charge again")

	# Descarga: em volta fere todos; longe, só quem tem Carga.
	a.global_position = here + Vector3(0, 0, -2.4)
	b.global_position = here + Vector3(7.5, 0, 0)
	c.global_position = here + Vector3(-7.5, 0, 0)
	for i in 2:
		_director.call("_mark_enemy", b, _player)
	_heal(trio)
	_player.mana = 9999.0
	_director.call("resolve_special", _player, here, Vector3.FORWARD)
	_expect(_lost(a) > 15.0 and _lost(b) > 25.0 and _lost(c) == 0.0, "Discharge reaches the Charged far away (%.0f %.0f %.0f)" % [_lost(a), _lost(b), _lost(c)])
	_expect(int(b.get("marks")) == 0, "and bursts their Charge")
	_director.call("_mark_enemy", b, _player)
	b.call("consume_marks")

	for power: Dictionary in GameData.classic_powers("arcanist", "thunder"):
		for e: Node3D in trio:
			e.call("consume_marks")
		a.global_position = here + Vector3(0, 0, -2.4)
		b.global_position = here + Vector3(1.6, 0, -4.6)
		c.global_position = here + Vector3(12, 0, 8)
		_heal(trio)
		var travel := Vector3.FORWARD * 7.0 if power.has("move") else Vector3.ZERO
		_director.get_node("Powers").call("_cast", power, _player, 1, Vector3.FORWARD, a.global_position, travel)
		await create_timer(float(power["delay"]) + 0.6).timeout
		if power["id"] != "storm":       # os raios da Tempestade caem ao acaso
			_expect(_lost(a) >= float(power["damage"]) * 0.9 and int(a.get("marks")) > 0, "%s hurts and charges (%.0f)" % [power["id"], _lost(a)])
		if power["id"] == "chain":
			_expect(_lost(b) >= 25.0 and _lost(c) == 0.0, "chain goes on to the next one near (%.0f)" % _lost(b))
		await create_timer(float(power.get("duration", 0.0)) + 0.2).timeout
		if power["id"] == "storm":
			_expect(_lost(a) + _lost(b) >= 100.0, "storm strikes who is inside (%.0f, %.0f)" % [_lost(a), _lost(b)])
		_expect(_lost(c) == 0.0, "%s spares who is far" % power["id"])

	a.set("_rooted", 0.0)
	_heal(trio)
	_director.get_node("Powers").call("static_shock", a.global_position, 2.9, 14.0, _player)
	_expect(_lost(a) >= 12.0 and float(a.get("_rooted")) > 0.5, "Static Step roots")

	# O passo pelo caminho real: pedido do dono, com deslocamento do herói.
	_player.global_position = here
	_player.mana = 9999.0
	_player.max_mana = 9999.0
	_director.power_bar[1] = ["boltstep", "", "", "", ""]
	await _frames(3)
	# lado mais livre em volta, com um inimigo bem no caminho
	var powers := _director.get_node("Powers")
	var step: Dictionary = GameData.class_powers("arcanist", "thunder")[3]
	var way := Vector3.FORWARD
	for i in 16:
		var other := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0)
		if powers.call("_travel", step, here, other, here).length() > powers.call("_travel", step, here, way, here).length():
			way = other
	var planned: float = powers.call("_travel", step, here, way, here).length()
	a.global_position = here + way * 2.5
	_heal(trio)
	powers.rpc_id(1, "request", 0, way, here + way * 7.0)
	await create_timer(0.7).timeout
	var moved := Vector2(_player.global_position.x - here.x, _player.global_position.z - here.z).length()
	_expect(planned > 5.0 and absf(moved - planned) < 0.8 and _lost(a) > 20.0, "Lightning Step passes through the enemy (%.1f of %.1f m)" % [moved, planned])
	_expect(GameData.clean_style("ranger", "thunder") == "bow", "Other classes cannot take lightning")
	_director.call("_record_character", 1)
	_expect((_director.get("_characters").values()[0]["progress"] as Dictionary).get("style") == "thunder", "Element goes into the save")
	root.get_node("NetworkManager").call("leave_game")
	await _frames(4)
	return true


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

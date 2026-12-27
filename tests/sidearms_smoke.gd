extends SceneTree
## Patrulheiro de armas duplas: troca pela arma, munição, recarga no tempo, técnica, especial e poderes.
##   godot --headless --path . --script res://tests/sidearms_smoke.gd

const GameData = preload("res://scripts/game/game_data.gd")

var _failures := 0
var _director: Node
var _player: Node3D


func _initialize() -> void:
	if not await _run():
		_failures += 1
	print("SIDEARMS ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> bool:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	_director = current_scene.get_node("GameDirector")
	_director.set("autosave", false)
	_director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.hero_select.select_class("ranger")
	hud._on_hero_changed("ranger")
	hud.name_input.text = "Garrucha"
	hud.port_input.text = "57493"
	hud.start_host()
	await _frames(10)
	_player = current_scene.get_node_or_null("Players/1") as Node3D
	_expect(_player != null, "Host spawned")
	if _player == null:
		return false
	var guns := _director.get_node("Sidearms")
	_expect(_style() == "bow", "Starts with the bow")
	_director.gear[1] = ["thorn_bow", "gilded_pistol", "briar_handbow", "bronze_handbow", "flare_pistol"]
	_equip("weapon", "gilded_pistol")
	_expect(_style() == "bow" and _director.call("equipped_item", 1, "weapon") == "thorn_bow", "Refused below level 8, never picked alone")
	_director.progress[1]["xp"] = 9000000
	_equip("weapon", "gilded_pistol")
	_expect(_director.call("equipped_item", 1, "weapon") == "thorn_bow", "Level 8 alone is not enough: Master Davin teaches it")
	_director.call("learn_style", 1, "guns")
	_expect(_director.call("equipped_item", 1, "weapon") == "thorn_bow", "Learning it does not swap the bow")
	_equip("weapon", "gilded_pistol")
	await _frames(6)
	_expect(_style() == "guns" and _player.style == "guns" and _player.gun == "pistol", "The pistol changes the style")
	_expect(_player.kit["special"]["id"] == "markshots" and _player.kit["basic"]["range"] == 8.0, "The kit changes with it")
	_expect(_director.call("equipped_powers", 1, "ranger") == ["doubletap", "ricochet", "crossfire", "breakshot", "deathspin"], "The bar brings the five powers")
	_expect(_player.ammo == 8 and _player.ammo_max == 8, "Eight rounds loaded")
	var hero: Variant = _player.avatar.get("_created")
	for clip: String in ["GunIdle", "GunShotR", "GunShotL", "GunVolley", "GunBoth", "GunCross", "GunReload", "GunSpin"]:
		_expect(hero.anim.has_animation(clip), "Clip %s exists" % clip)
	_expect(_player.avatar.muzzle(false).is_finite() and _player.avatar.muzzle(true).distance_to(_player.avatar.muzzle(false)) > 0.15, "One gun in each hand")
	_director.call("note_fight", 1)
	_equip("weapon", "thorn_bow")
	_expect(_style() == "guns", "No weapon change in combat")
	_director._last_fight.clear()
	_equip("weapon", "briar_handbow")
	await _frames(6)
	_expect(_player.gun == "handbow" and _player.ammo == 12 and _player.kit["basic"]["range"] == 11.0, "Handbows: 12 bolts, longer range")
	_equip("weapon", "thorn_bow")
	await _frames(6)
	_expect(_style() == "bow" and _player.kit["basic"]["steps"].size() == 3 and _director.call("equipped_powers", 1, "ranger")[0] == "rain", "The bow returns with its own bar")
	_equip("weapon", "gilded_pistol")
	await _frames(6)

	_player.global_position = Vector3(0, WorldTerrain.height_at(0, 6), 6)
	var here := _player.global_position
	var a := await _spawn("troll")
	var b := await _spawn("troll", [a])
	var c := await _spawn("troll", [a, b])
	if a == null or b == null or c == null:
		return false
	var trio := [a, b, c]
	a.global_position = here + Vector3(0, 0, -4)
	b.global_position = here + Vector3(0, 0, 9)
	c.global_position = here + Vector3(12, 0, 8)
	_clean(trio)
	await _frames(2)

	# Munição
	for i in 3:
		_director.call("resolve_attack", _player, i % 2, here, Vector3.FORWARD, a.global_position + Vector3.UP)
	await create_timer(0.35).timeout
	_expect(_lost(a) > 40.0 and int(a.get("marks")) == 3, "Three shots hurt and mark (%.0f)" % _lost(a))
	_expect(guns.call("ammo_of", 1) == 5, "Five rounds left on the server")
	for i in 6:
		_director.call("resolve_attack", _player, i % 2, here, Vector3.FORWARD)
	await _frames(4)
	_expect(guns.call("is_reloading", 1) and _player.reload_left > 0.0, "Empty: reloads by itself")
	_clean(trio)
	_director.call("resolve_attack", _player, 0, here, Vector3.FORWARD)
	await create_timer(0.3).timeout
	_expect(_lost(a) == 0.0, "No shot while reloading")
	_player.call("_press_reload")       # cedo demais
	_expect(_player.reload_missed, "Pressing early misses")
	await _wait(func() -> bool: return _player.reload_left < 0.45, 2.0)
	_player._reload_asked = 0.0
	_player.call("_press_reload")
	await _frames(3)
	_expect(guns.call("is_reloading", 1), "One try per reload")
	await create_timer(0.8).timeout
	_expect(_player.ammo == 8 and _player.hot_shots == 0, "A full reload fills it")
	guns.call("take", _player)
	_player._reload_asked = 0.0
	_player.call("_press_reload")
	await _wait(func() -> bool: return _player.reload_left > 0.0, 1.0)
	await _wait(func() -> bool: return _player.reload_left <= GameData.RELOAD_SECONDS * 0.4, 2.0)
	_player._reload_asked = 0.0
	_player.call("_press_reload")
	await _frames(3)
	_expect(_player.ammo == 8 and _player.hot_shots == 6 and _player.reload_left == 0.0, "Right on time: instant and charged")
	guns.rpc_id(1, "request_reload", 0.6)
	_expect(guns._state[1]["hot"] == 6, "A forged press does nothing")
	_expect(guns.call("take", _player) == 2 and guns._state[1]["hot"] == 5, "The next shots leave charged")
	for i in 5:
		guns.call("take", _player)
	_expect(guns.call("take", _player) == 1, "until they are spent")
	var before: int = guns.call("ammo_of", 1)
	_director.call("note_evade", _player, "dodge_roll")
	_expect(guns.call("ammo_of", 1) == before + 3 and _player.ammo == before + 3, "Rolling gives three rounds back")
	_director.call("_cast_technique", "ranger", _player, Vector3.FORWARD, {})
	_expect(_player.ammo == 8 and _player.hot_shots == 6, "Quick Load fills and charges")

	# Ataque de verdade: segurar o botão alterna as mãos e desconta
	_player.attack_cooldown = 0.0
	_player.call("_try_attack")
	_expect(_player.ammo == 7 and _player._combo_step == 1, "The click spends a round and changes hands")
	await create_timer(0.2).timeout
	_expect(guns.call("ammo_of", 1) == 7, "and the server agrees")

	# Especial: um tiro em cada marcado
	_place(trio, here, [Vector3(0, 0, -4), Vector3(3.5, 0, -4), Vector3(-3.5, 0, -4)])
	_clean(trio)
	for e: Node3D in [a, b]:
		for i in 3:
			_director.call("_mark_enemy", e, _player)
	_player.mana = 9999.0
	_player.max_mana = 9999.0
	_director.call("resolve_special", _player, here, Vector3.FORWARD)
	await create_timer(0.6).timeout
	_expect(_lost(a) > 40.0 and _lost(b) > 40.0 and _lost(c) == 0.0 and int(a.get("marks")) == 0, "Marked Shots burst only the marked (%.0f, %.0f)" % [_lost(a), _lost(b)])

	# Poderes
	var powers := _director.get_node("Powers")
	var list: Array = GameData.classic_powers("ranger", "guns")
	_clean(trio)
	powers.call("_cast", list[0], _player, 1, Vector3.FORWARD, here, Vector3.ZERO)
	await create_timer(0.8).timeout
	_expect(_lost(a) >= 66.0 and int(a.get("marks")) == 2, "Double Tap lands six shots and 2 marks (%.0f)" % _lost(a))
	_clean(trio)
	_director.call("_mark_enemy", b, _player)
	powers.call("_cast", list[1], _player, 1, Vector3.FORWARD, a.global_position, Vector3.ZERO)
	await create_timer(0.8).timeout
	_expect(_lost(a) >= 28.0 and _lost(b) >= 28.0 and _lost(c) >= 28.0, "Ricochet reaches the three (%.0f, %.0f, %.0f)" % [_lost(a), _lost(b), _lost(c)])
	_place(trio, here, [Vector3(3, 0, -1), Vector3(-3, 0, -1), Vector3(0, 0, 12)])
	_clean(trio)
	guns.call("take", _player)
	powers.call("_cast", list[2], _player, 1, Vector3.FORWARD, here, Vector3.FORWARD * 4.0)
	await create_timer(0.7).timeout
	_expect(_lost(a) >= 50.0 and _lost(b) >= 50.0 and _lost(c) == 0.0, "Crossfire hits both sides (%.0f, %.0f)" % [_lost(a), _lost(b)])
	_expect(_player.ammo == 8, "and ends reloaded")
	_place(trio, here, [Vector3(0, 0, -2.6), Vector3(0, 0, 3), Vector3(0, 0, -8)])
	_clean(trio)
	powers.call("_cast", list[3], _player, 1, Vector3.FORWARD, here, Vector3.ZERO)
	await create_timer(0.4).timeout
	_expect(_lost(a) >= 55.0 and _lost(b) == 0.0 and _lost(c) == 0.0, "Break Shot only hits close ahead (%.0f)" % _lost(a))
	_place(trio, here, [Vector3(0, 0, -3), Vector3(3, 0, 3), Vector3(-3, 0, 3)])
	_clean(trio)
	powers.call("_cast", list[4], _player, 1, Vector3.FORWARD, here, Vector3.ZERO)
	await create_timer(1.3).timeout
	var full := _lost(a) + _lost(b) + _lost(c)
	_expect(full > 150.0 and _lost(a) > 0.0 and _lost(b) > 0.0 and _lost(c) > 0.0, "Death Spin spends everything around (%.0f)" % full)
	_expect(guns.call("is_reloading", 1) or guns.call("ammo_of", 1) == 8, "and reloads after")
	await create_timer(1.3).timeout
	for i in 6:
		guns.call("take", _player)
	_clean(trio)
	powers.call("_cast", list[4], _player, 1, Vector3.FORWARD, here, Vector3.ZERO)
	await create_timer(1.3).timeout
	var few := _lost(a) + _lost(b) + _lost(c)
	_expect(few < full * 0.75, "With less ammo it is weaker (%.0f)" % few)

	_director.call("_record_character", 1)
	var saved: Dictionary = _director.get("_characters").values()[0]
	_expect(saved["progress"]["style"] == "guns" and saved["equipped_gear"]["weapon"] == "gilded_pistol", "Style and weapon go into the save")
	root.get_node("NetworkManager").call("leave_game")
	await _frames(4)
	return true


func _place(list: Array, here: Vector3, spots: Array) -> void:
	_player.global_position = here
	for i in list.size():
		list[i].global_position = here + spots[i]


func _style() -> String:
	return _director.call("style_of", 1)


func _equip(slot: String, item: String) -> void:
	_director.rpc_id(1, "request_equip", slot, item)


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

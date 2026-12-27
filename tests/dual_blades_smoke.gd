extends SceneTree
## Guardião de duas espadas: troca pela vaga do escudo, Ritmo, Contra-corte, segunda lâmina e poderes.
##   godot --headless --path . --script res://tests/dual_blades_smoke.gd

const GameData = preload("res://scripts/game/game_data.gd")

var _failures := 0
var _director: Node
var _player: Node3D


func _initialize() -> void:
	var ok := await _run()
	if not ok:
		_failures += 1
	print("DUAL BLADES ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> bool:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	_director = current_scene.get_node("GameDirector")
	_director.set("autosave", false)
	_director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.hero_select.select_class("guardian")
	hud._on_hero_changed("guardian")
	hud._new_style = "dual"      # quem tentar nascer com o estilo sem a espada volta ao escudo
	hud.name_input.text = "Laminas"
	hud.port_input.text = "57491"
	hud.start_host()
	await _frames(10)
	_player = current_scene.get_node_or_null("Players/1") as Node3D
	_expect(_player != null, "Host spawned")
	if _player == null:
		return false
	_expect(_style() == "shield" and _player.call("has_shield"), "Starts with sword and shield")
	_director.gear[1] = ["tempered_weapon", "frost_blade", "ember_blade", "horn_staff"]
	_equip("shield", "frost_blade")
	_expect(_style() == "shield", "Second sword is refused below level 8")
	_director.progress[1]["xp"] = 9000000
	_director.call("learn_style", 1, "dual")
	_director.power_bar[1] = ["whirl", "leap", "", "", ""]
	_equip("weapon", "ember_blade")
	_equip("shield", "frost_blade")
	await _frames(3)
	_expect(_style() == "dual" and _player.style == "dual" and not _player.call("has_shield"), "A sword in the shield slot changes the style")
	_expect(_player.kit["special"]["id"] == "onslaught", "The kit changes with it")
	_expect(_director.call("equipped_powers", 1, "guardian") == ["crosscut", "bladestep", "cyclone", "bladethrow", "bladedance"], "The bar brings the five blade powers")
	_expect(_director.call("shield_block", 1) == 0.0, "No blocking without a shield")
	var hero: Variant = _player.avatar.get("_created")
	_expect(hero._gear_items.has("sword") and hero._gear_items.has("sword2") and not hero._gear_items.has("shield"), "One sword in each hand")
	for clip: String in ["Dual1", "Dual2", "Dual3", "DualCross", "DualDash", "DualSpin", "DualThrow", "DualDance", "DualGuard", "DualIdle"]:
		_expect(hero.anim.has_animation(clip), "Clip %s exists" % clip)
	_equip("weapon", "frost_blade")
	_expect(_director.call("equipped_item", 1, "weapon") == "frost_blade" and _director.call("offhand", 1) == "ember_blade", "Same sword: the hands swap")
	_equip("weapon", "horn_staff")
	_expect(_director.call("equipped_item", 1, "weapon") == "frost_blade", "Another class's weapon stays out")
	# troca em combate
	_director.call("note_fight", 1)
	_equip("shield", "")
	_expect(_style() == "dual", "No style change in combat")
	_director._last_fight.clear()
	var strong: float = _director.call("gear_stat", _player, "damage_mult", 1.0)
	_equip("shield", "")
	_expect(_style() == "shield" and _director.call("equipped_powers", 1, "guardian")[0] == "whirl", "The shield returns with its own bar")
	var plain: float = _director.call("gear_stat", _player, "damage_mult", 1.0)
	var bonus: float = float(GameData.RECIPES["ember_blade"]["damage_mult"]) - 1.0
	_expect(absf(strong / plain - (1.0 + 0.35 * bonus)) < 0.002, "Second sword adds 35%% of its bonus (x%.3f)" % (strong / plain))
	_equip("shield", "ember_blade")
	await _frames(3)

	_player.global_position = Vector3(0, WorldTerrain.height_at(0, 6), 6)
	var here := _player.global_position
	var a := await _spawn("troll")
	var b := await _spawn("troll", [a])
	var c := await _spawn("troll", [a, b])
	if a == null or b == null or c == null:
		return false
	var trio := [a, b, c]
	a.global_position = here + Vector3(0, 0, -1.6)
	b.global_position = here + Vector3(0, 0, 9)
	c.global_position = here + Vector3(12, 0, 8)
	_heal(trio)
	await _frames(2)

	# Ritmo
	for i in 3:
		_director.call("resolve_attack", _player, i, here, Vector3.FORWARD)
	_expect(_player.rhythm == 3 and _lost(a) > 30.0, "Each landed blow lights a point (%d)" % _player.rhythm)
	_expect(absf(_player.call("attack_tempo") - 1.15) < 0.001, "and speeds up the attack")
	a.global_position = here + Vector3(0, 0, -5.0)
	_director.call("resolve_attack", _player, 0, here, Vector3.FORWARD)
	a.global_position = here + Vector3(0, 0, -1.6)
	_expect(_player.rhythm == 3, "A miss lights nothing")
	_player.set("_invulnerable", 0.0)
	_player.health = 100.0
	_player.call("deal_damage_from_server", 5.0, a.global_position, 0.0, a)
	_expect(_player.rhythm == 1 and _player.health < 100.0, "Being hit puts out two")
	await create_timer(4.3).timeout
	_expect(_player.rhythm == 0, "Four seconds without hitting clears it")

	# Contra-corte
	_heal(trio)
	_player.set("_invulnerable", 0.0)
	_player.health = 100.0
	_player.call("_try_parry")
	_player.call("deal_damage_from_server", 20.0, a.global_position, 0.0, a)
	_expect(_player.health == 100.0 and _lost(a) > 30.0 and _player.rhythm == 5, "Counter-cut returns the blow and fills the Rhythm (%.0f)" % _lost(a))
	await create_timer(0.6).timeout
	_expect(_player.get("_exposed") == 0.0, "A good counter leaves no opening")
	_player.parry_cooldown = 0.0
	_player.call("_try_parry")
	await create_timer(0.4).timeout
	_player.set("_invulnerable", 0.0)
	_player.set("_guard", 0.0)
	var taken: float = _player.health
	_player.call("deal_damage_from_server", 20.0, a.global_position, 0.0, a)
	taken -= _player.health
	_expect(taken > 20.0 * float(_player.get("_damage_taken_mult")) * 1.2, "A missed one exposes the hero (%.1f)" % taken)

	# Técnica: gasta o Ritmo e cura
	_player.health = 50.0
	_director.call("add_rhythm", _player, 5)
	_director.call("_cast_technique", "guardian", _player, Vector3.FORWARD, {})
	_expect(_player.rhythm == 0 and _player.health >= 99.0, "Battle Breath turns Rhythm into health (%.0f)" % _player.health)

	# Poderes, com espadas sem habilidade própria para o dano ser só o do golpe
	_equip("weapon", "")
	_equip("shield", "tempered_weapon")
	var powers := _director.get_node("Powers")
	var list: Array = GameData.classic_powers("guardian", "dual")
	a.global_position = here + Vector3(0, 0, -2.0)
	_clean(trio)
	powers.call("_cast", list[0], _player, 1, Vector3.FORWARD, here, Vector3.ZERO)
	await create_timer(0.4).timeout
	_expect(_lost(a) >= 34.0 and int(a.get("marks")) == 2 and _lost(b) == 0.0, "Cross Cut hurts ahead and leaves 2 marks (%.0f)" % _lost(a))
	a.global_position = here + Vector3(0, 0, -2.4)
	b.global_position = here + Vector3(0.4, 0, -4.6)
	_clean(trio)
	powers.call("_cast", list[1], _player, 1, Vector3.FORWARD, here, Vector3.FORWARD * 6.0)
	await create_timer(0.3).timeout
	_expect(_lost(a) >= 28.0 and _lost(b) >= 28.0, "Blade Step cuts everyone in line (%.0f, %.0f)" % [_lost(a), _lost(b)])
	# matar devolve o poder
	powers._ready_at[[1, "guardian", "bladestep"]] = 1.0e9
	_player.power_cooldowns[1] = 9.0
	b.set("health", 1.0)
	powers.call("_cast", list[1], _player, 1, Vector3.FORWARD, here, Vector3.FORWARD * 6.0)
	await create_timer(0.3).timeout
	_expect(not powers._ready_at.has([1, "guardian", "bladestep"]) and _player.power_cooldowns[1] == 0.0, "A kill makes Blade Step ready again")
	b = await _spawn("troll", [a, b, c])
	trio = [a, b, c]
	_player.global_position = here
	a.global_position = here + Vector3(0, 0, -2.0)
	b.global_position = here + Vector3(0, 0, 12)
	await create_timer(0.8).timeout
	_clean(trio)
	_player.global_position = here
	_director.call("spend_rhythm", _player)
	powers.call("_cast", list[2], _player, 1, Vector3.FORWARD, here, Vector3.ZERO)
	await create_timer(2.6).timeout
	var calm := _lost(a)
	_clean(trio)
	_player.global_position = here
	_director.call("add_rhythm", _player, 5)
	powers.call("_cast", list[2], _player, 1, Vector3.FORWARD, here, Vector3.ZERO)
	_expect(_player.rhythm == 0 and hero.rhythm_spent == 5, "Cyclone spends the Rhythm")
	await create_timer(2.6).timeout
	_expect(calm > 35.0 and _lost(a) > calm * 1.6, "and spins longer for it (%.0f -> %.0f)" % [calm, _lost(a)])
	_player.global_position = here
	a.global_position = here + Vector3(0, 0, -6.0)
	b.global_position = here + Vector3(0, 0, -3.0)
	_clean(trio)
	powers.call("_cast", list[3], _player, 1, Vector3.FORWARD, here, Vector3.ZERO)
	await create_timer(0.36).timeout
	_expect(not (hero._gear_items["sword2"] as Node3D).visible, "The left sword leaves the hand")
	await create_timer(0.9).timeout
	_expect(_lost(b) >= 36.0 and float(b.get("_rooted")) > 0.0, "Thrown Blade pins the first target (%.0f)" % _lost(b))
	_expect(_lost(a) == 0.0 and (hero._gear_items["sword2"] as Node3D).visible, "and comes back to the hand")
	# Dança: só os marcados, longe do cenário
	_player.global_position = here
	a.global_position = here + Vector3(0, 0, -3.0)
	b.global_position = here + Vector3(3.0, 0, -4.0)
	c.global_position = here + Vector3(-3.0, 0, -2.0)
	_clean(trio)
	for e: Node3D in [a, b]:
		for i in 3:
			_director.call("_mark_enemy", e, _player)
	_player.mana = 9999.0
	_player.max_mana = 9999.0
	_director.power_bar[1] = ["bladedance", "", "", "", ""]
	await _frames(3)
	powers.rpc_id(1, "request", 0, Vector3.FORWARD, a.global_position)
	await create_timer(1.1).timeout
	_expect(_lost(a) > 50.0 and _lost(b) > 50.0 and int(a.get("marks")) + int(b.get("marks")) == 0, "Blade Dance bursts the marked (%.0f, %.0f)" % [_lost(a), _lost(b)])
	_expect(_lost(c) == 0.0, "and leaves the unmarked alone")
	var gap := Vector2(_player.global_position.x - here.x, _player.global_position.z - here.z).length()
	_expect(gap > 2.5 and gap < 9.0 and _player._hops.is_empty(), "The hero ends beside the last one (%.1f m)" % gap)

	_equip("weapon", "frost_blade")
	_equip("shield", "ember_blade")
	# Segunda espada: a habilidade dela também sai
	_heal(trio)
	_director.set("_nova_hits", {})
	var slowed := false
	var burned := false
	for i in 200:
		_director._weapon_icd.clear()
		_director.call("_weapon_proc", _player, a, 10.0, false)
		slowed = slowed or float(a.get("_slow")) > 0.0
		burned = burned or _director._weapon_dots.any(func(d: Dictionary) -> bool: return d["kind"] == "burn")
	_expect(slowed and burned, "Both swords use their own ability")

	_expect(not str(_director.call("style_problem", 1, "shield", GameData.HEARTH_POS)).is_empty(), "The campfire does not sell the Guardian's style")
	_director.call("_record_character", 1)
	var saved: Dictionary = _director.get("_characters").values()[0]
	_expect(saved["progress"]["style"] == "dual" and saved["equipped_gear"]["shield"] == "ember_blade", "Style and second sword go into the save")
	root.get_node("NetworkManager").call("leave_game")
	await _frames(4)
	return true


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

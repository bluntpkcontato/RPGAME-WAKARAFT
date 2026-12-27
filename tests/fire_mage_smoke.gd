extends SceneTree
## Estilos do Arcanista: Brasa, Combustão, os cinco poderes de fogo, troca na
## fogueira, barra guardada por elemento e save.
##   godot --headless --path . --script res://tests/fire_mage_smoke.gd

const GameData = preload("res://scripts/game/game_data.gd")
const FireFx = preload("res://scripts/combat/fire_fx.gd")

var _failures := 0
var _director: Node
var _player: Node3D


func _initialize() -> void:
	var ok := await _run()
	if not ok:
		_failures += 1
	print("FIRE MAGE ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> bool:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	_director = current_scene.get_node("GameDirector")
	_director.set("autosave", false)
	_director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.hero_select.select_class("arcanist")
	hud.hero_select.select_element("fire")
	_expect(hud.hero_select._title.text.contains("Fogo"), "Creator shows the fire texts")
	hud._on_hero_changed("arcanist")
	hud._new_style = hud.hero_select.style
	hud.name_input.text = "Brasa"
	hud.port_input.text = "57483"
	hud.start_host()
	await _frames(10)
	_player = current_scene.get_node_or_null("Players/1") as Node3D
	_expect(_player != null, "Host spawned")
	if _player == null:
		return false
	_expect(_director.call("style_of", 1) == "fire", "New character starts with the chosen element")
	_expect(_player.kit["special"]["id"] == "combustion", "Fire kit is in the hero's hands")
	_expect(_director.call("equipped_powers", 1, "arcanist")[0] == "meteor", "First power on the bar is the Meteor")
	_director.progress[1]["xp"] = 9000000
	_director.call("learn_style", 1, "ice")
	_director.call("learn_style", 1, "fire")
	_player.global_position = Vector3(0, WorldTerrain.height_at(0, 6), 6)
	var here := _player.global_position

	# Brasa: marca, queima e explode.
	var a := await _spawn("troll")
	if a == null:
		return false
	a.global_position = here + Vector3(0, 0, -3)
	await _frames(2)
	_director.call("resolve_attack", _player, 0, here, Vector3.FORWARD, a.global_position + Vector3(0, 0.9, 0))
	await _wait(func() -> bool: return int(a.get("marks")) > 0, 2.0)
	_expect(int(a.get("marks")) == 1 and int(a.get("mark_kind")) == 1, "Fire bolt leaves an Ember")
	var hp := float(a.get("health"))
	await _wait(func() -> bool: return float(a.get("health")) < hp, 2.5)
	_expect(float(a.get("health")) < hp, "Ember burns over time")
	a.call("apply_slow", 3.0)
	hp = float(a.get("health"))
	_director.call("_mark_enemy", a, _player)
	_expect(hp - float(a.get("health")) >= 15.0 and float(a.get("_slow")) == 0.0, "Fire on a slowed enemy: thermal shock")

	var small := await _spawn("wolf")
	var near := await _spawn("wolf", small)
	for wolf: Node3D in [small, near]:
		wolf.set("health", 500.0)
	small.global_position = here + Vector3(8, 0, 0)
	near.global_position = here + Vector3(9.5, 0, 0)
	for i in 3:
		_director.call("_mark_enemy", small, _player)
	_director.call("_hit_enemy", small, 9999.0, _player, Vector3.ZERO)
	await _wait(func() -> bool: return is_instance_valid(near) and int(near.get("marks")) > 0, 1.5)
	_expect(is_instance_valid(near) and int(near.get("marks")) == 1 and float(near.get("health")) < 500.0, "Three Embers: death explodes and spreads")
	near.queue_free()

	# Q e os cinco poderes ferem o alvo na frente.
	a.set("health", float(a.get("max_health")))
	a.global_position = here + Vector3(0, 0, -2.4)
	_player.mana = 9999.0
	for i in 3:
		_director.call("_mark_enemy", a, _player)
	hp = float(a.get("health"))
	_director.call("resolve_special", _player, here, Vector3.FORWARD)
	_expect(int(a.get("marks")) == 0 and hp - float(a.get("health")) > 40.0, "Combustion bursts the Embers")
	for power: Dictionary in GameData.classic_powers("arcanist", "fire"):
		a.set("health", float(a.get("max_health")))
		a.call("consume_marks")
		_director.get("_weapon_dots").clear()
		hp = float(a.get("health"))
		_player.mana = 9999.0
		_player.max_mana = 9999.0
		_director.get_node("Powers").call("_cast", power, _player, 1, Vector3.FORWARD, a.global_position, Vector3.ZERO)
		await create_timer(float(power["delay"]) + 1.3).timeout
		_expect(hp - float(a.get("health")) >= float(power["damage"]) * 0.9, "%s hurts (%d)" % [power["id"], roundi(hp - float(a.get("health")))])
		_expect(int(a.get("marks")) > 0, "%s leaves an Ember" % power["id"])
		await create_timer(maxf(float(power.get("duration", 0.0)) - 1.0, 0.1)).timeout

	# Passo de Brasa: chão em chamas, sem lentidão.
	_director.get("_weapon_dots").clear()
	a.set("_slow", 0.0)
	_director.get_node("Powers").call("burning_ground", a.global_position, 2.9, 7.0, 3.2, _player)
	await create_timer(0.8).timeout
	_expect((_director.get("_weapon_dots") as Array).any(func(d: Dictionary) -> bool: return d["kind"] == "ground"), "Ember Step sets the ground on fire")

	# Troca de elemento: só na fogueira, custa essência e guarda a barra.
	_director.call("set_style", 1, "fire")
	_director.power_bar[1] = ["breath", "meteor", "", "", ""]
	_expect(not str(_director.call("style_problem", 1, "ice", GameData.HEARTH_POS + Vector3(40, 0, 0))).is_empty(), "No change away from the campfire")
	_director.stash["essence"] = 20
	_player.global_position = GameData.HEARTH_POS + Vector3(2.0, 0.2, 0)
	await _frames(2)
	_director.request_style.rpc_id(1, "ice")
	await _frames(3)
	_expect(_director.call("style_of", 1) == "ice", "Changes to ice at the campfire")
	_expect(int(_director.stash["essence"]) == 14, "Costs 6 essence (%s left)" % _director.stash["essence"])
	_expect(_player.kit["special"]["id"] == "frost_nova", "Ice kit is back")
	_expect(_director.call("equipped_powers", 1, "arcanist")[0] == "comet", "Ice bar is its own")
	_director.call("set_style", 1, "fire")
	_expect(_director.call("equipped_powers", 1, "arcanist").slice(0, 2) == ["breath", "meteor"], "Fire bar came back as it was")
	_director.call("_record_character", 1)
	var saved: Dictionary = _director.get("_characters").values()[0]["progress"]
	_expect(saved.get("style") == "fire" and (saved.get("style_bars") as Dictionary).has("ice"), "Element and bars go into the save")
	_expect(GameData.clean_style("guardian", "fire") == "shield", "Other classes cannot take fire")

	root.get_node("NetworkManager").call("leave_game")
	await _frames(4)
	return true


func _spawn(kind: String, skip: Node = null) -> Node3D:
	_director.call("_queue_spawn", kind, 0.0, 0)
	var found: Array = [null]
	await _wait(func() -> bool:
		for enemy: Node in _director.call("get_enemies"):
			if enemy != skip and str(enemy.get("kind")) == kind:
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

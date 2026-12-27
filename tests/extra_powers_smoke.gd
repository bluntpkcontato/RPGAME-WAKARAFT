extends SceneTree
## Os cinco poderes à escolha de um estilo, lançados pelo caminho de verdade (tecla -> servidor):
## acertam, deixam o que prometem, entram na barra pela tela e continuam no arquivo salvo.
##   godot --headless --path . --script res://tests/extra_powers_smoke.gd -- shield|dual|ice|fire|thunder|bow|guns|grove|primal|shadow

const GameData = preload("res://scripts/game/game_data.gd")
const Extra = preload("res://scripts/game/extra_powers.gd")
const CharacterSave = preload("res://scripts/game/character_save.gd")
const CLASS := {"shield": "guardian", "dual": "guardian", "ice": "arcanist", "fire": "arcanist", "thunder": "arcanist", "bow": "ranger", "guns": "ranger", "grove": "druid", "primal": "druid", "shadow": "necromancer"}
## Quem fere mais de uma vez com um lançamento só (tem de acertar o mesmo alvo repetido).
const MANY := ["hallow", "swordrain", "seekers", "vortex", "disc", "venom", "swarm", "strangle", "moonbeam", "bone_prison", "reaper_scythe", "plague_nova"]
const HP := 90000.0

var _failures := 0
var _director: Node
var _player: Node3D
var _hits := {}


func _initialize() -> void:
	create_timer(110).timeout.connect(func() -> void: print("EXTRA FAIL tempo"); quit(2))
	await _run()
	print("EXTRA ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var style := args[0] if not args.is_empty() else "shield"
	var class_id: String = CLASS[style]
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	_director = current_scene.get_node("GameDirector")
	_director.set("autosave", false)
	_director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.hero_select.select_class(class_id)
	hud._on_hero_changed(class_id)
	if style in ["fire", "thunder"]:
		hud._new_style = style
	hud.name_input.text = "Escolha"
	hud.port_input.text = str(57710 + CLASS.keys().find(style))
	hud.start_host()
	for i in 10:
		await process_frame
	_player = current_scene.get_node("Players/1") as Node3D
	var classic: Array = GameData.classic_powers(class_id, style)
	var all: Array = GameData.class_powers(class_id, style)
	_expect(all.size() == classic.size() + 5 and all.slice(0, classic.size()) == classic, "Five more powers after the usual ones")
	for id: String in GameData.DruidData.FORMS:
		_expect(GameData.class_powers("druid", id).size() == GameData.classic_powers("druid", id).size(), "Beast form %s keeps its own bar" % id)
	_director.progress[1]["xp"] = 0
	_expect(not _director.call("power_unlocked", 1, class_id, all[-1]["id"]), "The last one waits for level %d" % all[-1]["unlock_level"])
	_director.call("grant_xp", 200000)
	if style in ["dual", "guns"]:
		_director.call("learn_style", 1, style)
		if style == "dual":
			_director.gear[1] = ["tempered_weapon", "ember_blade", "frost_blade"]
			_director.rpc_id(1, "request_equip", "weapon", "ember_blade")
			_director.rpc_id(1, "request_equip", "shield", "frost_blade")
		else:
			_director.gear[1] = ["gilded_pistol"]
			_director.rpc_id(1, "request_equip", "weapon", "gilded_pistol")
	if style == "primal":
		_director.call("learn_style", 1, style)
		_director.call("set_style", 1, style)
	await create_timer(1.4).timeout
	_expect(str(_player.style) == style, "Style %s in use" % _player.style)
	var bar: Array = _director.call("equipped_powers", 1, class_id)
	_expect(bar.all(func(id: String) -> bool: return id.is_empty() or not Extra.has(id)), "Levelling never fills the bar with them (%s)" % [bar])
	# tela: põe os cinco na barra
	var window: Variant = get_first_node_in_group("talent_window")
	window.open_for(_player, _director)
	window.show_page(2)
	await process_frame
	_expect(window._bar_powers.get_child_count() == all.size(), "Tab shows %d powers" % all.size())
	var ids: Array = Extra.LIST[class_id].map(func(p: Dictionary) -> String: return p["id"])
	for i in 5:
		window._selected_slot = i
		window.equip_power(i, ids[i])
		await process_frame
	window.close_window()
	_expect(_director.call("equipped_powers", 1, class_id) == ids, "The bar holds the chosen five")
	var here := WorldTerrain.snap(Vector3(0, 0, 9)) + Vector3.UP * 0.05
	var foes := []
	for i in 3:
		foes.append(await _spawn(foes))
	for i in 5:
		var power: Dictionary = all[classic.size() + i]
		var id := str(power["id"])
		await create_timer(0.5).timeout
		_player.global_position = here
		_player.set("mana", 999.0)
		_player.set("health", 40.0)
		_player.set("_attack_lock", 0.0)
		_director.get_node("Powers")._ready_at.clear()
		_player.power_cooldowns[i] = 0.0
		_hits.clear()
		var start := []
		for k in 3:
			var foe: Node3D = foes[k]
			foe.global_position = WorldTerrain.snap(here + Vector3([0.0, 0.7, -0.7][k], 0, -2.6 - 0.8 * k))
			foe.set("max_health", HP)
			foe.set("health", HP)
			foe.set("_rooted", 0.0)
			foe.set("_slow_time", 0.0)
			foe.set("_knock", Vector3.ZERO)
			foe.set("state", "chase")
			start.append(foe.global_position)
		var spot: Vector3 = foes[1].global_position
		var cost: float = _director.call("power_mana", 1, power)      # zero quando o Eco Arcano está aceso
		_director.get_node("Powers").rpc_id(1, "request", i, Vector3.FORWARD, spot)
		_expect(float(_player.get("mana")) < 999.0 or cost <= 0.0, "%s: costs mana (%.0f)" % [id, cost])
		var pull := 0.0
		var rooted := 0.0
		var before := HP
		var times := 0
		var span := float(power["delay"]) + float(power.get("flight", 0.0)) + float(power.get("duration", 0.0)) + 1.0
		var t := 0.0
		while t < span:
			await process_frame
			t += root.get_process_delta_time()
			rooted = maxf(rooted, float(foes[1].get("_rooted")))
			pull = maxf(pull, (foes[1].get("_knock") as Vector3).length())
			if float(foes[0].get("health")) < before - 0.01:
				before = float(foes[0].get("health"))
				times += 1
		var lost := foes.map(func(f: Node3D) -> float: return HP - float(f.get("health")))
		_expect(lost.max() > 0.0, "%s: hurts (%.0f / %.0f / %.0f, %d hits on the first)" % [id, lost[0], lost[1], lost[2], times])
		if id in MANY:
			_expect(times >= 2, "%s: hits more than once" % id)
		if id not in ["hook", "swarm", "moonbeam"]:
			_expect(lost.filter(func(v: float) -> bool: return v > 0.0).size() >= 2, "%s: more than one foe" % id)
		if power.has("root"):
			_expect(rooted > float(power["root"]) * 0.5, "%s: roots (%.1f s)" % [id, rooted])
		if id in ["vortex", "hook", "thornburst", "stampede"]:
			var moved: float = maxf(pull, (foes[0].get("_knock") as Vector3).length())
			_expect(id == "hook" or moved > 4.0, "%s: moves them (%.1f m/s)" % [id, moved])
		if id == "hallow":
			_expect(float(_player.get("health")) > 55.0, "hallow heals (%.0f)" % float(_player.get("health")))
	# nada dos efeitos que duram fica para trás
	await create_timer(1.5).timeout
	var kept: Dictionary = load("res://scripts/combat/extra_fx.gd")._kept
	_expect(kept.values().filter(func(n: Variant) -> bool: return is_instance_valid(n)).size() <= (1 if class_id == "arcanist" else 0), "Lasting effects are gone")
	var dir := "user://extra_test_" + style
	_director.character_save_dir = dir
	_expect(_director.call("save_character", 1) == OK, "The game saves the character")
	_expect((CharacterSave.load_character("Escolha", dir).get("power_bar", []) as Array) == ids, "The choice survives the save file")
	CharacterSave.delete_character("Escolha", dir)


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

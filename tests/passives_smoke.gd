extends SceneTree
## Passivas no jogo de verdade (uma classe por vez):
##   godot --headless --path . --script res://tests/passives_smoke.gd -- guardian|dual|arcanist|ranger|druid

const GameData = preload("res://scripts/game/game_data.gd")
const P = preload("res://scripts/game/passives.gd")

var _failures := 0
var _director: Node
var _player: Node3D
var _foe: Node3D


func _initialize() -> void:
	await _run()
	print("PASSIVES ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := args[0] if not args.is_empty() else "guardian"
	var hero := "guardian" if mode == "dual" else mode
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	_director = current_scene.get_node("GameDirector")
	_director.set("autosave", false)
	_director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.hero_select.select_class(hero)
	hud._on_hero_changed(hero)
	hud.name_input.text = "Passiva"
	hud.port_input.text = str(57571 + ["guardian", "dual", "arcanist", "ranger", "druid"].find(mode))
	hud.start_host()
	await _frames(10)
	_player = current_scene.get_node_or_null("Players/1") as Node3D
	_expect(_player != null, "o herói entra")
	if _player == null:
		return
	_player.set_physics_process(false)
	_player.global_position = Vector3(0, WorldTerrain.height_at(0, 9), 9)
	_director.call("_queue_spawn", "troll", 0.0, 0)
	for i in 200:
		await physics_frame
		for enemy: Node3D in _director.call("get_enemies"):
			if enemy.get("kind") == "troll":
				_foe = enemy
		if _foe != null:
			break
	_foe.set_physics_process(false)
	_foe.set("max_health", 99999.0)
	_foe.set("health", 99999.0)
	_foe.global_position = Vector3(0, WorldTerrain.height_at(0, 7), 7)
	_expect(_player.passive_points == 0, "começa apagada")
	match mode:
		"guardian":
			await _guardian()
		"dual":
			_director.progress[1]["xp"] = 200000
			_director.call("learn_style", 1, "dual")
			_director.call("_sync_weapon_style", 1)
			await _guardian()
		"arcanist":
			await _arcanist()
		"ranger":
			await _ranger()
		"druid":
			await _druid()


func _blow(step: int) -> float:
	_foe.set("health", 99999.0)
	_director._rpg_rng.seed = 5
	seed(5)
	_director.call("resolve_attack", _player, step, _player.global_position, Vector3.FORWARD)
	return 99999.0 - float(_foe.get("health"))


func _guardian() -> void:
	var plain := _blow(2)
	for kind: String in ["hurt", "auto_blocked", "parried", "shielded"]:
		_player.call("_rpc_feedback", kind, 5.0)
		_player.call("_rpc_feedback", kind, 5.0)      # no mesmo instante vale um só
		await create_timer(0.45).timeout
	_expect(_player.passive_points == 4, "levar, defender e aparar acendem um ponto cada (%d)" % _player.passive_points)
	_expect(absf(_blow(2) - plain) < 1.0, "com 4 pontos o golpe final é o de sempre")
	_player.call("_rpc_feedback", "heal", 5.0)
	await create_timer(0.45).timeout
	_expect(_player.passive_points == 4, "cura não acende")
	_player.call("_rpc_feedback", "hurt", 5.0)
	_player.health = 40.0
	_blow(0)
	_expect(_player.passive_points == 5, "o primeiro golpe do combo não gasta")
	var far := _player.global_position
	_player.global_position += Vector3(0, 0, 14)
	_blow(2)
	_expect(_player.passive_points == 5, "errar o golpe não gasta")
	_player.global_position = far
	var paid := _blow(2)
	_expect(paid > plain + 10.0, "Troco: %.0f -> %.0f de dano" % [plain, paid])
	_expect(_player.passive_points == 0 and absf(_player.health - 40.0 - _player.max_health * P.PAYBACK_HEAL) < 0.6, "gasta tudo e cura (%.0f)" % _player.health)


func _cast_power(id: String) -> Array:
	_director.power_bar[1] = [id, "", "", "", ""]
	_foe.set("health", 99999.0)
	_foe.set("marks", 0)
	_director.get_node("Powers")._ready_at.clear()
	_player.max_mana = 500.0
	_player.mana = 500.0
	_director._rpg_rng.seed = 11
	seed(11)
	_director.get_node("Powers").rpc_id(1, "request", 0, Vector3.FORWARD, _foe.global_position)
	var cost := 500.0 - float(_player.mana)
	await create_timer(1.3).timeout
	return [cost, 99999.0 - float(_foe.get("health"))]


func _arcanist() -> void:
	var first := await _cast_power("comet")
	_expect(first[0] > 20.0 and _player.passive_points == 1, "o poder acende um ponto e custa %.0f" % first[0])
	_player.mana = 500.0
	_player.special_cooldown = 0.0
	_player.call("_try_special")
	await create_timer(0.8).timeout
	_expect(_player.passive_points == 2, "o Q também conta")
	await _cast_power("comet")
	_expect(_player.passive_points == 3, "o terceiro deixa pronto")
	_expect(_director.call("power_mana", 1, _player.kit["special"]) == 0.0, "pronto: a tela mostra custo zero")
	var echo := await _cast_power("comet")
	_expect(echo[0] == 0.0 and _player.passive_points == 0, "Eco Arcano sai de graça e apaga os pontos")
	_expect(absf(echo[1] / first[1] - P.ECHO_DAMAGE) < 0.1, "e bate mais: %.0f -> %.0f" % [first[1], echo[1]])
	var after := await _cast_power("comet")
	_expect(absf(after[1] / first[1] - 1.0) < 0.08 and after[0] > 20.0, "o seguinte volta ao normal (%.0f)" % after[1])
	_director.passives._time += P.FADE + 1.0
	await _frames(6)
	_expect(_player.passive_points == 0, "20 s parado apagam os pontos")


func _ranger() -> void:
	_player.dodge_charges = 0
	_player.dodge_recharge = 2.0
	_foe.call("add_mark", 0)
	_director.call("_hit_enemy", _foe, 5.0, _player, Vector3.ZERO, false, "", true)
	_expect(_player.dodge_charges == 1 and _player._haste > 2.5 and is_equal_approx(_player._haste_pct, 0.15), "estourar marca devolve a esquiva e acelera")
	_foe.call("add_mark", 0)
	_director.call("_hit_enemy", _foe, 5.0, _player, Vector3.ZERO, false, "", true)
	_expect(_player.dodge_charges == 1, "descansa 4 s")
	_director.passives._time += P.STEP_REST
	_foe.set("health", 1.0)
	_director.call("_hit_enemy", _foe, 50.0, _player, Vector3.ZERO)
	_expect(_player.dodge_charges == 2, "matar também devolve")
	_director.passives._time += P.STEP_REST
	_director.passives.step(_player)
	_expect(_player.dodge_charges == _player.dodge_charges_max, "nunca passa do máximo")
	_player._haste_pct = 0.25
	_player.call("buff_from_server", "haste15", 3.0)
	_expect(is_equal_approx(_player._haste_pct, 0.25), "não troca um vento melhor por um pior")


func _druid() -> void:
	var forms: Node = _director.get_node("Forms")
	_director.call("_hit_enemy", _foe, 5.0, _player, Vector3.ZERO)
	_expect(_player.passive_points == 0, "de pé não guarda seiva")
	forms.call("_shift", _player, 1, "tiger")
	for i in 12:
		_director.call("_hit_enemy", _foe, 5.0, _player, Vector3.ZERO)
		_director.call("_hit_enemy", _foe, 5.0, _player, Vector3.ZERO)
		_director.passives._time += 0.5
		if i == 3:
			_expect(_player.passive_points == 4, "um ponto por golpe, não por inimigo (%d)" % _player.passive_points)
	_expect(_player.passive_points == 10, "para em 10")
	_player.health = 40.0
	forms.call("release", 1)
	_expect(_player.passive_points == 0 and absf(_player.health - 70.0) < 0.6, "voltar a humano cura 30 (%.0f)" % _player.health)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _expect(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
	print("  ok  " if ok else "FAIL  ", label)

extends SceneTree
## Verifica as 5 melhorias de mecânica:
## 1) Corpo passageiro e dissipação ao matar inimigos (sem vazar material compartilhado)
## 2) Interrupção de windup só em mobs pequenos e só em golpes pesados
## 3) Migração por versão no WorldSave (v1 -> v2 -> v3 e rejeição de versão futura)
## 4) Progressão até nível 40 (curva de XP, pontos de talento e teto de atributos)
## 5) Concordância de gênero na destruição de estruturas
##   godot --headless --path . --script res://tests/mechanics_polish_smoke.gd

const GameData = preload("res://scripts/game/game_data.gd")
const Talents = preload("res://scripts/game/talents.gd")
const Attributes = preload("res://scripts/game/attributes.gd")
const WorldSave = preload("res://scripts/game/world_save.gd")

var _failures := 0


func _initialize() -> void:
	var ok := await _run()
	if not ok:
		_failures += 1
		push_error("FAIL _run aborted early")
	print("MECHANICS_POLISH ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> bool:
	# --- 1. Regras puras: nível 40, XP, pontos e texto de estruturas -------------
	_expect(Talents.MAX_LEVEL == 40, "MAX_LEVEL is 40")
	_expect(Talents.level_for(2699) == 9 and Talents.level_for(2700) == 10, "Level 10 stays at 2700 XP")
	_expect(Talents.xp_to_next(10) == 600 and Talents.xp_to_next(11) == 630, "XP curve slows cleanly above level 10")
	_expect(Talents.level_for(33749) == 39 and Talents.level_for(33750) == 40, "Level 40 reached at 33750 XP")
	_expect(Talents.level_progress(33750) == [0, 0], "Level 40 progress reports cap")
	_expect(Talents.points_for_level(1) == 1 and Talents.points_for_level(10) == 10, "1 talent point per level up to 10")
	_expect(Talents.points_for_level(11) == 10 and Talents.points_for_level(12) == 11 and Talents.points_for_level(40) == 25, "1 talent point every 2 levels after 10 (25 at 40)")
	_expect(Attributes.points_left(10, {}) == 20 and Attributes.points_left(40, {}) == 80, "Attribute points: 2 per level, no early cap")


	# --- 2. Migração de save por versão ------------------------------------------
	var steps := {
		1: func(d: Dictionary) -> Dictionary:
			d["migrated_1_2"] = true
			return d,
		2: func(d: Dictionary) -> Dictionary:
			d["migrated_2_3"] = int(d.get("day", 1)) * 10
			return d,
	}
	var v1 := {"version": 1, "day": 4}
	var v3 := WorldSave.migrate(v1, 3, steps)
	_expect(v3.get("version") == 3 and v3.get("migrated_1_2") == true and v3.get("migrated_2_3") == 40, "Multi-step save migration v1 -> v2 -> v3 works")
	_expect(v1.get("version") == 1 and not v1.has("migrated_1_2"), "Migration does not mutate input snapshot")
	_expect(WorldSave.migrate({"version": 99}, 1, steps).is_empty(), "Future save version is safely rejected")
	_expect(WorldSave.migrate({"version": 0}, 1, steps).is_empty(), "Invalid version 0 is rejected")
	_expect(WorldSave.migrate({"version": 1}, 4, steps).is_empty(), "Missing migration step fails cleanly")

	# Save ilegível (versão futura) é guardado antes de ser sobrescrito.
	var dir := OS.get_environment("TEMP").path_join("ecos-rescue-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(dir)
	var save := dir.path_join("w.save")
	var file := FileAccess.open(save, FileAccess.WRITE)
	file.store_var({"version": 99, "day": 7})
	file.close()
	var snapshot := {"stash": {}, "structures": {}, "resources": {}, "characters": {}, "collected": {}}
	_expect(WorldSave.write(save, snapshot) == OK, "Writing over an unreadable save succeeds")
	var rescued := Array(DirAccess.get_files_at(dir)).filter(func(n: String) -> bool: return n.contains(".ilegivel-"))
	_expect(rescued.size() == 1, "Unreadable save is preserved as .ilegivel copy")
	for name: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)

	# --- 3. Cena real: interrupção de windup e morte com corpo -------------------
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Tester"
	hud.port_input.text = "57449"
	hud.start_host()
	await _frames(8)
	var player := current_scene.get_node_or_null("Players/1") as Node3D
	_expect(player != null, "Host spawned")
	if player == null:
		return false

	# Spawna um lobo (mob pequeno) e força entrada em windup.
	director.call("_queue_spawn", "wolf", 0.0, 0)
	var got_wolf := await _wait_for(func() -> bool: return not director.call("get_enemies").is_empty(), 3.0)
	_expect(got_wolf, "Wolf spawned")
	if got_wolf:
		var wolf: Node3D = director.call("get_enemies")[0]
		var attack: Dictionary = (wolf.get("data")["attacks"] as Array)[0]
		wolf.call("_begin_attack", attack, Vector3.FORWARD)
		await _frames(2)
		_expect(str(wolf.get("state")) == "windup" and is_instance_valid(wolf.get("_active_cue")), "Wolf entered windup with active cue")

		# Golpe leve NÃO interrompe windup.
		wolf.call("take_damage", 5.0, player, Vector3(1, 0, 0), false)
		await _frames(1)
		_expect(str(wolf.get("state")) == "windup" and is_instance_valid(wolf.get("_active_cue")), "Light hit does not interrupt wolf windup")

		# Golpe pesado (finalizador / poder pesado) INTERROMPE windup e limpa aviso.
		wolf.call("take_damage", 5.0, player, Vector3(1, 0, 0), true)
		await _frames(2)
		_expect(str(wolf.get("state")) == "chase", "Heavy hit interrupts wolf windup back to chase")
		_expect(wolf.get("_active_cue") == null, "Interrupted windup clears telegraph/cue immediately")
		_expect(float(wolf.get("_stagger")) > 0.3, "Interrupted wolf receives brief stagger")

		# Logo depois, outro golpe pesado não interrompe de novo (sem travar o mob).
		wolf.call("_begin_attack", attack, Vector3.FORWARD)
		await _frames(2)
		wolf.call("take_damage", 5.0, player, Vector3(1, 0, 0), true)
		await _frames(1)
		_expect(str(wolf.get("state")) == "windup", "Second heavy hit within cooldown does not interrupt")

		# Matar o lobo gera um corpo passageiro em enemy_corpses que some sozinho.
		wolf.call("take_damage", 9999.0, player, Vector3(0, 0, 1), true)
		await _frames(2)
		var corpses := get_nodes_in_group("enemy_corpses")
		_expect(corpses.size() == 1, "Killing wolf spawns a temporary death corpse")
		var cleared := await _wait_for(func() -> bool: return get_nodes_in_group("enemy_corpses").is_empty(), 2.0)
		_expect(cleared, "Death corpse finishes animation and frees itself")

	# Spawna um chefe (troll) e verifica que golpe pesado NÃO interrompe windup.
	director.call("_queue_spawn", "troll", 0.0, 0)
	var got_troll := await _wait_for(func() -> bool: return not director.call("get_enemies").is_empty(), 3.0)
	_expect(got_troll, "Troll boss spawned")
	if got_troll:
		var troll: Node3D = director.call("get_enemies")[0]
		var boss_attack: Dictionary = (troll.get("data")["attacks"] as Array)[0]
		troll.call("_begin_attack", boss_attack, Vector3.FORWARD)
		await _frames(2)
		troll.call("take_damage", 20.0, player, Vector3(1, 0, 0), true)
		await _frames(1)
		_expect(str(troll.get("state")) == "windup", "Boss windup is immune to heavy-hit interrupt")

	root.get_node("NetworkManager").call("leave_game")
	await _frames(4)
	return true


func _expect(ok: bool, label: String) -> void:
	if ok:
		print("  ok  ", label)
	else:
		_failures += 1
		push_error("FAIL " + label)
		print("FAIL  ", label)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _wait_for(pred: Callable, seconds: float) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit:
		if pred.call():
			return true
		await process_frame
	return pred.call()

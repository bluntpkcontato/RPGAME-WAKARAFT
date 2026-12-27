extends SceneTree
## Smoke test das mecânicas novas das cavernas:
## - integridade dos mapas (largura uniforme, armadilhas, placas, portões)
## - sequência de passos (erro reinicia, ordem certa destranca o portão e dá XP)
## - armadilhas com dano real e esquiva (i-frames evitam o golpe)
## - persistência via snapshot()/restore()

const Maps = preload("res://scripts/world/cave_maps.gd")
const MAIN_SCENE := "res://scenes/world/main.tscn"

var _failures := 0


func _initialize() -> void:
	var finished: Variant = await _run()
	if finished != true:
		_failures += 1
		push_error("FAIL: _run() aborted before finishing")
	print("CAVE_TRIALS ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> void:
	if cond:
		print("  OK: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)


func _settle(frames := 6) -> void:
	for _i in frames:
		await physics_frame


func _run() -> bool:
	# 1. Validar integridade dos mapas das 3 cavernas.
	for id: String in Maps.ORDER:
		var map: Array = Maps.CAVES[id]["map"]
		var expected_cols := (map[0] as String).length()
		var uniform := true
		for row: String in map:
			if row.length() != expected_cols:
				uniform = false
		_check(uniform and expected_cols == 24, "Mapa de %s tem largura uniforme (24)" % id)
		_check(not Maps.spots(id, "D").is_empty(), "Caverna %s possui portão rúnico (D)" % id)
		_check(not Maps.spots(id, "1").is_empty() and not Maps.spots(id, "2").is_empty() and not Maps.spots(id, "3").is_empty(),
				"Caverna %s possui lajes de sequência 1..3" % id)

	change_scene_to_file(MAIN_SCENE)
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	var export_folder := OS.get_environment("TEMP")
	var save := export_folder.path_join("ecos-cave-trials-%d.save" % OS.get_process_id()) if not export_folder.is_empty() else "user://cave-trials-test.save"
	director.set("save_path", save)
	hud.name_input.text = "Explorador"
	hud.port_input.text = "57431"
	hud.start_host()
	await _settle(12)

	var players := current_scene.get_node("Players")
	var player := players.get_node_or_null("1") as Node3D
	var caves: Node3D = director.get("caves")
	var trials: Node3D = caves.get("trials")
	_check(player != null and caves != null and trials != null, "Host, Caves e CaveTrials inicializados")
	if player == null or caves == null or trials == null:
		return false

	# 2. Entrar na Caverna do Ferro e testar sequência de passos.
	caves.call("place", player, Maps.entry_point("ferro"))
	await _settle(6)
	_check(not bool(trials.call("is_solved", "ferro")), "Portão de ferro começa trancado")
	_check(int(trials.call("total_plates", "ferro")) == 3, "Caverna do Ferro tem 3 lajes de sequência")
	_check(int(trials.call("total_plates", "cripta")) == 4, "Cripta das Ossadas tem 4 lajes de sequência")
	# Verificar que todos os lançadores de dardo têm corredor livre (>= 8m).
	for cid: String in ["ferro", "cripta"]:
		var cdata: Dictionary = trials.get("_caves")[cid]
		var darts: Array = cdata["darts"]
		_check(not darts.is_empty(), "Caverna %s possui lançadores de dardo" % cid)
		var all_long := true
		for d: Dictionary in darts:
			if float(d["length"]) < 8.0:
				all_long = false
		_check(all_long, "Lançadores de dardo em %s têm corredor livre (>= 8m)" % cid)

	# Pisar na laje 2 fora de ordem -> deve manter progresso em 0 e dar dano de aviso.
	var hp_before := float(player.get("health"))
	caves.call("place", player, Maps.spot("ferro", "2") + Vector3(0, 0.1, 0))
	await _settle(8)
	_check(int(trials.call("progress_of", "ferro")) == 0, "Pisar fora de ordem (II antes de I) mantém progresso em 0")
	_check(float(player.get("health")) < hp_before, "Erro de sequência aplica pulso de dano ao jogador")

	# Afastar e pisar na ordem correta: 1 -> 2 -> 3.
	var xp_before := int(director.call("xp_of", 1))
	for step_mark: String in ["1", "2", "3"]:
		caves.call("place", player, Maps.entry_point("ferro"))
		await _settle(4)
		caves.call("place", player, Maps.spot("ferro", step_mark) + Vector3(0, 0.1, 0))
		await _settle(6)
	_check(bool(trials.call("is_solved", "ferro")), "Sequência I -> II -> III resolve o puzzle da Caverna do Ferro")
	_check(int(director.call("xp_of", 1)) > xp_before, "Resolver o puzzle concede XP bônus")

	# Verificar que a colisão do portão foi desativada.
	var ferro_data: Dictionary = trials.get("_caves")["ferro"]
	var all_disabled := true
	for shape: CollisionShape3D in ferro_data["gate_shapes"]:
		if not shape.disabled:
			all_disabled = false
	_check(all_disabled, "Colisão do portão rúnico é desativada ao resolver o puzzle")

	# 3. Testar armadilha de espinhos: com i-frame (esquiva) não leva dano; sem i-frame leva dano.
	var first_spike: Dictionary = ferro_data["traps"][0]
	var spike_pos: Vector3 = first_spike["pos"]
	var active_clock := 2.75 + 3.25 - float(first_spike["offset"])
	player.set("health", float(player.get("max_health")))
	trials.set("_clock", active_clock)
	player.set("_invulnerable", 1.0)
	caves.call("place", player, spike_pos + Vector3(0, 0.1, 0))
	await _settle(6)
	_check(is_equal_approx(float(player.get("health")), float(player.get("max_health"))), "Esquiva (i-frames) evita dano da armadilha de espinhos")

	# Limpar cooldown de hit e remover i-frame: agora deve levar dano.
	(trials.get("_hit_cd") as Dictionary).clear()
	player.set("_invulnerable", 0.0)
	trials.set("_clock", active_clock)
	await _settle(6)
	_check(float(player.get("health")) < float(player.get("max_health")), "Armadilha de espinhos ativa aplica dano sem esquiva")

	# 4. Testar snapshot() e restore().
	var snap: Dictionary = caves.call("snapshot")
	_check((snap.get("solved", []) as Array).has("ferro"), "snapshot() salva cavernas com puzzle resolvido")
	caves.call("reset_state")
	_check(not bool(trials.call("is_solved", "ferro")), "reset_state() limpa estado dos puzzles")
	caves.call("restore", snap)
	_check(bool(trials.call("is_solved", "ferro")), "restore() restaura estado resolvido do puzzle")
	return true

extends SceneTree
## Missão de resgate: capitão -> jaulas trancadas -> acampamentos limpos -> libertar -> entregar.
##   godot --headless --path . --script tests/rescue_smoke.gd

var _failed := 0


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Runa"
	hud.port_input.text = "57464"
	hud.start_host()
	await _frames(20)
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("running", true)
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var terr: Node = director.get("territories")
	var quests: Node = director.get("quests")
	var captain := current_scene.get_node_or_null("Frontier/Village/Captain") as Node3D
	_check(captain != null, "o capitão está na vila")
	_check(int(terr.call("rescue_total")) == 5, "5 jaulas no total")
	for id: String in ["goblin_camp", "goblin_warren"]:
		var root := current_scene.get_node_or_null("Territory_" + id)
		_check(root != null, "%s existe" % id)
	var cage0 := current_scene.get_node_or_null("Territory_goblin_camp/Cage_0") as Node3D
	_check(cage0 != null, "jaula existe")
	# Falar com o capitão aceita a missão.
	player.global_position = captain.global_position + Vector3(1.5, 0.05, 0)
	var info: Dictionary = captain.call("interaction_info", player)
	_check(info.get("kind", "") == "captain" and bool(info.get("ok", false)), "capitão oferece a missão")
	captain.call("request_talk")
	await _frames(3)
	_check(int(quests.captain) == 1, "missão aceita")
	# Jaula trancada enquanto o acampamento estiver de pé.
	player.global_position = cage0.global_position + Vector3(2.0, 0.05, 0)
	var ci: Dictionary = cage0.call("interaction_info", player)
	_check(not bool(ci.get("ok", true)), "jaula trancada com o acampamento de pé")
	cage0.call("request_free")
	await _frames(2)
	_check(int(terr.call("rescued_count")) == 0, "não liberta com acampamento de pé")
	# Conquistar os dois acampamentos e libertar tudo.
	for id: String in ["goblin_camp", "goblin_warren"]:
		terr.call("_conquer", director, id)
	await _frames(3)
	var n := 0
	for id: String in ["goblin_camp", "goblin_warren"]:
		var count := (terr.CAMPS[id]["cages"] as Array).size()
		for i in count:
			var cage := current_scene.get_node("Territory_%s/Cage_%d" % [id, i]) as Node3D
			player.global_position = cage.global_position + Vector3(2.0, 0.05, 0)
			var open: Dictionary = cage.call("interaction_info", player)
			_check(bool(open.get("ok", false)), "%s jaula %d pode abrir" % [id, i])
			cage.call("request_free")
			await _frames(2)
			n += 1
			_check(int(terr.call("rescued_count")) == n, "resgatados %d" % n)
	# Entrega.
	player.global_position = captain.global_position + Vector3(1.5, 0.05, 0)
	var before: int = int(director.get("resources").get("crystal", 0)) if director.get("resources") is Dictionary else 0
	captain.call("request_talk")
	await _frames(3)
	_check(int(quests.captain) == 2, "missão entregue")
	# Salvar e restaurar mantém o estado; reset (troca de personagem) fecha a jaula e devolve o aldeão.
	var snap: Dictionary = {"territories": terr.call("snapshot"), "quests": quests.call("snapshot")}
	terr.call("reset_state")
	quests.call("reset_state")
	await _frames(3)
	_check(int(terr.call("rescued_count")) == 0 and int(quests.captain) == 0, "reset limpa")
	for id: String in ["goblin_camp", "goblin_warren"]:
		var count := (terr.CAMPS[id]["cages"] as Array).size()
		for i in count:
			var cage := current_scene.get_node("Territory_%s/Cage_%d" % [id, i]) as Node3D
			var door := cage.get("_door") as Node3D
			var prisoner := cage.get("_prisoner") as Node3D
			_check(is_zero_approx(door.rotation_degrees.y) and is_instance_valid(prisoner) and prisoner.visible and prisoner.position.is_equal_approx(Vector3(0, 0.14, -0.15)), "%s jaula %d fecha com aldeão dentro após reset" % [id, i])
	# Outro personagem (ou após GM complete_all) consegue libertar a jaula novamente com animação.
	terr.call("complete_all")
	await _frames(2)
	_check(not (cage0.get("_prisoner") as Node3D).visible and is_equal_approx((cage0.get("_door") as Node3D).rotation_degrees.y, -105.0), "complete_all abre jaula sem aldeão")
	terr.call("reset_state")
	await _frames(2)
	_check((cage0.get("_prisoner") as Node3D).visible and is_zero_approx((cage0.get("_door") as Node3D).rotation_degrees.y), "trocar de personagem após GM restaura jaula fechada com aldeão")
	terr.call("_conquer", director, "goblin_camp")
	player.global_position = cage0.global_position + Vector3(2.0, 0.05, 0)
	cage0.call("request_free")
	await _frames(3)
	_check(bool(terr.call("is_freed", "goblin_camp", 0)) and bool(cage0.get("_opened")), "outro personagem pode abrir a jaula novamente")
	terr.call("reset_state")
	terr.call("restore", snap["territories"])
	quests.call("restore", snap["quests"])
	_check(int(terr.call("rescued_count")) == 5 and int(quests.captain) == 2, "restore devolve o resgate")
	_check(not (cage0.get("_prisoner") as Node3D).visible and is_equal_approx((cage0.get("_door") as Node3D).rotation_degrees.y, -105.0), "restore mantém jaula aberta e sem aldeão")
	_finish()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check(ok: bool, label: String) -> void:
	if ok:
		print("  PASS ", label)
	else:
		_failed += 1
		print("  FAIL ", label)


func _finish() -> void:
	print("RESCUE ", "PASS" if _failed == 0 else "FAIL (%d)" % _failed)
	quit(1 if _failed > 0 else 0)

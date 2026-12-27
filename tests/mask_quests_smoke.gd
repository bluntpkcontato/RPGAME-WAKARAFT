extends SceneTree
## Armaduras com máscara (nível 16 ao 20): dez missões com cinco moradores, trava de nível, exclamação,
## entrega e as cinco vestidas no jogo.
##   godot --headless --path . --script res://tests/mask_quests_smoke.gd
##   Fotos (com janela): ... -- <pasta>

const Data = preload("res://scripts/game/game_data.gd")
const Masks = preload("res://scripts/game/mask_quests.gd")
const Places = preload("res://scripts/game/quest_places.gd")
const SETS := {"apothecary": "medico_cobre", "snow_hunter": "lobo_boreal", "snow_elder": "oraculo_violeta", "harbor_pier": "oni_rubro", "blacksmith": "colosso_magma"}

var _failures := 0
var _out := ""
var _finished := false
var director: Node
var quests: Node
var player: CharacterBody3D
var rig: Node


func _initialize() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		_out = OS.get_cmdline_user_args()[0]
		root.size = Vector2i(1280, 720)
	await _run()
	_expect(_finished, "O teste foi até o fim")
	print("MASK_QUESTS ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures)
	quit(0 if _failures == 0 else 1)


func _expect(ok: bool, what: String) -> void:
	print("  ok  " if ok else "  FALHOU  ", what)
	_failures += 0 if ok else 1


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _contact(id: String) -> Node3D:
	for n: Node3D in get_nodes_in_group("journal_contacts"):
		if n.get_meta("contact", "") == id:
			return n
	return null


func _do(action: String, id: String, source: String) -> void:
	player.global_position = _contact(source).global_position + Vector3(1.2, 0.1, 0.8)
	player.velocity = Vector3.ZERO
	quests.call("request_journal", action, id, source)


func _stage(id: String) -> int:
	return quests.call("stage_of", id, director)


func _mark(npc: Node3D) -> Label3D:
	for label: Label3D in npc.find_children("*", "Label3D", true, false):
		if label.text in ["!", "?"]:
			return label
	return null


func _shot(file: String, zoom: float) -> void:
	if _out.is_empty():
		return
	player.reset_physics_interpolation()
	rig.set("_user_zoom", zoom)
	rig.call("set_target", player, true)
	await _wait(40)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(file + ".png"))


func _run() -> void:
	for id: String in Masks.QUESTS:
		var q: Dictionary = Masks.QUESTS[id]
		var texts := [q["title"], q["story"], q["done_text"], q["npc"], q.get("goal", "a / b")]
		_expect(texts.all(func(t: String) -> bool: return t.split(" / ").size() == 2), "%s nas duas línguas" % id)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("mask-quests-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Teste"
	hud.port_input.text = str(47400 + OS.get_process_id() % 300)
	hud.start_host()
	await _wait(14)
	player = current_scene.get_node("Players/1")
	quests = director.get("quests")
	rig = current_scene.get_node("CameraRig")
	player.set("health", 99999.0)
	for i in 1200:     # o interior da vila é montado aos poucos
		if SETS.keys().all(func(s: String) -> bool: return _contact(s) != null):
			break
		await process_frame
	for source: String in SETS:
		_expect(_contact(source) != null, "%s está no mundo" % source)
		if _contact(source) == null:
			return
	var record: Dictionary = director.get("progress")[1]
	record["xp"] = 0
	var stages: Dictionary = quests.get("side_quest_stage")
	var talents: GDScript = load("res://scripts/game/talents.gd")
	for id: String in Masks.QUESTS:
		_expect(id not in quests.call("contact_ids", Masks.QUESTS[id]["giver"]), "%s ainda não aparece no começo" % id)
	# O que vem antes na história está feito.
	for id: String in ["king_dragon", "axle", "stripes", "harbor_pier", "snow_hunter", "snow_fire", "snow_patrol", "snow_yeti", "snow_elder", "snow_wall", "snow_red", "snow_crown", "mount_night"]:
		stages[id] = 3
	for source: String in SETS:
		var npc := _contact(source)
		player.global_position = npc.global_position + Vector3(1.2, 0.1, 0.8)
		await _wait(45)
		var mark := _mark(npc)
		_expect(mark != null and not mark.visible, "%s sem exclamação antes do nível" % source)
	for id: String in Masks.QUESTS:
		var q: Dictionary = Masks.QUESTS[id]
		var source: String = q["giver"]
		var level := int(q["level"])
		if int(director.call("level_of", 1)) < level:
			_do("accept", id, source)
			_expect(_stage(id) == 0, "%s não aceita abaixo do nível %d" % [id, level])
		while int(talents.call("level_for", int(record["xp"]))) < level:
			record["xp"] = int(record["xp"]) + 50
		player.global_position = _contact(source).global_position + Vector3(1.2, 0.1, 0.8)
		await _wait(45)
		_expect(_mark(_contact(source)).visible, "%s chama com exclamação" % source)
		_do("accept", id, source)
		_expect(_stage(id) == 1, "%s aceita e ainda não está pronta (%d)" % [id, _stage(id)])
		_expect(Places.of(director, 1, id, 1, self).is_finite(), "%s tem lugar no mapa" % id)
		_do("deliver", id, source)
		_expect(_stage(id) == 1 and not bool(director.call("has_gear", 1, q["gear_reward"][0])), "%s não entrega antes da hora" % id)
		if q.has("slay"):
			quests.get("kills")[q["slay"]] = int(q["count"])
		for r: String in q.get("need", {}):
			director.get("stash")[r] = q["need"][r]
		_expect(Places.taker(id) == source, "%s volta para %s" % [id, source])
		_do("deliver", id, source)
		_expect(_stage(id) == 3 and (q["gear_reward"] as Array).all(func(i: String) -> bool: return director.call("has_gear", 1, i)), "%s entrega %s" % [id, q["gear_reward"]])
	for source: String in SETS:
		var set_id: String = SETS[source]
		for part: String in ["helm", "armor", "legs", "gloves", "boots"]:
			var item := "%s_%s" % [set_id, part]
			director.rpc_id(1, "request_equip", str(Data.RECIPES[item]["slot"]), item)
		var npc := _contact(source)
		player.global_position = npc.global_position + (Vector3(1.2, 0.1, 0.8) if source == "apothecary" else Vector3(2.4, 0.2, 2.4))
		await _wait(30)
		var look: Dictionary = (player.get("avatar") as Node).get("_created").get("appearance")
		_expect(look["top"] == set_id and look["helm"] == set_id and look["feet"] == set_id, "%s vestido no jogo" % set_id)
		await _shot("vestido_" + set_id, 7.0)
	_finished = true

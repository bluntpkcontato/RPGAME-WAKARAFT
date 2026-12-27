extends SceneTree
## As nove missões de Azhar: contato, exclamação, ordem da história, entrega, achados ao alcance e lidos.
##   godot --headless --path . --script res://tests/desert_story_smoke.gd   -- missoes1 | missoes2 | textos
##   (três partes que correm ao mesmo tempo; sem parte, roda tudo. Fotos com janela: -- <parte> <pasta>)

const Data = preload("res://scripts/game/game_data.gd")
const Story = preload("res://scripts/game/desert_story.gd")
const FarQuests = preload("res://scripts/game/far_quests.gd")
const Places = preload("res://scripts/game/quest_places.gd")

var _failures := 0
var _out := ""
var _part := ""
var _finished := false
var director: Node
var quests: Node
var player: CharacterBody3D
var rig: Node


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_part = args[0]
	if args.size() > 1:
		_out = args[1]
		root.size = Vector2i(1280, 720)
	await _run()
	_expect(_finished, "O teste foi até o fim")
	print("DESERT_STORY ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures)
	quit(0 if _failures == 0 else 1)


func _expect(ok: bool, what: String) -> void:
	print("  ok  " if ok else "  FALHOU  ", what, "   · %.0f s" % (Time.get_ticks_msec() / 1000.0))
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


func _find(name: String) -> Node3D:
	for n: Node3D in get_nodes_in_group("far_finds"):
		if str(n.name) == name:
			return n
	return null


## Chega perto por algum lado livre e o aviso de examinar aponta para `node`.
func _reach(node: Node3D) -> bool:
	for turn in 8:
		var a := TAU * turn / 8.0 + 1.2
		player.global_position = WorldTerrain.snap(node.global_position + Vector3(cos(a), 0, sin(a)) * 1.7, 0.1)
		player.velocity = Vector3.ZERO
		for i in 20:
			await physics_frame
			if player.get("_interact_target") == node:
				return true
	return false


func _inside_rock(node: Node3D) -> Array:
	var ball := PhysicsShapeQueryParameters3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.35
	ball.shape = shape
	ball.transform.origin = node.global_position + Vector3.UP * 0.75
	ball.collision_mask = 1
	return node.get_world_3d().direct_space_state.intersect_shape(ball).map(func(h: Dictionary) -> String: return str((h["collider"] as Node).get_path())).filter(func(p: String) -> bool: return not p.contains(str(node.name)))


func _run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("desert-story-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Teste"
	hud.port_input.text = str(47700 + OS.get_process_id() % 300)
	hud.start_host()
	await _wait(14)
	player = current_scene.get_node("Players/1")
	quests = director.get("quests")
	rig = current_scene.get_node("CameraRig")
	player.set("health", 999999.0)
	var journal := get_first_node_in_group("journal")
	for i in 1500:
		if Story.CONTACTS.values().all(func(s: String) -> bool: return _contact(s) != null):
			break
		await process_frame
	for who: String in Story.CONTACTS:
		_expect(_contact(Story.CONTACTS[who]) != null, "%s está no mundo" % who)
	director.get("progress")[1]["xp"] = 200000
	var stages: Dictionary = quests.get("side_quest_stage")
	director.set("phase_time", float(director.get("phase_length")) * 0.4)      # de manhã cedo os moradores ainda dormem
	await _wait(30)
	_expect(quests.call("contact_ids", "azhar_yusuf").is_empty() and quests.call("contact_ids", "azhar_dalia").is_empty(), "A história começa pela Zara")
	for id: String in Story.QUESTS:
		if not _part in ["", "missoes1" if Story.QUESTS.keys().find(id) < 4 else "missoes2"]:
			stages[id] = 3
			continue
		var q: Dictionary = Story.QUESTS[id]
		var source: String = q["giver"]
		for before: String in q["after"]:
			_expect(_stage(before) == 3, "%s vem depois de %s" % [id, before])
		player.global_position = _contact(source).global_position + Vector3(1.2, 0.1, 0.8)
		for i in 45:
			await process_frame
			if _mark(_contact(source)).visible:
				break
		_expect(_contact(source).visible and _mark(_contact(source)).visible, "%s chama com exclamação" % source)
		_expect(source.begins_with("azhar_") and id in quests.call("contact_ids", source), "%s oferece %s" % [source, id])
		if not _out.is_empty():
			var npc := _contact(source)
			journal.call("talk", player, npc, npc.call("interaction_info", player))
			await _shot("fala_" + id, 7.0)
			journal.call("close")
		_do("accept", id, source)
		_expect(_stage(id) == 1, "%s aceita (%d)" % [id, _stage(id)])
		var at := Places.of(director, 1, id, 1, self)
		_expect(at.is_finite() and WorldTerrain.realm(at) == "deserto", "%s tem lugar no deserto (%s)" % [id, at])
		_do("deliver", id, source)
		_expect(_stage(id) == 1, "%s não entrega antes da hora" % id)
		if q.has("slay"):
			quests.get("kills")[q["slay"]] = int(q["count"])
		for r: String in q.get("need", {}):
			director.get("stash")[r] = q["need"][r]
		for i in (q.get("finds", []) as Array).size():
			var find := _find("Find_%s_%d" % [id, i])
			_expect(_inside_rock(find).is_empty(), "%s %d livre %s" % [id, i, _inside_rock(find)])
			_expect(await _reach(find), "%s %d ao alcance" % [id, i])
			await _shot("%s_%d" % [id, i], 9.0)
			find.rpc_id(1, "request_search")
			await _wait(3)
			_expect(quests.call("far_count", id) == i + 1 and bool(journal.get("active")), "%s %d abre para ler" % [id, i])
			journal.call("close")
		_expect(_stage(id) == 2, "%s pronta" % id)
		var xp := int(director.call("xp_of", 1))
		_do("deliver", id, source)
		_expect(_stage(id) == 3 and int(director.call("xp_of", 1)) == xp + int(q["xp"]), "%s paga %d" % [id, int(q["xp"])])
	for id: String in FarQuests.LORE:
		if not id.begins_with("desert_") or not _part in ["", "textos"]:
			continue
		var text := _find("Lore_" + id)
		_expect(_inside_rock(text).is_empty(), "%s livre %s" % [id, _inside_rock(text)])
		_expect(await _reach(text), "%s ao alcance" % id)
		await _shot(id, 9.0)
	for beats: Dictionary in Story.SCENES.values():
		_expect(beats.has("deliver"), "conversa de entrega")
	_finished = true

extends SceneTree
## Capítulo II (Terras Nevadas) do começo ao fim: dez missões, Rei Baltar, conversas e guarda-eco.
##   godot --headless --path . --script res://tests/snow_story_smoke.gd
##   Fotos: tests/snow_story_capture.gd

const Data = preload("res://scripts/game/game_data.gd")
const Quests = preload("res://scripts/game/quests.gd")
const Places = preload("res://scripts/game/quest_places.gd")
const Story = preload("res://scripts/game/snow_story.gd")
const SnowMap = preload("res://scripts/world/snow_map.gd")
const FarFind = preload("res://scripts/world/far_find.gd")
var _failures := 0
var _out := ""
var _finished := false
var director: Node
var quests: Node
var campaign: Node
var player: CharacterBody3D
var journal: Node
var rig: Node


func _initialize() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		_out = OS.get_cmdline_user_args()[0]
		root.size = Vector2i(1280, 720)
	await _run()
	_expect(_finished, "O teste foi até o fim")
	print("SNOW_STORY ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures)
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


func _go(id: String) -> void:
	player.global_position = WorldTerrain.snap(_contact(id).global_position + Vector3(1.3, 0, 1.3), 0.2)
	player.velocity = Vector3.ZERO


func _do(action: String, id: String, source: String) -> void:
	_go(source)
	quests.call("request_journal", action, id, source)


func _stage(id: String) -> int:
	return quests.call("stage_of", id, director)


func _mission() -> String:
	return str((campaign.call("current_mission") as Dictionary).get("id", ""))


func _settle() -> void:
	var was := _mission()
	for i in 60:
		await process_frame
		if _mission() != was:
			return


func _until(check: Callable) -> void:
	for i in 400:
		if check.call():
			return
		await process_frame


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
	# Dados: toda missão do capítulo aponta para uma missão que existe, com texto nas duas línguas.
	for m: Dictionary in campaign_missions():
		var id: String = m["objectives"][0]["quest"]
		_expect(Quests.SIDE_QUESTS.has(id), "Missão %s tem quem a dê" % m["id"])
	for id: String in Story.QUESTS:
		for field: String in ["title", "story", "done_text"]:
			_expect(str(Story.QUESTS[id][field]).split(" / ").size() == 2, "%s.%s em duas línguas" % [id, field])
	for id: String in Story.SCENES:
		for when: String in Story.SCENES[id]:
			for beat: Dictionary in Story.SCENES[id][when]:
				var said: Array = (beat["choices"] as Array).reduce(func(a: Array, c: Array) -> Array: return a + c, []) if beat.has("choices") else [beat["who"], beat["text"]]
				for t: String in said:
					if t.split(" / ").size() != 2:
						_expect(false, "Fala em duas línguas: " + t)
	for kind: String in ["frost_yeti", "frost_dragon", "echo_guard"]:
		print("  nível ", kind, " = ", Data.ENEMIES[kind]["fixed_level"], " vida ", Data.ENEMIES[kind]["health"])
	_expect(int(Data.ENEMIES["frost_yeti"]["fixed_level"]) == 18 and int(Data.ENEMIES["frost_dragon"]["fixed_level"]) == 19, "Yeti no 18, Dragão de Gelo no 19")

	await _start()

	# Mundo antigo que já tinha acabado a terra entra sozinho na neve.
	campaign.call("set_chapter", "earth")
	campaign.call("set_step", (preload("res://scripts/game/campaign.gd").MISSIONS["earth"] as Array).size())
	quests.get("kills")["red_dragon"] = 1
	await _settle()
	_expect(_mission() == "snow_fire", "Terra terminada abre a neve (%s)" % _mission())
	_expect(campaign.call("finished").size() == (preload("res://scripts/game/campaign.gd").MISSIONS["earth"] as Array).size(), "Diário guarda as missões da terra")

	var king := _contact(Story.BALTAR)
	_expect(king != null and not king.visible, "Baltar escondido no começo")
	_expect((quests.call("contact_ids", Story.BALTAR) as Array).is_empty(), "Escondido não oferece nada")
	_do("accept", "snow_crown", "snow_owl")
	_expect(_stage("snow_crown") == 0, "Não dá para pular a ordem")

	# 1 Gente do Fogo
	_do("accept", "snow_fire", "snow_chief")
	_expect(_stage("snow_fire") == 2 and Places.taker("snow_fire") == "snow_elder", "Recado aceito: levar a Ulmar")
	_do("deliver", "snow_fire", "snow_chief")
	_expect(_stage("snow_fire") == 2, "Torvak não recebe o próprio recado")
	await _finish("snow_fire", "snow_elder", "snow_boot")
	# 2 Bota de Rei
	_do("accept", "snow_hunter", "snow_hunter")
	quests.get("kills")["frost_sabertooth"] = 1
	await _finish("snow_hunter", "snow_hunter", "snow_patrol")
	# 3 A Ronda
	_do("accept", "snow_patrol", "snow_hunter")
	_expect(_stage("snow_patrol") == 1 and Places.of(director, 1, "snow_patrol", _stage("snow_patrol"), self) != Vector3.INF, "O forte aparece no mapa")
	quests.get("kills")["frost_commander"] = 1
	await _finish("snow_patrol", "snow_hunter", "snow_bowls")
	# 4 Duas Tigelas
	_do("accept", "snow_yeti", "snow_yeti")
	for r: String in Quests.SIDE_QUESTS["snow_yeti"]["need"]:
		director.get("stash")[r] = Quests.SIDE_QUESTS["snow_yeti"]["need"][r]
	await _finish("snow_yeti", "snow_yeti", "snow_wall")
	# 5 A Frase Raspada
	_do("accept", "snow_wall", "snow_elder")
	quests.get("kills")["cave_warden"] = 1
	_expect(_stage("snow_wall") == 1, "Só o guardião não basta: falta ler a pedra")
	var stone: Node3D
	for f: Node3D in get_nodes_in_group("far_finds"):
		if f.get("lore_id") == "winter_altar_words":
			stone = f
	_expect(stone != null, "A pedra raspada está no mundo")
	if stone != null:
		var q := PhysicsShapeQueryParameters3D.new()
		var ball := SphereShape3D.new()
		ball.radius = 0.6
		q.shape = ball
		q.collision_mask = 1
		q.transform = Transform3D(Basis(), stone.global_position + Vector3.UP * 1.2)
		var own := stone.find_children("*", "CollisionObject3D", true, false).map(func(b: CollisionObject3D) -> RID: return b.get_rid())
		q.exclude = Array(own, TYPE_RID, "", null)
		var hits := stone.get_world_3d().direct_space_state.intersect_shape(q, 4)
		_expect(hits.is_empty(), "A pedra não encosta em nada (%s)" % [hits.map(func(h: Dictionary) -> String: return str(h["collider"].get_path()))])
		player.global_position = WorldTerrain.snap(stone.global_position + Vector3(1.6, 0, 1.6), 0.2)
		await _shot("pedra", 7.0)
		quests.call("far_search", stone, director)
	await _finish("snow_wall", "snow_elder", "snow_red")
	# 6 Vermelho é Aviso
	var lands: Node = root.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n.get("_warning") != null)[0]
	await _until(func() -> bool: return float(lands.get("_warning")) > 0.4)
	_expect(float(lands.get("_warning")) > 0.4, "A aurora fica vermelha (%s)" % lands.get("_warning"))
	_do("accept", "snow_red", "snow_elder")
	director.call("_enter_phase", "night")
	player.global_position = WorldTerrain.snap(Vector3(-50, 0, -940), 0.2)
	var guards := 0
	for i in 400:
		await process_frame
		player.set("health", 99999.0)
		guards = _guards().size()
		if guards >= 4:
			break
	_expect(guards >= 3, "A guarda-eco ronda o santuário à noite (%d)" % guards)
	await _shot("guarda_eco", 9.0)
	var struck := false
	for i in 500:
		await process_frame
		player.set("health", 99999.0)
		struck = struck or _guards().any(func(g: Node) -> bool: return g.has_meta("echo_left_at"))
		if struck:
			break
	if DisplayServer.get_name() != "headless":
		_expect(struck, "O golpe deixa o eco para trás")
	await _shot("golpe_eco", 9.0)
	quests.get("kills")["echo_guard"] = 0
	for g: Node in _guards().slice(0, 1):
		g.call("take_damage", 99999.0, player)
	await _wait(20)
	print("  abate contado: ", quests.get("kills").get("echo_guard", 0))
	quests.get("kills")["echo_guard"] = 3
	_expect(_stage("snow_red") == 1, "Três não bastam")
	quests.get("kills")["echo_guard"] = 4
	director.call("_enter_phase", "day")
	await _finish("snow_red", "snow_elder", "snow_crown")
	# 7 A Coroa
	_do("accept", "snow_crown", "snow_owl")
	quests.get("kills")["frost_yeti"] = 1
	await _finish("snow_crown", "snow_owl", "snow_dragon")
	# 8 O Último Rugido
	_do("accept", "snow_chief", "snow_chief")
	quests.get("kills")["frost_dragon"] = 1
	await _finish("snow_chief", "snow_chief", "snow_king")
	# 9 O Rei
	_expect(not king.visible, "Baltar só abre depois de Moko")
	_do("accept", "snow_king", "snow_yeti")
	await _wait(5)
	_expect(king.visible and _stage("snow_king") == 2, "Moko abre a porta e Baltar aparece")
	var at := king.global_position
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.4
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = cap
	room.collision_mask = 1
	room.transform = Transform3D(Basis(), at + Vector3.UP * 1.05)
	room.exclude = [(king.get_node("ResidentBody") as CollisionObject3D).get_rid()]
	var touch := king.get_world_3d().direct_space_state.intersect_shape(room, 4)
	_expect(touch.is_empty() and absf(at.y - WorldTerrain.height_at(at.x, at.z)) < 0.12, "Baltar no chão e com espaço (%s)" % [touch.map(func(h: Dictionary) -> String: return str(h["collider"].get_path()))])
	player.global_position = WorldTerrain.snap(at + Vector3(2.2, 0, 1.4), 0.2)
	await _shot("baltar", 7.0)
	await _talk()
	await _finish("snow_king", Story.BALTAR, "snow_boat")
	_expect(campaign.call("has_flag", "met_baltar"), "Marco: encontrou Baltar")
	# 10 O barco
	_do("accept", "snow_boat", Story.BALTAR)
	_do("deliver", "snow_boat", "harbor_pier")
	await _settle()
	_expect(_stage("snow_boat") == 3 and _mission() == "" and campaign.call("has_flag", "desert_road_open"), "Caio recebe o anel e o caminho do deserto fica aberto")
	_expect(director.call("evaluate_objectives").size() == Data.EXPLORATION_GOALS.size(), "Depois voltam os objetivos livres")
	_go(Story.BALTAR)      # a aurora só se atualiza com a câmera na neve, e a missão acabou no porto
	await _until(func() -> bool: return float(lands.get("_warning")) < 0.6)
	_expect(float(lands.get("_warning")) < 0.6, "A aurora volta ao normal (%s)" % lands.get("_warning"))
	_expect(campaign.call("finished").size() == 10 + (preload("res://scripts/game/campaign.gd").MISSIONS["earth"] as Array).size(), "O diário guarda os dois capítulos")
	await _relics(king)
	_finished = true


## Depois do capítulo: as seis missões das armaduras lendárias, em ordem e com trava de nível.
func _relics(king: Node3D) -> void:
	var record: Dictionary = director.get("progress")[1]
	var ids: Array = Story.QUESTS.keys().filter(func(id: String) -> bool: return id.begins_with("relic_"))
	_expect(ids.size() == 6, "Seis missões de relíquia")
	_expect(int(director.call("level_of", 1)) < 22, "Chega ao fim do capítulo abaixo do 22 (%d)" % int(director.call("level_of", 1)))
	_do("accept", ids[0], Story.BALTAR)
	_expect(_stage(ids[0]) == 0, "Abaixo do nível não aceita")
	await _wait(3)
	_expect(not (king.get("_quest_mark") as Node3D).visible, "Sem ponto de exclamação antes do nível")
	var talents: GDScript = load("res://scripts/game/talents.gd")
	for id: String in ids:
		var q: Dictionary = Story.QUESTS[id]
		var xp := int(record["xp"])
		while int(talents.call("level_for", xp)) < int(q["level"]):
			xp += 50
		record["xp"] = maxi(int(record["xp"]), xp)
		_do("accept", id, Story.BALTAR)
		_expect(_stage(id) == 1, "%s aceita no nível %d e ainda não está pronta" % [id, int(q["level"])])
		_do("deliver", id, Story.BALTAR)
		_expect(_stage(id) == 1 and not bool(director.call("has_gear", 1, q["gear_reward"][0])), "%s não entrega antes da hora" % id)
		if q.has("slay"):
			quests.get("kills")[q["slay"]] = int(q["count"])
		for r: String in q.get("need", {}):
			director.get("stash")[r] = q["need"][r]
		_expect(Places.taker(id) == Story.BALTAR, "%s volta para Baltar" % id)
		_do("deliver", id, Story.BALTAR)
		_expect(_stage(id) == 3 and (q["gear_reward"] as Array).all(func(i: String) -> bool: return director.call("has_gear", 1, i)), "%s entrega %s" % [id, q["gear_reward"]])
	for set_id: String in ["jade_lendario", "mare_lendaria", "onix_lendario"]:
		for part: String in ["helm", "armor", "legs", "gloves", "boots"]:
			director.rpc_id(1, "request_equip", str(Data.RECIPES["%s_%s" % [set_id, part]]["slot"]), "%s_%s" % [set_id, part])
		await _wait(30)
		var look: Dictionary = (player.get("avatar") as Node).get("_created").get("appearance")
		_expect(look["top"] == set_id and look["helm"] == set_id and look["feet"] == set_id, "%s vestido no jogo (%s)" % [set_id, look["top"]])
		player.global_position = WorldTerrain.snap(king.global_position + Vector3(4.0, 0, 6.0), 0.2)
		await _shot("vestido_" + set_id, 4.5)


func _start() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("snow-story-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Teste"
	hud.port_input.text = str(47400 + OS.get_process_id() % 300)
	hud.start_host()
	await _wait(14)
	player = current_scene.get_node("Players/1")
	quests = director.get("quests")
	campaign = director.get("campaign")
	rig = current_scene.get_node("CameraRig")
	player.set("health", 99999.0)
	for n: Node in root.find_children("*", "", true, false):
		if n.get_script() != null and (n.get_script() as Script).resource_path.ends_with("quest_journal.gd"):
			journal = n


func campaign_missions() -> Array:
	var list: Array = preload("res://scripts/game/campaign.gd").MISSIONS["snow"]
	_expect(list.size() == 10, "Dez missões na neve")
	return list


func _guards() -> Array:
	return (director.call("get_enemies") as Array).filter(func(e: Node) -> bool: return e.get("kind") == "echo_guard")


func _finish(id: String, source: String, following: String) -> void:
	_expect(_stage(id) == 2, "%s pronta para entregar" % id)
	_do("deliver", id, source)
	await _settle()
	_expect(_stage(id) == 3 and _mission() == following, "%s entregue; agora %s (%s)" % [id, following, _mission()])


## A conversa com Baltar pela tela do diário: falas, escolha e resposta.
func _talk() -> void:
	if journal == null:
		_expect(false, "Diário não encontrado")
		return
	var king := _contact(Story.BALTAR)
	journal.call("talk", player, king, king.call("interaction_info", player))
	await _wait(4)
	journal.set("_selected", "snow_king")
	journal.call("_refresh")
	var beats: Array = Story.SCENES["snow_king"]["deliver"]
	var heard := 0
	for i in beats.size() + 3:
		if i in [0, 3]:
			await _shot("conversa_%d" % i, 7.0)
		var choices := (journal.get("_list") as Node).find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return "Segundo o quê" in b.text)
		if not choices.is_empty():
			_expect((journal.get("_list") as Node).find_children("*", "Button", true, false).size() == 3, "Três respostas para escolher")
			(choices[0] as Button).pressed.emit()
			await _wait(2)
		var next := (journal.get("_detail") as Node).find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text.begins_with("Continuar"))
		if next.is_empty():
			break
		heard += 1
		(next[0] as Button).pressed.emit()
		await _wait(2)
	_expect(heard == beats.size(), "Conversa inteira ouvida (%d de %d)" % [heard, beats.size()])
	await _shot("conversa_fim", 7.0)
	journal.call("close")

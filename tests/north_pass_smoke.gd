extends SceneTree
## Passagem Gélida (entrada para o futuro Mapa da Neve):
## - caminho da trilha norte até o portão sem travar;
## - selo fechado antes do Dragão Vermelho e aberto após a queda dele;
## - régua de nível da Terra fechando entre 1 e 12.
##   godot --headless --path . --script res://tests/north_pass_smoke.gd

const Data = preload("res://scripts/game/game_data.gd")
const FarPlaces = preload("res://scripts/world/far_places.gd")

var _failures := 0


func _initialize() -> void:
	await _run()
	print("NORTH_PASS ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures)
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	# Régua de nível da Terra: 1–12, casando com o Dragão (10) e preparando a Neve (11+).
	_expect(Data.region_level(0.0) == 1, "Vila começa no nível 1")
	_expect(Data.region_level(95.0) == 3, "Pomar fecha no nível 3")
	_expect(Data.region_level(190.0) == 6, "Clareira Antiga chega ao nível 6")
	_expect(Data.region_level(285.0) == 9, "Ruínas/Brejo chegam ao nível 9")
	var dragon_dist := Vector2(-14.0 - Data.VILLAGE_CENTER.x, 234.0 - Data.VILLAGE_CENTER.z).length()
	var dragon_region := Data.region_level(dragon_dist)
	_expect(dragon_region >= 9 and dragon_region <= 10, "Covil do Dragão está na faixa 9–10 (%d)" % dragon_region)
	_expect(Data.region_level(420.0) == 12, "Borda extrema da Terra fecha no nível 12")

	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("north-pass-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Explorador"
	hud.port_input.text = "47512"
	hud.start_host()
	for i in 12:
		await physics_frame

	var gate := get_first_node_in_group("north_pass_gate") as Node3D
	_expect(gate != null, "Portão da Passagem Gélida existe na cena")
	var player := current_scene.get_node_or_null("Players/1") as CharacterBody3D
	_expect(player != null, "Anfitrião entrou e criou Players/1")
	if gate == null or player == null:
		return
	# Caminha da trilha norte até a frente do portão, subindo a escada.
	var waypoints: Array[Vector2] = [Vector2(28, -172), Vector2(28, -187), Vector2(28, -195), Vector2(28, -203), Vector2(28, -209)]
	player.global_position = WorldTerrain.snap(Vector3(waypoints[0].x, 0, waypoints[0].y), 0.3)
	var leg := 1
	var stuck := 0.0
	for tick in 60 * 25:
		await physics_frame
		if leg >= waypoints.size() or stuck > 2.5:
			break
		var goal := waypoints[leg]
		var flat := goal - Vector2(player.global_position.x, player.global_position.z)
		if flat.length() < 0.7:
			leg += 1
			stuck = 0.0
			continue
		var before := player.global_position
		var push := flat.normalized() * 5.2
		player.velocity = Vector3(push.x, 0.0 if player.is_on_floor() else player.velocity.y - 0.4, push.y)
		player.move_and_slide()
		stuck = stuck + 1.0 / 60.0 if before.distance_to(player.global_position) < 0.02 else 0.0
	_expect(leg >= waypoints.size(), "Herói sobe da trilha norte até o portão sem travar (trecho %d/%d)" % [leg, waypoints.size()])
	_expect(absf(player.global_position.y - FarPlaces.PASS_H) < 0.5, "Herói chega na altura do pátio (y=%.2f)" % player.global_position.y)

	# Antes do Dragão cair: portão selado e aviso de fogo dracônico.
	var events: Array = []
	director.connect("event_raised", func(kind: String, text: String) -> void: events.append([kind, text]))
	var info_locked: Dictionary = gate.call("interaction_info", player)
	_expect(info_locked.get("kind") == "north_pass" and str(info_locked.get("text", "")).contains("Selo"), "Interação mostra Selo antes do Dragão")
	gate.rpc_id(1, "request_use")
	await process_frame
	_expect(events.any(func(e: Array) -> bool: return e[0] == "warning" and str(e[1]).contains("Dragão")), "Examinar portão selado orienta a derrotar o Dragão Vermelho")

	# Depois do Dragão cair: selo rompe e abre passagem para as Terras Nevadas.
	events.clear()
	director.get("quests").get("kills")["red_dragon"] = 1
	for i in 30:
		await process_frame
	_expect(bool(director.call("is_north_pass_open")) and bool(gate.call("is_open")), "Matar o Dragão Vermelho abre a Passagem Gélida")
	var info_open: Dictionary = gate.call("interaction_info", player)
	_expect(str(info_open.get("text", "")).contains("Terras Nevadas"), "Interação muda para Atravessar · Terras Nevadas")
	gate.rpc_id(1, "request_use")
	await process_frame
	_expect(events.any(func(e: Array) -> bool: return e[0] == "campaign" and str(e[1]).contains("Terras Nevadas")), "Usar portão aberto aciona o aviso das Terras Nevadas")

	root.get_node("NetworkManager").call("leave_game")


func _expect(ok: bool, label: String) -> void:
	print("  ok  " if ok else "FAIL  ", label)
	if not ok:
		_failures += 1

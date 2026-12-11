extends SceneTree
## Estado da campanha: padrão, mudanças do anfitrião, salvar e reabrir, mundo
## antigo sem a chave "campaign", dados estragados e o caminho que o cliente usa
## para receber o estado.
##   godot --headless --path . --script res://tests/campaign_smoke.gd

const WorldSave = preload("res://scripts/game/world_save.gd")
const Campaign = preload("res://scripts/game/campaign.gd")
const GameData = preload("res://scripts/game/game_data.gd")

var _failures := 0


func _initialize() -> void:
	await _run()
	print("CAMPAIGN ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var network := root.get_node("NetworkManager")
	var save := "user://campaign-smoke-%d.save" % OS.get_process_id()
	var temp := OS.get_environment("TEMP")
	if not temp.is_empty():
		save = temp.path_join(save.get_file())
	director.set("save_path", save)

	var campaign: Node = director.get("campaign")
	_expect(campaign != null and campaign.get_parent() == director, "O diretor cria o nó Campaign")
	if campaign == null:
		return

	hud.name_input.text = "Viajante"
	hud.port_input.text = "57441"
	hud.start_host()
	await _frames(7)
	_expect(bool(director.get("running")), "O anfitrião abre o mundo")

	# Padrão de um mundo novo.
	_expect(campaign.get("chapter") == "earth" and int(campaign.get("step")) == 0, "Mundo novo começa no capítulo da Terra, missão 0")
	_expect(campaign.call("guardian_state", "earth") == "sealed" and not campaign.call("has_core", "earth"), "Guardião selado e sem núcleo no começo")

	# Mudanças do anfitrião, inclusive as inválidas.
	var changes := [0]
	campaign.connect("changed", func() -> void: changes[0] += 1)
	campaign.call("set_flag", "read_rupture")
	campaign.call("set_flag", "read_rupture")
	campaign.call("set_step", 3)
	campaign.call("set_guardian", "earth", "freed")
	campaign.call("set_core", "earth", "hearth")
	campaign.call("set_guardian", "lava", "freed")
	campaign.call("set_guardian", "air", "dead")
	campaign.call("set_core", "earth", "pocket")
	campaign.call("set_chapter", "moon")
	campaign.call("set_step", 999)
	_expect(campaign.call("has_flag", "read_rupture"), "Marco da história fica registrado")
	_expect(int(campaign.get("step")) == campaign.MAX_STEP, "Missão fica limitada ao máximo")
	_expect(campaign.call("guardian_state", "earth") == "freed" and campaign.call("guardian_state", "air") == "sealed", "Só elementos e estados válidos mudam o guardião")
	_expect(campaign.call("core_place", "earth") == "hearth", "Lugar inválido não move o núcleo")
	_expect(campaign.get("chapter") == "earth", "Capítulo inválido é ignorado")
	_expect(changes[0] == 5, "Cada mudança real avisa uma vez (%d avisos)" % changes[0])
	campaign.call("set_step", 3)

	# Salvar e reabrir.
	_expect(director.call("save_world") == OK, "O mundo é salvo")
	var snapshot := WorldSave.read(save)
	var saved: Dictionary = snapshot.get("campaign", {})
	_expect(saved.get("step") == 3 and saved.get("flags", {}).get("read_rupture") == true, "O save tem a missão e os marcos")
	_expect(saved.get("guardians", {}).get("earth") == "freed" and saved.get("cores", {}).get("earth") == "hearth", "O save tem guardiões e núcleos")
	_expect(int(snapshot.get("version", 0)) == WorldSave.VERSION and WorldSave.VERSION == 1, "A versão do save continua 1")
	network.call("leave_game")
	await _frames(5)
	_expect(int(campaign.get("step")) == 0 and not campaign.call("has_flag", "read_rupture"), "Sair da sala limpa a campanha")
	_expect(director.call("prepare_saved_world"), "O mundo salvo pode ser reaberto")
	hud.start_host()
	await _frames(9)
	_expect(int(campaign.get("step")) == 3 and campaign.call("has_flag", "read_rupture"), "Reabrir devolve a missão e os marcos")
	_expect(campaign.call("guardian_state", "earth") == "freed" and campaign.call("core_place", "earth") == "hearth", "Reabrir devolve guardiões e núcleos")
	network.call("leave_game")
	await _frames(5)

	# Mundo antigo, salvo antes da campanha: abre normalmente, no padrão.
	var old := snapshot.duplicate(true)
	old.erase("campaign")
	old["stash"]["wood"] = 31
	_expect(WorldSave.write(save, old) == OK, "Grava um mundo no formato antigo")
	_expect(director.call("prepare_saved_world"), "O mundo antigo é aceito")
	hud.start_host()
	await _frames(9)
	_expect(int(director.get("stash").get("wood", 0)) == 31, "O mundo antigo mantém o estoque")
	_expect(campaign.get("chapter") == "earth" and int(campaign.get("step")) == 0 and campaign.get("flags").is_empty(), "O mundo antigo começa a campanha do zero")
	network.call("leave_game")
	await _frames(5)

	# Missões do capítulo da Terra, num mundo novo.
	hud.start_host()
	await _frames(7)
	_expect(bool(director.get("expedition")), "A campanha roda no modo exploração")
	var events: Array = []
	director.connect("event_raised", func(kind: String, text: String) -> void: events.append([kind, text]))
	_expect(campaign.call("current_mission").get("id") == "last_flame", "A primeira missão é A Última Chama")
	_expect(director.call("evaluate_objectives").size() == 3, "A missão mostra os próprios objetivos, não a lista antiga")
	var xp_before := int(director.call("xp_of", 1))
	director.get("collected")["wood"] = 10
	director.get("collected")["stone"] = 6
	await _frames(4)
	_expect(int(campaign.get("step")) == 0, "Falta reforçar a fogueira: a missão não avança")
	director.get("structures")["hearth"]["built"] = true
	await _frames(4)
	_expect(campaign.call("current_mission").get("id") == "refuge", "Concluída a fogueira, vem o Refúgio")
	_expect(int(director.call("xp_of", 1)) == xp_before + 40, "A missão dá a XP prometida")
	_expect(_has_event(events, "Nova missão: Refúgio"), "Um aviso anuncia a nova missão")
	var structures: Dictionary = director.get("structures")
	structures["test_bench"] = {"kind": "workbench", "pos": Vector3(4, 0, 4), "yaw": 0.0, "built": true, "hp": 150.0}
	structures["test_tent"] = {"kind": "tent", "pos": Vector3(6, 0, 4), "yaw": 0.0, "built": true, "hp": 180.0}
	await _frames(4)
	_expect(campaign.call("current_mission").get("id") == "tools", "Bancada e barraca levam a Ferramentas")
	director.get("gear")[1] = ["stone_pick"]
	await _frames(4)
	_expect(campaign.call("current_mission").get("id") == "waystone_echoes", "A picareta leva às Ruínas do Marco")
	_expect(not campaign.call("has_flag", "read_rupture"), "A inscrição ainda não foi lida")
	events.clear()
	var ruins := current_scene.get_node("Frontier/Waystone")
	ruins.call("_sync_state", 4, 3)  # Stage.RESTORED, as duas runas acesas
	await _frames(4)
	_expect(campaign.call("has_flag", "read_rupture"), "Restaurar as ruínas registra a leitura da inscrição")
	_expect(campaign.call("current_mission").get("id") == "forge_fire", "Vozes da Vila (ainda pendente) é pulada até Fogo de Forja")
	_expect(_has_event(events, "Missão concluída: Ecos nas Ruínas"), "A fala da inscrição aparece ao concluir as ruínas")
	director.get("gear")[1] = ["stone_pick", "copper_pick"]
	structures["test_forge"] = {"kind": "forge", "pos": Vector3(8, 0, 4), "yaw": 0.0, "built": true, "hp": 200.0}
	await _frames(4)
	_expect(campaign.call("current_mission").is_empty(), "Sem mais missões prontas, a campanha espera")
	_expect(director.call("evaluate_objectives").size() == GameData.EXPLORATION_GOALS.size(), "Depois disso voltam os objetivos livres de exploração")

	# Mundo antigo com progresso: as missões cumpridas passam de uma vez.
	_expect(director.call("save_world") == OK, "Salva o mundo avançado")
	var advanced := WorldSave.read(save)
	advanced.erase("campaign")
	advanced["collected"]["wood"] = 10
	advanced["collected"]["stone"] = 6
	_expect(WorldSave.write(save, advanced) == OK, "Grava o mesmo mundo sem a campanha")
	network.call("leave_game")
	await _frames(5)
	director.call("prepare_saved_world")
	hud.start_host()
	await _frames(12)
	_expect(campaign.call("current_mission").is_empty() and campaign.call("has_flag", "read_rupture"), "Um mundo antigo já avançado alcança a campanha sozinho")
	network.call("leave_game")
	await _frames(5)

	# Dados estragados: cada campo inválido volta ao padrão sem derrubar os outros.
	var dirty := Campaign.clean({"chapter": 7, "step": "3", "flags": {"ok": true, "num": 1, 5: true},
		"guardians": {"earth": "awake", "fire": 3, "sun": "freed"}, "cores": {"water": "party", "air": "lost"}})
	_expect(dirty["chapter"] == "earth" and dirty["step"] == 0, "Capítulo e missão inválidos voltam ao padrão")
	_expect(dirty["flags"] == {"ok": true}, "Só marcos verdadeiros com nome de texto ficam")
	_expect(dirty["guardians"] == {"earth": "awake"} and dirty["cores"] == {"water": "party"}, "Só guardiões e núcleos válidos ficam")
	_expect(Campaign.clean(null)["chapter"] == "earth" and Campaign.clean([1, 2])["step"] == 0, "Valor que não é dicionário vira o padrão")

	# Caminho do cliente: o mesmo método que o RPC chama aplica o estado recebido.
	var client: Node = Campaign.new()
	root.add_child(client)
	client.call("_sync_state", {"chapter": "air", "step": 2, "flags": {"met_scholar": true}, "guardians": {"earth": "freed"}, "cores": {"earth": "scholar"}})
	_expect(client.get("chapter") == "air" and int(client.get("step")) == 2 and client.call("has_flag", "met_scholar"), "O cliente aplica capítulo, missão e marcos recebidos")
	_expect(client.call("core_place", "earth") == "scholar", "O cliente aplica os núcleos recebidos")
	client.call("set_step", 5)
	_expect(int(client.get("step")) == 2, "Sem ser anfitrião, ninguém muda a campanha")
	client.queue_free()

	for path: String in [save, save + ".bak", save + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _expect(ok: bool, label: String) -> void:
	if ok:
		print("  ok  ", label)
	else:
		_failures += 1
		push_error("FAIL " + label)
		print("FAIL  ", label)


func _has_event(events: Array, start: String) -> bool:
	for event: Array in events:
		if event[0] == "campaign" and str(event[1]).begins_with(start):
			return true
	return false


func _frames(count: int) -> void:
	for i in count:
		await process_frame

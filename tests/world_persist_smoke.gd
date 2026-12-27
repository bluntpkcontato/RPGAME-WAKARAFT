extends SceneTree
## O mundo do personagem (ouro, missões, reforços, posição) fica gravado sozinho, mesmo fechando à força.
## Rode com APPDATA apontando para uma pasta de teste: grava em user://.
##   godot --headless --path . --script res://tests/world_persist_smoke.gd

const AccountStore := preload("res://scripts/game/account_store.gd")
const WorldSave := preload("res://scripts/game/world_save.gd")
const PORT := "41875"
var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	_fails += 0 if ok else 1


func _initialize() -> void:
	var user := "persist%d" % (Time.get_ticks_usec() % 1000000)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Node = current_scene.get_node("GameDirector")
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	_check(AccountStore.register(user, "senha123").get("ok", false), "conta de teste criada")
	hud.name_input.text = "Teste"
	hud.port_input.text = PORT
	d.set("autosave", true)
	hud.enter_single_world()
	for i in 30: await process_frame
	var path: String = d.get("save_path")
	_check(path.begins_with(AccountStore.WORLDS_DIR), "mundo próprio do personagem: " + path)
	var survival: Node = d.get("survival")
	var bag: Dictionary = survival.call("status", 1)
	_check(int(bag["health_potion"]) == 5 and int(bag["bandage"]) == 5, "começa com 5 poções e 5 bandagens")
	survival.call("receive_loot", 1, "health_potion", 99)
	survival.call("receive_loot", 1, "bandage", 99)
	_check(int(bag["health_potion"]) == 15 and int(bag["bandage"]) == 30, "limites: 15 poções e 30 bandagens")
	bag["health_potion"] = 2
	bag["bandage"] = 28
	(d.get("stash") as Dictionary)["gold"] = 777
	(d.get("stash") as Dictionary)["iron"] = 12
	d.call("award_gear", 1, "iron_helm")
	(d.get("gear_upgrades") as Dictionary)[1] = {"iron_helm": 2}
	d.get("progress")[1]["xp"] = 340
	d.set("_autosave_left", 0.1)
	for i in 30: await physics_frame
	var world := WorldSave.read(path)
	_check(not world.is_empty(), "gravou sozinho durante o jogo")
	_check(int((world.get("stash", {}) as Dictionary).get("gold", 0)) == 777, "ouro no arquivo")
	# reforço feito depois da última gravação do mundo, só na conta: não pode voltar atrás
	(d.get("gear_upgrades") as Dictionary)[1] = {"iron_helm": 3}
	_check(d.call("save_character", 1) == OK, "personagem gravado na conta")
	d.set("autosave", false)      # fechado à força: nada mais é gravado
	root.get_node("NetworkManager").call("leave_game")
	for i in 20: await process_frame
	_check(int((d.get("stash") as Dictionary).get("gold", 0)) == 0, "saiu do mundo")
	hud.name_input.text = "Teste"
	hud.port_input.text = PORT
	hud.enter_single_world()
	for i in 30: await process_frame
	_check(int((d.get("stash") as Dictionary).get("gold", 0)) == 777, "ouro voltou")
	_check(int((d.get("stash") as Dictionary).get("iron", 0)) == 12, "ferro voltou")
	_check(int(d.get("progress")[1]["xp"]) == 340, "experiência voltou")
	_check((d.get("gear")[1] as Array).has("iron_helm"), "elmo voltou")
	_check(int((d.get("gear_upgrades")[1] as Dictionary).get("iron_helm", 0)) == 3, "reforço mais novo voltou")
	bag = survival.call("status", 1)
	_check(int(bag["health_potion"]) == 2 and int(bag["bandage"]) == 28, "bolsa volta igual, sem repetir o kit inicial")
	# mundo perdido: ouro e materiais voltam pela conta
	(d.get("stash") as Dictionary)["gold"] = 901
	d.call("save_character", 1)
	root.get_node("NetworkManager").call("leave_game")
	for i in 20: await process_frame
	AccountStore.delete_world(user, "guardian", "Teste")
	hud.name_input.text = "Teste"
	hud.port_input.text = PORT
	hud.enter_single_world()
	for i in 30: await process_frame
	_check(int((d.get("stash") as Dictionary).get("gold", 0)) == 901, "ouro volta pela conta com o mundo perdido")
	_check(int((d.get("stash") as Dictionary).get("iron", 0)) == 12, "ferro volta pela conta com o mundo perdido")
	# mundo mais novo que a conta: vale o do mundo
	(d.get("stash") as Dictionary)["gold"] = 950
	await create_timer(1.2).timeout
	d.call("save_world")
	root.get_node("NetworkManager").call("leave_game")
	for i in 20: await process_frame
	hud.name_input.text = "Teste"
	hud.port_input.text = PORT
	hud.enter_single_world()
	for i in 30: await process_frame
	_check(int((d.get("stash") as Dictionary).get("gold", 0)) == 950, "mundo mais novo que a conta manda")
	var t := Time.get_ticks_usec()
	d.call("save_character", 1); d.call("save_world")
	print("gravar tudo leva %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	AccountStore.delete_world(user, "guardian", "Teste")
	AccountStore.delete_account(user)
	quit(1 if _fails > 0 else 0)

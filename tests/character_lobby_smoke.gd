extends SceneTree
## Teste integrado do novo fluxo:
##   Login limpo -> Lobby dos Personagens Criados (3D + cards) -> Entrar no Mundo (sala única) -> Voltar ao Lobby.
##   godot --path . --resolution 1280x720 --script res://tests/character_lobby_smoke.gd -- [pasta_fotos]

const AccountStore = preload("res://scripts/game/account_store.gd")
const HeroAppearance = preload("res://scripts/player/hero_appearance.gd")

var _failed := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else ""
	if not out.is_empty():
		DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)

	# Usa pasta isolada para não sujar as contas reais do jogador
	var tmp_dir := "user://_test_lobby_accounts"
	AccountStore.logout(tmp_dir)
	AccountStore.delete_account("heroi_teste", tmp_dir)

	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	await _frames(10)

	var hud: Node = current_scene.get_node("Interface/MultiplayerHud")
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("account_save_dir", tmp_dir)
	hud.set("account_dir", tmp_dir)
	hud.set("port_input", hud.get("port_input"))
	(hud.get("port_input") as LineEdit).text = "47491"

	# 1) Tela inicial é o Login limpo (sem tela de criar sala)
	_check(int(hud.get("_step")) == 1, "Inicia na tela de Login (step 1)")
	_check((hud.get("_start_screen") as Control).visible, "StartScreen (Login) visível")
	_check(not (hud.get("character_lobby") as Control).visible, "CharacterLobby oculto antes do login")
	await _frames(6)
	await _shot(out, "01_login")

	# 2) Cria conta e popula 2 heróis salvos (Guardião com Ferro Nova + Arcanista com Dragão Espiritual)
	var reg := AccountStore.register("heroi_teste", "123456", tmp_dir)
	_check(bool(reg.get("ok", false)), "Conta de teste registrada")
	var app1 := HeroAppearance.defaults()
	app1["hair"] = "topete"
	AccountStore.save_character("heroi_teste", {
		"name": "Kael",
		"class": "guardian",
		"race": "human",
		"appearance": app1,
		"level": 6,
		"progress": {"xp": 1420, "talents": {}, "attrs": {}},
		"gear": ["iron_helm", "iron_armor", "iron_legs", "iron_gloves", "iron_boots"],
		"equipped_gear": {"helm": "iron_helm", "armor": "iron_armor", "bottom": "iron_legs", "gloves": "iron_gloves", "feet": "iron_boots"},
		"survival": {},
	}, tmp_dir)
	var app2 := HeroAppearance.defaults()
	app2["hair"] = "medio"
	app2["hair_color"] = "platinado"
	AccountStore.save_character("heroi_teste", {
		"name": "Lyra",
		"class": "arcanist",
		"race": "human",
		"appearance": app2,
		"level": 9,
		"progress": {"xp": 4850, "talents": {}, "attrs": {}},
		"gear": ["spirit_dragon_helm", "spirit_dragon_armor", "spirit_dragon_legs", "spirit_dragon_gloves", "spirit_dragon_boots"],
		"equipped_gear": {"helm": "spirit_dragon_helm", "armor": "spirit_dragon_armor", "bottom": "spirit_dragon_legs", "gloves": "spirit_dragon_gloves", "feet": "spirit_dragon_boots"},
		"survival": {},
	}, tmp_dir)

	# Faz login pela UI (botão Entrar)
	AccountStore.logout(tmp_dir)
	(hud.get("account_user_input") as LineEdit).text = "heroi_teste"
	(hud.get("account_pass_input") as LineEdit).text = "123456"
	(hud.get("login_button") as Button).pressed.emit()
	await _frames(15)

	var lobby: Control = hud.get("character_lobby")
	_check(int(hud.get("_step")) == 2 and lobby.visible, "Após login vai direto para o Lobby de Personagens")
	var recs: Array = lobby.get("_records")
	_check(recs.size() == 2, "Lobby lista os 2 personagens criados (%d)" % recs.size())
	await _shot(out, "02_lobby_guardiao")

	# 3) Seleciona a segunda personagem (Lyra, Arcanista com Dragão Espiritual)
	lobby.call("_select_index", 1)
	await _frames(12)
	var sel: Dictionary = lobby.call("selected_record")
	_check(str(sel.get("name", "")) == "Lyra" and str(sel.get("class", "")) == "arcanist", "Selecionou Lyra (Arcanista) no lobby")
	await _shot(out, "03_lobby_arcanista")

	# 4) Clica em "Entrar no Mundo" (entra direto na sala única, sem criar sala manualmente!)
	var enter_btn := lobby.find_child("EnterWorldButton", true, false) as Button
	_check(enter_btn != null and not enter_btn.disabled, "Botão Entrar no Mundo habilitado")
	enter_btn.pressed.emit()
	await _frames(18)
	var net := root.get_node("NetworkManager")
	_check(net.call("is_session_active"), "Entrou direto no mundo (sala única)")
	var player := current_scene.get_node_or_null("Players/1")
	_check(player != null and str(player.get("display_name")) == "Lyra", "Entrou com o personagem selecionado (Lyra)")
	await _shot(out, "04_no_mundo")

	# 5) Sai do mundo -> deve voltar direto para o Lobby de Personagens (ainda logado)
	net.call("leave_game", "")
	await _frames(10)
	_check(int(hud.get("_step")) == 2 and lobby.visible, "Ao sair do mundo volta direto ao Lobby de Personagens")

	# Limpa conta temporária
	AccountStore.logout(tmp_dir)
	AccountStore.delete_account("heroi_teste", tmp_dir)

	print("CHARACTER_LOBBY %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)


func _shot(folder: String, name: String) -> void:
	if folder.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))
	print("  SHOT ", name)


func _check(ok: bool, what: String) -> void:
	print(("  PASS " if ok else "  FAIL ") + what)
	if not ok:
		_failed += 1


func _frames(count: int) -> void:
	for _i in count:
		await process_frame

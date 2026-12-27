extends SceneTree
## Smoke test de Conta Local & Login (1 personagem por classe):
## 1. Criar conta e validar senha incorreta / usuário duplicado
## 2. Captura de tela do lobby com painel de conta
## 3. Jogar de Guardião, ganhar XP e salvar -> sair, deslogar, logar e restaurar
## 4. Criar Arcanista na mesma conta -> mantém 1 personagem por classe (sem duplicar)

const AccountStore := preload("res://scripts/game/account_store.gd")
const SHOTS := "C:/Users/blunt/.gemini/antigravity/brain/66a4ff37-7154-482e-9301-594a1319f2b5/scratch/shots"

var _fails := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  PASS %s" % msg)
	else:
		_fails += 1
		printerr("  FAIL %s" % msg)


func _wait(frames: int) -> void:
	for _i in frames:
		await process_frame


func _snap(name: String) -> void:
	await _wait(6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [SHOTS, name])
	print("  SHOT %s/%s.png" % [SHOTS, name])


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(SHOTS)
	AccountStore.active_username = ""
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed

	var mp_hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var director := current_scene.get_node("GameDirector")
	var temp_dir := OS.get_environment("TEMP").path_join("ecos-acc-smoke-%d" % OS.get_process_id())
	mp_hud.set("account_dir", temp_dir)
	mp_hud.hero_select.call("set_account_dir", temp_dir)
	director.set("account_save_dir", temp_dir)
	director.set("autosave", false)

	# 1) Criar conta pelo painel do lobby
	await _snap("account_lobby_logged_out")
	mp_hud.register_button.pressed.emit()
	mp_hud.new_user_input.text = "BluntRPG"
	mp_hud.new_pass_input.text = "1234"
	mp_hud.new_pass_again_input.text = "1234"
	mp_hud.create_account_button.pressed.emit()
	await _wait(4)
	_check(AccountStore.active_username == "BluntRPG", "conta BluntRPG criada e conectada")
	var dup := AccountStore.register("BluntRPG", "1234", temp_dir)
	_check(not bool(dup.get("ok", true)), "bloqueia criação de conta duplicada")
	await _snap("account_lobby_logged_in")

	# 2) Joga de Guardião, ganha XP e salva na conta
	mp_hud.name_input.text = "BluntTank"
	mp_hud.hero_select.call("select_hero", "guardian")
	mp_hud.port_input.text = "47489"
	mp_hud.start_host()
	await _wait(16)
	director.set("autosave", false)
	director.set("running", true)
	director.call("grant_xp", 600)
	await _wait(6)
	var saved_lvl := int(director.call("level_of", 1))
	_check(saved_lvl >= 3, "Guardião subiu para Nv %d" % saved_lvl)
	_check(int(director.call("save_character", 1)) == OK, "Guardião salvo na conta")
	mp_hud.leave_button.pressed.emit()
	await _wait(12)

	# 3) Sair da conta, testar senha errada, e logar de volta
	mp_hud.logout_button.pressed.emit()
	await _wait(4)
	_check(AccountStore.active_username.is_empty(), "logout limpa sessão ativa")
	var bad := AccountStore.login("BluntRPG", "errada", temp_dir)
	_check(not bool(bad.get("ok", true)), "rejeita senha incorreta")
	mp_hud.account_user_input.text = "BluntRPG"
	mp_hud.account_pass_input.text = "1234"
	mp_hud.login_button.pressed.emit()
	await _wait(4)
	_check(AccountStore.active_username == "BluntRPG", "login restaurado com senha correta")

	# 4) Entrar com Guardião restaura o nível; criar Arcanista ocupa só a vaga do Arcanista
	mp_hud.hero_select.call("select_hero", "guardian")
	_check(mp_hud.name_input.text == "BluntTank", "selecionar Guardião carrega nome salvo (%s)" % mp_hud.name_input.text)
	mp_hud.port_input.text = "47490"
	mp_hud.start_host()
	await _wait(16)
	_check(int(director.call("level_of", 1)) == saved_lvl, "Guardião restaurado no Nv %d após login" % int(director.call("level_of", 1)))
	mp_hud.leave_button.pressed.emit()
	await _wait(12)

	mp_hud.hero_select.call("select_hero", "arcanist")
	mp_hud.name_input.text = "BluntMage"
	mp_hud.port_input.text = "47491"
	mp_hud.start_host()
	await _wait(16)
	director.set("autosave", false)
	director.set("running", true)
	_check(int(director.call("save_character", 1)) == OK, "Arcanista salvo na conta")
	mp_hud.leave_button.pressed.emit()
	await _wait(10)

	var chars := AccountStore.list_characters("BluntRPG", temp_dir)
	_check(chars.size() == 2 and chars.has("guardian") and chars.has("arcanist"), "conta possui exatamente 1 personagem por classe (%s)" % str(chars.keys()))

	AccountStore.logout(temp_dir)
	AccountStore.delete_account("BluntRPG", temp_dir)
	print("ACCOUNT_LOGIN %s (%d falhas)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)

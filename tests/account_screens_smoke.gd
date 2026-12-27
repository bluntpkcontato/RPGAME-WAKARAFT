extends SceneTree
## Telas de entrada no mundo online, clicando nos botões: criar conta (tela própria), cair na lista
## de personagens, voltar ao login e entrar de novo. Precisa de um servidor na porta dada:
##   ... --script res://tests/account_screens_smoke.gd -- --online 41770 [pasta das fotos]
const AccountStore := preload("res://scripts/game/account_store.gd")
var failed := 0
var shots := ""


func check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	failed += int(not ok)


func wait(ms: int, until := Callable()) -> void:
	var limit := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < limit and (until.is_null() or not until.call()):
		await process_frame


func shot(name: String) -> void:
	if shots.is_empty():
		return
	await wait(500)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [shots, name])


func click(button: Button) -> void:
	await process_frame
	await process_frame
	var at := button.get_global_rect().get_center()
	check(root.get_visible_rect().encloses(button.get_global_rect()) and button.is_visible_in_tree() and not button.disabled, "botão à vista: %s" % button.name)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = at
		event.global_position = at
		root.push_input(event, true)
		await process_frame


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	shots = args[2] if args.size() > 2 else ""
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	await wait(1500)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.server_input.text = "127.0.0.1:" + args[1]
	check(hud._start_screen.visible and not hud._register_screen.visible, "começa no login")
	await shot("1_login")
	await click(hud.register_button)
	check(hud._register_screen.visible and not hud._start_screen.visible, "criar conta é outra tela")
	await shot("2_criar_conta")

	hud.new_user_input.text = "novata"
	hud.new_pass_input.text = "segredo1"
	hud.new_pass_again_input.text = "segredo2"
	await click(hud.create_account_button)
	check("iguais" in hud._register_status_label.text and hud._register_screen.visible, "avisa senha diferente: " + hud._register_status_label.text)
	await shot("3_senha_diferente")
	hud.new_pass_input.text = "123"
	hud.new_pass_again_input.text = "123"
	await click(hud.create_account_button)
	check("6" in hud._register_status_label.text, "avisa senha curta")

	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	root.push_input(esc)
	await process_frame
	check(hud._start_screen.visible and not hud._register_screen.visible and hud.new_pass_input.text.is_empty(), "Esc volta ao login e apaga a senha")
	await click(hud.register_button)
	await click(hud.register_back_button)
	check(hud._start_screen.visible and not hud._register_screen.visible, "o botão Voltar também")

	await click(hud.register_button)
	hud.new_user_input.text = "novata"
	hud.new_pass_input.text = "segredo1"
	hud.new_pass_again_input.text = "segredo1"
	await click(hud.create_account_button)
	await wait(20000, func() -> bool: return hud._step == 2)
	check(hud._step == 2 and not hud._register_screen.visible and AccountStore.active_username == "novata", "conta criada cai nos personagens")
	await shot("4_personagens")

	await click(hud.character_lobby._logout_btn)
	check(hud._start_screen.visible and not hud.character_lobby.visible and AccountStore.active_username.is_empty(), "volta dos personagens ao login")
	check(hud.account_pass_input.text.is_empty() and hud.account_user_input.text == "novata", "usuário lembrado, senha apagada")
	await shot("5_de_volta")

	await click(hud.register_button)
	hud.new_user_input.text = "novata"
	hud.new_pass_input.text = "outrasenha"
	hud.new_pass_again_input.text = "outrasenha"
	await click(hud.create_account_button)
	await wait(20000, func() -> bool: return not hud.create_account_button.disabled)
	check(hud._register_screen.visible and hud._step == 1, "usuário já usado: fica na tela e avisa: " + hud._register_status_label.text)
	await click(hud.register_back_button)

	hud.account_pass_input.text = "segredo1"
	await click(hud.login_button)
	await wait(20000, func() -> bool: return hud._step == 2)
	check(hud._step == 2 and AccountStore.active_username == "novata", "entra de novo com a mesma conta")
	print("RESULT ", failed)
	quit(failed)

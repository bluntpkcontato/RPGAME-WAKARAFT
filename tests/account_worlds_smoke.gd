extends SceneTree
## Cada personagem é só dele: duas contas no mesmo PC não dividem herói nem mundo
## (missões, masmorras, baús). E o criador deixa girar o boneco à mão.
##   godot --path . --script res://tests/account_worlds_smoke.gd -- <pasta das fotos>

const AccountStore := preload("res://scripts/game/account_store.gd")
var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	_fails += 0 if ok else 1


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else OS.get_user_data_dir()
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)

	var ana := {"character": {"account": "Ana", "class": "guardian"}, "name": "Heroi"}
	var bia := {"character": {"account": "Bia", "class": "guardian"}, "name": "Heroi"}
	var ana2 := {"character": {"account": "Ana", "class": "ranger"}, "name": "Heroi"}
	var k1: String = director.call("_character_key", 1, ana)
	_check(k1 != director.call("_character_key", 1, bia), "contas diferentes, mesmo PC e classe: personagens separados")
	_check(k1 != director.call("_character_key", 1, ana2), "duas classes da mesma conta: personagens separados")
	var w1 := AccountStore.world_path("Ana", "guardian", "Heroi")
	var w2 := AccountStore.world_path("Bia", "guardian", "Heroi")
	var w3 := AccountStore.world_path("Ana", "ranger", "Heroi")
	_check(w1 != w2 and w1 != w3 and w2 != w3, "cada personagem tem seu arquivo de mundo (%s)" % w1)
	var keep: String = director.get("save_path")
	director.set("save_path", "user://ecos_world.save")
	director.call("use_character_world", bia["character"], "Heroi")
	_check(director.get("save_path") == w2, "entrar com o personagem usa o mundo dele")
	director.set("save_path", keep)
	# O jogo de verdade zera tudo na primeira abertura; aqui roda o mesmo reset.
	_check(AccountStore.reset_progress_once("user://ecos_world.save", "user://characters") == OK \
			and FileAccess.file_exists(AccountStore.FRESH_START_MARKER), "contas zeradas uma vez (marca v3)")
	var left := 0
	for f: String in DirAccess.get_files_at(AccountStore.DIR):
		if f.ends_with(".account"):
			left += AccountStore.list_characters(f.get_basename()).size()
	_check(left == 0, "nenhuma conta ficou com personagem antigo")

	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.call("_go_to", 3)
	await create_timer(0.8).timeout
	var sel: Control = hud.hero_select
	var hero: Node3D = sel.get("_hero3d")
	var start := hero.rotation.y
	await create_timer(1.0).timeout
	_check(is_equal_approx(hero.rotation.y, start), "boneco parado de frente (não gira sozinho)")
	await _shot(out, "criador_frente")
	sel.call("turn_hero", PI / 4.0)
	sel.call("turn_hero", PI / 4.0)
	await create_timer(0.3).timeout
	_check(absf(hero.rotation.y - start - PI / 2.0) < 0.01, "botão ▶ gira o boneco")
	await _shot(out, "criador_lado")
	var stage: Control = sel.find_child("Stage", true, false)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	stage.gui_input.emit(press)
	var drag := InputEventMouseMotion.new()
	drag.relative = Vector2(131, 0)
	stage.gui_input.emit(drag)
	press.pressed = false
	stage.gui_input.emit(press)
	_check(absf(hero.rotation.y - start - PI / 2.0 - 131 * 0.012) < 0.01, "arrastar com o mouse gira o boneco")
	sel.call("turn_hero", 0.0)
	_check(is_equal_approx(hero.rotation.y, start), "botão Frente volta de frente")
	print("ACCOUNT_WORLDS ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(_fails)


func _shot(out: String, label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(label + ".png"))

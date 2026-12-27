extends SceneTree
## Tela de criar personagem com o Druida escolhido: ... --script res://tests/druid_creator_capture.gd -- <foto.png>
func _initialize() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	print("CENA")
	await create_timer(0.6).timeout
	for words: String in ["Continuar sem conta", "+ Criar primeiro", "+ Novo personagem"]:
		for b: Button in root.find_children("*", "Button", true, false):
			if b.is_visible_in_tree() and b.text.begins_with(words):
				print("APERTA ", b.text)
				b.pressed.emit()
				break
		await create_timer(1.0).timeout
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var cards: Variant = hud.hero_select.get("_cards")
	print("CARTOES ", cards.keys() if cards != null else null)
	if cards != null and cards.has("druid"):
		cards["druid"].pressed.emit()
	await create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	print("FIM")
	quit()

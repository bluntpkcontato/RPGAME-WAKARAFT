extends SceneTree
## Fechar a mochila com o mouse em cima de um item. No jogo exportado isso derrubava o jogo
## (chamada em jogador nulo), então rodar também com o modelo de exportação:
##   export-templates/windows_release_x86_64_console.exe --headless --path . --script res://tests/inventory_close_smoke.gd -- --solo
var failures := 0


func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	failures += int(not ok)


func frames(count: int) -> void:
	for i in count:
		await process_frame


func _initialize() -> void:
	run.call_deferred()


func press(action_key: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = action_key
		key.keycode = action_key
		key.pressed = down
		root.push_input(key)
		await process_frame


func run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var mp := current_scene.find_child("MultiplayerHud", true, false)
	var port := mp.find_child("PortInput", true, false) as LineEdit
	if port != null:
		port.text = str(7800 + OS.get_process_id() % 300)
	mp.start_host()
	await frames(40)
	var player := get_first_node_in_group("players") as Node3D
	check(player != null, "jogador no mundo")
	var director := current_scene.get_node("GameDirector")
	var bag := current_scene.find_child("Inventory", true, false) as Control
	director.get("stash")["wood"] = 5
	for close_key: Key in [KEY_ESCAPE, KEY_I]:
		for what in ["poção", "material"]:
			bag.call("open_for", player, director)
			await frames(6)
			var target: Control = (bag.get("_grid") as Control).get_child(0) if what == "poção" else (bag.get("_bag_grid") as Control).get_child(0)
			(bag.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer).ensure_control_visible(target)
			await frames(3)
			var state := {"over": false}
			target.mouse_entered.connect(func() -> void: state["over"] = true)
			var move := InputEventMouseMotion.new()
			move.position = target.get_global_rect().get_center()
			move.global_position = move.position
			root.notification(Node.NOTIFICATION_VP_MOUSE_ENTER)   # sem janela, o mouse nunca "entra" sozinho
			root.push_input(move, true)
			await frames(3)
			check(state["over"], "mouse em cima: " + what)
			print("fechando com ", OS.get_keycode_string(close_key))
			await press(close_key)
			await frames(5)
			check(not bag.visible, "a mochila fechou e o jogo continua: %s, %s" % [what, OS.get_keycode_string(close_key)])
	print("INVENTORY CLOSE ", "PASS" if failures == 0 else "FAIL")
	quit(failures)

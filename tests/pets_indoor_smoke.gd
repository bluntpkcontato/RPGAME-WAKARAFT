extends SceneTree
## Entrar montado no castelo e nas três cavernas, andando pelas portas.
##   godot --headless --path . --script res://tests/pets_indoor_smoke.gd
## Com janela e "-- <pasta>" também tira fotos.
const CaveMaps = preload("res://scripts/world/cave_maps.gd")

var failures := 0
var calm := true      # tira os inimigos do caminho: eles derrubavam o herói no meio do teste


func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1


func step() -> void:
	if calm:
		for enemy: Node in get_nodes_in_group("enemies"):
			enemy.free()
	await physics_frame


func frames(count: int) -> void:
	for i in count:
		await step()


func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)
	await frames(2)


## Aperta de novo a cada quadro: sem janela o motor solta as teclas.
func hold(action: String, count: int, with := "") -> void:
	for i in count:
		Input.action_press(action)
		if not with.is_empty():
			Input.action_press(with)
		await step()


func _initialize() -> void:
	run.call_deferred()
	create_timer(95.0).timeout.connect(func() -> void:      # erro no meio não deixa o teste preso
		print("PETS INDOOR FAIL: tempo esgotado")
		quit(1))


func run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.port_input.text = str(7800 + OS.get_process_id() % 300)
	hud.start_host()
	await frames(20)
	var focus := root.gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	var hero := get_first_node_in_group("players") as PlayerController
	var pets: Node = director.get("pets")
	var space := hero.get_world_3d().direct_space_state

	pets.grant(1, "umbralisk")
	var comp: Node = hero.get_node("Companion")
	director.set("phase_time", float(director.get("phase_length")) * 0.3)

	# castelo: do pátio para o salão, pela porta
	var castle := get_first_node_in_group("castle") as Node3D
	hero.global_position = castle.to_global(Vector3(0, 0.3, 11))
	await frames(30)
	await tap("mount")
	check(hero.mount == "umbralisk", "monta no pátio do castelo (%s)" % pets.mount_problem(hero))
	await walk_to(hero, castle.to_global(Vector3(0, 0, 7.6)), 90)
	check(hero.mount == "umbralisk", "vai montado até a porta")
	await snap("castelo_porta")
	await walk_to(hero, castle.to_global(Vector3(0, 0, 1)), 150)
	var at := castle.to_local(hero.global_position)
	check(at.z < 3.0, "passa pela porta (z %.2f)" % at.z)
	check(hero.mount.is_empty() and comp.steed == null, "dentro do salão está a pé")
	await frames(50)
	await snap("castelo_dentro")
	check(comp.follower != null and absf(comp.follower.global_position.y - hero.global_position.y) < 0.6, "o pet entra junto, no chão")
	await tap("mount")
	check(hero.mount.is_empty(), "lá dentro não monta")
	await walk_to(hero, castle.to_global(Vector3(0, 0, 11)), 200)
	await frames(20)
	await tap("mount")
	check(hero.mount == "umbralisk", "do lado de fora monta de novo")

	# cavernas: pela boca, montado
	for id: String in CaveMaps.ORDER:
		var mouth := CaveMaps.mouth_trigger(id)
		var out := CaveMaps.surface_exit(id)
		hero.dismount()
		hero.global_position = out + (out - mouth).normalized() * 2.5 + Vector3.UP * 0.3
		await frames(40)
		await tap("mount")
		check(hero.mount == "umbralisk", "%s: monta na frente da boca (%s)" % [id, pets.mount_problem(hero)])
		await snap(id + "_fora")
		await walk_to(hero, mouth, 150, true)
		await frames(60)
		check(CaveMaps.cave_at(hero.global_position) == id, "%s: entra montado pela boca" % id)
		check(hero.mount.is_empty() and comp.steed == null and hero.avatar.position.length() < 0.01, "%s: chega lá embaixo a pé" % id)
		check(comp.follower != null and absf(comp.follower.global_position.y - hero.global_position.y) < 0.6 \
				and comp.follower.global_position.distance_to(hero.global_position) < 3.5, "%s: o pet desce junto" % id)
		await snap(id + "_dentro")
		await tap("mount")
		check(hero.mount.is_empty(), "%s: lá embaixo não monta" % id)
		await walk_to(hero, hero.global_position + Vector3(0, 0, -5), 90)
		await walk_to(hero, CaveMaps.exit_trigger(id), 150, true)
		await frames(60)
		check(not CaveMaps.is_underground(hero.global_position), "%s: sai de volta" % id)
		check(comp.follower != null and comp.follower.global_position.distance_to(hero.global_position) < 3.5, "%s: o pet sai junto" % id)
	root.get_node("NetworkManager").call("leave_game")
	print("PETS INDOOR ", "PASS" if failures == 0 else "FAIL %d" % failures)
	quit(0 if failures == 0 else 1)


## Anda até o ponto pelas teclas, como um jogador. `through` para quando o jogo o leva embora.
func walk_to(hero: CharacterBody3D, goal: Vector3, limit: int, through := false) -> void:
	for i in limit:
		var gap := goal - hero.global_position
		gap.y = 0.0
		if gap.length() < 0.35 or (through and gap.length() > 60.0):
			break
		var way := gap.normalized()
		var right: Vector3 = hero._get_move_direction(Vector2.RIGHT)
		var down: Vector3 = hero._get_move_direction(Vector2.DOWN)
		press("move_left", "move_right", way.dot(right))
		press("move_forward", "move_back", way.dot(down))
		await step()
	for action: String in ["move_left", "move_right", "move_forward", "move_back"]:
		Input.action_release(action)


func press(less: String, more: String, amount: float) -> void:
	Input.action_release(less)
	Input.action_release(more)
	if absf(amount) > 0.05:
		Input.action_press(more if amount > 0.0 else less, absf(amount))


func snap(label: String) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join(label + ".png"))

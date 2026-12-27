extends SceneTree
## Mede e fotografa o peso dos golpes dados e levados (precisa de janela, não minimizada):
##   godot --path . --script res://tests/impact_feel_check.gd -- <pasta> <porta>
## Depois mede quanto a cabeça de cada bicho é jogada e se a IA dele segue igual.
## Imprime quantos pixels (em 1080p) a imagem anda em cada caso e se tudo volta ao lugar.

const GameData = preload("res://scripts/game/game_data.gd")
var out := ""
var fails := 0
var player: Node3D
var director: Node
var rig: Node3D


func _initialize() -> void:
	create_timer(200).timeout.connect(func() -> void: quit(2))
	var args := OS.get_cmdline_user_args()
	out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	_mark("cena")
	director = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud._go_to(3)
	hud.hero_select.select_class("guardian")
	await create_timer(0.3).timeout
	hud.name_input.text = "Impacto"
	hud.port_input.text = args[1]
	hud.start_host()
	_mark("servidor")
	while current_scene.get_node("Players").get_child_count() == 0:
		await process_frame
	player = current_scene.get_node("Players").get_child(0)
	_mark("heroi")
	director.call("_enter_phase", "day")
	director.set("phase_time", float(director.get("phase_length")) * 0.45)
	var home := WorldTerrain.snap(Vector3(0, 0, 9)) + Vector3.UP * 0.1
	player.global_position = home
	await create_timer(1.5).timeout
	_mark("pronto")
	rig = get_first_node_in_group("game_camera")
	rig.set("cursor_lean", 0.0)
	var aim := Vector3(1, 0, -0.35).normalized()
	var foe: Node3D = director.call("_spawn_creature", "wolf", WorldTerrain.snap(home + aim * 1.8))
	foe.set_physics_process(false)
	foe.set("max_health", 90000.0)
	foe.set("health", 90000.0)
	await create_timer(1.5).timeout
	var hit := func(big: bool, kind: String) -> void:
		director.call("_hit_enemy", foe, 20.0, player, Vector3.ZERO, big, kind)
	await _case("parado", func() -> void: pass, 0.0, 0.8)
	await _case("golpe_leve", hit.bind(false, ""), 4.0, 30.0)
	await _case("golpe_pesado", hit.bind(true, ""), 12.0, 50.0)
	await _case("tiro_leve", hit.bind(false, "arrow_hit"), 1.5, 50.0)
	await _case("tiro_pesado", hit.bind(true, "arrow_hit"), 7.0, 50.0)
	var most := float(player.get("max_health"))
	for spec: Array in [["levou_leve_direita", 0.05, 1.0], ["levou_pesado_esquerda", 0.25, -1.0]]:
		player.set("health", most)
		var side: Vector3 = root.get_camera_3d().global_basis.x * float(spec[2])
		# sem "source": a defesa automática do escudo não entra no sorteio
		await _case(spec[0], func() -> void: player.call("deal_damage_from_server", most * float(spec[1]), player.global_position + side * 2.0), 8.0, 70.0)
		var body: Node3D = player.get("avatar").get("_created")
		await create_timer(0.8).timeout
		_check(body.transform.is_equal_approx(Transform3D.IDENTITY), "corpo volta ao lugar")
		_check(not (root.get_node("HurtFlash") as CanvasLayer).visible, "borda vermelha some")
	var quality := root.get_node("RenderQuality")
	quality.set("screen_shake", false)
	await _case("tremor_desligado", hit.bind(true, ""), 0.0, 0.8)
	quality.set("screen_shake", true)
	# dez acertos no mesmo quadro não podem somar
	await _case("dez_de_uma_vez", func() -> void:
		for i in 10: director.call("_fx_hit", foe.global_position + Vector3(0, 0.65, 0), true, player.get_path(), ""), 12.0, 50.0)
	printerr("IMPACTO ", "OK" if fails == 0 else "FALHOU %d" % fails)
	foe.queue_free()
	await _bodies(home, aim)


func _bodies(home: Vector3, aim: Vector3) -> void:
	rig.set("_user_zoom", 11.0)
	for kind: String in ["wolf", "goblin", "boar", "troll", "slime", "crystal_golem"]:
		var foe: Node3D = director.call("_spawn_creature", kind, WorldTerrain.snap(home + aim * 2.2))
		if foe == null:
			printerr("sem ", kind)
			continue
		foe.set_physics_process(false)
		foe.set("max_health", 90000.0)
		foe.set("health", 90000.0)
		foe.look_at(Vector3(home.x, foe.global_position.y, home.z))
		await create_timer(1.3).timeout
		var visual: Node3D = foe.get("_sprite_visual")
		for state: String in ["chase", "windup"]:
			foe.set("state", state)
			for big: bool in [false, true]:
				var before := [foe.get("state"), foe.get("_state_time"), foe.get("_attack_cd"), foe.global_position]
				var rest := _top(visual)
				await _photo("%s_%s_0antes" % [kind, state] if not big else "")
				director.call("_fx_hit", foe.global_position + Vector3(0, 0.65, 0), big, player.get_path(), "")
				var peak := 0.0
				var frames := 0
				var shot := 0
				while frames < 54:
					await process_frame
					frames += 1
					peak = maxf(peak, (_top(visual) - rest).dot(aim))
					var ms := frames * 16.7
					if big and shot == 0 and ms > 45:
						shot = 1
						await _photo("%s_%s_1trava" % [kind, state])
					elif big and shot == 1 and ms > 230:
						shot = 2
						await _photo("%s_%s_2joga" % [kind, state])
				printerr("%-14s %-7s %s topo jogado %.2f m, resto %.2f m" % [kind, state, "PESADO" if big else "leve  ", peak, (_top(visual) - rest).dot(aim)])
				_check(peak > (0.12 if big else 0.08), kind + " sente o golpe")
				_check(float(visual.get("_reel")) == 0.0, kind + " se recompõe")
				_check(before == [foe.get("state"), foe.get("_state_time"), foe.get("_attack_cd"), foe.global_position], kind + " mesma IA e lugar")
		foe.queue_free()
		await process_frame
	printerr("CORPO ", "OK" if fails == 0 else "FALHOU %d" % fails)
	quit(1 if fails > 0 else 0)


## Ponto do alto do corpo desenhado (cabeça, se houver esqueleto).
func _top(visual: Node3D) -> Vector3:
	var s: Skeleton3D = visual.get("_skeleton")
	if s != null and int(visual.get("_head_bone")) >= 0:
		return s.global_transform * s.get_bone_global_pose(int(visual.get("_head_bone"))).origin
	return visual.global_transform * Vector3(0, float(visual.get("_height")), 0)


func _photo(label: String) -> void:
	if label.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().get_region(Rect2i(340, 60, 640, 540)).save_png(out.path_join(label + ".png"))


## Dá o golpe pelo caminho do jogo e avança câmera e corpo à mão, em passos de 1/240 s: o pico não
## depende de quantos quadros por segundo a máquina faz.
func _case(label: String, what: Callable, low: float, high: float) -> void:
	await create_timer(0.7).timeout
	what.call()
	var cam := root.get_camera_3d()
	var avatar: Node3D = player.get("avatar")
	var body: Node3D = avatar.get("_created")
	var far := float(rig.get("_topdown_dist")) / float(rig.get("exploration_size"))
	# metros -> pixels em 1080p, no plano do herói
	var px := 1080.0 / (2.0 * float(rig.get("_topdown_dist")) * tan(deg_to_rad(cam.fov * 0.5))) * far
	var shake := pow(float(rig.get("_trauma")), 1.6) * float(rig.get("shake_amount")) * px
	var push := 0.0
	var lean := 0.0
	for i in 240:
		rig.call("_tick_kick", 1.0 / 240.0)
		avatar.call("_tick_recoil", 1.0 / 240.0)
		var kick: Vector3 = rig.get("_kick")
		push = maxf(push, Vector2(kick.dot(cam.global_basis.x), kick.dot(cam.global_basis.y)).length() * px)
		lean = maxf(lean, rad_to_deg(body.basis.get_rotation_quaternion().get_angle()))
		if i == 14 and label.begins_with("levou"):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join(label + ".png"))
	printerr("%-24s tranco %5.1f px  tremor %5.1f px  corpo do herói %4.1f°" % [label, push, shake, lean])
	_check(push + shake >= low and push + shake <= high, "%s entre %.1f e %.1f px" % [label, low, high])
	_check(rig.get("_kick") == Vector3.ZERO, label + " volta ao lugar")


func _check(good: bool, what: String) -> void:
	if not good:
		fails += 1
		printerr("FALHOU: ", what)


func _mark(what: String) -> void:
	printerr("[%5.1f s] %s, quadro %d" % [Time.get_ticks_msec() / 1000.0, what, Engine.get_process_frames()])

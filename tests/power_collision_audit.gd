extends SceneTree
## Mede a colisão dos poderes e golpes do herói. Uso (sem janela serve):
##   godot --headless --path . --script res://tests/power_collision_audit.gd -- <corpos|golpe|classe estilo>
## corpos: corpo de colisão contra o modelo desenhado de cada inimigo.
## golpe: onde a lâmina do Guardião está em cada instante do combo, contra o "contact".
## classe estilo: até onde cada poder fere em 8 direções e quando.

const GameData = preload("res://scripts/game/game_data.gd")
var director: Node
var player: Node3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := args[0]
	var style := args[1] if args.size() > 1 else ""
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud._go_to(3)
	hud.hero_select.select_class("guardian" if mode in ["corpos", "golpe"] else mode)
	await create_timer(0.3).timeout
	if mode == "arcanist" and style != "ice":
		hud._new_style = style
	hud.name_input.text = "Medida"
	hud.port_input.text = str(57100 + absi(hash(mode + style)) % 600)
	hud.start_host()
	while current_scene.get_node("Players").get_child_count() == 0:
		await process_frame
	player = current_scene.get_node("Players").get_child(0)
	director.progress[1]["xp"] = 90000
	director.call("_enter_phase", "day")
	player.global_position = WorldTerrain.snap(Vector3(0, 0, 9)) + Vector3.UP * 0.1
	await create_timer(1.0).timeout
	match mode:
		"corpos": await _bodies()
		"golpe": await _swings()
		_: await _powers(mode, style)
	print("MEDIDA OK")
	quit()


func _spawn(kind: String) -> Node3D:
	var before: Array = director.call("get_enemies")
	director.call("_queue_spawn", kind, 0.0, 0)
	for i in 600:
		await process_frame
		for e: Node3D in director.call("get_enemies"):
			if not e in before and e.get("kind") == kind:
				e.set_physics_process(false)
				return e
	return null


func _bodies() -> void:
	for kind: String in GameData.ENEMIES:
		var e := await _spawn(kind)
		if e == null:
			print("CORPO ", kind, " não nasceu")
			continue
		e.global_position = WorldTerrain.snap(Vector3(0, 0, 3))
		await create_timer(0.55).timeout
		var side := 0.0
		var front := 0.0
		var back := 0.0
		var top := 0.0
		for mesh: MeshInstance3D in e.get("_model_root").find_children("*", "MeshInstance3D", true, false):
			var skel := mesh.get_node_or_null(mesh.skeleton) as Skeleton3D
			var points := PackedVector3Array()
			if skel != null and mesh.skin != null:
				for b in skel.get_bone_count():
					points.append(skel.global_transform * skel.get_bone_global_pose(b).origin)
			else:
				var box := mesh.get_aabb()
				for c in 8:
					points.append(mesh.global_transform * box.get_endpoint(c))
			for p in points:
				var q: Vector3 = e.global_transform.affine_inverse() * p
				side = maxf(side, absf(q.x))
				front = maxf(front, -q.z)
				back = maxf(back, q.z)
				top = maxf(top, q.y)
		print("CORPO %-16s raio=%.2f tiro=%.2f/%.2f | desenho lado=%.2f frente=%.2f tras=%.2f topo=%.2f" % [kind, e.get("radius"), director.call("hit_radius", e), director.call("hit_height", e), side, front, back, top])
		e.queue_free()
		await process_frame


func _swings() -> void:
	var avatar: Node = player.get("avatar")
	var look: Node = player.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n.get("_gear_items") is Dictionary and not (n.get("_gear_items") as Dictionary).is_empty())[0]
	player.set_physics_process(false)
	for step in 3:
		var contact := float(GameData.CLASSES["guardian"]["basic"]["steps"][step]["contact"])
		player.call("_rpc_action", "attack", step)
		var t0 := Time.get_ticks_usec()
		var rows := []
		while (Time.get_ticks_usec() - t0) < 620000:
			await process_frame
			var blade: Node3D = look.get("_gear_items")["sword"]
			var tip := Vector3.ZERO
			for mesh: MeshInstance3D in blade.find_children("*", "MeshInstance3D", true, false) + ([blade] if blade is MeshInstance3D else []):
				var box: AABB = mesh.get_aabb()
				for c in 8:
					var p: Vector3 = mesh.global_transform * box.get_endpoint(c)
					if p.distance_to(blade.global_position) > tip.length():
						tip = p - blade.global_position
			var local: Vector3 = (look as Node3D).global_basis.orthonormalized().inverse() * (blade.global_position + tip - player.global_position)
			var angle := rad_to_deg(atan2(local.x, -local.z))
			rows.append("%.3f:%.0fg/%.2fm/%.1f" % [(Time.get_ticks_usec() - t0) / 1e6, angle, Vector2(local.x, local.z).length(), local.y])
		print("GOLPE ", step, " contato=", contact, " ", " ".join(rows))
		await create_timer(0.4).timeout
	print(avatar != null)


func _powers(class_id: String, style: String) -> void:
	var dummies: Array = []
	for i in 9:
		var e := await _spawn("wolf")
		e.set("max_health", 9e6)
		e.set("health", 9e6)
		dummies.append(e)
	var aim := Vector3(0, 0, -1)
	var home := WorldTerrain.snap(Vector3(0, 0, 9)) + Vector3.UP * 0.1
	var powers: Array = GameData.class_powers(class_id, style)
	var node: Node = director.get_node("Powers")
	for index in powers.size():
		var power: Dictionary = powers[index]
		if not power.has("damage"):
			continue
		var ranged := float(power.get("range", 0.0)) > 0.0 and power.has("radius")
		var spot := WorldTerrain.snap(home + aim * (5.0 if ranged else 3.5))
		# distância da borda do corpo ao centro do efeito
		for gap: float in [0.5, float(power.get("radius", power.get("width", 2.0))) - 0.15, float(power.get("radius", power.get("width", 2.0))) + 0.25]:
			player.global_position = home
			player.set("velocity", Vector3.ZERO)
			var travel: Vector3 = node.call("_travel", power, home, aim, spot)
			var center := home
			if ranged:
				center = spot
			if power["id"] == "leap":
				center = home + travel
			var life := []
			for i in 8:
				var way := aim.rotated(Vector3.UP, -TAU * i / 8.0)
				if power.has("width"):
					way = Vector3(1 if i % 2 == 0 else -1, 0, 0)
					center = home + aim * (0.6 + i * 1.3)
				dummies[i].global_position = WorldTerrain.snap(center + way * (gap + 0.55))
				life.append(float(dummies[i].get("health")))
			dummies[8].global_position = home + Vector3(0, 0, 60)
			await physics_frame
			await physics_frame
			player.set("mana", 999.0)
			var began := float(node.get("_time"))
			node.call("_cast", power, player, 1, aim, spot, travel)
			if power.has("move"):
				var move: Dictionary = power["move"]
				player.set("_power_move", travel)
				player.set("_power_move_wait", float(move["at"]))
				player.set("_power_move_time", float(move["time"]))
				player.set("_power_move_left", float(move["time"]))
			var when := ["-", "-", "-", "-", "-", "-", "-", "-"]
			var limit := float(power["delay"]) + float(power.get("duration", 0.6)) + float(power.get("flight", 0.0)) + 0.5
			while float(node.get("_time")) - began < limit:
				await physics_frame
				for i in 8:
					if when[i] == "-" and float(dummies[i].get("health")) < life[i] - 0.5:
						var ahead: float = aim.dot(player.global_position - home)
						when[i] = "%.2fs@%.1f" % [float(node.get("_time")) - began, ahead]
			print("PODER %-11s borda=%.2f  %s" % [power["id"], gap, "  ".join(when)])
		await create_timer(0.3).timeout

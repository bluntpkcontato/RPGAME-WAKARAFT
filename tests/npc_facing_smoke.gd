## Ninguém anda de costas: mede frente x movimento de todo morador que caminha.
## Rodar em 3 processos: "-- parte 0", "-- parte 1", "-- parte 2" (rotas divididas).
## Com janela e "-- foto <prefixo>", só fotografa cada modelo pela frente.
extends SceneTree
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	create_timer(95).timeout.connect(func(): quit(2))
	var args := OS.get_cmdline_user_args()
	if args.size() > 1 and args[0] == "foto":
		await photos(args[1]); quit(); return
	var part := int(args[1]) if args.size() > 1 else 0
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.autosave = false; d.character_save_enabled = false
	await process_frame
	root.get_node("NetworkManager").host_game(47571 + part, "Frente", {"class": "guardian"})
	await create_timer(1.0).timeout
	var walkers := {}
	for node: Node in current_scene.find_children("*", "Node3D", true, false):
		if node.get_script() != null and (node.get("_motion") != null or str(node.get("role")) == "dog"):
			walkers[node] = [node.global_position, 0.0, 0.0]
	Engine.time_scale = 2.0
	var me: Variant = current_scene.get_node("Players/1")
	var routes: Array = walkers.keys().filter(func(n: Node) -> bool: return n.get("stops") != null and n.stops.size() > 1)
	routes = routes.filter(func(n: Node) -> bool: return routes.find(n) % 3 == part)
	for i in routes.size() * 260:
		if i % 260 == 0:   # acorda quem descansa longe
			me.global_position = routes[i / 260].global_position + Vector3(4, 0.3, 4); me.velocity = Vector3.ZERO
			me._invulnerable = 99.0
		await physics_frame
		for npc: Node3D in walkers:
			var e: Array = walkers[npc]
			var step: Vector3 = (npc.global_position - e[0]) * Vector3(1, 0, 1)
			e[0] = npc.global_position
			if step.length() > 0.004 and step.length() < 0.5:
				# Frente do corpo desenhado: +Z da malha (modelos do Tripo e do herói).
				var body: Variant = npc.get("_visual")
				var mesh: Variant = body.get("_model") if body != null and body.get("_model") != null else (body.get("model") if body != null else null)
				var front: Vector3 = mesh.global_basis.z if mesh != null else -npc.global_basis.z
				e[1] += step.length()
				e[2] += step.dot(front.normalized())
	for npc: Node in routes:
		if walkers[npc][1] <= 0.5:
			print("FAIL rota parada: ", npc.name, " ", npc.display_name)
	print("sem rota: ", walkers.keys().filter(func(n: Node) -> bool: return walkers[n][1] <= 0.5 and n not in routes).map(func(n: Node) -> String: return str(n.name)))
	var moved := 0
	for npc: Node3D in walkers:
		var e: Array = walkers[npc]
		if e[1] > 0.5:
			moved += 1
			var shown: Variant = npc.get("_visual")
			var kind := str(shown.model_id) if shown != null and shown.get("model_id") != null else "corpo do herói"
			print("PASS " if e[2] / e[1] > 0.6 else "FAIL ", npc.name, " ", npc.get("display_name"), " [", kind, "] frente ", snappedf(e[2] / e[1], 0.01), " em ", snappedf(e[1], 0.1), " m")
	print("PASS " if moved > 4 else "FAIL ", moved, " moradores andaram de ", walkers.size())
	quit()

func photos(prefix: String) -> void:
	var stage := Node3D.new(); root.add_child(stage)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-35, 160, 0); stage.add_child(sun)
	var cam := Camera3D.new(); stage.add_child(cam); cam.position = Vector3(0, 1.6, -9.5); cam.look_at(Vector3(0, 1.0, 0)); cam.fov = 50; cam.make_current()
	var ids := ["smith", "mage", "king", "green_hood", "armored_guard", "royal_guard", "royal_crossbow", "royal_halberd"]
	for i in ids.size():      # -Z do morador aponta para a câmera: tem que aparecer o rosto
		var v: Node3D = preload("res://scripts/world/tripo_npc_visual.gd").new()
		v.set("model_id", ids[i]); stage.add_child(v); v.position.x = 4.9 - i * 1.4
	await create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(prefix + "frente.png")
	var k := 0
	for v: Node in stage.get_children():
		if v.get("model_id") != null:
			print("PASS " if v._anim != null and v._anim.current_animation == "Idle" else "FAIL ", v.model_id, " com esqueleto, parado")
			v.ground_speed = 1.3 if k % 2 == 0 else 0.0
			if k % 2 == 1: v.action("cheer", 0, 0.6)
			k += 1
	await create_timer(0.9).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(prefix + "anda.png")
	for v: Node in stage.get_children():
		if v.get("model_id") != null:
			print("PASS " if v._anim.current_animation == ("Walk" if v.ground_speed > 0 else "Talk") else "FAIL ", v.model_id, " ", v._anim.current_animation)
	stage.queue_free()

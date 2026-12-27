extends SceneTree
## Abre pelo caminho real (tela inicial + fatias): quando as telas aparecem, quando o mundo fica
## pronto, o maior engasgo no meio e a impressão digital. "-- pressa": aperta Entrar logo de cara.
var t0 := 0; var last := 0; var log := []; var lbl := "boot"; var where := ""
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var hurry := "pressa" in OS.get_cmdline_user_args()
	var WB: GDScript = load("res://scripts/core/world_build.gd")
	t0 = Time.get_ticks_msec(); last = t0
	node_added.connect(func(x: Node) -> void:
		where = str(x.get_path()).left(90)
		if x.name == "GameDirector":
			x.set("autosave", false); x.set("character_save_enabled", false)
			x.set("save_path", OS.get_environment("TEMP").path_join("st-%d.save" % OS.get_process_id())))
	process_frame.connect(func() -> void:
		var n := Time.get_ticks_msec(); log.append([n - last, lbl + " " + where, n - t0]); last = n)
	change_scene_to_file("res://scenes/boot.tscn")
	while current_scene == null or current_scene.name != "Main": await process_frame
	for i in 3: await process_frame
	print("TELAS em %.1f s (do processo %.1f)" % [(Time.get_ticks_msec() - t0) / 1000.0, Time.get_ticks_msec() / 1000.0]); lbl = "telas"
	root.get_node("RenderQuality").set_vsync(false, false)
	var world: Node = current_scene
	var hud: Variant = world.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Fatia"; hud.port_input.text = "57941"
	var shot := func(n: String) -> void:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://abrir_%s.png" % n)
	await create_timer(1.0).timeout
	hud._on_guest_pressed()
	await create_timer(1.0).timeout
	await shot.call("lobby")
	if hurry: hud.start_host()
	while WB.sliced: await process_frame
	print("MUNDO em %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0)); lbl = "pronto"
	if not hurry:
		var fr := log.filter(func(r: Array) -> bool: return str(r[1]).begins_with("telas"))
		var ms := fr.map(func(r: Array) -> int: return r[0]); ms.sort()
		print("QUADROS n %d mediana %d ms, p95 %d ms" % [ms.size(), ms[ms.size() / 2], ms[int(ms.size() * 0.95)]])
	log.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for r in log.slice(0, 26): print("ENGASGO %5d ms aos %6d  %s" % [r[0], r[2], r[1]])
	print("DIGITAL relevo ", hash(WorldTerrain._grid), " ", WorldTerrain._grid.size())
	var w: Node = world.find_child("Wilds", true, false)
	var h: Dictionary = w.get("_harvestables")
	var acc := 0
	for k: String in h: acc = hash([acc, k, h[k]["frame"], h[k]["max_hits"]])
	var boxes := 0; var count := 0
	for m: Node in w.get_children():
		if m is MultiMeshInstance3D:
			boxes = hash([boxes, m.name, m.multimesh.instance_count, m.multimesh.custom_aabb]); count += m.multimesh.instance_count
	print("DIGITAL plantas ", acc, " ", boxes, " ", count, " ", hash(w.get("meadow_spots")), " ", hash(w.get("water_spots")), " sorteio ", w.get("_rng").state)
	var baked := world.find_children("Baked*", "MeshInstance3D", true, false)
	var pos := Vector3.ZERO; var nor := Vector3.ZERO; var verts := 0; var idx := 0; var bad := 0
	for b: MeshInstance3D in baked:
		var a := b.mesh.surface_get_arrays(0)
		for v: Vector3 in a[Mesh.ARRAY_VERTEX]: pos += v
		for v: Vector3 in a[Mesh.ARRAY_NORMAL]:
			nor += v
			if absf(v.length() - 1.0) > 0.01: bad += 1
		verts += a[Mesh.ARRAY_VERTEX].size(); idx = hash([idx, a[Mesh.ARRAY_INDEX]])
	print("DIGITAL fundidas ", baked.size(), " vert ", verts, " pos ", pos.snapped(Vector3.ONE), " nor ", nor.snapped(Vector3.ONE), " tortas ", bad, " ind ", idx)
	print("DIGITAL nos ", get_node_count())

	if not hurry: hud.start_host()
	for i in 200:
		await process_frame
		if world.get_node_or_null("Players/1") != null: break
	print("HEROI ", world.get_node_or_null("Players/1") != null, " aos %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0), " diretor ", world.get_node("GameDirector").get("running"))
	await create_timer(1.5).timeout
	await shot.call("jogo")
	print("FILHOS ", world.get_children().map(func(n: Node) -> String: return str(n.name)))
	quit()

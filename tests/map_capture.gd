## Fotos do minimapa (vila, porto, mata, neve, caverna, noite) e do mapa M. Rodar com janela:
## --path . --script res://tests/map_capture.gd -- <prefixo_de_saida>
extends SceneTree

const CaveMaps = preload("res://scripts/world/cave_maps.gd")

var _out := "user://map_"


func _initialize() -> void:
	run.call_deferred()


func shot(n: String, crop := Rect2i()) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if crop.size.x > 0:
		var k := img.get_width() / root.get_visible_rect().size.x
		img = img.get_region(Rect2i(Vector2i(Vector2(crop.position) * k), Vector2i(Vector2(crop.size) * k)))
	img.save_png(_out + n + ".png")


func run() -> void:
	if OS.get_cmdline_user_args().size() > 0:
		_out = OS.get_cmdline_user_args()[0]
	create_timer(120).timeout.connect(func(): quit(2))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.autosave = false; d.character_save_enabled = false
	await process_frame
	root.get_node("NetworkManager").host_game(47611, "Mapa", {"class": "guardian", "appearance": preload("res://scripts/player/hero_appearance.gd").defaults()})
	await create_timer(1.5).timeout
	var p: Variant = current_scene.get_node("Players/1")
	var vw := root.get_visible_rect().size
	var mini := Rect2i(int(vw.x) - 216, 0, 216, 280)
	for spot: Array in [["vila", Vector3(-190, 3, 10)], ["porto", Vector3(18, 2, 300)], ["mata", Vector3(10, 1, 40)], ["neve", Vector3(-40, 3, -800)], ["caverna", CaveMaps.entry_point("ferro")]]:
		p.global_position = spot[1] if spot[0] == "caverna" else WorldTerrain.snap(spot[1], 0.2)
		p.velocity = Vector3.ZERO
		await create_timer(2.0).timeout
		await shot("mini_" + spot[0], mini)
		if spot[0] == "porto":
			await shot("jogo_porto")
	d.phase = "night"
	p.global_position = WorldTerrain.snap(Vector3(-190, 3, 10), 0.2)
	await create_timer(3.0).timeout
	await shot("mini_noite", mini)
	# Custo do minimapa: quadro com ele ligado e desligado, alternando, e o desenho sozinho.
	var map: Variant = root.find_children("*", "Minimap", true, false)[0]
	var spent := [0, 0]
	var frames := 0
	var t0 := 0
	for turn in 6:
		map.visible = turn % 2 == 0
		await create_timer(0.3).timeout
		t0 = Time.get_ticks_usec()
		for i in 40:
			await process_frame
		spent[turn % 2] += Time.get_ticks_usec() - t0
	map.visible = true
	print("quadro ms com minimapa ", spent[0] / 120000.0, " sem ", spent[1] / 120000.0)
	var hud: Variant = current_scene.find_child("GameHud", true, false)
	var wm: Variant = null
	for n in root.find_children("WorldMap", "", true, false):
		wm = n
	var tb := Time.get_ticks_usec()
	wm.open_for(p, d)
	print("abrir mapa ms ", (Time.get_ticks_usec() - tb) / 1000.0)
	await create_timer(0.8).timeout
	await shot("mapa_M")
	wm._zoom = 1.0
	wm._pan = Vector2.ZERO
	await create_timer(0.5).timeout
	await shot("mapa_M_todo")
	frames = 0
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 2000:
		await process_frame
		frames += 1
	print("FPS mapa ", frames / 2.0)
	wm.close_map()
	quit(0)

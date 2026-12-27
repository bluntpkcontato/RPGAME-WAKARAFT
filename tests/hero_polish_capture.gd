extends SceneTree
## Os heróis no mundo de verdade (luz, névoa e pós do jogo): fileira com roupa inicial e com set.
##   APPDATA=<pasta de teste> godot --path . --resolution 1600x900 --script res://tests/hero_polish_capture.gd -- <pasta>
const Hero = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")
const CASES := [
	["guardian", "", {"hair": "topete", "skin": "clara", "hair_color": "castanho"}],
	["arcanist", "", {"hair": "medio", "look": "sereno", "body_type": "feminino"}],
	["ranger", "", {"hair": "atras", "look": "atento"}],
	["druid", "", {"hair": "coque", "look": "firme", "skin": "morena"}],
	["guardian", "ferro", {"hair": "topete", "look": "decidido", "helm": "nenhum"}],
	["arcanist", "arcano", {"hair": "medio", "look": "sereno", "body_type": "feminino"}],
	["ranger", "cacador", {"hair": "atras", "look": "atento"}],
	["druid", "couro", {"hair": "coque", "look": "firme", "skin": "morena"}],
]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("ecos-polish-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Olhar"
	hud.port_input.text = "57541"
	hud.start_host()
	for i in 40:
		await physics_frame
	var player: Node3D = current_scene.get_node("Players/1")
	var at := Vector3(float(OS.get_environment("HX")) if OS.has_environment("HX") else 5.0, player.global_position.y, float(OS.get_environment("HZ")) if OS.has_environment("HZ") else 5.0)
	player.global_position = at + Vector3(0, 0.5, 9)
	for i in 40:
		await physics_frame
	var game_cam := root.get_camera_3d()
	var back := game_cam.global_basis.z
	back.y = 0.0
	back = back.normalized()   # do herói para a câmera
	var right := back.cross(Vector3.UP) * -1.0
	var space := (current_scene as Node3D).get_world_3d().direct_space_state
	var heroes: Array[Node3D] = []
	for i in CASES.size():
		var c: Array = CASES[i]
		var app := Appearance.defaults()
		if c[1] != "":
			for f: String in ["top", "bottom", "gloves", "helm", "feet"]:
				if Appearance.CHOICES[f].has(c[1]):
					app[f] = c[1]
		app.merge(c[2], true)
		var holder := Node3D.new()
		current_scene.add_child(holder)
		var pos: Vector3 = at + right * ((i % 4) - 1.5) * 1.7 - back * (i / 4) * 2.6
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 12, pos - Vector3.UP * 12))
		if hit:
			pos.y = hit.position.y
		holder.global_position = pos
		holder.look_at(pos + back)   # o herói olha para -Z
		var hero := Hero.new()
		hero.appearance = app
		hero.in_world = true
		holder.add_child(hero)
		hero.apply_profile({"class": c[0], "appearance": app})
		heroes.append(holder)
	(current_scene.get_node("Interface") as CanvasItem).hide() if current_scene.get_node("Interface") is CanvasItem else null
	if current_scene.get_node("Interface") is CanvasLayer:
		(current_scene.get_node("Interface") as CanvasLayer).hide()
	player.hide()
	for i in 90:
		await process_frame
	var cam := Camera3D.new()
	cam.fov = 30.0
	current_scene.add_child(cam)
	cam.make_current()
	var pitch := deg_to_rad(42.0)
	for shot: Array in [["jogo", 22.0, 42.0, 0], ["perto", 8.5, 24.0, 0], ["perto_set", 8.5, 24.0, 4]]:
		pitch = deg_to_rad(shot[2])
		for h in heroes.size():
			heroes[h].visible = shot[0] == "jogo" or (h >= shot[3] and h < shot[3] + 4)
		var mid := (heroes[shot[3]].global_position + heroes[shot[3] + 3].global_position) * 0.5 + Vector3.UP * 0.9
		cam.global_position = mid + (back * cos(pitch) + Vector3.UP * sin(pitch)) * float(shot[1])
		cam.look_at(mid)
		await _save(out, shot[0])
	for h in heroes.size():
		for k in heroes.size():
			heroes[k].visible = k == h
		var mid := heroes[h].global_position + Vector3.UP * 1.35
		cam.global_position = mid + (back * 0.93 + right * 0.3 + Vector3.UP * 0.3) * 2.7
		cam.look_at(mid)
		await _save(out, "busto_%d_%s" % [h, CASES[h][0]])
	print("PASS polish capture; fps ", Engine.get_frames_per_second())
	quit()

func _save(out: String, label: String) -> void:
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(label + ".png"))

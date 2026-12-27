extends SceneTree
## Fotos das roupas dentro do jogo de verdade: guardas, rei, mestres e o herói com cada armadura.
##   godot --path . --resolution 1280x720 --script res://tests/clothes_world_capture.gd -- <pasta>
const Uniform = preload("res://scripts/player/npc_uniform.gd")
const Hero = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")


func _initialize() -> void:
	create_timer(100).timeout.connect(func() -> void: quit(2))
	var out := OS.get_cmdline_user_args()[0]
	await process_frame
	node_added.connect(func(node: Node) -> void:
		if node.name == "GameDirector":
			node.set("autosave", false)
			node.set("character_save_enabled", false)
			node.set("save_path", OS.get_environment("TEMP").path_join("ecos-roupas-%d.save" % OS.get_process_id())))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Roupas"
	hud.port_input.text = "57481"
	hud.start_host()
	await create_timer(1.0).timeout
	director.set("phase_time", float(director.get("phase_length")) * 0.4)
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var cam := Camera3D.new()
	current_scene.add_child(cam)
	cam.fov = 30.0
	var seen := {}
	var wanted := OS.get_environment("SO").split(",", false)     # SO=king,knight limita as fotos; SO=heroi pula os moradores
	if "trono" in wanted:      # o rei do Tripo sentado, no salão
		var castle := current_scene.find_child("Rei", true, false).get_parent()
		castle.set_process(false)
		var king: Node3D = castle.get("_seated_king")
		king.visible = true
		castle.get("_walking_king").visible = false
		player.global_position = king.global_position + king.global_basis * Vector3(2.5, -0.5, 4.5)
		for side: float in [0.0, 0.7]:
			cam.global_position = king.global_position + king.global_basis * Vector3(side * 4.0, 2.3, 4.6)
			cam.look_at(king.global_position + Vector3.UP * 1.0)
			cam.make_current()
			await create_timer(0.7).timeout
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/trono_%d.png" % [out, int(side * 10)])
	for v: Variant in current_scene.find_children("*", "Node3D", true, false):
		if not is_instance_valid(v) or not v is Hero or not v.has_meta("uniform"):
			continue
		var role := str(v.get_meta("uniform"))
		if seen.has(role) or (not wanted.is_empty() and not role in wanted):
			continue
		seen[role] = true
		player.global_position = (v as Node3D).global_position + Vector3(3, 0.2, 3)
		await create_timer(0.5).timeout
		var front: Vector3 = -(v as Node3D).global_basis.z
		print(role, " visível ", v.is_visible_in_tree(), " em ", v.global_position)
		cam.global_position = v.global_position + front.rotated(Vector3.UP, 0.5) * 4.6 + Vector3.UP * 2.3
		# parede na frente: a câmera chega mais perto
		var ray := PhysicsRayQueryParameters3D.create(v.global_position + Vector3.UP * 1.6, cam.global_position)
		ray.exclude = [player.get_rid()]
		var hit: Dictionary = (v as Node3D).get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty() and v.global_position.distance_to(hit["position"]) > 2.4:
			cam.global_position = (hit["position"] as Vector3).lerp(v.global_position + Vector3.UP * 1.6, 0.12)
		cam.look_at(v.global_position + Vector3.UP * 1.0)
		cam.make_current()
		await create_timer(0.7).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/npc_%s.png" % [out, role])
	print("papéis vistos: ", seen.keys())
	var hero: Hero = player.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n is Hero)[0]
	player.global_position = WorldTerrain.snap(Vector3(-196, 0, 9), 0.1)
	if "parede" in wanted:     # a silhueta tem de aparecer atrás de uma parede, com a roupa solta
		var app: Dictionary = hero.appearance.duplicate()
		for slot: String in ["helm", "top", "bottom", "gloves", "feet"]:
			app[slot] = "safira"
		hero.apply_appearance(app)
		await create_timer(0.4).timeout
		var toward := (-hero.global_basis.z).rotated(Vector3.UP, 0.4)
		var wall := MeshInstance3D.new()
		var slab := BoxMesh.new()
		slab.size = Vector3(1.2, 3.0, 0.2)
		wall.mesh = slab
		current_scene.add_child(wall)
		wall.global_position = hero.global_position + toward * 1.8 + toward.cross(Vector3.UP) * 0.6 + Vector3.UP
		wall.rotation.y = atan2(toward.x, toward.z)
		cam.global_position = hero.global_position + toward * 4.6 + Vector3.UP * 2.6
		cam.look_at(hero.global_position + Vector3.UP * 0.95)
		cam.make_current()
		await create_timer(0.4).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/parede.png" % out)
		wall.queue_free()
	var sets := OS.get_environment("SETS").split(",", false)     # SETS=musgo,violeta escolhe as armaduras
	for set_id: String in (sets if not sets.is_empty() else PackedStringArray(["ferro", "dragao", "sombrio", "real", "pelagem", "safira"])):
		var app: Dictionary = hero.appearance.duplicate()
		for slot: String in ["helm", "top", "bottom", "gloves", "feet"]:
			app[slot] = set_id
		hero.apply_appearance(app)
		await create_timer(0.4).timeout
		var front := -hero.global_basis.z
		cam.global_position = hero.global_position + front.rotated(Vector3.UP, 0.4) * 4.6 + Vector3.UP * 2.6
		cam.look_at(hero.global_position + Vector3.UP * 0.95)
		cam.make_current()
		await create_timer(0.3).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/heroi_%s.png" % [out, set_id])
	print("PASS fotos")
	quit(0)

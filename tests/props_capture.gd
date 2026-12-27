extends SceneTree
## Folha dos objetos repetidos (baú, barril, saca, caixote, bancas), na câmera do jogo.
## godot --path . --script res://tests/props_capture.gd -- <pasta absoluta> <prefixo>

const Craft = preload("res://scripts/world/village_craft.gd")
const Structures = preload("res://scripts/world/structure_models.gd")
const Harbor = preload("res://scripts/world/harbor.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var prefix: String = args[1] if args.size() > 1 else "props"
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 800)
	var world := Node3D.new()
	root.add_child(world)
	await process_frame
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#7f9a86")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#c4cfe0")
	e.ambient_light_energy = 0.62
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 18, 0)
	sun.light_energy = 1.05
	sun.light_color = Color("#fff0d8")
	sun.shadow_enabled = true
	world.add_child(sun)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(60, 60)
	var floor_node := MeshInstance3D.new()
	floor_node.mesh = floor_mesh
	floor_node.material_override = Craft.mat("stone", "#8d897a")
	world.add_child(floor_node)

	var chest := Node3D.new()
	world.add_child(chest)
	Structures.build("chest", chest, {}, false)
	chest.position = Vector3(-4.6, 0, 1.6)

	Craft.barrel(world, Vector3(-2.6, 0, 1.6))
	Craft.sack(world, Vector3(-1.4, 0, 1.7))
	var harbor := Harbor.new()
	harbor.call("_crate", world, Vector3(-0.1, 0, 1.6), 0.35, 0.85)
	Craft.bake(Craft.stall(world, Vector3(-3.6, 0, -2.0), 0.0, "#b8463c", "potions"))
	Craft.bake(Craft.stall(world, Vector3(2.6, 0, -2.0), 0.0, "#3f6f9a", "food"))

	var open_chest := Node3D.new()
	world.add_child(open_chest)
	Structures.build("chest", open_chest, {}, false)
	open_chest.position = Vector3(-6.4, 0, 1.6)
	(open_chest.get_node("ChestModel/Lid") as Node3D).rotation.x = -1.02

	var camera := Camera3D.new()
	camera.fov = 30.0
	world.add_child(camera)
	var shots := [
		["folha", Vector3(-0.7, 0.8, -0.2), 18.5],
		["bau", Vector3(-4.6, 0.45, 1.6), 4.6],
		["aberto", Vector3(-6.4, 0.55, 1.6), 4.6],
		["avulsos", Vector3(-1.4, 0.45, 1.6), 6.6],
		["banca", Vector3(-3.6, 1.2, -1.8), 9.0],
		["banca2", Vector3(2.6, 1.2, -1.8), 9.0],
	]
	for shot: Array in shots:
		var focus: Vector3 = shot[1]
		var flat := Vector3(1, 0, 1).normalized() * cos(deg_to_rad(45.0))
		camera.position = focus + (flat + Vector3(0, sin(deg_to_rad(45.0)), 0)) * float(shot[2])
		camera.look_at(focus)
		for i in 25:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("%s-%s.png" % [prefix, shot[0]]))
	harbor.free()
	quit()

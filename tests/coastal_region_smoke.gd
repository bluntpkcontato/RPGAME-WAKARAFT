extends SceneTree

const Coast = preload("res://scripts/world/coastal_region.gd")
var failures := 0
var camera: Camera3D

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1

func frames(count: int) -> void:
	for i in count:
		await physics_frame
	await process_frame

func _initialize() -> void:
	call_deferred("run")

func capture(at: Vector3, target: Vector3, filename: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	camera.position = at
	camera.look_at(target)
	await frames(8)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/art/" + filename)

func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#99b9c5")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#a5bfd1")
	env.environment.ambient_light_energy = 0.55
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	world.add_child(sun)
	camera = Camera3D.new()
	camera.fov = 48
	camera.far = 1800
	world.add_child(camera)
	camera.position = Vector3(60, 42, 386)
	camera.look_at(Vector3(12, 0, 327))
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var mesh := MeshInstance3D.new()
	mesh.name = "MeshInstance3D"
	ground.add_child(mesh)
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	ground.add_child(shape)
	world.add_child(ground)
	WorldTerrain.build_ground(ground)
	var coast := Coast.new()
	coast.name = "CoastalRegion"
	world.add_child(coast)
	coast.call("_surface", "RiverConnection", Vector3(-45, 0.046, 74.5), Vector2(55, 527), Vector2(4.72, 0))
	await frames(3)
	check(coast.has_node("OpenSea") and coast.has_node("Waterfall/WaterfallCurtain0"), "ocean and waterfall built")
	check(coast.has_node("Harbor/MooredBoat0") and coast.has_node("Harbor/HarborFishing"), "harbor and fishing built")
	var cache := coast.get_node("HiddenWaterfallCache")
	check(int(cache.get("harvest_yield")) == 12 and cache.is_in_group("resource_nodes"), "hidden treasure uses existing loot interaction")
	check(WorldTerrain.height_at(-46.5, -182) > 0.25 and WorldTerrain.height_at(-33, -182) < 1.0, "dry passage behind waterfall reaches hidden chest")
	check(WorldTerrain.is_deep_water(Vector3(-45, 0, 325)), "river mouth opens into deep sea")
	check(WorldTerrain.is_deep_water(Vector3(0, 0, 410)), "sea supports swimming")
	for z: float in [306, 312, 320, 326, 334, 345, 370]:
		print("COAST_PROFILE ", z, " ground=", WorldTerrain.height_at(18, z), " water=", WorldTerrain.water_surface_at(Vector3(18, 0, z)))
	check(is_equal_approx(WorldTerrain.water_surface_at(Vector3(-45, 12, -207)), 12.046), "waterfall upstream level")
	check(WorldTerrain.height_at(-45, -174) < -1.0, "waterfall plunge pool")
	var packed := load("res://scenes/world/main.tscn") as PackedScene
	var state := packed.get_state()
	var invisible_walls := false
	for i in state.get_node_count():
		invisible_walls = invisible_walls or str(state.get_node_name(i)) in ["WallNorth", "WallSouth", "WallEast", "WallWest"]
	check(not invisible_walls, "old invisible map walls removed")
	var player := (load("res://scenes/player/player.tscn") as PackedScene).instantiate() as PlayerController
	world.add_child(player)
	player.global_position = Vector3(-45, -0.7, 22)
	await frames(40)
	Input.action_press("move_right")
	await frames(25)
	var visual: Node3D = player.avatar.get("_created")
	check(player.swimming and (visual.get("anim") as AnimationPlayer).current_animation == "Swim", "river movement selects Swim")
	Input.action_release("move_right")
	await frames(20)
	check((visual.get("anim") as AnimationPlayer).current_animation == "TreadWater", "stopping selects TreadWater")
	check((visual.get("_mixamo_clips") as Dictionary).size() >= 23, "all Mixamo clips available (%d)" % (visual.get("_mixamo_clips") as Dictionary).size())
	player.global_position = Vector3(18, 0.9, 339)
	player.velocity = Vector3.ZERO
	await frames(25)
	check(not player.swimming and player.is_on_floor(), "harbor pier collision keeps player above water")
	player.global_position = Vector3(0, -0.8, 410)
	await frames(35)
	check(player.swimming, "player swims in ocean")
	player.global_position = Vector3(18, WorldTerrain.height_at(18, 306) + 1.0, 306)
	camera.position = player.global_position + Vector3(0, 12, -12)
	camera.look_at(player.global_position)
	Input.action_press("move_forward")
	for i in 840:
		await physics_frame
	Input.action_release("move_forward")
	await frames(3)
	print("COAST_WALK_END", player.global_position, "swimming=", player.swimming)
	check(player.global_position.z > 360 and player.swimming, "player can walk down the pier and enter the sea")
	var enemy := (load("res://scenes/enemies/enemy.tscn") as PackedScene).instantiate() as CharacterBody3D
	enemy.position = Vector3(-40.3, 0, 22)
	enemy.set("roam_origin", enemy.position)
	world.add_child(enemy)
	enemy.set_physics_process(false)
	enemy.velocity = Vector3(-5, 0, 0)
	enemy.call("_guard_water_edge", 1.0 / 60.0)
	check(is_zero_approx(enemy.velocity.x), "mobs stop at deep river edge")
	check(not bool(enemy.call("_inside_chase_area", player)), "mobs do not pursue swimmers underwater")
	enemy.position = Vector3(-45, -1.0, 22)
	enemy.call("_physics_process", 1.0 / 60.0)
	check(not WorldTerrain.is_deep_water(enemy.position), "submerged mob recovers on dry bank")
	enemy.position = Vector3(-45, 0.10, 4)
	enemy.velocity = Vector3(3, 0, 0)
	enemy.call("_guard_water_edge", 1.0 / 60.0)
	check(enemy.velocity.x > 0, "mobs can still cross bridges")
	player.set_physics_process(false)
	player.global_position = Vector3(-33, 0.6, -182)
	for i in 240:
		player.velocity = Vector3(-3.4, -2.0, 0)
		player.move_and_slide()
		await physics_frame
	check(player.global_position.distance_to(cache.global_position) < 2.5 and bool(cache.call("_has_tool", player)), "player walks behind falls and reaches chest")
	await capture(Vector3(65, 42, 385), Vector3(12, 0, 327), "coast_harbor.png")
	await capture(Vector3(-8, 25, -135), Vector3(-45, 5, -184), "headwater_falls.png")
	print("COAST SMOKE ", "PASS" if failures == 0 else "FAIL")
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)

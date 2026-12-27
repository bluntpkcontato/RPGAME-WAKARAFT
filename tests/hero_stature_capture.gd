extends SceneTree
## Manual check (needs a window): renders the four heroes standing, walking and
## running side by side, under a low side camera (measuring view) and the game camera, next
## to 1.70 m and 1.85 m poles. Saves user://hero_stature_<view>.png.
##   godot --path . --resolution 1600x720 --script res://tests/hero_stature_capture.gd

const Visual = preload("res://scripts/player/sprite_hero_visual.gd")
var camera: Camera3D


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	root.size = Vector2i(1600, 720)
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("374c3e")
	world.add_child(env)
	camera = Camera3D.new()
	camera.fov = 40.0
	world.add_child(camera)
	camera.make_current()
	var heroes := ["haldor", "druid", "runa", "sigrid"]
	var states := [0.0, 0.5, 1.0]
	var all: Array = []
	var x := -10.0
	for pole_h: float in [1.70, 1.85]:
		var pole := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.06, pole_h, 0.06)
		pole.mesh = box
		pole.position = Vector3(x, pole_h * 0.5, 0)
		world.add_child(pole)
		x += 0.6
	for hero: String in heroes:
		for speed: float in states:
			var v := Visual.new()
			v.hero = hero
			world.add_child(v)
			v.position.x = x
			v.ratio = speed
			v.set_process(false)
			all.append(v)
			x += 1.45
		x += 0.5
	for view: String in ["low", "elevated"]:
		var degrees := 10.0 if view == "low" else 45.0
		camera.position = Vector3(0, sin(deg_to_rad(degrees)), cos(deg_to_rad(degrees))) * 15.5 + Vector3(-0.6, 0.9, 0)
		camera.look_at(Vector3(-0.6, 0.9, 0))
		for v: Node3D in all:
			v.rotation.y = -PI * 0.5 # facing screen right (side view)
			v._process(0.16)
		await process_frame
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		shot.save_png("user://hero_stature_%s.png" % view)
		print("saved ", ProjectSettings.globalize_path("user://hero_stature_%s.png" % view))
	quit(0)

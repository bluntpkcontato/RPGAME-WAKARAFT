extends SceneTree
## Manual check (needs a window): the four heroes and every sprite creature
## standing side by side next to 1 m and 2 m poles, under a low side camera (measuring view).
## Prints each creature's drawn height and saves user://roster_scale.png.
##   godot --path . --resolution 1600x600 --script res://tests/roster_scale_capture.gd

const HeroVisual = preload("res://scripts/player/sprite_hero_visual.gd")
const EnemyVisual = preload("res://scripts/enemies/sprite_enemy_visual.gd")
const GameData = preload("res://scripts/game/game_data.gd")


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("6f8a6a")
	world.add_child(env)
	var camera := Camera3D.new()
	camera.fov = 30.0
	world.add_child(camera)
	camera.make_current()
	var x := 0.0
	for pole_h: float in [1.0, 2.0, 3.0]:
		var pole := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.05, pole_h, 0.05)
		pole.mesh = box
		pole.position = Vector3(x, pole_h * 0.5, 0)
		world.add_child(pole)
		x += 0.35
	x += 0.6
	var visuals: Array = []
	for hero: String in ["haldor", "druid", "sigrid", "runa"]:
		var v := HeroVisual.new()
		v.hero = hero
		world.add_child(v)
		v.position.x = x
		v.set_process(false)
		visuals.append(v)
		x += 1.1
	for kind: String in GameData.ENEMIES:
		if not EnemyVisual.has_sprites(kind):
			continue
		var holder := Node3D.new()
		world.add_child(holder)
		holder.position.x = x + 0.6
		var v := EnemyVisual.new()
		v.enemy_kind = kind
		holder.add_child(v)
		v.set_process(false)
		visuals.append(v)
		var tall: float = v.call("standing_height") if v.has_method("standing_height") else v.bar_height() - 0.25
		print("%-14s %.2f m tall, collision radius %.2f" % [kind, tall, float(GameData.ENEMIES[kind]["radius"])])
		x += maxf(1.6, tall * 0.9)
	var mid := x * 0.5
	camera.position = Vector3(mid, 1.2 + x * 0.08, x * 1.75)
	camera.look_at(Vector3(mid, 1.1, 0))
	for v: Node3D in visuals:
		v.rotation.y = 0.0
		v._process(0.05)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://roster_scale.png")
	print("saved ", ProjectSettings.globalize_path("user://roster_scale.png"))
	quit(0)

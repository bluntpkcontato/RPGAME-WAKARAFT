extends SceneTree

const CreatedHero := preload("res://scripts/player/created_hero_visual.gd")
const Appearance := preload("res://scripts/player/hero_appearance.gd")
const SHOTS := "C:/Users/blunt/.gemini/antigravity/brain/66a4ff37-7154-482e-9301-594a1319f2b5/scratch/shots"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(SHOTS)
	root.size = Vector2i(1280, 720)
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.19, 0.22)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.65, 0.65, 0.68)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 145, 0)
	sun.light_energy = 1.2
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 26.0
	world.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.15, -7.2), Vector3(0.0, 0.95, 0.0))

	await _capture_lineup(world, ["couro", "ferro", "dragao", "safira", "sombrio", "andarilho"], "armor_lineup.png")
	await _capture_lineup(world, ["musgo", "violeta", "pelagem", "real", "noturno", "carmesim"], "armor_lineup_part2.png")
	world.free()
	quit(0)


func _capture_lineup(world: Node3D, sets: Array, filename: String) -> void:
	var holder := Node3D.new()
	world.add_child(holder)
	for i in sets.size():
		var s: String = sets[i]
		var h: Node3D = CreatedHero.new()
		h.set("in_world", false)
		h.position = Vector3(-2.5 + i * 1.0, 0.0, 0.0)
		h.rotation.y = deg_to_rad(-18.0)
		holder.add_child(h)
		var app := Appearance.defaults()
		app["top"] = s
		app["bottom"] = s
		app["gloves"] = s
		app["feet"] = s
		if s in ["dragao", "ferro"]:
			app["helm"] = s
		h.call("apply_profile", {"class": "guardian", "appearance": app})
		h.call("set_class_gear_enabled", false)

	for _f in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s" % [SHOTS, filename])
	print("SHOT ", filename)
	holder.free()

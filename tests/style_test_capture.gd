extends SceneTree
## Visual experiment only: shoots the same frozen scene "antes" and "depois".
## Every change is applied at runtime; the game files stay as they are.
##   godot --path . --script res://tests/style_test_capture.gd -- <out> <troll_hi_dir> clareira|floresta

const HERO_SPOT := Vector3(-3.0, 0.05, 10.6)

var _out := ""
var _hi := ""
var _scene := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	_hi = args[1]
	_scene = args[2]
	DirAccess.make_dir_recursive_absolute(_out)
	await _run()
	quit()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	for i in 6:
		await process_frame
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud.character_creator.set_profile({"class": "guardian", "race": "human"})
	hud.name_input.text = "Haldor"
	hud.port_input.text = "57741"
	hud.start_host()
	var players := current_scene.get_node("Players")
	while players.get_child_count() == 0:
		await create_timer(0.05).timeout
	var player: Node3D = players.get_child(0)
	var director: Node = current_scene.get_node("GameDirector")
	director.call("_enter_phase", "day")
	director.set("phase_time", director.get("phase_length") * 0.45)
	var forest := _scene == "floresta"
	if forest:
		player.global_position = HERO_SPOT
	player.get_node("VisualRoot").rotation.y = deg_to_rad(35.0)
	player.reset_physics_interpolation()
	await create_timer(6.0).timeout  # let the chapter title fade and the camera settle

	var right := root.get_camera_3d().global_basis.x
	right.y = 0.0
	var mob: Node3D = director.call("_spawn_creature", "troll", player.global_position + right.normalized() * 4.5)
	mob.set_physics_process(false)
	mob.rotation.y = deg_to_rad(90.0)
	mob.reset_physics_interpolation()
	var visual: Node = mob.find_child("EnemySprite", true, false).get_parent()
	await create_timer(2.0).timeout
	await _shot("antes")

	_darken_world()
	_sharper_troll(visual)
	var sprites: Array = []
	for node: Node in player.find_children("*", "Sprite3D", true, false):
		if (node as Sprite3D).visible:
			sprites.append(node)
	for node: Node in current_scene.find_children("BlobShadow", "MeshInstance3D", true, false):
		(node as Node3D).scale *= 1.35
	var ghost := _ghost(sprites[0])
	# Every frame: the sprite bobs and can still move after the first copy.
	process_frame.connect(_follow.bind(ghost, sprites[0]))
	await create_timer(0.8).timeout
	await _shot("depois")


## Sprites are unshaded, so dimming the lights only pushes the scenery back.
func _darken_world() -> void:
	var day_night := current_scene.get_node("DayNight")
	day_night.set_process(false)
	var sun: DirectionalLight3D = day_night.get("_sun")
	var env: Environment = day_night.get("_environment")
	sun.light_energy *= 0.78
	env.ambient_light_energy *= 0.68
	env.ambient_light_color = env.ambient_light_color.lerp(Color("#7f9bb0"), 0.35)
	env.fog_density = 0.0008
	env.adjustment_contrast = 1.09


## Same drawings rebuilt at the hero's pixel density (160 px tall for 4.2 m).
func _sharper_troll(visual: Node) -> void:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_hi.path_join("troll_atlas.json")))
	var textures: Dictionary = visual.get("_textures")
	for pose: String in textures.keys():
		textures[pose] = ImageTexture.create_from_image(Image.load_from_file(_hi.path_join("troll_%s.png" % pose)))
	var cell := Vector2(meta["cell"][0], meta["cell"][1])
	var pixel: float = 4.2 / float(meta["height_px"])
	visual.set("_cell", cell)
	visual.set("_baseline", float(meta["baseline"]))
	visual.set("_height_px", float(meta["height_px"]))
	visual.set("_pixel", pixel)
	var sprite: Sprite3D = visual.get("_sprite")
	sprite.pixel_size = pixel
	sprite.offset = Vector2(0, float(meta["baseline"]) - cell.y * 0.5)
	sprite.texture = null


## Faint copy drawn over everything: the hero stays readable behind leaves.
func _ghost(source: Sprite3D) -> Sprite3D:
	var ghost := Sprite3D.new()
	ghost.no_depth_test = true
	ghost.render_priority = 10
	ghost.shaded = false
	ghost.texture_filter = source.texture_filter
	ghost.modulate = Color(1, 1, 1, 0.5)
	current_scene.add_child(ghost)
	return ghost


func _follow(ghost: Sprite3D, source: Sprite3D) -> void:
	for property: String in ["texture", "hframes", "vframes", "frame", "offset", "pixel_size", "flip_h", "centered",
			"region_enabled", "region_rect", "global_transform"]:
		ghost.set(property, source.get(property))


func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(_scene + "_" + file + ".png"))

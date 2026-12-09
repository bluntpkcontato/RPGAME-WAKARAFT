extends SceneTree
## Verifies the Blender 5.2 Modular Hero pipeline in Godot 4.7:
##   Validate: godot --headless --path . --script res://tests/modular_hero_smoke.gd
##   Capture:  godot --path . --script res://tests/modular_hero_smoke.gd -- --capture

const Catalog = preload("res://scripts/player/character_catalog.gd")
const AvatarScene = preload("res://scenes/player/character_avatar.tscn")

var failures := 0
var _capture := false


func _initialize() -> void:
	_capture = OS.get_cmdline_user_args().has("--capture")
	call_deferred("_run")


func check(ok: bool, msg: String) -> void:
	print("PASS " if ok else "FAIL ", msg)
	if not ok:
		failures += 1


func _run() -> void:
	check(ProjectSettings.get_setting("ecos_do_ermo/visual/modular_hero", null) == true, "project setting ecos_do_ermo/visual/modular_hero defaults to true")

	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	await process_frame
	await process_frame

	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	check(hud != null, "multiplayer lobby loaded")
	var creator: Control = hud.character_creator
	var preview := creator.get_node("%CharacterAvatar") as Node3D
	var modular := preview.get_node_or_null("ModularHero")
	check(modular != null and modular.visible, "lobby preview uses ModularHero by default")
	check(not preview.get_node("Body").visible, "procedural body hidden while ModularHero is active")
	check(modular.player != null and modular.player.get_animation_list().size() > 50, "modular_hero.glb imported >50 KayKit clips")

	# Verify all 35 key modular meshes exist.
	for part in [
		"Base_Body", "Base_Head", "Base_RobeSkirt",
		"Ear_Human", "Ear_Pointed", "Ear_Long",
		"Nose_Straight", "Nose_Broad", "Nose_Pointed",
		"Eyes_Standard", "Eyes_Fierce", "Eyes_Bright", "Eyes_Wise",
		"Mouth_Neutral", "Mouth_Smile", "Mouth_Stern", "Mouth_Fangs",
		"Hair_Short", "Hair_Tied", "Hair_Long",
		"Beard_Trimmed", "Beard_Long",
		"Armor_Leather", "Armor_Iron", "Armor_Runic",
		"Gear_WizardHat", "Gear_RangerHood", "Gear_HeroCape", "Gear_DruidCrown",
	]:
		check(modular.get_part(part) != null, "mesh part present: " + part)

	# Verify facial & class toggles update mesh visibility & shader uniforms.
	var elf_ranger := Catalog.normalize({
		"race": "elf", "class": "ranger", "hair": "long", "hair_color": "silver",
		"beard": "none", "skin": "fair", "outfit": "pine",
		"eyes": "bright", "eye_color": "green", "ears": "long", "nose": "pointed", "mouth": "smile",
	})
	preview.set_profile(elf_ranger)
	await process_frame
	check(modular.get_part("Ear_Long").visible and not modular.get_part("Ear_Human").visible, "elf long ears visible")
	check(modular.get_part("Eyes_Bright").visible and not modular.get_part("Eyes_Standard").visible, "bright eyes visible")
	check(modular.get_part("Nose_Pointed").visible, "pointed nose visible")
	check(modular.get_part("Mouth_Smile").visible, "smile mouth visible")
	check(modular.get_part("Gear_RangerHood").visible and modular.ranger_bow.visible, "ranger hood & bow visible")
	var iris_mat: ShaderMaterial = modular.get_slot_material("Mat_EyeIris")
	check(iris_mat != null and Color(iris_mat.get_shader_parameter("albedo_tint")).is_equal_approx(Catalog.EYE_COLORS["green"]), "eye iris shader tint updated to green")

	# Capture lobby screenshots (Body tab + Face tab) if --capture was passed.
	if _capture:
		_select_profile_in_ui(creator, elf_ranger)
		creator.call("_set_tab", "body")
		await create_timer(0.2).timeout
		await RenderingServer.frame_post_draw
		_save("lobby_body_tab")

		creator.call("_set_tab", "face")
		await create_timer(0.2).timeout
		await RenderingServer.frame_post_draw
		_save("lobby_face_tab")

	# Verify armor tiers fit cleanly across classes.
	preview.set_armor_tier(1)
	check(modular.get_part("Armor_Leather").visible and not modular.get_part("Armor_Iron").visible, "Leather armor tier 1 active")
	preview.set_armor_tier(2)
	check(modular.get_part("Armor_Iron").visible and not modular.get_part("Armor_Leather").visible, "Iron armor tier 2 active")
	preview.set_armor_tier(3)
	check(modular.get_part("Armor_Runic").visible and not modular.get_part("Armor_Iron").visible, "Runic armor tier 3 active")

	# Verify combat/gathering animations + tools + hit-stop.
	for kind in ["attack", "shoot", "cast", "special", "chop", "mine", "build", "dodge_dash", "hit"]:
		preview.play_action(kind, 0, 0.45)
		await create_timer(0.08).timeout
		var expected_node: String = "combo0" if kind == "attack" else kind
		check(modular.playback.get_current_node() == expected_node, "modular action: " + kind)
	preview.play_action("chop", 0, 0.45)
	await process_frame
	check(modular.axe.visible and not modular.ranger_bow.visible, "axe replaces class weapon during chop")

	var before_pos: float = modular.playback.get_current_play_position()
	preview.hit_stop(0.2)
	await create_timer(0.1).timeout
	check(is_equal_approx(before_pos, modular.playback.get_current_play_position()), "modular hit-stop holds pose")
	check(Engine.time_scale == 1.0, "modular hit-stop keeps Engine.time_scale at 1.0")

	# Verify F7 toggles between ModularHero and procedural Body.
	var key := InputEventKey.new()
	key.keycode = KEY_F7
	key.pressed = true
	preview._unhandled_key_input(key)
	await process_frame
	await process_frame
	check(not modular.visible and preview.get_node("Body").visible, "F7 switches from ModularHero to procedural Body")
	preview._unhandled_key_input(key)
	await process_frame
	await process_frame
	check(modular.visible and not preview.get_node("Body").visible, "F7 switches back to ModularHero")

	if _capture:
		await _capture_party_showcase()

	print("MODULAR HERO SMOKE ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)


func _select_profile_in_ui(creator: Control, prof: Dictionary) -> void:
	for field: String in prof:
		var picker := creator.find_child(field.capitalize() + "Picker", true, false) as OptionButton
		if picker == null:
			continue
		var keys: Array = Catalog.OPTIONS[field].keys()
		var idx := keys.find(prof[field])
		if idx >= 0:
			picker.select(idx)
			picker.item_selected.emit(idx)


func _capture_party_showcase() -> void:
	var stage := Node3D.new()
	stage.name = "ModularShowcase"
	root.add_child(stage)
	current_scene.visible = false
	for child in current_scene.get_children():
		if child is CanvasLayer:
			(child as CanvasLayer).visible = false

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#1e2730")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#9db8d4")
	e.ambient_light_energy = 0.65
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	stage.add_child(env)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-40, 145, 0)
	key_light.light_color = Color("#ffebd2")
	key_light.light_energy = 1.35
	key_light.shadow_enabled = true
	stage.add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-25, -40, 0)
	rim_light.light_color = Color("#7ec4e8")
	rim_light.light_energy = 0.75
	stage.add_child(rim_light)

	var floor_mi := MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(14, 8)
	floor_mi.mesh = floor_mesh
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("#2e3b38")
	floor_mat.roughness = 0.95
	floor_mi.material_override = floor_mat
	stage.add_child(floor_mi)

	var lineup := [
		{
			"pos": Vector3(-2.25, 0, 0), "tier": 2,
			"profile": {"race": "human", "class": "guardian", "hair": "short", "hair_color": "black", "beard": "trimmed", "skin": "tan", "outfit": "ember", "eyes": "standard", "eye_color": "blue", "ears": "human", "nose": "straight", "mouth": "neutral"},
		},
		{
			"pos": Vector3(-0.75, 0, 0), "tier": 1,
			"profile": {"race": "elf", "class": "ranger", "hair": "long", "hair_color": "gold", "beard": "none", "skin": "fair", "outfit": "pine", "eyes": "bright", "eye_color": "green", "ears": "long", "nose": "pointed", "mouth": "smile"},
		},
		{
			"pos": Vector3(0.75, 0, 0), "tier": 3,
			"profile": {"race": "dwarf", "class": "arcanist", "hair": "tied", "hair_color": "silver", "beard": "long", "skin": "brown", "outfit": "slate", "eyes": "wise", "eye_color": "violet", "ears": "human", "nose": "broad", "mouth": "stern"},
		},
		{
			"pos": Vector3(2.25, 0, 0), "tier": 1,
			"profile": {"race": "orc", "class": "druid", "hair": "short", "hair_color": "black", "beard": "none", "skin": "deep", "outfit": "pine", "eyes": "fierce", "eye_color": "crimson", "ears": "pointed", "nose": "broad", "mouth": "fangs"},
		},
	]

	for entry in lineup:
		var av := AvatarScene.instantiate()
		av.position = entry["pos"]
		av.rotation_degrees.y = 18.0
		stage.add_child(av)
		av.set_profile(entry["profile"])
		av.set_armor_tier(entry["tier"])

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 1.55, -5.2)
	cam.fov = 34.0
	stage.add_child(cam)
	cam.look_at(Vector3(0.0, 0.92, 0.0))
	cam.current = true

	await create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	_save("modular_hero_showcase")
	stage.queue_free()


func _save(shot: String) -> void:
	DirAccess.make_dir_recursive_absolute("res://docs/art")
	root.get_texture().get_image().save_png("res://docs/art/" + shot + ".png")

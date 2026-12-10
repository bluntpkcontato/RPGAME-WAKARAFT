extends SceneTree
## Verifies the Blender 5.2 Modular Hero pipeline in Godot 4.7:
##   Validate: godot --headless --path . --script res://tests/modular_hero_smoke.gd
##   Capture:  godot --path . --script res://tests/modular_hero_smoke.gd -- --capture

const Catalog = preload("res://scripts/player/character_catalog.gd")
const Assets = preload("res://scripts/player/character_assets.gd")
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

	# Verify commercial v2 UI tabs, presets, morph sliders, class decoupling, blend shapes & body masking.
	for tab_name in ["IdentityTab", "FaceTab", "HairTab", "BodyTab", "OutfitTab", "ClassTab"]:
		check(creator.find_child(tab_name, true, false) != null, "creator tab present: " + tab_name)

	var missing_ext := Assets.missing_reference_assets()
	check(missing_ext.size() > 0, "AssetRegistry detects pending external sculpts (%d)" % missing_ext.size())

	# Test Morph Sliders & Blend Shapes binding (including split pos/neg shapes).
	# Verify real external SK_Human_Male_Ref.glb + >= 17 real Blend Shapes on Base_Head + Body Masking.
	check(modular.is_using_external_base(), "SK_Human_Male_Ref.glb loaded as active external base")
	check(modular.get_available_blend_shapes().size() >= 17, "external rig exposes >= 17 real Blend Shapes")
	var real_head := modular.get_part("Base_Head") as MeshInstance3D
	var real_torso := modular.get_part("Body_Torso") as MeshInstance3D
	check(real_head != null and real_torso != null, "external rig provides real Base_Head and Body_Torso meshes")

	creator.call("_set_tab", "face")
	var jaw_slider := creator.find_child("Jaw WidthSlider", true, false) as HSlider
	var face_slider := creator.find_child("Face WidthSlider", true, false) as HSlider
	check(jaw_slider != null and face_slider != null, "sculpt morph sliders created")
	if jaw_slider != null and face_slider != null and real_head != null:
		face_slider.value = 0.64
		jaw_slider.value = -0.42
		await process_frame
		var fw_idx := real_head.find_blend_shape_by_name("face_width")
		var jw_idx := real_head.find_blend_shape_by_name("jaw_width")
		check(fw_idx >= 0 and is_equal_approx(real_head.get_blend_shape_value(fw_idx), 0.64), "real Base_Head face_width Blend Shape tracks slider")
		check(jw_idx >= 0 and is_equal_approx(real_head.get_blend_shape_value(jw_idx), -0.42), "real Base_Head jaw_width Blend Shape tracks slider")
		face_slider.value = 0.0
		jaw_slider.value = 0.0
		await process_frame

	# Test Body Masking when starter clothing covers torso.
	check(real_torso != null and not real_torso.visible and modular.get_masked_regions().has("torso"), "Body_Torso automatically masked when shirt is equipped")

	# Test class-independent clothing preview & presets save/load round-trip.
	var peasant_preset := Catalog.PRESETS["assassin"]["profile"]
	creator.set_profile(peasant_preset)
	await process_frame
	check(creator.get_profile()["starter_shirt"] == "scout_vest", "preset loads starter clothing profile")
	preview.set_class_gear_enabled(false)
	check(not modular.get_part("Gear_RangerHood").visible and not modular.ranger_bow.visible, "class gear decouples cleanly for peasant mode")
	preview.set_class_gear_enabled(true)

	var test_preset_path := OS.get_environment("TEMP").path_join("ecos-presets-test-%d.cfg" % OS.get_process_id())
	check(Catalog.save_user_preset("HeroTeste", peasant_preset, test_preset_path) == OK, "user appearance preset saves")
	var loaded_presets := Catalog.load_user_presets(test_preset_path)
	check(loaded_presets.has("HeroTeste") and loaded_presets["HeroTeste"] == Catalog.normalize(peasant_preset), "user appearance preset reloads intact")
	DirAccess.remove_absolute(test_preset_path)

	# Capture lobby screenshots (Reference Hero + Identity tab + Sculpt tab) if --capture was passed.
	if _capture:
		var hero_ref := {
			"race": "human", "body_type": "male", "class": "guardian",
			"hair": "short", "hair_color": "chestnut", "beard": "none", "eyebrows": "bold",
			"skin": "tan", "eyes": "standard", "eye_color": "brown", "ears": "human",
			"nose": "straight", "mouth": "smile", "outfit": "pine",
			"starter_shirt": "peasant_tunic", "starter_pants": "linen_trousers", "starter_boots": "leather_boots",
		}
		creator.set_profile(hero_ref)
		creator.call("_set_tab", "identity")
		var gear_picker := creator.find_child("GearPreviewPicker", true, false) as OptionButton
		if gear_picker != null:
			gear_picker.select(1)
			gear_picker.item_selected.emit(1)
		await create_timer(0.25).timeout
		await RenderingServer.frame_post_draw
		_save("lobby_hero_peasant")

		_select_profile_in_ui(creator, elf_ranger)
		creator.call("_set_tab", "identity")
		if gear_picker != null:
			gear_picker.select(0)
			gear_picker.item_selected.emit(0)
		await create_timer(0.2).timeout
		await RenderingServer.frame_post_draw
		_save("lobby_creator_v2")

		creator.call("_set_tab", "face")
		await create_timer(0.2).timeout
		await RenderingServer.frame_post_draw
		_save("lobby_sculpt_tab")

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
	for kind in ["attack", "shoot", "cast", "special", "chop", "mine", "build", "dodge_dash", "hit", "jump", "land"]:
		preview.play_action(kind, 0, 0.45)
		await create_timer(0.08).timeout
		var expected_node: String = "combo0" if kind == "attack" else kind
		check(modular.playback.get_current_node() == expected_node, "modular action: " + kind)
	await create_timer(0.47).timeout
	preview.ground_speed = 1.7
	preview.set_movement_ratio(0.36)
	await create_timer(0.19).timeout
	var walking: float = modular.tree.get("parameters/locomotion/blend_position")
	check(modular.playback.get_current_node() == &"locomotion" and walking > 0.18 and walking < 0.36, "idle blends continuously into walking")
	preview.ground_speed = 4.7
	preview.set_movement_ratio(1.0)
	await create_timer(0.31).timeout
	check(float(modular.tree.get("parameters/locomotion/blend_position")) > 0.86, "walking blends into running at full speed")
	preview.airborne = true
	preview.play_action("jump", 0, 0.17)
	await create_timer(0.34).timeout
	check(modular.playback.get_current_node() == &"air", "jump takeoff blends into an airborne pose")
	preview.airborne = false
	preview.play_action("land", 0, 0.20)
	await create_timer(0.10).timeout
	check(modular.playback.get_current_node() == &"land", "landing uses its own transition")
	await create_timer(0.26).timeout
	check(modular.playback.get_current_node() == &"locomotion", "landing returns to the running blend")
	preview.ground_speed = 0.0
	preview.set_movement_ratio(0.0)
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

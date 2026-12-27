extends SceneTree
## Checks visual-only culling and wake-up with actual Forward+ camera and rig.
const VisualSleep = preload("res://scripts/world/visual_sleep.gd")
const Tripo = preload("res://scripts/world/tripo_npc_visual.gd")
const CreatedHero = preload("res://scripts/player/created_hero_visual.gd")

class Resident extends Node3D:
	var activity := "walk"

var errors := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.position = Vector3(0, 4, 8)
	camera.look_at(Vector3.ZERO)
	camera.far = 205
	camera.make_current()
	var parent := Resident.new()
	stage.add_child(parent)
	var v := Tripo.new()
	v.model_id = "smith"
	parent.add_child(v)
	v.ground_speed = 1.3
	await frames(8)
	check(not VisualSleep.can_sleep(v), "visible actor stays awake")
	var previous := parent.global_position
	parent.position.x = 40.0
	await frames(4)
	check(not VisualSleep.can_sleep(v), "offscreen near actor remains awake for shadows")
	parent.position.x = 420.0
	await frames(8)
	check(v._sleeping, "far animation player is asleep")
	check(v._anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL, "no animation evaluation")
	var before := v._sleep_position
	parent.position.x += 2
	await create_timer(0.3).timeout
	check(parent.global_position.x > previous.x + 400.0, "logical movement independent from render")
	check(not is_equal_approx(v._sleep_position, before), "sleep phase advances")
	camera.position.x = parent.position.x
	camera.look_at(parent.position)
	await frames(6)
	check(not v._sleeping and v._anim.current_animation == "Walk", "wake with correct walk clip")
	check(v._anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE, "animation evaluation restored")
	var hero_parent := Resident.new()
	stage.add_child(hero_parent)
	hero_parent.position.x = 0.0
	var hero := CreatedHero.new()
	hero_parent.add_child(hero)
	hero.ground_speed = 1.2
	await frames(8)
	check(hero._visual_asleep and hero_parent.process_mode != Node.PROCESS_MODE_DISABLED, "modular NPC sleeps only its visual")
	var at := hero.anim.current_animation_position
	await create_timer(0.25).timeout
	check(not is_equal_approx(hero.anim.current_animation_position, at), "modular NPC keeps locomotion phase")
	camera.position.x = hero_parent.position.x
	camera.look_at(hero_parent.position)
	await frames(8)
	check(not hero._visual_asleep and hero.anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE, "modular model wakes before rendering")
	hero.disable_xray()
	var ink := 0
	var xray := 0
	for mesh: MeshInstance3D in hero.model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for i in mesh.mesh.get_surface_count():
			var mat := mesh.get_active_material(i)
			while mat != null:
				if mat == hero._xray:
					xray += 1
				if mat is ShaderMaterial and mat.shader == hero.OUTLINE:
					ink += 1
				mat = mat.next_pass
	check(xray == 0 and ink > 0, "alpha-zero xray removed, normal anime outline survives")
	print("VISUAL SLEEP ", "PASS" if errors == 0 else "FAIL")
	stage.queue_free()
	await frames(2)
	quit(errors)

func frames(n: int) -> void:
	for i in n:
		await process_frame

func check(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok:
		errors += 1

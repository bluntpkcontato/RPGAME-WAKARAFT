extends SceneTree
## Garras do Druida: em nenhuma animação de luta a lâmina atravessa perna, tronco ou cabeça.
##   godot --headless --path . --fixed-fps 60 --script res://tests/claws_clearance_smoke.gd
const Hero = preload("res://scripts/player/created_hero_visual.gd")
const LIMIT := 0.015      # folga da medida (as pernas não são cápsulas perfeitas)
const BODY := [["upperleg.l", "lowerleg.l", 0.075], ["upperleg.r", "lowerleg.r", 0.075], ["lowerleg.l", "foot.l", 0.05],
		["lowerleg.r", "foot.r", 0.05], ["hips", "chest", 0.12], ["chest", "head", 0.09]]


func _initialize() -> void:
	create_timer(80).timeout.connect(func() -> void: print("CLAWS CLEARANCE FAIL tempo"); quit(2))
	var hero := Hero.new()
	hero.in_world = false
	root.add_child(hero)
	await _frames(3)
	hero.apply_profile({"class": "druid"})
	hero.set_class_gear_enabled(true)
	hero.set_weapon_skin("dragon_claws")
	await _frames(5)
	var skeleton: Skeleton3D = hero.model.find_children("*", "Skeleton3D", true, false)[0]
	hero.set_process(false)
	var failures := 0
	var clips := 0
	if not hero._gear_items.has("claw") or not hero._gear_items.has("claw2"):
		print("FAIL  uma garra em cada mão")
		failures += 1
	for clip: String in hero.anim.get_animation_list():
		if failures > 0 and clips == 0:
			break
		if clip in ["Death", "Attack2"] or clip.begins_with("Pose_"):      # Attack2: o Druida só usa com o machado na mão
			continue
		clips += 1
		var worst := 0.0
		var where := ""
		for frame in 10:
			hero.anim.play(clip)
			hero.anim.seek(hero.anim.get_animation(clip).length * frame / 10.0, true)
			hero.anim.pause()
			await _frames(2)
			for key: String in ["claw", "claw2"]:
				var at: Transform3D = (hero._gear_items[key] as Node3D).global_transform
				for part: Array in BODY:
					var a := (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(part[0]))).origin
					var b := (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(part[1]))).origin
					for x: float in [0.10, 0.18, 0.26, 0.34]:
						for y: float in [-0.05, 0.0, 0.055]:
							var blade := at * Vector3(x, y, 0.07 - maxf(x - 0.2, 0.0) * 0.6)
							var into := float(part[2]) - blade.distance_to(Geometry3D.get_closest_point_to_segment(blade, a, b))
							if into > worst:
								worst = into
								where = "%s em %s, quadro %d" % [key, part[0], frame]
		if worst > LIMIT:
			failures += 1
			print("FAIL  %s: %.3f m (%s)" % [clip, worst, where])
	print("%d animações medidas" % clips)
	print("CLAWS CLEARANCE ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)


func _frames(count: int) -> void:
	for i in count:
		await process_frame

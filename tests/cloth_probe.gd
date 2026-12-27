extends SceneTree
## Mede o pano solto: o joelho fura a saia? a mola estoura?
##   godot --headless --path . --script res://tests/cloth_probe.gd -- merchant Run
const Hero = preload("res://scripts/player/created_hero_visual.gd")
const Uniform = preload("res://scripts/player/npc_uniform.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var who: Node3D = Hero.new()
	root.add_child(who)
	who.set_class_gear_enabled(false)
	Uniform.dress(who, args[0], Color.TEAL)
	who.set_process(false)
	var sk: Skeleton3D = who.model.find_children("*", "Skeleton3D", true, false)[0]
	var sim := sk.get_node_or_null("PanoSolto")
	print("mola: ", sim != null)
	who.anim.play(args[1])
	var pose := {}
	sk.skeleton_updated.connect(func() -> void:
		for b: String in ["pano_saia0_1", "pano_saia0_2", "pano_saia1_2", "pano_saia4_2", "lowerleg.l", "lowerleg.r"]:
			if sk.find_bone(b) < 0:   # tabardo só tem o pano da frente
				continue
			pose[b] = sk.get_bone_global_pose(sk.find_bone(b)).origin)
	for f in 40:
		await process_frame
		if f % 5 == 0:
			var line := "%.2f " % who.anim.current_animation_position
			for b: String in pose:
				line += "%s %s  " % [b.trim_prefix("pano_"), (pose[b] as Vector3).snappedf(0.01)]
			print(line)
	print("PASS sonda")
	quit(0)

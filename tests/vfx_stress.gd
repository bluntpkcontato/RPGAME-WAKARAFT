extends SceneTree
## Four players' worth of effects at once: compares frame time without and with
## the effects, and checks the cap on live effects.
##   godot --path . --disable-vsync --script res://tests/vfx_stress.gd

const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const BURST := ["impact", "impact_big", "stone", "wood", "spell_hit", "dodge", "step_dust", "collect"]


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	for i in 120:
		await process_frame
	var ok := true
	for drawn: bool in [false, true, false, true]:
		var most := 0
		var worst := 0.0
		var total := 0.0
		for i in 240:
			# Every player hits, runs and gathers a few times a second.
			if drawn and i % 12 == 0:
				for player in 4:
					var at := Vector3(player * 1.5 - 2.0, 0.8, -3.0)
					PixelFx.emit(current_scene, at, BURST[(i / 12 + player) % BURST.size()], Vector3.RIGHT)
			var start := Time.get_ticks_usec()
			await process_frame
			var spent := (Time.get_ticks_usec() - start) / 1000.0
			total += spent
			worst = maxf(worst, spent)
			most = maxi(most, get_nodes_in_group("pixel_fx").size())
		print("%s: %.2f ms/frame average, worst %.1f ms, %d effects alive at most" % [
				"effects" if drawn else "nothing", total / 240.0, worst, most])
		ok = ok and most <= PixelFx.MAX_ALIVE
		for i in 200:
			await process_frame
	print("VFX STRESS ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)

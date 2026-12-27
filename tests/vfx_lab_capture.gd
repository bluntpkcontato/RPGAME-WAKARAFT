extends SceneTree
## Runs the VFX lab in a window and saves a contact sheet (8 moments) for every
## creature attack and every hero action, with the old and the new look.
##   godot --path . --script res://tests/vfx_lab_capture.gd -- <out> [novo|antigo|ambos] [subject]
## Also checks that every effect frees itself and reports the frame time.

const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const VfxPool = preload("res://scripts/combat/vfx_pool.gd")
const Ribbon = preload("res://scripts/combat/vfx_ribbon.gd")

var _out := ""
var _lab: Node
var _failures := 0
var _worst_frame := 0.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "user://vfx_lab"
	var modes := ["antigo", "novo"]
	if args.size() > 1 and args[1] != "ambos":
		modes = [args[1]]
	var only := args[2] if args.size() > 2 else ""
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/tools/vfx_lab.tscn")
	await scene_changed
	_lab = current_scene
	_lab.set("auto_demo", false)
	for i in 20:
		await process_frame
	for mode: String in modes:
		_lab.call("set_new_look", mode == "novo")
		var subjects: Array = _lab.get("_subjects")
		for index in subjects.size():
			var node: Node = subjects[index]
			var label := str(node.name).replace("Lab_", "").replace("Hero_", "heroi_")
			if not only.is_empty() and label != only:
				continue
			_lab.call("focus", index)
			await create_timer(0.7).timeout
			if node.is_in_group("enemies"):
				var attacks: Array = (node.get("data") as Dictionary)["attacks"]
				for attack in attacks.size():
					_lab.set("_attack_turn", attack)
					_lab.call("creatures_attack")
					# Eight moments spread over the windup and the blow.
					var span := float(attacks[attack]["windup"]) + 0.75
					await _sheet("%s/%s_ataque%d.png" % [mode, label, attack + 1], 0.0, maxi(4, int(span * 60.0 / 8.0)))
					await create_timer(1.4).timeout
			else:
				for step in 3:
					_lab.set("_combo", step)
					_lab.call("heroes_attack")
					await _sheet("%s/%s_golpe%d.png" % [mode, label, step + 1], 0.0, 5)
				_lab.call("heroes_dodge")
				await _sheet("%s/%s_esquiva.png" % [mode, label], 0.0, 5)
		_lab.call("focus", -1)
		_lab.set("walking", true)
		await create_timer(1.0).timeout
		await _sheet("%s/geral_caminhada.png" % mode, 0.0, 10, false)
		_lab.set("walking", false)
		_lab.call("impact_gallery")
		await _sheet("%s/geral_impactos.png" % mode, 0.0, 4, false)
		_lab.call("ability_gallery")
		await _sheet("%s/geral_habilidades.png" % mode, 0.0, 6, false)
		await create_timer(2.5).timeout
	# Stress: every creature and hero acting at once, twice over.
	_lab.call("set_new_look", true)
	_lab.call("focus", -1)
	var start := Time.get_ticks_usec()
	var frames := 0
	for wave in 6:
		_lab.call("creatures_attack")
		_lab.call("heroes_attack")
		_lab.call("impact_gallery")
		for i in 40:
			await process_frame
			frames += 1
	var avg_ms := float(Time.get_ticks_usec() - start) / 1000.0 / frames
	print("STRESS frames %d avg %.2f ms  pool peak ~%d" % [frames, avg_ms, VfxPool.live_count()])
	await create_timer(4.0).timeout
	_check(Ribbon.alive == 0, "every ribbon freed (%d left)" % Ribbon.alive)
	_check(VfxPool.live_count() == 0, "every pooled particle expired (%d left)" % VfxPool.live_count())
	_check(get_nodes_in_group("organic_shock").is_empty(), "every shockwave freed")
	_check(get_nodes_in_group("pixel_fx").is_empty(), "every pixel effect freed")
	print("VFX LAB ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ") + message)
	_failures += 0 if ok else 1


## Grabs 8 moments `every` frames apart around the focus and tiles them 4x2.
func _sheet(path: String, _delay: float, every := 7, crop := true) -> void:
	var shots: Array[Image] = []
	# `every` is in 60 Hz frames; wait in real time whatever the frame rate.
	for i in 8:
		if i > 0:
			await create_timer(every / 60.0).timeout
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var size := image.get_size()
		var rect := Rect2i(size.x / 2 - 330, size.y / 2 - 250, 660, 460) if crop else Rect2i(Vector2i.ZERO, size)
		var part := image.get_region(rect)
		part.resize(330 if crop else 426, 230 if crop else 240)
		shots.append(part)
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var sheet := Image.create(w * 4, h * 2, false, shots[0].get_format())
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(Vector2i.ZERO, Vector2i(w, h)), Vector2i((i % 4) * w, (i / 4) * h))
	var full := _out.path_join(path)
	DirAccess.make_dir_recursive_absolute(full.get_base_dir())
	sheet.save_png(full)

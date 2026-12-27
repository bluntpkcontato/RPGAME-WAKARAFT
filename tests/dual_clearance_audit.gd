extends SceneTree
## Duas espadas: menor distância entre as lâminas (guarda até a ponta) em cada movimento.
##   godot --headless --path . --script res://tests/dual_clearance_audit.gd
const Hero := preload("res://scripts/player/created_hero_visual.gd")
const A := preload("res://scripts/player/hero_appearance.gd")
const STEP := 1.0 / 60.0
const NEED := 0.10      # abaixo disso as lâminas se tocam
const PAIRS := [["frost_blade", "ember_blade"], ["ember_blade", "frost_blade"]]

func _blade(node: Node3D) -> Array:
	var box := AABB()
	var first := true
	for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var b := (node.global_transform.affine_inverse() * m.global_transform) * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var mid := box.get_center()       # lâmina ao longo de Y; a ponta é o lado mais longe do cabo
	var low := Vector3(mid.x, box.position.y, mid.z)
	var high := Vector3(mid.x, box.end.y, mid.z)
	return [low.lerp(high, 0.65), low] if absf(low.y) > absf(high.y) else [low.lerp(high, 0.35), high]

func _initialize() -> void:
	await process_frame
	var bad := 0
	for pair: Array in PAIRS:
		for row: Array in [["parado", 0.0, ""], ["andando", 1.6, ""], ["correndo", 5.2, ""], ["no ar", 5.2, "ar"], ["golpe 1", 0.0, "0"], ["golpe 2", 0.0, "1"], ["golpe 3", 0.0, "2"], ["golpe correndo", 5.2, "0"]]:
			var h: Node3D = Hero.new()
			root.add_child(h)
			h.call("apply_profile", {"class": "guardian", "appearance": A.defaults()})
			h.call("set_weapon_skin", pair[0])
			h.call("set_shield_skin", pair[1])
			h.set("ground_speed", row[1])
			h.set_process(false)
			var ap: AnimationPlayer = h.get("anim")
			var sk: Skeleton3D = h.get("_legs").get_skeleton()
			sk.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
			ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			var gear: Dictionary = h.get("_gear_items")
			var other: String = gear.keys().filter(func(k: String) -> bool: return k != "sword")[0]
			var one := _blade(gear["sword"])
			var two := _blade(gear[other])
			var least := 9.0
			var gaps := []
			for i in 170:
				if i == 60 and row[2] == "ar":
					h.set("airborne", true)
				elif i == 60 and row[2] != "":
					h.call("action", "attack", int(row[2]), 0.45)
				if i > 60 and row[2] == "ar":
					h.position.y += (6.95 - 17.0 * minf((i - 60) * STEP, 0.8)) * STEP
				h.call("_update_visual", STEP)
				ap.advance(STEP)
				var up: AnimationPlayer = h.get("_upper")     # tronco do golpe correndo
				if up != null:
					up.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
					up.advance(STEP)
				sk.advance(STEP)
				if i % 2 == 0:
					await process_frame
				var last := 87 if row[2] not in ["", "ar"] else 104 if row[2] == "ar" else 170
				if i > 60 and i < last:
					var a: Transform3D = gear["sword"].global_transform
					var b: Transform3D = gear[other].global_transform
					var p := Geometry3D.get_closest_points_between_segments(a * one[0], a * one[1], b * two[0], b * two[1])
					gaps.append(p[0].distance_to(p[1]))
			least = gaps.min()
			var ok := least >= NEED
			bad += 0 if ok else 1
			print("%s | %s: menor distância %.2f m%s" % [pair[0], row[0], least, "" if ok else "  <-- encosta"])
			if not ok:
				print("   quadro a quadro (cm): ", " ".join(gaps.map(func(g: float) -> String: return str(roundi(g * 100)))), "  ", ap.current_animation)
			h.free()
	print("PASS" if bad == 0 else "FAIL %d" % bad)
	quit(1 if bad else 0)

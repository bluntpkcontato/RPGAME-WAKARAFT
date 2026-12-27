extends SceneTree
## Pisada do herói: altura da sola e escorregão do pé de apoio, por classe e velocidade.
##   godot --headless --path . --script res://tests/foot_contact_audit.gd
const Hero := preload("res://scripts/player/created_hero_visual.gd")
const A := preload("res://scripts/player/hero_appearance.gd")
const STEP := 1.0 / 60.0
var _pts := []


func _sole(sk: Skeleton3D, s: String) -> Array:
	var f := sk.get_bone_global_pose(sk.find_bone("foot." + s))
	var t := sk.get_bone_global_pose(sk.find_bone("toes." + s))
	var q := f.basis * sk.get_bone_global_rest(sk.find_bone("foot." + s)).basis.inverse()
	var qt := t.basis * sk.get_bone_global_rest(sk.find_bone("toes." + s)).basis.inverse()
	return [f.origin + q * Vector3(0, -0.1, -0.06), f.origin + q * Vector3(0, -0.1, 0.2), t.origin + qt * Vector3(0, -0.032, 0.09)]


func _initialize() -> void:
	await process_frame
	var bad := 0
	for row: Array in [["guardian", 5.2], ["guardian", 1.6], ["arcanist", 5.4], ["arcanist", 1.6], ["ranger", 5.8], ["ranger", 1.6], ["guardian", 0.0], ["ranger", 0.0]]:
		var h: Node3D = Hero.new()
		root.add_child(h)
		h.call("apply_profile", {"class": row[0], "appearance": A.defaults()})
		h.set("ground_speed", row[1])
		h.set_process(false)
		var ap: AnimationPlayer = h.get("anim")
		var sk: Skeleton3D = h.get("_legs").get_skeleton()
		sk.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
		ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		var grab := func() -> void: _pts = [_sole(sk, "l"), _sole(sk, "r")]
		(h.get("_legs") as SkeletonModifier3D).modification_processed.connect(grab)
		var lows := []; var slips := []; var backs := []; var last := []; var under := 0.0
		for i in 240:
			h.call("_update_visual", STEP)
			ap.advance(STEP)
			sk.advance(STEP)
			await process_frame
			if i > 90 and not last.is_empty():
				# pé de apoio: o que encosta e anda para trás; o que passa rente indo para a frente não conta
				var best := 9.0; var back := -99.0
				for f in 2:
					for p in 3:
						best = minf(best, _pts[f][p].y)
						if _pts[f][p].y < 0.015 and last[f][p].y < 0.015:
							back = maxf(back, -(_pts[f][p].z - last[f][p].z) / STEP)
				lows.append(best); under = minf(under, best)
				if back > -99.0:
					backs.append(back); slips.append(absf(back - float(row[1])))
			last = _pts.duplicate(true)
		lows.sort(); slips.sort(); backs.sort()
		var med: float = slips[slips.size() / 2] if not slips.is_empty() else 99.0
		print("%s %.1f m/s %s x%.2f | sola: funda %.3f, mediana %.3f, alta %.3f | em contato %d%% | pé de apoio %.2f m/s, escorrega %.2f" % [row[0], row[1],
				ap.current_animation, ap.speed_scale, under, lows[lows.size() / 2], lows[int(lows.size() * 0.9)], 100 * slips.size() / lows.size(), backs[backs.size() / 2] if not backs.is_empty() else 0.0, med])
		if under < -0.015 or med > maxf(0.6, float(row[1]) * 0.15):
			bad += 1
		h.free()
	print("PASS" if bad == 0 else "FAIL %d" % bad)
	quit(1 if bad else 0)

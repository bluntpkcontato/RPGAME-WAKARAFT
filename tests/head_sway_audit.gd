extends SceneTree
## Balanço da cabeça em cada passo: para os lados tem de ser quase nada; para cima e para baixo, leve.
##   godot --headless --path . --script res://tests/head_sway_audit.gd
const Hero := preload("res://scripts/player/created_hero_visual.gd")
const A := preload("res://scripts/player/hero_appearance.gd")
const STEP := 1.0 / 60.0
const SIDE_MAX := 2.5        # cm, de um lado ao outro
const TURN_MAX := 4.0        # graus, de um lado ao outro
const NOD := [1.0, 7.0]      # cm de sobe e desce

func _initialize() -> void:
	await process_frame
	var bad := 0
	for row: Array in [["guardian", 5.2, ""], ["guardian", 1.6, ""], ["arcanist", 5.4, ""], ["arcanist", 1.6, ""], ["ranger", 5.8, ""], ["ranger", 1.6, ""],
			["druid", 5.2, ""], ["guardian", 5.2, "dual"], ["ranger", 5.8, "gun"], ["guardian", 0.0, ""]]:
		var h: Node3D = Hero.new()
		root.add_child(h)
		h.call("apply_profile", {"class": row[0], "appearance": A.defaults()})
		if row[2] == "dual":
			h.call("set_weapon_skin", "frost_blade")
			h.call("set_shield_skin", "ember_blade")
		elif row[2] == "gun":
			h.call("set_weapon_skin", "gilded_pistol")
		h.set("ground_speed", row[1])
		h.set_process(false)
		var ap: AnimationPlayer = h.get("anim")
		var sk: Skeleton3D = h.get("_legs").get_skeleton()
		sk.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
		ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		var head := sk.find_bone("head")
		var rest := sk.get_bone_global_rest(head).basis.inverse()
		var got := []
		(h.get("_head_lift") as SkeletonModifier3D).modification_processed.connect(func() -> void:
			var at := sk.get_bone_global_pose(head)
			var b := (at.basis * rest).orthonormalized()
			var crown := at.origin + b * Vector3(0, 0.15, 0)
			got = [crown.x * 100.0, crown.y * 100.0, rad_to_deg(atan2(b.z.x, b.z.z)), rad_to_deg(atan2(-b.y.x, b.y.y)), rad_to_deg(asin(clampf(-b.z.y, -1, 1)))]
			sk.set_meta("got", got))
		var low := [1e9, 1e9, 1e9, 1e9, 1e9]
		var high := [-1e9, -1e9, -1e9, -1e9, -1e9]
		for i in 220:
			h.call("_update_visual", STEP)
			ap.advance(STEP)
			sk.advance(STEP)
			if i > 80 and sk.has_meta("got"):
				var g: Array = sk.get_meta("got")
				for j in 5:
					low[j] = minf(low[j], g[j]); high[j] = maxf(high[j], g[j])
			if i % 4 == 0:
				await process_frame
		var d := range(5).map(func(j: int) -> float: return high[j] - low[j])
		var ok: bool = d[0] <= SIDE_MAX and d[2] <= TURN_MAX and d[3] <= TURN_MAX and (row[1] == 0.0 or (d[1] >= NOD[0] and d[1] <= NOD[1]))
		if row[1] > 0.0 and not ok:
			bad += 1
		print("%s%s %.1f %s | lado %.1f cm (centro %.1f) | sobe-desce %.1f cm | vira %.1f° (centro %.1f) | tomba %.1f° | acena %.1f°%s" % [row[0], " " + row[2], row[1], ap.current_animation,
			d[0], (low[0] + high[0]) * 0.5, d[1], d[2], (low[2] + high[2]) * 0.5, d[3], d[4], "" if ok else "  <--"])
		h.free()
	print("PASS" if bad == 0 else "FAIL %d" % bad)
	quit(1 if bad else 0)

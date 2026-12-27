extends SceneTree
## Every enemy attack uses its diegetic warning (no painted marker) in the real
## game, the warning covers what enemy._in_shape / the lunge test hit, and the
## hitbox matches it: a hero inside is hit, one clearly outside is not.
## Saves the warning at 80 % of each windup and the moment after each blow.
## Needs a window:
##   godot --path . --script res://tests/enemy_cues_smoke.gd -- <folder> [kind]

const SlamCue = preload("res://scripts/combat/slam_cue.gd")
const PathCue = preload("res://scripts/combat/path_cue.gd")
const KINDS := ["troll", "waystone_sentinel", "wolf", "goblin", "spider", "slime", "skeleton_mage", "mecawolf", "zoifly", "scorpion_fox",
	"glass_basilisk", "bone_vulture", "mirage_djinn"]

var _failures := 0
var _out := ""
var _only := ""
var _warn: Array[Image] = []
var _blow: Array[Image] = []
var _labels: Array[String] = []
var _director: Node


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("enemy_cues")
	_only = args[1] if args.size() > 1 else ""
	DirAccess.make_dir_recursive_absolute(_out)
	await _run()
	print("ENEMY CUES ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures, " -> ", _out)
	quit(0 if _failures == 0 else 1)


func _check(ok: bool, msg: String) -> void:
	print(("PASS " if ok else "FAIL ") + msg)
	if not ok:
		_failures += 1


func _run() -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	for i in 6:
		await process_frame
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud.character_creator.set_profile({"class": "arcanist", "race": "human"})
	hud.name_input.text = "Haldor"
	hud.port_input.text = str(57000 + OS.get_process_id() % 900)
	hud.start_host()
	var players := current_scene.get_node("Players")
	var deadline := Time.get_ticks_msec() + 10000
	while players.get_child_count() == 0 and Time.get_ticks_msec() < deadline:
		await create_timer(0.05).timeout
	var player: CharacterBody3D = players.get_child(0)
	player.set("max_health", 100000.0)
	var director: Node = current_scene.get_node("GameDirector")
	_director = director
	await create_timer(1.0).timeout
	var cam := root.get_viewport().get_camera_3d()
	var right := cam.global_basis.x
	right.y = 0.0
	right = right.normalized()
	var home: Vector3 = player.global_position

	for kind: String in KINDS:
		if OS.has_environment("CUE_KINDS") and kind not in OS.get_environment("CUE_KINDS").split(","):
			continue
		if _only != "" and kind != _only:
			continue
		director.set("phase_time", float(director.get("phase_length")) * 0.6)   # o amanhecer apagaria o bicho no meio do teste
		_place(player, home)
		await create_timer(0.3).timeout
		var at: Vector3 = WorldTerrain.snap(home - right * 4.0)
		var mob: CharacterBody3D = director.call("_spawn_creature", kind, at)
		if mob == null:
			_check(false, "%s spawns" % kind)
			continue
		mob.set_physics_process(false)
		mob.set("max_health", 1e6)
		mob.set("health", 1e6)
		mob.tree_exiting.connect(func() -> void: print("  %s saiu: vida %.0f, fase %s" % [kind, float(mob.get("health")), director.get("phase")]))
		await create_timer(2.6).timeout
		var data: Dictionary = mob.get("data")
		var attacks: Array = (data["attacks"] as Array).duplicate()
		if data.has("rupture"):
			attacks.append(data["rupture"])
		for i in attacks.size():
			# Só a primeira batida: a segunda etapa e o golpe emendado têm avisos próprios
			# e são conferidos em earth_mobs_smoke / frost_mobs_smoke.
			var first: Dictionary = (attacks[i] as Dictionary).duplicate()
			first.erase("echo")
			first.erase("follow")
			first.erase("pool")
			if first.get("harmless", false):      # não fere por si: earth_mobs_smoke -- poderes confere
				continue
			await _attack_case(kind, i, mob, player, at, first, right, right.cross(Vector3.UP))
		mob.queue_free()
		await create_timer(0.4).timeout
	_sheet(_warn, "avisos_80.png")
	_sheet(_blow, "golpes.png")
	print("  sheet order: ", ", ".join(_labels))


func _attack_case(kind: String, index: int, mob: CharacterBody3D, player: CharacterBody3D, home: Vector3, atk: Dictionary, fwd: Vector3, side: Vector3) -> void:
	var shape := str(atk["shape"])
	var cue_name := str(atk.get("cue", ""))
	var label := "%s #%d %s/%s" % [kind, index, shape, cue_name]
	_labels.append(label)
	_check(cue_name != "", "%s has a diegetic cue" % label)
	var inside: Vector3
	var outside: Vector3
	var mid: Vector3
	var shown := atk
	match shape:
		"circle":
			var c := home + fwd * float(atk.get("offset", 0.0))
			inside = c + side * 0.3
			outside = c + fwd * (float(atk["radius"]) + 0.9)
			mid = c
		"cone":
			inside = home + fwd * float(atk["range"]) * 0.6
			outside = home + fwd * (float(atk["range"]) + 0.9)
			mid = home + fwd * float(atk["range"]) * 0.5
		_:
			var length := float(atk["length"])
			if atk.get("lunge", false):
				# Charges end at scenery: the warning and the hero follow the real run.
				mob.global_position = home
				mob.set("_attack_yaw", atan2(-fwd.x, -fwd.z))
				length = float(mob.call("lunge_reach", length))
				shown = atk.duplicate()
				shown["length"] = length
				print("  %s: charge reaches %.2f of %.2f m" % [label, length, float(atk["length"])])
			inside = home + fwd * length * 0.6
			outside = home + fwd * length * 0.5 + side * (float(atk["width"]) * 0.5 + 0.9)
			mid = home + fwd * length * 0.5

	# Inside: the whole sequence, captured.
	_place(player, inside)
	_reset(player)
	var before := float(player.get("health"))
	var t0 := await _attack(mob, home, atk, fwd)
	var cue := _find_cue()
	if OS.get_environment("CUE_DEBUG") == "1":
		var others := []
		for e: Node in current_scene.get_tree().get_nodes_in_group("enemies"):
			if e != mob and (e as Node3D).global_position.distance_to(player.global_position) < 15.0:
				others.append("%s@%.1f" % [e.get("kind"), (e as Node3D).global_position.distance_to(player.global_position)])
		print("  [%s] others near: %s  hero %s  mob %s" % [label, others, player.global_position, mob.global_position])
		if atk.get("lunge", false):
			for k in 70:
				await physics_frame
				print("    t%d state %s mob %s hp %.0f" % [k, mob.get("state"), mob.global_position, float(player.get("health"))])
	_check(cue != null, "%s: diegetic warning spawned" % label)
	_check(_find_markers().is_empty(), "%s: no painted marker" % label)
	if cue != null:
		_check_geometry(label, cue, shape, shown, home, fwd)
	var windup := float(atk["windup"])
	await _until(t0, windup * 0.8)
	_warn.append(await _grab(mid))
	while str(mob.get("state")) == "windup":
		await process_frame
	await create_timer(0.08).timeout
	_blow.append(await _grab(mid))
	await create_timer(0.35).timeout
	_check(float(player.get("health")) < before, "%s: hero inside is hit" % label)
	await _settle(mob)
	await create_timer(0.3).timeout

	# Clearly outside the shown area: not hit.
	_place(player, outside)
	_reset(player)
	before = float(player.get("health"))
	await _attack(mob, home, atk, fwd)
	await create_timer(windup + 0.5).timeout
	_check(float(player.get("health")) >= before, "%s: hero 0.9 m outside is not hit" % label)
	await _settle(mob)
	await create_timer(0.3).timeout


func _check_geometry(label: String, cue: Node3D, shape: String, atk: Dictionary, home: Vector3, fwd: Vector3) -> void:
	var plane: PlaneMesh = (cue.get_child(0) as MeshInstance3D).mesh
	var gy := WorldTerrain.height_at(cue.global_position.x, cue.global_position.z)
	_check(cue.global_position.y - gy > 0.1, "%s: drawn above the dirt trail" % label)
	var want: Vector3
	var ok_size := true
	match shape:
		"circle":
			want = home + fwd * float(atk.get("offset", 0.0))
			ok_size = absf(plane.size.x / 2.8 - float(atk["radius"])) < 0.01
		"cone":
			want = home
			ok_size = absf(plane.size.x / 2.1 - float(atk["range"])) < 0.01
		_:
			want = home + fwd * (float(atk["length"]) - 0.5) * 0.5
			ok_size = absf(plane.size.y - (float(atk["length"]) + 1.1)) < 0.01 and plane.size.x > float(atk["width"])
	var off := cue.global_position - want
	off.y = 0.0
	if off.length() >= 0.05:
		print("  cue at %s, expected %s (origin %s, script %s)" % [cue.global_position, want, home, cue.get_script().resource_path.get_file()])
	_check(off.length() < 0.05 and ok_size, "%s: warning placed on the hit area (%.2f m off, size %s)" % [label, off.length(), plane.size])


## Lets the blow and its recovery play out, then stops the AI before it
## picks an attack of its own.
func _settle(mob: CharacterBody3D) -> void:
	var guard := 0
	while str(mob.get("state")) in ["windup", "lunge", "strike", "recover"] and guard < 600:
		await physics_frame
		guard += 1
	mob.set_physics_process(false)


func _reset(player: CharacterBody3D) -> void:
	player.set("health", float(player.get("max_health")))
	player.set("_invulnerable", 0.0)
	# Venom of the previous case would still tick: clear it.
	var buffs: Dictionary = _director.get("buffs")
	if buffs.has(1):
		var active: Dictionary = (buffs[1] as Dictionary).duplicate()
		active.erase("poison")
		buffs[1] = active


func _place(player: CharacterBody3D, at: Vector3) -> void:
	player.global_position = WorldTerrain.snap(at)
	player.velocity = Vector3.ZERO


func _attack(mob: CharacterBody3D, home: Vector3, atk: Dictionary, fwd: Vector3) -> int:
	mob.set_physics_process(false)
	mob.global_position = home
	mob.velocity = Vector3.ZERO
	mob.set("_attack_cd", 0.0)
	mob.call("_begin_attack", atk, fwd)
	mob.set_physics_process(true)
	await process_frame
	return Time.get_ticks_msec()


func _until(t0: int, seconds: float) -> void:
	while Time.get_ticks_msec() - t0 < int(seconds * 1000.0):
		await process_frame


func _find_cue() -> Node3D:
	for n: Node in current_scene.find_children("*", "Node3D", true, false):
		if (n.get_script() == SlamCue or n.get_script() == PathCue) and n.global_position.length() < 2000.0 and not n.is_queued_for_deletion():
			if n.get("_elapsed") != null and float(n.get("_elapsed")) < 0.5:
				return n
	return null


func _find_markers() -> Array:
	var found := []
	var telegraph := load("res://scripts/combat/telegraph.gd")
	for n: Node in current_scene.find_children("*", "Node3D", true, false):
		if n.get_script() == telegraph:
			found.append(n)
	return found


func _grab(at: Vector3) -> Image:
	if DisplayServer.get_name() == "headless":     # sem janela: só avisos e acertos, sem fotos
		return Image.create(8, 8, false, Image.FORMAT_RGB8)
	await RenderingServer.frame_post_draw
	var cam := root.get_viewport().get_camera_3d()
	var img := root.get_viewport().get_texture().get_image()
	var p := cam.unproject_position(at + Vector3(0, 0.6, 0))
	var rect := Rect2i(int(p.x) - 330, int(p.y) - 220, 660, 440).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var crop := img.get_region(rect)
	crop.resize(330, 220)
	return crop


func _sheet(shots: Array[Image], file: String) -> void:
	if shots.is_empty():
		return
	var w := 330
	var h := 220
	var cols := 6
	var rows := int(ceil(shots.size() / float(cols)))
	var sheet := Image.create(w * cols, h * rows, false, shots[0].get_format())
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	sheet.save_png(_out.path_join(file))

extends SceneTree
## Pilot of the diegetic attack language: the Rift Troll's overhead slam in the
## real game. Checks that
##   - the painted marker is replaced by the slam cue (shadow + tremor), placed
##     exactly on the hit area (centre and radius of enemy._in_shape),
##   - the hitbox matches what is shown: a hero inside / touching the shadow is
##     hit, one clearly outside is not,
##   - windup -> strike -> recovery keep their data timings,
##   - the recovery is the punish window (extra damage taken),
## and saves the phases as a contact sheet.
## Needs a window:
##   godot --path . --script res://tests/troll_slam_pilot.gd -- <folder>

const SlamCue = preload("res://scripts/combat/slam_cue.gd")
const GameData = preload("res://scripts/game/game_data.gd")

var _failures := 0
var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("troll_slam")
	DirAccess.make_dir_recursive_absolute(_out)
	await _run()
	print("TROLL SLAM ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures, " -> ", _out)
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
	hud.character_creator.set_profile({"class": "guardian", "race": "human"})
	hud.name_input.text = "Haldor"
	hud.port_input.text = "57641"
	hud.start_host()
	var players := current_scene.get_node("Players")
	var deadline := Time.get_ticks_msec() + 10000
	while players.get_child_count() == 0 and Time.get_ticks_msec() < deadline:
		await create_timer(0.05).timeout
	var player: CharacterBody3D = players.get_child(0)
	var director: Node = current_scene.get_node("GameDirector")
	await create_timer(1.0).timeout
	var cam := root.get_viewport().get_camera_3d()
	var right := cam.global_basis.x
	right.y = 0.0
	right = right.normalized()

	var troll_at: Vector3 = WorldTerrain.snap(player.global_position + right * 5.5)
	var mob: CharacterBody3D = director.call("_spawn_creature", "troll", troll_at)
	mob.set_physics_process(false)  # no AI attack of its own while it rises
	await create_timer(3.0).timeout  # spawn rise; any earlier cue is gone
	var slam: Dictionary = (mob.get("data") as Dictionary)["attacks"][0]
	_check(str(slam.get("cue", "")) == "slam", "troll slam uses the diegetic cue")
	var fwd := -right  # troll faces the hero
	var center: Vector3 = troll_at + fwd * float(slam["offset"])
	var radius := float(slam["radius"])

	# --- 1: full sequence with the hero well inside, captured phase by phase.
	var shots: Array[Image] = []
	_place(player, center + fwd * 0.6)
	var health0 := float(player.get("health"))
	var t0 := await _attack(mob, troll_at, slam, fwd)
	var cue := _find_cue()
	_check(cue != null, "slam cue spawned instead of the painted marker")
	_check(_find_markers().is_empty(), "no painted telegraph for the slam")
	if cue != null:
		var flat := cue.global_position - center
		flat.y = 0.0
		_check(flat.length() < 0.05, "cue centred on the hit area (%.2f m off)" % flat.length())
		var plane: PlaneMesh = (cue.get_child(0) as MeshInstance3D).mesh
		_check(absf(plane.size.x / 2.8 - radius) < 0.01, "cue covers the hit radius (%.2f m)" % (plane.size.x / 2.8))
		var lift := cue.global_position.y - WorldTerrain.height_at(center.x, center.z)
		_check(lift > 0.1, "cue drawn above the dirt trail mesh (+%.2f m)" % lift)
	var windup := float(slam["windup"])
	var marks := [0.15, 0.45, 0.8, 0.97]
	for m: float in marks:
		await _until(t0, windup * m)
		shots.append(await _grab(mob))
		if m == 0.8:
			root.get_viewport().get_texture().get_image().save_png(_out.path_join("full_preparo_80.png"))
	while str(mob.get("state")) == "windup":
		await process_frame
	await create_timer(0.05).timeout
	shots.append(await _grab(mob))
	_check(float(player.get("health")) < health0, "hero inside the shadow is hit (%.0f -> %.0f)" % [health0, float(player.get("health"))])
	# Punish window: extra damage while it is stuck low.
	var hp := float(mob.get("health"))
	mob.call("take_damage", 100.0, player)
	_check(hp - float(mob.get("health")) > 100.0 * (GameData.RECOVERY_DAMAGE_MULT - 0.01), "recovery is the punish window (%.0f dmg from 100)" % (hp - float(mob.get("health"))))
	await create_timer(0.25).timeout
	shots.append(await _grab(mob))
	root.get_viewport().get_texture().get_image().save_png(_out.path_join("full_recuperacao.png"))
	await create_timer(0.3).timeout
	shots.append(await _grab(mob))
	while str(mob.get("state")) == "strike":
		await process_frame
	await physics_frame
	await physics_frame
	shots.append(await _grab(mob))
	# Phase timings from the transitions recorded every frame (not slowed by grabs).
	var strike_at: float = _changes.get("strike", -1.0) - _changes.get("windup", 0.0)
	print("  state changes (game s): ", _changes)
	var after_strike: float = _changes.get("left_strike", -1.0)
	var recover_end: float = after_strike - float(_changes.get("strike", 0.0))
	_check(absf(strike_at - windup) < 0.1, "blow lands on the data windup (%.2f s for %.2f s)" % [strike_at, windup])
	_check(absf(recover_end - float(slam["recover"])) < 0.1, "recovery lasts its data time (%.2f s for %.2f s)" % [recover_end, float(slam["recover"])])
	_sheet(shots, "troll_esmagamento_fases.png")
	mob.set_physics_process(false)
	await create_timer(1.0).timeout

	# --- 2: hitbox against what is shown.
	var cases := [
		[radius - 0.2, true, "just inside the shadow edge"],
		[radius + 0.25, true, "body touching the shadow edge"],
		[radius + 0.9, false, "clearly outside the shadow"],
	]
	for c: Array in cases:
		_place(player, center + fwd * float(c[0]))
		player.set("health", float(player.get("max_health")))
		player.set("_invulnerable", 0.0)
		var before := float(player.get("health"))
		await _attack(mob, troll_at, slam, fwd)
		await create_timer(windup + 0.2).timeout
		var hit := float(player.get("health")) < before
		_check(hit == bool(c[1]), "%s (%.2f m from centre): %s" % [c[2], float(c[0]), "hit" if hit else "not hit"])
		await create_timer(float(slam["recover"]) + 0.3).timeout
		mob.set_physics_process(false)


func _place(player: CharacterBody3D, at: Vector3) -> void:
	player.global_position = WorldTerrain.snap(at)
	player.velocity = Vector3.ZERO


var _changes := {}
var _watched: Node
var _last_state := ""
var _game_time := 0.0


## Records the time of every state change of the watched mob (first occurrence).
func _watch() -> void:
	_game_time += 1.0 / Engine.physics_ticks_per_second
	if not is_instance_valid(_watched):
		return
	var s := str(_watched.get("state"))
	if s != _last_state:
		if _last_state == "strike" and not _changes.has("left_strike"):
			_changes["left_strike"] = _game_time
		_last_state = s
		if not _changes.has(s):
			_changes[s] = _game_time


## Starts the slam toward the hero through the enemy's own server attack.
func _attack(mob: CharacterBody3D, home: Vector3, slam: Dictionary, fwd: Vector3) -> int:
	mob.set_physics_process(false)
	mob.global_position = home
	mob.set("_attack_cd", 0.0)
	_changes.clear()
	_watched = mob
	_last_state = ""
	if not physics_frame.is_connected(_watch):
		physics_frame.connect(_watch)
	mob.call("_begin_attack", slam, fwd)
	_watch()
	mob.set_physics_process(true)
	await process_frame
	return Time.get_ticks_msec()


func _until(t0: int, seconds: float) -> void:
	while Time.get_ticks_msec() - t0 < int(seconds * 1000.0):
		await process_frame


func _find_cue() -> Node3D:
	for n: Node in current_scene.find_children("*", "Node3D", true, false):
		if n.get_script() == SlamCue:
			return n
	return null


func _find_markers() -> Array:
	var found := []
	var telegraph := load("res://scripts/combat/telegraph.gd")
	for n: Node in current_scene.find_children("*", "Node3D", true, false):
		if n.get_script() == telegraph:
			found.append(n)
	return found


func _grab(mob: Node3D) -> Image:
	await RenderingServer.frame_post_draw
	var cam := root.get_viewport().get_camera_3d()
	var img := root.get_viewport().get_texture().get_image()
	var p := cam.unproject_position(mob.global_position + Vector3(0, 0.6, 0))
	var rect := Rect2i(int(p.x) - 300, int(p.y) - 230, 600, 400).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var crop := img.get_region(rect)
	crop.resize(450, 300)
	return crop


func _sheet(shots: Array[Image], file: String) -> void:
	var w := 450
	var h := 300
	var sheet := Image.create(w * 4, h * 2, false, shots[0].get_format())
	for i in mini(shots.size(), 8):
		sheet.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % 4) * w, (i / 4) * h))
	sheet.save_png(_out.path_join(file))

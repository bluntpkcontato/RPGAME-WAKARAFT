extends SceneTree

const Data = preload("res://scripts/game/game_data.gd")
const WorldTerrain = preload("res://scripts/world/world_terrain.gd")
const CreatureFx = preload("res://scripts/combat/creature_fx.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	create_timer(120).timeout.connect(func(): quit(2))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	_check(root.get_node("NetworkManager").call("host_game", 47496, "BeastTest", {"class": "guardian"}) == OK, "Host enters world")
	await physics_frame
	for kind in ["boar", "tiger"]:
		var enemy: Node3D = director.call("_spawn_creature", kind, WorldTerrain.snap(Vector3(66, 0, 138), 0.05))
		_check(enemy != null, "%s spawns" % kind)
		if enemy == null:
			continue
		var visual: Node3D = enemy.get("_sprite_visual")
		_check(visual != null, "%s uses 3D visual" % kind)
		if visual == null:
			continue
		var skeleton: Skeleton3D = visual.get("_skeleton")
		var anim: AnimationPlayer = visual.get("_anim")
		_check(skeleton != null and skeleton.find_bone("spine") >= 0 and skeleton.find_bone("tail4") >= 0, "%s has a spine and tail" % kind)
		_check(anim != null and anim.has_animation("run") and anim.has_animation("attack_sweep"), "%s has gait and attack clips" % kind)
		if skeleton != null and anim != null:
			visual.set("ai_state", "chase")
			visual.set("_last", enemy.global_position)
			enemy.global_position += Vector3(0, 0, 0.3)
			visual.call("_process", 0.1)
			_check(anim.assigned_animation in ["walk", "run"], "%s gait reacts to movement" % kind)
			var spine := skeleton.find_bone("spine")
			anim.play("walk")
			anim.seek(0.0, true)
			var a := skeleton.get_bone_pose_rotation(spine)
			anim.seek(anim.get_animation("walk").length * 0.25, true)
			var b := skeleton.get_bone_pose_rotation(spine)
			_check(a.angle_to(b) > 0.005, "%s spine moves with the walk" % kind)
			visual.call("begin_windup", 0.6, 0.6, "sweep")
			visual.set("ai_state", "strike")
			visual.call("_process", 0.1)
			_check(anim.assigned_animation == "attack_sweep", "%s swipes on a sweep attack" % kind)
			visual.set("ai_state", "chase")
		_check(not CreatureFx.profile(kind).is_empty(), "%s has VFX profile" % kind)
		enemy.call("_rpc_telegraph", "cone", enemy.global_position, 0.0,
			{"range": 3.0, "angle": 100.0, "cue": "sweep"}, 0.6)
		_check(enemy.get("_active_cue") != null, "%s warning VFX appears" % kind)
		enemy.call("_rpc_strike_fx", enemy.global_position, false, 0.0, "cone", Vector3.FORWARD, 3.0, 100.0, false)
		_check(float(Data.ENEMIES[kind]["health"]) > float(Data.ENEMIES["wolf"]["health"]), "%s stronger than wolf" % kind)
	_check(float(Data.ENEMIES["tiger"]["health"]) > float(Data.ENEMIES["boar"]["health"]), "Tiger stronger than boar")
	print("TIGER_BOAR %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1

extends SceneTree
## godot --headless --script res://tests/minion_motion.gd
const Minions = preload("res://scripts/game/minions.gd")
const Rig = preload("res://scripts/game/minion_rig.gd")
var failures := 0


func _initialize() -> void:
	_check.call_deferred()


func _expect(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error(what)


func _check() -> void:
	var team := Minions.new()
	root.add_child(team)
	team.set_physics_process(false)
	for kind: String in Rig.MODELS:
		team._rpc_state([[1, kind, Vector3.ZERO, 0.0, false]])
		var rig: Rig = team._visuals[1]["node"]
		for clip: String in Rig.MOTION.get_animation_list():
			var anim := Rig.MOTION.get_animation(clip)
			for track in anim.get_track_count():
				var key := anim.track_get_path(track).get_subname(0)
				_expect(rig._tracks.get(key,-1) == track and rig.skeleton.find_bone(key) >= 0, clip + "/" + key)
		var delta := 1.0 / 60.0
		var position := Vector3.ZERO
		var min_ground := INF
		var max_change := 0.0
		var previous := 0.0
		var uniform := true
		var finite := true
		var attacks := 0
		for frame in 540:
			if frame % 6 == 0:
				var velocity := Vector3.ZERO
				if frame >= 60 and frame < 180:
					velocity = Vector3.FORWARD * 1.5
				elif frame >= 180 and frame < 300:
					velocity = Vector3.FORWARD * 6.2
				elif frame >= 300 and frame < 360:
					velocity = Vector3.RIGHT * 2.5
				elif frame >= 360 and frame < 420:
					velocity = Vector3.BACK * 1.8
				position += velocity * Minions.SEND_EVERY
				team._rpc_state([[1,kind,position,0.0,frame % 180 >= 96 and frame % 180 < 114]])
			var before := rig.position
			var attack := rig._attack
			team._animate(delta)
			if rig._attack < attack:
				attacks += 1
			if frame >= 180 and frame < 300:
				uniform = uniform and absf(before.distance_to(rig.position)/delta - 6.2) < 0.001
			for i in rig.skeleton.get_bone_count():
				finite = finite and rig.skeleton.get_bone_global_pose(i).is_finite()
			if frame < 30:
				continue
			var lift := rig._model.position.y
			if frame > 30:
				max_change = maxf(max_change, absf(lift - previous))
			previous = lift
			for side: String in ["L","R"]:
				var foot := rig.skeleton.get_bone_global_pose(rig._bones["Foot"+side])
				for point: Vector3 in [Vector3(0,-0.08,-0.046),Vector3(0,-0.09,0.20)]:
					min_ground = minf(min_ground,lift + (foot * point).y * rig._model.scale.y)
		print(kind," min_ground=",snappedf(min_ground,0.001)," max_vertical_step=",snappedf(max_change,0.001))
		_expect(finite and min_ground > -0.001, kind + " pose inválida ou pé sob o piso")
		_expect(max_change < 0.08, kind + " salto de altura entre quadros")
		_expect(uniform, kind + " oscilação entre amostras")
		_expect(attacks == 3 and rig._attack == 1.0, kind + " repetição do golpe")
		_expect(rig._stride == 0.0 and absf(rig._leg_yaw) < 0.01, kind + " retorno ao repouso")
		team._rpc_state([[1,kind,Vector3(30,0,0),0.0,false]])
		team._animate(delta)
		_expect(rig.position.x == 30.0 and rig._stride == 0.0, kind + " teleporte")
	team.free()
	print("MINION MOTION ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)


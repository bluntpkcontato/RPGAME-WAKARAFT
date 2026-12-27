extends SceneTree
## godot --headless --script res://tools/bake_minion_motion.gd
## Reaproveita os clipes Mixamo já convertidos por hero_hunyuan_body.py.
## Só as rotações para o rig de ossos entram na biblioteca usada pelos lacaios.
const DIR := "res://assets/creatures/undead/"
var source: Skeleton3D
var player: AnimationPlayer
var target: Skeleton3D


func _initialize() -> void:
	_bake.call_deferred()


func _bake() -> void:
	var hero: Node = load("res://assets/characters/hero/SK_Hero_Modular.glb").instantiate()
	root.add_child(hero)
	source = hero.find_children("*", "Skeleton3D", true, false)[0]
	player = hero.find_children("*", "AnimationPlayer", true, false)[0]
	var library := AnimationLibrary.new()
	var groups := {"warrior":["GuardWalk", "GuardRun", "GuardIdle", "Attack1"],
		"abomination":["Walk", "Run", "Idle"], "mage":["Cast1"]}
	for kind: String in groups:
		var model: Node = load(DIR + kind + ".glb").instantiate()
		target = model.get_node("Skeleton3D")
		for clip: String in groups[kind]:
			if not player.has_animation(clip):
				push_error("Missing clip " + clip)
				quit(1)
				return
			library.add_animation(clip, _convert(clip))
		model.free()
	hero.free()
	var error := ResourceSaver.save(library, DIR + "motion.res", ResourceSaver.FLAG_COMPRESS)
	quit(error)


func _pos(bone: String) -> Vector3:
	return source.get_bone_global_pose(source.find_bone(bone)).origin


func _rotation(bone: String) -> Quaternion:
	var id := source.find_bone(bone)
	var rest := source.get_bone_global_rest(id).basis.orthonormalized()
	return (source.get_bone_global_pose(id).basis.orthonormalized() * rest.inverse()).get_rotation_quaternion()


func _aim(child: String, from: String, to: String, parent: Quaternion) -> Quaternion:
	var offset := target.get_bone_rest(target.find_bone(child)).origin
	var direction := parent.inverse() * (_pos(to) - _pos(from))
	return Quaternion(offset.normalized(), direction.normalized())


func _pose() -> Dictionary:
	var chest := _rotation("chest")
	var pose := {"Spine":chest, "Skull":chest.inverse() * _rotation("head")}
	# L/R do gerador são os lados na vista frontal.
	for side: String in ["L", "R"]:
		var suffix := ".r" if side == "L" else ".l"
		var arm := _aim("Forearm"+side, "upperarm"+suffix, "lowerarm"+suffix, chest)
		pose["Arm"+side] = arm
		pose["Forearm"+side] = _aim("Hand"+side, "lowerarm"+suffix, "hand"+suffix, chest * arm)
		var thigh := _aim("Shin"+side, "upperleg"+suffix, "lowerleg"+suffix, Quaternion.IDENTITY)
		var shin := _aim("Foot"+side, "lowerleg"+suffix, "foot"+suffix, thigh)
		pose["Thigh"+side] = thigh
		pose["Shin"+side] = shin
		pose["Foot"+side] = (thigh * shin).inverse() * _rotation("foot"+suffix)
	return pose


func _convert(clip: String) -> Animation:
	player.play(clip)
	var result := Animation.new()
	result.length = player.get_animation(clip).length
	var count := roundi(result.length * 30.0)
	var cycle := clip.ends_with("Walk") or clip.ends_with("Run")
	var loop := cycle or clip.ends_with("Idle")
	var start := 0
	var furthest := -INF
	var poses: Array[Dictionary] = []
	for frame in count + 1:
		player.seek(frame * result.length / count, true)
		poses.append(_pose())
		# Alinha o passo direito entre os ciclos antes da mistura caminhada/corrida.
		var spread := _pos("foot.r").z - _pos("foot.l").z
		if cycle and spread > furthest:
			furthest = spread
			start = frame
	if loop:
		result.loop_mode = Animation.LOOP_LINEAR
	for bone: String in poses[0]:
		var track := result.add_track(Animation.TYPE_ROTATION_3D)
		result.track_set_path(track, NodePath("Skeleton3D:" + bone))
		for frame in count + 1:
			var index := (frame + start) % count if loop else frame
			result.rotation_track_insert_key(track, frame * result.length / count, poses[index][bone])
	print(clip, " frames=", count, " start=", start)
	return result

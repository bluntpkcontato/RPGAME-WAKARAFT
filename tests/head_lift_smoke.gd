extends SceneTree
## Validate the additive head pose on the three humanoid rigs used in gameplay.
const HeadLift = preload("res://scripts/player/head_lift.gd")
const MODELS := [
	"res://assets/characters/hero/SK_Hero_Modular.glb",
	"res://assets/characters/modular_hero.glb",
	"res://assets/npcs/models/tripo/smith.glb",
]

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for path: String in MODELS:
		var model := (load(path) as PackedScene).instantiate()
		root.add_child(model)
		for player: AnimationPlayer in model.find_children("*", "AnimationPlayer", true, false):
			player.stop()
		var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
		skeleton.reset_bone_poses()
		var head := skeleton.find_bone("head")
		var base := skeleton.get_bone_global_pose(head).basis
		var face := base.inverse() * Vector3.BACK
		var lift := HeadLift.new()
		lift.name = "HeadLift"
		if not path.contains("npcs/"):
			lift.lift_degrees = HeadLift.HERO_LIFT_DEGREES
		var measured: Array[float] = []
		lift.modification_processed.connect(func() -> void:
			var direction := (skeleton.get_bone_global_pose(head).basis * face).normalized()
			measured.append(rad_to_deg(asin(clampf(direction.y, -1.0, 1.0)))))
		skeleton.add_child(lift)
		for i in 4:
			await process_frame
		_check(not measured.is_empty() and absf(measured.back() - lift.lift_degrees) < 0.5, path.get_file() + ": chin lifted %.1f degrees (%s)" % [lift.lift_degrees, str(measured.back() if not measured.is_empty() else "no modifier callback")])
		lift.wanted = false
		for i in 30:
			# Updating the animated head requests skeleton evaluation even in this
			# test's deliberately paused animation.
			skeleton.set_bone_pose_rotation(head, skeleton.get_bone_rest(head).basis.get_rotation_quaternion())
			await process_frame
		_check(not measured.is_empty() and absf(measured.back()) < 0.5, path.get_file() + ": smoothly returns to original pose")
		model.queue_free()
		await process_frame
	quit(failures)


func _check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1

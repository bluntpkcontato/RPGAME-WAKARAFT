extends SkeletonModifier3D
## Additive visual-only chin lift for humanoids viewed from the isometric camera.
## Runs after animation, so the authored pose and controller facing remain intact.
const LIFT_DEGREES := 12.0
const HERO_LIFT_DEGREES := 15.0
const TRANSITION_SPEED := 6.0

var lift_degrees := LIFT_DEGREES
var wanted := true
var _weight := 0.0
var _head := -1
var _neck := -1


func _ready() -> void:
	var skeleton := get_skeleton()
	_head = skeleton.find_bone("head")
	if _head < 0:
		_head = skeleton.find_bone("Head")
	_neck = skeleton.find_bone("neck")
	if _neck < 0:
		_neck = skeleton.find_bone("Neck")
	_weight = 1.0 if wanted else 0.0


func _process_modification_with_delta(delta: float) -> void:
	if _head < 0:
		return
	_weight = move_toward(_weight, 1.0 if wanted else 0.0, delta * TRANSITION_SPEED)
	if _weight <= 0.0:
		return
	var skeleton := get_skeleton()
	var lift := deg_to_rad(lift_degrees) * _weight
	if _neck >= 0 and skeleton.get_bone_parent(_head) == _neck:
		_tilt(skeleton, _neck, lift * 0.25)
		lift *= 0.75
	_tilt(skeleton, _head, lift)


func _tilt(skeleton: Skeleton3D, bone: int, angle: float) -> void:
	# These imported humanoids face +Z in skeleton space. Recover their local
	# right axis from the rest pose, so the lift follows animated head turns.
	var rest := skeleton.get_bone_global_rest(bone).basis
	var at := skeleton.get_bone_global_pose(bone).basis
	var axis := (at * (rest.inverse() * Vector3.RIGHT)).normalized()
	var parent := skeleton.get_bone_parent(bone)
	var parent_basis := skeleton.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	skeleton.set_bone_pose_rotation(bone, (parent_basis.inverse() * Basis(axis, -angle) * at).orthonormalized().get_rotation_quaternion())

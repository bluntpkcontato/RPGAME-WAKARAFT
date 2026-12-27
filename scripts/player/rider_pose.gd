extends SkeletonModifier3D
## Herói sentado de pernas abertas no lombo, com as mãos na juba. Vem por cima de qualquer clipe.
## No esqueleto do herói a frente é +Z e o lado esquerdo é +X.

var weight := 0.0
## 0 = parado, 1 = correndo, >1 = galopando: o tronco deita para a frente.
var haste := 0.0
## -1 = curva à direita, +1 = curva à esquerda: o cavaleiro deita e olha para dentro da curva.
var bank := 0.0
## 0..1: impulso extra de galope.
var surge := 0.0


func _process_modification_with_delta(_delta: float) -> void:
	if weight <= 0.0:
		return
	var sk := get_skeleton()
	var drive := clampf(haste + surge * 0.28, 0.0, 1.35)
	# Pelo quadril, e não pela coluna: dobrar a cintura abria uma fresta entre blusa e saia.
	_lean(sk, "hips", 0.14 + 0.24 * drive)
	_lean(sk, "chest", 0.02 + 0.07 * drive)
	_lean(sk, "neck", -0.05 - 0.17 * drive)
	if absf(bank) > 0.005:
		_tilt(sk, "hips", Vector3.BACK, -0.14 * bank)
		_tilt(sk, "chest", Vector3.BACK, -0.10 * bank)
		_tilt(sk, "neck", Vector3.UP, 0.28 * bank)
		_tilt(sk, "neck", Vector3.BACK, 0.08 * bank)
	for side: String in ["l", "r"]:
		var s := 1.0 if side == "l" else -1.0
		_aim(sk, "upperleg." + side, "lowerleg." + side, Vector3(0.66 * s, -0.42, 0.62))
		_aim(sk, "lowerleg." + side, "foot." + side, Vector3(0.05 * s, -0.93, -0.36))
		_aim(sk, "foot." + side, "toes." + side, Vector3(0.22 * s, -0.30, 0.93))
		_aim(sk, "upperarm." + side, "lowerarm." + side, Vector3(0.36 * s, -0.72, 0.60 + 0.06 * surge))
		_aim(sk, "lowerarm." + side, "hand." + side, Vector3(-0.22 * s, -0.12 - 0.1 * drive, 0.97))


## Gira o osso para que o seguinte fique na direção pedida.
func _aim(sk: Skeleton3D, bone: String, end: String, to: Vector3) -> void:
	var i := sk.find_bone(bone)
	var j := sk.find_bone(end)
	if i < 0 or j < 0:
		return
	var at := sk.get_bone_global_pose(i)
	var from := (sk.get_bone_global_pose(j).origin - at.origin).normalized()
	var turn := Quaternion.IDENTITY.slerp(Quaternion(from, to.normalized()), weight)
	_set_global(sk, i, Basis(turn) * at.basis)


func _lean(sk: Skeleton3D, bone: String, angle: float) -> void:
	_tilt(sk, bone, Vector3.RIGHT, angle)


func _tilt(sk: Skeleton3D, bone: String, axis: Vector3, angle: float) -> void:
	var i := sk.find_bone(bone)
	if i >= 0:
		_set_global(sk, i, Basis(axis, angle * weight) * sk.get_bone_global_pose(i).basis)


func _set_global(sk: Skeleton3D, bone: int, basis: Basis) -> void:
	var up := sk.get_bone_parent(bone)
	var parent := sk.get_bone_global_pose(up).basis if up >= 0 else Basis.IDENTITY
	sk.set_bone_pose_rotation(bone, (parent.inverse() * basis).orthonormalized().get_rotation_quaternion())

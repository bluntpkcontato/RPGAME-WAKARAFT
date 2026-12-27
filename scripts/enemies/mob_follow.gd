extends SkeletonModifier3D
## Camada viva por cima dos clipes, para qualquer mob com esqueleto (pelos nomes dos ossos):
## a cabeça chega primeiro na curva, a coluna dobra atrás dela, a cauda chicoteia com atraso
## e o golpe recebido balança peito e cabeça. Só aparência; quem manda é mob_model_visual.gd.

## quanto cada osso gira da diferença entre para onde o bicho quer ir e onde o corpo está
const BEND := {"spine": 0.12, "chest": 0.16, "neck": 0.2, "neck1": 0.16, "neck2": 0.16, "head": 0.24}
const TAIL := ["tail1", "tail2", "tail3", "tail4"]

var lag := 0.0           # rad: falta virar isto (+ = para a esquerda)
var turn_rate := 0.0     # rad/s do corpo desenhado
var calm := 1.0          # 1 andando/parado, 0 no golpe (o clipe manda sozinho)
var tail_gain := 1.0
var gaze := 0.0          # rad: para onde a cabeça olha em relação ao corpo (+ = esquerda), já suavizado
const GAZE := {"chest": 0.1, "neck1": 0.28, "neck2": 0.28, "head": 0.34}
var _gaze_bones: Array = []
var lift := 0.0          # 1 = focinho para o céu (uivo)
const LIFT := {"chest": 0.12, "neck": 0.5, "neck1": 0.3, "neck2": 0.3, "head": 0.62}
var _lift_bones: Array = []

var _bones: Array = []   # [osso, peso]
var _tail: Array[int] = []
var _chest := -1
var _head := -1
var _bend := 0.0
var _calm := 1.0
var _swing := PackedFloat32Array([0, 0, 0, 0])
var _swing_v := PackedFloat32Array([0, 0, 0, 0])
var _kick := Vector2.ZERO    # balanço do golpe: x = para o lado, y = para trás
var _kick_v := Vector2.ZERO


func setup(skeleton: Skeleton3D) -> void:
	for bone: String in BEND:
		var i := skeleton.find_bone(bone)
		if i >= 0:
			_bones.append([i, float(BEND[bone])])
	for bone: String in GAZE:
		if skeleton.find_bone(bone) >= 0:
			_gaze_bones.append([skeleton.find_bone(bone), float(GAZE[bone])])
	for bone: String in LIFT:
		if skeleton.find_bone(bone) >= 0:
			_lift_bones.append([skeleton.find_bone(bone), float(LIFT[bone])])
	_lift_bones.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_gaze_bones.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_bones.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for bone: String in TAIL:
		var i := skeleton.find_bone(bone)
		if i >= 0:
			_tail.append(i)
	_chest = skeleton.find_bone("chest")
	_head = skeleton.find_bone("head")


## `local` é o empurrão no espaço do modelo (frente = +Z, esquerda = +X).
## Metade da dobra aparece na hora, para o corpo já estar torcido enquanto trava no golpe.
func kick(local: Vector3, power := 1.0) -> void:
	var way := Vector2(clampf(local.x, -1.0, 1.0), clampf(-local.z, -1.0, 1.0))
	_kick = (_kick + way * 0.3 * power).limit_length(0.6)
	_kick_v = (_kick_v + way * 6.0 * power).limit_length(11.0)


func step(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_calm = move_toward(_calm, calm, dt * 6.0)
	_bend = lerpf(_bend, clampf(lag, -1.1, 1.1), 1.0 - exp(-dt * 12.0))
	_kick_v += (-_kick * 210.0 - _kick_v * 15.0) * dt
	_kick += _kick_v * dt
	# cada gomo da cauda persegue o anterior: a virada corre até a ponta e passa do ponto
	var want := clampf(-turn_rate * 0.09, -0.34, 0.34) * tail_gain
	for i in _tail.size():
		_swing_v[i] += ((want - _swing[i]) * (95.0 - i * 16.0) - _swing_v[i] * (8.5 - i)) * dt
		_swing[i] += _swing_v[i] * dt
		want = _swing[i] * 1.15


func _process_modification_with_delta(_delta: float) -> void:
	var s := get_skeleton()
	if s == null:
		return
	var bend := _bend * _calm
	if absf(bend) > 0.004:
		for entry: Array in _bones:
			_turn(s, entry[0], Basis(Vector3.UP, bend * float(entry[1])))
	if absf(gaze) > 0.004:
		for entry: Array in _gaze_bones:
			_turn(s, entry[0], Basis(Vector3.UP, gaze * float(entry[1])))
	if lift > 0.004:
		for entry: Array in _lift_bones:
			_turn(s, entry[0], Basis(Vector3.RIGHT, -smoothstep(0.0, 1.0, lift) * float(entry[1])))
	if _kick.length_squared() > 0.00002:
		var rock := Basis(Vector3.BACK, -_kick.x * 0.5) * Basis(Vector3.RIGHT, -_kick.y * 0.45)
		if _chest >= 0:
			_turn(s, _chest, rock)
		if _head >= 0:
			_turn(s, _head, rock)
	for i in _tail.size():
		if absf(_swing[i]) > 0.003:
			_turn(s, _tail[i], Basis(Vector3.UP, _swing[i]))


## Gira o osso em torno de um eixo do esqueleto (não do próprio osso).
func _turn(s: Skeleton3D, bone: int, by: Basis) -> void:
	var parent := s.get_bone_parent(bone)
	var up := s.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	var local := up.inverse() * by * up * s.get_bone_pose(bone).basis.orthonormalized()
	s.set_bone_pose_rotation(bone, local.get_rotation_quaternion())

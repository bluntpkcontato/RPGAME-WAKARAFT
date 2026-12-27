extends SkeletonModifier3D
## Pernas e pisada do herói, por cima do clipe (roda depois da Postura):
## - correndo, os joelhos apontam para a frente e os pés caem perto da linha do meio
##   (as corridas do Mixamo saíam com as pernas arqueadas neste corpo);
## - a sola nunca entra no chão, e cada pé acompanha a altura do terreno (ladeira, degrau).
const TRACK := 0.075          # distância lateral de cada pé até a linha do meio (m)
const TOE_OUT := 5.0          # graus que a ponta do pé abre
const STRAIGHT := {"Run": 0.9, "GuardRun": 0.9, "BowRun": 0.9, "GuardWalk": 0.5, "Walk": 0.5}
const STRIDE := {"GuardRun": 0.86, "BowRun": 0.95, "Run": 0.94, "Walk": 1.18, "GuardWalk": 1.08}   # correndo abria demais, como tesoura; andando eram passinhos
const TRAIL := {"Run": 1.12, "GuardRun": 1.15, "BowRun": 1.2}   # a perna de trás estica mais: a coxa empurra o corpo
const TURN := {"BowRun": 0.75, "GuardWalk": 0.6}     # quanto do quadril torcido de lado volta para a frente
const LIFT := {"Run": 0.085, "GuardRun": 0.1, "BowRun": 0.13, "Idle": 0.005, "DualIdle": 0.005, "GunIdle": 0.005, "Walk": 0.006, "GuardWalk": 0.035}   # quadril mais alto: não corre sentado (m)
const BOB := {"Run": 0.65, "GuardRun": 0.6, "BowRun": 0.55, "GuardWalk": 0.7}   # quanto do sobe e desce do quadril fica
const SOLE := [Vector3(0, -0.1, -0.06), Vector3(0, -0.1, 0.2)]   # calcanhar e bola do pé, a partir do tornozelo
const TIP := Vector3(0, -0.032, 0.09)     # bico, a partir do osso dos dedos
const MAX_STEP := 0.28        # desnível máximo entre o corpo e o pé
const SPEED := 12.0

const LOCK_MAX := 0.13        # quanto o pé de apoio pode sair do clipe para não escorregar

## Joelho que puxa: quanto o pé que vem à frente sobe a mais (m)
const DRIVE := {"Run": 0.13, "GuardRun": 0.1, "BowRun": 0.09, "Walk": 0.03, "GuardWalk": 0.03}
## Correndo, o calcanhar batia no quadril e a coxa mal saía do lugar: acima de HEEL (m) o pé de trás
## só sobe uma parte, e quem leva a perna para a frente é a coxa.
const HEEL := 0.3
const HEEL_KEEP := {"Run": 0.42, "GuardRun": 0.5, "BowRun": 0.75}
## Andando, o corpo passa por cima da perna de apoio esticada: o quadril sobe quando os pés se cruzam (m).
const VAULT := {"Walk": 0.018}
const VAULT_WIDTH := 0.2      # distância entre os pés em que essa subida acaba (m)
const HIP_FOLLOW := 0.66      # quanto o quadril vira junto com as pernas; a cintura faz o resto
const HIP_MOST := 1.05        # e no máximo isto (rad)

var pace := 0.0               # velocidade do passo (m/s), negativa andando de costas; 0 = pé solto do chão
var way := 0.0                # para onde os pés andam, a partir da frente do corpo (hero_flow.gd)
var shift := Vector3.ZERO     # o quadril acompanha a inclinação do corpo
var dip := 0.0                # e afunda ao cair no chão
var clip := ""                # animação das pernas agora
var grounded := false         # em pé no chão: a sola respeita o piso
var drop := {}                # clipe -> quanto o corpo desce para o pé de apoio encostar
var ground := [0.0, 0.0]      # altura do chão sob cada pé (l, r), a partir da base do herói
var feet := [Vector3.ZERO, Vector3.ZERO]   # tornozelos, no espaço do esqueleto
var _straight := 0.0
var _turn := 0.0
var _stride := 1.0
var _down := 0.0
var _lift := 0.0
var _bob := 1.0
var _drive := 0.0
var _heel := 1.0
var _vault := 0.0
var _trail := 1.0
var _level := 0.0             # altura média do quadril no passo
var _plant := 0.0
var _smooth := [0.0, 0.0]
var _bones := []
var _hips := -1
var _slide := [0.0, 0.0]
var _touch := [[], []]        # z de cada ponto da sola no quadro anterior


func _setup(sk: Skeleton3D) -> void:
	_hips = sk.find_bone("hips")
	for s: String in ["l", "r"]:
		var ids: Array[int] = []
		for b: String in ["upperleg.", "lowerleg.", "foot.", "toes."]:
			ids.append(sk.find_bone(b + s))
		_bones.append(ids)


static func _frame(dir: Vector3, side: Vector3) -> Basis:
	var up := -dir.normalized()
	var x := (side - up * side.dot(up)).normalized()
	return Basis(x, up, x.cross(up))


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if _bones.is_empty():
		_setup(sk)
	if _hips < 0 or (_bones[0] as Array).has(-1) or (_bones[1] as Array).has(-1):
		return
	var k := 1.0 - exp(-SPEED * delta)
	_straight = lerpf(_straight, float(STRAIGHT.get(clip, 0.0)) if grounded else 0.0, k)
	_turn = lerpf(_turn, float(TURN.get(clip, 0.0)) if grounded else 0.0, k)
	_stride = lerpf(_stride, float(STRIDE.get(clip, 1.0)) if grounded else 1.0, k)
	_trail = lerpf(_trail, float(TRAIL.get(clip, 1.0)) if grounded else 1.0, k)
	_down = lerpf(_down, float(drop.get(clip, 0.0)) if grounded else 0.0, k)
	_lift = lerpf(_lift, float(LIFT.get(clip, 0.0)) if grounded else 0.0, k)
	_plant = move_toward(_plant, 1.0 if grounded else 0.0, delta * 8.0)
	for i in 2:
		_smooth[i] = lerpf(_smooth[i], clampf(ground[i], -MAX_STEP, MAX_STEP) if grounded else 0.0, k)
	if _plant <= 0.0 and _straight < 0.01:
		for i in 2:
			feet[i] = sk.get_bone_global_pose(_bones[i][2]).origin
		return
	# tudo é lido antes de mexer: os pés seguem o clipe mesmo com o quadril saindo do lugar
	var poses := []
	for i in 2:
		var row := []
		for b: int in _bones[i]:
			row.append(sk.get_bone_global_pose(b))
		poses.append(row)
	var pelvis := sk.get_bone_global_pose(_hips)
	var middle := pelvis.origin
	_bob = lerpf(_bob, float(BOB.get(clip, 1.0)) if grounded else 1.0, k)
	_level = middle.y if _bob > 0.99 else lerpf(_level, middle.y, 1.0 - exp(-3.0 * delta))
	pelvis.origin.y = lerpf(_level, middle.y, _bob)
	# o quadril desce para o pé de baixo alcançar o chão, sem esticar a perna
	pelvis.origin.y += (minf(minf(_smooth[0], _smooth[1]), 0.0) - _down + _lift - dip) * _plant
	_vault = lerpf(_vault, float(VAULT.get(clip, 0.0)) if grounded else 0.0, k)
	var gap: float = ((poses[0][2] as Transform3D).origin.z - (poses[1][2] as Transform3D).origin.z) / VAULT_WIDTH
	pelvis.origin.y += _vault * exp(-gap * gap) * _plant
	pelvis.origin += shift * _plant
	_drive = lerpf(_drive, float(DRIVE.get(clip, 0.0)) if grounded else 0.0, k)
	_heel = lerpf(_heel, float(HEEL_KEEP.get(clip, 1.0)) if grounded else 1.0, k)
	var hip_way := clampf(way * HIP_FOLLOW, -HIP_MOST, HIP_MOST) * _plant
	if _turn > 0.01 or absf(hip_way) > 0.01:
		var face := pelvis.basis * (sk.get_bone_global_rest(_hips).basis.inverse() * Vector3.BACK)
		_untwist(sk, pelvis, -atan2(face.x, face.z) * _turn + hip_way, hip_way)
	else:
		sk.set_bone_pose_position(_hips, _parent(sk, _hips).affine_inverse() * pelvis.origin)
	for i in 2:
		_leg(sk, i, poses[i], middle, delta)


## Gira o quadril para a frente e deixa o tronco olhando para onde o clipe olhava.
## Com as pernas indo para outro lado (hip_way), a volta é repartida entre a cintura e o peito.
func _untwist(sk: Skeleton3D, pelvis: Transform3D, yaw: float, hip_way := 0.0) -> void:
	var spine := sk.find_bone("spine")
	var torso := sk.get_bone_global_pose(spine).basis
	var chest := sk.find_bone("chest")
	var ribs := sk.get_bone_global_pose(chest).basis
	var up := _parent(sk, _hips)
	sk.set_bone_pose_position(_hips, up.affine_inverse() * pelvis.origin)
	sk.set_bone_pose_rotation(_hips, (up.basis.inverse() * Basis(Vector3.UP, yaw) * pelvis.basis).get_rotation_quaternion())
	_aim(sk, spine, Basis(Vector3.UP, hip_way * 0.45) * torso)
	if absf(hip_way) > 0.01:
		_aim(sk, chest, ribs)


func _parent(sk: Skeleton3D, bone: int) -> Transform3D:
	var up := sk.get_bone_parent(bone)
	return sk.get_bone_global_pose(up) if up >= 0 else Transform3D.IDENTITY


func _aim(sk: Skeleton3D, bone: int, basis: Basis) -> void:
	sk.set_bone_pose_rotation(bone, (_parent(sk, bone).basis.inverse() * basis).orthonormalized().get_rotation_quaternion())


func _leg(sk: Skeleton3D, i: int, pose: Array, middle: Vector3, delta: float) -> void:
	var ids: Array = _bones[i]
	var sg := 1.0 if i == 0 else -1.0
	var rest := []
	for b: int in ids:
		rest.append(sk.get_bone_global_rest(b))
	var hip: Vector3 = sk.get_bone_global_pose(ids[0]).origin
	var knee: Vector3 = (pose[1] as Transform3D).origin
	var ankle: Vector3 = (pose[2] as Transform3D).origin
	# pé: a inclinação do passo fica; giro para fora e tombo de lado saem
	var turned: Basis = (pose[2] as Transform3D).basis * (rest[2] as Transform3D).basis.inverse()
	var toe := turned * Vector3.BACK
	var plain := Basis(Vector3.UP, deg_to_rad(TOE_OUT) * sg) * Basis(Vector3.RIGHT, atan2(-toe.y, toe.z))
	if _straight > 0.01:
		turned = Basis(turned.get_rotation_quaternion().slerp(plain.get_rotation_quaternion(), _straight))
	var target := ankle
	target.x = lerpf(target.x, middle.x + sg * TRACK, _straight * 0.8)
	var reach := (target.z - middle.z) * _stride
	target.z = middle.z + reach * lerpf(1.0, _trail, smoothstep(0.0, 0.35, -reach))
	target.y -= _down * _plant
	var over := maxf(target.y - HEEL, 0.0)      # joelho suave: sem quina quando o pé passa da altura
	target.y -= (1.0 - _heel) * over * over / (over + 0.06)
	# sola: nenhum ponto dela abaixo do piso, que pode ser mais alto ou mais baixo neste pé
	var toe_rest: Vector3 = (rest[3] as Transform3D).origin - (rest[2] as Transform3D).origin
	# os dedos acompanham o pé já corrigido
	var toe_turn := turned * (rest[2] as Transform3D).basis * (pose[2] as Transform3D).basis.inverse() * (pose[3] as Transform3D).basis * (rest[3] as Transform3D).basis.inverse()
	var low := (turned * toe_rest + toe_turn * TIP).y
	for p: Vector3 in SOLE:
		low = minf(low, (turned * p).y)
	target.y += maxf(-(target.y + low), 0.0) * _plant
	target.z += _lock(i, [target + turned * SOLE[0], target + turned * SOLE[1], target + turned * toe_rest + toe_turn * TIP], delta)
	target.y += _smooth[i] * _plant
	# pé no ar e passando à frente: o joelho sobe
	var free := smoothstep(0.02, 0.14, target.y + low) * smoothstep(-0.12, 0.16, target.z - middle.z)
	target.y += _drive * free
	# daqui em diante a passada aponta para onde o corpo anda
	var steer := Basis(Vector3.UP, way * _plant)
	target = middle + steer * (target - middle)
	turned = steer * turned
	# joelho: dois ossos de comprimento fixo entre o quadril e o tornozelo
	var a := ((rest[1] as Transform3D).origin - (rest[0] as Transform3D).origin).length()
	var b := ((rest[2] as Transform3D).origin - (rest[1] as Transform3D).origin).length()
	var line := target - hip
	var d := clampf(line.length(), absf(a - b) + 0.01, a + b - 0.002)
	line = line.normalized()
	target = hip + line * d
	var old_line := ankle - (pose[0] as Transform3D).origin
	var was := knee - (pose[0] as Transform3D).origin
	was = (was - old_line * was.dot(old_line) / maxf(old_line.length_squared(), 0.001)) + Vector3.BACK * 0.01
	var pole := was.normalized().lerp(Vector3.BACK, _straight)
	pole = steer * pole
	pole = (pole - line * pole.dot(line)).normalized()
	var along := (a * a - b * b + d * d) / (2.0 * d)
	var bent := hip + line * along + pole * sqrt(maxf(a * a - along * along, 0.0))
	var side := pole.cross(line).normalized()
	var old_side := was.cross(old_line).normalized()
	for j in 2:
		var from: Vector3 = hip if j == 0 else bent
		var to: Vector3 = bent if j == 0 else target
		var want := _frame(to - from, side)
		var o0: Vector3 = (pose[j] as Transform3D).origin
		var o1: Vector3 = (pose[j + 1] as Transform3D).origin
		var kept := (want * _frame(o1 - o0, old_side).inverse() * (pose[j] as Transform3D).basis).orthonormalized()
		var r0: Vector3 = (rest[j] as Transform3D).origin
		var r1: Vector3 = (rest[j + 1] as Transform3D).origin
		var clean := (want * _frame(r1 - r0, Vector3.RIGHT).inverse() * (rest[j] as Transform3D).basis).orthonormalized()
		_aim(sk, ids[j], Basis(kept.get_rotation_quaternion().slerp(clean.get_rotation_quaternion(), _straight)))
	_aim(sk, ids[2], turned * (rest[2] as Transform3D).basis)
	feet[i] = target


## Pé de apoio: enquanto encosta, anda para trás na mesma velocidade em que o corpo avança.
func _lock(i: int, sole: Array, delta: float) -> float:
	var held := false
	if absf(pace) > 0.5 and _touch[i].size() == 3 and delta > 0.0:
		var best := 1e9
		for p in 3:
			if sole[p].y < 0.02:
				var v: float = (sole[p].z - float(_touch[i][p])) / delta
				if v * signf(pace) < -0.45 * absf(pace) and absf(v + pace) < absf(best):
					best = v + pace
					held = true
		if held:
			_slide[i] = clampf(_slide[i] - best * delta, -LOCK_MAX, LOCK_MAX)
	if not held:
		_slide[i] = lerpf(_slide[i], 0.0, 1.0 - exp(-14.0 * delta))
	_touch[i] = [sole[0].z, sole[1].z, sole[2].z]
	return _slide[i] * _plant

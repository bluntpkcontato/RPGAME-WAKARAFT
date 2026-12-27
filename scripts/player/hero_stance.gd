extends SkeletonModifier3D
## Porte do herói, por cima do clipe e depois da pisada:
## - ombros baixos e soltos (os clipes do Mixamo os deixam na altura do pescoço);
## - correndo, os braços balançam junto do corpo, cada um com a perna contrária
##   (nos clipes os cotovelos iam até 90 graus para trás e abriam como asas);
## - o peito fica virado para onde o herói corre, com uma torção curta a cada passo.
## Frente = +Z, esquerda = +X. As armas e o escudo vêm depois e ainda mandam na mão.
const SPEED := 12.0
const REACT := 0.5           # quanto o ombro baixo vale nos golpes e gestos
const EASE := {"Idle": 1.0, "DualIdle": 1.0, "GunIdle": 1.0}  # parado o ombro desce tudo; andando e correndo o clipe já o traz mais baixo
const DROP := 9.0            # graus que o ombro desce
## Tronco: [coluna, peito] em graus para a frente; pescoço e cabeça desfazem.
const LEAN := {"Idle": [2.0, 1.0], "DualIdle": [4.0, 3.0], "GunIdle": [4.0, 2.0], "Walk": [2.0, 1.0], "GuardWalk": [-2.0, -2.0],
	"Run": [7.0, 4.0], "GuardRun": [7.0, 4.0], "BowRun": [6.0, 3.0]}
const TWIST := {"Run": 16.0, "GuardRun": 13.0, "BowRun": 13.0, "Walk": 14.0, "GuardWalk": 11.0}     # torção do peito a cada passo
## O braço nasce no ombro: a clavícula vai para a frente e sobe com ele, e recua com ele.
## [graus para a frente e para trás, graus que sobe], com a passada inteira aberta.
const GIRDLE := {"Run": [16.0, 6.0], "GuardRun": [12.0, 5.0], "BowRun": [12.0, 5.0], "Walk": [15.0, 4.0], "GuardWalk": [13.0, 4.0]}
const GIRDLE_REST := 5.0     # graus que o ombro solto fica à frente da pose de base
## Braço: [peso, meio, balanço, abertura, cotovelo, cotovelo a mais na frente], em graus.
## Meio e balanço: 0 = braço caído, positivo = para a frente.
const ARMS := {
	"Walk": {"l": [0.95, 2.0, 24.0, 17.5, 22.0, 14.0], "r": [0.95, 2.0, 24.0, 17.5, 22.0, 14.0]},
	"Run": {"l": [1.0, 0.0, 42.0, 23.0, 48.0, 18.0], "r": [1.0, 0.0, 42.0, 23.0, 48.0, 18.0]},
	"GuardRun": {"l": [1.0, 8.0, 22.0, 26.0, 56.0, 10.0], "r": [1.0, -4.0, 36.0, 24.0, 44.0, 14.0]},
	"BowRun": {"l": [1.0, 6.0, 24.0, 23.0, 46.0, 10.0], "r": [1.0, -4.0, 36.0, 22.0, 48.0, 14.0]},
	"GuardWalk": {"l": [1.0, 6.0, 16.0, 23.0, 48.0, 8.0], "r": [1.0, 2.0, 26.0, 20.0, 28.0, 12.0]},
	"DualIdle": {"l": [0.85, -2.0, 0.0, 25.0, 38.0, 0.0], "r": [0.85, -2.0, 0.0, 25.0, 38.0, 0.0]},
	"Idle": {"l": [0.75, 2.0, 0.0, 16.5, 18.0, 0.0], "r": [0.75, 2.0, 0.0, 16.5, 18.0, 0.0]},
}
const INWARD := 2.0          # graus que o antebraço vem para dentro (sutil, mantendo a mão livre do tronco)
const INWARD_DUAL := -16.0   # com duas espadas ele abre, senão as pontas se cruzam
## Cabeça firme andando e correndo: não vai para os lados, não tomba nem vira; só sobe e desce com o passo.
const STEADY := {"Walk": 1.0, "GuardWalk": 1.0, "Run": 1.0, "GuardRun": 1.0, "BowRun": 1.0}
const NOD_PACE := 2.5        # quão devagar a inclinação do rosto acompanha o clipe (1/s)
const THIGH_MID := 14.0      # ângulo da coxa no meio da passada
const THIGH_AMP := 34.0

## No ar (o clipe Jumping é a preparação do pulo: agachava em pleno voo). Uma perna puxa, a outra
## empurra, e as duas procuram o chão na queda. Colunas: subindo, no alto, caindo; em graus.
const AIR_LEAD := {"thigh": [52.0, 60.0, 30.0], "knee": [72.0, 84.0, 34.0], "toe": [18.0, 16.0, 4.0]}
const AIR_TRAIL := {"thigh": [-24.0, -10.0, 8.0], "knee": [22.0, 58.0, 30.0], "toe": [38.0, 30.0, 8.0]}
## Braço do mesmo lado da perna que puxa vai para trás; o outro, para a frente: [balanço, abertura, cotovelo]
const AIR_BACK := [[-32.0, -20.0, -6.0], [20.0, 30.0, 36.0], [62.0, 55.0, 42.0]]
const AIR_FRONT := [[36.0, 26.0, 14.0], [16.0, 26.0, 34.0], [84.0, 70.0, 48.0]]
const AIR_LEAN := [7.0, 9.0, 4.0]
const AIR_IN := 16.0
const AIR_OUT := 22.0        # ao tocar o chão as pernas voltam depressa para a corrida

var air := false
var dual := false            # duas espadas: os antebraços abrem para as lâminas não se cruzarem
var rise := 0.0              # 1 subindo, 0 no alto, -1 caindo
var _air := 0.0
var _lead := 0               # perna que puxa: a que já estava na frente ao sair do chão
var clip := ""
var shift := 0.0             # quanto o embalo levou o quadril para o lado: o tronco não desfaz isso
var split := false           # golpe andando: o tronco é do golpe
var _drop := REACT
var _lean := [0.0, 0.0]
var _twist := 0.0
var _square := 0.0
var _girdle := [0.0, 0.0, 0.0]     # peso, frente, subida
var _arms := [[0.0, 0.0, 0.0, 14.0, 40.0, 0.0], [0.0, 0.0, 0.0, 14.0, 40.0, 0.0]]
var _ids := {}
var _steady := 0.0
var _pitch := [0.0, 0.0]     # pescoço, cabeça


func _find(sk: Skeleton3D) -> void:
	for b: String in ["spine", "chest", "neck", "head", "shoulder.l", "shoulder.r", "upperarm.l", "upperarm.r",
			"lowerarm.l", "lowerarm.r", "hand.l", "hand.r", "upperleg.l", "upperleg.r", "lowerleg.l", "lowerleg.r", "foot.l", "foot.r"]:
		_ids[b] = sk.find_bone(b)


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if _ids.is_empty():
		_find(sk)
	if _ids.values().has(-1):
		return
	var k := 1.0 - exp(-SPEED * delta)
	var known := not split and (ARMS.has(clip) or LEAN.has(clip))
	_drop = lerpf(_drop, float(EASE.get(clip, 0.65)) if known else REACT, k)
	var lean: Array = LEAN.get(clip, [0.0, 0.0]) if not split else [0.0, 0.0]
	for i in 2:
		_lean[i] = lerpf(_lean[i], lean[i], k)
	_square = lerpf(_square, 1.0 if not split and TWIST.has(clip) else 0.0, k)
	_twist = lerpf(_twist, float(TWIST.get(clip, 0.0)), k)
	var girdle: Array = GIRDLE.get(clip, []) if not split and not air else []
	_girdle[0] = lerpf(_girdle[0], 0.0 if girdle.is_empty() else 1.0, k)
	for j in girdle.size():
		_girdle[j + 1] = lerpf(_girdle[j + 1], girdle[j], k)
	var step := [_thigh(sk, "l"), _thigh(sk, "r")]
	if air and _air < 0.02:
		_lead = 0 if float(step[0]) >= float(step[1]) else 1
	_air = lerpf(_air, 1.0 if air else 0.0, 1.0 - exp(-(AIR_IN if air else AIR_OUT) * delta))
	for i in 2:
		_reach(sk, i, 0.0)     # o peito se alinha com os ombros soltos, sem o vício do clipe
	_torso(sk, step)
	_steady = lerpf(_steady, float(STEADY.get(clip, 0.0)) if not split and not air else 0.0, k)
	_steady_head(sk, delta)
	for i in 2:
		_reach(sk, i, (float(step[1 - i]) - float(step[i])) * 0.5)
		_shoulder(sk, i)
		_arm(sk, i, step[1 - i], k)
	if _air > 0.01:
		for i in 2:
			_air_leg(sk, i)
			var row: Array = AIR_BACK if i == _lead else AIR_FRONT
			_pose_arm(sk, i, _phase(row[0]), _phase(row[1]), _phase(row[2]), INWARD_DUAL if dual else INWARD, _air)


## Onde a coxa está na passada: -1 atrás, 1 na frente.
func _thigh(sk: Skeleton3D, s: String) -> float:
	var d := _at(sk, "lowerleg." + s).origin - _at(sk, "upperleg." + s).origin
	return tanh((rad_to_deg(atan2(d.z, -d.y)) - THIGH_MID) / THIGH_AMP)


## Valor entre subindo, alto e caindo.
func _phase(row: Array) -> float:
	return lerpf(row[1], row[0], smoothstep(0.0, 1.0, rise)) if rise >= 0.0 else lerpf(row[1], row[2], smoothstep(0.0, 1.0, -rise))


func _air_leg(sk: Skeleton3D, i: int) -> void:
	var s: String = ["l", "r"][i]
	var pose: Dictionary = AIR_LEAD if i == _lead else AIR_TRAIL
	var thigh := _phase(pose["thigh"])
	var shin := thigh - _phase(pose["knee"])
	for row: Array in [["upperleg.", -thigh], ["lowerleg.", -shin], ["foot.", -shin * 0.6 + _phase(pose["toe"])]]:
		var bone: String = row[0] + s
		var want := Basis(Vector3.RIGHT, deg_to_rad(row[1])) * sk.get_bone_global_rest(_ids[bone]).basis
		_set_global(sk, bone, _mix(_at(sk, bone).basis, want, _air))


func _torso(sk: Skeleton3D, step: Array) -> void:
	if _square < 0.01 and _air < 0.01 and absf(_lean[0]) + absf(_lean[1]) < 0.05:
		return
	var neck := _at(sk, "neck").basis
	var line := _at(sk, "upperarm.l").origin - _at(sk, "upperarm.r").origin
	var want := deg_to_rad(_twist) * (float(step[0]) - float(step[1])) * 0.5
	var yaw := wrapf(want - atan2(-line.z, line.x), -PI, PI) * _square
	_set_global(sk, "spine", Basis(Vector3.UP, yaw * 0.45) * Basis(Vector3.RIGHT, deg_to_rad(_lean[0] + _phase(AIR_LEAN) * _air)) * _at(sk, "spine").basis)
	_set_global(sk, "chest", Basis(Vector3.UP, yaw * 0.55) * Basis(Vector3.RIGHT, deg_to_rad(_lean[1])) * _at(sk, "chest").basis)
	_set_global(sk, "neck", neck)      # o rosto continua para onde olhava


## O tronco fica em pé sobre o meio do corpo, e o rosto olha reto para a frente.
func _steady_head(sk: Skeleton3D, delta: float) -> void:
	var names := ["neck", "head"]
	var bases := [_at(sk, "neck").basis, _at(sk, "head").basis]
	for i in 2:
		var face: Vector3 = (bases[i] as Basis) * (sk.get_bone_global_rest(_ids[names[i]]).basis.inverse() * Vector3.BACK)
		var pitch := asin(clampf(-face.normalized().y, -1.0, 1.0))
		_pitch[i] = pitch if _steady < 0.02 else lerpf(_pitch[i], pitch, 1.0 - exp(-NOD_PACE * delta))
	if _steady < 0.01:
		return
	var from := _at(sk, "spine").origin
	var line := _at(sk, "neck").origin - from
	var tilt := (atan2(line.x, line.y) + asin(clampf((from.x - shift) / maxf(line.length(), 0.01), -0.5, 0.5))) * _steady
	_set_global(sk, "spine", Basis(Vector3.BACK, tilt) * _at(sk, "spine").basis)
	for i in 2:
		var want := Basis(Vector3.RIGHT, _pitch[i]) * sk.get_bone_global_rest(_ids[names[i]]).basis
		_set_global(sk, names[i], _mix(bases[i], want, _steady))


## Clavícula para a frente (swing 1) ou para trás (-1), medida no peito; o braço guarda a direção.
func _reach(sk: Skeleton3D, i: int, swing: float) -> void:
	if _girdle[0] < 0.01:
		return
	var s: String = ["l", "r"][i]
	var sg := 1.0 if i == 0 else -1.0
	var chest := _at(sk, "chest").basis * sk.get_bone_global_rest(_ids["chest"]).basis.inverse()
	var now := chest.inverse() * (_at(sk, "upperarm." + s).origin - _at(sk, "shoulder." + s).origin)
	var base := sk.get_bone_global_rest(_ids["upperarm." + s]).origin - sk.get_bone_global_rest(_ids["shoulder." + s]).origin
	var want := atan2(base.z, base.x * sg) + deg_to_rad(GIRDLE_REST + float(_girdle[1]) * swing)
	var yaw := (want - atan2(now.z, now.x * sg)) * float(_girdle[0])
	var lift := deg_to_rad(float(_girdle[2]) * maxf(swing, 0.0)) * float(_girdle[0])
	var turn := chest * Basis(Vector3.BACK, lift * sg) * Basis(Vector3.UP, -yaw * sg) * chest.inverse()
	var arm := _at(sk, "upperarm." + s).basis
	_set_global(sk, "shoulder." + s, turn * _at(sk, "shoulder." + s).basis)
	_set_global(sk, "upperarm." + s, arm)


## Só a clavícula desce: o braço guarda a direção que tinha.
func _shoulder(sk: Skeleton3D, i: int) -> void:
	var s: String = ["l", "r"][i]
	var arm := _at(sk, "upperarm." + s).basis
	var down := deg_to_rad(DROP) * _drop * (-1.0 if i == 0 else 1.0)
	_set_global(sk, "shoulder." + s, Basis(Vector3.BACK, down) * _at(sk, "shoulder." + s).basis)
	_set_global(sk, "upperarm." + s, arm)


func _arm(sk: Skeleton3D, i: int, step: float, k: float) -> void:
	var s: String = ["l", "r"][i]
	var now: Array = _arms[i]
	var want: Array = (ARMS[clip] as Dictionary)[s] if ARMS.has(clip) and not split else []
	if want.is_empty():
		now[0] = lerpf(now[0], 0.0, k)
	elif float(now[0]) < 0.02:     # entrando: a pose já nasce certa, só o peso cresce
		for j in range(1, now.size()):
			now[j] = want[j]
		now[0] = lerpf(now[0], want[0], k)
	else:
		for j in now.size():
			now[j] = lerpf(now[j], want[j], k)
	var weight: float = now[0]
	if weight < 0.01:
		return
	var open_now := float(now[3]) + maxf(-step, 0.0) * 4.0
	var inward_now := INWARD_DUAL if dual else INWARD + maxf(step, 0.0) * 3.0
	_pose_arm(sk, i, float(now[1]) + float(now[2]) * step, open_now, float(now[4]) + float(now[5]) * step, inward_now, weight)


## Braço no plano do passo (balanço), aberto para fora; o antebraço dobra à frente mantendo a folga lateral.
func _pose_arm(sk: Skeleton3D, i: int, swing_deg: float, open_deg: float, bend_deg: float, inward_deg: float, weight: float) -> void:
	var s: String = ["l", "r"][i]
	var sg := 1.0 if i == 0 else -1.0
	var up := _at(sk, "upperarm." + s)
	var low := _at(sk, "lowerarm." + s)
	var old_up := (low.origin - up.origin).normalized()
	var old_low := (_at(sk, "hand." + s).origin - low.origin).normalized()
	var old_hinge := old_up.cross(old_low)
	if old_hinge.length() < 0.05:
		old_hinge = Vector3.LEFT
	old_hinge = old_hinge.normalized()
	var swing := deg_to_rad(swing_deg)
	var open := deg_to_rad(open_deg)
	var bend := deg_to_rad(bend_deg)
	var inward := deg_to_rad(inward_deg) * clampf(bend, 0.0, 1.0)
	var new_up := Basis(Vector3.BACK, open * sg) * (Basis(Vector3.RIGHT, -swing) * Vector3.DOWN)
	var new_low := Basis(Vector3.UP, -inward * sg) * (Basis(Vector3.RIGHT, -(swing + bend)) * Vector3.DOWN)
	var new_hinge := new_up.cross(new_low).normalized()
	var up_turn := _frame(new_up, new_hinge) * _frame(old_up, old_hinge).inverse()
	var low_turn := _frame(new_low, new_hinge) * _frame(old_low, old_hinge).inverse()
	var up_basis := _mix(up.basis, up_turn * up.basis, weight)
	var low_basis := _mix(low.basis, low_turn * low.basis, weight)
	_set_global(sk, "upperarm." + s, up_basis)
	_set_global(sk, "lowerarm." + s, low_basis)


static func _frame(dir: Vector3, hinge: Vector3) -> Basis:
	return Basis(hinge, dir, hinge.cross(dir))


static func _mix(a: Basis, b: Basis, weight: float) -> Basis:
	return Basis(a.get_rotation_quaternion().slerp(b.get_rotation_quaternion(), weight))


func _at(sk: Skeleton3D, bone: String) -> Transform3D:
	return sk.get_bone_global_pose(_ids[bone])


func _set_global(sk: Skeleton3D, bone: String, basis: Basis) -> void:
	var i: int = _ids[bone]
	var parent := sk.get_bone_global_pose(sk.get_bone_parent(i)).basis
	sk.set_bone_pose_rotation(i, (parent.inverse() * basis).orthonormalized().get_rotation_quaternion())

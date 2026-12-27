extends SkeletonModifier3D
## Embalo do herói: o corpo tem peso. Arranca inclinado para a frente, freia jogando o tronco
## para trás, deita para dentro da curva e afunda um pouco ao cair no chão.
## Também diz às pernas (leg_plant.gd) para que lado o corpo anda: atacando para um lado e
## correndo para outro, o quadril e os pés vão para onde ele anda, e o tronco fica na mira.
## Roda depois do Porte. O rosto continua reto: a cabeça não balança para os lados.
const LAG := 5.5              # quão depressa o corpo alcança a velocidade nova (1/s)
const GAIN := 4.3             # graus de inclinação por m/s de diferença
const MOST := 23.0            # inclinação máxima, em graus
const STIFF := 150.0          # mola da inclinação: passa um pouco do ponto e volta
const DAMP := 15.5
const HIP := 0.42             # altura em que o quadril acompanha a inclinação (m)
const HEAD_LEVEL := 0.85      # quanto a cabeça ignora a inclinação
const WAY_SPEED := 15.0       # quão depressa as pernas viram para o lado do passo
const TO_BACK := 112.0        # passando deste ângulo ele recua, em vez de virar as pernas
const TO_FRONT := 82.0        # e só volta a andar de frente abaixo deste
const DIP_STIFF := 210.0
const DIP_DAMP := 21.0
const BRACE := 0.075          # quanto agacha juntando força para um poder (m)
const RECOIL := 130.0         # tranco do corpo para trás quando o poder sai (graus/s)

var way := 0.0                # para onde as pernas apontam, a partir da frente (rad; + = esquerda)
var back := false             # andando de costas: o clipe das pernas toca ao contrário
var shift := Vector3.ZERO     # quanto o quadril sai do lugar (espaço do esqueleto)
var dip := 0.0                # quanto o corpo afunda (m)
var weight := 1.0             # num poder de corpo inteiro o clipe manda
var _slow := Vector3.ZERO
var _lean := Vector3.ZERO     # x = esquerda, z = frente, em graus
var _speed := Vector3.ZERO
var _dip_speed := 0.0
var _brace := 0.0             # quanto falta para soltar o poder
var _brace_time := 0.3
var _weight := 0.0
var _ids := PackedInt32Array()


## Uma vez por quadro, antes das pernas. forward/side: direção do passo em relação à frente.
func feel(speed: float, forward: float, side: float, turn: Basis, on_ground: bool, delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.05)
	if dt <= 0.0:
		return
	var local := Vector3(-side, 0.0, forward) * speed
	var now := turn * local
	_slow = _slow.lerp(now, 1.0 - exp(-LAG * dt))
	var pull := turn.inverse() * (now - _slow) * GAIN
	pull.y = 0.0
	if pull.z < 0.0:
		pull.z *= 0.8             # freando joga menos do que arrancando
	pull.x *= 0.72                # na curva deita menos: a cabeça não pode balançar para os lados
	pull = pull.limit_length(MOST)
	_speed += ((pull - _lean) * STIFF - _speed * DAMP) * dt
	_lean += _speed * dt
	var low := 0.0
	if _brace > 0.0:      # junta força agachando; ao soltar, a mola estica o corpo
		_brace -= dt
		low = BRACE * smoothstep(0.0, 0.6, 1.0 - _brace / _brace_time)
		if _brace <= 0.0:
			_speed.z -= RECOIL
	_dip_speed += ((low - dip) * DIP_STIFF - _dip_speed * DIP_DAMP) * dt
	dip = clampf(dip + _dip_speed * dt, -0.02, 0.2)
	_weight = lerpf(_weight, weight, 1.0 - exp(-12.0 * dt))
	var tilt := _lean * _weight * (PI / 180.0)
	shift = Vector3(sin(tilt.x), 0.0, sin(tilt.z) * 0.7) * HIP
	var goal := 0.0
	if on_ground and speed > 0.35:
		goal = atan2(-side, forward)
		if absf(goal) > deg_to_rad(TO_FRONT if back else TO_BACK):
			back = true
			goal = wrapf(goal + PI, -PI, PI)
		else:
			back = false
	elif speed <= 0.35:
		back = false
	way = lerpf(way, goal, 1.0 - exp(-WAY_SPEED * dt))


## Vai soltar um poder daqui a `seconds`.
func brace(seconds: float) -> void:
	_brace_time = maxf(seconds, 0.08)
	_brace = _brace_time


## Pancada no chão: velocidade da queda em m/s.
func land(fall: float) -> void:
	_dip_speed += clampf(fall, 0.0, 12.0) * 0.36


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if _ids.is_empty():
		for b: String in ["spine", "chest", "neck", "head"]:
			_ids.append(sk.find_bone(b))
	if _ids.has(-1):
		return
	var tilt := _lean * _weight
	var size := tilt.length()
	if size < 0.05:
		return
	var axis := Vector3.UP.cross(tilt / size).normalized()
	var neck := sk.get_bone_global_pose(_ids[2]).basis
	var head := sk.get_bone_global_pose(_ids[3]).basis
	for i in 2:
		_turn(sk, _ids[i], Basis(axis, deg_to_rad(size * 0.5)) * sk.get_bone_global_pose(_ids[i]).basis)
	var free := Basis(axis, deg_to_rad(size * (1.0 - HEAD_LEVEL)))
	_turn(sk, _ids[2], free * neck)
	_turn(sk, _ids[3], free * head)


func _turn(sk: Skeleton3D, bone: int, basis: Basis) -> void:
	var up := sk.get_bone_global_pose(sk.get_bone_parent(bone)).basis
	sk.set_bone_pose_rotation(bone, (up.inverse() * basis).orthonormalized().get_rotation_quaternion())

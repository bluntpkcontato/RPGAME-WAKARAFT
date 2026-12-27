extends SkeletonModifier3D
## Patas do dragão cravadas no chão. Cada uma fica presa a um ponto do mundo, o joelho dobra para
## alcançá-lo e ela só sai dali no próximo passo. Vale andando, correndo, recuando, virando parado e
## em ladeira. O clipe continua mandando no tronco, nas asas e na cauda, e diz a hora de cada passo.
## Só aparência; quem chama é mob_model_visual.gd.

## [osso de cima, de baixo, pata, fase do andar, fase da corrida]; fases de dragon_rig.py
const LEGS := [
	["armFL", "foreFL", "footFL", 0.23, 0.0], ["armFR", "foreFR", "footFR", 0.73, 0.11],
	["thighL", "shinL", "footBL", 0.0, 0.48], ["thighR", "shinR", "footBR", 0.5, 0.59],
]
const WALK_AIR := 0.28       # parte do ciclo com a pata no ar
const RUN_AIR := 0.56
const LIFT_WALK := 0.42      # m
const LIFT_RUN := 0.72
const DRIFT := 0.34          # m: parado, só dá o passo se a pata ficou longe do lugar dela
const LOST := 2.6            # m: teletransporte ou volta de fora da tela, recomeça
const SETTLE_TIME := 0.36

signal touched(at: Vector3, running: bool)

var wanted := 1.0            # 1 = patas cravadas; 0 = o clipe manda (bote, mergulho, voo)
var weight := 0.0
var sink := 0.0              # m que o corpo baixa para a perna de apoio alcançar o chão
var _short := 0.0
var _legs: Array[Dictionary] = []
var _root := Transform3D.IDENTITY
var _root_v := Vector3.ZERO
var _root_w := 0.0
var _fresh := true


func setup(skeleton: Skeleton3D) -> bool:
	for spec: Array in LEGS:
		var bones := [skeleton.find_bone(spec[0]), skeleton.find_bone(spec[1]), skeleton.find_bone(spec[2])]
		if bones.has(-1):
			return false
		var hip := skeleton.get_bone_global_rest(bones[0]).origin
		var knee := skeleton.get_bone_global_rest(bones[1]).origin
		var foot := skeleton.get_bone_global_rest(bones[2])
		var line := (foot.origin - hip).normalized()
		_legs.append({"bones": bones, "home": foot.origin, "turn": foot.basis.orthonormalized(),
			"pole": ((knee - hip) - line * (knee - hip).dot(line)).normalized(),
			"walk": spec[3], "run": spec[4], "at": Vector3.ZERO, "from": Vector3.ZERO, "air": -1.0, "solo": false, "lift": 0.0})
	return true


func forget() -> void:
	_fresh = true


## `body` = transform do modelo no mundo, sem tombo nem inclinação. `clip` e `phase` dizem o ciclo; `way` -1 = recuando.
func step(delta: float, body: Transform3D, clip: String, phase: float, rate: float, way: float) -> void:
	weight = move_toward(weight, wanted, delta * (7.0 if wanted > weight else 12.0))
	if _fresh or body.origin.distance_to(_root.origin) > LOST:
		_fresh = false
		_root = body
		_root_v = Vector3.ZERO
		_root_w = 0.0
		for leg in _legs:
			leg.at = _ground(body * (leg.home as Vector3))
			leg.air = -1.0
			leg.lift = 0.0
			leg.solo = false
		return
	sink = lerpf(sink, clampf(_short + sink * 0.98, 0.0, 0.5) * wanted, 1.0 - exp(-delta * (16.0 if _short > 0.0 else 4.0)))
	var dt := maxf(delta, 0.0001)
	var ease := 1.0 - exp(-delta * 14.0)
	_root_v = _root_v.lerp((body.origin - _root.origin) / dt, ease)
	_root_w = lerpf(_root_w, angle_difference(_root.basis.get_euler().y, body.basis.get_euler().y) / dt, ease)
	_root = body
	if wanted < 0.5:      # o clipe está com as patas: elas voltam para casa junto do corpo
		for leg in _legs:
			leg.at = _ground(body * (leg.home as Vector3))
			leg.air = -1.0
			leg.lift = 0.0
			leg.solo = false
		return
	var running := clip == "run"
	var moving := running or clip == "walk"
	var air := RUN_AIR if running else WALK_AIR
	var cycle := 1.0 / maxf(absf(rate), 0.05)
	for i in _legs.size():
		var leg := _legs[i]
		var home := _ground(body * (leg.home as Vector3))
		if moving and not leg.solo:
			var p := fposmod(phase + float(leg["run" if running else "walk"]), 1.0)
			# no andar a pata voa no começo do ciclo dela; na corrida, no fim
			var u := (p - (1.0 - air)) / air if running else p / air
			u = u if way > 0.0 else 1.0 - u
			if u >= 0.0 and u < 1.0:
				if leg.air < 0.0:
					leg.from = leg.at
				leg.air = maxf(leg.air, u) if leg.air >= 0.0 else u
			elif leg.air >= 0.0:
				_land(leg, running)
				continue
			if leg.air < 0.0:
				continue
			# pousa à frente do lugar dela, para o corpo passar por cima durante o apoio
			var arm := home - body.origin
			var pace := _root_v + Vector3(_root_w * arm.z, 0.0, -_root_w * arm.x)
			var lead := cycle * (1.0 - air) * 0.5 + (1.0 - float(leg.air)) * air * cycle
			var goal := _ground(home + (pace * lead).limit_length(1.7))
			_swing(leg, goal, LIFT_RUN if running else LIFT_WALK)
		else:
			# parou: termina o passo e ajeita uma pata de cada vez
			if leg.air < 0.0 and _flat(leg.at - home) > DRIFT and not _legs.any(func(o: Dictionary) -> bool: return o.air >= 0.0):
				leg.air = 0.0
				leg.from = leg.at
				leg.solo = true
			if leg.air >= 0.0:
				leg.air += delta / SETTLE_TIME
				if leg.air >= 1.0:
					leg.at = home
					_land(leg, false)
				else:
					_swing(leg, home, LIFT_WALK * 0.7)


func _swing(leg: Dictionary, goal: Vector3, height: float) -> void:
	var u := clampf(leg.air, 0.0, 1.0)
	leg.at = (leg.from as Vector3).lerp(goal, smoothstep(0.0, 1.0, u))
	leg.lift = height * pow(sin(u * PI), 0.85)


func _land(leg: Dictionary, running: bool) -> void:
	leg.air = -1.0
	leg.lift = 0.0
	leg.solo = false
	leg.at = _ground(leg.at)
	if weight > 0.5:
		touched.emit(leg.at, running)


## Pontos cravados agora (para os testes): pata no chão -> posição.
func planted() -> Dictionary:
	var out := {}
	for leg in _legs:
		if leg.air < 0.0 and weight > 0.99:
			out[leg.bones[2]] = leg.at
	return out


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


static func _ground(at: Vector3) -> Vector3:
	at.y = WorldTerrain.height_at(at.x, at.z)
	return at


func _process_modification_with_delta(_delta: float) -> void:
	var s := get_skeleton()
	if s == null or weight < 0.01 or _fresh:
		return
	var into := s.global_transform.affine_inverse()
	var tall := s.global_basis.get_scale().y
	var level := into.basis.orthonormalized() * _root.basis.orthonormalized()
	_short = 0.0
	for leg in _legs:
		var bones: Array = leg.bones
		var up_pose := s.get_bone_global_pose(bones[0])
		var low_pose := s.get_bone_global_pose(bones[1])
		var foot_pose := s.get_bone_global_pose(bones[2])
		var hip := up_pose.origin
		var knee := low_pose.origin
		var foot := foot_pose.origin
		var goal: Vector3 = into * ((leg.at as Vector3) + Vector3.UP * (float(leg.lift) + (leg.home as Vector3).y * tall))
		goal = foot.lerp(goal, weight)
		var a := hip.distance_to(knee)
		var b := knee.distance_to(foot)
		var line := goal - hip
		var far := clampf(line.length(), absf(a - b) + 0.02, (a + b) * 0.992)
		if leg.air < 0.0 and line.length() > (a + b) * 0.985:      # quanto o quadril teria de descer
			var side := Vector2(line.x, line.z).length()
			_short = maxf(_short, (absf(line.y) - sqrt(maxf(0.0, pow((a + b) * 0.985, 2.0) - side * side))) * tall * weight)
		line = line.normalized()
		goal = hip + line * far
		var pole: Vector3 = level * (leg.pole as Vector3)
		pole = (pole - line * pole.dot(line)).normalized()
		var along := (a * a + far * far - b * b) / (2.0 * a * far)
		var bent := hip + line * a * along + pole * a * sqrt(maxf(0.0, 1.0 - along * along))
		var aimed := knee.lerp(bent, weight)
		var first := Basis(Quaternion((knee - hip).normalized(), (aimed - hip).normalized()))
		var second := Basis(Quaternion((first * (foot - knee)).normalized(), (goal - aimed).normalized())) * first
		var up_basis := first * up_pose.basis.orthonormalized()
		var low_basis := second * low_pose.basis.orthonormalized()
		# pata chata no chão; no ar, a ponta cai
		var toe := Basis(level.x.normalized(), 0.75 * sin(clampf(leg.air, 0.0, 1.0) * PI) if leg.air >= 0.0 else 0.0)
		var flat := toe * level * (leg.turn as Basis)
		var foot_basis := Basis(foot_pose.basis.get_rotation_quaternion().slerp(flat.get_rotation_quaternion(), weight))
		var parent := s.get_bone_parent(bones[0])
		var above := s.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
		s.set_bone_pose_rotation(bones[0], (above.inverse() * up_basis).get_rotation_quaternion())
		s.set_bone_pose_rotation(bones[1], (up_basis.inverse() * low_basis).get_rotation_quaternion())
		s.set_bone_pose_rotation(bones[2], (low_basis.inverse() * foot_basis).get_rotation_quaternion())

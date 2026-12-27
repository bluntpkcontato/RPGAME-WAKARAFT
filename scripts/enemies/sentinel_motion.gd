extends RefCounted
## Movimento da Sentinela (golem das runas, montado em peças por enemy_models.gd).
## Os pés ficam cravados no chão e dão passos de verdade; o corpo cai em cima de cada pisada e
## peito, braços, cotovelos e cabeça chegam depois, cada um com a sua mola. Só aparência.

const THIGH := 0.52
const SHIN := 0.48
const ANKLE := 0.15          # do chão ao tornozelo
const HIP := Vector3(0.39, 0.0, 0.03)
const REST := {"lean": 0.0, "twist": 0.0, "roll": 0.0, "drop": 0.0, "push": 0.0, "head": 0.0, "jaw": 0.0,
	"ax0": 0.08, "ax1": 0.08, "az0": -0.16, "az1": 0.16, "el0": 0.3, "el1": 0.3, "fz0": 0.0, "fz1": 0.0, "wide": 0.0}
## Preparo e golpe de cada forma. ax = braço para a frente/cima, az = para o lado (0 = esquerdo),
## el = cotovelo, fz = pé para a frente, lean > 0 = arqueia para trás.
const LOAD := {
	"circle": {"lean": 0.34, "drop": -0.1, "ax0": 2.75, "ax1": 2.75, "az0": 0.12, "az1": -0.12, "el0": 0.75, "el1": 0.75, "head": 0.28, "jaw": 0.45, "wide": 0.1, "push": 0.1},
	"cone": {"twist": -0.78, "lean": 0.08, "drop": -0.14, "roll": -0.1, "ax0": 0.7, "ax1": -0.35, "az0": -0.1, "az1": 1.35, "el0": 0.9, "el1": 0.55, "head": 0.05, "jaw": 0.25, "fz1": -0.3, "fz0": 0.1, "wide": 0.08},
	"line": {"twist": -0.5, "lean": 0.12, "drop": -0.24, "ax0": 0.85, "ax1": -0.95, "az0": -0.2, "az1": 0.35, "el0": 0.8, "el1": 1.5, "head": -0.1, "jaw": 0.3, "fz1": -0.35, "fz0": 0.15, "push": 0.12},
}
const BLOW := {
	"circle": {"lean": -0.52, "drop": -0.42, "ax0": 0.95, "ax1": 0.95, "az0": 0.05, "az1": -0.05, "el0": 0.12, "el1": 0.12, "head": 0.2, "jaw": 0.55, "wide": 0.1, "push": -0.22},
	"cone": {"twist": 0.85, "lean": -0.18, "drop": -0.2, "roll": 0.12, "ax0": -0.3, "ax1": 1.25, "az0": -0.55, "az1": -0.45, "el0": 0.5, "el1": 0.35, "head": 0.05, "jaw": 0.5, "fz1": 0.25, "fz0": -0.1, "wide": 0.08, "push": -0.14},
	"line": {"twist": 0.42, "lean": -0.46, "drop": -0.4, "ax0": -0.35, "ax1": 1.3, "az0": -0.4, "az1": 0.0, "el0": 0.6, "el1": 0.05, "head": 0.25, "jaw": 0.5, "fz1": 0.45, "fz0": -0.15, "push": -0.3},
}
const SPENT := {"lean": -0.24, "drop": -0.16, "ax0": 0.34, "ax1": 0.34, "az0": -0.08, "az1": 0.08, "el0": 0.22, "el1": 0.22, "head": -0.3, "jaw": 0.12, "wide": 0.04}
const ROAR := {"lean": 0.4, "drop": -0.12, "ax0": 0.5, "ax1": 0.5, "az0": -1.15, "az1": 1.15, "el0": 1.0, "el1": 1.0, "head": 0.42, "jaw": 0.7, "wide": 0.14}
## Molas: voltas por segundo e quanto freiam. Quem está mais longe do quadril é mais mole.
const SPRING := {"lean": [2.6, 0.62], "twist": [2.4, 0.66], "roll": [2.0, 0.55], "drop": [3.0, 0.5], "push": [2.4, 0.7], "side": [1.7, 0.75], "head": [2.0, 0.5], "gaze": [1.5, 0.8], "jaw": [4.0, 0.6],
	"ax0": [1.9, 0.55], "ax1": [1.9, 0.55], "az0": [1.8, 0.6], "az1": [1.8, 0.6], "el0": [1.5, 0.5], "el1": [1.5, 0.5]}

signal stepped(at: Vector3, power: float)

var _root: Node3D
var _model: Dictionary
var _x := {}
var _v := {}
var _feet: Array[Dictionary] = []
var _yaw := INF
var _vel := Vector3.ZERO
var _was := Vector3.INF
var _clock := randf() * 10.0
var _gaze := 0.0
var _gaze_next := 0.0


func _init(root: Node3D, model: Dictionary) -> void:
	_root = root
	_model = model
	for key: String in SPRING:
		_x[key] = float(REST.get(key, 0.0))
		_v[key] = 0.0


static func _mix(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var out := {}
	for key: String in REST:
		out[key] = lerpf(float(a.get(key, REST[key])), float(b.get(key, REST[key])), k)
	return out


func update(delta: float, state: String, shape: String, since: float, windup: float, roar: float) -> void:
	if delta <= 0.0 or not _root.is_inside_tree():
		return
	_clock += delta
	var body := _root.get_parent() as Node3D
	var here := body.global_position
	if _was == Vector3.INF or _was.distance_to(here) > 3.0:
		_was = here
		_feet.clear()
	_vel = _vel.lerp((here - _was) * Vector3(1, 0, 1) / delta, 1.0 - exp(-delta * 9.0))
	_was = here
	var facing := body.global_rotation.y
	_yaw = facing if _yaw == INF else lerp_angle(_yaw, facing, 1.0 - exp(-delta * (5.5 if state == "chase" else 11.0)))
	var speed := _vel.length()

	# --- Que pose o corpo quer ---
	if not LOAD.has(shape):
		shape = "line"
	var pose := REST
	var fast := 1.0
	match state:
		"windup":
			var u := clampf(since / maxf(windup, 0.1), 0.0, 1.0)
			# junta força devagar, segura no alto e solta um instante antes do impacto
			pose = _mix(REST, LOAD[shape], 1.0 - pow(1.0 - clampf(u / 0.72, 0.0, 1.0), 2.4))
			var loose := clampf((u - 0.9) / 0.1, 0.0, 1.0)
			pose = _mix(pose, BLOW[shape], loose * loose)
			fast = lerpf(1.6, 5.0, loose)
			if u > 0.6:
				pose["roll"] += sin(_clock * 52.0) * 0.02 * u
		"strike", "recover", "lunge":
			if state != "recover" and since < 0.36:
				pose = BLOW[shape]
				fast = 4.2 if since < 0.12 else 1.6
			else:
				pose = _mix(BLOW[shape] if state != "recover" else SPENT, SPENT, smoothstep(0.36, 0.75, since))
				pose["drop"] += sin(_clock * 3.4) * 0.03
				fast = 0.8
	if roar > 0.0:
		pose = _mix(REST, ROAR, sin(clampf(roar, 0.0, 1.0) * PI))
		pose["roll"] += sin(_clock * 58.0) * 0.03
		fast = 1.8
	pose = _mix(pose, pose, 0.0)      # cópia completa: as constantes não mudam

	# --- Passos: um pé por vez, o outro segura o corpo ---
	_walk(delta, here, speed, pose, state)
	var up := -1
	for i in _feet.size():
		if float(_feet[i]["t"]) < 1.0:
			up = i
	var going := clampf(speed / 2.4, 0.0, 1.2) if state == "chase" else 0.0
	var side := 0.0
	if up >= 0:
		side = 1.0 if up == 0 else -1.0       # o peso vai para o pé que ficou
		var t := float(_feet[up]["t"])
		pose["roll"] += -side * 0.075 * maxf(going, 0.4)
		pose["twist"] += side * lerpf(0.13, -0.13, t) * going
		pose["ax%d" % up] += lerpf(0.42, -0.5, t) * going
		pose["ax%d" % (1 - up)] += lerpf(-0.5, 0.42, t) * going
		pose["el%d" % (1 - up)] += 0.3 * going * t
	pose["lean"] -= 0.1 * going
	pose["drop"] -= 0.1 + 0.05 * going
	var breath := sin(_clock * 1.5) * (1.0 - minf(going, 1.0))
	pose["drop"] += breath * 0.02
	pose["lean"] += breath * 0.018
	pose["az0"] -= breath * 0.03
	pose["az1"] += breath * 0.03
	pose["side"] = side * 0.1 * maxf(going, 0.5)
	_look(delta, here, state)
	pose["gaze"] = _gaze

	# --- Molas ---
	var left := minf(delta, 0.1)
	while left > 0.0:
		var dt := minf(left, 0.008)
		left -= dt
		for key: String in SPRING:
			var w: float = TAU * float(SPRING[key][0]) * (fast if key not in ["side", "gaze"] else 1.0)
			_v[key] += ((float(pose[key]) - _x[key]) * w * w - 2.0 * float(SPRING[key][1]) * w * _v[key]) * dt
			_x[key] += _v[key] * dt
	_apply(facing)


func _home(i: int, here: Vector3, pose: Dictionary) -> Vector3:
	var s := -1.0 if i == 0 else 1.0
	return here + Basis(Vector3.UP, _yaw) * Vector3(s * (0.44 + float(pose["wide"])), 0.0, 0.03 - float(pose["fz%d" % i]))


func _floor(at: Vector3, here: Vector3) -> Vector3:
	at.y = here.y + clampf(WorldTerrain.height_at(at.x, at.z) - WorldTerrain.height_at(here.x, here.z), -0.35, 0.35)
	return at


func _walk(delta: float, here: Vector3, speed: float, pose: Dictionary, state: String) -> void:
	if _feet.is_empty():
		for i in 2:
			var at := _floor(_home(i, here, pose), here)
			_feet.append({"at": at, "from": at, "to": at, "t": 1.0, "yaw": _yaw, "yaw0": _yaw, "long": 0.4, "lift": 0.0})
	var moving := speed > 0.35 and state == "chase"
	var pace := clampf(0.60 - 0.08 * speed, 0.3, 0.5) if moving else 0.3
	var busy := false
	for i in 2:
		var foot := _feet[i]
		if float(foot["t"]) >= 1.0:
			continue
		foot["t"] = minf(float(foot["t"]) + delta / float(foot["long"]), 1.0)
		var t := float(foot["t"])
		var ahead := _vel * (float(foot["long"]) * ((1.0 - t) + 0.5)) if moving else Vector3.ZERO
		foot["to"] = _floor(_home(i, here, pose) + ahead, here)
		foot["at"] = (foot["from"] as Vector3).lerp(foot["to"], smoothstep(0.0, 1.0, t))
		foot["yaw"] = lerp_angle(float(foot["yaw0"]), _yaw, t)
		foot["lift"] = sin(PI * pow(t, 0.8)) * (0.14 + 0.05 * minf(speed, 3.5))
		if t >= 1.0:
			foot["lift"] = 0.0
			var power := clampf(0.35 + speed * 0.25, 0.35, 1.2)
			_v["drop"] -= 0.95 * power       # o corpo cai em cima da pisada
			_v["head"] -= 0.8 * power
			_v["jaw"] += 0.5 * power
			stepped.emit(foot["at"], power)
		else:
			busy = true
	if busy:
		return
	var pick := -1
	var worst := 0.34 if moving else 0.13
	for i in 2:
		var gap := (_home(i, here, pose) - (_feet[i]["at"] as Vector3)) * Vector3(1, 0, 1)
		var need := gap.dot(_vel.normalized()) + 0.34 if moving else gap.length()
		need += absf(angle_difference(float(_feet[i]["yaw"]), _yaw)) * 0.3
		if need > worst:
			worst = need
			pick = i
	if pick >= 0:
		var foot := _feet[pick]
		foot["from"] = foot["at"]
		foot["yaw0"] = foot["yaw"]
		foot["t"] = 0.0
		foot["long"] = pace


## A cabeça acompanha o herói mais perto; atrás das costas ela desiste.
func _look(delta: float, here: Vector3, state: String) -> void:
	_gaze_next -= delta
	if _gaze_next > 0.0:
		return
	_gaze_next = 0.15
	_gaze = 0.0
	var near := 16.0
	for hero: Node3D in _root.get_tree().get_nodes_in_group("players"):
		var to := hero.global_position - here
		if to.length() < near and hero.call("is_alive"):
			near = to.length()
			var off := angle_difference(_yaw, atan2(-to.x, -to.z))
			_gaze = clampf(off, -0.8, 0.8) * (1.0 - smoothstep(1.9, 2.6, absf(off))) * (1.0 if state == "chase" else 0.5)


func _apply(facing: float) -> void:
	var body: Node3D = _model["body"]
	var head: Node3D = _model["head"]
	var base: float = body.get_meta("base_y", body.position.y)
	body.set_meta("base_y", base)
	var turn := angle_difference(facing, _yaw)
	var frame := Basis(Vector3.UP, turn)
	body.rotation = Vector3(_x["lean"], turn + float(_x["twist"]) * 0.8, _x["roll"])
	body.position = frame * Vector3(_x["side"], 0.0, _x["push"]) + Vector3.UP * (base + maxf(float(_x["drop"]), -0.6))
	head.rotation = Vector3(_x["head"], float(_x["gaze"]) - float(_x["twist"]) * 0.6, -float(_x["roll"]) * 0.5)
	(_model["jaw"] as Node3D).rotation.x = maxf(_x["jaw"], 0.0)
	for i in 2:
		var arm: Node3D = _model["arms"][i]
		arm.rotation = Vector3(_x["ax%d" % i], 0.0, _x["az%d" % i])
		(_model["fores"][i] as Node3D).rotation.x = clampf(_x["el%d" % i], 0.0, 2.0)
		_leg(i, body, facing)


## Quadril -> joelho -> tornozelo até o pé cravado. O joelho dobra para a frente.
func _leg(i: int, body: Node3D, facing: float) -> void:
	var s := -1.0 if i == 0 else 1.0
	var foot := _feet[i]
	var to_root := _root.global_transform.affine_inverse()
	var yaw := angle_difference(facing, float(foot["yaw"]))
	var way := Basis(Vector3.UP, yaw)
	var hip := body.transform * Vector3(s * HIP.x, HIP.y, HIP.z)
	var sole := to_root * (foot["at"] as Vector3) + Vector3.UP * float(foot["lift"])
	# atrás do corpo o calcanhar sai primeiro; no ar a ponta sobe para receber o chão
	var behind := (way.inverse() * (sole - hip)).z
	var pitch := -clampf((behind - 0.28) * 1.3, 0.0, 0.6)
	if float(foot["t"]) < 1.0:
		pitch = lerpf(pitch, 0.22, smoothstep(0.35, 0.8, float(foot["t"])) * (1.0 - smoothstep(0.88, 1.0, float(foot["t"]))))
	var ankle := sole + Vector3.UP * (ANKLE + maxf(-pitch, 0.0) * 0.36)
	var line := ankle - hip
	var far := clampf(line.length(), 0.3, THIGH + SHIN - 0.004)
	var down := line.normalized()
	ankle = hip + down * far
	var bend := acos(clampf((THIGH * THIGH + far * far - SHIN * SHIN) / (2.0 * THIGH * far), -1.0, 1.0))
	var ahead := way * Vector3(s * 0.12, 0.0, -1.0)
	ahead = (ahead - down * ahead.dot(down)).normalized()
	var knee := hip + (down * cos(bend) + ahead * sin(bend)) * THIGH
	var side := way * Vector3.RIGHT
	var thigh := Transform3D(_hang((knee - hip).normalized(), side), hip)
	var shin := Transform3D(_hang((ankle - knee).normalized(), side), knee)
	(_model["legs"][i][0] as Node3D).transform = body.transform.affine_inverse() * thigh
	(_model["shins"][i] as Node3D).transform = thigh.affine_inverse() * shin
	(_model["soles"][i] as Node3D).transform = shin.affine_inverse() * Transform3D(way * Basis(Vector3.RIGHT, pitch), ankle)


static func _hang(down: Vector3, side: Vector3) -> Basis:
	var y := -down
	var x := (side - y * side.dot(y)).normalized()
	return Basis(x, y, x.cross(y))

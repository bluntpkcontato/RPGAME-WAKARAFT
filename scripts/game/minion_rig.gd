extends Node3D
## A pose é local. O servidor só precisa indicar a forma e o início do ataque.
## Os GLBs gerados por tools/make_necro_minions.py têm eixos de repouso idênticos.

const MODELS := {
	"warrior": preload("res://assets/creatures/undead/warrior.glb"),
	"mage": preload("res://assets/creatures/undead/mage.glb"),
	"abomination": preload("res://assets/creatures/undead/abomination.glb"),
}
const SIZES := {"warrior": 0.95, "mage": 0.85, "abomination": 1.23}
const STAFF_TIP := Vector3(0.52, 1.85, -0.24) * 0.85
static var _material: ShaderMaterial
static var _ring: PlaneMesh
var _seal: MeshInstance3D
var _skin: MeshInstance3D
var _charge := -1.0

var form: String
var skeleton: Skeleton3D
var _bones := {}
var _phase := 0.0
var _time := 0.0
const MOTION: AnimationLibrary = preload("res://assets/creatures/undead/motion.res")
var _walk: Animation
var _run: Animation
var _idle: Animation
var _action: Animation
var _tracks := {}
var _speed := 0.0
var _stride := 0.0
var _run_weight := 0.0
var _support := 0.0
var _leg_yaw := 0.0
var _reverse := false
var _age := 0.0
var _attack := 1.0
var _hitting := false
var _model: Node3D


static func _prepare() -> void:
	if _material != null:
		return
	_material = ShaderMaterial.new()
	_material.shader = Shader.new()
	_material.shader.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
instance uniform float charge = 0.0;
void fragment() {
	if (!FRONT_FACING) NORMAL = -NORMAL;
	ALBEDO = COLOR.rgb;
	METALLIC = UV.y * 0.52;
	ROUGHNESS = 0.86 - UV.y * 0.49;
	float pulse = 1.5 + 0.25 * sin(TIME * 4.0);
	float rim = pow(1.0 - clamp(dot(NORMAL,VIEW),0.0,1.0), 3.0);
	EMISSION = COLOR.rgb * (0.12 + UV.x * (pulse + charge * 4.0)) + rim * (vec3(0.025, 0.12, 0.11) + charge * vec3(0.13, 1.2, 0.8));
}"""
	_ring = PlaneMesh.new()
	_ring.size = Vector2.ONE * 1.45
	var tint := ShaderMaterial.new()
	tint.shader = preload("res://shaders/necro_seal.gdshader")
	_ring.material = tint


func setup(kind: String, seed_id: int) -> void:
	_prepare()
	form = kind
	name = "Minion_" + kind
	_time = seed_id * 1.73
	_phase = fposmod(_time, 1.0)
	var prefix := "Guard" if form == "warrior" else ""
	_walk = MOTION.get_animation(prefix+"Walk")
	_run = MOTION.get_animation(prefix+"Run")
	_idle = MOTION.get_animation(prefix+"Idle")
	_action = MOTION.get_animation("Cast1" if form == "mage" else "Attack1")
	for track in _walk.get_track_count():
		_tracks[_walk.track_get_path(track).get_subname(0)] = track
	_seal = MeshInstance3D.new()
	_seal.mesh = _ring
	_seal.scale = Vector3.ONE * float(SIZES[kind])
	_seal.position.y = 0.035
	_seal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_seal)
	_model = MODELS[kind].instantiate()
	_model.rotation.y = PI
	_model.scale = _seal.scale
	add_child(_model)
	skeleton = _model.get_node("Skeleton3D")
	for i in skeleton.get_bone_count():
		_bones[skeleton.get_bone_name(i)] = i
	_skin = skeleton.get_node("Undead")
	_skin.material_override = _material
	_skin.extra_cull_margin = 0.75
	advance(0.0, 0.0, false)


func _rotate(bone: StringName, x: float, y := 0.0, z := 0.0) -> void:
	skeleton.set_bone_pose_rotation(_bones[bone], Quaternion.from_euler(Vector3(x,y,z)))


func _gait(bone: StringName, amount := 1.0) -> Quaternion:
	var track: int = _tracks[bone]
	var idle := _idle.rotation_track_interpolate(track, fposmod(_time, _idle.length))
	if _stride < 0.001:
		return Quaternion.IDENTITY.slerp(idle, amount)
	var step := _walk.rotation_track_interpolate(track, _phase * _walk.length)
	if _run_weight > 0.001:
		step = step.slerp(_run.rotation_track_interpolate(track, _phase * _run.length), _run_weight)
	return Quaternion.IDENTITY.slerp(idle.slerp(step, _stride), amount)


func _action_pose(bone: StringName) -> Quaternion:
	return _action.rotation_track_interpolate(_tracks[bone], _attack * _action.length)


func _pose_bone(bone: StringName, q: Quaternion) -> void:
	skeleton.set_bone_pose_rotation(_bones[bone], q.normalized())


func _orient_hand(side: String, orientation: Quaternion) -> void:
	var parent := skeleton.get_bone_global_pose(_bones["Forearm"+side]).basis.get_rotation_quaternion()
	_pose_bone("Hand"+side, parent.inverse() * orientation)


func _legs(delta: float, crouch: float) -> float:
	# Gira a passada independentemente da guarda ao contornar um alvo.
	_rotate(&"Pelvis", 0.0, _leg_yaw)
	var ground := INF
	for side: String in ["L", "R"]:
		for joint: String in ["Thigh", "Shin", "Foot"]:
			var key := joint + side
			var q := _gait(key)
			if crouch > 0.0:
				var bend := 1.72 if joint == "Shin" else -0.86
				q = Quaternion(Vector3.RIGHT, bend * crouch) * q
			_pose_bone(key, q)
		var foot := skeleton.get_bone_global_pose(_bones["Foot"+side])
		ground = minf(ground, (foot * Vector3(0,-0.08,-0.046)).y)
		ground = minf(ground, (foot * Vector3(0,-0.09,0.20)).y)
	# O tronco não acompanha cada oscilação dos pés na fase aérea da corrida.
	# Ao tocar o chão, o apoio sempre prevalece sobre a suavização.
	var height := clampf(ground, 0.0, 0.085 * _run_weight) - ground
	var blend := 1.0 - _run_weight * exp(-delta * 15.0)
	_support = maxf(-ground, lerpf(_support, height, blend))
	return _support


func _warrior(wind: float, strike: float) -> void:
	var slash := smoothstep(0.0, 0.18, _attack) * (1.0 - smoothstep(0.65, 1.0, _attack))
	for key: String in ["Spine","ArmL","ForearmL"]:
		var q := _gait(key, lerpf(0.35,0.76,_stride) if key == "Spine" else 0.85)
		if slash > 0.0:
			q = q.slerp(_action_pose(key), slash * 0.83)
		if key == "Spine":
			q = Quaternion(Vector3.UP, -0.8 * _leg_yaw) * q
		_pose_bone(key, q)
	# O escudo continua protegendo o peito durante o corte.
	_pose_bone(&"ArmR", _gait(&"ArmR", 0.62).slerp(Quaternion(Vector3.RIGHT, -0.28), slash * 0.65))
	_pose_bone(&"ForearmR", _gait(&"ForearmR", 0.72))
	_orient_hand("R", Quaternion.from_euler(Vector3(-0.08, -0.38 + 0.17 * strike, -0.08)))
	var blade := Vector3(-0.53,-0.67,0.52).normalized()
	var aim := Vector3(-0.68, -0.7 + 0.34 * _stride, 0.62)
	aim = aim.lerp(Vector3(-0.8,0.92,0.15), wind).lerp(Vector3(0.47,-0.2,1.0), strike)
	_orient_hand("L", Quaternion(blade, aim.normalized()))
	# A guarda original examina os flancos. O lacaio segue o alvo selecionado.
	var chest := skeleton.get_bone_pose_rotation(_bones["Spine"])
	_pose_bone(&"Skull", (chest.inverse() * Quaternion(Vector3.UP, -_leg_yaw)).slerp(_gait(&"Skull"), 0.22))


func _brute(breath: float, wind: float, strike: float) -> void:
	var hunch := 0.14 + 0.04 * breath - 0.4 * wind + 0.78 * strike
	_pose_bone(&"Spine", Quaternion(Vector3.UP, -0.8 * _leg_yaw) * Quaternion(Vector3.RIGHT, hunch) * _gait(&"Spine", 0.58))
	_rotate(&"Skull", -hunch * 0.71, -0.09 * sin(TAU * _phase) * _stride)
	for side: String in ["L","R"]:
		var spread := -1.0 if side == "L" else 1.0
		var swing := _gait("Arm"+side, 0.63)
		var raised := Quaternion.from_euler(Vector3(-2.32, 0.0, spread * 0.27))
		var slam := Quaternion.from_euler(Vector3(-1.19, 0.0, spread * 0.09))
		_pose_bone("Arm"+side, swing.slerp(raised, wind).slerp(slam, strike))
		_pose_bone("Forearm"+side, _gait("Forearm"+side, 0.46).slerp(Quaternion(Vector3.RIGHT,-0.56),wind).slerp(Quaternion.IDENTITY,strike))


func _mage(breath: float, wind: float, strike: float) -> void:
	var drift := sin(_time * 2.1)
	var lean := 0.17 * _stride - 0.14 * wind + 0.18 * strike
	var cast := smoothstep(0.0, 0.18, _attack) * (1.0 - smoothstep(0.62, 1.0, _attack))
	var chest := Quaternion.from_euler(Vector3(lean, 0.06 * drift, 0.04 * breath))
	_pose_bone(&"Spine", chest.slerp(_action_pose(&"Spine"), cast * 0.45))
	_rotate(&"Skull", -lean * 0.73, -0.06 * drift, -0.04 * breath)
	# A mão direita conduz o cajado enquanto a outra equilibra o corpo no ar.
	_pose_bone(&"ArmL", Quaternion(Vector3.RIGHT,-0.07 * breath).slerp(_action_pose(&"ArmL"), cast * 0.85))
	_pose_bone(&"ForearmL", Quaternion.IDENTITY.slerp(_action_pose(&"ForearmL"), cast * 0.85))
	_orient_hand("L", Quaternion.from_euler(Vector3(0.04 * drift - 0.17 * wind + 0.46 * strike,0,0.04 * breath)))
	_rotate(&"ArmR", 0.26 * _stride - 0.23 * wind, 0.0, 0.18 + 0.15 * drift + 0.4 * cast)
	_rotate(&"ForearmR", -0.13 - 0.1 * breath - 0.38 * wind)
	skeleton.set_bone_pose_scale(_bones["Wisp"], Vector3.ONE * (1.0 + 0.09 * breath + 0.55 * wind))
	_rotate(&"Wisp", 0.0, drift * 0.28)
	for side: String in ["L","R"]:
		var offset := 1.0 if side == "L" else -1.0
		_rotate("Thigh"+side, 0.14 * offset + 0.29 * _stride + 0.07 * drift)
		_rotate("Shin"+side, 0.22 + 0.1 * breath + 0.16 * _stride)
		_rotate("Foot"+side, 0.05 + 0.08 * offset)


func advance(delta: float, speed: float, hit: bool, local_dir := Vector3.FORWARD) -> void:
	var brute := form == "abomination"
	var mage := form == "mage"
	var size: float = SIZES[form]
	_age += delta
	_time += delta
	_speed = lerpf(_speed, speed, 1.0 - exp(-delta * 16.0))
	_stride = smoothstep(0.05, 1.55, _speed)
	_run_weight = smoothstep(1.8, 4.1, _speed / size)
	var heading := 0.0
	if speed > 0.08:
		# Histerese evita trocar o sentido a cada quadro durante um passo lateral.
		if absf(local_dir.z) > 0.18:
			_reverse = local_dir.z > 0.0
		heading = atan2(-local_dir.x, -local_dir.z)
		if _reverse:
			heading = wrapf(heading + PI, -PI, PI)
	_leg_yaw = lerpf(_leg_yaw, heading * _stride, 1.0 - exp(-delta * 14.0))
	var stride_length := lerpf(1.47, 2.82, _run_weight) * size
	var cycles := minf(speed / stride_length, 2.55)
	_phase = fposmod(_phase + delta * cycles * (-1.0 if _reverse else 1.0), 1.0)
	if hit and not _hitting:
		_attack = 0.0
	_hitting = hit
	_attack = minf(_attack + delta / (0.64 if brute else 0.58), 1.0)
	var wind := smoothstep(0.0, 0.20, _attack) * (1.0 - smoothstep(0.21, 0.42, _attack))
	var strike := smoothstep(0.21, 0.42, _attack) * (1.0 - smoothstep(0.55, 1.0, _attack))
	var rise := 1.0 - smoothstep(0.0, 0.34, _age)
	var charge := maxf(rise, maxf(wind, strike * 0.62))
	if not is_equal_approx(_charge, charge):
		_charge = charge
		_skin.set_instance_shader_parameter("charge", charge)
		_seal.set_instance_shader_parameter("charge", charge)
	var breath := sin(_time * (2.4 if brute else 3.3))
	var lift := 0.14 + 0.048 * breath + 0.075 * wind
	if mage:
		_mage(breath, wind, strike)
		var hand := skeleton.get_bone_global_pose(_bones["HandL"])
		lift = maxf(lift, 0.035 - (hand * Vector3(0,-1.11,0)).y)
	else:
		var crouch := 0.0
		if brute:
			# O joelho começa a ceder antes de os braços descerem.
			crouch = smoothstep(0.14, 0.42, _attack) * (1.0 - smoothstep(0.55, 1.0, _attack))
		lift = _legs(delta, crouch * (1.0 - _stride))
		if brute:
			_brute(breath, wind, strike)
		else:
			_warrior(wind, strike)

	_model.position.y = size * (lift - rise * 1.86)
	_rotate(&"Mantle", 0.28 * _stride + 0.055 * breath, -0.22 * _leg_yaw)


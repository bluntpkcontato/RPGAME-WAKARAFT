extends RefCounted
## Efeitos visuais do Necromante (scripts/game/class_powers.gd e game_director.gd).
## Paleta própria: verde-alma espectral (#3de6a8), névoa escura (#1b2e2a) e osso pálido (#ebe2cc),
## mantendo leitura limpa e sem conflitar com o roxo/vermelho dos inimigos.

const P = preload("res://scripts/combat/power_fx.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const Ribbon = preload("res://scripts/combat/vfx_ribbon.gd")
const PowerInk = preload("res://scripts/combat/power_ink.gd")
const VEIL = preload("res://shaders/necro_veil.gdshader")
const Talents = preload("res://scripts/game/talents.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")

const SOUL := Color(0.24, 0.92, 0.68)
const SOUL_BRIGHT := Color(0.56, 1.0, 0.84)
const VEIL_COLORS := {"mage": Color("#41ddff"), "warrior": SOUL, "abomination": Color("#85ffad")}
const MIST := Color(0.14, 0.28, 0.24)
const BONE := Color(0.92, 0.89, 0.80)
const BILE := Color(0.42, 0.94, 0.44)

const EVENTS := [
	"cast_necro_warrior", "cast_soul_drain", "cast_necro_mage", "cast_bone_detonate", "cast_forgotten_army",
	"necro_plague", "necro_epidemic", "necro_pact", "necro_drain", "necro_drain_end", "necro_drain_tick",
	"necro_detonate", "necro_army", "necro_dot_burst",
]

static var _veils := {}
static var _drains := {}      # peer -> Node3D do feixe ativo
static var _mat_bone: StandardMaterial3D
static var _mat_mote: StandardMaterial3D
static var _mesh_mote: SphereMesh
static var _mesh_spike: CylinderMesh
static var _mesh_pillar: CylinderMesh


static func _ensure_shared() -> void:
	if _mat_bone != null:
		return
	_mat_bone = LowPoly.material("#e6dec8", 0.25)
	_mat_mote = LowPoly.unshaded(SOUL_BRIGHT, false)
	_mesh_mote = SphereMesh.new()
	_mesh_mote.radius = 0.14
	_mesh_mote.height = 0.28
	_mesh_mote.radial_segments = 6
	_mesh_mote.rings = 3
	_mesh_spike = CylinderMesh.new()
	_mesh_spike.top_radius = 0.02
	_mesh_spike.bottom_radius = 0.14
	_mesh_spike.height = 1.1
	_mesh_spike.radial_segments = 5
	_mesh_pillar = CylinderMesh.new()
	_mesh_pillar.top_radius = 0.22
	_mesh_pillar.bottom_radius = 0.55
	_mesh_pillar.height = 3.2
	_mesh_pillar.radial_segments = 8


static func handles(what: String) -> bool:
	return what in EVENTS


static func play(host: Node, what: String, data: Dictionary) -> void:
	if host == null or not host.is_inside_tree():
		return
	var at: Vector3 = data.get("at", Vector3.ZERO)
	var aim: Vector3 = data.get("aim", Vector3.FORWARD)
	var sm := host.get_node_or_null("/root/SoundManager")
	if not P.rehearsing and sm != null and what not in ["necro_drain_end", "necro_drain_tick"]:
		sm.call("power", what, at)
	match what:
		"cast_necro_warrior", "cast_necro_mage":
			var form := "mage" if what == "cast_necro_mage" else "warrior"
			var spot: Vector3 = data.get("spot", at)
			P._mark(host, at, 1.35, P.Mark.SOUL, VEIL_COLORS[form], 0.14, 0.35, 0.28, 2.8)
			var count := Talents.minion_count(int(data.get("minion_bonus", 0)))
			var reach := float(data.get("power", {}).get("range", 6.0))
			for i in count:
				_link(host, at, Talents.minion_spot(at, spot, i, count, reach), form, 0.32)
			OrganicFx.converge(host, at + Vector3(0, 1.1, 0), SOUL_BRIGHT, 14, 1.4, 0.32)
		"cast_soul_drain":
			P._mark(host, at, 1.25, P.Mark.SOUL, SOUL, 0.12, 0.28, 0.22, 3.2)
			OrganicFx.converge(host, at + Vector3(0, 1.15, 0) + aim * 0.4, SOUL_BRIGHT, 12, 1.1, 0.24)
		"cast_bone_detonate":
			P._mark(host, at, 1.3, P.Mark.SOUL, BONE, 0.12, 0.3, 0.2, 3.5)
			if data.has("spot"):
				P._mark(host, data["spot"], float(data.get("radius", 3.5)) * 0.55, P.Mark.TARGET, SOUL, 0.12, 0.26, 0.18, 1.5)
		"cast_forgotten_army":
			for i in Talents.ARMY_FORMS.size():
				_link(host, at, Talents.army_spot(at, i), Talents.ARMY_FORMS[i], 0.5)
			_veil(host, at, "abomination", 1.35, 2.25, 0.72)
			P._mark(host, at, 3.4, P.Mark.SOUL, SOUL, 0.18, 0.27, 0.23, 2.0)
			OrganicFx.converge(host, at + Vector3(0, 1.3, 0), SOUL_BRIGHT, 22, 2.4, 0.48)
			P._light(host, at + Vector3(0, 1.2, 0), SOUL, 3.2, 7.0, 0.55)
		"necro_plague":
			_plague(host, at, float(data.get("radius", 4.6)))
		"necro_epidemic":
			_epidemic(host, at, float(data.get("radius", 3.4)))
		"necro_pact":
			_pact(host, at, float(data.get("radius", 4.5)))
		"necro_drain":
			_drain_start(host, int(data.get("peer", 0)), at, aim, float(data.get("reach", 10.0)), float(data.get("seconds", 1.2)))
		"necro_drain_end":
			_drain_end(int(data.get("peer", 0)))
		"necro_drain_tick":
			_drain_tick(host, at, data.get("to", at))
		"necro_detonate":
			_detonate(host, at, float(data.get("radius", 4.2)))
		"necro_army":
			_army(host, at, float(data.get("radius", 8.5)))
		"necro_dot_burst":
			_dot_burst(host, at)


static func _plague(host: Node, at: Vector3, radius: float) -> void:
	P._mark(host, at, radius, P.Mark.PATCH, BILE, 0.18, 0.85, 0.55, 1.1)
	OrganicFx.shockwave(host, at, radius, SOUL, {"time": 0.42, "thickness": 0.16, "scorch": 0.15, "dark": Color(MIST, 0.45)})
	OrganicFx.embers(host, at + Vector3(0, 0.45, 0), SOUL_BRIGHT, 18, 2.8, radius * 0.55)
	OrganicFx.dust(host, at, 10, radius * 0.4, MIST, 2.4, 1.0)
	P._light(host, at + Vector3(0, 0.9, 0), SOUL, 3.0, radius * 1.5, 0.45)
	P._shake(host, 0.24)


static func _epidemic(host: Node, at: Vector3, radius: float) -> void:
	OrganicFx.shockwave(host, at, radius, BILE, {"time": 0.34, "thickness": 0.14, "scorch": 0.1})
	OrganicFx.embers(host, at + Vector3(0, 0.6, 0), BILE, 14, 3.0, radius * 0.45)
	P._light(host, at + Vector3(0, 0.8, 0), BILE, 2.4, radius * 1.3, 0.35)


static func _pact(host: Node, at: Vector3, radius: float) -> void:
	P._mark(host, at, radius, P.Mark.SOUL, SOUL_BRIGHT, 0.18, 0.7, 0.45, -1.6)
	OrganicFx.shockwave(host, at, radius, SOUL_BRIGHT, {"time": 0.4, "thickness": 0.12, "scorch": 0.0})
	OrganicFx.embers(host, at + Vector3(0, 0.4, 0), SOUL_BRIGHT, 16, 2.6, 1.4)
	P._light(host, at + Vector3(0, 1.1, 0), SOUL_BRIGHT, 2.8, 6.0, 0.45)


static func _drain_start(host: Node, peer: int, at: Vector3, aim: Vector3, reach: float, seconds: float) -> void:
	_drain_end(peer)
	var holder := Node3D.new()
	host.add_child(holder)
	holder.global_position = at
	var dir := aim.normalized() if aim.length_squared() > 0.0001 else Vector3.FORWARD
	var tip := at + dir * maxf(reach, 0.5)      # da ponta para o Necromante: a alma corre para ele
	P._fade_tube(P._tube(holder, tip, at, 0.26, Color(SOUL, 0.8), 13.0, 0.3), maxf(seconds - 0.14, 0.02), 0.14)
	P._fade_tube(P._tube(holder, tip, at, 0.11, Color(SOUL_BRIGHT, 0.95), 17.0, 0.1), maxf(seconds - 0.14, 0.02), 0.12)
	P._light(holder, at + dir * minf(reach * 0.4, 3.0), SOUL, 2.5, 5.5, seconds)
	_drains[peer] = holder
	var tween := holder.create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(func() -> void:
		if _drains.get(peer) == holder:
			_drains.erase(peer)
		if is_instance_valid(holder):
			holder.queue_free())


static func _drain_end(peer: int) -> void:
	var old: Variant = _drains.get(peer)
	if old is Node3D and is_instance_valid(old):
		(old as Node3D).queue_free()
	_drains.erase(peer)


static func _drain_tick(host: Node, from_enemy: Vector3, to_player: Vector3) -> void:
	_ensure_shared()
	var mid := from_enemy.lerp(to_player, 0.5) + Vector3(0, 1.0, 0)
	OrganicFx.embers(host, from_enemy + Vector3(0, 1.0, 0), SOUL_BRIGHT, 5, 2.2, 0.4)
	var mote := MeshInstance3D.new()
	mote.mesh = _mesh_mote
	mote.material_override = _mat_mote
	mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mote)
	PowerInk.outline(mote)
	mote.global_position = from_enemy + Vector3(0, 1.0, 0)
	var tween := mote.create_tween()
	tween.tween_property(mote, "global_position", mid, 0.12)
	tween.tween_property(mote, "global_position", to_player + Vector3(0, 1.0, 0), 0.14)
	tween.tween_callback(mote.queue_free)


static func _detonate(host: Node, at: Vector3, radius: float) -> void:
	_ensure_shared()
	P._mark(host, at, radius, P.Mark.CRACK, SOUL, 0.12, 0.7, 0.45, 0.5)
	OrganicFx.shockwave(host, at, radius, SOUL_BRIGHT, {"time": 0.36, "thickness": 0.2, "scorch": 0.22, "dark": Color(MIST, 0.5)})
	OrganicFx.shards(host, at + Vector3(0, 0.7, 0), Vector3.UP, BONE, 18, 7.5, 1.1)
	OrganicFx.sparks(host, at + Vector3(0, 0.8, 0), Vector3.UP, SOUL_BRIGHT, 16, 8.0, 0.9)
	OrganicFx.dust(host, at, 10, radius * 0.45, MIST, 2.6, 1.1)
	# Anel de estacas ósseas compartilhando malha e material
	for i in 8:
		var ang := TAU * float(i) / 8.0
		var spike := MeshInstance3D.new()
		spike.mesh = _mesh_spike
		spike.material_override = _mat_bone
		spike.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(spike)
		PowerInk.outline(spike)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		spike.global_position = at + dir * (radius * 0.45) + Vector3(0, -0.4, 0)
		spike.rotation = Vector3(sin(ang) * 0.45, 0.0, -cos(ang) * 0.45)
		var tw := spike.create_tween()
		tw.tween_property(spike, "global_position:y", at.y + 0.5, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.35)
		tw.tween_property(spike, "scale", Vector3.ZERO, 0.22)
		tw.tween_callback(spike.queue_free)
	P.impact_frame(host, at, SOUL, 0.9)
	P._light(host, at + Vector3(0, 1.0, 0), SOUL_BRIGHT, 4.2, radius * 2.0, 0.5)
	P._shake(host, 0.42)


static func _army(host: Node, at: Vector3, radius: float) -> void:
	P._mark(host, at, radius * 0.56, P.Mark.SOUL, SOUL, 0.19, 0.59, 0.46, 1.2)
	OrganicFx.shockwave(host, at, radius, SOUL, {"time": 0.55, "thickness": 0.18, "scorch": 0.2, "dark": Color(MIST, 0.5)})
	OrganicFx.embers(host, at + Vector3(0, 0.5, 0), SOUL_BRIGHT, 28, 3.6, radius * 0.55)
	for i in Talents.ARMY_FORMS.size():
		var spot := Talents.army_spot(at, i)
		OrganicFx.shards(host, spot + Vector3(0, 0.4, 0), Vector3.UP, BONE, 8, 5.2, 0.9)
	P.impact_frame(host, at, SOUL, 1.1)
	P._light(host, at + Vector3(0, 1.4, 0), SOUL_BRIGHT, 4.6, radius * 1.8, 0.7)
	P._shake(host, 0.5)


static func _dot_burst(host: Node, at: Vector3) -> void:
	_ensure_shared()
	OrganicFx.shockwave(host, at, 2.2, BILE, {"time": 0.26, "thickness": 0.16, "scorch": 0.0})
	OrganicFx.sparks(host, at + Vector3(0, 1.0, 0), Vector3.UP, SOUL_BRIGHT, 12, 7.0, 0.8)
	var pillar := MeshInstance3D.new()
	pillar.mesh = _mesh_pillar
	pillar.material_override = LowPoly.unshaded(Color(SOUL_BRIGHT, 0.75))
	pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(pillar)
	pillar.global_position = at + Vector3(0, 1.6, 0)
	var tw := pillar.create_tween().set_parallel(true)
	tw.tween_property(pillar, "scale", Vector3(1.5, 1.2, 1.5), 0.28).set_ease(Tween.EASE_OUT)
	tw.tween_property(pillar.material_override, "albedo_color:a", 0.0, 0.32)
	tw.chain().tween_callback(pillar.queue_free)


## Um único trajeto do conjurador ao selo. O Pacto termina no peito do lacaio.
static func _link(host: Node, at: Vector3, spot: Vector3, form: String, seconds: float, pact := false) -> void:
	if not spot.is_finite() or not Ribbon.can_spawn() or at.distance_squared_to(spot) < 0.04:
		return
	var start := at + Vector3.UP * 1.2
	var dest := spot + Vector3.UP * (1.15 if pact else 0.16)
	var side := (dest - start).cross(Vector3.UP).normalized()
	var points := PackedVector3Array()
	var widths := PackedFloat32Array()
	for i in 21:
		var t := i / 20.0
		var lift := sin(PI * t)
		points.append(start.lerp(dest, t) + Vector3.UP * lift * 0.65 + side * sin(TAU * t) * 0.24)
		widths.append(0.065 + 0.13 * lift)
	var beam := Ribbon.new()
	beam.set_depth_tested()
	beam.set_colors(SOUL_BRIGHT, VEIL_COLORS[form])
	beam.sweep_time = seconds
	beam.ease_power = 1.25
	beam.dissolve_time = 0.16
	beam.trail = 0.74
	beam.start_sweep(host, points, widths)


## Uma malha por cor, sem duplicar o material para cada soldado.
static func _veil(host: Node, at: Vector3, form: String, radius: float, height: float, seconds: float) -> void:
	if not _veils.has(form):
		var mat := ShaderMaterial.new()
		mat.shader = VEIL
		mat.set_shader_parameter("soul", VEIL_COLORS[form])
		mat.set_shader_parameter("spin", -1.0 if form == "mage" else 1.0)
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 1.0
		cylinder.bottom_radius = 1.0
		cylinder.height = 1.0
		cylinder.radial_segments = 36
		cylinder.rings = 10
		cylinder.cap_top = false
		cylinder.cap_bottom = false
		cylinder.material = mat
		_veils[form] = cylinder
	var veil := MeshInstance3D.new()
	veil.mesh = _veils[form]
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	veil.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	host.add_child(veil)
	veil.global_position = at + Vector3.UP * (height * 0.5 + 0.04)
	veil.scale = Vector3(radius, height, radius)
	var tw := veil.create_tween()
	tw.tween_method(func(t: float) -> void: veil.set_instance_shader_parameter("phase", t), 0.0, 1.0, seconds)
	tw.tween_callback(veil.queue_free)


static func summon(host: Node, at: Vector3, form: String) -> void:
	var brute := form == "abomination"
	var radius := 1.25 if brute else (0.78 if form == "mage" else 0.92)
	var tint: Color = VEIL_COLORS[form]
	P._mark(host, at, radius * 1.32, P.Mark.SOUL, tint, 0.14, 0.38, 0.36, -1.6 if form == "mage" else 1.6)
	_veil(host, at, form, radius, 3.2 if brute else 2.45, 0.92 if brute else 0.78)
	OrganicFx.embers(host, at + Vector3.UP * 0.4, tint, 14 if brute else 9, 3.2, radius)
	OrganicFx.dust(host, at, 6, radius * 0.8, MIST, 1.5, 0.8)
	if brute:
		OrganicFx.shockwave(host, at, 2.0, tint, {"time": 0.46, "cracks": 0.9, "scorch": 0.2})


static func renew(host: Node, at: Vector3, caster: Vector3, form: String) -> void:
	_link(host, caster, at, form, 0.26, true)
	OrganicFx.converge(host, at + Vector3.UP, SOUL_BRIGHT, 9, 1.3, 0.32)
	_veil(host, at, form, 0.88 if form == "abomination" else 0.6, 1.45, 0.63)


static func strike(host: Node, at: Vector3, yaw: float, form: String, target: Vector3) -> void:
	if form == "abomination":
		# Um impacto local no alvo, sincronizado à descida dos dois punhos.
		var tw := host.create_tween()
		tw.tween_interval(0.30)
		tw.tween_callback(func() -> void:
			OrganicFx.slam(host, target, 1.48, SOUL, BONE, MIST, 0.86)
			OrganicFx.sparks(host, target + Vector3.UP * 0.18, Vector3.UP, SOUL_BRIGHT, 9, 4.4))
	else:
		var tw := host.create_tween()
		tw.tween_interval(0.12)
		tw.tween_callback(OrganicFx.swing.bind(host, at, yaw, 1.82, "bone_sword"))
		tw.tween_interval(0.10)
		tw.tween_callback(OrganicFx.sparks.bind(host, target + Vector3.UP * 0.85, Vector3.UP, SOUL_BRIGHT, 5, 2.8))


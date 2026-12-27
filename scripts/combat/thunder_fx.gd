extends RefCounted
## Efeitos do mago de raio (regras em scripts/game/class_powers.gd). Os raios são faixas de
## malha quebradas, viradas para a câmera, com miolo branco e borda dourada.
## Só Trovão e Descarga clareiam a tela: a Tempestade cai rápido demais para piscar.

const INK := Color(0.05, 0.12, 0.22, 0.85)      # contorno do raio
const ShaderKeep = preload("res://scripts/core/shader_keep.gd")
const P = preload("res://scripts/combat/power_fx.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const EffekseerVfx = preload("res://scripts/combat/effekseer_vfx.gd")
const PowerModels = preload("res://scripts/combat/power_models.gd")

const VOLT := Color(1.0, 0.84, 0.3)
const PALE := Color(1.0, 0.96, 0.72)
const STONE := Color("#7d7468")
const EDGE := Color(1.0, 0.76, 0.1)
const CORE := Color(1.0, 1.0, 0.94)

const KINDS := ["cast_thunderclap", "thunderclap", "cast_chain", "chain", "cast_static", "static", "cast_boltstep", "boltstep",
		"cast_storm", "storm", "strike", "arc", "discharge", "static_shock"]


static func handles(what: String) -> bool:
	return what in KINDS


static var _strike_frame := -1
static var _strikes := 0


static func play(host: Node, what: String, data: Dictionary) -> void:
	if host == null or not host.is_inside_tree():
		return
	var at: Vector3 = data.get("at", Vector3.ZERO)
	# Uma rajada atrasada pode trazer vários impactos no mesmo quadro.
	# Preserve o ponto de impacto sem repetir todas as camadas e sons.
	if what == "strike":
		var frame := Engine.get_process_frames()
		if _strike_frame != frame:
			_strike_frame = frame
			_strikes = 0
		_strikes += 1
		if _strikes > 1:
			if _strikes <= 4:
				_sky(host, at, 0.16, 0.22)
			return
	var sm := host.get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("power", what, at)
	match what:
		"cast_thunderclap":
			var power: Dictionary = data["power"]
			_cast(host, at)
			P._mark(host, data["spot"], float(power["radius"]), P.Mark.TARGET, VOLT, 0.2, float(power["delay"]) - 0.25, 0.12, 2.4)
			OrganicFx.converge(host, (data["spot"] as Vector3) + Vector3(0, 0.5, 0), PALE, 26, float(power["radius"]), float(power["delay"]))
		"thunderclap":
			var radius := float(data["radius"])
			PowerModels.thunder_spear_drop(host, at, 1.24, 0.52)
			PowerModels.crater_burst(host, at, radius * 0.75, STONE, VOLT, 1.0)
			_sky(host, at, 0.34, 0.4)
			_sky(host, at + Vector3(0.35, 0, 0.1), 0.16, 0.28)
			_ground_arcs(host, at, radius, 9, 0.35)
			OrganicFx.slam(host, at, radius, PALE, STONE, Color("#a39a86"), 1.0)
			P._burst(host, at, "volt_burst", radius / 2.6)
			P._mark(host, at, radius * 0.95, P.Mark.CRACK, VOLT, 0.06, 1.2, 0.7, 0.0)
			P._light(host, at + Vector3(0, 1.4, 0), PALE, 6.0, radius + 4.5, 0.4)
			P.impact_frame(host, at, PALE, 0.8)
			P._shake(host, 0.75)
		"cast_chain":
			_cast(host, at)
			OrganicFx.converge(host, at + (data["aim"] as Vector3) * 0.75 + Vector3(0, 1.2, 0), PALE, 24, 1.2, 0.26)
		"chain":
			_chain(host, data["path"], float(data["step"]))
		"cast_static":
			_cast(host, at)
			OrganicFx.converge(host, at + Vector3(0, 0.8, 0), PALE, 28, 1.8, 0.32)
		"static":
			_static(host, data)
		"cast_boltstep":
			P._mark(host, at, 1.1, P.Mark.RUNE, VOLT, 0.08, 0.1, 0.25, 5.0)
			OrganicFx.sparks(host, at + Vector3(0, 0.9, 0), Vector3.UP, PALE, 12, 5.0, 0.9)
		"boltstep":
			_step(host, at, data["to"])
		"cast_storm":
			_cast(host, at)
			P._mark(host, data["spot"], float((data["power"] as Dictionary)["radius"]), P.Mark.TARGET, VOLT, 0.25, 0.2, 0.2, 1.6)
		"storm":
			_storm(host, at, float(data["radius"]), float(data["seconds"]))
		"strike":
			var radius := float(data["radius"])
			PowerModels.thunder_spear_drop(host, at, 0.74, 0.32)
			_sky(host, at, 0.2, 0.26)
			_ground_arcs(host, at, radius, 4, 0.22)
			P._burst(host, at, "volt_burst", radius / 3.4)
			OrganicFx.shockwave(host, at, radius, VOLT, {"time": 0.25, "thickness": 0.12, "scorch": 0.25})
			OrganicFx.sparks(host, at + Vector3(0, 0.3, 0), Vector3.UP, PALE, 10, 7.0, 0.7)
			P._light(host, at + Vector3(0, 1.2, 0), PALE, 2.8, radius + 2.5, 0.25)
			P._shake(host, 0.12)
		"arc":
			bolt(host, at, data["to"], 0.09, 0.2, 1)
			OrganicFx.sparks(host, data["to"], Vector3.UP, PALE, 4, 4.0, 0.9)
		"discharge":
			_discharge(host, at, float(data["radius"]), data["ends"])
		"static_shock":
			var radius := float(data["radius"])
			PowerModels.thunder_spear_drop(host, at, 0.85, 0.35)
			PowerModels.arcane_sigil_lens(host, at, Vector3.FORWARD, radius * 0.85, 0.55, VOLT, false)
			_ground_arcs(host, at, radius, 8, 0.4)
			P._mark(host, at, radius, P.Mark.RUNE, VOLT, 0.08, 0.35, 0.4, 3.0)
			OrganicFx.shockwave(host, at, radius, VOLT, {"time": 0.35, "thickness": 0.12, "scorch": 0.15})
			P._light(host, at + Vector3(0, 0.9, 0), PALE, 3.0, radius + 2.0, 0.35)


# --- O raio em malha ---------------------------------------------------------------

## Linha quebrada de a até b: cada passada parte os trechos ao meio e empurra o ponto novo.
static func _zigzag(a: Vector3, b: Vector3, rough := 0.17) -> PackedVector3Array:
	var points := PackedVector3Array([a, b])
	var push := a.distance_to(b) * rough
	while points.size() < 17 and points.size() < int(a.distance_to(b) * 5.0) + 4:
		var finer := PackedVector3Array()
		for i in points.size() - 1:
			finer.append(points[i])
			finer.append(points[i].lerp(points[i + 1], randf_range(0.4, 0.6)) \
					+ Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * push)
		finer.append(points[-1])
		points = finer
		push *= 0.52
	return points


## Uma faixa contínua ao longo dos pontos, com o lado virado para a câmera. `rim` é a cor das bordas.
static func _band(vertices: PackedVector3Array, colors: PackedColorArray, indices: PackedInt32Array,
		points: PackedVector3Array, eye: Vector3, width: float, color: Color, rim: Color, lift: float) -> void:
	var last := points.size() - 1
	for i in points.size():
		var way := points[mini(i + 1, last)] - points[maxi(i - 1, 0)]
		var see := (eye - points[i]).normalized()
		var middle := points[i] + see * lift
		var side := way.cross(see).normalized() * width * lerpf(1.0, 0.35, float(i) / last)
		var n := vertices.size()
		vertices.append(middle)
		vertices.append(middle - side)
		vertices.append(middle + side)
		colors.append(color)
		colors.append(rim)
		colors.append(rim)
		if i > 0:
			indices.append_array(PackedInt32Array([
				n-3, n-2, n+1, n-3, n+1, n,
				n-3, n-1, n+2, n-3, n+2, n]))


static func _shape(a: Vector3, b: Vector3, eye: Vector3, width: float, forks: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var lines := [[_zigzag(a, b), width]]
	var trunk: PackedVector3Array = lines[0][0]
	for i in forks:
		var from := trunk[randi_range(1, maxi(trunk.size() - 3, 1))]
		var reach := a.distance_to(b) * randf_range(0.16, 0.3)
		var way := ((b - a).normalized() + Vector3(randf_range(-1, 1), randf_range(-0.6, 0.4), randf_range(-1, 1))).normalized()
		lines.append([_zigzag(from, from + way * reach), width * 0.5])
	for line: Array in lines:
		_band(vertices, colors, indices, line[0], eye, float(line[1]) * 3.4, Color(EDGE, 0.5), Color(EDGE, 0.0), 0.0)
	for line: Array in lines:
		_band(vertices, colors, indices, line[0], eye, float(line[1]) * 1.55 + 0.02, INK, INK, 0.01)
	for line: Array in lines:
		_band(vertices, colors, indices, line[0], eye, line[1], EDGE, EDGE, 0.02)
	for line: Array in lines:
		_band(vertices, colors, indices, line[0], eye, float(line[1]) * 0.42, CORE, CORE, 0.04)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Raio entre dois pontos: muda de forma uma vez e some afinando.
static func bolt(host: Node, a: Vector3, b: Vector3, width: float, seconds: float, forks := 2) -> void:
	if a.distance_to(b) < 0.1:
		return
	var camera := host.get_viewport().get_camera_3d()
	var eye := camera.global_position if camera != null else a + Vector3(0, 10, 10)
	var material := ShaderKeep.standard(&"thunder_fx.bolt")
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.disable_fog = true
	var node := MeshInstance3D.new()
	node.mesh = _shape(a, b, eye, width, forks)
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.top_level = true
	host.add_child(node)
	node.global_transform = Transform3D.IDENTITY
	var tween := node.create_tween()
	tween.tween_interval(seconds * 0.4)
	tween.tween_callback(func() -> void: node.mesh = _shape(a, b, eye, width * 0.7, forks))
	tween.tween_property(material, "albedo_color:a", 0.0, seconds * 0.6).set_ease(Tween.EASE_IN)
	tween.tween_callback(node.queue_free)


## Raio que cai do céu no ponto.
static func _sky(host: Node, at: Vector3, width: float, seconds: float) -> void:
	bolt(host, at + Vector3(randf_range(-1.2, 1.2), 9.0, randf_range(-1.6, -0.4)), at + Vector3(0, 0.05, 0), width, seconds, 3)


## Faíscas que correm pelo chão a partir do centro.
static func _ground_arcs(host: Node, at: Vector3, radius: float, count: int, seconds: float) -> void:
	for i in count:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / count + randf_range(-0.3, 0.3))
		bolt(host, at + way * radius * 0.12 + Vector3(0, 0.25, 0),
				WorldTerrain.snap(at + way * radius * randf_range(0.75, 1.0)) + Vector3(0, 0.25, 0), 0.07, seconds, 1)


# --- Golpes -----------------------------------------------------------------------

static func _cast(host: Node, at: Vector3) -> void:
	P._mark(host, at, 1.15, P.Mark.RUNE, VOLT, 0.25, 0.35, 0.3, 2.6)
	EffekseerVfx.spinning_ring_cc0(host, "circle_05", at, Color(VOLT, 0.8), 1.2, 0.6, 3.4, null, 0.16)
	for i in 3:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 3.0 + randf())
		bolt(host, at + way * 0.8 + Vector3(0, 0.2, 0), at + way * 0.35 + Vector3(0, 1.7, 0), 0.05, 0.25, 0)


static func _chain(host: Node, path: PackedVector3Array, step: float) -> void:
	for i in path.size() - 1:
		var a := path[i]
		var b := path[i + 1]
		P._after(host, maxf(step * i, 0.01), func() -> void:
			bolt(host, a, b, 0.17, 0.34, 2)
			P._pop(host, b, "volt_hit", 1.4, b - a)
			P._light(host, b, PALE, 2.6, 4.0, 0.25))
	P._shake(host, 0.25)


static func _static(host: Node, data: Dictionary) -> void:
	var player := host.get_node_or_null(data["player"]) as Node3D
	if player == null:
		return
	var seconds := float(data["seconds"])
	var radius := float(data["radius"])
	PowerModels.thunder_static_orbit(player, radius, seconds)
	P._mark(player, player.global_position, radius, P.Mark.RUNE, Color(VOLT, 0.55), 0.3, seconds - 0.7, 0.4, 1.2)
	for i in int(seconds / 0.16):
		P._later_on(player, 0.16 * i, func() -> void:
			var here := player.global_position
			for side in 2:
				var turn := randf() * PI + PI * side
				bolt(host, here + Vector3(cos(turn), 0, sin(turn)) * 0.8 + Vector3(0, randf_range(0.1, 0.7), 0),
						here + Vector3(cos(turn + 1.4), 0, sin(turn + 1.4)) * 0.8 + Vector3(0, randf_range(1.1, 1.9), 0), 0.08, 0.24, 1)
			var out := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
			bolt(host, here + out * 0.5 + Vector3(0, 0.4, 0), WorldTerrain.snap(here + out * radius * randf_range(0.6, 0.95)) + Vector3(0, 0.25, 0), 0.07, 0.24, 1))
	P._light(player, player.global_position + Vector3(0, 1.1, 0), PALE, 2.0, radius + 1.5, seconds)


static func _step(host: Node, a: Vector3, b: Vector3) -> void:
	for i in 3:
		bolt(host, a + Vector3(0, 0.5 + 0.4 * i, 0), b + Vector3(0, 0.5 + 0.4 * i, 0), [0.1, 0.24, 0.1][i], 0.36, 2)
	for end: Vector3 in [a, b]:
		P._burst(host, end, "volt_blink", 1.2)
		_ground_arcs(host, end, 1.5, 5, 0.3)
		OrganicFx.sparks(host, end + Vector3(0, 0.8, 0), Vector3.UP, PALE, 12, 6.0, 0.9)
	OrganicFx.shockwave(host, b, 1.8, VOLT, {"time": 0.28, "thickness": 0.14, "scorch": 0.2})
	PowerModels.thunder_spear_drop(host, b, 0.72, 0.28)
	P._light(host, a.lerp(b, 0.5) + Vector3(0, 1, 0), PALE, 4.0, a.distance_to(b) * 0.6 + 3.0, 0.3)
	P._shake(host, 0.3)


static func _storm(host: Node, at: Vector3, radius: float, seconds: float) -> void:
	P._mark(host, at, radius, P.Mark.RUNE, Color(VOLT, 0.6), 0.3, seconds - 0.5, 0.5, 0.8)
	P._mark(host, at, radius * 0.95, P.Mark.PATCH, Color(0.62, 0.6, 0.5, 0.5), 0.4, seconds - 0.6, 0.6)
	for i in int(seconds / 0.22):
		P._after(host, 0.22 * i + 0.01, func() -> void:
			var turn := randf() * TAU
			var rim := func(angle: float) -> Vector3: return WorldTerrain.snap(at + Vector3(cos(angle), 0, sin(angle)) * radius) + Vector3(0, 0.3, 0)
			bolt(host, rim.call(turn), rim.call(turn + 0.5), 0.06, 0.24, 1))


static func _discharge(host: Node, at: Vector3, radius: float, ends: PackedVector3Array) -> void:
	var chest := at + Vector3(0, 1.1, 0)
	for end: Vector3 in ends:
		bolt(host, chest, end, 0.15, 0.36, 2)
		P._pop(host, end, "volt_hit", 1.2)
	P._burst(host, at, "volt_burst", radius / 3.0)
	PowerModels.arcane_sigil_lens(host, at, Vector3.FORWARD, radius * 0.9, 0.55, VOLT, false)
	_ground_arcs(host, at, radius, 10, 0.36)
	OrganicFx.shockwave(host, at, radius, VOLT, {"time": 0.35, "thickness": 0.14, "scorch": 0.2})
	P._mark(host, at, radius * 0.9, P.Mark.CRACK, VOLT, 0.08, 0.6, 0.6, 0.0)
	P._light(host, chest, PALE, 5.0, radius + 4.0, 0.4)
	P.impact_frame(host, at, PALE, 0.5)
	P._shake(host, 0.5)

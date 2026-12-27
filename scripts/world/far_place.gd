extends "res://scripts/world/harbor.gd"
## Base dos seis lugares novos (far_places.gd): muros de pedra com arcos, escadas,
## tochas, hera, fitas, cristais e baús. Coordenadas do mundo, como no porto.

const Paving = preload("res://scripts/world/village_paving.gd")
const RIBBON = preload("res://shaders/far_ribbon.gdshader")
const FarMap = preload("res://scripts/world/far_places.gd")
const StoneModels = preload("res://scripts/world/structure_models.gd")
const Water = preload("res://shaders/frontier_water.gdshader")
const SEEN_FROM := 135.0

const STONES := ["#8f8b80", "#7f7b72", "#a09b8d", "#888376"]


func _ready() -> void:
	WorldBuild.begin(self)
	_rng.seed = 90210 + str(name).hash() % 9999
	await _build()
	# Longe da câmera nada disto é desenhado.
	for found: Node in find_children("*", "GeometryInstance3D", true, false):
		var g := found as GeometryInstance3D
		if g.visibility_range_end <= 0.0:
			g.visibility_range_end = SEEN_FROM
	WorldBuild.done(self)


func _build() -> void:
	pass


func _g(x: float, z: float, up := 0.0) -> Vector3:
	return Vector3(x, WorldTerrain.height_at(x, z) + up, z)


func _part(title: String) -> Node3D:
	var n := Craft.node(self)
	n.name = title
	return n


func _title(at: Vector3, text: String) -> void:
	var label := Label3D.new()
	label.text = text
	label.position = at
	label.font_size = 30
	label.pixel_size = 0.012
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color("#eee0b9")
	label.visibility_range_end = 45.0
	add_child(label)


func _stone(tones: Array) -> Material:
	return Craft.mat("stone", tones[_rng.randi() % tones.size()])


## Baú que cada mundo abre uma vez, salvo como os outros recursos.
func _chest(title: String, at: Vector3, yaw: float, prize: int, words: String) -> void:
	var cache := preload("res://scripts/world/far_cache.gd").new()
	cache.name = title
	cache.position = at
	cache.rotation.y = yaw
	cache.harvest_yield = prize
	cache.words = words
	add_child(cache)
	cache.setup("essence", null, null, null, Vector3.ZERO, 1)
	StoneModels.build("chest", cache.get_node("Visual"), {}, false)


func _glow(at: Vector3, hex: String, energy: float, reach: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = Color(hex)
	light.light_energy = energy
	light.omni_range = reach
	light.omni_attenuation = 1.4
	light.distance_fade_enabled = true
	light.distance_fade_begin = 38.0
	light.distance_fade_length = 14.0
	add_child(light)
	return light


## Muro de fiadas irregulares. `top` dá a altura do muro em cada x; `holes` são arcos
## [centro, meia largura, altura onde a curva começa]. Frente em +Z local.
func _wall(parent: Node3D, at: Vector3, yaw: float, length: float, top: Callable, holes: Array, tones := STONES, thick := 0.95, course := 0.55) -> Node3D:
	var n := Craft.node(parent, at, yaw)
	var tallest := 0.0
	for i in 41:
		tallest = maxf(tallest, float(top.call(lerpf(-length * 0.5, length * 0.5, i / 40.0))))
	for row in ceili(tallest / course):
		var y := (row + 0.5) * course
		for span: Vector2 in _spans(length, holes, y, 0.42):
			var x := span.x
			while x < span.y - 0.08:
				var w := snappedf(_rng.randf_range(0.8, 1.5), 0.1)
				if span.y - x - w < 0.45:
					w = snappedf(span.y - x, 0.05)
				var mid := x + w * 0.5
				if y + course * 0.5 <= float(top.call(mid)) + _rng.randf_range(-0.12, 0.32):
					Craft.block(n, _stone(tones), Vector3(w - 0.04, course - 0.03, thick), Vector3(mid, y, _rng.randf_range(-0.05, 0.05)), Vector3(0, _rng.randf_range(-1.0, 1.0), 0), 0.06)
				x += w
	for hole: Array in holes:
		_voussoirs(n, Vector3(hole[0], hole[2], 0), hole[1], thick + 0.16)
	for span: Vector2 in _spans(length, holes, 0.5, 0.0):
		var tall := minf(float(top.call((span.x + span.y) * 0.5)), 5.0)
		if tall > 0.5:
			Craft.solid(n, Vector3((span.x + span.y) * 0.5, tall * 0.5, 0), Vector3(span.y - span.x, tall, thick))
	return n


## Trechos cheios de uma fiada na altura `y`, descontados os vãos.
func _spans(length: float, holes: Array, y: float, ring: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var from := -length * 0.5
	for hole: Array in holes:
		var half := float(hole[1])
		if y > float(hole[2]):
			var r := half + ring
			var up := y - float(hole[2])
			half = sqrt(r * r - up * up) if up < r else 0.0
		if half <= 0.0:
			continue
		out.append(Vector2(from, float(hole[0]) - half))
		from = float(hole[0]) + half
	out.append(Vector2(from, length * 0.5))
	return out


func _voussoirs(n: Node3D, at: Vector3, radius: float, thick: float, from := 0.0, to := PI) -> void:
	var count := maxi(5, int((to - from) * radius / 0.62))
	for i in count:
		var a := lerpf(from, to, (i + 0.5) / count)
		Craft.block(n, _stone(["#aaa596", "#9b9688"]), Vector3(0.44, (to - from) * (radius + 0.22) / count - 0.03, thick),
				at + Vector3(cos(a), sin(a), 0) * (radius + 0.22), Vector3(0, 0, rad_to_deg(a)), 0.05)


## Escada larga descendo para +Z; o relevo embaixo já é uma rampa (far_places.gd).
func _stairs(root: Node3D, cx: float, half: float, z_top: float, z_low: float, top: float, low: float, tones := STONES) -> void:
	var count := ceili((top - low) / 0.2)
	var run := (z_low - z_top) / count
	for i in count:
		var y := top - (i + 0.5) * (top - low) / count
		var x := -half
		while x < half - 0.1:
			var w := snappedf(_rng.randf_range(1.0, 1.9), 0.1)
			if half - x - w < 0.6:
				w = snappedf(half - x, 0.05)
			Craft.block(root, _stone(tones), Vector3(w - 0.03, 0.5, run + 0.12), Vector3(cx + x + w * 0.5, y - 0.17 + _rng.randf_range(-0.02, 0.02), z_top + (i + 0.5) * run), Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), 0), 0.05)
			x += w
	var slope := Craft.node(root, Vector3(cx, (top + low) * 0.5, (z_top + z_low) * 0.5))
	slope.rotation.x = atan2(top - low, z_low - z_top)
	Craft.solid(slope, Vector3(0, -0.12, 0), Vector3(half * 2.0, 0.4, Vector2(z_low - z_top, top - low).length() + 0.3))
	for side: float in [-1.0, 1.0]:
		var edge := cx + side * (half + 0.3)
		for i in 5:
			var t := (i + 0.5) / 5.0
			Craft.block(root, _stone(["#9b9688", "#aaa596"]), Vector3(0.6, 1.0, (z_low - z_top) / 5.0 - 0.04), Vector3(edge, lerpf(top, low, t) + 0.05, lerpf(z_top, z_low, t)), Vector3(rad_to_deg(slope.rotation.x), 0, 0), 0.08)
		Craft.solid(slope, Vector3(side * (half + 0.3), 0.3, 0), Vector3(0.6, 1.2, z_low - z_top))


## Colisão de estrado baixo com beirada em rampa: o herói não sobe degrau sozinho.
func _mound(at: Vector3, low: float, high: float, height: float) -> void:
	var points := PackedVector3Array()
	for i in 18:
		var a := TAU * i / 18.0
		points.append(Vector3(cos(a) * low, -0.1, sin(a) * low))
		points.append(Vector3(cos(a) * high, height, sin(a) * high))
	var shape := CollisionShape3D.new()
	shape.shape = ConvexPolygonShape3D.new()
	(shape.shape as ConvexPolygonShape3D).points = points
	var body := StaticBody3D.new()
	body.position = at
	body.add_child(shape)
	add_child(body)


## Pilar de pedra com cesto de ferro e fogo, sempre aceso.
func _torch(root: Node3D, at: Vector3, height := 1.5, lit := true) -> void:
	var n := Craft.node(root, at, _rng.randf() * 0.4)
	Craft.block(n, Craft.mat("stone", "#6f6b5e"), Vector3(1.0, 0.3, 1.0), Vector3(0, 0.12, 0), Vector3.ZERO, 0.07)
	var y := 0.27
	while y < height:
		Craft.block(n, _stone(["#827d6e", "#746f62"]), Vector3(0.74, 0.36, 0.74), Vector3(0, y + 0.18, 0), Vector3(0, _rng.randf_range(-5, 5), 0), 0.07)
		y += 0.37
	Craft.block(n, Craft.mat("stone", "#918b7a"), Vector3(0.95, 0.2, 0.95), Vector3(0, y + 0.08, 0), Vector3.ZERO, 0.06)
	y += 0.18
	var iron := Craft.mat("iron", "#3a3430")
	for ring: Vector2 in [Vector2(0.27, 0.05), Vector2(0.36, 0.3), Vector2(0.4, 0.5)]:
		Craft.tube(n, iron, Craft.circle_points(Vector3(0, y + ring.y, 0), ring.x, 0.0, TAU, 12), 0.035, 5)
	for i in 6:
		var a := TAU * i / 6.0
		Craft.tube(n, iron, [Vector3(cos(a) * 0.25, y, sin(a) * 0.25), Vector3(cos(a) * 0.42, y + 0.56, sin(a) * 0.42)], 0.03, 5)
	Craft.solid(n, Vector3(0, height * 0.5, 0), Vector3(0.9, height, 0.9))
	_fire(at + Vector3(0, y + 0.12, 0), 0.62)
	if lit:
		_glow(at + Vector3(0, y + 1.0, 0), "#ffab4a", 2.6, 9.5)


## Chama de gomos que sobe e balança (fogo próprio, sem partícula pesada).
func _fire(at: Vector3, size: float) -> void:
	for layer: Array in [["#ff7a1e", 1.0, 2.0], ["#ffc64a", 0.62, 2.8]]:
		var flame := Craft.lathe(self, Craft.mat("glow", layer[0], layer[2]), [Vector2(0.0, 0.0), Vector2(0.34, 0.12), Vector2(0.4, 0.34), Vector2(0.22, 0.78), Vector2(0.07, 1.12), Vector2(0.0, 1.3)], at, 7)
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.scale = Vector3.ONE * size * float(layer[1])
		flame.set_meta("live", true)
		_flames.append([flame, size * float(layer[1]), _rng.randf() * 9.0])

var _flames: Array = []
var _far_clock := 0.0


func _process(delta: float) -> void:
	super(delta)
	_far_clock += delta
	for f: Array in _flames:
		var t := _far_clock * 9.0 + float(f[2])
		(f[0] as Node3D).scale = Vector3(1.0 + sin(t * 1.3) * 0.08, 1.0 + sin(t) * 0.12 + sin(t * 2.3) * 0.07, 1.0 - sin(t * 1.3) * 0.08) * float(f[1])
		(f[0] as Node3D).rotation.z = sin(t * 0.7) * 0.09


## Hera: folhas soltas grudadas numa parede. `spots`: [centro, para fora, meia largura, meia altura].
func _ivy(root: Node3D, spots: Array, density := 26.0, flower := "") -> void:
	var tools := {}
	for hex: String in ["#4f8a3a", "#3c7431", "#6ba544"] + ([flower] if not flower.is_empty() else []):
		tools[hex] = SurfaceTool.new()
		(tools[hex] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
	for spot: Array in spots:
		var out: Vector3 = (spot[1] as Vector3).normalized()
		var side := Vector3.UP.cross(out).normalized() if absf(out.y) < 0.9 else Vector3.RIGHT
		var up := out.cross(side)
		for i in int(float(spot[2]) * float(spot[3]) * density):
			var u := _rng.randf_range(-1.0, 1.0)
			var v := _rng.randf_range(-1.0, 1.0)
			if u * u + v * v * 0.8 > 1.0 + sin(u * 9.0) * 0.25:
				continue
			var at: Vector3 = (spot[0] as Vector3) + side * u * float(spot[2]) + up * v * float(spot[3]) + out * _rng.randf_range(0.02, 0.2)
			var bloom := not flower.is_empty() and _rng.randf() < 0.05
			var s := _rng.randf_range(0.17, 0.3) * (0.8 if bloom else 1.0)
			var turn := _rng.randf_range(-0.9, 0.9)
			var a := (side * cos(turn) + up * sin(turn)) * s
			var b := (up * cos(turn) - side * sin(turn)) * s
			var lean := out * s * _rng.randf_range(0.15, 0.6)
			var normal := (out + Vector3(0, 0.5, 0) + side * _rng.randf_range(-0.3, 0.3)).normalized()
			var st: SurfaceTool = tools[flower if bloom else ["#4f8a3a", "#3c7431", "#6ba544"][_rng.randi() % 3]]
			for p: Vector3 in [at - b, at + a * 0.75 + lean, at + b, at - b, at + b, at - a * 0.75 + lean]:
				st.set_normal(normal)
				st.set_uv(Vector2.ZERO)
				st.add_vertex(p)
	for hex: String in tools:
		var mi := MeshInstance3D.new()
		mi.mesh = (tools[hex] as SurfaceTool).commit()
		mi.material_override = Craft.mat("cloth", hex)
		if mi.mesh.get_surface_count() > 0:
			root.add_child(mi)


## Fita de pano ao longo de um caminho; `across` é a direção da largura.
func _ribbon(path: Array, across: Vector3, width: float, hex: String, trim := "#e8f0f6", sway := 0.10) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var half := across.normalized() * width * 0.5
	for i in path.size() - 1:
		for k in 6:
			var u0 := k / 6.0
			var u1 := (k + 1) / 6.0
			for q: Vector2 in [Vector2(u0, i), Vector2(u1, i), Vector2(u0, i + 1), Vector2(u1, i), Vector2(u1, i + 1), Vector2(u0, i + 1)]:
				st.set_uv(Vector2(q.x, q.y / (path.size() - 1)))
				st.add_vertex((path[int(q.y)] as Vector3) + half * (q.x * 2.0 - 1.0))
	st.generate_normals()
	var m := ShaderMaterial.new()
	m.shader = RIBBON
	m.set_shader_parameter("cloth", Color(hex))
	m.set_shader_parameter("trim", Color(trim))
	m.set_shader_parameter("sway", sway)
	var length := 0.0
	for i in path.size() - 1:
		length += (path[i] as Vector3).distance_to(path[i + 1])
	m.set_shader_parameter("length_m", length)
	m.set_shader_parameter("width_m", width)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	add_child(mi)


## Cordão de bandeirinhas entre dois pontos.
func _pennants(root: Node3D, a: Vector3, b: Vector3, colors: Array, sag := 1.0) -> void:
	var line := Craft.arc_points(a, (a + b) * 0.5 - Vector3(0, sag * 2.0, 0), b, maxi(8, int(a.distance_to(b) / 1.1)))
	Craft.tube(root, Craft.mat("cloth", "#b99f72"), line, 0.022, 4)
	for i in range(1, line.size() - 1):
		var p: Vector3 = line[i]
		var along := ((line[i + 1] as Vector3) - (line[i - 1] as Vector3)).normalized() * 0.22
		Craft.cloth(root, Craft.mat("cloth", colors[i % colors.size()]), [[p - along, p, p + along], [p - along * 0.5 - Vector3(0, 0.32, 0), p - Vector3(0, 0.34, 0), p + along * 0.5 - Vector3(0, 0.32, 0)], [p - along * 0.04 - Vector3(0, 0.62, 0), p - Vector3(0, 0.62, 0), p + along * 0.04 - Vector3(0, 0.62, 0)]])


## Cristais facetados saindo do chão, com luz própria.
func _crystals(root: Node3D, at: Vector3, size: float, lit := true) -> void:
	var n := Craft.node(root, at, _rng.randf() * TAU)
	for i in 7:
		var a := TAU * i / 6.0
		var tall := size * (1.5 if i == 6 else _rng.randf_range(0.6, 1.05))
		var r := tall * 0.17
		var c := Craft.lathe(n, Craft.mat("glow", ["#38c8f0", "#5fe0ff", "#26a8dc"][i % 3], 0.75), [Vector2(0.0, -0.3), Vector2(r * 0.8, -0.3), Vector2(r, tall * 0.68), Vector2(r * 0.55, tall * 0.86), Vector2(0.0, tall)],
				Vector3.ZERO if i == 6 else Vector3(cos(a), 0, sin(a)) * size * 0.3, 6)
		if i < 6:
			c.rotation = Vector3(sin(a) * 0.55, a, -cos(a) * 0.55)
	Craft.solid(n, Vector3(0, size * 0.5, 0), Vector3(size * 0.7, size, size * 0.7))
	if lit:
		_glow(at + Vector3(0, size * 0.9, 0.3), "#43d3ff", 1.9, 6.5)


func _candles(root: Node3D, at: Vector3, count := 4) -> void:
	for i in count:
		var p := at + Vector3(_rng.randf_range(-0.4, 0.4), 0, _rng.randf_range(-0.4, 0.4))
		p.y = WorldTerrain.height_at(p.x, p.z)
		var tall := _rng.randf_range(0.2, 0.5)
		Craft.lathe(root, Craft.mat("glow", "#f0e3a8", 0.35), [Vector2(0.0, 0.0), Vector2(0.09, 0.0), Vector2(0.075, tall), Vector2(0.0, tall)], p, 7)
		Craft.lathe(root, Craft.mat("glow", "#ffd66a", 2.6), [Vector2(0.0, tall), Vector2(0.045, tall + 0.07), Vector2(0.0, tall + 0.2)], p, 6)


## Laje solta, assentada no relevo.
func _flag(root: Node3D, x: float, z: float, r: float, tones: Array, sides := 7) -> void:
	var at := _g(x, z, 0.03)
	var s := Craft.lathe(root, _stone(tones), [Vector2(0.0, -0.25), Vector2(r, -0.25), Vector2(r, 0.03), Vector2(r - 0.07, 0.08), Vector2(0.0, 0.09)], at, sides)
	var up := WorldTerrain.normal_at(x, z)
	s.basis = Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, _rng.randf() * TAU)


func _boulders(root: Node3D, spots: Array) -> void:
	for spot: Array in spots:
		var at := _g(spot[0], spot[1], -0.25)
		var size := float(spot[2])
		var mi := MeshInstance3D.new()
		mi.mesh = Stylized.rock(_rng.randi() % 3, Vector3(1.7, 1.25, 1.4) * size, false, Color("#c3c4bd"))
		mi.position = at
		mi.rotation.y = _rng.randf() * TAU
		root.add_child(mi)
		Craft.solid(mi, Vector3(0, size * 0.5, 0), Vector3(1.25, 1.0, 1.0) * size)


## Passarinho dourado pousado.
func _bird(root: Node3D, at: Vector3, yaw: float) -> void:
	var n := Craft.node(root, at, yaw)
	var gold := Craft.mat("", "#e2ab35")
	Craft.ball(n, gold, Vector3(0, 0.2, 0), 0.15, Vector3(0.85, 0.95, 1.35))
	Craft.ball(n, gold, Vector3(0, 0.4, 0.16), 0.1)
	Craft.lathe(n, Craft.mat("", "#8a5a20"), [Vector2(0.035, 0.0), Vector2(0.0, 0.1)], Vector3(0, 0.4, 0.25), 5).rotation.x = PI * 0.5
	Craft.block(n, Craft.mat("", "#bd8424"), Vector3(0.12, 0.03, 0.32), Vector3(0, 0.2, -0.3), Vector3(-18, 0, 0), 0.01)

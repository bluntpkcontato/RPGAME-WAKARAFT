extends RefCounted
## Desenho dos poderes próprios de cada mob (game_data: "echo", "pool", "trap", "call", "blink" e "fx").
## Só aparência, em todas as máquinas; quem decide dano, prisão e lentidão é enemy.gd, no anfitrião.

const HeroGhost = preload("res://scripts/player/hero_ghost.gd")   # o vulto serve para qualquer corpo
const O = preload("res://scripts/combat/organic_fx.gd")
const FlameBed = preload("res://scripts/combat/flame_bed.gd")
const VfxPool = preload("res://scripts/combat/vfx_pool.gd")
const DesertArt = preload("res://scripts/world/desert_mesh.gd")
const GEL_DARK := Color(0.2, 0.32, 0.1, 0.5)
const BURNT := Color(0.18, 0.09, 0.04, 0.65)

static var _made := {}


static func _c() -> GDScript:      # creature_fx.gd chama este arquivo: carregado na hora para não dar volta
	return load("res://scripts/combat/creature_fx.gd")


static func _solid(key: String, mesh: Mesh, color: Color) -> Mesh:
	if not _made.has(key):
		(mesh as PrimitiveMesh).material = _c()._snow_mat(color)
		_made[key] = mesh
	return _made[key]


static func _ball(key: String, radius: float, color: Color, tall := 1.0) -> Mesh:
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0 * tall
	ball.radial_segments = 8
	ball.rings = 5
	return _solid(key, ball, color)


## Some quando o dono morre ou quando acaba o tempo.
static func _live(node: Node3D, owner: Node3D, seconds: float, fade := 0.3) -> void:
	# em "meta" para a poça renovada continuar valendo, agora por conta de quem a renovou
	node.set_meta("who", weakref(owner))
	node.set_meta("until", Time.get_ticks_msec() + int(seconds * 1000.0))
	var watch := node.create_tween().set_loops()
	watch.tween_interval(0.1)
	watch.tween_callback(func() -> void:
		var alive: Variant = (node.get_meta("who") as WeakRef).get_ref()
		if Time.get_ticks_msec() < int(node.get_meta("until")) and alive is Node and (alive as Node).is_inside_tree():
			return
		watch.kill()
		node.remove_from_group("gel_pools")
		var out := node.create_tween()
		out.tween_property(node, "scale", Vector3(0.02, 0.02, 0.02), fade)
		out.tween_callback(node.queue_free))


## Projéteis e golpes com desenho próprio. Devolve false se não for daqui.
static func spell(parent: Node, enemy: Node3D, fx: String, origin: Vector3, forward: Vector3, length: float) -> bool:
	var size := clampf(float((enemy.get("data") as Dictionary).get("scale", 1.0)), 0.8, 2.2) if is_instance_valid(enemy) else 1.0
	match fx:
		"web_shot":
			var start := origin + forward * 0.7 * size + Vector3.UP * 0.55 * size
			var end := WorldTerrain.snap(origin + forward * length) + Vector3.UP * 0.12
			_c()._throw(parent, _ball("silk", 0.24, Color("eef0f4")), start, end, 30.0, 0.03, func() -> void:
				web(parent, end, 1.25 * size, 2.0)
				O.dust(parent, end, 4, 0.8, Color("f0f2f6"), 1.0, 0.7), "swoop")
			return true
		"tongue":
			_tongue(parent, enemy, origin + forward * 0.42 * size + Vector3.UP * 0.4 * size, forward, maxf(length - 0.42 * size, 0.5))
			return true
	return false


static func _tongue(parent: Node, enemy: Node3D, start: Vector3, forward: Vector3, length: float) -> void:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = start
	root.look_at(start + forward, Vector3.UP)
	var rope := CylinderMesh.new()
	rope.top_radius = 0.09
	rope.bottom_radius = 0.14
	rope.height = 1.0
	rope.radial_segments = 7
	var strip := MeshInstance3D.new()
	strip.mesh = _solid("tongue", rope, Color("e0607c"))
	strip.rotation.x = -PI / 2.0
	var tip := MeshInstance3D.new()
	tip.mesh = _ball("tongue_tip", 0.23, Color("f07c94"))
	for piece: MeshInstance3D in [strip, tip]:
		_c()._ink(piece)
		root.add_child(piece)
	var reach := func(far: float) -> void:
		strip.scale = Vector3(1.0, maxf(far, 0.05), 1.0)
		strip.position = Vector3(0, 0, -far * 0.5)
		tip.position = Vector3(0, 0, -far)
	reach.call(0.1)
	var go := root.create_tween()
	go.tween_method(reach, 0.1, length, 0.07)
	go.tween_callback(func() -> void: O.shards(parent, start + forward * length, Vector3.UP, Color("b8ec6a"), 6, 2.4, 0.7))
	go.tween_interval(0.05)
	go.tween_method(reach, length, 0.1, 0.24).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	go.tween_callback(root.queue_free)


## Teia aberta no chão: raios e três voltas de fio.
static func web(parent: Node, at: Vector3, radius: float, seconds: float) -> void:
	if not _made.has("web"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var strand := func(a: Vector3, b: Vector3) -> void:
			var side := (b - a).cross(Vector3.UP).normalized() * 0.022
			for p: Vector3 in [a - side, b - side, b + side, a - side, b + side, a + side]:
				st.set_normal(Vector3.UP)
				st.add_vertex(p)
		for i in 9:
			var here := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 9.0)
			var next := Vector3.FORWARD.rotated(Vector3.UP, TAU * (i + 1) / 9.0)
			strand.call(Vector3.ZERO, here * (1.0 if i % 2 == 0 else 0.86))
			for ring: float in [0.3, 0.55, 0.8]:
				var sag := (here + next) * 0.5 * ring * 0.86
				strand.call(here * ring, sag)
				strand.call(sag, next * ring)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color("e8ecf2")
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		st.set_material(mat)
		_made["web"] = st.commit()
	var net := MeshInstance3D.new()
	net.mesh = _made["web"]
	net.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(net)
	net.global_position = WorldTerrain.snap(at) + Vector3.UP * 0.09
	net.rotation.y = randf() * TAU
	net.scale = Vector3(0.1, 1.0, 0.1)
	var tween := net.create_tween()
	tween.tween_property(net, "scale", Vector3(radius, 1.0, radius), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(seconds)
	tween.tween_property(net, "scale", Vector3(0.05, 1.0, 0.05), 0.25)
	tween.tween_callback(net.queue_free)


## Zonas que estouram depois do golpe. Devolve false se não for daqui.
static func echo(parent: Node, enemy: Node3D, fx: String, at: Vector3, wait: float, zone: float) -> bool:
	var from := enemy.global_position if is_instance_valid(enemy) else at
	var who: WeakRef = weakref(enemy)      # ele pode morrer com o poder no ar
	var stand := func() -> Vector3:
		var alive: Variant = who.get_ref()
		return (alive as Node3D).global_position if alive is Node3D and (alive as Node3D).is_inside_tree() else from
	match fx:
		"bomb":      # sai da mão, quica o pavio e explode quando o aviso fecha
			var fly := minf(wait * 0.6, 0.6)
			var start := from + Vector3.UP * 1.5
			var land := at + Vector3.UP * 0.2
			_c()._throw(parent, _ball("bomb", 0.24, Color("33302e")), start, land, start.distance_to(land) / fly, 0.28, func() -> void:
				var shell := MeshInstance3D.new()
				shell.mesh = _ball("bomb", 0.24, Color("33302e"))
				_c()._ink(shell)
				parent.add_child(shell)
				shell.global_position = land
				var fuse := shell.create_tween().set_loops()
				fuse.tween_callback(func() -> void: O.sparks(parent, land + Vector3.UP * 0.28, Vector3.UP, Color("ffcf5a"), 3, 2.2))
				fuse.tween_property(shell, "scale", Vector3.ONE * 1.18, 0.05)
				fuse.tween_property(shell, "scale", Vector3.ONE, 0.05)
				_c()._delayed(shell, wait - fly, shell.queue_free), "ember_lunge")
			_c()._delayed(parent, wait, func() -> void:
				O.fire(parent, at + Vector3.UP * 0.3, Vector3.UP, 12, 4.4, 0.55)
				O.shards(parent, at + Vector3.UP * 0.2, Vector3.UP, Color("4a4038"), 12, 5.5, 1.0)
				O.dust(parent, at, 9, zone * 0.8, Color("6e625a"), 2.2, 1.3)
				O.shockwave(parent, at, zone, Color("ffa040"), {"time": 0.3, "scorch": 0.7, "dark": BURNT})
				parent.get_tree().call_group("game_camera", "shake", 0.1))
		"egg":       # a Rainha cospe sacos para o alto: caem e estouram em peçonha
			_c()._delayed(parent, maxf(wait - 0.6, 0.0), func() -> void:
				var start: Vector3 = stand.call() + Vector3.UP * 1.8
				_c()._throw(parent, _ball("egg", 0.3, Color("dfe8b4"), 1.3), start, at + Vector3.UP * 0.2, start.distance_to(at) / 0.6, 0.5, func() -> void:
					O.shards(parent, at + Vector3.UP * 0.15, Vector3.UP, Color("e6efc0"), 7, 3.4, 0.9)
					O.shards(parent, at + Vector3.UP * 0.1, Vector3.UP, Color("8fd45a"), 8, 3.0, 0.9)
					O.shockwave(parent, at, zone, Color("b8ec6a"), {"time": 0.3, "scorch": 0.5, "dark": GEL_DARK}), "swoop"))
		"stone":     # pedra do teto da mina
			_c()._delayed(parent, maxf(wait - 0.45, 0.0), func() -> void:
				_c()._throw(parent, _ball("stone", 0.62, Color("8a7a68"), 0.85), at + Vector3(0.8, 8.5, -0.5), at + Vector3.UP * 0.35, 19.0, 0.0, func() -> void:
					O.shards(parent, at + Vector3.UP * 0.2, Vector3.UP, Color("9c8b76"), 11, 4.2, 1.2)
					O.dust(parent, at, 7, zone * 0.8, Color("b8a07e"), 2.0, 1.2)
					O.shockwave(parent, at, zone, Color("e0cda8"), {"time": 0.28, "cracks": 0.7, "scorch": 0.3})
					parent.get_tree().call_group("game_camera", "shake", 0.08), "lunge"))
		"rift":      # rasgo roxo que se abre onde o Espreitador passou
			_c()._delayed(parent, maxf(wait - 0.3, 0.0), func() -> void: O.converge(parent, at + Vector3.UP * 0.7, Color("8a5cff"), 9, 1.2, 0.3))
			_c()._delayed(parent, wait, func() -> void:
				O.beam(parent, at, Vector3.UP, 2.6, Color("f0e4ff"), Color("7a3cf0"), 0.42)
				O.embers(parent, at, Color("a884ff"), 10, 2.6, 0.7)
				O.shockwave(parent, at, zone, Color("8a5cff"), {"time": 0.3, "cracks": 0.8, "scorch": 0.5, "dark": Color(0.14, 0.06, 0.24, 0.6)}))
		"echo_blade":   # o eco que ficou para trás repete o golpe
			if is_instance_valid(enemy) and Time.get_ticks_msec() >= int(enemy.get_meta("echo_left_at", 0)):
				enemy.set_meta("echo_left_at", Time.get_ticks_msec() + int(wait * 700.0))
				HeroGhost.leave(enemy, Color(0.62, 0.42, 1.0, 1.0), wait + 0.3)
			_c()._delayed(parent, wait, func() -> void:
				O.shockwave(parent, at, zone, Color("a884ff"), {"time": 0.28, "scorch": 0.35, "dark": Color(0.14, 0.06, 0.24, 0.6)})
				O.beam(parent, at + Vector3(-0.7, 0.5, 0.2), Vector3(1.4, 0.7, -0.4), 1.6, Color("f0e4ff"), Color("7a3cf0"), 0.2)
				O.embers(parent, at, Color("a884ff"), 6, 1.8, 0.6))
		"sunball":   # a bola em si é uma só (roll_sun); aqui, o que ela levanta em cada trecho
			_c()._delayed(parent, wait, func() -> void:
				O.dust(parent, at, 4, zone * 0.7, Color("e8ac66"), 1.6, 0.8)
				O.embers(parent, at + Vector3.UP * 0.2, Color("ffb63c"), 5, 1.8, 0.6))
		"sunspear":  # lança de luz que brota do chão com base de pedra lavrada
			_c()._delayed(parent, wait, func() -> void:
				_rise(parent, at, "sunspear", 0.12, 0.42, 2.4)
				O.beam(parent, at, Vector3.UP, 2.9, Color("fff3c0"), Color("ffb02e"), 0.30)
				O.embers(parent, at, Color("ffd45a"), 6, 2.2, 0.6)
				O.shockwave(parent, at, zone, Color("ffc63c"), {"time": 0.24, "cracks": 0.6, "scorch": 0.3}))
		"wraps":     # faixas da múmia furam a areia, se enroscam e puxam para baixo
			_c()._delayed(parent, maxf(wait - 0.22, 0.0), func() -> void: _rise(parent, at, "wraps", 0.22, 0.55, 1.9 * zone / 1.22))
			_c()._delayed(parent, wait, func() -> void:
				O.dust(parent, at, 5, zone * 0.7, Color("e8c48a"), 1.8, 0.9)
				O.embers(parent, at + Vector3.UP * 0.3, Color("ffb43c"), 5, 1.6, 0.7)
				O.shockwave(parent, at, zone, Color("ffc86a"), {"time": 0.26, "scorch": 0.3, "dark": BURNT}))
		"geyser":    # a areia ferve e explode para cima em coluna
			_c()._delayed(parent, wait, func() -> void:
				_rise(parent, at, "geyser", 0.10, 0.50, 1.35 * zone)
				_sand_jet(parent, at, zone)
				O.shockwave(parent, at, zone, Color("f2b468"), {"time": 0.3, "cracks": 0.5, "scorch": 0.25})
				parent.get_tree().call_group("game_camera", "shake", 0.07))
		"glass":     # onde o olhar bateu a areia derrete e sobe em vidro
			_c()._delayed(parent, maxf(wait - 0.25, 0.0), func() -> void: O.embers(parent, at + Vector3.UP * 0.1, Color("ffb45a"), 6, 1.6, 0.4))
			_c()._delayed(parent, wait, func() -> void:
				_rise(parent, at, "glass", 0.09, 0.62, 1.55 * zone / 0.92)
				O.shards(parent, at + Vector3.UP * 0.4, Vector3.UP, Color("a8fff0"), 8, 4.2, 0.8)
				O.shockwave(parent, at, zone, Color("58f0d8"), {"time": 0.26, "cracks": 0.7, "scorch": 0.4, "dark": BURNT}))
		"plumes":    # penas com ponta de osso caem de pé e fincam na areia
			for k in 3:
				_c()._delayed(parent, maxf(wait - 0.30 + 0.05 * k, 0.0), func() -> void: _plume(parent, at + Vector3(cos(k * 2.1), 0, sin(k * 2.1)) * zone * 0.42, k))
			_c()._delayed(parent, wait, func() -> void:
				O.dust(parent, at, 5, zone * 0.7, Color("e8c48a"), 1.6, 0.8)
				O.shockwave(parent, at, zone, Color("ecd6a4"), {"time": 0.24, "cracks": 0.4, "scorch": 0.2}))
		"dustdevil": # o redemoinho nasce onde a pessoa pisou e varre o lugar
			_c()._delayed(parent, maxf(wait - 0.28, 0.0), func() -> void: O.converge(parent, at + Vector3.UP * 0.4, Color("ffcf8a"), 8, 1.4, 0.28))
			_c()._delayed(parent, wait, func() -> void:
				_rise(parent, at, "dustdevil", 0.16, 0.70, 2.5 * zone / 1.25)
				O.dust(parent, at, 9, zone * 0.9, Color("eec27e"), 3.0, 1.0)
				O.shockwave(parent, at, zone, Color("ffcf8a"), {"time": 0.30, "scorch": 0.2}))
		"eye_sweep": # o raio acompanha as zonas de um lado ao outro
			_c()._delayed(parent, wait, func() -> void:
				var eye: Vector3 = stand.call() + Vector3.UP * 1.3
				var way := at + Vector3.UP * 0.1 - eye
				O.beam(parent, eye, way, way.length(), Color("fff2cc"), Color("ff3a1c"), 0.26)
				O.sparks(parent, at + Vector3.UP * 0.1, Vector3.UP, Color("ff8a3c"), 4, 3.0)
				O.shockwave(parent, at, zone * 0.8, Color("ff7a3c"), {"time": 0.22, "scorch": 0.55, "dark": BURNT}))
		_:
			return false
	return true


## Bola de sol do escaravelho: rola em linha pelos pontos e se parte no último.
static func roll_sun(parent: Node, enemy: Node3D, points: PackedVector3Array, delays: PackedFloat32Array, zone: float) -> void:
	if points.is_empty():
		return
	var ball := MeshInstance3D.new()
	ball.mesh = _shape("sunball")
	_c()._ink(ball)
	parent.add_child(ball)
	var r := 0.62 * zone
	ball.scale = Vector3.ONE * r
	var start := points[0]
	if is_instance_valid(enemy):
		start = enemy.global_position.lerp(points[0], 0.45)
	ball.global_position = start + Vector3.UP * r
	var spin := points[points.size() - 1] - start
	spin = spin.cross(Vector3.UP).normalized() * -1.0 if spin.length() > 0.1 else Vector3.RIGHT
	var move := ball.create_tween()
	var from := start
	var clock := 0.0
	for i in points.size():
		var a := from
		var b := points[i]
		var time := maxf(delays[i] - clock, 0.03)
		var turn := ball.basis.orthonormalized()
		var far := a.distance_to(b)
		move.tween_method(func(u: float) -> void:
			ball.global_position = a.lerp(b, u) + Vector3.UP * r * (1.0 + 0.10 * absf(sin(u * PI)))
			ball.basis = (Basis(spin, (float(i) * 1.5 + u * far) / r) * Basis.IDENTITY).scaled(Vector3.ONE * r), 0.0, 1.0, time)
		from = b
		clock = delays[i]
	move.tween_callback(func() -> void:
		O.shards(parent, from + Vector3.UP * r, Vector3.UP, Color("c98a45"), 10, 4.6, 1.0)
		O.fire(parent, from + Vector3.UP * 0.3, Vector3.UP, 7, 3.2, 0.45)
		O.shockwave(parent, from, zone * 1.1, Color("ffb63c"), {"time": 0.3, "cracks": 0.5, "scorch": 0.5, "dark": BURNT})
		ball.queue_free())


## Jato de areia: miolo grosso que sobe reto, saia que abre e torrões que caem em arco.
static func _sand_jet(parent: Node, at: Vector3, zone: float) -> void:
	var pool := O._pool(parent)
	if pool == null:
		return
	for i in 15:
		var f := i / 14.0
		var turn := i * 2.4
		var out := Vector3(cos(turn), 0, sin(turn))
		var tone := Color("cf8a4a").lerp(Color("f7cf94"), f)
		pool.emit(VfxPool.DUST, at + out * 0.28 * zone * (1.0 - f) + Vector3.UP * 0.15, out * lerpf(1.7, 0.35, f) + Vector3.UP * lerpf(3.0, 11.5, f),
				lerpf(0.75, 0.95, f), lerpf(0.62, 0.40, f) * zone, tone, -9.0, 1.7, 1.9)
	for i in 9:
		var turn := i * 2.1
		pool.emit(VfxPool.SHARD, at + Vector3.UP * 0.2, Vector3(cos(turn) * 2.6, 6.0 + 3.2 * absf(sin(i * 1.9)), sin(turn) * 2.6), 1.0,
				0.13 + 0.05 * float(i % 3), Color(["c98246", "dc9a58", "edb878"][i % 3]), -15.0, 0.4, 1.0, 0.38)


## Uma pena de osso que cai girando, finca, treme e se desfaz.
static func _plume(parent: Node, at: Vector3, turn: int) -> void:
	var node := MeshInstance3D.new()
	node.mesh = _shape("plumes")
	_c()._ink(node)
	parent.add_child(node)
	node.global_position = at + Vector3(0.5, 6.5, -0.4)
	node.rotation = Vector3(0.16, turn * 2.1, -0.12)
	var t := node.create_tween()
	t.tween_property(node, "global_position", at - Vector3.UP * 0.12, 0.26).set_ease(Tween.EASE_IN)
	t.tween_property(node, "rotation:z", 0.07, 0.05)
	t.tween_property(node, "rotation:z", -0.12, 0.07)
	t.tween_interval(0.45)
	t.tween_property(node, "scale", Vector3(1.0, 0.02, 1.0), 0.2)
	t.tween_callback(node.queue_free)


## Sobe do chão, segura e volta a afundar.
static func _rise(parent: Node, at: Vector3, key: String, up: float, hold: float, size: float) -> void:
	var node := MeshInstance3D.new()
	node.mesh = _shape(key)
	if key != "geyser":      # areia é macia: sem contorno
		_c()._ink(node)
	parent.add_child(node)
	node.global_position = at - Vector3.UP * 0.05
	node.rotation.y = randf() * TAU
	node.scale = Vector3(0.6, 0.02, 0.6) * size
	var t := node.create_tween()
	t.tween_property(node, "scale", Vector3(1.0, 1.08, 1.0) * size, up).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if key in ["wraps", "dustdevil"]:
		t.tween_property(node, "rotation:y", node.rotation.y + (1.5 if key == "wraps" else -15.0), hold)
	else:
		t.tween_interval(hold * 0.4)
	t.tween_property(node, "scale", Vector3(0.85 if key == "wraps" else 1.3, 0.02, 0.85 if key == "wraps" else 1.3) * size, 0.22).set_ease(Tween.EASE_IN)
	t.tween_callback(node.queue_free)


## Malhas dos poderes do deserto, feitas uma vez. Altura 1 = tamanho pedido.
static func _shape(key: String) -> Mesh:
	if _made.has(key):
		return _made[key]
	var a := DesertArt.new()
	match key:
		"sunball":      # esterco e areia socados, rachados, com o sol por dentro
			a.gem(Vector3.ZERO, Vector3.ONE * 0.93, "ffb02e", 12)
			for i in 26:
				var y := 1.0 - 2.0 * (i + 0.5) / 26.0
				var w := sqrt(1.0 - y * y)
				var d := Vector3(cos(i * 2.4) * w, y, sin(i * 2.4) * w)
				var rot := Basis(Quaternion(Vector3.UP, d))
				a.taper(d * 0.80, Vector2(0.27, 0.25), Vector2(0.19, 0.17), 0.23, ["b8763a", "9a5c2c", "d09248"][i % 3], 5, i * 1.3, rot)
		"sunspear":
			a.taper(Vector3.ZERO, Vector2(0.17, 0.17), Vector2(0.11, 0.11), 0.16, "c98a45", 6)
			a.taper(Vector3.UP * 0.14, Vector2(0.125, 0.125), Vector2(0.10, 0.10), 0.05, "11868b", 6)
			a.taper(Vector3.UP * 0.18, Vector2(0.060, 0.060), Vector2(0.045, 0.045), 0.42, "ffd45a", 6)
			a.taper(Vector3.UP * 0.58, Vector2(0.050, 0.03), Vector2(0.135, 0.035), 0.10, "fff0b0", 4)
			a.taper(Vector3.UP * 0.68, Vector2(0.135, 0.035), Vector2(0.004, 0.004), 0.32, "fff7d8", 4)
		"wraps":        # faixas largas em caracol, com a borda puída e a ponta solta
			for k in 4:
				var t0 := TAU * k / 4.0
				var high := 0.70 + 0.30 * float(k % 2)
				var spot := func(j: int, w: float) -> Vector3:
					var f := j / 16.0
					var turn := t0 + f * 4.3
					var far := 0.47 - 0.20 * f + 0.05 * sin(f * 9.0 + k)
					var wide := (0.088 - 0.03 * f) * (1.0 + 0.16 * sin(j * 2.7 + k))
					return Vector3(cos(turn) * far, f * high + w * wide, sin(turn) * far) + Vector3(cos(turn), 0, sin(turn)) * w * 0.035
				for i in 16:
					var tip := 0.15 if i == 15 else 1.0
					var hex: String = ["e2c98f", "d2b077", "efdcab", "c9a873"][(i / 2 + k) % 4]
					a.quad(spot.call(i, -1.0), spot.call(i + 1, -tip), spot.call(i + 1, 0.55 * tip), spot.call(i, 0.55), hex)
					a.quad(spot.call(i, 0.55), spot.call(i + 1, 0.55 * tip), spot.call(i + 1, tip), spot.call(i, 1.0), "9c7a4c")
			for i in 11:
				a.gem(Vector3(cos(i * 0.571), 0, sin(i * 0.571)) * 0.50, Vector3(0.12, 0.07 + 0.03 * (i % 3), 0.11), ["e8ac66", "f0b970"][i % 2], 6)
		"glass":        # moita de vidro: uma lasca alta e as outras abrindo em volta, com base de areia queimada
			for i in 8:
				var turn := i * 2.4
				var far := 0.0 if i == 0 else 0.13 + 0.030 * i
				var high := 1.0 if i == 0 else 0.42 + 0.30 * absf(sin(i * 1.9))
				var foot := Vector3(cos(turn) * far, 0, sin(turn) * far)
				var way := (Vector3(cos(turn), 0, sin(turn)) * far * 1.5 + Vector3.UP * high)
				var r := 0.105 if i == 0 else 0.075
				a.rod(foot - way * 0.05, foot + way * 0.14, r * 1.4, r * 1.1, "7a4a2c", 6)
				a.rod(foot + way * 0.12, foot + way * 0.55, r, r * 0.8, "2f9f96", 6)
				a.rod(foot + way * 0.55, foot + way * 0.82, r * 0.8, r * 0.5, "58d6c4", 6)
				a.rod(foot + way * 0.82, foot + way, r * 0.5, 0.003, "c8fff4", 6)
		"plumes":       # pena de pé: cálamo de osso para baixo, barbas roxas com ponta clara
			a.rod(Vector3.ZERO, Vector3.UP * 0.42, 0.012, 0.040, "ecd6a4", 6)
			a.rod(Vector3.UP * 0.42, Vector3.UP * 1.55, 0.040, 0.012, "d8b98a", 6)
			for i in 9:
				var y := 0.46 + 0.115 * i
				var w := 0.20 * sin(PI * (0.18 + 0.075 * i))
				for s: float in [-1.0, 1.0]:
					var hex: String = "ecd6a4" if i > 6 else ["3a2744", "5b4066", "4d3657"][i % 3]
					a.quad(Vector3(0, y, 0), Vector3(s * w, y + 0.11, 0.02), Vector3(s * w * 0.9, y + 0.22, 0.02), Vector3(0, y + 0.13, 0), hex)
		"dustdevil":
			load("res://scripts/enemies/mirage_beasts.gd").twister(a, 1.0, 0.30)
		"geyser":       # beira do buraco: torrões empurrados para fora (o jato em si é partícula)
			for i in 20:
				var turn := i * TAU / 20.0
				var far := 0.36 + 0.13 * float(i % 3)
				var big := 0.13 + 0.05 * sin(i * 2.3)
				a.gem(Vector3(cos(turn) * far, 0.02, sin(turn) * far), Vector3(big * 1.25, big * 0.75, big), ["d58a48", "e8ac66", "f0b970"][i % 3], 7, Basis(Vector3.UP, turn))
	var holder := Node3D.new()
	var node := a.finish(holder, key, DesertArt.paint())
	node.mesh.surface_set_material(0, node.material_override)
	_made[key] = node.mesh
	holder.free()
	return _made[key]


## Poça que fica: gosma que prende o pé ou rastro de fogo.
static func pool(parent: Node, enemy: Node3D, fx: String, points: PackedVector3Array, zone: float, seconds: float) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	for at in points:
		if fx == "fire":
			FlameBed.area(parent, at, zone, seconds, 0.6)
			continue
		# Já tem gosma aqui: ela dura mais, em vez de empilhar outra por cima.
		var old := _gel_around(parent, at, zone)
		if old != null:
			old.set_meta("who", weakref(enemy))
			old.set_meta("until", Time.get_ticks_msec() + int(seconds * 1000.0))
			continue
		var goo := MeshInstance3D.new()
		goo.mesh = _gel(at, zone)
		goo.set_meta("zone", zone)
		goo.add_to_group("gel_pools")
		goo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(goo)
		goo.global_position = at + Vector3.UP * 0.05
		goo.scale = Vector3(0.2, 1.0, 0.2)
		goo.create_tween().tween_property(goo, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_live(goo, enemy, seconds)
		var bubble := goo.create_tween().set_loops()
		bubble.tween_interval(0.45)
		bubble.tween_callback(func() -> void: O.embers(parent, at + Vector3.UP * 0.1, Color("c8f27a"), 2, 0.7, zone * 0.6, 0.9))


## Poça que já cobre inteira a que vai nascer (senão haveria dano fora do que se vê).
static func _gel_around(parent: Node, at: Vector3, zone: float) -> Node3D:
	for node: Node3D in parent.get_tree().get_nodes_in_group("gel_pools"):
		if node.global_position.distance_to(at) + zone <= float(node.get_meta("zone")) + 0.35:
			return node
	return null


## Gosma derramada: película fina que acompanha o chão, beirada torta e mais escura. Deixa ver o
## terreno, os pés e o aviso do golpe.
static func _gel(at: Vector3, zone: float) -> Mesh:
	var base := WorldTerrain.height_at(at.x, at.z)
	var twist := randf() * TAU
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STEPS := 28
	var rings := [[0.0, 0.02, Color("8fc24a", 0.30)], [0.62, 0.02, Color("7fb53e", 0.34)], [0.88, 0.05, Color("5f9a2c", 0.52)], [1.0, 0.0, Color("3c6b1c", 0.62)]]
	var spot := func(ring: int, i: int) -> void:
		var a := TAU * i / STEPS + twist
		var far := zone * float(rings[ring][0]) * (1.0 + 0.09 * sin(a * 3.0 + 0.6) + 0.06 * sin(a * 7.0))
		st.set_color(rings[ring][2])
		st.set_normal((Vector3(cos(a), 0, sin(a)) * (0.8 if ring > 1 else 0.1) + Vector3.UP).normalized())
		var x := cos(a) * far
		var z := sin(a) * far
		var ground := clampf(WorldTerrain.height_at(at.x + x, at.z + z) - base, -1.5, 1.5) if absf(at.y - base) < 1.0 else 0.0
		st.add_vertex(Vector3(x, float(rings[ring][1]) + ground, z))
	for ring in 3:
		for i in STEPS:
			for corner: Array in [[ring, i], [ring + 1, i], [ring + 1, i + 1], [ring, i], [ring + 1, i + 1], [ring, i + 1]]:
				spot.call(corner[0], corner[1])
	if not _made.has("gel"):
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 0.12
		mat.metallic_specular = 0.7
		# poças vizinhas viram uma mancha só: onde já tem gosma pintada, a outra não pinta de novo
		mat.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
		mat.stencil_flags = BaseMaterial3D.STENCIL_FLAG_READ | BaseMaterial3D.STENCIL_FLAG_WRITE
		mat.stencil_compare = BaseMaterial3D.STENCIL_COMPARE_NOT_EQUAL
		mat.stencil_reference = 7
		_made["gel"] = mat
	st.set_material(_made["gel"])
	return st.commit()


## Armadilha de urso: cai da mão, abre os dentes e fica. Devolve o nó para fechar depois.
static func trap(parent: Node, enemy: Node3D, at: Vector3, zone: float, arm: float, seconds: float) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = at + Vector3.UP * 0.06
	root.rotation.y = randf() * TAU
	var ring := TorusMesh.new()
	ring.inner_radius = 0.84
	ring.outer_radius = 1.0
	ring.rings = 14
	ring.ring_segments = 5
	var tooth := CylinderMesh.new()
	tooth.top_radius = 0.0
	tooth.bottom_radius = 0.09
	tooth.height = 0.34
	tooth.radial_segments = 4
	tooth.rings = 0
	for half: float in [0.0, PI]:
		var jaw := Node3D.new()
		jaw.name = "Jaw" if half == 0.0 else "Jaw2"
		jaw.rotation.y = half
		root.add_child(jaw)
		for k in 5:
			var a := deg_to_rad(18.0 + 36.0 * k)
			var fang := MeshInstance3D.new()
			fang.mesh = _solid("fang", tooth, Color("c4c8cc"))
			fang.position = Vector3(cos(a) * 0.92, 0.17, sin(a) * 0.92)
			jaw.add_child(fang)
	var hoop := MeshInstance3D.new()
	hoop.mesh = _solid("hoop", ring, Color("6c6258"))
	_c()._ink(hoop)
	root.add_child(hoop)
	root.scale = Vector3.ONE * 0.1
	var open := root.create_tween()
	open.tween_property(root, "scale", Vector3(zone, zone, zone), arm).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	open.tween_callback(func() -> void: O.sparks(parent, at + Vector3.UP * 0.2, Vector3.UP, Color("ffe29a"), 4, 2.4))
	_live(root, enemy, seconds)
	return root


static func trap_snap(parent: Node, node: Node3D, at: Vector3) -> void:
	O.sparks(parent, at + Vector3.UP * 0.4, Vector3.UP, Color("ffe29a"), 12, 4.6)
	O.dust(parent, at, 5, 0.7, Color("b39a7a"), 1.4, 0.8)
	if not is_instance_valid(node):
		return
	for jaw: Node in node.get_children():
		if str(jaw.name).begins_with("Jaw"):
			node.create_tween().tween_property(jaw, "rotation:x", -1.15, 0.07)
	_c()._delayed(node, 1.1, node.queue_free)


## Uivo: ondas saindo da cabeça; quem ouviu fica com brasas nas costas enquanto durar.
static func howl(parent: Node, wolves: Array[Node3D], seconds: float) -> void:
	if wolves.is_empty():
		return
	var head := wolves[0].global_position + Vector3.UP * 0.9
	for i in 3:
		_c()._delayed(parent, 0.17 * i, func() -> void:
			O.shockwave(parent, WorldTerrain.snap(head), 2.6 + 1.7 * i, Color("ffd9a0"), {"time": 0.55, "scorch": 0.0, "thickness": 0.1}))
	for wolf in wolves:
		O.dust(parent, wolf.global_position, 4, 0.7, Color("b8a07e"), 1.3, 0.8)
		var spark := wolf.create_tween().set_loops(int(seconds / 0.3))
		spark.tween_interval(0.3)
		spark.tween_callback(func() -> void: O.embers(parent, wolf.global_position + Vector3.UP * 0.8, Color("ff6a3c"), 3, 1.1, 0.4, 0.9))


static func blink(parent: Node, from: Vector3, to: Vector3) -> void:
	for at: Vector3 in [from, to]:
		O.dust(parent, at, 9, 0.8, Color("5a3c9c"), 1.8, 1.2)
		O.embers(parent, at + Vector3.UP * 0.6, Color("a884ff"), 14, 1.8, 0.7)
		O.shockwave(parent, WorldTerrain.snap(at), 1.5, Color("8a5cff"), {"time": 0.3, "scorch": 0.0})
	O.lightning(parent, from + Vector3.UP * 1.1, to + Vector3.UP * 1.1, Color("a884ff"))

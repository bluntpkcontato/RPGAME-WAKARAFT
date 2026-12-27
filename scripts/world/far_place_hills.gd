extends "res://scripts/world/far_place.gd"
## Colinas do Bule: relva aparada em redemoinhos (desenho do chão, em ground.gdshader)
## e uma casa-balão em forma de bule presa ao guincho, com bandeirinhas nos cabos.

const HOVER := Vector3(113.6, 5.9, 205.4)
var _pot: Node3D
var _drum: Node3D
var _tether: Node3D


func _build() -> void:
	_terrace()
	await WorldBuild.breathe()
	_winch(Vector3(118.5, 0, 211.0))
	await WorldBuild.breathe()
	_teapot()
	await WorldBuild.breathe()
	_trail_posts()
	await WorldBuild.breathe()
	_title(_g(103.0, 224.0, 2.4), "Colinas do Bule / Teapot Hills")
	await WorldBuild.breathe()


## Mirante calçado com mureta de pedras grandes, no fim da trilha.
func _terrace() -> void:
	var root := _part("Terrace")
	var c := Vector2(106.0, 229.0)
	var tones := ["#7f8a94", "#727d88", "#8d97a0"]
	for ring in 5:
		var r := ring * 1.25
		var count := maxi(1, int(TAU * r / 1.45))
		for i in count:
			var a := TAU * i / count + ring * 0.4
			_flag(root, c.x + cos(a) * r, c.y + sin(a) * r, _rng.randf_range(0.6, 0.76), tones, 6 + ring % 3)
	for i in 19:
		var a := lerpf(-0.95, PI + 0.95, i / 18.0)
		var at := _g(c.x + cos(a) * 6.5, c.y + sin(a) * 6.5, 0.32)
		Craft.block(root, _stone(tones), Vector3(0.95, 0.95, 1.3), at, Vector3(_rng.randf_range(-4, 4), -rad_to_deg(a) + _rng.randf_range(-6, 6), _rng.randf_range(-4, 4)), 0.16)
		Craft.solid(root, at, Vector3(1.15, 1.0, 1.15))
	for spot: Vector2 in [Vector2(102.6, 226.4), Vector2(109.6, 226.8), Vector2(103.4, 232.0)]:   # vasos
		var p := _g(spot.x, spot.y, 0.1)
		Craft.lathe(root, Craft.mat("", "#b0673a"), [Vector2(0.0, 0.0), Vector2(0.22, 0.0), Vector2(0.38, 0.28), Vector2(0.34, 0.52), Vector2(0.24, 0.62), Vector2(0.3, 0.7), Vector2(0.22, 0.7), Vector2(0.0, 0.6)], p, 14)
		for i in 7:
			var a := TAU * i / 7.0
			Craft.tube(root, Craft.mat("", ["#6f7fe0", "#4aa6d8"][i % 2]), [p + Vector3(0, 0.6, 0), p + Vector3(cos(a) * 0.12, 1.0, sin(a) * 0.12), p + Vector3(cos(a) * 0.4, 1.35, sin(a) * 0.4)], [0.05, 0.075, 0.01], 5)
	# Fonte de pedra azul no meio do mirante.
	Craft.lathe(root, Craft.mat("stone", "#5f86a8"), [Vector2(0.0, 0.0), Vector2(0.75, 0.0), Vector2(0.7, 0.2), Vector2(0.28, 0.3), Vector2(0.2, 0.95), Vector2(0.5, 1.2), Vector2(0.52, 1.3), Vector2(0.4, 1.26), Vector2(0.0, 1.2)], _g(c.x, c.y, 0.08), 18)
	Craft.ball(root, Craft.mat("glow", "#7fe6ff", 0.9), _g(c.x, c.y, 1.62), 0.22)
	Craft.solid(root, _g(c.x, c.y, 0.7), Vector3(0.9, 1.4, 0.9))
	Craft.bake(root)
	_chest("TeapotHillsCache", _g(104.2, 233.0, 0.12), PI, 12, "Abrir a cesta do balonista · 12 essências / Open the balloonist's chest · 12 essence")


## Tablado de madeira com o carretel que segura o bule.
func _winch(at: Vector3) -> void:
	at = _g(at.x, at.z)
	var root := _part("Winch")
	var wood := Craft.mat("wood", "#7a5236")
	var dark := Craft.mat("wood", "#533624")
	var blue := Craft.mat("stone", "#5f9dc4")
	for i in 12:
		Craft.block(root, _stone_wood(), Vector3(0.52, 0.14, 5.6 + (i % 3) * 0.3), at + Vector3(-3.1 + i * 0.56, 0.5, 0), Vector3(0, _rng.randf_range(-1, 1), 0), 0.03)
	for x: float in [-2.9, 0.0, 2.9]:
		for z: float in [-2.4, 2.4]:
			Craft.tube(root, dark, [at + Vector3(x, -0.6, z), at + Vector3(x, 0.45, z)], 0.16, 7)
	Craft.solid(root, at + Vector3(0, 0.28, 0), Vector3(6.8, 0.6, 5.7))
	for z: float in [-1.35, 1.35]:
		Craft.block(root, blue, Vector3(1.5, 0.7, 0.7), at + Vector3(0, 0.9, z), Vector3.ZERO, 0.1)
		Craft.block(root, blue, Vector3(0.9, 2.1, 0.55), at + Vector3(0, 2.0, z), Vector3.ZERO, 0.12)
		Craft.block(root, Craft.mat("stone", "#e6e0cf"), Vector3(1.0, 0.2, 0.65), at + Vector3(0, 3.1, z), Vector3.ZERO, 0.05)
	Craft.solid(root, at + Vector3(0, 1.8, 0), Vector3(1.6, 2.6, 3.6))
	Craft.barrel(root, at + Vector3(-2.3, 0.57, 1.7))
	_crate(root, at + Vector3(2.4, 0.57, -1.7), 0.3, 0.85)
	_coil(root, at + Vector3(-2.0, 0.62, -1.4))
	# Degrau para subir no tablado.
	Craft.block(root, wood, Vector3(1.8, 0.28, 0.6), at + Vector3(-1.0, 0.16, 3.2), Vector3.ZERO, 0.04)
	var ramp := Craft.node(root, at + Vector3(-1.0, 0.29, 3.6))
	ramp.rotation.x = atan2(0.58, 1.6)
	Craft.solid(ramp, Vector3(0, -0.1, 0), Vector3(2.2, 0.2, 1.8))
	Craft.bake(root)
	_drum = Craft.node(self, at + Vector3(0, 2.35, 0))
	_drum.name = "Drum"
	var reel := Craft.lathe(_drum, wood, [Vector2(0.0, -1.0), Vector2(0.95, -1.0), Vector2(0.95, -0.82), Vector2(0.5, -0.8), Vector2(0.5, 0.8), Vector2(0.95, 0.82), Vector2(0.95, 1.0), Vector2(0.0, 1.0)], Vector3.ZERO, 14)
	reel.rotation.x = PI * 0.5
	for i in 9:
		Craft.tube(_drum, Craft.mat("cloth", "#d6c08c"), Craft.circle_points(Vector3.ZERO, 0.57, 0.0, TAU, 14).map(func(p: Vector3) -> Vector3: return Vector3(p.x, p.z, -0.68 + i * 0.17)), 0.08, 5)
	Craft.bake(_drum)


func _stone_wood() -> Material:
	return Craft.mat("wood", ["#8a5f3f", "#7a5236", "#976b48"][_rng.randi() % 3])


## Material que se desfaz em pontilhado perto da câmera: o bule nunca tapa o herói.
func _airy(kind: String, hex: String, glow := 0.0) -> Material:
	var m := Craft.mat(kind, hex, glow).duplicate() as StandardMaterial3D
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	m.distance_fade_min_distance = 14.0
	m.distance_fade_max_distance = 18.5
	return m


func _teapot() -> void:
	_pot = Craft.node(self, HOVER, PI * 0.25)
	_pot.name = "TeapotHouse"
	_pot.scale = Vector3.ONE * 0.86
	var body := _airy("", "#6f74d6")
	var deep := _airy("", "#3f56b8")
	var cream := _airy("", "#f2ecdc")
	var gold := _airy("", "#e5b23c")
	var teal := _airy("", "#3fa9c9")
	var iron := _airy("iron", "#39506e")
	var lamp := _airy("glow", "#ffe08a", 1.4)
	# Corpo, saia e tampa em gomos.
	Craft.lathe(_pot, teal, [Vector2(1.7, -0.5), Vector2(2.5, -0.5), Vector2(2.6, -0.28), Vector2(2.5, -0.1), Vector2(1.7, -0.1), Vector2(1.7, -0.5)], Vector3.ZERO, 28)
	Craft.lathe(_pot, body, [Vector2(0.0, -0.1), Vector2(2.1, -0.1), Vector2(2.75, 0.7), Vector2(3.05, 1.7), Vector2(3.1, 2.7), Vector2(3.0, 3.3)], Vector3.ZERO, 32)
	Craft.lathe(_pot, cream, [Vector2(3.0, 3.3), Vector2(3.25, 3.4), Vector2(3.25, 3.6), Vector2(2.7, 3.72), Vector2(2.62, 4.7), Vector2(2.75, 4.8)], Vector3.ZERO, 32)
	Craft.lathe(_pot, deep, [Vector2(2.75, 4.8), Vector2(3.1, 4.9), Vector2(3.0, 5.15), Vector2(2.4, 5.8), Vector2(1.5, 6.25), Vector2(0.5, 6.45), Vector2(0.0, 6.48)], Vector3.ZERO, 32)
	Craft.lathe(_pot, gold, [Vector2(0.0, 6.4), Vector2(0.28, 6.45), Vector2(0.18, 6.75), Vector2(0.36, 7.0), Vector2(0.2, 7.3), Vector2(0.0, 7.4)], Vector3.ZERO, 14)
	for i in 12:   # janelas acesas da casa e gotas de creme na borda
		var a := TAU * i / 12.0
		var d := Vector3(cos(a), 0, sin(a))
		Craft.block(_pot, lamp, Vector3(0.5, 0.62, 0.1), d * 2.67 + Vector3(0, 4.25, 0), Vector3(0, 90.0 - rad_to_deg(a), 0), 0.03)
		Craft.ball(_pot, cream, d * 2.98 + Vector3(0, 3.18 - (i % 3) * 0.16, 0), 0.34, Vector3(1.0, 1.0 + (i % 3) * 0.55, 1.0))
	for i in 7:   # nuvens e ondas pintadas na barriga
		var a := TAU * i / 7.0
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-d.z, 0, d.x)
		for k in 3:
			Craft.ball(_pot, cream if i % 2 else gold, d * 2.92 + side * (k - 1) * 0.42 + Vector3(0, 1.3 + (0.22 if k == 1 else 0.0) + (i % 2) * 0.6, 0), 0.36, Vector3(0.75, 0.75, 0.75))
	# Alça e bico.
	Craft.tube(_pot, deep, Craft.arc_points(Vector3(-2.9, 3.0, 0), Vector3(-6.4, 3.4, 0), Vector3(-2.7, 0.8, 0), 16), [0.3, 0.32, 0.33, 0.34, 0.34, 0.34, 0.34, 0.34, 0.33, 0.33, 0.32, 0.31, 0.3, 0.3, 0.3, 0.3, 0.3], 10)
	Craft.tube(_pot, body, [Vector3(2.6, 1.0, 0), Vector3(3.7, 1.5, 0), Vector3(4.4, 2.7, 0), Vector3(5.2, 3.7, 0)], [0.75, 0.55, 0.4, 0.42], 12)
	Craft.lathe(_pot, gold, [Vector2(0.38, -0.1), Vector2(0.52, 0.0), Vector2(0.38, 0.1)], Vector3(5.18, 3.68, 0), 12)
	# Antenas com bolinhas e varandinha.
	for i in 5:
		var a := TAU * i / 5.0 + 0.3
		var d := Vector3(cos(a), 0, sin(a))
		Craft.tube(_pot, iron, [d * 2.3 + Vector3(0, 5.8, 0), d * 2.7 + Vector3(0, 7.2, 0)], 0.05, 5)
		Craft.ball(_pot, [gold, teal][i % 2], d * 2.7 + Vector3(0, 7.3, 0), 0.24)
	Craft.tube(_pot, iron, Craft.circle_points(Vector3(0, 4.05, 0), 3.3, 0.0, TAU, 28), 0.05, 5)
	Craft.bake(_pot)
	# Cabo do guincho e dois cordões de bandeirinhas, que acompanham o balanço.
	_tether = Craft.node(self)
	_tether.name = "Tethers"
	var base := _g(118.5, 211.0, 2.9)
	Craft.tube(_tether, _airy("cloth", "#d6c08c"), Craft.arc_points(base, base.lerp(HOVER, 0.5) - Vector3(0, 0.7, 0), HOVER + Vector3(0.4, -0.2, 0.4), 14), 0.06, 5)
	var posts := _part("PennantPosts")
	for spot: Vector2 in [Vector2(97.0, 199.0), Vector2(125.0, 193.0)]:
		var foot := _g(spot.x, spot.y)
		Craft.tube(posts, Craft.mat("wood", "#6b4c33"), [foot - Vector3(0, 0.3, 0), foot + Vector3(0, 4.6, 0)], [0.16, 0.1], 8)
		Craft.block(posts, Craft.mat("stone", "#7f8a94"), Vector3(0.9, 0.5, 0.9), foot + Vector3(0, 0.15, 0), Vector3.ZERO, 0.1)
		Craft.solid(posts, foot + Vector3(0, 1.5, 0), Vector3(0.5, 3.0, 0.5))
		_pennants(_tether, foot + Vector3(0, 4.5, 0), HOVER + (foot - HOVER).slide(Vector3.UP).normalized() * 3.0 + Vector3(0, 3.5, 0), ["#4aa6d8", "#e5b23c", "#d8573f"], 0.9)
	for mi: MeshInstance3D in _tether.find_children("*", "MeshInstance3D", true, false):
		var m := mi.material_override as StandardMaterial3D
		if m.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_DISABLED:
			mi.material_override = _airy("cloth", "#" + m.albedo_color.to_html(false))
	Craft.bake(_tether)
	Craft.bake(posts)


## Estaquinhas com corda beirando a trilha.
func _trail_posts() -> void:
	var root := _part("TrailPosts")
	for run: Array in [[Vector2(95.6, 190.6), Vector2(99.6, 193.2), Vector2(104.0, 195.4)], [Vector2(115.6, 199.6), Vector2(119.6, 203.4), Vector2(119.4, 207.2)], [Vector2(110.6, 214.6), Vector2(107.6, 218.4), Vector2(104.6, 222.0)]]:
		var tops: Array[Vector3] = []
		for p: Vector2 in run:
			var at := _g(p.x, p.y)
			Craft.tube(root, Craft.mat("wood", "#6f5138"), [at - Vector3(0, 0.2, 0), at + Vector3(0, 0.8, 0)], [0.1, 0.08], 7)
			tops.append(at + Vector3(0, 0.95, 0))
		_rope_rail(root, tops)
	Craft.bake(root)


func _process(delta: float) -> void:
	super(delta)
	if _pot != null:
		_pot.position = HOVER + Vector3(0, sin(_far_clock * 0.7) * 0.22, 0)
		_pot.rotation.z = sin(_far_clock * 0.5) * 0.025
		_drum.rotation.z = sin(_far_clock * 0.7) * 0.4

extends RefCounted
## Gelo grande das Terras Nevadas: cachoeira congelada, parede do cervo, franjas de
## pingentes, ondas de neve talhadas pelo vento, placas erguidas e samambaias de geada.

const Kit = preload("res://scripts/world/snow_kit.gd")


## Franja de pingentes entre dois pontos, em cachos: compridos no meio do cacho.
static func fringe(root: Node3D, a: Vector3, b: Vector3, long: float, rng: RandomNumberGenerator, gap := 0.24) -> void:
	var st := Kit.start()
	fringe_into(st, a, b, long, rng, gap)
	var mi := MeshInstance3D.new()
	mi.mesh = Kit.done(st)
	mi.material_override = Kit.mat("#ffffff", 0.0, 1.0, 0.16)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


static func fringe_into(st: SurfaceTool, a: Vector3, b: Vector3, long: float, rng: RandomNumberGenerator, gap := 0.24) -> void:
	var n := maxi(2, int(a.distance_to(b) / gap))
	var beat := rng.randf_range(0.7, 1.3)
	var off := rng.randf() * TAU
	for i in n:
		var wave := 0.5 + 0.5 * sin(i * beat + off)
		if wave < 0.12:
			continue
		var l := long * lerpf(0.22, 1.0, wave * wave) * rng.randf_range(0.75, 1.15)
		Kit.icicle(st, a.lerp(b, (i + rng.randf_range(0.2, 0.8)) / n), 0.030 + l * 0.050, l, rng, 4 if l < 0.7 else 5)


## Cachoeira congelada em três quedas: lençol de colunas, beiral branco em cada degrau,
## cortina de pingentes por baixo e gelo empilhado no pé. Frente em +Z.
static func waterfall(rng: RandomNumberGenerator) -> ArrayMesh:
	var st := Kit.start()
	var cols := 84
	var rows := 34
	var noise := FastNoiseLite.new()
	noise.seed = 77
	noise.frequency = 0.22
	var pts: Array = []
	var tones: Array = []
	for r in rows + 1:
		var t := float(r) / rows
		var line: Array = []
		var tone: Array = []
		for c in cols + 1:
			var u := (float(c) / cols) * 2.0 - 1.0
			var x := u * 7.4
			var shift := noise.get_noise_1d(x * 1.3) * 0.34 + noise.get_noise_1d(x * 4.0 + 90.0) * 0.07
			var tt := clampf(t + shift * sin(t * PI), 0.0, 1.0)
			# Quedas desiguais: curta em cima, a grande no meio, um degrau no pé.
			var tier := tt / 0.20 if tt < 0.20 else (1.0 + (tt - 0.20) / 0.56 if tt < 0.76 else minf(2.0 + (tt - 0.76) / 0.24, 2.9999))
			var s := fposmod(tier, 1.0)
			var k := int(tier)
			# Cada queda salta do beiral, cai reta e engorda no pé.
			var hold := smoothstep(-0.25, 0.35, noise.get_noise_2d(x * 1.6, k * 31.0 + 7.0))     # o beiral falha em trechos
			var lip := exp(-pow((s - 0.10) / [0.16, 0.07, 0.15][k], 2.0)) * 0.60 * hold
			var belly := smoothstep(0.55, 1.0, s) * 0.35
			var z: float = lerpf(-4.6, -1.7, float(k) / 2.0) + lip + belly - u * u * 1.5
			# Colunas: gomos de larguras desiguais, dobrados por um segundo ritmo.
			var warp := x + noise.get_noise_1d(x * 3.0 + 50.0) * 1.1 + noise.get_noise_2d(x * 2.0, tt * 9.0) * 0.25
			var flute := sqrt(absf(sin(warp * 1.55)))
			var fine := absf(sin(warp * 4.3 + 0.7))
			var drop := smoothstep(0.05, 0.4, s)
			z += (flute * 0.62 + fine * 0.16) * lerpf(0.35, 1.0, drop) * [0.8, 1.0, 1.15][k]
			var y := lerpf(8.1, -0.25, t) - lip * 0.15
			line.append(Vector3(x * lerpf(0.93, 1.05, tt), y, z))
			var deep := Color("#0a4488").lerp(Color("#1f82c2"), 0.5 + 0.5 * noise.get_noise_2d(x * 1.5, tt * 14.0 + 9.0))
			var col := deep.lerp(Color("#7cc9ea"), smoothstep(0.45, 1.0, flute))
			col = col.lerp(Color("#e4f7ff"), smoothstep(0.72, 1.0, fine) * flute * 0.65)
			col = col.lerp(Color("#f6fcff"), clampf(lip * 1.7 - 0.25, 0.0, 1.0) * 0.85)
			tone.append(col)
		pts.append(line)
		tones.append(tone)
	var norms: Array = []
	for r in rows + 1:
		var line: Array = []
		for c in cols + 1:
			var dx: Vector3 = pts[r][mini(c + 1, cols)] - pts[r][maxi(c - 1, 0)]
			var dy: Vector3 = pts[maxi(r - 1, 0)][c] - pts[mini(r + 1, rows)][c]
			line.append(dx.cross(dy).normalized())
		norms.append(line)
	for r in rows:
		for c in cols:
			var out: Vector3 = norms[r][c] + norms[r + 1][c + 1]
			Kit.tri(st, pts[r][c], pts[r][c + 1], pts[r + 1][c], tones[r][c], tones[r][c + 1], tones[r + 1][c], out, [norms[r][c], norms[r][c + 1], norms[r + 1][c]])
			Kit.tri(st, pts[r][c + 1], pts[r + 1][c + 1], pts[r + 1][c], tones[r][c + 1], tones[r + 1][c + 1], tones[r + 1][c], out, [norms[r][c + 1], norms[r + 1][c + 1], norms[r + 1][c]])
	# Topo: o rio chega gelado por trás.
	var snow := Color("#f0f8ff")
	for c in cols:
		var a: Vector3 = pts[0][c]
		var b: Vector3 = pts[0][c + 1]
		var back := Vector3(0, 0.05, -8.2)
		Kit.tri(st, a, b, Vector3(a.x, back.y + 8.1, back.z), snow, snow, Color("#a8dcf2"), Vector3.UP)
		Kit.tri(st, b, Vector3(b.x, back.y + 8.1, back.z), Vector3(a.x, back.y + 8.1, back.z), snow, Color("#a8dcf2"), Color("#a8dcf2"), Vector3.UP)
	# Pingentes saindo dos dois beirais de baixo e do alto.
	for k in 3:
		var r := int(rows * (k + 0.16) / 3.0)
		for i in 26:
			var c := rng.randi_range(3, cols - 3)
			var p: Vector3 = pts[r][c]
			var long := rng.randf_range(0.5, 2.0) * (1.0 if i % 3 else 1.35)
			Kit.icicle(st, p + Vector3(0, -0.05, 0.10), 0.05 + long * 0.055, long, rng, 6)
	# Gelo empilhado no pé: domos escorridos e cristais.
	for i in 8:
		var u := (i / 7.0) * 2.0 - 1.0 + rng.randf_range(-0.08, 0.08)
		var at := Vector3(u * 7.0 + rng.randf_range(-0.3, 0.3), -0.15, 0.5 - u * u * 1.6 + rng.randf_range(-0.3, 0.4))
		var r := rng.randf_range(0.5, 1.35)
		Kit.limb(st, [at, at + Vector3(0, r * 0.45, -0.1), at + Vector3(0, r * 0.85, -0.25), at + Vector3(0, r * 1.05, -0.35)], [r * 1.25, r, r * 0.6, 0.02], Color("#8fd0ec").lerp(Color("#d8f1fb"), rng.randf()), 11)
	for i in 16:
		var u := rng.randf_range(-1.0, 1.0)
		var way := Vector3(u, 0, 0.8).normalized()
		var h := rng.randf_range(0.5, 2.1)
		Kit.shard(st, Vector3(u * 7.2, -0.1, 1.0 - u * u * 1.4), h * 0.22, h, way * h * 0.45, rng, false)
	return Kit.done(st)


## Parede de gelo lascada atrás do cervo. Contorno `line` (x de -13,5 a 13,4), UV em metros.
static func cliff(line: Array[Vector2], seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var top := func(x: float) -> float:
		for i in line.size() - 1:
			if x >= line[i].x and x <= line[i + 1].x:
				return lerpf(line[i].y, line[i + 1].y, inverse_lerp(line[i].x, line[i + 1].x, x))
		return 0.0
	var nx := 17
	var ny := 11
	var grid: Array = []
	for r in ny + 1:
		var row: Array = []
		for c in nx + 1:
			var inside := c > 0 and c < nx
			var x := lerpf(-13.5, 13.4, float(c) / nx) + (rng.randf_range(-0.55, 0.55) if inside else 0.0)
			var v := float(r) / ny + (rng.randf_range(-0.035, 0.035) if r > 0 and r < ny else 0.0)
			var jag := rng.randf_range(-0.7, 0.9) if r == ny and inside else 0.0
			# Sempre atrás do plano do desenho, mais fundo no meio dos vãos.
			row.append(Vector3(x, maxf(top.call(x), 0.4) * v + jag, -rng.randf_range(0.0, 1.0) - (0.0 if inside else 0.6)))
		grid.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in ny:
		for c in nx:
			var q := [grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]]
			var order := [[0, 1, 2], [0, 2, 3]] if rng.randf() < 0.5 else [[0, 1, 3], [1, 2, 3]]
			for t: Array in order:
				var a: Vector3 = q[t[0]]
				var b: Vector3 = q[t[1]]
				var d: Vector3 = q[t[2]]
				var n := (b - a).cross(d - a).normalized()
				var shade := rng.randf()
				for p: Vector3 in [a, d, b]:     # horário visto de +Z
					st.set_normal(n)
					st.set_uv(Vector2(p.x, p.y))
					st.set_color(Color(shade, 0, 0))
					st.add_vertex(p)
	return st.commit()


## Onda de neve talhada pelo vento (sastrugi): rampa longa, crista afiada e beiral azul.
static func ridge(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := Kit.start()
	var n := 12
	var rows: Array = [[], [], [], [], []]
	var off := rng.randf() * TAU
	for i in n + 1:
		var t := float(i) / n
		var fade := pow(sin(t * PI), 0.75)
		var x := (t - 0.5) * 4.6
		var bow := sin(t * 5.0 + off) * 0.28 - t * 0.5
		var h := (0.46 + 0.14 * sin(t * 9.0 + off)) * fade
		rows[0].append(Vector3(x, -0.10, -1.7 * fade + bow))
		rows[1].append(Vector3(x, h * 0.42, -0.85 * fade + bow))
		rows[2].append(Vector3(x, h, 0.12 + bow))
		rows[3].append(Vector3(x, h * 0.55, 0.02 + bow))
		rows[4].append(Vector3(x, -0.10, 0.34 * fade + bow))
	var tones := [Color("#dceaf8"), Color("#eef6ff"), Color("#ffffff"), Color("#7fb0de"), Color("#b4d2ee")]
	var ns := [Vector3(0, 1, -0.15), Vector3(0, 1, -0.45), Vector3(0, 1, -0.25), Vector3(0, -0.1, 1), Vector3(0, 0.6, 1)]
	for i in n:
		for k in 4:
			var out: Vector3 = Vector3(0, 1, -0.4) if k < 2 else Vector3(0, 0.1, 1)
			var a: Vector3 = ns[k].normalized() if k != 2 else out.normalized()
			var b: Vector3 = ns[k + 1].normalized()
			Kit.tri(st, rows[k][i], rows[k][i + 1], rows[k + 1][i], tones[k], tones[k], tones[k + 1], out, [a, a, b])
			Kit.tri(st, rows[k][i + 1], rows[k + 1][i + 1], rows[k + 1][i], tones[k], tones[k + 1], tones[k + 1], out, [a, b, b])
	return Kit.done(st)


## Placas de gelo empurradas umas sobre as outras, tombadas para fora da neve.
static func plates(seed_value: int, count := 5) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := Kit.start()
	for i in count:
		var a := TAU * i / count + rng.randf_range(-0.5, 0.5)
		var way := Vector3(cos(a), 0, sin(a))
		var at := way * rng.randf_range(0.25, 0.8)
		var tilt := Basis(Vector3(-way.z, 0, way.x), -rng.randf_range(0.35, 1.05)) * Basis(Vector3.UP, rng.randf() * TAU)
		var r := rng.randf_range(0.45, 0.95)
		var thick := rng.randf_range(0.12, 0.22)
		var sides := 5
		var ring: Array = []
		for s in sides:
			var b := TAU * (s + rng.randf_range(-0.25, 0.25)) / sides
			ring.append(Vector3(cos(b) * r, 0, sin(b) * r * 0.8))
		var up := tilt.y
		var lift := at + Vector3(0, r * 0.42, 0)
		for s in sides:
			var j := (s + 1) % sides
			var p0: Vector3 = lift + tilt * (ring[s] as Vector3)
			var p1: Vector3 = lift + tilt * (ring[j] as Vector3)
			var side := (p0 + p1) * 0.5 - lift
			var c0 := Color("#7fcdec")
			Kit.tri(st, p0 + up * thick, p1 + up * thick, lift + up * thick, Color("#e8f8ff"), Color("#e8f8ff"), c0.lightened(rng.randf_range(0.0, 0.3)), up)
			Kit.tri(st, p0, p1, p0 + up * thick, Color("#1c78bb"), Color("#1c78bb"), Color("#bfe9f8"), side)
			Kit.tri(st, p1, p1 + up * thick, p0 + up * thick, Color("#1c78bb"), Color("#bfe9f8"), Color("#bfe9f8"), side)
			Kit.tri(st, p0, p1, lift, Color("#1c78bb"), Color("#1c78bb"), Color("#2f8fcb"), -up)
	Kit.collar(st, Vector3.ZERO, 0.7, 0.16, rng, 1.7)
	return Kit.done(st)


## Samambaia de geada: frondes de cristal em leque.
static func fern(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := Kit.start()
	for i in 9:
		var a := TAU * i / 9.0 + rng.randf_range(-0.2, 0.2)
		var way := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-way.z, 0, way.x)
		var long := rng.randf_range(0.55, 0.95)
		var tall := rng.randf_range(0.45, 0.75)
		var spine: Array = []
		for k in 7:
			var t := k / 6.0
			spine.append(way * long * t + Vector3(0, tall * (t * 1.9 - t * t * 1.35), 0))
		var low := Color("#2b86bd")
		var tip := Color("#dff6ff")
		for k in 6:
			var t := k / 6.0
			var c0 := low.lerp(tip, t * 0.8)
			var wide := long * 0.30 * sin((t * 0.85 + 0.15) * PI)
			var up := (Vector3.UP + way * (t - 0.3)).normalized()
			for s: float in [-1.0, 1.0]:
				var leaf: Vector3 = (spine[k] as Vector3).lerp(spine[k + 1], 0.9) + side * s * wide - Vector3(0, wide * 0.22, 0)
				Kit.tri(st, spine[k], spine[k + 1], leaf, c0, low.lerp(tip, t * 0.8 + 0.12), tip, up, [up, up, (up + side * s * 0.5).normalized()])
	return Kit.done(st)

extends RefCounted
## Capim fino em tufos irregulares: muitas lâminas estreitas e baixas, poucas altas.
## UV2 = raiz da lâmina, para ela dobrar inteira quando pisada (ground_foliage.gdshader).

const BLADES := 34
const SEGMENTS := 3

static func build(base: Color, tip: Color, height: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4157
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tufts: Array[Vector3] = []
	for i in 6:
		var turn := TAU * i / 6.0 + rng.randf_range(-0.4, 0.4)
		tufts.append(Vector3(sin(turn), 0, cos(turn)) * rng.randf_range(0.12, 0.55))
	for i in BLADES:
		var angle := rng.randf() * TAU
		var forward := Vector3(sin(angle), 0, cos(angle))
		var side := Vector3(cos(angle), 0, -sin(angle))
		var root := tufts[i % tufts.size()] + Vector3(rng.randfn(0.0, 0.10), 0, rng.randfn(0.0, 0.10))
		# Um tapete baixo com algumas hastes que passam dele.
		var h := height * (rng.randf_range(0.62, 0.92) if i % 5 == 0 else rng.randf_range(0.26, 0.58))
		var width := rng.randf_range(0.010, 0.017)
		var lean := h * rng.randf_range(0.25, 0.75)
		var tone := rng.randf_range(-0.10, 0.08)
		for segment in SEGMENTS:
			var a := float(segment) / SEGMENTS
			var b := float(segment + 1) / SEGMENTS
			var p := root + Vector3.UP * h * a + forward * lean * a * a
			var q := root + Vector3.UP * h * b + forward * lean * b * b
			var wa := side * width * (1.0 - a * a)
			var wb := side * width * (1.0 - b * b)
			var points := [p - wa, p + wa, q + wb, p - wa, q + wb, q - wb]
			for k in (3 if segment == SEGMENTS - 1 else 6):
				var t := a if k in [0, 1, 3] else b
				st.set_normal(Vector3(0.0, 0.85, 0.0) + forward * 0.15)
				st.set_color(base.lerp(tip, t * (0.72 + tone * 2.0)))
				st.set_uv2(Vector2(root.x, root.z))
				st.add_vertex(points[k])
	st.index()
	return st.commit()

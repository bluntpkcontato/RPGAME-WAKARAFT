extends RefCounted
## Curved, tapered blades in a broad irregular clump; shared by all biomes.

static func build(base: Color, tip: Color, height: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4157
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 16:
		var angle := rng.randf() * TAU
		var forward := Vector3(sin(angle), 0, cos(angle))
		var side := Vector3(cos(angle), 0, -sin(angle))
		var root := forward * sqrt(rng.randf()) * 0.52
		var h := height * rng.randf_range(0.48, 1.12)
		var width := rng.randf_range(0.025, 0.052)
		var lean := rng.randf_range(0.18, 0.43)
		for segment in 3:
			var a := float(segment) / 3.0
			var b := float(segment + 1) / 3.0
			var p := root + Vector3.UP * h * a + forward * lean * a * a
			var q := root + Vector3.UP * h * b + forward * lean * b * b
			var wa := side * width * (1.0 - a)
			var wb := side * width * (1.0 - b)
			var points := [p - wa, p + wa, q + wb, p - wa, q + wb, q - wb]
			for k in (3 if segment == 2 else 6):
				var t := a if k in [0, 1, 3] else b
				st.set_normal(Vector3(0.0, 0.85, 0.0) + forward * 0.15)
				st.set_color(base.lerp(tip, t * 0.8).darkened(rng.randf_range(0.0, 0.035)))
				st.add_vertex(points[k])
	st.index()
	return st.commit()

@tool
extends RefCounted

const BARK := Color("#593d2b")
const OLD_BARK := Color("#5c4e43")
const ROCK := Color("#6a7078")
const MOSS := Color("#5b7435")

var _rng := RandomNumberGenerator.new()
var _surface: SurfaceTool


func build(kind: StringName, shape_seed: int, leaves: Color) -> ArrayMesh:
	_rng.seed = shape_seed
	_surface = SurfaceTool.new()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_surface.set_smooth_group(-1)
	match kind:
		&"PineHigh":
			_pine(4.4, 1.15, leaves, 4)
		&"PineShort":
			_pine(3.05, 1.16, leaves, 3)
		&"Oak":
			_oak(leaves)
		&"Deadwood":
			_deadwood()
		&"Shrub":
			_shrub(leaves)
		&"MossyStone":
			_stone(true)
		&"Stone":
			_stone(false)
	_surface.generate_normals()
	_surface.index()
	return _surface.commit()


func _pine(height: float, radius: float, leaves: Color, layers: int) -> void:
	_roots(0.22, BARK)
	_branch(Vector3(0, -0.045, 0), Vector3(0.05, height * 0.88, -0.03), 0.22, 0.045, BARK)
	for layer in layers:
		var t := float(layer) / maxf(layers - 1, 1)
		var y := lerpf(height * 0.24, height * 0.78, t)
		var width := radius * lerpf(1.06, 0.36, t)
		var tier_h := height * lerpf(0.32, 0.24, t)
		var offset := Vector3(_rng.randf_range(-0.07, 0.07), y, _rng.randf_range(-0.07, 0.07))
		var tier_color := leaves.darkened(0.12 * (1.0 - t)).lerp(leaves.lightened(0.24), t)
		_rings([
			Vector3(-0.05, width * 0.84, width * 0.82),
			Vector3(0.03, width, width * 0.96),
			Vector3(tier_h * 0.56, width * 0.52, width * 0.50),
			Vector3(tier_h, width * 0.035, width * 0.035),
		], 7, tier_color, Transform3D(Basis.IDENTITY, offset), 0.11)


func _oak(leaves: Color) -> void:
	_roots(0.29, BARK)
	_branch(Vector3(0, -0.045, 0), Vector3(-0.13, 1.82, 0.11), 0.29, 0.16, BARK)
	var crowns: Array[Vector3] = [
		Vector3(-0.97, 2.61, 0.12), Vector3(0.76, 2.72, 0.21),
		Vector3(0.06, 3.11, -0.53), Vector3(-0.11, 2.69, 0.80),
		Vector3(-0.11, 3.37, 0.29),
	]
	for i in crowns.size():
		var location := crowns[i]
		_branch(Vector3(-0.10, 1.46 + i * 0.087, 0.08), location, 0.12, 0.036, BARK)
		var radius := _rng.randf_range(0.75, 1.14)
		_crown(location, radius, _rng.randf_range(0.60, 0.85), leaves.lightened(i * 0.045))


func _deadwood() -> void:
	_roots(0.27, OLD_BARK)
	var base := Vector3(0, -0.045, 0)
	var fork := Vector3(-0.21, 1.30, -0.06)
	var crook := Vector3(0.19, 2.31, 0.12)
	var tip := Vector3(0.42, 3.16, 0.015)
	_branch(base, fork, 0.27, 0.19, OLD_BARK)
	_branch(fork, crook, 0.20, 0.12, OLD_BARK)
	_branch(crook, tip, 0.125, 0.041, OLD_BARK.lightened(0.1))
	var branches: Array[Vector3] = [
		Vector3(-0.98, 2.37, 0.09), Vector3(0.96, 2.61, -0.25),
		Vector3(-0.46, 2.96, 0.51), Vector3(0.47, 1.92, 0.64),
	]
	for i in branches.size():
		var root := fork.lerp(crook, i * 0.23)
		var bend := root.lerp(branches[i], 0.59) + Vector3(0, -0.16, 0)
		_branch(root, bend, 0.13, 0.06, OLD_BARK)
		_branch(bend, branches[i], 0.064, 0.016, OLD_BARK.lightened(0.12))
		_branch(bend, bend + Vector3(-0.12 + 0.08 * i, 0.38, 0.18), 0.047, 0.014, OLD_BARK)


func _shrub(leaves: Color) -> void:
	for i in 5:
		var angle := i * TAU / 5.0
		var offset := Vector3(sin(angle) * 0.39, _rng.randf_range(0.31, 0.56), cos(angle) * 0.34)
		_branch(Vector3(0, -0.03, 0), offset, 0.05, 0.021, BARK)
		_crown(offset, _rng.randf_range(0.35, 0.53), _rng.randf_range(0.32, 0.47), leaves.lightened(i * 0.032))
	_crown(Vector3(-0.05, 0.68, -0.03), 0.45, 0.44, leaves.lightened(0.2))


func _stone(mossy: bool) -> void:
	var tone := ROCK.lerp(Color("#6b665e"), _rng.randf_range(0.05, 0.58))
	_rings([
		Vector3(-0.05, 0.59, 0.42), Vector3(0.16, 0.80, 0.61),
		Vector3(_rng.randf_range(0.56, 0.77), 0.63, 0.47),
		Vector3(_rng.randf_range(0.80, 1.02), 0.26, 0.22),
	], 7, tone, Transform3D.IDENTITY, 0.25, MOSS if mossy else tone)


func _crown(center: Vector3, width: float, height: float, leaves: Color) -> void:
	_rings([
		Vector3(-height * 0.77, width * 0.26, width * 0.25),
		Vector3(-height * 0.38, width * 0.82, width * 0.76),
		Vector3(height * 0.17, width, width * 0.93),
		Vector3(height * 0.65, width * 0.68, width * 0.62),
		Vector3(height, width * 0.22, width * 0.25),
	], 7, leaves, Transform3D(Basis.IDENTITY, center), 0.23)


func _roots(radius: float, bark: Color) -> void:
	for i in 5:
		var angle := i * TAU / 5.0 + _rng.randf_range(-0.25, 0.25)
		var length := _rng.randf_range(1.8, 2.8) * radius
		var endpoint := Vector3(sin(angle) * length, 0.015, cos(angle) * length)
		_branch(Vector3(0, 0.22, 0), endpoint, radius * 0.63, 0.036, bark)


func _branch(start: Vector3, end: Vector3, base_radius: float, end_radius: float, bark: Color) -> void:
	var vector := end - start
	var basis := Basis(Quaternion(Vector3.UP, vector.normalized()))
	_rings([
		Vector3(0, base_radius, base_radius),
		Vector3(vector.length() * 0.58, lerpf(base_radius, end_radius, 0.65), lerpf(base_radius, end_radius, 0.65)),
		Vector3(vector.length(), end_radius, end_radius),
	], 6, bark, Transform3D(basis, start), 0.11)


# Each section stores height and the two radii. Change the azimuth per ring to
# break the vertical seams, then color the triangles before producing flat normals.
func _rings(
	sections: Array[Vector3], sides: int, tone: Color, frame: Transform3D,
	jitter := 0.16, crown_tone := Color.TRANSPARENT
) -> void:
	var points := PackedVector3Array()
	var initial_angle := _rng.randf_range(0.0, TAU)
	for row in sections.size():
		var section := sections[row]
		for side in sides:
			var angle := initial_angle + TAU * side / sides + row * 0.12
			var radius := _rng.randf_range(1.0 - jitter, 1.0 + jitter)
			var point := Vector3(
				sin(angle) * section.y * radius,
				section.x + _rng.randf_range(-jitter, jitter) * 0.16,
				-cos(angle) * section.z * radius
			)
			points.append(frame * point)
	for row in range(sections.size() - 1):
		for side in sides:
			var a := row * sides + side
			var b := row * sides + (side + 1) % sides
			var color := tone
			if crown_tone.a > 0.0 and row == sections.size() - 2:
				color = crown_tone if side % 3 != 1 else tone
			_tri(points[a], points[b], points[a + sides], color)
			_tri(points[b], points[b + sides], points[a + sides], color)
	var top := (sections.size() - 1) * sides
	var upper_color := crown_tone if crown_tone.a > 0.0 else tone
	for side in sides:
		var next := (side + 1) % sides
		_tri(frame * (Vector3.UP * sections[0].x), points[next], points[side], tone)
		_tri(frame * (Vector3.UP * sections[-1].x), points[top + side], points[top + next], upper_color)


func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var shade := _rng.randf_range(-0.14, 0.15)
	var tinted := color.darkened(-shade) if shade < 0.0 else color.lightened(shade)
	_surface.set_color(tinted)
	_surface.add_vertex(a)
	_surface.add_vertex(b)
	_surface.add_vertex(c)

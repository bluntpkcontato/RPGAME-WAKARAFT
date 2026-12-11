@tool
extends MeshInstance3D

const CROSS_SECTION: Array[float] = [-1.0, -0.74, 0.0, 0.74, 1.0]

@export var centerline := PackedVector3Array():
	set(value):
		centerline = value
		if is_node_ready():
			_rebuild_mesh()
@export var half_widths := PackedFloat32Array():
	set(value):
		half_widths = value
		if is_node_ready():
			_rebuild_mesh()


func _ready() -> void:
	_rebuild_mesh()


func _rebuild_mesh() -> void:
	if centerline.size() < 2 or half_widths.size() != centerline.size():
		mesh = null
		return

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var row_size := CROSS_SECTION.size()

	for row in centerline.size():
		var previous := centerline[maxi(row - 1, 0)]
		var next := centerline[mini(row + 1, centerline.size() - 1)]
		var flat_dir := Vector3(next.x - previous.x, 0.0, next.z - previous.z)
		var sideways := flat_dir.cross(Vector3.UP).normalized() if flat_dir.length_squared() > 0.0001 else Vector3.RIGHT
		for column in row_size:
			var across := CROSS_SECTION[column]
			var edge := column == 0 or column == row_size - 1
			var center_col := column == 2
			var horiz := centerline[row] + sideways * across * half_widths[row]
			var y_offset := -0.035 if edge else (0.095 if center_col else 0.068)
			var point := WorldTerrain.snap(horiz, y_offset)
			vertices.append(point)
			normals.append(WorldTerrain.normal_at(point.x, point.z))
			uvs.append(Vector2(point.x, point.z) / 3.6)
			# G stores normalized distance from road center (0 = center, 1 = edge)
			# so the trail shader can draw a bright worn track + crisp dark verge.
			colors.append(Color(1.0, absf(across), 1.0, 0.0 if edge else 1.0))

	for row in range(centerline.size() - 1):
		for column in range(row_size - 1):
			var a := row * row_size + column
			var b := a + 1
			var c := a + row_size
			var d := c + 1
			indices.append_array([a, c, b, b, c, d])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var trail_mesh := ArrayMesh.new()
	trail_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = trail_mesh

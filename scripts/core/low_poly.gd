extends RefCounted
## Shared helpers for the procedural low-poly meshes (creatures, structures, FX).
## Each loft section stores (height, half-width, half-depth, Z offset), the same
## convention used by the character avatar.


static func material(hex: Variant, metallic := 0.0, emission := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = hex if hex is Color else Color(str(hex))
	mat.roughness = 0.84 if metallic == 0.0 else 0.55
	mat.metallic = metallic
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = emission
	return mat


static func unshaded(color: Color, transparent := true) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	if transparent:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


static func group(node_name: String, parent: Node3D, center := Vector3.ZERO) -> Node3D:
	var node := Node3D.new()
	node.name = node_name
	node.position = center
	parent.add_child(node)
	return node


static func box(parent: Node3D, mat: Material, size: Vector3, center: Vector3, euler_deg := Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.position = center
	part.rotation_degrees = euler_deg
	parent.add_child(part)
	return part


static func loft(
	parent: Node3D,
	mat: Material,
	sections: Array[Vector4],
	sides := 8,
	phase := 0.0
) -> MeshInstance3D:
	var vertices := PackedVector3Array()
	for section: Vector4 in sections:
		for side in sides:
			var angle := TAU * side / sides + phase
			vertices.append(Vector3(sin(angle) * section.y, section.x, section.w - cos(angle) * section.z))

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for row in range(sections.size() - 1):
		for side in sides:
			var a := row * sides + side
			var b := row * sides + (side + 1) % sides
			_tri(surface, vertices[a], vertices[b], vertices[a + sides])
			_tri(surface, vertices[b], vertices[b + sides], vertices[a + sides])
	var top := (sections.size() - 1) * sides
	var first := sections[0]
	var last := sections[-1]
	for side in sides:
		var next := (side + 1) % sides
		_tri(surface, Vector3(0, first.x, first.w), vertices[next], vertices[side])
		_tri(surface, Vector3(0, last.x, last.w), vertices[top + side], vertices[top + next])
	surface.generate_normals()
	var part := MeshInstance3D.new()
	part.mesh = surface.commit()
	part.material_override = mat
	parent.add_child(part)
	return part


## A tapered cylinder between two points, handy for limbs, logs and spikes.
static func limb(parent: Node3D, mat: Material, from: Vector3, to: Vector3, r0: float, r1: float, sides := 6) -> MeshInstance3D:
	var dir := to - from
	var length := dir.length()
	var holder := Node3D.new()
	holder.position = from
	parent.add_child(holder)
	if length > 0.0001:
		var up := dir / length
		var axis := Vector3.UP.cross(up)
		if axis.length() > 0.0001:
			holder.basis = Basis(axis.normalized(), Vector3.UP.angle_to(up))
		elif up.y < 0.0:
			holder.basis = Basis(Vector3.RIGHT, PI)
	return loft(holder, mat, [Vector4(0, r0, r0, 0), Vector4(length, r1, r1, 0)], sides)


## Billboard health bar. Returns its ShaderMaterial; set "ratio" and
## "visible_alpha" on it.
static func health_bar(parent: Node3D, height: float, color: Color, width := 0.9) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/health_bar.gdshader")
	mat.set_shader_parameter("fill_color", color)
	mat.render_priority = 10
	var quad := QuadMesh.new()
	quad.size = Vector2(width, width * 0.13)
	var bar := MeshInstance3D.new()
	bar.name = "HealthBar"
	bar.mesh = quad
	bar.material_override = mat
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar.position = Vector3(0, height, 0)
	bar.extra_cull_margin = 2.0
	parent.add_child(bar)
	return mat


static func _tri(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)

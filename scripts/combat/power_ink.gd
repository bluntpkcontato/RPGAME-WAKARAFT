extends RefCounted
## Contorno escuro das peças montadas em código (flechas, pedras, raízes, ossos). Um material só
## para todas: cada peça ganha um casco por fora e o material dela não é copiado nem alterado.
## Os modelos do Blender têm o traço no próprio shader (power_models.gd); rastros, feixes, fogo e
## marcas no chão, em power_ink.gdshaderinc.

const HULL := preload("res://shaders/power_hull.gdshader")
static var _line: ShaderMaterial


## `painted`: a peça traz a pintura na própria malha. Sem isso ela é pulada, porque as folhas são
## planas e o casco sairia por cima delas.
static func outline(root: Node, painted := false) -> void:
	if root == null:
		return
	if _line == null:
		_line = ShaderMaterial.new()
		_line.shader = HULL
		_line.render_priority = -1      # antes da peça translúcida, que cobre o miolo
	var parts := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		parts.append(root)
	for part: MeshInstance3D in parts:
		var paint := part.material_override
		if part.name == &"Aura" or part.material_overlay != null or (paint == null and not painted):
			continue
		if paint is ShaderMaterial and paint.get_shader_parameter("power_ink") == true:
			continue      # já tem o traço dos modelos
		if paint is BaseMaterial3D and paint.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and paint.albedo_color.a < 0.8:
			continue      # vidro e anéis de ar: o casco apareceria através deles
		part.material_overlay = _line

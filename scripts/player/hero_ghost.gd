extends Node3D
## Vultos do herói: uma cópia parada da pose exata daquele instante, em luz, que some logo.
## Usa as mesmas malhas (só a pose é copiada, direto no RenderingServer), então é barato
## e funciona com qualquer roupa, cabelo ou arma. Nada passa pela rede.
const SHADER := preload("res://shaders/hero_ghost.gdshader")
const MOST := 14              # vultos vivos ao mesmo tempo, somando todos os heróis
static var alive := 0

var _rids: Array[RID] = []
var _mat: ShaderMaterial
var _left := 0.3
var _time := 0.3
var _swell := 0.0


## visual: nó do herói (created_hero_visual). swell: a silhueta cresce ao sumir (m).
static func leave(visual: Node3D, tint: Color, seconds := 0.3, swell := 0.0) -> void:
	if alive >= MOST or DisplayServer.get_name() == "headless" or not visual.is_visible_in_tree():
		return
	var ghost := new()
	ghost.name = "Vulto"
	ghost.top_level = true
	ghost.call("_copy", visual, tint, seconds, swell)
	var host := visual.get_tree().current_scene
	(host if host != null else visual.get_tree().root as Node).add_child(ghost)


func _init() -> void:
	alive += 1


func _copy(visual: Node3D, tint: Color, seconds: float, swell: float) -> void:
	_time = maxf(seconds, 0.05)
	_left = _time
	_swell = swell
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("tint", tint)
	_mat.set_shader_parameter("feet", visual.global_position.y)
	var scenario := visual.get_world_3d().scenario
	var poses := {}      # esqueleto de origem -> cópia
	for node: Node in visual.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree() or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var solid := false
		var clear: Array[int] = []
		for s in mi.mesh.get_surface_count():
			var worn := mi.get_active_material(s)
			if worn is BaseMaterial3D and (worn as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
				clear.append(s)      # parte escondida ou brilho: não vira vulto
			else:
				solid = true
		if not solid:
			continue
		var copy := RenderingServer.instance_create2(mi.mesh.get_rid(), scenario)
		_rids.append(copy)
		RenderingServer.instance_set_transform(copy, mi.global_transform)
		RenderingServer.instance_geometry_set_cast_shadows_setting(copy, RenderingServer.SHADOW_CASTING_SETTING_OFF)
		for i in mi.get_blend_shape_count():
			RenderingServer.instance_set_blend_shape_weight(copy, i, mi.get_blend_shape_value(i))
		for s in mi.mesh.get_surface_count():
			if s in clear:
				RenderingServer.instance_set_surface_override_material(copy, s, mi.get_active_material(s).get_rid())
			else:
				RenderingServer.instance_set_surface_override_material(copy, s, _mat.get_rid())
		var skin := mi.get_skin_reference()
		if skin == null:
			continue
		var from := skin.get_skeleton()
		if not poses.has(from):
			var pose := RenderingServer.skeleton_create()
			var count := RenderingServer.skeleton_get_bone_count(from)
			RenderingServer.skeleton_allocate_data(pose, count)
			for b in count:
				RenderingServer.skeleton_bone_set_transform(pose, b, RenderingServer.skeleton_bone_get_transform(from, b))
			poses[from] = pose
		RenderingServer.instance_attach_skeleton(copy, poses[from])
	for pose: RID in poses.values():
		_rids.append(pose)


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		queue_free()
		return
	var t := _left / _time
	_mat.set_shader_parameter("fade", t)
	_mat.set_shader_parameter("swell", _swell * (1.0 - t * t))


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		alive -= 1
		for rid in _rids:
			RenderingServer.free_rid(rid)
		_rids.clear()

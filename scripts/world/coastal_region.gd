extends Node3D
## Static coast, harbor and river source. No network actors or per-frame spawning.

const WorldBuild = preload("res://scripts/core/world_build.gd")
const Water = preload("res://shaders/frontier_water.gdshader")
const DirtTrail = preload("res://scripts/world/dirt_trail.gd")

func _ready() -> void:
	WorldBuild.begin(self)
	_ocean()
	await WorldBuild.breathe()
	_waterfall()
	await WorldBuild.breathe()
	await _harbor()
	_coastal_life()
	WorldBuild.done(self)

func _surface(node_name: String, at: Vector3, size: Vector2, radii: Vector2, ocean := false, flow := 0.38) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = size
	mesh.subdivide_width = 180 if ocean else 24
	mesh.subdivide_depth = 160 if ocean else 32
	var mat := ShaderMaterial.new()
	mat.shader = Water
	mat.set_shader_parameter("water_center", Vector2(at.x, at.z))
	mat.set_shader_parameter("water_radii", radii)
	mat.set_shader_parameter("ocean", ocean)
	mat.set_shader_parameter("current", 0.68 if ocean else flow)
	mat.set_shader_parameter("wave_height", 0.24 if ocean else 0.035)
	if ocean:
		mat.set_shader_parameter("murk", 0.13)
	var surface := MeshInstance3D.new()
	surface.name = node_name
	surface.position = at
	surface.mesh = mesh
	surface.material_override = mat
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)

func _ocean() -> void:
	_surface("OpenSea", Vector3(-40, 0.046, 924), Vector2(1600, 1240), Vector2.ZERO, true)
	_label(Vector3(-10, 1.6, 298), "Costa das Marés / Tide Coast")
	# A graded path connects the harbor to the existing southern road.
	var points := PackedVector3Array()
	for p: Vector3 in [Vector3(0, 0, 225), Vector3(10, 0, 250), Vector3(24, 0, 278), Vector3(18, 0, 307)]:
		points.append(WorldTerrain.snap(p, 0.035))
	var trail := DirtTrail.new()
	trail.name = "HarborRoad"
	trail.centerline = points
	trail.half_widths = PackedFloat32Array([1.5, 1.5, 1.75, 2.0])
	var trail_mat := ShaderMaterial.new()
	trail_mat.shader = preload("res://shaders/trail.gdshader")
	trail.material_override = trail_mat
	add_child(trail)

func _waterfall() -> void:
	_surface("UpperRiver", Vector3(-45, 12.046, -207), Vector2(12, 33), Vector2(5.8, 16), false, 0.8)
	_surface("Spillway", Vector3(-45, 12.058, -193.9), Vector2(9.5, 6.4), Vector2(4.6, 0), false, 0.8)
	var falls := preload("res://scripts/world/waterfall.gd").new()
	falls.name = "Waterfall"
	add_child(falls)
	_hidden_cache()
	_label(Vector3(-30, 2, -169), "Cachoeira da Nascente / Headwater Falls")

func _hidden_cache() -> void:
	var cache := preload("res://scripts/world/waterfall_cache.gd").new()
	cache.name = "HiddenWaterfallCache"
	cache.position = Vector3(-46.5, WorldTerrain.height_at(-46.5, -182), -182)
	cache.harvest_yield = 12
	add_child(cache)
	cache.setup("essence", null, null, null, Vector3.ZERO, 1)
	preload("res://scripts/world/structure_models.gd").build("chest", cache.get_node("Visual"), {}, false)

func _harbor() -> void:
	var harbor := preload("res://scripts/world/harbor.gd").new()
	harbor.name = "Harbor"
	add_child(harbor)
	await WorldBuild.settled(harbor)
	_label(Vector3(20, 4.2, 303), "Porto da Foz / Rivermouth Harbor")


func _coastal_life() -> void:
	if NetworkManager.dedicated:      # gaivotas, peixes e baleias são só da tela de cada um
		return
	var life := preload("res://scripts/world/coastal_life.gd").new()
	life.name = "CoastalLife"
	add_child(life)

func _label(at: Vector3, title: String) -> void:
	var label := Label3D.new()
	label.text = title
	label.position = at
	label.font_size = 30
	label.pixel_size = 0.012
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color("#eee0b9")
	label.visibility_range_end = 45.0
	add_child(label)

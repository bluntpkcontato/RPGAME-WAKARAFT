extends Node3D
## Pontos de Ritmo das duas espadas: até cinco lascas de luz girando em volta do herói.
## Todos os jogadores veem. Quem manda os pontos é o GameDirector (_set_rhythm).

const GameData = preload("res://scripts/game/game_data.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const LIT := Color(0.8, 0.92, 1.0)
const FULL := Color(1.0, 0.84, 0.42)      # com os cinco, as lascas ficam douradas
const RADIUS := 0.78
const HEIGHT := 0.95

static var _shard: ArrayMesh
var _pips: Array[MeshInstance3D] = []
var _sizes: Array[float] = []
var _points := 0
var _spin := 0.0
var _material: StandardMaterial3D


func _init() -> void:
	name = "Ritmo"
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.albedo_color = LIT
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	# contorno escuro, como o do herói: sem ele as lascas somem no mato claro
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color(0.05, 0.08, 0.16)
	ink.cull_mode = BaseMaterial3D.CULL_FRONT
	ink.grow = true
	ink.grow_amount = 0.022
	_material.next_pass = ink
	for i in GameData.RHYTHM_MAX:
		var pip := MeshInstance3D.new()
		pip.mesh = _shard_mesh()
		pip.material_override = _material
		pip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pip.visible = false
		add_child(pip)
		_pips.append(pip)
		_sizes.append(0.0)
	set_process(false)


## Losango comprido, como uma ponta de lâmina.
static func _shard_mesh() -> ArrayMesh:
	if _shard != null:
		return _shard
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(0)
	var ring := [Vector3(0.085, 0, 0), Vector3(0, 0, 0.085), Vector3(-0.085, 0, 0), Vector3(0, 0, -0.085)]
	for i in 4:
		for point: Vector3 in [ring[i], Vector3(0, 0.24, 0), ring[(i + 1) % 4]]:
			surface.add_vertex(point)
		for point: Vector3 in [ring[i], ring[(i + 1) % 4], Vector3(0, -0.15, 0)]:
			surface.add_vertex(point)
	surface.generate_normals()
	_shard = surface.commit()
	return _shard


func show_points(points: int, burst := false) -> void:
	if burst and is_inside_tree():
		for i in _points:
			OrganicFx.sparks(get_parent().get_parent(), _pips[i].global_position, Vector3.UP, LIT, 5, 4.0, 0.9)
	if points > _points and points == GameData.RHYTHM_MAX and is_inside_tree():
		OrganicFx.sparks(get_parent().get_parent(), global_position + Vector3(0, HEIGHT, 0), Vector3.UP, FULL, 12, 4.5, 1.0)
	_points = points
	_material.albedo_color = FULL if points >= GameData.RHYTHM_MAX else LIT
	set_process(true)


func _process(delta: float) -> void:
	_spin += delta * (1.6 + 0.35 * _points)
	var alive := false
	for i in _pips.size():
		var wanted := 1.0 if i < _points else 0.0
		_sizes[i] = move_toward(_sizes[i], wanted, delta * 7.0)
		var pip := _pips[i]
		pip.visible = _sizes[i] > 0.01
		if not pip.visible:
			continue
		alive = true
		var turn := _spin + TAU * i / _pips.size()
		pip.position = Vector3(cos(turn) * RADIUS, HEIGHT + 0.06 * sin(_spin * 2.0 + i), sin(turn) * RADIUS)
		pip.rotation = Vector3(0, -turn, 0)
		pip.scale = Vector3.ONE * _sizes[i] * 1.15
	if not alive:
		set_process(false)

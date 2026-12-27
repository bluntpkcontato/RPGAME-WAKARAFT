extends Node
## Caminhos dos moradores de Azhar: uma grade de 1 m medida contra as paredes, montada aos poucos.
const Map = preload("res://scripts/world/desert_map.gd")
const AREA := Rect2i(-84,-58,118,142)
const PER_FRAME := 420
var ready_to_walk := false
var _grid := AStarGrid2D.new()
var _next := 0
var _query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	name = "Nav"
	_grid.region = AREA
	_grid.cell_size = Vector2.ONE
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	var shape := CapsuleShape3D.new()
	shape.radius = .46
	shape.height = 1.4
	_query.shape = shape
	_query.collision_mask = 1

func _physics_process(_delta: float) -> void:
	var space := get_viewport().world_3d.direct_space_state
	for i in PER_FRAME:
		if _next>=AREA.size.x*AREA.size.y:
			ready_to_walk = true
			set_physics_process(false)
			return
		var id := AREA.position+Vector2i(_next%AREA.size.x,_next/AREA.size.x)
		_next += 1
		var p := Vector2(id)
		_query.transform = Transform3D(Basis(),Map.world(p,1.25))
		var wall := false
		for hit: Dictionary in space.intersect_shape(_query,4):
			# herói e morador andam: não são parede
			if hit.collider is StaticBody3D:
				wall = true
		if wall or Map.pool_distance(p)<1.12:
			_grid.set_point_solid(id,true)

func _cell(p: Vector2) -> Vector2i:
	var id := Vector2i(p.round()).clamp(AREA.position,AREA.end-Vector2i.ONE)
	if not _grid.is_point_solid(id):
		return id
	var best := id
	var near := 99.
	for x in range(-3,4):
		for y in range(-3,4):
			var other := id+Vector2i(x,y)
			if AREA.has_point(other) and not _grid.is_point_solid(other) and Vector2(other).distance_to(p)<near:
				near = Vector2(other).distance_to(p)
				best = other
	return best

## Pontos no plano local de Azhar, com as retas já juntadas.
func route(from: Vector2,to: Vector2) -> PackedVector2Array:
	var ids := _grid.get_id_path(_cell(from),_cell(to),true)
	var out := PackedVector2Array()
	for i in ids.size():
		if i>0 and i<ids.size()-1 and ids[i]-ids[i-1]==ids[i+1]-ids[i]:
			continue
		out.append(Vector2(ids[i]))
	if not ids.is_empty() and Vector2(ids[-1]).distance_to(to)<.75:
		out.append(to)
	return out

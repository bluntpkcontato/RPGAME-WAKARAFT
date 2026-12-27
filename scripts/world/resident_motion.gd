extends RefCounted
## Portas, patrulhas e rotas rurais compartilham o teste de espaço do corpo.
var speed := 0.0
var blocked := 0.0
var _side := 1.0
var _query := PhysicsShapeQueryParameters3D.new()

func setup(npc: Node3D, solid := true) -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.31
	capsule.height = 1.42
	_query.shape = capsule
	_query.collision_mask = 1
	if solid:
		var body := AnimatableBody3D.new()
		body.name = "ResidentBody"
		body.sync_to_physics = false
		body.collision_layer = 1
		body.collision_mask = 0
		var col := CollisionShape3D.new()
		col.shape = capsule
		col.position.y = 1.0
		body.add_child(col)
		npc.add_child(body)
		_query.exclude = [body.get_rid()]

func talking(npc: Node3D, delta: float) -> bool:
	var guest := npc.get_meta("talking_to", null) as Node3D if npc.has_meta("talking_to") else null
	if not is_instance_valid(guest):
		return false
	var dir := guest.global_position - npc.global_position
	npc.global_rotation.y = lerp_angle(npc.global_rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-delta * 10.0))
	return true

func advance(npc: Node3D, goal: Vector3, pace: float, delta: float) -> float:
	var old := npc.global_position
	var dir := goal - old
	dir.y = 0
	var distance := dir.length()
	if distance < 0.001:
		speed = 0.0
		return 0.0
	dir /= distance
	var space := npc.get_world_3d().direct_space_state
	var valid := false
	for angle: float in [0.0, _side * 0.45, -_side * 0.45, _side * 0.95, -_side * 0.95, _side * 1.5, -_side * 1.5]:
		var test := dir.rotated(Vector3.UP, angle)
		var point := WorldTerrain.snap(old + test * minf(distance, 0.42))
		if absf(point.y - old.y) > 0.36 or WorldTerrain.is_deep_water(point, 0.45):
			continue
		if _near_wagon_front(npc, point):
			continue
		_query.transform = Transform3D(Basis(), point + Vector3.UP)
		if space.intersect_shape(_query, 1).is_empty():
			if angle != 0.0:
				_side = signf(angle)
			dir = test
			valid = true
			break
	if not valid:
		speed = 0.0
		blocked += delta
		return 0.0
	var yaw := atan2(-dir.x, -dir.z)
	npc.global_rotation.y = lerp_angle(npc.global_rotation.y, yaw, 1.0 - exp(-10.0 * delta))
	var facing := maxf(0.0, -npc.global_basis.z.dot(dir))
	speed = move_toward(speed, minf(pace, sqrt(7.0 * distance)) * facing, delta * 6.0)
	var step := minf(minf(speed * delta, distance), 0.30)
	var next_pos := WorldTerrain.snap(old + dir * step)
	if WorldTerrain.is_deep_water(next_pos, 0.45):
		speed = 0.0
		blocked += delta
		return 0.0
	npc.global_position = next_pos
	blocked = 0.0
	return step / maxf(delta, 0.0001)


static var _wagon_frame := -1
static var _wagons: Array[Node] = []


func _near_wagon_front(npc: Node3D, point: Vector3) -> bool:
	var frame := Engine.get_physics_frames()
	if _wagon_frame != frame:
		_wagon_frame = frame
		var tree := npc.get_tree()
		_wagons = tree.get_nodes_in_group("caravan_wagon") if tree != null else []
	for w: Node in _wagons:
		if is_instance_valid(w) and w is Node3D:
			var rel := (w as Node3D).to_local(point)
			if rel.x > -2.8 and rel.x < 4.4 and absf(rel.z) < 1.85:
				return true
	return false

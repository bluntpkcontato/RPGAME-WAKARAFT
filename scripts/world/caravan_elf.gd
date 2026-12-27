extends "res://scripts/world/traveling_elf.gd"
## Elarion, o Caravaneiro: percorre o acostamento seguro entre o acampamento da caravana
## e a clareira, cede passagem à carroça na ponte e volta direto ao acampamento ao anoitecer.
const ROAD := [
	Vector3(-98.0, 0.0, 8.2),   # Acampamento da caravana
	Vector3(-82.0, 0.0, 7.2),   # Acostamento sul do pomar (fora da pista da carroça)
	Vector3(-60.0, 0.0, 7.2),   # Aproximação oeste da ponte
	Vector3(-52.0, 0.0, 4.0),   # Cabeceira oeste da ponte
	Vector3(-38.0, 0.0, 4.0),   # Cabeceira leste da ponte
	Vector3(-24.0, 0.0, 7.4),   # Acostamento sul leste (fora do retorno da carroça)
	Vector3(-13.0, 0.0, 4.8),   # Entrada da Clareira
]
var _stop := 0
var _returning := false


func _ready() -> void:
	display_name = "Elarion, o Caravaneiro / Elarion the Caravan Trader"
	spawn_position = ROAD[0]
	super()


func _step_roaming(delta: float, near: Node3D) -> void:
	var director := _get_director()
	if director == null or not director.call("is_running"):
		_moving = false
		return
	var resting := str(director.get("phase")) in ["dusk", "night"]
	if resting and not _returning:
		_returning = true
		_wait_timer = 0.0
		_queue_path_to_camp()
	elif not resting and _returning:
		_returning = false
		_wait_timer = _rng.randf_range(1.0, 3.0)
	if resting and _waypoints.is_empty() and distance_to(ROAD[0]) < 1.2:
		_moving = false
		if near != null:
			var to_p := near.global_position - global_position
			if Vector2(to_p.x, to_p.z).length_squared() > 0.01:
				rotation.y = lerp_angle(rotation.y, atan2(-to_p.x, -to_p.z), minf(1.0, delta * 6.0))
		else:
			# Descansa de frente para o abrigo do acampamento (-98, 12).
			rotation.y = lerp_angle(rotation.y, PI, minf(1.0, delta * 3.0))
		return
	super(delta, near)


func _queue_path_to_camp() -> void:
	_waypoints.clear()
	var nearest := INF
	var nearest_idx := 0
	for i in ROAD.size():
		var d := distance_to(ROAD[i])
		if d < nearest:
			nearest = d
			nearest_idx = i
	for i in range(nearest_idx, -1, -1):
		var pt: Vector3 = ROAD[i]
		if i == nearest_idx and distance_to(pt) < 1.0 and nearest_idx > 0:
			continue
		pt.y = _ground_y(pt.x, pt.z)
		_waypoints.append(pt)
	_stop = 0


func _arrival_pause() -> float:
	if _returning:
		return 0.0
	return _rng.randf_range(5.0, 11.0)


func _plan_random_destination() -> void:
	if _returning:
		if distance_to(ROAD[0]) >= 1.2:
			_queue_path_to_camp()
		return
	var target_stop := _stop
	for _i in 6:
		var cand := _rng.randi_range(0, ROAD.size() - 1)
		if cand != _stop:
			target_stop = cand
			break
	if target_stop == _stop:
		_wait_timer = 6.0
		return
	_waypoints.clear()
	var direction := 1 if target_stop > _stop else -1
	for i in range(_stop + direction, target_stop + direction, direction):
		var pt: Vector3 = ROAD[i]
		pt.y = _ground_y(pt.x, pt.z)
		_waypoints.append(pt)
	_stop = target_stop


func interaction_info(player: Node) -> Dictionary:
	var info := super(player)
	if not info.is_empty():
		info["text"] = "Negociar com Elarion / Trade with Elarion"
	return info

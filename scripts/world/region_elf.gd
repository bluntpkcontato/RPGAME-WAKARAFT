extends "res://scripts/world/traveling_elf.gd"
## O Elfo Viajante nos outros mapas: anda pelas trilhas que o próprio mapa declara e para nos
## lugares delas. Mundo novo: uma linha em REALMS e o elfo já aparece nele.
const Desert := preload("res://scripts/world/desert_map.gd")
const Snow := preload("res://scripts/world/snow_map.gd")
## Pontas de trilhas diferentes a menos disto (m) são a mesma encruzilhada.
const JOIN := 16.0
const REALMS := {
	"neve": {"name": "SnowElf", "start": Vector2(6, 104), "lines": [
		"Chá de casca de pinheiro e boas ofertas! / Pine bark tea and fine wares!",
		"Os Galhada pagam bem por pele, mas eu pago na hora. / The Antlers pay well for hides, but I pay on the spot.",
		"Não durma perto do altar. O gelo de lá respira. / Do not sleep near the altar. The ice there breathes.",
		"Levei uma carta ao sul para uma moça sem nome. / I carried a letter south for a girl with no name.",
	]},
	"deserto": {"name": "DesertElf", "start": Vector2(-24, 28), "lines": [
		"Água, sombra e poções. Nessa ordem. / Water, shade and potions. In that order.",
		"Se a cidade sumir, espere. Ela volta para quem tem paciência. / If the city vanishes, wait. It returns to the patient.",
		"O verme sente um passo. Quatro ele não sabe contar. / The worm feels one footstep. Four it cannot count.",
		"Vi uma moça de capuz falar com um espelho. O pior é que ela esperava resposta. / I saw a hooded girl talk to a mirror. Worse, she was waiting for an answer.",
	]},
}
var realm := "deserto"
var _spots: Array[Vector2] = []      # pontos das trilhas, no mundo
var _links: Array = []
var _here := 0
var _shut := {}      # pontos a que não deu para chegar: ele tenta outro caminho
var _trail: Array[int] = []


func _ready() -> void:
	name = REALMS[realm]["name"]
	var middle := Snow.CENTER if realm == "neve" else Desert.CENTER
	var roads: Array = []
	for road: Array in (Snow.TRAILS if realm == "neve" else Desert.ROADS):
		roads.append(road.map(func(p: Variant) -> Vector2: return (Vector2(p.x, p.z) if p is Vector3 else p) + middle))
	for r in roads.size():
		for i in roads[r].size():
			_spots.append(roads[r][i])
			_links.append([])
			if i > 0:
				_link(_spots.size() - 1, _spots.size() - 2)
			for j in _spots.size() - 1 - i:
				if _spots[j].distance_to(roads[r][i]) < (JOIN if i in [0, roads[r].size() - 1] else 3.0):
					_link(_spots.size() - 1, j)
	var start: Vector2 = REALMS[realm]["start"] + middle
	_here = _closest(start)
	spawn_position = Vector3(_spots[_here].x, 0, _spots[_here].y)
	super()


func _link(a: int, b: int) -> void:
	if not b in _links[a]:
		_links[a].append(b)
		_links[b].append(a)


func _closest(at: Vector2) -> int:
	var best := 0
	for i in _spots.size():
		if _shut.has(best) or (not _shut.has(i) and _spots[i].distance_squared_to(at) < _spots[best].distance_squared_to(at)):
			best = i
	return best


func _nearest_trail_node(_pos: Vector3) -> String:
	return ""


## Caminho de trilha em trilha até um ponto sorteado; à noite não vai longe.
func _plan_random_destination() -> void:
	_waypoints.clear()
	_trail.clear()
	_here = _closest(Vector2(global_position.x, global_position.z))
	var came := {_here: -1}
	var line: Array[int] = [_here]
	var head := 0
	while head < line.size():
		for next: int in _links[line[head]]:
			if not came.has(next) and not _shut.has(next):
				came[next] = line[head]
				line.append(next)
		head += 1
	if line.size() < 2:
		_shut.clear()
		return
	var reach := line.size() - 1
	if _night() > 0.5:
		reach = mini(reach, 6)
	var goal: int = line[_rng.randi_range(1, reach)]
	while goal != -1:
		var p := _spots[goal]
		_waypoints.push_front(Vector3(p.x, _ground_y(p.x, p.y), p.y))
		_trail.push_front(goal)
		goal = came[goal]
	if _waypoints.size() > 1 and distance_to(_waypoints[0]) < 4.5:
		_waypoints.pop_front()


func _step_roaming(delta: float, near: Node3D) -> void:
	var left := _waypoints.size()
	super(delta, near)
	if left > 1 and _waypoints.is_empty():
		_shut[_trail[_trail.size() - left]] = true


func _clamped_step(origin: Vector3, dir3: Vector3, step: float) -> Vector3:
	var at := origin + dir3 * step
	return Vector3(at.x, _ground_y(at.x, at.z), at.z)


func _can_step(from_pos: Vector3, next_pos: Vector3, _on_bridge: bool) -> bool:
	if WorldTerrain.realm(next_pos) != realm or WorldTerrain.is_deep_water(next_pos, 0.35) or absf(next_pos.y - from_pos.y) > 0.7:
		return false
	_probe.transform = Transform3D(Basis.IDENTITY, next_pos + Vector3(0.0, 1.15, 0.0))
	for hit: Dictionary in get_world_3d().direct_space_state.intersect_shape(_probe, 4):
		if not WorldTerrain.is_relief(hit["collider"]):
			return false
	return true


func _is_on_bridge(_x: float, _z: float) -> bool:
	return false


func _should_yield_bridge(_target: Vector3) -> bool:
	return false


func _ground_y(x: float, z: float) -> float:
	return WorldTerrain.height_at(x, z)


func _lines() -> Array:
	return REALMS[realm]["lines"]

extends Node
## Ritmo dos moradores fora da tela. Ninguém é congelado: rotina, patrulha e conversa seguem,
## com o tempo acumulado, só que algumas vezes por segundo em vez de a cada quadro. Na vila uns
## 50 dos 68 estão fora da câmera e eram o maior gasto de script do quadro.
## Só na tela de quem joga; o servidor (sem tela) segue como sempre.

const VisualSleep = preload("res://scripts/world/visual_sleep.gd")
const LOOK := 0.14        # de quanto em quanto tempo confere quem entrou ou saiu da tela
const LOGIC := 0.30       # passo de _process fora da tela
const STEP := 0.20        # passo de _physics_process: patrulha anda no máximo 0,3 m por vez
const MARGIN := -7.0      # soma com a folga de 12 m do can_sleep: dorme a 5 m da borda da tela
const NEAR := 14.0        # perto do herói ninguém entra em ritmo lento, nem fora da tela

static var enabled := true
var _slow := {}           # id do morador -> [nós de _process, nós de _physics_process, tempo a, tempo b]
var _left := 0.0


func _ready() -> void:
	process_priority = -50
	process_physics_priority = -50
	if DisplayServer.get_name() == "headless" or VisualSleep.Online.serving:
		set_process(false)
		set_physics_process(false)


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		_left = LOOK
		_look()
	for row: Array in _slow.values():
		row[2] += delta
		if row[2] < LOGIC:
			continue
		var gone: float = row[2]
		row[2] = 0.0
		for node: Variant in row[0]:
			if is_instance_valid(node) and (node as Node).is_inside_tree() and (node as Node).can_process():
				(node as Node).call("_process", gone)


func _physics_process(delta: float) -> void:
	for row: Array in _slow.values():
		if (row[1] as Array).is_empty():
			continue
		row[3] += delta
		if row[3] < STEP:
			continue
		var gone: float = row[3]
		row[3] = 0.0
		for node: Variant in row[1]:
			if is_instance_valid(node) and (node as Node).is_inside_tree() and (node as Node).can_process():
				(node as Node).call("_physics_process", gone)


func _look() -> void:
	var hero := Vector3.INF
	for player: Node3D in get_tree().get_nodes_in_group("players"):
		if player.is_multiplayer_authority():
			hero = player.global_position
	for id: int in _slow.keys():
		if not is_instance_valid(instance_from_id(id)):
			_wake(id)
	for body: Node3D in get_tree().get_nodes_in_group("npc_bodies"):
		var id := body.get_instance_id()
		var far := enabled and hero.is_finite() and body.global_position.distance_to(hero) > NEAR \
			and VisualSleep.can_sleep(body, MARGIN)
		if far and not _slow.has(id):
			_calm(id, body)
		elif not far and _slow.has(id):
			_wake(id)


func _calm(id: int, body: Node3D) -> void:
	var owner_node := body.get_parent()
	var nodes: Array[Node] = [body]
	# quem anda com move_and_slide depende do passo do motor: esse só descansa o corpo
	if owner_node is Node3D and not owner_node is CharacterBody3D and owner_node.get_script() != null \
			and str((owner_node.get_script() as Script).resource_path).begins_with("res://scripts/world/"):
		nodes.append(owner_node)
	var logic: Array = []
	var physics: Array = []
	for node in nodes:
		if node.is_processing():
			node.set_process(false)
			logic.append(node)
		if node.is_physics_processing():
			node.set_physics_process(false)
			physics.append(node)
	# cada um no seu tempo, para não caírem todos no mesmo quadro
	var phase := float(id % 89) / 89.0
	_slow[id] = [logic, physics, phase * LOGIC, phase * STEP]


func _wake(id: int) -> void:
	var row: Array = _slow[id]
	_slow.erase(id)
	for node: Variant in row[0]:
		if is_instance_valid(node):
			(node as Node).set_process(true)
	for node: Variant in row[1]:
		if is_instance_valid(node):
			(node as Node).set_physics_process(true)

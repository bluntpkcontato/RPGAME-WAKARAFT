extends SceneTree
## Altar do Inverno de ponta a ponta: caminho andável, armadilhas, selo, chefe, baú e descanso.
##   ... --headless --path . --script res://tests/ice_cave_smoke.gd

const Maps = preload("res://scripts/world/cave_maps.gd")
const ID := "altar"
var _bad := 0


func _check(ok: bool, text: String) -> void:
	if not ok:
		_bad += 1
	print("PASS " if ok else "FAIL ", text)


func _until(test: Callable, seconds: float) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit:
		if test.call():
			return true
		await physics_frame
	return false


func _initialize() -> void:
	create_timer(100.0).timeout.connect(func() -> void: print("ICE_CAVE FAIL tempo"); quit(2))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	root.get_node("NetworkManager").call("host_game", 47100 + randi() % 300, "Gelo", {"class": "guardian"})
	await create_timer(1.0).timeout
	var hero := current_scene.get_node("Players/1") as CharacterBody3D
	hero.set("_invulnerable", 999.0)
	var caves: Node3D = director.get("caves")
	var trials: Node = caves.get("trials")

	# Entra pela boca, a pé.
	caves.call("place", hero, Maps.surface_exit(ID) + Vector3(0, 0.3, 0))
	await _until(func() -> bool: return bool(caves.get("_armed")) and not bool(caves.get("_travelling")), 5.0)
	caves.call("place", hero, Maps.mouth_trigger(ID))
	_check(await _until(func() -> bool: return Maps.cave_at(hero.global_position) == ID, 4.0), "a boca leva ao Altar")
	await create_timer(0.5).timeout

	# O corpo do herói cabe do começo ao fim: busca em passos de 0,5 m com a física de verdade.
	var space := hero.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var ball := CapsuleShape3D.new()
	ball.radius = 0.42
	ball.height = 1.7
	query.shape = ball
	query.collision_mask = 1
	query.exclude = [hero.get_rid()]
	var free := func(p: Vector3) -> bool:
		query.transform.origin = p + Vector3.UP * 1.0
		return space.intersect_shape(query, 1).is_empty()
	var reach := func() -> Dictionary:
		var origin: Vector3 = Maps.CAVES[ID]["origin"]
		var from := ((Maps.spot(ID, "U") + Vector3(0, 0, -3.0) - origin) * 2.0).round()
		var seen := {Vector2i(int(from.x), int(from.z)): true}
		var queue: Array = seen.keys()
		while not queue.is_empty():
			var at: Vector2i = queue.pop_back()
			for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var to := at + way
				if absi(to.x) > 50 or absi(to.y) > 100 or seen.has(to) or not free.call(origin + Vector3(to.x, 0, to.y) * 0.5):
					continue
				seen[to] = true
				queue.append(to)
		return seen
	var hits := func(seen: Dictionary, p: Vector3) -> bool:
		var o: Vector3 = (p - (Maps.CAVES[ID]["origin"] as Vector3)) * 2.0
		return seen.keys().any(func(c: Vector2i) -> bool: return Vector2(c.x - o.x, c.y - o.z).length() < 4.5)
	var before: Dictionary = reach.call()
	for mark: String in ["1", "2", "3"]:
		_check(hits.call(before, Maps.spot(ID, mark)), "laje %s ao alcance a pé" % mark)
	_check(not hits.call(before, Maps.spot(ID, "B")), "o selo fecha o salão")
	var leak := before.keys().filter(func(c: Vector2i) -> bool: return Maps.tile(ID, roundi(c.x * 0.25 + (Maps.cols(ID) - 1) * 0.5), roundi(c.y * 0.25 + (Maps.rows(ID) - 1) * 0.5)) == "~")
	_check(leak.is_empty(), "ninguém anda sobre o abismo (%d pontos)" % leak.size())

	# Ordem certa das lajes, andando em cima delas.
	for mark: String in ["1", "2", "3"]:
		caves.call("place", hero, Maps.spot(ID, mark) + Vector3(0, 0.1, 0))
		await create_timer(0.7).timeout
	_check(await _until(func() -> bool: return bool(trials.call("is_solved", ID)), 3.0), "I, II, III abre o selo")
	await create_timer(0.5).timeout
	var after: Dictionary = reach.call()
	_check(hits.call(after, Maps.spot(ID, "B")) and hits.call(after, Maps.spot(ID, "C")), "salão e baú ao alcance a pé")

	caves.call("place", hero, Maps.spot(ID, "B") + Vector3(0, 0.1, 5))
	var guard := func() -> Array: return get_nodes_in_group("enemies").filter(func(e: Node) -> bool: return e.get("kind") == "cave_warden" and e.call("is_alive"))
	_check(await _until(func() -> bool: return not (guard.call() as Array).is_empty(), 5.0), "o Guardião do Altar desperta")
	if not (guard.call() as Array).is_empty():
		var boss: Node = (guard.call() as Array)[0]
		_check((guard.call() as Array).size() == 1 and int(boss.get("level")) == 13, "um só, no nível %d com %d de vida" % [boss.get("level"), boss.get("max_health")])
		await create_timer(6.0).timeout
		_check(caves.call("chest_state", ID) == "held", "baú trancado com ele vivo")
		boss.call("take_damage", 1e7)
		await create_timer(1.0).timeout
	_check(caves.call("chest_state", ID) == "cleared", "guardião caído destranca o baú")
	caves.call("place", hero, Maps.spot(ID, "C") + Vector3(1.5, 0.1, 0))
	caves.call("open_chest", ID, 1)
	_check(int(caves.call("days_left", ID)) == 3, "quem fez espera 3 dias")
	caves.call("place", hero, Maps.surface_exit(ID))
	await create_timer(1.0).timeout
	_check(caves.call("chest_state", ID) == "held" and not trials.call("is_solved", ID), "o Altar se refaz quando todos saem")
	print("ICE_CAVE ", "PASS" if _bad == 0 else "FAIL (%d)" % _bad)
	quit(1 if _bad else 0)

extends SceneTree
## Rotina dos pássaros: hora a hora, susto, sono, árvore cortada e custo. Roda em --headless.
## godot --headless --path . --script res://tests/bird_life_smoke.gd

const Life = preload("res://scripts/world/bird_life.gd")
var _bad := 0
var _life: Node3D
var _director: Node
var _hero: CharacterBody3D


func _initialize() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	_director = current_scene.get_node("GameDirector")
	_director.set("autosave", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Haldor"
	hud.port_input.text = "57483"
	hud.start_host()
	for i in 10:
		await process_frame
	_hero = current_scene.get_node("Players/1")
	_life = current_scene.find_child("BirdLife", true, false)
	_check(_life != null, "BirdLife existe")
	_life.set_process(false)      # o teste dita o tempo
	var kinds := {}
	for c: Object in _life.colonies:
		kinds[c.kind] = int(kinds.get(c.kind, 0)) + c.birds.size()
	print("PÁSSAROS ", kinds, " colônias=", _life.colonies.size())
	_check(kinds.get("gull", 0) > 30 and kinds.get("pigeon", 0) > 30 and kinds.get("jay", 0) > 60, "três espécies povoadas")
	_check(_life.colonies.all(func(c: Object) -> bool: return c.perches.size() > c.birds.size()), "toda colônia tem poleiro de sobra")
	for seat: Array in [["village", Vector3(-160, 4, 40)], ["harbor", Vector3(48, 2, 285)], ["jay", Vector3.ZERO]]:
		await _day(seat[0], seat[1])
	print("RESULTADO ", "OK" if _bad == 0 else "%d FALHAS" % _bad)
	quit(_bad)


func _colony(place: String) -> Object:
	for c: Object in _life.colonies:
		if c.place == place or (place == "jay" and c.kind == "jay"):
			return c
	return null


func _day(place: String, stand: Vector3) -> void:
	var c := _colony(place)
	if stand == Vector3.ZERO:
		stand = c.center + Vector3(26, 0, 26)
	_hero.global_position = WorldTerrain.snap(stand, 0.1)
	var camera := root.get_camera_3d()
	camera.top_level = true
	for i in 3:
		await physics_frame
	c.awake = false
	var seen := {}
	for period: Array in [["dawn", "dawn", 0.9], ["morning", "day", 0.1], ["noon", "day", 0.5], ["afternoon", "day", 0.8], ["dusk", "dusk", 0.4], ["night", "night", 0.5]]:
		_director.set("phase", period[1])
		_director.set("phase_time", float(_director.get("phase_length")) * float(period[2]))
		var count := [0, 0, 0, 0]
		var jump := 0.0
		var spent := 0
		for tick in 1500:      # 50 s de vida em passos de 1/30
			camera.global_position = c.center + Vector3(0, 30, 20)
			camera.look_at(c.center)
			var was: Array = c.birds.map(func(b: Object) -> Vector3: return b.pos)
			var began := Time.get_ticks_usec()
			_life._process(1.0 / 30.0)
			spent += Time.get_ticks_usec() - began
			for i in c.birds.size():
				if tick > 0 or period[0] != "dawn":
					jump = maxf(jump, c.birds[i].pos.distance_to(was[i]))
				if tick > 750:
					count[c.birds[i].state] += 1
			if tick % 250 == 0:
				await physics_frame
				_director.set("phase", period[1])
				_director.set("phase_time", float(_director.get("phase_length")) * float(period[2]))
		seen[period[0]] = count
		_check(_life._period() == period[0], "hora certa: " + period[0])
		_check(jump < 0.75, "%s %s: ninguém dá salto (%.2f m por passo)" % [place, period[0], jump])
		var low: Array = c.birds.filter(func(b: Object) -> bool: return b.pos.y < WorldTerrain.height_at(b.pos.x, b.pos.z) - 0.15)
		_check(low.is_empty(), "%s %s: ninguém dentro do chão" % [place, period[0]])
		print("  ", place, " ", period[0], " [poleiro, chão, voo, volta]=", count, " custo=%.2f ms" % (spent / 1500.0 / 1000.0))
	# Colônia pequena varia muito em 50 s: a preferência de cada hora se mede em muitas escolhas.
	var fed := {"morning": 0, "noon": 0, "dusk": 0, "night": 0}
	for hour: String in fed:
		for i in 1500:
			fed[hour] += 1 if _life._choose(c.birds[0], hour) == Life.GROUND else 0
	_check(fed["morning"] > fed["noon"] * 1.3 and fed["dusk"] == 0 and fed["night"] == 0, "%s: come mais de manhã, nada à noite %s" % [place, fed])
	_check(seen["morning"][1] > 0 and seen["afternoon"][1] > 0 and seen["night"][1] == 0, place + ": alguém desce de dia, ninguém de noite")
	_check(c.birds.all(func(b: Object) -> bool: return b.state == Life.PERCH and b.asleep > 0.9), place + ": à noite todos dormem no poleiro")
	var seats: Array = c.birds.map(func(b: Object) -> int: return b.perch)
	seats.sort()
	var twins := false
	for i in range(1, seats.size()):
		twins = twins or seats[i] == seats[i - 1]
	_check(not twins, place + ": um pássaro por poleiro")
	# Susto: um deles no chão e o herói correndo para cima.
	_director.set("phase", "day")
	_director.set("phase_time", float(_director.get("phase_length")) * 0.12)
	for tick in 900:
		_life._process(1.0 / 30.0)
	var prey: Object = null
	for b: Object in c.birds:
		prey = b if b.state == Life.GROUND else prey
	_check(prey != null, place + ": alguém ciscando para assustar")
	if prey != null:
		_hero.global_position = prey.pos + Vector3(1.0, 0.1, 0)
		for tick in 30:
			_life._process(1.0 / 30.0)
		_check(prey.state > Life.GROUND, place + ": levanta voo com o herói perto")
		_hero.global_position = WorldTerrain.snap(stand, 0.1)
	if place == "jay":
		var b: Object = null
		for other: Object in c.birds:
			b = other if other.state == Life.PERCH and c.trees[other.perch] != null else b
		if b != null:
			var tree: Dictionary = c.trees[b.perch]
			tree["depleted"] = true
			for tick in 30:
				_life._process(1.0 / 30.0)
			_check(b.state != Life.PERCH, "árvore cortada espanta")
			tree["depleted"] = false


func _check(ok: bool, what: String) -> void:
	if not ok:
		_bad += 1
	print("ok   " if ok else "FALHA ", what)

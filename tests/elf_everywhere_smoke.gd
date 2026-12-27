extends SceneTree
## Cada mapa tem o seu elfo, que anda pelas trilhas sem travar e abre a loja.   -- [segundos]
var failed := false


func _initialize() -> void:
	create_timer(100).timeout.connect(func() -> void: quit(2))
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	failed = failed or not ok


func run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Variant = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Elfo"
	hud.port_input.text = "57962"
	hud.start_host()
	var players := current_scene.get_node("Players")
	for i in 600:
		await physics_frame
		if players.get_child_count() == 1 and get_nodes_in_group("traveling_elf").size() >= 4:
			break
	var Elf := load("res://scripts/world/traveling_elf.gd") as GDScript
	var hero: Variant = players.get_child(0)
	hero.immortal = true
	for realm: String in load("res://scripts/world/region_elf.gd").REALMS:
		# a trilha do mapa está livre de ponta a ponta
		var map: GDScript = load("res://scripts/world/snow_map.gd" if realm == "neve" else "res://scripts/world/desert_map.gd")
		var body := PhysicsShapeQueryParameters3D.new()
		var ball := SphereShape3D.new()
		ball.radius = .4
		body.shape = ball
		body.collision_mask = 1
		var shut := {}
		for road: Array in map.get("TRAILS" if realm == "neve" else "ROADS"):
			for k in road.size() - (2 if realm == "deserto" and road[-1] == Vector2(0, -60) else 1):      # a última é a porta da pirâmide
				var a: Vector2 = Vector2(road[k].x, road[k].z if road[k] is Vector3 else road[k].y) + map.CENTER
				var b: Vector2 = Vector2(road[k + 1].x, road[k + 1].z if road[k + 1] is Vector3 else road[k + 1].y) + map.CENTER
				for s in ceili(a.distance_to(b)):
					var p: Vector2 = a.move_toward(b, s)
					var ways := 0      # dá para contornar por algum lado?
					for off: float in [0.0, 2.5, -2.5, 5.0, -5.0, 7.5, -7.5]:
						var q: Vector2 = p + (b - a).orthogonal().normalized() * off
						body.transform.origin = Vector3(q.x, WorldTerrain.height_at(q.x, q.y) + 1.0, q.y)
						ways += int(hero.get_world_3d().direct_space_state.intersect_shape(body, 8).all(func(hit: Dictionary) -> bool:
							return not hit["collider"] is StaticBody3D or WorldTerrain.is_relief(hit["collider"])))
					if ways == 0:
						shut[Vector2i(p)] = 1
		check(shut.is_empty(), realm + ": trilhas livres " + str(shut.keys()))
		var mine := get_nodes_in_group("traveling_elf").filter(func(e: Node3D) -> bool: return WorldTerrain.realm(e.global_position) == realm)
		check(mine.size() == 1, realm + ": um elfo")
		var elf: Variant = mine[0]
		var visited := {}
		var stuck := 0
		var walked := 0.0
		for i in 9000:      # 5 minutos do mundo, direto na rotina dele
			var from: Vector3 = elf.global_position
			elf._wait_timer = minf(elf._wait_timer, .1)
			elf._step_roaming(1.0 / 30.0, null)
			walked += from.distance_to(elf.global_position)
			visited[Vector2i(elf.global_position.x / 20.0, elf.global_position.z / 20.0)] = 1
			if elf._stuck_timer > 1.7:
				stuck += 1
				print("  parou em ", elf.global_position.snapped(Vector3.ONE * .1), " indo a ", elf._waypoints.slice(0, 1))
			if i % 30 == 0 and absf(elf.global_position.y - WorldTerrain.height_at(elf.global_position.x, elf.global_position.z)) > .2:
				check(false, realm + ": pé fora do chão")
		check(walked > 380.0 and visited.size() > 8, "%s: andou %d m por %d quadras" % [realm, walked, visited.size()])
		check(stuck < 6, "%s: travou %d vezes" % [realm, stuck])
		hero.global_position = elf.global_position + Vector3(2, .1, 0)
		await physics_frame
		check(elf.interaction_info(hero).get("kind", "") == "elf_shop" and director.near_traveling_elf(hero.global_position), realm + ": abre a loja")
		check(Elf.nearest(self, hero.global_position) == elf, realm + ": é o que o mapa mostra")
	print("ELF EVERYWHERE ", "FAIL" if failed else "PASS")
	quit(int(failed))

extends SceneTree
## Regra de todo mundo: o relevo nunca prende o passo nem engole golpe e tiro.
## Um corpo igual ao do herói cruza cada mapa e um tiro reto sai de cada ponto dessas linhas.
##   godot --headless --path . --script res://tests/relief_rules_smoke.gd [-- mapa]
## Mundo novo: ponha a área jogável dele em MAPS.
const Snow = preload("res://scripts/world/snow_map.gd")
const Desert = preload("res://scripts/world/desert_map.gd")
const SPEED := 6.0
const GAP := 11.0
var fails := 0


func _initialize() -> void:
	create_timer(170.0).timeout.connect(func() -> void: quit(2))
	run.call_deferred()


func run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Variant = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	for i in 8:
		await physics_frame
	var only := OS.get_cmdline_user_args()
	var maps := {
		"ermo": Rect2(-150, -130, 290, 380),
		"neve": Rect2(Snow.CENTER - Snow.PLAY, Snow.PLAY * 2.0).grow(-8.0),
		"deserto": Rect2(Desert.CENTER - Desert.PLAY, Desert.PLAY * 2.0).grow(-8.0),
	}
	for title: String in maps:
		if only.is_empty() or title in only:
			await cross(title, maps[title], director)
	print("RELIEF RULES ", "PASS" if fails == 0 else "FAIL %d" % fails)
	quit(mini(fails, 1))


func cross(title: String, area: Rect2, director: Variant) -> void:
	var hero := (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	var walker := CharacterBody3D.new()
	walker.collision_mask = 1
	walker.floor_max_angle = deg_to_rad(WorldTerrain.WALK_ANGLE)
	walker.floor_snap_length = 0.3
	for c: Node in hero.get_children():
		if c is CollisionShape3D:
			walker.add_child(c.duplicate())
	hero.free()
	current_scene.add_child(walker)
	await physics_frame
	var step := SPEED / Engine.physics_ticks_per_second
	var stuck := {}
	var steps := 0
	var shots := 0
	var eaten := {}
	var cliffs := 0
	for axis in 2:
		var lanes := int((area.size.y if axis == 0 else area.size.x) / GAP)
		for lane in lanes:
			for sense: float in [1.0, -1.0]:
				var way := Vector3(sense, 0, 0) if axis == 0 else Vector3(0, 0, sense)
				var run_length := area.size.x if axis == 0 else area.size.y
				var travelled := 0.0
				while travelled < run_length:
					var along := travelled if sense > 0.0 else run_length - travelled
					var at := area.position + (Vector2(along, (lane + 0.5) * GAP) if axis == 0 else Vector2((lane + 0.5) * GAP, along))
					var spot := WorldTerrain.snap(Vector3(at.x, 0, at.y), 0.04)
					# pousa a cada 4 m: uma parede de verdade não estraga o resto da linha
					walker.global_position = spot
					walker.velocity = Vector3.ZERO
					if WorldTerrain.is_deep_water(spot) or walker.test_move(walker.global_transform.translated(Vector3.UP * 0.25), Vector3.ZERO):
						travelled += 4.0
						continue
					var slow := 0
					for i in int(4.0 / step):
						var before := walker.global_position
						walker.velocity = way * SPEED + Vector3.DOWN * (0.0 if walker.is_on_floor() else 4.0)
						var uphill := WorldTerrain.ride(walker)
						walker.move_and_slide()
						if uphill:
							WorldTerrain.settle(walker)
						steps += 1
						var moved := Vector2(walker.global_position.x - before.x, walker.global_position.z - before.z).length()
						var by_ground := false
						var by_other := false
						for k in walker.get_slide_collision_count():
							var hit := walker.get_slide_collision(k)
							if relief(hit.get_collider()):
								by_ground = true
							else:
								by_other = true
						slow = slow + 1 if moved < step * 0.5 and by_ground and not by_other else 0
						if slow == 6:
							var p := walker.global_position
							# penhasco (parede com mais de 2,2 m) barra; degrau e ondulação, nunca
							var wall := 0.0
							for k in 6:
								wall = maxf(wall, WorldTerrain.height_at(p.x + way.x * (k + 1) * 0.6, p.z + way.z * (k + 1) * 0.6) - p.y)
							if wall > 2.2:
								cliffs += 1
								break
							stuck[Vector2i(roundi(p.x / 6.0), roundi(p.z / 6.0))] = [p.snapped(Vector3.ONE * 0.1), snappedf(WorldTerrain.slope_deg(p.x, p.z), 1.0), way, walker.get_slide_collision(0).get_normal().snapped(Vector3.ONE * 0.01), walker.is_on_floor()]
							break
					if int(travelled) % 8 == 0:      # alvo no chão a 9 m, como quem mira com o mouse
						var there := WorldTerrain.snap(spot + way * 9.0)
						if area.has_point(Vector2(there.x, there.z)):
							shots += 1
							var from := spot + Vector3.UP * 1.1
							var to := there + Vector3.UP * 1.1
							var hit: Dictionary = director.scenery_hit(from, to - from, from.distance_to(to) - 0.3)
							if not hit.is_empty() and relief(hit["collider"]):
								eaten[Vector2i(roundi(spot.x / 6.0), roundi(spot.z / 6.0))] = spot.snapped(Vector3.ONE * 0.1)
					travelled += 4.0
	walker.queue_free()
	print("%s: %d passos, trava em %d lugares (penhascos: %d), relevo engole tiro em %d de %d" % [title, steps, stuck.size(), cliffs, eaten.size(), shots])
	fails += int(steps < 50000) + int(shots < 500)      # linha que não andou não prova nada
	var n := 0
	for key: Vector2i in stuck:
		if n < 14:
			print("  TRAVA ", stuck[key][0], " ladeira ", stuck[key][1], " rumo ", stuck[key][2], " normal ", stuck[key][3], " no chão ", stuck[key][4])
		n += 1
	fails += int(not stuck.is_empty()) + int(not eaten.is_empty())


static func relief(node: Object) -> bool:
	return WorldTerrain.is_relief(node)

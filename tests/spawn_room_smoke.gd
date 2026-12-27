extends SceneTree
## Cada bicho da neve e do deserto nasce em chão livre: nem dentro de pedra, nem na vila.
const Data = preload("res://scripts/game/game_data.gd")


func _initialize() -> void:
	create_timer(80).timeout.connect(func() -> void: quit(2))
	run.call_deferred()


func run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	for i in 10:
		await physics_frame
	var bad := 0
	var ball := SphereShape3D.new()
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = ball
	ask.collision_mask = 1
	for row: Dictionary in Data.WILD_ENCOUNTERS:
		var at := WorldTerrain.snap(row["pos"])
		if WorldTerrain.realm(at) == "ermo":
			continue
		ball.radius = float(Data.ENEMIES[row["kind"]]["radius"])
		ask.transform.origin = at + Vector3.UP * (ball.radius + .35)
		for hit: Dictionary in root.world_3d.direct_space_state.intersect_shape(ask, 6):
			if hit["collider"] is StaticBody3D and not WorldTerrain.is_relief(hit["collider"]):
				bad += 1
				print("PRESO ", row["kind"], " ", at, " em ", hit["collider"].get_parent().name)
	print("SPAWN ROOM ", "FAIL" if bad else "PASS")
	quit(int(bad > 0))

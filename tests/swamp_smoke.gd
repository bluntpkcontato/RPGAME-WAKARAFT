extends SceneTree
## Brejo jogável: o herói cruza trilhas, passarela e charcos andando de verdade, e um bicho atravessa a água.
## godot --headless --path . --script res://tests/swamp_smoke.gd
const KEYS := ["move_left", "move_right", "move_forward", "move_back"]
const WALKS := {
	"trilha leste": [Vector2(-80, 207), Vector2(-90, 210), Vector2(-104, 214)],
	"passarela": [Vector2(-104.6, 216), Vector2(-105.4, 213.4), Vector2(-108.4, 199.2), Vector2(-109.5, 198.8)],
	"trilha da toca": [Vector2(-108, 200), Vector2(-120, 194), Vector2(-130, 185.6)],
	"charco sul": [Vector2(-117.5, 220), Vector2(-117.5, 226)],
	"charco norte": [Vector2(-104, 212), Vector2(-107, 206)],
}
var failed := 0


func _initialize() -> void:
	create_timer(110).timeout.connect(func(): print("FALHA tempo"); quit(2))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Teste"
	hud.port_input.text = str(47400 + OS.get_process_id() % 300)
	hud.start_host()
	for i in 10:
		await process_frame
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	Engine.time_scale = 2.0
	for walk: String in WALKS:
		var path: Array = WALKS[walk]
		_place(player, path[0])
		var swam := false
		var arrived := true
		for i in range(1, path.size()):
			var left := 600
			while left > 0 and _flat(player).distance_to(path[i]) > 0.7:
				left -= 1
				_steer(player, path[i])
				player.set("health", 150.0)
				for enemy in director.call("get_enemies"):
					enemy.queue_free()
				swam = swam or bool(player.get("swimming"))
				await physics_frame
			arrived = arrived and left > 0
		_steer(player, _flat(player))
		_check(walk + ": chega ao fim", arrived, str(_flat(player)))
		_check(walk + ": sem nadar", not swam, "")
	# Dois lugares, a mesma distância: um no seco (referência) e outro com água no meio.
	for side: Array in [["no seco", Vector2(-70, 190), Vector2(-70, 199)], ["pelo charco", Vector2(-107, 210.5), Vector2(-107.6, 202)]]:
		for kind: String in ["wolf", "marsh_toad"]:
			_place(player, side[1])
			for i in 20:
				await physics_frame
			var mob: Node3D = director.call("_spawn_creature", kind, WorldTerrain.snap(Vector3(side[2].x, 0, side[2].y), 0.2), "", "")
			var start := mob.global_position.distance_to(player.global_position)
			var near := start
			var reach := 5.8 if kind == "marsh_toad" else 3.0      # o sapo cospe de longe
			for i in 600:
				player.set("health", 150.0)
				if not is_instance_valid(mob):
					break
				near = minf(near, mob.global_position.distance_to(player.global_position))
				if near < reach:
					break
				await physics_frame
			_check("%s chega %s" % [kind, side[0]], near < reach, "%.1f -> %.1f" % [start, near])
			if is_instance_valid(mob):
				mob.queue_free()
	var elf := WorldTerrain.height_at(-104, 214)
	_check("ponto da elfa no seco", elf > 0.05, str(elf))
	print("SWAMP falhas=", failed)
	quit(1 if failed else 0)


func _flat(n: Node3D) -> Vector2:
	return Vector2(n.global_position.x, n.global_position.z)


func _place(player: CharacterBody3D, at: Vector2) -> void:
	player.global_position = WorldTerrain.snap(Vector3(at.x, 0, at.y), 0.4)
	player.velocity = Vector3.ZERO


## Aperta as teclas na direção do alvo; a câmera olha para noroeste.
func _steer(player: Node3D, to: Vector2) -> void:
	for key: String in KEYS:
		Input.action_release(key)
	var way := to - _flat(player)
	if way.length() < 0.01:
		return
	var cam := root.get_camera_3d().global_basis
	var right := Vector2(cam.x.x, cam.x.z).normalized()
	var front := Vector2(-cam.z.x, -cam.z.z).normalized()
	way = way.normalized()
	var x := way.dot(right)
	var y := way.dot(front)
	Input.action_press("move_right" if x > 0 else "move_left", absf(x))
	Input.action_press("move_forward" if y > 0 else "move_back", absf(y))


func _check(what: String, ok: bool, more: String) -> void:
	print("OK    " if ok else "FALHA ", what, " ", more)
	if not ok:
		failed += 1

extends SceneTree
## Marcas do combo, estouro, salto da trava ao matar e estados do anel.
##   godot --headless --path . --script res://tests/marks_smoke.gd

const GameData = preload("res://scripts/game/game_data.gd")

var _failures := 0


func _initialize() -> void:
	var ok := await _run()
	if not ok:
		_failures += 1
		push_error("FAIL _run aborted early")
	print("MARKS ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> bool:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Tester"
	hud.port_input.text = "57461"
	hud.start_host()
	await _frames(8)
	var player := current_scene.get_node_or_null("Players/1") as Node3D
	_expect(player != null, "Host spawned")
	if player == null:
		return false
	player.global_position = Vector3(0, WorldTerrain.height_at(0, 6), 6)

	var bear: Node3D = await _spawn(director, "troll")
	_expect(bear != null, "Boss spawned")
	if bear == null:
		return false
	bear.set_physics_process(false)
	bear.global_position = player.global_position + Vector3(0, 0, -2.0)
	await _frames(2)

	# 1. O combo básico marca (até o limite), o especial estoura.
	var guardian := str(player.get("class_id")) == "guardian"
	for i in 5:
		director.call("resolve_attack", player, i % 3, player.global_position, Vector3.FORWARD)
		await _frames(3 if guardian else 45)
		if i == 0:
			_expect(int(bear.get("marks")) >= 1, "Basic hit leaves a mark (%s)" % player.get("class_id"))
	_expect(int(bear.get("marks")) == GameData.MARK_MAX, "Marks cap at %d" % GameData.MARK_MAX)
	var pips := bear.get_node_or_null("MarkPips") as MeshInstance3D
	_expect(pips != null and pips.visible, "Mark pips are shown over the enemy")

	director.call("_mark_enemy", bear)
	var before := float(bear.get("health"))
	director.call("_hit_enemy", bear, 10.0, null, Vector3.ZERO, false, "", true)
	_expect(int(bear.get("marks")) == 0, "Burst consumes every mark")
	_expect(before - float(bear.get("health")) >= 10.0 + 3.0 * GameData.MARK_BURST_DAMAGE - 0.5, "Burst adds damage per mark")
	await _frames(2)
	_expect(pips == null or not pips.visible, "Pips hide after the burst")

	bear.call("add_mark")
	director.call("resolve_special", player, player.global_position, Vector3.FORWARD)
	await _frames(3)
	if str(player.get("class_id")) != "ranger":
		_expect(int(bear.get("marks")) == 0, "The special (Q) bursts the marks")

	# 1b. Projéteis (Arcanista e Patrulheiro) marcam; armadilha e flecha estouram.
	var own_class := str(player.get("class_id"))
	for class_id: String in ["arcanist", "ranger"]:
		player.set("class_id", class_id)
		bear.call("consume_marks")
		director.call("resolve_attack", player, 0, player.global_position, Vector3.FORWARD, bear.global_position + Vector3(0, 0.9, 0))
		await _wait_for(func() -> bool: return int(bear.get("marks")) > 0, 1.5)
		_expect(int(bear.get("marks")) == 1, "%s shot leaves a mark" % class_id)
	bear.call("add_mark")
	director.call("resolve_special", player, player.global_position, Vector3.FORWARD)
	await _wait_for(func() -> bool: return int(bear.get("marks")) == 0, 1.5)
	_expect(int(bear.get("marks")) == 0, "Ranger trap bursts the marks when it snaps")
	bear.call("add_mark")
	director.call("_cast_technique", "ranger", player, Vector3.FORWARD, {}, bear.global_position + Vector3(0, 0.9, 0))
	await _wait_for(func() -> bool: return int(bear.get("marks")) == 0, 1.5)
	_expect(int(bear.get("marks")) == 0, "Ranger technique arrow bursts the marks")
	player.set("class_id", own_class)

	# 2. As marcas vencem.
	bear.call("add_mark")
	bear.set("_mark_time", 0.05)
	bear.set_physics_process(true)
	await _wait_for(func() -> bool: return int(bear.get("marks")) == 0, 1.5)
	_expect(int(bear.get("marks")) == 0, "Marks expire")
	bear.set_physics_process(false)
	bear.set("state", "chase")

	# 3. Anel: dourado, vermelho com pouca vida, piscando quando dá para interromper.
	player.set("locked_target", bear)
	await _frames(12)
	var ring_mat: StandardMaterial3D = player.get("_target_ring_material")
	_expect(ring_mat != null and ring_mat.albedo_color.is_equal_approx(Color("#f4c254")), "Ring is gold on a healthy target")
	bear.set("health", float(bear.get("max_health")) * 0.2)
	await _frames(3)
	_expect(ring_mat.albedo_color.is_equal_approx(Color("#ff3b30")), "Ring turns red on low health")
	bear.set("interruptible", true)
	var blinked := await _wait_for(func() -> bool: return ring_mat.albedo_color.is_equal_approx(Color.WHITE), 1.0)
	_expect(blinked, "Ring blinks when a heavy hit would interrupt")
	bear.set("interruptible", false)
	bear.call("take_damage", 99999.0, player)
	await _frames(4)

	# 4. Matar o alvo travado salta para o próximo; C solta e não volta sozinho.
	for enemy: Node in director.call("get_enemies"):
		enemy.queue_free()
	await _frames(3)
	var first: Node3D = await _spawn(director, "wolf")
	var second: Node3D = await _spawn(director, "wolf", first)
	_expect(first != null and second != null, "Two wolves spawned")
	if first == null or second == null:
		return false
	for wolf: Node3D in [first, second]:
		wolf.set_physics_process(false)
	first.global_position = player.global_position + Vector3(2, 0, 0)
	second.global_position = player.global_position + Vector3(-3, 0, 0)
	await _frames(2)
	_expect(second.get("interruptible") == false, "Idle wolf is not interruptible")
	player.set("locked_target", first)
	await _frames(3)
	first.call("take_damage", 99999.0, player)
	await _frames(4)
	_expect(player.get("locked_target") == second, "Kill moves the lock to the nearest enemy")
	player.call("clear_target")
	await _frames(4)
	_expect(player.get("locked_target") == null, "Releasing the lock keeps it released")

	second.set_physics_process(true)
	second.call("_begin_attack", (second.get("data")["attacks"] as Array)[0], Vector3.FORWARD)
	await _frames(3)
	_expect(second.get("interruptible") == true, "Wolf winding up is interruptible")

	root.get_node("NetworkManager").call("leave_game")
	await _frames(4)
	return true


func _spawn(director: Node, kind: String, skip: Node = null) -> Node3D:
	director.call("_queue_spawn", kind, 0.0, 0)
	var found: Array = [null]
	await _wait_for(func() -> bool:
		for enemy: Node in director.call("get_enemies"):
			if enemy != skip and str(enemy.get("kind")) == kind:
				found[0] = enemy
				return true
		return false, 3.0)
	return found[0]


func _expect(ok: bool, label: String) -> void:
	if ok:
		print("  ok  ", label)
	else:
		_failures += 1
		print("FAIL  ", label)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _wait_for(pred: Callable, seconds: float) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit:
		if pred.call():
			return true
		await process_frame
	return pred.call()

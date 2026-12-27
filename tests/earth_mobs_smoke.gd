extends SceneTree
## Mobs da terra contra quem atira de longe: quanto demoram para atacar levando tiro sem parar,
## e se a segunda etapa ("echo") e o golpe emendado ("follow") de cada um funcionam.
##   godot --headless --path . --script res://tests/earth_mobs_smoke.gd [-- arcanist|ranger|golpes|poderes] [mob ...]
##   godot --path . --script res://tests/earth_mobs_smoke.gd -- <pasta absoluta>   # com janela: fotos

const GameData = preload("res://scripts/game/game_data.gd")
const WALKERS := ["slime", "wolf", "boar", "tiger", "goblin", "goblin_dark", "hood_raider", "spider", "mecawolf", "scorpion_fox", "marsh_toad", "crystal_golem"]
var _failed := 0
var _out := ""
var _director: Node
var _player: Node3D
var _stage := Vector3.ZERO


func _initialize() -> void:
	create_timer(400.0).timeout.connect(func() -> void: print("TEMPO ESGOTADO"); quit(2))
	var args := OS.get_cmdline_user_args()
	var part := args[0] if args.size() > 0 else ""      # "arcanist", "ranger", "golpes" ou a pasta das fotos
	_out = part if part.is_absolute_path() else ""
	seed(7)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	_director = current_scene.get_node("GameDirector")
	_director.set("autosave", false)
	_director.set("character_save_enabled", false)
	root.get_node("NetworkManager").call("host_game", 57000 + OS.get_process_id() % 900, "Terra", {"class": "arcanist"})
	await create_timer(1.0).timeout
	_director.set("phase_time", float(_director.get("phase_length")) * 0.4)
	_player = current_scene.get_node("Players/1")
	_player.set("max_health", 1e6)
	_player.set("health", 1e6)
	_stage = _open_ground()
	print("PALCO %s" % _stage)
	for style: String in ["arcanist", "ranger"]:
		if part in ["", style]:
			for kind: String in WALKERS:
				await _under_fire(style, kind)
	for kind: String in GameData.ENEMIES if part not in ["arcanist", "ranger", "poderes"] else {}:
		if args.size() > 1 and kind not in args:
			continue
		if not kind.begins_with("frost") and kind != "cave_warden":
			await _second_stage(kind)
	if part not in ["arcanist", "ranger", "golpes"]:
		await _own_powers()
		_no_repeats()
	print("EARTH_MOBS %s (%d falhas)" % ["OK" if _failed == 0 else "FALHOU", _failed])
	quit(1 if _failed else 0)


## Um lugar plano e sem obstáculo, para a medida não depender de árvore.
func _open_ground() -> Vector3:
	var space := root.get_viewport().world_3d.direct_space_state
	for r in range(20, 200, 6):
		for a in 24:
			var at := WorldTerrain.snap(Vector3(cos(TAU * a / 24.0) * r, 0, sin(TAU * a / 24.0) * r))
			var good := true
			for p in 16:
				var q := WorldTerrain.snap(at + Vector3.FORWARD.rotated(Vector3.UP, TAU * p / 8.0) * (6.0 if p < 8 else 12.0))
				good = good and absf(q.y - at.y) < 0.8 and not WorldTerrain.is_deep_water(q) and GameData.in_world(Vector2(q.x, q.z), 4.0)
			if not good:
				continue
			var box := PhysicsShapeQueryParameters3D.new()
			var ball := SphereShape3D.new()
			ball.radius = 12.0
			box.shape = ball
			box.collision_mask = 1
			box.transform.origin = at + Vector3.UP * 12.9
			if space.intersect_shape(box, 1).is_empty():
				return at
	return WorldTerrain.snap(Vector3(8, 0, 30))


func _clear() -> void:
	for enemy: Node in get_nodes_in_group("enemies"):
		enemy.queue_free()
	await physics_frame


## O herói fica parado a 10 m e o combo não para.
func _under_fire(who: String, kind: String) -> void:
	await _clear()
	var kit: Dictionary = GameData.CLASSES[who]
	var steps: Array = kit["basic"]["steps"]
	_player.set("class_id", who)
	_player.set_physics_process(false)
	_player.global_position = _stage + Vector3(0, 0.1, 5)
	var enemy: Node3D = _director.call("_spawn_creature", kind, WorldTerrain.snap(_stage + Vector3(0, 0, -5)))
	enemy.set("max_health", 1e6)
	enemy.set("health", 1e6)
	await create_timer(0.5).timeout
	var t := 0.0
	var next := 0.0
	var step := 0
	var hits := 0
	var first := -1.0
	var tick := 1.0 / Engine.physics_ticks_per_second
	while t < 12.0:
		await physics_frame
		t += tick
		for other: Node in get_nodes_in_group("enemies"):
			if other != enemy:
				other.queue_free()
		var way := enemy.global_position - _player.global_position
		way.y = 0.0
		if t >= next and way.length() <= float(kit["basic"]["range"]):
			var s: Dictionary = steps[step % 3]
			for i in int(s.get("count", 1)):
				enemy.call("take_damage", 1.0, _player, way.normalized() * 2.0, step % 3 == 2)
			hits += 1
			next = t + float(s["time"])
			step += 1
		if str(enemy.get("state")) in ["strike", "lunge"] and not (enemy.get("_attack") as Dictionary).get("harmless", false):
			first = t
			break
	print("SOB FOGO %-9s %-14s primeiro golpe em %s (%d tiros)" % [who, kind, "%.1f s" % first if first > 0.0 else "NUNCA (12 s)", hits])
	_check(first > 0.0 and first < 6.0, "%s alcança %s" % [kind, who])


func _second_stage(kind: String) -> void:
	var attacks: Array = GameData.ENEMIES[kind]["attacks"]
	if not attacks.any(func(a: Dictionary) -> bool: return a.has("echo") or a.has("follow")):
		return
	await _clear()
	_player.set("class_id", "arcanist")
	_player.set_physics_process(false)
	_player.global_position = _stage + Vector3(0, 0.1, 4.0)
	var enemy: Node3D = _director.call("_spawn_creature", kind, _stage)
	await create_timer(0.6).timeout
	for attack: Dictionary in attacks:
		if attack.has("echo"):
			enemy.set_physics_process(false)
			enemy.global_position = _stage
			enemy.rotation.y = PI
			enemy.set("_attack_yaw", PI)      # é ele que diz para onde o golpe aponta
			enemy.set("_target_player", _player)
			enemy.set("_attack_origin", _stage)
			var spec: Dictionary = attack["echo"]
			var heart := _stage + Vector3(0, 0, float(attack.get("offset", 0.0)))
			var far := float(spec.get("from", 0.0))
			_player.global_position = (_stage if spec["pattern"] == "fan" else heart) + Vector3(0, 0.1, far + 0.01)
			if spec["pattern"] == "ring":
				_player.global_position = heart + Vector3(0, 0.1, 0) + Vector3(0, 0, 1).rotated(Vector3.UP, 0.0) * far
			if spec["pattern"] == "trail":
				_player.global_position = heart + Vector3(0, 0.1, 0)
			var before := float(_player.get("health"))
			enemy.call("_start_echo", spec, heart, 100.0)
			var whole := float(spec["delay"]) + float(spec.get("gap", 0.0)) * (int(spec["count"]) if spec["pattern"] in ["chase", "rain", "sweep", "trail", "cage"] else int(spec.get("rows", 1)))
			await create_timer(whole * 0.8).timeout
			await _shot("%s_eco" % kind)
			await create_timer(whole * 0.2 + 0.12).timeout
			await _shot("%s_eco2" % kind)
			await create_timer(0.3).timeout
			_check(float(_player.get("health")) < before, "%s: a segunda etapa acerta quem fica parado" % kind)
		if attack.has("follow"):
			enemy.set_physics_process(true)
			enemy.global_position = _stage
			_player.global_position = _stage + Vector3(0, 0.1, 3.0)
			enemy.set("_target_player", _player)
			enemy.call("_begin_attack", attack, _player.global_position - _stage)
			var seen := false
			for i in 240:
				await physics_frame
				if (enemy.get("_attack") as Dictionary) == attack["follow"]:
					seen = true
					break
			_check(seen, "%s emenda o segundo golpe" % kind)
			await create_timer(1.6).timeout


## Poderes próprios: prender, puxar, empurrar, pesar o passo, uivar e reaparecer nas costas.
func _own_powers() -> void:
	for kind: String in ["spider", "cave_queen", "marsh_toad", "zoifly", "slime", "hood_raider", "wolf", "rift_wraith"]:
		await _clear()
		var enemy: Node3D = _director.call("_spawn_creature", kind, _stage)
		var mate: Node3D = _director.call("_spawn_creature", kind, WorldTerrain.snap(_stage + Vector3(4, 0, -3))) if kind == "wolf" else null
		if mate != null:
			mate.set_physics_process(false)
		await create_timer(0.6).timeout
		for attack: Dictionary in GameData.ENEMIES[kind]["attacks"]:
			if not ["root", "shove", "pool", "trap", "call", "blink"].any(func(key: String) -> bool: return attack.has(key)):
				continue
			var gap := 1.6 if attack.has("pool") or float(attack.get("shove", 0.0)) > 0.0 else 4.0
			enemy.global_position = _stage
			enemy.set("state", "chase")
			_player.global_position = _stage + Vector3(0, 0.1, gap)
			for what: String in ["_root_left", "_mire_left"]:
				_player.set(what, 0.0)
			_player.set("_knock", Vector3.ZERO)
			_player.set("_invulnerable", 0.0)
			_player.set("downed", false)
			var before := float(_player.get("health"))
			enemy.set("_target_player", _player)
			enemy.set_physics_process(true)
			enemy.call("_begin_attack", attack, _player.global_position - _stage)
			if attack.has("trap"):
				for i in 90:
					await physics_frame
					if not (enemy.get("_traps") as Array).is_empty():
						break
				var traps: Array = enemy.get("_traps")
				_check(traps.size() >= 1, "%s arma %d armadilhas" % [kind, traps.size()])
				await create_timer(0.3).timeout
				await _shot("%s_armadilha" % kind)
				_check(float(_player.get("_root_left")) <= 0.0, "armadilha só vale depois de armada e pisada")
				if traps.is_empty():
					continue
				_player.global_position = traps[0]["at"]
				await create_timer(0.5).timeout
				await _shot("%s_armadilha2" % kind)
				_check(float(_player.get("_root_left")) > 0.0 and float(_player.get("health")) < before, "%s: a armadilha fere e prende" % kind)
				continue
			var knock := 0.0
			var last := float(attack["windup"]) + float(attack.get("lunge_time", 0.4)) + 0.15
			for i in int(last * Engine.physics_ticks_per_second) + 4:
				await physics_frame
				var push: Vector3 = _player.get("_knock")
				knock = push.z if absf(push.z) > absf(knock) else knock
			await _shot("%s_poder" % kind)
			if attack.has("root"):
				_check(float(_player.get("_root_left")) > 0.0, "%s: a teia prende" % kind)
			if attack.has("shove"):
				_check(signf(knock) == signf(float(attack["shove"])), "%s: %s o herói (%.1f)" % [kind, "puxa" if float(attack["shove"]) < 0.0 else "empurra", knock])
			if attack.has("pool"):
				_player.global_position = enemy.global_position + Vector3(0, 0.1, 0)
				await create_timer(0.9).timeout
				await _shot("%s_poca" % kind)
				_check(float(_player.get("_mire_left")) > 0.0, "%s: a poça pesa o passo" % kind)
			if attack.has("call"):
				_check(float(enemy.get("_frenzy")) > 0.0 and float(mate.get("_frenzy")) > 0.0, "%s: o uivo acende a matilha" % kind)
			if attack.has("blink"):
				_check(enemy.global_position.z > _player.global_position.z + 0.5, "%s reaparece nas costas" % kind)
			enemy.set_physics_process(false)
			await create_timer(0.5).timeout


## Dois mobs diferentes não podem ter o mesmo poder (os de gelo ficam como estão; família e
## capangas do mesmo chefe também contam). "bone" e "soul_bolt" são da mesma ordem de mortos.
func _no_repeats() -> void:
	var owners := {}
	for kind: String in GameData.ENEMIES:
		if kind.begins_with("frost") or kind == "cave_warden":
			continue
		for attack: Dictionary in GameData.ENEMIES[kind]["attacks"]:
			var echo: Dictionary = attack.get("echo", {})
			if not echo.is_empty():
				var key := "%s em %s" % [echo["fx"], echo["pattern"]]
				if not owners.has(key):
					owners[key] = []
				if kind not in owners[key]:
					owners[key].append(kind)
	for key: String in owners:
		_check(owners[key].size() == 1 or key == "rock em fan", "%s: %s" % [key, ", ".join(owners[key])])


func _shot(label: String) -> void:
	if _out.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(label + ".png"))


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
	print(("ok    " if ok else "FALHA ") + what)

extends SceneTree
## Mobs de gelo nas Terras Nevadas: modelo próprio, clipes, lugar no mapa, golpes, espólio.
## Com janela e pasta, tira fotos (câmera de estúdio e câmera do jogo):
##   godot --path . --script res://tests/frost_mobs_smoke.gd -- <pasta absoluta> [mob ...]     # até 2 mobs por vez

const GameData = preload("res://scripts/game/game_data.gd")
const CreatureFx = preload("res://scripts/combat/creature_fx.gd")
var KINDS: Array = ["frost_slime", "frost_wolf", "frost_sabertooth", "frost_dragon", "frost_yeti", "frost_walrus", "frost_owl", "frost_elemental", "frost_bear", "frost_guard", "frost_chaplain", "frost_commander"]
## Só vivem na masmorra: não têm ponto na superfície.
const DUNGEON := ["frost_guard", "frost_chaplain", "frost_commander"]
const Caves = preload("res://scripts/world/cave_maps.gd")
var _failed := 0
var _out := ""


func _initialize() -> void:
	create_timer(150.0).timeout.connect(func() -> void: quit(2))
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else ""
	if args.size() > 1:
		KINDS = Array(args.slice(1))
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	root.get_node("NetworkManager").call("host_game", 57000 + randi() % 400, "Gelo", {"class": "arcanist"})   # sem escudo: a defesa automática por sorte falseava os golpes
	await create_timer(1.0).timeout
	director.set("phase_time", float(director.get("phase_length")) * 0.4)
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var player := current_scene.get_node("Players/1") as Node3D
	player.set("max_health", 1e5)
	player.set("health", 1e5)

	for i in GameData.WILD_ENCOUNTERS.size():
		var spot: Dictionary = GameData.WILD_ENCOUNTERS[i]
		if not spot["kind"] in KINDS:
			continue
		var at := WorldTerrain.snap(spot["pos"])
		_check(GameData.in_world(Vector2(at.x, at.z), 4.0) and not WorldTerrain.is_deep_water(at), "%s em chão firme, dentro do mapa %s" % [spot["kind"], at])
		var box := PhysicsShapeQueryParameters3D.new()
		var ball := SphereShape3D.new()
		ball.radius = float(GameData.ENEMIES[spot["kind"]]["radius"])
		box.shape = ball
		box.collision_mask = 1
		box.transform.origin = at + Vector3.UP * (ball.radius + 0.6)
		var hits := root.get_viewport().world_3d.direct_space_state.intersect_shape(box, 4)
		_check(hits.is_empty(), "%s nasce livre em %s %s" % [spot["kind"], at, hits.map(func(h: Dictionary) -> String: return str(h["collider"].name))])

	print("TEMPO %d ms" % Time.get_ticks_msec())
	var stage := WorldTerrain.snap(Vector3(8, 0, -732))
	player.global_position = stage + Vector3(0, 0.1, -14)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	current_scene.add_child(cam)
	for kind: String in KINDS:
		_check(GameData.WILD_ENCOUNTERS.any(func(e: Dictionary) -> bool: return e["kind"] == kind) or kind == Caves.CAVES["forte"]["boss"] or kind in Caves.MONSTERS.values(), "%s está no mapa" % kind)
		var enemy: Node3D = director.call("_spawn_creature", kind, stage)
		enemy.set_physics_process(false)
		enemy.rotation.y = PI * 0.82
		await create_timer(0.6).timeout
		_check(int(enemy.get("level")) >= 11, "%s nasce no nível %d" % [kind, int(enemy.get("level"))])
		var visual: Node3D = enemy.get("_sprite_visual")
		_check(str((visual.get("_model") as Node).scene_file_path).ends_with((str(GameData.ENEMIES[kind].get("model", GameData.base_kind(kind))) if kind in DUNGEON else kind) + ".glb"), "%s usa o próprio modelo" % kind)
		_check(CreatureFx.look(enemy, GameData.base_kind(kind)).has("ice"), "%s usa cores de gelo" % kind)
		var anim: AnimationPlayer = visual.get("_anim")
		if kind != "frost_slime":
			for clip: String in ["idle", "walk", "run", "windup", "attack"]:
				_check(anim != null and anim.has_animation(clip), "%s tem o clipe %s" % [kind, clip])
		var tall := float(visual.call("bar_height"))
		var look := enemy.global_position + Vector3.UP * tall * 0.45
		cam.global_position = look + Vector3(0.1, 0.5, 1.0).normalized() * (tall * 2.4 + 2.4)
		cam.look_at(look)
		cam.make_current()
		await create_timer(0.15).timeout
		await _shot("%s_1_parado" % kind)
		var forward := Vector3(-sin(enemy.rotation.y), 0, -cos(enemy.rotation.y))
		var back: float = {"frost_dragon": 11.0, "frost_yeti": 8.5, "frost_elemental": 6.5}.get(kind, 5.0)
		cam.global_position = look + forward * back * 0.35 + forward.cross(Vector3.UP) * back + Vector3.UP * back * 0.9
		cam.look_at(look + forward * (3.0 if kind == "frost_dragon" else 1.0))
		var before := int(load("res://scripts/combat/vfx_pool.gd").live_count())
		for attack: Dictionary in GameData.ENEMIES[kind]["attacks"]:
			var id := str(attack.get("anim", attack.get("cue", attack["shape"])))
			enemy.call("_rpc_telegraph", attack["shape"], enemy.global_position, enemy.rotation.y, attack, 0.5)
			enemy.set("state", "windup")
			await create_timer(0.44).timeout
			if attack.get("cue", "") == "aim":
				await _shot("%s_2_%s_prepara" % [kind, id])
			await create_timer(0.06).timeout
			enemy.set("state", "strike")
			if attack.has("fx"):
				enemy.call("_rpc_spell_fx", attack["fx"], enemy.global_position, forward, float(attack["length"]), 0.0, 0.0)
			else:
				enemy.call("_rpc_strike_fx", enemy.global_position + forward * 2.0, false, float(attack.get("radius", 0.0)), attack["shape"], forward, float(attack.get("range", attack.get("length", 0.0))), float(attack.get("angle", 0.0)), attack.get("lunge", false))
			await create_timer(0.45 if id in ["breath", "roar"] else 0.16).timeout
			await _shot("%s_2_%s" % [kind, id])
			if attack.has("echo"):
				var before_hp := float(player.get("health"))
				player.global_position = enemy.global_position + forward * 5.4
				enemy.set("_target_player", player)
				enemy.set("_attack_origin", enemy.global_position)
				enemy.set("_attack_yaw", enemy.rotation.y)
				enemy.call("_start_echo", attack["echo"], enemy.global_position + forward * 2.0, 10.0)
				var spec: Dictionary = attack["echo"]
				var whole := float(spec["delay"]) + float(spec.get("gap", 0.0)) * (int(spec["count"]) if spec["pattern"] in ["chase", "rain"] else int(spec.get("rows", 1)))
				await create_timer(whole * 0.75).timeout
				await _shot("%s_2_%s_eco" % [kind, id])
				await create_timer(whole * 0.25 + 0.5).timeout
				if spec["pattern"] in ["chase", "rain", "fan"]:
					_check(float(player.get("health")) < before_hp, "%s: a segunda etapa de %s acerta o herói parado" % [kind, id])
				player.global_position = stage + Vector3(0, 0.1, -14)
			await create_timer(0.8 if id == "breath" else 0.2).timeout
			enemy.set("state", "chase")
		print("partículas ", before, " -> ", load("res://scripts/combat/vfx_pool.gd").live_count())
		var loot: Node = director.get("loot")
		loot.call("reset")
		enemy.call("take_damage", 1e7)
		await create_timer(0.5).timeout
		_check(not is_instance_valid(enemy) or not enemy.call("is_alive"), "%s cai" % kind)
		_check(not (loot.get("bags") as Dictionary).is_empty(), "%s deixa espólio" % kind)
		await _shot("%s_3_queda" % kind)
		await create_timer(1.4).timeout

	# Encontro de verdade: chega perto do lago e o dragão tem de existir, com a câmera do jogo.
	if not _out.is_empty():
		var rig := current_scene.get_node("CameraRig")
		(rig.find_children("*", "Camera3D", true, false)[0] as Camera3D).make_current()
	for kind: String in KINDS.filter(func(k: String) -> bool: return not k in DUNGEON):
		var den := Vector3.ZERO
		for e: Dictionary in GameData.WILD_ENCOUNTERS:
			if e["kind"] == kind and not e["at_night"]:
				den = e["pos"]
				break
		player.set("_invulnerable", 999.0)   # morto ele não acorda o próximo bando
		player.global_position = WorldTerrain.snap(den + Vector3(2.5, 0, 6), 0.1)
		var found := false
		for i in 40:
			await create_timer(0.1).timeout
			found = get_nodes_in_group("enemies").any(func(n: Node) -> bool: return str(n.get("kind")) == kind)
			if found and i > 12:
				break
		print("TEMPO %d ms" % Time.get_ticks_msec())
		_check(found, "%s aparece quando o herói chega" % kind)
		await _shot("jogo_%s" % kind)
	print("FROST_MOBS %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)


func _shot(title: String) -> void:
	if _out.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(title + ".png"))


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
	print("%s %s" % ["ok  " if ok else "FALHA", what])

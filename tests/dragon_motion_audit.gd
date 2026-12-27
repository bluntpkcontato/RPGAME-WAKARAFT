extends SceneTree
## Mede o movimento do dragão: arrancada, escorregão de lado, giro, voo e pouso; e se a pata acompanha o chão.
##   godot --headless --path . --script res://tests/dragon_motion_audit.gd [-- --exigir]

const GameData = preload("res://scripts/game/game_data.gd")
var strict := false
var fails := 0


func _initialize() -> void:
	strict = OS.get_cmdline_user_args().has("--exigir")
	call_deferred("_run")


func limit(value: float, top: float, label: String, low := 0.0) -> void:
	var ok := value <= top and value >= low
	print("%s %s: %.2f (de %.2f a %.2f)" % ["  ok  " if ok else ("FAIL  " if strict else "  --  "), label, value, low, top])
	fails += int(not ok and strict)


## Quanto cada pata de apoio desliza no mundo, vendo o esqueleto já corrigido (depois dos modificadores).
var _seen_feet := {}
var _slide := 0.0
var _slide_time := 0.0
var _float := 0.0
func watch_feet(mob: Variant) -> void:
	var visual: Variant = mob._sprite_visual
	var bones: Skeleton3D = visual._skeleton
	var clock := [Time.get_ticks_usec()]
	bones.skeleton_updated.connect(func() -> void:
		var now := Time.get_ticks_usec()
		var dt: float = (now - clock[0]) / 1e6
		clock[0] = now
		if visual._feet == null or mob.state != "chase":
			_seen_feet.clear()
			return
		var down: Dictionary = visual._feet.planted()
		for bone: int in down:
			var at: Vector3 = bones.global_transform * bones.get_bone_global_pose(bone).origin
			if _seen_feet.has(bone):
				_slide += Vector2(at.x - _seen_feet[bone].x, at.z - _seen_feet[bone].z).length()
				_slide_time += dt
			if absf(at.y - (down[bone] as Vector3).y - bones.get_bone_global_rest(bone).origin.y * 1.2) > maxf(0.3, _float):
				print("pata %s fora: pata %s cravada %s, corpo %s, sink %.2f, clipe %s" % [bones.get_bone_name(bone), at, down[bone], mob.global_position, visual._feet.sink, visual._anim.assigned_animation])
			_float = maxf(_float, absf(at.y - (down[bone] as Vector3).y - bones.get_bone_global_rest(bone).origin.y * 1.2))
			_seen_feet[bone] = at
		for bone: int in _seen_feet.keys():
			if not down.has(bone):
				_seen_feet.erase(bone))


func _run() -> void:
	create_timer(140).timeout.connect(func() -> void: print("TEMPO ESGOTADO"); quit(2))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	await process_frame
	root.get_node("NetworkManager").host_game(47795, "Haldor", {"class": "guardian"})
	await create_timer(1.0).timeout
	var p: Variant = current_scene.get_node("Players/1")
	var lair := WorldTerrain.snap(Vector3(-14, 0, 234))
	p.global_position = lair + Vector3(0, 0.2, -13)
	var mob: Variant = null
	while mob == null:
		await create_timer(0.1).timeout
		p.health = p.max_health
		for e: Variant in get_nodes_in_group("enemies"):
			if e.kind == "red_dragon":
				mob = e
	mob._fly_rest = 999.0
	mob._attack_cd = 999.0
	await create_timer(1.0).timeout
	mob.global_position = lair
	mob.rotation.y = 0.0
	mob.set("_gait", 0.0)
	mob.set("_spin", 0.0)
	watch_feet(mob)
	var stops := [Vector3(0, 0, -13), Vector3(12, 0, -3), Vector3(-11, 0, 4), Vector3(3, 0, 12), Vector3(2, 0, -11)]
	var tick := 1.0 / Engine.physics_ticks_per_second
	var top_accel := 0.0
	var top_bump := 0.0
	var slip := 0.0
	var samples := 0
	var top_spin := 0.0
	var top_spin_accel := 0.0
	var last: Vector3 = mob.global_position
	var last_v := Vector3.ZERO
	var last_yaw: float = mob.rotation.y
	var last_spin := 0.0
	var reach_time := 0.0
	for stop: Vector3 in stops:
		p.global_position = WorldTerrain.snap(lair + stop) + Vector3.UP * 0.1
		var t := 0.0
		while t < 4.0:
			await physics_frame
			t += tick
			p.health = p.max_health
			mob._attack_cd = 999.0
			p.global_position = Vector3(lair.x + stop.x, p.global_position.y, lair.z + stop.z)
			var v: Vector3 = (mob.global_position - last) / tick
			v.y = 0.0
			last = mob.global_position
			var spin := angle_difference(last_yaw, mob.rotation.y) / tick
			last_yaw = mob.rotation.y
			if (v - last_v).length() / tick > maxf(top_accel, 40.0):
				pass
				print("tranco em t=%.2f parada %s: %s -> %s, corpo a %.1f m do herói, colisões %s" % [t, stop, last_v, v, mob.global_position.distance_to(p.global_position), range(mob.get_slide_collision_count()).map(func(i: int) -> String: return "%s n%s" % [mob.get_slide_collision(i).get_collider(), mob.get_slide_collision(i).get_normal()])])
			var bumped := false
			for i in mob.get_slide_collision_count():
				bumped = bumped or str(mob.get_slide_collision(i).get_collider().name) == "WildsColliders"
			if bumped:      # subindo num toco: perde velocidade, mas não para
				top_bump = maxf(top_bump, (v - last_v).length() / tick)
			else:
				top_accel = maxf(top_accel, (v - last_v).length() / tick)
			top_spin = maxf(top_spin, absf(spin))
			top_spin_accel = maxf(top_spin_accel, absf(spin - last_spin) / tick)
			last_spin = spin
			last_v = v
			if v.length() > 0.5:
				var fwd: Vector3 = -mob.global_basis.z
				slip += absf(v.dot(fwd.cross(Vector3.UP).normalized()))
				samples += 1
			if Vector2(mob.global_position.x - p.global_position.x, mob.global_position.z - p.global_position.z).length() > 7.0:
				reach_time += tick
	limit(_slide_time, 60.0, "tempo de pata no chão medido (s)", 5.0)
	limit(_slide / maxf(_slide_time, 0.01), 0.35, "pata de apoio desliza (m/s)")
	limit(_float, 0.55, "pata de apoio fora do chão, pior caso (m)")
	limit(top_accel, 40.0, "maior tranco no chão (m/s²)")
	limit(top_bump, 200.0, "tranco ao pisar num toco (m/s²)")
	limit(slip / maxi(samples, 1), 0.45, "escorregão de lado médio (m/s)")
	limit(top_spin, 3.4, "giro mais rápido (rad/s)", 1.6)
	limit(top_spin_accel, 40.0, "tranco do giro (rad/s²)")
	limit(reach_time, 13.0, "tempo para voltar ao alcance do herói nas 5 trocas (s)")

	# Ataque com o herói nas costas: quanto o corpo salta de direção ao começar.
	mob.global_position = lair
	mob.rotation.y = 0.0
	mob.state = "chase"
	p.global_position = lair + Vector3(0.5, 0.2, 6.5)
	await create_timer(0.1).timeout
	mob.rotation.y = 0.0
	mob._attack_cd = 0.0
	var jump := 0.0
	var waited := 0.0
	while mob.state == "chase" and waited < 4.0:
		var yaw: float = mob.rotation.y
		await physics_frame
		waited += tick
		jump = absf(angle_difference(yaw, mob.rotation.y))
	limit(rad_to_deg(jump), 65.0, "salto de direção ao atacar (graus)")
	limit(waited, 1.6, "espera até atacar quem está nas costas (s)")

	# Voo: sem trancos de velocidade entre decolar, voar e pousar.
	mob.state = "chase"
	mob.health = mob.max_health
	mob._provoked_time = 0.0
	mob._target_player = null
	mob.global_position = lair
	p.global_position = WorldTerrain.snap(lair + Vector3(4, 0, -48)) + Vector3.UP * 0.2
	await create_timer(1.2).timeout
	mob._fly_rest = 0.0
	mob.velocity = Vector3.ZERO
	var seen := {}
	var jolt := {}
	last = mob.global_position
	last_v = Vector3.ZERO
	var t := 0.0
	var was := ""
	while t < 45.0:
		await physics_frame
		t += tick
		p.health = p.max_health
		var v: Vector3 = (mob.global_position - last) / tick
		last = mob.global_position
		if mob.state == "fly" and mob._fly_circle < 7.0 and not mob._fly_home:
			mob._fly_circle = 0.0
		if t > 0.1:
			jolt[mob.state] = maxf(float(jolt.get(mob.state, 0.0)), (v - last_v).length() / tick)
		last_v = v
		seen[mob.state] = true
		if was == "land" and mob.state == "chase":
			break
		was = mob.state
	print("voo em %.0f s, trancos por estado: %s" % [t, jolt])
	limit(float(seen.has("takeoff") and seen.has("fly") and seen.has("land")), 1.0, "decolou, voou e pousou", 1.0)
	for part: String in ["takeoff", "fly", "land"]:
		limit(float(jolt.get(part, 0.0)), 60.0, "maior tranco em %s (m/s²)" % part)
	limit(Vector2(mob.global_position.x - lair.x, mob.global_position.z - lair.z).length(), 4.0, "distância do ninho ao pousar (m)")
	print("DRAGON_MOTION ", "PASS" if fails == 0 else "FAIL %d" % fails)
	quit(0 if fails == 0 else 1)

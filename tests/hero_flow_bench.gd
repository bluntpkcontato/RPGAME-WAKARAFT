extends SceneTree
## Bancada do movimento do herói (~20 s): ele anda de verdade pelo chão, com roteiro, e a folha
## mostra cada instante de lado e pela câmera do jogo. Mede o quanto o pé de apoio escorrega.
##   godot --path . --script res://tests/hero_flow_bench.gd -- <pasta> [classe,classe] [roteiro,roteiro]
## Roteiros: arranque, curva, lado, recuo, corrida, anda
const Visual = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")
const W := 200
const H := 250
const COLS := 12
const STEP := 1.0 / 60.0
## [segundos, direção do passo em graus (0 = para onde olha no começo), velocidade, mira em graus ou null, ataca]
const PLAYS := {
	"arranque": [[0.25, 0.0, 0.0, null, false], [0.75, 0.0, 5.0, null, false], [0.5, 0.0, 0.0, null, false]],
	"curva": [[0.5, 0.0, 5.0, null, false], [0.5, 90.0, 5.0, null, false], [0.6, 270.0, 5.0, null, false]],
	"lado": [[1.6, 90.0, 4.2, 0.0, true]],
	"recuo": [[1.6, 180.0, 3.6, 0.0, true]],
	"corrida": [[0.72, 0.0, 5.0, null, false]],
	"anda": [[1.2, 0.0, 1.35, null, false]],
}
var vp: SubViewport
var cam: Camera3D

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(args[0])
	var classes: PackedStringArray = args[1].split(",") if args.size() > 1 else PackedStringArray(["guardian", "arcanist", "ranger", "druid"])
	var plays: Array = Array(args[2].split(",")) if args.size() > 2 else PLAYS.keys()
	vp = SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("a3a3a0")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.45, 0.45, 0.45)
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	vp.add_child(sun)
	for x in range(-12, 13):       # listras no chão: dá para ver o pé parado enquanto o corpo passa
		for z in range(-12, 13):
			var tile := MeshInstance3D.new()
			tile.mesh = PlaneMesh.new()
			tile.mesh.size = Vector2(0.5, 0.5)
			tile.position = Vector3(x * 0.5, 0, z * 0.5)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color("8f8f88") if (x + z) % 2 == 0 else Color("b4b4ab")
			tile.material_override = mat
			vp.add_child(tile)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.4
	vp.add_child(cam)
	for c in classes:
		for play: String in plays:
			await _run(args[0], c, play)
	print("BANCADA OK")
	quit()

func _run(out: String, class_id: String, play: String) -> void:
	var hero := Visual.new()
	vp.add_child(hero)
	hero.apply_profile({"class": class_id, "appearance": Appearance.defaults()})
	var first: Array = PLAYS[play][0]
	var warm := 0 if play == "arranque" else 45
	for i in 20:
		await process_frame
	hero.set_process(false)
	hero._head_lift.lift_degrees = hero.HeadLift.HERO_LIFT_DEGREES
	var sk: Skeleton3D = hero._legs.get_skeleton()
	sk.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	for player: AnimationPlayer in [hero.anim, hero._upper]:
		if player != null:
			player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var total := 0
	for s: Array in PLAYS[play]:
		total += int(round(float(s[0]) / STEP))
	var every := maxi(int(ceil(float(total) / COLS)), 1)
	var sheet := Image.create(W * COLS, H * 2, false, Image.FORMAT_RGB8)
	var walk := Vector3.ZERO
	var yaw := 0.0
	var attack := 0.0
	var blow := 0
	var frame := 0
	var col := 0
	var was := [Vector3.ZERO, Vector3.ZERO]
	var slide := 0.0
	var held := 0
	var head := []
	var feet := [Transform3D.IDENTITY, Transform3D.IDENTITY]
	var face := [0.0]
	var read := func() -> void:
		for i in 2:
			feet[i] = sk.get_bone_global_pose(sk.find_bone("toes.l" if i == 0 else "toes.r"))
		face[0] = sk.get_bone_global_pose(sk.find_bone("head")).origin.x
	sk.skeleton_updated.connect(read)
	var script: Array = [[warm * STEP, first[1], first[2], first[3], first[4]]] if warm > 0 else []
	script.append_array(PLAYS[play])
	for s: Array in script:
		var way := Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(float(s[1]))) * float(s[2])
		for n in int(round(float(s[0]) / STEP)):
			walk = walk.move_toward(way, (64.0 if way == Vector3.ZERO else 50.0) * STEP)
			var look: float = -deg_to_rad(float(s[3])) if s[3] != null else (atan2(-walk.x, -walk.z) if walk.length() > 0.5 else yaw)
			yaw = lerp_angle(yaw, look, 1.0 - exp(-18.0 * STEP))
			hero.rotation.y = yaw
			hero.position += walk * STEP
			hero.ground_speed = walk.length()
			var fwd := Vector3.FORWARD.rotated(Vector3.UP, yaw)
			hero.move_forward = walk.normalized().dot(fwd) if walk.length() > 0.3 else 1.0
			hero.move_side = walk.normalized().dot(fwd.cross(Vector3.UP)) if walk.length() > 0.3 else 0.0
			attack -= STEP
			if s[4] and attack <= 0.0:
				hero.action({"guardian": "attack", "ranger": "shoot"}.get(class_id, "cast"), blow % 3, 0.32)
				attack = 0.45
				blow += 1
			hero._update_visual(STEP)
			hero.anim.advance(STEP)
			if hero._split:
				hero._upper.advance(STEP)
			sk.advance(STEP)
			await process_frame
			if frame >= warm and frame > 2:
				head.append(face[0])
				for i in 2:
					var at: Vector3 = sk.global_transform * (feet[i] as Transform3D).origin
					if at.y < 0.055 and was[i].y < 0.055 and hero.ground_speed > 0.5:
						slide += Vector2(at.x - was[i].x, at.z - was[i].z).length()
						held += 1
					was[i] = at
			else:
				for i in 2:
					if feet[i] is Transform3D:
						was[i] = sk.global_transform * (feet[i] as Transform3D).origin
			if frame >= warm and (frame - warm) % every == 0 and col < COLS:
				for v in 2:
					var at := hero.position + Vector3(0, 0.95, 0)
					var dir := Vector3(1, 0.12, 0) if v == 0 else Vector3(1, 1.41, 1)
					cam.position = at + dir.normalized() * 6.0
					cam.look_at(at)
					for k in 3:
						await process_frame
					var img := vp.get_texture().get_image()
					img.convert(Image.FORMAT_RGB8)
					sheet.blit_rect(img, Rect2i(0, 0, W, H), Vector2i(W * col, H * v))
				col += 1
			frame += 1
	var low := 9.0
	var high := -9.0
	for x: float in head:
		low = minf(low, x)
		high = maxf(high, x)
	print("%s %s: pé de apoio escorrega %.2f m/s | cabeça de lado %.1f cm" % [class_id, play, slide / maxf(held, 1) / STEP, (high - low) * 100.0])
	sheet.save_png(out.path_join("%s_%s.png" % [class_id, play]))
	hero.free()

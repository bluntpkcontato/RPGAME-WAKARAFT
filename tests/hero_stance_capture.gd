extends SceneTree
## Postura e corrida do herói, com todas as correções ligadas: uma folha por caso.
## Colunas = instantes do ciclo; linhas = frente, lado, costas em 3/4, câmera do jogo.
##   godot --path . --script res://tests/hero_stance_capture.gd -- <pasta> <json: [{"name","class","speed","app":{},"style":"","air":0.0}]>
const Visual = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")
const VIEWS := [Vector3(0, 0.05, 1), Vector3(1, 0.05, 0), Vector3(0.7, 0.15, -0.8), Vector3(0.5, 0.9, 0.7)]
const W := 300
const H := 380
const COLS := 6

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(args[0])
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	var vp := SubViewport.new()
	vp.size = Vector2i(W * VIEWS.size(), H)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("a3a3a0")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.4, 0.4, 0.4)
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.1
	sun.rotation_degrees = Vector3(-50, 35, 0)
	vp.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(40, 40)
	vp.add_child(floor_mesh)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.3
	vp.add_child(cam)
	vp.size = Vector2i(W, H)
	for c: Dictionary in cases:
		var app := Appearance.defaults()
		app.merge(c.get("app", {}), true)
		var hero := Visual.new()
		vp.add_child(hero)
		hero.apply_profile({"class": c["class"], "appearance": app})
		if c.get("style", "") != "":
			hero.set_style(c["style"])
		if c.has("weapon"):
			hero.set_weapon_skin(c["weapon"])
		if c.has("shield"):        # uma espada aqui liga as armas duplas
			hero.set_shield_skin(c["shield"])
		hero.ground_speed = float(c["speed"])
		var air: float = c.get("air", 0.0)     # segundos no ar: a folha mostra o pulo do começo ao fim
		for _i in 40:
			await process_frame
		hero.set_process(false)
		hero._head_lift.lift_degrees = hero.HeadLift.HERO_LIFT_DEGREES
		var sk: Skeleton3D = hero._skeleton if hero._skeleton != null else hero._legs.get_skeleton()
		sk.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
		hero.anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		var sheet := Image.create(W * COLS, H * VIEWS.size(), false, Image.FORMAT_RGB8)
		for i in 60:
			_tick(hero, sk, 1.0 / 60.0)
		var note := [""]
		var read := func() -> void: note[0] = _measure(sk)
		hero._stance.modification_processed.connect(read)
		if air > 0.0:
			hero.airborne = true
		if c.has("blow"):          # golpe básico (0, 1, 2) do começo ao fim
			hero.action("attack", int(c["blow"]), 0.45)
		for k in COLS:
			var length: float = air if air > 0.0 else 0.45 if c.has("blow") else hero.anim.current_animation_length / maxf(hero.anim.speed_scale, 0.01)
			var step := length / COLS / 6.0
			for i in 6:
				if air > 0.0:      # mesma subida e queda do jogo
					var t := (k * 6 + i + 1) * step
					var top := 6.95 / 17.0
					hero.position.y = 6.95 * t - 8.5 * t * t if t < top else maxf(1.42 - 12.5 * (t - top) * (t - top), 0.0)
				_tick(hero, sk, step)
			for v in VIEWS.size():
				var at := Vector3(0, 0.95, 0) + (Vector3(0, 0.05, 0) if v < 3 else Vector3.ZERO)
				at.y += hero.position.y
				cam.position = at + (VIEWS[v] as Vector3).normalized() * 6.0
				cam.look_at(at)
				for _i in 5:
					await process_frame
				var img := vp.get_texture().get_image()
				img.convert(Image.FORMAT_RGB8)
				sheet.blit_rect(img, Rect2i(0, 0, W, H), Vector2i(W * k, H * v))
			print(c["name"], " ", hero.anim.current_animation, " ", k, " ", note[0])
		sheet.save_png(args[0].path_join(c["name"] + ".png"))
		hero.free()
	print("OK")
	quit(0)

func _tick(hero: Node3D, sk: Skeleton3D, step: float) -> void:
	hero._update_visual(step)
	hero.anim.advance(step)
	sk.advance(step)

## Altura e avanço de cada junta do ombro em relação ao pescoço, tronco, quadril e cotovelo.
func _measure(sk: Skeleton3D) -> String:
	var p := func(b: String) -> Vector3: return sk.get_bone_global_pose(sk.find_bone(b)).origin
	var hips: Vector3 = p.call("hips")
	var neck: Vector3 = p.call("neck")
	var trunk := neck - hips
	var out := "tronco %.0f°" % rad_to_deg(atan2(trunk.z, trunk.y))
	for s: String in ["l", "r"]:
		var sh: Vector3 = p.call("upperarm." + s)
		var el: Vector3 = p.call("lowerarm." + s)
		var ha: Vector3 = p.call("hand." + s)
		var d := sh - neck
		var a := el - sh
		out += " | %s ombro y%+.3f z%+.3f x%.3f braço frente %.0f° lado %.0f° cotovelo %.0f°" % [s, d.y, d.z, absf(d.x),
			rad_to_deg(atan2(a.z, -a.y)), rad_to_deg(atan2(a.x * signf(d.x), -a.y)), rad_to_deg((el - sh).angle_to(ha - el))]
	return out

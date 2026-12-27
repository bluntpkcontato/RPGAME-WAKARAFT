extends SceneTree
## Godot --script res://tests/necro_lineup.gd -- <pasta de saída>
const Rig = preload("res://scripts/game/minion_rig.gd")

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	var reel := OS.get_cmdline_user_args().has("reel")
	root.size = Vector2i(1440, 768) if reel else Vector2i(1800, 960)
	root.content_scale_size = root.size
	root.msaa_3d = Viewport.MSAA_4X
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#13212c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#c4d6fb")
	env.ambient_light_energy = 0.55
	env.ssao_enabled = true
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.06
	var camera := Camera3D.new()
	camera.environment = env
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.05
	root.add_child(camera)
	for i in 2:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-48, -34, 0) if i == 0 else Vector3(-28,148,0)
		light.light_energy = 1.04 if i == 0 else 1.28
		light.light_color = Color("#ffebc8") if i == 0 else Color("#67ded9")
		light.shadow_enabled = i == 0
		light.directional_shadow_max_distance = 15
		root.add_child(light)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.scale = Vector3.ONE * 80
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#131625")
	floor_mesh.material_override = mat
	root.add_child(floor_mesh)
	if OS.get_cmdline_user_args().has("motion"):
		await _motion(folder, camera, floor_mesh)
		return
	if OS.get_cmdline_user_args().has("powers"):
		await _powers(folder, camera, floor_mesh, reel)
		return
	var cast: Array[Node3D] = []
	for i in 3:
		var rig := Rig.new()
		rig.setup(["warrior","mage","abomination"][i], i)
		root.add_child(rig)
		rig.position.x = [-1.75,-0.12,1.62][i]
		if not reel:
			rig.advance(0.6, 0.0, false)
		cast.append(rig)
	if reel:
		camera.size = 3.26
		for frame in 240:
			var t := frame / 30.0
			var focus := Vector3(0,1.14,0)
			var turn := smoothstep(1.6, 5.85, t)
			camera.look_at_from_position(focus + Vector3(0,1.45+2.2*sin(turn*PI),8),focus)
			for i in 3:
				var rig := cast[i]
				rig.rotation.y = PI + (i-1)*0.28 + TAU*turn
				var attack := t - 6.0 - i*0.44
				var speed := 3.6 * sin(PI*turn)
				rig.advance(1.0/30.0, speed, attack >= 0.0 and attack < 0.28)
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_jpg(folder.path_join("frame%03d.jpg" % frame), 0.97) != OK:
				quit(1)
				return
		quit(0)
		return
	for photo: String in ["frente","costas","combate","cima"]:
		var focus := Vector3(0,1.12,0)
		var high := photo == "cima"
		camera.look_at_from_position(focus + Vector3(0,7 if high else 1.4,8),focus)
		for i in 3:
			var rig := cast[i]
			rig.rotation.y = (0.42 if photo == "costas" else PI) + (i-1)*0.28
			if photo == "combate":
				rig.advance(0.21, 1.2, true)
			elif high:
				rig.advance(1, 3.0, false)
		for frame in 6:
			await RenderingServer.frame_post_draw
		var error := root.get_texture().get_image().save_png(folder.path_join("necro-"+photo+".png"))
		if error:
			quit(1)
			return
	quit(0)


## --fixed-fps 30 --script res://tests/necro_lineup.gd -- <pasta> powers [reel]
## Exercita os mesmos eventos de VFX dos clientes em um palco plano, sem abrir uma sala.
func _powers(folder: String, camera: Camera3D, floor_mesh: MeshInstance3D, reel: bool) -> void:
	const Hero = preload("res://scripts/player/created_hero_visual.gd")
	const Minions = preload("res://scripts/game/minions.gd")
	const Talents = preload("res://scripts/game/talents.gd")
	const Necro = preload("res://scripts/combat/necro_fx.gd")
	const Fx = preload("res://scripts/combat/fx.gd")
	var center := Vector3(500,0,0)
	floor_mesh.position = center
	var hero := Hero.new()
	hero.apply_profile({"class": "necromancer", "appearance": {"top":"arcano","bottom":"arcano","feet":"arcano","helm":"arcano"}})
	hero.set_style("shadow")
	root.add_child(hero)
	hero.set_class_gear_enabled(true)
	hero.position = center
	hero.rotation.y = PI
	var team := Minions.new()
	root.add_child(team)
	team.set_physics_process(false)
	var state: Array = []
	var focus := center + Vector3.UP * 0.85
	camera.size = 6.7
	camera.look_at_from_position(focus + Vector3(-2.7,6.2,9.0), focus)
	for i in 8:
		await RenderingServer.frame_post_draw
	for frame in 240:
		var turn := smoothstep(30, 168, frame)
		camera.size = 6.7 + smoothstep(114, 143, frame)*1.52
		var left := smoothstep(129,139,frame) - smoothstep(155,165,frame)
		var right := smoothstep(166,176,frame) - smoothstep(192,202,frame)
		hero.rotation.y = PI + PI*0.5*(right - left)
		camera.look_at_from_position(focus + Vector3(-2.7+turn*4.0,6.2+turn*1.8,9.0), focus)
		match frame:
			7:
				hero.action("power", 4, 0.95)
				Necro.play(team, "cast_forgotten_army", {"at": center})
			22:
				for i in Talents.ARMY_FORMS.size():
					var spot := Talents.army_spot(center, i)
					var form: String = Talents.ARMY_FORMS[i]
					team._rpc_summoned(spot, form)
					state.append([i+1, form, spot, PI + sin(i*2.0)*0.45, false])
				Necro.play(team, "necro_army", {"at": center})
			102:
				hero.action("special", 1, 0.5)
				Necro.play(team, "necro_pact", {"at": center})
				for soldier: Array in state:
					team._rpc_renewed(soldier[2], center, soldier[1])
			139, 176:
				var mage := frame == 176
				var spot := center + Vector3(5.38 if mage else -5.38, 0, 0)
				hero.action("power", 2 if mage else 0, 0.65)
				Necro.play(team, "cast_necro_mage" if mage else "cast_necro_warrior", {"at":center,"spot":spot,"minion_bonus":3})
			149, 186:
				var mage := frame == 186
				var spot := center + Vector3(5.38 if mage else -5.38, 0, 0)
				var form := "mage" if mage else "warrior"
				for j in Talents.minion_count(3):
					var soldier_pos := Talents.minion_spot(center, spot, j, 4, 6.0)
					team._rpc_summoned(soldier_pos, form)
					state.append([state.size()+1, form, soldier_pos, PI+(-0.6 if mage else 0.6), false])
		for i in state.size():
			var soldier: Array = state[i]
			var tick := frame - 57 - i*5
			soldier[4] = tick >= 0 and tick < 8
			if tick == 0:
				var at: Vector3 = soldier[2]
				var yaw: float = soldier[3]
				var dir := Vector3.FORWARD.rotated(Vector3.UP, yaw)
				if soldier[1] == "mage":
					Fx.projectile(team, "necro_bolt", at + Rig.STAFF_TIP.rotated(Vector3.UP,yaw), (dir - Vector3.UP*0.3).normalized(), 18.0, 3.2)
				else:
					team._rpc_strike(at, yaw, soldier[1], at + dir*1.7)
		team._rpc_state(state)
		team._animate(1.0/30.0)
		await RenderingServer.frame_post_draw
		if reel:
			if root.get_texture().get_image().save_jpg(folder.path_join("vfx%03d.jpg" % frame), 0.97) != OK:
				quit(1)
				return
		elif frame in [17, 34, 42, 66, 79, 109, 159, 196, 218]:
			if root.get_texture().get_image().save_png(folder.path_join("vfx%03d.png" % frame)) != OK:
				quit(1)
				return
	team.clear()
	await process_frame
	if team.get_child_count() != 0:
		push_error("Efeitos ou lacaios restantes após a prévia")
		quit(1)
		return
	quit(0)

## --fixed-fps 30 --script res://tests/necro_lineup.gd -- <pasta> reel motion
## A mesma interpolação de pacotes a 10 Hz que os jogadores veem.
func _motion(folder: String, camera: Camera3D, floor_mesh: MeshInstance3D) -> void:
	const Minions = preload("res://scripts/game/minions.gd")
	const Fx = preload("res://scripts/combat/fx.gd")
	var team := Minions.new()
	root.add_child(team)
	team.set_physics_process(false)
	var center := Vector3(500,0,0)
	floor_mesh.position = center
	var grid := ShaderMaterial.new()
	grid.shader = Shader.new()
	grid.shader.code = """
shader_type spatial;
varying vec2 p;
void vertex(){p = (MODEL_MATRIX * vec4(VERTEX,1.)).xz;}
void fragment(){
	vec2 d = abs(fract(p*0.5)-0.5) / max(fwidth(p)*0.5, vec2(0.0001));
	float edge = 1.0 - smoothstep(0.25,1.25,min(d.x,d.y));
	float dot_light = 1.0 - smoothstep(0.01,0.028,length(fract(p*0.5)-0.5));
	ALBEDO = vec3(0.013,0.019,0.034) + vec3(0.019,0.032,0.04)*edge + vec3(0.08,0.15,0.18)*dot_light;
}"""
	floor_mesh.material_override = grid
	camera.size = 3.65
	for frame in 300:
		var t := frame / 30.0
		var speed := (1.52 * smoothstep(0.55,1.35,t) + 4.5 * smoothstep(3.1,4.15,t)) * (1.0 - smoothstep(5.9,6.85,t))
		var yaw := PI + smoothstep(0.5,2.3,t)*1.06 - smoothstep(5.0,6.87,t)*1.06
		var dir := Vector3.FORWARD.rotated(Vector3.UP,yaw)
		center += dir * speed / 30.0
		var focus := center + Vector3(0,1.2,0) - dir * speed / 30.0
		camera.look_at_from_position(focus + Vector3(0,1.6 + 2.6*smoothstep(4.5,6.3,t) - 2.5*smoothstep(6.4,7.3,t),8), focus)
		if frame % 3 == 0:
			var state := []
			for i in 3:
				var form: String = ["warrior","mage","abomination"][i]
				var at := center + Vector3((i-1)*2.1,0,0)
				var tick := frame - 216 - i*21
				state.append([i+1, form, at, yaw, tick >= 0 and tick < 9])
				if tick == 0:
					if form == "mage":
						Fx.projectile(team,"necro_bolt",at + Rig.STAFF_TIP.rotated(Vector3.UP,yaw),(dir - Vector3.UP*0.3).normalized(),18.0,3.2)
					else:
						team._rpc_strike(at,yaw,form,at + dir*1.4)
			team._rpc_state(state)
		team._animate(1.0/30.0)
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_jpg(folder.path_join("frame%03d.jpg" % frame), 0.96) != OK:
			quit(1)
			return
	team.clear()
	quit(0)


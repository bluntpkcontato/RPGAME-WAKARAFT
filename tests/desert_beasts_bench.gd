extends SceneTree
## Bancada rápida: só os bichos de Azhar, perto e na câmera do jogo. -- <pasta>
const Beasts = preload("res://scripts/enemies/desert_beasts.gd")
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	root.size = Vector2i(1280,900)
	root.position = Vector2i(-4000,60)
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("e9c58c")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("b9a6b8")
	env.environment.ambient_light_energy = .8
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-.95,-.6,0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	world.add_child(sun)
	var floor_ := MeshInstance3D.new()
	floor_.mesh = PlaneMesh.new()
	(floor_.mesh as PlaneMesh).size = Vector2(60,60)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("e2b878")
	floor_.material_override = m
	world.add_child(floor_)
	var cam := Camera3D.new()
	cam.fov = 28.
	world.add_child(cam)
	for kind: String in (OS.get_cmdline_user_args().slice(1) if OS.get_cmdline_user_args().size()>1 else Array(Beasts.KINDS)):
		var holder := Node3D.new()
		world.add_child(holder)
		var rig := Beasts.build(kind,holder)
		var big := kind=="dune_devourer"
		var zoom := 2.5 if big else (1.45 if kind=="mirage_djinn" else 1.18 if kind in ["azhar_warden","sun_mummy","bone_vulture","mirage_djinn"] else 1.05)
		var mid := Vector3.UP*(3.0 if big else (1.9 if kind in ["bone_vulture","mirage_djinn"] else 1.35 if zoom>1.1 else .7))
		var tris := 0
		for n: Node in holder.find_children("*","MeshInstance3D",true,false):
			if not n.has_meta("ink_hull"):
				tris += (n as MeshInstance3D).mesh.get_faces().size()/3
		print("MALHA ",kind," ",tris," triângulos")
		for spec: Array in [["frente",Vector3(1.6,1.5,-5.4)],["costas",Vector3(-3.4,3.4,4.6)],["golpe",Vector3(2.6,2.2,-5.)]]:
			holder.rotation.y = 0.
			for i in 70:
				rig.shape = "cone"
				rig.prepare = 1.
				rig.elapsed = i/75.
				Beasts.animate(rig,"windup" if spec[0]=="golpe" else "idle",1./60.,0.,0.)
			cam.look_at_from_position(mid+spec[1]*zoom,mid)
			for i in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("%s_%s.png"%[kind,spec[0]]))
		holder.queue_free()
	quit()

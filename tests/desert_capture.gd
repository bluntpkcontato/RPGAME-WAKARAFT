extends SceneTree
## --script res://tests/desert_capture.gd -- <output directory> [bake]
const Desert = preload("res://scripts/world/desert_lands.gd")
const Map = preload("res://scripts/world/desert_map.gd")
var camera: Camera3D
var output: String

func _initialize() -> void:
	run.call_deferred()

func photo(title: String, focus: Vector3, span: float, angle := Vector3(10,17,16)) -> void:
	camera.size = span
	camera.look_at_from_position(focus+angle*3,focus,Vector3.UP if angle.x>0 else Vector3.FORWARD)
	for i in 3:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(output.path_join(title+".png"))

func run() -> void:
	var args := OS.get_cmdline_user_args()
	output = args[0]
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("efc080")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("f8ecff")
	env.ambient_light_energy = .63
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff1d9")
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 400
	sun.rotation_degrees = Vector3(-53,-42,0)
	world.add_child(sun)
	camera = Camera3D.new()
	camera.environment = env
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	world.add_child(camera)
	camera.current = true
	WorldTerrain.ensure_grid()
	var start := Time.get_ticks_msec()
	var desert := Desert.new()
	desert.bake = args.has("bake")
	world.add_child(desert)
	print("DESERT BUILD MS ",Time.get_ticks_msec()-start)
	# A foto do mapa M e do minimapa é de tests/bake_satellite_map.gd.
	root.size = Vector2i(1280,800)
	root.msaa_3d = Viewport.MSAA_2X
	await physics_frame
	await physics_frame
	var space := world.get_world_3d().direct_space_state
	var data := preload("res://scripts/game/game_data.gd")
	var blocked := 0
	var checked := 0
	for spawn: Dictionary in data.WILD_ENCOUNTERS:
		var pos: Vector3 = spawn.pos
		if not Map.holds(pos.x):
			continue
		pos.y = Map.height_at(pos.x,pos.z)
		checked += 1
		for k in 9:
			var pt := pos if k==0 else pos+Vector3.RIGHT.rotated(Vector3.UP,TAU*k/8.)*float(data.ENEMIES[spawn.kind].radius)
			pt.y = Map.height_at(pt.x,pt.z)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pt+Vector3.UP*20.,pt-Vector3.UP*1.))
			if hit.is_empty() or absf(hit.position.y-pt.y)>.12:
				print("BLOCKED ",spawn.kind," ",pt," ",hit.get("position"))
				blocked += 1
				break
	print("AZHAR SPAWN TEST ",checked-blocked,"/",checked)
	if DisplayServer.get_name()=="headless":
		quit(int(blocked>0 or checked==0))
		return
	if args.has("show"):
		await _show(world)
		quit()
		return
	await photo("sepulcros",Map.world(Vector2(-9,-28),2),13.6,Vector3(5,9,16))
	await photo("mercado",Map.world(Vector2(-56,14),1),46)
	await photo("oasis",Map.world(Vector2(-28,13)),42)
	await photo("arcos",Map.world(Vector2(58,24),2),38)
	await photo("ossos",Map.world(Vector2(56,-26),2),38)
	await photo("portal",Map.GATE+Vector3.UP*2,20)
	await photo("caravana",Map.world(Vector2(24,54)),21)
	await photo("templo",Map.world(Vector2(0,-59),4),61,Vector3(4,13,20))
	var beasts := preload("res://scripts/enemies/desert_beasts.gd")
	for i in beasts.KINDS.size():
		var holder := Node3D.new()
		world.add_child(holder)
		holder.position = Map.world(Vector2(0,-43)) if i==3 else Map.world(Vector2(60,35))
		holder.rotation.y = -2.94
		var rig := beasts.build(beasts.KINDS[i],holder)
		beasts.animate(rig,"chase",.1,.6,1.)
		await photo(beasts.KINDS[i],holder.position+Vector3.UP*[.71,1.1,1.75,2.64,1.43][i],[6.,7.,8.,15.,6.7][i],Vector3(8,12,17))
		holder.queue_free()
	var folk := preload("res://scripts/world/desert_folk.gd").new()
	world.add_child(folk)
	var camel := folk.get_node("Camel4") as Node3D
	camel.set_process(false)
	camel.call("pose",1.,.02)
	camel.position = Map.world(Vector2(58,37))
	camel.rotation.y = -1.2
	await photo("camelo",camel.position+Vector3.UP*1.53,7.,Vector3(12,6,13))
	camel.call("pose",11.5,.02)
	await photo("viagem",Map.world(Vector2(20,54),1.5),21.,Vector3(-7,12,16))
	var actors := [folk.get_node("Zara"),folk.get_node("Npc_merchant"),folk.get_node("Samir")]
	for i in actors.size():
		actors[i].position = Map.world(Vector2(57+i*1.4,37))
		actors[i].rotation.y = PI
		for label in actors[i].find_children("*","Label3D",true,false):
			label.hide()
	for i in 24:
		await RenderingServer.frame_post_draw
	await photo("moradores",Map.world(Vector2(58.4,37),1.14),6.,Vector3(2,3,18))
	await photo("zara",Map.world(Vector2(57,37),1.),4.6,Vector3(4,4,13))
	await photo("nadir",Map.world(Vector2(58.4,37),1.2),5.,Vector3(2,2,15))
	print("DESERT CAPTURE OK")
	quit()


# Demonstração dos modelos e animações, sem interface nem simulação de dano.
# --fixed-fps 30 --script res://tests/desert_capture.gd -- <pasta> show
var number := 0

func _frame(at: Vector3,span: float,angle: Vector3) -> void:
	camera.size = span
	camera.look_at_from_position(at+angle*2.,at,Vector3.UP)
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_jpg(output.path_join("az%04d.jpg"%number),.96)!=OK:
		quit(1)
	number+=1

func _show(world: Node3D) -> void:
	var folk := preload("res://scripts/world/desert_folk.gd").new()
	world.add_child(folk)
	var camel := folk.get_node("Camel4") as Node3D
	camel.set_process(false)
	var actors := [folk.get_node("Zara"),folk.get_node("Npc_merchant"),folk.get_node("Samir")]
	for i in actors.size():
		actors[i].position = Map.world(Vector2(19.8+i*1.52,56.5))
		actors[i].rotation.y = PI
		for label in actors[i].find_children("*","Label3D",true,false):
			label.hide()
	for j in 8:
		await RenderingServer.frame_post_draw
	for i in 65:
		var u := i/64.
		await _frame(Map.GATE+Vector3.UP*2.6,20.-8.*u,Vector3(16-11*u,11.,16.))
	for i in 77:
		var u := i/76.
		await _frame(Map.world(Vector2(-30.-23.*u,14),1),44+8*u,Vector3(4+6*u,17,21))
	for i in 76:
		var u := i/75.
		camel.call("pose",1.+u*2.5,1./30.)
		camel.position = Map.world(Vector2(57+3.12*u,37+u))
		camel.rotation.y = -1.8
		await _frame(camel.position+Vector3.UP*1.52,8.-1.8*u,Vector3(8+5*u,6,18))
	camel.call("pose",2.,.03)
	for i in 61:
		var u := i/60.
		await _frame(Map.world(Vector2(21.2+u,56.5),1.18),8.8-1.4*u,Vector3(-4+6*u,5,17))
	var beasts := preload("res://scripts/enemies/desert_beasts.gd")
	var settings := [
		["sun_scarab",Vector2(26,61),7.,.86,"line",.74],
		["dune_scorpion",Vector2(57,34),8.,1.1,"circle",1.],
		["azhar_warden",Vector2(59,34),8.6,1.64,"circle",.86],
		["sun_mummy",Vector2(-9,-25),7.3,1.32,"line",1.13],
		["dune_devourer",Vector2(0,-43),19.,2.84,"circle",1.38]]
	for spec: Array in settings:
		var holder := Node3D.new()
		world.add_child(holder)
		var rig := beasts.build(spec[0],holder)
		var seconds := float(spec[5])
		rig.shape = spec[4]
		rig.prepare = seconds
		var count := 90 if spec[0]=="dune_devourer" else 74
		for i in count:
			var u := float(i)/(count-1)
			var t := i/30.-.62
			var state := "chase" if t<0 else ("windup" if t<seconds else "strike")
			rig.elapsed = maxf(t-.033,0.)
			var p: Vector2 = spec[1]+Vector2(.0,minf(t,0.)*1.7)
			holder.position = Map.world(p)
			holder.rotation.y = PI+.13
			beasts.animate(rig,state,1./30.,1. if t<0. else 0.,i*.36)
			await _frame(Map.world(spec[1],spec[3]),float(spec[2])*(1.14-.23*u),Vector3(11.-13.*u,10.,17.))
		holder.free()
	for i in 85:
		var u := i/84.
		await _frame(Map.world(Vector2(0,-56-7*u),3.5+3.*u),45+33*u,Vector3(1+9*u,13,20))
	print("AZHAR SHOW ",number)


extends Node3D
## Tempestade de areia de Azhar. A hora sai do relógio do mundo, então todos veem a mesma sem nada na rede.
## O servidor só cobra um arranhão de quem fica no vento; nunca derruba ninguém.
const Map = preload("res://scripts/world/desert_map.gd")
const WIND := Vector3(.94,0,.34)
const WARN := 14.0        # vento subindo antes da areia
const BLOW := 46.0
const EASE := 8.0
const EVERY := 3.0        # segundos entre arranhões
const SCRATCH := .006     # parte da vida máxima
const TOWN := Vector2(-59,16)
const TOWN_R := 24.0
const GATE_R := 12.0
const LIFE := 1.5

## Força na tela deste jogador, 0 a 1. Luz e som leem daqui.
static var force := 0.0
## Só para testes e fotos: 0 a 1 no lugar do relógio.
static var forced := -1.0
var _director: Node
var _hurt := 0.0
var _told := -1
var _grit: GPUParticles3D
var _dust: MeshInstance3D
var _sheet: ShaderMaterial
var _run := 0.

## Uma por dia, em hora diferente: entre o meio da manhã e o meio da tarde.
static func start_of(day: int,length: float) -> float:
	return length*(.34+.3*fposmod(sin(float(day)*12.9898)*437.5453,1.))

static func at_time(day: int,phase: String,time: float,length: float) -> float:
	if phase!="day":
		return 0.
	var t := time-start_of(day,length)
	if t<-WARN or t>BLOW+EASE:
		return 0.
	if t<0.:
		return .3*smoothstep(-WARN,0.,t)
	if t<BLOW:
		return lerpf(.3,1.,smoothstep(0.,6.,t))
	return 1.-smoothstep(0.,EASE,t-BLOW)

static func now(director: Node) -> float:
	if forced>=0.:
		return forced
	if director==null or not director.call("is_running"):
		return 0.
	return at_time(int(director.get("day")),str(director.get("phase")),float(director.get("phase_time")),float(director.get("phase_length")))

## Mercado, chegada e o lado de trás de pedra ou parede não machucam.
static func sheltered(at: Vector3,space: PhysicsDirectSpaceState3D) -> bool:
	var p := Vector2(at.x,at.z)-Map.CENTER
	if p.distance_to(TOWN)<TOWN_R or Vector2(at.x-Map.GATE.x,at.z-Map.GATE.z).length()<GATE_R:
		return true
	var chest := at+Vector3.UP*1.3
	var ray := PhysicsRayQueryParameters3D.create(chest,chest-WIND.normalized()*6.,1)
	var wall := space.intersect_ray(ray)
	# muro, pedra ou casa abrigam; a subida da própria duna, não
	return not wall.is_empty() and not str((wall.collider as Node).name).begins_with("Sand_")

func _ready() -> void:
	name = "Sandstorm"
	if DisplayServer.get_name()=="headless":
		return
	_grit = _emitter(1900,Vector3(19,3.2,19),10.,17.,_grain())
	_grit.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var quad := QuadMesh.new()
	_sheet = ShaderMaterial.new()
	_sheet.shader = preload("res://shaders/azhar_storm.gdshader")
	_sheet.render_priority = 20
	quad.material = _sheet
	_dust = MeshInstance3D.new()
	_dust.name = "Poeira"
	_dust.mesh = quad
	_dust.extra_cull_margin = 16000.
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dust.visible = false
	add_child(_dust)

func _exit_tree() -> void:
	force = 0.

func _emitter(count: int,box: Vector3,slow: float,fast: float,mesh: Mesh) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box
	pm.direction = WIND+Vector3.DOWN*.05
	pm.spread = 5.
	pm.gravity = Vector3.ZERO
	pm.initial_velocity_min = slow
	pm.initial_velocity_max = fast
	pm.scale_min = .55
	pm.scale_max = 1.45
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.4
	pm.turbulence_noise_scale = 4.
	pm.turbulence_influence_min = .02
	pm.turbulence_influence_max = .08
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.,.2,.75,1.])
	g.colors = PackedColorArray([Color(1,1,1,0),Color.WHITE,Color.WHITE,Color(1,1,1,0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = g
	pm.color_ramp = ramp
	var p := GPUParticles3D.new()
	p.amount = count
	p.lifetime = LIFE
	p.process_material = pm
	p.draw_pass_1 = mesh
	p.visibility_aabb = AABB(Vector3(-60,-30,-60),Vector3(120,60,120))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	p.visible = false
	add_child(p)
	return p

## Grão miúdo: um ponto macio, só um pouco esticado pelo vento.
func _grain() -> Mesh:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.,.35,1.])
	g.colors = PackedColorArray([Color.WHITE,Color(1,1,1,.6),Color(1,1,1,0)])
	var tex := GradientTexture2D.new()
	tex.width = 32
	tex.height = 32
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(.5,.5)
	tex.fill_to = Vector2(.5,0)
	tex.gradient = g
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1.,.90,.70,.62)
	m.albedo_texture = tex
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var q := QuadMesh.new()
	q.size = Vector2(.045,.15)
	q.material = m
	return q

func _process(delta: float) -> void:
	if _director==null or not is_instance_valid(_director):
		_director = get_tree().get_first_node_in_group("director")
	if _grit==null:
		return
	var cam := get_viewport().get_camera_3d()
	var here := cam!=null and Map.holds(cam.global_position.x) and cam.global_position.y<90.
	force = move_toward(force,now(_director),delta*.5) if here else 0.
	var on := force>.02
	if _grit.emitting!=on:
		_grit.emitting = on
		if on:
			_grit.visible = true
	if not here:
		_grit.visible = false
	_grit.amount_ratio = clampf(force*force,.03,1.)
	_dust.visible = on
	if here and force>.02:
		var ahead := -cam.global_basis.z
		var eye := cam.global_position
		var ground := Map.height_at(eye.x+ahead.x*20.,eye.z+ahead.z*20.)
		var reach := clampf((eye.y-ground)/maxf(-ahead.y,.2),6.,60.)
		_grit.global_position = eye+ahead*reach*.8-WIND*12.
		_dust.global_position = eye+ahead*5.
		_run = fposmod(_run+delta*(3.+8.*force),20000.)
		_sheet.set_shader_parameter("force",force)
		_sheet.set_shader_parameter("run",_run)
		_sheet.set_shader_parameter("hero",eye+ahead*reach)

func _physics_process(delta: float) -> void:
	if _director==null or not is_instance_valid(_director) or not multiplayer.is_server():
		return
	var power := now(_director)
	if power<=0.:
		_hurt = 0.
		return
	var today := int(_director.get("day"))
	if _told!=today:
		_told = today
		_warn()
	if power<.75:
		return
	_hurt += delta
	if _hurt<EVERY:
		return
	_hurt = 0.
	var space := get_world_3d().direct_space_state
	for player: Node3D in get_tree().get_nodes_in_group("players"):
		if Map.holds(player.global_position.x) and player.call("is_alive") and not sheltered(player.global_position,space):
			player.call("sand_from_server",maxf(1.,float(player.get("max_health"))*SCRATCH))

func _warn() -> void:
	for player: Node3D in get_tree().get_nodes_in_group("players"):
		if Map.holds(player.global_position.x):
			_director.rpc_id(int(player.call("peer_id")),"_rpc_event","warning","Tempestade de areia chegando! Procure o mercado ou uma pedra grande. / Sandstorm coming! Find the bazaar or a tall rock.")

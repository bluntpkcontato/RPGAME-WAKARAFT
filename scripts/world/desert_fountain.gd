extends Node3D
## Fonte da praça de Azhar: três bacias, jato no topo, cortinas e oito bicas que caem de verdade na água.
const Map = preload("res://scripts/world/desert_map.gd")
const Art = preload("res://scripts/world/desert_mesh.gd")
const FlowerMesh = preload("res://scripts/world/flower_mesh.gd")
const SPOT := Vector2(-59,16)
const LIGHT := "ffdca2"
const SAND := "e8a865"
const STONE := "c07a4a"
const GOLD := "faac3f"
const JADE := "11868b"
const TEAL := "2fb3ab"
const DEEP := "12384d"
const RED := "c8452e"
const LOW := .56        # altura da água embaixo
const MID := 1.50
const TOP := 2.24
var _sound: AudioStreamPlayer3D

func _ready() -> void:
	name = "Fonte"
	position = Map.world(SPOT)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/azhar_stone.gdshader")
	var a := Art.new()
	_floor(a)
	var paving := a.finish(self,"Mosaico",mat)
	paving.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	a = Art.new()
	_stone(a)
	_pots(a)
	a.finish(self,"Pedra",mat)
	_pool("AguaBaixo",LOW,2.02,1.52,8.)
	_pool("AguaMeio",MID,.96,.40,6.)
	_pool("AguaTopo",TOP,.44,.10,3.)
	_water()
	_spray(LOW+.03,1.52,46,.9)
	_spray(MID+.03,.4,14,.6)
	_hum()

## Anel com seção própria: pontos (raio, altura) ligados de baixo para cima.
func _lathe(a: Art,line: Array,colors: Array,n := 24) -> void:
	for k in line.size()-1:
		for i in n:
			var u := TAU*i/n
			var v := TAU*(i+1)/n
			var d := Vector3(cos(u),0,sin(u))
			var e := Vector3(cos(v),0,sin(v))
			var p: Vector2 = line[k]
			var q: Vector2 = line[k+1]
			var hex: Variant = colors[k%colors.size()]
			var col: String = hex[i%hex.size()] if hex is Array else hex
			a.quad(d*p.x+Vector3.UP*p.y,d*q.x+Vector3.UP*q.y,e*q.x+Vector3.UP*q.y,e*p.x+Vector3.UP*p.y,col)

func _floor(a: Art) -> void:
	# roda de lajes, estrela de oito pontas e barra de azulejo, rente ao chão
	var y := .045
	_lathe(a,[Vector2(5.25,-.10),Vector2(5.25,y),Vector2(4.86,y),Vector2(4.62,y),Vector2(3.9,y),Vector2(3.05,y),Vector2(2.4,y)],
		[STONE,LIGHT,[DEEP,JADE,GOLD,JADE],["efc084",SAND,"f3cb95"],[SAND,"efc084","dc9a5b","f3cb95"],["efc084",SAND]],48)
	for i in 16:
		var t := TAU*i/16.
		var d := Vector3(cos(t),0,sin(t))
		var s := Vector3(-d.z,0,d.x)
		var up := Vector3.UP*(y+.012)
		var long := 4.5 if i%2==0 else 3.7
		var hex := [JADE,RED][i%2] as String
		a.tri(up+d*2.4-s*.44,up+d*long,up+d*2.4,hex)
		a.tri(up+d*2.4,up+d*long,up+d*2.4+s*.44,DEEP if i%2==0 else "e8743a")
		var heart := up+Vector3.UP*.01+d*(4.14 if i%2 else 3.2)
		a.quad(heart-d*.17,heart-s*.11,heart+d*.17,heart+s*.11,GOLD)

func _stone(a: Art) -> void:
	# tanque de baixo: degrau, parede azulejada, borda larga para sentar
	_lathe(a,[Vector2(2.62,-.1),Vector2(2.62,.17),Vector2(2.34,.17),Vector2(2.26,.24),Vector2(2.26,.38),Vector2(2.26,.52),Vector2(2.42,.58),Vector2(2.44,.70),Vector2(2.38,.75),Vector2(2.08,.75),Vector2(2.03,.69),Vector2(2.0,.2)],
		[STONE,LIGHT,SAND,[DEEP,TEAL],[TEAL,DEEP],GOLD,LIGHT,SAND,LIGHT,GOLD,JADE],32)
	for i in 8:
		var t := TAU*i/8.
		var d := Vector3(cos(t),0,sin(t))
		a.rod(d*2.33+Vector3.UP*.16,d*2.33+Vector3.UP*.56,.13,.10,LIGHT,8)
		a.rod(d*2.25+Vector3.UP*.75,d*2.25+Vector3.UP*.79,.17,.15,GOLD,8)
	# coluna torneada
	_lathe(a,[Vector2(.62,.2),Vector2(.62,.62),Vector2(.44,.70),Vector2(.27,.80),Vector2(.24,1.02),Vector2(.33,1.10),Vector2(.33,1.16),Vector2(.46,1.20)],
		[[DEEP,JADE],LIGHT,SAND,[LIGHT,SAND],GOLD,GOLD,LIGHT],16)
	# taça do meio: por fora em gomos, por dentro azulejo
	_lathe(a,[Vector2(.40,1.18),Vector2(.74,1.24),Vector2(1.02,1.38),Vector2(1.13,1.53),Vector2(1.10,1.565),Vector2(1.0,1.545),Vector2(.9,1.40),Vector2(.2,1.32)],
		[[LIGHT,GOLD],[TEAL,JADE],[JADE,TEAL],LIGHT,GOLD,JADE,DEEP],24)
	_lathe(a,[Vector2(.24,1.36),Vector2(.17,1.6),Vector2(.14,1.82),Vector2(.21,1.90),Vector2(.17,1.96)],[LIGHT,[LIGHT,SAND],GOLD,LIGHT],12)
	_lathe(a,[Vector2(.15,1.95),Vector2(.36,2.02),Vector2(.53,2.16),Vector2(.55,2.28),Vector2(.48,2.28),Vector2(.42,2.12),Vector2(.1,2.08)],
		[[LIGHT,GOLD],[TEAL,JADE],LIGHT,GOLD,JADE,DEEP],18)
	_lathe(a,[Vector2(.13,2.1),Vector2(.10,2.36),Vector2(.17,2.42),Vector2(.06,2.52)],[GOLD,GOLD,LIGHT],10)
	# oito bicas douradas saindo da coluna, cada uma com bico
	for i in 8:
		var t := TAU*(i+.5)/8.
		var d := Vector3(cos(t),0,sin(t))
		a.rod(d*.24+Vector3.UP*.92,d*.52+Vector3.UP*1.0,.075,.055,GOLD,7)
		a.rod(d*.50+Vector3.UP*1.0,d*.60+Vector3.UP*.97,.075,.06,"d98a2b",7)

## Vasos com buganvília dos três lados livres da praça.
func _pots(a: Art) -> void:
	for spot: Vector2 in [Vector2(4.75,-.2),Vector2(-4.8,-.4),Vector2(0,-4.9)]:
		var at := Vector3(spot.x,.04,spot.y)
		a.transform = Transform3D(Basis.IDENTITY,at)
		_lathe(a,[Vector2(.25,0),Vector2(.40,.24),Vector2(.42,.42),Vector2(.31,.60),Vector2(.40,.68),Vector2(.38,.72),Vector2(.30,.70),Vector2(0,.66)],
			[RED,[DEEP,GOLD],RED,"a83a28",LIGHT,LIGHT,"5b3324"],14)
		a.transform = Transform3D.IDENTITY
		var emit := func(p: Vector3,c: Color) -> void:
			a.vertices.append(at+p)
			a.colors.append(c)
		for i in 26:
			var t := i*2.4
			var up := .16+.66*fposmod(i*.618,1.)
			var root := Vector3(0,.68,0)
			var end := root+Vector3(cos(t)*(.52-.22*up),up,sin(t)*(.52-.22*up))
			a.rod(at+root,at+end,.014,.008,"5e7a35",4)
			for j in 2:
				FlowerMesh.leaf(emit,root.lerp(end,.45+.3*j),Vector3(cos(t+1.4*j),.25,sin(t+1.4*j))*.23,.065,Color("4f8f3c") if j else Color("6bab46"))
			if i%5<3:
				var out := Vector3(cos(t),0,sin(t))
				var face := Basis(Vector3(out.z,0,-out.x),.72)
				FlowerMesh.bloom(emit,end,.145,Color(["e0387e","f05a9a","c92a6c"][i%3]),[5,1.15,.30,1,"#fff1c4"],face)
		Art.solid(self,at+Vector3.UP*.4,Vector3(.72,.9,.72))

func _pool(label: String,y: float,r: float,ring: float,jets: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in 40:
		for v: Vector3 in [Vector3.ZERO,Vector3(cos(TAU*i/40),0,sin(TAU*i/40))*r,Vector3(cos(TAU*(i+1)/40),0,sin(TAU*(i+1)/40))*r]:
			st.add_vertex(v)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/azhar_basin.gdshader")
	mat.set_shader_parameter("jets",jets)
	mat.set_shader_parameter("ring",ring)
	mat.set_shader_parameter("rim",r)
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = st.commit()
	node.material_override = mat
	node.position.y = y
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

## Um jato: parábola de from até to, em tubo achatado que engrossa e espuma no fim.
func _jet(st: SurfaceTool,from: Vector3,to: Vector3,lift: float,thin: float,fat: float,steps := 12,sides := 6) -> void:
	var rows := []
	var run := 0.
	var prev := from
	for k in steps+1:
		var u := float(k)/steps
		var at := from.lerp(to,u)+Vector3.UP*4.*lift*u*(1.-u)
		run += at.distance_to(prev)
		var next := from.lerp(to,u+.02)+Vector3.UP*4.*lift*(u+.02)*(1.-u-.02)
		var way := (next-at).normalized()
		var x := way.cross(Vector3.RIGHT if absf(way.x)<.8 else Vector3.BACK).normalized()
		rows.append([at,x,way.cross(x),lerpf(thin,fat,u*u),run,u])
		prev = at
	for k in steps:
		for i in sides:
			for v: Vector2i in [Vector2i(k,i),Vector2i(k+1,i),Vector2i(k+1,i+1),Vector2i(k,i),Vector2i(k+1,i+1),Vector2i(k,i+1)]:
				var row: Array = rows[v.x]
				var a := TAU*v.y/sides
				var out: Vector3 = row[1]*cos(a)+row[2]*sin(a)
				st.set_color(Color(float(row[5])*float(row[5]),0,0,1))
				st.set_uv(Vector2(float(v.y)/sides,row[4]))
				st.set_normal(out)
				st.add_vertex(row[0]+out*float(row[3]))

## Cortina que transborda da taça e cai na bacia de baixo, rasgada em fios.
func _veil(st: SurfaceTool,r: float,high: float,low: float,flare: float) -> void:
	const N := 48
	const K := 6
	for k in K:
		for i in N:
			for v: Vector2i in [Vector2i(k,i),Vector2i(k+1,i),Vector2i(k+1,i+1),Vector2i(k,i),Vector2i(k+1,i+1),Vector2i(k,i+1)]:
				var u := float(v.x)/K
				var a := TAU*v.y/N
				var gap := .5+.5*sin(a*12.)       # entre um gomo e outro a água falha
				var far := r+flare*sqrt(u)
				st.set_color(Color(u*.8,0,0,lerpf(1.,clampf(gap*1.5-.12,0.,1.),minf(u*3.,1.))))
				st.set_uv(Vector2(float(v.y)/N*9.,u*(high-low)))
				st.set_normal(Vector3(cos(a),0,sin(a)))
				st.add_vertex(Vector3(cos(a)*far,lerpf(high,low,u*u*.55+u*.45),sin(a)*far))

func _water() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		var a := TAU*(i+.5)/8.
		var d := Vector3(cos(a),0,sin(a))
		_jet(st,d*.60+Vector3.UP*.98,d*1.52+Vector3.UP*LOW,.16,.035,.075)
	for i in 6:      # o jato do topo abre em seis braços
		var a := TAU*(i+.5)/6.
		var d := Vector3(cos(a),0,sin(a))
		_jet(st,Vector3.UP*2.5+d*.02,d*.40+Vector3.UP*(TOP-.02),.62,.04,.055,14,5)
	_jet(st,Vector3.UP*2.48,Vector3.UP*3.18,0.,.06,.03,6,6)
	_put_water(st,"Jatos",2.8,3.,.62)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_veil(st,1.125,1.565,LOW,.13)
	_veil(st,.545,2.285,MID,.09)
	_put_water(st,"Cortinas",1.7,6.,.18)

func _put_water(st: SurfaceTool,label: String,speed: float,threads: float,solid: float) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/azhar_spout.gdshader")
	mat.set_shader_parameter("speed",speed)
	mat.set_shader_parameter("threads",threads)
	mat.set_shader_parameter("solid",solid)
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = st.commit()
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func _spray(y: float,ring: float,count: int,power: float) -> void:
	if DisplayServer.get_name()=="headless":
		return
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	m.emission_ring_axis = Vector3.UP
	m.emission_ring_radius = ring+.09
	m.emission_ring_inner_radius = ring-.09
	m.emission_ring_height = .02
	m.direction = Vector3.UP
	m.spread = 38.
	m.initial_velocity_min = .7*power
	m.initial_velocity_max = 1.7*power
	m.gravity = Vector3(0,-6.5,0)
	m.scale_min = .5
	m.scale_max = 1.2
	m.color = Color(.88,.98,1.,.85)
	var drop := SphereMesh.new()
	drop.radius = .021
	drop.height = .055
	drop.radial_segments = 5
	drop.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop.material = mat
	var p := GPUParticles3D.new()
	p.name = "Respingo"
	p.amount = count
	p.lifetime = .5
	p.process_material = m
	p.draw_pass_1 = drop
	p.position.y = y
	p.visibility_aabb = AABB(Vector3(-3,-1,-3),Vector3(6,3,6))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)

## Barulhinho de água: chiado filtrado com gotas, em volta contínua.
func _hum() -> void:
	if DisplayServer.get_name()=="headless":
		return
	const RATE := 22050
	const N := RATE*3
	var rng := RandomNumberGenerator.new()
	rng.seed = 59016
	var wave := PackedFloat32Array()
	wave.resize(N)
	var slow := 0.
	var soft := 0.
	for i in N:
		var x := rng.randf_range(-1.,1.)
		soft += (x-soft)*.34
		slow += (soft-slow)*.055
		wave[i] = (soft-slow)*.20
	for k in 95:      # cada gota: um "ploc" que sobe de tom
		var from := rng.randi()%N
		var pitch := rng.randf_range(520.,1500.)
		var loud := rng.randf_range(.03,.11)
		var turn := 0.
		for i in 1300:
			var t := float(i)/RATE
			turn += TAU*pitch*(1.+t*7.)/RATE
			wave[(from+i)%N] += sin(turn)*loud*exp(-t*62.)
	var fade := 2200      # emenda o fim no começo
	for i in fade:
		var u := float(i)/fade
		wave[N-fade+i] = wave[N-fade+i]*(1.-u)+wave[i]*u
	var bytes := PackedByteArray()
	bytes.resize((N-fade)*2)
	for i in N-fade:
		bytes.encode_s16(i*2,int(clampf(wave[i+fade],-1.,1.)*32000.))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = bytes
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = N-fade
	_sound = AudioStreamPlayer3D.new()
	_sound.stream = stream
	_sound.unit_size = 4.5
	_sound.max_distance = 24.
	_sound.volume_db = -5.
	_sound.position.y = 1.
	if AudioServer.get_bus_index("SFX")>=0:
		_sound.bus = "SFX"
	add_child(_sound)
	_sound.play()

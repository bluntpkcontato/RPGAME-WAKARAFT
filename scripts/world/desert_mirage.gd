extends Node3D
## Zahra, a cidade miragem. Não está no mapa: de longe só o ar treme; de perto ela se monta da areia.
## Quem entrou e sai da muralha a vê desmanchar ali mesmo, e ela fica escondida: só volta para quem se
## afastar de vez e procurar de novo. Cada máquina mostra a sua; a parede só existe enquanto houver
## alguém para quem ela está de pé.
const Map = preload("res://scripts/world/desert_map.gd")
const Art = preload("res://scripts/world/desert_mesh.gd")
const Goods = preload("res://scripts/world/desert_goods.gd")
const Build = preload("res://scripts/core/world_build.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const Echo = preload("res://scripts/world/mirage_echo.gd")
const Lamp = preload("res://scripts/world/desert_lamp.gd")
const NEAR := 32.0      # aparece
const FAR := 40.0       # some para quem só passou perto; a cidade inteira cabe em 20 m
const INSIDE := 20.0    # daqui para dentro a pessoa entrou
const LEAVE := 25.0     # quem entrou e passa daqui saiu: ela se desfaz ainda à vista
const LOST := 46.0      # só depois de se afastar tanto assim...
static var hidden_for := 45.0      # ...e de passar este tempo ela pode se mostrar de novo
const TALL := 17.0
const WHITE := "f4ead6"
const ROSE := "e2b597"
const CLAY := "c98c6c"
const BLUE := "1f5fa0"
const DEEP := "17366e"
const TEAL := "1fa39c"
const GOLD := "f2b84a"
const PALE := "ffe9b0"
const LEAF := "4e9a48"
const NIGHT := "141a38"
const GLOW := "ffcf6e40"
const WATER := "2fb6c280"

## nome, título, roupa, cor, corpo, altura, voltas do dia, para onde olha, fala, resmungos
const PEOPLE := [
	["Sahir","Sahir, porteiro / Sahir, Gatekeeper","smith","2f6f9c",{"skin":"morena","hair_color":"preto","beard":"longa","feet":"botas"},1.05,[Vector2(-16.2,-1.4)],Vector2(-24,1),
		"Bem-vindo a Zahra! Chegou no melhor dia. Hoje o Rei Malrik conta a novidade no palácio. Hoje. Ou foi ontem? / Welcome to Zahra! You came on the best day. Today King Malrik shares the news at the palace. Today. Or was it yesterday?",
		["Entre, entre! O portão está sempre aberto.","Já nos vimos hoje? Já nos vimos hoje?"]],
	["Rania","Rania, jardineira / Rania, Gardener","merchant","3f8f5a",{"skin":"bronzeada","body_type":"feminino","hair":"medio","hair_color":"castanho","feet":"botas"},1.,[Vector2(-4.6,11.2),Vector2(4.6,11.2),Vector2(3.4,15.4),Vector2(-3.4,15.4)],Vector2(0,13),
		"Rego estas flores todo dia e elas nunca crescem. Também nunca murcham. Que sorte, né? / I water these flowers every day and they never grow. They never wither either. Lucky, right?",
		["Cresçam, minhas lindas.","Que cheiro... de nada. Estranho."]],
	["Qadir","Qadir, das lâmpadas / Qadir, Lamp Seller","merchant","7a3f8c",{"skin":"escura","hair_color":"grisalho","beard":"longa","feet":"botas"},1.,[Vector2(10.,-7.05)],Vector2(10,0),
		"Lâmpadas! Todas tremem de medo do que já guardaram. Todas, menos uma. Essa não tem medo: ainda está cheia. / Lamps! They all tremble at what they once held. All but one. That one has no fear: it is still full.",
		["Olhe com calma. Olhe sem piscar.","Quem quer luz? Quem quer sombra?"]],
	["Nur","Nur, da pipa / Nur, the Kite Kid","merchant","d9862f",{"skin":"castanha","hair_color":"preto","feet":"botas"},.70,[Vector2(-6.2,1.),Vector2(-3.6,6.4),Vector2(4.2,6.2),Vector2(6.6,-.6),Vector2(0,-6.4)],Vector2(0,0),
		"Uma moça de capuz passou por aqui e chorou quando leu a parede do palácio. Dei minha pipa pra ela. Todo dia eu dou. / A hooded girl came by and cried when she read the palace wall. I gave her my kite. I give it to her every day.",
		["Olha como eu corro! Não faço nem sombra!","De novo! De novo!"]],
	["Halima","Halima, escrivã / Halima, Scribe","merchant","24407c",{"skin":"morena","body_type":"feminino","hair":"medio","hair_color":"preto","feet":"botas"},1.,[Vector2(4.6,-7.6),Vector2(5.8,2.2)],Vector2(0,-9),
		"Escrevi o pedido do rei com esta mão: \"Que a morte se cale.\" O gênio leu, ficou sério e perguntou se ele tinha certeza. Ninguém nunca pergunta isso a um rei. / I wrote the king's wish with this hand: \"Let death be silent.\" The genie read it, went quiet, and asked if he was sure. Nobody ever asks a king that.",
		["A tinta não seca. Nunca secou.","Que a morte se cale... palavra perigosa."]],
	["Omar","Omar, guarda do palácio / Omar, Palace Guard","smith","8c2f3a",{"skin":"escura","hair_color":"preto","feet":"botas"},1.1,[Vector2(-3.9,-7.8)],Vector2(-3.9,0),
		"O rei pediu para ninguém entrar até ele descer. Estou esperando. Não estou cansado. Isso é o que me assusta. / The king said nobody enters until he comes down. I am waiting. I am not tired. That is what scares me.",
		["Ele já vai descer.","Ouviu passos lá em cima? Eu também não."]],
]

var form := 0.
var _want := false
var _mat := ShaderMaterial.new()
var _haze: MeshInstance3D
var _haze_mat := ShaderMaterial.new()
var _town := Node3D.new()
var _walls := StaticBody3D.new()
var _people: Array[Node3D] = []
var _light: OmniLight3D
var _look := 0.
var _told := -99999
var _seen := {}      # jogador -> {"on", "inside", "hide", "strayed"}
var art := Art.new()

func _ready() -> void:
	name = "Zahra"
	add_to_group("mirage_city")
	position = Map.world(Map.ZAHRA)
	_mat.shader = preload("res://shaders/azhar_mirage.gdshader")
	_mat.set_shader_parameter("tall",TALL)
	_town.name = "Town"
	_town.visible = false
	add_child(_town)
	_walls.name = "Walls"
	_walls.collision_layer = 0
	add_child(_walls)
	Build.begin(self)
	for part: Callable in [_floor,_palace,_streets,_garden,_gate]:
		art = Art.new()
		part.call()
		var mesh := art.finish(_town,part.get_method(),_mat)
		mesh.custom_aabb = mesh.mesh.get_aabb().grow(1.5)
		await Build.breathe()
	_light = OmniLight3D.new()
	_light.position = Vector3(0,4.5,0)
	_light.light_color = Color("8fd8ff")
	_light.omni_range = 15.
	_light.light_energy = 0.
	_town.add_child(_light)
	var tube := CylinderMesh.new()
	tube.top_radius = 25.
	tube.bottom_radius = 25.
	tube.height = 7.
	tube.cap_top = false
	tube.cap_bottom = false
	tube.radial_segments = 48
	tube.rings = 1
	_haze_mat.shader = preload("res://shaders/azhar_haze.gdshader")
	_haze = MeshInstance3D.new()
	_haze.name = "Haze"
	_haze.mesh = tube
	_haze.position.y = 3.2
	_haze.material_override = _haze_mat
	_haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_haze)
	add_child(Lamp.new())
	for p: Array in PEOPLE:
		await Build.breathe()
		var one := Echo.new()
		one.name = p[0]
		one.city = self
		one.display_name = p[1]
		one.uniform = [p[2],Color(p[3])]
		one.appearance = p[4]
		one.scale = Vector3.ONE*float(p[5])
		one.round_trip = p[6]
		one.looks = p[7]
		one.story = p[8]
		one.murmurs = p[9]
		one.visible = false
		add_child(one)
		_people.append(one)
	Build.done(self)

## Distância de um ponto do mundo ao meio da cidade, no plano.
static func away(at: Vector3) -> float:
	return Vector2(at.x-Map.CENTER.x,at.z).distance_to(Map.ZAHRA)

func _process(delta: float) -> void:
	_look -= delta
	if _look<=0.:
		_look = .15
		_watch()
	if form==(1. if _want else 0.):
		return
	form = move_toward(form,1. if _want else 0.,delta/(3.4 if _want else 2.2))
	_mat.set_shader_parameter("form",form)
	_town.visible = form>.002
	_light.light_energy = 1.5*smoothstep(.6,1.,form)
	_haze_mat.set_shader_parameter("power",1.-smoothstep(.3,.9,form))
	for one in _people:
		var here := form>.82
		if one.visible!=here:
			one.visible = here
			one.process_mode = Node.PROCESS_MODE_INHERIT if here else Node.PROCESS_MODE_DISABLED
			if _haze.visible:
				Fx.burst(get_tree().current_scene,one.global_position+Vector3.UP*.9,Color("ffdf9a"),10,1.8)

## A cidade está de pé para quem está a `far` do meio dela?
func _stands_for(who: int,far: float,now: float) -> bool:
	var s: Dictionary = _seen.get_or_add(who,{"on":false,"inside":false,"hide":-1.,"strayed":true})
	if s.on:
		s.inside = s.inside or far<INSIDE
		if far>(LEAVE if s.inside else FAR):
			if s.inside:
				s.hide = now+hidden_for
				s.strayed = false
			s.on = false
			s.inside = false
	else:
		s.strayed = s.strayed or far>LOST
		# quem volta para dentro da muralha antes da hora só acha areia
		s.on = far<NEAR and s.strayed and now>=s.hide
	return s.on

func _watch() -> void:
	var mine := INF
	var any := INF
	var me: Node3D
	var now := Time.get_ticks_msec()*.001
	var own := false
	var others := false
	for player: Node3D in get_tree().get_nodes_in_group("players"):
		var far := away(player.global_position)
		any = minf(any,far)
		var stands := _stands_for(player.get_multiplayer_authority(),far,now)
		if player.is_multiplayer_authority():
			mine = far
			me = player
			own = stands
		else:
			others = others or stands
	_walls.collision_layer = 1 if own or others else 0
	if DisplayServer.get_name()=="headless":
		mine = any
	_haze.visible = mine<95. and DisplayServer.get_name()!="headless"
	var before := _want
	# com um amigo lá dentro ela está de pé para quem chega perto também: parede invisível, nunca
	_want = own or (others and mine<NEAR)
	if _want and not before and me!=null and Time.get_ticks_msec()-_told>90000:
		_told = Time.get_ticks_msec()
		var director := get_tree().get_first_node_in_group("director")
		if director!=null and bool(director.call("is_running")):
			director.emit_signal("event_raised","campaign","Zahra, a cidade que não está em mapa nenhum / Zahra, the city on no map")
			var sound := get_node_or_null("/root/SoundManager")
			if sound!=null:
				sound.call("event","campaign","")

func _solid(at: Vector3,size: Vector3,yaw := 0.) -> void:
	var c := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	c.shape = box
	c.position = at
	c.rotation.y = yaw
	_walls.add_child(c)

# --- Peças ---------------------------------------------------------------------------

## Cúpula de cebola: barriga larga, ponta fina, gomos de duas cores e filetes de ouro.
func _onion(at: Vector3,r: float,h: float,a: String,b: String,n := 16) -> void:
	var line := [Vector2(.80,0),Vector2(.99,.12),Vector2(1.06,.27),Vector2(1.,.42),Vector2(.80,.57),Vector2(.50,.70),Vector2(.24,.82),Vector2(.08,.93),Vector2(.0,1.)]
	art.rod(at-Vector3.UP*h*.06,at+Vector3.UP*.02,r*.90,r*.90,GOLD,n)
	for k in line.size()-1:
		var p: Vector2 = line[k]
		var q: Vector2 = line[k+1]
		for i in n:
			var u := TAU*i/n
			var v := TAU*(i+1)/n
			var d := Vector3(cos(u),0,sin(u))
			var e := Vector3(cos(v),0,sin(v))
			art.quad(at+d*p.x*r+Vector3.UP*p.y*h,at+d*q.x*r+Vector3.UP*q.y*h,at+e*q.x*r+Vector3.UP*q.y*h,at+e*p.x*r+Vector3.UP*p.y*h,a if i%2 else b)
			if i%4==0 and k<6:
				art.rod(at+d*p.x*r*1.01+Vector3.UP*p.y*h,at+d*q.x*r*1.01+Vector3.UP*q.y*h,r*.028,r*.026,GOLD,4)
	var tip := at+Vector3.UP*h*.97
	art.rod(tip,tip+Vector3.UP*r*.55,r*.05,r*.012,GOLD,6)
	art.gem(tip+Vector3.UP*r*.16,Vector3.ONE*r*.10,GOLD,8)
	# lua crescente no topo
	var moon := tip+Vector3.UP*r*.76
	for i in 10:
		var t := lerpf(-2.35,2.35,i/10.)-PI*.5
		var u := lerpf(-2.35,2.35,(i+1)/10.)-PI*.5
		art.rod(moon+Vector3(cos(t),sin(t),0)*r*.19,moon+Vector3(cos(u),sin(u),0)*r*.19,r*(.012+.062*sin(PI*i/10.)),r*(.012+.062*sin(PI*(i+1)/10.)),GOLD,5)

## Arco de ferradura: moldura clara, fundo escuro, janela acesa se pedida.
func _arch(at: Vector3,w: float,h: float,yaw: float,back: String,frame: String,thick := .16) -> void:
	var rot := Basis(Vector3.UP,yaw)
	var pts := []
	var r := w*.56
	pts.append(Vector3(-w*.46,0,0))
	for i in 11:
		var t := lerpf(PI*1.16,-PI*.16,i/10.)
		var rise := 1.+.24*pow(sin(clampf(t,0.,PI)),6.)
		pts.append(Vector3(cos(t)*r,h-r*1.12+sin(t)*r*rise,0))
	pts.append(Vector3(w*.46,0,0))
	var mid := at+rot*Vector3(0,h*.42,0)
	art.tri(mid,at+rot*pts[-1],at+rot*pts[0],back)
	for i in pts.size()-1:
		var p: Vector3 = at+rot*pts[i]
		var q: Vector3 = at+rot*pts[i+1]
		art.tri(mid,p,q,back)
		art.rod(p+rot*Vector3(0,0,.03),q+rot*Vector3(0,0,.03),thick*.5,thick*.5,frame if i%2 else PALE,5)

## Torre alta com sacada, friso e cúpula.
func _minaret(x: float,z: float,h: float,r: float) -> void:
	var p := Vector3(x,0,z)
	art.taper(p-Vector3.UP*.3,Vector2.ONE*r*1.65,Vector2.ONE*r*1.5,1.5,ROSE,8,PI/8)
	art.taper(p+Vector3.UP*1.2,Vector2.ONE*r*1.62,Vector2.ONE*r*1.1,.35,GOLD,8,PI/8)
	art.taper(p+Vector3.UP*1.5,Vector2.ONE*r*1.08,Vector2.ONE*r*.82,h-1.5,WHITE,12)
	for j in 4:      # faixas de azulejo
		var y := lerpf(2.6,h-2.4,j/3.)
		var w := r*lerpf(1.08,.82,(y-1.5)/(h-1.5))
		art.rod(p+Vector3.UP*y,p+Vector3.UP*(y+.34),w*1.05,w*1.03,BLUE if j%2 else TEAL,12)
		art.rod(p+Vector3.UP*(y+.34),p+Vector3.UP*(y+.42),w*1.09,w*1.09,GOLD,12)
		for i in 6:
			var a := TAU*i/6.
			art.box(p+Vector3(cos(a)*w*1.05,y+.17,sin(a)*w*1.05),Vector3(.13,.13,.05),PALE,-a+PI/2,PI/4)
	for j in 3:      # sacada em degraus invertidos
		art.rod(p+Vector3.UP*(h-.5+j*.18),p+Vector3.UP*(h-.32+j*.18),r*(.95+.2*j),r*(1.1+.2*j),[ROSE,WHITE,GOLD][j],12)
	for i in 12:
		var a := TAU*i/12.
		var o := p+Vector3(cos(a)*r*1.42,h+.04,sin(a)*r*1.42)
		art.rod(o,o+Vector3.UP*.46,.045,.035,WHITE,4)
	art.rod(p+Vector3.UP*(h+.48),p+Vector3.UP*(h+.56),r*1.50,r*1.50,GOLD,12)
	art.rod(p+Vector3.UP*h,p+Vector3.UP*(h+1.5),r*.62,r*.62,GLOW,8)      # sala da lanterna acesa
	for i in 6:
		var a := TAU*i/6.
		var o := p+Vector3(cos(a)*r*.80,h,sin(a)*r*.80)
		art.rod(o,o+Vector3.UP*1.55,.085,.075,WHITE,5)
	art.rod(p+Vector3.UP*(h+1.5),p+Vector3.UP*(h+1.72),r*1.02,r*.98,GOLD,12)
	_onion(p+Vector3.UP*(h+1.74),r*.92,r*2.3,BLUE,DEEP,12)
	_solid(p+Vector3.UP*h*.5,Vector3(r*2.5,h,r*2.5))

func _floor() -> void:
	# praça em rosácea, avenida do portão e calçada até as portas; tudo rente à areia
	for i in 32:
		var u := TAU*i/32.
		var v := TAU*(i+1)/32.
		var d := Vector3(cos(u),0,sin(u))
		var e := Vector3(cos(v),0,sin(v))
		for k in 5:
			var r0: float = [3.1,3.6,5.2,6.8,7.3][k]
			var r1: float = [3.6,5.2,6.8,7.3,8.2][k]
			var up := Vector3.UP*(.05-.004*k)
			var hex: String = [GOLD,WHITE if i%2 else "e9d3b4",TEAL if i%4<2 else "f0dfc2",GOLD,ROSE if i%2 else "eccaa8"][k]
			art.quad(d*r0+up,d*r1+up,e*r1+up,e*r0+up,hex)
	for i in 16:
		var d := Vector3(cos(TAU*(i+.5)/16.),0,sin(TAU*(i+.5)/16.))
		var s := d.cross(Vector3.UP)
		var up := Vector3.UP*.062
		art.quad(d*3.8+up,d*4.5+s*.36+up,d*6.6+up,d*4.5-s*.36+up,BLUE if i%2 else DEEP)
	for i in 13:
		var x := -19.6+i*.94
		var up := Vector3.UP*.030
		for j in 4:
			var z := -.9+j*.95
			art.quad(Vector3(x,0,z)+up,Vector3(x+.90,0,z)+up,Vector3(x+.90,0,z+.91)+up,Vector3(x,0,z+.91)+up,["ecd5b2",ROSE,"f3e3c6"][(i+j)%3])
		for z: float in [-1.02,2.98]:
			art.box(Vector3(x+.46,.04,z),Vector3(.90,.10,.16),GOLD if i%3==0 else CLAY)
	for i in 5:
		var up := Vector3.UP*.028
		for j in 6:
			art.quad(Vector3(-3+j,0,-12.6+i)+up,Vector3(-2.05+j,0,-12.6+i)+up,Vector3(-2.05+j,0,-11.65+i)+up,Vector3(-3+j,0,-11.65+i)+up,["ecd5b2","f3e3c6"][(i+j)%2])
	# espelho d'água em estrela de oito pontas
	for i in 16:
		var a := TAU*i/16.
		var b := TAU*(i+1)/16.
		var ra := 3.0 if i%2==0 else 2.35
		var rb := 2.35 if i%2==0 else 3.0
		var p := Vector3(cos(a)*ra,0,sin(a)*ra)
		var q := Vector3(cos(b)*rb,0,sin(b)*rb)
		var n := (p+q).normalized()
		art.quad(p,q,q+Vector3.UP*.42,p+Vector3.UP*.42,BLUE)
		art.quad(p+Vector3.UP*.42+n*.06,q+Vector3.UP*.42+n*.06,q*.90+Vector3.UP*.46,p*.90+Vector3.UP*.46,PALE)
		art.quad(p*.90+Vector3.UP*.46,q*.90+Vector3.UP*.46,q*.90+Vector3.UP*.2,p*.90+Vector3.UP*.2,TEAL)
		art.tri(Vector3.UP*.33,p*.91+Vector3.UP*.33,q*.91+Vector3.UP*.33,WATER)
	art.rod(Vector3.ZERO,Vector3.UP*.95,.30,.18,WHITE,8)
	art.rod(Vector3.UP*.95,Vector3.UP*1.15,.22,.86,GOLD,12)
	art.rod(Vector3.UP*1.12,Vector3.UP*1.17,.78,.78,WATER,12)
	art.rod(Vector3.UP*1.15,Vector3.UP*1.75,.12,.09,WHITE,8)
	art.gem(Vector3.UP*1.98,Vector3(.24,.30,.24),GLOW,8)
	_solid(Vector3.UP*.4,Vector3(4.4,.9,4.4))
	_solid(Vector3.UP*.4,Vector3(4.4,.9,4.4),PI/4)

func _palace() -> void:
	var z := -13.6
	for j in 3:
		art.box(Vector3(0,.10+j*.24,z+.1-.1*j),Vector3(17.6-.6*j,.26,8.4-.5*j),[ROSE,WHITE,"ecd5b2"][j])
	for j in 5:      # escadaria
		art.box(Vector3(0,.06+j*.13,z+5.6-j*.34),Vector3(5.6-.2*j,.14,.42),WHITE if j%2 else PALE)
	for s: float in [-1,1]:
		art.box(Vector3(s*3.05,.40,z+4.9),Vector3(.42,.80,1.9),ROSE)
		art.gem(Vector3(s*3.05,1.05,z+5.6),Vector3(.24,.28,.24),GLOW,8)
	# corpo, alas e pátio de cima
	art.box(Vector3(0,3.5,z),Vector3(9.6,5.6,6.6),WHITE)
	for s: float in [-1,1]:
		art.box(Vector3(s*6.4,2.6,z-.2),Vector3(3.9,3.8,5.8),"f0e0c6")
		art.box(Vector3(s*6.4,4.6,z-.2),Vector3(4.2,.26,6.1),GOLD)
		for i in 7:
			art.box(Vector3(s*6.4+(i-3)*.62,4.93,z+2.7),Vector3(.36,.44,.22),WHITE)
			art.box(Vector3(s*6.4+(i-3)*.62,5.20,z+2.7),Vector3(.20,.18,.20),GOLD,0,PI/4)
		for i in 2:
			_arch(Vector3(s*6.4+(i-.5)*1.75,1.05,z+2.74),1.15,2.75,0,GLOW,TEAL)
		art.rod(Vector3(s*6.4,4.7,z-.2),Vector3(s*6.4,5.5,z-.2),1.35,1.35,WHITE,12)
		_onion(Vector3(s*6.4,5.52,z-.2),1.42,2.5,TEAL,"158079",12)
	for y: float in [6.36,1.0]:
		art.box(Vector3(0,y,z),Vector3(9.9,.24,6.9),GOLD)
	for i in 15:      # azulejo em losango sob a cornija
		art.box(Vector3((i-7)*.62,5.85,z+3.33),Vector3(.36,.36,.10),BLUE if i%2 else TEAL,0,PI/4)
		if i%2==0:
			art.box(Vector3((i-7)*.62,6.68,z+3.25),Vector3(.44,.46,.26),WHITE)
	# portal: moldura alta, três arcos um dentro do outro, porta de noite estrelada
	art.box(Vector3(0,3.9,z+3.45),Vector3(4.9,6.6,.7),"ecd5b2")
	art.box(Vector3(0,7.26,z+3.45),Vector3(5.2,.26,.9),GOLD)
	for s: float in [-1,1]:
		art.box(Vector3(s*2.22,3.9,z+3.84),Vector3(.34,6.3,.12),BLUE)
		for i in 8:
			art.box(Vector3(s*2.22,1.2+i*.76,z+3.92),Vector3(.20,.20,.06),GOLD,0,PI/4)
	_arch(Vector3(0,.78,z+3.83),3.7,5.6,0,TEAL,GOLD,.24)
	_arch(Vector3(0,.78,z+3.90),3.1,4.9,0,BLUE,PALE,.20)
	_arch(Vector3(0,.78,z+3.97),2.4,4.1,0,NIGHT,GOLD,.18)
	for i in 14:
		var u := fmod(i*.618,1.)
		var v := fmod(i*.377+.2,1.)
		art.box(Vector3((u-.5)*1.7,1.2+v*2.6,z+4.02),Vector3(.07,.07,.02),"fff4c840",0,PI/4)
	# tambor de janelas acesas e a grande cúpula
	art.rod(Vector3(0,6.4,z),Vector3(0,8.1,z),3.05,2.95,WHITE,20)
	for i in 10:
		var a := TAU*i/10.
		_arch(Vector3(cos(a)*3.06,6.62,z+sin(a)*3.06),.72,1.25,PI/2-a,GLOW,GOLD,.10)
	art.rod(Vector3(0,8.1,z),Vector3(0,8.34,z),3.2,3.2,GOLD,20)
	_onion(Vector3(0,8.36,z),3.15,6.4,BLUE,"2a78bd",20)
	_solid(Vector3(0,3.2,z),Vector3(17.2,6.6,8.0))
	_solid(Vector3(0,.4,z+5.0),Vector3(6.6,.8,1.5))
	_minaret(-8.9,z+4.6,11.2,.72)
	_minaret(8.9,z+4.6,11.2,.72)
	_minaret(-7.2,z-4.1,9.4,.66)
	_minaret(7.2,z-4.1,9.4,.66)

func _home(x: float,z: float,w: float,h: float,tone: String,door: float,dome: bool) -> void:
	var p := Vector3(x,0,z)
	art.box(p+Vector3.UP*(h*.5-.15),Vector3(w,h+.3,w),tone)
	art.box(p+Vector3.UP*.22,Vector3(w+.22,.5,w+.22),CLAY)
	art.box(p+Vector3.UP*h,Vector3(w+.26,.22,w+.26),GOLD if dome else BLUE)
	for j in 4:
		var yaw := j*PI/2
		var out := Vector3.BACK.rotated(Vector3.UP,yaw)
		var right := Vector3.RIGHT.rotated(Vector3.UP,yaw)
		for i in 5:
			art.box(p+out*w*.5+right*(i-2)*w*.235+Vector3.UP*(h+.32),Vector3(.46,.46,.20),WHITE,yaw)
		if absf(wrapf(yaw-door,-PI,PI))<.1:
			_arch(p+out*(w*.5+.05)+Vector3.UP*.10,1.35,2.5,yaw,DEEP,GOLD,.18)
			art.box(p+out*(w*.5+.45)+Vector3.UP*.08,Vector3(1.8,.20,.80),WHITE,yaw)
			for i in 6:      # toldo listrado
				var a := p+out*(w*.5+.06)+right*(i-3)*.40+Vector3.UP*2.98
				var fall := out*1.05-Vector3.UP*.42
				art.quad(a,a+right*.40,a+right*.40+fall,a+fall,"c23a44" if i%2 else PALE)
				art.tri(a+fall,a+right*.40+fall,a+right*.20+fall-Vector3.UP*.22,"c23a44" if i%2 else PALE)
		else:
			for s: float in [-1,1]:
				_arch(p+out*(w*.5+.04)+right*s*w*.24+Vector3.UP*h*.42,.70,1.35,yaw,GLOW,TEAL,.11)
	if dome:
		art.rod(p+Vector3.UP*(h+.1),p+Vector3.UP*(h+.7),w*.34,w*.34,WHITE,12)
		_onion(p+Vector3.UP*(h+.72),w*.35,w*.66,TEAL,BLUE,12)
	else:      # terraço com sombra de pano
		for s: float in [-1,1]:
			for k: float in [-1,1]:
				art.rod(p+Vector3(s*w*.3,h,k*w*.3),p+Vector3(s*w*.3,h+1.7,k*w*.3),.06,.05,CLAY,5)
		for i in 4:
			var u := -w*.34+w*.17*i
			var v := u+w*.17
			var y0 := h+1.72-.30*sin(PI*i/4.)
			var y1 := h+1.72-.30*sin(PI*(i+1)/4.)
			art.quad(p+Vector3(u,y0,-w*.36),p+Vector3(v,y1,-w*.36),p+Vector3(v,y1,w*.36),p+Vector3(u,y0,w*.36),["7a3f8c","d9862f"][i%2])
	_solid(p+Vector3.UP*h*.5,Vector3(w,h,w))

func _booth(p: Vector3,dye: String) -> void:
	for s: float in [-1,1]:
		for k: float in [-1,1]:
			art.rod(p+Vector3(s*2.05,-.1,k*1.0),p+Vector3(s*2.05,2.65+.35*float(k<0),k*1.0),.08,.07,CLAY,6)
			art.gem(p+Vector3(s*2.05,2.76+.35*float(k<0),k*1.0),Vector3.ONE*.13,GOLD,6)
	for i in 10:
		var x := -2.25+.45*i
		var a := p+Vector3(x,3.02,-1.15)
		var fall := Vector3(0,-.42,2.45)
		var hex := dye if i%2 else PALE
		art.quad(a,a+Vector3(.45,0,0),a+Vector3(.45,0,0)+fall,a+fall,hex)
		art.tri(a+fall,a+Vector3(.45,0,0)+fall,a+Vector3(.225,-.34,0)+fall,hex)
	art.box(p+Vector3(0,.46,.45),Vector3(4.0,.96,.90),"8a4a34")
	for i in 9:
		art.box(p+Vector3((i-4)*.44,.48,.92),Vector3(.26,.26,.06),TEAL if i%2 else GOLD,0,PI/4)
	art.box(p+Vector3(0,.98,.45),Vector3(4.2,.10,1.06),GOLD)
	_solid(p+Vector3(0,.5,.45),Vector3(4.2,1.05,1.05))

func _streets() -> void:
	_home(-14.8,-7.4,4.8,4.6,ROSE,0,true)
	_home(15.,-7.4,4.8,5.0,"f0dcc0",0,false)
	_home(14.6,3.6,4.9,4.2,"e9c6a8",-PI/2,true)
	_home(10.8,10.2,4.0,3.4,WHITE,-PI/2,false)
	_home(-11.,10.4,4.2,3.6,ROSE,0,true)
	_booth(Vector3(-10.0,0,-5.4),"c23a44")
	_booth(Vector3(10.0,0,-5.4),"5b3a8c")      # as lâmpadas ficam em desert_lamp.gd
	var c := Vector3(-10.,1.03,-4.95)
	for i in 3:
		Goods.jug(art,c+Vector3(-1.55+.52*i,0,-.05),.46+.08*(i%2),["2c8f9a","b84a3a","e2b45a"][i],[["f4ead6"],["1f5fa0"],["7a3f8c"]][i])
	Goods.grapes(art,c+Vector3(.15,0,.10),.26,.4,["6a2f86","8a45a8","54246e"])
	Goods.orange(art,c+Vector3(.62,.12,.16),.12,Basis.IDENTITY)
	Goods.orange(art,c+Vector3(.86,.12,.02),.12,Basis(Vector3.UP,1.))
	Goods.pomegranate(art,c+Vector3(1.22,.13,.12),.13,Basis.IDENTITY)
	Goods.pomegranate(art,c+Vector3(1.52,.13,.0),.13,Basis(Vector3.UP,2.))
	# fios de lanternas acesas de lado a lado da praça
	for spec: Array in [[Vector3(-12.6,4.4,-5.0),Vector3(-9.6,3.4,8.4)],[Vector3(12.7,4.4,-5.0),Vector3(9.2,3.2,8.4)]]:
		var prev: Vector3 = spec[0]
		for i in 12:
			var f := (i+1)/12.
			var next: Vector3 = (spec[0] as Vector3).lerp(spec[1],f)-Vector3.UP*1.1*sin(PI*f)
			art.rod(prev,next,.025,.025,CLAY,4)
			if i%2==0 and i<11:
				art.rod(next,next-Vector3.UP*.16,.015,.015,CLAY,4)
				art.gem(next-Vector3.UP*.34,Vector3(.15,.20,.15),[GLOW,"8fe8ff40","ff9ac040"][(i/2)%3],6)
			prev = next

func _tree(p: Vector3,h: float) -> void:
	var top := p
	for i in 6:
		var next := p+Vector3(sin(i*.5)*.22,h*(i+1)/6.,.10*i)
		art.rod(top,next,.17-.012*i,.15-.012*i,"a5714a" if i%2 else "8a5a3a",7)
		top = next
	for i in 11:
		var d := Vector3.RIGHT.rotated(Vector3.UP,i*2.4)
		var side := d.cross(Vector3.UP)
		var prev := top
		for k in range(1,7):
			var u := k/6.
			var next := top+d*2.0*u+Vector3.UP*(sin(u*PI)*.75-.62*u*u+(.35 if i%2 else 0.)*u)
			var w := .30*pow(sin(PI*clampf(u-.04,0.,1.)),.55)
			for s: float in [-1,1]:
				var o := side*s*w+d*.18-Vector3.UP*.16
				art.quad(prev,next,next+o,prev+o*.8,["3f9a6a","5cb36a","2c7d5c"][i%3])
			prev = next

func _garden() -> void:
	# canteiros em volta de um tapete de flores, com canais de água
	for s: float in [-1,1]:
		var mid := Vector3(s*2.1,0,13.2)
		art.box(mid+Vector3.UP*.18,Vector3(3.0,.40,2.6),ROSE)
		art.box(mid+Vector3.UP*.39,Vector3(2.7,.06,2.3),"5a3a2c")
		_solid(mid+Vector3.UP*.25,Vector3(3.0,.5,2.6))
		for i in 15:
			var o := mid+Vector3(-1.12+.56*(i%5),.42,-.80+.80*(i/5)+.1*sin(i*2.))
			_flower(o,.42+.10*sin(i*1.7),["f0589a","ffb52e","9a6be0","fff4e0","ff6a4a"][(i*2+int(s>0))%5],i)
		_tree(mid+Vector3(s*.2,.4,0),3.9)
	art.box(Vector3(0,.05,13.2),Vector3(.86,.12,4.2),BLUE)
	art.box(Vector3(0,.11,13.2),Vector3(.62,.04,4.0),WATER)
	# muralha baixa do lado sul, em pedaços, com torreões
	for i in 15:
		var t := deg_to_rad(40.+100.*i/14.)
		var p := Vector3(cos(t)*19.2,0,sin(t)*19.2)
		var yaw := PI/2-t
		var high := 2.0+.25*float(i%2)
		if i in [4,10]:      # brechas por onde a duna entrou
			art.box(p+Vector3.UP*.35,Vector3(1.6,.7,.7),CLAY,yaw,.12)
			continue
		art.box(p+Vector3.UP*high*.5,Vector3(2.46,high,.74),"ecd5b2" if i%2 else ROSE,yaw)
		art.box(p+Vector3.UP*high*.62-p.normalized()*.39,Vector3(2.46,.26,.06),BLUE,yaw)
		for k in 3:
			art.box(p+Basis(Vector3.UP,yaw)*Vector3((k-1)*.8,high+.2,0),Vector3(.46,.42,.70),WHITE,yaw)
		_solid(p+Vector3.UP*high*.5,Vector3(2.46,high,.8),yaw)

## Flor de verdade: haste, folhas, pétalas abertas em volta e miolo.
func _flower(p: Vector3,h: float,hex: String,i: int) -> void:
	var top := p+Vector3(sin(i*1.3)*.05,h,cos(i*1.7)*.05)
	art.rod(p,top,.018,.013,LEAF,4)
	for s: float in [-1,1]:
		var way := Vector3(cos(i+s),.5,sin(i+s))*.17
		var side := way.cross(Vector3.UP).normalized()*.045
		var o := p.lerp(top,.35+.1*s)
		art.tri(o,o+way*.55+side,o+way,LEAF)
		art.tri(o,o+way,o+way*.55-side,"5fae52")
	var n := 6+i%3
	for k in n:
		var t := TAU*k/n+i
		var d := Vector3(cos(t),.35,sin(t))*.15
		var side := Vector3(-sin(t),0,cos(t))*.055
		art.tri(top,top+d*.62+side,top+d,hex)
		art.tri(top,top+d,top+d*.62-side,Color(hex).lightened(.18).to_html(false))
	art.gem(top+Vector3.UP*.03,Vector3(.045,.035,.045),"ffd86a",6)

func _gate() -> void:
	# portão em ferradura, virado para o deserto (oeste)
	for s: float in [-1,1]:
		var p := Vector3(-19.2,0,1.+s*3.7)
		art.box(p+Vector3.UP*2.6,Vector3(2.0,5.6,2.0),WHITE)
		art.box(p+Vector3.UP*.3,Vector3(2.3,.8,2.3),CLAY)
		for y: float in [1.9,3.9]:
			art.box(p+Vector3.UP*y,Vector3(2.08,.42,2.08),BLUE)
			art.box(p+Vector3.UP*(y+.27),Vector3(2.14,.12,2.14),GOLD)
		art.box(p+Vector3.UP*5.42,Vector3(2.3,.24,2.3),GOLD)
		art.rod(p+Vector3.UP*5.5,p+Vector3.UP*6.1,.86,.86,WHITE,12)
		_onion(p+Vector3.UP*6.1,.95,1.9,TEAL,BLUE,12)
		_arch(p+Vector3(-1.05,2.2,0),.8,1.5,-PI/2,GLOW,GOLD,.11)
		_solid(p+Vector3.UP*2.6,Vector3(2.1,5.4,2.1))
	for i in 15:
		var t := PI*(i+.5)/15.
		var out := Vector3(0,sin(t)*(1.+.10*pow(sin(t),8.)),cos(t))
		var rot := Basis(Vector3.RIGHT,out.normalized(),Vector3.RIGHT.cross(out.normalized()))
		var p := Vector3(-19.2,3.3,1.)+out*2.62
		art.taper(p,Vector2(1.5,.56)*.7071,Vector2(1.5,.70)*.7071,.72,BLUE if i%2 else WHITE,4,PI/4,rot)
		art.taper(p+rot.y*.72,Vector2(1.66,.72)*.7071,Vector2(1.66,.76)*.7071,.14,GOLD,4,PI/4,rot)

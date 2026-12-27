extends RefCounted
## Modelos articulados de Azhar. A malha de cada peça é compartilhada entre exemplares.
const Art = preload("res://scripts/world/desert_mesh.gd")
const Low = preload("res://scripts/core/low_poly.gd")
const AnimeInk = preload("res://scripts/combat/anime_ink.gd")
const MobVisual = preload("res://scripts/enemies/mob_model_visual.gd")
const KINDS := ["sun_scarab","dune_scorpion","azhar_warden","dune_devourer","sun_mummy","glass_basilisk","bone_vulture","mirage_djinn"]
## Os da miragem têm arquivo próprio; carregado na hora porque ele também usa as peças daqui.
const MIRAGE := "res://scripts/enemies/mirage_beasts.gd"
const INK := "21182b"
const GOLD := "f5a435"
const PALE := "ffe8ac"
const TEAL := "18c7bd"
const LAPIS := "18426a"
const FIRE := "ff471b"
const RUST := "ab3e25"
const RED := "cf2933"
static var meshes := {}
static var hulls := {}

static func _piece(parent: Node3D, label: String, mat: Material, make: Callable) -> Node3D:
	if not meshes.has(label):
		var batch := Art.new()
		make.call(batch)
		var node := batch.finish(parent,label,mat)
		meshes[label] = node.mesh
		_ink(node,label)
		return node
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = meshes[label]
	node.material_override = mat
	parent.add_child(node)
	_ink(node,label)
	return node

## Contorno preto dos outros monstros. O casco soma as normais de cada canto, senão a linha abre nas quinas.
static func _ink(node: Node3D,label: String) -> void:
	if not hulls.has(label):
		var faces: PackedVector3Array = meshes[label].get_faces()
		var sum := {}
		for i in range(0,faces.size(),3):
			var flat := (faces[i+2]-faces[i]).cross(faces[i+1]-faces[i]).normalized()
			for k in 3:
				var seen: Dictionary = sum.get_or_add(faces[i+k].snapped(Vector3.ONE*.002),{})
				seen[flat.snapped(Vector3.ONE*.05)] = flat
		var normals := PackedVector3Array()
		for point: Vector3 in faces:
			var total := Vector3.ZERO
			for flat: Vector3 in sum[point.snapped(Vector3.ONE*.002)].values():
				total += flat
			normals.append(total.normalized() if total.length()>.01 else Vector3.UP)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = faces
		arrays[Mesh.ARRAY_NORMAL] = normals
		var hull := ArrayMesh.new()
		hull.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		hulls[label] = hull
	var line := MeshInstance3D.new()
	line.name = "InkHull"
	line.set_meta("ink_hull",true)
	line.mesh = hulls[label]
	line.material_override = MobVisual._flat_line()
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(line)

static func warm() -> void:
	if meshes.has("DjinnChest"):
		return
	var dummy := Node3D.new()
	for kind in KINDS:
		build(kind,dummy)
	dummy.free()

static func build(kind: String,parent: Node3D) -> Dictionary:
	var paint := Art.paint()
	paint.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
	paint.stencil_flags = BaseMaterial3D.STENCIL_FLAG_WRITE
	paint.stencil_reference = AnimeInk.MOB
	AnimeInk.ensure_inner_lines(parent)
	var frame := Low.group("Frame",parent)
	frame.scale = Vector3.ONE*float(BULK.get(kind,1.))
	var body := Low.group("Thorax",frame)
	var rig := {"body":body,"legs":[],"arms":[],"materials":[paint],"bar":1.7,"kind":kind,"clock":0.0}
	match kind:
		"sun_scarab":
			_scarab(rig,paint)
		"dune_scorpion":
			_scorpion(rig,paint)
		"azhar_warden":
			_guard(rig,paint)
		"sun_mummy":
			_mummy(rig,paint)
		"dune_devourer":
			_worm(rig,paint)
		_:
			load(MIRAGE).build(rig,paint)
	rig.bar *= float(BULK.get(kind,1.))
	body.set_meta("rest",body.position)
	return rig

const BULK := {"sun_scarab":1.14,"dune_scorpion":1.12,"azhar_warden":1.12,"sun_mummy":1.14,"dune_devourer":1.0,"glass_basilisk":1.12,"bone_vulture":1.10,"mirage_djinn":1.12}

# --- Peças comuns ------------------------------------------------------------------

## Perfil girado com raio diferente na largura e no fundo: (raio, altura).
static func _turn(a: Art,at: Vector3,line: Array,colors: Array,n := 10,deep := 1.,rot := Basis.IDENTITY) -> void:
	for k in line.size()-1:
		for i in n:
			var u := TAU*i/n
			var v := TAU*(i+1)/n
			var d := rot*Vector3(cos(u),0,sin(u)*deep)
			var e := rot*Vector3(cos(v),0,sin(v)*deep)
			var p: Vector2 = line[k]
			var q: Vector2 = line[k+1]
			var hex: Variant = colors[k%colors.size()]
			a.quad(at+d*p.x+rot.y*p.y,at+d*q.x+rot.y*q.y,at+e*q.x+rot.y*q.y,at+e*p.x+rot.y*p.y,hex[i%hex.size()] if hex is Array else hex)

## Placa curva de casca: arco de lado a lado, com quina no meio e beirada virada.
static func _plate(a: Art,at: Vector3,wide: float,high: float,long: float,hex: String,edge: String,n := 6) -> void:
	for i in n:
		var u := PI*i/n
		var v := PI*(i+1)/n
		var p := Vector3(-cos(u)*wide,sin(u)*high,0)
		var q := Vector3(-cos(v)*wide,sin(v)*high,0)
		var peak := .5+.5*sin((u+v)*.5)
		var back := Vector3(0,.0,long*(.55+.25*peak))
		var front := Vector3(0,0,-long*.5)
		a.quad(at+p*.93+front,at+q*.93+front,at+q+back*.72,at+p+back*.72,hex)
		a.quad(at+p+back*.72,at+q+back*.72,at+q*1.05+back,at+p*1.05+back,edge)

## Chifre, garra ou presa: curva por vários pontos, cor escura na raiz e clara na ponta.
static func _horn(a: Art,points: Array,thick: float,root: String,tip: String,n := 6) -> void:
	if points.size()>3:      # chifre grande: passa pelos pontos em curva, sem quina
		var soft := []
		for i in points.size()-1:
			var p: Vector3 = points[i]
			var q: Vector3 = points[i+1]
			soft.append(p)
			soft.append(p.cubic_interpolate(q,points[maxi(i-1,0)],points[mini(i+2,points.size()-1)],.5))
		soft.append(points[-1])
		points = soft
	var last := points.size()-1
	for i in last:
		var r0 := thick*pow(1.-float(i)/last,.75)
		var r1 := maxf(.004,thick*pow(1.-float(i+1)/last,.75))
		a.rod(points[i],points[i+1],r0,r1,Color(root).lerp(Color(tip),float(i)/maxf(1.,last-1)).to_html(false),n)

## Traço de nanquim ou de tatuagem por cima do corpo: grosso no meio, fino nas pontas.
static func _stroke(a: Art,points: Array,w: float,hex := INK) -> void:
	var soft := []
	for i in points.size()-1:
		soft.append(points[i])
		soft.append((points[i] as Vector3).cubic_interpolate(points[i+1],points[maxi(i-1,0)],points[mini(i+2,points.size()-1)],.5))
	soft.append(points[-1])
	var last := soft.size()-1
	for i in last:
		a.rod(soft[i],soft[i+1],maxf(.003,w*sin(PI*lerpf(.12,.92,float(i)/last))),maxf(.003,w*sin(PI*lerpf(.12,.92,float(i+1)/last))),hex,5)

## Olho de predador: órbita funda, íris em brasa caída para dentro, fenda no meio e sobrancelha de osso.
static func _glare(a: Art,at: Vector3,s: float,size: float,iris: String,hot: String,brow: String,tilt := .55) -> void:
	var rot := Basis(Vector3.BACK,s*tilt)
	var out := Vector3(s*.30,.45,-1.).normalized()
	a.gem(at,Vector3(size*1.55,size*1.05,size*.9),INK,8,rot)
	a.gem(at+out*size*.55,Vector3(size*1.22,size*.62,size*.62),iris,8,rot)
	a.gem(at+out*size*.95,Vector3(size*.66,size*.36,size*.36),hot,7,rot)
	a.gem(at+out*size*1.24,Vector3(size*.12,size*.42,size*.14),INK,5)
	var inner := at+rot*Vector3(-s*size*1.7,size*.50,-size*.9)
	var outer := at+rot*Vector3(s*size*1.7,size*1.25,size*.2)
	a.rod(inner,outer,size*.52,size*.36,brow,6)
	a.rod(outer,outer+rot*Vector3(s*size*1.3,size*1.1,size*.9),size*.36,.004,brow,5)

## Quanto o corpo está girando: cauda, capa e cabeça usam para chegar atrasadas.
static func _spin(rig: Dictionary,delta: float) -> float:
	var yaw: float = rig.body.get_parent().global_rotation.y
	var pace := clampf(wrapf(yaw-float(rig.get("yaw",yaw)),-PI,PI)/maxf(delta,.001),-6.,6.)
	rig.yaw = yaw
	rig.spin = lerpf(float(rig.get("spin",0.)),pace,1.-exp(-delta*7.))
	return float(rig.spin)

static func _go(node: Node3D,axis: String,to: float,ease: float) -> void:
	node.rotation[axis] = lerpf(node.rotation[axis],to,ease)

# --- Escaravelho e escorpião -------------------------------------------------------

static func _scarab(rig: Dictionary,mat: Material) -> void:
	var body: Node3D = rig.body
	body.position.y = .54
	_legs(rig,mat,3,.40,LAPIS,GOLD,INK)
	_piece(body,"Scarab",mat,func(a: Art) -> void:
		_turn(a,Vector3(0,-.10,.16),[Vector2(.10,-.20),Vector2(.58,-.12),Vector2(.70,.06),Vector2(.60,.20)],["1b1430","2a1f45",INK],14,1.28)
		# peitoral em escudo, com quina e friso
		_plate(a,Vector3(0,.02,-.50),.62,.44,.56,"1d5a86",GOLD,8)
		_plate(a,Vector3(0,.02,-.66),.52,.36,.30,"133f66","2a86a8",8)
		a.gem(Vector3(0,.0,-.70),Vector3(.50,.22,.26),INK,10)
		# cabeça em pá, dentada na frente
		for i in 7:
			var t := (i-3)/3.
			var root := Vector3(t*.40,.04+.10*(1.-t*t),-.92+.10*t*t)
			a.rod(root,root+Vector3(t*.12,-.05,-.30+.10*t*t),.105,.03,GOLD if i%2 else "d98a25",5)
		a.gem(Vector3(0,.10,-.90),Vector3(.38,.20,.24),"1d5a86",10)
		# chifre bifurcado que curva para trás
		var prev := Vector3(0,.22,-1.0)
		for p: Vector3 in [Vector3(0,.50,-1.20),Vector3(0,.80,-1.24),Vector3(0,1.02,-1.12)]:
			a.rod(prev,p,.13-.03*absf(p.y-.2),.10-.03*absf(p.y-.2),"e79a2e" if p.y<.9 else GOLD,7)
			prev = p
		for s: float in [-1,1]:
			a.rod(prev,prev+Vector3(.20*s,.22,.10),.065,.008,PALE,5)
			_glare(a,Vector3(.27*s,.22,-1.00),s,.088,"ff5a1c","ffe27a","0d2438")
			# antenas em leque
			for j in 3:
				var o := Vector3(s*.36,.08,-1.0)
				a.rod(o,o+Vector3(s*(.20+.05*j),.05+.05*j,-.20+.07*j),.022,.030,"c8742a",4)
			for j in 3:      # pelos da barriga
				a.rod(Vector3(s*.60,-.10,-.1+.3*j),Vector3(s*.72,-.26,-.06+.3*j),.03,.004,"8a4a24",3))
	for s: float in [-1,1]:
		var wing := _piece(body,"ScarabWing%d"%int(s),mat,func(a: Art) -> void:
			# élitro: meia casca com caneluras, mais clara em cima, beirada dourada
			const N := 5
			const K := 7
			for k in K:
				for i in N:
					var spot := func(r: int,c: int) -> Vector3:
						var v := float(r)/K
						var u := float(c)/N*PI*.52
						var w := sin(PI*clampf(v*.86+.14,0.,1.))
						return Vector3(s*sin(u)*.66*pow(w,.55),cos(u)*.50*pow(w,.6)-.02,1.30*v-.05)
					var hex: String = ["1b8f98","0b6a80","107a8c","094a66","08344e"][i]
					if k%3==2 and i<4:
						hex = "f0a63a"
					a.quad(spot.call(k,i),spot.call(k,i+1),spot.call(k+1,i+1),spot.call(k+1,i),hex)
			# costas em serra, com lascas e rachaduras acesas
			for j in 4:
				for i in 2:
					var v := (.22+.19*j)
					var u := (.42+.34*i)*PI*.52
					var w := sin(PI*clampf(v*.86+.14,0.,1.))
					var n := Vector3(s*sin(u),cos(u),0)
					var o := Vector3(s*sin(u)*.66*pow(w,.55),cos(u)*.50*pow(w,.6)-.02,1.30*v-.05)
					_horn(a,[o-n*.02,o+n*(.17-.02*j)+Vector3(0,0,.07),o+n*(.24-.02*j)+Vector3(0,0,.20)],.075-.008*j,"08344e" if i else "b9701f",PALE,5)
				var z := .14+.24*j
				a.rod(Vector3(s*.10,.485-.045*j*j*.5,z),Vector3(s*.22,.455-.045*j*j*.5,z+.10),.016,.004,"ff7a24",4)
			a.rod(Vector3(s*.015,.40,.02),Vector3(s*.015,.42,.62),.035,.035,GOLD,5)
			a.rod(Vector3(s*.015,.42,.62),Vector3(s*.015,.18,1.14),.035,.016,GOLD,5))
		wing.position = Vector3(0,.05,-.30)
		rig.arms.append(wing)
		var film := _piece(body,"ScarabFilm%d"%int(s),mat,func(a: Art) -> void:
			for i in 4:
				var p := Vector3(s*(.12+.16*i),0,.30+.24*i)
				a.tri(Vector3.ZERO,p,Vector3(s*(.36+.15*i),.01,.28+.20*i),["ffd98c","ffc261","f7a94a","ffe2a8"][i]))
		film.position = Vector3(s*.10,.24,-.10)
		film.visible = false
		rig.get_or_add("film",[]).append(film)
	# coroa de chifres, ombreiras em serra e rachaduras em brasa
	_piece(body,"ScarabFury",mat,func(a: Art) -> void:
		for s: float in [-1,1]:
			_horn(a,[Vector3(s*.40,.28,-.62),Vector3(s*.66,.52,-.82),Vector3(s*.70,.66,-1.16),Vector3(s*.52,.66,-1.44)],.125,"7a4a18",PALE,7)
			_horn(a,[Vector3(s*.52,.16,-.52),Vector3(s*.84,.28,-.60),Vector3(s*1.02,.30,-.86)],.095,"b9701f",PALE)
			for j in 4:
				var z := -.10+.28*j
				_horn(a,[Vector3(s*.62,.12-.02*j,z),Vector3(s*(.86-.05*j),.24,z+.08),Vector3(s*(.92-.07*j),.38,z+.22)],.075,"b9701f",PALE,5)
			for j in 3:      # brasa que escapa entre as placas do peito
				a.rod(Vector3(s*(.12+.16*j),.445-.06*j,-.50),Vector3(s*(.20+.16*j),.40-.07*j,-.72),.018,.010,"ff7a24",4)
				a.rod(Vector3(s*(.20+.16*j),.40-.07*j,-.72),Vector3(s*(.15+.17*j),.37-.07*j,-.84),.012,.004,"ffd45a",4))
	rig.jaws = []
	for s: float in [-1,1]:
		var jaw := _piece(body,"ScarabJaw%d"%int(s),mat,func(a: Art) -> void:
			_horn(a,[Vector3.ZERO,Vector3(s*.22,-.01,-.20),Vector3(s*.26,.0,-.46),Vector3(s*.12,.02,-.68),Vector3(-s*.06,.03,-.76)],.125,"1a1230","e8b45a",7)
			for j in 3:
				var o := Vector3(s*(.20-.03*j),.02,-.28-.14*j)
				a.rod(o,o+Vector3(-s*.15,.02,-.05),.045,.004,PALE,5))
		jaw.position = Vector3(s*.16,-.02,-1.04)
		rig.jaws.append(jaw)
	# disco solar aceso no dorso
	rig.sun = _piece(body,"ScarabSun",mat,func(a: Art) -> void:
		_turn(a,Vector3.ZERO,[Vector2(.23,0),Vector2(.24,.06),Vector2(.18,.09)],[GOLD,PALE],14)
		a.gem(Vector3(0,.07,0),Vector3(.17,.07,.17),"ff7a24",10)
		a.gem(Vector3(0,.11,0),Vector3(.10,.05,.10),"fff0a0",8))
	rig.sun.position = Vector3(0,.44,-.50)

static func _legs(rig: Dictionary,mat: Material,pairs: int,out: float,thigh: String,joint: String,shin: String) -> void:
	rig.shins = []
	for side: int in [-1,1]:
		for i in pairs:
			var s := float(side)
			var spread := float(i)/(pairs-1)-.5
			var leg := _piece(rig.body,"Leg_%d_%d_%d"%[pairs,side,i],mat,func(a: Art) -> void:
				var knee := Vector3(.56*s,.26,spread*.50)
				_turn(a,Vector3.ZERO,[Vector2(.05,-.08),Vector2(.15,0),Vector2(.05,.08)],[joint],6)
				a.rod(Vector3.ZERO,knee*.55,.10,.16,thigh,6)
				a.rod(knee*.55,knee,.16,.09,thigh,6)
				a.gem(knee,Vector3.ONE*.115,joint,6)
				a.gem(knee*.50+Vector3.UP*.03,Vector3(.24,.155,.165),thigh,7,Basis(Vector3.BACK,s*.43))
				for j in 3:
					a.rod(knee*(.35+.3*j)+Vector3.UP*.10,knee*(.38+.3*j)+Vector3(0,.33-.03*j,.07),.055,.004,joint,4))
			leg.position = Vector3(s*out,-.02,spread*1.22)
			var knee := Vector3(.56*s,.26,spread*.50)
			var shin_node := _piece(leg,"Shin_%d_%d_%d"%[pairs,side,i],mat,func(a: Art) -> void:
				var ankle := Vector3(s*.34,-.56,spread*.42)
				a.rod(Vector3.ZERO,ankle,.10,.055,shin,6)
				for j in 3:
					var at := ankle*(.25+.24*j)
					a.rod(at,at+Vector3(s*.13,.03,0),.035,.004,joint,4)
				a.gem(ankle,Vector3.ONE*.065,joint,5)
				a.rod(ankle,ankle+Vector3(s*.10,-.20,-.05),.055,.008,joint,5))
			shin_node.position = knee
			rig.legs.append([leg,PI*(i+int(side==1)),s])
			rig.shins.append(shin_node)

static func _scorpion(rig: Dictionary,mat: Material) -> void:
	var body: Node3D = rig.body
	body.position.y = .56
	rig.bar = 2.68
	_legs(rig,mat,4,.36,"8e2f24","f0a33c",INK)
	_piece(body,"Scorpion",mat,func(a: Art) -> void:
		_turn(a,Vector3(0,-.06,.08),[Vector2(.12,-.17),Vector2(.44,-.10),Vector2(.54,.03),Vector2(.40,.12)],["e8a86a","c9803f","7a261f"],12,1.75)
		for i in 7:      # placas que se cobrem, estreitando para a cauda
			var t := i/6.
			_plate(a,Vector3(0,.0,-.44+.225*i),.62-.26*t*t-.05*float(i==0),.36-.10*t,.27,["b8401f","a03320"][i%2],"f0a33c",8)
			if i>0:
				a.rod(Vector3(0,.34-.10*t,-.40+.225*i),Vector3(0,.50-.12*t,-.30+.225*i),.06,.006,PALE,4)
		# couraça da cabeça, com quilha e oito olhos
		_plate(a,Vector3(0,-.02,-.72),.56,.40,.44,"8a2a20","ffb84a",8)
		a.gem(Vector3(0,.10,-.94),Vector3(.44,.24,.24),"6e2020",10)
		for s: float in [-1,1]:
			_glare(a,Vector3(.155*s,.27,-1.07),s,.098,"a8f02c","f8ffb0","3d0f14")
			for j in 3:
				a.gem(Vector3(s*(.24+.07*j),.24-.045*j,-1.10+.05*j),Vector3(.045,.045,.04),"c6ff4e",6)
			# quelíceras
			a.rod(Vector3(.13*s,.0,-1.04),Vector3(.16*s,-.06,-1.26),.10,.085,"c25a2a",6)
			a.rod(Vector3(.16*s,-.06,-1.26),Vector3(.04*s,-.16,-1.38),.07,.008,PALE,5))
	# crista de chifres, lâminas de lado e peçonha acesa entre as placas
	_piece(body,"ScorpionFury",mat,func(a: Art) -> void:
		for s: float in [-1,1]:
			_horn(a,[Vector3(s*.30,.32,-.74),Vector3(s*.46,.56,-.72),Vector3(s*.50,.74,-.92),Vector3(s*.40,.80,-1.16)],.12,"4a1218",PALE,7)
			_horn(a,[Vector3(s*.48,.16,-.72),Vector3(s*.74,.30,-.72),Vector3(s*.88,.34,-.94)],.10,"6e2020",PALE)
			for j in 6:
				var t := j/5.
				var z := -.42+.24*j
				_horn(a,[Vector3(s*(.56-.22*t*t),.10,z),Vector3(s*(.78-.24*t*t),.22,z+.10),Vector3(s*(.84-.26*t*t),.36,z+.26)],.075,"c8481f",PALE,5)
				a.gem(Vector3(s*(.30-.10*t),.30-.08*t,z+.02),Vector3(.075,.05,.055),"b8f03a",7)
				a.gem(Vector3(s*(.30-.10*t),.335-.08*t,z+.02),Vector3(.035,.03,.03),"f6ffb8",5)
			for j in 2:      # palpos com gancho em volta da boca
				_horn(a,[Vector3(s*(.24+.10*j),-.02,-1.02),Vector3(s*(.34+.10*j),-.10,-1.24),Vector3(s*(.24+.09*j),-.20,-1.40)],.07,"7a2320",PALE,5)
		for i in 4:
			_horn(a,[Vector3(0,.32-.02*i,-.62+.27*i),Vector3(0,.60-.05*i,-.56+.27*i),Vector3(0,.72-.06*i,-.36+.27*i)],.095,"6e2020",PALE,6))
	# cauda em corrente: cada gomo puxa o seguinte
	rig.tail = []
	var anchor := body
	var joint := Vector3(0,.06,1.02)
	for i in 6:
		var gomo := _piece(anchor,"Sting%d"%i,mat,func(a: Art) -> void:
			var r := .215-.014*i
			var h := .37
			_turn(a,Vector3.ZERO,[Vector2(r*.62,-.03),Vector2(r,h*.28),Vector2(r*1.06,h*.70),Vector2(r*.70,h+.02)],["5c1a1c","b8401f","d9632a"],8)
			for s: float in [-1,1]:
				a.rod(Vector3(r*.7*s,h*.62,r*.55),Vector3(r*1.35*s,h*1.05,r*1.45),.065,.005,"ffb84a",5)
				a.gem(Vector3(r*.86*s,h*.45,-r*.35),Vector3(.05,.085,.05),"b8f03a",6)
			_horn(a,[Vector3(0,h*.5,r*.8),Vector3(0,h*.75,r*1.7),Vector3(0,h*1.25,r*2.1)],.075,"6e2020",PALE,5))
		gomo.position = joint
		joint = Vector3(0,.37,0)
		anchor = gomo
		rig.tail.append(gomo)
	var bulb := _piece(anchor,"Telson",mat,func(a: Art) -> void:
		_turn(a,Vector3.ZERO,[Vector2(.08,-.02),Vector2(.23,.13),Vector2(.26,.28),Vector2(.14,.44),Vector2(.05,.50)],["7a2320","9cc22e","c6e83c","7a2320"],9)
		for i in 5:      # veias acesas
			var t := TAU*i/5
			a.rod(Vector3(cos(t)*.24,.12,sin(t)*.24),Vector3(cos(t+.4)*.20,.38,sin(t+.4)*.20),.022,.014,"f2ff9a",4)
		a.rod(Vector3(0,.42,0),Vector3(0,.66,-.12),.11,.065,INK,7)
		a.rod(Vector3(0,.66,-.12),Vector3(0,.82,-.36),.065,.006,"f2ff9a",6))
	bulb.position = joint
	rig.tail.append(bulb)
	rig.fingers = []
	for s: float in [-1,1]:
		var arm := _piece(body,"PincerArm%d"%int(s),mat,func(a: Art) -> void:
			var elbow := Vector3(s*.52,.10,-.22)
			a.rod(Vector3.ZERO,elbow,.13,.16,"8e2f24",7)
			a.gem(elbow,Vector3.ONE*.17,"f0a33c",7)
			a.rod(elbow,Vector3(s*.50,.06,-.62),.15,.12,"a03320",7))
		arm.position = Vector3(s*.40,.04,-.62)
		rig.arms.append(arm)
		var palm := _piece(arm,"Pincer%d"%int(s),mat,func(a: Art) -> void:
			var rot := Basis(Vector3.RIGHT,-PI*.5)
			_turn(a,Vector3.ZERO,[Vector2(.09,0),Vector2(.27,.16),Vector2(.34,.38),Vector2(.27,.60),Vector2(.10,.70)],["7a2320","c8481f","e2632a","b8401f"],9,.72,rot)
			a.rod(Vector3(s*.15,0,-.52),Vector3(s*.22,.03,-.96),.15,.085,"b8401f",7)
			a.rod(Vector3(s*.22,.03,-.96),Vector3(s*.03,.03,-1.24),.085,.006,PALE,6)
			for j in 3:
				a.rod(Vector3(s*.13,.02,-.66-.13*j),Vector3(s*.03,.02,-.69-.13*j),.035,.004,PALE,4)
				a.rod(Vector3(s*.25,.10,-.20-.16*j),Vector3(s*.38,.20,-.22-.16*j),.045,.005,"ffb84a",4))
		palm.position = Vector3(s*.50,.06,-.62)
		palm.scale = Vector3.ONE*(1.34 if s>0 else 1.16)      # uma garra de esmagar, outra de cortar
		_piece(palm,"PincerSaw%d"%int(s),mat,func(a: Art) -> void:
			_plate(a,Vector3(0,.04,-.34),.33,.24,.42,"5c1a1c","ffb84a",7)
			for j in 3:
				_horn(a,[Vector3(0,.24,-.18-.17*j),Vector3(0,.40,-.16-.17*j),Vector3(0,.47,-.05-.17*j)],.065,"c8481f",PALE,5)
			for j in 5:
				a.rod(Vector3(s*(.17-.02*j),.03,-.58-.11*j),Vector3(s*(-.01-.015*j),.03,-.61-.11*j),.048,.004,"fff0c8",5)
			_horn(a,[Vector3(s*.28,.02,-.52),Vector3(s*.46,.04,-.68),Vector3(s*.46,.06,-.90)],.08,"b8401f",PALE,6))
		var finger := _piece(palm,"Finger%d"%int(s),mat,func(a: Art) -> void:
			a.rod(Vector3.ZERO,Vector3(-s*.05,.02,-.38),.115,.075,"f0a33c",6)
			a.rod(Vector3(-s*.05,.02,-.38),Vector3(s*.12,.03,-.64),.075,.006,PALE,6)
			for j in 2:
				a.rod(Vector3(-s*.02,.02,-.16-.14*j),Vector3(s*.08,.02,-.19-.14*j),.03,.004,PALE,4))
		finger.position = Vector3(-s*.14,0,-.52)
		rig.fingers.append(finger)

# --- Vigia de Azhar ----------------------------------------------------------------

static func _guard(rig: Dictionary,mat: Material) -> void:
	var body: Node3D = rig.body
	body.position.y = 1.22
	rig.bar = 3.78
	_piece(body,"WardenHips",mat,func(a: Art) -> void:
		_turn(a,Vector3(0,-.22,0),[Vector2(.10,-.10),Vector2(.31,.0),Vector2(.34,.14),Vector2(.27,.30)],[INK,"241c36","2e2446"],10,.78)
		_turn(a,Vector3(0,-.04,0),[Vector2(.36,0),Vector2(.38,.06),Vector2(.36,.13)],[GOLD,"d98a25"],14,.80)
		a.gem(Vector3(0,.02,-.30),Vector3(.12,.13,.05),TEAL,6)
		# saiote em pregas
		for i in 18:
			var u := TAU*i/18
			var v := TAU*(i+1)/18
			var p := Vector3(cos(u),0,sin(u)*.8)
			var q := Vector3(cos(v),0,sin(v)*.8)
			a.quad(p*.35-Vector3.UP*.03,q*.35-Vector3.UP*.03,q*(.50 if i%2 else .46)-Vector3.UP*.50,p*(.46 if i%2 else .50)-Vector3.UP*.50,["fff0c8","e8c98c",LAPIS][i%3])
		for s: float in [-1,1]:
			a.quad(Vector3(s*.02,-.02,-.33),Vector3(s*.15,-.02,-.31),Vector3(s*.17,-.70,-.44),Vector3(s*.02,-.78,-.46),RED)
			a.quad(Vector3(s*.02,-.62,-.448),Vector3(s*.165,-.56,-.435),Vector3(s*.17,-.64,-.445),Vector3(s*.02,-.72,-.462),GOLD))
	var chest := _piece(body,"WardenChest",mat,func(a: Art) -> void:
		_turn(a,Vector3.ZERO,[Vector2(.25,0),Vector2(.30,.16),Vector2(.44,.38),Vector2(.50,.58),Vector2(.40,.74),Vector2(.17,.84)],["2e2446","2a2040","332850","2a2040",INK],12,.66)
		for s: float in [-1,1]:      # peitoral e abdome marcados
			a.gem(Vector3(.19*s,.50,-.25),Vector3(.21,.15,.12),"3d3060",8)
			for j in 3:
				a.gem(Vector3(.085*s,.28-.105*j,-.205+.012*j),Vector3(.075,.05,.05),"3d3060",6)
			a.gem(Vector3(.56*s,.62,0),Vector3(.21,.17,.23),GOLD,9)
			a.gem(Vector3(.58*s,.70,0),Vector3(.15,.13,.18),LAPIS,8)
			a.rod(Vector3(.62*s,.76,0),Vector3(.80*s,1.0,.04),.065,.006,GOLD,5)
		# colar largo de contas
		for k in 4:
			for i in 16:
				var u := TAU*i/16
				var v := TAU*(i+1)/16
				var r0 := .20+.085*k
				var r1 := r0+.08
				var y0 := .83-.055*k
				var y1 := y0-.055
				a.quad(Vector3(cos(u)*r0,y0,sin(u)*r0*.75-.02),Vector3(cos(v)*r0,y0,sin(v)*r0*.75-.02),Vector3(cos(v)*r1,y1,sin(v)*r1*.75-.02),Vector3(cos(u)*r1,y1,sin(u)*r1*.75-.02),[GOLD,TEAL if i%2 else LAPIS,GOLD,RED if i%2 else GOLD][k]))
	chest.position.y = .10
	rig.chest = chest
	var head := _piece(chest,"WardenHead",mat,func(a: Art) -> void:
		a.rod(Vector3(0,-.10,.02),Vector3(0,.12,-.02),.15,.13,INK,8)
		a.gem(Vector3(0,.26,-.02),Vector3(.21,.22,.25),"241c36",10)
		a.rod(Vector3(0,.21,-.16),Vector3(0,.13,-.60),.145,.070,"2e2446",8)      # focinho comprido
		a.gem(Vector3(0,.155,-.61),Vector3(.055,.045,.05),"0d0a14",6)
		a.rod(Vector3(0,.28,-.17),Vector3(0,.20,-.55),.040,.022,GOLD,5)
		for s: float in [-1,1]:
			a.rod(Vector3(.12*s,.40,.02),Vector3(.20*s,.86,.06),.115,.010,"241c36",6)
			a.rod(Vector3(.125*s,.44,-.055),Vector3(.19*s,.76,.0),.055,.006,"d9742e",5)
			_glare(a,Vector3(.115*s,.295,-.215),s,.056,"ff4a1c","fff0a0","130e1e",.48)
			_horn(a,[Vector3(.075*s,.13,-.52),Vector3(.085*s,.02,-.56),Vector3(.070*s,-.07,-.55)],.030,PALE,"fffdf0",5)
			for j in 4:
				a.rod(Vector3(.082*s,.115,-.46+.07*j),Vector3(.086*s,.055,-.47+.07*j),.017,.003,PALE,4)
			_horn(a,[Vector3(.17*s,.38,-.02),Vector3(.34*s,.52,-.06),Vector3(.40*s,.74,-.20),Vector3(.32*s,.92,-.32)],.065,"8f5f22","ffe9a8",6)
			for j in 3:      # focinho franzido
				a.rod(Vector3(.03*s,.225-.012*j,-.30-.09*j),Vector3(.115*s,.175-.012*j,-.27-.09*j),.018,.010,"4a3a70",4)
			a.rod(Vector3(.17*s,.28,-.19),Vector3(.21*s,.17,-.12),.020,.008,GOLD,4)
			for i in 6:      # panos do toucado, listrados
				a.box(Vector3(s*(.205+.022*i),.30-.105*i,.06),Vector3(.10,.108,.34-.02*i),LAPIS if i%2 else GOLD,0,.10*s)
		_turn(a,Vector3(0,.36,.0),[Vector2(.23,0),Vector2(.24,.05),Vector2(.17,.11)],[GOLD,"d98a25"],12)
		a.rod(Vector3(0,.42,-.21),Vector3(0,.60,-.27),.035,.045,GOLD,6)
		a.gem(Vector3(0,.62,-.28),Vector3(.055,.06,.05),TEAL,6))
	head.position = Vector3(0,.86,-.02)
	rig.head = head
	rig.jaw = _piece(head,"WardenJaw",mat,func(a: Art) -> void:
		a.rod(Vector3.ZERO,Vector3(0,-.045,-.36),.095,.055,"1a1428",7)
		a.gem(Vector3(0,.030,-.18),Vector3(.062,.022,.18),"b8323a",7)
		for s: float in [-1,1]:
			_horn(a,[Vector3(.052*s,-.02,-.33),Vector3(.066*s,.07,-.36),Vector3(.055*s,.13,-.35)],.024,PALE,"fffdf0",5)
			for j in 4:
				a.rod(Vector3(.066*s,.005,-.08-.06*j),Vector3(.070*s,.060,-.085-.06*j),.015,.003,PALE,4)
			a.rod(Vector3(.075*s,-.05,-.08),Vector3(.11*s,-.15,.0),.035,.004,"4a3a70",4))
	rig.jaw.position = Vector3(0,.12,-.16)
	# ombros de guerra, músculo, correntes e brasa no peito
	_piece(chest,"WardenFury",mat,func(a: Art) -> void:
		for s: float in [-1,1]:
			for j in 3:
				var o := Vector3(s*(.44+.13*j),.80-.07*j,.02)
				_horn(a,[o,o+Vector3(s*(.08+.05*j),.24-.02*j,.02),o+Vector3(s*(.05+.09*j),.48-.06*j,-.08)],.095,"8f5f22",PALE,6)
			_plate(a,Vector3(s*.58,.56,.02),.27,.25,.40,"0d2f52",GOLD,8)
			a.gem(Vector3(s*.30,.72,.06),Vector3(.20,.12,.18),"3d3060",8)
			a.gem(Vector3(s*.40,.34,.02),Vector3(.12,.22,.20),"332850",8)
			a.rod(Vector3(s*.10,.44,-.345),Vector3(s*.22,.30,-.300),.014,.006,"ff7a24",4)
			a.rod(Vector3(s*.10,.44,-.345),Vector3(s*.26,.52,-.335),.014,.005,"ff7a24",4)
		a.gem(Vector3(0,.44,-.345),Vector3(.095,.115,.05),INK,8)
		a.gem(Vector3(0,.44,-.375),Vector3(.066,.085,.04),"ff5a1c",8)
		a.gem(Vector3(0,.44,-.402),Vector3(.030,.045,.02),"fff0a0",6)
		for i in 10:     # corrente atravessada no tronco
			var f := i/9.
			var at := Vector3(lerpf(-.42,.36,f),lerpf(.62,.06,f),-.30-.075*sin(f*PI))
			a.gem(at,Vector3(.052,.034,.026),"c9c2b0" if i%2 else "8f8878",6,Basis(Vector3.BACK,-.62+(PI*.5 if i%2 else 0.)))
		for i in 5:      # crina em lâminas
			_horn(a,[Vector3(0,.86-.14*i,.24),Vector3(0,.98-.14*i,.44),Vector3(0,.90-.14*i,.62)],.075,"241c36","e0632c",5))
	_piece(body,"WardenBelt",mat,func(a: Art) -> void:
		for s: float in [-1,1]:      # caveiras de quem tentou passar
			var c := Vector3(.25*s,-.12,-.27)
			a.gem(c,Vector3(.085,.090,.085),"ecd6a4",8)
			a.gem(c+Vector3(0,-.075,-.02),Vector3(.050,.040,.050),"d8b98a",6)
			for e: float in [-1,1]:
				a.gem(c+Vector3(e*.034,.0,-.070),Vector3(.024,.026,.024),INK,6))
	rig.knees = []
	for s: float in [-1,1]:
		var leg := _piece(body,"WardenThigh",mat,func(a: Art) -> void:
			a.rod(Vector3.ZERO,Vector3(0,-.46,-.10),.205,.125,"2e2446",9)
			a.gem(Vector3(s*.04,-.20,-.10),Vector3(.15,.22,.14),"3d3060",8)
			_horn(a,[Vector3(0,-.42,-.22),Vector3(0,-.34,-.36),Vector3(0,-.18,-.42)],.07,"8f5f22",PALE,5)
			_turn(a,Vector3(0,-.46,-.10),[Vector2(.12,-.07),Vector2(.15,0),Vector2(.11,.08)],[GOLD,"d98a25"],8))
		leg.position = Vector3(.20*s,-.20,0)
		rig.legs.append([leg,PI if s>0 else 0.,s])
		var knee := _piece(leg,"WardenShin",mat,func(a: Art) -> void:
			# pata de chacal: canela para trás, jarrete e pé comprido
			a.rod(Vector3.ZERO,Vector3(0,-.27,.17),.150,.095,"2e2446",8)
			a.gem(Vector3(0,-.11,.10),Vector3(.12,.16,.11),"3d3060",7)
			a.rod(Vector3(0,-.27,.17),Vector3(0,-.48,.02),.095,.085,"241c36",7)
			a.rod(Vector3(0,-.24,.155),Vector3(0,-.36,.105),.122,.112,GOLD,8)
			a.gem(Vector3(0,-.51,-.08),Vector3(.155,.075,.22),"241c36",8)
			for j in 3:
				a.rod(Vector3((j-1)*.085,-.51,-.22),Vector3((j-1)*.105,-.555,-.40),.045,.005,PALE,5))
		knee.position = Vector3(0,-.46,-.10)
		rig.knees.append(knee)
		var arm := _piece(chest,"WardenUpper%d"%int(s),mat,func(a: Art) -> void:
			a.rod(Vector3.ZERO,Vector3(s*.10,-.42,.02),.165,.115,"332850",9)
			a.gem(Vector3(s*.05,-.17,-.06),Vector3(.13,.17,.13),"3d3060",8)
			a.rod(Vector3(s*.055,-.22,.01),Vector3(s*.075,-.30,.015),.135,.130,GOLD,9))
		arm.position = Vector3(s*.54,.56,0)
		rig.arms.append(arm)
		var fore := _piece(arm,"WardenFore%d"%int(s),mat,func(a: Art) -> void:
			var hand := Vector3(0,-.18,-.36)
			a.rod(Vector3.ZERO,hand,.105,.080,"2e2446",8)
			a.rod(hand*.45,hand*.85,.125,.105,GOLD,8)
			a.gem(hand,Vector3(.095,.10,.10),INK,7)
			if s>0:
				# lança de lâmina curva com o olho do sol
				a.rod(hand-Vector3.UP*1.05,hand+Vector3.UP*1.35,.040,.040,WOOD,7)
				for y: float in [-.95,-.2,.35,1.2]:
					a.rod(hand+Vector3.UP*y,hand+Vector3.UP*(y+.10),.058,.058,GOLD,7)
				_turn(a,hand+Vector3.UP*1.42,[Vector2(.06,-.08),Vector2(.17,.02),Vector2(.06,.12)],[GOLD,PALE],9,.5)
				a.gem(hand+Vector3(0,1.44,-.0),Vector3(.075,.075,.10),FIRE,7)
				var edge := [Vector2(.0,1.52),Vector2(-.16,1.72),Vector2(-.22,1.98),Vector2(-.12,2.26),Vector2(.14,2.46)]
				var spine := [Vector2(.05,1.52),Vector2(.0,1.74),Vector2(-.03,1.98),Vector2(.03,2.20),Vector2(.14,2.46)]
				for i in 4:
					for x: float in [-1,1]:
						var p := func(v: Vector2,w: float) -> Vector3: return hand+Vector3(w*x,v.y,v.x)
						a.quad(p.call(edge[i],0.),p.call(edge[i+1],0.),p.call(spine[i+1],.030*(1.-.33*i)),p.call(spine[i],.035),"d9fff6" if x>0 else "8fd8d0")
						a.quad(p.call(spine[i],.035),p.call(spine[i+1],.030*(1.-.33*i)),p.call(spine[i+1]+Vector2(.05,0),0.),p.call(spine[i]+Vector2(.05,0),0.),GOLD)
			else:
				# escudo de asa: bossa, friso e penas em relevo
				var rot := Basis(Vector3.RIGHT,-PI*.5)
				var c := hand+Vector3(-.02,.02,-.10)
				_turn(a,c,[Vector2(.56,-.03),Vector2(.60,.03),Vector2(.52,.08),Vector2(.30,.12),Vector2(.17,.14)],["a8641f",GOLD,[LAPIS,"1f5a88"],[TEAL,"0f8f92"]],16,1.32,rot)
				_turn(a,c,[Vector2(.19,.13),Vector2(.15,.22),Vector2(0,.26)],[GOLD,PALE],10,1.,rot)
				for i in 10:     # lâminas em volta do escudo
					var g := TAU*i/10
					var o := c+Vector3(cos(g)*.60,sin(g)*.79,-.02)
					a.rod(o,o+Vector3(cos(g)*.20,sin(g)*.22,-.05),.060,.005,PALE,5)
				a.rod(c+Vector3(0,0,-.20),c+Vector3(0,0,-.52),.10,.006,PALE,7)
				for i in 8:
					var t := TAU*(i+.5)/8
					var d := Vector3(cos(t)*.44,sin(t)*.58,-.10)
					a.gem(c+d,Vector3(.05,.05,.035),PALE,6))
		fore.position = Vector3(s*.10,-.42,.02)
		rig.get_or_add("elbows",[]).append(fore)
	# capa em tiras presas nos ombros
	rig.cape = []
	for c in 3:
		var chain := []
		var anchor := Low.group("Cape%d"%c,chest,Vector3((c-1)*.27,.66,.24))
		for i in 4:
			var strip := _piece(anchor,"CapeStrip%d_%d"%[c,i],mat,func(a: Art) -> void:
				var w := .145+.012*i
				var end := .36 if i<3 else .22
				a.quad(Vector3(-w,0,0),Vector3(w,0,0),Vector3(w*1.08,-end,0),Vector3(-w*1.08,-end,0),"a3242c" if i%2 else RED)
				a.quad(Vector3(-w*1.0,-end+.05,-.006),Vector3(w*1.0,-end+.05,-.006),Vector3(w*1.08,-end,-.006),Vector3(-w*1.08,-end,-.006),GOLD)
				if i==3:
					a.tri(Vector3(-w*1.08,-end,0),Vector3(w*1.08,-end,0),Vector3(w*.2*(c-1),-end-.18,0),"a3242c"))
			strip.position.y = -.36 if i else 0.
			anchor = strip
			chain.append(strip)
		rig.cape.append(chain)

const WOOD := "77372b"

# --- Múmia do Sol ------------------------------------------------------------------

const LINEN := ["bfa06c","e2c98f","c9a873","efdcab","9c7a4c"]
const FLESH := "4a2f27"

## Faixas inclinadas que não fecham: entre uma e outra aparece a carne seca.
static func _bind(a: Art,from: Vector3,to: Vector3,r0: float,r1: float,count: int,gap := .30,flat := 1.) -> void:
	var way := to-from
	var base := Basis(Quaternion(Vector3.UP,way.normalized()))
	for i in count:
		var v := (i+.5)/count
		var tilt := base*Basis(Vector3(cos(i*2.3),0,sin(i*2.3)),.20+.10*sin(i*1.9))
		var r := lerpf(r0,r1,v)*(1.03+.05*sin(i*4.1))
		var h := way.length()/count*(1.-gap)*(1.+.25*sin(i*2.7))
		var hex: String = LINEN[(i*3)%5]
		_turn(a,from+way*v,[Vector2(r*.94,-h*.5),Vector2(r*1.04,-h*.32),Vector2(r*1.05,h*.30),Vector2(r*.95,h*.5)],["8a6b42",hex,"8a6b42"],9,flat,tilt)

static func _mummy(rig: Dictionary,mat: Material) -> void:
	var body: Node3D = rig.body
	body.position.y = 1.02
	rig.bar = 2.78
	_piece(body,"MummyHips",mat,func(a: Art) -> void:
		_turn(a,Vector3.ZERO,[Vector2(.10,-.14),Vector2(.20,-.05),Vector2(.19,.08),Vector2(.115,.20)],[FLESH,"5a3a2e",FLESH],9,.74)
		_bind(a,Vector3(0,-.10,0),Vector3(0,.12,0),.205,.18,3,.15,.78)
		_turn(a,Vector3(0,.02,0),[Vector2(.215,-.035),Vector2(.235,0),Vector2(.215,.035)],["8f5f22",GOLD],12,.80)
		a.gem(Vector3(0,.02,-.19),Vector3(.075,.085,.03),"1f8f88",6)
		# saiote rasgado em tiras desiguais
		for i in 13:
			var u := TAU*i/13
			var v := TAU*(i+.92)/13
			var long: float = [.52,.36,.61,.28,.47][i%5]
			var p := Vector3(cos(u),0,sin(u)*.8)
			var q := Vector3(cos(v),0,sin(v)*.8)
			var hex: String = [LINEN[2],"3b5a7a",LINEN[0],"8c3a30",LINEN[1]][i%5]
			a.quad(p*.20,q*.20,q*(.24+.16*long)-Vector3.UP*long*.8,p*(.24+.16*long)-Vector3.UP*long,hex)
			a.tri(p*(.24+.16*long)-Vector3.UP*long,q*(.24+.16*long)-Vector3.UP*long*.8,(p+q)*.5*(.25+.16*long)-Vector3.UP*(long+.13),hex))
	var chest := _piece(body,"MummyChest",mat,func(a: Art) -> void:
		# tronco seco, cintura sumida, costelas de fora do lado aberto
		_turn(a,Vector3.ZERO,[Vector2(.10,-.02),Vector2(.115,.12),Vector2(.185,.30),Vector2(.225,.46),Vector2(.15,.60),Vector2(.07,.66)],[FLESH,FLESH,"3a231f",FLESH,"5a3a2e"],10,.70)
		for j in 5:
			var y := .24+.058*j
			var w := .165+.055*sin(PI*(j+1)/6.)
			var prev := Vector3(-w*.98,y+.03,.05)
			for k in 4:
				var t := lerpf(PI*1.02,PI*1.50,(k+1)/4.)
				var next := Vector3(cos(t)*w*1.06,y+.02-.03*(k+1)/4.,sin(t)*w*.80)
				a.rod(prev,next,.021,.018,"d8b98a",5)
				prev = next
		a.rod(Vector3(0,.22,-.135),Vector3(0,.50,-.150),.024,.030,"d8b98a",5)
		a.gem(Vector3(-.045,.37,-.09),Vector3(.065,.085,.06),"ff9a2c",7)          # brasa do sol no peito
		a.gem(Vector3(-.045,.37,-.115),Vector3(.036,.05,.045),"fff0a0",6)
		# enfaixado só do lado direito e em diagonal
		for j in 4:
			var y := .10+.125*j
			_turn(a,Vector3(.035,y,0),[Vector2(.145+.03*j,-.030),Vector2(.158+.03*j,-.018),Vector2(.158+.03*j,.018),Vector2(.145+.03*j,.030)],["8a6b42",LINEN[(j*2)%5],"8a6b42"],10,.74,Basis(Vector3.BACK,.42-.05*j))
		_bind(a,Vector3(.02,.50,0),Vector3(0,.60,0),.235,.17,2,.1,.72)
		# colar funerário quebrado
		for i in 9:
			var u := PI*(1.08+.84*i/9.)
			var v := PI*(1.08+.84*(i+.86)/9.)
			var drop := .05*float(i in [2,6])
			a.quad(Vector3(cos(u)*.16,.60,sin(u)*.13),Vector3(cos(v)*.16,.60,sin(v)*.13),Vector3(cos(v)*.265,.49-drop,sin(v)*.21-.02),Vector3(cos(u)*.265,.49-drop,sin(u)*.21-.02),["d2912f","1f8f88","d2912f","24527c"][i%4]))
	chest.position = Vector3(0,.17,.01)
	rig.chest = chest
	var face := _piece(chest,"MummyHead",mat,func(a: Art) -> void:
		a.rod(Vector3(0,-.10,.03),Vector3(0,.08,0),.062,.070,"5a3a2e",7)
		# caveira ressecada: testa, malares, órbitas fundas, nariz sem carne
		a.gem(Vector3(0,.235,.02),Vector3(.150,.165,.175),"6b4836",10)
		a.gem(Vector3(0,.150,-.085),Vector3(.105,.085,.080),"6b4836",8)
		for s: float in [-1,1]:
			a.gem(Vector3(s*.060,.225,-.135),Vector3(.047,.045,.045),"140b10",8)
			a.gem(Vector3(s*.100,.165,-.115),Vector3(.045,.030,.045),"8a6248",6)
			a.rod(Vector3(s*.015,.270,-.160),Vector3(s*.105,.285,-.130),.020,.015,"8a6248",5)
		for s: float in [-1,1]:
			_glare(a,Vector3(s*.064,.222,-.142),s,.036,"ff7a1c","fff6c0","3a231f",.50)
		a.tri(Vector3(-.018,.155,-.168),Vector3(.018,.155,-.168),Vector3(0,.200,-.176),"140b10")
		for i in 6:
			a.rod(Vector3((i-2.5)*.024,.112,-.150+.006*absf(i-2.5)),Vector3((i-2.5)*.024,.078,-.152+.006*absf(i-2.5)),.011,.007,"ecd6a4",4)
		# faixas: uma na testa, uma cruzando o olho direito, uma no pescoço
		for spec: Array in [[Vector3(0,.335,.02),.150,.10,.0],[Vector3(0,.290,.02),.163,-.22,.46],[Vector3(0,.385,.03),.105,.18,-.1],[Vector3(0,.115,.055),.118,.15,.12]]:
			var rot := Basis(Vector3.RIGHT,spec[2])*Basis(Vector3.BACK,spec[3])
			var r: float = spec[1]
			_turn(a,spec[0],[Vector2(r*.96,-.034),Vector2(r*1.05,-.022),Vector2(r*1.05,.022),Vector2(r*.96,.034)],["8a6b42",LINEN[int(r*1000)%5],"8a6b42"],11,1.12,rot)
		# diadema lascado com a serpente
		_turn(a,Vector3(0,.345,.02),[Vector2(.158,-.018),Vector2(.170,0),Vector2(.158,.018)],["8f5f22",GOLD],12,1.14,Basis(Vector3.RIGHT,.12))
		a.rod(Vector3(0,.345,-.165),Vector3(0,.435,-.205),.017,.024,GOLD,5)
		a.gem(Vector3(0,.450,-.212),Vector3(.030,.034,.026),"ffcf6a",6))
	face.position = Vector3(0,.66,-.05)
	chest.scale = Vector3(1.24,1.04,1.26)
	face.scale = Vector3(.94,1.12,.92)
	rig.head = face
	# coroa quebrada do sol: pontas de ouro desiguais, uma arrancada
	_piece(face,"MummyCrown",mat,func(a: Art) -> void:
		for i in 7:
			var t := PI*(.02+.96*i/6.)
			var high: float = [.20,.34,.14,.46,.36,.08,.26][i]
			var o := Vector3(cos(t)*.165,.36,.03+sin(t)*.13)
			_horn(a,[o,o+Vector3(cos(t)*.07,high*.55,sin(t)*.05),o+Vector3(cos(t)*.10,high,sin(t)*.02)],.040,"8f5f22","ffe08a",5)
		for s: float in [-1,1]:
			_horn(a,[Vector3(s*.15,.30,.02),Vector3(s*.31,.38,.0),Vector3(s*.38,.54,-.10),Vector3(s*(.30 if s>0 else .36),.70 if s>0 else .60,-.20)],.058,"4a2f27","ecd6a4",6)
			for j in 2:      # presas compridas
				_horn(a,[Vector3(s*(.030+.040*j),.115,-.150+.02*j),Vector3(s*(.034+.044*j),.045,-.168+.02*j),Vector3(s*(.030+.040*j),-.010-.02*j,-.160+.02*j)],.016,"ecd6a4","fffdf0",4))
	# armadura do faraó morto: ombreira, espinha para fora e tendões
	_piece(chest,"MummyFury",mat,func(a: Art) -> void:
		for i in 6:
			var y := .02+.115*i
			var z := .13+.055*sin(PI*i/5.)
			a.gem(Vector3(0,y,z),Vector3(.055,.045,.06),"d8b98a",6)
			_horn(a,[Vector3(0,y,z),Vector3(0,y+.06,z+.15),Vector3(0,y+.02,z+.24+.03*sin(i*2.))],.045,"b8946a","f6e6bc",5)
		_plate(a,Vector3(.27,.50,.0),.21,.20,.34,"8f5f22",GOLD,8)
		_plate(a,Vector3(.31,.42,.0),.19,.16,.30,"1b3f63",GOLD,8)
		for j in 3:
			var o := Vector3(.18+.10*j,.68-.05*j,.02)
			_horn(a,[o,o+Vector3(.05+.03*j,.17,.0),o+Vector3(.03+.07*j,.34-.04*j,-.07)],.055,"8f5f22",PALE,5)
		_horn(a,[Vector3(-.22,.55,.0),Vector3(-.36,.66,.02),Vector3(-.42,.84,-.04)],.05,"b8946a","f6e6bc",5)
		_horn(a,[Vector3(-.18,.59,.03),Vector3(-.27,.74,.06),Vector3(-.29,.90,.0)],.04,"b8946a","f6e6bc",5)
		for s: float in [-1,1]:
			a.gem(Vector3(s*.15,.47,-.10),Vector3(.10,.075,.06),"5a3a2e",7)
			a.rod(Vector3(s*.06,.64,-.03),Vector3(s*.21,.53,-.02),.035,.030,"6b4836",6)
			a.rod(Vector3(-.045,.37,-.135),Vector3(-.045+s*.12,.37+s*.09,-.135),.010,.003,"ff8a2c",4)
			a.rod(Vector3(-.045,.37,-.135),Vector3(-.045+s*.09,.37-s*.11,-.125),.010,.003,"ff8a2c",4))
	rig.jaw = _piece(face,"MummyJaw",mat,func(a: Art) -> void:
		a.rod(Vector3(-.082,.02,.02),Vector3(-.035,-.035,-.080),.022,.022,"8a6248",5)
		a.rod(Vector3(.082,.02,.02),Vector3(.035,-.035,-.080),.022,.022,"8a6248",5)
		a.gem(Vector3(0,-.035,-.085),Vector3(.052,.026,.030),"8a6248",7)
		for i in 5:
			a.rod(Vector3((i-2)*.021,-.020,-.098),Vector3((i-2)*.021,.012,-.100),.009,.006,"ecd6a4",4))
	rig.jaw.position = Vector3(0,.075,-.045)
	rig.knees = []
	rig.elbows = []
	rig.rags = []
	for s: float in [-1,1]:
		var side := int(s)
		var leg := _piece(body,"MummyThigh%d"%side,mat,func(a: Art) -> void:
			a.rod(Vector3.ZERO,Vector3(-s*.035,-.42,-.03),.080,.052,"5a3a2e",7)
			_bind(a,Vector3(0,-.05,0),Vector3(-s*.03,-.36,-.025),.092,.068,4,.34)
			a.gem(Vector3(-s*.035,-.42,-.04),Vector3(.062,.062,.062),"8a6248",6))
		leg.position = Vector3(s*.115,-.08,0)
		rig.legs.append(leg)
		var shin := _piece(leg,"MummyShin%d"%side,mat,func(a: Art) -> void:
			a.rod(Vector3.ZERO,Vector3(s*.02,-.43,.04),.050,.036,"5a3a2e",7)
			_bind(a,Vector3(0,-.04,0),Vector3(s*.02,-.41,.04),.066,.054,5 if s>0 else 3,.36)
			a.gem(Vector3(s*.03,-.475,-.045),Vector3(.055,.036,.125),"5a3a2e",7)
			for j in 3:
				a.rod(Vector3(s*.03+(j-1)*.030,-.485,-.14),Vector3(s*.03+(j-1)*.040,-.505,-.215),.016,.007,"8a6248",4))
		shin.position = Vector3(-s*.035,-.42,-.03)
		leg.scale = Vector3(1.32,1.,1.32)
		rig.knees.append(shin)
		var arm := _piece(chest,"MummyArm%d"%side,mat,func(a: Art) -> void:
			a.gem(Vector3.ZERO,Vector3(.075,.068,.075),"8a6248",7)
			a.rod(Vector3.ZERO,Vector3(0,-.38,0),.064,.046,"5a3a2e",7)
			a.gem(Vector3(0,-.15,-.03),Vector3(.075,.12,.065),"6b4836",7)
			_bind(a,Vector3(0,-.02,0),Vector3(0,-.33,0),.072,.056,5 if s>0 else 3,.30))
		arm.position = Vector3(s*.245,.50,-.01)
		rig.arms.append(arm)
		var fore := _piece(arm,"MummyFore%d"%side,mat,func(a: Art) -> void:
			if s>0:
				a.rod(Vector3.ZERO,Vector3(0,-.40,0),.042,.032,"5a3a2e",7)
				_bind(a,Vector3(0,-.02,0),Vector3(0,-.37,0),.060,.050,6,.22)
				_turn(a,Vector3(0,-.30,0),[Vector2(.058,-.05),Vector2(.070,-.03),Vector2(.070,.03),Vector2(.058,.05)],["8f5f22",GOLD,"8f5f22"],9)
			else:      # antebraço em osso, com um trapo pendurado
				a.rod(Vector3(-.020,0,0),Vector3(-.014,-.40,0),.022,.020,"e2cc9c",6)
				a.rod(Vector3(.022,0,.01),Vector3(.014,-.40,0),.018,.020,"d0b684",6)
				_bind(a,Vector3(0,-.02,0),Vector3(0,-.14,0),.055,.050,2,.2)
			a.gem(Vector3(0,-.435,0),Vector3(.050,.055,.030),"5a3a2e" if s>0 else "d0b684",7)
			for j in 5:      # dedos compridos, com unha
				var root := Vector3((j-2)*.024,-.470,0) if j<4 else Vector3(-s*.055,-.430,-.01)
				var mid := root+Vector3((j-2)*.006,-.085+.010*absf(j-1.5),-.030)
				var bone := "6b4836" if s>0 else "e2cc9c"
				a.rod(root,mid,.018,.016,bone,5)
				_horn(a,[mid,mid+Vector3(0,-.10,-.035),mid+Vector3(0,-.17,-.115)],.018,"2a1a1c","c9a873",5))
		fore.position.y = -.38
		rig.elbows.append(fore)
		for spec: Array in [[chest,Vector3(s*.13,.55,.13),5,.066],[fore,Vector3(0,-.30,.03),4,.040]]:
			var chain := []
			var anchor := Low.group("Stream",spec[0],spec[1])
			for i in int(spec[2]):
				var rag := _piece(anchor,"Strip%d_%d"%[int(spec[2]),i],mat,func(a: Art) -> void:
					var w: float = spec[3]*(1.-.10*i)
					a.quad(Vector3(-w,0,0),Vector3(w,0,0),Vector3(w*.92,0,.21),Vector3(-w*.92,0,.21),LINEN[(1+i)%4])
					if i==int(spec[2])-1:
						a.tri(Vector3(-w*.92,0,.21),Vector3(w*.92,0,.21),Vector3(w*.5,0,.34),LINEN[(1+i)%4]))
				rag.position.z = .20 if i else 0.
				anchor = rag
				chain.append(rag)
			rig.rags.append(chain)

# --- Devorador das Areias ----------------------------------------------------------

const LINKS := 13
const LINK := .56

static func _girth(f: float) -> float:
	return 1.30-.20*f-.16*sin(PI*f)+.16*smoothstep(.82,1.,f)

static func _worm(rig: Dictionary,mat: Material) -> void:
	var body: Node3D = rig.body
	rig.bar = 6.22
	rig.rings = []
	for i in LINKS:
		var f := float(i)/(LINKS-1)
		var part := _piece(body,"Link%d"%i,mat,func(a: Art) -> void:
			var r := _girth(f)
			# barriga clara em dobras macias
			_turn(a,Vector3(0,0,-.03),[Vector2(r*.84,-.36),Vector2(r*.95,-.16),Vector2(r*.97,.06),Vector2(r*.86,.30)],["b9683a","e09a5a","c47a44"],16)
			# couraça só nas costas (+z), em três placas que se cobrem
			for k in 9:
				var u := PI*(k-.0)/9.
				var v := PI*(k+1.)/9.
				var spot := func(t: float,y: float,far: float) -> Vector3: return Vector3(cos(t)*r*far,y,sin(t)*r*far)
				var mid := .5+.5*sin((u+v)*.5)
				var hex: String = "6d2322" if k%2 else "7d2c25"
				a.quad(spot.call(u,-.44,1.00),spot.call(v,-.44,1.00),spot.call(v,.14,1.10+.05*mid),spot.call(u,.14,1.10+.05*mid),hex)
				a.quad(spot.call(u,.14,1.10+.05*mid),spot.call(v,.14,1.10+.05*mid),spot.call(v,.34,1.17+.07*mid),spot.call(u,.34,1.17+.07*mid),"b0482a")
				a.quad(spot.call(u,.34,1.17+.07*mid),spot.call(v,.34,1.17+.07*mid),spot.call(v,.37,.93),spot.call(u,.37,.93),"e8963c")
			# crista e espinhos virados para trás
			for s: int in [-2,-1,0,1,2]:
				var t := PI*.5+s*.52
				var out := Vector3(cos(t),0,sin(t))
				var high := (.62 if s==0 else .40)*(.75+.35*sin(PI*f))
				var foot := out*r*1.15+Vector3.UP*.18
				a.rod(foot,foot+out*high*.62-Vector3.UP*high*.55,.17 if s==0 else .12,.06,"c9682f",6)
				a.rod(foot+out*high*.62-Vector3.UP*high*.55,foot+out*high*.80-Vector3.UP*high*1.15,.06,.006,PALE,5)
			# brasa entre os gomos e bolsas acesas no flanco
			for s: float in [-1,1]:
				a.gem(Vector3(s*r*.93,.10,-r*.42),Vector3(.10,.17,.17),"3d0f14",7)
				a.gem(Vector3(s*r*.985,.10,-r*.44),Vector3(.07,.115,.115),"ff8a2c",7)
				a.gem(Vector3(s*r*1.03,.10,-r*.455),Vector3(.045,.06,.06),"ffe27a",5)
			# patinhas de escavar, uma de cada lado
			for s: float in [-1,1]:
				var root := Vector3(s*r*.98,0,-.22)
				a.rod(root,root+Vector3(s*.30,-.16,-.12),.12,.075,"7d2c25",6)
				a.rod(root+Vector3(s*.30,-.16,-.12),root+Vector3(s*.34,-.46,-.32),.075,.006,PALE,5))
		rig.rings.append(part)
	var head := Low.group("Crown",body)
	rig.head = head
	_piece(head,"Maw",mat,func(a: Art) -> void:
		_turn(a,Vector3.ZERO,[Vector2(1.04,-.40),Vector2(1.34,-.10),Vector2(1.52,.34),Vector2(1.46,.62),Vector2(1.18,.70)],["5e1e20",["8a2f27","6d2322"],["b0482a","8a2f27"],"d8643a"],16)
		_turn(a,Vector3.ZERO,[Vector2(1.18,.70),Vector2(.96,.42),Vector2(.62,.05),Vector2(.30,-.25),Vector2(0,-.30)],["b8323a","8e1f30","5a1226","23081a"],18)
		for j in 3:
			var r: float = [1.10,.84,.56][j]
			var y: float = [.62,.32,.02][j]
			var n: int = [20,16,11][j]
			for i in n:
				var d := Vector3.RIGHT.rotated(Vector3.UP,TAU*(i+j*.5)/n)
				var long: float = [.40,.32,.22][j]*(1.18 if i%2 else .85)
				a.rod(d*r+Vector3.UP*y,d*(r-long*.72)+Vector3.UP*(y+long*.62),.082-.014*j,.006,PALE if i%2 else "f1cf90",5)
		a.gem(Vector3(0,-.12,0),Vector3(.30,.12,.30),FIRE,12)
		a.gem(Vector3(0,-.04,0),Vector3(.17,.08,.17),"ffd65a",9)
		# placa da testa, chifres e fileira de olhos do lado das costas
		for s: float in [-1,1]:
			var root := Vector3(s*.72,.18,1.22)
			a.rod(root,root+Vector3(s*.34,.10,.50),.24,.17,"8a2f27",7)
			a.rod(root+Vector3(s*.34,.10,.50),root+Vector3(s*.40,.72,.74),.17,.10,"c9682f",7)
			a.rod(root+Vector3(s*.40,.72,.74),root+Vector3(s*.24,1.30,.62),.10,.008,PALE,6)
			for j in 3:
				var t := PI*.5-s*(.20+.25*j)
				var at := Vector3(cos(t)*1.50,.42-.05*j,sin(t)*1.50)
				a.gem(at,Vector3(.17-.03*j,.13-.02*j,.17-.03*j),INK,8)
				a.gem(at+Vector3(cos(t),.35,sin(t))*.07,Vector3(.11-.02*j,.085,.11-.02*j),"ffcf3c",7)
		for s: float in [-1,1]:
			_glare(a,Vector3(s*.56,.66,1.30),s,.20,"ff7a1c","fff0a0","3d0f14",.30)
			# presas de fora, em gancho, e coroa de osso virada para a boca
			_horn(a,[Vector3(s*1.36,.10,-.10),Vector3(s*2.02,.42,-.20),Vector3(s*2.16,1.22,-.30),Vector3(s*1.62,1.92,-.36)],.30,"5e1e20",PALE,8)
			_horn(a,[Vector3(s*1.20,.0,.72),Vector3(s*1.80,.26,1.06),Vector3(s*1.96,.86,1.18),Vector3(s*1.62,1.40,1.06)],.24,"8a2f27",PALE,7)
			_horn(a,[Vector3(s*.62,-.05,-1.22),Vector3(s*.86,.22,-1.78),Vector3(s*.72,.86,-1.94)],.20,"8a2f27",PALE,6)
			_horn(a,[Vector3(s*.36,.30,1.40),Vector3(s*.44,.70,1.96),Vector3(s*.34,1.44,2.10),Vector3(s*.22,2.00,1.78)],.21,"6d2322",PALE,7)
		for i in 6:      # goela acesa subindo pelas pregas
			var g := TAU*i/6.
			a.rod(Vector3(cos(g)*.34,.02,sin(g)*.34),Vector3(cos(g+.25)*.92,.52,sin(g+.25)*.92),.045,.012,"ff8a2c",4)
		a.rod(Vector3(0,.25,1.42),Vector3(0,.55,1.98),.22,.10,"c9682f",6)
		a.rod(Vector3(0,.55,1.98),Vector3(0,1.02,2.06),.10,.007,PALE,5))
	# quatro mandíbulas grossas: carne por dentro, casco por fora, dentes na beira
	for i in 4:
		var pivot := Low.group("Jaw%d"%i,head)
		pivot.rotation.y = TAU*(i+.5)/4.
		var jaw := _piece(pivot,"Mandible",mat,func(a: Art) -> void:
			var cut := [[0.,.86,.0],[.42,.80,.22],[.86,.56,.24],[1.26,.28,.06],[1.52,.02,-.22]]
			for k in 4:
				var p: Array = cut[k]
				var q: Array = cut[k+1]
				var pin := Vector3(p[2]-.10,p[0],0)
				var qin := Vector3(q[2]-.10,q[0],0)
				var pout := Vector3(p[2]+.26*(1.-.18*k),p[0],0)
				var qout := Vector3(q[2]+.26*(1.-.18*(k+1)),q[0],0)
				for s: float in [-1,1]:
					var pe := Vector3(p[2],p[0],s*p[1])
					var qe := Vector3(q[2],q[0],s*q[1])
					a.quad(pin,pe,qe,qin,"c4394a" if k%2 else "a82c3e")
					a.quad(pout,pe,qe,qout,["8a2f27","b0482a","c9682f","e8963c"][k])
					if k<3:
						for m in 2:
							var root := pe.lerp(qe,.25+.5*m)
							a.rod(root,root+Vector3(-.30,.10,-s*.10),.062,.005,PALE,5)
				a.rod(pout,qout,.085-.014*k,.075-.014*k,"e8963c",5)
			a.rod(Vector3(-.10,1.46,0),Vector3(-.62,1.92,0),.13,.008,PALE,7))
		jaw.position = Vector3(1.20,.56,0)
		rig.arms.append(jaw)
	# areia revolvida na boca do buraco e a corcova que corre quando ele mergulha
	var sand := Art.paint()
	var pile := Art.new()
	for i in 22:
		var t := TAU*i/22.
		var far := 1.72+.22*sin(i*2.6)
		var big := .42+.16*sin(i*1.7)
		pile.gem(Vector3(cos(t)*far,-.06,sin(t)*far),Vector3(big*1.25,big*.72,big),["e39a55","f0b06a","d58a48"][i%3],6,Basis(Vector3.UP,t))
	rig.pile = pile.finish(body,"Monte",sand)
	var hump := Art.new()
	for i in 9:
		var f := i/8.
		var r := 1.62*sin(PI*clampf(.16+.80*f,0.,1.))
		hump.gem(Vector3(.16*sin(i*2.1),-.18,-1.6+4.6*f),Vector3(r,r*.52,.95),["f0b06a","e39a55"][i%2],10)
		for s: float in [-1,1]:
			hump.gem(Vector3(s*(r*.95),-.10,-1.3+4.6*f),Vector3(.34,.22,.40),"d58a48",6)
	rig.hump = hump.finish(body,"Corcova",sand)
	if DisplayServer.get_name()!="headless":
		rig.dirt = _dirt(body)

static func _dirt(body: Node3D) -> GPUParticles3D:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	m.emission_ring_axis = Vector3.UP
	m.emission_ring_radius = 1.7
	m.emission_ring_inner_radius = 1.1
	m.emission_ring_height = .1
	m.direction = Vector3.UP
	m.spread = 42.
	m.initial_velocity_min = 2.2
	m.initial_velocity_max = 5.6
	m.gravity = Vector3(0,-11.,0)
	m.angular_velocity_min = -260.
	m.angular_velocity_max = 260.
	m.scale_min = .35
	m.scale_max = 1.25
	m.color = Color("e9a55e")
	var chunk := Art.new()
	chunk.gem(Vector3.ZERO,Vector3(.15,.10,.13),"ffffff",5)
	var holder := Node3D.new()
	var made := chunk.finish(holder,"Torrao")
	var p := GPUParticles3D.new()
	p.name = "Terra"
	p.amount = 46
	p.lifetime = .85
	p.local_coords = false
	p.process_material = m
	p.draw_pass_1 = made.mesh
	var paint := Art.paint()
	p.material_override = paint
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-8,-4,-8),Vector3(16,12,16))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.free()
	body.add_child(p)
	return p

# --- Movimento ---------------------------------------------------------------------

static func animate(rig: Dictionary,state: String,delta: float,stride: float,phase: float) -> void:
	rig.clock += delta
	rig.elapsed = float(rig.get("elapsed",0.))+delta
	var spin := _spin(rig,delta)
	var u := clampf(float(rig.elapsed)/float(rig.get("prepare",1.)),0.,1.)
	var hit_t := maxf(0.,float(rig.elapsed)-float(rig.get("prepare",1.)))
	var pose := {"state":state,"t":float(rig.clock),"u":u,"hit":hit_t,"stride":stride,"phase":phase,"spin":spin,"shape":str(rig.get("shape","")),
		"wind":state=="windup","strike":state=="lunge" or (state in ["strike","recover"] and hit_t<.34),"dt":delta}
	match rig.kind:
		"sun_scarab": _move_scarab(rig,pose)
		"dune_scorpion": _move_scorpion(rig,pose)
		"azhar_warden": _move_guard(rig,pose)
		"sun_mummy": _move_mummy(rig,pose)
		"dune_devourer": _move_worm(rig,pose)
		_: load(MIRAGE).move(rig,pose)

static func _k(pose: Dictionary,rate: float) -> float:
	return 1.-exp(-float(pose.dt)*rate)

## Patas em dois grupos: as que apoiam empurram para trás, as outras passam por cima.
static func _crawl(rig: Dictionary,pose: Dictionary) -> void:
	for i in rig.legs.size():
		var entry: Array = rig.legs[i]
		var step := float(pose.phase)+float(entry[1])
		var s := float(entry[2])
		var lift := maxf(0.,cos(step))*float(pose.stride)
		entry[0].rotation.y = sin(step)*.38*float(pose.stride)*s
		entry[0].rotation.z = s*(.30*lift-(.10 if pose.wind else 0.)+.02*sin(float(pose.t)*2.3+i))
		rig.shins[i].rotation.z = -s*(.34*lift-(.16 if pose.wind else 0.))

static func _move_scarab(rig: Dictionary,p: Dictionary) -> void:
	var body: Node3D = rig.body
	_crawl(rig,p)
	var line: bool = p.shape=="line"
	var fly: bool = p.state=="lunge" or (p.wind and line and p.u>.40)
	var ball: bool = p.shape=="circle" and p.wind
	rig.lift = lerpf(float(rig.get("lift",0.)),(.46 if p.state=="lunge" else .34*smoothstep(.4,.95,p.u)) if fly else 0.,_k(p,10.))
	# o casco pesa: afunda antes de abrir a asa e quica ao cair
	var squash := .12*smoothstep(0.,.35,p.u)*(1.-smoothstep(.40,.60,p.u)) if p.wind and line else 0.
	var bump := .10*exp(-p.hit*9.)*sin(p.hit*26.) if p.state in ["strike","recover"] else 0.
	body.position.y = .54+rig.lift-squash+bump+.018*sin(p.t*3.1)+.045*absf(sin(p.phase))*p.stride
	var pitch := 0.
	if ball:
		pitch = .46*smoothstep(0.,.55,p.u)-.62*smoothstep(.72,1.,p.u)      # empina e empurra
	elif p.wind:
		pitch = .20 if line else .30*p.u
	elif p.strike:
		pitch = -.30
	_go(body,"x",pitch,_k(p,13.))
	_go(body,"z",clampf(-p.spin*.07,-.25,.25)+.05*sin(p.phase)*p.stride,_k(p,8.))
	for i in 2:
		var s := -1. if i==0 else 1.
		_go(rig.arms[i],"z",s*(.95+.10*sin(p.t*38.) if fly else (.34 if ball else .03+.02*sin(p.t*2.))),_k(p,16.))
		_go(rig.arms[i],"y",-s*(.42 if fly else 0.),_k(p,14.))
		var film: Node3D = rig.film[i]
		film.visible = rig.lift>.05
		film.rotation.z = s*(.25+.55*sin(p.t*58.+i))
	for i in 2:
		var bite: float = -.18 if p.strike else (.55*p.u+.05*sin(p.t*40.)*p.u if p.wind else .12+.10*maxf(0.,sin(p.t*2.7)))
		_go(rig.jaws[i],"y",(1. if i==0 else -1.)*bite,_k(p,28. if p.strike else 11.))
	var glow: float = 1.+.06*sin(p.t*4.)+(.45*p.u if p.wind else 0.)
	rig.sun.scale = Vector3(glow,1.+.5*(glow-1.),glow)
	rig.sun.rotation.y = p.t*(.4+(5.*p.u if p.wind else 0.))

static func _move_scorpion(rig: Dictionary,p: Dictionary) -> void:
	var body: Node3D = rig.body
	_crawl(rig,p)
	var sting: bool = p.shape=="circle"
	body.position.y = .56+.016*sin(p.t*2.8)+.035*absf(sin(p.phase))*p.stride-(.13*p.u if p.wind else 0.)
	_go(body,"x",.12 if p.wind and sting else (-.20 if p.strike else 0.),_k(p,12.))
	_go(body,"z",.04*sin(p.phase)*p.stride-clampf(p.spin*.04,-.15,.15),_k(p,8.))
	# cauda: arma devagar para trás e estala; a ponta chega por último
	var n: int = rig.tail.size()
	for i in n:
		var f := float(i)/(n-1)
		var seg: Node3D = rig.tail[i]
		var curl := [.95,-.30,-.42,-.48,-.50,-.52,-.62][i] as float
		if p.wind and sting:
			curl += lerpf(.20,.26,f)*smoothstep(0.,.8,p.u)+.05*sin(p.t*24.)*f*p.u
		elif p.strike and sting:
			var snap := smoothstep(.03*i,.03*i+.09,p.hit+.04)
			curl -= (.62 if i<3 else .10)*snap
		else:
			curl += .07*sin(p.t*1.9-f*2.2)+.05*sin(p.phase*2.-f*2.)*p.stride
		_go(seg,"x",curl,_k(p,26. if p.strike else 9.-3.*f))
		_go(seg,"z",.09*sin(p.t*1.4-f*2.6)+clampf(p.spin*.05*(.4+f),-.30,.30),_k(p,7.-3.*f))
	var open := .10+.07*sin(p.t*2.2)
	for i in 2:
		var s := -1. if i==0 else 1.
		var grab: bool = not sting
		_go(rig.arms[i],"y",s*(-.62*p.u if p.wind and grab else (.52 if p.strike and grab else .08*sin(p.t*1.7+i))),_k(p,24. if p.strike else 10.))
		_go(rig.arms[i],"x",.34*p.u if p.wind else (-.06 if p.strike else .05*sin(p.t*2.+i*2.)),_k(p,12.))
		if p.wind and grab:
			open = .62*p.u
		elif p.strike and grab:
			open = -.12
		_go(rig.fingers[i],"y",s*open,_k(p,30. if p.strike else 11.))

static func _move_guard(rig: Dictionary,p: Dictionary) -> void:
	var body: Node3D = rig.body
	var chest: Node3D = rig.chest
	var spin_blow: bool = p.shape=="circle"
	var line: bool = p.shape=="line"
	for i in 2:
		var entry: Array = rig.legs[i]
		var step := float(p.phase)+float(entry[1])
		var plant: float = (.42 if i==0 else -.52)*p.u if p.wind else ((-.50 if i==0 else .60) if p.strike else 0.)
		_go(entry[0],"x",sin(step)*.62*p.stride+plant,_k(p,16.))
		_go(rig.knees[i],"x",-(.16+.72*maxf(0.,cos(step))*p.stride+(.30*p.u if p.wind else 0.)),_k(p,16.))
	# o peso cai em cada passo e a carga baixa antes do golpe
	body.position.y = 1.22+.012*sin(p.t*2.2)-.07*absf(cos(p.phase))*p.stride-(.17*smoothstep(0.,.7,p.u) if p.wind else (.10 if p.strike else 0.))
	_go(body,"x",(.10 if p.wind else (-.26 if p.strike and line else -.05*p.stride)),_k(p,11.))
	_go(body,"z",.045*sin(p.phase)*p.stride-clampf(p.spin*.04,-.14,.14),_k(p,8.))
	if spin_blow and p.state in ["strike","recover"] and p.hit<.42:
		body.rotation.y = TAU*smoothstep(0.,.42,p.hit)
	else:
		if absf(body.rotation.y)>PI:
			body.rotation.y = 0.
		_go(body,"y",.10*sin(p.phase)*p.stride,_k(p,10.))
	_go(chest,"y",(.62*p.u if p.wind else (-.58 if p.strike else -.14*sin(p.phase)*p.stride)),_k(p,22. if p.strike else 9.))
	_go(chest,"x",.05*sin(p.t*1.7)-(.08 if p.wind else 0.),_k(p,9.))
	# a cabeça fica no alvo enquanto o corpo torce
	_go(rig.head,"y",-chest.rotation.y*.85+clampf(p.spin*.10,-.4,.4),_k(p,12.))
	_go(rig.head,"x",-.10 if p.wind else .04*sin(p.t*1.3),_k(p,8.))
	_go(rig.jaw,"x",-(.10+.62*p.u+.05*sin(p.t*33.)*p.u if p.wind else (.80 if p.strike else .12+.08*maxf(0.,sin(p.t*1.6)))),_k(p,16.))
	var spear := .30
	var fold := .10
	if p.wind:
		spear = lerpf(.30,-.85 if line else 1.65,smoothstep(0.,.75,p.u))
		fold = .55*p.u
	elif p.strike:
		spear = 1.25 if line else .55
		fold = -.25
	var swing: float = sin(p.phase)*.26*p.stride
	_go(rig.arms[1],"x",spear+swing,_k(p,26. if p.strike else 9.))
	_go(rig.elbows[1],"x",fold+(-1.05 if p.strike and line else (-.55*p.u if p.wind and line else 0.)),_k(p,26. if p.strike else 9.))
	_go(rig.arms[1],"z",.16+(.42*p.u if p.wind and not line else 0.),_k(p,9.))
	_go(rig.arms[0],"x",.42-swing+(.38*p.u if p.wind else 0.),_k(p,9.))
	_go(rig.arms[0],"y",(-.45 if p.wind else .20),_k(p,9.))
	for c in 3:
		for i in 4:
			var strip: Node3D = rig.cape[c][i]
			var wave: float = .07*sin(p.t*2.6-i*.9+c)+.16*sin(p.phase*2.-i*.8+c*.6)*p.stride
			_go(strip,"x",(.10 if i==0 else .05)+wave+.26*p.stride*(1. if i==0 else .25)+(.35 if p.state=="lunge" else 0.),_k(p,8.-1.3*i))
			_go(strip,"z",clampf(-p.spin*.06*(1.+i*.4),-.35,.35)+(c-1)*.05,_k(p,6.-i))

static func _move_mummy(rig: Dictionary,p: Dictionary) -> void:
	var body: Node3D = rig.body
	var cage: bool = p.shape=="circle"
	# passo manco: a perna direita puxa, a esquerda vem arrastada
	var a := sin(p.phase)
	var b := sin(p.phase+PI*.82)
	body.position.y = 1.02-.05*maxf(0.,-a)*p.stride+.010*sin(p.t*1.8)+(.16*smoothstep(.2,.9,p.u) if p.wind and cage else 0.)-(.05 if p.strike else 0.)
	_go(rig.legs[1],"x",.52*a*p.stride-.06,_k(p,15.))
	_go(rig.knees[1],"x",-(.14+.62*maxf(0.,cos(p.phase))*p.stride),_k(p,15.))
	_go(rig.legs[0],"x",.24*b*p.stride-.16*p.stride,_k(p,12.))
	_go(rig.knees[0],"x",-(.08+.10*p.stride),_k(p,12.))
	_go(body,"x",-.10-.10*p.stride+(.16 if p.wind else (-.30 if p.strike else 0.)),_k(p,9.))
	_go(body,"z",.10*a*p.stride+.03*sin(p.t*.9),_k(p,8.))
	_go(body,"y",.12*b*p.stride,_k(p,8.))
	_go(rig.chest,"x",-.16+.03*sin(p.t*1.8)+(.34*p.u if p.wind else (-.42 if p.strike else 0.)),_k(p,20. if p.strike else 8.))
	_go(rig.chest,"y",.22*sin(p.t*.7)*(1.-p.stride)+.16*b*p.stride,_k(p,6.))
	# a cabeça pende e, de vez em quando, estala para o lado
	var tic := pow(maxf(0.,sin(p.t*.83)),40.)
	_go(rig.head,"z",.24+.10*sin(p.t*.6)-.75*tic-.12*a*p.stride,_k(p,24. if tic>.2 else 6.))
	_go(rig.head,"x",.18-(.40*p.u if p.wind else 0.)+(.25 if p.strike else 0.),_k(p,9.))
	_go(rig.head,"y",clampf(p.spin*.12,-.5,.5),_k(p,6.))
	_go(rig.jaw,"x",-(.55+.12*sin(p.t*31.) if p.wind else (.75 if p.strike else .10+.05*sin(p.t*1.8))),_k(p,14.))
	for i in 2:
		var s := -1. if i==0 else 1.
		var up := (2.35 if cage else 1.05+.9*float(i))*smoothstep(0.,.7,p.u)
		var reach: float = .62+.14*s+.16*s*a*p.stride+.05*sin(p.t*1.5+i)
		_go(rig.arms[i],"x",up if p.wind else (1.42 if p.strike else reach),_k(p,28. if p.strike else 8.))
		_go(rig.arms[i],"z",s*(.62*p.u if p.wind and cage else (.05 if p.strike else .14)),_k(p,10.))
		_go(rig.elbows[i],"x",.20+.5*p.u if p.wind else (.04 if p.strike else .52+.10*sin(p.t*1.9+s)),_k(p,28. if p.strike else 8.))
	for r in rig.rags.size():
		var chain: Array = rig.rags[r]
		var back: bool = chain.size()==5
		for j in chain.size():
			var lash: float = .55*sin(p.t*13.-j*1.1+r)*p.u if p.wind else 0.
			var rest: float = (1.15-.55*p.stride if j==0 else .05) if back else (.95 if j==0 else .06)
			_go(chain[j],"x",rest+.13*sin(p.t*2.4-j*.9+r)+.10*sin(p.phase*2.-j)*p.stride+lash-(.8*p.u if p.wind and j==0 else 0.),_k(p,9.-j))
			_go(chain[j],"y",.12*sin(p.t*1.9-j*.8+r)+clampf(p.spin*.08*(1.+j*.3),-.4,.4),_k(p,7.-j))

## O verme é uma linha: cada gomo segue a curva da pose. "deep" 0 = erguido, 1 = nadando sob a areia.
static func _move_worm(rig: Dictionary,p: Dictionary) -> void:
	var body: Node3D = rig.body
	body.position = Vector3.ZERO
	var deep := .72*smoothstep(.25,.8,p.stride)
	var gone := 0.
	if p.state=="dive":
		deep = 1.
		gone = 1.
	elif p.state=="lunge":
		deep = .86
	elif p.wind and (rig.get("dive",false) or p.shape=="line"):
		deep = smoothstep(.42,.95,p.u)
		gone = smoothstep(.55,1.,p.u) if rig.get("dive",false) else 0.
	elif p.wind or p.state in ["strike","recover"]:
		deep = 0.
	var quick: bool = p.state in ["strike","lunge","dive"]
	rig.deep = lerpf(float(rig.get("deep",0.)),deep,_k(p,17. if quick else 6.))
	rig.gone = lerpf(float(rig.get("gone",0.)),gone,_k(p,22. if quick else 9.))
	var d: float = rig.deep
	# ângulo da curva embaixo e em cima: recua para armar, desaba no golpe
	var low := -.62+.06*sin(p.t*1.1)
	var top := 1.30+.10*sin(p.t*1.5)
	var bite: bool = p.shape=="cone"
	if p.wind:
		low = lerpf(low,-1.02,smoothstep(0.,.7,p.u))
		top = lerpf(top,.70 if bite else .10,smoothstep(0.,.7,p.u))
	elif p.strike:
		low = .10 if bite else -.40
		top = 2.05 if bite else 1.75
	var rate := _k(p,24. if p.strike else 6.)
	rig.low = lerpf(float(rig.get("low",low)),low,rate)
	rig.top = lerpf(float(rig.get("top",top)),top,rate)
	# atraso do corpo ao virar: a cabeça chega primeiro, o meio vem chicoteando
	rig.bend = lerpf(float(rig.get("bend",0.)),clampf(p.spin*.22,-.75,.75),_k(p,4.))
	var at: Vector3 = Vector3(0,-.95,1.25).lerp(Vector3(0,-1.15,5.0),d)+Vector3.DOWN*2.7*rig.gone
	var way := Vector3.UP
	for i in LINKS:
		var f := float(i)/(LINKS-1)
		var up := lerpf(rig.low,rig.top,pow(f,1.35))
		var swim := PI*.5+.42*sin(f*5.4-p.t*5.2)*(1.-.4*f)-(.34*smoothstep(.72,1.,f))
		var pitch := lerpf(up,swim,d)
		var yaw: float = (.16*sin(p.t*1.3-f*3.2)*(1.-d)+.22*sin(p.t*4.1-f*4.6)*d)*(1.-.6*float(p.wind))-rig.bend*sin(PI*f)*(1.-f*.4)
		var turn := Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-pitch)
		way = turn.y
		var link: Node3D = rig.rings[i]
		link.position = at
		link.basis = turn
		var gulp := 1.+.055*sin(p.t*2.6-f*7.)+(.13*exp(-pow((f-p.u)*5.,2.)) if p.wind else 0.)      # algo sobe por dentro
		link.scale = Vector3(gulp,1.,gulp)
		at += way*LINK
	rig.head.position = at-way*.12
	var nod := lerpf(.25+.08*sin(p.t*1.9),-.05,d)
	rig.head.basis = Basis(way.cross(Vector3.UP).normalized() if absf(way.y)<.98 else Vector3.RIGHT,0.)*(rig.rings[LINKS-1] as Node3D).basis.orthonormalized()*Basis(Vector3.RIGHT,-nod)
	var open := .20+.09*sin(p.t*2.1)
	if p.wind:
		open = lerpf(open,.78,p.u)+.04*sin(p.t*36.)*p.u
	elif p.strike:
		open = -.22 if bite else .62
	elif d>.5:
		open = -.16
	for i in rig.arms.size():
		_go(rig.arms[i],"z",-open-.05*sin(p.t*3.+i*1.7),_k(p,30. if p.strike else 9.))
	# areia: monte em volta do buraco quando está de pé, corcova quando nada
	var stand := clampf(1.-d*1.6,0.,1.)
	rig.pile.visible = stand>.03
	rig.pile.position = Vector3(0,0,1.05-.0*d)
	rig.pile.scale = Vector3(1.,maxf(stand,.03),1.)*lerpf(.7,1.,stand)
	var run := smoothstep(.35,.9,d)
	rig.hump.visible = run>.03
	rig.hump.position.y = -.9*(1.-run)+.05*sin(p.t*11.)
	rig.hump.rotation.y = .05*sin(p.t*6.)
	if rig.has("dirt"):
		var stir: bool = (d>.12 and d<.92) or run>.3 and (p.stride>.2 or quick) or (p.state=="strike" and p.hit<.3)
		rig.dirt.emitting = stir
		rig.dirt.position = Vector3(0,.1,1.05 if d<.5 else -.6)

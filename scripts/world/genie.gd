extends Node3D
## Zuhr, o gênio de Zahra: debochado, dramático e arrependido. Só corpo, fala e efeitos;
## quem decide e entrega os desejos é desert_lamp.gd, no servidor.
const Art = preload("res://scripts/world/desert_mesh.gd")
const Beasts = preload("res://scripts/enemies/desert_beasts.gd")
const Goods = preload("res://scripts/world/desert_goods.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const SKIN := "4c56c4"
const SKIN_D := "2e2a78"
const SKIN_L := "8492ee"
const HIGH := "b4c2ff"
const LINE := "150f33"
const TATTOO := "ffd166"
const GOLD := "f2b13c"
const PALE := "ffe9b0"
const RED := "b3263a"
const NAMES := {"ouro":"Riqueza / Riches","saber":"Sabedoria / Wisdom","vida":"Vida longa / Long life","livre":"Liberte-se, Zuhr / Be free, Zuhr"}
const HELLO := [
	["Três mil anos! TRÊS MIL! E me acordam com a mão suja de areia.","Zuhr, às suas ordens. Três desejos. Escolha com mais juízo que o último."],
	["De novo você! Eu ia cochilar mais uns séculos.","Vamos lá. Ainda lhe devo desejos."]]
const SAID := {
	"ouro":["Ouro! Que original. Lá vai!","Ah, sim: esse ouro tinha dono. Donos. Com casco."],
	"saber":["Sabedoria? Ninguém pede essa. Tome tudo de uma vez!","Um velho colega meu veio aplicar a prova. Boa sorte."],
	"vida":["Vida longa! Sem exagero, que eu já vi no que dá.","E água, que vida precisa de água. Muita. Desculpe a nuvem."],
	"livre":["...Você gastou um desejo comigo?","Malrik pediu que a morte se calasse, e eu obedeci. Zahra inteira pagou.","Quando a morte dele falar mais alto, me chame. Eu apareço. Dessa vez, de graça."]}
const BYE := {"fim":["Três desejos, contrato cumprido. Volto pra lâmpada.","Ninguém nunca pede o quarto... o que não é pra si."],"cansei":["Foi embora sem se despedir. Que geração.","Esfregue três vezes quando criar coragem."]}

var used := 0
var _chest: Node3D
var _head: Node3D
var _jaw: Node3D
var _arms: Array[Node3D] = []
var _fore: Array[Node3D] = []
var _tail: Array[Node3D] = []
var _label: Label3D
var _clock := 0.
var _lines: Array = []
var _line_left := 0.
var _mood := ""
var _mood_at := 0.
var _going := -1.
var _free := false
var _body: Node3D
static var _pen: ShaderMaterial

func _ready() -> void:
	_body = Node3D.new()
	add_child(_body)
	_model()
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 40
	_label.outline_size = 12
	_label.pixel_size = .0075
	_label.width = 620
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_label.modulate = Color("fff1c9")
	_label.no_depth_test = true
	_label.position.y = 5.05
	add_child(_label)
	var light := OmniLight3D.new()
	light.position = Vector3(0,2.2,-1.2)
	light.light_color = Color("b79cff")
	light.omni_range = 8.
	light.light_energy = 1.6
	_body.add_child(light)
	_bold(_body)
	_lines = (HELLO[1 if used>0 else 0] as Array).duplicate()
	_body.scale = Vector3.ONE*.02
	Fx.burst(get_tree().current_scene,global_position+Vector3.UP,Color("9b86ff"),34,5.)

func grant(id: String,_count: int,last: bool) -> void:
	_lines = (SAID[id] as Array).duplicate()
	if last and id!="livre":
		_lines.append_array(BYE.fim)
	_line_left = 0.
	_mood = id
	_mood_at = _clock
	_free = id=="livre"
	if last:
		_going = _clock+3.6*_lines.size()

func leave(why: String) -> void:
	_lines = (BYE[why] as Array).duplicate()
	_line_left = 0.
	_going = _clock+6.5

## Sem espaço em cima (a câmera olha do alto), a fala vai para a fumaça e o rosto fica livre.
func _keep_in_view() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam==null or not _label.visible:
		return
	var fits := cam.unproject_position(to_global(Vector3(0,6.3,0))).y>get_viewport().get_visible_rect().size.y*.05
	var high := 5.05 if fits else .75
	_label.position.y = high

func _process(delta: float) -> void:
	_keep_in_view()
	_clock += delta
	_line_left -= delta
	if _line_left<=0.:
		_line_left = 3.6
		_label.text = str(_lines.pop_front()) if not _lines.is_empty() else ""
	var out := smoothstep(0.,.9,_clock)
	if _going>0.:
		out *= 1.-smoothstep(_going,_going+.9,_clock)
		if _clock>_going+1.:
			Fx.burst(get_tree().current_scene,global_position+Vector3.UP*(5. if _free else .8),Color("ffd45a") if _free else Color("9b86ff"),30,5.)
			queue_free()
			return
	var t := _clock
	var talk := not _label.text.is_empty()
	_body.scale = Vector3(out,lerpf(.05,1.,out*out),out).max(Vector3.ONE*.02)
	_body.position.y = .10*sin(t*1.5)+(3.4*smoothstep(_going-1.2,_going+.9,_clock) if _free and _going>0. else 0.)
	_body.rotation.z = .035*sin(t*.9)
	# rabo de fumaça: cada gomo segue o de cima com atraso
	for i in _tail.size():
		var f := float(i)/_tail.size()
		_tail[i].position = Vector3(.26*sin(t*2.1-f*4.)*f,1.98-1.86*pow(f,.92),.20*cos(t*1.7-f*3.6)*f+.16*f)
		_tail[i].rotation.y = t*(1.4+f*1.8)
	_chest.rotation.y = .10*sin(t*.8)+(.08*sin(t*2.6) if talk else 0.)
	_chest.rotation.x = .04*sin(t*1.2)
	_head.rotation.y = -.7*_chest.rotation.y+.12*sin(t*.6)
	_head.rotation.x = .06*sin(t*1.9)+(-.10 if _mood=="livre" else 0.)
	_jaw.rotation.x = -(.10+.16*absf(sin(t*9.))) if talk and _line_left>.7 else -.02
	var since := t-_mood_at if not _mood.is_empty() else 99.
	var cast := (1.-smoothstep(1.1,1.8,since))*smoothstep(0.,.25,since)
	var ease := 1.-exp(-delta*9.)
	for i in 4:
		var s := -1. if i%2==0 else 1.
		var low := i>=2
		var up := Vector3(.55,0,s*.42)
		var bend := 1.05
		if low:      # braços de baixo cruzados na frente do peito
			up = Vector3(.62,0,s*.30)
			bend = 1.35
		if talk and not low:      # os de cima falam junto
			up = Vector3(.75+.30*sin(t*3.1+i*1.6),0,s*(.62+.16*sin(t*2.3+i)))
			bend = 1.25+.40*sin(t*3.7+i*2.)
		up = up.lerp(Vector3(2.7 if not low else 1.2,0,s*(.55 if not low else 1.0)),cast)
		bend = lerpf(bend,.18,cast)
		if _free and _going>0. and since>1.8:      # mão no peito, a outra se despede
			up = Vector3(.85,0,s*.1) if i!=1 else Vector3(2.75,0,.45+.25*sin(t*6.))
			bend = 1.6 if i!=1 else .25
		_arms[i].rotation = _arms[i].rotation.lerp(up,ease)
		_fore[i].rotation.x = lerpf(_fore[i].rotation.x,bend,ease)
		_fore[i].rotation.z = lerpf(_fore[i].rotation.z,-s*(.95*(1.-cast) if low else .25*(1.-cast)),ease)

## Caracol de tatuagem no plano da pele (u e v dizem para onde ele abre).
static func _curl(a: Art,at: Vector3,u: Vector3,v: Vector3,r: float,w: float,hex := TATTOO) -> void:
	var points := []
	for i in 9:
		var t := i*.72
		points.append(at+(u*cos(t)+v*sin(t))*r*(1.-i*.10))
	Beasts._stroke(a,points,w,hex)

## Contorno do Zuhr: o mesmo dos monstros, mais grosso, porque ele é grande e está sempre em cena.
func _bold(node: Node) -> void:
	if _pen==null:
		_pen = Beasts.MobVisual._flat_line().duplicate()
		_pen.set_shader_parameter("outline_px",7.)
	for hull: Node in node.find_children("InkHull","MeshInstance3D",true,false):
		(hull as MeshInstance3D).material_override = _pen

func _model() -> void:
	var paint := Art.paint()
	paint.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
	paint.stencil_flags = BaseMaterial3D.STENCIL_FLAG_WRITE
	paint.stencil_reference = Beasts.AnimeInk.MOB
	Beasts.AnimeInk.ensure_inner_lines(self)
	for i in 9:
		var f := i/9.
		_tail.append(Beasts._piece(_body,"ZuhrSmoke%d"%i,paint,func(a: Art) -> void:
			var r := lerpf(.44,.07,pow(f,.8))
			var tone := Color(SKIN).lerp(Color("cfc8ff"),f)
			Beasts._turn(a,Vector3.ZERO,[Vector2(r*.62,-.19),Vector2(r,-.06),Vector2(r*1.02,.05),Vector2(r*.70,.19)],[tone.darkened(.42).to_html(false),tone.to_html(false),tone.lightened(.12).to_html(false)],11)
			for k in 3:      # línguas de fumaça que saem em espiral
				var t := TAU*k/3.
				var d := Vector3(cos(t),0,sin(t))
				var side := Vector3(-sin(t),0,cos(t))
				Beasts._horn(a,[d*r*.8,d*r*1.18+side*r*.5+Vector3.UP*.02,d*r*1.05+side*r*1.05+Vector3.UP*.10],.085*(1.-.5*f),tone.to_html(false),"e6dcff",5)))
	var lamp := Beasts._piece(_body,"ZuhrLamp",paint,func(a: Art) -> void: Goods.lamp(a,Vector3(-.10,0,0),.52,PI/2))
	lamp.position = Vector3(0,.0,.22)
	_chest = Node3D.new()
	_chest.position.y = 2.12
	_body.add_child(_chest)
	Beasts._piece(_chest,"ZuhrChest",paint,func(a: Art) -> void:
		Beasts._turn(a,Vector3.ZERO,[Vector2(.36,-.20),Vector2(.40,.02),Vector2(.42,.24),Vector2(.60,.60),Vector2(.68,.86),Vector2(.52,1.06),Vector2(.20,1.18)],[SKIN_D,SKIN,SKIN,SKIN,SKIN_L,SKIN],14,.66)
		for s: float in [-1,1]:
			a.gem(Vector3(s*.27,.80,-.32),Vector3(.29,.20,.15),SKIN_L,9)
			a.gem(Vector3(s*.56,1.0,0),Vector3(.24,.19,.23),SKIN_L,8)
			for j in 3:
				a.gem(Vector3(s*.115,.52-.17*j,-.30+.022*j),Vector3(.105,.080,.055),[SKIN_L,"6f7de0",SKIN_L][j],7)
				Beasts._stroke(a,[Vector3(s*.02,.435-.17*j,-.335+.022*j),Vector3(s*.12,.430-.17*j,-.350+.022*j),Vector3(s*.225,.450-.17*j,-.300+.022*j)],.013,LINE)
			a.gem(Vector3(s*.24,.87,-.41),Vector3(.13,.055,.05),HIGH,7)
			a.gem(Vector3(s*.60,1.10,-.10),Vector3(.12,.06,.11),HIGH,7)
			# traços do peito, do ombro e das costelas
			Beasts._stroke(a,[Vector3(s*.03,.69,-.42),Vector3(s*.16,.605,-.455),Vector3(s*.33,.62,-.44),Vector3(s*.50,.74,-.35)],.022,LINE)
			Beasts._stroke(a,[Vector3(s*.50,.74,-.35),Vector3(s*.47,.88,-.36),Vector3(s*.40,.99,-.32)],.017,LINE)
			for j in 3:
				Beasts._stroke(a,[Vector3(s*.28,.50-.10*j,-.315),Vector3(s*.36,.47-.10*j,-.262)],.013,LINE)
			# tatuagem de contrato: sol partido no peito e caracóis até o ombro
			_curl(a,Vector3(s*.27,.80,-.475),Vector3(s,0,0),Vector3.UP,.085,.012)
			Beasts._stroke(a,[Vector3(s*.36,.80,-.468),Vector3(s*.44,.86,-.425),Vector3(s*.53,.95,-.30),Vector3(s*.60,1.10,-.215)],.013,TATTOO)
			_curl(a,Vector3(s*.60,1.04,-.225),Vector3(s*.8,0,.5),Vector3.UP,.065,.010)
			# colete aberto de carmim com barra dourada
			for j in 4:
				var y := .10+.20*j
				var w: float = [.42,.45,.52,.61,.66][j]
				var w2: float = [.45,.52,.61,.66,.52][j]
				a.quad(Vector3(s*w*.62,y,-.27-.05*j*.5),Vector3(s*w*1.05,y,-.05),Vector3(s*w2*1.05,y+.20,-.05),Vector3(s*w2*.66,y+.20,-.29-.05*j*.5),RED)
				a.quad(Vector3(s*w*1.05,y,-.05),Vector3(s*w*.72,y,.34),Vector3(s*w2*.72,y+.20,.36),Vector3(s*w2*1.05,y+.20,-.05),"8f1c30")
				a.rod(Vector3(s*w*.62,y,-.28-.05*j*.5),Vector3(s*w2*.66,y+.20,-.30-.05*j*.5),.032,.032,GOLD,5)
		Beasts._stroke(a,[Vector3(0,.93,-.36),Vector3(0,.72,-.435),Vector3(0,.45,-.345),Vector3(0,.13,-.300)],.018,LINE)
		# costas do colete, coladas no corpo, com o sol de Zahra bordado e a espinha marcada
		for j in 4:
			var y := .10+.20*j
			var z0: float = [.300,.335,.385,.435,.480][j]
			var z1: float = [.300,.335,.385,.435,.480][j+1]
			var w0: float = [.26,.30,.35,.40,.42][j]
			var w1: float = [.26,.30,.35,.40,.42][j+1]
			for s: float in [-1,1]:
				a.quad(Vector3(0,y,z0+.02),Vector3(s*w0,y,z0-.05),Vector3(s*w1,y+.20,z1-.05),Vector3(0,y+.20,z1+.02),RED if s>0 else "9c2034")
		Beasts._stroke(a,[Vector3(0,.12,.335),Vector3(0,.45,.405),Vector3(0,.88,.515)],.016,LINE)
		for i in 12:
			var t := TAU*i/12.
			var d := Vector3(cos(t),sin(t),0)
			Beasts._stroke(a,[Vector3(0,.62,.462)+d*.10,Vector3(0,.62,.462)+d*(.20 if i%2 else .155)],.016,TATTOO)
			Beasts._stroke(a,[Vector3(0,.62,.462)+d*.085,Vector3(0,.62,.462)+Vector3(cos(t+.52),sin(t+.52),0)*.085],.014,TATTOO)
		for s: float in [-1,1]:
			Beasts._stroke(a,[Vector3(s*.10,.90,.475),Vector3(s*.30,.80,.415),Vector3(s*.45,.88,.300)],.018,LINE)
			_curl(a,Vector3(s*.55,.98,.270),Vector3(s,0,-.4),Vector3.UP,.075,.012)
		# faixa na cintura, com o nó e as pontas
		Beasts._turn(a,Vector3(0,-.08,0),[Vector2(.38,-.12),Vector2(.46,-.04),Vector2(.47,.06),Vector2(.41,.14)],[GOLD,"d98f24",GOLD],14,.72)
		a.gem(Vector3(0,-.08,-.34),Vector3(.13,.11,.07),"24c0b4",8)
		for s: float in [-1,1]:
			a.quad(Vector3(s*.05,-.16,-.34),Vector3(s*.17,-.14,-.32),Vector3(s*.24,-.60,-.36),Vector3(s*.09,-.66,-.38),"d98f24" if s>0 else GOLD)
		# gola larga com pedras e corrente quebrada do contrato
		Beasts._turn(a,Vector3(0,1.02,-.02),[Vector2(.70,-.13),Vector2(.74,-.08),Vector2(.55,.05),Vector2(.26,.16)],[GOLD,"1f6f9c",GOLD],16,.78,Basis(Vector3.RIGHT,-.16))
		for i in 7:
			var t := PI*(1.10+.80*i/6.)
			a.gem(Vector3(cos(t)*.62,.955+.035*absf(i-3),sin(t)*.50-.03),Vector3(.050,.065,.045),"24c0b4" if i%2 else "ff5a4a",6)
		for i in 5:
			a.box(Vector3(.40+.03*sin(i*2.),.86-.105*i,-.50+.028*i),Vector3(.075,.10,.028),"9aa0b8" if i%2 else "c3c8da",i*.8))
	_head = Node3D.new()
	_head.position = Vector3(0,1.22,-.02)
	_chest.add_child(_head)
	Beasts._piece(_head,"ZuhrHead",paint,func(a: Art) -> void:
		a.rod(Vector3(0,-.12,0),Vector3(0,.12,-.01),.16,.15,SKIN_D,9)
		a.gem(Vector3(0,.34,-.01),Vector3(.265,.31,.27),SKIN,12)
		a.gem(Vector3(0,.20,-.10),Vector3(.20,.17,.19),SKIN,10)
		for s: float in [-1,1]:
			Beasts._glare(a,Vector3(s*.105,.355,-.225),s,.050,"ffb52e","fff8d0","2a1d5c",.30)
			a.gem(Vector3(s*.145,.25,-.205),Vector3(.075,.055,.06),SKIN_L,7)
			# orelha pontuda com argola
			Beasts._horn(a,[Vector3(s*.24,.30,.0),Vector3(s*.35,.38,.03),Vector3(s*.45,.54,.08)],.075,SKIN,SKIN_L,6)
			for i in 8:
				var t := TAU*i/8.
				var v := TAU*(i+1)/8.
				a.rod(Vector3(s*.31,.20,.02)+Vector3(0,cos(t),sin(t))*.065,Vector3(s*.31,.20,.02)+Vector3(0,cos(v),sin(v))*.065,.014,.014,GOLD,4)
			# bigode comprido que termina em caracol
			Beasts._horn(a,[Vector3(s*.03,.175,-.295),Vector3(s*.15,.150,-.300),Vector3(s*.27,.19,-.235),Vector3(s*.30,.28,-.20)],.034,"1c1440","3a2a78",5)
			# sobrancelha de deboche: uma alta, outra baixa
			var lift := .055 if s>0 else 0.
			Beasts._stroke(a,[Vector3(s*.030,.432+lift*.4,-.275),Vector3(s*.110,.478+lift,-.262),Vector3(s*.205,.452+lift,-.205)],.030,LINE)
			Beasts._stroke(a,[Vector3(s*.055,.300,-.300),Vector3(s*.115,.275,-.290),Vector3(s*.180,.300,-.245)],.011)      # olheira
			Beasts._stroke(a,[Vector3(s*.055,.235,-.305),Vector3(s*.130,.190,-.285),Vector3(s*.165,.110,-.225)],.014)      # sulco do riso
			Beasts._stroke(a,[Vector3(s*.215,.205,-.170),Vector3(s*.170,.150,-.215),Vector3(s*.150,.080,-.200)],.011,LINE)
			a.gem(Vector3(s*.150,.268,-.232),Vector3(.050,.026,.035),HIGH,6)
			_curl(a,Vector3(s*.205,.225,-.205),Vector3(s*.6,0,.5),Vector3.UP,.040,.007)
			Beasts._stroke(a,[Vector3(s*.27,.33,-.02),Vector3(s*.34,.39,.0),Vector3(s*.40,.48,.035)],.012,LINE)
		a.gem(Vector3(0,.275,-.285),Vector3(.050,.085,.075),SKIN_L,7)
		a.gem(Vector3(0,.300,-.340),Vector3(.016,.050,.022),HIGH,5)
		Beasts._stroke(a,[Vector3(-.060,.215,-.325),Vector3(0,.200,-.362),Vector3(.060,.215,-.325)],.012,LINE)
		# turbante em voltas cruzadas, broche, pluma e a chama do topo
		for i in 5:
			var rot := Basis(Vector3.RIGHT,-.10+.05*i)*Basis(Vector3.BACK,.26*(1. if i%2 else -1.))
			var r: float = [.285,.315,.310,.265,.19][i]
			Beasts._turn(a,Vector3(0,.475+.062*i,.015),[Vector2(r*.90,-.055),Vector2(r*1.03,-.02),Vector2(r*1.03,.03),Vector2(r*.84,.07)],["6d1226",RED if i%2 else "e2566a","6d1226"],13,1.05,rot)
			var fold := []
			for k in 9:      # vinco entre as voltas do pano
				var t := lerpf(PI,TAU,k/8.)
				fold.append(Vector3(0,.475+.062*i,.015)+rot*Vector3(cos(t)*r*1.02,-.058,sin(t)*r*1.02*1.05))
			Beasts._stroke(a,fold,.013,LINE)
		a.gem(Vector3(0,.79,.02),Vector3(.16,.12,.16),"d9485a",10)
		a.gem(Vector3(0,.565,-.315),Vector3(.085,.105,.05),GOLD,8)
		a.gem(Vector3(0,.565,-.352),Vector3(.050,.066,.035),"24c0b4",7)
		for i in 7:      # pluma
			var f := i/6.
			var o := Vector3(.02,.64+.42*f,-.32+.20*f*f)
			for s: float in [-1,1]:
				a.tri(o,o+Vector3(s*.11*sin(PI*(f*.8+.2)),.10,.03),o+Vector3(0,.11,.03),"fff2d8" if i%2 else "9fe6ff"))
	_jaw = Beasts._piece(_head,"ZuhrJaw",paint,func(a: Art) -> void:
		a.gem(Vector3(0,-.02,-.12),Vector3(.145,.065,.115),SKIN,9)
		a.box(Vector3(0,.018,-.17),Vector3(.15,.028,.06),"fff6e0")
		# barba em ponta, trançada, com anéis de ouro
		Beasts._horn(a,[Vector3(0,-.05,-.17),Vector3(0,-.20,-.23),Vector3(0,-.38,-.21),Vector3(.02,-.54,-.27)],.105,"1c1440","5a45b8",8)
		for y: float in [-.18,-.34]:
			a.rod(Vector3(0,y,-.225),Vector3(0,y-.035,-.225),.082+.10*(y+.18),.080+.10*(y+.18),GOLD,8))
	_jaw.position = Vector3(0,.145,-.05)
	for i in 4:
		var s := -1. if i%2==0 else 1.
		var low := i>=2
		var arm := Beasts._piece(_chest,"ZuhrArm%d"%i,paint,func(a: Art) -> void:
			a.rod(Vector3.ZERO,Vector3(0,-.46,0),.135,.095,SKIN,8)
			a.gem(Vector3(0,-.20,-.03),Vector3(.155,.19,.145),SKIN_L,8)
			a.gem(Vector3(0,-.15,-.145),Vector3(.060,.085,.030),HIGH,6)
			for k: float in [-1,1]:
				Beasts._stroke(a,[Vector3(k*.075,-.05,-.125),Vector3(k*.120,-.17,-.115),Vector3(k*.085,-.30,-.105)],.015,LINE)
			Beasts._stroke(a,[Vector3(-.10,-.265,-.115),Vector3(0,-.245,-.165),Vector3(.10,-.265,-.115)],.011,TATTOO)
			_curl(a,Vector3(0,-.18,-.180),Vector3.RIGHT,Vector3.UP,.045,.008)
			Beasts._turn(a,Vector3(0,-.33,0),[Vector2(.118,-.035),Vector2(.145,0),Vector2(.118,.035)],[GOLD],10))
		arm.position = Vector3(s*(.63 if not low else .56),1.0 if not low else .66,-.02 if not low else -.06)
		_arms.append(arm)
		var fore := Beasts._piece(arm,"ZuhrFore%d"%i,paint,func(a: Art) -> void:
			a.gem(Vector3.ZERO,Vector3(.10,.10,.10),SKIN,7)
			a.rod(Vector3.ZERO,Vector3(0,-.42,0),.115,.075,SKIN,8)
			Beasts._stroke(a,[Vector3(.035,-.03,-.110),Vector3(.055,-.13,-.098),Vector3(.030,-.22,-.095)],.013,LINE)
			Beasts._stroke(a,[Vector3(-.045,-.02,-.105),Vector3(-.055,-.12,-.095),Vector3(-.030,-.21,-.095)],.010,LINE)
			Beasts._turn(a,Vector3(0,-.33,0),[Vector2(.090,-.10),Vector2(.125,-.07),Vector2(.120,.07),Vector2(.105,.10)],["c98420",GOLD,"c98420"],10)
			a.box(Vector3(0,-.33,-.118),Vector3(.07,.09,.03),"24c0b4",0,PI/4)
			a.gem(Vector3(0,-.50,-.01),Vector3(.095,.105,.055),SKIN_L,8)
			for j in 4:
				var root := Vector3((j-1.5)*.044,-.575,-.01)
				a.rod(root,root+Vector3((j-1.5)*.010,-.10,-.03),.026,.022,SKIN_L,5)
				a.rod(root+Vector3((j-1.5)*.010,-.10,-.03),root+Vector3((j-1.5)*.012,-.17,-.075),.022,.008,PALE if j==1 else SKIN_L,5)
			a.rod(Vector3(-s*.075,-.48,-.02),Vector3(-s*.125,-.60,-.06),.028,.012,SKIN_L,5))
		fore.position.y = -.46
		_fore.append(fore)

## Os quatro pedidos que ficam no ar em volta dele.
static func token(id: String) -> Node3D:
	var root := Node3D.new()
	var a := Art.new()
	var c := Vector3(0,1.25,0)
	match id:
		"ouro":
			for i in 9:
				var o := c+Vector3(.17*cos(i*2.2),-.22+.055*i,.17*sin(i*2.2))
				var tilt := Basis(Vector3(cos(i*1.3),0,sin(i*1.3)),.35)
				a.taper(o,Vector2.ONE*.19,Vector2.ONE*.19,.05,GOLD if i%2 else "ffd56a",12,0,tilt)
				a.taper(o+tilt.y*.05,Vector2.ONE*.12,Vector2.ONE*.12,.012,"c98420",8,0,tilt)
		"saber":
			for s: float in [-1,1]:      # livro aberto
				var rot := Basis(Vector3.BACK,s*.30)
				a.taper(c+rot*Vector3(s*.21,-.05,0),Vector2(.30,.40)*.7071,Vector2(.30,.40)*.7071,.05,"24407c",4,PI/4,rot)
				a.taper(c+rot*Vector3(s*.20,.0,0),Vector2(.27,.36)*.7071,Vector2(.25,.35)*.7071,.07,"fff2d8",4,PI/4,rot)
				for j in 4:
					a.box(c+rot*Vector3(s*.20,.075,-.12+.08*j),Vector3(.22,.008,.018),"6e5a86",0,-s*.30)
			a.gem(c+Vector3.UP*.34,Vector3(.09,.15,.09),"8fe8ff",6)
		"vida":
			Goods.lathe(a,c-Vector3.UP*.30,[Vector2(.10,0),Vector2(.21,.10),Vector2(.24,.24),Vector2(.16,.38),Vector2(.07,.46),Vector2(.07,.56),Vector2(.11,.58),Vector2(.0,.60)],["ff5a6a","ff5a6a","e23a50","e9b8c0",PALE,GOLD,GOLD],12)
			for k in 5:      # folhas saindo do gargalo
				var t := TAU*k/5.
				var d := Vector3(cos(t),.9,sin(t))*.20
				a.tri(c+Vector3.UP*.28,c+Vector3.UP*.28+d*.6+Vector3(-sin(t),0,cos(t))*.06,c+Vector3.UP*.28+d,"5cb36a")
				a.tri(c+Vector3.UP*.28,c+Vector3.UP*.28+d,c+Vector3.UP*.28+d*.6-Vector3(-sin(t),0,cos(t))*.06,"4e9a48")
		"livre":
			for s: float in [-1,1]:      # algema de ouro aberta, partida ao meio
				for i in 7:
					var u := lerpf(-1.25,1.25,i/7.)
					var v := lerpf(-1.25,1.25,(i+1)/7.)
					var o := c+Vector3(s*.07,s*.05,0)
					a.rod(o+Vector3(s*cos(u),sin(u),0)*.25,o+Vector3(s*cos(v),sin(v),0)*.25,.055,.055,GOLD if i%2 else "ffd56a",7)
				a.box(c+Vector3(s*.40,-.12,0),Vector3(.13,.075,.045),"c3c8da",0,s*.6)
				a.box(c+Vector3(s*.50,-.20,0),Vector3(.11,.065,.045),"9aa0b8",0,s*1.1)
			a.gem(c,Vector3(.07,.12,.07),"fff6c0",6)
	var mesh := a.finish(root,"Token")
	mesh.position = Vector3.ZERO
	return root

## O que cada desejo faz no ar em volta de quem pediu.
static func wonder(id: String,player: Node3D) -> void:
	var scene := player.get_tree().current_scene
	match id:
		"ouro": _rain(player,"coin",3.2)
		"vida": _rain(player,"water",34.)
		"saber":
			for i in 3:
				Fx.burst(scene,player.global_position+Vector3.UP*(.5+.6*i),Color("8fe8ff"),16,3.)
		"livre":
			for i in 4:
				Fx.burst(scene,player.global_position+Vector3.UP*(.5+.6*i),Color("ffd45a"),18,3.4)

## Moedas que caem do céu, ou a nuvem teimosa que segue a pessoa molhando tudo.
static func _rain(player: Node3D,kind: String,seconds: float) -> void:
	var coin := kind=="coin"
	var root := Node3D.new()
	root.name = "Rain_"+kind
	root.position.y = 5.6 if coin else 3.7
	player.add_child(root)
	var a := Art.new()
	var hold := Node3D.new()
	if coin:
		a.taper(Vector3.ZERO,Vector2.ONE*.13,Vector2.ONE*.13,.035,"ffcf4a",10)
	else:
		a.rod(Vector3.ZERO,Vector3.UP*.24,.004,.017,"a8dcff",5)
	var mesh := a.finish(hold,"Gota").mesh
	hold.free()
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 2.2 if coin else .62
	m.direction = Vector3.DOWN
	m.spread = 4.
	m.gravity = Vector3(0,-14.,0)
	m.initial_velocity_min = .5
	m.initial_velocity_max = 2.
	if coin:
		m.angular_velocity_min = -500.
		m.angular_velocity_max = 500.
	var p := GPUParticles3D.new()
	p.amount = 70 if coin else 46
	p.lifetime = .85 if coin else .68
	p.process_material = m
	p.draw_pass_1 = mesh
	p.material_override = Art.paint()
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-4,-7,-4),Vector3(8,9,8))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	if not coin:
		var cloud := Art.new()
		for i in 8:
			var t := i*2.4
			var far := .16+.11*i if i>0 else 0.
			var r := .40-.022*i
			cloud.gem(Vector3(cos(t)*far,.10+.10*sin(i*1.9),sin(t)*far*.75),Vector3(r,r*.72,r),["dfe6f4","c3cde4","eef3fb"][i%3],9)
		var drawn := cloud.finish(root,"Nuvem")
		drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var end := root.create_tween()
	end.tween_interval(seconds)
	end.tween_callback(func() -> void: p.emitting = false)
	end.tween_property(root,"scale",Vector3.ONE*.02,.7)
	end.tween_callback(root.queue_free)

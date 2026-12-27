extends RefCounted
## Os três bichos que rondam a miragem: Basilisco de Vidro, Abutre-Rei e Djinn Renegado.
## Usa as peças, o contorno e o ritmo de desert_beasts.gd, que chama este arquivo pelos nomes.
const Beasts = preload("res://scripts/enemies/desert_beasts.gd")
const Art = preload("res://scripts/world/desert_mesh.gd")
const Low = preload("res://scripts/core/low_poly.gd")
const INK := "21182b"
const PALE := "ffe8ac"
const GOLD := "f5a435"
const GLASS := ["2f9f96","58d6c4","a8fff0"]

static func build(rig: Dictionary,mat: Material) -> void:
	match rig.kind:
		"glass_basilisk": _basilisk(rig,mat)
		"bone_vulture": _vulture(rig,mat)
		"mirage_djinn": _djinn(rig,mat)

static func move(rig: Dictionary,p: Dictionary) -> void:
	match rig.kind:
		"glass_basilisk": _move_basilisk(rig,p)
		"bone_vulture": _move_vulture(rig,p)
		"mirage_djinn": _move_djinn(rig,p)

## Lasca de vidro fundido: base de areia queimada, corpo verde e ponta quase branca.
static func _shard(a: Art,at: Vector3,way: Vector3,r: float) -> void:
	var mid := at+way*.55
	a.rod(at-way*.08,at+way*.16,r*1.25,r*1.05,"6b4630",5)
	a.rod(at+way*.12,mid,r,r*.82,GLASS[0],5)
	a.rod(mid,at+way*.80,r*.82,r*.48,GLASS[1],5)
	a.rod(at+way*.80,at+way,r*.48,.004,GLASS[2],5)

# --- Basilisco de Vidro -----------------------------------------------------------

static func _basilisk(rig: Dictionary,mat: Material) -> void:
	var body: Node3D = rig.body
	body.position.y = .72
	rig.bar = 2.25
	Beasts._piece(body,"BasiliskTrunk",mat,func(a: Art) -> void:
		var rot := Basis(Vector3.RIGHT,PI/2)
		# tronco largo e baixo; +y do perfil vira +z
		Beasts._turn(a,Vector3.ZERO,[Vector2(.22,-.98),Vector2(.47,-.72),Vector2(.56,-.36),Vector2(.50,.06),Vector2(.46,.40),Vector2(.38,.74),Vector2(.20,.98)],[["8a5230","9c6238"],["7a4630","8f5733"],["8a5230","a0683c"],["7a4630","8f5733"],["8a5230","9c6238"],"7a4630"],14,.78,rot)
		a.gem(Vector3(0,-.20,-.05),Vector3(.40,.26,.82),"e8c48c",12)
		for i in 7:      # escudos da barriga
			a.box(Vector3(0,-.445+.012*absf(i-3),-.62+.20*i),Vector3(.44-.03*absf(i-3),.06,.15),"f3d9a4" if i%2 else "d9ae74")
		for s: float in [-1,1]:
			a.gem(Vector3(s*.42,.06,-.62),Vector3(.24,.25,.29),"9c6238",9)
			a.gem(Vector3(s*.36,.05,.52),Vector3(.22,.26,.31),"9c6238",9)
			for i in 9:      # escamas em telha nos flancos
				var z := -.70+.17*i
				a.rod(Vector3(s*.44,.16-.05*float(i%2),z),Vector3(s*.60,.10-.05*float(i%2),z+.17),.085,.012,"b9713c" if i%2 else "6b3b2a",5)
			for i in 4:      # veios de vidro acesos por dentro
				var z := -.52+.30*i
				a.rod(Vector3(s*.40,.24,z),Vector3(s*.52,.02,z+.10),.026,.018,GLASS[1],5)
				a.rod(Vector3(s*.52,.02,z+.10),Vector3(s*.46,-.18,z+.03),.018,.005,GLASS[2],4)
		for i in 6:      # crista de lascas, maior no meio
			var f := i/5.
			var high := .50+.42*sin(PI*(.15+.75*f))
			_shard(a,Vector3(.05*sin(i*2.),.34,-.66+.27*i),Vector3(.10*sin(i*2.6),high,.24),.105)
			for s: float in [-1,1]:
				_shard(a,Vector3(s*.20,.30,-.56+.27*i),Vector3(s*.24,high*.60,.20),.068))
	# pescoço e cabeça de lagarto-rei
	var neck := Low.group("BasiliskNeck",body,Vector3(0,.10,-.84))
	rig.neck = neck
	Beasts._piece(neck,"BasiliskThroat",mat,func(a: Art) -> void:
		a.rod(Vector3(0,-.05,.18),Vector3(0,.18,-.34),.36,.25,"8a5230",10)
		a.rod(Vector3(0,-.13,.12),Vector3(0,.07,-.36),.29,.19,"e8c48c",9)
		for i in 3:
			_shard(a,Vector3(0,.30+.07*i,.02-.15*i),Vector3(0,.30-.04*i,.17),.062))
	var head := Low.group("BasiliskHead",neck,Vector3(0,.20,-.40))
	rig.head = head
	Beasts._piece(head,"BasiliskSkull",mat,func(a: Art) -> void:
		a.gem(Vector3(0,.04,-.06),Vector3(.30,.21,.31),"9c6238",11)
		a.gem(Vector3(0,.0,-.34),Vector3(.215,.135,.30),"8a5230",10)
		a.gem(Vector3(0,.075,-.42),Vector3(.13,.075,.20),"b9713c",8)
		for s: float in [-1,1]:
			Beasts._glare(a,Vector3(s*.215,.115,-.205),s,.078,"3cf2d2","f2fffa","4a2418",.42)
			a.gem(Vector3(s*.075,.055,-.605),Vector3(.038,.030,.045),INK,6)
			Beasts._horn(a,[Vector3(s*.17,.20,-.02),Vector3(s*.30,.42,.10),Vector3(s*.30,.60,.32),Vector3(s*.18,.68,.54)],.085,"4a2a20",PALE,7)
			Beasts._horn(a,[Vector3(s*.26,.02,.02),Vector3(s*.44,.06,.10),Vector3(s*.52,.16,.28)],.065,"4a2a20",PALE,6)
			for i in 6:      # dentes de cima
				var z := -.12-.085*i
				a.rod(Vector3(s*(.205-.018*i),-.055,z),Vector3(s*(.200-.018*i),-.165-.03*float(i%2),z-.015),.024,.003,"fff4d0",4)
		_shard(a,Vector3(0,.16,-.30),Vector3(0,.34,-.10),.060))
	rig.jaw = Beasts._piece(head,"BasiliskJaw",mat,func(a: Art) -> void:
		a.gem(Vector3(0,-.035,-.22),Vector3(.185,.070,.29),"7a4630",10)
		a.gem(Vector3(0,.005,-.20),Vector3(.135,.040,.22),"c23a48",8)
		for s: float in [-1,1]:
			for i in 5:
				var z := -.10-.085*i
				a.rod(Vector3(s*(.155-.018*i),.0,z),Vector3(s*(.150-.018*i),.105,z),.020,.003,"fff4d0",4)
			a.rod(Vector3(s*.02,.03,-.34),Vector3(s*.055,.05,-.58),.018,.004,"ff5a6a",4))
	rig.jaw.position = Vector3(0,-.07,-.05)
	# leque de vidro que abre no olhar que prende
	rig.frill = []
	for s: float in [-1,1]:
		var fan := Beasts._piece(neck,"BasiliskFrill%d"%int(s),mat,func(a: Art) -> void:
			var tips := []
			for i in 6:
				var t := lerpf(-.75,1.25,i/5.)
				tips.append(Vector3(s*cos(t)*(.86-.05*absf(i-2.5)),sin(t)*.86,.14))
			for i in 6:
				a.rod(Vector3(s*.06,0,0),tips[i]*.86,.034,.018,"6b3b2a",5)
				_shard(a,tips[i]*.78,tips[i]*.34,.042)
				if i<5:
					var p: Vector3 = tips[i]*.80
					var q: Vector3 = tips[i+1]*.80
					var m := (p+q)*.44
					a.tri(Vector3(s*.06,0,0),p,m,"2a8f8a")
					a.tri(Vector3(s*.06,0,0),m,q,"43b8aa")
					a.tri(p,(p+q)*.5*1.04,m,"ffb84a")
					a.tri((p+q)*.5*1.04,q,m,"ff8a3c"))
		fan.position = Vector3(s*.16,.14,-.12)
		rig.frill.append(fan)
	# cauda em gomos, com um porrete de lascas na ponta
	rig.tail = []
	var root: Node3D = Low.group("BasiliskTail",body,Vector3(0,.02,.90))
	for i in 7:
		var seg := Beasts._piece(root,"BasiliskTail%d"%i,mat,func(a: Art) -> void:
			var r := .27*pow(1.-i/7.6,.9)
			var r2 := .27*pow(1.-(i+1)/7.6,.9)
			a.rod(Vector3(0,0,-.04),Vector3(0,0,.34),r,r2,"8a5230" if i%2 else "7a4630",10)
			a.rod(Vector3(0,-r*.35,-.02),Vector3(0,-r2*.35,.32),r*.78,r2*.78,"e0b87c",7)
			if i<6:
				_shard(a,Vector3(0,r*.75,.10),Vector3(0,.34-.035*i,.15),.060-.004*i)
			else:
				for k in 7:
					var t := TAU*k/7.
					_shard(a,Vector3(cos(t)*.05,sin(t)*.05,.26),Vector3(cos(t)*.30,sin(t)*.30,.20+.10*float(k%2)),.062)
				_shard(a,Vector3(0,0,.30),Vector3(0,.04,.42),.075))
		if i>0:
			seg.position.z = .33
		root = seg
		rig.tail.append(seg)
	# quatro patas de lagarto: coxa para fora, canela para baixo, garras de vidro
	rig.shins = []
	for i in 4:
		var s := -1. if i%2==0 else 1.
		var front := i<2
		var leg := Beasts._piece(body,"BasiliskThigh%d"%i,mat,func(a: Art) -> void:
			var knee := Vector3(s*.40,.02,-.06 if front else .10)
			a.rod(Vector3.ZERO,knee,.17,.115,"8a5230",8)
			a.gem(knee*.45,Vector3(.23,.17,.18),"9c6238",8)
			a.gem(knee,Vector3(.125,.12,.125),"6b3b2a",7)
			_shard(a,knee+Vector3(s*.04,.06,0),Vector3(s*.14,.24,.08),.050))
		leg.position = Vector3(s*.34,-.06,-.56 if front else .54)
		var shin := Beasts._piece(leg,"BasiliskShin%d"%i,mat,func(a: Art) -> void:
			var foot := Vector3(s*.10,-.60,-.10 if front else -.04)
			a.rod(Vector3.ZERO,foot,.115,.085,"7a4630",8)
			a.gem(foot,Vector3(.14,.07,.17),"8a5230",8)
			for k in 4:      # escamas na canela
				var o := foot*(.22+.19*k)
				a.rod(o+Vector3(s*.055,.05,-.055),o+Vector3(s*.115,-.09,-.095),.062-.006*k,.010,"b9713c" if k%2 else "6b3b2a",5)
			for k in 4:
				var d := Vector3(sin((k-1.5)*.42+s*.18),0,-cos((k-1.5)*.42))
				a.rod(foot+d*.08,foot+d*.24+Vector3.UP*.02,.045,.034,"9c6238",5)
				Beasts._horn(a,[foot+d*.24+Vector3.UP*.02,foot+d*.33+Vector3.UP*.02,foot+d*.40-Vector3.UP*.05],.034,GLASS[0],GLASS[2],5))
		shin.position = Vector3(s*.40,.02,-.06 if front else .10)
		rig.legs.append([leg,0. if i in [0,3] else PI,s])
		rig.shins.append(shin)

static func _move_basilisk(rig: Dictionary,p: Dictionary) -> void:
	var body: Node3D = rig.body
	var stare: bool = p.shape=="cone"
	Beasts._crawl(rig,p)
	# lagarto anda em S: ombro e quadril torcem ao contrário, a cauda atrasa
	body.position.y = .72+.012*sin(p.t*2.)+.03*absf(sin(p.phase))*p.stride-(.12*p.u if p.wind else (.05 if p.strike else 0.))
	Beasts._go(body,"y",.16*sin(p.phase)*p.stride,Beasts._k(p,9.))
	Beasts._go(body,"x",(-.20*p.u if stare else .15*p.u) if p.wind else (.18 if p.strike and not stare else 0.),Beasts._k(p,14.))
	Beasts._go(body,"z",clampf(-p.spin*.05,-.18,.18),Beasts._k(p,7.))
	Beasts._go(rig.neck,"y",-.24*sin(p.phase)*p.stride+clampf(p.spin*.11,-.5,.5)+.10*sin(p.t*.8)*(1.-p.stride),Beasts._k(p,9.))
	Beasts._go(rig.neck,"x",.38*p.u if p.wind and stare else (.55*p.u if p.wind else (-.42 if p.strike else .06*sin(p.t*1.3))),Beasts._k(p,22. if p.strike else 9.))
	Beasts._go(rig.head,"x",-.22*p.u if p.wind else (.12 if p.strike else -.05*sin(p.t*1.3)),Beasts._k(p,12.))
	Beasts._go(rig.head,"z",.10*sin(p.t*.9)*(1.-p.stride),Beasts._k(p,5.))
	Beasts._go(rig.jaw,"x",-(.62*p.u+.05*sin(p.t*36.)*p.u if p.wind else (.80 if p.strike else .05+.07*maxf(0.,sin(p.t*1.9)))),Beasts._k(p,18.))
	for i in 2:
		var s := -1. if i==0 else 1.
		var open: float = 1. if p.wind or p.strike else .10+.05*sin(p.t*1.6)
		var fan: Node3D = rig.frill[i]
		Beasts._go(fan,"y",s*lerpf(-1.25,-.12,open)+(.05*sin(p.t*44.)*p.u if p.wind else 0.),Beasts._k(p,11.))
		var big := lerpf(.62,1.12,open)
		fan.scale = fan.scale.lerp(Vector3.ONE*big,Beasts._k(p,10.))
	for i in rig.tail.size():
		var f: float = float(i)/(rig.tail.size()-1)
		var lash: float = (.20*sin(p.t*11.-f*3.)*p.u if p.wind else 0.)
		Beasts._go(rig.tail[i],"y",.10*sin(p.t*1.5-f*2.8)+.17*sin(p.phase-1.2-f*2.6)*p.stride-clampf(p.spin*.07,-.30,.30)+lash,Beasts._k(p,8.-3.*f))
		var hang: float = [-.12,-.06,.03,.05,.08,.09,.10][i]
		Beasts._go(rig.tail[i],"x",-hang-(.10+.06*f if p.wind else (-.05 if p.strike else 0.)),Beasts._k(p,9.))

# --- Abutre-Rei -------------------------------------------------------------------

static func _vulture(rig: Dictionary,mat: Material) -> void:
	var body: Node3D = rig.body
	body.position.y = 1.75
	rig.bar = 3.35
	Beasts._piece(body,"VultureBody",mat,func(a: Art) -> void:
		var rot := Basis(Vector3.RIGHT,PI/2-.30)
		Beasts._turn(a,Vector3.ZERO,[Vector2(.16,-.62),Vector2(.38,-.44),Vector2(.46,-.12),Vector2(.40,.24),Vector2(.26,.54),Vector2(.10,.74)],[["3a2744","2c1d36"],["33223d","45304f"],["2c1d36","3a2744"],["33223d","2c1d36"],"241830"],12,.92,rot)
		for row in 4:      # penas do peito e das costas em telha, com ponta gasta
			for i in 7:
				var t := lerpf(-2.4,2.4,i/6.)+.2*float(row%2)
				var o := rot*Vector3(sin(t)*(.44-.05*row),-.36+.26*row,-cos(t)*.42)
				var n := o.normalized()
				a.rod(o,o+Vector3(0,-.05,.27)+n*.05,.105,.012,["4d3657","3a2744","5b4066"][(i+row)%3],5)
		for i in 15:      # gola de penas claras, espetada
			var t := TAU*i/15.
			var d := Vector3(cos(t),sin(t)*.9,-.15)
			var o := Vector3(0,.24,-.50)
			a.rod(o+d*.17,o+d*(.40+.07*float(i%3)),.085,.008,"e9d6b0" if i%2 else "c9ab7c",5)
		# colar de rei morto
		for i in 7:
			var t := PI*(1.08+.84*i/6.)
			a.gem(Vector3(cos(t)*.36,.18+sin(t)*.34,-.66),Vector3(.055,.075,.035),GOLD if i%2 else "18c7bd",6))
	var neck := Low.group("VultureNeck",body,Vector3(0,.24,-.52))
	rig.neck = neck
	Beasts._piece(neck,"VultureThroat",mat,func(a: Art) -> void:      # pescoço pelado em S
		Beasts._horn(a,[Vector3.ZERO,Vector3(0,.18,-.17),Vector3(0,.40,-.16),Vector3(0,.56,-.28)],.17,"8e2a34","c85a4e",9)
		for i in 5:
			a.rod(Vector3(0,.05+.09*i,-.17-.07*sin(i*.8)),Vector3(0,.02+.09*i,-.24-.07*sin(i*.8)),.055,.012,"e08a6a",5))
	var head := Low.group("VultureHead",neck,Vector3(0,.55,-.30))
	rig.head = head
	Beasts._piece(head,"VultureSkull",mat,func(a: Art) -> void:
		a.gem(Vector3(0,.04,.0),Vector3(.185,.17,.215),"b8463f",9)
		# máscara de caveira por cima da cara, com bico em gancho
		a.gem(Vector3(0,.09,-.09),Vector3(.20,.155,.19),"ecd6a4",10)
		Beasts._horn(a,[Vector3(0,.06,-.20),Vector3(0,.09,-.40),Vector3(0,.02,-.58),Vector3(0,-.15,-.63)],.125,"d8b98a","5a3a2e",8)
		for s: float in [-1,1]:
			Beasts._glare(a,Vector3(s*.125,.105,-.185),s,.055,"ff5a1c","fff2b0","8a6248",.50)
			a.gem(Vector3(s*.050,.085,-.38),Vector3(.022,.022,.040),INK,5)
			Beasts._horn(a,[Vector3(s*.12,.20,.02),Vector3(s*.24,.36,.08),Vector3(s*.22,.54,.22)],.055,"b8946a","fff0c8",6)
			a.rod(Vector3(s*.16,.02,-.10),Vector3(s*.20,-.12,-.04),.045,.008,"ecd6a4",5)
		for i in 3:      # coroa quebrada
			Beasts._horn(a,[Vector3((i-1)*.085,.20,-.06),Vector3((i-1)*.11,.33+.05*float(i==1),-.05),Vector3((i-1)*.12,.42+.12*float(i==1),-.02)],.036,"8f5f22","ffe08a",5)
		a.rod(Vector3(0,.195,-.05),Vector3(0,.235,-.05),.175,.180,GOLD,11))
	rig.jaw = Beasts._piece(head,"VultureJaw",mat,func(a: Art) -> void:
		Beasts._horn(a,[Vector3(0,0,0),Vector3(0,-.02,-.20),Vector3(0,.0,-.40)],.075,"c9a873","5a3a2e",7)
		a.rod(Vector3(0,.03,-.06),Vector3(0,.04,-.30),.030,.006,"e2485a",5))
	rig.jaw.position = Vector3(0,-.04,-.14)
	# asas em três partes: braço, antebraço e leque de remiges
	rig.fold = []
	rig.hand = []
	for s: float in [-1,1]:
		var side := int(s)
		var feather := func(a: Art,o: Vector3,way: Vector3,w: float,hex: String,tip: String) -> void:
			var across := way.cross(Vector3.UP).normalized()*w
			var lift := Vector3.UP*w*.22
			var mid := o+way*.62
			a.quad(o-across*.55,mid-across,mid+lift,o+lift,hex)
			a.quad(o+lift,mid+lift,mid+across,o+across*.55,hex)
			a.quad(o+across*.55,mid+across,mid-across,o-across*.55,"241830")
			a.tri(mid-across,o+way,mid+lift,tip)
			a.tri(mid+lift,o+way,mid+across,tip)
			a.tri(mid+across,o+way,mid-across,"241830")
			a.rod(o+lift,o+way*.94+lift*.4,w*.10,.004,"d8b98a",4)
		var arm := Beasts._piece(body,"VultureArm%d"%side,mat,func(a: Art) -> void:
			var far := Vector3(s*.62,.10,-.06)
			a.rod(Vector3.ZERO,far,.135,.095,"45304f",8)
			a.gem(far*.45,Vector3(.30,.15,.17),"5b4066",8)
			for i in 5:
				feather.call(a,far*(.10+.20*i)+Vector3(0,-.03,.06),Vector3(s*.06,-.05,.62+.06*i),.115,["3a2744","4d3657"][i%2],"6b4d78")
			for i in 4:
				feather.call(a,far*(.15+.24*i)+Vector3(0,.045,.02),Vector3(s*.05,-.01,.34),.105,"6b4d78","a8845e"))
		arm.position = Vector3(s*.30,.22,-.18)
		rig.arms.append(arm)
		var fore := Beasts._piece(arm,"VultureFore%d"%side,mat,func(a: Art) -> void:
			var far := Vector3(s*.72,-.02,-.02)
			a.rod(Vector3.ZERO,far,.095,.060,"45304f",7)
			a.gem(Vector3.ZERO,Vector3(.115,.11,.12),"d8b98a",7)
			Beasts._horn(a,[Vector3(0,.04,-.06),Vector3(s*.06,.12,-.22),Vector3(s*.03,.08,-.36)],.050,"8a6248",PALE,5)
			for i in 6:
				feather.call(a,far*(.06+.18*i)+Vector3(0,-.03,.04),Vector3(s*(.10+.03*i),-.05,.86+.05*i),.115,["33223d","45304f"][i%2],"8a6248" if i%3==0 else "5b4066")
			for i in 5:
				feather.call(a,far*(.08+.20*i)+Vector3(0,.04,.01),Vector3(s*.08,-.01,.40),.100,"6b4d78","a8845e"))
		fore.position = Vector3(s*.62,.10,-.06)
		rig.fold.append(fore)
		var hand := Beasts._piece(fore,"VultureHand%d"%side,mat,func(a: Art) -> void:
			a.rod(Vector3.ZERO,Vector3(s*.26,-.02,.0),.060,.030,"45304f",6)
			for i in 6:      # remiges abertas como dedos, com ponta de osso
				var t := lerpf(.10,1.35,i/5.)
				feather.call(a,Vector3(s*(.24-.035*i),-.02,.02*i),Vector3(s*cos(t),-.04,sin(t))*(1.12-.05*i),.082,["2c1d36","3a2744"][i%2],"ecd6a4" if i<4 else "a8845e"))
		hand.position = Vector3(s*.72,-.02,-.02)
		rig.hand.append(hand)
		# perna e garras
		var leg := Beasts._piece(body,"VultureLeg%d"%side,mat,func(a: Art) -> void:
			a.gem(Vector3(0,-.08,.02),Vector3(.15,.22,.17),"3a2744",8)
			for i in 6:
				var t := TAU*i/6.
				a.rod(Vector3(cos(t)*.10,-.16,sin(t)*.10),Vector3(cos(t)*.13,-.36,sin(t)*.13+.04),.055,.008,"4d3657",4)
			a.rod(Vector3(0,-.24,.02),Vector3(0,-.56,-.04),.050,.040,"d9a45c",6)
			for k in 4:
				var t := (k-1)*.55 if k<3 else PI
				var d := Vector3(sin(t),0,-cos(t))
				var o := Vector3(0,-.57,-.04)
				a.rod(o,o+d*.17-Vector3.UP*.02,.040,.032,"d9a45c",5)
				Beasts._horn(a,[o+d*.17-Vector3.UP*.02,o+d*.27-Vector3.UP*.06,o+d*.28-Vector3.UP*.19],.036,"3a2630",PALE,5))
		leg.position = Vector3(s*.17,-.24,.14)
		rig.legs.append(leg)
	rig.fan = Beasts._piece(body,"VultureTail",mat,func(a: Art) -> void:
		for i in 7:
			var t := (i-3)*.17
			var way := Vector3(sin(t),-.12,cos(t))*(.92-.05*absf(i-3))
			var o := Vector3((i-3)*.035,.0,0)
			var across := way.cross(Vector3.UP).normalized()*.085
			a.quad(o-across*.5,o+way*.7-across,o+way*.7+across,o+across*.5,["3a2744","4d3657"][i%2])
			a.tri(o+way*.7-across,o+way,o+way*.7+across,"ecd6a4" if i%2 else "8a6248")
			a.rod(o,o+way*.95,.012,.003,"d8b98a",4))
	rig.fan.position = Vector3(0,-.14,.56)

static func _move_vulture(rig: Dictionary,p: Dictionary) -> void:
	var body: Node3D = rig.body
	var dive: bool = p.shape=="line"
	var rain: bool = p.shape=="circle"
	# bate forte, plana, bate de novo; ao armar sobe e abre tudo
	var rate := 6.2 if p.stride>.3 else 4.6
	if p.wind:
		rate = 11. if rain else 7.5
	rig.beat = float(rig.get("beat",0.))+float(p.dt)*rate
	var beat: float = rig.beat
	var glide: float = smoothstep(.2,.8,.5+.5*sin(p.t*.75))*float(not p.wind)*(1.-.6*float(p.strike))
	var flap := sin(beat)*(1.-.72*glide)
	var high: float = 1.75+.10*sin(p.t*1.1)-.13*cos(beat)*(1.-glide)
	if p.wind:
		high += (.75 if dive else .45)*smoothstep(0.,.8,p.u)
	elif p.strike:
		high -= .95 if dive else .15
	rig.high = lerpf(float(rig.get("high",high)),high,Beasts._k(p,16. if p.strike else 6.))
	body.position.y = rig.high
	var pitch: float = -.10-.22*p.stride
	if p.wind:
		pitch = .46*p.u if dive else .30*p.u
	elif p.strike:
		pitch = -.62 if dive else -.10
	Beasts._go(body,"x",pitch,Beasts._k(p,13.))
	Beasts._go(body,"z",clampf(-p.spin*.20,-.60,.60)+.04*sin(p.t*.9),Beasts._k(p,5.))
	for i in 2:
		var s := -1. if i==0 else 1.
		var up := .16+.62*flap
		var out := .10+.42*sin(beat-.75)*(1.-.7*glide)
		var tip := .06+.38*sin(beat-1.45)*(1.-.6*glide)
		var back := 0.
		if p.wind and dive:      # recolhe as asas para mergulhar
			back = .75*smoothstep(.35,1.,p.u)
			up = lerpf(up,.70,p.u)
		elif p.strike and dive:
			back = 1.05
			up = .25
			out = -.15
		Beasts._go(rig.arms[i],"z",s*up,Beasts._k(p,24.))
		Beasts._go(rig.arms[i],"y",-s*back*.65,Beasts._k(p,14.))
		Beasts._go(rig.fold[i],"z",s*out,Beasts._k(p,20.))
		Beasts._go(rig.fold[i],"y",-s*(back*.9+.12*maxf(0.,flap)),Beasts._k(p,14.))
		Beasts._go(rig.hand[i],"z",s*tip,Beasts._k(p,16.))
		Beasts._go(rig.hand[i],"y",-s*back*.7,Beasts._k(p,12.))
		Beasts._go(rig.legs[i],"x",(-1.05 if p.strike else (-.55*p.u if p.wind else .75-.35*float(p.stride<.2))),Beasts._k(p,14.))
	# a cabeça fica firme e olha o alvo enquanto o corpo balança
	Beasts._go(rig.neck,"x",-body.rotation.x*.7+(.22*p.u if p.wind else (-.40 if p.strike else .10*sin(p.t*1.1))),Beasts._k(p,12.))
	Beasts._go(rig.neck,"y",clampf(p.spin*.14,-.6,.6)+.14*sin(p.t*.7)*(1.-p.stride),Beasts._k(p,8.))
	Beasts._go(rig.head,"x",-.12+.10*sin(p.t*1.1+.6),Beasts._k(p,10.))
	Beasts._go(rig.head,"z",.22*pow(maxf(0.,sin(p.t*.9)),12.),Beasts._k(p,14.))
	Beasts._go(rig.jaw,"x",-(.62*p.u if p.wind else (.75 if p.strike else .05+.10*pow(maxf(0.,sin(p.t*1.4)),8.))),Beasts._k(p,18.))
	Beasts._go(rig.fan,"x",.10*sin(p.t*1.8)-(.45 if p.wind else 0.),Beasts._k(p,8.))
	Beasts._go(rig.fan,"z",clampf(p.spin*.14,-.4,.4),Beasts._k(p,6.))

## Funil de areia torcido: estreito no chão, largo em cima, com três sulcos em espiral.
static func twister(a: Art,h: float,r: float) -> void:
	var spot := func(row: int,k: int) -> Vector3:
		var f := row/12.
		var t := TAU*k/18.
		var groove := .5+.5*sin(t*3.+f*8.5)
		var w := r*(.20+.95*pow(f,.72))*(1.-.10*smoothstep(.85,1.,f))*(.80+.30*groove)
		var sway := Vector3(sin(f*5.),0,cos(f*4.))*.05*(1.-f)
		return Vector3(cos(t)*w,f*h,sin(t)*w)+sway
	for row in 12:
		for k in 18:
			var groove := .5+.5*sin(TAU*(k+.5)/18.*3.+(row+.5)/12.*8.5)
			var hex: String = "a8622f" if groove<.22 else ("cf8a4a" if groove<.5 else ("eab876" if groove<.82 else "ffe0ac"))
			a.quad(spot.call(row,k),spot.call(row+1,k),spot.call(row+1,k+1),spot.call(row,k+1),hex)

# --- Djinn Renegado ---------------------------------------------------------------

const SKIN := "9c3f2a"
const SKIN_D := "75291f"
const SKIN_L := "c25d38"

static func _djinn(rig: Dictionary,mat: Material) -> void:
	var body: Node3D = rig.body
	body.position.y = 1.30
	rig.bar = 3.15
	# tornado no lugar das pernas: funil torcido até o chão e três voltas de areia solta
	rig.whirl = []
	for i in 4:
		var part := Beasts._piece(body,"DjinnWhirl%d"%i,mat,(func(a: Art) -> void: twister(a,1.18,.33)) if i==0 else (func(a: Art) -> void:
			var r: float = [0.,.44,.36,.27][i]
			for k in 2+i%2:
				var t0 := TAU*k/float(2+i%2)+i
				var line := []
				for j in 7:
					var t := t0+j*.26
					line.append(Vector3(cos(t),.018*j,sin(t))*Vector3(r,1.,r))
				Beasts._stroke(a,line,.050,["f3cf94","e8b06a","ffe0ac"][i-1])
				a.gem(line[6]*Vector3(1.06,1,1.06),Vector3(.050,.042,.055),"8a4a28",5)))
		rig.whirl.append(part)
	var chest := Low.group("DjinnTorso",body,Vector3(0,.12,0))
	rig.chest = chest
	Beasts._piece(chest,"DjinnChest",mat,func(a: Art) -> void:
		Beasts._turn(a,Vector3.ZERO,[Vector2(.25,-.16),Vector2(.28,.04),Vector2(.31,.22),Vector2(.44,.50),Vector2(.49,.70),Vector2(.36,.86),Vector2(.14,.95)],[SKIN_D,SKIN,SKIN,SKIN,SKIN_L,SKIN],13,.64)
		for s: float in [-1,1]:
			a.gem(Vector3(s*.19,.63,-.23),Vector3(.21,.15,.11),SKIN_L,9)
			for j in 3:
				a.gem(Vector3(s*.085,.38-.13*j,-.20+.016*j),Vector3(.078,.060,.040),SKIN_L,6)
			Beasts._stroke(a,[Vector3(s*.02,.51,-.305),Vector3(s*.13,.475,-.330),Vector3(s*.27,.50,-.300),Vector3(s*.36,.60,-.225)],.016)
			for j in 3:
				Beasts._stroke(a,[Vector3(s*.015,.315-.13*j,-.235+.016*j),Vector3(s*.09,.310-.13*j,-.246+.016*j),Vector3(s*.17,.325-.13*j,-.208+.016*j)],.010)
			Beasts._stroke(a,[Vector3(s*.08,.74,.31),Vector3(s*.22,.64,.285),Vector3(s*.33,.70,.215)],.014)
			# rachaduras com brasa azul por dentro
			a.rod(Vector3(s*.06,.70,-.335),Vector3(s*.17,.58,-.345),.016,.010,"3ce8e0",4)
			a.rod(Vector3(s*.17,.58,-.345),Vector3(s*.12,.46,-.29),.010,.003,"b0fff6",4)
			# ombreira em crescente, com pontas
			Beasts._plate(a,Vector3(s*.47,.72,.02),.20,.19,.32,"2b3f5c",GOLD,8)
			for j in 3:
				Beasts._horn(a,[Vector3(s*(.40+.09*j),.86-.05*j,.02),Vector3(s*(.50+.11*j),1.02-.04*j,.02),Vector3(s*(.50+.15*j),1.17-.08*j,-.06)],.046,"8f5f22",PALE,5)
		# cinturão com o sol de Azhar partido e panos rasgados
		Beasts._turn(a,Vector3(0,-.05,0),[Vector2(.28,-.10),Vector2(.34,-.04),Vector2(.34,.05),Vector2(.29,.10)],["8f5f22",GOLD,"8f5f22"],13,.72)
		a.gem(Vector3(0,-.05,-.27),Vector3(.12,.12,.05),GOLD,10)
		a.gem(Vector3(0,-.05,-.31),Vector3(.065,.065,.03),"3ce8e0",7)
		for i in 7:
			var t := TAU*i/7.+.2
			var o := Vector3(cos(t)*.30,-.10,sin(t)*.22)
			var side := Vector3(-sin(t),0,cos(t))*.10
			var fall := Vector3(cos(t)*.14,-.44-.12*float(i%3),sin(t)*.12)
			a.quad(o-side,o+side,o+side*.7+fall,o-side*.7+fall,["2b3f5c","1f2f48"][i%2])
			a.tri(o-side*.7+fall,o+side*.7+fall,o+fall*1.35,GOLD if i%2 else "8f5f22"))
	var head := Low.group("DjinnHead",chest,Vector3(0,.98,-.02))
	rig.head = head
	Beasts._piece(head,"DjinnSkull",mat,func(a: Art) -> void:
		a.rod(Vector3(0,-.12,.01),Vector3(0,.08,0),.115,.105,SKIN_D,8)
		a.gem(Vector3(0,.23,0),Vector3(.185,.215,.195),SKIN,11)
		for s: float in [-1,1]:
			Beasts._glare(a,Vector3(s*.078,.255,-.155),s,.042,"22d8d0","f0fffc","3a120e",.62)
			Beasts._horn(a,[Vector3(s*.12,.36,-.02),Vector3(s*.30,.46,.02),Vector3(s*.40,.66,.0),Vector3(s*.32,.88,-.10),Vector3(s*.18,.94,-.20)],.082,"2a1614","e8b45a",8)
			Beasts._horn(a,[Vector3(s*.17,.20,.02),Vector3(s*.27,.25,.06),Vector3(s*.36,.36,.12)],.048,SKIN,SKIN_L,5)
			for j in 3:      # anéis de ouro nos chifres
				var o: Vector3 = [Vector3(s*.235,.425,.01),Vector3(s*.345,.52,.012),Vector3(s*.39,.64,.0)][j]
				a.gem(o,Vector3(.075-.010*j,.040,.075-.010*j),GOLD,7,Basis(Vector3.BACK,-s*(1.0-.4*j)))
		# véu de malha dourada que esconde a boca
		for i in 7:
			var t := (i-3)*.30
			var o := Vector3(sin(t)*.185,.185,-cos(t)*.190)
			var next := Vector3(sin(t+.30)*.185,.185,-cos(t+.30)*.190)
			if i<6:
				a.quad(o,next,next+Vector3(0,-.20-.03*float(i%2),-.03),o+Vector3(0,-.20-.03*float((i+1)%2),-.03),"2b3f5c" if i%2 else "35507a")
			a.gem(o+Vector3(0,-.225,-.032),Vector3(.018,.030,.016),GOLD,5)
			a.gem(o,Vector3(.022,.022,.018),GOLD,5)
		for i in 9:      # cabelo de chama azul puxado para trás
			var t := i/8.
			var o := Vector3((t-.5)*.24,.40-.10*absf(t-.5),.03)
			Beasts._horn(a,[o,o+Vector3((t-.5)*.10,.17,.12),o+Vector3((t-.5)*.18,.20+.06*sin(i*2.),.34),o+Vector3((t-.5)*.12,.10+.07*sin(i*2.),.54)],.065,"0f7f8f","9ffff4",5))
	rig.elbows = []
	rig.blades = []
	for s: float in [-1,1]:
		var side := int(s)
		var arm := Beasts._piece(chest,"DjinnArm%d"%side,mat,func(a: Art) -> void:
			a.rod(Vector3.ZERO,Vector3(0,-.36,0),.105,.075,SKIN,8)
			a.gem(Vector3(0,-.15,-.02),Vector3(.125,.15,.115),SKIN_L,8)
			for k: float in [-1,1]:
				Beasts._stroke(a,[Vector3(k*.065,-.04,-.090),Vector3(k*.095,-.14,-.090),Vector3(k*.065,-.24,-.080)],.012)
			Beasts._turn(a,Vector3(0,-.27,0),[Vector2(.090,-.03),Vector2(.115,0),Vector2(.090,.03)],[GOLD],9))
		arm.position = Vector3(s*.47,.70,0)
		rig.arms.append(arm)
		var fore := Beasts._piece(arm,"DjinnFore%d"%side,mat,func(a: Art) -> void:
			a.gem(Vector3.ZERO,Vector3(.082,.082,.082),SKIN,7)
			a.rod(Vector3.ZERO,Vector3(0,-.34,0),.090,.060,SKIN,8)
			Beasts._turn(a,Vector3(0,-.24,0),[Vector2(.075,-.09),Vector2(.100,-.06),Vector2(.096,.06),Vector2(.082,.09)],["8f5f22","2b3f5c",GOLD],9)
			a.gem(Vector3(0,-.40,-.01),Vector3(.075,.080,.070),SKIN_L,7))
		fore.position.y = -.36
		rig.elbows.append(fore)
		var blade := Beasts._piece(fore,"DjinnBlade%d"%side,mat,func(a: Art) -> void:
			# alfange: cabo, guarda e lâmina curva que alarga antes da ponta (para a frente, -z)
			a.rod(Vector3(0,0,.16),Vector3(0,0,-.10),.030,.030,"3a2018",6)
			a.gem(Vector3(0,0,.19),Vector3(.048,.048,.048),GOLD,6)
			a.box(Vector3(0,0,-.11),Vector3(.07,.24,.05),GOLD)
			var spine := []
			var edge := []
			for i in 8:
				var f := i/7.
				var bend := .34*f*f
				var w := .055+.075*sin(PI*clampf(f*.92+.05,0.,1.))+.055*smoothstep(.45,.8,f)*(1.-smoothstep(.85,1.,f))
				spine.append(Vector3(0,bend+w*.45,-.13-1.02*f))
				edge.append(Vector3(0,bend-w,-.13-1.02*f-.04*f))
			spine[7] = Vector3(0,.42,-1.26)
			edge[7] = spine[7]
			for i in 7:
				for t: float in [-1,1]:
					var x := Vector3(t*.020,0,0)
					var m0: Vector3 = (spine[i] as Vector3).lerp(edge[i],.45)+x
					var m1: Vector3 = (spine[i+1] as Vector3).lerp(edge[i+1],.45)+(x if i<6 else Vector3.ZERO)
					a.quad(spine[i],spine[i+1],m1,m0,"8fa2b8")
					a.quad(m0,m1,edge[i+1],edge[i],"e6f4f8")
				if i%2==1:
					a.gem((spine[i] as Vector3).lerp(edge[i],.42),Vector3(.026,.030,.040),"3ce8e0",5))
		blade.position = Vector3(0,-.40,-.01)
		rig.blades.append(blade)

static func _move_djinn(rig: Dictionary,p: Dictionary) -> void:
	var body: Node3D = rig.body
	var spin_blow: bool = p.shape=="circle"
	var line: bool = p.shape=="line"
	var storm: float = 1.+2.4*p.u if p.wind else (3.6 if p.strike else 1.+.7*p.stride)
	rig.whirling = lerpf(float(rig.get("whirling",1.)),storm,Beasts._k(p,7.))
	rig.turned = float(rig.get("turned",0.))+float(p.dt)*float(rig.whirling)
	var wide: float = 1.+.13*(rig.whirling-1.)+.04*sin(p.t*5.)
	var funnel: Node3D = rig.whirl[0]
	funnel.position = Vector3(0,-1.20,0)
	funnel.rotation.y = -rig.turned*5.2
	funnel.scale = Vector3(wide,1.,wide)
	for i in 3:
		var ring: Node3D = rig.whirl[i+1]
		ring.position = Vector3(.04*sin(p.t*3.+i*2.),-.30-.30*i+.07*sin(p.t*2.2+i*1.7),.04*cos(p.t*2.6+i))
		ring.rotation.y = -rig.turned*(6.4+1.7*i)
		ring.scale = Vector3(wide,1.,wide)
	body.position.y = 1.30+.09*sin(p.t*1.7)+(.26*smoothstep(0.,.8,p.u) if p.wind else (-.14 if p.strike else 0.))
	Beasts._go(body,"x",-.16*p.stride+(.16*p.u if p.wind else (-.34 if p.strike and line else 0.)),Beasts._k(p,11.))
	Beasts._go(body,"z",clampf(-p.spin*.10,-.32,.32)+.03*sin(p.t*1.2),Beasts._k(p,6.))
	if spin_blow and p.state in ["strike","recover"] and p.hit<.50:      # rodopia com as duas lâminas abertas
		rig.chest.rotation.y = TAU*2.*smoothstep(0.,.50,p.hit)
	else:
		if absf(rig.chest.rotation.y)>PI:
			rig.chest.rotation.y = 0.
		Beasts._go(rig.chest,"y",(.70*p.u if p.wind else (-.60 if p.strike else .09*sin(p.t*1.1))),Beasts._k(p,24. if p.strike else 8.))
	Beasts._go(rig.chest,"x",.04*sin(p.t*1.7)+(.14*p.u if p.wind else (-.16 if p.strike else 0.)),Beasts._k(p,9.))
	Beasts._go(rig.head,"y",-clampf(rig.chest.rotation.y,-1.,1.)*.8+clampf(p.spin*.12,-.4,.4),Beasts._k(p,12.))
	Beasts._go(rig.head,"x",(.14 if p.wind else -.06+.05*sin(p.t*1.3)),Beasts._k(p,8.))
	Beasts._go(rig.head,"z",.10*sin(p.t*.7),Beasts._k(p,5.))
	for i in 2:
		var s := -1. if i==0 else 1.
		var x: float = .34+.10*sin(p.t*1.6+i*1.4)-.20*p.stride
		var z: float = .30+.06*sin(p.t*1.3+i)
		var bend := .85+.12*sin(p.t*1.9+i)
		var wrist := .20
		if p.wind:
			x = lerpf(x,.55 if spin_blow else (2.55 if i==1 or line else 1.0),smoothstep(0.,.75,p.u))
			z = lerpf(z,1.35 if spin_blow else .35,p.u)
			bend = lerpf(bend,.15 if spin_blow else .95,p.u)
			wrist = -.35 if not spin_blow else .1
		elif p.strike:
			x = .60 if spin_blow else 1.05
			z = 1.45 if spin_blow else -.12
			bend = .08
			wrist = -.10
		Beasts._go(rig.arms[i],"x",x,Beasts._k(p,28. if p.strike else 9.))
		Beasts._go(rig.arms[i],"z",s*z,Beasts._k(p,22. if p.strike else 9.))
		Beasts._go(rig.elbows[i],"x",bend,Beasts._k(p,28. if p.strike else 9.))
		Beasts._go(rig.blades[i],"x",wrist-.55,Beasts._k(p,18.))

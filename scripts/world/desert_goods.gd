extends RefCounted
## Mercadoria das barracas de Azhar. Cada coisa tem a sua forma: nada de bolinha genérica.
const Art = preload("res://scripts/world/desert_mesh.gd")
const WICKER := ["b97a3c","d99a50","a5662f"]

## Perfil girado: pontos (raio, altura) e a cor de cada faixa.
static func lathe(a: Art,at: Vector3,line: Array,colors: Array,n := 10,rot := Basis.IDENTITY) -> void:
	for k in line.size()-1:
		for i in n:
			var u := TAU*i/n
			var v := TAU*(i+1)/n
			var d := rot*Vector3(cos(u),0,sin(u))
			var e := rot*Vector3(cos(v),0,sin(v))
			var p: Vector2 = line[k]
			var q: Vector2 = line[k+1]
			var hex: Variant = colors[k%colors.size()]
			a.quad(at+d*p.x+rot.y*p.y,at+d*q.x+rot.y*q.y,at+e*q.x+rot.y*q.y,at+e*p.x+rot.y*p.y,hex[i%hex.size()] if hex is Array else hex)

## Cesto trançado: faixas alternadas, boca grossa e o fundo escuro onde a fruta assenta.
static func basket(a: Art,at: Vector3,r: float,h: float) -> void:
	lathe(a,at,[Vector2(r*.72,0),Vector2(r*.82,h*.25),Vector2(r*.90,h*.5),Vector2(r*.96,h*.75),Vector2(r,h),Vector2(r*1.07,h*1.03),Vector2(r*1.05,h*1.16),Vector2(r*.92,h*1.12),Vector2(r*.88,h*.82),Vector2(0,h*.80)],
		[[WICKER[0],WICKER[1]],[WICKER[1],WICKER[2]],[WICKER[0],WICKER[1]],[WICKER[1],WICKER[2]],WICKER[2],WICKER[1],WICKER[1],"5a3018","5a3018"],14)

static func sprig(a: Art,at: Vector3,way: Vector3,size: float,hex := "4f9a3a") -> void:
	var side := way.cross(Vector3.UP).normalized()*size*.30
	var end := at+way.normalized()*size
	var mid := at.lerp(end,.5)+Vector3.UP*size*.16
	a.tri(at,mid-side,end,hex)
	a.tri(at,end,mid+side,"3b7d2f")

static func pomegranate(a: Art,at: Vector3,r: float,rot: Basis) -> void:
	lathe(a,at,[Vector2(0,-r*.95),Vector2(r*.7,-r*.72),Vector2(r,-r*.05),Vector2(r*.80,r*.62),Vector2(r*.24,r*.92),Vector2(r*.17,r*1.06)],["a81f33","c62b38",["d63a3c","c62b38"],"d9543f","a81f33"],8,rot)
	for i in 5:      # coroa aberta
		var d := rot*Vector3(cos(TAU*i/5),0,sin(TAU*i/5))
		var s := rot*Vector3(-sin(TAU*i/5),0,cos(TAU*i/5))
		var base := at+rot.y*r*.98
		a.tri(base+d*r*.12-s*r*.16,base+d*r*.12+s*r*.16,base+d*r*.40+rot.y*r*.40,"e8854a")

static func orange(a: Art,at: Vector3,r: float,rot: Basis) -> void:
	lathe(a,at,[Vector2(0,-r*.9),Vector2(r*.72,-r*.66),Vector2(r,0),Vector2(r*.74,r*.66),Vector2(r*.18,r*.86),Vector2(0,r*.80)],["d9761c","ee8c22",["f7a233","f29527"],"f7a233","c96a1a"],9,rot)
	a.rod(at+rot.y*r*.8,at+rot.y*r*1.10,r*.09,r*.07,"5d4526",4)
	sprig(a,at+rot.y*r*1.02,rot.x+rot.y*.35,r*1.15)

static func melon(a: Art,at: Vector3,r: float) -> void:
	var rot := Basis(Vector3.FORWARD,PI/2)
	lathe(a,at,[Vector2(0,-r*1.35),Vector2(r*.62,-r*1.08),Vector2(r*.97,-r*.45),Vector2(r*.97,r*.45),Vector2(r*.62,r*1.08),Vector2(0,r*1.35)],[["2f6e34","7fb04b"]],14,rot)
	a.rod(at+rot.y*r*1.32,at+rot.y*r*1.5+Vector3.UP*r*.2,r*.07,r*.05,"6b6a2e",4)

## Fatia de melancia: casca, branco, polpa e sementes.
static func slice(a: Art,at: Vector3,r: float,yaw: float) -> void:
	var x := Vector3(cos(yaw),0,sin(yaw))
	var z := Vector3(-x.z,.0,x.x)*r*.16
	for k in 3:
		var far: float = [1.,.88,.80][k]
		var hex: String = ["2f7a38","e9f0c0","e3373f"][k]
		for i in 8:
			var u := PI*i/8
			var v := PI*(i+1)/8
			var p := (x*cos(u)+Vector3.UP*sin(u))*r*far
			var q := (x*cos(v)+Vector3.UP*sin(v))*r*far
			for s: float in [-1.,1.]:
				var off := z*(1.+.05*k)*s
				a.tri(at+off,at+off+p,at+off+q,hex)
			if k==0:
				a.quad(at-z+p,at+z+p,at+z+q,at-z+q,"3f8f42")
	for i in 5:
		var u := PI*(i+.5)/5
		for s: float in [-1.,1.]:
			var c := at+z*1.16*s+(x*cos(u)+Vector3.UP*sin(u))*r*.52
			a.tri(c-x*r*.035,c+Vector3.UP*r*.11,c+x*r*.035,"2b1518")

## Cacho de uva: bagos em camadas que afunilam, engaço e folha.
static func grapes(a: Art,at: Vector3,r: float,yaw: float,hex: Array) -> void:
	var out := Vector3(cos(yaw),0,sin(yaw))
	for k in 5:
		var count: int = [5,5,4,3,1][k]
		for i in count:
			var t := TAU*i/count+k*.7
			var wide: float = r*[.52,.50,.38,.24,0.][k]
			a.gem(at+out*r*(.42*k)+Vector3(cos(t)*wide,sin(t)*wide*.55+r*(.35-.05*k),0).rotated(Vector3.UP,PI*.5-yaw),Vector3.ONE*r*.25,hex[(i+k)%hex.size()],5)
	a.rod(at+Vector3.UP*r*.35,at-out*r*.7+Vector3.UP*r*.62,r*.07,r*.05,"6e5228",4)
	sprig(a,at-out*r*.4+Vector3.UP*r*.5,Vector3(-out.z,.3,out.x),r*1.1)
	sprig(a,at-out*r*.4+Vector3.UP*r*.5,Vector3(out.z,.3,-out.x),r*1.0)

## Penca de bananas curvadas, cada uma com quinas e ponta escura.
static func bananas(a: Art,at: Vector3,size: float,yaw: float) -> void:
	for i in 5:
		var turn := Basis(Vector3.UP,yaw+(i-2)*.24)
		var prev := at+Vector3.UP*size*.34
		for k in 4:
			var u := (k+1)/4.
			var next := at+turn*Vector3(0,size*(.34-.10*u-.24*u*u+.16*u*u*u),size*u)
			a.rod(prev,next,size*[.075,.115,.12,.09][k],size*[.115,.12,.09,.03][k],"f4c832" if (i+k)%2 else "e8b626",5)
			prev = next
		a.gem(prev,Vector3.ONE*size*.035,"4a3320",4)
	a.rod(at+Vector3.UP*size*.30,at+Vector3(0,size*.48,0)-Basis(Vector3.UP,yaw).z*size*.18,size*.13,size*.09,"8d8a32",6)

## Tâmaras num prato raso: compridas, enrugadas e brilhosas.
static func dates(a: Art,at: Vector3,r: float) -> void:
	lathe(a,at,[Vector2(r*.5,0),Vector2(r*.98,r*.16),Vector2(r*1.02,r*.22),Vector2(r*.9,r*.2),Vector2(0,r*.10)],["c8512f","f0c274","f0c274","a83e26"],14)
	for i in 22:
		var t := i*2.4
		var far := r*.74*sqrt(fposmod(i*.618,1.))
		var p := at+Vector3(cos(t)*far,r*(.24+.32*(1.-far/r)),sin(t)*far)
		var way := Vector3(cos(t*1.7),.15,sin(t*1.7))*r*.17
		a.rod(p-way,p,r*.045,r*.085,["7a3718","92481e","6a2c16"][i%3],5)
		a.rod(p,p+way,r*.085,r*.04,["92481e","7a3718","a35a26"][i%3],5)

## Saco de tempero: pano com a boca enrolada, monte alisado e a pazinha.
static func spice(a: Art,at: Vector3,r: float,hex: String,light: String,scoop: bool) -> void:
	lathe(a,at,[Vector2(r*.80,0),Vector2(r*1.02,r*.35),Vector2(r*.95,r*.72),Vector2(r*1.06,r*.80),Vector2(r*1.05,r*.95),Vector2(r*.86,r*.92)],[["a8804c","96703f"],["b58d58","a8804c"],"6f4f2a","c9a266","96703f"],11)
	lathe(a,at,[Vector2(r*.88,r*.88),Vector2(r*.62,r*1.18),Vector2(r*.30,r*1.62),Vector2(r*.06,r*1.88),Vector2(0,r*1.9)],[[hex,light],[light,hex],[hex,light],light],11)
	if scoop:
		var from := at+Vector3(r*.25,r*1.38,r*.42)
		a.rod(from,from+Vector3(r*.55,r*.62,r*.30),r*.055,r*.045,"8a5228",5)
		a.gem(from,Vector3(r*.20,r*.10,r*.24),"a96a35",6)

static func jug(a: Art,at: Vector3,h: float,body: String,band: Array) -> void:
	lathe(a,at,[Vector2(h*.17,0),Vector2(h*.31,h*.20),Vector2(h*.36,h*.40),Vector2(h*.34,h*.52),Vector2(h*.26,h*.66),Vector2(h*.11,h*.78),Vector2(h*.10,h*.90),Vector2(h*.17,h),Vector2(h*.12,h*.98),Vector2(h*.07,h*.80)],
		[body,body,band,band,body,body,body,"f3d29a","3b1a16"],12)
	for s: float in [-1.,1.]:
		var p := at+Vector3(s*h*.11,h*.88,0)
		var q := at+Vector3(s*h*.36,h*.80,0)
		a.rod(p,q,h*.030,h*.030,body,5)
		a.rod(q,at+Vector3(s*h*.29,h*.60,0),h*.030,h*.026,body,5)

## Lamparina de latão: bojo, bico, alça, tampa.
static func lamp(a: Art,at: Vector3,s: float,yaw: float) -> void:
	var r := Basis(Vector3.UP,yaw)
	lathe(a,at,[Vector2(s*.30,0),Vector2(s*.16,s*.10),Vector2(s*.14,s*.18),Vector2(s*.46,s*.34),Vector2(s*.44,s*.48),Vector2(s*.20,s*.60),Vector2(s*.24,s*.63),Vector2(s*.08,s*.80),Vector2(s*.10,s*.88),Vector2(0,s*.94)],["8f5a14","c98420","8f5a14",["d9962a","bd7a1c"],"c98420","11868b","c98420","d9962a","e8ac3e"],12)
	a.rod(at+r*Vector3(s*.34,s*.36,0),at+r*Vector3(s*.82,s*.56,0),s*.15,s*.07,"c98420",7)
	var prev := at+r*Vector3(-s*.38,s*.48,0)
	for p: Vector3 in [Vector3(-.66,.60,0),Vector3(-.76,.42,0),Vector3(-.60,.28,0),Vector3(-.40,.33,0)]:
		var next := at+r*(p*s)
		a.rod(prev,next,s*.045,s*.045,"d9962a",5)
		prev = next

static func rug(a: Art,at: Vector3,r: float,long: float,hex: String,trim: String,yaw := 0.) -> void:
	var x := Basis(Vector3.UP,yaw).x
	var rot := Basis(x.cross(Vector3.UP).normalized(),x,Vector3.UP).orthonormalized()
	a.rod(at-x*long*.5,at+x*long*.5,r,r,hex,12)
	for s: float in [-1.,1.]:
		a.rod(at+x*long*(.36*s-.03),at+x*long*(.36*s+.03),r*1.03,r*1.03,trim,12)
		var end := at+x*long*.5*s
		for k in 3:      # espiral do rolo na ponta
			a.rod(end,end+x*s*(.006+.006*k),r*(.82-.27*k),r*(.82-.27*k),[trim,hex,"f3dfb0"][k],12)
		for i in 7:      # franja
			var t := TAU*i/7
			var d := (rot.x*cos(t)+rot.z*sin(t))*r*.94
			a.rod(end+d,end+d+x*s*.035,.013,.006,"f3dfb0",3)

static func cloth(a: Art,at: Vector3,size: Vector3,hex: String,trim: String,yaw := 0.) -> void:
	for k in 3:
		var h := size.y/3.
		a.box(at+Vector3.UP*h*(k+.5),Vector3(size.x*(1.-.03*k),h*.86,size.z*(1.-.02*k)),hex if k!=1 else trim,yaw)
	a.box(at+Vector3.UP*(size.y+.004),Vector3(size.x*.96,.012,size.z*.18),trim,yaw)

static func heap(a: Art,at: Vector3,r: float,kind: String) -> void:
	var n := 0
	for k in 3:
		var count: int = [6,4,1][k]
		for i in count:
			var t := TAU*i/count+k*.5
			var far: float = r*[.58,.32,0.][k]
			var rot := Basis(Vector3(cos(n*2.1),0,sin(n*2.1)),.55+.25*sin(n*1.7))
			var p := at+Vector3(cos(t)*far,r*(.26+.40*k),sin(t)*far)
			if kind=="orange":
				orange(a,p,r*.33,rot)
			else:
				pomegranate(a,p,r*.34,rot)
			n += 1

## Quatro barracas, quatro ofícios. p é o chão no meio; o balcão fica em y 1,08, de z -.05 a 1,1.
static func fill(a: Art,p: Vector3,trade: String) -> void:
	var y := 1.08
	match trade:
		"fruta":
			for i in 3:
				var at := p+Vector3(-1.45+i*.98,y,.66)
				basket(a,at,.40,.24)
				if i==1:
					for j in 3:
						grapes(a,at+Vector3(0,.24,0)+Vector3(cos(j*2.1),0,sin(j*2.1))*.08,.23,j*2.1+.3,["6b2f7a","83408f","55246a"] if j else ["9cc04a","b4d25e","86ad3a"])
				else:
					heap(a,at+Vector3.UP*.20,.38,"pomegranate" if i==0 else "orange")
			melon(a,p+Vector3(1.42,y+.24,.20),.235)
			slice(a,p+Vector3(1.22,y+.02,.78),.24,.25)
			slice(a,p+Vector3(1.70,y+.02,.88),.22,-.35)
			bananas(a,p+Vector3(-.95,y,.12),.42,.7)
			bananas(a,p+Vector3(.12,y,.10),.40,-.5)
			dates(a,p+Vector3(-1.6,y,.10),.25)
			for i in 2:      # caixote no chão, ao lado
				melon(a,p+Vector3(-1.2+i*.62,.27,1.52),.25)
		"tempero":
			var dye := [["d9501e","f0762e"],["e6a313","ffc93c"],["8f2f1f","b5452c"],["6f8a2e","93ad45"],["f0dfae","fff3cf"],["7a3f86","9c5aa8"],["c9782c","e39a48"]]
			for i in 4:
				spice(a,p+Vector3(-1.5+i*1.0,y,.74),.33,dye[i][0],dye[i][1],i%2==0)
			for i in 3:
				spice(a,p+Vector3(-1.0+i*1.0,y,.16),.29,dye[4+i][0],dye[4+i][1],i==1)
			for i in 5:      # maços de canela e pimenta pendurados
				var top := p+Vector3(-1.6+i*.8,2.52,1.0)
				a.rod(top,top-Vector3.UP*.16,.012,.012,"713826",4)
				for j in 6:
					var d := Vector3(cos(j*1.05),0,sin(j*1.05))
					if i%2:
						a.rod(top+d*.025-Vector3.UP*.14,top+d*.055-Vector3.UP*.46,.020,.017,"9a5426",5)
					else:
						a.rod(top+d*.03-Vector3.UP*.12-Vector3.UP*.05*j,top+d*.12-Vector3.UP*(.34+.05*j),.034,.004,"d3261f" if j%2 else "ee4a2a",5)
		"louca":
			for i in 4:
				jug(a,p+Vector3(-1.5+i*.98,y,.32),[.72,.58,.78,.54][i],["c4522e","1c7f86","e0a24a","a83a28"][i],[["f3d29a","12384d"],["faac3f","f3d29a"],["12384d","c4522e"],["f3d29a","faac3f"]][i])
			for i in 3:
				lamp(a,p+Vector3(-1.35+i*1.15,y,.88),.36,.4+i*.5)
			for i in 3:      # pratos pintados, de pé na beirada
				var at := p+Vector3(-.80+i*1.12,y+.20,.94)
				var rot := Basis(Vector3.RIGHT,PI*.5-.32)
				lathe(a,at,[Vector2(0,0),Vector2(.07,.004),Vector2(.13,.010),Vector2(.19,.03),Vector2(.205,.03),Vector2(.1,-.02)],["faac3f",["12384d","f3d29a"],["2fb3ab","f3d29a"],"f3d29a","c4522e"],12,rot)
			jug(a,p+Vector3(-1.55,0,1.62),.86,"c4522e",["f3d29a","12384d"])
			jug(a,p+Vector3(1.55,0,1.60),.70,"1c7f86",["faac3f","f3d29a"])
		"pano":
			var dye := [["b42736","f5bc44"],["1d8289","f3dfb0"],["603b84","f5bc44"],["c55225","12384d"],["d99a2b","8f2f1f"]]
			for k in 2:
				for i in 3-k:
					rug(a,p+Vector3(-.95,y+.145+.24*k,.20+.29*i+.145*k),.145,1.55,dye[(i+k*2)%5][0],dye[(i+k*2)%5][1])
			for i in 4:
				cloth(a,p+Vector3(.48,y+.15*i,.40),Vector3(.78-.02*i,.15,.62),dye[(i+1)%5][0],dye[(i+1)%5][1],.04*(i%2))
			for i in 3:
				cloth(a,p+Vector3(1.42,y+.15*i,.52),Vector3(.74,.15,.66),dye[(i+3)%5][0],dye[(i+3)%5][1],-.05*(i%2))
			for i in 2:
				rug(a,p+Vector3(1.0,.18,1.42+.36*i),.17,1.5,dye[i*2][0],dye[i*2][1])

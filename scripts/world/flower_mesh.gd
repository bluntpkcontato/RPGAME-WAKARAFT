extends RefCounted
## Flor de verdade: caule, folhas, pétalas arredondadas em camadas e miolo. Cada cor é uma espécie.
## Usada na mata, na campina, nas trilhas, no lago e no oásis.

## [pétalas, largura, quanto fecha em taça, camadas, miolo, tamanho]
const KINDS := {
	"#f3d262": [11,.62,.10,2,"#7a4420",1.10],   # girassol do campo
	"#f2c84b": [11,.62,.10,2,"#7a4420",1.10],
	"#f4f1e6": [12,.50,.04,1,"#f0b52e",1.00],   # margarida
	"#f3ecd6": [12,.50,.04,1,"#f0b52e",1.00],
	"#b78be0": [6,.80,.38,2,"#ffe27a",1.00],    # lírio roxo
	"#c7a3e6": [6,.80,.38,2,"#ffe27a",1.00],
	"#e2574c": [5,1.35,.34,1,"#2b1a22",1.12],   # papoula
	"#e88268": [5,1.35,.34,1,"#2b1a22",1.12],
	"#6fa8ec": [9,.66,.22,2,"#20386e",.95],     # centáurea
	"#f39ac0": [7,1.00,.45,3,"#ffd86a",1.05],   # peônia
	"#f7b8cf": [9,.72,.52,3,"#ffd24a",1.75],    # ninfeia
}

static func _pick(color: Color) -> Array:
	var best: Array = KINDS["#f4f1e6"]
	var gap := 9.
	for hex: String in KINDS:
		var c := Color(hex)
		var d := Vector3(c.r-color.r,c.g-color.g,c.b-color.b).length()
		if d<gap:
			gap = d
			best = KINDS[hex]
	return best

## Cabeça da flor. emit(ponto, cor) recebe um vértice por vez, de três em três.
static func bloom(emit: Callable,at: Vector3,r: float,color: Color,kind: Array,face := Basis.IDENTITY) -> void:
	var count := int(kind[0])
	var layers := int(kind[3])
	var eye := Color(str(kind[4]))
	for k in layers:
		var far := r*(1.-.27*k)
		var cup := minf(float(kind[2])+.30*k,.95)
		var deep := color.darkened(.30-.06*k)
		var pale := color.lightened(.05+.13*k)
		var half := PI/count*far*float(kind[1])
		for i in count:
			var a := TAU*(i+.5*(k%2))/count
			var out := Vector3(sin(a),0,cos(a))
			var side := Vector3(out.z,0,-out.x)*half
			var put := func(u: float,w: float,up: float) -> Vector3:
				return at+face*(out*far*u*(1.-cup*.42*u)+side*w+Vector3.UP*far*(up+cup*u*u*.95+.02*k))
			var base: Vector3 = put.call(.06,0.,.0)
			var ml: Vector3 = put.call(.55,-1.,.10)
			var mr: Vector3 = put.call(.55,1.,.10)
			var tl: Vector3 = put.call(.88,-.62,.07)
			var tr: Vector3 = put.call(.88,.62,.07)
			var tip: Vector3 = put.call(1.,0.,.0)
			var shade := color if i%2 else color.darkened(.07)
			for v: Array in [[base,deep],[ml,shade],[mr,shade],[ml,shade],[tl,pale],[mr,shade],[mr,shade],[tl,pale],[tr,pale],[tl,pale],[tip,shade],[tr,pale]]:
				emit.call(v[0],v[1])
	# miolo em cúpula
	var er := r*(.27 if layers<3 else .19)
	for i in 7:
		var a := TAU*i/7.
		var b := TAU*(i+1)/7.
		var p := at+face*Vector3(sin(a)*er,r*.09,cos(a)*er)
		var q := at+face*Vector3(sin(b)*er,r*.09,cos(b)*er)
		emit.call(at+face*Vector3(0,r*.27,0),eye.lightened(.22))
		emit.call(p,eye)
		emit.call(q,eye.darkened(.12))

static func leaf(emit: Callable,from: Vector3,way: Vector3,wide: float,color: Color) -> void:
	var side := way.cross(Vector3.UP).normalized()*wide
	var mid := from+way*.5+Vector3.UP*way.length()*.16
	for v: Array in [[from,color.darkened(.25)],[mid-side,color],[from+way,color.lightened(.12)],[from,color.darkened(.25)],[from+way,color.lightened(.12)],[mid+side,color.darkened(.1)]]:
		emit.call(v[0],v[1])

## Touceira pronta para os lotes do chão (sombreador de folhagem: cor por vértice).
static func clump(color: Color,stem := .3,heads := 3,size := .118) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var emit := func(p: Vector3,c: Color) -> void:
		st.set_color(c)
		st.add_vertex(p)
	var green := Color("#4f7f35")
	var kind := _pick(color)
	var floating := stem<.1
	for k in (1 if floating else heads):
		var a := k*2.2+.5
		var root := Vector3(cos(a),0,sin(a))*.055
		var h: float = stem*[1.18,.92,.72][k%3]
		var top: Vector3 = Vector3(0,h,0) if floating else root*2.5+Vector3.UP*h
		if not floating:
			for s: Vector3 in [Vector3(.012,0,0),Vector3(0,0,.012)]:
				for v: Vector3 in [root-s,root+s,top,root+s,top+s*.5,top]:
					emit.call(v,green)
			for j in 2:
				var way := Vector3(cos(a+1.3+j*2.7),.42,sin(a+1.3+j*2.7))*(.15-.02*j)
				leaf(emit,root.lerp(top,.12+.24*j),way,.030,green.lightened(.06*j))
		var tilt := Basis.IDENTITY if floating else Basis(Vector3(sin(a+.6),0,-cos(a+.6)).normalized(),-.38-.12*k)
		bloom(emit,top,size*float(kind[5])*(1. if floating else [1.,.86,.72][k%3]),color,kind,tilt)
	return st.commit()

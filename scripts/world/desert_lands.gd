extends Node3D
## Azhar. Cada setor compartilha uma malha de cenário e só a área visível é enviada à placa.
const Map = preload("res://scripts/world/desert_map.gd")
const Art = preload("res://scripts/world/desert_mesh.gd")
const Gate = preload("res://scripts/world/desert_gate.gd")
const Build = preload("res://scripts/core/world_build.gd")
const Goods = preload("res://scripts/world/desert_goods.gd")
const Fountain = preload("res://scripts/world/desert_fountain.gd")
const FlowerMesh = preload("res://scripts/world/flower_mesh.gd")
const Homes = preload("res://scripts/world/desert_homes.gd")
const Far = preload("res://scripts/world/desert_far.gd")
const Low = preload("res://scripts/core/low_poly.gd")
const STONE := "a95132"
const LIGHT := "ffce82"
const GOLD := "faac3f"
const JADE := "11868b"
const DEEP := "12384d"
const WOOD := "713826"
const BONE := "f6d89d"
var rng := RandomNumberGenerator.new()
var art := Art.new()
var blocks: Array = []      # (x, z, raio) do que é sólido e nada pode nascer dentro
var _mat := ShaderMaterial.new()
const SCENERY := "res://assets/azhar.scn"
var bake := false

func _ready() -> void:
	Build.begin(self)
	rng.seed = 730115
	_mat.shader = preload("res://shaders/azhar_stone.gdshader")
	_gates()
	preload("res://scripts/enemies/desert_beasts.gd").warm()
	if not bake and ResourceLoader.exists(SCENERY):
		var scene := load(SCENERY) as PackedScene
		if scene:
			var cached := scene.instantiate() as Node3D
			Map.heights = cached.get_meta("heights")
			for tile in cached.find_children("Sand_*","MeshInstance3D",false,false):
				WorldTerrain.mark_relief(tile.get_child(0))
			add_child(cached)
			_ores(cached)
			preload("res://scripts/world/land_harvest.gd").desert(cached,cached.get_meta("blocks",[]),_mat)
			add_child(Fountain.new())
			Build.done(self)
			return
	Map.build()
	var land := Node3D.new()
	land.name = "Azhar"
	land.position.x = Map.CENTER.x
	add_child(land)
	var sand := ShaderMaterial.new()
	sand.shader = preload("res://shaders/azhar_sand.gdshader")
	for z in range(-Map.HALF.y,Map.HALF.y,24):
		for x in range(-Map.HALF.x,Map.HALF.x,24):
			_ground(land,x,z,sand)
			await Build.breathe()
	for z in range(-120,120,24):
		for x in range(-132,132,24):
			art = Art.new()
			_scatter(land,x,z)
			if not art.vertices.is_empty():
				art.finish(land,"Dunes_%d_%d" % [x,z],_mat)
			await Build.breathe()
	for side: float in [-1,1]:
		Art.solid(land,Vector3(side*(Map.PLAY.x+1),9,0),Vector3(2,42,Map.PLAY.y*2+8))
		Art.solid(land,Vector3(0,9,side*(Map.PLAY.y+1)),Vector3(Map.PLAY.x*2+4,42,2))
	for site: Callable in [_oasis,_bazaar,_pyramid,_ravine,_arches,_caravan,_mine,_road,_tombs]:
		art = Art.new()
		site.call(land)
		art.finish(land,site.get_method(),_mat)
		await Build.breathe()
	var far := Far.new(self)
	for z in range(-Map.HALF.y,Map.HALF.y,24):
		for x in range(-Map.HALF.x,Map.HALF.x,24):
			art = Art.new()
			far.dress(land,x,z)
			if not art.vertices.is_empty():
				art.finish(land,"Far_%d_%d" % [x,z],_mat)
			await Build.breathe()
	for site: Callable in far.all():
		art = Art.new()
		site.call(land)
		art.finish(land,"Far_"+site.get_method(),_mat)
		await Build.breathe()
	if bake:
		land.set_meta("heights",Map.heights)
		land.set_meta("blocks",blocks)
		for node in land.find_children("*","",true,false):
			node.owner = land
		var packed := PackedScene.new()
		if packed.pack(land)!=OK or ResourceSaver.save(packed,SCENERY,ResourceSaver.FLAG_COMPRESS)!=OK:
			push_error("Falha ao salvar a cena de Azhar")
	_ores(land)
	preload("res://scripts/world/land_harvest.gd").desert(land,blocks,_mat)
	add_child(Fountain.new())
	Build.done(self)

func _gates() -> void:
	for returning in [false,true]:
		var gate := Gate.new()
		gate.name = "ReturnGate" if returning else "SunGate"
		gate.returning = returning
		gate.position = Map.GATE if returning else WorldTerrain.snap(Map.LAND_GATE)
		gate.rotation.y = PI/4
		add_child(gate)

func _ground(land: Node3D,x: int,z: int,mat: Material) -> void:
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for j in 25:
		for i in 25:
			var p := Vector2(x+i,z+j)
			var id := (z+j+Map.HALF.y)*Map.W+x+i+Map.HALF.x
			var y := Map.heights[id]
			var pond := Map.pool_distance(p)
			points.append(Vector3(p.x,y,p.y))
			colors.append(Color(Map.paths[id],1.-smoothstep(1.05,1.72,pond),1.-smoothstep(.87,1.06,pond)))
			var normal := Vector3(Map.heights[maxi(0,id-1)]-Map.heights[mini(Map.heights.size()-1,id+1)],2,
				Map.heights[maxi(0,id-Map.W)]-Map.heights[mini(Map.heights.size()-1,id+Map.W)])
			normals.append(normal.normalized())
			if i<24 and j<24:
				var a := j*25+i
				indices.append_array(PackedInt32Array([a,a+1,a+25,a+1,a+26,a+25]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var tile := MeshInstance3D.new()
	tile.mesh = mesh
	tile.material_override = mat
	tile.name = "Sand_%d_%d" % [x,z]
	land.add_child(tile)
	tile.create_trimesh_collision()
	WorldTerrain.mark_relief(tile.get_child(0))

func _pos(x: float,z: float,up := 0.) -> Vector3:
	return Vector3(x, Map.height_at(x+Map.CENTER.x,z)+up,z)

func _scatter(land: Node3D,x: int,z: int) -> void:
	for i in 66:
		var p := _pos(x+rng.randf()*24,z+rng.randf()*24)
		var flat := Vector2(p.x,p.z)
		if Map.pool_distance(flat)<1.42 or Map._road(Vector2(roundi(p.x),roundi(p.z)),Map.OLD_ROADS)>.55:
			continue
		if Vector2(p.x+59,p.z-16).length()<5.6 or _on_rug(flat):
			continue
		var border := absf(p.x)>109 or absf(p.z)>97
		# chão de Zahra: gasta o mesmo sorteio e não planta nada, para o resto de Azhar não mudar de lugar
		# o mesmo para a trilha e a clareira novas, e para a serra que fechava o mapa antigo
		var hidden := flat.distance_to(Map.ZAHRA)<23. or Map._road(flat)>.3
		for f: Array in Map.FLATS.slice(Map.OLD_FLATS):
			hidden = hidden or flat.distance_to(f[0])<float(f[1])
		if border and i<7:
			var radius := rng.randf_range(3.,7.)
			var height := rng.randf_range(5.,14.)
			if p.z>96 and absf(p.x)<24:
				p.z += 14
				height *= .36
			var keep := art
			art = Art.new()
			_mesa(land,p,radius,height,false)
			art = keep
			continue
		if border:
			continue
		if i<2:
			var free := true
			for f: Array in Map.FLATS.slice(0,Map.OLD_FLATS):
				if flat.distance_to(f[0]) < float(f[1])+2:
					free = false
			if hidden:
				var keep := art
				art = Art.new()
				_cactus(p,rng.randf_range(.55,1.24))
				art = keep
			elif free:
				_cactus(p,rng.randf_range(.55,1.24))
		elif i<14:
			var keep := art
			if hidden:
				art = Art.new()
			_tuft(p,rng.randf_range(.15,.48),"c69036" if i%3 else "928437")
			art = keep
		else:
			var r := rng.randf_range(.04,.31)
			if hidden:
				continue
			art.taper(p-Vector3.UP*r*.42,Vector2(r*1.35,r),Vector2(r*.78,r*.57),r*.91,["b86339","ecaa59","f5bb70","de8847"][i%4],5,r*9)

## Nada nasce no meio do tapete nem dentro da barraca.
func _on_rug(p: Vector2) -> bool:
	for at: Vector2 in [Vector2(-63,10),Vector2(-55,10),Vector2(-67,18),Vector2(-55,22)]:
		if Rect2(at-Vector2(2.6,1.8),Vector2(5.2,6.4)).has_point(p):
			return true
	return false

func _mesa(land: Node3D,p: Vector3,r: float,h: float,solid := true) -> void:
	var strata := ["85392c","a44a2d","c36537","db7b40","a44a2d","e88949","ffc579"]
	var levels := [-2.,.19*h,.28*h,.52*h,.56*h,.82*h,.94*h,h]
	var sizes := [1.18,1.,.83,.86,.78,.73,.8,.72]
	var turn := rng.randf()*TAU
	for j in 7:
		art.taper(p+Vector3.UP*levels[j],Vector2(r,r*.84)*sizes[j],Vector2(r,r*.84)*sizes[j+1],levels[j+1]-levels[j],strata[j],8,turn)
	if solid:
		blocks.append(Vector3(p.x,p.z,r))
		Art.solid(land,p+Vector3.UP*(h*.5-1),Vector3(r*1.61,h+2,r*1.32))

func _tuft(p: Vector3,h: float,col: String) -> void:
	for i in 7:
		var out := Vector3.RIGHT.rotated(Vector3.UP,TAU*i/7)
		var top := p+(out*rng.randf_range(.35,1.1)+Vector3.UP*rng.randf_range(.62,1.35))*h
		var side := out.cross(Vector3.UP)*h*.15
		var base := p-Vector3.UP*.07
		art.tri(base-side,top,base+side,col)

func _cactus(p: Vector3,s: float) -> void:
	blocks.append(Vector3(p.x,p.z,.6*s))
	var up := Vector3.UP*s
	art.rod(p-up*.21,p+up*1.86,.25*s,.18*s,"407b53",8)
	art.gem(p+up*1.86,Vector3(.18,.2,.18)*s,"70a94e")
	for d: float in [-1,1]:
		var a := p+up*(.89+d*.18)
		var b := a+Vector3(d*.45,.14,.13)*s
		var c := b+up*.49
		art.rod(a,b,.14*s,.13*s,"438651")
		art.rod(b,c,.14*s,.106*s,"609649")
		_bloom(c+Vector3.UP*.08*s,.21*s,"e0387e",[7,.8,.5,2,"#ffd86a"])
	_tuft(p,.32*s,"988537")

func _bloom(at: Vector3,r: float,hex: String,kind: Array,face := Basis.IDENTITY) -> void:
	FlowerMesh.bloom(_dot,at,r,Color(hex),kind,face)

func _dot(p: Vector3,c: Color) -> void:
	art.vertices.append(art.transform*p)
	art.colors.append(c)

## Vitória-régia: folha redonda com o corte até o meio, borda virada, e a flor aberta.
func _lily(at: Vector3,turn: float) -> void:
	for i in 11:
		var u := turn+TAU*(i+.4)/12.
		var v := turn+TAU*(i+1.4)/12.
		var p := at+Vector3(cos(u),0,sin(u))*.42
		var q := at+Vector3(cos(v),0,sin(v))*.42
		art.tri(at,p,q,"5eac46" if i%2 else "4f9a3e")
		art.quad(p,q,q*1.0+(q-at)*.10+Vector3.UP*.05,p+(p-at)*.10+Vector3.UP*.05,"8cc65a")
	_bloom(at+Vector3(cos(turn),.05,sin(turn))*.12,.27,"f58aa8",[8,.78,.5,3,"#ffd24a"])

## Flor do deserto em touceira, com caule e folha.
func _wildflower(p: Vector3,s: float,hex: String,kind: Array) -> void:
	for k in 4:
		var t := k*1.9+p.x
		var top := p+Vector3(cos(t)*.17,(.42-.06*k),sin(t)*.17)*s
		art.rod(p-Vector3.UP*.04,top,.016*s,.011*s,"5c8a3a",4)
		for j in 2:
			FlowerMesh.leaf(_dot,p.lerp(top,.2+.3*j),Vector3(cos(t+2.*j),.4,sin(t+2.*j))*.20*s,.045*s,Color("5f9440"))
		_bloom(top,(.15-.014*k)*s,hex,kind,Basis(Vector3(sin(t),0,-cos(t)),-.42))

func _palm(land: Node3D,p: Vector3,h: float) -> void:
	var drift := Vector3.RIGHT.rotated(Vector3.UP,rng.randf()*TAU)*h*.16
	var a := p-Vector3.UP*.24
	for i in 8:
		var b := p+Vector3.UP*h*(i+1)/8.+drift*sin(PI*(i+1)/13.)
		art.rod(a,b,.27-i*.01,.24-i*.01,"8e4826" if i%2 else "af6031",7)
		art.rod(b-Vector3.UP*.12,b,.26-i*.01,.31-i*.01,"c57c40",7)
		a = b
	for i in 14:
		var out := Vector3.RIGHT.rotated(Vector3.UP,i*2.4)
		var tangent := out.cross(Vector3.UP)
		var span := rng.randf_range(2.55,3.85)*(1.-.19*(i%2))
		var rise := 1.0 if i%2 else -.22
		var col: String = ["388149","89be35","23664c","69aa36"][i%4]
		var prev := a
		for k in range(1,9):
			var u := k/8.
			var b := a+out*span*u+Vector3.UP*(rise*u+sin(u*PI)*1.06-.55*u*u)
			var width := .49*pow(sin(PI*(u-.05)),.55)
			for d: float in [-1,1]:
				var side := tangent*d*width+out*.35-Vector3.UP*.27
				art.quad(prev,b,b+side,prev+side*.78,col)
			prev = b
	for d in 4:      # cachos de tâmara: talo curvado e frutas compridas
		var way := Vector3.RIGHT.rotated(Vector3.UP,d*1.57+.4)
		var bend := a+way*.42-Vector3.UP*.10
		art.rod(a-Vector3.UP*.05,bend,.045,.035,"d98f2e",4)
		for k in 9:
			var t := k*2.4
			var hang := bend+Vector3(cos(t)*.09,-.10-.055*k,sin(t)*.09)*(1.+.012*k)
			art.rod(hang,hang-Vector3.UP*.13+Vector3(cos(t),0,sin(t))*.02,.050,.030,["a8481a","c05c20","8a3414"][k%3],5)
	Art.solid(land,p+Vector3.UP*1.6+drift*.27,Vector3(.54,3.4,.54))

func _oasis(land: Node3D) -> void:
	var water := MeshInstance3D.new()
	var pool := PlaneMesh.new()
	pool.size = Vector2(30,20)
	pool.subdivide_width = 8
	pool.subdivide_depth = 8
	water.mesh = pool
	water.position = Vector3(Map.POOL.x,2.05,Map.POOL.y)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/azhar_water.gdshader")
	water.material_override = mat
	land.add_child(water)
	for i in 96:
		var a := TAU*i/96.
		var x := Map.POOL.x+cos(a)*13.2
		var z := Map.POOL.y+sin(a)*8.92
		var p := _pos(x,z)
		if i in [1,4,12,33,40,44,53,56,65,69,77,86,89]:
			_palm(land,p,rng.randf_range(3.8,6.8))
		if i%3:
			_tuft(p,rng.randf_range(.28,.92),"96bc37" if i%2 else "478039")
		if i%5==0:
			art.gem(p,Vector3(.74,.41,.64),"b37e55",6)
		if i%6==2:
			var by := _pos(Map.POOL.x+cos(a)*14.3,Map.POOL.y+sin(a)*9.9)
			_wildflower(by,1.25,["f0589a","ffb52e","f4f1e6","e2574c"][(i/6)%4],[[7,1.0,.4,2,"#ffd86a"],[11,.62,.1,2,"#7a4420"],[12,.5,.04,1,"#f0b52e"],[5,1.35,.34,1,"#2b1a22"]][(i/6)%4])
		if i in [8,9,24,30,52,53,54,75]:
			var leaf := Vector3(Map.POOL.x+cos(a)*9,2.08,Map.POOL.y+sin(a)*5.5)
			_lily(leaf,a)
	for i in 6:
		art.box(Vector3(-28+i*.02,2.68,18.6+i*.65),Vector3(2.15,.18,.62),"ab693d",.025*i)
	for x: float in [-29.,-27.]:
		for z: float in [18.7,21.7]:
			art.rod(Vector3(x,1,z),Vector3(x,3,z),.09,.11,WOOD)
	Art.solid(land,Vector3(-28,2.56,20.24),Vector3(2.1,.42,3.92))


func _stall(land: Node3D,p: Vector3,col: String,trade: String) -> void:
	for d: float in [-1,1]:
		for z: float in [-1.28,1.28]:
			art.rod(p+Vector3(d*2,-.2,z),p+Vector3(d*2,2.72,z),.081,.095,WOOD)
			art.gem(p+Vector3(d*2,2.8,z),Vector3.ONE*.132,GOLD)
	for i in 8:
		var dye := col if i%2==0 else "ffdb93"
		var a := p+Vector3(-2.2+.55*i,2.66,-1.45)
		var b := a+Vector3(.55,0,0)
		for j in 6:
			var u := Vector3(0,sin(j*PI/6.)*.55-j*.052,j*.51)
			var v := Vector3(0,sin((j+1)*PI/6.)*.55-(j+1)*.052,(j+1)*.51)
			art.quad(a+u,b+u,b+v,a+v,dye)
		art.tri(a+Vector3(0,-.31,3.06),b+Vector3(0,-.31,3.06),a+Vector3(.275,-.83,3.06),dye)
	art.box(p+Vector3(0,.51,.52),Vector3(3.83,1,1.13),WOOD)
	art.box(p+Vector3(0,1,.52),Vector3(4.06,.15,1.26),"cc8342")
	Art.solid(land,p+Vector3(0,.53,.52),Vector3(4.1,1.1,1.35))
	Goods.fill(art,p,trade)
	for i in 3:
		var size := Vector3(3.84-i*.32,.026,2.7-i*.32)
		art.box(p+Vector3(0,.04+i*.026,2.58),size,[col,LIGHT,col][i])
	for i in 6:
		art.box(p+Vector3(i*.5-1.25,.122,2.58),Vector3(.29,.05,.37),GOLD,PI/4)

func _bazaar(land: Node3D) -> void:
	var homes := Homes.new(land,art)
	homes.domed(_pos(-68,6),7.,4.6,"mel")
	homes.storeyed(_pos(-58,3),8.,6.2,"cal")
	homes.tower(_pos(-49,6),4.7,8.5,"barro")
	homes.breezy(_pos(-74,16),6.,4.,"areia")
	homes.storeyed(_pos(-69,26),6.,5.6,"rosa")
	homes.domed(_pos(-48,27),5.,4.,"barro")
	_stall(land,_pos(-63,10),"b42736","tempero")
	_stall(land,_pos(-55,10),"1d8289","fruta")
	_stall(land,_pos(-67,18),"603b84","pano")
	_stall(land,_pos(-55,22),"c55225","louca")
	for pt: Vector2 in [Vector2(-72,10),Vector2(-70,12),Vector2(-45,4),Vector2(-48,19),Vector2(-65,23),Vector2(-54,5)]:
		_palm(land,_pos(pt.x,pt.y),rng.randf_range(4,7))
	var mid := _pos(-59,16)
	# A fonte tem água viva e nasce à parte (desert_fountain.gd); aqui fica só o corpo sólido.
	var tank := StaticBody3D.new()
	tank.position = mid+Vector3.UP*.5
	var round := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 2.5
	shape.height = 1.2
	round.shape = shape
	tank.add_child(round)
	land.add_child(tank)
	for row in 2:
		for i in 28:
			var a := _pos(-70+i*.78,12+row*7,4.6-.9*sin(PI*i/28.))
			var b := _pos(-70+(i+1)*.78,12+row*7,4.6-.9*sin(PI*(i+1)/28.))
			art.rod(a,b,.034,.034,WOOD,4)
			art.tri(a,b,(a+b)*.5+Vector3(0,-.62,.16),["c94830","f5bc44","2ea5ac"][i%3])
		for i in 2:
			var post := _pos(-70+i*21.84,12+row*7)
			art.rod(post,post+Vector3.UP*4.9,.09,.066,WOOD)

func _obelisk(land: Node3D,p: Vector3,h: float) -> void:
	var r := h*.15
	for j in 3:
		art.box(p+Vector3.UP*(j*.28-.1),Vector3(2.34*r-.23*j,.32,2.34*r-.23*j),STONE if j==1 else LIGHT)
	art.taper(p+Vector3.UP*.51,Vector2.ONE*r,Vector2.ONE*r*.61,h-.51,DEEP,4,PI/4)
	art.taper(p+Vector3.UP*h,Vector2.ONE*r*.67,Vector2.ONE*.008,r*1.4,GOLD,4,PI/4)
	for i in 5:
		var y := h*(.27+.135*i)
		for j in 4:
			var outward := Vector3.BACK.rotated(Vector3.UP,j*PI/2)
			var q := p+Vector3.UP*y+outward*r*(.76-.277*y/h)
			art.box(q,Vector3(r*.28,r*.28,.12),GOLD,j*PI/2,PI/4)
			art.box(q-Vector3.UP*r*.29,Vector3(r*.39,.048,.11),JADE,j*PI/2)
	Art.solid(land,p+Vector3.UP*h*.5,Vector3(1.56*r,h,1.56*r))

func _pyramid(land: Node3D) -> void:
	var center := _pos(0,-71)
	for i in 16:
		var size := 30.-1.78*i
		var a := center+Vector3.UP*(i*1.21-.26)
		art.box(a+Vector3.UP*.56,Vector3(size,1.22,size),["cb7032","eea252","d98943","e39a4d"][i%4])
		art.box(a+Vector3.UP*1.14,Vector3(size+.12,.18,size+.12),LIGHT if i%4==0 else "f4b363")
		Art.solid(land,a+Vector3.UP*.56,Vector3(size,1.22,size))
		for d: float in [-1,1]:
			art.box(a+Vector3(d*(size*.5-.32),.55,size*.5),Vector3(.66,1.15,.23),GOLD)
	art.taper(center+Vector3.UP*19.1,Vector2.ONE*2.15,Vector2.ONE*.01,3.6,"ffcc51",4,PI/4)
	for i in 42:
		var z := 17.6-i*.379
		var y := .148+i*.426
		art.box(center+Vector3(0,y,z),Vector3(4.55,.46,.46),"f4c170")
		for d: float in [-1,1]:
			art.box(center+Vector3(d*2.55,y+.21,z),Vector3(.65,.91,.45),DEEP if i%6 else GOLD)
	var door := center+Vector3(0,0,16.8)
	art.box(door+Vector3.UP*2.79,Vector3(4.83,6.,1.76),DEEP)
	for d: float in [-1,1]:
		art.box(door+Vector3(d*2.8,3.,0),Vector3(1.18,6.25,2.4),LIGHT)
		_obelisk(land,_pos(d*6.3,-50),7.4)
		_obelisk(land,_pos(d*12,-57),5.7)
	art.box(door+Vector3.UP*6.1,Vector3(8.3,1.1,3.2),STONE)
	art.box(door+Vector3.UP*6.52,Vector3(8.68,.33,3.43),GOLD)
	art.gem(door+Vector3(0,3.46,1.),Vector3(1.33,1.33,.28),GOLD,16)
	art.gem(door+Vector3(0,3.46,1.24),Vector3(.86,.86,.12),JADE,12)
	for i in 12:
		var a := i*TAU/12
		art.box(door+Vector3(cos(a)*1.72,3.46+sin(a)*1.72,1.02),Vector3(.54,.16,.19),GOLD,0,-a)
	Art.solid(land,door+Vector3.UP*3,Vector3(6.7,6.,2.55))
	for i in 32:
		var a := TAU*i/32
		var p := _pos(10*cos(a),-43+10*sin(a),.034)
		art.box(p,Vector3(.6,.08,1.8),STONE if i%4 else DEEP,-a)
		art.box(p+Vector3.UP*.05,Vector3(.3,.04,.43),GOLD,-a+PI/4)


func _ravine(land: Node3D) -> void:
	for d: float in [-1,1]:
		for i in 7:
			var at := _pos(57+d*(12+rng.randf()*5),-40+i*7.2)
			var wide := rng.randf_range(4.8,7.8)
			var tall := rng.randf_range(5,11)
			if (d<0 and i<2) or (d>0 and i==6):      # por aqui passam as trilhas do Poço e do Colosso
				rng.randf()
				continue
			_mesa(land,at,wide,tall)
		for i in 7:
			var z := -34.+i*2.74
			var root := _pos(56+d*6.4,z,-.55)
			var h := (1.-absf(i-3)*.093)
			var first := root
			for j in 6:
				var t := (j+1)/6.
				var point := root+Vector3(d*(sin(t*PI)*3.2-t*4.8),h*t*8.74,-t*1.9)
				art.rod(first,point,.55-j*.08,.55-(j+1)*.08,BONE,7)
				first = point
			Art.solid(land,root+Vector3.UP,Vector3(.93,3,.93))
	var skull := _pos(48,-17,.93)
	art.gem(skull,Vector3(2.55,1.96,2.84),BONE,9)
	art.gem(skull+Vector3(0,-.32,2.48),Vector3(1.47,.84,1.55),"e9c481")
	for d: float in [-1,1]:
		art.gem(skull+Vector3(d*1.33,.4,1.97),Vector3(.63,.77,.61),"482821")
		art.rod(skull+Vector3(d*1.5,1,-.5),skull+Vector3(d*3.72,2.85,-2.15),.56,.018,BONE)
		for j in 4:
			art.rod(skull+Vector3(d*1.18,-.39,1.4+j*.53),skull+Vector3(d*1.05,-1.22,1.4+j*.53),.22,.01,"fff0ca")
	Art.solid(land,skull,Vector3(4.,3.,5.))

func _arches(land: Node3D) -> void:
	for row in 3:
		var center := _pos(59,30-row*7.)
		for d: float in [-1,1]:
			var p := center+Vector3.RIGHT*d*4
			var h := 4.45 if row!=1 or d==1 else 2.56
			art.box(p+Vector3.UP*.32,Vector3(2.32,.72,2.32),STONE)
			art.rod(p+Vector3.UP*.64,p+Vector3.UP*h,.93,.72,"e2a464",10)
			for j in 3:
				art.rod(p+Vector3.UP*(h-.22+j*.21),p+Vector3.UP*(h+j*.21),1.04,1.13,[DEEP,GOLD,LIGHT][j],10)
			Art.solid(land,p+Vector3.UP*h*.5,Vector3(1.78,h,1.78))
		for k in 17:
			if row==1 and k>4:
				continue
			var a := PI*(k+.5)/17.
			var p := center+Vector3(cos(a)*4,4.85+sin(a)*4,0)
			art.box(p,Vector3(1.45,.83,1.64),LIGHT if k%2 else "d18047",0,-a)
			art.box(p+Vector3.BACK*.826,Vector3(.65,.43,.073),DEEP if k%2 else GOLD,0,-a)
	for i in 17:
		var p := _pos(50+rng.randf()*4,17+rng.randf()*11)
		art.box(p,Vector3(1.4,.75,.94),STONE,rng.randf()*PI,rng.randf()*.6)
	for d: float in [-1,1]:
		_obelisk(land,_pos(59+8*d,23),5.6)
		_mesa(land,_pos(59+21*d,23),6.,8.)

func _caravan(land: Node3D) -> void:
	var p := _pos(25,53)
	art.box(p+Vector3.UP,Vector3(2.7,.34,4.67),WOOD)
	Art.solid(land,p+Vector3.UP,Vector3(3.3,2.6,4.74))
	for d: float in [-1,1]:
		for j in 3:
			art.box(p+Vector3(d*1.26,1.23+j*.27,0),Vector3(.22,.24,4.5),"aa5a29")
		for z: float in [-1.51,1.51]:
			var wheel := p+Vector3(1.47*d,.81,z)
			art.rod(wheel-Vector3.RIGHT*.13,wheel+Vector3.RIGHT*.13,.88,.88,"522a21",12)
			for i in 8:
				art.rod(wheel+Vector3.RIGHT*d*.15,wheel+Vector3.RIGHT*d*.15+Vector3(0,.76,0).rotated(Vector3.RIGHT,PI*i/4),.068,.068,"d39651")
			art.rod(wheel,wheel+Vector3.RIGHT*d*.32,.21,.21,GOLD)
		art.rod(p+Vector3(d,1,2),p+Vector3(d,.17,5),.12,.1,WOOD)
	for j in 8:
		var u := j*PI/8
		var v := (j+1)*PI/8
		var a := p+Vector3(1.39*cos(u),1.85+sin(u)*1.4,-2.35)
		var b := p+Vector3(1.39*cos(v),1.85+sin(v)*1.4,-2.35)
		for i in 7:
			var l := Vector3.BACK*i*.67
			var k := l+Vector3.BACK*.67
			art.quad(a+l,b+l,b+k,a+k,"a3312c" if i%2 else "f8d595")
	for i in 5:
		var q := _pos(27.5+rng.randf()*3,50+rng.randf()*6)
		art.gem(q+Vector3.UP*.42,Vector3(.51,.59,.51),"af5436")
		art.rod(q+Vector3.UP*.87,q+Vector3.UP*1.12,.21,.32,LIGHT)
		art.rod(q+Vector3.UP*1.12,q+Vector3.UP*1.14,.24,.24,"502420")

func _mine(land: Node3D) -> void:
	for i in 8:
		var tall := 6.+rng.randf()*5
		if i==0:      # a trilha entra na mina por aqui
			rng.randf()
			continue
		_mesa(land,_pos(-70+cos(i*.46)*11,-48-sin(i*.46)*9),4.,tall)
	for i in 7:
		var p := _pos(-77+cos(i*1.6)*4,-45+sin(i*1.6)*5)
		for j in 4:
			var end := Vector3(.74,1.+rng.randf()*1.9,0).rotated(Vector3.UP,j*1.57)
			art.rod(p,p+end,.53,.09,JADE if j%2 else "cb6a33",5)

func _ores(land: Node3D) -> void:
	var ore_visuals := preload("res://scripts/world/ore_visuals.gd")
	rng.seed = 735054
	var near: Array = (land.get_meta("blocks",[]) as Array).duplicate()
	for i in 4:
		var at := _pos(-74+i*3.7,-52+sin(i)*1.82,.0)
		for turn in 12:      # encosta na pedra da mina, sem entrar nela
			for b: Vector3 in near:
				var away := Vector2(at.x-b.x,at.z-b.y)
				if away.length() < b.z+1.0:
					away = away.normalized()*(b.z+1.02)
					at = _pos(b.x+away.x,b.y+away.y)
		near.append(Vector3(at.x,at.z,1.3))
		var ore := preload("res://scripts/world/resource_node.gd").new()
		ore.name = "SunOre%d" % i
		ore.position = at
		land.add_child(ore)
		var shape := SphereShape3D.new()
		shape.radius = .83
		ore.setup("copper",null,null,shape,Vector3(0,.35,0),4)
		ore_visuals.build(ore.get_node("Visual") as Node3D,"sun_copper",i)

func _road(land: Node3D) -> void:
	for pt: Vector2 in [Vector2(6,73),Vector2(-12,44),Vector2(-15,28),Vector2(-46,22),Vector2(-6,1),Vector2(7,-26),Vector2(-39,-46),Vector2(35,41),Vector2(59,7),Vector2(-65,-12)]:
		var p := _pos(pt.x,pt.y)
		blocks.append(Vector3(pt.x,pt.y,.4))
		art.rod(p-Vector3.UP*.3,p+Vector3.UP*3.45,.13,.074,WOOD)
		art.rod(p+Vector3.UP*3.26,p+Vector3(1.64,3.26,0),.06,.06,WOOD)
		art.gem(p+Vector3.UP*3.51,Vector3.ONE*.16,GOLD)
		var a := p+Vector3(.24,3.23,0)
		for i in 4:
			var b := a+Vector3(.32,0,.1*sin(i*2.))
			var size := Vector3.DOWN*1.44
			art.quad(a,b,b+size,a+size,"ac2e21" if i%3 else GOLD)
			art.tri(a+size,b+size,(a+b)*.5+size*1.3,"bf4b29")
			a = b
	for p: Vector2 in [Vector2(28,78),Vector2(-18,72),Vector2(-36,61),Vector2(-40,57),Vector2(40,63),Vector2(21,12),Vector2(25,7),Vector2(-74,-19),Vector2(-51,-24),Vector2(-33,-21),Vector2(30,-53),Vector2(-36,-70),Vector2(23,-74),Vector2(80,-57),Vector2(-90,31),Vector2(-86,39)]:
		_mesa(land,_pos(p.x,p.y),rng.randf_range(4,7),rng.randf_range(5,10))


func _tombs(land: Node3D) -> void:
	# Lápides abertas marcam as rotas das múmias. Deixa o centro livre para lutar.
	for spot: Vector2 in [Vector2(-9,-25),Vector2(-20,-57),Vector2(24,-49),Vector2(51,-9)]:
		var p := _pos(spot.x,spot.y-3.65,-.12)
		blocks.append(Vector3(spot.x-1.,spot.y-1.6,5.5))
		for j in 3:
			art.box(p+Vector3.UP*(j*.24-.16),Vector3(3.81-.37*j,.47,3.-.34*j),STONE if j!=1 else LIGHT)
		art.box(p+Vector3.UP*1.85,Vector3(2.94,3.28,1.7),"622e32")
		Art.solid(land,p+Vector3.UP*1.57,Vector3(3.17,4.44,2.26))
		for s: float in [-1,1]:
			art.box(p+Vector3(1.22*s,2.13,.6),Vector3(.68,3.33,.94),"dd9650")
			for j in 6:
				art.box(p+Vector3(1.22*s,1.13+j*.42,1.084),Vector3(.27,.148,.065),DEEP,0,s*sin(j))
			art.box(p+Vector3(1.22*s,3.63,.59),Vector3(.84,.24,1.16),GOLD)
		art.box(p+Vector3.UP*3.89,Vector3(3.6,.48,2.65),DEEP)
		art.box(p+Vector3.UP*4.16,Vector3(3.76,.14,2.79),GOLD)
		art.gem(p+Vector3(0,4.36,.94),Vector3(.59,.59,.49),STONE,12)
		art.gem(p+Vector3(0,4.36,1.26),Vector3(.473,.473,.157),GOLD,12)
		art.taper(p+Vector3(0,.5,.84),Vector2(.49,.26),Vector2(.838,.31),2.1,JADE,8)
		art.gem(p+Vector3(0,2.62,.826),Vector3(.831,.808,.328),JADE)
		art.gem(p+Vector3(0,2.7,1.086),Vector3(.443,.577,.214),GOLD,10)
		for s: float in [-1,1]:
			art.box(p+Vector3(s*.188,2.84,1.269),Vector3(.24,.07,.086),DEEP,0,-.26*s)
			art.rod(p+Vector3(s*.412,1.48,1.14),p+Vector3(s*-.36,2.07,1.17),.107,.103,GOLD)
		for j in 4:
			art.box(p+Vector3(0,.69+j*.186,1.127),Vector3(.72+j*.096,.071,.066),GOLD)
		for i in 5:
			var base := _pos(spot.x-4.8+i*.24,spot.y+3.2-i*1.53,-.32)
			var h := 1.62+.923*cos(i*1.38)
			art.box(base+Vector3.UP*h*.5,Vector3(1.3,h,1.4),LIGHT)
			art.box(base+Vector3.UP*h,Vector3(1.35,.18,1.43),STONE)
			Art.solid(land,base+Vector3.UP*h*.5,Vector3(1.3,h,1.4))


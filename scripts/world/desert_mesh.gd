extends RefCounted
## Um lote de faces planas por trecho ou articulação. Cores por vértice.
var vertices := PackedVector3Array()
var colors := PackedColorArray()
var _color := Color.WHITE
var _last := ""
var transform := Transform3D.IDENTITY

func tri(a: Vector3,b: Vector3,c: Vector3,hex: String) -> void:
	if hex != _last:
		_color = Color(hex)
		_last = hex
	vertices.append(transform*a)
	vertices.append(transform*b)
	vertices.append(transform*c)
	for i in 3:
		colors.append(_color)

func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,hex: String) -> void:
	tri(a,b,c,hex)
	tri(a,c,d,hex)

func taper(at: Vector3, bottom: Vector2, top: Vector2, h: float, hex: String, n := 8, turn := 0.0, rot := Basis.IDENTITY) -> void:
	var high := at + rot.y*h
	for i in n:
		var a := turn+TAU*i/n
		var b := turn+TAU*(i+1)/n
		var u := rot.x*cos(a)
		var v := rot.z*sin(a)
		var s := rot.x*cos(b)
		var t := rot.z*sin(b)
		var p := at+u*bottom.x+v*bottom.y
		var q := at+s*bottom.x+t*bottom.y
		var r := high+s*top.x+t*top.y
		var w := high+u*top.x+v*top.y
		quad(p,q,r,w,hex)
		tri(high,w,r,hex)
		tri(at,q,p,hex)

func box(at: Vector3,size: Vector3,hex: String,turn := 0.0,tilt := 0.0) -> void:
	var rot := Basis(Vector3.UP, turn)*Basis(Vector3.FORWARD,tilt)
	var feet := Vector2(size.x,size.z)*0.70710678
	taper(at-rot.y*size.y*0.5,feet,feet,size.y,hex,4,PI/4,rot)

func rod(a: Vector3,b: Vector3,r: float,end: float,hex: String,n := 7) -> void:
	var v := b-a
	var rot := Basis(Quaternion(Vector3.UP,v.normalized()))
	taper(a,Vector2.ONE*r,Vector2.ONE*maxf(0.002,end),v.length(),hex,n,0,rot)

func gem(at: Vector3,size: Vector3,hex: String,n := 8,rot := Basis.IDENTITY) -> void:
	for j in 4:
		var a := PI*(j/4.0-0.5)
		var b := a+PI/4
		var base := at+rot.y*(size.y*sin(a))
		var edge := Vector2(size.x,size.z)
		var high := at+rot.y*(size.y*sin(b))
		for i in n:
			var u := TAU*i/n
			var v := TAU*(i+1)/n
			var l := rot.x*cos(u)*edge.x+rot.z*sin(u)*edge.y
			var r := rot.x*cos(v)*edge.x+rot.z*sin(v)*edge.y
			if j > 0:
				tri(base+l*cos(a),base+r*cos(a),high+r*cos(b),hex)
			if j < 3:
				tri(base+l*cos(a),high+r*cos(b),high+l*cos(b),hex)

func finish(parent: Node3D,title: String,mat: Material = null) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for i in vertices.size():
		surface.set_color(colors[i])
		surface.add_vertex(vertices[i])
	surface.generate_normals()
	surface.index()
	var draw := MeshInstance3D.new()
	draw.name = title
	draw.mesh = surface.commit()
	if mat == null:
		mat = paint()
	draw.material_override = mat
	parent.add_child(draw)
	return draw

static func paint() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.86
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat

static func solid(parent: Node3D, at: Vector3, size: Vector3, yaw := 0.0) -> void:
	var body := StaticBody3D.new()
	body.position = at
	body.rotation.y = yaw
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)


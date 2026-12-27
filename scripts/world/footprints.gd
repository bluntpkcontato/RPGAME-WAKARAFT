extends MultiMeshInstance3D
## Pegadas de quem anda: um anel de marcas reaproveitadas, todas num só desenho.
## O shader apaga cada uma pela idade; aqui só se escreve quando um pé sai do chão.
## Visual apenas: cada jogador desenha as suas, nada passa pela rede.

enum { BOOT, PAW, CLAW, CAMEL, BURROW, PIN }
const CAPACITY := 420
## Quanto dura (s), força e cor da terra em cada chão.
const SURFACES := {
	"sand": [34.0, 0.72, Color("#a5835a")],
	"dune": [52.0, 0.91, Color("#b66a37")],
	"dirt": [22.0, 0.70, Color("#6e5338")],
	"grass": [12.0, 0.58, Color("#37351f")],
	"snow": [45.0, 0.62, Color("#7f9fc6")],
}

## Quantas marcas de cada tipo desde o último clear().
var made := {}
var _next := 0


func _ready() -> void:
	add_to_group("track_layer")
	name = "Footprints"
	top_level = true
	global_transform = Transform3D.IDENTITY
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/footprint.gdshader")
	mat.render_priority = -1      # por baixo de avisos de golpe e anéis
	quad.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = CAPACITY
	multimesh.visible_instance_count = 0
	custom_aabb = AABB(Vector3(-2000, -200, -2000), Vector3(4000, 400, 4000))


## size = largura e comprimento em metros. left espelha a marca.
func add(at: Vector3, forward: Vector3, size: Vector2, kind: int, surface: String, left: bool, clock: float) -> void:
	if surface=="sand" and WorldTerrain.Desert.holds(at.x):
		surface = "dune"
		if kind==BOOT:
			size *= Vector2(1.62,1.22)
	var rule: Array = SURFACES[surface]
	var up := WorldTerrain.normal_at(at.x, at.z)
	var ahead := (forward - up * forward.dot(up)).normalized()
	var right := ahead.cross(up).normalized()
	var spot := Vector3(at.x, WorldTerrain.height_at(at.x, at.z) + 0.02, at.z)
	multimesh.set_instance_transform(_next, Transform3D(Basis(right * size.x * (-1.0 if left else 1.0), up, -ahead * size.y), spot))
	multimesh.set_instance_color(_next, (rule[2] as Color).srgb_to_linear())
	multimesh.set_instance_custom_data(_next, Color(clock, float(rule[0]), float(rule[1]), float(kind)))
	made[kind] = int(made.get(kind, 0)) + 1
	_next = (_next + 1) % CAPACITY
	multimesh.visible_instance_count = maxi(multimesh.visible_instance_count, _next if _next > 0 else CAPACITY)

func hoof(at: Vector3, forward: Vector3, left: bool) -> void:
	if at.distance_squared_to(get_parent().get("_center"))<625.0:
		add(at,forward,Vector2(.38,.52),CAMEL,"dune",left,get_parent().get("_clock"))


func clear() -> void:
	made.clear()
	_next = 0
	multimesh.visible_instance_count = 0


## Chão que guarda marca: "grass", "dirt", "sand", "snow" ou "" (pedra, ponte, água, escarpa).
static func surface_at(at: Vector3, tree: SceneTree) -> String:
	if absf(at.y - WorldTerrain.height_at(at.x, at.z)) > 0.22:
		return ""      # ponte, cais, piso de casa, caverna
	var water := WorldTerrain.water_surface_at(at)
	if not is_nan(water) and water > at.y - 0.02:
		return ""
	if WorldTerrain.slope_deg(at.x, at.z) > 30.0:
		return ""
	if WorldTerrain.Desert.holds(at.x):
		return "sand"
	if at.z < WorldTerrain.SnowMap.EDGE_Z:
		return "snow" if WorldTerrain.SnowMap.ice_at(at.x, at.z) > -0.6 else ""
	if WorldTerrain.QUAY.has_point(Vector2(at.x, at.z)):
		return ""
	for floor_mesh in tree.get_nodes_in_group("paved_floor"):
		if (floor_mesh.get_meta("paved_at") as Callable).call(at):
			return ""
	if at.z > WorldTerrain.coast_z(at.x) - 17.0:
		return "sand"
	for trail in tree.get_nodes_in_group("dirt_trail"):
		if trail.call("covers", at):
			return "dirt"
	return "grass"

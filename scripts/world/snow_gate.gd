extends Node3D
## Portão do Degelo: portal monumental das Terras Nevadas de volta à Passagem Gélida.
## Local +Z aponta para o pátio de chegada (sudeste, de frente para a câmera isométrica).

const FarPlaces = preload("res://scripts/world/far_places.gd")
const SealShader = preload("res://shaders/cave_seal.gdshader")
const InlayShader = preload("res://shaders/waystone_inlay.gdshader")

var _light: OmniLight3D
var _clock := 0.0


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("snow_gate")

	# Véu principal azul-ciano, visível tanto sob a neve clara do dia quanto à noite.
	var outer_quad := QuadMesh.new()
	outer_quad.size = Vector2(5.7, 6.2)
	var veil := MeshInstance3D.new()
	veil.name = "OuterVeil"
	veil.mesh = outer_quad
	veil.position = Vector3(0, 3.1, 0.0)
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = SealShader
	mat.set_shader_parameter("tint", Color("#4cd4ff"))
	mat.set_shader_parameter("strength", 1.35)
	veil.material_override = mat
	add_child(veil)

	# Núcleo luminoso interno um pouco recuado para dar profundidade ao portal.
	var inner_quad := QuadMesh.new()
	inner_quad.size = Vector2(4.6, 5.5)
	var core := MeshInstance3D.new()
	core.name = "InnerVeil"
	core.mesh = inner_quad
	core.position = Vector3(0, 2.85, -0.35)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var core_mat := ShaderMaterial.new()
	core_mat.shader = SealShader
	core_mat.set_shader_parameter("tint", Color("#a8f4ff"))
	core_mat.set_shader_parameter("strength", 0.85)
	core.material_override = core_mat
	add_child(core)

	# Sigilo rúnico aceso no centro do pátio de chegada (ENTRY = local z +7.07).
	var inlay_mesh := PlaneMesh.new()
	inlay_mesh.size = Vector2(6.6, 6.6)
	var inlay_mat := ShaderMaterial.new()
	inlay_mat.shader = InlayShader
	inlay_mat.set_shader_parameter("charge", 1.0)
	var inlay := MeshInstance3D.new()
	inlay.name = "ArrivalRunicInlay"
	inlay.mesh = inlay_mesh
	inlay.material_override = inlay_mat
	inlay.position = Vector3(0.0, 0.11, 7.07)
	inlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inlay)

	# Fagulhas de geada subindo pelo vão do portal.
	var motes := CPUParticles3D.new()
	motes.name = "PortalMotes"
	motes.amount = 34
	motes.lifetime = 3.2
	motes.preprocess = 3.2
	motes.position = Vector3(0, 0.4, 0.15)
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(2.4, 0.3, 0.5)
	motes.direction = Vector3(0, 1, 0.15)
	motes.spread = 16.0
	motes.gravity = Vector3(0, 0.12, 0)
	motes.initial_velocity_min = 0.8
	motes.initial_velocity_max = 1.7
	motes.scale_amount_min = 0.55
	motes.scale_amount_max = 1.25
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.78, 1.0])
	ramp.colors = PackedColorArray([Color(0.55, 0.94, 1.0, 0.0), Color(0.75, 0.97, 1.0, 0.9), Color(0.35, 0.85, 1.0, 0.7), Color(0.3, 0.8, 1.0, 0.0)])
	motes.color_ramp = ramp
	var mote_quad := QuadMesh.new()
	mote_quad.size = Vector2(0.18, 0.18)
	var mote_dot := GradientTexture2D.new()
	mote_dot.width = 32
	mote_dot.height = 32
	mote_dot.fill = GradientTexture2D.FILL_RADIAL
	mote_dot.fill_from = Vector2(0.5, 0.5)
	mote_dot.fill_to = Vector2(1.0, 0.5)
	mote_dot.gradient = Gradient.new()
	mote_dot.gradient.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	mote_dot.gradient.colors = PackedColorArray([Color.WHITE, Color(0.75, 0.96, 1.0, 0.85), Color(0.4, 0.85, 1.0, 0.0)])
	var mote_mat := StandardMaterial3D.new()
	mote_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mote_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mote_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mote_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mote_mat.vertex_color_use_as_albedo = true
	mote_mat.albedo_texture = mote_dot
	mote_quad.material = mote_mat
	motes.mesh = mote_quad
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	motes.visibility_range_end = 75.0
	add_child(motes)

	# Luz principal voltada para o pátio (+Z local) para iluminar o arco e o chão.
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 3.4, 1.8)
	_light.light_color = Color("#6be0ff")
	_light.light_energy = 3.2
	_light.omni_range = 16.0
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 54.0
	_light.distance_fade_length = 16.0
	add_child(_light)

	var status := Label3D.new()
	status.name = "StatusLabel"
	status.position = Vector3(0, 7.65, 1.65)
	status.font_size = 30
	status.outline_size = 10
	status.pixel_size = 0.0082
	status.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	status.modulate = Color("#9eeeff")
	status.visibility_range_end = 48.0
	status.text = "Retorno · Passagem Gélida / Return · Frost Pass"
	add_child(status)


func _process(delta: float) -> void:
	_clock += delta
	if is_instance_valid(_light):
		_light.light_energy = 3.2 + sin(_clock * 2.2) * 0.35


func distance_to(at: Vector3) -> float:
	return Vector2(at.x - global_position.x, at.z - global_position.z).length()


func interaction_radius() -> float:
	return 5.2


func interaction_info(_player: Node) -> Dictionary:
	return {"kind": "north_pass", "priority": 4, "hold": 0.45, "ok": true, "text": "Voltar · Passagem Gélida / Return · Frost Pass"}


@rpc("any_peer", "call_local", "reliable")
func request_use() -> void:
	if not multiplayer.is_server():
		return
	var director := get_tree().get_first_node_in_group("director")
	if director == null or not bool(director.call("is_running")):
		return
	var peer := maxi(multiplayer.get_remote_sender_id(), 1)
	var player: Node3D = director.call("player_for_peer", peer)
	if player == null or distance_to(player.global_position) > 6.8:
		return
	var travel := get_tree().get_first_node_in_group("fast_travel")
	travel.call("carry", player, peer, Vector3(FarPlaces.PASS.x, FarPlaces.PASS_H + 0.1, FarPlaces.PASS.y + 1.0))
	director.rpc_id(peer, "_rpc_event", "campaign", "De volta ao Ermo / Back in the Wilds")

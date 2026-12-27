extends Node3D

const Map = preload("res://scripts/world/desert_map.gd")
const Art = preload("res://scripts/world/desert_mesh.gd")
var returning := false
var _veil: ShaderMaterial
var _sign: Label3D
var _glow: OmniLight3D
var _wait := 0.

func _ready() -> void:
	add_to_group("interactable")
	add_to_group("sun_gate")
	var art := Art.new()
	var mid := Vector3(0,2.73,0)
	for i in 36:
		var a := TAU*i/36.0
		var axis := Vector3(cos(a),sin(a),0)
		art.box(mid+axis*2.55,Vector3(0.56,0.43,0.78),"985638" if i%2 else "b66d43",0,-a)
		art.box(mid+axis*2.53+Vector3.BACK*0.408,Vector3(0.36,0.382,0.09),"164651",0,-a)
		art.box(mid+axis*2.52+Vector3.BACK*0.469,Vector3(0.205,0.09,0.05),"ffd878",0,-a+0.6)
		for r: float in [2.28,2.81]:
			art.box(mid+axis*r+Vector3.BACK*0.436,Vector3(0.092,0.51,0.14),"e99e3b",0,-a)
		if i in [3,5,7,9,11,13,15]:
			art.rod(mid+axis*2.81,mid+axis*(3.6 if i==9 else 3.34),0.19,0.01,"ffc459",4)
	for side: float in [-1,1]:
		var base := Vector3(side*3.03,-0.65,0)
		art.taper(base,Vector2(1.12,1.19),Vector2(0.59,0.68),4.4,"d69055",4,PI/4)
		for j in 3:
			art.box(base+Vector3.UP*(0.7+0.22*j),Vector3.ONE*(1.83-j*0.12)*Vector3(1,0.14,1),"754132")
		art.box(base+Vector3(0,2.8,0.64),Vector3(0.38,2.0,0.15),"22545a")
		for i in 3:
			art.box(base+Vector3(0,2.1+i*0.51,0.735),Vector3(.19,.19,.08),"ffca5e",0,PI/4)
		art.box(base+Vector3.UP*4.41,Vector3(1.25,.28,1.25),"ffe090")
		art.taper(base+Vector3.UP*4.55,Vector2.ONE*.77,Vector2.ONE*.01,1.2,"ca742b",4,PI/4)
		Art.solid(self,base+Vector3.UP*2.2,Vector3(1.35,4.4,1.4))
		for j in 5:
			var start := mid+Vector3(side*(j*.44+.35),2.65-.1*j,0.6)
			art.box(start,Vector3(.38,.86-.1*j,.27),"147882" if j%2==0 else "26b4aa",0,-side*.41)
	art.gem(mid+Vector3(0,2.61,.72),Vector3(.55,.55,.21),"ffb544",12)
	art.gem(mid+Vector3(0,2.61,.91),Vector3(.32,.32,.08),"fff6ae")
	art.finish(self,"AroSolar")
	var veil := MeshInstance3D.new()
	var plane := QuadMesh.new()
	plane.size = Vector2.ONE*5.65
	veil.mesh = plane
	veil.position = mid
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/azhar_gate.gdshader")
	veil.material_override = mat
	_veil = mat
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(veil)
	var light := OmniLight3D.new()
	light.position = mid+Vector3.BACK
	light.light_color = Color("ffb451")
	light.light_energy = 2.7
	light.omni_range = 7
	light.distance_fade_enabled = true
	light.distance_fade_begin = 40
	add_child(light)
	var label := Label3D.new()
	label.position.y = 6.75
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 42
	label.outline_size = 10
	label.pixel_size = .008
	label.modulate = Color("ffdf90")
	label.visibility_range_end = 30
	label.text = "Ermo / Wilds" if returning else "Azhar · Nv. 15+ / Lv. 15+"
	add_child(label)
	_sign = label
	_glow = light

## Aberto para quem já fez a viagem de navio; mestre passa sempre. Voltar nunca trava.
func _open_for(director: Node,peer: int) -> bool:
	return returning or director!=null and (bool(director.get("campaign").call("has_flag","azhar_reached")) or bool(director.call("is_gm_account",peer)))

func _process(delta: float) -> void:
	_wait -= delta
	if returning or _wait>0.:
		return
	_wait = .5
	var open := _open_for(get_tree().get_first_node_in_group("director"),multiplayer.get_unique_id())
	_veil.set_shader_parameter("awake",1. if open else 0.)
	_glow.visible = open
	_sign.text = "Azhar · Nv. 20+ / Lv. 20+" if open else "Portão adormecido / Sleeping Gate"

func distance_to(at: Vector3) -> float:
	return at.distance_to(global_position)

func interaction_radius() -> float:
	return 5.0

func interaction_info(_player: Node) -> Dictionary:
	return {"kind":"sun_gate","priority":4,"hold":.45,"ok":true,"text":"Voltar ao Ermo / Return to the Wilds" if returning else "Deserto de Azhar / Azhar Desert"}

@rpc("any_peer","call_local","reliable")
func request_use() -> void:
	if not multiplayer.is_server():
		return
	var director := get_tree().get_first_node_in_group("director")
	var travel := get_tree().get_first_node_in_group("fast_travel")
	if director == null or travel == null or not director.call("is_running"):
		return
	var peer := maxi(1,multiplayer.get_remote_sender_id())
	var player: Node3D = director.call("player_for_peer",peer)
	if player == null or not player.call("is_alive") or distance_to(player.global_position)>6.0:
		return
	if not _open_for(director,peer):
		director.rpc_id(peer,"_rpc_event","warning","O portão só acorda para quem já pisou em Azhar. A primeira viagem é de navio, com Caio, no Porto da Foz. / The gate only wakes for those who have set foot in Azhar. The first trip is by ship, with Caio, at Rivermouth Harbor.")
		return
	var at := WorldTerrain.snap(Map.LAND_GATE+Vector3(2,0,5.35),.14) if returning else Map.ARRIVAL
	travel.call("carry",player,peer,at)
	director.rpc_id(peer,"_rpc_event","campaign","Ermo / Wilds" if returning else "Deserto de Azhar / Azhar Desert")


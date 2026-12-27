extends Node3D
## Embarque para Azhar: a primeira ida é no navio do Caio, depois do anel do Rei Baltar.
const Map = preload("res://scripts/world/desert_map.gd")
const Craft = preload("res://scripts/world/village_craft.gd")
var _sign: Label3D
var _wait := 0.

func _ready() -> void:
	name = "DesertShip"
	position = Vector3(16.7,.6,339.9)
	add_to_group("interactable")
	add_to_group("desert_ship")
	var wood := Craft.mat("wood","#8a6240")
	var from := Vector3(-.5,.06,0)
	var to := Vector3(-6.,1.02,0)
	var plank := Craft.node(self,(from+to)*.5)
	plank.rotation.z = -atan2(to.y-from.y,from.x-to.x)
	var long := from.distance_to(to)
	Craft.block(plank,wood,Vector3(long,.07,.95),Vector3.ZERO,Vector3.ZERO,.02)
	for i in 9:
		Craft.block(plank,Craft.mat("wood","#5a4131"),Vector3(.07,.05,.95),Vector3(-long*.5+.35+i*(long-.7)/8.,.055,0),Vector3.ZERO,.01)
	_sign = Label3D.new()
	_sign.position = Vector3(-1.,2.5,0)
	_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sign.font_size = 34
	_sign.outline_size = 9
	_sign.pixel_size = .008
	_sign.modulate = Color("ffdf90")
	_sign.visibility_range_end = 26
	_sign.text = "Navio para Azhar / Ship to Azhar"
	_sign.visible = false
	add_child(_sign)

func distance_to(at: Vector3) -> float:
	return at.distance_to(global_position)

func interaction_radius() -> float:
	return 2.6

func _sails(director: Node,peer: int) -> bool:
	if director==null:
		return false
	var campaign: Node = director.get("campaign")
	return bool(campaign.call("has_flag","desert_road_open")) or bool(campaign.call("has_flag","azhar_reached")) or int(director.get("quests").side_quest_stage.get("snow_boat",0))>=3 or bool(director.call("is_gm_account",peer))

func _process(delta: float) -> void:
	_wait -= delta
	if _wait<=0.:
		_wait = .7
		_sign.visible = _sails(get_tree().get_first_node_in_group("director"),multiplayer.get_unique_id())

func interaction_info(_player: Node) -> Dictionary:
	if not _sails(get_tree().get_first_node_in_group("director"),multiplayer.get_unique_id()):
		return {}
	return {"kind":"sun_gate","priority":4,"hold":.8,"ok":true,"text":"Zarpar para Azhar / Set sail for Azhar"}

@rpc("any_peer","call_local","reliable")
func request_use() -> void:
	if not multiplayer.is_server():
		return
	var director := get_tree().get_first_node_in_group("director")
	var travel := get_tree().get_first_node_in_group("fast_travel")
	if director==null or travel==null or not director.call("is_running"):
		return
	var peer := maxi(1,multiplayer.get_remote_sender_id())
	var player: Node3D = director.call("player_for_peer",peer)
	if player==null or not player.call("is_alive") or distance_to(player.global_position)>4.2 or not _sails(director,peer):
		return
	var campaign: Node = director.get("campaign")
	var first := not bool(campaign.call("has_flag","azhar_reached"))
	campaign.call("set_flag","azhar_reached")
	director.set("_dirty",true)
	_voyage.rpc_id(peer,first)
	await get_tree().create_timer(1.1).timeout
	if is_instance_valid(player) and player.call("is_alive"):
		travel.call("carry",player,peer,Map.ARRIVAL)

## Tela escura com a travessia contada; só quem embarcou vê.
@rpc("authority","call_local","reliable")
func _voyage(first: bool) -> void:
	if DisplayServer.get_name()=="headless":
		return
	var layer := CanvasLayer.new()
	layer.layer = 90
	var dark := ColorRect.new()
	dark.color = Color("0b1016")
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	dark.modulate.a = 0.
	layer.add_child(dark)
	var text := Label.new()
	text.set_anchors_preset(Control.PRESET_FULL_RECT)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.add_theme_font_size_override("font_size",26)
	text.add_theme_color_override("font_color",Color("ffe2a6"))
	text.text = "Três dias de mar. Caio só errou o rumo uma vez.\n\nNa costa, Layla e os camelos esperavam. O portão de Azhar acordou com a sua chegada." if first else "O navio do Caio conhece o caminho."
	dark.add_child(text)
	get_tree().root.add_child(layer)
	var t := layer.create_tween()
	t.tween_property(dark,"modulate:a",1.,.7)
	t.tween_interval(4.6 if first else 1.6)
	t.tween_property(dark,"modulate:a",0.,.9)
	t.tween_callback(layer.queue_free)

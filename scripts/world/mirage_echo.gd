extends "res://scripts/world/route_villager.gd"
## Morador de Zahra: vive o mesmo último dia, sem sombra. De tempos em tempos o dia recomeça.
const Map = preload("res://scripts/world/desert_map.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const DAY := 46.      # duração do dia que se repete
const GESTURES := [["gesture_happy_hand_gesture",2.8],["gesture_head_nod_yes",2.4],["gesture_acknowledging",1.6],["gesture_look_away_gesture",1.8]]
static var _veil: ShaderMaterial
var city: Node3D
var round_trip: Array = []
var looks := Vector2.ZERO
var murmurs: Array = []
var _at := 0
var _hold := 0.
var _beat := 1.
var _voice := 5.
var _day := -1

func _ready() -> void:
	stops = [Map.world(Map.ZAHRA+round_trip[0])]
	super()
	if _veil==null:
		_veil = ShaderMaterial.new()
		_veil.shader = preload("res://shaders/mirage_skin.gdshader")
	for mesh: Node in find_children("*","GeometryInstance3D",true,false):
		(mesh as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mesh is MeshInstance3D:
			mesh.material_overlay = _veil
	_voice = 3.+float(absi(name.hash())%11)
	process_mode = Node.PROCESS_MODE_DISABLED

func _physics_process(delta: float) -> void:
	if _director==null or not is_instance_valid(_director):
		_director = get_tree().get_first_node_in_group("director")
	if _director==null or not _director.call("is_running") or not visible:
		_visual.set("ground_speed",0.)
		return
	var today := int(Time.get_ticks_msec()/1000./DAY)
	if today!=_day:      # o dia recomeça: todo mundo volta ao lugar de onde saiu
		if _day>=0:
			Fx.burst(get_tree().current_scene,global_position+Vector3.UP*.9,Color("9fe4ff"),9,1.6)
		_day = today
		_at = 0
		_hold = 0.
		_motion.speed = 0.
		global_position = Map.world(Map.ZAHRA+round_trip[0])
		reset_physics_interpolation()
	if _motion.talking(self,delta):
		if not _was_talking:
			_visual.call("action","gesture_happy_hand_gesture",0,2.8)
			_visual.set("ground_speed",0.)
		_was_talking = true
		return
	_was_talking = false
	_murmur(delta)
	var goal := Map.world(Map.ZAHRA+round_trip[_at])
	if Vector2(goal.x-global_position.x,goal.z-global_position.z).length()>.4:
		_visual.set("ground_speed",_motion.advance(self,goal,2.7 if scale.x<.8 else 1.35,delta))
		return
	_visual.set("ground_speed",0.)
	_motion.speed = 0.
	var there := Map.world(Map.ZAHRA+looks)-global_position
	global_rotation.y = lerp_angle(global_rotation.y,atan2(-there.x,-there.z),1.-exp(-delta*5.))
	_hold += delta
	_beat -= delta
	if _beat<=0.:
		var pick: Array = GESTURES[(absi(name.hash())+int(_hold)+_at)%GESTURES.size()]
		_visual.call("action",pick[0],0,pick[1])
		_beat = float(pick[1])+2.2
	if round_trip.size()>1 and _hold>(.2 if scale.x<.8 else 5.):
		_hold = 0.
		_at = (_at+1)%round_trip.size()

func _murmur(delta: float) -> void:
	_voice -= delta
	if _voice>0. or murmurs.is_empty():
		return
	_voice = 14.+float(absi(name.hash())%9)
	for p: Node3D in get_tree().get_nodes_in_group("players"):
		if p.global_position.distance_to(global_position)<10.:
			Fx.floating_text(get_tree().current_scene,global_position+Vector3(0,2.55*scale.y,0),murmurs[randi()%murmurs.size()],Color("#cfeeff"),25)
			return

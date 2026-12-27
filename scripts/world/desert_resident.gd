extends "res://scripts/world/route_villager.gd"
## Morador de Azhar com rotina (desert_life.gd). Cada máquina calcula a sua pelo relógio do mundo.
const Map = preload("res://scripts/world/desert_map.gd")
const Life = preload("res://scripts/world/desert_life.gd")
const Storm = preload("res://scripts/world/desert_storm.gd")
const Art = preload("res://scripts/world/desert_mesh.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const GESTURES := [["gesture_happy_hand_gesture",2.8],["gesture_head_nod_yes",2.4],["gesture_acknowledging",1.6],["gesture_thoughtful_head_shake",3.1],["gesture_look_away_gesture",1.8]]

var who := ""
var nav: Node
var pace := 1.55
var _path := PackedVector2Array()
var _to := Vector2.INF
var _turn := 0
var _busy := 0.
var _beat := 0.
var _placed := false
var _inside := false
var _stuck := 0.
var _voice := 6.
var _far := 0.
var _away := false
var _doing := ""
var _props := {}
var _label: Label3D

func _ready() -> void:
	super()
	for node in get_children():
		if node is Label3D:
			_label = node
	_voice = 4.+float(absi(who.hash())%9)

func flat() -> Vector2:
	return Vector2(global_position.x,global_position.z)-Map.CENTER

func _physics_process(delta: float) -> void:
	if _director==null or not is_instance_valid(_director):
		_director = get_tree().get_first_node_in_group("director")
	if _director==null or not _director.call("is_running") or nav==null or not nav.ready_to_walk:
		_visual.set("ground_speed",0.)
		return
	_far -= delta
	if _far<=0.:
		_far = .6
		var cam := get_viewport().get_camera_3d()
		_away = cam==null or cam.global_position.distance_squared_to(global_position)>95.*95.
	var storm: bool = Storm.now(_director)>.12
	var slot := Life.slot(who,Life.hour(_director))
	var task := "storm" if storm else str(slot[1])
	var spots: Array = slot[2]
	var home: Vector2 = Life.DAYS[who].home
	var goal := home
	if task.begins_with("sit"):
		goal = Life.seat(int(task.right(1)))
	elif not task in ["storm","sleep"] and not spots.is_empty():
		goal = spots[_turn%spots.size()]
	if task!=_doing:
		_doing = task
		_busy = 0.
		_beat = 0.
		_visual.call("set_riding",false)
		_tools("")
	activity = task
	if not _placed or _away:
		# longe da câmera ninguém gasta passo: aparece já no lugar da hora
		if not _placed or flat().distance_to(goal)>1.:
			global_position = Map.world(goal)
			_path.clear()
			_to = goal
		_placed = true
	if _inside:
		if task in ["storm","sleep"]:
			return
		_door(false)
	if _motion.talking(self,delta):
		if not _was_talking:
			_visual.call("set_riding",false)
			_visual.call("action","gesture_happy_hand_gesture",0,2.8)
			_visual.set("ground_speed",0.)
		_was_talking = true
		return
	_was_talking = false
	_speak(delta,task)
	# a porta fica dentro da parede: encostar nela já é chegar em casa
	if flat().distance_to(goal)>(1.35 if task in ["storm","sleep"] else .55):
		_walk(goal,delta,storm,task)
		return
	_visual.set("ground_speed",0.)
	_motion.speed = 0.
	_stuck = 0.
	_act(task,slot[3],spots.size(),delta)

func _walk(goal: Vector2,delta: float,storm: bool,task: String) -> void:
	if _to!=goal or _path.is_empty():
		_to = goal
		_path = nav.route(flat(),goal)
		if _path.is_empty():
			_path = PackedVector2Array([goal])
	while _path.size()>1 and flat().distance_to(_path[0])<.6:
		_path.remove_at(0)
	_tools("jug" if task=="water" and _turn%2==1 or task=="carry" and _turn%2==0 else ("broom" if task=="sweep" else ""))
	var speed := pace*(2.1 if storm else (1.75 if task=="play" else 1.))
	var target := Map.world(_path[0])
	_visual.set("ground_speed",_motion.advance(self,target,speed,delta))
	if _path.size()==1 and flat().distance_to(_path[0])<.12:
		_path.clear()
	if _motion.speed<.2:
		_stuck += delta
	else:
		_stuck = maxf(0.,_stuck-delta)
	if _stuck>5.:      # alguém parado no meio do caminho: tenta outra volta e, em último caso, pula o ponto
		_stuck = 0.
		if _path.size()>1:
			_path.remove_at(0)
		elif not task in ["storm","sleep"]:
			_turn += 1
			_to = Vector2.INF

func _act(task: String,look: Vector2,count: int,delta: float) -> void:
	var dir := look-flat()
	if dir.length()>.1:
		var yaw := atan2(-dir.x,-dir.y)
		if task=="sweep":
			yaw += .5*sin(Time.get_ticks_msec()*.0031)
		global_rotation.y = lerp_angle(global_rotation.y,yaw,1.-exp(-delta*6.))
	_busy += delta
	_beat -= delta
	if task in ["storm","sleep"]:
		if Life.DAYS[who].has("outside"):
			_crouch()
		elif _busy>.25:
			_door(true)
		return
	if task.begins_with("sit"):
		_visual.call("set_riding",true)
		return
	if _beat<=0.:
		match task:
			"mine":
				_visual.call("action","mine",0,.6)
				_beat = 1.5
			"work","kindle":
				_visual.call("action","build",0,.7)
				_beat = 1.3
			"track","brush","water","carry":
				if task=="water" and _turn%2==1:
					_beat = 9.
				else:
					_crouch()
			"sweep":
				_tools("broom")
				_beat = 9.
			_:
				var pick: Array = GESTURES[(absi(who.hash())+int(_busy*.7)+_turn)%GESTURES.size()]
				_visual.call("action",pick[0],0,pick[1])
				_beat = float(pick[1])+1.4+float(absi(who.hash())%3)
	var stay: float = {"mine":11.,"sweep":6.5,"water":4.5,"carry":7.,"play":.05,"track":7.,"brush":9.}.get(task,16.)
	if count>1 and _busy>stay:
		_busy = 0.
		_beat = 0.
		_turn += 1

func _crouch() -> void:
	if _beat<=0.:
		_visual.call("action","revive",0,1.9)
		_beat = 2.1

## Entrou em casa: some da rua e o corpo deixa de bloquear a porta.
func _door(shut: bool) -> void:
	_inside = shut
	visible = not shut
	var body := get_node_or_null("ResidentBody") as CollisionObject3D
	if body!=null:
		body.collision_layer = 0 if shut else 1

func _speak(delta: float,task: String) -> void:
	_voice -= delta
	if _voice>0. or _away:
		return
	_voice = 13.+float(absi(who.hash())%8)
	var lines: Array = Life.SAYS.get(task.left(3) if task.begins_with("sit") else task,[])
	if who!="Dalia" and task=="sell":
		lines = ["Chá quente! Sim, no deserto. Confia."]
	var hero := false
	for p: Node3D in get_tree().get_nodes_in_group("players"):
		hero = hero or p.global_position.distance_to(global_position)<11.
	if lines.is_empty() or not hero:
		return
	Fx.floating_text(get_tree().current_scene,global_position+Vector3(0,2.55*scale.y,0),lines[randi()%lines.size()],Color("#f7e8c4"),25)

## Jarro na cabeça e vassoura na mão. Só existem para quem usa.
func _tools(show: String) -> void:
	if not show.is_empty() and not _props.has(show):
		_props[show] = _make(show)
	for id: String in _props:
		if _props[id]!=null:
			_props[id].visible = id==show

func _make(id: String) -> Node3D:
	var found := _visual.find_children("*","Skeleton3D",true,false)
	if found.is_empty():
		return null
	var hold := BoneAttachment3D.new()
	hold.bone_name = "head" if id=="jug" else "hand.r"
	found[0].add_child(hold)
	var art := Art.new()
	if id=="jug":
		art.rod(Vector3(0,.40,0),Vector3(0,.44,0),.12,.13,"7f2237",10)
		art.gem(Vector3(0,.62,0),Vector3(.18,.2,.18),"b8613a",10)
		art.rod(Vector3(0,.76,0),Vector3(0,.90,0),.075,.105,"d98b52",10)
		art.rod(Vector3(0,.60,0),Vector3(0,.64,0),.187,.187,"1b7f84",10)
	var mesh := art.finish(hold,id) if id=="jug" else null
	if id=="broom":
		# a vassoura fica em pé no mundo, com a mão no cabo: não herda a torção do punho
		art.rod(Vector3(0,.10,0),Vector3(0,1.62,0),.022,.02,"713826",6)
		art.taper(Vector3(0,-.02,0),Vector2(.17,.07),Vector2(.05,.04),.32,"d9a441",8)
		art.rod(Vector3(0,.27,0),Vector3(0,.31,0),.055,.055,"a32940",8)
		hold.queue_free()
		mesh = art.finish(self,id)
		mesh.position = Vector3(.30,.0,-.42)
		mesh.rotation = Vector3(-.28,0,.1)
	return mesh

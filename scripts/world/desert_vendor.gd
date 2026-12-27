extends "res://scripts/world/village_npc.gd"
## Nadir cuida da barraca de dia, senta na fogueira à noite e se abaixa atrás do balcão na tempestade.
## Vende em qualquer hora e lugar.
const Map = preload("res://scripts/world/desert_map.gd")
const Life = preload("res://scripts/world/desert_life.gd")
const Storm = preload("res://scripts/world/desert_storm.gd")
const STALL := Vector2(-55,9.32)
const SHELF := Vector2(-53.7,9.32)
var nav: Node
var _path := PackedVector2Array()
var _to := Vector2.INF
var _beat := 0.
var _tour := 0.
var _placed := false

func _process(delta: float) -> void:
	var director := _get_director()
	if director==null or nav==null or not nav.ready_to_walk or not director.call("is_running"):
		super(delta)
		return
	var body := get_node("Model")
	var h := Life.hour(director)
	var storm: bool = Storm.now(director)>.12
	var night := (h>=18.4 or h<5.4) and not storm
	_tour += delta
	var goal := Life.seat(6) if night else (SHELF if fmod(_tour,34.)>24. and not storm else STALL)
	var at := Vector2(global_position.x,global_position.z)-Map.CENTER
	var cam := get_viewport().get_camera_3d()
	if not _placed or (cam==null or cam.global_position.distance_squared_to(global_position)>95.*95.) and at.distance_to(goal)>1.:
		_placed = true
		global_position = Map.world(goal)
		at = goal
	if at.distance_to(goal)>.4 and not _motion.talking(self,delta):
		body.call("set_riding",false)
		if _to!=goal or _path.is_empty():
			_to = goal
			_path = nav.route(at,goal)
			if _path.is_empty():
				_path = PackedVector2Array([goal])
		while _path.size()>1 and at.distance_to(_path[0])<.55:
			_path.remove_at(0)
		body.set("ground_speed",_motion.advance(self,Map.world(_path[0]),1.5,delta))
		activity = "walk"
		return
	body.set("ground_speed",0.)
	_path.clear()
	rest_yaw = atan2(-(Life.FIRE-at).x,-(Life.FIRE-at).y) if night else (0. if goal==SHELF else PI)
	body.call("set_riding",night)
	_beat -= delta
	_work_left = 9.
	if _beat<=0. and not night:
		_beat = 2.1 if storm else 5.5
		if storm:
			body.call("action","revive",0,1.9)
		elif goal==SHELF:
			body.call("action","build",0,.9)
		else:
			body.call("action","gesture_happy_hand_gesture",0,2.8)
	super(delta)
	activity = "storm" if storm else ("rest" if night else "work")

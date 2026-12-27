extends Node3D
## Dromedário de carga. A rota usa a hora da fase, sem trafegar posições dos animais decorativos.
const Art = preload("res://scripts/world/desert_mesh.gd")
const Map = preload("res://scripts/world/desert_map.gd")
const Low = preload("res://scripts/core/low_poly.gd")
const Storm = preload("res://scripts/world/desert_storm.gd")
const FUR := "c78139"
const TAN := "e9ae62"
const MANE := "784025"
const HIDE := "693027"
const GOLD := "ffb535"
const INK := "2a1822"
const CREAM := "ffdd9a"
var cloth := "a12432"
var border := "21546b"
var center := Vector2(19,53)
var circuit := Vector2(2.5,5.)
var offset := 0.
var pace := .24
var saddle := true
var _skin := Art.paint()
var _chest: Node3D
var _neck: Node3D
var _head: Node3D
var _tail: Node3D
var _bags := []
var _legs := []
var _clock := 0.
var _director: Node
var _prints: Node
var _check := 0.
var _walking := 0.
var _last := Vector3.INF
var _sync := ""
var _lag := 0.0      # tempo que a tempestade segurou o passeio
var _kneel := 0.0

func _ready() -> void:
	_director = get_tree().get_first_node_in_group("director")
	_chest = Low.group("Sela",self,Vector3.UP*1.52)
	_neck = Low.group("Pescoco",_chest,Vector3(0,.01,-.76))
	_head = Low.group("Cabeca",_neck,Vector3(0,1.14,-.737))
	_tail = Low.group("Cauda",_chest,Vector3(0,.065,1.06))
	_body()
	_face()
	_saddle()
	for side: float in [-1,1]:
		for hind: float in [-1,1]:
			_leg(side,hind)
	pose(0.,.017)

func _body() -> void:
	var a := Art.new()
	a.gem(Vector3.ZERO,Vector3(.535,.62,1.23),FUR,12)
	a.gem(Vector3(0,.23,.08),Vector3(.485,.681,.84),FUR,12)
	a.gem(Vector3(0,.71,.1),Vector3(.351,.47,.49),TAN,9)
	for j in 7:
		a.gem(Vector3(0,1.089-.033*absf(j-3),-.129+j*.08),Vector3(.131,.163,.114),MANE,6)
	for i: float in [-1,1]:
		a.gem(Vector3(0,-.04,i*.697),Vector3(.49,.5,.55),FUR,10)
	a.finish(_chest,"Corpo",_skin)
	a = Art.new()
	a.rod(Vector3.ZERO,Vector3(0,.245,-.41),.39,.266,FUR,10)
	a.rod(Vector3(0,.234,-.39),Vector3(0,.74,-.628),.277,.197,FUR,10)
	a.rod(Vector3(0,.69,-.612),Vector3(0,1.179,-.73),.212,.178,TAN,9)
	for j in 8:
		var p := Vector3(0,.4+.098*j,-.251-.042*j)
		a.gem(p,Vector3(.07,.163,.096),MANE,6)
	a.rod(Vector3(0,.52,-.52),Vector3(0,.64,-.57),.275,.25,cloth,10)
	a.rod(Vector3(0,.61,-.55),Vector3(0,.645,-.57),.261,.251,GOLD,10)
	a.rod(Vector3(0,.44,-.829),Vector3(0,.31,-.829),.061,.133,GOLD)
	a.gem(Vector3(0,.29,-.83),Vector3.ONE*.055,INK)
	a.finish(_neck,"Crina",_skin)
	a = Art.new()
	a.rod(Vector3.ZERO,Vector3(0,-.69,.252),.082,.051,MANE)
	a.gem(Vector3(0,-.765,.291),Vector3(.11,.24,.1),INK,6)
	a.finish(_tail,"Ponta",_skin)

func _face() -> void:
	var a := Art.new()
	a.gem(Vector3.ZERO,Vector3(.259,.297,.347),TAN,10)
	a.gem(Vector3(0,-.073,-.285),Vector3(.224,.206,.352),TAN)
	a.gem(Vector3(0,-.1,-.536),Vector3(.224,.171,.172),CREAM)
	a.gem(Vector3(0,-.183,-.539),Vector3(.179,.05,.185),HIDE)
	a.gem(Vector3(0,-.215,-.513),Vector3(.173,.066,.18),TAN)
	a.rod(Vector3(0,-.078,-.413),Vector3(0,-.08,-.346),.245,.249,cloth,10)
	for s: float in [-1,1]:
		var ear := Vector3(s*.258,.39,.138)
		a.rod(Vector3(s*.12,.14,.089),ear,.107,.036,FUR)
		a.rod(Vector3(s*.146,.21,.024),ear+Vector3.FORWARD*.032,.057,.014,"af5945")
		a.gem(Vector3(s*.096,-.074,-.681),Vector3(.046,.032,.025),MANE,6)
		a.gem(Vector3(.218*s,.063,-.148),Vector3(.05,.072,.077),INK,8)
		a.gem(Vector3(.253*s,.088,-.162),Vector3.ONE*.019,"fff5dc")
		a.rod(Vector3(.224*s,.114,-.177),Vector3(.283*s,.154,-.047),.025,.009,INK)
		a.rod(Vector3(.22*s,-.053,-.37),Vector3(.26*s,-.019,.05),.028,.026,HIDE)
		a.rod(Vector3(.26*s,-.019,.05),Vector3(.117*s,.218,.118),.029,.026,HIDE)
		a.gem(Vector3(.263*s,-.019,.05),Vector3.ONE*.054,GOLD)
	a.finish(_head,"Cabresto",_skin)

func _saddle() -> void:
	var a := Art.new()
	for s: float in [-1,1]:
		for j in 15:
			var z := -.723+j*.103
			var edge := Vector3(s*.536,.051,z)
			var rise := .82-.43*absf(z)
			a.rod(Vector3(0,rise,z),edge,.099,.086,cloth,5)
			a.box(edge+Vector3.DOWN*.22,Vector3(.071,.578,.11),cloth)
			a.box(edge+Vector3.DOWN*.435,Vector3(.088,.095,.108),border)
			a.box(edge+Vector3.DOWN*.323,Vector3(.092,.041,.111),CREAM)
			if j%2==0:
				a.rod(edge+Vector3.DOWN*.49,edge+Vector3.DOWN*.64,.025,.052,GOLD if j%4 else border,5)
		for d: float in [-1,1]:
			a.rod(Vector3(0,.66,d*.563),Vector3(s*.569,.06,d*.563),.054,.055,HIDE)
			a.box(Vector3(s*.568,-.142,d*.563),Vector3(.068,.479,.084),HIDE)
			a.gem(Vector3(s*.611,-.16,d*.563),Vector3(.067,.081,.081),GOLD,6)
		if saddle:
			var bag := Low.group("Bolsa",_chest,Vector3(s*.549,.476,.024))
			var b := Art.new()
			b.box(Vector3(0,-.192,0),Vector3(.405,.539,.835),"a6522a")
			b.box(Vector3(0,.012,0),Vector3(.446,.172,.884),"e89a4a")
			for d: float in [-1,1]:
				b.box(Vector3(0,-.178,.262*d),Vector3(.472,.601,.075),HIDE)
				b.box(Vector3(s*.244,-.094,.262*d),Vector3(.04,.113,.12),GOLD)
			b.rod(Vector3(0,.237,-.445),Vector3(0,.237,.445),.169,.17,border,10)
			b.finish(bag,"Fardo",_skin)
			_bags.append(bag)
	a.finish(_chest,"Manta",_skin)

func _leg(side: float,hind: float) -> void:
	var hip := Vector3(.281*side,0,hind*.714)
	var a := Art.new()
	a.rod(Vector3.ZERO,Vector3.DOWN*.38,.22,.128,FUR)
	a.rod(Vector3.DOWN*.36,Vector3.DOWN*.739,.132,.09,TAN)
	a.gem(Vector3.DOWN*.73,Vector3.ONE*.123,FUR)
	var upper := a.finish(self,"Coxa",_skin)
	a = Art.new()
	a.rod(Vector3.ZERO,Vector3.DOWN*.67,.09,.071,TAN)
	a.rod(Vector3.DOWN*.52,Vector3.DOWN*.59,.086,.084,MANE)
	var shin := a.finish(self,"Canela",_skin)
	a = Art.new()
	a.gem(Vector3(0,0,-.056),Vector3(.133,.111,.194),MANE)
	for d: float in [-1,1]:
		a.gem(Vector3(.064*d,-.037,-.147),Vector3(.068,.068,.088),INK)
	var foot := a.finish(self,"Pe",_skin)
	_legs.append({"hip":hip,"upper":upper,"shin":shin,"foot":foot,"hind":hind,"side":side,"lift":false})

func _process(delta: float) -> void:
	_check -= delta
	if _check<=0:
		_check = .43
		var cam := get_viewport().get_camera_3d()
		visible = cam!=null and cam.global_position.distance_squared_to(global_position)<150.*150.
		if not is_instance_valid(_prints):
			_prints = get_tree().get_first_node_in_group("track_layer")
	if not visible:
		return
	_clock += delta
	if _director!=null:
		var phase: String = _director.get("phase")
		var sec: float = _director.get("phase_time")
		if _sync=="":
			_clock = sec
		if phase==_sync and absf(_clock-sec)<2.:
			_clock = move_toward(_clock,sec,delta*.16)
		_sync = phase
	var blow: float = Storm.now(_director)
	_kneel = move_toward(_kneel,1. if blow>.2 else 0.,delta*.45)
	_lag += delta*_kneel
	pose(_clock-_lag,delta)

func pose(t: float,delta: float) -> void:
	var step := offset+t*pace
	var theta := step-.97*sin(step)
	var p := center+circuit*Vector2(sin(theta),cos(theta))
	var dir := circuit*Vector2(cos(theta),-sin(theta))
	position = Map.world(p)
	rotation.y = atan2(-dir.x,-dir.y)
	var travel := 0. if not _last.is_finite() else position.distance_to(_last)
	_last = position
	if travel<.6:
		_walking += travel*TAU/1.66
	var stride := clampf(dir.length()*pace*(1.-.97*cos(step)),0.,1.)
	stride *= 1.-_kneel
	var graze := smoothstep(.68,.979,cos(step))*(1.-_kneel)
	_neck.rotation.x = -1.819*graze+.062*sin(t*1.9)+.047*stride*cos(_walking)-.55*_kneel
	_neck.rotation.y = .118*sin(t*1.47+offset)
	_head.rotation.x = .96*graze+.106*sin(t*2.7)
	_head.rotation.y = .29*sin(t*.98+offset)
	_tail.rotation.z = (.22+.33*pow(maxf(0.,sin(t*1.73)),6.))*sin(t*4.)
	_chest.position.y = 1.499+.029*cos(t*2.08)+.053*stride*sin(_walking*2)-.127*graze-.74*smoothstep(0.,1.,_kneel)
	_chest.rotation.z = .081*stride*cos(_walking)
	_chest.rotation.x = -.122*graze+.052*sin(_walking)*stride
	for bag: Node3D in _bags:
		bag.rotation.z = -.135*sin(_walking-.34)*stride
	for leg: Dictionary in _legs:
		var cycle := fposmod((_walking+(.24 if leg.hind<0. else 0.0)+(PI if leg.side<0. else 0.0))/TAU,1.)
		var lift := maxf(0.,sin((cycle-.61)*PI/.39)) if cycle>.61 else 0.
		var hip: Vector3 = _chest.transform*leg.hip
		var foot: Vector3 = leg.hip
		foot.z += (.14 if leg.hind>0 else -.02)+stride*(lerpf(-.481,.481,cycle/.61) if cycle<.61 else lerpf(.481,-.481,smoothstep(.61,1.,cycle)))
		var at := to_global(foot)
		foot.y = Map.height_at(at.x,at.z)-position.y+.091+.262*lift*stride
		var span := foot-hip
		var bend := sqrt(maxf(.014,.727*.727-span.length_squared()*.25))
		var knee := hip+span*.525+Vector3(0,span.z,-span.y).normalized()*bend*float(leg.hind)
		leg.upper.position = hip
		leg.upper.basis = Basis(Quaternion(Vector3.DOWN,(knee-hip).normalized())).scaled_local(Vector3(1,hip.distance_to(knee)/.739,1))
		leg.shin.position = knee
		leg.shin.basis = Basis(Quaternion(Vector3.DOWN,(foot-knee).normalized())).scaled_local(Vector3(1,foot.distance_to(knee)/.67,1))
		leg.foot.position = foot
		if leg.lift and lift<=0 and is_instance_valid(_prints):
			_prints.call("hoof",to_global(foot),-global_basis.z,leg.side<0)
		leg.lift = lift>.0


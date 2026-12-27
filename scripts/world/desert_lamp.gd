extends Node3D
## O segredo de Zahra: na banca de Qadir, só uma lâmpada não treme. Quem a leva para fora da miragem
## e a esfrega três vezes acorda Zuhr. Fica guardado em progress[peer]["zuhr"], por personagem.
const Map = preload("res://scripts/world/desert_map.gd")
const Art = preload("res://scripts/world/desert_mesh.gd")
const Goods = preload("res://scripts/world/desert_goods.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const Genie = preload("res://scripts/world/genie.gd")
const COUNT := 7
const INNER := 41.      # fora daqui a cidade já sumiu
const OUTER := 80.
const STAY := 150.      # segundos que ele espera por um pedido
const WISHES := ["ouro","saber","vida","livre"]
const MAX_WISHES := 3

var lamps: Array[Node3D] = []
var wishes: Array[Node3D] = []
var rub: Node3D
var _open := {}          # só no servidor: peer -> {"at": Vector3, "until": ms}
var _genies := {}        # peer -> Genie (visual, em toda máquina)

static func clean(raw: Variant) -> Dictionary:
	var out := {"lamp":false,"tries":0,"rub":0,"wishes":[],"done":false}
	if raw is Dictionary:
		out.lamp = bool(raw.get("lamp",false))
		out.done = bool(raw.get("done",false))
		out.tries = clampi(int(raw.get("tries",0)),0,999)
		if raw.get("wishes") is Array:
			for id: Variant in raw.wishes:
				if id is String and id in WISHES and not id in out.wishes:
					out.wishes.append(id)
	return out

static func state(director: Node,peer: int) -> Dictionary:
	if director==null:
		return {}
	var all: Dictionary = director.get("progress")
	return all.get(peer,{}).get("zuhr",{})

## Qual lâmpada não treme para esta pessoa. Errou, muda de lugar.
static func still(peer_state: Dictionary,peer: int) -> int:
	return absi(hash([peer%9973,int(peer_state.get("tries",0)),"zuhr"]))%COUNT

func _ready() -> void:
	name = "Lamp"
	add_to_group("mirage_lamp")
	for i in COUNT:
		var one := Spot.new()
		one.name = "Lamp%d"%i
		one.keeper = self
		one.what = "lamp"
		one.index = i
		one.position = Vector3(10.-1.62+.54*i,1.03,-4.90+.10*float(i%2))
		add_child(one)
		var art := Art.new()
		Goods.lamp(art,Vector3.ZERO,.40+.05*float((i*3)%4),.5-.17*i)
		one.body = Node3D.new()
		one.add_child(one.body)
		art.finish(one.body,"Lampada")
		one.body.visible = false
		lamps.append(one)
	rub = Spot.new()
	rub.name = "Rub"
	rub.keeper = self
	rub.what = "rub"
	add_child(rub)
	for i in WISHES.size():
		var one := Spot.new()
		one.name = "Wish%d"%i
		one.keeper = self
		one.what = "wish"
		one.index = i
		add_child(one)
		wishes.append(one)

func director() -> Node:
	return get_tree().get_first_node_in_group("director")

func city() -> Node:
	return get_parent()

func _physics_process(_delta: float) -> void:
	var formed: float = city().get("form")
	var show: bool = formed>.7
	var boss := director()
	var me := multiplayer.get_unique_id()
	var mine := state(boss,me)
	var calm := still(mine,me) if not mine.get("lamp",false) and not mine.get("done",false) else -1
	var t := Time.get_ticks_msec()/1000.
	for i in COUNT:
		var one: Variant = lamps[i]
		one.body.visible = show and t>one.gone
		if one.body.visible:
			if i==calm:
				one.body.rotation = Vector3.ZERO
				one.body.position = Vector3.ZERO
			else:
				var k := i*1.7
				one.body.rotation = Vector3(sin(t*31.+k)*.045,sin(t*23.+k)*.05,sin(t*37.+k*2.)*.055)
				one.body.position = Vector3(sin(t*41.+k)*.008,absf(sin(t*29.+k))*.012,0)
	if multiplayer.is_server():
		for peer: int in _open.keys():
			var one: Dictionary = _open[peer]
			var player: Node3D = boss.call("player_for_peer",peer) if boss!=null else null
			if player==null or Time.get_ticks_msec()>int(one.until) or player.global_position.distance_to(one.at)>26.:
				_open.erase(peer)
				_leave.rpc(peer,"cansei")

# --- Servidor ------------------------------------------------------------------------

## Pedido vindo de uma lâmpada, do próprio corpo ou de um dos desejos.
func use(what: String,index: int,sender: int) -> void:
	if not multiplayer.is_server():
		return
	var boss := director()
	var peer := maxi(1,sender)
	if boss==null or not boss.call("is_running"):
		return
	var player: Node3D = boss.call("player_for_peer",peer)
	var all: Dictionary = boss.get("progress")
	if player==null or not player.call("is_alive") or not all.has(peer):
		return
	var mine := clean(all[peer].get("zuhr"))
	mine.rub = int((all[peer].get("zuhr",{}) as Dictionary).get("rub",0))
	if mine.done:
		return
	match what:
		"lamp":
			if mine.lamp or index<0 or index>=COUNT or player.global_position.distance_to(lamps[index].global_position)>4.:
				return
			if index==still(mine,peer):
				mine.lamp = true
				boss.rpc_id(peer,"_rpc_event","campaign","A lâmpada quieta é sua. Saia da miragem e esfregue três vezes. / The quiet lamp is yours. Leave the mirage and rub it three times.")
				_puff.rpc(index,true)
			else:
				mine.tries += 1
				boss.rpc_id(peer,"_rpc_event","warning","Virou areia na sua mão. Procure a que não treme. / It turned to sand in your hand. Look for the one that does not tremble.")
				_puff.rpc(index,false)
		"rub":
			if not mine.lamp or _open.has(peer) or not ready_to_rub(player.global_position):
				return
			mine.rub += 1
			_smoke.rpc(player.global_position,mine.rub)
			if mine.rub>=3:
				mine.rub = 0
				var at := _room(player)
				_open[peer] = {"at":at,"until":Time.get_ticks_msec()+int(STAY*1000.)}
				_appear.rpc(peer,at,player.global_position,mine.wishes.size())
		"wish":
			if not mine.lamp or not _open.has(peer) or index<0 or index>=WISHES.size() or WISHES[index] in mine.wishes:
				return
			if player.global_position.distance_to(_open[peer].at)>8.:
				return
			var id: String = WISHES[index]
			mine.wishes.append(id)
			_open[peer].until = Time.get_ticks_msec()+int(STAY*1000.)
			var last: bool = id=="livre" or mine.wishes.size()>=MAX_WISHES
			if last:
				mine.done = true
				mine.lamp = false
				_open.erase(peer)
			_grant(boss,player,peer,id)
			_granted.rpc(peer,id,mine.wishes.size(),last)
	all[peer]["zuhr"] = mine
	boss.set("_dirty",true)
	if boss.get("autosave"):
		boss.call("save_character",peer)

func ready_to_rub(at: Vector3) -> bool:
	if not Map.holds(at.x):
		return false
	var far := Vector2(at.x-Map.CENTER.x,at.z).distance_to(Map.ZAHRA)
	return far>INNER and far<OUTER

## Um lugar livre e plano em volta de quem chamou.
func _room(player: Node3D) -> Vector3:
	var shape := SphereShape3D.new()
	shape.radius = 1.7
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1
	var ahead := -player.global_basis.z
	for far: float in [4.2,5.4]:
		for turn: float in [0.,.6,-.6,1.3,-1.3,2.1,-2.1,PI]:
			var at := WorldTerrain.snap(player.global_position+ahead.rotated(Vector3.UP,turn)*far)
			query.transform = Transform3D(Basis(),at+Vector3.UP*2.4)
			if absf(at.y-player.global_position.y)<1.4 and get_viewport().world_3d.direct_space_state.intersect_shape(query,1).is_empty():
				return at
	return WorldTerrain.snap(player.global_position+ahead*4.2)

func _grant(boss: Node,player: Node3D,peer: int,id: String) -> void:
	var was: int = boss.get("_actor")
	boss.set("_actor",peer)
	var here: Vector3 = player.global_position
	match id:
		"ouro":
			boss.call("add_resource","gold",150,here+Vector3.UP*1.7)
			# o ouro dele não era de ninguém? Era dos escaravelhos.
			for i in 3:
				var spot := WorldTerrain.snap(here+Vector3(7.5,0,0).rotated(Vector3.UP,TAU*i/3.+.5))
				boss.call("queue_wild_spawn","sun_scarab",spot,0,[],false,func() -> void: pass)
		"saber":
			var xp := int(boss.call("xp_of",peer))
			boss.call("grant_xp",roundi(.35*preload("res://scripts/game/talents.gd").xp_to_next(int(boss.call("level_of",peer)))) if xp>=0 else 0)
			boss.call("queue_wild_spawn","mirage_djinn",WorldTerrain.snap(here+(here-(_open.get(peer,{"at":here+Vector3.FORWARD}).at as Vector3)).normalized()*7.),0,[],false,func() -> void: pass)
		"vida":
			player.call("heal_from_server",99999.)
			boss.call("give_item",peer,"health_potion",5)
		"livre":
			boss.call("add_resource","ancient_core",1,here+Vector3.UP*1.7)
			boss.call("add_resource","crystal",6,here+Vector3.UP*2.1)
	boss.set("_actor",was)

# --- Toda máquina --------------------------------------------------------------------

@rpc("authority","call_local","reliable")
func _puff(index: int,right: bool) -> void:
	var one: Variant = lamps[index]
	Fx.burst(get_tree().current_scene,one.global_position+Vector3.UP*.2,Color("ffd45a") if right else Color("e6b27a"),22 if right else 14,2.4)
	one.gone = Time.get_ticks_msec()/1000.+3.5
	_noise("cast_spirit" if right else "slam_small",one.global_position)

@rpc("authority","call_local","reliable")
func _smoke(at: Vector3,times: int) -> void:
	for i in times:
		Fx.burst(get_tree().current_scene,at+Vector3.UP*(1.+.35*i),Color("8f7bff").lerp(Color("ffd45a"),i/3.),12,2.2+.7*i)
	_noise("cast_spirit",at)

@rpc("authority","call_local","reliable")
func _appear(peer: int,at: Vector3,face: Vector3,used: int) -> void:
	if _genies.has(peer) and is_instance_valid(_genies[peer]):
		_genies[peer].queue_free()
	var genie := Genie.new()
	genie.used = used
	add_child(genie)
	genie.global_position = at
	genie.rotation.y = atan2(at.x-face.x,at.z-face.z)
	_genies[peer] = genie
	_noise("slam_big",at)
	if peer==multiplayer.get_unique_id():
		for i in wishes.size():
			var turn := (i-1.5)*.62
			var spot := at+(face-at).normalized().rotated(Vector3.UP,turn)*2.75
			wishes[i].call("offer",WorldTerrain.snap(spot),2.6+.18*i)

@rpc("authority","call_local","reliable")
func _granted(peer: int,id: String,count: int,last: bool) -> void:
	var genie: Variant = _genies.get(peer)
	if is_instance_valid(genie):
		genie.grant(id,count,last)
	var boss := director()
	var player: Node3D = boss.call("player_for_peer",peer) if boss!=null else null
	if player!=null and DisplayServer.get_name()!="headless":
		Genie.wonder(id,player)
	if peer==multiplayer.get_unique_id():
		for i in wishes.size():
			if last or WISHES[i]==id:
				wishes[i].call("close")

@rpc("authority","call_local","reliable")
func _leave(peer: int,why: String) -> void:
	var genie: Variant = _genies.get(peer)
	if is_instance_valid(genie):
		genie.leave(why)
	if peer==multiplayer.get_unique_id():
		for one in wishes:
			one.call("close")

func _noise(id: String,at: Vector3) -> void:
	var sound := get_node_or_null("/root/SoundManager")
	if sound!=null and DisplayServer.get_name()!="headless":
		sound.call("play_3d",id,at)

## Ponto em que se segura E: uma lâmpada, a lâmpada no bolso ou um desejo no ar.
class Spot extends Node3D:
	var keeper: Node3D
	var what := ""
	var index := 0
	var body: Node3D
	var gone := -1.
	var open := false
	var _tag: Label3D
	var _clock := 0.

	func _ready() -> void:
		add_to_group("interactable")
		set_process(false)

	func distance_to(at: Vector3) -> float:
		match what:
			"lamp": return Vector2(at.x-global_position.x,at.z-global_position.z).length() if float(keeper.city().get("form"))>.9 else 999.
			"rub": return 0. if keeper.ready_to_rub(at) else 999.
		return Vector2(at.x-global_position.x,at.z-global_position.z).length() if open else 999.

	func interaction_radius() -> float:
		return 1.75 if what=="lamp" else 1.35

	func interaction_info(player: Node) -> Dictionary:
		var mine: Dictionary = _mine(player)
		if mine.get("done",false):
			return {}
		if what=="lamp":
			if mine.get("lamp",false) or not body.visible:
				return {}
			return {"kind":"sun_gate","priority":5,"hold":.7,"ok":true,"text":"Pegar a %dª lâmpada / Take lamp %d"%[index+1,index+1]}
		if what=="rub":
			if not mine.get("lamp",false) or keeper.wishes[0].open or keeper.wishes[1].open or keeper.wishes[2].open or keeper.wishes[3].open:
				return {}
			return {"kind":"sun_gate","priority":0,"hold":.8,"ok":true,"text":"Esfregar a lâmpada (%d/3) / Rub the lamp (%d/3)"%[int(mine.get("rub",0)),int(mine.get("rub",0))]}
		if not open:
			return {}
		return {"kind":"sun_gate","priority":6,"hold":1.1,"ok":true,"text":"Desejar: %s"%Genie.NAMES[WISHES[index]]}

	func _mine(player: Node) -> Dictionary:
		return keeper.state(keeper.director(),int(player.call("peer_id")))

	@rpc("any_peer","call_local","reliable")
	func request_use() -> void:
		keeper.use(what,index,multiplayer.get_remote_sender_id())

	func offer(at: Vector3,wait: float) -> void:
		var used: Array = keeper.state(keeper.director(),multiplayer.get_unique_id()).get("wishes",[])
		if WISHES[index] in used:
			return
		global_position = at
		if body!=null:
			body.queue_free()
		body = Genie.token(WISHES[index])
		add_child(body)
		body.scale = Vector3.ONE*.01
		_tag = Label3D.new()
		_tag.text = str(Genie.NAMES[WISHES[index]]).get_slice(" / ",0)
		_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_tag.font_size = 34
		_tag.outline_size = 9
		_tag.pixel_size = .0065
		_tag.position.y = 1.95
		_tag.modulate = Color("ffe9a8")
		body.add_child(_tag)
		_clock = -wait
		open = true
		set_process(true)

	func close() -> void:
		open = false
		set_process(false)
		if is_instance_valid(body):
			Fx.burst(get_tree().current_scene,global_position+Vector3.UP*1.2,Color("ffd45a"),12,2.4)
			body.queue_free()
		body = null

	func _process(delta: float) -> void:
		_clock += delta
		if body==null:
			return
		var grow := clampf(_clock*2.6,0.01,1.)
		body.scale = Vector3.ONE*grow
		body.position.y = .10*sin(_clock*2.+index)
		var gem := body.get_node_or_null("Token") as Node3D
		if gem!=null:
			gem.rotation.y = _clock*1.1

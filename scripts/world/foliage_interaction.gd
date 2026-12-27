extends Node
## O contato dos pés com o chão: deita o mato exatamente onde cada um pisa e deixa
## pegadas e o som do passo. Vale para heróis, moradores e monstros perto da câmera. Só visual:
## não toca em colheita, colisão nem no que é salvo.

const GameData = preload("res://scripts/game/game_data.gd")
const Footprints = preload("res://scripts/world/footprints.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const CELL := 0.125       # iguais a PRESS_CELL e PRESS_SIZE em foliage_interaction.gdshaderinc
const SIZE := 256
const REACH := 15.0       # além disso o mapa de 32 m se repetiria na tela
const RISE := 0.12        # tempo que o mato leva para deitar
const REFRESH := 0.45     # pé parado continua segurando o mato
const LIFT := 0.07        # quanto o pé sobe para contar como passo
const FLYING := ["zoifly", "frost_owl", "frost_elemental", "bone_vulture", "mirage_djinn"]
const NO_PRINTS := ["slime"]
const CLAWED := ["red_dragon", "marsh_toad", "glass_basilisk"]
const BOOTED := ["goblin", "hood_raider", "skeleton_mage", "troll", "crystal_golem","sun_mummy","azhar_warden"]

var prints: MultiMeshInstance3D
var _image: Image
var _texture: ImageTexture
var _dirty := false
var _clock := 1.0
var _walkers := {}        # id do nó -> estado do andar
var _search := 0.0
var _center := Vector3.ZERO
var _has_target := false


func _ready() -> void:
	_image = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBAF)
	_image.fill(Color(0, 0, 0, -100))
	_texture = ImageTexture.create_from_image(_image)
	RenderingServer.global_shader_parameter_set(&"foliage_press", _texture)
	prints = Footprints.new()
	add_child(prints)


func _process(delta: float) -> void:
	_clock += delta
	RenderingServer.global_shader_parameter_set(&"foliage_clock", _clock)
	var target: Variant = get_parent().get("_target")
	if not is_instance_valid(target) or not (target as Node3D).is_inside_tree():   # saiu da sessão
		if _has_target:
			reset()
		return
	_has_target = true
	_center = (target as Node3D).global_position
	_search -= delta
	if _search <= 0.0:
		_search = 0.4
		_find_walkers(target)
	for id: int in _walkers.keys():
		var walker: Dictionary = _walkers[id]
		if not is_instance_valid(walker["node"]) or not (walker["node"] as Node3D).is_inside_tree():
			_walkers.erase(id)
		else:
			_follow(walker, delta)
	if _dirty:
		_dirty = false
		_texture.update(_image)


func reset() -> void:
	_image.fill(Color(0, 0, 0, -100))
	_texture.update(_image)
	_walkers.clear()
	prints.clear()
	_search = 0.0
	_has_target = false


## Força com que o mato está deitado num ponto agora (0 a 1).
func pressure_at(at: Vector3) -> float:
	var stamp := _image.get_pixel(posmod(floori(at.x / CELL), SIZE), posmod(floori(at.z / CELL), SIZE))
	var age := _clock - stamp.a
	return stamp.b * smoothstep(0.0, 0.11, age) * (1.0 - smoothstep(0.7, 3.6, age))


# --- Quem anda ------------------------------------------------------------------------

func _find_walkers(target: Node3D) -> void:
	var near: Array[Node] = [target]
	near.append_array(get_tree().get_nodes_in_group("players"))
	near.append_array(get_tree().get_nodes_in_group("npc_bodies"))
	near.append_array(get_tree().get_nodes_in_group("enemies"))
	var seen := {}
	for node in near:
		var body := node as Node3D
		if body == null or not body.is_visible_in_tree() or body.global_position.distance_to(_center) > REACH:
			continue
		var id := body.get_instance_id()
		seen[id] = true
		if not _walkers.has(id):
			_walkers[id] = _new_walker(body)
	for id: int in _walkers.keys():
		if not seen.has(id):
			_walkers.erase(id)


func _new_walker(body: Node3D) -> Dictionary:
	var walker := {"node": body, "last": body.global_position, "gone": 0.0, "left": false, "feet": [],
			"kind": Footprints.BOOT, "size": Vector2(0.21, 0.42), "stride": 0.8, "gait": 0.13, "prints": true, "speed": 0.0, "tall": 1.7, "swam": 0.0, "wet": false, "clip": "", "clip_at": 0.0}
	if body.is_in_group("enemies"):
		var base := GameData.base_kind(str(body.get("kind")))
		if base in FLYING:
			walker["prints"] = false
			walker["stride"] = INF
			return walker
		var tall := clampf(float(body.get("_bar_y")) - 0.3, 0.5, 5.0)
		walker["tall"] = tall
		walker["prints"] = not base in NO_PRINTS
		walker["kind"] = Footprints.CLAW if base in CLAWED else (Footprints.BOOT if base in BOOTED else Footprints.PAW)
		var length := clampf(tall * (0.21 if base in BOOTED else 0.20), 0.18, 0.8)
		walker["size"] = Vector2(length * (0.5 if base in BOOTED else 0.9), length)
		walker["stride"] = clampf(tall * 0.42, 0.35, 1.6)
		walker["gait"] = clampf(tall * 0.13, 0.10, 0.55)
		if base=="dune_devourer":
			walker.merge({"kind":Footprints.BURROW,"size":Vector2(3.42,1.68),"stride":.57,"gait":0.},true)
		elif base in ["sun_scarab","dune_scorpion"]:
			walker.merge({"kind":Footprints.PIN,"size":Vector2(.59,.86),"stride":.39,"gait":.78},true)
		return walker
	for found in body.find_children("*", "Skeleton3D", true, false):
		var skeleton := found as Skeleton3D
		if skeleton.find_bone("foot.l") < 0 or skeleton.find_bone("foot.r") < 0:
			continue
		for side: String in ["l", "r"]:
			walker["feet"].append({"skeleton": skeleton, "bone": skeleton.find_bone("foot." + side),
					"toes": skeleton.find_bone("toes." + side), "left": side == "l", "low": INF, "down": false,
					"at": Vector3.ZERO, "slow": INF, "ahead": Vector3.FORWARD, "last": Vector3.INF, "held": 0.0})
		break
	return walker


func _follow(walker: Dictionary, delta: float) -> void:
	var body: Node3D = walker["node"]
	var here := body.global_position
	var moved := here - (walker["last"] as Vector3)
	moved.y = 0.0
	walker["last"] = here
	walker["speed"] = lerpf(float(walker["speed"]), moved.length() / maxf(delta, 0.001), 0.3)
	if moved.length() > 2.5:      # teleporte: não risca o mapa
		walker["gone"] = 0.0
		for foot: Dictionary in walker["feet"]:
			foot["down"] = false
			foot["low"] = INF
			foot["last"] = Vector3.INF
		return
	if _carried(walker, body, moved.length()):
		return
	var feet: Array = walker["feet"]
	if feet.is_empty() or not is_instance_valid(feet[0]["skeleton"]):
		_stride(walker, here, moved)
		return
	for foot: Dictionary in feet:
		_foot(walker, foot, delta)
	var ring := body.get_node_or_null("GroundRing") as Node3D
	if ring != null:      # o anel do jogador deita na ladeira em vez de entrar nela
		var up := WorldTerrain.normal_at(here.x, here.z) if absf(here.y - WorldTerrain.height_at(here.x, here.z)) < 0.3 else Vector3.UP
		var tilt := Basis(Quaternion(Vector3.UP, up))
		ring.global_basis = ring.global_basis.orthonormalized().slerp(tilt, 1.0 - exp(-delta * 12.0))


## Instantes do clipe "Swim" (nado de peito, duas braçadas) em que as mãos puxam e em que deslizam.
const PULLS := [1.62, 6.12]
const GLIDES := [3.95, 8.45]
const TREAD_EVERY := 2.0      # clipe "TreadWater": um remar de mãos a cada tanto


func _passed(marks: Array, from: float, to: float) -> bool:
	for mark: float in marks:
		if (from < mark and to >= mark) if to >= from else (mark > from or mark <= to):
			return true
	return false


## Som da braçada na hora em que o braço puxa. Falso se quem nada é o bicho ou a montaria.
func _stroke(walker: Dictionary, body: Node3D) -> bool:
	if not str(body.get("mount")).is_empty() or not str(body.get("form")).is_empty():
		return false
	var avatar: Variant = body.get("avatar")
	var hero: Variant = (avatar as Node).get("_created") if avatar is Node else null
	var anim: Variant = (hero as Node).get("anim") if is_instance_valid(hero) else null
	if not anim is AnimationPlayer or str(anim.current_animation) not in ["Swim", "TreadWater"]:
		return false
	var clip := str(anim.current_animation)
	var now: float = anim.current_animation_position
	var was: float = walker["clip_at"] if walker["clip"] == clip else now
	walker["clip"] = clip
	walker["clip_at"] = now
	if clip == "TreadWater":
		if int(was / TREAD_EVERY) != int(now / TREAD_EVERY):
			_water_sound("swim_tread", body, 14.0)
	elif _passed(PULLS, was, now):
		_water_sound("swim_stroke", body, 18.0)
	elif _passed(GLIDES, was, now):
		_water_sound("swim_glide", body, 12.0)
	return true


func _water_sound(key: String, body: Node3D, reach: float) -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("play_3d", key, body.global_position + Vector3(0, 0.8, 0), reach, 0.0 if body.is_multiplayer_authority() else -4.0)


## Nadando, montado ou em forma de bicho, os pés do herói não contam: o som vai pela distância.
func _carried(walker: Dictionary, body: Node3D, gone: float) -> bool:
	if not body.is_in_group("players"):
		return false
	var wet := bool(body.get("swimming"))
	var rides := not str(body.get("mount")).is_empty()
	if bool(walker["wet"]) and not wet and not bool(body.get("downed")):
		_water_sound("swim_out", body, 20.0)
	walker["wet"] = wet
	if wet and _stroke(walker, body):
		walker["swam"] = 0.0
		return true
	if not wet and not rides and str(body.get("form")).is_empty():
		return false
	walker["swam"] = float(walker["swam"]) + gone
	if float(walker["swam"]) >= (3.4 if wet else 1.35 if rides else 0.95):
		walker["swam"] = 0.0
		if wet:
			_water_sound("swim_stroke", body, 18.0)
		elif not bool(body.get("flying")) and (body as CharacterBody3D).velocity.y < 1.0:
			_sound(walker, body.global_position)
	return wet


func _sound(walker: Dictionary, at: Vector3) -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		var body: Node3D = walker["node"]
		var quieter := 0.0 if body.is_in_group("players") and body.is_multiplayer_authority() else -4.0
		sm.call("step", at, float(walker["tall"]), quieter)


## A roupa acompanha o passo: correndo ela bate mais que andando.
func _gear_sound(walker: Dictionary) -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		var body: Node3D = walker["node"]
		var own := body.is_in_group("players") and body.is_multiplayer_authority()
		sm.call("gear", body, "gear", (0.0 if own else -4.0) + lerpf(-5.0, 0.0, clampf(float(walker["speed"]) / 5.0, 0.0, 1.0)))


## Com esqueleto de herói: o passo é o do pé de verdade.
func _foot(walker: Dictionary, foot: Dictionary, delta: float) -> void:
	var skeleton: Skeleton3D = foot["skeleton"]
	var frame := skeleton.get_global_transform_interpolated()
	var heel := frame * skeleton.get_bone_global_pose(foot["bone"]).origin
	var toes := heel
	if int(foot["toes"]) >= 0:
		toes = frame * skeleton.get_bone_global_pose(foot["toes"]).origin
	var at := heel.lerp(toes, 0.55)
	var before: Vector3 = foot["last"]
	foot["last"] = at
	if before == Vector3.INF:
		return
	var height := minf(heel.y, toes.y) - WorldTerrain.height_at(at.x, at.z)
	# O ponto mais baixo do pé define o que é "no chão", e afrouxa devagar.
	foot["low"] = minf(float(foot["low"]) + delta * 0.02, height)
	var step := at - before
	step.y = 0.0
	if not foot["down"]:
		if height < float(foot["low"]) + LIFT * 0.45:
			foot["down"] = true
			foot["slow"] = INF
			foot["held"] = 0.0
			_press(at, step, 0.15, 0.36, height)
			if float(walker["speed"]) > 0.7 and height < float(foot["low"]) + LIFT:
				_sound(walker, at)
				_gear_sound(walker)
		return
	if step.length() < float(foot["slow"]):      # onde o pé ficou firme é onde a marca fica
		foot["slow"] = step.length()
		foot["at"] = at
		var ahead := toes - heel
		ahead.y = 0.0
		if ahead.length() > 0.02:
			foot["ahead"] = ahead.normalized()
	foot["held"] = float(foot["held"]) + delta
	if float(foot["held"]) > REFRESH:
		foot["held"] = 0.0
		_press(at, foot["ahead"], 0.15, 0.36, height)
	if height > float(foot["low"]) + LIFT:
		foot["down"] = false
		_print(walker, foot["at"], foot["ahead"], foot["left"], height - LIFT)


## Sem ossos de pé conhecidos (monstros, moradores do Tripo): um passo a cada passada.
func _stride(walker: Dictionary, here: Vector3, moved: Vector3) -> void:
	walker["gone"] = float(walker["gone"]) + moved.length()
	if float(walker["gone"]) < float(walker["stride"]) or moved.length() < 0.0005:
		return
	walker["gone"] = 0.0
	walker["left"] = not walker["left"]
	var ahead := moved.normalized()
	var side := ahead.cross(Vector3.UP) * float(walker["gait"]) * (-1.0 if walker["left"] else 1.0)
	var size: Vector2 = walker["size"]
	var height := here.y - WorldTerrain.height_at(here.x, here.z)
	_press(here + side, ahead, size.y * 0.45, size.y * 0.45 + 0.24, height)
	if walker["prints"] and walker["kind"]!=Footprints.BURROW:
		_sound(walker, here + side)
	_print(walker, here + side, ahead, walker["left"], height)


# --- Marcas ---------------------------------------------------------------------------

func _print(walker: Dictionary, at: Vector3, ahead: Vector3, left: bool, height: float) -> void:
	if not walker["prints"] or absf(height) > 0.3:
		return
	var ground := Vector3(at.x, WorldTerrain.height_at(at.x, at.z) + maxf(height, 0.0) * 0.5, at.z)
	var surface := Footprints.surface_at(ground, get_tree())
	if surface.is_empty():
		return
	prints.call("add", ground, ahead, walker["size"], walker["kind"], surface, left, _clock)
	var body := walker["node"] as CharacterBody3D
	if surface != "grass" and body != null and Vector2(body.velocity.x, body.velocity.z).length() > 3.0:
		OrganicFx.dust(self, ground, 1, 0.12, Color("#b99d74") if surface == "sand" else Color("#e6f1fb") if surface == "snow" else Color("#8d7253"), 0.35, 0.34)


## Deita o mato num círculo pequeno, para a frente do passo e um pouco para fora.
func _press(at: Vector3, ahead: Vector3, core: float, radius: float, height: float) -> void:
	if height > 0.45 or height < -0.6:      # em cima de ponte ou no ar
		return
	var forward := Vector2(ahead.x, ahead.z).normalized()
	var low := Vector2i(floori((at.x - radius) / CELL), floori((at.z - radius) / CELL))
	var high := Vector2i(floori((at.x + radius) / CELL), floori((at.z + radius) / CELL))
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var away := Vector2((x + 0.5) * CELL - at.x, (z + 0.5) * CELL - at.z)
			var force := 1.0 - smoothstep(core, radius, away.length())
			if force < 0.03:
				continue
			var px := posmod(x, SIZE)
			var pz := posmod(z, SIZE)
			var old := _image.get_pixel(px, pz)
			var age := _clock - old.a
			var left := old.b * (1.0 - smoothstep(0.7, 3.6, age))
			if left > force:
				continue      # já está mais deitado que isso
			var lean := (forward * 0.75 + away / radius).normalized()
			# Mato que já estava no chão não levanta para deitar de novo.
			_image.set_pixel(px, pz, Color(lean.x, lean.y, force, _clock - (RISE if left > 0.35 else 0.0)))
	_dirty = true


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"foliage_clock", _clock + 100.0)

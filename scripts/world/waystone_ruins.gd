extends Node3D
## The host owns the optional sanctuary encounter and its persistent reward.

const Online := preload("res://scripts/multiplayer/online_state.gd")
const Focus = preload("res://scripts/world/waystone_focus.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const Craft = preload("res://scripts/world/village_craft.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const INLAY = preload("res://shaders/waystone_inlay.gdshader")
const BANNER = preload("res://shaders/waystone_banner.gdshader")
const ID := "waystone"
const REWARD_CRYSTAL := 6
const REWARD_ESSENCE := 10
const WEST := Vector3(-7.6, 0, -1.1)
const EAST := Vector3(7.9, 0, 0.2)
const ALTAR := Vector3(0, 0, 6.7)
const CHECKPOINT := Vector3(0, 0, -9.0)
const GUARDIAN_SPAWN := Vector3(0, 0.05, 0.8)

enum Stage { SEALED, READY, FIGHTING, REWARD, RESTORED }

## No mundo online cada personagem restaura o Marco por conta própria; a Sentinela é uma só.
const BLANK := {"stage": 0, "seals": 0}
var _solo := BLANK.duplicate()
var stage: int:
	get: return _me()["stage"]
	set(value): _me()["stage"] = value
var seals: int:
	get: return _me()["seals"]
	set(value): _me()["seals"] = value
var _director: Node
var _guardian: Node3D
var _empty_time := 0.0
var _meter := 0.0
var _runic_floor: ShaderMaterial
var _focuses := {}
var _jewels := {}
var _light_nodes := {}
var _braziers: Array[OmniLight3D] = []
var _relic: Node3D
var _chest_lid: Node3D
var _slate := LowPoly.stone_material("#4d5859")
var _stone := LowPoly.stone_material("#6a7065")
var _edge := LowPoly.stone_material("#888978")
var _moss := LowPoly.material("#536448")
var _bronze := LowPoly.material("#886445", 0.20)
var _timber := LowPoly.wood_material("#4e392d")
var _warm := LowPoly.material("#ffbb65", 0.0, 1.35)
var _seed := RandomNumberGenerator.new()


func _me() -> Dictionary:
	if not Online.serving:
		return _solo
	if _director == null:
		_director = get_tree().get_first_node_in_group("director")
	return _director.call("own", "waystone", _solo, BLANK) if _director != null else _solo


func _publish(next_stage: int, next_seals: int) -> void:
	if not Online.serving:
		_sync_state.rpc(next_stage, next_seals)
		return
	stage = next_stage
	seals = next_seals
	var who := int(_director.call("actor"))
	if who in multiplayer.get_peers():
		_sync_state.rpc_id(who, next_stage, next_seals)


## Mundo online: muda a etapa de todos que estão lutando; `near` recebem `won`, os outros voltam ao altar.
func _end_fight(near: Array) -> void:
	for peer: int in (_director.get("people") as Dictionary):
		_director.set("_actor", peer)
		if stage == Stage.FIGHTING:
			_publish(Stage.REWARD if peer in near else Stage.READY, seals)
	_director.set("_actor", 0)


func _ready() -> void:
	_seed.seed = 784532
	_build_courtyard()
	_add_focus("west", WEST)
	_add_focus("east", EAST)
	_add_focus("altar", ALTAR + Vector3(0, 0, -1.65))
	_draw_state()


func _running() -> bool:
	if _director == null:
		_director = get_tree().get_first_node_in_group("director")
	return _director != null and _director.call("is_running") and _director.get("expedition")


func reset_state() -> void:
	_guardian = null
	_empty_time = 0.0
	_sync_state(Stage.SEALED, 0)


func complete_all() -> void:
	if is_instance_valid(_guardian):
		_guardian.queue_free()
	_guardian = null
	_empty_time = 0.0
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_publish(Stage.RESTORED, 3)
	else:
		_sync_state(Stage.RESTORED, 3)


func snapshot() -> Dictionary:
	return {"stage": Stage.READY if stage == Stage.FIGHTING else stage, "seals": seals}


func restore(value: Variant) -> void:
	if not value is Dictionary or not value.get("stage") is int or not value.get("seals") is int:
		return
	var saved_stage := clampi(value["stage"], Stage.SEALED, Stage.RESTORED)
	var saved_seals := int(value["seals"]) & 3
	if saved_stage == Stage.FIGHTING:
		saved_stage = Stage.READY
	if saved_seals != 3:
		saved_stage = Stage.SEALED
	_sync_state(saved_stage, saved_seals)


func send_to(peer_id: int) -> void:
	_sync_state.rpc_id(peer_id, stage, seals)


func checkpoint() -> Vector3:
	return to_global(CHECKPOINT)


func has_checkpoint() -> bool:
	return stage == Stage.RESTORED


func objective_for(at: Vector3) -> String:
	if not _running() or at.distance_to(global_position) > 28.0:
		return ""
	match stage:
		Stage.SEALED:
			return "Acenda as duas pedras rúnicas (%d/2) / Light the two runestones (%d/2)" % [_seal_count(), _seal_count()]
		Stage.READY:
			return "Toque o altar para despertar a Sentinela / Touch the altar to awaken the Sentinel"
		Stage.FIGHTING:
			return "Derrube a Sentinela do Marco / Defeat the Waystone Sentinel"
		Stage.REWARD:
			return "Recolha a oferenda no altar / Claim the offering at the altar"
		Stage.RESTORED:
			return "Marco restaurado · ponto de renascimento / Waystone restored · respawn point"
	return ""


func interaction_for(focus_id: String) -> Dictionary:
	if not _running():
		return {}
	var label := ""
	var allowed := true
	if focus_id == "altar":
		match stage:
			Stage.SEALED:
				label = "As duas runas precisam estar acesas / Both runes must be lit"
				allowed = false
			Stage.READY:
				label = "Despertar a Sentinela / Awaken the Sentinel"
			Stage.REWARD:
				allowed = _reward_fits()
				label = "Recolher oferenda / Claim offering" if allowed else "Libere espaço para 6 cristais / Make room for 6 crystals"
			_:
				return {}
	elif stage == Stage.SEALED and (seals & _seal_bit(focus_id)) == 0:
		label = "Acender a runa / Light the rune"
	if label.is_empty():
		return {}
	return {"kind": "waystone", "text": label, "ok": allowed, "hold": 1.05 if focus_id == "altar" else 0.65, "priority": 4}


func use_focus(focus: Node3D, peer: int) -> void:
	if not multiplayer.is_server() or not _running():
		return
	var player: Node3D = _director.call("player_for_peer", peer)
	var focus_id: String = focus.get("focus_id")
	if player == null or not player.call("is_alive") or focus != _focuses.get(focus_id) or focus.global_position.distance_to(player.global_position) > 2.35:
		return
	var interaction := interaction_for(focus_id)
	if interaction.is_empty() or not interaction["ok"]:
		return
	if focus_id != "altar":
		var flags := seals | _seal_bit(focus_id)
		_publish(Stage.READY if flags == 3 else Stage.SEALED, flags)
		_fx_rune.rpc(focus.global_position, false)
		return
	if stage == Stage.READY:
		if not (Online.serving and is_instance_valid(_guardian)):
			_guardian = _director.call("spawn_waystone_guardian", to_global(GUARDIAN_SPAWN))
		if _guardian != null:
			_empty_time = 0.0
			if Online.serving:
				for member: int in _director.call("sharers", global_position, 23.0):
					_director.set("_actor", member)
					if stage == Stage.READY:
						_publish(Stage.FIGHTING, seals)
				_director.set("_actor", 0)
			else:
				_publish(Stage.FIGHTING, seals)
			_fx_rune.rpc(_guardian.global_position, true)
	elif stage == Stage.REWARD:
		_publish(Stage.RESTORED, seals)
		_director.call("add_resource", "crystal", REWARD_CRYSTAL, to_global(ALTAR) + Vector3(-0.85, 1.6, 0))
		_director.call("add_resource", "essence", REWARD_ESSENCE, to_global(ALTAR) + Vector3(0.85, 1.6, 0))
		_fx_rune.rpc(to_global(ALTAR), true)


func guardian_fallen(enemy: Node3D) -> void:
	if Online.serving:
		if enemy == _guardian:
			_guardian = null
			_end_fight(_director.call("sharers", global_position))
			_fx_rune.rpc(to_global(ALTAR), true)
		return
	if multiplayer.is_server() and stage == Stage.FIGHTING and enemy == _guardian:
		_guardian = null
		_publish(Stage.REWARD, seals)
		_fx_rune.rpc(to_global(ALTAR), true)


func _physics_process(delta: float) -> void:
	if not Online.serving and stage != Stage.FIGHTING or not multiplayer.is_server() or not _running():
		return
	if Online.serving and not is_instance_valid(_guardian):
		return
	for player: Node3D in get_tree().get_nodes_in_group("players"):
		if player.call("is_alive") and player.global_position.distance_to(global_position) < 23.0:
			_empty_time = 0.0
			return
	_empty_time += delta
	if _empty_time >= 6.0:
		if is_instance_valid(_guardian):
			_guardian.queue_free()
		_guardian = null
		if Online.serving:
			_end_fight([])
			return
		_publish(Stage.READY, seals)


func _seal_count() -> int:
	return (seals & 1) + ((seals >> 1) & 1)


func _seal_bit(focus_id: String) -> int:
	return 1 if focus_id == "west" else 2


func _reward_fits() -> bool:
	return int(_director.get("stash").get("crystal", 0)) + REWARD_CRYSTAL <= int(_director.call("stash_cap"))


@rpc("authority", "call_local", "reliable")
func _sync_state(next_stage: int, next_seals: int) -> void:
	stage = next_stage
	seals = next_seals
	_draw_state()


@rpc("authority", "call_local", "unreliable")
func _fx_rune(at: Vector3, major: bool) -> void:
	PixelFx.emit(self, at + Vector3.UP * 0.30, "frost_nova" if major else "grove")
	Fx.ring(self, at, 4.6 if major else 2.25, Color("#70dcca"))


func _process(delta: float) -> void:
	_meter += delta
	for i in _braziers.size():
		var flicker := sin(_meter * 8.0 + i * 2.4) * 0.12 + sin(_meter * 13.6 + i * 3.1) * 0.07
		_braziers[i].light_energy = 2.65 + flicker
	if _relic != null:
		var active := stage in [Stage.READY, Stage.REWARD, Stage.RESTORED]
		_relic.rotation.y += delta * (0.65 if active else 0.16)
		_relic.position.y = 2.0 + sin(_meter * 1.8) * (0.22 if active else 0.07)


func _draw_state() -> void:
	var altar_level := 0.0
	match stage:
		Stage.READY:
			altar_level = 0.60
		Stage.FIGHTING:
			altar_level = 0.23
		Stage.REWARD, Stage.RESTORED:
			altar_level = 1.0
	if _runic_floor != null:
		_runic_floor.set_shader_parameter("charge", maxf(float(_seal_count()) * 0.13, altar_level))
	if _chest_lid != null:
		_chest_lid.rotation.x = -1.02 if stage == Stage.RESTORED else 0.0
	for id: String in _jewels:
		var amount := altar_level if id == "altar" else float((seals & _seal_bit(id)) != 0)
		var jewel: StandardMaterial3D = _jewels[id]
		jewel.albedo_color = Color("#2d4c4a").lerp(Color("#91ead6"), amount)
		jewel.emission_energy_multiplier = amount * 1.4
		(_light_nodes[id] as OmniLight3D).light_energy = amount * 2.1


func _add_focus(id: String, at: Vector3) -> void:
	var focus := Focus.new()
	focus.name = id.capitalize()
	focus.position = at
	focus.focus_id = id
	focus.ruin = self
	add_child(focus)
	_focuses[id] = focus
	if id != "altar":
		_obelisk(id, at)


func _build_courtyard() -> void:
	# Raised inlays stay below the existing combat warning plane at y=0.045.
	_floor_tiles()
	var disc := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(12.8, 12.8)
	disc.mesh = plane
	disc.position = Vector3(0, 0.038, -0.8)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_runic_floor = ShaderMaterial.new()
	_runic_floor.shader = INLAY
	disc.material_override = _runic_floor
	add_child(disc)
	for side: float in [-1.0, 1.0]:
		_banner_post(Vector3(side * 4.5, 0, -7.1), side)
		_brazier(Vector3(side * 3.05, 0, -6.0))
		_brazier(Vector3(side * 4.2, 0, 6.9))
		_rear_wall(Vector3(side * 6.0, 0, 9.8), side)
		for i in 5:
			var z := -4.7 + float(i) * 2.4
			_wall_fragment(Vector3(side * (10.0 + 0.35 * sin(float(i))), 0, z), side, i)
		for i in 4:
			_engraved_step(Vector3(side * (2.25 + float(i) * 1.66), 0, 8.0 + 0.24 * sin(float(i))), i)
	_build_altar()


func _floor_tiles() -> void:
	var tile_mesh := BoxMesh.new()
	tile_mesh.size = Vector3(0.97, 0.026, 0.97)
	var tiles: Array[Transform3D] = []
	var colors: Array[Color] = []
	for row in range(-8, 10):
		for col in range(-11, 12):
			var edge := Vector2(float(col) / 12.0, float(row) / 11.0).length()
			if edge > 1.22 or (edge > 0.66 and _seed.randf() < edge * 0.29):
				continue
			var at := Vector3((float(col) + float(row % 2) * 0.43) * 1.03, 0.014, float(row) * 1.04)
			var scale := _seed.randf_range(0.93, 1.03)
			tiles.append(Transform3D(Basis(Vector3.UP, _seed.randf_range(-0.04, 0.04)).scaled(Vector3(scale, 1.0, scale)), at))
			var green := clampf(edge * 0.55 + 0.24 * sin(col * 0.8 + row * 0.42), 0.04, 0.91)
			var tint := Color("#454b4a").lerp(Color("#535b46"), green).lightened(_seed.randf() * 0.135)
			if fposmod(float(col + row), 7.0) < 0.5:
				tint = tint.lerp(Color("#777160"), 0.34)
			colors.append(tint)
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_colors = true
	mesh.mesh = tile_mesh
	mesh.instance_count = tiles.size()
	for i in tiles.size():
		mesh.set_instance_transform(i, tiles[i])
		mesh.set_instance_color(i, colors[i])
	var floor_instance := MultiMeshInstance3D.new()
	var finish := LowPoly.material(Color.WHITE)
	finish.vertex_color_use_as_albedo = true
	floor_instance.multimesh = mesh
	floor_instance.material_override = finish
	floor_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_instance)


func _build_altar() -> void:
	var dais := LowPoly.group("Reliquary", self, ALTAR)
	LowPoly.loft(dais, _slate, [Vector4(0, 2.20, 1.65, 0), Vector4(0.16, 2.20, 1.65, 0), Vector4(0.25, 1.84, 1.35, 0)], 8, PI / 8)
	LowPoly.loft(dais, _stone, [Vector4(0.24, 1.84, 1.35, 0), Vector4(0.42, 1.84, 1.35, 0), Vector4(0.47, 1.62, 1.21, 0)], 8, PI / 8)
	for side: float in [-1.0, 1.0]:
		var post := LowPoly.group("AltarPillar", dais, Vector3(side * 1.67, 0.32, 0.30))
		LowPoly.loft(post, _slate, [Vector4(0, 0.40, 0.36, 0), Vector4(0.36, 0.54, 0.49, 0), Vector4(2.21, 0.40, 0.31, 0), Vector4(3.03, 0.22, 0.28, 0)], 6)
		LowPoly.loft(post, _bronze, [Vector4(1.28, 0.55, 0.45, 0), Vector4(1.39, 0.55, 0.45, 0)], 6)
		LowPoly.limb(dais, _edge, Vector3(side * 1.68, 3.02, 0.30), Vector3(side * 0.76, 3.77, 0.30), 0.34, 0.27, 6)
	LowPoly.limb(dais, _edge, Vector3(-0.81, 3.73, 0.30), Vector3(0.81, 3.73, 0.30), 0.27, 0.28, 6)
	var chest := LowPoly.group("OfferingChest", dais, Vector3(0, 0.48, -0.25))
	chest.rotation.y = PI   # a fechadura olha para o mesmo lado de antes
	chest.scale = Vector3(1.2, 1.0, 1.1)
	var Props := preload("res://scripts/world/prop_models.gd")
	Props.chest(chest)
	_chest_lid = chest.get_node("ChestModel/Lid")
	_relic = LowPoly.group("FloatingSeal", dais, Vector3(0, 2.0, 0.17))
	_add_jewel("altar", _relic, 0.66)
	for i in 8:
		var angle := float(i) * TAU / 8.0
		var p := Vector3(cos(angle) * 0.76, sin(angle) * 0.76, 0)
		Craft.block(_relic, _bronze, Vector3(0.50, 0.09, 0.12), p, Vector3(0, 0, rad_to_deg(angle) + 90.0))
	_collision(dais.position + Vector3(0, 0.52, 0.22), Vector3(3.6, 1.04, 2.8))


func _obelisk(id: String, at: Vector3) -> void:
	var plinth := LowPoly.group("Runestone", self, at)
	LowPoly.loft(plinth, _slate, [Vector4(0, 0.95, 0.78, 0), Vector4(0.22, 0.95, 0.78, 0), Vector4(0.31, 0.64, 0.55, 0)], 7)
	LowPoly.loft(plinth, _stone, [Vector4(0.31, 0.53, 0.46, 0), Vector4(0.55, 0.52, 0.45, 0), Vector4(1.46, 0.40, 0.30, 0), Vector4(1.80, 0.22, 0.22, 0)], 6)
	var socket := LowPoly.group("Rune", plinth, Vector3(0, 1.57, 0.34))
	_add_jewel(id, socket, 0.37)
	_collision(at + Vector3.UP * 0.66, Vector3(1.13, 1.32, 0.96))


func _add_jewel(id: String, holder: Node3D, size: float) -> void:
	var jewel := LowPoly.material("#234943", 0.12, 0.15)
	jewel.emission = Color("#67e3c3")
	_jewels[id] = jewel
	LowPoly.loft(holder, jewel, [Vector4(-size, 0.04, 0.035, 0), Vector4(-size * 0.20, size * 0.58, size * 0.34, 0), Vector4(size * 0.36, size * 0.55, size * 0.31, 0), Vector4(size, 0.025, 0.025, 0)], 5)
	_light_nodes[id] = _light(holder, Vector3(0, 0.0, 0.42), Color("#76dfc2"), 0.0, 6.6)


func _banner_post(at: Vector3, side: float) -> void:
	var banner_root := LowPoly.group("Banner", self, at)
	# Pole and plinth are solid; the cloth hangs from a pole you can't walk through.
	_collision(at + Vector3(0, 1.76, 0), Vector3(0.36, 3.52, 0.36))
	LowPoly.loft(banner_root, _slate, [Vector4(0, 0.53, 0.48, 0), Vector4(0.25, 0.53, 0.48, 0), Vector4(0.32, 0.32, 0.28, 0)], 6)
	LowPoly.limb(banner_root, _timber, Vector3(0, 0.30, 0), Vector3(0, 3.52, 0), 0.098, 0.071, 6)
	LowPoly.limb(banner_root, _timber, Vector3(-0.81, 3.34, 0), Vector3(0.81, 3.34, 0), 0.049, 0.047, 6)
	var cloth := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(1.36, 2.42)
	mesh.subdivide_width = 9
	mesh.subdivide_depth = 15
	cloth.mesh = mesh
	cloth.position = Vector3(0, 2.16, 0.045)
	cloth.rotation_degrees.x = 90.0
	cloth.rotate_y(side * 0.14)
	var material := ShaderMaterial.new()
	material.shader = BANNER
	material.set_shader_parameter("cloth", Color("#7e382b") if side < 0 else Color("#594a65"))
	cloth.material_override = material
	banner_root.add_child(cloth)


func _brazier(at: Vector3) -> void:
	var bowl := LowPoly.group("Brazier", self, at)
	LowPoly.loft(bowl, _slate, [Vector4(0, 0.56, 0.50, 0), Vector4(0.14, 0.56, 0.50, 0), Vector4(0.23, 0.33, 0.32, 0), Vector4(0.63, 0.24, 0.24, 0)], 7)
	LowPoly.loft(bowl, _bronze, [Vector4(0.56, 0.27, 0.28, 0), Vector4(0.78, 0.57, 0.53, 0), Vector4(0.87, 0.55, 0.51, 0)], 7)
	for i in 5:
		var angle := float(i) * TAU / 5.0
		var tip := Vector3(cos(angle) * 0.16, 0.86, sin(angle) * 0.16)
		LowPoly.limb(bowl, _warm, tip, tip + Vector3(0.04, _seed.randf_range(0.19, 0.42), -0.015), 0.10, 0.005, 4)
	_braziers.append(_light(bowl, Vector3.UP * 1.46, Color("#ff9e55"), 2.65, 6.2))
	_collision(at + Vector3.UP * 0.4, Vector3(0.81, 0.8, 0.80))


func _rear_wall(at: Vector3, side: float) -> void:
	for row in 5:
		for i in range(-2, 3 - row / 2):
			var pos := at + Vector3(float(i) * 1.12 + float(row % 2) * 0.45, 0.21 + float(row) * 0.43, 0.035 * sin(float(i)))
			Craft.block(self, _moss if (i + row) % 4 == 0 else _stone, Vector3(1.08, 0.41, 0.94), pos, Vector3(0, side * 0.5, 0))
	_collision(at + Vector3(0, 0.75, 0), Vector3(5.0, 1.5, 0.92))


func _wall_fragment(at: Vector3, side: float, index: int) -> void:
	var size := _seed.randf_range(0.6, 1.55)
	var stack := LowPoly.group("BrokenWall", self, at)
	stack.rotation.y = side * 0.18
	for row in int(ceil(size / 0.37)):
		var block := Vector3(1.02 - row * 0.07, 0.34, 1.62 - row * 0.12)
		Craft.block(stack, _moss if (index + row) % 3 == 0 else _slate, block, Vector3(0.05 * sin(float(row)), 0.17 + row * 0.37, 0))
	_collision(at + Vector3.UP * size * 0.5, Vector3(0.87, size, 1.43))


func _engraved_step(at: Vector3, index: int) -> void:
	var mat := _edge if index % 2 == 0 else _moss
	Craft.block(self, mat, Vector3(1.47, 0.25, 0.71), at + Vector3.UP * 0.12, Vector3(0, float(index - 2) * 5.0, 0))


func _light(parent_node: Node3D, at: Vector3, color: Color, energy: float, reach: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.omni_attenuation = 0.86
	parent_node.add_child(lamp)
	return lamp


func _collision(at: Vector3, dimensions: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = at
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = dimensions
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	add_child(body)

extends Node3D
## Elfo Viajante: mercador nômade 3D com animações Mixamo (Idle/Walk) que vagueia
## aleatoriamente pelo mapa inteiro, atravessando pontes sobre o rio, parando para
## atender jogadores próximos e abrindo a loja de compra e venda.

const MODEL_PATH := "res://assets/npcs/models/elf_traveler.glb"
const TOON := preload("res://shaders/toon_character.gdshader")
const OUTLINE := preload("res://shaders/toon_outline.gdshader")
const AnimeInk := preload("res://scripts/combat/anime_ink.gd")
const Data := preload("res://scripts/game/game_data.gd")
const Fx := preload("res://scripts/combat/fx.gd")
const CaveMaps := preload("res://scripts/world/cave_maps.gd")
const Village := preload("res://scripts/world/village.gd")
const VisualSleep := preload("res://scripts/world/visual_sleep.gd")

const WALK_SPEED := 2.05
const MIXAMO_WALK_REF := 1.25
const TALK_RADIUS := 5.2
const STOP_RADIUS := 5.8
const BRIDGE_ZS := [-76.0, 4.0, 32.0, 96.0, 200.0]
const OUTLINE_COLOR := Color("#0e0b0a")
const LANTERN_COLOR := Color("#ffbd66")

const LINES := [
	"Poções frescas e relíquias do Ermo! / Fresh potions and wilds relics!",
	"Compro seus saques por bom ouro! / I buy your loot for good gold!",
	"Caminhando pelas trilhas, sempre com boas ofertas. / Wandering the trails with fine wares.",
	"Precisa de elixires ou quer vender espólios? / Need elixirs or want to sell spoils?",
	"Armadura boa não se compra, se conquista. / Good armor is earned, not bought.",
]

## Rede conectada de trilhas seguras do Ermo: garante travessias retas pelas pontes
## e impede que o Elfo corte por dentro do rio, da lagoa, de casas, de penhascos ou do mar.
const TRAIL_NODES := {
	"clearing": Vector3(-13.0, 0.0, 4.0),       # Estrada da Clareira
	"b4_e": Vector3(-37.0, 0.0, 4.0),           # Cabeceira leste da Ponte Central
	"b4_w": Vector3(-53.0, 0.0, 4.0),           # Cabeceira oeste da Ponte Central
	"orchard": Vector3(-98.0, 0.0, 7.5),        # Estrada do Pomar
	"village_road": Vector3(-141.0, 0.0, 6.0),  # Caminho da Vila
	"village_gate": Vector3(-156.0, 0.0, 4.0),  # Entrada da Vila
	"grove": Vector3(10.0, 0.0, 26.0),          # Bosque
	"mine_road": Vector3(24.0, 0.0, -20.0),     # Estrada da Mina
	"north_meadow": Vector3(1.0, 0.0, -65.0),   # Prado Norte
	"b_north_e": Vector3(-37.0, 0.0, -76.0),    # Ponte Norte (leste)
	"b_north_w": Vector3(-53.0, 0.0, -76.0),    # Ponte Norte (oeste)
	"west_north": Vector3(-108.0, 0.0, -39.0),  # Trilha Noroeste
	"pond_road": Vector3(64.0, 0.0, 7.0),       # Caminho da Lagoa
	"pond_south": Vector3(88.0, 0.0, 79.0),     # Sul da Lagoa
	"ruins_road": Vector3(19.0, 0.0, 91.0),     # Estrada das Ruínas
	"b96_e": Vector3(-37.0, 0.0, 96.0),         # Ponte das Ruínas (leste)
	"b96_w": Vector3(-53.0, 0.0, 96.0),         # Ponte das Ruínas (oeste)
	"west_mid": Vector3(-110.0, 0.0, 38.0),     # Trilha do Pomar Sul
	"lowlands": Vector3(42.0, 0.0, 186.0),      # Baixada do Sul
	"b200_e": Vector3(-37.0, 0.0, 200.0),       # Ponte Sul (leste)
	"b200_w": Vector3(-53.0, 0.0, 200.0),       # Ponte Sul (oeste)
	"marsh": Vector3(-104.0, 0.0, 214.0),       # Margem do Brejo
}

const TRAIL_EDGES := {
	"clearing": ["b4_e", "grove", "mine_road", "pond_road"],
	"b4_e": ["clearing", "b4_w"],
	"b4_w": ["b4_e", "orchard"],
	"orchard": ["b4_w", "village_road", "west_north", "west_mid"],
	"village_road": ["orchard", "village_gate"],
	"village_gate": ["village_road"],
	"grove": ["clearing", "ruins_road"],
	"mine_road": ["clearing", "north_meadow"],
	"north_meadow": ["mine_road", "b_north_e"],
	"b_north_e": ["north_meadow", "b_north_w"],
	"b_north_w": ["b_north_e", "west_north"],
	"west_north": ["b_north_w", "orchard"],
	"pond_road": ["clearing", "pond_south"],
	"pond_south": ["pond_road", "ruins_road"],
	"ruins_road": ["grove", "pond_south", "b96_e", "lowlands"],
	"b96_e": ["ruins_road", "b96_w"],
	"b96_w": ["b96_e", "west_mid"],
	"west_mid": ["b96_w", "orchard"],
	"lowlands": ["ruins_road", "b200_e"],
	"b200_e": ["lowlands", "b200_w"],
	"b200_w": ["b200_e", "marsh"],
	"marsh": ["b200_w"],
}

const DAY_DESTINATIONS := [
	"clearing", "orchard", "village_gate", "grove", "mine_road",
	"north_meadow", "pond_road", "pond_south", "ruins_road", "lowlands", "marsh",
]
const NIGHT_DESTINATIONS := ["clearing", "orchard", "village_gate"]

var display_name := "Elfo Viajante / Traveling Elf"
@export var spawn_position := Vector3(-16.0, 0.0, 5.5)
var _model: Node3D
var _anim: AnimationPlayer
var _current_clip := ""
var _label: Label3D
var _badge: Label3D
var _lantern: OmniLight3D
var _rng := RandomNumberGenerator.new()
var _waypoints: Array[Vector3] = []
var _wait_timer := 3.5
var _talk_cooldown := 4.0
var _sync_timer := 0.0
var _moving := false
var _net_pos := Vector3.ZERO
var _net_yaw := 0.0
var _net_moving := false
var _director: Node
var _day_night: Node
var _night_amount := 0.0
var _clock := 0.0
var _probe := PhysicsShapeQueryParameters3D.new()
var _steer_side := 1.0
var _stuck_timer := 0.0
var _last_node := "clearing"
var _last_progress_pos := Vector3.ZERO
var _visual_asleep := false


func _ready() -> void:
	if name.is_empty() or str(name).begins_with("@"):
		name = "TravelingElf"
	add_to_group("interactable")
	add_to_group("traveling_elf")
	add_to_group("night_lights")
	_rng.randomize()
	AnimeInk.ensure_inner_lines(self)

	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.48
	_probe.shape = capsule
	_probe.collision_mask = 1

	# Nasce na trilha entre a Clareira e a Ponte para o jogador poder encontrá-lo logo no começo
	var start := spawn_position
	start.y = _ground_y(start.x, start.z)
	global_position = start
	_net_pos = start
	_last_progress_pos = start
	_last_node = _nearest_trail_node(start)
	rotation.y = PI * 0.4

	_build_model()
	_build_labels()


func _build_model() -> void:
	var packed := load(MODEL_PATH) as PackedScene
	if packed == null:
		push_error("Modelo do Elfo Viajante não encontrado: " + MODEL_PATH)
		return
	_model = packed.instantiate() as Node3D
	_model.rotation.y = PI  # frente -Y do Blender vira -Z do Godot
	add_child(_model)
	_apply_toon_materials(_model)
	_anim = _find_anim(_model)
	if _anim != null:
		for clip: String in ["Idle", "Walk"]:
			if _anim.has_animation(clip):
				_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		_play("Idle", 0.0, 1.0)

	# Lanterna quente presa à mochila (osso chest quando disponível)
	_lantern = OmniLight3D.new()
	_lantern.light_color = LANTERN_COLOR
	_lantern.light_energy = 0.0
	_lantern.omni_range = 6.5
	_lantern.omni_attenuation = 1.6
	_lantern.shadow_enabled = false
	var skels := _model.find_children("*", "Skeleton3D", true, false)
	if not skels.is_empty() and (skels[0] as Skeleton3D).find_bone("chest") >= 0:
		var holder := BoneAttachment3D.new()
		holder.bone_name = "chest"
		skels[0].add_child(holder)
		_lantern.position = Vector3(-0.34, 0.08, 0.16)
		holder.add_child(_lantern)
	else:
		_lantern.position = Vector3(-0.36, 1.32, 0.08)
		add_child(_lantern)


func _apply_toon_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.lod_bias = 128.0
		var mesh := mi.mesh
		if mesh != null:
			for i in mesh.get_surface_count():
				var src := mesh.surface_get_material(i)
				var tex: Texture2D = (src as BaseMaterial3D).albedo_texture if src is BaseMaterial3D else null
				var m := ShaderMaterial.new()
				m.shader = TOON
				m.set_shader_parameter("shade_softness", 0.03)
				m.set_shader_parameter("shade2_strength", 0.85)
				m.set_shader_parameter("self_light", 0.18)
				m.set_shader_parameter("rim_in_shade", 0.55)
				m.set_shader_parameter("rim_strength", 0.38)
				m.set_shader_parameter("paint_variation", 0.0)
				m.set_shader_parameter("albedo", Color("#c8b69e"))
				m.set_shader_parameter("shade_color", Color("#7c6876"))
				m.set_shader_parameter("rim_color", Color("#ffeec8"))
				if tex != null:
					m.set_shader_parameter("use_albedo_tex", true)
					m.set_shader_parameter("albedo_tex", tex)
				var o := ShaderMaterial.new()
				o.shader = OUTLINE
				o.set_shader_parameter("outline_color", OUTLINE_COLOR)
				o.render_priority = 1
				m.next_pass = o
				mi.set_surface_override_material(i, m)
	for child in node.get_children():
		_apply_toon_materials(child)


func _build_labels() -> void:
	_label = Label3D.new()
	_label.text = display_name
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.fixed_size = true
	_label.pixel_size = 0.00055
	_label.font_size = 18
	_label.outline_size = 5
	_label.modulate = Color("#8af2c4")
	_label.position.y = 2.15
	_label.visible = false
	add_child(_label)

	_badge = Label3D.new()
	_badge.text = "✦"
	_badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_badge.no_depth_test = true
	_badge.font_size = 44
	_badge.outline_size = 12
	_badge.modulate = Color("#ffd966")
	_badge.position.y = 2.48
	add_child(_badge)


func _find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_anim(child)
		if found != null:
			return found
	return null


func _play(clip: String, blend := 0.22, speed := 1.0) -> void:
	if _anim == null or not _anim.has_animation(clip):
		return
	if _current_clip != clip:
		_anim.play(clip, blend)
		_current_clip = clip
	_anim.speed_scale = speed


# --- Interação ----------------------------------------------------------------

func interaction_radius() -> float:
	return TALK_RADIUS


func distance_to(at: Vector3) -> float:
	return Vector2(global_position.x - at.x, global_position.z - at.z).length()


func interaction_info(_player: Node) -> Dictionary:
	var dir := _get_director()
	if dir == null or not bool(dir.call("is_running")):
		return {}
	return {
		"kind": "elf_shop",
		"priority": 2,
		"hold": 0.2,
		"text": "Negociar com Elfo Viajante / Trade with Traveling Elf",
		"ok": true,
	}


# --- Atualização e Rotina pelas Trilhas ---------------------------------------

func set_night(amount: float) -> void:
	_night_amount = clampf(amount, 0.0, 1.0)


func _process(delta: float) -> void:
	_clock += delta
	_talk_cooldown = maxf(0.0, _talk_cooldown - delta)
	var is_host := multiplayer == null or multiplayer.multiplayer_peer == null or multiplayer.is_server()
	if not is_host:
		global_position = global_position.lerp(_net_pos, minf(1.0, delta * 8.0))
		rotation.y = lerp_angle(rotation.y, _net_yaw, minf(1.0, delta * 8.0))
		_moving = _net_moving

	var sleeping := VisualSleep.can_sleep(self, 5.0)
	if sleeping != _visual_asleep:
		_visual_asleep = sleeping
		if _model != null:
			_model.process_mode = Node.PROCESS_MODE_DISABLED if sleeping else Node.PROCESS_MODE_INHERIT
	if sleeping:
		if _anim != null:
			VisualSleep.tick_animation(_anim, delta, true)
		return
	if _anim != null:
		VisualSleep.tick_animation(_anim, 0.0, false)
	if _badge != null:
		_badge.position.y = 2.52 + sin(_clock * 2.6) * 0.08
	if _lantern != null:
		var night := _night()
		_lantern.light_energy = lerpf(0.15, 2.35, night) * (0.94 + 0.06 * sin(_clock * 7.5))

	var near := _nearest_player(STOP_RADIUS)
	if _label != null:
		_label.visible = _nearest_player(16.0) != null

	if near != null and _talk_cooldown <= 0.0 and distance_to(near.global_position) < TALK_RADIUS:
		_say()

	if _moving:
		_play("Walk", 0.2, WALK_SPEED / MIXAMO_WALK_REF)
	else:
		_play("Idle", 0.28, 1.0)


func _physics_process(delta: float) -> void:
	var is_host := multiplayer == null or multiplayer.multiplayer_peer == null or multiplayer.is_server()
	if not is_host:
		return
	var dir := _get_director()
	if dir != null and not bool(dir.call("is_running")):
		_moving = false
		return
	var near := _nearest_player(STOP_RADIUS)
	_step_roaming(delta, near)
	_sync_timer += delta
	if _sync_timer >= 0.1 and multiplayer != null and not multiplayer.get_peers().is_empty():
		_sync_timer = 0.0
		_rpc_sync_state.rpc(global_position, rotation.y, _moving)


func _step_roaming(delta: float, near: Node3D) -> void:
	# Se houver jogador perto (exceto quando o elfo está no meio estreito da ponte e o jogador está longe),
	# para e olha para ele para negociar.
	if near != null:
		var on_bridge := _is_on_bridge(global_position.x, global_position.z)
		if not on_bridge or distance_to(near.global_position) < 3.6:
			_moving = false
			_stuck_timer = 0.0
			var to_p := near.global_position - global_position
			if Vector2(to_p.x, to_p.z).length_squared() > 0.01:
				var want := atan2(-to_p.x, -to_p.z)
				rotation.y = lerp_angle(rotation.y, want, minf(1.0, delta * 6.0))
			return

	if _wait_timer > 0.0:
		_moving = false
		_stuck_timer = 0.0
		_wait_timer -= delta
		return

	if _waypoints.is_empty():
		_plan_random_destination()
		if _waypoints.is_empty():
			_wait_timer = 3.0
			return

	var target := _waypoints[0]
	var flat := Vector2(target.x - global_position.x, target.z - global_position.z)
	var dist := flat.length()
	if dist < 0.85:
		_waypoints.remove_at(0)
		_stuck_timer = 0.0
		if _waypoints.is_empty():
			_moving = false
			_wait_timer = _arrival_pause()
		return

	# Na cabeceira da ponte principal (z = 4), espera a carroça terminar de atravessar.
	if _should_yield_bridge(target):
		_moving = false
		_stuck_timer = 0.0
		return

	var dir2 := flat / dist
	var base_dir := Vector3(dir2.x, 0.0, dir2.y)
	var step := minf(WALK_SPEED * delta, dist)
	var chosen := Vector3.ZERO
	var moved_ok := false
	var on_bridge_now := _is_on_bridge(global_position.x, global_position.z)
	var angles: Array = [0.0] if on_bridge_now else [
		0.0, _steer_side * 0.48, -_steer_side * 0.48,
		_steer_side * 0.96, -_steer_side * 0.96,
		_steer_side * 1.48, -_steer_side * 1.48,
	]
	for ang: float in angles:
		var cand_dir := base_dir.rotated(Vector3.UP, ang)
		var probe_dist := maxf(step, 0.42)
		var probe_p := _clamped_step(global_position, cand_dir, probe_dist)
		if _can_step(global_position, probe_p, on_bridge_now):
			chosen = cand_dir
			if ang != 0.0:
				_steer_side = signf(ang)
			moved_ok = true
			break

	if not moved_ok:
		_moving = false
		_stuck_timer += delta
		if _stuck_timer > 1.8:
			_stuck_timer = 0.0
			_waypoints.clear()
			_wait_timer = 0.6
		return

	var next_pos := _clamped_step(global_position, chosen, step)
	global_position = next_pos
	var want_yaw := atan2(-chosen.x, -chosen.z)
	rotation.y = lerp_angle(rotation.y, want_yaw, minf(1.0, delta * 6.5))
	_moving = true

	if Vector2(global_position.x - _last_progress_pos.x, global_position.z - _last_progress_pos.z).length() > 0.25:
		_last_progress_pos = global_position
		_stuck_timer = 0.0
	else:
		_stuck_timer += delta
		if _stuck_timer > 2.4:
			_stuck_timer = 0.0
			_waypoints.clear()
			_wait_timer = 0.5


func _arrival_pause() -> float:
	var dir := _get_director()
	var is_night := dir != null and str(dir.get("phase")) in ["dusk", "night"]
	return _rng.randf_range(9.0, 16.0) if is_night else _rng.randf_range(4.5, 10.5)


func _clamped_step(origin: Vector3, dir3: Vector3, step: float) -> Vector3:
	var nx := clampf(origin.x + dir3.x * step, Data.WORLD_MIN.x + 12.0, Data.WORLD_MAX.x - 12.0)
	var nz := clampf(origin.z + dir3.z * step, Data.WORLD_MIN.y + 12.0, Data.WORLD_MAX.y - 12.0)
	# Mantém o elfo centralizado entre os parapeitos das pontes.
	if absf(nx + 45.0) <= 5.6:
		for bz: float in BRIDGE_ZS:
			if absf(nz - bz) <= 2.1:
				nz = clampf(nz, bz - 1.15, bz + 1.15)
				break
	return Vector3(nx, _ground_y(nx, nz), nz)


func _can_step(from_pos: Vector3, next_pos: Vector3, on_bridge: bool) -> bool:
	if not Data.in_world(Vector2(next_pos.x, next_pos.z), 12.0):
		return false
	if next_pos.z > WorldTerrain.coast_z(next_pos.x) - 4.0:
		return false
	if WorldTerrain.is_deep_water(next_pos, 0.35):
		return false
	if absf(next_pos.y - from_pos.y) > 0.50:
		return false
	# Dá espaço à carroça na estrada para nunca atravessar o cavalo ou o baú.
	if not on_bridge:
		for w: Node in get_tree().get_nodes_in_group("caravan_wagon"):
			if w is Node3D:
				var wn := w as Node3D
				var rel := wn.to_local(next_pos)
				if rel.x > -3.2 and rel.x < 4.2 and absf(rel.z) < 2.0:
					return false
	var world := get_world_3d()
	if world != null:
		_probe.transform = Transform3D(Basis.IDENTITY, next_pos + Vector3(0.0, 1.05, 0.0))
		if not world.direct_space_state.intersect_shape(_probe, 1).is_empty():
			return false
	return true


func _is_on_bridge(x: float, z: float) -> bool:
	if absf(x + 45.0) <= 5.8:
		for bz: float in BRIDGE_ZS:
			if absf(z - bz) <= 1.7:
				return true
	return false


func _should_yield_bridge(target: Vector3) -> bool:
	# Se está prestes a entrar na ponte principal (z = 4), espera a carroça passar.
	if _is_on_bridge(global_position.x, global_position.z):
		return false
	var heading_bridge := absf(target.z - 4.0) < 1.5 and absf(target.x + 45.0) < 9.5 \
		and absf(global_position.z - 4.0) < 5.0 and absf(global_position.x + 45.0) < 12.0
	if not heading_bridge:
		return false
	for w: Node in get_tree().get_nodes_in_group("caravan_wagon"):
		if w is Node3D and absf((w as Node3D).global_position.x + 45.0) < 13.5:
			return true
	return false


func _nearest_trail_node(pos: Vector3) -> String:
	var best_id := "clearing"
	var best_d := INF
	var flat := Vector2(pos.x, pos.z)
	for id: String in TRAIL_NODES:
		var p: Vector3 = TRAIL_NODES[id]
		var d := flat.distance_squared_to(Vector2(p.x, p.z))
		if d < best_d:
			best_d = d
			best_id = id
	return best_id


func _shortest_trail_path(from_id: String, to_id: String) -> Array[String]:
	if from_id == to_id:
		return [to_id]
	var queue: Array[String] = [from_id]
	var prev := {from_id: ""}
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for nxt: String in TRAIL_EDGES.get(cur, []):
			if not prev.has(nxt):
				prev[nxt] = cur
				if nxt == to_id:
					var path: Array[String] = []
					var step_id := to_id
					while not step_id.is_empty():
						path.push_front(step_id)
						step_id = str(prev.get(step_id, ""))
					return path
				queue.append(nxt)
	return [to_id]


func _plan_random_destination() -> void:
	var cur_id := _nearest_trail_node(global_position)
	var dir := _get_director()
	var is_night := dir != null and str(dir.get("phase")) in ["dusk", "night"]
	var pool: Array = NIGHT_DESTINATIONS if is_night else DAY_DESTINATIONS
	var target_id: String = cur_id
	for _i in 10:
		var pick: String = str(pool[_rng.randi() % pool.size()])
		if pick != cur_id:
			target_id = pick
			break
	var route := _shortest_trail_path(cur_id, target_id)
	_waypoints.clear()
	for i in route.size():
		var node_id := route[i]
		var pt: Vector3 = TRAIL_NODES[node_id]
		if i == 0 and distance_to(pt) < 4.5 and route.size() > 1:
			continue
		pt.y = _ground_y(pt.x, pt.z)
		_waypoints.append(pt)
	# No destino final (se não for ponte), dá um passo suave fora do eixo central da estrada.
	if not is_night and not target_id.begins_with("b"):
		var anchor: Vector3 = TRAIL_NODES[target_id]
		for _try in 8:
			var cand := anchor + Vector3(_rng.randf_range(-5.0, 5.0), 0.0, _rng.randf_range(-5.0, 5.0))
			if _is_valid_point(cand):
				cand.y = _ground_y(cand.x, cand.z)
				_waypoints.append(cand)
				break
	_last_node = target_id


func _is_valid_point(p: Vector3) -> bool:
	if not Data.in_world(Vector2(p.x, p.z), 18.0):
		return false
	# Nunca sorteia pontos na costa sul, mar ou Ilha dos Náufragos
	if p.z > WorldTerrain.coast_z(p.x) - 10.0:
		return false
	# Evita qualquer corpo d'água (rio, lagoa, lago do moinho, ravina)
	if not is_nan(WorldTerrain.water_surface_at(p)):
		return false
	# Evita leito e margens imediatas do rio (x = -45)
	if absf(p.x + 45.0) < 9.5:
		return false
	# Evita a lagoa (105, 52)
	if Vector2(p.x - 105.0, p.z - 52.0).length() < 17.5:
		return false
	# Evita cavernas subterrâneas
	if not CaveMaps.cave_at(p).is_empty():
		return false
	# Evita a fogueira central e as casas da vila
	if Vector2(p.x - Data.HEARTH_POS.x, p.z - Data.HEARTH_POS.z).length() < 6.0:
		return false
	if Vector2(p.x - Data.VILLAGE_CENTER.x, p.z - Data.VILLAGE_CENTER.z).length() < 34.0:
		for h: Array in Village.HOUSES:
			var at: Vector3 = Data.VILLAGE_CENTER + (h[0] as Vector3)
			var r := maxf(float(h[1]), float(h[2])) * Village.CELL * 0.65 + 2.5
			if Vector2(p.x - at.x, p.z - at.z).length() < r:
				return false
	# Evita água e encostas íngremes
	var h0 := WorldTerrain.height_at(p.x, p.z)
	if h0 < 0.02 or h0 > 12.0:
		return false
	var hx := absf(WorldTerrain.height_at(p.x + 2.0, p.z) - WorldTerrain.height_at(p.x - 2.0, p.z))
	var hz := absf(WorldTerrain.height_at(p.x, p.z + 2.0) - WorldTerrain.height_at(p.x, p.z - 2.0))
	if maxf(hx, hz) > 1.7:
		return false
	return true


func _ground_y(x: float, z: float) -> float:
	var y := WorldTerrain.height_at(x, z)
	# Em cima das pontes de madeira, mantém a altura do tablado apenas dentro dos parapeitos.
	if absf(x + 45.0) <= 5.8:
		for bz: float in BRIDGE_ZS:
			if absf(z - bz) <= 1.65:
				return maxf(y, 0.08)
	return y


func _lines() -> Array:
	return LINES


## O elfo do mapa em que o jogador está (cada mapa tem o seu, region_elf.gd).
static func nearest(tree: SceneTree, at: Vector3) -> Node3D:
	var best: Node3D = null
	for elf: Node3D in tree.get_nodes_in_group("traveling_elf"):
		if WorldTerrain.realm(elf.global_position) == WorldTerrain.realm(at) and \
				(best == null or at.distance_squared_to(elf.global_position) < at.distance_squared_to(best.global_position)):
			best = elf
	return best


func _say() -> void:
	_talk_cooldown = 20.0
	var scene := get_tree().current_scene
	if scene != null:
		var line := str(_lines()[_rng.randi() % _lines().size()]).get_slice(" / ", 0)
		Fx.floating_text(scene, global_position + Vector3(0, 2.45, 0), line, Color("#d4ffea"), 26)


func _nearest_player(radius: float) -> Node3D:
	var best: Node3D = null
	var best_d := radius
	for p: Node in get_tree().get_nodes_in_group("players"):
		if p is Node3D:
			var d := distance_to((p as Node3D).global_position)
			if d < best_d:
				best_d = d
				best = p as Node3D
	return best


func _get_director() -> Node:
	if _director == null or not is_instance_valid(_director):
		_director = get_tree().get_first_node_in_group("director")
	return _director


func _night() -> float:
	if _day_night == null:
		var scene := get_tree().current_scene
		_day_night = scene.get_node_or_null("DayNight") if scene != null else null
	if _day_night != null and _day_night.has_method("night_amount"):
		return float(_day_night.call("night_amount"))
	return _night_amount


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync_state(pos: Vector3, yaw: float, moving: bool) -> void:
	_net_pos = pos
	_net_yaw = yaw
	_net_moving = moving

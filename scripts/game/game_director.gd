extends Node3D
## Runs the survival loop on the host: day/night clock, shared stash, camp
## structures, objectives, night waves, player attacks and specials. Clients
## receive the state through RPCs and only draw it.

const GameData = preload("res://scripts/game/game_data.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const Telegraph = preload("res://scripts/combat/telegraph.gd")
const BuildSite = preload("res://scripts/world/build_site.gd")
const Rift = preload("res://scripts/world/rift.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const WorldSave = preload("res://scripts/game/world_save.gd")
const ENEMY_SCENE: PackedScene = preload("res://scenes/enemies/enemy.tscn")

signal state_changed
signal event_raised(kind: String, text: String)

@export_group("Clock / Relógio (segundos)")
@export var expedition := true
@export var first_day_length := 200.0
@export var day_length := 150.0
@export var dusk_length := 14.0
@export var night_length := 80.0
@export var night_growth := 10.0
@export var dawn_length := 8.0
@export_group("Balance / Equilíbrio")
@export var hearth_base_health := 220.0
@export var hearth_regen_wood := 30.0
@export var wave_spread := 0.6

var day := 1
var phase := "lobby"
var phase_time := 0.0
var phase_length := 1.0
var running := false
var stash := {"wood": 0, "stone": 0, "essence": 0}
var collected := {"wood": 0, "stone": 0, "essence": 0}
var structures := {}
var hearth_hp := 220.0
var hearth_max := 220.0
var boss_defeated := false
## Crafted gear per peer id: {peer_id: [recipe ids]}. Host-owned, synced.
var gear := {}
var raid_target := ""
var _raid_origin := Vector3.ZERO
var save_path := "user://ecos_world.save"

var _sites := {}
var _rifts: Array[Node3D] = []
var _spawn_queue: Array = []
var _enemy_counter := 0
var _dirty := false
var _world_time := 0.0
var _sync_timer := 0.0
var _clock_timer := 0.0
var _tower_timers := {}
var _structure_counter := 0
var _pending_hits: Array = []
var _traps := {}
var _trap_visuals := {}
var _trap_counter := 0
var _groves: Array = []
var _day_raid_done := false
var _done_objectives := {}
var _fx_root: Node3D
var _wild_spawned := {}
var _wild_timer := 0.0
var _characters := {}
var _pending_world := {}
var _player_keys := {}

@onready var _enemies_root: Node3D = $Enemies
@onready var _enemy_spawner: MultiplayerSpawner = $EnemySpawner
@onready var _sites_root: Node3D = $CampStructures
@onready var _campfire: Node = get_node_or_null("../StarterClearing/Camp/Fire")


func _enter_tree() -> void:
	add_to_group("director")


func _ready() -> void:
	_fx_root = self
	_enemy_spawner.spawn_function = _spawn_enemy
	for i in GameData.RIFTS.size():
		var rift: Node3D = Rift.new()
		rift.name = "Rift%d" % i
		rift.position = GameData.RIFTS[i]
		add_child(rift)
		_rifts.append(rift)
	_reset_state()
	NetworkManager.session_started.connect(_on_session_started)
	NetworkManager.session_ended.connect(_on_session_ended)
	NetworkManager.player_joined.connect(_on_player_joined)
	NetworkManager.player_left.connect(_on_player_left)


# --- Session lifecycle ------------------------------------------------------------

func _on_session_started(is_host: bool) -> void:
	if is_host:
		_reset_state()
		running = true
		var snapshot := _pending_world
		_pending_world = {}
		if not snapshot.is_empty():
			day = maxi(1, int(snapshot.get("day", 1)))
		_enter_phase("day")
		if not snapshot.is_empty():
			_restore_world(snapshot)


func _on_session_ended(_reason: String) -> void:
	_reset_state()
	for enemy in _enemies_root.get_children():
		enemy.queue_free()
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		node.call("apply_state", [node.get("max_hits"), false])
	for rift: Node in _rifts:
		rift.call("set_open", false)
	_apply_state_visuals()
	state_changed.emit()


func _on_player_joined(peer_id: int, info: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var key := _character_key(peer_id, info)
	if not key in _player_keys.values():
		_player_keys[peer_id] = key
		var record: Dictionary = _characters.get(key, {})
		gear[peer_id] = record.get("gear", []).duplicate()
	_dirty = true
	if peer_id == 1:
		return
	_sync_state.rpc_id(peer_id, _state_dict())
	_sync_resources.rpc_id(peer_id, _resource_states())
	_rpc_rifts.rpc_id(peer_id, (not expedition or not raid_target.is_empty()) and phase in ["dusk", "night"])
	for trap_id in _traps:
		_fx_trap.rpc_id(peer_id, trap_id, _traps[trap_id]["pos"], true)


func _reset_state() -> void:
	day = 1
	phase = "lobby"
	phase_time = 0.0
	phase_length = 1.0
	_world_time = 0.0
	running = false
	stash = {}
	for resource: String in GameData.RESOURCES:
		stash[resource] = 0
	collected = stash.duplicate()
	structures = {"hearth": {"kind": "hearth", "pos": GameData.HEARTH_POS, "yaw": 0.0, "built": false, "hp": 0.0}}
	_structure_counter = 0
	_tower_timers.clear()
	hearth_max = hearth_base_health
	hearth_hp = hearth_max
	boss_defeated = false
	gear = {}
	_characters.clear()
	_player_keys.clear()
	raid_target = ""
	_raid_origin = Vector3.ZERO
	_wild_spawned.clear()
	_spawn_queue.clear()
	_pending_hits.clear()
	_groves.clear()
	for id in _trap_visuals:
		if is_instance_valid(_trap_visuals[id]):
			_trap_visuals[id].queue_free()
	_traps.clear()
	_trap_visuals.clear()
	_done_objectives.clear()
	_apply_state_visuals()


func _on_player_left(peer_id: int) -> void:
	if multiplayer.is_server():
		_record_character(peer_id)
		_player_keys.erase(peer_id)
		gear.erase(peer_id)
		_dirty = true


func _character_key(peer_id: int, info: Dictionary) -> String:
	var profile: Dictionary = info.get("character", {})
	return JSON.stringify(["host" if peer_id == 1 else "guest", str(info.get("name", "")).to_lower(), profile.get("race"), profile.get("class")])


func _record_character(peer_id: int) -> void:
	var player := player_for_peer(peer_id)
	if not _player_keys.has(peer_id) or player == null:
		return
	var resume_position := player.global_position
	if not player.call("is_alive"):
		resume_position = respawn_point(resume_position) + Vector3.UP * 0.1
	_characters[_player_keys[peer_id]] = {"gear": gear.get(peer_id, []).duplicate(), "pos": resume_position}


func saved_position(peer_id: int, fallback: Vector3) -> Vector3:
	var key: String = _player_keys.get(peer_id, "")
	var p: Variant = _characters.get(key, {}).get("pos", fallback)
	if p is Vector3 and p.is_finite() and absf(p.x) < 69.0 and absf(p.z) < 69.0:
		return Vector3(p.x, 0.1, p.z)
	return fallback


func has_saved_world() -> bool:
	return not WorldSave.read(save_path).is_empty()


func prepare_saved_world() -> bool:
	_pending_world = WorldSave.read(save_path)
	return not _pending_world.is_empty()


func cancel_saved_world() -> void:
	_pending_world = {}


func saved_host_info() -> Dictionary:
	return _pending_world.get("host", {})


func save_world() -> Error:
	if not running or not multiplayer.is_server():
		return ERR_UNAUTHORIZED
	for peer_id: int in _player_keys:
		_record_character(peer_id)
	return WorldSave.write(save_path, {
		"version": WorldSave.VERSION, "day": day + (0 if phase == "day" else 1),
		"time": phase_time if phase == "day" else 0.0, "stash": stash, "collected": collected,
		"structures": structures, "structure_counter": _structure_counter, "resources": _resource_states(),
		"hearth_hp": hearth_hp, "hearth_max": hearth_max, "boss_defeated": boss_defeated, "characters": _characters,
		"host": NetworkManager.get_player_info(1),
	})


func _restore_world(snapshot: Dictionary) -> void:
	stash.merge(snapshot["stash"], true)
	collected.merge(snapshot["collected"], true)
	structures.merge(snapshot["structures"], true)
	_structure_counter = int(snapshot.get("structure_counter", 0))
	hearth_max = maxf(1.0, float(snapshot.get("hearth_max", hearth_max)))
	hearth_hp = clampf(float(snapshot.get("hearth_hp", hearth_hp)), 0.0, hearth_max)
	boss_defeated = bool(snapshot.get("boss_defeated", false))
	_characters = snapshot["characters"]
	phase_time = clampf(float(snapshot.get("time", 0.0)), 0.0, phase_length - 0.1)
	_sync_resources(snapshot["resources"])
	_apply_state_visuals()
	_dirty = true


func _resource_states() -> Dictionary:
	var resources := {}
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		resources[node.call("state_key")] = node.call("state")
	return resources


# --- Clock ----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not running:
		return
	phase_time += delta
	_world_time += delta
	if not multiplayer.is_server():
		return

	match phase:
		"day":
			if not expedition and day >= 2 and not _day_raid_done and phase_time > phase_length * 0.45:
				_day_raid_done = true
				_queue_spawn("wolf", 0.0, 1)
				_queue_spawn("wolf", 1.0, 1)
				_rpc_event.rpc("warning", "Lobos rondam o acampamento! / Wolves are prowling!")
			if phase_time >= phase_length:
				_enter_phase("dusk")
		"dusk":
			if phase_time >= phase_length:
				_enter_phase("night")
		"night":
			if phase_time >= phase_length:
				_enter_phase("dawn")
		"dawn":
			if phase_time >= phase_length:
				day += 1
				_enter_phase("day")

	_process_spawns()
	if expedition:
		_wild_timer -= delta
		if _wild_timer <= 0.0:
			_wild_timer = 1.0
			_process_wildlife()
	_process_pending_hits()
	_process_traps()
	_process_groves(delta)
	_process_tower(delta)
	_check_objectives()

	_clock_timer -= delta
	if _clock_timer <= 0.0:
		_clock_timer = 1.0
		_sync_clock.rpc(phase, phase_time, phase_length, day)
	_sync_timer -= delta
	if _dirty and _sync_timer <= 0.0:
		_dirty = false
		_sync_timer = 0.15
		_sync_state.rpc(_state_dict())


func _enter_phase(next: String) -> void:
	phase = next
	phase_time = 0.0
	match next:
		"day":
			phase_length = first_day_length if day == 1 else day_length
			if expedition:
				phase_length *= 2.0
			collected = {"wood": 0, "stone": 0, "essence": 0}
			if not expedition:
				boss_defeated = false
			_day_raid_done = false
			_wild_spawned.clear()
			_done_objectives.clear()
			for node in get_tree().get_nodes_in_group("resource_nodes"):
				node.call("regrow")
			var plan := GameData.day_plan(day)
			_rpc_event.rpc("day", str(plan["title"]))
		"dusk":
			phase_length = dusk_length
			var raiding := not expedition or not raid_target.is_empty()
			_rpc_rifts.rpc(raiding)
			_rpc_event.rpc("dusk", "As fendas se abrem... / The rifts open..." if raiding else "O sol está baixando / The sun is setting")
		"night":
			phase_length = night_length if expedition else night_length + night_growth * (day - 1)
			var raiding := not expedition or not raid_target.is_empty()
			if raiding:
				_build_wave()
			_rpc_event.rpc("night", "Defendam o acampamento! / Defend the camp!" if raiding else "A noite traz criaturas / Creatures roam at night")
		"dawn":
			phase_length = dawn_length
			raid_target = ""
			_spawn_queue.clear()
			for enemy in _enemies_root.get_children():
				_fx_burst.rpc((enemy as Node3D).global_position + Vector3(0, 0.6, 0), Color(1.0, 0.85, 0.5), 16, 3.0)
				enemy.queue_free()
			_rpc_rifts.rpc(false)
			_rpc_event.rpc("dawn", "Amanheceu! Vocês sobreviveram à noite %d. / Dawn! You survived night %d." % [day, day])
	_dirty = true
	_sync_clock.rpc(phase, phase_time, phase_length, day)


## Seconds left in the current phase (all peers).
func time_left() -> float:
	return maxf(phase_length - phase_time, 0.0)


## 0..1 position in the full 24 h cycle, for lighting. 0.25 sunrise, 0.75 sunset.
func cycle() -> float:
	var t := clampf(phase_time / maxf(phase_length, 0.01), 0.0, 1.0)
	match phase:
		"day":
			return lerpf(0.27, 0.70, t)
		"dusk":
			return lerpf(0.70, 0.80, t)
		"night":
			return lerpf(0.80, 1.18, t)
		"dawn":
			return lerpf(1.18, 1.27, t)
	return 0.45


func is_running() -> bool:
	return running


func can_call_night() -> bool:
	return not expedition and running and phase == "day" and time_left() > 20.0 and _day_tasks_done()


func can_start_raid() -> bool:
	return expedition and running and phase == "day" and time_left() > 20.0


func _day_tasks_done() -> bool:
	for objective: Dictionary in evaluate_objectives():
		if objective["type"] in ["survive", "boss"]:
			continue
		if not objective["done"]:
			return false
	return true


# --- Waves --------------------------------------------------------------------------

func _build_wave() -> void:
	var plan := GameData.day_plan(day)
	var wave: Dictionary = plan["wave"]
	if expedition:
		wave = {"wolf": 3, "goblin": 2, "spider": 1}
		for peer_id: int in gear:
			if armor_tier(peer_id) >= 2:
				wave["troll"] = 1
				break
	var players := maxi(get_tree().get_nodes_in_group("players").size(), 1)
	var scale := 0.75 + 0.25 * players
	var spread_time := phase_length * wave_spread
	var entries: Array = []
	for kind: String in wave:
		var count := int(wave[kind]) if kind == "troll" else maxi(int(round(int(wave[kind]) * scale)), 1)
		for i in count:
			entries.append(kind)
	entries.shuffle()
	for i in entries.size():
		var kind: String = entries[i]
		var at := spread_time * (float(i) / maxf(entries.size(), 1.0))
		if kind == "troll":
			at = phase_length * 0.25
		_queue_spawn(kind, at, i % _rifts.size())


func _queue_spawn(kind: String, delay: float, rift_index: int) -> void:
	_spawn_queue.append({"kind": kind, "time": phase_time + delay, "rift": rift_index})


func _process_spawns() -> void:
	var remaining: Array = []
	for entry: Dictionary in _spawn_queue:
		if phase_time >= float(entry["time"]):
			var rift: Node3D = _rifts[int(entry["rift"]) % _rifts.size()]
			var jitter := Vector3(randf_range(-0.8, 0.8), 0.05, randf_range(-0.8, 0.8))
			_spawn_creature(entry["kind"], rift.global_position + jitter, raid_target)
			if entry["kind"] == "troll":
				_rpc_event.rpc("boss", "O TROLL DAS FENDAS EMERGIU! / THE RIFT TROLL HAS EMERGED!")
		else:
			remaining.append(entry)
	_spawn_queue = remaining


func _process_wildlife() -> void:
	var players := get_tree().get_nodes_in_group("players")
	for i in GameData.WILD_ENCOUNTERS.size():
		var encounter: Dictionary = GameData.WILD_ENCOUNTERS[i]
		if _wild_spawned.has(i) or (encounter["at_night"] and phase != "night") or phase == "dawn":
			continue
		var pos: Vector3 = encounter["pos"]
		for player: Node3D in players:
			if player.call("is_alive") and player.global_position.distance_to(pos) < 18.0:
				_wild_spawned[i] = true
				_spawn_creature(encounter["kind"], pos)
				break


func _spawn_creature(kind: String, pos: Vector3, target := "") -> void:
	_enemy_counter += 1
	_enemy_spawner.spawn({"kind": kind, "pos": pos, "id": _enemy_counter, "target": target})


func _spawn_enemy(data: Variant) -> Node:
	var payload: Dictionary = data
	var enemy := ENEMY_SCENE.instantiate()
	enemy.name = "E%d" % int(payload.get("id", 0))
	enemy.set("kind", str(payload.get("kind", "wolf")))
	enemy.position = payload.get("pos", Vector3.ZERO)
	enemy.set("roam_origin", enemy.position)
	enemy.set("raid_target", str(payload.get("target", "")))
	return enemy


func enemy_killed(enemy: Node3D) -> void:
	var kind: String = enemy.get("kind")
	var data: Dictionary = GameData.ENEMIES.get(kind, {})
	var essence := int(data.get("essence", 1))
	var is_boss: bool = data.get("boss", false)
	_fx_pixel.rpc(enemy.global_position + Vector3(0, 0.75, 0), "boss_death" if is_boss else "enemy_death")
	add_resource("essence", essence, enemy.global_position + Vector3(0, 1.4, 0))
	if kind == "wolf":
		add_resource("hide", 4, enemy.global_position + Vector3(0.5, 1.65, 0))
	if data.get("boss", false):
		boss_defeated = true
		_rpc_event.rpc("victory", "O Troll das Fendas caiu! / The Rift Troll has fallen!")
		_dirty = true


# --- Stash, structures and hearth ------------------------------------------------

func add_resource(res: String, amount: int, at: Vector3) -> void:
	if amount <= 0 or not GameData.RESOURCES.has(res):
		return
	# Essence is carried by the rifts' echo, not in chests: only wood and stone cap out.
	var room := amount if res == "essence" else maxi(stash_cap() - int(stash.get(res, 0)), 0)
	var kept := mini(amount, room)
	stash[res] = int(stash.get(res, 0)) + kept
	collected[res] = int(collected.get(res, 0)) + amount
	if kept < amount:
		_fx_text.rpc(at, "Estoque cheio! Construa um baú", "hurt")
	else:
		_fx_text.rpc(at, "+%d %s" % [kept, str(GameData.RESOURCES[res]["name"]).get_slice(" / ", 0).to_lower()], res)
	_dirty = true


## How much of each resource the group can hold: grows with every chest.
func stash_cap() -> int:
	return GameData.STASH_BASE + GameData.STASH_PER_CHEST * count_built("chest")


func has_gear(peer_id: int, item: String) -> bool:
	return (gear.get(peer_id, []) as Array).has(item)


## Sum of one gear stat for the player (0 or 1.0-style multipliers handled by caller).
func gear_stat(player: Node, stat: String, neutral: float) -> float:
	var peer_id := int(str(player.name))
	var total := neutral
	var armor := armor_tier(peer_id)
	for item: String in gear.get(peer_id, []):
		var recipe: Dictionary = GameData.RECIPES.get(item, {})
		if recipe.has("armor") and int(recipe["armor"]) != armor:
			continue
		if recipe.has(stat):
			total = total * float(recipe[stat]) if neutral == 1.0 else total + float(recipe[stat])
	return total


func armor_tier(peer_id: int) -> int:
	var tier := 0
	for item: String in gear.get(peer_id, []):
		tier = maxi(tier, int(GameData.RECIPES.get(item, {}).get("armor", 0)))
	return tier


func pick_visual_tier(peer_id: int) -> int:
	if has_gear(peer_id, "iron_pick"):
		return 2
	return 1 if has_gear(peer_id, "copper_pick") else 0


func crafted_count() -> int:
	var count := 0
	for peer in gear:
		count += (gear[peer] as Array).size()
	return count


func near_craft_station(pos: Vector3, kind := "") -> bool:
	for id: String in structures:
		var entry: Dictionary = structures[id]
		var station: String = entry["kind"]
		if station in ["workbench", "forge"] and (kind.is_empty() or station == kind) and entry.get("built", false):
			var p: Vector3 = entry["pos"]
			if Vector2(p.x - pos.x, p.z - pos.z).length() <= GameData.CRAFT_REACH:
				return true
	return false


## Why this player cannot craft the item right now, or "" when they can.
func craft_problem(peer_id: int, item: String, pos: Vector3) -> String:
	if not GameData.RECIPES.has(item):
		return "?"
	if has_gear(peer_id, item):
		return "Já fabricado / Already crafted"
	var recipe: Dictionary = GameData.RECIPES[item]
	var station: String = recipe.get("station", "workbench")
	if not near_craft_station(pos, station):
		return "Fique perto de uma forja / Stand by a forge" if station == "forge" else "Fique perto de uma bancada / Stand by a workbench"
	var requirement: String = recipe.get("requires", "")
	if not requirement.is_empty() and not has_gear(peer_id, requirement):
		var label: String = GameData.RECIPES[requirement]["name"]
		return "Requer %s / Requires %s" % [label.get_slice(" / ", 0), label.get_slice(" / ", 1)]
	if not can_afford(recipe["cost"]):
		return "Faltam recursos / Not enough resources"
	return ""


@rpc("any_peer", "call_local", "reliable")
func request_craft(item: String) -> void:
	if not multiplayer.is_server() or not running:
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := player_for_peer(peer)
	if player == null or bool(player.get("downed")) or not craft_problem(peer, item, player.global_position).is_empty():
		return
	var recipe: Dictionary = GameData.RECIPES[item]
	_pay(recipe["cost"])
	var owned: Array = (gear.get(peer, []) as Array).duplicate()
	owned.append(item)
	gear[peer] = owned
	_fx_pixel.rpc(player.global_position + Vector3(0, 1.1, 0), "build")
	_rpc_event.rpc("craft", "%s fabricou %s / crafted" % [str(player.get("display_name")), str(recipe["name"]).split(" / ")[0]])
	_dirty = true


func can_afford(cost: Dictionary) -> bool:
	for res: String in cost:
		if int(stash.get(res, 0)) < int(cost[res]):
			return false
	return true


func _pay(cost: Dictionary) -> void:
	for res: String in cost:
		stash[res] = int(stash.get(res, 0)) - int(cost[res])


func harvest_bonus(player: Node, res: String) -> int:
	var perks := GameData.race_perks(str(player.get("race_id")))
	if not (res in ["wood", "stone", "copper", "iron", "crystal"]):
		return 0
	var stat := "wood_bonus" if res == "wood" else "stone_bonus" if res == "stone" else "ore_bonus"
	return int(perks.get(stat, 0)) + int(gear_stat(player, stat, 0.0))


func player_for_peer(peer_id: int) -> Node3D:
	for player: Node in get_tree().get_nodes_in_group("players"):
		if player.name == str(peer_id):
			return player
	return null


# --- Free building (B) ---------------------------------------------------------------

## Why a structure cannot go here, or "" when it can. Shared by the host (to
## validate) and every client (to tint the build-mode projection).
func placement_problem(kind: String, pos: Vector3, yaw: float, builder: Vector3) -> String:
	if not running:
		return "Sem partida / No session"
	if not GameData.BUILDABLES.has(kind):
		return "?"
	if not pos.is_finite() or not is_finite(yaw):
		return "Posição inválida / Invalid position"
	var flat := Vector3(pos.x, 0.0, pos.z)
	if Vector2(flat.x - builder.x, flat.z - builder.z).length() > GameData.BUILD_REACH:
		return "Longe demais / Too far"
	if absf(flat.x) > GameData.BUILD_AREA or absf(flat.z) > GameData.BUILD_AREA:
		return "Fora da região / Outside the region"
	var data: Dictionary = GameData.BUILDABLES[kind]
	var footprint: Vector2 = data["footprint"]
	if expedition and kind != "torch" and Rect2(29, -50, 21, 25).has_point(Vector2(flat.x, flat.z)):
		return "A rocha bloqueia a construção / Rock blocks construction"
	if kind == "beacon" and (not expedition or absf(flat.x) > 54.0 or absf(flat.z) > 54.0 or (flat.x > -55.0 and flat.x < -36.0) or Rect2(20, -55, 34, 37).has_point(Vector2(flat.x, flat.z))):
		return "O farol precisa de espaço aberto / The beacon needs open space"
	# Clearance measured from the whole footprint, not just its centre.
	if _footprint_distance(GameData.HEARTH_POS, flat, yaw, footprint) < 1.8:
		return "Perto demais da fogueira / Too close to the fire"
	if not expedition or not raid_target.is_empty():
		for rift: Node3D in _rifts:
			if _footprint_distance(rift.position, flat, yaw, footprint) < 2.0:
				return "Perto de uma fenda / Too close to a rift"
	var box := BoxShape3D.new()
	# Slightly smaller than the footprint so palisades can touch end to end.
	box.size = Vector3(maxf(footprint.x - 0.15, 0.2), 1.2, maxf(footprint.y - 0.1, 0.2))
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), flat + Vector3(0, 0.75, 0))
	query.collision_mask = 1 | 2 # world + players: never wall someone in
	query.collide_with_areas = false
	if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		return "Algo está no caminho / Something is in the way"
	return ""


## Ground distance from a point to a rotated footprint rectangle.
func _footprint_distance(point: Vector3, center: Vector3, yaw: float, footprint: Vector2) -> float:
	var local := Basis(Vector3.UP, deg_to_rad(yaw)).inverse() * (Vector3(point.x, 0, point.z) - center)
	var dx := maxf(absf(local.x) - footprint.x * 0.5, 0.0)
	var dz := maxf(absf(local.z) - footprint.y * 0.5, 0.0)
	return Vector2(dx, dz).length()


@rpc("any_peer", "call_local", "reliable")
func request_place(kind: String, pos: Vector3, yaw: float) -> void:
	if not multiplayer.is_server():
		return
	var player := player_for_peer(multiplayer.get_remote_sender_id())
	if player == null or bool(player.get("downed")):
		return
	if not placement_problem(kind, pos, yaw, player.global_position).is_empty():
		return
	var data: Dictionary = GameData.BUILDABLES[kind]
	if not can_afford(data["cost"]):
		return
	_pay(data["cost"])
	_structure_counter += 1
	var id := "%s_%d" % [kind, _structure_counter]
	structures[id] = {"kind": kind, "pos": Vector3(pos.x, 0.0, pos.z), "yaw": fposmod(yaw, 360.0), "built": true, "hp": float(data["health"])}
	_rpc_event.rpc("built", "%s erguida! / raised!" % str(data["name"]).split(" / ")[0])
	_dirty = true
	_apply_state_visuals()


func count_built(kind: String) -> int:
	var count := 0
	for id: String in structures:
		if str(structures[id].get("kind", "")) == kind and bool(structures[id].get("built", false)):
			count += 1
	return count


## Where a downed player comes back: the nearest tent, else the hearth.
func respawn_point(from: Vector3) -> Vector3:
	var best := GameData.HEARTH_POS
	var best_dist := INF
	for id: String in structures:
		var entry: Dictionary = structures[id]
		if entry.get("kind") in ["tent", "cabin"] and entry.get("built", false):
			var dist := from.distance_to(entry["pos"])
			if dist < best_dist:
				best_dist = dist
				var exit_offset := 2.35 if entry["kind"] == "cabin" else 1.9
				best = Vector3(entry["pos"]) + Basis(Vector3.UP, deg_to_rad(float(entry["yaw"]))) * Vector3(0, 0, exit_offset)
	return best


func shelter_healing(pos: Vector3) -> float:
	for state: Dictionary in structures.values():
		if state["kind"] == "cabin" and state["built"]:
			var local := Basis(Vector3.UP, deg_to_rad(float(state["yaw"]))).inverse() * (pos - Vector3(state["pos"]))
			if absf(local.x) < 1.75 and absf(local.z) < 1.55:
				return 3.0
	var fire := pos - GameData.HEARTH_POS
	fire.y = 0.0
	if fire.length() <= 3.6:
		return 4.0 if structures["hearth"]["built"] else 2.0
	return 0.0


func handle_site_request(id: String, action: String, sender: int) -> void:
	if not running or not _sites.has(id) or not structures.has(id):
		return
	var site: Node = _sites[id]
	var data: Dictionary = site.get("data")
	var player := player_for_peer(sender)
	if player == null or not player.call("is_alive") or float(site.call("distance_to", player.global_position)) > float(site.call("interaction_radius")) + 1.2:
		return
	var state: Dictionary = structures[id]
	match action:
		"build":
			if state["built"] or not can_afford(data["cost"]):
				return
			_pay(data["cost"])
			state["built"] = true
			state["hp"] = float(data.get("health", 100.0))
			if id == "hearth":
				hearth_max = float(data["health"])
				hearth_hp = minf(hearth_hp + (hearth_max - hearth_base_health), hearth_max)
			_rpc_event.rpc("built", "%s construída! / built!" % str(data["name"]).split(" / ")[0])
		"repair":
			if not can_afford({"wood": 1}):
				return
			if id == "hearth":
				if hearth_hp >= hearth_max:
					return
				hearth_hp = minf(hearth_hp + hearth_regen_wood, hearth_max)
			else:
				if not state["built"] or state["hp"] >= float(data["health"]):
					return
				# Guardians mend more per swing.
				var mend := 60.0 if str(player.get("class_id")) == "guardian" else 40.0
				state["hp"] = minf(float(state["hp"]) + mend, float(data["health"]))
			_pay({"wood": 1})
			_fx_text.rpc((site as Node3D).global_position + Vector3(0, 1.8, 0), "+reparo", "heal")
		"call_night":
			if id == "hearth" and can_call_night():
				_rpc_event.rpc("warning", "O grupo chamou a noite! / The group calls the night!")
				_enter_phase("dusk")
			elif state["kind"] == "beacon" and state["built"] and can_start_raid():
				raid_target = id
				_raid_origin = state["pos"]
				_update_rift_positions()
				_sync_state.rpc(_state_dict())
				_enter_phase("dusk")
		"door":
			if state["kind"] != "cabin" or not state["built"] or not site.call("by_door", player.global_position):
				return
			var closed := bool(state.get("door_closed", false))
			if not closed and not site.call("door_is_clear"):
				return
			state["door_closed"] = not closed
	structures[id] = state
	_dirty = true


## Built structures the creatures can attack: walls as segments, others as points.
func structure_targets() -> Array:
	var out: Array = []
	for id: String in structures:
		if id == "hearth" or not structures[id]["built"] or not _sites.has(id):
			continue
		var site: Node = _sites[id]
		if structures[id]["kind"] == "wall":
			var seg: Array = site.call("segment")
			out.append({"id": id, "a": seg[0], "b": seg[1]})
		else:
			var p: Vector3 = (site as Node3D).global_position
			p.y = 0.0
			out.append({"id": id, "a": p, "b": p})
	return out


func damage_structure(id: String, amount: float) -> void:
	if not structures.has(id) or not structures[id]["built"] or not _sites.has(id):
		return
	var state: Dictionary = structures[id]
	state["hp"] = float(state["hp"]) - amount
	var site: Node3D = _sites[id]
	_fx_text.rpc(site.global_position + Vector3(0, 2.0, 0), str(int(amount)), "hurt")
	if state["hp"] <= 0.0:
		# Destroyed structures leave the map; the spot is free to build again.
		_fx_burst.rpc(site.global_position + Vector3(0, 0.8, 0), Color(0.55, 0.4, 0.28), 30, 4.0)
		_rpc_event.rpc("warning", "%s foi destruída! / was destroyed!" % str(site.get("data")["name"]).split(" / ")[0])
		structures.erase(id)
		_apply_state_visuals()
	else:
		structures[id] = state
	_dirty = true


func damage_hearth(amount: float) -> void:
	if not running:
		return
	hearth_hp = maxf(0.0, hearth_hp - amount)
	_fx_text.rpc(GameData.HEARTH_POS + Vector3(0, 1.6, 0), str(int(amount)), "hurt")
	_dirty = true
	if hearth_hp <= 0.0:
		# Rift backlash: the night ends, but the group loses half the stash.
		for res: String in stash:
			stash[res] = int(stash[res]) / 2
		hearth_hp = hearth_max * 0.5
		_rpc_event.rpc("hearth_out", "O FOGO SE APAGOU! Metade dos recursos se perdeu. / THE FIRE WENT OUT! Half the stash is lost.")
		_enter_phase("dawn")


func hearth_needs_repair() -> bool:
	return hearth_hp < hearth_max - 1.0


# --- Player attacks and specials (server) ---------------------------------------------

func get_enemies() -> Array:
	var out: Array = []
	for enemy in _enemies_root.get_children():
		if enemy.call("is_alive"):
			out.append(enemy)
	return out


func resolve_attack(player: Node3D, step_index: int, origin: Vector3, aim: Vector3) -> void:
	if not running:
		return
	var kit := GameData.class_kit(str(player.get("class_id")))
	var perks := GameData.race_perks(str(player.get("race_id")))
	var basic: Dictionary = kit["basic"]
	var steps: Array = basic["steps"]
	var step: Dictionary = steps[clampi(step_index, 0, steps.size() - 1)]
	var damage := float(step["damage"]) * float(perks.get("damage_mult", 1.0)) * gear_stat(player, "damage_mult", 1.0)
	aim.y = 0.0
	aim = aim.normalized() if aim.length_squared() > 0.0001 else Vector3.FORWARD
	if basic["type"] == "melee":
		var reach := float(basic["range"])
		var half_arc := float(basic["arc"]) * 0.5
		if step_index % 3 == 2:
			half_arc = 180.0 # the finisher spins
		var yaw := atan2(-aim.x, -aim.z)
		_fx_slash.rpc(origin, yaw, reach, step_index % 2 == 1)
		for enemy: Node3D in get_enemies():
			var rel := enemy.global_position - origin
			rel.y = 0.0
			var dist := rel.length() - float(enemy.get("radius"))
			if dist > reach:
				continue
			if dist > 0.4 and rad_to_deg(aim.angle_to(rel)) > half_arc:
				continue
			var knock := rel.normalized() * float(step.get("knockback", 1.2)) * 3.0
			_hit_enemy(enemy, damage, player, knock, step_index % 3 == 2)
		return
	var count := int(step.get("count", 1))
	var spread := float(step.get("spread", 0.0))
	var speed := float(step.get("speed", 15.0))
	var reach := float(basic["range"])
	for i in count:
		var dir := aim
		if count > 1:
			dir = aim.rotated(Vector3.UP, deg_to_rad(spread) * (float(i) / (count - 1) - 0.5))
		var hit := _cast_ray(origin, dir, reach)
		var travel := reach
		if hit != null:
			var rel: Vector3 = hit.global_position - origin
			rel.y = 0.0
			travel = maxf(rel.length() - float(hit.get("radius")) * 0.5, 0.3)
			var proj_kind := str(step.get("projectile", "arrow"))
			_pending_hits.append({
				"time": _world_time + travel / speed, "enemy": hit, "damage": damage, "player": player,
				"splash": float(step.get("splash", 0.0)), "heal": float(step.get("heal_on_hit", 0.0)),
				"knock": dir * 2.0, "projectile": proj_kind,
			})
		_fx_projectile.rpc(str(step.get("projectile", "arrow")), origin + Vector3(0, 1.1, 0), dir, speed, travel)


func _cast_ray(origin: Vector3, dir: Vector3, reach: float) -> Node3D:
	var best: Node3D = null
	var best_t := reach
	for enemy: Node3D in get_enemies():
		var rel := enemy.global_position - origin
		rel.y = 0.0
		var t := rel.dot(dir)
		if t < 0.0 or t > best_t + float(enemy.get("radius")):
			continue
		var perp := (rel - dir * t).length()
		if perp <= float(enemy.get("radius")) + 0.3:
			best = enemy
			best_t = t
	return best


func _process_pending_hits() -> void:
	var remaining: Array = []
	for hit: Dictionary in _pending_hits:
		if _world_time < float(hit["time"]):
			remaining.append(hit)
			continue
		# Check before the typed assignment: the target may have been freed
		# (killed or burned at dawn) while the projectile was in the air.
		if not is_instance_valid(hit["enemy"]):
			continue
		var enemy: Node3D = hit["enemy"]
		if not enemy.call("is_alive"):
			continue
		var at := enemy.global_position
		var player: Node3D = hit["player"] if is_instance_valid(hit["player"]) else null
		var proj_kind := str(hit.get("projectile", ""))
		var fx_kind := "spell_hit" if proj_kind in ["bolt", "orb"] else "thorn_hit" if proj_kind == "thorn" else "arrow_hit" if proj_kind in ["arrow", "tower_arrow"] else ""
		_hit_enemy(enemy, float(hit["damage"]), player, hit["knock"], false, fx_kind)
		var splash := float(hit["splash"])
		if splash > 0.0:
			_fx_ring.rpc(at, splash, Color(0.8, 0.6, 1.0, 0.9))
			_fx_pixel.rpc(at + Vector3(0, 0.5, 0), "spell_hit")
			for other: Node3D in get_enemies():
				if other != enemy and other.global_position.distance_to(at) <= splash:
					_hit_enemy(other, float(hit["damage"]) * 0.6, player, Vector3.ZERO, false, "spell_hit")
		if float(hit["heal"]) > 0.0 and player != null:
			player.call("heal_from_server", float(hit["heal"]))
	_pending_hits = remaining


func _hit_enemy(enemy: Node3D, damage: float, player: Node3D, knock: Vector3, big := false, fx_kind := "") -> void:
	var at := enemy.global_position + Vector3(0, 1.2, 0)
	_fx_text.rpc(at, str(int(round(damage))), "damage")
	_fx_hit.rpc(at - Vector3(0, 0.55, 0), big, player.get_path() if is_instance_valid(player) else NodePath(), fx_kind)
	enemy.call("take_damage", damage, player, knock)


func resolve_special(player: Node3D, origin: Vector3, aim: Vector3) -> void:
	if not running:
		return
	var kit := GameData.class_kit(str(player.get("class_id")))
	var special: Dictionary = kit["special"]
	var perks := GameData.race_perks(str(player.get("race_id")))
	var mult := float(perks.get("damage_mult", 1.0)) * gear_stat(player, "damage_mult", 1.0)
	aim.y = 0.0
	aim = aim.normalized() if aim.length_squared() > 0.0001 else Vector3.FORWARD
	match str(special["id"]):
		"war_cry":
			var radius := float(special["radius"])
			_fx_ring.rpc(origin, radius, Color(1.0, 0.8, 0.35, 0.9))
			for enemy: Node3D in get_enemies():
				if enemy.global_position.distance_to(origin) <= radius:
					enemy.call("apply_taunt", player, float(special["taunt"]))
					_hit_enemy(enemy, float(special["damage"]) * mult, player, Vector3.ZERO)
			player.call("buff_from_server", "guard", float(special["guard"]))
		"frost_nova":
			var radius := float(special["radius"])
			_fx_ring.rpc(origin, radius, Color(0.55, 0.9, 1.0, 0.95))
			_fx_burst.rpc(origin + Vector3(0, 0.4, 0), Color(0.7, 0.95, 1.0), 36, 6.0)
			for enemy: Node3D in get_enemies():
				if enemy.global_position.distance_to(origin) <= radius + float(enemy.get("radius")):
					enemy.call("apply_slow", float(special["slow"]))
					_hit_enemy(enemy, float(special["damage"]) * mult, player, (enemy.global_position - origin).normalized() * 4.0)
		"snare_trap":
			_trap_counter += 1
			var pos := origin + aim * 2.2
			pos.y = 0.0
			var trap := {"pos": pos, "radius": float(special["radius"]), "damage": float(special["damage"]) * mult,
				"root": float(special["root"]), "until": _world_time + float(special["lifetime"]), "player": player}
			_traps[_trap_counter] = trap
			_fx_trap.rpc(_trap_counter, pos, true)
		"grove":
			var duration := float(special["duration"])
			_groves.append({"pos": origin, "radius": float(special["radius"]), "hps": float(special["heal_per_second"]),
				"until": _world_time + duration, "tick": 0.0})
			_fx_grove.rpc(origin, float(special["radius"]), duration)


func _process_traps() -> void:
	for id in _traps.keys():
		var trap: Dictionary = _traps[id]
		var triggered := false
		for enemy: Node3D in get_enemies():
			if enemy.global_position.distance_to(trap["pos"]) <= float(trap["radius"]):
				triggered = true
				break
		if triggered:
			_fx_ring.rpc(trap["pos"], float(trap["radius"]) + 0.6, Color(0.9, 0.75, 0.4, 0.9))
			_fx_pixel.rpc(trap["pos"] + Vector3(0, 0.35, 0), "trap_snap")
			var owner_player: Node3D = trap["player"] if is_instance_valid(trap["player"]) else null
			for enemy: Node3D in get_enemies():
				if enemy.global_position.distance_to(trap["pos"]) <= float(trap["radius"]) + 0.8:
					enemy.call("apply_root", float(trap["root"]))
					_hit_enemy(enemy, float(trap["damage"]), owner_player, Vector3.ZERO)
		if triggered or _world_time >= float(trap["until"]):
			_traps.erase(id)
			_fx_trap.rpc(id, trap["pos"], false)


func _process_groves(delta: float) -> void:
	var remaining: Array = []
	for grove: Dictionary in _groves:
		grove["tick"] = float(grove["tick"]) - delta
		if grove["tick"] <= 0.0:
			grove["tick"] = 0.5
			for player: Node3D in get_tree().get_nodes_in_group("players"):
				if player.call("is_alive") and player.global_position.distance_to(grove["pos"]) <= float(grove["radius"]):
					player.call("heal_from_server", float(grove["hps"]) * 0.5)
		if _world_time < float(grove["until"]):
			remaining.append(grove)
	_groves = remaining


func _process_tower(delta: float) -> void:
	for id: String in structures:
		if structures[id].get("kind") == "tower" and structures[id].get("built", false) and _sites.has(id):
			_tower_shot(id, delta)


func _tower_shot(id: String, delta: float) -> void:
	var data: Dictionary = GameData.BUILDABLES["tower"]
	_tower_timers[id] = float(_tower_timers.get(id, 0.0)) - delta
	if _tower_timers[id] > 0.0:
		return
	var tower: Node3D = _sites[id]
	var best: Node3D = null
	var best_dist := float(data["range"])
	for enemy: Node3D in get_enemies():
		var dist := enemy.global_position.distance_to(tower.global_position)
		if dist < best_dist:
			best_dist = dist
			best = enemy
	if best == null:
		_tower_timers[id] = 0.3
		return
	_tower_timers[id] = float(data["rate"])
	var from := tower.global_position + Vector3(0, 3.6, 0)
	var to := best.global_position + Vector3(0, 0.8, 0)
	var speed := 20.0
	_fx_projectile.rpc("tower_arrow", from, (to - from).normalized(), speed, from.distance_to(to))
	_pending_hits.append({"time": _world_time + from.distance_to(to) / speed, "enemy": best, "damage": float(data["damage"]),
		"player": null, "splash": 0.0, "heal": 0.0, "knock": Vector3.ZERO})


# --- Objectives (evaluated on every peer from the synced state) ------------------------

func evaluate_objectives() -> Array:
	var plan := GameData.day_plan(day)
	var out: Array = []
	var objectives: Array = GameData.EXPLORATION_GOALS if expedition else plan["objectives"]
	for objective: Dictionary in objectives:
		var done := false
		var progress := ""
		match str(objective["type"]):
			"collect":
				var have := int(collected.get(objective["resource"], 0))
				var need := int(objective["amount"])
				done = have >= need
				progress = "%d/%d" % [mini(have, need), need]
			"build":
				var need := int(objective.get("count", 1))
				var count := count_built(str(objective["kind"]))
				done = count >= need
				progress = "%d/%d" % [mini(count, need), need]
			"repair":
				var any_built := false
				done = hearth_hp >= hearth_max - 1.0
				for id: String in structures:
					if structures[id]["built"] and id != "hearth":
						any_built = true
						if float(structures[id]["hp"]) < float(GameData.structure_data(structures[id]).get("health", 0.0)) - 1.0:
							done = false
				done = done and any_built
			"craft":
				var need := int(objective.get("count", 1))
				done = crafted_count() >= need
				progress = "%d/%d" % [mini(crafted_count(), need), need]
			"boss":
				done = boss_defeated
			"gear":
				for peer: int in gear:
					if has_gear(peer, objective["item"]):
						done = true
						break
			"survive":
				done = phase == "dawn"
				progress = "noite / night" if phase == "night" else ""
		out.append({"text": objective["text"], "done": done, "progress": progress, "type": objective["type"]})
	return out


func _check_objectives() -> void:
	var list := evaluate_objectives()
	for i in list.size():
		var objective: Dictionary = list[i]
		if objective["done"] and not _done_objectives.has(i) and objective["type"] != "survive":
			_done_objectives[i] = true
			_rpc_event.rpc("objective", "Objetivo concluído: %s" % str(objective["text"]).split(" / ")[0])


# --- Sync -------------------------------------------------------------------------

func _state_dict() -> Dictionary:
	return {
		"day": day, "phase": phase, "phase_time": phase_time, "phase_length": phase_length,
		"running": running, "stash": stash, "collected": collected, "structures": structures,
		"hearth_hp": hearth_hp, "hearth_max": hearth_max, "boss_defeated": boss_defeated, "gear": gear,
		"raid_target": raid_target, "raid_origin": _raid_origin,
	}


@rpc("authority", "call_local", "reliable")
func _sync_state(state: Dictionary) -> void:
	day = int(state["day"])
	phase = str(state["phase"])
	phase_time = float(state["phase_time"])
	phase_length = float(state["phase_length"])
	running = bool(state["running"])
	stash = state["stash"]
	collected = state["collected"]
	structures = state["structures"]
	hearth_hp = float(state["hearth_hp"])
	hearth_max = float(state["hearth_max"])
	boss_defeated = bool(state["boss_defeated"])
	gear = state.get("gear", {})
	raid_target = state.get("raid_target", "")
	_raid_origin = state.get("raid_origin", Vector3.ZERO)
	_update_rift_positions()
	_apply_state_visuals()
	state_changed.emit()


@rpc("authority", "call_remote", "unreliable_ordered")
func _sync_clock(new_phase: String, time_in_phase: float, length: float, new_day: int) -> void:
	phase = new_phase
	phase_time = time_in_phase
	phase_length = length
	day = new_day


@rpc("authority", "call_remote", "reliable")
func _sync_resources(states: Dictionary) -> void:
	for node: Node in get_tree().get_nodes_in_group("resource_nodes"):
		var key: String = node.call("state_key")
		if states.has(key):
			node.call("apply_state", states[key])


func _apply_state_visuals() -> void:
	# Structures come and go with the synced dictionary (same ids on every peer).
	for id: String in _sites.keys():
		if not structures.has(id):
			(_sites[id] as Node).queue_free()
			_sites.erase(id)
	for id: String in structures:
		if not _sites.has(id):
			var site: Node3D = BuildSite.new()
			_sites_root.add_child(site)
			site.call("setup", id, GameData.structure_data(structures[id]), self)
			_sites[id] = site
		var state: Dictionary = structures[id]
		if id == "hearth":
			state = {"built": state.get("built", false), "hp": hearth_hp}
		_sites[id].call("apply_state", state)
	if _campfire != null and _campfire.has_method("set_state"):
		_campfire.call("set_state", hearth_hp / maxf(hearth_max, 1.0), structures.get("hearth", {}).get("built", false))


@rpc("authority", "call_local", "reliable")
func _rpc_event(kind: String, text: String) -> void:
	event_raised.emit(kind, text)


@rpc("authority", "call_local", "reliable")
func _rpc_rifts(open: bool) -> void:
	for rift: Node in _rifts:
		rift.call("set_open", open)


func _update_rift_positions() -> void:
	for i in _rifts.size():
		_rifts[i].position = GameData.RIFTS[i] if raid_target.is_empty() else _raid_origin + GameData.RIFTS[i] * 0.66


func rift_positions() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for rift: Node3D in _rifts:
		result.append(rift.global_position)
	return result


# --- FX RPCs (all peers) ---------------------------------------------------------------

@rpc("authority", "call_local", "unreliable")
func _fx_text(pos: Vector3, text: String, color_key: String) -> void:
	var color: Color = GameData.RESOURCES.get(color_key, {}).get("color", Fx.COLORS.get(color_key, Color.WHITE))
	Fx.floating_text(_fx_root, pos, text, color, 40 if color_key == "damage" else 34)


## Pixel impact on every peer; only the attacker's own screen gets hit-stop and,
## on the combo finisher, a small shake. Game time is never scaled.
@rpc("authority", "call_local", "unreliable")
func _fx_hit(pos: Vector3, big: bool, attacker: NodePath, kind := "") -> void:
	var fx_name := kind if not kind.is_empty() else ("impact_big" if big else "impact")
	PixelFx.emit(_fx_root, pos, fx_name)
	var node := get_node_or_null(attacker) if not attacker.is_empty() else null
	if node == null or not node.is_multiplayer_authority():
		return
	var avatar: Variant = node.get("avatar")
	if avatar != null:
		avatar.call("hit_stop", 0.09 if big else 0.05)
	if big:
		get_tree().call_group("game_camera", "shake", 0.45)


@rpc("authority", "call_local", "unreliable")
func _fx_pixel(pos: Vector3, kind: String) -> void:
	PixelFx.emit(_fx_root, pos, kind)
	if kind == "boss_death":
		get_tree().call_group("game_camera", "shake", 0.7)


@rpc("authority", "call_local", "unreliable")
func _fx_burst(pos: Vector3, color: Color, amount: int, speed: float) -> void:
	Fx.burst(_fx_root, pos, color, amount, speed)


@rpc("authority", "call_local", "unreliable")
func _fx_ring(pos: Vector3, radius: float, color: Color) -> void:
	Fx.ring(_fx_root, pos, radius, color)


@rpc("authority", "call_local", "unreliable")
func _fx_slash(pos: Vector3, yaw: float, reach: float, flip: bool) -> void:
	Fx.slash(_fx_root, pos, yaw, reach, Color(1.0, 0.95, 0.8, 0.75), flip)


@rpc("authority", "call_local", "unreliable")
func _fx_projectile(kind: String, origin: Vector3, dir: Vector3, speed: float, reach: float) -> void:
	Fx.projectile(_fx_root, kind, origin, dir, speed, reach)


@rpc("authority", "call_local", "reliable")
func _fx_trap(id: int, pos: Vector3, show: bool) -> void:
	if show:
		var trap := LowPoly.group("Trap%d" % id, _fx_root, pos)
		var iron := LowPoly.material("#4b4f55", 0.4)
		LowPoly.loft(trap, iron, [Vector4(0.0, 0.42, 0.42, 0), Vector4(0.05, 0.42, 0.42, 0)], 10)
		for i in 10:
			var a := i * TAU / 10.0
			LowPoly.limb(trap, iron, Vector3(cos(a) * 0.4, 0.04, sin(a) * 0.4), Vector3(cos(a) * 0.3, 0.22, sin(a) * 0.3), 0.03, 0.005, 4)
		Telegraph.spawn(trap, "circle", pos, 0.0, {"radius": 1.7}, 0.4, true)
		_trap_visuals[id] = trap
	elif _trap_visuals.has(id):
		if is_instance_valid(_trap_visuals[id]):
			_trap_visuals[id].queue_free()
		_trap_visuals.erase(id)


@rpc("authority", "call_local", "reliable")
func _fx_grove(pos: Vector3, radius: float, duration: float) -> void:
	Telegraph.spawn(_fx_root, "circle", pos, 0.0, {"radius": radius}, duration, true)
	for i in int(duration * 2.0):
		get_tree().create_timer(i * 0.5).timeout.connect(func() -> void:
			if not running or not is_instance_valid(_fx_root):
				return
			PixelFx.emit(_fx_root, pos + Vector3(randf_range(-1.6, 1.6), 0.15, randf_range(-1.6, 1.6)), "grove")
		)
	Fx.ring(_fx_root, pos, radius, Color(0.5, 1.0, 0.55, 0.9), 0.7)

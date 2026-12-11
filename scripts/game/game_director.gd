extends Node3D
## Runs the survival loop on the host: day/night clock, shared stash, camp
## structures, objectives, night waves, player attacks and specials. Clients
## receive the state through RPCs and only draw it.

const GameData = preload("res://scripts/game/game_data.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const Telegraph = preload("res://scripts/combat/telegraph.gd")
const BuildSite = preload("res://scripts/world/build_site.gd")
const Rift = preload("res://scripts/world/rift.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const WorldSave = preload("res://scripts/game/world_save.gd")
const Talents = preload("res://scripts/game/talents.gd")
const Spirits = preload("res://scripts/game/spirits.gd")
const Campaign = preload("res://scripts/game/campaign.gd")
const RpgRandom = preload("res://scripts/game/rpg_random.gd")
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
var equipped_armor := {}
## peer -> {slot: item id} for weapon, axe and pick (armor uses equipped_armor).
var equipped_gear := {}
## peer -> {"strength"/"defense": seconds left}. Host ticks; synced for the HUD.
var buffs := {}
## Level and powers per peer id: {peer: {"xp": int, "talents": {node: rank}}}.
## Host-owned, synced and saved with the character.
var progress := {}
var _ambush := {} # peer -> world time until the smoke bonus ends
var _rally := {} # peer -> {"until": time, "pct": bonus} from Battle Shout
var _bear_until := {} # peer -> time the bear form ends
var _technique_ready_at := {}
var _recent_evades := {}
var _rpg_rng: RandomNumberGenerator = RpgRandom.make_rng()
var daily_omen: Dictionary = RpgRandom.OMENS[0].duplicate()
var _frost_fields: Array[Dictionary] = []
var raid_target := ""
var _raid_origin := Vector3.ZERO
var save_path := "user://ecos_world.save"
## The host saves by itself at dawn, when someone leaves and when the room
## closes. Off for test scripts, which pick their own save files.
var autosave := not OS.get_cmdline_args().has("--script")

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
var _resource_cells := {}
const RESOURCE_CELL_SIZE := 8.0

@onready var _enemies_root: Node3D = $Enemies
@onready var _enemy_spawner: MultiplayerSpawner = $EnemySpawner
@onready var _sites_root: Node3D = $CampStructures
@onready var _campfire: Node = get_node_or_null("../StarterClearing/Camp/Fire")
@onready var survival: Node3D = $Survival
## Druid Summoner spirits (scripts/game/spirits.gd), made in _ready on every peer.
var spirits: Node3D
## Estado da campanha (scripts/game/campaign.gd), criado em _enter_tree em todas as máquinas.
var campaign: Node
@onready var waystone: Node3D = $"../Frontier/Waystone"


func _enter_tree() -> void:
	add_to_group("director")
	if campaign == null:
		campaign = Campaign.new()
		campaign.name = "Campaign"
		add_child(campaign)


func _ready() -> void:
	spirits = Spirits.new()
	spirits.name = "Spirits"
	add_child(spirits)
	spirits.call("setup", self)
	_fx_root = self
	_enemy_spawner.spawn_function = _spawn_enemy
	for node: Node3D in get_tree().get_nodes_in_group("resource_nodes"):
		var cell := _resource_cell(node.global_position)
		if not _resource_cells.has(cell):
			_resource_cells[cell] = []
		_resource_cells[cell].append(node)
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
	NetworkManager.session_ending.connect(_autosave)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_autosave()


## Saves when this computer hosts a running world and autosave is on.
func _autosave() -> void:
	if autosave and running and multiplayer.multiplayer_peer != null and multiplayer.is_server():
		save_world()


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
	var wilds := get_tree().get_first_node_in_group("wilds")
	if wilds != null and wilds.has_method("reset_all"):
		wilds.call("reset_all")
	for rift: Node in _rifts:
		rift.call("set_open", false)
	_apply_state_visuals()
	state_changed.emit()


func _on_player_joined(peer_id: int, info: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var key := _character_key(peer_id, info)
	_adopt_legacy_character(key, peer_id, info)
	var record: Dictionary = {}
	if not key in _player_keys.values():
		_player_keys[peer_id] = key
		record = _characters.get(key, {})
		gear[peer_id] = record.get("gear", []).duplicate()
		var saved: Variant = record.get("progress", {})
		var saved_progress: Dictionary = saved if saved is Dictionary else {}
		var class_id := str(info.get("character", {}).get("class", ""))
		var saved_xp: Variant = saved_progress.get("xp", 0)
		progress[peer_id] = {
			"xp": maxi(int(saved_xp) if (saved_xp is int or saved_xp is float) else 0, 0),
			"talents": Talents.clean(class_id, saved_progress.get("talents", {})),
		}
		var saved_armor: Variant = record.get("equipped_armor")
		if saved_armor is int and saved_armor in [0, 1, 2, 3] and (saved_armor == 0 or _owns_armor(peer_id, saved_armor)):
			equipped_armor[peer_id] = saved_armor
		var saved_gear: Variant = record.get("equipped_gear")
		if saved_gear is Dictionary:
			var chosen := {}
			for slot: Variant in saved_gear:
				var item: Variant = saved_gear[slot]
				if slot in GameData.GEAR_SLOTS and slot != "armor" and item is String \
						and (item == "" or (has_gear(peer_id, item) and GameData.RECIPES[item].get("slot") == slot)):
					chosen[slot] = item
			equipped_gear[peer_id] = chosen
	survival.call("join_peer", peer_id, record.get("survival", {}))
	_dirty = true
	if peer_id == 1:
		return
	_sync_state.rpc_id(peer_id, _state_dict())
	_sync_resources.rpc_id(peer_id, _resource_states())
	var wilds := get_tree().get_first_node_in_group("wilds")
	if wilds != null and wilds.has_method("depleted_keys"):
		_sync_wilds.rpc_id(peer_id, wilds.call("depleted_keys"))
	survival.call("send_to", peer_id)
	waystone.call("send_to", peer_id)
	campaign.call("send_to", peer_id)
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
	equipped_armor.clear()
	equipped_gear.clear()
	buffs.clear()
	progress = {}
	_ambush.clear()
	_rally.clear()
	_bear_until.clear()
	if spirits != null:
		spirits.call("clear")
	_technique_ready_at.clear()
	_recent_evades.clear()
	_frost_fields.clear()
	survival.call("reset")
	waystone.call("reset_state")
	campaign.call("reset_state")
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
		equipped_armor.erase(peer_id)
		equipped_gear.erase(peer_id)
		buffs.erase(peer_id)
		progress.erase(peer_id)
		_ambush.erase(peer_id)
		_technique_ready_at.erase(peer_id)
		_recent_evades.erase(peer_id)
		survival.call("remove_peer", peer_id)
		_dirty = true
		_autosave.call_deferred()


## A character is the computer id plus race and class: renaming keeps it, and
## picking another class starts a new one (the old one stays in the world).
## Two copies of the game on the same computer share an id; the second one falls
## back to the name-based key.
func _character_key(peer_id: int, info: Dictionary) -> String:
	var profile: Dictionary = info.get("character", {})
	var uid: String = NetworkManager.call("player_uid", peer_id)
	if not uid.is_empty():
		var key := JSON.stringify(["uid", uid, profile.get("race"), profile.get("class")])
		var taken := false
		for other: int in _player_keys:
			taken = taken or (other != peer_id and _player_keys[other] == key)
		if not taken:
			return key
	return _legacy_key(peer_id, info)


func _legacy_key(peer_id: int, info: Dictionary) -> String:
	var profile: Dictionary = info.get("character", {})
	return JSON.stringify(["host" if peer_id == 1 else "guest", str(info.get("name", "")).to_lower(), profile.get("race"), profile.get("class")])


## Worlds saved before computer ids keyed characters by name: move such a
## character over to the id the first time its player comes back.
func _adopt_legacy_character(key: String, peer_id: int, info: Dictionary) -> void:
	var legacy := _legacy_key(peer_id, info)
	if key != legacy and not _characters.has(key) and _characters.has(legacy) and not legacy in _player_keys.values():
		_characters[key] = _characters[legacy]
		_characters.erase(legacy)


func _record_character(peer_id: int) -> void:
	var player := player_for_peer(peer_id)
	if not _player_keys.has(peer_id) or player == null:
		return
	var resume_position := player.global_position
	if not player.call("is_alive"):
		resume_position = respawn_point(resume_position) + Vector3.UP * 0.1
	var needs: Dictionary = survival.call("status", peer_id)
	_characters[_player_keys[peer_id]] = {
		"gear": gear.get(peer_id, []).duplicate(),
		"equipped_armor": armor_tier(peer_id),
		"equipped_gear": (equipped_gear.get(peer_id, {}) as Dictionary).duplicate(),
		"pos": resume_position,
		"survival": needs.duplicate(),
		"progress": (progress.get(peer_id, {}) as Dictionary).duplicate(true),
	}


func saved_position(peer_id: int, fallback: Vector3) -> Vector3:
	var key: String = _player_keys.get(peer_id, "")
	var p: Variant = _characters.get(key, {}).get("pos", fallback)
	if p is Vector3 and p.is_finite() and GameData.in_world(Vector2(p.x, p.z), 1.0):
		var floor_y := WorldTerrain.height_at(p.x, p.z)
		return Vector3(p.x, clampf(maxf(p.y + 0.05, floor_y + 0.1), floor_y + 0.05, 32.0), p.z)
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
		"wilds_depleted": _wilds_depleted_keys(),
		"hearth_hp": hearth_hp, "hearth_max": hearth_max, "boss_defeated": boss_defeated, "characters": _characters,
		"host": NetworkManager.get_player_info(1), "food_drops": survival.call("retained_drops"),
		"waystone": waystone.call("snapshot"), "campaign": campaign.call("snapshot"),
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
	survival.call("restore_drops", snapshot.get("food_drops", {}))
	waystone.call("restore", snapshot.get("waystone", {}))
	campaign.call("restore", snapshot.get("campaign", {}))
	phase_time = clampf(float(snapshot.get("time", 0.0)), 0.0, phase_length - 0.1)
	_sync_resources(snapshot["resources"])
	_sync_wilds(snapshot.get("wilds_depleted", []))
	_apply_state_visuals()
	_dirty = true


func _resource_states() -> Dictionary:
	var resources := {}
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		resources[node.call("state_key")] = node.call("state")
	return resources


func _wilds_depleted_keys() -> Array:
	var wilds := get_tree().get_first_node_in_group("wilds")
	if wilds != null and wilds.has_method("depleted_keys"):
		return wilds.call("depleted_keys")
	return []


func nearby_resources(at: Vector3) -> Array:
	var center := _resource_cell(at)
	var nearby: Array = []
	for x in range(-1, 2):
		for z in range(-1, 2):
			nearby.append_array(_resource_cells.get(center + Vector2i(x, z), []))
	return nearby


func _resource_cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / RESOURCE_CELL_SIZE), floori(at.z / RESOURCE_CELL_SIZE))


# --- Clock ----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not running:
		return
	phase_time += delta
	_world_time += delta
	_tick_buffs(delta)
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
	_process_frost_fields()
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
			var wilds := get_tree().get_first_node_in_group("wilds")
			if wilds != null and wilds.has_method("regrow_all"):
				wilds.call("regrow_all")
			daily_omen = RpgRandom.roll_daily_omen(_rpg_rng, day)
			var plan := GameData.day_plan(day)
			var omen_title := str(daily_omen.get("name", "")).split(" / ")[0]
			var day_msg := str(plan["title"]) if day <= 1 else ("%s · %s" % [str(plan["title"]).split(" / ")[0], omen_title])
			_rpc_event.rpc("day", day_msg)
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
				if enemy.get("encounter") == "waystone":
					continue
				_fx_burst.rpc((enemy as Node3D).global_position + Vector3(0, 0.6, 0), Color(1.0, 0.85, 0.5), 16, 3.0)
				enemy.queue_free()
			_rpc_rifts.rpc(false)
			_rpc_event.rpc("dawn", "Amanheceu! Vocês sobreviveram à noite %d. / Dawn! You survived night %d." % [day, day])
			grant_xp(Talents.DAWN_XP)
			_autosave()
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
		wave = {"wolf": 3, "goblin": 2, "spider": 1, "slime": 2}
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
		var pos: Vector3 = WorldTerrain.snap(encounter["pos"])
		for player: Node3D in players:
			if player.call("is_alive") and player.global_position.distance_to(pos) < 18.0:
				_wild_spawned[i] = true
				_spawn_creature(encounter["kind"], pos)
				break


func spawn_waystone_guardian(pos: Vector3) -> Node3D:
	return _spawn_creature("waystone_sentinel", pos, "", "waystone")


func _spawn_creature(kind: String, pos: Vector3, target := "", encounter := "") -> Node3D:
	_enemy_counter += 1
	return _enemy_spawner.spawn({"kind": kind, "pos": pos, "id": _enemy_counter, "target": target, "encounter": encounter}) as Node3D


func _spawn_enemy(data: Variant) -> Node:
	var payload: Dictionary = data
	var enemy := ENEMY_SCENE.instantiate()
	enemy.name = "E%d" % int(payload.get("id", 0))
	enemy.set("kind", str(payload.get("kind", "wolf")))
	enemy.position = payload.get("pos", Vector3.ZERO)
	enemy.set("roam_origin", enemy.position)
	enemy.set("raid_target", str(payload.get("target", "")))
	enemy.set("encounter", str(payload.get("encounter", "")))
	return enemy


func enemy_killed(enemy: Node3D) -> void:
	var kind: String = enemy.get("kind")
	var data: Dictionary = GameData.ENEMIES.get(kind, {})
	var essence := int(data.get("essence", 1))
	var is_boss: bool = data.get("boss", false)
	_fx_pixel.rpc(enemy.global_position + Vector3(0, 0.75, 0), "boss_death" if is_boss else "enemy_death")
	grant_xp(int(data.get("xp", roundi(float(data.get("health", 60.0)) / 6.0))))
	if enemy.get("encounter") == "waystone":
		waystone.call("guardian_fallen", enemy)
		return
	# The class that landed the last blow adds its own reward (GameData.CLASS_PERKS).
	var killer: Variant = enemy.get_meta("last_hitter", null) if enemy.has_meta("last_hitter") else null
	var killer_perks: Dictionary = GameData.class_perks(str((killer as Node).get("class_id"))) if is_instance_valid(killer) else {}
	essence += int(killer_perks.get("kill_essence", 0)) + int(daily_omen.get("essence_bonus", 0))
	_drop("essence", essence + int(group_stat("essence_bonus")), enemy.global_position, Vector3(0, 1.4, 0))
	if kind == "wolf":
		_drop("hide", 4 + int(group_stat("hide_bonus")) + int(killer_perks.get("kill_hide", 0)), enemy.global_position, Vector3(0.5, 1.65, 0))
		_drop("meat", 2, enemy.global_position, Vector3(-0.5, 1.9, 0))
	_creature_drops(kind, enemy.global_position)
	# Weighted RPG bonus loot roll (extra resources or surprise potion/fruit!).
	var bonus_drop := RpgRandom.roll_enemy_loot(_rpg_rng, kind)
	if not bonus_drop.is_empty():
		var drop_pos := enemy.global_position + Vector3(-0.4, 1.85, 0)
		if bonus_drop.has("resource"):
			_drop(str(bonus_drop["resource"]), int(bonus_drop["amount"]), enemy.global_position, drop_pos - enemy.global_position)
			_fx_text.rpc(drop_pos + Vector3(0, 0.35, 0), str(bonus_drop.get("label", "Espólio!")), "essence")
		elif bonus_drop.has("item") and is_instance_valid(killer) and killer.is_in_group("players"):
			var killer_peer := int((killer as Node).call("peer_id"))
			var surv := get_node_or_null("Survival")
			if surv != null:
				var st: Dictionary = surv.call("status", killer_peer)
				var item_key := str(bonus_drop["item"])
				var cap := GameData.HEALTH_POTION_CAP if item_key == "health_potion" else GameData.FRUIT_CAP
				if st.has(item_key) and int(st[item_key]) < cap:
					st[item_key] = mini(cap, int(st[item_key]) + int(bonus_drop["amount"]))
					_fx_loot.rpc(enemy.global_position + Vector3(0, 0.8, 0), item_key)
					_fx_text.rpc(drop_pos, str(bonus_drop.get("label", "+1 Item!")), "heal")
	if data.get("boss", false):
		boss_defeated = true
		_rpc_event.rpc("victory", "O Troll das Fendas caiu! / The Rift Troll has fallen!")
		_dirty = true


## Body parts for potions: goblins leave ears (always) and fangs (often),
## spiders sometimes carry troll goo from the rifts, the troll a whole pot;
## skeleton mages crumble to bone dust, often leave a soul ember and rarely a
## page of their grimoire; slimes leave gel and, rarely, their core.
func _creature_drops(kind: String, at: Vector3) -> void:
	match kind:
		"goblin":
			_drop("goblin_ear", 1, at, Vector3(0.5, 1.65, 0))
			if _rpg_rng.randf() < 0.6:
				_drop("goblin_fang", 1, at, Vector3(-0.5, 1.9, 0))
		"spider":
			if _rpg_rng.randf() < 0.4:
				_drop("troll_goo", 1, at, Vector3(0.5, 1.65, 0))
		"troll":
			_drop("troll_goo", 8, at, Vector3(0.5, 1.65, 0))
		"slime":
			_drop("slime_gel", 1 + int(_rpg_rng.randf() < 0.5), at, Vector3(0.5, 1.65, 0))
			if _rpg_rng.randf() < 0.15:
				_drop("slime_core", 1, at, Vector3(-0.5, 1.9, 0))
		"skeleton_mage":
			_drop("bone_dust", 2, at, Vector3(0.5, 1.65, 0))
			if _rpg_rng.randf() < 0.5:
				_drop("soul_ember", 1, at, Vector3(-0.5, 1.9, 0))
			if _rpg_rng.randf() < 0.2:
				_drop("cursed_page", 1, at, Vector3(0, 2.15, 0))


## A creature's loot: into the stash, and its icon pops out of the body on
## every screen.
func _drop(res: String, amount: int, at: Vector3, text_offset: Vector3) -> void:
	if amount <= 0:
		return
	add_resource(res, amount, at + text_offset)
	_fx_loot.rpc(at + Vector3(0, 0.8, 0), res)


@rpc("authority", "call_local", "unreliable")
func _fx_loot(pos: Vector3, item: String) -> void:
	var icon := Kit.resource_icon_path(item) if GameData.RESOURCES.has(item) else ""
	if icon.is_empty() and ResourceLoader.exists("res://assets/ui/icons/%s.png" % item):
		icon = "res://assets/ui/icons/%s.png" % item
	var color: Color = GameData.RESOURCES.get(item, {}).get("color", Color("#e8c66a"))
	Fx.loot_pop(_fx_root, pos, icon, color, get_tree().get_nodes_in_group("players"))


# --- Stash, structures and hearth ------------------------------------------------

func add_resource(res: String, amount: int, at: Vector3) -> void:
	if amount <= 0 or not GameData.RESOURCES.has(res):
		return
	# Essence is carried by the rifts' echo, not in chests: only wood and stone cap out.
	var room := amount if res == "essence" else maxi(stash_cap() - int(stash.get(res, 0)), 0)
	var kept := mini(amount, room)
	stash[res] = int(stash.get(res, 0)) + kept
	collected[res] = int(collected.get(res, 0)) + amount
	var label := str(GameData.RESOURCES[res]["name"]).get_slice(" / ", 0).to_lower()
	var food: bool = GameData.RESOURCES[res].get("food", false)
	if kept < amount:
		# Say what was lost, so food never vanishes without the player noticing.
		_fx_text.rpc(at, "Estoque cheio: %s x%d não coube · construa um baú" % [label, amount - kept], "hurt")
		if kept > 0:
			_fx_text.rpc(at + Vector3(0, 0.45, 0), "+%d %s" % [kept, label], res)
	elif food:
		# Food goes to the group stash: eat it from the backpack (Tab) or with G.
		_fx_text.rpc(at, "+%d %s (estoque do grupo)" % [kept, label], res)
	else:
		_fx_text.rpc(at, "+%d %s" % [kept, label], res)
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
		if recipe.has("slot") and recipe["slot"] != "armor" and equipped_item(peer_id, str(recipe["slot"])) != item:
			continue
		if recipe.has(stat):
			total = total * float(recipe[stat]) if neutral == 1.0 else total + float(recipe[stat])
	if stat == "damage_mult":
		total *= 1.0 + talent_stat(peer_id, "damage_pct")
		if buff_left(peer_id, "strength") > 0.0:
			total *= GameData.STRENGTH_DAMAGE
	elif stat == "health_bonus":
		total += talent_stat(peer_id, "health_bonus")
	return total


func armor_tier(peer_id: int) -> int:
	return int(equipped_armor[peer_id]) if equipped_armor.has(peer_id) else _best_owned_armor(peer_id)


func _best_owned_armor(peer_id: int) -> int:
	var tier := 0
	for item: String in gear.get(peer_id, []):
		tier = maxi(tier, int(GameData.RECIPES.get(item, {}).get("armor", 0)))
	return tier


func _owns_armor(peer_id: int, tier: int) -> bool:
	for item: String in gear.get(peer_id, []):
		if int(GameData.RECIPES.get(item, {}).get("armor", 0)) == tier:
			return true
	return false


@rpc("any_peer", "call_local", "reliable")
func request_equip_armor(tier: int) -> void:
	if not multiplayer.is_server() or not running or tier < 0 or tier > 3:
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := player_for_peer(peer)
	if player == null or not player.call("is_alive") or (tier != 0 and not _owns_armor(peer, tier)):
		return
	equipped_armor[peer] = tier
	_dirty = true


func pick_visual_tier(peer_id: int) -> int:
	var pick := equipped_item(peer_id, "pick")
	return 2 if pick == "iron_pick" else 1 if pick == "copper_pick" else 0


## The item worn in a slot: the player's pick, else the best owned, else "".
func equipped_item(peer_id: int, slot: String) -> String:
	if slot == "armor":
		var tier := armor_tier(peer_id)
		for item: String in GameData.slot_items("armor"):
			if int(GameData.RECIPES[item]["armor"]) == tier:
				return item
		return ""
	var chosen: Dictionary = equipped_gear.get(peer_id, {})
	if chosen.has(slot):
		var item := str(chosen[slot])
		if item.is_empty() or has_gear(peer_id, item):
			return item
	return _best_in_slot(peer_id, slot)


func start_buff(peer_id: int, buff: String) -> void:
	var active: Dictionary = (buffs.get(peer_id, {}) as Dictionary).duplicate()
	active[buff] = GameData.BUFF_SECONDS
	buffs[peer_id] = active
	var player := player_for_peer(peer_id)
	if player != null:
		_fx_pixel.rpc(player.global_position + Vector3(0, 1.1, 0), "build")
		_fx_text.rpc(player.global_position + Vector3(0, 2.0, 0), "Força! / Strength!" if buff == "strength" else "Defesa! / Defense!", "essence" if buff == "strength" else "heal")
	_dirty = true


## Timed status (poison, bandage, antidote ward) kept beside the potion buffs.
func set_status(peer_id: int, key: String, seconds: float) -> void:
	var active: Dictionary = (buffs.get(peer_id, {}) as Dictionary).duplicate()
	active[key] = maxf(float(active.get(key, 0.0)), seconds)
	buffs[peer_id] = active
	_dirty = true
	var player := player_for_peer(peer_id)
	if player == null:
		return
	match key:
		"poison":
			_fx_text.rpc(player.global_position + Vector3(0, 2.0, 0), "Envenenado! / Poisoned!", "hurt")
		"bandage":
			_fx_text.rpc(player.global_position + Vector3(0, 2.0, 0), "Bandagem / Bandage", "heal")


func cure_poison(peer_id: int) -> void:
	var active: Dictionary = (buffs.get(peer_id, {}) as Dictionary).duplicate()
	active.erase("poison")
	active["antidote"] = GameData.ANTIDOTE_WARD
	buffs[peer_id] = active
	_dirty = true
	var player := player_for_peer(peer_id)
	if player != null:
		_fx_pixel.rpc(player.global_position + Vector3(0, 1.1, 0), "build")
		_fx_text.rpc(player.global_position + Vector3(0, 2.0, 0), "Curado! / Cured!", "heal")


## Host: the owner reports a venomous hit that landed (not dodged).
@rpc("any_peer", "call_local", "reliable")
func report_poison(seconds: float) -> void:
	if not multiplayer.is_server() or not running:
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := player_for_peer(peer)
	if player == null or bool(player.get("downed")):
		return
	if buff_left(peer, "antidote") > 0.0:
		_fx_text.rpc(player.global_position + Vector3(0, 2.0, 0), "Imune / Immune", "heal")
		return
	set_status(peer, "poison", clampf(seconds, 0.0, 20.0))


func buff_left(peer_id: int, buff: String) -> float:
	return float((buffs.get(peer_id, {}) as Dictionary).get(buff, 0.0))


func _tick_buffs(delta: float) -> void:
	for peer: int in buffs.keys():
		var active: Dictionary = buffs[peer]
		var player := player_for_peer(peer)
		for buff: String in active.keys():
			# Poison and bandage act once per whole second left.
			if buff in ["poison", "bandage"] and player != null and floorf(float(active[buff])) != floorf(float(active[buff]) - delta):
				if bool(player.get("downed")):
					active[buff] = 0.0
				elif buff == "poison":
					player.call("poison_from_server", GameData.POISON_DPS)
				else:
					player.call("heal_from_server", GameData.BANDAGE_HEAL / GameData.BANDAGE_SECONDS)
			active[buff] = float(active[buff]) - delta
			if float(active[buff]) <= 0.0:
				active.erase(buff)
				_dirty = true
		if active.is_empty():
			buffs.erase(peer)


## Tier of the worn item (0 = starting item). Ore needs a worn pick of the tool's tier.
func equipped_tier(peer_id: int, slot: String) -> int:
	var item := equipped_item(peer_id, slot)
	return 0 if item.is_empty() else int(GameData.RECIPES[item].get("tier", 0))


func _best_in_slot(peer_id: int, slot: String) -> String:
	var best := ""
	for item: String in GameData.slot_items(slot):
		if has_gear(peer_id, item):
			best = item
	return best


## Equip a crafted item in its slot, or "" for the starting item.
@rpc("any_peer", "call_local", "reliable")
func request_equip(slot: String, item: String) -> void:
	if not multiplayer.is_server() or not running or not slot in GameData.GEAR_SLOTS:
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := player_for_peer(peer)
	if player == null or not player.call("is_alive"):
		return
	if not item.is_empty() and (not has_gear(peer, item) or GameData.RECIPES[item].get("slot") != slot):
		return
	if slot == "armor":
		equipped_armor[peer] = 0 if item.is_empty() else int(GameData.RECIPES[item]["armor"])
	else:
		var chosen: Dictionary = (equipped_gear.get(peer, {}) as Dictionary).duplicate()
		chosen[slot] = item
		equipped_gear[peer] = chosen
	_dirty = true


func crafted_count() -> int:
	var count := 0
	for peer in gear:
		count += (gear[peer] as Array).size()
	return count


func near_craft_station(pos: Vector3, kind := "") -> bool:
	for id: String in structures:
		var entry: Dictionary = structures[id]
		var station: String = entry["kind"]
		if station in ["workbench", "forge", "alchemy"] and (kind.is_empty() or station == kind) and entry.get("built", false):
			var p: Vector3 = entry["pos"]
			if Vector2(p.x - pos.x, p.z - pos.z).length() <= GameData.CRAFT_REACH:
				return true
	# Village craftspeople work as stations for whoever talks to them.
	for npc: Node in get_tree().get_nodes_in_group("npc_station"):
		if kind.is_empty() or kind in (npc.get("stations") as Array):
			var q := (npc as Node3D).global_position
			if Vector2(q.x - pos.x, q.z - pos.z).length() <= 3.0:
				return true
	return false


## Highest crafting level among built stations within STATION_RADIUS (0 = none).
func station_tier_near(pos: Vector3) -> int:
	var best := 0
	for id: String in structures:
		var entry: Dictionary = structures[id]
		var tier: int = GameData.STATION_TIERS.get(entry["kind"], 0)
		if tier > best and entry.get("built", false):
			var p: Vector3 = entry["pos"]
			if Vector2(p.x - pos.x, p.z - pos.z).length() <= GameData.STATION_RADIUS:
				best = tier
	return best


## Built stations that reach this level, for the build-mode range rings.
func stations_for_tier(tier: int) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for id: String in structures:
		var entry: Dictionary = structures[id]
		if int(GameData.STATION_TIERS.get(entry["kind"], 0)) >= tier and entry.get("built", false):
			found.append(entry["pos"])
	return found


## Why this player cannot craft the item right now, or "" when they can.
func craft_problem(peer_id: int, item: String, pos: Vector3) -> String:
	if not GameData.RECIPES.has(item):
		return "?"
	var recipe: Dictionary = GameData.RECIPES[item]
	if recipe.get("consumable", false):
		if int(survival.call("status", peer_id).get(item, 0)) >= GameData.HEALTH_POTION_CAP:
			return "Mochila cheia de poções / Potion pouch full"
	elif recipe.has("yield"):
		for res: String in recipe["yield"]:
			if int(stash.get(res, 0)) + int(recipe["yield"][res]) > stash_cap():
				return "Estoque cheio, construa um baú / Stash full, build a chest"
	elif has_gear(peer_id, item):
		return "Já fabricado / Already crafted"
	var station: String = recipe.get("station", "workbench")
	var also: String = recipe.get("also_at", "")
	if not near_craft_station(pos, station) and (also.is_empty() or not near_craft_station(pos, also)):
		match station:
			"forge":
				return "Fique perto de uma forja / Stand by a forge"
			"alchemy":
				return "Fique perto de uma bancada de poções / Stand by a potion bench"
			"cooking":
				return "Fique perto de um espeto / Stand by a cooking spit"
		return "Fique perto de uma bancada / Stand by a workbench"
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
	if recipe.get("consumable", false):
		survival.call("store_potion", peer, item)
	elif recipe.has("yield"):
		for res: String in recipe["yield"]:
			stash[res] = int(stash.get(res, 0)) + int(recipe["yield"][res])
	else:
		var previous_best := _best_owned_armor(peer)
		var upgrade_equipped := armor_tier(peer) == previous_best
		var slot := str(recipe.get("slot", ""))
		var slot_was_best := slot != "armor" and not slot.is_empty() and equipped_item(peer, slot) == _best_in_slot(peer, slot)
		var owned: Array = (gear.get(peer, []) as Array).duplicate()
		owned.append(item)
		gear[peer] = owned
		# Auto-equip an upgrade while the player is wearing their best piece.
		if upgrade_equipped and int(recipe.get("armor", 0)) > previous_best:
			equipped_armor[peer] = int(recipe["armor"])
		# Same for tools and weapons: a new best piece goes on unless the
		# player chose to wear a lower one.
		if slot_was_best and equipped_gear.has(peer):
			(equipped_gear[peer] as Dictionary).erase(slot)
	_fx_pixel.rpc(player.global_position + Vector3(0, 1.1, 0), "build")
	if recipe.has("yield"):
		for res: String in recipe["yield"]:
			_fx_text.rpc(player.global_position + Vector3(0, 1.6, 0), "+%d %s" % [int(recipe["yield"][res]), str(GameData.RESOURCES[res]["name"]).get_slice(" / ", 0).to_lower()], res)
	else:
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
	var base_bonus := int(perks.get(stat, 0)) + int(gear_stat(player, stat, 0.0))
	if expedition or int(collected.get(res, 0)) > 0:
		var lucky := RpgRandom.roll_harvest_bonus(_rpg_rng, daily_omen)
		if lucky > 0:
			var label := "Veio Rico +%d!" if res in ["stone", "copper", "iron", "crystal"] else "Colheita Farta +%d!"
			if is_instance_valid(player) and player is Node3D:
				_fx_text.rpc((player as Node3D).global_position + Vector3(0, 2.2, 0), label % lucky, "essence")
			base_bonus += lucky
	return base_bonus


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
	if not GameData.in_world(Vector2(flat.x, flat.z), GameData.BUILD_MARGIN) or Vector2(flat.x, flat.z).distance_to(Vector2(GameData.VILLAGE_CENTER.x, GameData.VILLAGE_CENTER.z)) < 30.0:
		return "Fora da região / Outside the region"
	var data: Dictionary = GameData.BUILDABLES[kind]
	var tier := int(data.get("tier", 0))
	if tier > 0 and station_tier_near(flat) < tier:
		return "Precisa de uma bancada por perto / Needs a workbench nearby" if tier == 1 else "Precisa de uma forja por perto / Needs a forge nearby"
	var footprint: Vector2 = data["footprint"]
	var court := flat - GameData.WAYSTONE_CENTER
	if expedition and absf(court.x) < 10.3 + footprint.length() * 0.5 and absf(court.z) < 9.5 + footprint.length() * 0.5:
		return "O pátio das ruínas é protegido / The ruin courtyard is protected"
	if expedition and kind != "torch" and Rect2(29, -50, 21, 25).has_point(Vector2(flat.x, flat.z)):
		return "A rocha bloqueia a construção / Rock blocks construction"
	if kind == "beacon" and (not expedition or not GameData.in_world(Vector2(flat.x, flat.z), 13.0) or absf(flat.x + 45.0) < 13.0 or Rect2(20, -55, 34, 37).has_point(Vector2(flat.x, flat.z))):
		return "O farol precisa de espaço aberto / The beacon needs open space"
	# Clearance measured from the whole footprint, not just its centre.
	if _footprint_distance(GameData.HEARTH_POS, flat, yaw, footprint) < 1.8:
		return "Perto demais da fogueira / Too close to the fire"
	if not expedition or not raid_target.is_empty():
		for rift: Node3D in _rifts:
			if _footprint_distance(rift.position, flat, yaw, footprint) < 2.0:
				return "Perto de uma fenda / Too close to a rift"
	var ground_y := WorldTerrain.height_at(flat.x, flat.z)
	if ground_y < -0.05:
		return "Não dá para construir na água / Cannot build in water"
	var max_relief := 1.65 if kind == "ramp" else (0.95 if kind in ["torch", "chest"] else 0.65)
	var min_h := ground_y
	var max_h := ground_y
	var rot := Basis(Vector3.UP, deg_to_rad(yaw))
	for cx: float in [-footprint.x * 0.45, footprint.x * 0.45]:
		for cz: float in [-footprint.y * 0.45, footprint.y * 0.45]:
			var sp := Vector3(flat.x, ground_y, flat.z) + rot * Vector3(cx, 0.0, cz)
			var sh := WorldTerrain.height_at(sp.x, sp.z)
			min_h = minf(min_h, sh)
			max_h = maxf(max_h, sh)
	if max_h - min_h > max_relief:
		return "Terreno inclinado demais / Ground is too steep"
	var box := BoxShape3D.new()
	# Slightly smaller than the footprint so palisades can touch end to end.
	var clearance_height := GameData.RAMP_HEIGHT if kind == "ramp" else 1.2
	box.size = Vector3(maxf(footprint.x - 0.15, 0.2), clearance_height, maxf(footprint.y - 0.1, 0.2))
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), Vector3(flat.x, max_h + clearance_height * 0.5 + 0.25, flat.z))
	query.collision_mask = 1 | 2 # world + players: never wall someone in
	query.collide_with_areas = false
	# Decorative wild trees and rocks give way to buildings (cleared on placement).
	var exclude: Array[RID] = []
	for wild: Node in get_tree().get_nodes_in_group("wilds_colliders"):
		exclude.append((wild as CollisionObject3D).get_rid())
	query.exclude = exclude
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
	structures[id] = {"kind": kind, "pos": WorldTerrain.snap(pos), "yaw": fposmod(yaw, 360.0), "built": true, "hp": float(data["health"])}
	_rpc_event.rpc("built", "%s erguida! / raised!" % str(data["name"]).split(" / ")[0])
	_dirty = true
	_apply_state_visuals()


func dismantle_problem(id: String, builder: Vector3) -> String:
	if not running:
		return "Sem partida / No session"
	if id == "hearth":
		return "A fogueira inicial não pode ser desmontada / Starting hearth cannot be dismantled"
	if not structures.has(id) or not _sites.has(id):
		return "Estrutura não encontrada / Structure not found"
	if not bool(structures[id].get("built", false)):
		return "Ainda não construída / Not built yet"
	var site: Node = _sites[id]
	if float(site.call("distance_to", builder)) > GameData.BUILD_REACH + 1.5:
		return "Longe demais para desmontar / Too far to dismantle"
	return ""


## Host: removes a player-built structure and refunds 50% of its build cost.
@rpc("any_peer", "call_local", "reliable")
func request_dismantle(id: String) -> void:
	if not multiplayer.is_server():
		return
	var player := player_for_peer(multiplayer.get_remote_sender_id())
	if player == null or bool(player.get("downed")):
		return
	if not dismantle_problem(id, player.global_position).is_empty():
		return
	var state: Dictionary = structures[id]
	var kind := str(state.get("kind", ""))
	var pos: Vector3 = (_sites[id] as Node3D).global_position
	var data: Dictionary = GameData.BUILDABLES.get(kind, {})
	var refund := GameData.dismantle_refund(kind)
	if raid_target == id:
		raid_target = ""
	structures.erase(id)
	var cap := stash_cap()
	var parts: PackedStringArray = []
	for res: String in refund:
		var amount := int(refund[res])
		var room := amount if res == "essence" else maxi(cap - int(stash.get(res, 0)), 0)
		var kept := mini(amount, room)
		stash[res] = int(stash.get(res, 0)) + kept
		if kept > 0:
			var label := str(GameData.RESOURCES[res]["name"]).get_slice(" / ", 0).to_lower()
			parts.append("+%d %s" % [kept, label])
	_fx_burst.rpc(pos + Vector3(0, 0.8, 0), Color(0.80, 0.60, 0.36), 22, 3.6)
	if not parts.is_empty():
		_fx_text.rpc(pos + Vector3(0, 1.8, 0), " · ".join(parts), "info")
	var display_name := str(data.get("name", kind)).split(" / ")[0]
	_rpc_event.rpc("built", "%s desmontada (50%% devolvido) / dismantled (50%% refunded)" % display_name)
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
	if waystone.call("has_checkpoint"):
		var checkpoint: Vector3 = waystone.call("checkpoint")
		if from.distance_to(checkpoint) < minf(best_dist, 36.0):
			return checkpoint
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
				mend += talent_stat(int(player.call("peer_id")), "repair_bonus")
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
			out.append({"id": id, "a": p, "b": p})
	return out


func damage_structure(id: String, amount: float) -> void:
	if not structures.has(id) or not structures[id]["built"] or not _sites.has(id):
		return
	var state: Dictionary = structures[id]
	amount *= 1.0 - minf(group_stat("structure_armor_pct"), 0.7)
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


## `aim` is the flat direction the hero faces; `target` the world point under the
## player's cursor (Vector3.INF when there is none). Projectiles fly from the
## hero's chest toward `target`, so enemies on a ledge or below a bank can be
## hit; the host validates it and limits the climb.
func resolve_attack(player: Node3D, step_index: int, origin: Vector3, aim: Vector3, target := Vector3.INF) -> void:
	if not running or not origin.is_finite() or not aim.is_finite():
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
			if not clear_line(origin + CHEST, enemy):
				continue # the blade stops at the tree, rock or wall
			var knock := rel.normalized() * float(step.get("knockback", 1.2)) * 3.0
			_hit_enemy(enemy, damage, player, knock, step_index % 3 == 2)
		# Melee swings also chop trees and shatter rocks in the arc.
		_damage_destructibles_in_arc(player, origin, aim, reach, half_arc)
		return
	var count := int(step.get("count", 1))
	var shooter := int(player.call("peer_id"))
	if count > 1:
		count += int(talent_stat(shooter, "volley_extra"))
	var pierce := int(talent_stat(shooter, "pierce"))
	var spread := float(step.get("spread", 0.0)) * (1.0 + 0.12 * maxf(count - int(step.get("count", 1)), 0))
	var speed := float(step.get("speed", 15.0))
	var reach := float(basic["range"])
	var muzzle := origin + Vector3(0, PROJECTILE_HEIGHT, 0)
	var shot := shot_direction(muzzle, aim, target)
	for i in count:
		var dir := shot
		if count > 1:
			dir = shot.rotated(Vector3.UP, deg_to_rad(spread) * (float(i) / (count - 1) - 0.5))
		var blocked := scenery_hit(muzzle, dir, reach)
		var clear := reach if blocked.is_empty() else float(blocked["distance"])
		var hits := _cast_ray_all(muzzle, dir, clear, 1 + pierce)
		var travel := clear
		for hit: Node3D in hits:
			travel = maxf(_along_ray(muzzle, dir, hit) - float(hit.get("radius")) * 0.5, 0.3)
			var proj_kind := str(step.get("projectile", "arrow"))
			var splash := float(step.get("splash", 0.0))
			_pending_hits.append({
				"time": _world_time + travel / speed, "enemy": hit, "damage": damage, "player": player,
				"splash": splash * (1.0 + talent_stat(shooter, "splash_pct")) if splash > 0.0 else 0.0,
				"slow": talent_stat(shooter, "orb_slow") if splash > 0.0 else 0.0,
				"heal": float(step.get("heal_on_hit", 0.0)),
				"knock": Vector3(dir.x, 0.0, dir.z).normalized() * 2.0, "projectile": proj_kind,
			})
		if hits.size() > 1 or hits.is_empty():
			travel = clear
		var proj := str(step.get("projectile", "arrow"))
		_fx_projectile.rpc(proj, muzzle, dir, speed, travel)
		if not blocked.is_empty() and (hits.is_empty() or hits.size() > 1):
			_fx_obstacle_impact(blocked["position"], proj, clear / speed)
			if i == 0:
				_damage_destructible_hit(player, blocked, clear / speed)


const PROJECTILE_HEIGHT := 1.1
## Physics layer of the scenery: terrain, trees, rocks, resource nodes and built
## structures. Players (2) and enemies (4) live on other layers.
const SCENERY_MASK := 1


## First piece of scenery a shot from `from` along `dir` meets within `reach`
## ({"distance", "position", "collider"}), or {} when the way is clear. Bodies
## of the structure `ignore_structure` (a tower shooting from its own top) and
## shapes the ray starts inside are skipped.
func scenery_hit(from: Vector3, dir: Vector3, reach: float, ignore_structure := "") -> Dictionary:
	if not is_inside_tree() or dir.length_squared() < 0.0001 or reach <= 0.0:
		return {}
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * reach, SCENERY_MASK)
	for _attempt in 4:
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return {}
		var collider: Object = hit.get("collider")
		if ignore_structure != "" and collider is Node and str((collider as Node).get_meta("structure_id", "")) == ignore_structure:
			var skip := query.exclude
			skip.append(hit["rid"])
			query.exclude = skip
			continue
		return {"distance": from.distance_to(hit["position"]), "position": hit["position"], "collider": collider, "shape": int(hit.get("shape", -1))}
	return {}


## Melee swings chip and fell trees or shatter rocks inside the swing arc.
func _damage_destructibles_in_arc(player: Node3D, origin: Vector3, aim: Vector3, reach: float, half_arc: float) -> void:
	var hit_budget := 2
	for node: Node in nearby_resources(origin):
		if hit_budget <= 0 or not is_instance_valid(node) or not (node is Node3D):
			break
		if bool(node.get("depleted")):
			continue
		var rel := (node as Node3D).global_position - origin
		if absf(rel.y) > 2.2:
			continue
		rel.y = 0.0
		var dist := rel.length()
		if dist > reach + 0.65:
			continue
		if dist > 0.35 and rad_to_deg(aim.angle_to(rel)) > half_arc:
			continue
		if node.has_method("hit_from_attack") and bool(node.call("hit_from_attack", player)):
			hit_budget -= 1
	if hit_budget > 0:
		var wilds := get_tree().get_first_node_in_group("wilds")
		if wilds != null and wilds.has_method("find_harvestables_in_arc"):
			for key: String in wilds.call("find_harvestables_in_arc", origin, aim, reach, half_arc, hit_budget):
				if bool(wilds.call("hit_from_server", key, player)):
					hit_budget -= 1
					if hit_budget <= 0:
						break


## Projectiles and spells that strike a tree or rock chip/destroy it on impact.
func _damage_destructible_hit(player: Node3D, blocked: Dictionary, delay: float) -> void:
	var collider: Object = blocked.get("collider")
	if collider == null or not (collider is Node):
		return
	var col_node := collider as Node
	var shape_idx := int(blocked.get("shape", -1))
	var apply_hit := func() -> void:
		if not is_inside_tree() or not running or not is_instance_valid(player):
			return
		if is_instance_valid(col_node) and col_node.has_meta("resource_node"):
			var rnode: Variant = col_node.get_meta("resource_node")
			if is_instance_valid(rnode) and rnode.has_method("hit_from_attack"):
				rnode.call("hit_from_attack", player)
			return
		var wilds := get_tree().get_first_node_in_group("wilds")
		if wilds != null and wilds.has_method("key_for_hit"):
			var key := str(wilds.call("key_for_hit", col_node, shape_idx))
			if not key.is_empty():
				wilds.call("hit_from_server", key, player)
	if delay <= 0.02 or not is_inside_tree():
		apply_hit.call()
	else:
		get_tree().create_timer(delay, false).timeout.connect(apply_hit)


## True when nothing solid (tree, rock, wall, structure, a rise of ground)
## stands between `from` and the body of `target` (an enemy or a hero).
## Every power that hurts, roots or taunts asks this, so none goes through walls.
func clear_line(from: Vector3, target: Node3D, ignore_structure := "") -> bool:
	# A standing hero is aimed at chest/head height: a waist-high prop (cooking
	# spit, fence, crate) is no cover, a wall, rock or trunk is.
	var to := target.global_position + Vector3(0, 1.3, 0)
	if target.get("radius") != null and not target.is_in_group("players"):
		to = _body_centre(target)
	return clear_point(from, to, ignore_structure)


func clear_point(from: Vector3, to: Vector3, ignore_structure := "") -> bool:
	var gap := to - from
	var length := gap.length()
	if length < 0.5:
		return true
	var hit := scenery_hit(from, gap / length, length, ignore_structure)
	return hit.is_empty() or float(hit["distance"]) >= length - 0.3


## Height effects are traced from: chest of a hero, a little off the ground
## for things that sit on it (traps, groves, frost).
const CHEST := Vector3(0, 1.0, 0)
const LOW := Vector3(0, 0.6, 0)


## Spark where a projectile hit a tree, rock or wall, timed with its flight.
func _fx_obstacle_impact(at: Vector3, projectile: String, delay: float) -> void:
	var kind := "spell_hit" if projectile in ["bolt", "orb"] else "thorn_hit" if projectile == "thorn" else "arrow_hit"
	if delay <= 0.02 or not is_inside_tree():
		_fx_pixel.rpc(at, kind)
		return
	get_tree().create_timer(delay, false).timeout.connect(func() -> void:
		if is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.is_server():
			_fx_pixel.rpc(at, kind))


## Farthest a shot may climb or dive, so a cursor on the sky or right under
## the hero never sends arrows straight up or into the ground.
const MAX_SHOT_PITCH_DEG := 50.0
## A target farther than this from the shooter is ignored (bad or forged input).
const MAX_AIM_DISTANCE := 90.0


## Direction of a shot from `muzzle`: toward `target` when it is a sane point,
## else along the flat `aim`. Always normalised; the pitch is limited.
func shot_direction(muzzle: Vector3, aim: Vector3, target: Vector3) -> Vector3:
	var flat := Vector3(aim.x, 0.0, aim.z)
	flat = flat.normalized() if flat.length_squared() > 0.0001 else Vector3.FORWARD
	if not target.is_finite() or target.distance_to(muzzle) > MAX_AIM_DISTANCE:
		return flat
	var to := target - muzzle
	var run := Vector2(to.x, to.z).length()
	if run < 0.6:
		# Cursor on the hero: keep the facing, nothing sensible to climb toward.
		return flat
	var heading := Vector3(to.x, 0.0, to.z) / run
	var pitch := clampf(atan2(to.y, run), -deg_to_rad(MAX_SHOT_PITCH_DEG), deg_to_rad(MAX_SHOT_PITCH_DEG))
	return (heading * cos(pitch) + Vector3.UP * sin(pitch)).normalized()


## Distance along the shot to the point closest to the enemy's body centre.
func _along_ray(muzzle: Vector3, dir: Vector3, enemy: Node3D) -> float:
	return (_body_centre(enemy) - muzzle).dot(dir)


func _body_centre(enemy: Node3D) -> Vector3:
	return enemy.global_position + Vector3(0, 0.6 + float(enemy.get("radius")) * 0.6, 0)


## Whether a shot from `muzzle` along `dir` passes through the enemy's body (a
## standing cylinder): returns the distance along the shot, or -1 on a miss.
func _shot_meets(muzzle: Vector3, dir: Vector3, reach: float, enemy: Node3D) -> float:
	var radius := float(enemy.get("radius"))
	var rel := _body_centre(enemy) - muzzle
	var t := rel.dot(dir)
	if t < 0.0 or t - radius > reach:
		return -1.0
	var miss := rel - dir * t
	if Vector2(miss.x, miss.z).length() > radius + 0.3:
		return -1.0
	if absf(miss.y) > 0.6 + radius * 0.6 + 0.45:
		return -1.0
	return t


## Up to `limit` enemies along a shot, nearest first (piercing arrows). The
## shot starts at `muzzle` (chest height) and may climb or dive.
func _cast_ray_all(muzzle: Vector3, dir: Vector3, reach: float, limit: int) -> Array[Node3D]:
	var found: Array = []
	for enemy: Node3D in get_enemies():
		var t := _shot_meets(muzzle, dir, reach, enemy)
		if t >= 0.0:
			found.append([t, enemy])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array[Node3D] = []
	for entry: Array in found.slice(0, maxi(limit, 1)):
		out.append(entry[1])
	return out


func _cast_ray(muzzle: Vector3, dir: Vector3, reach: float) -> Node3D:
	var hits := _cast_ray_all(muzzle, dir, reach, 1)
	return hits[0] if not hits.is_empty() else null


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
			_fx_ring.rpc(at, splash, Color(0.6, 0.9, 1.0, 0.9))
			_fx_pixel.rpc(at + Vector3(0, 0.5, 0), "spell_hit")
			for other: Node3D in get_enemies():
				if other != enemy and other.global_position.distance_to(at) <= splash and clear_line(at + LOW, other):
					_hit_enemy(other, float(hit["damage"]) * 0.6, player, Vector3.ZERO, false, "spell_hit")
					if float(hit.get("slow", 0.0)) > 0.0 and is_instance_valid(other):
						other.call("apply_slow", float(hit["slow"]))
			if float(hit.get("slow", 0.0)) > 0.0 and is_instance_valid(enemy) and enemy.call("is_alive"):
				enemy.call("apply_slow", float(hit["slow"]))
		if float(hit["heal"]) > 0.0 and player != null:
			player.call("heal_from_server", float(hit["heal"]) + talent_stat(int(player.call("peer_id")), "heal_on_hit_bonus"))
	_pending_hits = remaining


func _hit_enemy(enemy: Node3D, damage: float, player: Node3D, knock: Vector3, big := false, fx_kind := "") -> void:
	var at := enemy.global_position + Vector3(0, 1.2, 0)
	var crit := false
	if is_instance_valid(player) and player.is_in_group("players"):
		var bonus := _power_hit(player, enemy)
		damage *= float(bonus["mult"])
		crit = bool(bonus["crit"])
		if not crit:
			var roll := RpgRandom.roll_combat_damage(_rpg_rng, damage, float(daily_omen.get("crit_bonus", 0.0)))
			damage = float(roll["damage"])
			crit = bool(roll["crit"])
	_fx_text.rpc(at, ("CRÍTICO %d!" if crit else "%d") % int(round(damage)), "damage")
	_fx_hit.rpc(at - Vector3(0, 0.55, 0), big or crit, player.get_path() if is_instance_valid(player) else NodePath(), fx_kind)
	if player != null:
		enemy.set_meta("last_hitter", player)
	var killed: bool = enemy.call("take_damage", damage, player, knock)
	if killed and is_instance_valid(player) and player.is_in_group("players"):
		_on_power_kill(player)


func resolve_special(player: Node3D, origin: Vector3, aim: Vector3) -> void:
	if not running or not origin.is_finite() or not aim.is_finite():
		return
	var kit := GameData.class_kit(str(player.get("class_id")))
	var special: Dictionary = kit["special"]
	var perks := GameData.race_perks(str(player.get("race_id")))
	var mult := float(perks.get("damage_mult", 1.0)) * gear_stat(player, "damage_mult", 1.0)
	aim.y = 0.0
	aim = aim.normalized() if aim.length_squared() > 0.0001 else Vector3.FORWARD
	match str(special["id"]):
		"war_cry":
			var crier := int(player.call("peer_id"))
			var radius := float(special["radius"]) * (1.0 + talent_stat(crier, "cry_radius_pct"))
			_fx_ring.rpc(origin, radius, Color(1.0, 0.8, 0.35, 0.9))
			for enemy: Node3D in get_enemies():
				if enemy.global_position.distance_to(origin) <= radius and clear_line(origin + CHEST, enemy):
					enemy.call("apply_taunt", player, float(special["taunt"]) + talent_stat(crier, "cry_taunt"))
					_hit_enemy(enemy, float(special["damage"]) * mult, player, Vector3.ZERO)
			player.call("buff_from_server", "guard", float(special["guard"]) + talent_stat(crier, "cry_guard"))
			var cry_heal := talent_stat(crier, "cry_heal")
			var rally := talent_stat(crier, "cry_rally")
			for ally: Node in get_tree().get_nodes_in_group("players"):
				if not ally.call("is_alive") or (ally as Node3D).global_position.distance_to(origin) > radius:
					continue
				if cry_heal > 0.0:
					ally.call("heal_from_server", cry_heal)
				if rally > 0.0:
					_rally[int(ally.call("peer_id"))] = {"until": _world_time + Talents.RALLY_SECONDS, "pct": rally}
					_fx_pixel.rpc((ally as Node3D).global_position + Vector3(0, 0.3, 0), "rally")
		"frost_nova":
			var caster := int(player.call("peer_id"))
			var radius := float(special["radius"]) * (1.0 + talent_stat(caster, "nova_radius_pct"))
			mult *= 1.0 + talent_stat(caster, "nova_damage_pct")
			_fx_ring.rpc(origin, radius, Color(0.55, 0.9, 1.0, 0.95))
			_fx_burst.rpc(origin + Vector3(0, 0.4, 0), Color(0.7, 0.95, 1.0), 36, 6.0)
			for enemy: Node3D in get_enemies():
				if enemy.global_position.distance_to(origin) <= radius + float(enemy.get("radius")) and clear_line(origin + CHEST, enemy):
					enemy.call("apply_slow", float(special["slow"]) + talent_stat(caster, "nova_slow"))
					_hit_enemy(enemy, float(special["damage"]) * mult, player, (enemy.global_position - origin).normalized() * 4.0)
		"snare_trap":
			_trap_counter += 1
			# Thrown 2.2 m ahead, but never into or past a tree, rock or wall.
			var toss := 2.2
			var stop := scenery_hit(origin + LOW, aim, toss)
			if not stop.is_empty():
				toss = maxf(float(stop["distance"]) - 0.6, 0.0)
			var pos := WorldTerrain.snap(origin + aim * toss)
			var trapper := int(player.call("peer_id"))
			var trap := {"pos": pos, "radius": float(special["radius"]),
				"damage": float(special["damage"]) * mult * (1.0 + talent_stat(trapper, "trap_damage_pct")),
				"root": float(special["root"]) + talent_stat(trapper, "trap_root"),
				"splash": talent_stat(trapper, "trap_splash"),
				"until": _world_time + float(special["lifetime"]), "player": player}
			_traps[_trap_counter] = trap
			_fx_trap.rpc(_trap_counter, pos, true)
		"grove":
			var druid := int(player.call("peer_id"))
			var duration := float(special["duration"]) + talent_stat(druid, "grove_duration")
			var grove_radius := float(special["radius"]) * (1.0 + talent_stat(druid, "grove_radius_pct"))
			_groves.append({"pos": origin, "radius": grove_radius,
				"hps": float(special["heal_per_second"]) * (1.0 + talent_stat(druid, "grove_heal_pct")),
				"until": _world_time + duration, "tick": 0.0, "player": player,
				"guard": talent_stat(druid, "grove_guard") > 0.0, "revive": talent_stat(druid, "grove_revive") > 0.0,
				"thorns": talent_stat(druid, "grove_thorns"), "root": talent_stat(druid, "grove_root") > 0.0, "rooted": {}})
			_fx_grove.rpc(origin, grove_radius, duration)
			if talent_stat(druid, "bear") > 0.0:
				_become_bear(player)
			if talent_stat(druid, "spirit") > 0.0:
				spirits.call("summon", player)


func technique_learning_problem(peer: int, at: Vector3) -> String:
	if not running or not waystone.call("has_checkpoint"):
		return "Restaure as Ruínas do Marco / Restore the Waystone Ruins"
	if bool(survival.call("status", peer)["technique"]):
		return "Técnica aprendida / Technique learned"
	if at.distance_to(GameData.HEARTH_POS) > 3.6:
		return "Volte à fogueira inicial / Return to the starting campfire"
	return ""


func note_evade(player: Node3D, action: String) -> void:
	if not multiplayer.is_server() or not running:
		return
	var class_id: String = player.get("class_id")
	if (class_id == "ranger" and action == "dodge_roll") or (class_id == "arcanist" and action == "dodge_blink"):
		_recent_evades[int(player.call("peer_id"))] = {"pos": player.global_position, "until": _world_time + 2.0}
	var peer := int(player.call("peer_id"))
	if action == "dodge_blink" and talent_stat(peer, "blink_power") > 0.0:
		_ambush[peer] = _world_time + Talents.SMOKE_SECONDS
	if talent_stat(peer, "smoke") > 0.0:
		_ambush[peer] = _world_time + Talents.SMOKE_SECONDS
		_fx_pixel.rpc(player.global_position + Vector3(0, 0.5, 0), "smoke")
		for enemy: Node3D in get_enemies():
			enemy.call("lose_player", player, 1.6)


@rpc("any_peer", "call_local", "reliable")
func request_technique(aim: Vector3, target := Vector3.INF) -> void:
	if not multiplayer.is_server() or not running or not aim.is_finite():
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := player_for_peer(peer)
	if player == null or not player.call("is_alive") or not survival.call("status", peer)["technique"]:
		return
	if _world_time < float(_technique_ready_at.get(peer, 0.0)):
		return
	var class_id: String = player.get("class_id")
	var evaded: Dictionary = _recent_evades.get(peer, {})
	if class_id in ["arcanist", "ranger"] and _world_time > float(evaded.get("until", -1.0)):
		return
	var cooldown: float = float(GameData.TECHNIQUES[class_id]["cooldown"]) * (1.0 - talent_stat(peer, "technique_cd_pct"))
	_technique_ready_at[peer] = _world_time + cooldown
	_recent_evades.erase(peer)
	aim.y = 0.0
	aim = aim.normalized() if aim.length_squared() > 0.0001 else Vector3.FORWARD
	_cast_technique(class_id, player, aim, evaded, target)
	player.rpc_id(peer, "_technique_started", cooldown)


func _cast_technique(class_id: String, player: Node3D, aim: Vector3, evade: Dictionary, target := Vector3.INF) -> void:
	var origin := player.global_position
	match class_id:
		"guardian":
			for ally: Node3D in get_tree().get_nodes_in_group("players"):
				var offset := ally.global_position - origin
				if ally.call("is_alive") and offset.length() <= 4.4 and aim.dot(offset) <= 0.45:
					ally.call("buff_from_server", "guard", 3.0)
			_fx_pixel.rpc(origin + Vector3.UP * 0.35, "brado")
			_fx_ring.rpc(origin, 4.4, Color("#e7b65a"))
		"arcanist":
			var start: Vector3 = evade["pos"]
			_frost_fields.append({"pos": start, "until": _world_time + 3.2})
			_fx_pixel.rpc(start + Vector3.UP * 0.24, "frost_nova")
			_fx_grove.rpc(start, 2.9, 3.2, Color("#80cffa"))
		"ranger":
			var reach := 15.0
			var elevated := origin + Vector3.UP * 1.05
			var shot := shot_direction(elevated, aim, target)
			var obstruction := scenery_hit(elevated, shot, reach)
			if not obstruction.is_empty():
				reach = float(obstruction["distance"])
				_fx_obstacle_impact(obstruction["position"], "arrow", reach / 26.0)
			var hit := _cast_ray(elevated, shot, reach)
			var travel := reach
			if hit != null:
				travel = maxf(_along_ray(elevated, shot, hit) - float(hit.get("radius")) * 0.5, 0.3)
				var perks := GameData.race_perks(player.get("race_id"))
				var damage := 44.0 * float(perks.get("damage_mult", 1.0)) * gear_stat(player, "damage_mult", 1.0)
				_pending_hits.append({"time": _world_time + travel / 26.0, "enemy": hit, "damage": damage, "player": player,
					"splash": 0.0, "heal": 0.0, "knock": aim * 6.0, "projectile": "arrow"})
			_fx_projectile.rpc("tower_arrow", elevated, shot, 26.0, travel)
			_fx_pixel.rpc(elevated + aim * 0.6, "ranger_mark")
		"druid":
			for enemy: Node3D in get_enemies():
				if enemy.global_position.distance_to(origin) <= 4.1 and clear_line(origin + LOW, enemy):
					enemy.call("apply_root", 2.1)
			_groves.append({"pos": origin, "radius": 4.1, "hps": 7.0, "until": _world_time + 3.0, "tick": 0.0})
			_fx_pixel.rpc(origin + Vector3.UP * 0.2, "grove")
			_fx_pixel.rpc(origin + Vector3.UP * 0.05, "roots")
			_fx_grove.rpc(origin, 4.1, 3.0)


func _process_frost_fields() -> void:
	if _frost_fields.is_empty():
		return
	var enemies := get_enemies()
	for i in range(_frost_fields.size() - 1, -1, -1):
		var field := _frost_fields[i]
		if _world_time >= float(field["until"]):
			_frost_fields.remove_at(i)
			continue
		for enemy: Node3D in enemies:
			if enemy.global_position.distance_to(field["pos"]) <= 2.9 and clear_line(field["pos"] + LOW, enemy):
				enemy.call("apply_slow", 0.7)


func _process_traps() -> void:
	for id in _traps.keys():
		var trap: Dictionary = _traps[id]
		var triggered := false
		for enemy: Node3D in get_enemies():
			if enemy.global_position.distance_to(trap["pos"]) <= float(trap["radius"]) and clear_line(trap["pos"] + LOW, enemy):
				triggered = true
				break
		if triggered:
			var reach := float(trap["radius"]) + 0.8 + float(trap.get("splash", 0.0))
			_fx_ring.rpc(trap["pos"], reach - 0.2, Color(0.9, 0.75, 0.4, 0.9))
			_fx_pixel.rpc(trap["pos"] + Vector3(0, 0.35, 0), "trap_snap")
			var owner_player: Node3D = trap["player"] if is_instance_valid(trap["player"]) else null
			for enemy: Node3D in get_enemies():
				if enemy.global_position.distance_to(trap["pos"]) <= reach and clear_line(trap["pos"] + LOW, enemy):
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
				if player.global_position.distance_to(grove["pos"]) > float(grove["radius"]):
					continue
				if player.call("is_alive"):
					player.call("heal_from_server", float(grove["hps"]) * 0.5)
					if grove.get("guard", false):
						player.call("buff_from_server", "guard", 0.6)
				elif grove.get("revive", false) and bool(player.get("downed")):
					player.rpc_id(player.get_multiplayer_authority(), "revive")
			_grove_on_enemies(grove)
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
	var top := tower.global_position + Vector3(0, 3.6, 0)
	for enemy: Node3D in get_enemies():
		var dist := enemy.global_position.distance_to(tower.global_position)
		if dist >= best_dist:
			continue
		# Trees, rocks and walls hide enemies from the archer on top.
		var aim_at := enemy.global_position + Vector3(0, 0.8, 0)
		var sight := scenery_hit(top, aim_at - top, top.distance_to(aim_at) - float(enemy.get("radius")) * 0.5, id)
		if not sight.is_empty():
			continue
		best_dist = dist
		best = enemy
	if best == null:
		_tower_timers[id] = 0.3
		return
	_tower_timers[id] = float(data["rate"]) * (1.0 - minf(group_stat("tower_rate_pct"), 0.6))
	var from := tower.global_position + Vector3(0, 3.6, 0)
	var to := best.global_position + Vector3(0, 0.8, 0)
	var speed := 20.0
	_fx_projectile.rpc("tower_arrow", from, (to - from).normalized(), speed, from.distance_to(to))
	_pending_hits.append({"time": _world_time + from.distance_to(to) / speed, "enemy": best, "damage": float(data["damage"]) * (1.0 + group_stat("tower_damage_pct")),
		"player": null, "splash": 0.0, "heal": 0.0, "knock": Vector3.ZERO})


# --- Objectives (evaluated on every peer from the synced state) ------------------------

func evaluate_objectives() -> Array:
	var plan := GameData.day_plan(day)
	var out: Array = []
	var objectives: Array = plan["objectives"]
	if expedition:
		var mission: Dictionary = campaign.call("current_mission")
		objectives = mission.get("objectives", []) if not mission.is_empty() else GameData.EXPLORATION_GOALS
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
			"waystone":
				done = bool(waystone.call("has_checkpoint"))
			"flag":
				done = bool(campaign.call("has_flag", str(objective.get("flag", ""))))
		out.append({"text": objective["text"], "done": done, "progress": progress, "type": objective["type"]})
	return out


func _check_objectives() -> void:
	if expedition and _advance_campaign():
		return
	var list := evaluate_objectives()
	for i in list.size():
		var objective: Dictionary = list[i]
		if objective["done"] and not _done_objectives.has(i) and objective["type"] != "survive":
			_done_objectives[i] = true
			_rpc_event.rpc("objective", "Objetivo concluído: %s" % str(objective["text"]).split(" / ")[0])


## Anfitrião: passa para a próxima missão da campanha quando todos os objetivos
## da atual estão feitos (ou ela ainda é "pending"). Num mundo antigo, várias
## missões já cumpridas passam de uma vez. Devolve true se a missão mudou.
func _advance_campaign() -> bool:
	if not multiplayer.is_server() or not running:
		return false
	var before := int(campaign.get("step"))
	var outro := ""
	var finished := ""
	var guard := 0
	while guard < Campaign.MAX_STEP:
		guard += 1
		var mission: Dictionary = campaign.call("current_mission")
		if mission.is_empty():
			break
		if not bool(mission.get("pending", false)):
			var objectives: Array = mission.get("objectives", [])
			if objectives.is_empty():
				break
			var all_done := true
			for objective: Dictionary in evaluate_objectives():
				all_done = all_done and bool(objective["done"])
			if not all_done:
				break
			grant_xp(int(mission.get("xp", 0)))
			if mission.has("flag"):
				campaign.call("set_flag", str(mission["flag"]))
			outro = str(mission.get("outro", ""))
			finished = str(mission["title"])
		campaign.call("set_step", int(campaign.get("step")) + 1)
	if int(campaign.get("step")) == before:
		return false
	_done_objectives.clear()
	var next: Dictionary = campaign.call("current_mission")
	# Um aviso só: a fala de encerramento, se houver, senão a próxima missão.
	if not outro.is_empty():
		_rpc_event.rpc("campaign", "Missão concluída: %s / %s" % [finished, outro])
	elif not next.is_empty():
		_rpc_event.rpc("campaign", "Nova missão: %s / %s" % [str(next["title"]), str(next.get("intro", ""))])
	elif not finished.is_empty():
		_rpc_event.rpc("campaign", "Missão concluída: %s" % finished)
	_dirty = true
	return true


# --- Sync -------------------------------------------------------------------------

func _state_dict() -> Dictionary:
	return {
		"day": day, "phase": phase, "phase_time": phase_time, "phase_length": phase_length,
		"running": running, "stash": stash, "collected": collected, "structures": structures,
		"hearth_hp": hearth_hp, "hearth_max": hearth_max, "boss_defeated": boss_defeated, "gear": gear,
		"equipped_armor": equipped_armor, "equipped_gear": equipped_gear, "buffs": buffs, "progress": progress,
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
	equipped_armor = state.get("equipped_armor", {})
	equipped_gear = state.get("equipped_gear", {})
	buffs = state.get("buffs", {})
	progress = state.get("progress", {})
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


@rpc("authority", "call_remote", "reliable")
func _sync_wilds(depleted_keys: Array) -> void:
	var wilds := get_tree().get_first_node_in_group("wilds")
	if wilds != null and wilds.has_method("apply_depleted"):
		wilds.call("apply_depleted", depleted_keys)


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
		var target := GameData.RIFTS[i] if raid_target.is_empty() else _raid_origin + GameData.RIFTS[i] * 0.66
		_rifts[i].position = WorldTerrain.snap(target)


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
func _fx_grove(pos: Vector3, radius: float, duration: float, color := Color(0.56, 0.86, 0.38, 0.9)) -> void:
	Telegraph.spawn(_fx_root, "circle", pos, 0.0, {"radius": radius, "color": color}, duration, true)
	var frost := color.b > color.g
	for i in int(duration * 2.0):
		get_tree().create_timer(i * 0.5).timeout.connect(func() -> void:
			if not running or not is_instance_valid(_fx_root):
				return
			PixelFx.emit(_fx_root, pos + Vector3(randf_range(-1.4, 1.4), 0.15, randf_range(-1.4, 1.4)), "blink" if frost else "grove")
		)
	Fx.ring(_fx_root, pos, radius, color, 0.7)


# --- Levels and powers (scripts/game/talents.gd) ---------------------------------

func player_class(peer_id: int) -> String:
	return str(NetworkManager.get_player_info(peer_id).get("character", {}).get("class", ""))


func xp_of(peer_id: int) -> int:
	return int(progress.get(peer_id, {}).get("xp", 0))


func talents_of(peer_id: int) -> Dictionary:
	return progress.get(peer_id, {}).get("talents", {})


func level_of(peer_id: int) -> int:
	return Talents.level_for(xp_of(peer_id))


## One stat summed over a player's learned powers (0 when none).
func talent_stat(peer_id: int, stat: String) -> float:
	if not progress.has(peer_id):
		return 0.0
	return Talents.stat(player_class(peer_id), talents_of(peer_id), stat)


## Group powers: the best value any player in the room has.
func group_stat(stat: String) -> float:
	var best := 0.0
	for peer_id: int in progress:
		best = maxf(best, talent_stat(peer_id, stat))
	return best


## Experience is shared: every player in the room gets the same amount.
func grant_xp(amount: int) -> void:
	if not multiplayer.is_server() or amount <= 0:
		return
	for peer_id: int in progress:
		var before := level_of(peer_id)
		progress[peer_id]["xp"] = xp_of(peer_id) + amount
		var after := level_of(peer_id)
		if after > before:
			var text := "Nível %d! +%d ponto de poder (P) / Level %d! +%d power point (P)" % [after, after - before, after, after - before]
			_rpc_event.rpc_id(peer_id, "levelup", text)
	_dirty = true


## Damage multiplier and critical roll from powers for one hit.
func _power_hit(player: Node3D, enemy: Node3D) -> Dictionary:
	var peer := int(player.call("peer_id"))
	var mult := 1.0
	# Lookout aura: the best one among players near the attacker (self included).
	var aura := 0.0
	for other: Node in get_tree().get_nodes_in_group("players"):
		if (other as Node3D).global_position.distance_to(player.global_position) <= Talents.AURA_RADIUS:
			aura = maxf(aura, talent_stat(int(other.call("peer_id")), "ally_damage_pct"))
	mult *= 1.0 + aura
	if float(enemy.get("_rooted")) > 0.0:
		mult *= 1.0 + group_stat("rooted_vuln_pct")
	if enemy.get("_target_player") != player:
		mult *= 1.0 + talent_stat(peer, "backstab_pct")
	var max_hp := maxf(float(enemy.get("max_health")), 1.0)
	if float(enemy.get("health")) / max_hp < Talents.EXECUTE_BELOW:
		mult *= 1.0 + talent_stat(peer, "execute_pct")
	if float(player.get("health")) < float(player.get("max_health")) * Talents.LOW_HEALTH:
		mult *= 1.0 + talent_stat(peer, "low_hp_damage_pct")
	var rally: Dictionary = _rally.get(peer, {})
	if _world_time < float(rally.get("until", -1.0)):
		mult *= 1.0 + float(rally["pct"])
	if float(enemy.get("_slow")) > 0.0:
		mult *= 1.0 + group_stat("chilled_vuln_pct")
	if _world_time < float(_bear_until.get(peer, -1.0)):
		mult *= 1.0 + Talents.BEAR_DAMAGE
	if _world_time < float(_ambush.get(peer, -1.0)):
		mult *= 1.6
		_ambush.erase(peer)
	var crit := randf() < talent_stat(peer, "crit_chance")
	if crit:
		mult *= 2.0
	return {"mult": mult, "crit": crit}


func _on_power_kill(player: Node3D) -> void:
	var heal := talent_stat(int(player.call("peer_id")), "kill_heal")
	if heal <= 0.0:
		return
	for other: Node in get_tree().get_nodes_in_group("players"):
		if other.call("is_alive") and (other as Node3D).global_position.distance_to(player.global_position) <= Talents.AURA_RADIUS:
			other.call("heal_from_server", heal)


func learn_problem(peer_id: int, node_id: String) -> String:
	if not running or not progress.has(peer_id):
		return "Sem partida / No session"
	var class_id := player_class(peer_id)
	if not Talents.has_tree(class_id):
		return "Árvore em breve / Tree coming soon"
	return Talents.learn_problem(class_id, xp_of(peer_id), talents_of(peer_id), node_id)


@rpc("any_peer", "call_local", "reliable")
func request_learn(node_id: String) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	if not learn_problem(peer, node_id).is_empty():
		return
	var talents: Dictionary = (talents_of(peer) as Dictionary).duplicate()
	talents[node_id] = int(talents.get(node_id, 0)) + 1
	progress[peer]["talents"] = talents
	var player := player_for_peer(peer)
	if player != null:
		_fx_pixel.rpc(player.global_position + Vector3(0, 1.1, 0), "build")
	_dirty = true


func respec_problem(peer_id: int, at: Vector3) -> String:
	if not running or not progress.has(peer_id):
		return "Sem partida / No session"
	if (talents_of(peer_id) as Dictionary).is_empty():
		return "Nada para refazer / Nothing to reset"
	if at.distance_to(GameData.HEARTH_POS) > Talents.RESPEC_RADIUS:
		return "Volte à fogueira inicial / Return to the starting campfire"
	if not can_afford(Talents.RESPEC_COST):
		return "Faltam %d de essência / Need %d essence" % [Talents.RESPEC_COST["essence"], Talents.RESPEC_COST["essence"]]
	return ""


@rpc("any_peer", "call_local", "reliable")
func request_respec() -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := player_for_peer(peer)
	if player == null or not respec_problem(peer, player.global_position).is_empty():
		return
	_pay(Talents.RESPEC_COST)
	progress[peer]["talents"] = {}
	_fx_burst.rpc(player.global_position + Vector3(0, 0.8, 0), Color(1.0, 0.85, 0.5), 20, 3.0)
	_dirty = true

## Thorns, and roots on entry, for enemies inside a grove (one tick).
func _grove_on_enemies(grove: Dictionary) -> void:
	var thorns := float(grove.get("thorns", 0.0))
	if thorns <= 0.0 and not grove.get("root", false):
		return
	var owner: Node3D = grove["player"] if is_instance_valid(grove.get("player")) else null
	var rooted: Dictionary = grove["rooted"]
	for enemy: Node3D in get_enemies():
		if enemy.global_position.distance_to(grove["pos"]) > float(grove["radius"]) + float(enemy.get("radius")):
			continue
		if not clear_line(grove["pos"] + LOW, enemy):
			continue
		if grove.get("root", false) and not rooted.has(enemy.get_instance_id()):
			rooted[enemy.get_instance_id()] = true
			enemy.call("apply_root", 1.5)
			_fx_pixel.rpc(enemy.global_position + Vector3(0, 0.1, 0), "roots")
		if thorns > 0.0 and owner != null:
			_hit_enemy(enemy, thorns * 0.5, owner, Vector3.ZERO, false, "thorn_hit")


## Druid bear form: damage taken down on the player's side, damage up here.
func _become_bear(player: Node3D) -> void:
	var peer := int(player.call("peer_id"))
	var seconds := Talents.BEAR_LONG_SECONDS if talent_stat(peer, "bear_long") > 0.0 else Talents.BEAR_SECONDS
	_bear_until[peer] = _world_time + seconds
	player.call("buff_from_server", "bear", seconds)
	if talent_stat(peer, "bear_long") > 0.0:
		player.call("heal_from_server", 30.0)
	if talent_stat(peer, "bear_roar") > 0.0:
		_fx_ring.rpc(player.global_position, 6.0, Color(0.6, 0.45, 0.25, 0.9))
		for enemy: Node3D in get_enemies():
			if enemy.global_position.distance_to(player.global_position) <= 6.0 and clear_line(player.global_position + CHEST, enemy):
				enemy.call("apply_taunt", player, 3.0)
		for ally: Node in get_tree().get_nodes_in_group("players"):
			if ally != player and ally.call("is_alive") and (ally as Node3D).global_position.distance_to(player.global_position) <= Talents.AURA_RADIUS:
				ally.call("buff_from_server", "guard", 2.0)

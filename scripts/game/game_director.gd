extends Node3D
## Runs the survival loop on the host: day/night clock, shared stash, camp
## structures, objectives, night waves, player attacks and specials. Clients
## receive the state through RPCs and only draw it.

const GameData = preload("res://scripts/game/game_data.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const Telegraph = preload("res://scripts/combat/telegraph.gd")
const BuildSite = preload("res://scripts/world/build_site.gd")
const Rift = preload("res://scripts/world/rift.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const ENEMY_SCENE: PackedScene = preload("res://scenes/enemies/enemy.tscn")

signal state_changed
signal event_raised(kind: String, text: String)

@export_group("Clock / Relógio (segundos)")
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

var _sites := {}
var _rifts: Array[Node3D] = []
var _spawn_queue: Array = []
var _enemy_counter := 0
var _dirty := false
var _world_time := 0.0
var _sync_timer := 0.0
var _clock_timer := 0.0
var _tower_timer := 0.0
var _pending_hits: Array = []
var _traps := {}
var _trap_visuals := {}
var _trap_counter := 0
var _groves: Array = []
var _day_raid_done := false
var _done_objectives := {}
var _fx_root: Node3D

@onready var _enemies_root: Node3D = $Enemies
@onready var _enemy_spawner: MultiplayerSpawner = $EnemySpawner
@onready var _sites_root: Node3D = $CampStructures
@onready var _campfire: Node = get_node_or_null("../StarterClearing/Camp/Fire")


func _enter_tree() -> void:
	add_to_group("director")


func _ready() -> void:
	_fx_root = self
	_enemy_spawner.spawn_function = _spawn_enemy
	for id: String in GameData.STRUCTURES:
		var site: Node3D = BuildSite.new()
		_sites_root.add_child(site)
		site.call("setup", id, GameData.STRUCTURES[id], self)
		_sites[id] = site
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


# --- Session lifecycle ------------------------------------------------------------

func _on_session_started(is_host: bool) -> void:
	if is_host:
		_reset_state()
		running = true
		_enter_phase("day")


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


func _on_player_joined(peer_id: int, _info: Dictionary) -> void:
	if not multiplayer.is_server() or peer_id == 1:
		return
	_sync_state.rpc_id(peer_id, _state_dict())
	var resources := {}
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		resources[str(node.get_path())] = node.call("state")
	_sync_resources.rpc_id(peer_id, resources)
	_rpc_rifts.rpc_id(peer_id, phase in ["dusk", "night"])
	for trap_id in _traps:
		_fx_trap.rpc_id(peer_id, trap_id, _traps[trap_id]["pos"], true)


func _reset_state() -> void:
	day = 1
	phase = "lobby"
	phase_time = 0.0
	phase_length = 1.0
	_world_time = 0.0
	running = false
	stash = {"wood": 0, "stone": 0, "essence": 0}
	collected = {"wood": 0, "stone": 0, "essence": 0}
	structures = {}
	for id: String in GameData.STRUCTURES:
		structures[id] = {"built": false, "hp": 0.0}
	hearth_max = hearth_base_health
	hearth_hp = hearth_max
	boss_defeated = false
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
			if day >= 2 and not _day_raid_done and phase_time > phase_length * 0.45:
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
			collected = {"wood": 0, "stone": 0, "essence": 0}
			boss_defeated = false
			_day_raid_done = false
			_done_objectives.clear()
			for node in get_tree().get_nodes_in_group("resource_nodes"):
				node.call("regrow")
			var plan := GameData.day_plan(day)
			_rpc_event.rpc("day", str(plan["title"]))
		"dusk":
			phase_length = dusk_length
			_rpc_rifts.rpc(true)
			_rpc_event.rpc("dusk", "As fendas se abrem... a noite está chegando! / The rifts open... night is coming!")
		"night":
			phase_length = night_length + night_growth * (day - 1)
			_build_wave()
			_rpc_event.rpc("night", "A NOITE CHEGOU — defendam a fogueira! / NIGHT FALLS — defend the hearth!")
		"dawn":
			phase_length = dawn_length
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
	return running and phase == "day" and time_left() > 20.0 and _day_tasks_done()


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
			_enemy_counter += 1
			_enemy_spawner.spawn({"kind": entry["kind"], "pos": rift.global_position + jitter, "id": _enemy_counter})
			if entry["kind"] == "troll":
				_rpc_event.rpc("boss", "O TROLL DAS FENDAS EMERGIU! / THE RIFT TROLL HAS EMERGED!")
		else:
			remaining.append(entry)
	_spawn_queue = remaining


func _spawn_enemy(data: Variant) -> Node:
	var payload: Dictionary = data
	var enemy := ENEMY_SCENE.instantiate()
	enemy.name = "E%d" % int(payload.get("id", 0))
	enemy.set("kind", str(payload.get("kind", "wolf")))
	enemy.position = payload.get("pos", Vector3.ZERO)
	return enemy


func enemy_killed(enemy: Node3D) -> void:
	var kind: String = enemy.get("kind")
	var data: Dictionary = GameData.ENEMIES.get(kind, {})
	var essence := int(data.get("essence", 1))
	_fx_burst.rpc(enemy.global_position + Vector3(0, 0.6, 0), Color(0.75, 0.5, 1.0), 20 if not data.get("boss", false) else 60, 3.5)
	add_resource("essence", essence, enemy.global_position + Vector3(0, 1.4, 0))
	if data.get("boss", false):
		boss_defeated = true
		_rpc_event.rpc("victory", "O Troll das Fendas caiu! / The Rift Troll has fallen!")
		_dirty = true


# --- Stash, structures and hearth ------------------------------------------------

func add_resource(res: String, amount: int, at: Vector3) -> void:
	if amount <= 0:
		return
	stash[res] = int(stash.get(res, 0)) + amount
	collected[res] = int(collected.get(res, 0)) + amount
	var names := {"wood": "madeira", "stone": "pedra", "essence": "essência"}
	_fx_text.rpc(at, "+%d %s" % [amount, names.get(res, res)], res)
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
	return int(perks.get("wood_bonus", 0)) if res == "wood" else int(perks.get("stone_bonus", 0))


func player_for_peer(peer_id: int) -> Node3D:
	for player: Node in get_tree().get_nodes_in_group("players"):
		if player.name == str(peer_id):
			return player
	return null


func handle_site_request(id: String, action: String, sender: int) -> void:
	if not running or not _sites.has(id):
		return
	var site: Node = _sites[id]
	var data: Dictionary = GameData.STRUCTURES[id]
	var player := player_for_peer(sender)
	if player == null or float(site.call("distance_to", player.global_position)) > float(site.call("interaction_radius")) + 1.2:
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
				state["hp"] = minf(float(state["hp"]) + 40.0, float(data["health"]))
			_pay({"wood": 1})
			_fx_text.rpc((site as Node3D).global_position + Vector3(0, 1.8, 0), "+reparo", "heal")
		"call_night":
			if can_call_night():
				_rpc_event.rpc("warning", "O grupo chamou a noite! / The group calls the night!")
				_enter_phase("dusk")
	structures[id] = state
	_dirty = true


## Built structures the creatures can attack: walls as segments, others as points.
func structure_targets() -> Array:
	var out: Array = []
	for id: String in structures:
		if id == "hearth" or not structures[id]["built"]:
			continue
		var site: Node = _sites[id]
		if GameData.STRUCTURES[id]["kind"] == "wall":
			var seg: Array = site.call("segment")
			out.append({"id": id, "a": seg[0], "b": seg[1]})
		else:
			var p: Vector3 = (site as Node3D).global_position
			p.y = 0.0
			out.append({"id": id, "a": p, "b": p})
	return out


func damage_structure(id: String, amount: float) -> void:
	if not structures.has(id) or not structures[id]["built"]:
		return
	var state: Dictionary = structures[id]
	state["hp"] = float(state["hp"]) - amount
	var site: Node3D = _sites[id]
	_fx_text.rpc(site.global_position + Vector3(0, 2.0, 0), str(int(amount)), "hurt")
	if state["hp"] <= 0.0:
		state["built"] = false
		state["hp"] = 0.0
		_fx_burst.rpc(site.global_position + Vector3(0, 0.8, 0), Color(0.55, 0.4, 0.28), 30, 4.0)
		_rpc_event.rpc("warning", "%s foi destruída! / was destroyed!" % str(GameData.STRUCTURES[id]["name"]).split(" / ")[0])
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
	var damage := float(step["damage"]) * float(perks.get("damage_mult", 1.0))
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
			_hit_enemy(enemy, damage, player, knock)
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
			_pending_hits.append({
				"time": _world_time + travel / speed, "enemy": hit, "damage": damage, "player": player,
				"splash": float(step.get("splash", 0.0)), "heal": float(step.get("heal_on_hit", 0.0)),
				"knock": dir * 2.0,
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
		var enemy: Node3D = hit["enemy"]
		if not is_instance_valid(enemy) or not enemy.call("is_alive"):
			continue
		var at := enemy.global_position
		var player: Node3D = hit["player"] if is_instance_valid(hit["player"]) else null
		_hit_enemy(enemy, float(hit["damage"]), player, hit["knock"])
		var splash := float(hit["splash"])
		if splash > 0.0:
			_fx_ring.rpc(at, splash, Color(0.8, 0.6, 1.0, 0.9))
			for other: Node3D in get_enemies():
				if other != enemy and other.global_position.distance_to(at) <= splash:
					_hit_enemy(other, float(hit["damage"]) * 0.6, player, Vector3.ZERO)
		if float(hit["heal"]) > 0.0 and player != null:
			player.call("heal_from_server", float(hit["heal"]))
	_pending_hits = remaining


func _hit_enemy(enemy: Node3D, damage: float, player: Node3D, knock: Vector3) -> void:
	var at := enemy.global_position + Vector3(0, 1.2, 0)
	_fx_text.rpc(at, str(int(round(damage))), "damage")
	enemy.call("take_damage", damage, player, knock)


func resolve_special(player: Node3D, origin: Vector3, aim: Vector3) -> void:
	if not running:
		return
	var kit := GameData.class_kit(str(player.get("class_id")))
	var special: Dictionary = kit["special"]
	var perks := GameData.race_perks(str(player.get("race_id")))
	var mult := float(perks.get("damage_mult", 1.0))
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
	if not structures.has("tower") or not structures["tower"]["built"]:
		return
	var data: Dictionary = GameData.STRUCTURES["tower"]
	_tower_timer -= delta
	if _tower_timer > 0.0:
		return
	var tower: Node3D = _sites["tower"]
	var best: Node3D = null
	var best_dist := float(data["range"])
	for enemy: Node3D in get_enemies():
		var dist := enemy.global_position.distance_to(tower.global_position)
		if dist < best_dist:
			best_dist = dist
			best = enemy
	if best == null:
		_tower_timer = 0.3
		return
	_tower_timer = float(data["rate"])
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
	for objective: Dictionary in plan["objectives"]:
		var done := false
		var progress := ""
		match str(objective["type"]):
			"collect":
				var have := int(collected.get(objective["resource"], 0))
				var need := int(objective["amount"])
				done = have >= need
				progress = "%d/%d" % [mini(have, need), need]
			"build":
				var list: Array = objective["structures"]
				var count := 0
				for id: String in list:
					if structures.get(id, {}).get("built", false):
						count += 1
				done = count >= list.size()
				progress = "%d/%d" % [count, list.size()]
			"repair":
				var any_built := false
				done = hearth_hp >= hearth_max - 1.0
				for id: String in structures:
					if structures[id]["built"] and id != "hearth":
						any_built = true
						if float(structures[id]["hp"]) < float(GameData.STRUCTURES[id]["health"]) - 1.0:
							done = false
				done = done and any_built
			"boss":
				done = boss_defeated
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
		"hearth_hp": hearth_hp, "hearth_max": hearth_max, "boss_defeated": boss_defeated,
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
	for path: String in states:
		var node := get_node_or_null(NodePath(path))
		if node != null:
			node.call("apply_state", states[path])


func _apply_state_visuals() -> void:
	for id: String in _sites:
		var state: Dictionary = structures.get(id, {"built": false, "hp": 0.0})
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


# --- FX RPCs (all peers) ---------------------------------------------------------------

@rpc("authority", "call_local", "unreliable")
func _fx_text(pos: Vector3, text: String, color_key: String) -> void:
	Fx.floating_text(_fx_root, pos, text, Fx.COLORS.get(color_key, Color.WHITE), 40 if color_key == "damage" else 34)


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
			Fx.burst(_fx_root, pos + Vector3(randf_range(-1.5, 1.5), 0.1, randf_range(-1.5, 1.5)), Color(0.5, 1.0, 0.5), 6, 1.5, 0.08, 1.0)
		)
	Fx.ring(_fx_root, pos, radius, Color(0.5, 1.0, 0.55, 0.9), 0.7)

extends Node3D
## Lacaios do Necromante (Esqueleto Guerreiro, Mago Ósseo e Exército dos Esquecidos).
## Filho do GameDirector com o nome "Minions" em todas as máquinas: o servidor simula
## posição, provocação (taunt real sobre o lacaio), vida própria, golpes e tempo de vida;
## os clientes desenham os esqueletos compartilhando materiais e malhas para baixo custo de GPU.

const Online = preload("res://scripts/multiplayer/online_state.gd")
const Talents = preload("res://scripts/game/talents.gd")
const MinionRig = preload("res://scripts/game/minion_rig.gd")
const NecroFx = preload("res://scripts/combat/necro_fx.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")

const SEND_EVERY := 0.1
const SOUL_TEAL := Color(0.24, 0.92, 0.68, 0.92)
const BONE_TINT := Color(0.92, 0.89, 0.80, 1.0)
const TAUNT_INTERVAL := 3.5
## Meia largura do corpo: lacaio não fica dentro de inimigo nem de outro lacaio.
const BODY := {"warrior": 0.45, "mage": 0.4, "abomination": 0.8}

## Nó isca do Esqueleto Guerreiro (fora do grupo "players"): os inimigos provocados
## correm até o esqueleto e batem nele em vez de correr para cima do Necromante.
class MinionTank extends Node3D:
	var alive := true
	var minion_id := 0
	var manager: Node

	func is_alive() -> bool:
		return alive and is_inside_tree()

	func out_of_reach() -> bool:
		return false

	func minion_take_hit(amount: float) -> void:
		if alive and is_instance_valid(manager):
			manager.call("_on_minion_hit", minion_id, amount)

var _director: Node
var _next_id := 1
## Host only: id -> {"id", "peer", "kind", "form", "pos", "yaw", "until", "cd", "taunt_cd", "player", "hit", "army", "mult", "hp", "max_hp", "decoy"}
var _minions := {}
var _upkeep_elapsed := {}  # peer -> segundos desde o último pagamento
var _time := 0.0
var _send_timer := 0.0
## Clientes e host local. Cada nó guarda sua própria pose.
var _visuals := {}


func setup(director: Node) -> void:
	_director = director


func clear() -> void:
	for id: int in _minions.keys():
		_free_decoy(_minions[id])
	_minions.clear()
	_upkeep_elapsed.clear()
	for id: int in _visuals.keys():
		_drop_visual(id)


func clear_peer(peer: int) -> void:
	if not multiplayer.is_server():
		return
	_upkeep_elapsed.erase(peer)
	for id: int in _minions.keys():
		var m: Dictionary = _minions[id]
		if int(m["peer"]) == peer:
			_send_fx("_rpc_dismissed", m["pos"], [m["pos"], str(m["kind"])])
			_free_decoy(m)
			_minions.erase(id)


func count_for(peer: int) -> int:
	var n := 0
	for id: int in _minions:
		if int(_minions[id]["peer"]) == peer:
			n += 1
	return n


func _free_decoy(m: Dictionary) -> void:
	var decoy: Variant = m.get("decoy", null)
	if decoy is MinionTank and is_instance_valid(decoy):
		(decoy as MinionTank).alive = false
		(decoy as Node).queue_free()
	m.erase("decoy")


func _send_fx(method: String, at: Vector3, args: Array) -> void:
	if Online.serving and _director != null:
		for viewer: int in _director.call("sharers", at, _director.FX_RADIUS):
			callv("rpc_id", [viewer, method] + args)
		return
	callv("rpc", [method] + args)


## Um uso substitui apenas o grupo comum do mesmo tipo. A mana e a recarga
## são cobradas uma única vez por ClassPowers, antes da animação.
func summon(player: Node3D, kind: String, spot: Vector3, power_mult := 1.0, reach := 6.0) -> int:
	if not multiplayer.is_server() or not is_instance_valid(player) or not Talents.MINIONS.has(kind):
		return 0
	var peer := int(player.call("peer_id"))
	var count := Talents.minion_count(int(_director.call("talent_stat", peer, "minion_cap")))
	for id: int in _minions.keys():
		var old: Dictionary = _minions[id]
		if int(old["peer"]) == peer and old["kind"] == kind and not old["army"]:
			_send_fx("_rpc_dismissed", old["pos"], [old["pos"], kind])
			_free_decoy(old)
			_minions.erase(id)
	var first := _next_id
	# Quatro lacaios dão o dobro do dano de um, além de cercar e provocar mais alvos.
	var per_minion := power_mult / sqrt(float(count))
	for i in count:
		var at := Talents.minion_spot(player.global_position, spot, i, count, reach)
		_spawn(player, kind, at, float(Talents.MINIONS[kind]["seconds"]), false, per_minion)
	return first


func _spawn(player: Node3D, form: String, at: Vector3, seconds: float, army: bool, power_mult: float) -> void:
	var peer := int(player.call("peer_id"))
	var kind := "warrior" if form == "abomination" else form
	var pos := WorldTerrain.snap(_apart(at, form, _director.call("get_enemies"), player.global_position))
	var duration := seconds + float(_director.call("talent_stat", peer, "minion_seconds"))
	var level := int(_director.call("level_of", peer))
	var base_hp := Talents.minion_health(kind, level)
	var max_hp := base_hp * (1.0 + float(_director.call("talent_stat", peer, "minion_damage_pct")))
	var id := _next_id
	_next_id += 1
	var decoy: MinionTank = null
	if kind == "warrior":
		decoy = MinionTank.new()
		decoy.name = "MinionTank_%d" % id
		decoy.minion_id = id
		decoy.manager = self
		add_child(decoy)
		decoy.global_position = pos
	_minions[id] = {
		"id": id, "peer": peer, "kind": kind, "form": form, "pos": pos, "yaw": float(player.rotation.y),
		"until": _time + duration, "latest": _time + duration + Talents.MINION_PACT_EXTENSION,
		"cd": 0.45, "taunt_cd": 0.1, "player": player,
		"hit": 0.0, "army": army, "mult": power_mult * Talents.minion_damage_factor(level), "hp": max_hp, "max_hp": max_hp, "decoy": decoy,
	}
	_send_fx("_rpc_summoned", pos, [pos, form])


## Host: invoca o Exército dos Esquecidos (3 guerreiros + 2 magos) em círculo.
func summon_army(player: Node3D, power_mult := 1.0) -> void:
	if not multiplayer.is_server() or not is_instance_valid(player):
		return
	var peer := int(player.call("peer_id"))
	var duration := 15.0 + float(_director.call("talent_stat", peer, "army_seconds"))
	var per_minion := power_mult / sqrt(float(Talents.ARMY_FORMS.size()))
	for i in Talents.ARMY_FORMS.size():
		var at := Talents.army_spot(player.global_position, i)
		_spawn(player, Talents.ARMY_FORMS[i], at, duration, true, per_minion)


## Host: lacaio sofreu um golpe de inimigo — absorve dano e gera Essência Sombria!
func _on_minion_hit(id: int, amount: float) -> void:
	if not multiplayer.is_server() or not _minions.has(id):
		return
	var m: Dictionary = _minions[id]
	m["hp"] = float(m["hp"]) - amount
	var owner: Node3D = m["player"] if is_instance_valid(m.get("player")) else null
	if owner != null and owner.call("is_alive"):
		_director.passives.call("shadow_essence", owner)
	if float(m["hp"]) <= 0.0:
		_send_fx("_rpc_dismissed", m["pos"], [m["pos"], str(m["kind"])])
		_free_decoy(m)
		_minions.erase(id)


## Host: sacrifica o lacaio com menor porcentagem de vida (desempate: menos tempo restante).
## Devolve a posição dele ou Vector3.INF se não houver nenhum vivo.
func sacrifice(peer: int) -> Vector3:
	if not multiplayer.is_server():
		return Vector3.INF
	var best_id := -1
	var best_ratio := INF
	var best_until := INF
	for id: int in _minions:
		var m: Dictionary = _minions[id]
		if int(m["peer"]) != peer:
			continue
		var ratio := float(m["hp"]) / maxf(float(m["max_hp"]), 1.0)
		var until := float(m["until"])
		if ratio < best_ratio - 0.001 or (absf(ratio - best_ratio) <= 0.001 and until < best_until):
			best_ratio = ratio
			best_until = until
			best_id = id
	if best_id < 0:
		return Vector3.INF
	var chosen: Dictionary = _minions[best_id]
	var pos: Vector3 = chosen["pos"]
	_free_decoy(chosen)
	_minions.erase(best_id)
	return pos


## Host: renova tempo e vida de todos os lacaios do jogador (Pacto de Ossos).
func renew_all(peer: int) -> int:
	if not multiplayer.is_server():
		return 0
	var count := 0
	for id: int in _minions:
		var m: Dictionary = _minions[id]
		if int(m["peer"]) == peer:
			m["until"] = minf(float(m["until"]) + Talents.MINION_PACT_EXTENSION, float(m["latest"]))
			m["hp"] = minf(float(m["hp"]) + float(m["max_hp"]) * 0.4, float(m["max_hp"]))
			var caster: Node3D = m["player"]
			if is_instance_valid(caster):
				_send_fx("_rpc_renewed", m["pos"], [m["pos"], caster.global_position, m["form"]])
			count += 1
	return count


func _physics_process(delta: float) -> void:
	if multiplayer.multiplayer_peer == null:
		return
	if multiplayer.is_server() and (not _minions.is_empty() or not _upkeep_elapsed.is_empty() or not _visuals.is_empty()):
		_simulate(delta)
	if not Online.serving and not _visuals.is_empty():
		_animate(delta)


# --- Simulação no servidor --------------------------------------------------------------

func _simulate(delta: float) -> void:
	_time += delta
	var enemies: Array = _director.call("get_enemies") if not _minions.is_empty() else []
	# Cada grupo procura o alvo uma vez, mesmo com a Legião e o Exército juntos.
	var parties := {}
	for id: int in _minions.keys():
		var m: Dictionary = _minions[id]
		var owner: Node3D = m["player"] if is_instance_valid(m.get("player")) else null
		if owner == null or not owner.call("is_alive") or _time >= float(m["until"]) or not _director.call("is_running"):
			_send_fx("_rpc_dismissed", m["pos"], [m["pos"], str(m["kind"])])
			_free_decoy(m)
			_minions.erase(id)
			continue
		var peer := int(m["peer"])
		if not parties.has(peer):
			parties[peer] = {"owner": owner, "warrior": [], "mage": [], "target": _nearest(owner.global_position, enemies)}
		parties[peer][m["kind"]].append(m)
	for peer: int in _upkeep_elapsed.keys():
		if not parties.has(peer):
			_upkeep_elapsed.erase(peer)
	for peer: int in parties:
		var party: Dictionary = parties[peer]
		var elapsed := float(_upkeep_elapsed.get(peer, 0.0)) + delta
		var ticks := floori(elapsed)
		_upkeep_elapsed[peer] = elapsed - ticks
		if ticks > 0 and not party["owner"].spend_mana_from_server(ticks * Talents.MINION_MANA_PER_SECOND):
			clear_peer(peer)
			continue
		for kind: String in ["warrior", "mage"]:
			var group: Array = party[kind]
			for i in group.size():
				var m: Dictionary = group[i]
				var owner: Node3D = m["player"]
				var target: Node3D = party["target"]
				if not is_instance_valid(target) or not target.call("is_alive"):
					target = null
				_step(m, owner, i, group.size(), target, enemies, delta)
	_spread(delta)
	_send_timer -= delta
	if _send_timer <= 0.0:
		_send_timer = maxf(SEND_EVERY + _send_timer, delta)
		var packed: Array = []
		for id: int in _minions:
			var m: Dictionary = _minions[id]
			packed.append([id, m["form"], m["pos"], m["yaw"], float(m["hit"]) > 0.0])
		_rpc_state.rpc(packed)


## Tira `pos` de dentro dos inimigos. Nunca afasta além do alcance do golpe do guerreiro.
func _apart(pos: Vector3, form: String, enemies: Array, home: Vector3) -> Vector3:
	var own := float(BODY[form])
	for enemy: Node3D in enemies:
		if not is_instance_valid(enemy) or not bool(enemy.call("is_alive")):
			continue
		var wide := float(enemy.get("radius"))
		var gap := minf(wide + own, float(Talents.MINIONS["warrior"]["reach"]) + wide * 0.5)
		var off := pos - enemy.global_position
		off.y = 0.0
		if off.length_squared() >= gap * gap:
			continue
		if off.length_squared() < 0.0025:      # bem no centro: sai para o lado do dono
			off = home - enemy.global_position
			off.y = 0.0
			if off.length_squared() < 0.0025:
				off = Vector3.BACK
		var out := enemy.global_position + off.normalized() * gap
		pos = Vector3(out.x, pos.y, out.z)
	return pos


## Lacaios que se encostam abrem espaço aos poucos, cada um metade.
func _spread(delta: float) -> void:
	var all: Array = _minions.values()
	for i in all.size():
		for k in range(i + 1, all.size()):
			var a: Dictionary = all[i]
			var b: Dictionary = all[k]
			var gap := float(BODY[a["form"]]) + float(BODY[b["form"]])
			var off: Vector3 = b["pos"] - a["pos"]
			off.y = 0.0
			var far := off.length()
			if far >= gap:
				continue
			var way := off / far if far > 0.05 else Vector3.RIGHT.rotated(Vector3.UP, float(int(b["id"])))
			var push := way * minf((gap - far) * 0.5, 3.0 * delta)
			for pair: Array in [[a, -push], [b, push]]:
				var at: Vector3 = pair[0]["pos"] + pair[1]
				at.y = WorldTerrain.height_at(at.x, at.z)
				pair[0]["pos"] = at


func _nearest(owner_pos: Vector3, enemies: Array) -> Node3D:
	var prey: Node3D = null
	var best_sq := Talents.MINION_HUNT_RADIUS * Talents.MINION_HUNT_RADIUS
	for enemy: Node3D in enemies:
		if not is_instance_valid(enemy) or not bool(enemy.call("is_alive")):
			continue
		var d_sq := enemy.global_position.distance_squared_to(owner_pos)
		if d_sq < best_sq:
			best_sq = d_sq
			prey = enemy
	return prey


func _step(m: Dictionary, owner: Node3D, idx: int, count: int, prey: Node3D, enemies: Array, delta: float) -> void:
	var kind := str(m["kind"])
	var data: Dictionary = Talents.MINIONS[kind]
	var pos: Vector3 = m["pos"]
	var ranged := bool(data["ranged"])
	m["cd"] = float(m["cd"]) - delta
	m["taunt_cd"] = float(m["taunt_cd"]) - delta
	m["hit"] = maxf(float(m["hit"]) - delta, 0.0)
	# Duas fileiras. Corpos a corpo cercam o alvo e os magos ficam mais atrás.
	var owner_pos := owner.global_position
	var angle := TAU * idx / count + (PI if ranged else 0.0) + 0.7
	var radial := Vector3(cos(angle), 0.0, sin(angle))
	var follow := owner_pos + radial * (3.65 if ranged else 2.1)
	var goal := follow
	var stop := 0.16
	var reach := float(data["reach"])
	if prey != null:
		reach += float(prey.get("radius")) * 0.5
		if not ranged:
			goal = prey.global_position + radial * (reach - 0.15)
			if count == 1:
				goal = prey.global_position
				stop = reach
		elif follow.distance_squared_to(prey.global_position) > reach * reach:
			goal = prey.global_position + radial * 3.65
	var to_goal := goal - pos
	to_goal.y = 0.0
	var dist_goal := to_goal.length()
	if dist_goal > stop:
		var speed := float(data["speed"]) * (1.55 if prey == null and dist_goal > 6.0 else 1.0)
		if prey == null:
			# Freia ao chegar à formação e preserva a velocidade de investida em combate.
			speed = minf(speed, maxf(1.45, (dist_goal - stop) * 4.0))
		pos += to_goal.normalized() * minf(speed * delta, dist_goal - stop)
	var facing := prey.global_position - pos if prey != null else to_goal
	facing.y = 0.0
	if facing.length_squared() > 0.0025:
		m["yaw"] = lerp_angle(float(m["yaw"]), atan2(-facing.x, -facing.z), 1.0 - exp(-delta * 10.0))
	if pos.distance_squared_to(owner_pos) > 576.0:      # 24 m
		pos = WorldTerrain.snap(follow)
	pos = _apart(pos, str(m["form"]), enemies, owner_pos)
	pos.y = WorldTerrain.height_at(pos.x, pos.z)
	m["pos"] = pos
	var decoy: Variant = m.get("decoy", null)
	if decoy is MinionTank and is_instance_valid(decoy):
		(decoy as Node3D).global_position = pos
	# Provocação real do Esqueleto Guerreiro: puxa os inimigos para o esqueleto (não para o Necromante!)
	var peer := int(m["peer"])
	if not ranged and decoy is MinionTank and is_instance_valid(decoy) and float(data["taunt"]) > 0.0 and float(m["taunt_cd"]) <= 0.0:
		m["taunt_cd"] = TAUNT_INTERVAL
		var taunt_r := float(data["taunt_radius"]) + float(_director.call("talent_stat", peer, "minion_taunt_radius"))
		var taunt_r_sq := taunt_r * taunt_r
		var provoked := false
		for enemy: Node3D in enemies:
			if is_instance_valid(enemy) and bool(enemy.call("is_alive")) and enemy.global_position.distance_squared_to(pos) <= taunt_r_sq:
				enemy.call("apply_taunt", decoy, float(data["taunt"]))
				enemy.call("apply_slow", 1.2)
				provoked = true
		if provoked:
			_send_fx("_rpc_taunt", pos, [pos, taunt_r])
	if prey != null and facing.length_squared() <= (reach + 0.35) * (reach + 0.35) and float(m["cd"]) <= 0.0:
		m["cd"] = float(data["rate"])
		m["hit"] = 0.28
		_attack(m, owner, prey, data)


func _attack(m: Dictionary, owner: Node3D, prey: Node3D, data: Dictionary) -> void:
	var peer := int(m["peer"])
	var dmg := float(data["damage"]) * float(m["mult"]) * (1.0 + float(_director.call("talent_stat", peer, "minion_damage_pct")))
	var from: Vector3 = m["pos"]
	var way := prey.global_position - from
	way.y = 0.0
	var dir := way.normalized() if way.length_squared() > 0.001 else Vector3.FORWARD
	if bool(data["ranged"]):
		var muzzle := from + MinionRig.STAFF_TIP.rotated(Vector3.UP, float(m["yaw"]))
		var target_pos := prey.global_position + Vector3(0, 0.9, 0)
		var shot_dir := (target_pos - muzzle).normalized()
		var dist := muzzle.distance_to(target_pos)
		_director.call("_fx_projectile_minion", "necro_bolt", muzzle, shot_dir, 18.0, dist)
		_director.call("_hit_enemy", prey, dmg, owner, dir * 1.2, false, "spell_hit")
	else:
		var impact := prey.global_position
		_director.call("_hit_enemy", prey, dmg, owner, dir * 2.2, false, "impact")
		_send_fx("_rpc_strike", from, [from, float(m["yaw"]), m["form"], impact])
	_director.passives.call("shadow_essence", owner)
	var leech := float(_director.call("talent_stat", peer, "minion_leech"))
	if leech > 0.0 and owner.call("is_alive"):
		owner.call("heal_from_server", leech)


# --- Desenho em cada máquina ------------------------------------------------------------

@rpc("authority", "call_local", "reliable")
func _rpc_summoned(at: Vector3, form: String) -> void:
	if not Online.serving:
		NecroFx.summon(self, at, form)


@rpc("authority", "call_local", "reliable")
func _rpc_renewed(at: Vector3, caster: Vector3, form: String) -> void:
	if not Online.serving:
		NecroFx.renew(self, at, caster, form)


@rpc("authority", "call_local", "reliable")
func _rpc_dismissed(at: Vector3, _kind: String) -> void:
	if Online.serving:
		return
	OrganicFx.shards(self, at + Vector3(0, 0.8, 0), Vector3.UP, BONE_TINT, 8, 3.6, 0.8)
	OrganicFx.embers(self, at + Vector3(0, 0.5, 0), SOUL_TEAL, 8, 1.8, 0.6)


@rpc("authority", "call_local", "unreliable")
func _rpc_taunt(at: Vector3, radius: float) -> void:
	if Online.serving:
		return
	OrganicFx.shockwave(self, at, minf(radius, 4.5), SOUL_TEAL, {"time": 0.32, "thickness": 0.1, "scorch": 0.0})


@rpc("authority", "call_local", "unreliable")
func _rpc_strike(at: Vector3, yaw: float, form: String, target: Vector3) -> void:
	if Online.serving:
		return
	NecroFx.strike(self, at, yaw, form, target)


@rpc("authority", "call_local", "unreliable_ordered")
func _rpc_state(packed: Array) -> void:
	if Online.serving:
		return
	var seen := {}
	for entry: Array in packed:
		var id := int(entry[0])
		var kind := str(entry[1])
		seen[id] = true
		var visual: Dictionary = _visuals.get(id, {})
		if visual.is_empty() or str(visual["kind"]) != kind:
			_drop_visual(id)
			var rig := MinionRig.new()
			rig.setup(kind, id)
			rig.position = entry[2]
			rig.rotation.y = float(entry[3])
			add_child(rig)
			visual = {"node": rig, "kind": kind}
			_visuals[id] = visual
		visual["remaining"] = SEND_EVERY
		visual["stale_in"] = 1.0
		visual["target"] = entry[2]
		visual["yaw"] = float(entry[3])
		visual["hit"] = bool(entry[4])
	for id: int in _visuals.keys():
		if not seen.has(id):
			_drop_visual(id)


func _drop_visual(id: int) -> void:
	var visual: Dictionary = _visuals.get(id, {})
	if not visual.is_empty() and is_instance_valid(visual["node"]):
		(visual["node"] as Node).queue_free()
	_visuals.erase(id)


func _animate(delta: float) -> void:
	var inv_dt := 1.0 / maxf(delta, 0.0001)
	for id: int in _visuals.keys():
		var visual: Dictionary = _visuals[id]
		visual["stale_in"] -= delta
		if float(visual["stale_in"]) <= 0.0:
			_drop_visual(id)
			continue
		var node: MinionRig = visual["node"]
		# Velocidade constante entre amostras de rede, sem acelerar a cada pacote.
		var remaining: float = visual["remaining"]
		var blend := minf(1.0, delta / remaining) if remaining > 0.0 else 1.0
		visual["remaining"] = maxf(0.0, remaining - delta)
		var before := node.position
		if before.distance_squared_to(visual["target"]) > 25.0:
			before = visual["target"]
			node.position = before
		node.position = node.position.lerp(visual["target"], blend)
		node.rotation.y = lerp_angle(node.rotation.y, float(visual["yaw"]), blend)
		var motion := node.position - before
		motion.y = 0.0
		var local_dir := motion.rotated(Vector3.UP, -node.rotation.y).normalized()
		node.advance(delta, motion.length() * inv_dt, bool(visual["hit"]), local_dir)

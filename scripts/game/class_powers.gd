extends Node
## Poderes das teclas 1 a 5 das classes (dados em GameData.CLASS_POWERS).
## Filho do GameDirector com o nome "Powers" em todas as máquinas: o servidor decide
## dano, alcance e recarga; os efeitos (PowerFx) são reproduzidos em todos.

const Online = preload("res://scripts/multiplayer/online_state.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const PowerFx = preload("res://scripts/combat/power_fx.gd")
const FireFx = preload("res://scripts/combat/fire_fx.gd")
const ThunderFx = preload("res://scripts/combat/thunder_fx.gd")
const BladeFx = preload("res://scripts/combat/blade_fx.gd")
const GunFx = preload("res://scripts/combat/gun_fx.gd")
const SpiritFx = preload("res://scripts/combat/spirit_fx.gd")
const NecroFx = preload("res://scripts/combat/necro_fx.gd")
const ExtraFx = preload("res://scripts/combat/extra_fx.gd")
const ExtraRules = preload("res://scripts/game/extra_rules.gd")
const EffekseerVfx = preload("res://scripts/combat/effekseer_vfx.gd")

var director: Node
var warming := false
signal warmed
var _time := 0.0
var _ready_at := {}                      # [peer, classe, índice] -> quando pode de novo
var _pending: Array[Dictionary] = []     # golpes com hora marcada
var _beams: Array[Dictionary] = []
var _boost := 1.0                        # Eco Arcano: vale só para o poder que está saindo
var _might := {}                         # peer -> {"until", "bonus"} (Grito de Guerra)


func setup(owner_director: Node) -> void:
	director = owner_director
	if director != null and not Online.serving and DisplayServer.get_name() != "headless":
		warming = true
		_warm_up.call_deferred()


func _warm_up() -> void:
	await EffekseerVfx.warmup(director)
	await preload("res://scripts/combat/fight_warmup.gd").run(director)
	warming = false
	warmed.emit()


## Multiplicador de dano dos buffs em vigor (usado em todo golpe do jogador).
func damage_bonus(player: Node) -> float:
	var buff: Dictionary = _might.get(int(str(player.name)), {})
	return 1.0 + float(buff.get("bonus", 0.0)) if _time < float(buff.get("until", -1.0)) else 1.0


# --- Pedido do jogador (servidor) -------------------------------------------------

@rpc("any_peer", "call_local", "reliable")
func request(index: int, aim: Vector3, target: Vector3) -> void:
	if not multiplayer.is_server() or not director.running or not aim.is_finite() or not target.is_finite():
		return
	var peer := multiplayer.get_remote_sender_id()
	if peer == 0:
		peer = 1
	var player: Node3D = director.player_for_peer(peer)
	if player == null or not player.call("is_alive"):
		return
	var class_id := str(player.get("class_id"))
	var powers := GameData.class_powers(class_id, str(director.call("style_of", peer)))
	var bar: Array = director.call("equipped_powers", peer, class_id)
	if index < 0 or index >= bar.size():
		return
	var power_id := str(bar[index])
	if power_id.is_empty() or not bool(director.call("power_unlocked", peer, class_id, power_id)):
		return
	var power := {}
	for entry: Dictionary in powers:
		if str(entry["id"]) == power_id:
			power = entry
			break
	if power.is_empty():
		return
	var slot := [peer, class_id, power_id]
	if _time < float(_ready_at.get(slot, 0.0)):
		return
	if class_id == "druid":
		var why := str(director.get_node("Forms").call("problem", player, power))
		if not why.is_empty():
			director.call("float_text", player.global_position + Vector3(0, 1.9, 0), why, "hurt")
			return
	var mana_cost := float(director.call("power_mana", peer, power))
	if mana_cost > 0.0 and not bool(player.call("spend_mana_from_server", mana_cost)):
		director.call("float_text", player.global_position + Vector3(0, 1.9, 0), "Sem mana!", "hurt")
		return
	var cooldown := float(director.call("power_cooldown", peer, power))
	_ready_at[slot] = _time + cooldown
	_boost = director.passives.cast(player, power)
	aim.y = 0.0
	aim = aim.normalized() if aim.length_squared() > 0.0001 else Vector3.FORWARD
	var origin := player.global_position
	# alvo dentro do alcance (quando o poder tem mira)
	var offset := target - origin
	offset.y = 0.0
	var spot := WorldTerrain.snap(origin + offset.limit_length(float(power.get("range", 0.0))))
	var travel := _travel(power, origin, aim, spot)
	_cast(power, player, peer, aim, spot, travel)
	_boost = 1.0
	player.rpc_id(peer, "_power_started", index, cooldown, travel)


## Quanto o herói se desloca durante o poder (parando antes de paredes e árvores).
func _travel(power: Dictionary, origin: Vector3, aim: Vector3, spot: Vector3) -> Vector3:
	if not power.has("move"):
		return Vector3.ZERO
	var move: Dictionary = power["move"]
	var way := aim * float(move.get("sign", 1.0))
	var distance := float(move.get("distance", power.get("range", 4.0)))
	if power["id"] == "leap":
		distance = minf(distance, Vector2(spot.x - origin.x, spot.z - origin.z).length())
	var blocked: Dictionary = director.scenery_hit(origin + director.LOW, way, distance)
	if not blocked.is_empty():
		distance = maxf(float(blocked["distance"]) - 0.5, 0.0)
	return way * distance


func _damage_mult(player: Node3D) -> float:
	return float(director.hero_damage_mult(player)) \
			* float(director.stone_factor(int(player.call("peer_id")), "damage")) * _boost


func _later(seconds: float, what: Callable) -> void:
	_pending.append({"at": _time + seconds, "do": what})


func _fx(what: String, data: Dictionary) -> void:
	# O encerramento do feixe e eventos sem posição continuam globais.
	if Online.serving and data.get("at") is Vector3:
		for viewer: int in director.sharers(data["at"], director.FX_RADIUS):
			_play_fx.rpc_id(viewer, what, data)
		return
	_play_fx.rpc(what, data)


@rpc("authority", "call_local", "reliable")
func _play_fx(what: String, data: Dictionary) -> void:
	if Online.serving:
		return
	if ExtraFx.handles(what):
		ExtraFx.play(director, what, data)
	elif FireFx.handles(what):
		FireFx.play(director, what, data)
	elif ThunderFx.handles(what):
		ThunderFx.play(director, what, data)
	elif BladeFx.handles(what):
		BladeFx.play(director, what, data)
	elif SpiritFx.handles(what):
		SpiritFx.play(director, what, data)
	elif NecroFx.handles(what):
		NecroFx.play(director, what, data)
	elif GunFx.handles(what):
		GunFx.play(director, what, data)
	else:
		PowerFx.play(director, what, data)


func _cast(power: Dictionary, player: Node3D, peer: int, aim: Vector3, spot: Vector3, travel: Vector3) -> void:
	if bool(power.get("extra", false)):      # os cinco à escolha da classe
		_fx("cast_" + str(power["id"]), {"at": player.global_position, "aim": aim, "spot": spot, "seconds": float(power["delay"]),
				"flight": float(power.get("flight", 0.0)), "radius": float(power.get("radius", 0.0)), "el": str(director.style_of_player(player))})
		ExtraRules.cast(self, power, player, aim, spot, _damage_mult(player))
		return
	if str(player.get("class_id")) == "druid":
		director.get_node("Forms").call("cast", power, player, peer, aim, spot, travel)
		return
	var origin := player.global_position
	var mult := _damage_mult(player)
	var delay := float(power["delay"])
	var path := player.get_path()
	var cast_data := {"at": origin, "aim": aim, "spot": spot, "player": path, "travel": travel, "power": power}
	if power.has("minion"):
		cast_data["minion_bonus"] = int(director.call("talent_stat", peer, "minion_cap"))
	_fx("cast_" + str(power["id"]), cast_data)
	match str(power["id"]):
		# --- Arcanista
		"comet":
			_later(delay, _area.bind(spot, float(power["radius"]), float(power["damage"]) * mult, player,
					{"slow": power["slow"], "push": 6.0, "big": true}))
		"beam":
			_later(delay, _beam_start.bind(power, player, peer, aim, spot, mult))
		"barrier":
			_later(delay, _barrier.bind(power, player))
		"wave":
			_later(delay, _burst_around.bind(power, player, mult, "wave"))
		"spikes":
			var reach := float(power["range"])
			var blocked: Dictionary = director.scenery_hit(origin + director.LOW, aim, reach)
			if not blocked.is_empty():
				reach = maxf(float(blocked["distance"]) - 0.4, 1.0)
			var struck := {}
			var step := 1.3
			for i in range(1, int(reach / step) + 1):
				var at := WorldTerrain.snap(origin + aim * step * i)
				_later(delay + 0.07 * i, _spike.bind(at, power, player, mult, struck))
		# --- Arcanista do raio
		"thunderclap":
			_later(delay, _thunderclap.bind(power, player, spot, mult))
		"chain":
			_later(delay, _chain.bind(power, player, aim, spot, mult))
		"static":
			_later(delay, _static_field.bind(power, player, mult))
		"boltstep":
			_later(delay, _bolt_step.bind(power, player, origin, travel, aim, mult))
		"storm":
			_later(delay, _storm.bind(power, player, spot, mult))
		# --- Arcanista do fogo
		"meteor":
			var seconds := float(power["ticks"])
			_later(delay, _area.bind(spot, float(power["radius"]), float(power["damage"]) * mult, player,
					{"push": 6.0, "big": true, "ember": true}))
			_later(delay, burning_ground.bind(spot, float(power["radius"]) * 0.85, float(power["burn"]) * mult, seconds, player))
		"breath":
			for i in int(power["ticks"]):
				_later(delay + float(power["duration"]) * i / float(power["ticks"]), _breath_tick.bind(power, player, aim, origin, mult, i))
		"mantle":
			_later(delay, _mantle.bind(power, player, mult))
		"flamering":
			_later(delay, _flame_ring.bind(power, player, mult))
		"firewall":
			_later(delay, _firewall.bind(power, player, spot, aim, mult))
		# --- Guardião de duas espadas
		"crosscut":
			_later(delay, _crosscut.bind(power, player, aim, mult))
		"bladestep":
			_later(delay, _blade_step.bind(power, player, peer, origin, travel, aim, mult))
		"cyclone":
			for i in int(power["ticks"]) + int(director.call("spend_rhythm", player)):
				_later(delay + float(power["beat"]) * i, _cyclone_tick.bind(power, player, mult, i))
		"bladethrow":
			_later(delay, _blade_throw.bind(power, player, aim, mult))
		"bladedance":
			_blade_dance(power, player, peer, aim, mult)
		# --- Patrulheiro de armas duplas
		"doubletap":
			for i in int(power["shots"]):
				_later(delay + float(power["beat"]) * i, _tap_shot.bind(power, player, aim, mult, i))
		"ricochet":
			_later(delay, _ricochet.bind(power, player, aim, spot, mult))
		"crossfire":
			var hit_by := {}
			for i in int(power["shots"]):
				_later(delay + float(power["move"]["time"]) * i / float(power["shots"]), _cross_shot.bind(power, player, aim, mult, i, hit_by))
			_later(float(power["cast"]) * 0.8, func() -> void:
				if _can_cut(player):
					director.get_node("Sidearms").call("fill", player))
		"breakshot":
			_later(delay, _break_shot.bind(power, player, aim, mult))
		"deathspin":
			var guns: Node = director.get_node("Sidearms")
			var full := int(GameData.GUNS[GameData.gun_kind(str(director.call("equipped_item", peer, "weapon")))]["ammo"])
			var shots := maxi(int(guns.call("take_all", player, float(power["cast"]))), ceili(full * float(power["least"])))
			for i in shots:
				_later(delay + float(power["duration"]) * i / shots, _spin_shot.bind(power, player, aim, mult / full, i))
		# --- Guerreiro
		"leap":
			_later(delay, _area.bind(WorldTerrain.snap(origin + travel), float(power["radius"]), float(power["damage"]) * mult, player,
					{"root": power["root"], "push": 7.0, "big": true, "fx": "leap"}))
		"whirl":
			for i in int(power["ticks"]):
				_later(delay + float(power["duration"]) * i / float(power["ticks"]), _whirl_tick.bind(power, player, mult, i))
		"charge":
			var struck := {}
			var move: Dictionary = power["move"]
			var reach := travel.length()
			for i in 9:      # a zona de choque anda junto com o escudo
				var at := WorldTerrain.snap(origin + aim * reach * (i / 8.0))
				_later(float(move["at"]) + float(move["time"]) * i / 8.0, _charge_step.bind(at, aim, power, player, mult, struck))
		"warcry":
			_later(delay, _warcry.bind(power, player))
		"judgment":
			_later(delay, _judgment.bind(spot, power, player, mult))
		# --- Patrulheiro
		"rain":
			for i in int(power["ticks"]):
				_later(delay + float(power["duration"]) * i / float(power["ticks"]), _area.bind(spot, float(power["radius"]),
						float(power["damage"]) * mult, player, {"slow": power["slow"]}))
		"pierce":
			_later(delay, _line.bind(power, player, aim, spot, mult))
		"leapshot":
			_later(delay, _volley.bind(power, player, aim, mult))
		"kick":
			_later(delay, _burst_around.bind(power, player, mult, "kick", aim))
		"blast":
			var flight := float(power["flight"])
			_later(delay, _launch_blast.bind(spot, power, player))
			_later(delay + flight, _area.bind(spot, float(power["radius"]), float(power["damage"]) * mult, player,
					{"push": 9.0, "big": true}))
			for i in int(power["ticks"]):
				_later(delay + flight + 0.6 * (i + 1), _area.bind(spot, float(power["radius"]) * 0.85,
						float(power["burn"]) * mult, player, {}))
		# --- Necromante
		"necro_warrior", "necro_mage":
			_later(delay, _summon_minion.bind(player, power, spot, mult))
		"soul_drain":
			_later(delay, _drain_start.bind(power, player, peer, aim, spot, mult))
		"bone_detonate":
			_later(delay, _bone_detonate.bind(power, player, peer, spot, mult))
		"forgotten_army":
			_later(delay, _forgotten_army.bind(power, player, mult))


func _enemies_within(center: Vector3, radius: float) -> Array:
	return director.get_enemies().filter(func(enemy: Node3D) -> bool:
		return director.in_reach(enemy, center, radius) \
				and director.clear_line(center + director.LOW, enemy))


func _hit(enemy: Node3D, damage: float, player: Node3D, knock: Vector3, big := false, kind := "") -> void:
	director._hit_enemy(enemy, damage, player, knock, big, kind)


# --- Duas espadas -------------------------------------------------------------------

func _can_cut(player: Node3D) -> bool:
	return is_instance_valid(player) and player.is_inside_tree() and player.call("is_alive")


func _mark(enemy: Node3D, player: Node3D, count := 1) -> void:
	for i in count:
		if is_instance_valid(enemy) and enemy.call("is_alive"):
			director.call("_mark_enemy", enemy, player)


## Inimigos cujo corpo encosta na faixa entre dois pontos, do mais perto ao mais longe.
func _enemies_along(from: Vector3, to: Vector3, width: float) -> Array:
	var found: Array = director.get_enemies().filter(func(enemy: Node3D) -> bool: return director.in_lane(enemy, from, to, width))
	found.sort_custom(func(x: Node3D, y: Node3D) -> bool:
		return x.global_position.distance_squared_to(from) < y.global_position.distance_squared_to(from))
	return found


func _crosscut(power: Dictionary, player: Node3D, aim: Vector3, mult: float) -> void:
	if not _can_cut(player):
		return
	var origin := player.global_position
	_fx("crosscut", {"at": origin, "aim": aim, "reach": float(power["range"])})
	var landed := false
	for enemy: Node3D in _enemies_within(origin, float(power["range"])):
		if not director.in_arc(enemy, origin, aim, float(power["arc"]) * 0.5):
			continue
		landed = true
		_hit(enemy, float(power["damage"]) * mult, player, aim * 5.0, true)
		_mark(enemy, player, int(power["marks"]))
	if landed:
		director.call("add_rhythm", player, 1)


func _blade_step(power: Dictionary, player: Node3D, peer: int, origin: Vector3, travel: Vector3, aim: Vector3, mult: float) -> void:
	if not _can_cut(player):
		return
	var end := WorldTerrain.snap(origin + travel)
	var targets := _enemies_along(origin, end, float(power["width"]))
	var cuts := PackedVector3Array()
	for enemy: Node3D in targets:
		cuts.append(enemy.global_position)
	_fx("bladestep", {"at": origin, "to": end, "cuts": cuts})
	var length := maxf(travel.length(), 0.1)
	for enemy: Node3D in targets:
		var along := clampf((enemy.global_position - origin).dot(aim) / length, 0.0, 1.0)
		_later(float(power["move"]["time"]) * along, _blade_step_cut.bind(enemy, power, player, peer, aim, mult))
	if not targets.is_empty():
		director.call("add_rhythm", player, 1)


## O corte sai quando o herói passa pelo inimigo, não todos de uma vez na largada.
func _blade_step_cut(enemy: Variant, power: Dictionary, player: Node3D, peer: int, aim: Vector3, mult: float) -> void:
	if not is_instance_valid(player) or not is_instance_valid(enemy) or not enemy.call("is_alive"):
		return
	_hit(enemy, float(power["damage"]) * mult, player, aim * 2.0, true)
	if is_instance_valid(enemy) and enemy.call("is_alive"):
		_mark(enemy, player)
	else:
		_ready_at.erase([peer, str(player.get("class_id")), str(power["id"])])
		player.rpc_id(peer, "_power_ready", str(power["id"]))


func _cyclone_tick(power: Dictionary, player: Node3D, mult: float, index: int) -> void:
	if not _can_cut(player):
		return
	var origin := player.global_position
	_fx("cyclone", {"player": player.get_path(), "index": index, "radius": float(power["radius"])})
	for enemy: Node3D in _enemies_within(origin, float(power["radius"])):
		var way := enemy.global_position - origin
		way.y = 0.0
		_hit(enemy, float(power["damage"]) * mult, player, way.normalized() * 2.0)


func _blade_throw(power: Dictionary, player: Node3D, aim: Vector3, mult: float) -> void:
	if not _can_cut(player):
		return
	var from := player.global_position
	var reach := float(power["range"])
	var blocked: Dictionary = director.scenery_hit(from + CHEST, aim, reach)
	if not blocked.is_empty():
		reach = maxf(float(blocked["distance"]) - 0.3, 0.5)
	var end := WorldTerrain.snap(from + aim * reach)
	var line := _enemies_along(from, end, float(power["width"]))
	var first: Node3D = line[0] if not line.is_empty() else null
	if first != null:
		end = first.global_position
	var flight := maxf(from.distance_to(end) / float(power["speed"]), 0.08)
	var pin := float(power["pin"]) if first != null else 0.05
	_fx("bladethrow", {"at": from, "to": end, "time": flight, "pin": pin, "player": player.get_path()})
	if first != null:
		_later(flight, _blade_pin.bind(first, power, player, aim, mult))
	_later(flight + pin + flight * 0.5, _blade_back.bind(first, end, power, player, mult))


func _blade_pin(enemy: Variant, power: Dictionary, player: Node3D, aim: Vector3, mult: float) -> void:
	if not is_instance_valid(enemy) or not enemy.call("is_alive") or not is_instance_valid(player):
		return
	enemy.call("apply_root", float(power["root"]))
	_hit(enemy, float(power["damage"]) * mult, player, aim * 1.0, true)
	_mark(enemy, player)
	director.call("add_rhythm", player, 1)


func _blade_back(first: Variant, from: Vector3, power: Dictionary, player: Node3D, mult: float) -> void:
	if not is_instance_valid(player):
		return
	for enemy: Node3D in _enemies_along(from, player.global_position, float(power["width"])):
		if not is_same(enemy, first):
			_hit(enemy, float(power["damage"]) * float(power["back"]) * mult, player, Vector3.ZERO)
			_mark(enemy, player)


## Escolhe a rota no começo: sempre o marcado mais perto do último, com caminho livre.
## Sem ninguém marcado, corta só o inimigo mais próximo.
func _blade_dance(power: Dictionary, player: Node3D, peer: int, aim: Vector3, mult: float) -> void:
	var at := player.global_position
	var near := _enemies_within(at, float(power["radius"]))
	var left := near.filter(func(enemy: Node3D) -> bool: return int(enemy.get("marks")) > 0)
	var limit := int(power["hits"])
	if left.is_empty():
		left = near
		limit = 1
	var stops := PackedVector3Array()
	while stops.size() < limit and not left.is_empty():
		var enemy: Node3D = left[0]
		for other: Node3D in left:
			if other.global_position.distance_squared_to(at) < enemy.global_position.distance_squared_to(at):
				enemy = other
		left.erase(enemy)
		if not director.clear_line(at + director.LOW, enemy):
			continue
		var way := enemy.global_position - at
		way.y = 0.0
		way = way.normalized() if way.length_squared() > 0.01 else aim
		# para do outro lado do alvo; se houver parede ali, fica deste lado
		var gap := float(enemy.get("radius")) + 0.9
		var stop := enemy.global_position + way * gap
		if not (director.scenery_hit(enemy.global_position + director.LOW, way, gap + 0.5) as Dictionary).is_empty():
			stop = enemy.global_position - way * gap
		stop = WorldTerrain.snap(stop)
		_later(float(power["delay"]) + float(power["beat"]) * (stops.size() + 0.6), _dance_cut.bind(enemy, at, stop, power, player, mult))
		stops.append(stop)
		at = stop
	if not stops.is_empty():
		player.rpc_id(peer, "_blade_hops", stops, float(power["delay"]), float(power["beat"]))


func _dance_cut(enemy: Variant, from: Vector3, to: Vector3, power: Dictionary, player: Node3D, mult: float) -> void:
	if not _can_cut(player):
		return
	_fx("dance_cut", {"at": from, "to": to})
	if is_instance_valid(enemy) and enemy.call("is_alive"):
		director._hit_enemy(enemy, float(power["damage"]) * mult, player, (to - from).normalized() * 2.0, true, "", true)


# --- Armas duplas -------------------------------------------------------------------

## Um tiro reto: para no primeiro inimigo ou no cenário. Devolve quem acertou.
func _gun_shot(player: Node3D, way: Vector3, reach: float, index: int) -> Node3D:
	var side := way.cross(Vector3.UP) * GameData.GUN_SIDE * (1.0 if index % 2 == 0 else -1.0)
	var from := player.global_position + side + Vector3(0, director.PROJECTILE_HEIGHT, 0)
	var shot: Vector3 = director.shot_direction(from, way, Vector3.INF)
	var blocked: Dictionary = director.scenery_hit(from, shot, reach)
	if not blocked.is_empty():
		reach = float(blocked["distance"])
	var enemy: Node3D = director._cast_ray(from, shot, reach)
	if enemy != null:
		reach = maxf(director._along_ray(from, shot, enemy) - float(enemy.get("radius")) * 0.5, 0.3)
	_fx("gunshot", {"player": player.get_path(), "to": from + shot * reach, "left": index % 2 == 1, "hit": enemy != null})
	return enemy


## Tiro em alguém escolhido (não erra: o caminho já foi conferido).
func _gun_at(enemy: Node3D, player: Node3D, index: int) -> void:
	_fx("gunshot", {"player": player.get_path(), "to": enemy.global_position + CHEST, "left": index % 2 == 1, "hit": true})


func _tap_shot(power: Dictionary, player: Node3D, aim: Vector3, mult: float, index: int) -> void:
	if not _can_cut(player):
		return
	var enemy := _gun_shot(player, aim, float(power["range"]), index)
	if enemy == null:
		return
	_hit(enemy, float(power["damage"]) * mult, player, aim * 1.2)
	if index < int(power["marks"]):
		_mark(enemy, player)


func _ricochet(power: Dictionary, player: Node3D, aim: Vector3, spot: Vector3, mult: float) -> void:
	if not _can_cut(player):
		return
	var origin := player.global_position
	var struck: Array = []
	var next: Array = _nearest(spot, 2.4, 1, []).filter(func(e: Node3D) -> bool: return director.clear_line(origin + director.LOW, e))
	if next.is_empty():
		next = _nearest(origin, float(power["range"]), 100, []).filter(func(e: Node3D) -> bool:
			var way := e.global_position - origin
			way.y = 0.0
			return way.length() < 1.0 or aim.angle_to(way) < 0.5)
	if next.is_empty():
		_gun_shot(player, aim, float(power["range"]), 0)
		return
	var path := PackedVector3Array()
	while not next.is_empty() and struck.size() < int(power["hits"]):
		var enemy: Node3D = next[0]
		struck.append(enemy)
		path.append(enemy.global_position + CHEST)
		# prefere saltar para quem está marcado
		next = _nearest(enemy.global_position, float(power["leap"]), 100, struck)
		var marked := next.filter(func(e: Node3D) -> bool: return int(e.get("marks")) > 0)
		if not marked.is_empty():
			next = marked
	_fx("ricochet", {"player": player.get_path(), "path": path, "step": 0.09})
	for i in struck.size():
		_later(0.09 * i + 0.04, _ricochet_hit.bind(struck[i], power, player, mult))


func _ricochet_hit(enemy: Variant, power: Dictionary, player: Node3D, mult: float) -> void:
	if not is_instance_valid(enemy) or not enemy.call("is_alive"):
		return
	var more := float(power["marked"]) if int(enemy.get("marks")) > 0 else 1.0
	_hit(enemy, float(power["damage"]) * mult * more, player, Vector3.ZERO, true)
	_mark(enemy, player)


func _cross_shot(power: Dictionary, player: Node3D, aim: Vector3, mult: float, index: int, hit_by: Dictionary) -> void:
	if not _can_cut(player):
		return
	var side := aim.cross(Vector3.UP) * (1.0 if index % 2 == 0 else -1.0)
	var here := player.global_position
	# deste lado, quem levou menos tiros; no empate, o mais perto
	var near := _nearest(here, float(power["reach"]), 100, []).filter(func(e: Node3D) -> bool:
		return side.dot(e.global_position - here) > -0.4)
	var best: Node3D = null
	for enemy: Node3D in near:
		if best == null or int(hit_by.get(enemy, 0)) < int(hit_by.get(best, 0)):
			best = enemy
	if best == null:
		_gun_shot(player, side, float(power["reach"]), index)
		return
	hit_by[best] = int(hit_by.get(best, 0)) + 1
	_gun_at(best, player, index)
	_hit(best, float(power["damage"]) * mult, player, side * 2.0)
	_mark(best, player)


func _break_shot(power: Dictionary, player: Node3D, aim: Vector3, mult: float) -> void:
	if not _can_cut(player):
		return
	var origin := player.global_position
	_fx("breakshot", {"player": player.get_path(), "at": origin, "aim": aim, "reach": float(power["range"]), "arc": float(power["arc"])})
	for enemy: Node3D in _enemies_within(origin, float(power["range"])):
		if not director.in_arc(enemy, origin, aim, float(power["arc"]) * 0.5):
			continue
		_hit(enemy, float(power["damage"]) * mult, player, aim * float(power["push"]), true)
		_mark(enemy, player)


## Cada tiro procura o inimigo na direção em que o giro está; sem ninguém ali, o mais perto.
func _spin_shot(power: Dictionary, player: Node3D, aim: Vector3, mult: float, index: int) -> void:
	if not _can_cut(player):
		return
	var way := aim.rotated(Vector3.UP, index * 2.4)
	var here := player.global_position
	var best: Node3D = null
	var best_angle := INF
	for enemy: Node3D in _enemies_within(here, float(power["radius"])):
		var to := enemy.global_position - here
		to.y = 0.0
		var off := way.angle_to(to) if to.length() > 0.3 else 0.0
		if off < best_angle:
			best = enemy
			best_angle = off
	if best == null:
		_gun_shot(player, way, float(power["radius"]), index)
		return
	_gun_at(best, player, index)
	_hit(best, float(power["damage"]) * mult, player, Vector3.ZERO)


## Especial (Q): um tiro em cada marcado por perto, estourando as marcas; sem marcas, um no mais próximo.
func marked_shots(special: Dictionary, player: Node3D, aim: Vector3, mult: float) -> void:
	var near := _nearest(player.global_position, float(special["radius"]), 100, [])
	var picks := near.filter(func(e: Node3D) -> bool: return int(e.get("marks")) > 0).slice(0, int(special["hits"]))
	if picks.is_empty():
		picks = near.slice(0, 1)
	if picks.is_empty():
		_later(0.16, func() -> void:
			if _can_cut(player):
				_gun_shot(player, aim, float(special["radius"]), 0))
	for i in picks.size():
		_later(0.16 + float(special["beat"]) * i, _marked_shot.bind(picks[i], special, player, mult, i))


func _marked_shot(enemy: Variant, special: Dictionary, player: Node3D, mult: float, index: int) -> void:
	if not _can_cut(player) or not is_instance_valid(enemy) or not enemy.call("is_alive"):
		return
	_gun_at(enemy, player, index)
	var way: Vector3 = enemy.global_position - player.global_position
	way.y = 0.0
	director._hit_enemy(enemy, float(special["damage"]) * mult, player, way.normalized() * 3.0, true, "", true)


# --- Raio --------------------------------------------------------------------------

const CHEST := Vector3(0, 0.9, 0)


func _shock(enemy: Node3D, damage: float, player: Node3D, knock: Vector3, charge := true, big := false) -> void:
	_hit(enemy, damage, player, knock, big, "thunder_hit")
	if charge and is_instance_valid(enemy):
		director._mark_enemy(enemy, player)


## Os `limit` inimigos vivos mais próximos do ponto que ainda não estão em `skip`.
func _nearest(center: Vector3, radius: float, limit: int, skip: Array) -> Array:
	var found := _enemies_within(center, radius).filter(func(e: Node3D) -> bool: return not e in skip)
	found.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(center) < b.global_position.distance_squared_to(center))
	return found.slice(0, limit)


## A Carga posta em `enemy` salta para os vizinhos: só dano, sem marcar de novo.
func charge_leap(enemy: Node3D, player: Node3D, count: int) -> void:
	var from := enemy.global_position
	for other: Node3D in _nearest(from, GameData.CHARGE_LEAP_RANGE, count, [enemy]):
		_fx("arc", {"at": from + CHEST, "to": other.global_position + CHEST})
		director.spark_damage(other, GameData.CHARGE_LEAP_DAMAGE * director.hero_damage_mult(player), player)


## O raio do céu da quarta Carga.
func sky_strike(at: Vector3, player: Node3D) -> void:
	_later(0.06, _strike.bind(at, GameData.CHARGE_STRIKE_RADIUS, GameData.CHARGE_STRIKE_DAMAGE, player, GameData.CHARGE_STRIKE_ROOT, false))


func _strike(at: Vector3, radius: float, damage: float, player: Node3D, root: float, charge: bool) -> void:
	_fx("strike", {"at": at, "radius": radius})
	var mult: float = director.hero_damage_mult(player) if is_instance_valid(player) else 1.0
	for enemy: Node3D in _enemies_within(at, radius):
		if root > 0.0:
			enemy.call("apply_root", root)
		_shock(enemy, damage * mult, player, Vector3.ZERO, charge, not charge)


func _thunderclap(power: Dictionary, player: Node3D, spot: Vector3, mult: float) -> void:
	_fx("thunderclap", {"at": spot, "radius": float(power["radius"])})
	for enemy: Node3D in _enemies_within(spot, float(power["radius"])):
		enemy.call("apply_root", float(power["root"]))
		_shock(enemy, float(power["damage"]) * mult, player, Vector3.ZERO, true, true)


func _chain(power: Dictionary, player: Node3D, aim: Vector3, spot: Vector3, mult: float) -> void:
	if not is_instance_valid(player) or not player.call("is_alive"):
		return
	var hand := player.global_position + aim * 0.7 + Vector3(0, 1.3, 0)
	var path := PackedVector3Array([hand])
	var struck: Array = []
	# primeiro o mais perto da mira; sem ninguém ali, o mais perto do herói à frente
	var next: Array = _nearest(spot, 2.6, 1, []).filter(func(e: Node3D) -> bool: return director.clear_line(player.global_position + director.LOW, e))
	if next.is_empty():
		next = _enemies_within(player.global_position, float(power["range"])).filter(func(e: Node3D) -> bool:
			var way := e.global_position - player.global_position
			way.y = 0.0
			return way.length() < 1.0 or aim.angle_to(way) < 0.6)
		next.sort_custom(func(a: Node3D, b: Node3D) -> bool:
			return a.global_position.distance_squared_to(hand) < b.global_position.distance_squared_to(hand))
	while not next.is_empty() and struck.size() < int(power["hits"]):
		var enemy: Node3D = next[0]
		struck.append(enemy)
		path.append(enemy.global_position + CHEST)
		next = _nearest(enemy.global_position, float(power["leap"]), 1, struck)
	if struck.is_empty():
		path.append(hand + aim * float(power["range"]) * 0.7)
	_fx("chain", {"at": hand, "path": path, "step": 0.07})
	for i in struck.size():
		_later(0.07 * (i + 1), _chain_hit.bind(struck[i], float(power["damage"]) * mult * pow(float(power["fade"]), i), player))


func _chain_hit(enemy: Variant, damage: float, player: Node3D) -> void:
	if is_instance_valid(enemy) and enemy.call("is_alive"):
		_shock(enemy, damage, player, Vector3.ZERO, true, true)


func _static_field(power: Dictionary, player: Node3D, mult: float) -> void:
	if not is_instance_valid(player) or not player.call("is_alive"):
		return
	var seconds := float(power["duration"])
	player.call("buff_from_server", "guard", float(power["guard"]))
	_fx("static", {"at": player.global_position, "player": player.get_path(), "seconds": seconds, "radius": float(power["radius"])})
	for i in int(power["ticks"]):
		_later(seconds * i / float(power["ticks"]), _static_tick.bind(power, player, mult, i))


func _static_tick(power: Dictionary, player: Node3D, mult: float, index: int) -> void:
	if not is_instance_valid(player) or not player.call("is_alive"):
		return
	for enemy: Node3D in _nearest(player.global_position, float(power["radius"]), int(power["hits"]), []):
		_fx("arc", {"at": player.global_position + Vector3(0, 1.2, 0), "to": enemy.global_position + CHEST})
		_shock(enemy, float(power["damage"]) * mult, player, Vector3.ZERO, index % 2 == 0)


func _bolt_step(power: Dictionary, player: Node3D, origin: Vector3, travel: Vector3, aim: Vector3, mult: float) -> void:
	var end := WorldTerrain.snap(origin + travel)
	_fx("boltstep", {"at": origin, "to": end, "player": player.get_path() if is_instance_valid(player) else NodePath()})
	for enemy: Node3D in _enemies_along(origin, end, float(power["width"])):
		_shock(enemy, float(power["damage"]) * mult, player, aim * 2.0, true, true)


func _storm(power: Dictionary, player: Node3D, spot: Vector3, mult: float) -> void:
	_fx("storm", {"at": spot, "radius": float(power["radius"]), "seconds": float(power["duration"])})
	for i in int(power["ticks"]):
		_later(0.3 + (float(power["duration"]) - 0.4) * i / float(power["ticks"]), _storm_bolt.bind(power, player, spot, mult, i % 2 == 0))


## Um raio sim, um não procura um inimigo; os outros caem ao acaso na área.
func _storm_bolt(power: Dictionary, player: Node3D, center: Vector3, mult: float, seek: bool) -> void:
	var targets := _enemies_within(center, float(power["radius"]))
	var at := WorldTerrain.snap(center + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * sqrt(randf()) * float(power["radius"]))
	if seek and not targets.is_empty():
		at = (targets[randi() % targets.size()] as Node3D).global_position
	_fx("strike", {"at": at, "radius": float(power["strike"])})
	for enemy: Node3D in _enemies_within(at, float(power["strike"])):
		_shock(enemy, float(power["damage"]) * mult, player, Vector3.ZERO)


## Q do raio: fere em volta e alcança de longe todos os que têm Carga, estourando as marcas.
func discharge(player: Node3D, origin: Vector3, radius: float, reach: float, damage: float, extra_slow: float) -> void:
	var struck: Array = _enemies_within(origin, radius)
	for enemy: Node3D in _enemies_within(origin, reach):
		if not enemy in struck and int(enemy.get("marks")) > 0 and int(enemy.get("mark_kind")) == 2:
			struck.append(enemy)
	var ends := PackedVector3Array()
	for enemy: Node3D in struck:
		ends.append(enemy.global_position + CHEST)
	_fx("discharge", {"at": origin, "radius": radius, "ends": ends})
	for enemy: Node3D in struck:
		if extra_slow > 0.0:
			enemy.call("apply_slow", extra_slow)
		director._hit_enemy(enemy, damage, player, Vector3.ZERO, true, "thunder_hit", true)


## Técnica do raio: choque no ponto de onde o herói saiu.
func static_shock(center: Vector3, radius: float, damage: float, player: Node3D) -> void:
	_fx("static_shock", {"at": center, "radius": radius})
	for enemy: Node3D in _enemies_within(center, radius):
		enemy.call("apply_root", 1.0)
		_shock(enemy, damage, player, Vector3.ZERO)


# --- Fogo --------------------------------------------------------------------------

## Golpe de fogo: fere e, se pedido, deixa uma Brasa (marca que queima).
func _scorch(enemy: Node3D, damage: float, player: Node3D, knock: Vector3, ember := true, big := false) -> void:
	_hit(enemy, damage, player, knock, big, "fire_hit")
	if ember and is_instance_valid(enemy):
		director._mark_enemy(enemy, player)


func _breath_tick(power: Dictionary, player: Node3D, aim: Vector3, start: Vector3, mult: float, index: int) -> void:
	# caiu ou saiu do lugar (lampejo): o sopro acaba
	if not is_instance_valid(player) or not player.call("is_alive") or player.global_position.distance_to(start) > 1.2:
		return
	var origin := player.global_position
	_fx("breath", {"at": origin, "aim": aim, "reach": float(power["range"]), "arc": float(power["arc"])})
	for enemy: Node3D in _enemies_within(origin, float(power["range"])):
		if not director.in_arc(enemy, origin, aim, float(power["arc"]) * 0.5):
			continue
		_scorch(enemy, float(power["damage"]) * mult, player, aim * 1.5, index % 2 == 0)


func _flame_ring(power: Dictionary, player: Node3D, mult: float) -> void:
	if not is_instance_valid(player) or not player.call("is_alive"):
		return
	var origin := player.global_position
	var radius := float(power["radius"])
	_fx("flamering", {"at": origin, "radius": radius})
	for enemy: Node3D in _enemies_within(origin, radius):
		var away := enemy.global_position - origin
		away.y = 0.0
		_scorch(enemy, float(power["damage"]) * mult, player, away.normalized() * float(power["push"]), true, true)


func _mantle(power: Dictionary, player: Node3D, mult: float) -> void:
	if not is_instance_valid(player) or not player.call("is_alive"):
		return
	var seconds := float(power["duration"])
	player.call("buff_from_server", "guard", float(power["guard"]))
	_fx("mantle", {"at": player.global_position, "player": player.get_path(), "seconds": seconds, "radius": float(power["radius"])})
	for i in int(power["ticks"]):
		_later(seconds * i / float(power["ticks"]), _mantle_tick.bind(power, player, mult, i))


func _mantle_tick(power: Dictionary, player: Node3D, mult: float, index: int) -> void:
	if not is_instance_valid(player) or not player.call("is_alive"):
		return
	for enemy: Node3D in _enemies_within(player.global_position, float(power["radius"])):
		_scorch(enemy, float(power["damage"]) * mult, player, Vector3.ZERO, index % 2 == 0)


func _firewall(power: Dictionary, player: Node3D, spot: Vector3, aim: Vector3, mult: float) -> void:
	if not is_instance_valid(player):
		return
	# atravessada na frente do herói, de ponta a ponta até encontrar uma parede
	var side := aim.cross(Vector3.UP).normalized()
	var ends: Array[Vector3] = []
	for sign: float in [-1.0, 1.0]:
		var reach := float(power["length"]) * 0.5
		var blocked: Dictionary = director.scenery_hit(spot + director.LOW, side * sign, reach)
		if not blocked.is_empty():
			reach = maxf(float(blocked["distance"]) - 0.3, 0.6)
		ends.append(spot + side * sign * reach)
	var seconds := float(power["duration"])
	_fx("firewall", {"at": spot, "a": ends[0], "b": ends[1], "seconds": seconds})
	for i in int(power["ticks"]):
		_later(seconds * i / float(power["ticks"]), _firewall_tick.bind(ends[0], ends[1], power, player, mult, i))


func _firewall_tick(a: Vector3, b: Vector3, power: Dictionary, player: Node3D, mult: float, index: int) -> void:
	for enemy: Node3D in _enemies_along(a, b, float(power["width"])):
		_scorch(enemy, float(power["damage"]) * mult, player, Vector3.ZERO, index % 2 == 0)


## Chão em chamas: quem pisa pega fogo. Também usado pela técnica (Passo de Brasa).
func burning_ground(center: Vector3, radius: float, dps: float, seconds: float, player: Node3D) -> void:
	_fx("burning_ground", {"at": center, "radius": radius, "seconds": seconds})
	for i in int(seconds / 0.5):
		_later(0.5 * i, _ground_tick.bind(center, radius, dps, player))


func _ground_tick(center: Vector3, radius: float, dps: float, player: Node3D) -> void:
	for enemy: Node3D in _enemies_within(center, radius):
		director._burn(player, enemy, "ground", dps, 1.2)


## Q do fogo: estoura as Brasas de todos em volta e deixa cada um queimando.
func combustion(player: Node3D, origin: Vector3, radius: float, damage: float, extra_burn: float) -> void:
	_fx("combustion", {"at": origin, "radius": radius})
	for enemy: Node3D in _enemies_within(origin, radius):
		var away := (enemy.global_position - origin)
		away.y = 0.0
		director._hit_enemy(enemy, damage, player, away.normalized() * 4.0, true, "fire_hit", true)
		if is_instance_valid(enemy) and enemy.call("is_alive"):
			director._burn(player, enemy, "burn", 6.0 * director.hero_damage_mult(player), 3.0 + extra_burn)


## Morreu com três Brasas: a explosão sai logo depois da queda e passa a Brasa adiante.
func ember_blast(center: Vector3, player: Node3D) -> void:
	_later(0.12, _ember_blast_now.bind(center, player))


func _ember_blast_now(center: Vector3, player: Node3D) -> void:
	_fx("ember_blast", {"at": center, "radius": GameData.EMBER_BLAST_RADIUS})
	for enemy: Node3D in _enemies_within(center, GameData.EMBER_BLAST_RADIUS):
		var away := enemy.global_position - center
		away.y = 0.0
		_scorch(enemy, GameData.EMBER_BLAST_DAMAGE * director.hero_damage_mult(player), player, away.normalized() * 4.0)


## Dano em círculo. extra: slow, root, push, big, fx (efeito no impacto).
func _area(center: Vector3, radius: float, damage: float, player: Node3D, extra: Dictionary) -> void:
	for enemy: Node3D in _enemies_within(center, radius):
		if extra.has("slow"):
			enemy.call("apply_slow", float(extra["slow"]))
		if extra.has("root"):
			enemy.call("apply_root", float(extra["root"]))
		var away := enemy.global_position - center
		away.y = 0.0
		if extra.has("ember"):
			_scorch(enemy, damage, player, away.normalized() * float(extra.get("push", 0.0)), true, bool(extra.get("big", false)))
			continue
		_hit(enemy, damage, player, away.normalized() * float(extra.get("push", 0.0)), bool(extra.get("big", false)))
	if extra.has("fx"):
		_fx(str(extra["fx"]), {"at": center, "radius": radius})


## Onda (em volta) e Pontapé (cone à frente).
func _burst_around(power: Dictionary, player: Node3D, mult: float, what: String, aim := Vector3.ZERO) -> void:
	if not is_instance_valid(player) or not player.call("is_alive"):
		return
	var origin := player.global_position
	for enemy: Node3D in _enemies_within(origin, float(power["radius"])):
		var away := enemy.global_position - origin
		away.y = 0.0
		if aim != Vector3.ZERO and not director.in_arc(enemy, origin, aim, float(power.get("arc", 360.0)) * 0.5):
			continue
		if power.has("root"):
			enemy.call("apply_root", float(power["root"]))
		_hit(enemy, float(power["damage"]) * mult, player, away.normalized() * float(power["push"]), what in ["kick", "wave"])
	_fx(what, {"at": origin, "aim": aim, "radius": float(power["radius"])})


func _spike(at: Vector3, power: Dictionary, player: Node3D, mult: float, struck: Dictionary) -> void:
	_fx("spike", {"at": at})
	for enemy: Node3D in _enemies_within(at, float(power["radius"])):
		if struck.has(enemy):
			continue
		struck[enemy] = true
		enemy.call("apply_root", float(power["root"]))
		_hit(enemy, float(power["damage"]) * mult, player, Vector3.ZERO)
		_fx("frozen", {"at": enemy.global_position, "seconds": float(power["root"])})


func _whirl_tick(power: Dictionary, player: Node3D, mult: float, index: int) -> void:
	if not is_instance_valid(player) or not player.call("is_alive"):
		return
	var origin := player.global_position
	for enemy: Node3D in _enemies_within(origin, float(power["radius"])):
		var away := enemy.global_position - origin
		away.y = 0.0
		_hit(enemy, float(power["damage"]) * mult, player, away.normalized() * 3.0)
	_fx("whirl", {"player": player.get_path(), "index": index, "radius": float(power["radius"])})


func _charge_step(at: Vector3, aim: Vector3, power: Dictionary, player: Node3D, mult: float, struck: Dictionary) -> void:
	for enemy: Node3D in _enemies_within(at + aim * 0.4, float(power["width"])):
		if struck.has(enemy):
			continue
		struck[enemy] = true
		enemy.call("apply_root", float(power["root"]))
		_hit(enemy, float(power["damage"]) * mult, player, aim * float(power["push"]), true)
		_fx("bash", {"at": enemy.global_position, "aim": aim, "seconds": float(power["root"])})


func _allies(center: Vector3, radius: float) -> Array:
	return get_tree().get_nodes_in_group("players").filter(func(ally: Node3D) -> bool:
		return ally.call("is_alive") and ally.global_position.distance_to(center) <= radius)


func _warcry(power: Dictionary, player: Node3D) -> void:
	if not is_instance_valid(player) or not player.call("is_alive"):
		return
	var seconds := float(power["duration"])
	for ally: Node3D in _allies(player.global_position, float(power["radius"])):
		_might[int(str(ally.name))] = {"until": _time + seconds, "bonus": float(power["bonus"])}
		ally.call("buff_from_server", "guard", seconds if ally == player else seconds * 0.6)
		_fx("might", {"player": ally.get_path(), "seconds": seconds})
	_fx("warcry", {"at": player.global_position, "radius": float(power["radius"])})


func _judgment(spot: Vector3, power: Dictionary, player: Node3D, mult: float) -> void:
	var radius := float(power["radius"])
	for enemy: Node3D in _enemies_within(spot, radius):
		_fx("pillar", {"at": enemy.global_position})
		_hit(enemy, float(power["damage"]) * mult, player, Vector3.ZERO, true)
	if is_instance_valid(player):
		var around := _allies(spot, radius + 1.0)
		if player.call("is_alive") and not around.has(player):
			around.append(player)
		for ally: Node3D in around:
			ally.call("heal_from_server", float(power["heal"]))
			_fx("blessed", {"at": ally.global_position})
	_fx("judgment", {"at": spot, "radius": radius})


## Flecha perfurante: tudo que estiver na linha até a primeira parede.
func _line(power: Dictionary, player: Node3D, flat: Vector3, spot: Vector3, mult: float) -> void:
	if not is_instance_valid(player) or not player.call("is_alive"):
		return
	var from := player.global_position + Vector3(0, 1.15, 0)
	var aim := _slope_aim(from, flat, spot)
	var reach := float(power["range"])
	var blocked: Dictionary = director.scenery_hit(from, aim, reach)
	if not blocked.is_empty():
		reach = float(blocked["distance"])
	_fx("pierce", {"at": from, "aim": aim, "reach": reach})
	for enemy: Node3D in director.get_enemies():
		if _ray_meets(from, aim, reach, enemy, float(power["width"])) >= 0.0 and director.clear_line(from, enemy):
			_hit(enemy, float(power["damage"]) * mult, player, flat * 6.0, true)


## Distância até onde a linha encosta no corpo, ou -1. Quem está atrás de quem atira não conta,
## mesmo encostado nele.
func _ray_meets(from: Vector3, way: Vector3, reach: float, enemy: Node3D, width: float) -> float:
	var to := enemy.global_position - from
	if to.x * way.x + to.z * way.z < 0.0:
		return -1.0
	return director._segment_meets(from, from + way * reach, enemy, width)


## Direção de um poder reto: sobe ou desce com o chão até a mira, para o feixe não entrar no
## barranco nem passar por cima de quem está mais baixo.
func _slope_aim(from: Vector3, flat: Vector3, spot: Vector3) -> Vector3:
	var far := Vector2(spot.x - from.x, spot.z - from.z).length() >= 4.0
	return director.shot_direction(from, flat, spot + Vector3(0, 1.1, 0) if far else Vector3.INF)


## Cinco flechas em leque: cada uma para no primeiro inimigo ou parede.
func _volley(power: Dictionary, player: Node3D, aim: Vector3, mult: float) -> void:
	if not is_instance_valid(player) or not player.call("is_alive"):
		return
	var from := player.global_position + Vector3(0, 1.15, 0)
	var arc := deg_to_rad(float(power["arc"]))
	var shots: Array = []
	var struck := {}
	for i in 5:
		var side := aim.rotated(Vector3.UP, arc * (i / 4.0 - 0.5))
		var way: Vector3 = director.shot_direction(from, side, Vector3.INF)
		var reach := float(power["range"])
		var blocked: Dictionary = director.scenery_hit(from, way, reach)
		if not blocked.is_empty():
			reach = float(blocked["distance"])
		var first: Node3D = null
		for enemy: Node3D in director.get_enemies():
			var along: float = _ray_meets(from, way, reach, enemy, 0.25)
			if along >= 0.0:
				first = enemy
				reach = maxf(along, 0.05)
		if first != null and not struck.has(first):
			struck[first] = true
			_hit(first, float(power["damage"]) * mult, player, side * 4.0)
		shots.append([way, reach + (float(first.get("radius")) * 0.6 if first != null else 0.0)])
	_fx("volley", {"at": from, "shots": shots})


func _launch_blast(spot: Vector3, power: Dictionary, player: Node3D) -> void:
	if is_instance_valid(player):
		_fx("blast_fly", {"at": player.global_position + Vector3(0, 1.3, 0), "spot": spot,
				"flight": float(power["flight"]), "radius": float(power["radius"])})


func _beam_start(power: Dictionary, player: Node3D, peer: int, flat: Vector3, spot: Vector3, mult: float) -> void:
	if not is_instance_valid(player) or not player.call("is_alive"):
		return
	var from := player.global_position + Vector3(0, 1.1, 0)
	var aim := _slope_aim(from, flat, spot)
	var reach := float(power["range"])
	var blocked: Dictionary = director.scenery_hit(from, aim, reach)
	if not blocked.is_empty():
		reach = float(blocked["distance"])
	_beams.append({"player": player, "peer": peer, "from": from, "aim": aim, "reach": reach, "mult": mult,
		"power": power, "until": _time + float(power["duration"]), "tick": 0.0})
	_fx("beam", {"peer": peer, "at": from, "aim": aim, "reach": reach, "seconds": float(power["duration"])})


func _summon_minion(player: Node3D, power: Dictionary, spot: Vector3, mult: float) -> void:
	if not is_instance_valid(player) or not player.call("is_alive"):
		return
	director.minions.call("summon", player, str(power["minion"]), spot, mult, float(power["range"]))


func _drain_start(power: Dictionary, player: Node3D, peer: int, flat: Vector3, spot: Vector3, mult: float) -> void:
	if not is_instance_valid(player) or not player.call("is_alive"):
		return
	var from := player.global_position + Vector3(0, 1.1, 0)
	var aim := _slope_aim(from, flat, spot)
	var reach := float(power["range"])
	var blocked: Dictionary = director.scenery_hit(from, aim, reach)
	if not blocked.is_empty():
		reach = float(blocked["distance"])
	_beams.append({"player": player, "peer": peer, "from": from, "aim": aim, "reach": reach, "mult": mult,
		"power": power, "until": _time + float(power["duration"]), "tick": 0.0, "drain": true})
	_fx("necro_drain", {"peer": peer, "at": from, "aim": aim, "reach": reach, "seconds": float(power["duration"])})


func _bone_detonate(power: Dictionary, player: Node3D, peer: int, spot: Vector3, mult: float) -> void:
	if not is_instance_valid(player) or not player.call("is_alive"):
		return
	var sacrificed: Vector3 = director.minions.call("sacrifice", peer)
	var center := sacrificed if sacrificed.is_finite() else spot
	var bonus := 1.0 + float(director.talent_stat(peer, "detonate_bonus_pct"))
	var radius := float(power["radius"]) * (1.0 + 0.5 * (bonus - 1.0))
	var dmg := float(power["damage"]) * mult * bonus * (1.25 if sacrificed.is_finite() else 1.0)
	_fx("necro_detonate", {"at": center, "radius": radius})
	for enemy: Node3D in _enemies_within(center, radius):
		enemy.call("apply_slow", float(power["slow"]))
		var away := enemy.global_position - center
		away.y = 0.0
		_hit(enemy, dmg, player, away.normalized() * 6.5, true, "spell_hit")
		if is_instance_valid(enemy) and bool(enemy.call("is_alive")):
			director.apply_decay(player, enemy, 5.0, 5.0)


func _forgotten_army(power: Dictionary, player: Node3D, mult: float) -> void:
	if not is_instance_valid(player) or not player.call("is_alive"):
		return
	var origin := player.global_position
	var radius := float(power["radius"])
	director.minions.call("summon_army", player, mult)
	_fx("necro_army", {"at": origin, "radius": radius})
	director.detonate_all_decay(player, origin, radius)
	for enemy: Node3D in _enemies_within(origin, radius):
		var away := enemy.global_position - origin
		away.y = 0.0
		_hit(enemy, float(power["damage"]) * mult, player, away.normalized() * 5.0, true, "spell_hit")


func _barrier(power: Dictionary, player: Node3D) -> void:
	if not is_instance_valid(player) or not player.call("is_alive"):
		return
	var seconds := float(power["duration"])
	player.call("buff_from_server", "guard", seconds)
	_fx("barrier", {"player": player.get_path(), "seconds": seconds})
	for ally: Node3D in _allies(player.global_position, float(power["radius"])):
		if ally != player:
			ally.call("buff_from_server", "guard", seconds * 0.6)
			_fx("barrier", {"player": ally.get_path(), "seconds": seconds * 0.6})


func _physics_process(delta: float) -> void:
	_time += delta
	if director == null or not multiplayer.is_server():
		return
	if not director.running:
		_pending.clear()
		_beams.clear()
		_might.clear()
		return
	for i in range(_pending.size() - 1, -1, -1):
		if _time >= float(_pending[i]["at"]):
			var action: Callable = _pending[i]["do"]
			_pending.remove_at(i)
			# o jogador pode ter saído entre o pedido e o golpe
			if action.get_bound_arguments().all(func(value: Variant) -> bool: return typeof(value) != TYPE_OBJECT or is_instance_valid(value)):
				action.call()
	for i in range(_beams.size() - 1, -1, -1):
		_beam_tick(i, delta)


func _beam_tick(i: int, delta: float) -> void:
	var beam: Dictionary = _beams[i]
	var player: Node3D = beam["player"] if is_instance_valid(beam["player"]) else null
	var from: Vector3 = beam["from"]
	# caiu, saiu do lugar (lampejo) ou o tempo acabou: o feixe some
	var broken: bool = player == null or not player.call("is_alive") \
			or Vector2(player.global_position.x - from.x, player.global_position.z - from.z).length() > 1.0
	var is_drain := bool(beam.get("drain", false))
	if broken or _time >= float(beam["until"]):
		_beams.remove_at(i)
		if broken:
			_fx("necro_drain_end" if is_drain else "beam_end", {"peer": int(beam["peer"])})
		return
	beam["tick"] = float(beam["tick"]) - delta
	if float(beam["tick"]) > 0.0:
		return
	var power: Dictionary = beam["power"]
	beam["tick"] = float(power["tick"])
	var aim: Vector3 = beam["aim"]
	var drained := false
	var peer := int(beam["peer"])
	for enemy: Node3D in director.get_enemies():
		if _ray_meets(from, aim, float(beam["reach"]), enemy, float(power["width"])) >= 0.0 and director.clear_line(from, enemy):
			enemy.call("apply_slow", 0.6)
			_hit(enemy, float(power["damage"]) * float(beam["mult"]), player, Vector3.ZERO)
			if is_drain:
				drained = true
				_fx("necro_drain_tick", {"at": enemy.global_position, "to": player.global_position})
				var accel := 1.0 + float(director.talent_stat(peer, "drain_haste"))
				director.accelerate_decay(player, enemy, 0.55 * accel)
	if is_drain and drained and is_instance_valid(player) and player.call("is_alive"):
		var heal := float(power.get("heal", 6.0)) * (1.0 + float(director.talent_stat(peer, "drain_heal_pct")))
		player.call("heal_from_server", heal)

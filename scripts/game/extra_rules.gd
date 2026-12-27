extends RefCounted
## Regras dos poderes à escolha (dados em extra_powers.gd). Só o servidor chama; `w` é o nó
## "Powers" (class_powers.gd), que tem as horas marcadas, os alvos e o envio dos efeitos.

const CHEST := Vector3(0, 0.9, 0)
const SPELL_HIT := {"ice": "spell_hit", "fire": "fire_hit", "thunder": "thunder_hit"}
## Freio do empurrão nos inimigos (enemy.gd): para andar d metros, a saída é raiz de 2·freio·d.
const KNOCK_BRAKE := 14.0
static var _count := 0


static func cast(w: Node, power: Dictionary, player: Node3D, aim: Vector3, spot: Vector3, mult: float) -> void:
	var delay := float(power["delay"])
	var origin := player.global_position
	_count += 1
	var id := _count
	match str(power["id"]):
		# --- Guardião
		"shockwave":
			w._later(delay, _shockwave.bind(w, power, player, aim, mult))
		"hook":
			w._later(delay, _hook.bind(w, power, player, aim, mult))
		"hammer":
			var flight := float(power["flight"])
			w._later(delay, _throw.bind(w, "x_hammer", power, player, spot, flight))
			w._later(delay + flight, _area.bind(w, power, player, spot, float(power["damage"]) * mult, 6.0, true))
		"hallow":
			w._later(delay, _hallow.bind(w, power, player, mult))
		"swordrain":
			w._later(delay, _send.bind(w, "x_swordfield", {"at": spot, "radius": power["radius"], "seconds": power["duration"]}))
			for i in int(power["ticks"]):
				w._later(delay + 0.1 + float(power["duration"]) * i / float(power["ticks"]), _sword.bind(w, power, player, spot, mult, i))
		# --- Arcanista
		"seekers":
			w._later(delay, _seekers.bind(w, power, player, spot, mult))
		"vortex":
			w._later(delay, _send.bind(w, "x_vortex", {"at": spot, "radius": power["radius"], "seconds": power["duration"], "el": _style(w, player)}))
			for i in int(power["ticks"]):
				w._later(delay + float(power["duration"]) * i / float(power["ticks"]), _pull.bind(w, power, player, spot, mult, i))
			w._later(delay + float(power["duration"]), _blast.bind(w, power, player, spot, float(power["radius"]) * 0.8, float(power["burst"]) * mult, {}, 7.0))
		"rune":
			w._later(delay, _send.bind(w, "x_rune", {"id": id, "at": spot, "radius": power["trigger"], "seconds": power["life"], "el": _style(w, player)}))
			w._later(delay + float(power["arm"]), _rune.bind(w, power, player, spot, mult, id, w._time + delay + float(power["life"])))
		"disc":
			w._later(delay, _disc.bind(w, power, player, aim, mult))
		"cataclysm":
			var side := aim.cross(Vector3.UP).normalized()
			var struck := {}
			for row in int(power["rows"]):
				var far := 2.2 + float(power["gap"]) * row
				for k in row + 1:
					var at := origin + aim * far + side * (k - row * 0.5) * float(power["radius"]) * 1.55
					if w.director.clear_point(origin + w.director.LOW, at + w.director.LOW):
						w._later(delay + float(power["beat"]) * row + 0.03 * k, _blast.bind(w, power, player, WorldTerrain.snap(at), float(power["radius"]), float(power["damage"]) * mult, struck, 6.0))
		# --- Patrulheiro
		"knives":
			w._later(delay, _knives.bind(w, power, player, mult))
		"net":
			var flight := float(power["flight"])
			w._later(delay, _throw.bind(w, "x_net", power, player, spot, flight))
			w._later(delay + flight, _area.bind(w, power, player, spot, float(power["damage"]) * mult, 0.0, true))
		"venom":
			var flight := float(power["flight"])
			w._later(delay, _throw.bind(w, "x_flask", power, player, spot, flight))
			w._later(delay + flight, _send.bind(w, "x_cloud", {"at": spot, "radius": power["radius"], "seconds": power["duration"]}))
			for i in int(power["ticks"]):
				w._later(delay + flight + float(power["duration"]) * i / float(power["ticks"]), _venom.bind(w, power, player, spot, mult))
		"falcon":
			w._later(delay, _falcon.bind(w, power, player, spot, mult))
		"cluster":
			w._later(delay, _cluster.bind(w, power, player, spot, mult))
		# --- Druida
		"thornburst":
			w._later(delay, _thorns.bind(w, power, player, mult))
		"swarm":
			w._later(delay, _swarm.bind(w, power, player, aim, spot, mult, id))
		"strangle":
			w._later(delay, _send.bind(w, "x_strangle", {"at": spot, "radius": power["radius"], "seconds": power["root"]}))
			for i in int(power["ticks"]):
				w._later(delay + 0.12 + float(power["beat"]) * i, _squeeze.bind(w, power, player, spot, mult, i))
		"moonbeam":
			w._later(delay, _send.bind(w, "x_moon", {"id": id, "at": spot, "radius": power["radius"], "seconds": power["duration"]}))
			w._later(delay + 0.1, _moon.bind(w, power, player, spot, mult, id, 0))
		"stampede":
			w._later(delay, _stampede.bind(w, power, player, aim, mult))
		# --- Necromante
		"crypt_hands":
			w._later(delay, _crypt_hands.bind(w, power, player, spot, mult))
		"soul_spiral":
			w._later(delay, _soul_spiral.bind(w, power, player, spot, mult))
		"bone_prison":
			w._later(delay, _send.bind(w, "x_bone_prison", {"at": spot, "radius": power["radius"], "seconds": power["root"]}))
			for i in int(power["ticks"]):
				w._later(delay + 0.14 + float(power["beat"]) * i, _squeeze.bind(w, power, player, spot, mult, i))
		"reaper_scythe":
			w._later(delay, _reaper_scythe.bind(w, power, player, aim, mult))
		"plague_nova":
			w._later(delay, _send.bind(w, "x_plague_nova", {"at": spot, "radius": power["radius"], "seconds": power["duration"]}))
			for i in int(power["ticks"]):
				w._later(delay + float(power["duration"]) * i / float(power["ticks"]), _plague_pool_tick.bind(w, power, player, spot, mult))
			w._later(delay + float(power["duration"]), _plague_pool_burst.bind(w, power, player, spot, mult))


# --- Ferramentas ------------------------------------------------------------------------

static func _alive(player: Variant) -> bool:
	return is_instance_valid(player) and player.is_inside_tree() and bool(player.call("is_alive"))


static func _there(enemy: Variant) -> bool:
	return is_instance_valid(enemy) and bool(enemy.call("is_alive"))


static func _style(w: Node, player: Node3D) -> String:
	return str(w.director.style_of_player(player)) if is_instance_valid(player) else ""


static func _send(w: Node, what: String, data: Dictionary) -> void:
	w._fx(what, data)


## Quanto dá para ir em linha reta antes de uma parede ou árvore.
static func _clear(w: Node, from: Vector3, way: Vector3, reach: float) -> float:
	var stop: Dictionary = w.director.scenery_hit(from + w.director.LOW, way, reach)
	return reach if stop.is_empty() else maxf(float(stop["distance"]) - 0.3, 0.6)


## Fere um inimigo e deixa o que o estilo deixa: lentidão, Brasa, Carga, marca ou Ritmo.
static func _strike(w: Node, power: Dictionary, player: Node3D, enemy: Node3D, damage: float, knock := Vector3.ZERO, big := false, tag := true) -> void:
	if not is_instance_valid(player):
		return
	var style := _style(w, player)
	w._hit(enemy, damage, player, knock, big, str(SPELL_HIT.get(style, "thorn_hit" if style in ["grove", "primal"] else "")))
	if not _there(enemy):
		return
	if power.has("root"):
		enemy.call("apply_root", float(power["root"]))
	if power.has("slow"):
		enemy.call("apply_slow", float(power["slow"]))
	if power.has("decay"):
		w.director.apply_decay(player, enemy, float(power["decay"]), 6.0)
	if not tag:
		return
	if style == "ice":
		enemy.call("apply_slow", 1.4)
	elif style in ["fire", "thunder", "dual", "guns"]:
		w._mark(enemy, player)


static func _area(w: Node, power: Dictionary, player: Node3D, center: Vector3, damage: float, push: float, big: bool) -> void:
	for enemy: Node3D in w._enemies_within(center, float(power["radius"])):
		_strike(w, power, player, enemy, damage, _away(center, enemy) * push, big)


static func _away(center: Vector3, enemy: Node3D) -> Vector3:
	var way := enemy.global_position - center
	way.y = 0.0
	return way.normalized()


static func _throw(w: Node, what: String, power: Dictionary, player: Node3D, spot: Vector3, flight: float) -> void:
	if _alive(player):
		w._fx(what, {"at": player.global_position + Vector3(0, 1.3, 0), "to": spot, "time": flight, "radius": power["radius"], "seconds": power.get("root", 0.0)})


static func _late(w: Node, power: Dictionary, player: Node3D, enemy: Variant, damage: float, knock: Vector3, big: bool) -> void:
	if _there(enemy) and is_instance_valid(player):
		_strike(w, power, player, enemy, damage, knock, big)


# --- Guardião ---------------------------------------------------------------------------

static func _shockwave(w: Node, power: Dictionary, player: Node3D, aim: Vector3, mult: float) -> void:
	if not _alive(player):
		return
	var from := player.global_position
	var reach := _clear(w, from, aim, float(power["range"]))
	w._fx("x_shockwave", {"at": from, "aim": aim, "reach": reach})
	var line: Array = w._enemies_along(from, from + aim * reach, float(power["width"]))
	for enemy: Node3D in line:
		var far := maxf((enemy.global_position - from).dot(aim), 0.0)
		w._later(far * 0.045, _late.bind(w, power, player, enemy, float(power["damage"]) * mult, aim * 3.0, true))
	if not line.is_empty():
		w.director.add_rhythm(player, 1)


static func _hook(w: Node, power: Dictionary, player: Node3D, aim: Vector3, mult: float) -> void:
	if not _alive(player):
		return
	var from := player.global_position
	var reach := _clear(w, from, aim, float(power["range"]))
	var line: Array = w._enemies_along(from, from + aim * reach, float(power["width"])).filter(func(e: Node3D) -> bool:
		return (e.global_position - from).dot(aim) > 0.0)
	var end := WorldTerrain.snap(from + aim * reach) + CHEST
	if not line.is_empty():
		end = (line[0] as Node3D).global_position + CHEST
	var flight := maxf(from.distance_to(end) / float(power["speed"]), 0.07)
	w._fx("x_hook", {"player": player.get_path(), "at": from, "to": end, "time": flight, "hit": not line.is_empty()})
	if not line.is_empty():
		w._later(flight, _hooked.bind(w, power, player, line[0], mult))


## O golpe pesado quebra a preparação; só bicho pequeno sai do lugar (enemy.take_damage).
static func _hooked(w: Node, power: Dictionary, player: Node3D, enemy: Variant, mult: float) -> void:
	if not _there(enemy) or not _alive(player):
		return
	var way: Vector3 = player.global_position - enemy.global_position
	way.y = 0.0
	var gap := maxf(way.length() - 1.6, 0.0)
	enemy.call("apply_taunt", player, float(power["taunt"]))
	_strike(w, power, player, enemy, float(power["damage"]) * mult, way.normalized() * sqrt(2.0 * KNOCK_BRAKE * gap), true)
	w.director.add_rhythm(player, 1)


static func _hallow(w: Node, power: Dictionary, player: Node3D, mult: float) -> void:
	if not _alive(player):
		return
	var at := player.global_position
	var seconds := float(power["duration"])
	w._fx("x_hallow", {"at": at, "radius": power["radius"], "seconds": seconds})
	for i in int(power["ticks"]):
		w._later(seconds * i / float(power["ticks"]), _hallow_tick.bind(w, power, player, at, mult, i))


static func _hallow_tick(w: Node, power: Dictionary, player: Node3D, at: Vector3, mult: float, index: int) -> void:
	for enemy: Node3D in w._enemies_within(at, float(power["radius"])):
		_strike(w, power, player, enemy, float(power["damage"]) * mult, Vector3.ZERO, false, index % 4 == 0)
	for ally: Node3D in w._allies(at, float(power["radius"])):
		ally.call("heal_from_server", float(power["heal"]))


## Três em cada quatro buscam alguém; as outras caem ao acaso.
static func _sword(w: Node, power: Dictionary, player: Node3D, center: Vector3, mult: float, index: int) -> void:
	var prey: Array = w._enemies_within(center, float(power["radius"]))
	var at := WorldTerrain.snap(center + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * sqrt(randf()) * float(power["radius"]))
	if index % 4 != 3 and not prey.is_empty():
		at = (prey[index % prey.size()] as Node3D).global_position
	w._fx("x_sword", {"at": at, "radius": power["strike"]})
	w._later(0.1, _sword_land.bind(w, power, player, at, mult))


static func _sword_land(w: Node, power: Dictionary, player: Node3D, at: Vector3, mult: float) -> void:
	for enemy: Node3D in w._enemies_within(at, float(power["strike"])):
		_strike(w, power, player, enemy, float(power["damage"]) * mult, Vector3.ZERO, true)


# --- Arcanista --------------------------------------------------------------------------

static func _seekers(w: Node, power: Dictionary, player: Node3D, spot: Vector3, mult: float) -> void:
	if not _alive(player):
		return
	var here := player.global_position
	var prey: Array = w._nearest(spot, float(power["radius"]), 5, [])
	if prey.is_empty():
		prey = w._nearest(here, float(power["range"]), 5, [])
	prey = prey.filter(func(e: Node3D) -> bool: return w.director.clear_line(here + w.director.LOW, e))
	var ends := PackedVector3Array()
	var paths := []
	for i in int(power["hits"]):
		if prey.is_empty():
			ends.append(spot + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / float(power["hits"])) * 0.9 + Vector3(0, 0.3, 0))
			continue
		var enemy: Node3D = prey[i % prey.size()]
		ends.append(enemy.global_position + CHEST)
		paths.append(enemy.get_path())
		w._later(float(power["beat"]) * i + float(power["flight"]), _late.bind(w, power, player, enemy, float(power["damage"]) * mult, Vector3.ZERO, false))
	w._fx("x_seekers", {"at": here + Vector3(0, 1.5, 0), "ends": ends, "prey": paths, "beat": power["beat"], "time": power["flight"], "el": _style(w, player)})


static func _pull(w: Node, power: Dictionary, player: Node3D, center: Vector3, mult: float, index: int) -> void:
	for enemy: Node3D in w._enemies_within(center, float(power["radius"])):
		var way := center - enemy.global_position
		way.y = 0.0
		var knock := Vector3.ZERO
		# abaixo de 4,9 m/s o bicho nem sente (enemy.PUSH_POWER); perto do meio já está bom
		if index % 3 == 0 and way.length() > 0.9:
			knock = way.normalized() * maxf(sqrt(2.0 * KNOCK_BRAKE * way.length()), 5.0)
		_strike(w, power, player, enemy, float(power["damage"]) * mult, knock, false, index == 0)


## Explosão do elemento. `struck` guarda quem já levou, para fileiras que se encostam.
static func _blast(w: Node, power: Dictionary, player: Node3D, at: Vector3, radius: float, damage: float, struck: Dictionary, push: float) -> void:
	w._fx("x_blast", {"at": at, "radius": radius, "el": _style(w, player)})
	for enemy: Node3D in w._enemies_within(at, radius):
		if struck.has(enemy.get_instance_id()):
			continue
		struck[enemy.get_instance_id()] = true
		_strike(w, power, player, enemy, damage, _away(at, enemy) * push, true)


## Fica olhando quem pisa, até explodir ou o tempo acabar.
static func _rune(w: Node, power: Dictionary, player: Node3D, at: Vector3, mult: float, id: int, until: float) -> void:
	if w._time >= until:
		w._fx("x_gone", {"id": id})
		return
	if w._enemies_within(at, float(power["trigger"])).is_empty():
		w._later(0.12, _rune.bind(w, power, player, at, mult, id, until))
		return
	w._fx("x_gone", {"id": id})
	_blast(w, power, player, at, float(power["radius"]), float(power["damage"]) * mult, {}, 5.0)


static func _disc(w: Node, power: Dictionary, player: Node3D, aim: Vector3, mult: float) -> void:
	if not _alive(player):
		return
	var from := player.global_position
	var reach := _clear(w, from, aim, float(power["range"]))
	var flight := reach / float(power["speed"])
	var end := WorldTerrain.snap(from + aim * reach)
	w._fx("x_disc", {"player": player.get_path(), "at": from, "to": end, "time": flight, "el": _style(w, player)})
	for enemy: Node3D in w._enemies_along(from, end, float(power["width"])):
		var far := clampf((enemy.global_position - from).dot(aim) / reach, 0.0, 1.0)
		w._later(flight * far, _late.bind(w, power, player, enemy, float(power["damage"]) * mult, Vector3.ZERO, true))
	w._later(flight + 0.08, _disc_back.bind(w, power, player, end, flight, mult))


static func _disc_back(w: Node, power: Dictionary, player: Node3D, from: Vector3, flight: float, mult: float) -> void:
	if not is_instance_valid(player):
		return
	var way := player.global_position - from
	for enemy: Node3D in w._enemies_along(from, player.global_position, float(power["width"])):
		var far := clampf((enemy.global_position - from).dot(way) / maxf(way.length_squared(), 0.1), 0.0, 1.0)
		w._later(flight * far, _late.bind(w, power, player, enemy, float(power["damage"]) * mult, Vector3.ZERO, false))


# --- Patrulheiro ------------------------------------------------------------------------

static func _knives(w: Node, power: Dictionary, player: Node3D, mult: float) -> void:
	if not _alive(player):
		return
	var at := player.global_position
	w._fx("x_knives", {"at": at, "radius": power["radius"]})
	for enemy: Node3D in w._enemies_within(at, float(power["radius"])):
		_strike(w, power, player, enemy, float(power["damage"]) * mult, _away(at, enemy) * 2.0)
		if _there(enemy):
			w.director._add_weapon_dot(player, enemy, "bleed", float(power["bleed"]) * mult, 4.0, Color(1.0, 0.45, 0.35))


static func _venom(w: Node, power: Dictionary, player: Node3D, at: Vector3, mult: float) -> void:
	for enemy: Node3D in w._enemies_within(at, float(power["radius"])):
		_strike(w, power, player, enemy, float(power["damage"]) * mult, Vector3.ZERO, false, false)
		if _there(enemy) and is_instance_valid(player):
			w.director._add_weapon_dot(player, enemy, "poison", float(power["poison"]) * mult, 3.0, Color(0.6, 0.95, 0.3))


static func _falcon(w: Node, power: Dictionary, player: Node3D, spot: Vector3, mult: float) -> void:
	if not _alive(player):
		return
	var here := player.global_position
	var prey: Array = w._nearest(spot, float(power["radius"]), int(power["hits"]), [])
	if prey.size() == 1:
		prey.append(prey[0])
	var stops := PackedVector3Array()
	var paths := []
	for i in prey.size():
		stops.append((prey[i] as Node3D).global_position + CHEST)
		paths.append((prey[i] as Node3D).get_path())
		w._later(0.3 + float(power["beat"]) * i, _late.bind(w, power, player, prey[i], float(power["damage"]) * mult, Vector3.ZERO, true))
	if stops.is_empty():
		stops.append(spot + CHEST)
	w._fx("x_falcon", {"at": here + Vector3(0, 3.4, 0), "stops": stops, "prey": paths, "lead": 0.3, "beat": power["beat"]})


static func _cluster(w: Node, power: Dictionary, player: Node3D, spot: Vector3, mult: float) -> void:
	if not _alive(player):
		return
	var spots := PackedVector3Array()
	for i in int(power["hits"]):
		var out := Vector3.ZERO if i == 0 else Vector3.RIGHT.rotated(Vector3.UP, TAU * i / (float(power["hits"]) - 1.0) + 0.4) * float(power["radius"]) * (0.55 if i % 2 == 0 else 0.85)
		if not w.director.clear_point(spot + w.director.LOW, spot + out + w.director.LOW):
			out *= 0.3
		spots.append(WorldTerrain.snap(spot + out))
		w._later(float(power["flight"]) + float(power["beat"]) * i, _bomb.bind(w, power, player, spots[i], mult))
	w._fx("x_cluster", {"at": player.global_position + Vector3(0, 1.4, 0), "spots": spots, "time": power["flight"], "beat": power["beat"], "radius": power["strike"]})


static func _bomb(w: Node, power: Dictionary, player: Node3D, at: Vector3, mult: float) -> void:
	for enemy: Node3D in w._enemies_within(at, float(power["strike"])):
		_strike(w, power, player, enemy, float(power["damage"]) * mult, _away(at, enemy) * 2.0, true)


# --- Druida -----------------------------------------------------------------------------

static func _thorns(w: Node, power: Dictionary, player: Node3D, mult: float) -> void:
	if not _alive(player):
		return
	var at := player.global_position
	w._fx("x_thorns", {"at": at, "radius": power["radius"]})
	_area(w, power, player, at, float(power["damage"]) * mult, float(power["push"]), true)


static func _swarm(w: Node, power: Dictionary, player: Node3D, aim: Vector3, spot: Vector3, mult: float, id: int) -> void:
	if not _alive(player):
		return
	w._fx("x_swarm", {"id": id, "at": player.global_position + aim * 0.8 + Vector3(0, 1.2, 0), "seconds": power["duration"]})
	_swarm_tick(w, power, player, null, spot, mult, id, 0)


static func _swarm_tick(w: Node, power: Dictionary, player: Node3D, prey: Variant, at: Vector3, mult: float, id: int, index: int) -> void:
	if index >= int(power["ticks"]) or not is_instance_valid(player):
		w._fx("x_gone", {"id": id})
		return
	var beat := float(power["duration"]) / float(power["ticks"])
	if not _there(prey):
		var near: Array = w._nearest(at, 3.0 if index == 0 else float(power["leap"]), 1, [])
		if near.is_empty() and index == 0:
			near = w._nearest(player.global_position, float(power["range"]), 1, [])
		prey = near[0] if not near.is_empty() else null
	if prey != null:
		at = (prey as Node3D).global_position
		w._later(beat * 0.7, _sting.bind(w, power, player, at, mult))
	w._fx("x_move", {"id": id, "to": at + Vector3(0, 1.1, 0), "time": beat * 0.7})
	# o alvo vai solto num vetor: se morrer antes, o enxame escolhe outro
	var next := [prey]
	w._later(beat, func() -> void: _swarm_tick(w, power, player if is_instance_valid(player) else null, next[0] if is_instance_valid(next[0]) else null, at, mult, id, index + 1))


static func _sting(w: Node, power: Dictionary, player: Node3D, at: Vector3, mult: float) -> void:
	for enemy: Node3D in w._nearest(at, float(power["radius"]), 3, []):
		_strike(w, power, player, enemy, float(power["damage"]) * mult)


static func _squeeze(w: Node, power: Dictionary, player: Node3D, at: Vector3, mult: float, index: int) -> void:
	for enemy: Node3D in w._enemies_within(at, float(power["radius"])):
		# só o primeiro aperto prende: quem entrar depois só se machuca
		_strike(w, power if index == 0 else {}, player, enemy, float(power["damage"]) * mult)


static func _moon(w: Node, power: Dictionary, player: Node3D, at: Vector3, mult: float, id: int, index: int) -> void:
	if index >= int(power["ticks"]) or not is_instance_valid(player):
		w._fx("x_gone", {"id": id})
		return
	for enemy: Node3D in w._enemies_within(at, float(power["radius"])):
		_strike(w, power, player, enemy, float(power["damage"]) * mult)
	var beat := float(power["duration"]) / float(power["ticks"])
	var near: Array = w._nearest(at, float(power["seek"]), 1, [])
	if not near.is_empty():
		var way: Vector3 = (near[0] as Node3D).global_position - at
		way.y = 0.0
		at = WorldTerrain.snap(at + way.limit_length(float(power["speed"]) * beat))
	w._fx("x_move", {"id": id, "to": at, "time": beat})
	w._later(beat, _moon.bind(w, power, player, at, mult, id, index + 1))


static func _stampede(w: Node, power: Dictionary, player: Node3D, aim: Vector3, mult: float) -> void:
	if not _alive(player):
		return
	var from := player.global_position
	var reach := _clear(w, from, aim, float(power["range"]))
	var flight := float(power["flight"]) * reach / float(power["range"])
	w._fx("x_stampede", {"at": from, "aim": aim, "reach": reach, "width": power["width"], "seconds": flight})
	var side := aim.cross(Vector3.UP)
	for enemy: Node3D in w._enemies_along(from, from + aim * reach, float(power["width"])):
		var rel := enemy.global_position - from
		var out := side * (1.0 if rel.dot(side) >= 0.0 else -1.0)
		w._later(flight * clampf(rel.dot(aim) / reach, 0.0, 1.0), _late.bind(w, power, player, enemy, float(power["damage"]) * mult, (aim * 0.8 + out * 0.6) * float(power["push"]), true))


# --- Necromante -------------------------------------------------------------------------

static func _crypt_hands(w: Node, power: Dictionary, player: Node3D, spot: Vector3, mult: float) -> void:
	if not _alive(player):
		return
	w._fx("x_crypt_hands", {"at": spot, "radius": power["radius"], "seconds": power["root"]})
	_area(w, power, player, spot, float(power["damage"]) * mult, 0.0, true)


static func _soul_spiral(w: Node, power: Dictionary, player: Node3D, spot: Vector3, mult: float) -> void:
	if not _alive(player):
		return
	var near: Array = w._nearest(spot, float(power["radius"]), int(power["hits"]), [])
	if near.is_empty():
		near = w._nearest(player.global_position, float(power["range"]), int(power["hits"]), [])
	var ends: Array = []
	var prey_ids: Array = []
	var beat := float(power["beat"])
	var flight := float(power["flight"])
	var heal_each := float(power.get("heal", 3.5)) * (1.0 + float(w.director.talent_stat(int(player.call("peer_id")), "drain_heal_pct")))
	for i in int(power["hits"]):
		var foe: Node3D = near[i % near.size()] if not near.is_empty() else null
		if foe != null:
			ends.append(foe.global_position + CHEST)
			prey_ids.append(foe.get_path())
			w._later(beat * i + flight, func() -> void:
				if _there(foe) and is_instance_valid(player):
					_strike(w, power, player, foe, float(power["damage"]) * mult, Vector3.ZERO, false)
					if _alive(player):
						player.call("heal_from_server", heal_each))
		else:
			var ang := TAU * float(i) / float(power["hits"])
			ends.append(spot + Vector3(cos(ang), 0.7, sin(ang)) * 1.8)
			prey_ids.append(NodePath())
	w._fx("x_soul_spiral", {"at": player.global_position + CHEST, "ends": ends, "prey": prey_ids, "beat": beat, "time": flight})


static func _reaper_scythe(w: Node, power: Dictionary, player: Node3D, aim: Vector3, mult: float) -> void:
	if not _alive(player):
		return
	var from := player.global_position
	var reach := _clear(w, from, aim, float(power["range"]))
	var tip := WorldTerrain.snap(from + aim * reach)
	var half := reach / maxf(float(power["speed"]), 1.0)
	w._fx("x_reaper_scythe", {"player": player.get_path(), "at": from, "to": tip, "time": half})
	for enemy: Node3D in w._enemies_along(from, tip, float(power["width"])):
		var along := clampf((enemy.global_position - from).dot(aim) / maxf(reach, 0.1), 0.0, 1.0)
		w._later(half * along, _late.bind(w, power, player, enemy, float(power["damage"]) * mult, aim * 2.0, true))
		w._later(half + half * (1.0 - along), _late.bind(w, power, player, enemy, float(power["damage"]) * mult, -aim * 2.0, false))


static func _plague_pool_tick(w: Node, power: Dictionary, player: Node3D, spot: Vector3, mult: float) -> void:
	if not is_instance_valid(player):
		return
	for enemy: Node3D in w._enemies_within(spot, float(power["radius"])):
		_strike(w, power, player, enemy, float(power["damage"]) * mult, Vector3.ZERO, false)


static func _plague_pool_burst(w: Node, power: Dictionary, player: Node3D, spot: Vector3, mult: float) -> void:
	if not is_instance_valid(player):
		return
	w._fx("x_plague_burst", {"at": spot, "radius": power["radius"]})
	for enemy: Node3D in w._enemies_within(spot, float(power["radius"])):
		_strike(w, power, player, enemy, float(power["burst"]) * mult, _away(spot, enemy) * 5.0, true)

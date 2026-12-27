extends Node
## Transformações do Druida (dados em druid_data.gd). Filho do GameDirector com o nome "Forms":
## o anfitrião decide quem está em que forma, cobra a mana, conta o tempo e resolve os poderes;
## o herói (player_controller.form) só mostra.

const GameData = preload("res://scripts/game/game_data.gd")
const DruidData = preload("res://scripts/game/druid_data.gd")
const TICK := 0.5

var director: Node
var _forms := {}      # peer -> {"form", "until", "tick"}
var _time := 0.0


func form_of(peer: int) -> String:
	if multiplayer.is_server():
		return str((_forms.get(peer, {}) as Dictionary).get("form", ""))
	var player: Node3D = director.player_for_peer(peer)
	return str(player.get("form")) if player != null else ""


func clear() -> void:
	for peer: int in _forms.keys():
		release(peer)
	_forms.clear()


func _physics_process(delta: float) -> void:
	_time += delta
	if director == null or _forms.is_empty() or not multiplayer.is_server():
		return
	for peer: int in _forms.keys():
		var state: Dictionary = _forms[peer]
		var player: Node3D = director.player_for_peer(peer)
		if player == null:
			_forms.erase(peer)
			continue
		if not director.running or not player.call("is_alive"):
			release(peer)
		elif _time >= float(state["until"]):
			release(peer, "A forma se desfez")
		elif DruidData.is_flyer(str(state["form"])) and bool(director.pets.call("indoors", player)):
			release(peer, "Aqui dentro não dá para voar")
		elif _time >= float(state["tick"]):
			state["tick"] = _time + TICK
			if not bool(player.call("spend_mana_from_server", drain(peer, player) * TICK)) or float(player.get("mana")) < 0.5:
				release(peer, "Sem mana!")


## Mana por segundo da forma em uso.
func drain(peer: int, player: Node3D) -> float:
	var form := form_of(peer)
	if form.is_empty():
		return 0.0
	var rate := float(DruidData.FORM[form]["drain"])
	if DruidData.is_flyer(form) and bool(player.call("out_of_reach")):
		rate = DruidData.EAGLE_HIGH_DRAIN
	return rate * (1.0 - minf(float(director.talent_stat(peer, "form_drain_pct")), 0.6))


## Quanto da mana do golpe básico volta. Fora do alcance dos bichos, nada: ninguém luta de graça.
func basic_mana_share(player: Node3D) -> float:
	if form_of(int(player.call("peer_id"))).is_empty():
		return 1.0
	return 0.0 if bool(player.call("out_of_reach")) else DruidData.BASIC_MANA


## Por que o poder não pode sair agora ("" = pode). Vale antes de cobrar mana e recarga.
func problem(player: Node3D, power: Dictionary) -> String:
	var form := str(power.get("form", ""))
	if DruidData.is_flyer(form) and bool(director.pets.call("indoors", player)):
		return "Aqui dentro não dá para voar"
	var cur := form_of(int(player.call("peer_id")))
	if bool(player.get("swimming")) and not DruidData.is_swimmer(form) and str(power["id"]) != "form_human" \
			and not DruidData.is_swimmer(cur):
		return "Na água, só formas aquáticas"
	return ""


func _shift(player: Node3D, peer: int, form: String) -> void:
	if not _alive(player):
		return
	var info: Dictionary = DruidData.FORM[form]
	var seconds := float(info["seconds"]) + float(director.talent_stat(peer, "form_seconds"))
	_forms[peer] = {"form": form, "until": _time + seconds, "tick": _time + TICK}
	player.rpc("_rpc_form", form, seconds, "", 0.0)
	_fx("druid_shift", {"player": player.get_path(), "at": player.global_position, "form": form})
	var heal := float(director.talent_stat(peer, "form_heal"))
	if heal > 0.0:
		player.call("heal_from_server", heal)
	if float(director.talent_stat(peer, "bear_roar")) > 0.0:
		var at := _feet(player)
		for enemy: Node3D in _powers()._enemies_within(at, 6.0):
			enemy.call("apply_taunt", player, 3.0)
		for ally: Node3D in _powers()._allies(player.global_position, director.Talents.AURA_RADIUS):
			if ally != player:
				ally.call("buff_from_server", "guard", 2.0)


## Volta a humano; a recarga da forma começa a contar daqui.
func release(peer: int, why := "") -> void:
	var form := form_of(peer)
	_forms.erase(peer)
	var player: Node3D = director.player_for_peer(peer)
	if player == null or form.is_empty():
		return
	director.passives.harvest(player)
	var id := "form_" + form
	var rest := 0.0
	for group_key: String in ["grove", "primal"]:
		for power: Dictionary in DruidData.POWERS[group_key]:
			if power["id"] == id:
				rest = float(director.power_cooldown(peer, power))
	var powers := _powers()
	powers._ready_at[[peer, "druid", id]] = powers._time + rest
	player.rpc("_rpc_form", "", 0.0, id, rest)
	_fx("druid_shift", {"player": player.get_path(), "at": player.global_position, "form": ""})
	if not why.is_empty():
		director.float_text(player.global_position + Vector3(0, 2.1, 0), why, "hurt")


## Tecla H transformado: passa direto para a fera do mesmo papel no outro caminho.
## "" = pode; senão, por que não.
func twin_problem(peer: int, player: Node3D) -> String:
	var power := _twin_power(peer)
	if power.is_empty():
		return "?"
	var title := str(power["label"])
	if int(director.level_of(peer)) < int(power["unlock_level"]):
		return "%s: nível %d" % [title, int(power["unlock_level"])]
	var powers := _powers()
	var rest: float = float(powers._ready_at.get([peer, "druid", str(power["id"])], 0.0)) - powers._time
	if rest > 0.0:
		return "%s descansando: %d s" % [title, ceili(rest)]
	if float(player.get("mana")) + 0.5 < float(director.power_mana(peer, power)):
		return "Sem mana!"
	return ""


func shift_to_twin(player: Node3D, peer: int, path: String) -> void:
	var power := _twin_power(peer)
	if power.is_empty() or not bool(player.call("spend_mana_from_server", float(director.power_mana(peer, power)))):
		return
	director.set_style(peer, path)      # solta a fera de agora; o descanso dela começa a contar
	_shift(player, peer, str(power["form"]))


func _twin_power(peer: int) -> Dictionary:
	var twin := DruidData.twin_of(form_of(peer))
	for path: String in ["grove", "primal"]:
		for power: Dictionary in DruidData.POWERS[path]:
			if not twin.is_empty() and str(power.get("form", "")) == twin:
				return power
	return {}


func _powers() -> Node:
	return director.get_node("Powers")


func _fx(what: String, data: Dictionary) -> void:
	_powers()._fx(what, data)


## Bicho de quem lança: o efeito escolhe a cor e o jeito por ele (spirit_fx.gd).
func _shape(player: Node3D) -> String:
	return str(player.get("form"))


func _later(seconds: float, what: Callable) -> void:
	_powers()._later(seconds, what)


func _alive(player: Node3D) -> bool:
	return is_instance_valid(player) and player.is_inside_tree() and bool(player.call("is_alive"))


## Chão embaixo do Druida: a águia luta do alto, mas a área dos golpes é medida no chão.
func _feet(player: Node3D) -> Vector3:
	var at := player.global_position
	return Vector3(at.x, player.call("_flight_ground", at), at.z) if bool(player.get("flying")) else at


func _hit_area(center: Vector3, radius: float, damage: float, player: Node3D, extra := {}) -> void:
	if _alive(player):
		_powers()._area(center, radius, damage, player, extra)


func _heal_tick(player: Node3D, amount: float) -> void:
	if _alive(player):
		player.call("heal_from_server", amount)


## Cura na hora e aos poucos.
func _mend(player: Node3D, now: float, over: float, seconds: float) -> void:
	if now > 0.0:
		player.call("heal_from_server", now)
	for i in int(seconds):
		_later(i + 1.0, _heal_tick.bind(player, over / seconds))
	_fx("druid_mend", {"player": player.get_path(), "seconds": seconds})


# --- Barra 1 a 5 ---------------------------------------------------------------------

func cast(power: Dictionary, player: Node3D, peer: int, aim: Vector3, spot: Vector3, travel: Vector3) -> void:
	var powers := _powers()
	var origin := _feet(player)
	var mult: float = powers._damage_mult(player)
	var delay := float(power["delay"])
	var id := str(power["id"])
	if power.has("form"):
		_fx("druid_gather", {"player": player.get_path(), "seconds": delay})
		_later(delay, _shift.bind(player, peer, str(power["form"])))
		return
	match id:
		"form_human":
			_later(delay, release.bind(peer))
		"lifebreath":
			_fx("druid_gather", {"player": player.get_path(), "seconds": delay})
			_later(delay, _breath.bind(power, player, peer))
		"runic_pulse":
			_fx("druid_gather", {"player": player.get_path(), "seconds": delay})
			_later(delay, _runic_pulse.bind(power, player, peer, mult))
		"rend", "seismic_punch", "rending_bite":
			for i in 2:
				_later(delay + float(power["beat"]) * i, _slash.bind(power, player, aim, mult, i))
		"ghostrush", "bullrush", "behemoth_charge":
			_later(float(power["move"]["at"]), _rush.bind(power, player, origin, travel, aim, mult))
		"frenzy", "chest_drum":
			for i in int(power["ticks"]):
				_later(delay + float(power["beat"]) * i, _frenzy.bind(power, player, aim, mult, i))
		"boulder_toss":
			_later(delay, _throw_boulder.bind(power, player, aim, spot, mult))
		"quake", "runic_quake":
			_later(delay, _quake.bind(power, player, mult))
		"rootline", "tusk_roots":
			_later(delay, _root_line.bind(power, player, aim, mult))
		"featherstorm", "rune_feathers":
			_later(delay, _fx.bind("druid_storm", {"at": spot, "radius": power["radius"], "seconds": power["duration"], "form": _shape(player)}))
			for i in int(power["ticks"]):
				_later(delay + 0.22 + float(power["duration"]) * i / float(power["ticks"]),
						_hit_area.bind(spot, float(power["radius"]), float(power["damage"]) * mult, player))
		"gale", "tempest_gale":
			_later(delay, _gale.bind(power, player, aim, mult))
		"skyclaw", "storm_talons":
			_later(delay, _talons.bind(power, player, spot, mult))
		"waterjet":
			_later(delay, _jet_start.bind(power, player, aim))
			for i in int(power["ticks"]):
				_later(delay + float(power["duration"]) * i / float(power["ticks"]), _jet_tick.bind(power, player, aim, mult))
		"tide", "hammer_wave":
			_later(delay, _tide.bind(power, player, aim, mult))
		"whirlpool", "abyss_whirl":
			_later(delay, _fx.bind("druid_whirl", {"at": spot, "radius": power["radius"], "seconds": power["duration"]}))
			for i in int(power["ticks"]):
				_later(delay + float(power["duration"]) * i / float(power["ticks"]), _whirl_tick.bind(power, player, spot, mult))


func _breath(power: Dictionary, player: Node3D, peer: int) -> void:
	if not _alive(player):
		return
	var more := 1.0 + float(director.talent_stat(peer, "grove_heal_pct"))
	_fx("druid_breath", {"at": player.global_position, "radius": float(power["radius"])})
	for ally: Node3D in _powers()._allies(player.global_position, float(power["radius"])):
		_mend(ally, float(power["heal"]) * more, float(power["over"]) * more, float(power["seconds"]))


func _runic_pulse(power: Dictionary, player: Node3D, peer: int, mult: float) -> void:
	if not _alive(player):
		return
	var at := player.global_position
	var radius := float(power["radius"])
	var more := 1.0 + float(director.talent_stat(peer, "grove_heal_pct"))
	_fx("druid_pulse", {"at": at, "radius": radius})
	for ally: Node3D in _powers()._allies(at, radius):
		_mend(ally, float(power["heal"]) * more, float(power["over"]) * more, float(power["seconds"]))
	_hit_area(at, radius, float(power["damage"]) * mult, player, {"slow": power["slow"], "push": 3.5, "big": true})


## A rocha sai das mãos do Gorila e só fere quando cai.
func _throw_boulder(power: Dictionary, player: Node3D, aim: Vector3, spot: Vector3, mult: float) -> void:
	if not _alive(player):
		return
	var from := player.global_position + aim * 0.9 + Vector3(0, 1.9, 0)
	var flight := clampf(from.distance_to(spot) / 24.0, 0.16, 0.4)
	_fx("druid_boulder", {"at": from, "to": spot, "radius": float(power["radius"]), "seconds": flight, "form": _shape(player)})
	_later(flight, _boulder.bind(power, player, spot, mult))


func _boulder(power: Dictionary, player: Node3D, spot: Vector3, mult: float) -> void:
	if not _alive(player):
		return
	_hit_area(spot, float(power["radius"]), float(power["damage"]) * mult, player,
			{"root": power["root"], "push": 5.0, "big": true})


func _slash(power: Dictionary, player: Node3D, aim: Vector3, mult: float, index: int) -> void:
	if not _alive(player):
		return
	var at := player.global_position
	_fx("druid_rend", {"at": at, "aim": aim, "reach": float(power["range"]), "flip": index == 1, "form": _shape(player)})
	for enemy: Node3D in _powers()._enemies_within(at, float(power["range"])):
		if not director.in_arc(enemy, at, aim, float(power["arc"]) * 0.5):
			continue
		_powers()._hit(enemy, float(power["damage"]) * mult, player, aim * 3.0, index == 1)
		if index == 1 and is_instance_valid(enemy) and enemy.call("is_alive"):
			if power.has("bleed"):
				director._add_weapon_dot(player, enemy, "bleed", float(power["bleed"]) * mult, 4.0, Color(0.35, 1.0, 0.62))
			if power.has("slow"):
				enemy.call("apply_slow", float(power["slow"]))


## Investida em linha: fere quando o bicho passa por cada um.
func _rush(power: Dictionary, player: Node3D, origin: Vector3, travel: Vector3, aim: Vector3, mult: float) -> void:
	if not _alive(player):
		return
	var bear: bool = str(power["id"]) in ["bullrush", "behemoth_charge"]
	var end := origin + travel
	var length := maxf(travel.length(), 0.1)
	_fx("druid_rush", {"at": origin, "to": end, "bear": bear, "player": player.get_path(), "seconds": float(power["move"]["time"]), "form": _shape(player)})
	for enemy: Node3D in _powers()._enemies_along(origin, end + aim * 0.6, float(power["width"])):
		var along := clampf((enemy.global_position - origin).dot(aim) / length, 0.0, 1.0)
		var side := aim.cross(Vector3.UP) * (1.0 if (enemy.global_position - origin).dot(aim.cross(Vector3.UP)) >= 0.0 else -1.0)
		_later(float(power["move"]["time"]) * along, _rush_hit.bind(enemy, player, float(power["damage"]) * mult,
				(aim * 6.0 + side * 5.0) if bear else aim * 1.5))


func _rush_hit(enemy: Variant, player: Node3D, damage: float, knock: Vector3) -> void:
	if _alive(player) and is_instance_valid(enemy) and enemy.call("is_alive"):
		_powers()._hit(enemy, damage, player, knock, true)


func _frenzy(power: Dictionary, player: Node3D, aim: Vector3, mult: float, index: int) -> void:
	if not _alive(player):
		return
	var last := index == int(power["ticks"]) - 1
	var at := player.global_position
	_fx("druid_frenzy", {"at": at, "aim": aim, "radius": float(power["radius"]), "index": index, "last": last, "form": _shape(player)})
	_hit_area(at, float(power["radius"]), float(power["damage"]) * mult * (1.6 if last else 1.0), player,
			{"push": 7.0 if last else 0.0, "big": last})


func _quake(power: Dictionary, player: Node3D, mult: float) -> void:
	if not _alive(player):
		return
	var at := player.global_position
	_fx("druid_quake", {"at": at, "radius": float(power["radius"]), "form": _shape(player)})
	_hit_area(at, float(power["radius"]), float(power["damage"]) * mult, player,
			{"root": power["root"], "slow": power["slow"], "push": 3.0, "big": true})


func _root_line(power: Dictionary, player: Node3D, aim: Vector3, mult: float) -> void:
	if not _alive(player):
		return
	var from := player.global_position
	var reach := float(power["range"])
	var stop: Dictionary = director.scenery_hit(from + director.LOW, aim, reach)
	if not stop.is_empty():
		reach = maxf(float(stop["distance"]) - 0.3, 1.0)
	_fx("druid_roots", {"at": from, "aim": aim, "reach": reach, "form": _shape(player)})
	for enemy: Node3D in _powers()._enemies_along(from, from + aim * reach, float(power["width"])):
		var away := maxf((enemy.global_position - from).dot(aim), 0.0)
		_later(away * 0.045, _root_hit.bind(enemy, player, float(power["damage"]) * mult, float(power["root"])))


func _root_hit(enemy: Variant, player: Node3D, damage: float, root: float) -> void:
	if _alive(player) and is_instance_valid(enemy) and enemy.call("is_alive"):
		enemy.call("apply_root", root)
		_powers()._hit(enemy, damage, player, Vector3.ZERO, true)


func _gale(power: Dictionary, player: Node3D, aim: Vector3, mult: float) -> void:
	if not _alive(player):
		return
	var at := _feet(player)
	_fx("druid_gale", {"at": at, "from": player.global_position, "aim": aim, "reach": float(power["range"]), "arc": float(power["arc"]), "form": _shape(player)})
	for enemy: Node3D in _powers()._enemies_within(at, float(power["range"])):
		if director.in_arc(enemy, at, aim, float(power["arc"]) * 0.5):
			enemy.call("apply_slow", float(power["slow"]))
			_powers()._hit(enemy, float(power["damage"]) * mult, player, aim * 10.0, true)


func _talons(power: Dictionary, player: Node3D, spot: Vector3, mult: float) -> void:
	if not _alive(player):
		return
	var prey: Array = _powers()._enemies_within(spot, float(power["radius"]))
	prey.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(spot) < b.global_position.distance_squared_to(spot))
	prey = prey.slice(0, int(power["targets"]))
	var marks := PackedVector3Array()
	for enemy: Node3D in prey:
		marks.append(enemy.global_position)
	if marks.is_empty():
		marks.append(spot)
	_fx("druid_talons", {"at": spot, "marks": marks, "form": _shape(player)})
	for i in prey.size():
		_later(0.2 + 0.07 * i, _rush_hit.bind(prey[i], player, float(power["damage"]) * mult, Vector3.ZERO))


func _jet_reach(power: Dictionary, from: Vector3, aim: Vector3) -> float:
	var stop: Dictionary = director.scenery_hit(from + director.LOW, aim, float(power["range"]))
	return float(power["range"]) if stop.is_empty() else maxf(float(stop["distance"]), 1.0)


func _jet_start(power: Dictionary, player: Node3D, aim: Vector3) -> void:
	if _alive(player):
		_fx("druid_jet", {"player": player.get_path(), "at": player.global_position, "aim": aim,
				"reach": _jet_reach(power, player.global_position, aim), "seconds": float(power["duration"])})


func _jet_tick(power: Dictionary, player: Node3D, aim: Vector3, mult: float) -> void:
	if not _alive(player):
		return
	var from := player.global_position
	for enemy: Node3D in _powers()._enemies_along(from, from + aim * _jet_reach(power, from, aim), float(power["width"])):
		_powers()._hit(enemy, float(power["damage"]) * mult, player, aim * 2.0)


func _tide(power: Dictionary, player: Node3D, aim: Vector3, mult: float) -> void:
	if not _alive(player):
		return
	var from := player.global_position
	var reach := _jet_reach(power, from, aim)
	var flight := float(power["flight"])
	_fx("druid_tide", {"at": from, "aim": aim, "reach": reach, "width": float(power["width"]), "seconds": flight})
	for enemy: Node3D in _powers()._enemies_along(from, from + aim * reach, float(power["width"])):
		var away := clampf((enemy.global_position - from).dot(aim) / reach, 0.0, 1.0)
		_later(flight * away, _rush_hit.bind(enemy, player, float(power["damage"]) * mult, aim * 8.0))
	var more := 1.0 + float(director.talent_stat(int(player.call("peer_id")), "grove_heal_pct"))
	for ally: Node3D in _powers()._allies(from, reach + 1.0):
		var off := ally.global_position - from
		if ally == player or (off.dot(aim) > 0.0 and off.cross(aim).length() <= float(power["width"]) + 0.5):
			ally.call("heal_from_server", float(power["heal"]) * more)


func _whirl_tick(power: Dictionary, player: Node3D, spot: Vector3, mult: float) -> void:
	if not _alive(player):
		return
	for enemy: Node3D in _powers()._enemies_within(spot, float(power["radius"])):
		var way := spot - enemy.global_position
		way.y = 0.0
		enemy.call("apply_slow", float(power["slow"]))
		_powers()._hit(enemy, float(power["damage"]) * mult, player, way.limit_length(1.0) * 4.0)


# --- Q e técnica ---------------------------------------------------------------------

func special(data: Dictionary, player: Node3D, aim: Vector3, mult: float) -> void:
	var from := _feet(player)
	if str(data["id"]) in ["bear_roar", "elephant_roar"]:
		_later(float(data["delay"]), _guardian_roar.bind(data, player, mult))
		return
	# bote, mergulho e salto: vai até o primeiro inimigo da frente ou o alcance todo
	var length := float(data["range"])
	var stop: Dictionary = director.scenery_hit(from + director.LOW, aim, length)
	if not stop.is_empty():
		length = maxf(float(stop["distance"]) - 0.6, 0.0)
	var prey: Array = _powers()._enemies_along(from, from + aim * length, 0.9)
	if not prey.is_empty():
		var near: Node3D = prey[0]
		length = clampf((near.global_position - from).dot(aim) - float(near.get("radius")) - 0.7, 0.0, length)
	var travel := aim * length
	player.rpc_id(int(player.call("peer_id")), "_form_move", travel, float(data["at"]), float(data["fly"]))
	_fx("druid_spring", {"player": player.get_path(), "at": from, "form": str(data["id"]).get_slice("_", 0), "seconds": float(data["at"]) + float(data["fly"])})
	_later(float(data["at"]) + float(data["fly"]), _land.bind(data, player, from + travel, aim, mult))


func _land(data: Dictionary, player: Node3D, planned: Vector3, aim: Vector3, mult: float) -> void:
	if not _alive(player):
		return
	var at := _feet(player)
	if at.distance_to(planned) > 2.5:      # a posição do dono ainda não chegou: vale o combinado
		at = planned
	_fx("druid_land", {"at": at, "aim": aim, "radius": float(data["radius"]), "form": str(data["id"]).get_slice("_", 0)})
	var extra := {"push": 4.0, "big": true}
	if data.has("root"):
		extra["root"] = data["root"]
	_hit_area(at + aim * 0.5, float(data["radius"]), float(data["damage"]) * mult, player, extra)


func _guardian_roar(data: Dictionary, player: Node3D, mult: float) -> void:
	if not _alive(player):
		return
	var at := player.global_position
	_fx("druid_roar", {"at": at, "radius": float(data["radius"]), "form": _shape(player)})
	for enemy: Node3D in _powers()._enemies_within(at, float(data["radius"])):
		enemy.call("apply_taunt", player, float(data["taunt"]))
		_powers()._hit(enemy, float(data["damage"]) * mult, player, (enemy.global_position - at).normalized() * 2.0)
	player.call("buff_from_server", "guard", float(data["guard"]))


func technique(player: Node3D) -> void:
	var peer := int(player.call("peer_id"))
	var at := player.global_position
	match form_of(peer):
		"tiger":
			var powers := _powers()
			powers._might[peer] = {"until": powers._time + 6.0, "bonus": 0.25}
			player.call("buff_from_server", "haste20", 6.0)
			_fx("druid_hunt", {"player": player.get_path(), "at": at, "seconds": 6.0})
		"gorilla":
			var powers := _powers()
			powers._might[peer] = {"until": powers._time + 6.0, "bonus": 0.25}
			player.call("buff_from_server", "guard", 3.0)
			_fx("druid_hunt", {"player": player.get_path(), "at": at, "seconds": 6.0, "form": "gorilla"})
		"bear":
			player.call("buff_from_server", "guard", 4.0)
			_mend(player, 0.0, 32.0, 4.0)
			_fx("druid_bark", {"player": player.get_path(), "at": at, "seconds": 4.0})
		"elephant":
			player.call("buff_from_server", "guard", 4.0)
			_mend(player, 0.0, 36.0, 4.0)
			_fx("druid_bark", {"player": player.get_path(), "at": at, "seconds": 4.0, "form": "elephant"})
		"eagle", "griffin":
			for ally: Node3D in _powers()._allies(at, 8.5):
				ally.call("buff_from_server", "haste25", 5.0)
				_fx("druid_wind", {"player": ally.get_path(), "seconds": 5.0, "form": _shape(player)})
		"dolphin":
			_fx("druid_song", {"at": at, "radius": 6.0})
			var more := 1.0 + float(director.talent_stat(peer, "grove_heal_pct"))
			for ally: Node3D in _powers()._allies(at, 6.0):
				_mend(ally, 12.0 * more, 24.0 * more, 4.0)
		"shark":
			_fx("druid_song", {"at": at, "radius": 6.0})
			player.call("buff_from_server", "haste20", 5.0)
			var more := 1.0 + float(director.talent_stat(peer, "grove_heal_pct"))
			for ally: Node3D in _powers()._allies(at, 6.0):
				_mend(ally, 12.0 * more, 24.0 * more, 4.0)

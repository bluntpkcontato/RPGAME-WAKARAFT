extends Node3D
## The host owns the hunger, fruit inventory and drops. Clients draw snapshots.

const Data = preload("res://scripts/game/game_data.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const DEFAULT_STATUS := {"hunger": 100.0, "fruit": 0, "health_potion": 0, "strength_potion": 0, "defense_potion": 0, "bandage": 0, "antidote": 0, "technique": false}
const PICKUP_DISTANCE := 1.25

var _characters := {}
var _drops := {}
var _visuals := {}
var _last_id := 0
var _hunger_time := 0.0
var _pickup_time := 0.0
var _starvation_time := 0.0
var _dirty := false
var _potion_uses := {}
var _fruit_mat := LowPoly.material("#e45b48", 0.0, 0.18)
var _leaf_mat := LowPoly.material("#89b752")

@onready var _director := get_parent()


func reset() -> void:
	_characters = {}
	_drops = {}
	_last_id = 0
	_hunger_time = 0.0
	_pickup_time = 0.0
	_starvation_time = 0.0
	_dirty = false
	_potion_uses.clear()
	_draw_drops()


func status(peer: int) -> Dictionary:
	return _characters.get(peer, DEFAULT_STATUS)


func join_peer(peer: int, saved: Variant) -> void:
	var record: Dictionary = saved if saved is Dictionary else {}
	var hunger := _number(record.get("hunger"), 100.0)
	var fruit := _number(record.get("fruit"), 0.0)
	_characters[peer] = {
		"hunger": clampf(hunger, 0.0, 100.0),
		"fruit": clampi(int(fruit), 0, Data.FRUIT_CAP),
		"health_potion": clampi(int(_number(record.get("health_potion"), 0.0)), 0, Data.HEALTH_POTION_CAP),
		"strength_potion": clampi(int(_number(record.get("strength_potion"), 0.0)), 0, Data.HEALTH_POTION_CAP),
		"defense_potion": clampi(int(_number(record.get("defense_potion"), 0.0)), 0, Data.HEALTH_POTION_CAP),
		"bandage": clampi(int(_number(record.get("bandage"), 0.0)), 0, Data.HEALTH_POTION_CAP),
		"antidote": clampi(int(_number(record.get("antidote"), 0.0)), 0, Data.HEALTH_POTION_CAP),
		"technique": record.get("technique") == true,
	}
	_dirty = true


func remove_peer(peer: int) -> void:
	_characters.erase(peer)
	_potion_uses.erase(peer)
	_dirty = true


func retained_drops() -> Dictionary:
	return _drops.duplicate(true)


func restore_drops(saved: Variant) -> void:
	if not saved is Dictionary:
		return
	for id: Variant in saved:
		var drop: Variant = saved[id]
		if not id is int or not drop is Dictionary or not drop.get("pos") is Vector3 or not drop["pos"].is_finite():
			continue
		var count := clampi(int(_number(drop.get("count"), 0.0)), 0, Data.FRUIT_CAP)
		if count > 0:
			_drops[id] = {"pos": drop["pos"], "count": count}
			_last_id = maxi(_last_id, id)
	_draw_drops()
	_dirty = true


func drop_fruit(at: Vector3, count: int) -> void:
	if not multiplayer.is_server():
		return
	_last_id += 1
	_drops[_last_id] = {"pos": at, "count": count}
	_draw_drops()
	_dirty = true


func send_to(peer: int) -> void:
	_receive_snapshot.rpc_id(peer, _characters, _drops)


func store_potion(peer: int, item := "health_potion") -> void:
	if multiplayer.is_server() and _characters.has(peer):
		var data: Dictionary = _characters[peer]
		data[item] = mini(int(data.get(item, 0)) + 1, Data.HEALTH_POTION_CAP)
		_dirty = true


## Drinks a strength or defense potion from the bag ("strength" / "defense").
@rpc("any_peer", "call_local", "reliable")
func request_buff_potion(buff: String) -> void:
	if not multiplayer.is_server() or not _director.call("is_running") or not Data.BUFF_POTIONS.has(buff):
		return
	var peer := multiplayer.get_remote_sender_id()
	var player: Node3D = _director.call("player_for_peer", peer)
	if player == null or not player.call("is_alive") or not _characters.has(peer):
		return
	var data: Dictionary = _characters[peer]
	var item: String = Data.BUFF_POTIONS[buff]
	if int(data.get(item, 0)) < 1:
		return
	data[item] = int(data[item]) - 1
	_director.call("start_buff", peer, buff)
	_dirty = true


## The first-aid item Z would use now: antidote when poisoned, else a bandage
## when hurt and not already bandaged. "" when neither helps.
func aid_choice(peer: int, hurt: bool) -> String:
	var data := status(peer)
	if float(_director.call("buff_left", peer, "poison")) > 0.0 and int(data.get("antidote", 0)) > 0:
		return "antidote"
	if hurt and int(data.get("bandage", 0)) > 0 and float(_director.call("buff_left", peer, "bandage")) <= 0.0:
		return "bandage"
	return ""


## Z: first aid. item "" lets the host choose; the bag can name one.
@rpc("any_peer", "call_local", "reliable")
func request_aid(item := "") -> void:
	if not multiplayer.is_server() or not _director.call("is_running"):
		return
	var peer := multiplayer.get_remote_sender_id()
	var player: Node3D = _director.call("player_for_peer", peer)
	if player == null or not player.call("is_alive") or not _characters.has(peer):
		return
	var hurt := float(player.get("health")) < float(player.get("max_health")) - 0.5
	if item.is_empty():
		item = aid_choice(peer, hurt)
	var data: Dictionary = _characters[peer]
	if not item in Data.AID_ITEMS or int(data.get(item, 0)) < 1:
		return
	if item == "bandage" and (not hurt or float(_director.call("buff_left", peer, "bandage")) > 0.0):
		return
	data[item] = int(data[item]) - 1
	if item == "antidote":
		_director.call("cure_poison", peer)
	else:
		_director.call("set_status", peer, "bandage", Data.BANDAGE_SECONDS)
	_dirty = true


@rpc("any_peer", "call_local", "reliable")
func request_potion() -> void:
	if not multiplayer.is_server() or not _director.call("is_running"):
		return
	var peer := multiplayer.get_remote_sender_id()
	var player: Node3D = _director.call("player_for_peer", peer)
	if player == null or not player.call("is_alive") or not _characters.has(peer):
		return
	var data: Dictionary = _characters[peer]
	var now := Time.get_ticks_msec()
	if data["health_potion"] < 1 or float(player.get("health")) >= float(player.get("max_health")) - 0.5 or now < int(_potion_uses.get(peer, 0)):
		return
	_potion_uses[peer] = now + 750
	data["health_potion"] -= 1
	player.call("heal_from_server", Data.HEALTH_POTION_HEAL * (1.0 + float(_director.call("group_stat", "potion_heal_pct"))))
	_dirty = true


@rpc("any_peer", "call_local", "reliable")
func request_learn_technique() -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var player: Node3D = _director.call("player_for_peer", peer)
	if player == null or not player.call("is_alive") or not _characters.has(peer):
		return
	if not str(_director.call("technique_learning_problem", peer, player.global_position)).is_empty():
		return
	_characters[peer]["technique"] = true
	_dirty = true


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or not _director.call("is_running"):
		return
	_hunger_time += delta
	_pickup_time += delta
	_starvation_time += delta
	if _hunger_time >= 1.0:
		_tick_hunger(_hunger_time, _starvation_time >= 5.0)
		if _starvation_time >= 5.0:
			_starvation_time = 0.0
		_hunger_time = 0.0
	if _pickup_time >= 0.16:
		_pickup_time = 0.0
		_collect_nearby_fruit()
		if _dirty:
			_dirty = false
			if not multiplayer.get_peers().is_empty():
				_receive_snapshot.rpc(_characters, _drops)


func _tick_hunger(seconds: float, starve: bool) -> void:
	for player: Node in get_tree().get_nodes_in_group("players"):
		var peer: int = player.call("peer_id")
		if not player.call("is_alive") or not _characters.has(peer):
			continue
		var data: Dictionary = _characters[peer]
		var hunger := maxf(float(data["hunger"]) - Data.HUNGER_DRAIN * seconds, 0.0)
		_dirty = _dirty or hunger != data["hunger"]
		data["hunger"] = hunger
		if starve and is_zero_approx(hunger):
			player.rpc_id(peer, "_receive_starvation")


func _collect_nearby_fruit() -> void:
	if _drops.is_empty():
		return
	var players := get_tree().get_nodes_in_group("players")
	for id: int in _drops.keys():
		var drop: Dictionary = _drops[id]
		var closest := PICKUP_DISTANCE
		var collector: Node3D
		for player: Node3D in players:
			if not player.call("is_alive") or int(status(player.call("peer_id"))["fruit"]) >= Data.FRUIT_CAP:
				continue
			var distance := player.global_position.distance_to(drop["pos"])
			if distance < closest:
				closest = distance
				collector = player
		if collector == null:
			continue
		var peer: int = collector.call("peer_id")
		if not _characters.has(peer):
			continue
		var data: Dictionary = _characters[peer]
		var amount := mini(int(drop["count"]), Data.FRUIT_CAP - int(data["fruit"]))
		data["fruit"] += amount
		drop["count"] -= amount
		if int(drop["count"]) <= 0:
			_drops.erase(id)
		_food_feedback.rpc(collector.global_position, amount)
		_dirty = true
	if _dirty:
		_draw_drops()


## Eats `item` when given (the backpack's "Comer" on one food), otherwise the
## best food for the moment (key G). Fruit comes from the bag, the rest from
## the group stash.
@rpc("any_peer", "call_local", "reliable")
func request_eat(item := "") -> void:
	if not multiplayer.is_server() or not _director.call("is_running"):
		return
	var peer := multiplayer.get_remote_sender_id()
	var player: Node3D = _director.call("player_for_peer", peer)
	if player == null or not player.call("is_alive") or not _characters.has(peer):
		return
	var data: Dictionary = _characters[peer]
	if float(data["hunger"]) >= 99.5:
		return
	var class_perks: Dictionary = Data.class_perks(str(player.get("class_id")))
	var food := best_food(peer, float(player.get("max_health")) - float(player.get("health")))
	if not item.is_empty():
		food = item if food_available(peer, item) > 0 else ""
	if food.is_empty():
		return
	var info: Dictionary = Data.FOODS[food]
	var hunger := float(info["hunger"])
	var heal := float(info["heal"])
	if food == "fruit":
		data["fruit"] -= 1
		hunger *= float(class_perks.get("fruit_hunger", 1.0))
		heal += float(class_perks.get("fruit_heal", 0.0))
	else:
		var stash: Dictionary = _director.get("stash")
		stash[food] = int(stash[food]) - 1
		_director.set("_dirty", true)
	data["hunger"] = minf(float(data["hunger"]) + hunger, 100.0)
	if heal > 0.0:
		player.call("heal_from_server", heal)
	_food_feedback.rpc(player.global_position, 0, food)
	_dirty = true


## The food G would eat now: the one that best fills the hunger gap without
## waste, favouring healing food when hurt. Fruit comes from the bag, the rest
## from the group stash. "" when there is nothing to eat.
func best_food(peer: int, missing_health: float) -> String:
	var data: Dictionary = status(peer)
	var missing := 100.0 - float(data.get("hunger", 100.0))
	var stash: Dictionary = _director.get("stash")
	var best := ""
	var best_score := -INF
	for food: String in Data.FOODS:
		var have := int(data.get("fruit", 0)) if food == "fruit" else int(stash.get(food, 0))
		if have < 1:
			continue
		var info: Dictionary = Data.FOODS[food]
		var fill := minf(float(info["hunger"]), missing)
		var waste := maxf(float(info["hunger"]) - missing, 0.0)
		var score := fill - waste * 0.6 + minf(float(info["heal"]), missing_health) * 0.8
		if score > best_score:
			best_score = score
			best = food
	return best


## How many of one food the player can eat: fruit from the own bag, the rest
## from the group stash. 0 for anything that is not food.
func food_available(peer: int, food: String) -> int:
	if not Data.FOODS.has(food):
		return 0
	if food == "fruit":
		return int(status(peer).get("fruit", 0))
	return int((_director.get("stash") as Dictionary).get(food, 0))


## Food the player can eat: bag fruit plus every food in the group stash.
func food_count(peer: int) -> int:
	var stash: Dictionary = _director.get("stash")
	var total := int(status(peer).get("fruit", 0))
	for food: String in Data.FOODS:
		if food != "fruit":
			total += int(stash.get(food, 0))
	return total


@rpc("authority", "call_remote", "reliable")
func _receive_snapshot(people: Dictionary, drops: Dictionary) -> void:
	_characters = people
	_drops = drops
	_draw_drops()


@rpc("authority", "call_local", "unreliable")
func _food_feedback(at: Vector3, amount: int, food := "") -> void:
	var text := "+%d fruta / fruit" % amount if amount > 0 else "Alimentado / Fed"
	if amount == 0 and Data.RESOURCES.has(food):
		text = "Comeu %s / Ate" % str(Data.RESOURCES[food]["name"]).get_slice(" / ", 0).to_lower()
	elif amount == 0 and food == "fruit":
		text = "Comeu fruta / Ate fruit"
	Fx.floating_text(self, at + Vector3.UP * 1.65, text, Color("#e9bf74"), 32)
	PixelFx.emit(self, at + Vector3.UP * 0.22, "food")


func _draw_drops() -> void:
	for id: int in _visuals.keys():
		if not _drops.has(id):
			_visuals[id].queue_free()
			_visuals.erase(id)
	for id: int in _drops:
		if _visuals.has(id):
			continue
		var root := LowPoly.group("Fruit%d" % id, self, _drops[id]["pos"])
		_visuals[id] = root
		var fruit := LowPoly.loft(root, _fruit_mat, [Vector4(0.03, 0.11, 0.11, 0), Vector4(0.19, 0.19, 0.18, 0), Vector4(0.33, 0.11, 0.13, 0)], 7)
		LowPoly.limb(fruit, _leaf_mat, Vector3(0, 0.31, 0), Vector3(0.11, 0.42, 0), 0.065, 0.008, 4)
		var bounce := root.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		bounce.tween_property(fruit, "position:y", 0.12, 0.62)
		bounce.tween_property(fruit, "position:y", 0.0, 0.62)


func _number(value: Variant, fallback: float) -> float:
	return float(value) if (value is int or value is float) and is_finite(float(value)) else fallback

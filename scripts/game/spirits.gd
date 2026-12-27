extends Node3D
## Druid Summoner spirits: a spirit wolf (Lobo Espiritual) that becomes a bear
## with Urso Espiritual (talents.gd). The host runs them: follow the druid, hunt
## enemies close by, bite through the director's normal hit path. Ten times a
## second it sends every peer a small list (peer, kind, position, yaw, biting);
## each peer draws translucent earth-green beasts and glides them there.

const Talents = preload("res://scripts/game/talents.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const SpriteHeroVisual = preload("res://scripts/player/sprite_hero_visual.gd")
const SpriteEnemyVisual = preload("res://scripts/enemies/sprite_enemy_visual.gd")
## Painted 8-direction sheets of the spirits (tools/sprites/build_hero_atlas.py);
## without them the old low-poly beasts are drawn.
const SPIRIT_ATLAS := "res://assets/characters/sprites/%s/%s_atlas.json"

const SEND_EVERY := 0.1
const SPIRIT_GREEN := Color(0.62, 0.95, 0.55, 0.62)
const SPIRIT_DEEP := Color(0.36, 0.7, 0.4, 0.7)
const SPIRIT_EYES := Color(0.95, 1.0, 0.8, 0.95)

var _director: Node
## Host only: peer -> {"kind", "pos", "yaw", "until", "cd", "player", "bite"}
var _spirits := {}
var _send_timer := 0.0
## Every peer: peer -> {"node", "legs", "body", "target", "yaw", "kind", "phase"}
var _visuals := {}


func setup(director: Node) -> void:
	_director = director


func clear() -> void:
	_spirits.clear()
	for peer: int in _visuals.keys():
		_drop_visual(peer)


## Host: call (or renew) the druid's spirit. The bear replaces the wolf.
func summon(player: Node3D) -> void:
	if not multiplayer.is_server():
		return
	var peer := int(player.call("peer_id"))
	var kind := "bear" if float(_director.call("talent_stat", peer, "spirit_bear")) > 0.0 else "wolf"
	var data: Dictionary = Talents.SPIRITS[kind]
	var spot := player.global_position + player.global_transform.basis.x * 1.4
	spot.y = 0.0
	var existing: Dictionary = _spirits.get(peer, {})
	if not existing.is_empty():
		spot = existing["pos"]
	_spirits[peer] = {"kind": kind, "pos": spot, "yaw": float(player.rotation.y), "until": _now() + float(data["seconds"]),
		"cd": 0.4, "player": player, "bite": 0.0}
	_rpc_summoned.rpc(spot, kind)


func has_spirit(peer: int) -> bool:
	return _spirits.has(peer)


func spirit_kind(peer: int) -> String:
	return str(_spirits.get(peer, {}).get("kind", ""))


func spirit_position(peer: int) -> Vector3:
	return _spirits.get(peer, {}).get("pos", Vector3.ZERO)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _physics_process(delta: float) -> void:
	if multiplayer.multiplayer_peer == null:
		return
	if multiplayer.is_server():
		_simulate(delta)
	_animate(delta)


# --- Host simulation ------------------------------------------------------------------

func _simulate(delta: float) -> void:
	if _spirits.is_empty() and _visuals.is_empty():
		return
	var now := _now()
	for peer: int in _spirits.keys():
		var spirit: Dictionary = _spirits[peer]
		var owner: Node3D = spirit["player"] if is_instance_valid(spirit.get("player")) else null
		if owner == null or not owner.call("is_alive") or now >= float(spirit["until"]) or not _director.call("is_running"):
			_rpc_dismissed.rpc(spirit["pos"], str(spirit["kind"]))
			_spirits.erase(peer)
			continue
		_step(spirit, owner, delta)
	_send_timer -= delta
	if _send_timer <= 0.0:
		_send_timer = SEND_EVERY
		var packed: Array = []
		for peer: int in _spirits:
			var spirit: Dictionary = _spirits[peer]
			packed.append([peer, spirit["kind"], spirit["pos"], spirit["yaw"], float(spirit["bite"]) > 0.0])
		_rpc_state.rpc(packed)


func _step(spirit: Dictionary, owner: Node3D, delta: float) -> void:
	var data: Dictionary = Talents.SPIRITS[spirit["kind"]]
	var pos: Vector3 = spirit["pos"]
	spirit["cd"] = float(spirit["cd"]) - delta
	spirit["bite"] = maxf(float(spirit["bite"]) - delta, 0.0)
	# Hunt the enemy nearest the druid, inside the hunting radius.
	var prey: Node3D = null
	var best := Talents.SPIRIT_HUNT_RADIUS
	for enemy: Node3D in _director.call("get_enemies"):
		var dist := enemy.global_position.distance_to(owner.global_position)
		if dist < best:
			best = dist
			prey = enemy
	var goal := owner.global_position + owner.global_transform.basis.x * 1.4
	var stop := 0.35
	if prey != null:
		goal = prey.global_position
		stop = float(data["reach"]) + float(prey.get("radius")) * 0.5
	var to_goal := goal - pos
	to_goal.y = 0.0
	var dist_goal := to_goal.length()
	if dist_goal > stop:
		var speed := float(data["speed"]) * (1.6 if prey == null and dist_goal > 6.0 else 1.0)
		pos += to_goal.normalized() * minf(speed * delta, dist_goal - stop)
	if dist_goal > 0.05:
		spirit["yaw"] = lerp_angle(float(spirit["yaw"]), atan2(-to_goal.x, -to_goal.z), 1.0 - exp(-delta * 10.0))
	if pos.distance_to(owner.global_position) > 22.0:
		pos = owner.global_position + owner.global_transform.basis.x * 1.4 # lost: back to the druid
	pos.y = WorldTerrain.height_at(pos.x, pos.z)
	spirit["pos"] = pos
	if prey != null and dist_goal <= stop + 0.15 and float(spirit["cd"]) <= 0.0:
		spirit["cd"] = float(data["rate"])
		spirit["bite"] = 0.25
		_bite(spirit, owner, prey, data)


func _bite(spirit: Dictionary, owner: Node3D, prey: Node3D, data: Dictionary) -> void:
	var peer := int(owner.call("peer_id"))
	var damage := float(data["damage"]) * GameData.role_damage_factor("druid") * (1.0 + float(_director.call("talent_stat", peer, "spirit_damage_pct")))
	var from: Vector3 = spirit["pos"]
	var push := prey.global_position - from
	push.y = 0.0
	push = push.normalized() * (4.0 if spirit["kind"] == "bear" else 1.5) if push.length_squared() > 0.001 else Vector3.ZERO
	_director.call("_hit_enemy", prey, damage, owner, push, false, "thorn_hit")
	var splash := float(data["splash"])
	if splash > 0.0:
		_rpc_slam.rpc(from)
		for other: Node3D in _director.call("get_enemies"):
			if other != prey and other.global_position.distance_to(from) <= splash:
				_director.call("_hit_enemy", other, damage * 0.6, owner, Vector3.ZERO, false, "thorn_hit")


# --- Every peer: drawing ----------------------------------------------------------------

@rpc("authority", "call_local", "reliable")
func _rpc_summoned(at: Vector3, kind: String) -> void:
	PixelFx.emit(self, at + Vector3(0, 0.3, 0), "roots")
	PixelFx.emit(self, at + Vector3(0, 0.6, 0), "grove")
	if kind == "bear":
		PixelFx.emit(self, at + Vector3(0, 0.6, 0), "bear")


@rpc("authority", "call_local", "reliable")
func _rpc_dismissed(at: Vector3, _kind: String) -> void:
	PixelFx.emit(self, at + Vector3(0, 0.5, 0), "grove")


@rpc("authority", "call_local", "unreliable")
func _rpc_slam(at: Vector3) -> void:
	PixelFx.emit(self, at + Vector3(0, 0.1, 0), "roots")


@rpc("authority", "call_local", "unreliable")
func _rpc_state(packed: Array) -> void:
	var seen := {}
	for entry: Array in packed:
		var peer := int(entry[0])
		var kind := str(entry[1])
		seen[peer] = true
		var visual: Dictionary = _visuals.get(peer, {})
		if visual.is_empty() or visual["kind"] != kind:
			_drop_visual(peer)
			visual = _build_visual(kind)
			(visual["node"] as Node3D).position = entry[2]
			_visuals[peer] = visual
		visual["target"] = entry[2]
		visual["yaw"] = float(entry[3])
		visual["bite"] = bool(entry[4])
	for peer: int in _visuals.keys():
		if not seen.has(peer):
			_drop_visual(peer)


func _drop_visual(peer: int) -> void:
	var visual: Dictionary = _visuals.get(peer, {})
	if not visual.is_empty() and is_instance_valid(visual["node"]):
		(visual["node"] as Node).queue_free()
	_visuals.erase(peer)


func _animate(delta: float) -> void:
	for peer: int in _visuals:
		var visual: Dictionary = _visuals[peer]
		var node: Node3D = visual["node"]
		var before := node.position
		node.position = node.position.lerp(visual["target"], 1.0 - exp(-delta * 12.0))
		node.rotation.y = lerp_angle(node.rotation.y, float(visual["yaw"]), 1.0 - exp(-delta * 12.0))
		var speed := (node.position - before).length() / maxf(delta, 0.0001)
		if visual.has("enemy_sprite"):
			var esprite: Node3D = visual["enemy_sprite"]
			var ratio := lerpf(float(esprite.get("stride")), clampf(speed / 5.0, 0.0, 1.0), 1.0 - exp(-delta * 8.0))
			esprite.set("stride", ratio)
			esprite.set("ai_state", "strike" if bool(visual.get("bite", false)) else "chase")
			continue
		if visual.has("sprite"):
			var sprite: Node3D = visual["sprite"]
			# Smoothed so the walk cycle does not flicker between network updates.
			sprite.set("ratio", lerpf(float(sprite.get("ratio")), clampf(speed / 4.5, 0.0, 1.0), 1.0 - exp(-delta * 8.0)))
			var biting := bool(visual.get("bite", false))
			if biting and not bool(visual.get("was_biting", false)):
				sprite.call("action", "attack", 0, 0.42)
			visual["was_biting"] = biting
			continue
		var stride := clampf(speed / 5.0, 0.0, 1.2)
		visual["phase"] = fposmod(float(visual["phase"]) + delta * (5.0 + speed * 2.0), TAU)
		for entry: Array in visual["legs"]:
			(entry[0] as Node3D).rotation.x = sin(float(visual["phase"]) + float(entry[1])) * 0.55 * stride
		var body: Node3D = visual["body"]
		var hover := sin(Time.get_ticks_msec() * 0.004 + peer) * 0.05
		body.position.y = float(body.get_meta("base_y")) + hover + absf(sin(float(visual["phase"]))) * 0.04 * stride
		body.rotation.x = lerpf(body.rotation.x, -0.35 if visual.get("bite", false) else 0.0, 1.0 - exp(-delta * 16.0))


func _build_visual(kind: String) -> Dictionary:
	var root := Node3D.new()
	root.name = "Spirit"
	add_child(root)
	if preload("res://scripts/core/art_flags.gd").SPRITES_2D and FileAccess.file_exists(SPIRIT_ATLAS % [kind, kind]):
		var sprite: Node3D = SpriteHeroVisual.new()
		sprite.name = "SpiritSprite"
		sprite.set("hero", kind)
		root.add_child(sprite)
		return {"node": root, "sprite": sprite, "legs": [], "target": Vector3.ZERO, "yaw": 0.0, "kind": kind, "phase": 0.0, "bite": false}
	if SpriteEnemyVisual.has_sprites(kind):
		var esprite: Node3D = SpriteEnemyVisual.new()
		esprite.name = "SpiritEnemySprite"
		esprite.set("enemy_kind", kind)
		esprite.set("base_tint", Color(0.55, 1.0, 0.58, 0.84))
		root.add_child(esprite)
		var disc := CylinderMesh.new()
		disc.top_radius = 0.7
		disc.bottom_radius = 0.7
		disc.height = 0.02
		var glow := MeshInstance3D.new()
		glow.mesh = disc
		glow.material_override = LowPoly.unshaded(Color(0.55, 0.9, 0.45, 0.22))
		glow.position.y = 0.03
		root.add_child(glow)
		return {"node": root, "enemy_sprite": esprite, "legs": [], "target": Vector3.ZERO, "yaw": 0.0, "kind": kind, "phase": 0.0, "bite": false}
	var fur := LowPoly.unshaded(SPIRIT_GREEN)
	var deep := LowPoly.unshaded(SPIRIT_DEEP)
	var eyes := LowPoly.unshaded(SPIRIT_EYES, false)
	var bear := kind == "bear"
	var s := 1.55 if bear else 1.0
	var body := LowPoly.group("Body", root, Vector3(0, 0.6 * s, 0))
	body.set_meta("base_y", body.position.y)
	LowPoly.box(body, fur, Vector3(0.44, 0.42, 0.92) * Vector3(s * (1.25 if bear else 1.0), s, s), Vector3(0, 0.05, 0.05) * s)
	LowPoly.box(body, deep, Vector3(0.5, 0.5, 0.42) * s * (1.15 if bear else 1.0), Vector3(0, 0.12, -0.3) * s, Vector3(-8, 0, 0))
	if not bear:
		for i in 5:
			LowPoly.box(body, deep, Vector3(0.1, 0.16, 0.12), Vector3(0, 0.31 - i * 0.015, -0.3 + i * 0.16), Vector3(-25, 0, 0))
	var head := LowPoly.group("Head", body, Vector3(0, 0.28, -0.55) * s)
	LowPoly.box(head, fur, Vector3(0.34, 0.3, 0.34) * s, Vector3.ZERO)
	LowPoly.box(head, deep, Vector3(0.2, 0.16, 0.3) * s, Vector3(0, -0.06, -0.27) * s)
	for side: float in [-1.0, 1.0]:
		if bear:
			LowPoly.box(head, deep, Vector3(0.12, 0.12, 0.08) * s, Vector3(side * 0.14, 0.17, 0.05) * s)
		else:
			LowPoly.limb(head, deep, Vector3(side * 0.1, 0.13, 0.05), Vector3(side * 0.13, 0.33, 0.1), 0.06, 0.01, 4)
		LowPoly.box(head, eyes, Vector3.ONE * 0.05 * s, Vector3(side * 0.09, 0.05, -0.17) * s)
	if not bear:
		LowPoly.limb(body, fur, Vector3(0, 0.15, 0.48), Vector3(0, -0.05, 0.95), 0.08, 0.03, 5)
	var legs: Array = []
	var spots := [Vector3(-0.15, -0.05, -0.3), Vector3(0.15, -0.05, -0.3), Vector3(-0.15, -0.05, 0.38), Vector3(0.15, -0.05, 0.38)]
	var phases := [0.0, PI, PI, 0.0]
	for i in 4:
		var leg := LowPoly.group("Leg%d" % i, body, spots[i] * s)
		LowPoly.limb(leg, fur, Vector3.ZERO, Vector3(0, -0.52, 0.02) * s, 0.075 * s * (1.3 if bear else 1.0), 0.05 * s, 5)
		legs.append([leg, phases[i]])
	# A soft ground glow so the spirit reads as friendly at a glance.
	var glow := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.7 * s
	disc.bottom_radius = 0.7 * s
	disc.height = 0.02
	glow.mesh = disc
	glow.material_override = LowPoly.unshaded(Color(0.55, 0.9, 0.45, 0.22))
	glow.position.y = 0.03
	root.add_child(glow)
	return {"node": root, "legs": legs, "body": body, "target": Vector3.ZERO, "yaw": 0.0, "kind": kind, "phase": 0.0, "bite": false}

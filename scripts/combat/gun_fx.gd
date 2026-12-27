extends RefCounted
## Efeitos das garruchas e minibestas do Patrulheiro (regras em class_powers.gd e sidearms.gd):
## clarão âmbar e fumaça clara na garrucha, faísca seca e virote na minibesta.

const P = preload("res://scripts/combat/power_fx.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const PowerModels = preload("res://scripts/combat/power_models.gd")

const BRASS := Color(1.0, 0.8, 0.42)
const PALE := Color(1.0, 0.95, 0.82)
const SMOKE := Color("#cfc8ba")

const KINDS := ["cast_doubletap", "cast_ricochet", "cast_crossfire", "cast_breakshot", "cast_deathspin",
		"gunshot", "ricochet", "breakshot", "quickload"]


static func handles(what: String) -> bool:
	return what in KINDS


static func _sound(host: Node, key: String, at: Vector3, volume: float) -> void:
	var sm := host.get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("play_3d", key, at, 26.0, volume)


## Ponta do cano (ou o peito, se o modelo não estiver montado).
static func muzzle(player: Node3D, left: bool) -> Vector3:
	var avatar: Variant = player.get("avatar")
	var at: Vector3 = avatar.muzzle(left) if avatar != null else Vector3.INF
	return at if at.is_finite() else player.global_position + Vector3(0, 1.1, 0)


static func _pistol(player: Node3D) -> bool:
	return str(player.get("gun")) != "handbow"


## Clarão, fumaça e estampido na ponta da arma.
static func flash(host: Node, player: Node3D, left: bool, way: Vector3, heavy := false) -> void:
	var at := muzzle(player, left)
	way = way.normalized()
	if _pistol(player):
		OrganicFx.sparks(host, at, way, BRASS, 12 if heavy else 7, 8.0, 0.3)
		OrganicFx.dust(host, at + way * 0.15, 4 if heavy else 2, 0.12, SMOKE, 0.9, 0.55)
		OrganicFx.fire(host, at + way * 0.12, way, 5 if heavy else 3, 3.2, 0.24 if heavy else 0.18, 0.25, 0.5)
		P._light(host, at, BRASS, 1.8 if heavy else 1.6, 3.5, 0.1)
		if heavy:
			PowerModels.gun_blast_cone(host, at, way, 0.72, 0.14)
		_sound(host, "gun_heavy" if heavy else "gun_shot", at, 0.0)
	else:
		OrganicFx.sparks(host, at, way, PALE, 4, 5.0, 0.35)
		_sound(host, "bow_heavy" if heavy else "handbow_shot", at, 0.0)


## Risco do tiro com a ponta clara; `width` em metros.
static func _tracer(host: Node, from: Vector3, to: Vector3, width := 0.035, seconds := 0.13) -> void:
	if from.distance_to(to) < 0.1:
		return
	for layer: Array in [[width * 2.6, Color(BRASS, 0.5)], [width, Color(PALE, 0.95)]]:
		var material := P._additive(layer[1]) as StandardMaterial3D
		var mesh := CylinderMesh.new()
		mesh.top_radius = float(layer[0])
		mesh.bottom_radius = float(layer[0]) * 0.15      # fino no cano, cheio no alvo
		mesh.height = from.distance_to(to)
		mesh.radial_segments = 6
		mesh.rings = 1
		var node := P._mesh(host, mesh, material)
		node.global_position = from.lerp(to, 0.5)
		var up := (to - from).normalized()
		var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.UP).normalized()
		node.global_basis = Basis(side, up, side.cross(up))
		var tween := node.create_tween()
		tween.tween_property(material, "albedo_color:a", 0.0, seconds).set_ease(Tween.EASE_IN)
		tween.tween_callback(node.queue_free)


static func _strike(host: Node, to: Vector3, way: Vector3, big := false) -> void:
	P._pop(host, to, "steel_hit", 1.1 if big else 0.7, -way)
	OrganicFx.dust(host, to, 2, 0.15, SMOKE, 0.8, 0.5)


static func play(host: Node, what: String, data: Dictionary) -> void:
	if host == null or not host.is_inside_tree():
		return
	var player := host.get_node_or_null(data.get("player", NodePath())) as Node3D
	if player == null:
		return
	var at: Vector3 = data.get("at", player.global_position)
	var mine := player.is_multiplayer_authority()
	match what:
		"cast_doubletap", "cast_ricochet", "cast_breakshot":
			OrganicFx.sparks(host, muzzle(player, false), Vector3.UP, BRASS, 5, 2.5, 0.9)
		"cast_crossfire":
			OrganicFx.dust(host, at + Vector3(0, 0.1, 0), 8, 0.5, Color("#d6c3a5"), 1.6)
		"cast_deathspin":
			P._mark(host, at, 1.5, P.Mark.RUNE, BRASS, 0.1, 0.8, 0.3, 7.0)
			PowerModels.gun_deathspin_ring(player, 1.08)
			OrganicFx.converge(host, at + Vector3(0, 1.0, 0), BRASS, 14, 1.4, 0.12)
		"gunshot":
			var left := bool(data["left"])
			var from := muzzle(player, left)
			var to: Vector3 = data["to"]
			var way := (to - from).normalized()
			flash(host, player, left, way)
			_tracer(host, from, to)
			_strike(host, to, way)
			if mine:
				P._shake(host, 0.07)
		"ricochet":
			var path: PackedVector3Array = data["path"]
			var from := muzzle(player, false)
			flash(host, player, false, path[0] - from, true)
			flash(host, player, true, path[0] - from)
			for i in path.size():
				var a := from if i == 0 else path[i - 1]
				var b := path[i]
				P._after(host, 0.01 + float(data["step"]) * i, func() -> void:
					_tracer(host, a, b, 0.05, 0.3)
					_strike(host, b, (b - a).normalized(), true)
					P._light(host, b, BRASS, 2.4, 3.5, 0.18)
					if i > 0:
						_sound(host, "ricochet", b, 0.0))
			if mine:
				P._shake(host, 0.2)
		"breakshot":
			var aim: Vector3 = data["aim"]
			var reach := float(data["reach"])
			flash(host, player, false, aim, true)
			flash(host, player, true, aim, true)
			PowerModels.gun_blast_cone(host, at + aim * 0.75 + Vector3(0, 1.05, 0), aim, 1.65, 0.24)
			for i in 9:       # leque de chumbo
				var way := aim.rotated(Vector3.UP, deg_to_rad(float(data["arc"])) * (i / 8.0 - 0.5))
				var from := muzzle(player, i % 2 == 0)
				_tracer(host, from, at + way * reach * randf_range(0.8, 1.0) + Vector3(0, 0.7, 0), 0.03, 0.18)
			OrganicFx.dust(host, at + aim * 1.6 + Vector3(0, 0.8, 0), 10, 0.7, SMOKE, 2.2, 1.2)
			OrganicFx.slam(host, at + aim * reach * 0.55, reach * 0.42, BRASS, Color("#7d7468"), Color("#b3a68f"), 0.7)
			P._light(host, at + aim + Vector3(0, 1.2, 0), BRASS, 2.6, 5.0, 0.2)
			P._shake(host, 0.5 if mine else 0.2)
		"quickload":
			OrganicFx.converge(host, at + Vector3(0, 1.0, 0), BRASS, 16, 1.2, 0.2)
			P._light(host, at + Vector3(0, 1.1, 0), BRASS, 2.0, 3.0, 0.3)
			_sound(host, "reload_snap", at, 0.0)

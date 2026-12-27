extends RefCounted
## Efeitos do Druida (regras em scripts/game/druid_forms.gd): espírito verde-jade, folhas,
## raízes, penas e água, com peças low poly feitas aqui. As Feras Primais usam as mesmas peças
## em ciano rúnico; "form" nos dados diz de que bicho veio. Roda igual em todas as máquinas.

const PowerInk = preload("res://scripts/combat/power_ink.gd")
const ShaderKeep = preload("res://scripts/core/shader_keep.gd")
const P = preload("res://scripts/combat/power_fx.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const Poof = preload("res://scripts/combat/poof.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const Beast = preload("res://scripts/player/druid_form_visual.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const DruidData = preload("res://scripts/game/druid_data.gd")

const JADE := Color(0.26, 0.95, 0.56)
const PALE := Color(0.86, 1.0, 0.92)
const LEAF := Color(0.52, 0.92, 0.32)
const SEA := Color(0.24, 0.88, 0.84)
const BARK := Color("#5a4630")
const RUNE := Color(0.24, 0.92, 1.0)      # Feras Primais
const STONE := Color("#6b7885")
const STONE_DUST := Color("#8ca0ad")


static func handles(what: String) -> bool:
	return what.begins_with("druid_")


static func play(host: Node, what: String, data: Dictionary) -> void:
	if host == null or not host.is_inside_tree():
		return
	var player := host.get_node_or_null(data["player"]) as Node3D if data.has("player") else null
	var at: Vector3 = data.get("at", player.global_position if player != null else Vector3.ZERO)
	var aim: Vector3 = data.get("aim", Vector3.FORWARD)
	var form := str(data.get("form", ""))
	var primal := DruidData.is_primal_form(form)
	var tone := RUNE if primal else JADE
	var leaf := RUNE if primal else LEAF
	var sm := host.get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("power", what, at, form)
	match what:
		"druid_gather":
			if player != null:
				P._mark(player, at, 1.4, P.Mark.RUNE, JADE, 0.14, float(data["seconds"]), 0.2, 3.0)
				OrganicFx.converge(host, at + Vector3(0, 1.0, 0), JADE, 22, 1.7, float(data["seconds"]) + 0.1)
		"druid_shift":
			_shift(host, at, str(data["form"]))
		"druid_mend":
			if player != null:
				_mend(host, player, float(data["seconds"]))
		"druid_breath":
			_breath(host, at, float(data["radius"]))
		"druid_pulse":
			_pulse(host, at, float(data["radius"]))
		"druid_rend":
			if form == "gorilla":
				_fist(host, at, aim, float(data["reach"]), bool(data["flip"]))
				return
			if form == "shark":
				var mouth := at + aim * float(data["reach"]) * 0.55 + Vector3(0, 0.8, 0)
				var water := WorldTerrain.water_surface_at(mouth)
				if not is_nan(water):      # nadando, os dentes saem da água
					mouth.y = maxf(mouth.y, water + 0.35)
				_bite(host, mouth, aim)
				return
			_claws(host, at + aim * float(data["reach"]) * 0.55 + Vector3(0, 0.95, 0), aim, 1.5, bool(data["flip"]), 0.17)
			OrganicFx.swing(host, at, _yaw(aim), float(data["reach"]), "tiger", bool(data["flip"]))
			OrganicFx.sparks(host, at + aim * 1.5 + Vector3(0, 0.9, 0), aim, PALE, 9, 6.5, 0.7)
			P._shake(host, 0.2)
		"druid_rush":
			_rush(host, at, data["to"], bool(data["bear"]), player, float(data["seconds"]), primal)
		"druid_frenzy":
			if form == "gorilla":
				_drum(host, at, float(data["radius"]), int(data["index"]), bool(data["last"]))
			else:
				_frenzy(host, at, aim, float(data["radius"]), int(data["index"]), bool(data["last"]))
		"druid_boulder":
			_boulder(host, at, data["to"], float(data["radius"]), float(data["seconds"]))
		"druid_quake":
			_quake(host, at, float(data["radius"]), tone, leaf)
		"druid_roots":
			_root_line(host, at, aim, float(data["reach"]), tone, leaf)
		"druid_roar":
			_roar(host, at, float(data["radius"]), leaf)
		"druid_hunt":
			_roar(host, at, 3.2, tone)
			if player != null:
				if not primal:
					_claws(host, at + Vector3(0, 2.3, 0), Vector3.FORWARD, 1.0, false, 0.13)
				_wrap(host, player, tone, 1.2, "spirit_rune" if primal else "spirit")
		"druid_bark":
			if player != null:
				_bark(host, player, float(data["seconds"]), tone, leaf)
		"druid_storm":
			_storm(host, at, float(data["radius"]), float(data["seconds"]), tone)
		"druid_gale":
			_gale(host, data["from"], at, aim, float(data["reach"]), float(data["arc"]), tone)
		"druid_talons":
			_talons(host, data["marks"], tone)
		"druid_wind":
			if player != null:
				P._mark(player, at, 1.3, P.Mark.RUNE, RUNE if primal else Color(0.55, 1.0, 0.82), 0.15, 0.5, 0.4, 4.0)
				_wrap(host, player, PALE, 0.9, "rune_feather" if primal else "feather")
		"druid_jet":
			_jet(host, at, aim, float(data["reach"]), float(data["seconds"]))
		"druid_tide":
			_tide(host, at, aim, float(data["reach"]), float(data["width"]), float(data["seconds"]))
		"druid_whirl":
			_whirl(host, at, float(data["radius"]), float(data["seconds"]))
		"druid_song":
			_song(host, at, float(data["radius"]))
		"druid_spring":
			if player != null:
				var wet_form := str(data["form"]) in ["dolphin", "shark"]
				OrganicFx.dust(host, at, 5, 0.7, Color("#cfeff0") if wet_form else Color("b39a7a"), 1.8, 0.7)
				_follow(host, player, "spirit_water" if wet_form else ("spirit_rune" if primal else "spirit"), float(data["seconds"]), 0.8)
		"druid_land":
			_land(host, at, aim, float(data["radius"]), str(data["form"]))


static func _yaw(aim: Vector3) -> float:
	return atan2(-aim.x, -aim.z)


## Golpe básico das formas de terra (Fx.slash).
static func slash(host: Node, at: Vector3, yaw: float, reach: float, form: String, flip: bool, finisher: bool) -> void:
	var aim := Vector3(-sin(yaw), 0, -cos(yaw))
	var front := at + aim * reach * 0.6
	if form in ["bear", "elephant", "gorilla"]:
		var tone := Color(0.24, 0.92, 1.0) if form != "bear" else LEAF
		if finisher:
			OrganicFx.slam(host, front, reach * 0.62, tone, Color("#8a7a62"), Color("b39a7a"), 0.9)
			P._mark(host, front, reach * 0.6, P.Mark.CRACK, tone, 0.08, 0.35, 0.35)
			P._shake(host, 0.3)
			return
		if form != "bear":      # punho e presa: um arco cheio e pedra saltando, sem risco de garra
			OrganicFx.swing(host, at, yaw, reach, "primal", flip)
			OrganicFx.shards(host, front + Vector3(0, 0.7, 0), aim, STONE, 4, 3.6, 0.6)
			OrganicFx.sparks(host, front + Vector3(0, 0.9, 0), aim, tone, 6, 5.5, 0.6)
			return
		OrganicFx.swing(host, at, yaw, reach, "bear", flip)
		_claws(host, front + Vector3(0, 1.0, 0), aim, 1.35, flip, 0.17, tone)
		return
	OrganicFx.swing(host, at, yaw, reach, "tiger", flip)
	if finisher:
		_claws(host, front + Vector3(0, 0.8, 0), aim, 1.5, false, 0.16)
		_claws(host, front + Vector3(0, 0.8, 0), aim, 1.5, true, 0.16)
		OrganicFx.shockwave(host, front, 1.2, JADE, {"time": 0.24, "thickness": 0.12, "scorch": 0.0})
	else:
		_claws(host, front + Vector3(0, 0.8, 0), aim, 1.15, flip, 0.12)


## Corpo dos projéteis da águia e do golfinho (Fx.projectile).
static func shot(holder: Node3D, kind: String) -> Color:
	if kind in ["feather", "rune_feather"]:
		var tone := RUNE if kind == "rune_feather" else JADE
		for turn: float in [-0.5, 0.5]:
			var quill := P._mesh(holder, Beast.leaf_mesh(0.62, tone), null)
			quill.rotation.z = turn
			quill.position.x = turn * 0.1
		return tone
	for i in 3:
		var ring := TorusMesh.new()
		var wide := 0.14 + 0.09 * i
		ring.outer_radius = wide
		ring.inner_radius = wide - 0.045
		ring.rings = 12
		ring.ring_segments = 4
		var node := P._mesh(holder, ring, LowPoly.unshaded(Color(SEA.lerp(PALE, 0.55 - 0.2 * i), 0.95 - 0.2 * i)))
		node.rotation.x = PI * 0.5
		node.position.z = 0.2 * i - 0.1
		var beat := node.create_tween().set_loops()
		beat.tween_property(node, "scale", Vector3.ONE * 1.3, 0.12).set_delay(0.03 * i)
		beat.tween_property(node, "scale", Vector3.ONE * 0.9, 0.12)
	return SEA


# --- Peças ----------------------------------------------------------------------------

## Risco afilado virado para a câmera que se abre e some.
static func _streak(host: Node, a: Vector3, b: Vector3, width: float, seconds: float, color := JADE, wait := 0.0) -> void:
	var camera := host.get_viewport().get_camera_3d()
	var eye := camera.global_position if camera != null else a + Vector3(0, 10, 10)
	var way := b - a
	var side := way.cross(eye - a.lerp(b, 0.5)).normalized()
	var lift := (eye - a).normalized() * 0.03
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer: Array in [[2.1, Color(color, 0.4), 0.0], [1.6, Color(0.05, 0.12, 0.22, 0.85), 0.5], [1.15, color, 1.0], [0.5, PALE, 2.0]]:
		for turn: float in [-1.0, 1.0]:
			for corner: Vector3 in [Vector3.ZERO, way * 0.56 + side * width * float(layer[0]) * turn, way]:
				surface.set_color(layer[1])
				surface.add_vertex(corner + lift * float(layer[2]))
	var material := ShaderKeep.standard(&"spirit_fx._streak")
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var node := P._mesh(host, surface.commit(), material)
	node.global_position = a
	node.visible = false
	var tween := node.create_tween()
	tween.tween_interval(maxf(wait, 0.001))
	tween.tween_callback(node.show)
	tween.tween_interval(seconds * 0.4)
	tween.tween_property(material, "albedo_color:a", 0.0, seconds * 0.6)
	tween.tween_callback(node.queue_free)


## Três riscos de garra paralelos, em diagonal.
static func _claws(host: Node, center: Vector3, aim: Vector3, size: float, flip: bool, width := 0.14, color := JADE) -> void:
	var side := aim.cross(Vector3.UP).normalized() * (1.0 if flip else -1.0)
	var down := (side * 0.75 - Vector3.UP * 0.66).normalized()
	var apart := (side * 0.66 + Vector3.UP * 0.75).normalized()
	for i in 3:
		var middle := center + apart * (i - 1) * size * 0.27
		var half := size * (0.62 if i == 1 else 0.5)
		_streak(host, middle - down * half, middle + down * half, width * size * (0.62 if i == 1 else 0.5), 0.26, color, 0.018 * i)


static func _leaves(host: Node, at: Vector3, count: int, speed: float, size := 0.22, color := LEAF) -> void:
	var burst := CPUParticles3D.new()
	burst.mesh = Beast.leaf_mesh(size, color)
	burst.amount = count
	burst.lifetime = 0.95
	burst.one_shot = true
	burst.explosiveness = 0.92
	burst.direction = Vector3.UP
	burst.spread = 82.0
	burst.initial_velocity_min = speed * 0.4
	burst.initial_velocity_max = speed
	burst.gravity = Vector3(0, -2.6, 0)
	burst.damping_min = 2.0
	burst.damping_max = 4.0
	burst.angular_velocity_min = -380.0
	burst.angular_velocity_max = 380.0
	burst.angle_max = 360.0
	burst.scale_amount_min = 0.6
	burst.scale_amount_max = 1.3
	var fade := Curve.new()
	fade.add_point(Vector2(0, 1))
	fade.add_point(Vector2(0.65, 0.9))
	fade.add_point(Vector2(1, 0))
	burst.scale_amount_curve = fade
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(burst)
	burst.global_position = at
	burst.emitting = true
	P._later_on(burst, 1.2, burst.queue_free)


static var _roots := {}      # inclinação e cor -> malha pronta


## A raiz de 1 m, inclinada para +X, montada uma vez só. Cada golpe refazia as três peças e os dois
## materiais de cada raiz: os Espinhos (28 raízes) travavam uns 80 ms toda vez que saíam.
static func _root_mesh(lean: float, tone := JADE) -> ArrayMesh:
	var step := roundi(lean * 20.0)
	var key := step if tone == JADE else step + 1000
	if _roots.has(key):
		return _roots[key]
	lean = step / 20.0
	var a := Vector3.ZERO
	var b := Vector3(lean * 0.10, 0.42, 0)
	var c := Vector3(lean * 0.34, 0.78, 0)
	var d := Vector3(lean * 0.72, 1.0, 0)
	var mold := Node3D.new()
	var mesh := ArrayMesh.new()
	for part: Array in [[LowPoly.material(BARK), [[a, b, 0.13, 0.095], [b, c, 0.095, 0.055]]], [LowPoly.material(tone, 0.0, 1.6), [[c, d, 0.055, 0.004]]]]:
		var surface := SurfaceTool.new()
		for bone: Array in part[1]:
			var piece := LowPoly.limb(mold, part[0], bone[0], bone[1], bone[2], bone[3], 5)
			surface.append_from(piece.mesh, 0, (piece.get_parent() as Node3D).transform * piece.transform)
		surface.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, part[0])
	mold.free()
	_roots[key] = mesh
	return mesh


## Raiz torta que rasga o chão, segura e volta.
static func _root(host: Node, at: Vector3, height: float, lean: Vector3, hold := 0.5, tone := JADE) -> void:
	var root := Node3D.new()
	host.add_child(root)
	root.global_position = at - Vector3(0, 0.1, 0)
	var body := MeshInstance3D.new()
	body.mesh = _root_mesh(lean.length(), tone)
	body.rotation.y = atan2(-lean.z, lean.x)
	body.scale = Vector3.ONE * height
	root.add_child(body)
	PowerInk.outline(root, true)
	root.rotation.y = randf_range(-0.3, 0.3)
	root.scale = Vector3(0.6, 0.02, 0.6)
	var tween := root.create_tween()
	tween.tween_property(root, "scale", Vector3.ONE, 0.13).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(hold)
	tween.tween_property(root, "scale", Vector3(0.5, 0.02, 0.5), 0.28).set_ease(Tween.EASE_IN)
	tween.tween_callback(root.queue_free)


## Fitas de luz que sobem girando em volta do herói.
static func _wrap(host: Node, player: Node3D, color: Color, seconds: float, trail: String) -> void:
	for i in 2:
		var spark := Node3D.new()
		host.add_child(spark)
		spark.global_position = player.global_position
		OrganicFx.trail(host, spark, trail)
		var turn := PI * i
		var spin := func(t: float) -> void:
			if is_instance_valid(player):
				var a := turn + t * TAU * 2.0
				spark.global_position = player.global_position + Vector3(cos(a) * (1.0 - 0.35 * t), 0.15 + 2.0 * t, sin(a) * (1.0 - 0.35 * t))
		var tween := spark.create_tween()
		tween.tween_method(spin, 0.0, 1.0, seconds)
		tween.tween_callback(spark.queue_free)
	OrganicFx.embers(host, player.global_position + Vector3(0, 0.5, 0), color, 10, 1.8, 0.8, 1.3)


## Fita presa ao corpo durante um deslocamento.
static func _follow(host: Node, player: Node3D, style: String, seconds: float, height: float) -> void:
	for side: float in [-0.3, 0.3]:
		var ribbon: Node = OrganicFx.trail(host, player, style, Vector3(side, height, 0))
		if ribbon != null:
			ribbon.set("max_time", seconds)


# --- Transformação e cura --------------------------------------------------------------

static func _shift(host: Node, at: Vector3, form: String) -> void:
	var big := not form.is_empty()
	var tint: Color = Beast.TINT.get(form, JADE)
	Poof.puff(host, at, tint.lerp(PALE, 0.35), 2.1 if big else 1.6)
	_leaves(host, at + Vector3(0, 0.9, 0), 26 if big else 14, 6.0 if big else 4.0, 0.26, tint.lerp(LEAF, 0.4))
	OrganicFx.embers(host, at + Vector3(0, 0.8, 0), tint, 14, 2.6, 1.6, 1.6)
	P._light(host, at + Vector3(0, 1.1, 0), tint, 3.4 if big else 1.8, 6.0, 0.4)
	if not big:
		return
	P._mark(host, at, 2.4, P.Mark.RUNE, tint, 0.18, 0.5, 0.45, 2.4)
	OrganicFx.shockwave(host, at, 2.6, tint, {"time": 0.36, "thickness": 0.13, "scorch": 0.0})
	P._shake(host, 0.25)
	if form in ["bear", "elephant", "gorilla"]:
		for i in 6:
			var a := TAU * i / 6.0
			_root(host, at + Vector3(cos(a), 0, sin(a)) * 1.3, 0.8, Vector3(cos(a), 0, sin(a)), 0.25, JADE if form == "bear" else RUNE)
	elif form in ["dolphin", "shark"]:
		_splash(host, at, 1.5)


static func _pulse(host: Node, at: Vector3, radius: float) -> void:
	var cyan := Color(0.24, 0.92, 1.0)
	P._mark(host, at, radius, P.Mark.RUNE, cyan, 0.35, 0.65, 0.55, 1.2)
	OrganicFx.shockwave(host, at, radius, cyan, {"time": 0.52, "thickness": 0.14, "scorch": 0.0})
	_leaves(host, at + Vector3(0, 0.6, 0), 26, 7.5, 0.24, cyan.lerp(PALE, 0.3))
	P._light(host, at + Vector3(0, 1.4, 0), cyan, 3.2, 8.0, 0.65)
	P._shake(host, 0.28)


static func _breath(host: Node, at: Vector3, radius: float) -> void:
	P._mark(host, at, radius, P.Mark.RUNE, JADE, 0.35, 0.6, 0.6, 0.8)
	OrganicFx.shockwave(host, at, radius, LEAF, {"time": 0.6, "thickness": 0.1, "scorch": 0.0})
	_leaves(host, at + Vector3(0, 0.6, 0), 30, 8.0, 0.24)
	P._light(host, at + Vector3(0, 1.4, 0), JADE, 3.0, 8.0, 0.7)
	for i in 5:      # brotos em volta
		var a := TAU * i / 5.0 + 0.4
		_sprout(host, WorldTerrain.snap(at + Vector3(cos(a), 0, sin(a)) * radius * 0.55))


## Broto de duas folhas que abre e murcha.
static func _sprout(host: Node, at: Vector3) -> void:
	var stem := Node3D.new()
	host.add_child(stem)
	stem.global_position = at
	stem.rotation.y = randf() * TAU
	LowPoly.limb(stem, LowPoly.material("#5f9a3c"), Vector3.ZERO, Vector3(0, 0.34, 0), 0.03, 0.02, 4)
	for side: float in [-1.0, 1.0]:
		var leaf := P._mesh(stem, Beast.leaf_mesh(0.42, LEAF), null, Vector3(0, 0.36, 0.17 * side))
		leaf.rotation.x = 0.45 * side
	stem.scale = Vector3.ONE * 0.05
	var tween := stem.create_tween()
	tween.tween_property(stem, "scale", Vector3.ONE * 1.3, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(1.6)
	tween.tween_property(stem, "scale", Vector3.ONE * 0.03, 0.4)
	tween.tween_callback(stem.queue_free)


static func _mend(host: Node, player: Node3D, seconds: float) -> void:
	P._mark(player, player.global_position, 1.1, P.Mark.RUNE, LEAF, 0.2, seconds - 0.4, 0.4, 1.4)
	_wrap(host, player, LEAF, 0.9, "thorn")
	for i in int(seconds):
		P._later_on(player, i + 1.0, func() -> void:
			OrganicFx.embers(host, player.global_position + Vector3(0, 0.4, 0), LEAF, 6, 1.6, 0.5, 1.3))


# --- Tigre ------------------------------------------------------------------------------

static func _rush(host: Node, a: Vector3, b: Vector3, bear: bool, player: Node3D, seconds: float, primal := false) -> void:
	if a.distance_to(b) < 0.2:
		return
	var way := (b - a).normalized()
	var side := way.cross(Vector3.UP).normalized()
	if player != null:
		_follow(host, player, "spirit_rune" if primal else "spirit", seconds + 0.05, 0.9 if bear else 0.65)
	if bear:
		for i in 5:
			P._after(host, seconds * i / 5.0, func() -> void:
				var at := WorldTerrain.snap(a.lerp(b, i / 4.0)) if absf(WorldTerrain.height_at(a.x, a.z) - a.y) < 1.5 else a.lerp(b, i / 4.0)
				OrganicFx.dust(host, at, 5, 0.9, Color("b39a7a"), 2.4, 1.1)
				OrganicFx.shards(host, at + Vector3(0, 0.2, 0), Vector3.UP - way * 0.4, Color("#8a7a62"), 4, 4.2)
				P._shake(host, 0.12))
		P._after(host, seconds, func() -> void:
			OrganicFx.shockwave(host, b, 2.2, RUNE if primal else LEAF, {"time": 0.3, "cracks": 0.6, "scorch": 0.2}))
		return
	for turn: float in [-1.0, 0.0, 1.0]:
		_streak(host, a + side * 0.5 * turn + Vector3(0, 0.7 + 0.2 * absf(turn), 0), b + side * 0.3 * turn + Vector3(0, 0.75, 0), 0.12, 0.34, JADE, 0.05)
	for i in 3:
		P._after(host, seconds * (0.3 + 0.3 * i), func() -> void:
			_claws(host, a.lerp(b, 0.3 + 0.3 * i) + Vector3(0, 0.9, 0), way, 1.1, i % 2 == 0, 0.12))
	_leaves(host, a + Vector3(0, 0.5, 0), 10, 3.5)


static func _frenzy(host: Node, at: Vector3, aim: Vector3, radius: float, index: int, last: bool) -> void:
	var way := aim.rotated(Vector3.UP, [0.0, 0.9, -0.9, 2.4, 0.0][index % 5])
	OrganicFx.swing(host, at, _yaw(way), radius, "tiger", index % 2 == 1)
	_claws(host, at + way * radius * 0.6 + Vector3(0, 0.6 + randf() * 0.6, 0), way, 1.35, index % 2 == 1, 0.14)
	P._shake(host, 0.12)
	if last:
		_claws(host, at + aim * 1.4 + Vector3(0, 1.0, 0), aim, 2.1, false, 0.18)
		_claws(host, at + aim * 1.4 + Vector3(0, 1.0, 0), aim, 2.1, true, 0.18)
		OrganicFx.shockwave(host, at, radius, JADE, {"time": 0.3, "thickness": 0.14, "scorch": 0.0})
		_leaves(host, at + Vector3(0, 0.8, 0), 16, 6.0)
		P._light(host, at + Vector3(0, 1.0, 0), JADE, 3.0, 5.0, 0.3)
		P._shake(host, 0.35)


# --- Gorila e Tubarão -------------------------------------------------------------------------

## Soco pesado: o punho desce de um lado e do outro e o chão estala embaixo dele.
static func _fist(host: Node, at: Vector3, aim: Vector3, reach: float, flip: bool) -> void:
	var side := aim.cross(Vector3.UP).normalized() * (0.5 if flip else -0.5)
	var hit := at + aim * reach * 0.6 + side
	OrganicFx.swing(host, at, _yaw(aim), reach, "primal", flip)
	OrganicFx.slam(host, hit, 1.25, RUNE, STONE, STONE_DUST, 0.7)
	P._mark(host, hit, 1.2, P.Mark.CRACK, RUNE, 0.06, 0.4, 0.35)
	P._light(host, hit + Vector3(0, 0.7, 0), RUNE, 2.2, 3.5, 0.2)
	P._shake(host, 0.28)


## Tambor no Peito: cada batida abre um anel maior; a última levanta o chão em volta.
static func _drum(host: Node, at: Vector3, radius: float, index: int, last: bool) -> void:
	OrganicFx.shockwave(host, at, radius * minf(0.6 + 0.1 * index, 1.0), RUNE, {"time": 0.3, "thickness": 0.13, "scorch": 0.0, "wobble": 0.25})
	OrganicFx.sparks(host, at + Vector3(0, 1.3, 0), Vector3.UP, PALE, 5, 4.5, 0.9)
	OrganicFx.dust(host, at, 4, radius * 0.5, STONE_DUST, 1.8, 0.7)
	P._shake(host, 0.14)
	if last:
		OrganicFx.slam(host, at, radius, RUNE, STONE, STONE_DUST, 1.2)
		P._mark(host, at, radius, P.Mark.CRACK, RUNE, 0.08, 0.5, 0.45)
		P._light(host, at + Vector3(0, 1.0, 0), RUNE, 3.0, 5.5, 0.3)
		P._shake(host, 0.4)


## A rocha voa girando em arco e se parte no chão, na hora em que o golpe fere.
static func _boulder(host: Node, from: Vector3, to: Vector3, radius: float, seconds: float) -> void:
	var rock := Node3D.new()
	host.add_child(rock)
	rock.global_position = from
	# bloco arrancado do chão: três pedras de tamanhos e giros diferentes, coladas
	for lump: Array in [[Vector3.ZERO, Vector3(1.05, 0.82, 0.92), Vector3(0.3, 0.2, 0.1), "#59636c"],
			[Vector3(0.26, 0.2, 0.12), Vector3(0.62, 0.7, 0.55), Vector3(1.1, 0.7, 0.4), "#4c555e"],
			[Vector3(-0.28, -0.14, 0.16), Vector3(0.66, 0.5, 0.7), Vector3(0.5, 2.1, 1.2), "#66717a"]]:
		var body := P._mesh(rock, P.ROCK, LowPoly.stone_material(lump[3]))
		var box := body.mesh.get_aabb()
		body.basis = Basis.from_euler(lump[2]).scaled_local(lump[1] / maxf(box.get_longest_axis_size(), 0.01))
		body.position = lump[0] - body.basis * box.get_center()
	for i in 4:      # runas acesas na pedra
		var a := TAU * i / 4.0 + 0.4
		var out := Vector3(cos(a), 0.35 * (1.0 if i % 2 == 0 else -1.0), sin(a)).normalized()
		var rune := LowPoly.box(rock, LowPoly.unshaded(RUNE), Vector3(0.09, 0.34, 0.09), out * 0.46)
		rune.rotation = Vector3(0.5 * i, a, 0.6)
		rune.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	PowerInk.outline(rock)
	OrganicFx.trail(host, rock, "stone")
	var rise := 0.6 + from.distance_to(to) * 0.1
	var tween := rock.create_tween()
	tween.tween_method(func(t: float) -> void:
		rock.global_position = from.lerp(to + Vector3(0, 0.4, 0), t) + Vector3(0, sin(t * PI) * rise, 0), 0.0, 1.0, maxf(seconds, 0.05))
	tween.parallel().tween_property(rock, "rotation", Vector3(-5.0, 1.5, 0.8), maxf(seconds, 0.05))
	tween.tween_callback(func() -> void:
		OrganicFx.slam(host, to, radius, RUNE, STONE, STONE_DUST, 1.4)
		OrganicFx.shards(host, to + Vector3(0, 0.5, 0), Vector3.UP, STONE, 12, 6.0, 1.0)
		P._mark(host, to, radius, P.Mark.CRACK, RUNE, 0.08, 0.8, 0.5)
		P._light(host, to + Vector3(0, 0.8, 0), RUNE, 3.0, 5.5, 0.3)
		P._shake(host, 0.45)
		var sm := host.get_node_or_null("/root/SoundManager")
		if sm != null:
			sm.call("power", "druid_boulder_land", to)
		rock.queue_free())


## Mordida: duas fileiras de dentes que se fecham na frente do Tubarão.
static func _bite(host: Node, center: Vector3, aim: Vector3) -> void:
	var jaws := Node3D.new()
	host.add_child(jaws)
	jaws.global_position = center
	jaws.rotation.y = _yaw(aim)
	jaws.scale = Vector3.ONE * 1.4
	var tooth := LowPoly.unshaded(Color(1.0, 1.0, 0.97))
	var gum := LowPoly.unshaded(Color("#143a5c"))      # escura: ciano some no mar
	var tween := jaws.create_tween().set_parallel(true)
	for up: float in [1.0, -1.0]:
		var row := Node3D.new()
		jaws.add_child(row)
		for i in 7:
			var a := lerpf(-1.15, 1.15, i / 6.0)
			var root := Vector3(sin(a) * 0.85, 0.0, -cos(a) * 0.7)
			var next := lerpf(-1.15, 1.15, (i + 1) / 6.0)
			LowPoly.limb(row, tooth, root, root + Vector3(0, -0.46 * up, 0), 0.14, 0.004, 4)
			if i < 6:
				LowPoly.limb(row, gum, root, Vector3(sin(next) * 0.85, 0.0, -cos(next) * 0.7), 0.1, 0.1, 4)
		row.position.y = 0.85 * up
		row.rotation.x = -0.35 * up
		tween.tween_property(row, "position:y", 0.14 * up, 0.1).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(row, "rotation:x", 0.0, 0.1)
	for part: MeshInstance3D in jaws.find_children("*", "MeshInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	PowerInk.outline(jaws)
	tween.chain().tween_callback(func() -> void:
		OrganicFx.sparks(host, center, aim, PALE, 10, 6.5, 0.8)
		OrganicFx.shards(host, center, aim, Color("#a9f2ec"), 6, 4.0, 0.7)
		P._light(host, center, RUNE, 2.0, 3.0, 0.18)
		P._shake(host, 0.22))
	tween.chain().tween_interval(0.08)
	tween.chain().tween_property(jaws, "scale", Vector3(1.6, 0.07, 1.6), 0.12)
	tween.chain().tween_callback(jaws.queue_free)


static func _roar(host: Node, at: Vector3, radius: float, color: Color) -> void:
	for i in 3:
		P._after(host, 0.09 * i, func() -> void:
			OrganicFx.shockwave(host, at, radius * (0.6 + 0.2 * i), color, {"time": 0.42, "thickness": 0.09, "scorch": 0.0, "wobble": 0.4}))
	P._mark(host, at, radius, P.Mark.TARGET, color, 0.2, 0.35, 0.35, 1.5)
	OrganicFx.dust(host, at, 10, radius * 0.6, Color("b39a7a"), 3.2, 0.9)
	OrganicFx.embers(host, at + Vector3(0, 1.0, 0), color, 14, 2.2, 2.4, 1.4)
	P._light(host, at + Vector3(0, 1.4, 0), color, 2.8, 6.0, 0.45)
	P._shake(host, 0.4)


# --- Urso -------------------------------------------------------------------------------

static func _quake(host: Node, at: Vector3, radius: float, tone := JADE, leaf := LEAF) -> void:
	OrganicFx.slam(host, at, radius, leaf, Color("#8a7a62"), Color("b39a7a"), 1.5)
	P._mark(host, at, radius, P.Mark.CRACK, tone, 0.1, 0.8, 0.6)
	for i in 14:
		var a := TAU * i / 14.0 + randf() * 0.2
		var out := Vector3(cos(a), 0, sin(a))
		var far := radius * (0.5 if i % 2 == 0 else 0.86)
		P._after(host, far * 0.03, func() -> void:
			_root(host, WorldTerrain.snap(at + out * far), randf_range(0.7, 1.15), out, 0.55, tone))
	_leaves(host, at + Vector3(0, 0.4, 0), 14, 5.0, 0.22, leaf)
	P.impact_frame(host, at, tone, 0.7)
	P._shake(host, 0.55)


static func _root_line(host: Node, at: Vector3, aim: Vector3, reach: float, tone := JADE, leaf := LEAF) -> void:
	var side := aim.cross(Vector3.UP).normalized()
	OrganicFx.slam(host, at + aim * 0.9, 1.5, leaf, Color("#8a7a62"), Color("b39a7a"), 1.0)
	P._shake(host, 0.4)
	for i in int(reach / 0.62):
		var far := 0.9 + 0.62 * i
		P._after(host, far * 0.045, func() -> void:
			var spot := WorldTerrain.snap(at + aim * far + side * randf_range(-0.35, 0.35))
			for turn: float in [-1.0, 1.0]:
				_root(host, spot + side * 0.45 * turn, randf_range(0.8, 1.35), (aim * 0.5 + side * turn * -0.6).normalized(), 0.6, tone)
			OrganicFx.shards(host, spot + Vector3(0, 0.15, 0), Vector3.UP, Color("#7a6448"), 4, 4.0)
			if i % 3 == 0:
				P._mark(host, spot, 1.3, P.Mark.CRACK, tone, 0.08, 0.6, 0.5)
				P._light(host, spot + Vector3(0, 0.6, 0), tone, 1.6, 3.0, 0.3))


## Placas de casca que se fecham em volta do urso e se soltam no fim.
static func _bark(host: Node, player: Node3D, seconds: float, tone := JADE, leaf := LEAF) -> void:
	P._mark(player, player.global_position, 1.7, P.Mark.RUNE, leaf, 0.2, seconds - 0.5, 0.5, 0.9)
	var ring := Node3D.new()
	player.add_child(ring)
	for i in 7:
		var a := TAU * i / 7.0
		var plate := LowPoly.box(ring, LowPoly.material("#6b5236"), Vector3(0.34, 0.6, 0.09), Vector3(cos(a) * 1.35, 0.85 + 0.15 * (i % 2), sin(a) * 1.35))
		plate.rotation.y = -a + PI * 0.5
		var vein := LowPoly.box(ring, LowPoly.unshaded(Color(tone, 0.95)), Vector3(0.07, 0.46, 0.11), plate.position)
		vein.rotation = plate.rotation
		for part: MeshInstance3D in [plate, vein]:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	PowerInk.outline(ring)
	ring.scale = Vector3(1.9, 0.1, 1.9)
	var tween := ring.create_tween()
	tween.tween_property(ring, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(ring, "rotation:y", seconds * 1.1, seconds)
	tween.tween_property(ring, "scale", Vector3(1.6, 0.05, 1.6), 0.2)
	tween.tween_callback(ring.queue_free)
	_leaves(host, player.global_position + Vector3(0, 0.8, 0), 12, 4.0)


# --- Águia ------------------------------------------------------------------------------

static func _storm(host: Node, at: Vector3, radius: float, seconds: float, tone := JADE) -> void:
	P._mark(host, at, radius, P.Mark.TARGET, tone, 0.15, seconds, 0.3, 1.2)
	var count := int(seconds * 22.0)
	for i in count:
		P._after(host, seconds * i / count, func() -> void:
			var a := randf() * TAU
			var spot := WorldTerrain.snap(at + Vector3(cos(a), 0, sin(a)) * sqrt(randf()) * radius * 0.92)
			var feather := Node3D.new()
			host.add_child(feather)
			P._mesh(feather, Beast.leaf_mesh(0.7, tone), null)
			var from := spot + Vector3(-0.8, 6.0, 0.5)
			feather.look_at_from_position(from, spot, Vector3.RIGHT)
			OrganicFx.trail(host, feather, "feather" if tone == JADE else "rune_feather")
			var tween := feather.create_tween()
			tween.tween_property(feather, "global_position", spot + Vector3(0, 0.2, 0), 0.22)
			tween.tween_callback(func() -> void:
				OrganicFx.sparks(host, spot + Vector3(0, 0.15, 0), Vector3.UP, PALE, 3, 4.0)
				if i % 4 == 0:
					OrganicFx.shockwave(host, spot, 0.8, tone, {"time": 0.2, "scorch": 0.0, "thickness": 0.14}))
			tween.tween_interval(0.3)      # fica cravada um instante
			tween.tween_property(feather, "scale", Vector3.ONE * 0.02, 0.15)
			tween.tween_callback(feather.queue_free))


static func _gale(host: Node, from: Vector3, at: Vector3, aim: Vector3, reach: float, arc: float, tone := JADE) -> void:
	for i in 9:
		var turn := deg_to_rad(arc) * (i / 8.0 - 0.5)
		var way := aim.rotated(Vector3.UP, turn)
		var spark := Node3D.new()
		host.add_child(spark)
		var start := from + Vector3(0, 0.9, 0) + way * 0.6
		var end := at + way * reach + Vector3(0, 0.5 + 0.5 * (i % 3), 0)
		var side := way.cross(Vector3.UP)
		spark.global_position = start
		OrganicFx.trail(host, spark, "gale" if tone == JADE else "rune_gale")
		var blow := func(t: float) -> void:
			var curl := t * TAU * 1.2 + i
			spark.global_position = start.lerp(end, t) + (side * cos(curl) + Vector3.UP * sin(curl)) * 0.4 * t
		var tween := spark.create_tween()
		tween.tween_interval(0.012 * (i % 4) + 0.001)
		tween.tween_method(blow, 0.0, 1.0, 0.32).set_ease(Tween.EASE_OUT)
		tween.tween_callback(spark.queue_free)
	for i in 3:
		P._after(host, 0.07 * i, func() -> void:
			OrganicFx.dust(host, WorldTerrain.snap(at + aim * reach * (0.3 + 0.28 * i)), 5, 1.4, Color("b39a7a"), 2.6, 0.9))
	_leaves(host, from + aim * 1.5 + Vector3(0, 0.6, 0), 14, 7.0, 0.3, tone)
	P._shake(host, 0.25)


## Garra espiritual de três dedos que cai do céu e fecha sobre cada presa.
static func _talons(host: Node, marks: PackedVector3Array, tone := JADE) -> void:
	for i in marks.size():
		var at := marks[i]
		P._mark(host, at, 1.0, P.Mark.TARGET, tone, 0.1, 0.25, 0.25, 2.0)
		P._after(host, 0.07 * i, func() -> void:
			var foot := Node3D.new()
			host.add_child(foot)
			var bone := LowPoly.unshaded(Color(tone, 0.9))
			var nail := LowPoly.unshaded(Color(PALE, 0.98))
			LowPoly.limb(foot, bone, Vector3(0, 2.3, 0), Vector3(0, 1.3, 0), 0.06, 0.17, 5)
			for k in 4:
				var a := TAU * k / 4.0 + 0.4
				var out := Vector3(cos(a), 0, sin(a))
				LowPoly.limb(foot, bone, Vector3(0, 1.3, 0), out * 0.4 + Vector3(0, 1.0, 0), 0.13, 0.11, 5)
				LowPoly.limb(foot, bone, out * 0.4 + Vector3(0, 1.0, 0), out * 0.52 + Vector3(0, 0.6, 0), 0.11, 0.09, 5)
				LowPoly.limb(foot, nail, out * 0.52 + Vector3(0, 0.6, 0), out * 0.26 + Vector3(0, 0.0, 0), 0.1, 0.005, 5)
			for part: MeshInstance3D in foot.find_children("*", "MeshInstance3D", true, false):
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			PowerInk.outline(foot)
			foot.global_position = at + Vector3(0, 4.6, 0)
			foot.scale = Vector3(1.35, 1.35, 1.35)
			var tween := foot.create_tween()
			tween.tween_property(foot, "global_position", at + Vector3(0, 0.1, 0), 0.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			tween.tween_callback(func() -> void:
				OrganicFx.shockwave(host, at, 1.4, tone, {"time": 0.26, "cracks": 0.7, "scorch": 0.1})
				_claws(host, at + Vector3(0, 0.9, 0), Vector3.FORWARD, 1.3, i % 2 == 0, 0.14, tone)
				P._light(host, at + Vector3(0, 0.8, 0), tone, 2.4, 3.5, 0.25)
				P._shake(host, 0.22))
			tween.tween_property(foot, "scale", Vector3(0.75, 1.2, 0.75), 0.1)
			tween.tween_interval(0.12)
			tween.tween_property(foot, "scale", Vector3(0.05, 2.0, 0.05), 0.16)
			tween.tween_callback(foot.queue_free))


# --- Golfinho -----------------------------------------------------------------------------

static func _splash(host: Node, at: Vector3, size: float) -> void:
	OrganicFx.shards(host, at + Vector3(0, 0.3, 0), Vector3.UP, Color("#a9f2ec"), int(12 * size), 4.6 * size, 0.85)
	OrganicFx.sparks(host, at + Vector3(0, 0.3, 0), Vector3.UP, PALE, int(8 * size), 5.0 * size)
	OrganicFx.shockwave(host, at, 1.5 * size, SEA, {"time": 0.38, "thickness": 0.15, "scorch": 0.0, "wobble": 0.35})


static func _jet(host: Node, at: Vector3, aim: Vector3, reach: float, seconds: float) -> void:
	var from := at + aim * 0.8 + Vector3(0, 0.95, 0)
	var to := at + aim * reach + Vector3(0, 0.75, 0)
	P._fade_tube(P._tube(host, from, to, 0.34, Color(SEA, 0.75), 15.0, 0.3), seconds, 0.16)
	P._fade_tube(P._tube(host, from, to, 0.15, Color(PALE, 0.95), 19.0, 0.1), seconds, 0.12)
	P._light(host, from, SEA, 2.2, 5.0, seconds + 0.2)
	for i in 5:
		P._after(host, seconds * i / 5.0, func() -> void:
			_splash(host, to - Vector3(0, 0.6, 0), 0.6)
			OrganicFx.shards(host, from.lerp(to, randf()), aim, Color("#a9f2ec"), 3, 3.0, 0.6)
			P._shake(host, 0.08))


## Crista de onda low poly: um perfil que enrola, repetido em arco.
static func _wave_mesh(width: float) -> ArrayMesh:
	var profile := [Vector2(0.9, 0.0), Vector2(0.35, 0.35), Vector2(0.08, 0.85), Vector2(-0.12, 1.25), Vector2(-0.5, 1.42), Vector2(-0.78, 1.2)]
	var tones := [Color("#0a4f6b"), Color("#0d6484"), Color("#1583a0"), Color("#28a9b8"), Color("#d8fff6"), Color("#ffffff")]
	var columns := 10
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var point := func(c: int, r: int) -> Vector3:
		var u := c / float(columns) * 2.0 - 1.0
		var tall := 1.0 - 0.75 * u * u
		var jag := 0.12 * sin(c * 2.4 + r)
		return Vector3(u * width, profile[r].y * tall + (jag if r > 2 else 0.0), profile[r].x + u * u * 0.9)
	for c in columns:
		for r in profile.size() - 1:
			for corner: Array in [[c, r], [c + 1, r], [c, r + 1], [c + 1, r], [c + 1, r + 1], [c, r + 1]]:
				surface.set_color(Color(tones[r + (c + r) % 2], 0.97))
				surface.add_vertex(point.call(corner[0], corner[1]))
	return surface.commit()


static func _tide(host: Node, at: Vector3, aim: Vector3, reach: float, width: float, seconds: float) -> void:
	var material := ShaderKeep.standard(&"spirit_fx._tide")
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var wave := P._mesh(host, _wave_mesh(width), material)
	wave.global_position = at
	wave.rotation.y = _yaw(aim)
	wave.scale = Vector3(0.6, 0.1, 0.8)
	var roll := func(t: float) -> void:
		var spot := at + aim * reach * t
		var ground := WorldTerrain.height_at(spot.x, spot.z)
		var water := WorldTerrain.water_surface_at(spot + Vector3(0, 2, 0))
		if not is_nan(water):
			ground = maxf(ground, water)
		spot.y = ground if absf(ground - at.y) < 1.8 else at.y
		wave.global_position = spot
	var tween := wave.create_tween()
	tween.tween_method(roll, 0.0, 1.0, seconds)
	tween.parallel().tween_property(wave, "scale", Vector3(1.0, 1.05, 1.0), seconds * 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(wave, "scale", Vector3(1.15, 0.05, 1.6), 0.22).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(material, "albedo_color:a", 0.0, 0.22)
	tween.tween_callback(wave.queue_free)
	for i in 5:
		P._after(host, seconds * (i + 1) / 5.0, func() -> void:
			_splash(host, wave.global_position if is_instance_valid(wave) else at + aim * reach, 0.8 if i < 4 else 1.7))
	P._shake(host, 0.3)


static func _whirl(host: Node, at: Vector3, radius: float, seconds: float) -> void:
	P._mark(host, at, radius, P.Mark.PATCH, SEA, 0.25, seconds, 0.4, 3.0)
	P._mark(host, at, radius * 0.7, P.Mark.RUNE, PALE, 0.25, seconds, 0.3, -4.0)
	for i in 6:
		var spark := Node3D.new()
		host.add_child(spark)
		var turn := TAU * i / 6.0
		var ring := radius * (1.0 if i % 2 == 0 else 0.6)
		var spin := func(t: float) -> void:
			var a := turn + t * TAU * (1.5 if i % 2 == 0 else 2.2) * seconds
			var wide := ring * (1.0 - 0.35 * fmod(t * 3.0 + i * 0.2, 1.0))
			spark.global_position = at + Vector3(cos(a) * wide, 0.25 + 1.0 * (1.0 - wide / radius), sin(a) * wide)
		spin.call(0.0)
		var ribbon: Node = OrganicFx.trail(host, spark, "spirit_water")
		if ribbon != null:
			ribbon.set("max_time", seconds)
		var tween := spark.create_tween()
		tween.tween_method(spin, 0.0, 1.0, seconds)
		tween.tween_callback(spark.queue_free)
	for i in int(seconds * 3.0):
		P._after(host, i / 3.0, func() -> void: _splash(host, at, 0.7))


static func _song(host: Node, at: Vector3, radius: float) -> void:
	for i in 4:
		P._after(host, 0.13 * i, func() -> void:
			OrganicFx.shockwave(host, at, radius * (0.4 + 0.2 * i), SEA.lerp(PALE, 0.15 * i), {"time": 0.55, "thickness": 0.08, "scorch": 0.0, "wobble": 0.12}))
	P._mark(host, at, radius, P.Mark.RUNE, SEA, 0.4, 0.5, 0.5, 0.6)
	_splash(host, at, 1.2)
	P._light(host, at + Vector3(0, 1.2, 0), SEA, 2.8, 7.0, 0.6)


# --- Chegada do Q ----------------------------------------------------------------------------

static func _land(host: Node, at: Vector3, aim: Vector3, radius: float, form: String) -> void:
	var front := at + aim * 0.5
	match form:
		"tiger":
			_claws(host, front + aim * 0.6 + Vector3(0, 0.9, 0), aim, 1.9, false, 0.18)
			_claws(host, front + aim * 0.6 + Vector3(0, 0.9, 0), aim, 1.9, true, 0.18)
			OrganicFx.slam(host, front, radius, JADE, Color("#8a7a62"), Color("b39a7a"), 0.8)
			_leaves(host, front + Vector3(0, 0.4, 0), 12, 5.0)
		"gorilla":
			var cyan := Color(0.24, 0.92, 1.0)
			OrganicFx.slam(host, front, radius, cyan, Color("#6b7885"), Color("#8ca0ad"), 1.05)
			P._mark(host, front, radius, P.Mark.CRACK, cyan, 0.08, 0.45, 0.4)
			OrganicFx.shockwave(host, front, radius, cyan, {"time": 0.42, "thickness": 0.14, "scorch": 0.0})
		"eagle", "griffin":
			var tone := Color(0.24, 0.92, 1.0) if form == "griffin" else JADE
			OrganicFx.slam(host, front, radius, tone, Color("#8a7a62"), Color("b39a7a"), 1.0)
			P._mark(host, front, radius, P.Mark.CRACK, tone, 0.08, 0.4, 0.4)
			_leaves(host, front + Vector3(0, 0.5, 0), 20, 7.0, 0.4, tone)
			_claws(host, front + Vector3(0, 0.8, 0), aim, 1.6, false, 0.16, tone)
		"dolphin", "shark":
			_splash(host, front, 2.0)
			OrganicFx.shockwave(host, front, radius, PALE, {"time": 0.45, "thickness": 0.12, "scorch": 0.0})
	P._light(host, front + Vector3(0, 1.0, 0), RUNE if DruidData.is_primal_form(form) else JADE, 3.0, 5.0, 0.3)
	P._shake(host, 0.4)

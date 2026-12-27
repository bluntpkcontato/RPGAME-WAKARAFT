extends RefCounted
## Efeitos do Guardião de duas espadas (regras em scripts/game/class_powers.gd): aço branco
## com borda azul-clara; dourado só no Ritmo cheio e na cura.

const ShaderKeep = preload("res://scripts/core/shader_keep.gd")
const P = preload("res://scripts/combat/power_fx.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const EffekseerVfx = preload("res://scripts/combat/effekseer_vfx.gd")
const PowerModels = preload("res://scripts/combat/power_models.gd")

const STEEL := Color(0.62, 0.82, 1.0)
const PALE := Color(0.93, 0.97, 1.0)
const GOLD := Color(1.0, 0.82, 0.4)
const STONE := Color("#7d7468")
const THROW_SIZE := 1.25     # a mesma escala da espada na mão

const KINDS := ["cast_crosscut", "crosscut", "cast_bladestep", "bladestep", "cast_cyclone", "cyclone", "cast_bladethrow",
		"bladethrow", "cast_bladedance", "dance_cut", "onslaught", "breath_heal"]


static func handles(what: String) -> bool:
	return what in KINDS


static func play(host: Node, what: String, data: Dictionary) -> void:
	if host == null or not host.is_inside_tree():
		return
	var at: Vector3 = data.get("at", Vector3.ZERO)
	var player := host.get_node_or_null(data["player"]) as Node3D if data.has("player") else null
	if player != null and not data.has("at"):
		at = player.global_position
	var sm := host.get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("power", what, at)
	match what:
		"cast_crosscut", "cast_bladethrow":
			OrganicFx.sparks(host, at + Vector3(0, 1.3, 0), Vector3.UP, PALE, 8, 3.5, 0.9)
		"cast_bladedance":
			OrganicFx.sparks(host, at + Vector3(0, 1.3, 0), Vector3.UP, PALE, 14, 4.5, 0.9)
			PowerModels.phantom_blade_orbit(host, player, at, 1.25)
		"cast_bladestep":
			OrganicFx.converge(host, at + Vector3(0, 0.8, 0), PALE, 12, 0.9, 0.1)
		"cast_cyclone":
			P._mark(host, at, 1.4, P.Mark.RUNE, STEEL, 0.1, 0.1, 0.25, 6.0)
		"crosscut":
			_cross(host, at, data["aim"], float(data["reach"]))
		"bladestep":
			_step(host, at, data["to"], data["cuts"])
		"cyclone":
			_cyclone(host, at, float(data["radius"]), int(data["index"]))
		"bladethrow":
			_throw(host, at, data["to"], float(data["time"]), float(data["pin"]), player)
		"dance_cut":
			var way: Vector3 = (data["to"] as Vector3) - at
			var middle := at.lerp(data["to"], 0.6)
			streak(host, at + Vector3(0, 1.0, 0), (data["to"] as Vector3) + Vector3(0, 1.0, 0), 0.2, 0.26)
			var turn := way.cross(Vector3.UP).normalized()
			PowerModels.phantom_cross_slash(host, middle, way, 1.18)
			streak(host, middle + turn * 1.3 + Vector3(0, 1.9, 0), middle - turn * 1.3 + Vector3(0, 0.3, 0), 0.14, 0.24)
			OrganicFx.sparks(host, middle + Vector3(0, 1.0, 0), way.normalized(), PALE, 14, 7.0, 0.8)
			P._light(host, middle + Vector3(0, 1.2, 0), STEEL, 2.6, 4.0, 0.22)
			P._shake(host, 0.22)
		"onslaught":
			_onslaught(host, at, data["aim"], float(data["radius"]))
		"breath_heal":
			P._mark(host, at, 1.5, P.Mark.RUNE, GOLD, 0.15, 0.3, 0.4, 2.0)
			PowerModels.war_crest_burst(host, at, 2.8)
			OrganicFx.converge(host, at + Vector3(0, 1.0, 0), GOLD, 10 + 6 * int(data["points"]), 1.5, 0.35)
			P._light(host, at + Vector3(0, 1.0, 0), GOLD, 2.2, 3.5, 0.4)


## Risco de corte: um losango fino e comprido, virado para a câmera, que abre e some afinando.
static func streak(host: Node, a: Vector3, b: Vector3, width: float, seconds: float) -> void:
	if a.distance_to(b) < 0.1:
		return
	var camera := host.get_viewport().get_camera_3d()
	var eye := camera.global_position if camera != null else a + Vector3(0, 10, 10)
	var way := b - a
	var side := way.cross(eye - a.lerp(b, 0.5)).normalized()
	var lift := (eye - a).normalized() * 0.03
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer: Array in [[2.2, Color(STEEL, 0.35), 0.0], [1.5, Color(0.05, 0.12, 0.22, 0.85), 0.5], [1.0, STEEL, 1.0], [0.5, Color.WHITE, 2.0]]:
		var belly := way * 0.58       # mais gordo perto do fim, como um corte que chegou
		for turn: float in [-1.0, 1.0]:
			for corner: Vector3 in [Vector3.ZERO, belly + side * width * float(layer[0]) * turn, way]:
				surface.set_color(layer[1])
				surface.add_vertex(corner + lift * float(layer[2]))
	var material := ShaderKeep.standard(&"blade_fx.streak")
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(node)
	node.global_position = a
	var tween := node.create_tween()
	tween.tween_interval(seconds * 0.35)
	tween.tween_property(material, "albedo_color:a", 0.0, seconds * 0.65).set_ease(Tween.EASE_IN)
	tween.tween_callback(node.queue_free)


static func _cross(host: Node, at: Vector3, aim: Vector3, reach: float) -> void:
	var yaw := EffekseerVfx.yaw_from_aim(aim)
	OrganicFx.swing(host, at, yaw, reach, "dual", false)
	OrganicFx.swing(host, at, yaw, reach, "dual", true)
	PowerModels.crescent_slash(host, at, yaw, reach * 0.92, Color(0.58, 0.84, 1.0, 0.9), PALE, false, 0.34, 0.22)
	PowerModels.crescent_slash(host, at, yaw, reach * 0.92, Color(0.58, 0.84, 1.0, 0.9), PALE, true, 0.34, 0.22)
	PowerModels.phantom_cross_slash(host, at + aim * reach * 0.55, aim, 0.98)
	var center := at + aim * reach * 0.55 + Vector3(0, 1.0, 0)
	var side := aim.cross(Vector3.UP).normalized()
	for turn: float in [-1.0, 1.0]:
		streak(host, center + side * 1.7 * turn + Vector3(0, 1.0, 0), center - side * 1.7 * turn - Vector3(0, 0.8, 0), 0.2, 0.34)
	OrganicFx.sparks(host, center, aim, PALE, 20, 8.0, 0.8)
	OrganicFx.shockwave(host, at + aim * reach * 0.55, 1.6, STEEL, {"time": 0.26, "thickness": 0.12, "scorch": 0.0})
	P._light(host, center, PALE, 3.6, 5.0, 0.25)
	P._shake(host, 0.35)


static func _step(host: Node, a: Vector3, b: Vector3, cuts: PackedVector3Array) -> void:
	var side := (b - a).cross(Vector3.UP).normalized()
	PowerModels.shadow_vortex_burst(host, a, Color(0.45, 0.76, 1.0, 0.85), PALE, 0.95, 0.42)
	PowerModels.crescent_slash(host, b, EffekseerVfx.yaw_from_aim((b - a).normalized()), 2.1, Color(0.58, 0.84, 1.0, 0.9), PALE, false, 0.2, 0.22)
	for turn: float in [-1.0, 1.0]:
		streak(host, a + side * 0.4 * turn + Vector3(0, 0.95, 0), b + side * 0.4 * turn + Vector3(0, 0.95, 0), 0.13, 0.36)
	for i in cuts.size():
		var here := cuts[i] + Vector3(0, 1.0, 0)
		P._after(host, 0.04 + 0.04 * i, func() -> void:
			streak(host, here + side * 1.1 + Vector3(0, 0.6, 0), here - side * 1.1 - Vector3(0, 0.5, 0), 0.13, 0.28)
			OrganicFx.sparks(host, here, (b - a).normalized(), PALE, 10, 7.0, 0.7))
	OrganicFx.sparks(host, b + Vector3(0, 0.2, 0), (b - a).normalized(), Color("#d6c3a5"), 8, 4.0, 0.9)
	P._light(host, b + Vector3(0, 1, 0), STEEL, 2.4, 4.0, 0.25)
	P._shake(host, 0.2)


static func _cyclone(host: Node, at: Vector3, radius: float, index: int) -> void:
	var yaw := index * 2.1
	OrganicFx.swing(host, at, yaw, radius, "dual_spin", false)
	PowerModels.crescent_slash(host, at, yaw, radius, Color(0.58, 0.84, 1.0, 0.88), PALE, index % 2 == 1, 0.2, 0.22)
	OrganicFx.swing(host, at + Vector3(0, 0.3, 0), yaw + PI, radius * 0.86, "dual_spin", false)
	OrganicFx.shockwave(host, at, radius, STEEL, {"time": 0.28, "thickness": 0.07, "scorch": 0.0})
	P._light(host, at + Vector3(0, 1, 0), STEEL, 1.6, radius + 1.0, 0.2)
	P._shake(host, 0.1)


static func _onslaught(host: Node, at: Vector3, aim: Vector3, radius: float) -> void:
	var yaw := EffekseerVfx.yaw_from_aim(aim)
	OrganicFx.swing(host, at, yaw, radius, "dual_spin", false)
	OrganicFx.swing(host, at + Vector3(0, 0.2, 0), yaw + PI, radius, "dual_spin", true)
	PowerModels.crescent_slash(host, at, yaw, radius * 1.04, Color(0.6, 0.86, 1.0, 0.9), PALE, false, 0.26, 0.26)
	PowerModels.crescent_slash(host, at, yaw + PI, radius * 1.04, Color(0.6, 0.86, 1.0, 0.9), PALE, true, 0.26, 0.26)
	for i in 6:
		var way := aim.rotated(Vector3.UP, TAU * i / 6.0 + 0.3)
		streak(host, at + way * 0.7 + Vector3(0, 0.7, 0), at + way * radius + Vector3(0, 1.1, 0), 0.12, 0.3)
	OrganicFx.slam(host, at, radius * 0.8, PALE, STONE, Color("#a39a86"), 0.8)
	P._light(host, at + Vector3(0, 1.2, 0), PALE, 3.6, radius + 3.0, 0.3)
	P._shake(host, 0.4)


## A espada da esquerda gira no ar até o alvo, fica cravada um instante e volta para a mão.
static func _throw(host: Node, from: Vector3, to: Vector3, seconds: float, pin: float, player: Node3D) -> void:
	var avatar: Variant = player.get("avatar") if player != null else null
	var path: String = avatar.offhand_model() if avatar != null else ""
	if path.is_empty():
		return
	avatar.throw_offhand(seconds * 2.0 + pin)
	var pivot := Node3D.new()
	host.add_child(pivot)
	pivot.global_position = from + Vector3(0, 1.05, 0)
	var blade := (load(path) as PackedScene).instantiate() as Node3D
	blade.scale = Vector3.ONE * THROW_SIZE
	blade.rotation.x = PI * 0.5       # deitada: gira como um disco
	pivot.add_child(blade)
	OrganicFx.trail(host, pivot, "blade")
	var end := to + Vector3(0, 1.0, 0)
	var way := (to - from).normalized()
	var spin := pivot.create_tween()
	spin.tween_property(pivot, "rotation:y", -TAU * maxf(2.0, seconds * 6.0), seconds).as_relative()
	var fly := pivot.create_tween()
	fly.tween_property(pivot, "global_position", end, seconds)
	fly.tween_callback(func() -> void:
		OrganicFx.sparks(host, end, -way, PALE, 14, 6.0, 0.8)
		if pin > 0.1:
			P._mark(host, to, 1.0, P.Mark.CRACK, STEEL, 0.06, 0.9, 0.5, 0.0)
			P._light(host, end, PALE, 2.8, 3.5, 0.22)
			P._shake(host, 0.2)
			# cravada no alvo, ponta para baixo
			spin.kill()
			pivot.rotation = Vector3(-0.5, atan2(way.x, way.z), 0.0)
			blade.rotation.x = 0.0)
	fly.tween_interval(pin)
	fly.tween_callback(func() -> void:
		blade.rotation.x = PI * 0.5
		pivot.create_tween().tween_property(pivot, "rotation:y", TAU * 3.0, seconds).as_relative())
	# na volta segue a mão, que pode ter andado
	fly.tween_method(func(t: float) -> void:
		var hand := player.global_position + Vector3(0, 1.05, 0) if is_instance_valid(player) else from
		pivot.global_position = end.lerp(hand, t), 0.0, 1.0, seconds)
	fly.tween_callback(func() -> void:
		OrganicFx.sparks(host, pivot.global_position, Vector3.UP, PALE, 6, 3.0, 0.8)
		pivot.queue_free())

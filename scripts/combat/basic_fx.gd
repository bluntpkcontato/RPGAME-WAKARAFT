extends RefCounted
## Efeitos dos golpes básicos escolhidos na fogueira (scripts/game/basics.gd): peças low poly
## com preparação, golpe e dissipação. Roda igual em todas as máquinas.

const PowerInk = preload("res://scripts/combat/power_ink.gd")
const P = preload("res://scripts/combat/power_fx.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const PowerModels = preload("res://scripts/combat/power_models.gd")
const SpiritFx = preload("res://scripts/combat/spirit_fx.gd")
const Beast = preload("res://scripts/player/druid_form_visual.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const CRYSTAL := preload("res://vfx/meshes/crystal.res")
const FLAME := preload("res://vfx/meshes/flame.res")

const GOLD := Color(1.0, 0.78, 0.2)
const LEAF := Color(0.52, 0.92, 0.32)
const LIFE := Color(0.72, 1.0, 0.45)
## Cor do miolo e da borda de cada elemento do mago.
const ELEMENT := {
	"ice": [Color(0.3, 0.74, 1.0), Color(0.9, 1.0, 1.0)],
	"fire": [Color(1.0, 0.45, 0.08), Color(1.0, 0.92, 0.55)],
	"thunder": [Color(1.0, 0.8, 0.18), Color(1.0, 1.0, 0.9)],
}
const SHOTS := ["ice_shard", "fire_shard", "thunder_shard", "ice_lance", "fire_lance", "thunder_lance",
		"long_arrow", "swift_arrow", "life_seed", "ice_dart", "fire_dart", "thunder_dart", "wind_blade", "cross_blade",
		"splinter_arrow", "pierce_arrow", "deadeye", "deadeye_hot", "stone", "bone_bolt", "blight_shard", "necro_skull"]


## Golpes corpo a corpo e a cura das sementes. `to` só serve para o que vai de um ponto a outro.
static func play(host: Node, what: String, at: Vector3, yaw: float, reach: float, to: Vector3) -> void:
	if host == null or not host.is_inside_tree():
		return
	var aim := Vector3(-sin(yaw), 0, -cos(yaw))
	match what:
		"bash":
			_bash(host, at, aim, yaw, reach)
		"crack":
			_crack(host, at, to, yaw, reach, false)
		"quake":
			_crack(host, at, to, yaw, reach, true)
		"thrust":
			_thrust(host, at, aim, yaw, reach)
		"vine", "vine_flip":
			_vine(host, at, yaw, reach, what == "vine_flip", 150.0, 0.24)
		"vine_spin":
			_vine(host, at, yaw, reach, false, 400.0, 0.36)
			OrganicFx.shockwave(host, at, reach, Color("a9d66b"), {"time": 0.34, "thickness": 0.1, "scorch": 0.0})
			SpiritFx._leaves(host, at + Vector3(0, 0.6, 0), 14, 5.0, 0.24, LEAF)
			P._shake(host, 0.18)
		"rake", "rake_flip", "rake_both":      # garras do Druida: três riscos por mão
			SpiritFx.slash(host, at, yaw, reach, "tiger", what == "rake_flip", what == "rake_both")
			if what == "rake_both":
				P._shake(host, 0.18)
		"mend":
			_mend(host, at, to)
		"pierce", "pierce_big":
			_pierce(host, at, aim, yaw, reach, what == "pierce_big")
		"dervish":
			OrganicFx.swing(host, at, yaw, reach, "dual_spin", randf() < 0.5)
			OrganicFx.shockwave(host, at, reach, Color("cfe2ff"), {"time": 0.2, "thickness": 0.06, "scorch": 0.0})
			OrganicFx.dust(host, at, 3, 0.6, Color("d6c3a5"), 1.6, 0.7)
		"blast_ice", "blast_fire", "blast_thunder":
			load("res://scripts/combat/extra_fx.gd").blast(host, at, reach, what.trim_prefix("blast_"))
		"reap", "reap_flip":
			OrganicFx.swing(host, at, yaw, reach, "reap", what == "reap_flip")
			PowerModels.crescent_slash(host, at, yaw, reach * 0.92, Color(0.24, 0.92, 0.68, 0.85), Color(0.76, 1.0, 0.9, 1.0), what == "reap_flip", 0.22, 0.18)
		"reap_spin":
			OrganicFx.swing(host, at, yaw, reach, "reap_spin", false)
			OrganicFx.shockwave(host, at, reach, Color(0.24, 0.92, 0.68), {"time": 0.3, "thickness": 0.12, "scorch": 0.0})
			OrganicFx.embers(host, at + Vector3(0, 0.6, 0), Color(0.56, 1.0, 0.84), 12, 3.0, 1.0)
			P._shake(host, 0.18)


## Pancada do escudo: um escudo de luz salta à frente e bate.
static func _bash(host: Node, at: Vector3, aim: Vector3, yaw: float, reach: float) -> void:
	var mat := PowerModels.spiritual_material(Color(1.0, 0.72, 0.08, 0.8), Color(1.0, 0.95, 0.5, 1.0), {"glow": 1.3, "flow_speed": 4.0, "rim_power": 1.6})
	var shield := PowerModels.spawn(host, "aegis_shield", mat, Color(1.0, 0.76, 0.12, 0.42), Vector3(1.08, 1.05, 1.2))
	if shield != null:
		shield.global_position = at - aim * 0.3
		shield.rotation.y = yaw
		shield.scale = Vector3.ONE * 0.35
		var tween := shield.create_tween().set_parallel(true)
		tween.tween_property(shield, "global_position", at + aim * reach * 0.42, 0.13).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tween.tween_property(shield, "scale", Vector3.ONE * 0.95, 0.13).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_method(func(v: float) -> void: PowerModels._set_dissolve(shield, v), 0.0, 1.0, 0.2).set_delay(0.16)
		tween.chain().tween_callback(shield.queue_free)
	var hit := at + aim * reach * 0.8 + Vector3(0, 1.0, 0)
	OrganicFx.sparks(host, hit, aim, Color("ffe08a"), 14, 8.5, 0.8)
	OrganicFx.dust(host, at + aim * 0.4, 5, 0.5, Color("c8b494"), 2.2, 0.8)
	OrganicFx.shockwave(host, at + aim * reach * 0.7, 1.2, Color("ffd97a"), {"time": 0.24, "thickness": 0.16, "scorch": 0.0})
	P._light(host, hit, GOLD, 2.6, 4.0, 0.22)
	P._shake(host, 0.22)


## Estocada das duas espadas: duas lâminas de luz correm lado a lado à frente.
static func _thrust(host: Node, at: Vector3, aim: Vector3, yaw: float, reach: float) -> void:
	var side := aim.cross(Vector3.UP)
	for hand: float in [-1.0, 1.0]:
		var mat := PowerModels.spiritual_material(Color(0.55, 0.84, 1.0, 0.9), Color.WHITE, {"glow": 1.8, "flow_speed": 6.0, "rim_power": 1.4})
		var blade := PowerModels.spawn(host, "pierce_lance", mat, Color(0.5, 0.8, 1.0, 0.5), Vector3(1.2, 1.2, 1.05))
		if blade == null:
			continue
		blade.global_position = at + side * hand * 0.34 + Vector3(0, 1.05, 0)
		blade.rotation.y = yaw + hand * 0.1
		blade.scale = Vector3(0.6, 0.6, 0.4)
		OrganicFx.trail(host, blade, "blade")
		var tween := blade.create_tween().set_parallel(true)
		tween.tween_property(blade, "global_position", at + aim * reach * 0.8 + side * hand * 0.1 + Vector3(0, 0.95, 0), 0.12).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tween.tween_property(blade, "scale", Vector3(0.8, 0.8, 1.15), 0.1)
		tween.tween_method(func(v: float) -> void: PowerModels._set_dissolve(blade, v), 0.0, 1.0, 0.16).set_delay(0.12)
		tween.chain().tween_callback(blade.queue_free)
	OrganicFx.sparks(host, at + aim * reach * 0.85 + Vector3(0, 1.0, 0), aim, Color("e4f2ff"), 14, 9.0, 0.45, -3.0)
	OrganicFx.dust(host, at - aim * 0.3, 4, 0.5, Color("d6c3a5"), 1.8, 0.7)
	P._shake(host, 0.18)


## Estocada longa do Guardião: uma lâmina de luz só, dourada e comprida.
static func _pierce(host: Node, at: Vector3, aim: Vector3, yaw: float, reach: float, big: bool) -> void:
	var size := 1.25 if big else 0.95
	var mat := PowerModels.spiritual_material(Color(1.0, 0.72, 0.12, 0.9), Color(1.0, 0.97, 0.7), {"glow": 1.5, "flow_speed": 6.0, "rim_power": 1.4})
	var blade := PowerModels.spawn(host, "pierce_lance", mat, Color(1.0, 0.76, 0.2, 0.45), Vector3(1.2, 1.2, 1.05))
	if blade != null:
		blade.global_position = at + Vector3(0, 1.05, 0)
		blade.rotation.y = yaw
		blade.scale = Vector3(0.6, 0.6, 0.5) * size
		OrganicFx.trail(host, blade, "power_gold")
		var tween := blade.create_tween().set_parallel(true)
		tween.tween_property(blade, "global_position", at + aim * reach * 0.72 + Vector3(0, 0.95, 0), 0.1).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tween.tween_property(blade, "scale", Vector3(0.75, 0.75, 1.3) * size, 0.09)
		tween.tween_method(func(v: float) -> void: PowerModels._set_dissolve(blade, v), 0.0, 1.0, 0.16).set_delay(0.11)
		tween.chain().tween_callback(blade.queue_free)
	OrganicFx.sparks(host, at + aim * reach * 0.95 + Vector3(0, 1.0, 0), aim, Color("ffe08a"), 14 if big else 7, 9.0, 0.4, -3.0)
	if big:
		_ring_at(host, at + aim * reach * 0.6 + Vector3(0, 1.0, 0), aim, GOLD)
		OrganicFx.dust(host, at, 4, 0.5, Color("d6c3a5"), 1.8, 0.8)
		P._shake(host, 0.2)


## Anel de ar que se abre em volta de uma estocada.
static func _ring_at(host: Node, at: Vector3, way: Vector3, color: Color) -> void:
	var mesh := TorusMesh.new()
	mesh.outer_radius = 0.5
	mesh.inner_radius = 0.45
	mesh.rings = 16
	mesh.ring_segments = 3
	var paint := LowPoly.unshaded(Color(color, 0.7))
	var ring := P._mesh(host, mesh, paint)
	ring.global_position = at
	ring.quaternion = Quaternion(Vector3.UP, way.normalized())
	ring.scale = Vector3.ONE * 0.3
	var tween := ring.create_tween().set_parallel(true)
	tween.tween_property(ring, "scale", Vector3.ONE * 1.3, 0.2).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_property(paint, "albedo_color:a", 0.0, 0.2)
	tween.chain().tween_callback(ring.queue_free)


## A lâmina desce e o chão se abre: crateras, estacas de pedra em volta e poeira.
static func _crack(host: Node, spot: Vector3, from: Vector3, yaw: float, reach: float, heavy: bool) -> void:
	var aim := Vector3(-sin(yaw), 0, -cos(yaw))
	PowerModels.crescent_slash(host, from, yaw, 1.7 if heavy else 1.4, Color(1.0, 0.7, 0.2, 0.8), Color(1.0, 0.96, 0.7), heavy, 0.9, 0.2)
	if heavy:      # o anel de pedra só no segundo golpe, e pequeno: não pode cobrir o herói
		PowerModels.crater_burst(host, spot, reach * 0.42, Color("6a5f54"), Color(1.0, 0.55, 0.12), 0.4)
	OrganicFx.slam(host, spot, reach, Color("ffd79a"), Color("9a8f80"), Color("b39a7a"), 1.3 if heavy else 0.8)
	P._mark(host, spot, reach, P.Mark.CRACK, Color(1.0, 0.6, 0.18), 0.08, 0.35 if heavy else 0.15, 0.45, 0.0)
	var count := 7 if heavy else 4
	for i in count:
		# no primeiro golpe as pedras rasgam à frente; no segundo, abrem em volta
		var way := aim.rotated(Vector3.UP, TAU * i / count + 0.3) if heavy else aim.rotated(Vector3.UP, (i - 1.5) * 0.55)
		_rock(host, spot + way * reach * randf_range(0.6, 0.85), way, randf_range(0.55, 0.85) * (1.25 if heavy else 0.9), 0.02 * i)
	OrganicFx.sparks(host, spot + Vector3(0, 0.2, 0), Vector3.UP, Color("ffc05a"), 12 if heavy else 7, 7.0, 0.9)
	P._light(host, spot + Vector3(0, 0.8, 0), Color(1.0, 0.65, 0.25), 4.0 if heavy else 2.4, 5.5, 0.28)
	P._shake(host, 0.6 if heavy else 0.32)


## Lasca de pedra que salta do chão inclinada para fora e afunda de novo.
static func _rock(host: Node, at: Vector3, way: Vector3, size: float, wait: float) -> void:
	var rock := P._mesh(host, CRYSTAL, LowPoly.material(Color("8a7f71").darkened(randf() * 0.25)))
	rock.global_position = WorldTerrain.snap(at) if absf(WorldTerrain.height_at(at.x, at.z) - at.y) < 1.5 else at
	rock.quaternion = Quaternion(Vector3.UP, (Vector3.UP + way * 0.55).normalized())
	PowerInk.outline(rock)
	var full := Vector3(0.34, 0.95, 0.34) * size
	rock.scale = Vector3(full.x, 0.02, full.z)
	var tween := rock.create_tween()
	tween.tween_interval(maxf(wait, 0.001))
	tween.tween_property(rock, "scale", full, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.32)
	tween.tween_property(rock, "scale", Vector3(full.x * 0.8, 0.02, full.z * 0.8), 0.26).set_ease(Tween.EASE_IN)
	tween.tween_callback(rock.queue_free)


## Cipó com espinhos e folhas que chicoteia em arco: estica, varre e recolhe.
static func _vine(host: Node, at: Vector3, yaw: float, reach: float, flip: bool, arc: float, seconds: float) -> void:
	var turn := -1.0 if flip else 1.0
	var pivot := Node3D.new()
	host.add_child(pivot)
	pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	pivot.global_position = at + Vector3(0, 1.0, 0)
	var bark := LowPoly.material("#4d7a30")
	var tip := LowPoly.material(Color("#8fdc4e"), 0.0, 0.9)
	var thorn := LowPoly.material("#d8e8a0")
	const JOINTS := 8
	var last := Vector3(0, 0, -0.35)
	for i in range(1, JOINTS + 1):
		# a ponta fica para trás do giro: é o que faz parecer chicote
		var u := float(i) / JOINTS
		var next := Vector3(turn * sin(u * 1.5) * u * reach * 0.34, sin(u * PI) * 0.25 - u * 0.35, -lerpf(0.35, reach * 0.94, u))
		var thick := lerpf(0.12, 0.034, u)
		LowPoly.limb(pivot, tip if i > JOINTS - 2 else bark, last, next, lerpf(0.12, 0.034, u - 1.0 / JOINTS), thick, 5)
		if i % 2 == 0:
			var side := Vector3(turn * -1.0, 0.5, 0).normalized()
			LowPoly.limb(pivot, thorn, next, next + side * 0.16, 0.032, 0.002, 4)
		else:
			var leaf := P._mesh(pivot, Beast.leaf_mesh(0.34, LEAF), null, next + Vector3(0, 0.07, 0))
			leaf.rotation = Vector3(0.4, turn * (1.0 + i * 0.4), 0.3)
		last = next
	for part in pivot.find_children("*", "GeometryInstance3D", true, false):
		(part as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	PowerInk.outline(pivot)
	var half := deg_to_rad(arc) * 0.5
	var head := Node3D.new()
	pivot.add_child(head)
	head.position = last
	OrganicFx.trail(host, head, "vine")
	pivot.rotation.y = yaw + half * turn
	pivot.scale = Vector3(0.45, 1.0, 0.45)
	var tween := pivot.create_tween().set_parallel(true)
	tween.tween_property(pivot, "rotation:y", yaw - half * turn, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(pivot, "scale", Vector3.ONE, seconds * 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(pivot, "scale", Vector3(0.1, 0.4, 0.1), 0.14).set_delay(seconds * 0.95).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(pivot.queue_free)
	var aim := Vector3(-sin(yaw), 0, -cos(yaw))
	SpiritFx._leaves(host, at + aim * reach * 0.6 + Vector3(0, 0.8, 0), 6, 3.0, 0.2, LEAF)


## A cura das sementes: um broto de luz sai do inimigo e entra em quem foi curado.
static func _mend(host: Node, at: Vector3, to: Vector3) -> void:
	var mote := Node3D.new()
	host.add_child(mote)
	mote.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mote.global_position = at
	var ball := SphereMesh.new()
	ball.radius = 0.11
	ball.height = 0.22
	ball.radial_segments = 6
	ball.rings = 3
	P._mesh(mote, ball, LowPoly.unshaded(LIFE))
	PowerInk.outline(mote)
	OrganicFx.trail(host, mote, "life_seed")
	var top := at.lerp(to, 0.5) + Vector3(randf_range(-0.8, 0.8), 1.5, randf_range(-0.8, 0.8))
	var tween := mote.create_tween()
	tween.tween_method(func(t: float) -> void: mote.global_position = at.lerp(top, t).lerp(top.lerp(to, t), t), 0.0, 1.0, 0.34).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void:
		OrganicFx.embers(host, to, LIFE, 8, 1.5, 0.5)
		SpiritFx._leaves(host, to, 4, 1.8, 0.18, LEAF)
		mote.queue_free())


# --- Projéteis (Fx.projectile) ----------------------------------------------------------

## Corpo do projétil, com a ponta para -Z. Devolve a cor do rastro.
static func shot(holder: Node3D, kind: String) -> Color:
	var element := kind.get_slice("_", 0)
	if kind.ends_with("_shard") and ELEMENT.has(element):      # o estilhaço pútrido do Necromante tem desenho próprio, abaixo
		var tones: Array = ELEMENT[element]
		var long := randf_range(0.42, 0.6)
		for layer: Array in [[1.0, tones[0]], [0.55, tones[1]]]:
			_spike(holder, CRYSTAL, LowPoly.unshaded(layer[1]) if layer[0] < 1.0 else LowPoly.material(layer[1], 0.0, 0.5), Vector3(0.13, long, 0.13) * layer[0], long * 0.5)
		_spin(holder, 22.0)
		return tones[0]
	if kind.ends_with("_lance"):
		return _lance(holder, element)
	if kind.ends_with("_dart"):      # agulha fina com duas aletas
		var tones: Array = ELEMENT[element]
		_spike(holder, CRYSTAL, LowPoly.unshaded(tones[0]), Vector3(0.12, 0.62, 0.12), 0.3)
		_spike(holder, CRYSTAL, LowPoly.unshaded(tones[1]), Vector3(0.06, 0.5, 0.06), 0.18)
		for side: float in [-1.0, 1.0]:
			var fin := P._mesh(holder, Beast.leaf_mesh(0.24, tones[0]), null, Vector3(side * 0.06, 0, 0.26))
			fin.rotation.y = side * 0.5
		return tones[0]
	match kind:
		"wind_blade", "cross_blade":
			return _crescents(holder, kind == "cross_blade")
		"splinter_arrow":      # haste grossa com um feixe de lascas de ferro na ponta
			LowPoly.box(holder, LowPoly.material("#7a5a3c"), Vector3(0.055, 0.055, 0.7), Vector3(0, 0, 0.1))
			for i in 5:
				var lump := _spike(holder, CRYSTAL, LowPoly.material("#8d8f98" if i % 2 == 0 else "#c98a48", 0.4), Vector3(0.12, 0.34, 0.12), -0.12)
				lump.position += Vector3(cos(TAU * i / 5.0), sin(TAU * i / 5.0), 0) * 0.06
			for side: float in [-1.0, 1.0]:
				LowPoly.box(holder, LowPoly.material("#b0482e"), Vector3(0.12, 0.014, 0.16), Vector3(side * 0.05, 0, 0.4), Vector3(0, side * 24.0, 0))
			return Color(1.0, 0.8, 0.5)
		"pierce_arrow":      # ponta comprida de aço e anéis de ar
			LowPoly.box(holder, LowPoly.material("#5c4a3a"), Vector3(0.045, 0.045, 0.8), Vector3(0, 0, 0.15))
			_spike(holder, CRYSTAL, LowPoly.material("#d9e6ee", 0.5, 0.25), Vector3(0.14, 0.62, 0.14), -0.15)
			for side: float in [-1.0, 1.0]:
				LowPoly.box(holder, LowPoly.material("#4fa8b8"), Vector3(0.12, 0.014, 0.2), Vector3(side * 0.05, 0, 0.46), Vector3(0, side * 24.0, 0))
			_rings(holder, Color(0.8, 0.97, 1.0, 0.5), 2, 0.16)
			return Color(0.8, 0.97, 1.0)
		"deadeye", "deadeye_hot":
			var hot := kind.ends_with("_hot")
			_spike(holder, CRYSTAL, LowPoly.unshaded(Color(1.0, 0.66, 0.22) if hot else Color(1.0, 0.86, 0.5)), Vector3(0.13, 0.75, 0.13), 0.3)
			_spike(holder, CRYSTAL, LowPoly.unshaded(Color(1.0, 0.98, 0.9)), Vector3(0.07, 0.55, 0.07), 0.15)
			_rings(holder, Color(1.0, 0.9, 0.65, 0.5), 2, 0.13)
			return Color(1.0, 0.75, 0.35) if hot else Color(1.0, 0.92, 0.72)
		"stone":      # pedra com musgo e uma raiz enrolada
			var rock := P._mesh(holder, P.ROCK, LowPoly.stone_material("#8a7f71"))
			var box := rock.mesh.get_aabb()
			rock.scale = Vector3.ONE * 0.62 / maxf(box.get_longest_axis_size(), 0.01)
			rock.position = -box.get_center() * rock.scale
			for i in 4:
				var moss := P._mesh(holder, Beast.leaf_mesh(0.3, LEAF), null, Vector3(cos(i * 1.6) * 0.22, 0.2, sin(i * 1.6) * 0.22))
				moss.rotation = Vector3(0.4, i * 1.6, 0.5)
			_tumble(holder, 7.0)
			return Color(0.85, 0.78, 0.66)
		"long_arrow":
			var arrow := PowerModels.spawn_blast_arrow(holder, 0.85, Color(1.0, 0.86, 0.45, 0.95), Color(1.0, 1.0, 0.88))
			if arrow == null:
				LowPoly.box(holder, LowPoly.unshaded(Color("ffe6a0")), Vector3(0.07, 0.07, 1.0), Vector3.ZERO)
			_rings(holder, Color(1.0, 0.95, 0.75, 0.55), 2, 0.2)
			return Color(1.0, 0.88, 0.5)
		"swift_arrow":
			LowPoly.box(holder, LowPoly.material("#8a6a44"), Vector3(0.035, 0.035, 0.5), Vector3.ZERO)
			_spike(holder, CRYSTAL, LowPoly.unshaded(Color("c8ffb0")), Vector3(0.12, 0.3, 0.12), -0.18)
			for side: float in [-1.0, 1.0]:
				var fin := P._mesh(holder, Beast.leaf_mesh(0.26, LEAF), null, Vector3(side * 0.05, 0, 0.22))
				fin.rotation.y = side * 0.5
			return Color(0.72, 1.0, 0.55)
		"bone_bolt":
			LowPoly.limb(holder, LowPoly.material("#ebe2cc", 0.2), Vector3(0, 0, 0.55), Vector3(0, 0, -0.65), 0.06, 0.015, 5)
			_rings(holder, Color(0.32, 0.96, 0.72, 0.75), 2, 0.2)
			_spin(holder, 8.0)
			return Color(0.32, 0.96, 0.72)
		"blight_shard":
			_spike(holder, CRYSTAL, LowPoly.unshaded(Color(0.36, 0.96, 0.62)), Vector3(0.14, 0.45, 0.14), 0.15)
			return Color(0.36, 0.96, 0.62)
		"necro_skull":
			LowPoly.box(holder, LowPoly.material("#ebe2cc", 0.2), Vector3(0.34, 0.34, 0.34), Vector3.ZERO)
			LowPoly.box(holder, LowPoly.material("#ebe2cc", 0.2), Vector3(0.22, 0.12, 0.2), Vector3(0, -0.18, -0.04))
			for side: float in [-1.0, 1.0]:
				LowPoly.box(holder, LowPoly.unshaded(Color(0.42, 1.0, 0.78)), Vector3.ONE * 0.08, Vector3(side * 0.09, 0.03, -0.16))
			_tumble(holder, 5.5)
			return Color(0.24, 0.92, 0.68)
	# life_seed: semente dourada com duas folhas girando
	var seed_mesh := SphereMesh.new()
	seed_mesh.radius = 0.13
	seed_mesh.height = 0.34
	seed_mesh.radial_segments = 6
	seed_mesh.rings = 3
	var core := P._mesh(holder, seed_mesh, LowPoly.material(Color("d8e86a"), 0.0, 1.5))
	core.rotation.x = PI * 0.5
	for side: float in [-1.0, 1.0]:
		var leaf := P._mesh(holder, Beast.leaf_mesh(0.42, LEAF), null, Vector3(side * 0.14, 0, 0.14))
		leaf.rotation = Vector3(0, side * 0.75, side * 0.4)
	_spin(holder, 9.0)
	return LIFE


## Lâmina de luz voadora: uma meia-lua deitada, ou duas em X.
static func _crescents(holder: Node3D, cross: bool) -> Color:
	var core := Color(0.55, 0.8, 1.0, 0.5) if cross else Color(1.0, 0.78, 0.24, 0.5)
	var rim := Color(0.96, 0.99, 1.0) if cross else Color(1.0, 0.97, 0.75)
	for side: float in ([-1.0, 1.0] if cross else [0.0]):
		var mat := PowerModels.spiritual_material(core, rim, {"glow": 1.45, "flow_speed": 6.5, "rim_power": 1.2})
		var arc := PowerModels.spawn(holder, "slash_crescent", mat, Color(core, 0.3), Vector3(1.05, 1.3, 1.05))
		if arc == null:
			LowPoly.box(holder, LowPoly.unshaded(rim), Vector3(1.3, 0.05, 0.2), Vector3.ZERO, Vector3(0, 0, side * 45.0))
			continue
		arc.rotation.z = side * PI * 0.25 if cross else 0.22
		arc.scale = Vector3.ONE * (0.75 if cross else 0.8)
	return rim


## Rola para a frente, como pedra arremessada.
static func _tumble(holder: Node3D, speed: float) -> void:
	var hub := Node3D.new()
	for part in holder.get_children():
		holder.remove_child(part)
		hub.add_child(part)
	holder.add_child(hub)
	hub.create_tween().set_loops().tween_property(hub, "rotation:x", -TAU, TAU / speed).as_relative()


## Lança de um metro e meio: gelo facetado, chama que se torce ou raio quebrado.
static func _lance(holder: Node3D, element: String) -> Color:
	var tones: Array = ELEMENT[element]
	if element == "thunder":
		var points := [Vector3(0, 0, -0.95), Vector3(0.1, 0.07, -0.45), Vector3(-0.1, -0.05, -0.2), Vector3(0.09, 0.05, 0.3), Vector3(-0.05, 0, 0.85)]
		for i in points.size() - 1:
			LowPoly.limb(holder, LowPoly.unshaded(tones[0]), points[i], points[i + 1], 0.03 + 0.045 * minf(i, 1.0), 0.075 if i < 3 else 0.01, 5)
			LowPoly.limb(holder, LowPoly.unshaded(tones[1]), points[i] + Vector3(0, 0.03, 0), points[i + 1] + Vector3(0, 0.03, 0), 0.03, 0.035, 4)
	elif element == "fire":
		for layer: Array in [[1.0, Color(1.0, 0.42, 0.08, 0.8)], [0.72, Color(1.0, 0.68, 0.2, 0.9)], [0.42, Color(1.0, 0.95, 0.65)]]:
			_spike(holder, CRYSTAL, LowPoly.unshaded(layer[1]), Vector3(0.3, 1.7, 0.3) * layer[0], 0.85)
	else:
		var mat := PowerModels.solid_material(Color(0.62, 0.9, 1.0), Color(0.26, 0.76, 1.0), {"emission": 0.45, "rim": 1.2, "roughness": 0.15, "vein": 0.5})
		_spike(holder, CRYSTAL, mat, Vector3(0.26, 1.7, 0.26), 0.85)
		for side: float in [-1.0, 1.0]:
			var barb := _spike(holder, CRYSTAL, mat, Vector3(0.13, 0.62, 0.13), -0.1)
			barb.position.x = side * 0.06
			barb.rotation.y = side * (0.42 - PI)      # farpas viradas para trás
	_rings(holder, Color(tones[1], 0.6), 3, 0.26)
	_spin(holder, 7.0)
	return tones[0]


## Deita a peça (de pé, base na origem) com a ponta em -Z, começando `back` metros atrás.
static func _spike(holder: Node3D, mesh: Mesh, mat: Material, size: Vector3, back: float) -> MeshInstance3D:
	var box := mesh.get_aabb()
	var part := P._mesh(holder, mesh, mat, Vector3(0, 0, back))
	part.rotation.x = -PI * 0.5
	part.scale = Vector3(size.x / maxf(box.size.x, 0.01), size.y / maxf(box.size.y, 0.01), size.z / maxf(box.size.z, 0.01))
	return part


## Gira o miolo em volta do eixo do voo (o nó de fora é quem anda).
static func _spin(holder: Node3D, speed: float) -> void:
	var hub := Node3D.new()
	for part in holder.get_children():
		holder.remove_child(part)
		hub.add_child(part)
	holder.add_child(hub)
	hub.rotation.z = randf() * TAU
	hub.create_tween().set_loops().tween_property(hub, "rotation:z", TAU, TAU / speed).as_relative()


## Anéis de vento que ficam para trás do tiro.
static func _rings(holder: Node3D, color: Color, count: int, radius: float) -> void:
	for i in count:
		var mesh := TorusMesh.new()
		mesh.outer_radius = radius * (0.75 + 0.35 * i)
		mesh.inner_radius = mesh.outer_radius - 0.03
		mesh.rings = 10
		mesh.ring_segments = 3
		var ring := P._mesh(holder, mesh, LowPoly.unshaded(Color(color, color.a * (1.0 - 0.25 * i))), Vector3(0, 0, 0.3 + 0.32 * i))
		ring.rotation.x = PI * 0.5


## Selo pequeno na ponta do cajado, por onde a lança sai.
static func _sigil(host: Node, at: Vector3, way: Vector3, tone: Color) -> void:
	var hub := Node3D.new()
	host.add_child(hub)
	hub.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	hub.global_position = at
	hub.quaternion = Quaternion(Vector3.UP, way.normalized())
	hub.scale = Vector3.ONE * 0.1
	var mat := PowerModels.spiritual_material(Color(tone, 0.85), Color(0.95, 0.98, 1.0), {"glow": 1.7, "flow_speed": 4.0})
	var seal := PowerModels.spawn(hub, "arcane_sigil", mat, Color(tone, 0.5), Vector3(1.05, 1.2, 1.05))
	if seal == null:
		hub.queue_free()
		return
	var tween := hub.create_tween().set_parallel(true)
	tween.tween_property(hub, "scale", Vector3.ONE * 0.42, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(seal, "rotation:y", TAU * 0.6, 0.42)
	tween.tween_method(func(v: float) -> void: PowerModels._set_dissolve(seal, v), 0.0, 1.0, 0.2).set_delay(0.2)
	tween.chain().tween_callback(hub.queue_free)


## Clarão de quem disparou.
static func muzzle(host: Node, kind: String, at: Vector3, way: Vector3) -> void:
	var element := kind.get_slice("_", 0)
	if ELEMENT.has(element):
		var tones: Array = ELEMENT[element]
		if kind.ends_with("_lance"):
			_sigil(host, at + way * 0.45, way, tones[0])
			P._light(host, at, tones[0], 3.0, 4.5, 0.25)
		OrganicFx.sparks(host, at, way, tones[1], 12 if kind.ends_with("_lance") else 3, 7.0, 0.6, -2.0)
	elif kind == "long_arrow":
		OrganicFx.sparks(host, at, way, Color("fff0b8"), 12, 9.0, 0.35, -2.0)
		OrganicFx.dust(host, at - Vector3(0, 1.0, 0) - way * 0.3, 5, 0.5, Color("d6c3a5"), 1.8, 0.8)
	elif kind == "life_seed":
		SpiritFx._leaves(host, at, 3, 2.0, 0.16, LEAF)
	elif kind == "wind_blade" or kind == "cross_blade":
		var gold := kind == "wind_blade"
		OrganicFx.swing(host, at - Vector3(0, 1.0, 0), atan2(-way.x, -way.z), 1.5, "guardian" if gold else "dual", randf() < 0.5)
		OrganicFx.sparks(host, at, way, Color("ffe08a") if gold else Color("e4f2ff"), 6, 7.0, 0.5, -2.0)
	elif kind == "stone":
		OrganicFx.dust(host, at - Vector3(0, 1.0, 0) + way * 0.4, 6, 0.6, Color("b39a7a"), 2.0, 0.9)
		OrganicFx.shards(host, at, way, Color("8a7f71"), 4, 3.0, 0.7)
	elif kind.begins_with("deadeye"):
		OrganicFx.sparks(host, at, way, Color("ffe7a8"), 12, 10.0, 0.3, -2.0)
	elif kind == "splinter_arrow" or kind == "pierce_arrow":
		OrganicFx.sparks(host, at, way, Color("fff0c8"), 6, 7.0, 0.35, -2.0)
	elif kind in ["bone_bolt", "blight_shard", "necro_skull"]:
		OrganicFx.embers(host, at, Color(0.36, 1.0, 0.76), 7, 2.4, 0.4)
		P._light(host, at, Color(0.24, 0.92, 0.68), 2.2, 3.8, 0.2)
	else:
		OrganicFx.sparks(host, at, way, Color("d8ffb8"), 3, 6.0, 0.3, -2.0)

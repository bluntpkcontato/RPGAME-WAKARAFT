extends RefCounted
## Local-only visual effects. They are created on every peer from RPC events
## and never affect gameplay.

const PowerInk = preload("res://scripts/combat/power_ink.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const EffekseerVfx = preload("res://scripts/combat/effekseer_vfx.gd")
const PowerModels = preload("res://scripts/combat/power_models.gd")
const BasicFx = preload("res://scripts/combat/basic_fx.gd")

const COLORS := {
	"damage": Color(1.0, 0.92, 0.55),
	"crit": Color(1.0, 0.55, 0.2),
	"mark_burst": Color(0.55, 0.93, 1.0),
	"hurt": Color(1.0, 0.35, 0.3),
	"heal": Color(0.5, 1.0, 0.55),
	"burn": Color(1.0, 0.55, 0.2),
	"charge": Color(1.0, 0.93, 0.55),
	"poison": Color(0.5, 0.95, 0.35),
	"wood": Color(0.86, 0.66, 0.42),
	"stone": Color(0.78, 0.82, 0.88),
	"essence": Color(0.78, 0.55, 1.0),
	"info": Color(0.95, 0.95, 0.9),
}


static func floating_text(parent: Node, pos: Vector3, text: String, color: Color, size := 46, pop := 1.0) -> void:
	if parent == null:
		return
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = false
	label.pixel_size = 0.0085
	label.font_size = size
	label.outline_size = 12
	label.modulate = color
	label.outline_modulate = Color(0.05, 0.04, 0.03, 0.9)
	parent.add_child(label)
	label.global_position = pos + Vector3(randf_range(-0.25, 0.25), 0.0, randf_range(-0.25, 0.25))
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "global_position:y", pos.y + 1.1, 0.8).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(label, "modulate:a", 0.0, 0.35).set_delay(0.5)
	if pop > 1.0:      # nasce grande e assenta: o número "bate"
		label.scale = Vector3.ONE * pop
		tween.tween_property(label, "scale", Vector3.ONE, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tween.chain().tween_callback(label.queue_free)


## A dropped item: its icon pops out of the body, lands beside it, bobs a
## moment and then flies into the nearest hero (the loot is already in the
## stash; this only shows where it came from). `icon` is a texture path or ""
## for a plain coloured gem.
static func loot_pop(parent: Node, pos: Vector3, icon: String, color: Color, collectors: Array) -> void:
	if parent == null:
		return
	var sprite := Sprite3D.new()
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.no_depth_test = true
	sprite.shaded = false
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if not icon.is_empty() and ResourceLoader.exists(icon):
		sprite.texture = load(icon)
		sprite.pixel_size = 0.55 / 128.0
	else:
		var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		for y in 16:
			for x in 16:
				var d := absf(x - 7.5) + absf(y - 7.5)
				img.set_pixel(x, y, color.lightened(0.25) if d < 4.0 else (color if d < 7.5 else Color(0, 0, 0, 0)))
		sprite.texture = ImageTexture.create_from_image(img)
		sprite.pixel_size = 0.3 / 16.0
	parent.add_child(sprite)
	sprite.global_position = pos
	var land := pos + Vector3(randf_range(-1.1, 1.1), 0, randf_range(-1.1, 1.1))
	land.y = 0.45
	var peak := pos.lerp(land, 0.5) + Vector3(0, 1.3, 0)
	var tween := sprite.create_tween()
	tween.tween_property(sprite, "global_position", peak, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(sprite, "global_position", land, 0.22).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(sprite, "global_position:y", land.y + 0.18, 0.25).set_trans(Tween.TRANS_SINE)
	tween.tween_property(sprite, "global_position:y", land.y, 0.25).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void:
		var best: Node3D = null
		var best_d := 30.0
		for c: Variant in collectors:
			if is_instance_valid(c) and (c as Node3D).global_position.distance_to(land) < best_d:
				best_d = (c as Node3D).global_position.distance_to(land)
				best = c
		var end := best.global_position + Vector3(0, 1.0, 0) if best != null else land + Vector3(0, 1.5, 0)
		var fly := sprite.create_tween()
		fly.set_parallel(true)
		fly.tween_property(sprite, "global_position", end, 0.32).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
		fly.tween_property(sprite, "scale", Vector3.ONE * 0.35, 0.32).set_ease(Tween.EASE_IN)
		fly.chain().tween_callback(sprite.queue_free))


static func burst(parent: Node, pos: Vector3, color: Color, amount := 14, speed := 3.0, size := 0.09, gravity := -6.0) -> void:
	if parent == null:
		return
	if OrganicFx.enabled:
		# Mixed sparks, tumbling fragments and motes instead of uniform cubes.
		OrganicFx.sparks(parent, pos, Vector3.UP, color, int(amount * 0.5), speed * 1.4, 0.9, gravity)
		OrganicFx.shards(parent, pos, Vector3.UP, color.darkened(0.15), int(amount * 0.35), speed, size / 0.09)
		OrganicFx.embers(parent, pos, color.lightened(0.3), int(amount * 0.3), 1.2, 0.8)
		return
	var particles := CPUParticles3D.new()
	particles.one_shot = true
	particles.emitting = false
	particles.amount = amount
	particles.lifetime = 0.6
	particles.explosiveness = 0.95
	particles.direction = Vector3.UP
	particles.spread = 75.0
	particles.initial_velocity_min = speed * 0.5
	particles.initial_velocity_max = speed
	particles.gravity = Vector3(0, gravity, 0)
	particles.scale_amount_min = 0.6
	particles.scale_amount_max = 1.2
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	mesh.material = LowPoly.unshaded(color, false)
	particles.mesh = mesh
	parent.add_child(particles)
	particles.global_position = pos
	particles.emitting = true
	particles.finished.connect(particles.queue_free)


## Expanding flat ring, used for war cry, frost nova, heals and landings.
static func ring(parent: Node, pos: Vector3, radius: float, color: Color, time := 0.45) -> void:
	if parent == null:
		return
	if OrganicFx.enabled:
		# A shockwave with a ragged front that breaks apart, plus motes riding it.
		OrganicFx.shockwave(parent, pos, radius, Color(color, minf(color.a + 0.1, 1.0)), {"time": time, "scorch": 0.18, "thickness": 0.13,
				"dark": Color(color.darkened(0.6), 0.3)})
		OrganicFx.embers(parent, pos + Vector3(0, 0.2, 0), color.lightened(0.25), clampi(int(radius * 3.0), 4, 14), 1.1, radius * 0.45)
		return
	var torus := TorusMesh.new()
	torus.inner_radius = 0.86
	torus.outer_radius = 1.0
	torus.rings = 24
	torus.ring_segments = 4
	var ring_mesh := MeshInstance3D.new()
	ring_mesh.mesh = torus
	ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := LowPoly.unshaded(color)
	ring_mesh.material_override = mat
	parent.add_child(ring_mesh)
	ring_mesh.global_position = pos + Vector3(0, 0.08, 0)
	ring_mesh.scale = Vector3(0.2, 0.05, 0.2)
	var tween := ring_mesh.create_tween()
	tween.set_parallel(true)
	tween.tween_property(ring_mesh, "scale", Vector3(radius, 0.12, radius), time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	tween.tween_property(mat, "albedo_color:a", 0.0, time).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(ring_mesh.queue_free)


## Thin swoosh for melee swings, placed in front of the attacker.
static func slash(parent: Node, pos: Vector3, yaw: float, reach: float, color: Color, flip := false, style := "guardian", finisher := false) -> void:
	if parent == null:
		return
	if style in ["tiger", "bear", "gorilla", "elephant"]:      # formas de terra do Druida
		load("res://scripts/combat/spirit_fx.gd").slash(parent, pos, yaw, reach, style, flip, finisher)
		return
	if style == "guardian" and finisher and OrganicFx.enabled:
		OrganicFx.smash(parent, pos, yaw, reach)
		PowerModels.crescent_slash(parent, pos, yaw, reach * 1.05, Color(1.0, 0.78, 0.16, 0.88), Color(1.0, 0.98, 0.72, 1.0), flip, 0.24, 0.22)
		return
	if style == "guardian":
		var efk_key := "slash_arc_2" if (finisher or flip) else "slash_arc_1"
		var efk_scale := clampf(reach * (0.14 if finisher else 0.1), 0.18, 0.34)
		var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
		EffekseerVfx.play_efk(parent, efk_key, pos + forward * (reach * 0.28), efk_scale, yaw, 0.0, 1.5, 0.75, color)
		EffekseerVfx.spinning_ring_cc0(parent, "slash_01", pos, Color(color.r, color.g, color.b, 0.7),
				reach * (0.9 if finisher else 0.75), 0.22, -12.0 if flip else 12.0, null, 0.85, yaw)
		EffekseerVfx.burst_cc0(parent, "spark_01", pos + forward * (reach * 0.55) + Vector3(0, 0.85, 0), color, {
			"amount": 10 if finisher else 5, "lifetime": 0.24, "direction": forward, "spread": 55.0,
			"speed_min": 2.5, "speed_max": 6.5, "scale": 0.28 if finisher else 0.2,
		})
	if OrganicFx.enabled and style == "dual":
		OrganicFx.swing(parent, pos, yaw, reach, "dual", flip)
		if finisher:      # as duas lâminas abrem juntas
			OrganicFx.swing(parent, pos + Vector3(0, 0.1, 0), yaw, reach * 1.1, "dual", not flip)
			PowerModels.crescent_slash(parent, pos, yaw, reach * 1.05, Color(0.58, 0.86, 1.0, 0.88), Color.WHITE, flip, 0.3, 0.2)
			PowerModels.crescent_slash(parent, pos + Vector3(0, 0.12, 0), yaw, reach * 1.05, Color(0.58, 0.86, 1.0, 0.88), Color.WHITE, not flip, 0.3, 0.2)
		return
	if OrganicFx.enabled:
		var key := style + "_spin" if finisher and OrganicFx.SWINGS.has(style + "_spin") else style
		OrganicFx.swing(parent, pos, yaw, reach, key if OrganicFx.SWINGS.has(key) else "guardian", flip)
		return
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.global_position = pos + Vector3(0, 0.85, 0)
	holder.rotation.y = yaw
	var torus := TorusMesh.new()
	torus.inner_radius = reach * 0.78
	torus.outer_radius = reach
	torus.rings = 20
	torus.ring_segments = 3
	var arc := MeshInstance3D.new()
	arc.mesh = torus
	arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := LowPoly.unshaded(color)
	arc.material_override = mat
	arc.scale = Vector3(1, 0.15, 1)
	arc.rotation.z = 0.35 if flip else -0.35
	holder.add_child(arc)
	var tween := holder.create_tween()
	tween.set_parallel(true)
	tween.tween_property(holder, "rotation:y", yaw + (1.4 if flip else -1.4), 0.18)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.22)
	tween.chain().tween_callback(holder.queue_free)


## Moves a small glowing mesh along a straight line; the server decides hits.
static func projectile(parent: Node, kind: String, origin: Vector3, direction: Vector3, speed: float, reach: float) -> Node3D:
	if parent == null:
		return null
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.global_position = origin
	if direction.length_squared() > 0.0001:
		holder.look_at(origin + direction, Vector3.UP)
	var color := Color(0.6, 0.9, 1.0)
	var picked := kind in BasicFx.SHOTS
	if picked:
		color = BasicFx.shot(holder, kind)
		BasicFx.muzzle(parent, kind, origin, direction.normalized())
	match kind:
		"feather", "rune_feather", "sonar":
			color = load("res://scripts/combat/spirit_fx.gd").shot(holder, kind)
		"arrow":
			LowPoly.box(holder, LowPoly.material("#7a5a3c"), Vector3(0.04, 0.04, 0.62), Vector3.ZERO)
			LowPoly.box(holder, LowPoly.material("#cfd6da", 0.3), Vector3(0.07, 0.07, 0.12), Vector3(0, 0, -0.33), Vector3(0, 0, 45))
			LowPoly.box(holder, LowPoly.material("#e8e1d2"), Vector3(0.12, 0.012, 0.14), Vector3(0, 0, 0.26))
			color = Color(1.0, 0.95, 0.8)
		"bolt":
			var mesh := SphereMesh.new()
			mesh.radius = 0.16
			mesh.height = 0.32
			mesh.radial_segments = 6
			mesh.rings = 3
			var part := MeshInstance3D.new()
			part.mesh = mesh
			part.material_override = LowPoly.material(Color(0.4, 0.85, 1.0), 0.0, 0.3 if OrganicFx.enabled else 3.0)
			holder.add_child(part)
			LowPoly.box(holder, LowPoly.unshaded(Color(0.5, 0.9, 1.0, 0.35)), Vector3(0.12, 0.12, 0.7), Vector3(0, 0, 0.35))
			color = Color(0.55, 0.95, 1.0)
		"fire_bolt", "fire_orb", "thunder_bolt", "thunder_orb":
			var is_orb := kind.ends_with("_orb")
			var hot := kind.begins_with("fire")
			if is_orb and PowerModels.attach_spirit_sphere(holder, "fire" if hot else "thunder", 0.42, 4.2) != null:
				pass
			else:
				var size := 0.3 if is_orb else 0.17
				for layer: Array in [[size, Color(1.0, 0.5, 0.1) if hot else Color(1.0, 0.86, 0.3), 0.9],
						[size * 0.62, Color(1.0, 0.86, 0.42) if hot else Color(1.0, 1.0, 0.92), 1.0]]:
					var mesh := SphereMesh.new()
					mesh.radius = float(layer[0])
					mesh.height = float(layer[0]) * 2.0
					mesh.radial_segments = 8
					mesh.rings = 4
					var part := MeshInstance3D.new()
					part.mesh = mesh
					part.material_override = LowPoly.unshaded(Color(layer[1], float(layer[2])))
					part.position.z = -float(layer[0]) * 0.3
					holder.add_child(part)
			color = Color(1.0, 0.62, 0.2) if hot else Color(1.0, 0.93, 0.55)
		"orb":
			if PowerModels.attach_spirit_sphere(holder, "ice", 0.44, 4.0) == null:
				var mesh := SphereMesh.new()
				mesh.radius = 0.3
				mesh.height = 0.6
				mesh.radial_segments = 7
				mesh.rings = 4
				var part := MeshInstance3D.new()
				part.mesh = mesh
				part.material_override = LowPoly.material(Color(0.45, 0.72, 1.0), 0.0, 0.35 if OrganicFx.enabled else 3.5)
				holder.add_child(part)
			color = Color(0.62, 0.86, 1.0)
		"thorn":
			LowPoly.box(holder, LowPoly.material(Color(0.45, 0.85, 0.35), 0.0, 1.6), Vector3(0.1, 0.1, 0.42), Vector3.ZERO, Vector3(0, 0, 45))
			LowPoly.box(holder, LowPoly.material("#3d6b2c"), Vector3(0.18, 0.02, 0.16), Vector3(0, 0, 0.18), Vector3(0, 45, 0))
			color = Color(0.5, 1.0, 0.45)
		"necro_bolt", "necro_plague":
			var is_plague := kind == "necro_plague"
			var sz := 0.28 if is_plague else 0.16
			for layer: Array in [[sz, Color(0.24, 0.92, 0.68), 0.85], [sz * 0.58, Color(0.76, 1.0, 0.9), 1.0]]:
				var sm := SphereMesh.new()
				sm.radius = float(layer[0])
				sm.height = float(layer[0]) * 2.0
				sm.radial_segments = 7
				sm.rings = 4
				var part := MeshInstance3D.new()
				part.mesh = sm
				part.material_override = LowPoly.unshaded(Color(layer[1], float(layer[2])))
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(part)
			color = Color(0.32, 0.96, 0.72)
		"bullet", "bullet_hot":
			var hot := kind.ends_with("_hot")
			LowPoly.box(holder, LowPoly.unshaded(Color(1.0, 0.72, 0.28) if hot else Color(1.0, 0.86, 0.55)), Vector3(0.09, 0.09, 0.3), Vector3.ZERO)
			LowPoly.box(holder, LowPoly.unshaded(Color(1.0, 0.98, 0.9)), Vector3(0.1, 0.1, 0.12), Vector3(0, 0, -0.12))
			color = Color(1.0, 0.75, 0.35) if hot else Color(1.0, 0.92, 0.72)
		"quarrel", "quarrel_hot":
			LowPoly.box(holder, LowPoly.material("#6b4a30"), Vector3(0.045, 0.045, 0.36), Vector3.ZERO)
			LowPoly.box(holder, LowPoly.unshaded(Color(1.0, 0.76, 0.34)) if kind.ends_with("_hot") else LowPoly.material("#d8dee2", 0.3), Vector3(0.085, 0.085, 0.12), Vector3(0, 0, -0.2), Vector3(0, 0, 45))
			LowPoly.box(holder, LowPoly.material("#e8e1d2"), Vector3(0.12, 0.012, 0.1), Vector3(0, 0, 0.15))
			color = Color(1.0, 0.75, 0.35) if kind.ends_with("_hot") else Color(1.0, 0.95, 0.8)
		"tower_arrow":
			if PowerModels.spawn_pierce_lance(holder, 0.72) == null:
				LowPoly.box(holder, LowPoly.material("#6b4a30"), Vector3(0.05, 0.05, 0.7), Vector3.ZERO)
				LowPoly.box(holder, LowPoly.material(Color(1.0, 0.7, 0.3), 0.0, 2.0), Vector3(0.08, 0.08, 0.14), Vector3(0, 0, -0.36))
			color = Color(1.0, 0.75, 0.35)
	if OrganicFx.enabled and kind in ["bolt", "orb", "fire_bolt", "fire_orb", "thunder_bolt", "thunder_orb", "necro_bolt", "necro_plague"]:
		# Light-emitting shots cast no dark blot on the ground.
		for part in holder.get_children():
			if part is GeometryInstance3D:
				(part as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if picked:
		for part in holder.find_children("*", "GeometryInstance3D", true, false):
			(part as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	PowerInk.outline(holder)
	holder.set_meta("trail_color", color)
	if OrganicFx.enabled:
		# A ribbon trail that sheds sparks / motes / leaves along the flight.
		OrganicFx.trail(parent, holder, kind if OrganicFx.TRAILS.has(kind) else "arrow")
	var dir_norm := direction.normalized() if direction.length_squared() > 0.0001 else Vector3.FORWARD
	match kind:
		"arrow", "tower_arrow":
			EffekseerVfx.trail_cc0(holder, "trace_01", Color(color.r, color.g, color.b, 0.8), {
				"amount": 12, "lifetime": 0.18, "scale": 0.2, "offset": Vector3(0, 0, 0.22),
			})
			EffekseerVfx.burst_cc0(parent, "spark_01", origin, Color(color.r, color.g, color.b, 0.88), {
				"amount": 6, "lifetime": 0.22, "direction": dir_norm, "spread": 20.0,
				"speed_min": 3.0, "speed_max": 6.5, "scale": 0.24, "gravity": Vector3.ZERO,
			})
		"bolt", "orb":
			EffekseerVfx.trail_cc0(holder, "spark_04", Color(color.r, color.g, color.b, 0.92), {
				"amount": 16, "lifetime": 0.24, "scale": 0.3 if kind == "orb" else 0.22, "offset": Vector3(0, 0, 0.12),
			})
			OrganicFx.dust(parent, origin - Vector3(0, 0.08, 0), 3, 0.15, Color("#cfeafa"), 0.9, 0.4)
		"fire_bolt", "fire_orb":
			var puff := 0.42 if kind == "fire_orb" else 0.26
			var shed := holder.create_tween().set_loops()
			shed.tween_callback(func() -> void: OrganicFx.fire(parent, holder.global_position, -dir_norm, 1, 0.8, puff, 0.5, 1.0))
			shed.tween_interval(0.02)
			OrganicFx.fire(parent, origin, dir_norm, 4, 2.6, 0.22, 0.35, 0.6)
		"thunder_bolt", "thunder_orb":
			EffekseerVfx.trail_cc0(holder, "spark_05", Color(1.0, 0.95, 0.65, 0.95), {
				"amount": 14, "lifetime": 0.16, "scale": 0.8 if kind == "thunder_orb" else 0.5, "offset": Vector3(0, 0, 0.1),
			})
		"necro_bolt":
			OrganicFx.embers(parent, origin, Color("#61ffdf"), 6, 1.6, 0.55)
	var travel := reach / maxf(speed, 0.1)
	var end_pos := origin + dir_norm * reach
	var tween := holder.create_tween()
	tween.tween_method(func(k: float) -> void:
		var p := origin.lerp(end_pos, k)
		p.y = maxf(p.y, WorldTerrain.height_at(p.x, p.z) + 0.35)      # rente à duna, nunca por dentro dela
		holder.global_position = p, 0.0, 1.0, travel)
	tween.tween_callback(func() -> void:
		if kind == "necro_bolt":
			OrganicFx.sparks(parent, holder.global_position, -dir_norm, Color("#7efff0"), 8, 3.8, 0.75, -3.0)
		if kind in ["bolt", "orb", "fire_bolt", "fire_orb", "thunder_bolt", "thunder_orb"]:
			EffekseerVfx.burst_cc0(parent, "spark_04", holder.global_position, color, {
				"amount": 10, "lifetime": 0.32, "direction": Vector3.UP, "spread": 85.0,
				"speed_min": 2.2, "speed_max": 5.5, "scale": 0.34,
			})
		holder.queue_free())
	return holder

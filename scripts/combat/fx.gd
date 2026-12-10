extends RefCounted
## Local-only visual effects. They are created on every peer from RPC events
## and never affect gameplay.

const LowPoly = preload("res://scripts/core/low_poly.gd")

const COLORS := {
	"damage": Color(1.0, 0.92, 0.55),
	"crit": Color(1.0, 0.55, 0.2),
	"hurt": Color(1.0, 0.35, 0.3),
	"heal": Color(0.5, 1.0, 0.55),
	"wood": Color(0.86, 0.66, 0.42),
	"stone": Color(0.78, 0.82, 0.88),
	"essence": Color(0.78, 0.55, 1.0),
	"info": Color(0.95, 0.95, 0.9),
}


static func floating_text(parent: Node, pos: Vector3, text: String, color: Color, size := 46) -> void:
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
static func slash(parent: Node, pos: Vector3, yaw: float, reach: float, color: Color, flip := false) -> void:
	if parent == null:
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
	match kind:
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
			part.material_override = LowPoly.material(Color(0.55, 0.95, 1.0), 0.0, 3.0)
			holder.add_child(part)
			LowPoly.box(holder, LowPoly.unshaded(Color(0.5, 0.9, 1.0, 0.35)), Vector3(0.12, 0.12, 0.7), Vector3(0, 0, 0.35))
			color = Color(0.55, 0.95, 1.0)
		"orb":
			var mesh := SphereMesh.new()
			mesh.radius = 0.3
			mesh.height = 0.6
			mesh.radial_segments = 7
			mesh.rings = 4
			var part := MeshInstance3D.new()
			part.mesh = mesh
			part.material_override = LowPoly.material(Color(0.62, 0.86, 1.0), 0.0, 3.5)
			holder.add_child(part)
			color = Color(0.62, 0.86, 1.0)
		"thorn":
			LowPoly.box(holder, LowPoly.material(Color(0.45, 0.85, 0.35), 0.0, 1.6), Vector3(0.1, 0.1, 0.42), Vector3.ZERO, Vector3(0, 0, 45))
			LowPoly.box(holder, LowPoly.material("#3d6b2c"), Vector3(0.18, 0.02, 0.16), Vector3(0, 0, 0.18), Vector3(0, 45, 0))
			color = Color(0.5, 1.0, 0.45)
		"tower_arrow":
			LowPoly.box(holder, LowPoly.material("#6b4a30"), Vector3(0.05, 0.05, 0.7), Vector3.ZERO)
			LowPoly.box(holder, LowPoly.material(Color(1.0, 0.7, 0.3), 0.0, 2.0), Vector3(0.08, 0.08, 0.14), Vector3(0, 0, -0.36))
			color = Color(1.0, 0.75, 0.35)
	holder.set_meta("trail_color", color)
	var travel := reach / maxf(speed, 0.1)
	var tween := holder.create_tween()
	tween.tween_property(holder, "global_position", origin + direction.normalized() * reach, travel)
	tween.tween_callback(holder.queue_free)
	return holder

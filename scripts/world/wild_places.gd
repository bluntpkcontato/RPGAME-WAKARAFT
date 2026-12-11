extends RefCounted
## Small hand-shaped places scattered over the wilds, so walking the map
## turns up something to look at: an abandoned camp, a stone circle, an old
## well, a broken cart, a roadside shrine, a fairy ring, beehives, a ruined
## hut and a woodcutter's clearing. Purely decorative (no loot, no network);
## the solid parts get colliders so players walk around them.

const LowPoly = preload("res://scripts/core/low_poly.gd")
const KIT := "res://assets/third_party/kenney/"

## Name, wanted position, clear radius. Wilds moves each one to the nearest
## free ground and keeps vegetation out of the radius.
const PLACES := [
	["abandoned_camp", Vector3(-82, 0, -58), 6.0],
	["stone_circle", Vector3(70, 0, 8), 7.5],
	["old_well", Vector3(-70, 0, 62), 4.0],
	["broken_cart", Vector3(58, 0, 80), 4.5],
	["shrine", Vector3(-20, 0, -70), 4.0],
	["fairy_ring", Vector3(-118, 0, -100), 4.0],
	["beehives", Vector3(-118, 0, 44), 5.0],
	["ruined_hut", Vector3(128, 0, 0), 6.5],
	["woodcutter", Vector3(-20, 0, 118), 6.0],
	["stone_circle", Vector3(-128, 0, 112), 7.5],
	["abandoned_camp", Vector3(80, 0, 128), 6.0],
	["shrine", Vector3(124, 0, 62), 4.0],
	["fairy_ring", Vector3(40, 0, -120), 4.0],
	["old_well", Vector3(130, 0, -48), 4.0],
]

var _root: Node3D
var _body: StaticBody3D
var _rng := RandomNumberGenerator.new()
var _stone := LowPoly.material("#62666b")
var _moss := LowPoly.material("#5f7c3a")
var _wood := LowPoly.material("#6b4a33")
var _old_wood := LowPoly.material("#7d6a55")
var _cloth := LowPoly.material("#a65a3f")


func _init(root: Node3D, seed_value: int) -> void:
	_root = root
	_rng.seed = seed_value
	_body = StaticBody3D.new()
	_body.name = "PlaceColliders"
	_body.collision_mask = 0
	root.add_child(_body)


func build(kind: String, at: Vector3) -> Node3D:
	var place := Node3D.new()
	place.name = "Place_%s_%d_%d" % [kind, int(at.x), int(at.z)]
	place.position = at
	place.rotation.y = _rng.randf() * TAU
	_root.add_child(place)
	call("_" + kind, place)
	return place


# --- Places -----------------------------------------------------------------------

func _abandoned_camp(p: Node3D) -> void:
	var tent := _glb(p, "survival-kit/tent.glb", Vector3(-1.8, 0, -0.8), 1.0, 0.3)
	tent.rotation_degrees.z = 5.0  # sagging, half collapsed
	var canvas := _glb(p, "survival-kit/tent-canvas.glb", Vector3(-1.8, 0, -0.8), 1.0, 0.3)
	canvas.rotation_degrees.z = 5.0
	_solid(p, Vector3(-1.6, 0, -0.6), 1.1)
	_glb(p, "survival-kit/campfire-pit.glb", Vector3(0.9, 0, 0.6), 1.2, 0.0)
	_glb(p, "survival-kit/bedroll.glb", Vector3(1.0, 0.01, -1.4), 1.2, 1.2)
	_glb(p, "survival-kit/tree-log.glb", Vector3(2.4, 0, 1.4), 0.7, 1.9)
	_glb(p, "survival-kit/resource-wood.glb", Vector3(-0.4, 0, 2.0), 1.0, 0.6)
	# A rusty pot lying on its side and a torn banner on a pole.
	LowPoly.limb(p, LowPoly.material("#4a4038", 0.3), Vector3(0.2, 0.14, 1.4), Vector3(0.5, 0.18, 1.2), 0.15, 0.13, 7)
	LowPoly.box(p, _wood, Vector3(0.08, 2.0, 0.08), Vector3(-3.0, 1.0, 1.0), Vector3(0, 0, 4))
	LowPoly.box(p, _cloth, Vector3(0.6, 0.45, 0.03), Vector3(-2.7, 1.65, 1.0), Vector3(0, 0, -6))


func _stone_circle(p: Node3D) -> void:
	var count := 9
	for i in count:
		var angle := float(i) / count * TAU
		var at := Vector3(cos(angle) * 4.6, 0, sin(angle) * 4.6)
		if i == 3:
			# One stone has fallen over.
			LowPoly.box(p, _stone, Vector3(1.9, 0.55, 0.7), at + Vector3(0, 0.27, 0), Vector3(0, rad_to_deg(-angle), 4))
			LowPoly.box(p, _moss, Vector3(1.4, 0.06, 0.6), at + Vector3(0, 0.56, 0), Vector3(0, rad_to_deg(-angle), 4))
			continue
		var h := _rng.randf_range(1.5, 2.4)
		LowPoly.box(p, _stone, Vector3(0.75, h, 0.5), at + Vector3(0, h * 0.5 - 0.05, 0), Vector3(_rng.randf_range(-5, 5), rad_to_deg(-angle) + 90.0, _rng.randf_range(-6, 6)))
		LowPoly.box(p, _moss, Vector3(0.78, 0.12, 0.53), at + Vector3(0, h - 0.08, 0), Vector3(0, rad_to_deg(-angle) + 90.0, 0))
		_solid(p, at, 0.45)
	# Altar stone with a faint rune glow.
	LowPoly.box(p, _stone, Vector3(1.4, 0.5, 0.9), Vector3(0, 0.25, 0))
	LowPoly.box(p, LowPoly.material("#7fe0d0", 0.0, 1.6), Vector3(0.5, 0.02, 0.12), Vector3(0, 0.51, 0))
	_solid(p, Vector3.ZERO, 0.7)


func _old_well(p: Node3D) -> void:
	var ring := 10
	for i in ring:
		var angle := float(i) / ring * TAU
		LowPoly.box(p, _stone, Vector3(0.55, 0.75, 0.3), Vector3(cos(angle) * 0.85, 0.37, sin(angle) * 0.85), Vector3(0, rad_to_deg(-angle) + 90.0, 0))
	var water := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.72
	disc.bottom_radius = 0.72
	disc.height = 0.02
	water.mesh = disc
	water.position = Vector3(0, 0.45, 0)
	water.material_override = LowPoly.material("#1f3a44", 0.2)
	p.add_child(water)
	for side: float in [-1.0, 1.0]:
		LowPoly.box(p, _wood, Vector3(0.12, 1.7, 0.12), Vector3(side * 0.95, 0.85, 0))
	LowPoly.limb(p, _wood, Vector3(-1.0, 1.55, 0), Vector3(1.0, 1.55, 0), 0.06, 0.06, 6)
	LowPoly.box(p, LowPoly.material("#5a3e2c"), Vector3(1.0, 0.08, 1.0), Vector3(-0.35, 1.85, 0), Vector3(0, 0, 28))
	LowPoly.box(p, LowPoly.material("#5a3e2c"), Vector3(1.0, 0.08, 1.0), Vector3(0.35, 1.85, 0), Vector3(0, 0, -28))
	LowPoly.limb(p, _old_wood, Vector3(0.1, 1.55, 0), Vector3(0.1, 0.95, 0), 0.01, 0.01, 3)
	LowPoly.limb(p, _old_wood, Vector3(0.1, 0.95, 0), Vector3(0.1, 0.72, 0), 0.12, 0.1, 6)
	_solid(p, Vector3.ZERO, 1.1)


func _broken_cart(p: Node3D) -> void:
	# Tilted bed: one wheel lost, the axle in the grass.
	LowPoly.box(p, _old_wood, Vector3(2.4, 0.12, 1.3), Vector3(0, 0.55, 0), Vector3(0, 0, -14))
	for side: float in [-1.0, 1.0]:
		LowPoly.box(p, _old_wood, Vector3(2.4, 0.35, 0.08), Vector3(0, 0.75, side * 0.62), Vector3(0, 0, -14))
	_wheel(p, Vector3(0.7, 0.55, 0.72), 0.0)
	_wheel(p, Vector3(-1.9, 0.08, -1.2), 90.0)  # the lost wheel, flat on the ground
	LowPoly.limb(p, _wood, Vector3(1.2, 0.85, 0), Vector3(2.8, 0.1, 0.2), 0.05, 0.05, 5)
	_glb(p, "survival-kit/resource-wood.glb", Vector3(-0.4, 0.7, 0.1), 0.8, 0.5)
	_glb(p, "survival-kit/resource-planks.glb", Vector3(-0.8, 0, 1.4), 0.9, 1.1)
	_solid(p, Vector3.ZERO, 1.3)


func _wheel(p: Node3D, at: Vector3, lie: float) -> void:
	var holder := Node3D.new()
	holder.position = at
	holder.rotation_degrees.x = lie
	p.add_child(holder)
	for i in 8:
		var a0 := TAU * i / 8.0
		var a1 := TAU * (i + 1) / 8.0
		LowPoly.limb(holder, _wood, Vector3(cos(a0) * 0.5, sin(a0) * 0.5, 0), Vector3(cos(a1) * 0.5, sin(a1) * 0.5, 0), 0.05, 0.05, 4)
		if i % 2 == 0:
			LowPoly.limb(holder, _old_wood, Vector3.ZERO, Vector3(cos(a0) * 0.5, sin(a0) * 0.5, 0), 0.025, 0.025, 4)


func _shrine(p: Node3D) -> void:
	LowPoly.box(p, _stone, Vector3(1.2, 0.3, 1.0), Vector3(0, 0.15, 0))
	LowPoly.box(p, _stone, Vector3(0.55, 1.2, 0.4), Vector3(0, 0.9, 0))
	LowPoly.box(p, _stone, Vector3(0.85, 0.16, 0.6), Vector3(0, 1.55, 0))
	LowPoly.box(p, LowPoly.material("#ffcf7a", 0.0, 1.4), Vector3(0.18, 0.18, 0.05), Vector3(0, 1.1, 0.21))
	# Offerings: candles, flowers, a bowl of berries.
	for i in 3:
		var at := Vector3(-0.35 + 0.35 * i, 0.38, 0.32)
		LowPoly.box(p, LowPoly.material("#efe6cf"), Vector3(0.06, 0.14 + 0.05 * i, 0.06), at)
		LowPoly.box(p, LowPoly.material("#ffb257", 0.0, 2.0), Vector3(0.03, 0.05, 0.03), at + Vector3(0, 0.1 + 0.025 * i, 0))
	LowPoly.limb(p, LowPoly.material("#9b6b44"), Vector3(0.45, 0.3, -0.1), Vector3(0.45, 0.38, -0.1), 0.12, 0.15, 8)
	for i in 5:
		LowPoly.box(p, LowPoly.material("#c4334a"), Vector3(0.05, 0.05, 0.05), Vector3(0.42 + 0.04 * (i % 3), 0.41, -0.12 + 0.04 * (i / 3)))
	var light := OmniLight3D.new()
	light.position = Vector3(0, 0.9, 0.5)
	light.light_color = Color("#ffc27a")
	light.light_energy = 0.7
	light.omni_range = 3.5
	p.add_child(light)
	_solid(p, Vector3.ZERO, 0.6)


func _fairy_ring(p: Node3D) -> void:
	var stem := LowPoly.material("#eadfcb")
	var caps := [LowPoly.material("#c9443a"), LowPoly.material("#b8743f"), LowPoly.material("#d9c7a5")]
	var glow := LowPoly.material("#bff2ff", 0.0, 1.4)
	for i in 26:
		var angle := float(i) / 26.0 * TAU + _rng.randf_range(-0.06, 0.06)
		var r := 2.4 + _rng.randf_range(-0.2, 0.2)
		var at := Vector3(cos(angle) * r, 0, sin(angle) * r)
		var h := _rng.randf_range(0.2, 0.42)
		var w := _rng.randf_range(0.17, 0.26)
		LowPoly.limb(p, stem, at, at + Vector3(0, h, 0), 0.05, 0.04, 6)
		LowPoly.limb(p, glow if i % 5 == 0 else caps[i % 3], at + Vector3(0, h - 0.03, 0), at + Vector3(0, h + 0.1, 0), w, 0.04, 7)
		if i % 3 == 0:
			var small := at + Vector3(_rng.randf_range(-0.25, 0.25), 0, _rng.randf_range(-0.25, 0.25))
			LowPoly.limb(p, stem, small, small + Vector3(0, 0.12, 0), 0.03, 0.025, 5)
			LowPoly.limb(p, caps[(i + 1) % 3], small + Vector3(0, 0.1, 0), small + Vector3(0, 0.16, 0), 0.09, 0.02, 6)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 0.4, 0)
	light.light_color = Color("#9fe8ff")
	light.light_energy = 0.5
	light.omni_range = 4.0
	p.add_child(light)


func _beehives(p: Node3D) -> void:
	var straw := LowPoly.material("#c89b4a")
	var straw_dark := LowPoly.material("#a87d38")
	for i in 3:
		var at := Vector3(-1.4 + 1.4 * i, 0, _rng.randf_range(-0.3, 0.3))
		LowPoly.box(p, _old_wood, Vector3(0.7, 0.4, 0.7), at + Vector3(0, 0.2, 0))
		# Woven skep: stacked rings shrinking to the top.
		for k in 5:
			var r := 0.36 - k * 0.06
			LowPoly.limb(p, straw if k % 2 == 0 else straw_dark, at + Vector3(0, 0.42 + k * 0.11, 0), at + Vector3(0, 0.53 + k * 0.11, 0), r, r - 0.04, 8)
		LowPoly.box(p, LowPoly.material("#2c2016"), Vector3(0.12, 0.08, 0.04), at + Vector3(0, 0.5, 0.34))
		_solid(p, at, 0.45)
	_solid_model(p, _glb(p, "survival-kit/fence.glb", Vector3(0, 0, -1.6), 1.3, 0.0))
	_solid_model(p, _glb(p, "survival-kit/fence.glb", Vector3(2.6, 0, -1.6), 1.3, 0.0))


func _ruined_hut(p: Node3D) -> void:
	var wall := _glb(p, "fantasy-town-kit/wall.glb", Vector3(0, 0, -1.6), 1.6, 0.0)
	wall.rotation_degrees.z = -3.0
	# Each standing piece blocks along its whole width, not just a post in
	# the middle (the wall ends used to let heroes and arrows through).
	_solid_model(p, wall)
	_solid_model(p, _glb(p, "fantasy-town-kit/wall-window-shutters.glb", Vector3(-1.6, 0, 0), 1.6, PI * 0.5))
	_solid_model(p, _glb(p, "fantasy-town-kit/chimney.glb", Vector3(1.4, 0, -1.4), 1.4, 0.0))
	# Rubble, a fallen beam and weeds where the floor was.
	for i in 7:
		var at := Vector3(_rng.randf_range(-0.8, 2.2), 0.1, _rng.randf_range(-0.6, 2.0))
		LowPoly.box(p, _stone, Vector3(0.3, 0.2, 0.25) * _rng.randf_range(0.7, 1.4), at, Vector3(0, _rng.randf() * 90.0, _rng.randf_range(-10, 10)))
	LowPoly.box(p, _old_wood, Vector3(3.2, 0.18, 0.18), Vector3(0.4, 0.35, 0.4), Vector3(0, 30, 12))


func _woodcutter(p: Node3D) -> void:
	for i in 5:
		var angle := float(i) / 5.0 * TAU + _rng.randf_range(-0.3, 0.3)
		_glb(p, "nature-kit/stump_round.glb", Vector3(cos(angle) * 3.2, 0, sin(angle) * 3.2), _rng.randf_range(3.2, 4.4), _rng.randf() * TAU)
	var block := _glb(p, "nature-kit/stump_round.glb", Vector3.ZERO, 4.2, 0.0)
	block.name = "ChoppingBlock"
	var axe := _glb(p, "survival-kit/tool-axe.glb", Vector3(0.05, 0.5, 0), 0.9, 0.4)
	axe.rotation_degrees.z = 35.0
	_glb(p, "survival-kit/resource-wood.glb", Vector3(1.4, 0, 0.6), 1.3, 0.2)
	_glb(p, "survival-kit/resource-wood.glb", Vector3(1.5, 0.3, 0.65), 1.2, 0.5)
	_glb(p, "survival-kit/tree-log.glb", Vector3(-1.6, 0, 1.0), 0.75, 1.1)
	_solid(p, Vector3(1.45, 0, 0.6), 0.6)


# --- Helpers ----------------------------------------------------------------------

func _glb(p: Node3D, path: String, at: Vector3, size: float, yaw: float) -> Node3D:
	var scene := load(KIT + path) as PackedScene
	if scene == null:
		push_warning("Wild place model missing: " + path)
		var stand_in := Node3D.new()
		p.add_child(stand_in)
		return stand_in
	var model := scene.instantiate() as Node3D
	model.position = at
	# The Kenney kits are modelled at about a third of our scale.
	var kit_scale := 2.6 if path.begins_with("survival-kit") else (2.3 if path.begins_with("fantasy") else 1.0)
	model.scale = Vector3.ONE * size * kit_scale
	model.rotation.y = yaw
	p.add_child(model)
	return model


## A box collider fitted to everything a model draws, turned and scaled
## like the model (scale is baked into the box, never put on the shape).
func _solid_model(p: Node3D, model: Node3D) -> void:
	var bounds := _model_bounds(model, Transform3D.IDENTITY)
	if bounds.size == Vector3.ZERO:
		return
	var frame := p.transform * model.transform
	var shape := BoxShape3D.new()
	shape.size = (bounds.size * frame.basis.get_scale()).max(Vector3.ONE * 0.1)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.transform = Transform3D(frame.basis.orthonormalized(), frame * bounds.get_center())
	_body.add_child(col)


static func _model_bounds(node: Node, frame: Transform3D) -> AABB:
	var bounds := AABB()
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		bounds = frame * (node as MeshInstance3D).mesh.get_aabb()
	for child in node.get_children():
		if child is Node3D:
			var sub := _model_bounds(child, frame * (child as Node3D).transform)
			if sub.size != Vector3.ZERO:
				bounds = sub if bounds.size == Vector3.ZERO else bounds.merge(sub)
	return bounds


func _solid(p: Node3D, local: Vector3, radius: float) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = 1.8
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = p.transform * local + Vector3(0, 0.9, 0)
	_body.add_child(col)

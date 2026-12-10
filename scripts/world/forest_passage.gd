@tool
extends Node3D
## "Passagem da Floresta / Forest Passage": the stretch of trail from the camp
## fire to the north forest gate. Builds a mossy ruined stone arch over the
## trail, a warm lantern post marking the passage, stones on the trail bends,
## flagstones near the arch and grouped grass and flowers along the edges.
##
## Everything is procedural and rebuilt from the exported values, so palette,
## light and vegetation density can be tuned in the Inspector (select
## StarterClearing/ForestPassage in scenes/world/starter_clearing.tscn) or here.
## Only the arch pillars, the ruin walls and the lantern post collide; nothing
## is placed on the walkable trail itself.

const MeshBuilder = preload("res://scripts/world/woodland_meshes.gd")
const Woodland = preload("res://scripts/world/woodland.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const PassageNatureAssets = preload("res://scripts/world/nature_assets.gd")
const Stylized = preload("res://scripts/world/stylized_nature.gd")
const ResourceNode = preload("res://scripts/world/resource_node.gd")

@export var world_seed := 7310

@export_group("Palette / Paleta")
@export var stone_color := Color("#7a7469")
@export var stone_shade := Color("#5a564f")
@export var moss_color := Color("#5a7a37")
@export var wood_color := Color("#4a3424")
@export var iron_color := Color("#2c2a29")
@export var banner_color := Color("#8c2b25")
@export var emblem_color := Color("#e0b553")
@export var grass_color := Color("#3f6a2c")
@export var grass_tip_color := Color("#9cb257")
@export var flower_colors := PackedColorArray([Color("#f3ecd6"), Color("#f2c84b"), Color("#c7a3e6"), Color("#e88268")])

@export_group("Light / Luz")
@export var lantern_color := Color(1.0, 0.64, 0.3)
@export var lantern_day_energy := 0.35
@export var lantern_night_energy := 2.6
@export var lantern_range := 7.5
@export var candle_glow := 2.2

@export_group("Vegetation / Vegetação")
## Grass clusters along the trail edges (0 = none, 1 = default, 2 = lush).
@export_range(0.0, 2.0, 0.05) var grass_density := 1.6
@export_range(0.0, 2.0, 0.05) var flower_density := 1.5
@export_range(0.0, 2.0, 0.05) var shrub_density := 1.35
@export_range(0.0, 2.0, 0.05) var stone_density := 1.0

@export_group("Layout")
@export var trail_path: NodePath = ^"../DirtTrail"
## Trail centerline points covered by this stretch (fire end, forest end).
@export var trail_from := 4
@export var trail_to := 7
@export var arch_center := Vector3(-0.35, 0, -12.0)
@export var arch_span := 4.4
@export var lantern_position := Vector3(2.5, 0, -8.5)

var _rng := RandomNumberGenerator.new()
var _mats: Dictionary = {}
var _colliders: StaticBody3D
var _line := PackedVector3Array()
var _widths := PackedFloat32Array()
var _blockers: Array = [] # [Vector2 a, Vector2 b, radius]
var _lantern_light: OmniLight3D
var _glow_mats: Array[StandardMaterial3D] = []
var _night := 0.0


func _ready() -> void:
	add_to_group("night_lights")
	rebuild()


## Rebuilds everything from the exported values.
func rebuild() -> void:
	for child in get_children():
		child.queue_free()
	_mats.clear()
	_glow_mats.clear()
	_rng.seed = world_seed
	_colliders = StaticBody3D.new()
	_colliders.name = "PassageColliders"
	_colliders.collision_mask = 0
	add_child(_colliders)
	_read_trail()
	_collect_blockers()
	_build_arch()
	_build_lantern()
	_build_bend_stones()
	_build_flagstones()
	_build_vegetation()
	set_night(_night)


## 0 = full day, 1 = deep night. Called by DayNight through the
## "night_lights" group.
func set_night(amount: float) -> void:
	_night = amount
	if is_instance_valid(_lantern_light):
		_lantern_light.light_energy = lerpf(lantern_day_energy, lantern_night_energy, amount)
	for mat in _glow_mats:
		mat.emission_energy_multiplier = lerpf(candle_glow * 0.45, candle_glow, amount)


# --- Trail helpers -----------------------------------------------------------

func _read_trail() -> void:
	_line = PackedVector3Array()
	_widths = PackedFloat32Array()
	var trail := get_node_or_null(trail_path)
	if trail == null:
		return
	var points: PackedVector3Array = trail.get("centerline")
	var widths: PackedFloat32Array = trail.get("half_widths")
	if points.size() != widths.size():
		return
	_line = points
	_widths = widths


## Distance from p to the trail and the trail half width there.
func _trail_info(p: Vector2) -> Vector2:
	var best := INF
	var width := 1.5
	for i in _line.size() - 1:
		var a := Vector2(_line[i].x, _line[i].z)
		var b := Vector2(_line[i + 1].x, _line[i + 1].z)
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best:
			best = d
			width = lerpf(_widths[i], _widths[i + 1], t)
	return Vector2(best, width)


func _trail_tangent_at(p: Vector2) -> Vector2:
	var best := INF
	var tangent := Vector2(0, -1)
	for i in _line.size() - 1:
		var a := Vector2(_line[i].x, _line[i].z)
		var b := Vector2(_line[i + 1].x, _line[i + 1].z)
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best:
			best = d
			tangent = ab.normalized()
	return tangent


func _collect_blockers() -> void:
	_blockers.clear()
	for spot: Vector2 in Woodland.TREE_SPOTS:
		_blockers.append([spot, spot, 0.9])
	for spot: Vector2 in Woodland.BOULDER_SPOTS:
		_blockers.append([spot, spot, 1.2])
	# The camp has no fixed build spots any more: only keep the campfire clear.
	var hearth := Vector2(GameData.HEARTH_POS.x, GameData.HEARTH_POS.z)
	_blockers.append([hearth, hearth, 1.6])
	var arch := Vector2(arch_center.x, arch_center.z)
	_blockers.append([arch, arch, 0.6])
	_blockers.append([Vector2(lantern_position.x, lantern_position.z), Vector2(lantern_position.x, lantern_position.z), 0.6])


func _blocked(p: Vector2, extra := 0.0) -> bool:
	for blocker: Array in _blockers:
		var a: Vector2 = blocker[0]
		var b: Vector2 = blocker[1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		if p.distance_to(a + ab * t) < float(blocker[2]) + extra:
			return true
	return false


# --- Materials ---------------------------------------------------------------

func _mat(key: String, color: Color, emission := 0.0, double_sided := false) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission
		_glow_mats.append(mat)
	if double_sided:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[key] = mat
	return mat


func _vertex_mat(key: String, tint := Color.WHITE, double_sided := false) -> StandardMaterial3D:
	var mat := _mat(key, tint, 0.0, double_sided)
	mat.vertex_color_use_as_albedo = true
	return mat


func _stone_mat(variant: int) -> StandardMaterial3D:
	var tones := [stone_color, stone_color.lerp(stone_shade, 0.5), stone_shade, stone_color.lightened(0.06)]
	return _mat("stone%d" % variant, tones[variant % tones.size()])


# --- Mesh helpers ------------------------------------------------------------

## A box with chamfered vertical and horizontal edges (bevelled stone block).
## center is the block's middle.
func _block(parent: Node3D, mat: Material, size: Vector3, center: Vector3, euler_deg := Vector3.ZERO) -> MeshInstance3D:
	var hw := size.x * 0.5
	var hd := size.z * 0.5
	var h := size.y
	var b := minf(0.075, minf(hw, minf(hd, h * 0.5)) * 0.3)
	var rings := [[0.0, b], [b, 0.0], [h - b, 0.0], [h, b]]
	var v := PackedVector3Array()
	for ring: Array in rings:
		var y: float = ring[0] - h * 0.5
		var w: float = hw - ring[1]
		var d: float = hd - ring[1]
		for corner: Vector2 in [
			Vector2(w - b, -d), Vector2(w, -(d - b)), Vector2(w, d - b), Vector2(w - b, d),
			Vector2(-(w - b), d), Vector2(-w, d - b), Vector2(-w, -(d - b)), Vector2(-(w - b), -d),
		]:
			v.append(Vector3(corner.x, y, corner.y))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var sides := 8
	for row in rings.size() - 1:
		for side in sides:
			var a := row * sides + side
			var n := row * sides + (side + 1) % sides
			_tri(st, v[a], v[n], v[a + sides])
			_tri(st, v[n], v[n + sides], v[a + sides])
	var top := (rings.size() - 1) * sides
	for side in sides:
		var next := (side + 1) % sides
		_tri(st, Vector3(0, -h * 0.5, 0), v[next], v[side])
		_tri(st, Vector3(0, h * 0.5, 0), v[top + side], v[top + next])
	st.generate_normals()
	var part := MeshInstance3D.new()
	part.mesh = st.commit()
	part.material_override = mat
	part.position = center
	part.rotation_degrees = euler_deg
	parent.add_child(part)
	return part


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


func _collider(size: Vector3, center: Vector3, yaw: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = center
	collider.rotation.y = yaw
	_colliders.add_child(collider)


func _jitter(amount: float) -> float:
	return _rng.randf_range(-amount, amount)


# --- Arch --------------------------------------------------------------------

func _build_arch() -> void:
	var root := Node3D.new()
	root.name = "RuinArch"
	add_child(root)
	# Local X runs across the trail; local +Z points back toward the camp.
	var tangent := _trail_tangent_at(Vector2(arch_center.x, arch_center.z))
	var yaw := atan2(-tangent.x, -tangent.y)
	root.position = arch_center
	root.rotation.y = yaw

	var moss := _mat("moss", moss_color)
	var moss_dark := _mat("moss_dark", moss_color.darkened(0.25))
	var half := arch_span * 0.5
	var block_h := 0.62
	var plinth_h := 0.34
	var pillar_top := plinth_h + block_h * 4.0
	for side: float in [-1.0, 1.0]:
		var x := side * half
		_block(root, _stone_mat(2), Vector3(1.0, plinth_h, 1.0), Vector3(x, plinth_h * 0.5, 0), Vector3(0, _jitter(3), 0))
		for i in 4:
			var y := plinth_h + block_h * (i + 0.5)
			var weathered := side > 0.0 and i == 3
			_block(root, _stone_mat(i + int(side > 0.0)), Vector3(0.76, block_h - 0.02, 0.76),
				Vector3(x + _jitter(0.035) + (0.05 if weathered else 0.0), y, _jitter(0.035)),
				Vector3(0, _jitter(4.0) + (6.0 if weathered else 0.0), (2.5 if weathered else 0.0)))
		# Corbel under the lintel.
		_block(root, _stone_mat(1), Vector3(0.5, 0.26, 0.82), Vector3(x - side * 0.5, pillar_top - 0.13, 0))
		# Moss creeping up the base.
		_block(root, moss_dark, Vector3(1.04, 0.1, 1.04), Vector3(x, plinth_h + 0.02, 0))
		_block(root, moss, Vector3(0.45, 0.5, 0.06), Vector3(x + _jitter(0.15), plinth_h + 0.3, 0.4), Vector3(0, 0, _jitter(8)))
		_collider(Vector3(1.0, pillar_top + 0.6, 1.0), root.transform * Vector3(x, (pillar_top + 0.6) * 0.5, 0), yaw)

	# Lintel: two long blocks and a raised keystone; the right one has slipped.
	var total := arch_span + 0.76
	var key_w := 0.74
	var part_w := (total - key_w) * 0.5
	var lintel_y := pillar_top + 0.3
	_block(root, _stone_mat(0), Vector3(part_w, 0.58, 0.8), Vector3(-(key_w + part_w) * 0.5, lintel_y, 0))
	_block(root, _stone_mat(3), Vector3(part_w, 0.58, 0.8), Vector3((key_w + part_w) * 0.5, lintel_y - 0.05, 0.02), Vector3(0, 2, -3.0))
	_block(root, _stone_mat(1), Vector3(key_w, 0.74, 0.9), Vector3(0, lintel_y + 0.06, 0))
	# Moss caps and hanging strands on the lintel.
	_block(root, moss, Vector3(part_w * 0.8, 0.1, 0.62), Vector3(-(key_w + part_w) * 0.5 - 0.1, lintel_y + 0.33, 0))
	_block(root, moss, Vector3(key_w * 0.7, 0.1, 0.7), Vector3(0.05, lintel_y + 0.47, 0))
	for i in 5:
		var sx := _rng.randf_range(-total * 0.45, total * 0.45)
		var length := _rng.randf_range(0.25, 0.6)
		var face: float = 1.0 if i % 2 == 0 else -1.0
		_block(root, moss if i % 3 else moss_dark, Vector3(0.12, length, 0.05), Vector3(sx, lintel_y - 0.25 - length * 0.5 + 0.2, face * 0.42))

	# Faded banner on the camp-facing side of the left pillar.
	var banner := _mat("banner", banner_color, 0.0, true)
	var emblem := _mat("emblem", emblem_color)
	var cloth := _block(root, banner, Vector3(0.46, 1.05, 0.03), Vector3(-half, plinth_h + block_h * 2.6, 0.4))
	cloth.rotation_degrees = Vector3(-3, 0, 0)
	_block(root, banner, Vector3(0.2, 0.22, 0.03), Vector3(-half - 0.12, plinth_h + block_h * 2.6 - 0.62, 0.41), Vector3(0, 0, 45))
	_block(root, banner, Vector3(0.2, 0.22, 0.03), Vector3(-half + 0.12, plinth_h + block_h * 2.6 - 0.62, 0.41), Vector3(0, 0, 45))
	_block(root, emblem, Vector3(0.16, 0.16, 0.02), Vector3(-half, plinth_h + block_h * 2.75, 0.425), Vector3(0, 0, 45))
	_block(root, _mat("wood", wood_color), Vector3(0.6, 0.06, 0.06), Vector3(-half, plinth_h + block_h * 3.12, 0.42))

	# Candles at the foot of the right pillar (amber point at eye level).
	var wax := _mat("wax", Color("#e9dcc0"))
	var flame := _mat("candle_flame", Color(1.0, 0.7, 0.3), candle_glow)
	for i in 3:
		var cx := half + 0.15 + i * 0.13
		var ch := 0.12 + 0.07 * i
		var cz := 0.62 - i * 0.06
		_block(root, wax, Vector3(0.08, ch, 0.08), Vector3(cx, ch * 0.5, cz))
		_block(root, flame, Vector3(0.045, 0.08, 0.045), Vector3(cx, ch + 0.05, cz), Vector3(0, 45, 0))

	# Fallen block and rubble beside the trail.
	_block(root, _stone_mat(2), Vector3(0.72, 0.5, 0.6), Vector3(half + 1.15, 0.22, 0.6), Vector3(8, 31, -12))
	_block(root, moss, Vector3(0.5, 0.08, 0.42), Vector3(half + 1.15, 0.5, 0.6), Vector3(8, 31, -12))
	_block(root, _stone_mat(1), Vector3(0.34, 0.24, 0.3), Vector3(-half - 0.95, 0.12, 0.75), Vector3(0, 18, 6))

	# Broken walls running into the forest on both sides.
	for side: float in [-1.0, 1.0]:
		var start := half + 0.75
		var count := 3 if side < 0.0 else 2
		for i in count:
			var x := side * (start + i * 0.82)
			var rows := 2 if i < count - 1 else 1
			for row in rows:
				_block(root, _stone_mat(i + row), Vector3(0.8, 0.46, 0.56),
					Vector3(x + _jitter(0.04), 0.23 + row * 0.46, -0.05 + _jitter(0.05)), Vector3(0, _jitter(5), 0))
			_block(root, moss, Vector3(0.6, 0.08, 0.42), Vector3(x, rows * 0.46 + 0.03, -0.05))
		var wall_len := count * 0.82
		var wall_mid := side * (start + wall_len * 0.5 - 0.41)
		_collider(Vector3(wall_len, 1.0, 0.6), root.transform * Vector3(wall_mid, 0.5, -0.05), yaw)


# --- Lantern -----------------------------------------------------------------

func _build_lantern() -> void:
	var root := Node3D.new()
	root.name = "LanternPost"
	add_child(root)
	root.position = lantern_position
	# The arm reaches toward the trail.
	var p := Vector2(lantern_position.x, lantern_position.z)
	var to_trail := Vector2(0, 0)
	if not _line.is_empty():
		var tangent := _trail_tangent_at(p)
		to_trail = Vector2(-tangent.y, tangent.x)
		var probe := p + to_trail
		if _trail_info(probe).x > _trail_info(p).x:
			to_trail = -to_trail
	root.rotation.y = atan2(-to_trail.x, -to_trail.y) # local -Z faces the trail

	var wood := _mat("wood", wood_color)
	var iron := _mat("iron", iron_color)
	_block(root, _stone_mat(2), Vector3(0.5, 0.22, 0.5), Vector3(0, 0.11, 0), Vector3(0, 12, 0))
	_block(root, _stone_mat(0), Vector3(0.3, 0.16, 0.3), Vector3(0.22, 0.08, 0.22), Vector3(0, 40, 0))
	_block(root, wood, Vector3(0.17, 2.55, 0.17), Vector3(0, 1.4, 0))
	_block(root, wood, Vector3(0.12, 0.12, 0.95), Vector3(0, 2.55, -0.38))
	_block(root, wood, Vector3(0.08, 0.08, 0.55), Vector3(0, 2.32, -0.2), Vector3(-42, 0, 0))
	# Chain and lantern hanging from the arm.
	_block(root, iron, Vector3(0.03, 0.22, 0.03), Vector3(0, 2.38, -0.75))
	var lantern := Node3D.new()
	lantern.name = "Lantern"
	lantern.position = Vector3(0, 2.05, -0.75)
	root.add_child(lantern)
	_block(lantern, iron, Vector3(0.3, 0.05, 0.3), Vector3(0, 0.18, 0))
	_block(lantern, iron, Vector3(0.18, 0.08, 0.18), Vector3(0, 0.24, 0), Vector3(0, 45, 0))
	_block(lantern, iron, Vector3(0.26, 0.04, 0.26), Vector3(0, -0.16, 0))
	var glass := _mat("lantern_glass", lantern_color, 3.0)
	_block(lantern, glass, Vector3(0.19, 0.27, 0.19), Vector3(0, 0.01, 0))
	for corner: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		_block(lantern, iron, Vector3(0.035, 0.32, 0.035), Vector3(corner.x * 0.11, 0.01, corner.y * 0.11))
	_lantern_light = OmniLight3D.new()
	_lantern_light.name = "LanternLight"
	_lantern_light.light_color = lantern_color
	_lantern_light.omni_range = lantern_range
	_lantern_light.omni_attenuation = 1.4
	_lantern_light.position = Vector3(0, -0.05, 0)
	lantern.add_child(_lantern_light)
	var shape := CylinderShape3D.new()
	shape.radius = 0.22
	shape.height = 2.6
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = lantern_position + Vector3(0, 1.3, 0)
	_colliders.add_child(collider)


# --- Stones, flagstones and vegetation ----------------------------------------

func _stretch_points(step: float) -> Array:
	# Samples along the covered trail stretch, continuing up to the arch.
	var samples := []
	if _line.size() < 2:
		return samples
	var last := mini(trail_to + 1, _line.size() - 1)
	for i in range(clampi(trail_from, 0, _line.size() - 2), last):
		var a := _line[i]
		var b := _line[i + 1]
		var length := Vector2(b.x - a.x, b.z - a.z).length()
		var count := maxi(1, int(length / step))
		for k in count:
			var t := float(k) / count
			var p := a.lerp(b, t)
			var tangent := Vector2(b.x - a.x, b.z - a.z).normalized()
			samples.append({"p": Vector2(p.x, p.z), "t": tangent, "w": lerpf(_widths[i], _widths[i + 1], t)})
			if Vector2(p.x, p.z).distance_to(Vector2(arch_center.x, arch_center.z)) < 0.8:
				return samples
	return samples


func _build_bend_stones() -> void:
	var builder := MeshBuilder.new()
	var mossy: Mesh = builder.build(&"MossyStone", world_seed + 11, moss_color)
	var plain: Mesh = builder.build(&"Stone", world_seed + 23, moss_color)
	var mat: Material = _vertex_mat("vertex_stone", Color(1, 1, 1))
	if Stylized.available():
		# Trail-side stones: mossy Quaternius rocks, same footprint.
		mossy = Stylized.rock(1, Vector3(1.45, 0.78, 1.15), false, Color("#b9c39a"))
		plain = Stylized.rock(2, Vector3(1.45, 0.78, 1.15), false, Color("#c9c1ad"))
		mat = null
	var root := Node3D.new()
	root.name = "BendStones"
	add_child(root)
	var last := mini(trail_to + 1, _line.size() - 1)
	for i in range(maxi(trail_from, 1), last):
		var before := Vector2(_line[i].x - _line[i - 1].x, _line[i].z - _line[i - 1].z).normalized()
		var after := Vector2(_line[i + 1].x - _line[i].x, _line[i + 1].z - _line[i].z).normalized()
		var normal := Vector2(-(before + after).y, (before + after).x).normalized()
		# Outer side of the bend gets the bigger stones.
		var outer := -1.0 if before.cross(after) > 0.0 else 1.0
		for side: float in [outer, -outer]:
			if _rng.randf() > (0.95 if side == outer else 0.5) * stone_density:
				continue
			var count := 3 if side == outer else 2
			var base := Vector2(_line[i].x, _line[i].z) + normal * side * (_widths[i] + 0.55)
			for k in count:
				var spot := base + Vector2(_jitter(0.5), _jitter(0.5))
				if _blocked(spot, 0.2) or _trail_info(spot).x < _trail_info(spot).y * 0.95:
					continue
				var size := _rng.randf_range(0.38, 0.62) if k == 0 else _rng.randf_range(0.16, 0.3)
				var stone := MeshInstance3D.new()
				stone.mesh = mossy if k == 0 else plain
				stone.material_override = mat
				stone.transform = Transform3D(Basis.from_euler(Vector3(_jitter(0.1), _rng.randf() * TAU, _jitter(0.1))).scaled(Vector3.ONE * size), Vector3(spot.x, -0.02, spot.y))
				root.add_child(stone)
				if not Engine.is_editor_hint():
					ResourceNode.wrap_visual(stone, "stone", "BendRock%d_%d_%d" % [i, int(side), k], null, Vector3.ZERO, 1)


func _build_flagstones() -> void:
	var root := Node3D.new()
	root.name = "Flagstones"
	add_child(root)
	var arch := Vector2(arch_center.x, arch_center.z)
	for sample: Dictionary in _stretch_points(0.55):
		var p: Vector2 = sample["p"]
		var d := p.distance_to(arch)
		# Dense right at the arch, a few scattered on the way, none by the fire.
		var chance := clampf(1.0 - (d - 1.0) / 5.0, 0.0, 1.0) * 0.95 + 0.08
		if _rng.randf() > chance * stone_density:
			continue
		var tangent: Vector2 = sample["t"]
		var across := Vector2(-tangent.y, tangent.x)
		var spot := p + across * _jitter(float(sample["w"]) * 0.45)
		var radius := _rng.randf_range(0.26, 0.42)
		var flag := _flag_mesh(radius)
		var inst := MeshInstance3D.new()
		inst.mesh = flag
		inst.material_override = _stone_mat(_rng.randi_range(0, 3))
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.position = Vector3(spot.x, 0.0, spot.y)
		inst.rotation.y = _rng.randf() * TAU
		root.add_child(inst)
	# Under the arch: a short paved threshold.
	for k in 5:
		var spot := arch + Vector2(_jitter(1.1), _jitter(0.7))
		var inst := MeshInstance3D.new()
		inst.mesh = _flag_mesh(_rng.randf_range(0.34, 0.46))
		inst.material_override = _stone_mat(k)
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.position = Vector3(spot.x, 0.0, spot.y)
		inst.rotation.y = _rng.randf() * TAU
		root.add_child(inst)


func _flag_mesh(radius: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var sides := 6
	var ring_low := PackedVector3Array()
	var ring_high := PackedVector3Array()
	for i in sides:
		var angle := TAU * i / sides + _jitter(0.2)
		var r := radius * _rng.randf_range(0.8, 1.05)
		ring_low.append(Vector3(sin(angle) * r, 0.0, -cos(angle) * r))
		ring_high.append(Vector3(sin(angle) * r * 0.86, 0.055, -cos(angle) * r * 0.86))
	for i in sides:
		var n := (i + 1) % sides
		_tri(st, ring_low[i], ring_low[n], ring_high[i])
		_tri(st, ring_low[n], ring_high[n], ring_high[i])
		_tri(st, Vector3(0, 0.055, 0), ring_high[i], ring_high[n])
	st.generate_normals()
	return st.commit()


func _build_vegetation() -> void:
	var tufts: Array[Transform3D] = []
	var flowers: Array = []
	for i in flower_colors.size():
		flowers.append([] as Array[Transform3D])
	var shrubs: Array[Transform3D] = []
	for sample: Dictionary in _stretch_points(0.58):
		var p: Vector2 = sample["p"]
		var tangent: Vector2 = sample["t"]
		var across := Vector2(-tangent.y, tangent.x)
		for side: float in [-1.0, 1.0]:
			if _rng.randf() < 0.72 * grass_density:
				var center := p + across * side * (float(sample["w"]) + _rng.randf_range(0.08, 1.15)) + tangent * _jitter(0.3)
				if not _blocked(center) and _trail_info(center).x > _trail_info(center).y * 0.90:
					for k in _rng.randi_range(5, 10):
						var spot := center + Vector2(_jitter(0.65), _jitter(0.65))
						if _trail_info(spot).x < _trail_info(spot).y * 0.86:
							continue
						var s := _rng.randf_range(0.72, 1.32)
						tufts.append(Transform3D(Basis.from_euler(Vector3(_jitter(0.14), _rng.randf() * TAU, _jitter(0.14))).scaled(Vector3(s, s * _rng.randf_range(0.85, 1.35), s)), Vector3(spot.x, 0, spot.y)))
					for k in _rng.randi_range(1, 4):
						if _rng.randf() > 0.72 * flower_density:
							continue
						var spot := center + Vector2(_jitter(0.55), _jitter(0.55))
						var s := _rng.randf_range(0.82, 1.28)
						(flowers[_rng.randi_range(0, flowers.size() - 1)] as Array).append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(spot.x, 0, spot.y)))
			# Bigger shrub volumes further out frame the trail.
			if _rng.randf() < 0.30 * shrub_density:
				var spot := p + across * side * (float(sample["w"]) + _rng.randf_range(1.25, 2.4))
				if not _blocked(spot, 0.25) and _trail_info(spot).x > _trail_info(spot).y + 0.95:
					var s := _rng.randf_range(0.62, 1.05)
					shrubs.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(spot.x, 0, spot.y)))

	_multimesh("GrassTufts", PassageNatureAssets.new().get_mesh("grass_large.glb", 1.0), tufts, null, false)
	for i in flowers.size():
		_multimesh("Flowers%d" % i, _flower_mesh(flower_colors[i]), flowers[i], _vertex_mat("flower", Color.WHITE, true), false)
	_multimesh("Shrubs", Stylized.mesh("Bush_Common", 0.65, false), shrubs, null, true)


func _multimesh(node_name: String, mesh: Mesh, frames: Array, mat: Material, shadows: bool) -> void:
	if frames.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = frames.size()
	for i in frames.size():
		multimesh.set_instance_transform(i, frames[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = multimesh
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)


## A clump of five flat blades, dark at the root and lighter at the tip.
func _tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blades := 5
	for i in blades:
		var angle := TAU * i / blades + 0.4
		var lean := Vector3(sin(angle), 0, cos(angle)) * 0.12
		var side := Vector3(cos(angle), 0, -sin(angle)) * 0.045
		var height := 0.34 + 0.1 * float(i % 3)
		var base := lean * 0.3
		var tip := lean + Vector3(0, height, 0)
		st.set_normal(Vector3.UP)
		st.set_color(grass_color)
		st.add_vertex(base - side)
		st.set_color(grass_color)
		st.add_vertex(base + side)
		st.set_color(grass_tip_color)
		st.add_vertex(tip)
	return st.commit()


## A short stem with a five-petal star head.
func _flower_mesh(color: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stem := grass_color.lightened(0.1)
	st.set_normal(Vector3.UP)
	for v: Vector3 in [Vector3(-0.015, 0, 0), Vector3(0.015, 0, 0), Vector3(0.0, 0.3, 0)]:
		st.set_color(stem)
		st.add_vertex(v)
	var centre := Vector3(0, 0.3, 0)
	for i in 5:
		var a0 := TAU * i / 5.0
		var a1 := a0 + TAU / 10.0
		var a2 := a0 + TAU / 5.0
		for v: Vector3 in [centre, centre + Vector3(sin(a0), 0, cos(a0)) * 0.035, centre + Vector3(sin(a1), 0.01, cos(a1)) * 0.085]:
			st.set_color(color)
			st.add_vertex(v)
		for v: Vector3 in [centre, centre + Vector3(sin(a1), 0.01, cos(a1)) * 0.085, centre + Vector3(sin(a2), 0, cos(a2)) * 0.035]:
			st.set_color(color)
			st.add_vertex(v)
	# Golden centre.
	for i in 4:
		var a0 := TAU * i / 4.0
		var a1 := TAU * (i + 1) / 4.0
		for v: Vector3 in [centre + Vector3(0, 0.012, 0), centre + Vector3(sin(a0), 0.012, cos(a0)) * 0.025, centre + Vector3(sin(a1), 0.012, cos(a1)) * 0.025]:
			st.set_color(Color("#e8a93a"))
			st.add_vertex(v)
	return st.commit()

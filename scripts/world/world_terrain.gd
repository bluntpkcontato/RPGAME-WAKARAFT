class_name WorldTerrain
extends RefCounted

## Single source of truth for Ecos do Ermo 3D relief: mountains, plateaus,
## riverbeds, graded frontier trails, and climbing-ready stepped rock mesas.

const CELL_SIZE := 2.0
const MIN_X := -260.0
const MAX_X := 180.0
const MIN_Z := -170.0
const MAX_Z := 170.0
const GRID_W := 221 # (440 / 2) + 1
const GRID_D := 171 # (340 / 2) + 1
const GRID_CENTER := Vector3(-40.0, 0.0, 0.0)

const WATER_SURFACE_Y := 0.046
const WATER_BED_Y := -0.22

const VILLAGE_H := 2.6
const WAYSTONE_H := 2.8
const LOOKOUT_H := 4.5

## Climbing-ready stepped rock mesas & cliff spires (Ragnarok / Zelda shrines & outlooks).
## Each shelf provides a broad flat rest ledge (~2.5 m wide) between 55-65 deg climbable faces.
const CLIMB_FORMATIONS: Array[Dictionary] = [
	{
		"id": "wind_spire",
		"name_pt": "Pináculo do Vento",
		"name_en": "Wind Spire",
		"center": Vector2(-138.0, -90.0),
		"shelf_top": 9.4, "shelf_base": 11.4, "shelf_h": 4.2,
		"summit_top": 4.8, "summit_base": 6.4, "summit_h": 8.6,
	},
	{
		"id": "lake_bluff",
		"name_pt": "Espigão do Lago",
		"name_en": "Lake Bluff",
		"center": Vector2(132.0, 14.0),
		"shelf_top": 8.8, "shelf_base": 10.8, "shelf_h": 4.0,
		"summit_top": 4.4, "summit_base": 6.0, "summit_h": 8.0,
	},
	{
		"id": "south_crag",
		"name_pt": "Escarpas do Sul",
		"name_en": "Southern Crag",
		"center": Vector2(-88.0, 108.0),
		"shelf_top": 8.4, "shelf_base": 10.4, "shelf_h": 3.8,
		"summit_top": 4.2, "summit_base": 5.8, "summit_h": 7.6,
	},
	{
		"id": "spirit_butte",
		"name_pt": "Morro dos Espíritos",
		"name_en": "Spirit Butte",
		"center": Vector2(-74.0, -40.0),
		"shelf_top": 8.2, "shelf_base": 10.2, "shelf_h": 3.6,
		"summit_top": 4.0, "summit_base": 5.5, "summit_h": 7.2,
	},
]

static var _grid: PackedFloat32Array = PackedFloat32Array()
static var _road_segments: Array[Dictionary] = []


static func ensure_grid() -> void:
	if _grid.size() == GRID_W * GRID_D:
		return
	_init_road_segments()
	_grid.resize(GRID_W * GRID_D)
	for iz in GRID_D:
		var z := MIN_Z + float(iz) * CELL_SIZE
		var row := iz * GRID_W
		for ix in GRID_W:
			var x := MIN_X + float(ix) * CELL_SIZE
			_grid[row + ix] = _compute_height(x, z)


static func height_at(x: float, z: float) -> float:
	ensure_grid()
	var fx := clampf((x - MIN_X) / CELL_SIZE, 0.0, float(GRID_W - 1) - 0.0001)
	var fz := clampf((z - MIN_Z) / CELL_SIZE, 0.0, float(GRID_D - 1) - 0.0001)
	var ix := int(floor(fx))
	var iz := int(floor(fz))
	var tx := fx - float(ix)
	var tz := fz - float(iz)
	var i00 := iz * GRID_W + ix
	var i10 := i00 + 1
	var i01 := i00 + GRID_W
	var i11 := i01 + 1
	# Match the Exact triangle diagonal split (0,0)-(1,0)-(1,1) / (0,0)-(1,1)-(0,1)
	# so HeightMapShape3D, visual ArrayMesh, and queries agree cleanly.
	var h00 := _grid[i00]
	var h11 := _grid[i11]
	if tx >= tz:
		var h10 := _grid[i10]
		return h00 + (h10 - h00) * tx + (h11 - h10) * tz
	var h01 := _grid[i01]
	return h00 + (h01 - h00) * tz + (h11 - h01) * tx


static func snap(pos: Vector3, offset_y := 0.0) -> Vector3:
	return Vector3(pos.x, height_at(pos.x, pos.z) + offset_y, pos.z)


static func normal_at(x: float, z: float, step := 1.0) -> Vector3:
	var hx0 := height_at(x - step, z)
	var hx1 := height_at(x + step, z)
	var hz0 := height_at(x, z - step)
	var hz1 := height_at(x, z + step)
	return Vector3(hx0 - hx1, 2.0 * step, hz0 - hz1).normalized()


static func slope_deg(x: float, z: float) -> float:
	var n := normal_at(x, z, 1.0)
	return rad_to_deg(acos(clampf(n.y, 0.0, 1.0)))


static func is_climbable_cliff(x: float, z: float) -> bool:
	if slope_deg(x, z) >= 40.0:
		return true
	var p := Vector2(x, z)
	for f: Dictionary in CLIMB_FORMATIONS:
		var d := p.distance_to(f["center"])
		if d >= float(f["summit_top"]) - 0.5 and d <= float(f["shelf_base"]) + 0.5:
			return true
	return false


static func climbing_spots() -> Array[Dictionary]:
	return CLIMB_FORMATIONS.duplicate(true)


## Resample a trail polyline so vertices follow curved hillside relief cleanly.
static func subdivide_trail(points: Array, widths: Array, step_m := 2.0) -> Dictionary:
	var out_pts: Array[Vector3] = []
	var out_widths: Array[float] = []
	if points.is_empty():
		return {"points": out_pts, "widths": out_widths}
	for i in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var wa := float(widths[i])
		var wb := float(widths[i + 1])
		var dist := Vector2(b.x - a.x, b.z - a.z).length()
		var steps := maxi(1, int(ceil(dist / maxf(step_m, 0.5))))
		for s in steps:
			var t := float(s) / float(steps)
			var p := a.lerp(b, t)
			out_pts.append(snap(p))
			out_widths.append(lerpf(wa, wb, t))
	var last: Vector3 = points[points.size() - 1]
	out_pts.append(snap(last))
	out_widths.append(float(widths[widths.size() - 1]))
	return {"points": out_pts, "widths": out_widths}


## Replace Ground's flat BoxMesh & BoxShape3D with our sculpted 3D terrain mesh and Jolt HeightMapShape3D.
static func build_ground(ground_body: StaticBody3D, material: Material = null) -> void:
	if ground_body == null or ground_body.has_meta(&"terrain_built"):
		return
	ground_body.set_meta(&"terrain_built", true)
	ensure_grid()
	var mesh_node := ground_body.get_node_or_null("MeshInstance3D") as MeshInstance3D
	var col_node := ground_body.get_node_or_null("CollisionShape3D") as CollisionShape3D

	var resolved_mat: Material = material
	if resolved_mat == null and mesh_node != null:
		resolved_mat = mesh_node.material_override
		if resolved_mat == null and mesh_node.mesh != null and mesh_node.mesh.get_surface_count() > 0:
			resolved_mat = mesh_node.mesh.surface_get_material(0)
	if resolved_mat == null:
		var sm := ShaderMaterial.new()
		sm.shader = preload("res://shaders/ground.gdshader")
		resolved_mat = sm

	var mesh := _build_terrain_mesh()
	if mesh_node != null:
		mesh_node.position = Vector3.ZERO
		mesh_node.scale = Vector3.ONE
		mesh_node.mesh = mesh
		if resolved_mat != null:
			mesh_node.material_override = resolved_mat

	if col_node != null:
		# The physical floor is made of the very triangles that are drawn. A
		# HeightMapShape3D of this (non-square) grid is rebuilt by Jolt with its
		# own triangulation, which split cliff cells along the other diagonal:
		# the floor sat up to 2 m below the drawn ground and feet sank into
		# slopes. A trimesh of the drawn mesh cannot disagree with it.
		col_node.shape = mesh.create_trimesh_shape()
		col_node.position = Vector3.ZERO
		col_node.scale = Vector3.ONE


static func _build_terrain_mesh() -> ArrayMesh:
	var vert_count := GRID_W * GRID_D
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	verts.resize(vert_count)
	normals.resize(vert_count)
	uvs.resize(vert_count)

	var span_x := MAX_X - MIN_X
	var span_z := MAX_Z - MIN_Z
	for iz in GRID_D:
		var z := MIN_Z + float(iz) * CELL_SIZE
		var row := iz * GRID_W
		var v := (z - MIN_Z) / span_z
		for ix in GRID_W:
			var x := MIN_X + float(ix) * CELL_SIZE
			var idx := row + ix
			verts[idx] = Vector3(x, _grid[idx], z)
			uvs[idx] = Vector2((x - MIN_X) / span_x, v)
			normals[idx] = Vector3.ZERO

	var quad_count := (GRID_W - 1) * (GRID_D - 1)
	var indices := PackedInt32Array()
	indices.resize(quad_count * 6)
	var ptr := 0
	for iz in GRID_D - 1:
		var row := iz * GRID_W
		for ix in GRID_W - 1:
			var i00 := row + ix
			var i10 := i00 + 1
			var i01 := i00 + GRID_W
			var i11 := i01 + 1

			# Clockwise from above (+Y normal) matching Godot ArrayMesh front face
			indices[ptr] = i00
			indices[ptr + 1] = i10
			indices[ptr + 2] = i11
			indices[ptr + 3] = i00
			indices[ptr + 4] = i11
			indices[ptr + 5] = i01
			ptr += 6

			# Accumulate exact area-weighted face normals
			var p00 := verts[i00]
			var p10 := verts[i10]
			var p11 := verts[i11]
			var p01 := verts[i01]
			var n1 := (p11 - p00).cross(p10 - p00)
			if n1.y < 0.0:
				n1 = -n1
			normals[i00] += n1
			normals[i10] += n1
			normals[i11] += n1

			var n2 := (p01 - p00).cross(p11 - p00)
			if n2.y < 0.0:
				n2 = -n2
			normals[i00] += n2
			normals[i11] += n2
			normals[i01] += n2

	for i in vert_count:
		var n := normals[i]
		normals[i] = n.normalized() if n.length_squared() > 0.0001 else Vector3.UP

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _init_road_segments() -> void:
	_road_segments.clear()
	# Weighted road spines that smoothly grade terrain along the main frontier routes.
	# Each entry connects two (x, z, target_y, half_width) anchors.
	var routes := [
		# Central Clearing -> Bridge -> Orchard -> Village Hilltop Terrace
		[Vector3(-12, 0, 0), Vector3(-45, 0, 4), 4.2],
		[Vector3(-45, 0, 4), Vector3(-105, 0, 4), 4.4],
		[Vector3(-105, 0, 4), Vector3(-130, 0.25, 4), 4.4],
		[Vector3(-130, 0.25, 4), Vector3(-170, VILLAGE_H, 4), 4.6],
		# Southern Sanctuary Trail: Clearing -> Ruinas do Marco (smoothstep up after z=62)
		[Vector3(0, 0, 12), Vector3(14, 0, 62), 3.8],
		[Vector3(14, 0, 62), Vector3(24, WAYSTONE_H * 0.6, 84), 4.0],
		[Vector3(24, WAYSTONE_H * 0.6, 84), Vector3(28, WAYSTONE_H, 102), 4.4],
		# Eastern Pond Valley Road: Clearing -> Builder Lookout -> Pond
		[Vector3(12, 0, 0), Vector3(45, 0.2, 6), 3.6],
		[Vector3(45, 0.2, 6), Vector3(78, 0.25, 22), 3.6],
		[Vector3(78, 0.25, 22), Vector3(96, 0.0, 40), 3.8],
		# Cave Trail -> Highland Lookout Winding Mountain Road
		[Vector3(10, 0, -8), Vector3(28, 0, -22), 3.6],
		[Vector3(28, 0, -22), Vector3(44, 0.2, -46), 3.6],
		[Vector3(44, 0.2, -46), Vector3(54, 1.0, -56), 4.0],
		[Vector3(54, 1.0, -56), Vector3(71, 2.3, -75), 4.2],
		[Vector3(71, 2.3, -75), Vector3(90, 3.9, -87), 4.4],
		[Vector3(90, 3.9, -87), Vector3(96, LOOKOUT_H, -90), 4.6],
		[Vector3(96, LOOKOUT_H, -90), Vector3(105, LOOKOUT_H, -92), 4.8],
		# Northern & Southern West-Bank Woods Roads
		[Vector3(-45, 0, -76), Vector3(-16, 0, -64), 3.4],
		[Vector3(-45, 0, 96), Vector3(-20, 0, 86), 3.4],
	]
	for r: Array in routes:
		var a: Vector3 = r[0]
		var b: Vector3 = r[1]
		var hw: float = float(r[2])
		var pad := 14.0
		_road_segments.append({
			"a": Vector2(a.x, a.z),
			"b": Vector2(b.x, b.z),
			"ya": a.y,
			"yb": b.y,
			"hw": hw,
			"min_x": minf(a.x, b.x) - pad,
			"max_x": maxf(a.x, b.x) + pad,
			"min_z": minf(a.z, b.z) - pad,
			"max_z": maxf(a.z, b.z) + pad,
		})


static func _compute_height(x: float, z: float) -> float:
	var p := Vector2(x, z)

	# 1) Rolling hills across the wilds (always >= 0 so interior lowlands don't flood)
	var n_low := _fbm(x * 0.017 + 4.1, z * 0.017 - 2.3)
	var n_mid := _fbm(x * 0.041 - 7.7, z * 0.041 + 5.9)
	var ridge := 1.0 - absf(n_low * 2.0 - 1.0)
	var h := 0.25 + ridge * ridge * 2.85 + n_mid * 0.95

	# 2) Elevated World Hubs (Village Terrace, Waystone Sanctuary, Highland Lookout)
	var d_village := p.distance_to(Vector2(-196.0, 4.0))
	if d_village < 44.0:
		var w_v := 1.0 - _smooth(28.5, 44.0, d_village)
		h = lerpf(h, VILLAGE_H, w_v)

	var d_waystone := p.distance_to(Vector2(28.0, 113.0))
	if d_waystone < 31.0:
		var w_w := 1.0 - _smooth(18.5, 31.0, d_waystone)
		h = lerpf(h, WAYSTONE_H, w_w)

	var d_lookout := p.distance_to(Vector2(105.0, -92.0))
	if d_lookout < 27.0:
		# Asymmetric drop: steep south/west cliff toward pond valley, gentler along NE road
		var outer := 21.0 if z > -92.0 and x < 110.0 else 27.0
		var w_l := 1.0 - _smooth(14.5, outer, d_lookout)
		h = lerpf(h, LOOKOUT_H, w_l)

	# 3) Serra da Caverna: Northern rocky massif framing the Iron Cave (keeps floor at 0.0)
	if z < -28.0 and x > 6.0 and x < 92.0:
		var depth_north := clampf((-46.0 - z) / 22.0, 0.0, 1.0)
		var flank_w := clampf((1.0 - absf(x - 42.0) / 42.0), 0.0, 1.0)
		var serra_raw := depth_north * depth_north * (3.0 - 2.0 * depth_north) * flank_w
		# Side crags hugging cave entrance at x ~ 20..28 and x ~ 50..62
		var side_z := clampf((-31.0 - z) / 14.0, 0.0, 1.0) * clampf((z + 58.0) / 14.0, 0.0, 1.0)
		var left_crag := clampf(1.0 - absf(x - 21.0) / 8.0, 0.0, 1.0) * side_z
		var right_crag := clampf(1.0 - absf(x - 57.0) / 8.0, 0.0, 1.0) * side_z
		var crag := maxf(serra_raw, maxf(left_crag, right_crag) * 0.72)
		if crag > 0.001:
			var serra_h := 5.5 + (1.0 - absf(_fbm(x * 0.055, z * 0.055) * 2.0 - 1.0)) * 7.5
			h = maxf(h, lerpf(h, serra_h, crag))

	# 4) Four Climbable Stepped Mesas (Rest Ledge + Summit)
	for f: Dictionary in CLIMB_FORMATIONS:
		var center_m: Vector2 = f["center"]
		var rel_m := p - center_m
		var raw_d := rel_m.length()
		var crag_d := (_fbm(x * 0.17 + 3.1, z * 0.17 - 1.9) - 0.5) * 1.5 * clampf(raw_d / 3.5, 0.0, 1.0)
		var d := maxf(0.0, raw_d + crag_d)
		var sb := float(f["shelf_base"])
		if d < sb:
			var st := float(f["shelf_top"])
			var sh := float(f["shelf_h"])
			var ub := float(f["summit_base"])
			var ut := float(f["summit_top"])
			var uh := float(f["summit_h"])
			var mesa_h := 0.0
			if d <= ut:
				mesa_h = uh
			elif d < ub:
				mesa_h = lerpf(uh, sh, _smooth(ut, ub, d))
			elif d <= st:
				mesa_h = sh
			else:
				mesa_h = lerpf(sh, h, _smooth(st, sb, d))
			h = maxf(h, mesa_h)

	# 5) Grade Main Roads smoothly through hills (before valley flats & outer ring)
	var road_weight := 0.0
	var road_accum := 0.0
	for seg: Dictionary in _road_segments:
		if x < float(seg["min_x"]) or x > float(seg["max_x"]) or z < float(seg["min_z"]) or z > float(seg["max_z"]):
			continue
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		var ab := b - a
		var len_sq := maxf(ab.length_squared(), 0.0001)
		var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
		var closest := a + ab * t
		var dist := p.distance_to(closest)
		var hw: float = seg["hw"]
		var outer_w := hw + 6.5
		if dist < outer_w:
			var w := 1.0 - _smooth(hw, outer_w, dist)
			var target_y := lerpf(float(seg["ya"]), float(seg["yb"]), _smooth(0.0, 1.0, t))
			road_weight += w
			road_accum += target_y * w
	if road_weight > 0.0001:
		var road_y := road_accum / road_weight
		h = lerpf(h, road_y, clampf(road_weight, 0.0, 1.0))

	# 6) Flatten Legacy Playable Valley Hubs & Mountain Plateaus cleanly
	if d_lookout < 16.0:
		h = lerpf(h, LOOKOUT_H, 1.0 - _smooth(11.0, 16.0, d_lookout))
	if d_village < 32.0:
		h = lerpf(h, VILLAGE_H, 1.0 - _smooth(27.0, 32.0, d_village))
	if d_waystone < 21.0:
		h = lerpf(h, WAYSTONE_H, 1.0 - _smooth(16.0, 21.0, d_waystone))

	# Starter Clearing (0,0) + Hearth + Grove (15,36) + Builder Lookout base (32,21)
	var d_clear := p.length()
	if d_clear < 28.0:
		h = lerpf(h, 0.0, 1.0 - _smooth(18.5, 28.0, d_clear))

	var d_grove := p.distance_to(Vector2(15.0, 36.0))
	if d_grove < 17.0:
		h = lerpf(h, 0.0, 1.0 - _smooth(10.0, 17.0, d_grove))

	var d_builder := p.distance_to(Vector2(32.0, 21.0))
	if d_builder < 18.0:
		h = lerpf(h, 0.0, 1.0 - _smooth(12.5, 18.0, d_builder))

	# Orchard (-105, 4)
	var d_orchard := p.distance_to(Vector2(-105.0, 4.0))
	if d_orchard < 26.0:
		h = lerpf(h, 0.0, 1.0 - _smooth(18.0, 26.0, d_orchard))

	# Jump/run smoke test pocket around (84, -8)
	var d_jump := p.distance_to(Vector2(84.0, -8.0))
	if d_jump < 14.0:
		h = lerpf(h, 0.0, 1.0 - _smooth(8.0, 14.0, d_jump))

	# Iron Cave floor & southern entry pocket (x: 28..49, z: -47..-21)
	var cave_dx := maxf(0.0, maxf(29.0 - x, x - 48.0))
	var cave_dz := maxf(0.0, maxf(-46.5 - z, z - (-22.0)))
	var cave_d := Vector2(cave_dx, cave_dz).length()
	if cave_d < 8.0:
		h = lerpf(h, 0.0, 1.0 - _smooth(0.5, 8.0, cave_d))

	# 7) River Channel & Bridges (x = -45) + Pond Basin (105, 52)
	var river_d := absf(x + 45.0)
	if river_d < 10.0:
		# Level the banks first (<= 0.0 m) so bridges at y=0.046 never collide with hills
		var bank_w := 1.0 - _smooth(5.2, 10.0, river_d)
		h = lerpf(h, 0.0, bank_w)
		# Carve riverbed bowl underneath water surface (-0.22 m inside +/- 2.6 m)
		var bed_w := 1.0 - _smooth(2.2, 5.2, river_d)
		h = lerpf(h, WATER_BED_Y, bed_w)

	var d_pond := p.distance_to(Vector2(105.0, 52.0))
	if d_pond < 19.0:
		var pond_bank := 1.0 - _smooth(12.5, 19.0, d_pond)
		h = lerpf(h, 0.0, pond_bank)
		var pond_bed := 1.0 - _smooth(8.2, 12.2, d_pond)
		h = lerpf(h, WATER_BED_Y, pond_bed)

	# 8) Outer Cordilheira do Ermo (dramatic border mountain range framing the playable map)
	var border_d := maxf(
		maxf(0.0, maxf(-222.0 - x, x - 142.0)),
		maxf(0.0, maxf(-128.0 - z, z - 128.0))
	)
	if border_d > 0.0:
		var t_ring := clampf(border_d / 34.0, 0.0, 1.0)
		var ring_ease := t_ring * t_ring * (3.0 - 2.0 * t_ring)
		var peak_noise := 1.0 - absf(_fbm(x * 0.048 + 11.3, z * 0.048 - 6.7) * 2.0 - 1.0)
		var crag_noise := _fbm(x * 0.11 - 3.0, z * 0.11 + 8.4)
		# Taller, sharper peaks along the northern & western horizons
		var north_bias := 1.25 if z < -115.0 or x < -215.0 else 0.92
		var m_height := (8.5 + peak_noise * 14.5 + crag_noise * 3.5) * north_bias
		h = maxf(h, lerpf(h, m_height, ring_ease))

	return h


static func _smooth(edge0: float, edge1: float, v: float) -> float:
	if absf(edge1 - edge0) < 0.0001:
		return 1.0 if v >= edge1 else 0.0
	var t := clampf((v - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _hash2(ix: int, iz: int) -> float:
	var n := sin(float(ix) * 127.1 + float(iz) * 311.7) * 43758.5453123
	return n - floor(n)


static func _value_noise(x: float, z: float) -> float:
	var ix := int(floor(x))
	var iz := int(floor(z))
	var fx := x - float(ix)
	var fz := z - float(iz)
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uz := fz * fz * (3.0 - 2.0 * fz)
	var a := _hash2(ix, iz)
	var b := _hash2(ix + 1, iz)
	var c := _hash2(ix, iz + 1)
	var d := _hash2(ix + 1, iz + 1)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uz)


static func _fbm(x: float, z: float) -> float:
	var total := 0.0
	var amp := 0.5
	var freq := 1.0
	for _i in 3:
		total += _value_noise(x * freq, z * freq) * amp
		freq *= 2.03
		amp *= 0.5
	return total

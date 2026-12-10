extends RefCounted
## Procedural camp structures: palisade walls, torches, the watchtower and the
## stone hearth upgrade. With ghost = true no lights or particles are added so
## the same shape can be reused as a blueprint.

const LowPoly = preload("res://scripts/core/low_poly.gd")
const Data = preload("res://scripts/game/game_data.gd")


## Returns {"shape": Shape3D or null, "offset": Vector3, "light": OmniLight3D or null}.
static func build(kind: String, root: Node3D, data: Dictionary, ghost: bool) -> Dictionary:
	var result := _build_kind(kind, root, data, ghost)
	if not ghost and kind in ["wall", "tower", "tent", "workbench", "cabin", "beacon", "forge", "alchemy"]:
		var fp: Vector2 = Data.BUILDABLES.get(kind, {}).get("footprint", Vector2(1.6, 1.6))
		if kind == "wall":
			fp = Vector2(float(data.get("length", 4.0)), 0.72)
		LowPoly.box(root, LowPoly.material("#4c4742"), Vector3(fp.x * 0.96, 0.58, fp.y * 0.96), Vector3(0.0, -0.28, 0.0))
	return result


static func _build_kind(kind: String, root: Node3D, data: Dictionary, ghost: bool) -> Dictionary:
	match kind:
		"ramp":
			return _ramp(root)
		"wall":
			return _wall(root, float(data.get("length", 4.0)))
		"torch":
			return _torch(root, ghost)
		"tower":
			return _tower(root, ghost)
		"hearth":
			return _hearth(root)
		"tent":
			return _tent(root, ghost)
		"chest":
			return _chest(root)
		"workbench":
			return _workbench(root)
		"cabin":
			return _cabin(root, ghost)
		"beacon":
			return _beacon(root, ghost)
		"forge":
			return _forge(root, ghost)
		"alchemy":
			return _alchemy(root, ghost)
	return {"shape": null, "offset": Vector3.ZERO, "light": null}


static func _ramp(root: Node3D) -> Dictionary:
	var wood := LowPoly.material("#aa8054")
	var weathered := LowPoly.material("#8d6848")
	var beam := LowPoly.material("#5b4230")
	var height := Data.RAMP_HEIGHT
	var length := Data.RAMP_LENGTH
	var angle := rad_to_deg(atan2(height, length))
	# Local +Z is the low entrance; -Z meets the ledge. Smooth collision
	# underneath the planks lets the controller walk up without jumping steps.
	for i in 20:
		var t := (float(i) + 0.5) / 20.0
		LowPoly.box(root, weathered if i % 3 == 0 else wood, Vector3(2.4, 0.09, length / 20.0 * 1.06), Vector3(0, height * t - 0.04, length * (0.5 - t)), Vector3(angle, 0, 0))
	for side: float in [-1.0, 1.0]:
		LowPoly.box(root, beam, Vector3(0.14, 0.16, Vector2(length, height).length()), Vector3(side * 1.07, height * 0.5 - 0.15, 0), Vector3(angle, 0, 0))
		for t: float in [0.33, 0.66, 1.0]:
			LowPoly.box(root, beam, Vector3(0.15, height * t, 0.15), Vector3(side * 1.07, height * t * 0.5, length * (0.5 - t)))
	var shape := ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array([
		Vector3(-1.2, 0, length * 0.5), Vector3(1.2, 0, length * 0.5),
		Vector3(-1.2, 0, -length * 0.5), Vector3(1.2, 0, -length * 0.5),
		Vector3(-1.2, height, -length * 0.5), Vector3(1.2, height, -length * 0.5),
	])
	return {"shape": shape, "offset": Vector3.ZERO, "light": null}


static func _cabin(root: Node3D, ghost: bool) -> Dictionary:
	var timber := LowPoly.material("#886043")
	var dark := LowPoly.material("#4b372c")
	var weathered := LowPoly.material("#a37b51")
	var tiles := LowPoly.material("#506451")
	var trim := LowPoly.material("#384b41")
	var glass := LowPoly.material("#eeb969", 0.0, 0.55)
	var roof := LowPoly.group("Roof", root)
	LowPoly.box(root, weathered, Vector3(3.78, 0.09, 3.36), Vector3(0, 0.04, 0))
	var walls: Array = [
		[Vector3(-1.85, 1.0, 0), Vector3(0.18, 2.0, 3.42)],
		[Vector3(1.85, 1.0, 0), Vector3(0.18, 2.0, 3.42)],
		[Vector3(0, 1.0, -1.65), Vector3(3.72, 2.0, 0.18)],
		[Vector3(-1.2, 1.0, 1.65), Vector3(1.34, 2.0, 0.18)],
		[Vector3(1.2, 1.0, 1.65), Vector3(1.34, 2.0, 0.18)],
	]
	for wall: Array in walls:
		var p: Vector3 = wall[0]
		var size: Vector3 = wall[1]
		for j in 8:
			LowPoly.box(root, timber if j % 2 == 0 else weathered, Vector3(size.x, 0.244, size.z), Vector3(p.x, 0.16 + float(j) * 0.247, p.z))
	for x: float in [-1.82, 1.82]:
		for z: float in [-1.63, 1.63]:
			LowPoly.box(root, dark, Vector3(0.23, 2.17, 0.23), Vector3(x, 1.07, z))
	for x: float in [-0.55, 0.55]:
		LowPoly.box(root, dark, Vector3(0.12, 1.98, 0.17), Vector3(x, 1.02, 1.71))
	LowPoly.box(root, dark, Vector3(1.22, 0.18, 0.22), Vector3(0, 1.95, 1.71))
	var door := LowPoly.group("Door", root, Vector3(-0.53, 0.1, 1.7))
	door.rotation.y = PI * 0.5
	LowPoly.box(door, dark, Vector3(0.96, 1.76, 0.09), Vector3(0.49, 0.89, 0))
	for i in 5:
		LowPoly.box(door, timber, Vector3(0.17, 1.64, 0.025), Vector3(0.12 + float(i) * 0.18, 0.9, 0.052))
	LowPoly.box(door, weathered, Vector3(0.91, 0.1, 0.035), Vector3(0.49, 0.62, 0.075))
	LowPoly.box(door, dark, Vector3(0.085, 0.08, 0.08), Vector3(0.85, 0.92, 0.08))
	LowPoly.box(root, dark, Vector3(0.61, 0.61, 0.06), Vector3(1.18, 1.2, 1.76))
	LowPoly.box(root, glass, Vector3(0.43, 0.42, 0.07), Vector3(1.18, 1.2, 1.78))
	for side: float in [-1.0, 1.0]:
		LowPoly.box(roof, trim, Vector3(2.35, 0.15, 3.9), Vector3(side * 0.97, 2.39, 0), Vector3(0, 0, -side * 24.0))
		for j in 7:
			LowPoly.box(roof, tiles, Vector3(2.33, 0.08, 0.44), Vector3(side * 0.97, 2.49, -1.62 + float(j) * 0.54), Vector3(0, 0, -side * 24.0))
	LowPoly.box(roof, dark, Vector3(0.17, 0.17, 4.0), Vector3(0, 2.89, 0))
	var light: OmniLight3D
	if not ghost:
		light = OmniLight3D.new()
		light.position = Vector3(0.9, 1.35, 0.25)
		light.light_color = Color("#ffc28b")
		light.light_energy = 0.68
		light.omni_range = 3.0
		root.add_child(light)
	return {"walls": walls, "roof": roof, "door": door, "light": light}


static func _beacon(root: Node3D, ghost: bool) -> Dictionary:
	var base := LowPoly.material("#55546a")
	var runes := LowPoly.material("#a58bcc", 0.2, 0.55 if not ghost else 0.0)
	LowPoly.loft(root, base, [Vector4(0, 0.57, 0.55, 0), Vector4(0.24, 0.55, 0.53, 0), Vector4(0.38, 0.33, 0.35, 0), Vector4(1.24, 0.23, 0.22, 0)], 6)
	LowPoly.loft(root, runes, [Vector4(1.13, 0.12, 0.12, 0), Vector4(1.36, 0.22, 0.20, 0), Vector4(1.68, 0.08, 0.08, 0), Vector4(1.83, 0.015, 0.015, 0)], 5)
	var shape := CylinderShape3D.new()
	shape.radius = 0.46
	shape.height = 1.4
	return {"shape": shape, "offset": Vector3(0, 0.7, 0)}


static func _forge(root: Node3D, ghost: bool) -> Dictionary:
	var stone := LowPoly.material("#65626a")
	var brick := LowPoly.material("#8d7669")
	var rim := LowPoly.material("#483f43")
	var fire := LowPoly.material("#ff9c41", 0, 1.1 if not ghost else 0.0)
	LowPoly.box(root, stone, Vector3(1.62, 0.19, 1.17), Vector3(0, 0.1, 0))
	LowPoly.box(root, rim, Vector3(0.9, 0.76, 0.68), Vector3(-0.02, 0.55, -0.17))
	for side: float in [-1.0, 1.0]:
		for i in 3:
			LowPoly.box(root, brick if i == 1 else stone, Vector3(0.4, 0.24, 0.97), Vector3(side * 0.54, 0.28 + float(i) * 0.25, 0))
	LowPoly.box(root, brick, Vector3(1.29, 0.26, 1.0), Vector3(0, 0.99, 0))
	LowPoly.box(root, stone, Vector3(0.52, 0.66, 0.51), Vector3(0.12, 1.39, -0.22))
	LowPoly.box(root, rim, Vector3(0.63, 0.16, 0.61), Vector3(0.12, 1.78, -0.22))
	LowPoly.box(root, fire, Vector3(0.61, 0.17, 0.47), Vector3(0, 0.26, 0.31))
	var light: OmniLight3D
	if not ghost:
		light = OmniLight3D.new()
		light.position = Vector3(0, 0.51, 0.58)
		light.light_color = Color("#ffad67")
		light.omni_range = 3.8
		light.light_energy = 0.8
		root.add_child(light)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.52, 1.12, 1.08)
	return {"shape": shape, "offset": Vector3(0, 0.56, 0), "light": light}


static func _wall(root: Node3D, length: float) -> Dictionary:
	var bark := LowPoly.material("#5e412a")
	var bark_light := LowPoly.material("#7a5a3a")
	var stone := LowPoly.material("#6d6a62")
	var iron := LowPoly.material("#333539", 0.35)
	var rope := LowPoly.material("#b39b6b")
	var count := maxi(int(round(length / 0.3)), 2)
	for i in count:
		var x := -length * 0.5 + (i + 0.5) * length / count
		var h := 1.55 + sin(i * 1.73) * 0.14
		var mat := bark if i % 3 != 1 else bark_light
		LowPoly.limb(root, mat, Vector3(x, -0.05, sin(i * 2.3) * 0.02), Vector3(x, h, 0), 0.155, 0.14, 6)
		LowPoly.limb(root, mat, Vector3(x, h, 0), Vector3(x, h + 0.3, 0), 0.14, 0.012, 6)
	# Heavy end posts + stone footing blocks for a fortified silhouette.
	for side: float in [-1.0, 1.0]:
		var ex := side * (length * 0.5 + 0.02)
		LowPoly.box(root, stone, Vector3(0.46, 0.32, 0.46), Vector3(ex, 0.16, 0))
		LowPoly.limb(root, bark, Vector3(ex, 0.2, 0), Vector3(ex, 1.95, 0), 0.19, 0.17, 6)
		LowPoly.box(root, iron, Vector3(0.36, 0.08, 0.36), Vector3(ex, 1.45, 0))
	for y: float in [0.45, 1.2]:
		LowPoly.box(root, bark_light, Vector3(length + 0.1, 0.12, 0.1), Vector3(0, y, -0.18))
		LowPoly.box(root, rope, Vector3(length * 0.98, 0.05, 0.34), Vector3(0, y + 0.08, 0))
	var shape := BoxShape3D.new()
	shape.size = Vector3(length, 1.9, 0.42)
	return {"shape": shape, "offset": Vector3(0, 0.95, 0), "light": null}


## Iron-banded supply chest on two runners.
static func _chest(root: Node3D) -> Dictionary:
	var wood := LowPoly.material("#7a5232")
	var wood_dark := LowPoly.material("#56391f")
	var iron := LowPoly.material("#3b3e43", 0.35)
	var brass := LowPoly.material("#c69a4e", 0.2)
	for x: float in [-0.42, 0.42]:
		LowPoly.box(root, wood_dark, Vector3(0.12, 0.08, 0.78), Vector3(x, 0.04, 0))
	LowPoly.box(root, wood, Vector3(1.08, 0.5, 0.7), Vector3(0, 0.33, 0))
	LowPoly.box(root, wood_dark, Vector3(1.12, 0.06, 0.74), Vector3(0, 0.6, 0))
	LowPoly.box(root, wood, Vector3(1.08, 0.18, 0.7), Vector3(0, 0.71, 0))
	for x: float in [-0.36, 0.0, 0.36]:
		LowPoly.box(root, iron, Vector3(0.07, 0.72, 0.74), Vector3(x, 0.44, 0))
	LowPoly.box(root, brass, Vector3(0.16, 0.18, 0.05), Vector3(0, 0.55, 0.37))
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.1, 0.85, 0.72)
	return {"shape": shape, "offset": Vector3(0, 0.42, 0), "light": null}


## Kenney workbench with an axe and a pickaxe resting on top.
static func _workbench(root: Node3D) -> Dictionary:
	var bench: Node3D = preload("res://assets/third_party/kenney/survival-kit/workbench.glb").instantiate()
	bench.scale = Vector3.ONE * 4.0
	root.add_child(bench)
	var pick: Node3D = preload("res://assets/third_party/kenney/survival-kit/tool-pickaxe.glb").instantiate()
	pick.position = Vector3(-0.23, 0.96, -0.16)
	pick.rotation_degrees = Vector3(85, 18, 0)
	pick.scale = Vector3.ONE * 3.3
	root.add_child(pick)
	var axe: Node3D = preload("res://assets/third_party/kenney/survival-kit/tool-axe.glb").instantiate()
	axe.position = Vector3(0.33, 0.95, 0.11)
	axe.rotation_degrees = Vector3(-78, -18, 0)
	axe.scale = Vector3.ONE * 3.1
	root.add_child(axe)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.32, 0.97, 0.96)
	return {"shape": shape, "offset": Vector3(0, 0.47, 0), "light": null}


## Potion bench: the Kenney workbench as the table, a bubbling cauldron on a
## small Kenney fire pit beside it and glowing bottles (red cure, orange
## strength, blue defense) on the top. No potion model exists in the project.
static func _alchemy(root: Node3D, ghost: bool) -> Dictionary:
	var bench: Node3D = preload("res://assets/third_party/kenney/survival-kit/workbench.glb").instantiate()
	bench.scale = Vector3.ONE * 4.0
	bench.position = Vector3(-0.28, 0, 0)
	root.add_child(bench)
	var glow := 0.0 if ghost else 0.9
	var bottles := [["#e2384a", Vector3(-0.62, 0.97, 0.08), 0.11], ["#ff8a2a", Vector3(-0.36, 0.97, -0.14), 0.13], ["#3f8cff", Vector3(-0.1, 0.97, 0.1), 0.1]]
	var cork := LowPoly.material("#a27a4c")
	for spec: Array in bottles:
		var bottle := LowPoly.loft(root, LowPoly.material(spec[0], 0.0, glow), [
			Vector4(0.0, 0.03, 0.03, 0), Vector4(0.02, spec[2], spec[2], 0), Vector4(spec[2] * 1.6, spec[2] * 1.05, spec[2] * 1.05, 0),
			Vector4(spec[2] * 2.3, 0.04, 0.04, 0), Vector4(spec[2] * 2.9, 0.035, 0.035, 0)], 8)
		bottle.position = spec[1]
		LowPoly.box(root, cork, Vector3(0.06, 0.06, 0.06), spec[1] + Vector3(0, spec[2] * 3.0, 0))
	var pit: Node3D = preload("res://assets/third_party/kenney/survival-kit/campfire-pit.glb").instantiate()
	pit.scale = Vector3.ONE * 1.6
	pit.position = Vector3(0.62, 0, 0.05)
	root.add_child(pit)
	var iron := LowPoly.material("#3b3d42", 0.6)
	var pot := LowPoly.loft(root, iron, [
		Vector4(0.12, 0.14, 0.14, 0), Vector4(0.2, 0.3, 0.3, 0), Vector4(0.42, 0.34, 0.34, 0),
		Vector4(0.62, 0.29, 0.29, 0), Vector4(0.66, 0.31, 0.31, 0)], 10)
	pot.position = Vector3(0.62, 0, 0.05)
	var brew := LowPoly.material("#7be04a", 0.0, glow * 1.4)
	LowPoly.loft(root, brew, [Vector4(0.6, 0.27, 0.27, 0), Vector4(0.61, 0.0, 0.0, 0)], 10).position = Vector3(0.62, 0, 0.05)
	for leg: float in [-1.0, 1.0]:
		LowPoly.limb(root, iron, Vector3(0.62 + leg * 0.36, 0, 0.05), Vector3(0.62 + leg * 0.36, 0.9, 0.05), 0.025, 0.025, 4)
	LowPoly.limb(root, iron, Vector3(0.24, 0.9, 0.05), Vector3(1.0, 0.9, 0.05), 0.02, 0.02, 4)
	var light: OmniLight3D
	if not ghost:
		_embers(root, Vector3(0.62, 0.66, 0.05), 10, 0.18)
		light = OmniLight3D.new()
		light.position = Vector3(0.62, 0.95, 0.05)
		light.light_color = Color("#9cff6a")
		light.omni_range = 3.2
		light.light_energy = 0.7
		root.add_child(light)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.8, 0.97, 0.96)
	return {"shape": shape, "offset": Vector3(0, 0.47, 0), "light": light}


## Adventurer tent: reuses the sculpted camp shelter (canvas A-frame + lantern).
static func _tent(root: Node3D, ghost: bool) -> Dictionary:
	var shelter := StaticBody3D.new()
	shelter.set_script(preload("res://scripts/world/camp_shelter.gd"))
	shelter.name = "Shelter"
	# The build site owns the collider; this body only carries the visuals.
	shelter.collision_layer = 0
	shelter.collision_mask = 0
	if ghost:
		shelter.set("lantern_day_energy", 0.0)
		shelter.set("lantern_night_energy", 0.0)
	root.add_child(shelter)
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.46, 1.86, 2.48)
	return {"shape": shape, "offset": Vector3(0, 0.93, 0), "light": null}


static func _torch(root: Node3D, ghost: bool) -> Dictionary:
	var wood := LowPoly.material("#5c3f29")
	var iron := LowPoly.material("#3c3f44", 0.3)
	LowPoly.limb(root, wood, Vector3(0, -0.05, 0), Vector3(0, 1.6, 0), 0.09, 0.07, 6)
	LowPoly.box(root, iron, Vector3(0.24, 0.05, 0.05), Vector3(0, 1.3, 0))
	LowPoly.loft(root, iron, [
		Vector4(1.55, 0.08, 0.08, 0), Vector4(1.68, 0.2, 0.2, 0), Vector4(1.78, 0.22, 0.22, 0),
	], 7)
	for i in 4:
		var a := i * TAU / 4.0
		LowPoly.box(root, iron, Vector3(0.12, 0.05, 0.05), Vector3(cos(a) * 0.15, 0.25, sin(a) * 0.15), Vector3(0, -rad_to_deg(a), 0))
	var light: OmniLight3D = null
	if not ghost:
		_flame(root, Vector3(0, 1.78, 0), 0.55)
		light = OmniLight3D.new()
		light.light_color = Color(1.0, 0.62, 0.3)
		light.light_energy = 1.4
		light.omni_range = 6.5
		light.position = Vector3(0, 2.1, 0)
		light.shadow_enabled = false
		root.add_child(light)
		_embers(root, Vector3(0, 1.95, 0), 10, 0.12)
	var shape := CylinderShape3D.new()
	shape.radius = 0.22
	shape.height = 1.8
	return {"shape": shape, "offset": Vector3(0, 0.9, 0), "light": light}


static func _tower(root: Node3D, ghost: bool) -> Dictionary:
	var wood := LowPoly.material("#6b4b31")
	var plank := LowPoly.material("#8a6a45")
	var roof := LowPoly.material("#88362a")
	var cloth := LowPoly.material("#8c2b25")
	var emblem := LowPoly.material("#e0b553")
	var iron := LowPoly.material("#2e3034", 0.35)
	var corners := [Vector3(-0.75, 0, -0.75), Vector3(0.75, 0, -0.75), Vector3(0.75, 0, 0.75), Vector3(-0.75, 0, 0.75)]
	for c: Vector3 in corners:
		LowPoly.limb(root, wood, c * 1.08 + Vector3(0, -0.05, 0), c * 0.92 + Vector3(0, 3.05, 0), 0.13, 0.11, 6)
		LowPoly.limb(root, wood, c * 0.92 + Vector3(0, 3.0, 0), c * 0.92 + Vector3(0, 3.85, 0), 0.08, 0.08, 5)
	for i in 4:
		var a: Vector3 = corners[i] * 1.02
		var b: Vector3 = corners[(i + 1) % 4] * 1.02
		LowPoly.limb(root, plank, a + Vector3(0, 0.55, 0), b + Vector3(0, 1.95, 0), 0.05, 0.05, 4)
		LowPoly.limb(root, plank, b + Vector3(0, 0.55, 0), a + Vector3(0, 1.95, 0), 0.05, 0.05, 4)
		LowPoly.limb(root, plank, a * 0.92 + Vector3(0, 3.55, 0), b * 0.92 + Vector3(0, 3.55, 0), 0.05, 0.05, 4)
	LowPoly.box(root, plank, Vector3(2.0, 0.16, 2.0), Vector3(0, 3.05, 0))
	LowPoly.loft(root, roof, [
		Vector4(3.85, 1.35, 1.35, 0), Vector4(4.05, 1.2, 1.2, 0), Vector4(4.95, 0.05, 0.05, 0),
	], 4, PI / 4.0)
	# Ladder on the camp side.
	for side: float in [-1.0, 1.0]:
		LowPoly.limb(root, wood, Vector3(side * 0.25, 0, 1.15), Vector3(side * 0.25, 3.05, 0.85), 0.04, 0.04, 4)
	for i in 8:
		var y := 0.35 + i * 0.36
		var z := lerpf(1.15, 0.85, y / 3.05)
		LowPoly.box(root, plank, Vector3(0.55, 0.05, 0.06), Vector3(0, y, z))
	var banner := LowPoly.box(root, cloth, Vector3(0.04, 0.92, 0.52), Vector3(-1.05, 3.05, 0))
	banner.rotation_degrees.z = 4.0
	LowPoly.box(root, emblem, Vector3(0.05, 0.18, 0.18), Vector3(-1.06, 3.16, 0), Vector3(45, 0, 4))
	var light: OmniLight3D = null
	if not ghost:
		var lantern := LowPoly.material(Color(1.0, 0.72, 0.32), 0.0, 3.0)
		LowPoly.box(root, iron, Vector3(0.24, 0.04, 0.24), Vector3(0.6, 3.70, -0.6))
		LowPoly.box(root, lantern, Vector3(0.18, 0.24, 0.18), Vector3(0.6, 3.55, -0.6))
		LowPoly.box(root, iron, Vector3(0.22, 0.04, 0.22), Vector3(0.6, 3.41, -0.6))
		light = OmniLight3D.new()
		light.light_color = Color(1.0, 0.7, 0.38)
		light.light_energy = 1.1
		light.omni_range = 7.5
		light.position = Vector3(0.6, 3.4, -0.6)
		root.add_child(light)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.75, 3.2, 1.75)
	return {"shape": shape, "offset": Vector3(0, 1.6, 0), "light": light}


static func _hearth(root: Node3D) -> Dictionary:
	var stone_a := LowPoly.material("#8b8f93")
	var stone_b := LowPoly.material("#6f7377")
	var log_mat := LowPoly.material("#6b4a30")
	for i in 12:
		var a := i * TAU / 12.0
		var size := Vector3(0.34, 0.24 + 0.06 * sin(i * 2.7), 0.26)
		LowPoly.box(root, stone_a if i % 2 == 0 else stone_b, size,
			Vector3(cos(a) * 0.82, size.y * 0.5 - 0.02, sin(a) * 0.82), Vector3(sin(i) * 6.0, -rad_to_deg(a), 0))
	for i in 3:
		var a := i * TAU / 3.0 + 0.4
		LowPoly.limb(root, log_mat, Vector3(cos(a) * 0.55, 0.05, sin(a) * 0.55), Vector3(cos(a) * -0.05, 0.42, sin(a) * -0.05), 0.07, 0.05, 6)
	# Two log benches for resting by the fire.
	for a: float in [2.2, -0.65]:
		var center := Vector3(cos(a) * 1.85, 0.16, sin(a) * 1.85)
		var tangent := Vector3(-sin(a), 0, cos(a)) * 0.62
		LowPoly.limb(root, log_mat, center - tangent, center + tangent, 0.17, 0.16, 7)
	return {"shape": null, "offset": Vector3.ZERO, "light": null}


static func _flame(root: Node3D, pos: Vector3, size: float) -> void:
	var outer := LowPoly.material(Color(1.0, 0.42, 0.08), 0.0, 2.5)
	var inner := LowPoly.material(Color(1.0, 0.8, 0.25), 0.0, 3.0)
	for i in 2:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = size * (0.32 if i == 0 else 0.2)
		cone.height = size * (0.9 if i == 0 else 0.65)
		cone.radial_segments = 5
		cone.rings = 0
		var flame := MeshInstance3D.new()
		flame.name = "Flame%d" % i
		flame.mesh = cone
		flame.material_override = outer if i == 0 else inner
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.position = pos + Vector3(0, cone.height * 0.5, 0)
		root.add_child(flame)


static func _embers(root: Node3D, pos: Vector3, amount: int, spread: float) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = 1.4
	particles.position = pos
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particles.emission_sphere_radius = spread
	particles.direction = Vector3.UP
	particles.spread = 18.0
	particles.gravity = Vector3(0, 0.6, 0)
	particles.initial_velocity_min = 0.4
	particles.initial_velocity_max = 1.0
	particles.scale_amount_min = 0.5
	particles.scale_amount_max = 1.0
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.05
	mesh.material = LowPoly.material(Color(1.0, 0.6, 0.2), 0.0, 4.0)
	particles.mesh = mesh
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	particles.color_ramp = fade
	root.add_child(particles)
	return particles

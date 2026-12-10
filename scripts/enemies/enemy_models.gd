extends RefCounted
## Procedural low-poly creatures. Every model faces -Z and returns the parts the
## enemy script animates: "legs" (Array of [Node3D, phase]), "body", "head",
## "arms" and "materials" (for the hit flash).

const LowPoly = preload("res://scripts/core/low_poly.gd")


static func build(kind: String, root: Node3D) -> Dictionary:
	match kind:
		"goblin":
			return _goblin(root)
		"spider":
			return _spider(root)
		"troll":
			return _troll(root)
		"waystone_sentinel":
			return _waystone_sentinel(root)
		_:
			return _wolf(root)


static func _mats(colors: Dictionary) -> Dictionary:
	var out := {}
	for key: String in colors:
		out[key] = LowPoly.material(colors[key])
	return out


static func _waystone_sentinel(root: Node3D) -> Dictionary:
	var m := _mats({"basalt": "#485455", "edge": "#7e8270", "joint": "#272d2b", "moss": "#697858", "bronze": "#a77d50"})
	var heart := LowPoly.material("#ffb760", 0.18, 1.1)
	var body := LowPoly.group("Body", root, Vector3.UP * 1.16)
	LowPoly.loft(body, m["joint"], [Vector4(-0.18, 0.56, 0.36, 0), Vector4(0.36, 0.62, 0.40, 0), Vector4(0.68, 0.75, 0.43, 0)], 6, PI / 6)
	LowPoly.loft(body, m["basalt"], [Vector4(0.28, 0.50, 0.36, 0), Vector4(0.58, 0.83, 0.53, 0), Vector4(1.25, 0.96, 0.55, 0.04), Vector4(1.43, 0.59, 0.38, 0.03)], 7, PI / 7)
	var seal := LowPoly.group("Core", body, Vector3(0, 0.97, -0.54))
	LowPoly.box(seal, m["bronze"], Vector3(0.50, 0.50, 0.13), Vector3.ZERO, Vector3(0, 0, 45))
	LowPoly.box(seal, m["joint"], Vector3(0.38, 0.38, 0.13), Vector3(0, 0, -0.04), Vector3(0, 0, 45))
	LowPoly.box(seal, heart, Vector3(0.24, 0.24, 0.13), Vector3(0, 0, -0.10), Vector3(0, 0, 45))
	for side: float in [-1.0, 1.0]:
		LowPoly.box(body, m["bronze"], Vector3(0.11, 0.64, 0.16), Vector3(side * 0.26, 1.03, 0.52), Vector3(0, 0, side * 27.0))
		LowPoly.box(body, heart, Vector3(0.043, 0.48, 0.17), Vector3(side * 0.26, 1.03, 0.57), Vector3(0, 0, side * 27.0))
	var head := LowPoly.group("Head", body, Vector3(0, 1.38, -0.14))
	LowPoly.loft(head, m["edge"], [Vector4(0, 0.27, 0.28, -0.07), Vector4(0.23, 0.40, 0.32, 0), Vector4(0.63, 0.39, 0.37, 0.02), Vector4(0.72, 0.24, 0.31, 0.045)], 6, PI / 6)
	LowPoly.box(head, m["joint"], Vector3(0.55, 0.14, 0.09), Vector3(0, 0.37, -0.31))
	var arms: Array = []
	var legs: Array = []
	for side: float in [-1.0, 1.0]:
		LowPoly.box(head, heart, Vector3(0.16, 0.044, 0.085), Vector3(side * 0.13, 0.37, -0.373), Vector3(0, 0, side * 9.0))
		var arm := LowPoly.group("Arm", body, Vector3(side * 0.94, 1.17, 0.04))
		LowPoly.loft(arm, m["edge"], [Vector4(-0.55, 0.21, 0.25, 0.03), Vector4(-0.12, 0.48, 0.47, 0), Vector4(0.26, 0.51, 0.49, 0.04), Vector4(0.52, 0.34, 0.35, 0.08)], 6, PI / 12)
		LowPoly.limb(arm, m["joint"], Vector3(0, -0.46, 0), Vector3(side * 0.15, -0.84, 0.05), 0.22, 0.27, 6)
		LowPoly.loft(arm, m["basalt"], [Vector4(-1.55, 0.25, 0.33, -0.10), Vector4(-1.34, 0.42, 0.42, -0.06), Vector4(-0.85, 0.38, 0.37, 0.0), Vector4(-0.69, 0.24, 0.29, 0.0)], 6, PI / 9)
		LowPoly.box(arm, heart, Vector3(0.27, 0.052, 0.065), Vector3(0, -1.18, -0.398), Vector3(0, 0, side * 26))
		LowPoly.box(arm, m["moss"], Vector3(0.36, 0.12, 0.48), Vector3(side * 0.04, 0.42, 0.075), Vector3(12, side * 18, side * 12))
		arms.append(arm)
		var leg := LowPoly.group("Leg", body, Vector3(side * 0.39, 0.0, 0.03))
		LowPoly.limb(leg, m["joint"], Vector3.ZERO, Vector3(side * 0.09, -0.62, 0), 0.25, 0.23, 5)
		LowPoly.loft(leg, m["basalt"], [Vector4(-1.15, 0.31, 0.43, -0.14), Vector4(-0.99, 0.35, 0.46, -0.16), Vector4(-0.51, 0.31, 0.29, -0.02), Vector4(-0.37, 0.23, 0.25, 0.03)], 6, PI / 6)
		legs.append([leg, PI if side > 0 else 0.0])
	return {"body": body, "head": head, "arms": arms, "legs": legs, "materials": m.values(), "heart": heart, "bar": 3.54}


static func _eyes(parent: Node3D, color: Color, points: Array, size: float) -> void:
	var mat := LowPoly.material(color, 0.0, 4.0)
	for p: Vector3 in points:
		LowPoly.box(parent, mat, Vector3.ONE * size, p)


static func _wolf(root: Node3D) -> Dictionary:
	var m := _mats({"fur": "#5d6169", "dark": "#383b41", "belly": "#8c9096", "nose": "#1b1b1e", "fang": "#e9e3d3"})
	var body := LowPoly.group("Body", root, Vector3(0, 0.6, 0))
	LowPoly.box(body, m["fur"], Vector3(0.44, 0.42, 0.92), Vector3(0, 0.05, 0.05))
	LowPoly.box(body, m["dark"], Vector3(0.5, 0.48, 0.4), Vector3(0, 0.12, -0.3), Vector3(-8, 0, 0))
	LowPoly.box(body, m["belly"], Vector3(0.34, 0.12, 0.7), Vector3(0, -0.15, 0.05))
	# Spiky mane along the back.
	for i in 5:
		LowPoly.box(body, m["dark"], Vector3(0.1, 0.16, 0.12), Vector3(0, 0.31 - i * 0.015, -0.3 + i * 0.16), Vector3(-25, 0, 0))
	var head := LowPoly.group("Head", body, Vector3(0, 0.28, -0.55))
	LowPoly.box(head, m["fur"], Vector3(0.34, 0.3, 0.34), Vector3(0, 0, 0))
	LowPoly.box(head, m["belly"], Vector3(0.2, 0.16, 0.3), Vector3(0, -0.06, -0.27))
	LowPoly.box(head, m["nose"], Vector3(0.08, 0.06, 0.06), Vector3(0, -0.0, -0.43))
	for side: float in [-1.0, 1.0]:
		LowPoly.limb(head, m["dark"], Vector3(side * 0.1, 0.13, 0.05), Vector3(side * 0.13, 0.33, 0.1), 0.06, 0.01, 4)
		LowPoly.box(head, m["fang"], Vector3(0.025, 0.06, 0.025), Vector3(side * 0.06, -0.16, -0.36))
	_eyes(head, Color(1.0, 0.82, 0.2), [Vector3(-0.09, 0.05, -0.17), Vector3(0.09, 0.05, -0.17)], 0.05)
	LowPoly.limb(body, m["fur"], Vector3(0, 0.15, 0.48), Vector3(0, -0.05, 0.95), 0.08, 0.03, 5)
	var legs: Array = []
	var spots := [Vector3(-0.15, -0.05, -0.3), Vector3(0.15, -0.05, -0.3), Vector3(-0.15, -0.05, 0.38), Vector3(0.15, -0.05, 0.38)]
	var phases := [0.0, PI, PI, 0.0]
	for i in 4:
		var leg := LowPoly.group("Leg%d" % i, body, spots[i])
		LowPoly.limb(leg, m["fur"], Vector3.ZERO, Vector3(0, -0.52, 0.02), 0.075, 0.05, 5)
		LowPoly.box(leg, m["dark"], Vector3(0.1, 0.06, 0.14), Vector3(0, -0.53, -0.03))
		legs.append([leg, phases[i]])
	return {"legs": legs, "body": body, "head": head, "arms": [], "materials": m.values(), "bar": 1.45}


static func _goblin(root: Node3D) -> Dictionary:
	var m := _mats({"skin": "#6f9140", "vest": "#5b3b2a", "cloth": "#8a6d3b", "dark": "#2c2621", "club": "#6b4a2b", "metal": "#7d8a90"})
	var body := LowPoly.group("Body", root, Vector3(0, 0.42, 0))
	LowPoly.loft(body, m["vest"], [
		Vector4(0.0, 0.2, 0.16, 0.02), Vector4(0.22, 0.22, 0.18, 0.0), Vector4(0.42, 0.2, 0.15, -0.03), Vector4(0.5, 0.1, 0.09, -0.04),
	], 7)
	LowPoly.loft(body, m["cloth"], [Vector4(-0.08, 0.23, 0.19, 0.02), Vector4(0.06, 0.21, 0.18, 0.02)], 7)
	var head := LowPoly.group("Head", body, Vector3(0, 0.5, -0.06))
	LowPoly.loft(head, m["skin"], [
		Vector4(0.0, 0.12, 0.13, -0.02), Vector4(0.12, 0.2, 0.19, -0.02), Vector4(0.28, 0.17, 0.17, 0.0), Vector4(0.36, 0.06, 0.07, 0.02),
	], 8)
	LowPoly.limb(head, m["skin"], Vector3(0, 0.14, -0.16), Vector3(0, 0.08, -0.3), 0.05, 0.02, 4)
	for side: float in [-1.0, 1.0]:
		var ear := LowPoly.limb(head, m["skin"], Vector3(side * 0.17, 0.17, 0.0), Vector3(side * 0.5, 0.26, 0.08), 0.06, 0.01, 4)
		ear.scale = Vector3(1, 1, 0.4)
	_eyes(head, Color(1.0, 0.9, 0.25), [Vector3(-0.08, 0.17, -0.17), Vector3(0.08, 0.17, -0.17)], 0.045)
	var arms: Array = []
	for side: float in [-1.0, 1.0]:
		var arm := LowPoly.group("Arm", body, Vector3(side * 0.24, 0.4, 0))
		LowPoly.limb(arm, m["skin"], Vector3.ZERO, Vector3(side * 0.04, -0.38, -0.04), 0.055, 0.045, 5)
		arms.append(arm)
	var club := LowPoly.group("Club", arms[1], Vector3(0.04, -0.4, -0.06))
	club.rotation_degrees.x = 70.0
	LowPoly.limb(club, m["club"], Vector3(0, -0.05, 0), Vector3(0, 0.55, 0), 0.035, 0.09, 6)
	for i in 3:
		LowPoly.box(club, m["metal"], Vector3(0.04, 0.04, 0.04), Vector3(sin(i * 2.1) * 0.09, 0.4 + i * 0.05, cos(i * 2.1) * 0.09))
	var legs: Array = []
	for side: float in [-1.0, 1.0]:
		var leg := LowPoly.group("Leg", body, Vector3(side * 0.1, 0.0, 0))
		LowPoly.limb(leg, m["skin"], Vector3.ZERO, Vector3(0, -0.4, 0), 0.06, 0.05, 5)
		LowPoly.box(leg, m["dark"], Vector3(0.11, 0.06, 0.18), Vector3(0, -0.41, -0.04))
		legs.append([leg, 0.0 if side < 0 else PI])
	return {"legs": legs, "body": body, "head": head, "arms": arms, "materials": m.values(), "bar": 1.55}


static func _spider(root: Node3D) -> Dictionary:
	var m := _mats({"shell": "#2e2933", "dark": "#1d1a21", "joint": "#4a3f52"})
	var glow := LowPoly.material(Color(0.7, 0.3, 1.0), 0.0, 2.2)
	var body := LowPoly.group("Body", root, Vector3(0, 0.55, 0))
	var abdomen := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.42
	sphere.height = 0.84
	sphere.radial_segments = 8
	sphere.rings = 5
	abdomen.mesh = sphere
	abdomen.material_override = m["shell"]
	abdomen.position = Vector3(0, 0.12, 0.45)
	abdomen.scale = Vector3(1.0, 0.8, 1.25)
	body.add_child(abdomen)
	for i in 3:
		LowPoly.box(body, glow, Vector3(0.3 - i * 0.07, 0.03, 0.06), Vector3(0, 0.45 - i * 0.04, 0.3 + i * 0.18), Vector3(-20 - i * 12, 0, 0))
	var head := LowPoly.group("Head", body, Vector3(0, 0.0, -0.15))
	var thorax := MeshInstance3D.new()
	var thorax_mesh := SphereMesh.new()
	thorax_mesh.radius = 0.27
	thorax_mesh.height = 0.5
	thorax_mesh.radial_segments = 8
	thorax_mesh.rings = 4
	thorax.mesh = thorax_mesh
	thorax.material_override = m["dark"]
	head.add_child(thorax)
	_eyes(head, Color(1.0, 0.2, 0.2), [
		Vector3(-0.08, 0.1, -0.24), Vector3(0.08, 0.1, -0.24), Vector3(-0.14, 0.06, -0.2), Vector3(0.14, 0.06, -0.2),
	], 0.05)
	for side: float in [-1.0, 1.0]:
		LowPoly.limb(head, m["joint"], Vector3(side * 0.07, -0.08, -0.22), Vector3(side * 0.04, -0.28, -0.34), 0.04, 0.01, 4)
	var legs: Array = []
	for i in 4:
		for side: float in [-1.0, 1.0]:
			var z := -0.25 + i * 0.17
			var leg := LowPoly.group("Leg", body, Vector3(side * 0.18, 0.0, z))
			var knee := Vector3(side * 0.55, 0.32, (z - 0.05) * 0.6)
			var foot := Vector3(side * 0.95, -0.55, (z - 0.05) * 1.7)
			LowPoly.limb(leg, m["shell"], Vector3.ZERO, knee, 0.05, 0.04, 5)
			LowPoly.limb(leg, m["dark"], knee, foot, 0.04, 0.012, 5)
			legs.append([leg, (i % 2) * PI + (PI if side > 0 else 0.0)])
	var mats: Array = m.values()
	return {"legs": legs, "body": body, "head": head, "arms": [], "materials": mats, "bar": 1.35, "spider": true}


static func _troll(root: Node3D) -> Dictionary:
	var m := _mats({"skin": "#6b7d86", "dark": "#47555c", "cloth": "#5a4332", "nail": "#d8cdb4", "hair": "#2e3233"})
	var crystal := LowPoly.material(Color(0.72, 0.35, 1.0), 0.0, 3.0)
	var body := LowPoly.group("Body", root, Vector3(0, 1.05, 0))
	LowPoly.loft(body, m["skin"], [
		Vector4(-0.05, 0.55, 0.42, 0.05), Vector4(0.35, 0.68, 0.5, 0.0),
		Vector4(0.85, 0.85, 0.55, -0.12), Vector4(1.2, 0.7, 0.45, -0.25), Vector4(1.32, 0.35, 0.3, -0.3),
	], 9)
	LowPoly.loft(body, m["cloth"], [Vector4(-0.25, 0.6, 0.46, 0.05), Vector4(0.12, 0.62, 0.48, 0.05)], 9)
	# Rift crystals growing out of the back.
	var shards := [Vector3(0.0, 1.15, 0.25), Vector3(-0.35, 1.0, 0.3), Vector3(0.38, 0.95, 0.28), Vector3(0.12, 0.75, 0.42)]
	for i in shards.size():
		var tip: Vector3 = shards[i] + Vector3(0, 0.45 - i * 0.07, 0.25)
		LowPoly.limb(body, crystal, shards[i], tip, 0.13 - i * 0.015, 0.0, 4)
	var head := LowPoly.group("Head", body, Vector3(0, 1.3, -0.45))
	LowPoly.loft(head, m["skin"], [
		Vector4(-0.1, 0.2, 0.22, -0.05), Vector4(0.12, 0.28, 0.26, -0.02), Vector4(0.32, 0.22, 0.2, 0.02), Vector4(0.4, 0.08, 0.08, 0.04),
	], 8)
	LowPoly.box(head, m["dark"], Vector3(0.46, 0.1, 0.14), Vector3(0, 0.22, -0.2), Vector3(-15, 0, 0))
	LowPoly.limb(head, m["skin"], Vector3(0, 0.12, -0.22), Vector3(0, 0.0, -0.38), 0.09, 0.04, 5)
	for side: float in [-1.0, 1.0]:
		LowPoly.limb(head, m["nail"], Vector3(side * 0.12, -0.05, -0.2), Vector3(side * 0.16, 0.12, -0.3), 0.04, 0.008, 4)
	_eyes(head, Color(0.85, 0.5, 1.0), [Vector3(-0.1, 0.16, -0.27), Vector3(0.1, 0.16, -0.27)], 0.07)
	var arms: Array = []
	for side: float in [-1.0, 1.0]:
		var arm := LowPoly.group("Arm", body, Vector3(side * 0.78, 1.05, -0.15))
		LowPoly.limb(arm, m["skin"], Vector3.ZERO, Vector3(side * 0.15, -0.75, -0.1), 0.22, 0.17, 7)
		LowPoly.limb(arm, m["skin"], Vector3(side * 0.15, -0.75, -0.1), Vector3(side * 0.2, -1.45, -0.25), 0.18, 0.2, 7)
		LowPoly.box(arm, m["dark"], Vector3(0.42, 0.36, 0.42), Vector3(side * 0.2, -1.6, -0.28))
		arms.append(arm)
	var legs: Array = []
	for side: float in [-1.0, 1.0]:
		var leg := LowPoly.group("Leg", body, Vector3(side * 0.35, -0.05, 0.05))
		LowPoly.limb(leg, m["skin"], Vector3.ZERO, Vector3(side * 0.05, -0.95, 0), 0.24, 0.2, 7)
		LowPoly.box(leg, m["dark"], Vector3(0.42, 0.18, 0.55), Vector3(side * 0.05, -0.98, -0.1))
		legs.append([leg, 0.0 if side < 0 else PI])
	return {"legs": legs, "body": body, "head": head, "arms": arms, "materials": m.values(), "bar": 3.6}

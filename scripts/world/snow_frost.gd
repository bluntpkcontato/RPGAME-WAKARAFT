extends RefCounted
## O que quebra o branco vazio das Terras Nevadas: ondas talhadas pelo vento, placas de gelo
## erguidas, samambaias de geada, cristais miúdos e pingentes nas construções.

const SnowMap = preload("res://scripts/world/snow_map.gd")
const Kit = preload("res://scripts/world/snow_kit.gd")
const Ice = preload("res://scripts/world/snow_ice.gd")
const BLOCK := 40.0


static func scatter(lands: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 71222
	var white := Kit.mat("#e2edf9", 1.0)
	var clear := Kit.mat("#ffffff", 0.35, 1.0, 0.10)
	var fern := Kit.mat("#ffffff", 0.0, 0.55, 0.16, 0.03)
	var kinds := {}     # nome: [malha, material, alcance, sombra, raio da colisão]
	for i in 3:
		kinds["ridge%d" % i] = [Ice.ridge(900 + i), white, 90.0, true, 0.0]
		kinds["plates%d" % i] = [Ice.plates(930 + i, 4 + i), clear, 95.0, true, 0.75]
		kinds["fern%d" % i] = [Ice.fern(960 + i), fern, 60.0, false, 0.0]
		kinds["gem%d" % i] = [Kit.shards(990 + i, 0.85, 4), clear, 70.0, true, 0.0]
	var chunks := {}
	var put := func(kind: String, p: Vector2, size: float, yaw: float, up: float) -> void:
		var key := "%s|%d|%d" % [kind, floori(p.x / BLOCK), floori(p.y / BLOCK)]
		if not chunks.has(key):
			chunks[key] = []
		var wx := p.x + SnowMap.CENTER.x
		var wz := p.y + SnowMap.CENTER.y
		var tilt := Basis(Quaternion(Vector3.UP, WorldTerrain.normal_at(wx, wz)))
		var at: Vector3 = lands.call("_w", p.x, p.y, up * SnowMap.depth_at(wx, wz) - 0.04)
		(chunks[key] as Array).append(Transform3D((tilt * Basis(Vector3.UP, yaw)).scaled(Vector3.ONE * size), at))
	# O vento sopra sempre do mesmo lado: as cristas correm quase paralelas.
	for i in 520:
		var p := Vector2(rng.randf_range(-124, 124), rng.randf_range(-144, 144))
		if not lands.call("_open", p, 1.6):
			continue
		for k in rng.randi_range(1, 3):
			var q := p + Vector2(rng.randf_range(-2.6, 2.6), k * 1.9)
			if lands.call("_open", q, 1.4):
				put.call("ridge%d" % (rng.randi() % 3), q, rng.randf_range(0.65, 1.35), 0.50 + rng.randf_range(-0.16, 0.16), 0.75)
	for i in 260:
		var p := Vector2(rng.randf_range(-124, 124), rng.randf_range(-144, 144))
		if lands.call("_open", p, 1.2) and SnowMap.trail_at(p.x + SnowMap.CENTER.x, p.y + SnowMap.CENTER.y) > 4.0:
			# Perto do lago, do rio e dos picos o gelo empurra mais placas.
			var near_ice := SnowMap.ice_at(p.x + SnowMap.CENTER.x, p.y + SnowMap.CENTER.y) < 7.0 or p.distance_to(SnowMap.CRYSTALS) < 34.0
			if near_ice or i % 4 == 0:
				put.call("plates%d" % (i % 3), p, rng.randf_range(0.7, 1.45), rng.randf() * TAU, 0.3)
	for i in 620:
		var p := Vector2(rng.randf_range(-126, 126), rng.randf_range(-146, 146))
		if not lands.call("_open", p, 0.1):
			continue
		if i % 5 == 0:
			for k in rng.randi_range(1, 3):
				var q := p + Vector2(rng.randfn(0, 0.8), rng.randfn(0, 0.8))
				if lands.call("_open", q, 0.0):
					put.call("gem%d" % (k % 3), q, rng.randf_range(0.5, 1.15), rng.randf() * TAU, 0.5)
		else:
			for k in rng.randi_range(2, 4):
				var q := p + Vector2(rng.randfn(0, 1.0), rng.randfn(0, 1.0))
				if lands.call("_open", q, -0.3):
					put.call("fern%d" % (k % 3), q, rng.randf_range(0.6, 1.25), rng.randf() * TAU, 0.75)
	var root := Node3D.new()
	root.name = "SnowFrost"
	lands.add_child(root)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	root.add_child(body)
	for key: String in chunks:
		var info: Array = kinds[key.get_slice("|", 0)]
		var frames: Array = chunks[key]
		var mid := Vector3((float(key.get_slice("|", 1)) + 0.5) * BLOCK + SnowMap.CENTER.x, 0, (float(key.get_slice("|", 2)) + 0.5) * BLOCK + SnowMap.CENTER.y)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = info[0]
		mm.instance_count = frames.size()
		for i in frames.size():
			var t: Transform3D = frames[i]
			if float(info[4]) > 0.0:
				var shape := CylinderShape3D.new()
				shape.radius = float(info[4]) * t.basis.x.length()
				shape.height = 2.4
				var col := CollisionShape3D.new()
				col.shape = shape
				col.position = t.origin + Vector3(0, 0.8, 0)
				body.add_child(col)
			t.origin -= mid
			mm.set_instance_transform(i, t)
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = info[1]
		node.position = mid
		node.visibility_range_end = float(info[2])
		if not bool(info[3]):
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(node)

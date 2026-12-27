extends Node3D
## Povoa as Terras Nevadas: moradores e as coisas do dia a dia deles (iglu, buraco de pesca,
## varais de pele e peixe, caiaque). Nomes fixos: a rede depende do caminho do nó.

const WorldBuild = preload("res://scripts/core/world_build.gd")
const SnowMap = preload("res://scripts/world/snow_map.gd")
const Kit = preload("res://scripts/world/snow_kit.gd")
const Craft = preload("res://scripts/world/village_craft.gd")
const People = preload("res://scripts/game/snow_people.gd")
const VillageNpc = preload("res://scripts/world/village_npc.gd")
const SnowNpc = preload("res://scripts/world/snow_npc.gd")
const SnowKing = preload("res://scripts/world/snow_king.gd")
const Story = preload("res://scripts/game/snow_story.gd")
const WOOD := "#6e4a30"
const HIDE := "#b08a62"
const SEEN_FROM := 95.0


func _ready() -> void:
	WorldBuild.begin(self)
	VillageNpc.place_service(self, "blacksmith", _row(SnowMap.SMITHY), "Borin, Ferreiro do Gelo / Borin, Ice Blacksmith", "smith_snow", SnowMap.SMITHY.z)
	VillageNpc.place_service(self, "keeper", _row(SnowMap.CHEST), "", "", SnowMap.CHEST.z)
	VillageNpc.place_service(self, "merchant", _row(SnowMap.POTIONS, Vector3(0, 0, -0.72)), "Einar, Poções / Einar, Potions", "", SnowMap.POTIONS.z)   # atrás do balcão
	_igloo(Vector2(-27.0, 45.0), 0.75)
	_fishing_hole(Vector2(-16.6, 40.9))
	_drying_rack(Vector2(-88.6, 14.4), 2.12, false)
	_drying_rack(Vector2(-29.6, 51.2), 0.9, true)
	_drying_rack(Vector2(47.2, 104.6), -0.4, false)
	_kayak(Vector2(66.4, 70.2), 0.5)
	for g: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		g.visibility_range_end = SEEN_FROM
	for id: String in People.PEOPLE:
		var spec: Dictionary = People.PEOPLE[id]
		var npc := SnowNpc.new()
		npc.name = "Npc_" + id
		npc.quest_id = id
		npc.person = spec
		npc.position = SnowMap.world(spec["at"]) + Vector3.UP * 0.03
		add_child(npc)
		await WorldBuild.breathe()
	var king := SnowKing.new()
	king.name = "Npc_" + Story.BALTAR
	king.quest_id = Story.BALTAR
	king.person = Story.BALTAR_PERSON
	king.position = SnowMap.world(Story.BALTAR_PERSON["at"]) + Vector3.UP * 0.03
	add_child(king)
	WorldBuild.done(self)


## Lugar na fileira dos ofícios, com um passo a mais na direção em que ela olha.
func _row(place: Vector3, step := Vector3.ZERO) -> Vector3:
	return SnowMap.world(Vector2(place.x, place.y)) + step.rotated(Vector3.UP, place.z)


func _spot(title: String, at: Vector2, yaw: float) -> Node3D:
	var n := Craft.node(self, SnowMap.world(at), yaw)
	n.name = title
	return n


## Iglu de blocos em fiadas, com túnel de entrada para +Z.
func _igloo(at: Vector2, yaw: float) -> void:
	var n := _spot("Igloo", at, yaw)
	var tones := ["#dcecf8", "#cfe3f3", "#e6f2fb", "#c3dbef"]
	var r := 2.0
	Craft.ball(n, Kit.mat("#9fc2de", 0.0, 0.3), Vector3(0, -0.1, 0), r * 0.95)
	var rows := 7
	for row in rows:
		var lat := (row + 0.5) / rows * PI * 0.5
		var ring := cos(lat) * r
		var count := maxi(3, int(TAU * ring / 0.78))
		for i in count:
			var a := TAU * (i + 0.5 * (row % 2)) / count
			if row < 3 and absf(wrapf(a, -PI, PI)) < 0.42:
				continue
			Craft.block(n, Kit.mat(tones[(i * 3 + row) % 4], 0.25, 0.15), Vector3(TAU * ring / count * 0.96, 0.47, 0.32),
				Vector3(sin(a) * ring, sin(lat) * r - 0.05, cos(a) * ring), Vector3(-rad_to_deg(lat), rad_to_deg(a), 0), 0.07)
	for z: float in [1.95, 2.40, 2.85]:
		for i in 6:
			var a := PI * (i + 0.5) / 6.0
			Craft.block(n, Kit.mat(tones[i % 4], 0.3, 0.15), Vector3(0.24, 0.42, 0.43), Vector3(cos(a) * 0.72, sin(a) * 0.86, z), Vector3(0, 0, rad_to_deg(a)), 0.05)
	Craft.block(n, Craft.mat("cloth", HIDE), Vector3(1.05, 1.1, 0.06), Vector3(0, 0.42, 1.86), Vector3.ZERO, 0.02)
	# Neve amontoada no pé, arco de presas na boca do túnel e um lampião de óleo aceso.
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for i in 13:
		var a := lerpf(0.62, TAU - 0.62, i / 12.0)
		Craft.ball(n, Kit.mat("#edf6ff"), Vector3(sin(a) * 2.08, 0.0, cos(a) * 2.08), 0.5, Vector3(rng.randf_range(1.0, 1.4), rng.randf_range(0.5, 0.85), rng.randf_range(0.8, 1.1)))
	for s: float in [-1.0, 1.0]:
		Craft.tube(n, Craft.mat("cloth", "#efe6cf"), Craft.arc_points(Vector3(s * 1.02, -0.1, 3.12), Vector3(s * 1.12, 1.15, 3.14), Vector3(s * 0.10, 1.42, 3.10), 8), [0.10, 0.10, 0.095, 0.09, 0.08, 0.07, 0.055, 0.04, 0.02], 7)
	Craft.tube(n, Craft.mat("iron", "#353942"), [Vector3(0, 1.38, 3.12), Vector3(0, 1.22, 3.12)], 0.015, 5)
	Craft.block(n, Craft.mat("glow", "#ffc566", 1.4), Vector3(0.15, 0.2, 0.15), Vector3(0, 1.12, 3.12), Vector3.ZERO, 0.03)
	Craft.solid(n, Vector3(0, 0.9, 0), Vector3(3.5, 1.9, 3.5))
	Craft.solid(n, Vector3(0, 0.5, 2.3), Vector3(1.8, 1.1, 1.5))
	Craft.bake(n)


## Buraco aberto no gelo, com vara apoiada, banquinho e peixes na neve.
func _fishing_hole(at: Vector2) -> void:
	var n := _spot("FishingHole", at, 0.4)
	Craft.lathe(n, Kit.mat("#0d3d56", 0.0, 0.9), [Vector2(0, 0.045), Vector2(0.50, 0.045)], Vector3.ZERO, 14)
	for i in 11:
		var a := TAU * i / 11.0
		Craft.block(n, Kit.mat("#bfe2f4", 0.4, 0.4), Vector3(0.34, 0.16 + 0.06 * (i % 3), 0.24), Vector3(sin(a) * 0.62, 0.06, cos(a) * 0.62), Vector3(0, rad_to_deg(a), 0), 0.05)
	for s: float in [-0.12, 0.12]:
		Craft.tube(n, Craft.mat("wood", WOOD), [Vector3(-0.95 + s, 0, 0.1), Vector3(-0.95 - s, 0.62, 0.1)], 0.03, 5)
	Craft.tube(n, Craft.mat("wood", WOOD), [Vector3(-1.7, 0.22, 0.1), Vector3(-0.95, 0.56, 0.1), Vector3(-0.05, 0.92, 0.02)], [0.035, 0.028, 0.012], 6)
	Craft.tube(n, Craft.mat("cloth", "#e6e0d0"), [Vector3(-0.05, 0.92, 0.02), Vector3(0, 0.04, 0)], 0.007, 4)
	for i in 3:
		Craft.ball(n, Craft.mat("cloth", "#8fb3c8"), Vector3(0.9 + i * 0.2, 0.07, -0.5 + i * 0.12), 0.1, Vector3(0.7, 0.5, 2.3))
	Craft.bake(n)


## Varal de troncos: peles esticadas ou peixe secando ao vento.
func _drying_rack(at: Vector2, yaw: float, fish: bool) -> void:
	var n := _spot("DryingRack", at, yaw)
	var wood := Craft.mat("wood", WOOD)
	for x: float in [-1.4, 1.4]:
		for s: float in [-1.0, 1.0]:
			Craft.tube(n, wood, [Vector3(x, -0.2, 0.55 * s), Vector3(x, 2.15, -0.10 * s)], 0.055, 6)
	Craft.tube(n, wood, [Vector3(-1.75, 1.98, 0), Vector3(1.75, 1.98, 0)], 0.06, 7)
	if fish:
		for i in 9:
			var x := -1.2 + i * 0.3
			Craft.tube(n, Craft.mat("cloth", "#4a3020"), [Vector3(x, 1.98, 0), Vector3(x, 1.72, 0)], 0.012, 4)
			Craft.ball(n, Craft.mat("cloth", ["#c98f6b", "#b97a58", "#8fb3c8"][i % 3]), Vector3(x, 1.45, 0), 0.10, Vector3(0.8, 2.6, 0.5))
	else:
		for k in 2:
			var c := -0.68 + k * 1.36
			var shape := PackedVector2Array([Vector2(-0.52, 0), Vector2(-0.30, -0.10), Vector2(0.30, -0.10), Vector2(0.52, 0), Vector2(0.40, -0.55),
				Vector2(0.56, -1.15), Vector2(0.28, -1.05), Vector2(0, -1.32), Vector2(-0.28, -1.05), Vector2(-0.56, -1.15), Vector2(-0.40, -0.55)])
			shape.reverse()
			Craft.slab(n, Craft.mat("cloth", [HIDE, "#8a6b50"][k]), shape, 0.05, Vector3(c, 1.93, 0))
	Craft.solid(n, Vector3(0, 1.0, 0), Vector3(3.0, 2.0, 0.6))
	Craft.bake(n)


## Caiaque de pele sobre dois cavaletes, com o remo.
func _kayak(at: Vector2, yaw: float) -> void:
	var n := _spot("Kayak", at, yaw)
	var hull := Craft.mat("cloth", "#c2a478")
	Craft.tube(n, hull, [Vector3(-2.35, 0.98, 0), Vector3(-1.6, 0.82, 0), Vector3(0, 0.76, 0), Vector3(1.6, 0.82, 0), Vector3(2.35, 0.98, 0)], [0.02, 0.18, 0.29, 0.18, 0.02], 10)
	for x: float in [-1.5, -0.75, 0.75, 1.5]:
		var r := 0.30 if absf(x) < 1.0 else 0.215
		Craft.tube(n, Craft.mat("cloth", "#7a5236"), [Vector3(x - 0.03, 0.78, 0), Vector3(x + 0.03, 0.78, 0)], r, 10)
	Craft.tube(n, Craft.mat("wood", WOOD), Craft.circle_points(Vector3(0, 1.04, 0), 0.24, 0.0, TAU, 14), 0.035, 5)
	for x: float in [-1.1, 1.1]:
		for s: float in [-1.0, 1.0]:
			Craft.tube(n, Craft.mat("wood", WOOD), [Vector3(x, -0.15, 0.42 * s), Vector3(x, 0.78, -0.30 * s)], 0.05, 6)
	Craft.tube(n, Craft.mat("wood", "#8a5a38"), [Vector3(-1.25, 0.05, 0.62), Vector3(1.1, 1.0, 0.36)], 0.025, 6)
	Craft.solid(n, Vector3(0, 0.6, 0), Vector3(4.0, 1.2, 0.8))
	Craft.bake(n)

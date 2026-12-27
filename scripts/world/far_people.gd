extends Node3D
## Põe no mundo os moradores com missão e as coisas para achar dos lugares novos.
## Nomes fixos em todo mundo: as chamadas de rede dependem do caminho do nó.

const WorldBuild = preload("res://scripts/core/world_build.gd")
const FarQuests = preload("res://scripts/game/far_quests.gd")
const FarFind = preload("res://scripts/world/far_find.gd")
const FieldNpc = preload("res://scripts/world/field_quest_npc.gd")
const ClassMaster = preload("res://scripts/world/class_master.gd")
const Masteries = preload("res://scripts/game/masteries.gd")


func _ready() -> void:
	WorldBuild.begin(self)
	for id: String in FarQuests.PEOPLE:
		var spec: Dictionary = FarQuests.PEOPLE[id]
		var npc := FieldNpc.new()
		npc.name = "Npc_" + id
		npc.quest_id = id
		npc.outfit = spec["outfit"]
		npc.lines = spec["lines"]
		npc.rest_yaw = spec["yaw"]
		npc.position = WorldTerrain.snap(Vector3(spec["at"].x, 0, spec["at"].y), 0.03)
		add_child(npc)
		await WorldBuild.breathe()
	for id: String in Masteries.MASTERS:      # quem entrega set de classe fora da vila
		var home: Dictionary = Masteries.MASTERS[id]
		if not home.has("at"):
			continue
		var keeper := ClassMaster.new()
		keeper.name = id.to_pascal_case()
		keeper.master = id
		keeper.rest_yaw = home["yaw"]
		keeper.position = WorldTerrain.snap(Vector3(home["at"].x, 0, home["at"].y), 0.03)
		add_child(keeper)
		await WorldBuild.breathe()
	for id: String in FarQuests.QUESTS:
		for i in (FarQuests.QUESTS[id]["finds"] as Array).size():
			var find := FarFind.new()
			find.name = "Find_%s_%d" % [id, i]
			find.quest_id = id
			find.step = i
			add_child(find)
			await WorldBuild.breathe()
	for id: String in FarQuests.LORE:
		var text := FarFind.new()
		text.name = "Lore_" + id
		text.lore_id = id
		add_child(text)
		await WorldBuild.breathe()
	WorldBuild.done(self)

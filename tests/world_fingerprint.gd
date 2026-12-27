extends SceneTree
## Impressão digital do mundo gerado: duas versões iguais dão os mesmos números.
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var t := Time.get_ticks_msec()
	var world: Node = (load("res://scenes/world/main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await process_frame
	var land: GDScript = load("res://scripts/world/world_terrain.gd")
	print("RELEVO ", hash(land.get("_grid")))
	var wilds: Node = get_first_node_in_group("wilds")
	var all: Dictionary = wilds.get("_harvestables")
	var text := ""
	for key: String in all:
		text += "%s%v%f" % [key, all[key]["pos"], all[key]["scale"]]
	print("BOSQUE ", all.size(), " ", hash(text))
	var many := 0
	for kid: Node in wilds.get_children():
		if kid is MultiMeshInstance3D:
			many = hash([many, str(kid.name), (kid as MultiMeshInstance3D).multimesh.instance_count, (kid as MultiMeshInstance3D).multimesh.custom_aabb])
	print("PLANTAS ", many)
	print("tempo ", Time.get_ticks_msec() - t)
	quit()

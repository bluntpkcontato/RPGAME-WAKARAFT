extends Node3D

const ResourceNode = preload("res://scripts/world/resource_node.gd")
const NatureAssets = preload("res://scripts/world/nature_assets.gd")
const Stylized = preload("res://scripts/world/stylized_nature.gd")


func _ready() -> void:
	var nature := NatureAssets.new()
	ResourceNode.wrap_visual($Camp/Firewood, "wood", "GatherFirewood", null, Vector3.ZERO, 2, true)
	for visual: Node3D in $Undergrowth.get_children():
		var label := String(visual.name)
		if label.begins_with("Pebbles"):
			_mossy_rock(visual)
			ResourceNode.wrap_visual(visual, "stone", "Gather" + label, null, Vector3.ZERO, 1)
		elif label.begins_with("Stump"):
			ResourceNode.wrap_visual(visual, "wood", "Gather" + label, null, Vector3.ZERO, 2, true)
		elif label.begins_with("Grass"):
			# Replace the old mint-colored clumps while retaining authored placement.
			var leaves := MeshInstance3D.new()
			leaves.mesh = nature.get_mesh("grass_leafsLarge.glb", 1.1)
			leaves.position = visual.position
			leaves.rotation = visual.rotation
			$Undergrowth.add_child(leaves)
			visual.hide()


## Kenney rock_largeA has a teal "grass" cap that reads as a blue stone; show a
## mossy Quaternius rock of the same footprint instead (placement unchanged).
func _mossy_rock(visual: Node3D) -> void:
	if not Stylized.available():
		return
	var mesh := Stylized.rock(visual.get_index(), Vector3(1.25, 0.72, 1.05), false, Color("#c9c1ad"))
	if mesh == null:
		return
	for child: Node in visual.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).hide()
	var rock := MeshInstance3D.new()
	rock.name = "MossyRock"
	rock.mesh = mesh
	var s := visual.scale
	rock.scale = Vector3(1.0 / maxf(s.x, 0.01), 1.0 / maxf(s.y, 0.01), 1.0 / maxf(s.z, 0.01))
	visual.add_child(rock)

extends RefCounted
## Share the polished, rig-compatible basic garments across all avatars.
const PATH := "res://assets/characters/hero/polished_wardrobe.glb"
const PARTS := ["top__camisa", "top__colete", "top__tunica", "bottom__bermuda", "bottom__calca"]
static var _resources: Dictionary = {}


static func install(model: Node3D) -> bool:
	if _resources.is_empty():
		if not ResourceLoader.exists(PATH):
			return false
		var packed := load(PATH) as PackedScene
		if packed == null:
			return false
		var source := packed.instantiate()
		for node: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
			var key := str(node.name).trim_suffix("_polished")
			if key in PARTS and node.mesh != null and node.skin != null:
				_resources[key] = [node.mesh, node.skin]
		source.free()
	for part: String in PARTS:
		if not _resources.has(part):
			_resources.clear()
			return false
	for part: String in PARTS:
		var existing := model.find_child(part, true, false) as MeshInstance3D
		if existing != null:
			existing.mesh = _resources[part][0]
			existing.skin = _resources[part][1]
	return true

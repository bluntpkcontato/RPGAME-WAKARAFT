extends Node
## Legacy one-time static decoration shadow trim.
## Do not freeze NPCs or enemies based on a local camera: routines, combat and
## multiplayer are authoritative simulation. Visual scripts own their own sleep.

const TINY_PROP := 0.45


func _ready() -> void:
	var pace := preload("res://scripts/world/crowd_pace.gd").new()
	pace.name = "CrowdPace"
	add_child(pace)


func _process(_delta: float) -> void:
	if get_tree().current_scene == null:
		return
	_drop_tiny_shadows()
	set_process(false)


## Pedrinhas, velas, cacos e afins: mais de mil peças que só custavam na sombra.
## Também aplica corte por distância em malhas estáticas da vila/porto e luzes sem fade.
func _drop_tiny_shadows() -> void:
	var scene := get_tree().current_scene
	for root_name: String in ["Frontier", "StarterClearing"]:
		var root := scene.get_node_or_null(root_name)
		if root == null:
			continue
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			var piece := node as MeshInstance3D
			if piece.mesh == null:
				continue
			var size := (piece.global_transform.basis.get_scale() * piece.mesh.get_aabb().size).abs()
			if maxf(size.x, maxf(size.y, size.z)) < TINY_PROP:
				piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for node: Node in root.find_children("*", "OmniLight3D", true, false):
			var light := node as OmniLight3D
			if not light.distance_fade_enabled and light.omni_range <= 18.0:
				light.distance_fade_enabled = true
				light.distance_fade_begin = 38.0
				light.distance_fade_length = 14.0
	for path: String in ["Frontier/Village", "Frontier/CoastalRegion/Harbor"]:
		var area := scene.get_node_or_null(path)
		if area == null:
			continue
		for node: Node in area.find_children("*", "MeshInstance3D", true, false):
			var piece := node as MeshInstance3D
			if piece.visibility_range_end <= 0.0 and piece.skin == null:
				piece.visibility_range_end = 150.0

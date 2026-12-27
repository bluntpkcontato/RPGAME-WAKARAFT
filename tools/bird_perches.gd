extends SceneTree
## Acha onde um pássaro pode pousar de verdade (cumeeiras, muros, estacas, ruínas) medindo as
## malhas do mundo, e grava em assets/world/birds/perches.json. Rode de novo se uma vila, o porto
## ou as ruínas mudarem de forma:
##   godot --headless --path . --script res://tools/bird_perches.gd [-- village castle]
## (com nomes depois do --, só esses lugares são medidos de novo)

const Data = preload("res://scripts/game/game_data.gd")
const Village = preload("res://scripts/world/village.gd")
const STEP := 0.35
## nome: [centro x, centro z, meio lado x, meio lado z, quantos]
const PLACES := {
	"village": [-196.0, 4.0, 34.0, 34.0, 44], "castle": [-196.0, -62.0, 26.0, 24.0, 26],
	"harbor": [20.0, 318.0, 30.0, 32.0, 30], "abbey": [-190.0, 112.0, 24.0, 22.0, 26],
	"mill": [-188.0, 206.0, 24.0, 22.0, 24], "wreck": [-160.0, 316.0, 20.0, 18.0, 16],
	"camp": [-104.0, 312.0, 20.0, 18.0, 16], "headland": [106.0, 318.0, 22.0, 20.0, 20],
	"island": [78.0, 394.0, 20.0, 20.0, 18],
}


func _initialize() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	for i in 12:
		await process_frame
	var meshes := current_scene.find_children("*", "MeshInstance3D", true, false)
	var asked := OS.get_cmdline_user_args()
	var out: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/birds/perches.json")) if not asked.is_empty() else {}
	for place: String in PLACES:
		if not asked.is_empty() and not place in asked:
			continue
		var p: Array = PLACES[place]
		var area := AABB(Vector3(p[0] - p[2], -5, p[1] - p[3]), Vector3(p[2] * 2.0, 60, p[3] * 2.0))
		var faces := PackedVector3Array()
		for mi: MeshInstance3D in meshes:
			if mi.mesh == null or not mi.is_visible_in_tree() or mi.skin != null or _alive(mi):
				continue
			var box := mi.global_transform * mi.get_aabb()
			if not area.intersects(box) or maxf(box.size.x, box.size.z) > 47.0 or _soft(mi):
				continue
			faces.append_array(mi.global_transform * mi.mesh.get_faces())
		var soup := TriangleMesh.new()
		soup.create_from_faces(faces)
		var nx := int(p[2] * 2.0 / STEP)
		var nz := int(p[3] * 2.0 / STEP)
		var tall := PackedFloat32Array()
		tall.resize(nx * nz)
		for iz in nz:
			for ix in nx:
				var at := Vector3(p[0] - p[2] + ix * STEP, 60, p[1] - p[3] + iz * STEP)
				var hit := soup.intersect_ray(at, Vector3.DOWN)
				tall[iz * nx + ix] = (hit["position"] as Vector3).y if not hit.is_empty() else -99.0
		var spots: Array = []
		for iz in range(2, nz - 2):
			for ix in range(2, nx - 2):
				var y := tall[iz * nx + ix]
				var at := Vector3(p[0] - p[2] + ix * STEP, y, p[1] - p[3] + iz * STEP)
				if y < maxf(WorldTerrain.height_at(at.x, at.z), 0.0) + 1.1 or _under_open_roof(at):
					continue
				var top := true
				var lower := 0
				for dz in range(-2, 3):
					for dx in range(-2, 3):
						var other := tall[(iz + dz) * nx + ix + dx]
						top = top and other <= y + 0.05
						lower += 1 if other < y - 0.12 else 0
				if top and lower >= 6:      # cumeeira, quina ou ponta: não o meio de uma laje
					spots.append(at)
		spots.shuffle()
		var kept: Array = []
		for gap: float in [4.0, 2.2, 1.2]:
			for at: Vector3 in spots:
				if kept.size() >= int(p[4]):
					break
				var free := true
				for k: Vector3 in kept:
					free = free and k.distance_to(at) >= gap
				if free:
					kept.append(at)
		out[place] = kept.map(func(v: Vector3) -> Array: return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)])
		print("POLEIROS ", place, " triângulos=", faces.size() / 3, " candidatos=", spots.size(), " guardados=", kept.size())
	var file := FileAccess.open("res://assets/world/birds/perches.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(out))
	file.close()
	quit()


## Gente, bichos, o que se mexe sozinho e a parte do castelo que some com o herói dentro não servem de poleiro.
func _alive(node: Node) -> bool:
	while node != null and node != current_scene:
		if node.has_meta("live") or node is CharacterBody3D or node is Skeleton3D or node.is_in_group("npc_bodies") or node.name in ["CoastalLife", "AmbientLife", "BirdLife", "Casca", "Frente"]:
			return true
		node = node.get_parent()
	return false


## Vidro, água, fumaça e luz.
func _soft(mi: MeshInstance3D) -> bool:
	var mat := mi.get_active_material(0) if mi.mesh.get_surface_count() > 0 else null
	if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null and "water" in (mat as ShaderMaterial).shader.resource_path:
		return true
	return mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_ALPHA


## Casas em que se entra escondem o telhado: o pássaro ficaria parado no ar.
func _under_open_roof(at: Vector3) -> bool:
	var spots: Array = [[Village.CHURCH_AT, 8.0]]
	for recipe: Array in Village.HOUSES:
		if str(recipe[6]) in Village.ENTERABLE:
			spots.append([recipe[0], maxf(recipe[1], recipe[2]) * Village.CELL * 0.5 + 2.2])
	for s: Array in spots:
		var c: Vector3 = Data.VILLAGE_CENTER + s[0]
		if Vector2(at.x - c.x, at.z - c.z).length() < float(s[1]):
			return true
	return false

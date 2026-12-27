extends SceneTree
## Verifies all saved hairstyle IDs, the shared mesh cache, and skin/morph compatibility.
const Hero = preload("res://scripts/player/created_hero_visual.gd")
const FittedHair = preload("res://scripts/player/fitted_hair.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")

var _failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ", message)
		_failures += 1

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var hero := Hero.new()
	hero.in_world = false
	root.add_child(hero)
	var second := Hero.new()
	second.in_world = false
	root.add_child(second)
	await process_frame
	check(hero.get("_fitted_hair"), "new fitted hair asset installed")
	check(second.get("_fitted_hair"), "second hero installed")
	var meshes: Dictionary = {}
	for kind: String in ["masculino", "feminino"]:
		for id: String in Appearance.CHOICES["hair"]:
			var app := Appearance.defaults()
			app["top"] = "nenhuma"   # a gola da roupa afasta o cabelo; aqui interessa a malha inteira
			app["hair"] = id
			app["body_type"] = kind
			app["face_width"] = 1.0
			app["face_shape"] = "longo"
			hero.apply_appearance(app)
			second.apply_appearance(app)
			var expected := str(Appearance.CHOICES["hair"][id]["part"])
			var count := 0
			for name: String in hero._parts:
				if not name.begins_with("hair__"):
					continue
				var part: MeshInstance3D = hero._parts[name]
				if part.visible and part.mesh != null:
					count += 1
					check(name == expected, "only selected part is visible: " + id)
					check(part.skin != null and part.get_node_or_null(part.skeleton) is Skeleton3D, "hair follows skeleton: " + id)
					check(part.find_blend_shape_by_name("face_width") >= 0, "face width morph: " + id)
					check(part.mesh == second._parts[name].mesh, "mesh shared among heroes: " + id)
					meshes[id] = part.mesh
			check(count == (0 if expected.is_empty() else 1), "visible hair count for " + id)
	check(meshes.size() == Appearance.CHOICES["hair"].size() - 1 and meshes.size() == 22, "every hairstyle has its own mesh")
	var distinct := {}
	for id: String in meshes:
		distinct[meshes[id]] = true
	check(distinct.size() == meshes.size(), "no hairstyle repeats another one")
	var covered := Appearance.defaults()
	covered["top"] = "nenhuma"   # sem roupa por baixo: o cabelo volta à malha inteira
	covered["hair"] = "medio"
	covered["helm"] = "patrulheiro"
	hero.apply_appearance(covered)
	check(not hero._parts["hair__medio_ombro"].visible, "hood hides hair")
	covered["helm"] = "nenhum"
	hero.apply_appearance(covered)
	check(hero._parts["hair__medio_ombro"].visible and hero._parts["hair__medio_ombro"].mesh == meshes["medio"], "hair restored after removing hood")
	for hat: String in ["feiticeiro", "cacador"]:
		for id: String in meshes:
			covered["hair"] = id
			covered["helm"] = hat
			hero.apply_appearance(covered)
			second.apply_appearance(covered)
			var part: MeshInstance3D = hero._parts[str(Appearance.CHOICES["hair"][id]["part"])]
			check(part.visible and part.mesh.get_surface_count() == 1, "hair still shows below the hat: %s/%s" % [hat, id])
			check(part.mesh == second._parts[str(part.name)].mesh, "trimmed mesh shared: %s/%s" % [hat, id])
			var arrays: Array = part.mesh.surface_get_arrays(0)
			var highest := -1.0
			for i: int in arrays[Mesh.ARRAY_INDEX]:
				if not FittedHair.is_skullcap(arrays[Mesh.ARRAY_COLOR], i):
					highest = maxf(highest, (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)[i].y)
			check(highest <= Appearance.hat_line(covered) + 0.0001, "nothing above the brim: %s/%s" % [hat, id])
			covered["helm"] = "nenhum"
			hero.apply_appearance(covered)
			second.apply_appearance(covered)
			check(part.mesh == meshes[id], "full hair is back without the hat: %s/%s" % [hat, id])
	# o comprido cai por cima da capa: nas costas, nenhuma mecha por dentro dela
	covered["hair"] = "longo"
	covered["top"] = "arcano"
	hero.apply_appearance(covered)
	second.apply_appearance(covered)
	var long_hair: MeshInstance3D = hero._parts["hair__longo"]
	check(long_hair.mesh != meshes["longo"], "long hair moves out of the cape")
	check(long_hair.mesh == second._parts["hair__longo"].mesh, "draped mesh shared")
	check(_behind(long_hair) > _behind(long_hair, meshes["longo"]) + 0.02, "draped with the body shape applied")
	covered["top"] = "nenhuma"
	hero.apply_appearance(covered)
	check(long_hair.mesh == meshes["longo"], "long hair falls back without the cape")
	hero.queue_free()
	second.queue_free()
	await process_frame
	print("PASS: fitted hairstyles, appearance IDs, morphs and shared meshes") if _failures == 0 else printerr("FAILURES: ", _failures)
	quit(0 if _failures == 0 else 1)


## Até onde o cabelo vai para trás, no meio das costas, com as formas do corpo aplicadas.
func _behind(part: MeshInstance3D, mesh: ArrayMesh = null) -> float:
	var source := mesh if mesh != null else part.mesh as ArrayMesh
	var points: PackedVector3Array = source.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var shapes := source.surface_get_blend_shape_arrays(0)
	var far := 0.0
	for i in points.size():
		if absf(points[i].x) < 0.05 and absf(points[i].y - 1.3) < 0.03:
			var p := points[i]
			for k in shapes.size():
				p += ((shapes[k][Mesh.ARRAY_VERTEX] as PackedVector3Array)[i] - points[i]) * part.get_blend_shape_value(k)
			far = maxf(far, -p.z)
	return far

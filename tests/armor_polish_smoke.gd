extends SceneTree
## Verify shared fitted armor resources, normalized skin weights and finish.
const Hero = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ", message)
		failures += 1

func _run() -> void:
	var a := Hero.new()
	var b := Hero.new()
	a.in_world = false
	b.in_world = false
	root.add_child(a)
	root.add_child(b)
	await process_frame
	for set_id: String in ["ferro", "dragao_espiritual", "safira", "couro"]:
		var app := Appearance.defaults()
		for slot: String in ["helm", "top", "bottom", "gloves", "feet"]:
			if Appearance.CHOICES[slot].has(set_id):
				app[slot] = set_id
		a.apply_appearance(app)
		b.apply_appearance(app)
		for slot: String in ["top", "bottom", "gloves", "feet"]:
			var part: String = Appearance.CHOICES[slot][set_id]["part"]   # o nome da malha pode ser outro (cor da pintura)
			var ma := a._parts.get(part) as MeshInstance3D
			var mb := b._parts.get(part) as MeshInstance3D
			check(ma != null and mb != null, "part " + part)
			if ma == null or mb == null:
				continue
			check(ma.visible and ma.mesh == mb.mesh, "visible/shared " + part)
			check(ma.skin != null and ma.get_node_or_null(ma.skeleton) is Skeleton3D, "skin " + part)
			if set_id == "couro":
				var material := ma.get_active_material(0) as ShaderMaterial
				check(material != null and int(material.get_shader_parameter("sculpt_surface")) == 5, "armor shading " + part)
				check(material != null and is_equal_approx(float(material.get_shader_parameter("metal")), 0.12), "metalness " + part)
			else:
				_check_tailored(ma, part)
			var arrays := ma.mesh.surface_get_arrays(0)
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var per := int(weights.size() / vertices.size())
			var normalized := true
			for v in vertices.size():
				var total := 0.0
				for k in per:
					total += weights[v * per + k]
				if absf(total - 1.0) > 0.0002 and not is_zero_approx(total):
					printerr("weight sum: ", total, " at ", part)
					normalized = false
					break
			check(normalized, "normalized weights " + part)
	a.queue_free()
	b.queue_free()
	await process_frame
	if failures == 0:
		print("PASS: armor surfaces, shared meshes, leather finish, skin weights")
	quit(0 if failures == 0 else 1)


## Peças do alfaiate: metal brilha e nunca balança; couro e pano não brilham; o pano solto balança.
func _check_tailored(mi: MeshInstance3D, part: String) -> void:
	var plates := 0
	var swaying := 0
	for s in mi.mesh.get_surface_count():
		var kind := mi.mesh.surface_get_material(s).resource_name
		var material := mi.get_active_material(s) as ShaderMaterial
		check(material != null, "material " + part + " " + kind)
		if material == null:
			continue
		var shine: Variant = material.get_shader_parameter("metal")
		if kind == "Mat_Metal":
			plates += 1
			check(int(material.get_shader_parameter("sculpt_surface")) == 5 and shine != null and is_equal_approx(float(shine), 1.0), "metalness " + part)
		elif kind in ["Mat_Pano", "Mat_Couro"]:
			check(shine == null or is_zero_approx(float(shine)), "cloth and leather stay matte " + part)
		var arrays := mi.mesh.surface_get_arrays(s)
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var loose := 0
		for k in bones.size():
			if weights[k] > 0.01 and str(mi.skin.get_bind_name(bones[k])).begins_with("pano_"):
				loose += 1
		if kind == "Mat_Pano":
			swaying += loose
		else:
			check(loose == 0, "rigid %s has no cloth bones in %s (%d)" % [kind, part, loose])
	check(plates > 0, "has metal plates " + part)
	if part == "bottom__real":
		check(swaying > 0, "tabard sways " + part)

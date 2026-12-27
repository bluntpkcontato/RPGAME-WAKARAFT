extends SceneTree
## Regression test for the polished wardrobe and shared player styling.
const Hero = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, msg: String) -> void:
	if not ok:
		printerr("FAIL: ", msg)
		failures += 1

func _run() -> void:
	var hero := Hero.new()
	hero.in_world = false
	root.add_child(hero)
	var other := Hero.new()
	other.in_world = false
	root.add_child(other)
	await process_frame
	check(hero.get("_fitted_wardrobe"), "polished wardrobe installed")
	check(other.get("_fitted_wardrobe"), "polished wardrobe shared")
	for body: String in ["masculino", "feminino", "neutro"]:
		for pair: Array in [["camisa","bermuda","botas"], ["colete","calca","botas_fivela"], ["tunica","calca_cintas","sapatos"], ["casaco","calca","botas"], ["gibao","calca","sapatos"]]:
			var app := Appearance.defaults()
			app["body_type"] = body
			app["weight"] = 0.7
			app["muscle"] = 0.65
			app["top"] = pair[0]
			app["bottom"] = pair[1]
			app["feet"] = pair[2]
			app["gloves"] = "tiras"
			hero.apply_appearance(app)
			other.apply_appearance(app)
			for part: String in [Appearance.CHOICES["top"][pair[0]]["part"], Appearance.CHOICES["bottom"][pair[1]]["part"], Appearance.CHOICES["feet"][pair[2]]["part"], "gloves__tiras"]:
				var mesh := hero._parts[part] as MeshInstance3D
				check(mesh.visible and mesh.mesh != null, "visible: " + part)
				check(mesh.mesh.get_surface_count() >= 2, "cloth and trim: " + part)
				check(mesh.skin != null and mesh.get_node_or_null(mesh.skeleton) is Skeleton3D, "skin: " + part)
				check(mesh.find_blend_shape_by_name("body_heavy") >= 0, "body morph: " + part)
				var mat := mesh.get_active_material(0) as ShaderMaterial
				check(mat != null and int(mat.get_shader_parameter("sculpt_surface")) in [2, 4, 5], "sculpt cloth: " + part)
			# a cor escolhida tem de chegar à peça de cima e à calça
			for field: String in ["top", "bottom"]:
				var dyed := false
				var garment := hero._parts[Appearance.CHOICES[field][app[field]]["part"]] as MeshInstance3D
				for i in garment.mesh.get_surface_count():
					var m := garment.get_active_material(i) as ShaderMaterial
					dyed = dyed or m.get_shader_parameter("dye") == Appearance.color(field + "_color", app[field + "_color"])
				check(dyed, "dye: %s %s" % [field, app[field]])
	var old := Appearance.normalize({"top": "nenhuma", "top_color": "brasa", "bottom": "bermuda", "bottom_color": "castanho", "feet": "botas", "hair": "longo"})
	check(old["top"] == Appearance.DEFAULTS["top"] and old["hair"] == "longo", "old starter clothes upgraded")
	check(Appearance.normalize({"top": "nenhuma"})["top"] == "nenhuma", "shirtless is still a choice")
	hero.apply_profile({"class":"guardian","appearance":Appearance.defaults()})
	check(hero.anim != null and hero.anim.has_animation("Walk"), "walk animation preserved")
	check(hero.anim != null and hero.anim.has_animation("Attack1"), "attack animation preserved")
	hero.queue_free()
	other.queue_free()
	await process_frame
	if failures == 0:
		print("PASS: polished wardrobe, body morphs, dyes, sculpt materials and animations")
	quit(0 if failures == 0 else 1)

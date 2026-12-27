extends SceneTree
## Todo mapa cumpre docs/MUNDOS_NOVOS.md: relevo marcado, coleta, Elfo e testes. Não abre o mundo: roda em segundos.
##   godot --headless --path . --script res://tests/new_world_rules_smoke.gd

var _bad := 0


func _expect(ok: bool, what: String) -> void:
	print("  ok  " if ok else "  FALHOU  ", what)
	_bad += int(not ok)


func _text(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func _initialize() -> void:
	var terrain := _text("res://scripts/world/world_terrain.gd")
	var chooser := terrain.get_slice("static func realm(", 1).get_slice("static func ", 0)
	var elf: Dictionary = load("res://scripts/world/region_elf.gd").get_script_constant_map()["REALMS"]
	var harvest := _text("res://scripts/world/land_harvest.gd")
	var scripts := {}
	for file: String in DirAccess.get_files_at("res://scripts/world"):
		if file.ends_with(".gd"):
			scripts[file] = _text("res://scripts/world/" + file)
	# Mapa que existe na pasta e não foi inscrito.
	for file: String in scripts:
		if file.ends_with("_map.gd") and "static func holds(" in scripts[file]:
			var alias := ""
			for line: String in terrain.split("\n"):
				if line.begins_with("const ") and file in line:
					alias = line.trim_prefix("const ").get_slice(" ", 0)
			_expect(not alias.is_empty() and alias + ".holds(" in chooser, "%s está em WorldTerrain.realm()" % file)
	for realm: String in WorldTerrain.REALMS:
		_expect('"%s"' % realm in chooser, "%s: realm() o devolve" % realm)
		_expect('"%s"' % realm in _text("res://tests/relief_rules_smoke.gd"), "%s: relevo testado" % realm)
		if realm == "ermo":      # o primeiro mapa tem Elfo e coleta próprios
			continue
		_expect(elf.has(realm) and (elf[realm]["lines"] as Array).size() >= 3, "%s: tem Elfo" % realm)
		_expect('"%s"' % realm in _text("res://tests/land_harvest_smoke.gd"), "%s: coleta testada" % realm)
	var marked := scripts.values().filter(func(t: String) -> bool: return "mark_relief(" in t).size() - 1      # menos a própria definição
	_expect(marked >= WorldTerrain.REALMS.size() - 1, "chão marcado como relevo em cada mapa (%d)" % marked)
	_expect(harvest.count("(land: Node3D, ") >= WorldTerrain.REALMS.size() - 1, "coleta de cada mapa em land_harvest.gd")
	print("NEW WORLD RULES ", "PASS" if _bad == 0 else "FAIL (%d)" % _bad)
	quit(int(_bad > 0))

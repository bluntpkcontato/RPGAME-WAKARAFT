extends RefCounted
## Quem é GM neste computador. O anfitrião é sempre GM; os amigos promovidos com
## /gm ficam guardados aqui pelo código do computador deles, nunca pelo nome.

static var path := "user://gm_lista.cfg"


## Nome reservado: só quem é GM de verdade entra com ele.
static func reserved_name(display_name: String) -> bool:
	var clean := display_name.strip_edges().to_lower()
	return clean == "gm" or clean.begins_with("gm ") or clean.begins_with("[gm]")


static func all() -> Dictionary:
	var config := ConfigFile.new()
	var found := {}
	if config.load(path) == OK and config.has_section("gm"):
		for uid: String in config.get_section_keys("gm"):
			found[uid] = str(config.get_value("gm", uid, ""))
	return found


static func has(uid: String) -> bool:
	return not uid.is_empty() and all().has(uid)


static func add(uid: String, display_name: String) -> Error:
	if uid.is_empty():
		return ERR_INVALID_PARAMETER
	var config := ConfigFile.new()
	config.load(path)
	config.set_value("gm", uid, display_name)
	return config.save(path)


static func remove(uid: String) -> Error:
	var config := ConfigFile.new()
	if config.load(path) != OK or not config.has_section_key("gm", uid):
		return ERR_DOES_NOT_EXIST
	config.erase_section_key("gm", uid)
	return config.save(path)

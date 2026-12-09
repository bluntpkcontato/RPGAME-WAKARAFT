extends RefCounted

const VERSION := 1
const GameData = preload("res://scripts/game/game_data.gd")


static func write(path: String, snapshot: Dictionary) -> Error:
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored := file.store_var(snapshot)
	file.flush()
	var error := file.get_error()
	file.close()
	if not stored or error != OK:
		return ERR_FILE_CANT_WRITE
	if not _read_file(path).is_empty():
		var backup := DirAccess.rename_absolute(path, path + ".bak")
		if backup != OK:
			return backup
	return DirAccess.rename_absolute(temp, path)


static func read(path: String) -> Dictionary:
	var snapshot := _read_file(path)
	return snapshot if not snapshot.is_empty() else _read_file(path + ".bak")


static func _read_file(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 8:
		return {}
	var data: Variant = file.get_var(false)
	if not data is Dictionary or data.get("version") != VERSION:
		return {}
	for key: String in ["stash", "structures", "resources", "characters", "collected"]:
		if not data.get(key) is Dictionary:
			return {}
	for key: Variant in data["structures"]:
		var entry: Variant = data["structures"][key]
		if not key is String or not entry is Dictionary or not entry.get("pos") is Vector3:
			return {}
		var kind: Variant = entry.get("kind")
		if (kind != "hearth" and not GameData.BUILDABLES.has(kind)) or not entry["pos"].is_finite():
			return {}
	for record: Variant in data["characters"].values():
		if not record is Dictionary or not record.get("pos") is Vector3 or not record.get("gear") is Array:
			return {}
		for item: Variant in record["gear"]:
			if not item is String:
				return {}
	for state: Variant in data["resources"].values():
		if not state is Array or state.size() != 2 or not state[0] is int or not state[1] is bool:
			return {}
	return data

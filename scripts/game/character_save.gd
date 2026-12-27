extends RefCounted
## Save persistente de personagem (user://characters/<id>.save).
## Guarda progresso do herói entre mundos: nome, classe, aparência 3D, XP/nível,
## talentos, atributos, todas as armaduras/armas conquistadas, equipamento vestido
## e bolsa pessoal (técnica, frutas e poções). Escrita atômica com .tmp e .bak.

const VERSION := 1
const DIR := "user://characters"


static func slug(char_name: String) -> String:
	var raw := char_name.strip_edges().to_lower()
	var out := ""
	for i in raw.length():
		var c := raw[i]
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "_" or c == "-":
			out += c
		elif c == " ":
			out += "_"
	return out if not out.is_empty() else "heroi"


static func path_for(char_name: String, dir := DIR) -> String:
	return dir.path_join(slug(char_name) + ".save")


static func save_character(record: Dictionary, dir := DIR) -> Error:
	var char_name := str(record.get("name", "")).strip_edges()
	if char_name.is_empty():
		return ERR_INVALID_PARAMETER
	DirAccess.make_dir_recursive_absolute(dir)
	var payload := record.duplicate(true)
	payload["version"] = VERSION
	payload["name"] = char_name
	payload["saved_at"] = int(Time.get_unix_time_from_system())
	var path := path_for(char_name, dir)
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var ok := file.store_var(payload)
	file.flush()
	var err := file.get_error()
	file.close()
	if not ok or err != OK:
		return ERR_FILE_CANT_WRITE
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(temp, path)


static func load_character(char_name: String, dir := DIR) -> Dictionary:
	var path := path_for(char_name, dir)
	var data := _read_file(path)
	return data if not data.is_empty() else _read_file(path + ".bak")


static func list_characters(dir := DIR) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var d := DirAccess.open(dir)
	if d == null:
		return out
	d.list_dir_begin()
	var fname := d.get_next()
	while not fname.is_empty():
		if not d.current_is_dir() and fname.ends_with(".save"):
			var rec := _read_file(dir.path_join(fname))
			if not rec.is_empty():
				out.append(rec)
		fname = d.get_next()
	d.list_dir_end()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("saved_at", 0)) > int(b.get("saved_at", 0)))
	return out


static func delete_character(char_name: String, dir := DIR) -> Error:
	var path := path_for(char_name, dir)
	if FileAccess.file_exists(path + ".bak"):
		DirAccess.remove_absolute(path + ".bak")
	return DirAccess.remove_absolute(path) if FileAccess.file_exists(path) else OK


static func _read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 8:
		return {}
	var raw: Variant = file.get_var(false)
	file.close()
	if not raw is Dictionary:
		return {}
	var data := raw as Dictionary
	if int(data.get("version", -1)) != VERSION:
		return {}
	if not data.get("name") is String or str(data["name"]).strip_edges().is_empty():
		return {}
	if not data.get("gear") is Array:
		return {}
	return data

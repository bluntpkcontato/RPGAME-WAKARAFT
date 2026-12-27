extends RefCounted
## Leitura e gravação atômica do mundo salvo, com migração por versão.
## Para evoluir o formato no futuro: suba VERSION e registre o passo
## `v -> v + 1` em `_step_migrator(from_version)`.

const VERSION := 1
const MIN_VERSION := 1
const GameData = preload("res://scripts/game/game_data.gd")


static func write(path: String, snapshot: Dictionary) -> Error:
	var payload := snapshot
	if payload.get("version") != VERSION:
		payload = snapshot.duplicate()
		payload["version"] = VERSION
	# FileAccess não cria pasta: sem isto o mundo de cada personagem (user://worlds) nunca era gravado
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored := file.store_var(payload)
	file.flush()
	var error := file.get_error()
	file.close()
	if not stored or error != OK:
		return ERR_FILE_CANT_WRITE
	if not _read_file(path).is_empty():
		# Guarda uma cópia única antes da primeira sobrescrita pós-migração.
		var old_v := _raw_version(path)
		if old_v >= MIN_VERSION and old_v < VERSION:
			var archive := "%s.v%d.bak" % [path, old_v]
			if not FileAccess.file_exists(archive):
				DirAccess.copy_absolute(path, archive)
		var backup := DirAccess.rename_absolute(path, path + ".bak")
		if backup != OK:
			return backup
	elif FileAccess.file_exists(path):
		# Ilegível (versão mais nova do jogo ou arquivo estragado): guarda antes de escrever por cima.
		var rescue := DirAccess.copy_absolute(path, "%s.ilegivel-%d.bak" % [path, int(Time.get_unix_time_from_system())])
		if rescue != OK:
			return rescue
	return DirAccess.rename_absolute(temp, path)


static func read(path: String) -> Dictionary:
	var snapshot := _read_file(path)
	return snapshot if not snapshot.is_empty() else _read_file(path + ".bak")


## Converte um snapshot antigo até `target_version`, passo a passo (v -> v+1).
## Retorna {} se a versão for inválida, maior que `target_version` (save de versão
## mais nova do jogo) ou se faltar um passo de migração.
static func migrate(data: Dictionary, target_version := VERSION, custom_steps: Dictionary = {}) -> Dictionary:
	var raw_v: Variant = data.get("version", -1)
	if not (raw_v is int or raw_v is float):
		return {}
	var v := int(raw_v)
	if float(v) != float(raw_v) or v < MIN_VERSION:
		return {}
	if v > target_version:
		push_warning("WorldSave: save version %d is newer than supported version %d" % [v, target_version])
		return {}
	if v == target_version:
		return data
	var current := data.duplicate(true)
	while v < target_version:
		var step: Callable = custom_steps.get(v, _step_migrator(v))
		if not step.is_valid():
			push_warning("WorldSave: missing migration step from version %d to %d" % [v, v + 1])
			return {}
		var next: Variant = step.call(current)
		if not next is Dictionary or (next as Dictionary).is_empty():
			return {}
		current = next
		v += 1
		current["version"] = v
	return current


## Passos de migração oficiais (v -> v+1). Ao subir VERSION para 2, adicione
## `1: Callable(WorldSave, "_migrate_1_to_2")` aqui.
static func _step_migrator(from_version: int) -> Callable:
	match from_version:
		_:
			return Callable()


static func _raw_version(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 8:
		return -1
	var data: Variant = file.get_var(false)
	if not data is Dictionary:
		return -1
	var raw_v: Variant = (data as Dictionary).get("version", -1)
	return int(raw_v) if (raw_v is int or raw_v is float) else -1


static func _read_file(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 8:
		return {}
	var raw: Variant = file.get_var(false)
	if not raw is Dictionary:
		return {}
	var data := migrate(raw as Dictionary)
	if data.is_empty():
		return {}
	return data if _validate(data) else {}


static func _validate(data: Dictionary) -> bool:
	if data.get("version") != VERSION:
		return false
	for key: String in ["stash", "structures", "resources", "characters", "collected"]:
		if not data.get(key) is Dictionary:
			return false
	for key: Variant in data["structures"]:
		var entry: Variant = data["structures"][key]
		if not key is String or not entry is Dictionary or not entry.get("pos") is Vector3:
			return false
		if not entry["pos"].is_finite():
			return false
	for record: Variant in data["characters"].values():
		if not record is Dictionary or not record.get("pos") is Vector3 or not record.get("gear") is Array:
			return false
		for item: Variant in record["gear"]:
			if not item is String:
				return false
	for state: Variant in data["resources"].values():
		if not state is Array or state.size() != 2 or not state[0] is int or not state[1] is bool:
			return false
	return true

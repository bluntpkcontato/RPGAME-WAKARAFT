extends RefCounted
## Gerenciador local de contas e personagens (user://accounts/<usuario>.account).
## Cada conta guarda seus próprios personagens, com limite de 1 personagem por classe
## ("guardian", "arcanist", "ranger", etc.). Estruturado para futura troca por backend.

const VERSION := 1
const DIR := "user://accounts"
const SESSION_FILE := "user://accounts/.last_account"
const FRESH_START_MARKER := "user://fresh_start_v3.done"
const WORLDS_DIR := "user://worlds"   # um mundo salvo por personagem

static var active_username := ""


static func slug(username: String) -> String:
	var raw := username.strip_edges().to_lower()
	var out := ""
	for i in raw.length():
		var c := raw[i]
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "_" or c == "-":
			out += c
		elif c == " ":
			out += "_"
	return out


static func valid_username(username: String) -> String:
	var clean := username.strip_edges()
	if clean.length() < 3:
		return "Usuário precisa ter pelo menos 3 caracteres."
	if slug(clean).length() < 3:
		return "Use apenas letras, números, '_' ou '-' no usuário."
	return ""


static func path_for(username: String, dir := DIR) -> String:
	return dir.path_join(slug(username) + ".account")


static func _hash_password(salt: String, password: String) -> String:
	return (salt + ":" + password).sha256_text()


static func _make_salt() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return "%08x%08x" % [rng.randi(), Time.get_unix_time_from_system()]


static func register(username: String, password: String, dir := DIR) -> Dictionary:
	var err_msg := valid_username(username)
	if not err_msg.is_empty():
		return {"ok": false, "error": err_msg}
	if password.length() < 3:
		return {"ok": false, "error": "A senha precisa ter pelo menos 3 caracteres."}
	var clean := username.strip_edges()
	var path := path_for(clean, dir)
	if FileAccess.file_exists(path):
		return {"ok": false, "error": "Já existe uma conta com este usuário."}
	var salt := _make_salt()
	var account := {
		"version": VERSION,
		"username": clean,
		"password_salt": salt,
		"password_hash": _hash_password(salt, password),
		"created_at": int(Time.get_unix_time_from_system()),
		"characters": {},
	}
	var save_err := _write_account(account, dir)
	if save_err != OK:
		return {"ok": false, "error": "Falha ao gravar conta no disco."}
	active_username = clean
	_save_last_account(clean, dir)
	return {"ok": true, "error": "", "account": account}


static func login(username: String, password: String, dir := DIR) -> Dictionary:
	var clean := username.strip_edges()
	if clean.is_empty() or password.is_empty():
		return {"ok": false, "error": "Preencha usuário e senha."}
	var account := load_account(clean, dir)
	if account.is_empty():
		return {"ok": false, "error": "Conta não encontrada."}
	var salt := str(account.get("password_salt", ""))
	var expected := str(account.get("password_hash", ""))
	if _hash_password(salt, password) != expected:
		return {"ok": false, "error": "Senha incorreta."}
	active_username = str(account.get("username", clean))
	_save_last_account(active_username, dir)
	return {"ok": true, "error": "", "account": account}


## Cópia local do que o servidor mandou, só para a tela de personagens. Sem senha.
static func mirror(username: String, characters: Dictionary, dir: String) -> void:
	_write_account({"version": VERSION, "username": username, "characters": characters}, dir)
	active_username = username
	_save_last_account(username, dir)


static func logout(dir := DIR) -> void:
	active_username = ""
	var session_path := dir.path_join(".last_account")
	if FileAccess.file_exists(session_path):
		DirAccess.remove_absolute(session_path)


static func last_account_name(dir := DIR) -> String:
	var session_path := dir.path_join(".last_account")
	if not FileAccess.file_exists(session_path):
		return ""
	var f := FileAccess.open(session_path, FileAccess.READ)
	if f == null:
		return ""
	var txt := f.get_as_text().strip_edges()
	f.close()
	return txt if not load_account(txt, dir).is_empty() else ""


static func _save_last_account(username: String, dir := DIR) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir.path_join(".last_account"), FileAccess.WRITE)
	if f != null:
		f.store_string(username)
		f.close()


static func load_account(username: String, dir := DIR) -> Dictionary:
	if slug(username).is_empty():
		return {}
	var path := path_for(username, dir)
	var data := _read_file(path)
	return data if not data.is_empty() else _read_file(path + ".bak")


static func list_characters(username: String, dir := DIR) -> Dictionary:
	var account := load_account(username, dir)
	var chars: Variant = account.get("characters", {})
	return (chars as Dictionary).duplicate(true) if chars is Dictionary else {}


static func get_character(username: String, class_id: String, dir := DIR) -> Dictionary:
	if class_id.is_empty():
		return {}
	var chars := list_characters(username, dir)
	var rec: Variant = chars.get(class_id, {})
	return (rec as Dictionary).duplicate(true) if rec is Dictionary else {}


## Salva o personagem na vaga única da sua classe dentro da conta (1 por classe).
static func save_character(username: String, record: Dictionary, dir := DIR) -> Error:
	var clean := username.strip_edges()
	if clean.is_empty():
		return ERR_INVALID_PARAMETER
	var account := load_account(clean, dir)
	if account.is_empty():
		return ERR_DOES_NOT_EXIST
	var class_id := str(record.get("class", "")).strip_edges()
	var char_name := str(record.get("name", "")).strip_edges()
	if class_id.is_empty() or char_name.is_empty():
		return ERR_INVALID_PARAMETER
	var payload := record.duplicate(true)
	payload["version"] = VERSION
	payload["name"] = char_name
	payload["class"] = class_id
	payload["saved_at"] = int(Time.get_unix_time_from_system())
	var chars: Dictionary = (account.get("characters", {}) as Dictionary).duplicate(true)
	chars[class_id] = payload
	account["characters"] = chars
	return _write_account(account, dir)


static func delete_character(username: String, class_id: String, dir := DIR) -> Error:
	var account := load_account(username, dir)
	if account.is_empty():
		return ERR_DOES_NOT_EXIST
	var chars: Dictionary = (account.get("characters", {}) as Dictionary).duplicate(true)
	if not chars.has(class_id):
		return OK
	chars.erase(class_id)
	account["characters"] = chars
	return _write_account(account, dir)


static func delete_account(username: String, dir := DIR) -> Error:
	var path := path_for(username, dir)
	if FileAccess.file_exists(path + ".bak"):
		DirAccess.remove_absolute(path + ".bak")
	return DirAccess.remove_absolute(path) if FileAccess.file_exists(path) else OK


## Reset once for the new campaign while preserving account credentials.
static func reset_progress_once(world_path: String, character_dir: String, account_dir := DIR) -> Error:
	if FileAccess.file_exists(FRESH_START_MARKER):
		return OK
	if FileAccess.file_exists(world_path):
		var backup := world_path + ".fresh-start-v3.bak"
		if not FileAccess.file_exists(backup):
			var err := DirAccess.rename_absolute(world_path, backup)
			if err != OK:
				return err
		else:
			DirAccess.remove_absolute(world_path)
	var accounts := DirAccess.open(account_dir)
	if accounts != null:
		var filenames: Array[String] = []
		accounts.list_dir_begin()
		var filename := accounts.get_next()
		while not filename.is_empty():
			if not accounts.current_is_dir() and filename.ends_with(".account"):
				filenames.append(filename)
			filename = accounts.get_next()
		accounts.list_dir_end()
		for account_file: String in filenames:
			var account := _read_file(account_dir.path_join(account_file))
			if not account.is_empty():
				account["characters"] = {}
				var err := _write_account(account, account_dir)
				if err != OK:
					return err
	var legacy := DirAccess.open(character_dir)
	if legacy != null:
		legacy.list_dir_begin()
		var filename := legacy.get_next()
		while not filename.is_empty():
			if not legacy.current_is_dir() and filename.ends_with(".save"):
				var source := character_dir.path_join(filename)
				var backup := source + ".fresh-start-v3.bak"
				if not FileAccess.file_exists(backup):
					var err := DirAccess.rename_absolute(source, backup)
					if err != OK:
						legacy.list_dir_end()
						return err
				else:
					DirAccess.remove_absolute(source)
			filename = legacy.get_next()
		legacy.list_dir_end()
	var worlds := DirAccess.open(WORLDS_DIR)
	if worlds != null:
		for world_file: String in worlds.get_files():
			DirAccess.remove_absolute(WORLDS_DIR.path_join(world_file))
	var marker := FileAccess.open(FRESH_START_MARKER, FileAccess.WRITE)
	if marker == null:
		return FileAccess.get_open_error()
	marker.store_string("3")
	return marker.get_error()


## Mundo próprio de cada personagem: missões, masmorras e baús.
static func world_path(account: String, class_id: String, char_name: String) -> String:
	var who := ("conta_%s_%s" % [slug(account), slug(class_id)]) if not slug(account).is_empty() \
			else "convidado_%s_%s" % [slug(char_name), slug(class_id)]
	return WORLDS_DIR.path_join(who + ".save")


static func delete_world(account: String, class_id: String, char_name: String) -> void:
	var path := world_path(account, class_id, char_name)
	for p in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


static func _write_account(account: Dictionary, dir := DIR) -> Error:
	DirAccess.make_dir_recursive_absolute(dir)
	var path := path_for(str(account.get("username", "")), dir)
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var ok := file.store_var(account)
	file.flush()
	var err := file.get_error()
	file.close()
	if not ok or err != OK:
		return ERR_FILE_CANT_WRITE
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(path + ".bak"):
			DirAccess.remove_absolute(path + ".bak")
		DirAccess.rename_absolute(path, path + ".bak")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return DirAccess.rename_absolute(temp, path)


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
	if str(data.get("username", "")).strip_edges().is_empty():
		return {}
	return data

extends RefCounted
## Contas pesadas da montagem do mundo que dão sempre o mesmo resultado (relevo, sorteio das
## plantas): a primeira abertura calcula e guarda em user://montagem, as outras só leem.
## Cada arquivo leva a impressão digital dos scripts do mundo: mudou uma linha em scripts/world,
## em scripts/game/game_data.gd ou nos outros listados, o guardado antigo é ignorado e refeito.

const FOLDER := "user://montagem"
const EXTRA := ["res://scripts/game/game_data.gd", "res://scripts/game/territories.gd", "res://scripts/game/far_quests.gd"]

static var enabled := true      # testes desligam para comparar com a conta feita na hora
static var _stamp := ""


static func fetch(name: String) -> Variant:
	if not enabled:
		return null
	var file := FileAccess.open(_path(name), FileAccess.READ)
	if file == null:
		return null
	# cabeçalho e rodapé iguais: arquivo cortado no meio (jogo fechado gravando) não passa
	if file.get_line() != stamp():
		return null
	var value: Variant = file.get_var()
	if file.get_error() != OK or file.get_line() != stamp():
		return null
	return value


static func keep(name: String, value: Variant) -> void:
	if not enabled:
		return
	DirAccess.make_dir_recursive_absolute(FOLDER)
	# grava ao lado e troca no fim: servidor e jogo podem abrir juntos no mesmo PC
	var spare := "%s.%d" % [_path(name), OS.get_process_id()]
	var file := FileAccess.open(spare, FileAccess.WRITE)
	if file == null:
		return
	file.store_line(stamp())
	file.store_var(value)
	file.store_line(stamp())
	var ok := file.get_error() == OK
	file.close()
	if not ok or DirAccess.rename_absolute(spare, _path(name)) != OK:
		DirAccess.remove_absolute(spare)


static func _path(name: String) -> String:
	return "%s/%s.bin" % [FOLDER, name]


static func stamp() -> String:
	if _stamp.is_empty():
		var files: Array = EXTRA.duplicate()
		for file: String in ResourceLoader.list_directory("res://scripts/world"):
			if file.ends_with(".gd"):
				files.append("res://scripts/world/" + file)
		files.sort()
		var sum := HashingContext.new()
		sum.start(HashingContext.HASH_MD5)
		sum.update(str(Engine.get_version_info()["string"]).to_utf8_buffer())
		for path: String in files:
			# no jogo exportado o script vira .gdc
			var real := path if FileAccess.file_exists(path) else path + "c"
			var bytes := FileAccess.get_file_as_bytes(real)
			if bytes.is_empty():      # sem como conferir, não arrisca usar coisa velha
				enabled = false
			sum.update((path + str(bytes.size())).to_utf8_buffer())
			if not bytes.is_empty():
				sum.update(bytes)
		_stamp = sum.finish().hex_encode()
	return _stamp

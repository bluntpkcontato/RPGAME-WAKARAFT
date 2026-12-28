extends RefCounted
## Balcão do servidor online: confere conta e senha, cria e apaga personagens e
## autoriza a entrada no mundo. Só recebe pedidos de quem ainda não entrou
## (fase de autenticação do SceneMultiplayer) e nunca confia no que o jogo manda:
## nível, itens e ouro vêm sempre do arquivo da conta.

const AccountStore = preload("res://scripts/game/account_store.gd")
const GmAccess = preload("res://scripts/game/gm_access.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const HeroAppearance = preload("res://scripts/player/hero_appearance.gd")

const CLASSES := ["guardian", "arcanist", "ranger", "druid", "necromancer"]
const MAX_REQUEST := 32768
const MAX_ACCOUNTS := 500
## Tantas senhas erradas seguidas fecham a conta por LOCK_SECONDS.
const MAX_FAILS := 6
const LOCK_SECONDS := 30

var port := 7000
var dir := ""
var _net: Node
var _gms: PackedStringArray = []
var _entering := {}   # peer -> quem vai entrar
var _fails := {}      # conta -> [erros, hora em que libera]


func setup(net: Node) -> void:
	_net = net
	var root := str(net.get("SERVER_DIR"))
	dir = root + "/contas"
	DirAccess.make_dir_recursive_absolute(dir)
	# servidor.cfg ao lado do executável: porta e conta criadora.
	var config := ConfigFile.new()
	if config.load(OS.get_executable_path().get_base_dir().path_join("servidor.cfg")) == OK:
		port = clampi(int(config.get_value("servidor", "porta", port)), 1024, 65535)
		for who: String in str(config.get_value("servidor", "gm", "")).split(",", false):
			_gms.append(AccountStore.slug(who))
	for flag: String in OS.get_cmdline_user_args():
		if flag.begins_with("--porta="):
			port = clampi(int(flag.get_slice("=", 1)), 1024, 65535)
		elif flag.begins_with("--gm="):
			_gms.append(AccountStore.slug(flag.get_slice("=", 1)))


## A lista vale só pelo que está nas opções: tirar uma conta de lá tira o poder dela.
func apply_gms() -> void:
	var uids := PackedStringArray()
	for who: String in _gms:
		if not who.is_empty():
			uids.append("conta_" + who)
	GmAccess.set_accounts(uids)


## Chave própria do servidor, criada na primeira vez.
func tls() -> TLSOptions:
	var root := str(_net.get("SERVER_DIR"))
	var key := CryptoKey.new()
	var cert := X509Certificate.new()
	if not FileAccess.file_exists(root + "/chave.key") or key.load(root + "/chave.key") != OK or cert.load(root + "/chave.crt") != OK:
		var crypto := Crypto.new()
		key = crypto.generate_rsa(2048)
		cert = crypto.generate_self_signed_certificate(key, "CN=ecos-do-ermo,O=Ecos,C=BR", "20260101000000", "20460101000000")
		key.save(root + "/chave.key")
		cert.save(root + "/chave.crt")
	return TLSOptions.server(key, cert)


func forget(peer: int) -> void:
	_entering.erase(peer)


func take(peer: int) -> Dictionary:
	var entry: Dictionary = _entering.get(peer, {})
	_entering.erase(peer)
	return entry


static func _no(why: String) -> Dictionary:
	return {"ok": false, "error": why}


func answer(peer: int, data: PackedByteArray) -> Dictionary:
	if data.size() > MAX_REQUEST:
		return _no("Pedido grande demais.")
	var ask: Variant = bytes_to_var(data)
	if not ask is Dictionary:
		return _no("Pedido inválido.")
	if int(_number(ask.get("v"))) != int(_net.get("PROTOCOL")):
		return _no("Sua versão do jogo é diferente da do servidor. Baixe o beta mais novo. / Your game version does not match the server.")
	var user := str(ask.get("user", "")).strip_edges().left(24)
	var secret := str(ask.get("secret", ""))
	if secret.length() != 64:
		return _no("Preencha usuário e senha.")
	var who := AccountStore.slug(user)
	var op := str(ask.get("op", ""))
	if op == "register":
		if DirAccess.get_files_at(dir).size() >= MAX_ACCOUNTS * 2:
			return _no("O servidor não aceita mais contas novas.")
		var made := AccountStore.register(user, secret, dir)
		if made["ok"]:
			return {"ok": true, "user": user, "characters": {}}
		# A resposta anterior pode ter se perdido: a mesma senha segue adiante, como um login.
		var there := AccountStore.load_account(who, dir) if not who.is_empty() else {}
		if there.is_empty() or int((_fails.get(who, [0, 0]) as Array)[1]) > int(Time.get_unix_time_from_system()) \
				or AccountStore._hash_password(str(there.get("password_salt", "")), secret) != str(there.get("password_hash", "")):
			return _no(str(made["error"]))
		op = "login"

	var now := int(Time.get_unix_time_from_system())
	var strikes: Array = _fails.get(who, [0, 0])
	if int(strikes[1]) > now:
		return _no("Muitas senhas erradas. Tente de novo em %d segundos." % (int(strikes[1]) - now))
	var account := AccountStore.load_account(who, dir) if not who.is_empty() else {}
	if account.is_empty():
		return _no("Conta não encontrada neste servidor. Crie uma com \"Criar conta\".")
	if AccountStore._hash_password(str(account.get("password_salt", "")), secret) != str(account.get("password_hash", "")):
		var count := int(strikes[0]) + 1
		_fails[who] = [0, now + LOCK_SECONDS] if count >= MAX_FAILS else [count, 0]
		return _no("Senha incorreta.")
	_fails.erase(who)
	user = str(account["username"])
	var class_id := str(ask.get("class", ""))
	match op:
		"login":
			return _roster(user)
		"create":
			return _create(user, who, class_id, ask)
		"delete":
			if _online(who):
				return _no("Esta conta está no mundo agora.")
			AccountStore.delete_character(user, class_id, dir)
			return _roster(user)
		"enter":
			return _enter(peer, user, who, class_id)
	return _no("Pedido desconhecido.")


func _roster(user: String) -> Dictionary:
	return {"ok": true, "user": user, "characters": AccountStore.list_characters(user, dir)}


func _create(user: String, who: String, class_id: String, ask: Dictionary) -> Dictionary:
	if not class_id in CLASSES:
		return _no("Classe desconhecida.")
	var had := AccountStore.get_character(user, class_id, dir)
	if not had.is_empty():
		if str(had.get("name", "")) == _clean_name(str(ask.get("name", ""))):
			return _roster(user)      # pedido repetido: já está feito
		return _no("Você já tem um personagem desta classe.")
	var shown := _clean_name(str(ask.get("name", "")))
	if shown.length() < 3:
		return _no("O nome precisa ter de 3 a 20 letras.")
	if GmAccess.reserved_name(shown) and not GmAccess.has("conta_" + who):
		return _no("Este nome é reservado.")
	if _name_taken(shown):
		return _no("Já existe alguém com este nome no mundo.")
	var look: Variant = ask.get("appearance")
	var record := {
		"name": shown, "class": class_id, "race": "human",
		"appearance": HeroAppearance.normalize(look if look is Dictionary else {}),
		"level": 1, "progress": {"xp": 0, "talents": {}, "attrs": {}, "style": GameData.clean_style(class_id, str(ask.get("style", "")))},
		"gear": [], "equipped_armor": 0, "equipped_gear": {}, "survival": {},
	}
	if AccountStore.save_character(user, record, dir) != OK:
		return _no("O servidor não conseguiu gravar o personagem.")
	return _roster(user)


func _enter(peer: int, user: String, who: String, class_id: String) -> Dictionary:
	if _online(who):
		return _no("Esta conta já está no mundo. Se você caiu agora, espere até um minuto.")
	if (_net.get("players") as Dictionary).size() + _entering.size() >= int(_net.call("capacity")):
		return _no("O mundo está cheio. Tente daqui a pouco.")
	var record := AccountStore.get_character(user, class_id, dir)
	if record.is_empty():
		return _no("Personagem não encontrado.")
	_entering[peer] = {"name": str(record["name"]), "uid": "conta_" + who, "character": {
		"class": class_id, "race": str(record.get("race", "human")), "account": user,
		"appearance": record.get("appearance", {}), "style": str((record.get("progress", {}) as Dictionary).get("style", ""))}}
	return {"ok": true, "enter": true}


## A mesma conta não entra duas vezes: a segunda cópia sobrescreveria a primeira ao salvar.
func _online(who: String) -> bool:
	for info: Dictionary in (_net.get("players") as Dictionary).values() + _entering.values():
		if AccountStore.slug(str((info.get("character", {}) as Dictionary).get("account", ""))) == who:
			return true
	return false


func _name_taken(shown: String) -> bool:
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(".account"):
			for rec: Dictionary in AccountStore.list_characters(file.trim_suffix(".account"), dir).values():
				if str(rec.get("name", "")).to_lower() == shown.to_lower():
					return true
	return false


static func _clean_name(raw: String) -> String:
	var out := ""
	for i in raw.length():
		var code := raw.unicode_at(i)
		if code == 32 or code == 39 or code == 45 or (code >= 48 and code <= 57) or (code >= 65 and code <= 90) \
				or (code >= 97 and code <= 122) or (code >= 0xC0 and code <= 0x24F):
			out += raw[i]
	return out.strip_edges().left(20)


static func _number(value: Variant) -> float:
	return float(value) if value is int or value is float else -1.0

extends RefCounted
## Quem é o criador do jogo. No mundo online vale só a conta escrita nas opções do servidor
## (GM= em "Opcoes do servidor.txt"), que entra com a senha dela. Nenhum comando, nome de
## personagem ou botão dá esse poder a outra pessoa. No editor, quem abre a sala é o criador.

static var _accounts: PackedStringArray = []      # "conta_<usuario>", só no servidor


static func set_accounts(uids: PackedStringArray) -> void:
	_accounts = uids


static func has(uid: String) -> bool:
	return not uid.is_empty() and uid in _accounts


## Nome que passaria por criador: ninguém mais usa.
static func reserved_name(display_name: String) -> bool:
	var clean := display_name.strip_edges().to_lower()
	return clean == "gm" or clean.begins_with("gm ") or clean.begins_with("[gm]")

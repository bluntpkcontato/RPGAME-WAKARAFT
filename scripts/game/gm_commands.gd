extends RefCounted
## Comandos da conversa (/). Rodam só no anfitrião, que confere a permissão a cada
## um. As funções estáticas (nomes e sugestões do Tab) servem também à interface.

const GameData = preload("res://scripts/game/game_data.gd")
const Talents = preload("res://scripts/game/talents.gd")
const Attributes = preload("res://scripts/game/attributes.gd")
const CaveMaps = preload("res://scripts/world/cave_maps.gd")
const FastTravel = preload("res://scripts/game/fast_travel.gd")
const GmAccess = preload("res://scripts/game/gm_access.gd")

const MAX_SPAWN := 10        # por comando
const MAX_ENEMIES := 80      # vivos no mundo todo
const CLEAR_RADIUS := 30.0

## "args" diz ao Tab o que sugerir em cada posição. "all" = qualquer jogador usa.
const COMMANDS := {
	"ajuda": {"use": "/ajuda", "info": "mostra os comandos", "args": [], "all": true},
	"quem": {"use": "/quem", "info": "quem está na sala", "args": [], "all": true},
	"grupo": {"use": "/grupo", "info": "quem está no seu grupo", "args": [], "all": true},
	"convidar": {"use": "/convidar jogador", "info": "chama para o grupo (ou Y perto da pessoa)", "args": ["player"], "all": true},
	"aceitar": {"use": "/aceitar", "info": "entra no grupo que chamou você (ou Y)", "args": [], "all": true},
	"recusar": {"use": "/recusar", "info": "recusa o convite", "args": [], "all": true},
	"sairgrupo": {"use": "/sairgrupo", "info": "sai do grupo", "args": [], "all": true},
	"nivel": {"use": "/nivel 20 [jogador]", "info": "muda o nível", "args": ["", "player"]},
	"item": {"use": "/item nome [quantidade] [jogador]", "info": "dá item, peça ou material", "args": ["item", "", "player"]},
	"ouro": {"use": "/ouro 500", "info": "põe ouro no baú do grupo (negativo tira)", "args": []},
	"curar": {"use": "/curar [jogador ou todos]", "info": "enche vida e mana, levanta caído", "args": ["player_all"]},
	"imortal": {"use": "/imortal [jogador]", "info": "liga ou desliga o dano", "args": ["player"]},
	"ir": {"use": "/ir lugar ou jogador", "info": "leva você até lá", "args": ["place"]},
	"trazer": {"use": "/trazer jogador ou todos", "info": "traz até você", "args": ["player_all"]},
	"hora": {"use": "/hora dia, tarde, noite, amanhecer ou tempestade", "info": "muda a hora", "args": ["hour"]},
	"criar": {"use": "/criar monstro [quantidade] [nível]", "info": "chama monstros à sua frente", "args": ["monster"]},
	"limpar": {"use": "/limpar [metros]", "info": "tira os monstros por perto, sem prêmio", "args": []},
	"salvar": {"use": "/salvar", "info": "salva o mundo e os personagens", "args": []},
	"missoes": {"use": "/missoes", "info": "conclui todas as missões e libera tudo no mundo", "args": []},
	"aviso": {"use": "/aviso texto", "info": "mostra um aviso grande para todos", "args": []},
	"expulsar": {"use": "/expulsar jogador", "info": "tira alguém da sala", "args": ["player"]},
	"gm": {"use": "/gm jogador, /gm tirar jogador ou /gm lista", "info": "só o dono do mundo: promove um amigo", "args": ["gm", "gm_name"]},
}
const HOURS := {"tempestade": "storm", "dia": "day", "tarde": "dusk", "noite": "night", "amanhecer": "dawn"}

var chat: Node
var director: Node
var _immortal := {}


func _init(from_chat: Node, from_director: Node) -> void:
	chat = from_chat
	director = from_director


func forget(peer: int) -> void:
	_immortal.erase(peer)


func forget_all() -> void:
	_immortal.clear()


# --- Nomes e sugestões ---------------------------------------------------------------

## "Poção de Vida / Health Potion" -> "pocao_de_vida".
static func slug(text: String) -> String:
	var raw := text.get_slice(" / ", 0).strip_edges().to_lower()
	const FROM := "áàâãäéèêëíìîïóòôõöúùûüçñ"
	const TO := "aaaaaeeeeiiiiooooouuuucn"
	var out := ""
	for letter: String in raw:
		var i := FROM.find(letter)
		if i >= 0:
			letter = TO[i]
		out += letter if (letter >= "a" and letter <= "z") or (letter >= "0" and letter <= "9") else "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	return out.trim_prefix("_").trim_suffix("_")


## Junta nome em português -> valor; nome repetido vira o próprio código do item.
static func _put(into: Dictionary, title: String, id: String) -> void:
	var key := slug(title)
	into[id if key.is_empty() or into.has(key) else key] = id


static func items() -> Dictionary:
	var found := {}
	for id: String in GameData.CONSUMABLES:
		_put(found, str(GameData.RECIPES[id]["name"]) if GameData.RECIPES.has(id) else id, id)
	for id: String in GameData.RESOURCES:
		_put(found, str(GameData.RESOURCES[id]["name"]), id)
	for id: String in GameData.RECIPES:
		if GameData.RECIPES[id].has("slot"):
			_put(found, str(GameData.RECIPES[id]["name"]), id)
	return found


static func monsters() -> Dictionary:
	var found := {}
	for id: String in GameData.ENEMIES:
		_put(found, str(GameData.ENEMIES[id].get("name", id)), id)
	return found


## Lugares do mapa, marcos de viagem e bocas das cavernas: nome -> posição.
static func places() -> Dictionary:
	var found := {}
	for id: String in FastTravel.POINTS:
		found[slug(FastTravel.POINTS[id]["name"])] = FastTravel.POINTS[id]["pos"]
	for id: String in CaveMaps.ORDER:
		found[slug(CaveMaps.CAVES[id]["name"])] = CaveMaps.CAVES[id]["mouth"]
	for title: String in GameData.SnowMap.PLACES:
		found[slug(title)] = GameData.SnowMap.PLACES[title]
	found["azhar"] = GameData.Desert.ARRIVAL
	for title: String in GameData.MAP_LANDMARKS:
		var key := slug(title)
		var at: Vector3 = GameData.MAP_LANDMARKS[title]
		# a boca da caverna já está na lista, com saída segura: em cima dela o herói entraria
		var on_mouth := CaveMaps.ORDER.any(func(id: String) -> bool: return at.distance_to(CaveMaps.CAVES[id]["mouth"]) < 10.0)
		if not found.has(key) and not on_mouth:
			found[key] = at
	return found


## Procura pelo nome exato, pelo código em inglês ou por um pedaço que só um tenha.
## Devolve {"key", "value"} ou {"error"}.
static func pick(table: Dictionary, typed: String, what: String) -> Dictionary:
	var want := slug(typed)
	if want.is_empty():
		return {"error": "Diga o nome: %s." % what}
	if table.has(want):
		return {"key": want, "value": table[want]}
	for key: String in table:
		if table[key] is String and table[key] == want:
			return {"key": key, "value": want}
	var starts := table.keys().filter(func(k: String) -> bool: return k.begins_with(want))
	var hits: Array = starts if not starts.is_empty() else table.keys().filter(func(k: String) -> bool: return k.contains(want))
	if hits.size() == 1:
		return {"key": hits[0], "value": table[hits[0]]}
	if hits.is_empty():
		return {"error": "Não achei %s \"%s\"." % [what, typed]}
	return {"error": "Qual? %s%s" % [", ".join(hits.slice(0, 8)), "..." if hits.size() > 8 else ""]}


static func player_table() -> Dictionary:
	var found := {}
	for peer: int in NetworkManager.players:
		var info: Dictionary = NetworkManager.players[peer]
		var key := slug(str(info.get("name", "")))
		if key.is_empty() or found.has(key):
			key = "j%d" % (int(info.get("slot", 0)) + 1)
		found[key] = peer
	return found


## O que o Tab oferece para o texto digitado: [começo que fica, [opções]].
static func suggest(text: String, gm: bool) -> Array:
	if not text.begins_with("/"):
		return ["", []]
	var words := text.substr(1).split(" ")
	var last := slug(words[-1])
	var pool: Array = []
	var head := "/"
	if words.size() == 1:
		pool = COMMANDS.keys().filter(func(c: String) -> bool: return gm or COMMANDS[c].get("all", false))
	else:
		head = text.substr(0, text.length() - words[-1].length())
		var spec: Dictionary = COMMANDS.get(slug(words[0]), {})
		var args: Array = spec.get("args", [])
		if (not gm and not spec.get("all", false)) or args.is_empty() or words.size() - 2 >= args.size():
			return [head, []]
		match str(args[words.size() - 2]):
			"item":
				pool = items().keys()
			"monster":
				pool = monsters().keys()
			"place":
				pool = player_table().keys() + places().keys()
			"player":
				pool = player_table().keys()
			"player_all":
				pool = ["todos"] + player_table().keys()
			"hour":
				pool = HOURS.keys()
			"gm":
				pool = ["lista", "tirar"] + player_table().keys()
			"gm_name":
				pool = player_table().keys()
	var starts := pool.filter(func(o: String) -> bool: return o.begins_with(last))
	var inside := pool.filter(func(o: String) -> bool: return not o.begins_with(last) and o.contains(last))
	return [head, starts + inside]


# --- Execução ------------------------------------------------------------------------

func run(peer: int, text: String) -> void:
	var words := Array(text.substr(1).split(" ", false))
	var command := slug(str(words.pop_front())) if not words.is_empty() else "ajuda"
	if not COMMANDS.has(command):
		chat.tell(peer, "error", "Não conheço /%s. Veja /ajuda." % command)
		return
	if not COMMANDS[command].get("all", false):
		if not chat.is_gm(peer):
			chat.tell(peer, "error", "Só um GM pode usar /%s." % command)
			return
		chat.record(peer, text)
	var answer: String = call("_do_" + command, peer, words)
	if not answer.is_empty():
		var failed := answer.begins_with("!")
		chat.tell(peer, "error" if failed else "ok", answer.trim_prefix("!"))


func _name(peer: int) -> String:
	return chat.clean(str(NetworkManager.get_player_info(peer).get("name", "Jogador")))


func _body(peer: int) -> Node3D:
	return director.player_for_peer(peer)


## Jogadores citados: vazio = quem pediu. Devolve {"peers": [...]} ou {"error"}.
func _targets(peer: int, typed: String, allow_all := false) -> Dictionary:
	if typed.is_empty():
		return {"peers": [peer]}
	if allow_all and slug(typed) == "todos":
		return {"peers": player_table().values()}
	var found := pick(player_table(), typed, "jogador")
	return found if found.has("error") else {"peers": [found["value"]]}


func _usage(command: String) -> String:
	return "!Use assim: " + str(COMMANDS[command]["use"])


## Número inteiro digitado, ou null. O tamanho é limitado para não estourar.
static func _number(typed: String) -> Variant:
	return int(typed) if typed.is_valid_int() and typed.length() <= 7 else null


func _tell_target(peer: int, target: int, text: String) -> void:
	if target != peer:
		chat.tell(target, "info", "GM %s: %s" % [_name(peer), text])


func _do_ajuda(peer: int, _words: Array) -> String:
	var lines: Array[String] = []
	for command: String in COMMANDS:
		if (chat.is_gm(peer) and (command != "gm" or peer == 1 or NetworkManager.serving)) or COMMANDS[command].get("all", false):
			lines.append("%s: %s" % [COMMANDS[command]["use"], COMMANDS[command]["info"]])
	chat.tell(peer, "info", "\n".join(lines))
	return ""


func _do_quem(_peer: int, _words: Array) -> String:
	var parts: Array[String] = []
	for other: int in NetworkManager.players:
		parts.append("%s (nível %d%s)" % [_name(other), director.level_of(other), ", GM" if chat.is_gm(other) else ""])
	return ("No mundo: " if NetworkManager.serving else "Na sala: ") + ", ".join(parts)


# --- Grupo (scripts/game/party.gd) ---

func _party_says(peer: int, result: Dictionary) -> String:
	chat.tell(peer, "ok" if result["ok"] else "error", str(result["text"]))
	return ""


func _online_only(peer: int) -> bool:
	if not NetworkManager.serving:
		chat.tell(peer, "error", "Grupos existem no mundo online.")
	return NetworkManager.serving


func _do_grupo(peer: int, _words: Array) -> String:
	var group: Array = director.party.call("group_of", peer)
	if group.size() <= 1:
		return "Você está sem grupo. Chegue perto de alguém e aperte Y, ou use /convidar nome."
	return "Grupo: " + ", ".join(group.map(func(other: int) -> String: return "%s (nível %d%s)" % [_name(other), director.level_of(other), ", líder" if other == group[0] else ""]))


func _do_convidar(peer: int, words: Array) -> String:
	if not _online_only(peer):
		return ""
	var found := pick(player_table(), " ".join(words), "jogador")
	if found.has("error"):
		return _party_says(peer, {"ok": false, "text": found["error"]})
	return _party_says(peer, director.party.call("invite", peer, int(found["value"])))


func _do_aceitar(peer: int, _words: Array) -> String:
	return _party_says(peer, director.party.call("answer", peer, true)) if _online_only(peer) else ""


func _do_recusar(peer: int, _words: Array) -> String:
	return _party_says(peer, director.party.call("answer", peer, false)) if _online_only(peer) else ""


func _do_sairgrupo(peer: int, _words: Array) -> String:
	return _party_says(peer, director.party.call("leave", peer)) if _online_only(peer) else ""


func _do_nivel(peer: int, words: Array) -> String:
	var level: Variant = _number(words[0]) if not words.is_empty() else null
	if level == null:
		return _usage("nivel")
	if level < 1 or level > Talents.MAX_LEVEL:
		return "!O nível vai de 1 a %d." % Talents.MAX_LEVEL
	var who := _targets(peer, " ".join(words.slice(1)))
	if who.has("error"):
		return "!" + who["error"]
	var target: int = who["peers"][0]
	if not director.progress.has(target):
		return "!Esse jogador ainda está entrando."
	var before: int = director.level_of(target)
	var xp := 0
	for step in range(1, int(level)):
		xp += Talents.xp_to_next(step)
	var prog: Dictionary = director.progress[target]
	prog["xp"] = xp
	var refund := ""
	if level < before:   # os pontos gastos voltam: a árvore de cima não cabe mais
		prog["talents"] = {}
		prog["attrs"] = {}
		refund = " Poderes e atributos foram devolvidos."
	director._sync_weapon_style(target)
	director._formless = true
	var bar: Array = director.equipped_powers(target, director.player_class(target)).duplicate()
	for power: String in director._default_power_bar(target, director.player_class(target)):
		var free := bar.find("")
		if free >= 0 and not bar.has(power):
			bar[free] = power
	director._formless = false
	director.power_bar[target] = bar
	_changed(target)
	_tell_target(peer, target, "seu nível agora é %d.%s" % [level, refund])
	return "%s agora está no nível %d.%s" % [_name(target), level, refund]


func _changed(target: int) -> void:
	director._dirty = true
	if director.autosave:
		director.save_character(target)


func _do_item(peer: int, words: Array) -> String:
	if words.is_empty():
		return _usage("item")
	var found := pick(items(), str(words[0]), "item")
	if found.has("error"):
		return "!" + found["error"]
	var amount := 1
	var rest := words.slice(1)
	if not rest.is_empty() and _number(rest[0]) != null:
		amount = _number(rest.pop_front())
	if amount < 1:
		return "!A quantidade começa em 1."
	var who := _targets(peer, " ".join(rest))
	if who.has("error"):
		return "!" + who["error"]
	var target: int = who["peers"][0]
	var id: String = found["value"]
	var title: String
	if id in GameData.CONSUMABLES:
		title = str(GameData.RECIPES[id]["name"]).get_slice(" / ", 0) if GameData.RECIPES.has(id) else id
		var fit: int = director.give_item(target, id, amount)
		if fit == 0:
			return "!A bolsa de %s já está cheia de %s." % [_name(target), title]
		_changed(target)
		_tell_target(peer, target, "você recebeu %d x %s." % [fit, title])
		return "%d x %s para %s." % [fit, title, _name(target)]
	if GameData.RESOURCES.has(id):
		title = str(GameData.RESOURCES[id]["name"]).get_slice(" / ", 0)
		director._actor = target if NetworkManager.serving else 0
		var kept := mini(amount, director.room_for(id))
		if kept <= 0:
			director._actor = 0
			return "!Não há espaço na mochila para %s." % title
		director.stash[id] = int(director.stash.get(id, 0)) + kept
		director._actor = 0
		_changed(target if NetworkManager.serving else 1)
		return "%d x %s na mochila.%s" % [kept, title, " O resto não coube." if kept < amount else ""]
	title = str(GameData.RECIPES[id]["name"]).get_slice(" / ", 0)
	if director.owns_gear(target, id):
		return "!%s já tem %s." % [_name(target), title]
	director.award_gear(target, id)
	_tell_target(peer, target, "você recebeu %s." % title)
	return "%s para %s. Está na mochila (I)." % [title, _name(target)]


func _do_ouro(peer: int, words: Array) -> String:
	var amount: Variant = _number(words[0]) if not words.is_empty() else null
	if amount == null:
		return _usage("ouro")
	director.stash["gold"] = maxi(0, int(director.stash.get("gold", 0)) + int(amount))
	_changed(peer if NetworkManager.serving else 1)
	return "Agora há %d de ouro na mochila." % director.stash["gold"]


func _do_curar(peer: int, words: Array) -> String:
	var who := _targets(peer, " ".join(words), true)
	if who.has("error"):
		return "!" + who["error"]
	var names: Array[String] = []
	for target: int in who["peers"]:
		chat.restore.rpc_id(target)
		names.append(_name(target))
	return "Vida e mana cheias: %s." % ", ".join(names)


func _do_imortal(peer: int, words: Array) -> String:
	var who := _targets(peer, " ".join(words))
	if who.has("error"):
		return "!" + who["error"]
	var target: int = who["peers"][0]
	var on := not _immortal.has(target)
	if on:
		_immortal[target] = true
	else:
		_immortal.erase(target)
	chat.set_immortal.rpc_id(target, on)
	_tell_target(peer, target, "você %s." % ("não leva mais dano" if on else "volta a levar dano"))
	return "%s %s." % [_name(target), "não leva mais dano" if on else "volta a levar dano"]


func _do_ir(peer: int, words: Array) -> String:
	if words.is_empty():
		return _usage("ir")
	var typed := " ".join(words)
	var person := pick(player_table(), typed, "jogador")
	var spot := pick(places(), typed, "lugar")
	# o nome exato de um lugar vale mais que um pedaço de nome de jogador
	if person.has("value") and not (spot.has("value") and spot["key"] == slug(typed) and person["key"] != slug(typed)):
		if person["value"] == peer:
			return "!Você já está aí."
		var other := _body(person["value"])
		if other == null:
			return "!Esse jogador ainda está entrando."
		_send(peer, _beside(other))
		return "Você foi até %s." % _name(person["value"])
	if spot.has("error"):
		return "!" + spot["error"]
	_send(peer, _place_spot(spot["key"], spot["value"]))
	return "Você foi para %s." % str(spot["key"]).replace("_", " ")


func _do_trazer(peer: int, words: Array) -> String:
	if words.is_empty():
		return _usage("trazer")
	var who := _targets(peer, " ".join(words), true)
	if who.has("error"):
		return "!" + who["error"]
	var me := _body(peer)
	var names: Array[String] = []
	for target: int in who["peers"]:
		if target == peer or me == null or _body(target) == null:
			continue
		_send(target, _beside(me, names.size()))
		_tell_target(peer, target, "trouxe você para perto.")
		names.append(_name(target))
	return "!Não há ninguém para trazer." if names.is_empty() else "Com você: %s." % ", ".join(names)


func _send(target: int, at: Vector3) -> void:
	var body := _body(target)
	if body != null:
		body.global_position = at
	chat.arrive.rpc_id(target, at)


## Boca da caverna: sai no ponto que já foi feito para isso.
func _place_spot(key: String, at: Vector3) -> Vector3:
	for id: String in CaveMaps.ORDER:
		if slug(CaveMaps.CAVES[id]["name"]) == key:
			return CaveMaps.surface_exit(id)
	return free_spot(at)


func _beside(other: Node3D, index := 0) -> Vector3:
	if other.get("flying"):
		return free_spot(other.global_position)
	var at := other.global_position
	for i in 8:
		var step := at + Vector3(1.4, 0.0, 0.0).rotated(Vector3.UP, TAU * (i + index * 3) / 8.0)
		if _fits(step + Vector3.UP * 0.1) and director.clear_point(at + Vector3.UP, step + Vector3.UP):
			return step + Vector3.UP * 0.1
	return at + Vector3.UP * 0.1


## Cabe um herói em pé aqui, sem parede, árvore ou pedra?
func _fits(at: Vector3) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.4
	shape.height = 1.5
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 1.1)
	query.collision_mask = 1
	return director.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## O lugar livre e seco mais perto do ponto pedido.
func free_spot(at: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = director.get_world_3d().direct_space_state
	for ring in 12:
		var turns := 1 if ring == 0 else 6 + ring * 2
		for i in turns:
			var p := at + Vector3(ring * 1.8, 0.0, 0.0).rotated(Vector3.UP, TAU * i / turns)
			if not GameData.in_world(Vector2(p.x, p.z), 2.0):
				continue
			var ground := WorldTerrain.snap(p)
			var top := maxf(ground.y, at.y) + 2.5
			var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x, top, p.z), Vector3(p.x, ground.y - 1.0, p.z), 1)
			var hit := space.intersect_ray(ray)
			if not hit.is_empty():
				var floor_y := (hit["position"] as Vector3).y
				if floor_y > maxf(ground.y, at.y) + 0.6:
					continue      # em cima de um telhado, banco ou marco não vale
				ground.y = maxf(ground.y, floor_y)
			if not WorldTerrain.is_deep_water(ground) and _fits(ground):
				return ground + Vector3.UP * 0.1
	return WorldTerrain.snap(WorldTerrain.nearest_dry_position(at)) + Vector3.UP * 0.1


func _do_hora(_peer: int, words: Array) -> String:
	if words.is_empty():
		return _usage("hora")
	var found := pick(HOURS, str(words[0]), "hora")
	if found.has("error"):
		return "!%s Use dia, tarde, noite ou amanhecer." % found["error"]
	var next: String = found["value"]
	var now: String = director.phase
	if next == "storm":      # adianta o dia até a areia de Azhar levantar
		if now != "day":
			director.day += 1
			director._enter_phase("day")
		var storm := preload("res://scripts/world/desert_storm.gd")
		director.phase_time = storm.start_of(director.day, director.phase_length) - storm.WARN
		director._sync_clock.rpc("day", director.phase_time, director.phase_length, director.day)
		return "A tempestade de areia chega em Azhar em %d segundos." % int(storm.WARN)
	if next == now:
		director.phase_time = 0.0
		director._sync_clock.rpc(now, 0.0, director.phase_length, director.day)
		return "Recomeçou: %s, dia %d." % [found["key"], director.day]
	if next == "day":
		# Pula para a manhã seguinte e fecha o que a noite deixou aberto.
		director.day += 1
		director.raid_target = ""
		director._spawn_queue.clear()
		director._rpc_rifts.rpc(false)
	director._enter_phase(next)
	return "Agora é %s, dia %d." % [found["key"], director.day]


func _do_criar(peer: int, words: Array) -> String:
	if words.is_empty():
		return _usage("criar")
	var found := pick(monsters(), str(words[0]), "monstro")
	if found.has("error"):
		return "!" + found["error"]
	var count: Variant = _number(words[1]) if words.size() > 1 else 1
	var level: Variant = _number(words[2]) if words.size() > 2 else 0
	if count == null or level == null or count < 1 or level < 0:
		return _usage("criar")
	if count > MAX_SPAWN or level > Talents.MAX_LEVEL:
		return "!No máximo %d por vez, até o nível %d." % [MAX_SPAWN, Talents.MAX_LEVEL]
	if director.get_tree().get_nodes_in_group("enemies").size() + int(count) > MAX_ENEMIES:
		return "!Já há monstros demais no mundo. Use /limpar antes."
	var me := _body(peer)
	if me == null:
		return "!Você ainda está entrando."
	var reach := 5.0 + float(GameData.ENEMIES[found["value"]].get("radius", 0.6))
	var visual := me.get("visual_root") as Node3D
	var ahead := -visual.global_basis.z if visual != null else Vector3.FORWARD
	ahead.y = 0.0
	ahead = ahead.normalized() if ahead.length_squared() > 0.01 else Vector3.FORWARD
	for i in int(count):
		var way := ahead.rotated(Vector3.UP, (i - (int(count) - 1) * 0.5) * 0.45)
		var at := me.global_position + way * reach
		if CaveMaps.is_underground(at):
			if not director.clear_point(me.global_position + Vector3.UP, at + Vector3.UP):
				at = me.global_position + way
		else:
			at = free_spot(at)
		# "gm" separa estes dos guardas de caverna, cuja morte abre o baú.
		director._spawn_creature(found["value"], at, "", "gm", int(level))
	return "%d x %s à sua frente." % [count, str(found["key"]).replace("_", " ")]


func _do_limpar(peer: int, words: Array) -> String:
	var radius: Variant = _number(words[0]) if not words.is_empty() else int(CLEAR_RADIUS)
	if radius == null or radius < 1:
		return _usage("limpar")
	var me := _body(peer)
	if me == null:
		return "!Você ainda está entrando."
	# Guardas de acampamento, de caverna e do marco ficam: sumir com eles contaria como vitória.
	var guards: Array = []
	for camp: Array in (director.territories.get("_alive") as Dictionary).values():
		guards.append_array(camp)
	var gone := 0
	var kept := 0
	for enemy: Node3D in director.get_tree().get_nodes_in_group("enemies"):
		if enemy.is_queued_for_deletion() or enemy.global_position.distance_to(me.global_position) > float(radius):
			continue
		if enemy in guards or str(enemy.get("encounter")) in ["waystone", "cave"]:
			kept += 1
			continue
		enemy.queue_free()
		gone += 1
	return "%d monstros tirados.%s" % [gone, " %d guardas ficaram: são de acampamento, caverna ou marco." % kept if kept > 0 else ""]


func _do_salvar(_peer: int, _words: Array) -> String:
	var bad: Array[String] = []
	for target: int in NetworkManager.players:
		if director.save_character(target) != OK:
			bad.append(_name(target))
	if director.save_world() != OK:
		bad.append("o mundo")
	return "Mundo e personagens salvos." if bad.is_empty() else "!Não consegui salvar: %s." % ", ".join(bad)


func _do_missoes(peer: int, _words: Array) -> String:
	director.call("unlock_all_quests", peer)
	return "Todas as missões foram concluídas e todo o mundo foi liberado."


func _do_aviso(_peer: int, words: Array) -> String:
	if words.is_empty():
		return _usage("aviso")
	var text := " ".join(words)
	# " / " separa os idiomas no aviso grande; no texto digitado é só uma barra.
	director._rpc_event.rpc("campaign", text.replace(" / ", " | "))
	chat.tell_all("info", "Aviso: " + text)
	return ""


func _do_expulsar(peer: int, words: Array) -> String:
	if words.is_empty():
		return _usage("expulsar")
	var who := _targets(peer, " ".join(words))
	if who.has("error"):
		return "!" + who["error"]
	var target: int = who["peers"][0]
	if target == 1 or target == peer:
		return "!Não dá para expulsar %s." % ("o dono do mundo" if target == 1 else "você mesmo")
	if peer != 1 and chat.is_gm(target):
		return "!Só o dono do mundo expulsa outro GM."
	var who_name := _name(target)
	chat.kicked.rpc_id(target)
	# O computador dele sai sozinho com o motivo na tela; se não sair, a conexão é cortada.
	director.get_tree().create_timer(0.8).timeout.connect(func() -> void:
		if chat.multiplayer.is_server() and target in chat.multiplayer.get_peers():
			chat.multiplayer.multiplayer_peer.disconnect_peer(target))
	return "%s foi expulso." % who_name


func _do_gm(peer: int, words: Array) -> String:
	if peer != 1 and not NetworkManager.serving:
		return "!Só o dono do mundo escolhe os GMs."
	if words.is_empty():
		return _usage("gm")
	if slug(words[0]) == "lista":
		var names := GmAccess.all().values()
		return "GMs: você%s." % ("" if names.is_empty() else ", " + ", ".join(names))
	var removing := slug(words[0]) == "tirar" and words.size() > 1
	var typed := " ".join(words.slice(1) if removing else words)
	if removing:
		# Tira também quem está fora da sala, pelo nome com que foi promovido.
		var known := {}
		for uid: String in GmAccess.all():
			var key := slug(GmAccess.all()[uid])
			known[uid if known.has(key) else key] = uid
		var online := pick(player_table(), typed, "jogador")
		var uid := NetworkManager.player_uid(online["value"]) if online.has("value") else ""
		if not GmAccess.has(uid):
			var saved := pick(known, typed, "GM")
			if saved.has("error"):
				return "!" + saved["error"]
			uid = saved["value"]
		if GmAccess.remove(uid) != OK:
			return "!Não consegui gravar a lista de GMs."
		for other: int in NetworkManager.players:
			if NetworkManager.player_uid(other) == uid:
				chat.refresh_gm(other)
				if other != 1:
					chat.set_immortal.rpc_id(other, false)
					_immortal.erase(other)
					chat.tell(other, "info", "Você não é mais GM.")
		return "GM retirado."
	var who := _targets(peer, typed)
	if who.has("error"):
		return "!" + who["error"]
	var target: int = who["peers"][0]
	if target == 1:
		return "!Você já é o dono do mundo."
	if GmAccess.add(NetworkManager.player_uid(target), _name(target)) != OK:
		return "!Não consegui promover %s." % _name(target)
	chat.refresh_gm(target)
	chat.tell(target, "info", "Agora você é GM. Veja /ajuda.")
	return "%s agora é GM, também nas próximas vezes." % _name(target)

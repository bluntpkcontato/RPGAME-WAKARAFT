extends Node
## Estado da campanha (docs/design/campanha_capitulo_terra.md §4).
## É do mundo, não do personagem: capítulo, missão atual, marcos da história,
## guardiões e núcleos. Só o anfitrião muda o estado; os clientes recebem uma
## cópia e desenham a partir dela. Fica salvo na chave "campaign" do mundo;
## mundos antigos sem a chave começam do padrão.

signal changed

const Online := preload("res://scripts/multiplayer/online_state.gd")
const CHAPTERS := ["earth", "snow", "air", "fire", "water", "ruins", "epilogue"]
const ELEMENTS := ["earth", "air", "fire", "water"]
const GUARDIAN_STATES := ["sealed", "awake", "freed"]
## Onde está cada núcleo: "" (ainda não existe), com o grupo, na fogueira ou com o estudioso.
const CORE_PLACES := ["", "party", "hearth", "scholar"]
const MAX_STEP := 64
const MAX_FLAGS := 256

## Missões de cada capítulo, em ordem; `step` é o índice da missão atual.
## Os objetivos usam os tipos de GameDirector.evaluate_objectives, mais
## "waystone" (Ruínas do Marco restauradas) e "flag" (marco da história).
## "pending": a missão existe no plano, mas ainda não pode ser jogada; é pulada
## sem recompensa até ser implementada. Nunca reordene nem remova missões: o save
## guarda o índice. Texto só em português por enquanto (plano §5).
const CHAPTER_TITLES := {"earth": "Capítulo I · A Terra", "snow": "Capítulo II · As Terras Nevadas"}
## Capítulo que começa sozinho quando o anterior acaba.
const NEXT_CHAPTER := {"earth": "snow"}
const MISSIONS := {
	"earth": [
		{"id": "last_flame", "title": "A Última Vila", "xp": 40,
			"intro": "Poucas chamas ainda ardem no Ermo. A gente que vive em volta desta sabe o que há lá fora.",
			"objectives": [
				{"type": "met", "count": 2, "text": "Converse com dois moradores"},
			]},
		{"id": "refuge", "title": "Além do Portão", "xp": 60,
			"intro": "Não há mapa que preste. Escolha uma direção e veja o que o Ermo mostra.",
			"objectives": [
				{"type": "hunt", "count": 5, "text": "Vença criaturas fora da vila"},
			]},
		{"id": "tools", "title": "Uma Arma com Nome", "xp": 80,
			"intro": "Boas armas têm história: umas nascem na forja, outras saem de um baú, de um contrato ou das mãos de um inimigo.",
			"objectives": [
				{"type": "weapon", "text": "Consiga uma arma melhor, do jeito que quiser"},
			]},
		{"id": "waystone_echoes", "title": "Ecos nas Ruínas", "xp": 150,
			"intro": "Ao sul, pedras rúnicas ainda brilham fracas. Alguém construiu aquilo antes do Ermo.",
			"outro": "A inscrição do altar: “…quisemos calar a morte, e a terra se partiu.”",
			"flag": "read_rupture",
			"objectives": [
				{"type": "waystone", "text": "Restaure as Ruínas do Marco, ao sul"},
			]},
		{"id": "village_voices", "title": "Vozes da Vila", "xp": 120,
			"intro": "Na vila, Mestre Aldren estuda as Fendas. Talvez ele saiba o que a inscrição quer dizer.",
			"objectives": [
				{"type": "mage", "stage": 2, "text": "Ajude Mestre Aldren a ler os sinais"},
			]},
		{"id": "forge_fire", "title": "O que Dorme na Mina", "xp": 160,
			"intro": "Bruno perdeu seu martelo na Caverna do Ferro. O que ficou com ele ainda está lá embaixo.",
			"objectives": [
				{"type": "cave", "cave": "ferro", "text": "Derrote o guardião da Caverna do Ferro"},
			]},
		{"id": "lost_caravan", "title": "A Carga Perdida", "xp": 100,
			"intro": "Os goblins andam gordos com a comida dos outros. Recupere o que eles levaram da estrada.",
			"objectives": [
				{"type": "collect", "resource": "stolen_supplies", "amount": 2, "text": "Recupere dois fardos roubados dos goblins"},
			]},
		{"id": "road_watch", "title": "Estrada sob Vigia", "xp": 140,
			"intro": "Rovan segura a estrada quase sozinho. Sem reservas, o posto não passa do inverno.",
			"objectives": [
				{"type": "side", "quest": "watch_supplies", "text": "Ajude o Intendente Rovan no Posto da Vigia"},
			]},
		{"id": "warren_cages", "title": "Jaulas Abertas", "xp": 200,
			"intro": "O Capitão Tarlon conta os nomes de quem não voltou. Os goblins guardam gente viva.",
			"objectives": [
				{"type": "captain", "text": "Resgate os aldeões para o Capitão Tarlon"},
			]},
		{"id": "marsh_den", "title": "A Rainha do Brejo", "xp": 260,
			"intro": "No brejo ao sul, teias verdes cobrem a entrada de uma toca funda. A Rainha de lá controla os venenos da região.",
			"objectives": [
				{"type": "cave", "cave": "brejo", "text": "Derrote a Rainha na Toca do Brejo"},
			]},
		{"id": "bone_crypt", "title": "O Senhor das Ossadas", "xp": 340,
			"intro": "Sob as pedras antigas dorme o Senhor das Ossadas. Quem quer enfrentar o dragão precisa primeiro sobreviver à cripta.",
			"objectives": [
				{"type": "cave", "cave": "cripta", "text": "Derrote o Senhor das Ossadas na Cripta"},
			]},
		{"id": "red_dragon", "title": "O Dragão da Baixada", "xp": 550,
			"intro": "O Rei Aldemar só confia esta missão a quem chegou ao nível 10. Enquanto o Dragão Vermelho viver, o selo da Passagem Gélida ao norte não se rompe.",
			"outro": "O fogo do Dragão se apagou. Ao norte, o selo da Passagem Gélida se partiu — o caminho para as Terras Nevadas está aberto!",
			"flag": "north_pass_open",
			"guardian": "earth",
			"objectives": [
				{"type": "side", "quest": "king_dragon", "text": "Fale com o Rei Aldemar no castelo e derrote o Dragão Vermelho"},
			]},
	],
	# Capítulo II: cada missão é cumprida pela missão de um morador (scripts/game/snow_story.gd e quests.gd).
	"snow": [
		{"id": "snow_fire", "title": "Gente do Fogo", "xp": 60,
			"intro": "Do outro lado do arco, o frio tem dono. E o dono anda sumido.",
			"objectives": [{"type": "side", "quest": "snow_fire", "text": "Cruze a Passagem Gélida e fale com Torvak, na Vila Galhada"}]},
		{"id": "snow_boot", "title": "Bota de Rei", "xp": 80,
			"intro": "Tem pegada demais na neve, e nem todas são de bicho.",
			"objectives": [{"type": "side", "quest": "snow_hunter", "text": "Fale com Ivaro no Acampamento dos Batedores"}]},
		{"id": "snow_patrol", "title": "A Ronda que Não Acaba", "xp": 100,
			"intro": "No porão do forte, a guarda ainda marcha. Ninguém contou a ela que acabou.",
			"objectives": [{"type": "side", "quest": "snow_patrol", "text": "Fale com Ivaro sobre o Forte Caído"}]},
		{"id": "snow_bowls", "title": "Duas Tigelas", "xp": 100,
			"intro": "Moko mora sozinho. Moko faz questão de dizer que mora sozinho.",
			"objectives": [{"type": "side", "quest": "snow_yeti", "text": "Fale com Moko na Cabana Soterrada"}]},
		{"id": "snow_wall", "title": "A Frase Raspada", "xp": 120,
			"intro": "A mesma letra das Ruínas do Marco, só que aqui a frase continua. Ou continuava.",
			"objectives": [{"type": "side", "quest": "snow_wall", "text": "Fale com Ulmar na Vila Galhada"}]},
		{"id": "snow_red", "title": "Vermelho é Aviso", "xp": 140,
			"intro": "O céu mudou de cor, e a guarda do forte saiu do porão.",
			"objectives": [{"type": "side", "quest": "snow_red", "text": "Fale com Ulmar sobre a aurora vermelha"}]},
		{"id": "snow_crown", "title": "A Coroa do Pico", "xp": 160,
			"intro": "Uma coisa dourada brilha no covil do Yeti. Yeti não usa ouro.",
			"objectives": [{"type": "side", "quest": "snow_crown", "text": "Fale com Hulda no Santuário da Aurora"}]},
		{"id": "snow_dragon", "title": "O Último Rugido", "xp": 200,
			"intro": "O Dragão de Gelo desceu para o lago, a dois passos da vila.",
			"outro": "O gelo do lago estala até o horizonte. Ao longe, algo destranca. Uma voz que você não conhece diz: “Muito agradecido.”",
			"objectives": [{"type": "side", "quest": "snow_chief", "text": "Fale com Torvak sobre o Dragão de Gelo"}]},
		{"id": "snow_king", "title": "O Rei da Casa Afundada", "xp": 220,
			"intro": "A porta do Moko está aberta. Pela primeira vez, ninguém finge que é a casa.",
			"flag": "met_baltar",
			"objectives": [{"type": "side", "quest": "snow_king", "text": "Volte à cabana do Moko"}]},
		{"id": "snow_boat", "title": "Um Barco para o Deserto", "xp": 120,
			"intro": "A segunda tranca caiu, e a tempestade que fechava a costa do deserto caiu junto.",
			"outro": "O deserto espera. Alguém chegou lá primeiro.",
			"flag": "desert_road_open",
			"objectives": [{"type": "side", "quest": "snow_boat", "text": "Fale com o Rei Baltar, na cabana do Moko"}]},
	],
}

## No mundo online cada personagem tem a sua campanha (GameDirector.own).
const BLANK := {"chapter": "earth", "step": 0, "flags": {}, "guardians": {}, "cores": {}}
var _solo := BLANK.duplicate(true)
var chapter: String:
	get: return _me()["chapter"]
	set(value): _me()["chapter"] = value
var step: int:
	get: return _me()["step"]
	set(value): _me()["step"] = value
var flags: Dictionary:
	get: return _me()["flags"]
	set(value): _me()["flags"] = value
var guardians: Dictionary:
	get: return _me()["guardians"]
	set(value): _me()["guardians"] = value
var cores: Dictionary:
	get: return _me()["cores"]
	set(value): _me()["cores"] = value


func _me() -> Dictionary:
	var director := get_parent()
	return director.call("own", "campaign", _solo, BLANK) if director != null and director.has_method("own") else _solo


func _init() -> void:
	_set_defaults()


# --- Leitura (qualquer máquina) -------------------------------------------------

func has_flag(id: String) -> bool:
	return bool(flags.get(id, false))


func guardian_state(element: String) -> String:
	return str(guardians.get(element, "sealed"))


func core_place(element: String) -> String:
	return str(cores.get(element, ""))


func has_core(element: String) -> bool:
	return core_place(element) != ""


## Missão atual, ou {} quando o capítulo ainda não tem mais missões prontas.
func current_mission() -> Dictionary:
	var list: Array = MISSIONS.get(chapter, [])
	return list[step] if step >= 0 and step < list.size() else {}


## Capítulo seguinte, se o atual já não tem missão nenhuma ("" = não há).
func next_chapter() -> String:
	return str(NEXT_CHAPTER.get(chapter, "")) if step >= (MISSIONS.get(chapter, []) as Array).size() else ""


## Missões já cumpridas, de todos os capítulos: [capítulo, índice].
func finished() -> Array:
	var out := []
	for id: String in MISSIONS:
		var here := id == chapter
		for i in (mini(step, (MISSIONS[id] as Array).size()) if here else (MISSIONS[id] as Array).size()):
			out.append([id, i])
		if here:
			return out
	return []


func chapter_title() -> String:
	return str(CHAPTER_TITLES.get(chapter, ""))


func snapshot() -> Dictionary:
	return {"chapter": chapter, "step": step, "flags": flags.duplicate(),
		"guardians": guardians.duplicate(), "cores": cores.duplicate()}


# --- Mudanças (só o anfitrião) --------------------------------------------------

func set_flag(id: String, value := true) -> void:
	if not _host() or id.is_empty() or has_flag(id) == value:
		return
	if value:
		if flags.size() >= MAX_FLAGS:
			return
		flags[id] = true
	else:
		flags.erase(id)
	_publish()


func set_step(next: int) -> void:
	next = clampi(next, 0, MAX_STEP)
	if _host() and next != step:
		step = next
		_publish()


func set_chapter(next: String, next_step := 0) -> void:
	if _host() and next in CHAPTERS and (next != chapter or next_step != step):
		chapter = next
		step = clampi(next_step, 0, MAX_STEP)
		_publish()


func set_guardian(element: String, state: String) -> void:
	if _host() and element in ELEMENTS and state in GUARDIAN_STATES and guardian_state(element) != state:
		guardians[element] = state
		_publish()


func set_core(element: String, place: String) -> void:
	if _host() and element in ELEMENTS and place in CORE_PLACES and core_place(element) != place:
		if place.is_empty():
			cores.erase(element)
		else:
			cores[element] = place
		_publish()


# --- Ciclo de vida (chamado pelo GameDirector) ----------------------------------

func reset_state() -> void:
	_set_defaults()
	changed.emit()


## Marca todas as missões implementadas da campanha como concluídas (conta GM / /missoes).
func complete_all() -> void:
	for id: String in MISSIONS:
		chapter = id
		step = (MISSIONS[id] as Array).size()
		for mission: Dictionary in MISSIONS[id]:
			if mission.has("flag"):
				flags[str(mission["flag"])] = true
			if mission.has("guardian"):
				guardians[str(mission["guardian"])] = "freed"
	if _host():
		_publish()
	else:
		changed.emit()


## Aplica o que veio do save. Valores estranhos ou de outra versão viram o padrão
## campo a campo, sem perder o resto.
func restore(value: Variant) -> void:
	_apply(clean(value))
	if _host():
		_publish()


func send_to(peer_id: int) -> void:
	_sync_state.rpc_id(peer_id, snapshot())


## Versão validada de um estado vindo do save ou da rede.
static func clean(value: Variant) -> Dictionary:
	var out := {"chapter": "earth", "step": 0, "flags": {}, "guardians": {}, "cores": {}}
	if not value is Dictionary:
		return out
	var data: Dictionary = value
	if data.get("chapter") is String and data["chapter"] in CHAPTERS:
		out["chapter"] = data["chapter"]
	if data.get("step") is int or data.get("step") is float:
		out["step"] = clampi(int(data["step"]), 0, MAX_STEP)
	if data.get("flags") is Dictionary:
		for id: Variant in data["flags"]:
			var flag: Variant = data["flags"][id]
			if id is String and not id.is_empty() and flag is bool and flag and out["flags"].size() < MAX_FLAGS:
				out["flags"][id] = true
	if data.get("guardians") is Dictionary:
		for element: Variant in data["guardians"]:
			var state: Variant = data["guardians"][element]
			if element in ELEMENTS and state is String and state in GUARDIAN_STATES and state != "sealed":
				out["guardians"][element] = state
	if data.get("cores") is Dictionary:
		for element: Variant in data["cores"]:
			var place: Variant = data["cores"][element]
			if element in ELEMENTS and place is String and place in CORE_PLACES and place != "":
				out["cores"][element] = place
	return out


# --- Interno ----------------------------------------------------------------------

func _set_defaults() -> void:
	chapter = "earth"
	step = 0
	flags = {}
	guardians = {}
	cores = {}


func _apply(data: Dictionary) -> void:
	chapter = data["chapter"]
	step = data["step"]
	flags = data["flags"]
	guardians = data["guardians"]
	cores = data["cores"]
	changed.emit()


func _host() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and not peer is OfflineMultiplayerPeer and multiplayer.is_server()


func _publish() -> void:
	changed.emit()
	if Online.serving:
		var who := int(get_parent().call("actor"))
		if who in multiplayer.get_peers():
			_sync_state.rpc_id(who, snapshot())
		return
	if multiplayer.multiplayer_peer != null and multiplayer.get_peers().size() > 0:
		_sync_state.rpc(snapshot())


@rpc("authority", "call_remote", "reliable")
func _sync_state(value: Dictionary) -> void:
	_apply(clean(value))

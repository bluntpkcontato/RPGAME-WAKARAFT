extends Node
## Estado da campanha (docs/design/campanha_capitulo_terra.md §4).
## É do mundo, não do personagem: capítulo, missão atual, marcos da história,
## guardiões e núcleos. Só o anfitrião muda o estado; os clientes recebem uma
## cópia e desenham a partir dela. Fica salvo na chave "campaign" do mundo;
## mundos antigos sem a chave começam do padrão.

signal changed

const CHAPTERS := ["earth", "air", "fire", "water", "ruins", "epilogue"]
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
const CHAPTER_TITLES := {"earth": "Capítulo I · A Terra"}
const MISSIONS := {
	"earth": [
		{"id": "last_flame", "title": "A Última Chama", "xp": 40,
			"intro": "Esta chama é mais velha que qualquer vila. Enquanto ela arder, o Ermo hesita.",
			"objectives": [
				{"type": "collect", "resource": "wood", "amount": 10, "text": "Colete madeira"},
				{"type": "collect", "resource": "stone", "amount": 6, "text": "Colete pedra"},
				{"type": "build", "kind": "hearth", "count": 1, "text": "Reforce a fogueira com pedras"},
			]},
		{"id": "refuge", "title": "Refúgio", "xp": 60,
			"intro": "Uma chama precisa de quem a guarde. Ergam um refúgio ao redor dela.",
			"objectives": [
				{"type": "build", "kind": "workbench", "count": 1, "text": "Monte uma bancada"},
				{"type": "build", "kind": "tent", "count": 1, "text": "Monte uma barraca perto da bancada"},
			]},
		{"id": "tools", "title": "Ferramentas", "xp": 60,
			"intro": "A pedra daqui é dura e velha. Vocês vão precisar de algo melhor que as mãos.",
			"objectives": [
				{"type": "gear", "item": "stone_pick", "text": "Fabrique uma picareta de pedra"},
			]},
		{"id": "waystone_echoes", "title": "Ecos nas Ruínas", "xp": 150,
			"intro": "Ao sul, pedras rúnicas ainda brilham fracas. Alguém construiu aquilo antes do Ermo.",
			"outro": "A inscrição do altar: “…quisemos calar a morte, e a terra se partiu.”",
			"flag": "read_rupture",
			"objectives": [
				{"type": "waystone", "text": "Restaure as Ruínas do Marco, ao sul"},
			]},
		{"id": "village_voices", "title": "Vozes da Vila", "pending": true,
			"intro": "Na vila a oeste, alguém pode saber o que significa a inscrição.",
			"objectives": []},
		{"id": "forge_fire", "title": "Fogo de Forja", "xp": 120,
			"intro": "Pedra corrompida come ferramenta ruim. O cobre da encosta é o próximo passo.",
			"objectives": [
				{"type": "build", "kind": "forge", "count": 1, "text": "Construa uma forja"},
				{"type": "gear", "item": "copper_pick", "text": "Fabrique uma picareta de cobre"},
			]},
	],
}

var chapter := "earth"
var step := 0
var flags := {}
var guardians := {}
var cores := {}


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
	if multiplayer.multiplayer_peer != null and multiplayer.get_peers().size() > 0:
		_sync_state.rpc(snapshot())


@rpc("authority", "call_remote", "reliable")
func _sync_state(value: Dictionary) -> void:
	_apply(clean(value))

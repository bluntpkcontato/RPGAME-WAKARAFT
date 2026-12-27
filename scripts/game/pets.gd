extends Node
## Bichinhos: quem tem qual, o selvagem que aparece à noite e as regras da montaria.
## O dono fica em GameDirector.progress[peer]["pets"] / ["pet"] (salvo com o personagem).
## O anfitrião sorteia o selvagem e decide quem o domou; o visual roda em cada máquina.

const Online := preload("res://scripts/multiplayer/online_state.gd")
const CaveMaps = preload("res://scripts/world/cave_maps.gd")
const WildCreature = preload("res://scripts/world/wild_creature.gd")

## Quanto do Aquorim fica embaixo d'água, em metros.
const DRAFT := 0.62
const GameData = preload("res://scripts/game/game_data.gd")
## Lugares onde um selvagem pode aparecer: chão livre, seco e longe dos bandos (pets_smoke.gd confere).
const PLACES := {
	"falls": [Vector3(-62, 0, -150), "perto da cachoeira", "near the waterfall"],
	"watch": [Vector3(132, 0, -112), "na encosta da Vigia", "on the Watch slope"],
	"clearing": [Vector3(82, 0, 150), "além da Clareira Antiga", "beyond the Ancient Clearing"],
	"marsh": [Vector3(-150, 0, 150), "no caminho do Brejo", "on the Marsh road"],
	"lowlands": [Vector3(-122, 0, 236), "na Baixada", "in the Lowlands"],
	"pond": [Vector3(126, 0, 56), "na beira da Lagoa", "by the Pond"],
	"south_bridge": [Vector3(-58, 0, 186), "perto da Ponte Sul", "near the South Bridge"],
	"orchard": [Vector3(-130, 0, 52), "atrás do Pomar", "behind the Orchard"],
	"grove": [Vector3(58, 0, 62), "na beira do Bosque", "at the edge of the Grove"],
	"iron_cave": [Vector3(74, 0, -34), "perto da Caverna do Ferro", "near the Iron Cave"],
	"crypt": [Vector3(-20, 0, 146), "perto da Cripta", "near the Crypt"],
	"ruins": [Vector3(78, 0, 112), "ao lado das Ruínas", "beside the Ruins"],
	"east": [Vector3(114, 0, 232), "no leste da Baixada", "in the eastern Lowlands"],
	"deep_south": [Vector3(110, 0, 320), "no fundo do sul", "in the deep south"],
	"lookout": [Vector3(60, 0, 34), "perto do Mirante", "near the Lookout"],
}
## seat_bone + seat: onde o quadril do cavaleiro encosta, em metros no bicho em repouso (frente = +Z).
## speed vale no chão; fly e swim (só de quem sabe), no ar e na água.
## hour: parte do dia em que ele anda por aí (HOURS); treat: o que ele come para se deixar domar.
## call: o aviso de que ele apareceu (o lugar entra no %s).
const LIST := {
	"umbralisk": {
		"name": "Umbralisk", "speed": 1.55, "pet_scale": 0.42, "wild_scale": 0.85,
		"seat_bone": "spine", "seat": Vector3(0.0, 1.2, -0.30), "smoke": Color("#8d7bb0"),
		"call": ["Um uivo estranho ecoa %s...", "A strange howl echoes %s..."],
		"places": ["falls", "watch", "clearing", "marsh", "lowlands"],
		"hour": "night", "treat": {"meat": 4},
	},
	"vulpixor": {
		"name": "Vulpixor", "speed": 1.55, "pet_scale": 0.42, "wild_scale": 0.85,
		"seat_bone": "spine", "seat": Vector3(0.0, 1.0, -0.20), "smoke": Color("#d98a72"),
		"call": ["Caudas cor de brasa brilham %s...", "Ember-red tails glow %s..."],
		"places": ["ruins", "deep_south", "east", "clearing"],
		"hour": "afternoon", "treat": {"molten_stinger": 2},
	},
	"aeralon": {
		"name": "Aeralon", "speed": 1.4, "fly": 1.85, "pet_scale": 0.40, "wild_scale": 0.85,
		"seat_bone": "chest", "seat": Vector3(0.0, 1.12, -0.22), "smoke": Color("#9cc3e6"),
		"call": ["Um grito de águia corta o céu %s...", "An eagle's cry cuts the sky %s..."],
		"places": ["watch", "lookout", "falls", "deep_south"],
		"hour": "morning", "treat": {"bat_wing": 4},
	},
	"terragorn": {
		"name": "Terragorn", "speed": 1.55, "pet_scale": 0.40, "wild_scale": 0.85,
		"seat_bone": "chest", "seat": Vector3(0.62, 1.92, -0.28), "smoke": Color("#b59a80"),
		"call": ["O chão treme %s...", "The ground trembles %s..."],
		"places": ["iron_cave", "watch", "crypt", "ruins"],
		"hour": "morning", "treat": {"crystal": 4},
	},
	"aquorim": {
		"name": "Aquorim", "speed": 1.35, "swim": 1.6, "pet_scale": 0.46, "wild_scale": 0.95,
		"seat_bone": "spine", "seat": Vector3(0.0, 1.56, -0.12), "smoke": Color("#86cfe0"),
		"call": ["Pegadas molhadas aparecem %s...", "Wet tracks appear %s..."],
		"places": ["pond", "falls", "south_bridge", "marsh"],
		"hour": "afternoon", "treat": {"raw_fish": 3},
	},
	"lumira": {
		"name": "Lumira", "speed": 1.55, "pet_scale": 0.38, "wild_scale": 0.8,
		"seat_bone": "spine", "seat": Vector3(0.0, 0.93, -0.34), "smoke": Color("#f0d79a"),
		"call": ["Uma luz dourada saltita %s...", "A golden light hops about %s..."],
		"places": ["clearing", "orchard", "grove", "lookout"],
		"hour": "afternoon", "treat": {"honey": 2},
	},
	"floragon": {
		"name": "Floragon", "speed": 1.55, "pet_scale": 0.38, "wild_scale": 0.8,
		"seat_bone": "spine", "seat": Vector3(0.0, 1.28, -0.28), "smoke": Color("#a9cf8a"),
		"call": ["Um cheiro de flores vem de longe, %s...", "A scent of flowers drifts from %s..."],
		"places": ["grove", "orchard", "crypt", "marsh"],
		"hour": "morning", "treat": {"mushroom": 4},
	},
	"voltzir": {
		"name": "Voltzir", "speed": 1.55, "pet_scale": 0.42, "wild_scale": 0.85,
		"seat_bone": "spine", "seat": Vector3(0.0, 1.0, -0.32), "smoke": Color("#ecd27a"),
		"call": ["Faíscas estalam %s...", "Sparks crackle %s..."],
		"places": ["east", "watch", "iron_cave", "lowlands"],
		"hour": "night", "treat": {"energy_condenser": 1},
	},
}
const CHANCE := 0.45            # a cada manhã, tarde ou noite, um pode aparecer
const HOURS := {
	"morning": "de manhã / in the morning", "afternoon": "à tarde / in the afternoon", "night": "à noite / at night",
}
## Missão do Tico (quests.gd): duas pegadas e, no fim delas, uma Lumira mansa a qualquer hora.
const QUEST := "first_mount"
const QUEST_PET := "lumira"
const QUEST_TREAT := {"fruit": 3}
const TRACKS := [Vector3(-130, 0, 52), Vector3(-62, 0, 24)]
const QUEST_DEN := "grove"
const PetTrack = preload("res://scripts/world/pet_track.gd")
const GALLOP_BOOST := 1.35      # Shift montado: gasta uma carga de esquiva
const GALLOP_PEAK := 1.44       # pico rápido na arrancada do galope
const GALLOP_TIME := 1.8
const HIT_BLOCK := 3.0          # segundos sem montar depois de apanhar
## Personalidade de movimentação de cada montaria (sem mexer na velocidade base):
## steer/turn: resposta nas curvas; bank: inclinação lateral (°); weight: massa (passos, mola e tremor);
## stride: metros entre passos no chão; fx: partícula elemental no galope ("embers", "sparks" ou "dust").
const DEFAULT_MOTION := {
	"steer": 0.38, "turn": 0.45, "bank": 12.0, "weight": 1.0, "stride": 2.3, "fx": "dust",
}
const MOTION := {
	"umbralisk": {"steer": 0.39, "turn": 0.46, "bank": 13.0, "weight": 1.05, "stride": 2.4, "fx": "embers"},
	"vulpixor":  {"steer": 0.45, "turn": 0.54, "bank": 15.0, "weight": 0.90, "stride": 2.2, "fx": "embers"},
	"aeralon":   {"steer": 0.41, "turn": 0.48, "bank": 26.0, "weight": 0.95, "stride": 2.0, "fx": "dust"},
	"terragorn": {"steer": 0.29, "turn": 0.34, "bank": 7.0,  "weight": 1.65, "stride": 2.6, "fx": "dust"},
	"aquorim":   {"steer": 0.33, "turn": 0.38, "bank": 10.0, "weight": 1.25, "stride": 1.85, "fx": "dust"},
	"lumira":    {"steer": 0.47, "turn": 0.57, "bank": 16.0, "weight": 0.80, "stride": 2.05, "fx": "embers"},
	"floragon":  {"steer": 0.38, "turn": 0.45, "bank": 12.0, "weight": 1.05, "stride": 2.45, "fx": "embers"},
	"voltzir":   {"steer": 0.46, "turn": 0.55, "bank": 15.5, "weight": 0.90, "stride": 2.25, "fx": "sparks"},
}

var wild := {}                  # {"id", "pos", "yaw"} do selvagem de agora
var _director: Node
var _turn := ""      # dia e parte do dia já sorteados
var _look := 0.0
var _quest_wait := 0.0
var _last_place := ""
var _creature: Node3D


func _ready() -> void:
	_director = get_parent()
	for i in TRACKS.size():
		var track := PetTrack.new()
		track.name = "Track%d" % i
		track.setup(self, i, TRACKS[i], TRACKS[i + 1] if i + 1 < TRACKS.size() else PLACES[QUEST_DEN][0])
		add_child(track)


# --- Dono ---------------------------------------------------------------------------

func owned(peer: int) -> Array:
	return ((_director.get("progress") as Dictionary).get(peer, {}) as Dictionary).get("pets", [])


func active(peer: int) -> String:
	var id := str(((_director.get("progress") as Dictionary).get(peer, {}) as Dictionary).get("pet", ""))
	return id if LIST.has(id) else ""


static func clean(saved: Variant) -> Array:
	var out := []
	if saved is Array:
		for id: Variant in saved:
			if id is String and LIST.has(id) and not id in out:
				out.append(id)
	return out


func grant(peer: int, id: String) -> bool:
	var record: Variant = (_director.get("progress") as Dictionary).get(peer)
	if not multiplayer.is_server() or not LIST.has(id) or not record is Dictionary or id in owned(peer):
		return false
	var pets := owned(peer).duplicate()
	pets.append(id)
	record["pets"] = pets
	record["pet"] = id
	_director.set("_dirty", true)
	if bool(_director.get("autosave")):
		_director.call("save_character", peer)
	return true


## Escolha do jogador (mochila): qual anda ao lado e vira montaria.
@rpc("any_peer", "call_local", "reliable")
func request_active(id: String) -> void:
	if not multiplayer.is_server():
		return
	var peer := maxi(multiplayer.get_remote_sender_id(), 1)
	if not id in owned(peer) or active(peer) == id:
		return
	(_director.get("progress") as Dictionary)[peer]["pet"] = id
	_director.set("_dirty", true)
	if bool(_director.get("autosave")):
		_director.call("save_character", peer)


# --- Hora, isca e pistas ------------------------------------------------------------

## Parte do dia de agora: "morning", "afternoon" ou "night".
func hour() -> String:
	var phase := str(_director.get("phase"))
	if phase in ["dusk", "night"]:
		return "night"
	return "afternoon" if phase == "day" and float(_director.get("phase_time")) >= float(_director.get("phase_length")) * 0.5 else "morning"


## O que o selvagem de agora quer comer.
func treat(state: Dictionary) -> Dictionary:
	return QUEST_TREAT if state.get("quest", false) else LIST[state["id"]]["treat"]


## "Carne 1/4 · ..." com o que o grupo tem na mochila.
func treat_text(wanted: Dictionary, counting := true) -> String:
	var stash: Dictionary = _director.get("stash")
	var parts := [[], []]
	for res: String in wanted:
		var names := str(GameData.RESOURCES[res]["name"]).split(" / ")
		for side in 2:
			parts[side].append("%s %d/%d" % [names[side], mini(int(stash.get(res, 0)), wanted[res]), wanted[res]] if counting else "%d× %s" % [wanted[res], names[side]])
	return "%s / %s" % [" · ".join(parts[0]), " · ".join(parts[1])]


func clues(peer: int) -> Array:
	return ((_director.get("progress") as Dictionary).get(peer, {}) as Dictionary).get("pet_clues", [])


## Anfitrião: a pessoa ouviu falar do bicho ou viu um de perto; a mochila passa a contar tudo.
func learn(peer: int, id: String) -> void:
	var record: Variant = (_director.get("progress") as Dictionary).get(peer)
	if not multiplayer.is_server() or not LIST.has(id) or not record is Dictionary or id in clues(peer):
		return
	record["pet_clues"] = clues(peer) + [id]
	_director.set("_dirty", true)


@rpc("any_peer", "call_local", "reliable")
func request_learn(id: String) -> void:
	if multiplayer.is_server():
		learn(maxi(multiplayer.get_remote_sender_id(), 1), id)


# --- Missão da primeira montaria ----------------------------------------------------

## -1 fora da missão; 0 e 1 = pegadas; 2 = domar a Lumira do bosque.
func quest_step() -> int:
	var quests: Node = _director.get("quests")
	if quests == null or int((quests.get("side_quest_stage") as Dictionary).get(QUEST, 0)) != 1:
		return -1
	for i in TRACKS.size():
		if not (quests.get("far_found") as Dictionary).has("%s:%d" % [QUEST, i]):
			return i
	return TRACKS.size()


func quest_goal() -> String:
	match quest_step():
		0: return "Procure pegadas douradas a sudoeste do Pomar · 0/2"
		1: return "Procure mais pegadas a leste, antes da ponte do rio · 1/2"
		2: return "Procure a Lumira entre o Bosque e a Lagoa e chegue com Ctrl · %s" % treat_text(QUEST_TREAT).get_slice(" / ", 0) \
				if not bool(_director.call("can_afford", QUEST_TREAT)) else "Procure a Lumira entre o Bosque e a Lagoa: chegue com Ctrl e segure E"
	if int((_director.get("quests").get("side_quest_stage") as Dictionary).get(QUEST, 0)) == 0:
		return "Siga as pegadas, leve 3 frutas e dome quem as deixou"
	return "Volte e conte ao Tico"


func quest_place() -> Vector3:
	var at := maxi(quest_step(), 0)
	return WorldTerrain.snap(TRACKS[at] if at < TRACKS.size() else PLACES[QUEST_DEN][0])


func found_track(step: int) -> void:
	if not multiplayer.is_server() or quest_step() != step:
		return
	var quests: Node = _director.get("quests")
	quests.get("far_found")["%s:%d" % [QUEST, step]] = true
	_director.call("grant_xp", 40)
	_director.call("tell", "victory", ["As pegadas vão para o leste, na direção do rio. / The tracks head east, toward the river.",
			"Pelos dourados na grama! Ela está entre o Bosque e a Lagoa. Leve 3 frutas e chegue devagar. / Golden fur in the grass! She is between the Grove and the Pond. Bring 3 fruit and go slowly."][step])
	_director.set("_dirty", true)
	quests.call("_push")


## Alguém está na hora de domar a Lumira da missão? (no mundo online, qualquer um dos presentes)
func _quest_due() -> bool:
	if not Online.serving:
		return quest_step() == TRACKS.size()
	var due := false
	for peer: int in (_director.get("people") as Dictionary):
		_director.set("_actor", peer)
		due = due or quest_step() == TRACKS.size()
	_director.set("_actor", 0)
	return due


func _tick_quest(delta: float) -> void:
	var due := _quest_due()
	if bool(wild.get("quest", false)):
		if not due:
			_sync_wild.rpc({})
	elif due:
		_quest_wait -= delta
		if _quest_wait <= 0.0:
			_quest_wait = 6.0      # assustada, ela volta logo
			_sync_wild.rpc({"id": QUEST_PET, "pos": WorldTerrain.snap(PLACES[QUEST_DEN][0]), "yaw": randf() * TAU, "quest": true})
	else:
		_quest_wait = 0.0


# --- Montaria -----------------------------------------------------------------------

## Quanto o bicho corre no ar ("fly") ou na água ("swim"); 0 = não sabe.
static func can(id: String, skill: String) -> float:
	return float((LIST[id] as Dictionary).get(skill, 0.0)) if LIST.has(id) else 0.0


static func speed(id: String) -> float:
	return float(LIST[id]["speed"]) if LIST.has(id) else 1.0


static func motion(id: String) -> Dictionary:
	return MOTION.get(id, DEFAULT_MOTION)


## Curva de velocidade do galope: arrancada vigorosa no início e retorno suave no fim.
static func gallop_multiplier(left: float) -> float:
	if left <= 0.0:
		return 1.0
	var elapsed := maxf(0.0, GALLOP_TIME - left)
	if elapsed < 0.30:
		return lerpf(GALLOP_PEAK, GALLOP_BOOST, smoothstep(0.06, 0.30, elapsed))
	if left < 0.45:
		return lerpf(1.0, GALLOP_BOOST, smoothstep(0.0, 0.45, left))
	return GALLOP_BOOST


## Lugar onde ninguém fica montado (caverna, salão do castelo).
func indoors(player: Node3D) -> bool:
	if CaveMaps.is_underground(player.global_position):
		return true
	var castle := get_tree().get_first_node_in_group("castle")
	return castle != null and bool(castle.get("_inside"))


## Por que não dá para montar agora ("" quando dá).
func mount_problem(player: Node3D) -> String:
	if active(int(player.call("peer_id"))).is_empty():
		return "Você ainda não domou nenhum bicho / You have not tamed a creature yet"
	if indoors(player):
		return "Aqui dentro não cabe / No room in here"
	if bool(_director.call("danger_near", player.global_position)):
		return "Inimigos por perto / Enemies nearby"
	return ""


# --- Selvagem -----------------------------------------------------------------------

func reset() -> void:
	_turn = ""
	_quest_wait = 0.0
	if not wild.is_empty():
		wild = {}
		_show_wild()


func send_to(peer: int) -> void:
	if not wild.is_empty():
		_sync_wild.rpc_id(peer, wild)


func _physics_process(delta: float) -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server() or not bool(_director.call("is_running")):
		return
	_tick_quest(delta)
	_look -= delta
	if _look > 0.0:
		return
	_look = 0.5
	if not wild.is_empty():
		for player: Node3D in get_tree().get_nodes_in_group("players"):
			if player.global_position.distance_to(wild["pos"]) < 9.0:
				learn(int(player.call("peer_id")), str(wild["id"]))
	if wild.get("quest", false):
		return
	# passou a hora dele: some, a não ser que alguém esteja chegando perto
	if not wild.is_empty() and str(wild.get("hour", hour())) != hour() and not _someone_near(wild["pos"], 16.0):
		_sync_wild.rpc({})
	var turn := "%d %s" % [int(_director.get("day")), hour()]
	if turn != _turn and wild.is_empty():
		_turn = turn
		if not _quest_due() and randf() < CHANCE:
			appear(pick_wild())


## Quem aparece hoje: de preferência um que falta para alguém que está jogando.
func pick_wild() -> String:
	var about := LIST.keys().filter(func(id: String) -> bool: return LIST[id]["hour"] == hour())
	var missing := about.filter(func(id: String) -> bool:
		return get_tree().get_nodes_in_group("players").any(func(p: Node) -> bool: return not id in owned(int(p.call("peer_id")))))
	return str((missing if not missing.is_empty() else about).pick_random())


## Põe o selvagem num ponto livre, longe de todos. `place` fixa o lugar (testes).
func appear(id: String, place := "") -> void:
	if place.is_empty():
		var free := (LIST[id]["places"] as Array).filter(func(key: String) -> bool:
			return key != _last_place and not _someone_near(PLACES[key][0], 45.0))
		if free.is_empty():
			return
		place = free.pick_random()
	_last_place = place
	var spot: Array = PLACES[place]
	_sync_wild.rpc({"id": id, "pos": WorldTerrain.snap(spot[0]), "yaw": randf() * TAU, "hour": hour()})
	var words: Array = LIST[id]["call"]
	_director.rpc("_rpc_event", "craft", "%s / %s" % [str(words[0]) % spot[1], str(words[1]) % spot[2]])


func _someone_near(at: Vector3, reach: float) -> bool:
	for player: Node3D in get_tree().get_nodes_in_group("players"):
		if Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length() < reach:
			return true
	return false


@rpc("authority", "call_local", "reliable")
func _sync_wild(state: Dictionary) -> void:
	wild = state
	_show_wild()


func _show_wild() -> void:
	if is_instance_valid(_creature):
		_creature.call("vanish")
		remove_child(_creature)
		_creature.queue_free()
	_creature = null
	if wild.is_empty() or not LIST.has(str(wild.get("id", ""))):
		return
	_creature = WildCreature.new()
	_creature.name = "Wild"
	_creature.call("setup", self, wild)
	add_child(_creature)


## Assustou: foge correndo e some (todos veem).
func scare(from: Vector3) -> void:
	if multiplayer.is_server() and is_instance_valid(_creature):
		_flee.rpc(from)


@rpc("authority", "call_local", "reliable")
func _flee(from: Vector3) -> void:
	if is_instance_valid(_creature):
		_creature.call("flee", from)


## Anfitrião: o selvagem terminou de fugir.
func gone() -> void:
	if multiplayer.is_server():
		_sync_wild.rpc({})


func tame(peer: int) -> void:
	if not multiplayer.is_server() or wild.is_empty():
		return
	var id := str(wild["id"])
	var player: Node = _director.call("player_for_peer", peer)
	var fed := treat(wild)
	var guided := bool(wild.get("quest", false))
	if guided and Online.serving and quest_step() != TRACKS.size():
		return      # é de quem seguiu as pegadas
	if player == null or not bool(_director.call("can_afford", fed)) or not (grant(peer, id) or guided):
		return
	_director.call("_pay", fed)
	_director.set("_dirty", true)
	learn(peer, id)
	if guided:      # a primeira montaria é de quem veio junto também
		var quests: Node = _director.get("quests")
		for friend: Node3D in get_tree().get_nodes_in_group("players"):
			if friend.global_position.distance_to(wild["pos"]) >= 60.0:
				continue
			if Online.serving:
				_director.set("_actor", int(friend.call("peer_id")))
				if quest_step() != TRACKS.size():
					continue
				quests.get("side_quest_stage")[QUEST] = 2
				quests.call("_push")
			grant(int(friend.call("peer_id")), id)
		_director.set("_actor", 0)
		if not Online.serving:
			quests.get("side_quest_stage")[QUEST] = 2
			quests.call("_push")
	_sync_wild.rpc({})
	var who := str(player.get("display_name"))
	_director.rpc("_rpc_event", "victory", "%s domou %s! Aperte G para montar. / %s tamed %s! Press G to ride." % [who, LIST[id]["name"], who, LIST[id]["name"]])

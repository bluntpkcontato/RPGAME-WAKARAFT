extends Node3D
## Runs the survival loop on the host: day/night clock, shared stash, camp
## campfires, objectives, night waves, player attacks and specials. Clients
## receive the state through RPCs and only draw it.

const ImpactFeel = preload("res://scripts/combat/impact_feel.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const ClassPowers = preload("res://scripts/game/class_powers.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const Telegraph = preload("res://scripts/combat/telegraph.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const PowerModels = preload("res://scripts/combat/power_models.gd")
const EnemyCorpse = preload("res://scripts/combat/enemy_corpse.gd")
const FireSite = preload("res://scripts/world/fire_site.gd")
const Rift = preload("res://scripts/world/rift.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const WorldSave = preload("res://scripts/game/world_save.gd")
const CharacterSave = preload("res://scripts/game/character_save.gd")
const AccountStore = preload("res://scripts/game/account_store.gd")
const Talents = preload("res://scripts/game/talents.gd")
const Attributes = preload("res://scripts/game/attributes.gd")
const Spirits = preload("res://scripts/game/spirits.gd")
const Minions = preload("res://scripts/game/minions.gd")
const Campaign = preload("res://scripts/game/campaign.gd")
const SnowStory = preload("res://scripts/game/snow_story.gd")
const Territories = preload("res://scripts/game/territories.gd")
const Caves = preload("res://scripts/game/caves.gd")
const CaveMaps = preload("res://scripts/world/cave_maps.gd")
const Quests = preload("res://scripts/game/quests.gd")
const Masteries = preload("res://scripts/game/masteries.gd")
const Stones = preload("res://scripts/game/stones.gd")
const Swimming = preload("res://scripts/game/swimming.gd")
const Passives = preload("res://scripts/game/passives.gd")
var passives: Passives      # passiva de combate de cada classe
const Basics = preload("res://scripts/game/basics.gd")
const BasicFx = preload("res://scripts/combat/basic_fx.gd")
const RpgRandom = preload("res://scripts/game/rpg_random.gd")
const ENEMY_SCENE: PackedScene = preload("res://scenes/enemies/enemy.tscn")

signal state_changed
signal event_raised(kind: String, text: String)

# --- Mundo online: de quem é o estado ---------------------------------------------------
## Servidor online: peer -> {"bag", "quests", "campaign", ...} de cada personagem.
var people := {}
## Por quem o servidor está agindo fora de um pedido de rede (0 = ninguém).
var _actor := 0
var _solo_bag := {"stash": {"wood": 0, "stone": 0, "essence": 0}, "collected": {"wood": 0, "stone": 0, "essence": 0}, "boss_defeated": false, "done": {}}
## Quem está a esta distância divide abate, XP e avanço de missão.
const SHARE_RADIUS := 45.0
## Margem para a câmera afastada e poderes que atravessam a tela.
const FX_RADIUS := 64.0


## Personagem do momento no servidor online: o escolhido em `_actor` ou quem mandou o pedido.
func actor() -> int:
	if _actor > 0:
		return _actor
	var sender := multiplayer.get_remote_sender_id() if multiplayer.has_multiplayer_peer() else 0
	return sender if sender > 1 else 0


## Parte `section` do estado do personagem do momento; fora do servidor online, a única (`solo`).
func own(section: String, solo: Dictionary, blank: Dictionary) -> Dictionary:
	if not NetworkManager.serving:
		return solo
	var who := actor()
	if who == 0 or not people.has(who):
		return solo
	var mine: Dictionary = people[who]
	if not mine.has(section):
		mine[section] = blank.duplicate(true)
	return mine[section]


func _bag() -> Dictionary:
	return own("bag", _solo_bag, _solo_bag) if NetworkManager.serving else _solo_bag


func _fresh_bag() -> Dictionary:
	var empty := {}
	for resource: String in GameData.RESOURCES:
		empty[resource] = 0
	return {"stash": empty, "collected": empty.duplicate(), "boss_defeated": false, "done": {}}


## Quem recebe um prêmio: o personagem do momento no mundo online, todos numa sala comum.
func _reward_peers() -> Array:
	if NetworkManager.serving and actor() > 0:
		return [actor()] if progress.has(actor()) else []
	return progress.keys()


## Os personagens que contam para os objetivos na tela: só o próprio no mundo online.
func _counted_peers() -> Array:
	if NetworkManager.mmo:
		return [actor() if NetworkManager.serving else multiplayer.get_unique_id()]
	return gear.keys()


## Servidor online: jogadores perto o bastante para dividir o que aconteceu em `at`.
func sharers(at: Vector3, radius := SHARE_RADIUS) -> Array[int]:
	var found: Array[int] = []
	for player: Node in get_tree().get_nodes_in_group("players"):
		var peer := int(player.call("peer_id"))
		if people.has(peer) and (player as Node3D).global_position.distance_to(at) <= radius:
			found.append(peer)
	return found


## Aviso na tela: só para o personagem do momento no mundo online, para todos no resto.
func tell(kind: String, text: String) -> void:
	if NetworkManager.serving and actor() > 0:
		if actor() in multiplayer.get_peers():
			_rpc_event.rpc_id(actor(), kind, text)
	else:
		_rpc_event.rpc(kind, text)


func _send_state() -> void:
	if not NetworkManager.serving:
		_sync_state.rpc(_state_dict())
		return
	var was := _actor
	for peer: int in _player_keys:
		if peer in multiplayer.get_peers():
			_actor = peer
			_sync_state.rpc_id(peer, _state_dict())
	_actor = was
	_apply_state_visuals()
	state_changed.emit()


## O que fica guardado na conta, além de nível e equipamento.
func _personal_snapshot() -> Dictionary:
	return {"collected": collected, "boss_defeated": boss_defeated, "quests": quests.call("snapshot"),
		"campaign": campaign.call("snapshot"), "travel": fast_travel.call("snapshot"),
		"territories": territories.call("snapshot"), "caves": caves.call("personal_snapshot"),
		"waystone": waystone.call("snapshot")}


func _restore_personal(data: Variant) -> void:
	if not data is Dictionary:
		return
	if data.get("collected") is Dictionary:
		collected.merge(data["collected"], true)
	boss_defeated = bool(data.get("boss_defeated", false))
	quests.call("restore", data.get("quests", {}))
	campaign.call("restore", data.get("campaign", {}))
	fast_travel.call("restore", data.get("travel", []))
	territories.call("restore", data.get("territories", {}))
	caves.call("restore_personal", data.get("caves", {}))
	waystone.call("restore", data.get("waystone", {}))

@export_group("Clock / Relógio (segundos)")
@export var expedition := true
@export var first_day_length := 200.0
@export var day_length := 150.0
@export var dusk_length := 14.0
@export var night_length := 80.0
@export var night_growth := 10.0
@export var dawn_length := 8.0
@export_group("Balance / Equilíbrio")
@export var hearth_base_health := 360.0
@export var hearth_regen_wood := 30.0
@export var wave_spread := 0.6

var day := 1
var phase := "lobby"
var phase_time := 0.0
var phase_length := 1.0
var running := false
## Ouro, materiais e avanço de quem está jogando. Em sala comum é um só, do grupo; no
## mundo online cada personagem tem o seu (ver own()).
var stash: Dictionary:
	get: return _bag()["stash"]
	set(value): _bag()["stash"] = value
var collected: Dictionary:
	get: return _bag()["collected"]
	set(value): _bag()["collected"] = value
var structures := {}
var _campfire_count := 0
var hearth_hp := 220.0
var hearth_max := 360.0
var boss_defeated: bool:
	get: return _bag()["boss_defeated"]
	set(value): _bag()["boss_defeated"] = value
## Crafted gear per peer id: {peer_id: [recipe ids]}. Host-owned, synced.
var gear := {}
var chest: Node      # baú pessoal do Ivo (chest.gd)
var gear_trade: Node # vender, recomprar, desmanchar e proteger peças (gear_trade.gd)
## Encontros cujo bando está morto e ainda não voltou: a seta das missões procura outro ponto.
var resting: Array = []
var equipped_armor := {}
## peer -> {slot: item id} for weapon, axe and pick (armor uses equipped_armor).
var equipped_gear := {}
## peer -> {item_id: int (1..5)} e {item_id: enchant_id}.
var gear_upgrades := {}
var gear_enchants := {}
## peer -> Array[String] de 5 posicoes (teclas 1 a 5): id do poder equipado ou "".
var power_bar := {}
## peer -> {"strength"/"defense": seconds left}. Host ticks; synced for the HUD.
var buffs := {}
## Level and powers per peer id: {peer: {"xp": int, "talents": {node: rank}}}.
## Host-owned, synced and saved with the character.
var progress := {}
var _ambush := {} # peer -> world time until the smoke bonus ends
var _weapon_dots: Array[Dictionary] = []   # fogo e veneno das armas
var _weapon_icd := {}                      # peer -> quando a habilidade da arma pode disparar de novo
var _nova_hits := {}                       # peer -> golpes desde a última explosão solar
var _rally := {} # peer -> {"until": time, "pct": bonus} from Battle Shout
var forms: Node            # formas de bicho do Druida (druid_forms.gd)
var _formless := false     # lê a barra humana mesmo com o Druida transformado (salvar, subir de nível)
var _technique_ready_at := {}
var _recent_evades := {}
var _rpg_rng: RandomNumberGenerator = RpgRandom.make_rng()
var daily_omen: Dictionary = RpgRandom.OMENS[0].duplicate()
var _frost_fields: Array[Dictionary] = []
var raid_target := ""
var _raid_origin := Vector3.ZERO
var save_path := "user://ecos_world.save"
## The host saves by itself at dawn, when someone leaves and when the room
## closes. Off for test scripts, which pick their own save files.
var autosave := not OS.get_cmdline_args().has("--script")
## De quanto em quanto tempo o jogo grava sozinho: fechar à força perde no máximo isto.
const AUTOSAVE_EVERY := 20.0
var _autosave_left := AUTOSAVE_EVERY
var _save_warned := false

var _sites := {}
var _rifts: Array[Node3D] = []
var _spawn_queue: Array = []
var _enemy_counter := 0
var _dirty := false
var _world_time := 0.0
var _sync_timer := 0.0
var _clock_timer := 0.0
var _goals_timer := 0.0
var _pending_hits: Array = []
## Shots in flight (server): each moves every physics tick and hurts the first
## mobs its path touches, wherever they walked since the cast.
var _flying: Array = []
var _shot_counter := 0
## Shot visuals on this computer by id, so a shot that hits stops there.
var _shot_fx: Dictionary = {}
var _traps := {}
var _trap_visuals := {}
var _trap_counter := 0
var _groves: Array = []
var _day_raid_done := false
var _done_objectives: Dictionary:
	get: return _bag()["done"]
	set(value): _bag()["done"] = value
var _fx_root: Node3D
var _wild_spawned := {}
var _wild_spawn_queue: Array[Dictionary] = []
## Encontros que já receberam o reforço desta noite.
var _night_packs := {}
var _wild_timer := 0.0
var _characters := {}
var _pending_world := {}
var _player_keys := {}
var character_save_dir := CharacterSave.DIR
var account_save_dir := AccountStore.DIR
var character_save_enabled := true
var _resource_cells := {}
const RESOURCE_CELL_SIZE := 8.0

@onready var _enemies_root: Node3D = $Enemies
@onready var _enemy_spawner: MultiplayerSpawner = $EnemySpawner
@onready var _sites_root: Node3D = $CampStructures
@onready var _campfire: Node = get_node_or_null("../StarterClearing/Camp/Fire")
@onready var survival: Node3D = $Survival
## Sacolinhas de saque no chão (scripts/game/loot.gd), criado em _ready.
var loot: Node
## Druid Summoner spirits (scripts/game/spirits.gd), made in _ready on every peer.
var spirits: Node3D
## Necromancer undead minions (scripts/game/minions.gd), made in _ready on every peer.
var minions: Node3D
## Estado da campanha (scripts/game/campaign.gd), criado em _enter_tree em todas as máquinas.
var campaign: Node
var territories: Node
var caves: Node3D
var quests: Node
var fast_travel: Node
var pets: Node
## Grupos do mundo online (scripts/game/party.gd).
var party: Node
## Construções e bichos postos pela conta criadora (scripts/game/creator.gd).
var creator: Node3D
## Conversa da sala e comandos do criador (scripts/game/chat.gd).
var chat: Node
@onready var waystone: Node3D = $"../Frontier/Waystone"


func _enter_tree() -> void:
	add_to_group("director")
	if campaign == null:
		campaign = Campaign.new()
		campaign.name = "Campaign"
		add_child(campaign)
	if territories == null:
		territories = Territories.new()
		territories.name = "Territories"
		add_child(territories)
	if caves == null:
		caves = Caves.new()
		caves.name = "Caves"
		add_child(caves)
	if quests == null:
		quests = Quests.new()
		quests.name = "Quests"
		add_child(quests)
	if fast_travel == null:
		fast_travel = preload("res://scripts/game/fast_travel.gd").new()
		fast_travel.name = "FastTravel"
		add_child(fast_travel)
	if pets == null:
		pets = preload("res://scripts/game/pets.gd").new()
		pets.name = "Pets"
		add_child(pets)
	if creator == null:
		creator = preload("res://scripts/game/creator.gd").new()
		creator.name = "Creator"
		add_child(creator)
	if chat == null:
		chat = preload("res://scripts/game/chat.gd").new()
		chat.name = "Chat"
		add_child(chat)
	if party == null:
		party = preload("res://scripts/game/party.gd").new()
		party.name = "Party"
		add_child(party)


func _ready() -> void:
	load("res://scripts/enemies/enemy_models.gd").warm()
	if autosave and not NetworkManager.dedicated:
		var reset_error: int = AccountStore.reset_progress_once(save_path, character_save_dir, account_save_dir)
		if reset_error != OK:
			push_error("Falha ao iniciar a campanha limpa: %s" % error_string(reset_error))
	loot = preload("res://scripts/game/loot.gd").new()
	loot.name = "Loot"
	add_child(loot)
	chest = preload("res://scripts/game/chest.gd").new()
	chest.name = "Chest"
	add_child(chest)
	gear_trade = preload("res://scripts/game/gear_trade.gd").new()
	gear_trade.name = "GearTrade"
	add_child(gear_trade)
	spirits = Spirits.new()
	spirits.name = "Spirits"
	add_child(spirits)
	spirits.call("setup", self)
	minions = Minions.new()
	minions.name = "Minions"
	add_child(minions)
	minions.call("setup", self)
	var powers := ClassPowers.new()
	powers.name = "Powers"
	add_child(powers)
	powers.setup(self)
	forms = preload("res://scripts/game/druid_forms.gd").new()
	forms.name = "Forms"
	forms.director = self
	add_child(forms)
	var sidearms := preload("res://scripts/game/sidearms.gd").new()
	sidearms.name = "Sidearms"
	sidearms.director = self
	add_child(sidearms)
	passives = Passives.new()
	passives.name = "Passives"
	passives.director = self
	add_child(passives)
	_fx_root = self
	_enemy_spawner.spawn_function = _spawn_enemy
	for node: Node3D in get_tree().get_nodes_in_group("resource_nodes"):
		var cell := _resource_cell(node.global_position)
		if not _resource_cells.has(cell):
			_resource_cells[cell] = []
		_resource_cells[cell].append(node)
	for i in GameData.RIFTS.size():
		var rift: Node3D = Rift.new()
		rift.name = "Rift%d" % i
		rift.position = GameData.RIFTS[i]
		add_child(rift)
		_rifts.append(rift)
	_reset_state()
	NetworkManager.session_started.connect(_on_session_started)
	NetworkManager.session_ended.connect(_on_session_ended)
	NetworkManager.player_joined.connect(_on_player_joined)
	NetworkManager.player_left.connect(_on_player_left)
	NetworkManager.session_ending.connect(_autosave)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_autosave()


## Saves when this computer hosts a running world and autosave is on.
## Roda também a cada AUTOSAVE_EVERY segundos.
func _autosave() -> void:
	if autosave and running and multiplayer.multiplayer_peer != null and multiplayer.is_server():
		_autosave_left = AUTOSAVE_EVERY
		var was := _actor
		for peer_id: int in _player_keys:
			_actor = peer_id
			save_character(peer_id)
		_actor = was
		var error := save_world()
		if error != OK:
			push_error("Mundo não foi salvo em %s: %s" % [save_path, error_string(error)])
			if not _save_warned:
				tell("warning", "O jogo não conseguiu salvar o mundo! / The game could not save the world!")
		_save_warned = error != OK


# --- Session lifecycle ------------------------------------------------------------

func _on_session_started(is_host: bool) -> void:
	if is_host:
		_reset_state()
		running = true
		var snapshot := _pending_world
		_pending_world = {}
		if not snapshot.is_empty():
			day = maxi(1, int(snapshot.get("day", 1)))
		_enter_phase("day")
		if not snapshot.is_empty():
			_restore_world(snapshot)


func _on_session_ended(_reason: String) -> void:
	_reset_state()
	for enemy in _enemies_root.get_children():
		enemy.queue_free()
	for corpse in get_tree().get_nodes_in_group("enemy_corpses"):
		corpse.queue_free()
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		node.call("apply_state", [node.get("max_hits"), false])
	var wilds := get_tree().get_first_node_in_group("wilds")
	if wilds != null and wilds.has_method("reset_all"):
		wilds.call("reset_all")
	for rift: Node in _rifts:
		rift.call("set_open", false)
	_apply_state_visuals()
	state_changed.emit()


func _on_player_joined(peer_id: int, info: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	if NetworkManager.serving:
		people[peer_id] = {"bag": _fresh_bag()}
	_actor = peer_id
	_welcome(peer_id, info)
	_actor = 0


func _welcome(peer_id: int, info: Dictionary) -> void:
	var key := _character_key(peer_id, info)
	_adopt_legacy_character(key, peer_id, info)
	var record: Dictionary = {}
	var display_name := str(info.get("name", ""))
	if not key in _player_keys.values():
		_player_keys[peer_id] = key
		record = _characters.get(key, {})
		if character_save_enabled:
			var join_class := str(info.get("character", {}).get("class", ""))
			var account_name := str(info.get("character", {}).get("account", ""))
			var char_rec := {}
			if not account_name.is_empty():
				char_rec = AccountStore.get_character(account_name, join_class, account_save_dir)
			else:   # sem conta: o save antigo por nome (contas nunca caem nele)
				char_rec = CharacterSave.load_character(display_name, character_save_dir)
			if NetworkManager.serving:
				_restore_account_stash(char_rec, {})
				_restore_personal(char_rec.get("personal"))
				record = char_rec      # no servidor a conta manda; do mundo só vem a posição
			elif peer_id == 1:
				_restore_account_stash(char_rec, record)
			if not char_rec.is_empty() and not NetworkManager.serving:
				record = _merge_character_save(record, char_rec, join_class)
		if str(info.get("character", {}).get("class", "")) == "druid":
			record = GameData.staffs_to_claws(record)
		gear[peer_id] = record.get("gear", []).duplicate()
		var saved: Variant = record.get("progress", {})
		var saved_progress: Dictionary = saved if saved is Dictionary else {}
		var class_id := str(info.get("character", {}).get("class", ""))
		var saved_xp: Variant = saved_progress.get("xp", 0)
		progress[peer_id] = {
			"xp": maxi(int(saved_xp) if (saved_xp is int or saved_xp is float) else 0, 0),
			"talents": Talents.clean(class_id, saved_progress.get("talents", {})),
			"attrs": Attributes.fit(Talents.level_for(maxi(int(saved_xp) if (saved_xp is int or saved_xp is float) else 0, 0)),
					Attributes.clean(saved_progress.get("attrs", {}))),
			"tracked_quest": str(saved_progress.get("tracked_quest", "")),
			"chest": chest.call("clean", saved_progress.get("chest"), gear[peer_id]),
			"trade": gear_trade.call("clean", saved_progress.get("trade")),
			"forge_goal": str(saved_progress.get("forge_goal", "")) if GameData.RECIPES.has(str(saved_progress.get("forge_goal", ""))) else "",
			"worn_weapon": str(saved_progress.get("worn_weapon", "")),
			"second": _clean_second(class_id, saved_progress.get("second")),
			"swap_gear": _clean_swap_gear(class_id, saved_progress.get("swap_gear")),
			"pets": pets.call("clean", saved_progress.get("pets", [])),
			"pet": str(saved_progress.get("pet", "")),
			"stones": Stones.clean(saved_progress.get("stones")),
			"zuhr": preload("res://scripts/world/desert_lamp.gd").clean(saved_progress.get("zuhr")),   # lâmpada e desejos
			"swim": Swimming.clean(saved_progress.get("swim")),
			"basic": Basics.clean(saved_progress.get("basic")),
			"pet_clues": pets.call("clean", saved_progress.get("pet_clues", [])),
			# personagem já salvo sem estilo continua no primeiro da classe; o novo traz a escolha do criador
			"style": GameData.clean_style(class_id, str(saved_progress.get("style",
					"" if not saved_progress.is_empty() else info.get("character", {}).get("style", "")))),
			"style_bars": (saved_progress["style_bars"] as Dictionary).duplicate(true) if saved_progress.get("style_bars") is Dictionary else {},
		}
		# os elmos destes sets chegaram depois: quem já tinha ganho o set recebe o seu, uma vez só
		if not bool(saved_progress.get("late_helms", false)):
			for set_id: String in ["andarilho", "pelagem", "sombrio", "safira", "noturno", "carmesim", "real", "vigia"]:
				if ["armor", "legs", "gloves", "boots"].all(func(k: String) -> bool: return (gear[peer_id] as Array).has(set_id + "_" + k)) \
						and not (gear[peer_id] as Array).has(set_id + "_helm"):
					(gear[peer_id] as Array).append(set_id + "_helm")
		progress[peer_id]["late_helms"] = true
		progress[peer_id]["mastery"] = Masteries.clean(class_id, saved_progress.get("mastery"), progress[peer_id]["style"],
				saved_progress.get("style_bars"), not saved_progress.is_empty())
		var saved_armor: Variant = record.get("equipped_armor")
		if saved_armor is int and saved_armor in [0, 1, 2, 3] and (saved_armor == 0 or _owns_armor(peer_id, saved_armor)):
			equipped_armor[peer_id] = saved_armor
		var saved_gear: Variant = record.get("equipped_gear")
		if saved_gear is Dictionary:
			var chosen := {}
			for slot: Variant in saved_gear:
				var item: Variant = saved_gear[slot]
				if slot in GameData.GEAR_SLOTS and item is String \
						and (item == "" or (has_gear(peer_id, item) and (GameData.RECIPES[item].get("slot") == slot \
							or (slot == "shield" and GameData.is_offhand(item))))):
					chosen[slot] = item
			equipped_gear[peer_id] = chosen
		var saved_bar: Variant = record.get("power_bar")
		if saved_bar is Array and (saved_bar as Array).size() == 5:
			power_bar[peer_id] = (saved_bar as Array).duplicate()
		else:
			power_bar[peer_id] = _default_power_bar(peer_id, class_id)
		_sync_weapon_style(peer_id)
		var saved_upg: Variant = record.get("gear_upgrades")
		if saved_upg is Dictionary:
			gear_upgrades[peer_id] = (saved_upg as Dictionary).duplicate()
		var saved_enc: Variant = record.get("gear_enchants")
		if saved_enc is Dictionary:
			gear_enchants[peer_id] = (saved_enc as Dictionary).duplicate()
	survival.call("join_peer", peer_id, record.get("survival", {}))
	_dirty = true
	if peer_id == 1:
		return
	_sync_state.rpc_id(peer_id, _state_dict())
	fast_travel.call("send_to", peer_id)
	_sync_resources.rpc_id(peer_id, _resource_states(true))
	var wilds := get_tree().get_first_node_in_group("wilds")
	if wilds != null and wilds.has_method("depleted_keys"):
		_sync_wilds.rpc_id(peer_id, wilds.call("depleted_keys"))
	survival.call("send_to", peer_id)
	waystone.call("send_to", peer_id)
	campaign.call("send_to", peer_id)
	territories.call("send_to", peer_id)
	caves.call("send_to", peer_id)
	quests.call("send_to", peer_id)
	pets.call("send_to", peer_id)
	creator.call("send_to", peer_id)
	_rpc_rifts.rpc_id(peer_id, (not expedition or not raid_target.is_empty()) and phase in ["dusk", "night"])
	for trap_id in _traps:
		_fx_trap.rpc_id(peer_id, trap_id, _traps[trap_id]["pos"], true)


func _reset_state() -> void:
	fast_travel.call("restore", [])
	day = 1
	phase = "lobby"
	phase_time = 0.0
	phase_length = 1.0
	_world_time = 0.0
	_rhythm.clear()
	_last_fight.clear()
	_last_told.clear()
	running = false
	stash = {}
	for resource: String in GameData.RESOURCES:
		stash[resource] = 0
	collected = stash.duplicate()
	structures = {"hearth": {"kind": "hearth", "pos": GameData.HEARTH_POS, "yaw": 0.0}}
	hearth_max = hearth_base_health
	hearth_hp = hearth_max
	boss_defeated = false
	gear = {}
	equipped_armor.clear()
	equipped_gear.clear()
	gear_upgrades.clear()
	gear_enchants.clear()
	power_bar.clear()
	buffs.clear()
	progress = {}
	_ambush.clear()
	_rally.clear()
	if forms != null:
		forms.call("clear")
	if spirits != null:
		spirits.call("clear")
	if minions != null:
		minions.call("clear")
	_technique_ready_at.clear()
	_recent_evades.clear()
	_frost_fields.clear()
	survival.call("reset")
	loot.call("reset")
	waystone.call("reset_state")
	campaign.call("reset_state")
	territories.call("reset_state")
	caves.call("reset_state")
	quests.call("reset_state")
	pets.call("reset")
	_characters.clear()
	_player_keys.clear()
	people.clear()
	raid_target = ""
	_raid_origin = Vector3.ZERO
	_wild_spawned.clear()
	resting = []
	_wild_spawn_queue.clear()
	_night_packs.clear()
	_spawn_queue.clear()
	_pending_hits.clear()
	_flying.clear()
	_groves.clear()
	for id in _trap_visuals:
		if is_instance_valid(_trap_visuals[id]):
			_trap_visuals[id].queue_free()
	_traps.clear()
	_trap_visuals.clear()
	_done_objectives.clear()
	_apply_state_visuals()


## Passe livre (portões, viagens, trocas): só enquanto a conta criadora está com o Modo Criador ligado.
func is_gm_account(peer_id: int) -> bool:
	return creator != null and bool(creator.call("is_on", peer_id))


func _grant_gm_account(peer_id: int) -> void:
	var max_xp := 0
	for lvl in range(1, Talents.MAX_LEVEL):
		max_xp += Talents.xp_to_next(lvl)
	var prog: Dictionary = progress.get(peer_id, {"xp": 0, "talents": {}, "attrs": {}})
	prog["xp"] = maxi(int(prog.get("xp", 0)), max_xp)
	progress[peer_id] = prog
	var chosen := str(prog.get("pet", ""))
	for pet_id: String in pets.get("LIST"):
		pets.call("grant", peer_id, pet_id)
		pets.call("learn", peer_id, pet_id)
	if not chosen.is_empty():      # ganhar os novos não troca o bicho escolhido
		prog["pet"] = chosen

	var owned: Array = (gear.get(peer_id, []) as Array).duplicate()
	for item_id: String in GameData.RECIPE_ORDER:
		var recipe: Dictionary = GameData.RECIPES[item_id]
		if recipe.get("consumable", false) or recipe.has("yield"):
			continue
		if not owned.has(item_id):
			owned.append(item_id)
	gear[peer_id] = owned

	var needs: Dictionary = survival.call("status", peer_id)
	if needs is Dictionary:
		needs["technique"] = true
		for pot: String in GameData.CONSUMABLES:
			needs[pot] = GameData.consumable_cap(pot)

	stash["bag_upgrades"] = maxi(int(stash.get("bag_upgrades", 0)), GameData.BAG_PRICES.size())
	stash["gold"] = maxi(int(stash.get("gold", 0)), 5000)
	stash["essence"] = maxi(int(stash.get("essence", 0)), 500)
	for res: String in ["wood", "stone", "plank", "fiber", "hide", "leather", "copper", "iron", "crystal", "dragon_scale", "dragon_fang", "dragon_heart", "soul_ember", "molten_stinger", "rift_shard", "venom_gland", "fruit", "raw_fish", "mushroom", "honey", "meat"]:
		stash[res] = maxi(int(stash.get(res, 0)), 25)
	_grant_all_quest_progress_for_peer(peer_id)
	if peer_id == 1 or NetworkManager.serving:
		_complete_all_quests_world()
	_dirty = true
	tell("victory", "Nível %d, todas as missões concluídas e tudo liberado! / Level %d, all quests complete and everything unlocked!" % [Talents.MAX_LEVEL, Talents.MAX_LEVEL])


## Conclui maestrias, pedras, estilos, pistas de montaria e técnica para um personagem.
func _grant_all_quest_progress_for_peer(peer_id: int) -> void:
	if not progress.has(peer_id):
		return
	var peer_class := str(NetworkManager.get_player_info(peer_id).get("character", {}).get("class", "guardian"))
	for style: String in GameData.CLASS_STYLES.get(peer_class, []):
		learn_style(peer_id, style)
	if not progress[peer_id].has("mastery"):
		progress[peer_id]["mastery"] = {"styles": [], "quests": {}}
	var mastery_quests: Dictionary = progress[peer_id]["mastery"].get("quests", {})
	for qid: String in Masteries.QUESTS:
		if Masteries.for_class(qid, peer_class):
			mastery_quests[qid] = {"stage": 3, "n": {}}
	progress[peer_id]["mastery"]["quests"] = mastery_quests
	var worn_stone := stone_of(peer_id)
	for stone_id: String in Stones.ORDER:
		give_stone(peer_id, stone_id)
	if not worn_stone.is_empty():
		progress[peer_id]["stones"]["worn"] = worn_stone
	for pet_id: String in pets.get("LIST"):
		pets.call("learn", peer_id, pet_id)
	var needs: Variant = survival.call("status", peer_id)
	if needs is Dictionary:
		needs["technique"] = true
	power_bar[peer_id] = _default_power_bar(peer_id, peer_class)
	_sync_weapon_style(peer_id)


## Marca campanha, missões, marcos, territórios, cavernas e viagem rápida como concluídos.
func _complete_all_quests_world() -> void:
	boss_defeated = true
	if campaign != null:
		campaign.call("complete_all")
	if quests != null:
		quests.call("complete_all", day)
	if waystone != null:
		waystone.call("complete_all")
	if territories != null:
		territories.call("complete_all")
	if caves != null:
		caves.call("complete_all")
	if fast_travel != null:
		fast_travel.call("unlock_all")
	_done_objectives.clear()
	_dirty = true


## Chamado pelo comando /missoes: conclui todas as missões do mundo e libera tudo ao GM.
func unlock_all_quests(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	_complete_all_quests_world()
	_grant_all_quest_progress_for_peer(peer_id)
	if autosave:
		save_character(peer_id)
	_dirty = true


## Entrega peças de armadura/arma de recompensa de quest para todos os jogadores.
func grant_gear_all(items: Array) -> void:
	if not multiplayer.is_server():
		return
	var added_any := false
	for peer_id: int in _reward_peers():
		var owned: Array = (gear.get(peer_id, []) as Array).duplicate()
		var changed := false
		for item_v: Variant in items:
			var item_id := str(item_v)
			if GameData.RECIPES.has(item_id) and not owned.has(item_id):
				owned.append(item_id)
				changed = true
		if changed:
			gear[peer_id] = owned
			added_any = true
			if autosave:
				save_character(peer_id)
	if added_any:
		_dirty = true


## Entrega uma peça a um jogador e a veste se ele já usava a melhor que tinha.
func award_gear(peer: int, item: String) -> void:
	var slot := str(GameData.RECIPES[item].get("slot", ""))
	var wore_best := equipped_item(peer, slot) == _best_in_slot(peer, slot)
	var owned: Array = (gear.get(peer, []) as Array).duplicate()
	owned.append(item)
	gear[peer] = owned
	if wore_best and equipped_gear.has(peer):
		(equipped_gear[peer] as Dictionary).erase(slot)
	if autosave and _player_keys.has(peer):
		save_character(peer)
	_dirty = true


## Arma de recompensa: cada um do grupo recebe a da própria classe; repetida vira ouro.
func grant_class_weapon(choices: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	for peer: int in _reward_peers():
		var item := str(choices.get(player_class(peer), ""))
		var player := player_for_peer(peer)
		var at := player.global_position + Vector3(0, 2.4, 0) if player != null else Vector3.ZERO
		if GameData.RECIPES.has(item):
			take_weapon(peer, item, at)


## Pega uma arma ganha ou caída. Devolve false quando ela fica no chão (outra classe).
func take_weapon(peer: int, item: String, at: Vector3) -> bool:
	if not GameData.weapon_usable(item, player_class(peer)):
		_fx_text.rpc(at, "Arma de outra classe / Another class's weapon", "hurt")
		return false
	if owns_gear(peer, item):
		add_resource("gold", GameData.WEAPON_REPEAT_GOLD * int(GameData.RECIPES[item].get("tier", 1)), at)
		return true
	award_gear(peer, item)
	var label := str(GameData.RECIPES[item]["name"]).split(" / ")
	var player := player_for_peer(peer)
	tell("craft", "%s conseguiu: %s! / obtained: %s!" % [str(player.get("display_name")) if player != null else "", label[0], label[-1]])
	return true


## Sorteia a arma do bicho para alguém do grupo que ainda não a tenha.
func _weapon_drop(kind: String, level: int, fought: Array = []) -> void:
	var table: Dictionary = GameData.WEAPON_DROPS.get(kind, {})
	if table.is_empty() or _rpg_rng.randf() >= float(table["chance"]) * (1.0 + GameData.WEAPON_DROP_PER_LEVEL * (level - 1)):
		return
	var options: Array[String] = []
	for peer: int in (fought if NetworkManager.serving else _player_keys.keys()):
		var item := str(table.get(player_class(peer), ""))
		if not item.is_empty() and not owns_gear(peer, item):
			options.append(item)
	if not options.is_empty():
		loot.call("add_item", options[_rpg_rng.randi_range(0, options.size() - 1)], 1)


## Salva a progressão persistente de um personagem (user://characters/<nome>.save).
func save_character(peer_id: int) -> Error:
	if not multiplayer.is_server() or not _player_keys.has(peer_id):
		return ERR_UNAUTHORIZED
	if NetworkManager.serving and actor() != peer_id:
		var was := _actor
		_actor = peer_id
		var result := save_character(peer_id)
		_actor = was
		return result
	var info := NetworkManager.get_player_info(peer_id)
	var char_name := str(info.get("name", "")).strip_edges()
	if char_name.is_empty():
		return ERR_INVALID_PARAMETER
	var profile: Dictionary = info.get("character", {})
	var prog: Dictionary = progress.get(peer_id, {"xp": 0, "talents": {}, "attrs": {}})
	var needs: Dictionary = survival.call("status", peer_id)
	var was_formless := _formless
	_formless = true      # transformado ou não, salva a barra do Druida de pé
	var human_bar := equipped_powers(peer_id, str(profile.get("class", "guardian"))).duplicate()
	_formless = was_formless
	var payload := {
		"name": char_name,
		"class": str(profile.get("class", "guardian")),
		"race": str(profile.get("race", "human")),
		"appearance": (profile.get("appearance", {}) as Dictionary).duplicate(true),
		"level": level_of(peer_id),
		"progress": prog.duplicate(true),
		"gear": (gear.get(peer_id, []) as Array).duplicate(),
		"equipped_armor": armor_tier(peer_id),
		"equipped_gear": (equipped_gear.get(peer_id, {}) as Dictionary).duplicate(),
		"gear_upgrades": (gear_upgrades.get(peer_id, {}) as Dictionary).duplicate(),
		"gear_enchants": (gear_enchants.get(peer_id, {}) as Dictionary).duplicate(),
		"power_bar": human_bar,
		"survival": needs.duplicate(),
	}
	var account_name := str(profile.get("account", "")).strip_edges()
	if NetworkManager.serving:
		payload["personal"] = _personal_snapshot().duplicate(true)
	if peer_id == 1 or NetworkManager.serving:
		payload["stash"] = stash.duplicate()
		payload["stash_at"] = int(Time.get_unix_time_from_system())
	else:   # visitante: o estoque é o da sala; o dele, guardado na conta, fica como estava
		var own: Dictionary = AccountStore.get_character(account_name, str(payload["class"]), account_save_dir) \
				if not account_name.is_empty() else CharacterSave.load_character(char_name, character_save_dir)
		for key: String in ["stash", "stash_at"]:
			if own.has(key):
				payload[key] = own[key]
	if not account_name.is_empty():
		return AccountStore.save_character(account_name, payload, account_save_dir)
	return CharacterSave.save_character(payload, character_save_dir)


@rpc("any_peer", "call_local", "reliable")
func request_save_character() -> void:
	if not multiplayer.is_server() or not running:
		return
	var peer := maxi(multiplayer.get_remote_sender_id(), 1)
	var err := save_character(peer)
	if err == OK:
		tell("built", "Personagem salvo! / Character saved!")


## Ouro e materiais também ficam na conta: se o mundo salvo sumiu ou é mais velho, valem os da conta.
func _restore_account_stash(char_rec: Dictionary, world_rec: Dictionary) -> void:
	var saved: Variant = char_rec.get("stash")
	if not saved is Dictionary or int(char_rec.get("stash_at", 0)) < int(world_rec.get("saved_at", 0)):
		return
	for res: Variant in saved:
		if res is String and (saved[res] is int or saved[res] is float):
			stash[res] = maxi(int(saved[res]), 0)
	GameData.convert_retired(stash)
	_dirty = true


func _merge_character_save(world_rec: Dictionary, char_rec: Dictionary, class_id: String) -> Dictionary:
	var merged := world_rec.duplicate(true)
	# o personagem gravado por último manda: antes o mundo, mais velho, desfazia reforço, encanto e peça vestida
	if world_rec.has("saved_at") and int(char_rec.get("saved_at", 0)) >= int(world_rec["saved_at"]) and str(char_rec.get("class", class_id)) == class_id:
		for key: String in ["progress", "gear", "equipped_gear", "equipped_armor", "gear_upgrades", "gear_enchants", "power_bar", "survival"]:
			if char_rec.has(key):
				merged[key] = char_rec[key].duplicate(true) if (char_rec[key] is Dictionary or char_rec[key] is Array) else char_rec[key]
		return merged
	var world_prog: Dictionary = world_rec.get("progress", {}) if world_rec.get("progress") is Dictionary else {}
	var char_prog: Dictionary = char_rec.get("progress", {}) if char_rec.get("progress") is Dictionary else {}
	if int(char_prog.get("xp", 0)) >= int(world_prog.get("xp", 0)):
		merged["progress"] = char_prog.duplicate(true)
	if merged.get("progress") is Dictionary:      # o treino de nado nunca volta atrás
		merged["progress"]["swim"] = maxf(Swimming.clean(world_prog.get("swim")), Swimming.clean(char_prog.get("swim")))
		# o baú acompanha a mochila: aqui o mundo é o mais novo, então vale o baú dele
		if world_rec.has("saved_at") and world_prog.has("chest"):
			merged["progress"]["chest"] = (world_prog["chest"] as Dictionary).duplicate(true)
	var all_gear: Array = (world_rec.get("gear", []) as Array).duplicate()
	for item_v: Variant in char_rec.get("gear", []):
		if item_v is String and not all_gear.has(item_v):
			all_gear.append(item_v)
	merged["gear"] = all_gear
	if not merged.has("equipped_gear") and char_rec.get("equipped_gear") is Dictionary:
		merged["equipped_gear"] = (char_rec["equipped_gear"] as Dictionary).duplicate()
	if not merged.has("equipped_armor") and char_rec.has("equipped_armor"):
		merged["equipped_armor"] = int(char_rec["equipped_armor"])
	if not merged.has("survival") and char_rec.get("survival") is Dictionary:
		merged["survival"] = (char_rec["survival"] as Dictionary).duplicate()
	if not merged.has("power_bar") and char_rec.get("power_bar") is Array:
		merged["power_bar"] = (char_rec["power_bar"] as Array).duplicate()
	if not merged.has("gear_upgrades") and char_rec.get("gear_upgrades") is Dictionary:
		merged["gear_upgrades"] = (char_rec["gear_upgrades"] as Dictionary).duplicate()
	if not merged.has("gear_enchants") and char_rec.get("gear_enchants") is Dictionary:
		merged["gear_enchants"] = (char_rec["gear_enchants"] as Dictionary).duplicate()
	if str(char_rec.get("class", class_id)) != class_id and merged.get("progress") is Dictionary:
		(merged["progress"] as Dictionary)["talents"] = {}
	return merged


func _on_player_left(peer_id: int) -> void:
	if multiplayer.is_server():
		_actor = peer_id
		_farewell(peer_id)
		_actor = 0
		people.erase(peer_id)


func _farewell(peer_id: int) -> void:
	if multiplayer.is_server():
		_record_character(peer_id)
		if autosave:
			save_character(peer_id)
		_player_keys.erase(peer_id)
		gear.erase(peer_id)
		equipped_armor.erase(peer_id)
		equipped_gear.erase(peer_id)
		gear_upgrades.erase(peer_id)
		gear_enchants.erase(peer_id)
		power_bar.erase(peer_id)
		buffs.erase(peer_id)
		progress.erase(peer_id)
		_ambush.erase(peer_id)
		for slot: String in _technique_ready_at.keys():
			if slot.get_slice(":", 0) == str(peer_id):
				_technique_ready_at.erase(slot)
		_recent_evades.erase(peer_id)
		survival.call("remove_peer", peer_id)
		if minions != null:
			minions.call("clear_peer", peer_id)
		if structures.erase("campfire_%d" % peer_id):
			_apply_state_visuals()
		_dirty = true
		_autosave.call_deferred()


## A character is the computer id plus race and class: renaming keeps it, and
## picking another class starts a new one (the old one stays in the world).
## Two copies of the game on the same computer share an id; the second one falls
## back to the name-based key.
func _character_key(peer_id: int, info: Dictionary) -> String:
	var profile: Dictionary = info.get("character", {})
	var account := AccountStore.slug(str(profile.get("account", "")))
	if not account.is_empty():   # personagem de conta: só dele, nunca de outra conta no mesmo PC
		return JSON.stringify(["conta", account, profile.get("class")])
	var uid: String = NetworkManager.call("player_uid", peer_id)
	if not uid.is_empty():
		var key := JSON.stringify(["uid", uid, profile.get("race"), profile.get("class")])
		var taken := false
		for other: int in _player_keys:
			taken = taken or (other != peer_id and _player_keys[other] == key)
		if not taken:
			return key
	return _legacy_key(peer_id, info)


func _legacy_key(peer_id: int, info: Dictionary) -> String:
	var profile: Dictionary = info.get("character", {})
	return JSON.stringify(["host" if peer_id == 1 else "guest", str(info.get("name", "")).to_lower(), profile.get("race"), profile.get("class")])


## Worlds saved before computer ids keyed characters by name: move such a
## character over to the id the first time its player comes back.
func _adopt_legacy_character(key: String, peer_id: int, info: Dictionary) -> void:
	var legacy := _legacy_key(peer_id, info)
	if key != legacy and not _characters.has(key) and _characters.has(legacy) and not legacy in _player_keys.values():
		_characters[key] = _characters[legacy]
		_characters.erase(legacy)


func _record_character(peer_id: int) -> void:
	var player := player_for_peer(peer_id)
	if not _player_keys.has(peer_id) or player == null:
		return
	var resume_position := player.global_position
	if not player.call("is_alive"):
		resume_position = respawn_point(resume_position) + Vector3.UP * 0.1
	var needs: Dictionary = survival.call("status", peer_id)
	_characters[_player_keys[peer_id]] = {
		"gear": gear.get(peer_id, []).duplicate(),
		"equipped_armor": armor_tier(peer_id),
		"equipped_gear": (equipped_gear.get(peer_id, {}) as Dictionary).duplicate(),
		"gear_upgrades": (gear_upgrades.get(peer_id, {}) as Dictionary).duplicate(),
		"gear_enchants": (gear_enchants.get(peer_id, {}) as Dictionary).duplicate(),
		"power_bar": (power_bar.get(peer_id, []) as Array).duplicate(),
		"pos": resume_position,
		"saved_at": int(Time.get_unix_time_from_system()),
		"survival": needs.duplicate(),
		"progress": (progress.get(peer_id, {}) as Dictionary).duplicate(true),
	}


func saved_position(peer_id: int, fallback: Vector3) -> Vector3:
	var key: String = _player_keys.get(peer_id, "")
	var p: Variant = _characters.get(key, {}).get("pos", fallback)
	if p is Vector3 and p.is_finite() and CaveMaps.is_underground(p):
		p = CaveMaps.surface_proxy(p)
		p = CaveMaps.surface_exit(CaveMaps.cave_at(_characters[key]["pos"]))
	if p is Vector3 and p.is_finite() and GameData.in_world(Vector2(p.x, p.z), 1.0):
		var floor_y := WorldTerrain.height_at(p.x, p.z)
		return Vector3(p.x, clampf(maxf(p.y + 0.05, floor_y + 0.1), floor_y + 0.05, 32.0), p.z)
	return fallback


## Cada personagem tem seu próprio mundo salvo. Testes que apontam o save
## para fora de user:// ficam como estão.
func use_character_world(profile: Dictionary, char_name: String) -> void:
	if save_path.begins_with("user://"):
		save_path = AccountStore.world_path(str(profile.get("account", "")), str(profile.get("class", "")), char_name)


func has_saved_world() -> bool:
	return not WorldSave.read(save_path).is_empty()


func prepare_saved_world() -> bool:
	_pending_world = WorldSave.read(save_path)
	return not _pending_world.is_empty()


func cancel_saved_world() -> void:
	_pending_world = {}


func saved_host_info() -> Dictionary:
	return _pending_world.get("host", {})


func save_world() -> Error:
	if not running or not multiplayer.is_server():
		return ERR_UNAUTHORIZED
	var was := _actor
	for peer_id: int in _player_keys:
		_actor = peer_id
		_record_character(peer_id)
	_actor = was
	return WorldSave.write(save_path, {
		"version": WorldSave.VERSION, "day": day + (0 if phase == "day" else 1),
		"time": phase_time if phase == "day" else 0.0, "stash": stash, "collected": collected,
		"structures": {"hearth": structures["hearth"]}, "resources": _resource_states(),
		"wilds_depleted": _wilds_depleted_keys(),
		"hearth_hp": hearth_hp, "hearth_max": hearth_max, "boss_defeated": boss_defeated, "characters": _characters,
		"host": NetworkManager.get_player_info(1), "loot_bags": loot.call("snapshot"),
		"waystone": waystone.call("snapshot"), "campaign": campaign.call("snapshot"), "territories": territories.call("snapshot"), "caves": caves.call("snapshot"), "quests": quests.call("snapshot"), "fast_travel": fast_travel.call("snapshot"),
	})


func _restore_world(snapshot: Dictionary) -> void:
	stash.merge(snapshot["stash"], true)
	collected.merge(snapshot["collected"], true)
	GameData.convert_retired(stash)
	# Construções de mundos antigos ficam para trás; a fogueira da clareira volta com a mesma proporção de vida.
	var old_max := maxf(1.0, float(snapshot.get("hearth_max", hearth_max)))
	hearth_hp = hearth_max * clampf(float(snapshot.get("hearth_hp", old_max)) / old_max, 0.05, 1.0)
	boss_defeated = bool(snapshot.get("boss_defeated", false))
	_characters = snapshot["characters"]
	loot.call("restore", snapshot.get("loot_bags", []))
	waystone.call("restore", snapshot.get("waystone", {}))
	campaign.call("restore", snapshot.get("campaign", {}))
	territories.call("restore", snapshot.get("territories", {}))
	caves.call("restore", snapshot.get("caves", {}))
	quests.call("restore", snapshot.get("quests", {}))
	fast_travel.call("restore", snapshot.get("fast_travel", []))
	fast_travel.call("_sync", fast_travel.call("snapshot"))
	phase_time = clampf(float(snapshot.get("time", 0.0)), 0.0, phase_length - 0.1)
	_sync_resources(snapshot["resources"])
	_sync_wilds(snapshot.get("wilds_depleted", []))
	_apply_state_visuals()
	_dirty = true


func _resource_states(changed_only := false) -> Dictionary:
	var resources := {}
	if changed_only:
		resources["_changed_only"] = true
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		if changed_only and not node.depleted and node.hits_left == node.max_hits:
			continue
		resources[node.call("state_key")] = node.call("state")
	return resources


func _wilds_depleted_keys() -> Array:
	var wilds := get_tree().get_first_node_in_group("wilds")
	if wilds != null and wilds.has_method("depleted_keys"):
		return wilds.call("depleted_keys")
	return []


func nearby_resources(at: Vector3) -> Array:
	var center := _resource_cell(at)
	var nearby: Array = []
	for x in range(-1, 2):
		for z in range(-1, 2):
			nearby.append_array(_resource_cells.get(center + Vector2i(x, z), []))
	return nearby


func _resource_cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / RESOURCE_CELL_SIZE), floori(at.z / RESOURCE_CELL_SIZE))


# --- Clock ----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not running:
		return
	phase_time += delta
	_world_time += delta
	_tick_buffs(delta)
	if not multiplayer.is_server():
		return
	_tick_weapon_dots()
	_tick_rhythm()
	_tick_swim()
	_autosave_left -= delta
	if _autosave_left <= 0.0:
		_autosave_left = AUTOSAVE_EVERY
		_autosave()

	match phase:
		"day":
			if not expedition and day >= 2 and not _day_raid_done and phase_time > phase_length * 0.45:
				_day_raid_done = true
				_queue_spawn("wolf", 0.0, 1)
				_queue_spawn("wolf", 1.0, 1)
				tell("warning", "Lobos rondam o acampamento! / Wolves are prowling!")
			if phase_time >= phase_length:
				_enter_phase("dusk")
		"dusk":
			if phase_time >= phase_length:
				_enter_phase("night")
		"night":
			if phase_time >= phase_length:
				_enter_phase("dawn")
		"dawn":
			if phase_time >= phase_length:
				day += 1
				_enter_phase("day")

	_process_spawns()
	_drain_wild_spawn_queue()
	if expedition:
		_wild_timer -= delta
		if _wild_timer <= 0.0:
			_wild_timer = 1.0
			_process_wildlife(true)
			territories.call("process_camps", self, true)
	_process_flying(delta)
	_process_pending_hits()
	_process_traps()
	_process_groves(delta)
	_process_frost_fields()
	if not NetworkManager.serving:
		_goals_timer -= delta
		if _dirty or _goals_timer <= 0.0:
			_goals_timer = 0.2
			_check_objectives()
	else:
		_goals_timer -= delta
		if _goals_timer <= 0.0:
			_goals_timer = 0.5
			for peer: int in _player_keys:
				_actor = peer
				_check_objectives()
			_actor = 0

	_clock_timer -= delta
	if _clock_timer <= 0.0:
		_clock_timer = 1.0
		_sync_clock.rpc(phase, phase_time, phase_length, day)
	_sync_timer -= delta
	if _dirty and _sync_timer <= 0.0:
		_dirty = false
		_sync_timer = 0.15
		_send_state()


func _enter_phase(next: String) -> void:
	phase = next
	phase_time = 0.0
	match next:
		"day":
			phase_length = first_day_length if day == 1 else day_length
			if expedition:
				phase_length *= 2.0
			collected = {"wood": 0, "stone": 0, "essence": 0}
			if not expedition:
				boss_defeated = false
			_day_raid_done = false
			_night_packs.clear()
			# Só os bandos noturnos recomeçam: o que foi limpo de dia segue o próprio tempo.
			for i: int in _wild_spawned.keys():
				if bool(GameData.WILD_ENCOUNTERS[i]["at_night"]):
					_wild_spawned.erase(i)
			_done_objectives.clear()
			for mine: Dictionary in people.values():
				mine["bag"]["done"] = {}
				mine["bag"]["collected"] = {}
			for node in get_tree().get_nodes_in_group("resource_nodes"):
				node.call("regrow")
			var wilds := get_tree().get_first_node_in_group("wilds")
			if wilds != null and wilds.has_method("regrow_all"):
				wilds.call("regrow_all")
			daily_omen = RpgRandom.roll_daily_omen(_rpg_rng, day)
			var plan := GameData.day_plan(day)
			var omen_title := str(daily_omen.get("name", "")).split(" / ")[0]
			var day_msg := str(plan["title"]) if day <= 1 else ("%s · %s" % [str(plan["title"]).split(" / ")[0], omen_title])
			tell("day", day_msg)
		"dusk":
			phase_length = dusk_length
			var raiding := not expedition or not raid_target.is_empty()
			_rpc_rifts.rpc(raiding)
			tell("dusk", "As fendas se abrem... / The rifts open..." if raiding else "O sol está baixando / The sun is setting")
		"night":
			phase_length = night_length if expedition else night_length + night_growth * (day - 1)
			var raiding := not expedition or not raid_target.is_empty()
			if raiding:
				_build_wave()
			tell("night", "As criaturas atacam a fogueira da clareira! / Creatures attack the clearing fire!" if raiding else "Anoiteceu: há mais criaturas e elas estão agressivas / Night falls: more creatures, and fiercer")
		"dawn":
			phase_length = dawn_length
			raid_target = ""
			_spawn_queue.clear()
			_wild_spawn_queue.clear()
			for row: Dictionary in _wild_spawned.values():
				row["pending"] = 0      # quem estava na fila não nasce mais: sem isto o bando contava como vivo para sempre
			# O amanhecer leva os bichos da noite. Bando de dia perto de um jogador fica (antes
			# sumia e a região passava o dia vazia); o que está longe volta na próxima visita.
			var day_packs: Array = []
			for i: int in _wild_spawned.keys():
				if not _wild_alive(i):
					continue
				if not _wild_occupied(WorldTerrain.snap(GameData.WILD_ENCOUNTERS[i]["pos"])):
					_wild_spawned.erase(i)
				elif not bool(GameData.WILD_ENCOUNTERS[i]["at_night"]):
					for node: Variant in _wild_spawned[i]["nodes"]:
						if is_instance_valid(node) and not (node as Node).has_meta("night_extra"):
							day_packs.append(node)
			# Guardas de acampamento ficam: sumir com eles contava como território conquistado.
			var camp_guards: Array = []
			for camp: Array in (territories.get("_alive") as Dictionary).values():
				camp_guards.append_array(camp)
			for enemy in _enemies_root.get_children():
				if enemy.get("encounter") == "waystone" or enemy in camp_guards or enemy in day_packs:
					continue
				_fx_burst.rpc((enemy as Node3D).global_position + Vector3(0, 0.6, 0), Color(1.0, 0.85, 0.5), 16, 3.0)
				enemy.queue_free()
			_rpc_rifts.rpc(false)
			tell("dawn", "Amanheceu! Vocês sobreviveram à noite %d. / Dawn! You survived night %d." % [day, day])
			grant_xp(Talents.DAWN_XP)
			_autosave()
	_dirty = true
	_sync_clock.rpc(phase, phase_time, phase_length, day)


## Seconds left in the current phase (all peers).
func time_left() -> float:
	return maxf(phase_length - phase_time, 0.0)


## 0..1 position in the full 24 h cycle, for lighting. 0.25 sunrise, 0.75 sunset.
func cycle() -> float:
	var t := clampf(phase_time / maxf(phase_length, 0.01), 0.0, 1.0)
	match phase:
		"day":
			return lerpf(0.27, 0.70, t)
		"dusk":
			return lerpf(0.70, 0.80, t)
		"night":
			return lerpf(0.80, 1.18, t)
		"dawn":
			return lerpf(1.18, 1.27, t)
	return 0.45


func is_running() -> bool:
	return running


func can_call_night() -> bool:
	return not expedition and running and phase == "day" and time_left() > 20.0 and _day_tasks_done()


func can_start_raid() -> bool:
	return expedition and running and phase == "day" and time_left() > 20.0


func _day_tasks_done() -> bool:
	for objective: Dictionary in evaluate_objectives():
		if objective["type"] in ["survive", "boss"]:
			continue
		if not objective["done"]:
			return false
	return true


# --- Waves --------------------------------------------------------------------------

func _build_wave() -> void:
	var plan := GameData.day_plan(day)
	var wave: Dictionary = plan["wave"]
	if expedition:
		wave = {"wolf": 3, "goblin": 2, "spider": 1, "slime": 2}
		for peer_id: int in gear:
			if armor_tier(peer_id) >= 2:
				wave["troll"] = 1
				break
	var players := 1 if NetworkManager.serving else maxi(get_tree().get_nodes_in_group("players").size(), 1)
	var scale := 0.75 + 0.25 * players
	var spread_time := phase_length * wave_spread
	var entries: Array = []
	for kind: String in wave:
		var count := int(wave[kind]) if kind == "troll" else maxi(int(round(int(wave[kind]) * scale)), 1)
		for i in count:
			entries.append(kind)
	entries.shuffle()
	for i in entries.size():
		var kind: String = entries[i]
		var at := spread_time * (float(i) / maxf(entries.size(), 1.0))
		if kind == "troll":
			at = phase_length * 0.25
		_queue_spawn(kind, at, i % _rifts.size())


func _queue_spawn(kind: String, delay: float, rift_index: int) -> void:
	_spawn_queue.append({"kind": kind, "time": phase_time + delay, "rift": rift_index})


func _process_spawns() -> void:
	var remaining: Array = []
	for entry: Dictionary in _spawn_queue:
		if phase_time >= float(entry["time"]):
			var rift: Node3D = _rifts[int(entry["rift"]) % _rifts.size()]
			var jitter := Vector3(randf_range(-0.8, 0.8), 0.05, randf_range(-0.8, 0.8))
			_spawn_creature(entry["kind"], rift.global_position + jitter, raid_target)
			if entry["kind"] == "troll":
				tell("boss", "O TROLL DAS FENDAS EMERGIU! / THE RIFT TROLL HAS EMERGED!")
		else:
			remaining.append(entry)
	_spawn_queue = remaining


## Há algum jogador (mesmo caído) na região de um bando selvagem?
func _wild_occupied(center: Vector3) -> bool:
	for player: Node3D in get_tree().get_nodes_in_group("players"):
		if player.global_position.distance_to(center) < GameData.WILD_ACTIVATION_RADIUS:
			return true
	return false


func queue_wild_spawn(kind: String, pos: Vector3, level := 0, bucket: Array = [], night_extra := false, on_spawned: Callable = Callable()) -> void:
	_wild_spawn_queue.append({
		"kind": kind, "pos": pos, "level": level, "bucket": bucket,
		"night_extra": night_extra, "on_spawned": on_spawned,
	})


func _drain_wild_spawn_queue() -> void:
	if _wild_spawn_queue.is_empty():
		return
	var job: Dictionary = _wild_spawn_queue.pop_front()
	var spawned := _spawn_creature(str(job["kind"]), job["pos"] as Vector3, "", "", int(job["level"]))
	if bool(job["night_extra"]):
		spawned.set_meta("night_extra", true)
	var bucket: Array = job["bucket"]
	bucket.append(spawned)
	var cb: Callable = job["on_spawned"]
	if cb.is_valid():
		cb.call()


func _wild_alive(index: int) -> bool:
	var row: Dictionary = _wild_spawned[index]
	if int(row.get("pending", 0)) > 0:
		return true
	return (row["nodes"] as Array).any(func(n: Variant) -> bool: return is_instance_valid(n) and n.call("is_alive"))


func _process_wildlife(staggered := false) -> void:
	var players := get_tree().get_nodes_in_group("players")
	var now := _world_time
	for i in GameData.WILD_ENCOUNTERS.size():
		if creator.call("is_quiet", i):      # tirado pelo Modo Criador
			continue
		var encounter: Dictionary = GameData.WILD_ENCOUNTERS[i]
		var kind := str(encounter["kind"])
		var boss: bool = GameData.ENEMIES.get(kind, {}).get("boss", false)
		var respawn_time := GameData.respawn_time(kind)
		var pos: Vector3 = WorldTerrain.snap(encounter["pos"])
		# A contagem corre desde a morte do último do bando, com ou sem gente na região.
		if _wild_spawned.has(i) and _wild_alive(i):
			_wild_spawned[i]["back"] = now + respawn_time
		if (encounter["at_night"] and phase != "night") or phase == "dawn":
			continue
		if encounter.has("after") and not _wild_spawned.has(i) and not _story_reached(encounter["after"], pos):
			continue
		var nearest := INF
		for player: Node3D in players:
			if player.call("is_alive"):
				nearest = minf(nearest, player.global_position.distance_to(pos))
		if phase == "night" and _wild_spawned.has(i) and not _night_packs.has(i) and _wild_alive(i) \
				and nearest > GameData.NIGHT_EXTRA_CLEARANCE and nearest < GameData.WILD_ACTIVATION_RADIUS:
			_night_packs[i] = true
			var row: Dictionary = _wild_spawned[i]
			for n in _night_extra(encounter):
				var ring := Vector3(2.6, 0, 0).rotated(Vector3.UP, TAU * (n + 0.5) / 3.0)
				if staggered:
					row["pending"] = int(row.get("pending", 0)) + 1
					queue_wild_spawn(kind, WorldTerrain.snap(pos + ring), 0, row["nodes"] as Array, true, func() -> void:
						row["pending"] = maxi(0, int(row.get("pending", 0)) - 1))
				else:
					var extra := _spawn_creature(kind, WorldTerrain.snap(pos + ring))
					extra.set_meta("night_extra", true)
					(row["nodes"] as Array).append(extra)
		var back_again := _wild_spawned.has(i)
		if back_again and (encounter["at_night"] or _wild_alive(i) or now < float(_wild_spawned[i]["back"])):
			continue
		# O dragão acorda de longe: ele sai para voar e passa por cima do mapa.
		if nearest >= (GameData.LAIR_ACTIVATION_RADIUS if GameData.ENEMIES.get(kind, {}).get("lair", false) else GameData.WILD_ACTIVATION_RADIUS):
			_wild_spawned.erase(i)      # tempo cumprido e ninguém aqui: nasce inteiro na próxima visita
			continue
		if back_again:
			# Com gente na região ele volta a alguns passos de distância; sem espaço, espera abrirem.
			var spot_now := _respawn_spot(pos, boss)
			if not spot_now.is_finite():
				if boss and not _wild_spawned[i].has("warned"):
					_wild_spawned[i]["warned"] = true
					_tell_near(pos, "warning", "%s está voltando: abra espaço no covil / %s is coming back: clear the lair" % _boss_names(kind))
				continue
			if boss:
				_tell_near(pos, "boss", "%s voltou! / %s is back!" % _boss_names(kind))
			pos = spot_now
			_fx_burst.rpc(pos + Vector3(0, 0.6, 0), Color(0.86, 0.84, 0.76), 14, 2.4)
			_wild_spawned.erase(i)
		var count := 1
		if not bool(encounter.get("solo", false)) and not encounter["at_night"]:
			count = int(GameData.WILD_DAY_CROWD.get(kind, 2 if kind in GameData.WILD_PACK_KINDS else 1))
		var nodes: Array = []
		var entry := {"nodes": nodes, "back": now + respawn_time, "pending": 0}
		_wild_spawned[i] = entry
		for n in count:
			var at := pos + Vector3(1.6 * n, 0, 0.9 * n)
			var spot := WorldTerrain.snap(at) if n > 0 else pos
			if staggered:
				entry["pending"] = int(entry["pending"]) + 1
				queue_wild_spawn(kind, spot, 0, nodes, false, func() -> void:
					entry["pending"] = maxi(0, int(entry["pending"]) - 1))
			else:
				nodes.append(_spawn_creature(kind, spot))
	var empty: Array = _wild_spawned.keys().filter(func(i: int) -> bool: return not _wild_alive(i))
	empty.sort()
	if empty != resting:
		resting = empty
		_dirty = true


## Onde o bando renasce: no próprio lugar se ninguém está em cima; senão, num ponto livre em volta
## (seco, sem ladeira nem pedra). Chefe só volta ao covil. INF = agora não cabe.
func _respawn_spot(pos: Vector3, boss: bool) -> Vector3:
	var gap := GameData.RESPAWN_BOSS_CLEARANCE if boss else GameData.RESPAWN_CLEARANCE
	if _clear_of_players(pos, gap):
		return pos
	if boss:
		return Vector3.INF
	var space := get_viewport().find_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var body := SphereShape3D.new()
	body.radius = 1.1
	query.shape = body
	query.collision_mask = 1
	var turn := randf() * TAU
	for away: float in [16.0, 22.0]:
		for n in 10:
			var at := WorldTerrain.snap(pos + Vector3(away, 0, 0).rotated(Vector3.UP, turn + TAU * n / 10.0))
			if absf(at.y - pos.y) > 4.0 or WorldTerrain.is_deep_water(at) or WorldTerrain.slope_deg(at.x, at.z) > 24.0 or not _clear_of_players(at, gap):
				continue
			query.transform = Transform3D(Basis(), at + Vector3(0, 2.0, 0))
			if space.intersect_shape(query, 1).is_empty():
				return at
	return Vector3.INF


func _clear_of_players(at: Vector3, gap: float) -> bool:
	for player: Node3D in get_tree().get_nodes_in_group("players"):
		if player.global_position.distance_to(at) < gap:
			return false
	return true


## Aviso só para quem está na região.
func _tell_near(at: Vector3, kind: String, text: String) -> void:
	for player: Node3D in get_tree().get_nodes_in_group("players"):
		var peer := int(player.call("peer_id"))
		if player.global_position.distance_to(at) < GameData.WILD_ACTIVATION_RADIUS * 1.5 and (peer == multiplayer.get_unique_id() or peer in multiplayer.get_peers()):
			_rpc_event.rpc_id(peer, kind, text)


func _boss_names(kind: String) -> Array:
	var names := str(GameData.ENEMIES[kind]["name"]).split(" / ")
	return [names[0], names[-1]]


## Quantos bichos a mais este encontro ganha à noite.
func _night_extra(encounter: Dictionary) -> int:
	var kind := str(encounter["kind"])
	if bool(encounter.get("solo", false)) or GameData.ENEMIES.get(kind, {}).get("boss", false):
		return 0
	if not bool(encounter["at_night"]) and GameData.WILD_DAY_CROWD.has(kind):
		return 0
	return GameData.NIGHT_EXTRA_PACK if kind in GameData.WILD_PACK_KINDS else GameData.NIGHT_EXTRA_LONE


func spawn_waystone_guardian(pos: Vector3) -> Node3D:
	return _spawn_creature("waystone_sentinel", pos, "", "waystone")


func _spawn_creature(kind: String, pos: Vector3, target := "", encounter := "", level := 0) -> Node3D:
	if WorldTerrain.is_deep_water(pos):
		pos = WorldTerrain.nearest_dry_position(pos)
	_enemy_counter += 1
	return _enemy_spawner.spawn({"kind": kind, "pos": pos, "id": _enemy_counter, "target": target,
			"encounter": encounter, "level": level if level > 0 else enemy_level(kind, pos, encounter)}) as Node3D


## Nível do monstro pela distância da fogueira; chefes e a guardiã ficam como foram
## feitos. Criaturas das fendas seguem o nível do grupo, até o teto da região.
func enemy_level(kind: String, pos: Vector3, encounter: String) -> int:
	var away := Vector2(pos.x - GameData.VILLAGE_CENTER.x, pos.z - GameData.VILLAGE_CENTER.z).length()
	# O golem das runas acompanha o nível da região onde acorda (vida e dano sobem juntos).
	if kind == "waystone_sentinel":
		return GameData.region_level(away)
	if GameData.ENEMIES.get(kind, {}).has("fixed_level"):
		return int(GameData.ENEMIES[kind]["fixed_level"])
	if encounter == "waystone" or GameData.ENEMIES.get(kind, {}).get("boss", false):
		return 1
	if GameData.SnowMap.holds(pos.z):
		return GameData.SnowMap.level_at(pos)
	var level := GameData.region_level(away)
	for rift: Vector3 in GameData.RIFTS:
		if pos.distance_to(rift) < 4.0 and not progress.is_empty():
			var total := 0
			for peer_id: int in progress:
				total += level_of(peer_id)
			return mini(maxi(roundi(float(total) / progress.size()), 1), level)
	return level


func _spawn_enemy(data: Variant) -> Node:
	var payload: Dictionary = data
	var enemy := ENEMY_SCENE.instantiate()
	enemy.name = "E%d" % int(payload.get("id", 0))
	enemy.set("kind", str(payload.get("kind", "wolf")))
	enemy.position = payload.get("pos", Vector3.ZERO)
	enemy.set("roam_origin", enemy.position)
	enemy.set("raid_target", str(payload.get("target", "")))
	enemy.set("encounter", str(payload.get("encounter", "")))
	enemy.set("level", int(payload.get("level", 1)))
	return enemy


func enemy_killed(enemy: Node3D) -> void:
	var kind: String = enemy.get("kind")
	var data: Dictionary = GameData.ENEMIES.get(kind, {})
	_ember_death(enemy)
	passives.enemy_fell(enemy)
	var essence := int(data.get("essence", 1))
	var credited: Array[int] = []
	if NetworkManager.serving:
		credited = enemy.call("credited")
		var hitter: Variant = enemy.get_meta("last_hitter", null) if enemy.has_meta("last_hitter") else null
		if is_instance_valid(hitter) and people.has(int((hitter as Node).call("peer_id"))) and not int((hitter as Node).call("peer_id")) in credited:
			credited.append(int((hitter as Node).call("peer_id")))
		Masteries.on_kill(self, kind, enemy.global_position, credited)
		for peer: int in credited:
			_actor = peer
			quests.call("on_kill", kind, enemy.global_position)
		_actor = 0
	else:
		quests.call("on_kill", kind, enemy.global_position)
	var is_boss: bool = data.get("boss", false)
	var blow_val: Variant = enemy.get("_last_blow_dir")
	var blow_dir: Vector3 = blow_val if blow_val is Vector3 else Vector3.ZERO
	_fx_enemy_death.rpc(enemy.name, blow_dir, is_boss)
	# O golem das runas desmorona em pedras (enemy_corpse.gd): poeira âmbar, não a nuvem roxa.
	var death_fx := "sentinel_rupture" if kind == "waystone_sentinel" else ("boss_death" if is_boss else "enemy_death")
	_fx_pixel.rpc(enemy.global_position + Vector3(0, 0.75, 0), death_fx)
	var kill_xp := int(data.get("xp", roundi(float(data.get("health", 60.0)) / 6.0)))
	var kill_level := int(enemy.get("level") if enemy.get("level") != null else 1)
	if NetworkManager.serving:
		kill_xp = roundi(kill_xp * (1.0 + GameData.PARTY_XP * (int(enemy.get("power")) - 1)))
		for peer: int in credited:
			_actor = peer
			_grant_kill_xp(kill_xp, kill_level)
		_actor = 0
	else:
		_grant_kill_xp(kill_xp, kill_level)
	if enemy.get("encounter") == "waystone":
		for peer: int in (credited if NetworkManager.serving else [0]):
			_actor = peer
			loot.call("begin")
			loot.call("add", "gold", 12)
			loot.call("add", "iron", 2)
			loot.call("add", "ancient_core", 1)
			_weapon_drop(kind, int(enemy.get("level")), [peer])
			loot.call("end", enemy.global_position, true)
		_actor = 0
		waystone.call("guardian_fallen", enemy)
		return
	# The class that landed the last blow adds its own reward (GameData.CLASS_PERKS).
	var killer: Variant = enemy.get_meta("last_hitter", null) if enemy.has_meta("last_hitter") else null
	var killer_perks: Dictionary = GameData.class_perks(str((killer as Node).get("class_id"))) if is_instance_valid(killer) else {}
	essence += int(killer_perks.get("kill_essence", 0)) + int(daily_omen.get("essence_bonus", 0))
	# No mundo online cada um que lutou tem o seu sorteio e a sua sacolinha, inteira, em grupo ou não.
	for peer: int in (credited if NetworkManager.serving else [0]):
		_actor = peer
		var struck := peer == 0 or (is_instance_valid(killer) and int((killer as Node).call("peer_id")) == peer)
		loot.call("begin")
		roll_bag(kind, int(enemy.get("level")), essence if struck else essence - int(killer_perks.get("kill_essence", 0)), killer_perks if struck else {})
		_weapon_drop(kind, int(enemy.get("level")), [peer])
		loot.call("end", enemy.global_position, is_boss)
	_actor = 0
	_last_words(kind, credited if NetworkManager.serving else [0])
	if data.has("cave") and enemy.get("encounter") != "gm":   # o chamado por comando não abre o baú
		caves.call("guardian_fallen", str(data["cave"]))
	elif kind == "red_dragon":
		tell("victory", "O Dragão Vermelho caiu! / Volte ao castelo e conte ao Rei Aldemar.")
	elif kind == "frost_dragon":
		tell("victory", "O Dragão de Gelo caiu! / Conte a Torvak, na Vila Galhada.")
	elif kind == "dune_devourer":
		_tell_near(enemy.global_position,"victory","O Devorador das Areias caiu! / The Sand Devourer has fallen!")
	elif kind == "frost_yeti":
		var wait := roundi(GameData.respawn_time(kind) / 60.0)
		tell("victory", "O Yeti caiu! Outro volta ao covil em %d min / The Yeti has fallen! Another returns in %d min" % [wait, wait])
	elif data.get("boss", false):
		for peer: int in (credited if NetworkManager.serving else [0]):
			_actor = peer
			boss_defeated = true
		_actor = 0
		tell("victory", "O Troll das Fendas caiu! / The Rift Troll has fallen!")
		_dirty = true


## O que um bicho comum ou chefe solta, já com o teto de GameData.DROP_MAX.
func roll_bag(kind: String, level: int, essence: int, killer_perks := {}) -> void:
	var data: Dictionary = GameData.ENEMIES.get(kind, {})
	var base_gold := float(data.get("gold", float(data.get("health", 60.0)) / 14.0)) * GameData.KILL_GOLD_SHARE
	base_gold *= 1.0 + GameData.GOLD_PER_LEVEL * (level - 1)
	loot.call("add", "gold", maxi(1, roundi(base_gold * _rpg_rng.randf_range(0.8, 1.2))))
	loot.call("add", "essence", essence + int(group_stat("essence_bonus")))
	if kind in ["wolf", "frost_wolf"]:
		loot.call("add", "hide", 1 + int(group_stat("hide_bonus")) + int(killer_perks.get("kill_hide", 0)))
		if _rpg_rng.randf() < 0.5:
			loot.call("add", "meat", 1)
	elif kind == "boar":
		loot.call("add", "hide", 1 + int(group_stat("hide_bonus")))
		loot.call("add", "meat", 1 + int(_rpg_rng.randf() < 0.5))
	elif kind in ["tiger", "frost_sabertooth", "frost_walrus", "frost_yeti", "frost_bear"]:
		loot.call("add", "hide", 2 + int(group_stat("hide_bonus")))
		loot.call("add", "meat", 1)
	_creature_drops(kind)
	var boss: bool = data.get("boss", false) or data.has("cave")
	if boss or _rpg_rng.randf() < 0.5:   # sorteio extra (material ou poção)
		var bonus_drop := RpgRandom.roll_enemy_loot(_rpg_rng, kind)
		if bonus_drop.has("resource"):
			loot.call("add", str(bonus_drop["resource"]), int(bonus_drop["amount"]))
		elif bonus_drop.has("item"):
			loot.call("add_item", str(bonus_drop["item"]), int(bonus_drop["amount"]))
	loot.call("trim", GameData.DROP_MAX, boss)


## Monstro de nível alto rende mais; 3 níveis abaixo de você, rende metade.
func _grant_kill_xp(base: int, level: int) -> void:
	var total := roundi(base * (1.0 + GameData.ENEMY_XP_PER_LEVEL * (level - 1)))
	var lowest := 99
	for peer_id: int in _reward_peers():
		lowest = mini(lowest, level_of(peer_id))
	grant_xp(total / 2 if lowest != 99 and lowest - level >= 3 else total)


## Body parts for potions: goblins leave ears (always) and fangs (often),
## spiders sometimes carry troll goo from the rifts, the troll a whole pot;
## skeleton mages crumble to bone dust, often leave a soul ember and rarely a
## page of their grimoire; slimes leave gel and, rarely, their core.
func _creature_drops(kind: String) -> void:
	match kind:
		"sun_scarab":
			_main_drop("copper")
		"dune_scorpion":
			_main_drop("venom_gland")
		"azhar_warden":
			_main_drop("iron")
		"sun_mummy":
			_main_drop("bone_dust")
			if _rpg_rng.randf() < .24:
				loot.call("add","soul_ember",1)
		"glass_basilisk":
			_main_drop("crystal")
		"bone_vulture":
			_main_drop("bone_dust")
		"mirage_djinn":
			_main_drop("soul_ember")
		"dune_devourer":
			loot.call("add","ancient_core",1)
			loot.call("add","crystal",3)
		"wolf", "frost_wolf":
			if _rpg_rng.randf() < 0.09:
				loot.call("add", "alpha_fang", 1)
		"goblin":
			_main_drop("goblin_ear")
			if _rpg_rng.randf() < 0.36:
				loot.call("add", "goblin_fang", 1)
			if _rpg_rng.randf() < 0.11:
				loot.call("add", "stolen_supplies", 1)
			if _rpg_rng.randf() < 0.08:
				loot.call("add", "goblin_badge", 1)
		"goblin_dark":
			_main_drop("goblin_ear")
			if _rpg_rng.randf() < 0.48:
				loot.call("add", "goblin_fang", 1)
			if _rpg_rng.randf() < 0.21:
				loot.call("add", "stolen_supplies", 1)
			if _rpg_rng.randf() < 0.13:
				loot.call("add", "brute_totem", 1)
		"spider":
			_main_drop("spider_silk")
			if _rpg_rng.randf() < 0.27:
				loot.call("add", "venom_gland", 1)
			if _rpg_rng.randf() < 0.13:
				loot.call("add", "venom_fang", 1)
		"slime", "frost_slime":
			_main_drop("slime_gel")
			if _rpg_rng.randf() < 0.10:
				loot.call("add", "slime_core", 1)
		"echo_guard":
			_main_drop("iron")
			if _rpg_rng.randf() < 0.25:
				loot.call("add", "soul_ember", 1)
		"frost_guard":
			_main_drop("iron")
			if _rpg_rng.randf() < 0.30:
				loot.call("add", "bone_dust", 1)
		"frost_commander":
			loot.call("add", "iron", 5)
			loot.call("add", "bone_dust", 4)
			loot.call("add", "crystal", 3)
			if _rpg_rng.randf() < 0.4:
				loot.call("add", "rift_shard", 1)
		"skeleton_mage", "frost_chaplain":
			_main_drop("bone_dust")
			if _rpg_rng.randf() < 0.27:
				loot.call("add", "soul_ember", 1)
			if _rpg_rng.randf() < 0.12:
				loot.call("add", "cursed_page", 1)
			if _rpg_rng.randf() < 0.09:
				loot.call("add", "crypt_seal", 1)
		"mecawolf":
			_main_drop("brass_gear")
			if _rpg_rng.randf() < 0.15:
				loot.call("add", "energy_condenser", 1)
		"zoifly":
			_main_drop("bat_wing")
			if _rpg_rng.randf() < 0.17:
				loot.call("add", "eyeball_lens", 1)
		"scorpion_fox":
			_main_drop("molten_stinger")
			if _rpg_rng.randf() < 0.17:
				loot.call("add", "obsidian_scale", 1)
		"marsh_toad":
			_main_drop("bog_hide")
			if _rpg_rng.randf() < 0.42:
				loot.call("add", "meat", 1)
			if _rpg_rng.randf() < 0.17:
				loot.call("add", "marsh_amber", 1)
		"crystal_golem", "frost_elemental", "cave_warden":
			_main_drop("stone")
			if _rpg_rng.randf() < 0.39:
				loot.call("add", "crystal", 1)
			if _rpg_rng.randf() < 0.14:
				loot.call("add", "runic_geode", 1)
			if kind == "cave_warden":
				loot.call("add", "living_ice", 2)
			elif kind == "frost_elemental" and _rpg_rng.randf() < 0.45:
				loot.call("add", "living_ice", 1)
		"rift_wraith":
			if _rpg_rng.randf() < 0.45:
				loot.call("add", "soul_ember", 1)
			if _rpg_rng.randf() < 0.24:
				loot.call("add", "rift_shard", 1)
		"frost_owl":
			_main_drop("fiber")
			if _rpg_rng.randf() < 0.17:
				loot.call("add", "crystal", 1)
		"frost_walrus":
			_main_drop("leather")
			if _rpg_rng.randf() < 0.45:
				loot.call("add", "walrus_ivory", 1)
		"frost_bear":
			_main_drop("leather")
			if _rpg_rng.randf() < 0.25:
				loot.call("add", "crystal", 1)
		"frost_yeti":
			loot.call("add", "yeti_hide", 2)
			loot.call("add", "yeti_tusk", 1)
			loot.call("add", "living_ice", 2)
		"hood_raider":
			_main_drop("leather")
			if _rpg_rng.randf() < 0.24:
				loot.call("add", "stolen_supplies", 1)
			if _rpg_rng.randf() < 0.12:
				loot.call("add", "goblin_badge", 1)
		"waystone_sentinel":
			loot.call("add", "iron", 2)
			if _rpg_rng.randf() < 0.6:
				loot.call("add", "ancient_core", 1)
		"cave_troll":
			loot.call("add", "iron", 5)
			loot.call("add", "troll_goo", 4)
			loot.call("add", "troll_tusk", 1)
			loot.call("add", "troll_hide", 2)   # o Yeti dava; agora ele larga a pele dele mesmo
			if str(caves.call("status", "ferro")) == "held" or _rpg_rng.randf() < 0.45:
				loot.call("add", "miner_hammer", 1)
			if _rpg_rng.randf() < 0.3:
				loot.call("add", "troll_skull", 1)
		"cave_queen":
			loot.call("add", "spider_silk", 5)
			loot.call("add", "venom_gland", 3)
			if str(caves.call("status", "brejo")) == "held" or _rpg_rng.randf() < 0.45:
				loot.call("add", "queen_chitin", 1)
			if _rpg_rng.randf() < 0.5:
				loot.call("add", "venom_fang", 1)
		"cave_lich":
			loot.call("add", "bone_dust", 5)
			loot.call("add", "soul_ember", 2)
			loot.call("add", "cursed_page", 1)
			if str(caves.call("status", "cripta")) == "held" or _rpg_rng.randf() < 0.45:
				loot.call("add", "lich_phylactery", 1)
			if _rpg_rng.randf() < 0.6:
				loot.call("add", "crypt_seal", 1)
		"troll":
			loot.call("add", "troll_goo", 8)
			loot.call("add", "troll_tusk", 2)
			loot.call("add", "troll_hide", 2)
			if not boss_defeated or _rpg_rng.randf() < 0.55:
				loot.call("add", "troll_skull", 1)
			if _rpg_rng.randf() < 0.4:
				loot.call("add", "rift_shard", 1)
		"red_dragon", "frost_dragon":
			loot.call("add", "dragon_scale", 6 + _rpg_rng.randi_range(0, 2))
			loot.call("add", "dragon_fang", 2)
			loot.call("add", "dragon_heart", 1)
			if _rpg_rng.randf() < 0.5:
				loot.call("add", "obsidian_scale", 1)


func _main_drop(res: String) -> void:
	if _rpg_rng.randf() < GameData.DROP_MAIN:
		loot.call("add", res, 1)


func bag_slots() -> int:
	return GameData.BAG_BASE + GameData.BAG_STEP * int(stash.get("bag_upgrades", 0))


func bag_used() -> int:
	var used := 0
	for res: String in GameData.RESOURCES:
		if not res in GameData.BAG_FREE and int(stash.get(res, 0)) > 0:
			used += 1
	return used


## Preço da próxima expansão, ou 0 quando a mochila já está no máximo.
func bag_price() -> int:
	var bought := int(stash.get("bag_upgrades", 0))
	return int(GameData.BAG_PRICES[bought]) if bought < GameData.BAG_PRICES.size() else 0


@rpc("any_peer", "call_local", "reliable")
func request_expand_bag() -> void:
	if not multiplayer.is_server() or not running:
		return
	var price := bag_price()
	if price <= 0 or int(stash.get("gold", 0)) < price:
		return
	stash["gold"] = int(stash["gold"]) - price
	stash["bag_upgrades"] = int(stash.get("bag_upgrades", 0)) + 1
	_dirty = true


## Quanto ainda cabe no estoque (ouro e essência não têm limite).
func room_for(res: String) -> int:
	if res in GameData.BAG_FREE:
		return 1 << 30
	# material novo precisa de um espaço livre na mochila
	if int(stash.get(res, 0)) <= 0 and bag_used() >= bag_slots():
		return 0
	return maxi(stash_cap() - int(stash.get(res, 0)), 0)


func show_loot(at: Vector3, item: String) -> void:
	_fx_loot.rpc(at, item)


func float_text(at: Vector3, text: String, style: String) -> void:
	_fx_text.rpc(at, text, style)


## Poção ou fruta da sacolinha para a bolsa do jogador; devolve quanto coube.
func give_item(peer: int, item: String, amount: int) -> int:
	return survival.call("receive_loot", peer, item, amount)


@rpc("authority", "call_local", "unreliable")
func _fx_loot(pos: Vector3, item: String) -> void:
	var icon := Kit.resource_icon_path(item) if GameData.RESOURCES.has(item) else ""
	if icon.is_empty() and ResourceLoader.exists("res://assets/ui/icons/%s.png" % item):
		icon = "res://assets/ui/icons/%s.png" % item
	var color: Color = GameData.RESOURCES.get(item, {}).get("color", Color("#e8c66a"))
	Fx.loot_pop(_fx_root, pos, icon, color, get_tree().get_nodes_in_group("players"))
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("loot", item, pos)


# --- Stash and fires ------------------------------------------------

func add_resource(res: String, amount: int, at: Vector3) -> void:
	if amount <= 0 or not GameData.RESOURCES.has(res):
		return
	# Essence is carried by the rifts' echo, not in chests: only wood and stone cap out.
	var room := mini(amount, room_for(res))
	var kept := mini(amount, room)
	stash[res] = int(stash.get(res, 0)) + kept
	collected[res] = int(collected.get(res, 0)) + amount
	var label := str(GameData.RESOURCES[res]["name"]).get_slice(" / ", 0).to_lower()
	if kept < amount:
		var why := "Mochila cheia" if int(stash.get(res, 0)) <= 0 else "Estoque cheio"
		_fx_text.rpc(at, "%s: %s x%d não coube" % [why, label, amount - kept], "hurt")
		if kept > 0:
			_fx_text.rpc(at + Vector3(0, 0.45, 0), "+%d %s" % [kept, label], res)
	else:
		_fx_text.rpc(at, "+%d %s" % [kept, label], res)
	_dirty = true


## How much of each resource the group can hold.
func stash_cap() -> int:
	return GameData.STASH_BASE


func has_gear(peer_id: int, item: String) -> bool:
	return (gear.get(peer_id, []) as Array).has(item)


## É dele, na mochila ou guardada no baú.
func owns_gear(peer_id: int, item: String) -> bool:
	return has_gear(peer_id, item) or bool(chest.call("holds", peer_id, item))


## Sum of one gear stat for the player (0 or 1.0-style multipliers handled by caller).
func gear_stat(player: Node, stat: String, neutral: float) -> float:
	var peer_id := int(str(player.name))
	var total := neutral
	var worn := {}      # vaga -> peça vestida: perguntar uma vez por vaga, não por peça guardada
	for item: String in gear.get(peer_id, []):
		var recipe: Dictionary = GameData.RECIPES.get(item, {})
		if recipe.has("slot"):
			var where := str(recipe["slot"])
			if not worn.has(where):
				worn[where] = equipped_item(peer_id, where)
			if worn[where] != item:
				continue
		if recipe.has(stat):
			total = total * float(recipe[stat]) if neutral == 1.0 else total + float(recipe[stat])
		if stat == "damage_mult" and item == progress.get(peer_id, {}).get("worn_weapon", ""):
			total *= 0.95
		var upg := item_upgrade(peer_id, item)
		if upg > 0:
			var slot := str(recipe.get("slot", ""))
			if stat == "damage_mult" and slot == "weapon":
				total *= 1.0 + GameData.UPGRADE_WEAPON_DAMAGE * upg
			elif stat == "health_bonus" and GameData.ARMOR_FIELDS.has(slot):
				total += GameData.UPGRADE_ARMOR_HEALTH * upg
		var enc := item_enchant(peer_id, item)
		if not enc.is_empty():
			var edata: Dictionary = GameData.ENCHANTS.get(enc, {})
			if edata.has(stat):
				total = total * float(edata[stat]) if neutral == 1.0 else total + float(edata[stat])
	var worn_sets := set_pieces(peer_id)
	for set_id: String in worn_sets:
		var bonus: Dictionary = GameData.SETS[set_id]
		if stat == "health_bonus" and int(worn_sets[set_id]) >= 3:
			total += float(bonus["health3"])
		elif stat == "damage_mult" and int(worn_sets[set_id]) >= int(bonus.get("full", GameData.SET_FULL)):
			total *= float(bonus["full_damage"])
	if stat == "damage_mult":
		var second := offhand(peer_id)
		if not second.is_empty():
			var blade := float(GameData.RECIPES[second].get("damage_mult", 1.0)) \
					* (1.0 + GameData.UPGRADE_WEAPON_DAMAGE * item_upgrade(peer_id, second))
			total *= 1.0 + GameData.OFFHAND_SHARE * (blade - 1.0)
	var levels := level_of(peer_id) - 1
	if stat == "damage_mult":
		total *= 1.0 + talent_stat(peer_id, "damage_pct") + Attributes.LEVEL_DAMAGE_PCT * levels
		if buff_left(peer_id, "strength") > 0.0:
			total *= GameData.STRENGTH_DAMAGE
	elif stat == "health_bonus":
		total += talent_stat(peer_id, "health_bonus") \
				+ float(player.get("_base_max_health")) * Attributes.LEVEL_HEALTH_PCT * levels
	return total


## set -> quantas peças dele o jogador está vestindo.
func set_pieces(peer_id: int) -> Dictionary:
	var out := {}
	for slot: String in GameData.ARMOR_FIELDS:
		var set_id := str(GameData.RECIPES.get(equipped_item(peer_id, slot), {}).get("set", ""))
		if not set_id.is_empty():
			out[set_id] = int(out.get(set_id, 0)) + 1
	return out


func armor_tier(peer_id: int) -> int:
	var item := equipped_item(peer_id, "armor")
	return 0 if item.is_empty() else int(GameData.RECIPES[item].get("armor", 0))


func _best_owned_armor(peer_id: int) -> int:
	var tier := 0
	for item: String in gear.get(peer_id, []):
		tier = maxi(tier, int(GameData.RECIPES.get(item, {}).get("armor", 0)))
	return tier


func _owns_armor(peer_id: int, tier: int) -> bool:
	for item: String in gear.get(peer_id, []):
		if int(GameData.RECIPES.get(item, {}).get("armor", 0)) == tier:
			return true
	return false


@rpc("any_peer", "call_local", "reliable")
func request_equip_armor(tier: int) -> void:
	if not multiplayer.is_server() or not running or tier < 0 or tier > 3:
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := player_for_peer(peer)
	if player == null or not player.call("is_alive") or (tier != 0 and not _owns_armor(peer, tier)):
		return
	if equipped_gear.has(peer):
		(equipped_gear[peer] as Dictionary).erase("armor")
	equipped_armor[peer] = tier
	_dirty = true


func pick_visual_tier(peer_id: int) -> int:
	var pick := equipped_item(peer_id, "pick")
	return 2 if pick == "iron_pick" else 1 if pick == "copper_pick" else 0


## The item worn in a slot: the player's pick, else the best owned, else "".
func equipped_item(peer_id: int, slot: String) -> String:
	var chosen: Dictionary = equipped_gear.get(peer_id, {})
	if chosen.has(slot):
		var item := str(chosen[slot])
		if item.is_empty() or (has_gear(peer_id, item) and _fits_class(peer_id, slot, item)):
			return item
	if slot == "armor" and equipped_armor.has(peer_id):
		var tier := int(equipped_armor[peer_id])
		if tier == 0:
			return ""
		for item: String in GameData.slot_items("armor"):
			if has_gear(peer_id, item) and int(GameData.RECIPES[item].get("armor", 0)) == tier:
				return item
	return _best_in_slot(peer_id, slot)


func start_buff(peer_id: int, buff: String) -> void:
	var active: Dictionary = (buffs.get(peer_id, {}) as Dictionary).duplicate()
	active[buff] = GameData.BUFF_SECONDS
	buffs[peer_id] = active
	var player := player_for_peer(peer_id)
	if player != null:
		_fx_pixel.rpc(player.global_position + Vector3(0, 1.1, 0), "build")
		var label := "Força! / Strength!"
		var style := "heal"
		match buff:
			"strength":
				label = "Força! / Strength!"
				style = "essence"
			"defense":
				label = "Defesa! / Defense!"
			"regen":
				label = "Regeneração! / Regen!"
			"fire_ward":
				label = "Corta-Chamas! / Fire Ward!"
		_fx_text.rpc(player.global_position + Vector3(0, 2.0, 0), label, style)
	_dirty = true


## Timed status (poison, bandage, antidote ward) kept beside the potion buffs.
func set_status(peer_id: int, key: String, seconds: float) -> void:
	var active: Dictionary = (buffs.get(peer_id, {}) as Dictionary).duplicate()
	active[key] = maxf(float(active.get(key, 0.0)), seconds)
	buffs[peer_id] = active
	_dirty = true
	var player := player_for_peer(peer_id)
	if player == null:
		return
	match key:
		"poison":
			_fx_text.rpc(player.global_position + Vector3(0, 2.0, 0), "Envenenado! / Poisoned!", "hurt")
		"bandage":
			_fx_text.rpc(player.global_position + Vector3(0, 2.0, 0), "Bandagem / Bandage", "heal")
			_fx_pixel.rpc(player.global_position + Vector3(0, 1.1, 0), "snd_bandage")


func cure_poison(peer_id: int) -> void:
	var active: Dictionary = (buffs.get(peer_id, {}) as Dictionary).duplicate()
	active.erase("poison")
	active["antidote"] = GameData.ANTIDOTE_WARD
	buffs[peer_id] = active
	_dirty = true
	var player := player_for_peer(peer_id)
	if player != null:
		_fx_pixel.rpc(player.global_position + Vector3(0, 1.1, 0), "build")
		_fx_text.rpc(player.global_position + Vector3(0, 2.0, 0), "Curado! / Cured!", "heal")
		_fx_pixel.rpc(player.global_position + Vector3(0, 1.1, 0), "snd_drink")


## Host: the owner reports a venomous hit that landed (not dodged).
@rpc("any_peer", "call_local", "reliable")
func report_poison(seconds: float) -> void:
	if not multiplayer.is_server() or not running:
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := player_for_peer(peer)
	if player == null or bool(player.get("downed")):
		return
	if buff_left(peer, "antidote") > 0.0:
		_fx_text.rpc(player.global_position + Vector3(0, 2.0, 0), "Imune / Immune", "heal")
		return
	set_status(peer, "poison", clampf(seconds, 0.0, 20.0))


func buff_left(peer_id: int, buff: String) -> float:
	return float((buffs.get(peer_id, {}) as Dictionary).get(buff, 0.0))


func _tick_buffs(delta: float) -> void:
	for peer: int in buffs.keys():
		var active: Dictionary = buffs[peer]
		var player := player_for_peer(peer)
		for buff: String in active.keys():
			# Poison, bandage and royal slime regen act once per whole second left.
			if buff in ["poison", "bandage", "regen"] and player != null and floorf(float(active[buff])) != floorf(float(active[buff]) - delta):
				if bool(player.get("downed")):
					active[buff] = 0.0
				elif buff == "poison":
					player.call("poison_from_server", GameData.POISON_DPS)
				elif buff == "regen":
					player.call("heal_from_server", GameData.REGEN_HPS)
				else:
					player.call("heal_from_server", GameData.BANDAGE_HEAL / GameData.BANDAGE_SECONDS)
			active[buff] = float(active[buff]) - delta
			if float(active[buff]) <= 0.0:
				active.erase(buff)
				_dirty = true
		if active.is_empty():
			buffs.erase(peer)


## Tier of the worn item (0 = starting item). Ore needs a worn pick of the tool's tier.
func equipped_tier(peer_id: int, slot: String) -> int:
	var item := equipped_item(peer_id, slot)
	return 0 if item.is_empty() else int(GameData.RECIPES[item].get("tier", 0))


func _best_in_slot(peer_id: int, slot: String) -> String:
	var best := ""
	var second := offhand(peer_id) if slot == "weapon" else ""
	for item: String in GameData.slot_items(slot):
		# as armas de mão mudam o jeito de jogar: só entram quando a pessoa escolhe
		if (item != second or second.is_empty()) and GameData.gun_kind(item).is_empty() and has_gear(peer_id, item) and _fits_class(peer_id, slot, item):
			best = item
	return best


## Espada na mão esquerda (vaga do escudo), ou "".
func offhand(peer_id: int) -> String:
	var item := str((equipped_gear.get(peer_id, {}) as Dictionary).get("shield", ""))
	return item if GameData.is_offhand(item) and has_gear(peer_id, item) and _fits_class(peer_id, "shield", item) else ""


## O estilo do Guardião vem do que ele leva na mão esquerda, e o do Patrulheiro, da arma;
## troca a barra 1 a 5 junto.
func _sync_weapon_style(peer_id: int) -> void:
	if player_class(peer_id) == "guardian":
		set_style(peer_id, "shield" if offhand(peer_id).is_empty() else "dual")
	elif player_class(peer_id) == "ranger":
		set_style(peer_id, "bow" if GameData.gun_kind(equipped_item(peer_id, "weapon")).is_empty() else "guns")


## Por que o Patrulheiro não pode trocar para esta arma agora ("" = pode).
func sidearm_problem(peer_id: int, item: String) -> String:
	var now := equipped_item(peer_id, "weapon")
	if item == now or (GameData.gun_kind(item).is_empty() and GameData.gun_kind(now).is_empty()):
		return ""
	if not GameData.gun_kind(item).is_empty() and level_of(peer_id) < GameData.GUNS_LEVEL:
		return "Armas duplas: nível %d / Twin sidearms: level %d" % [GameData.GUNS_LEVEL, GameData.GUNS_LEVEL]
	if not GameData.gun_kind(item).is_empty() and not style_known(peer_id, "guns"):
		return Masteries.style_problem(self, peer_id, "guns")
	if _world_time - float(_last_fight.get(peer_id, -100.0)) < GameData.OFFHAND_CALM:
		return "Em combate: espere %d s / In combat: wait %d s" % [int(GameData.OFFHAND_CALM), int(GameData.OFFHAND_CALM)]
	return ""


## Por que não dá para mexer na mão esquerda agora ("" = pode).
func offhand_problem(peer_id: int, item: String) -> String:
	if GameData.is_offhand(item) and level_of(peer_id) < GameData.OFFHAND_LEVEL:
		return "Duas espadas: nível %d / Twin blades: level %d" % [GameData.OFFHAND_LEVEL, GameData.OFFHAND_LEVEL]
	if GameData.is_offhand(item) and not style_known(peer_id, "dual"):
		return Masteries.style_problem(self, peer_id, "dual")
	var changes := GameData.is_offhand(item) == offhand(peer_id).is_empty()
	if changes and _world_time - float(_last_fight.get(peer_id, -100.0)) < GameData.OFFHAND_CALM:
		return "Em combate: espere %d s / In combat: wait %d s" % [int(GameData.OFFHAND_CALM), int(GameData.OFFHAND_CALM)]
	return ""


## Arma ou set de outra classe não é vestido (o cajado não serve no Guardião).
func _fits_class(peer_id: int, slot: String, item: String) -> bool:
	if slot == "shield" and GameData.is_offhand(item):
		return player_class(peer_id) == "guardian" and level_of(peer_id) >= GameData.OFFHAND_LEVEL and style_known(peer_id, "dual")
	if slot == "weapon" and not GameData.gun_kind(item).is_empty() and (level_of(peer_id) < GameData.GUNS_LEVEL or not style_known(peer_id, "guns")):
		return false
	return GameData.weapon_usable(item, player_class(peer_id))


## Equip a crafted item in its slot, or "" for the starting item.
@rpc("any_peer", "call_local", "reliable")
func request_equip(slot: String, item: String) -> void:
	if multiplayer.is_server():
		_equip(multiplayer.get_remote_sender_id(), slot, item)


func _equip(peer: int, slot: String, item: String) -> void:
	if not running or not slot in GameData.GEAR_SLOTS:
		return
	var player := player_for_peer(peer)
	if player == null or not player.call("is_alive"):
		return
	var left_blade := slot == "shield" and GameData.is_offhand(item)
	if not item.is_empty() and (not has_gear(peer, item) or (GameData.RECIPES[item].get("slot") != slot and not left_blade)):
		return
	if slot == "shield" and player_class(peer) == "guardian":
		var problem := offhand_problem(peer, item)
		if not problem.is_empty():
			_rpc_event.rpc_id(peer, "warning", problem)
			return
	if slot == "weapon" and player_class(peer) == "ranger":
		var problem := sidearm_problem(peer, item)
		if not problem.is_empty():
			_rpc_event.rpc_id(peer, "warning", problem)
			return
	if not item.is_empty() and not _fits_class(peer, slot, item):
		return
	var chosen: Dictionary = (equipped_gear.get(peer, {}) as Dictionary).duplicate()
	var right := equipped_item(peer, "weapon")
	var left := offhand(peer)
	if left_blade:
		# a mesma espada não fica nas duas mãos: a outra vai para a direita
		chosen["weapon"] = left if right == item else right
	elif slot == "weapon" and not left.is_empty() and item == left:
		if not GameData.is_offhand(right):
			_rpc_event.rpc_id(peer, "warning", "Essa espada está na mão esquerda / That sword is in your left hand")
			return
		chosen["shield"] = right
	chosen[slot] = item
	var old_style := human_style_of(peer)
	var old_item := equipped_item(peer, slot)
	equipped_gear[peer] = chosen
	if slot == "armor":
		equipped_armor[peer] = 0 if item.is_empty() else int(GameData.RECIPES[item].get("armor", 0))
	_sync_weapon_style(peer)
	if human_style_of(peer) != old_style and progress.has(peer):      # a tecla H traz esta peça de volta
		var kept: Dictionary = (progress[peer].get("swap_gear", {}) as Dictionary).duplicate()
		kept[old_style] = old_item
		progress[peer]["swap_gear"] = kept
	_dirty = true


# --- Duas espadas: Ritmo e Contra-corte -------------------------------------------------

var _rhythm := {}          # peer -> {"n": pontos, "until": hora em que apaga}
var _last_fight := {}      # peer -> hora do último golpe dado ou recebido
var _last_told := {}       # peer -> hora do último aviso de luta mandado ao dono


func note_fight(peer_id: int) -> void:
	# O dono do herói também precisa saber, para a vida não voltar no meio da luta.
	if _world_time - float(_last_told.get(peer_id, -100.0)) >= 0.5:
		var player := player_for_peer(peer_id)
		if player != null:
			_last_told[peer_id] = _world_time
			player.call("fight_from_server")
	_last_fight[peer_id] = _world_time


func rhythm_of(peer_id: int) -> int:
	return int((_rhythm.get(peer_id, {}) as Dictionary).get("n", 0))


func add_rhythm(player: Node3D, amount: int) -> void:
	if not is_instance_valid(player) or style_of_player(player) != "dual":
		return
	_set_rhythm(player, rhythm_of(int(player.call("peer_id"))) + amount, amount > 0)


## Gasta todo o Ritmo e devolve quantos pontos havia.
func spend_rhythm(player: Node3D) -> int:
	var had := rhythm_of(int(player.call("peer_id")))
	_set_rhythm(player, 0, false, had)
	return had


func _set_rhythm(player: Node3D, points: int, refresh: bool, spent := -1) -> void:
	var peer := int(player.call("peer_id"))
	var had := rhythm_of(peer)
	points = clampi(points, 0, GameData.RHYTHM_MAX)
	var until := float((_rhythm.get(peer, {}) as Dictionary).get("until", 0.0))
	_rhythm[peer] = {"n": points, "until": _world_time + GameData.RHYTHM_SECONDS if refresh else until}
	if points != had or spent >= 0:
		player.rpc("_rpc_rhythm", points, spent)


func _tick_rhythm() -> void:
	for peer: int in _rhythm:
		if int(_rhythm[peer]["n"]) > 0 and _world_time >= float(_rhythm[peer]["until"]):
			var player := player_for_peer(peer)
			if player != null:
				_set_rhythm(player, 0, false)
			else:
				_rhythm[peer]["n"] = 0


## O dono acertou o tempo do Contra-corte: o golpe volta para quem bateu.
func counter_blow(player: Node3D, enemy: Node3D) -> void:
	add_rhythm(player, GameData.RHYTHM_MAX)
	var way := enemy.global_position - player.global_position
	way.y = 0.0
	if not enemy.call("is_alive") or way.length() > float(enemy.get("radius")) + 4.5:
		return      # tiro de longe: não alcança, mas o Ritmo vale
	_fx_slash.rpc(player.global_position, atan2(-way.x, -way.z), 2.6, false, true, "dual")
	_hit_enemy(enemy, GameData.COUNTER_DAMAGE * hero_damage_mult(player), player, way.normalized() * 4.0, true)
	_mark_enemy(enemy, player)


## Parte do dano que o escudo equipado segura no bloqueio (0 sem escudo).
func shield_block(peer_id: int) -> float:
	if player_class(peer_id) != "guardian" or style_of(peer_id) == "dual":
		return 0.0
	var item := equipped_item(peer_id, "shield")
	var tier := equipped_tier(peer_id, "shield")
	return minf(float(GameData.SHIELD_BLOCK[tier]) + GameData.UPGRADE_SHIELD_BLOCK * item_upgrade(peer_id, item)
			+ talent_stat(peer_id, "block_pct"), GameData.SHIELD_BLOCK_MAX)


## Chance de o escudo equipado anular sozinho um golpe (0 sem escudo).
func auto_block_chance(peer_id: int) -> float:
	if player_class(peer_id) != "guardian" or style_of(peer_id) == "dual":
		return 0.0
	return float(GameData.AUTO_BLOCK[equipped_tier(peer_id, "shield")]) \
			+ GameData.UPGRADE_AUTO_BLOCK * item_upgrade(peer_id, equipped_item(peer_id, "shield"))


func item_upgrade(peer_id: int, item_id: String) -> int:
	return clampi(int((gear_upgrades.get(peer_id, {}) as Dictionary).get(item_id, 0)), 0, GameData.UPGRADE_MAX)


func item_enchant(peer_id: int, item_id: String) -> String:
	var enc := str((gear_enchants.get(peer_id, {}) as Dictionary).get(item_id, ""))
	return enc if GameData.ENCHANTS.has(enc) else ""


func equipped_enchant(peer_id: int) -> String:
	var wep := equipped_item(peer_id, "weapon")
	return "" if wep.is_empty() else item_enchant(peer_id, wep)


func _near_smith_or_mage(at: Vector3) -> bool:
	if near_craft_station(at, "smith"):
		return true
	return Vector2(at.x - GameData.VILLAGE_CENTER.x, at.z - GameData.VILLAGE_CENTER.z).length() <= 28.0


func upgrade_problem(peer_id: int, item_id: String, at: Vector3) -> String:
	if not running:
		return "Sem partida / No session"
	if not _near_smith_or_mage(at):
		return "Vá até Bruno ou Mestre Aldren na vila / Visit Bruno or Master Aldren in the village"
	if not has_gear(peer_id, item_id):
		return "Item não encontrado / Item not owned"
	var recipe: Dictionary = GameData.RECIPES.get(item_id, {})
	var slot := str(recipe.get("slot", ""))
	if slot not in ["weapon", "shield"] and not GameData.ARMOR_FIELDS.has(slot):
		return "Só armas e armaduras podem ser aprimoradas / Only weapons and armor can be upgraded"
	var cur := item_upgrade(peer_id, item_id)
	if cur >= GameData.UPGRADE_MAX:
		return "Aprimoramento máximo (+%d) / Max upgrade (+%d)" % [GameData.UPGRADE_MAX, GameData.UPGRADE_MAX]
	var cost: Dictionary = GameData.upgrade_cost(item_id, cur)
	if not can_afford(cost):
		return "Recursos insuficientes / Not enough resources"
	return ""


@rpc("any_peer", "call_local", "reliable")
func request_upgrade_gear(item_id: String) -> void:
	if not multiplayer.is_server() or not running:
		return
	var peer := maxi(multiplayer.get_remote_sender_id(), 1)
	var player := player_for_peer(peer)
	if player == null or bool(player.get("downed")):
		return
	if not upgrade_problem(peer, item_id, player.global_position).is_empty():
		return
	var cur := item_upgrade(peer_id_or(peer), item_id)
	_pay(GameData.upgrade_cost(item_id, cur))
	var map: Dictionary = (gear_upgrades.get(peer, {}) as Dictionary).duplicate()
	map[item_id] = cur + 1
	gear_upgrades[peer] = map
	_dirty = true
	if autosave:
		save_character(peer)
	_fx_burst.rpc(player.global_position + Vector3(0, 1.0, 0), Color("#f6c453"), 22, 3.6)
	var item_name := str(GameData.RECIPES[item_id]["name"]).split(" / ")[0]
	_rpc_event.rpc_id(peer, "built", "%s aprimorado para +%d!" % [item_name, cur + 1])


func peer_id_or(peer: int) -> int:
	return maxi(peer, 1)


func enchant_problem(peer_id: int, item_id: String, enchant_id: String, at: Vector3) -> String:
	if not running:
		return "Sem partida / No session"
	if not _near_smith_or_mage(at):
		return "Vá até Bruno ou Mestre Aldren na vila / Visit Bruno or Master Aldren in the village"
	if not has_gear(peer_id, item_id):
		return "Arma não encontrada / Weapon not owned"
	if str(GameData.RECIPES.get(item_id, {}).get("slot", "")) != "weapon":
		return "Encantamentos são aplicados em armas / Enchantments apply to weapons"
	if not GameData.ENCHANTS.has(enchant_id):
		return "Encantamento inválido / Invalid enchantment"
	if item_enchant(peer_id, item_id) == enchant_id:
		return "Arma já possui este encantamento / Weapon already has this enchantment"
	if not can_afford(GameData.ENCHANTS[enchant_id]["cost"]):
		return "Recursos insuficientes / Not enough resources"
	return ""


@rpc("any_peer", "call_local", "reliable")
func request_enchant_gear(item_id: String, enchant_id: String) -> void:
	if not multiplayer.is_server() or not running:
		return
	var peer := maxi(multiplayer.get_remote_sender_id(), 1)
	var player := player_for_peer(peer)
	if player == null or bool(player.get("downed")):
		return
	if not enchant_problem(peer, item_id, enchant_id, player.global_position).is_empty():
		return
	var edata: Dictionary = GameData.ENCHANTS[enchant_id]
	_pay(edata["cost"])
	var map: Dictionary = (gear_enchants.get(peer, {}) as Dictionary).duplicate()
	map[item_id] = enchant_id
	gear_enchants[peer] = map
	_dirty = true
	if autosave:
		save_character(peer)
	_fx_burst.rpc(player.global_position + Vector3(0, 1.1, 0), edata["color"], 26, 4.2)
	var item_name := str(GameData.RECIPES[item_id]["name"]).split(" / ")[0]
	var enc_name := str(edata["name"]).split(" / ")[0]
	_rpc_event.rpc_id(peer, "built", "%s encantada com %s!" % [item_name, enc_name])


func crafted_count() -> int:
	var count := 0
	for peer: int in _counted_peers():
		count += (gear.get(peer, []) as Array).size() + (chest.call("of", peer)["gear"] as Array).size()
	return count


func near_craft_station(pos: Vector3, kind := "") -> bool:
	for id: String in structures:
		var entry: Dictionary = structures[id]
		# Qualquer fogueira serve para cozinhar poções.
		if kind.is_empty() or kind == "alchemy":
			var p: Vector3 = entry["pos"]
			if Vector2(p.x - pos.x, p.z - pos.z).length() <= GameData.CAMPFIRE_REACH:
				return true
	# Village craftspeople work as stations for whoever talks to them.
	for npc: Node in get_tree().get_nodes_in_group("npc_station"):
		if kind.is_empty() or kind in (npc.get("stations") as Array):
			var q := (npc as Node3D).global_position
			if Vector2(q.x - pos.x, q.z - pos.z).length() <= 3.0:
				return true
	return false


## Por que o ferreiro ainda não sabe forjar este set ("" quando sabe): cada chefe em
## "unlock" precisa ter caído ao menos uma vez neste mundo.
func set_lock(set_id: String, peer_id := 0) -> String:
	if GameData.SETS.get(set_id, {}).get("quest_only", false):
		return "Só se ganha em missão / Quest reward only"
	if peer_id > 0 and is_gm_account(peer_id):
		return ""
	var kills: Dictionary = quests.get("kills")
	var pt: Array[String] = []
	var en: Array[String] = []
	for kind: String in GameData.SETS.get(set_id, {}).get("unlock", []):
		if int(kills.get(kind, 0)) < 1:
			var boss := str(GameData.ENEMIES[kind]["name"])
			pt.append(boss.get_slice(" / ", 0))
			en.append(boss.get_slice(" / ", 1))
	if pt.is_empty():
		return ""
	return "Receita bloqueada: falta vencer %s / Recipe locked: defeat %s" % [" e ".join(pt), " and ".join(en)]


## Why this player cannot craft the item right now, or "" when they can.
func craft_problem(peer_id: int, item: String, pos: Vector3) -> String:
	if not GameData.RECIPES.has(item):
		return "?"
	var recipe: Dictionary = GameData.RECIPES[item]
	if recipe.get("consumable", false):
		if int(survival.call("status", peer_id).get(item, 0)) >= GameData.consumable_cap(item):
			return "Mochila cheia de poções / Potion pouch full"
	elif recipe.has("yield"):
		for res: String in recipe["yield"]:
			if int(stash.get(res, 0)) + int(recipe["yield"][res]) > stash_cap():
				return "Estoque cheio / Stash full"
	elif has_gear(peer_id, item):
		return "Já fabricado / Already crafted"
	elif chest.call("holds", peer_id, item):
		return "Está guardada no seu baú / Stored in your chest"
	var locked := set_lock(str(recipe.get("set", "")), peer_id)
	if not locked.is_empty():
		return locked
	if recipe.get("slot", "") == "shield" and player_class(peer_id) != "guardian":
		return "Só o Guardião usa escudo / Only the Guardian uses shields"
	if not GameData.weapon_usable(item, player_class(peer_id)):
		return "Arma de outra classe / Another class's weapon" if recipe.get("slot", "") == "weapon" else "Armadura de outra classe / Another class's armor"
	var need := int(recipe.get("level", 1))
	if level_of(peer_id) < need:
		return "Precisa de nível %d / Needs level %d" % [need, need]
	var station: String = recipe.get("station", "workbench")
	var also: String = recipe.get("also_at", "")
	if not near_craft_station(pos, station) and (also.is_empty() or not near_craft_station(pos, also)):
		if GameData.REGIONAL_SMITHS.has(station):
			var smith: Dictionary = GameData.REGIONAL_SMITHS[station]
			var who := str(smith["name"]).split(" / ")
			var where := str(smith["place"]).split(" / ")
			return "Só %s, %s, sabe forjar esta / Only %s, %s, can forge this" % [who[0].get_slice(",", 0), where[0], who[1].get_slice(",", 0), where[1]]
		match station:
			"smith":
				return "Fale com o ferreiro da vila / Talk to the village smith"
			"forge":
				return "Fale com o ferreiro da vila / Talk to the village smith"
			"alchemy":
				return "Fique perto de uma fogueira (B acende) / Stand by a fire (B lights one)"
		return "Use a bancada do ferreiro na vila / Use the village smith's workbench"
	var requirement: String = recipe.get("requires", "")
	if not requirement.is_empty() and not has_gear(peer_id, requirement):
		var label: String = GameData.RECIPES[requirement]["name"]
		return "Requer %s / Requires %s" % [label.get_slice(" / ", 0), label.get_slice(" / ", 1)]
	if not can_afford(recipe["cost"]):
		return "Faltam recursos / Not enough resources"
	return ""


@rpc("any_peer", "call_local", "reliable")
func request_craft(item: String) -> void:
	if not multiplayer.is_server() or not running:
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := player_for_peer(peer)
	if player == null or bool(player.get("downed")) or not craft_problem(peer, item, player.global_position).is_empty():
		return
	var recipe: Dictionary = GameData.RECIPES[item]
	_pay(recipe["cost"])
	if recipe.get("consumable", false):
		survival.call("store_potion", peer, item)
	elif recipe.has("yield"):
		for res: String in recipe["yield"]:
			stash[res] = int(stash.get(res, 0)) + int(recipe["yield"][res])
	else:
		var slot := str(recipe.get("slot", ""))
		var slot_was_best := not slot.is_empty() and equipped_item(peer, slot) == _best_in_slot(peer, slot)
		var owned: Array = (gear.get(peer, []) as Array).duplicate()
		owned.append(item)
		gear[peer] = owned
		# Auto-equip an upgrade while the player is wearing their best piece.
		if slot_was_best:
			if equipped_gear.has(peer):
				(equipped_gear[peer] as Dictionary).erase(slot)
			if slot == "armor":
				equipped_armor.erase(peer)
			_sync_weapon_style(peer)
	quests.call("on_crafted", item)
	_fx_pixel.rpc(player.global_position + Vector3(0, 1.1, 0), "build")
	if recipe.has("yield"):
		for res: String in recipe["yield"]:
			_fx_text.rpc(player.global_position + Vector3(0, 1.6, 0), "+%d %s" % [int(recipe["yield"][res]), str(GameData.RESOURCES[res]["name"]).get_slice(" / ", 0).to_lower()], res)
	else:
		tell("craft", "%s fabricou %s / crafted" % [str(player.get("display_name")), str(recipe["name"]).split(" / ")[0]])
	_dirty = true


func can_afford(cost: Dictionary) -> bool:
	for res: String in cost:
		if int(stash.get(res, 0)) < int(cost[res]):
			return false
	return true


func near_traveling_elf(pos: Vector3) -> bool:
	for elf: Node3D in get_tree().get_nodes_in_group("traveling_elf"):
		if Vector2(elf.global_position.x - pos.x, elf.global_position.z - pos.z).length() <= 6.5:
			return true
	return false


func elf_buy_problem(peer_id: int, item_id: String, pos: Vector3) -> String:
	var entry := GameData.elf_shop_entry(item_id)
	if entry.is_empty():
		return "Item indisponível / Unavailable item"
	if not near_traveling_elf(pos):
		return "Aproxime-se do Elfo Viajante / Move closer to the Traveling Elf"
	var kind := str(entry["kind"])
	if kind == "potion":
		if int(survival.call("status", peer_id).get(item_id, 0)) >= GameData.consumable_cap(item_id):
			return "Bolsa de poções cheia / Potion pouch full"
	elif kind == "resource":
		if int(stash.get(item_id, 0)) >= stash_cap():
			return "Estoque cheio / Stash full"
	elif kind == "gear":
		if has_gear(peer_id, item_id):
			return "Já possui esta peça / Already owned"
		if chest.call("holds", peer_id, item_id):
			return "Está guardada no seu baú / Stored in your chest"
		if not GameData.weapon_usable(item_id, player_class(peer_id)):
			return "Arma de outra classe / Another class's weapon"
		var need := int(GameData.RECIPES[item_id].get("level", 1))
		if entry["cat"] == "weapons" and level_of(peer_id) < need:
			return "Precisa de nível %d / Needs level %d" % [need, need]
	var price := int(entry["price"])
	if int(stash.get("gold", 0)) < price:
		return "Ouro insuficiente (%d necessários) / Not enough gold (%d needed)" % [price, price]
	return ""


@rpc("any_peer", "call_local", "reliable")
func request_elf_buy(item_id: String) -> void:
	if not multiplayer.is_server() or not running:
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := player_for_peer(peer)
	if player == null or bool(player.get("downed")):
		return
	if not elf_buy_problem(peer, item_id, player.global_position).is_empty():
		return
	var entry := GameData.elf_shop_entry(item_id)
	var price := int(entry["price"])
	stash["gold"] = int(stash.get("gold", 0)) - price
	var kind := str(entry["kind"])
	var label := item_id
	if kind == "potion":
		survival.call("store_potion", peer, item_id)
		label = str(GameData.RECIPES.get(item_id, {}).get("name", item_id)).get_slice(" / ", 0)
	elif kind == "resource":
		stash[item_id] = int(stash.get(item_id, 0)) + 1
		label = str(GameData.RESOURCES.get(item_id, {}).get("name", item_id)).get_slice(" / ", 0)
	elif kind == "gear":
		var recipe: Dictionary = GameData.RECIPES.get(item_id, {})
		var slot := str(recipe.get("slot", ""))
		var slot_was_best := not slot.is_empty() and equipped_item(peer, slot) == _best_in_slot(peer, slot)
		var owned: Array = (gear.get(peer, []) as Array).duplicate()
		owned.append(item_id)
		gear[peer] = owned
		if slot_was_best:
			if equipped_gear.has(peer):
				(equipped_gear[peer] as Dictionary).erase(slot)
			if slot == "armor":
				equipped_armor.erase(peer)
			_sync_weapon_style(peer)
		label = str(recipe.get("name", item_id)).get_slice(" / ", 0)
	_fx_pixel.rpc(player.global_position + Vector3(0, 1.1, 0), "build")
	_fx_text.rpc(player.global_position + Vector3(0, 1.65, 0), "+1 %s (-%d ouro)" % [label, price], "gold")
	tell("trade", "%s comprou %s do Elfo Viajante / bought from Traveling Elf" % [str(player.get("display_name")), label])
	_dirty = true


@rpc("any_peer", "call_local", "reliable")
func request_elf_sell(item_id: String, qty := 1, from_bag := false) -> void:
	if not multiplayer.is_server() or not running or qty < 1:
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := player_for_peer(peer)
	if player == null or bool(player.get("downed")) or not near_traveling_elf(player.global_position):
		return
	var unit := GameData.elf_sell_price(item_id)
	if unit <= 0:
		return
	var sold := 0
	if from_bag:
		sold = int(survival.call("take_bag_item", peer, item_id, qty))
	else:
		var have := int(stash.get(item_id, 0))
		sold = mini(have, qty)
		if sold > 0:
			stash[item_id] = have - sold
	if sold <= 0:
		return
	var earned := sold * unit
	stash["gold"] = int(stash.get("gold", 0)) + earned
	_fx_pixel.rpc(player.global_position + Vector3(0, 1.0, 0), "build")
	_fx_text.rpc(player.global_position + Vector3(0, 1.65, 0), "+%d ouro / gold" % earned, "gold")
	_dirty = true


func _pay(cost: Dictionary) -> void:
	for res: String in cost:
		stash[res] = int(stash.get(res, 0)) - int(cost[res])


func harvest_bonus(player: Node, res: String) -> int:
	var perks := GameData.race_perks(str(player.get("race_id")))
	if not (res in ["wood", "stone", "copper", "iron", "crystal"]):
		return 0
	var stat := "wood_bonus" if res == "wood" else "stone_bonus" if res == "stone" else "ore_bonus"
	var base_bonus := int(perks.get(stat, 0)) + int(gear_stat(player, stat, 0.0))
	if expedition or int(collected.get(res, 0)) > 0:
		var lucky := RpgRandom.roll_harvest_bonus(_rpg_rng, daily_omen)
		if lucky > 0:
			var label := "Veio Rico +%d!" if res in ["stone", "copper", "iron", "crystal"] else "Colheita Farta +%d!"
			if is_instance_valid(player) and player is Node3D:
				_fx_text.rpc((player as Node3D).global_position + Vector3(0, 2.2, 0), label % lucky, "essence")
			base_bonus += lucky
	return base_bonus


func player_for_peer(peer_id: int) -> Node3D:
	for player: Node in get_tree().get_nodes_in_group("players"):
		if player.name == str(peer_id):
			return player
	if NetworkManager.hidden.has(peer_id):      # invisível: fora do grupo, mas continua no mundo
		return get_tree().current_scene.get_node_or_null("Players/%d" % peer_id) as Node3D
	return null


# --- Fogueira de acampamento (B) ---------------------------------------------------------------

## Tem inimigo perto demais para acender ou descansar?
func danger_near(pos: Vector3) -> bool:
	for enemy: Node3D in get_enemies():
		var boss := bool((enemy.get("data") as Dictionary).get("boss", false))
		if enemy.global_position.distance_to(pos) < (GameData.CAMPFIRE_BOSS_DANGER if boss else GameData.CAMPFIRE_DANGER):
			return true
	return false


## Por que não dá para acender uma fogueira em `pos` ("" quando dá). O anfitrião valida
## e o cliente usa a mesma conta para avisar na hora.
func campfire_problem(pos: Vector3, builder: Vector3) -> String:
	if not running:
		return "Sem partida / No session"
	if not pos.is_finite() or Vector2(pos.x - builder.x, pos.z - builder.z).length() > GameData.CAMPFIRE_REACH:
		return "Longe demais / Too far"
	if CaveMaps.is_underground(builder):
		return "Aqui embaixo o fogo não pega / No fire will burn down here"
	if danger_near(builder):
		return "Inimigos por perto / Enemies nearby"
	var flat := Vector2(pos.x, pos.z)
	var village := Vector2(GameData.VILLAGE_CENTER.x, GameData.VILLAGE_CENTER.z)
	if flat.distance_to(village) < 30.0 or flat.distance_to(village - Vector2(0, 68)) < 30.0:
		return "Na vila, use o fogo da taverna / In the village, use the tavern fire"
	if not GameData.in_world(flat, 4.0):
		return "Fora da região / Outside the region"
	if flat.distance_to(Vector2(GameData.HEARTH_POS.x, GameData.HEARTH_POS.z)) < 8.0:
		return "A fogueira da clareira já está acesa aqui / The clearing hearth already burns here"
	var court := flat - Vector2(GameData.WAYSTONE_CENTER.x, GameData.WAYSTONE_CENTER.z)
	if absf(court.x) < 11.0 and absf(court.y) < 10.2:
		return "O pátio das ruínas é protegido / The ruin courtyard is protected"
	# Longe de baús, runas, entradas e gente: o E do fogo não pode roubar o deles.
	for other: Node in get_tree().get_nodes_in_group("interactable"):
		if other is Node3D and not other.is_in_group("resource_nodes") and (other as Node3D).global_position.distance_to(pos) < 2.6:
			return "Algo está no caminho / Something is in the way"
	if not can_afford(GameData.CAMPFIRE["cost"]):
		return "Precisa de %d madeiras / Needs %d wood" % [GameData.CAMPFIRE["cost"]["wood"], GameData.CAMPFIRE["cost"]["wood"]]
	var ground_y := WorldTerrain.height_at(pos.x, pos.z)
	if ground_y < -0.05:
		return "Na água não dá / Not on water"
	var half: Vector2 = GameData.CAMPFIRE["footprint"] * 0.5
	var low := ground_y
	var high := ground_y
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var h := WorldTerrain.height_at(pos.x + corner.x * half.x, pos.z + corner.y * half.y)
		low = minf(low, h)
		high = maxf(high, h)
	if high - low > 0.6:
		return "Terreno inclinado demais / Ground is too steep"
	var box := BoxShape3D.new()
	box.size = Vector3(half.x * 2.0, 1.2, half.y * 2.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = Transform3D(Basis.IDENTITY, Vector3(pos.x, high + 0.85, pos.z))
	query.collision_mask = 1 | 2
	query.collide_with_areas = false
	# Mato, árvores e pedras de enfeite dão lugar à fogueira (saem ao acender).
	var exclude: Array[RID] = []
	for wild: Node in get_tree().get_nodes_in_group("wilds_colliders"):
		exclude.append((wild as CollisionObject3D).get_rid())
	query.exclude = exclude
	if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		return "Algo está no caminho / Something is in the way"
	return ""


@rpc("any_peer", "call_local", "reliable")
func request_campfire(pos: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := player_for_peer(peer)
	if player == null or not player.call("is_alive") or bool(player.get("swimming")):
		return
	if not campfire_problem(pos, player.global_position).is_empty():
		return
	_pay(GameData.CAMPFIRE["cost"])
	var id := "campfire_%d" % peer
	if structures.erase(id):   # uma por jogador: a anterior se apaga
		_apply_state_visuals()
	_campfire_count += 1
	structures[id] = {"kind": "campfire", "pos": WorldTerrain.snap(pos), "yaw": 0.0, "lit": _campfire_count,
		"heal": float(GameData.class_perks(str(player.get("class_id"))).get("fire_mult", 1.0))}
	tell("built", "Fogueira acesa / Campfire lit")
	_dirty = true
	_apply_state_visuals()


## Where a downed player comes back: the nearest campfire, else the village.
func respawn_point(from: Vector3) -> Vector3:
	var below := CaveMaps.cave_at(from)
	if not below.is_empty():
		return CaveMaps.surface_exit(below)
	var best := WorldTerrain.snap(GameData.VILLAGE_CENTER + Vector3(0, 0, 5.2))
	var best_dist := INF
	# Quem cai na neve volta na neve; fogueira do outro mapa não conta.
	var in_snow := GameData.SnowMap.holds(from.z)
	var in_desert := GameData.Desert.holds(from.x)
	if in_desert:
		best = GameData.Desert.ARRIVAL
		best_dist = from.distance_to(best)
	if in_snow:
		best = GameData.SnowMap.rest_point()
		best_dist = from.distance_to(best)
	for id: String in structures:
		var entry: Dictionary = structures[id]
		if entry["kind"] == "campfire" and GameData.SnowMap.holds((entry["pos"] as Vector3).z) == in_snow and GameData.Desert.holds((entry["pos"] as Vector3).x) == in_desert:
			var dist := from.distance_to(entry["pos"])
			if dist < best_dist:
				best_dist = dist
				best = WorldTerrain.snap(Vector3(entry["pos"]) + Vector3(0, 0, 1.6))
	if waystone.call("has_checkpoint"):
		var checkpoint: Vector3 = waystone.call("checkpoint")
		if from.distance_to(checkpoint) < minf(best_dist, 36.0):
			return checkpoint
	return best


## Vida a cada meio segundo para quem descansa neste ponto (0 longe do fogo).
func shelter_healing(pos: Vector3) -> float:
	for state: Dictionary in structures.values():
		var fire: Vector3 = pos - Vector3(state["pos"])
		if absf(fire.y) > 3.0 or Vector2(fire.x, fire.z).length() > GameData.CAMPFIRE_REST_RADIUS:
			continue
		if state["kind"] == "hearth":
			return GameData.HEARTH_REST
		if not danger_near(pos):
			return GameData.CAMPFIRE_REST * float(state.get("heal", 1.0))
	return 0.0


## O mesmo, já com a raça de quem descansa e os talentos do grupo.
func rest_rate(player: Node3D) -> float:
	var rate := shelter_healing(player.global_position)
	if rate <= 0.0:
		return 0.0
	return rate * float(GameData.race_perks(str(player.get("race_id"))).get("rest_mult", 1.0)) * (1.0 + group_stat("rest_pct", player))


## Pedidos feitos na fogueira da clareira: alimentar o fogo ou chamar a onda da noite.
func handle_site_request(id: String, action: String, sender: int) -> void:
	if not running or id != "hearth" or not _sites.has(id):
		return
	var site: Node3D = _sites[id]
	var player := player_for_peer(sender)
	if player == null or not player.call("is_alive") or float(site.call("distance_to", player.global_position)) > float(site.call("interaction_radius")) + 1.2:
		return
	match action:
		"repair":
			if hearth_hp >= hearth_max or not can_afford({"wood": 1}):
				return
			hearth_hp = minf(hearth_hp + hearth_regen_wood, hearth_max)
			_pay({"wood": 1})
			_fx_text.rpc(site.global_position + Vector3(0, 1.8, 0), "+fogo", "heal")
		"call_night":
			if can_call_night():
				tell("warning", "O grupo chamou a noite! / The group calls the night!")
				_enter_phase("dusk")
			elif can_start_raid():
				raid_target = "hearth"
				_raid_origin = GameData.HEARTH_POS
				_update_rift_positions()
				_send_state()
				tell("warning", "O grupo chamou a noite! / The group calls the night!")
				_enter_phase("dusk")
	_dirty = true


## O que as criaturas da onda atacam: a fogueira da clareira, enquanto dura a incursão.
func structure_targets() -> Array:
	if raid_target != "hearth":
		return []
	return [{"id": "hearth", "a": GameData.HEARTH_POS, "b": GameData.HEARTH_POS}]


func damage_structure(id: String, amount: float) -> void:
	if id == "hearth" and raid_target == "hearth":
		damage_hearth(amount)


func damage_hearth(amount: float) -> void:
	if not running:
		return
	hearth_hp = maxf(0.0, hearth_hp - amount)
	_fx_text.rpc(GameData.HEARTH_POS + Vector3(0, 1.6, 0), str(int(amount)), "hurt")
	_dirty = true
	if hearth_hp <= 0.0:
		hearth_hp = hearth_max * 0.5
		if expedition:
			# A noite segue para todos: a onda para de chegar e quem já veio fica rondando.
			raid_target = ""
			_spawn_queue.clear()
			_wild_spawn_queue.clear()
			_rpc_rifts.rpc(false)
			var close := get_tree().get_nodes_in_group("players").any(func(p: Node) -> bool: return (p as Node3D).global_position.distance_to(GameData.HEARTH_POS) < 60.0)
			tell("hearth_out" if close else "warning", "O fogo da clareira se apagou! As criaturas tomaram o lugar. / The clearing fire went out! The creatures took it.")
			return
		# Rift backlash: the night ends, but the group loses half the stash.
		for res: String in stash:
			stash[res] = int(stash[res]) / 2
		tell("hearth_out", "O FOGO SE APAGOU! Metade dos recursos se perdeu. / THE FIRE WENT OUT! Half the stash is lost.")
		_enter_phase("dawn")


func hearth_needs_repair() -> bool:
	return hearth_hp < hearth_max - 1.0


# --- Player attacks and specials (server) ---------------------------------------------

func get_enemies() -> Array:
	var out: Array = []
	for enemy in _enemies_root.get_children():
		if enemy.call("is_alive"):
			out.append(enemy)
	return out


## `aim` is the flat direction the hero faces; `target` the world point under the
## player's cursor (Vector3.INF when there is none). Projectiles fly from the
## hero's chest toward `target`, so enemies on a ledge or below a bank can be
## hit; the host validates it and limits the climb.
func resolve_attack(player: Node3D, step_index: int, origin: Vector3, aim: Vector3, target := Vector3.INF, button := 0) -> void:
	if not running or not origin.is_finite() or not aim.is_finite():
		return
	var guns := style_of_player(player) == "guns"
	var kit := GameData.kit_for(str(player.get("class_id")), style_of_player(player), equipped_item(int(player.call("peer_id")), "weapon"), basics_of(int(player.call("peer_id"))))
	var basic: Dictionary = kit["basic2" if button == 1 else "basic"]
	if basic.is_empty():
		return      # este botão bloqueia, contra-corta ou recarrega
	var steps: Array = basic["steps"]
	var step: Dictionary = steps[clampi(step_index, 0, steps.size() - 1)]
	var picked := step.get("clip") is Array      # golpe de basics.gd: diz ele mesmo se é pesado
	var heavy := bool(step.get("big", step_index % 3 == 2 and not picked))
	var damage := float(step["damage"]) * hero_damage_mult(player)
	if basic["type"] == "melee":
		damage += passives.payback(player, step_index, steps.size()) * hero_damage_mult(player)
	aim.y = 0.0
	aim = aim.normalized() if aim.length_squared() > 0.0001 else Vector3.FORWARD
	if basic["type"] == "melee" and picked:
		_picked_melee(player, basic, step, damage, origin, aim, step_index)
		return
	if basic["type"] == "melee":
		var reach := float(basic["range"])
		var half_arc := float(step.get("arc", basic["arc"])) * 0.5
		var dual := style_of_player(player) == "dual"
		var landed := false
		var beast := style_of_player(player) if GameData.DruidData.is_form(style_of_player(player)) else ""
		if step_index % 3 == 2 and not dual and beast.is_empty():
			half_arc = 180.0 # the finisher spins
		var yaw := atan2(-aim.x, -aim.z)
		_fx_slash.rpc(origin, yaw, reach, step_index % 2 == 1, heavy, "dual" if dual else beast if not beast.is_empty() else str(player.get("class_id")))
		for enemy: Node3D in get_enemies():
			if not in_reach(enemy, origin, reach) or not in_arc(enemy, origin, aim, half_arc):
				continue
			var rel := enemy.global_position - origin
			rel.y = 0.0
			if not clear_line(origin + CHEST, enemy):
				continue # the blade stops at the tree, rock or wall
			var knock := rel.normalized() * float(step.get("knockback", 1.7)) * 3.0
			_hit_enemy(enemy, damage, player, knock, heavy)
			_mark_enemy(enemy, player)
			landed = true
		if landed:
			passives.landed(player, step_index, steps.size())
			add_rhythm(player, 1)
			_basic_mana(player, {"mana": GameData.BASIC_MANA_RATE * float(step["time"])})
		# Melee swings also chop trees and shatter rocks in the arc.
		_damage_destructibles_in_arc(player, origin, aim, reach, half_arc)
		return
	var count := int(step.get("count", 1))
	var shooter := int(player.call("peer_id"))
	if count > 1:
		count += int(talent_stat(shooter, "volley_extra"))
	var pierce := int(talent_stat(shooter, "pierce")) + int(step.get("pierce", 0))
	var spread := float(step.get("spread", 0.0)) * (1.0 + 0.12 * maxf(count - int(step.get("count", 1)), 0))
	var speed := float(step.get("speed", 15.0))
	var reach := float(basic["range"])
	var muzzle := origin + Vector3(0, PROJECTILE_HEIGHT, 0)
	var proj := str(step.get("projectile", "arrow"))
	if guns:       # sem munição não sai tiro; as mãos se alternam
		var round_kind := int(get_node("Sidearms").call("take", player))
		if round_kind == 0:
			return
		if int(step.get("ammo", 1)) > 1 and int(get_node("Sidearms").call("take", player)) == 0:
			count = maxi(count / 2, 1)      # os dois canos com um tiro só no tambor
		if round_kind == 2:
			damage *= GameData.HOT_DAMAGE
			proj += "_hot"
		if not picked:
			muzzle += aim.cross(Vector3.UP) * GameData.GUN_SIDE * (1.0 if step_index % 2 == 0 else -1.0)
	var shot := shot_direction(muzzle, aim, target)
	var splash := float(step.get("splash", 0.0))
	# dividido por todas as flechas do mesmo disparo: só a primeira que acerta devolve mana
	var swing := {"mana": GameData.BASIC_MANA_RATE * float(step["time"])}
	var volley := {}      # cacos do mesmo disparo no mesmo bicho viram um acerto só
	for i in count:
		var dir := shot
		if count > 1:
			dir = shot.rotated(Vector3.UP, deg_to_rad(spread) * (float(i) / (count - 1) - 0.5))
		var blocked := scenery_hit(muzzle, dir, reach)
		var clear := reach if blocked.is_empty() else float(blocked["distance"])
		_shot_counter += 1
		_fx_projectile.rpc(proj, muzzle, dir, speed, clear, _shot_counter)
		_flying.append({
			"id": _shot_counter, "pos": muzzle, "dir": dir, "speed": speed, "left": clear,
			"hits_left": 1 + pierce, "hit": [], "blocked": blocked, "first": i == 0,
			"size": SHOT_SIZE.get(proj, 0.12), "damage": damage, "player": player, "projectile": proj,
			"splash": splash * (1.0 + talent_stat(shooter, "splash_pct")) if splash > 0.0 else 0.0,
			"slow": talent_stat(shooter, "orb_slow") if splash > 0.0 and proj == "orb" else 0.0,
			"spread_mark": splash > 0.0 and proj in ["fire_orb", "thunder_orb"] and talent_stat(shooter, "orb_slow") > 0.0,
			"heal": float(step.get("heal_on_hit", 0.0)),
			"decay": float(step.get("decay", 0.0)),
			"knock": Vector3(dir.x, 0.0, dir.z).normalized() * 2.0,
			"big": heavy and (picked or not guns),
			"mark": true, "swing": swing,
			"from": muzzle, "far": float(step.get("far", 0.0)), "swift": bool(step.get("swift", false)), "mend": float(step.get("mend", 0.0)),
		})
		if bool(step.get("gather", false)):
			_flying[-1]["volley"] = volley


## Golpe corpo a corpo de basics.gd: em arco, ou caindo no chão à frente ("slam").
func _picked_melee(player: Node3D, basic: Dictionary, step: Dictionary, damage: float, origin: Vector3, aim: Vector3, step_index: int) -> void:
	var reach := float(step.get("range", basic["range"]))
	var half_arc := float(step.get("arc", basic["arc"])) * 0.5
	var center := origin
	if step.has("slam"):
		center = origin + aim * float(step["slam"])
		var ground := WorldTerrain.height_at(center.x, center.z)
		if WorldTerrain.level_with(Vector3(center.x, ground, center.z), origin, 1.5):
			center.y = ground
	var yaw := atan2(-aim.x, -aim.z)
	var what := str(step.get("fx", "cut"))
	if what == "cut":
		_fx_slash.rpc(origin, yaw, reach, step_index % 2 == 1, false, "guardian")
	else:
		_fx_basic.rpc(what + "_flip" if what in ["vine", "rake"] and step_index % 2 == 1 else what, center, yaw, reach, origin)
	var big := bool(step.get("big", false))
	var fx_kind := "thorn_hit" if str(player.get("class_id")) == "druid" else ""
	var landed := false
	for enemy: Node3D in get_enemies():
		if not in_reach(enemy, center, reach) or not in_arc(enemy, center, aim, half_arc) or not clear_line(origin + CHEST, enemy):
			continue
		var away := enemy.global_position - origin
		away.y = 0.0
		var push := float(step.get("knockback", 1.7)) * 3.0
		if push < 0.0:      # puxa até a frente do herói, sem passar dele
			push = -clampf((away.length() - 1.4) * 3.5, 0.0, -push)
		_hit_enemy(enemy, damage, player, away.normalized() * push, big, fx_kind)
		if float(step.get("decay", 0.0)) > 0.0 and is_instance_valid(enemy) and bool(enemy.call("is_alive")):
			apply_decay(player, enemy, float(step["decay"]), 6.0)
		_mark_enemy(enemy, player)
		landed = true
	if landed:
		passives.landed(player, step_index, (basic["steps"] as Array).size())
		add_rhythm(player, 1)
		_basic_mana(player, {"mana": GameData.BASIC_MANA_RATE * float(step["time"])})
		if float(step.get("heal_on_hit", 0.0)) > 0.0:
			var peer := int(player.call("peer_id"))
			var heal_amt := float(step["heal_on_hit"]) * (1.0 + talent_stat(peer, "drain_heal_pct")) + talent_stat(peer, "heal_on_hit_bonus")
			player.call("heal_from_server", heal_amt)
		if step.has("ward"):
			player.call("buff_from_server", "ward", float(step["ward"]))
	_damage_destructibles_in_arc(player, center, aim, reach, half_arc)


## Flecha Ligeira: acertos seguidos no mesmo alvo aceleram o tiro.
var _swift := {}          # peer -> [inimigo, acertos]
func _swift_hit(player: Node3D, enemy: Node3D) -> void:
	if player == null:
		return
	var peer := int(player.call("peer_id"))
	var last: Array = _swift.get(peer, [0, 0])
	var who := enemy.get_instance_id()
	_swift[peer] = [who, mini(int(last[1]) + 1, Basics.SWIFT_MAX) if last[0] == who else 1]
	player.rpc("_rpc_swift", int(_swift[peer][1]))


## Sementes da Vida: a cura vai para quem estiver mais ferido por perto.
func _mend_hurt(player: Node3D, from: Vector3, amount: float) -> void:
	if player == null:
		return
	var best := player
	var worst := float(player.get("health")) / maxf(float(player.get("max_health")), 1.0)
	for ally: Node3D in get_tree().get_nodes_in_group("players"):
		if ally == player or not ally.call("is_alive") or ally.global_position.distance_to(player.global_position) > Basics.MEND_REACH:
			continue
		var share := float(ally.get("health")) / maxf(float(ally.get("max_health")), 1.0)
		if share < worst:
			worst = share
			best = ally
	best.call("heal_from_server", amount + talent_stat(int(player.call("peer_id")), "heal_on_hit_bonus"))
	_fx_basic.rpc("mend", from + Vector3(0, 0.9, 0), 0.0, 0.0, best.global_position + Vector3(0, 1.0, 0))


## Radius of each shot's own body (metres): an orb is fatter than an arrow.
const SHOT_SIZE := {"arrow": 0.1, "bolt": 0.16, "orb": 0.3, "thorn": 0.12, "fire_bolt": 0.16, "fire_orb": 0.3,
		"thunder_bolt": 0.16, "thunder_orb": 0.3, "feather": 0.14, "rune_feather": 0.14, "sonar": 0.24,
		"ice_shard": 0.14, "fire_shard": 0.14, "thunder_shard": 0.14, "ice_lance": 0.32, "fire_lance": 0.32, "thunder_lance": 0.32,
		"long_arrow": 0.18, "swift_arrow": 0.1, "life_seed": 0.18,
		"ice_dart": 0.12, "fire_dart": 0.12, "thunder_dart": 0.12, "wind_blade": 0.5, "cross_blade": 0.45, "splinter_arrow": 0.16,
		"pierce_arrow": 0.18, "deadeye": 0.12, "deadeye_hot": 0.12, "stone": 0.34,
		"necro_bolt": 0.16, "necro_plague": 0.30, "bone_bolt": 0.22, "blight_shard": 0.14, "necro_skull": 0.34}
## Efeito do acerto de cada projétil mágico.
const SHOT_HIT := {"bolt": "spell_hit", "orb": "spell_hit", "fire_bolt": "fire_hit", "fire_orb": "fire_hit",
		"thunder_bolt": "thunder_hit", "thunder_orb": "thunder_hit", "feather": "spirit_hit", "rune_feather": "spell_hit", "sonar": "spirit_hit",
		"ice_shard": "spell_hit", "fire_shard": "fire_hit", "thunder_shard": "thunder_hit", "ice_lance": "spell_hit", "fire_lance": "fire_hit",
		"thunder_lance": "thunder_hit", "long_arrow": "arrow_hit", "swift_arrow": "arrow_hit", "life_seed": "thorn_hit",
		"ice_dart": "spell_hit", "fire_dart": "fire_hit", "thunder_dart": "thunder_hit", "splinter_arrow": "arrow_hit", "pierce_arrow": "arrow_hit",
		"stone": "thorn_hit", "necro_bolt": "spell_hit", "necro_plague": "spell_hit", "bone_bolt": "spell_hit", "blight_shard": "spell_hit", "necro_skull": "spell_hit"}


## Moves every shot in flight along its path for this tick. A shot hurts the
## mobs its path touches (nearest first, as many as it pierces), stops at the
## last one, and otherwise ends at the scenery it was going to meet.
func _process_flying(delta: float) -> void:
	if _flying.is_empty():
		return
	var still: Array = []
	for shot: Dictionary in _flying:
		var from: Vector3 = shot["pos"]
		var dir: Vector3 = shot["dir"]
		var step := minf(float(shot["speed"]) * delta, float(shot["left"]))
		var to := from + dir * step
		var met: Array = []
		for enemy: Node3D in get_enemies():
			if shot["hit"].has(enemy):
				continue
			var t := _segment_meets(from, to, enemy, float(shot["size"]))
			if t >= 0.0:
				met.append([t, enemy])
		met.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var stopped_at := Vector3.INF
		for entry: Array in met:
			var enemy: Node3D = entry[1]
			shot["hit"].append(enemy)
			var hurt := float(shot["damage"])
			if float(shot.get("far", 0.0)) > 0.0:
				hurt *= 1.0 + float(shot["far"]) * clampf(inverse_lerp(Basics.FAR_FROM, Basics.FAR_FULL, (shot["from"] as Vector3).distance_to(enemy.global_position)), 0.0, 1.0)
			var with: Dictionary = shot["volley"].get(enemy, {}) if shot.has("volley") else {}
			if not with.is_empty() and not bool(with.get("done", false)):
				with["damage"] = float(with["damage"]) + hurt
				shot["hits_left"] = int(shot["hits_left"]) - 1
				if int(shot["hits_left"]) <= 0:
					stopped_at = from + dir * float(entry[0])
					break
				continue
			_pending_hits.append({
				"time": _world_time + (0.05 if shot.has("volley") else 0.0), "enemy": enemy, "damage": hurt, "player": shot["player"],
				"splash": shot["splash"], "slow": shot["slow"], "heal": shot["heal"], "decay": float(shot.get("decay", 0.0)),
				"knock": shot["knock"], "projectile": shot["projectile"], "big": bool(shot.get("big", false)),
				"mark": bool(shot.get("mark", false)), "spread_mark": bool(shot.get("spread_mark", false)),
				"swing": shot.get("swing", {}), "swift": bool(shot.get("swift", false)), "mend": float(shot.get("mend", 0.0)),
			})
			if shot.has("volley"):
				shot["volley"][enemy] = _pending_hits[-1]
			shot["hits_left"] = int(shot["hits_left"]) - 1
			if int(shot["hits_left"]) <= 0:
				stopped_at = from + dir * float(entry[0])
				break
		if stopped_at.is_finite():
			_fx_projectile_end.rpc(int(shot["id"]), stopped_at)
			continue
		shot["pos"] = to
		shot["left"] = float(shot["left"]) - step
		if float(shot["left"]) > 0.001:
			still.append(shot)
			continue
		# Reached the end of its flight: a spark on the tree, rock or wall.
		var blocked: Dictionary = shot["blocked"]
		if not blocked.is_empty():
			_fx_obstacle_impact(blocked["position"], str(shot["projectile"]), 0.0)
			if bool(shot["first"]) and is_instance_valid(shot["player"]):
				_damage_destructible_hit(shot["player"], blocked, 0.0)
	_flying = still


## Where the segment `a`-`b` (a shot of radius `size`) first touches the
## enemy's body, as a distance from `a`; -1 when it does not. The body is an
## upright cylinder as wide as the drawing and as tall as the creature.
func _segment_meets(a: Vector3, b: Vector3, enemy: Node3D, size: float) -> float:
	if not enemy.call("is_alive"):
		return -1.0
	var reach := hit_radius(enemy) + size
	var feet := enemy.global_position
	var spine := body_spine(enemy)
	var core := Geometry2D.get_closest_points_between_segments(Vector2(a.x, a.z), Vector2(b.x, b.z), spine[0], spine[1])[1] \
			if spine[0] != spine[1] else spine[0]
	var a2 := Vector2(a.x, a.z) - core
	var d2 := Vector2(b.x - a.x, b.z - a.z)
	var len2 := d2.length_squared()
	var s := 0.0 if len2 < 0.000001 else clampf(-a2.dot(d2) / len2, 0.0, 1.0)
	var closest := a2 + d2 * s
	if closest.length() > reach:
		return -1.0
	# Step back from the closest point to where the shot enters the body.
	if len2 > 0.000001:
		s = maxf(s - sqrt(maxf(reach * reach - closest.length_squared(), 0.0) / len2), 0.0)
	var point := a.lerp(b, s)
	var top := feet.y + hit_height(enemy)
	if point.y > top + 0.3 + size or (point.y < feet.y - 0.3 - size and not _skims(point, enemy)):
		return -1.0
	return a.distance_to(point)


## Tiro rasante: a linha passou por baixo da ondulação em que o bicho pisa. O desenho corre rente
## ao chão nesse trecho (Fx.projectile), então ele acerta.
func _skims(at: Vector3, enemy: Node3D) -> bool:
	var ground := WorldTerrain.height_at(at.x, at.z)
	return at.y < ground + 0.3 and at.y > ground - WorldTerrain.CREST and absf(enemy.global_position.y - ground) < 0.8


## Eixo do corpo no chão, do focinho à garupa (GameData "body"). Bicho redondo: um ponto só.
func body_spine(enemy: Node3D) -> PackedVector2Array:
	var at := Vector2(enemy.global_position.x, enemy.global_position.z)
	var info: Variant = enemy.get("data")
	var body: Array = (info as Dictionary).get("body", []) if info is Dictionary else []
	if body.is_empty():
		return PackedVector2Array([at, at])
	var ahead := Vector2(-enemy.global_basis.z.x, -enemy.global_basis.z.z).normalized()
	return PackedVector2Array([at + ahead * float(body[0]), at - ahead * float(body[1])])


## Distância no chão entre o ponto e a borda do corpo (0 ou menos: encostou).
func body_gap(enemy: Node3D, at: Vector3) -> float:
	var spine := body_spine(enemy)
	var here := Vector2(at.x, at.z)
	return Geometry2D.get_closest_point_to_segment(here, spine[0], spine[1]).distance_to(here) - float(enemy.get("radius"))


## Diferença de altura até onde um golpe no chão ainda pega (ladeira sim, penhasco não).
const REACH_HEIGHT := 3.0


## O corpo encosta no círculo? É o que o desenho do poder mostra: medido no chão, então a
## ladeira não encolhe a área, e até a borda do bicho, não até o centro dele.
func in_reach(enemy: Node3D, center: Vector3, radius: float) -> bool:
	return body_gap(enemy, center) <= radius and WorldTerrain.level_with(enemy.global_position, center, REACH_HEIGHT)


## O corpo encosta no leque de `half_degrees` para cada lado da mira? (o alcance é in_reach)
func in_arc(enemy: Node3D, origin: Vector3, aim: Vector3, half_degrees: float) -> bool:
	if half_degrees >= 180.0:
		return true
	var here := Vector2(origin.x, origin.z)
	var way := Vector2(aim.x, aim.z)
	var spine := body_spine(enemy)
	var wide := float(enemy.get("radius")) * 0.8
	for point: Vector2 in [Geometry2D.get_closest_point_to_segment(here, spine[0], spine[1]), spine[0], spine[1], spine[0].lerp(spine[1], 0.5)]:
		var away := point - here
		if away.length() <= wide:
			return true      # em cima do herói
		if absf(rad_to_deg(way.angle_to(away))) <= half_degrees + rad_to_deg(asin(wide / away.length())):
			return true
	return false


## O corpo encosta na faixa reta entre dois pontos, com `width` para cada lado?
func in_lane(enemy: Node3D, from: Vector3, to: Vector3, width: float) -> bool:
	var spine := body_spine(enemy)
	var near := Geometry2D.get_closest_points_between_segments(Vector2(from.x, from.z), Vector2(to.x, to.z), spine[0], spine[1])
	return near[0].distance_to(near[1]) <= width + float(enemy.get("radius")) \
			and (WorldTerrain.level_with(enemy.global_position, from, REACH_HEIGHT) or WorldTerrain.level_with(enemy.global_position, to, REACH_HEIGHT))


## Radius of the body shots hit: the creature's own radius, widened to its
## drawing (sprite mobs are drawn wider than their collision capsule).
func hit_radius(enemy: Node3D) -> float:
	if enemy.has_meta("hit_radius"):
		return float(enemy.get_meta("hit_radius"))
	var radius := float(enemy.get("radius"))
	var visual := _sprite_visual(enemy)
	if visual == null:
		return radius
	var drawn := float(visual.call("drawn_half_width"))
	if drawn <= 0.0:
		return radius
	var wide := maxf(radius, drawn * 0.85)
	enemy.set_meta("hit_radius", wide)
	return wide


## Height of the body shots hit (metres above the feet).
func hit_height(enemy: Node3D) -> float:
	var visual := _sprite_visual(enemy)
	if visual != null:
		return maxf(float(visual.call("bar_height")) - 0.25, 0.6)
	return 1.2 + float(enemy.get("radius")) * 1.2


func _sprite_visual(enemy: Node3D) -> Node:
	if enemy.has_meta("sprite_visual"):
		var cached: Variant = enemy.get_meta("sprite_visual")
		if is_instance_valid(cached):
			return cached
	for child: Node in enemy.find_children("*", "Node3D", true, false):
		if child.has_method("drawn_half_width"):
			enemy.set_meta("sprite_visual", child)
			return child
	return null


const PROJECTILE_HEIGHT := 1.1
## Physics layer of the scenery: terrain, trees, rocks, resource nodes and
## buildings. Players (2) and enemies (4) live on other layers.
const SCENERY_MASK := 1


## First piece of scenery a shot from `from` along `dir` meets within `reach`
## ({"distance", "position", "collider"}), or {} when the way is clear.
## Shapes the ray starts inside are skipped.
func scenery_hit(from: Vector3, dir: Vector3, reach: float) -> Dictionary:
	if not is_inside_tree() or dir.length_squared() < 0.0001 or reach <= 0.0:
		return {}
	var space := get_world_3d().direct_space_state
	dir = dir.normalized()
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * reach, SCENERY_MASK)
	var hit := space.intersect_ray(query)
	# O relevo não é obstáculo: crista de duna e barranco não engolem poder (regra em WorldTerrain).
	var ground: Dictionary = {}
	while WorldTerrain.is_relief(hit.get("collider")):
		if ground.is_empty():
			ground = hit
		query.exclude = query.exclude + [hit["rid"]]
		hit = space.intersect_ray(query)
	if not ground.is_empty():
		var hill := WorldTerrain.hill_ahead(from, dir, reach)
		if hill >= 0.0 and (hit.is_empty() or hill < from.distance_to(hit["position"])):
			return {"distance": hill, "position": from + dir * hill, "collider": ground["collider"], "shape": 0}
	if hit.is_empty():
		return {}
	return {"distance": from.distance_to(hit["position"]), "position": hit["position"], "collider": hit.get("collider"), "shape": int(hit.get("shape", -1))}


## Melee swings chip and fell trees or shatter rocks inside the swing arc.
func _damage_destructibles_in_arc(player: Node3D, origin: Vector3, aim: Vector3, reach: float, half_arc: float) -> void:
	var hit_budget := 2
	for node: Node in nearby_resources(origin):
		if hit_budget <= 0 or not is_instance_valid(node) or not (node is Node3D):
			break
		if bool(node.get("depleted")):
			continue
		var rel := (node as Node3D).global_position - origin
		if not WorldTerrain.level_with((node as Node3D).global_position, origin, 2.2):
			continue
		rel.y = 0.0
		var dist := rel.length()
		if dist > reach + 0.65:
			continue
		if dist > 0.35 and rad_to_deg(aim.angle_to(rel)) > half_arc:
			continue
		if node.has_method("hit_from_attack") and bool(node.call("hit_from_attack", player)):
			hit_budget -= 1
	if hit_budget > 0:
		var wilds := get_tree().get_first_node_in_group("wilds")
		if wilds != null and wilds.has_method("find_harvestables_in_arc"):
			for key: String in wilds.call("find_harvestables_in_arc", origin, aim, reach, half_arc, hit_budget):
				if bool(wilds.call("attack_from_server", key)):
					hit_budget -= 1
					if hit_budget <= 0:
						break


## Projectiles and spells that strike a tree or rock chip/destroy it on impact.
func _damage_destructible_hit(player: Node3D, blocked: Dictionary, delay: float) -> void:
	var collider: Object = blocked.get("collider")
	if collider == null or not (collider is Node):
		return
	var col_node := collider as Node
	var shape_idx := int(blocked.get("shape", -1))
	var apply_hit := func() -> void:
		if not is_inside_tree() or not running or not is_instance_valid(player):
			return
		if is_instance_valid(col_node) and col_node.has_meta("resource_node"):
			var rnode: Variant = col_node.get_meta("resource_node")
			if is_instance_valid(rnode) and rnode.has_method("hit_from_attack"):
				rnode.call("hit_from_attack", player)
			return
		var wilds := get_tree().get_first_node_in_group("wilds")
		if wilds != null and wilds.has_method("key_for_hit"):
			var key := str(wilds.call("key_for_hit", col_node, shape_idx))
			if not key.is_empty():
				wilds.call("attack_from_server", key)
	if delay <= 0.02 or not is_inside_tree():
		apply_hit.call()
	else:
		get_tree().create_timer(delay, false).timeout.connect(apply_hit)


## True when nothing solid (tree, rock, wall, structure, a rise of ground)
## stands between `from` and the body of `target` (an enemy or a hero).
## Every power that hurts, roots or taunts asks this, so none goes through walls.
func clear_line(from: Vector3, target: Node3D) -> bool:
	# A standing hero is aimed at chest/head height: a waist-high prop (cooking
	# spit, fence, crate) is no cover, a wall, rock or trunk is.
	var to := target.global_position + Vector3(0, 1.3, 0)
	if target.get("radius") != null and not target.is_in_group("players"):
		to = _body_centre(target)
	return clear_point(from, to)


func clear_point(from: Vector3, to: Vector3) -> bool:
	var gap := to - from
	var length := gap.length()
	if length < 0.5:
		return true
	var hit := scenery_hit(from, gap / length, length)
	return hit.is_empty() or float(hit["distance"]) >= length - 0.3


## Height effects are traced from: chest of a hero, a little off the ground
## for things that sit on it (traps, groves, frost).
const CHEST := Vector3(0, 1.0, 0)
const LOW := Vector3(0, 0.6, 0)


## Spark where a projectile hit a tree, rock or wall, timed with its flight.
func _fx_obstacle_impact(at: Vector3, projectile: String, delay: float) -> void:
	var kind := str(SHOT_HIT.get(projectile, "thorn_hit" if projectile == "thorn" else "arrow_hit"))
	if delay <= 0.02 or not is_inside_tree():
		_fx_pixel.rpc(at, kind)
		return
	get_tree().create_timer(delay, false).timeout.connect(func() -> void:
		if is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.is_server():
			_fx_pixel.rpc(at, kind))


## Farthest a shot may climb or dive, so a cursor on the sky or right under
## the hero never sends arrows straight up or into the ground.
const MAX_SHOT_PITCH_DEG := 50.0
## A target farther than this from the shooter is ignored (bad or forged input).
const MAX_AIM_DISTANCE := 90.0
## How far ahead a shot without an aim point reads the ground slope (metres).
const FOLLOW_GROUND_AHEAD := 7.0


## Direction of a shot from `muzzle`: toward `target` when it is a sane point,
## else along the flat `aim`. Always normalised; the pitch is limited.
func shot_direction(muzzle: Vector3, aim: Vector3, target: Vector3) -> Vector3:
	var flat := Vector3(aim.x, 0.0, aim.z)
	flat = flat.normalized() if flat.length_squared() > 0.0001 else Vector3.FORWARD
	if not target.is_finite() or target.distance_to(muzzle) > MAX_AIM_DISTANCE:
		# No point to aim at: follow the ground ahead (chest height over it),
		# so a shot down a slope does not sail over a small mob.
		var ahead := muzzle + flat * FOLLOW_GROUND_AHEAD
		target = Vector3(ahead.x, WorldTerrain.height_at(ahead.x, ahead.z) + PROJECTILE_HEIGHT, ahead.z)
	var to := target - muzzle
	var run := Vector2(to.x, to.z).length()
	if run < 0.6:
		# Cursor on the hero: keep the facing, nothing sensible to climb toward.
		return flat
	var heading := Vector3(to.x, 0.0, to.z) / run
	var pitch := clampf(atan2(to.y, run), -deg_to_rad(MAX_SHOT_PITCH_DEG), deg_to_rad(MAX_SHOT_PITCH_DEG))
	return (heading * cos(pitch) + Vector3.UP * sin(pitch)).normalized()


## Distance along the shot to the point closest to the enemy's body centre.
func _along_ray(muzzle: Vector3, dir: Vector3, enemy: Node3D) -> float:
	return (_body_centre(enemy) - muzzle).dot(dir)


func _body_centre(enemy: Node3D) -> Vector3:
	return enemy.global_position + Vector3(0, 0.6 + float(enemy.get("radius")) * 0.6, 0)


## Whether a shot from `muzzle` along `dir` passes through the enemy's body (a
## standing cylinder): returns the distance along the shot, or -1 on a miss.
func _shot_meets(muzzle: Vector3, dir: Vector3, reach: float, enemy: Node3D) -> float:
	var spine := body_spine(enemy)
	if spine[0] != spine[1]:       # comprido: vale o trecho do corpo que o tiro encontra primeiro
		var first := -1.0
		for core: Vector2 in [spine[0], spine[0].lerp(spine[1], 0.5), spine[1]]:
			var at := _shot_meets_at(muzzle, dir, reach, enemy, core)
			if at >= 0.0 and (first < 0.0 or at < first):
				first = at
		return first
	return _shot_meets_at(muzzle, dir, reach, enemy, spine[0])


func _shot_meets_at(muzzle: Vector3, dir: Vector3, reach: float, enemy: Node3D, core: Vector2) -> float:
	var radius := hit_radius(enemy)
	var rel := Vector3(core.x, _body_centre(enemy).y, core.y) - muzzle
	var t := rel.dot(dir)
	if t < 0.0 or t - radius > reach:
		return -1.0
	var miss := rel - dir * t
	if Vector2(miss.x, miss.z).length() > radius + 0.3:
		return -1.0
	if absf(miss.y) > 0.6 + radius * 0.6 + 0.45:
		if miss.y < 0.0 or not _skims(muzzle + dir * t, enemy):
			return -1.0
	return t


## Up to `limit` enemies along a shot, nearest first (piercing arrows). The
## shot starts at `muzzle` (chest height) and may climb or dive.
func _cast_ray_all(muzzle: Vector3, dir: Vector3, reach: float, limit: int) -> Array[Node3D]:
	var found: Array = []
	for enemy: Node3D in get_enemies():
		var t := _shot_meets(muzzle, dir, reach, enemy)
		if t >= 0.0:
			found.append([t, enemy])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array[Node3D] = []
	for entry: Array in found.slice(0, maxi(limit, 1)):
		out.append(entry[1])
	return out


func _cast_ray(muzzle: Vector3, dir: Vector3, reach: float) -> Node3D:
	var hits := _cast_ray_all(muzzle, dir, reach, 1)
	return hits[0] if not hits.is_empty() else null


## Devolve a mana de um golpe básico que acertou, uma única vez por golpe.
func _basic_mana(player: Node3D, swing: Dictionary) -> void:
	if swing.is_empty() or not is_instance_valid(player) or not player.is_in_group("players"):
		return
	player.call("restore_mana_from_server", float(swing["mana"]) * float(forms.call("basic_mana_share", player)))
	swing.clear()


## Recarga de um poder das teclas 1 a 5, já com a Inteligência e a pedra.
func power_cooldown(peer_id: int, power: Dictionary) -> float:
	var cd_pct := talent_stat(peer_id, "power_cd_pct") + (talent_stat(peer_id, "summon_cd_pct") if power.has("minion") else 0.0)
	return float(power["cooldown"]) * (1.0 - minf(cd_pct, 0.65)) * stone_factor(peer_id, "cooldown")


## Mana do Q ou de um poder 1 a 5, já com a pedra.
func power_mana(peer_id: int, power: Dictionary) -> float:
	if Passives.echoes(player_for_peer(peer_id), power):
		return 0.0      # Eco Arcano: este sai de graça
	return float(power.get("mana", 0.0)) * stone_factor(peer_id, "mana")


func _process_pending_hits() -> void:
	var remaining: Array = []
	for hit: Dictionary in _pending_hits:
		if _world_time < float(hit["time"]):
			remaining.append(hit)
			continue
		# Check before the typed assignment: the target may have been freed
		# (killed or burned at dawn) while the projectile was in the air.
		hit["done"] = true
		if not is_instance_valid(hit["enemy"]):
			continue
		var enemy: Node3D = hit["enemy"]
		if not enemy.call("is_alive"):
			continue
		var at := enemy.global_position
		var player: Node3D = hit["player"] if is_instance_valid(hit["player"]) else null
		var proj_kind := str(hit.get("projectile", ""))
		var fx_kind := str(SHOT_HIT.get(proj_kind, "thorn_hit" if proj_kind == "thorn" else "arrow_hit" if proj_kind in ["arrow", "tower_arrow", "quarrel", "quarrel_hot"] else ""))
		var splash_fx := str(SHOT_HIT.get(proj_kind, "spell_hit"))
		_hit_enemy(enemy, float(hit["damage"]), player, hit["knock"], bool(hit.get("big", false)), fx_kind, bool(hit.get("detonate", false)))
		_basic_mana(player, hit.get("swing", {}))
		if proj_kind == "cross_blade":
			add_rhythm(player, 1)
		if bool(hit.get("mark", false)):
			_mark_enemy(enemy, player)
		if bool(hit.get("swift", false)):
			_swift_hit(player, enemy)
		if float(hit.get("mend", 0.0)) > 0.0:
			_mend_hurt(player, at, float(hit["mend"]))
		if float(hit.get("decay", 0.0)) > 0.0 and player != null and is_instance_valid(enemy) and bool(enemy.call("is_alive")):
			apply_decay(player, enemy, float(hit["decay"]), 6.0)
		var splash := float(hit["splash"])
		if splash > 0.0:
			var ring_col := DECAY_COLOR if proj_kind in ["necro_plague", "necro_skull"] else MARK_COLORS[maxi(["spell_hit", "fire_hit", "thunder_hit"].find(splash_fx), 0)]
			_fx_ring.rpc(at, splash, ring_col)
			_fx_pixel.rpc(at + Vector3(0, 0.5, 0), splash_fx)
			for other: Node3D in get_enemies():
				if other != enemy and in_reach(other, at, splash) and clear_line(at + LOW, other):
					_hit_enemy(other, float(hit["damage"]) * 0.6, player, Vector3.ZERO, false, splash_fx)
					if float(hit.get("decay", 0.0)) > 0.0 and player != null and is_instance_valid(other) and bool(other.call("is_alive")):
						apply_decay(player, other, float(hit["decay"]) * 0.8, 5.0)
					if bool(hit.get("spread_mark", false)) and is_instance_valid(other):
						_mark_enemy(other, player)
					if float(hit.get("slow", 0.0)) > 0.0 and is_instance_valid(other):
						other.call("apply_slow", float(hit["slow"]))
			if float(hit.get("slow", 0.0)) > 0.0 and is_instance_valid(enemy) and enemy.call("is_alive"):
				enemy.call("apply_slow", float(hit["slow"]))
		if float(hit["heal"]) > 0.0 and player != null:
			player.call("heal_from_server", float(hit["heal"]) + talent_stat(int(player.call("peer_id")), "heal_on_hit_bonus"))
	_pending_hits = remaining


## A marca leva o elemento de quem bateu: no fogo ela é Brasa e queima.
func _mark_enemy(enemy: Node3D, player: Node3D = null) -> void:
	if not is_instance_valid(enemy) or not enemy.call("is_alive"):
		return
	var style := style_of_player(player) if is_instance_valid(player) else ""
	if style == "thunder":
		_charge_enemy(enemy, player)
		return
	var fire := style == "fire"
	enemy.call("add_mark", 1 if fire else 0)
	if fire:
		if float(enemy.get("_slow")) > 0.0:
			enemy.set("_slow", 0.0)
			_fx_text.rpc(enemy.global_position + Vector3(0, 2.4, 0), "CHOQUE TÉRMICO!", "mark_burst")
			_hit_enemy(enemy, GameData.THERMAL_SHOCK_DAMAGE * hero_damage_mult(player), player, Vector3.ZERO, false, "fire_hit")
			if not is_instance_valid(enemy) or not enemy.call("is_alive"):
				return
		_burn(player, enemy, EMBER_KIND, GameData.EMBER_DPS * int(enemy.get("marks")) * hero_damage_mult(player), GameData.EMBER_SECONDS)


## Raio: a Carga salta para um vizinho (dois se o alvo está lento) e a quarta chama o raio.
func _charge_enemy(enemy: Node3D, player: Node3D) -> void:
	if int(enemy.get("marks")) >= GameData.MARK_MAX:
		enemy.call("consume_marks")
		get_node("Powers").call("sky_strike", enemy.global_position, player)
		return
	enemy.call("add_mark", 2)
	get_node("Powers").call("charge_leap", enemy, player, 2 if float(enemy.get("_slow")) > 0.0 else 1)


## Dano de faísca: sem mana de volta, crítico ou habilidade de arma, para não virar cadeia.
func spark_damage(enemy: Node3D, damage: float, player: Node3D) -> void:
	_fx_text.rpc(enemy.global_position + Vector3(randf_range(-0.4, 0.4), 1.5, 0), str(roundi(damage)), "damage")
	if is_instance_valid(player):
		enemy.set_meta("last_hitter", player)
	if bool(enemy.call("take_damage", damage, player, Vector3.ZERO, false)) and is_instance_valid(player):
		_on_power_kill(player)


## Cor de cada marca (enemy.mark_kind): comum, Brasa, Carga.
const MARK_COLORS: Array[Color] = [Color(0.6, 0.9, 1.0, 0.95), Color(1.0, 0.6, 0.2, 0.95), Color(1.0, 0.93, 0.55, 0.95)]
const EMBER_KIND := "ember"
const DECAY_KIND := "decay"
const DECAY_COLOR := Color(0.24, 0.92, 0.68, 0.95)
var _epidemic_depth := 0


## Aplica Decomposição (DoT do Necromante) no inimigo e carrega Essência Sombria.
func apply_decay(player: Node3D, enemy: Node3D, base_dps: float, base_seconds: float) -> void:
	if not is_instance_valid(player) or not is_instance_valid(enemy) or not bool(enemy.call("is_alive")):
		return
	var peer := int(player.call("peer_id"))
	var dps := base_dps * hero_damage_mult(player) * (1.0 + talent_stat(peer, "decay_damage_pct"))
	var seconds := base_seconds + talent_stat(peer, "decay_seconds")
	_add_weapon_dot(player, enemy, DECAY_KIND, dps, seconds, DECAY_COLOR)
	enemy.set_meta("_decay_until", maxf(float(enemy.get_meta("_decay_until", -1.0)), _world_time + seconds))
	passives.call("shadow_essence", player)


## Verificação O(1) via metadado para não varrer `_weapon_dots` a cada acerto.
func has_decay(enemy: Node3D) -> bool:
	return is_instance_valid(enemy) and _world_time < float(enemy.get_meta("_decay_until", -1.0))


## Acelera a Decomposição num inimigo (Drenar Alma e Pacto de Ossos).
func accelerate_decay(player: Node3D, enemy: Node3D, ticks := 1.0) -> void:
	if not is_instance_valid(enemy) or not bool(enemy.call("is_alive")):
		return
	for dot: Dictionary in _weapon_dots:
		if str(dot["kind"]) == DECAY_KIND and is_same(dot["enemy"], enemy):
			var dmg := float(dot["dps"]) * ticks
			_fx_text.rpc(enemy.global_position + Vector3(0, 1.9, 0), str(int(round(dmg))), "poison")
			_fx_burst.rpc(enemy.global_position + Vector3(0, 1.0, 0), DECAY_COLOR, 6, 2.8)
			if is_instance_valid(player):
				enemy.set_meta("last_hitter", player)
				passives.call("shadow_essence", player)
			if bool(enemy.call("take_damage", dmg, player, Vector3.ZERO, false)) and is_instance_valid(player):
				_on_decay_kill(enemy, player, float(dot["dps"]))
				_on_power_kill(player)
			return


## Explode toda Decomposição ativa num raio (Exército dos Esquecidos).
func detonate_all_decay(player: Node3D, center: Vector3, radius: float) -> int:
	if not is_instance_valid(player):
		return 0
	var blown := 0
	var keep: Array[Dictionary] = []
	for dot: Dictionary in _weapon_dots:
		var enemy: Node3D = dot["enemy"] if is_instance_valid(dot["enemy"]) else null
		if str(dot["kind"]) == DECAY_KIND and enemy != null and bool(enemy.call("is_alive")) and in_reach(enemy, center, radius):
			var rem := maxf(float(dot["until"]) - _world_time, 1.5)
			var dmg := maxf(float(dot["dps"]) * rem * 1.15, 22.0)
			blown += 1
			enemy.set_meta("_decay_until", -1.0)
			get_node("Powers").call("_fx", "necro_dot_burst", {"at": enemy.global_position})
			_hit_enemy(enemy, dmg, player, Vector3.ZERO, true, "spell_hit")
			continue
		keep.append(dot)
	_weapon_dots = keep
	return blown


func _on_decay_kill(enemy: Node3D, player: Node3D, dps: float) -> void:
	if _epidemic_depth >= 2 or not is_instance_valid(player) or not player.is_in_group("players"):
		return
	var peer := int(player.call("peer_id"))
	if talent_stat(peer, "epidemic") <= 0.0:
		return
	_epidemic_depth += 1
	var pos := enemy.global_position
	var radius := 3.6
	get_node("Powers").call("_fx", "necro_epidemic", {"at": pos, "radius": radius})
	for other: Node3D in get_enemies():
		if other != enemy and bool(other.call("is_alive")) and in_reach(other, pos, radius):
			apply_decay(player, other, maxf(dps, 5.5), 6.0)
			_hit_enemy(other, maxf(dps * 2.4, 16.0), player, (other.global_position - pos).normalized() * 2.5, false, "spell_hit")
	_epidemic_depth -= 1


## Escala do dano na origem, antes de crítico, resistência e efeitos derivados do acerto.
func hero_damage_mult(player: Node3D) -> float:
	var role := GameData.role_damage_factor(str(player.get("class_id")), str(player.get("form")))
	return role * float(GameData.race_perks(str(player.get("race_id"))).get("damage_mult", 1.0)) * gear_stat(player, "damage_mult", 1.0)


func _burn(player: Node3D, enemy: Node3D, kind: String, dps: float, seconds: float) -> void:
	_add_weapon_dot(player, enemy, kind, dps, seconds, GameData.STYLE_INFO["fire"]["color"])


## Quem pôs a Brasa que ainda queima neste inimigo, ou null.
func ember_owner(enemy: Node3D) -> Node3D:
	for dot: Dictionary in _weapon_dots:
		if dot["kind"] == EMBER_KIND and is_same(dot["enemy"], enemy) and is_instance_valid(dot["player"]):
			return dot["player"]
	return null


## Um inimigo caiu com as três Brasas: explode e passa uma Brasa para quem está perto.
func _ember_death(enemy: Node3D) -> void:
	if int(enemy.get("marks")) < GameData.MARK_MAX or int(enemy.get("mark_kind")) != 1:
		return
	var caster := ember_owner(enemy)
	if caster == null:
		return
	get_node("Powers").call("ember_blast", enemy.global_position, caster)


## Estoura as marcas do inimigo e devolve o dano extra (0 sem marcas).
func _burst_marks(enemy: Node3D, player: Node3D) -> Dictionary:
	var count := int(enemy.call("consume_marks"))
	if count <= 0:
		return {"count": 0, "damage": 0.0}
	if is_instance_valid(player):
		passives.step(player)
	var mult := 1.0
	if is_instance_valid(player) and player.is_in_group("players"):
		mult = hero_damage_mult(player)
	var at := enemy.global_position
	var element := int(enemy.get("mark_kind"))
	_fx_ring.rpc(at, 0.8 + 0.4 * count, MARK_COLORS[element])
	_fx_burst.rpc(at + Vector3(0, 0.9, 0), MARK_COLORS[element], 10 * count, 5.0)
	_fx_pixel.rpc(at, ["snd_ice_burst", "snd_fire_burst", "snd_thunder_strike"][element])
	_fx_text.rpc(at + Vector3(0, 2.0, 0), "ESTOURO x%d!" % count, ["mark_burst", "burn", "charge"][element])
	return {"count": count, "damage": GameData.MARK_BURST_DAMAGE * count * mult}


func _hit_enemy(enemy: Node3D, damage: float, player: Node3D, knock: Vector3, big := false, fx_kind := "", detonate := false) -> void:
	var at := enemy.global_position + Vector3(0, 1.2, 0)
	var crit := false
	if detonate:
		var burst := _burst_marks(enemy, player)
		damage += float(burst["damage"])
		# três marcas pesam como um golpe pesado: quebram a preparação
		big = big or int(burst["count"]) >= GameData.MARK_MAX
	if is_instance_valid(player) and player.is_in_group("players"):
		note_fight(int(player.call("peer_id")))
		passives.struck(player)
		var bonus := _power_hit(player, enemy)
		damage *= float(bonus["mult"]) * float(get_node("Powers").damage_bonus(player))
		crit = bool(bonus["crit"])
		if not crit:
			var roll := RpgRandom.roll_combat_damage(_rpg_rng, damage, float(daily_omen.get("crit_bonus", 0.0)))
			damage = float(roll["damage"])
			crit = bool(roll["crit"])
	var label := ("CRÍTICO %d!" if crit else "%d") % int(round(damage))
	var path := player.get_path() if is_instance_valid(player) else NodePath()
	var impact := at - Vector3(0, 0.55, 0)
	if NetworkManager.serving:
		for viewer in sharers(at, FX_RADIUS):
			_fx_text.rpc_id(viewer, at, label, "damage")
			_fx_hit.rpc_id(viewer, impact, big or crit, path, fx_kind)
	else:
		_fx_text.rpc(at, label, "damage")
		_fx_hit.rpc(impact, big or crit, path, fx_kind)
	if player != null:
		enemy.set_meta("last_hitter", player)
	var had_decay := has_decay(enemy)
	var killed: bool = enemy.call("take_damage", damage, player, knock, big)
	if is_instance_valid(player) and player.is_in_group("players"):
		_weapon_proc(player, enemy, damage, killed)
	if killed and is_instance_valid(player) and player.is_in_group("players"):
		if had_decay:
			_on_decay_kill(enemy, player, 6.0)
		_on_power_kill(player)


# --- Habilidades das armas (RECIPES[arma]["proc"]) --------------------------------------

## Dispara a habilidade da arma vestida num golpe que acertou. Só o servidor chama.
## Efeitos que machucam (fogo, veneno, explosões) chamam take_damage direto: não geram
## outro disparo em cadeia.
func _weapon_proc(player: Node3D, enemy: Node3D, damage: float, killed: bool) -> void:
	var peer := int(player.call("peer_id"))
	# a segunda espada mantém a própria habilidade, com metade da chance
	var second := offhand(peer)
	if not second.is_empty() and randf() < GameData.OFFHAND_PROC:
		_blade_proc(player, enemy, damage, killed, second)
	_blade_proc(player, enemy, damage, killed, equipped_item(peer, "weapon"))


func _blade_proc(player: Node3D, enemy: Node3D, damage: float, killed: bool, item: String) -> void:
	var peer := int(player.call("peer_id"))
	if item.is_empty():
		return
	var proc: Dictionary = GameData.RECIPES.get(item, {}).get("proc", {})
	if proc.is_empty() or not is_instance_valid(enemy):
		return
	var kind := str(proc["kind"])
	var color: Color = proc.get("color", Color.WHITE)
	var at := enemy.global_position
	if kind == "drain":
		var heal := maxf(2.0, damage * float(proc["scale"]))
		player.call("heal_from_server", heal)
		if randf() < float(proc.get("mana_chance", 0.0)):
			player.call("restore_mana_from_server", float(proc.get("mana", 0.0)))
			_fx_burst.rpc(player.global_position + Vector3(0, 1.4, 0), color, 8, 2.5)
		return
	if killed:
		return
	if kind == "nova":
		var count := int(_nova_hits.get(peer, 0)) + 1
		if _world_time < float(_weapon_icd.get(peer, 0.0)):
			return
		_weapon_icd[peer] = _world_time + 0.2
		if count < int(proc["every"]):
			_nova_hits[peer] = count
			return
		_nova_hits[peer] = 0
		_weapon_ring(player, at, float(proc["radius"]), damage * float(proc["scale"]), enemy, color, str(proc.get("shout", "SOL!")))
		player.call("heal_from_server", float(proc.get("heal", 0.0)))
		return
	if _world_time < float(_weapon_icd.get(peer, 0.0)) or randf() >= float(proc.get("chance", 1.0)):
		return
	_weapon_icd[peer] = _world_time + 0.35
	var seconds := float(proc.get("seconds", 0.0))
	var label := str(proc["name"]).get_slice(" / ", 0).to_upper() + "!"
	match kind:
		"burn", "poison":
			_add_weapon_dot(player, enemy, kind, damage * float(proc["scale"]) / seconds, seconds, color)
			_fx_text.rpc(at + Vector3(0, 2.3, 0), label, "burn" if kind == "burn" else "poison")
			_fx_pixel.rpc(at + Vector3(0, 0.3, 0), "puff" if kind != "burn" else "fire_ring" if GameData.gun_kind(item).is_empty() else "fire_hit")
		"chill":
			enemy.call("apply_slow", seconds)
			_fx_text.rpc(at + Vector3(0, 2.3, 0), label, "mark_burst")
			_fx_pixel.rpc(at + Vector3(0, 0.6, 0), "frost")
		"root", "shatter":
			enemy.call("apply_root", seconds)
			var extra := damage * float(proc.get("scale", 0.0))
			if extra > 0.0:
				_fx_text.rpc(at + Vector3(0, 1.6, 0), str(int(round(extra))), "damage")
				enemy.call("take_damage", extra, player, Vector3.ZERO, false)
			_fx_text.rpc(at + Vector3(0, 2.3, 0), label, "wood" if kind == "root" else "damage")
			_fx_pixel.rpc(at + Vector3(0, 0.1, 0), "shatter" if kind == "shatter" else "chips_wood")
		"burst":
			_weapon_ring(player, at, float(proc["radius"]), damage * float(proc["scale"]), enemy, color, str(proc.get("shout", "ECO!")))
			player.call("restore_mana_from_server", float(proc.get("mana", 0.0)))
		"tide":
			enemy.call("apply_slow", seconds)
			_fx_ring.rpc(player.global_position, float(proc["radius"]), color)
			_fx_text.rpc(player.global_position + Vector3(0, 2.3, 0), label, "heal")
			for ally: Node in get_tree().get_nodes_in_group("players"):
				if ally.call("is_alive") and (ally as Node3D).global_position.distance_to(player.global_position) <= float(proc["radius"]):
					ally.call("heal_from_server", float(proc["heal"]))
					_fx_burst.rpc((ally as Node3D).global_position + Vector3(0, 1.0, 0), color, 8, 2.5)


## Anel que fere quem está em volta do alvo (menos ele), sem disparar outras habilidades.
func _weapon_ring(player: Node3D, center: Vector3, radius: float, damage: float, skip: Node3D, color: Color, label: String) -> void:
	_fx_ring.rpc(center, radius, color)
	_fx_burst.rpc(center + Vector3(0, 0.8, 0), color, 18, 5.0)
	_fx_text.rpc(center + Vector3(0, 2.3, 0), label, "damage")
	for other: Node3D in get_enemies():
		if other == skip or not in_reach(other, center, radius):
			continue
		if not clear_line(center + LOW, other):
			continue
		_fx_text.rpc(other.global_position + Vector3(0, 1.6, 0), str(int(round(damage))), "damage")
		other.set_meta("last_hitter", player)
		if bool(other.call("take_damage", damage, player, (other.global_position - center).normalized() * 2.0, false)):
			_on_power_kill(player)


func _add_weapon_dot(player: Node3D, enemy: Node3D, kind: String, dps: float, seconds: float, color: Color) -> void:
	for dot: Dictionary in _weapon_dots:
		if dot["enemy"] == enemy and dot["kind"] == kind:
			dot["dps"] = maxf(float(dot["dps"]), dps)
			dot["until"] = _world_time + seconds
			dot["player"] = player
			return
	_weapon_dots.append({"enemy": enemy, "player": player, "kind": kind, "dps": dps, "until": _world_time + seconds,
			"tick": _world_time + 1.0, "color": color})


## Fogo e veneno: um tique por segundo até acabar o tempo ou o alvo morrer.
func _tick_weapon_dots() -> void:
	if _weapon_dots.is_empty():
		return
	var keep: Array[Dictionary] = []
	for dot: Dictionary in _weapon_dots:
		var enemy: Node3D = dot["enemy"] if is_instance_valid(dot["enemy"]) else null
		if enemy == null or not bool(enemy.call("is_alive")):
			continue
		if _world_time >= float(dot["tick"]):
			dot["tick"] = float(dot["tick"]) + 1.0
			var player: Node3D = dot["player"] if is_instance_valid(dot["player"]) else null
			var at := enemy.global_position
			var kind := str(dot["kind"])
			_fx_text.rpc(at + Vector3(0, 1.8, 0), str(int(round(float(dot["dps"])))), "poison" if kind in ["poison", DECAY_KIND] else "burn")
			_fx_burst.rpc(at + Vector3(0, 1.0, 0), dot["color"], 6, 2.5)
			if player != null:
				enemy.set_meta("last_hitter", player)
				if kind == DECAY_KIND:
					passives.call("shadow_essence", player)
			if bool(enemy.call("take_damage", float(dot["dps"]), player, Vector3.ZERO, false)):
				if player != null:
					if kind == DECAY_KIND:
						_on_decay_kill(enemy, player, float(dot["dps"]))
					_on_power_kill(player)
				continue
		if _world_time < float(dot["until"]):
			keep.append(dot)
	_weapon_dots = keep


func resolve_special(player: Node3D, origin: Vector3, aim: Vector3) -> void:
	if not running or not origin.is_finite() or not aim.is_finite():
		return
	var kit := GameData.class_kit(str(player.get("class_id")), style_of_player(player))
	var special: Dictionary = kit["special"]
	var mana_cost := power_mana(int(player.call("peer_id")), special)
	if mana_cost > 0.0 and not bool(player.call("spend_mana_from_server", mana_cost)):
		float_text(player.global_position + Vector3(0, 1.9, 0), "Sem mana!", "hurt")
		return
	var mult := hero_damage_mult(player) * stone_factor(int(player.call("peer_id")), "damage") * passives.cast(player, special)
	aim.y = 0.0
	aim = aim.normalized() if aim.length_squared() > 0.0001 else Vector3.FORWARD
	match str(special["id"]):
		"war_cry", "onslaught":     # o Rompante usa os talentos do Brado, sem provocar nem guardar
			var crier := int(player.call("peer_id"))
			var radius := float(special["radius"]) * (1.0 + talent_stat(crier, "cry_radius_pct"))
			if special["id"] == "onslaught":
				get_node("Powers").call("_fx", "onslaught", {"at": origin, "aim": aim, "radius": radius})
			else:
				_fx_ring.rpc(origin, radius, Color(1.0, 0.8, 0.35, 0.9))
				_fx_special_model.rpc("war_cry", origin, aim, radius)
			for enemy: Node3D in get_enemies():
				if in_reach(enemy, origin, radius) and clear_line(origin + CHEST, enemy):
					enemy.call("apply_taunt", player, float(special["taunt"]) + talent_stat(crier, "cry_taunt"))
					_hit_enemy(enemy, float(special["damage"]) * mult, player, (enemy.global_position - origin).normalized() * 2.5, true, "", true)
			player.call("buff_from_server", "guard", float(special["guard"]) + talent_stat(crier, "cry_guard"))
			var cry_heal := talent_stat(crier, "cry_heal")
			var rally := talent_stat(crier, "cry_rally")
			for ally: Node in get_tree().get_nodes_in_group("players"):
				if not ally.call("is_alive") or (ally as Node3D).global_position.distance_to(origin) > radius:
					continue
				if cry_heal > 0.0:
					ally.call("heal_from_server", cry_heal)
				if rally > 0.0:
					_rally[int(ally.call("peer_id"))] = {"until": _world_time + Talents.RALLY_SECONDS, "pct": rally}
					_fx_pixel.rpc((ally as Node3D).global_position + Vector3(0, 0.3, 0), "rally")
		"frost_nova":
			var caster := int(player.call("peer_id"))
			var radius := float(special["radius"]) * (1.0 + talent_stat(caster, "nova_radius_pct"))
			mult *= 1.0 + talent_stat(caster, "nova_damage_pct")
			_fx_ring.rpc(origin, radius, Color(0.55, 0.9, 1.0, 0.95))
			_fx_burst.rpc(origin + Vector3(0, 0.4, 0), Color(0.7, 0.95, 1.0), 36, 6.0)
			_fx_special_model.rpc("frost_nova", origin, aim, radius)
			for enemy: Node3D in get_enemies():
				if in_reach(enemy, origin, radius) and clear_line(origin + CHEST, enemy):
					enemy.call("apply_slow", float(special["slow"]) + talent_stat(caster, "nova_slow"))
					_hit_enemy(enemy, float(special["damage"]) * mult, player, (enemy.global_position - origin).normalized() * 4.0, true, "", true)
		"combustion":
			var caster := int(player.call("peer_id"))
			get_node("Powers").call("combustion", player, origin,
					float(special["radius"]) * (1.0 + talent_stat(caster, "nova_radius_pct")),
					float(special["damage"]) * mult * (1.0 + talent_stat(caster, "nova_damage_pct")),
					talent_stat(caster, "nova_slow"))
		"discharge":
			var zapper := int(player.call("peer_id"))
			get_node("Powers").call("discharge", player, origin,
					float(special["radius"]) * (1.0 + talent_stat(zapper, "nova_radius_pct")), float(special["reach"]),
					float(special["damage"]) * mult * (1.0 + talent_stat(zapper, "nova_damage_pct")),
					talent_stat(zapper, "nova_slow"))
		"markshots":
			get_node("Powers").call("marked_shots", special, player, aim, mult)
		"snare_trap":
			_trap_counter += 1
			# Thrown 2.2 m ahead, but never into or past a tree, rock or wall.
			var toss := 2.2
			var stop := scenery_hit(origin + LOW, aim, toss)
			if not stop.is_empty():
				toss = maxf(float(stop["distance"]) - 0.6, 0.0)
			var pos := WorldTerrain.snap(origin + aim * toss)
			var trapper := int(player.call("peer_id"))
			var trap := {"pos": pos, "radius": float(special["radius"]),
				"damage": float(special["damage"]) * mult * (1.0 + talent_stat(trapper, "trap_damage_pct")),
				"root": float(special["root"]) + talent_stat(trapper, "trap_root"),
				"splash": talent_stat(trapper, "trap_splash"),
				"until": _world_time + float(special["lifetime"]), "player": player}
			_traps[_trap_counter] = trap
			_fx_trap.rpc(_trap_counter, pos, true)
		"grove":
			var druid := int(player.call("peer_id"))
			var duration := float(special["duration"]) + talent_stat(druid, "grove_duration")
			var grove_radius := float(special["radius"]) * (1.0 + talent_stat(druid, "grove_radius_pct"))
			_groves.append({"pos": origin, "radius": grove_radius,
				"hps": float(special["heal_per_second"]) * (1.0 + talent_stat(druid, "grove_heal_pct")),
				"until": _world_time + duration, "tick": 0.0, "player": player,
				"guard": talent_stat(druid, "grove_guard") > 0.0, "revive": talent_stat(druid, "grove_revive") > 0.0,
				"thorns": talent_stat(druid, "grove_thorns"), "root": talent_stat(druid, "grove_root") > 0.0, "rooted": {}})
			_fx_grove.rpc(origin, grove_radius, duration)
			if talent_stat(druid, "spirit") > 0.0:
				spirits.call("summon", player)
		"plague":
			var necro := int(player.call("peer_id"))
			var radius := float(special["radius"]) * (1.0 + talent_stat(necro, "plague_radius_pct"))
			var dmg := float(special["damage"]) * mult * (1.0 + talent_stat(necro, "plague_damage_pct"))
			var center := WorldTerrain.snap(origin + aim * 2.2)
			get_node("Powers").call("_fx", "necro_plague", {"at": center, "radius": radius})
			var infected: Array[Node3D] = []
			for enemy: Node3D in get_enemies():
				if in_reach(enemy, center, radius) and clear_line(origin + CHEST, enemy):
					enemy.call("apply_slow", float(special["slow"]))
					_hit_enemy(enemy, dmg, player, (enemy.global_position - center).normalized() * 2.6, true, "spell_hit", true)
					if is_instance_valid(enemy) and bool(enemy.call("is_alive")):
						apply_decay(player, enemy, float(special["dps"]), float(special["duration"]))
						infected.append(enemy)
			# Espalha a corrupção para até `spread` inimigos próximos dos infectados
			var spread_left := int(special.get("spread", 4))
			for host_foe: Node3D in infected:
				if spread_left <= 0:
					break
				for other: Node3D in get_enemies():
					if spread_left <= 0:
						break
					if other not in infected and bool(other.call("is_alive")) and in_reach(other, host_foe.global_position, 4.5):
						apply_decay(player, other, float(special["dps"]) * 0.85, float(special["duration"]))
						other.call("apply_slow", float(special["slow"]) * 0.7)
						infected.append(other)
						spread_left -= 1
		_:
			if GameData.DruidData.is_form(style_of_player(player)):
				forms.call("special", special, player, aim, mult)


func technique_learning_problem(peer: int, at: Vector3) -> String:
	if not running or not waystone.call("has_checkpoint"):
		return "Restaure as Ruínas do Marco / Restore the Waystone Ruins"
	if bool(survival.call("status", peer)["technique"]):
		return "Técnica aprendida / Technique learned"
	if at.distance_to(GameData.HEARTH_POS) > 3.6:
		return "Volte à fogueira inicial / Return to the starting campfire"
	return ""


func note_evade(player: Node3D, action: String) -> void:
	if not multiplayer.is_server() or not running:
		return
	var class_id: String = player.get("class_id")
	if (class_id == "ranger" and action == "dodge_roll") or (class_id == "arcanist" and action == "dodge_blink"):
		_recent_evades[int(player.call("peer_id"))] = {"pos": player.global_position, "until": _world_time + 2.0}
	var peer := int(player.call("peer_id"))
	if style_of_player(player) == "guns":
		get_node("Sidearms").call("on_roll", player)
	if action == "dodge_blink" and talent_stat(peer, "blink_power") > 0.0:
		_ambush[peer] = _world_time + Talents.SMOKE_SECONDS
		if class_id == "necromancer":
			player.call("buff_from_server", "haste15", Talents.SMOKE_SECONDS)
	if talent_stat(peer, "smoke") > 0.0:
		_ambush[peer] = _world_time + Talents.SMOKE_SECONDS
		_fx_pixel.rpc(player.global_position + Vector3(0, 0.5, 0), "smoke")
		for enemy: Node3D in get_enemies():
			enemy.call("lose_player", player, 1.6)


@rpc("any_peer", "call_local", "reliable")
func request_technique(aim: Vector3, target := Vector3.INF) -> void:
	if not multiplayer.is_server() or not running or not aim.is_finite():
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := player_for_peer(peer)
	if player == null or not player.call("is_alive") or not survival.call("status", peer)["technique"]:
		return
	# cada forma do Druida tem a sua técnica e a sua recarga
	var slot := "%d:%s" % [peer, style_of(peer)] if player.get("class_id") == "druid" else str(peer)
	if _world_time < float(_technique_ready_at.get(slot, 0.0)):
		return
	var class_id: String = player.get("class_id")
	var evaded: Dictionary = _recent_evades.get(peer, {})
	if class_id in ["arcanist", "ranger"] and _world_time > float(evaded.get("until", -1.0)):
		return
	var cooldown: float = float(GameData.technique(class_id, style_of(peer))["cooldown"]) * (1.0 - talent_stat(peer, "technique_cd_pct"))
	_technique_ready_at[slot] = _world_time + cooldown
	_recent_evades.erase(peer)
	aim.y = 0.0
	aim = aim.normalized() if aim.length_squared() > 0.0001 else Vector3.FORWARD
	_cast_technique(class_id, player, aim, evaded, target)
	player.rpc_id(peer, "_technique_started", cooldown)


func _cast_technique(class_id: String, player: Node3D, aim: Vector3, evade: Dictionary, target := Vector3.INF) -> void:
	var origin := player.global_position
	match class_id:
		"guardian":
			if style_of_player(player) == "dual":
				var spent := spend_rhythm(player)
				player.call("heal_from_server", GameData.BREATH_HEAL[0] + GameData.BREATH_HEAL[1] * spent)
				get_node("Powers").call("_fx", "breath_heal", {"at": origin, "player": player.get_path(), "points": spent})
				return
			for ally: Node3D in get_tree().get_nodes_in_group("players"):
				var offset := ally.global_position - origin
				if ally.call("is_alive") and offset.length() <= 4.4 and aim.dot(offset) <= 0.45:
					ally.call("buff_from_server", "guard", 3.0)
			_fx_pixel.rpc(origin + Vector3.UP * 0.35, "brado")
			_fx_ring.rpc(origin, 4.4, Color("#e7b65a"))
			_fx_special_model.rpc("bastion", origin, aim, 4.4)
		"arcanist":
			var start: Vector3 = evade["pos"]
			if style_of_player(player) == "fire":
				get_node("Powers").call("burning_ground", start, 2.9, 7.0 * hero_damage_mult(player), 3.2, player)
				return
			if style_of_player(player) == "thunder":
				get_node("Powers").call("static_shock", start, 2.9, 14.0 * hero_damage_mult(player), player)
				return
			_frost_fields.append({"pos": start, "until": _world_time + 3.2})
			_fx_pixel.rpc(start + Vector3.UP * 0.24, "frost_nova")
			_fx_grove.rpc(start, 2.9, 3.2, Color("#80cffa"))
		"ranger":
			if style_of_player(player) == "guns":
				get_node("Sidearms").call("fill", player, GameData.HOT_SHOTS)
				get_node("Powers").call("_fx", "quickload", {"at": origin, "player": player.get_path()})
				return
			var reach := 15.0
			var elevated := origin + Vector3.UP * 1.05
			var shot := shot_direction(elevated, aim, target)
			var obstruction := scenery_hit(elevated, shot, reach)
			if not obstruction.is_empty():
				reach = float(obstruction["distance"])
				_fx_obstacle_impact(obstruction["position"], "arrow", reach / 26.0)
			var hit := _cast_ray(elevated, shot, reach)
			var travel := reach
			if hit != null:
				travel = maxf(_along_ray(elevated, shot, hit) - float(hit.get("radius")) * 0.5, 0.3)
				var damage := 44.0 * hero_damage_mult(player)
				_pending_hits.append({"time": _world_time + travel / 26.0, "enemy": hit, "damage": damage, "player": player,
					"splash": 0.0, "heal": 0.0, "knock": aim * 6.0, "projectile": "arrow", "big": true, "detonate": true})
			_fx_projectile.rpc("tower_arrow", elevated, shot, 26.0, travel)
			_fx_pixel.rpc(elevated + aim * 0.6, "ranger_mark")
		"druid":
			if GameData.DruidData.is_form(style_of_player(player)):
				forms.call("technique", player)
				return
			for enemy: Node3D in get_enemies():
				if enemy.global_position.distance_to(origin) <= 4.1 and clear_line(origin + LOW, enemy):
					enemy.call("apply_root", 2.1)
			_groves.append({"pos": origin, "radius": 4.1, "hps": 7.0, "until": _world_time + 3.0, "tick": 0.0})
			_fx_pixel.rpc(origin + Vector3.UP * 0.2, "grove")
			_fx_pixel.rpc(origin + Vector3.UP * 0.05, "roots")
			_fx_grove.rpc(origin, 4.1, 3.0)
		"necromancer":
			var peer := int(player.call("peer_id"))
			var heal := 24.0 * (1.0 + talent_stat(peer, "drain_heal_pct"))
			player.call("heal_from_server", heal)
			minions.call("renew_all", peer)
			get_node("Powers").call("_fx", "necro_pact", {"at": origin, "radius": 4.5})
			for enemy: Node3D in get_enemies():
				if enemy.global_position.distance_to(origin) <= 4.5 and clear_line(origin + LOW, enemy):
					enemy.call("apply_slow", 2.5)
					accelerate_decay(player, enemy, 1.0)


func _process_frost_fields() -> void:
	if _frost_fields.is_empty():
		return
	var enemies := get_enemies()
	for i in range(_frost_fields.size() - 1, -1, -1):
		var field := _frost_fields[i]
		if _world_time >= float(field["until"]):
			_frost_fields.remove_at(i)
			continue
		for enemy: Node3D in enemies:
			if in_reach(enemy, field["pos"], 2.9) and clear_line(field["pos"] + LOW, enemy):
				enemy.call("apply_slow", 0.7)


func _process_traps() -> void:
	for id in _traps.keys():
		var trap: Dictionary = _traps[id]
		var triggered := false
		for enemy: Node3D in get_enemies():
			if in_reach(enemy, trap["pos"], float(trap["radius"]) - 0.3) and clear_line(trap["pos"] + LOW, enemy):
				triggered = true
				break
		if triggered:
			var reach := float(trap["radius"]) + 0.8 + float(trap.get("splash", 0.0))
			_fx_ring.rpc(trap["pos"], reach - 0.2, Color(0.9, 0.75, 0.4, 0.9))
			_fx_pixel.rpc(trap["pos"] + Vector3(0, 0.35, 0), "trap_snap")
			var owner_player: Node3D = trap["player"] if is_instance_valid(trap["player"]) else null
			for enemy: Node3D in get_enemies():
				if in_reach(enemy, trap["pos"], reach - 0.2) and clear_line(trap["pos"] + LOW, enemy):
					enemy.call("apply_root", float(trap["root"]))
					_hit_enemy(enemy, float(trap["damage"]), owner_player, Vector3.ZERO, false, "", true)
		if triggered or _world_time >= float(trap["until"]):
			_traps.erase(id)
			_fx_trap.rpc(id, trap["pos"], false)


func _process_groves(delta: float) -> void:
	var remaining: Array = []
	for grove: Dictionary in _groves:
		grove["tick"] = float(grove["tick"]) - delta
		if grove["tick"] <= 0.0:
			grove["tick"] = 0.5
			for player: Node3D in get_tree().get_nodes_in_group("players"):
				if player.global_position.distance_to(grove["pos"]) > float(grove["radius"]):
					continue
				if player.call("is_alive"):
					player.call("heal_from_server", float(grove["hps"]) * 0.5)
					if grove.get("guard", false):
						player.call("buff_from_server", "guard", 0.6)
				elif grove.get("revive", false) and bool(player.get("downed")):
					player.rpc_id(player.get_multiplayer_authority(), "revive")
			_grove_on_enemies(grove)
		if _world_time < float(grove["until"]):
			remaining.append(grove)
	_groves = remaining


# --- Objectives (evaluated on every peer from the synced state) ------------------------

func evaluate_objectives() -> Array:
	var plan := GameData.day_plan(day)
	var out: Array = []
	var objectives: Array = plan["objectives"]
	if expedition:
		var mission: Dictionary = campaign.call("current_mission")
		objectives = mission.get("objectives", []) if not mission.is_empty() else GameData.EXPLORATION_GOALS
	for objective: Dictionary in objectives:
		var done := false
		var progress := ""
		match str(objective["type"]):
			"collect":
				var have := int(collected.get(objective["resource"], 0))
				var need := int(objective["amount"])
				done = have >= need
				progress = "%d/%d" % [mini(have, need), need]
			"campfire":
				done = structures.size() > 1
			"craft":
				var need := int(objective.get("count", 1))
				done = crafted_count() >= need
				progress = "%d/%d" % [mini(crafted_count(), need), need]
			"boss":
				done = boss_defeated
			"gear":
				for peer: int in _counted_peers():
					if owns_gear(peer, objective["item"]):
						done = true
						break
			"survive":
				done = phase == "dawn"
				progress = "noite / night" if phase == "night" else ""
			"waystone":
				done = bool(waystone.call("has_checkpoint"))
			"met":
				var need := int(objective.get("count", 1))
				var met := int(quests.call("people_met"))
				done = met >= need
				progress = "%d/%d" % [mini(met, need), need]
			"hunt":
				var need := int(objective.get("count", 1))
				var slain := int(quests.call("total_kills"))
				done = slain >= need
				progress = "%d/%d" % [mini(slain, need), need]
			"kill":
				done = int((quests.get("kills") as Dictionary).get(objective["kind"], 0)) > 0
			"weapon":
				for peer: int in _counted_peers():
					for item: String in gear.get(peer, []):
						done = done or GameData.RECIPES.get(item, {}).get("slot", "") == "weapon"
			"mage":
				done = int(quests.get("mage_stage")) >= int(objective["stage"])
			"side":
				var at_stage := int((quests.get("side_quest_stage") as Dictionary).get(objective["quest"], 0))
				done = at_stage >= 3
				if at_stage == 0 and not str(quests.call("level_problem", objective["quest"], self)).is_empty():
					progress = "nível %d/%d" % [level_of(multiplayer.get_unique_id()), int(quests.SIDE_QUESTS[objective["quest"]]["level"])]
			"captain":
				done = int(quests.get("captain")) >= 2
			"cave":
				done = str(caves.call("status", objective["cave"])) != "held"
			"territory":
				done = str(territories.call("status", objective["territory"])) != "held"
			"flag":
				done = bool(campaign.call("has_flag", str(objective.get("flag", ""))))
		var entry := {"text": objective["text"], "done": done, "progress": progress, "type": objective["type"]}
		# Keep the routing data with the evaluated objective. The HUD only needs
		# text/progress, while the minimap uses these fields to point to the next
		# useful place instead of showing a marker with no destination.
		for key: String in ["resource", "amount", "kind", "count", "item", "flag", "quest", "cave", "territory"]:
			if objective.has(key):
				entry[key] = objective[key]
		out.append(entry)
	return out


func _check_objectives() -> void:
	if expedition and _advance_campaign():
		return
	var list := evaluate_objectives()
	for i in list.size():
		var objective: Dictionary = list[i]
		if objective["done"] and not _done_objectives.has(i) and objective["type"] != "survive":
			_done_objectives[i] = true
			tell("objective", "Objetivo concluído: %s" % str(objective["text"]).split(" / ")[0])


## Anfitrião: passa para a próxima missão da campanha quando todos os objetivos
## da atual estão feitos (ou ela ainda é "pending"). Num mundo antigo, várias
## missões já cumpridas passam de uma vez. Devolve true se a missão mudou.
func _advance_campaign() -> bool:
	if not multiplayer.is_server() or not running:
		return false
	var before := [campaign.get("chapter"), campaign.get("step")]
	var outro := ""
	var finished := ""
	var guard := 0
	while guard < Campaign.MAX_STEP:
		guard += 1
		var mission: Dictionary = campaign.call("current_mission")
		if mission.is_empty():
			var following := str(campaign.call("next_chapter"))
			if following.is_empty():
				break
			campaign.call("set_chapter", following)
			continue
		if not bool(mission.get("pending", false)):
			var objectives: Array = mission.get("objectives", [])
			if objectives.is_empty():
				break
			var all_done := true
			for objective: Dictionary in evaluate_objectives():
				all_done = all_done and bool(objective["done"])
			if not all_done:
				break
			grant_xp(int(mission.get("xp", 0)))
			if mission.has("flag"):
				campaign.call("set_flag", str(mission["flag"]))
			if mission.has("guardian"):
				campaign.call("set_guardian", str(mission["guardian"]), "freed")
			outro = str(mission.get("outro", ""))
			finished = str(mission["title"])
		campaign.call("set_step", int(campaign.get("step")) + 1)
	if [campaign.get("chapter"), campaign.get("step")] == before:
		return false
	_done_objectives.clear()
	var next: Dictionary = campaign.call("current_mission")
	# Um aviso só: a fala de encerramento, se houver, senão a próxima missão.
	if not outro.is_empty():
		tell("campaign", "Missão concluída: %s / %s" % [finished, outro])
	elif not next.is_empty():
		tell("campaign", "Nova missão: %s / %s" % [str(next["title"]), str(next.get("intro", ""))])
	elif not finished.is_empty():
		tell("campaign", "Missão concluída: %s" % finished)
	_dirty = true
	return true


## O que se ouve quando um chefe da história cai, depois do aviso da vitória.
func _last_words(kind: String, peers: Array) -> void:
	if not SnowStory.LAST_WORDS.has(kind):
		return
	var words: Array = SnowStory.LAST_WORDS[kind]
	for peer: int in peers:
		_actor = peer
		if int((quests.get("side_quest_stage") as Dictionary).get(words[0], 0)) < 3:
			get_tree().create_timer(4.0).timeout.connect(func() -> void:
				var was: int = _actor
				_actor = peer
				tell("campaign", "%s / %s" % [words[1], words[2]])
				_actor = was)
	_actor = 0


## Encontro que só existe depois de uma missão ("after"): vale a de quem está por perto.
func _story_reached(id: String, pos: Vector3) -> bool:
	var was: int = _actor
	var reached := false
	for peer: int in progress:
		var who: Node3D = player_for_peer(peer)
		if who != null and who.global_position.distance_to(pos) < GameData.WILD_ACTIVATION_RADIUS:
			_actor = peer
			reached = reached or int((quests.get("side_quest_stage") as Dictionary).get(id, 0)) >= 3
	_actor = was
	return reached


## Verdadeiro quando o Dragão Vermelho já caiu e a Passagem Gélida ao norte está destrancada.
func is_north_pass_open() -> bool:
	if campaign != null and (bool(campaign.call("has_flag", "north_pass_open")) or str(campaign.call("guardian_state", "earth")) == "freed"):
		return true
	return quests != null and int((quests.get("kills") as Dictionary).get("red_dragon", 0)) > 0


# --- Sync -------------------------------------------------------------------------

func _state_dict() -> Dictionary:
	return {
		"day": day, "phase": phase, "phase_time": phase_time, "phase_length": phase_length,
		"running": running, "stash": stash, "collected": collected, "structures": structures,
		"hearth_hp": hearth_hp, "hearth_max": hearth_max, "boss_defeated": boss_defeated, "gear": gear,
		"equipped_armor": equipped_armor, "equipped_gear": equipped_gear, "gear_upgrades": gear_upgrades, "gear_enchants": gear_enchants, "power_bar": power_bar, "buffs": buffs, "progress": progress,
		"raid_target": raid_target, "raid_origin": _raid_origin, "resting": resting,
	}


@rpc("authority", "call_local", "reliable")
func _sync_state(state: Dictionary) -> void:
	day = int(state["day"])
	phase = str(state["phase"])
	phase_time = float(state["phase_time"])
	phase_length = float(state["phase_length"])
	running = bool(state["running"])
	stash = state["stash"]
	collected = state["collected"]
	structures = state["structures"]
	hearth_hp = float(state["hearth_hp"])
	hearth_max = float(state["hearth_max"])
	boss_defeated = bool(state["boss_defeated"])
	gear = state.get("gear", {})
	equipped_armor = state.get("equipped_armor", {})
	equipped_gear = state.get("equipped_gear", {})
	gear_upgrades = state.get("gear_upgrades", {})
	gear_enchants = state.get("gear_enchants", {})
	power_bar = state.get("power_bar", {})
	buffs = state.get("buffs", {})
	progress = state.get("progress", {})
	raid_target = state.get("raid_target", "")
	resting = state.get("resting", [])
	_raid_origin = state.get("raid_origin", Vector3.ZERO)
	_update_rift_positions()
	_apply_state_visuals()
	state_changed.emit()


@rpc("authority", "call_remote", "unreliable_ordered")
func _sync_clock(new_phase: String, time_in_phase: float, length: float, new_day: int) -> void:
	phase = new_phase
	phase_time = time_in_phase
	phase_length = length
	day = new_day


@rpc("authority", "call_remote", "reliable")
func _sync_resources(states: Dictionary) -> void:
	var changed_only := bool(states.get("_changed_only", false))
	for node: Node in get_tree().get_nodes_in_group("resource_nodes"):
		var key: String = node.call("state_key")
		if states.has(key):
			if states[key] != node.call("state"):
				node.call("apply_state", states[key])
		elif changed_only and (node.get("depleted") or node.get("hits_left") != node.get("max_hits")):
			# Ao reconectar, algo colhido na sessão anterior pode ter renascido.
			node.call("apply_state", [node.get("max_hits"), false])


@rpc("authority", "call_remote", "reliable")
func _sync_wilds(depleted_keys: Array) -> void:
	var wilds := get_tree().get_first_node_in_group("wilds")
	if wilds != null and wilds.has_method("apply_depleted"):
		wilds.call("apply_depleted", depleted_keys)


func _apply_state_visuals() -> void:
	# Structures come and go with the synced dictionary (same ids on every peer).
	for id: String in _sites.keys():
		if not structures.has(id):
			(_sites[id] as Node).queue_free()
			_sites.erase(id)
	for id: String in structures:
		if _sites.has(id) and _sites[id].data.get("lit", 0) != structures[id].get("lit", 0):
			(_sites[id] as Node).queue_free()   # o dono acendeu outra em outro lugar
			_sites.erase(id)
		if not _sites.has(id):
			var site: Node3D = FireSite.new()
			_sites_root.add_child(site)
			site.call("setup", id, GameData.structure_data(structures[id]), self)
			_sites[id] = site
	if _campfire != null and _campfire.has_method("set_state"):
		_campfire.call("set_state", hearth_hp / maxf(hearth_max, 1.0), true)


@rpc("authority", "call_local", "reliable")
func _rpc_event(kind: String, text: String) -> void:
	event_raised.emit(kind, text)
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("event", kind, text)


@rpc("authority", "call_local", "reliable")
func _rpc_rifts(open: bool) -> void:
	for rift: Node in _rifts:
		rift.call("set_open", open)


func _update_rift_positions() -> void:
	for i in _rifts.size():
		var target := GameData.RIFTS[i] if raid_target.is_empty() else _raid_origin + GameData.RIFTS[i] * 0.66
		_rifts[i].position = WorldTerrain.snap(target)


func rift_positions() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for rift: Node3D in _rifts:
		result.append(rift.global_position)
	return result


# --- FX RPCs (all peers) ---------------------------------------------------------------

@rpc("authority", "call_local", "unreliable")
func _fx_text(pos: Vector3, text: String, color_key: String) -> void:
	if NetworkManager.serving:
		return
	var color: Color = GameData.RESOURCES.get(color_key, {}).get("color", Fx.COLORS.get(color_key, Color.WHITE))
	var crit := text.begins_with("CRÍTICO")
	Fx.floating_text(_fx_root, pos, text, color, 54 if crit else (40 if color_key == "damage" else 34), 1.9 if crit else (1.4 if color_key == "damage" else 1.0))


var _impact_frame := -1
var _impact_count := 0
var _impact_targets := {}


## Pixel impact on every peer; only the attacker's own screen gets hit-stop and,
## on the combo finisher, a small shake. Game time is never scaled.
@rpc("authority", "call_local", "unreliable")
func _fx_hit(pos: Vector3, big: bool, attacker: NodePath, kind := "") -> void:
	if NetworkManager.serving:
		return
	var fx_name := kind if not kind.is_empty() else ("impact_big" if big else "impact")
	var node := get_node_or_null(attacker) if not attacker.is_empty() else null
	# Sparks and fragments fly on through the target, away from the attacker.
	var through := Vector3.ZERO
	if node is Node3D:
		through = pos - (node as Node3D).global_position
		through.y = 0.0
		through = through.normalized() if through.length_squared() > 0.0001 else Vector3.ZERO
	var frame := Engine.get_process_frames()
	if frame != _impact_frame:
		_impact_frame = frame
		_impact_count = 0
		_impact_targets.clear()
	_impact_count += 1
	# Preserve o primeiro plano. Os demais alvos ainda recebem faíscas, número e reação.
	var full := _impact_count <= 3
	if full:
		PixelFx.emit(_fx_root, pos, fx_name, through)
	elif OrganicFx.enabled:
		var tone: Array = OrganicFx.IMPACTS.get(fx_name, {}).get("sparks", [0, "ffe7a8"])
		OrganicFx.sparks(_fx_root, pos, through, Color(str(tone[1])), 5 if big else 3)
	var struck := _feel_hit(pos, through, big, kind.is_empty())
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and full:
		sm.call("hit", kind, str(struck.get("kind")) if struck != null else "", pos, big)
	if full and big and not kind.is_empty() and OrganicFx.enabled:
		# A critical ranged hit still gets the heavy layers on top of its own.
		OrganicFx.impact(_fx_root, pos, "impact_big", through)
	if node == null or not node.is_multiplayer_authority():
		return
	var avatar: Variant = node.get("avatar")
	var melee := kind.is_empty() and (str(node.get("class_id")) == "guardian" or str(node.get("form")) in ["tiger", "bear", "gorilla", "elephant"])
	if avatar != null:
		# o golpe corpo a corpo "trava" um instante no acerto; o tiro não segura quem atirou
		var stop := 0.0
		if melee:
			stop = 0.13 if big else 0.08
		elif big:
			stop = 0.05
		if stop > 0.0:
			avatar.call("hit_stop", stop)
			if node.get("beast") != null:
				node.get("beast").call("hit_stop", stop)
	ImpactFeel.dealt(get_tree(), through, big, melee)


## Quem levou o golpe sente: trava um instante, pisca e vai para o lado do golpe.
func _feel_hit(pos: Vector3, way: Vector3, big: bool, steel: bool) -> Node3D:
	var struck: Node3D = null
	var best := 1.0
	# Indexe uma vez por quadro de impacto. Um golpe de área pode atingir dezenas.
	if _impact_targets.is_empty():
		for enemy: Node3D in get_enemies():
			var key := Vector2i(floori(enemy.global_position.x / 4.0), floori(enemy.global_position.z / 4.0))
			_impact_targets.get_or_add(key, []).append(enemy)
	var center := pos - Vector3(0, 0.65, 0)
	for x in range(floori((pos.x - 1.0) / 4.0), floori((pos.x + 1.0) / 4.0) + 1):
		for z in range(floori((pos.z - 1.0) / 4.0), floori((pos.z + 1.0) / 4.0) + 1):
			for enemy: Node3D in _impact_targets.get(Vector2i(x, z), []):
				if not is_instance_valid(enemy) or not enemy.is_inside_tree() or not enemy.call("is_alive"):
					continue
				var gap := enemy.global_position.distance_squared_to(center)
				if gap < best:
					best = gap
					struck = enemy
	if struck != null:
		struck.call("feel_hit", way, (0.15 if big else 0.09) if steel else (0.07 if big else 0.03), 1.6 if big else 1.0)
	return struck


@rpc("authority", "call_local", "unreliable")
func _fx_pixel(pos: Vector3, kind: String) -> void:
	if NetworkManager.serving:
		return
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("effect", kind, pos)
	if kind.begins_with("snd_"):      # só som, sem imagem
		return
	PixelFx.emit(_fx_root, pos, kind)
	if kind == "boss_death":
		get_tree().call_group("game_camera", "shake", 0.7)
	elif kind == "smoke":
		PowerModels.shadow_vortex_burst(_fx_root, pos)
	elif kind == "bear":
		PowerModels.druid_bear_burst(_fx_root, pos)
	elif kind == "trap_snap":
		PowerModels.hunter_trap_snap(_fx_root, pos, 2.4)


@rpc("authority", "call_local", "unreliable")
func _fx_special_model(kind: String, pos: Vector3, aim: Vector3, radius: float) -> void:
	if NetworkManager.serving:
		return
	if _fx_root == null or not _fx_root.is_inside_tree():
		return
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("effect", kind, pos)
	match kind:
		"war_cry":
			PowerModels.war_crest_burst(_fx_root, pos, radius)
		"frost_nova":
			PowerModels.frost_nova_sphere(_fx_root, pos, radius)
		"bastion":
			PowerModels.aegis_bastion(_fx_root, pos, aim, radius)


@rpc("authority", "call_local", "unreliable")
func _fx_burst(pos: Vector3, color: Color, amount: int, speed: float) -> void:
	if NetworkManager.serving:
		return
	Fx.burst(_fx_root, pos, color, amount, speed)


@rpc("authority", "call_local", "unreliable")
func _fx_ring(pos: Vector3, radius: float, color: Color) -> void:
	if NetworkManager.serving:
		return
	Fx.ring(_fx_root, pos, radius, color)


@rpc("authority", "call_local", "unreliable")
func _fx_slash(pos: Vector3, yaw: float, reach: float, flip: bool, finisher := false, style := "guardian") -> void:
	if NetworkManager.serving:
		return
	Fx.slash(_fx_root, pos, yaw, reach, Color(1.0, 0.95, 0.8, 0.75), flip, style, finisher)


## Golpes de basics.gd (basic_fx.gd).
@rpc("authority", "call_local", "unreliable")
func _fx_basic(what: String, pos: Vector3, yaw: float, reach: float, to: Vector3) -> void:
	if NetworkManager.serving:
		return
	BasicFx.play(_fx_root, what, pos, yaw, reach, to)
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("basic", what, pos)


@rpc("authority", "call_local", "reliable")
func _fx_enemy_death(enemy_name: String, blow_dir: Vector3, is_boss: bool) -> void:
	if NetworkManager.serving:
		return
	var enemy := _enemies_root.get_node_or_null(enemy_name) as Node3D
	if enemy == null:
		return
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("creature", str(enemy.get("kind")), "death", enemy.global_position)
	EnemyCorpse.spawn(_fx_root, enemy, GameData.base_kind(str(enemy.get("kind"))), blow_dir, is_boss)


func _fx_projectile_minion(kind: String, origin: Vector3, dir: Vector3, speed: float, reach: float) -> void:
	_fx_projectile.rpc(kind, origin, dir, speed, reach, 0)


@rpc("authority", "call_local", "unreliable")
func _fx_projectile(kind: String, origin: Vector3, dir: Vector3, speed: float, reach: float, id := 0) -> void:
	if NetworkManager.serving:
		return
	var node := Fx.projectile(_fx_root, kind, origin, dir, speed, reach)
	if id > 0 and node != null:
		_shot_fx[id] = node
		node.tree_exited.connect(func() -> void: _shot_fx.erase(id))


## A shot hit its mob: its visual stops at `at` instead of flying on through.
@rpc("authority", "call_local", "reliable")
func _fx_projectile_end(id: int, at: Vector3) -> void:
	var node: Variant = _shot_fx.get(id)
	if node is Node3D and is_instance_valid(node):
		(node as Node3D).global_position = at
		(node as Node3D).queue_free()
	_shot_fx.erase(id)


@rpc("authority", "call_local", "reliable")
func _fx_trap(id: int, pos: Vector3, show: bool) -> void:
	if show:
		var sm := get_node_or_null("/root/SoundManager")
		if sm != null:
			sm.call("play_3d", "trap_set", pos, 22.0)
		var trap := LowPoly.group("Trap%d" % id, _fx_root, pos)
		if PowerModels.attach_hunter_trap(trap) == null:
			var iron := LowPoly.material("#4b4f55", 0.4)
			LowPoly.loft(trap, iron, [Vector4(0.0, 0.42, 0.42, 0), Vector4(0.05, 0.42, 0.42, 0)], 10)
			for i in 10:
				var a := i * TAU / 10.0
				LowPoly.limb(trap, iron, Vector3(cos(a) * 0.4, 0.04, sin(a) * 0.4), Vector3(cos(a) * 0.3, 0.22, sin(a) * 0.3), 0.03, 0.005, 4)
		Telegraph.spawn(trap, "circle", pos, 0.0, {"radius": 1.7}, 0.4, true)
		_trap_visuals[id] = trap
	elif _trap_visuals.has(id):
		if is_instance_valid(_trap_visuals[id]):
			_trap_visuals[id].queue_free()
		_trap_visuals.erase(id)


@rpc("authority", "call_local", "reliable")
func _fx_grove(pos: Vector3, radius: float, duration: float, color := Color(0.56, 0.86, 0.38, 0.9)) -> void:
	Telegraph.spawn(_fx_root, "circle", pos, 0.0, {"radius": radius, "color": color}, duration, true)
	var frost := color.b > color.g
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("play_3d", "frozen" if frost else "leaves", pos, 26.0, 2.0)
	if frost:
		for i in 5:
			var ang := TAU * i / 5.0
			PowerModels.ice_spire_burst(_fx_root, pos + Vector3(cos(ang), 0.0, sin(ang)) * (radius * 0.72), 0.72, duration)
	else:
		PowerModels.druid_grove_fx(_fx_root, pos, radius, duration)
	for i in int(duration * 2.0):
		get_tree().create_timer(i * 0.5).timeout.connect(func() -> void:
			if not running or not is_instance_valid(_fx_root):
				return
			PixelFx.emit(_fx_root, pos + Vector3(randf_range(-1.4, 1.4), 0.15, randf_range(-1.4, 1.4)), "blink" if frost else "grove")
		)
	Fx.ring(_fx_root, pos, radius, color, 0.7)


# --- Levels and powers (scripts/game/talents.gd) ---------------------------------

func player_class(peer_id: int) -> String:
	return str(NetworkManager.get_player_info(peer_id).get("character", {}).get("class", ""))


## Estilo em uso (GameData.CLASS_STYLES): elemento do mago, caminho do druida ou arma na mão.
func style_of(peer_id: int) -> String:
	if player_class(peer_id) == "druid":
		var form := "" if _formless or forms == null else str(forms.call("form_of", peer_id))
		return form if not form.is_empty() else human_style_of(peer_id)
	return GameData.clean_style(player_class(peer_id), str(progress.get(peer_id, {}).get("style", "")))


## Estilo humano salvo do personagem (ignora forma animal ativa do Druida).
func human_style_of(peer_id: int) -> String:
	return GameData.clean_style(player_class(peer_id), str(progress.get(peer_id, {}).get("style", "")))


func style_of_player(player: Node3D) -> String:
	return GameData.clean_style(str(player.get("class_id")), style_of(int(player.call("peer_id"))))


## O personagem já aprendeu este estilo com o mestre (masteries.gd)?
func style_known(peer_id: int, style: String) -> bool:
	return Masteries.has_style(self, peer_id, style)


func learn_style(peer_id: int, style: String) -> void:
	if not progress.has(peer_id) or style_known(peer_id, style):
		return
	if not progress[peer_id].has("mastery"):
		progress[peer_id]["mastery"] = {"styles": [], "quests": {}}
	progress[peer_id]["mastery"]["styles"].append(style)
	_dirty = true


## Troca o estilo guardando a barra 1 a 5 do anterior e trazendo a do novo.
func set_style(peer: int, style: String) -> void:
	var class_id := player_class(peer)
	if class_id == "druid" and forms != null and not str(forms.call("form_of", peer)).is_empty():
		forms.call("release", peer)
	var old := human_style_of(peer)
	style = GameData.clean_style(class_id, style)
	if style == old or not progress.has(peer):
		return
	var bars: Dictionary = (progress[peer].get("style_bars", {}) as Dictionary).duplicate(true)
	bars[old] = equipped_powers(peer, class_id).duplicate()
	progress[peer]["style"] = style
	var kept: Variant = bars.get(style)
	bars.erase(style)
	progress[peer]["style_bars"] = bars
	power_bar[peer] = (kept as Array).duplicate() if kept is Array and (kept as Array).size() == 5 else _default_power_bar(peer, class_id)
	# poderes liberados enquanto o estilo estava fora de uso entram nos lugares vazios
	for power: Variant in _default_power_bar(peer, class_id):
		var free: int = (power_bar[peer] as Array).find("")
		if free >= 0 and not (power_bar[peer] as Array).has(power):
			power_bar[peer][free] = power
	_dirty = true
	if autosave:
		save_character(peer)


func style_problem(peer_id: int, style: String, at: Vector3) -> String:
	if not running or not progress.has(peer_id):
		return "Sem partida / No session"
	var class_id := player_class(peer_id)
	if class_id not in ["arcanist", "druid"] or GameData.clean_style(class_id, style) != style or GameData.DruidData.is_form(style):
		return "?"           # elemento do Arcanista e caminho do Druida trocam na fogueira; o do Guardião vem da arma
	if human_style_of(peer_id) == style:
		return "Já está em uso / Already active"
	if not style_known(peer_id, style):
		return Masteries.style_problem(self, peer_id, style)
	if not is_gm_account(peer_id) and class_id != "druid":      # o Druida alterna livre depois de aprender
		if at.distance_to(GameData.HEARTH_POS) > Talents.RESPEC_RADIUS:
			return "Volte à fogueira inicial / Return to the starting campfire"
		if not can_afford(GameData.STYLE_COST):
			return "Faltam %d de essência / Need %d essence" % [GameData.STYLE_COST["essence"], GameData.STYLE_COST["essence"]]
	return ""


@rpc("any_peer", "call_local", "reliable")
func request_style(style: String) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := player_for_peer(peer)
	if player == null or not player.call("is_alive") or not style_problem(peer, style, player.global_position).is_empty():
		return
	if not is_gm_account(peer) and player_class(peer) != "druid":
		_pay(GameData.STYLE_COST)
	set_style(peer, style)
	var info: Dictionary = GameData.STYLE_INFO[style]
	_fx_burst.rpc(player.global_position + Vector3(0, 0.8, 0), info["color"], 24, 3.4)
	_fx_ring.rpc(player.global_position, 1.8, info["color"])


# --- Tecla H: alternar o jeito de lutar -------------------------------------------------
# Arcanista: os dois elementos que ele leva. Druida: Bosque e Feras Primais. Guardião e
# Patrulheiro: a última arma usada do outro jeito, porque neles quem manda é a arma.

var _swap_at := {}      # peer -> quando pode alternar de novo


static func _clean_second(class_id: String, raw: Variant) -> String:
	return raw if class_id == "arcanist" and raw is String and (GameData.CLASS_STYLES["arcanist"] as Array).has(raw) else ""


static func _clean_swap_gear(class_id: String, raw: Variant) -> Dictionary:
	var out := {}
	if raw is Dictionary and class_id in ["guardian", "ranger"]:
		for style: String in GameData.CLASS_STYLES[class_id]:
			var item: Variant = (raw as Dictionary).get(style)
			if item is String and (item == "" or GameData.RECIPES.has(item)):
				out[style] = item
	return out


## O segundo elemento do Arcanista ("" = ainda não escolheu).
func second_element(peer_id: int) -> String:
	var kept := str(progress.get(peer_id, {}).get("second", ""))
	return "" if kept == human_style_of(peer_id) else kept


## Por que não dá para levar este como segundo elemento ("" = pode). O primeiro é de graça, em
## qualquer lugar; trocar depois é na fogueira inicial.
func second_problem(peer_id: int, element: String, at: Vector3) -> String:
	if not running or not progress.has(peer_id) or _clean_second(player_class(peer_id), element).is_empty():
		return "?"
	if level_of(peer_id) < GameData.SECOND_ELEMENT_LEVEL:
		return "Segundo elemento: nível %d / Second element: level %d" % [GameData.SECOND_ELEMENT_LEVEL, GameData.SECOND_ELEMENT_LEVEL]
	var now := second_element(peer_id)
	if element == human_style_of(peer_id) or element == now:
		return "Você já leva este / You already carry this one"
	if now.is_empty() or is_gm_account(peer_id):
		return ""
	if at.distance_to(GameData.HEARTH_POS) > Talents.RESPEC_RADIUS:
		return "Volte à fogueira inicial / Return to the starting campfire"
	if not can_afford(GameData.STYLE_COST):
		return "Faltam %d de essência / Need %d essence" % [GameData.STYLE_COST["essence"], GameData.STYLE_COST["essence"]]
	return ""


@rpc("any_peer", "call_local", "reliable")
func request_second(element: String) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := player_for_peer(peer)
	if player == null or not player.call("is_alive") or not second_problem(peer, element, player.global_position).is_empty():
		return
	if not second_element(peer).is_empty() and not is_gm_account(peer):
		_pay(GameData.STYLE_COST)
	progress[peer]["second"] = element
	_dirty = true
	if autosave:
		save_character(peer)


## Para qual estilo a tecla H leva agora ("" = nenhum ainda).
func swap_target(peer_id: int) -> String:
	if not progress.has(peer_id):
		return ""
	var now := human_style_of(peer_id)
	match player_class(peer_id):
		"arcanist":
			return second_element(peer_id) if level_of(peer_id) >= GameData.SECOND_ELEMENT_LEVEL else ""
		"druid":
			var other := "grove" if now == "primal" else "primal"
			return other if other == "grove" or style_known(peer_id, other) else ""
		"guardian":
			return "shield" if now == "dual" else ("" if _swap_item(peer_id, "dual").is_empty() else "dual")
		"ranger":
			return "bow" if now == "guns" else ("" if _swap_item(peer_id, "guns").is_empty() else "guns")
	return ""


## A peça que põe o Guardião ou o Patrulheiro neste estilo: a última usada ou a melhor da mochila.
func _swap_item(peer_id: int, style: String) -> String:
	var slot := "shield" if style in ["shield", "dual"] else "weapon"
	var options: Array = [str((progress[peer_id].get("swap_gear", {}) as Dictionary).get(style, ""))]
	if style == "dual":
		options.append_array(GameData.OFFHAND_ITEMS)
	else:
		options.append_array(GameData.slot_items(slot))
	options = [options[0]] + options.slice(1).filter(func(id: String) -> bool: return has_gear(peer_id, id))
	var right := equipped_item(peer_id, "weapon")
	var best := ""
	var best_tier := -1
	for i in options.size():
		var item := str(options[i])
		if item.is_empty() or not has_gear(peer_id, item) or not _fits_class(peer_id, slot, item):
			continue
		if GameData.is_offhand(item) != (style == "dual") and slot == "shield" or (style == "dual" and item == right):
			continue
		if slot == "weapon" and GameData.gun_kind(item).is_empty() == (style == "guns"):
			continue
		if i == 0:
			return item
		var tier := int(GameData.RECIPES[item].get("tier", 0))
		if tier >= best_tier:
			best = item
			best_tier = tier
	return best


## Por que H não troca agora ("" = pode).
func swap_problem(peer_id: int) -> String:
	if not running or not progress.has(peer_id):
		return "Sem partida / No session"
	var class_id := player_class(peer_id)
	if class_id == "necromancer":
		return "O Necromante ainda não tem um segundo caminho / The Necromancer has no second path yet"
	if not swap_target(peer_id).is_empty():
		return ""
	match class_id:
		"arcanist":
			if level_of(peer_id) < GameData.SECOND_ELEMENT_LEVEL:
				return "Segundo elemento: nível %d / Second element: level %d" % [GameData.SECOND_ELEMENT_LEVEL, GameData.SECOND_ELEMENT_LEVEL]
			return "Escolha o segundo elemento em Poderes (P) / Pick your second element in Powers (P)"
		"druid":
			return Masteries.style_problem(self, peer_id, "primal")
		"guardian":
			if level_of(peer_id) < GameData.OFFHAND_LEVEL:
				return "Duas espadas: nível %d / Twin blades: level %d" % [GameData.OFFHAND_LEVEL, GameData.OFFHAND_LEVEL]
			return "Falta uma segunda espada na mochila / You need a second sword in your bag" if style_known(peer_id, "dual") else Masteries.style_problem(self, peer_id, "dual")
		"ranger":
			if level_of(peer_id) < GameData.GUNS_LEVEL:
				return "Armas duplas: nível %d / Twin sidearms: level %d" % [GameData.GUNS_LEVEL, GameData.GUNS_LEVEL]
			return "Faltam garruchas ou minibestas na mochila / You need pistols or hand crossbows in your bag" if style_known(peer_id, "guns") else Masteries.style_problem(self, peer_id, "guns")
	return "?"


@rpc("any_peer", "call_local", "reliable")
func request_swap_style() -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := player_for_peer(peer)
	if player == null or not player.call("is_alive") or _world_time < float(_swap_at.get(peer, -100.0)):
		return
	var problem := swap_problem(peer)
	if not problem.is_empty():
		_rpc_event.rpc_id(peer, "warning", problem)
		return
	var old := human_style_of(peer)
	var target := swap_target(peer)
	match player_class(peer):
		"guardian", "ranger":
			_equip(peer, "shield" if player_class(peer) == "guardian" else "weapon", _swap_item(peer, target))
		"arcanist":
			set_style(peer, target)
			progress[peer]["second"] = old
		"druid":
			if str(forms.call("form_of", peer)).is_empty():
				set_style(peer, target)
			else:
				problem = str(forms.call("twin_problem", peer, player))
				if not problem.is_empty():
					float_text(player.global_position + Vector3(0, 2.1, 0), problem, "hurt")
					return
				forms.call("shift_to_twin", player, peer, target)
	if human_style_of(peer) == old:      # a troca de arma em combate já avisou por que não saiu
		return
	_swap_at[peer] = _world_time + GameData.SWAP_WAIT
	_dirty = true
	var info: Dictionary = GameData.STYLE_INFO[target]
	_fx_burst.rpc(player.global_position + Vector3(0, 0.8, 0), info["color"], 14, 2.6)
	_fx_ring.rpc(player.global_position, 1.4, info["color"])


# --- Natação (swimming.gd) --------------------------------------------------------------

const SWIM_BATCH := 10.0      # metros juntados antes de mandar o estado para todos
var _swim_from := {}          # peer -> última posição na água
var _swim_new := {}           # peer -> metros ainda não somados


func swim_meters(peer_id: int) -> float:
	return float(progress.get(peer_id, {}).get("swim", 0.0))


func swim_level(peer_id: int) -> int:
	return Swimming.level_for(swim_meters(peer_id))


## Só o servidor: mede quanto cada herói nadou de verdade, com o próprio corpo.
func _tick_swim() -> void:
	for player: Node3D in get_tree().get_nodes_in_group("players"):
		var peer := int(player.call("peer_id"))
		if not progress.has(peer):
			continue
		var training: bool = bool(player.get("swimming")) and not bool(player.get("downed")) \
				and str(player.get("mount")).is_empty() and str(player.get("form")).is_empty()
		var at := Vector2(player.global_position.x, player.global_position.z)
		if training and _swim_from.has(peer):
			var step := at.distance_to(_swim_from[peer])
			if step < 1.5:      # mais que isso num quadro é teleporte ou volta para a vila
				_swim_new[peer] = float(_swim_new.get(peer, 0.0)) + step
		if training:
			_swim_from[peer] = at
		else:
			_swim_from.erase(peer)
		var fresh := float(_swim_new.get(peer, 0.0))
		if fresh >= SWIM_BATCH or (fresh > 0.0 and not training):
			_swim_new.erase(peer)
			_add_swim(peer, fresh)


func _add_swim(peer: int, meters: float) -> void:
	var before := swim_level(peer)
	progress[peer]["swim"] = swim_meters(peer) + meters
	var after := swim_level(peer)
	_dirty = true
	if after > before and peer in ([1] + Array(multiplayer.get_peers())):
		_rpc_event.rpc_id(peer, "levelup", "Natação nível %d · fôlego de %d s / Swimming level %d · %d s of breath" % [
				after, roundi(Swimming.breath_for(after)), after, roundi(Swimming.breath_for(after))])


# --- Pedras de poder (stones.gd) --------------------------------------------------------

func stones_of(peer_id: int) -> Array:
	return progress.get(peer_id, {}).get("stones", {}).get("owned", [])


func stone_of(peer_id: int) -> String:
	return str(progress.get(peer_id, {}).get("stones", {}).get("worn", ""))


## Quanto a pedra em uso multiplica "cooldown", "mana" ou "damage" dos poderes.
func stone_factor(peer_id: int, what: String) -> float:
	return float(Stones.STONES.get(stone_of(peer_id), {}).get(what, 1.0))


## Entrega uma pedra; a primeira já entra em uso. Só o anfitrião chama.
func give_stone(peer_id: int, id: String) -> bool:
	if not progress.has(peer_id) or not Stones.STONES.has(id) or stones_of(peer_id).has(id):
		return false
	var kept := Stones.clean(progress[peer_id].get("stones"))
	kept["owned"].append(id)
	if str(kept["worn"]).is_empty():
		kept["worn"] = id
	progress[peer_id]["stones"] = kept
	_dirty = true
	return true


## Por que não dá para usar esta pedra agora ("" = pode; id "" tira a que está em uso).
func stone_problem(peer_id: int, id: String, at: Vector3) -> String:
	if not running or not progress.has(peer_id):
		return "Sem partida / No session"
	if not id.is_empty() and not stones_of(peer_id).has(id):
		return "Você ainda não tem esta pedra / You do not have this stone yet"
	if stone_of(peer_id) == id:
		return "Já está em uso / Already in use"
	if not is_gm_account(peer_id) and shelter_healing(at) <= 0.0:
		return "Troque junto de uma fogueira segura / Swap beside a safe campfire"
	return ""


@rpc("any_peer", "call_local", "reliable")
func request_stone(id: String) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := player_for_peer(peer)
	if player == null or not player.call("is_alive") or not stone_problem(peer, id, player.global_position).is_empty():
		return
	progress[peer]["stones"]["worn"] = id
	if not id.is_empty():
		var color: Color = Stones.STONES[id]["color"]
		_fx_burst.rpc(player.global_position + Vector3(0, 0.8, 0), color, 24, 3.4)
		_fx_ring.rpc(player.global_position, 1.8, color)
	_dirty = true
	if autosave:
		save_character(peer)


# --- Golpes básicos dos dois botões do mouse (basics.gd) ----------------------------------

## [esquerdo, direito] do estilo em uso; "" é o combo de sempre.
func basics_of(peer_id: int) -> Array:
	var key := Basics.key_of(style_of(peer_id))
	var kept: Variant = progress.get(peer_id, {}).get("basic", {})
	return Basics.pair(key, (kept as Dictionary).get(key) if kept is Dictionary else null)


## Por que não dá para pôr este golpe no botão agora ("" = pode).
func basic_problem(peer_id: int, button: int, id: String, at: Vector3) -> String:
	if not running or not progress.has(peer_id):
		return "Sem partida / No session"
	var key := Basics.key_of(style_of(peer_id))
	if button not in [0, 1] or Basics.entry(key, id).is_empty():
		return "Volte à forma humana / Return to human form" if key.is_empty() else "?"
	if basics_of(peer_id)[button] == id:
		return "Já está neste botão / Already on this button"
	if level_of(peer_id) < Basics.level_of(key, id):
		return "Abre no nível %d / Opens at level %d" % [Basics.level_of(key, id), Basics.level_of(key, id)]
	if not is_gm_account(peer_id) and shelter_healing(at) <= 0.0:
		return "Troque junto de uma fogueira segura / Swap beside a safe campfire"
	return ""


@rpc("any_peer", "call_local", "reliable")
func request_basic(button: int, id: String) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := player_for_peer(peer)
	if player == null or not player.call("is_alive") or not basic_problem(peer, button, id, player.global_position).is_empty():
		return
	var kept := Basics.clean(progress[peer].get("basic"))
	kept[Basics.key_of(style_of(peer))] = Basics.put(basics_of(peer), button, id)
	progress[peer]["basic"] = kept
	_fx_burst.rpc(player.global_position + Vector3(0, 0.8, 0), Color("#ffd98a"), 16, 3.0)
	_dirty = true
	if autosave:
		save_character(peer)


func xp_of(peer_id: int) -> int:
	return int(progress.get(peer_id, {}).get("xp", 0))


func talents_of(peer_id: int) -> Dictionary:
	return progress.get(peer_id, {}).get("talents", {})


func level_of(peer_id: int) -> int:
	return Talents.level_for(xp_of(peer_id))


## One stat summed over a player's learned powers (0 when none).
func talent_stat(peer_id: int, stat: String) -> float:
	if not progress.has(peer_id):
		return 0.0
	return Talents.stat(player_class(peer_id), talents_of(peer_id), stat) \
			+ Attributes.stat(player_class(peer_id), attrs_of(peer_id), stat)


func attrs_of(peer_id: int) -> Dictionary:
	return progress.get(peer_id, {}).get("attrs", {})


func attr_problem(peer_id: int, attr: String) -> String:
	if not running or not progress.has(peer_id):
		return "Sem partida"
	return Attributes.problem(level_of(peer_id), attrs_of(peer_id), attr)


@rpc("any_peer", "call_local", "reliable")
func request_contract(id: String) -> void:
	if not multiplayer.is_server() or not running:
		return
	var player := player_for_peer(multiplayer.get_remote_sender_id())
	var board := get_tree().get_first_node_in_group("quest_board_site") as Node3D
	if player == null or board == null or player.global_position.distance_to(board.global_position) > 5.0:
		return
	quests.call("claim", id, self, board.global_position)


@rpc("any_peer", "call_local", "reliable")
func request_attr(attr: String) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	if not attr_problem(peer, attr).is_empty():
		return
	var attrs: Dictionary = attrs_of(peer).duplicate()
	attrs[attr] = int(attrs.get(attr, 0)) + 1
	progress[peer]["attrs"] = attrs
	_dirty = true


## Group powers: the best value any player in the room has.
func group_stat(stat: String, player: Node = null) -> float:
	if NetworkManager.mmo:   # mundo online: vale o do próprio personagem
		var who := int(player.call("peer_id")) if player != null else (actor() if NetworkManager.serving else multiplayer.get_unique_id())
		return talent_stat(who, stat) if progress.has(who) else 0.0
	var best := 0.0
	for peer_id: int in progress:
		best = maxf(best, talent_stat(peer_id, stat))
	return best


## Barra de poderes 1–5: começa com os poderes já desbloqueados para o nível do jogador.
func _default_power_bar(peer_id: int, class_id: String) -> Array:
	var bar: Array = ["", "", "", "", ""]
	var lvl := level_of(peer_id)
	var powers := GameData.classic_powers(class_id, style_of(peer_id))      # os à escolha só entram pela mão do jogador
	var slot := 0
	for p: Dictionary in powers:
		if slot >= 5:
			break
		if lvl >= int(p.get("unlock_level", 1)):
			bar[slot] = str(p["id"])
			slot += 1
	return bar


func power_unlocked(peer_id: int, class_id: String, power_id: String) -> bool:
	if power_id.is_empty():
		return false
	var lvl := level_of(peer_id)
	for p: Dictionary in GameData.class_powers(class_id, style_of(peer_id)):
		if str(p.get("id", "")) == power_id:
			return lvl >= int(p.get("unlock_level", 1))
	return false


func equipped_powers(peer_id: int, class_id: String) -> Array:
	if class_id == "druid" and GameData.DruidData.is_form(style_of(peer_id)):      # de bicho a barra é fixa
		var fixed: Array = ["", "", "", "", ""]
		var powers: Array = GameData.class_powers(class_id, style_of(peer_id))
		for i in powers.size():
			if level_of(peer_id) >= int(powers[i]["unlock_level"]):
				fixed[int(powers[i].get("slot", i))] = str(powers[i]["id"])
		return fixed
	var raw: Variant = power_bar.get(peer_id)
	if not (raw is Array) or (raw as Array).size() != 5:
		return _default_power_bar(peer_id, class_id)
	var out: Array = ["", "", "", "", ""]
	var seen := {}
	for i in 5:
		var pid := str((raw as Array)[i])
		if not pid.is_empty() and not seen.has(pid) and power_unlocked(peer_id, class_id, pid):
			out[i] = pid
			seen[pid] = true
	return out


@rpc("any_peer", "call_local", "reliable")
func request_equip_power(slot: int, power_id: String) -> void:
	if not multiplayer.is_server() or not running or slot < 0 or slot >= 5:
		return
	var peer := multiplayer.get_remote_sender_id()
	if not progress.has(peer):
		return
	var class_id := player_class(peer)
	if class_id == "druid" and GameData.DruidData.is_form(style_of(peer)):
		return
	if not power_id.is_empty() and not power_unlocked(peer, class_id, power_id):
		return
	var bar := equipped_powers(peer, class_id).duplicate()
	if not power_id.is_empty():
		for i in 5:
			if bar[i] == power_id:
				bar[i] = ""
	bar[slot] = power_id
	power_bar[peer] = bar
	_dirty = true
	if autosave:
		save_character(peer)


## Experience is shared: every player in the room gets the same amount.
func grant_xp(amount: int) -> void:
	if not multiplayer.is_server() or amount <= 0:
		return
	_formless = true
	for peer_id: int in _reward_peers():
		var before := level_of(peer_id)
		progress[peer_id]["xp"] = xp_of(peer_id) + amount
		var after := level_of(peer_id)
		if after > before:
			var talent_gain := Talents.points_for_level(after) - Talents.points_for_level(before)
			var attr_gain := Attributes.points_left(after, attrs_of(peer_id)) - Attributes.points_left(before, attrs_of(peer_id))
			var parts: Array[String] = []
			if talent_gain > 0:
				parts.append("+%d poder%s" % [talent_gain, "" if talent_gain == 1 else "es"])
			if attr_gain > 0:
				parts.append("+%d atributo%s" % [attr_gain, "" if attr_gain == 1 else "s"])
			var class_id := player_class(peer_id)
			var bar := equipped_powers(peer_id, class_id).duplicate()
			var bar_changed := false
			for p: Dictionary in GameData.class_powers(class_id, style_of(peer_id)):
				var req := int(p.get("unlock_level", 1))
				if req > before and req <= after:
					var pid := str(p["id"])
					if bool(p.get("extra", false)):
						parts.append("Novo poder à escolha: %s" % str(p["name"]).split(" / ")[0])
						continue      # quem põe na barra é o jogador
					parts.append("Novo poder: %s" % str(p["name"]).split(" / ")[0])
					if not bar.has(pid):
						for s in 5:
							if str(bar[s]).is_empty():
								bar[s] = pid
								bar_changed = true
								break
			if class_id == "guardian" and before < GameData.OFFHAND_LEVEL and after >= GameData.OFFHAND_LEVEL:
				parts.append("Duas espadas liberadas: ponha outra espada na mão esquerda (I)" if style_known(peer_id, "dual") else "Mestra Ysolda pode ensinar duas espadas: fale com ela na vila")
			if class_id == "ranger" and before < GameData.GUNS_LEVEL and after >= GameData.GUNS_LEVEL:
				parts.append("Armas duplas liberadas: forje garruchas ou minibestas" if style_known(peer_id, "guns") else "Mestre Davin pode ensinar armas duplas: fale com ele na vila")
			if class_id == "arcanist" and before < GameData.SECOND_ELEMENT_LEVEL and after >= GameData.SECOND_ELEMENT_LEVEL:
				parts.append("Segundo elemento liberado: escolha em Poderes e alterne com H")
			if bar_changed:
				power_bar[peer_id] = bar
			var text := ("Nível %d! %s (P) / Level %d! (P)" % [after, " e ".join(parts), after]) if not parts.is_empty() else ("Nível %d! +Vida e +Dano / Level %d!" % [after, after])
			_rpc_event.rpc_id(peer_id, "levelup", text)
			if autosave:
				save_character(peer_id)
	_formless = false
	_dirty = true


## Damage multiplier and critical roll from powers for one hit.
func _power_hit(player: Node3D, enemy: Node3D) -> Dictionary:
	var peer := int(player.call("peer_id"))
	var mult := 1.0
	# Lookout aura: the best one among players near the attacker (self included).
	var aura := 0.0
	for other: Node in get_tree().get_nodes_in_group("players"):
		if (other as Node3D).global_position.distance_to(player.global_position) <= Talents.AURA_RADIUS:
			aura = maxf(aura, talent_stat(int(other.call("peer_id")), "ally_damage_pct"))
	mult *= 1.0 + aura
	if float(enemy.get("_rooted")) > 0.0:
		mult *= 1.0 + group_stat("rooted_vuln_pct", player)
	if enemy.get("_target_player") != player:
		mult *= 1.0 + talent_stat(peer, "backstab_pct")
	var max_hp := maxf(float(enemy.get("max_health")), 1.0)
	if float(enemy.get("health")) / max_hp < Talents.EXECUTE_BELOW:
		mult *= 1.0 + talent_stat(peer, "execute_pct")
	if float(player.get("health")) < float(player.get("max_health")) * Talents.LOW_HEALTH:
		mult *= 1.0 + talent_stat(peer, "low_hp_damage_pct")
	var rally: Dictionary = _rally.get(peer, {})
	if _world_time < float(rally.get("until", -1.0)):
		mult *= 1.0 + float(rally["pct"])
	if float(enemy.get("_slow")) > 0.0 or ember_owner(enemy) != null \
			or (int(enemy.get("marks")) > 0 and int(enemy.get("mark_kind")) == 2):
		mult *= 1.0 + group_stat("chilled_vuln_pct", player)
	if has_decay(enemy):
		mult *= 1.0 + group_stat("decay_vuln_pct", player)
	if _world_time < float(_ambush.get(peer, -1.0)):
		mult *= 1.6
		_ambush.erase(peer)
	var crit := randf() < (talent_stat(peer, "crit_chance") + gear_stat(player, "crit_chance", 0.0))
	if crit:
		mult *= 2.0
	return {"mult": mult, "crit": crit}


func _on_power_kill(player: Node3D) -> void:
	var peer := int(player.call("peer_id"))
	if str(player.get("class_id")) == "necromancer":
		passives.call("shadow_essence", player, true)
	var mana_back := talent_stat(peer, "kill_mana")
	if mana_back > 0.0 and player.call("is_alive"):
		player.call("restore_mana_from_server", mana_back)
	var heal := talent_stat(peer, "kill_heal")
	if heal <= 0.0:
		return
	for other: Node in get_tree().get_nodes_in_group("players"):
		if other.call("is_alive") and (other as Node3D).global_position.distance_to(player.global_position) <= Talents.AURA_RADIUS:
			other.call("heal_from_server", heal)


func learn_problem(peer_id: int, node_id: String) -> String:
	if not running or not progress.has(peer_id):
		return "Sem partida / No session"
	var class_id := player_class(peer_id)
	if not Talents.has_tree(class_id):
		return "Árvore em breve / Tree coming soon"
	return Talents.learn_problem(class_id, xp_of(peer_id), talents_of(peer_id), node_id)


@rpc("any_peer", "call_local", "reliable")
func request_learn(node_id: String) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	if not learn_problem(peer, node_id).is_empty():
		return
	var talents: Dictionary = (talents_of(peer) as Dictionary).duplicate()
	talents[node_id] = int(talents.get(node_id, 0)) + 1
	progress[peer]["talents"] = talents
	var player := player_for_peer(peer)
	if player != null:
		_fx_pixel.rpc(player.global_position + Vector3(0, 1.1, 0), "build")
	_dirty = true


func respec_problem(peer_id: int, at: Vector3) -> String:
	if not running or not progress.has(peer_id):
		return "Sem partida / No session"
	if (talents_of(peer_id) as Dictionary).is_empty() and attrs_of(peer_id).is_empty():
		return "Nada para refazer / Nothing to reset"
	if at.distance_to(GameData.HEARTH_POS) > Talents.RESPEC_RADIUS:
		return "Volte à fogueira inicial / Return to the starting campfire"
	if not can_afford(Talents.RESPEC_COST):
		return "Faltam %d de essência / Need %d essence" % [Talents.RESPEC_COST["essence"], Talents.RESPEC_COST["essence"]]
	return ""


@rpc("any_peer", "call_local", "reliable")
func request_respec() -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := player_for_peer(peer)
	if player == null or not respec_problem(peer, player.global_position).is_empty():
		return
	_pay(Talents.RESPEC_COST)
	progress[peer]["talents"] = {}
	progress[peer]["attrs"] = {}
	_fx_burst.rpc(player.global_position + Vector3(0, 0.8, 0), Color(1.0, 0.85, 0.5), 20, 3.0)
	_dirty = true

## Thorns, and roots on entry, for enemies inside a grove (one tick).
func _grove_on_enemies(grove: Dictionary) -> void:
	var thorns := float(grove.get("thorns", 0.0))
	if thorns <= 0.0 and not grove.get("root", false):
		return
	var owner: Node3D = grove["player"] if is_instance_valid(grove.get("player")) else null
	var rooted: Dictionary = grove["rooted"]
	for enemy: Node3D in get_enemies():
		if enemy.global_position.distance_to(grove["pos"]) > float(grove["radius"]) + float(enemy.get("radius")):
			continue
		if not clear_line(grove["pos"] + LOW, enemy):
			continue
		if grove.get("root", false) and not rooted.has(enemy.get_instance_id()):
			rooted[enemy.get_instance_id()] = true
			enemy.call("apply_root", 1.5)
			_fx_pixel.rpc(enemy.global_position + Vector3(0, 0.1, 0), "roots")
		if thorns > 0.0 and owner != null:
			_hit_enemy(enemy, thorns * 0.5, owner, Vector3.ZERO, false, "thorn_hit")



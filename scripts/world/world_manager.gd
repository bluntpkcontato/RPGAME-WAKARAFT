extends Node3D
class_name WorldManager

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const WorldBuild = preload("res://scripts/core/world_build.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const TravelingElf = preload("res://scripts/world/traveling_elf.gd")
const FieldQuestNpc = preload("res://scripts/world/field_quest_npc.gd")

## Modelos dos monstros, já na memória: carregar na hora em que o primeiro surgia travava
## o jogo (até 160 ms).
const MOB_MODELS := "res://assets/enemies/models/"
var _warm: Array[Resource] = []

@onready var players_root: Node3D = $Players
@onready var player_spawner: MultiplayerSpawner = $PlayerSpawner
@onready var spawn_points_root: Node3D = $SpawnPoints
@onready var camera_rig: IsometricCamera = $CameraRig


func _ready() -> void:
	if NetworkManager.dedicated:      # servidor sem tela: nada de interface nem quadros à toa
		$Interface.process_mode = Node.PROCESS_MODE_DISABLED
		$Interface.hide()
		$PostFx.hide()
	player_spawner.spawn_function = _spawn_player_from_data
	if not _held.is_empty():
		await _raise_world()
	await _place_extras()
	_open_doors()


## Ligações da partida: só com o mundo inteiro no lugar.
func _open_doors() -> void:
	if not NetworkManager.dedicated:
		$Interface.add_child(preload("res://scripts/ui/creator_panel.gd").new())
	players_root.child_entered_tree.connect(_on_player_node_entered_tree)

	NetworkManager.player_joined.connect(_on_network_player_joined)
	NetworkManager.player_left.connect(_on_network_player_left)
	NetworkManager.session_ended.connect(_on_session_ended)
	RenderQuality.set_quality(RenderQuality.quality, false)      # o ambiente só existe agora
	if WorldBuild.sliced:
		_wake_world()


func _place_extras() -> void:
	await _load_mob_models()
	if get_node_or_null("TravelingElf") == null:
		var elf: Node3D = TravelingElf.new()
		add_child(elf)
		await WorldBuild.breathe()
	var regional := preload("res://scripts/world/region_elf.gd")
	for realm: String in regional.REALMS:
		var elf := regional.new()
		elf.realm = realm
		elf.name = regional.REALMS[realm]["name"]
		add_child(elf)
		await WorldBuild.breathe()
	if get_node_or_null("ScoutSigrid") == null:
		var scout: Node3D = FieldQuestNpc.new()
		scout.name = "ScoutSigrid"
		scout.quest_id = "ridge_scout"
		scout.position = WorldTerrain.snap(Vector3(102.2, 0.0, -94.4)) + Vector3(0.0, 0.05, 0.0)
		add_child(scout)
		await WorldBuild.breathe()
	var caravan := preload("res://scripts/world/caravan_elf.gd").new()
	caravan.name = "CaravanElf"
	add_child(caravan)
	await WorldBuild.breathe()
	var shelter := preload("res://scripts/world/camp_shelter.gd").new()
	shelter.name = "CaravanCamp"
	shelter.position = WorldTerrain.snap(Vector3(-98, 0, 12))
	add_child(shelter)
	await WorldBuild.breathe()
	var quartermaster := FieldQuestNpc.new()
	quartermaster.name = "CaravanQuartermaster"
	quartermaster.quest_id = "caravan_goods"
	quartermaster.position = WorldTerrain.snap(Vector3(-95, 0, 10))
	add_child(quartermaster)
	await WorldBuild.breathe()
	var post := preload("res://scripts/world/watch_post.gd").new()
	post.name = "WatchPost"
	post.position = WorldTerrain.snap(Vector3(93, 0, -84))
	add_child(post)
	await WorldBuild.breathe()
	var travel_data := preload("res://scripts/game/fast_travel.gd")
	for id: String in travel_data.POINTS:
		var stone := preload("res://scripts/world/travel_stone.gd").new()
		stone.name = "TravelStone_" + id
		stone.point_id = id
		stone.position = WorldTerrain.snap(travel_data.POINTS[id]["pos"])
		add_child(stone)
		await WorldBuild.breathe()
	var Resident := preload("res://scripts/world/route_villager.gd")
	for spec: Array in [
		["Mira, ajudante da caravana / Caravan Hand", [Vector3(-94, 0, 14), Vector3(-88, 0, 16), Vector3(-82, 0, 12)], "smith"],
		["Doran, mensageiro / Courier", [Vector3(-102, 0, 15), Vector3(-107, 0, 12), Vector3(-100, 0, 8)], "royal_crossbow"],
		["Nera, vigia / Watcher", [Vector3(90, 0, -81), Vector3(85, 0, -78), Vector3(88, 0, -72)], "royal_guard"],
		["Oren, erudito / Scholar", [Vector3(19, 0, 111), Vector3(15, 0, 109), Vector3(14, 0, 116)], "mage"],
	]:
		var resident := Resident.new()
		resident.display_name = spec[0]
		resident.stops.append_array(spec[1])
		resident.model_path = "res://assets/world/incoming_tripo/%s.glb" % spec[2]
		add_child(resident)
		await WorldBuild.breathe()
	for entry: Array in [["apple", Vector3(-112, 0, 24)], ["orange", Vector3(-105, 0, 28)], ["pear", Vector3(-97, 0, 25)]]:
		var fruit_tree := preload("res://scripts/world/orchard_tree.gd").new()
		fruit_tree.name = "Orchard_" + entry[0]
		fruit_tree.fruit_id = entry[0]
		fruit_tree.position = WorldTerrain.snap(entry[1])
		add_child(fruit_tree)
		await WorldBuild.breathe()
	var wagon := preload("res://scripts/world/wagon_caravan.gd").new()
	wagon.name = "OrchardWagon"
	add_child(wagon)
	await WorldBuild.breathe()


# --- Abrir por partes ---------------------------------------------------------------
# As telas de conta e personagem não precisam do mundo. boot_screen.gd tira daqui as partes
# pesadas antes de a cena entrar; elas voltam aos seus lugares, na mesma ordem, em fatias.

const HEAVY := ["Ground", "StarterClearing", "Frontier", "GameDirector", "DayNight", "Interface/GameHud"]
var _held: Array = []      # [nó, pai, lugar entre os irmãos]
var _asleep: Array = []    # [nó, process_mode de antes]


func hold_back() -> void:
	for path: String in HEAVY:
		var part := get_node(path)
		_held.append([part, part.get_parent(), part.get_index()])
	for row: Array in _held:
		(row[0] as Node).owner = null
		(row[1] as Node).remove_child(row[0])


func _raise_world() -> void:
	var tree := get_tree()
	get_viewport().disable_3d = true      # nada de desenhar o mundo pela metade atrás das telas
	for i in 3:
		await tree.process_frame
	for row: Array in _held:
		var part: Node = row[0]
		if part.name != "GameHud":
			# quem ainda está sendo montado não pensa: faltariam peças dele mesmo
			_asleep.append([part, part.process_mode])
			part.process_mode = Node.PROCESS_MODE_DISABLED
		(row[1] as Node).add_child(part)
		(row[1] as Node).move_child(part, row[2])
		part.owner = self
		await WorldBuild.settled(part)
		if part.name == "GameDirector":
			WorldBuild.reached(0.90)
			await WorldBuild.settled(part.get_node("Caves"))
			WorldBuild.reached(0.95)
	_held.clear()


func _wake_world() -> void:
	for row: Array in _asleep:
		(row[0] as Node).process_mode = row[1]
		await get_tree().process_frame
	_asleep.clear()
	get_viewport().disable_3d = false
	for i in 4:      # os primeiros quadros do mundo compilam materiais: ainda atrás das telas
		await get_tree().process_frame
	preload("res://scripts/world/village_craft.gd").forget()
	# O ensaio usa outra câmera e cria efeitos reais. Termine antes de abrir a conexão.
	var powers := get_node_or_null("GameDirector/Powers")
	if powers != null and powers.get("warming"):
		WorldBuild.reached(0.98)
		await powers.warmed
	WorldBuild.finish()


func _load_mob_models() -> void:
	for file: String in ResourceLoader.list_directory(MOB_MODELS):
		if file.ends_with(".glb"):
			_warm.append(load(MOB_MODELS + file))
			await WorldBuild.breathe()
	# As formas do Druida: sem isto, a primeira transformação de alguém travava a tela de todos.
	for form: String in ["tiger", "bear", "dolphin", "eagle", "gorilla", "elephant", "griffin", "shark"]:
		_warm.append(load("res://assets/druid/%s.glb" % form))
		_warm.append(load("res://assets/druid/%s_paint.png" % form))
		await WorldBuild.breathe()


func _on_network_player_joined(peer_id: int, info: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	if players_root.has_node(str(peer_id)):
		return

	var slot: int = int(info.get("slot", 0))
	var spawn_data := {
		"peer_id": peer_id,
		"name": str(info.get("name", "Jogador %d" % (slot + 1))),
		"slot": slot,
		"character": info.get("character", {}),
		"spawn_position": $GameDirector.saved_position(peer_id, _get_spawn_position(slot)),
	}
	player_spawner.spawn(spawn_data)


func _on_network_player_left(peer_id: int) -> void:
	if not multiplayer.is_server():
		return

	var player_node := players_root.get_node_or_null(str(peer_id))
	if player_node != null:
		player_node.queue_free()


func _on_session_ended(_reason: String) -> void:
	camera_rig.set_target(null, false)
	for child in players_root.get_children():
		child.queue_free()


func _spawn_player_from_data(data: Variant) -> Node:
	var payload: Dictionary = data if data is Dictionary else {}
	var peer_id: int = int(payload.get("peer_id", 1))
	var slot: int = int(payload.get("slot", 0))
	var player_name: String = str(payload.get("name", "Jogador"))
	var spawn_pos: Vector3 = payload.get("spawn_position", Vector3(0.0, 0.05, 0.0))

	var player := PLAYER_SCENE.instantiate() as PlayerController
	player.name = str(peer_id)
	player.position = spawn_pos
	player.player_slot = slot
	player.display_name = player_name
	player.character_profile = payload.get("character", {})
	return player


func _on_player_node_entered_tree(node: Node) -> void:
	var player := node as PlayerController
	if player == null:
		return

	if player.name.is_valid_int() and player.name.to_int() == multiplayer.get_unique_id():
		camera_rig.call_deferred("set_target", player, true)


func _get_spawn_position(slot: int) -> Vector3:
	# Nasce na praça da Vila do Ermo, de frente para os NPCs de quest e o Ferreiro.
	var offsets := [
		Vector3(0.0, 0.05, 5.2),
		Vector3(2.2, 0.05, 5.2),
		Vector3(-2.2, 0.05, 5.2),
		Vector3(0.0, 0.05, 7.0),
	]
	return WorldTerrain.snap(GameData.VILLAGE_CENTER + offsets[slot % offsets.size()]) + Vector3(0, 0.05, 0)

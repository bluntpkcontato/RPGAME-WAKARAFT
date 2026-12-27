extends "res://scripts/world/resource_node.gd"
## Baú de relíquias no alto das mini-montanhas (WorldTerrain.CLIMB_FORMATIONS):
## em vez de minério, entrega um conjunto aleatório de itens (poções/elixires,
## relíquia rara de criação, ouro, essência e chance de arma da classe).
##
## Usa o fluxo autoritativo de ResourceNode (save do mundo, sincronia em rede e
## reposição ao amanhecer para recompensar novas subidas).

const Props = preload("res://scripts/world/prop_models.gd")
const Craft = preload("res://scripts/world/village_craft.gd")
const TravelStone = preload("res://scripts/world/travel_stone.gd")
const CRYSTAL_SHADER = preload("res://shaders/travel_crystal.gdshader")
const Online = preload("res://scripts/multiplayer/online_state.gd")

## Consumíveis sorteáveis: [id, peso, quantidade mínima, quantidade máxima].
const CONSUMABLE_POOL := [
	["health_potion", 24, 1, 2],
	["mana_potion", 20, 1, 2],
	["bandage", 16, 1, 2],
	["strength_potion", 14, 1, 1],
	["defense_potion", 14, 1, 1],
	["regen_elixir", 10, 1, 1],
	["fire_ward_potion", 8, 1, 1],
	["antidote", 10, 1, 1],
]

## Materiais/relíquias raras sorteáveis (sem minérios comuns como cobre/ferro/cristal).
const RELIC_POOL := [
	["marsh_amber", 14],
	["slime_core", 14],
	["soul_ember", 14],
	["brass_gear", 14],
	["cursed_page", 14],
	["alpha_fang", 14],
	["goblin_badge", 14],
	["brute_totem", 14],
	["venom_fang", 14],
	["eyeball_lens", 14],
	["troll_tusk", 12],
	["runic_geode", 7],
	["rift_shard", 7],
	["ancient_core", 7],
	["energy_condenser", 7],
	["obsidian_scale", 7],
	["living_ice", 7],
	["dragon_scale", 5],
]

const WEAPON_CHANCE := 0.25
const MAX_WEAPON_TIER := 4

static var _relic_mat: ShaderMaterial

var summit_name_pt := ""
var summit_name_en := ""

var _relic_gem: Node3D
var _relic_light: OmniLight3D
var _clock := 0.0


func build_visual() -> void:
	if _visual == null:
		return
	# Pedestal de pedra musgosa assentado no cume para o baú não flutuar.
	var plinth := Node3D.new()
	plinth.name = "SummitPlinth"
	_visual.add_child(plinth)
	var stone := Craft.mat("stone", "#6d6a62")
	var trim := Craft.mat("stone", "#8c877b")
	Craft.lathe(plinth, stone, [
		Vector2(0.0, -0.22),
		Vector2(0.96, -0.22),
		Vector2(0.92, 0.04),
		Vector2(0.84, 0.12),
		Vector2(0.0, 0.12),
	], Vector3.ZERO, 8)
	Craft.block(plinth, trim, Vector3(1.28, 0.06, 0.90), Vector3(0.0, 0.13, 0.0), Vector3.ZERO, 0.02)
	Craft.bake(plinth)

	# Baú real dourado/carmesim com tampa animada.
	var chest_holder := Node3D.new()
	chest_holder.name = "ChestHolder"
	chest_holder.position = Vector3(0.0, 0.16, 0.0)
	_visual.add_child(chest_holder)
	Props.chest(chest_holder, true)

	# Relíquia dourada flutuante acima do baú fechado (sinaliza prêmio no cume de longe).
	if _relic_mat == null:
		_relic_mat = ShaderMaterial.new()
		_relic_mat.shader = CRYSTAL_SHADER
		_relic_mat.set_shader_parameter("deep", Color("#9a5a08"))
		_relic_mat.set_shader_parameter("bright", Color("#ffd859"))
		_relic_mat.set_shader_parameter("edge", Color("#fff9d8"))
		_relic_mat.set_shader_parameter("glow", 0.72)

	_relic_gem = Node3D.new()
	_relic_gem.name = "RelicBeacon"
	_relic_gem.position = Vector3(0.0, 1.38, 0.0)
	_visual.add_child(_relic_gem)
	var gem_mi := MeshInstance3D.new()
	gem_mi.mesh = TravelStone._gem_mesh(0.18, 0.34, 0.24)
	gem_mi.material_override = _relic_mat
	gem_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_relic_gem.add_child(gem_mi)

	_relic_light = OmniLight3D.new()
	_relic_light.name = "RelicGlow"
	_relic_light.position = Vector3(0.0, 1.35, 0.0)
	_relic_light.light_color = Color("#ffd064")
	_relic_light.light_energy = 1.45
	_relic_light.omni_range = 5.5
	_relic_light.omni_attenuation = 1.4
	_relic_light.distance_fade_enabled = true
	_relic_light.distance_fade_begin = 28.0
	_relic_light.distance_fade_length = 10.0
	_visual.add_child(_relic_light)


func _process(delta: float) -> void:
	if depleted or _relic_gem == null or not _relic_gem.visible:
		return
	_clock += delta
	_relic_gem.rotation.y = _clock * 1.15
	_relic_gem.position.y = 1.38 + sin(_clock * 2.4) * 0.09
	if _relic_light != null:
		_relic_light.light_energy = 1.25 + sin(_clock * 2.4) * 0.3


func interaction_radius() -> float:
	return 2.2


func _has_tool(player: Node) -> bool:
	return player is Node3D and absf((player as Node3D).global_position.y - global_position.y) < 1.6


func interaction_info(player: Node) -> Dictionary:
	if depleted or _get_director() == null or not _director.call("is_running"):
		return {}
	return {
		"kind": "harvest",
		"priority": 2,
		"hold": 0.75,
		"text": "Abrir tesouro do cume · itens aleatórios / Open summit treasure · random items",
		"ok": _has_tool(player),
	}


func _build_remains() -> void:
	# O baú permanece aberto no pedestal sem gerar cascalho.
	pass


func _show_state(animate: bool) -> void:
	if _visual == null:
		return
	var holder := _visual.get_node_or_null("ChestHolder")
	if holder != null:
		Props.set_chest_open(holder, depleted, animate)
	if _relic_gem != null:
		_relic_gem.visible = not depleted
	if _relic_light != null:
		_relic_light.visible = not depleted


func _on_harvest(sender: int, player: Node3D) -> void:
	_grant_random_items(sender, player)
	_sync.rpc(0, true, true)


func _grant_random_items(peer: int, player: Node3D) -> void:
	var was_actor := int(_director.get("_actor"))
	if Online.serving:
		_director.set("_actor", peer)

	var rng: RandomNumberGenerator = _director.get("_rpg_rng") as RandomNumberGenerator
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()

	var popup_base := global_position + Vector3(0.0, 1.35, 0.0)
	var line := 0
	var overflow_loot := {}
	var overflow_items := {}
	var won_names: Array[String] = []

	# 1) Consumível aleatório garantido (poção, elixir, bandagem ou antídoto).
	var cons_entry: Array = _pick_weighted(rng, CONSUMABLE_POOL)
	var cons_id := str(cons_entry[0])
	var cons_qty := rng.randi_range(int(cons_entry[2]), int(cons_entry[3]))
	var given_cons := int(_director.call("give_item", peer, cons_id, cons_qty))
	var cons_label := str(GameData.RECIPES.get(cons_id, {}).get("name", cons_id)).get_slice(" / ", 0)
	if given_cons > 0:
		_director.call("show_loot", popup_base, cons_id)
		_director.call("float_text", popup_base + Vector3(0.0, 0.38 * line, 0.0), "+%d %s" % [given_cons, cons_label], "essence")
		won_names.append("%dx %s" % [given_cons, cons_label])
		line += 1
	if given_cons < cons_qty:
		overflow_items[cons_id] = cons_qty - given_cons

	# 2) Relíquia / ingrediente raro aleatório garantido (sem minérios comuns).
	var relic_entry: Array = _pick_weighted(rng, RELIC_POOL)
	var relic_id := str(relic_entry[0])
	var relic_label := str(GameData.RESOURCES.get(relic_id, {}).get("name", relic_id)).get_slice(" / ", 0)
	if int(_director.call("room_for", relic_id)) >= 1:
		_director.call("add_resource", relic_id, 1, popup_base + Vector3(0.0, 0.38 * line, 0.0))
		_director.call("show_loot", popup_base + Vector3(0.22, 0.0, 0.0), relic_id)
		won_names.append(relic_label)
		line += 1
	else:
		overflow_loot[relic_id] = 1

	# 3) Ouro e Essência aleatórios (nunca ocupam espaço na mochila).
	var gold_amount := rng.randi_range(25, 65)
	_director.call("add_resource", "gold", gold_amount, popup_base + Vector3(0.0, 0.38 * line, 0.0))
	_director.call("show_loot", popup_base + Vector3(-0.22, 0.0, 0.0), "gold")
	line += 1
	var essence_amount := rng.randi_range(2, 4)
	_director.call("add_resource", "essence", essence_amount, popup_base + Vector3(0.0, 0.38 * line, 0.0))
	line += 1

	# 4) Chance extra de ganhar uma arma aleatória da classe que o jogador ainda não possui.
	if rng.randf() < WEAPON_CHANCE:
		var cls := str(_director.call("player_class", peer))
		var candidates: Array[String] = []
		for w: String in GameData.slot_items("weapon"):
			var rec: Dictionary = GameData.RECIPES[w]
			if int(rec.get("tier", 1)) <= MAX_WEAPON_TIER and GameData.weapon_usable(w, cls) and not bool(_director.call("owns_gear", peer, w)):
				candidates.append(w)
		if not candidates.is_empty():
			var chosen := candidates[rng.randi_range(0, candidates.size() - 1)]
			if bool(_director.call("take_weapon", peer, chosen, popup_base + Vector3(0.0, 0.38 * line, 0.0))):
				_director.call("show_loot", popup_base + Vector3(0.0, 0.35, 0.0), chosen)
				won_names.append(str(GameData.RECIPES[chosen]["name"]).get_slice(" / ", 0))

	# Se algo não coube na mochila, cai numa sacolinha rara ao lado do baú para nada se perder.
	if not overflow_loot.is_empty() or not overflow_items.is_empty():
		var loot_node: Node = _director.get("loot")
		if loot_node != null:
			loot_node.call("begin")
			for res_id: String in overflow_loot:
				loot_node.call("add", res_id, int(overflow_loot[res_id]))
			for item_id: String in overflow_items:
				loot_node.call("add_item", item_id, int(overflow_items[item_id]))
			loot_node.call("end", global_position + Vector3(0.0, 0.0, 0.9), true)

	var place_pt := summit_name_pt if not summit_name_pt.is_empty() else "cume"
	var place_en := summit_name_en if not summit_name_en.is_empty() else "summit"
	var summary := ", ".join(won_names) if not won_names.is_empty() else ("%d ouro" % gold_amount)
	_director.call("tell", "victory", "Tesouro de %s: %s! / %s treasure: %s!" % [place_pt, summary, place_en, summary])

	_director.set("_dirty", true)
	if bool(_director.get("autosave")):
		_director.call("save_character", peer)
	if Online.serving:
		_director.set("_actor", was_actor)


static func _pick_weighted(rng: RandomNumberGenerator, pool: Array) -> Array:
	var total := 0
	for entry: Array in pool:
		total += int(entry[1])
	var roll := rng.randi_range(1, maxi(total, 1))
	var accum := 0
	for entry: Array in pool:
		accum += int(entry[1])
		if roll <= accum:
			return entry
	return pool[0]

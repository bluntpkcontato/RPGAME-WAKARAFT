extends RefCounted
## Data tables for classes, races, creatures, structures and the day plan.
## Tune the game here: every value is read at runtime by the player, the
## enemies and the GameDirector.

# --- Classes -----------------------------------------------------------------
# basic.steps: one entry per combo hit. "melee" hits an arc in front of the
# player; "projectile" fires `count` shots spread over `spread` degrees.
const CLASSES := {
	"guardian": {
		"name": "Guardião / Guardian",
		"max_health": 150.0,
		"speed": 4.7,
		"basic": {
			"type": "melee", "range": 2.0, "arc": 120.0, "combo_window": 0.8,
			"steps": [
				{"damage": 14.0, "time": 0.40},
				{"damage": 14.0, "time": 0.40},
				{"damage": 26.0, "time": 0.62, "knockback": 3.0},
			],
		},
		"dodge": {"style": "shield_dash", "distance": 3.4, "time": 0.26, "cooldown": 0.9},
		"special": {
			"id": "war_cry", "name": "Brado / War Cry", "cooldown": 10.0,
			"radius": 6.0, "taunt": 4.0, "damage": 10.0, "guard": 4.0,
		},
	},
	"arcanist": {
		"name": "Arcanista / Arcanist",
		"max_health": 95.0,
		"speed": 5.0,
		"basic": {
			"type": "projectile", "range": 11.0, "combo_window": 0.9,
			"steps": [
				{"damage": 12.0, "time": 0.42, "projectile": "bolt", "speed": 15.0},
				{"damage": 12.0, "time": 0.42, "projectile": "bolt", "speed": 15.0},
				{"damage": 22.0, "time": 0.60, "projectile": "orb", "speed": 11.0, "splash": 1.8},
			],
		},
		"dodge": {"style": "blink", "distance": 4.2, "time": 0.18, "cooldown": 1.1},
		"special": {
			"id": "frost_nova", "name": "Nova Gélida / Frost Nova", "cooldown": 9.0,
			"radius": 3.8, "damage": 26.0, "slow": 3.0,
		},
	},
	"ranger": {
		"name": "Patrulheiro / Ranger",
		"max_health": 105.0,
		"speed": 5.4,
		"basic": {
			"type": "projectile", "range": 14.0, "combo_window": 0.8,
			"steps": [
				{"damage": 10.0, "time": 0.34, "projectile": "arrow", "speed": 22.0},
				{"damage": 10.0, "time": 0.34, "projectile": "arrow", "speed": 22.0},
				{"damage": 9.0, "time": 0.55, "projectile": "arrow", "speed": 22.0, "count": 3, "spread": 26.0},
			],
		},
		"dodge": {"style": "roll", "distance": 4.6, "time": 0.32, "cooldown": 0.8},
		"special": {
			"id": "snare_trap", "name": "Armadilha / Snare Trap", "cooldown": 8.0,
			"radius": 1.7, "damage": 22.0, "root": 2.8, "lifetime": 25.0,
		},
	},
	"druid": {
		"name": "Druida / Druid",
		"max_health": 110.0,
		"speed": 5.0,
		"basic": {
			"type": "projectile", "range": 9.0, "combo_window": 0.9,
			"steps": [
				{"damage": 10.0, "time": 0.42, "projectile": "thorn", "speed": 14.0},
				{"damage": 10.0, "time": 0.42, "projectile": "thorn", "speed": 14.0},
				{"damage": 16.0, "time": 0.58, "projectile": "thorn", "speed": 14.0, "count": 2, "spread": 14.0, "heal_on_hit": 6.0},
			],
		},
		"dodge": {"style": "roll", "distance": 3.9, "time": 0.30, "cooldown": 0.9},
		"special": {
			"id": "grove", "name": "Bosque Vital / Living Grove", "cooldown": 12.0,
			"radius": 3.4, "heal_per_second": 9.0, "duration": 5.0,
		},
	},
}

# --- Races -------------------------------------------------------------------
const RACES := {
	"human": {"name": "Humano / Human", "perk": "Constrói 30% mais rápido / Builds 30% faster", "build_speed": 1.3},
	"dwarf": {"name": "Anão / Dwarf", "perk": "+1 pedra ou minério por golpe / +1 stone or ore per swing", "stone_bonus": 1, "ore_bonus": 1},
	"elf": {"name": "Elfo / Elf", "perk": "+5% de velocidade / +5% movement speed", "speed_mult": 1.05},
	"orc": {"name": "Orc / Orc", "perk": "+1 madeira por golpe / +1 wood per swing", "wood_bonus": 1},
}

const RESOURCES := {
	"wood": {"name": "Madeira / Wood", "color": Color("#b47b4e")},
	"stone": {"name": "Pedra / Stone", "color": Color("#a4adba")},
	"essence": {"name": "Essência / Essence", "color": Color("#bc91ed")},
	"hide": {"name": "Pele / Hide", "color": Color("#c89972")},
	"fiber": {"name": "Fibra / Fiber", "color": Color("#a5ae62")},
	"copper": {"name": "Cobre / Copper", "color": Color("#e18a56"), "tool": "stone_pick"},
	"iron": {"name": "Ferro / Iron", "color": Color("#c2c9d1"), "tool": "copper_pick"},
	"crystal": {"name": "Cristal / Crystal", "color": Color("#62d7c6"), "tool": "iron_pick"},
}

const MAP_LANDMARKS := {
	"Ponte / Bridge": Vector3(-45, 0, 4),
	"Bosque / Grove": Vector3(13, 0, 34),
	"Caverna / Cave": Vector3(39, 0, -25),
}

const WILD_ENCOUNTERS := [
	{"kind": "wolf", "pos": Vector3(6, 0, 28), "at_night": false},
	{"kind": "wolf", "pos": Vector3(17, 0, 48), "at_night": false},
	{"kind": "wolf", "pos": Vector3(28, 0, 44), "at_night": false},
	{"kind": "wolf", "pos": Vector3(-30, 0, -16), "at_night": false},
	{"kind": "goblin", "pos": Vector3(29, 0, -14), "at_night": false},
	{"kind": "spider", "pos": Vector3(38, 0, -40), "at_night": false},
	{"kind": "spider", "pos": Vector3(-55, 0, 12), "at_night": false},
	{"kind": "wolf", "pos": Vector3(6, 0, -11), "at_night": true},
	{"kind": "wolf", "pos": Vector3(-22, 0, 9), "at_night": true},
	{"kind": "goblin", "pos": Vector3(22, 0, -11), "at_night": true},
	{"kind": "goblin", "pos": Vector3(-18, 0, 24), "at_night": true},
	{"kind": "spider", "pos": Vector3(-56, 0, 27), "at_night": true},
]

# --- Creatures ---------------------------------------------------------------
# attack.shape: "circle" (radius, offset ahead), "cone" (range, angle) or
# "line" (length, width). windup is how long the ground warning is shown.
const ENEMIES := {
	"wolf": {
		"name": "Lobo / Wolf", "health": 58.0, "speed": 5.2, "radius": 0.55,
		"aggro": 14.0, "prefers_structures": false, "essence": 1,
		"attacks": [
			{"shape": "cone", "range": 2.35, "angle": 78.0, "windup": 0.45, "recover": 0.42, "damage": 16.0, "trigger": 2.05},
		],
	},
	"goblin": {
		"name": "Goblin", "health": 78.0, "speed": 4.0, "radius": 0.5,
		"aggro": 9.0, "prefers_structures": true, "essence": 1,
		"attacks": [
			{"shape": "circle", "radius": 1.38, "offset": 1.15, "windup": 0.64, "recover": 0.55, "damage": 22.0, "trigger": 1.85},
		],
	},
	"spider": {
		"name": "Aranha / Spider", "health": 68.0, "speed": 4.5, "radius": 0.65,
		"aggro": 13.0, "prefers_structures": false, "essence": 2,
		"attacks": [
			{"shape": "line", "length": 5.2, "width": 1.2, "windup": 0.72, "recover": 0.68, "damage": 20.0, "trigger": 4.6, "lunge": true},
		],
	},
	"troll": {
		"name": "Troll das Fendas / Rift Troll", "health": 950.0, "speed": 3.0, "radius": 1.2,
		"aggro": 18.0, "prefers_structures": false, "essence": 15, "boss": true,
		"attacks": [
			{"shape": "circle", "radius": 3.3, "offset": 1.8, "windup": 1.05, "recover": 0.85, "damage": 46.0, "trigger": 3.8},
			{"shape": "cone", "range": 4.4, "angle": 160.0, "windup": 0.82, "recover": 0.72, "damage": 34.0, "trigger": 3.6},
		],
	},
}

# --- Structures --------------------------------------------------------------
# --- Building -----------------------------------------------------------------
# The clearing starts with only the campfire. The stone hearth is upgraded in
# place; everything else is placed freely in build mode (B). `footprint` is the
# ground box (x = width along the structure, y = depth) used for placement.
const HEARTH := {"name": "Fogueira de Pedra / Stone Hearth", "kind": "hearth", "pos": Vector3(-2.85, 0, -0.65), "yaw": 0.0,
	"cost": {"wood": 4, "stone": 6}, "health": 360.0, "base_health": 220.0}

const BUILDABLES := {
	"wall": {"name": "Paliçada / Palisade", "kind": "wall", "length": 2.4, "footprint": Vector2(2.4, 0.5),
		"cost": {"wood": 3}, "health": 160.0, "info": "Segura as criaturas / Holds creatures back"},
	"torch": {"name": "Tocha / Torch", "kind": "torch", "footprint": Vector2(0.5, 0.5),
		"cost": {"wood": 2, "stone": 1}, "health": 60.0, "info": "Luz na noite / Light at night"},
	"tent": {"name": "Barraca / Tent", "kind": "tent", "footprint": Vector2(2.5, 2.5),
		"cost": {"wood": 8, "stone": 2}, "health": 180.0, "info": "Renascer aqui / Respawn here"},
	"chest": {"name": "Baú / Chest", "kind": "chest", "footprint": Vector2(1.2, 0.8),
		"cost": {"wood": 6}, "health": 120.0, "info": "+40 de espaço por recurso / +40 storage each"},
	"workbench": {"name": "Bancada / Workbench", "kind": "workbench", "footprint": Vector2(1.6, 1.0),
		"cost": {"wood": 8, "stone": 3}, "health": 150.0, "info": "Fabricar equipamento (E) / Craft gear (E)"},
	"tower": {"name": "Torre de Vigia / Watchtower", "kind": "tower", "footprint": Vector2(2.2, 2.2),
		"cost": {"wood": 10, "stone": 6, "essence": 3}, "health": 300.0, "range": 10.0, "damage": 12.0, "rate": 1.4,
		"info": "Atira nas criaturas / Shoots creatures"},
	"cabin": {"name": "Cabana / Cabin", "kind": "cabin", "footprint": Vector2(3.9, 3.5),
		"cost": {"wood": 16, "stone": 5}, "health": 280.0, "info": "Abrigo e renascimento / Shelter and respawn"},
	"beacon": {"name": "Farol de Fenda / Rift Beacon", "kind": "beacon", "footprint": Vector2(1.2, 1.2),
		"cost": {"wood": 6, "stone": 8, "essence": 4}, "health": 160.0, "info": "Invoca uma incursão / Summons a raid"},
	"forge": {"name": "Forja / Forge", "kind": "forge", "footprint": Vector2(1.65, 1.25),
		"cost": {"wood": 6, "stone": 10}, "health": 180.0, "info": "Trabalha minério (E) / Works ore (E)"},
}
const BUILD_ORDER := ["wall", "torch", "tent", "chest", "workbench", "tower", "cabin", "beacon", "forge"]

# --- Storage and crafting ----------------------------------------------------------
## The group stash holds this much of each resource; every chest adds more.
## Gathering past the cap is wasted, so a chest is the first thing worth building.
const STASH_BASE := 30
const STASH_PER_CHEST := 40

## Personal gear crafted at a workbench (hold E next to it). Paid from the group
## stash, kept by the crafter for the whole session; the host applies the effects.
const RECIPES := {
	"sharp_axe": {"name": "Machado Afiado / Sharp Axe", "cost": {"wood": 6, "stone": 2},
		"info": "+1 madeira por golpe / +1 wood per swing", "wood_bonus": 1},
	"stone_pick": {"name": "Picareta de Pedra / Stone Pick", "cost": {"wood": 4, "stone": 5},
		"info": "Extrai cobre / Mines copper"},
	"tempered_weapon": {"name": "Arma Temperada / Tempered Weapon", "cost": {"wood": 4, "stone": 8, "essence": 2},
		"info": "+20% de dano / +20% damage", "damage_mult": 1.2},
	"leather_armor": {"name": "Armadura de Couro / Leather Armor", "cost": {"fiber": 3, "hide": 4},
		"info": "+25 de vida máxima / +25 max health", "armor": 1, "health_bonus": 25.0},
	"copper_pick": {"name": "Picareta de Cobre / Copper Pick", "cost": {"wood": 4, "copper": 5}, "requires": "stone_pick", "station": "forge",
		"info": "Extrai ferro / Mines iron"},
	"iron_pick": {"name": "Picareta de Ferro / Iron Pick", "cost": {"wood": 4, "iron": 5}, "requires": "copper_pick", "station": "forge",
		"info": "Extrai cristal / Mines crystal"},
	"iron_armor": {"name": "Armadura de Ferro / Iron Armor", "cost": {"iron": 8, "hide": 2}, "station": "forge",
		"info": "+45 de vida máxima / +45 max health", "armor": 2, "health_bonus": 45.0},
	"runic_armor": {"name": "Armadura Rúnica / Runic Armor", "cost": {"crystal": 5, "iron": 4, "essence": 8}, "requires": "iron_armor", "station": "forge",
		"info": "+60 de vida e +10% de dano / +60 max health, +10% damage", "armor": 3, "health_bonus": 60.0, "damage_mult": 1.1},
}
const RECIPE_ORDER := ["sharp_axe", "stone_pick", "tempered_weapon", "leather_armor", "copper_pick", "iron_pick", "iron_armor", "runic_armor"]
const CRAFT_REACH := 2.6
## Free placement limits (metres).
const BUILD_REACH := 7.0
const BUILD_AREA := 66.0

const EXPLORATION_GOALS := [
	{"type": "build", "kind": "workbench", "count": 1, "text": "Monte uma bancada onde quiser / Build a workbench anywhere"},
	{"type": "build", "kind": "cabin", "count": 1, "text": "Construa sua cabana / Build your cabin"},
	{"type": "gear", "item": "stone_pick", "text": "Fabrique uma picareta de pedra / Craft a stone pick"},
	{"type": "build", "kind": "forge", "count": 1, "text": "Construa uma forja para fundir minério / Build a forge for smelting"},
	{"type": "gear", "item": "copper_pick", "text": "Explore a encosta em busca de cobre / Explore the ridge for copper"},
	{"type": "gear", "item": "iron_armor", "text": "Traga ferro da caverna / Bring back iron from the cave"},
	{"type": "gear", "item": "runic_armor", "text": "Forje armadura com os cristais da caverna / Craft armor from cave crystals"},
]

# --- Day plan ----------------------------------------------------------------
# The night arrives on a timer whether the camp is ready or not. Objectives are
# suggestions: build counts accept structures placed anywhere, in any order.
const DAYS := [
	{
		"title": "Dia 1 — A Clareira / Day 1 — The Clearing",
		"objectives": [
			{"type": "collect", "resource": "wood", "amount": 10, "text": "Colete madeira / Gather wood"},
			{"type": "collect", "resource": "stone", "amount": 6, "text": "Colete pedra / Gather stone"},
			{"type": "build", "kind": "hearth", "count": 1, "text": "Reforce a fogueira / Reinforce the hearth"},
			{"type": "build", "kind": "wall", "count": 2, "text": "Erga 2 paliçadas (B) / Raise 2 palisades (B)"},
			{"type": "survive", "text": "Sobreviva à noite / Survive the night"},
		],
		"wave": {"wolf": 4, "goblin": 3},
	},
	{
		"title": "Dia 2 — O Refúgio / Day 2 — The Refuge",
		"objectives": [
			{"type": "build", "kind": "tent", "count": 1, "text": "Monte uma barraca / Pitch a tent"},
			{"type": "build", "kind": "chest", "count": 1, "text": "Construa um baú / Build a chest"},
			{"type": "build", "kind": "workbench", "count": 1, "text": "Monte uma bancada / Set up a workbench"},
			{"type": "craft", "count": 1, "text": "Fabrique um equipamento / Craft a piece of gear"},
			{"type": "survive", "text": "Sobreviva à noite / Survive the night"},
		],
		"wave": {"wolf": 5, "goblin": 4, "spider": 3},
	},
	{
		"title": "Dia 3 — O Troll das Fendas / Day 3 — The Rift Troll",
		"objectives": [
			{"type": "build", "kind": "tower", "count": 1, "text": "Construa uma torre de vigia / Build a watchtower"},
			{"type": "repair", "text": "Repare as estruturas / Repair damaged structures"},
			{"type": "boss", "text": "Derrote o Troll das Fendas / Defeat the Rift Troll"},
		],
		"wave": {"troll": 1, "wolf": 4, "goblin": 3, "spider": 2},
	},
]
# Endless nights after the plan: scaled from the last wave.
const ENDLESS_WAVE := {"wolf": 5, "goblin": 4, "spider": 3}

# Rifts open at dusk on the edge of the clearing and spawn the night wave.
const RIFTS: Array[Vector3] = [
	Vector3(11.5, 0, -11.0),
	Vector3(12.0, 0, 9.5),
	Vector3(-11.5, 0, 11.5),
	Vector3(1.5, 0, -13.2),
]

const HEARTH_POS := Vector3(-2.85, 0, -0.65)


## Catalog data for a placed structure entry ({kind, pos, yaw, ...}).
static func structure_data(entry: Dictionary) -> Dictionary:
	var kind := str(entry.get("kind", ""))
	var base: Dictionary = HEARTH if kind == "hearth" else BUILDABLES.get(kind, {})
	var data := base.duplicate()
	data["pos"] = entry.get("pos", data.get("pos", Vector3.ZERO))
	data["yaw"] = float(entry.get("yaw", data.get("yaw", 0.0)))
	return data


static func class_kit(class_id: String) -> Dictionary:
	return CLASSES.get(class_id, CLASSES["guardian"])


static func race_perks(race_id: String) -> Dictionary:
	return RACES.get(race_id, RACES["human"])


static func day_plan(day: int) -> Dictionary:
	if day >= 1 and day <= DAYS.size():
		return DAYS[day - 1]
	var scale := day - DAYS.size()
	var wave := {}
	for kind: String in ENDLESS_WAVE:
		wave[kind] = int(ENDLESS_WAVE[kind]) + scale
	if day % 3 == 0:
		wave["troll"] = 1
	return {
		"title": "Dia %d — O Ermo Desperta / Day %d — The Wilds Awaken" % [day, day],
		"objectives": [
			{"type": "repair", "text": "Mantenha o acampamento de pé / Keep the camp standing"},
			{"type": "survive", "text": "Sobreviva à noite / Survive the night"},
		],
		"wave": wave,
	}

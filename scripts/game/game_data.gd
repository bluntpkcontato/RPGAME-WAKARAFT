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
		"dodge": {"style": "shield_dash", "distance": 3.8, "time": 0.27, "charges": 2, "recharge": 2.2},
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
		"dodge": {"style": "blink", "distance": 4.5, "time": 0.20, "charges": 2, "recharge": 2.6},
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
		"dodge": {"style": "roll", "distance": 4.7, "time": 0.40, "charges": 2, "recharge": 2.0},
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
		"dodge": {"style": "roll", "distance": 4.1, "time": 0.39, "charges": 2, "recharge": 2.4},
		"special": {
			"id": "grove", "name": "Bosque Vital / Living Grove", "cooldown": 12.0,
			"radius": 3.4, "heal_per_second": 9.0, "duration": 5.0,
		},
	},
}

const TECHNIQUES := {
	"guardian": {"name": "Bastião / Bastion", "info": "Protege você e aliados atrás do escudo por 3 s. / Protects you and allies behind the shield for 3s.", "cooldown": 13.0},
	"arcanist": {"name": "Passo Glacial / Glacial Step", "info": "Após o lampejo, congele o chão que deixou para trás. / After blinking, freeze the ground you left behind.", "cooldown": 10.0},
	"ranger": {"name": "Disparo de Retorno / Return Shot", "info": "Após rolar, dispare uma flecha potente na direção da mira. / After rolling, fire a powerful arrow where you aim.", "cooldown": 8.0},
	"druid": {"name": "Raízes Protetoras / Warding Roots", "info": "Prende inimigos e restaura vida perto de você. / Roots enemies and heals nearby allies.", "cooldown": 13.0},
}
const HEALTH_POTION_HEAL := 42.0
const HEALTH_POTION_CAP := 5
## Buff potions: personal bag (survival status), drunk from the Tab window or
## from the Tab window. Effects last BUFF_SECONDS.
const BUFF_POTIONS := {"strength": "strength_potion", "defense": "defense_potion"}
const BUFF_SECONDS := 60.0
## Spider venom: damage each second while poisoned (never kills, leaves 1 hp).
const POISON_DPS := 3.0
## Bandage: heals BANDAGE_HEAL over BANDAGE_SECONDS. Antidote: cures venom and
## wards it off for ANTIDOTE_WARD seconds.
const BANDAGE_HEAL := 36.0
const BANDAGE_SECONDS := 6.0
const ANTIDOTE_WARD := 90.0
## First-aid items in the bag, used by Z (antidote when poisoned, else bandage).
const AID_ITEMS := ["antidote", "bandage"]
const STRENGTH_DAMAGE := 1.25
const DEFENSE_TAKEN := 0.7
const MEAT_HUNGER := 40.0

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
	# Processed at the workbench (RECIPES with "yield"); never gathered.
	"plank": {"name": "Tábua / Plank", "color": Color("#d9a566"), "processed": true},
	"block": {"name": "Bloco / Block", "color": Color("#8d97a8"), "processed": true},
	"leather": {"name": "Couro / Leather", "color": Color("#9a6440"), "processed": true},
	# Creature drops (enemy_killed). Meat also feeds you when the bag has no fruit.
	"meat": {"name": "Carne / Meat", "color": Color("#c4574f"), "drop": true},
	"goblin_ear": {"name": "Orelha de Goblin / Goblin Ear", "color": Color("#7fb04a"), "drop": true},
	"goblin_fang": {"name": "Presa de Goblin / Goblin Fang", "color": Color("#e6dcc0"), "drop": true},
	"troll_goo": {"name": "Meleca de Troll / Troll Goo", "color": Color("#9be04a"), "drop": true},
	"slime_gel": {"name": "Geleia de Gosma / Slime Gel", "color": Color("#8fd45a"), "drop": true},
	"slime_core": {"name": "Núcleo de Gosma / Slime Core", "color": Color("#d8e86a"), "drop": true},
	"bone_dust": {"name": "Pó de Osso / Bone Dust", "color": Color("#e8e0c8"), "drop": true},
	"soul_ember": {"name": "Brasa de Alma / Soul Ember", "color": Color("#6ff0b8"), "drop": true},
	"cursed_page": {"name": "Página Amaldiçoada / Cursed Page", "color": Color("#8a5cc7"), "drop": true},
	# Food (G eats the best fit). Fished, foraged, or cooked at a spit.
	"raw_fish": {"name": "Peixe Cru / Raw Fish", "color": Color("#8fb4c8"), "food": true},
	"mushroom": {"name": "Cogumelo / Mushroom", "color": Color("#c9a07a"), "food": true},
	"honey": {"name": "Favo de Mel / Honeycomb", "color": Color("#f1b53c"), "food": true},
	"grilled_fish": {"name": "Peixe Assado / Grilled Fish", "color": Color("#d98a4a"), "food": true, "processed": true},
	"roasted_meat": {"name": "Carne Assada / Roasted Meat", "color": Color("#b85a3a"), "food": true, "processed": true},
}

## What each food does when eaten: hunger restored and health healed. Fruit
## lives in the personal bag; the rest comes from the group stash. Cooking
## at a spit turns raw food into far better meals.
const FOODS := {
	"fruit": {"hunger": 26.0, "heal": 0.0},
	"meat": {"hunger": 40.0, "heal": 0.0},
	"raw_fish": {"hunger": 18.0, "heal": 0.0},
	"mushroom": {"hunger": 14.0, "heal": 4.0},
	"honey": {"hunger": 22.0, "heal": 18.0},
	"grilled_fish": {"hunger": 48.0, "heal": 12.0},
	"roasted_meat": {"hunger": 65.0, "heal": 16.0},
}
## Fishing: seconds the fish takes to bite, and how long you have to strike.
const FISH_BITE_WAIT := Vector2(2.4, 6.0)
const FISH_STRIKE_WINDOW := 0.95

const MAP_LANDMARKS := {
	"Ponte / Bridge": Vector3(-45, 0, 4),
	"Bosque / Grove": Vector3(13, 0, 34),
	"Caverna / Cave": Vector3(39, 0, -25),
	"Pomar / Orchard": Vector3(-105, 0, 4),
	"Vigia / Lookout": Vector3(105, 4.5, -92),
	"Mirante / Lookout": Vector3(32, 0, 21),
	"Ruínas / Ruins": Vector3(28, 2.8, 107),
	"Lagoa / Pond": Vector3(104, 0, 51),
	"Vila / Village": Vector3(-196, 2.6, 4),
}

## Playable world rectangle on X/Z (walls sit just outside). The west strip
## beyond x = -160 holds the village (expanded 2026-12-10).
const WORLD_MIN := Vector2(-240, -150)
const WORLD_MAX := Vector2(160, 150)
## Legacy symmetric extents of the original map (east/north/south unchanged).
const WORLD_HALF_EXTENTS := Vector2(160, 150)
const VILLAGE_CENTER := Vector3(-196, 2.6, 4)


## True when `flat` (x, z) lies inside the world shrunk by `margin` metres.
static func in_world(flat: Vector2, margin := 0.0) -> bool:
	return flat.x > WORLD_MIN.x + margin and flat.x < WORLD_MAX.x - margin and flat.y > WORLD_MIN.y + margin and flat.y < WORLD_MAX.y - margin
const FRUIT_CAP := 8
const FRUIT_HUNGER := 26.0
const HUNGER_DRAIN := 0.18
const HUNGER_LOW := 25.0

const WAYSTONE_CENTER := Vector3(28, 2.8, 118.8)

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
	{"kind": "wolf", "pos": Vector3(-122, 0, 14), "at_night": false},
	{"kind": "goblin", "pos": Vector3(19, 0, 90), "at_night": false},
	{"kind": "spider", "pos": Vector3(51, 0, 125), "at_night": true},
	{"kind": "wolf", "pos": Vector3(88, 0, 49), "at_night": false},
	{"kind": "goblin", "pos": Vector3(113, 0, -102), "at_night": true},
	# Orchard slimes ooze around the clearing by day.
	{"kind": "slime", "pos": Vector3(12, 0, 34), "at_night": false},
	{"kind": "slime", "pos": Vector3(-26, 0, -22), "at_night": false},
	{"kind": "slime", "pos": Vector3(36, 0, -30), "at_night": false},
	# Skeleton mages haunt the edge of the Waystone Ruins (28, 0, 107), outside the guardian fight.
	{"kind": "skeleton_mage", "pos": Vector3(8, 0, 94), "at_night": false},
	{"kind": "skeleton_mage", "pos": Vector3(44, 0, 92), "at_night": true},
	{"kind": "skeleton_mage", "pos": Vector3(-48, 0, 30), "at_night": true},
]

# --- Creatures ---------------------------------------------------------------
# attack.shape: "circle" (radius, offset ahead), "cone" (range, angle) or
# "line" (length, width). windup is how long the ground warning is shown.
const RECOVERY_DAMAGE_MULT := 1.25
const LUNGE_TIME := 0.24
const RAMP_HEIGHT := 3.2
const RAMP_LENGTH := 6.0
const BUILDER_LOOKOUT := Vector3(32, 0, 21)

const ENEMIES := {
	"waystone_sentinel": {
		"name": "Sentinela do Marco / Waystone Sentinel", "health": 310.0, "speed": 2.85, "radius": 1.13,
		"aggro": 19.0, "boss": true,
		"attacks": [
			{"shape": "cone", "range": 4.45, "angle": 106.0, "windup": 0.88, "recover": 0.82, "damage": 23.0, "trigger": 3.7},
			{"shape": "line", "length": 8.2, "width": 2.1, "windup": 1.12, "recover": 0.82, "damage": 28.0, "trigger": 7.0},
			{"shape": "circle", "radius": 3.45, "windup": 1.25, "recover": 1.15, "damage": 32.0, "trigger": 2.85},
		],
		"rupture": {"shape": "circle", "radius": 5.15, "windup": 1.35, "recover": 1.20, "damage": 37.0, "trigger": 4.65},
	},
	"wolf": {
		"name": "Lobo / Wolf", "health": 58.0, "speed": 5.2, "radius": 0.55,
		"aggro": 14.0, "prefers_structures": false, "essence": 1,
		"attacks": [
			{"shape": "cone", "range": 2.65, "angle": 100.0, "windup": 0.48, "recover": 0.62, "damage": 20.0, "trigger": 2.3},
			{"shape": "line", "length": 5.0, "width": 1.5, "windup": 0.65, "recover": 0.9, "damage": 26.0, "trigger": 4.6, "lunge": true},
		],
	},
	"goblin": {
		"name": "Goblin", "health": 78.0, "speed": 4.0, "radius": 0.5,
		"aggro": 9.0, "prefers_structures": true, "essence": 1,
		"attacks": [
			{"shape": "circle", "radius": 1.65, "offset": 1.15, "windup": 0.58, "recover": 0.65, "damage": 24.0, "trigger": 2.1},
			{"shape": "cone", "range": 3.2, "angle": 145.0, "windup": 0.95, "recover": 1.05, "damage": 32.0, "trigger": 2.8},
		],
	},
	"spider": {
		"name": "Aranha / Spider", "health": 68.0, "speed": 4.5, "radius": 0.65,
		"aggro": 13.0, "prefers_structures": false, "essence": 2,
		"attacks": [
			{"shape": "line", "length": 5.8, "width": 1.6, "windup": 0.7, "recover": 0.85, "damage": 24.0, "trigger": 5.2, "lunge": true, "poison": 8.0},
			{"shape": "circle", "radius": 2.5, "windup": 0.82, "recover": 0.95, "damage": 18.0, "trigger": 2.2, "poison": 10.0},
		],
	},
	# Small, weak and common (the first enemy of the day): spits acid (line,
	# poisons) from a short distance and hops onto its target (lunge).
	"slime": {
		"name": "Gosma do Pomar / Orchard Slime", "health": 40.0, "speed": 2.6, "radius": 0.45,
		"aggro": 10.0, "prefers_structures": false, "essence": 1,
		"attacks": [
			{"shape": "line", "length": 5.0, "width": 0.9, "windup": 0.75, "recover": 0.8, "damage": 9.0, "trigger": 4.6, "poison": 4.0, "fx": "acid_spit"},
			{"shape": "line", "length": 3.6, "width": 1.4, "windup": 0.6, "recover": 0.9, "damage": 13.0, "trigger": 3.3, "lunge": true},
		],
	},
	# Ranged caster: keeps keep_distance from its target, hurls a soul-fire bolt
	# (line) and opens a grave under the target (circle ahead, poisons). "fx"
	# picks the spell effect in enemy._rpc_spell_fx. Lives near the Waystone
	# Ruins and comes through the rifts from the second night.
	"skeleton_mage": {
		"name": "Mago Esqueleto / Skeleton Mage", "health": 70.0, "speed": 3.3, "radius": 0.5,
		"aggro": 16.0, "prefers_structures": false, "essence": 2, "keep_distance": 5.5,
		"attacks": [
			{"shape": "line", "length": 9.5, "width": 1.3, "windup": 0.9, "recover": 0.7, "damage": 19.0, "trigger": 8.5, "fx": "soul_bolt"},
			{"shape": "circle", "radius": 2.1, "offset": 5.0, "windup": 1.15, "recover": 0.9, "damage": 15.0, "trigger": 7.0, "poison": 7.0, "fx": "grave_burst"},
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
	"ramp": {"name": "Rampa / Ramp", "kind": "ramp", "footprint": Vector2(2.4, RAMP_LENGTH),
		"cost": {"wood": 6, "stone": 2}, "health": 200.0, "info": "Alcança lugares altos / Reach high places"},
	"wall": {"name": "Paliçada / Palisade", "kind": "wall", "length": 2.4, "footprint": Vector2(2.4, 0.5),
		"cost": {"wood": 3}, "health": 160.0, "info": "Segura as criaturas / Holds creatures back"},
	"torch": {"name": "Tocha / Torch", "kind": "torch", "footprint": Vector2(0.5, 0.5),
		"cost": {"wood": 2, "stone": 1}, "health": 60.0, "info": "Luz na noite / Light at night"},
	"tent": {"name": "Barraca / Tent", "kind": "tent", "footprint": Vector2(2.5, 2.5), "tier": 1,
		"cost": {"wood": 8, "stone": 2}, "health": 180.0, "info": "Renascer aqui / Respawn here"},
	"chest": {"name": "Baú / Chest", "kind": "chest", "footprint": Vector2(1.2, 0.8), "tier": 1,
		"cost": {"wood": 6}, "health": 120.0, "info": "+40 de espaço por recurso / +40 storage each"},
	"workbench": {"name": "Bancada / Workbench", "kind": "workbench", "footprint": Vector2(1.6, 1.0),
		"cost": {"wood": 8, "stone": 3}, "health": 150.0, "info": "Fabricar equipamento (E) / Craft gear (E)"},
	"tower": {"name": "Torre de Vigia / Watchtower", "kind": "tower", "footprint": Vector2(2.2, 2.2), "tier": 1,
		"cost": {"plank": 4, "block": 4, "essence": 3}, "health": 300.0, "range": 10.0, "damage": 12.0, "rate": 1.4,
		"info": "Atira nas criaturas / Shoots creatures"},
	"cabin": {"name": "Cabana / Cabin", "kind": "cabin", "footprint": Vector2(3.9, 3.5), "tier": 1,
		"cost": {"plank": 6, "block": 3}, "health": 280.0, "info": "Abrigo e renascimento / Shelter and respawn"},
	"beacon": {"name": "Farol de Fenda / Rift Beacon", "kind": "beacon", "footprint": Vector2(1.2, 1.2), "tier": 1,
		"cost": {"wood": 6, "stone": 8, "essence": 4}, "health": 160.0, "info": "Invoca uma incursão / Summons a raid"},
	"forge": {"name": "Forja / Forge", "kind": "forge", "footprint": Vector2(1.65, 1.25), "tier": 1,
		"cost": {"wood": 6, "stone": 10}, "health": 180.0, "info": "Trabalha minério (E) / Works ore (E)"},
	"alchemy": {"name": "Bancada de Poções / Potion Bench", "kind": "alchemy", "footprint": Vector2(1.9, 1.1), "tier": 1,
		"cost": {"wood": 6, "stone": 4, "essence": 2}, "health": 150.0, "info": "Prepara poções (E) / Brews potions (E)"},
}
const BUILD_ORDER := ["wall", "torch", "workbench", "tent", "chest", "tower", "cabin", "beacon", "ramp", "forge", "alchemy"]

## Crafting levels: 0 by hand, 1 workbench, 2 forge (3, an arcane table, later).
## A building with "tier" >= 1 goes up only within STATION_RADIUS of a built
## station of at least that level.
const STATION_TIERS := {"workbench": 1, "forge": 2}
const STATION_RADIUS := 10.0

# --- Storage and crafting ----------------------------------------------------------
## The group stash holds this much of each resource; every chest adds more.
## Gathering past the cap is wasted, so a chest is the first thing worth building.
const STASH_BASE := 30
const STASH_PER_CHEST := 40

## Personal gear crafted at a workbench (hold E next to it). Paid from the group
## stash, kept by the crafter for the whole session; the host applies the effects.
const RECIPES := {
	"stone_axe": {"name": "Machado de Pedra / Stone Axe", "cost": {"wood": 4, "stone": 3},
		"info": "+1 madeira por golpe / +1 wood per swing", "slot": "axe", "tier": 1, "wood_bonus": 1},
	"sharp_axe": {"name": "Machado Afiado / Sharp Axe", "cost": {"wood": 6, "stone": 4},
		"info": "+2 madeira por golpe / +2 wood per swing", "slot": "axe", "tier": 2, "wood_bonus": 2},
	"stone_pick": {"name": "Picareta de Pedra / Stone Pick", "cost": {"wood": 4, "stone": 5},
		"info": "Extrai cobre, +1 pedra / Mines copper, +1 stone", "slot": "pick", "tier": 1, "stone_bonus": 1},
	"tempered_weapon": {"name": "Arma Temperada / Tempered Weapon", "cost": {"wood": 4, "stone": 8, "essence": 2},
		"info": "+20% de dano / +20% damage", "slot": "weapon", "tier": 1, "damage_mult": 1.2},
	"leather_armor": {"name": "Armadura de Couro / Leather Armor", "cost": {"fiber": 3, "leather": 2},
		"info": "+25 de vida máxima / +25 max health", "slot": "armor", "armor": 1, "tier": 1, "health_bonus": 25.0},
	"copper_axe": {"name": "Machado de Cobre / Copper Axe", "cost": {"wood": 4, "copper": 6}, "requires": "sharp_axe", "station": "forge",
		"info": "+3 madeira por golpe / +3 wood per swing", "slot": "axe", "tier": 3, "wood_bonus": 3},
	"copper_pick": {"name": "Picareta de Cobre / Copper Pick", "cost": {"wood": 4, "copper": 5}, "requires": "stone_pick", "station": "forge",
		"info": "Extrai ferro, +1 pedra e minério / Mines iron, +1 stone and ore", "slot": "pick", "tier": 2, "stone_bonus": 1, "ore_bonus": 1},
	"iron_axe": {"name": "Machado de Ferro / Iron Axe", "cost": {"wood": 4, "iron": 6}, "requires": "copper_axe", "station": "forge",
		"info": "+4 madeira por golpe / +4 wood per swing", "slot": "axe", "tier": 4, "wood_bonus": 4},
	"iron_pick": {"name": "Picareta de Ferro / Iron Pick", "cost": {"wood": 4, "iron": 5}, "requires": "copper_pick", "station": "forge",
		"info": "Extrai cristal, +2 pedra e +1 minério / Mines crystal, +2 stone, +1 ore", "slot": "pick", "tier": 3, "stone_bonus": 2, "ore_bonus": 1},
	"iron_armor": {"name": "Armadura de Ferro / Iron Armor", "cost": {"iron": 8, "leather": 1}, "station": "forge",
		"info": "+45 de vida máxima / +45 max health", "slot": "armor", "armor": 2, "tier": 2, "health_bonus": 45.0},
	"diamond_axe": {"name": "Machado de Diamante / Diamond Axe", "cost": {"crystal": 5, "iron": 3, "essence": 4}, "requires": "iron_axe", "station": "forge",
		"info": "+5 madeira e +5% de dano / +5 wood, +5% damage", "slot": "axe", "tier": 5, "wood_bonus": 5, "damage_mult": 1.05},
	"runic_armor": {"name": "Armadura Rúnica / Runic Armor", "cost": {"crystal": 5, "iron": 4, "essence": 8}, "requires": "iron_armor", "station": "forge",
		"info": "+60 de vida e +10% de dano / +60 max health, +10% damage", "slot": "armor", "armor": 3, "tier": 3, "health_bonus": 60.0, "damage_mult": 1.1},
	"health_potion": {"name": "Poção de Cura / Healing Potion", "cost": {"fiber": 2, "essence": 1}, "station": "alchemy", "also_at": "workbench",
		"info": "Restaura 42 de vida / Restores 42 health", "consumable": true},
	"strength_potion": {"name": "Poção de Força / Strength Potion", "cost": {"goblin_fang": 2, "meat": 1, "essence": 1}, "station": "alchemy",
		"info": "+25% de dano por 60 s / +25% damage for 60 s", "consumable": true, "buff": "strength"},
	"defense_potion": {"name": "Poção de Defesa / Defense Potion", "cost": {"goblin_ear": 2, "troll_goo": 1, "hide": 1}, "station": "alchemy",
		"info": "-30% de dano recebido por 60 s / -30% damage taken for 60 s", "consumable": true, "buff": "defense"},
	"bandage": {"name": "Bandagem / Bandage", "cost": {"fiber": 3, "hide": 1}, "consumable": true,
		"info": "Cura 36 de vida em 6 s · Atalho Z / Heals 36 health over 6 s · Key Z"},
	"antidote": {"name": "Antídoto / Antidote", "cost": {"mushroom": 2, "honey": 1}, "station": "alchemy", "consumable": true,
		"info": "Cura veneno e protege por 90 s · Atalho Z / Cures venom, wards it for 90 s · Key Z"},
	"fishing_rod": {"name": "Vara de Pesca / Fishing Rod", "cost": {"wood": 3, "fiber": 3},
		"info": "Pesque nas margens de rios e lagoas (E) / Fish from river and pond banks (E)"},
	# Cooked at a spit (by the camp fire or in the village); to the stash.
	"grilled_fish": {"name": "Peixe Assado / Grilled Fish", "cost": {"raw_fish": 1, "wood": 1}, "yield": {"grilled_fish": 1}, "station": "cooking",
		"info": "+48 fome e +12 vida / +48 hunger, +12 health"},
	"roasted_meat": {"name": "Carne Assada / Roasted Meat", "cost": {"meat": 1, "wood": 1}, "yield": {"roasted_meat": 1}, "station": "cooking",
		"info": "+65 fome e +16 vida / +65 hunger, +16 health"},
	# Processed materials: they go to the group stash, any number of times.
	"planks": {"name": "Tábuas / Planks", "cost": {"wood": 4}, "yield": {"plank": 2},
		"info": "Para cabana e torre / For cabin and tower"},
	"blocks": {"name": "Blocos / Blocks", "cost": {"stone": 4}, "yield": {"block": 2},
		"info": "Para cabana e torre / For cabin and tower"},
	"tanned_leather": {"name": "Couro Curtido / Tanned Leather", "cost": {"hide": 2}, "yield": {"leather": 1},
		"info": "Para armaduras / For armor"},
}
const RECIPE_ORDER := ["stone_axe", "sharp_axe", "stone_pick", "tempered_weapon", "leather_armor", "copper_axe", "copper_pick", "iron_axe", "iron_pick", "iron_armor", "diamond_axe", "runic_armor", "health_potion", "strength_potion", "defense_potion", "antidote", "bandage", "fishing_rod", "grilled_fish", "roasted_meat", "planks", "blocks", "tanned_leather"]

## Equipment slots (Tab window). Each gear recipe names its "slot" and "tier";
## only the item worn in a slot adds its stats. A slot nobody picked wears the
## highest tier owned, and "" is the starting item named here.
const GEAR_SLOTS := ["weapon", "armor", "axe", "pick"]
const SLOT_INFO := {
	"weapon": {"name": "Arma / Weapon", "default": "Arma da classe / Class weapon", "icon": "class_weapon"},
	"armor": {"name": "Armadura / Armor", "default": "Roupa inicial / Starting clothes", "icon": "clothes"},
	"axe": {"name": "Machado / Axe", "default": "Machado básico / Basic axe", "icon": "basic_axe"},
	"pick": {"name": "Picareta / Pick", "default": "Sem picareta / No pick", "icon": "no_pick"},
}
const CRAFT_REACH := 2.6
## Free placement limits (metres).
const BUILD_REACH := 7.0
const BUILD_MARGIN := 4.0

const EXPLORATION_GOALS := [
	{"type": "build", "kind": "workbench", "count": 1, "text": "Monte uma bancada onde quiser / Build a workbench anywhere"},
	{"type": "build", "kind": "cabin", "count": 1, "text": "Construa sua cabana (tábuas e blocos na bancada) / Build your cabin (planks and blocks at the workbench)"},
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
		"wave": {"wolf": 4, "goblin": 3, "slime": 3},
	},
	{
		"title": "Dia 2 — O Refúgio / Day 2 — The Refuge",
		"objectives": [
			{"type": "build", "kind": "workbench", "count": 1, "text": "Monte uma bancada / Set up a workbench"},
			{"type": "build", "kind": "tent", "count": 1, "text": "Monte uma barraca perto da bancada / Pitch a tent by the workbench"},
			{"type": "build", "kind": "chest", "count": 1, "text": "Construa um baú / Build a chest"},
			{"type": "craft", "count": 1, "text": "Fabrique um equipamento / Craft a piece of gear"},
			{"type": "survive", "text": "Sobreviva à noite / Survive the night"},
		],
		"wave": {"wolf": 5, "goblin": 4, "spider": 3, "skeleton_mage": 1},
	},
	{
		"title": "Dia 3 — O Troll das Fendas / Day 3 — The Rift Troll",
		"objectives": [
			{"type": "build", "kind": "tower", "count": 1, "text": "Construa uma torre de vigia / Build a watchtower"},
			{"type": "repair", "text": "Repare as estruturas / Repair damaged structures"},
			{"type": "boss", "text": "Derrote o Troll das Fendas / Defeat the Rift Troll"},
		],
		"wave": {"troll": 1, "wolf": 4, "goblin": 3, "spider": 2, "skeleton_mage": 2},
	},
]
# Endless nights after the plan: scaled from the last wave.
const ENDLESS_WAVE := {"wolf": 5, "goblin": 4, "spider": 3, "skeleton_mage": 2}

# Rifts open at dusk on the edge of the clearing and spawn the night wave.
const RIFTS: Array[Vector3] = [
	Vector3(11.5, 0, -11.0),
	Vector3(12.0, 0, 9.5),
	Vector3(-11.5, 0, 11.5),
	Vector3(1.5, 0, -13.2),
]

const HEARTH_POS := Vector3(-2.85, 0, -0.65)


## Catalog data for a placed structure entry ({kind, pos, yaw, ...}).
## Gear items of one slot, lowest tier first.
static func slot_items(slot: String) -> Array[String]:
	var items: Array[String] = []
	for id: String in RECIPE_ORDER:
		if str(RECIPES[id].get("slot", "")) == slot:
			items.append(id)
	items.sort_custom(func(a: String, b: String) -> bool: return int(RECIPES[a]["tier"]) < int(RECIPES[b]["tier"]))
	return items


static func structure_data(entry: Dictionary) -> Dictionary:
	var kind := str(entry.get("kind", ""))
	var base: Dictionary = HEARTH if kind == "hearth" else BUILDABLES.get(kind, {})
	var data := base.duplicate()
	data["pos"] = entry.get("pos", data.get("pos", Vector3.ZERO))
	data["yaw"] = float(entry.get("yaw", data.get("yaw", 0.0)))
	return data


## Returns 50% (floored) of a buildable's cost when dismantling a structure.
static func dismantle_refund(kind: String) -> Dictionary:
	var cost: Dictionary = BUILDABLES.get(kind, {}).get("cost", {})
	var refund := {}
	for res: String in cost:
		var back := int(cost[res]) / 2
		if back > 0:
			refund[res] = back
	return refund


static func class_kit(class_id: String) -> Dictionary:
	return CLASSES.get(class_id, CLASSES["guardian"])


## What each class does better away from the fight (on top of the race perk).
const CLASS_PERKS := {
	"guardian": {"perk": "Constrói 35% e repara 40% mais rápido / Builds 35% and repairs 40% faster",
		"build_speed": 1.35, "repair_speed": 1.4},
	"arcanist": {"perk": "+1 essência nos próprios abates e sente as fendas de dia / +1 essence on own kills, senses rifts by day",
		"kill_essence": 1, "rift_sense": true},
	"ranger": {"perk": "+2 pele nos lobos que abate e rastreia inimigos a 30 m / +2 hide from own wolf kills, tracks enemies within 30 m",
		"kill_hide": 2, "track_radius": 30.0},
	"druid": {"perk": "Arbustos rendem +1 fruta e frutas alimentam 50% mais e curam 8 / Bushes give +1 fruit; fruit feeds 50% more and heals 8",
		"fruit_bonus": 1, "fruit_hunger": 1.5, "fruit_heal": 8.0},
}


static func class_perks(class_id: String) -> Dictionary:
	return CLASS_PERKS.get(class_id, {})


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

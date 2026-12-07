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
	"dwarf": {"name": "Anão / Dwarf", "perk": "+1 pedra por golpe e +15 vida / +1 stone per swing, +15 health", "stone_bonus": 1, "health_bonus": 15.0},
	"elf": {"name": "Elfo / Elf", "perk": "Especial recarrega 25% mais rápido / Special recharges 25% faster", "special_cooldown": 0.75, "speed_mult": 1.05},
	"orc": {"name": "Orc / Orc", "perk": "+1 madeira por golpe e +15% de dano / +1 wood per swing, +15% damage", "wood_bonus": 1, "damage_mult": 1.15},
}

# --- Creatures ---------------------------------------------------------------
# attack.shape: "circle" (radius, offset ahead), "cone" (range, angle) or
# "line" (length, width). windup is how long the ground warning is shown.
const ENEMIES := {
	"wolf": {
		"name": "Lobo / Wolf", "health": 42.0, "speed": 4.7, "radius": 0.55,
		"aggro": 11.0, "prefers_structures": false, "essence": 1,
		"attacks": [
			{"shape": "cone", "range": 2.2, "angle": 70.0, "windup": 0.55, "recover": 0.55, "damage": 10.0, "trigger": 1.9},
		],
	},
	"goblin": {
		"name": "Goblin", "health": 58.0, "speed": 3.5, "radius": 0.5,
		"aggro": 5.0, "prefers_structures": true, "essence": 1,
		"attacks": [
			{"shape": "circle", "radius": 1.25, "offset": 1.15, "windup": 0.8, "recover": 0.7, "damage": 15.0, "trigger": 1.7},
		],
	},
	"spider": {
		"name": "Aranha / Spider", "health": 48.0, "speed": 3.9, "radius": 0.65,
		"aggro": 9.0, "prefers_structures": false, "essence": 2,
		"attacks": [
			{"shape": "line", "length": 4.6, "width": 1.1, "windup": 0.9, "recover": 0.9, "damage": 13.0, "trigger": 4.2, "lunge": true},
		],
	},
	"troll": {
		"name": "Troll das Fendas / Rift Troll", "health": 700.0, "speed": 2.6, "radius": 1.2,
		"aggro": 14.0, "prefers_structures": false, "essence": 12, "boss": true,
		"attacks": [
			{"shape": "circle", "radius": 3.0, "offset": 1.8, "windup": 1.35, "recover": 1.1, "damage": 34.0, "trigger": 3.6},
			{"shape": "cone", "range": 4.0, "angle": 150.0, "windup": 1.05, "recover": 0.9, "damage": 24.0, "trigger": 3.4},
		],
	},
}

# --- Structures --------------------------------------------------------------
# Build slots around the camp. Players stand on the blueprint and hold
# Interact; the cost comes from the shared group stash.
const STRUCTURES := {
	"hearth": {"name": "Fogueira de Pedra / Stone Hearth", "kind": "hearth", "pos": Vector3(-2.85, 0, -0.65), "yaw": 0.0, "cost": {"wood": 4, "stone": 6}, "health": 360.0, "base_health": 220.0},
	"wall_north": {"name": "Paliçada Norte / North Palisade", "kind": "wall", "pos": Vector3(-4.6, 0, -6.9), "yaw": 0.0, "length": 4.4, "cost": {"wood": 6}, "health": 220.0},
	"wall_east": {"name": "Paliçada Leste / East Palisade", "kind": "wall", "pos": Vector3(-1.05, 0, -4.7), "yaw": 90.0, "length": 3.6, "cost": {"wood": 5}, "health": 200.0},
	"wall_west": {"name": "Paliçada Oeste / West Palisade", "kind": "wall", "pos": Vector3(-8.3, 0, -2.4), "yaw": 90.0, "length": 4.4, "cost": {"wood": 6}, "health": 220.0},
	"wall_south": {"name": "Paliçada Sul / South Palisade", "kind": "wall", "pos": Vector3(-5.0, 0, 2.7), "yaw": 0.0, "length": 4.0, "cost": {"wood": 6}, "health": 220.0},
	"torch_gate": {"name": "Tocha do Portão / Gate Torch", "kind": "torch", "pos": Vector3(-1.35, 0, -2.05), "yaw": 0.0, "cost": {"wood": 2, "stone": 1}, "health": 60.0},
	"torch_south": {"name": "Tocha Sul / South Torch", "kind": "torch", "pos": Vector3(-1.6, 0, 1.4), "yaw": 0.0, "cost": {"wood": 2, "stone": 1}, "health": 60.0},
	"torch_north": {"name": "Tocha Norte / North Torch", "kind": "torch", "pos": Vector3(-7.4, 0, -6.0), "yaw": 0.0, "cost": {"wood": 2, "stone": 1}, "health": 60.0},
	"tower": {"name": "Torre de Vigia / Watchtower", "kind": "tower", "pos": Vector3(-8.7, 0, 1.75), "yaw": 20.0, "cost": {"wood": 10, "stone": 6, "essence": 3}, "health": 300.0, "range": 10.0, "damage": 12.0, "rate": 1.4},
}

# --- Day plan ----------------------------------------------------------------
# The night arrives on a timer whether the camp is ready or not. Objectives
# guide the group; waves grow every night and the third night brings the troll.
const DAYS := [
	{
		"title": "Dia 1 — O Refúgio / Day 1 — The Refuge",
		"objectives": [
			{"type": "collect", "resource": "wood", "amount": 10, "text": "Colete madeira / Gather wood"},
			{"type": "collect", "resource": "stone", "amount": 6, "text": "Colete pedra / Gather stone"},
			{"type": "build", "structures": ["hearth"], "text": "Reforce a fogueira / Reinforce the hearth"},
			{"type": "build", "structures": ["wall_north", "wall_east"], "text": "Erga 2 paliçadas / Raise 2 palisades"},
			{"type": "survive", "text": "Sobreviva à noite / Survive the night"},
		],
		"wave": {"wolf": 3, "goblin": 2},
	},
	{
		"title": "Dia 2 — Luz contra as Fendas / Day 2 — Light Against the Rifts",
		"objectives": [
			{"type": "build", "structures": ["torch_gate", "torch_south", "torch_north"], "text": "Acenda 3 tochas / Light 3 torches"},
			{"type": "build", "structures": ["wall_north", "wall_east", "wall_west", "wall_south"], "text": "Feche o acampamento / Close the camp"},
			{"type": "collect", "resource": "essence", "amount": 3, "text": "Recolha essência das criaturas / Collect creature essence"},
			{"type": "survive", "text": "Sobreviva à noite / Survive the night"},
		],
		"wave": {"wolf": 4, "goblin": 3, "spider": 2},
	},
	{
		"title": "Dia 3 — O Troll das Fendas / Day 3 — The Rift Troll",
		"objectives": [
			{"type": "build", "structures": ["tower"], "text": "Construa a torre de vigia / Build the watchtower"},
			{"type": "repair", "text": "Repare as estruturas / Repair damaged structures"},
			{"type": "boss", "text": "Derrote o Troll das Fendas / Defeat the Rift Troll"},
		],
		"wave": {"troll": 1, "wolf": 3, "goblin": 2},
	},
]

# Endless nights after the plan: scaled from the last wave.
const ENDLESS_WAVE := {"wolf": 4, "goblin": 3, "spider": 2}

# Rifts open at dusk on the edge of the clearing and spawn the night wave.
const RIFTS: Array[Vector3] = [
	Vector3(11.5, 0, -11.0),
	Vector3(12.0, 0, 9.5),
	Vector3(-11.5, 0, 11.5),
	Vector3(1.5, 0, -13.2),
]

const HEARTH_POS := Vector3(-2.85, 0, -0.65)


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

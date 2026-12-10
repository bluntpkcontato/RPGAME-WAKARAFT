extends RefCounted
## Seeded RPG randomness engine for Ecos do Ermo (host-authoritative).
## Provides:
##  - Daily World Omens / Weather blessings (adds replayability across days)
##  - D&D-inspired damage variance & Critical Hits
##  - Weighted enemy loot tables (bonus resources, potions, fruits)
##  - Lucky Harvest / Rich Vein procs on resource gathering

const OMENS := [
	{
		"id": "aurora",
		"name": "Aurora Serena / Serene Dawn",
		"info": "+12% chance de colheita farta / +12% lucky harvest chance",
		"harvest_bonus_chance": 0.12,
		"crit_bonus": 0.0,
		"essence_bonus": 0,
	},
	{
		"id": "rich_veins",
		"name": "Veios Cintilantes / Gleaming Veins",
		"info": "+20% chance de minério extra / +20% rich vein bonus",
		"harvest_bonus_chance": 0.20,
		"crit_bonus": 0.0,
		"essence_bonus": 0,
	},
	{
		"id": "spirit_mist",
		"name": "Névoa Espiritual / Spirit Mist",
		"info": "+1 essência extra por criatura / +1 bonus essence per kill",
		"harvest_bonus_chance": 0.05,
		"crit_bonus": 0.02,
		"essence_bonus": 1,
	},
	{
		"id": "hunter_moon",
		"name": "Presságio do Caçador / Hunter's Omen",
		"info": "+10% chance de Acerto Crítico / +10% Critical Hit chance",
		"harvest_bonus_chance": 0.05,
		"crit_bonus": 0.10,
		"essence_bonus": 0,
	},
	{
		"id": "wild_bounty",
		"name": "Colheita do Ermo / Wild Bounty",
		"info": "+15% chance de espólio extra / +15% extra loot drops",
		"harvest_bonus_chance": 0.15,
		"crit_bonus": 0.04,
		"essence_bonus": 0,
	},
]

# Weighted enemy bonus drop tables: [weight, reward_dict]
const ENEMY_LOOT := {
	"wolf": [
		[50, {}],
		[25, {"resource": "hide", "amount": 2, "label": "Pele extra!"}],
		[15, {"resource": "essence", "amount": 1, "label": "Essência rara!"}],
		[10, {"item": "fruit", "amount": 1, "label": "+1 Fruta"}],
	],
	"goblin": [
		[44, {}],
		[20, {"resource": "wood", "amount": 3, "label": "Saque de madeira!"}],
		[16, {"resource": "stone", "amount": 3, "label": "Saque de pedra!"}],
		[12, {"resource": "copper", "amount": 2, "label": "Cobre saqueado!"}],
		[8, {"item": "health_potion", "amount": 1, "label": "Poção encontrada!"}],
	],
	"spider": [
		[48, {}],
		[26, {"resource": "fiber", "amount": 2, "label": "Seda da floresta!"}],
		[18, {"resource": "essence", "amount": 2, "label": "Essência pura!"}],
		[8, {"item": "health_potion", "amount": 1, "label": "Poção encontrada!"}],
	],
	"slime": [
		[50, {}],
		[22, {"item": "fruit", "amount": 1, "label": "Fruta dentro da gosma!"}],
		[18, {"resource": "fiber", "amount": 2, "label": "Fibras grudentas!"}],
		[10, {"resource": "essence", "amount": 1, "label": "Essência rara!"}],
	],
	"skeleton_mage": [
		[45, {}],
		[25, {"resource": "essence", "amount": 2, "label": "Essência sombria!"}],
		[18, {"resource": "crystal", "amount": 1, "label": "Cristal do cajado!"}],
		[12, {"item": "health_potion", "amount": 1, "label": "Poção do mago!"}],
	],
	"troll": [
		[45, {"resource": "essence", "amount": 4, "label": "Tesouro da Fenda!"}],
		[35, {"resource": "iron", "amount": 3, "label": "Ferro da Fenda!"}],
		[20, {"item": "health_potion", "amount": 2, "label": "Poções raras!"}],
	],
}


static func make_rng(seed_value: int = 0) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	return rng


static func weighted_pick(rng: RandomNumberGenerator, table: Array) -> Dictionary:
	var total := 0.0
	for entry: Array in table:
		total += float(entry[0])
	if total <= 0.0:
		return {}
	var roll := rng.randf_range(0.0, total)
	var acc := 0.0
	for entry: Array in table:
		acc += float(entry[0])
		if roll <= acc:
			return (entry[1] as Dictionary).duplicate()
	return (table[-1][1] as Dictionary).duplicate()


static func roll_daily_omen(rng: RandomNumberGenerator, day: int) -> Dictionary:
	if day <= 1:
		return OMENS[0].duplicate()
	var idx := rng.randi_range(0, OMENS.size() - 1)
	return OMENS[idx].duplicate()


static func roll_combat_damage(rng: RandomNumberGenerator, base_damage: float, extra_crit_chance := 0.0) -> Dictionary:
	var variance := rng.randf_range(0.93, 1.09)
	var crit_chance := clampf(0.10 + extra_crit_chance, 0.0, 0.65)
	var is_crit := rng.randf() < crit_chance
	var final_damage := base_damage * variance * (1.55 if is_crit else 1.0)
	return {"damage": final_damage, "crit": is_crit}


static func roll_enemy_loot(rng: RandomNumberGenerator, kind: String) -> Dictionary:
	var table: Array = ENEMY_LOOT.get(kind, [])
	if table.is_empty():
		return {}
	return weighted_pick(rng, table)


static func roll_harvest_bonus(rng: RandomNumberGenerator, omen: Dictionary) -> int:
	var chance := 0.14 + float(omen.get("harvest_bonus_chance", 0.0))
	if rng.randf() < chance:
		return 2 if rng.randf() < 0.25 else 1
	return 0

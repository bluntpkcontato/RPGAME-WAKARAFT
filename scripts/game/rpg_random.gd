extends RefCounted
## Seeded RPG randomness engine for Ecos do Ermo (host-authoritative).
## Provides:
##  - Daily World Omens / Weather blessings (adds replayability across days)
##  - D&D-inspired damage variance & Critical Hits
##  - Weighted enemy loot tables (bonus resources, potions, ingredients)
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
		[10, {"resource": "fruit", "amount": 1, "label": "+1 Fruta"}],
	],
	"goblin": [
		[44, {}],
		[20, {"resource": "gold", "amount": 5, "label": "Bolso cheio!"}],
		[16, {"resource": "leather", "amount": 1, "label": "Couro saqueado!"}],
		[12, {"resource": "copper", "amount": 2, "label": "Cobre saqueado!"}],
		[8, {"item": "health_potion", "amount": 1, "label": "Poção encontrada!"}],
		[6, {"item": "mana_potion", "amount": 1, "label": "Poção de mana!"}],
	],
	"spider": [
		[48, {}],
		[26, {"resource": "fiber", "amount": 2, "label": "Seda da floresta!"}],
		[18, {"resource": "essence", "amount": 2, "label": "Essência pura!"}],
		[8, {"item": "health_potion", "amount": 1, "label": "Poção encontrada!"}],
		[6, {"item": "mana_potion", "amount": 1, "label": "Poção de mana!"}],
	],
	"slime": [
		[50, {}],
		[22, {"resource": "fruit", "amount": 1, "label": "Fruta dentro da gosma!"}],
		[18, {"resource": "fiber", "amount": 2, "label": "Fibras grudentas!"}],
		[10, {"resource": "essence", "amount": 1, "label": "Essência rara!"}],
	],
	"skeleton_mage": [
		[45, {}],
		[25, {"resource": "essence", "amount": 2, "label": "Essência sombria!"}],
		[18, {"resource": "crystal", "amount": 1, "label": "Cristal do cajado!"}],
		[12, {"item": "mana_potion", "amount": 1, "label": "Poção do mago!"}],
		[6, {"item": "health_potion", "amount": 1, "label": "Poção encontrada!"}],
	],
	"mecawolf": [
		[45, {}],
		[25, {"resource": "iron", "amount": 2, "label": "Ferro mecânico!"}],
		[18, {"resource": "copper", "amount": 2, "label": "Cobre condutor!"}],
		[12, {"resource": "crystal", "amount": 1, "label": "Cristal energético!"}],
	],
	"zoifly": [
		[48, {}],
		[24, {"resource": "essence", "amount": 2, "label": "Essência ocular!"}],
		[18, {"resource": "fiber", "amount": 2, "label": "Nervos resistentes!"}],
		[10, {"item": "health_potion", "amount": 1, "label": "Poção encontrada!"}],
	],
	"scorpion_fox": [
		[46, {}],
		[24, {"resource": "hide", "amount": 2, "label": "Pele chamuscada!"}],
		[18, {"resource": "essence", "amount": 2, "label": "Essência ígnea!"}],
		[12, {"resource": "crystal", "amount": 1, "label": "Cristal vulcânico!"}],
	],
	"troll": [
		[45, {"resource": "essence", "amount": 4, "label": "Tesouro da Fenda!"}],
		[35, {"resource": "iron", "amount": 3, "label": "Ferro da Fenda!"}],
		[12, {"item": "health_potion", "amount": 2, "label": "Poções raras!"}],
		[10, {"item": "mana_potion", "amount": 2, "label": "Poções de mana!"}],
	],
	"red_dragon": [
		[45, {"resource": "crystal", "amount": 3, "label": "Tesouro do Covil!"}],
		[35, {"resource": "dragon_scale", "amount": 2, "label": "Escamas intactas!"}],
		[20, {"item": "health_potion", "amount": 2, "label": "Poções do Covil!"}],
	],
	"goblin_dark": [
		[40, {}],
		[28, {"resource": "iron", "amount": 2, "label": "Ferro saqueado!"}],
		[20, {"resource": "essence", "amount": 2, "label": "Essência xamânica!"}],
		[12, {"item": "health_potion", "amount": 1, "label": "Poção saqueada!"}],
	],
	"hood_raider": [
		[40, {}],
		[28, {"resource": "gold", "amount": 12, "label": "Ouro roubado!"}],
		[20, {"resource": "iron", "amount": 2, "label": "Ferro contrabandeado!"}],
		[12, {"item": "health_potion", "amount": 1, "label": "Poção roubada!"}],
	],
	"boar": [
		[60, {}],
		[25, {"resource": "mushroom", "amount": 2, "label": "Cogumelos farejados!"}],
		[15, {"resource": "hide", "amount": 1, "label": "Pele extra!"}],
	],
	"tiger": [
		[45, {}],
		[30, {"resource": "essence", "amount": 2, "label": "Essência feroz!"}],
		[25, {"resource": "hide", "amount": 2, "label": "Pele listrada!"}],
	],
	"marsh_toad": [
		[46, {}],
		[26, {"resource": "bog_hide", "amount": 1, "label": "Couro extra!"}],
		[18, {"resource": "mushroom", "amount": 2, "label": "Cogumelos do brejo!"}],
		[10, {"resource": "essence", "amount": 2, "label": "Essência do brejo!"}],
	],
	"crystal_golem": [
		[42, {}],
		[30, {"resource": "crystal", "amount": 2, "label": "Veio de cristal!"}],
		[18, {"resource": "iron", "amount": 2, "label": "Ferro incrustado!"}],
		[10, {"resource": "essence", "amount": 3, "label": "Essência mineral!"}],
	],
	"rift_wraith": [
		[44, {}],
		[30, {"resource": "essence", "amount": 3, "label": "Eco da Fenda!"}],
		[16, {"resource": "crystal", "amount": 1, "label": "Cristal astral!"}],
		[10, {"item": "health_potion", "amount": 1, "label": "Poção condensada!"}],
		[10, {"item": "mana_potion", "amount": 1, "label": "Mana condensada!"}],
	],
	"cave_troll": [
		[45, {"resource": "iron", "amount": 4, "label": "Reserva da mina!"}],
		[35, {"resource": "crystal", "amount": 2, "label": "Cristais da mina!"}],
		[20, {"item": "health_potion", "amount": 2, "label": "Poções do minerador!"}],
	],
	"cave_queen": [
		[45, {"resource": "spider_silk", "amount": 3, "label": "Casulo real!"}],
		[35, {"resource": "crystal", "amount": 2, "label": "Cristais da Toca!"}],
		[20, {"item": "health_potion", "amount": 2, "label": "Poções da Toca!"}],
	],
	"frost_commander": [
		[45, {"resource": "iron", "amount": 5, "label": "Arsenal do Forte!"}],
		[30, {"resource": "crystal", "amount": 3, "label": "Gelo do Forte!"}],
		[15, {"item": "health_potion", "amount": 2, "label": "Reserva da guarnição!"}],
		[10, {"item": "mana_potion", "amount": 2, "label": "Reserva da guarnição!"}],
	],
	"cave_warden": [
		[50, {"resource": "crystal", "amount": 4, "label": "Cristais do Altar!"}],
		[30, {"resource": "essence", "amount": 6, "label": "Essência do inverno!"}],
		[12, {"item": "health_potion", "amount": 2, "label": "Elixires antigos!"}],
		[10, {"item": "mana_potion", "amount": 2, "label": "Poções arcanas!"}],
	],
	"cave_lich": [
		[45, {"resource": "soul_ember", "amount": 2, "label": "Chamas da Cripta!"}],
		[35, {"resource": "crystal", "amount": 3, "label": "Cristais da Cripta!"}],
		[12, {"item": "health_potion", "amount": 2, "label": "Elixires antigos!"}],
		[10, {"item": "mana_potion", "amount": 2, "label": "Poções arcanas!"}],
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

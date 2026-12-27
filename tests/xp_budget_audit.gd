extends SceneTree
## Quanto XP existe até o nível 10, por fonte (só conta; não abre o mundo).
##   godot --headless --path . --script res://tests/xp_budget_audit.gd

const Quests = preload("res://scripts/game/quests.gd")
const Masteries = preload("res://scripts/game/masteries.gd")
const FarQuests = preload("res://scripts/game/far_quests.gd")
const Territories = preload("res://scripts/game/territories.gd")
const Campaign = preload("res://scripts/game/campaign.gd")
const CaveMaps = preload("res://scripts/world/cave_maps.gd")
const Talents = preload("res://scripts/game/talents.gd")


func _sum(list: Array) -> int:
	return list.reduce(func(total: int, q: Dictionary) -> int: return total + int(q.get("xp", 0)), 0)


func _initialize() -> void:
	var need := 0
	for level in range(1, 10):
		need += Talents.xp_to_next(level)
	var daily := 0
	var once := 0
	for c: Dictionary in Quests.CONTRACTS.values():
		if c["type"] in ["deliver", "hunt"]:
			daily += int(c["xp"])
		else:
			once += int(c["xp"])
	var finds := 0
	for q: Dictionary in FarQuests.QUESTS.values():
		finds += 40 * (q["finds"] as Array).size()
	var parts := {
		"campanha": _sum(Campaign.MISSIONS["earth"]),
		"capitão": Quests.CAPTAIN_XP,
		"Aldren": _sum(Quests.MAGE_QUESTS),
		"missões secundárias (com as distantes)": _sum(Quests.SIDE_QUESTS.values()),
		"achados e leituras": finds + 30 * FarQuests.LORE.size(),
		"troféus e contratos de território": once,
		"territórios": _sum(Territories.CAMPS.values()),
		"cavernas": _sum(CaveMaps.CAVES.values()),
	}
	var total := 0
	for name: String in parts:
		total += int(parts[name])
		print("  %-42s %6d" % [name, parts[name]])
	for class_id: String in ["guardian", "arcanist", "ranger"]:
		var mine := 0
		for id: String in Masteries.QUESTS:
			if Masteries.class_of(id) == class_id:
				mine += int(Masteries.QUESTS[id]["xp"])
		print("  mestre de %-32s %6d  -> de uma vez só %d = %d%% do nível 10" % [class_id, mine, total + mine, roundi(100.0 * (total + mine) / need)])
	print("  contratos diários, primeira volta          %6d" % daily)
	print("  nível 1 ao 10 pede %d" % need)
	quit()

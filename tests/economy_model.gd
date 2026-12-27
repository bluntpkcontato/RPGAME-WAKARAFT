extends SceneTree
## Conta da economia: quanto ouro e essência cem bichos de cada faixa rendem, com o sorteio de verdade
## (roll_bag), e quanto custa vestir, melhorar e encantar naquele nível.
##   godot --headless --path . --script res://tests/economy_model.gd [-- saves]   ("saves" só lê os personagens)

const BANDS := [
	[2, ["slime", "wolf", "boar", "goblin"]], [5, ["boar", "wolf", "goblin", "spider", "zoifly", "goblin_dark"]],
	[8, ["marsh_toad", "skeleton_mage", "mecawolf", "scorpion_fox", "spider"]], [11, ["rift_wraith", "crystal_golem", "hood_raider", "scorpion_fox"]],
	[15, ["frost_wolf", "frost_owl", "frost_walrus", "frost_bear", "frost_sabertooth", "frost_elemental"]],
	[16, ["sun_scarab", "dune_scorpion", "azhar_warden", "sun_mummy", "glass_basilisk", "bone_vulture"]]]
const ROUNDS := 400


class Purse extends Node:
	var got := {}
	func add(res: String, n: int) -> void: got[res] = int(got.get(res, 0)) + n
	func add_item(item: String, n: int) -> void: got[item] = int(got.get(item, 0)) + n
	func trim(_most: int, _boss := false) -> void: pass


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var Data: GDScript = load("res://scripts/game/game_data.gd")
	var Talents: GDScript = load("res://scripts/game/talents.gd")
	var d: Node = load("res://scripts/game/game_director.gd").new()
	var purse := Purse.new()
	d.set("loot", purse)
	print("nível | por 100 bichos: ouro, essência, saque (ouro) | bichos p/ subir | essência em ouro")
	for band: Array in BANDS:
		var level: int = band[0]
		purse.got.clear()
		var xp := 0.0
		var n := 0
		for kind: String in band[1]:
			var data: Dictionary = Data.ENEMIES[kind]
			xp += float(data.get("xp", roundi(float(data.get("health", 60.0)) / 6.0))) * (1.0 + Data.ENEMY_XP_PER_LEVEL * (level - 1))
			for i in ROUNDS:
				d.call("roll_bag", kind, level, d.call("kill_essence_of", kind, level) if d.has_method("kill_essence_of") else int(data.get("essence", 1)))
				n += 1
		var other := 0.0
		for res: String in purse.got:
			if not res in ["gold", "essence"]:
				other += int(purse.got[res]) * Data.elf_sell_price(res)
		var each := 100.0 / n
		var kills: float = float(Talents.xp_to_next(level)) / (xp / band[1].size())
		var ess: float = int(purse.got.get("essence", 0)) * each
		print("%5d | %5.0f %5.0f %5.0f | %4.0f | %5.0f" % [level, int(purse.got.gold) * each, ess, other * each, kills, ess * Data.elf_sell_price("essence")])
	if "bichos" in OS.get_cmdline_user_args():
		for band: Array in BANDS:
			for kind: String in band[1]:
				var data: Dictionary = Data.ENEMIES[kind]
				print("  %s vida %d ouro %s essência %d" % [kind, int(data.get("health", 0)), data.get("gold", "vida/14"), int(data.get("essence", 1))])
	if "saves" in OS.get_cmdline_user_args():
		_saves(Talents)
	purse.free()
	d.free()
	quit()


func _saves(Talents: GDScript) -> void:
	var Save: GDScript = load("res://scripts/game/world_save.gd")
	for file in DirAccess.get_files_at("user://worlds"):
		if not file.begins_with("conta_blunt") or not file.ends_with(".save"):
			continue
		var world: Dictionary = Save._read_file("user://worlds/" + file)
		var stash: Dictionary = world.get("stash", {})
		for who: Variant in world.get("characters", {}):
			var rec: Dictionary = world.characters[who]
			var pr: Dictionary = rec.get("progress", {})
			print(file, " nv ", Talents.level_for(int(pr.get("xp", 0))), " ouro ", stash.get("gold", 0), " essência ", stash.get("essence", 0), " peças ", (rec.get("gear", []) as Array).size(), " melhorias ", rec.get("gear_upgrades", {}))

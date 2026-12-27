extends SceneTree
## Verifica a nova aparência dos minérios (cobre, ferro, cristal e cobre do deserto)
## e os baús de itens aleatórios no alto das 4 mini-montanhas (WorldTerrain.CLIMB_FORMATIONS).
##   godot --headless --path . --script res://tests/ore_and_summit_smoke.gd

const GameData = preload("res://scripts/game/game_data.gd")
const SummitCache = preload("res://scripts/world/summit_cache.gd")
const MAIN_SCENE := "res://scenes/world/main.tscn"

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()
	create_timer(180.0).timeout.connect(func() -> void: quit(2))


func _run() -> void:
	change_scene_to_file(MAIN_SCENE)
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	var save := OS.get_environment("TEMP").path_join("ecos-ore-summit-%d.save" % OS.get_process_id())
	director.set("save_path", save)
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	hud.name_input.text = "Garimpeiro"
	hud.port_input.text = str(57800 + OS.get_process_id() % 200)
	hud.start_host()
	await _frames(15)

	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var frontier := current_scene.get_node("Frontier") as Node3D

	# 1) Os 4 depósitos de minério nos cumes foram substituídos por SummitCache.
	for idx in WorldTerrain.CLIMB_FORMATIONS.size():
		var old_name := "%s_%02d" % ["Crystal" if idx % 2 == 0 else "Iron", 40 + idx]
		_check(frontier.get_node_or_null(old_name) == null, "Minério antigo %s removido do cume" % old_name)
		var cache := frontier.get_node_or_null("SummitCache_%02d" % idx) as Node3D
		_check(cache != null, "SummitCache_%02d existe no alto de %s" % [idx, WorldTerrain.CLIMB_FORMATIONS[idx]["name_pt"]])
		if cache != null:
			_check(cache.is_in_group("resource_nodes"), "SummitCache_%02d está no grupo resource_nodes" % idx)
			_check(cache.get_node_or_null("Visual/ChestHolder/ChestModel") != null, "SummitCache_%02d tem modelo de baú" % idx)
			_check(cache.get_node_or_null("Visual/RelicBeacon") != null, "SummitCache_%02d tem relíquia dourada flutuante" % idx)

	# 2) Interação de baixo da montanha é bloqueada; no cume abre e dá itens aleatórios (sem minério comum).
	var cache0 := frontier.get_node("SummitCache_00") as Node3D
	var stash: Dictionary = director.get("stash")
	var copper_before := int(stash.get("copper", 0))
	var iron_before := int(stash.get("iron", 0))
	var crystal_before := int(stash.get("crystal", 0))

	# Longe na altura (pé da montanha): deve recusar.
	player.global_position = Vector3(cache0.global_position.x, cache0.global_position.y - 6.0, cache0.global_position.z)
	var low_info: Dictionary = cache0.call("interaction_info", player)
	_check(not bool(low_info.get("ok", true)), "Baú do cume não abre a partir do pé da montanha")
	cache0.rpc_id(1, "request_harvest")
	await _frames(3)
	_check(not bool(cache0.get("depleted")), "Servidor recusa abrir baú do cume de baixo")

	# Subindo em todos os 4 cumes: cada baú entrega consumível + relíquia rara + ouro + essência, zero minério comum.
	var survival: Node = director.get("survival")
	var cons_before := _count_consumables(survival, 1)
	var gold_before := int(stash.get("gold", 0))
	var essence_before := int(stash.get("essence", 0))
	var relics_before := _count_relics(stash)

	for idx in WorldTerrain.CLIMB_FORMATIONS.size():
		var cache := frontier.get_node("SummitCache_%02d" % idx) as Node3D
		player.global_position = cache.global_position + Vector3(0.0, 0.05, 1.1)
		var ok_info: Dictionary = cache.call("interaction_info", player)
		_check(bool(ok_info.get("ok", false)), "SummitCache_%02d liberado quando o herói está no cume" % idx)
		cache.rpc_id(1, "request_harvest")
		await _frames(3)
		_check(bool(cache.get("depleted")), "SummitCache_%02d fica aberto após coletar" % idx)
		var beacon := cache.get_node_or_null("Visual/RelicBeacon") as Node3D
		_check(beacon != null and not beacon.visible, "SummitCache_%02d esconde o brilho da relíquia ao abrir" % idx)

	var cons_after := _count_consumables(survival, 1)
	var relics_after := _count_relics(stash)
	_check(cons_after >= cons_before + 4, "Os 4 cumes entregaram consumíveis aleatórios (%d -> %d)" % [cons_before, cons_after])
	_check(relics_after >= relics_before + 4, "Os 4 cumes entregaram relíquias raras aleatórias (%d -> %d)" % [relics_before, relics_after])
	_check(int(stash.get("gold", 0)) >= gold_before + 100, "Ouro ganho nos 4 cumes (%d -> %d)" % [gold_before, int(stash.get("gold", 0))])
	_check(int(stash.get("essence", 0)) >= essence_before + 8, "Essência ganha nos 4 cumes (%d -> %d)" % [essence_before, int(stash.get("essence", 0))])
	_check(int(stash.get("copper", 0)) == copper_before and int(stash.get("iron", 0)) == iron_before and int(stash.get("crystal", 0)) == crystal_before,
		"Baús do cume não entregam minérios comuns (cobre/ferro/cristal)")

	# 3) Amanhecer reabastece o baú do cume para novas subidas.
	director.call("_enter_phase", "day")
	await _frames(3)
	_check(not bool(cache0.get("depleted")), "Amanhecer reabastece o SummitCache_00")

	# 4) Aparência nova dos minérios (HostRock + MineralVeins, brilho no cristal, restos próprios).
	for pair: Array in [["Frontier/Copper_00", "copper"], ["Frontier/Iron_00", "iron"], ["Frontier/Crystal_30", "crystal"]]:
		var node := current_scene.get_node_or_null(str(pair[0])) as Node3D
		_check(node != null, "Minério %s existe" % pair[0])
		if node != null:
			var host := node.get_node_or_null("Visual/OreDeposit/HostRock") as MeshInstance3D
			var veins := node.get_node_or_null("Visual/OreDeposit/MineralVeins") as MeshInstance3D
			_check(host != null and host.mesh != null and host.mesh.get_surface_count() > 0, "%s tem malha HostRock" % pair[0])
			_check(veins != null and veins.mesh != null and veins.mesh.get_surface_count() > 0, "%s tem malha MineralVeins" % pair[0])
			if str(pair[1]) == "crystal":
				_check(node.get_node_or_null("Visual/OreDeposit/CrystalGlow") != null, "Cristal tem brilho próprio CrystalGlow")

	var sun_ore := current_scene.find_child("SunOre0", true, false) as Node3D
	_check(sun_ore != null and sun_ore.get_node_or_null("Visual/OreDeposit/MineralVeins") != null, "Minério do deserto SunOre0 usa o novo visual OreDeposit")

	# Minerar cobre até esgotar gera OreRemains próprio.
	director.get("gear")[1] = ["stone_pick", "copper_pick", "iron_pick"]
	director.get("equipped_gear")[1] = {"pick": "iron_pick"}
	var copper0 := frontier.get_node("Copper_00") as Node3D
	player.global_position = copper0.global_position + Vector3(0.0, 0.05, 1.2)
	for i in int(copper0.get("max_hits")):
		copper0.rpc_id(1, "request_harvest")
	await _frames(3)
	_check(bool(copper0.get("depleted")) and copper0.get_node_or_null("Remains/OreRemains") != null, "Cobre esgotado gera OreRemains temático")

	hud.leave_button.pressed.emit()
	await _frames(2)
	if FileAccess.file_exists(save):
		DirAccess.remove_absolute(save)
	if FileAccess.file_exists(save + ".bak"):
		DirAccess.remove_absolute(save + ".bak")
	print("ORE AND SUMMIT SMOKE: %d failures" % _failures)
	print("ORE AND SUMMIT PASS" if _failures == 0 else "ORE AND SUMMIT FAIL")
	quit(0 if _failures == 0 else 1)


func _count_consumables(survival: Node, peer: int) -> int:
	var bag: Dictionary = survival.call("status", peer)
	var total := 0
	for k: String in GameData.CONSUMABLES:
		total += int(bag.get(k, 0))
	return total


func _count_relics(stash: Dictionary) -> int:
	var total := 0
	for entry: Array in SummitCache.RELIC_POOL:
		total += int(stash.get(str(entry[0]), 0))
	return total


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(condition: bool, detail: String) -> void:
	print("  OK  " if condition else "  FAIL  ", detail)
	if not condition:
		_failures += 1

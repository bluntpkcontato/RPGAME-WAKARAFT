extends SceneTree
## Vender, recomprar, desmanchar e proteger peças; e a conta que impede ganhar ouro forjando para vender.
##   godot --headless --path . --script res://tests/gear_trade_smoke.gd [-- <pasta das fotos>]   (com janela para as fotos)

const Data = preload("res://scripts/game/game_data.gd")
var _fails := 0
var d: Variant
var p: Variant
var trade: Variant


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	create_timer(100 if DisplayServer.get_name() == "headless" else 240).timeout.connect(func() -> void: quit(2))   # com janela o mundo demora a abrir
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	d = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	await process_frame
	root.get_node("NetworkManager").host_game(47591, "TrocaQA", {"class": "guardian", "appearance": preload("res://scripts/player/hero_appearance.gd").defaults()})
	await create_timer(1.0).timeout
	print("mundo aberto em %.0f s" % (Time.get_ticks_msec() / 1000.0))
	p = d.player_for_peer(1)
	trade = d.gear_trade
	_math()
	d.gear[1] = ["iron_helm", "iron_armor", "leather_armor", "blue_iron_armor", "vigia_armor", "tempered_weapon", "bone_cleaver", "iron_shield", "stone_pick"]
	d.equipped_gear[1] = {"armor": "iron_armor", "weapon": "tempered_weapon"}
	d.gear_upgrades[1] = {"blue_iron_armor": 2}
	d.stash.merge({"gold": 100, "essence": 40, "iron": 20, "crystal": 5, "hide": 9}, true)
	# longe do Elfo
	p.global_position = Vector3(0, 40, 200)
	trade.request_sell.rpc_id(1, "leather_armor")
	_ok(d.has_gear(1, "leather_armor") and int(d.stash.gold) == 100, "longe do Elfo não vende")
	var elf: Node3D = get_first_node_in_group("traveling_elf")
	elf.set_process(false)
	elf.set_physics_process(false)
	p.global_position = elf.global_position + Vector3(0, 0.1, 1.6)
	await create_timer(0.3).timeout
	var price: int = trade.value_of(1, "blue_iron_armor")
	_ok(price > trade.sell_value("blue_iron_armor"), "peça melhorada vale mais (%d)" % price)
	trade.request_sell.rpc_id(1, "iron_armor")
	trade.request_sell.rpc_id(1, "stone_pick")
	_ok(d.has_gear(1, "iron_armor") and d.has_gear(1, "stone_pick"), "peça vestida e ferramenta não vendem")
	trade.request_lock.rpc_id(1, "blue_iron_armor", true)
	trade.request_sell.rpc_id(1, "blue_iron_armor")
	_ok(d.has_gear(1, "blue_iron_armor"), "o cadeado segura a venda")
	trade.request_lock.rpc_id(1, "blue_iron_armor", false)
	trade.request_sell.rpc_id(1, "blue_iron_armor")
	trade.request_sell.rpc_id(1, "blue_iron_armor")
	_ok(not d.has_gear(1, "blue_iron_armor") and int(d.stash.gold) == 100 + price, "vendeu uma vez só, por %d" % price)
	_ok(d.item_upgrade(1, "blue_iron_armor") == 0 and d.equipped_item(1, "armor") == "iron_armor", "a melhoria foi junto e o vestido não mudou")
	trade.request_rebuy.rpc_id(1, "dragon_helm")
	_ok(not d.has_gear(1, "dragon_helm"), "não recompra o que nunca vendeu")
	trade.request_rebuy.rpc_id(1, "blue_iron_armor")
	trade.request_rebuy.rpc_id(1, "blue_iron_armor")
	_ok(d.item_upgrade(1, "blue_iron_armor") == 2 and int(d.stash.gold) == 100 and d.gear[1].count("blue_iron_armor") == 1 and d.equipped_item(1, "armor") == "iron_armor", "recomprou com o +2, pelo mesmo preço, sem dobrar")
	# desmanche
	_ok(not str(trade.scrap_problem(1, "leather_armor", Vector3(0, 0, 300))).is_empty(), "longe da vila não desmancha")
	p.global_position = Data.VILLAGE_CENTER + Vector3(0, 1, 0)
	await create_timer(0.2).timeout
	var gains: Dictionary = trade.yield_of(1, "blue_iron_armor")
	var before: Dictionary = d.stash.duplicate()
	trade.request_scrap.rpc_id(1, "blue_iron_armor")
	_ok(not d.has_gear(1, "blue_iron_armor") and gains.keys().all(func(res: String) -> bool: return int(d.stash[res]) == int(before.get(res, 0)) + int(gains[res])), "desmanchou e devolveu %s" % gains)
	_ok(int(d.stash.gold) == int(before.gold), "desmanche não dá ouro")
	# arquivo
	d.progress[1]["trade"] = {"locked": ["iron_helm"], "back": [{"item": "vigia_armor", "up": 1, "enc": "", "price": 7}]}
	var back: Dictionary = trade.clean(bytes_to_var(var_to_bytes(d.progress[1].trade)))
	_ok(back.locked == ["iron_helm"] and back.back[0].item == "vigia_armor" and back.back[0].price == trade.sell_value("vigia_armor", 1), "salva e volta, com o preço refeito")
	_ok(trade.clean({"locked": [3, "nada", "stone_pick"], "back": [4, {"item": "xis"}, {"item": "iron_helm", "up": 99, "enc": "zz"}]}).back.size() == 1, "arquivo estranho é limpo")
	d.progress[1]["trade"] = back
	# baú de uma vez
	for npc: Node3D in get_nodes_in_group("journal_contacts"):
		if npc.get_meta("contact", "") == "keeper":
			p.global_position = npc.global_position + Vector3(0, 0.1, 1.5)
			break
	await create_timer(0.3).timeout
	d.chest.request_store_gear.rpc_id(1)
	_ok(d.has_gear(1, "iron_armor") and d.has_gear(1, "tempered_weapon") and d.has_gear(1, "stone_pick") and d.chest.holds(1, "leather_armor") and d.chest.holds(1, "vigia_armor"), "guardar peças sem uso deixa o que está vestido")
	d.gear[1] += ["dragon_helm", "safira_legs", "marsh_armor", "real_gloves", "leather_helm"]
	d.gear_upgrades[1] = {"vigia_armor": 1, "marsh_armor": 3}
	d.stash.merge({"gold": 900, "wood": 40, "spider_silk": 12, "dragon_scale": 3}, true)
	var menu: Variant = current_scene.find_child("ChestMenu", true, false)
	menu.open_for(p)
	await create_timer(0.4).timeout
	menu._chest.get_node("vigia_armor").mouse_entered.emit()
	await create_timer(0.8).timeout
	_ok(menu._card.item() == "vigia_armor" and menu._card._compare.get_child_count() > 1, "o cartão mostra e compara a peça do baú")
	await _shot("bau")
	menu.show_filter("armor")
	await create_timer(0.2).timeout
	_ok(menu._chest.has_node("vigia_armor") and not menu._bag.has_node("wood"), "o filtro de armaduras esconde o resto")
	await _shot("bau_armaduras")
	menu.close()
	p.global_position = elf.global_position + Vector3(0, 0.1, 1.6)
	await create_timer(0.3).timeout
	var shop: Variant = get_first_node_in_group("elf_shop_menu")
	shop.open_for(p, elf)
	shop.show_sell("gear")
	await create_timer(0.3).timeout
	var row: Variant = shop._list.get_node("marsh_armor")
	row.mouse_entered.emit()
	await create_timer(0.8).timeout
	await _shot("venda")
	var sell: Button = row.find_child("Sell", true, false)
	var gold := int(d.stash.gold)
	sell.pressed.emit()
	_ok(d.has_gear(1, "marsh_armor"), "peça melhorada pede o segundo clique")
	sell.pressed.emit()
	await create_timer(0.2).timeout
	_ok(not d.has_gear(1, "marsh_armor") and int(d.stash.gold) > gold, "o segundo clique vende")
	shop.show_sell("back")
	await create_timer(0.3).timeout
	_ok(shop._list.has_node("marsh_armor"), "aparece em Recomprar")
	await _shot("recomprar")
	shop.close()
	p.global_position = Data.VILLAGE_CENTER + Vector3(0, 1, 0)
	await create_timer(0.3).timeout
	var up: Variant = get_first_node_in_group("upgrade_menu")
	up.open_for(p)
	up.select("leather_helm")
	await create_timer(0.4).timeout
	await _shot("desmanchar")
	up._scrap_btn.pressed.emit()
	await create_timer(0.2).timeout
	_ok(d.has_gear(1, "leather_helm"), "desmanchar pede o segundo clique")
	up._scrap_btn.pressed.emit()
	await create_timer(0.2).timeout
	_ok(not d.has_gear(1, "leather_helm"), "e então desmancha")
	print("GEAR_TRADE ", "OK" if _fails == 0 else "%d FALHAS" % _fails)
	quit(mini(_fails, 1))


## Nenhuma peça pode valer, vendida ou desmanchada e vendida, o que custa fazer ou comprar.
func _math() -> void:
	var bad := []
	var low := 0
	for item: String in Data.RECIPES:
		if not trade.is_piece(item) or (Data.RECIPES[item].get("cost", {}) as Dictionary).is_empty() or Data.SETS.get(Data.RECIPES[item].get("set", ""), {}).get("quest_only", false):
			continue
		for up in Data.UPGRADE_MAX + 1:
			var paid := 0.0
			for bill: Dictionary in [Data.RECIPES[item].get("cost", {}), trade._spent(item, up, "")]:
				for res: String in bill:
					paid += int(bill[res]) * (1 if res == "gold" else Data.elf_sell_price(res))
			var scrap := 0
			var gains: Dictionary = trade.scrap_yield(item, up)
			for res: String in gains:
				scrap += int(gains[res]) * Data.elf_sell_price(res)
			if paid > 0 and (trade.sell_value(item, up) > maxf(paid, 1.0) or (scrap > paid + ceili(Data.gear_level(item) / 2.0))):
				bad.append([item, up])
		low += 1
	_ok(bad.is_empty(), "%d peças: vender ou desmanchar nunca paga o que custou %s" % [low, bad.slice(0, 5)])
	for entry: Dictionary in Data.ELF_SHOP_BUY:
		var worth: int = trade.sell_value(entry.id) if entry.kind == "gear" else Data.elf_sell_price(entry.id)
		if worth >= int(entry.price):
			bad.append(entry.id)
	_ok(bad.is_empty(), "nada que o Elfo vende ele recompra por mais")
	_ok(int(Data.upgrade_cost("andarilho_helm", 0).gold) < int(Data.upgrade_cost("dragon_helm", 0).gold) and int(Data.upgrade_cost("dragon_helm", 0).gold) < int(Data.upgrade_cost("onix_lendario_helm", 0).gold), "melhorar custa conforme o nível da peça")


func _shot(shot: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	await create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [args[0], shot])


func _ok(good: bool, what: String) -> void:
	print("  OK  " if good else "  FAIL  ", what)
	_fails += int(not good)

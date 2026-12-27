extends SceneTree
## Teste integrado do Elfo Viajante (perambulação Mixamo + loja Comprar/Vender)
## e das duas novas armaduras (Ferro Nova e Dragão Espiritual) no jogo real.
##   godot --path . --script res://tests/traveling_elf_and_armors_smoke.gd -- [pasta_fotos]

var _failed := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else ""
	if not out.is_empty():
		DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Aelion"
	hud.port_input.text = "47479"
	hud.start_host()
	await _frames(15)

	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	var player := current_scene.get_node("Players/1") as Node3D
	var elf := get_first_node_in_group("traveling_elf") as Node3D
	var shop: Node = current_scene.find_child("ElfShopMenu", true, false)
	var world_map: Node = current_scene.find_child("WorldMap", true, false)

	_check(elf != null, "Elfo Viajante nasceu no mundo")
	_check(shop != null, "Menu ElfShopMenu criado no GameHud")
	if elf == null or shop == null:
		quit(1)
		return

	# 1) Verifica animações Mixamo e perambulação livre
	var anim: AnimationPlayer = elf.get("_anim")
	_check(anim != null and anim.has_animation("Idle") and anim.has_animation("Walk"), "Elfo tem animações Mixamo Idle e Walk")
	# Move jogador para longe para liberar o elfo a caminhar
	player.global_position = Vector3(20.0, WorldTerrain.height_at(20.0, 20.0), 20.0)
	var pos0 := elf.global_position
	elf.set("_wait_timer", 0.0)
	await create_timer(1.5).timeout
	var moved := Vector2(elf.global_position.x - pos0.x, elf.global_position.z - pos0.z).length()
	_check(moved > 1.2, "Elfo caminhou livremente pelo mapa (%.2f m)" % moved)
	_check(bool(elf.get("_moving")) and str(elf.get("_current_clip")) == "Walk", "Elfo tocou animação Walk enquanto caminhava")

	# 2) Move o elfo para a clareira aberta para fotos limpas sem árvores por cima, e aproxima o jogador
	var open_spot := Vector3(-5.0, WorldTerrain.height_at(-5.0, 5.0), 5.0)
	elf.global_position = open_spot
	player.global_position = Vector3(open_spot.x + 1.8, WorldTerrain.height_at(open_spot.x + 1.8, open_spot.z + 0.9), open_spot.z + 0.9)
	await create_timer(0.6).timeout
	_check(not bool(elf.get("_moving")), "Elfo parou para atender o jogador")
	var info: Dictionary = elf.call("interaction_info", player)
	_check(str(info.get("kind", "")) == "elf_shop", "Interação do Elfo é elf_shop")

	# 3) Teste do sistema de COMPRA (poções, materiais e armaduras)
	var stash: Dictionary = director.get("stash")
	var survival: Node = director.get("survival")
	stash["gold"] = 5000
	stash["dragon_scale"] = 3
	stash["wood"] = 12

	# Abre loja via interação (E)
	await _hold_interact(0.45)
	# O E abre a conversa; a loja vem do botão Negociar dela.
	var journal := get_first_node_in_group("journal")
	_check(journal.get("_target") == elf, "Segurar E começa a conversa com o Elfo")
	journal.call("_service", "elf_shop_menu")
	_check(bool(shop.get("active")), "Negociar abre a loja")
	await _frames(6)
	await _shot(out, "03_loja_comprar")

	# Compra poções e cristal
	director.rpc_id(1, "request_elf_buy", "health_potion")
	director.rpc_id(1, "request_elf_buy", "strength_potion")
	director.rpc_id(1, "request_elf_buy", "crystal")
	await _frames(6)
	var bag: Dictionary = survival.call("status", 1)
	_check(int(bag.get("health_potion", 0)) == 6, "Comprou Poção de Cura (bolsa = 6)")
	_check(int(bag.get("strength_potion", 0)) == 1, "Comprou Poção de Força (bolsa = 1)")
	_check(int(stash.get("crystal", 0)) == 1, "Comprou Cristal (estoque = 1)")
	_check(int(stash.get("gold", 0)) == 5000 - 22 - 35 - 45, "Ouro descontado exatamente (%d)" % int(stash.get("gold", 0)))

	# 4) Teste do sistema de VENDA (saque do estoque + poção da bolsa pessoal)
	shop.call("_set_mode", "sell")
	await _frames(6)
	await _shot(out, "04_loja_vender")
	var gold_before_sell := int(stash.get("gold", 0))
	director.rpc_id(1, "request_elf_sell", "dragon_scale", 2, false)   # 2 * 45 = +90
	director.rpc_id(1, "request_elf_sell", "health_potion", 1, true)   # 1 * 11 = +11
	await _frames(6)
	bag = survival.call("status", 1)
	_check(int(stash.get("dragon_scale", 0)) == 1, "Vendeu 2 Escamas de Dragão (restou 1)")
	_check(int(bag.get("health_potion", 0)) == 5, "Vendeu 1 Poção de Cura da bolsa pessoal (restou 5)")
	_check(int(stash.get("gold", 0)) == gold_before_sell + 46 + 6, "Ouro recebido exatamente (+52 -> %d)" % int(stash.get("gold", 0)))

	# 5) Armadura não se compra; veste as 5 peças da Armadura de Ferro Nova e fotografa no mundo real
	for piece: String in ["iron_helm", "iron_armor", "iron_legs", "iron_gloves", "iron_boots"]:
		director.rpc_id(1, "request_elf_buy", piece)
	await _frames(8)
	_check(not director.call("has_gear", 1, "iron_armor") and not director.call("has_gear", 1, "iron_helm"), "Elfo não vende armadura")
	director.call("grant_gear_all", ["iron_helm", "iron_armor", "iron_legs", "iron_gloves", "iron_boots"])
	await _frames(8)
	shop.call("close")
	# Aproxima câmera para ver bem o herói e o elfo lado a lado
	var cam := current_scene.find_child("Camera3D", true, false) as Camera3D
	if cam != null:
		cam.size = 7.5
	await create_timer(0.5).timeout
	var app_ferro: Dictionary = (player.get("avatar") as Node).get("profile")["appearance"]
	_check(str(app_ferro.get("top", "")) == "ferro" and str(app_ferro.get("helm", "")) == "ferro", "Armadura de Ferro Nova equipada no herói (%s)" % str(app_ferro.get("top", "")))
	await _shot(out, "01_elf_e_ferro")

	# 6) Veste as 5 peças da Armadura do Dragão Espiritual e fotografa no mundo real
	for piece: String in ["spirit_dragon_helm", "spirit_dragon_armor", "spirit_dragon_legs", "spirit_dragon_gloves", "spirit_dragon_boots"]:
		director.call("grant_gear_all", [piece])
	await _frames(8)
	await create_timer(0.5).timeout
	var app_esp: Dictionary = (player.get("avatar") as Node).get("profile")["appearance"]
	_check(str(app_esp.get("top", "")) == "dragao_espiritual" and str(app_esp.get("helm", "")) == "dragao_espiritual", "Armadura do Dragão Espiritual equipada no herói (%s)" % str(app_esp.get("top", "")))
	await _shot(out, "02_elf_e_dragao_espiritual")

	# 7) Abre Mapa do Mundo para verificar o marcador do Elfo Viajante
	if world_map != null:
		world_map.call("open_for", player, director)
		await _frames(6)
		await _shot(out, "05_mapa_elfo")
		world_map.call("close_map")

	print("ELF_AND_ARMORS %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)


func _hold_interact(seconds: float) -> void:
	Input.action_press("interact")
	await create_timer(seconds).timeout
	Input.action_release("interact")
	await _frames(4)


func _shot(folder: String, name: String) -> void:
	if folder.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))
	print("  SHOT ", name)


func _check(ok: bool, what: String) -> void:
	print(("  PASS " if ok else "  FAIL ") + what)
	if not ok:
		_failed += 1


func _frames(count: int) -> void:
	for _i in count:
		await process_frame

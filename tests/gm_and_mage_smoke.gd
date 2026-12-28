extends SceneTree
## Conta GM (nivel maximo, todos os 12 sets 3D e armas), NPC Mago na vila
## (4 atos dando sets 3D), e Save de Personagem persistente entre mundos.
## Precisa de janela:
##   godot --path . --script res://tests/gm_and_mage_smoke.gd -- [pasta]

const GameData = preload("res://scripts/game/game_data.gd")
const Talents = preload("res://scripts/game/talents.gd")
const CharacterSave = preload("res://scripts/game/character_save.gd")
const Campaign = preload("res://scripts/game/campaign.gd")
const Quests = preload("res://scripts/game/quests.gd")
const Masteries = preload("res://scripts/game/masteries.gd")
const Stones = preload("res://scripts/game/stones.gd")
const FastTravel = preload("res://scripts/game/fast_travel.gd")
const Territories = preload("res://scripts/game/territories.gd")
const CaveMaps = preload("res://scripts/world/cave_maps.gd")
const SnowMap = preload("res://scripts/world/snow_map.gd")

var _failed := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else ""
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var director := current_scene.get_node("GameDirector")
	var temp_dir := OS.get_environment("TEMP").path_join("ecos-char-smoke-%d" % OS.get_process_id())
	director.set("character_save_dir", temp_dir)
	director.set("autosave", false)

	_check(hud.hero_select.find_child("GmButton", true, false) == null, "a criacao de personagem nao tem conta GM")
	hud.name_input.text = "Criador Teste"
	hud.port_input.text = "47482"
	hud.start_host()
	await _frames(12)
	director.set("autosave", false)
	director.set("running", true)
	var player := current_scene.get_node("Players/1") as Node3D
	var avatar: Node = player.get("avatar")
	_check(int(director.call("level_of", 1)) == 1, "comeca no nivel 1 como todo mundo")
	director.get("chat").call("send", "/tudo")
	director.get("creator").call("ask_mode", true)
	await _frames(12)

	# 1) Conta GM: nivel 40, mochila 48, todos os 12 sets 3D e todas as quests concluidas
	_check(int(director.call("level_of", 1)) == Talents.MAX_LEVEL, "GM starts at max level (%d)" % int(director.call("level_of", 1)))
	_check(int(director.call("bag_slots")) == 48, "GM backpack is fully expanded (48)")
	for item: String in [
		"leather_armor", "iron_armor", "marsh_armor", "crypt_armor", "runic_armor",
		"andarilho_armor", "pelagem_armor", "sombrio_armor", "safira_armor", "noturno_armor", "carmesim_armor", "real_armor",
	]:
		_check(bool(director.call("has_gear", 1, item)), "GM owns %s" % item)
	var gm_quests: Node = director.get("quests")
	var gm_campaign: Node = director.get("campaign")
	var gm_waystone: Node = director.get("waystone")
	var gm_terr: Node = director.get("territories")
	var gm_caves: Node = director.get("caves")
	var gm_travel: Node = director.get("fast_travel")
	_check(bool(director.call("is_north_pass_open")), "GM has Frost Pass / Snowlands open immediately")
	_check(str(gm_campaign.get("chapter")) == "snow" and int(gm_campaign.get("step")) == Campaign.MISSIONS["snow"].size() and str(gm_campaign.call("guardian_state", "earth")) == "freed", "GM completed all Chapter I campaign missions")
	_check(int(gm_quests.get("captain")) == 2 and int(gm_quests.get("mage_stage")) == Quests.MAGE_QUESTS.size() * 2 and int(gm_quests.get("mystery")) == 3, "GM completed Captain, Mage and Mystery quests")
	var all_side_done := true
	for qid: String in Quests.SIDE_QUESTS:
		if int(gm_quests.call("stage_of", qid, director, 1)) != 3:
			all_side_done = false
	_check(all_side_done, "GM completed all side and far quests")
	var gm_class := str(director.call("player_class", 1))
	var all_mastery_done := true
	for mid: String in Masteries.QUESTS:
		if Masteries.class_of(mid) == gm_class and int(Masteries.stage(director, 1, mid)) != 3:
			all_mastery_done = false
	_check(all_mastery_done, "GM completed all class mastery quests")
	var gm_stones: Array = director.call("stones_of", 1)
	_check(Stones.ORDER.all(func(s: String) -> bool: return gm_stones.has(s)), "GM owns all Power Stones (%s)" % str(gm_stones))
	_check(bool(gm_waystone.call("has_checkpoint")), "GM has Waystone Ruins restored")
	_check(int(gm_terr.call("rescued_count")) == int(gm_terr.call("rescue_total")) and Territories.CAMPS.keys().all(func(t: String) -> bool: return str(gm_terr.call("status", t)) == "looted"), "GM cleared all territories and cages")
	_check(CaveMaps.ORDER.all(func(c: String) -> bool: return str(gm_caves.call("status", c)) == "looted" and int(gm_caves.call("days_left", c, 1)) == 0 and bool(gm_caves.get("trials").call("is_solved", c))), "GM cleared all caves and opened all cave seals with zero cooldown")
	_check(FastTravel.POINTS.keys().all(func(p: String) -> bool: return (gm_travel.get("unlocked") as Dictionary).has(p)), "GM unlocked all fast travel waystones")
	_check(["ferro_azul", "brejo", "cripta", "dragao", "dragao_espiritual"].all(func(s: String) -> bool: return str(director.call("set_lock", s, 1)).is_empty()), "GM unlocked all craftable armor recipes")
	var gate := get_first_node_in_group("north_pass_gate") as Node3D
	_check(gate != null and bool(gate.call("is_open")), "Frost Pass gate is visually open for GM")
	if gate != null:
		var prev_pos := player.global_position
		player.global_position = WorldTerrain.snap(Vector3(28, 0, -209), 0.1)
		gate.call("request_use")
		await _frames(2)
		_check(SnowMap.holds(player.global_position.z), "GM can cross Frost Pass into Snowlands immediately")
		player.global_position = prev_pos
		await _frames(2)

	# Testa visual 3D do Set do Brejo (musgo), Cripta (violeta) e Safira (4/4)
	director.rpc_id(1, "request_equip", "armor", "marsh_armor")
	await _frames(4)
	_check(str(avatar.get("profile")["appearance"]["top"]) == "musgo", "Marsh set wears 3D musgo look")
	director.rpc_id(1, "request_equip", "armor", "crypt_armor")
	await _frames(4)
	_check(str(avatar.get("profile")["appearance"]["top"]) == "violeta", "Crypt set wears 3D violeta look")
	for pair: Array in [["helm", ""], ["armor", "safira_armor"], ["bottom", "safira_legs"], ["gloves", "safira_gloves"], ["feet", "safira_boots"]]:
		director.rpc_id(1, "request_equip", pair[0], pair[1])
	await _frames(4)
	_check(int(director.call("set_pieces", 1).get("safira", 0)) == 4, "Sapphire set counts 4/4")
	_check(str(avatar.get("profile")["appearance"]["top"]) == "safira", "Sapphire set wears 3D safira look")
	await _shot(out, "gm_safira")

	# 2) Sai da sala GM e cria um personagem normal para testar Quests do Mago + Save de Personagem!
	hud.leave_button.pressed.emit()
	await _frames(8)
	hud.name_input.text = "AventureiroTeste"
	hud.port_input.text = "47483"
	hud.start_host()
	await _frames(12)
	director.set("autosave", false)
	director.set("running", true)
	player = current_scene.get_node("Players/1") as Node3D
	var stash: Dictionary = director.get("stash")
	var mage := current_scene.get_node_or_null("Frontier/Village/Mage") as Node3D
	_check(mage != null, "Mestre Aldren is in the village")
	if mage != null:
		player.global_position = mage.global_position + Vector3(1.6, 0.05, 1.4)
		await _frames(4)
		var quests: Node = director.get("quests")
		for act in 4:
			mage.rpc_id(1, "request_talk")
			await _frames(2)
			var need: Dictionary = quests.MAGE_QUESTS[act]["need"]
			for res: String in need:
				stash[res] = maxi(int(stash.get(res, 0)), int(need[res]))
			mage.rpc_id(1, "request_talk")
			await _frames(2)
		_check(int(quests.get("mage_stage")) == 8, "All 4 Mage acts completed")
		for reward_piece: String in ["andarilho_armor", "sombrio_armor", "safira_armor", "noturno_armor"]:
			_check(bool(director.call("has_gear", 1, reward_piece)), "Mage quest granted %s" % reward_piece)

	# Equipa Safira e salva o personagem pelo botao do menu Esc
	for pair: Array in [["armor", "safira_armor"], ["bottom", "safira_legs"], ["gloves", "safira_gloves"], ["feet", "safira_boots"]]:
		director.rpc_id(1, "request_equip", pair[0], pair[1])
	await _frames(3)
	var saved_level := int(director.call("level_of", 1))
	var save_btn := current_scene.find_child("SaveCharacterButton", true, false) as Button
	_check(save_btn != null, "Esc menu has SaveCharacterButton")
	if save_btn != null:
		save_btn.pressed.emit()
	await _frames(4)
	var listed := CharacterSave.list_characters(temp_dir)
	_check(listed.size() == 1 and str(listed[0]["name"]) == "AventureiroTeste", "CharacterSave wrote AventureiroTeste to disk")

	# 3) Novo mundo do zero com o mesmo personagem: carrega nivel, sets e equipamento!
	hud.leave_button.pressed.emit()
	await _frames(8)
	hud.name_input.text = "AventureiroTeste"
	hud.port_input.text = "47484"
	hud.start_host()
	await _frames(12)
	_check(int(director.call("level_of", 1)) == saved_level and saved_level > 1, "Reloaded character keeps level (%d)" % int(director.call("level_of", 1)))
	_check(bool(director.call("has_gear", 1, "safira_armor")) and bool(director.call("has_gear", 1, "noturno_armor")), "Reloaded character keeps quest armor sets")
	_check(str(director.call("equipped_item", 1, "armor")) == "safira_armor", "Reloaded character keeps worn armor")

	CharacterSave.delete_character("AventureiroTeste", temp_dir)
	print("GM_MAGE %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)


func _shot(folder: String, name: String) -> void:
	if folder.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))


func _check(ok: bool, what: String) -> void:
	print(("  PASS " if ok else "  FAIL ") + what)
	if not ok:
		_failed += 1


func _frames(count: int) -> void:
	for i in count:
		await process_frame

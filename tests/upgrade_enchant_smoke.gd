extends SceneTree
## Smoke test de Aprimoramento (+1 a +5) e Encantamentos Elementais:
## 1. Aprimoramento de arma (+1..+3) aumenta damage_mult e armadura (+1..+2) aumenta health_bonus
## 2. Encantamento elemental ("fogo") aplica bônus de dano e cria aura 3D na arma
## 3. Botão no Ferreiro abre a UpgradeMenu + captura de tela
## 4. Persistência em CharacterSave mantém aprimoramentos e encantamentos após recarregar

const GameData := preload("res://scripts/game/game_data.gd")
const CharacterSave := preload("res://scripts/game/character_save.gd")
const SHOTS := "C:/Users/blunt/.gemini/antigravity/brain/66a4ff37-7154-482e-9301-594a1319f2b5/scratch/shots"

var _fails := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  PASS %s" % msg)
	else:
		_fails += 1
		printerr("  FAIL %s" % msg)


func _wait(frames: int) -> void:
	for _i in frames:
		await process_frame


func _snap(name: String) -> void:
	await _wait(6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [SHOTS, name])
	print("  SHOT %s/%s.png" % [SHOTS, name])


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(SHOTS)
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed

	var mp_hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var director := current_scene.get_node("GameDirector")
	var temp_dir := OS.get_environment("TEMP").path_join("ecos-upg-smoke-%d" % OS.get_process_id())
	director.set("character_save_dir", temp_dir)
	director.set("autosave", false)

	mp_hud.name_input.text = "FerreiroTeste"
	mp_hud.hero_select.call("select_hero", "guardian")
	mp_hud.port_input.text = "47487"
	mp_hud.start_host()
	await _wait(16)
	director.set("autosave", false)
	director.set("running", true)

	var player := current_scene.get_node("Players/1") as Node3D
	director.call("_grant_gm_account", 1)
	var stash: Dictionary = director.get("stash")
	stash["gold"] = 5000
	stash["essence"] = 50
	stash["crystal"] = 50
	stash["iron"] = 50
	stash["dragon_scale"] = 20
	stash["dragon_heart"] = 10
	stash["molten_stinger"] = 10
	stash["rift_shard"] = 10

	director.rpc_id(1, "request_equip", "weapon", "dragon_greatsword")
	director.rpc_id(1, "request_equip", "armor", "runic_armor")
	await _wait(6)

	var base_dmg := float(director.call("gear_stat", player, "damage_mult", 1.0))
	var base_hp := float(director.call("gear_stat", player, "health_bonus", 0.0))

	# Aprimora arma até +3 e armadura até +2
	for _i in 3:
		director.rpc_id(1, "request_upgrade_gear", "dragon_greatsword")
	for _i in 2:
		director.rpc_id(1, "request_upgrade_gear", "runic_armor")
	await _wait(6)

	_check(int(director.call("item_upgrade", 1, "dragon_greatsword")) == 3, "arma aprimorada para +3")
	_check(int(director.call("item_upgrade", 1, "runic_armor")) == 2, "armadura aprimorada para +2")
	var upg_dmg := float(director.call("gear_stat", player, "damage_mult", 1.0))
	var upg_hp := float(director.call("gear_stat", player, "health_bonus", 0.0))
	_check(upg_dmg > base_dmg * 1.17, "dano aumentou com +3 (%.2f -> %.2f)" % [base_dmg, upg_dmg])
	_check(upg_hp >= base_hp + 19.5, "vida aumentou com +2 (%.0f -> %.0f)" % [base_hp, upg_hp])

	# Encantamento de fogo na arma + aura 3D
	director.rpc_id(1, "request_enchant_gear", "dragon_greatsword", "fogo")
	await _wait(14)
	_check(str(director.call("equipped_enchant", 1)) == "fogo", "arma encantada com Fogo")
	var enc_dmg := float(director.call("gear_stat", player, "damage_mult", 1.0))
	_check(enc_dmg > upg_dmg * 1.11, "encantamento de Fogo somou +12%% dano (%.2f -> %.2f)" % [upg_dmg, enc_dmg])
	var aura := player.find_child("EnchantAura", true, false)
	_check(aura != null, "aura 3D EnchantAura criada na arma")

	# Abre pelo botão do Ferreiro e captura tela
	var smith: Node = get_first_node_in_group("smith_menu")
	smith.call("open_for", player)
	await _wait(4)
	var upg_btn := smith.find_child("UpgradeButton", true, false) as Button
	_check(upg_btn != null, "botão Aprimorar/Encantar presente no Ferreiro")
	if upg_btn != null:
		upg_btn.pressed.emit()
	await _wait(6)
	var upg_menu: Node = get_first_node_in_group("upgrade_menu")
	_check(upg_menu != null and bool(upg_menu.get("active")), "UpgradeMenu aberta pelo Ferreiro")
	upg_menu.call("select", "dragon_greatsword")
	await _snap("upgrade_enchant_ui")
	upg_menu.call("close")

	# Save e reload do personagem
	_check(int(director.call("save_character", 1)) == OK, "save_character salvo com upgrades/encantamentos")
	mp_hud.leave_button.pressed.emit()
	await _wait(12)

	mp_hud.name_input.text = "FerreiroTeste"
	mp_hud.port_input.text = "47488"
	mp_hud.start_host()
	await _wait(16)
	_check(int(director.call("item_upgrade", 1, "dragon_greatsword")) == 3, "reload mantém arma +3")
	_check(int(director.call("item_upgrade", 1, "runic_armor")) == 2, "reload mantém armadura +2")
	_check(str(director.call("item_enchant", 1, "dragon_greatsword")) == "fogo", "reload mantém encantamento Fogo")

	CharacterSave.delete_character("FerreiroTeste", temp_dir)
	mp_hud.leave_button.pressed.emit()
	await _wait(6)
	print("UPGRADE_ENCHANT %s (%d falhas)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)

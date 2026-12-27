extends SceneTree
## Smoke test da virada MMO inicial:
## 1. Spawn na Vila do Ermo (VILLAGE_CENTER)
## 2. (a fome e a comida saíram do jogo)
## 3. Progressão de poderes (desbloqueio por nível 1/2/4/6/8) + Barra 1–5 equipável
## 4. Distribuição de níveis de mobs por distância a partir da Vila (Lv 1-3 na saída leste)
## 5. HUD inferior reduzido + retrato 3D sem corte (incluindo Elmo de Dragão)

const GameData := preload("res://scripts/game/game_data.gd")
const Talents := preload("res://scripts/game/talents.gd")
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
	var hud: Node = current_scene.get_node("Interface/GameHud")
	director.set("autosave", false)

	mp_hud.name_input.text = "NovatoMMO"
	mp_hud.hero_select.call("select_hero", "guardian")
	mp_hud.port_input.text = "47485"
	mp_hud.start_host()
	await _wait(16)
	director.set("autosave", false)
	director.set("running", true)

	var player := current_scene.get_node("Players/1") as Node3D
	_check(player != null, "jogador criado no mundo")
	var dist_village := Vector2(player.global_position.x - GameData.VILLAGE_CENTER.x, player.global_position.z - GameData.VILLAGE_CENTER.z).length()
	_check(dist_village < 12.0, "spawn dentro da Vila do Ermo (dist=%.1fm)" % dist_village)

	var peer := int(player.call("peer_id"))

	# Progressão de poderes no nível 1
	var powers := GameData.class_powers("guardian")
	var bar1: Array = director.call("equipped_powers", peer, "guardian")
	_check(bar1[0] == powers[0]["id"], "Nv. 1 começa com o 1º poder equipado (%s)" % bar1[0])
	_check(bar1[1] == "" and bar1[2] == "" and bar1[3] == "" and bar1[4] == "", "slots 2–5 começam vazios no Nv. 1")
	_check(not bool(director.call("power_unlocked", peer, "guardian", powers[1]["id"])), "2º poder bloqueado no Nv. 1")

	# HUD reduzido
	var portrait := hud.get("_portrait") as Control
	var attack_slot := (hud.get("_slots") as Dictionary)["attack"] as Control
	_check(portrait.custom_minimum_size.x <= 64.0, "retrato reduzido (%.0fpx)" % portrait.custom_minimum_size.x)
	_check(attack_slot.custom_minimum_size.x <= 60.0, "slots da barra reduzidos (%.0fpx)" % attack_slot.custom_minimum_size.x)

	# Curva de XP RPG raiz e sistema de Mana
	_check(Talents.xp_to_next(1) == 150 and Talents.xp_to_next(2) == 350 and Talents.xp_to_next(5) == 1550, "curva RPG raiz (150 / 350 / 1550 XP)")
	_check(absf(float(player.get("max_mana")) - 70.0) < 0.1, "mana base do Guardião = 70 (%.0f)" % float(player.get("max_mana")))
	var mana_bar := hud.get("_mana_bar") as Control
	_check(mana_bar != null and mana_bar.visible, "barra de mana visível no HUD")
	var m_before := float(player.get("mana"))
	director.get_node("Powers").rpc_id(1, "request", 0, Vector3.FORWARD, player.global_position + Vector3.FORWARD * 2.0)
	await _wait(4)
	_check(float(player.get("mana")) < m_before - 15.0, "lançar poder consome mana (%.0f -> %.0f)" % [m_before, float(player.get("mana"))])
	player.set("mana", 5.0)
	var m_low := float(player.get("mana"))
	director.call("resolve_special", player, player.global_position, Vector3.FORWARD)
	await _wait(2)
	_check(float(player.get("mana")) >= m_low - 0.1, "especial bloqueado sem mana suficiente")
	await _wait(25)
	_check(float(player.get("mana")) > m_low + 1.0, "mana regenera automaticamente (%.1f -> %.1f)" % [m_low, float(player.get("mana"))])

	# Screenshot Nv 1 na Vila com HUD compacto + barra de mana
	await _snap("mmo_lv1_hud")

	# Sobe para Nv. 6 (3800 XP na curva RPG raiz) -> desbloqueia poderes de Nv. 3 e 6
	director.call("grant_xp", 3800)
	await _wait(8)
	var lvl := int(director.call("level_of", peer))
	var bar6: Array = director.call("equipped_powers", peer, "guardian")
	_check(lvl == 6, "subiu para Nv. %d (esperado 6 com 3800 XP)" % lvl)
	_check(bar6[0] == powers[0]["id"] and bar6[1] == powers[1]["id"] and bar6[2] == powers[2]["id"], "poderes de Nv. 3 e 6 auto-equipados na barra (%s)" % str(bar6))
	_check(bar6[3] == "" and bar6[4] == "", "poderes de Nv. 10 e 14 continuam bloqueados")

	# Trocar poder na Barra 1-5 via TalentWindow
	var tw: Node = get_first_node_in_group("talent_window")
	tw.call("open_for", player, director)
	tw.call("show_page", 2)
	await _wait(6)
	var swapped: bool = tw.call("equip_power", 0, powers[2]["id"])
	await _wait(8)
	var bar_swapped: Array = director.call("equipped_powers", peer, "guardian")
	_check(swapped and bar_swapped[0] == powers[2]["id"] and bar_swapped[2] == "", "poder 3 movido para atalho [1] sem duplicar (%s)" % str(bar_swapped))
	await _snap("mmo_power_bar_ui")
	tw.call("close_window")
	await _wait(4)

	# Distribuição de níveis de mobs por distância da Vila (Terra 1–12, abrindo Neve no 11+)
	var near_lvl := GameData.region_level(35.0)
	var mid_lvl := GameData.region_level(140.0)
	var far_lvl := GameData.region_level(300.0)
	var edge_lvl := GameData.region_level(420.0)
	_check(near_lvl >= 1 and near_lvl <= 3, "mobs perto da Vila: Nv. %d (1–3)" % near_lvl)
	_check(mid_lvl >= 3 and mid_lvl <= 6, "mobs distância média: Nv. %d (3–6)" % mid_lvl)
	_check(far_lvl >= 9 and far_lvl <= 11, "mobs na Baixada/Norte: Nv. %d (9–11)" % far_lvl)
	_check(edge_lvl == 12, "borda extrema da Terra fecha no Nv. 12 (%d)" % edge_lvl)

	# Conta GM com Elmo de Dragão para conferir o retrato 3D + barra cheia
	director.call("_grant_gm_account", peer)
	director.rpc_id(1, "request_equip", "helm", "dragon_helm")
	director.rpc_id(1, "request_equip", "armor", "dragon_armor")
	await _wait(16)
	var bar_gm: Array = director.call("equipped_powers", peer, "guardian")
	_check(not str(bar_gm[4]).is_empty(), "GM Nv. 40 tem todos os 5 poderes equipados (%s)" % str(bar_gm))
	await _snap("mmo_gm_hud")

	mp_hud.leave_button.pressed.emit()
	await _wait(6)
	print("MMO_PROGRESSION %s (%d falhas)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)

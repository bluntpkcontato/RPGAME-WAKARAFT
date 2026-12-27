extends SceneTree
## Teste completo da classe Necromante: seleção, árvore de talentos, passiva Essência Sombria,
## golpes básicos + Decomposição, Q (Peste Necrótica), T (Pacto de Ossos), 5 poderes da barra,
## 5 poderes extras, lacaios (Guerreiro, Mago, Detonação, Exército) e ícones.
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/necromancer_smoke.gd

const PowerTree = preload("res://scripts/ui/power_tree.gd")
const Masteries = preload("res://scripts/game/masteries.gd")
const CharacterSave = preload("res://scripts/game/character_save.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const Talents = preload("res://scripts/game/talents.gd")
const Passives = preload("res://scripts/game/passives.gd")
const Basics = preload("res://scripts/game/basics.gd")
const Extra = preload("res://scripts/game/extra_powers.gd")
const WoodlandArt = preload("res://scripts/ui/woodland_art.gd")
const PassiveBadge = preload("res://scripts/ui/passive_badge.gd")

var _failures := 0
var _director: Node
var _player: Node3D
var _foes: Array[Node3D] = []


func _initialize() -> void:
	create_timer(110).timeout.connect(func() -> void:
		print("NECROMANCER FAIL timeout")
		quit(2))
	await _run()
	print("NECROMANCER ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures)
	quit(0 if _failures == 0 else 1)


func _expect(ok: bool, msg: String) -> void:
	if ok:
		print("  OK: ", msg)
	else:
		_failures += 1
		push_error("FAIL: " + msg)
		print("  FAIL: ", msg)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	# 1. Verificações estáticas de dados, ícones e brasão
	_expect(GameData.CLASSES.has("necromancer"), "GameData.CLASSES tem necromancer")
	var melee_factor := GameData.role_damage_factor("guardian")
	for cid in ["arcanist", "ranger", "necromancer", "druid"]:
		_expect(GameData.role_damage_factor(cid) < melee_factor, "%s tem menos dano base que o Guardião" % cid)
	for form in GameData.DruidData.FORMS:
		var ranged: bool = GameData.DruidData.KITS[form]["basic"]["type"] == "projectile"
		_expect((GameData.role_damage_factor("druid", form) < melee_factor) == ranged, "Papel de combate da forma " + form)
	_expect(GameData.CLASS_POWERS.get("necromancer", []).size() == 5, "5 poderes de barra do Necromante")
	_expect(Extra.LIST.get("necromancer", []).size() == 5, "5 poderes extras do Necromante")
	_expect(Basics.LIST.get("shadow", []).size() == 5, "5 golpes básicos do Necromante")
	_expect(Talents.has_tree("necromancer"), "Árvore de talentos do Necromante existe")
	_expect(Talents.TREES["necromancer"]["branches"].size() == 3, "3 ramos de talentos")
	_expect(Talents.TREES["necromancer"]["nodes"].size() == 15, "15 nós de talentos")
	for talent: String in Talents.TREES["necromancer"]["nodes"]:
		_expect(PowerTree.art(talent) != null, "Arte do talento " + talent)
	_expect(Passives.INFO.has("necromancer"), "Passiva Essência Sombria registrada")
	_expect(WoodlandArt.class_crest("necromancer") != null, "Brasão crest_necromancer.png carregado")
	_expect(PassiveBadge.emblem("necromancer").size() >= 8, "Emblema vetorial da passiva existe")
	for icon_id: String in ["attack", "basic_reap", "basic_bonebolt", "basic_blightfan", "basic_skull",
			"special", "dodge", "technique", "plague", "necro_warrior", "soul_drain", "necro_mage",
			"bone_detonate", "forgotten_army", "crypt_hands", "soul_spiral", "bone_prison",
			"reaper_scythe", "plague_nova"]:
		_expect(ResourceLoader.exists("res://assets/ui/skills/necromancer_%s.png" % icon_id), "Ícone necromancer_%s.png existe" % icon_id)
	_expect(GameData.weapon_usable("crook_staff", "necromancer"), "Necromante pode usar cajado (crook_staff)")
	_expect(GameData.weapon_usable("soul_staff", "necromancer"), "Necromante pode usar Cajado das Ossadas (soul_staff)")
	_expect(not GameData.weapon_usable("astral_armor", "necromancer"), "Sets exclusivos de Arcanista continuam bloqueados")

	var earned := 0
	for level in range(1, Talents.MAX_LEVEL + 1):
		if level > 1:
			earned += Talents.xp_to_next(level - 1)
			if Talents.minion_damage_factor(level) <= Talents.minion_damage_factor(level-1) or Talents.minion_health("warrior", level) != Talents.minion_health("warrior", level-1) + 10.0:
				_expect(false, "Falta crescimento no nível %d" % level)
		for rank in 3:
			var build := {"bone_plates": 1, "bone_wall": 1, "bonelord": rank}
			var allowed := Talents.learn_problem("necromancer", earned, build, "bonelord").is_empty()
			if allowed != (level >= [8, 16, 24][rank]):
				_expect(false, "Legião grau %d no nível %d" % [rank+1, level])
	_expect(Talents.minion_count(0) == 1 and Talents.minion_count(1) == 2 and Talents.minion_count(2) == 3 and Talents.minion_count(3) == 4, "Uma a quatro invocações por tipo")
	_expect(Talents.clean("necromancer", {"bonelord": 99}) == {"bonelord": 3}, "Limite de três graus também ao carregar")

	# 2. Entra no mundo como Necromante
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	_director = current_scene.get_node("GameDirector")
	_director.set("autosave", false)
	_director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	_expect(hud.hero_select.heroes().any(func(h: Dictionary) -> bool: return h["class"] == "necromancer"), "Disponível na criação")
	hud.hero_select.select_class("necromancer")
	hud._on_hero_changed("necromancer")
	hud.name_input.text = "Malakor"
	hud.port_input.text = "57891"
	hud.start_host()
	await _frames(12)
	_player = current_scene.get_node_or_null("Players/1") as Node3D
	_expect(_player != null, "Herói Necromante entrou no mundo")
	if _player == null:
		return
	_expect(str(_player.get("class_id")) == "necromancer", "class_id == necromancer")
	_expect(str(_director.call("style_of", 1)) == "shadow", "estilo inicial == shadow")
	_player.set_physics_process(false)
	var here := WorldTerrain.snap(Vector3(0, 0, 9)) + Vector3.UP * 0.05
	_player.global_position = here

	# Libera nível alto e técnica
	_director.call("grant_xp", 250000)
	_director.survival.get("_characters")[1]["technique"] = true
	await _frames(4)

	# 3. Testa árvore de talentos (ramo Senhor dos Ossos + bloqueio de subclasse)
	_director.rpc_id(1, "request_learn", "bone_plates")
	_director.rpc_id(1, "request_learn", "bone_wall")
	_director.rpc_id(1, "request_learn", "bonelord")
	_director.rpc_id(1, "request_learn", "dark_pact")
	_director.rpc_id(1, "request_learn", "forgotten_lord")
	await _frames(3)
	_expect(_director.call("talent_stat", 1, "minion_cap") == 1.0, "Talento Legião Sombria dá +1 lacaio")
	_expect(_director.call("talent_stat", 1, "detonate_bonus_pct") == 0.5, "Talento Comandante dá +50% Detonação")
	_expect(not str(_director.call("learn_problem", 1, "plaguebringer")).is_empty(), "Subclasse bloqueia linha 3 de outro ramo")

	for rank in [2, 3]:
		_director.rpc_id(1, "request_learn", "bonelord")
		await _frames(2)
		_expect(_director.call("talent_stat", 1, "minion_cap") == float(rank), "Legião Sombria grau %d" % rank)
	_expect(is_equal_approx(float(_director.call("talent_stat", 1, "summon_cd_pct")), 0.20), "Recarga reduzida uma vez")
	_expect(not str(_director.call("learn_problem", 1, "bonelord")).is_empty(), "Sem quarto grau de Legião")

	# Spawna 3 trolls alvo
	for i in 3:
		_director.call("_queue_spawn", "troll", 0.0, 0)
	for _t in 240:
		await physics_frame
		var found: Array[Node3D] = []
		for e: Node3D in _director.call("get_enemies"):
			if str(e.get("kind")) == "troll":
				found.append(e)
		if found.size() >= 3:
			_foes = found.slice(0, 3)
			break
	_expect(_foes.size() == 3, "3 alvos spawnados")
	if _foes.size() < 3:
		return
	for k in 3:
		var f := _foes[k]
		f.set_physics_process(false)
		f.set("max_health", 50000.0)
		f.set("health", 50000.0)
		f.global_position = WorldTerrain.snap(here + Vector3([-1.2, 0.0, 1.2][k], 0.0, -3.2 - 0.5 * k))

	# 4. Golpe básico melee (Foice Espectral no botão direito) -> fere, cura e aplica Decomposição
	_player.set("health", 50.0)
	var hp_before := float(_player.get("health"))
	_director.call("resolve_attack", _player, 0, here, Vector3.FORWARD, Vector3.INF, 1)
	await _frames(2)
	_expect(float(_foes[1].get("health")) < 50000.0, "Foice Espectral (básico direito) acertou alvo")
	_expect(float(_player.get("health")) > hp_before, "Foice Espectral drenou vida ao acertar")
	_expect(bool(_director.call("has_decay", _foes[1])), "Foice Espectral aplicou Decomposição")

	# 5. Especial (Q - Peste Necrótica)
	var hp_q := float(_foes[0].get("health"))
	_player.set("mana", 200.0)
	_director.call("resolve_special", _player, here, Vector3.FORWARD)
	await _frames(3)
	_expect(float(_foes[0].get("health")) < hp_q, "Peste Necrótica (Q) causou dano em área")
	_expect(bool(_director.call("has_decay", _foes[0])), "Peste Necrótica (Q) aplicou Decomposição")

	# 6. Poderes da barra 1-5: Guerreiro, Mago, Drenar Alma, Detonação Óssea, Exército dos Esquecidos
	var powers := _director.get_node("Powers")
	var spot := _foes[1].global_position
	_player.set("mana", 100.0)
	powers._ready_at.clear()
	powers.rpc_id(1, "request", 0, Vector3.FORWARD, spot)   # necro_warrior
	_expect(is_equal_approx(float(_player.get("mana")), 76.0), "O Guerreiro cobra 24 de mana ao invocar")
	await create_timer(0.45).timeout
	_expect(int(_director.minions.call("count_for", 1)) == 4, "Quatro Guerreiros por uso (%d)" % int(_director.minions.call("count_for", 1)))

	powers._ready_at.clear()
	powers.rpc_id(1, "request", 2, Vector3.FORWARD, spot)   # necro_mage
	await create_timer(0.45).timeout
	_expect(int(_director.minions.call("count_for", 1)) == 8, "Quatro Magos junto dos Guerreiros (%d lacaios)" % int(_director.minions.call("count_for", 1)))

	var positions := {}
	for unit: Dictionary in _director.minions.get("_minions").values():
		positions[unit["pos"]] = true
	_expect(positions.size() == 8, "Os oito lacaios ocupam posições distintas")
	_player.set("mana", 500.0)
	powers._ready_at.clear()
	powers.rpc_id(1, "request", 0, Vector3.FORWARD, spot)
	await create_timer(0.46).timeout
	_expect(int(_director.minions.call("count_for", 1)) == 8, "Reconjurar substitui só o grupo do mesmo tipo")

	# Técnica (T - Pacto de Ossos): cura e renova lacaios
	_player.set("health", 45.0)
	var hp_t := float(_player.get("health"))
	_director.rpc_id(1, "request_technique", Vector3.FORWARD, spot)
	await _frames(3)
	_expect(float(_player.get("health")) > hp_t, "Pacto de Ossos (T) curou o Necromante")

	# Drenar Alma (slot 1): fere e cura
	_player.set("health", 40.0)
	var hp_drain_p := float(_player.get("health"))
	var hp_drain_f := float(_foes[1].get("health"))
	powers._ready_at.clear()
	powers.rpc_id(1, "request", 1, Vector3.FORWARD, spot)   # soul_drain
	await create_timer(0.9).timeout
	_expect(float(_foes[1].get("health")) < hp_drain_f, "Drenar Alma causou dano contínuo")
	_expect(float(_player.get("health")) > hp_drain_p, "Drenar Alma curou o Necromante")

	# Detonação Óssea (slot 3): dano no Guerreiro reduz HP dele e gera Essência; Detonação sacrifica o mais ferido
	var warrior_id := -1
	for id: int in _director.minions.get("_minions"):
		if str(_director.minions.get("_minions")[id]["kind"]) == "warrior":
			warrior_id = id
			break
	_expect(warrior_id > 0, "Esqueleto Guerreiro encontrado com isca tanque")
	if warrior_id > 0:
		var decoy: Node = _director.minions.get("_minions")[warrior_id]["decoy"]
		_expect(decoy != null and decoy.call("is_alive"), "Isca tanque do Esqueleto Guerreiro está ativa")
		var hp_w := float(_director.minions.get("_minions")[warrior_id]["hp"])
		decoy.call("minion_take_hit", 25.0)
		_expect(float(_director.minions.get("_minions")[warrior_id]["hp"]) < hp_w, "Esqueleto Guerreiro absorve dano na própria vida")
	var count_before := int(_director.minions.call("count_for", 1))
	var hp_det := float(_foes[1].get("health"))
	powers._ready_at.clear()
	powers.rpc_id(1, "request", 3, Vector3.FORWARD, spot)   # bone_detonate
	await create_timer(0.5).timeout
	_expect(int(_director.minions.call("count_for", 1)) == count_before - 1, "Detonação Óssea sacrificou 1 lacaio")
	_expect(not _director.minions.get("_minions").has(warrior_id), "Detonação Óssea sacrificou o lacaio com menos vida")
	_expect(float(_foes[1].get("health")) < hp_det, "Detonação Óssea causou dano em área")

	# Mesmo com Essência cheia, os três poderes de invocação exigem mana.
	for _i in 6:
		_director.passives.call("shadow_essence", _player, true)
	await _frames(2)
	_expect(int(_player.get("passive_points")) == 5, "Essência Sombria chegou a 5 pontos")
	_expect(Passives.echoes(_player), "Essência Sombria pronta deixa próximo poder de graça")
	_director.call("apply_decay", _player, _foes[1], 8.0, 8.0)
	var hp_army := float(_foes[1].get("health"))
	powers._ready_at.clear()
	_player.set("mana", 0.0)
	for slot in [0, 2, 4]:
		powers.rpc_id(1, "request", slot, Vector3.FORWARD, spot)
	_expect(powers._ready_at.is_empty() and int(_player.get("passive_points")) == 5, "Sem mana, nenhuma invocação gasta Essência ou inicia recarga")
	var army_cost: float = _director.power_mana(1, GameData.CLASS_POWERS["necromancer"][4])
	_player.set("mana", army_cost + 20.0)
	powers.rpc_id(1, "request", 4, Vector3.FORWARD, spot)   # forgotten_army
	_expect(is_equal_approx(float(_player.get("mana")), 20.0) and int(_player.get("passive_points")) == 5, "Exército pago preserva a Essência")
	await create_timer(0.75).timeout
	_expect(int(_director.minions.call("count_for", 1)) == count_before - 1 + 5, "Exército dos Esquecidos somou 5 mortos-vivos (%d)" % int(_director.minions.call("count_for", 1)))
	_expect(float(_foes[1].get("health")) < hp_army - 40.0, "Exército explodiu Decomposição ativa e causou burst")
	var forms := {}
	var tanks := 0
	var visuals: Dictionary = _director.minions.get("_visuals")
	for m: Dictionary in _director.minions.get("_minions").values():
		if not m["army"]:
			continue
		var form := str(m["form"])
		forms[form] = int(forms.get(form, 0)) + 1
		if m["kind"] == "warrior" and is_instance_valid(m["decoy"]) and m["decoy"].is_alive():
			tanks += 1
		var rig: Variant = visuals.get(m["id"], {}).get("node")
		_expect(is_instance_valid(rig) and rig.form == form and rig.skeleton.find_bone("Skull") >= 0,
			"Modelo articulado sincronizado: " + form)
	_expect(forms == {"warrior": 2, "mage": 2, "abomination": 1}, "Formação do Exército sem contar lacaios individuais")
	_expect(tanks == 3, "Abominação mantém o terceiro tanque do Exército")

	_player.set("mana", 500.0)
	powers._ready_at.clear()
	powers.rpc_id(1, "request", 0, Vector3.FORWARD, spot)
	await create_timer(0.48).timeout
	_expect(int(_director.minions.call("count_for", 1)) == 13, "Quatro guerreiros, quatro magos e cinco soldados temporários")

	var units := _director.get_node("Minions")
	_player.set("mana", 40.0)
	units._simulate(1.0)
	_expect(is_equal_approx(float(_player.get("mana")), 40.0 - Talents.MINION_MANA_PER_SECOND), "Os treze lacaios pagam uma manutenção por segundo")
	_player.set("mana", 0.0)
	units._simulate(1.0)
	_expect(units.count_for(1) == 0, "Todos desaparecem quando falta mana de manutenção")
	_player.set("mana", 100.0)
	units.summon(_player, "warrior", spot)
	var warrior: Dictionary = units._minions.values()[0]
	var single_mult := Talents.minion_damage_factor(int(_director.level_of(1)))
	_expect(is_equal_approx(float(warrior["mult"]) * units.count_for(1), 2.0 * single_mult), "Quatro Guerreiros dividem o dano de dois")
	var initial_duration := float(warrior["until"]) - float(units._time)
	units.renew_all(1)
	units.renew_all(1)
	var limit := initial_duration + Talents.MINION_PACT_EXTENSION
	_expect(is_equal_approx(float(warrior["until"]) - float(units._time), limit), "O Pacto respeita o limite acumulado")
	units._simulate(limit + 0.01)
	_expect(units.count_for(1) == 0, "A invocação expira mesmo com mana disponível")
	# Último estado recebido por um cliente antes de perder o pacote de remoção.
	units._rpc_state([[warrior["id"], "warrior", spot, 0.0, false]])
	units._animate(1.1)
	_expect(units._visuals.is_empty(), "A última imagem desaparece mesmo sem outro pacote")

	# 7. Equipa e testa todos os 5 poderes extras pela TalentWindow
	var window: Variant = get_first_node_in_group("talent_window")
	window.open_for(_player, _director)
	window.show_page(2)
	await process_frame
	var extra_ids: Array = Extra.LIST["necromancer"].map(func(p: Dictionary) -> String: return p["id"])
	for i in 5:
		window._selected_slot = i
		window.equip_power(i, extra_ids[i])
		await process_frame
	window.close_window()
	_expect(_director.call("equipped_powers", 1, "necromancer") == extra_ids, "5 poderes extras equipados na barra")

	for i in 5:
		_player.set("mana", 500.0)
		powers._ready_at.clear()
		var foe_hp := float(_foes[1].get("health"))
		powers.rpc_id(1, "request", i, Vector3.FORWARD, spot)
		await create_timer(0.85).timeout
		_expect(float(_foes[1].get("health")) < foe_hp, "Poder extra %s acertou inimigo" % extra_ids[i])

	_progression()


func _progression() -> void:
	_expect(not Masteries.offered(_director, 1, "arc_fire"), "Provas elementais continuam exclusivas")
	_expect(not Masteries.offered(_director, 1, "arma_eclipse_arc"), "Cajado final exige o anterior")
	var location := _player.global_position
	var ids := ["necro_staff", "necro_horn", "necro_stone", "necro_stone2",
		"set_ossario", "set_ossario2", "set_ceifador", "set_ceifador2",
		"arma_mare_arc", "arma_jade_arc", "arma_fenix_arc", "arma_eclipse_arc"]
	for id: String in ids:
		var quest: Dictionary = Masteries.QUESTS[id]
		Masteries.accept(_director, 1, id)
		for goal: Dictionary in quest["goals"]:
			match goal["type"]:
				"give":
					_director.stash.merge(goal["res"], true)
				"visit":
					_player.global_position = goal["pos"]
					Masteries.check_visits(_director)
					_player.global_position = location
				"kill":
					for count in int(goal["count"]):
						Masteries.on_kill(_director, goal["kind"] if goal["kind"] != "" else "wolf", location)
		Masteries.deliver(_director, 1, id, location, "colosso")
		_expect(Masteries.stage(_director, 1, id) == 3, "Concluiu " + id)
		var items: Array = quest.get("gear_reward", [])
		if quest.has("weapon_reward"):
			items = [quest["weapon_reward"]["necromancer"]]
		for item: String in items:
			var slot: String = GameData.RECIPES[item]["slot"]
			_director.rpc_id(1, "request_equip", slot, item)
			_expect(_director.call("equipped_item", 1, slot) == item, "Equipou " + item)
			if slot != "weapon":
				_expect(not GameData.weapon_usable(item, "arcanist"), "Peça exclusiva " + item)
	_expect(_director.call("stones_of", 1).size() == 2, "Duas pedras de poder")
	var folder := "user://necromancer_test_%d" % Time.get_ticks_usec()
	_director.set("character_save_dir", folder)
	_expect(_director.call("save_character", 1) == OK, "Salvou personagem")
	var saved := CharacterSave.load_character("Malakor", folder)
	_expect(saved.get("class") == "necromancer" and saved.get("equipped_gear", {}).get("weapon") == "eclipse_staff", "Classe e cajado persistidos")
	var progress: Dictionary = saved.get("progress", {})
	var restored := Masteries.clean("necromancer", progress.get("mastery"), "shadow", {}, false)
	_expect(ids.all(func(id: String) -> bool: return restored.quests.get(id,{}).get("stage") == 3), "Missões preservadas ao recarregar")
	_expect(not Masteries.clean("guardian", restored, "shield", {}, false).quests.has("arma_eclipse_arc"), "Missão compartilhada não passa ao Guardião")
	CharacterSave.delete_character("Malakor", folder)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))


extends SceneTree
## Missões dos mestres de classe: dados, conversa pelos botões, objetivos, encomendas, entrega,
## estilo aprendido, save e recusa a outra classe.
##   godot --headless --path . --script res://tests/masteries_smoke.gd -- guardian|arcanist|ranger|druid|necromancer
##   ... -- guardian|arcanist|ranger|druid|necromancer armas            só as missões das coleções de armas
##   ... -- guardian|arcanist|ranger|druid|necromancer sets [set,set]     só as missões dos sets de classe

const M = preload("res://scripts/game/masteries.gd")
const Places = preload("res://scripts/game/quest_places.gd")
const Data = preload("res://scripts/game/game_data.gd")
const Look = preload("res://scripts/player/hero_appearance.gd")

var _failures := 0
var _class := "guardian"
var d: Variant
var q: Variant
var p: Variant
var journal: Variant


func _initialize() -> void:
	call_deferred("_run")


func _expect(value: bool, label: String) -> void:
	if not value:
		_failures += 1
	print("  ", "ok   " if value else "FALHA ", label)


func _run() -> void:
	create_timer(100).timeout.connect(func() -> void:
		print("MASTERIES FAIL (tempo)")
		quit(2))
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_class = args[0]
	_check_data()
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	d = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	await process_frame
	var port: int = 47610 + ["guardian", "arcanist", "ranger", "druid", "necromancer"].find(_class) + (absi(hash(args)) % 40) * 4
	_expect(root.get_node("NetworkManager").host_game(port, "MestreQA", {"class": _class, "appearance": Look.defaults()}) == OK, "sala aberta")
	for i in 6:
		await physics_frame
		await process_frame
	p = current_scene.get_node("Players/1")
	q = d.quests
	journal = current_scene.find_child("QuestJournal", true, false)
	d.set_physics_process(false)
	var chains := {"guardian": ["guard_cleaver", "guard_stone", "guard_dual", "guard_dance", "guard_stone2"], "arcanist": ["arc_staff", "arc_fire", "arc_two", "arc_thunder", "arc_ice", "arc_stone", "arc_stone2"], "ranger": ["ranger_bow", "ranger_stone", "ranger_guns", "ranger_duel", "ranger_stone2"],
		"necromancer": ["necro_staff", "necro_stone", "necro_horn", "necro_stone2"],
		"druid": ["druid_primal", "druid_primal_mastery"]}
	_expect(get_nodes_in_group("class_masters").size() == M.MASTERS.size(), "todos os mestres no mundo")
	if args.size() > 1 and args[1] == "armas":
		await _play_weapons()
		print("MASTERIES ARMAS ", _class.to_upper(), " ", "PASS" if _failures == 0 else "FAIL")
		quit(0 if _failures == 0 else 1)
		return
	if args.size() > 1:
		await _play_sets(args[2].split(",") if args.size() > 2 else PackedStringArray())
		print("MASTERIES SETS ", _class.to_upper(), " ", "PASS" if _failures == 0 else "FAIL")
		quit(0 if _failures == 0 else 1)
		return
	await _refuses_others()
	await _level_gate(chains[_class][0])
	d.progress[1]["xp"] = 9000000
	for id: String in chains[_class]:
		await _play(id)
		var taught := str(M.QUESTS[id].get("style", M.QUESTS[id].get("element", "")))
		if not taught.is_empty():
			_wear_style(taught)
	_save_check()
	print("MASTERIES ", _class.to_upper(), " ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _check_data() -> void:
	var bad: Array = []
	for id: String in M.QUESTS:
		var quest: Dictionary = M.QUESTS[id]
		var class_id := M.class_of(id)
		if quest.has("style") and not Data.CLASS_STYLES[class_id].has(quest["style"]):
			bad.append(id + ": estilo")
		for res: String in quest["reward"]:
			if not Data.RESOURCES.has(res):
				bad.append(id + ": " + res)
		var item := str(quest.get("weapon_reward", {}).get(class_id, ""))
		for piece: String in quest.get("gear_reward", []):
			var recipe: Dictionary = Data.RECIPES.get(piece, {})
			if not Data.weapon_usable(piece, class_id) or not Data.SETS.get(recipe.get("set", ""), {}).get("quest_only", false):
				bad.append(id + ": peça " + piece)
		if quest.has("weapon_reward") and (Data.RECIPES.get(item, {}).get("slot", "") != "weapon" or not Data.weapon_usable(item, class_id)):
			bad.append(id + ": arma " + item)
		for goal: Dictionary in quest["goals"]:
			for res: String in goal.get("res", {}).keys() + goal.get("cost", {}).keys():
				if not Data.RESOURCES.has(res):
					bad.append(id + ": " + res)
			for kind: String in [goal.get("kind", ""), goal.get("hunt", "")]:
				if kind.is_empty():
					continue
				if kind.begins_with("cave_") and Data.ENEMIES.has(kind):      # chefe de caverna: o mapa leva à boca dela
					if not Places._lair(d, kind, Vector3.ZERO).is_finite():
						bad.append(id + ": sem caverna de " + kind)
					continue
				if not Data.ENEMIES.has(kind) or not Data.WILD_ENCOUNTERS.any(func(s: Dictionary) -> bool: return s["kind"] == kind and not s["at_night"]):
					bad.append(id + ": sem encontro de dia de " + kind)
			if goal["type"] == "craft" and not Data.RECIPES.has(goal["item"]):
				bad.append(id + ": receita")
	for master: String in M.MASTERS:
		var look: Dictionary = M.MASTERS[master]["look"]
		var clean: Dictionary = Look.normalize(look)
		for field: String in look:
			if look[field] is String and clean[field] != look[field]:
				bad.append("%s: %s=%s" % [master, field, look[field]])
	_expect(bad.is_empty(), "dados das missões " + str(bad))
	var old := M.clean("guardian", null, "dual", {"shield": []}, true)
	_expect(old["styles"] == ["shield", "dual"], "personagem antigo de duas espadas continua com elas")
	_expect(M.clean("guardian", null, "dual", {}, false)["styles"] == ["shield"], "personagem novo começa só com o escudo")
	_expect(M.clean("arcanist", null, "fire", {}, false)["styles"] == Data.CLASS_STYLES["arcanist"], "arcanista novo já pode usar todos os elementos")
	_expect(M.clean("ranger", {"styles": ["x", 3], "quests": {"guard_dual": {"stage": 3}, "ranger_bow": "?"}}, "bow", 7, true) == {"styles": ["bow"], "quests": {}}, "save estragado é limpo")


func _person(contact: String) -> Node3D:
	for node: Node in get_nodes_in_group("journal_contacts"):
		if node.get_meta("contact", "") == contact:
			return node
	return null


func _talk(contact: String) -> void:
	if journal.active:
		journal.close()
	var npc := _person(contact)
	p.global_position = npc.global_position - npc.global_basis.z * 1.5
	var info: Dictionary = npc.interaction_info(p)
	_expect(bool(info.get("ok", false)), "dá para falar com " + contact)
	p._open_menu(npc, info)
	await process_frame


func _press() -> bool:
	var last: Variant = journal._detail.get_child(-1)
	if not last is Button or last.disabled:
		return false
	last.pressed.emit()
	return true


func _refuses_others() -> void:
	for master: String in M.MASTERS:
		if M.serves(master, _class):
			continue
		await _talk(master)
		_expect(journal.active and q.contact_ids(master).is_empty(), master + " não oferece missão a outra classe")
		_expect(str(journal._typed).begins_with(str(M.MASTERS[master]["other"]).get_slice(" / ", 0)), master + " indica o mestre certo")
	_expect(q.people_met() == M.MASTERS.keys().filter(func(id: String) -> bool: return not M.serves(id, _class)).size(), "conversar com mestres conta como conhecer moradores")
	journal.close()


func _level_gate(first: String) -> void:
	var master: String = M.QUESTS[first]["master"]
	await _talk(master)
	journal._select(first)
	_expect(not _press(), "sem botão de aceitar abaixo do nível")
	q.request_journal("accept", first, master)
	_expect(q.stage_of(first, d) == 0, "anfitrião recusa abaixo do nível")
	journal.close()
	if _class == "guardian":
		d.progress[1]["xp"] = 9000000
		d.gear[1] = ["bone_cleaver"]
		d.request_equip.rpc_id(1, "shield", "bone_cleaver")
		_expect(d.style_of(1) == "shield" and d.offhand_problem(1, "bone_cleaver").contains("Ysolda"), "nível alto sem a missão: aponta a mestra")
		d.gear[1] = []
	elif _class == "ranger":
		d.progress[1]["xp"] = 9000000
		d.gear[1] = ["bronze_handbow"]
		d.request_equip.rpc_id(1, "weapon", "bronze_handbow")
		_expect(d.style_of(1) == "bow" and d.sidearm_problem(1, "bronze_handbow").contains("Davin"), "nível alto sem a missão: aponta o mestre")
		d.gear[1] = []
	elif _class == "druid":
		d.stash["essence"] = 50
		_expect(not d.style_known(1, "primal") and not d.style_problem(1, "primal", Data.HEARTH_POS).is_empty(), "sem a missão: Feras Primais fechadas")
	elif _class == "arcanist":
		d.stash["essence"] = 50
		for element: String in Data.CLASS_STYLES["arcanist"]:
			_expect(element == d.style_of(1) or d.style_problem(1, element, Data.HEARTH_POS).is_empty(), "nível 1 sem missão: pode trocar para " + element)
	d.equipped_gear.erase(1)


func _play(id: String) -> void:
	var quest: Dictionary = M.QUESTS[id]
	var goals: Array = quest["goals"]
	for res: String in Data.RESOURCES:
		d.stash[res] = 0
	_expect(M.marker(d, 1, quest["master"]) == "new", id + ": mestre com !")
	await _talk(quest["master"])
	journal._select(id)
	_expect(_press() and q.stage_of(id, d) == 1 and d.progress[1]["tracked_quest"] == id, id + ": aceita pelo botão e acompanha")
	journal.close()
	q.request_journal("deliver", id, quest["master"])
	_expect(q.stage_of(id, d) == 1, id + ": não entrega antes da hora")
	_expect(Places.of(d, 1, id, 1, self).is_finite() or goals[0].get("kind", "?") == "", id + ": destino no mapa")
	for i in goals.size():
		await _do_goal(id, i, goals[i])
	_expect(q.stage_of(id, d) == 2 and M.marker(d, 1, quest["master"]) == "ready", id + ": pronta")
	var gold: int = d.stash["gold"]
	await _talk(quest["master"])
	if quest.get("stone", "") == "pick":
		_expect(journal._selected == id and not _press(), id + ": o E não escolhe a pedra sozinho")
		q.request_journal("deliver", id, quest["master"])
		q.request_journal("deliver:nada", id, quest["master"])
		_expect(q.stage_of(id, d) == 2 and d.stones_of(1).is_empty(), id + ": sem escolha válida não entrega")
		var pick: Variant = journal._detail.find_child("Pick_colosso", true, false)
		_expect(pick is Button, id + ": mostra as duas pedras")
		pick.pressed.emit()
		_expect(d.stones_of(1) == ["colosso"] and d.stone_of(1) == "colosso", id + ": recebe a escolhida, já em uso")
	else:
		_expect(journal._selected == id and _press(), id + ": entrega pelo botão")
	if quest.get("stone", "") == "other":
		_expect(d.stones_of(1) == ["colosso", "tormenta"] and d.stone_of(1) == "colosso", id + ": recebe a que faltava, sem trocar a em uso")
	_expect(q.stage_of(id, d) == 3, id + ": concluída")
	var price := 0
	for goal: Dictionary in goals:
		price += int(goal.get("res", {}).get("gold", 0))
	_expect(d.stash["gold"] == gold - price, id + ": cobra o ouro pedido (%d)" % price)
	var item := str(quest.get("weapon_reward", {}).get(_class, ""))
	_expect(item.is_empty() or d.has_gear(1, item), id + ": recebe " + item)
	if quest.has("style"):
		_expect(d.style_known(1, quest["style"]), id + ": estilo aprendido")
	var xp: int = d.progress[1]["xp"]
	q.request_journal("deliver", id, quest["master"])
	_expect(d.progress[1]["xp"] == xp, id + ": paga uma vez só")
	journal.close()


## Coleções de armas ("arma_..."): a do Eclipse só abre depois da Fênix; a arma entregue veste.
func _play_weapons() -> void:
	var chain: Array = M.QUESTS.keys().filter(func(id: String) -> bool: return id.begins_with("arma_") and M.for_class(id, _class))
	_expect(chain.size() == (1 if _class == "druid" else 4), "missões de arma da classe (%d)" % chain.size())
	_expect(not M.accept_problem(d, 1, chain[0]).is_empty(), "nível baixo: ainda não")
	d.progress[1]["xp"] = 9000000
	# as outras missões do mesmo mestre já fechadas, para o sinal ser só o desta
	for id: String in M.QUESTS:
		if M.for_class(id, _class) and not id in chain:
			M.record(d, 1)["quests"][id] = {"stage": 3, "n": {}}
	for id: String in chain:
		if M.QUESTS[id].has("after"):
			_expect(q.stage_of(id, d) == 0, id + ": abre depois da primeira")
		elif id.begins_with("arma_fenix"):
			_expect(q.stage_of(id.replace("fenix", "eclipse"), d) == -1, id + ": o Eclipse espera")
		await _play(id)
		var item := str(M.QUESTS[id]["weapon_reward"][_class])
		d.request_equip.rpc_id(1, "weapon", item)
		_expect(d.equipped_item(1, "weapon") == item, id + ": veste " + item)


## Os sets de classe: a segunda parte só abre depois da primeira, e no fim o set está completo.
func _play_sets(only: PackedStringArray) -> void:
	var chain: Array = M.QUESTS.keys().filter(func(id: String) -> bool:
		return M.QUESTS[id].has("gear_reward") and M.class_of(id) == _class and (only.is_empty() or id.trim_prefix("set_").trim_suffix("2") in only))
	_expect(not M.accept_problem(d, 1, chain[0]).is_empty(), "nível baixo: ainda não")
	d.progress[1]["xp"] = 9000000
	for id: String in chain:
		var quest: Dictionary = M.QUESTS[id]
		if quest.has("after"):
			_expect(q.stage_of(id, d) == 0, id + ": abre depois da primeira parte")
		else:
			_expect(q.stage_of(id + "2", d) == -1, id + ": a segunda parte espera")
		await _play(id)
		for piece: String in quest["gear_reward"]:
			_expect(d.has_gear(1, piece), id + ": recebe " + piece)
			var slot: String = Data.RECIPES[piece]["slot"]
			d.request_equip.rpc_id(1, slot, piece)
			_expect(d.equipped_item(1, slot) == piece, id + ": veste " + piece)
			_expect(ResourceLoader.exists("res://assets/ui/icons/%s.png" % piece), id + ": ícone de " + piece)
			_expect(not d.craft_problem(1, piece, Vector3.ZERO).is_empty(), id + ": o ferreiro não forja " + piece)
		if quest.has("after"):
			var set_id: String = Data.RECIPES[quest["gear_reward"][0]]["set"]
			_expect(int(d.set_pieces(1).get(set_id, 0)) == 5, set_id + ": set completo no corpo")
			for i in 4:
				await process_frame
			_expect(not preload("res://scripts/game/gear_sounds.gd").material(p).is_empty(), set_id + ": tem barulho próprio")


## Põe o personagem no estilo (ou forma) que o objetivo pede; devolve como desfazer.
func _style_for(goal_style: String, on: bool) -> void:
	if _class == "druid":
		if on:
			d.forms._forms[1] = {"form": {"beast": "tiger", "primal_beast": "gorilla"}.get(goal_style, goal_style), "until": INF, "tick": INF}
		else:
			d.forms._forms.erase(1)
	else:
		var others: Array = Data.CLASS_STYLES[_class].filter(func(s: String) -> bool: return s != goal_style)
		d.progress[1]["style"] = goal_style if on else others[0]


func _do_goal(id: String, i: int, goal: Dictionary) -> void:
	match goal["type"]:
		"kill":
			var kind := str(goal["kind"]) if goal["kind"] != "" else "wolf"
			q.on_kill("red_dragon" if goal["kind"] != "" else "wolf", p.global_position + Vector3(200, 0, 0))
			if goal["kind"] != "":
				q.on_kill("red_dragon", p.global_position)
			_expect(M.goal_progress(d, 1, id, i)[0] == 0, id + ": abate errado ou longe não conta")
			if goal.has("style"):
				var now := str(d.progress[1].get("style", ""))
				_style_for(goal["style"], false)
				q.on_kill(kind, p.global_position)
				_expect(M.goal_progress(d, 1, id, i)[0] == 0, id + ": com o estilo antigo não conta")
				d.progress[1]["style"] = now
				if M.QUESTS[id].has("gear_reward") or _class == "druid":
					_style_for(goal["style"], true)
			for n in int(goal["count"]):
				q.on_kill(kind, p.global_position)
			if _class == "druid":
				d.forms._forms.erase(1)
		"fetch":
			await _talk(goal["from"])
			_expect(journal._selected == "fetch:" + id, id + ": encomenda já aparece aberta com " + goal["who"])
			_expect(not _press(), id + ": sem ouro não leva")
			q.request_journal("fetch", id, goal["from"])
			_expect(M.goal_progress(d, 1, id, i)[0] == 0, id + ": anfitrião recusa sem ouro")
			d.stash["gold"] = int(goal["cost"]["gold"])
			journal._refresh()
			_expect(_press() and d.stash["gold"] == 0, id + ": paga e leva")
			journal.close()
		"give":
			for res: String in goal["res"]:
				d.stash[res] = int(goal["res"][res])
		"visit":
			var before: Vector3 = p.global_position
			p.global_position = goal["pos"] + Vector3(float(goal["radius"]) + 6.0, 0, 0)
			M.check_visits(d)
			_expect(M.goal_progress(d, 1, id, i)[0] == 0, id + ": longe não conta")
			p.global_position = goal["pos"] + Vector3(2, 0, 0)
			q._process(1.0)
			p.global_position = before
		"craft":
			d.gear[1] = (d.gear.get(1, []) as Array) + [goal["item"]]
	_expect(M.goal_progress(d, 1, id, i)[0] == M.goal_progress(d, 1, id, i)[1], "%s: objetivo %d (%s)" % [id, i + 1, goal["type"]])


func _wear_style(style: String) -> void:
	if style == "dual":
		d.request_equip.rpc_id(1, "weapon", "fang_blade")
		d.request_equip.rpc_id(1, "shield", "tempered_weapon")
	elif style == "guns":
		d.request_equip.rpc_id(1, "weapon", "briar_handbow")
	else:
		d.stash["essence"] = 20
		p.global_position = Data.HEARTH_POS + Vector3(1.5, 0, 1.5)
		d.request_style.rpc_id(1, style)
	_expect(d.style_of(1) == style, "usa o estilo " + style)


func _save_check() -> void:
	var saved: Dictionary = bytes_to_var(var_to_bytes(d.progress[1]))
	var back := M.clean(_class, saved["mastery"], saved["style"], saved["style_bars"], true)
	back["styles"].sort()
	d.progress[1]["mastery"]["styles"].sort()
	_expect(back == d.progress[1]["mastery"], "avanço sobrevive ao save")
	d.learn_style(1, "nada")
	_expect(M.clean(_class, d.progress[1]["mastery"], saved["style"], {}, true)["styles"].has("nada") == false, "estilo inválido não entra")

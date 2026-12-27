extends SceneTree
## Tecla H: alternar elemento, arma ou feras, em qualquer lugar.
##   godot --headless --path . --script res://tests/swap_style_smoke.gd -- <classe> [porta]

const GameData = preload("res://scripts/game/game_data.gd")
const DruidData = preload("res://scripts/game/druid_data.gd")

var _failures := 0
var d: Node
var p: Node3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var hero := args[0] if args.size() > 0 else "arcanist"
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	d = current_scene.get_node("GameDirector")
	d.set("autosave", false)
	d.set("character_save_enabled", false)
	await process_frame
	root.get_node("NetworkManager").call("host_game", int(args[1]) if args.size() > 1 else 47611, "Troca",
			{"class": hero, "appearance": preload("res://scripts/player/hero_appearance.gd").defaults()})
	for i in 300:
		await physics_frame
		p = current_scene.get_node_or_null("Players/1") as Node3D
		if p != null:
			break
	_expect(p != null, "herói entrou")
	if p != null:
		p.global_position = Vector3(30, WorldTerrain.height_at(30, 30) + 0.2, 30)      # longe da fogueira
		await _frames(5)
		await call("_" + hero)
		d.call("_record_character", 1)
		var saved: Dictionary = d.get("_characters").values()[0]["progress"]
		_expect(saved.get("second", "?") == d.progress[1]["second"] and saved.get("swap_gear", {"?": 1}) == d.progress[1]["swap_gear"], "vai para o save")
	print("SWAP STYLE ", hero, " ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _arcanist() -> void:
	var first: String = d.style_of(1)
	await _press()
	_expect(d.style_of(1) == first and d.swap_target(1) == "", "nível baixo: H não troca")
	d.request_second.rpc_id(1, "fire")
	_expect(d.second_element(1) == "", "nível baixo: não leva o segundo")
	d.progress[1]["xp"] = 9000000
	d.stash["essence"] = 20
	d.request_second.rpc_id(1, "shield")
	_expect(d.second_element(1) == "", "só elementos")
	d.request_second.rpc_id(1, "fire")
	_expect(d.second_element(1) == "fire" and int(d.stash["essence"]) == 20, "o primeiro segundo elemento é grátis, longe da fogueira")
	d.request_second.rpc_id(1, "thunder")
	_expect(d.second_element(1) == "fire", "trocar o segundo: só na fogueira")
	d.power_bar[1] = ["comet", "", "", "", ""]
	d.note_fight(1)
	await _press(false)
	_expect(d.style_of(1) == "fire" and p.kit["special"]["id"] == "combustion", "H em combate: vira fogo")
	_expect(d.equipped_powers(1, "arcanist")[0] == "meteor", "barra do fogo")
	d.request_swap_style.rpc_id(1)
	d.request_swap_style.rpc_id(1)
	_expect(d.style_of(1) == "ice" or d.style_of(1) == "fire", "sem repetir no mesmo instante")
	await _rest()
	if d.style_of(1) == "fire":
		await _press()
	_expect(d.style_of(1) == "ice" and d.second_element(1) == "fire" and d.equipped_powers(1, "arcanist")[0] == "comet", "volta ao gelo com a barra dele")
	p.global_position = GameData.HEARTH_POS + Vector3(2, 0.2, 0)
	await _frames(2)
	d.request_second.rpc_id(1, "thunder")
	_expect(d.second_element(1) == "thunder" and int(d.stash["essence"]) == 14, "na fogueira o segundo muda por 6 de essência")
	var window: Node = get_first_node_in_group("talent_window")
	window.call("open_for", p, d)
	window.call("show_page", 2)
	await _frames(10)
	_expect(window.get("_element_btns")["thunder"].text.contains("(H)") and not window.get("_element_btns")["thunder"].disabled, "janela mostra o alternar")
	_expect(window.get("_element_btns")["fire"].text.contains("Levar"), "janela oferece o outro")
	await _rest()
	window.call("pick_style", "thunder")
	_expect(d.style_of(1) == "thunder", "clique na janela alterna")


func _druid() -> void:
	d.progress[1]["xp"] = 9000000
	await _press()
	_expect(d.human_style_of(1) == "grove", "sem a missão, H não troca")
	d.learn_style(1, "primal")
	await _press()
	_expect(d.human_style_of(1) == "primal", "de pé: vai para as Feras Primais longe da fogueira")
	await _rest()
	await _press()
	_expect(d.human_style_of(1) == "grove", "e volta")
	var forms: Node = d.get("forms")
	for pair: Array in [["tiger", "gorilla"], ["bear", "elephant"], ["eagle", "griffin"], ["dolphin", "shark"]]:
		if d.human_style_of(1) != "grove":
			d.set_style(1, "grove")
		d.get_node("Powers").get("_ready_at").clear()
		p.set("mana", 110.0)
		p.set("health", p.get("max_health"))
		if pair[0] == "dolphin":      # no lago, como se joga
			p.global_position = Vector3(-45, -0.7, 22)
			await _frames(10)
			_expect(p.swimming, "está na água")
		forms.call("_shift", p, 1, pair[0])
		await _rest()
		await _press()
		_expect(d.style_of(1) == pair[1] and p.form == pair[1] and p.style == pair[1], "%s vira %s direto (%s, vida %d, mana %d)" % [pair[0], pair[1], p.form, p.health, p.mana])
		_expect(p.flying == DruidData.is_flyer(pair[1]), "voo certo em " + pair[1])
		await _rest()
		await _press()
		_expect(d.style_of(1) == pair[1], "%s ainda descansa: fica como está" % pair[0])
		forms.call("release", 1)
		await _frames(3)
		_expect(d.style_of(1) == "primal" and p.style == "primal", "volta a humano no caminho novo")
	_expect(d.equipped_powers(1, "druid")[0] == "form_gorilla", "barra das Feras Primais")


func _guardian() -> void:
	d.gear[1] = ["tempered_weapon", "frost_blade", "ember_blade"]
	await _press()
	_expect(d.style_of(1) == "shield", "nível baixo: H não troca")
	d.progress[1]["xp"] = 9000000
	d.learn_style(1, "dual")
	await _press()
	_expect(d.style_of(1) == "dual" and d.offhand(1) != d.equipped_item(1, "weapon") and d.offhand(1) != "", "H: duas espadas")
	_expect(p.kit["special"]["id"] == "onslaught", "poderes das duas espadas")
	d.request_equip.rpc_id(1, "shield", "tempered_weapon")
	await _rest()
	d.note_fight(1)
	await _press(false)
	_expect(d.style_of(1) == "dual", "em combate a arma não troca")
	await _press()
	_expect(d.style_of(1) == "shield" and p.call("has_shield"), "H: volta ao escudo")
	await _rest()
	await _press()
	_expect(d.offhand(1) == "tempered_weapon", "lembra a última segunda espada (%s)" % d.offhand(1))


func _ranger() -> void:
	d.gear[1] = ["thorn_bow", "bronze_handbow", "gilded_pistol", "amber_bow"]
	d.progress[1]["xp"] = 9000000
	await _press()
	_expect(d.style_of(1) == "bow", "sem o mestre: H não troca")
	d.learn_style(1, "guns")
	d.request_equip.rpc_id(1, "weapon", "thorn_bow")
	await _press()
	_expect(d.style_of(1) == "guns" and p.style == "guns", "H: armas duplas")
	d.request_equip.rpc_id(1, "weapon", "bronze_handbow")
	await _rest()
	await _press()
	_expect(d.style_of(1) == "bow" and d.equipped_item(1, "weapon") == "thorn_bow", "H: volta ao último arco")
	await _rest()
	await _press()
	_expect(d.equipped_item(1, "weapon") == "bronze_handbow", "lembra a última arma de mão")


func _necromancer() -> void:
	d.progress[1]["xp"] = 9000000
	await _press()
	_expect(d.style_of(1) == "shadow", "Necromante segue igual")


## Espera a folga entre trocas no relógio do servidor (com o PC cheio ele anda mais devagar).
func _rest() -> void:
	var until: float = d.get("_world_time") + GameData.SWAP_WAIT + 0.1
	while float(d.get("_world_time")) < until:
		await physics_frame


## A tecla de verdade, pelo caminho do jogador.
func _press(calm := true) -> void:
	if calm:      # bicho solto por perto conta como luta e seguraria a troca de arma
		(d.get("_last_fight") as Dictionary).clear()
	Input.action_press("swap_style")
	await _frames(2)
	Input.action_release("swap_style")
	await _frames(4)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("  FALHOU: ", what)
	else:
		print("  ok: ", what)

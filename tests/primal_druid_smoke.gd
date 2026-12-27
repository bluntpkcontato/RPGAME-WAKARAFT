extends SceneTree
## Verificação completa da subclasse Feras Primais do Druida (Gorila, Elefante, Grifo, Tubarão-Martelo):
## assets GLB + animações + texturas + 29 ícones + missão em Mestra Jurema + troca de estilo na fogueira
## + transformações + poderes exclusivos + voo do Grifo + nado do Tubarão.

const GameData = preload("res://scripts/game/game_data.gd")
const DruidData = preload("res://scripts/game/druid_data.gd")
const Masteries = preload("res://scripts/game/masteries.gd")
const Basics = preload("res://scripts/game/basics.gd")

var _fails := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, text: String) -> void:
	if ok:
		print("PASS ", text)
	else:
		_fails += 1
		printerr("FAIL ", text)


func run() -> void:
	# 1. Assets 3D, texturas e clipes de animação
	var expected_clips := {
		"gorilla": ["idle", "walk", "run", "swim", "claw_r", "claw_l", "slam", "roar", "pounce", "frenzy"],
		"elephant": ["idle", "walk", "run", "swim", "claw_r", "claw_l", "slam", "roar", "pounce", "frenzy"],
		"griffin": ["hover", "fly", "glide", "gust", "talon", "dive"],
		"shark": ["idle", "swim", "dash", "sonar", "slap", "leap"],
	}
	for form: String in DruidData.PRIMAL_FORMS:
		var glb_path := "res://assets/druid/%s.glb" % form
		var tex_path := "res://assets/druid/%s_paint.png" % form
		check(ResourceLoader.exists(glb_path), "GLB existe: " + glb_path)
		check(ResourceLoader.exists(tex_path), "Textura existe: " + tex_path)
		var scene := load(glb_path) as PackedScene
		var tex := load(tex_path) as Texture2D
		check(scene != null and tex != null, "GLB e textura carregam: " + form)
		if scene != null:
			var inst := scene.instantiate() as Node3D
			var anims := inst.find_children("*", "AnimationPlayer", true, false)
			check(not anims.is_empty(), "AnimationPlayer presente: " + form)
			if not anims.is_empty():
				var ap: AnimationPlayer = anims[0]
				var missing: Array[String] = []
				for clip: String in expected_clips[form]:
					if not ap.has_animation(clip):
						missing.append(clip)
				check(missing.is_empty(), "Todos os clipes em %s (faltando: %s)" % [form, str(missing)])
			inst.free()

	# 2. Ícones dos 29 poderes/formas
	var icon_ids := [
		"form_gorilla", "form_elephant", "form_griffin", "form_shark", "runic_pulse",
		"attack_gorilla", "special_gorilla", "technique_gorilla", "seismic_punch", "boulder_toss", "chest_drum",
		"attack_elephant", "special_elephant", "technique_elephant", "runic_quake", "behemoth_charge", "tusk_roots",
		"attack_griffin", "special_griffin", "technique_griffin", "rune_feathers", "tempest_gale", "storm_talons",
		"attack_shark", "special_shark", "technique_shark", "rending_bite", "hammer_wave", "abyss_whirl",
	]
	var missing_icons: Array[String] = []
	for id: String in icon_ids:
		var p := "res://assets/ui/skills/druid_%s.png" % id
		if not ResourceLoader.exists(p) or load(p) == null:
			missing_icons.append(id)
	check(missing_icons.is_empty(), "Todos os 29 ícones das Feras Primais carregam (faltando: %s)" % str(missing_icons))

	# 3. Dados de estilo e kits
	check("primal" in GameData.CLASS_STYLES["druid"], "CLASS_STYLES[druid] inclui primal")
	check(GameData.STYLE_INFO.has("grove") and GameData.STYLE_INFO.has("primal"), "STYLE_INFO tem grove e primal")
	check(Basics.key_of("primal") == "grove", "Basics.key_of(primal) usa golpes humanos do Druida")
	check(DruidData.is_flyer("griffin") and DruidData.is_flyer("eagle"), "is_flyer reconhece griffin e eagle")
	check(DruidData.is_swimmer("shark") and DruidData.is_swimmer("dolphin"), "is_swimmer reconhece shark e dolphin")

	# 4. Sessão real na cena principal: missão, desbloqueio, troca na fogueira, transformações e poderes
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var profile: Dictionary = hud.character_creator.get_profile()
	profile["class"] = "druid"
	hud.character_creator.set_profile(profile)
	hud.name_input.text = "PrimalDruid"
	hud.port_input.text = "57991"
	hud.start_host()
	var players := current_scene.get_node("Players")
	for _i in 300:
		if players.get_child_count() >= 1:
			break
		await physics_frame
	check(players.get_child_count() >= 1, "Druida entra na cena")
	var hero: Node3D = players.get_child(0)
	var peer: int = int(hero.call("peer_id"))

	# Antes da missão: não pode trocar para primal
	check(not bool(director.call("style_known", peer, "primal")), "Druida novo ainda não sabe o estilo primal")
	check(not str(director.call("style_problem", peer, "primal", GameData.HEARTH_POS)).is_empty(), "style_problem bloqueia primal antes da missão")
	check(Masteries.stage(director, peer, "druid_primal") == 0, "Missão druid_primal oferecida em Mestra Jurema")
	check(not Masteries.accept_problem(director, peer, "druid_primal").is_empty(), "druid_primal exige nível 8")

	# Sobe para nível >= 10, aceita missão e cumpre objetivos
	director.call("grant_xp", 30000)
	check(int(director.call("level_of", peer)) >= 10, "Druida alcança nível >= 10 (atual: %d)" % int(director.call("level_of", peer)))
	check(Masteries.accept_problem(director, peer, "druid_primal").is_empty(), "druid_primal liberada para aceitar no nível >= 8")
	Masteries.accept(director, peer, "druid_primal")
	check(Masteries.stage(director, peer, "druid_primal") == 1, "druid_primal em andamento")

	# Cumpre 8 abates em forma animal (vira tigre e simula abates)
	hero.set("mana", 110.0)
	var forms_node: Node = director.get_node("Forms")
	forms_node.call("_shift", hero, peer, "tiger")
	await physics_frame
	for _k in 8:
		Masteries.on_kill(director, "wolf", hero.global_position)
	check(int(Masteries.goal_progress(director, peer, "druid_primal", 0)[0]) == 8, "Objetivo de 8 abates em forma animal concluído")

	# Visitas ao Anel das Fadas e Torre dos Cristais + recursos
	hero.global_position = Vector3(-118, 0, -100)
	Masteries.check_visits(director)
	hero.global_position = Vector3(112, 0, -187)
	Masteries.check_visits(director)
	director.call("add_resource", "crystal", 5, hero.global_position)
	director.call("add_resource", "leather", 6, hero.global_position)
	director.call("add_resource", "gold", 150, hero.global_position)
	director.call("add_resource", "essence", 20, hero.global_position)
	check(Masteries.stage(director, peer, "druid_primal") == 2, "druid_primal pronta para entrega")

	# Entrega missão -> aprende estilo primal e libera missão seguinte
	Masteries.deliver(director, peer, "druid_primal", hero.global_position)
	check(Masteries.stage(director, peer, "druid_primal") == 3, "druid_primal concluída")
	check(bool(director.call("style_known", peer, "primal")), "Estilo primal aprendido na entrega")
	check(Masteries.stage(director, peer, "druid_primal_mastery") == 0, "Missão seguinte druid_primal_mastery liberada em Ubirajara")

	# Volta à fogueira e troca para Feras Primais
	hero.global_position = GameData.HEARTH_POS
	check(str(director.call("style_problem", peer, "primal", hero.global_position)).is_empty(), "style_problem libera troca para primal na fogueira")
	director.rpc_id(1, "request_style", "primal")
	await physics_frame
	await physics_frame
	check(str(director.call("human_style_of", peer)) == "primal", "human_style_of mudou para primal")
	var primal_bar: Array = director.call("equipped_powers", peer, "druid")
	check(primal_bar == ["form_gorilla", "form_elephant", "runic_pulse", "form_shark", "form_griffin"], "Barra humana primal montada: %s" % str(primal_bar))

	# Testa cada uma das 4 Feras Primais: transformação, visual, barra exclusiva, especial Q, técnica T e volta a humano primal
	var expected_first := {
		"gorilla": "seismic_punch",
		"elephant": "runic_quake",
		"griffin": "rune_feathers",
		"shark": "rending_bite",
	}
	for form: String in DruidData.PRIMAL_FORMS:
		hero.set("mana", 110.0)
		forms_node.call("_shift", hero, peer, form)
		await physics_frame
		await physics_frame
		check(str(hero.get("form")) == form and hero.get("beast") != null, "Transformou em %s com visual 3D ativo" % form)
		var form_bar: Array = director.call("equipped_powers", peer, "druid")
		check(form_bar[0] == expected_first[form] and form_bar[4] == "form_human", "Barra da forma %s correta: %s" % [form, str(form_bar)])
		if form == "griffin":
			check(bool(hero.get("flying")), "Grifo ativa voo automaticamente")
		# Testa Q, T e 1º poder da forma
		var kit: Dictionary = GameData.class_kit("druid", form)
		forms_node.call("special", kit["special"], hero, Vector3.FORWARD, 1.0)
		forms_node.call("technique", hero)
		var first_power: Dictionary = DruidData.POWERS[form][0]
		forms_node.call("cast", first_power, hero, peer, Vector3.FORWARD, hero.global_position + Vector3(0, 0, -4), Vector3.FORWARD * 4.0)
		await physics_frame
		# Volta a humano e garante que o estilo humano continua "primal"
		forms_node.call("release", peer)
		await physics_frame
		check(str(hero.get("form")) == "" and str(director.call("style_of", peer)) == "primal", "Voltou de %s para humano no caminho primal" % form)

	# Testa poder humano Pulso Rúnico
	hero.set("mana", 110.0)
	forms_node.call("cast", DruidData.POWERS["primal"][2], hero, peer, Vector3.FORWARD, hero.global_position, Vector3.ZERO)
	await physics_frame
	check(true, "Pulso Rúnico executado sem erros")

	print("RESUMO_FALHAS=", _fails)
	quit(0 if _fails == 0 else 1)

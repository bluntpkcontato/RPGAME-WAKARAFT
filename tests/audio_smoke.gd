extends SceneTree
## Smoke test do sistema de áudio (SoundManager):
## 1. Buses Music/SFX/Ambience configurados no AudioServer
## 2. Todos os SFX e músicas em SoundManager carregam sem erro
## 3. play_3d cria AudioStreamPlayer3D com atenuação por distância e descarta sons distantes
## 4. Música adaptativa alterna entre "village", "explore" e "combat" com crossfade

const GameData := preload("res://scripts/game/game_data.gd")
const SoundManagerScript := preload("res://scripts/game/sound_manager.gd")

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


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed

	var sm := root.get_node_or_null("SoundManager")
	_check(sm != null, "SoundManager autoload ativo")
	_check(AudioServer.get_bus_index("Music") >= 0, "bus Music criado")
	_check(AudioServer.get_bus_index("MusicDuck") >= 0, "bus MusicDuck criado (ducking não-destrutivo)")
	_check(AudioServer.get_bus_index("SFX") >= 0, "bus SFX criado")
	_check(AudioServer.get_bus_index("Ambience") >= 0, "bus Ambience criado")
	_check(AudioServer.get_bus_index("UI") >= 0, "bus UI criado")
	_check(AudioServer.get_bus_effect_count(AudioServer.get_bus_index("Master")) >= 1, "Limiter ativo no bus Master")
	var game_hud := current_scene.get_node("Interface/GameHud")
	var settings := game_hud.find_child("SettingsPanel", true, false)
	_check(settings != null and settings.get("_audio_sliders").has("Music") and settings.get("_audio_sliders").has("SFX"), "sliders de áudio presentes nas configurações")

	# Valida que todos os arquivos de som existem e carregam
	var missing := 0
	var takes: Dictionary = SoundManagerScript.TAKES
	for key: String in takes:
		for i in int(takes[key]):
			var path: String = SoundManagerScript.SFX_PATH % [key, i + 1]
			if not ResourceLoader.exists(path) or load(path) == null:
				missing += 1
				printerr("  FAIL missing sound: %s" % path)
	# toda chave citada nas tabelas precisa ter arquivo
	var cited: Array[String] = []
	for table: Dictionary in [SoundManagerScript.EFFECTS, SoundManagerScript.POWERS, SoundManagerScript.BASICS]:
		for what: String in table:
			cited.append(str(table[what][0]))
	for table: Dictionary in [SoundManagerScript.ALIASES, SoundManagerScript.SPELLS, SoundManagerScript.EVENTS]:
		for what: String in table:
			cited.append(str(table[what]))
	for item: String in SoundManagerScript.LOOT:
		cited.append("loot_" + str(SoundManagerScript.LOOT[item]))
	for item: String in SoundManagerScript.HARVEST:
		for key: String in SoundManagerScript.HARVEST[item]:
			if not key.is_empty():
				cited.append(key)
	for foe: String in SoundManagerScript.VOICES:
		for what: String in ["idle", "attack", "hurt", "death"]:
			cited.append("mob_%s_%s" % [SoundManagerScript.VOICES[foe][0], what])
	for body: String in SoundManagerScript.FLESH.values():
		cited.append("hit_" + body)
	for key: String in cited:
		if not takes.has(key):
			missing += 1
			printerr("  FAIL chave sem som: %s" % key)
	for foe: String in GameData.ENEMIES:
		if not SoundManagerScript.VOICES.has(foe) and not SoundManagerScript.VOICES.has(GameData.base_kind(foe)):
			missing += 1
			printerr("  FAIL criatura sem voz: %s" % foe)
	for mkey: String in SoundManagerScript.MUSIC_TRACKS:
		var mpath := str(SoundManagerScript.MUSIC_TRACKS[mkey])
		if not ResourceLoader.exists(mpath) or load(mpath) == null:
			missing += 1
			printerr("  FAIL missing music: %s" % mpath)
	_check(missing == 0, "todos os SFX e faixas de música carregam (%d faltando)" % missing)

	var mp_hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	mp_hud.name_input.text = "AudioTeste"
	mp_hud.port_input.text = "47492"
	mp_hud.start_host()
	await _wait(18)
	director.set("autosave", false)
	director.set("running", true)

	var player := current_scene.get_node("Players/1") as Node3D
	sm.call("_update_adaptive_music")
	_check(str(sm.call("current_music")) == "village", "na Vila toca música 'village'")
	director.set("phase", "night")
	sm.call("_update_adaptive_music")
	_check(str(sm.call("current_music")) == "village_evening", "vila à noite usa faixa acolhedora")
	director.set("phase", "day")

	# 3D audio perto vs longe
	await _wait(4)
	for voice: AudioStreamPlayer3D in sm.get("_voices"):
		voice.stop()
	sm.call("play_3d", "swing_light", player.global_position + Vector3(2, 0, 0), 22.0, -3.0)
	_check(int(sm.call("voices_playing")) == 1, "play_3d próximo toca")
	sm.call("play_3d", "hit_flesh", player.global_position + Vector3(200, 0, 0), 22.0, -3.0)
	_check(int(sm.call("voices_playing")) == 1, "play_3d muito distante é ignorado")
	for i in 12:
		sm.call("play_3d", "hit_stone", player.global_position, 22.0)
	_check(int(sm.call("voices_playing")) <= 4, "muitos golpes juntos não viram uma parede de som")

	# Fora da vila -> explore
	player.global_position = GameData.VILLAGE_CENTER + Vector3(90, 0, 0)
	sm.set("_combat_tail", 0.0)
	sm.call("_update_adaptive_music")
	_check(str(sm.call("current_music")) == "explore", "fora da Vila sem combate toca 'explore'")
	director.set("phase", "dusk")
	sm.call("_update_adaptive_music")
	_check(str(sm.call("current_music")) == "explore_dusk", "exploração ao entardecer muda de faixa")
	director.set("phase", "night")
	sm.call("_update_adaptive_music")
	_check(str(sm.call("current_music")) == "explore_night", "exploração noturna muda de faixa")
	director.set("phase", "day")

	# Inimigo aggro perto -> combat
	var enemy: Node3D = null
	for e: Node in get_nodes_in_group("enemies"):
		if e.call("is_alive"):
			enemy = e as Node3D
			break
	if enemy == null:
		director.call("_spawn_creature", "slime", player.global_position + Vector3(5, 0, 0))
		await _wait(4)
		for e: Node in get_nodes_in_group("enemies"):
			if e.call("is_alive"):
				enemy = e as Node3D
				break
	_check(enemy != null, "inimigo presente para testar música de combate")
	if enemy != null:
		enemy.global_position = player.global_position + Vector3(5, 0, 0)
		enemy.set("_target_player", player)
		sm.call("_update_adaptive_music")
		_check(str(sm.call("current_music")) == "combat", "inimigo em combate perto ativa música de tensão 'combat'")

	mp_hud.leave_button.pressed.emit()
	await _wait(6)
	print("AUDIO_SMOKE %s (%d falhas)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)

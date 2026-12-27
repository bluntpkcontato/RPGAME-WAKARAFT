extends Node
## Gerenciador central de áudio (autoload SoundManager):
## - Grafo de buses: Master (com Limiter) <- { MusicDuck <- Music, SFX, Ambience, UI }
## - Efeitos das mecânicas: 32 vozes 3D com prioridade, ouvido no herói, eco nas cavernas
## - Música adaptativa (vila, campo, mar, brejo, neve, cavernas e combate) com crossfade suave + ducking não-destrutivo
## - Fundo de cada lugar (mar, brejo, neve, caverna, mata: soundscape.gd) e persistência de volumes em user://audio_settings.cfg

const GameData = preload("res://scripts/game/game_data.gd")
const Online = preload("res://scripts/multiplayer/online_state.gd")
const CaveMaps = preload("res://scripts/world/cave_maps.gd")
const Footprints = preload("res://scripts/world/footprints.gd")
const GearSounds = preload("res://scripts/game/gear_sounds.gd")
const Soundscape = preload("res://scripts/game/soundscape.gd")
const SETTINGS_PATH := "user://audio_settings.cfg"

const MUSIC_TRACKS := {
	"village": "res://assets/audio/custom/music/village_morning.mp3",
	"village_evening": "res://assets/audio/custom/music/village_evening.mp3",
	"explore": "res://assets/audio/custom/music/wilderness_day.mp3",
	"explore_dusk": "res://assets/audio/custom/music/wilderness_dusk.mp3",
	"explore_night": "res://assets/audio/custom/music/wilderness_night.mp3",
	"combat": "res://assets/audio/music/combat.mp3",
	"dragon": "res://assets/audio/custom/music/dragon.ogg",      # chefes com "music" nos dados
	# originais, feitas em tools/build_music.py
	"sea": "res://assets/audio/custom/music/sea.ogg",
	"sea_night": "res://assets/audio/custom/music/sea_night.ogg",
	"swamp": "res://assets/audio/custom/music/swamp.ogg",
	"snow": "res://assets/audio/custom/music/snow.ogg",
	"cave": "res://assets/audio/custom/music/cave.ogg",
}
## Música de cada lugar (soundscape.gd, region): [de dia, ao entardecer e à noite, volume em dB].
const REGION_MUSIC := {"sea": ["sea", "sea_night", 2.5], "swamp": ["swamp", "swamp", 3.5], "snow": ["snow", "snow", 3.5], "cave": ["cave", "cave", 4.0],
	"crypt": ["explore_night", "explore_night", 2.0]}

## Efeitos: receitas em tools/sfx_recipes.py, arquivos em assets/audio/sfx/<chave>_<n>.ogg.
const TAKES := preload("res://scripts/game/sfx_library.gd").TAKES
const SFX_PATH := "res://assets/audio/sfx/%s_%d.ogg"
## Nomes antigos que o código ainda usa.
const ALIASES := {"sword_swing": "swing_light", "sword_hit": "hit_flesh", "magic_cast": "arcane_cast", "earth_spell": "quake",
	"fire_spell": "fire_burst", "thunder_spell": "thunder_big", "dodge_blink": "blink", "book": "ui_book", "coin": "loot_coin",
	"equip": "ui_equip"}

## Voz de cada criatura: [família, tom]. Os chefes falam mais grosso que os irmãos pequenos.
const VOICES := {
	"slime": ["slime", 1.0], "frost_slime": ["slime", 0.9], "wolf": ["wolf", 1.0], "frost_wolf": ["wolf", 0.92], "boar": ["boar", 1.0],
	"tiger": ["cat", 1.0], "frost_sabertooth": ["cat", 0.88], "goblin": ["goblin", 1.0], "goblin_dark": ["brute", 1.0],
	"hood_raider": ["raider", 1.0], "frost_guard": ["raider", 0.86], "echo_guard": ["raider", 0.76], "frost_commander": ["raider", 0.7], "spider": ["spider", 1.0],
	"cave_queen": ["spider", 0.66], "skeleton_mage": ["undead", 1.0], "cave_lich": ["undead", 0.74], "frost_chaplain": ["undead", 1.1],
	"rift_wraith": ["wraith", 1.0], "zoifly": ["zoifly", 1.0], "mecawolf": ["mech", 1.0], "scorpion_fox": ["scorpion", 1.0],
	"troll": ["troll", 0.9], "cave_troll": ["troll", 1.0], "frost_yeti": ["troll", 0.8], "red_dragon": ["dragon", 0.95],
	"frost_dragon": ["dragon", 1.05], "marsh_toad": ["toad", 1.0], "crystal_golem": ["golem", 1.12], "waystone_sentinel": ["golem", 0.85],
	"frost_walrus": ["walrus", 1.0], "frost_bear": ["bear", 1.0], "frost_owl": ["owl", 1.0], "frost_elemental": ["ice", 1.0],
	"cave_warden": ["ice", 0.78],
}
## Do que o corpo é feito: muda o som de quando ele apanha.
const FLESH := {"slime": "gel", "toad": "gel", "undead": "bone", "mech": "metal", "golem": "stone", "ice": "ice", "raider": "armor"}
## Chegada de cada tiro ou efeito com nome.
const EFFECTS := {
	"spell_hit": ["imp_ice", 0.0], "fire_hit": ["imp_fire", 0.0], "thunder_hit": ["imp_thunder", 0.0], "arrow_hit": ["imp_arrow", 0.0],
	"thorn_hit": ["imp_thorn", 0.0], "spirit_hit": ["imp_spirit", 0.0], "trap_snap": ["trap_snap", 0.0], "smoke": ["smoke", 0.0],
	"frost": ["frozen", -2.0], "shatter": ["ice_spike", 0.0], "rally": ["buff", -3.0], "roots": ["roots", 0.0], "puff": ["poof", 0.0],
	"fire_ring": ["fire_ring", -3.0], "chips_wood": ["imp_thorn", 0.0], "brado": ["shield_up", 0.0], "ranger_mark": ["bow_heavy", 0.0],
	"enemy_death": ["poof", 0.0], "boss_death": ["fire_meteor", 0.0], "sentinel_rupture": ["slam_big", 0.0], "bear": ["mob_bear_idle", 0.0],
	"war_cry": ["warcry", 0.0], "frost_nova": ["ice_burst", 0.0], "bastion": ["shield_up", 0.0],
}
## Poderes: o que toca em cada momento (scripts/game/class_powers.gd). [chave, dB, atraso]
const POWERS := {
	# gelo, aço, luz e arco (power_fx.gd)
	"cast_comet": ["ice_charge", 0.0], "comet": ["ice_burst", 2.0], "cast_beam": ["ice_charge", 0.0], "beam": ["ice_beam", 0.0],
	"cast_barrier": ["ice_charge", -3.0], "barrier": ["ice_wall", -3.0], "cast_wave": ["ice_charge", -3.0], "wave": ["ice_burst", 0.0],
	"cast_spikes": ["ice_charge", -3.0], "spike": ["ice_spike", 0.0], "frozen": ["frozen", -2.0],
	"cast_leap": ["dash", 2.0], "leap": ["quake", 0.0], "whirl": ["whirl", 0.0], "cast_charge": ["dash", 2.0], "bash": ["hit_big", 0.0],
	"warcry": ["warcry", 0.0], "might": ["buff", -4.0], "cast_judgment": ["buff", 0.0], "pillar": ["holy", -5.0], "judgment": ["holy", 0.0],
	"blessed": ["heal", -5.0], "cast_rain": ["bow_heavy", 0.0], "pierce": ["bow_heavy", 1.0], "cast_leapshot": ["dash", 0.0],
	"volley": ["bow_shot", 1.0], "cast_kick": ["dash", 0.0], "kick": ["hit_big", 0.0], "cast_blast": ["fire_charge", -3.0],
	"blast_fly": ["bow_heavy", 0.0],
	# fogo
	"cast_meteor": ["fire_charge", 0.0], "meteor": ["fire_meteor", 0.0], "cast_breath": ["fire_charge", 0.0], "breath": ["fire_breath", 0.0],
	"cast_mantle": ["fire_charge", 0.0], "mantle": ["fire_ring", -2.0], "cast_flamering": ["fire_charge", 0.0], "flamering": ["fire_ring", 1.0],
	"cast_firewall": ["fire_charge", 0.0], "firewall": ["fire_ring", 0.0], "combustion": ["fire_burst", 1.0], "ember_blast": ["fire_burst", -4.0],
	"burning_ground": ["fire_ring", -4.0],
	# raio
	"cast_thunderclap": ["thunder_charge", 0.0], "thunderclap": ["thunder_big", 1.0], "cast_chain": ["thunder_charge", 0.0], "chain": ["zap", 2.0],
	"cast_static": ["thunder_charge", 0.0], "static": ["zap", 0.0], "boltstep": ["thunder_strike", 0.0], "cast_storm": ["thunder_charge", 0.0],
	"storm": ["thunder_big", -5.0], "strike": ["thunder_strike", -1.0], "arc": ["zap", -4.0], "discharge": ["thunder_big", 0.0],
	"static_shock": ["zap", 1.0],
	# duas espadas
	"cast_bladestep": ["dash", 0.0], "cast_bladedance": ["buff", -2.0], "crosscut": ["blade_cross", 1.0], "bladestep": ["blade_cross", 0.0],
	"cyclone": ["whirl", 0.0], "bladethrow": ["blade_throw", 0.0], "dance_cut": ["swing_dual", 3.0], "onslaught": ["blade_cross", 2.0],
	"breath_heal": ["heal", 0.0],
	# druida
	"druid_gather": ["buff", -4.0], "druid_shift": ["shift", 0.0], "druid_mend": ["heal", -2.0], "druid_breath": ["heal", 0.0], "druid_pulse": ["quake", -1.0],
	"druid_rend": ["swing_claw", 2.0], "druid_rush": ["dash", 2.0], "druid_frenzy": ["swing_claw", 1.0], "druid_quake": ["quake", 0.0],
	"druid_roots": ["roots", 0.0], "druid_roar": ["mob_bear_idle", 3.0], "druid_hunt": ["mob_cat_idle", 2.0], "druid_bark": ["roots", -2.0],
	"druid_storm": ["gale", 1.0], "druid_gale": ["gale", 0.0], "druid_talons": ["swing_claw", 2.0], "druid_wind": ["gale", -5.0],
	"druid_jet": ["water_burst", -2.0], "druid_tide": ["water_burst", 1.0], "druid_whirl": ["water_burst", 0.0], "druid_song": ["heal", 0.0],
	"druid_spring": ["dash", 0.0], "druid_land": ["slam_small", 1.0],
	# Feras Primais: "<efeito>_<bicho>" toca no lugar do som comum do efeito
	"druid_rend_gorilla": ["slam_small", 1.0], "druid_frenzy_gorilla": ["slam_small", 0.0], "druid_hunt_gorilla": ["mob_brute_idle", 3.0],
	"druid_boulder": ["swing_heavy", 2.0], "druid_boulder_land": ["quake", 1.0],
	"druid_roar_elephant": ["mob_walrus_idle", 4.0], "druid_rend_shark": ["mob_walrus_attack", 0.0],
	# garruchas (os estampidos saem de gun_fx.gd)
	"cast_deathspin": ["whirl", -2.0],
	# poderes à escolha (extra_fx.gd)
	"cast_shockwave": ["swing_heavy", 1.0], "x_shockwave": ["quake", 0.0], "cast_hook": ["swing_light", 1.0], "x_hook": ["blade_throw", 1.0],
	"cast_hammer": ["buff", -2.0], "x_hammer": ["blade_throw", 0.0], "x_hammer_land": ["quake", 1.0], "x_hallow": ["holy", -2.0],
	"cast_swordrain": ["buff", 0.0], "x_swordfield": ["holy", -4.0], "x_sword": ["holy", -10.0],
	"cast_seekers": ["arcane_cast", 0.0], "x_seekers": ["arcane_cast", 1.0], "cast_vortex": ["arcane_cast", 0.0], "x_vortex": ["gale", 0.0],
	"cast_rune": ["arcane_cast", -2.0], "x_rune": ["trap_set", 0.0], "x_disc": ["blade_throw", 1.0], "cast_cataclysm": ["arcane_cast", 1.0],
	"x_blast_ice": ["ice_burst", -3.0], "x_blast_fire": ["fire_burst", -3.0], "x_blast_thunder": ["thunder_strike", -2.0],
	"x_knives": ["blade_throw", 2.0], "x_net": ["swing_light", 1.0], "x_net_land": ["trap_set", 0.0], "x_flask": ["swing_light", 0.0],
	"x_cloud": ["smoke", 0.0], "x_falcon": ["mob_owl_attack", 1.0], "x_cluster": ["swing_light", 1.0], "x_bomb": ["slam_small", 1.0],
	"cast_thornburst": ["buff", -5.0], "x_thorns": ["roots", 2.0], "cast_swarm": ["leaves", 0.0], "x_swarm": ["mob_zoifly_attack", 0.0],
	"x_strangle": ["roots", 1.0], "cast_moonbeam": ["buff", -3.0], "x_moon": ["holy", -4.0], "cast_stampede": ["mob_bear_idle", 2.0],
	"x_stampede": ["quake", -1.0],
	# necromante (necro_fx.gd e extra_fx.gd)
	"cast_necro_warrior": ["arcane_cast", 0.0], "cast_necro_mage": ["arcane_cast", 0.0],
	"cast_soul_drain": ["arcane_cast", -1.0], "necro_drain": ["ice_beam", -1.0],
	"cast_bone_detonate": ["arcane_cast", 0.0], "necro_detonate": ["quake", 1.0],
	"cast_forgotten_army": ["warcry", 1.0], "necro_army": ["fire_meteor", -1.0], "necro_dot_burst": ["ice_burst", 0.0],
	"necro_plague": ["smoke", 1.0], "necro_epidemic": ["ice_burst", -2.0], "necro_pact": ["heal", 0.0],
	"cast_crypt_hands": ["arcane_cast", -2.0], "x_crypt_hands": ["roots", 1.0],
	"cast_soul_spiral": ["arcane_cast", 0.0], "x_soul_spiral": ["arcane_cast", 1.0],
	"cast_bone_prison": ["arcane_cast", -1.0], "x_bone_prison": ["ice_spike", 1.0],
	"cast_reaper_scythe": ["swing_heavy", 0.0], "x_reaper_scythe": ["blade_throw", 1.0],
	"cast_plague_nova": ["arcane_cast", 0.0], "x_plague_nova": ["smoke", 0.0], "x_plague_burst": ["fire_burst", -1.0],
}
## Golpes básicos com efeito próprio (basic_fx.gd).
const BASICS := {"bash": ["block", 2.0], "crack": ["quake", -4.0], "quake": ["quake", 0.0], "thrust": ["blade_cross", 0.0],
	"vine": ["swing_vine", 0.0], "vine_flip": ["swing_vine", 0.0], "vine_spin": ["whirl", 0.0],
	"rake": ["swing_claw", 0.0], "rake_flip": ["swing_claw", 0.0], "rake_both": ["swing_claw", 3.0], "mend": ["heal", -7.0],
	"pierce": ["swing_light", 1.0], "pierce_big": ["swing_heavy", 1.0], "dervish": ["swing_dual", 1.0],
	"blast_ice": ["ice_burst", -6.0], "blast_fire": ["fire_burst", -6.0], "blast_thunder": ["thunder_strike", -4.0],
	"reap": ["swing_light", 0.0], "reap_flip": ["swing_light", 0.0], "reap_spin": ["whirl", 0.0]}
## Magia dos monstros: palavra no nome do efeito -> som.
const SPELLS := {"meteor": "fire_meteor", "acid": "mob_toad_attack", "venom": "mob_toad_attack", "eye": "zap", "arc": "zap", "fire": "fire_breath", "flame": "fire_ring",
	"frost": "imp_ice", "ice": "ice_spike", "icicle": "ice_spike", "crystal": "ice_spike", "snow": "slam_ice", "spikes": "ice_spike",
	"feathers": "gale", "grave": "roots", "soul": "cast_spirit", "bone": "hit_bone", "rock": "slam_small", "boulder": "slam_big",
	"bomb": "slam_big", "stone": "slam_big", "egg": "mob_toad_attack", "tongue": "mob_toad_attack", "web": "gale", "rift": "zap",
	"sunball": "slam_small", "sunspear": "cast_spirit", "wraps": "gale", "geyser": "slam_big",
	"glass": "hit_bone", "plumes": "gale", "dustdevil": "gale"}
const LOOT := {"gold": "coin", "wood": "wood", "plank": "wood", "stone": "stone", "copper": "metal", "iron": "metal", "brass_gear": "metal",
	"goblin_badge": "metal", "crystal": "gem", "living_ice": "gem", "essence": "gem", "beacon_core": "gem", "energy_condenser": "gem", "marsh_amber": "gem",
	"soul_ember": "gem", "crypt_seal": "metal", "fruit": "food", "mushroom": "food", "honey": "food", "meat": "food", "raw_fish": "food",
	"slime_gel": "food", "slime_core": "gem", "troll_goo": "food"}
const HARVEST := {"wood": ["chop", "tree_fall"], "stone": ["mine", "rock_break"], "copper": ["mine", "rock_break"], "iron": ["mine", "rock_break"],
	"crystal": ["mine_crystal", "rock_break"], "essence": ["", "chest_open"]}
const EVENTS := {"levelup": "level_up", "built": "smith", "craft": "smith", "trade": "ui_buy", "campaign": "ui_quest", "objective": "ui_objective",
	"victory": "ui_victory", "warning": "ui_warning", "error": "ui_error", "boss": "ui_boss", "hearth_out": "ui_boss", "night": "ui_warning"}
## Só o que é grande de verdade abaixa a música por um instante.
const DUCKS := ["slam_big", "quake", "fire_meteor", "fire_burst", "thunder_big", "ice_burst", "holy", "parry", "ui_boss", "ui_victory", "level_up"]
## Quem cede lugar primeiro quando há som demais ao mesmo tempo.
const RANK := {"step_": -14.0, "gear": -13.0, "poof": -8.0, "loot_": -6.0, "swim_": -8.0, "gull_": -10.0, "sea_plip": -12.0, "voice_": 4.0, "parry": 8.0, "hurt": 8.0, "slam_big": 6.0}
const VOICE_COUNT := 32
const CONTEXT_EVERY := 0.4     # segundos entre uma olhada e outra no lugar e no perigo
const LISTEN_BACK := 5.0       # metros entre o herói e o ouvido, na direção da câmera
const NEAR_SIZE := 8.0
const LOUD := 1.0
const UI_LOUD := 5.0

## Sliders perceptuais (0..1) salvos pelo jogador.
var bus_levels := {"Master": 0.80, "Music": 0.42, "SFX": 0.85, "Ambience": 0.45, "UI": 0.75}

var _cache := {}
var _last_pick := {}
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _scape: Node
var _current_track := ""
var _combat_tail := 0.0
var _context_timer := 0.0
var _music_tween: Tween
var _combat_track := "combat"
var _duck_tween: Tween
var _voices: Array[AudioStreamPlayer3D] = []
var _weights: Array[float] = []
var _recent := {}             # chave -> [instante, quantas vezes nesse instante]
var _waiting: Array[String] = []   # arquivos ainda por carregar
var _ear: AudioListener3D
var _hero: Node3D
var _echo: AudioEffectReverb
var _echo_wet := 0.0


func _ready() -> void:
	_setup_buses()
	_load_settings()
	_music_a = AudioStreamPlayer.new()
	_music_a.bus = "Music"
	_music_a.volume_db = -45.0
	add_child(_music_a)
	_music_b = AudioStreamPlayer.new()
	_music_b.bus = "Music"
	_music_b.volume_db = -45.0
	add_child(_music_b)
	_scape = Soundscape.new()
	_scape.name = "Soundscape"
	add_child(_scape)
	for i in VOICE_COUNT:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = "SFX"
		voice.unit_size = NEAR_SIZE
		voice.max_db = 6.0
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(voice)
		_voices.append(voice)
		_weights.append(-99.0)
	_ear = AudioListener3D.new()
	add_child(_ear)
	for key: String in TAKES:
		for i in int(TAKES[key]):
			_waiting.append(SFX_PATH % [key, i + 1])
	get_tree().node_added.connect(_dress_button)
	set_process(true)


func _ensure_bus(bus_name: String, send_to: String) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		AudioServer.add_bus()
		idx = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, send_to)
	return idx


func _setup_buses() -> void:
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0 and AudioServer.get_bus_effect_count(master_idx) == 0:
		var limiter := AudioEffectLimiter.new()
		limiter.ceiling_db = -1.0
		limiter.threshold_db = -3.0
		AudioServer.add_bus_effect(master_idx, limiter)
	_ensure_bus("MusicDuck", "Master")
	_ensure_bus("Music", "MusicDuck")
	_ensure_bus("SFX", "Master")
	_ensure_bus("Ambience", "Master")
	# eco das cavernas: fica desligado na superfície
	var sfx := AudioServer.get_bus_index("SFX")
	if AudioServer.get_bus_effect_count(sfx) == 0:
		_echo = AudioEffectReverb.new()
		_echo.room_size = 0.62
		_echo.damping = 0.55
		_echo.hipass = 0.25
		_echo.wet = 0.0
		AudioServer.add_bus_effect(sfx, _echo)
		AudioServer.set_bus_effect_enabled(sfx, 0, false)
		# muita coisa ao mesmo tempo: segura o grave e o pico antes de estourar
		var shelf := AudioEffectLowShelfFilter.new()
		shelf.cutoff_hz = 130.0
		shelf.gain = 0.7
		AudioServer.add_bus_effect(sfx, shelf)
		var glue := AudioEffectCompressor.new()
		glue.threshold = -9.0
		glue.ratio = 2.6
		glue.attack_us = 3000.0
		glue.release_ms = 140.0
		AudioServer.add_bus_effect(sfx, glue)
	_ensure_bus("UI", "Master")
	for bus_name: String in bus_levels:
		set_bus_volume(bus_name, float(bus_levels[bus_name]), false)


## Mapeia slider 0..1 para ganho perceptual (quadrático -> dB) com mudo real em 0.
func set_bus_volume(bus_name: String, slider_0_to_1: float, persist := true) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var g := clampf(slider_0_to_1, 0.0, 1.0)
	bus_levels[bus_name] = g
	AudioServer.set_bus_mute(idx, g <= 0.001)
	if g > 0.001:
		var offset := -12.0 if bus_name == "Music" else (-10.0 if bus_name == "Ambience" else -2.0)
		AudioServer.set_bus_volume_db(idx, linear_to_db(g * g) + offset)
	if persist:
		_save_settings()


func get_bus_volume(bus_name: String) -> float:
	return float(bus_levels.get(bus_name, 0.8))


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	for bus_name: String in bus_levels:
		cfg.set_value("audio", bus_name, float(bus_levels[bus_name]))
	cfg.save(SETTINGS_PATH)


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	for bus_name: String in bus_levels:
		if cfg.has_section_key("audio", bus_name):
			set_bus_volume(bus_name, float(cfg.get_value("audio", bus_name)), false)


## Abaixa levemente a música via MusicDuck (nunca sobrescreve o slider do jogador).
func duck_music(drop_db := -5.0, hold := 0.45) -> void:
	var idx := AudioServer.get_bus_index("MusicDuck")
	if idx < 0:
		return
	if _duck_tween != null and _duck_tween.is_valid():
		_duck_tween.kill()
	var from := minf(AudioServer.get_bus_volume_db(idx), drop_db)
	AudioServer.set_bus_volume_db(idx, from)
	_duck_tween = create_tween()
	_duck_tween.tween_interval(hold * 0.3)
	_duck_tween.tween_method(func(v: float) -> void: AudioServer.set_bus_volume_db(idx, v), from, 0.0, hold)


func _load_stream(path: String) -> AudioStream:
	if _cache.has(path):
		return _cache[path] as AudioStream
	if not ResourceLoader.exists(path):
		return null
	var stream := load(path) as AudioStream
	if stream != null:
		_cache[path] = stream
	return stream


## Escolhe uma versão ao acaso, sem repetir a que acabou de tocar.
func _pick_stream(key: String) -> AudioStream:
	var count := int(TAKES.get(key, 0))
	if count == 0:
		return null
	var pick := randi() % count
	if count > 1 and pick == int(_last_pick.get(key, -1)):
		pick = (pick + 1 + randi() % (count - 1)) % count
	_last_pick[key] = pick
	return _load_stream(SFX_PATH % [key, pick + 1])


## Vários golpes no mesmo instante viram um som mais cheio, não uma parede: do segundo
## em diante cada um sai mais baixo e do quarto em diante não sai. Devolve o desconto em dB.
func _crowding(key: String) -> float:
	var now := Time.get_ticks_msec()
	var last: Array = _recent.get(key, [-1000, 0])
	var times := int(last[1]) + 1 if now - int(last[0]) < 70 else 0
	_recent[key] = [now if times == 0 else last[0], times]
	return -99.0 if times > 2 else -4.0 * times


func _flat(key: String, bus: String, db: float, jitter: float) -> void:
	key = str(ALIASES.get(key, key))
	var crowd := _crowding(key)
	var stream := _pick_stream(key) if crowd > -90.0 and not Online.serving else null
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = bus
	p.volume_db = db + crowd
	p.pitch_scale = randf_range(1.0 - jitter, 1.0 + jitter)
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	if key in DUCKS:
		duck_music(-4.5, 0.6)


func play_ui(key: String, db := 0.0) -> void:
	_flat(key, "UI", db + UI_LOUD, 0.02)


func play_2d(key: String, db := 0.0, pitch_jitter := 0.05) -> void:
	_flat(key, "SFX", db + LOUD + 3.0, pitch_jitter)


## Som no mundo. O volume de cada chave já vem certo do arquivo: `db` é só ajuste fino.
func play_3d(key: String, world_pos: Vector3, max_dist := 28.0, db := 0.0, pitch_jitter := 0.05, pitch := 1.0) -> void:
	if Online.serving or not world_pos.is_finite():
		return
	key = str(ALIASES.get(key, key))
	var far := _ear_position().distance_to(world_pos)
	if far > max_dist + LISTEN_BACK + 6.0:
		return
	var crowd := _crowding(key)
	if crowd < -90.0:
		return
	var weight := db - maxf(far - LISTEN_BACK, 0.0) * 0.6
	for prefix: String in RANK:
		if key.begins_with(prefix):
			weight += float(RANK[prefix])
	var slot := _free_voice(weight)
	if slot < 0:
		return
	var stream := _pick_stream(key)
	if stream == null:
		return
	var p := _voices[slot]
	_weights[slot] = weight
	p.stop()
	p.stream = stream
	p.volume_db = db + LOUD + crowd + randf_range(-1.0, 0.5)
	p.max_distance = maxf(max_dist + 22.0, 44.0)
	p.pitch_scale = maxf(pitch * randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter), 0.1)
	p.global_position = world_pos
	p.play()
	if key in DUCKS and far < 22.0:
		duck_music(-4.5, 0.6)


## Voz livre; sem nenhuma, a menos importante cede o lugar se valer menos que esta.
func _free_voice(weight: float) -> int:
	var worst := -1
	var least := weight
	for i in _voices.size():
		if not _voices[i].playing:
			return i
		if _weights[i] < least:
			least = _weights[i]
			worst = i
	return worst


func voices_playing() -> int:
	var count := 0
	for voice in _voices:
		count += int(voice.playing)
	return count


func _later(seconds: float, what: Callable) -> void:
	if seconds <= 0.02:
		what.call()
	elif not Online.serving:
		get_tree().create_timer(seconds).timeout.connect(what)


func _entry(table: Dictionary, what: String, at: Vector3, dist := 28.0) -> void:
	if table.has(what):
		play_3d(str(table[what][0]), at, dist, float(table[what][1]))


# --- O que o jogo conta que aconteceu --------------------------------------------------

func power(what: String, at: Vector3, form := "") -> void:
	var own := "%s_%s" % [what, form]
	_entry(POWERS, own if POWERS.has(own) else what, at, 30.0)


## Efeito com nome. "snd_<chave>" toca a chave direto: serve ao servidor para pedir um som.
func effect(kind: String, at: Vector3) -> void:
	if kind.begins_with("snd_"):
		play_3d(kind.trim_prefix("snd_"), at, 28.0)
	else:
		_entry(EFFECTS, kind, at)


func basic(what: String, at: Vector3) -> void:
	_entry(BASICS, what, at, 24.0)


## Golpe que acertou: o som é do que bateu e do corpo de quem levou.
func hit(kind: String, enemy_kind: String, at: Vector3, big: bool) -> void:
	if kind in ["chop", "mine"]:
		play_3d(kind, at, 22.0)
		return
	if EFFECTS.has(kind):
		effect(kind, at)
	var family := str((VOICES.get(enemy_kind, ["", 1.0]) as Array)[0])
	play_3d("hit_" + str(FLESH.get(family, "flesh")), at, 26.0, -7.0 if EFFECTS.has(kind) else 0.0)
	if big:
		play_3d("hit_big", at, 28.0)


## what: "idle" (percebeu alguém), "attack", "hurt" ou "death".
func creature(enemy_kind: String, what: String, at: Vector3, db := 0.0) -> void:
	var voice: Array = VOICES.get(enemy_kind, VOICES.get(GameData.base_kind(enemy_kind), ["brute", 1.0]))
	var boss := bool(GameData.ENEMIES.get(enemy_kind, {}).get("boss", false))
	play_3d("mob_%s_%s" % [voice[0], what], at, 40.0 if boss else 28.0, db + (4.0 if boss and what != "hurt" else 0.0), 0.06, float(voice[1]))


## Golpe de monstro que chega. cold = bichos de gelo.
func creature_blow(enemy_kind: String, shape: String, big: bool, cold: bool, at: Vector3) -> void:
	if big:
		play_3d("slam_ice" if cold and shape != "circle" else "slam_big", at, 36.0)
		if cold:
			play_3d("ice_burst", at, 32.0, -7.0)
	elif shape in ["circle", "line"]:
		play_3d("slam_ice" if cold else "slam_small", at, 26.0)
	elif str((VOICES.get(enemy_kind, ["", 1.0]) as Array)[0]) in ["raider", "goblin", "brute", "troll", "golem", "ice"]:
		play_3d("swing_heavy", at, 26.0)
	else:
		play_3d("swing_claw", at, 24.0)
		play_3d("bite", at, 22.0, -3.0)


func creature_spell(fx: String, at: Vector3) -> void:
	for word: String in SPELLS:
		if word in fx:
			play_3d(str(SPELLS[word]), at, 30.0)
			return
	play_3d("arcane_cast", at, 28.0)


## Golpe básico no ar. O sopro termina quando o golpe acerta (wait = segundos até o contato).
func swing(player: Node3D, action: String, blow: Dictionary, tempo: float) -> void:
	var fx := str(blow.get("fx", ""))
	if BASICS.has(fx) and fx not in ["crack", "quake"]:
		return      # basic_fx.gd avisa na hora certa
	var style := str(player.get("style"))
	var big := bool(blow.get("big", false)) or float(blow.get("time", 0.0)) >= 0.45
	var key := "swing_light"
	var early := 0.07
	match action:
		"attack":
			key = "swing_heavy" if big else ("swing_dual" if style == "dual" else "swing_light")
		"shoot":
			key = "bow_heavy" if bool(blow.get("big", false)) else "bow_shot"
			early = 0.0
		"cast":
			if str(player.get("class_id")) == "necromancer":
				key = "arcane_cast"
			else:
				key = "cast_%s" % ({"fire": "fire", "thunder": "thunder", "ice": "ice"}.get(style, "nature" if str(player.get("class_id")) == "druid" else "ice"))
			if str(player.get("class_id")) == "guardian":      # lâmina arremessada, não magia
				key = "swing_dual" if style == "dual" else "swing_heavy" if big else "swing_light"
			early = 0.03
	_later(maxf(float(blow.get("contact", 0.0)) / maxf(tempo, 0.1) - early, 0.0),
		_swing_now.bind(player.get_instance_id(), key, big and action == "attack"))


func _swing_now(who: int, key: String, big: bool) -> void:
	var player := instance_from_id(who) as Node3D      # pode ter saído do jogo nesse meio tempo
	if player == null or not player.is_inside_tree() or bool(player.get("downed")):
		return
	play_3d(key, player.global_position + Vector3(0, 1, 0), 24.0)
	gear(player, "gearmove", 0.0 if big else -3.0)
	if big and randf() < 0.4:
		voice(player, "effort")


## Voz do herói: "hurt" ou "effort". De bicho, o Druida usa a do bicho.
func voice(player: Node3D, what: String) -> void:
	var form := str(player.get("form"))
	var at := player.global_position + Vector3(0, 1.5, 0)
	if form in ["tiger", "bear", "eagle", "dolphin", "gorilla", "elephant", "griffin", "shark"]:
		if form not in ["dolphin", "shark"]:
			var kind := str({"tiger": "cat", "bear": "bear", "eagle": "owl", "gorilla": "brute", "elephant": "walrus", "griffin": "owl"}[form])
			play_3d("mob_%s_%s" % [kind, "hurt" if what == "hurt" else "attack"], at, 22.0, -2.0)
		return
	play_3d("voice_%s_%s" % ["f" if bool(player.call("sounds_feminine")) else "m", what], at, 22.0)


func loot(item: String, at: Vector3) -> void:
	play_3d("loot_" + str(LOOT.get(item, "soft")), at, 18.0)


## Machadada, picaretada ou colheita; `done` = o recurso acabou neste golpe.
func harvest(resource: String, at: Vector3, done: bool) -> void:
	var pair: Array = HARVEST.get(resource, ["pick_plant", ""])
	if not str(pair[0]).is_empty():
		play_3d(str(pair[0]), at, 24.0)
	if done and not str(pair[1]).is_empty():
		play_3d(str(pair[1]), at, 30.0)


func event(kind: String, text: String) -> void:
	if "Fogueira acesa" in text:
		play_ui("fire_light")
	elif "encantada" in text:
		play_ui("enchant")
	elif "Personagem salvo" in text:
		play_ui("ui_objective", -4.0)
	elif EVENTS.has(kind):
		play_ui(str(EVENTS[kind]))


## Um pé tocou o chão. size = altura do corpo em metros.
func step(at: Vector3, size: float, db := 0.0) -> void:
	if _ear_position().distance_to(at) > 19.0:
		return
	var key := "step_stone"
	var water := WorldTerrain.water_surface_at(at)
	if CaveMaps.is_underground(at):
		key = "step_stone"
	elif not is_nan(water) and water > at.y + 0.02:
		key = "step_water"
	elif at.y - WorldTerrain.height_at(at.x, at.z) > 0.22:
		key = "step_wood"      # ponte, cais, casa
	else:
		var ground: String = Footprints.surface_at(at, get_tree())
		if not ground.is_empty():
			key = "step_" + ground
	play_3d(key, at, 14.0, db + (3.0 if size > 1.9 else 0.0), 0.07, clampf(1.75 / maxf(size, 0.6), 0.62, 1.25))
	if size > 2.3:
		play_3d("step_heavy", at, 24.0)


## A roupa de quem se mexe (gear_sounds.gd): "gear" a cada passo, "gearmove" com o corpo todo.
func gear(body: Node3D, move := "gear", db := 0.0) -> void:
	if body == null or Online.serving or _ear_position().distance_to(body.global_position) > 19.0:
		return
	var made := GearSounds.material(body)
	if not made.is_empty():
		play_3d("%s_%s" % [move, made], body.global_position + Vector3(0, 1.0, 0), 14.0, db, 0.06)


# --- Ouvido, eco e interface -------------------------------------------------------------

func _ear_position() -> Vector3:
	if _ear != null and is_instance_valid(_hero):
		return _ear.global_position
	var camera := get_viewport().get_camera_3d()
	return camera.global_position if camera != null else Vector3.ZERO


## O ouvido fica perto do herói e virado como a câmera: esquerda na tela é esquerda no som,
## e longe do herói soa longe.
func _place_ear() -> void:
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(_hero) or not _hero.is_inside_tree() or camera == null:
		_hero = null
		if _ear.is_current():
			_ear.clear_current()
		return
	var chest := _hero.global_position + Vector3(0, 1, 0)
	_ear.global_transform = Transform3D(camera.global_basis.orthonormalized(), chest + (camera.global_position - chest).normalized() * LISTEN_BACK)
	if not _ear.is_current():
		_ear.make_current()


func _find_hero() -> void:
	_hero = null
	for player: Node in get_tree().get_nodes_in_group("players"):
		if player.is_multiplayer_authority():
			_hero = player as Node3D
	var wet := 0.2 if _hero != null and CaveMaps.is_underground(_hero.global_position) else 0.0
	if _echo != null and not is_equal_approx(wet, _echo_wet):
		_echo_wet = wet
		_echo.wet = wet
		AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index("SFX"), 0, wet > 0.0)


## Todo botão do jogo clica sozinho, em qualquer tela.
func _dress_button(node: Node) -> void:
	if node is BaseButton and not node.has_meta("quiet"):
		var button := node as BaseButton
		button.pressed.connect(play_ui.bind("ui_click"))
		button.mouse_entered.connect(func() -> void:
			if not button.disabled:
				play_ui("ui_hover"))


func current_music() -> String:
	return _current_track


func crossfade_to(track_id: String, secs := 1.8, target_db := 0.0) -> void:
	if _current_track == track_id and _music_a.playing:
		return
	var path := str(MUSIC_TRACKS.get(track_id, ""))
	if path.is_empty():
		return
	var stream := _load_stream(path)
	if stream == null:
		return
	if "loop" in stream:
		stream.set("loop", true)
	_current_track = track_id
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_b.stream = stream
	_music_b.volume_db = -45.0
	_music_b.play()
	_music_tween = create_tween().set_parallel(true)
	if _music_a.playing:
		_music_tween.tween_property(_music_a, "volume_db", -45.0, secs).set_trans(Tween.TRANS_SINE)
	_music_tween.tween_property(_music_b, "volume_db", target_db, secs).set_trans(Tween.TRANS_SINE)
	var old_a := _music_a
	_music_tween.chain().tween_callback(func() -> void:
		if is_instance_valid(old_a):
			old_a.stop()
	)
	var tmp := _music_a
	_music_a = _music_b
	_music_b = tmp


func _process(delta: float) -> void:
	if Online.serving:
		return
	# carrega aos poucos, para nenhum som travar o jogo na primeira vez que toca
	for i in mini(2, _waiting.size()):
		_load_stream(_waiting.pop_back())
	_place_ear()
	if _combat_tail > 0.0:
		_combat_tail = maxf(_combat_tail - delta, 0.0)
	_context_timer -= delta
	if _context_timer > 0.0:
		return
	_context_timer = CONTEXT_EVERY
	_find_hero()
	_update_adaptive_music()


func _update_adaptive_music() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var director := tree.get_first_node_in_group("director")
	if director == null or not bool(director.call("is_running")):
		_scape.call("quiet")
		crossfade_to("village", 2.0, -4.0)
		return
	var local_player: Node3D = null
	for p: Node in tree.get_nodes_in_group("players"):
		if p.is_multiplayer_authority():
			local_player = p as Node3D
			break
	if local_player == null:
		_scape.call("quiet")
		crossfade_to("village", 2.0, -4.0)
		return

	var pos := local_player.global_position
	var phase := str(director.get("phase"))
	var region := str(_scape.call("region", pos))
	_scape.call("set_place", pos, phase, bool(local_player.get("swimming")))
	_scape.call("distant_life", CONTEXT_EVERY, pos, phase, self)
	var in_combat := false
	for enemy: Node in tree.get_nodes_in_group("enemies"):
		var e := enemy as Node3D
		if e == null or not e.call("is_alive"):
			continue
		var dist := e.global_position.distance_to(pos)
		var edata: Variant = e.get("data")
		var is_boss := bool((edata as Dictionary).get("boss", false)) if edata is Dictionary else false
		var has_target := e.get("_target_player") != null
		if is_boss and str(e.get("state")) in ["takeoff", "fly", "land"]:
			continue      # só está passeando lá em cima
		if (is_boss and dist <= 26.0) or (has_target and dist <= 17.0):
			in_combat = true
			_combat_track = str((edata as Dictionary).get("music", "combat")) if is_boss else "combat"
			if is_boss:
				break      # o chefe manda na música
	if in_combat:
		_combat_tail = 5.5
	if _combat_tail > 0.0:
		crossfade_to(_combat_track, 1.2, -1.5)
		return
	var dist_village := Vector2(pos.x - GameData.VILLAGE_CENTER.x, pos.z - GameData.VILLAGE_CENTER.z).length()
	if REGION_MUSIC.has(region):
		crossfade_to(str(REGION_MUSIC[region][1 if phase in ["dusk", "night"] else 0]), 2.8, float(REGION_MUSIC[region][2]))
	elif dist_village <= 34.0:
		crossfade_to("village_evening" if phase in ["dusk", "night"] else "village", 2.2, -1.0)
	else:
		var track := "explore_night" if phase == "night" else ("explore_dusk" if phase == "dusk" else "explore")
		crossfade_to(track, 2.2, 0.0)

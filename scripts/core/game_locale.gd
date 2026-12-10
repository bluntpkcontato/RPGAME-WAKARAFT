extends Node
## Autoload "GameLocale": the one global language switch of the game.
## Stored in user://settings.cfg. Changing it re-translates every open screen.

signal language_changed(lang: String)

const SETTINGS_PATH := "user://settings.cfg"
const PairTranslation = preload("res://scripts/core/pair_translation.gd")
const LANGUAGES := {"pt": "pt_BR", "en": "en"}

var language := "pt"
var _translation: PairTranslation


func _enter_tree() -> void:
	_translation = PairTranslation.new()
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		language = str(cfg.get_value("ui", "language", "pt"))
	elif not OS.get_locale_language().begins_with("pt"):
		language = "en"
	if not LANGUAGES.has(language):
		language = "pt"
	_apply()


func _exit_tree() -> void:
	# TranslationServer outlives the scene tree. Release its scripted translation
	# while GDScript is still running, before the engine tears down the language.
	TranslationServer.remove_translation(_translation)
	_translation = null


func set_language(lang: String) -> void:
	if not LANGUAGES.has(lang) or lang == language:
		return
	language = lang
	_apply()
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("ui", "language", language)
	cfg.save(SETTINGS_PATH)
	language_changed.emit(language)


## For text drawn by hand (draw_string) that does not go through Control.tr.
func text(pair: String) -> String:
	return PairTranslation.pick(pair, _translation.side)


func _apply() -> void:
	TranslationServer.remove_translation(_translation)
	_translation.side = 0 if language == "pt" else 1
	_translation.locale = LANGUAGES[language]
	TranslationServer.add_translation(_translation)
	TranslationServer.set_locale(LANGUAGES[language])

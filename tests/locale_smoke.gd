extends SceneTree
## Also check the process exit code: the former translation shutdown crash
## occurred AFTER all assertions and quit(0), during engine teardown.

const Pair = preload("res://scripts/core/pair_translation.gd")
var failures := 0


func _initialize() -> void:
	await process_frame
	if run_checks() != true:
		failures += 1
	print("LOCALE ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)


func check(ok: bool, label: String) -> void:
	print("  OK  " if ok else "  FAIL  ", label)
	if not ok:
		failures += 1


func run_checks() -> bool:
	var locale := root.get_node("GameLocale")
	var original_language: String = locale.get("language")
	var label := Label.new()
	label.text = "Esquivar / Dodge"
	root.add_child(label)
	# Apply in memory so the test never overwrites the user's settings.cfg.
	for language: String in ["pt", "en", "pt", "en"]:
		locale.set("language", language)
		locale.call("_apply")
		var expected := "Esquivar" if language == "pt" else "Dodge"
		check(str(TranslationServer.translate(label.text)) == expected, "TranslationServer switches to " + language)
		check(label.tr(label.text) == expected and locale.call("text", label.text) == expected, "UI and manually drawn text agree in " + language)
	check(Pair.pick("Vida / Health\nMadeira / Wood", 1) == "Health\nWood", "Multiline labels preserve their translations")
	check(Pair.pick("Goblin", 0) == "Goblin", "Unpaired names remain unchanged")
	root.remove_child(locale)
	check(locale.get("_translation") == null, "Leaving the tree releases the translation reference")
	check(str(TranslationServer.translate(label.text)) == label.text, "TranslationServer no longer retains the scripted translator")
	root.add_child(locale)
	locale.set("language", original_language)
	locale.call("_apply")
	check(str(TranslationServer.translate(label.text)) == ("Esquivar" if original_language == "pt" else "Dodge"), "Re-entering the tree registers a working translator")
	label.queue_free()
	return true

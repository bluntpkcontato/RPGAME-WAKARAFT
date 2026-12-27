extends SceneTree
const A = preload("res://scripts/player/hero_appearance.gd")
func _initialize() -> void:
	var fails := 0
	for pair in [["look", 9], ["hair", 23]]:
		var n := A.creator_options(pair[0]).size()
		print("PASS " if n == pair[1] else "FAIL ", "%s: %d opções" % [pair[0], n])
		if n != pair[1]: fails += 1
	var tab: Array = A.TABS[0]["fields"]
	print("PASS " if "look" in tab else "FAIL ", "aba Rosto tem 'look'")
	var norm := A.normalize({"look": "lagrima", "hair": "espetado"})
	var ok: bool = norm["look"] == "lagrima" and norm["hair"] == "espetado"
	print("PASS " if ok else "FAIL ", "normalize aceita os ids novos")
	print("PASS " if A.normalize({"look": "xx"})["look"] == "padrao" else "FAIL ", "salvo antigo/ inválido cai em padrão")
	quit(0 if ok and fails == 0 else 1)

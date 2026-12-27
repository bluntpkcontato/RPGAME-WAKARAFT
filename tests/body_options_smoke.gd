extends SceneTree
## Orelhas, narizes e corpo feminino: normalização, formas presentes e roupa moldada.
const A = preload("res://scripts/player/hero_appearance.gd")
const Visual = preload("res://scripts/player/created_hero_visual.gd")
const Sculpt = preload("res://scripts/player/body_sculpt.gd")
var _fails := 0


func _check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	if not ok:
		_fails += 1


func _value(mi: MeshInstance3D, shape: String) -> float:
	for i in mi.mesh.get_blend_shape_count():
		if str(mi.mesh.get_blend_shape_name(i)) == shape:
			return mi.get_blend_shape_value(i)
	return -1.0


func _initialize() -> void:
	var old := A.normalize({"body_type": "masculino", "hair": "medio"})
	_check(old["nose"] == "normal" and old["ears"] == "normal", "personagem salvo antes continua igual")
	var picked := A.normalize(JSON.parse_string(JSON.stringify({"top": "nenhuma", "nose": "narigao", "ears": "elfica", "body_type": "feminino", "bust": 0.7})))
	_check(picked["nose"] == "narigao" and picked["ears"] == "elfica" and is_equal_approx(picked["bust"], 0.7), "escolhas sobrevivem ao salvamento e à rede")
	var hero := Visual.new()
	root.add_child(hero)
	await process_frame
	var body := hero.model.find_child("Body", true, false) as MeshInstance3D
	for shape: String in Sculpt.FEM + Sculpt.NOSES + Sculpt.EARS:
		_check(_value(body, shape) >= 0.0, "corpo tem a forma " + shape)
	hero.apply_appearance(A.defaults())
	_check(not hero._parts["top__faixa"].visible and _value(body, "fem_frame") == 0.0, "masculino: sem faixa e sem forma feminina")
	hero.apply_appearance(picked)
	_check(hero._parts["top__faixa"].visible, "feminino sem camisa usa a faixa")
	_check(_value(body, "ear_elfa_longa") == 1.0 and _value(body, "nose_narigao") == 1.0, "orelha e nariz aplicados")
	for set_id: String in A.CHOICES["top"]:
		if set_id == "nenhuma":
			continue
		var app := picked.duplicate()
		for field: String in ["top", "bottom", "gloves", "feet"]:
			if A.CHOICES[field].has(set_id):
				app[field] = set_id
		hero.apply_appearance(app)
		var ok: bool = not hero._parts["top__faixa"].visible
		for part: String in hero._parts:
			var mi: MeshInstance3D = hero._parts[part]
			if mi.visible and part.get_slice("__", 0) in ["top", "bottom", "gloves", "feet"]:
				ok = ok and _value(mi, "fem_frame") == 1.0
		_check(ok, "set %s moldado ao corpo feminino" % set_id)
	hero.apply_appearance(A.normalize({"top": "ferro", "gloves": "ferro"}))
	var plain := true
	for part: String in hero._parts:
		if hero._parts[part].visible and part in ["top__ferro", "gloves__ferro"]:
			plain = plain and _value(hero._parts[part], "fem_frame") <= 0.0
	_check(plain, "voltar ao masculino devolve a roupa original")
	picked["helm"] = "ferro"
	hero.apply_appearance(picked)
	_check(_value(body, "ear_elfa_longa") == 0.0, "orelha longa não atravessa o elmo")
	print("FALHAS: ", _fails)
	quit(mini(_fails, 1))

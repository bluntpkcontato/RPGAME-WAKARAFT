extends SceneTree
## Sets de classe: dados completos (missão, ícone, modelo, som) e o balanço dos enfeites soltos.
##   godot --headless --path . --fixed-fps 60 --script res://tests/class_sets_smoke.gd

const Data = preload("res://scripts/game/game_data.gd")
const M = preload("res://scripts/game/masteries.gd")
const Look = preload("res://scripts/player/hero_appearance.gd")
const Hero = preload("res://scripts/player/created_hero_visual.gd")
const GearSounds = preload("res://scripts/game/gear_sounds.gd")
const Library = preload("res://scripts/game/sfx_library.gd")
const FREE := ["astral", "fenix", "falcao", "serpe", "lunar", "urso", "aguia", "golfinho", "jade_lendario", "onix_lendario", "mare_lendaria", "medico_cobre", "lobo_boreal", "oraculo_violeta", "oni_rubro", "escafandro"]
const Quests = preload("res://scripts/game/quests.gd")
const LEGENDS := ["jade_lendario", "mare_lendaria", "onix_lendario"]
## Com máscara: do nível 16 ao 20, acima dos sets de classe e abaixo das relíquias.
const MASKS := ["medico_cobre", "lobo_boreal", "oraculo_violeta", "oni_rubro", "colosso_magma"]

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(value: bool, label: String) -> void:
	if not value:
		_failures += 1
	print("  ", "ok   " if value else "FALHA ", label)


func _run() -> void:
	create_timer(110).timeout.connect(func() -> void: quit(2))
	var count := {}
	for set_id: String in Data.SETS:
		var info: Dictionary = Data.SETS[set_id]
		if not info.has("class"):
			continue
		count[info["class"]] = int(count.get(info["class"], 0)) + 1
		var bad: Array = []
		for slot: String in Data.ARMOR_FIELDS:
			var pieces: Array = Data.slot_items(slot).filter(func(i: String) -> bool: return Data.RECIPES[i].get("set", "") == set_id)
			if pieces.size() != 1:
				bad.append("%s: %d peças" % [slot, pieces.size()])
				continue
			var piece: String = pieces[0]
			var givers: Array = M.QUESTS.keys().filter(func(q: String) -> bool: return piece in M.QUESTS[q].get("gear_reward", []))
			if givers.size() != 1 or M.class_of(givers[0]) != info["class"]:
				bad.append(piece + ": sem uma missão da classe " + str(givers))
			if not Look.CHOICES[Data.ARMOR_FIELDS[slot]].has(info["look"]):
				bad.append(piece + ": sem modelo")
			if not ResourceLoader.exists("res://assets/ui/icons/%s.png" % piece):
				bad.append(piece + ": sem ícone")
		if not GearSounds.MATERIAL.has(info["look"]):
			bad.append("sem som")
		_expect(bad.is_empty(), "%s completo %s" % [set_id, bad])
	print("  por classe: ", count)
	_legends()
	for set_id: String in Data.SETS:
		_expect(GearSounds.MATERIAL.has(Data.SETS[set_id]["look"]), "set %s faz barulho" % set_id)
	for kind: String in GearSounds.MATERIAL.values():
		for key: String in ["gear_" + kind, "gearmove_" + kind]:
			for take in int(Library.TAKES.get(key, 0)):
				if not ResourceLoader.exists("res://assets/audio/sfx/%s_%d.ogg" % [key, take + 1]):
					_expect(false, "arquivo de som " + key)
			if not Library.TAKES.has(key):
				_expect(false, "som " + key)
	for set_id: String in FREE:
		await _swing(set_id)
	print("CLASS SETS ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


## Lendários: cinco peças, qualquer classe, uma missão do Rei Baltar cada, e nada mais forte antes deles.
func _legends() -> void:
	for set_id: String in LEGENDS + MASKS:
		var relic := set_id in LEGENDS
		var info: Dictionary = Data.SETS[set_id]
		var bad: Array = []
		for slot: String in Data.ARMOR_FIELDS:
			var pieces: Array = Data.slot_items(slot).filter(func(i: String) -> bool: return Data.RECIPES[i].get("set", "") == set_id)
			if pieces.size() != 1:
				bad.append("%s: %d peças" % [slot, pieces.size()])
				continue
			var piece: String = pieces[0]
			var givers: Array = Quests.SIDE_QUESTS.keys().filter(func(q: String) -> bool: return piece in Quests.SIDE_QUESTS[q].get("gear_reward", []))
			if givers.size() != 1 or int(Quests.SIDE_QUESTS[givers[0]].get("level", 0)) < (22 if relic else 16):
				bad.append(piece + ": sem uma missão avançada " + str(givers))
			elif int(Data.RECIPES[piece]["level"]) != int(Quests.SIDE_QUESTS[givers[0]]["level"]):
				bad.append(piece + ": nível da peça diferente da missão")
			for other: String in Data.slot_items(slot):
				var group: Array = LEGENDS if relic else LEGENDS + MASKS
				var gain := float(Data.RECIPES[piece]["health_bonus"]) - float(Data.RECIPES[other].get("health_bonus", 0.0))
				if Data.RECIPES[other].get("set", "") not in group and (gain < 0.0 or relic and gain == 0.0):
					bad.append(piece + ": perde para " + other)
			for class_id: String in ["guardian", "arcanist", "ranger", "druid"]:
				if not Data.weapon_usable(piece, class_id):
					bad.append(piece + ": não serve em " + class_id)
			if not Look.CHOICES[Data.ARMOR_FIELDS[slot]].has(info["look"]):
				bad.append(piece + ": sem modelo")
			if not ResourceLoader.exists("res://assets/ui/icons/%s.png" % piece):
				bad.append(piece + ": sem ícone")
		_expect(bad.is_empty(), "%s completo %s" % [set_id, bad])


## Parado assenta; correndo verga, sem passar do limite; ao parar volta.
func _swing(set_id: String) -> void:
	var who: Node3D = Hero.new()
	root.add_child(who)
	who.set("in_world", false)
	who.set_class_gear_enabled(false)
	var app := Look.defaults()
	for field: String in ["helm", "top", "bottom", "gloves", "feet"]:
		app[field] = set_id
	who.apply_appearance(app)
	who.anim.play("Idle")
	var sk: Skeleton3D = who.model.find_children("*", "Skeleton3D", true, false)[0]
	var sim := sk.get_node_or_null("PanoSolto")
	var loose: Array = sim.get("_loose") if sim != null else []
	_expect(not loose.is_empty(), "%s: %d enfeites soltos" % [set_id, loose.size()])
	if loose.is_empty():
		who.queue_free()
		return
	# só dentro deste sinal o esqueleto está como aparece na tela (postura, cabeça, pano)
	var now := [0.0]
	sk.skeleton_updated.connect(func() -> void: now[0] = _lean(sk, loose))
	for f in 60:
		await process_frame
	var calm: float = now[0]
	var most := 0.0
	for f in 40:
		who.position += Vector3(0, 0, 6.0 * minf(root.get_process_delta_time(), 0.05))
		await process_frame
		most = maxf(most, now[0])
	for f in 150:
		await process_frame
	var back: float = now[0]
	_expect(is_finite(most) and most > calm + 0.04 and most < 0.95, "%s: verga na corrida (%.2f rad)" % [set_id, most])
	_expect(back < 0.30 and absf(back - calm) < 0.12, "%s: assenta parado (%.2f -> %.2f)" % [set_id, calm, back])
	who.queue_free()
	await process_frame


## Maior ângulo entre onde o enfeite aponta e o descanso dele.
func _lean(sk: Skeleton3D, loose: Array) -> float:
	var worst := 0.0
	for l: Variant in loose:
		var root_at := sk.global_transform * (sk.get_bone_global_pose(l.parent) * (l.root as Transform3D).origin)
		var rest := sk.global_transform.basis * (sk.get_bone_global_pose(l.parent).basis * (l.root as Transform3D).basis * (l.tip as Vector3))
		if (l.at as Vector3).is_finite():
			worst = maxf(worst, rest.angle_to((l.end as Vector3) - root_at))
	return worst

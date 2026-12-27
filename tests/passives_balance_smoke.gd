extends SceneTree
## Quanto cada passiva soma: luta simulada de 2 minutos contra um alvo parado, com a mana, as
## recargas e o combo de verdade, com e sem a passiva. Não carrega o mundo (segundos).
##   godot --headless --path . --script res://tests/passives_balance_smoke.gd

const Data = preload("res://scripts/game/game_data.gd")
const P = preload("res://scripts/game/passives.gd")
const A = preload("res://scripts/game/attributes.gd")
const Stones = preload("res://scripts/game/stones.gd")
const Talents = preload("res://scripts/game/talents.gd")
const SECONDS := 120.0
const HIT_EVERY := 2.0        # um golpe levado ou defendido pelo Guardião
const FORM_CYCLE := 38.0      # Druida: 22 s de tigre e 16 s de recarga
## Quantas vezes o dano de um poder acerta UM alvo, quando não é "ticks".
const TIMES := {"beam": 4.0, "storm": 5.0, "static": 6.0, "firewall": 5.0, "doubletap": 6.0, "mantle": 6.0,
		"seekers": 5.0, "disc": 2.0, "swordrain": 7.0, "falcon": 2.0, "cluster": 4.0}
const BAR := 5        # só cabem cinco poderes na barra: entram os que mais rendem por segundo de recarga

var _failures := 0


func _initialize() -> void:
	_check_starting_skeleton()
	for level: int in [5, 10, 20]:
		print("nível %d" % level)
		var gains := {}
		var guardian_dps := _fight("guardian", "shield", level, "", true).x
		for entry: Array in [["guardian", "shield"], ["guardian", "dual"], ["arcanist", "ice"], ["arcanist", "fire"], ["arcanist", "thunder"], ["ranger", "bow"], ["druid", "tiger"]]:
			if entry[1] == "dual" and level < Data.OFFHAND_LEVEL:
				continue
			for stone: String in ["", "tormenta", "colosso"]:
				if entry[0] != "arcanist" and not stone.is_empty():
					continue
				var plain := _fight(entry[0], entry[1], level, stone, false)
				var with := _fight(entry[0], entry[1], level, stone, true)
				if entry[0] in ["arcanist", "ranger"] and stone.is_empty():
					_expect(with.x < guardian_dps, "%s abaixo do Guardião no nível %d" % [entry[1], level])
				var gain := with.x / plain.x - 1.0
				print("  %-9s %-8s %-9s dano/s %.1f -> %.1f (+%.1f%%)  cura/s +%.2f" % [entry[0], entry[1], stone, plain.x, with.x, gain * 100.0, with.y])
				gains["%s %s %s" % [entry[0], entry[1], stone]] = gain
				_expect(gain >= -0.005 and gain <= 0.12, "%s %s: a passiva não passa de 12%% de dano" % [entry[1], stone])
				_expect(with.y <= 1.5, "%s: cura abaixo de meia fogueira" % entry[1])
		if level == 5:
			for key: String in gains:
				_expect(float(gains[key]) <= 0.10, "nível 5, %s: até 10%%" % key)
	print("PASSIVES_BALANCE ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures)
	quit(0 if _failures == 0 else 1)


## Um alvo, sem crítico ou equipamento: até com o Guerreiro batendo o tempo todo e a
## Decomposição mais forte do combo ativa, o Necromante deve ficar abaixo do Guardião.
func _check_starting_skeleton() -> void:
	var dps := {}
	for cid: String in ["necromancer", "guardian"]:
		var damage := 0.0
		var seconds := 0.0
		var decay := 0.0
		for step: Dictionary in Data.CLASSES[cid]["basic"]["steps"]:
			damage += float(step["damage"])
			seconds += float(step["time"])
			decay = maxf(decay, float(step.get("decay", 0.0)))
		var total := damage / seconds + decay
		if cid == "necromancer":
			var warrior: Dictionary = Talents.MINIONS["warrior"]
			total += float(warrior["damage"]) / float(warrior["rate"])
		dps[cid] = total * Data.role_damage_factor(cid)
	print("Nível 1, combo básico: Necromante com Guerreiro e Decomposição %.1f/s, Guardião %.1f/s" % [dps["necromancer"], dps["guardian"]])
	_expect(dps["necromancer"] < dps["guardian"], "Guerreiro e Decomposição respeitam a vantagem corpo a corpo")


## [dano por segundo, cura por segundo da passiva]
func _fight(class_id: String, style: String, level: int, stone: String, on: bool) -> Vector2:
	var kit: Dictionary = Data.class_kit(class_id, style)
	var steps: Array = kit["basic"]["steps"]
	var info: Dictionary = Stones.STONES.get(stone, {})
	var most_mana := float(kit["max_mana"]) * (1.0 + A.LEVEL_MANA_PCT * (level - 1))
	var regen := float(kit["mana_regen"]) * (1.0 + A.LEVEL_MANA_REGEN_PCT * (level - 1))
	if Data.DruidData.is_form(style):
		return Vector2(1.0, float(P.most("druid")) * P.SAP_HEAL / FORM_CYCLE if on else 0.0)
	var open := Data.class_powers(class_id, style).filter(func(p: Dictionary) -> bool: return int(p["unlock_level"]) <= level)
	open.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _worth(a) / float(a["cooldown"]) > _worth(b) / float(b["cooldown"]))
	var powers: Array = [kit["special"].merged({"cast": 0.45, "q": true})] + open.slice(0, BAR)
	powers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _worth(a) > _worth(b))
	var ready := {}
	var t := 0.0
	var mana := most_mana
	var step := 0
	var marks := 0
	var lit := 0
	var felt := 0.0
	var dealt := 0.0
	var healed := 0.0
	while t < SECONDS:
		var spent := 0.0
		for power: Dictionary in powers:
			var echo: bool = on and class_id == "arcanist" and lit >= P.most("arcanist")
			var cost := 0.0 if echo else float(power["mana"]) * float(info.get("mana", 1.0))
			if t < float(ready.get(power["id"], 0.0)) or mana < cost or _worth(power) <= 0.0:
				continue
			mana -= cost
			ready[power["id"]] = t + float(power["cooldown"]) * float(info.get("cooldown", 1.0))
			dealt += _worth(power) * float(info.get("damage", 1.0)) * (P.ECHO_DAMAGE if echo else 1.0)
			if power.has("q"):
				dealt += marks * Data.MARK_BURST_DAMAGE
				marks = 0
			lit = 0 if echo else lit + 1 if class_id == "arcanist" else lit
			spent = float(power["cast"])
			break
		if spent <= 0.0:
			var blow: Dictionary = steps[step]
			dealt += float(blow["damage"]) * int(blow.get("count", 1))
			mana += Data.BASIC_MANA_RATE * float(blow["time"])
			marks = mini(marks + 1, Data.MARK_MAX)
			if on and class_id == "guardian" and lit >= P.most("guardian") and step == steps.size() - 1:
				lit = 0
				dealt += P.PAYBACK_DAMAGE
				healed += float(kit["max_health"]) * (1.0 + A.LEVEL_HEALTH_PCT * (level - 1)) * P.PAYBACK_HEAL
			step = (step + 1) % steps.size()
			spent = float(blow["time"])
		t += spent
		mana = minf(most_mana, mana + regen * spent)
		if class_id == "guardian":
			felt += spent
			if felt >= HIT_EVERY:
				felt -= HIT_EVERY
				lit = mini(lit + 1, P.most("guardian"))
	return Vector2(dealt * Data.role_damage_factor(class_id, style) / t, healed / t)


## Dano de um poder em um alvo só.
func _worth(power: Dictionary) -> float:
	var times := float(TIMES.get(power["id"], 1.0 if power["id"] == "blast" or power["id"] == "meteor" else power.get("ticks", 1.0)))
	return float(power.get("damage", 0.0)) * times + float(power.get("burn", 0.0)) * float(power.get("ticks", 0.0)) + float(power.get("burst", 0.0))


func _expect(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		print("FAIL  ", label)

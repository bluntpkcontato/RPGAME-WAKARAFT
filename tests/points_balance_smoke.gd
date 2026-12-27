extends SceneTree
## Quanto os pontos deixam o herói mais forte: testa todas as montagens possíveis de
## poderes e a divisão principal/Constituição, e guarda a melhor de cada classe.
##   godot --headless --path . --script res://tests/points_balance_smoke.gd [-- <pasta com talents.gd e attributes.gd antigos>]

const Data = preload("res://scripts/game/game_data.gd")
const BASE_HEALTH := {"guardian": 150.0, "ranger": 105.0, "arcanist": 95.0, "druid": 110.0}
const STATS := ["damage_pct", "ally_damage_pct", "crit_chance", "health_bonus", "damage_taken_pct", "backstab_pct"]

var T: GDScript
var A: GDScript
var _failures := 0
var _seen := {}
var _sums: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if not args.is_empty() else "res://scripts/game"
	T = load(dir.path_join("talents.gd"))
	A = load(dir.path_join("attributes.gd"))
	for id: String in BASE_HEALTH:
		_expect(is_equal_approx(float(Data.CLASSES[id]["max_health"]), BASE_HEALTH[id]), "vida base de %s confere" % id)
	for level: int in [3, 5, 7]:
		var damages: Array[float] = []
		var foe: float = (1.0 + Data.ENEMY_HEALTH_PER_LEVEL * (level - 1)) * (1.0 + Data.ENEMY_DAMAGE_PER_LEVEL * (level - 1))
		print("nivel %d (inimigo do mesmo nivel: vida x dano %.2f)" % [level, foe])
		for id: String in BASE_HEALTH:
			var best := _best(id, level)
			damages.append(best["damage"])
			print("  %-9s dano x%.2f  emboscada x%.2f  vida x%.2f  dano*vida x%.2f" % [id, best["damage"], best["burst"], best["health"], best["both"]])
			if level == 5:
				_expect(best["damage"] <= 1.62, "%s: dano no nível 5 sem exagero" % id)
				_expect(best["health"] <= 1.9, "%s: vida no nível 5 sem exagero" % id)
				_expect(best["both"] <= foe, "%s: só com pontos não passa do inimigo do mesmo nível" % id)
		if level == 5:
			_expect(damages.max() / damages.min() <= 1.15, "classes parecidas no nível 5")
	print("POINTS_BALANCE ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures)
	quit(0 if _failures == 0 else 1)


func _best(id: String, level: int) -> Dictionary:
	var xp := 0
	for l in range(1, level):
		xp += T.xp_to_next(l)
	_seen = {}
	_sums = []
	_walk(id, xp, {})
	var main: String = A.PRIMARY[id]
	var best := {"damage": 0.0, "burst": 0.0, "health": 0.0, "both": 0.0}
	for con in A.MAX_RANK + 1:
		if A.points_left(level, {}) < A.spent({"con": con}):
			break
		var attrs := {"con": con}
		while A.problem(level, attrs, main).is_empty():
			attrs[main] = int(attrs.get(main, 0)) + 1
		var extra := {}
		for s: String in STATS:
			extra[s] = A.stat(id, attrs, s)
		for t: Dictionary in _sums:
			var v := {}
			for s: String in STATS:
				v[s] = float(t[s]) + float(extra[s])
			var damage: float = (1.0 + v["damage_pct"] + A.LEVEL_DAMAGE_PCT * (level - 1)) * (1.0 + v["ally_damage_pct"]) * (1.0 + v["crit_chance"])
			var health: float = (1.0 + A.LEVEL_HEALTH_PCT * (level - 1) + v["health_bonus"] / BASE_HEALTH[id]) / (1.0 - v["damage_taken_pct"])
			best["damage"] = maxf(best["damage"], damage)
			best["burst"] = maxf(best["burst"], damage * (1.0 + v["backstab_pct"]))
			best["health"] = maxf(best["health"], health)
			best["both"] = maxf(best["both"], damage * health)
	return best


func _walk(id: String, xp: int, talents: Dictionary) -> void:
	var keys := talents.keys()
	keys.sort()
	var sig := ""
	for k: String in keys:
		sig += "%s%d" % [k, talents[k]]
	if _seen.has(sig):
		return
	_seen[sig] = true
	var end := true
	for node: String in T.TREES[id]["nodes"]:
		if T.learn_problem(id, xp, talents, node).is_empty():
			end = false
			var next := talents.duplicate()
			next[node] = int(next.get(node, 0)) + 1
			_walk(id, xp, next)
	if end:
		var sum := {}
		for s: String in STATS:
			sum[s] = T.stat(id, talents, s)
		_sums.append(sum)


func _expect(ok: bool, label: String) -> void:
	print("  ok  " if ok else "FAIL  ", label)
	if not ok:
		_failures += 1

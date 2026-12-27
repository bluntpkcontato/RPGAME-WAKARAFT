extends SceneTree
## Relatório da distribuição de bichos: quantos por espécie, quantos por perto em cada região e onde há vazio.
##   godot --headless --path . --script res://tests/mob_spread_report.gd [-- <game_data.gd antigo para comparar>]

const REGIONS := {
	"Pomar (saída da vila)": Rect2(-162, -60, 82, 110), "Clareira e ponte": Rect2(-80, -60, 100, 120),
	"Mata do norte": Rect2(-162, -150, 180, 90), "Encosta e lagoa (leste)": Rect2(20, -130, 130, 200),
	"Mata do sudoeste": Rect2(-162, 60, 100, 100), "Ruínas": Rect2(-62, 60, 212, 90),
	"Baixada do Sul": Rect2(-162, 150, 312, 110), "Neve": Rect2(-120, -1000, 260, 260)}


func _initialize() -> void:
	var data: Script = load("res://scripts/game/game_data.gd")
	var spots: Array = data.get_script_constant_map()["WILD_ENCOUNTERS"]
	var consts := data.get_script_constant_map()
	var packs: Array = consts["WILD_PACK_KINDS"]
	var crowd: Dictionary = consts.get("WILD_DAY_CROWD", {})
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		# Só a lista antiga interessa: o resto do arquivo é igual.
		var text := FileAccess.get_file_as_string(args[0])
		var from := text.find("const WILD_ENCOUNTERS := [")
		var old := GDScript.new()
		old.source_code = "extends RefCounted\n" + text.substr(from, text.find("\n]", from) + 3 - from)
		old.reload()
		spots = old.get_script_constant_map()["WILD_ENCOUNTERS"]
		crowd = {}
	var kinds := {}
	var day_bodies := 0
	for e: Dictionary in spots:
		var n := _count(e, packs, crowd)
		kinds[e["kind"]] = int(kinds.get(e["kind"], 0)) + 1
		day_bodies += n if not e["at_night"] else 0
	var order := kinds.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return kinds[a] > kinds[b])
	print("ENCONTROS %d, corpos de dia %d" % [spots.size(), day_bodies])
	print("  ", ", ".join(order.map(func(k: String) -> String: return "%s %d" % [k, kinds[k]])))
	for region: String in REGIONS:
		var area: Rect2 = REGIONS[region]
		var here := {}
		for e: Dictionary in spots:
			if not e["at_night"] and area.has_point(Vector2(e["pos"].x, e["pos"].z)):
				here[e["kind"]] = int(here.get(e["kind"], 0)) + _count(e, packs, crowd)
		var points := 0
		var near := 0.0
		var empty := 0
		var worst := 0.0
		var worst_at := Vector2.ZERO
		for x in range(int(area.position.x), int(area.end.x), 8):
			for z in range(int(area.position.y), int(area.end.y), 8):
				var p := Vector3(x, 0, z)
				if not data.call("in_world", Vector2(x, z), 6.0) or WorldTerrain.is_deep_water(WorldTerrain.snap(p)) or WorldTerrain.slope_deg(x, z) > 30.0:
					continue
				points += 1
				var bodies := 0
				var closest := INF
				for e: Dictionary in spots:
					if e["at_night"]:
						continue
					var away := Vector2(e["pos"].x - x, e["pos"].z - z).length()
					closest = minf(closest, away)
					if away < 42.0:
						bodies += _count(e, packs, crowd)
				near += bodies
				empty += int(closest > 30.0)
				if closest > worst:
					worst = closest
					worst_at = Vector2(x, z)
		print("%s: %.1f por perto, %d%% sem nada a 30 m, maior vazio %.0f m em %s | %s" % [region, near / maxi(points, 1), 100 * empty / maxi(points, 1), worst, worst_at, here])
	for e: Dictionary in spots:
		if e.get("far", false):
			var at: Vector3 = e["pos"]
			if WorldTerrain.is_deep_water(WorldTerrain.snap(at)) or WorldTerrain.slope_deg(at.x, at.z) > 30.0:
				print("RUIM ", e)
	quit()


func _count(e: Dictionary, packs: Array, crowd: Dictionary) -> int:
	if e["at_night"] or e.get("solo", false):
		return 1
	return int(crowd.get(e["kind"], 2 if e["kind"] in packs else 1))

extends SceneTree
## Coleta difícil: sorteia 300 sacolinhas de cada bicho e confere teto, ouro e chances; colhe pontos do mapa.
##   godot --headless --path . --script res://tests/collect_smoke.gd

const GameData = preload("res://scripts/game/game_data.gd")
const TIMES := 300
var fails := 0


func _initialize() -> void:
	run.call_deferred()
	create_timer(180.0).timeout.connect(func() -> void: quit(2))


func check(ok: bool, text: String) -> void:
	if not ok:
		fails += 1
	print("PASS " if ok else "FAIL ", text)


func run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.port_input.text = str(7100 + OS.get_process_id() % 300)
	hud.start_host()
	for i in 20:
		await physics_frame
	var hero: Node3D = get_first_node_in_group("players")
	for kind: String in GameData.ENEMIES:
		var data: Dictionary = GameData.ENEMIES[kind]
		var boss: bool = data.get("boss", false) or data.has("cave")
		var sum := {}
		var worst := 0
		for i in TIMES:
			d.loot.begin()
			d.roll_bag(kind, 1, 1)
			var units := 0
			for part: Dictionary in [d.loot._open.loot, d.loot._open.items]:
				for key: String in part:
					sum[key] = int(sum.get(key, 0)) + int(part[key])
					if not key in GameData.BAG_FREE:
						units = maxi(units, int(part[key])) if boss else units + int(part[key])
			worst = maxi(worst, units)
		var line := []
		for key: String in sum:
			line.append("%s %.2f" % [key, float(sum[key]) / TIMES])
		check(worst <= GameData.DROP_MAX, "%s: teto %d | por abate: %s" % [kind, worst, ", ".join(line)])
	d.loot._open = {}

	# colher: nunca mais de 4 por golpe, com o melhor machado e a melhor picareta
	d.gear[1] = ["diamond_axe", "iron_pick"]
	d.equipped_gear[1] = {"axe": "diamond_axe", "pick": "iron_pick"}
	var seen := {}
	for node: Node3D in get_nodes_in_group("resource_nodes"):
		var res := str(node.resource)
		if res == "essence" or int(seen.get(res, [0, 0])[1]) >= 25 or node.depleted:
			continue
		var best := 0
		hero.global_position = node.global_position
		for i in node.max_hits:
			d.stash[res] = 0
			node.request_harvest.rpc_id(1)
			best = maxi(best, int(d.stash[res]))
		seen[res] = [maxi(best, int(seen.get(res, [0, 0])[0])), int(seen.get(res, [0, 0])[1]) + 1]
	for res: String in seen:
		check(seen[res][0] >= 1 and seen[res][0] <= GameData.DROP_MAX, "colher %s: no máximo %d por golpe" % [res, seen[res][0]])
	print("COLLECT SMOKE ", "PASS" if fails == 0 else "FAIL %d" % fails)
	quit(mini(fails, 1))

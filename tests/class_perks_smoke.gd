extends SceneTree
## Class bonuses outside combat (GameData.CLASS_PERKS) and the per-ability looks.
##   godot --headless --path . --script res://tests/class_perks_smoke.gd

const Catalog = preload("res://scripts/player/character_catalog.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const Minimap = preload("res://scripts/ui/minimap.gd")
const Fx = preload("res://scripts/combat/fx.gd")

var _failures := 0
var _port := 57460


func _initialize() -> void:
	await _run()
	print("CLASS PERKS ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	for class_id: String in ["guardian", "arcanist", "ranger", "druid"]:
		_expect(not str(GameData.class_perks(class_id).get("perk", "")).is_empty(), "%s has a bonus outside combat" % class_id)
	# Player abilities never use the enemies' violet/red (design section 5).
	for kind: String in ["blink", "spell_hit", "shield_dash", "rally", "ranger_roll", "ranger_mark", "smoke", "leaf_roll", "roots", "bear"]:
		_expect(PixelFx.has_kind(kind), "Effect %s exists" % kind)
	var colors := RegEx.create_from_string("#[0-9a-fA-F]{6}")
	for fx: String in ["ice_blink", "fire_blink", "volt_blink", "ice_hit", "fire_hit", "volt_hit", "ice_burst", "fire_burst", "volt_burst", "gold_slam"]:
		var text := FileAccess.get_file_as_string("res://vfx/%s.vfx.json" % fx)
		_expect(not text.is_empty(), "Effect file %s exists" % fx)
		for found: RegExMatch in colors.search_all(text):
			var hex := found.get_string()
			var color := Color(hex)
			var violet := color.b > 0.7 and color.r > 0.55 and color.g < 0.6
			var red := color.r > 0.8 and color.g < 0.4 and color.b < 0.4
			_expect(not violet and not red, "%s avoids enemy colours (%s)" % [fx, hex])

	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var info := hud.character_creator.get("_info") as Label
	_select(hud, "guardian")
	_expect(info != null and info.text.contains("cura 50% mais"), "The lobby shows the class bonus")

	# Arcanist: +1 essence on own kills; rift sense on the minimap.
	var player := await _host(director, "arcanist")
	var minimap: Variant = Minimap.new()
	root.add_child(minimap)
	_expect(minimap.call("_local_perks").get("rift_sense", false), "The arcanist senses rifts")
	director.set("daily_omen", {})   # um presságio sorteado pode dar +1 essência e falsear a conta
	var essence_before := int(director.get("stash").get("essence", 0))
	var wolf := await _wolf(director, player)
	if wolf != null:
		director.call("_hit_enemy", wolf, 99999.0, player, Vector3.ZERO)
		await _frames(3)
		var base := int(GameData.ENEMIES["wolf"].get("essence", 1))
		_collect(director)
		_expect(int(director.get("stash").get("essence", 0)) - essence_before == base + 1, "Arcanist kill: +1 essence (got %d, base %d)" % [int(director.get("stash").get("essence", 0)) - essence_before, base])
	await _leave()

	# Ranger: +1 hide from own wolf kills; tracks nearby enemies.
	player = await _host(director, "ranger")
	var hide_before := int(director.get("stash").get("hide", 0))
	wolf = await _wolf(director, player)
	if wolf != null:
		_expect(minimap.call("_tracked", wolf), "The ranger tracks a wolf close by")
		director.call("_hit_enemy", wolf, 99999.0, player, Vector3.ZERO)
		await _frames(3)
		_collect(director)
		_expect(int(director.get("stash").get("hide", 0)) - hide_before >= 2, "Ranger wolf kill: at least 2 hide (got %d)" % (int(director.get("stash").get("hide", 0)) - hide_before))
	await _leave()

	# Druid: more fruit per bush.
	player = await _host(director, "druid")
	var survival := director.get_node("Survival")
	var bush: Node3D = null
	for node: Node in get_nodes_in_group("resource_nodes"):
		if str(node.get("resource")) == "fruit" and not bool(node.get("depleted")):
			bush = node
			break
	_expect(bush != null, "A fruit bush to pick")
	if bush != null:
		player.global_position = bush.global_position + Vector3(0.9, 0, 0)
		await _frames(2)
		var fruit_before := int(director.get("stash").get("fruit", 0))
		bush.rpc_id(1, "request_harvest")
		await _frames(2)
		var picked := int(director.get("stash").get("fruit", 0)) - fruit_before
		_expect(picked == 3, "Druid picks 3 fruit (%d)" % picked)
	await _leave()

	minimap.queue_free()
	await _capture_effects(director)

	# Guardian: a better campfire for everyone around it.
	_expect(float(GameData.class_perks("guardian")["fire_mult"]) > 1.0, "Guardian campfires heal more")


## With a window and a folder after --, saves ability_fx.png: every new look
## in a row, labelled, around a hosted player.
func _capture_effects(director: Node) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	var player := await _host(director, "guardian")
	var fx_root: Node = director.get("_fx_root")
	var kinds := ["shield_dash", "rally", "blink", "spell_hit", "ranger_roll", "ranger_mark", "smoke", "leaf_roll", "roots", "bear"]
	for repeat in 3:
		for i in kinds.size():
			var at := player.global_position + Vector3(-4.5 + (i % 5) * 2.25, 0.4, -1.5 + int(i / 5) * 3.0)
			PixelFx.emit(fx_root, at, kinds[i], Vector3.RIGHT)
			if repeat == 0:
				Fx.floating_text(fx_root, at + Vector3(0, 1.6, 0), kinds[i], Color.WHITE, 26)
		await create_timer(0.09).timeout
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(args[0].path_join("ability_fx.png"))
	await _leave()


func _select(hud: Variant, class_id: String) -> void:
	var picker := hud.character_creator.find_child("ClassPicker", true, false) as OptionButton
	picker.select(Catalog.OPTIONS["class"].keys().find(class_id))
	picker.item_selected.emit(picker.selected)


func _host(director: Node, class_id: String) -> Node3D:
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	_select(hud, class_id)
	hud.name_input.text = "Teste"
	_port += 1
	hud.port_input.text = str(_port)
	hud.start_host()
	await _frames(10)
	var player := current_scene.get_node_or_null("Players/1") as Node3D
	_expect(player != null and player.get("class_id") == class_id, "Hosting as %s" % class_id)
	return player


func _wolf(director: Node, player: Node3D) -> Node3D:
	director.call("_queue_spawn", "wolf", 0.0, 0)
	var until := Time.get_ticks_msec() + 3000
	while director.call("get_enemies").is_empty() and Time.get_ticks_msec() < until:
		await process_frame
	if director.call("get_enemies").is_empty():
		_expect(false, "A wolf spawned")
		return null
	var wolf: Node3D = director.call("get_enemies")[0]
	wolf.global_position = player.global_position + Vector3(0, 0, -4.0)
	return wolf


## O saque fica na sacolinha até alguém pegar.
func _collect(director: Node) -> void:
	var loot: Node = director.get("loot")
	var player: Node3D = get_first_node_in_group("players")
	for id: int in (loot.get("bags") as Dictionary).keys():
		(loot.get("bags") as Dictionary)[id]["pos"] = player.global_position
		loot.call("take", id)


func _leave() -> void:
	root.get_node("NetworkManager").call("leave_game")
	await _frames(6)


func _expect(ok: bool, label: String) -> void:
	if ok:
		print("  ok  ", label)
	else:
		_failures += 1
		push_error("FAIL " + label)
		print("FAIL  ", label)


func _frames(count: int) -> void:
	for i in count:
		await process_frame

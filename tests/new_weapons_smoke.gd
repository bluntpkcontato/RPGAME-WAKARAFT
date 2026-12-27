extends SceneTree
## Armas novas (tools/blender/new_weapons.py): dados, modelo na mão de cada classe, restrição por
## classe e a habilidade de cada uma.
##   godot --headless --path . --script res://tests/new_weapons_smoke.gd

const Catalog = preload("res://scripts/player/character_catalog.gd")
const GameData = preload("res://scripts/game/game_data.gd")

const BY_CLASS := {
	"guardian": ["bone_cleaver", "ember_blade", "frost_blade", "venom_blade", "sun_blade", "void_blade", "garrison_blade", "tide_blade", "jade_blade", "phoenix_blade", "onyx_blade", "eclipse_blade"],
	"arcanist": ["crook_staff", "horn_staff", "ring_staff", "vigil_staff", "tide_staff", "jade_staff", "phoenix_staff", "onyx_staff", "eclipse_staff"],
	"ranger": ["thorn_bow", "amber_bow", "glacial_bow", "sentry_bow", "tide_bow", "jade_bow", "phoenix_bow", "onyx_bow", "eclipse_bow"],
	"druid": ["fang_claws", "venom_claws", "frost_claws", "dragon_claws"],
}

var _failures := 0
var _port := 57610


func _initialize() -> void:
	_check_data()
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	for class_id: String in BY_CLASS:
		await _class_run(director, class_id)
	print("NEW WEAPONS ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _check_data() -> void:
	var all: Array = []
	for class_id: String in BY_CLASS:
		all.append_array(BY_CLASS[class_id])
	for id: String in all:
		var recipe: Dictionary = GameData.RECIPES.get(id, {})
		_expect(not recipe.is_empty(), "%s: receita existe" % id)
		_expect(GameData.RECIPE_ORDER.has(id), "%s: está na lista da forja" % id)
		_expect(ResourceLoader.exists("res://assets/weapons/%s.glb" % id), "%s: modelo importado" % id)
		_expect(ResourceLoader.exists("res://assets/ui/icons/%s.png" % id), "%s: ícone da mochila" % id)
		_expect(GameData.WEAPON_RIG.has(id), "%s: tem encaixe (rig)" % id)
		_expect(str(recipe.get("name", "")).contains(" / ") and str(recipe.get("info", "")).contains(" / "), "%s: texto PT / EN" % id)
		_expect(str(recipe.get("slot", "")) == "weapon" and recipe.has("proc") and recipe.has("class"), "%s: arma de classe com habilidade" % id)
		for res: String in recipe.get("cost", {}):
			_expect(GameData.RESOURCES.has(res), "%s: material %s existe" % [id, res])
	_expect(GameData.weapon_usable("ember_blade", "guardian") and not GameData.weapon_usable("ember_blade", "ranger"), "espada só do Guardião")
	_expect(GameData.weapon_usable("fang_blade", "arcanist"), "arma antiga continua para todos")
	_expect(GameData.weapon_usable("fang_claws", "druid") and not GameData.weapon_usable("fang_claws", "arcanist") and not GameData.weapon_usable("crook_staff", "druid"), "garra só do Druida, cajado só do Arcanista")
	var old := {"gear": ["iron_axe", "horn_staff", "soul_staff"], "equipped_gear": {"weapon": "horn_staff", "axe": "iron_axe"},
			"gear_upgrades": {"horn_staff": 3}, "gear_enchants": {"horn_staff": "fire"}, "progress": {"worn_weapon": "horn_staff", "xp": 9}}
	var new := GameData.staffs_to_claws(old)
	_expect(new["gear"] == ["iron_axe", "soul_staff", "venom_claws"] and new["equipped_gear"] == {"weapon": "venom_claws", "axe": "iron_axe"}
			and new["gear_upgrades"] == {"venom_claws": 3} and new["gear_enchants"] == {"venom_claws": "fire"} and new["progress"]["worn_weapon"] == "venom_claws", "cajado salvo do Druida vira garra com reforço e encanto (%s)" % [new])
	_expect(old["gear"].has("horn_staff") and GameData.staffs_to_claws(new) == new and GameData.staffs_to_claws({}) == {}, "a troca não estraga o save original nem se repete")


func _class_run(director: Node, class_id: String) -> void:
	var player := await _host(director, class_id)
	if player == null:
		return
	var owned: Array = []
	for other_class: String in BY_CLASS:
		owned.append_array(BY_CLASS[other_class])
	director.get("gear")[1] = owned
	var avatar: Variant = player.get("avatar")
	var created: Variant = avatar.get("_created")
	_expect(created != null, "%s: herói criado" % class_id)
	var key := "sword" if class_id == "guardian" else ("staff" if class_id == "arcanist" else "claw" if class_id == "druid" else "bow")
	for id: String in BY_CLASS[class_id]:
		director.rpc_id(1, "request_equip", "weapon", id)
		await _frames(8)
		_expect(str(director.call("equipped_item", 1, "weapon")) == id, "%s: %s equipada" % [class_id, id])
		var item := (created.get("_gear_items") as Dictionary).get(key) as Node3D
		_expect(item != null and item.scene_file_path.ends_with("%s.glb" % id), "%s: %s aparece na mão (%s)" % [class_id, id, item.scene_file_path if item != null else "nada"])
		if item != null:
			var glow := 0
			for mi: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
				for s in mi.mesh.get_surface_count():
					var mat := mi.get_surface_override_material(s) as BaseMaterial3D
					if mat != null and "Glow" in str(mat.resource_name) and mat.emission_energy_multiplier > 1.0:
						glow += 1
			_expect(glow > 0, "%s: peças que brilham acesas" % id)
	# arma de outra classe é recusada
	var foreign: String = BY_CLASS["ranger" if class_id != "ranger" else "guardian"][0]
	director.rpc_id(1, "request_equip", "weapon", BY_CLASS[class_id][0])
	await _frames(4)
	director.rpc_id(1, "request_equip", "weapon", foreign)
	await _frames(4)
	_expect(str(director.call("equipped_item", 1, "weapon")) == BY_CLASS[class_id][0], "%s: arma de outra classe recusada" % class_id)
	_expect(not str(director.call("craft_problem", 1, foreign, player.global_position)).is_empty(), "%s: forja recusa arma de outra classe" % class_id)
	if class_id == "guardian":
		await _procs(director, player)
	if class_id == "druid":
		_expect((created.get("_gear_items") as Dictionary).has("claw2"), "druid: garra também na mão esquerda")
	if class_id == "arcanist":
		await _staff_procs(director, player)
	await _leave()


func _procs(director: Node, player: Node3D) -> void:
	var wolf := await _wolf(director, player, 0.0)
	var buddy := await _wolf(director, player, 1.4, 1)
	if wolf == null or buddy == null:
		return
	for dummy: Node3D in [wolf, buddy]:     # alvos que aguentam a bateria inteira
		dummy.set("max_health", 99999.0)
		dummy.set("health", 99999.0)
	var hp := func(n: Node3D) -> float: return float(n.get("health"))
	for id in ["ember_blade", "venom_blade"]:
		director.rpc_id(1, "request_equip", "weapon", id)
		await _frames(3)
		(director.get("_weapon_dots") as Array).clear()
		var tries := 0
		while (director.get("_weapon_dots") as Array).is_empty() and tries < 80:
			director.get("_weapon_icd").clear()
			director.call("_weapon_proc", player, wolf, 40.0, false)
			tries += 1
		_expect(not (director.get("_weapon_dots") as Array).is_empty(), "%s: acende o dano contínuo (%d tentativas)" % [id, tries])
		var before: float = hp.call(wolf)
		await create_timer(1.3).timeout
		_expect(hp.call(wolf) < before, "%s: o dano contínuo machuca (%.0f -> %.0f)" % [id, before, hp.call(wolf)])
		(director.get("_weapon_dots") as Array).clear()
	director.rpc_id(1, "request_equip", "weapon", "frost_blade")
	await _frames(3)
	wolf.set("_slow", 0.0)
	_roll(director, player, wolf, 40.0, func() -> bool: return float(wolf.get("_slow")) > 0.0)
	_expect(float(wolf.get("_slow")) > 0.0, "frost_blade: desacelera o alvo")
	director.rpc_id(1, "request_equip", "weapon", "bone_cleaver")
	await _frames(3)
	wolf.set("_rooted", 0.0)
	var before_root: float = hp.call(wolf)
	_roll(director, player, wolf, 40.0, func() -> bool: return float(wolf.get("_rooted")) > 0.0)
	_expect(float(wolf.get("_rooted")) > 0.0 and hp.call(wolf) < before_root, "bone_cleaver: prende e golpeia mais forte")
	director.rpc_id(1, "request_equip", "weapon", "sun_blade")
	await _frames(3)
	var buddy_before: float = hp.call(buddy)
	director.get("_nova_hits").clear()
	for i in 5:
		director.get("_weapon_icd").clear()
		director.call("_weapon_proc", player, wolf, 40.0, false)
	_expect(hp.call(buddy) < buddy_before, "sun_blade: o quinto golpe explode em volta (%.0f -> %.0f)" % [buddy_before, hp.call(buddy)])
	director.rpc_id(1, "request_equip", "weapon", "void_blade")
	await _frames(3)
	player.set("health", 50.0)
	director.call("_weapon_proc", player, wolf, 100.0, false)
	_expect(float(player.get("health")) > 50.0, "void_blade: devolve vida a cada golpe (%.1f)" % float(player.get("health")))


func _staff_procs(director: Node, player: Node3D) -> void:
	var wolf := await _wolf(director, player, 0.0)
	var buddy := await _wolf(director, player, 1.4, 1)
	if wolf == null or buddy == null:
		return
	for dummy: Node3D in [wolf, buddy]:
		dummy.set("max_health", 99999.0)
		dummy.set("health", 99999.0)
	director.rpc_id(1, "request_equip", "weapon", "crook_staff")
	await _frames(3)
	_roll(director, player, wolf, 40.0, func() -> bool: return float(wolf.get("_rooted")) > 0.0)
	_expect(float(wolf.get("_rooted")) > 0.0, "crook_staff: raízes prendem o alvo")
	director.rpc_id(1, "request_equip", "weapon", "horn_staff")
	await _frames(3)
	var before := float(buddy.get("health"))
	player.set("mana", 10.0)
	_roll(director, player, wolf, 40.0, func() -> bool: return float(buddy.get("health")) < before)
	_expect(float(buddy.get("health")) < before and float(player.get("mana")) > 10.0, "horn_staff: eco arcano fere em volta e devolve mana")
	director.rpc_id(1, "request_equip", "weapon", "ring_staff")
	await _frames(3)
	player.set("health", 40.0)
	wolf.set("_slow", 0.0)
	_roll(director, player, wolf, 40.0, func() -> bool: return float(wolf.get("_slow")) > 0.0)
	_expect(float(wolf.get("_slow")) > 0.0 and float(player.get("health")) > 40.0, "ring_staff: maré cura e desacelera (%.0f hp)" % float(player.get("health")))


## Repete o golpe (sem espera) até a habilidade disparar.
func _roll(director: Node, player: Node3D, wolf: Node3D, damage: float, done: Callable) -> void:
	for i in 120:
		director.get("_weapon_icd").clear()
		director.call("_weapon_proc", player, wolf, damage, false)
		if done.call():
			return


func _host(director: Node, class_id: String) -> Node3D:
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Teste"
	hud.hero_select.call("select_hero", class_id)
	_port += 1
	hud.port_input.text = str(_port)
	hud.start_host()
	await _frames(14)
	director.set("autosave", false)
	var player := current_scene.get_node_or_null("Players/1") as Node3D
	_expect(player != null and player.get("class_id") == class_id, "hospedando como %s" % class_id)
	return player


func _wolf(director: Node, player: Node3D, dx: float, index := 0) -> Node3D:
	director.call("_queue_spawn", "wolf", 0.0, 0)
	var until := Time.get_ticks_msec() + 3000
	while (director.call("get_enemies") as Array).size() <= index and Time.get_ticks_msec() < until:
		await process_frame
	if (director.call("get_enemies") as Array).size() <= index:
		_expect(false, "um lobo nasceu")
		return null
	var wolf: Node3D = director.call("get_enemies")[index]
	wolf.global_position = player.global_position + Vector3(dx, 0, -3.0)
	wolf.set_physics_process(false)
	return wolf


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

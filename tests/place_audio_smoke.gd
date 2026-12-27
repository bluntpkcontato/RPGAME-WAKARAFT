extends SceneTree
## Som de cada lugar: música e fundo por região, braçada junto do braço, golfinhos e gaivotas.

const CaveMaps := preload("res://scripts/world/cave_maps.gd")
const SnowMap := preload("res://scripts/world/snow_map.gd")

var _fails := 0
var _sm: Node
var _heard := {}      # chave -> quantas vezes tocou
var _stamp := {}


func _check(ok: bool, what: String) -> void:
	print("  PASS " if ok else "  FAIL ", what)
	_fails += int(not ok)


## Espera contando cada som que o SoundManager tocou.
func _listen(count: int, press := "") -> void:
	for i in count:
		if press != "":
			Input.action_press(press)
		await physics_frame
		for key: String in _sm.get("_recent"):
			var at: int = _sm.get("_recent")[key][0]
			if at != int(_stamp.get(key, -1)):
				_stamp[key] = at
				_heard[key] = int(_heard.get(key, 0)) + 1
	if press != "":
		Input.action_release(press)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	_sm = root.get_node("SoundManager")
	var scape := _sm.get_node("Soundscape")
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.port_input.text = "47533"
	hud.start_host()
	for i in 15:
		await physics_frame
	director.set("autosave", false)
	director.set("running", true)
	var focus := root.gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	var player := current_scene.get_node("Players/1") as CharacterBody3D

	# lugar -> [onde, música de dia, música à noite, fundo que manda]
	var places := {
		"praia": [Vector3(-100, 1, 312), "sea", "sea_night", "sea_shore"],
		"mar aberto": [Vector3(-40, -0.7, 400), "sea", "sea_night", "sea_open"],
		"ilha": [Vector3(78, 3, 394), "sea", "sea_night", "sea_shore"],
		"brejo": [Vector3(-113, 1, 214), "swamp", "swamp", "swamp"],
		"neve": [SnowMap.rest_point(), "snow", "snow", "wind_snow"],
		"caverna": [CaveMaps.entry_point("ferro"), "cave", "cave", "cave"],
		"cripta": [CaveMaps.entry_point("cripta"), "explore_night", "explore_night", "cave"],
		"campo": [Vector3(-60, 1, -100), "explore", "explore_night", "forest"],
	}
	player.process_mode = Node.PROCESS_MODE_DISABLED
	for place: String in places:
		var p: Array = places[place]
		player.global_position = p[0]
		for phase: String in ["day", "night"]:
			director.set("phase", phase)
			_sm.set("_combat_tail", 0.0)
			for foe: Node in get_nodes_in_group("enemies"):
				foe.set("_target_player", null)
			_sm.call("_update_adaptive_music")
			_check(_sm.call("current_music") == p[1 if phase == "day" else 2], "%s (%s) toca %s" % [place, phase, _sm.call("current_music")])
			var bed := "night" if place == "campo" and phase == "night" else str(p[3])
			var top := ""
			for id: String in scape.BEDS:
				if top == "" or float(scape.call("goal", id)) > float(scape.call("goal", top)):
					top = id
			_check(top == bed, "%s (%s) tem fundo %s" % [place, phase, top])
	director.set("phase", "day")

	# nado: uma puxada por volta de 1,1 s, não um respingo a cada passo
	player.process_mode = Node.PROCESS_MODE_INHERIT
	player.global_position = Vector3(-60, -0.7, 345)
	player.velocity = Vector3.ZERO
	await _listen(60)
	_check(bool(player.get("swimming")), "está nadando")
	_heard.clear()
	var from := Time.get_ticks_msec()
	await _listen(360, "move_right")
	var secs := (Time.get_ticks_msec() - from) / 1000.0
	var pulls := int(_heard.get("swim_stroke", 0))
	_check(pulls >= 3 and pulls <= 7, "%d braçadas em %.1f s" % [pulls, secs])
	_check(int(_heard.get("swim_glide", 0)) >= 2, "%d deslizadas entre elas" % int(_heard.get("swim_glide", 0)))
	_check(scape.call("level", "sea_open") > 0.3 or scape.call("level", "sea_shore") > 0.3, "o mar se ouve nadando")
	_heard.clear()
	await _listen(280)
	_check(int(_heard.get("swim_tread", 0)) >= 1 and int(_heard.get("swim_stroke", 0)) == 0, "parado só boia (%s)" % _heard)

	# bichos do mar por perto
	var coast := current_scene.find_child("CoastalLife", true, false)
	if coast == null:
		for node: Node in current_scene.find_children("*", "Node3D", true, false):
			if node.get("_pods") != null:
				coast = node
				break
	_check(coast != null, "vida costeira na cena")
	_heard.clear()
	player.global_position = Vector3(-128, -0.7, 356)
	await _listen(420)
	_check(int(_heard.get("dolphin_call", 0)) + int(_heard.get("dolphin_chat", 0)) >= 1, "golfinhos conversam (%s)" % _heard)
	_heard.clear()
	player.global_position = Vector3(-104, 1, 311)
	await _listen(420)
	_check(int(_heard.get("swim_out", 0)) >= 0 and int(_heard.get("gull_call", 0)) + int(_heard.get("gull_laugh", 0)) + int(_heard.get("gull_alarm", 0)) >= 1, "gaivotas gritam na praia (%s)" % _heard)
	print("PLACE_AUDIO %s (%d falhas)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(int(_fails > 0))

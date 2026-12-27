extends "res://scripts/world/village_npc.gd"
## Mestre de classe (Masteries.MASTERS), na vila ou no campo: conversa pelo diário, ensina o
## estilo novo, entrega armas e os sets de classe. O sinal na cabeça depende da classe e do nível de quem joga nesta máquina.

const Masteries = preload("res://scripts/game/masteries.gd")

var master := "master_guardian"
var _quest_mark: Label3D
var _drill := 4.0
var _drill_step := 0


func _ready() -> void:
	role = "scout"
	super()
	set_meta("contact", master)
	add_to_group("class_masters")
	display_name = str(Masteries.MASTERS[master]["name"])
	_label.text = display_name.get_slice(" / ", 0)
	_quest_mark = Label3D.new()
	_quest_mark.font_size = 96
	_quest_mark.outline_size = 24
	_quest_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_quest_mark.no_depth_test = true
	_quest_mark.position.y = 2.75
	_quest_mark.visible = false
	add_child(_quest_mark)


## O mesmo herói dos jogadores, com as armas que ele ensina a usar.
func _build_model(_height: float) -> void:
	var info: Dictionary = Masteries.MASTERS[master]
	var hero: Node3D = CreatedHeroVisual.new()
	hero.name = "Model"
	add_child(hero)
	hero.call("apply_profile", {"class": info["class"], "appearance": info["look"]})
	hero.call("disable_xray")
	hero.call("set_class_gear_enabled", true)
	hero.call("set_weapon_skin", info["weapon"])
	if not str(info["offhand"]).is_empty():
		hero.call("set_shield_skin", info["offhand"])


func interaction_info(_player: Node) -> Dictionary:
	if _get_director() == null or not bool(_director.call("is_running")):
		return {}
	var names := display_name.split(" / ")
	return {"kind": "resident", "priority": 2, "hold": 0.3, "text": "Falar com %s / Talk to %s" % [names[0].get_slice(",", 0), names[-1].get_slice(",", 0)], "ok": true}


func _say() -> void:
	pass


func _process(delta: float) -> void:
	super(delta)
	_quest_mark.position.y = 2.75 + sin(_clock * 3.0) * 0.08
	_drill -= delta
	if _drill <= 0.0:
		_drill = 5.5
		# treina quando há alguém por perto para ver, mas não na cara de quem chega
		if activity == "work" and _nearest_player(3.5) == null and _nearest_player(30.0) != null:
			_drill_step = (_drill_step + 1) % 3
			get_node("Model").call("action", "attack", _drill_step, 0.5)
	if Engine.get_process_frames() % 15 != 0 or activity == "talk" or _get_director() == null or not bool(_director.call("is_running")):
		return
	var state := Masteries.marker(_director, multiplayer.get_unique_id(), master)
	_quest_mark.visible = not state.is_empty()
	_quest_mark.text = "?" if state == "active" else "!"
	_quest_mark.modulate = Color("#7cf29c") if state == "ready" else (Color("#c8d6e8") if state == "active" else Color("#ffd24a"))

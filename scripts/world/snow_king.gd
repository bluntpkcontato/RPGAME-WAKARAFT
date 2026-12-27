extends "res://scripts/world/snow_npc.gd"
## Rei Baltar, escondido na cabana do Moko. Só aparece para quem Moko deixou entrar (missão
## snow_king); antes disso, de perto, ouve-se um espirro atrás da porta. Dados em snow_story.gd.

const Story = preload("res://scripts/game/snow_story.gd")
const LOOK := {"skin": "bronzeada", "hair": "medio", "hair_color": "grisalho", "top": "tunica", "top_color": "brasa",
	"bottom": "calca", "bottom_color": "carvao", "height": 1.12, "weight": 0.5}
const NOISES := ["Atchim!", "...", "Moko, feche essa fresta!"]
const DOOR := Vector3(1.2, 1.9, -1.6)      # de onde sai a voz, a partir dele

var _sneeze := 4.0
var _here := false


func _ready() -> void:
	outfit = ["king", NpcUniform.CRIMSON, LOOK]
	super()
	set_meta("story", Story.BALTAR_LINES[0])
	_show(false)


func _show(on: bool) -> void:
	_here = on
	visible = on
	var body := get_node_or_null("ResidentBody") as CollisionObject3D
	if body != null:
		body.collision_layer = 1 if on else 0


func _stage(id: String) -> int:
	var director := _get_director()
	if director == null or not bool(director.call("is_running")) or director.get("quests") == null:
		return 0
	return int((director.get("quests").get("side_quest_stage") as Dictionary).get(id, 0))


func interaction_info(_player: Node) -> Dictionary:
	if not _here:
		return {}
	set_meta("story", Story.BALTAR_LINES[randi() % Story.BALTAR_LINES.size()] if not has_meta("talking_to") else get_meta("story"))
	return {"kind": "side_quest", "priority": 2, "hold": 0.3, "text": "Falar com o Rei Baltar / Talk to King Baltar", "ok": true}


func _process(delta: float) -> void:
	if _here != (_stage("snow_king") > 0):
		_show(not _here)
	if not _here:
		_sneeze -= delta
		if _sneeze <= 0.0:
			_sneeze = randf_range(14.0, 22.0)
			if _stage("snow_hunter") >= 3 and _nearest_player(8.0) != null:
				Fx.floating_text(get_tree().current_scene, global_position + DOOR, NOISES[randi() % NOISES.size()], Color("#f4e7c6"), 26)
		return
	super(delta)
	var director := _get_director()
	if director == null or director.get("quests") == null:
		return
	var open := (director.get("quests").call("contact_ids", quest_id) as Array).filter(func(id: String) -> bool: return _stage(id) in [1, 2] or _stage(id) == 0 and str(director.get("quests").call("level_problem", id, director)).is_empty())
	_quest_mark.visible = not open.is_empty() and not has_meta("talking_to")
	if not open.is_empty():
		_quest_mark.text = "!"
		_quest_mark.modulate = Color("#7cf29c") if _stage(open[0]) > 0 else Color("#ffd24a")

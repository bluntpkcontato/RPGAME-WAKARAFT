extends Label3D
## Exclamação sobre um morador comum que entrega missão de MaskQuests: dourada = nova, verde = pronta.
## O contato vem do "contact" do pai; some enquanto falta nível.

const MaskQuests = preload("res://scripts/game/mask_quests.gd")


func _ready() -> void:
	text = "!"
	font_size = 96
	outline_size = 24
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true
	position.y = 2.75
	hide()


func _process(_delta: float) -> void:
	if Engine.get_process_frames() % 20 != 0:
		return
	var director := get_tree().get_first_node_in_group("director")
	if director == null or director.get("quests") == null or not bool(director.call("is_running")):
		return
	var state := MaskQuests.mark(str(get_parent().get_meta("contact")), director)
	visible = not state.is_empty() and not get_parent().has_meta("talking_to")
	modulate = Color("#7cf29c") if state == "ready" else Color("#ffd24a")

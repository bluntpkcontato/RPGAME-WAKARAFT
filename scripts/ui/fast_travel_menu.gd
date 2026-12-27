extends Control

const Travel = preload("res://scripts/game/fast_travel.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
var source_id := ""
var panel: PanelContainer
var choices: VBoxContainer

func _ready() -> void:
	add_to_group("fast_travel_menu")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Kit.modal_shade(self)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.woodland_panel(26))
	panel.custom_minimum_size = Vector2(410, 0)
	center.add_child(panel)
	choices = VBoxContainer.new()
	choices.add_theme_constant_override("separation", 10)
	panel.add_child(choices)
	hide()

func open_for(id: String) -> void:
	var travel := get_tree().get_first_node_in_group("fast_travel")
	if travel == null:
		return
	source_id = id
	for child: Node in choices.get_children():
		choices.remove_child(child)
		child.queue_free()
	var title := Kit.heading("Viagem rápida / Fast travel", 24)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	choices.add_child(title)
	choices.add_child(Kit.Rule.new())
	var director := get_tree().get_first_node_in_group("director")
	var is_gm := director != null and multiplayer.has_multiplayer_peer() and bool(director.call("is_gm_account", multiplayer.get_unique_id()))
	var any_destination := false
	for target_id: String in Travel.POINTS:
		if target_id == id or (not is_gm and not travel.get("unlocked").has(target_id)):
			continue
		any_destination = true
		var button := Kit.button(str(Travel.POINTS[target_id]["name"]), "primary")
		button.pressed.connect(_travel.bind(target_id))
		choices.add_child(button)
	if not any_destination:
		var hint := Kit.label("Descubra outro marco para viajar. / Discover another waystone.", UiTheme.FONT_BODY, UiTheme.TEXT_DIM)
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		choices.add_child(hint)
	choices.add_child(Kit.Rule.new())
	var close := Kit.button("Fechar / Close", "secondary")
	close.pressed.connect(close_menu)
	choices.add_child(close)
	_fit_screen()
	show()

func _fit_screen() -> void:
	global_position = Vector2.ZERO
	size = get_viewport_rect().size

func _process(_delta: float) -> void:
	if visible and size != get_viewport_rect().size:
		_fit_screen()

func _travel(target_id: String) -> void:
	get_tree().get_first_node_in_group("fast_travel").rpc_id(1, "request_travel", source_id, target_id)
	close_menu()

func close_menu() -> void:
	hide()

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close_menu()
		get_viewport().set_input_as_handled()

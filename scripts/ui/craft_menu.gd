extends Control
## Workbench menu, local to each player. Holding E next to a built workbench
## opens it: personal gear, paid from the group stash and kept by
## whoever crafts them.
##   1-8 / click choose and craft      J / X craft the selected one
##   E, B, Esc, right click, walking away  close
## The host validates and pays (GameDirector.request_craft).

const GameData = preload("res://scripts/game/game_data.gd")
const BuildSite = preload("res://scripts/world/build_site.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")

var active := false
var selected := 0

var _director: Node
var _player: Node3D
var _cards: Array[PanelContainer] = []
var _costs: Array[Label] = []
var _states: Array[Label] = []
var _stash_label: Label
var _status: Label
var _opened_at := 0.0


func _ready() -> void:
	add_to_group("craft_menu")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false


func _build() -> void:
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.5
	anchor_bottom = 0.5
	offset_left = -330
	offset_right = 330
	offset_top = -220
	offset_bottom = 220
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := UiTheme.panel(UiTheme.TEAL, UiTheme.GOLD, 8, 2)
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	header.add_child(_text("Fabricação / Crafting", 22, UiTheme.GOLD, true))
	_stash_label = _text("", 15, UiTheme.TEXT_DIM)
	_stash_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_stash_label)
	box.add_child(_text("Equipamento pessoal: pago pelo estoque do grupo, fica com quem fabrica.", 14, UiTheme.TEXT_DIM))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	for i in GameData.RECIPE_ORDER.size():
		var recipe: Dictionary = GameData.RECIPES[GameData.RECIPE_ORDER[i]]
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(300, 70)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.gui_input.connect(_on_card_input.bind(i))
		var inner := VBoxContainer.new()
		inner.add_theme_constant_override("separation", 1)
		card.add_child(inner)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 6)
		inner.add_child(top)
		top.add_child(_text("%d" % (i + 1), 14, UiTheme.GOLD))
		top.add_child(_text(str(recipe["name"]).split(" / ")[0], 16, UiTheme.TEXT, true))
		var grow := Control.new()
		grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(grow)
		var state := _text("", 13, UiTheme.GOLD)
		top.add_child(state)
		inner.add_child(_text(str(recipe["info"]).split(" / ")[0], 13, UiTheme.TEXT_DIM))
		var cost := _text(BuildSite.cost_string(recipe["cost"]), 13, UiTheme.TEXT_DIM)
		inner.add_child(cost)
		grid.add_child(card)
		_cards.append(card)
		_costs.append(cost)
		_states.append(state)
	_status = _text("", 14, UiTheme.TEXT_DIM)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_status)


func _text(value: String, size: int, color := UiTheme.TEXT, title := false) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if title:
		label.add_theme_font_override("font", UiTheme.title_font())
	return label


## Called by the player (call_group) when the workbench hold completes.
func open_for(player: Node3D) -> void:
	if not player.is_multiplayer_authority():
		return
	_player = player
	_director = get_tree().get_first_node_in_group("director")
	set_open(true)


func set_open(value: bool) -> void:
	active = value and _director != null and _player != null
	visible = active
	_opened_at = Time.get_ticks_msec() / 1000.0
	if _player != null and is_instance_valid(_player):
		_player.set("building", active)
	if active:
		_refresh()


func current_problem(item: String) -> String:
	if _director == null or _player == null:
		return "?"
	return str(_director.call("craft_problem", _player.call("peer_id"), item, _player.global_position))


## Asks the host to craft the recipe. False when something is missing.
func craft(index: int) -> bool:
	if not active:
		return false
	selected = clampi(index, 0, GameData.RECIPE_ORDER.size() - 1)
	var item: String = GameData.RECIPE_ORDER[selected]
	if not current_problem(item).is_empty():
		_refresh()
		return false
	_director.rpc_id(1, "request_craft", item)
	if _player.has_method("play_build_swing"):
		_player.call("play_build_swing")
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	# The E that opened the menu must not close it on release/echo.
	var fresh := Time.get_ticks_msec() / 1000.0 - _opened_at < 0.25
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("build_mode") \
			or (event.is_action_pressed("interact") and not fresh) \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		set_open(false)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode >= KEY_1 and event.keycode < KEY_1 + GameData.RECIPE_ORDER.size():
		craft(event.keycode - KEY_1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("attack"):
		craft(selected)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("build_next") or event.is_action_pressed("move_right"):
		selected = (selected + 1) % GameData.RECIPE_ORDER.size()
	elif event.is_action_pressed("build_prev") or event.is_action_pressed("move_left"):
		selected = (selected - 1 + GameData.RECIPE_ORDER.size()) % GameData.RECIPE_ORDER.size()


func _on_card_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		craft(index)
		accept_event()


func _process(_delta: float) -> void:
	if not active:
		return
	if not is_instance_valid(_player) or bool(_player.get("downed")) or not bool(_director.call("is_running")) \
			or not bool(_director.call("near_craft_station", _player.global_position)):
		set_open(false)
		return
	_refresh()


func _refresh() -> void:
	var stash: Dictionary = _director.get("stash")
	var materials := PackedStringArray()
	for resource: String in GameData.RESOURCES:
		var label: String = GameData.RESOURCES[resource]["name"]
		materials.append("%s %d" % [label.get_slice(" / ", 0), int(stash.get(resource, 0))])
	_stash_label.text = " · ".join(materials)
	var peer := int(_player.call("peer_id"))
	for i in _cards.size():
		var item: String = GameData.RECIPE_ORDER[i]
		var owned := bool(_director.call("has_gear", peer, item))
		var affordable := bool(_director.call("can_afford", GameData.RECIPES[item]["cost"]))
		var style := UiTheme.panel(UiTheme.TEAL_LIGHT if i == selected else UiTheme.TEAL, UiTheme.GOLD if i == selected else UiTheme.GOLD_DIM, 6, 2 if i == selected else 1)
		style.set_content_margin_all(8)
		style.shadow_size = 0
		_cards[i].add_theme_stylebox_override("panel", style)
		_cards[i].modulate.a = 0.6 if owned else 1.0
		_states[i].text = "✓ Fabricado" if owned else ("Forja" if GameData.RECIPES[item].get("station", "") == "forge" else "")
		_costs[i].add_theme_color_override("font_color", UiTheme.TEXT_DIM if affordable or owned else Color(1.0, 0.5, 0.42))
	var problem := current_problem(GameData.RECIPE_ORDER[selected])
	if problem.is_empty():
		_status.text = "1-8 / clique / J fabricar · E, B ou Esc fechar"
		_status.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	else:
		_status.text = problem.split(" / ")[0]
		_status.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))

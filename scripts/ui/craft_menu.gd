extends Control
## Workbench menu, local to each player. Holding E next to a built workbench (or
## forge) opens it. Tabs: Bancada (personal gear), Materiais (planks, blocks and
## leather for the group stash) and Forja. Everything is paid from the group
## stash. The number keys pick the n-th recipe of the tab showing; craft(index)
## takes the global GameData.RECIPE_ORDER index.
##   1-9 craft · click select (click again to craft) · J / X / Fabricar craft
##   ←/→ switch station · wheel/Tab step through recipes
##   E, B, Esc, right click, walking away  close
## The host validates and pays (GameDirector.request_craft).

const GameData = preload("res://scripts/game/game_data.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const ItemIcons = preload("res://scripts/ui/item_icons.gd")

const STATIONS := ["workbench", "materials", "forge", "alchemy", "cooking"]
const STATION_NAMES := {"workbench": "Bancada", "materials": "Materiais", "forge": "Forja", "alchemy": "Poções", "cooking": "Cozinha"}
const SUBTITLES := {
	"workbench": "Equipamento pessoal · pago pelo estoque do grupo",
	"materials": "Matéria processada · vai para o estoque do grupo",
	"forge": "Metal e armaduras · pago pelo estoque do grupo",
	"alchemy": "Poções na bancada de poções · a de cura também sai na bancada",
	"cooking": "Comida no espeto · vai para o estoque do grupo · G come",
}

var active := false
var selected := 0
var station := "workbench"

var _director: Node
var _player: Node3D
var _window: PanelContainer
var _tabs: HBoxContainer
var _cards: Array[PanelContainer] = []
var _names: Array[Label] = []
var _numbers: Array[Label] = []
var _subtitle: Label
var _tags: Array[PanelContainer] = []
var _costs: Array[HBoxContainer] = []
var _chips: HBoxContainer
var _status: Label
var _craft_button: Button
var _stash_sig := ""
var _opened_at := 0.0


func _ready() -> void:
	add_to_group("craft_menu")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false


func _build() -> void:
	var win: Dictionary = Kit.window("Fabricação", "Equipamento pessoal · pago pelo estoque do grupo")
	_window = win["root"]
	_window.custom_minimum_size = Vector2(700, 0)
	_window.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_window)
	var head := (win["title"] as Label).get_parent()
	_subtitle = head.get_child(head.get_child_count() - 1) as Label

	var body: VBoxContainer = win["body"]
	_tabs = Kit.tabs(STATIONS.map(func(s: String) -> String: return STATION_NAMES[s]), 0)
	body.add_child(_tabs)
	for i in _tabs.get_child_count():
		(_tabs.get_child(i) as Button).pressed.connect(_show_station.bind(STATIONS[i]))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", UiTheme.SPACE_S)
	grid.add_theme_constant_override("v_separation", UiTheme.SPACE_S)
	body.add_child(grid)
	for i in GameData.RECIPE_ORDER.size():
		var item_id: String = GameData.RECIPE_ORDER[i]
		var recipe: Dictionary = GameData.RECIPES[item_id]
		var card := Kit.card("normal", Vector2(326, 0))
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.gui_input.connect(_on_card_input.bind(i))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(row)
		var icon_box := PanelContainer.new()
		icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_box.custom_minimum_size = Vector2(52, 52)
		icon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var ibox_style := StyleBoxFlat.new()
		ibox_style.bg_color = Color(UiTheme.SURFACE_DEEP, 0.92)
		ibox_style.border_color = Color(ItemIcons.rarity_color(item_id), 0.72)
		ibox_style.set_border_width_all(1)
		ibox_style.set_corner_radius_all(5)
		ibox_style.set_content_margin_all(2)
		icon_box.add_theme_stylebox_override("panel", ibox_style)
		var icon := TextureRect.new()
		icon.texture = ItemIcons.texture_for(item_id)
		icon.custom_minimum_size = Vector2(46, 46)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = ItemIcons.filter_for(item_id)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_box.add_child(icon)
		row.add_child(icon_box)
		var inner := VBoxContainer.new()
		inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inner.add_theme_constant_override("separation", 3)
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(inner)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 6)
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(top)
		var number := Kit.label("%d" % (i + 1), UiTheme.FONT_SMALL, UiTheme.GOLD)
		top.add_child(number)
		_numbers.append(number)
		var title := Kit.label(str(recipe["name"]).split(" / ")[0], UiTheme.FONT_BODY + 1, UiTheme.TEXT, true)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(title)
		var tag := Kit.tag("", UiTheme.OK)
		top.add_child(tag)
		inner.add_child(Kit.label(str(recipe["info"]).split(" / ")[0], UiTheme.FONT_SMALL, UiTheme.TEXT_DIM))
		var cost := HBoxContainer.new()
		cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(cost)
		grid.add_child(card)
		_cards.append(card)
		_names.append(title)
		_tags.append(tag)
		_costs.append(cost)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", UiTheme.SPACE_M)
	body.add_child(foot)
	_chips = HBoxContainer.new()
	_chips.add_theme_constant_override("separation", UiTheme.SPACE_M)
	_chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_chips)
	var bag_button := Kit.button("Equipar · Tab", "secondary")
	bag_button.pressed.connect(_open_bag)
	foot.add_child(bag_button)
	_craft_button = Kit.button("Fabricar", "primary")
	_craft_button.pressed.connect(func() -> void: craft(selected))
	foot.add_child(_craft_button)
	_status = Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(_status)


## The tab a recipe shows in (processed materials get their own).
static func station_of(item: String) -> String:
	var recipe: Dictionary = GameData.RECIPES[item]
	if recipe.get("station", "") == "cooking":
		return "cooking"
	return "materials" if recipe.has("yield") else str(recipe.get("station", "workbench"))


## Global indices of the recipes in the tab showing, in order.
func _tab_indices() -> Array[int]:
	var found: Array[int] = []
	for i in GameData.RECIPE_ORDER.size():
		if station_of(GameData.RECIPE_ORDER[i]) == station:
			found.append(i)
	return found


func _show_station(which: String) -> void:
	station = which
	Kit.select_tab(_tabs, STATIONS.find(which))
	_subtitle.text = SUBTITLES[station]
	var n := 0
	for i in _cards.size():
		_cards[i].visible = station_of(GameData.RECIPE_ORDER[i]) == station
		if _cards[i].visible:
			n += 1
			_numbers[i].text = "%d" % n
	if station_of(GameData.RECIPE_ORDER[selected]) != station:
		for i in _cards.size():
			if _cards[i].visible:
				selected = i
				break
	if active:
		_refresh()


## Called by the player (call_group) when the workbench hold completes.
var _prefer := ""


func open_for(player: Node3D, prefer := "") -> void:
	if not player.is_multiplayer_authority():
		return
	_prefer = prefer
	_player = player
	_director = get_tree().get_first_node_in_group("director")
	set_open(true)


func _open_bag() -> void:
	var player := _player
	var director := _director
	set_open(false)
	if is_instance_valid(player) and director != null:
		var inv := get_parent().get_node_or_null("Inventory")
		if inv != null:
			inv.call("open_for", player, director)


func set_open(value: bool) -> void:
	active = value and _director != null and _player != null
	visible = active
	_opened_at = Time.get_ticks_msec() / 1000.0
	if _player != null and is_instance_valid(_player):
		_player.set("building", active)
	if active:
		# Open on the station you are standing at.
		var at_forge := bool(_director.call("near_craft_station", _player.global_position, "forge"))
		var at_bench := bool(_director.call("near_craft_station", _player.global_position, "workbench"))
		var at_alchemy := bool(_director.call("near_craft_station", _player.global_position, "alchemy"))
		_stash_sig = ""
		var first := "workbench" if at_bench else "forge" if at_forge else "alchemy" if at_alchemy else "workbench"
		if _prefer in STATIONS:
			first = _prefer
		_show_station(first)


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
	if station_of(item) != station:
		_show_station(station_of(item))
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
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode >= KEY_1 and event.keycode <= KEY_9:
		var in_tab := _tab_indices()
		if event.keycode - KEY_1 < in_tab.size():
			craft(in_tab[event.keycode - KEY_1])
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("attack"):
		craft(selected)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("ui_left"):
		var step := 1 if event.is_action_pressed("ui_right") else -1
		_show_station(STATIONS[posmod(STATIONS.find(station) + step, STATIONS.size())])
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("build_next") or event.is_action_pressed("build_prev"):
		_step_selection(1 if event.is_action_pressed("build_next") else -1)


func _step_selection(step: int) -> void:
	for n in GameData.RECIPE_ORDER.size():
		selected = posmod(selected + step, GameData.RECIPE_ORDER.size())
		if _cards[selected].visible:
			return


func _on_card_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if selected == index or event.double_click:
			craft(index)
		else:
			selected = index
			_refresh()
		accept_event()


func _process(_delta: float) -> void:
	if not active:
		return
	if not is_instance_valid(_player) or bool(_player.get("downed")) or not bool(_director.call("is_running")) \
			or not bool(_director.call("near_craft_station", _player.global_position)):
		set_open(false)
		return
	_refresh()


## Centered on screen at its own size, whatever the recipes make it.
func _center() -> void:
	_window.size = _window.get_combined_minimum_size()
	_window.global_position = ((get_viewport_rect().size - _window.size) * 0.5).floor()


func _refresh() -> void:
	var stash: Dictionary = _director.get("stash")
	var peer := int(_player.call("peer_id"))
	var cap := int(_director.call("stash_cap"))
	var sig := str(stash) + str(_director.get("gear").get(peer, []))
	var rebuild := sig != _stash_sig
	_stash_sig = sig
	var at_forge := bool(_director.call("near_craft_station", _player.global_position, "forge"))
	var forge_tab := _tabs.get_child(STATIONS.find("forge")) as Button
	forge_tab.text = "Forja" if at_forge else "Forja 🔒"
	var at_alchemy := bool(_director.call("near_craft_station", _player.global_position, "alchemy"))
	var at_bench := bool(_director.call("near_craft_station", _player.global_position, "workbench"))
	var alchemy_tab := _tabs.get_child(STATIONS.find("alchemy")) as Button
	alchemy_tab.text = "Poções" if at_alchemy else "Poções 🔒"
	var at_spit := bool(_director.call("near_craft_station", _player.global_position, "cooking"))
	(_tabs.get_child(STATIONS.find("cooking")) as Button).text = "Cozinha" if at_spit else "Cozinha 🔒"
	for i in _cards.size():
		var item: String = GameData.RECIPE_ORDER[i]
		var recipe: Dictionary = GameData.RECIPES[item]
		var owned: bool = not recipe.has("yield") and not recipe.get("consumable", false) and bool(_director.call("has_gear", peer, item))
		var locked: bool = (station_of(item) == "forge" and not at_forge) \
				or (station_of(item) == "alchemy" and not at_alchemy and not (recipe.get("also_at", "") == "workbench" and at_bench)) \
				or (station_of(item) == "cooking" and not at_spit)
		var state := "done" if owned else ("selected" if i == selected else ("locked" if locked else "normal"))
		_cards[i].add_theme_stylebox_override("panel", Kit.card_style(state))
		_names[i].add_theme_color_override("font_color", UiTheme.TEXT_MUTED if owned or locked else UiTheme.TEXT)
		var tag_label := _tags[i].get_child(0) as Label
		var yields: Dictionary = recipe.get("yield", {})
		_tags[i].visible = owned or locked or not yields.is_empty()
		if not yields.is_empty():
			var res: String = yields.keys()[0]
			tag_label.text = "+%d %s" % [int(yields[res]), Kit.resource_name(res).to_lower()]
			tag_label.add_theme_color_override("font_color", Kit.resource_color(res))
		else:
			tag_label.text = "✓ Fabricado" if owned else ("Precisa da bancada de poções" if station_of(item) == "alchemy" else "Precisa da forja")
			tag_label.add_theme_color_override("font_color", UiTheme.OK if owned else UiTheme.TEXT_MUTED)
		if rebuild:
			for child in _costs[i].get_children():
				child.queue_free()
			_costs[i].add_child(Kit.cost_line(recipe["cost"], {} if owned else stash))
	if rebuild:
		for child in _chips.get_children():
			child.queue_free()
		var shown := {}
		for item: String in GameData.RECIPE_ORDER:
			if station_of(item) == station:
				for res: String in GameData.RECIPES[item]["cost"]:
					shown[res] = true
				for res: String in GameData.RECIPES[item].get("yield", {}):
					shown[res] = true
		for res: String in GameData.RESOURCES:
			if shown.has(res):
				_chips.add_child(Kit.resource_chip(res, int(stash.get(res, 0)), -1 if res == "essence" else cap, true))
	_center.call_deferred()
	var problem := current_problem(GameData.RECIPE_ORDER[selected])
	_craft_button.disabled = not problem.is_empty()
	if problem.is_empty():
		_status.text = "1–9 escolher · J ou Fabricar · ←/→ estação · E, B ou Esc fechar"
		_status.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	else:
		_status.text = problem.split(" / ")[0]
		_status.add_theme_color_override("font_color", UiTheme.DANGER)

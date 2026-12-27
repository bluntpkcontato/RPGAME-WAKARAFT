extends Control
## Workbench menu, local to each player. The village smith opens it for gear
## and any fire opens it for potions. Tabs: Bancada (personal gear), Materiais (planks and
## leather for the group stash) and Forja. Everything is paid from the group
## stash. The number keys pick the n-th recipe of the tab showing; craft(index)
## takes the global GameData.RECIPE_ORDER index.
##   1-9 craft · click select (click again to craft) · J / X / Fabricar craft
##   ←/→ switch station · Tab steps through recipes
##   E, Esc, right click, walking away  close
## The host validates and pays (GameDirector.request_craft).

const GameData = preload("res://scripts/game/game_data.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const ItemIcons = preload("res://scripts/ui/item_icons.gd")

const STATIONS := ["workbench", "materials", "forge", "alchemy"]
const STATION_NAMES := {"workbench": "Bancada", "materials": "Materiais", "forge": "Forja", "alchemy": "Poções"}
const SUBTITLES := {
	"workbench": "Equipamento pessoal · pago pelo estoque do grupo",
	"materials": "Matéria processada · vai para o estoque do grupo",
	"forge": "Metal e armaduras · pago pelo estoque do grupo",
	"alchemy": "Poções na fogueira ou com a boticária · pagas pelo estoque do grupo",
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
var _chips: HFlowContainer
var _status: Label
var _craft_button: Button
var _detail_icon_box: PanelContainer
var _detail_kind: Label
var _detail_name: Label
var _detail_info: Label
var _detail_cost: VBoxContainer
var _detail_sig := ""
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
	_title = win["title"] as Label
	_window.custom_minimum_size = Vector2(780, 0)
	_window.mouse_filter = Control.MOUSE_FILTER_STOP
	Kit.modal_shade(self)
	add_child(_window)
	_subtitle = win["subtitle"] as Label

	var body: VBoxContainer = win["body"]
	_tabs = Kit.tabs(STATIONS.map(func(s: String) -> String: return STATION_NAMES[s]), 0)
	body.add_child(_tabs)
	for i in _tabs.get_child_count():
		var tab := _tabs.get_child(i) as Button
		tab.pressed.connect(_show_station.bind(STATIONS[i]))
		tab.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tab.add_theme_constant_override("icon_max_width", 12)
		tab.add_theme_color_override("icon_normal_color", UiTheme.TEXT_MUTED)

	# Left: the recipes of this station as compact rows. Right: the one under
	# the pointer (or selected), with the cost as have / need and the action.
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", UiTheme.SPACE_XL)
	body.add_child(columns)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(400, 360)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	columns.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 0)
	scroll.add_child(list)
	for i in GameData.RECIPE_ORDER.size():
		var item_id: String = GameData.RECIPE_ORDER[i]
		var recipe: Dictionary = GameData.RECIPES[item_id]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _row_style(false, false))
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.gui_input.connect(_on_card_input.bind(i))
		card.mouse_entered.connect(func() -> void: _show_detail(i))
		card.mouse_exited.connect(func() -> void: _show_detail(selected))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UiTheme.SPACE_S + 2)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(row)
		var number := Kit.figure("%d" % (i + 1), UiTheme.FONT_SMALL, UiTheme.TEXT_MUTED)
		number.custom_minimum_size.x = 14
		number.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(number)
		_numbers.append(number)
		row.add_child(_item_icon(item_id, 36))
		var inner := VBoxContainer.new()
		inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inner.add_theme_constant_override("separation", 1)
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(inner)
		var title := Kit.label(str(recipe["name"]).split(" / ")[0], UiTheme.FONT_BODY, UiTheme.TEXT, true)
		title.clip_text = true
		inner.add_child(title)
		var cost := HBoxContainer.new()
		cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(cost)
		var tag := Kit.tag("", UiTheme.OK)
		row.add_child(tag)
		list.add_child(card)
		_cards.append(card)
		_names.append(title)
		_tags.append(tag)
		_costs.append(cost)

	var detail := VBoxContainer.new()
	detail.custom_minimum_size.x = 300
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", UiTheme.SPACE_S)
	columns.add_child(detail)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", UiTheme.SPACE_M)
	detail.add_child(top)
	_detail_icon_box = _item_icon(GameData.RECIPE_ORDER[0], 64)
	top.add_child(_detail_icon_box)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	names.add_theme_constant_override("separation", 2)
	top.add_child(names)
	_detail_kind = Kit.eyebrow("")
	names.add_child(_detail_kind)
	_detail_name = Kit.heading("")
	_detail_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	names.add_child(_detail_name)
	_detail_info = Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	_detail_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(_detail_info)
	detail.add_child(Kit.Rule.new())
	detail.add_child(Kit.eyebrow("Custo · estoque do grupo"))
	_detail_cost = VBoxContainer.new()
	_detail_cost.add_theme_constant_override("separation", 4)
	detail.add_child(_detail_cost)
	var grow := Control.new()
	grow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.add_child(grow)
	_status = Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(_status)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", UiTheme.SPACE_S)
	actions.alignment = BoxContainer.ALIGNMENT_END
	detail.add_child(actions)
	var bag_button := Kit.button("Equipar · I", "secondary")
	bag_button.pressed.connect(_open_bag)
	actions.add_child(bag_button)
	_craft_button = Kit.button("Fabricar · J", "primary")
	_craft_button.pressed.connect(func() -> void: craft(selected))
	actions.add_child(_craft_button)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", UiTheme.SPACE_M)
	body.add_child(Kit.Rule.new())
	body.add_child(foot)
	foot.add_child(Kit.eyebrow("Estoque", UiTheme.TEXT_MUTED))
	_chips = HFlowContainer.new()
	_chips.add_theme_constant_override("h_separation", UiTheme.SPACE_M)
	_chips.add_theme_constant_override("v_separation", 4)
	_chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_chips)
	var hint := Kit.eyebrow("1–9 escolher · clique de novo, J ou Enter fabrica · ←/→ estação · E ou Esc fecha")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(hint)


func _row_style(on: bool, quiet: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = UiTheme.SURFACE_RAISED if on else Color(0, 0, 0, 0)
	box.border_color = UiTheme.LINE if on else UiTheme.LINE_FAINT
	box.border_width_bottom = 1
	box.border_width_left = 2 if on else 0
	if not on:
		box.border_color = UiTheme.LINE_FAINT
	box.content_margin_left = UiTheme.SPACE_S
	box.content_margin_right = UiTheme.SPACE_S
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	if quiet:
		box.bg_color = Color(0, 0, 0, 0)
	return box


func _item_icon(item_id: String, edge: float) -> PanelContainer:
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var style := StyleBoxFlat.new()
	style.bg_color = Color(UiTheme.SURFACE_DEEP, 0.92)
	style.border_color = UiTheme.LINE_FAINT
	style.set_border_width_all(1)
	style.set_corner_radius_all(UiTheme.RADIUS_S)
	style.set_content_margin_all(2)
	box.add_theme_stylebox_override("panel", style)
	var icon := TextureRect.new()
	icon.texture = ItemIcons.texture_for(item_id)
	icon.custom_minimum_size = Vector2.ONE * edge
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = ItemIcons.filter_for(item_id)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(icon)
	return box


## Right pane: the recipe under the pointer, else the selected one.
func _show_detail(index: int) -> void:
	if not active or _director == null:
		return
	var item: String = GameData.RECIPE_ORDER[index]
	var recipe: Dictionary = GameData.RECIPES[item]
	var problem := current_problem(item)
	var sig := "%d|%d|%s|%s" % [index, selected, _stash_sig, problem]
	if sig == _detail_sig:
		return
	_detail_sig = sig
	var icon := _detail_icon_box.get_child(0) as TextureRect
	icon.texture = ItemIcons.texture_for(item)
	icon.texture_filter = ItemIcons.filter_for(item)
	_detail_name.text = str(recipe["name"]).split(" / ")[0]
	var kind := str(STATION_NAMES.get(station_of(item), ""))
	if recipe.has("slot"):
		kind += " · grau %d" % int(recipe.get("tier", 1))
		if recipe.has("level"):
			kind += " · herói nv %d" % int(recipe["level"])
	_detail_kind.text = kind
	_detail_info.text = str(recipe["info"]).split(" / ")[0]
	var stash: Dictionary = _director.get("stash")
	for child in _detail_cost.get_children():
		child.queue_free()
	for res: String in recipe["cost"]:
		var need := int(recipe["cost"][res])
		var have := int(stash.get(res, 0))
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", UiTheme.SPACE_S)
		line.add_child(Kit.resource_mark(res, 11.0))
		var name_label := Kit.label(Kit.resource_name(res), UiTheme.FONT_SMALL, UiTheme.TEXT)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(name_label)
		line.add_child(Kit.figure("%d/%d" % [have, need], UiTheme.FONT_SMALL, UiTheme.TEXT_DIM if have >= need else UiTheme.DANGER))
		_detail_cost.add_child(line)
	var here := index == selected
	_craft_button.disabled = not problem.is_empty() or not here
	if problem.is_empty():
		_status.text = "Pronto para fabricar." if here else "Clique para escolher."
		_status.add_theme_color_override("font_color", UiTheme.OK if here else UiTheme.TEXT_MUTED)
	else:
		# Owning it is not a problem to warn about: say it quietly.
		var owned := problem.begins_with("Já fabricado")
		_status.text = ("Já está com você. Equipe pela mochila (I)." if owned else problem.split(" / ")[0])
		_status.add_theme_color_override("font_color", UiTheme.TEXT_MUTED if owned else UiTheme.DANGER)


## The tab a recipe shows in (processed materials get their own).
static func station_of(item: String) -> String:
	var recipe: Dictionary = GameData.RECIPES[item]
	return "materials" if recipe.has("yield") else str(recipe.get("station", "workbench"))


## Global indices of the recipes in the tab showing, in order.
func _tab_indices() -> Array[int]:
	var found: Array[int] = []
	for i in GameData.RECIPE_ORDER.size():
		if _in_tab(GameData.RECIPE_ORDER[i], station):
			found.append(i)
	return found


func _show_station(which: String) -> void:
	station = which
	Kit.select_tab(_tabs, STATIONS.find(which))
	_subtitle.text = SUBTITLES[station]
	_title.text = "Fabricação" if _allowed.is_empty() else str(TITLES[station])
	var n := 0
	for i in _cards.size():
		_cards[i].visible = _in_tab(GameData.RECIPE_ORDER[i], station)
		if _cards[i].visible:
			n += 1
			_numbers[i].text = "%d" % n
	if not _in_tab(GameData.RECIPE_ORDER[selected], station):
		for i in _cards.size():
			if _cards[i].visible:
				selected = i
				break
	if active:
		_refresh()


## Called by the player (call_group) when the workbench hold completes.
var _prefer := ""
## Abas permitidas: só as da estação clicada. Vazio = todas.
var _allowed: Array = []
var _title: Label

const TITLES := {"workbench": "Bancada", "materials": "Materiais", "forge": "Fornalha", "alchemy": "Caldeirão"}


func open_for(player: Node3D, prefer := "", allowed: Array = []) -> void:
	if not player.is_multiplayer_authority():
		return
	_prefer = prefer
	_allowed = allowed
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
		for i in _tabs.get_child_count():
			(_tabs.get_child(i) as Button).visible = _allowed.is_empty() or STATIONS[i] in _allowed
		_tabs.visible = _allowed.size() != 1
		_show_station(first)


## A receita aparece na aba? A cura também sai na bancada quando só ela está aberta.
func _in_tab(item: String, tab: String) -> bool:
	# arma feita para outra classe não aparece
	if _player != null and is_instance_valid(_player) and not GameData.weapon_usable(item, str(_player.get("class_id"))):
		return false
	if station_of(item) == tab:
		return true
	return tab == "workbench" and not _allowed.is_empty() and not "alchemy" in _allowed \
			and GameData.RECIPES[item].get("also_at", "") == "workbench"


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
	if not _in_tab(item, station):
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
	if event.is_action_pressed("ui_cancel") \
			or (event.is_action_pressed("interact") and not fresh) \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		set_open(false)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode >= KEY_1 and event.keycode <= KEY_9:
		var in_tab := _tab_indices()
		if event.keycode - KEY_1 < in_tab.size():
			craft(in_tab[event.keycode - KEY_1])
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("attack") or event.is_action_pressed("ui_accept"):
		craft(selected)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("ui_left"):
		var step := 1 if event.is_action_pressed("ui_right") else -1
		var tabs: Array = STATIONS.filter(func(s: String) -> bool: return _allowed.is_empty() or s in _allowed)
		_show_station(tabs[posmod(tabs.find(station) + step, tabs.size())])
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev") \
			or event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up"):
		_step_selection(1 if event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_down") else -1)
		_refresh()
		get_viewport().set_input_as_handled()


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


## Centered on screen at its own size, clamped so it never overflows the viewport.
func _center() -> void:
	var vp := get_viewport_rect().size
	var min_sz := _window.get_combined_minimum_size()
	_window.size = Vector2(minf(maxf(min_sz.x, 780.0), vp.x - 32.0), minf(min_sz.y, vp.y - 32.0))
	_window.global_position = ((vp - _window.size) * 0.5).floor()


func _refresh() -> void:
	var stash: Dictionary = _director.get("stash")
	var peer := int(_player.call("peer_id"))
	var cap := int(_director.call("stash_cap"))
	var sig := str(stash) + str(_director.get("gear").get(peer, []))
	var rebuild := sig != _stash_sig
	_stash_sig = sig
	var at_forge := bool(_director.call("near_craft_station", _player.global_position, "forge"))
	var forge_tab := _tabs.get_child(STATIONS.find("forge")) as Button
	_lock_tab(forge_tab, not at_forge)
	var at_alchemy := bool(_director.call("near_craft_station", _player.global_position, "alchemy"))
	var at_bench := bool(_director.call("near_craft_station", _player.global_position, "workbench"))
	var alchemy_tab := _tabs.get_child(STATIONS.find("alchemy")) as Button
	_lock_tab(alchemy_tab, not at_alchemy)
	for i in _cards.size():
		var item: String = GameData.RECIPE_ORDER[i]
		var recipe: Dictionary = GameData.RECIPES[item]
		var owned: bool = not recipe.has("yield") and not recipe.get("consumable", false) and bool(_director.call("owns_gear", peer, item))
		var locked: bool = (station_of(item) == "forge" and not at_forge) \
				or (station_of(item) == "alchemy" and not at_alchemy and not (recipe.get("also_at", "") == "workbench" and at_bench))
		var state := "done" if owned else ("selected" if i == selected else ("locked" if locked else "normal"))
		_cards[i].add_theme_stylebox_override("panel", _row_style(state == "selected", false))
		_names[i].add_theme_color_override("font_color", UiTheme.TEXT_MUTED if owned or locked else UiTheme.TEXT)
		_numbers[i].add_theme_color_override("font_color", UiTheme.ACCENT if i == selected else UiTheme.TEXT_MUTED)
		var tag_label := _tags[i].get_child(0) as Label
		var yields: Dictionary = recipe.get("yield", {})
		_tags[i].visible = owned or locked or not yields.is_empty()
		if not yields.is_empty():
			var res: String = yields.keys()[0]
			tag_label.text = "+%d %s" % [int(yields[res]), Kit.resource_name(res).to_lower()]
			tag_label.add_theme_color_override("font_color", Kit.resource_color(res))
		else:
			tag_label.text = "Feito" if owned else ("Fogueira" if station_of(item) == "alchemy" else "Forja")
			tag_label.add_theme_color_override("font_color", UiTheme.OK if owned else UiTheme.TEXT_MUTED)
		if rebuild:
			for child in _costs[i].get_children():
				child.queue_free()
			if not owned:
				_costs[i].add_child(Kit.cost_line(recipe["cost"], stash))
	if rebuild:
		for child in _chips.get_children():
			child.queue_free()
		var shown := {}
		var sel_item: String = GameData.RECIPE_ORDER[selected]
		for res: String in GameData.RECIPES[sel_item]["cost"]:
			shown[res] = true
		for res: String in GameData.RECIPES[sel_item].get("yield", {}):
			shown[res] = true
		for base_res: String in ["wood", "stone", "copper", "iron", "crystal", "essence", "gold"]:
			if shown.size() >= 8:
				break
			shown[base_res] = true
		for res: String in GameData.RESOURCES:
			if shown.has(res):
				_chips.add_child(Kit.resource_chip(res, int(stash.get(res, 0)), -1 if res == "essence" else cap, true))
	_center.call_deferred()
	var hovered := -1
	for i in _cards.size():
		if _cards[i].visible and _cards[i].get_global_rect().has_point(_cards[i].get_global_mouse_position()):
			hovered = i
	_show_detail(hovered if hovered >= 0 else selected)


## Locked stations keep their name and get a small lock glyph.
func _lock_tab(tab: Button, locked: bool) -> void:
	tab.icon = Kit.line_icon("lock") if locked else null
	tab.tooltip_text = "Fique perto dessa estação para usá-la" if locked else ""

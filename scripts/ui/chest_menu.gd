extends Control
## O baú do Ivo: mochila de um lado, baú do outro. Clique passa o item para o outro lado; em pilha,
## Shift passa 10 e Ctrl passa 1. O cartão ao lado mostra a peça vestida e compara com a em uso. Esc, botão direito ou sair de perto fecham.

const Data = preload("res://scripts/game/game_data.gd")
const Chest = preload("res://scripts/game/chest.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const ItemIcons = preload("res://scripts/ui/item_icons.gd")
const ItemCard = preload("res://scripts/ui/item_card.gd")
const Trade = preload("res://scripts/game/gear_trade.gd")
const CELL := 58
const COLUMNS := 6
const FILTERS := [["all", "Tudo / All"], ["weapons", "Armas / Weapons"], ["armor", "Armaduras / Armor"], ["mats", "Materiais / Materials"], ["cons", "Poções / Potions"]]
const HINT := "Clique passa tudo · Shift passa 10 · Ctrl passa 1 / Click moves all · Shift moves 10 · Ctrl moves 1"

var active := false
var _director: Node
var _player: Node3D
var _anchor := Vector3.ZERO
var _sig := 0
var _window: PanelContainer
var _bag_title: Label
var _chest_title: Label
var _bag: GridContainer
var _chest: GridContainer
var _about: Label
var _store_all: Button
var _store_gear: Button
var _card: ItemCard
var _filter := "all"
var _filter_row: HBoxContainer


func _ready() -> void:
	add_to_group("chest_menu")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var win: Dictionary = Kit.window("Baú do viajante / Traveler's chest", "O mesmo baú na vila, no porto e na neve / The same chest in the village, harbor and snow")
	_window = win["root"]
	_window.mouse_filter = Control.MOUSE_FILTER_STOP
	Kit.modal_shade(self)
	add_child(_window)
	var body: VBoxContainer = win["body"]
	_filter_row = Kit.tabs(FILTERS.map(func(row: Array) -> String: return row[1]), 0)
	body.add_child(_filter_row)
	for i in FILTERS.size():
		(_filter_row.get_child(i) as Button).pressed.connect(show_filter.bind(FILTERS[i][0]))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", UiTheme.SPACE_XL)
	body.add_child(columns)
	var left := _side(columns)
	_bag_title = left[0]
	_bag = left[1]
	columns.add_child(VSeparator.new())
	var right := _side(columns)
	_chest_title = right[0]
	_chest = right[1]
	_card = ItemCard.new()
	_card.name = "ItemCard"
	columns.add_child(_card)
	_about = Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	_about.name = "About"
	_about.custom_minimum_size.y = 24
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	body.add_child(_about)
	body.add_child(Kit.Rule.new())
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", UiTheme.SPACE_S)
	body.add_child(actions)
	_store_all = Kit.button("Guardar todos os materiais / Store all materials")
	_store_all.name = "StoreAll"
	_store_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_store_all.pressed.connect(func() -> void: _director.get("chest").rpc_id(1, "request_store_materials"))
	actions.add_child(_store_all)
	_store_gear = Kit.button("Guardar peças sem uso / Store unused gear")
	_store_gear.name = "StoreGear"
	_store_gear.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_store_gear.pressed.connect(func() -> void: _director.get("chest").rpc_id(1, "request_store_gear"))
	actions.add_child(_store_gear)
	var leave := Kit.button("Fechar / Close", "secondary")
	leave.pressed.connect(close)
	actions.add_child(leave)
	visible = false


func _side(parent: Container) -> Array:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UiTheme.SPACE_S)
	parent.add_child(column)
	var title := Kit.label("", UiTheme.FONT_BODY + 1, UiTheme.TEXT, true)
	column.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(COLUMNS * (CELL + 6) + 10, 6 * (CELL + 6))
	column.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)
	return [title, grid]


func open_for(player: Node3D) -> void:
	if not player.is_multiplayer_authority():
		return
	_player = player
	_director = get_tree().get_first_node_in_group("director")
	_anchor = player.global_position
	_sig = 0
	_set_open(true)
	_card.setup(_director, player)
	_refresh()


func show_filter(id: String) -> void:
	_filter = id
	_sig = 0
	for i in FILTERS.size():
		if FILTERS[i][0] == id:
			Kit.select_tab(_filter_row, i)
	_refresh()


static func kind_of(item: String) -> String:
	if Data.RESOURCES.has(item):
		return "mats"
	if item in Data.CONSUMABLES:
		return "cons"
	return "weapons" if Data.RECIPES.get(item, {}).get("slot", "") in ["weapon", "shield"] else "armor"


## Só o filtro escolhido; peças por vaga e, em cada uma, da mais forte para a mais fraca.
func _sorted(items: Array) -> Array:
	var out := items.filter(func(e: Array) -> bool: return _filter == "all" or kind_of(e[0]) == _filter)
	var gear := out.filter(func(e: Array) -> bool: return Trade.is_piece(e[0]))
	gear.sort_custom(func(a: Array, b: Array) -> bool:
		var sa := Data.GEAR_SLOTS.find(Data.RECIPES[a[0]]["slot"])
		var sb := Data.GEAR_SLOTS.find(Data.RECIPES[b[0]]["slot"])
		if sa != sb:
			return sa < sb
		var la := Data.gear_level(a[0])
		var lb := Data.gear_level(b[0])
		return la > lb if la != lb else str(a[0]) < str(b[0]))
	return gear + out.filter(func(e: Array) -> bool: return not Trade.is_piece(e[0]))


func close() -> void:
	_set_open(false)


func _set_open(value: bool) -> void:
	active = value and _director != null and _player != null
	visible = active
	if is_instance_valid(_player):
		_player.set("building", active)


func _process(_delta: float) -> void:
	if not active:
		return
	if not is_instance_valid(_player) or bool(_player.get("downed")) or not bool(_director.call("is_running")) \
			or _player.global_position.distance_to(_anchor) > 3.0:
		close()
		return
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if active and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("inventory") \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)):
		close()
		get_viewport().set_input_as_handled()


## O que está na mochila e pode interessar ao baú: [[item, quantos], ...]. Peça em uso não aparece.
func bag_items() -> Array:
	var peer: int = _player.call("peer_id")
	var out := []
	var stash: Dictionary = _director.get("stash")
	for res: String in Data.RESOURCES:
		if not res in Data.BAG_FREE and int(stash.get(res, 0)) > 0:
			out.append([res, int(stash[res])])
	var pouch: Dictionary = _director.get("survival").call("status", peer)
	for item: String in Data.CONSUMABLES:
		if int(pouch.get(item, 0)) > 0:
			out.append([item, int(pouch[item])])
	for item: String in _director.get("gear").get(peer, []):
		var slot := str(Data.RECIPES.get(item, {}).get("slot", ""))
		if (slot in ["weapon", "shield"] or Data.ARMOR_FIELDS.has(slot)) and _director.call("equipped_item", peer, slot) != item \
				and _director.call("equipped_item", peer, "shield") != item:
			out.append([item, 1])
	return out


func chest_items() -> Array:
	var chest: Dictionary = _director.get("chest").call("of", int(_player.call("peer_id")))
	var out := []
	for res: String in Data.RESOURCES:
		if chest["mats"].has(res):
			out.append([res, int(chest["mats"][res])])
	for item: String in Data.CONSUMABLES:
		if chest["cons"].has(item):
			out.append([item, int(chest["cons"][item])])
	for item: String in chest["gear"]:
		out.append([item, 1])
	return out


func _refresh() -> void:
	if not active:
		return
	var mine := bag_items()
	var kept := chest_items()
	var peer := int(_player.call("peer_id"))
	var sig := hash([mine, kept, _director.call("bag_slots"), _director.get("gear_trade").call("of", peer)["locked"], _director.get("equipped_gear").get(peer, {})])
	if sig == _sig:
		return
	_sig = sig
	var used: int = _director.call("bag_used")
	var slots: int = _director.call("bag_slots")
	_bag_title.text = "Mochila · %d/%d materiais / Backpack · %d/%d materials" % [used, slots, used, slots]
	_chest_title.text = "Baú · %d/%d / Chest · %d/%d" % [kept.size(), Chest.SLOTS, kept.size(), Chest.SLOTS]
	_store_all.disabled = used == 0
	_store_gear.disabled = not mine.any(func(e: Array) -> bool: return Trade.is_piece(e[0]))
	_card.refresh()
	_about.text = HINT
	_fill(_bag, _sorted(mine), true, COLUMNS * 6)
	_fill(_chest, _sorted(kept), false, Chest.SLOTS if _filter == "all" else COLUMNS * 6)
	_center.call_deferred()


func _fill(grid: GridContainer, items: Array, into: bool, cells: int) -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	for entry: Array in items:
		grid.add_child(_cell(entry[0], entry[1], into))
	for i in range(items.size(), cells):
		var hole := PanelContainer.new()
		hole.custom_minimum_size = Vector2.ONE * CELL
		hole.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hole.add_theme_stylebox_override("panel", _style(Color(UiTheme.SURFACE_DEEP, 0.55), UiTheme.LINE_FAINT))
		grid.add_child(hole)


func _style(fill: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(UiTheme.RADIUS_S)
	return box


static func title_of(item: String) -> String:
	return str((Data.RESOURCES[item] if Data.RESOURCES.has(item) else Data.RECIPES.get(item, {})).get("name", item))


func _cell(item: String, count: int, into: bool) -> Button:
	var cell := Button.new()
	cell.name = item
	cell.custom_minimum_size = Vector2.ONE * CELL
	cell.focus_mode = Control.FOCUS_ALL
	var idle := _style(Color(UiTheme.SURFACE_DEEP, 0.92), UiTheme.LINE_SOFT)
	var lit := _style(UiTheme.SURFACE_RAISED, UiTheme.BONE)
	for state: String in ["normal", "disabled"]:
		cell.add_theme_stylebox_override(state, idle)
	for state: String in ["hover", "pressed", "hover_pressed", "focus"]:
		cell.add_theme_stylebox_override(state, lit)
	var icon: Control
	if Data.RESOURCES.has(item):
		icon = CenterContainer.new()
		icon.add_child(Kit.resource_mark(item, 21.0))
	else:
		var art := TextureRect.new()
		art.texture = ItemIcons.texture_for(item)
		art.texture_filter = ItemIcons.filter_for(item)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon = art
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(icon)
	var badge := "×%d" % count if count > 1 or not Data.RECIPES.has(item) or Data.CONSUMABLES.has(item) else ""
	var upgrade := int(_director.call("item_upgrade", int(_player.call("peer_id")), item)) if badge.is_empty() else 0
	if upgrade > 0:
		badge = "+%d" % upgrade
	if not badge.is_empty():
		var number := Kit.figure(badge, 12, UiTheme.TEXT)
		number.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		number.offset_left = -40
		number.offset_right = -4
		number.offset_top = -19
		number.offset_bottom = -2
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		number.mouse_filter = Control.MOUSE_FILTER_IGNORE
		number.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		number.add_theme_constant_override("outline_size", 4)
		cell.add_child(number)
	if Trade.is_piece(item):
		var peer := int(_player.call("peer_id"))
		var stripe := ColorRect.new()
		stripe.color = ItemIcons.rarity_color(item)
		stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stripe.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		stripe.offset_left = 2
		stripe.offset_right = 20
		stripe.offset_top = -4
		stripe.offset_bottom = -2
		cell.add_child(stripe)
		if Data.weapon_usable(item, str(_player.get("class_id"))) and ItemCard.better(_director, peer, item):
			_corner(cell, "▲", UiTheme.OK, Control.PRESET_TOP_RIGHT)
		if _director.get("gear_trade").call("locked", peer, item):
			_corner(cell, "■", UiTheme.WARN, Control.PRESET_TOP_LEFT)
	var tell := func() -> void:
		_card.show_item(item)
		var problem := _problem(item, into)
		var verb := ["Guardar", "Store"] if into else ["Retirar", "Take"]
		var names := title_of(item).split(" / ")
		_about.text = "%s · %s / %s · %s" % [names[0], problem.get_slice(" / ", 0), names[-1], problem.get_slice(" / ", 1)] if not problem.is_empty() \
				else "%s: %s ×%d / %s: %s ×%d" % [verb[0], names[0], count, verb[1], names[-1], count]
		_about.add_theme_color_override("font_color", UiTheme.WARN if not problem.is_empty() else UiTheme.TEXT)
	var hush := func() -> void:
		_about.text = HINT
		_about.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	cell.mouse_entered.connect(tell)
	cell.focus_entered.connect(tell)
	cell.mouse_exited.connect(hush)
	cell.pressed.connect(func() -> void:
		var amount := 1 if Input.is_key_pressed(KEY_CTRL) else (10 if Input.is_key_pressed(KEY_SHIFT) else count)
		if _problem(item, into).is_empty():
			_director.get("chest").rpc_id(1, "request_move", item, mini(amount, count), into)
		else:
			tell.call())
	return cell


## Marca no canto da peça: ▲ melhor que a em uso, ■ protegida.
func _corner(cell: Button, text: String, color: Color, corner: Control.LayoutPreset) -> void:
	var mark := Kit.label(text, 12, color)
	mark.set_anchors_and_offsets_preset(corner, Control.PRESET_MODE_MINSIZE, 3)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	mark.add_theme_constant_override("outline_size", 4)
	cell.add_child(mark)


func _problem(item: String, into: bool) -> String:
	return _director.get("chest").call("store_problem" if into else "take_problem", int(_player.call("peer_id")), item)


func _center() -> void:
	_window.size = _window.get_combined_minimum_size()
	_window.global_position = ((get_viewport_rect().size - _window.size) * 0.5).floor()

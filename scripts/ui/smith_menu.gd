extends Control
## O ferreiro: uma missão por peça de armadura. Mostra o que falta, onde achar,
## forja quando dá e deixa acompanhar uma peça na tela. Esc, botão direito ou
## sair de perto fecham.

const Data = preload("res://scripts/game/game_data.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Style = preload("res://scripts/ui/front_style.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const ItemIcons = preload("res://scripts/ui/item_icons.gd")

var active := false
## Peça acompanhada pelo jogador local ("" = nenhuma); o HUD mostra o que falta.
## Peça encomendada; mora no progresso do personagem e entra no diário como missão.
var tracked: String:
	get:
		if _director == null or not is_inside_tree():
			return ""
		return str(_director.get("progress").get(multiplayer.get_unique_id(), {}).get("forge_goal", ""))
	set(value):
		if _director != null and is_inside_tree():
			_director.get("quests").rpc_id(1, "request_journal", "forge", value)

var _director: Node
var _player: Node3D
var _anchor := Vector3.ZERO
var _set := "couro"
var _item := "leather_helm"
var _sig := ""
var _window: PanelContainer
var _tabs := {}
var _title: Label
## Bancada do ferreiro com quem se fala: "smith" (Bruno) ou uma de Data.REGIONAL_SMITHS.
var _post := "smith"
var _list: VBoxContainer
var _icon: TextureRect
var _name: Label
var _bonus: Label
var _needs: VBoxContainer
var _status: Label
var _forge: Button
var _track: Button


func _ready() -> void:
	add_to_group("smith_menu")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var win: Dictionary = Kit.window("Bruno, o Ferreiro / Bruno the Smith", "Junte o material e eu forjo a peça / Bring the material and I forge the piece")
	_window = win["root"]
	_title = win["title"]
	_window.custom_minimum_size = Vector2(780, 0)
	_window.mouse_filter = Control.MOUSE_FILTER_STOP
	Kit.modal_shade(self)
	add_child(_window)
	var body: VBoxContainer = win["body"]
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", UiTheme.SPACE_S)
	tabs.add_theme_constant_override("v_separation", UiTheme.SPACE_XS)
	body.add_child(tabs)
	# o set do lugar vem primeiro: é a novidade dali
	var order: Array = Data.SETS.keys().filter(func(id: String) -> bool: return Data.SETS[id].has("smith"))
	order.append_array(Data.SETS.keys().filter(func(id: String) -> bool: return not Data.SETS[id].has("smith")))
	for set_id: String in order:
		if Data.SETS[set_id].get("quest_only", false):
			continue
		var tab := Style.button("Set %s / %s set" % [str(Data.SETS[set_id]["name"]).get_slice(" / ", 0), str(Data.SETS[set_id]["name"]).get_slice(" / ", 1)], "secondary", 32)
		Style.style_chip(tab, false)
		tab.name = set_id
		tab.pressed.connect(show_set.bind(set_id))
		tabs.add_child(tab)
		_tabs[set_id] = tab
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", UiTheme.SPACE_XL)
	body.add_child(columns)
	_list = VBoxContainer.new()
	_list.custom_minimum_size.x = 370
	_list.add_theme_constant_override("separation", UiTheme.SPACE_XS)
	columns.add_child(_list)
	var detail := VBoxContainer.new()
	detail.custom_minimum_size.x = 340
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", UiTheme.SPACE_S)
	columns.add_child(detail)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", UiTheme.SPACE_M)
	detail.add_child(head)
	_icon = _icon_rect(72)
	head.add_child(_icon)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(titles)
	_name = Kit.label("", UiTheme.FONT_BODY + 2, UiTheme.TEXT, true)
	titles.add_child(_name)
	_bonus = Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	titles.add_child(_bonus)
	detail.add_child(Kit.eyebrow("Traga / Bring"))
	_needs = VBoxContainer.new()
	detail.add_child(_needs)
	_status = Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(_status)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", UiTheme.SPACE_S)
	detail.add_child(actions)
	_forge = Kit.button("Forjar / Forge")
	_forge.pressed.connect(func() -> void: _director.rpc_id(1, "request_craft", _item))
	actions.add_child(_forge)
	_track = Kit.button("Acompanhar / Track", "accent")
	_track.pressed.connect(toggle_track)
	actions.add_child(_track)
	body.add_child(Kit.Rule.new())
	var bottom_actions := HBoxContainer.new()
	bottom_actions.add_theme_constant_override("separation", UiTheme.SPACE_S)
	body.add_child(bottom_actions)
	var bench := Kit.button("Armas, ferramentas e materiais / Weapons, tools and materials", "secondary")
	bench.name = "Bench"
	bench.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bench.pressed.connect(_open_bench)
	bottom_actions.add_child(bench)
	var upgrade_btn := Kit.button("Aprimorar (+1–+5) & Encantar / Upgrade & Enchant", "accent")
	upgrade_btn.name = "UpgradeButton"
	upgrade_btn.pressed.connect(_open_upgrade)
	bottom_actions.add_child(upgrade_btn)
	visible = false


## Chamado pelo jogador (call_group) ao falar com o ferreiro.
func open_for(player: Node3D) -> void:
	if not player.is_multiplayer_authority():
		return
	_player = player
	_director = get_tree().get_first_node_in_group("director")
	_anchor = player.global_position
	_sig = ""
	_set_open(true)
	_post = "smith"
	for station: String in Data.REGIONAL_SMITHS:
		if bool(_director.call("near_craft_station", _anchor, station)):
			_post = station
	_title.text = str(Data.REGIONAL_SMITHS[_post]["name"] if _post != "smith" else "Bruno, o Ferreiro / Bruno the Smith")
	for set_id: String in _tabs:
		(_tabs[set_id] as Button).visible = _forges(set_id)
	var goal := tracked if not tracked.is_empty() and Data.RECIPES[tracked].has("set") and _forges(str(Data.RECIPES[tracked]["set"])) else ""
	if not goal.is_empty():
		show_set(str(Data.RECIPES[goal]["set"]))
		select(goal)
	elif _post != "smith":
		for set_id: String in _tabs:
			if Data.SETS[set_id].get("smith", "") == _post:
				show_set(set_id)
	else:
		show_set(_set if _forges(_set) else "couro")


## Este ferreiro sabe fazer o set?
func _forges(set_id: String) -> bool:
	return str(Data.SETS[set_id].get("smith", _post)) == _post


func show_set(set_id: String) -> void:
	_set = set_id
	_sig = ""
	var pieces := pieces_of(set_id)
	select(pieces[0] if not _item in pieces else _item)


func select(item: String) -> void:
	_item = item
	_sig = ""
	_refresh()


func toggle_track() -> void:
	tracked = "" if tracked == _item else _item
	_sig = ""
	_refresh()


func close() -> void:
	_set_open(false)


static func pieces_of(set_id: String) -> Array[String]:
	var out: Array[String] = []
	for slot: String in Data.ARMOR_FIELDS:
		for item: String in Data.slot_items(slot):
			if Data.RECIPES[item].get("set", "") == set_id:
				out.append(item)
	return out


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
		_set_open(false)
		return
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if active and (event.is_action_pressed("ui_cancel") \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)):
		_set_open(false)
		get_viewport().set_input_as_handled()


func _open_bench() -> void:
	var player := _player
	_set_open(false)
	get_tree().call_group("craft_menu", "open_for", player, "forge", ["forge", "workbench", "materials"])


func _open_upgrade() -> void:
	var player := _player
	_set_open(false)
	get_tree().call_group("upgrade_menu", "open_for", player)


func _refresh() -> void:
	if not active:
		return
	var peer: int = _player.call("peer_id")
	var stash: Dictionary = _director.get("stash")
	var sig := "%s%s%s%s%s%s" % [_director.call("set_lock", _set, peer), _item, tracked, stash, _director.get("gear").get(peer, []), _director.call("level_of", peer)]
	if sig == _sig:
		return
	_sig = sig
	for set_id: String in _tabs:
		Style.style_chip(_tabs[set_id] as Button, set_id == _set)
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for item: String in pieces_of(_set):
		_list.add_child(_row(item, peer, stash))

	var recipe: Dictionary = Data.RECIPES[_item]
	_icon.texture = ItemIcons.texture_for(_item)
	_icon.texture_filter = ItemIcons.filter_for(_item)
	_name.text = str(recipe["name"])
	_bonus.text = str(recipe["info"])
	for child in _needs.get_children():
		_needs.remove_child(child)
		child.queue_free()
	var owned: bool = _director.call("has_gear", peer, _item)
	for res: String in recipe["cost"]:
		var need := int(recipe["cost"][res])
		var have := int(stash.get(res, 0))
		var block := VBoxContainer.new()
		block.add_theme_constant_override("separation", 0)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", UiTheme.SPACE_S)
		line.add_child(Kit.resource_mark(res, 12.0))
		var label := Kit.label(str(Data.RESOURCES[res]["name"]), UiTheme.FONT_SMALL, UiTheme.TEXT)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(label)
		line.add_child(Kit.figure("%d/%d" % [mini(have, need), need], UiTheme.FONT_SMALL, UiTheme.OK if have >= need or owned else UiTheme.DANGER))
		block.add_child(line)
		block.add_child(Kit.label("   " + str(Data.SOURCES.get(res, "")), UiTheme.FONT_CAPTION, UiTheme.TEXT_MUTED))
		_needs.add_child(block)
	var problem: String = _director.call("craft_problem", peer, _item, _player.global_position)
	_forge.disabled = not problem.is_empty()
	_track.visible = not owned
	_track.text = "Parar de acompanhar / Stop tracking" if tracked == _item else "Acompanhar / Track"
	if owned:
		_status.text = "Já é sua: vista pela mochila (I). / Yours already: wear it from the bag (I)."
		if tracked == _item:
			tracked = ""
	else:
		_status.text = "Pronto para forjar. / Ready to forge." if problem.is_empty() else problem
	_center.call_deferred()


func _row(item: String, peer: int, stash: Dictionary) -> Button:
	var recipe: Dictionary = Data.RECIPES[item]
	var owned: bool = _director.call("has_gear", peer, item)
	var have := 0
	var need := 0
	for res: String in recipe["cost"]:
		need += int(recipe["cost"][res])
		have += mini(int(stash.get(res, 0)), int(recipe["cost"][res]))
	var state := "Feita / Done" if owned else ("Pronta! / Ready!" if have >= need else "%d%%" % floori(100.0 * have / need))
	var locked: bool = not owned and not str(_director.call("set_lock", _set, peer)).is_empty()
	if locked:
		state = "Bloqueada / Locked"
	var active_row := item == _item
	var button := Button.new()
	button.name = item
	button.custom_minimum_size.y = 52
	button.focus_mode = Control.FOCUS_ALL
	var bg := Color("#361513", 0.96) if active_row else Color(UiTheme.SURFACE_DEEP, 0.9)
	var border := UiTheme.PARCHMENT if active_row else UiTheme.LINE_SOFT
	var sb := Style.box(bg, border, 1, 3, 0)
	if active_row:
		sb.border_width_left = 3
	var hover := sb.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.10)
	hover.border_color = UiTheme.BONE
	for pair: Array in [["normal", sb], ["hover", hover], ["pressed", hover], ["hover_pressed", hover], ["focus", hover], ["disabled", sb]]:
		button.add_theme_stylebox_override(pair[0], pair[1])
	button.pressed.connect(select.bind(item))
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_right = -12
	row.offset_top = 4
	row.offset_bottom = -4
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", UiTheme.SPACE_S + 2)
	button.add_child(row)
	var icon := _icon_rect(40)
	icon.texture = ItemIcons.texture_for(item)
	icon.texture_filter = ItemIcons.filter_for(item)
	row.add_child(icon)
	var title := Kit.label(str(recipe["name"]), UiTheme.FONT_BODY, UiTheme.TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(title)
	var tag := Kit.label(state, UiTheme.FONT_SMALL, UiTheme.OK if owned or (have >= need and not locked) else UiTheme.TEXT_DIM)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(tag)
	return button


func _icon_rect(edge: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2.ONE * edge
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _center() -> void:
	_window.size = _window.get_combined_minimum_size()
	_window.global_position = ((get_viewport_rect().size - _window.size) * 0.5).floor()

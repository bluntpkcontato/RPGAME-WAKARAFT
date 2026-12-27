extends Control
## Backpack & equipment window (I).
## Left: the hero in 3D with the worn slots around it and the tools below;
## clicking a slot shows every piece of it (owned ones can be worn).
## Right: the bag (group materials, expandable with gold), consumables, crafted
## gear, an inspector with Equip/Use, and the class technique.
## Texts are "PT / EN" pairs; PairTranslation shows one side.

const Data = preload("res://scripts/game/game_data.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Style = preload("res://scripts/ui/front_style.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const ItemIcons = preload("res://scripts/ui/item_icons.gd")
const PairTranslation = preload("res://scripts/core/pair_translation.gd")
const CreatedHero = preload("res://scripts/player/created_hero_visual.gd")
const SPARKLES = preload("res://assets/third_party/tabler/sparkles.svg")
const Pets = preload("res://scripts/game/pets.gd")
const PET_ART := "res://assets/ui/pets/%s.png"
const SEP := " / "

var _director: Node
var _player: Node3D
var _survival: Node
var _name: Label
## slot -> {"icon", "title", "bonus", "buttons": Array[Button], "items": Array[String]}
var _slots := {}
## Armor strip in tier order (0 = clothes); kept under this name for the tests.
var _armor_buttons: Array[Button] = []
var _totals: Label
## Consumables (potions, first aid). Gear the hero crafted is in _gear_grid.
var _grid: GridContainer
var _gear_grid: GridContainer
var _gear_empty: Label
var _detail_compare: Label
## Entries of the last refresh by id, and what is worn, for the inspector.
var _entries := {}
var _worn := {}
var _detail_icon: TextureRect
var _detail_name: Label
var _detail_kind: Label
var _detail_desc: Label
var _detail_action: Button
## Largar no chão: um, ou a pilha toda (também arrastando para fora da janela).
var _drop_one: Button
var _drop_all: Button
var _panel: PanelContainer
var _detail_left: Button      # Guardião: espada na vaga do escudo (duas espadas)
var _technique_name: Label
var _technique_detail: Label
var _learn: Button
var _selected_id := ""
var _cache: Array = []
var _doll: Node3D
var _doll_key := ""
var _open_slot := "armor"
## slot -> a fileira de peças daquela vaga (só a aberta aparece)
var _strips := {}
var _bag_grid: GridContainer
var _bag_title: Label
var _expand: Button
var _pets_title: Label
var _pet_buttons := {}      # id -> botão do bichinho
var _right_tabs: HBoxContainer
var _right_pages: Array[Control] = []
var _right_tab := 0
var _gold_value: Label
var _sets_flow: HFlowContainer
var _slot_drawer_title: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(UiTheme.CHARCOAL, 0.62)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var win: Dictionary = Kit.window("Mochila & Equipamento / Backpack & Gear", "")
	var panel: PanelContainer = win["root"]
	panel.custom_minimum_size.x = minf(1000.0, get_viewport_rect().size.x - 24.0)
	center.add_child(panel)
	_panel = panel
	var body: VBoxContainer = win["body"]
	body.add_theme_constant_override("separation", UiTheme.SPACE_S)

	var header := (win["title"] as Label).get_parent() as HBoxContainer
	_name = _label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_name)
	var powers := Kit.button("Poderes · P / Powers · P", "accent")
	powers.pressed.connect(_open_powers)
	header.add_child(powers)
	var close := Kit.button("Fechar · I / Close · I", "secondary")
	close.pressed.connect(close_inventory)
	header.add_child(close)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", UiTheme.SPACE_L)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.custom_minimum_size.y = minf(425.0, get_viewport_rect().size.y - 275.0)
	body.add_child(columns)

	# --- Coluna esquerda: herói 3D + vagas equipadas + gaveta destacada da vaga ---
	var left := _card(columns, 420)
	left.add_theme_constant_override("separation", UiTheme.SPACE_XS + 2)
	var doll_row := HBoxContainer.new()
	doll_row.add_theme_constant_override("separation", UiTheme.SPACE_S)
	left.add_child(doll_row)
	var side_a := _slot_column(doll_row)
	_build_doll(doll_row)
	var side_b := _slot_column(doll_row)
	var tools := HBoxContainer.new()
	tools.alignment = BoxContainer.ALIGNMENT_CENTER
	tools.add_theme_constant_override("separation", UiTheme.SPACE_S)
	left.add_child(tools)

	var drawer := PanelContainer.new()
	drawer.add_theme_stylebox_override("panel", Kit.card_style("selected"))
	left.add_child(drawer)
	var drawer_box := VBoxContainer.new()
	drawer_box.add_theme_constant_override("separation", 4)
	drawer.add_child(drawer_box)
	_slot_drawer_title = Kit.eyebrow("Peças da vaga selecionada / Selected slot pieces", UiTheme.PARCHMENT)
	drawer_box.add_child(_slot_drawer_title)
	var strip_holder := VBoxContainer.new()
	drawer_box.add_child(strip_holder)
	for slot: String in Data.GEAR_SLOTS:
		var home: Container = side_a if slot in ["helm", "armor", "bottom"] else side_b if slot in ["gloves", "feet", "weapon"] else tools
		_build_slot(home, strip_holder, slot)

	var totals_card := PanelContainer.new()
	totals_card.add_theme_stylebox_override("panel", Kit.card_style("normal"))
	left.add_child(totals_card)
	_totals = _label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	_totals.add_theme_font_override("font", UiTheme.label_font())
	_totals.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	totals_card.add_child(_totals)

	columns.add_child(VSeparator.new())

	# --- Coluna direita: 3 abas limpas (Armaduras & Armas | Mochila | Bichinhos) ---
	var right := _card(columns, 490)
	right.add_theme_constant_override("separation", UiTheme.SPACE_S)

	var tab_bar := HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", UiTheme.SPACE_M)
	right.add_child(tab_bar)
	_right_tabs = Kit.tabs(["Armaduras & Armas / Gear", "Mochila / Bag", "Bichinhos / Pets"], 0)
	_right_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_bar.add_child(_right_tabs)
	for i in _right_tabs.get_child_count():
		(_right_tabs.get_child(i) as Button).pressed.connect(_select_right_tab.bind(i))

	var purse := HBoxContainer.new()
	purse.add_theme_constant_override("separation", 5)
	purse.alignment = BoxContainer.ALIGNMENT_CENTER
	tab_bar.add_child(purse)
	purse.add_child(Kit.resource_mark("gold", 13.0))
	_gold_value = Kit.figure("0", UiTheme.FONT_BODY, UiTheme.GOLD)
	purse.add_child(_gold_value)

	var right_scroll := ScrollContainer.new()
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_scroll.follow_focus = true
	right.add_child(right_scroll)

	var right_pad := MarginContainer.new()
	right_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_pad.add_theme_constant_override("margin_top", 4)
	right_pad.add_theme_constant_override("margin_right", 10)
	right_pad.add_theme_constant_override("margin_bottom", 6)
	right_scroll.add_child(right_pad)

	var pages_holder := VBoxContainer.new()
	pages_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_pad.add_child(pages_holder)

	# Aba 0: Armaduras & Armas (em destaque, nunca mais escondidas!)
	var gear_page := VBoxContainer.new()
	gear_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gear_page.add_theme_constant_override("separation", UiTheme.SPACE_S)
	pages_holder.add_child(gear_page)
	_right_pages.append(gear_page)

	gear_page.add_child(Kit.eyebrow("Conjuntos de armadura / Armor sets", UiTheme.PARCHMENT))
	_sets_flow = HFlowContainer.new()
	_sets_flow.add_theme_constant_override("h_separation", 6)
	_sets_flow.add_theme_constant_override("v_separation", 6)
	gear_page.add_child(_sets_flow)

	gear_page.add_child(Kit.Rule.new())
	gear_page.add_child(Kit.eyebrow("Equipamentos conquistados / Owned gear", UiTheme.PARCHMENT))
	_gear_grid = _make_grid()
	gear_page.add_child(_gear_grid)
	_gear_empty = _label("Nenhuma peça forjada ainda. Visite Bruno, o Ferreiro na vila, para criar sua primeira armadura. / No crafted gear yet. Visit Bruno the Smith in the village.", UiTheme.FONT_SMALL, UiTheme.TEXT_MUTED)
	_gear_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gear_page.add_child(_gear_empty)

	var technique := PanelContainer.new()
	technique.add_theme_stylebox_override("panel", Kit.card_style("normal"))
	gear_page.add_child(technique)
	var technique_box := VBoxContainer.new()
	technique_box.add_theme_constant_override("separation", 3)
	technique.add_child(technique_box)
	var technique_row := HBoxContainer.new()
	technique_row.add_theme_constant_override("separation", 10)
	technique_box.add_child(technique_row)
	technique_row.add_child(_icon(SPARKLES, UiTheme.PARCHMENT))
	_technique_name = Kit.heading("", UiTheme.FONT_BODY)
	_technique_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	technique_row.add_child(_technique_name)
	_learn = Kit.button("Aprender / Learn", "accent")
	_learn.pressed.connect(_learn_pressed)
	technique_row.add_child(_learn)
	_technique_detail = _label("", UiTheme.FONT_CAPTION + 1, UiTheme.TEXT_DIM)
	_technique_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	technique_box.add_child(_technique_detail)

	# Aba 1: Mochila (Consumíveis + Materiais)
	var bag_page := VBoxContainer.new()
	bag_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bag_page.add_theme_constant_override("separation", UiTheme.SPACE_S)
	pages_holder.add_child(bag_page)
	_right_pages.append(bag_page)

	bag_page.add_child(Kit.eyebrow("Consumíveis · Atalhos R, F e Z / Consumables", UiTheme.PARCHMENT))
	_grid = _make_grid()
	bag_page.add_child(_grid)

	bag_page.add_child(Kit.Rule.new())
	var bag_row := HBoxContainer.new()
	bag_row.add_theme_constant_override("separation", UiTheme.SPACE_S)
	bag_page.add_child(bag_row)
	_bag_title = Kit.eyebrow("")
	_bag_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bag_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bag_row.add_child(_bag_title)
	_expand = Style.button("Expandir / Expand", "secondary", 30)
	Style.style_chip(_expand, false)
	_expand.pressed.connect(func() -> void: _director.rpc_id(1, "request_expand_bag"))
	bag_row.add_child(_expand)
	_bag_grid = GridContainer.new()
	_bag_grid.columns = 8
	_bag_grid.add_theme_constant_override("h_separation", 5)
	_bag_grid.add_theme_constant_override("v_separation", 5)
	bag_page.add_child(_bag_grid)

	# Aba 2: Bichinhos
	var pets_page := VBoxContainer.new()
	pets_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pets_page.add_theme_constant_override("separation", UiTheme.SPACE_S)
	pages_holder.add_child(pets_page)
	_right_pages.append(pets_page)
	_build_pets(pets_page)

	_select_right_tab(0)

	var inspector := PanelContainer.new()
	inspector.add_theme_stylebox_override("panel", Kit.card_style("normal"))
	inspector.custom_minimum_size.y = 74
	body.add_child(inspector)
	var insp_row := HBoxContainer.new()
	insp_row.add_theme_constant_override("separation", 12)
	inspector.add_child(insp_row)
	_detail_icon = _icon_rect("clothes", 46)
	insp_row.add_child(_detail_icon)
	var insp_info := VBoxContainer.new()
	insp_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_info.add_theme_constant_override("separation", 2)
	insp_row.add_child(insp_info)
	_detail_name = Kit.label("Selecione um item / Select an item", UiTheme.FONT_BODY, UiTheme.TEXT, true)
	insp_info.add_child(_detail_name)
	_detail_kind = Kit.eyebrow("", UiTheme.ACCENT)
	_detail_kind.mouse_filter = Control.MOUSE_FILTER_PASS
	insp_info.add_child(_detail_kind)
	_detail_desc = _label("", UiTheme.FONT_CAPTION + 1, UiTheme.TEXT_DIM)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	insp_info.add_child(_detail_desc)
	_detail_compare = _label("", UiTheme.FONT_CAPTION + 1, UiTheme.TEXT_MUTED)
	_detail_compare.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_compare.visible = false
	insp_info.add_child(_detail_compare)
	_detail_action = Kit.button("Equipar / Equip", "primary")
	_detail_action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_detail_action.pressed.connect(_on_detail_action)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", UiTheme.SPACE_S)
	actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	insp_row.add_child(actions)
	actions.add_child(_detail_action)
	_detail_left = Kit.button("Mão esquerda / Left hand", "secondary")
	_detail_left.pressed.connect(func() -> void: _equip("shield", _selected_id))
	actions.add_child(_detail_left)
	_drop_one = Kit.button("Largar 1 / Drop 1", "secondary")
	_drop_one.name = "DropOne"
	_drop_one.pressed.connect(func() -> void: _drop(_selected_id, 1))
	actions.add_child(_drop_one)
	_drop_all = Kit.button("Largar tudo / Drop all", "secondary")
	_drop_all.name = "DropAll"
	_drop_all.pressed.connect(func() -> void: _drop(_selected_id, _drop_count(_selected_id)))
	actions.add_child(_drop_all)

	var hint := Kit.eyebrow("Clique seleciona · 2º clique equipa/usa · Arraste fora para largar · I ou Esc fecha / Click selects · Click again equips/uses · Drag out to drop · I or Esc closes")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.mouse_filter = Control.MOUSE_FILTER_PASS
	body.add_child(hint)
	hide()


func _select_right_tab(index: int) -> void:
	_right_tab = clampi(index, 0, _right_pages.size() - 1)
	Kit.select_tab(_right_tabs, _right_tab)
	for i in _right_pages.size():
		_right_pages[i].visible = i == _right_tab


func _slot_column(parent: Container) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", UiTheme.SPACE_XS + 2)
	parent.add_child(column)
	return column


## O herói como está agora, girando devagar.
func _build_doll(parent: Container) -> void:
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.custom_minimum_size = Vector2(215, 198)
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(holder)
	var view := SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	holder.add_child(view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.52, 0.5)
	view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32, 150, 0)
	view.add_child(sun)
	var camera := Camera3D.new()
	camera.fov = 26.0
	view.add_child(camera)
	camera.look_at_from_position(Vector3(0.0, 1.15, -4.6), Vector3(0.0, 0.95, 0.0))
	_doll = CreatedHero.new()
	_doll.set("in_world", false)
	view.add_child(_doll)


func _build_slot(parent: Container, strip_holder: Container, slot: String) -> void:
	var info: Dictionary = Data.SLOT_INFO[slot]
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	parent.add_child(column)
	var worn := Button.new()
	worn.custom_minimum_size = Vector2(52, 52)
	worn.expand_icon = true
	worn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	worn.pressed.connect(_show_strip.bind(slot))
	column.add_child(worn)
	var caption := Kit.eyebrow(str(info["name"]))
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(caption)

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 2)
	strip_holder.add_child(rows)
	var title := Kit.label("", UiTheme.FONT_SMALL + 1, UiTheme.TEXT, true)
	rows.add_child(title)
	var bonus := _label("", UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM)
	bonus.clip_text = true
	rows.add_child(bonus)
	var strip := HFlowContainer.new()
	strip.add_theme_constant_override("h_separation", 4)
	strip.add_theme_constant_override("v_separation", 4)
	rows.add_child(strip)
	var items: Array[String] = [""]
	items.append_array(Data.slot_items(slot))
	if slot == "shield":
		items.append_array(Data.OFFHAND_ITEMS)
	var buttons: Array[Button] = []
	for item: String in items:
		var button := Button.new()
		button.custom_minimum_size = Vector2(40, 40)
		button.icon = ItemIcons.texture_for(_icon_id(slot, item))
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.texture_filter = ItemIcons.filter_for(_icon_id(slot, item))
		button.pressed.connect(_equip.bind(slot, item))
		strip.add_child(button)
		buttons.append(button)
	_strips[slot] = rows
	rows.visible = slot == _open_slot
	_slots[slot] = {"worn": worn, "title": title, "bonus": bonus, "buttons": buttons, "items": items}
	if slot == "armor":
		_armor_buttons = buttons


## Coleção de bichinhos: clicar escolhe quem anda ao lado; os que faltam ficam em silhueta.
func _build_pets(parent: Container) -> void:
	_pets_title = Kit.eyebrow("")
	_pets_title.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(_pets_title)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 4)
	row.add_theme_constant_override("v_separation", 4)
	parent.add_child(row)
	for id: String in Pets.LIST:
		var button := Button.new()
		button.custom_minimum_size = Vector2(56, 56)
		button.icon = load(PET_ART % id)
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		button.pressed.connect(func() -> void: (_director.get("pets") as Node).rpc_id(1, "request_active", id))
		row.add_child(button)
		_pet_buttons[id] = button


func _refresh_pets(owned: Array, active: String, pets: Node) -> void:
	var clues: Array = pets.call("clues", multiplayer.get_unique_id())
	_pets_title.text = "Bichinhos %d/%d · G monta / Creatures %d/%d · G rides" % [owned.size(), Pets.LIST.size(), owned.size(), Pets.LIST.size()]
	for id: String in _pet_buttons:
		var button: Button = _pet_buttons[id]
		var mine := id in owned
		button.disabled = not mine
		var ink := Color.WHITE if mine else Color(0.55, 0.50, 0.46, 0.9) if id in clues else Color(0.30, 0.25, 0.22, 0.75)
		for state: String in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color", "icon_disabled_color"]:
			button.add_theme_color_override(state, ink)
		_style_option(button, id == active, "")
		var data: Dictionary = Pets.LIST[id]
		if mine:
			button.tooltip_text = "%s\n%s" % [data["name"], _side("Anda com você / Walks with you" if id == active else "Clique para andar com ele / Click to walk with it")]
		else:
			button.tooltip_text = "???\n" + _side("Pergunte por rumores aos moradores / Ask the villagers for rumors")
			if id in clues:
				button.tooltip_text = _clue_text(data, pets)


## O que já se sabe de um bicho que falta: onde, quando e o que levar.
func _clue_text(data: Dictionary, pets: Node) -> String:
	var where := [[], []]
	for place: String in data["places"]:
		where[0].append(Pets.PLACES[place][1])
		where[1].append(Pets.PLACES[place][2])
	var when := str(Pets.HOURS[data["hour"]]).split(" / ")
	var now: bool = pets.call("hour") == data["hour"]
	var food := str(pets.call("treat_text", data["treat"])).split(" / ")
	return data["name"] + "\n" + "\n".join([
		_side("Anda por aí %s%s / Out and about %s%s" % [when[0], " (agora)" if now else "", when[1], " (now)" if now else ""]),
		_side("Visto %s / Seen %s" % [", ".join(where[0]), ", ".join(where[1])]),
		_side("Quer %s / Wants %s" % [food[0], food[1]]),
		_side("Chegue devagar, com Ctrl, e segure E / Approach slowly, with Ctrl, and hold E")])


func _show_strip(slot: String) -> void:
	_open_slot = slot
	if _slot_drawer_title != null and Data.SLOT_INFO.has(slot):
		var sname := str(Data.SLOT_INFO[slot]["name"])
		_slot_drawer_title.text = "Vaga selecionada: %s / Selected slot: %s" % [_half(sname, 0), _half(sname, 1)]
	for key: String in _strips:
		(_strips[key] as Control).visible = key == slot
	_cache.clear()
	_refresh()


func open_for(player: Node3D, director: Node) -> void:
	_player = player
	_director = director
	_survival = director.get_node("Survival")
	_player.set("inventory_open", true)
	_cache.clear()
	_selected_id = ""
	_doll_key = ""
	_show_strip("armor")
	show()
	var armor: Dictionary = _slots["armor"]
	var worn := str(_director.call("equipped_item", _player.call("peer_id"), "armor"))
	var focus_index: int = (armor["items"] as Array).find(worn)
	if focus_index < 0:
		focus_index = 0
	(armor["buttons"][focus_index] as Button).grab_focus()


func _open_powers() -> void:
	var player := _player
	var director := _director
	close_inventory()
	get_tree().call_group("talent_window", "open_for", player, director)


func close_inventory() -> void:
	if is_instance_valid(_player):
		_player.set("inventory_open", false)
	_player = null
	hide()


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("room_menu"):
		close_inventory()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible:
		return
	_doll.rotation.y = wrapf(_doll.rotation.y + delta * 0.5, -PI, PI)
	if not is_instance_valid(_player) or not _player.call("is_alive") or not _director.call("is_running"):
		close_inventory()
		return
	_refresh()


func _refresh() -> void:
	if not is_instance_valid(_player):
		return
	var peer: int = _player.call("peer_id")
	var needs: Dictionary = _survival.call("status", peer)
	var owned: Array = _director.get("gear").get(peer, [])
	var worn := {}
	for slot: String in Data.GEAR_SLOTS:
		worn[slot] = str(_director.call("equipped_item", peer, slot))
	var full_hp := float(_player.get("health")) >= float(_player.get("max_health")) - 0.5
	var full_mana := float(_player.get("mana")) >= float(_player.get("max_mana")) - 0.5
	var learned: bool = needs["technique"]
	var class_id: String = _player.get("class_id")
	var reason: String = _director.call("technique_learning_problem", peer, _player.global_position)
	var buff_state := []
	for buff: String in Data.BUFF_POTIONS:
		buff_state.append(ceili(float(_director.call("buff_left", peer, buff))))
		buff_state.append(int(needs.get(Data.BUFF_POTIONS[buff], 0)))
	for aid: String in Data.AID_ITEMS:
		buff_state.append(int(needs.get(aid, 0)))
	for key: String in ["poison", "bandage"]:
		buff_state.append(ceili(float(_director.call("buff_left", peer, key))))
	var stash: Dictionary = _director.get("stash")
	var pets: Node = _director.get("pets")
	var my_pets: Array = pets.call("owned", peer)
	var my_pet := str(pets.call("active", peer))
	var state := [my_pets.duplicate(), my_pet, (pets.call("clues", peer) as Array).duplicate(), pets.call("hour"), _stash_sig(), _open_slot, buff_state, needs["health_potion"], int(needs.get("mana_potion", 0)), full_hp, full_mana, learned, worn.duplicate(), owned.duplicate(), reason, _selected_id]
	if state == _cache:
		return
	_cache = state
	_worn = worn

	_name.text = "%s  ·  %s" % [_player.get("display_name"), _side(str(Data.CLASSES[class_id]["name"]))]

	_refresh_doll(worn)
	_refresh_pets(my_pets, my_pet, pets)
	# Equipment slots
	for slot: String in Data.GEAR_SLOTS:
		var view: Dictionary = _slots[slot]
		var item: String = worn[slot]
		var slot_button: Button = view["worn"]
		slot_button.icon = ItemIcons.texture_for(_icon_id(slot, item))
		slot_button.texture_filter = ItemIcons.filter_for(_icon_id(slot, item))
		# vaga vazia: ainda legível, mas suave
		slot_button.modulate = Color(0.68, 0.66, 0.62, 0.9) if item.is_empty() and Data.ARMOR_FIELDS.has(slot) and slot != "armor" else Color.WHITE
		_style_option(slot_button, slot == _open_slot, "")
		slot_button.tooltip_text = "%s\n%s" % [_side(_item_name(slot, item)), _side(_item_info(slot, item))]
		(view["title"] as Label).text = _item_name(slot, item)
		(view["bonus"] as Label).text = _item_info(slot, item)
		var items: Array = view["items"]
		for i in items.size():
			var option: String = items[i]
			var button: Button = view["buttons"][i]
			var has_it := option.is_empty() or owned.has(option)
			button.visible = Data.weapon_usable(option, class_id)    # arma de outra classe some da fileira
			button.disabled = not has_it
			if slot == "shield" and Data.is_offhand(option):    # segunda espada: só as que o Guardião já tem
				button.visible = has_it and class_id == "guardian"
				button.disabled = int(_director.call("level_of", peer)) < Data.OFFHAND_LEVEL
			button.modulate = Color.WHITE if has_it else Color(0.66, 0.63, 0.60, 0.85)
			_style_option(button, option == item, _icon_id(slot, option))
			var tip := "%s\n%s" % [_side(_item_name(slot, option)), _side(_item_info(slot, option))]
			if not has_it:
				tip += "\n" + _side("Ainda não fabricado / Not crafted yet")
				var cost: Array[String] = []
				for res: String in Data.RECIPES[option]["cost"]:
					cost.append("%d %s" % [int(Data.RECIPES[option]["cost"][res]), _side(str(Data.RESOURCES[res]["name"]))])
				tip += "\n" + ", ".join(cost)
			if slot == "shield" and Data.is_offhand(option):
				tip += "\n" + _side(_offhand_text())
			if not Data.gun_kind(option).is_empty():
				button.disabled = button.disabled or int(_director.call("level_of", peer)) < Data.GUNS_LEVEL
				tip += "\n" + _side(_guns_text())
			button.tooltip_text = tip
	_totals.text = _bonus_summary(worn)
	var effects: Array[String] = []
	for buff: String in Data.BUFF_POTIONS:
		var left := float(_director.call("buff_left", peer, buff))
		if left > 0.0:
			var label := "Força %ds / Strength %ds"
			match buff:
				"defense":
					label = "Defesa %ds / Defense %ds"
				"regen":
					label = "Regeneração %ds / Regen %ds"
				"fire_ward":
					label = "Corta-Chamas %ds / Fire Ward %ds"
			effects.append(label % [ceili(left), ceili(left)])
	if not effects.is_empty():
		_totals.text += "\n" + _join(["Poções ativas: / Active potions:", _join(effects, "  ·  ")], " ")

	# Bag grid: consumables, then everything crafted.
	var entries: Array[Dictionary] = []
	entries.append({
		"id": "health_potion", "name": "Poção de Cura / Healing Potion", "kind": "Consumível / Consumable",
		"desc": "Restaura 42 de vida · Atalho R / Restores 42 health · Key R", "count": int(needs["health_potion"]),
		"badge": "x%d" % int(needs["health_potion"]), "equipped": false,
		"action": "Beber · R / Drink · R", "can_act": int(needs["health_potion"]) > 0 and not full_hp,
	})
	entries.append({
		"id": "mana_potion", "name": "Poção de Mana / Mana Potion", "kind": "Consumível / Consumable",
		"desc": "Restaura 50 de mana · Atalho F / Restores 50 mana · Key F", "count": int(needs.get("mana_potion", 0)),
		"badge": "x%d" % int(needs.get("mana_potion", 0)), "equipped": false,
		"action": "Beber · F / Drink · F", "can_act": int(needs.get("mana_potion", 0)) > 0 and not full_mana,
	})
	for buff: String in Data.BUFF_POTIONS:
		var potion: String = Data.BUFF_POTIONS[buff]
		var count := int(needs.get(potion, 0))
		var left := float(_director.call("buff_left", peer, buff))
		entries.append({
			"id": potion, "name": str(Data.RECIPES[potion]["name"]), "kind": "Consumível / Consumable",
			"desc": str(Data.RECIPES[potion]["info"]), "count": count,
			"badge": "x%d" % count, "equipped": left > 0.0, "buff": buff,
			"action": ("Ativa %ds / Active %ds" % [ceili(left), ceili(left)]) if left > 0.0 else "Beber / Drink",
			"can_act": count > 0 and left <= 0.0,
		})
	var poisoned := float(_director.call("buff_left", peer, "poison")) > 0.0
	var bandaged := float(_director.call("buff_left", peer, "bandage")) > 0.0
	for aid: String in Data.AID_ITEMS:
		var count := int(needs.get(aid, 0))
		var usable := poisoned if aid == "antidote" else not full_hp and not bandaged
		entries.append({
			"id": aid, "name": str(Data.RECIPES[aid]["name"]), "kind": "Primeiros socorros / First aid",
			"desc": str(Data.RECIPES[aid]["info"]), "count": count,
			"badge": "x%d" % count, "equipped": aid == "bandage" and bandaged,
			"action": "Usar · Z / Use · Z" if usable or count == 0 else ("Sem veneno / Not poisoned" if aid == "antidote" else "Vida cheia / Full health"),
			"can_act": count > 0 and usable,
		})
	var first_gear := entries.size()
	for item_id: String in owned:
		var recipe: Dictionary = Data.RECIPES.get(item_id, {})
		if recipe.is_empty():
			continue
		var slot := str(recipe.get("slot", ""))
		if not Data.weapon_usable(item_id, str(_player.get("class_id"))):
			continue
		var eq: bool = not slot.is_empty() and (worn[slot] == item_id or (slot == "weapon" and worn["shield"] == item_id))
		entries.append({
			"id": item_id, "slot": slot,
			"name": str(recipe["name"]),
			"kind": "%s · nível %d / %s · tier %d" % [_half(Data.SLOT_INFO[slot]["name"], 0), int(recipe["tier"]), _half(Data.SLOT_INFO[slot]["name"], 1), int(recipe["tier"])] if not slot.is_empty() else "Melhoria / Upgrade",
			"desc": str(recipe["info"]),
			"badge": "✓" if eq else "",
			"equipped": eq,
			"action": "Equipado / Equipped" if eq else "Equipar / Equip",
			"can_act": not slot.is_empty() and not eq,
		})

	# Spent extras leave the list (health and mana potions always stay:
	# their slots teach the R and F keys).
	var consumables := entries.slice(0, first_gear).filter(func(e: Dictionary) -> bool:
		return int(e.get("count", 1)) > 0 or e["id"] in ["health_potion", "mana_potion"] or bool(e["equipped"]))
	var crafted := entries.slice(first_gear)
	entries.assign(consumables + crafted)
	_entries.clear()
	for entry: Dictionary in entries:
		_entries[entry["id"]] = entry
	for res: String in Data.RESOURCES:
		var amount := int(stash.get(res, 0))
		if amount > 0 and res != "gold":
			_entries[res] = _material_entry(res, amount)

	if _selected_id.is_empty() or not _entries.has(_selected_id):
		_selected_id = crafted[0]["id"] if not crafted.is_empty() else "health_potion"

	_refresh_bag()
	for grid: GridContainer in [_grid, _gear_grid]:
		for child in grid.get_children():
			child.queue_free()
	for entry: Dictionary in consumables:
		_grid.add_child(_make_grid_slot(entry, entry["id"] == _selected_id))
	for entry: Dictionary in crafted:
		_gear_grid.add_child(_make_grid_slot(entry, entry["id"] == _selected_id))
	_gear_empty.visible = crafted.is_empty()
	_refresh_armor_sets(owned, worn)
	_show_detail(_entries[_selected_id])

	var technique: Dictionary = Data.technique(class_id, str(_director.call("style_of", peer)))
	_technique_name.text = str(technique["name"])
	_technique_detail.text = str(technique["info"])
	if not learned and not reason.is_empty():
		_technique_detail.text = _join([str(technique["info"]), reason], "  ·  ")
	_learn.text = "Aprendida · T / Learned · T" if learned else "Aprender / Learn"
	_learn.disabled = learned or not reason.is_empty()


## Mostra todos os conjuntos de armadura em chips visíveis (quantas peças o herói já conquistou).
func _refresh_armor_sets(owned: Array, worn: Dictionary) -> void:
	if _sets_flow == null:
		return
	for child in _sets_flow.get_children():
		_sets_flow.remove_child(child)
		child.queue_free()
	var worn_sets: Dictionary = _director.call("set_pieces", _player.call("peer_id"))
	for set_id: String in Data.SETS:
		var info: Dictionary = Data.SETS[set_id]
		if info.get("quest_only", false) and int(worn_sets.get(set_id, 0)) == 0:
			continue
		var owned_count := 0
		var full_count := int(info.get("full", Data.SET_FULL))
		for slot: String in Data.ARMOR_FIELDS:
			for item: String in Data.slot_items(slot):
				if Data.RECIPES[item].get("set", "") == set_id and owned.has(item):
					owned_count += 1
		var worn_count := int(worn_sets.get(set_id, 0))
		var active := worn_count >= 3
		var sname := _half(str(info["name"]), 0)
		var pill := PanelContainer.new()
		var bg := Color("#361513", 0.94) if active else (Color(UiTheme.SURFACE_RAISED, 0.9) if owned_count > 0 else Color(UiTheme.SURFACE_DEEP, 0.72))
		var border := UiTheme.PARCHMENT if active else (UiTheme.LINE_SOFT if owned_count > 0 else UiTheme.LINE_FAINT)
		var sb := Style.box(bg, border, 1, 3, 6)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		pill.add_theme_stylebox_override("panel", sb)
		var lbl := Kit.figure("%s  %d/%d" % [sname, owned_count, full_count] + (" ✓" if worn_count >= full_count else ""), UiTheme.FONT_CAPTION + 1, UiTheme.PARCHMENT if active else (UiTheme.TEXT if owned_count > 0 else UiTheme.TEXT_MUTED))
		pill.add_child(lbl)
		pill.tooltip_text = "%s\n3 peças: +%d vida\n%d peças: +%d%% dano\nVestindo agora: %d/%d" % [
			sname, int(info["health3"]), full_count, roundi((float(info["full_damage"]) - 1.0) * 100.0), worn_count, full_count
		]
		_sets_flow.add_child(pill)


func _stash_sig() -> String:
	return str(_director.get("stash"))


func _refresh_doll(worn: Dictionary) -> void:
	var avatar: Variant = _player.get("avatar")
	if avatar == null:
		return
	var profile: Dictionary = (avatar.get("profile") as Dictionary).duplicate()
	if profile.has("appearance"):
		profile["appearance"] = Data.worn_look(profile["appearance"], worn)
	var key := str(profile.get("class", "")) + str(profile.get("appearance", {}))
	if key != _doll_key:
		_doll_key = key
		_doll.call("apply_profile", profile)
	_doll.call("set_weapon_skin", str(worn.get("weapon", "")))
	_doll.call("set_shield_skin", str(worn.get("shield", "")))


## Um quadrado por espaço: material do grupo e, depois, os vazios.
func _refresh_bag() -> void:
	var stash: Dictionary = _director.get("stash")
	var slots: int = _director.call("bag_slots")
	var used: int = _director.call("bag_used")
	var gold := int(stash.get("gold", 0))
	var price: int = _director.call("bag_price")
	_bag_title.text = "Materiais %d/%d / Materials %d/%d" % [used, slots, used, slots]
	if _gold_value != null:
		_gold_value.text = "%d" % gold
	_expand.visible = price > 0
	_expand.disabled = gold < price
	_expand.text = "+%d espaços · %d ouro / +%d slots · %d gold" % [Data.BAG_STEP, price, Data.BAG_STEP, price]
	for child in _bag_grid.get_children():
		_bag_grid.remove_child(child)
		child.queue_free()
	var shown := 0
	for res: String in Data.RESOURCES:
		var amount := int(stash.get(res, 0))
		if not res in Data.BAG_FREE and amount > 0:
			_bag_grid.add_child(_bag_cell(res, amount))
			shown += 1
	for i in range(shown, slots):
		_bag_grid.add_child(_bag_cell("", 0))
	if int(stash.get("essence", 0)) > 0:
		_bag_grid.add_child(_bag_cell("essence", int(stash["essence"])))


func _bag_cell(res: String, amount: int) -> Control:
	var cell := PanelContainer.new()
	cell.custom_minimum_size = Vector2(48, 48)
	cell.add_theme_stylebox_override("panel", Kit.card_style("normal") if not res.is_empty() else _empty_style())
	if res.is_empty():
		return cell
	cell.name = "Mat_" + res
	cell.tooltip_text = _side(str(Data.RESOURCES[res]["name"]))
	cell.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if res == _selected_id:
		var chosen := _empty_style()
		chosen.bg_color = UiTheme.SURFACE_RAISED
		chosen.border_color = UiTheme.BONE
		chosen.set_border_width_all(2)
		cell.add_theme_stylebox_override("panel", chosen)
	cell.mouse_entered.connect(func() -> void: _show_detail(_entries[res]))
	cell.mouse_exited.connect(_show_selected)
	cell.gui_input.connect(func(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		# ao soltar, para o arrasto não refazer a grade no meio do caminho
		if click != null and not click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			_selected_id = res
			_cache.clear())
	cell.set_drag_forwarding(_drag_item.bind(res, cell), Callable(), Callable())
	var mark := Kit.resource_mark(res, 17.0)
	mark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cell.add_child(mark)
	var count := Kit.figure(str(amount), 12, UiTheme.TEXT)
	count.size_flags_horizontal = Control.SIZE_SHRINK_END
	count.size_flags_vertical = Control.SIZE_SHRINK_END
	count.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	count.add_theme_constant_override("outline_size", 4)
	cell.add_child(count)
	return cell


func _material_entry(res: String, amount: int) -> Dictionary:
	var price := Data.elf_sell_price(res)
	var about: Array[String] = []
	if Data.SOURCES.has(res):
		about.append(str(Data.SOURCES[res]))
	about.append("Elfo paga %d de ouro cada / Elf pays %d gold each" % [price, price] if price > 0 else "Não tem venda / Cannot be sold")
	return {"id": res, "name": str(Data.RESOURCES[res]["name"]), "kind": "Material · x%d / Material · x%d" % [amount, amount],
		"desc": _join(about, "  ·  "), "count": amount, "material": true, "equipped": false, "action": "", "can_act": false}


func _show_selected() -> void:
	if _entries.has(_selected_id):
		_show_detail(_entries[_selected_id])


## Quanto da pilha dá para largar agora (0 = nada).
func _drop_count(item: String) -> int:
	if not is_instance_valid(_player) or not _entries.has(item) or not str(_director.get("loot").call("drop_problem", int(_player.call("peer_id")), item)).is_empty():
		return 0
	return int((_entries[item] as Dictionary).get("count", 1))


func _drop(item: String, amount: int) -> void:
	if amount > 0 and _drop_count(item) > 0:
		_director.get("loot").call("drop", item, amount)


func _drag_item(_at: Vector2, item: String, from: Control) -> Variant:
	if _drop_count(item) <= 0:
		return null
	var ghost := Kit.resource_mark(item, 24.0) if Data.RESOURCES.has(item) else _icon_rect(item, 48)
	from.set_drag_preview(ghost)
	return {"drop_item": item}


## Soltar fora da janela larga a pilha toda.
func _can_drop_data(at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("drop_item") and not _panel.get_global_rect().has_point(get_global_transform() * at)


func _drop_data(_at: Vector2, data: Variant) -> void:
	_drop(str(data["drop_item"]), _drop_count(str(data["drop_item"])))


func _empty_style() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(UiTheme.SURFACE_DEEP, 0.6)
	box.border_color = UiTheme.LINE_FAINT
	box.set_border_width_all(1)
	box.set_corner_radius_all(UiTheme.RADIUS_S)
	return box


## Bonus of everything worn, from the recipes (talents are not counted here).
func _bonus_summary(worn: Dictionary) -> String:
	var damage := 1.0
	var health := 0.0
	var wood := 0
	var stone := 0
	var ore := 0
	for slot: String in worn:
		var recipe: Dictionary = Data.RECIPES.get(worn[slot], {})
		if slot == "shield" and Data.is_offhand(str(worn[slot])):
			damage *= 1.0 + Data.OFFHAND_SHARE * (float(recipe.get("damage_mult", 1.0)) - 1.0)
			continue
		damage *= float(recipe.get("damage_mult", 1.0))
		health += float(recipe.get("health_bonus", 0.0))
		wood += int(recipe.get("wood_bonus", 0))
		stone += int(recipe.get("stone_bonus", 0))
		ore += int(recipe.get("ore_bonus", 0))
	var set_lines: Array[String] = []
	var pieces: Dictionary = _director.call("set_pieces", _player.call("peer_id"))
	for set_id: String in pieces:
		var info: Dictionary = Data.SETS[set_id]
		var count := int(pieces[set_id])
		var full_count := int(info.get("full", Data.SET_FULL))
		if count >= 3:
			health += float(info["health3"])
		if count >= full_count:
			damage *= float(info["full_damage"])
		var set_name := str(info["name"])
		set_lines.append("Set %s %d/%d · 3: +%d vida · %d: +%d%% dano / %s set %d/%d · 3: +%d health · %d: +%d%% damage" % [
			_half(set_name, 0), count, full_count, int(info["health3"]), full_count, roundi((float(info["full_damage"]) - 1.0) * 100.0),
			_half(set_name, 1), count, full_count, int(info["health3"]), full_count, roundi((float(info["full_damage"]) - 1.0) * 100.0)])
	var parts: Array[String] = []
	if damage > 1.001:
		parts.append("+%d%% dano / +%d%% damage" % [roundi((damage - 1.0) * 100.0), roundi((damage - 1.0) * 100.0)])
	if health > 0.0:
		parts.append("+%d vida / +%d health" % [roundi(health), roundi(health)])
	if wood > 0:
		parts.append("+%d madeira / +%d wood" % [wood, wood])
	if stone > 0:
		parts.append("+%d pedra / +%d stone" % [stone, stone])
	if ore > 0:
		parts.append("+%d minério / +%d ore" % [ore, ore])
	if parts.is_empty():
		return "Sem bônus de equipamento / No gear bonus"
	var total := _join(["Bônus total: / Total bonus:", _join(parts, "  ·  ")], " ")
	for line: String in set_lines:
		total += "\n" + line
	return total


func _make_grid_slot(entry: Dictionary, selected: bool) -> Button:
	var item_id: String = entry["id"]
	var rarity := _rarity(item_id)
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(64, 64)
	btn.tooltip_text = "%s\n%s" % [_side(str(entry["name"])), _side(str(entry["desc"]))]
	var box := StyleBoxFlat.new()
	box.bg_color = UiTheme.SURFACE_RAISED if selected else Color(UiTheme.SURFACE_DEEP, 0.9)
	box.border_color = UiTheme.LINE if selected else UiTheme.LINE_FAINT
	box.set_border_width_all(1)
	box.set_corner_radius_all(UiTheme.RADIUS_S)
	box.set_content_margin_all(3)
	var hover := box.duplicate() as StyleBoxFlat
	hover.bg_color = UiTheme.SURFACE_RAISED
	hover.border_color = UiTheme.BONE if not selected else UiTheme.LINE
	btn.add_theme_stylebox_override("normal", box)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)

	var icon := _icon_rect(item_id, 60)
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 4
	icon.offset_top = 4
	icon.offset_right = -4
	icon.offset_bottom = -4
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if entry.has("count") and int(entry["count"]) <= 0:
		icon.modulate = Color(0.45, 0.48, 0.46, 0.6)
	btn.add_child(icon)
	# Rarity: a short stripe on the bottom edge instead of a colored frame.
	var stripe := ColorRect.new()
	stripe.color = rarity
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stripe.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	stripe.offset_left = 1
	stripe.offset_right = 17
	stripe.offset_top = -3
	stripe.offset_bottom = -1
	btn.add_child(stripe)

	var badge_txt := str(entry.get("badge", ""))
	if not badge_txt.is_empty():
		var badge := Kit.figure(badge_txt, 12, UiTheme.OK if entry["equipped"] else UiTheme.TEXT)
		badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		badge.offset_left = -36
		badge.offset_right = -5
		badge.offset_top = -20
		badge.offset_bottom = -3
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		badge.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		badge.add_theme_constant_override("outline_size", 4)
		btn.add_child(badge)

	# The inspector follows the pointer and the keyboard focus; leaving goes
	# back to the selected item.
	btn.mouse_entered.connect(func() -> void: _show_detail(entry))
	btn.focus_entered.connect(func() -> void: _show_detail(entry))
	btn.mouse_exited.connect(_show_selected)
	btn.set_drag_forwarding(_drag_item.bind(item_id, btn), Callable(), Callable())
	btn.pressed.connect(func() -> void:
		if _selected_id == item_id:
			_on_detail_action()
		else:
			_selected_id = item_id
			_cache.clear()
			_refresh()
	)
	return btn


## Fills the inspector. Gear that is not worn says what it would replace.
func _show_detail(entry: Dictionary) -> void:
	# Fechar a mochila com o mouse num item dispara "mouse saiu" já sem jogador: no jogo exportado,
	# chamar algo em jogador nulo fecha o jogo inteiro.
	if not is_instance_valid(_player):
		return
	var item_id := str(entry["id"])
	var material: bool = entry.get("material", false)
	var art := Kit.resource_icon_path(item_id) if material else ""
	_detail_icon.texture = load(art) if not art.is_empty() else ItemIcons.texture_for(item_id)
	_detail_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if material else ItemIcons.filter_for(item_id)
	_detail_name.text = str(entry["name"])
	_detail_kind.text = str(entry["kind"])
	_detail_desc.text = str(entry["desc"])
	if not Data.gun_kind(item_id).is_empty():
		_detail_desc.text += "\n" + _side(_guns_text())
	var selected := item_id == _selected_id
	_detail_action.visible = not material
	_detail_action.text = str(entry["action"])
	var problem := str(_director.get("loot").call("drop_problem", int(_player.call("peer_id")), item_id))
	var count := int(entry.get("count", 1))
	_drop_one.visible = not material or problem.is_empty()
	_drop_one.text = "Largar 1 / Drop 1" if entry.has("count") else "Largar / Drop"
	_drop_one.disabled = not selected or not problem.is_empty() or count < 1
	_drop_one.tooltip_text = _side(problem if not problem.is_empty() else "Fica 10 minutos no chão; qualquer um pode pegar / Stays 10 minutes on the ground; anyone can take it")
	_drop_all.visible = count > 1 and problem.is_empty()
	_drop_all.text = "Largar %d / Drop %d" % [count, count]
	_drop_all.disabled = not selected
	_detail_action.disabled = not bool(entry["can_act"]) or not selected
	var slot := str(entry.get("slot", ""))
	_detail_left.visible = Data.is_offhand(item_id) and str(_player.get("class_id")) == "guardian"
	_detail_left.disabled = int(_director.call("level_of", int(_player.call("peer_id")))) < Data.OFFHAND_LEVEL or _worn.get("shield", "") == item_id
	_detail_left.tooltip_text = _side(_offhand_text())
	_detail_compare.visible = not slot.is_empty() and not bool(entry["equipped"]) and _worn.has(slot)
	if _detail_compare.visible:
		var now := str(_worn[slot])
		_detail_compare.text = _join(["Substitui: / Replaces:", _item_name(slot, now), "·", _item_info(slot, now)], " ")


func _on_detail_action() -> void:
	if _selected_id == "health_potion":
		_drink_pressed()
	elif _selected_id == "mana_potion":
		_survival.rpc_id(1, "request_mana_potion")
	elif Data.AID_ITEMS.has(_selected_id):
		_survival.rpc_id(1, "request_aid", _selected_id)
	elif Data.BUFF_POTIONS.values().has(_selected_id):
		_survival.rpc_id(1, "request_buff_potion", Data.BUFF_POTIONS.find_key(_selected_id))
	elif Data.RECIPES.get(_selected_id, {}).has("slot"):
		_equip(str(Data.RECIPES[_selected_id]["slot"]), _selected_id)


func _style_option(button: Button, worn: bool, _icon_key: String) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#361513", 0.94) if worn else Color(UiTheme.SURFACE_DEEP, 0.94)
	normal.border_color = UiTheme.PARCHMENT if worn else UiTheme.LINE_SOFT
	normal.set_border_width_all(1)
	normal.border_width_bottom = 2 if worn else 1
	normal.set_corner_radius_all(UiTheme.RADIUS_S)
	normal.set_content_margin_all(3)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.border_color = UiTheme.BONE
	hover.bg_color = Color("#4a1d1a", 0.96) if worn else UiTheme.SURFACE_RAISED
	for state: String in ["normal", "disabled"]:
		button.add_theme_stylebox_override(state, normal)
	for state: String in ["hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, hover)


func _offhand_text() -> String:
	return "Duas espadas, a partir do nível %d: +35%% do bônus dela e metade da chance da habilidade. Troca os poderes; sem bloqueio. / Twin blades, from level %d: 35%% of its bonus and half its proc chance. Changes your powers; no blocking." % [Data.OFFHAND_LEVEL, Data.OFFHAND_LEVEL]


func _guns_text() -> String:
	return "A partir do nível %d. Troca os poderes. A Recarga, num botão do mouse, enche a arma; clique de novo na faixa clara para carregar os próximos tiros. / From level %d. Changes your powers. Reload, on a mouse button, fills the gun; click again in the bright zone to charge your next shots." % [Data.GUNS_LEVEL, Data.GUNS_LEVEL]


func _icon_id(slot: String, item: String) -> String:
	return str(Data.SLOT_INFO[slot]["icon"]) if item.is_empty() else item


func _item_name(slot: String, item: String) -> String:
	if item.is_empty():
		return str(Data.SLOT_INFO[slot]["default"])
	var base := str(Data.RECIPES[item]["name"])
	if _director != null and _player != null:
		var peer := int(_player.call("peer_id"))
		var upg := int(_director.call("item_upgrade", peer, item))
		var enc := str(_director.call("item_enchant", peer, item))
		var suffix := ""
		if upg > 0:
			suffix += " +%d" % upg
		if not enc.is_empty() and Data.ENCHANTS.has(enc):
			suffix += " [%s]" % str(Data.ENCHANTS[enc]["name"]).split(" / ")[0]
		if not suffix.is_empty():
			var parts := base.split(" / ")
			return "%s%s / %s%s" % [parts[0], suffix, parts[1] if parts.size() > 1 else parts[0], suffix]
	return base


func _item_info(slot: String, item: String) -> String:
	if item.is_empty():
		return "Sem bônus / No bonus" if slot != "pick" else "Não extrai minério / Cannot mine ore"
	return str(Data.RECIPES[item]["info"])


## Active side of a "PT / EN" pair, for text built from several pairs.
func _side(text: String) -> String:
	return PairTranslation.pick(text, 1 if TranslationServer.get_locale().begins_with("en") else 0)


static func _half(pair: String, which: int) -> String:
	return pair.get_slice(SEP, which) if pair.contains(SEP) else pair


## Joins pairs side by side, so the result is still one "PT / EN" pair.
static func _join(pairs: Array, glue: String) -> String:
	var pt: Array[String] = []
	var en: Array[String] = []
	for pair: Variant in pairs:
		pt.append(_half(str(pair), 0))
		en.append(_half(str(pair), 1))
	return glue.join(pt) + SEP + glue.join(en)


## Item rarity, pulled toward ash so it reads as a material, not a neon frame.
static func _rarity(item_id: String) -> Color:
	return ItemIcons.rarity_color(item_id).lerp(UiTheme.ASH, 0.3)


func _make_grid() -> GridContainer:
	var grid := GridContainer.new()
	# 6 x 64px + gaps fit the 470px column even when fully populated.
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	return grid


func _card(parent: Container, width: float) -> VBoxContainer:
	var card := Kit.card("flat", Vector2(width, 0))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	var inside := VBoxContainer.new()
	inside.add_theme_constant_override("separation", UiTheme.SPACE_S)
	card.add_child(inside)
	return inside


func _label(value: String, size: int, color := UiTheme.TEXT) -> Label:
	var label := Kit.label(value, size, color)
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	return label


func _icon(texture: Texture2D, tint: Color) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.custom_minimum_size = Vector2(20, 20)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.modulate = tint
	return icon


func _icon_rect(item_id: String, edge: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = ItemIcons.texture_for(item_id)
	icon.custom_minimum_size = Vector2(edge, edge)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = ItemIcons.filter_for(item_id)
	return icon


func _equip(slot: String, item: String) -> void:
	_director.rpc_id(1, "request_equip", slot, item)


func _drink_pressed() -> void:
	_survival.rpc_id(1, "request_potion")


func _learn_pressed() -> void:
	_survival.rpc_id(1, "request_learn_technique")

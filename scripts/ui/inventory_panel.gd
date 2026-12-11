extends Control
## Backpack & equipment window (Tab).
## Left: the four equipment slots (weapon, armor, axe, pick). Each shows the
## worn item, its bonus and a strip with every piece of that slot: owned ones
## can be clicked to wear, the rest show what is still to craft. Below, the
## total bonus of what is worn.
## Right: consumables and crafted gear, an inspector with Equip/Use, and the
## class technique.
## Texts are "PT / EN" pairs; PairTranslation shows one side.

const Data = preload("res://scripts/game/game_data.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const ItemIcons = preload("res://scripts/ui/item_icons.gd")
const PairTranslation = preload("res://scripts/core/pair_translation.gd")
const SPARKLES = preload("res://assets/third_party/tabler/sparkles.svg")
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
var _grid: GridContainer
var _detail_icon: TextureRect
var _detail_name: Label
var _detail_kind: Label
var _detail_desc: Label
var _detail_action: Button
var _technique_name: Label
var _technique_detail: Label
var _learn: Button
var _selected_id := ""
var _cache: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.03, 0.03, 0.56)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var win: Dictionary = Kit.window("Mochila & Equipamento / Backpack & Gear", "")
	var panel: PanelContainer = win["root"]
	panel.custom_minimum_size.x = 900
	center.add_child(panel)
	var body: VBoxContainer = win["body"]
	body.add_theme_constant_override("separation", UiTheme.SPACE_M)

	var header := (win["title"] as Label).get_parent() as HBoxContainer
	_name = _label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_name)
	var powers := Kit.button("Poderes · P / Powers · P", "accent")
	powers.pressed.connect(_open_powers)
	header.add_child(powers)
	var close := Kit.button("Fechar · Tab / Close · Tab", "secondary")
	close.pressed.connect(close_inventory)
	header.add_child(close)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	body.add_child(columns)

	# --- Left column: equipment slots ---
	var left := _card(columns, 420)
	for slot: String in Data.GEAR_SLOTS:
		_build_slot(left, slot)
	_totals = _label("", UiTheme.FONT_SMALL, UiTheme.GOLD)
	_totals.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_totals)

	# --- Right column: backpack grid, inspector, technique ---
	var right := _card(columns, 420)
	right.add_child(Kit.heading("Itens na Mochila / Items in the Bag", UiTheme.FONT_BODY + 1))

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(400, 164)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = 5
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(_grid)

	var inspector := PanelContainer.new()
	inspector.add_theme_stylebox_override("panel", Kit.card_style("normal"))
	right.add_child(inspector)
	var insp_row := HBoxContainer.new()
	insp_row.add_theme_constant_override("separation", 12)
	inspector.add_child(insp_row)
	_detail_icon = _icon_rect("clothes", 48)
	insp_row.add_child(_detail_icon)
	var insp_info := VBoxContainer.new()
	insp_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_info.add_theme_constant_override("separation", 2)
	insp_row.add_child(insp_info)
	_detail_name = Kit.label("Selecione um item / Select an item", UiTheme.FONT_BODY, UiTheme.TEXT, true)
	insp_info.add_child(_detail_name)
	_detail_kind = _label("", UiTheme.FONT_CAPTION, UiTheme.GOLD)
	insp_info.add_child(_detail_kind)
	_detail_desc = _label("", UiTheme.FONT_CAPTION + 1, UiTheme.TEXT_DIM)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	insp_info.add_child(_detail_desc)
	_detail_action = Kit.button("Equipar / Equip", "primary")
	_detail_action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_detail_action.pressed.connect(_on_detail_action)
	insp_row.add_child(_detail_action)

	var technique := PanelContainer.new()
	technique.add_theme_stylebox_override("panel", Kit.card_style("normal"))
	right.add_child(technique)
	var technique_box := VBoxContainer.new()
	technique_box.add_theme_constant_override("separation", 2)
	technique.add_child(technique_box)
	var technique_row := HBoxContainer.new()
	technique_row.add_theme_constant_override("separation", 10)
	technique_box.add_child(technique_row)
	technique_row.add_child(_icon(SPARKLES, UiTheme.GOLD))
	_technique_name = Kit.heading("", UiTheme.FONT_BODY)
	_technique_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	technique_row.add_child(_technique_name)
	_learn = Kit.button("Aprender / Learn", "accent")
	_learn.pressed.connect(_learn_pressed)
	technique_row.add_child(_learn)
	_technique_detail = _label("", UiTheme.FONT_CAPTION + 1, UiTheme.TEXT_DIM)
	_technique_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	technique_box.add_child(_technique_detail)
	hide()


func _build_slot(parent: VBoxContainer, slot: String) -> void:
	var info: Dictionary = Data.SLOT_INFO[slot]
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", Kit.card_style("normal"))
	parent.add_child(box)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 4)
	box.add_child(rows)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	rows.add_child(top)
	var frame := PanelContainer.new()
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = Color(UiTheme.SURFACE_DEEP, 0.95)
	frame_style.border_color = UiTheme.GOLD
	frame_style.set_border_width_all(2)
	frame_style.set_corner_radius_all(6)
	frame_style.set_content_margin_all(2)
	frame.add_theme_stylebox_override("panel", frame_style)
	top.add_child(frame)
	var icon := _icon_rect(str(info["icon"]), 42)
	frame.add_child(icon)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	top.add_child(text)
	text.add_child(_label(str(info["name"]).to_upper(), UiTheme.FONT_CAPTION, UiTheme.TEXT_MUTED))
	var title := Kit.label("", UiTheme.FONT_BODY, UiTheme.GOLD, true)
	title.clip_text = true
	text.add_child(title)
	var bonus := _label("", UiTheme.FONT_CAPTION + 1, UiTheme.TEXT_DIM)
	bonus.clip_text = true
	text.add_child(bonus)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 4)
	rows.add_child(strip)
	var items: Array[String] = [""]
	items.append_array(Data.slot_items(slot))
	var buttons: Array[Button] = []
	for item: String in items:
		var button := Button.new()
		button.custom_minimum_size = Vector2(34, 34)
		button.icon = ItemIcons.texture_for(_icon_id(slot, item))
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.texture_filter = ItemIcons.filter_for(_icon_id(slot, item))
		button.pressed.connect(_equip.bind(slot, item))
		strip.add_child(button)
		buttons.append(button)
	_slots[slot] = {"icon": icon, "frame": frame_style, "title": title, "bonus": bonus, "buttons": buttons, "items": items}
	if slot == "armor":
		_armor_buttons = buttons


func open_for(player: Node3D, director: Node) -> void:
	_player = player
	_director = director
	_survival = director.get_node("Survival")
	_player.set("inventory_open", true)
	_cache.clear()
	_selected_id = ""
	_refresh()
	show()
	var armor: Dictionary = _slots["armor"]
	var worn := str(_director.call("equipped_item", _player.call("peer_id"), "armor"))
	(armor["buttons"][(armor["items"] as Array).find(worn)] as Button).grab_focus()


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


func _process(_delta: float) -> void:
	if not visible:
		return
	if not is_instance_valid(_player) or not _player.call("is_alive") or not _director.call("is_running"):
		close_inventory()
		return
	_refresh()


func _refresh() -> void:
	var peer: int = _player.call("peer_id")
	var needs: Dictionary = _survival.call("status", peer)
	var owned: Array = _director.get("gear").get(peer, [])
	var worn := {}
	for slot: String in Data.GEAR_SLOTS:
		worn[slot] = str(_director.call("equipped_item", peer, slot))
	var hunger := float(needs["hunger"])
	var full_hp := float(_player.get("health")) >= float(_player.get("max_health")) - 0.5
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
	for food: String in Data.FOODS:
		if food != "fruit":
			buff_state.append(int(stash.get(food, 0)))
	var state := [buff_state, needs["fruit"], needs["health_potion"], hunger >= 99.5, full_hp, learned, worn.duplicate(), owned.duplicate(), reason, _selected_id]
	if state == _cache:
		return
	_cache = state

	_name.text = "%s  ·  %s" % [_player.get("display_name"), _side(str(Data.CLASSES[class_id]["name"]))]

	# Equipment slots
	for slot: String in Data.GEAR_SLOTS:
		var view: Dictionary = _slots[slot]
		var item: String = worn[slot]
		(view["icon"] as TextureRect).texture = ItemIcons.texture_for(_icon_id(slot, item))
		(view["icon"] as TextureRect).texture_filter = ItemIcons.filter_for(_icon_id(slot, item))
		(view["frame"] as StyleBoxFlat).border_color = ItemIcons.rarity_color(_icon_id(slot, item))
		(view["title"] as Label).text = _item_name(slot, item)
		(view["bonus"] as Label).text = _item_info(slot, item)
		var items: Array = view["items"]
		for i in items.size():
			var option: String = items[i]
			var button: Button = view["buttons"][i]
			var has_it := option.is_empty() or owned.has(option)
			button.disabled = not has_it
			button.modulate = Color.WHITE if has_it else Color(0.42, 0.44, 0.43, 0.75)
			_style_option(button, option == item, _icon_id(slot, option))
			var tip := "%s\n%s" % [_side(_item_name(slot, option)), _side(_item_info(slot, option))]
			if not has_it:
				tip += "\n" + _side("Ainda não fabricado / Not crafted yet")
			button.tooltip_text = tip
	_totals.text = _bonus_summary(worn)
	var effects: Array[String] = []
	for buff: String in Data.BUFF_POTIONS:
		var left := float(_director.call("buff_left", peer, buff))
		if left > 0.0:
			effects.append(("Força %ds / Strength %ds" if buff == "strength" else "Defesa %ds / Defense %ds") % [ceili(left), ceili(left)])
	if not effects.is_empty():
		_totals.text += "\n" + _join(["Poções ativas: / Active potions:", _join(effects, "  ·  ")], " ")

	# Bag grid: consumables, then everything crafted.
	var entries: Array[Dictionary] = []
	entries.append({
		"id": "fruit", "name": "Fruta Silvestre / Wild Fruit", "kind": "Consumível / Consumable",
		"desc": "Restaura fome · Atalho G / Restores hunger · Key G", "count": int(needs["fruit"]),
		"badge": "x%d" % int(needs["fruit"]), "equipped": false,
		"action": "Comer · G / Eat · G", "can_act": int(needs["fruit"]) > 0 and hunger < 99.5,
	})
	# Food gathered, fished, hunted or cooked lives in the group stash: it shows
	# here too, so the backpack lists everything the hero can eat.
	for food: String in Data.FOODS:
		var count := int(stash.get(food, 0))
		if food == "fruit" or count <= 0:
			continue
		var info: Dictionary = Data.FOODS[food]
		var effect := "Fome +%d" % int(info["hunger"])
		if float(info["heal"]) > 0.0:
			effect += " · Vida +%d" % int(info["heal"])
		entries.append({
			"id": food, "name": str(Data.RESOURCES[food]["name"]), "kind": "Comida · estoque do grupo",
			"desc": "%s\nFica no estoque do grupo: qualquer jogador pode comer." % effect, "count": count,
			"badge": "x%d" % count, "equipped": false,
			"action": "Comer" if hunger < 99.5 else "Sem fome", "can_act": hunger < 99.5,
		})
	entries.append({
		"id": "health_potion", "name": "Poção de Cura / Healing Potion", "kind": "Consumível / Consumable",
		"desc": "Restaura 42 de vida · Atalho H / Restores 42 health · Key H", "count": int(needs["health_potion"]),
		"badge": "x%d" % int(needs["health_potion"]), "equipped": false,
		"action": "Beber · H / Drink · H", "can_act": int(needs["health_potion"]) > 0 and not full_hp,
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
		var eq: bool = not slot.is_empty() and worn[slot] == item_id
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

	if _selected_id.is_empty() or not entries.any(func(e: Dictionary) -> bool: return e["id"] == _selected_id):
		_selected_id = entries[first_gear]["id"] if entries.size() > first_gear else "fruit"

	for child in _grid.get_children():
		child.queue_free()
	var current: Dictionary = entries[0]
	for entry: Dictionary in entries:
		var is_sel: bool = entry["id"] == _selected_id
		if is_sel:
			current = entry
		_grid.add_child(_make_grid_slot(entry, is_sel))

	_detail_icon.texture = ItemIcons.texture_for(str(current["id"]))
	_detail_icon.texture_filter = ItemIcons.filter_for(str(current["id"]))
	_detail_name.text = str(current["name"])
	_detail_kind.text = str(current["kind"])
	_detail_desc.text = str(current["desc"])
	_detail_action.text = str(current["action"])
	_detail_action.disabled = not bool(current["can_act"])

	var technique: Dictionary = Data.TECHNIQUES[class_id]
	_technique_name.text = str(technique["name"])
	_technique_detail.text = str(technique["info"])
	if not learned and not reason.is_empty():
		_technique_detail.text = _join([str(technique["info"]), reason], "  ·  ")
	_learn.text = "Aprendida · T / Learned · T" if learned else "Aprender / Learn"
	_learn.disabled = learned or not reason.is_empty()


## Bonus of everything worn, from the recipes (talents are not counted here).
func _bonus_summary(worn: Dictionary) -> String:
	var damage := 1.0
	var health := 0.0
	var wood := 0
	var stone := 0
	var ore := 0
	for slot: String in worn:
		var recipe: Dictionary = Data.RECIPES.get(worn[slot], {})
		damage *= float(recipe.get("damage_mult", 1.0))
		health += float(recipe.get("health_bonus", 0.0))
		wood += int(recipe.get("wood_bonus", 0))
		stone += int(recipe.get("stone_bonus", 0))
		ore += int(recipe.get("ore_bonus", 0))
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
	return _join(["Bônus total: / Total bonus:", _join(parts, "  ·  ")], " ")


func _make_grid_slot(entry: Dictionary, selected: bool) -> Button:
	var item_id: String = entry["id"]
	var rarity := ItemIcons.rarity_color(item_id)
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(72, 72)
	btn.tooltip_text = "%s\n%s" % [_side(str(entry["name"])), _side(str(entry["desc"]))]
	var box := StyleBoxFlat.new()
	box.bg_color = UiTheme.SURFACE_RAISED if selected else Color(UiTheme.SURFACE_DEEP, 0.9)
	box.border_color = UiTheme.GOLD if selected else (rarity if entry["equipped"] else Color(rarity, 0.45))
	box.set_border_width_all(2 if (selected or entry["equipped"]) else 1)
	box.set_corner_radius_all(6)
	box.set_content_margin_all(3)
	var hover := box.duplicate() as StyleBoxFlat
	hover.bg_color = UiTheme.SURFACE_RAISED.lightened(0.06)
	hover.border_color = UiTheme.GOLD
	btn.add_theme_stylebox_override("normal", box)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)

	var icon := _icon_rect(item_id, 68)
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 4
	icon.offset_top = 4
	icon.offset_right = -4
	icon.offset_bottom = -4
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if entry.has("count") and int(entry["count"]) <= 0:
		icon.modulate = Color(0.45, 0.48, 0.46, 0.6)
	btn.add_child(icon)

	var badge_txt := str(entry.get("badge", ""))
	if not badge_txt.is_empty():
		var badge := Kit.label(badge_txt, 12, UiTheme.GOLD if entry["equipped"] else UiTheme.TEXT)
		badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		badge.offset_left = -36
		badge.offset_right = -5
		badge.offset_top = -20
		badge.offset_bottom = -3
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		badge.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		badge.add_theme_constant_override("outline_size", 4)
		btn.add_child(badge)

	btn.pressed.connect(func() -> void:
		if _selected_id == item_id:
			_on_detail_action()
		else:
			_selected_id = item_id
			_cache.clear()
			_refresh()
	)
	return btn


func _on_detail_action() -> void:
	if Data.FOODS.has(_selected_id):
		_survival.rpc_id(1, "request_eat", _selected_id)
	elif _selected_id == "health_potion":
		_drink_pressed()
	elif Data.AID_ITEMS.has(_selected_id):
		_survival.rpc_id(1, "request_aid", _selected_id)
	elif Data.BUFF_POTIONS.values().has(_selected_id):
		_survival.rpc_id(1, "request_buff_potion", Data.BUFF_POTIONS.find_key(_selected_id))
	elif Data.RECIPES.get(_selected_id, {}).has("slot"):
		_equip(str(Data.RECIPES[_selected_id]["slot"]), _selected_id)


func _style_option(button: Button, worn: bool, icon_id: String) -> void:
	var rarity := ItemIcons.rarity_color(icon_id)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(UiTheme.SURFACE_DEEP, 0.95)
	normal.border_color = UiTheme.GOLD if worn else Color(rarity, 0.5)
	normal.set_border_width_all(2 if worn else 1)
	normal.set_corner_radius_all(5)
	normal.set_content_margin_all(2)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.border_color = UiTheme.GOLD
	hover.bg_color = UiTheme.SURFACE_RAISED
	for state: String in ["normal", "disabled"]:
		button.add_theme_stylebox_override(state, normal)
	for state: String in ["hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, hover)


func _icon_id(slot: String, item: String) -> String:
	return str(Data.SLOT_INFO[slot]["icon"]) if item.is_empty() else item


func _item_name(slot: String, item: String) -> String:
	return str(Data.SLOT_INFO[slot]["default"]) if item.is_empty() else str(Data.RECIPES[item]["name"])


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


func _card(parent: Container, width: float) -> VBoxContainer:
	var card := Kit.card("normal", Vector2(width, 0))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(card.get_theme_stylebox("panel") as StyleBoxFlat).set_content_margin_all(UiTheme.SPACE_M)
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

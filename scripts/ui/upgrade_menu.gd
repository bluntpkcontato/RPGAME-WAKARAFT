extends Control
## Oficina de Aprimoramento (+1 a +5) e Encantamentos Elementais:
## pode ser aberta pelo Bruno (Ferreiro) ou pelo Mestre Aldren (Mago).

const Data = preload("res://scripts/game/game_data.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const ItemIcons = preload("res://scripts/ui/item_icons.gd")

var active := false

var _director: Node
var _player: Node3D
var _anchor := Vector3.ZERO
var _item := ""
var _sig := ""
var _window: PanelContainer
var _list: VBoxContainer
var _empty: Label
var _icon: TextureRect
var _name: Label
var _bonus: Label
var _upgrade_cost: VBoxContainer
var _upgrade_btn: Button
var _enchant_box: VBoxContainer
var _enchant_rows: VBoxContainer
var _status: Label
var _scrap_box: VBoxContainer
var _scrap_text: Label
var _scrap_btn: Button
var _scrap_sure := ""   # peça que já levou o primeiro clique


func _ready() -> void:
	add_to_group("upgrade_menu")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var win: Dictionary = Kit.window("Aprimoramento & Encantamentos / Upgrade & Enchant", "Melhore seus equipamentos (+1 a +5) e aplique auras elementais na arma")
	_window = win["root"]
	_window.custom_minimum_size = Vector2(820, 0)
	_window.mouse_filter = Control.MOUSE_FILTER_STOP
	Kit.modal_shade(self)
	add_child(_window)
	var head := _window.find_child("Title", true, false)
	if head == null:
		head = win["title"].get_parent()
	else:
		head = head.get_parent()
	var close_btn := Kit.button("Fechar · Esc", "secondary")
	close_btn.pressed.connect(close)
	head.add_child(close_btn)

	var body: VBoxContainer = win["body"]
	_empty = Kit.label("Você ainda não possui armas ou armaduras para aprimorar. Forje com o Bruno ou conclua missões!", UiTheme.FONT_BODY, UiTheme.TEXT_DIM)
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty.custom_minimum_size.y = 100
	body.add_child(_empty)
	var columns := HBoxContainer.new()
	columns.name = "EquipmentColumns"
	columns.add_theme_constant_override("separation", UiTheme.SPACE_XL)
	body.add_child(columns)

	var left_scroll := ScrollContainer.new()
	left_scroll.custom_minimum_size = Vector2(330, 300)
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	columns.add_child(left_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", UiTheme.SPACE_XS)
	left_scroll.add_child(_list)

	var detail := VBoxContainer.new()
	detail.custom_minimum_size.x = 400
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", UiTheme.SPACE_XS + 2)
	columns.add_child(detail)

	var item_head := HBoxContainer.new()
	item_head.add_theme_constant_override("separation", UiTheme.SPACE_M)
	detail.add_child(item_head)
	_icon = _icon_rect(64)
	item_head.add_child(_icon)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item_head.add_child(titles)
	_name = Kit.label("", UiTheme.FONT_BODY + 2, UiTheme.TEXT, true)
	titles.add_child(_name)
	_bonus = Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	_bonus.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titles.add_child(_bonus)

	detail.add_child(Kit.eyebrow("Aprimoramento (+1 a +5)"))
	_upgrade_cost = VBoxContainer.new()
	_upgrade_cost.add_theme_constant_override("separation", 2)
	detail.add_child(_upgrade_cost)
	_upgrade_btn = Kit.button("Aprimorar / Upgrade", "primary")
	_upgrade_btn.pressed.connect(func() -> void:
		if not _item.is_empty():
			_director.rpc_id(1, "request_upgrade_gear", _item)
	)
	detail.add_child(_upgrade_btn)

	_enchant_box = VBoxContainer.new()
	_enchant_box.add_theme_constant_override("separation", UiTheme.SPACE_XS + 2)
	detail.add_child(_enchant_box)
	_enchant_box.add_child(Kit.Rule.new())
	_enchant_box.add_child(Kit.eyebrow("Encantamento Elemental (Armas)"))
	_enchant_rows = VBoxContainer.new()
	_enchant_rows.add_theme_constant_override("separation", UiTheme.SPACE_XS)
	_enchant_box.add_child(_enchant_rows)

	_scrap_box = VBoxContainer.new()
	_scrap_box.add_theme_constant_override("separation", UiTheme.SPACE_XS)
	detail.add_child(_scrap_box)
	_scrap_box.add_child(Kit.Rule.new())
	_scrap_box.add_child(Kit.eyebrow("Desmanchar / Salvage"))
	_scrap_text = Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	_scrap_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_scrap_box.add_child(_scrap_text)
	_scrap_btn = Kit.button("", "danger")
	_scrap_btn.name = "Scrap"
	_scrap_btn.pressed.connect(func() -> void:
		if _scrap_sure != _item:      # não tem volta: pede o segundo clique
			_scrap_sure = _item
			_scrap_btn.text = "Não tem volta. Confirmar? / No undo. Sure?"
			return
		_scrap_sure = ""
		_director.get("gear_trade").rpc_id(1, "request_scrap", _item))
	_scrap_box.add_child(_scrap_btn)

	_status = Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(_status)
	visible = false


func open_for(player: Node3D) -> void:
	if player == null or not player.is_multiplayer_authority():
		return
	_player = player
	_director = get_tree().get_first_node_in_group("director")
	_anchor = player.global_position
	_sig = ""
	_set_open(true)
	_refresh()


func close() -> void:
	_set_open(false)


func select(item_id: String) -> void:
	_item = item_id
	_scrap_sure = ""
	_sig = ""
	_refresh()


func _set_open(value: bool) -> void:
	active = value and _director != null and _player != null
	visible = active
	if is_instance_valid(_player):
		_player.set("building", active)


func _process(_delta: float) -> void:
	if not active:
		return
	if not is_instance_valid(_player) or bool(_player.get("downed")) or not bool(_director.call("is_running")) \
			or _player.global_position.distance_to(_anchor) > 4.5:
		_set_open(false)
		return
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if active and (event.is_action_pressed("ui_cancel") \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)):
		_set_open(false)
		get_viewport().set_input_as_handled()


func _owned_upgradeables(peer: int) -> Array[String]:
	var out: Array[String] = []
	for item_id: Variant in _director.get("gear").get(peer, []):
		var sid := str(item_id)
		var slot := str(Data.RECIPES.get(sid, {}).get("slot", ""))
		if slot in ["weapon", "shield"] or Data.ARMOR_FIELDS.has(slot):
			out.append(sid)
	return out


func _refresh() -> void:
	if not active:
		return
	var peer := int(_player.call("peer_id"))
	var stash: Dictionary = _director.get("stash")
	var items := _owned_upgradeables(peer)
	if not _item in items:
		_item = items[0] if not items.is_empty() else ""
	var sig := "%s|%s|%s|%s|%s" % [
		_item, str(items), str(stash),
		str(_director.get("gear_upgrades").get(peer, {})),
		str(_director.get("gear_enchants").get(peer, {})),
	] + str(_director.get("gear_trade").call("of", peer)["locked"]) + str(_director.get("equipped_gear").get(peer, {}))
	if sig == _sig:
		return
	_sig = sig

	for child in _list.get_children():
		child.queue_free()
	for item_id: String in items:
		_list.add_child(_row(item_id, peer))

	var has_item := not _item.is_empty()
	_empty.visible = not has_item
	_window.find_child("EquipmentColumns", true, false).visible = has_item
	_icon.get_parent().visible = has_item
	_upgrade_cost.visible = has_item
	_upgrade_btn.visible = has_item
	_scrap_box.visible = has_item
	_enchant_box.visible = has_item and str(Data.RECIPES.get(_item, {}).get("slot", "")) == "weapon"
	if not has_item:
		_status.text = ""
		_center.call_deferred()
		return

	_scrap_sure = ""
	var gains: Dictionary = _director.get("gear_trade").call("yield_of", peer, _item)
	var pt: Array[String] = []
	var en: Array[String] = []
	for res: String in gains:
		var names := str(Data.RESOURCES[res]["name"]).split(" / ")
		pt.append("%d %s" % [int(gains[res]), names[0]])
		en.append("%d %s" % [int(gains[res]), names[-1]])
	var refusal := str(_director.get("gear_trade").call("scrap_problem", peer, _item, _player.global_position))
	_scrap_text.text = "Devolve: %s / Returns: %s" % [" · ".join(pt), " · ".join(en)]
	_scrap_btn.disabled = not refusal.is_empty()
	_scrap_btn.text = "Desmanchar / Salvage" if refusal.is_empty() else refusal

	var recipe: Dictionary = Data.RECIPES[_item]
	var lvl := int(_director.call("item_upgrade", peer, _item))
	var enc := str(_director.call("item_enchant", peer, _item))
	_icon.texture = ItemIcons.texture_for(_item)
	_icon.texture_filter = ItemIcons.filter_for(_item)
	var title := str(recipe["name"]).split(" / ")[0]
	if lvl > 0:
		title += " +%d" % lvl
	if not enc.is_empty():
		title += " [%s]" % str(Data.ENCHANTS[enc]["name"]).split(" / ")[0]
	_name.text = title
	var slot := str(recipe.get("slot", ""))
	var bonus_extra := "+%d%% dano" % roundi(Data.UPGRADE_WEAPON_DAMAGE * lvl * 100.0) if slot == "weapon" else "+%d%% de bloqueio e de defesa automática" % roundi(Data.UPGRADE_SHIELD_BLOCK * lvl * 100.0) if slot == "shield" else "+%d vida máxima" % roundi(Data.UPGRADE_ARMOR_HEALTH * lvl)
	_bonus.text = str(recipe["info"]).split(" / ")[0] + ("  ·  Atual: %s" % bonus_extra if lvl > 0 else "")

	for child in _upgrade_cost.get_children():
		child.queue_free()
	if lvl >= Data.UPGRADE_MAX:
		_upgrade_cost.add_child(Kit.label("Aprimoramento máximo (+%d) atingido!" % Data.UPGRADE_MAX, UiTheme.FONT_SMALL, UiTheme.OK))
		_upgrade_btn.disabled = true
		_upgrade_btn.text = "Máximo (+%d)" % Data.UPGRADE_MAX
	else:
		var cost: Dictionary = Data.upgrade_cost(_item, lvl)
		for res: String in cost:
			var need := int(cost[res])
			var have := int(stash.get(res, 0))
			var line := HBoxContainer.new()
			line.add_theme_constant_override("separation", UiTheme.SPACE_S)
			line.add_child(Kit.resource_mark(res, 10.0))
			var lbl := Kit.label(str(Data.RESOURCES[res]["name"]).split(" / ")[0], UiTheme.FONT_SMALL, UiTheme.TEXT)
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(lbl)
			line.add_child(Kit.figure("%d/%d" % [mini(have, need), need], UiTheme.FONT_SMALL, UiTheme.OK if have >= need else UiTheme.DANGER))
			_upgrade_cost.add_child(line)
		var prob := str(_director.call("upgrade_problem", peer, _item, _player.global_position))
		_upgrade_btn.disabled = not prob.is_empty()
		_upgrade_btn.text = "Aprimorar para +%d" % (lvl + 1)

	for child in _enchant_rows.get_children():
		child.queue_free()
	if _enchant_box.visible:
		for eid: String in Data.ENCHANT_ORDER:
			var edata: Dictionary = Data.ENCHANTS[eid]
			var card := Kit.card("normal", Vector2(0, 44))
			var erow := HBoxContainer.new()
			erow.add_theme_constant_override("separation", UiTheme.SPACE_S)
			card.add_child(erow)
			erow.add_child(Kit.Swatch.new(edata["color"], 14.0))
			var etexts := VBoxContainer.new()
			etexts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			etexts.add_theme_constant_override("separation", 0)
			erow.add_child(etexts)
			var ename := str(edata["name"]).split(" / ")[0]
			etexts.add_child(Kit.label("%s · %s" % [ename, str(edata["info"]).split(" / ")[0]], UiTheme.FONT_CAPTION + 1, UiTheme.TEXT, true))
			var c_parts: Array[String] = []
			for res: String in edata["cost"]:
				var need := int(edata["cost"][res])
				var have := int(stash.get(res, 0))
				c_parts.append("%s %d/%d" % [str(Data.RESOURCES[res]["name"]).split(" / ")[0], mini(have, need), need])
			etexts.add_child(Kit.label(" · ".join(c_parts), UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM))
			var eprob := str(_director.call("enchant_problem", peer, _item, eid, _player.global_position))
			var ebtn := Kit.button("Ativo" if enc == eid else "Encantar", "primary" if enc == eid or eprob.is_empty() else "secondary")
			ebtn.disabled = not eprob.is_empty()
			ebtn.pressed.connect(func() -> void: _director.rpc_id(1, "request_enchant_gear", _item, eid))
			erow.add_child(ebtn)
			_enchant_rows.add_child(card)
	_center.call_deferred()


func _row(item_id: String, peer: int) -> Button:
	var recipe: Dictionary = Data.RECIPES[item_id]
	var lvl := int(_director.call("item_upgrade", peer, item_id))
	var enc := str(_director.call("item_enchant", peer, item_id))
	var button := Kit.button("", "primary" if item_id == _item else "secondary")
	button.custom_minimum_size.y = 46
	button.pressed.connect(select.bind(item_id))
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", UiTheme.SPACE_S)
	button.add_child(row)
	var icon := _icon_rect(34)
	icon.texture = ItemIcons.texture_for(item_id)
	icon.texture_filter = ItemIcons.filter_for(item_id)
	row.add_child(icon)
	var label_text := str(recipe["name"]).split(" / ")[0]
	if lvl > 0:
		label_text += " +%d" % lvl
	if not enc.is_empty():
		label_text += " · %s" % str(Data.ENCHANTS[enc]["name"]).split(" / ")[0]
	var title := Kit.label(label_text, UiTheme.FONT_SMALL + 1, UiTheme.TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.clip_text = true
	row.add_child(title)
	return button


func _icon_rect(edge: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2.ONE * edge
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _center() -> void:
	var vp := get_viewport_rect().size
	_window.size = _window.get_combined_minimum_size()
	_window.size.x = minf(_window.size.x, vp.x - 24.0)
	_window.size.y = minf(_window.size.y, vp.y - 24.0)
	_window.global_position = ((vp - _window.size) * 0.5).floor().clamp(Vector2(12, 12), vp - _window.size - Vector2(12, 12))

extends Control
## Loja Nômade do Elfo Viajante: aba de Compra (poções, provisões, materiais e
## armaduras raras por ouro) e aba de Venda (venda de saques, recursos e poções
## da bolsa pessoal, armas e armaduras sem uso) e Recomprar as últimas vendas. Esc, botão direito ou afastar-se fecham.

const Data = preload("res://scripts/game/game_data.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Style = preload("res://scripts/ui/front_style.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const ItemIcons = preload("res://scripts/ui/item_icons.gd")

const BUY_CATS := [
	["all", "Tudo / All"],
	["potions", "Poções / Potions"],
	["items", "Itens / Items"],
	["weapons", "Armas / Weapons"],
]

const SELL_CATS := [
	["loot", "Materiais e poções / Materials and potions"],
	["gear", "Armas e armaduras / Weapons and armor"],
	["back", "Recomprar / Buy back"],
]
const ItemCard = preload("res://scripts/ui/item_card.gd")
const Trade = preload("res://scripts/game/gear_trade.gd")
## Peça melhorada ou de missão pede um segundo clique dentro deste tempo.
const CONFIRM_SECONDS := 3.0

var active := false

var _director: Node
var _player: Node3D
var _elf: Node3D
var _mode := "buy"     # "buy" ou "sell"
var _cat := "all"      # filtro da aba Comprar
var _sig := ""
var _window: PanelContainer
var _gold_value: Label
var _tab_buy: Button
var _tab_sell: Button
var _cat_bar: HBoxContainer
var _cat_buttons := {}
var _sell_cat := "loot"
var _sell_bar: HBoxContainer
var _sell_buttons := {}
var _card: ItemCard
var _list: VBoxContainer
var _hint: Label


func _ready() -> void:
	add_to_group("elf_shop_menu")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var win: Dictionary = Kit.window(
		"Elfo Viajante — Loja Nômade / Traveling Elf — Wandering Shop",
		"Compre poções, itens e armas simples ou venda seus saques por ouro / Buy potions, items and simple weapons or sell your loot for gold"
	)
	_window = win["root"]
	_window.custom_minimum_size = Vector2(780, 0)
	_window.mouse_filter = Control.MOUSE_FILTER_STOP
	Kit.modal_shade(self)
	add_child(_window)
	var body: VBoxContainer = win["body"]

	# Topo: abas Comprar / Vender + saldo de ouro em destaque
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", UiTheme.SPACE_M)
	body.add_child(top)
	var mode_tabs := Kit.tabs(["Comprar / Buy", "Vender / Sell"], 0)
	top.add_child(mode_tabs)
	_tab_buy = mode_tabs.get_child(0) as Button
	_tab_buy.pressed.connect(func() -> void: _set_mode("buy"))
	_tab_sell = mode_tabs.get_child(1) as Button
	_tab_sell.pressed.connect(func() -> void: _set_mode("sell"))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	var purse := HBoxContainer.new()
	purse.add_theme_constant_override("separation", 6)
	purse.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(purse)
	purse.add_child(Kit.resource_mark("gold", 16.0))
	_gold_value = Kit.figure("0 ouro", UiTheme.FONT_BODY + 2, UiTheme.GOLD)
	purse.add_child(_gold_value)

	# Filtros de categoria da aba Comprar
	_cat_bar = HBoxContainer.new()
	_cat_bar.add_theme_constant_override("separation", UiTheme.SPACE_S)
	body.add_child(_cat_bar)
	for row: Array in BUY_CATS:
		var cid: String = row[0]
		var btn := Style.button(str(row[1]), "secondary", 30)
		Style.style_chip(btn, cid == _cat)
		btn.pressed.connect(func() -> void: _set_cat(cid))
		_cat_bar.add_child(btn)
		_cat_buttons[cid] = btn

	_sell_bar = HBoxContainer.new()
	_sell_bar.add_theme_constant_override("separation", UiTheme.SPACE_S)
	body.add_child(_sell_bar)
	for row: Array in SELL_CATS:
		var btn := Style.button(str(row[1]), "secondary", 30)
		btn.pressed.connect(show_sell.bind(str(row[0])))
		_sell_bar.add_child(btn)
		_sell_buttons[row[0]] = btn

	body.add_child(Kit.Rule.new())

	# Lista rolável de itens
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(740, 372)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", UiTheme.SPACE_M)
	body.add_child(columns)
	columns.add_child(scroll)
	_card = ItemCard.new()
	_card.name = "ItemCard"
	columns.add_child(_card)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_right", 12)
	pad.add_theme_constant_override("margin_bottom", 6)
	scroll.add_child(pad)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", UiTheme.SPACE_XS + 2)
	pad.add_child(_list)

	body.add_child(Kit.Rule.new())

	# Rodapé: dica + botão Fechar
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", UiTheme.SPACE_S)
	body.add_child(foot)
	_hint = Kit.label("Esc ou botão direito para fechar / Esc or right-click to close", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_hint)
	var close_btn := Kit.button("Fechar / Close", "secondary")
	close_btn.pressed.connect(close)
	foot.add_child(close_btn)

	visible = false


## Chamado pelo jogador ao interagir com o Elfo Viajante.
func open_for(player: Node3D, elf: Node3D = null) -> void:
	if not player.is_multiplayer_authority():
		return
	_player = player
	_elf = elf if elf != null else get_tree().get_first_node_in_group("traveling_elf") as Node3D
	_director = get_tree().get_first_node_in_group("director")
	_sig = ""
	_set_open(true)
	_card.setup(_director, player)
	_refresh()


## Abre a aba Vender em "loot", "gear" ou "back".
func show_sell(cat: String) -> void:
	_mode = "sell"
	_sell_cat = cat
	_sig = ""
	_refresh()


func close() -> void:
	_set_open(false)


func _set_mode(mode: String) -> void:
	_mode = mode
	_sig = ""
	_refresh()


func _set_cat(cat: String) -> void:
	_cat = cat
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
	if not is_instance_valid(_player) or bool(_player.get("downed")) or not bool(_director.call("is_running")):
		_set_open(false)
		return
	if is_instance_valid(_elf):
		var d := Vector2(_player.global_position.x - _elf.global_position.x, _player.global_position.z - _elf.global_position.z).length()
		if d > 6.0:
			_set_open(false)
			return
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if active and (event.is_action_pressed("ui_cancel") \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)):
		_set_open(false)
		get_viewport().set_input_as_handled()


func _refresh() -> void:
	if not active:
		return
	var peer: int = _player.call("peer_id")
	var stash: Dictionary = _director.get("stash")
	var survival: Node = _director.get("survival")
	var bag: Dictionary = survival.call("status", peer) if survival != null else {}
	var owned_gear: Array = _director.get("gear").get(peer, [])
	var sig := "%s|%s|%s|%s|%s|%s|%s|%s" % [_mode, _cat, _sell_cat, stash, bag, owned_gear, _director.get("gear_trade").call("of", peer), _director.get("equipped_gear").get(peer, {})]
	if sig == _sig:
		return
	_sig = sig

	var gold := int(stash.get("gold", 0))
	_gold_value.text = "%d ouro" % gold
	Kit.select_tab(_tab_buy.get_parent() as HBoxContainer, 0 if _mode == "buy" else 1)
	_cat_bar.visible = _mode == "buy"
	_sell_bar.visible = _mode == "sell"
	for cid: String in _sell_buttons:
		Style.style_chip(_sell_buttons[cid] as Button, cid == _sell_cat)
	_card.refresh()
	for cid: String in _cat_buttons:
		Style.style_chip(_cat_buttons[cid] as Button, cid == _cat)

	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()

	if _mode == "buy":
		_fill_buy_list(peer, stash, bag)
	elif _sell_cat == "gear":
		_fill_gear_list(peer)
	elif _sell_cat == "back":
		_fill_back_list(peer)
	else:
		_fill_sell_list(stash, bag)
	_center.call_deferred()


func _fill_buy_list(peer: int, stash: Dictionary, bag: Dictionary) -> void:
	for entry: Dictionary in Data.ELF_SHOP_BUY:
		if _cat != "all" and str(entry.get("cat", "")) != _cat:
			continue
		var item_id := str(entry["id"])
		if not Data.weapon_usable(item_id, _director.call("player_class", peer)):
			continue
		var kind := str(entry["kind"])
		var price := int(entry["price"])
		var title := item_id
		var desc := str(entry.get("info", ""))
		var have_text := ""
		if kind == "potion":
			var r: Dictionary = Data.RECIPES.get(item_id, {})
			title = str(r.get("name", item_id))
			desc = str(r.get("info", desc))
			have_text = "Bolsa: %d/%d" % [int(bag.get(item_id, 0)), Data.consumable_cap(item_id)]
		elif kind == "resource":
			var rd: Dictionary = Data.RESOURCES.get(item_id, {})
			title = str(rd.get("name", item_id))
			have_text = "Estoque: %d" % int(stash.get(item_id, 0))
		elif kind == "gear":
			var rg: Dictionary = Data.RECIPES.get(item_id, {})
			title = str(rg.get("name", item_id))
			desc = str(rg.get("info", desc))
			have_text = "Já possui / Owned" if _director.call("owns_gear", peer, item_id) else ("Arma / Weapon" if rg.get("slot", "") == "weapon" else "Peça de armadura / Armor piece")

		var problem: String = _director.call("elf_buy_problem", peer, item_id, _player.global_position)
		var card := _make_row_panel(item_id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UiTheme.SPACE_S)
		card.add_child(row)

		row.add_child(_make_icon(item_id, kind == "resource"))
		var text_col := VBoxContainer.new()
		text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_col.add_theme_constant_override("separation", 1)
		row.add_child(text_col)
		var name_lbl := Kit.label(title, UiTheme.FONT_BODY, ItemIcons.rarity_color(item_id) if kind == "gear" else UiTheme.TEXT, true)
		text_col.add_child(name_lbl)
		var desc_pt := desc.get_slice(" / ", 0)
		var desc_en := desc.get_slice(" / ", 1) if " / " in desc else desc_pt
		var have_pt := have_text.get_slice(" / ", 0)
		var have_en := have_text.get_slice(" / ", 1) if " / " in have_text else have_pt
		text_col.add_child(Kit.label("%s  ·  %s / %s  ·  %s" % [desc_pt, have_pt, desc_en, have_en], UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM))

		var price_box := HBoxContainer.new()
		price_box.add_theme_constant_override("separation", 4)
		price_box.alignment = BoxContainer.ALIGNMENT_END
		price_box.custom_minimum_size.x = 84
		row.add_child(price_box)
		price_box.add_child(Kit.resource_mark("gold", 12.0))
		price_box.add_child(Kit.figure(str(price), UiTheme.FONT_BODY, UiTheme.GOLD if int(stash.get("gold", 0)) >= price else UiTheme.DANGER))

		var buy_btn := Kit.button("Comprar / Buy", "primary" if problem.is_empty() else "secondary")
		buy_btn.custom_minimum_size.x = 132
		buy_btn.disabled = not problem.is_empty()
		if not problem.is_empty():
			buy_btn.tooltip_text = problem
		buy_btn.pressed.connect(func() -> void: _director.rpc_id(1, "request_elf_buy", item_id))
		row.add_child(buy_btn)
		_list.add_child(card)


func _fill_sell_list(stash: Dictionary, bag: Dictionary) -> void:
	var items: Array[Dictionary] = []
	# 1) Itens vendáveis na bolsa pessoal (poções)
	var bag_keys := ["health_potion", "mana_potion", "bandage", "antidote", "strength_potion", "defense_potion", "regen_elixir", "fire_ward_potion"]
	for k: String in bag_keys:
		var qty := int(bag.get(k, 0))
		var unit := Data.elf_sell_price(k)
		if qty > 0 and unit > 0:
			var label := str(Data.RECIPES.get(k, {}).get("name", k))
			items.append({"id": k, "name": label, "qty": qty, "unit": unit, "from_bag": true})
	# 2) Recursos, ingredientes e saques no estoque do grupo
	for res_id: String in Data.RESOURCES:
		if res_id == "gold":
			continue
		var qty := int(stash.get(res_id, 0))
		var unit := Data.elf_sell_price(res_id)
		if qty > 0 and unit > 0:
			items.append({"id": res_id, "name": str(Data.RESOURCES[res_id]["name"]), "qty": qty, "unit": unit, "from_bag": false})

	# Ordena por valor unitário decrescente (saques valiosos aparecem primeiro)
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["unit"]) > int(b["unit"]))

	if items.is_empty():
		var empty := Kit.label(
			"Nenhum item disponível para venda no momento. Colete recursos, poções ou saques de monstros! / Nothing to sell right now. Gather loot, potions or resources!",
			UiTheme.FONT_BODY,
			UiTheme.TEXT_DIM
		)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.custom_minimum_size.x = 680
		_list.add_child(empty)
		return

	for entry: Dictionary in items:
		var item_id := str(entry["id"])
		var qty := int(entry["qty"])
		var unit := int(entry["unit"])
		var from_bag := bool(entry["from_bag"])

		var card := _make_row_panel(item_id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UiTheme.SPACE_S)
		card.add_child(row)

		row.add_child(_make_icon(item_id, not from_bag))
		var text_col := VBoxContainer.new()
		text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_col.add_theme_constant_override("separation", 1)
		row.add_child(text_col)
		var source_pt := "Bolsa pessoal" if from_bag else "Estoque"
		var source_en := "Personal bag" if from_bag else "Stash"
		var name_pt := str(entry["name"]).get_slice(" / ", 0)
		var name_en := str(entry["name"]).get_slice(" / ", 1) if " / " in str(entry["name"]) else name_pt
		text_col.add_child(Kit.label("%s (x%d) / %s (x%d)" % [name_pt, qty, name_en, qty], UiTheme.FONT_BODY, UiTheme.TEXT, true))
		text_col.add_child(Kit.label("%s  ·  +%d ouro cada  (Total: %d) / %s  ·  +%d gold each  (Total: %d)" % [source_pt, unit, unit * qty, source_en, unit, unit * qty], UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM))

		var b1 := Kit.button("Vender 1 (+%d)" % unit, "secondary")
		b1.pressed.connect(func() -> void: _director.rpc_id(1, "request_elf_sell", item_id, 1, from_bag))
		row.add_child(b1)

		if qty >= 5:
			var b5 := Kit.button("x5 (+%d)" % (unit * 5), "secondary")
			b5.pressed.connect(func() -> void: _director.rpc_id(1, "request_elf_sell", item_id, 5, from_bag))
			row.add_child(b5)

		if qty > 1:
			var ball := Kit.button("Tudo (+%d)" % (unit * qty), "accent")
			ball.pressed.connect(func() -> void: _director.rpc_id(1, "request_elf_sell", item_id, qty, from_bag))
			row.add_child(ball)

		_list.add_child(card)


## Peças da mochila: as que dá para vender primeiro, da mais valiosa para a mais barata.
func _fill_gear_list(peer: int) -> void:
	var trade: Node = _director.get("gear_trade")
	var pieces: Array = (_director.get("gear").get(peer, []) as Array).filter(func(id: String) -> bool: return Trade.is_piece(id))
	pieces.sort_custom(func(a: String, b: String) -> bool:
		var fa := str(trade.call("part_problem", peer, a)).is_empty()
		var fb := str(trade.call("part_problem", peer, b)).is_empty()
		if fa != fb:
			return fa
		var va := int(trade.call("value_of", peer, a))
		var vb := int(trade.call("value_of", peer, b))
		return va > vb if va != vb else a < b)
	if pieces.is_empty():
		_empty_note("Nenhuma arma ou armadura na mochila. O que está no baú precisa ser retirado antes. / No weapon or armor in the backpack. Take it out of the chest first.")
	for id: String in pieces:
		var problem := str(trade.call("part_problem", peer, id))
		var price := int(trade.call("value_of", peer, id))
		var careful := int(_director.call("item_upgrade", peer, id)) > 0 or not str(_director.call("item_enchant", peer, id)).is_empty() \
				or bool(Data.SETS.get(Data.RECIPES[id].get("set", ""), {}).get("quest_only", false))
		var row := _piece_row(id, ItemCard.name_of(_director, peer, id), problem)
		var sell := Kit.button("Vender +%d / Sell +%d" % [price, price], "accent" if problem.is_empty() else "secondary")
		sell.name = "Sell"
		sell.custom_minimum_size.x = 150
		sell.disabled = not problem.is_empty()
		sell.pressed.connect(func() -> void:
			if careful and not sell.has_meta("sure"):
				sell.set_meta("sure", true)
				sell.text = "Confirmar? / Sure?"
				get_tree().create_timer(CONFIRM_SECONDS).timeout.connect(func() -> void:
					if is_instance_valid(sell):
						sell.remove_meta("sure")
						sell.text = "Vender +%d / Sell +%d" % [price, price])
				return
			trade.rpc_id(1, "request_sell", id))
		row.add_child(sell)


func _fill_back_list(peer: int) -> void:
	var trade: Node = _director.get("gear_trade")
	var sales: Array = trade.call("of", peer)["back"]
	if sales.is_empty():
		_empty_note("O Elfo guarda as suas últimas %d peças vendidas e devolve pelo mesmo preço. / The Elf keeps your last %d sold pieces and returns them at the same price." % [Trade.BACK_MAX, Trade.BACK_MAX])
	for sale: Dictionary in sales:
		var id := str(sale["item"])
		var names := str(Data.RECIPES[id]["name"]).split(" / ")
		var tail := " +%d" % int(sale["up"]) if int(sale["up"]) > 0 else ""
		var problem := str(trade.call("rebuy_problem", peer, id))
		var row := _piece_row(id, "%s%s / %s%s" % [names[0], tail, names[-1], tail], problem)
		var back := Kit.button("Recomprar -%d / Buy back -%d" % [int(sale["price"]), int(sale["price"])], "primary" if problem.is_empty() else "secondary")
		back.name = "Rebuy"
		back.custom_minimum_size.x = 160
		back.disabled = not problem.is_empty()
		back.pressed.connect(func() -> void: trade.rpc_id(1, "request_rebuy", id))
		row.add_child(back)


func _piece_row(id: String, title: String, problem: String) -> HBoxContainer:
	var panel := _make_row_panel(id)
	panel.name = id
	_list.add_child(panel)
	var row := HBoxContainer.new()
	row.name = "Row"
	row.add_theme_constant_override("separation", UiTheme.SPACE_S)
	panel.add_child(row)
	row.add_child(_make_icon(id, false))
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 1)
	row.add_child(texts)
	texts.add_child(Kit.label(title, UiTheme.FONT_BODY, ItemIcons.rarity_color(id), true))
	var about := str(Data.RECIPES[id].get("info", "")) if problem.is_empty() else problem
	var line := Kit.label(about, UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM if problem.is_empty() else UiTheme.WARN)
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	texts.add_child(line)
	return row


func _empty_note(text: String) -> void:
	var note := Kit.label(text, UiTheme.FONT_BODY, UiTheme.TEXT_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 680
	_list.add_child(note)


func _make_row_panel(item_id: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_entered.connect(func() -> void: _card.show_item(item_id))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.09, 0.72)
	sb.border_color = Color(0.32, 0.36, 0.32, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	p.add_theme_stylebox_override("panel", sb)
	return p


func _make_icon(item_id: String, is_resource: bool) -> Control:
	if is_resource and Data.RESOURCES.has(item_id) and not ItemIcons.painted(item_id) and not ItemIcons.STAND_IN.has(item_id):
		var box := CenterContainer.new()
		box.custom_minimum_size = Vector2(36, 36)
		box.add_child(Kit.resource_mark(item_id, 18.0))
		return box
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(36, 36)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = ItemIcons.texture_for(item_id)
	icon.texture_filter = ItemIcons.filter_for(item_id)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _center() -> void:
	_window.size = _window.get_combined_minimum_size()
	_window.global_position = ((get_viewport_rect().size - _window.size) * 0.5).floor()

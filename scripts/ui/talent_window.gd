extends Control
## Tela do herói (P, ou o botão na mochila): a árvore com os atributos nas raízes
## e os poderes nos galhos (power_tree.gd), a barra 1–5 e as pedras. Clicar gasta o
## ponto; o anfitrião confere (request_learn / request_attr). "Refazer" devolve tudo
## na fogueira inicial.

const Talents = preload("res://scripts/game/talents.gd")
const Attributes = preload("res://scripts/game/attributes.gd")
const Swimming = preload("res://scripts/game/swimming.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const Stones = preload("res://scripts/game/stones.gd")
const StoneGem = preload("res://scripts/ui/stone_gem.gd")
const PowerTree = preload("res://scripts/ui/power_tree.gd")
const Basics = preload("res://scripts/game/basics.gd")
const WoodlandArt = preload("res://scripts/ui/woodland_art.gd")

const CLASS_NAMES := {"guardian": "Guardião", "arcanist": "Arcanista", "ranger": "Patrulheiro", "druid": "Druida", "necromancer": "Necromante"}

var _player: Node3D
var _director: Node
var _window: PanelContainer
var _crest: TextureRect
var _title: Label
var _subtitle: Label
var _xp_bar: Kit.Meter
var _points_tag: PanelContainer
var _status: Label
var _respec: Button
var _elements: HBoxContainer      # troca de elemento do Arcanista, na aba da barra
var _element_btns := {}
var _built_for := ""
var _sig := ""
var _page := 1 # 0 e 1 árvore (atributos e poderes juntos), 2 barra 1-5, 3 pedras, 4 golpes
var _stone_box: VBoxContainer
var _basic_box: VBoxContainer      # golpe de cada botão do mouse
var _basic_look := ""
var _tabs: HBoxContainer
var _tree_box: HBoxContainer
var _tree: PowerTree
var _look := ["", ""] # o que o painel ao lado explica: [talent/attr, id]
var _side := {} # rótulos do painel
var _bar_box: VBoxContainer
var _slots: Array[PowerTile] = []
var _bar_powers: GridContainer      # em cima os do estilo, embaixo os cinco à escolha
var _bar_name: Label
var _bar_info: Label
var _bar_look := ""
var _selected_slot := 0


func _ready() -> void:
	add_to_group("talent_window")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade := ColorRect.new()
	shade.color = Color(UiTheme.CHARCOAL, 0.62)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	var win: Dictionary = Kit.window("Poderes", " ")
	_window = win["root"]
	_window.custom_minimum_size = Vector2(1040, 0)
	_window.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_window)
	_title = win["title"]
	var head := _title.get_parent()
	_crest = TextureRect.new()
	_crest.texture = WoodlandArt.class_crest("guardian")
	_crest.custom_minimum_size = Vector2(30, 30)
	_crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_crest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_crest)
	head.move_child(_crest, 0)
	_subtitle = head.get_child(head.get_child_count() - 1) as Label
	var close := Kit.button("Fechar · P", "secondary")
	close.pressed.connect(close_window)
	head.add_child(close)
	var body: VBoxContainer = win["body"]
	body.add_theme_constant_override("separation", UiTheme.SPACE_M)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", UiTheme.SPACE_L)
	body.add_child(top)
	_tabs = Kit.tabs(["Árvore", "Barra 1–5", "Pedras", "Golpes"], 0)
	top.add_child(_tabs)
	for i in _tabs.get_child_count():
		(_tabs.get_child(i) as Button).pressed.connect(show_page.bind(i + 1))
	_xp_bar = Kit.meter(UiTheme.PROGRESS, 14, 0.0)
	_xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_xp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_xp_bar)
	_points_tag = Kit.tag("", UiTheme.ACCENT)
	_points_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_points_tag)
	_tree_box = HBoxContainer.new()
	_tree_box.add_theme_constant_override("separation", UiTheme.SPACE_XL)
	body.add_child(_tree_box)
	_tree = PowerTree.new()
	_tree.picked.connect(func(kind: String, id: String) -> void:
		if kind == "attr":
			add_attr(id)
		else:
			learn(id)
	)
	_tree.looked.connect(func(kind: String, id: String) -> void:
		_look = [kind, id]
		_sig = ""
	)
	_tree_box.add_child(_tree)
	_tree_box.add_child(_make_side())
	_bar_box = VBoxContainer.new()
	_bar_box.add_theme_constant_override("separation", UiTheme.SPACE_M)
	body.add_child(_bar_box)
	_bar_box.add_child(Kit.heading("Sua barra", UiTheme.FONT_BODY + 2))
	var slot_row := HBoxContainer.new()
	slot_row.add_theme_constant_override("separation", UiTheme.SPACE_L)
	_bar_box.add_child(slot_row)
	for i in 5:
		var tile := PowerTile.new()
		tile.key = str(i + 1)
		tile.pressed.connect(func() -> void:
			_selected_slot = i
			_sig = ""
		)
		slot_row.add_child(tile)
		_slots.append(tile)
	var clear_btn := Kit.button("Esvaziar atalho", "secondary")
	clear_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	clear_btn.pressed.connect(func() -> void: equip_power(_selected_slot, ""))
	slot_row.add_child(clear_btn)
	_bar_box.add_child(Kit.Rule.new())
	_bar_box.add_child(Kit.heading("Poderes da classe: leve os cinco que quiser", UiTheme.FONT_BODY + 2))
	_elements = HBoxContainer.new()
	_elements.add_theme_constant_override("separation", UiTheme.SPACE_S)
	_bar_box.add_child(_elements)
	var style_lbl := Kit.eyebrow("Elemento:", UiTheme.TEXT_DIM)
	style_lbl.name = "StyleLabel"
	_elements.add_child(style_lbl)
	for cls_key: String in ["arcanist", "druid"]:
		for key: String in GameData.CLASS_STYLES[cls_key]:
			var pick := Kit.button("", "secondary")
			pick.name = "Element_" + key
			pick.set_meta("class_id", cls_key)
			pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pick.pressed.connect(pick_style.bind(key))
			_elements.add_child(pick)
			_element_btns[key] = pick
	_bar_powers = GridContainer.new()
	_bar_powers.columns = 5
	_bar_powers.add_theme_constant_override("h_separation", UiTheme.SPACE_L)
	_bar_powers.add_theme_constant_override("v_separation", UiTheme.SPACE_S)
	_bar_box.add_child(_bar_powers)
	_bar_name = Kit.label("", UiTheme.FONT_HEADING, UiTheme.TEXT, true)
	_bar_box.add_child(_bar_name)
	_bar_info = Kit.label("", UiTheme.FONT_BODY, UiTheme.TEXT_DIM)
	_bar_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bar_info.custom_minimum_size.y = 48
	_bar_box.add_child(_bar_info)
	_stone_box = VBoxContainer.new()
	_stone_box.add_theme_constant_override("separation", UiTheme.SPACE_S)
	body.add_child(_stone_box)
	_basic_box = VBoxContainer.new()
	_basic_box.add_theme_constant_override("separation", UiTheme.SPACE_M)
	body.add_child(_basic_box)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", UiTheme.SPACE_M)
	body.add_child(foot)
	_status = Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_MUTED)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(_status)
	visible = false


func open_for(player: Node3D, director: Node) -> void:
	if player == null or director == null:
		return
	_player = player
	_director = director
	_player.set("inventory_open", true)
	_look = ["", ""]
	show_page(1)
	_refresh()
	show()
	_center.call_deferred()


## Centered on screen at its own size. Wrapping labels only report their
## real height once laid out, so it settles again on the next frame.
func _center(settle := true) -> void:
	_window.size = Vector2.ZERO
	_window.reset_size()
	_window.global_position = ((get_viewport_rect().size - _window.size) * 0.5).floor()
	if settle and is_inside_tree():
		await get_tree().process_frame
		_center(false)


func close_window() -> void:
	if is_instance_valid(_player):
		_player.set("inventory_open", false)
	_player = null
	hide()


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("room_menu") or event.is_action_pressed("talents") or event.is_action_pressed("inventory")):
		close_window()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not visible:
		return
	if not is_instance_valid(_player) or not _player.call("is_alive") or not _director.call("is_running"):
		close_window()
		return
	_refresh()


func show_page(page: int) -> void:
	_page = page
	_sig = ""
	Kit.select_tab(_tabs, maxi(page - 1, 0))
	if _player != null and is_instance_valid(_player):
		_refresh()


## Painel ao lado da árvore: explica o poder ou atributo sob o mouse.
func _make_side() -> VBoxContainer:
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 250
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", UiTheme.SPACE_S)
	for key: String in ["talents", "attrs"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UiTheme.SPACE_S)
		side.add_child(row)
		var count := Kit.figure("0", 26, UiTheme.ACCENT)
		count.custom_minimum_size.x = 30
		row.add_child(count)
		var what := Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
		what.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(what)
		_side[key] = count
		_side[key + "_text"] = what
	side.add_child(Kit.Rule.new())
	for entry: Array in [["name", UiTheme.FONT_HEADING + 2, UiTheme.TEXT, true], ["path", UiTheme.FONT_SMALL, UiTheme.ACCENT, false],
			["info", UiTheme.FONT_BODY, UiTheme.TEXT, false], ["more", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM, false], ["note", UiTheme.FONT_SMALL, UiTheme.WARN, false]]:
		var text := Kit.label("", entry[1], entry[2], entry[3])
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size.x = 250
		side.add_child(text)
		_side[entry[0]] = text
	var grow := Control.new()
	grow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(grow)
	side.add_child(Kit.Rule.new())
	var swim := Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	swim.name = "Swim"
	swim.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	swim.custom_minimum_size.x = 250
	side.add_child(swim)
	_side["swim"] = swim
	_respec = Kit.button("Refazer · %d essência" % Talents.RESPEC_COST["essence"], "danger")
	_respec.pressed.connect(_on_respec)
	side.add_child(_respec)
	return side


func _refresh_side(class_id: String, level: int, xp: int, talents: Dictionary, attrs: Dictionary) -> void:
	var free := Talents.points_left(xp, talents)
	var attr_free := Attributes.points_left(level, attrs)
	for entry: Array in [["talents", free, "de poder"], ["attrs", attr_free, "de atributo"]]:
		(_side[entry[0]] as Label).text = str(entry[1])
		(_side[entry[0]] as Label).add_theme_color_override("font_color", UiTheme.ACCENT if entry[1] > 0 else UiTheme.TEXT_MUTED)
		(_side[entry[0] + "_text"] as Label).text = ("ponto livre " if entry[1] == 1 else "pontos livres ") + entry[2]
	var meters := float(_director.call("swim_meters", int(_player.call("peer_id"))))
	var swim_level := Swimming.level_for(meters)
	var swum: Array = Swimming.level_progress(meters)
	(_side["swim"] as Label).text = "Natação nível %d · fôlego de %d s\n%s" % [swim_level, roundi(Swimming.breath_for(swim_level)),
			"Nível máximo" if int(swum[1]) == 0 else "%d de %d m nadados para o próximo" % [swum[0], swum[1]]]
	var id: String = _look[1]
	var title := CLASS_NAMES.get(class_id, class_id) as String
	var path := "Nível %d" % level
	var info := "Passe o mouse num poder para ler o que ele faz. Clique para gastar o ponto."
	var more := "O nível já deu +%d%% de vida e +%d%% de dano." % [(level - 1) * 3, (level - 1) * 2]
	var note := ""
	if _look[0] == "attr":
		var rank := int(attrs.get(id, 0))
		var problem := Attributes.problem(level, attrs, id)
		title = str(Attributes.INFO[id]["name"])
		path = "Atributo · %d de %d" % [rank, Attributes.MAX_RANK]
		info = str(Attributes.INFO[id]["info"]) + " por ponto."
		more = "Principal da sua classe: também dá +%d%% de dano por ponto." % roundi(Attributes.PRIMARY_DAMAGE * 100.0) if Attributes.PRIMARY.get(class_id, "") == id else ""
		if rank < Attributes.MAX_RANK:
			var cost := Attributes.next_cost(rank)
			note = "Subir custa %d ponto%s" % [cost, "" if cost == 1 else "s"] + ("" if problem.is_empty() else ": faltam pontos")
		else:
			note = "No máximo"
	elif _look[0] == "talent":
		var data := Talents.node(class_id, id)
		var rank := int(talents.get(id, 0))
		var problem := tr(Talents.learn_problem(class_id, xp, talents, id))
		title = tr(str(data["name"]))
		path = "%s · grau %d de %d" % [str(Talents.TREES[class_id]["branches"][int(data["branch"])]["name"]).split(" / ")[0], rank, int(data["max"])]
		info = tr(str(data["info"])) + "."
		more = "Escolhe a subclasse: os outros galhos fecham daqui para cima." if int(data["row"]) == Talents.SUBCLASS_ROW and rank == 0 else ""
		note = "Clique para aprender" if problem.is_empty() else problem
	for entry: Array in [["name", title], ["path", path], ["info", info], ["more", more], ["note", note]]:
		(_side[entry[0]] as Label).text = entry[1]
		(_side[entry[0]] as Label).visible = not str(entry[1]).is_empty()
	(_side["path"] as Label).add_theme_color_override("font_color", UiTheme.CLASS_COLORS.get(class_id, UiTheme.ACCENT))
	(_side["note"] as Label).add_theme_color_override("font_color", UiTheme.OK if note.begins_with("Clique") else UiTheme.WARN)


## Gasta um ponto de atributo (também usado pelos testes).
func add_attr(id: String) -> bool:
	if _player == null:
		return false
	if not str(_director.call("attr_problem", int(_player.call("peer_id")), id)).is_empty():
		return false
	_director.rpc_id(1, "request_attr", id)
	return true


func _class_id() -> String:
	return str(_player.get("class_id"))


func _refresh() -> void:
	var class_id := _class_id()
	if class_id != _built_for:
		_built_for = class_id
		_look = ["", ""]
		_tree.build(class_id)
	var peer := int(_player.call("peer_id"))
	var xp := int(_director.call("xp_of", peer))
	var talents: Dictionary = _director.call("talents_of", peer)
	var attrs: Dictionary = _director.call("attrs_of", peer)
	var equipped: Array = _director.call("equipped_powers", peer, class_id)
	var by_fire := float(_director.call("shelter_healing", _player.global_position)) > 0.0
	var sig := "%s|%s|%s|" % [_director.call("basics_of", peer), _basic_look, _director.call("style_of", peer)]
	sig += "%s|%s|%s|%s|%d|%s|%s|%s|%d|%d|%d" % [_look, _bar_look, _director.get("progress").get(peer, {}).get("stones", {}), by_fire, xp, str(talents), str(attrs), str(equipped), int(_director.get("stash").get("essence", 0)), _page, _selected_slot]
	sig += "|%d|%s" % [int(_director.call("swim_meters", peer)), _director.call("swap_target", peer)]
	if sig == _sig:
		return
	_sig = sig
	_center.call_deferred()
	var level := Talents.level_for(xp)
	var free := Talents.points_left(xp, talents)
	_title.text = "Herói · %s" % CLASS_NAMES.get(class_id, class_id)
	if _crest != null:
		_crest.texture = WoodlandArt.class_crest(class_id)
	var sub := Talents.subclass_branch(class_id, talents)
	var sub_name := ""
	if sub >= 0:
		sub_name = " · " + str(Talents.TREES[class_id]["branches"][sub]["name"]).split(" / ")[0]
	_subtitle.text = "Nível %d%s" % [level, sub_name]
	var bar: Array = Talents.level_progress(xp)
	_xp_bar.value = 1.0 if int(bar[1]) == 0 else float(bar[0]) / float(bar[1])
	_xp_bar.text = "Nível máximo" if int(bar[1]) == 0 else "%d / %d exp." % [bar[0], bar[1]]
	var tag_label := _points_tag.get_child(0) as Label
	tag_label.text = "%d ponto%s livre%s" % [free, "" if free == 1 else "s", "" if free == 1 else "s"]
	tag_label.add_theme_color_override("font_color", UiTheme.ACCENT if free > 0 else UiTheme.TEXT_MUTED)
	_tree.update_state(level, xp, talents, attrs)
	_tree.select(_look[0], _look[1])
	_refresh_side(class_id, level, xp, talents, attrs)
	var respec_problem := str(_director.call("respec_problem", peer, _player.global_position))
	_respec.disabled = not respec_problem.is_empty()
	_respec.visible = not talents.is_empty() or not attrs.is_empty()
	_respec.tooltip_text = respec_problem.split(" / ")[0]
	_tree_box.visible = _page < 2
	_points_tag.visible = _page >= 2
	_status.visible = _page >= 2
	_bar_box.visible = _page == 2
	_stone_box.visible = _page == 3
	_basic_box.visible = _page == 4
	if _page == 4:
		_refresh_basics(peer, class_id, level)
	if _page == 3:
		_refresh_stones(peer)
	if _page == 2:
		_refresh_bar(peer, class_id, level, equipped)
	if _page == 2:
		var unlocked_count := 0
		var shown := GameData.class_powers(class_id, str(_director.call("style_of", peer)))
		for p: Dictionary in shown:
			if level >= int(p.get("unlock_level", 1)):
				unlocked_count += 1
		tag_label.text = "%d/%d desbloqueados" % [unlocked_count, shown.size()]
		tag_label.add_theme_color_override("font_color", UiTheme.ACCENT)
	elif _page == 3:
		var worn := str(_director.call("stone_of", peer))
		tag_label.text = "nenhuma em uso" if worn.is_empty() else "em uso: " + str(Stones.STONES[worn]["short"]).split(" / ")[0]
		tag_label.add_theme_color_override("font_color", UiTheme.TEXT_MUTED if worn.is_empty() else Stones.STONES[worn]["color"])
	if _page == 4:
		tag_label.text = "junto da fogueira" if by_fire else "longe da fogueira"
		tag_label.add_theme_color_override("font_color", UiTheme.ACCENT if by_fire else UiTheme.TEXT_MUTED)
		_status.text = "Cada jeito de lutar guarda os seus dois golpes. A troca é grátis, junto de qualquer fogueira."
	if _page == 3:
		_status.text = "Uma pedra por vez. Ela vale para o Q e para os poderes 1 a 5. A troca é grátis, junto de qualquer fogueira."
	elif _page == 2:
		var extra_hint := ""
		if class_id == "arcanist":
			extra_hint = " Leve dois elementos e alterne com H, a qualquer hora." if level >= GameData.SECOND_ELEMENT_LEVEL \
					else " No nível %d você leva um segundo elemento." % GameData.SECOND_ELEMENT_LEVEL
		elif class_id == "druid":
			extra_hint = " Com as Feras Primais, alterne os animais com H, a qualquer hora."
		_status.text = "Escolha um atalho e clique no poder que vai nele." + extra_hint


## Spends a point (also used by tests). False when the rules say no.
func learn(id: String) -> bool:
	if _player == null:
		return false
	var peer := int(_player.call("peer_id"))
	if not str(_director.call("learn_problem", peer, id)).is_empty():
		return false
	_director.rpc_id(1, "request_learn", id)
	return true


## Equipa (ou limpa) um poder da classe em um dos 5 atalhos da barra (1..5).
func equip_power(slot: int, power_id: String) -> bool:
	if _player == null or _director == null or slot < 0 or slot >= 5:
		return false
	var peer := int(_player.call("peer_id"))
	var class_id := _class_id()
	if not power_id.is_empty() and not bool(_director.call("power_unlocked", peer, class_id, power_id)):
		return false
	_director.rpc_id(1, "request_equip_power", slot, power_id)
	_sig = ""
	return true


## Clique num elemento ou caminho: alterna para ele, ou o leva como segundo elemento.
func pick_style(style: String) -> bool:
	if _player == null:
		return false
	var peer := int(_player.call("peer_id"))
	if str(_director.call("swap_target", peer)) == style:
		_director.rpc_id(1, "request_swap_style")
	elif _class_id() == "arcanist" and int(_director.call("level_of", peer)) >= GameData.SECOND_ELEMENT_LEVEL:
		if not str(_director.call("second_problem", peer, style, _player.global_position)).is_empty():
			return false
		_director.rpc_id(1, "request_second", style)
	else:
		return change_style(style)
	_sig = ""
	return true


## Troca o elemento do Arcanista na fogueira (o anfitrião confere e cobra).
func change_style(style: String) -> bool:
	if _player == null or not str(_director.call("style_problem", int(_player.call("peer_id")), style, _player.global_position)).is_empty():
		return false
	_director.rpc_id(1, "request_style", style)
	_sig = ""
	return true


func _refresh_bar(peer: int, class_id: String, level: int, equipped: Array) -> void:
	var style := str(_director.call("style_of", peer))
	var human_style := str(_director.call("human_style_of", peer))
	var powers := GameData.class_powers(class_id, style)
	_elements.visible = class_id in ["arcanist", "druid"]
	var style_lbl := _elements.get_node_or_null("StyleLabel") as Label
	if style_lbl != null:
		style_lbl.text = "Caminho:" if class_id == "druid" else "Elemento:"
	for key: String in _element_btns:
		var pick: Button = _element_btns[key]
		pick.visible = str(pick.get_meta("class_id", "arcanist")) == class_id
		if not pick.visible:
			continue
		var title := str(GameData.STYLE_INFO[key]["name"]).split(" / ")[0]
		var two := class_id == "arcanist" and level >= GameData.SECOND_ELEMENT_LEVEL
		var ready := str(_director.call("swap_target", peer)) == key
		var problem := "" if ready else str(_director.call("second_problem" if two else "style_problem", peer, key, _player.global_position)).split(" / ")[0]
		pick.disabled = key == human_style or not problem.is_empty()
		if key == human_style:
			pick.text = title + " · em uso"
		elif ready:
			pick.text = title + " · alternar (H)"
		elif class_id == "druid":
			pick.text = title
		elif not two:
			pick.text = "Trocar para %s · %d essência" % [title, GameData.STYLE_COST["essence"]]
		elif str(_director.call("second_element", peer)).is_empty():
			pick.text = "Levar %s · grátis" % title
		else:
			pick.text = "Levar %s · %d essência" % [title, GameData.STYLE_COST["essence"]]
		pick.tooltip_text = str(GameData.STYLE_INFO[key]["role"]).split(" / ")[0] + ("" if key == human_style or problem.is_empty() else "\n" + problem)
		pick.add_theme_color_override("font_color", GameData.STYLE_INFO[key]["color"])
		pick.add_theme_color_override("font_disabled_color", GameData.STYLE_INFO[key]["color"] if key == human_style else UiTheme.TEXT_MUTED)
	var by_id := {}
	for p: Dictionary in powers:
		by_id[str(p["id"])] = p
	var accent: Color = UiTheme.CLASS_COLORS.get(class_id, UiTheme.ACCENT)
	for i in 5:
		var pid := str(equipped[i]) if i < equipped.size() else ""
		_slots[i].show_power(_power_art(class_id, str((by_id.get(pid, {}) as Dictionary).get("art", pid))), str(by_id[pid]["label"]) if by_id.has(pid) else "Vazio", accent, 0, i == _selected_slot)
	if _bar_powers.get_child_count() != powers.size() or _bar_powers.get_meta("style", "") != class_id + style:
		_bar_powers.set_meta("style", class_id + style)
		_bar_look = ""
		for child in _bar_powers.get_children():
			_bar_powers.remove_child(child)
			child.queue_free()
		for p: Dictionary in powers:
			var id := str(p["id"])
			var tile := PowerTile.new()
			tile.name = "Power_" + id
			tile.pressed.connect(func() -> void:
				_bar_look = id
				equip_power(_selected_slot, id)
			)
			tile.mouse_entered.connect(func() -> void: _bar_look = id)
			tile.focus_entered.connect(func() -> void: _bar_look = id)
			_bar_powers.add_child(tile)
	if powers.is_empty():
		_bar_name.text = "Esta classe ainda não tem poderes para a barra."
		_bar_info.text = ""
		return
	if not by_id.has(_bar_look):
		_bar_look = str(powers[0]["id"])
	for i in powers.size():
		var p: Dictionary = powers[i]
		var need := int(p.get("unlock_level", 1))
		var tile := _bar_powers.get_child(i) as PowerTile
		var at := equipped.find(str(p["id"]))
		tile.key = str(at + 1) if at >= 0 else ""
		tile.show_power(_power_art(class_id, str(p.get("art", p["id"]))), str(p["label"]), accent, need if level < need else 0, str(p["id"]) == _bar_look)
	var look: Dictionary = by_id[_bar_look]
	var cd := float(_director.call("power_cooldown", peer, look))
	_bar_name.text = tr(str(look["name"]))
	if look.has("minion"):
		var count := Talents.minion_count(int(_director.call("talent_stat", peer, "minion_cap")))
		var seconds := int(Talents.MINIONS[look["minion"]]["seconds"]) + int(_director.call("talent_stat", peer, "minion_seconds"))
		_bar_name.text += " ×%d" % count
		_bar_info.text = tr("Duração %d s · +10 PV e +1%% de dano por nível / Duration %d s · +10 HP and +1%% damage per level") % [seconds]
		_bar_info.text += "\n" + tr("Recarga %.1f s · %d de mana / Cooldown %.1f s · %d mana") % [cd, roundi(float(_director.call("power_mana", peer, look)))]
		return
	_bar_info.text = "%s\nRecarga de %s s  ·  %d de mana" % [str(look["info"]).split(" / ")[0], String.num(cd, 1).trim_suffix(".0").replace(".", ","), roundi(float(_director.call("power_mana", peer, look)))]


func _power_art(class_id: String, id: String) -> Texture2D:
	var path := "res://assets/ui/skills/%s_%s.png" % [class_id, id]
	return load(path) if not id.is_empty() and ResourceLoader.exists(path) else null


func _refresh_stones(peer: int) -> void:
	for child in _stone_box.get_children():
		_stone_box.remove_child(child)
		child.queue_free()
	var owned: Array = _director.call("stones_of", peer)
	var worn := str(_director.call("stone_of", peer))
	for id: String in Stones.ORDER:
		var info: Dictionary = Stones.STONES[id]
		var mine := owned.has(id)
		var card := Kit.card("selected" if id == worn else ("normal" if mine else "locked"), Vector2(0, 92))
		card.name = "Stone_" + id
		_stone_box.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UiTheme.SPACE_M)
		card.add_child(row)
		row.add_child(StoneGem.make(info["color"], mine, 64.0))
		var texts := VBoxContainer.new()
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		texts.add_theme_constant_override("separation", 2)
		row.add_child(texts)
		texts.add_child(Kit.label(str(info["name"]).split(" / ")[0], UiTheme.FONT_BODY, UiTheme.TEXT if mine else UiTheme.TEXT_MUTED, true))
		texts.add_child(Kit.label(str(info["style"] if mine else Stones.HINT).split(" / ")[0], UiTheme.FONT_SMALL, UiTheme.TEXT_DIM))
		texts.add_child(Kit.label("+ " + str(info["gain"]).split(" / ")[0], UiTheme.FONT_SMALL, UiTheme.OK if mine else UiTheme.TEXT_MUTED))
		texts.add_child(Kit.label("− " + str(info["cost"]).split(" / ")[0], UiTheme.FONT_SMALL, UiTheme.WARN if mine else UiTheme.TEXT_MUTED))
		if not mine:
			continue
		var problem := str(_director.call("stone_problem", peer, "" if id == worn else id, _player.global_position)).split(" / ")[0]
		var use := Kit.button("Tirar" if id == worn else "Usar", "secondary" if id == worn else "primary")
		use.name = "Use"
		use.custom_minimum_size.x = 110
		use.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		use.disabled = not problem.is_empty()
		use.tooltip_text = problem
		use.pressed.connect(wear_stone.bind("" if id == worn else id))
		row.add_child(use)


## Golpes básicos: os dois botões do mouse em cima e as opções embaixo.
func _refresh_basics(peer: int, class_id: String, level: int) -> void:
	for child in _basic_box.get_children():
		_basic_box.remove_child(child)
		child.queue_free()
	var style := str(_director.call("style_of", peer))
	var key := Basics.key_of(style)
	var accent: Color = UiTheme.CLASS_COLORS.get(class_id, UiTheme.ACCENT)
	if key.is_empty():
		_basic_box.add_child(Kit.heading("Forma de bicho", UiTheme.FONT_BODY + 2))
		_basic_box.add_child(Kit.label("Cada forma tem os seus dois golpes: o combo no botão esquerdo e o golpe pesado no direito.\nVolte à forma humana para escolher os dela.", UiTheme.FONT_BODY, UiTheme.TEXT_DIM))
		return
	var picked: Array = _director.call("basics_of", peer)
	if Basics.entry(key, _basic_look).is_empty():
		_basic_look = picked[0]
	var hands := HBoxContainer.new()
	hands.alignment = BoxContainer.ALIGNMENT_CENTER
	hands.add_theme_constant_override("separation", UiTheme.SPACE_L)
	_basic_box.add_child(hands)
	for button in 2:
		var tile := PowerTile.new()
		tile.name = "Hand_%d" % button
		tile.edge = 92.0
		tile.show_power(_power_art(class_id, Basics.art(style, picked[button])), str(Basics.entry(key, picked[button])["label"]), accent, 0, true)
		var looks: String = picked[button]
		tile.mouse_entered.connect(func() -> void: _basic_look = looks)
		var mouse := MouseMark.new()
		mouse.button = button
		mouse.tint = accent
		hands.add_child(mouse if button == 1 else tile)
		hands.add_child(tile if button == 1 else mouse)
	_basic_box.add_child(Kit.Rule.new())
	var options := HBoxContainer.new()
	options.alignment = BoxContainer.ALIGNMENT_CENTER
	options.add_theme_constant_override("separation", UiTheme.SPACE_L)
	_basic_box.add_child(options)
	for item: Dictionary in Basics.LIST[key]:
		var id := str(item["id"])
		var need := Basics.level_of(key, id)
		var tile := PowerTile.new()
		tile.name = "Basic_" + (id if not id.is_empty() else "usual")
		tile.mouse_button = picked.find(id)
		tile.show_power(_power_art(class_id, Basics.art(style, id)), str(item["label"]), accent, need if level < need else 0, id == _basic_look)
		tile.pressed.connect(pick_basic.bind(0, id))
		tile.pressed_right.connect(pick_basic.bind(1, id))
		tile.mouse_entered.connect(func() -> void: _basic_look = id)
		options.add_child(tile)
	var look := Basics.entry(key, _basic_look)
	var title := Kit.label(str(look["name"]).split(" / ")[0], UiTheme.FONT_HEADING, UiTheme.TEXT, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_basic_box.add_child(title)
	var info := Kit.label(str(look["info"]).split(" / ")[0], UiTheme.FONT_BODY, UiTheme.TEXT_DIM)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.custom_minimum_size.y = 48
	_basic_box.add_child(info)
	var note := ""
	var tone := UiTheme.OK
	if level < Basics.level_of(key, _basic_look):
		note = "Abre no nível %d" % Basics.level_of(key, _basic_look)
		tone = UiTheme.WARN
	elif not str(_director.call("basic_problem", peer, 0 if picked[0] != _basic_look else 1, _basic_look, _player.global_position)).is_empty():
		note = "Troque junto de uma fogueira segura"
		tone = UiTheme.WARN
	else:
		note = "Clique com o botão do mouse em que você quer este golpe"
	var hint := Kit.label(note, UiTheme.FONT_SMALL, tone)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_basic_box.add_child(hint)


## Põe o golpe no botão (0 = esquerdo, 1 = direito); o anfitrião confere a fogueira e o nível.
func pick_basic(button: int, id: String) -> bool:
	_basic_look = id
	if _player == null or not str(_director.call("basic_problem", int(_player.call("peer_id")), button, id, _player.global_position)).is_empty():
		return false
	_director.rpc_id(1, "request_basic", button, id)
	_sig = ""
	return true


## Usa (ou tira, com "") uma pedra; o anfitrião confere se há fogueira por perto.
func wear_stone(id: String) -> bool:
	if _player == null or not str(_director.call("stone_problem", int(_player.call("peer_id")), id, _player.global_position)).is_empty():
		return false
	_director.rpc_id(1, "request_stone", id)
	_sig = ""
	return true


func _on_respec() -> void:
	if _player != null:
		_director.rpc_id(1, "request_respec")


## Quadro de um poder na aba da barra: a arte, a tecla e o nome embaixo.
class PowerTile:
	extends Control

	signal pressed
	signal pressed_right

	const EDGE := 76.0
	var edge := EDGE:
		set(value):
			edge = value
			custom_minimum_size = Vector2(edge + 24.0, edge + 26.0)
	var mouse_button := -1      # em qual botão do mouse o golpe está (-1 = nenhum)
	var key := ""
	var _art: Texture2D
	var _title := ""
	var _accent := Color.WHITE
	var _need := 0
	var _on := false

	func _init() -> void:
		custom_minimum_size = Vector2(EDGE + 24.0, EDGE + 26.0)
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func show_power(texture: Texture2D, title: String, accent: Color, need: int, on: bool) -> void:
		_art = texture
		_title = title
		_accent = accent
		_need = need
		_on = on
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or event.is_action_pressed("ui_accept"):
			pressed.emit()
			accept_event()
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			pressed_right.emit()
			accept_event()

	func _draw() -> void:
		var font := UiTheme.label_font()
		var tile := Rect2((size.x - edge) * 0.5, 3, edge, edge)
		draw_rect(tile.grow(3.0), _accent if _on else Color("#5c4a39"))
		draw_rect(tile, Color("#20150e"))
		if _art != null:
			draw_texture_rect(_art if _need == 0 else PowerTree.gray(_art), tile, false, Color.WHITE if _need == 0 else Color(0.4, 0.38, 0.36))
		if _need > 0:
			_text(font, "NV %d" % _need, tile.get_center() + Vector2(0, 6), 17, UiTheme.TEXT)
		if not key.is_empty():
			var badge := Rect2(tile.position, Vector2(20, 20))
			draw_rect(badge, Color("#1c100a"))
			_text(font, key, badge.get_center() + Vector2(0, 5), 14, UiTheme.TEXT)
		if mouse_button >= 0:
			var mark := Rect2(tile.position, Vector2(24, 28))
			draw_rect(mark, Color("#1c100a"))
			MouseMark.paint(self, mark.get_center(), 22.0, mouse_button, _accent)
		_text(font, _title, Vector2(size.x * 0.5, edge + 22), 14, UiTheme.TEXT if _on else UiTheme.TEXT_DIM)

	func _text(font: Font, text: String, at: Vector2, px: int, color: Color) -> void:
		var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		draw_string(font, at - Vector2(wide * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


## Desenho de um mouse com um dos botões aceso.
class MouseMark:
	extends Control

	var button := 0
	var tint := Color.WHITE

	func _init() -> void:
		custom_minimum_size = Vector2(46, 92)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		paint(self, size * 0.5 - Vector2(0, 8), 60.0, button, tint)

	static func paint(on: CanvasItem, center: Vector2, tall: float, which: int, color: Color) -> void:
		var wide := tall * 0.66
		var body := StyleBoxFlat.new()
		body.bg_color = Color("#d8c7a4")
		body.set_corner_radius_all(int(wide * 0.48))
		var box := Rect2(center - Vector2(wide, tall) * 0.5, Vector2(wide, tall))
		on.draw_style_box(body, box)
		var lit := StyleBoxFlat.new()
		lit.bg_color = color.lightened(0.1)
		if which == 0:
			lit.corner_radius_top_left = int(wide * 0.48)
		else:
			lit.corner_radius_top_right = int(wide * 0.48)
		on.draw_style_box(lit, Rect2(box.position + Vector2(wide * 0.5 * which, 0), Vector2(wide * 0.5, tall * 0.44)))
		var ink := Color("#1c100a")
		var line := maxf(tall * 0.04, 1.0)
		on.draw_line(center + Vector2(0, -tall * 0.5), center + Vector2(0, -tall * 0.06), ink, line)
		on.draw_line(center + Vector2(-wide * 0.5, -tall * 0.06), center + Vector2(wide * 0.5, -tall * 0.06), ink, line)

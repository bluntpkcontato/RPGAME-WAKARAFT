extends Control
## Power tree window (P, or the button in the backpack). Three branches side by
## side, five rows each; rows open at levels 1/3/5/7/10 and row 3 picks the
## subclass. Click a power to spend a point; the host validates
## (GameDirector.request_learn). "Refazer" resets the tree at the campfire.

const Talents = preload("res://scripts/game/talents.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")

const CLASS_NAMES := {"guardian": "Guardião", "arcanist": "Arcanista", "ranger": "Patrulheiro", "druid": "Druida"}

var _player: Node3D
var _director: Node
var _window: PanelContainer
var _title: Label
var _subtitle: Label
var _xp_bar: Kit.Meter
var _points_tag: PanelContainer
var _columns: HBoxContainer
var _empty: Label
var _status: Label
var _respec: Button
var _cards := {} # node id -> {card, rank, name}
var _built_for := ""
var _sig := ""


func _ready() -> void:
	add_to_group("talent_window")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.02, 0.02, 0.5)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	var win: Dictionary = Kit.window("Poderes", " ")
	_window = win["root"]
	_window.custom_minimum_size = Vector2(940, 0)
	_window.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_window)
	_title = win["title"]
	var head := _title.get_parent()
	_subtitle = head.get_child(head.get_child_count() - 1) as Label
	var close := Kit.button("Fechar · P", "secondary")
	close.pressed.connect(close_window)
	head.add_child(close)
	var body: VBoxContainer = win["body"]
	body.add_theme_constant_override("separation", UiTheme.SPACE_M)
	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", UiTheme.SPACE_M)
	body.add_child(xp_row)
	_xp_bar = Kit.meter(UiTheme.PROGRESS, 14, 0.0)
	_xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_xp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	xp_row.add_child(_xp_bar)
	_points_tag = Kit.tag("", UiTheme.GOLD)
	xp_row.add_child(_points_tag)
	_columns = HBoxContainer.new()
	_columns.add_theme_constant_override("separation", UiTheme.SPACE_M)
	body.add_child(_columns)
	_empty = Kit.label("", UiTheme.FONT_BODY, UiTheme.TEXT_DIM)
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(_empty)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", UiTheme.SPACE_M)
	body.add_child(foot)
	_status = Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_MUTED)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(_status)
	_respec = Kit.button("Refazer · %d essência" % Talents.RESPEC_COST["essence"], "danger")
	_respec.pressed.connect(_on_respec)
	foot.add_child(_respec)
	visible = false


func open_for(player: Node3D, director: Node) -> void:
	if player == null or director == null:
		return
	_player = player
	_director = director
	_player.set("inventory_open", true)
	_sig = ""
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


func _class_id() -> String:
	return str(_player.get("class_id"))


func _build_tree(class_id: String) -> void:
	_built_for = class_id
	_cards.clear()
	for child in _columns.get_children():
		child.queue_free()
	var tree: Dictionary = Talents.TREES.get(class_id, {})
	_columns.visible = not tree.is_empty()
	_empty.visible = tree.is_empty()
	_empty.text = "A árvore do %s chega em breve. Seus pontos ficam guardados para quando ela abrir." % CLASS_NAMES.get(class_id, class_id)
	if tree.is_empty():
		return
	var accent: Color = UiTheme.CLASS_COLORS.get(class_id, UiTheme.GOLD)
	var branches: Array = tree["branches"]
	for b in branches.size():
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", UiTheme.SPACE_S - 2)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_columns.add_child(column)
		var head := HBoxContainer.new()
		column.add_child(head)
		var name_label := Kit.heading(str(branches[b]["name"]).split(" / ")[0], UiTheme.FONT_BODY + 2)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(name_label)
		column.add_child(Kit.label(str(branches[b]["role"]).split(" / ")[0], UiTheme.FONT_CAPTION, UiTheme.TEXT_MUTED))
		for row in range(1, Talents.ROWS + 1):
			for id: String in tree["nodes"]:
				var data: Dictionary = tree["nodes"][id]
				if int(data["branch"]) != b or int(data["row"]) != row:
					continue
				column.add_child(_make_card(id, data, row, accent))


func _make_card(id: String, data: Dictionary, row: int, accent: Color) -> PanelContainer:
	var card := Kit.card("normal", Vector2(0, 66))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.gui_input.connect(_on_card_input.bind(id))
	card.tooltip_text = str(data["info"]).split(" / ")[0]
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 2)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(inner)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(top)
	top.add_child(Kit.label("Nv %d" % Talents.ROW_LEVELS[row - 1], UiTheme.FONT_CAPTION, UiTheme.GOLD))
	var title := Kit.label(str(data["name"]).split(" / ")[0], UiTheme.FONT_SMALL + 1, UiTheme.TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	top.add_child(title)
	var rank := Kit.label("", UiTheme.FONT_SMALL, accent)
	top.add_child(rank)
	if row == Talents.SUBCLASS_ROW:
		var sub := Kit.tag("Subclasse", accent)
		sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(sub)
		top.move_child(sub, top.get_child_count() - 2)
	var info := Kit.label(str(data["info"]).split(" / ")[0], UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = 270
	inner.add_child(info)
	_cards[id] = {"card": card, "rank": rank, "name": title, "max": int(data["max"])}
	return card


func _refresh() -> void:
	var class_id := _class_id()
	if class_id != _built_for:
		_build_tree(class_id)
	var peer := int(_player.call("peer_id"))
	var xp := int(_director.call("xp_of", peer))
	var talents: Dictionary = _director.call("talents_of", peer)
	var sig := "%d|%s|%d" % [xp, str(talents), int(_director.get("stash").get("essence", 0))]
	if sig == _sig:
		return
	_sig = sig
	_center.call_deferred()
	var level := Talents.level_for(xp)
	var free := Talents.points_left(xp, talents)
	_title.text = "Poderes · %s" % CLASS_NAMES.get(class_id, class_id)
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
	tag_label.add_theme_color_override("font_color", UiTheme.GOLD if free > 0 else UiTheme.TEXT_MUTED)
	for id: String in _cards:
		var entry: Dictionary = _cards[id]
		var rank := int(talents.get(id, 0))
		var problem := Talents.learn_problem(class_id, xp, talents, id)
		var state := "done" if rank >= int(entry["max"]) else ("selected" if problem.is_empty() else ("normal" if rank > 0 else "locked"))
		(entry["card"] as PanelContainer).add_theme_stylebox_override("panel", Kit.card_style(state))
		(entry["rank"] as Label).text = "●".repeat(rank) + "○".repeat(int(entry["max"]) - rank)
		(entry["name"] as Label).add_theme_color_override("font_color", UiTheme.TEXT if rank > 0 or problem.is_empty() else UiTheme.TEXT_MUTED)
		(entry["card"] as PanelContainer).tooltip_text = problem.split(" / ")[0] if not problem.is_empty() and rank == 0 else ""
	var respec_problem := str(_director.call("respec_problem", peer, _player.global_position))
	_respec.disabled = not respec_problem.is_empty()
	_respec.visible = not talents.is_empty()
	if not Talents.has_tree(class_id):
		_status.text = "Você ganha experiência com abates e a cada amanhecer, junto com o grupo."
	elif free > 0:
		_status.text = "Clique num poder dourado para gastar um ponto. Fileiras abrem nos níveis 1, 3, 5, 7 e 10; a fileira 3 escolhe a subclasse."
	else:
		_status.text = "Experiência vem de abates e de cada amanhecer, para o grupo todo." + ("" if respec_problem.is_empty() or talents.is_empty() else "  Refazer: " + respec_problem.split(" / ")[0] + ".")


## Spends a point (also used by tests). False when the rules say no.
func learn(id: String) -> bool:
	if _player == null:
		return false
	var peer := int(_player.call("peer_id"))
	if not str(_director.call("learn_problem", peer, id)).is_empty():
		return false
	_director.rpc_id(1, "request_learn", id)
	return true


func _on_card_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		learn(id)
		accept_event()


func _on_respec() -> void:
	if _player != null:
		_director.rpc_id(1, "request_respec")

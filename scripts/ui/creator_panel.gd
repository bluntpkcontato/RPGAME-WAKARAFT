extends Control
## Tela do Modo Criador (só a conta criadora). F10 abre e fecha, F9 voa.
## Só pede: quem muda o mundo é scripts/game/creator.gd, no anfitrião.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const Talents = preload("res://scripts/game/talents.gd")
const Catalog = preload("res://scripts/world/creator_catalog.gd")
const FastTravel = preload("res://scripts/game/fast_travel.gd")
const CaveMaps = preload("res://scripts/world/cave_maps.gd")
const GmCommands = preload("res://scripts/game/gm_commands.gd")
const TABS := ["Construir / Build", "Bichos / Creatures", "Mundo / World", "Mudanças / Changes", "Jogadores / Players"]
const WIDTH := 480.0
const SNAPS := [[0.0, "Livre / Free"], [0.5, "0,5 m"], [1.0, "1 m"], [2.0, "2 m"]]
const TURN := PI / 12.0
const HINT_IDLE := "Clique numa coisa do mundo para escolher, ou pegue uma peça na lista / Click something in the world to pick it, or take a piece from the list"
const HINT_PLACE := "Clique põe · R gira · + e - tamanho · PgUp e PgDn altura · botão direito larga / Click places · R turns · + and - size · PgUp and PgDn height · right click drops"

var active := false
var _creator: Node3D
var _chat: Node
var _player: Node3D
var _hud: Control            # GameHud: some enquanto esta tela está aberta
var _want_open := false
var _tab := 0
var _frame: PanelContainer
var _tabs: HBoxContainer
var _search: LineEdit
var _chips: GridContainer    # as partes da aba; só uma aparece por vez
var _part := [0, 0, 0, 0, 0]    # parte aberta em cada aba
var _options: PanelContainer
var _list: VBoxContainer
var _snap_row: GridContainer
var _mob_row: HBoxContainer
var _level: SpinBox
var _count: SpinBox
var _pick_box: PanelContainer
var _pick_title: Label
var _pick_buttons := {}
var _status: Label
var _hint: Label
var _hint_frame: PanelContainer
var _fly_button: Button
var _badge: PanelContainer   # fica na tela mesmo com o painel fechado
var _badge_text: Label
var _sure := ""              # botão que pede um segundo clique
# o que está na mão
var _tool := {}              # {what: "piece"/"mob", value, from: escolha que está sendo movida}
var _ghost: Node3D
var _yaw := 0.0
var _size := 1.0
var _lift := 0.0
var _snap := 0.0
var _at := Vector3.INF
# o que está escolhido no mundo
var _picked := {}            # {what: "piece"/"world"/"wild"/"mob"/"point", ...}
var _chain: Array[Node3D] = []
var _collider: Node
var _step := 0
var _box: MeshInstance3D
var _marks := {}
var _undo: Array = []


func _ready() -> void:
	name = "CreatorPanel"
	add_to_group("creator_panel")
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	NetworkManager.session_ended.connect(func(_r: String) -> void: close())
	NetworkManager.players_changed.connect(func(_p: Dictionary) -> void:
		if active and _tab == 4:
			_fill())
	_badge = Kit.hud_frame(UiTheme.SPACE_S)
	_badge_text = Kit.label("", UiTheme.FONT_SMALL, UiTheme.WARN)
	_badge.add_child(_badge_text)
	_badge.visible = false
	(func() -> void:
		get_parent().add_child(_badge)
		_badge.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE)
		_badge.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_badge.offset_top = 64).call_deferred()


## De cima para baixo: título, abas, partes da aba, busca, lista, ajustes, escolhido, rodapé.
func _build() -> void:
	_frame = Kit.hud_frame(UiTheme.SPACE_L)
	var back := Kit.card_style("normal")      # fundo fechado: os nomes do mundo não vazam por trás
	back.bg_color = UiTheme.GRAPHITE
	back.border_color = UiTheme.GOLD_DIM
	back.set_content_margin_all(UiTheme.SPACE_L)
	_frame.add_theme_stylebox_override("panel", back)
	_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_frame)
	_frame.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_frame.offset_left = 12
	_frame.offset_top = 12
	_frame.offset_bottom = -12
	_frame.custom_minimum_size.x = WIDTH
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", UiTheme.SPACE_M)
	_frame.add_child(body)

	var top := HBoxContainer.new()
	body.add_child(top)
	var title := Kit.heading("Modo Criador / Creator Mode")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_fly_button = _wide("Voar (F9) / Fly (F9)", toggle_fly)
	_fly_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_fly_button.custom_minimum_size.x = 112
	top.add_child(_fly_button)

	_tabs = Kit.tabs(TABS, 0)
	_tabs.add_theme_constant_override("separation", 0)
	body.add_child(_tabs)
	for i in TABS.size():
		var tab := _tabs.get_child(i) as Button
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.add_theme_font_size_override("font_size", UiTheme.FONT_SMALL)
		tab.pressed.connect(show_tab.bind(i))

	_search = LineEdit.new()
	_search.placeholder_text = "Procurar nesta aba / Search this tab"
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_t: String) -> void: _fill())
	_search.text_submitted.connect(func(_t: String) -> void: _search.release_focus())
	body.add_child(_search)
	_chips = _grid(3)
	body.add_child(_chips)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var inset := MarginContainer.new()      # a barra de rolagem não encosta nos botões
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.add_theme_constant_override("margin_right", UiTheme.SPACE_S)
	scroll.add_child(inset)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", UiTheme.SPACE_S)
	inset.add_child(_list)

	_options = Kit.card("normal", Vector2.ZERO)
	body.add_child(_options)
	var options := VBoxContainer.new()
	_options.add_child(options)
	_snap_row = _grid(SNAPS.size() + 1)
	options.add_child(_snap_row)
	_snap_row.add_child(_caption("Encaixe / Snap"))
	for row: Array in SNAPS:
		var b := _wide(row[1], _set_snap.bind(row[0]))
		b.toggle_mode = true
		b.set_meta("snap", row[0])
		_snap_row.add_child(b)
	_set_snap(_snap)
	_mob_row = HBoxContainer.new()
	_mob_row.add_theme_constant_override("separation", UiTheme.SPACE_S)
	options.add_child(_mob_row)
	_level = _spin(0, Talents.MAX_LEVEL, 0)
	_level.tooltip_text = "0 usa o nível do lugar / 0 uses the local level"
	_count = _spin(1, 6, 1)
	_mob_row.add_child(_caption("Nível (0 = do lugar) / Level (0 = local)"))
	_mob_row.add_child(_level)
	_mob_row.add_child(_caption("Quantos / How many"))
	_mob_row.add_child(_count)

	_pick_box = Kit.card("selected", Vector2.ZERO)
	body.add_child(_pick_box)
	var picked := VBoxContainer.new()
	picked.add_theme_constant_override("separation", UiTheme.SPACE_S)
	_pick_box.add_child(picked)
	picked.add_child(Kit.eyebrow("Escolhido / Selected"))
	_pick_title = Kit.label("", UiTheme.FONT_BODY, UiTheme.PARCHMENT)
	_pick_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	picked.add_child(_pick_title)
	var acts := _grid(3)
	picked.add_child(acts)
	var reach := _grid(2)
	picked.add_child(reach)
	for act: Array in [["move", "Mover (M) / Move (M)", move_picked, acts], ["copy", "Copiar (C) / Copy (C)", copy_picked, acts], ["drop", "Tirar (Del) / Remove (Del)", drop_picked, acts],
			["less", "Pegar menos ( [ ) / Take less ( [ )", grow_pick.bind(-1), reach], ["more", "Pegar mais ( ] ) / Take more ( ] )", grow_pick.bind(1), reach]]:
		var b := _wide(act[1], act[2], "danger" if act[0] == "drop" else "secondary")
		_pick_buttons[act[0]] = b
		act[3].add_child(b)

	_status = Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_status)
	body.add_child(Kit.Rule.new())
	var foot := _grid(3)
	body.add_child(foot)
	foot.add_child(_wide("Desfazer / Undo", undo))
	foot.add_child(_wide("Sair do modo / Leave mode", leave))
	foot.add_child(_wide("Fechar (F10) / Close (F10)", close))
	_hint_frame = Kit.hud_frame(UiTheme.SPACE_S)
	_hint_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint_frame)
	_hint = Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT)
	_hint_frame.add_child(_hint)
	_hint_frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	_hint_frame.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint_frame.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint_frame.offset_left += 200
	_hint_frame.offset_right += 200
	_hint_frame.offset_top -= 14
	_hint_frame.offset_bottom -= 14


func _button(text: String, act: Callable, kind := "secondary") -> Button:
	var b := Kit.button(text, kind)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(act)
	return b


## Botão que ocupa a coluna toda: nas grades todos ficam do mesmo tamanho.
func _wide(text: String, act: Callable, kind := "secondary") -> Button:
	var b := _button(text, act, kind)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 32)
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.tooltip_text = text
	b.add_theme_font_size_override("font_size", UiTheme.FONT_SMALL)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(state, _plate(kind, state))
	b.add_theme_constant_override("outline_size", 0)
	return b


## Placa lisa: sem as pontas enfeitadas o nome inteiro cabe na coluna.
func _plate(kind: String, state: String) -> StyleBoxFlat:
	var box := Kit.card_style("normal")
	box.set_content_margin_all(6)
	if state in ["pressed", "hover_pressed"]:      # ligado
		box.bg_color = UiTheme.CRIMSON
		box.border_color = UiTheme.LINE
	elif state == "hover":
		box.bg_color = UiTheme.CRIMSON if kind == "danger" else Color(UiTheme.IRON, 0.9)
		box.border_color = UiTheme.LINE
	elif kind == "danger":
		box.bg_color = Color(UiTheme.CRIMSON_DEEP, 0.75)
		box.border_color = UiTheme.RUST
	else:
		box.bg_color = UiTheme.SURFACE_RAISED
		box.border_color = UiTheme.LINE_SOFT
	return box


func _grid(columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	return grid


func _small(text: String, act: Callable, width: float) -> Button:
	var b := _wide(text, act)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.custom_minimum_size = Vector2(width, 28)
	return b


func _caption(text: String) -> Label:
	var l := Kit.label(text, UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _spin(low: int, high: int, value: int) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = low
	s.max_value = high
	s.value = value
	return s


# --- Abrir e fechar ----------------------------------------------------------------------

func _find() -> bool:
	if not is_instance_valid(_creator):
		_creator = get_tree().get_first_node_in_group("creator") as Node3D
		_chat = get_tree().get_first_node_in_group("chat")
		if _creator == null or _chat == null:
			return false
		_creator.connect("mode_changed", _on_mode)
		_creator.connect("unseen_changed", func() -> void:
			if active and _tab == 4:
				_fill())
		_creator.connect("changed", func() -> void:
			if active:
				_after_change())
		_creator.connect("done", _on_done)
		_chat.connect("line_added", func(kind: String, _w: String, _s: int, text: String) -> void:
			if active and kind in ["ok", "error"]:
				say(text, kind == "error"))
	_player = _chat.call("own_player")
	return _player != null


func may() -> bool:
	return NetworkManager.is_session_active() and _find() and bool(_chat.get("gm_here"))


func toggle() -> void:
	if active:
		close()
	elif may():
		if bool(_creator.get("on_here")):
			_open()
		else:
			_want_open = true
			_creator.call("ask_mode", true)


func _on_mode(on: bool) -> void:
	if on:
		if _want_open:
			_open()
	else:
		close()
		if is_instance_valid(_player):
			_player.call("set_creator_fly", false, true)
	_want_open = false
	if is_instance_valid(_player):
		_player.set("immortal", on)


func _open() -> void:
	if _frame == null:
		_build()
	_hud = get_tree().current_scene.find_child("GameHud", true, false) as Control
	active = true
	visible = true
	show_tab(_tab)
	say("")


func close() -> void:
	if not active:
		return
	active = false
	visible = false
	let_go()
	unpick()
	for mark: Node in _marks.values():
		mark.queue_free()
	_marks.clear()
	if is_instance_valid(_hud):
		_hud.modulate.a = 1.0
	for _i in 2:      # o clique que fechou ainda vale neste passo: sem a espera soltaria um golpe
		await get_tree().physics_frame
	if not active and is_instance_valid(_player):
		_player.set("building", false)


func leave() -> void:
	close()
	_creator.call("ask_mode", false)


func toggle_fly() -> void:
	if not may():
		return
	if not bool(_creator.get("on_here")):
		_creator.call("ask_mode", true)
	var on := not bool(_player.get("creator_fly"))
	if not bool(_player.call("set_creator_fly", on)):
		say("Invisível, você só voa. Aperte F4 para aparecer de novo." if _creator.get("unseen_here") else "Aqui não dá para pousar: saia de dentro da parede ou volte para o mapa.", true)


func toggle_unseen() -> void:
	if may():
		_creator.call("ask_unseen", not bool(_creator.get("unseen_here")))


## Acompanha um jogador de cima; quem ainda está à vista some primeiro.
func watch(peer: int) -> void:
	if not may():
		return
	if not bool(_creator.get("unseen_here")):
		_creator.call("ask_unseen", true)
		var limit := Time.get_ticks_msec() + 3000
		while not bool(_creator.get("unseen_here")) and Time.get_ticks_msec() < limit:
			await get_tree().process_frame
		if not bool(_creator.get("unseen_here")) or not is_instance_valid(_player):
			return
	_player.set("watching", 0 if int(_player.get("watching")) == peer else peer)
	if active and _tab == 4:
		_fill()


func _others() -> Array[Node]:
	return get_tree().get_nodes_in_group("players").filter(func(p: Node) -> bool: return not p.is_multiplayer_authority())


func _fill_players(want: String) -> void:
	var unseen := bool(_creator.get("unseen_here"))
	var switch := _wide("Aparecer de novo (F4) / Show me again (F4)" if unseen else "Ficar invisível (F4) / Go invisible (F4)", toggle_unseen)
	switch.toggle_mode = true
	switch.set_pressed_no_signal(unseen)
	_list.add_child(switch)
	var note := Kit.label("Ninguém vê você, seu nome nem seu ponto no mapa. / Nobody sees you, your name or your map dot." if unseen else "Assistir já deixa você invisível. / Watching makes you invisible.", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(note)
	_list.add_child(Kit.eyebrow("No mundo agora / In the world now"))
	var others := _others()
	if others.is_empty():
		_list.add_child(Kit.label("Só você por enquanto / Only you for now", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM))
	for other: Node in others:
		var who := str(other.get("display_name"))
		if not want.is_empty() and not GmCommands.slug(who).contains(want):
			continue
		var peer := int(other.call("peer_id"))
		var frame := Kit.card("normal", Vector2.ZERO)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		frame.add_child(line)
		var text := Kit.label(who, UiTheme.FONT_BODY)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.add_child(text)
		line.add_child(_small("Ir / Go", func() -> void:
			if is_instance_valid(other):
				_player.set("watching", 0)
				_go((other as Node3D).global_position), 44))
		var eye := _small("Assistir / Watch", watch.bind(peer), 92)
		eye.toggle_mode = true
		eye.set_pressed_no_signal(int(_player.get("watching")) == peer)
		line.add_child(eye)
		_list.add_child(frame)


## Aviso no alto da tela, para ele nunca esquecer que está invisível.
func _show_badge() -> void:
	var on: bool = is_instance_valid(_creator) and bool(_creator.get("unseen_here")) and is_instance_valid(_player)
	_badge.visible = on
	if not on:
		return
	_player.set("immortal", true)
	if not bool(_player.get("creator_fly")):      # acabou de entrar já invisível
		_player.call("set_unseen", true)
	var other := _player.get_parent().get_node_or_null(str(_player.get("watching")))
	_badge_text.text = "Assistindo %s · ande para soltar · F4 aparece" % other.get("display_name") if other != null else "Você está invisível · F4 aparece"
	var aside := WIDTH * 0.5 if active else 0.0      # com o painel aberto, no meio do que sobra da tela
	_badge.offset_left = aside - _badge.size.x * 0.5
	_badge.offset_right = aside + _badge.size.x * 0.5


func say(text: String, bad := false) -> void:
	if _status != null:
		_status.text = text
		_status.visible = not text.is_empty()
		_status.add_theme_color_override("font_color", UiTheme.DANGER if bad else UiTheme.TEXT_DIM)


# --- Listas ------------------------------------------------------------------------------

func show_tab(index: int) -> void:
	_tab = index
	_sure = ""
	Kit.select_tab(_tabs, index)
	_search.text = ""
	_options.visible = index < 2
	_snap_row.visible = index == 0
	_mob_row.visible = index == 1
	let_go()
	_fill()


## As partes da aba aberta: [título, linhas [texto, ação]].
func _parts() -> Array:
	match _tab:
		0:
			return Catalog.GROUPS.map(func(group: Array) -> Array:
				return [group[0], group[1].map(func(r: Array) -> Array: return [r[1], take_piece.bind(r[0])])])
		1:
			var common: Array = []
			var bosses: Array = []
			for id: String in GameData.ENEMIES:
				(bosses if GameData.ENEMIES[id].get("boss", false) else common).append([str(GameData.ENEMIES[id].get("name", id)), take_mob.bind(id)])
			for rows: Array in [common, bosses]:
				rows.sort_custom(func(a: Array, b: Array) -> bool: return GmCommands.slug(a[0]) < GmCommands.slug(b[0]))
			return [["Comuns / Common", common], ["Chefes / Bosses", bosses]]
		2:
			return [
				["Clima / Weather", [["Amanhecer / Dawn", _order.bind("/hora amanhecer")], ["Dia / Day", _order.bind("/hora dia")], ["Tarde / Dusk", _order.bind("/hora tarde")], ["Noite / Night", _order.bind("/hora noite")], ["Tempestade / Storm", _order.bind("/hora tempestade")]]],
				["Personagem / Character", [["Encher vida e mana / Fill health, mana", _order.bind("/curar")], ["+1000 de ouro / +1000 gold", _order.bind("/ouro 1000")], ["Limpar monstros perto / Clear nearby mobs", _order.bind("/limpar")], ["Salvar tudo agora / Save all now", _order.bind("/salvar")], ["Liberar tudo / Unlock everything", _order_sure.bind("/tudo"), "danger"]]],
				["Ir para / Go to", _named(GmCommands.places().keys(), "/ir ")],
				["Itens / Items", _named(GmCommands.items().keys(), "/item ")],
			]
	return []


func _named(keys: Array, order: String) -> Array:
	var titles := {}      # os comandos usam nomes sem acento; aqui aparece o nome de verdade
	for table: Dictionary in [FastTravel.POINTS, CaveMaps.CAVES, GameData.RESOURCES, GameData.RECIPES]:
		for id: String in table:
			var title := str(table[id].get("name", ""))
			titles[GmCommands.slug(title)] = title
	for table: Dictionary in [GameData.SnowMap.PLACES, GameData.MAP_LANDMARKS]:
		for title: String in table:
			titles[GmCommands.slug(title)] = title
	return keys.map(func(k: String) -> Array: return [titles.get(k, k.replace("_", " ").capitalize()), _order.bind(order + k)])


func _fill() -> void:
	for box: Node in [_list, _chips]:
		for child: Node in box.get_children():
			box.remove_child(child)
			child.queue_free()
	var want := GmCommands.slug(_search.text)
	var parts := _parts()
	_chips.visible = not parts.is_empty()
	_chips.columns = 2 if parts.size() in [2, 4] else 3
	for i in parts.size():
		var chip := _wide(parts[i][0], _show_part.bind(i))
		chip.toggle_mode = true
		chip.button_pressed = want.is_empty() and i == _part[_tab]
		_chips.add_child(chip)
	if _tab == 3:
		_fill_changes(want)
	elif _tab == 4:
		_fill_players(want)
	elif want.is_empty():
		_group("", parts[_part[_tab]][1], "")
	else:      # a busca olha todas as partes da aba
		for part: Array in parts:
			_group(part[0], part[1], want)
	if _list.get_child_count() == 0:
		_list.add_child(Kit.label("Nada com esse nome / Nothing by that name", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM))


func _show_part(index: int) -> void:
	_part[_tab] = index
	_search.text = ""
	_fill()


func _group(title: String, rows: Array, want: String) -> void:
	var fit := rows.filter(func(r: Array) -> bool: return want.is_empty() or GmCommands.slug(str(r[0]).replace(" / ", " ")).contains(want))
	if fit.is_empty():
		return
	if not title.is_empty():
		_list.add_child(Kit.eyebrow(title))
	var grid := _grid(2)
	_list.add_child(grid)
	for row: Array in fit:
		grid.add_child(_wide(row[0], row[1], row[2] if row.size() > 2 else "secondary"))
	if fit.size() == 1:      # sozinho não estica por cima da segunda coluna
		grid.add_child(_caption(""))


## O que já foi mudado no mapa, com o botão que desfaz mesmo dias depois.
func _fill_changes(want: String) -> void:
	var state: Dictionary = _creator.get("state")
	_list.add_child(Kit.label("Construções: %d  ·  Mapa: %d  ·  Bichos: %d" % [state["pieces"].size(), state["world"].size(), state["mobs"].size()], UiTheme.FONT_SMALL, UiTheme.TEXT_DIM))
	var rows: Array = []
	for key: String in state["world"]:
		var gone: bool = state["world"][key].get("gone", false)
		rows.append([("Tirado: " if gone else "Movido: ") + _map_name(key), "world", key, _map_spot(key, state["world"][key])])
	for key: String in state["quiet"]:
		var row: Dictionary = GameData.WILD_ENCOUNTERS[int(key)]
		rows.append(["Não nasce mais: " + _mob_name(row["kind"]), "quiet", key, WorldTerrain.snap(row["pos"])])
	for key: String in state["mobs"]:
		var row: Dictionary = state["mobs"][key]
		rows.append(["Nasce aqui: %d x %s" % [int(row["n"]), _mob_name(row["k"])], "mobs", key, _creator.call("spot", row["p"])])
	for key: String in state["pieces"]:
		var row: Dictionary = state["pieces"][key]
		rows.append(["Construção: " + _piece_name(row["k"]), "pieces", key, _creator.call("spot", row["p"])])
	var shown := 0
	for row: Array in rows:
		if not want.is_empty() and not GmCommands.slug(row[0]).contains(want):
			continue
		shown += 1
		if shown > 150:
			_list.add_child(Kit.label("Há mais: use a busca.", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM))
			break
		var frame := Kit.card("normal", Vector2.ZERO)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		frame.add_child(line)
		var text := Kit.label(row[0], UiTheme.FONT_SMALL)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.add_child(text)
		if (row[3] as Vector3).is_finite():
			line.add_child(_small("Ir / Go", _go.bind(row[3]), 44))
		line.add_child(_small("Devolver / Restore" if row[1] in ["world", "quiet"] else "Tirar / Remove", _ask.bind([[row[1], row[2], null]]), 84))
		_list.add_child(frame)


func _go(at: Vector3) -> void:
	_player.call("set_creator_fly", true)
	_player.global_position = at + Vector3(0, 4, 0)
	_player.reset_physics_interpolation()


func _order(text: String) -> void:
	_sure = ""
	_chat.call("send", text)


func _order_sure(text: String) -> void:
	if _sure == text:
		_order(text)
		return
	_sure = text
	say("Isso muda de vez este personagem e não tem volta. Clique de novo para confirmar.", true)


func _set_snap(value: float) -> void:
	_snap = value
	for b: Node in _snap_row.get_children():
		if b.has_meta("snap"):
			(b as Button).set_pressed_no_signal(b.get_meta("snap") == value)


static func _mob_name(kind: String) -> String:
	return str(GameData.ENEMIES.get(kind, {}).get("name", kind)).get_slice(" / ", 0)


static func _piece_name(kind: String) -> String:
	return "cópia de " + _map_name(kind.trim_prefix("copia:")) if kind.begins_with("copia:") else Catalog.title(kind).get_slice(" / ", 0)


static func _map_name(key: String) -> String:
	if key.begins_with("w:"):
		return "árvore ou pedra do mato"
	if not key.begins_with("n:"):
		return "parte do mapa"
	var title := key.get_slice("/", key.get_slice_count("/") - 1).trim_prefix("n:").rstrip("0123456789_")
	return title.replace("_", " ") if not title.is_empty() else "parte do mapa"


func _map_spot(key: String, value: Dictionary) -> Vector3:
	if value.has("p"):
		return _creator.call("spot", value["p"])
	if key.begins_with("f:"):
		var p := key.substr(2).get_slice("|", 0).split_floats(",")
		return Vector3(p[0], p[1], p[2]) if p.size() == 3 else Vector3.INF
	var node: Variant = _creator.call("resolve", key)
	if key.begins_with("w:"):
		return node.get("_harvestables")[key.substr(2)]["pos"] if node != null else Vector3.INF
	return (node as Node3D).global_position if node != null else Vector3.INF


# --- Pôr -------------------------------------------------------------------------------

func take_piece(id: String) -> void:
	_hold({"what": "piece", "value": {"k": id}})


func take_mob(id: String) -> void:
	_hold({"what": "mob", "kind": id})


func _hold(tool: Dictionary, yaw := 0.0, size := 1.0) -> void:
	let_go()
	_tool = tool
	_yaw = yaw
	_size = size
	_lift = 0.0
	if tool["what"] == "piece":
		_ghost = _creator.call("make", tool["value"])
	else:
		_ghost = _mob_ghost(tool["kind"])
	if _ghost == null:
		_tool = {}
		say("Esta peça não montou.", true)
		return
	for body: Node in _ghost.find_children("*", "CollisionObject3D", true, false):
		(body as CollisionObject3D).collision_layer = 0
		(body as CollisionObject3D).collision_mask = 0
	for part: Node in _ghost.find_children("*", "GeometryInstance3D", true, false):
		(part as GeometryInstance3D).transparency = 0.35
		(part as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_tree().current_scene.add_child(_ghost)
	_ghost.visible = false


func _mob_ghost(kind: String) -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var shape := CapsuleMesh.new()
	shape.radius = float(GameData.ENEMIES[kind].get("radius", 0.6))
	shape.height = maxf(shape.radius * 2.4, 1.5)
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(UiTheme.DANGER)
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shape.material = red
	body.mesh = shape
	body.position.y = shape.height * 0.5
	root.add_child(body)
	root.add_child(_tag(_mob_name(kind), shape.height + 0.5))
	return root


func _tag(text: String, y: float) -> Label3D:
	var tag := Label3D.new()
	tag.text = text
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.fixed_size = true
	tag.pixel_size = 0.0011
	tag.font_size = 34
	tag.outline_size = 10
	tag.position.y = y
	return tag


func let_go() -> void:
	_tool = {}
	if is_instance_valid(_ghost):
		_ghost.queue_free()
	_ghost = null


func _put_down() -> void:
	if not _at.is_finite():
		return
	var spot: Array = _creator.call("pack", _at)
	var from: Dictionary = _tool.get("from", {})
	if _tool["what"] == "mob":
		if from.has("enemy"):
			_creator.call("ask_mob", from["enemy"], _at)
		elif from.has("id"):
			var kept: Dictionary = (_creator.get("state")["mobs"][from["id"]] as Dictionary).duplicate()
			kept["p"] = spot
			_ask([["mobs", from["id"], kept]])
		else:
			_ask([["mobs", _creator.call("fresh_id"), {"k": _tool["kind"], "p": spot, "l": int(_level.value), "n": int(_count.value)}]])
	else:
		var value: Dictionary = (_tool["value"] as Dictionary).duplicate()
		value.merge({"p": spot, "y": _yaw, "s": _size}, true)
		if from.has("key"):
			value.erase("k")
			_ask([["world", from["key"], value]])
		else:
			_ask([["pieces", from.get("id", _creator.call("fresh_id")), value]])
	if not from.is_empty():
		let_go()
		unpick()


func _ask(changes: Array) -> void:
	_creator.call("ask", changes)


func undo() -> void:
	if _undo.is_empty():
		say("Nada para desfazer.")
		return
	_creator.call("ask", _undo.pop_back(), true)


func _on_done(inverse: Array, was_undo: bool) -> void:
	if not was_undo:
		_undo.append(inverse)
		if _undo.size() > 100:
			_undo.pop_front()
	say("Desfeito." if was_undo else "Feito. Já está salvo e todos veem.")


func _after_change() -> void:
	if _picked.get("what") == "piece" and not (_creator.get("state")["pieces"] as Dictionary).has(_picked["id"]):
		unpick()
	if _tab == 3:
		_fill.call_deferred()
	_show_marks()


## Etiqueta em cada ponto onde nasce um bicho posto por aqui.
func _show_marks() -> void:
	for mark: Node in _marks.values():
		mark.queue_free()
	_marks.clear()
	var mobs: Dictionary = _creator.get("state")["mobs"]
	for id: String in mobs:
		var row: Dictionary = mobs[id]
		var mark := _tag("● %d x %s%s" % [int(row["n"]), _mob_name(row["k"]), " nv %d" % int(row["l"]) if int(row["l"]) > 0 else ""], 0.0)
		mark.modulate = UiTheme.WARN
		get_tree().current_scene.add_child(mark)
		mark.global_position = _creator.call("spot", row["p"]) + Vector3(0, 0.3, 0)
		_marks[id] = mark


# --- Escolher ----------------------------------------------------------------------------

func _ray(skip: Array[RID] = []) -> Dictionary:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return {}
	var mouse := get_viewport().get_mouse_position()
	var from := camera.project_ray_origin(mouse)
	var query := PhysicsRayQueryParameters3D.create(from, from + camera.project_ray_normal(mouse) * 500.0, 1, skip)
	return _creator.get_world_3d().direct_space_state.intersect_ray(query)


func _rids(node: Node) -> Array[RID]:
	var out: Array[RID] = []
	if node != null:
		for body: Node in [node] + node.find_children("*", "CollisionObject3D", true, false):
			if body is CollisionObject3D:
				out.append((body as CollisionObject3D).get_rid())
	return out


func pick() -> void:
	unpick()
	var camera := get_viewport().get_camera_3d()
	var mouse := get_viewport().get_mouse_position()
	var enemy := _player.call("_enemy_drawn_under", camera, mouse) as Node3D
	if enemy != null:
		_picked = {"what": "mob", "enemy": str(enemy.name), "kind": str(enemy.get("kind")), "node": enemy}
		_show_pick("%s, nível %d" % [_mob_name(_picked["kind"]), int(enemy.get("level"))])
		return
	for id: String in _marks:
		var mark := _marks[id] as Node3D
		if not camera.is_position_behind(mark.global_position) and camera.unproject_position(mark.global_position).distance_to(mouse) < 26.0:
			_picked = {"what": "point", "id": id, "kind": _creator.get("state")["mobs"][id]["k"], "node": mark}
			_show_pick("Ponto de %s" % _mob_name(_picked["kind"]))
			return
	var hit := _ray()
	var piece := _piece_of(hit.get("collider"))
	if piece.is_empty():      # arbusto e flor não têm colisão: vale o que se vê
		piece = _soft_piece(camera, mouse, hit)
	if not piece.is_empty():
		_picked = {"what": "piece", "id": piece, "node": _creator.call("node_of", piece)}
		_show_pick(_piece_name(_creator.get("state")["pieces"][piece]["k"]).capitalize())
		return
	if hit.is_empty():
		return
	var collider := hit["collider"] as Node
	var wilds := get_tree().get_first_node_in_group("wilds")
	var wild := str(wilds.call("key_for_hit", collider, int(hit["shape"]))) if wilds != null else ""
	if not wild.is_empty():
		_picked = {"what": "wild", "key": "w:" + wild, "entry": wilds.get("_harvestables")[wild]}
		_show_pick("Árvore ou pedra do mato (só dá para tirar)")
		return
	if WorldTerrain.is_relief(collider):
		return
	_collider = collider
	_chain = _creator.call("chain", collider)
	if _chain.is_empty():
		say("Isto é parte do chão ou de um conjunto grande demais e não sai sozinho.", true)
		return
	_step = 0
	_pick_map()


func _pick_map() -> void:
	var unit := _chain[_step]
	var key := str(_creator.call("key_of", unit, _collider))
	if key.is_empty():
		say("Esta parte não dá para mudar: ela anda ou é montada na hora.", true)
		unpick()
		return
	_picked = {"what": "world", "key": key, "node": unit}
	var size := Catalog.bounds(unit, true).size
	_show_pick("Parte do mapa: %s, %.0f x %.0f m" % [_map_name(key), size.x, size.z])


func grow_pick(way: int) -> void:
	if _picked.get("what") == "world" and _chain.size() > 1:
		_step = clampi(_step + way, 0, _chain.size() - 1)
		_pick_map()


func _piece_of(collider: Variant) -> String:
	var node := collider as Node
	while node != null and node != _creator:
		if node.has_meta("creator_piece"):
			return str(node.get_meta("creator_piece"))
		node = node.get_parent()
	return ""


func _soft_piece(camera: Camera3D, mouse: Vector2, hit: Dictionary) -> String:
	var from := camera.project_ray_origin(mouse)
	var way := camera.project_ray_normal(mouse)
	var best := from.distance_to(hit["position"]) if not hit.is_empty() else 500.0
	var found := ""
	var pieces: Dictionary = _creator.get("state")["pieces"]
	for id: String in pieces:
		var row := Catalog.row(str(pieces[id]["k"]))
		var node := _creator.call("node_of", id) as Node3D
		if node == null or row.is_empty() or not str(row[4]) in ["", "trunk"]:
			continue
		var touch: Variant = Catalog.bounds(node, true).intersects_ray(from, way)
		if touch != null and from.distance_to(touch) < best:
			best = from.distance_to(touch)
			found = id
	return found


func _show_pick(title: String) -> void:
	_pick_title.text = title
	var what: String = _picked["what"]
	_pick_buttons["move"].visible = what != "wild"
	_pick_buttons["copy"].visible = what != "wild"
	_pick_buttons["more"].visible = what == "world" and _step < _chain.size() - 1
	_pick_buttons["less"].visible = what == "world" and _step > 0
	say("")


func unpick() -> void:
	_picked = {}
	_chain = []


## O que está escolhido, como valor de peça: {k, o, p, y, s}.
func _picked_value() -> Dictionary:
	if _picked["what"] == "piece":
		return _creator.get("state")["pieces"][_picked["id"]]
	var key: String = _picked["key"]
	var now: Variant = _creator.get("state")["world"].get(key)
	if now != null:      # já movido: o pé continua o mesmo
		return {"k": "copia:" + key, "o": now["o"], "y": now["y"], "s": now["s"]}
	var box := Catalog.bounds(_picked["node"], true)
	return {"k": "copia:" + key, "o": _creator.call("pack", box.get_center() - Vector3(0, box.size.y * 0.5, 0))}


func move_picked() -> void:
	_take(true)


func copy_picked() -> void:
	_take(false)


func _take(moving: bool) -> void:
	var was := _picked
	match str(was.get("what", "")):
		"mob", "point":
			_hold({"what": "mob", "kind": was["kind"], "from": was if moving else {}})
		"piece", "world":
			var value := _picked_value()
			_hold({"what": "piece", "value": value, "from": was if moving else {}}, float(value.get("y", 0.0)), float(value.get("s", 1.0)))


func drop_picked() -> void:
	match str(_picked.get("what", "")):
		"mob": _creator.call("ask_mob", _picked["enemy"])
		"point": _ask([["mobs", _picked["id"], null]])
		"piece": _ask([["pieces", _picked["id"], null]])
		"world", "wild": _ask([["world", _picked["key"], {"gone": true}]])
	unpick()


# --- Quadro a quadro e teclas ------------------------------------------------------------

func _process(_delta: float) -> void:
	if not is_instance_valid(_player) and NetworkManager.is_session_active() and NetworkManager.mmo:
		_find()
	_show_badge()
	if not active:
		return
	if not is_instance_valid(_player) or not NetworkManager.is_session_active():
		close()
		return
	_player.set("building", true)      # andar e voar sim, lutar não
	if is_instance_valid(_hud):
		_hud.modulate.a = 0.0
	_pick_box.visible = not _picked.is_empty() and _tool.is_empty()
	_options.visible = _tab < 2 and not _pick_box.visible      # um cartão por vez, a lista não encolhe
	_hint.text = HINT_IDLE if _tool.is_empty() else HINT_PLACE
	_fly_button.text = "Pousar (F9) / Land (F9)" if _player.get("creator_fly") else "Voar (F9) / Fly (F9)"
	if _marks.size() != (_creator.get("state")["mobs"] as Dictionary).size():
		_show_marks()
	_draw_box()
	if _tool.is_empty() or not is_instance_valid(_ghost):
		return
	var held: Variant = _tool.get("from", {}).get("node")
	var skip: Array[RID] = []      # o que está sendo movido não serve de chão para si mesmo
	if is_instance_valid(held):
		skip = _rids(held)
	var hit := _ray(skip)
	_ghost.visible = not hit.is_empty() and get_viewport().gui_get_hovered_control() == null
	if hit.is_empty():
		_at = Vector3.INF
		return
	_at = hit["position"]
	if _snap > 0.0 and _tool["what"] == "piece":
		_at.x = snappedf(_at.x, _snap)
		_at.z = snappedf(_at.z, _snap)
	_at.y += _lift
	_ghost.global_transform = _creator.call("frame_of", {"p": _creator.call("pack", _at), "y": _yaw, "s": _size})


func _draw_box() -> void:
	if not is_instance_valid(_box):
		_box = MeshInstance3D.new()
		_box.mesh = ImmediateMesh.new()
		var line := StandardMaterial3D.new()
		line.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		line.albedo_color = Color("#ffd36a")
		line.no_depth_test = true
		_box.material_override = line
		_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		get_tree().current_scene.add_child(_box)
	var mesh := _box.mesh as ImmediateMesh
	mesh.clear_surfaces()
	var box := AABB()
	if _picked.has("entry"):
		var entry: Dictionary = _picked["entry"]
		box = (entry["frame"] as Transform3D) * (entry["mm"] as MultiMesh).mesh.get_aabb()
		box.position += (entry["pos"] as Vector3) - (entry["frame"] as Transform3D).origin
	elif _picked.get("what") == "mob" and is_instance_valid(_picked["node"]):
		var r := float((_picked["node"] as Node).get("radius")) + 0.3
		box = AABB((_picked["node"] as Node3D).global_position - Vector3(r, 0, r), Vector3(r * 2.0, r * 2.0 + 0.6, r * 2.0))
	elif _picked.get("what") in ["piece", "world"] and is_instance_valid(_picked["node"]):
		box = Catalog.bounds(_picked["node"], true)
	if box.size.length() < 0.01:
		return
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for a in 8:
		for bit: int in [1, 2, 4]:
			if a & bit == 0:
				mesh.surface_add_vertex(box.get_endpoint(a))
				mesh.surface_add_vertex(box.get_endpoint(a | bit))
	mesh.surface_end()


func _typing() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	return (focus is LineEdit or focus is TextEdit) and focus.is_visible_in_tree()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	var key := event as InputEventKey
	if key.keycode in [KEY_F10, KEY_F9, KEY_F4] and not key.echo and not key.alt_pressed:      # Alt+F4 continua fechando o jogo
		if active or may():
			if key.keycode == KEY_F10:
				toggle()
			elif key.keycode == KEY_F4:
				toggle_unseen()
			else:
				toggle_fly()
			get_viewport().set_input_as_handled()
		return
	if not active:
		return
	if _typing():
		if key.keycode == KEY_ESCAPE:
			get_viewport().gui_get_focus_owner().release_focus()
			get_viewport().set_input_as_handled()
		return
	match key.keycode:
		KEY_ESCAPE:
			if not _tool.is_empty():
				let_go()
			elif not _picked.is_empty():
				unpick()
			else:
				close()
		KEY_Z:
			if not key.ctrl_pressed:
				return
			undo()
		KEY_R: _yaw = wrapf(_yaw + (-TURN if key.shift_pressed else TURN), -PI, PI)
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD: _size = minf(_size + 0.1, 5.0)
		KEY_MINUS, KEY_KP_SUBTRACT: _size = maxf(_size - 0.1, 0.2)
		KEY_PAGEUP: _lift += 0.25
		KEY_PAGEDOWN: _lift -= 0.25
		KEY_M: move_picked()
		KEY_C: copy_picked()
		KEY_DELETE: drop_picked()
		KEY_BRACKETRIGHT: grow_pick(1)
		KEY_BRACKETLEFT: grow_pick(-1)
		KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_SPACE, KEY_CTRL, KEY_SHIFT, KEY_F11, KEY_F4, KEY_ALT:
			return      # andar, voar e tela cheia seguem
	get_viewport().set_input_as_handled()      # nenhuma outra tela abre por cima desta


func _unhandled_input(event: InputEvent) -> void:
	if not active or not event is InputEventMouseButton or not event.pressed:
		return
	if _typing():
		get_viewport().gui_get_focus_owner().release_focus()
	match (event as InputEventMouseButton).button_index:
		MOUSE_BUTTON_LEFT:
			if _tool.is_empty():
				pick()
			else:
				_put_down()
		MOUSE_BUTTON_RIGHT:
			if _tool.is_empty():
				unpick()
			else:
				let_go()
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			get_tree().call_group("game_camera", "_zoom_input", event)
		_:
			return
	get_viewport().set_input_as_handled()

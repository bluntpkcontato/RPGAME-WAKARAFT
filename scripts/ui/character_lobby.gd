extends Control
## Lobby dos Personagens Criados: exibido logo após o login.
## Mostra os personagens já criados na conta (ou locais, no modo convidado),
## com palco 3D exibindo o herói selecionado vestindo seus equipamentos reais,
## botão direto "Entrar no Mundo" (sala única) e "+ Novo personagem".

signal enter_world_requested(record: Dictionary)
signal create_character_requested(preferred_class: String)
signal join_friend_requested(record: Dictionary, address: String, port: int)
signal logout_requested
signal delete_requested(class_id: String)

const GameData = preload("res://scripts/game/game_data.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Style = preload("res://scripts/ui/front_style.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const CreatedHeroVisual = preload("res://scripts/player/created_hero_visual.gd")
const HeroAppearance = preload("res://scripts/player/hero_appearance.gd")
const AccountStore = preload("res://scripts/game/account_store.gd")
const CharacterSave = preload("res://scripts/game/character_save.gd")
const WoodlandArt = preload("res://scripts/ui/woodland_art.gd")

const CLASS_ORDER := ["guardian", "arcanist", "ranger", "druid", "necromancer"]
const CLASS_NAMES := {
	"guardian": "Guardião / Guardian",
	"arcanist": "Arcanista / Arcanist",
	"ranger": "Patrulheiro / Ranger",
	"druid": "Druida / Druid",
	"necromancer": "Necromante / Necromancer",
}

var account_dir := AccountStore.DIR
var character_dir := CharacterSave.DIR

var _account_label: Label
var _logout_btn: Button
var _roster_list: VBoxContainer
var _new_char_btn: Button
var _empty_hint: Label
var _hero3d: Node3D
var _detail_crest: TextureRect
var _detail_name: Label
var _detail_meta: Label
var _detail_gear: Label
var _world_hint: Label
var _enter_btn: Button
var _online_badge: PanelContainer
var _coop_toggle: Button
var _coop_box: PanelContainer
var _coop_addr: LineEdit
var _coop_port: LineEdit
var _coop_join_btn: Button

var _records: Array[Dictionary] = []
var _selected_idx := -1
var _confirm_delete_key := ""
var _editable := true
var _dragging_stage := false
var _spin_pause := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _hero3d == null:
		return
	# o giro automático pausa enquanto você arrasta e por alguns segundos depois
	if _dragging_stage:
		return
	if _spin_pause > 0.0:
		_spin_pause -= delta
		return
	_hero3d.rotation.y += delta * 0.45


func _on_stage_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging_stage = mb.pressed
			_spin_pause = 4.0
			accept_event()
	elif event is InputEventMouseMotion and _dragging_stage and _hero3d != null:
		_hero3d.rotation.y += (event as InputEventMouseMotion).relative.x * 0.012
		_spin_pause = 4.0
		accept_event()


func set_editable(editable: bool) -> void:
	_editable = editable
	if _enter_btn != null:
		_enter_btn.disabled = (not editable) or _selected_idx < 0
	if _new_char_btn != null:
		_new_char_btn.disabled = (not editable) or not _has_free_slot()
	if _logout_btn != null:
		_logout_btn.disabled = not editable
	if _coop_join_btn != null:
		_coop_join_btn.disabled = (not editable) or _selected_idx < 0


func selected_record() -> Dictionary:
	if _selected_idx >= 0 and _selected_idx < _records.size():
		return _records[_selected_idx]
	return {}


func refresh(has_saved_world: bool = false, default_addr := "127.0.0.1", default_port := "7000") -> void:
	_confirm_delete_key = ""
	_records.clear()
	var logged := not AccountStore.active_username.is_empty()
	if _account_label != null:
		var realm := " · Servidor do Ermo" if NetworkManager.online else ""
		_account_label.text = ("Conta: %s%s" % [AccountStore.active_username, realm]) if logged else "Modo Convidado / Guest Mode"
	if _logout_btn != null:
		_logout_btn.text = "‹ Trocar conta / ‹ Switch account" if logged else "‹ Fazer login / ‹ Sign in"
	if _online_badge != null:
		_online_badge.visible = NetworkManager.online
	if _coop_addr != null and _coop_addr.text.strip_edges().is_empty():
		_coop_addr.text = default_addr
	if _coop_port != null and _coop_port.text.strip_edges().is_empty():
		_coop_port.text = default_port
	if _world_hint != null:
		_world_hint.text = "Mundo salvo pronto para continuar / Saved world ready to resume" if has_saved_world \
				else "Novo mundo será iniciado automaticamente / New world will start automatically"

	if logged:
		var chars := AccountStore.list_characters(AccountStore.active_username, account_dir)
		for cid: String in CLASS_ORDER:
			if chars.has(cid):
				var rec: Dictionary = (chars[cid] as Dictionary).duplicate(true)
				rec["class"] = cid
				rec["account"] = AccountStore.active_username
				_records.append(rec)
		# Também inclui eventual outra classe salva
		for cid: String in chars:
			if not (cid in CLASS_ORDER):
				var rec: Dictionary = (chars[cid] as Dictionary).duplicate(true)
				rec["class"] = cid
				rec["account"] = AccountStore.active_username
				_records.append(rec)
	else:
		for rec: Dictionary in CharacterSave.list_characters(character_dir):
			_records.append(rec)

	_rebuild_roster()
	if _records.is_empty():
		_select_index(-1)
	else:
		var next_idx := clampi(_selected_idx, 0, _records.size() - 1) if _selected_idx >= 0 else 0
		_select_index(next_idx)


func _has_free_slot() -> bool:
	if AccountStore.active_username.is_empty():
		return true
	var used := {}
	for rec: Dictionary in _records:
		used[str(rec.get("class", ""))] = true
	for cid: String in CLASS_ORDER:
		if not used.has(cid):
			return true
	return false


func _first_free_class() -> String:
	var used := {}
	for rec: Dictionary in _records:
		used[str(rec.get("class", ""))] = true
	for cid: String in CLASS_ORDER:
		if not used.has(cid):
			return cid
	return "guardian"


func _rebuild_roster() -> void:
	if _roster_list == null:
		return
	for child in _roster_list.get_children():
		_roster_list.remove_child(child)
		child.queue_free()

	_empty_hint.visible = _records.is_empty()
	for i in _records.size():
		_roster_list.add_child(_make_char_card(i, _records[i]))

	var can_create := _has_free_slot()
	_new_char_btn.visible = true
	_new_char_btn.disabled = (not _editable) or (not can_create)
	if _records.is_empty():
		_new_char_btn.text = "+ Criar personagem / + Create character"
		Style.style_button(_new_char_btn, "primary")
	elif can_create:
		_new_char_btn.text = "+ Novo personagem / + New character"
		Style.style_button(_new_char_btn, "secondary")
	else:
		_new_char_btn.text = "Todas as vagas preenchidas (4/4) / All slots full (4/4)"
		Style.style_button(_new_char_btn, "secondary")


func _make_char_card(index: int, rec: Dictionary) -> PanelContainer:
	var selected := index == _selected_idx
	var cname := str(rec.get("name", "Aventureiro"))
	var cls := str(rec.get("class", "guardian"))
	var lvl := maxi(int(rec.get("level", 1)), 1)
	var cls_label := str(CLASS_NAMES.get(cls, cls)).get_slice(" / ", 0)
	var cls_col: Color = UiTheme.CLASS_COLORS.get(cls, UiTheme.ACCENT)
	var key := "%s:%s" % [cls, cname]

	var card := PanelContainer.new()
	card.name = "CharCard_%d" % index
	var bg := Color("#361513", 0.96) if selected else Color(cls_col.darkened(0.84), 0.88)
	var border := Style.GOLD if selected else Color(Style.LINE, 0.85)
	var sb := Style.box(bg, border, 2 if selected else 1, 4, 8)
	if selected:
		sb.border_width_left = 4
	card.add_theme_stylebox_override("panel", sb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)

	# Botão principal do card (seleciona; duplo clique já entra no mundo)
	var pick := Button.new()
	pick.name = "SelectBtn_%d" % index
	pick.flat = true
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.custom_minimum_size = Vector2(0, 56)
	pick.focus_mode = Control.FOCUS_ALL
	pick.pressed.connect(_select_index.bind(index))
	pick.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.double_click and ev.button_index == MOUSE_BUTTON_LEFT and _editable:
			_select_index(index)
			_on_enter_pressed()
	)
	row.add_child(pick)

	var inner := HBoxContainer.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.add_theme_constant_override("separation", 9)
	pick.add_child(inner)

	var crest := TextureRect.new()
	crest.texture = WoodlandArt.class_crest(cls)
	crest.custom_minimum_size = Vector2(38, 38)
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(crest)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 2)
	inner.add_child(vbox)

	var top_line := HBoxContainer.new()
	top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_line.add_theme_constant_override("separation", 6)
	vbox.add_child(top_line)
	var name_l := Style.label(cname, 17, Style.GOLD_BRIGHT if selected else UiTheme.TEXT, true)
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.clip_text = true
	top_line.add_child(name_l)
	var lvl_l := Style.label("Nv %d" % lvl, 13, Style.GOLD, false)
	lvl_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_line.add_child(lvl_l)

	var sub_l := Style.label("%s  ·  %d itens" % [cls_label, (rec.get("gear", []) as Array).size()], 12, Style.TEXT_SOFT if selected else cls_col)
	sub_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(sub_l)

	if selected:
		var star := TextureRect.new()
		star.texture = WoodlandArt.four_star_icon(16, Style.GOLD_BRIGHT, Style.INK)
		star.custom_minimum_size = Vector2(16, 16)
		star.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(star)

	# Botão discreto de excluir (2 cliques para confirmar)
	var confirming := _confirm_delete_key == key
	var del_btn := Style.button("Confirmar?" if confirming else "×", "secondary", 30)
	Style.style_chip(del_btn)
	del_btn.name = "DeleteBtn_%d" % index
	del_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	del_btn.custom_minimum_size = Vector2(86 if confirming else 30, 30)
	del_btn.tooltip_text = "Clique novamente para excluir / Click again to delete" if confirming else "Excluir personagem / Delete character"
	if confirming:
		del_btn.add_theme_color_override("font_color", UiTheme.DANGER)
	del_btn.pressed.connect(_on_delete_clicked.bind(index, key))
	row.add_child(del_btn)
	return card


func _on_delete_clicked(index: int, key: String) -> void:
	if not _editable or index < 0 or index >= _records.size():
		return
	if _confirm_delete_key != key:
		_confirm_delete_key = key
		_rebuild_roster()
		return
	var rec := _records[index]
	if NetworkManager.online:
		delete_requested.emit(str(rec.get("class", "")))
		return
	AccountStore.delete_world(AccountStore.active_username, str(rec.get("class", "")), str(rec.get("name", "")))
	if not AccountStore.active_username.is_empty():
		AccountStore.delete_character(AccountStore.active_username, str(rec.get("class", "")), account_dir)
	else:
		CharacterSave.delete_character(str(rec.get("name", "")), character_dir)
	_confirm_delete_key = ""
	var director := get_tree().get_first_node_in_group("director")
	var has_save: bool = director != null and director.call("has_saved_world")
	refresh(has_save)


func _select_index(index: int) -> void:
	_selected_idx = index
	_confirm_delete_key = ""
	_rebuild_roster()
	var rec := selected_record()
	var has_char := not rec.is_empty()
	if has_char and _world_hint != null:   # cada personagem tem o seu mundo
		var own := FileAccess.file_exists(AccountStore.world_path(AccountStore.active_username, str(rec.get("class", "")), str(rec.get("name", ""))))
		_world_hint.text = "Mundo deste personagem: missões, masmorras e baús são só dele / This character's own world" if own \
				else "Mundo novo só deste personagem / A fresh world just for this character"
		if NetworkManager.online:
			_world_hint.text = "Missões, ouro e baús são só deste personagem / Quests, gold and chests belong to this character"
	_enter_btn.disabled = (not _editable) or (not has_char)
	_coop_join_btn.disabled = (not _editable) or (not has_char)

	if not has_char:
		_detail_name.text = "Nenhum personagem / No character"
		_detail_meta.text = "Crie seu primeiro herói para começar a aventura. / Create your first hero to begin."
		_detail_gear.text = ""
		if _detail_crest != null:
			_detail_crest.texture = WoodlandArt.class_crest("guardian")
		_enter_btn.text = "Entrar no Mundo / Enter World"
		if _hero3d != null:
			_hero3d.call("apply_profile", {"class": "guardian", "appearance": HeroAppearance.defaults()})
		return

	var cname := str(rec.get("name", "Aventureiro"))
	var cls := str(rec.get("class", "guardian"))
	var lvl := maxi(int(rec.get("level", 1)), 1)
	var cls_label := str(CLASS_NAMES.get(cls, cls))
	var xp := int((rec.get("progress", {}) as Dictionary).get("xp", 0))
	var owned_gear: Array = rec.get("gear", []) if rec.get("gear") is Array else []
	var eq: Dictionary = rec.get("equipped_gear", {}) if rec.get("equipped_gear") is Dictionary else {}
	var base_app: Dictionary = rec.get("appearance", HeroAppearance.defaults()) if rec.get("appearance") is Dictionary else HeroAppearance.defaults()

	# Monta visual com as peças vestidas (ou melhores peças conquistadas)
	var worn := eq.duplicate()
	for slot: String in GameData.ARMOR_FIELDS:
		if not worn.has(slot):
			var best := ""
			var best_tier := -1
			for item: Variant in owned_gear:
				var sid := str(item)
				var r: Dictionary = GameData.RECIPES.get(sid, {})
				if str(r.get("slot", "")) == slot and int(r.get("tier", 0)) > best_tier and GameData.weapon_usable(sid, cls):
					best_tier = int(r.get("tier", 0))
					best = sid
			if not best.is_empty():
				worn[slot] = best
	var visual_app := GameData.worn_look(base_app, worn)

	if _detail_crest != null:
		_detail_crest.texture = WoodlandArt.class_crest(cls)
	_detail_name.text = cname
	_detail_meta.text = "%s  ·  Nível %d  (%d XP)" % [cls_label.get_slice(" / ", 0), lvl, xp]
	var gear_names: Array[String] = []
	for slot: String in ["helm", "armor", "bottom", "gloves", "feet", "weapon", "shield"]:
		var item_id := str(worn.get(slot, ""))
		if not item_id.is_empty() and GameData.RECIPES.has(item_id):
			gear_names.append(str(GameData.RECIPES[item_id]["name"]).get_slice(" / ", 0))
	_detail_gear.text = ("Equipado: " + ", ".join(gear_names)) if not gear_names.is_empty() \
			else "Equipamento inicial / Starting gear"
	_enter_btn.text = "Entrar no Mundo / Enter World"
	if _hero3d != null:
		_hero3d.call("apply_profile", {"class": cls, "appearance": visual_app})


func _on_enter_pressed() -> void:
	var rec := selected_record()
	if rec.is_empty():
		return
	enter_world_requested.emit(rec)


func _on_coop_join_pressed() -> void:
	var rec := selected_record()
	if rec.is_empty():
		return
	var addr := _coop_addr.text.strip_edges()
	if addr.is_empty():
		addr = "127.0.0.1"
	var port := _coop_port.text.strip_edges().to_int()
	if port < 1024 or port > 65535:
		port = 7000
	join_friend_requested.emit(rec, addr, port)


# --- Construção da UI -----------------------------------------------------------

func _build() -> void:
	# Pílula de status online no topo direito (ao lado do botão Opções)
	_online_badge = Kit.hud_frame(6)
	_online_badge.name = "LobbyOnlineBadge"
	_online_badge.anchor_left = 1.0
	_online_badge.anchor_right = 1.0
	_online_badge.anchor_top = 0.0
	_online_badge.anchor_bottom = 0.0
	_online_badge.offset_left = -362
	_online_badge.offset_right = -172
	_online_badge.offset_top = 14
	_online_badge.offset_bottom = 50
	_online_badge.visible = NetworkManager.online
	add_child(_online_badge)
	var badge_row := HBoxContainer.new()
	badge_row.alignment = BoxContainer.ALIGNMENT_CENTER
	badge_row.add_theme_constant_override("separation", 7)
	_online_badge.add_child(badge_row)
	var dot := ColorRect.new()
	dot.custom_minimum_size = Vector2(8, 8)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.color = UiTheme.OK
	badge_row.add_child(dot)
	badge_row.add_child(Style.label("Servidor do Ermo · Online", 12, Style.TEXT_SOFT))

	var logo := WoodlandArt.plate("logo")
	logo.name = "WoodlandLogo"
	logo.custom_minimum_size = Vector2(0, 86)
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED

	# Coluna esquerda: logo ECOS ONLINE + cabeçalho da conta + lista de personagens + "+ Novo personagem"
	var left := PanelContainer.new()
	left.name = "RosterPanel"
	left.anchor_left = 0.0
	left.anchor_right = 0.0
	left.anchor_top = 0.0
	left.anchor_bottom = 1.0
	left.offset_left = 28
	left.offset_right = 352
	left.offset_top = 28
	left.offset_bottom = -28
	left.add_theme_stylebox_override("panel", Style.sanctuary_panel(18))
	add_child(left)

	var lbox := VBoxContainer.new()
	lbox.add_theme_constant_override("separation", 8)
	left.add_child(lbox)

	lbox.add_child(logo)
	var roster_title := Style.label("Seus Heróis / Your Heroes", 20, Style.GOLD, true)
	roster_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbox.add_child(roster_title)

	_account_label = Style.label("Conta", 13, Style.TEXT_SOFT, false)
	_account_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbox.add_child(_account_label)

	lbox.add_child(Kit.Rule.new())

	_empty_hint = Style.label(
		"Você ainda não tem personagens criados.\nClique abaixo para criar seu primeiro herói! / You have no characters yet. Click below to create your first hero!",
		14,
		Style.TEXT_SOFT
	)
	_empty_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbox.add_child(_empty_hint)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lbox.add_child(scroll)

	_roster_list = VBoxContainer.new()
	_roster_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_roster_list)

	_new_char_btn = Style.button("+ Novo personagem / + New character", "secondary", 46)
	_new_char_btn.name = "NewCharacterButton"
	_new_char_btn.pressed.connect(func() -> void: create_character_requested.emit(_first_free_class()))
	lbox.add_child(_new_char_btn)

	_logout_btn = Style.button("‹ Voltar ao login / ‹ Back to login", "secondary", 40)
	_logout_btn.name = "LobbyLogoutButton"
	_logout_btn.pressed.connect(func() -> void: logout_requested.emit())
	lbox.add_child(_logout_btn)

	# Centro: palco 3D giratório com o personagem selecionado
	var stage_holder := SubViewportContainer.new()
	stage_holder.name = "LobbyStage"
	stage_holder.stretch = true
	stage_holder.mouse_filter = Control.MOUSE_FILTER_STOP   # arrastar gira o personagem
	stage_holder.mouse_default_cursor_shape = Control.CURSOR_DRAG
	stage_holder.gui_input.connect(_on_stage_input)
	# Use all the space between the two panels so long weapons are not clipped.
	stage_holder.anchor_left = 0.292
	stage_holder.anchor_right = 0.708
	stage_holder.anchor_top = 0.06
	stage_holder.anchor_bottom = 0.88
	add_child(stage_holder)

	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	stage_holder.add_child(vp)

	var world := Node3D.new()
	vp.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0, 0, 0, 0)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.56, 0.54, 0.50)
	env.environment.ambient_light_energy = 0.72
	world.add_child(env)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-30, -34, 0)
	key.light_energy = 1.45
	key.light_color = Color("#ffe3b8")
	world.add_child(key)

	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-16, 148, 0)
	rim.light_energy = 0.72
	rim.light_color = Color("#8cb4d4")
	world.add_child(rim)

	_hero3d = CreatedHeroVisual.new()
	_hero3d.set("in_world", false)
	_hero3d.rotation.y = PI + 0.30   # frente 3/4 heroica virada para a câmera
	world.add_child(_hero3d)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 1.12, 4.5)
	cam.fov = 34.0
	world.add_child(cam)
	cam.look_at(Vector3(0.0, 0.96, 0.0))

	# Lado direito: detalhes do herói + botão principal "Entrar no Mundo" + co-op opcional
	var right := PanelContainer.new()
	right.name = "PlayPanel"
	right.anchor_left = 1.0
	right.anchor_right = 1.0
	right.anchor_top = 0.56
	right.anchor_bottom = 0.56
	right.offset_left = -352
	right.offset_right = -28
	right.offset_top = -185
	right.offset_bottom = 185
	right.grow_vertical = Control.GROW_DIRECTION_BOTH
	right.add_theme_stylebox_override("panel", Style.sanctuary_panel(20))
	add_child(right)

	var rbox := VBoxContainer.new()
	rbox.add_theme_constant_override("separation", 10)
	right.add_child(rbox)

	var hero_head := HBoxContainer.new()
	hero_head.add_theme_constant_override("separation", 10)
	rbox.add_child(hero_head)
	_detail_crest = TextureRect.new()
	_detail_crest.texture = WoodlandArt.class_crest("guardian")
	_detail_crest.custom_minimum_size = Vector2(44, 44)
	_detail_crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_detail_crest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hero_head.add_child(_detail_crest)

	var hero_title_col := VBoxContainer.new()
	hero_title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_title_col.add_theme_constant_override("separation", 2)
	hero_head.add_child(hero_title_col)
	hero_title_col.add_child(Style.caption("Herói Selecionado / Selected Hero"))
	_detail_name = Style.label("Nenhum personagem", 26, Style.TEXT, true)
	_detail_name.clip_text = true
	hero_title_col.add_child(_detail_name)

	_detail_meta = Style.label("", 14, Style.GOLD)
	_detail_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rbox.add_child(_detail_meta)
	_detail_gear = Style.label("", 13, Style.TEXT_SOFT)
	_detail_gear.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rbox.add_child(_detail_gear)
	_detail_gear.hide()
	var gear_toggle := Style.button("Equipamento / Equipment", "ghost", 28)
	gear_toggle.pressed.connect(func() -> void: _detail_gear.visible = not _detail_gear.visible)
	rbox.add_child(gear_toggle)

	rbox.add_child(Kit.Rule.new())

	_world_hint = Style.label("", 12, Style.MUTED)
	_world_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rbox.add_child(_world_hint)

	_enter_btn = Style.button("Entrar no Mundo / Enter World", "primary", 54)
	_enter_btn.name = "EnterWorldButton"
	_enter_btn.pressed.connect(_on_enter_pressed)
	rbox.add_child(_enter_btn)

	# Opção discreta e colapsável para entrar na sala de um amigo por IP
	_coop_toggle = Style.button("Jogar com amigo / Join a friend", "ghost", 32)
	_coop_toggle.name = "CoopToggleButton"
	_coop_toggle.pressed.connect(func() -> void: _coop_box.visible = not _coop_box.visible)
	rbox.add_child(_coop_toggle)
	_coop_toggle.visible = not NetworkManager.online

	_coop_box = PanelContainer.new()
	_coop_box.visible = false
	_coop_box.add_theme_stylebox_override("panel", Style.box(Color(0.05, 0.06, 0.07, 0.9), Style.LINE, 1, 6, 10))
	rbox.add_child(_coop_box)
	var cbox := VBoxContainer.new()
	cbox.add_theme_constant_override("separation", 8)
	_coop_box.add_child(cbox)
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 8)
	cbox.add_child(crow)
	_coop_addr = LineEdit.new()
	_coop_addr.placeholder_text = "IP (ex: 127.0.0.1)"
	_coop_addr.text = "127.0.0.1"
	_coop_addr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_coop_addr.custom_minimum_size = Vector2(0, 34)
	Style.style_field(_coop_addr)
	crow.add_child(_coop_addr)
	_coop_port = LineEdit.new()
	_coop_port.placeholder_text = "7000"
	_coop_port.text = "7000"
	_coop_port.max_length = 5
	_coop_port.custom_minimum_size = Vector2(84, 34)
	Style.style_field(_coop_port)
	crow.add_child(_coop_port)
	_coop_join_btn = Style.button("Conectar ao amigo / Join friend", "secondary", 36)
	_coop_join_btn.name = "CoopJoinButton"
	_coop_join_btn.pressed.connect(_on_coop_join_pressed)
	cbox.add_child(_coop_join_btn)

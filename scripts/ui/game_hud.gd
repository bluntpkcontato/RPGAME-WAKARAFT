extends Control
## Minimal in-game HUD. Always on screen: health and abilities, minimap, a small
## day/night pill, one discreet current objective and the allies' health.
## Everything else lives in menus: build mode (B) shows the stash and what can be
## raised; the room menu (Esc / Start) lists the day's objectives, the stash and
## the room (players, leave).

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const Minimap = preload("res://scripts/ui/minimap.gd")
const PARTY_COLORS: Array[Color] = [
	Color(0.24, 0.65, 1.0, 1.0),
	Color(0.26, 0.85, 0.52, 1.0),
	Color(0.98, 0.64, 0.22, 1.0),
	Color(0.88, 0.38, 0.78, 1.0),
]

const PHASE_NAMES := {
	"day": "Dia / Day", "dusk": "Crepúsculo / Dusk", "night": "Noite / Night", "dawn": "Aurora / Dawn",
}
const PHASE_COLORS := {
	"day": Color(0.95, 0.78, 0.35), "dusk": Color(0.92, 0.45, 0.3), "night": Color(0.45, 0.5, 0.95), "dawn": Color(0.95, 0.65, 0.6),
}

var _director: Node
var _player: Node

var _clock_title: Label
var _clock_bar: ProgressBar
var _clock_fill: StyleBoxFlat
var _clock_hint: Label
var _hearth_bar: ProgressBar
var _hearth_label: Label
var _objective_title: Label
var _objective_rows: VBoxContainer
var _party_rows: VBoxContainer
var _party_cache := ""
var _stash_labels := {}
var _minimap: Control
var _player_name: Label
var _player_role: Label
var _hp_bar: ProgressBar
var _hp_fill: StyleBoxFlat
var _hp_label: Label
var _slots := {}
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _prompt_bar: ProgressBar
var _boss_panel: PanelContainer
var _boss_bar: ProgressBar
var _banner: Label
var _banner_sub: Label
var _banner_tween: Tween
var _down_label: Label
var _vignette: ColorRect
var _objective_cache := ""
var _current_objective: Label
var _hearth_row: Control
var _menu: PanelContainer
var _save_button: Button
var _save_status: Label
var _build_mode: Control
var _craft_menu: Control
const BuildMode = preload("res://scripts/ui/build_mode.gd")
const CraftMenu = preload("res://scripts/ui/craft_menu.gd")


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.build()
	_build_vignette()
	_build_clock()
	_build_objectives()
	_build_minimap()
	_build_player_frame()
	_build_prompt()
	_build_boss_bar()
	_build_banner()
	_build_menu()
	_build_mode = BuildMode.new()
	_build_mode.name = "BuildMode"
	add_child(_build_mode)
	_craft_menu = CraftMenu.new()
	_craft_menu.name = "CraftMenu"
	add_child(_craft_menu)
	visible = false


func _process(_delta: float) -> void:
	if _director == null:
		_director = get_tree().get_first_node_in_group("director")
		if _director != null:
			_director.connect("event_raised", _on_event)
			_director.connect("state_changed", _refresh_objectives)
	var active := NetworkManager.is_session_active() and _director != null and bool(_director.call("is_running"))
	visible = active
	if not active:
		set_menu_open(false)
		return
	_player = _find_local_player()
	_update_clock()
	_update_player()
	_update_party()
	_update_boss()
	_refresh_objectives()


func _find_local_player() -> Node:
	if is_instance_valid(_player) and _player.is_inside_tree():
		return _player
	for player: Node in get_tree().get_nodes_in_group("players"):
		if player.is_multiplayer_authority():
			return player
	return null


# --- Layout ---------------------------------------------------------------------

func _label(text: String, size := 16, color := UiTheme.TEXT, title := false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	if title:
		label.add_theme_font_override("font", UiTheme.title_font())
	return label


func _bar(fill: Color, height := 14.0) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, height)
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.001
	bar.add_theme_stylebox_override("fill", UiTheme.fill_style(fill))
	return bar


func _anchored_panel(preset: Control.LayoutPreset, min_size: Vector2, margin: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size = min_size
	add_child(panel)
	panel.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE)
	panel.position += margin
	return panel


func _build_vignette() -> void:
	_vignette = ColorRect.new()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.color = Color(0.6, 0.0, 0.0, 0.0)
	add_child(_vignette)


func _build_clock() -> void:
	# Small day/night pill under the minimap.
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := UiTheme.panel(Color(0.07, 0.13, 0.14, 0.82), UiTheme.GOLD_DIM, 8, 1)
	style.set_content_margin_all(6)
	style.shadow_size = 0
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -184
	panel.offset_right = -16
	panel.offset_top = 188
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	panel.add_child(box)
	_clock_title = _label("Dia 1", 15, UiTheme.GOLD, true)
	_clock_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_clock_title)
	_clock_bar = _bar(PHASE_COLORS["day"], 5)
	_clock_fill = _clock_bar.get_theme_stylebox("fill") as StyleBoxFlat
	box.add_child(_clock_bar)
	_clock_hint = _label("", 12, UiTheme.TEXT_DIM)
	_clock_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_clock_hint)
	# The hearth only shows up when it matters: damaged, or dusk and night.
	var hearth_row := HBoxContainer.new()
	hearth_row.add_theme_constant_override("separation", 6)
	box.add_child(hearth_row)
	_hearth_row = hearth_row
	_hearth_label = _label("Fogo", 12, Color(1.0, 0.75, 0.45))
	hearth_row.add_child(_hearth_label)
	_hearth_bar = _bar(Color(0.95, 0.5, 0.15), 8)
	_hearth_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hearth_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hearth_row.add_child(_hearth_bar)

func _build_objectives() -> void:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.position = Vector2(16, 14)
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	# One discreet line: the next thing worth doing today.
	_current_objective = _label("", 15, UiTheme.TEXT)
	_current_objective.add_theme_constant_override("outline_size", 6)
	_current_objective.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.04, 0.85))
	column.add_child(_current_objective)
	_party_rows = VBoxContainer.new()
	_party_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_party_rows.add_theme_constant_override("separation", 5)
	column.add_child(_party_rows)


## Room menu (Esc / Start): the day's objectives and the stash, next to the
## room panel from the multiplayer HUD (players, leave).
func _build_menu() -> void:
	_menu = PanelContainer.new()
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.custom_minimum_size = Vector2(340, 0)
	add_child(_menu)
	_menu.anchor_left = 0.5
	_menu.anchor_right = 0.5
	_menu.offset_left = -360
	_menu.offset_right = -20
	_menu.offset_top = 150
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_menu.add_child(box)
	_objective_title = _label("", 17, UiTheme.GOLD, true)
	_objective_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective_title.custom_minimum_size = Vector2(310, 0)
	box.add_child(_objective_title)
	_objective_rows = VBoxContainer.new()
	_objective_rows.add_theme_constant_override("separation", 4)
	box.add_child(_objective_rows)
	box.add_child(HSeparator.new())
	var stash := GridContainer.new()
	stash.columns = 3
	stash.add_theme_constant_override("h_separation", 12)
	box.add_child(stash)
	for key: String in GameData.RESOURCES:
		var info: Dictionary = GameData.RESOURCES[key]
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 5)
		var icon := Panel.new()
		icon.custom_minimum_size = Vector2(14, 14)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var icon_style := UiTheme.fill_style(info["color"])
		icon_style.border_color = UiTheme.GOLD_DIM
		icon_style.set_border_width_all(1)
		icon_style.set_corner_radius_all(3)
		icon.add_theme_stylebox_override("panel", icon_style)
		chip.add_child(icon)
		var label := _label("%s 0" % info["name"].get_slice(" / ", 0), 14)
		chip.add_child(label)
		stash.add_child(chip)
		_stash_labels[key] = label
	var hint := _label("B construir · Esc fechar", 13, UiTheme.TEXT_DIM)
	box.add_child(hint)
	_save_button = Button.new()
	_save_button.text = "Salvar mundo / Save world"
	_save_button.pressed.connect(_on_save_pressed)
	box.add_child(_save_button)
	_save_status = _label("", 13, UiTheme.TEXT_DIM)
	_save_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_save_status)
	_menu.visible = false


func _on_save_pressed() -> void:
	if _director != null:
		var result: Error = _director.call("save_world")
		_save_status.text = "Mundo salvo / World saved" if result == OK else "Falha ao salvar / Save failed (%d)" % result


func is_menu_open() -> bool:
	return _menu != null and _menu.visible


func set_menu_open(open: bool) -> void:
	if _menu == null:
		return
	_menu.visible = open
	_save_button.visible = open and multiplayer.is_server()
	if not open:
		_save_status.text = ""
	var room := get_tree().current_scene.find_child("MultiplayerHud", true, false) if get_tree().current_scene != null else null
	if room != null and room.has_method("set_room_panel_visible"):
		room.call("set_room_panel_visible", open)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("room_menu"):
		return
	if _build_mode != null and bool(_build_mode.get("active")):
		return # Esc closes build mode first.
	if _craft_menu != null and bool(_craft_menu.get("active")):
		return
	set_menu_open(not is_menu_open())
	get_viewport().set_input_as_handled()

func _build_minimap() -> void:
	_minimap = Minimap.new()
	add_child(_minimap)
	_minimap.anchor_left = 1.0
	_minimap.anchor_right = 1.0
	_minimap.offset_left = -184
	_minimap.offset_right = -16
	_minimap.offset_top = 12
	_minimap.offset_bottom = 180


func _build_player_frame() -> void:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 16
	panel.offset_right = 16 + 492
	panel.offset_top = -168
	panel.offset_bottom = -14
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	_player_name = _label("", 18, UiTheme.GOLD, true)
	header.add_child(_player_name)
	_player_role = _label("", 14, UiTheme.TEXT_DIM)
	_player_role.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_player_role.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(_player_role)
	var hp_stack := Control.new()
	hp_stack.custom_minimum_size = Vector2(0, 20)
	box.add_child(hp_stack)
	_hp_bar = _bar(Color(0.35, 0.75, 0.3), 20)
	_hp_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_fill = _hp_bar.get_theme_stylebox("fill") as StyleBoxFlat
	hp_stack.add_child(_hp_bar)
	_hp_label = _label("", 13)
	_hp_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_stack.add_child(_hp_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	for entry: Array in [["attack", "J / Clique", "Atacar"], ["dodge", "Espaço", "Esquiva"], ["special", "Q", "Especial"], ["interact", "E", "Interagir"], ["build", "B", "Construir"]]:
		row.add_child(_ability_slot(entry[0], entry[1], entry[2]))


func _ability_slot(id: String, key: String, title: String) -> Control:
	var slot := PanelContainer.new()
	slot.custom_minimum_size = Vector2(88, 62)
	var style := UiTheme.panel(UiTheme.TEAL_LIGHT, UiTheme.GOLD_DIM, 8, 1)
	style.set_content_margin_all(4)
	style.shadow_size = 0
	slot.add_theme_stylebox_override("panel", style)
	var stack := Control.new()
	slot.add_child(stack)
	var cooldown := ColorRect.new()
	cooldown.color = Color(0, 0, 0, 0.55)
	cooldown.anchor_right = 1.0
	cooldown.anchor_bottom = 1.0
	cooldown.anchor_top = 1.0
	stack.add_child(cooldown)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 0)
	stack.add_child(box)
	var name_label := _label(title, 14, UiTheme.TEXT)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(name_label)
	var key_label := _label(key, 12, UiTheme.GOLD)
	key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(key_label)
	_slots[id] = {"cooldown": cooldown, "name": name_label, "style": style}
	return slot


func _build_prompt() -> void:
	_prompt_panel = PanelContainer.new()
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_prompt_panel)
	_prompt_panel.anchor_left = 0.5
	_prompt_panel.anchor_right = 0.5
	_prompt_panel.anchor_top = 1.0
	_prompt_panel.anchor_bottom = 1.0
	_prompt_panel.offset_left = -200
	_prompt_panel.offset_right = 200
	_prompt_panel.offset_top = -200
	_prompt_panel.offset_bottom = -130
	var box := VBoxContainer.new()
	_prompt_panel.add_child(box)
	_prompt_label = _label("", 16)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_prompt_label)
	_prompt_bar = _bar(UiTheme.GOLD, 8)
	box.add_child(_prompt_bar)
	_prompt_panel.visible = false


func _build_boss_bar() -> void:
	_boss_panel = PanelContainer.new()
	_boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_boss_panel)
	_boss_panel.anchor_left = 0.5
	_boss_panel.anchor_right = 0.5
	_boss_panel.offset_left = -280
	_boss_panel.offset_right = 280
	_boss_panel.offset_top = 150
	var box := VBoxContainer.new()
	_boss_panel.add_child(box)
	var title := _label("Troll das Fendas / Rift Troll", 17, Color(0.85, 0.65, 1.0), true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_boss_bar = _bar(Color(0.62, 0.25, 0.85), 16)
	box.add_child(_boss_bar)
	_boss_panel.visible = false


func _build_banner() -> void:
	var holder := VBoxContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	holder.anchor_left = 0.0
	holder.anchor_right = 1.0
	holder.anchor_top = 0.3
	holder.anchor_bottom = 0.3
	_banner = _label("", 40, UiTheme.GOLD, true)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_constant_override("outline_size", 8)
	_banner.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05, 0.9))
	holder.add_child(_banner)
	_banner_sub = _label("", 18, UiTheme.TEXT)
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.add_theme_constant_override("outline_size", 6)
	_banner_sub.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05, 0.9))
	holder.add_child(_banner_sub)
	holder.modulate.a = 0.0
	_down_label = _label("", 24, Color(1.0, 0.55, 0.5), true)
	_down_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_down_label.add_theme_constant_override("outline_size", 8)
	_down_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	add_child(_down_label)
	_down_label.anchor_left = 0.0
	_down_label.anchor_right = 1.0
	_down_label.anchor_top = 0.62
	_down_label.anchor_bottom = 0.62


# --- Updates --------------------------------------------------------------------

func _update_clock() -> void:
	var phase: String = _director.get("phase")
	var day: int = _director.get("day")
	_clock_title.text = "Dia %d · %s" % [day, str(PHASE_NAMES.get(phase, phase)).split(" / ")[0]]
	var length := maxf(float(_director.get("phase_length")), 0.01)
	_clock_bar.value = clampf(float(_director.get("phase_time")) / length, 0.0, 1.0)
	_clock_fill.bg_color = PHASE_COLORS.get(phase, Color.WHITE)
	var left := int(ceil(float(_director.call("time_left"))))
	var clock := "%d:%02d" % [left / 60, left % 60]
	match phase:
		"day":
			_clock_hint.text = "%s até anoitecer" % clock
		"dusk":
			_clock_hint.text = "%s — anoitecendo" % clock
		"night":
			_clock_hint.text = "%s até amanhecer" % clock
		_:
			_clock_hint.text = "Amanhecendo..."
	var hearth_max := maxf(float(_director.get("hearth_max")), 1.0)
	var hearth_hp := float(_director.get("hearth_hp"))
	_hearth_bar.value = hearth_hp / hearth_max
	_hearth_label.text = "Fogo %d" % int(hearth_hp)
	_hearth_row.visible = not _director.get("expedition") and (phase in ["dusk", "night"] or hearth_hp < hearth_max - 1.0)
	var stash: Dictionary = _director.get("stash")
	var cap := int(_director.call("stash_cap"))
	for resource: String in _stash_labels:
		var limit := "" if resource == "essence" else "/%d" % cap
		var name_text: String = GameData.RESOURCES[resource]["name"]
		(_stash_labels[resource] as Label).text = "%s %d%s" % [name_text.get_slice(" / ", 0), int(stash.get(resource, 0)), limit]


func _refresh_objectives() -> void:
	if _director == null:
		return
	var list: Array = _director.call("evaluate_objectives")
	var plan := GameData.day_plan(int(_director.get("day")))
	var key := str(plan["title"]) + str(list)
	if key == _objective_cache:
		return
	_objective_cache = key
	_objective_title.text = "Exploração / Exploration" if _director.get("expedition") else str(plan["title"]).split(" / ")[0]
	_current_objective.text = _pick_current(list)
	for child in _objective_rows.get_children():
		child.queue_free()
	for objective: Dictionary in list:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var box := Panel.new()
		box.custom_minimum_size = Vector2(14, 14)
		box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var style := UiTheme.fill_style(Color(0.45, 0.8, 0.35) if objective["done"] else Color(0, 0, 0, 0.3))
		style.border_color = UiTheme.GOLD
		style.set_border_width_all(1)
		style.set_corner_radius_all(3)
		box.add_theme_stylebox_override("panel", style)
		row.add_child(box)
		var text := str(objective["text"]).split(" / ")[0]
		var label := _label(text, 15, UiTheme.TEXT_DIM if objective["done"] else UiTheme.TEXT)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		if not str(objective["progress"]).is_empty():
			row.add_child(_label(str(objective["progress"]), 14, UiTheme.GOLD))
		_objective_rows.add_child(row)


## First unfinished goal; "survive" only once the rest is done.
func _pick_current(list: Array) -> String:
	var fallback := ""
	for objective: Dictionary in list:
		if objective["done"]:
			continue
		var text := str(objective["text"]).split(" / ")[0]
		if not str(objective["progress"]).is_empty() and objective["type"] != "survive":
			text += "  " + str(objective["progress"])
		if objective["type"] in ["survive", "boss"]:
			if fallback.is_empty():
				fallback = text
			continue
		return "◆ " + text
	return "◆ " + fallback if not fallback.is_empty() else ""


func _update_player() -> void:
	if _player == null:
		return
	_player_name.text = str(_player.get("display_name"))
	var kit: Dictionary = _player.get("kit")
	var perks: Dictionary = _player.get("perks")
	_player_role.text = "%s · %s" % [str(perks.get("name", "")).split(" / ")[0], str(kit.get("name", "")).split(" / ")[0]]
	var hp := float(_player.get("health"))
	var hp_max := maxf(float(_player.get("max_health")), 1.0)
	var ratio := hp / hp_max
	_hp_bar.value = ratio
	_hp_fill.bg_color = Color(0.85, 0.25, 0.2).lerp(Color(0.35, 0.75, 0.3), smoothstep(0.15, 0.6, ratio))
	_hp_label.text = "%d / %d" % [int(ceil(hp)), int(hp_max)]
	_vignette.color.a = lerpf(_vignette.color.a, 0.22 * (1.0 - smoothstep(0.1, 0.35, ratio)), 0.1)
	var special: Dictionary = kit.get("special", {})
	_set_slot("attack", float(_player.get("attack_cooldown")), 0.6, "Atacar")
	_set_slot("dodge", float(_player.get("dodge_cooldown")), float(_player.get("dodge_cooldown_max")), "Esquiva")
	_set_slot("special", float(_player.get("special_cooldown")), float(_player.get("special_cooldown_max")), str(special.get("name", "Especial")).split(" / ")[0])
	var info: Dictionary = _player.get("interaction")
	_set_slot("interact", 0.0, 1.0, "Interagir", not info.is_empty())
	var building := bool(_build_mode.get("active"))
	_set_slot("build", 0.0, 1.0, "Construir", building)

	if bool(_player.get("downed")):
		_down_label.text = "Você caiu! Um aliado pode te reerguer (E)\nRenascendo em %ds" % int(ceil(float(_player.get("down_timer"))))
	else:
		_down_label.text = ""

	if info.is_empty() or building or bool(_player.get("building")):
		_prompt_panel.visible = false
	else:
		_prompt_panel.visible = true
		var ok: bool = info.get("ok", true)
		_prompt_label.text = ("[E] " if ok else "") + str(info["text"]) + ("" if ok else "\nRecursos insuficientes / Not enough resources")
		_prompt_label.add_theme_color_override("font_color", UiTheme.TEXT if ok else Color(1.0, 0.6, 0.5))
		var hold := maxf(float(_player.get("interaction_hold")), 0.01)
		var progress := float(_player.get("interaction_progress"))
		_prompt_bar.value = progress if info["kind"] in ["harvest", "repair"] else progress / hold


func _set_slot(id: String, remaining: float, total: float, title: String, highlight := false) -> void:
	var slot: Dictionary = _slots[id]
	var cooldown: ColorRect = slot["cooldown"]
	cooldown.anchor_top = 1.0 - clampf(remaining / maxf(total, 0.01), 0.0, 1.0)
	(slot["name"] as Label).text = title
	var style: StyleBoxFlat = slot["style"]
	style.border_color = UiTheme.GOLD if highlight or (remaining <= 0.0 and id == "special") else UiTheme.GOLD_DIM


func _update_party() -> void:
	var players: Array[Node] = get_tree().get_nodes_in_group("players")
	players.sort_custom(func(a: Node, b: Node) -> bool:
		return int(a.get("player_slot")) < int(b.get("player_slot"))
	)
	var sig := ""
	# Allies only: your own health is in the frame at the bottom.
	players.assign(players.filter(func(p: Node) -> bool: return not p.is_multiplayer_authority()))
	for p: Node in players:
		sig += "%d:%s:%d:%d:%s|" % [
			int(p.get("player_slot")),
			str(p.get("display_name")),
			int(ceil(float(p.get("health")))),
			int(ceil(float(p.get("max_health")))),
			str(bool(p.get("downed"))),
		]
	if sig == _party_cache:
		return
	_party_cache = sig
	for child in _party_rows.get_children():
		child.queue_free()
	for p: Node in players:
		var slot := clampi(int(p.get("player_slot")), 0, PARTY_COLORS.size() - 1)
		var col := PARTY_COLORS[slot]
		var card := PanelContainer.new()
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.custom_minimum_size = Vector2(215, 0)
		var style := UiTheme.panel(Color(0.08, 0.14, 0.16, 0.88), col.lerp(UiTheme.GOLD, 0.35), 8, 1)
		style.set_content_margin_all(6)
		style.shadow_size = 0
		card.add_theme_stylebox_override("panel", style)
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 8)
		card.add_child(hbox)
		var badge := PanelContainer.new()
		badge.custom_minimum_size = Vector2(30, 26)
		var bstyle := UiTheme.fill_style(col.darkened(0.15))
		bstyle.border_color = UiTheme.GOLD
		bstyle.set_border_width_all(1)
		bstyle.set_corner_radius_all(5)
		badge.add_theme_stylebox_override("panel", bstyle)
		var blabel := _label("J%d" % (slot + 1), 13, Color.WHITE, true)
		blabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		blabel.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.add_child(blabel)
		hbox.add_child(badge)
		var vbox := VBoxContainer.new()
		vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vbox.add_theme_constant_override("separation", 3)
		hbox.add_child(vbox)
		var pname := str(p.get("display_name"))
		var downed_tag := " [Caído]" if bool(p.get("downed")) else ""
		vbox.add_child(_label(pname + downed_tag, 13, Color(1.0, 0.55, 0.5) if bool(p.get("downed")) else UiTheme.TEXT))
		var hp := float(p.get("health"))
		var hp_max := maxf(float(p.get("max_health")), 1.0)
		var ratio := clampf(hp / hp_max, 0.0, 1.0)
		var bar := _bar(Color(0.85, 0.25, 0.2).lerp(Color(0.35, 0.78, 0.32), smoothstep(0.15, 0.6, ratio)), 8)
		bar.value = ratio
		vbox.add_child(bar)
		_party_rows.add_child(card)


func _update_boss() -> void:
	var boss: Node = null
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		if enemy.get("kind") == "troll":
			boss = enemy
			break
	_boss_panel.visible = boss != null
	if boss != null:
		_boss_bar.value = float(boss.get("health")) / maxf(float(boss.get("max_health")), 1.0)


func _on_event(kind: String, text: String) -> void:
	var parts := text.split(" / ")
	var main := parts[0]
	var sub := parts[1] if parts.size() > 1 else ""
	var color := UiTheme.GOLD
	var hold := 2.6
	match kind:
		"night", "boss", "hearth_out":
			color = Color(0.85, 0.55, 1.0) if kind != "hearth_out" else Color(1.0, 0.45, 0.35)
			hold = 3.2
		"warning":
			color = Color(1.0, 0.65, 0.4)
		"objective", "built":
			color = Color(0.65, 0.95, 0.55)
			hold = 1.8
		"dawn", "victory":
			color = Color(1.0, 0.85, 0.5)
	_banner.text = main
	_banner.add_theme_color_override("font_color", color)
	_banner.add_theme_font_size_override("font_size", 40 if kind in ["night", "day", "dawn", "boss", "hearth_out", "victory"] else 26)
	_banner_sub.text = sub
	var holder := _banner.get_parent() as Control
	if _banner_tween != null:
		_banner_tween.kill()
	_banner_tween = create_tween()
	_banner_tween.tween_property(holder, "modulate:a", 1.0, 0.25)
	_banner_tween.tween_interval(hold)
	_banner_tween.tween_property(holder, "modulate:a", 0.0, 0.6)
	_objective_cache = ""

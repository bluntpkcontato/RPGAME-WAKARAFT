extends Control
## Minimal in-game HUD, built from the Ermo UI kit (ui_kit.gd). Always on
## screen: health and abilities, minimap, a small day pill, one current
## objective and the allies' health. Everything else lives in menus: build mode
## (B), the workbench, the backpack (Tab) and the room menu (Esc / Start), one
## window with tabs for objectives, the group stash and the room.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const Minimap = preload("res://scripts/ui/minimap.gd")
const BuildMode = preload("res://scripts/ui/build_mode.gd")
const CraftMenu = preload("res://scripts/ui/craft_menu.gd")
const TalentWindow = preload("res://scripts/ui/talent_window.gd")
const Talents = preload("res://scripts/game/talents.gd")
const Inventory = preload("res://scripts/ui/inventory_panel.gd")
const ItemIcons = preload("res://scripts/ui/item_icons.gd")
const ICONS := {
	"attack": preload("res://assets/third_party/tabler/swords.svg"),
	"jump": preload("res://assets/third_party/tabler/arrow-big-up.svg"),
	"dodge": preload("res://assets/third_party/tabler/bolt.svg"),
	"interact": preload("res://assets/third_party/tabler/hand-grab.svg"),
	"build": preload("res://assets/third_party/tabler/hammer.svg"),
	"technique": preload("res://assets/third_party/tabler/sparkles.svg"),
	"heart": preload("res://assets/third_party/tabler/heart.svg"),
	"fruit": preload("res://assets/third_party/tabler/apple.svg"),
	"day": preload("res://assets/third_party/tabler/sun.svg"),
	"night": preload("res://assets/third_party/tabler/moon-stars.svg"),
}
const CLASS_ICONS := {
	"guardian": preload("res://assets/third_party/tabler/shield.svg"),
	"arcanist": preload("res://assets/third_party/tabler/sparkles.svg"),
	"ranger": preload("res://assets/third_party/tabler/bow.svg"),
	"druid": preload("res://assets/third_party/tabler/leaf.svg"),
}
const CLASS_NAMES := {"guardian": "Guardião", "arcanist": "Arcanista", "ranger": "Patrulheiro", "druid": "Druida"}
const TECHNIQUE_LABELS := {"guardian": "Bastião", "arcanist": "Glacial", "ranger": "Retorno", "druid": "Raízes"}
const PHASE_NAMES := {
	"day": "Dia / Day", "dusk": "Crepúsculo / Dusk", "night": "Noite / Night", "dawn": "Aurora / Dawn",
}
const PHASE_COLORS := {
	"day": UiTheme.WARN, "dusk": Color(0.92, 0.5, 0.32), "night": Color(0.5, 0.56, 0.95), "dawn": Color(0.95, 0.68, 0.6),
}
const MENU_TABS := ["Objetivos", "Estoque", "Sala"]

var _director: Node
var _player: Node

# Day pill.
var _clock_title: Label
var _clock_icon: TextureRect
var _clock_bar: Kit.Meter
var _clock_hint: Label
var _camera_badge: Label
var _hearth_bar: Kit.Meter
var _hearth_label: Label
var _hearth_row: Control
# Objective and party (top left).
var _objective_frame: PanelContainer
var _objective_tag: Label
var _current_objective: Label
var _objective_cache := ""
var _party_rows: VBoxContainer
var _party_cache := ""
# Player frame.
var _player_name: Label
var _class_icon: TextureRect
var _race_tag: PanelContainer
var _class_tag: PanelContainer
var _hp_bar: Kit.Meter
var _hunger_bar: Kit.Meter
var _hunger_label: Label
var _potion_label: Label
var _aid_label: Label
var _status_label: Label
var _fruit_label: Label
var _slots := {}
var _actions: HBoxContainer
var _talents: Control
var _level_tag: PanelContainer
var _xp_bar: Kit.Meter
var _points_label: Label
var _technique_slot: Kit.AbilitySlot
var _shown_class := ""
# Prompt, boss, banner.
var _prompt_panel: PanelContainer
var _prompt_key: Control
var _prompt_label: Label
var _prompt_bar: Kit.Meter
var _boss_panel: PanelContainer
var _boss_bar: Kit.Meter
var _boss_name: Label
var _target_panel: PanelContainer
var _target_bar: Kit.Meter
var _target_name: Label
var _reticle: Control
var _banner: Label
var _banner_sub: Label
var _banner_tween: Tween
var _down_label: Label
var _vignette: ColorRect
# Room menu (Esc).
var _menu: PanelContainer
var _menu_title: Label
var _menu_subtitle: Label
var _menu_tabs: HBoxContainer
var _menu_pages: Array[Control] = []
var _menu_tab := 0
var _objective_title: Label
var _objective_rows: VBoxContainer
var _stash_labels := {}
var _room_rows: VBoxContainer
var _save_button: Button
var _leave_button: Button
var _save_status: Label
var _minimap: Control
var _build_mode: Control
var _craft_menu: Control
var _inventory: Control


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
	_build_reticle()
	_build_banner()
	_build_menu()
	_build_mode = BuildMode.new()
	_build_mode.name = "BuildMode"
	add_child(_build_mode)
	_craft_menu = CraftMenu.new()
	_craft_menu.name = "CraftMenu"
	add_child(_craft_menu)
	_inventory = Inventory.new()
	_inventory.name = "Inventory"
	add_child(_inventory)
	_talents = TalentWindow.new()
	_talents.name = "Talents"
	add_child(_talents)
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
		if _inventory.visible:
			_inventory.call("close_inventory")
		return
	_player = _find_local_player()
	_update_clock()
	_update_player()
	_update_party()
	_update_boss()
	_update_target_hud()
	_update_reticle()
	_refresh_objectives()
	if is_menu_open():
		_update_menu()


func _find_local_player() -> Node:
	if is_instance_valid(_player) and _player.is_inside_tree():
		return _player
	for player: Node in get_tree().get_nodes_in_group("players"):
		if player.is_multiplayer_authority():
			return player
	return null


# --- Layout ---------------------------------------------------------------------

func _icon(texture: Texture2D, edge: float, tint := Color.WHITE) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.custom_minimum_size = Vector2.ONE * edge
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.modulate = tint
	return icon


func _spacer() -> Control:
	var grow := Control.new()
	grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return grow


func _outlined(label: Label, size := 8) -> Label:
	label.add_theme_constant_override("outline_size", size)
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.03, 0.9))
	return label


func _build_vignette() -> void:
	_vignette = ColorRect.new()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.color = Color(0.6, 0.0, 0.0, 0.0)
	add_child(_vignette)


## Small day/night pill under the minimap; the hearth row shows up only when it
## matters (damaged, or dusk and night).
func _build_clock() -> void:
	var panel := Kit.hud_frame(UiTheme.SPACE_S)
	add_child(panel)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -184
	panel.offset_right = -16
	panel.offset_top = 190
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiTheme.SPACE_XS)
	panel.add_child(box)
	var headline := HBoxContainer.new()
	headline.alignment = BoxContainer.ALIGNMENT_CENTER
	headline.add_theme_constant_override("separation", 6)
	box.add_child(headline)
	_clock_icon = _icon(ICONS["day"], 18, UiTheme.WARN)
	headline.add_child(_clock_icon)
	_clock_title = Kit.label("Dia 1", UiTheme.FONT_BODY, UiTheme.GOLD, true)
	headline.add_child(_clock_title)
	_clock_bar = Kit.meter(UiTheme.WARN, 6)
	box.add_child(_clock_bar)
	_clock_hint = Kit.label("", UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM)
	_clock_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_clock_hint)
	_camera_badge = Kit.label("V · Isométrica", UiTheme.FONT_CAPTION, UiTheme.TEXT_MUTED)
	_camera_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_camera_badge)
	var hearth_row := HBoxContainer.new()
	hearth_row.add_theme_constant_override("separation", 6)
	box.add_child(hearth_row)
	_hearth_row = hearth_row
	_hearth_label = Kit.label("Fogo", UiTheme.FONT_CAPTION, UiTheme.WARN)
	hearth_row.add_child(_hearth_label)
	_hearth_bar = Kit.meter(UiTheme.WARN, 8)
	hearth_row.add_child(_hearth_bar)


## Top left: the next thing worth doing today, then the allies.
func _build_objectives() -> void:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.position = Vector2(16, 14)
	column.add_theme_constant_override("separation", UiTheme.SPACE_S)
	add_child(column)
	_objective_frame = Kit.hud_frame(UiTheme.SPACE_S)
	_objective_frame.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(_objective_frame)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiTheme.SPACE_S)
	_objective_frame.add_child(row)
	var tag := Kit.tag("Objetivo", UiTheme.GOLD)
	row.add_child(tag)
	_objective_tag = tag.get_child(0) as Label
	_current_objective = Kit.label("", UiTheme.FONT_SMALL)
	row.add_child(_current_objective)
	_objective_frame.visible = false
	_party_rows = VBoxContainer.new()
	_party_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_party_rows.add_theme_constant_override("separation", UiTheme.SPACE_XS + 2)
	column.add_child(_party_rows)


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
	var panel := Kit.hud_frame(UiTheme.SPACE_S + 2)
	add_child(panel)
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 16
	panel.offset_right = 286
	panel.offset_top = -126
	panel.offset_bottom = -14
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	panel.add_child(box)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	box.add_child(header)
	_class_icon = _icon(CLASS_ICONS["guardian"], 18, UiTheme.GOLD)
	header.add_child(_class_icon)
	_player_name = Kit.label("", UiTheme.FONT_BODY + 2, UiTheme.TEXT, true)
	_player_name.clip_text = true
	_player_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_player_name)
	_race_tag = Kit.tag("", UiTheme.TEXT_DIM)
	_race_tag.visible = false
	header.add_child(_race_tag)
	_class_tag = Kit.tag("", UiTheme.GOLD)
	_class_tag.visible = false
	header.add_child(_class_tag)
	_level_tag = Kit.tag("Nv 1", UiTheme.GOLD)
	header.add_child(_level_tag)
	_hp_bar = Kit.meter(UiTheme.HEALTH, 15, 1.0)
	box.add_child(_hp_bar)
	_xp_bar = Kit.meter(UiTheme.PROGRESS, 3, 0.0)
	_xp_bar.tooltip_text = "Experiência / Experience"
	box.add_child(_xp_bar)
	var food_row := HBoxContainer.new()
	food_row.add_theme_constant_override("separation", 5)
	box.add_child(food_row)
	food_row.add_child(_icon(ICONS["fruit"], 14, UiTheme.HUNGER))
	_hunger_bar = Kit.meter(UiTheme.HUNGER, 6)
	food_row.add_child(_hunger_bar)
	_hunger_label = Kit.label("100%", UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM)
	_hunger_label.custom_minimum_size.x = 34
	_hunger_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	food_row.add_child(_hunger_label)
	_status_label = Kit.label("", UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM)
	_status_label.visible = false
	box.add_child(_status_label)
	var quick := HBoxContainer.new()
	quick.add_theme_constant_override("separation", 6)
	box.add_child(quick)
	quick.add_child(Kit.key_badge("H"))
	quick.add_child(_icon(ICONS["heart"], 14, UiTheme.DANGER))
	_potion_label = Kit.label("0", UiTheme.FONT_CAPTION, UiTheme.TEXT)
	quick.add_child(_potion_label)
	quick.add_child(_spacer())
	quick.add_child(Kit.key_badge("Z"))
	quick.add_child(_icon(ItemIcons.texture_for("bandage"), 16))
	_aid_label = Kit.label("0", UiTheme.FONT_CAPTION, UiTheme.TEXT)
	_aid_label.tooltip_text = "Curativo: antídoto se envenenado, senão bandagem / First aid: antidote when poisoned, else bandage"
	_aid_label.mouse_filter = Control.MOUSE_FILTER_STOP
	quick.add_child(_aid_label)
	quick.add_child(_spacer())
	quick.add_child(Kit.key_badge("G"))
	quick.add_child(_icon(ICONS["fruit"], 14, UiTheme.WARN))
	_fruit_label = Kit.label("0", UiTheme.FONT_CAPTION, UiTheme.TEXT)
	_fruit_label.tooltip_text = "Comida (mochila + estoque). G ou R3 come a melhor / Food (bag + stash). G or R3 eats the best"
	quick.add_child(_fruit_label)
	quick.add_child(_spacer())
	quick.add_child(Kit.key_badge("Tab"))
	quick.add_child(Kit.label("Mochila", UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM))
	quick.add_child(_spacer())
	quick.add_child(Kit.key_badge("P"))
	_points_label = Kit.label("Poderes", UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM)
	quick.add_child(_points_label)

	var actions := HBoxContainer.new()
	_actions = actions
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.add_theme_constant_override("separation", 6)
	add_child(actions)
	for entry: Array in [["attack", "J", "Atacar"], ["jump", "Espaço", "Pular"], ["dodge", "Shift", "Esquiva"], ["special", "Q", "Especial"], ["technique", "T", "Técnica"], ["interact", "E", "Interagir"], ["build", "B", "Construir"]]:
		var icon: Texture2D = CLASS_ICONS["guardian"] if entry[0] == "special" else ICONS[entry[0]]
		var slot := Kit.ability_slot(icon, entry[1], entry[2], UiTheme.GOLD)
		slot.name = "Slot_" + str(entry[0])
		actions.add_child(slot)
		_slots[entry[0]] = slot
	(_slots["attack"] as Kit.AbilitySlot).show_seconds = false
	_technique_slot = _slots["technique"]
	_technique_slot.hide()
	actions.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	actions.grow_horizontal = Control.GROW_DIRECTION_BOTH
	actions.grow_vertical = Control.GROW_DIRECTION_BEGIN
	actions.offset_top -= 12
	actions.offset_bottom -= 12


func _build_prompt() -> void:
	_prompt_panel = Kit.hud_frame(UiTheme.SPACE_S + 2)
	add_child(_prompt_panel)
	_prompt_panel.anchor_left = 0.5
	_prompt_panel.anchor_right = 0.5
	_prompt_panel.anchor_top = 1.0
	_prompt_panel.anchor_bottom = 1.0
	_prompt_panel.offset_left = -190
	_prompt_panel.offset_right = 190
	_prompt_panel.offset_top = -170
	_prompt_panel.offset_bottom = -112
	_prompt_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_prompt_panel.add_child(box)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", UiTheme.SPACE_S)
	box.add_child(row)
	_prompt_key = Kit.key_badge("E")
	row.add_child(_prompt_key)
	_prompt_label = Kit.label("", UiTheme.FONT_BODY)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt_label.custom_minimum_size.x = 200
	row.add_child(_prompt_label)
	_prompt_bar = Kit.meter(UiTheme.PROGRESS, 6, 0.0)
	box.add_child(_prompt_bar)
	_prompt_panel.visible = false


func _build_boss_bar() -> void:
	_boss_panel = Kit.hud_frame(UiTheme.SPACE_S)
	add_child(_boss_panel)
	_boss_panel.anchor_left = 0.5
	_boss_panel.anchor_right = 0.5
	_boss_panel.offset_left = -215
	_boss_panel.offset_right = 215
	_boss_panel.offset_top = 56
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiTheme.SPACE_XS)
	_boss_panel.add_child(box)
	_boss_name = Kit.label("", UiTheme.FONT_BODY + 1, UiTheme.TEXT, true)
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_boss_name)
	_boss_bar = Kit.meter(UiTheme.BOSS, 12)
	box.add_child(_boss_bar)
	_boss_panel.visible = false

	_target_panel = Kit.hud_frame(UiTheme.SPACE_S)
	add_child(_target_panel)
	_target_panel.anchor_left = 0.5
	_target_panel.anchor_right = 0.5
	_target_panel.offset_left = -155
	_target_panel.offset_right = 155
	_target_panel.offset_top = 14
	var tbox := VBoxContainer.new()
	tbox.add_theme_constant_override("separation", 4)
	_target_panel.add_child(tbox)
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 6)
	tbox.add_child(trow)
	trow.add_child(Kit.key_badge("R"))
	_target_name = Kit.label("Alvo", UiTheme.FONT_SMALL + 1, UiTheme.GOLD, true)
	_target_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trow.add_child(_target_name)
	_target_bar = Kit.meter(UiTheme.DANGER, 10)
	tbox.add_child(_target_bar)
	_target_panel.visible = false


func _build_reticle() -> void:
	# Refined, discreet reticle: delicate pinpoint + airy broken ring so it
	# stays crisp on grass, sand, water and night without overpowering the art.
	_reticle = Control.new()
	_reticle.name = "ActionReticle"
	_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reticle.size = Vector2(24, 24)
	_reticle.draw.connect(_draw_reticle)
	_reticle.visible = false
	add_child(_reticle)


func _draw_reticle() -> void:
	var c := _reticle.size * 0.5
	var unit := _reticle.size.x / 24.0
	var shadow := Color(0.05, 0.05, 0.04, 0.42)
	var soft_ring := Color(1.0, 1.0, 1.0, 0.58)
	var crisp := Color(1.0, 1.0, 1.0, 0.88)
	# Four delicate curved arcs with clean breathing gaps at the cardinal axes.
	var r := 6.6 * unit
	var gap := 0.34
	for q in 4:
		var a0 := float(q) * PI * 0.5 + gap
		var a1 := float(q + 1) * PI * 0.5 - gap
		_reticle.draw_arc(c, r, a0, a1, 10, shadow, 2.2 * unit, true)
		_reticle.draw_arc(c, r, a0, a1, 10, soft_ring, 1.05 * unit, true)
	# Tiny subtle pinpoint center dot.
	_reticle.draw_circle(c, 2.2 * unit, shadow, true, -1.0, true)
	_reticle.draw_circle(c, 1.35 * unit, crisp, true, -1.0, true)


func _update_reticle() -> void:
	if _reticle == null:
		return
	var rig := get_tree().get_first_node_in_group("game_camera")
	var cam := get_viewport().get_camera_3d()
	var in_action: bool = rig != null and bool(rig.get("action_camera"))
	if _camera_badge != null:
		_camera_badge.text = "V · Câmera Ombro" if in_action else "V · Isométrica (W→Mira)"
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	# Top-down view: the game hides the system cursor and the reticle IS the
	# cursor — it goes anywhere on the screen and the hero aims at what is under it.
	var aiming: bool = rig != null and rig.has_method("is_topdown_aiming") and bool(rig.call("is_topdown_aiming"))
	# Gamepad right stick: the reticle circles the hero where the stick points.
	var pad_aim: Vector3 = _player.call("_pad_aim_offset") if _player != null and _player.has_method("_pad_aim_offset") and not captured else Vector3.ZERO
	_reticle.visible = captured or in_action or aiming or pad_aim != Vector3.ZERO
	if not _reticle.visible:
		return
	var screen_point := get_viewport().get_visible_rect().size * 0.5
	var locked: Node3D = _player.get("locked_target") if _player != null else null
	var has_lock: bool = is_instance_valid(locked) and bool(locked.call("is_alive"))
	if aiming and pad_aim == Vector3.ZERO:
		screen_point = get_viewport().get_mouse_position()
	elif pad_aim != Vector3.ZERO and cam != null and _player is Node3D:
		var aim_at: Vector3 = _player.call("aim_point")
		if aim_at.is_finite() and not cam.is_position_behind(aim_at):
			screen_point = cam.unproject_position(aim_at)
	elif has_lock and cam != null and not captured:
		# Without a mouse cursor to follow, the reticle marks the locked enemy.
		var lock_at := locked.global_position + Vector3(0, 0.6, 0)
		if not cam.is_position_behind(lock_at):
			screen_point = cam.unproject_position(lock_at)
	var side := roundf(clampf(get_viewport().get_visible_rect().size.y / 768.0, 1.0, 1.5) * 24.0)
	if not is_equal_approx(_reticle.size.x, side):
		_reticle.size = Vector2(side, side)
		_reticle.queue_redraw()
	_reticle.position = screen_point - _reticle.size * 0.5
	_reticle.modulate = Color(1.0, 0.80, 0.44, 0.86) if has_lock else Color(0.98, 0.95, 0.88, 0.72)


func _build_banner() -> void:
	var holder := VBoxContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	holder.anchor_left = 0.0
	holder.anchor_right = 1.0
	holder.anchor_top = 0.3
	holder.anchor_bottom = 0.3
	_banner = _outlined(Kit.label("", UiTheme.FONT_DISPLAY, UiTheme.GOLD, true))
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	holder.add_child(_banner)
	_banner_sub = _outlined(Kit.label("", UiTheme.FONT_HEADING - 2, UiTheme.TEXT), 6)
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	holder.add_child(_banner_sub)
	holder.modulate.a = 0.0
	_down_label = _outlined(Kit.label("", 24, UiTheme.DANGER, true))
	_down_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_down_label)
	_down_label.anchor_left = 0.0
	_down_label.anchor_right = 1.0
	_down_label.anchor_top = 0.62
	_down_label.anchor_bottom = 0.62


# --- Room menu (Esc / Start) -------------------------------------------------------

## One window with tabs: the day's objectives, the group stash and the room
## (players, save, leave). Replaces the old pair of side-by-side panels.
func _build_menu() -> void:
	var win: Dictionary = Kit.window("Dia 1", "")
	_menu = win["root"]
	_menu.custom_minimum_size = Vector2(560, 0)
	add_child(_menu)
	_menu.anchor_left = 0.5
	_menu.anchor_right = 0.5
	_menu.anchor_top = 0.5
	_menu.anchor_bottom = 0.5
	_menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_menu.grow_vertical = Control.GROW_DIRECTION_BOTH
	_menu_title = win["title"]
	var body: VBoxContainer = win["body"]
	var head := _menu_title.get_parent() as HBoxContainer
	head.add_child(_spacer())
	_menu_subtitle = Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	_menu_subtitle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_menu_subtitle)
	_menu_tabs = Kit.tabs(MENU_TABS, 0)
	body.add_child(_menu_tabs)
	for i in _menu_tabs.get_child_count():
		(_menu_tabs.get_child(i) as Button).pressed.connect(_select_menu_tab.bind(i))

	# Objetivos
	var goals := VBoxContainer.new()
	goals.add_theme_constant_override("separation", 5)
	body.add_child(goals)
	_objective_title = Kit.label("", UiTheme.FONT_BODY, UiTheme.GOLD, true)
	_objective_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	goals.add_child(_objective_title)
	_objective_rows = VBoxContainer.new()
	_objective_rows.add_theme_constant_override("separation", 5)
	goals.add_child(_objective_rows)
	_menu_pages.append(goals)

	# Estoque
	var stash_page := VBoxContainer.new()
	stash_page.add_theme_constant_override("separation", UiTheme.SPACE_S)
	body.add_child(stash_page)
	stash_page.add_child(Kit.label("Estoque do grupo: cada baú aumenta o limite de cada recurso.", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM))
	var stash := GridContainer.new()
	stash.columns = 3
	stash.add_theme_constant_override("h_separation", UiTheme.SPACE_XL)
	stash.add_theme_constant_override("v_separation", UiTheme.SPACE_S)
	stash_page.add_child(stash)
	for key: String in GameData.RESOURCES:
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 6)
		chip.add_child(Kit.resource_mark(key, 12.0))
		var label := Kit.label("", UiTheme.FONT_SMALL)
		chip.add_child(label)
		stash.add_child(chip)
		_stash_labels[key] = label
	_menu_pages.append(stash_page)

	# Sala
	var room := VBoxContainer.new()
	room.add_theme_constant_override("separation", UiTheme.SPACE_S)
	body.add_child(room)
	_room_rows = VBoxContainer.new()
	_room_rows.add_theme_constant_override("separation", 4)
	room.add_child(_room_rows)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", UiTheme.SPACE_S)
	room.add_child(actions)
	_save_button = Kit.button("Salvar mundo", "secondary")
	_save_button.pressed.connect(_on_save_pressed)
	actions.add_child(_save_button)
	_leave_button = Kit.button("Sair da sala", "danger")
	_leave_button.pressed.connect(_on_leave_pressed)
	actions.add_child(_leave_button)
	_save_status = Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	_save_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	room.add_child(_save_status)
	_menu_pages.append(room)

	var hint := Kit.label("Esc fechar · ←/→ trocar aba · B construir", UiTheme.FONT_CAPTION, UiTheme.TEXT_MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(hint)
	_select_menu_tab(0)
	_menu.visible = false


func _select_menu_tab(index: int) -> void:
	_menu_tab = posmod(index, _menu_pages.size())
	Kit.select_tab(_menu_tabs, _menu_tab)
	for i in _menu_pages.size():
		_menu_pages[i].visible = i == _menu_tab


func _on_save_pressed() -> void:
	if _director != null:
		var result: Error = _director.call("save_world")
		_save_status.text = "Mundo salvo / World saved" if result == OK else "Falha ao salvar / Save failed (%d)" % result


func _on_leave_pressed() -> void:
	set_menu_open(false)
	var room := get_tree().current_scene.find_child("MultiplayerHud", true, false) if get_tree().current_scene != null else null
	if room != null:
		(room.get("leave_button") as Button).pressed.emit()


func is_menu_open() -> bool:
	return _menu != null and _menu.visible


func set_menu_open(open: bool) -> void:
	if _menu == null:
		return
	_menu.visible = open
	_save_button.visible = open and multiplayer.is_server()
	if open and _save_status.text.is_empty() and multiplayer.is_server():
		_save_status.text = "O mundo também se salva sozinho ao amanhecer e quando alguém sai."
	if open:
		_select_menu_tab(_menu_tab)
		_update_menu()
	else:
		_save_status.text = ""
	# The room now lives in the "Sala" tab: keep the lobby's session panel hidden.
	var room := get_tree().current_scene.find_child("MultiplayerHud", true, false) if get_tree().current_scene != null else null
	if room != null and room.has_method("set_room_panel_visible"):
		room.call("set_room_panel_visible", false)


func _update_menu() -> void:
	if _director == null:
		return
	var count := get_tree().get_nodes_in_group("players").size()
	_menu_subtitle.text = "%s · porta %d · %d/4" % ["Host" if multiplayer.is_server() else "Convidado", int(NetworkManager.current_port), count]
	var stash: Dictionary = _director.get("stash")
	var cap := int(_director.call("stash_cap"))
	for resource: String in _stash_labels:
		var limit := "" if resource == "essence" else "/%d" % cap
		var amount := int(stash.get(resource, 0))
		var label: Label = _stash_labels[resource]
		label.text = "%s %d%s" % [Kit.resource_name(resource), amount, limit]
		label.add_theme_color_override("font_color", UiTheme.WARN if resource != "essence" and amount >= cap else UiTheme.TEXT)
	var players: Array[Node] = get_tree().get_nodes_in_group("players")
	players.sort_custom(func(a: Node, b: Node) -> bool: return int(a.get("player_slot")) < int(b.get("player_slot")))
	var sig := ""
	for p: Node in players:
		sig += "%s:%s:%s|" % [p.name, str(p.get("display_name")), str(p.get("class_id"))]
	if _room_rows.get_meta("sig", "") == sig:
		return
	_room_rows.set_meta("sig", sig)
	for child in _room_rows.get_children():
		child.queue_free()
	for p: Node in players:
		var slot := clampi(int(p.get("player_slot")), 0, UiTheme.PARTY_COLORS.size() - 1)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UiTheme.SPACE_S)
		row.add_child(Kit.label("J%d" % (slot + 1), UiTheme.FONT_BODY, UiTheme.PARTY_COLORS[slot], true))
		var who := str(p.get("display_name"))
		if p.name == "1":
			who += "  (host)"
		if p.is_multiplayer_authority():
			who += "  · você"
		var name_label := Kit.label(who, UiTheme.FONT_BODY)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var class_id := str(p.get("class_id"))
		row.add_child(Kit.tag(CLASS_NAMES.get(class_id, class_id), UiTheme.CLASS_COLORS.get(class_id, UiTheme.GOLD)))
		_room_rows.add_child(row)


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("talents") and not is_menu_open() and not _talents.visible and not _inventory.visible 			and not bool(_build_mode.get("active")) and not bool(_craft_menu.get("active")):
		if is_instance_valid(_player) and _player.call("is_alive"):
			_talents.call("open_for", _player, _director)
			get_viewport().set_input_as_handled()
		return
	if not visible or not event.is_action_pressed("inventory") or is_menu_open() or _talents.visible:
		return
	if bool(_build_mode.get("active")) or bool(_craft_menu.get("active")):
		return
	if _inventory.visible:
		_inventory.call("close_inventory")
	elif is_instance_valid(_player) and _player.call("is_alive"):
		_inventory.call("open_for", _player, _director)
	else:
		return
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if _build_mode != null and bool(_build_mode.get("active")):
		return # Esc closes build mode first.
	if _craft_menu != null and bool(_craft_menu.get("active")):
		return
	if is_menu_open() and (event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right")):
		_select_menu_tab(_menu_tab + (1 if event.is_action_pressed("ui_right") else -1))
		get_viewport().set_input_as_handled()
		return
	if not event.is_action_pressed("room_menu") or _inventory.visible:
		return
	set_menu_open(not is_menu_open())
	get_viewport().set_input_as_handled()


# --- Updates --------------------------------------------------------------------

func _update_clock() -> void:
	var phase: String = _director.get("phase")
	var day: int = _director.get("day")
	var left := int(ceil(float(_director.call("time_left"))))
	var clock := "%d:%02d" % [left / 60, left % 60]
	_clock_title.text = "Dia %d  ·  %s" % [day, clock]
	var color: Color = PHASE_COLORS.get(phase, UiTheme.WARN)
	_clock_icon.texture = ICONS["night"] if phase in ["night", "dusk"] else ICONS["day"]
	_clock_icon.modulate = color
	var length := maxf(float(_director.get("phase_length")), 0.01)
	_clock_bar.value = clampf(float(_director.get("phase_time")) / length, 0.0, 1.0)
	_clock_bar.color = color
	_clock_hint.visible = false
	var hearth_max := maxf(float(_director.get("hearth_max")), 1.0)
	var hearth_hp := float(_director.get("hearth_hp"))
	var ratio := hearth_hp / hearth_max
	_hearth_bar.value = ratio
	_hearth_bar.color = UiTheme.WARN if ratio > 0.35 else UiTheme.DANGER
	_hearth_label.text = "Fogo %d" % int(hearth_hp)
	_hearth_row.visible = not _director.get("expedition") and (phase in ["dusk", "night"] or hearth_hp < hearth_max - 1.0)


func _refresh_objectives() -> void:
	if _director == null:
		return
	var list: Array = _director.call("evaluate_objectives")
	var plan := GameData.day_plan(int(_director.get("day")))
	var ruin_objective := ""
	var training_objective := ""
	if _player != null:
		var waystone: Node3D = _director.get("waystone")
		ruin_objective = waystone.call("objective_for", _player.global_position)
		var peer: int = _player.call("peer_id")
		var needs: Dictionary = _director.get_node("Survival").call("status", peer)
		if waystone.call("has_checkpoint") and not needs["technique"]:
			training_objective = "Volte à fogueira para aprender sua técnica"
			if str(_director.call("technique_learning_problem", peer, _player.global_position)).is_empty():
				training_objective = "Abra a mochila (Tab) para aprender sua técnica"
	var campaign: Node = _director.get("campaign")
	var mission: Dictionary = campaign.call("current_mission") if _director.get("expedition") and campaign != null else {}
	var key := str(plan["title"]) + str(list) + ruin_objective + training_objective + str(mission.get("id", ""))
	if key == _objective_cache:
		return
	_objective_cache = key
	var day_title := "Exploração" if _director.get("expedition") else str(plan["title"]).split(" / ")[0]
	if not mission.is_empty():
		day_title = str(mission["title"])
	_menu_title.text = day_title
	if ruin_objective.is_empty():
		_objective_title.text = day_title
		_objective_tag.text = str(campaign.call("chapter_title")) if not mission.is_empty() else "Objetivo"
		_current_objective.text = training_objective if not training_objective.is_empty() else _pick_current(list)
	else:
		_objective_title.text = "Ruínas do Marco"
		_objective_tag.text = "Ruínas do Marco"
		_current_objective.text = ruin_objective.get_slice(" / ", 0)
	_objective_frame.visible = not _current_objective.text.is_empty()
	_objective_title.visible = _objective_title.text != _menu_title.text
	for child in _objective_rows.get_children():
		child.queue_free()
	if not str(mission.get("intro", "")).is_empty():
		var intro := Kit.label(str(mission["intro"]), UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
		intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_objective_rows.add_child(intro)
	for objective: Dictionary in list:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UiTheme.SPACE_S)
		var done: bool = objective["done"]
		row.add_child(Kit.Swatch.new(UiTheme.OK if done else UiTheme.SURFACE_DEEP, 12.0))
		var label := Kit.label(str(objective["text"]).split(" / ")[0], UiTheme.FONT_BODY - 1, UiTheme.TEXT_MUTED if done else UiTheme.TEXT)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		if not str(objective["progress"]).is_empty():
			row.add_child(Kit.label(str(objective["progress"]), UiTheme.FONT_SMALL, UiTheme.OK if done else UiTheme.TEXT_DIM))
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
		return text
	return fallback


func _set_tag(tag: PanelContainer, text: String, color: Color) -> void:
	var label := tag.get_child(0) as Label
	if label.text == text:
		return
	label.text = text
	label.add_theme_color_override("font_color", color)
	var box := (tag.get_theme_stylebox("panel") as StyleBoxFlat).duplicate() as StyleBoxFlat
	box.bg_color = Color(color, 0.16)
	box.border_color = Color(color, 0.7)
	tag.add_theme_stylebox_override("panel", box)


func _update_player() -> void:
	if _player == null:
		return
	_player_name.text = str(_player.get("display_name"))
	var kit: Dictionary = _player.get("kit")
	var perks: Dictionary = _player.get("perks")
	var class_id: String = _player.get("class_id")
	var accent: Color = UiTheme.CLASS_COLORS.get(class_id, UiTheme.GOLD)
	_set_tag(_race_tag, str(perks.get("name", "")).split(" / ")[0], UiTheme.TEXT_DIM)
	_set_tag(_class_tag, str(kit.get("name", "")).split(" / ")[0], accent)
	var hp := float(_player.get("health"))
	var hp_max := maxf(float(_player.get("max_health")), 1.0)
	var ratio := hp / hp_max
	_hp_bar.value = ratio
	_hp_bar.color = UiTheme.HEALTH_LOW.lerp(UiTheme.HEALTH, smoothstep(0.15, 0.6, ratio))
	_hp_bar.text = "%d / %d" % [int(ceil(hp)), int(hp_max)]
	var needs: Dictionary = _director.get_node("Survival").call("status", _player.call("peer_id"))
	var hunger := float(needs["hunger"])
	_hunger_bar.value = hunger / 100.0
	_hunger_bar.color = UiTheme.DANGER if hunger < GameData.HUNGER_LOW else UiTheme.HUNGER
	_hunger_label.text = "%d%%" % int(ceil(hunger))
	_hunger_label.add_theme_color_override("font_color", UiTheme.DANGER if hunger < GameData.HUNGER_LOW else UiTheme.TEXT_DIM)
	_fruit_label.text = "%d" % int(_director.get_node("Survival").call("food_count", _player.call("peer_id")))
	_potion_label.text = "%d" % int(needs["health_potion"])
	var me := int(_player.call("peer_id"))
	_aid_label.text = "%d/%d" % [int(needs.get("bandage", 0)), int(needs.get("antidote", 0))]
	var states: Array[String] = []
	var poison := float(_director.call("buff_left", me, "poison"))
	if poison > 0.0:
		states.append("☠ Veneno %ds · Z antídoto" % ceili(poison) if int(needs.get("antidote", 0)) > 0 else "☠ Veneno %ds" % ceili(poison))
	if float(_director.call("buff_left", me, "bandage")) > 0.0:
		states.append("✚ Bandagem")
	var ward := float(_director.call("buff_left", me, "antidote"))
	if ward > 0.0:
		states.append("Imune %ds" % ceili(ward))
	_status_label.text = "  ·  ".join(states)
	_status_label.visible = not states.is_empty()
	_status_label.add_theme_color_override("font_color", Color("#9be05a") if poison > 0.0 else UiTheme.TEXT_DIM)
	var peer := int(_player.call("peer_id"))
	var xp := int(_director.call("xp_of", peer))
	var free := Talents.points_left(xp, _director.call("talents_of", peer))
	_set_tag(_level_tag, "Nv %d" % Talents.level_for(xp), UiTheme.GOLD)
	var step: Array = Talents.level_progress(xp)
	_xp_bar.value = 1.0 if int(step[1]) == 0 else float(step[0]) / float(step[1])
	_points_label.text = "+%d" % free if free > 0 else "Poderes"
	_points_label.add_theme_color_override("font_color", UiTheme.GOLD if free > 0 else UiTheme.TEXT_DIM)
	_vignette.color.a = lerpf(_vignette.color.a, 0.22 * (1.0 - smoothstep(0.1, 0.35, ratio)), 0.1)

	# Class identity: the special and the technique wear the class color and icon.
	if _shown_class != class_id:
		_shown_class = class_id
		if _class_icon != null:
			_class_icon.texture = CLASS_ICONS.get(class_id, CLASS_ICONS["guardian"])
			_class_icon.modulate = accent
		var special_slot: Kit.AbilitySlot = _slots["special"]
		special_slot.icon = CLASS_ICONS.get(class_id, CLASS_ICONS["guardian"])
		special_slot.accent = accent
		_technique_slot.accent = accent
	var special: Dictionary = kit.get("special", {})
	_set_slot("attack", float(_player.get("attack_cooldown")), 0.6, "Atacar")
	var dodge_name: String = {"shield_dash": "Rolagem", "blink": "Lampejo", "roll": "Rolagem"}.get(kit["dodge"]["style"], "Esquiva")
	_set_slot("dodge", float(_player.get("dodge_cooldown")), float(_player.get("dodge_cooldown_max")), dodge_name)
	var recharge_full := maxf(float(_player.get("dodge_cooldown_max")), 0.01)
	(_slots["dodge"] as Kit.AbilitySlot).set_charges(int(_player.get("dodge_charges")), int(_player.get("dodge_charges_max")), 1.0 - float(_player.get("dodge_recharge")) / recharge_full)
	_set_slot("special", float(_player.get("special_cooldown")), float(_player.get("special_cooldown_max")), str(special.get("name", "Especial")).split(" / ")[0])
	_technique_slot.visible = bool(needs["technique"])
	if _technique_slot.visible:
		var technique: Dictionary = GameData.TECHNIQUES[class_id]
		var ready := float(_player.get("technique_cooldown")) <= 0.0
		var primed := class_id not in ["ranger", "arcanist"] or float(_player.get("technique_window")) > 0.0
		var title: String = TECHNIQUE_LABELS[class_id] if primed or not ready else "Após esquiva"
		_set_slot("technique", _player.get("technique_cooldown"), technique["cooldown"], title, ready and primed)
		_technique_slot.disabled = ready and not primed
	var info: Dictionary = _player.get("interaction")
	_set_slot("interact", 0.0, 1.0, "Interagir", not info.is_empty())
	var building := bool(_build_mode.get("active"))
	_actions.visible = not building
	_set_slot("build", 0.0, 1.0, "Construir", building)
	var downed := bool(_player.get("downed"))
	for id: String in _slots:
		if id != "technique":
			(_slots[id] as Kit.AbilitySlot).disabled = downed

	if downed:
		_down_label.text = "Você caiu! Um aliado pode te reerguer (E)\nRenascendo em %ds" % int(ceil(float(_player.get("down_timer"))))
	else:
		_down_label.text = ""

	if info.is_empty() or building or bool(_player.get("building")) or _inventory.visible or is_menu_open():
		_prompt_panel.visible = false
	else:
		_prompt_panel.visible = true
		var ok: bool = info.get("ok", true)
		_prompt_key.visible = ok
		var missing: bool = not ok and info["kind"] not in ["harvest", "waystone"]
		_prompt_label.text = str(info["text"]) + ("\nRecursos insuficientes" if missing else "")
		_prompt_label.add_theme_color_override("font_color", UiTheme.TEXT if ok else UiTheme.DANGER)
		var hold := maxf(float(_player.get("interaction_hold")), 0.01)
		var progress := float(_player.get("interaction_progress"))
		_prompt_bar.value = progress if info["kind"] in ["harvest", "repair"] else progress / hold


func _set_slot(id: String, remaining: float, total: float, title: String, highlight := false) -> void:
	var slot: Kit.AbilitySlot = _slots[id]
	slot.title = title
	slot.active = highlight
	slot.set_cooldown(remaining, total)


func _update_party() -> void:
	var players: Array[Node] = get_tree().get_nodes_in_group("players")
	players.sort_custom(func(a: Node, b: Node) -> bool:
		return int(a.get("player_slot")) < int(b.get("player_slot"))
	)
	var sig := ""
	# Allies only: your own health is in the frame at the bottom.
	players.assign(players.filter(func(p: Node) -> bool: return not p.is_multiplayer_authority()))
	for p: Node in players:
		sig += "%d:%s:%s:%d:%d:%s|" % [
			int(p.get("player_slot")),
			str(p.get("display_name")),
			str(p.get("class_id")),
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
		var slot := clampi(int(p.get("player_slot")), 0, UiTheme.PARTY_COLORS.size() - 1)
		var card := Kit.hud_frame(UiTheme.SPACE_S)
		card.custom_minimum_size = Vector2(200, 0)
		card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 4)
		card.add_child(vbox)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		vbox.add_child(row)
		var name_label := Kit.label("J%d · %s" % [slot + 1, str(p.get("display_name"))], UiTheme.FONT_SMALL, UiTheme.PARTY_COLORS[slot], true)
		name_label.clip_text = true
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var class_id := str(p.get("class_id"))
		if bool(p.get("downed")):
			row.add_child(Kit.tag("Caído", UiTheme.DANGER))
		else:
			row.add_child(Kit.tag(CLASS_NAMES.get(class_id, class_id), UiTheme.CLASS_COLORS.get(class_id, UiTheme.GOLD)))
		var ratio := clampf(float(p.get("health")) / maxf(float(p.get("max_health")), 1.0), 0.0, 1.0)
		vbox.add_child(Kit.meter(UiTheme.HEALTH_LOW.lerp(UiTheme.HEALTH, smoothstep(0.15, 0.6, ratio)), 8, ratio))
		_party_rows.add_child(card)


func _update_boss() -> void:
	var boss: Node3D
	var nearest := INF
	for enemy: Node3D in get_tree().get_nodes_in_group("enemies"):
		var kind: String = enemy.get("kind")
		if kind not in ["troll", "waystone_sentinel"] or not enemy.call("is_alive"):
			continue
		var distance: float = _player.global_position.distance_to(enemy.global_position) if _player != null else INF
		if (kind == "troll" or distance < 23.0) and (boss == null or distance < nearest):
			nearest = distance
			boss = enemy
	_boss_panel.visible = boss != null
	if boss != null:
		var kind: String = boss.get("kind")
		_boss_name.text = str(GameData.ENEMIES[kind]["name"]).get_slice(" / ", 0)
		_boss_bar.color = UiTheme.WARN if kind == "waystone_sentinel" else UiTheme.BOSS
		var hp := float(boss.get("health"))
		var hp_max := maxf(float(boss.get("max_health")), 1.0)
		_boss_bar.value = hp / hp_max
		_boss_bar.text = "%d / %d" % [int(ceil(hp)), int(hp_max)]


func _update_target_hud() -> void:
	if _target_panel == null or _player == null:
		return
	var locked: Node3D = _player.get("locked_target")
	if not is_instance_valid(locked) or not locked.call("is_alive"):
		_target_panel.visible = false
		return
	var kind: String = str(locked.get("kind"))
	if _boss_panel.visible and kind in ["troll", "waystone_sentinel"]:
		_target_panel.visible = false
		return
	_target_panel.visible = true
	var data: Dictionary = GameData.ENEMIES.get(kind, {})
	_target_name.text = str(data.get("name", kind)).get_slice(" / ", 0)
	var hp := float(locked.get("health"))
	var hp_max := maxf(float(locked.get("max_health")), 1.0)
	_target_bar.value = hp / hp_max
	_target_bar.text = "%d / %d" % [int(ceil(hp)), int(hp_max)]


func _on_event(kind: String, text: String) -> void:
	var parts := text.split(" / ")
	var main := parts[0]
	var sub := parts[1] if parts.size() > 1 else ""
	var color := UiTheme.GOLD
	var hold := 2.6
	match kind:
		"night", "boss":
			color = UiTheme.ESSENCE
			hold = 3.2
		"hearth_out":
			color = UiTheme.DANGER
			hold = 3.2
		"warning":
			color = UiTheme.WARN
		"objective", "built", "craft":
			color = UiTheme.OK
			hold = 1.8
		"dawn", "victory", "levelup":
			color = UiTheme.GOLD.lightened(0.15)
		"campaign":
			color = UiTheme.GOLD.lightened(0.15)
			hold = 5.0
	_banner.text = main
	_banner.add_theme_color_override("font_color", color)
	_banner.add_theme_font_size_override("font_size", UiTheme.FONT_DISPLAY if kind in ["night", "day", "dawn", "boss", "hearth_out", "victory"] else UiTheme.FONT_TITLE - 2)
	_banner_sub.text = sub
	var holder := _banner.get_parent() as Control
	if _banner_tween != null:
		_banner_tween.kill()
	_banner_tween = create_tween()
	_banner_tween.tween_property(holder, "modulate:a", 1.0, 0.25)
	_banner_tween.tween_interval(hold)
	_banner_tween.tween_property(holder, "modulate:a", 0.0, 0.6)
	_objective_cache = ""

extends Control
## Minimal in-game HUD, built from the Ermo UI kit (ui_kit.gd). Always on
## screen: health and abilities, minimap, a small day pill, one current
## objective and the allies' health. Everything else lives in menus:
## the workbench, the backpack (I) and the room menu (Esc / Start), one
## window with tabs for objectives, the group stash and the room.

const Basics = preload("res://scripts/game/basics.gd")
const Pets = preload("res://scripts/game/pets.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const Minimap = preload("res://scripts/ui/minimap.gd")
const CraftMenu = preload("res://scripts/ui/craft_menu.gd")
const LootMenu = preload("res://scripts/ui/loot_menu.gd")
const SmithMenu = preload("res://scripts/ui/smith_menu.gd")
const UpgradeMenu = preload("res://scripts/ui/upgrade_menu.gd")
const ElfShopMenu = preload("res://scripts/ui/elf_shop_menu.gd")
const SettingsPanel = preload("res://scripts/ui/settings_panel.gd")
const QuestBoardMenu = preload("res://scripts/ui/quest_board_menu.gd")
const TalentWindow = preload("res://scripts/ui/talent_window.gd")
const Talents = preload("res://scripts/game/talents.gd")
const Attributes = preload("res://scripts/game/attributes.gd")
const Inventory = preload("res://scripts/ui/inventory_panel.gd")
const WorldMap = preload("res://scripts/ui/world_map.gd")
const FastTravelMenu = preload("res://scripts/ui/fast_travel_menu.gd")
const HeroPortrait = preload("res://scripts/ui/hero_portrait.gd")
const PassiveBadge = preload("res://scripts/ui/passive_badge.gd")
const ChatBox = preload("res://scripts/ui/chat_box.gd")
const ItemIcons = preload("res://scripts/ui/item_icons.gd")
const WoodlandArt = preload("res://scripts/ui/woodland_art.gd")
const ICONS := {
	"attack": preload("res://assets/third_party/tabler/swords.svg"),
	"jump": preload("res://assets/third_party/tabler/arrow-big-up.svg"),
	"dodge": preload("res://assets/third_party/tabler/bolt.svg"),
	"guard": preload("res://assets/third_party/tabler/shield.svg"),
	"interact": preload("res://assets/third_party/tabler/hand-grab.svg"),
	"technique": preload("res://assets/third_party/tabler/sparkles.svg"),
	"heart": preload("res://assets/third_party/tabler/heart.svg"),
	"day": preload("res://assets/third_party/tabler/sun.svg"),
	"night": preload("res://assets/third_party/tabler/moon-stars.svg"),
}
## Ícones dos poderes 1 a 5, na ordem de GameData.CLASS_POWERS.
const POWER_ICONS := {
	"arcanist": [preload("res://assets/third_party/tabler/moon-stars.svg"), preload("res://assets/third_party/tabler/bolt.svg"), preload("res://assets/third_party/tabler/shield.svg"), preload("res://assets/third_party/tabler/sun.svg"), preload("res://assets/third_party/tabler/arrow-big-up.svg")],
	"guardian": [preload("res://assets/third_party/tabler/arrow-big-up.svg"), preload("res://assets/third_party/tabler/sparkles.svg"), preload("res://assets/third_party/tabler/shield.svg"), preload("res://assets/third_party/tabler/swords.svg"), preload("res://assets/third_party/tabler/sun.svg")],
	"ranger": [preload("res://assets/third_party/tabler/leaf.svg"), preload("res://assets/third_party/tabler/bow.svg"), preload("res://assets/third_party/tabler/arrow-big-up.svg"), preload("res://assets/third_party/tabler/hand-grab.svg"), preload("res://assets/third_party/tabler/sun.svg")],
	"druid": [preload("res://assets/third_party/tabler/leaf.svg"), preload("res://assets/third_party/tabler/shield.svg"), preload("res://assets/third_party/tabler/heart.svg"), preload("res://assets/third_party/tabler/sparkles.svg"), preload("res://assets/third_party/tabler/arrow-big-up.svg")],
	"necromancer": [preload("res://assets/third_party/tabler/shield.svg"), preload("res://assets/third_party/tabler/bolt.svg"), preload("res://assets/third_party/tabler/sparkles.svg"), preload("res://assets/third_party/tabler/sun.svg"), preload("res://assets/third_party/tabler/moon-stars.svg")],
}
const CLASS_ICONS := {
	"guardian": preload("res://assets/third_party/tabler/shield.svg"),
	"arcanist": preload("res://assets/third_party/tabler/sparkles.svg"),
	"ranger": preload("res://assets/third_party/tabler/bow.svg"),
	"druid": preload("res://assets/third_party/tabler/leaf.svg"),
	"necromancer": preload("res://assets/third_party/tabler/moon-stars.svg"),
}
const BREATH := Color("#35b8c4")
var _art_cache := {}


## Arte pintada de um poder da classe (assets/ui/skills/<classe>_<id>.png), ou null se não houver.
func _skill_art(class_id: String, id: String) -> Texture2D:
	var key := class_id + "_" + id
	if not _art_cache.has(key):
		var path := "res://assets/ui/skills/%s.png" % key
		_art_cache[key] = load(path) if ResourceLoader.exists(path) else null
	return _art_cache[key]


const CLASS_NAMES := {"guardian": "Guardião", "arcanist": "Arcanista", "ranger": "Patrulheiro", "druid": "Druida", "necromancer": "Necromante"}
const TECHNIQUE_LABELS := {"guardian": "Bastião", "arcanist": "Glacial", "ranger": "Retorno", "druid": "Raízes", "necromancer": "Pacto"}
const PHASE_NAMES := {
	"day": "Dia / Day", "dusk": "Crepúsculo / Dusk", "night": "Noite / Night", "dawn": "Aurora / Dawn",
}
const PHASE_COLORS := {
	"day": UiTheme.WARN, "dusk": UiTheme.DANGER, "night": UiTheme.INFO, "dawn": Color("#d9b39a"),
}
const MENU_TABS := ["Jogo / Game", "Opções / Options", "Objetivos / Goals", "Estoque / Storage", "Grupo / Party"]

var _director: Node
var _player: Node
var _cam_rig: Node
var _passive: PassiveBadge

# Day pill.
var _clock_title: Label
var _clock_icon: TextureRect
var _clock_bar: Kit.Meter
var _clock_hint: Label
var _hearth_bar: Kit.Meter
var _hearth_label: Label
var _hearth_row: Control
# Objective and party (top left).
var _objective_frame: PanelContainer
var _objective_mission: Label
var _objective_distance: Label
var _current_objective: Label
var _objective_cache := ""
var _party_rows: VBoxContainer
var _party_cache := ""
var _party_invite: Label
# Player frame.
var _player_name: Label
var _class_icon: TextureRect
var _race_tag: PanelContainer
var _class_tag: PanelContainer
var _hp_bar: Kit.Meter
var _mana_bar: Kit.Meter
var _breath_bar: Kit.Meter      # só aparece na água ou enquanto o fôlego volta
var _status_label: Label
var _slots := {}
## Consumable belt next to the combat bar: "potion", "aid", "food".
var _belt := {}
var _campfire_hint: Label
var _mount_hint: Control
var _mount_text: Label
var _swap_hint: Control
var _swap_text: Label
var _fly_hints: Array[Control] = []
var _fly_text: Label
var _dock: HBoxContainer
var _portrait: PanelContainer
var _actions: HBoxContainer
var _menus: BoxContainer
var _menus_width := 0.0   # largura das dicas deitadas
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
var _target_hint: Label
var _target_bar: Kit.Meter
var _target_name: Label
var _reticle: Control
const AmmoRing = preload("res://scripts/ui/ammo_ring.gd")
var _ammo_ring: AmmoRing
var _banner: Label
var _banner_sub: Label
var _banner_tween: Tween
var _down_label: Label
var _vignette: ColorRect
# Room / Pause menu (Esc).
var _menu_backdrop: ColorRect
var _pause_art: Control
var _menu: PanelContainer
var _menu_title: Label
var _menu_subtitle: Label
var _menu_tabs: HBoxContainer
var _menu_pages: Array[Control] = []
var _menu_tab := 0
var _pause_fs_button: Button
var _pause_status: Label
var _settings_panel: VBoxContainer
var _objective_title: Label
var _objective_rows: VBoxContainer
var _stash_labels := {}
var _room_rows: VBoxContainer
var _save_button: Button
var _leave_button: Button
var _save_status: Label
var _minimap: Control
var _craft_menu: Control
var _loot_menu: Control
var _smith_menu: Control
var _upgrade_menu: Control
var _elf_shop: Control
var _gold_label: Label
var _journal := preload("res://scripts/ui/quest_journal.gd").new()
var _journal_hint: Label
var _board_menu: Control
var _chest_menu: Control
var _inventory: Control
var _world_map: Control
var _chat := ChatBox.new()
var _emotes := preload("res://scripts/ui/emote_menu.gd").new()
var _key_badges := {}        # ação -> quadradinho da tecla (KeyBadge ou AbilitySlot)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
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
	_chat.may_open = _can_chat
	add_child(_chat)
	add_child(_emotes)
	_build_menu()
	_craft_menu = CraftMenu.new()
	_craft_menu.name = "CraftMenu"
	add_child(_craft_menu)
	_loot_menu = LootMenu.new()
	_loot_menu.name = "LootMenu"
	add_child(_loot_menu)
	_smith_menu = SmithMenu.new()
	_smith_menu.name = "SmithMenu"
	add_child(_smith_menu)
	_upgrade_menu = UpgradeMenu.new()
	_upgrade_menu.name = "UpgradeMenu"
	add_child(_upgrade_menu)
	_elf_shop = ElfShopMenu.new()
	_elf_shop.name = "ElfShopMenu"
	add_child(_elf_shop)
	_chest_menu = preload("res://scripts/ui/chest_menu.gd").new()
	_chest_menu.name = "ChestMenu"
	add_child(_chest_menu)
	_board_menu = QuestBoardMenu.new()
	_board_menu.name = "QuestBoard"
	add_child(_board_menu)
	_inventory = Inventory.new()
	_inventory.name = "Inventory"
	add_child(_inventory)
	_world_map = WorldMap.new()
	add_child(_world_map)
	add_child(FastTravelMenu.new())
	_talents = TalentWindow.new()
	_talents.name = "Talents"
	add_child(_talents)
	_journal.name = "QuestJournal"
	add_child(_journal)
	KeyBinds.changed.connect(_refresh_keys)
	_refresh_keys()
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
		if _world_map.visible:
			_world_map.call("close_map")
		return
	_player = _find_local_player()
	_update_target_hud()
	_update_reticle()
	# Barras, textos e recargas a 30 por segundo: a mira e o alvo, que o olho segue, a cada quadro.
	_panel_wait -= _delta
	if _panel_wait > 0.0 and DisplayServer.get_name() != "headless":
		return
	_panel_wait = maxf(_panel_wait + PANEL_STEP, 0.0)
	_update_clock()
	_gold_label.text = str(int((_director.get("stash") as Dictionary).get("gold", 0)))
	_update_player()
	_update_party()
	_update_boss()
	_objective_wait -= maxf(_delta, PANEL_STEP)
	if _objective_wait <= 0.0:      # mudança de verdade chega pelo sinal state_changed
		_objective_wait = 0.2
		_refresh_objectives()
	_update_followed()
	var talking: bool = _journal.active and not str(_journal.get("_source")).is_empty()
	_dock.visible = not talking
	_menus.visible = not talking
	_chat.visible = not talking
	if is_menu_open():
		_update_menu()


const PANEL_STEP := 1.0 / 30.0
var _panel_wait := 0.0
var _objective_wait := 0.0


## Repetir a mesma cor não sai de graça: o Godot avisa o tema inteiro e refaz o layout da barra.
## Chamado a cada quadro, isso era o maior gasto da interface.
func _tint(label: Control, color: Color) -> void:
	if not label.has_theme_color_override("font_color") or label.get_theme_color("font_color") != color:
		label.add_theme_color_override("font_color", color)


## Quadro da missão seguida: o que fazer, a que distância e quantas outras esperam.
func _update_followed() -> void:
	var info: Dictionary = _journal.followed
	_objective_frame.visible = not info.is_empty()
	if info.is_empty():
		_journal_hint.visible = false
		return
	_objective_mission.text = info["title"]
	_objective_distance.text = _journal.distance_text(info)
	_current_objective.text = info["step"]
	_tint(_current_objective, UiTheme.OK if info["stage"] == 2 else UiTheme.TEXT)
	# Técnica à espera na fogueira: lembrete, não troca a missão.
	var peer: int = _player.call("peer_id") if _player != null else 0
	var lesson := false
	if peer > 0 and _director.get("waystone").call("has_checkpoint"):
		lesson = not _director.get_node("Survival").call("status", peer)["technique"]
	var ready := 0
	for other: Dictionary in _journal.others:
		ready += int(other["stage"] == 2)
	var parts: Array[String] = []
	if lesson:
		parts.append("Técnica nova: aprenda na fogueira (I)")
	if not _journal.others.is_empty():
		var waiting: int = _journal.others.size()
		parts.append("+%d %s" % [waiting, "ativa" if waiting == 1 else "ativas"])
		if ready > 0:
			parts.append("%d %s para entregar" % [ready, "pronta" if ready == 1 else "prontas"])
		parts.append("N troca")
	parts.append("L diário")
	_journal_hint.text = " · ".join(parts)
	_tint(_journal_hint, UiTheme.OK if ready > 0 else UiTheme.TEXT_DIM)
	_journal_hint.visible = true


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
	label.add_theme_color_override("font_outline_color", Color(UiTheme.CHARCOAL, 0.85))
	return label


func _build_vignette() -> void:
	_vignette = ColorRect.new()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.color = Color(0.42, 0.11, 0.05, 0.0)
	add_child(_vignette)


## Small day/night pill under the minimap; the hearth row shows up only when it
## matters (damaged, or dusk and night).
func _build_clock() -> void:
	var panel := Kit.hud_frame(UiTheme.SPACE_S)
	add_child(panel)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -211
	panel.offset_right = -27
	panel.offset_top = 230
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiTheme.SPACE_XS)
	panel.add_child(box)
	var headline := HBoxContainer.new()
	headline.alignment = BoxContainer.ALIGNMENT_CENTER
	headline.add_theme_constant_override("separation", 6)
	box.add_child(headline)
	_clock_icon = _icon(ICONS["day"], 18, UiTheme.WARN)
	headline.add_child(_clock_icon)
	_clock_title = Kit.figure("Dia 1", UiTheme.FONT_BODY, UiTheme.TEXT)
	headline.add_child(_clock_title)
	_clock_bar = Kit.meter(UiTheme.WARN, 3)
	_clock_bar.ticks = 0
	box.add_child(_clock_bar)
	_clock_hint = Kit.label("", UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM)
	_clock_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_clock_hint)
	var hearth_row := HBoxContainer.new()
	hearth_row.add_theme_constant_override("separation", 6)
	box.add_child(hearth_row)
	_hearth_row = hearth_row
	_hearth_label = Kit.eyebrow("Fogo", UiTheme.WARN)
	hearth_row.add_child(_hearth_label)
	_hearth_bar = Kit.meter(UiTheme.WARN, 6)
	hearth_row.add_child(_hearth_bar)
	var purse := HBoxContainer.new()
	purse.alignment = BoxContainer.ALIGNMENT_CENTER
	purse.add_theme_constant_override("separation", 4)
	box.add_child(purse)
	purse.add_child(Kit.resource_mark("gold", 12.0))
	_gold_label = Kit.figure("0", UiTheme.FONT_SMALL, UiTheme.TEXT)
	purse.add_child(_gold_label)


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
	var objective_row := HBoxContainer.new()
	objective_row.add_theme_constant_override("separation", UiTheme.SPACE_S)
	_objective_frame.add_child(objective_row)
	var banner_icon := TextureRect.new()
	banner_icon.texture = WoodlandArt.QUEST_BANNER
	banner_icon.custom_minimum_size = Vector2(24, 36)
	banner_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	banner_icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	banner_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objective_row.add_child(banner_icon)
	var objective_stack := VBoxContainer.new()
	objective_stack.add_theme_constant_override("separation", 2)
	objective_row.add_child(objective_stack)
	objective_stack.add_child(Kit.eyebrow("Missão ativa / Active quest", UiTheme.PARCHMENT, UiTheme.FONT_CAPTION - 2))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiTheme.SPACE_S)
	objective_stack.add_child(row)
	_objective_mission = Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT, true)
	_objective_mission.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective_mission.custom_minimum_size.x = 220
	_objective_mission.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_objective_mission)
	_objective_distance = Kit.figure("", UiTheme.FONT_SMALL, UiTheme.WARN)
	_objective_distance.custom_minimum_size.x = 48
	_objective_distance.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_objective_distance)
	_current_objective = Kit.label("", UiTheme.FONT_SMALL)
	_current_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_stack.add_child(_current_objective)
	_objective_frame.visible = false
	_journal_hint = _outlined(Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM))
	_journal_hint.custom_minimum_size.x = 360
	_journal_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_journal_hint.max_lines_visible = 3
	column.add_child(_journal_hint)
	_party_invite = _outlined(Kit.label("", UiTheme.FONT_BODY, UiTheme.WARN))
	_party_invite.custom_minimum_size.x = 330
	_party_invite.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_party_invite.visible = false
	column.add_child(_party_invite)
	_party_rows = VBoxContainer.new()
	_party_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_party_rows.add_theme_constant_override("separation", UiTheme.SPACE_XS + 2)
	column.add_child(_party_rows)


func _build_minimap() -> void:
	_minimap = Minimap.new()
	add_child(_minimap)
	_minimap.anchor_left = 1.0
	_minimap.anchor_right = 1.0
	_minimap.offset_left = -222
	_minimap.offset_right = -16
	_minimap.offset_top = 10
	_minimap.offset_bottom = 216


## One block at the bottom center, where the eyes already are: a thin vitals
## plate (name, level, health ruler, XP) sitting on the combat bar and
## the belt, so health and cooldowns are read together. Menus live in the
## bottom-right corner. Things that never have a state (jump, interact) are not
## on the bar: interact shows up as a prompt when there is something to do.
func _build_player_frame() -> void:
	# Uma faixa só, como nos RPGs de referência: retrato | nome e vida | habilidades.
	var dock := HBoxContainer.new()
	dock.name = "Dock"
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.add_theme_constant_override("separation", UiTheme.SPACE_S)
	dock.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(dock)
	_dock = dock
	_portrait = HeroPortrait.new()
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_END
	dock.add_child(_portrait)
	_passive = PassiveBadge.new()
	_passive.size_flags_vertical = Control.SIZE_SHRINK_END
	dock.add_child(_passive)
	var panel := Kit.hud_frame(UiTheme.SPACE_S)
	panel.add_theme_stylebox_override("panel", WoodlandArt.frame(WoodlandArt.VITALS_FRAME, 9, 10))
	panel.custom_minimum_size.x = 225
	panel.size_flags_vertical = Control.SIZE_SHRINK_END
	dock.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 5)
	box.add_child(header)
	_class_icon = _icon(WoodlandArt.class_crest("guardian"), 18, Color.WHITE)
	header.add_child(_class_icon)
	_player_name = Kit.label("", UiTheme.FONT_SMALL + 1, UiTheme.TEXT, true)
	_player_name.clip_text = true
	_player_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_player_name)
	_race_tag = Kit.tag("", UiTheme.TEXT_DIM)
	_race_tag.visible = false
	header.add_child(_race_tag)
	_class_tag = Kit.tag("", UiTheme.ACCENT)
	_class_tag.visible = false
	header.add_child(_class_tag)
	_level_tag = Kit.tag("Nv 1", UiTheme.ACCENT)
	header.add_child(_level_tag)
	_hp_bar = Kit.meter(UiTheme.HEALTH, 16, 1.0)
	_hp_bar.ticks = 10
	box.add_child(_hp_bar)
	_mana_bar = Kit.meter(Color("#3b82f6"), 8, 1.0)
	_mana_bar.ticks = 0
	_mana_bar.tooltip_text = "Mana"
	box.add_child(_mana_bar)
	_breath_bar = Kit.meter(BREATH, 15, 1.0)
	_breath_bar.name = "Breath"
	_breath_bar.ticks = 0
	_breath_bar.visible = false
	box.add_child(_breath_bar)
	_xp_bar = Kit.meter(UiTheme.PROGRESS, 13, 0.0)
	_xp_bar.ticks = 0
	_xp_bar.tooltip_text = "Experiência / Experience"
	box.add_child(_xp_bar)
	_status_label = Kit.label("", UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM)
	_status_label.visible = false
	box.add_child(_status_label)

	# Combat bar, then the belt after a hairline gap.
	var actions := HBoxContainer.new()
	_actions = actions
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.size_flags_vertical = Control.SIZE_SHRINK_END
	actions.add_theme_constant_override("separation", 2)
	dock.add_child(actions)
	for entry: Array in [["attack", "Esq.", "Atacar"], ["jump", "Espaço", "Pular"], ["dodge", "Shift", "Esquiva"], ["guard", "Dir.", "Bloquear"], ["special", "Q", "Especial"], ["technique", "T", "Técnica"], ["interact", "E", "Interagir"]]:
		var icon: Texture2D = CLASS_ICONS["guardian"] if entry[0] == "special" else ICONS[entry[0]]
		var slot := Kit.ability_slot(icon, entry[1], entry[2], UiTheme.TEXT)
		slot.name = "Slot_" + str(entry[0])
		slot.set_edge(42.0)
		actions.add_child(slot)
		_slots[entry[0]] = slot
	(_slots["attack"] as Kit.AbilitySlot).show_seconds = false
	actions.move_child(_slots["guard"], 1)      # os dois botões do mouse, lado a lado
	# Stateless verbs stay bound but off the bar (see the prompt and the menus).
	for id: String in ["jump", "interact"]:
		(_slots[id] as Control).visible = false
	_technique_slot = _slots["technique"]
	_technique_slot.hide()
	# Poderes 1 a 5 da classe, logo depois da técnica (ícone e nome vêm em _update).
	for i in 5:
		var id := "power%d" % (i + 1)
		var slot := Kit.ability_slot(POWER_ICONS["arcanist"][i], str(i + 1), "", UiTheme.TEXT)
		slot.name = "Slot_" + id
		slot.set_edge(42.0)
		slot.visible = false
		actions.add_child(slot)
		_slots[id] = slot
	actions.move_child(_slots["interact"], -1)
	var gap := VSeparator.new()
	gap.custom_minimum_size = Vector2(UiTheme.SPACE_M, 0)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.add_child(gap)
	for entry: Array in [["potion", "R", "Vida", Kit.line_icon("flask")], ["mana_potion", "F", "Mana", Kit.line_icon("flask")], ["aid", "Z", "Curativo", Kit.line_icon("bandage")]]:
		var slot := Kit.ability_slot(entry[3], entry[1], entry[2], UiTheme.TEXT_DIM)
		slot.name = "Belt_" + str(entry[0])
		slot.set_edge(36.0)
		slot.size_flags_vertical = Control.SIZE_SHRINK_END
		slot.count = 0
		actions.add_child(slot)
		slot.art = ItemIcons.texture_for("health_potion" if entry[0] == "potion" else ("mana_potion" if entry[0] == "mana_potion" else "bandage"))
		_belt[entry[0]] = slot
	_dock = dock
	dock.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	dock.grow_horizontal = Control.GROW_DIRECTION_BOTH
	dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dock.offset_top -= 10
	dock.offset_bottom -= 10

	# Menus, bottom right: where to go, not what to press in a fight.
	var menus := BoxContainer.new()
	_menus = menus
	menus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menus.add_theme_constant_override("separation", UiTheme.SPACE_M)
	add_child(menus)
	for entry: Array in [["M", "Mapa"], ["I", "Mochila"], ["P", "Poderes"], ["B", "Fogueira"], ["O", "Dançar"], ["U", "Conversa"], ["Y", "Grupo"], ["G", "Montar"], ["H", "Alternar"], ["Espaço", "Voar"], ["Ctrl", "Descer"], ["Esc", "Menu"]]:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 5)
		var badge := Kit.key_badge(entry[0])
		item.add_child(badge)
		var bound: String = {"M": "map", "I": "inventory", "P": "talents", "B": "campfire", "O": "emote", "U": "chat", "Y": "party", "G": "mount",
				"H": "swap_style", "Espaço": "jump", "Ctrl": "walk"}.get(entry[0], "")
		if not bound.is_empty():
			_key_badges[bound] = badge
		var text := Kit.eyebrow(entry[1], UiTheme.TEXT_DIM)
		item.add_child(text)
		menus.add_child(item)
		if entry[0] == "P":
			_points_label = text
		elif entry[0] == "B":
			_campfire_hint = text
		elif entry[0] == "Y":
			item.visible = NetworkManager.online
		elif entry[0] == "G":
			_mount_hint = item
			_mount_text = text
			item.visible = false      # só para quem já tem um bicho
		elif entry[0] == "H":
			_swap_hint = item
			_swap_text = text
			item.visible = false      # só para quem já tem dois jeitos de lutar
		elif entry[0] in ["Espaço", "Ctrl"]:      # só em cima de quem voa
			_fly_hints.append(item)
			item.visible = false
			if entry[0] == "Espaço":
				_fly_text = text
	menus.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE)
	menus.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	menus.grow_vertical = Control.GROW_DIRECTION_BEGIN
	menus.offset_left -= 18
	menus.offset_right -= 18
	menus.offset_top -= 88      # acima da faixa de baixo (retrato, vida, habilidades)
	menus.offset_bottom -= 88


## Contextual action ("E  Cortar árvore"): a compact plate that fits its text,
## floating just above the combat bar, with a hold bar along its bottom edge.
func _build_prompt() -> void:
	_prompt_panel = Kit.hud_frame(UiTheme.SPACE_S)
	add_child(_prompt_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	_prompt_panel.add_child(box)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", UiTheme.SPACE_S)
	box.add_child(row)
	_prompt_key = Kit.key_badge("E")
	_key_badges["interact"] = _prompt_key
	row.add_child(_prompt_key)
	_prompt_label = Kit.label("", UiTheme.FONT_BODY)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(_prompt_label)
	_prompt_bar = Kit.meter(UiTheme.PROGRESS, 2, 0.0)
	_prompt_bar.ticks = 0
	box.add_child(_prompt_bar)
	_prompt_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	_prompt_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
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
	var boss_row := HBoxContainer.new()
	boss_row.alignment = BoxContainer.ALIGNMENT_CENTER
	boss_row.add_theme_constant_override("separation", UiTheme.SPACE_S)
	box.add_child(boss_row)
	boss_row.add_child(_icon(Kit.line_icon("skull"), 18, UiTheme.BOSS))
	_boss_name = Kit.label("", UiTheme.FONT_HEADING, UiTheme.TEXT, true)
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_row.add_child(_boss_name)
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
	_key_badges["cycle_target"] = Kit.key_badge("Tab")
	trow.add_child(_key_badges["cycle_target"])
	_target_name = Kit.label("Alvo", UiTheme.FONT_BODY, UiTheme.TEXT, true)
	_target_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trow.add_child(_target_name)
	_target_bar = Kit.meter(UiTheme.DANGER, 10)
	tbox.add_child(_target_bar)
	_target_hint = Kit.label("Q: estourar as marcas / Q: burst the marks", UiTheme.FONT_BODY, Color("#ffdb52"), true)
	_target_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_target_hint.visible = false
	tbox.add_child(_target_hint)
	_target_panel.visible = false


func _build_reticle() -> void:
	# The aiming cursor: a bold broken ring with ticks and a dot, outlined in
	# dark so it reads on grass, sand, water, snow and at night.
	_reticle = Control.new()
	_reticle.name = "AimReticle"
	_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reticle.size = Vector2(RETICLE_SIZE, RETICLE_SIZE)
	_reticle.draw.connect(_draw_reticle)
	_reticle.visible = false
	add_child(_reticle)


const RETICLE_SIZE := 30.0


func _draw_reticle() -> void:
	var c := _reticle.size * 0.5
	var unit := _reticle.size.x / RETICLE_SIZE
	var shadow := Color(0.03, 0.03, 0.02, 0.85)
	var ink := Color(1.0, 1.0, 1.0, 1.0)
	# Four thick arcs with gaps at the cardinal axes.
	var r := 8.5 * unit
	var gap := 0.3
	for q in 4:
		var a0 := float(q) * PI * 0.5 + PI * 0.25 - (PI * 0.25 - gap)
		var a1 := float(q) * PI * 0.5 + PI * 0.25 + (PI * 0.25 - gap)
		_reticle.draw_arc(c, r, a0, a1, 12, shadow, 4.2 * unit, true)
		_reticle.draw_arc(c, r, a0, a1, 12, ink, 2.0 * unit, true)
	# Short ticks in the gaps, pointing at the centre.
	for q in 4:
		var dir := Vector2.from_angle(float(q) * PI * 0.5)
		var from := c + dir * (r + 4.0 * unit)
		var to := c + dir * (r - 3.0 * unit)
		_reticle.draw_line(from, to, shadow, 3.6 * unit, true)
		_reticle.draw_line(from, to, ink, 1.8 * unit, true)
	# Centre dot.
	_reticle.draw_circle(c, 2.6 * unit, shadow, true, -1.0, true)
	_reticle.draw_circle(c, 1.5 * unit, ink, true, -1.0, true)


func _update_reticle() -> void:
	if _reticle == null:
		return
	if _cam_rig == null or not is_instance_valid(_cam_rig):
		_cam_rig = get_tree().get_first_node_in_group("game_camera")
	var rig := _cam_rig
	var cam := get_viewport().get_camera_3d()
	# The game hides the system cursor and the reticle IS the cursor — it goes
	# anywhere on the screen and the hero aims at what is under it.
	var aiming: bool = rig != null and rig.has_method("is_topdown_aiming") and bool(rig.call("is_topdown_aiming"))
	# Gamepad right stick: the reticle circles the hero where the stick points.
	var pad_aim: Vector3 = _player.call("_pad_aim_offset") if _player != null and _player.has_method("_pad_aim_offset") else Vector3.ZERO
	var locked: Node3D = _player.get("locked_target") if _player != null else null
	var has_lock: bool = is_instance_valid(locked) and bool(locked.call("is_alive"))
	_update_ammo_ring(rig, cam, aiming, pad_aim, locked if has_lock else null)
	_reticle.visible = pad_aim != Vector3.ZERO or (has_lock and not aiming and _player != null and not bool(_player.get("mouse_look")))
	if not _reticle.visible:
		return
	var screen_point := get_viewport().get_visible_rect().size * 0.5
	if aiming and pad_aim == Vector3.ZERO:
		screen_point = get_viewport().get_mouse_position()
	elif pad_aim != Vector3.ZERO and cam != null and _player is Node3D:
		var aim_at: Vector3 = _player.call("aim_point")
		if aim_at.is_finite() and not cam.is_position_behind(aim_at):
			screen_point = cam.unproject_position(aim_at)
	elif has_lock and cam != null:
		# Without a mouse cursor to follow, the reticle marks the locked enemy.
		var lock_at := locked.global_position + Vector3(0, 0.6, 0)
		if not cam.is_position_behind(lock_at):
			screen_point = cam.unproject_position(lock_at)
	var side := roundf(clampf(get_viewport().get_visible_rect().size.y / 768.0, 1.0, 1.3) * RETICLE_SIZE)
	if not is_equal_approx(_reticle.size.x, side):
		_reticle.size = Vector2(side, side)
		_reticle.queue_redraw()
	_reticle.position = screen_point - _reticle.size * 0.5
	# Enemy under the cursor or locked: red; otherwise warm bone, fully opaque.
	var on_enemy := has_lock
	if not on_enemy and aiming and _player != null and _player.has_method("cursor_hit"):
		var hit: Dictionary = _player.call("cursor_hit")
		on_enemy = not hit.is_empty() and hit.get("enemy") != null
	_reticle.modulate = UiTheme.DANGER.lightened(0.2) if on_enemy else UiTheme.BONE.lightened(0.25)


## Munição do Patrulheiro de armas duplas em volta da mira.
func _update_ammo_ring(rig: Node, cam: Camera3D, aiming: bool, pad_aim: Vector3, locked: Node3D) -> void:
	var on: bool = _player != null and str(_player.get("style")) == "guns" and not bool(_player.get("downed")) \
			and not bool(_player.get("inventory_open")) and int(_player.get("ammo_max")) > 0
	var spot := Vector3.INF
	if on and not aiming or pad_aim != Vector3.ZERO:
		spot = _player.call("aim_point") if pad_aim != Vector3.ZERO and on else (locked.global_position + Vector3(0, 0.6, 0) if locked != null else Vector3.INF)
		on = on and cam != null and spot.is_finite() and not cam.is_position_behind(spot)
	if not on:
		if _ammo_ring != null:
			_ammo_ring.visible = false
		return
	if _ammo_ring == null:
		_ammo_ring = AmmoRing.new()
		add_child(_ammo_ring)
	var at := cam.unproject_position(spot) if spot.is_finite() else get_viewport().get_mouse_position()
	_ammo_ring.follow(_player, at, clampf(get_viewport().get_visible_rect().size.y / 768.0, 1.0, 1.3), get_process_delta_time())


func _build_banner() -> void:
	var holder := VBoxContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	holder.anchor_left = 0.0
	holder.anchor_right = 1.0
	holder.anchor_top = 0.3
	holder.anchor_bottom = 0.3
	_banner = _outlined(Kit.label("", UiTheme.FONT_DISPLAY, UiTheme.TEXT, true))
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	holder.add_child(_banner)
	_banner_sub = _outlined(Kit.figure("", UiTheme.FONT_BODY, UiTheme.TEXT_DIM), 6)
	_banner_sub.uppercase = true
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


# --- RPG Pause & Settings menu (Esc / Start) ---------------------------------------

func _build_menu() -> void:
	_menu_backdrop = ColorRect.new()
	_menu_backdrop.name = "PauseBackdrop"
	_menu_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_backdrop.color = Color(0.02, 0.03, 0.03, 0.62)
	_menu_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_menu_backdrop.visible = false
	add_child(_menu_backdrop)

	var win: Dictionary = Kit.window("Jogo Pausado / Game Paused", "")
	_menu = win["root"]
	_menu.name = "PauseMenu"
	_menu.custom_minimum_size = Vector2(760, 0)
	add_child(_menu)
	_menu.anchor_left = 0.5
	_menu.anchor_right = 0.5
	_menu.anchor_top = 0.5
	_menu.anchor_bottom = 0.5
	_menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_menu.grow_vertical = Control.GROW_DIRECTION_BOTH
	_menu_title = win["title"]
	var body: VBoxContainer = win["body"]
	_menu.add_theme_stylebox_override("panel", preload("res://scripts/ui/front_style.gd").sanctuary_panel(24))
	var head := _menu_title.get_parent() as HBoxContainer
	head.add_child(_spacer())
	_menu_subtitle = Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	_menu_subtitle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_menu_subtitle)
	_menu_subtitle.visible = false
	var close := Kit.button("×", "secondary")
	close.tooltip_text = "Fechar / Close"
	close.pressed.connect(func() -> void: set_menu_open(false))
	head.add_child(close)
	_menu_tabs = Kit.tabs(MENU_TABS, 0)
	body.add_child(_menu_tabs)
	for i in _menu_tabs.get_child_count():
		(_menu_tabs.get_child(i) as Button).pressed.connect(_select_menu_tab.bind(i))

	# 0: Jogo (ações principais de pause RPG)
	var game_page := VBoxContainer.new()
	game_page.name = "GamePage"
	game_page.add_theme_constant_override("separation", UiTheme.SPACE_S)
	body.add_child(game_page)

	var resume_btn := Kit.button("Continuar / Resume", "primary")
	resume_btn.name = "ResumeGameButton"
	resume_btn.custom_minimum_size.y = 46
	resume_btn.pressed.connect(func() -> void: set_menu_open(false))
	game_page.add_child(resume_btn)

	var quick_row := HBoxContainer.new()
	quick_row.add_theme_constant_override("separation", UiTheme.SPACE_S)
	game_page.add_child(quick_row)
	var save_all_btn := Kit.button("Salvar progresso / Save progress", "secondary")
	save_all_btn.name = "PauseSaveButton"
	save_all_btn.custom_minimum_size.y = 40
	save_all_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_all_btn.pressed.connect(_on_save_all_pressed)
	quick_row.add_child(save_all_btn)
	_pause_fs_button = Kit.button("Tela Cheia (F11) / Fullscreen (F11)", "secondary")
	_pause_fs_button.name = "PauseFullscreenButton"
	_pause_fs_button.custom_minimum_size.y = 40
	_pause_fs_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_fs_button.pressed.connect(func() -> void:
		RenderQuality.toggle_fullscreen()
		_sync_pause_fs_button())
	quick_row.add_child(_pause_fs_button)

	var settings_jump := Kit.button("Opções / Options", "secondary")
	settings_jump.name = "PauseSettingsShortcut"
	settings_jump.custom_minimum_size.y = 40
	settings_jump.pressed.connect(func() -> void: _select_menu_tab(1))
	game_page.add_child(settings_jump)
	var journal := Kit.button("Diário de missões [L] / Quest journal [L]", "secondary")
	journal.custom_minimum_size.y = 40
	journal.pressed.connect(_open_journal)
	game_page.add_child(journal)

	game_page.add_child(Kit.Rule.new())

	var exit_row := HBoxContainer.new()
	exit_row.add_theme_constant_override("separation", UiTheme.SPACE_S)
	game_page.add_child(exit_row)
	var lobby_btn := Kit.button("Voltar ao lobby / Character lobby", "secondary")
	lobby_btn.name = "ReturnLobbyButton"
	lobby_btn.custom_minimum_size.y = 40
	lobby_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lobby_btn.pressed.connect(_on_leave_pressed)
	exit_row.add_child(lobby_btn)
	var quit_btn := Kit.button("Sair do Jogo / Quit to Desktop", "danger")
	quit_btn.name = "QuitDesktopButton"
	quit_btn.custom_minimum_size.y = 40
	quit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quit_btn.pressed.connect(_on_quit_desktop_pressed)
	exit_row.add_child(quit_btn)

	_pause_status = Kit.label("", UiTheme.FONT_SMALL, UiTheme.OK)
	_pause_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	game_page.add_child(_pause_status)
	_menu_pages.append(game_page)

	# 1: Configurações (Vídeo, Áudio, Idioma, Controles)
	_settings_panel = SettingsPanel.new()
	_settings_panel.name = "SettingsPanel"
	body.add_child(_settings_panel)
	_menu_pages.append(_settings_panel)

	# 2: Objetivos
	var goals := VBoxContainer.new()
	goals.add_theme_constant_override("separation", 5)
	body.add_child(goals)
	_objective_title = Kit.label("", UiTheme.FONT_BODY, UiTheme.ACCENT, true)
	_objective_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	goals.add_child(_objective_title)
	_objective_rows = VBoxContainer.new()
	_objective_rows.add_theme_constant_override("separation", 5)
	goals.add_child(_objective_rows)
	_menu_pages.append(goals)

	# 3: Estoque
	var stash_page := VBoxContainer.new()
	stash_page.add_theme_constant_override("separation", UiTheme.SPACE_S)
	body.add_child(stash_page)
	stash_page.add_child(Kit.label("Estoque do grupo: cabem 120 de cada recurso.", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM))
	var stash_scroll := ScrollContainer.new()
	stash_scroll.custom_minimum_size = Vector2(0, 310)
	stash_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stash_page.add_child(stash_scroll)
	var stash := GridContainer.new()
	stash.columns = 3
	stash.add_theme_constant_override("h_separation", UiTheme.SPACE_XL)
	stash.add_theme_constant_override("v_separation", UiTheme.SPACE_S)
	stash_scroll.add_child(stash)
	for key: String in GameData.RESOURCES:
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 6)
		chip.add_child(Kit.resource_mark(key, 12.0))
		var label := Kit.label("", UiTheme.FONT_SMALL)
		chip.add_child(label)
		stash.add_child(chip)
		_stash_labels[key] = label
	_menu_pages.append(stash_page)

	# 4: Grupo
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
	var save_char := Kit.button("Salvar personagem", "secondary")
	save_char.name = "SaveCharacterButton"
	save_char.pressed.connect(_on_save_character_pressed)
	actions.add_child(save_char)
	_leave_button = Kit.button("Voltar ao Lobby", "danger")
	_leave_button.pressed.connect(_on_leave_pressed)
	actions.add_child(_leave_button)
	_save_status = Kit.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	_save_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	room.add_child(_save_status)
	_menu_pages.append(room)

	var hint := Kit.eyebrow("Esc continuar · ←/→ trocar aba · F11 tela cheia")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(hint)
	_select_menu_tab(0)
	_menu.visible = false


func _build_pause_art() -> void:
	_pause_art = Control.new()
	_pause_art.name = "WoodlandPauseArt"
	_pause_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_art.visible = false
	add_child(_pause_art)
	var board := WoodlandArt.plate("pause")
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.set_anchors_preset(Control.PRESET_CENTER)
	board.position = Vector2(-480, -270)
	board.size = Vector2(960, 540)
	_pause_art.add_child(board)
	var hit_layer := Control.new()
	hit_layer.name = "PauseArtHitLayer"
	hit_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hit_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_art.add_child(hit_layer)
	var diary := Kit.button("Diário de missões  [L] / Journal", "secondary")
	diary.set_anchors_preset(Control.PRESET_CENTER)
	diary.position = Vector2(153, -26)
	diary.size = Vector2(292, 46)
	diary.pressed.connect(_open_journal)
	hit_layer.add_child(diary)
	hit_layer.add_child(WoodlandArt.hit_button("PauseArtResume", Rect2(-135, -99, 270, 50), func() -> void: set_menu_open(false)))
	hit_layer.add_child(WoodlandArt.hit_button("PauseArtOptions", Rect2(-135, -29, 270, 50), func() -> void:
		_pause_art.visible = false
		_menu.modulate.a = 1.0
		_menu.mouse_filter = Control.MOUSE_FILTER_STOP
		_select_menu_tab(1)))
	hit_layer.add_child(WoodlandArt.hit_button("PauseArtSave", Rect2(-135, 42, 270, 50), _on_save_all_pressed))
	hit_layer.add_child(WoodlandArt.hit_button("PauseArtLobby", Rect2(-135, 113, 270, 50), _on_leave_pressed))
	hit_layer.add_child(WoodlandArt.hit_button("PauseArtQuit", Rect2(-135, 185, 270, 50), _on_quit_desktop_pressed))


func _select_menu_tab(index: int) -> void:
	_menu_tab = posmod(index, _menu_pages.size())
	Kit.select_tab(_menu_tabs, _menu_tab)
	for i in _menu_pages.size():
		_menu_pages[i].visible = i == _menu_tab
	if _menu_tab == 1 and _settings_panel != null:
		_settings_panel.call("refresh")


func _sync_pause_fs_button() -> void:
	if _pause_fs_button == null:
		return
	_pause_fs_button.text = "Sair da Tela Cheia (F11) / Exit Fullscreen (F11)" if RenderQuality.is_fullscreen() \
			else "Tela Cheia (F11) / Fullscreen (F11)"


func _on_save_all_pressed() -> void:
	if _director == null:
		return
	_director.rpc_id(1, "request_save_character")
	if multiplayer.is_server():
		var result: Error = _director.call("save_world")
		_pause_status.text = "Progresso salvo (mundo e personagem)! / Progress saved!" if result == OK \
				else "Personagem salvo! (Falha no mundo: %d)" % result
	else:
		_pause_status.text = "Personagem salvo! / Character saved!"


func _on_quit_desktop_pressed() -> void:
	if _director != null:
		_director.rpc_id(1, "request_save_character")
		if multiplayer.is_server():
			_director.call("save_world")
	set_menu_open(false)
	get_tree().quit()


func _on_save_pressed() -> void:
	if _director != null:
		var result: Error = _director.call("save_world")
		_save_status.text = "Mundo salvo / World saved" if result == OK else "Falha ao salvar / Save failed (%d)" % result


func _on_save_character_pressed() -> void:
	if _director != null:
		_director.rpc_id(1, "request_save_character")
		_save_status.text = "Personagem salvo! / Character saved!"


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
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and _menu.visible != open:
		sm.call("play_ui", "ui_book" if open else "ui_back")
	_menu.visible = open
	if _menu_backdrop != null:
		_menu_backdrop.visible = open
	if _pause_art != null:
		_pause_art.visible = open
		_menu.modulate.a = 0.0 if open else 1.0
		_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE if open else Control.MOUSE_FILTER_STOP
	var solo := get_tree().get_nodes_in_group("players").size() <= 1 and not NetworkManager.mmo   # o mundo online não para
	get_tree().paused = open and solo
	_save_button.visible = open and multiplayer.is_server()
	if open:
		_sync_pause_fs_button()
		if _settings_panel != null:
			_settings_panel.call("refresh")
		_menu_title.text = "Jogo Pausado / Game Paused" if solo else "Menu do Jogo / Game Menu"
		if _save_status.text.is_empty() and multiplayer.is_server():
			_save_status.text = "O mundo também se salva sozinho ao amanhecer e quando alguém sai."
		_select_menu_tab(0)
		_update_menu()
	else:
		_save_status.text = ""
		if _pause_status != null:
			_pause_status.text = ""
	var room := get_tree().current_scene.find_child("MultiplayerHud", true, false) if get_tree().current_scene != null else null
	if room != null and room.has_method("set_room_panel_visible"):
		room.call("set_room_panel_visible", false)


func _update_menu() -> void:
	if _director == null:
		return
	var count := get_tree().get_nodes_in_group("players").size()
	_menu_subtitle.text = "%s · porta %d · %d/4" % ["Host" if multiplayer.is_server() else "Convidado", int(NetworkManager.current_port), count]
	if NetworkManager.mmo:
		_menu_subtitle.text = "%d no mundo / %d online" % [NetworkManager.players.size(), NetworkManager.players.size()]
	var stash: Dictionary = _director.get("stash")
	var cap := int(_director.call("stash_cap"))
	for resource: String in _stash_labels:
		var limit := "" if resource in ["essence", "gold"] else "/%d" % cap
		var amount := int(stash.get(resource, 0))
		var label: Label = _stash_labels[resource]
		label.text = "%s %d%s" % [Kit.resource_name(resource), amount, limit]
		label.add_theme_color_override("font_color", UiTheme.WARN if not resource in ["essence", "gold"] and amount >= cap else UiTheme.TEXT)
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
		row.add_child(Kit.tag(CLASS_NAMES.get(class_id, class_id), UiTheme.CLASS_COLORS.get(class_id, UiTheme.ACCENT)))
		_room_rows.add_child(row)


func _open_journal() -> void:
	if is_menu_open():
		set_menu_open(false)
	_journal.open_for(_player)


## Letras da barra, do cinto e dos atalhos, conforme as teclas do jogador.
func _refresh_keys() -> void:
	for action: String in _key_badges:
		_key_badges[action].set("key", KeyBinds.label(action))
	for id: String in _slots:
		(_slots[id] as Kit.AbilitySlot).key = KeyBinds.label(id.replace("power", "power_"))
	for id: String in _belt:
		(_belt[id] as Kit.AbilitySlot).key = KeyBinds.label(id)


## Enter só abre a conversa quando nenhuma outra tela está aberta.
func _can_chat() -> bool:
	return visible and is_instance_valid(_player) and not _player.get("building") and not _player.get("inventory_open") \
			and not is_menu_open() and not _world_map.visible and not _talents.visible and not _inventory.visible and not _journal.active \
			and not [_craft_menu, _loot_menu, _smith_menu, _upgrade_menu, _elf_shop, _board_menu, _chest_menu].any(func(m: Control) -> bool: return bool(m.get("active")))


func _input(event: InputEvent) -> void:
	if _chat.typing or _emotes.active:
		return
	if modulate.a < 0.5:      # o Modo Criador está aberto por cima
		return
	if KeyBinds.hit(event, "emote") and _can_chat() and _player.call("is_alive") and not _player.call("_is_ui_text_focused"):
		_emotes.open_for(_player)
		get_viewport().set_input_as_handled()
		return
	var diary_key: bool = KeyBinds.hit(event, "journal")
	if _journal.active:
		if diary_key or event.is_action_pressed("ui_cancel"):
			_journal.close()
			get_viewport().set_input_as_handled()
		return
	if diary_key and visible and is_instance_valid(_player) and not _player.get("building") and not _player.get("inventory_open") and not _world_map.visible and not _talents.visible and not _player.call("_is_ui_text_focused"):
		_open_journal()
		get_viewport().set_input_as_handled()
		return
	var next_key: bool = KeyBinds.hit(event, "next_quest")
	var party_key: bool = KeyBinds.hit(event, "party")
	if party_key and NetworkManager.mmo and visible and is_instance_valid(_player) and not is_menu_open() and not _world_map.visible and not _talents.visible and not _inventory.visible and not _player.call("_is_ui_text_focused"):
		_director.get("party").call("press")
		get_viewport().set_input_as_handled()
		return
	if next_key and visible and is_instance_valid(_player) and not _player.get("building") and not _player.get("inventory_open") and not is_menu_open() and not _world_map.visible and not _talents.visible and not _player.call("_is_ui_text_focused"):
		_journal.follow_next()
		get_viewport().set_input_as_handled()
		return
	if visible and event.is_action_pressed("talents") and not is_menu_open() and not _talents.visible and not _inventory.visible 			and not bool(_craft_menu.get("active")) and not bool(_loot_menu.get("active")) and not bool(_smith_menu.get("active")) and not bool(_upgrade_menu.get("active")) and not bool(_elf_shop.get("active")) and not bool(_board_menu.get("active")) and not bool(_chest_menu.get("active")):
		if is_instance_valid(_player) and _player.call("is_alive"):
			_talents.call("open_for", _player, _director)
			get_viewport().set_input_as_handled()
		return
	if visible and event.is_action_pressed("map") and not _world_map.visible and not is_menu_open() and not _talents.visible and not _inventory.visible \
			and not bool(_craft_menu.get("active")) and not bool(_loot_menu.get("active")) and not bool(_smith_menu.get("active")) and not bool(_upgrade_menu.get("active")) and not bool(_elf_shop.get("active")) and not bool(_board_menu.get("active")) and not bool(_chest_menu.get("active")):
		if is_instance_valid(_player):
			_world_map.call("open_for", _player, _director)
			get_viewport().set_input_as_handled()
		return
	if _world_map.visible:
		return   # o próprio mapa fecha com M, I ou Esc
	if not visible or not event.is_action_pressed("inventory") or is_menu_open() or _talents.visible:
		return
	if bool(_craft_menu.get("active")) or bool(_loot_menu.get("active")) or bool(_smith_menu.get("active")) or bool(_upgrade_menu.get("active")) or bool(_elf_shop.get("active")) or bool(_board_menu.get("active")) or bool(_chest_menu.get("active")):
		return
	if _inventory.visible:
		_inventory.call("close_inventory")
	elif is_instance_valid(_player) and _player.call("is_alive"):
		_inventory.call("open_for", _player, _director)
	else:
		return
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _journal.active or _chat.typing or modulate.a < 0.5:
		return
	if not visible:
		return
	if _craft_menu != null and bool(_craft_menu.get("active")):
		return
	if _loot_menu != null and bool(_loot_menu.get("active")):
		return
	if _smith_menu != null and bool(_smith_menu.get("active")):
		return
	if _upgrade_menu != null and bool(_upgrade_menu.get("active")):
		return
	if _elf_shop != null and bool(_elf_shop.get("active")):
		return
	if _board_menu != null and bool(_board_menu.get("active")):
		return
	if _chest_menu != null and bool(_chest_menu.get("active")):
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
	var online_count := maxi(NetworkManager.players.size(), get_tree().get_nodes_in_group("players").size())
	if NetworkManager.online or online_count > 1:
		_clock_hint.text = "● %d Online" % online_count
		_tint(_clock_hint, UiTheme.OK)
		_clock_hint.visible = true
	else:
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
	var campaign: Node = _director.get("campaign")
	var mission: Dictionary = campaign.call("current_mission") if _director.get("expedition") and campaign != null else {}
	var key := str(plan["title"]) + str(list) + str(mission.get("id", ""))
	if key == _objective_cache:
		return
	_objective_cache = key
	var day_title := "Exploração" if _director.get("expedition") else str(plan["title"]).split(" / ")[0]
	if not mission.is_empty():
		day_title = str(mission["title"])
	_menu_title.text = day_title
	_objective_title.text = day_title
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


func _set_tag(tag: PanelContainer, text: String, color: Color) -> void:
	var label := tag.get_child(0) as Label
	if label.text == text:
		return
	label.text = text
	label.add_theme_color_override("font_color", color)
	tag.add_theme_stylebox_override("panel", Kit.tag_style(color))


func _update_player() -> void:
	if _player == null:
		return
	_player_name.text = str(_player.get("display_name"))
	var avatar: Variant = _player.get("avatar")
	if avatar != null and _portrait != null:
		_portrait.call("show_profile", avatar.get("profile"))
	var kit: Dictionary = _player.get("kit")
	var perks: Dictionary = _player.get("perks")
	var class_id: String = _player.get("class_id")
	var accent: Color = UiTheme.CLASS_COLORS.get(class_id, UiTheme.ACCENT)
	_set_tag(_race_tag, str(perks.get("name", "")).split(" / ")[0], UiTheme.TEXT_MUTED)
	_set_tag(_class_tag, str(kit.get("name", "")).split(" / ")[0], accent)
	var hp := float(_player.get("health"))
	var hp_max := maxf(float(_player.get("max_health")), 1.0)
	var ratio := hp / hp_max
	_hp_bar.value = ratio
	_hp_bar.color = UiTheme.HEALTH_LOW.lerp(UiTheme.HEALTH, smoothstep(0.15, 0.6, ratio))
	_hp_bar.text = "%d / %d" % [int(ceil(hp)), int(hp_max)]
	var mana := float(_player.get("mana"))
	var mana_max := maxf(float(_player.get("max_mana")), 1.0)
	_mana_bar.value = clampf(mana / mana_max, 0.0, 1.0)
	_mana_bar.text = "%d / %d" % [int(floor(mana)), int(round(mana_max))]
	var breath := float(_player.get("breath"))
	var breath_max := maxf(float(_player.get("max_breath")), 1.0)
	_breath_bar.visible = breath < breath_max - 0.05 or (bool(_player.get("swimming")) and str(_player.get("mount")).is_empty())
	if _breath_bar.visible:
		_breath_bar.value = breath / breath_max
		_breath_bar.text = "Nado Nv %d · Fôlego %d s" % [int(_player.get("swim_level")), ceili(breath)]
		var short := breath / breath_max < 0.25
		_breath_bar.color = BREATH.lerp(UiTheme.HEALTH_LOW, 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.012)) if short else BREATH
	_passive.show_player(_player)
	if not _player.is_connected("passive_used", _passive.burst):
		_player.connect("passive_used", _passive.burst)
	var needs: Dictionary = _director.get_node("Survival").call("status", _player.call("peer_id"))
	var me := int(_player.call("peer_id"))
	var poisoned := float(_director.call("buff_left", me, "poison")) > 0.0
	var potion: Kit.AbilitySlot = _belt["potion"]
	potion.count = int(needs["health_potion"])
	potion.suggested = ratio < 0.35
	var mana_potion: Kit.AbilitySlot = _belt["mana_potion"]
	mana_potion.count = int(needs.get("mana_potion", 0))
	mana_potion.suggested = mana / mana_max < 0.25
	var aid: Kit.AbilitySlot = _belt["aid"]
	# First aid follows the need: antidote while poisoned, bandage otherwise.
	aid.count = int(needs.get("antidote", 0)) if poisoned else int(needs.get("bandage", 0))
	aid.title = "Antídoto" if poisoned else "Curativo"
	aid.art = ItemIcons.texture_for("antidote" if poisoned else "bandage")
	aid.suggested = poisoned
	var states: Array[String] = []
	var poison := float(_director.call("buff_left", me, "poison"))
	if poison > 0.0:
		states.append("☠ Veneno %ds · Z antídoto" % ceili(poison) if int(needs.get("antidote", 0)) > 0 else "☠ Veneno %ds" % ceili(poison))
	if float(_director.call("buff_left", me, "bandage")) > 0.0:
		states.append("✚ Bandagem")
	var form := str(_player.get("form"))
	if not form.is_empty():
		var form_drain := float((_director.get("forms") as Node).call("drain", me, _player))
		states.append("❧ %s %ds · -%s mana/s" % [str(GameData.DruidData.FORM[form]["name"]).get_slice(" / ", 0), ceili(float(_player.get("form_left"))), String.num(form_drain, 1).replace(".", ",")])
	if ratio < 0.995 and float(_director.call("shelter_healing", _player.global_position)) > 0.0:
		states.append("Descansando no fogo")
	var ward := float(_director.call("buff_left", me, "antidote"))
	if ward > 0.0:
		states.append("Imune %ds" % ceili(ward))
	_status_label.text = "  ·  ".join(states)
	_status_label.visible = not states.is_empty()
	_tint(_status_label, UiTheme.DANGER if poison > 0.0 else UiTheme.TEXT_DIM)
	var peer := int(_player.call("peer_id"))
	var xp := int(_director.call("xp_of", peer))
	var free := Talents.points_left(xp, _director.call("talents_of", peer))
	_set_tag(_level_tag, "Nv %d" % Talents.level_for(xp), UiTheme.ACCENT)
	var step: Array = Talents.level_progress(xp)
	_xp_bar.value = 1.0 if int(step[1]) == 0 else float(step[0]) / float(step[1])
	_xp_bar.text = "XP máximo · total %d" % xp if int(step[1]) == 0 else "XP %d/%d · total %d" % [int(step[0]), int(step[1]), xp]
	free += Attributes.points_left(Talents.level_for(xp), _director.call("attrs_of", peer))
	_mount_hint.visible = not str((_director.get("pets") as Node).call("active", _player.call("peer_id"))).is_empty()
	var other_style := str(_director.call("swap_target", me))
	_swap_hint.visible = not other_style.is_empty()
	if _swap_hint.visible:
		_swap_text.text = str(GameData.STYLE_INFO[other_style]["name"]).get_slice(" / ", 0)
	var steed := str(_player.get("mount"))
	var in_air := bool(_player.get("flying"))
	_mount_text.text = "Montar" if steed.is_empty() else ("Pousar" if in_air else "Desmontar")
	_fly_hints[0].visible = Pets.can(steed, "fly") > 0.0 or GameData.DruidData.is_flyer(str(_player.get("form")))
	if not str(_player.get("form")).is_empty():
		_mount_hint.visible = false      # de bicho não monta
	_fly_hints[1].visible = in_air
	_fly_text.text = "Subir" if in_air else "Voar"
	_points_label.text = "Poderes +%d" % free if free > 0 else "Poderes"
	_tint(_points_label, UiTheme.ACCENT if free > 0 else UiTheme.TEXT_DIM)
	_vignette.color.a = lerpf(_vignette.color.a, 0.22 * (1.0 - smoothstep(0.1, 0.35, ratio)), 0.19)      # 30 vezes por segundo

	# Class identity: the special and the technique wear the class color and icon.
	var style := str(_director.call("style_of", me))
	var hands: Array = _director.call("basics_of", me)
	if _shown_class != class_id + style + str(hands):
		_shown_class = class_id + style + str(hands)
		if _class_icon != null:
			_class_icon.texture = WoodlandArt.class_crest(class_id)
			_class_icon.modulate = Color.WHITE
		var special_slot: Kit.AbilitySlot = _slots["special"]
		special_slot.icon = CLASS_ICONS.get(class_id, CLASS_ICONS["guardian"])
		special_slot.art = _skill_art(class_id, {"fire": "combustion", "thunder": "discharge", "dual": "onslaught", "guns": "markshots"}.get(style, "special_" + style if GameData.DruidData.is_form(style) else "special"))
		(_slots["dodge"] as Kit.AbilitySlot).art = _skill_art(class_id, "dodge")
		# Ataque e técnica: <classe>_attack / <classe>_technique, mais _<estilo> nos estilos novos.
		var suffix := "_" + style if GameData.STYLE_KITS.has(style) or GameData.DruidData.is_form(style) else ""
		for button in 2:
			(_slots[["attack", "guard"][button]] as Kit.AbilitySlot).art = _skill_art(class_id,
					"attack" + suffix if Basics.key_of(style).is_empty() else Basics.art(style, hands[button]))
		_technique_slot.art = _skill_art(class_id, "technique" + suffix)
		special_slot.accent = accent
		_technique_slot.accent = accent
	var special: Dictionary = kit.get("special", {})
	for button in 2:
		_mouse_slot(button, str(hands[button]), style, peer)
	var dodge_name: String = {"shield_dash": "Rolagem", "blink": "Lampejo", "roll": "Rolagem"}.get(kit["dodge"]["style"], "Esquiva")
	if bool(_player.get("swimming")):
		dodge_name = "Arrancada"
	_set_slot("dodge", float(_player.get("dodge_cooldown")), float(_player.get("dodge_cooldown_max")), dodge_name)
	var recharge_full := maxf(float(_player.get("dodge_cooldown_max")), 0.01)
	(_slots["dodge"] as Kit.AbilitySlot).set_charges(int(_player.get("dodge_charges")), int(_player.get("dodge_charges_max")), 1.0 - float(_player.get("dodge_recharge")) / recharge_full)
	var special_mana := float(_director.call("power_mana", me, special))
	_set_slot("special", float(_player.get("special_cooldown")), float(_player.get("special_cooldown_max")), str(special.get("label", str(special.get("name", "Especial")).split(" / ")[0])))
	(_slots["special"] as Kit.AbilitySlot).tooltip_text = "%s · %d mana" % [str(special.get("name", "Especial")).split(" / ")[0], roundi(special_mana)]
	_technique_slot.visible = bool(needs["technique"])
	if _technique_slot.visible:
		var technique: Dictionary = GameData.technique(class_id, style)
		var ready := float(_player.get("technique_cooldown")) <= 0.0
		var primed := class_id not in ["ranger", "arcanist"] or float(_player.get("technique_window")) > 0.0
		var title: String = str(technique.get("label", TECHNIQUE_LABELS[class_id])) if primed or not ready else "Após esquiva"
		_set_slot("technique", _player.get("technique_cooldown"), technique["cooldown"], title, ready and primed)
		_technique_slot.disabled = ready and not primed
	var cooldowns: Array = _player.get("power_cooldowns")
	var powers := GameData.class_powers(class_id, style)
	var equipped: Array = _director.call("equipped_powers", me, class_id)
	var low_mana := {}
	if special_mana > 0.0 and mana + 0.5 < special_mana:
		low_mana["special"] = true
	for i in 5:
		var id := "power%d" % (i + 1)
		var slot := _slots[id] as Kit.AbilitySlot
		var pid := str(equipped[i]) if i < equipped.size() else ""
		var p_idx := -1
		if not pid.is_empty():
			for j in powers.size():
				if str(powers[j]["id"]) == pid:
					p_idx = j
					break
		slot.visible = p_idx >= 0
		if not slot.visible:
			continue
		var power: Dictionary = powers[p_idx]
		var p_mana := float(_director.call("power_mana", me, power))
		var count := Talents.minion_count(int(_director.call("talent_stat", me, "minion_cap"))) if power.has("minion") else 0
		if slot.get_meta("power", "") != power["id"] or slot.get_meta("mana", -1.0) != p_mana or slot.get_meta("summons", 0) != count:
			slot.set_meta("summons", count)
			slot.set_meta("mana", p_mana)
			slot.set_meta("power", power["id"])
			slot.icon = POWER_ICONS[class_id][p_idx % (POWER_ICONS[class_id] as Array).size()]
			slot.art = _skill_art(class_id, str(power.get("art", power["id"])))
			slot.tooltip_text = "%s · %d mana\n%s" % [power["name"], roundi(p_mana), power["info"]]
			if count > 0:
				slot.tooltip_text += "\nPor uso: %d · +10 PV e +1%% de dano por nível / Per cast: %d · +10 HP and +1%% damage per level" % [count, count]
		slot.accent = UiTheme.CLASS_COLORS.get(class_id, UiTheme.ACCENT)
		var enough_mana := mana + 0.5 >= p_mana
		if not enough_mana:
			low_mana[id] = true
		var label := str(power["label"]) + (" ×%d" % count if count > 1 else "")
		_set_slot(id, float(cooldowns[i]), float(_director.call("power_cooldown", me, power)), label, float(cooldowns[i]) <= 0.0 and enough_mana)
	_fit_menus()
	var info: Dictionary = _player.get("interaction")
	_set_slot("interact", 0.0, 1.0, "Interagir", not info.is_empty())
	var downed := bool(_player.get("downed"))
	for id: String in _slots:
		if id != "technique":
			(_slots[id] as Kit.AbilitySlot).disabled = downed or low_mana.has(id)
	for item: Kit.AbilitySlot in _belt.values():
		item.disabled = downed

	if downed:
		_down_label.text = "Você caiu! Um aliado pode te reerguer (E)\nRenascendo em %ds" % int(ceil(float(_player.get("down_timer"))))
	else:
		_down_label.text = ""

	if info.is_empty() or bool(_player.get("building")) or _inventory.visible or is_menu_open():
		_prompt_panel.visible = false
	else:
		_prompt_panel.visible = true
		# Float just above the dock, whatever its height (technique slot, status line).
		var above := -(_dock.size.y + 22.0)
		_prompt_panel.offset_top = above
		_prompt_panel.offset_bottom = above
		var ok: bool = info.get("ok", true)
		_prompt_key.visible = ok
		var missing: bool = not ok and info["kind"] not in ["harvest", "waystone"]
		_prompt_label.text = str(info["text"]) + ("\nRecursos insuficientes" if missing else "")
		_tint(_prompt_label, UiTheme.TEXT if ok else UiTheme.DANGER)
		var hold := maxf(float(_player.get("interaction_hold")), 0.01)
		var progress := float(_player.get("interaction_progress"))
		_prompt_bar.value = progress if info["kind"] in ["harvest", "repair"] else progress / hold


## Com a barra larga (poderes do Arcanista) as dicas do canto ficam em pé para não cobrir o cinto.
func _fit_menus() -> void:
	if not _menus.vertical:
		_menus_width = _menus.get_combined_minimum_size().x
	var upright := _menus_width > (size.x - _dock.size.x) * 0.5 - 24.0
	if upright != _menus.vertical:
		_menus.vertical = upright
		# encolhe a caixa de novo no canto; ela cresce para a esquerda e para cima
		_menus.offset_left = _menus.offset_right
		_menus.offset_top = _menus.offset_bottom


## Quadro de um botão do mouse: o golpe escolhido, ou o bloqueio, o contra-corte ou a recarga.
func _mouse_slot(button: int, basic: String, style: String, peer: int) -> void:
	var id: String = ["attack", "guard"][button]
	var slot := _slots[id] as Kit.AbilitySlot
	var item := Basics.entry(Basics.key_of(style), basic)
	slot.count = -1
	slot.show_seconds = bool(item.get("guard", false))
	slot.tooltip_text = str(item.get("info", "")).split(" / ")[0]
	if style == "guns" and (slot.show_seconds or _player.call("guard_action") == "" and button == 0):
		slot.count = int(_player.get("ammo"))
	match basic if slot.show_seconds else "":
		"reload":
			_set_slot(id, float(_player.get("reload_left")), GameData.RELOAD_SECONDS, "Recarga")
			slot.tooltip_text = "Recarrega · clique de novo na faixa clara: termina na hora e os próximos %d tiros dão +%d%%" % [GameData.HOT_SHOTS, roundi((GameData.HOT_DAMAGE - 1.0) * 100.0)]
		"counter":
			_set_slot(id, float(_player.get("parry_cooldown")), GameData.COUNTER_COOLDOWN, "Contra")
		"block":
			_set_slot(id, float(_player.get("parry_cooldown")), float(_player.get("parry_cooldown_time")), "Bloquear")
			slot.tooltip_text = "Segure: bloqueia %d%% do dano · dois cliques: aparar · %d%% de chance de defender um golpe sozinho" % [
					roundi(float(_director.call("shield_block", peer)) * 100.0), roundi(float(_director.call("auto_block_chance", peer)) * 100.0)]
		_:
			var title := str(item.get("label", "Atacar" if button == 0 else Basics.BEAST_LABEL.get(style, "Atacar")))
			_set_slot(id, float(_player.get("attack_cooldown")), 0.6, title)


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
	if NetworkManager.mmo:      # no mundo online, só o próprio grupo
		var mates: Array = _director.get("party").get("mates")
		players.assign(players.filter(func(p: Node) -> bool: return int(p.call("peer_id")) in mates))
		var from: String = _director.get("party").get("invited_by")
		_party_invite.text = "%s chamou você para o grupo. Y aceita, /recusar no chat recusa." % from if not from.is_empty() else ""
		_party_invite.visible = not from.is_empty()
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
		var name_label := Kit.label(str(p.get("display_name")) if NetworkManager.mmo else "J%d · %s" % [slot + 1, str(p.get("display_name"))], UiTheme.FONT_SMALL, UiTheme.TEXT, true)
		var party_mark := ColorRect.new()
		party_mark.color = UiTheme.PARTY_COLORS[slot]
		party_mark.custom_minimum_size = Vector2(3, 14)
		party_mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		party_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(party_mark)
		name_label.clip_text = true
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var class_id := str(p.get("class_id"))
		if bool(p.get("downed")):
			row.add_child(Kit.tag("Caído", UiTheme.DANGER))
		else:
			row.add_child(Kit.tag(CLASS_NAMES.get(class_id, class_id), UiTheme.CLASS_COLORS.get(class_id, UiTheme.ACCENT)))
		var ratio := clampf(float(p.get("health")) / maxf(float(p.get("max_health")), 1.0), 0.0, 1.0)
		var ally_bar := Kit.meter(UiTheme.HEALTH_LOW.lerp(UiTheme.HEALTH, smoothstep(0.15, 0.6, ratio)), 6, ratio)
		ally_bar.ticks = 0
		vbox.add_child(ally_bar)
		_party_rows.add_child(card)


func _update_boss() -> void:
	var boss: Node3D
	var nearest := INF
	for enemy: Node3D in get_tree().get_nodes_in_group("enemies"):
		var kind: String = enemy.get("kind")
		if not _big_bar(kind) or not enemy.call("is_alive"):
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
		if kind == "waystone_sentinel":
			# Nível da região e a fase de fúria (vida baixa) ficam à vista.
			_boss_name.text += " · Nv %d" % int(boss.get("level"))
			if hp <= hp_max * 0.45:
				_boss_name.text += " · Fúria"
				_boss_bar.color = UiTheme.BOSS
		var boss_info: Dictionary = GameData.ENEMIES[kind]
		_boss_bar.mark = float(boss_info.get("fury_at", -1.0))
		if boss_info.has("fury_at"):
			_boss_name.text += " · Nv %d" % int(boss.get("level"))
			if boss.call("in_fury"):
				_boss_name.text += " · Fúria"
				_boss_bar.color = UiTheme.WARN
		_boss_bar.value = hp / hp_max
		_boss_bar.text = "%d / %d" % [int(ceil(hp)), int(hp_max)]


## Inimigos que usam a barra grande no topo.
func _big_bar(kind: String) -> bool:
	return kind == "waystone_sentinel" or bool(GameData.ENEMIES.get(kind, {}).get("boss", false))


func _update_target_hud() -> void:
	if _target_panel == null or _player == null:
		return
	var locked: Node3D = _player.get("locked_target")
	if not is_instance_valid(locked) or not locked.call("is_alive"):
		_target_panel.visible = false
		return
	var kind: String = str(locked.get("kind"))
	if _boss_panel.visible and _big_bar(kind):
		_target_panel.visible = false
		return
	_target_panel.visible = true
	var data: Dictionary = GameData.ENEMIES.get(kind, {})
	_target_name.text = str(data.get("name", kind)).get_slice(" / ", 0)
	var hp := float(locked.get("health"))
	var hp_max := maxf(float(locked.get("max_health")), 1.0)
	_target_bar.value = hp / hp_max
	_target_bar.text = "%d / %d" % [int(ceil(hp)), int(hp_max)]
	_target_hint.visible = int(locked.get("marks")) >= GameData.MARK_MAX


func _on_event(kind: String, text: String) -> void:
	var parts := text.split(" / ")
	var main := parts[0]
	var sub := parts[1] if parts.size() > 1 else ""
	var color := UiTheme.ACCENT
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
			color = UiTheme.BONE
		"campaign":
			color = UiTheme.BONE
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

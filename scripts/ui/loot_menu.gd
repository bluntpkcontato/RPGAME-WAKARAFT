extends Control
## O que há na sacolinha, para escolher item por item (V). E pega tudo;
## V, Esc, botão direito ou sair de perto fecham.

const GameData = preload("res://scripts/game/game_data.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Style = preload("res://scripts/ui/front_style.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const ItemIcons = preload("res://scripts/ui/item_icons.gd")

const ITEM_NAMES := {
	"health_potion": "Poção de cura / Healing potion",
	"mana_potion": "Poção de mana / Mana potion",
}

var active := false

var _loot: Node
var _player: Node3D
var _id := 0
var _anchor := Vector3.ZERO
var _window: PanelContainer
var _list: VBoxContainer
var _sig := ""


func _ready() -> void:
	add_to_group("loot_menu")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var win: Dictionary = Kit.window("Sacolinha / Loot bag", "Clique no que quer levar / Click what you want")
	_window = win["root"]
	_window.custom_minimum_size = Vector2(420, 0)
	_window.mouse_filter = Control.MOUSE_FILTER_STOP
	Kit.modal_shade(self)
	add_child(_window)
	var body: VBoxContainer = win["body"]
	var scroll := ScrollContainer.new()
	scroll.name = "LootScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(360, 0)
	body.add_child(scroll)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_right", 6)
	scroll.add_child(pad)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", UiTheme.SPACE_XS + 2)
	pad.add_child(_list)
	body.add_child(Kit.Rule.new())
	var all := Kit.button("Pegar tudo · E / Take all · E")
	all.name = "TakeAll"
	all.pressed.connect(_take.bind(""))
	body.add_child(all)
	var hint := Kit.eyebrow("V ou Esc fecha / V or Esc closes")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(hint)
	visible = false


## Chamado pelo jogador (call_group) com a sacolinha que está ao alcance.
func open_for(player: Node3D, bag: Node3D) -> void:
	if not player.is_multiplayer_authority():
		return
	_player = player
	_loot = bag.get_parent()
	_id = int(bag.get("id"))
	_anchor = bag.global_position
	_sig = ""
	_set_open(true)
	_refresh()


func close() -> void:
	_set_open(false)


func _set_open(value: bool) -> void:
	active = value
	visible = value
	if is_instance_valid(_player):
		_player.set("building", value)
		# a mesma tecla que fechou não reabre a janela
		_player.set_meta("loot_block", Time.get_ticks_msec() + 250)


func _process(_delta: float) -> void:
	if not active:
		return
	if not is_instance_valid(_player) or bool(_player.get("downed")) or not (_loot.get("bags") as Dictionary).has(_id) \
			or _player.global_position.distance_to(_anchor) > 3.0:
		_set_open(false)
		return
	_refresh()


func _take(key: String) -> void:
	if active:
		_loot.call("take", _id, key)


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	var closes: bool = event.is_action_pressed("ui_cancel") or KeyBinds.hit(event, "loot") \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)
	if closes:
		_set_open(false)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact"):
		_take("")
		get_viewport().set_input_as_handled()


func _refresh() -> void:
	var bags: Dictionary = _loot.get("bags")
	if not bags.has(_id):
		return
	var bag: Dictionary = bags[_id]
	var sig := str(bag["loot"]) + str(bag["items"])
	if sig == _sig:
		return
	_sig = sig
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for res: String in bag["loot"]:
		_list.add_child(_row(res, "%s  x%d" % [Kit.resource_name(res), int(bag["loot"][res])], Kit.resource_mark(res, 22.0)))
	for item: String in bag["items"]:
		var title := str(ITEM_NAMES.get(item, GameData.RECIPES.get(item, {}).get("name", item))).get_slice(" / ", 0)
		var mark := Kit.resource_mark(item, 22.0)
		var art := "res://assets/ui/icons/%s.png" % item
		if ResourceLoader.exists(art) or item in GameData.CONSUMABLES:
			var icon := TextureRect.new()
			icon.texture = ItemIcons.texture_for(item)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			mark = icon
		_list.add_child(_row(item, "%s  x%d" % [title, int(bag["items"][item])], mark))
	var scroll := _window.find_child("LootScroll", true, false) as ScrollContainer
	if scroll != null:
		scroll.custom_minimum_size.y = clampf(float(_list.get_child_count()) * 52.0, 56.0, 320.0)
	_center.call_deferred()


func _row(key: String, text: String, mark: Control) -> Control:
	var button := Button.new()
	button.name = key
	button.custom_minimum_size = Vector2(0, 46)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_ALL
	var normal := Style.box(Color(UiTheme.SURFACE_DEEP, 0.92), UiTheme.LINE_SOFT, 1, 3, 0)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("#361513", 0.94)
	hover.border_color = UiTheme.PARCHMENT
	for pair: Array in [["normal", normal], ["hover", hover], ["pressed", hover], ["hover_pressed", hover], ["focus", hover], ["disabled", normal]]:
		button.add_theme_stylebox_override(pair[0], pair[1])
	button.pressed.connect(_take.bind(key))
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_right = -12
	row.offset_top = 4
	row.offset_bottom = -4
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", UiTheme.SPACE_S + 2)
	button.add_child(row)
	mark.custom_minimum_size = Vector2.ONE * 32.0
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(mark)
	var lbl := Kit.label(text, UiTheme.FONT_BODY, UiTheme.TEXT, false)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lbl)
	return button


func _center() -> void:
	_window.size = _window.get_combined_minimum_size()
	_window.global_position = ((get_viewport_rect().size - _window.size) * 0.5).floor()

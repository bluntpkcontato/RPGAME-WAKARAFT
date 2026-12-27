extends Control
## Mural de contratos da praça. Cada contrato é aceito aqui e, quando fica pronto,
## entregue aqui. O anfitrião valida (GameDirector.request_contract).

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const Quests = preload("res://scripts/game/quests.gd")
const Data = preload("res://scripts/game/game_data.gd")
const WoodlandArt = preload("res://scripts/ui/woodland_art.gd")

const REACH := 4.0
const TYPE_NAMES := {
	"deliver": "Entrega · diário",
	"hunt": "Caçada · diário",
	"trophy": "Troféu · único",
	"territory": "Território",
}

var active := false
var _director: Node
var _player: Node3D
var _window: PanelContainer
var _art: TextureRect
var _list: VBoxContainer
var _anchor := Vector3.ZERO
var _opened_at := 0.0
var _sig := ""


func _ready() -> void:
	add_to_group("quest_board")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var win: Dictionary = Kit.window("Mural de Contratos", "Pago pelo conselho da vila · recompensa vai para o estoque")
	_window = win["root"]
	_window.custom_minimum_size = Vector2(760, 0)
	_window.mouse_filter = Control.MOUSE_FILTER_STOP
	Kit.modal_shade(self)
	add_child(_window)
	var head := (win["title"] as Label).get_parent() as HBoxContainer
	var banner := TextureRect.new()
	banner.texture = WoodlandArt.QUEST_BANNER
	banner.custom_minimum_size = Vector2(22, 32)
	banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	banner.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(banner)
	head.move_child(banner, 0)
	var close_btn := Kit.button("Fechar / Close", "secondary")
	close_btn.pressed.connect(set_open.bind(false))
	head.add_child(close_btn)
	var body: VBoxContainer = win["body"]
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 420)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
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
	var hint := Kit.eyebrow("Aceite, cumpra e volte para entregar · entregas e caçadas voltam a cada dia · E, Esc ou botão direito fecha")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(hint)
	visible = false


func open_for(player: Node3D) -> void:
	if not player.is_multiplayer_authority():
		return
	_player = player
	_director = get_tree().get_first_node_in_group("director")
	_director.get("quests").rpc_id(1, "request_journal", "meet", "", "board")
	_anchor = player.global_position
	set_open(true)


func set_open(value: bool) -> void:
	active = value and _director != null and _player != null
	visible = active
	if _art != null:
		_art.visible = active
	_opened_at = Time.get_ticks_msec() / 1000.0
	_sig = ""
	if _player != null and is_instance_valid(_player):
		_player.set("building", active)
	if active:
		_refresh()


func _process(_delta: float) -> void:
	if not active:
		return
	if not is_instance_valid(_player) or bool(_player.get("downed")) or _player.global_position.distance_to(_anchor) > REACH:
		set_open(false)
		return
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	var fresh := Time.get_ticks_msec() / 1000.0 - _opened_at < 0.25
	if event.is_action_pressed("ui_cancel") \
			or (event.is_action_pressed("interact") and not fresh) \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		set_open(false)
		get_viewport().set_input_as_handled()


func _refresh() -> void:
	var quests: Node = _director.get("quests")
	var sig := str(quests.call("snapshot")) + str(_director.get("stash")) + str(_director.get("day"))
	var terr: Node = _director.get("territories")
	if terr != null:
		sig += str(terr.call("snapshot"))
	if sig == _sig:
		return
	_sig = sig
	for child in _list.get_children():
		child.queue_free()
	for id: String in Quests.CONTRACTS:
		_list.add_child(_row(id, quests))
	_center.call_deferred()


func _row(id: String, quests: Node) -> Control:
	var c: Dictionary = Quests.CONTRACTS[id]
	var problem := str(quests.call("problem", id, _director))
	var p: Array = quests.call("progress", id, _director)
	var card := Kit.card("normal", Vector2(0, 50))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiTheme.SPACE_M)
	card.add_child(row)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 0)
	row.add_child(texts)
	var stage := int(quests.call("stage_of", id, _director))
	texts.add_child(Kit.eyebrow(str(TYPE_NAMES[c["type"]]) + (" · aceito" if stage in [1, 2] else ""), UiTheme.WARN if stage in [1, 2] else UiTheme.TEXT_MUTED))
	texts.add_child(Kit.label(str(c["title"]), UiTheme.FONT_BODY, UiTheme.TEXT, true))
	var reward := HBoxContainer.new()
	reward.add_theme_constant_override("separation", UiTheme.SPACE_S)
	reward.add_child(Kit.label("%d exp ·" % int(quests.call("contract_xp", id)), UiTheme.FONT_SMALL, UiTheme.TEXT_DIM))
	reward.add_child(Kit.cost_line(c["reward"]))
	texts.add_child(reward)
	var prize: Array[String] = []
	if c.has("weapon_reward"):
		var arm := str(c["weapon_reward"].get(str(_director.call("player_class", multiplayer.get_unique_id())), ""))
		if not arm.is_empty():
			prize.append(str(Data.RECIPES[arm]["name"]).get_slice(" / ", 0))
	for item: String in c.get("gear_reward", []):
		prize.append(str(Data.RECIPES[item]["name"]).get_slice(" / ", 0))
	if not prize.is_empty():
		var line := Kit.label("+ " + ", ".join(prize), UiTheme.FONT_SMALL, UiTheme.ACCENT)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		texts.add_child(line)
	var count := Kit.figure("%d/%d" % [int(p[0]), int(p[1])] if c["type"] != "territory" else ("conquistado" if int(p[0]) > 0 else "inimigo"),
			UiTheme.FONT_SMALL, UiTheme.OK if int(p[0]) >= int(p[1]) else UiTheme.TEXT_DIM)
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(count)
	var button := Kit.button("Entregar" if problem.is_empty() else "Aceitar" if stage == 0 else problem, "primary" if problem.is_empty() else "secondary")
	button.custom_minimum_size.x = 120
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.disabled = stage in [1, 3]
	button.pressed.connect(accept.bind(id) if stage == 0 else claim.bind(id))
	row.add_child(button)
	return card


func accept(id: String) -> void:
	_director.get("quests").rpc_id(1, "request_journal", "accept", id, "board")


## Entrega o contrato (também usado por testes).
func claim(id: String) -> bool:
	if _director == null or not str(_director.get("quests").call("problem", id, _director)).is_empty():
		return false
	_director.rpc_id(1, "request_contract", id)
	return true


func _center() -> void:
	_window.size = _window.get_combined_minimum_size()
	_window.global_position = ((get_viewport_rect().size - _window.size) * 0.5).floor()

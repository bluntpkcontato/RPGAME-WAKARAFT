extends Control
## Danças e emojis (tecla O). Dá para andar com ele aberto; escolher já fecha.
## 1 a 9 tocam as danças pela ordem.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const Emotes = preload("res://scripts/game/emotes.gd")

var active := false
var _player: Node3D
var _dances: HFlowContainer
var _clips: Array = []
var _hint: Label


func _ready() -> void:
	name = "EmoteMenu"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := Kit.hud_frame(UiTheme.SPACE_M)
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(frame)
	var body := VBoxContainer.new()
	body.custom_minimum_size.x = 420
	body.add_theme_constant_override("separation", UiTheme.SPACE_S)
	frame.add_child(body)
	body.add_child(Kit.eyebrow("Danças / Dances"))
	_dances = HFlowContainer.new()
	_dances.add_theme_constant_override("h_separation", 6)
	_dances.add_theme_constant_override("v_separation", 6)
	body.add_child(_dances)
	body.add_child(Kit.Rule.new())
	body.add_child(Kit.eyebrow("Emojis"))
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	body.add_child(grid)
	for entry: Array in Emotes.EMOJIS:
		var b := Button.new()
		b.name = "Emoji_" + str(entry[0])
		b.custom_minimum_size = Vector2(64, 56)
		b.icon = load(Emotes.ART % entry[0])
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.tooltip_text = entry[1]
		b.focus_mode = Control.FOCUS_NONE
		for state: String in ["normal", "hover", "pressed"]:
			var box := StyleBoxFlat.new()
			box.bg_color = Color(UiTheme.SURFACE_RAISED, 0.9 if state != "normal" else 0.45)
			box.border_color = UiTheme.LINE if state != "normal" else UiTheme.LINE_FAINT
			box.set_border_width_all(1)
			box.set_corner_radius_all(UiTheme.RADIUS_M)
			box.set_content_margin_all(5)
			b.add_theme_stylebox_override(state, box)
		b.pressed.connect(_emoji.bind(str(entry[0])))
		grid.add_child(b)
	_hint = Kit.eyebrow("")
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(_hint)
	frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	frame.grow_horizontal = Control.GROW_DIRECTION_BOTH
	frame.grow_vertical = Control.GROW_DIRECTION_BEGIN
	frame.offset_top -= 116      # acima da barra de poderes
	frame.offset_bottom -= 116
	visible = false


func open_for(player: Node3D) -> void:
	_player = player
	_clips = Emotes.dances(player.get("avatar").call("clip_names"))
	for child in _dances.get_children():
		_dances.remove_child(child)
		child.queue_free()
	var can: bool = player.call("can_dance")
	for i in _clips.size():
		var title: String = Emotes.dance_name(_clips[i])
		var b := Kit.button(" / ".join(Array(title.split(" / ")).map(func(t: String) -> String: return "%d  %s" % [i + 1, t] if i < 9 else t)), "secondary")
		b.name = str(_clips[i])
		b.focus_mode = Control.FOCUS_NONE
		b.disabled = not can
		b.pressed.connect(_dance.bind(_clips[i]))
		_dances.add_child(b)
	_hint.text = ("Andar ou atacar para a dança · %s ou Esc fecha / Moving or attacking stops the dance · %s or Esc closes" if can
			else "Para dançar, fique em pé no chão, sem montaria nem forma de bicho · %s ou Esc fecha / To dance, stand on the ground, off your mount and in human form · %s or Esc closes") \
			% [KeyBinds.label("emote"), KeyBinds.label("emote")]
	_set_open(true)


func close() -> void:
	_set_open(false)


func _set_open(value: bool) -> void:
	if active == value:
		return
	active = value
	visible = value
	if value:
		_player.set("building", true)      # andar sim, lutar não
		return
	# a tecla ou o clique que escolheu ainda vale neste passo da física: sem a espera soltaria um poder
	for _i in 2:
		await get_tree().physics_frame
	if not active and is_instance_valid(_player):
		_player.set("building", false)


func _process(_delta: float) -> void:
	if active and (not is_instance_valid(_player) or bool(_player.get("downed"))):
		_set_open(false)


func _dance(clip: String) -> void:
	_set_open(false)
	_player.call("start_dance", clip)


func _emoji(id: String) -> void:
	_set_open(false)
	_player.call("send_emoji", id)


func _input(event: InputEvent) -> void:
	if not active:
		return
	if event.is_action_pressed("ui_cancel") or KeyBinds.hit(event, "emote") \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		_set_open(false)
	elif event is InputEventKey and event.pressed and not event.echo:
		var at := int(event.physical_keycode if event.physical_keycode != 0 else event.keycode) - KEY_1
		if at < 0 or at > 8 or at >= _clips.size() or not _player.call("can_dance"):
			return
		_dance(_clips[at])
	else:
		return
	get_viewport().set_input_as_handled()

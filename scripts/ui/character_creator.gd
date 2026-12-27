extends Control
## Character creation (step 2) and confirmation (step 3).
##
## Left 55 %: a studio viewer with the character as the protagonist (drag to
## rotate, wheel/buttons to zoom, automatic framing of the face or the body
## for the category being edited, basic clothes vs class gear).
## Right 45 %: one category at a time (Identity, Face, Hair, Body, Clothing,
## Class). Every control drives the model; controls that need an asset the
## current model lacks are disabled and say so.

signal back_requested
signal continue_requested
signal start_requested

const Catalog = preload("res://scripts/player/character_catalog.gd")
const Assets = preload("res://scripts/player/character_assets.gd")
const Avatar = preload("res://scripts/player/character_avatar.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const LobbyArt = preload("res://scripts/ui/lobby_art.gd")
const Style = preload("res://scripts/ui/front_style.gd")
const PairTranslation = preload("res://scripts/core/pair_translation.gd")

const FOV := 30.0
const RANDOM_NAMES := [
	"Aventureiro", "Torvin", "Lia Folhaverde", "Grom Pedra-Viva", "Elara", "Duran Martelo",
	"Kael Vento-Norte", "Mira Cinzenta", "Borin", "Sylas", "Rhea do Ermo", "Thalia", "Ulfar", "Nyra",
]

## [id, label, framing]
const CATEGORIES := [
	["identity", "Identidade / Identity", "full"],
	["face", "Rosto / Face", "face"],
	["hair", "Cabelo / Hair", "head"],
	["body", "Corpo / Body", "body"],
	["outfit", "Vestuário / Clothing", "full"],
	["class", "Classe / Class", "full"],
]
const CATEGORY_HINTS := {
	"identity": "Nome, origem e tipo corporal. / Name, origin and body type.",
	"face": "Pele, olhos e traços do rosto. / Skin, eyes and facial features.",
	"hair": "Penteado, cor e barba. / Hairstyle, color and beard.",
	"body": "Altura e compleição. / Height and build.",
	"outfit": "Roupa inicial e cor do tecido. / Starting clothes and cloth dye.",
	"class": "Papel no grupo e equipamento inicial. / Party role and starting gear.",
}
const FIELD_LABELS := {
	"race": "Raça / Race",
	"body_type": "Tipo corporal / Body type",
	"class": "Classe / Class",
	"skin": "Tom de pele / Skin tone",
	"outfit": "Cor do tecido / Cloth dye",
	"starter_shirt": "Parte de cima / Top",
	"starter_pants": "Calça / Pants",
	"starter_boots": "Calçado / Footwear",
	"hair": "Penteado / Hairstyle",
	"hair_color": "Cor do cabelo / Hair color",
	"beard": "Barba / Beard",
	"eyebrows": "Sobrancelhas / Eyebrows",
	"eyes": "Formato dos olhos / Eye shape",
	"eye_color": "Cor dos olhos / Eye color",
	"ears": "Orelhas / Ears",
	"nose": "Nariz / Nose",
	"mouth": "Boca / Mouth",
}
const PAGE_FIELDS := {
	"identity": ["race", "body_type"],
	"face": ["skin", "eyes", "eye_color", "eyebrows", "ears", "nose", "mouth"],
	"hair": ["hair", "hair_color", "beard"],
	"body": [],
	"outfit": ["outfit", "starter_shirt", "starter_pants", "starter_boots"],
	"class": [],
}
const SWATCH_FIELDS := ["skin", "hair_color", "eye_color", "outfit"]
const CLASS_ROLES := {
	"guardian": "Linha de frente com espada e escudo / Front line with sword and shield",
	"arcanist": "Magia à distância e controle / Ranged magic and control",
	"ranger": "Arco, armadilhas e mobilidade / Bow, traps and mobility",
	"druid": "Transforma-se em bichos e cura o grupo / Shapeshifts into beasts and heals the party",
	"necromancer": "Maldições, dano contínuo e exército de mortos-vivos / Curses, DoT and undead minions",
}
const ARMOR_PREVIEW := [
	["0", "Sem armadura / No armor"],
	["1", "Couro / Leather"],
	["2", "Ferro / Iron"],
	["3", "Rúnica / Runic"],
]

@onready var _avatar: Avatar = %CharacterAvatar
@onready var _camera: Camera3D = %PreviewCamera
@onready var _viewer: Control = %Viewer
@onready var _frame: SubViewportContainer = %ViewportFrame
@onready var _panel: PanelContainer = %ControlsPanel

var name_input: LineEdit
var dice_button: Button

var _pickers: Dictionary = {}       # field -> OptionButton (the data, also when shown as swatches)
var _swatch_rows: Dictionary = {}   # field -> HFlowContainer
var _swatch_names: Dictionary = {}  # field -> Label with the chosen color name
var _morph_sliders: Dictionary = {}
var _morph_values: Dictionary = {}
var _morph_rows: Dictionary = {}
var _tab_buttons: Dictionary = {}
var _pages: Dictionary = {}
var _class_cards: Dictionary = {}
var _active_tab := "identity"
var _mode := "edit"
var _editable := true
var _info: Label
var _race_perk: Label
var _morph_note: Label
var _preset_picker: OptionButton
var _armor_picker: OptionButton
var _gear_buttons: Dictionary = {}
var _gear_mode := "class"
var _status_chip: Label
var _art_notes: Dictionary = {}     # field -> Label telling which GLB is still missing
var _scroll: ScrollContainer
var _edit_box: VBoxContainer
var _summary_box: VBoxContainer
var _step_label: Label
var _title: Label
var _subtitle: Label
var _back_button: Button
var _next_button: Button
var _session_text := ""
var _summary_editable := true

var _dragging := false
var _spin := 0.0
var _zoom := 1.0
var _cam_target := Vector3(0, 0.85, 0)
var _cam_dist := 4.4
var _cam_snap := true


func _ready() -> void:
	_setup_studio()
	_build_viewer_overlay()
	_build_panel()
	for field: String in FIELD_LABELS:
		if not _pickers.has(field):
			push_warning("Field without a control: " + field)
	_set_tab("identity")
	_update_preview()
	_sync_preview_state()
	var locale := get_node_or_null("/root/GameLocale")
	if locale != null:
		locale.language_changed.connect(func(_lang: String) -> void: _update_preview())


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		_sync_preview_state()


func _sync_preview_state() -> void:
	var preview := get_node_or_null("Viewer/ViewportFrame/Preview") as SubViewport
	if preview == null:
		return
	var shown := is_visible_in_tree()
	preview.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if shown else SubViewport.UPDATE_DISABLED
	preview.process_mode = Node.PROCESS_MODE_INHERIT if shown else Node.PROCESS_MODE_DISABLED


# --- Public API (used by the lobby flow and the tests) --------------------------

func get_profile() -> Dictionary:
	var profile := {}
	for field: String in _pickers:
		var picker: OptionButton = _pickers[field]
		profile[field] = picker.get_selected_metadata()
	var morphs := {}
	for key: String in _morph_sliders:
		morphs[key] = (_morph_sliders[key] as HSlider).value
	profile["morphs"] = morphs
	return Catalog.normalize(profile)


func set_profile(requested: Dictionary) -> void:
	var norm := Catalog.normalize(requested)
	for field: String in _pickers:
		_select_meta(_pickers[field], norm[field])
	var morphs: Dictionary = norm.get("morphs", {})
	for key: String in _morph_sliders:
		var slider: HSlider = _morph_sliders[key]
		slider.set_value_no_signal(float(morphs.get(key, Catalog.MORPH_SPECS[key]["default"])))
		_update_morph_label(key, slider.value)
	_update_preview()


func set_editable(editable: bool) -> void:
	_editable = editable
	for picker: OptionButton in _pickers.values():
		picker.disabled = not editable
	for slider: HSlider in _morph_sliders.values():
		slider.editable = editable and not slider.has_meta("missing_shape")
	for row: Control in _swatch_rows.values():
		for b: Button in row.get_children():
			b.disabled = not editable
	for card: Button in _class_cards.values():
		card.disabled = not editable
	if _preset_picker != null:
		_preset_picker.disabled = not editable
	if name_input != null:
		name_input.editable = editable
	if _next_button != null:
		_next_button.disabled = not editable and _mode == "edit"
	if _mode == "summary" and _next_button != null:
		_next_button.disabled = not editable
	if _back_button != null:
		_back_button.disabled = not editable


## "edit": category controls; "summary": the confirmation step.
func set_mode(mode: String) -> void:
	_mode = mode
	_edit_box.visible = mode == "edit"
	_summary_box.visible = mode == "summary"
	if mode == "summary":
		_step_label.text = "Passo 3 de 3 / Step 3 of 3"
		_title.text = "Confirmar personagem / Confirm character"
		_subtitle.text = "Confira tudo antes de partir. / Check everything before you set out."
		_back_button.text = "Editar personagem / Edit character" if _summary_editable else "Voltar / Back"
		_next_button.text = "Iniciar aventura / Start adventure"
		_frame_for("full")
		_rebuild_summary()
	else:
		_step_label.text = "Passo 2 de 3 / Step 2 of 3"
		_title.text = "Criar personagem / Create character"
		_back_button.text = "Voltar / Back"
		_next_button.text = "Continuar / Continue"
		_set_tab(_active_tab)
	_next_button.disabled = not _editable


## Text of the match being started, shown on the confirmation step.
func set_session_text(text: String, editable_character := true) -> void:
	_session_text = text
	_summary_editable = editable_character
	if _mode == "summary":
		set_mode("summary")


func focus_first() -> void:
	if _mode == "summary":
		_next_button.grab_focus()
	elif _tab_buttons.has(_active_tab):
		(_tab_buttons[_active_tab] as Button).grab_focus()


# --- Studio viewer --------------------------------------------------------------

func _setup_studio() -> void:
	var world := _camera.get_parent()
	var key := world.get_node("KeyLight") as DirectionalLight3D
	var fill := world.get_node("FillLight") as DirectionalLight3D
	var rim := world.get_node("RimLight") as DirectionalLight3D
	# The character faces -Z. Key from the front-left and above, a cool fill
	# from the front-right, a warm rim from behind to separate the silhouette.
	_aim_light(key, Vector3(-2.2, 3.2, -3.0))
	_aim_light(fill, Vector3(3.0, 1.0, -2.4))
	_aim_light(rim, Vector3(1.6, 2.4, 3.2))
	# Soft studio look: no hard self-shadows across the face.
	key.shadow_enabled = false
	key.light_energy = 0.92
	fill.light_energy = 0.42
	rim.light_energy = 0.75
	_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	_frame.focus_mode = Control.FOCUS_NONE
	_frame.gui_input.connect(_on_viewer_input)


func _aim_light(light: DirectionalLight3D, from: Vector3) -> void:
	light.position = from
	light.look_at(Vector3(0, 0.9, 0), Vector3.UP)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if absf(_spin) > 0.001 and not _dragging:
		_avatar.rotate_y(_spin * delta)
		_spin = move_toward(_spin, 0.0, delta * 9.0)
	var stick := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	if absf(stick) > 0.2:
		_avatar.rotate_y(stick * delta * 2.6)
	var triggers := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
	if absf(triggers) > 0.2:
		_zoom = clampf(_zoom * (1.0 - triggers * delta * 1.2), 0.45, 1.5)
	_update_camera(delta)


var _framing := "full"


func _frame_for(framing: String) -> void:
	if framing != _framing:
		_zoom = 1.0
	_framing = framing


## Top of the character (head, hair or hat) and head height, measured from
## the visible meshes and the head bone of the model in use, so the framing
## follows race, body type, height and headgear.
var _measure_timer := 0.0
var _top := 1.9
var _head := 1.4


func _measure(delta: float) -> void:
	_measure_timer -= delta
	if _measure_timer > 0.0:
		return
	_measure_timer = 0.25
	var visual := _avatar.get_node_or_null("ModularHero")
	if visual == null or not visual.visible:
		return
	var top := -INF
	for mi: MeshInstance3D in _visible_meshes(visual):
		var box := mi.global_transform * mi.get_aabb()
		top = maxf(top, box.end.y)
	if top > 0.3:
		_top = top - _avatar.global_position.y
	var skel := visual.get("skeleton") as Skeleton3D
	if skel != null:
		var idx := skel.find_bone("head")
		if idx < 0:
			idx = skel.find_bone("Head")
		if idx >= 0:
			_head = (skel.global_transform * skel.get_bone_global_pose(idx)).origin.y - _avatar.global_position.y


func _visible_meshes(node: Node, out: Array[MeshInstance3D] = []) -> Array[MeshInstance3D]:
	if node is MeshInstance3D and (node as MeshInstance3D).is_visible_in_tree() and (node as MeshInstance3D).mesh != null:
		out.append(node)
	for c in node.get_children():
		_visible_meshes(c, out)
	return out


func _update_camera(delta: float) -> void:
	_measure(delta)
	var head := _head
	var top := _top
	var head_size := maxf(top - head, 0.25)
	var target := Vector3.ZERO
	var half := 1.0
	match _framing:
		"face":
			target = Vector3(0, head + head_size * 0.42, 0)
			half = head_size * 0.62
		"head":
			target = Vector3(0, head + head_size * 0.45, 0)
			half = head_size * 0.85
		"body":
			target = Vector3(0, top * 0.47, 0)
			half = top * 0.6
		_:
			# Leaves room for the viewer bar under the feet.
			target = Vector3(0, top * 0.45, 0)
			half = top * 0.68
	var aspect := maxf(_frame.size.x / maxf(_frame.size.y, 1.0), 0.4)
	# Fit vertically, and horizontally on narrow viewers.
	var dist := half / tan(deg_to_rad(FOV * 0.5))
	if aspect < 0.75:
		dist /= aspect / 0.75
	dist *= _zoom
	var k := 1.0 if _cam_snap else 1.0 - exp(-delta * 7.0)
	_cam_snap = false
	_cam_target = _cam_target.lerp(target, k)
	_cam_dist = lerpf(_cam_dist, dist, k)
	var yaw := deg_to_rad(-14.0)
	var pitch := deg_to_rad(5.0 if _framing in ["face", "head"] else 9.0)
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch)) * _cam_dist
	_camera.fov = FOV
	_camera.position = _cam_target + offset
	_camera.look_at(_cam_target, Vector3.UP)


func _on_viewer_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_step_zoom(0.9)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_step_zoom(1.11)
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_avatar.rotate_y(mm.relative.x * 0.012)
		_spin = mm.relative.x * 0.6


func _step_zoom(mult: float) -> void:
	_zoom = clampf(_zoom * mult, 0.45, 1.5)


func _reset_view() -> void:
	_zoom = 1.0
	_spin = 0.0
	_avatar.rotation.y = 0.0


func _build_viewer_overlay() -> void:
	# Top-left: basic clothes vs class gear.
	var gear := HBoxContainer.new()
	gear.name = "GearToggle"
	gear.add_theme_constant_override("separation", 0)
	gear.position = Vector2(24, 24)
	_viewer.add_child(gear)
	for spec: Array in [["basic", "Roupa / Clothing"], ["class", "Equipamento / Gear"]]:
		var b := Button.new()
		b.name = "Gear_" + spec[0]
		b.text = spec[1]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(0, 34)
		b.focus_mode = Control.FOCUS_ALL
		b.pressed.connect(_set_gear_mode.bind(spec[0]))
		gear.add_child(b)
		_gear_buttons[spec[0]] = b

	# Top-right: placeholder-art notice, with the missing files as tooltip.
	_status_chip = Style.label("", 13, Style.WARN)
	_status_chip.name = "AssetStatusChip"
	_status_chip.mouse_filter = Control.MOUSE_FILTER_STOP
	_status_chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status_chip.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_status_chip.offset_left = -360
	_status_chip.offset_right = -24
	_status_chip.offset_top = 72
	_status_chip.offset_bottom = 94
	_viewer.add_child(_status_chip)

	# Bottom: rotate, zoom, reframe + a short hint.
	var pill := PanelContainer.new()
	pill.name = "ViewerBarBackground"
	pill.add_theme_stylebox_override("panel", Style.box(Color(0.03, 0.04, 0.04, 0.62), Color(0, 0, 0, 0), 0, 10, 6))
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	pill.offset_top = -92
	pill.offset_bottom = -40
	pill.offset_left = -184
	pill.offset_right = 184
	_viewer.add_child(pill)
	var bar := HBoxContainer.new()
	bar.name = "ViewerBar"
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 6)
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bar.offset_top = -86
	bar.offset_bottom = -46
	bar.offset_left = -170
	bar.offset_right = 170
	_viewer.add_child(bar)
	var rot_l := _icon_button("RotateLeft", "rotate_left", "Girar à esquerda / Rotate left")
	rot_l.pressed.connect(func() -> void: _avatar.rotate_y(TAU / 8.0))
	var rot_r := _icon_button("RotateRight", "rotate_right", "Girar à direita / Rotate right")
	rot_r.pressed.connect(func() -> void: _avatar.rotate_y(-TAU / 8.0))
	var zoom_out := _icon_button("ZoomOut", "zoom_out", "Afastar / Zoom out")
	zoom_out.pressed.connect(_step_zoom.bind(1.15))
	var zoom_in := _icon_button("ZoomIn", "zoom_in", "Aproximar / Zoom in")
	zoom_in.pressed.connect(_step_zoom.bind(0.87))
	var reset := Style.button("Centralizar / Recenter", "ghost", 38)
	reset.name = "ResetView"
	reset.add_theme_font_size_override("font_size", 13)
	reset.pressed.connect(_reset_view)
	for c: Control in [rot_l, rot_r, _gap(14), zoom_out, zoom_in, _gap(14), reset]:
		bar.add_child(c)
	for b: Button in [rot_l, rot_r]:
		b.owner = self
		b.unique_name_in_owner = true

	var hint := Style.label("Arraste para girar · Role para aproximar / Drag to rotate · Scroll to zoom", 12, Style.MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hint.offset_top = -36
	hint.offset_bottom = -18
	hint.offset_left = -300
	hint.offset_right = 300
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewer.add_child(hint)
	_style_gear_buttons()


func _icon_button(node_name: String, icon: String, tip: String) -> Button:
	var b := Style.button("", "secondary", 38)
	b.name = node_name
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(40, 38)
	var ic := LobbyArt.Icon.new(icon, 20.0, Style.TEXT_SOFT)
	ic.size_flags_vertical = Control.SIZE_FILL
	b.add_child(ic)
	ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ic.offset_left = 9
	ic.offset_right = -9
	ic.offset_top = 8
	ic.offset_bottom = -8
	return b


func _gap(w: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, 0)
	return c


func _set_gear_mode(mode: String) -> void:
	_gear_mode = mode
	_style_gear_buttons()
	_apply_gear_preview()


func _style_gear_buttons() -> void:
	var first := true
	for key: String in _gear_buttons:
		var b: Button = _gear_buttons[key]
		var active := key == _gear_mode
		b.set_pressed_no_signal(active)
		var normal := Style.box(Style.GOLD if active else Color(0.06, 0.08, 0.075, 0.82), Style.GOLD if active else Style.LINE_STRONG, 1, 0, 8)
		normal.content_margin_left = 16
		normal.content_margin_right = 16
		normal.corner_radius_top_left = 6 if first else 0
		normal.corner_radius_bottom_left = 6 if first else 0
		normal.corner_radius_top_right = 0 if first else 6
		normal.corner_radius_bottom_right = 0 if first else 6
		var hover := normal.duplicate() as StyleBoxFlat
		if not active:
			hover.bg_color = Style.RAISED_HOVER
		var focus := normal.duplicate() as StyleBoxFlat
		focus.border_color = Style.GOLD_BRIGHT
		focus.set_border_width_all(2)
		for pair: Array in [["normal", normal], ["pressed", normal], ["hover", hover], ["hover_pressed", hover], ["focus", focus]]:
			b.add_theme_stylebox_override(pair[0], pair[1])
		var fc := Style.ON_GOLD if active else Style.TEXT_SOFT
		for k: String in ["font_color", "font_pressed_color", "font_hover_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(k, fc)
		b.add_theme_font_size_override("font_size", 13)
		first = false


func _apply_gear_preview() -> void:
	var visual := _avatar.get_node_or_null("ModularHero")
	var tier := int(_armor_picker.get_selected_metadata()) if _armor_picker != null else 0
	if _gear_mode == "basic":
		_avatar.set_class_gear_enabled(false)
		_avatar.set_armor_tier(0)
	else:
		_avatar.set_class_gear_enabled(true)
		_avatar.set_armor_tier(tier)
	if visual != null:
		visual.call("set_class_gear_enabled", _gear_mode != "basic")


# --- Controls panel -------------------------------------------------------------

func _build_panel() -> void:
	var panel_style := Style.box(Color("#211d18"), Color(0, 0, 0, 0), 0, 0, 0)
	panel_style.border_color = Style.LINE
	panel_style.border_width_left = 1
	panel_style.content_margin_left = 28
	panel_style.content_margin_right = 28
	panel_style.content_margin_top = 66
	panel_style.content_margin_bottom = 26
	_panel.add_theme_stylebox_override("panel", panel_style)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	_panel.add_child(root)

	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 2)
	root.add_child(header)
	_step_label = Style.caption("Passo 2 de 3 / Step 2 of 3")
	header.add_child(_step_label)
	_title = Style.label("Criar personagem / Create character", 32, Style.TEXT, true)
	header.add_child(_title)
	_subtitle = Style.label("", 14, Style.MUTED)
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(_subtitle)

	_edit_box = VBoxContainer.new()
	_edit_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_edit_box.add_theme_constant_override("separation", 0)
	root.add_child(_edit_box)

	var tabs := GridContainer.new()
	tabs.columns = 3
	tabs.name = "CategoryTabs"
	tabs.add_theme_constant_override("h_separation", 6)
	tabs.add_theme_constant_override("v_separation", 4)
	_edit_box.add_child(tabs)
	for spec: Array in CATEGORIES:
		var b := Button.new()
		b.name = String(spec[0]).capitalize() + "Tab"
		var tile := AtlasTexture.new()
		tile.atlas = preload("res://assets/ui/art/character_tabs.png")
		var index := _tab_buttons.size()
		tile.region = Rect2((index % 3) * 96, floori(index / 3.0) * 96, 96, 96)
		b.icon = tile
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_constant_override("icon_max_width", 22)
		b.text = spec[1]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_ALL
		b.pressed.connect(_set_tab.bind(spec[0]))
		tabs.add_child(b)
		_tab_buttons[spec[0]] = b
	_edit_box.add_child(Style.separator())

	_scroll = ScrollContainer.new()
	_scroll.name = "PageScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_edit_box.add_child(_scroll)
	var pages := MarginContainer.new()
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pages.add_theme_constant_override("margin_top", 18)
	pages.add_theme_constant_override("margin_right", 14)
	pages.add_theme_constant_override("margin_bottom", 8)
	_scroll.add_child(pages)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pages.add_child(stack)
	for spec: Array in CATEGORIES:
		var page := VBoxContainer.new()
		page.name = String(spec[0]).capitalize() + "Page"
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.add_theme_constant_override("separation", 14)
		stack.add_child(page)
		_pages[spec[0]] = page

	_build_identity_page(_pages["identity"])
	for field: String in PAGE_FIELDS["face"]:
		_add_field(_pages["face"], field)
	_add_morph_group(_pages["face"], "face", "Ajustes do rosto / Face tuning")
	for field: String in PAGE_FIELDS["hair"]:
		_add_field(_pages["hair"], field)
	_add_morph_group(_pages["body"], "body", "Compleição / Build")
	for field: String in PAGE_FIELDS["outfit"]:
		_add_field(_pages["outfit"], field)
	_build_armor_preview(_pages["outfit"])
	_build_class_page(_pages["class"])

	_summary_box = VBoxContainer.new()
	_summary_box.name = "Summary"
	_summary_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_summary_box.add_theme_constant_override("separation", 14)
	_summary_box.visible = false
	root.add_child(_summary_box)

	root.add_child(Style.separator())
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	root.add_child(footer)
	_back_button = Style.button("Voltar / Back", "secondary", 46)
	_back_button.name = "BackButton"
	_back_button.pressed.connect(func() -> void: back_requested.emit())
	footer.add_child(_back_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	_next_button = Style.button("Continuar / Continue", "primary", 46)
	_next_button.name = "NextButton"
	_next_button.custom_minimum_size.x = 200
	_next_button.pressed.connect(_on_next)
	footer.add_child(_next_button)


func _on_next() -> void:
	if _mode == "summary":
		start_requested.emit()
	else:
		continue_requested.emit()


func _build_identity_page(page: VBoxContainer) -> void:
	var block := _field_block("Nome / Name")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	name_input = LineEdit.new()
	name_input.name = "NameInput"
	name_input.text = "Aventureiro"
	name_input.placeholder_text = "Nome do personagem / Character name"
	name_input.max_length = 24
	name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_input.custom_minimum_size = Vector2(0, 42)
	Style.style_field(name_input)
	row.add_child(name_input)
	dice_button = _icon_button("DiceButton", "dice", "Nome aleatório / Random name")
	dice_button.custom_minimum_size = Vector2(44, 42)
	dice_button.pressed.connect(_on_dice)
	row.add_child(dice_button)
	block.add_child(row)
	page.add_child(block)

	_add_field(page, "race")
	_race_perk = Style.label("", 13, Style.TEXT_SOFT)
	_race_perk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	(page.get_child(page.get_child_count() - 1) as VBoxContainer).add_child(_race_perk)
	_add_field(page, "body_type")

	var looks := _field_block("Aparência pronta / Quick looks")
	_preset_picker = OptionButton.new()
	_preset_picker.name = "PresetPicker"
	_preset_picker.custom_minimum_size = Vector2(0, 40)
	_preset_picker.fit_to_longest_item = false
	Style.style_field(_preset_picker)
	_refresh_preset_items()
	_preset_picker.item_selected.connect(_on_preset_selected)
	looks.add_child(_preset_picker)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	for spec: Array in [["RandomizeBtn", "Aleatório / Random", _on_randomize], ["SavePresetBtn", "Salvar aparência / Save look", _on_save_preset], ["ResetMorphsBtn", "Restaurar / Reset", _on_reset_defaults]]:
		var b := Style.button(spec[1], "secondary", 36)
		b.name = spec[0]
		b.add_theme_font_size_override("font_size", 13)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(spec[2])
		actions.add_child(b)
	looks.add_child(actions)
	page.add_child(looks)


func _field_block(caption_text: String) -> VBoxContainer:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 6)
	block.add_child(Style.caption(caption_text))
	return block


## A field as a stepper (‹ dropdown ›) or, for colors, a row of swatches.
func _add_field(page: VBoxContainer, field: String) -> void:
	var block := _field_block(FIELD_LABELS[field])
	block.name = field.capitalize() + "Field"
	var picker := OptionButton.new()
	picker.name = field.capitalize() + "Picker"
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.custom_minimum_size = Vector2(0, 40)
	picker.fit_to_longest_item = false
	Style.style_field(picker)
	var options := Catalog.options(field)
	for option: String in options:
		picker.add_item(options[option])
		picker.set_item_metadata(picker.item_count - 1, option)
	picker.select(0)
	picker.item_selected.connect(_on_field_changed.bind(field))
	_pickers[field] = picker

	if field in SWATCH_FIELDS:
		var head := block.get_child(0) as Label
		block.remove_child(head)
		var line := HBoxContainer.new()
		line.add_child(head)
		var chosen := Style.label("", 13, Style.TEXT_SOFT)
		chosen.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chosen.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_child(chosen)
		block.add_child(line)
		_swatch_names[field] = chosen
		var flow := HFlowContainer.new()
		flow.name = field.capitalize() + "Swatches"
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 8)
		for i in picker.item_count:
			var sw := Button.new()
			sw.custom_minimum_size = Vector2(32, 32)
			sw.focus_mode = Control.FOCUS_ALL
			sw.tooltip_text = picker.get_item_text(i)
			sw.pressed.connect(_on_swatch.bind(field, i))
			flow.add_child(sw)
		block.add_child(flow)
		_swatch_rows[field] = flow
		picker.visible = false
		block.add_child(picker)
	else:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var prev := _step_button("‹", picker, -1)
		var next := _step_button("›", picker, 1)
		row.add_child(prev)
		row.add_child(picker)
		row.add_child(next)
		picker.gui_input.connect(_on_picker_key.bind(picker))
		block.add_child(row)
	if field in Catalog.ASSET_FIELDS:
		var note := Style.label("", 12, Style.WARN)
		note.name = field.capitalize() + "ArtNote"
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.visible = false
		block.add_child(note)
		_art_notes[field] = note
	page.add_child(block)


func _step_button(glyph: String, picker: OptionButton, dir: int) -> Button:
	var b := Style.button(glyph, "secondary", 40)
	b.custom_minimum_size = Vector2(38, 40)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(_step_picker.bind(picker, dir))
	return b


func _step_picker(picker: OptionButton, dir: int) -> void:
	if picker.disabled or picker.item_count == 0:
		return
	picker.select(posmod(picker.selected + dir, picker.item_count))
	picker.item_selected.emit(picker.selected)


func _on_picker_key(event: InputEvent, picker: OptionButton) -> void:
	if event.is_action_pressed("ui_left"):
		_step_picker(picker, -1)
		picker.accept_event()
	elif event.is_action_pressed("ui_right"):
		_step_picker(picker, 1)
		picker.accept_event()


func _on_swatch(field: String, index: int) -> void:
	var picker: OptionButton = _pickers[field]
	picker.select(index)
	picker.item_selected.emit(index)


func _on_field_changed(_index: int, field: String) -> void:
	if field == "class":
		_frame_for("full")
	_update_preview()


func _build_armor_preview(page: VBoxContainer) -> void:
	var block := _field_block("Prévia de armadura / Armor preview")
	_armor_picker = OptionButton.new()
	_armor_picker.name = "ArmorPreviewPicker"
	_armor_picker.custom_minimum_size = Vector2(0, 40)
	Style.style_field(_armor_picker)
	for spec: Array in ARMOR_PREVIEW:
		_armor_picker.add_item(spec[1])
		_armor_picker.set_item_metadata(_armor_picker.item_count - 1, spec[0])
	_armor_picker.select(0)
	_armor_picker.item_selected.connect(func(_i: int) -> void:
		if _gear_mode == "basic" and _armor_picker.selected > 0:
			_set_gear_mode("class")
		else:
			_apply_gear_preview())
	block.add_child(_armor_picker)
	var note := Style.label("Só para visualizar: armaduras são fabricadas no jogo. / Preview only: armor is crafted in game.", 12, Style.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	block.add_child(note)
	page.add_child(block)


func _build_class_page(page: VBoxContainer) -> void:
	var picker := OptionButton.new()
	picker.name = "ClassPicker"
	var options := Catalog.options("class")
	for option: String in options:
		picker.add_item(options[option])
		picker.set_item_metadata(picker.item_count - 1, option)
	picker.select(0)
	picker.visible = false
	picker.item_selected.connect(_on_field_changed.bind("class"))
	_pickers["class"] = picker
	page.add_child(picker)

	var grid := GridContainer.new()
	grid.name = "ClassCards"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	page.add_child(grid)
	var i := 0
	for class_id: String in options:
		var card := Button.new()
		card.name = class_id.capitalize() + "Card"
		card.toggle_mode = true
		card.focus_mode = Control.FOCUS_ALL
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(0, 92)
		card.pressed.connect(_on_swatch.bind("class", i))
		var box := VBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override("separation", 4)
		box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		box.offset_left = 14
		box.offset_top = 12
		box.offset_right = -14
		box.offset_bottom = -10
		var title := Style.label(options[class_id], 18, Style.TEXT, true)
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(title)
		var role := Style.label(CLASS_ROLES.get(class_id, ""), 12, Style.MUTED)
		role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		role.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(role)
		card.add_child(box)
		grid.add_child(card)
		_class_cards[class_id] = card
		i += 1

	var details := _field_block("Detalhes da classe / Class details")
	_info = Label.new()
	_info.name = "BuildInfo"
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.add_theme_font_size_override("font_size", 14)
	_info.add_theme_color_override("font_color", Style.TEXT_SOFT)
	_info.add_theme_constant_override("line_spacing", 5)
	details.add_child(_info)
	page.add_child(details)


func _add_morph_group(page: VBoxContainer, category: String, caption_text: String) -> void:
	var block := _field_block(caption_text)
	block.add_theme_constant_override("separation", 10)
	if category == "face":
		_morph_note = Style.label("", 12, Style.WARN)
		_morph_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		block.add_child(_morph_note)
	for key: String in Catalog.MORPH_ORDER:
		var spec: Dictionary = Catalog.MORPH_SPECS[key]
		if spec["category"] != category:
			continue
		var row := HBoxContainer.new()
		row.name = "MorphRow_" + key
		row.add_theme_constant_override("separation", 12)
		var lbl := Style.label(spec["label"], 14, Style.TEXT_SOFT)
		lbl.custom_minimum_size = Vector2(170, 0)
		lbl.clip_text = true
		row.add_child(lbl)
		var slider := HSlider.new()
		slider.name = key.capitalize() + "Slider"
		slider.min_value = float(spec["min"])
		slider.max_value = float(spec["max"])
		slider.step = 0.02
		slider.value = float(spec["default"])
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.custom_minimum_size = Vector2(120, 22)
		slider.focus_mode = Control.FOCUS_ALL
		Style.style_slider(slider)
		row.add_child(slider)
		var val := Style.label("", 13, Style.GOLD_BRIGHT)
		val.custom_minimum_size = Vector2(48, 0)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(val)
		block.add_child(row)
		_morph_rows[key] = row
		_morph_sliders[key] = slider
		_morph_values[key] = val
		_update_morph_label(key, slider.value)
		slider.value_changed.connect(_on_morph_changed.bind(key))
	page.add_child(block)


func _on_morph_changed(value: float, key: String) -> void:
	_update_morph_label(key, value)
	_update_preview()


func _update_morph_label(key: String, value: float) -> void:
	var val_lbl: Label = _morph_values.get(key)
	if val_lbl == null:
		return
	var spec: Dictionary = Catalog.MORPH_SPECS[key]
	if float(spec["min"]) < 0.0:
		val_lbl.text = "%+d" % int(round(value * 100.0))
	else:
		val_lbl.text = "%d%%" % int(round(value * 100.0))


func _set_tab(tab: String) -> void:
	_active_tab = tab
	for key: String in _tab_buttons:
		Style.style_tab(_tab_buttons[key], key == tab)
	for key: String in _pages:
		(_pages[key] as Control).visible = key == tab
	if _scroll != null:
		_scroll.scroll_vertical = 0
	for spec: Array in CATEGORIES:
		if spec[0] == tab:
			_frame_for(spec[2])
	_subtitle.text = CATEGORY_HINTS.get(tab, "")


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _mode != "edit":
		return
	var dir := 0
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_LEFT_SHOULDER:
			dir = -1
		elif event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			dir = 1
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_PAGEUP:
			dir = -1
		elif event.keycode == KEY_PAGEDOWN:
			dir = 1
	if dir != 0:
		var ids: Array = CATEGORIES.map(func(s: Array) -> String: return s[0])
		var next: String = ids[posmod(ids.find(_active_tab) + dir, ids.size())]
		_set_tab(next)
		(_tab_buttons[next] as Button).grab_focus()
		get_viewport().set_input_as_handled()


# --- Presets ----------------------------------------------------------------------

func _refresh_preset_items() -> void:
	_preset_picker.clear()
	_preset_picker.add_item("Escolher… / Choose…")
	_preset_picker.set_item_metadata(0, "")
	for key: String in Catalog.PRESETS:
		_preset_picker.add_item(Catalog.PRESETS[key]["label"])
		_preset_picker.set_item_metadata(_preset_picker.item_count - 1, "builtin:" + key)
	var user_presets := Catalog.load_user_presets()
	for name_key: String in user_presets:
		_preset_picker.add_item("★ " + name_key)
		_preset_picker.set_item_metadata(_preset_picker.item_count - 1, "user:" + name_key)
	_preset_picker.select(0)


func _on_preset_selected(idx: int) -> void:
	var meta := str(_preset_picker.get_item_metadata(idx))
	if meta.begins_with("builtin:"):
		var key := meta.trim_prefix("builtin:")
		if Catalog.PRESETS.has(key):
			set_profile(Catalog.PRESETS[key]["profile"])
	elif meta.begins_with("user:"):
		var saved := Catalog.load_user_presets()
		var ukey := meta.trim_prefix("user:")
		if saved.has(ukey):
			set_profile(saved[ukey])


func _on_randomize() -> void:
	set_profile(Catalog.randomize_profile())


func _on_save_preset() -> void:
	var prof := get_profile()
	var nm := name_input.text.strip_edges()
	if nm.is_empty():
		nm = "%s %s" % [_pick(Catalog.OPTIONS["race"][prof["race"]], 0), _pick(Catalog.OPTIONS["class"][prof["class"]], 0)]
	Catalog.save_user_preset(nm, prof)
	_refresh_preset_items()


func _on_reset_defaults() -> void:
	set_profile({})


func _on_dice() -> void:
	var pick := name_input.text
	while pick == name_input.text:
		pick = RANDOM_NAMES[randi() % RANDOM_NAMES.size()]
	name_input.text = pick


# --- Refresh ----------------------------------------------------------------------

func _update_preview(_index: int = 0) -> void:
	var profile := get_profile()
	_avatar.set_profile(profile)
	_apply_gear_preview()
	_refresh_swatches(profile)
	_refresh_class_cards(profile)
	_refresh_morph_availability()
	_refresh_texts(profile)
	_refresh_asset_status(profile)
	_refresh_art_notes(profile)
	if _mode == "summary":
		_rebuild_summary()


func _refresh_swatches(profile: Dictionary) -> void:
	var tables := {
		"skin": Catalog.ORC_SKIN_COLORS if profile.get("race") == "orc" else Catalog.SKIN_COLORS,
		"hair_color": Catalog.HAIR_COLORS,
		"eye_color": Catalog.EYE_COLORS,
		"outfit": Catalog.OUTFIT_COLORS,
	}
	for field: String in _swatch_rows:
		var picker: OptionButton = _pickers[field]
		var row: HFlowContainer = _swatch_rows[field]
		var table: Dictionary = tables.get(field, {})
		for i in row.get_child_count():
			var sw := row.get_child(i) as Button
			var key := str(picker.get_item_metadata(i))
			var color: Color = table.get(key, Style.RAISED)
			var active := i == picker.selected
			var normal := Style.box(color, Style.GOLD_BRIGHT if active else Color(0, 0, 0, 0.45), 3 if active else 1, 16, 0)
			var hover := normal.duplicate() as StyleBoxFlat
			hover.border_color = Style.GOLD_BRIGHT if active else Style.TEXT_SOFT
			hover.set_border_width_all(3 if active else 2)
			var focus := normal.duplicate() as StyleBoxFlat
			focus.border_color = Color.WHITE
			focus.set_border_width_all(3)
			for pair: Array in [["normal", normal], ["pressed", normal], ["hover", hover], ["hover_pressed", hover], ["focus", focus], ["disabled", normal]]:
				sw.add_theme_stylebox_override(pair[0], pair[1])
		(_swatch_names[field] as Label).text = picker.get_item_text(picker.selected)


func _refresh_class_cards(profile: Dictionary) -> void:
	for class_id: String in _class_cards:
		var card: Button = _class_cards[class_id]
		var active: bool = class_id == profile["class"]
		card.set_pressed_no_signal(active)
		var accent: Color = Style.GOLD
		var normal := Style.box(Style.RAISED if active else Color(0, 0, 0, 0.0), accent if active else Style.LINE, 2 if active else 1, 8, 0)
		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = Style.RAISED_HOVER
		var focus := normal.duplicate() as StyleBoxFlat
		focus.border_color = Style.GOLD_BRIGHT
		focus.set_border_width_all(2)
		for pair: Array in [["normal", normal], ["pressed", normal], ["hover", hover], ["hover_pressed", hover], ["focus", focus], ["disabled", normal]]:
			card.add_theme_stylebox_override(pair[0], pair[1])


## Face sliders only work when the head in use has the matching blend shape.
func _refresh_morph_availability() -> void:
	var visual := _avatar.get_node_or_null("ModularHero")
	var shapes := PackedStringArray()
	if visual != null and visual.visible:
		shapes = visual.call("get_available_blend_shapes")
	var missing := 0
	for key: String in _morph_sliders:
		var slider: HSlider = _morph_sliders[key]
		var needs_shape: bool = Catalog.MORPH_SPECS[key]["category"] == "face"
		var ok := not needs_shape or shapes.has(key) or shapes.has(key + "_pos") or shapes.has(key + "_neg")
		if ok:
			slider.remove_meta("missing_shape")
			slider.tooltip_text = ""
		else:
			slider.set_meta("missing_shape", true)
			slider.tooltip_text = "O modelo atual não tem o blend shape \"%s\". / The current model has no \"%s\" blend shape." % [key, key]
			missing += 1
		slider.editable = ok and _editable
		(_morph_rows[key] as Control).modulate.a = 1.0 if ok else 0.45
	if _morph_note != null:
		_morph_note.visible = missing > 0
		_morph_note.text = "%d ajustes aguardam a cabeça final desta raça (ver docs/ASSETS_NEEDED.md). / %d adjustments await this race's final head (see docs/ASSETS_NEEDED.md)." % [missing, missing]


func _refresh_texts(profile: Dictionary) -> void:
	var perks := GameData.race_perks(profile["race"])
	if _race_perk != null:
		_race_perk.text = str(perks.get("perk", ""))
	if _info == null:
		return
	var kit := GameData.class_kit(profile["class"])
	var health := int(float(kit["max_health"]) + float(perks.get("health_bonus", 0.0)))
	var special := str(kit["special"]["name"])
	var line1 := "Vida %d · Especial: %s / Health %d · Special: %s" % [health, _pick(special, 0), health, _pick(special, 1)]
	var class_perk := str(GameData.class_perks(profile["class"]).get("perk", ""))
	var race_line := "Raça — %s / Race — %s" % [_pick(str(perks["perk"]), 0), _pick(str(perks["perk"]), 1)]
	var class_line := "Classe — %s / Class — %s" % [_pick(class_perk, 0), _pick(class_perk, 1)]
	_info.text = "\n".join([line1, class_line, race_line])


## Counts the pieces of this character still shown with placeholder art.
func _refresh_asset_status(profile: Dictionary) -> void:
	var pending := PackedStringArray()
	if not Assets.has_external_base(profile["race"], profile["body_type"]):
		pending.append(str(Assets.BASES[Assets.base_key(profile["race"], profile["body_type"])]["glb"]).get_file())
	var slots := ["hair", "beard", "eyes", "eyebrows", "starter_shirt", "starter_pants", "starter_boots"]
	for slot: String in slots:
		if not Assets.is_final_art(slot, str(profile.get(slot, ""))):
			pending.append(str(Assets.resolve_item(slot, str(profile[slot]))["glb"]).get_file())
	if _gear_mode == "class":
		var kit: Dictionary = Assets.CLASS_KITS.get(profile["class"], {})
		for slot: String in kit:
			if not Assets.is_final_art(slot, str(kit[slot])):
				pending.append(str(Assets.resolve_item(slot, str(kit[slot]))["glb"]).get_file())
	_status_chip.visible = not pending.is_empty()
	_status_chip.text = "Prévia parcial (%d) / Partial preview (%d)" % [pending.size(), pending.size()]
	_status_chip.tooltip_text = "Faltam / Missing:\n" + "\n".join(pending)


## Says when a choice cannot be seen yet: its GLB is missing and the
## placeholder mesh is shared with other choices (or there is none).
func _refresh_art_notes(profile: Dictionary) -> void:
	for field: String in _art_notes:
		var note: Label = _art_notes[field]
		var id := str(profile.get(field, ""))
		var item := Assets.resolve_item(field, id)
		if item.is_empty() or Assets.is_final_art(field, id):
			note.visible = false
			continue
		note.tooltip_text = str(item["glb"]).get_file()
		var fallback := str(item.get("fallback", ""))
		var twins := PackedStringArray()
		var table := Assets.items(field)
		for other: String in table:
			if other != id and not fallback.is_empty() and str(table[other].get("fallback", "")) == fallback:
				twins.append(other)
		note.visible = fallback.is_empty() or not twins.is_empty()
		if fallback.is_empty():
			note.text = "Indisponível nesta prévia. / Unavailable in this preview."
		else:
			note.text = "Visual provisório. / Placeholder look."


func _rebuild_summary() -> void:
	for c in _summary_box.get_children():
		_summary_box.remove_child(c)
		c.queue_free()
	var profile := get_profile()
	var display_name := name_input.text.strip_edges()
	var heading := Style.label(display_name if not display_name.is_empty() else "—", 30, Style.GOLD_BRIGHT, true)
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_summary_box.add_child(heading)
	var origin := "%s · %s · %s" % [
		_tr_pair(Catalog.OPTIONS["race"][profile["race"]]),
		_tr_pair(Catalog.OPTIONS["body_type"][profile["body_type"]]),
		_tr_pair(Catalog.OPTIONS["class"][profile["class"]]),
	]
	_summary_box.add_child(Style.label(origin, 16, Style.TEXT_SOFT))
	_summary_box.add_child(Style.separator())

	var kit := GameData.class_kit(profile["class"])
	var perks := GameData.race_perks(profile["race"])
	var rows := [
		["Vida / Health", str(int(float(kit["max_health"]) + float(perks.get("health_bonus", 0.0))))],
		["Habilidade especial / Special ability", _tr_pair(str(kit["special"]["name"]))],
		["Bônus de raça / Race bonus", _tr_pair(str(perks.get("perk", "")))],
		["Passiva / Passive", "%s: %s" % [_tr_pair(GameData.Passives.INFO[profile["class"]]["name"]), _tr_pair(GameData.Passives.INFO[profile["class"]]["info"])]],
		["Bônus de classe / Class bonus", _tr_pair(str(GameData.class_perks(profile["class"]).get("perk", "")))],
		["Aparência / Look", "%s, %s · %s" % [
			_tr_pair(Catalog.options("hair")[profile["hair"]]),
			_tr_pair(Catalog.OPTIONS["hair_color"][profile["hair_color"]]).to_lower(),
			_tr_pair(Catalog.options("starter_shirt")[profile["starter_shirt"]])]],
	]
	for row: Array in rows:
		var block := VBoxContainer.new()
		block.add_theme_constant_override("separation", 2)
		block.add_child(Style.caption(row[0]))
		var value := Style.label(row[1], 15, Style.TEXT)
		value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		block.add_child(value)
		_summary_box.add_child(block)
	if not _session_text.is_empty():
		_summary_box.add_child(Style.separator())
		var block := VBoxContainer.new()
		block.add_theme_constant_override("separation", 2)
		block.add_child(Style.caption("Partida / Match"))
		var value := Style.label(_tr_pair(_session_text), 15, Style.TEXT)
		value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		block.add_child(value)
		_summary_box.add_child(block)


func _select_meta(picker: OptionButton, value: Variant) -> void:
	for i in picker.item_count:
		if picker.get_item_metadata(i) == value:
			picker.select(i)
			return


func _pick(pair: String, side: int) -> String:
	return PairTranslation.pick(pair, side)


func _tr_pair(pair: String) -> String:
	var locale := get_node_or_null("/root/GameLocale")
	return locale.call("text", pair) if locale != null else _pick(pair, 0)

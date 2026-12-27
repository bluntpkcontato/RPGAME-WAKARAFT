extends Control
## Passo 2 do início: criação do personagem. O jogador dá um nome e escolhe a
## classe; o herói 3D (created_hero_visual.gd) gira no palco. Sem heróis prontos
## e sem raça por enquanto. O resumo de cada classe (combo, esquiva, especial,
## técnica, caminhos e vantagem fora do combate) vem de GameData / Talents.
##
## Every text is a "Português / English" pair (one language shown at a time).

signal back_requested
signal start_requested
signal hero_changed(hero_id: String)
signal name_changed(text: String)

const GameData = preload("res://scripts/game/game_data.gd")
const Talents = preload("res://scripts/game/talents.gd")
const Style = preload("res://scripts/ui/front_style.gd")
const CreatedHeroVisual = preload("res://scripts/player/created_hero_visual.gd")
const HeroAppearance = preload("res://scripts/player/hero_appearance.gd")
const WoodlandArt = preload("res://scripts/ui/woodland_art.gd")
const LookPanel = preload("res://scripts/ui/look_panel.gd")
const CharacterSave = preload("res://scripts/game/character_save.gd")
const AccountStore = preload("res://scripts/game/account_store.gd")

## Elementos do Arcanista (GameData.STYLE_INFO): textos que mudam com a escolha.
const ELEMENT_TEXT := {
	"ice": {"title": "Arcanista do Gelo / Frost Arcanist"},
	"fire": {
		"title": "Arcanista do Fogo / Fire Arcanist",
		"role": "Dano que queima e se espalha / Burning damage that spreads",
		"basic": "Duas brasas e uma bola de fogo que explode em área. / Two embers, then a fireball that bursts in an area.",
		"special": "Explode as Brasas de todos em volta e os deixa queimando. / Detonates the Ember on everyone around and leaves them burning.",
	},
	"thunder": {
		"title": "Arcanista do Raio / Storm Arcanist",
		"role": "Dano rápido que salta entre inimigos / Fast damage that leaps between enemies",
		"basic": "Duas faíscas velozes e uma esfera elétrica que explode em área. / Two swift sparks, then an electric sphere that bursts in an area.",
		"special": "Estoura as Cargas de todos em volta, mesmo os mais distantes. / Detonates the Charge on everyone around you, even farther away.",
	},
}

## Classes que o jogador pode escolher.
const HEROES := [
	{
		"id": "arcanist", "class": "arcanist",
		"title": "Mago dos Elementos / Elemental Mage",
		"role": "Dano à distância e controle de área / Ranged damage and area control",
		"basic": "Dois raios e um orbe que explode em área. / Two bolts, then an orb that bursts in an area.",
		"dodge": "Lampejo: some e reaparece %s à frente. / Blink: vanish and reappear %s ahead.",
		"special": "Explosão de gelo em volta: dano e lentidão. / Ice burst around you: damage and slow.",
	},
	{
		"id": "guardian", "class": "guardian",
		"title": "Guardião do Escudo / Shield Guardian",
		"role": "Linha de frente, proteção e descanso do grupo / Front line, protection and group rest",
		"basic": "Três golpes de espada em arco; o último empurra. / Three sword strikes in an arc; the last one knocks back.",
		"dodge": "Rolamento com escudo: rola %s para a frente. / Shield roll: tumble %s forward.",
		"special": "Provoca os inimigos próximos, causa dano e dá guarda. / Taunts nearby enemies, deals damage and grants guard.",
	},
	{
		"id": "ranger", "class": "ranger",
		"title": "Patrulheira das Trilhas / Trail Ranger",
		"role": "Dano à distância, armadilhas e rastreio / Ranged damage, traps and tracking",
		"basic": "Duas flechas e uma rajada de três em leque. / Two arrows, then a fan of three.",
		"dodge": "Rolamento: rola %s e prepara o Disparo de Retorno. / Roll: tumble %s and ready the Return Shot.",
		"special": "Armadilha no chão: prende e fere quem pisar. / Ground trap: roots and wounds whoever steps on it.",
	},
	{
		"id": "druid", "class": "druid",
		"title": "Druida Metamorfo / Shapeshifter Druid",
		"role": "Vira bicho e cura o grupo / Shapeshifts and heals the party",
		"basic": "Garras de perto: uma mão, a outra e as duas juntas, empurrando. / Claws up close: one hand, the other, then both, pushing back.",
		"dodge": "Rolamento: rola %s para escapar. / Roll: tumble %s out of danger.",
		"special": "Bosque Vital: cura %s por segundo por %s em volta. / Living Grove: heals %s per second for %s around you.",
	},
	{
		"id": "necromancer", "class": "necromancer",
		"title": "Senhor das Ossadas / Bone Lord",
		"role": "Dano contínuo, maldições e exército de lacaios / Damage over time, curses and undead minions",
		"basic": "Dois projéteis sombrios e um pulso pútrido que aplica Decomposição em área. / Two shadow bolts, then a putrid pulse applying Decay in an area.",
		"dodge": "Lampejo Sombrio: some nas sombras e reaparece %s à frente. / Shadow Blink: vanish in shadows and reappear %s ahead.",
		"special": "Peste Necrótica: espalha corrupção, dano contínuo e lentidão em área. / Necrotic Plague: spreads corruption, damage over time and slow in an area.",
	},
]

## Estilo inicial escolhido ("" = o da classe). Vai no perfil e no save novo.
var style := ""
var _elements: HBoxContainer
var _element_buttons := {}
var name_input: LineEdit
var look_panel: PanelContainer
var _look: Dictionary = {}

var _selected := "guardian"
var _editable := true
var _cards: Dictionary = {}
var _name: Label
var _hero3d: Node3D
const FRONT_TURN := PI + 0.30   # 3/4 de frente para a câmera
var _auto_spin := false          # parado de frente; arraste ou ◀ ▶ para girar
var _dragging := false
var _spin_button: Button
var _title: Label
var _role: Label
var _stats: VBoxContainer
var _abilities: VBoxContainer
var _paths: VBoxContainer
var _perk: Label
var _passive: Label
var _session: Label
var _back_button: Button
var _start_button: Button
var _saved_box: VBoxContainer
var _saved_row: HFlowContainer
var _details_box: VBoxContainer
var _saved_toggle: Button
var _account_dir := AccountStore.DIR


func set_account_dir(dir: String) -> void:
	_account_dir = dir


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	select_hero(_selected)
	visibility_changed.connect(_refresh_saved_characters)
	_refresh_saved_characters()


# --- Public API ------------------------------------------------------------------

## Só as classes que podem ser escolhidas agora (GameData.HIDDEN_CLASSES fica de fora).
func heroes() -> Array:
	return HEROES.filter(func(hero: Dictionary) -> bool: return not hero["class"] in GameData.HIDDEN_CLASSES)


func selected_hero() -> Dictionary:
	return _hero(_selected)


## Selects a hero by its class (used to restore a saved world's character).
func select_class(class_id: String) -> void:
	for hero: Dictionary in heroes():
		if hero["class"] == class_id:
			select_hero(hero["id"])
			return


func select_hero(id: String) -> void:
	if _hero(id).is_empty():
		return
	if _selected != id:
		style = ""
	_selected = id
	if _name == null:
		return
	var hero := _show_element()
	if not AccountStore.active_username.is_empty():
		var acc_rec := AccountStore.get_character(AccountStore.active_username, str(hero["class"]), _account_dir)
		if not acc_rec.is_empty():
			var cname := str(acc_rec.get("name", ""))
			if name_input != null and not cname.is_empty():
				name_input.text = cname
				name_changed.emit(cname)
			var app: Variant = acc_rec.get("appearance", {})
			if app is Dictionary and not (app as Dictionary).is_empty():
				_look = (app as Dictionary).duplicate(true)
				if look_panel != null:
					look_panel.call("set_look", _look)
	_show_class(str(hero["class"]))
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	for key: String in _cards:
		_style_card(_cards[key], key == id)
	if focused != null and focused in _cards.values() and focused != _cards[id]:
		(_cards[id] as Button).grab_focus()
	_name.text = str(GameData.class_kit(hero["class"])["name"])
	_fill_stats(hero)
	_fill_abilities(hero)
	_fill_paths(hero)
	var passive: Dictionary = GameData.Passives.INFO[hero["class"]]
	_passive.text = "%s\n%s" % [passive["name"], passive["info"]]
	_perk.text = str(GameData.class_perks(hero["class"]).get("perk", ""))
	hero_changed.emit(id)


## Elemento inicial do Arcanista (dá para trocar depois, na fogueira).
func select_element(element: String) -> void:
	style = element
	var hero := _show_element()
	_show_class(str(hero["class"]))
	_fill_abilities(hero)


## Botões e textos do elemento atual; devolve o herói já com os textos dele.
func _show_element() -> Dictionary:
	var hero := _hero(_selected)
	style = GameData.clean_style(str(hero["class"]), style)
	hero = hero.merged(ELEMENT_TEXT.get(style, {}), true)
	_elements.visible = str(hero["class"]) == "arcanist"
	for key: String in _element_buttons:
		var on := key == style
		var tint: Color = GameData.STYLE_INFO[key]["color"]
		var button: Button = _element_buttons[key]
		for state: String in ["normal", "hover", "pressed", "focus"]:
			button.add_theme_stylebox_override(state, Style.box(Color(tint, 0.24 if on else 0.05), tint if on or state != "normal" else Style.LINE, 2 if on else 1, 6, 8))
		button.add_theme_color_override("font_color", Style.TEXT if on else Style.MUTED)
	_title.text = hero["title"]
	_role.text = hero["role"]
	_role.visible = str(hero["class"]) == "arcanist"
	return hero


## O herói do palco segura o equipamento da classe escolhida.
func _show_class(class_id: String) -> void:
	if _look.is_empty():
		_look = HeroAppearance.load_saved().get("appearance", HeroAppearance.defaults())
	if _hero3d != null:
		_hero3d.call("apply_profile", {"class": class_id, "appearance": _look})
		_hero3d.call("set_style", GameData.clean_style(class_id, style))


## Aparência escolhida: vale na hora no boneco e fica salva para a partida.
func _on_look_changed(look: Dictionary) -> void:
	_look = look.duplicate()
	_show_class(str(_hero(_selected).get("class", "guardian")))
	HeroAppearance.save(_look, name_input.text if name_input != null else "", str(_hero(_selected).get("class", "guardian")))


func set_session_text(text: String) -> void:
	_session.text = text


func set_editable(editable: bool) -> void:
	_editable = editable
	for card: Button in _cards.values():
		card.disabled = not editable
	_start_button.disabled = not editable
	_back_button.disabled = not editable


func focus_first() -> void:
	(_cards[_selected] as Button).grab_focus()


# --- Turntable ---------------------------------------------------------------------

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _hero3d != null and _auto_spin and not _dragging:
		_hero3d.rotation.y += delta * 0.6


func _on_stage_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			if mb.pressed:
				_set_auto_spin(false)
			accept_event()
	elif event is InputEventMouseMotion and _dragging and _hero3d != null:
		_hero3d.rotation.y += (event as InputEventMouseMotion).relative.x * 0.012
		accept_event()


func turn_hero(amount: float) -> void:
	_set_auto_spin(false)
	if _hero3d != null:
		_hero3d.rotation.y = FRONT_TURN if is_zero_approx(amount) else _hero3d.rotation.y + amount


func _set_auto_spin(on: bool) -> void:
	_auto_spin = on
	if _spin_button != null:
		_spin_button.text = "Girar sozinho: %s" % ("sim" if on else "não")


func _refresh_saved_characters() -> void:
	if _saved_box == null or _saved_row == null:
		return
	for child in _saved_row.get_children():
		child.queue_free()
	if not AccountStore.active_username.is_empty():
		var chars := AccountStore.list_characters(AccountStore.active_username, _account_dir)
		_saved_toggle.visible = true
		_saved_box.hide()
		for hero: Dictionary in heroes():
			var cid := str(hero["class"])
			var cname_cls := str(GameData.CLASSES[cid]["name"]).split(" / ")[0]
			if chars.has(cid):
				var rec: Dictionary = chars[cid]
				var cname := str(rec.get("name", ""))
				var lvl := maxi(int(rec.get("level", 1)), 1)
				var btn := Style.button("%s: %s · Nv %d" % [cname_cls, cname, lvl], "secondary", 32)
				btn.pressed.connect(_apply_saved_character.bind(rec))
				_saved_row.add_child(btn)
			else:
				var btn := Style.button("%s: Vaga livre (Novo)" % cname_cls, "secondary", 32)
				btn.modulate = Color(0.75, 0.78, 0.76)
				btn.pressed.connect(select_class.bind(cid))
				_saved_row.add_child(btn)
		return
	var saved := CharacterSave.list_characters()
	_saved_toggle.visible = not saved.is_empty()
	_saved_box.hide()
	for rec: Dictionary in saved:
		var cname := str(rec.get("name", ""))
		var lvl := maxi(int(rec.get("level", 1)), 1)
		var btn := Style.button("%s · Nv %d" % [cname, lvl], "secondary", 32)
		btn.pressed.connect(_apply_saved_character.bind(rec))
		_saved_row.add_child(btn)


func _apply_saved_character(rec: Dictionary) -> void:
	var cname := str(rec.get("name", ""))
	if not cname.is_empty():
		name_input.text = cname
		name_changed.emit(cname)
	var cls := str(rec.get("class", ""))
	if not cls.is_empty():
		select_class(cls)
	var app: Variant = rec.get("appearance", {})
	if app is Dictionary and not (app as Dictionary).is_empty():
		_look = (app as Dictionary).duplicate(true)
		if look_panel != null:
			look_panel.call("set_look", _look)
		_on_look_changed(_look)


func _hero(id: String) -> Dictionary:
	for hero: Dictionary in heroes():
		if hero["id"] == id:
			return hero
	return {}


# --- Summary text ------------------------------------------------------------------

## "4,5 m / 4.5 m" style number pairs are not possible inside one pair string, so
## numbers are written with a plain dot in both languages only when needed.
static func _num(value: float) -> String:
	return str(int(value)) if is_equal_approx(value, roundf(value)) else "%.1f" % value


func _fill_stats(hero: Dictionary) -> void:
	for child in _stats.get_children():
		child.queue_free()
	var kit := GameData.class_kit(hero["class"])
	var basic: Dictionary = kit["basic"]
	var reach := "Corpo a corpo / Melee" if basic["type"] == "melee" else "%s m" % _num(float(basic["range"]))
	if hero["class"] == "druid":      # garras num botão, espinhos no outro
		reach = "Perto e %s / Melee and %s" % [reach, reach]
	_stats.add_child(_stat("Vida / Health", _num(float(kit["max_health"])), float(kit["max_health"]) / 150.0))
	_stats.add_child(_stat("Velocidade / Speed", _num(float(kit["speed"])), (float(kit["speed"]) - 4.0) / 1.5))
	_stats.add_child(_stat("Alcance / Reach", reach, 0.25 if basic["type"] == "melee" else float(basic["range"]) / 14.0))


func _stat(title: String, value: String, fill: float) -> Control:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 4)
	var head := HBoxContainer.new()
	var t := Style.caption(title)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(Style.label(value, 14, Style.TEXT))
	box.add_child(head)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 6)
	bar.max_value = 1.0
	bar.value = clampf(fill, 0.08, 1.0)
	bar.add_theme_stylebox_override("background", Style.box(Style.FIELD, Style.LINE, 1, 3, 0))
	bar.add_theme_stylebox_override("fill", Style.box(Style.GOLD, Color(0, 0, 0, 0), 0, 3, 0))
	box.add_child(bar)
	return box


func _fill_abilities(hero: Dictionary) -> void:
	for child in _abilities.get_children():
		child.queue_free()
	var kit := GameData.class_kit(hero["class"], style)
	var dodge: Dictionary = kit["dodge"]
	var special: Dictionary = kit["special"]
	var technique: Dictionary = GameData.technique(hero["class"], style)
	var dist := "%s m" % _num(float(dodge["distance"]))
	var dodge_text := str(hero["dodge"]) % [dist, dist]
	var special_text := str(hero["special"])
	if special.get("id") == "grove":
		var hps := _num(float(special["heal_per_second"]))
		var secs := "%s s" % _num(float(special["duration"]))
		special_text = special_text % [hps, secs, hps, secs]
	_abilities.add_child(_ability("Esq.", "Ataque / Attack", hero["basic"], "Combo de 3 / 3-hit combo"))
	_abilities.add_child(_ability("Shift", "Esquiva / Dodge", dodge_text,
		"%d cargas · %s s / %d charges · %s s" % [int(dodge["charges"]), _num(float(dodge["recharge"])), int(dodge["charges"]), _num(float(dodge["recharge"]))]))
	if hero["class"] == "guardian":
		_abilities.add_child(_ability("Dir.", "Escudo / Shield", "Segure para bloquear; dois cliques rápidos aparam e desequilibram o inimigo. Às vezes o escudo defende um golpe sozinho. / Hold to block; a quick double click parries and staggers the enemy. Sometimes the shield stops a blow on its own.",
			"Bloqueio 40% ou mais · defesa automática 15% ou mais / Block 40% or more · auto-block 15% or more"))
	else:
		var key := GameData.Basics.key_of(style)
		var second := GameData.Basics.entry(key, GameData.Basics.START[key][1])
		_abilities.add_child(_ability("Dir.", str(second["name"]), str(second["info"]), "Escolha outros golpes na fogueira / Pick other attacks by a campfire"))
	_abilities.add_child(_ability("Q", str(special["name"]), special_text, "%s s" % _num(float(special["cooldown"]))))
	if not technique.is_empty():
		_abilities.add_child(_ability("T", str(technique["name"]), str(technique["info"]), "%s s" % _num(float(technique["cooldown"]))))


func _ability(key: String, title: String, text: String, note: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(52, 0)
	badge.add_theme_stylebox_override("panel", Style.box(Style.RAISED, Style.LINE_STRONG, 1, 6, 4))
	var k := Style.label(key, 13, Style.GOLD_BRIGHT)
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	k.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(k)
	row.add_child(badge)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 1)
	var head := HBoxContainer.new()
	var name_label := Style.label(title, 14, Style.GOLD_BRIGHT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	head.add_child(Style.label(note, 12, Style.MUTED))
	col.add_child(head)
	var body := Style.label(text, 12, Style.TEXT_SOFT)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(body)
	row.add_child(col)
	return row


func _fill_paths(hero: Dictionary) -> void:
	for child in _paths.get_children():
		child.queue_free()
	var tree: Dictionary = Talents.TREES.get(hero["class"], {})
	for branch: Dictionary in tree.get("branches", []):
		var chip := PanelContainer.new()
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.add_theme_stylebox_override("panel", Style.box(Color(0.06, 0.08, 0.075, 0.9), Style.LINE, 1, 6, 8))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.add_child(Style.label(str(branch["name"]), 14, Style.TEXT))
		var role := Style.label(str(branch["role"]), 12, Style.MUTED)
		role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(role)
		chip.add_child(col)
		_paths.add_child(chip)


# --- Layout ------------------------------------------------------------------------

func _build() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	margin.add_child(page)

	var top := VBoxContainer.new()
	top.add_theme_constant_override("separation", 2)
	top.add_child(Style.label("Crie seu personagem / Create your character", 30, Style.GOLD_BRIGHT, true))
	page.add_child(top)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	page.add_child(body)

	# Left: big turning portrait and the hero cards.
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(400, 0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 12)
	body.add_child(left)
	var stage := PanelContainer.new()
	stage.name = "Stage"
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.add_theme_stylebox_override("panel", Style.box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 0, 0))
	left.add_child(stage)
	# Herói 3D girando num estúdio próprio (mesma luz do criador de aparência).
	var holder := SubViewportContainer.new()
	holder.name = "Stage3D"
	holder.stretch = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(holder)
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	holder.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.36, 0.34, 0.3)
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.15
	sun.rotation_degrees = Vector3(-40, -30, 0)
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 26.0
	cam.position = Vector3(0, 1.1, 5.1)
	vp.add_child(cam)
	cam.look_at_from_position(cam.position, Vector3(0, 0.98, 0))
	_hero3d = CreatedHeroVisual.new()
	_hero3d.name = "Hero3D"
	_hero3d.set("in_world", false)
	_hero3d.rotation.y = FRONT_TURN
	vp.add_child(_hero3d)
	stage.mouse_filter = Control.MOUSE_FILTER_STOP
	stage.mouse_default_cursor_shape = Control.CURSOR_DRAG
	stage.tooltip_text = "Arraste para girar o personagem"
	stage.gui_input.connect(_on_stage_input)
	var turn_row := HBoxContainer.new()
	turn_row.name = "TurnRow"
	turn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	turn_row.size_flags_vertical = Control.SIZE_SHRINK_END
	turn_row.add_theme_constant_override("separation", 6)
	left.add_child(turn_row)
	for spec: Array in [["◀", -PI / 4.0], ["Frente", 0.0], ["▶", PI / 4.0]]:
		var turn := Style.button(str(spec[0]), "secondary", 32)
		Style.style_chip(turn)
		turn.custom_minimum_size.x = 44 if str(spec[0]).length() == 1 else 74
		turn.pressed.connect(turn_hero.bind(float(spec[1])))
		turn_row.add_child(turn)
	_spin_button = Style.button("", "secondary", 30)
	Style.style_chip(_spin_button)
	_spin_button.pressed.connect(func() -> void: _set_auto_spin(not _auto_spin))
	turn_row.add_child(_spin_button)
	_set_auto_spin(false)
	_show_class(str(_hero(_selected).get("class", "")))

	var cards := VBoxContainer.new()
	cards.add_theme_constant_override("separation", 8)
	# Class cards are attached to the identity column below.
	for hero: Dictionary in heroes():
		cards.add_child(_card(hero))

	# Meio: criador de aparência (sem raça).
	look_panel = LookPanel.new()
	look_panel.name = "LookPanel"
	look_panel.custom_minimum_size = Vector2(340, 0)
	look_panel.call("set_look", _look.duplicate() if not _look.is_empty() else HeroAppearance.load_saved().get("appearance", HeroAppearance.defaults()))
	look_panel.connect("look_changed", _on_look_changed)
	look_panel.connect("tab_selected", _frame_appearance.bind(cam))
	body.add_child(look_panel)
	# Open on the full-body view; selecting face or hair zooms the camera in.
	look_panel.call("_select_tab", 2)

	# Right: who they are and what they do.
	var info := PanelContainer.new()
	info.custom_minimum_size.x = 310
	info.add_theme_stylebox_override("panel", Style.sanctuary_panel(18))
	body.add_child(info)
	body.move_child(info, 0)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	info.add_child(scroll)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_right", 14)
	scroll.add_child(pad)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 7)
	pad.add_child(col)
	col.add_child(Style.caption("Nome do personagem / Character name"))
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	col.add_child(name_row)
	name_input = LineEdit.new()
	name_input.name = "NameField"
	name_input.placeholder_text = "Aventureiro"
	name_input.max_length = 20
	name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_input.custom_minimum_size = Vector2(0, 42)
	name_input.add_theme_font_size_override("font_size", 18)
	name_input.text_changed.connect(func(t: String) -> void: name_changed.emit(t))
	name_row.add_child(name_input)
	var gm_btn := Style.button("Conta GM / GM", "secondary", 42)
	gm_btn.name = "GmButton"
	gm_btn.tooltip_text = "Entra no nível máximo com todas as missões concluídas, áreas, marcos, pedras, montarias, armaduras e armas liberados / Max level with all quests done, areas, waystones, stones, mounts, armor sets and weapons unlocked"
	gm_btn.pressed.connect(func() -> void:
		name_input.text = "GM"
		name_changed.emit("GM"))
	name_row.add_child(gm_btn)
	gm_btn.text = "GM"
	Style.style_chip(gm_btn)
	Style.style_field(name_input)
	col.add_child(Style.separator())
	col.add_child(Style.caption("Classe / Class"))
	col.add_child(cards)
	_saved_box = VBoxContainer.new()
	_saved_box.add_theme_constant_override("separation", 4)
	_saved_toggle = Style.button("Personagens salvos / Saved characters", "ghost", 30)
	_saved_toggle.pressed.connect(func() -> void: _saved_box.visible = not _saved_box.visible)
	col.add_child(_saved_toggle)
	col.add_child(_saved_box)
	_saved_box.hide()
	_saved_row = HFlowContainer.new()
	_saved_row.add_theme_constant_override("h_separation", 6)
	_saved_row.add_theme_constant_override("v_separation", 6)
	_saved_box.add_child(_saved_row)
	col.add_child(Style.separator())
	_name = Style.label("", 30, Style.GOLD_BRIGHT, true)
	_name.name = "HeroName"
	col.add_child(_name)
	_name.hide()
	var sub := VBoxContainer.new()
	sub.add_theme_constant_override("separation", 10)
	_title = Style.label("", 15, Style.TEXT)
	sub.add_child(_title)
	_title.hide()
	_role = Style.label("", 13, Style.MUTED)
	_role.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_role.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.add_child(_role)
	col.add_child(sub)
	_elements = HBoxContainer.new()
	_elements.name = "Elements"
	_elements.add_theme_constant_override("separation", 8)
	col.add_child(_elements)
	for key: String in GameData.CLASS_STYLES["arcanist"]:
		var pick := Style.button(str(GameData.STYLE_INFO[key]["name"]), "secondary", 38)
		pick.name = "Element_" + key
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.tooltip_text = str(GameData.STYLE_INFO[key]["role"])
		pick.pressed.connect(select_element.bind(key))
		_elements.add_child(pick)
		_element_buttons[key] = pick
	_stats = VBoxContainer.new()
	_stats.add_theme_constant_override("separation", 8)
	var details := Style.button("Detalhes da classe / Class details", "secondary", 34)
	col.add_child(details)
	_details_box = VBoxContainer.new()
	_details_box.hide()
	col.add_child(_details_box)
	details.pressed.connect(func() -> void: _details_box.visible = not _details_box.visible)
	_details_box.add_child(_stats)
	_details_box.add_child(Style.caption("Passiva / Passive"))
	_passive = Style.label("", 13, Style.TEXT_SOFT)
	_passive.name = "Passive"
	_passive.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details_box.add_child(_passive)
	var perk_row := VBoxContainer.new()
	perk_row.add_theme_constant_override("separation", 10)
	var perk_cap := Style.caption("Fora do combate / Outside combat")
	perk_cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	perk_row.add_child(perk_cap)
	_perk = Style.label("", 13, Style.TEXT_SOFT)
	_perk.name = "Perk"
	_perk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_perk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	perk_row.add_child(_perk)
	_details_box.add_child(perk_row)
	col.add_child(Style.separator())
	_details_box.add_child(Style.caption("Habilidades / Abilities"))
	_abilities = VBoxContainer.new()
	_abilities.name = "Abilities"
	_abilities.add_theme_constant_override("separation", 5)
	_details_box.add_child(_abilities)
	_details_box.add_child(Style.caption("Caminhos no nível 5 / Paths at level 5"))
	_paths = VBoxContainer.new()
	_paths.add_theme_constant_override("separation", 8)
	_details_box.add_child(_paths)

	# Bottom: the match and the buttons.
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	page.add_child(bar)
	_session = Style.label("", 13, Style.MUTED)
	_session.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_session.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(_session)
	_back_button = Style.button("Voltar / Back", "secondary", 48)
	_back_button.name = "BackButton"
	_back_button.custom_minimum_size.x = 150
	_back_button.pressed.connect(func() -> void: back_requested.emit())
	bar.add_child(_back_button)
	bar.move_child(_back_button, 0)
	_start_button = Style.button("Iniciar aventura / Start adventure", "primary", 48)
	_start_button.name = "StartButton"
	_start_button.custom_minimum_size.x = 260
	_start_button.pressed.connect(func() -> void: start_requested.emit())
	bar.add_child(_start_button)


func _card(hero: Dictionary) -> Button:
	var card := Button.new()
	card.name = str(hero["id"]).capitalize() + "Card"
	card.toggle_mode = false
	card.custom_minimum_size = Vector2(0, 62)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.focus_mode = Control.FOCUS_ALL
	card.pressed.connect(func() -> void: select_hero(hero["id"]))
	card.set_meta("class_id", str(hero["class"]))
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 12
	row.offset_right = -12
	row.offset_top = 6
	row.offset_bottom = -6
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var crest := TextureRect.new()
	crest.texture = WoodlandArt.class_crest(str(hero["class"]))
	crest.custom_minimum_size = Vector2(34, 34)
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(crest)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 1)
	row.add_child(col)
	var label := Style.label(GameData.class_kit(hero["class"])["name"], 17, Style.TEXT, true)
	label.clip_text = true
	col.add_child(label)
	var role := Style.label(str(hero["role"]), 11, Style.TEXT_SOFT)
	role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	role.max_lines_visible = 2
	col.add_child(role)
	var star := TextureRect.new()
	star.name = "ActiveStar"
	star.texture = WoodlandArt.four_star_icon(14, Style.GOLD_BRIGHT, Style.INK)
	star.custom_minimum_size = Vector2(14, 14)
	star.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	star.mouse_filter = Control.MOUSE_FILTER_IGNORE
	star.visible = false
	row.add_child(star)
	_cards[hero["id"]] = card
	return card


func _style_card(card: Button, active: bool) -> void:
	var bg := Color("#361513", 0.96) if active else Color("#1c1511", 0.88)
	var border := Style.GOLD if active else Style.LINE
	var normal := Style.box(bg, border, 2 if active else 1, 4, 0)
	if active:
		normal.border_width_left = 4
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.10)
	hover.border_color = Style.GOLD_BRIGHT if active else Style.LINE_STRONG
	var focus := normal.duplicate() as StyleBoxFlat
	focus.border_color = Style.GOLD_BRIGHT
	for pair: Array in [["normal", normal], ["hover", hover], ["pressed", hover], ["hover_pressed", hover], ["disabled", normal], ["focus", focus]]:
		card.add_theme_stylebox_override(pair[0], pair[1])
	var star := card.find_child("ActiveStar", true, false) as Control
	if star != null:
		star.visible = active


func _frame_appearance(tab: String, camera: Camera3D) -> void:
	if tab in ["rosto", "cabelo", "ajustes"]:
		turn_hero(0.0)
		camera.look_at_from_position(Vector3(0, 1.67, 1.95), Vector3(0, 1.55, 0))
	else:
		camera.look_at_from_position(Vector3(0, 1.1, 5.1), Vector3(0, 0.98, 0))


func _stage_box() -> StyleBoxTexture:
	# Dark vignette with a soft warm ground glow under the hero.
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.16, 0.15, 0.11, 0.95))
	gradient.set_color(1, Color(0.035, 0.045, 0.042, 0.95))
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.85)
	tex.fill_to = Vector2(1.05, 0.1)
	var box := StyleBoxTexture.new()
	box.texture = tex
	box.set_content_margin_all(16)
	box.content_margin_bottom = 10
	return box

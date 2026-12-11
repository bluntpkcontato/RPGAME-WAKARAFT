extends Control
## Step 2 of the front-end: pick one of the ready heroes instead of building a
## character. Each hero is a fixed class (with its painted sprite), a short lore
## and a summary of what it does: combo, dodge, special, technique, subclasses
## and its perk outside combat. Numbers come from GameData / Talents so the
## summary follows the balance tables.
##
## Every text is a "Português / English" pair (one language shown at a time).

signal back_requested
signal start_requested
signal hero_changed(hero_id: String)

const GameData = preload("res://scripts/game/game_data.gd")
const Talents = preload("res://scripts/game/talents.gd")
const Style = preload("res://scripts/ui/front_style.gd")

const SPRITES := "res://assets/characters/sprites/%s/%s_%s.png"
const ATLAS := "res://assets/characters/sprites/%s/%s_atlas.json"
const PORTRAITS := "res://assets/characters/portraits/%s.png"
## Screen pixels per art pixel in the fallback portrait and on the small cards.
const PORTRAIT_ZOOM := 3.0
const CARD_ZOOM := 1.0
## Column order of the atlases: S, SW, W, NW, N, NE, E, SE. The turntable shows
## them in this order of columns so the hero turns clockwise on screen.
const TURN_ORDER := [0, 7, 6, 5, 4, 3, 2, 1]

## Ready heroes (the druid is Bjorn Rotarson; his files keep the id "druid").
const HEROES := [
	{
		"id": "runa", "class": "arcanist", "race": "human",
		"name": "Runa Hrafnsdottir",
		"title": "Arcanista do Gelo / Frost Arcanist",
		"role": "Dano à distância e controle de área / Ranged damage and area control",
		"lore": "Filha de uma vidente do norte, Runa ouviu os primeiros ecos na noite em que as fendas se abriram no Ermo. Aprendeu a prender o frio num cristal pálido e a cruzar o espaço num lampejo. Segue as fendas para descobrir o que as chama, e cada essência que recolhe a deixa mais perto da resposta. / Daughter of a northern seer, Runa heard the first echoes on the night the rifts tore open across the Wilds. She learned to bind the cold in a pale crystal and to cross space in a blink. She follows the rifts to learn what calls them, and every essence she gathers brings her closer to the answer.",
		"basic": "Dois raios e um orbe que explode em área. / Two bolts, then an orb that bursts in an area.",
		"dodge": "Lampejo: some e reaparece %s à frente. / Blink: vanish and reappear %s ahead.",
		"special": "Explosão de gelo em volta: dano e lentidão. / Ice burst around you: damage and slow.",
	},
	{
		"id": "haldor", "class": "guardian", "race": "human",
		"name": "Haldor Jarnskjold",
		"title": "Guardião do Escudo / Shield Guardian",
		"role": "Linha de frente, proteção e construção / Front line, protection and building",
		"lore": "Ferreiro de uma aldeia que o Ermo engoliu numa única noite, Haldor ergueu o escudo de ferro e nunca mais o baixou. Onde ele finca as estacas nasce um refúgio, e enquanto ele estiver de pé a fogueira não se apaga. Fala pouco, ri alto e é sempre o último a dormir. / A smith from a village the Wilds swallowed in a single night, Haldor raised his iron shield and never lowered it again. Where he drives his stakes a refuge grows, and while he stands the hearth fire does not go out. He speaks little, laughs loud and is always the last to sleep.",
		"basic": "Três golpes de espada em arco; o último empurra. / Three sword strikes in an arc; the last one knocks back.",
		"dodge": "Rolamento com escudo: rola %s para a frente. / Shield roll: tumble %s forward.",
		"special": "Provoca os inimigos próximos, causa dano e dá guarda. / Taunts nearby enemies, deals damage and grants guard.",
	},
	{
		"id": "sigrid", "class": "ranger", "race": "human",
		"name": "Sigrid Ulfsdottir",
		"title": "Patrulheira das Trilhas / Trail Ranger",
		"role": "Dano à distância, armadilhas e rastreio / Ranged damage, traps and tracking",
		"lore": "Sigrid cresceu guiando caravanas pelas trilhas que ninguém mais ousava cruzar. Quando o Ermo engoliu as estradas, ela não voltou para casa: amarrou as tranças, encheu a aljava e passou a caçar o que caça os viajantes. Lê pegadas na lama como quem lê um livro e nunca erra a mesma flecha duas vezes. / Sigrid grew up guiding caravans along trails no one else dared to cross. When the Wilds swallowed the roads she did not go home: she tied back her braids, filled her quiver and began hunting what hunts travellers. She reads tracks in the mud like a book and never misses the same arrow twice.",
		"basic": "Duas flechas e uma rajada de três em leque. / Two arrows, then a fan of three.",
		"dodge": "Rolamento: rola %s e prepara o Disparo de Retorno. / Roll: tumble %s and ready the Return Shot.",
		"special": "Armadilha no chão: prende e fere quem pisar. / Ground trap: roots and wounds whoever steps on it.",
	},
	{
		"id": "druid", "class": "druid", "race": "human",
		"name": "Bjorn Rotarson",
		"title": "Druida dos Espíritos / Spirit Druid",
		"role": "Cura, apoio e espíritos da floresta / Healing, support and forest spirits",
		"lore": "Criado entre raízes e musgo, Bjorn fala com a floresta, e a floresta responde. Quando o Ermo adoeceu, os espíritos antigos o escolheram: o lobo corre ao seu lado e, nas piores noites, o urso desperta. Ele cura o que a escuridão fere e faz brotar comida da terra cansada. / Raised among roots and moss, Bjorn speaks to the forest, and the forest answers. When the Wilds fell sick, the old spirits chose him: the wolf runs at his side and, on the worst nights, the bear awakens. He mends what the dark wounds and coaxes food from the tired earth.",
		"basic": "Três espinhos; o último dispara dois e cura você ao acertar. / Three thorns; the last fires two and heals you on hit.",
		"dodge": "Rolamento: rola %s para escapar. / Roll: tumble %s out of danger.",
		"special": "Bosque Vital: cura %s por segundo por %s em volta. / Living Grove: heals %s per second for %s around you.",
	},
]

var name_input: LineEdit

var _selected := "runa"
var _editable := true
var _cards: Dictionary = {}
var _portrait: TextureRect
var _hd_portrait: TextureRect
var _preview_caption: Label
var _spirit: TextureRect
var _spirit_caption: Label
var _turn_clock := 0.0
var _portraits_cache: Dictionary = {}
var _name: Label
var _title: Label
var _role: Label
var _lore: Label
var _stats: HBoxContainer
var _abilities: VBoxContainer
var _paths: HBoxContainer
var _perk: Label
var _session: Label
var _back_button: Button
var _start_button: Button
var _textures: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	select_hero(_selected)


# --- Public API ------------------------------------------------------------------

func heroes() -> Array:
	return HEROES


func selected_hero() -> Dictionary:
	return _hero(_selected)


## Selects a hero by its class (used to restore a saved world's character).
func select_class(class_id: String) -> void:
	for hero: Dictionary in HEROES:
		if hero["class"] == class_id:
			select_hero(hero["id"])
			return


func select_hero(id: String) -> void:
	if _hero(id).is_empty():
		return
	_selected = id
	if _name == null:
		return
	var hero := _hero(id)
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	for key: String in _cards:
		_style_card(_cards[key], key == id)
	if focused != null and focused in _cards.values() and focused != _cards[id]:
		(_cards[id] as Button).grab_focus()
	_name.text = hero["name"]
	_title.text = hero["title"]
	_role.text = hero["role"]
	_lore.text = hero["lore"]
	_fill_stats(hero)
	_fill_abilities(hero)
	_fill_paths(hero)
	_perk.text = str(GameData.class_perks(hero["class"]).get("perk", ""))
	var has_hd := _portrait_hd(id) != null
	_hd_portrait.visible = has_hd
	_hd_portrait.texture = _portrait_hd(id) if has_hd else null
	_preview_caption.visible = has_hd
	var meta := _meta(id)
	var cell: Array = meta.get("cell", [132, 96])
	if has_hd:
		# Show the live 1x in-game pixel sprite turning in the bottom-left corner,
		# while the crisp HD illustration owns the center stage.
		_portrait.anchor_left = 0.0
		_portrait.anchor_right = 0.0
		_portrait.anchor_top = 1.0
		_portrait.anchor_bottom = 1.0
		_portrait.offset_left = 4.0
		_portrait.offset_right = 4.0 + float(cell[0])
		_portrait.offset_bottom = -20.0
		_portrait.offset_top = _portrait.offset_bottom - float(cell[1])
	else:
		# Fallback: 3x pixel sprite centered on the stage floor.
		var size := Vector2(float(cell[0]), float(cell[1])) * PORTRAIT_ZOOM
		_portrait.anchor_left = 0.5
		_portrait.anchor_right = 0.5
		_portrait.anchor_top = 1.0
		_portrait.anchor_bottom = 1.0
		_portrait.offset_left = -size.x * 0.5
		_portrait.offset_right = size.x * 0.5
		_portrait.offset_bottom = -26.0 + (float(cell[1]) - float(meta.get("baseline", 88))) * PORTRAIT_ZOOM - 8.0 * PORTRAIT_ZOOM
		_portrait.offset_top = _portrait.offset_bottom - size.y
	_turn_clock = 0.0
	_spirit.visible = id == "druid" and ResourceLoader.exists(SPRITES % ["wolf", "wolf", "walk"])
	_spirit_caption.visible = _spirit.visible
	_update_portrait()
	hero_changed.emit(id)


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
	_turn_clock += delta
	_update_portrait()


func _update_portrait() -> void:
	var step := int(_turn_clock / 0.9) % TURN_ORDER.size()
	_portrait.texture = _frame(_selected, "idle", int(TURN_ORDER[step]), 0)
	if _spirit.visible:
		# The wolf trots beside the druid, seen from the side (E column).
		_spirit.texture = _frame("wolf", "walk", 6, int(_turn_clock * 5.0) % 2)


## One cell of an atlas as an AtlasTexture (cached).
func _frame(hero: String, pose: String, column: int, row: int) -> Texture2D:
	var key := "%s/%s/%d/%d" % [hero, pose, column, row]
	if _textures.has(key):
		return _textures[key]
	var path := SPRITES % [hero, hero, pose]
	if not ResourceLoader.exists(path):
		return null
	var meta := _meta(hero)
	var cell: Array = meta.get("cell", [132, 96])
	var atlas := AtlasTexture.new()
	atlas.atlas = load(path)
	atlas.region = Rect2(column * float(cell[0]), row * float(cell[1]), float(cell[0]), float(cell[1]))
	_textures[key] = atlas
	return atlas


func _portrait_hd(hero: String) -> Texture2D:
	if _portraits_cache.has(hero):
		return _portraits_cache[hero]
	var path := PORTRAITS % hero
	var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_portraits_cache[hero] = tex
	return tex


## The front idle frame cut to the same 80x80 window above the feet, so every
## card shows its hero at the game's pixel scale.
func _face(hero: String) -> Texture2D:
	var full := _frame(hero, "idle", 0, 0) as AtlasTexture
	if full == null:
		return null
	var meta := _meta(hero)
	var base := float(meta.get("baseline", 88))
	var face := AtlasTexture.new()
	face.atlas = full.atlas
	face.region = Rect2(full.region.position.x + full.region.size.x * 0.5 - 40.0, base - 79.0, 80.0, 80.0)
	return face


func _meta(hero: String) -> Dictionary:
	var path := ATLAS % [hero, hero]
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _hero(id: String) -> Dictionary:
	for hero: Dictionary in HEROES:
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
	var kit := GameData.class_kit(hero["class"])
	var dodge: Dictionary = kit["dodge"]
	var special: Dictionary = kit["special"]
	var technique: Dictionary = GameData.TECHNIQUES.get(hero["class"], {})
	var dist := "%s m" % _num(float(dodge["distance"]))
	var dodge_text := str(hero["dodge"]) % [dist, dist]
	var special_text := str(hero["special"])
	if special.get("id") == "grove":
		var hps := _num(float(special["heal_per_second"]))
		var secs := "%s s" % _num(float(special["duration"]))
		special_text = special_text % [hps, secs, hps, secs]
	_abilities.add_child(_ability("J", "Ataque / Attack", hero["basic"], "Combo de 3 / 3-hit combo"))
	_abilities.add_child(_ability("Shift", "Esquiva / Dodge", dodge_text,
		"%d cargas · %s s / %d charges · %s s" % [int(dodge["charges"]), _num(float(dodge["recharge"])), int(dodge["charges"]), _num(float(dodge["recharge"]))]))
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
	top.add_child(Style.caption("Passo 2 de 2 · Herói / Step 2 of 2 · Hero"))
	top.add_child(Style.label("Escolha seu herói / Choose your hero", 30, Style.GOLD_BRIGHT, true))
	page.add_child(top)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	page.add_child(body)

	# Left: big turning portrait and the hero cards.
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(440, 0)
	left.size_flags_stretch_ratio = 0.0
	left.add_theme_constant_override("separation", 12)
	body.add_child(left)
	var stage := PanelContainer.new()
	stage.name = "Stage"
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.add_theme_stylebox_override("panel", _stage_box())
	left.add_child(stage)
	# Hero centred on the stage floor; the druid's wolf trots in the corner.
	var stage_area := Control.new()
	stage_area.clip_contents = true
	stage_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(stage_area)
	var floor_glow := TextureRect.new()
	floor_glow.texture = _floor_texture()
	floor_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	floor_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	floor_glow.anchor_left = 0.5
	floor_glow.anchor_right = 0.5
	floor_glow.anchor_top = 1.0
	floor_glow.anchor_bottom = 1.0
	floor_glow.offset_left = -150
	floor_glow.offset_right = 150
	floor_glow.offset_top = -68
	floor_glow.offset_bottom = -6
	stage_area.add_child(floor_glow)
	_hd_portrait = TextureRect.new()
	_hd_portrait.name = "PortraitHD"
	_hd_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_hd_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hd_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_hd_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hd_portrait.anchor_left = 0.0
	_hd_portrait.anchor_right = 1.0
	_hd_portrait.anchor_top = 0.0
	_hd_portrait.anchor_bottom = 1.0
	_hd_portrait.offset_left = 18
	_hd_portrait.offset_right = -18
	_hd_portrait.offset_top = 10
	_hd_portrait.offset_bottom = -28
	stage_area.add_child(_hd_portrait)
	_portrait = _sprite_rect("Portrait")
	_portrait.anchor_left = 0.5
	_portrait.anchor_right = 0.5
	_portrait.anchor_top = 1.0
	_portrait.anchor_bottom = 1.0
	stage_area.add_child(_portrait)
	_preview_caption = Style.label("Em jogo / In-game", 12, Style.MUTED)
	_preview_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_caption.anchor_left = 0.0
	_preview_caption.anchor_right = 0.0
	_preview_caption.anchor_top = 1.0
	_preview_caption.anchor_bottom = 1.0
	_preview_caption.offset_left = 4
	_preview_caption.offset_right = 136
	_preview_caption.offset_top = -22
	stage_area.add_child(_preview_caption)
	_spirit = _sprite_rect("Spirit")
	_spirit.modulate = Color(1, 1, 1, 0.92)
	_spirit.anchor_left = 1.0
	_spirit.anchor_right = 1.0
	_spirit.anchor_top = 1.0
	_spirit.anchor_bottom = 1.0
	_spirit.offset_left = -190
	_spirit.offset_right = 2
	_spirit.offset_top = -158
	_spirit.offset_bottom = -18
	stage_area.add_child(_spirit)
	_spirit_caption = Style.label("Lobo Espiritual / Spirit Wolf", 12, Style.MUTED)
	_spirit_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_spirit_caption.anchor_left = 1.0
	_spirit_caption.anchor_right = 1.0
	_spirit_caption.anchor_top = 1.0
	_spirit_caption.anchor_bottom = 1.0
	_spirit_caption.offset_left = -190
	_spirit_caption.offset_top = -22
	stage_area.add_child(_spirit_caption)

	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 10)
	left.add_child(cards)
	for hero: Dictionary in HEROES:
		cards.add_child(_card(hero))

	# Right: who they are and what they do.
	var info := PanelContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_stylebox_override("panel", Style.box(Color(0.05, 0.065, 0.06, 0.92), Style.LINE, 1, 10, 22))
	body.add_child(info)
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
	_name = Style.label("", 30, Style.GOLD_BRIGHT, true)
	_name.name = "HeroName"
	col.add_child(_name)
	var sub := HBoxContainer.new()
	sub.add_theme_constant_override("separation", 10)
	_title = Style.label("", 15, Style.TEXT)
	sub.add_child(_title)
	_role = Style.label("", 13, Style.MUTED)
	_role.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_role.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_role.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub.add_child(_role)
	col.add_child(sub)
	_lore = Style.label("", 13, Style.TEXT_SOFT)
	_lore.name = "Lore"
	_lore.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_lore)
	_stats = HBoxContainer.new()
	_stats.add_theme_constant_override("separation", 18)
	col.add_child(_stats)
	var perk_row := HBoxContainer.new()
	perk_row.add_theme_constant_override("separation", 10)
	var perk_cap := Style.caption("Fora do combate / Outside combat")
	perk_cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	perk_row.add_child(perk_cap)
	_perk = Style.label("", 13, Style.TEXT_SOFT)
	_perk.name = "Perk"
	_perk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_perk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	perk_row.add_child(_perk)
	col.add_child(perk_row)
	col.add_child(Style.separator())
	col.add_child(Style.caption("Habilidades / Abilities"))
	_abilities = VBoxContainer.new()
	_abilities.name = "Abilities"
	_abilities.add_theme_constant_override("separation", 5)
	col.add_child(_abilities)
	col.add_child(Style.caption("Caminhos no nível 5 / Paths at level 5"))
	_paths = HBoxContainer.new()
	_paths.add_theme_constant_override("separation", 8)
	col.add_child(_paths)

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
	_start_button = Style.button("Iniciar aventura / Start adventure", "primary", 48)
	_start_button.name = "StartButton"
	_start_button.custom_minimum_size.x = 260
	_start_button.pressed.connect(func() -> void: start_requested.emit())
	bar.add_child(_start_button)


func _card(hero: Dictionary) -> Button:
	var card := Button.new()
	card.name = str(hero["id"]).capitalize() + "Card"
	card.toggle_mode = false
	card.custom_minimum_size = Vector2(0, 124)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.focus_mode = Control.FOCUS_ALL
	card.pressed.connect(func() -> void: select_hero(hero["id"]))
	card.focus_entered.connect(func() -> void: select_hero(hero["id"]))
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_END
	col.add_theme_constant_override("separation", 0)
	card.add_child(col)
	var face := _sprite_rect("Face")
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.texture = _face(hero["id"])
	face.custom_minimum_size = Vector2(0, 80)
	face.size_flags_vertical = Control.SIZE_EXPAND_FILL
	face.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	col.add_child(face)
	var first := str(hero["name"]).get_slice(" ", 0)
	var label := Style.label(first, 14, Style.TEXT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(label)
	var role := Style.label(GameData.class_kit(hero["class"])["name"], 11, Style.MUTED)
	role.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(role)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(0, 6)
	col.add_child(pad)
	_cards[hero["id"]] = card
	return card


func _style_card(card: Button, active: bool) -> void:
	var fill := Color(0.11, 0.13, 0.11, 0.96) if active else Color(0.05, 0.065, 0.06, 0.85)
	var line := Style.GOLD if active else Style.LINE
	var normal := Style.box(fill, line, 2 if active else 1, 8, 6)
	var hover := Style.box(fill.lightened(0.06), Style.GOLD_BRIGHT if active else Style.LINE_STRONG, 2 if active else 1, 8, 6)
	card.add_theme_stylebox_override("normal", normal)
	card.add_theme_stylebox_override("hover", hover)
	card.add_theme_stylebox_override("pressed", normal)
	card.add_theme_stylebox_override("disabled", normal)
	card.add_theme_stylebox_override("focus", Style.box(Color(0, 0, 0, 0), Style.GOLD_BRIGHT, 1, 8, 6))


func _floor_texture() -> Texture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.85, 0.7, 0.4, 0.22))
	gradient.set_color(1, Color(0.85, 0.7, 0.4, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 128
	tex.height = 32
	return tex


func _sprite_rect(node_name: String) -> TextureRect:
	var rect := TextureRect.new()
	rect.name = node_name
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return rect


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

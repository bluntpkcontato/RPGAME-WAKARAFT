extends Control
## A árvore de poderes desenhada: atributos nas raízes, tronco, e um galho por
## caminho da classe subindo até o poder máximo. O galho acende na cor da classe
## até onde a pessoa já aprendeu. Só desenha e avisa cliques: as regras ficam em
## talents.gd / attributes.gd e quem manda é o talent_window.gd.

signal picked(kind: String, id: String)
signal looked(kind: String, id: String)

const Talents = preload("res://scripts/game/talents.gd")
const Attributes = preload("res://scripts/game/attributes.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")

const CANVAS := Vector2(716, 478)
const ROW_Y := [330.0, 262.0, 192.0, 122.0, 58.0]
const BRANCH_X := [[185.0, 160.0, 120.0, 150.0, 105.0], [345.0, 330.0, 360.0, 332.0, 348.0], [505.0, 530.0, 570.0, 540.0, 585.0]]
const ATTR_X := [80.0, 212.0, 345.0, 478.0, 610.0]
const ATTR_Y := 434.0
const TRUNK := Vector2(345, 366) # onde os galhos se abrem
const FOOT := Vector2(345, 402) # onde as raízes se abrem
const BARK := Color("#5a3b22")
const BARK_DARK := Color("#1c100a")
const BARK_LIGHT := Color("#8a6038")
const SHORT := {"str": "FOR", "dex": "DES", "con": "CON", "int": "INT", "wis": "SAB"}

## Arte de cada poder: "s:" pasta de poderes, "i:" pasta de itens.
const ART := {
	"bone_plates": "s:necromancer_necro_warrior",
	"bone_wall": "s:necromancer_bone_prison",
	"bonelord": "s:necromancer_necro_mage",
	"dark_pact": "s:necromancer_technique",
	"forgotten_lord": "s:necromancer_forgotten_army",
	"putrid_touch": "s:necromancer_attack",
	"contagion": "s:necromancer_special",
	"plaguebringer": "s:necromancer_plague_nova",
	"mortal_frail": "s:necromancer_crypt_hands",
	"necrotic_collapse": "s:necromancer_bone_detonate",
	"life_siphon": "s:necromancer_soul_drain",
	"dark_harvest": "s:necromancer_basic_skull",
	"soulreaper": "s:necromancer_dodge",
	"shared_shadow": "s:necromancer_soul_spiral",
	"grim_reaper": "s:necromancer_reaper_scythe",
	"steady_aim": "s:ranger_attack", "watchful": "s:ranger_technique", "piercing": "s:ranger_pierce", "volley": "s:ranger_rain", "hawk_eye": "s:druid_technique_eagle",
	"skinning": "i:res_hide", "strong_snare": "i:rope", "hunter": "s:ranger_special", "prey_mark": "s:ranger_markshots", "minefield": "s:ranger_blast",
	"backstab": "i:steel_dagger", "precision": "i:res_eyeball_lens", "smoke": "s:ranger_dodge", "death_mark": "i:res_troll_skull", "execute": "i:venom_blade",
	"iron_skin": "i:iron_armor", "rallying_cry": "s:guardian_technique_dual", "bulwark": "s:guardian_technique", "challenge": "s:guardian_special", "fortress": "i:tower",
	"heavy_blow": "s:guardian_attack", "fury": "s:guardian_onslaught", "avenger": "s:guardian_counter", "battle_shout": "s:guardian_warcry", "judgment": "s:guardian_judgment",
	"steady_hands": "i:campfire", "sharpened_stakes": "s:guardian_dodge", "master_builder": "i:hunter_trophy", "engineer": "s:guardian_block", "citadel": "i:wall",
	"arcane_focus": "s:arcanist_attack", "deep_cold": "s:arcanist_special", "elementalist": "s:arcanist_attack_thunder", "biting_frost": "s:arcanist_spikes", "ice_storm": "s:arcanist_storm",
	"rift_echo": "i:res_rift_shard", "ward_rune": "i:mana_potion", "enchanter": "i:frost_blade", "warding_rune": "s:arcanist_barrier", "runeblade": "i:void_blade",
	"light_step": "s:arcanist_technique", "far_blink": "s:arcanist_beam", "wanderer": "s:arcanist_dodge", "tailwind": "s:arcanist_wave", "space_fold": "s:arcanist_static",
	"sap": "s:druid_special", "herbalism": "i:regen_elixir", "healer": "s:druid_lifebreath", "blessing": "s:druid_gale", "rebirth": "s:druid_form_human",
	"thorns": "s:druid_attack", "hungry_roots": "s:druid_technique", "summoner": "i:res_alpha_fang", "pack": "s:druid_frenzy", "forest_heart": "s:druid_special_bear",
	"thick_hide": "i:pelagem_armor", "claws": "s:druid_attack_tiger", "shifter": "s:druid_form_eagle", "roar": "s:druid_attack_dolphin", "ancient_beast": "s:druid_form_bear",
}

static var _gray := {}

var class_id := ""
var accent := UiTheme.ACCENT
var level := 1
var talents := {}
var nodes := {} # "talent:id" / "attr:id" -> TreeNode


func _init() -> void:
	custom_minimum_size = CANVAS
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func art(id: String) -> Texture2D:
	var ref := str(ART.get(id, ""))
	var path := ("res://assets/ui/skills/%s.png" if ref.begins_with("s:") else "res://assets/ui/icons/%s.png") % ref.substr(2)
	return load(path) if not ref.is_empty() and ResourceLoader.exists(path) else null


## A mesma arte sem cor, para o que ainda está fechado.
static func gray(texture: Texture2D) -> Texture2D:
	if texture == null:
		return null
	var key := texture.resource_path
	if not _gray.has(key):
		var image := texture.get_image()
		if image.is_compressed():
			image.decompress()
		image.clear_mipmaps()
		image.convert(Image.FORMAT_RGBA8)
		image.adjust_bcs(1.0, 1.0, 0.0)
		image.generate_mipmaps()
		_gray[key] = ImageTexture.create_from_image(image)
	return _gray[key]


func build(new_class: String) -> void:
	class_id = new_class
	accent = UiTheme.CLASS_COLORS.get(class_id, UiTheme.ACCENT)
	nodes.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	for i in Attributes.ORDER.size():
		var id: String = Attributes.ORDER[i]
		_add("attr", id, Vector2(ATTR_X[i], ATTR_Y), 25.0)
	var list: Dictionary = Talents.TREES.get(class_id, {}).get("nodes", {})
	for row in range(1, Talents.ROWS + 1):
		for id: String in list:
			if int(list[id]["row"]) == row:
				var big := row == Talents.SUBCLASS_ROW or row == Talents.ROWS
				var node := _add("talent", id, Vector2(BRANCH_X[int(list[id]["branch"])][row - 1], ROW_Y[row - 1]), 27.0 if big else 23.0)
				node.texture = art(id)
				node.texture_gray = gray(node.texture)
				node.max_rank = int(list[id]["max"])
				node.row = row
	queue_redraw()


func _add(kind: String, id: String, at: Vector2, radius: float) -> TreeNode:
	var node := TreeNode.new()
	node.name = kind + "_" + id
	node.kind = kind
	node.radius = radius
	node.accent = accent
	node.size = Vector2.ONE * (radius * 2.0 + 14.0)
	node.position = at - node.size * 0.5
	node.pressed.connect(func() -> void: picked.emit(kind, id))
	node.mouse_entered.connect(func() -> void: looked.emit(kind, id))
	node.focus_entered.connect(func() -> void: looked.emit(kind, id))
	add_child(node)
	nodes[kind + ":" + id] = node
	return node


func update_state(new_level: int, xp: int, new_talents: Dictionary, attrs: Dictionary) -> void:
	level = new_level
	talents = new_talents
	var chosen := Talents.subclass_branch(class_id, talents)
	for key: String in nodes:
		var node: TreeNode = nodes[key]
		var id := key.get_slice(":", 1)
		if node.kind == "attr":
			node.rank = int(attrs.get(id, 0))
			node.max_rank = Attributes.MAX_RANK
			node.title = SHORT[id]
			node.primary = Attributes.PRIMARY.get(class_id, "") == id
			node.open = Attributes.problem(level, attrs, id).is_empty()
		else:
			node.rank = int(talents.get(id, 0))
			node.open = Talents.learn_problem(class_id, xp, talents, id).is_empty()
			var data := Talents.node(class_id, id)
			var branch := int(data["branch"])
			var needed := Talents.next_rank_level(data, node.rank)
			node.need_level = needed if level < needed else 0
			node.closed = node.row >= Talents.SUBCLASS_ROW and chosen >= 0 and chosen != branch
		node.queue_redraw()
	queue_redraw()


func select(kind: String, id: String) -> void:
	for key: String in nodes:
		var node: TreeNode = nodes[key]
		node.selected = key == kind + ":" + id
		node.queue_redraw()


func _row_rank(branch: int, row: int) -> int:
	return Talents._row_points(class_id, talents, branch, row)


func _draw() -> void:
	var small := UiTheme.label_font()
	# Copa e chão: manchas suaves atrás do desenho.
	for i in 9:
		draw_circle(Vector2(345, 190), 330.0 - i * 34.0, Color(accent, 0.012))
	# Alturas de nível, na margem.
	for r in Talents.ROWS:
		var open: bool = level >= int(Talents.ROW_LEVELS[r])
		var tint := UiTheme.TEXT if open else Color(UiTheme.TEXT_MUTED, 0.75)
		draw_string(small, Vector2(2, ROW_Y[r] + 5), "NV %d" % Talents.ROW_LEVELS[r], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tint)
		if r == Talents.SUBCLASS_ROW - 1:
			draw_string(small, Vector2(2, ROW_Y[r] + 20), "SUBCLASSE", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(accent, 0.9))
	# Raízes até os atributos.
	for i in ATTR_X.size():
		var end := Vector2(ATTR_X[i], ATTR_Y)
		var side := signf(end.x - TRUNK.x)
		_limb(FOOT + Vector2(side * 9.0, -8), FOOT + Vector2(side * 34.0, 14), end + Vector2(-side * 60.0, -30), end, 18.0, 7.0, false)
	# Tronco e galhos. Primeiro toda a madeira, depois a seiva acesa por cima.
	var branches: Array = Talents.TREES.get(class_id, {}).get("branches", [])
	var chosen := Talents.subclass_branch(class_id, talents)
	_limb(FOOT + Vector2(0, 6), FOOT, TRUNK, TRUNK + Vector2(0, -6), 40.0, 32.0, false)
	for pass_index in 2:
		for b in branches.size():
			for r in Talents.ROWS:
				var to := Vector2(BRANCH_X[b][r], ROW_Y[r])
				var from := TRUNK if r == 0 else Vector2(BRANCH_X[b][r - 1], ROW_Y[r - 1])
				var lift := Vector2(0, (from.y - to.y) * 0.5)
				var wide := 22.0 - r * 3.4
				if pass_index == 0:
					var dead := chosen >= 0 and chosen != b and r >= Talents.SUBCLASS_ROW - 1
					_limb(from, from - lift, to + lift, to, wide, wide - 3.0, dead)
				elif _row_rank(b, r + 1) > 0:
					if r == 0:
						_sap(FOOT, FOOT, TRUNK, TRUNK)
					_sap(from, from - lift, to + lift, to)
	_draw_names()
	# Nomes dos caminhos, no alto de cada galho.
	var title := UiTheme.title_font()
	for b in branches.size():
		var text := str(branches[b]["name"]).split(" / ")[0]
		var tint := accent if chosen == b else (Color(UiTheme.TEXT_MUTED, 0.6) if chosen >= 0 else UiTheme.TEXT)
		var wide := title.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		draw_string(title, Vector2(BRANCH_X[b][4] - wide * 0.5, 17), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, tint)


## Nome de cada poder, ao lado do medalhão.
func _draw_names() -> void:
	var font := UiTheme.title_font()
	for key: String in nodes:
		var node: TreeNode = nodes[key]
		if node.kind != "talent":
			continue
		var text := str(Talents.node(class_id, key.get_slice(":", 1))["name"]).split(" / ")[0]
		var at := node.position + node.size * 0.5 + Vector2(node.radius + 10.0, 5.0)
		var width := minf(CANVAS.x - at.x, 88.0 if node.row == 1 else 104.0)
		if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x > width:
			at.y -= 8.0
		var tint := UiTheme.TEXT if node.rank > 0 or node.open else Color(UiTheme.TEXT_MUTED, 0.45 if node.closed else 0.8)
		draw_multiline_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, width, 13, 2, 4, BARK_DARK)
		draw_multiline_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, width, 13, 2, tint)


## Um galho de madeira: contorno escuro, casca e um fio de luz, afinando na ponta.
func _limb(a: Vector2, b: Vector2, c: Vector2, d: Vector2, wide_a: float, wide_b: float, dead: bool) -> void:
	var fade := 0.4 if dead else 1.0
	var steps := 18
	for layer in 3:
		var color: Color = [BARK_DARK, BARK.darkened(0.45) if dead else BARK, Color(BARK_LIGHT, 0.55 * fade)][layer]
		for i in steps + 1:
			var t := float(i) / steps
			var at := a.bezier_interpolate(b, c, d, t)
			var wide := lerpf(wide_a, wide_b, t) * (1.0 + 0.10 * sin(t * 17.0 + a.x))
			var next := a.bezier_interpolate(b, c, d, minf(t + 1.0 / steps, 1.0))
			match layer:
				0:
					draw_circle(at, wide * 0.5 + 2.5, color)
					draw_line(at, next, color, wide + 5.0)
				1:
					draw_circle(at, wide * 0.5, color)
					draw_line(at, next, color, wide)
				2:
					draw_line(at + Vector2(-wide * 0.22, 0), next + Vector2(-wide * 0.22, 0), color, maxf(wide * 0.16, 1.0), true)


## Seiva acesa: o caminho que a pessoa já aprendeu.
func _sap(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
	var points := PackedVector2Array()
	for i in 21:
		points.append(a.bezier_interpolate(b, c, d, i / 20.0))
	draw_polyline(points, Color(accent, 0.22), 11.0, true)
	draw_polyline(points, accent, 4.0, true)
	draw_polyline(points, accent.lightened(0.6), 1.5, true)


## Um poder ou atributo: medalhão redondo com arte, graus e estado.
class TreeNode:
	extends Control

	signal pressed

	var kind := "talent"
	var texture: Texture2D
	var texture_gray: Texture2D
	var title := ""
	var accent := Color.WHITE
	var radius := 23.0
	var rank := 0
	var max_rank := 1
	var row := 1
	var need_level := 0
	var closed := false
	var open := false
	var primary := false
	var selected := false
	var _time := 0.0
	var _flash := 0.0
	var _last_rank := -1

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		if _last_rank >= 0 and rank > _last_rank:
			_flash = 1.0
		_last_rank = rank
		_time += delta
		if _flash > 0.0 or open:
			_flash = maxf(0.0, _flash - delta * 2.0)
			queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or event.is_action_pressed("ui_accept"):
			pressed.emit()
			accept_event()

	func _draw() -> void:
		var c := size * 0.5
		var font := UiTheme.label_font()
		var lit := rank > 0
		if open:
			var pulse := 0.5 + 0.5 * sin(_time * 3.2)
			draw_circle(c, radius + 5.0 + pulse * 2.0, Color(accent, 0.12 + 0.13 * pulse))
		draw_circle(c, radius + 3.0, BARK_DARK)
		var rim := accent if lit else (UiTheme.PARCHMENT if open else Color("#5c4a39"))
		draw_circle(c, radius + 1.5, rim)
		draw_circle(c, radius - 1.0, Color("#20150e"))
		if kind == "attr":
			_draw_attr(c, font, lit)
		else:
			_draw_talent(c, font, lit)
		if selected or has_focus():
			draw_arc(c, radius + 5.0, 0, TAU, 48, UiTheme.BONE, 1.5, true)
		if _flash > 0.0:
			draw_arc(c, radius + 4.0 + (1.0 - _flash) * 16.0, 0, TAU, 48, Color(accent.lightened(0.5), _flash), 3.0, true)

	func _draw_talent(c: Vector2, font: Font, lit: bool) -> void:
		var color := lit or open
		var shown: Texture2D = texture if color else texture_gray
		if shown != null:
			var points := PackedVector2Array()
			var uvs := PackedVector2Array()
			for i in 40:
				var way := Vector2.from_angle(TAU * i / 40.0)
				points.append(c + way * (radius - 1.5))
				uvs.append(Vector2(0.5, 0.5) + way * 0.46)
			var shade := Color.WHITE if lit else (Color(0.82, 0.82, 0.82) if open else Color(0.42, 0.40, 0.38))
			if closed:
				shade = Color(0.24, 0.22, 0.21)
			draw_colored_polygon(points, shade, uvs, shown)
		if need_level > 0 and rank == 0 and not closed:
			_lock(c)
		elif max_rank > 1 or lit:
			for i in max_rank:
				var at := c + Vector2((i - (max_rank - 1) * 0.5) * 14.0, radius + 1.0)
				var gem := PackedVector2Array([at + Vector2(0, -7.5), at + Vector2(7.5, 0), at + Vector2(0, 7.5), at + Vector2(-7.5, 0)])
				draw_colored_polygon(gem, BARK_DARK)
				var core := PackedVector2Array([at + Vector2(0, -5), at + Vector2(5, 0), at + Vector2(0, 5), at + Vector2(-5, 0)])
				draw_colored_polygon(core, accent.lightened(0.35) if i < rank else Color("#5a4838"))

	func _lock(c: Vector2) -> void:
		var tint := Color("#c9b592")
		draw_arc(c + Vector2(0, -2), 5.0, PI, TAU, 16, BARK_DARK, 5.0, true)
		draw_rect(Rect2(c + Vector2(-8.5, -3.5), Vector2(17, 13)), BARK_DARK)
		draw_arc(c + Vector2(0, -2), 5.0, PI, TAU, 16, tint, 2.2, true)
		draw_rect(Rect2(c + Vector2(-7, -2), Vector2(14, 10)), tint)
		draw_rect(Rect2(c + Vector2(-1, 1), Vector2(2, 4)), BARK_DARK)

	## Atributo: número grande e um aro que enche até 15.
	func _draw_attr(c: Vector2, font: Font, lit: bool) -> void:
		draw_arc(c, radius - 4.0, -PI * 0.5, PI * 1.5, 48, Color("#3d2c1f"), 3.5, true)
		if lit:
			draw_arc(c, radius - 4.0, -PI * 0.5, -PI * 0.5 + TAU * rank / max_rank, 48, accent, 3.5, true)
		var number := str(rank)
		var wide := font.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		draw_string(font, c + Vector2(-wide * 0.5, 2), number, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UiTheme.TEXT if lit or open else UiTheme.TEXT_MUTED)
		wide = font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_string(font, c + Vector2(-wide * 0.5, 14), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, accent if primary else UiTheme.TEXT_DIM)

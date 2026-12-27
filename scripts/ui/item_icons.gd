extends RefCounted
## Procedural crisp RPG item icons (32x32 ImageTextures) + rarity colors for
## every craftable item, armor tier, tool and consumable in Ecos do Ermo.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")

static var _cache: Dictionary = {}
const PAINTED := "res://assets/ui/icons/%s.png"
## Items drawn with another item's painting until they get their own.
const STAND_IN := {
	"restored_grimoire": "res_cursed_grimoire", "summoning_core": "res_beacon_core",
	"hearth": "campfire", "honey": "honeycomb", "meat": "roasted_meat",
}

const RARITY := {
	"clothes": Color("#8b9485"),
	"fruit": Color("#c85a48"),
	"health_potion": Color("#dc4b58"),
	"mana_potion": Color("#3b82f6"),
	"strength_potion": Color("#f08a36"),
	"defense_potion": Color("#4f8ff0"),
	"regen_elixir": Color("#82e85a"),
	"fire_ward_potion": Color("#ff6b2b"),
	"bandage": Color("#d8cfb4"),
	"antidote": Color("#6fcf6a"),
	"hunter_trophy": Color("#d8a85c"),
	"class_weapon": Color("#8b9485"),
	"no_pick": Color("#6f746c"),
	"basic_axe": Color("#8b9485"),
	"stone_axe": Color("#99a0a8"),
	"sharp_axe": Color("#a9b8c2"),
	"copper_axe": Color("#d4864b"),
	"iron_axe": Color("#9fb7cc"),
	"diamond_axe": Color("#6fd8f0"),
	"stone_pick": Color("#99a0a8"),
	"copper_pick": Color("#d4864b"),
	"iron_pick": Color("#9fb7cc"),
	"tempered_weapon": Color("#d8b25c"),
	"fang_blade": Color("#c8d6e4"),
	"voltaic_hammer": Color("#5cecff"),
	"rift_cleaver": Color("#b49bff"),
	"venom_bow": Color("#56df7c"),
	"soul_staff": Color("#9c6bff"),
	"dragon_greatsword": Color("#ff5c33"),
	"leather_armor": Color("#b47a49"),
	"leather_helm": Color("#b47a49"),
	"leather_legs": Color("#b47a49"),
	"leather_gloves": Color("#b47a49"),
	"leather_boots": Color("#b47a49"),
	"iron_armor": Color("#9db4c8"),
	"iron_helm": Color("#9db4c8"),
	"iron_legs": Color("#9db4c8"),
	"iron_gloves": Color("#9db4c8"),
	"iron_boots": Color("#9db4c8"),
	"blue_iron_armor": Color("#5f8fd0"), "blue_iron_helm": Color("#5f8fd0"), "blue_iron_legs": Color("#5f8fd0"), "blue_iron_gloves": Color("#5f8fd0"), "blue_iron_boots": Color("#5f8fd0"),
	"marsh_armor": Color("#54c878"),
	"marsh_helm": Color("#54c878"),
	"marsh_legs": Color("#54c878"),
	"marsh_gloves": Color("#54c878"),
	"marsh_boots": Color("#54c878"),
	"crypt_armor": Color("#9a6cff"),
	"crypt_helm": Color("#9a6cff"),
	"crypt_legs": Color("#9a6cff"),
	"crypt_gloves": Color("#9a6cff"),
	"crypt_boots": Color("#9a6cff"),
	"runic_armor": Color("#ff5c38"),
	"dragon_helm": Color("#ff5c38"),
	"dragon_legs": Color("#ff5c38"),
	"dragon_gloves": Color("#ff5c38"),
	"dragon_boots": Color("#ff5c38"),
	"spirit_dragon_helm": Color("#4ef0a8"),
	"spirit_dragon_armor": Color("#4ef0a8"),
	"spirit_dragon_legs": Color("#4ef0a8"),
	"spirit_dragon_gloves": Color("#4ef0a8"),
	"spirit_dragon_boots": Color("#4ef0a8"),
	"andarilho_helm": Color("#9c8264"), "andarilho_armor": Color("#9c8264"), "andarilho_legs": Color("#9c8264"), "andarilho_gloves": Color("#9c8264"), "andarilho_boots": Color("#9c8264"),
	"pelagem_helm": Color("#a87b54"), "pelagem_armor": Color("#a87b54"), "pelagem_legs": Color("#a87b54"), "pelagem_gloves": Color("#a87b54"), "pelagem_boots": Color("#a87b54"),
	"sombrio_helm": Color("#5d4d5e"), "sombrio_armor": Color("#5d4d5e"), "sombrio_legs": Color("#5d4d5e"), "sombrio_gloves": Color("#5d4d5e"), "sombrio_boots": Color("#5d4d5e"),
	"safira_helm": Color("#4690e6"), "safira_armor": Color("#4690e6"), "safira_legs": Color("#4690e6"), "safira_gloves": Color("#4690e6"), "safira_boots": Color("#4690e6"),
	"alvorada_helm": Color("#e0b24a"), "alvorada_armor": Color("#e0b24a"), "alvorada_legs": Color("#e0b24a"), "alvorada_gloves": Color("#e0b24a"), "alvorada_boots": Color("#e0b24a"),
	"astral_helm": Color("#8b6cf0"), "astral_armor": Color("#8b6cf0"), "astral_legs": Color("#8b6cf0"), "astral_gloves": Color("#8b6cf0"), "astral_boots": Color("#8b6cf0"),
	"ossario_helm": Color("#55e9bf"), "ossario_armor": Color("#55e9bf"), "ossario_legs": Color("#55e9bf"), "ossario_gloves": Color("#55e9bf"), "ossario_boots": Color("#55e9bf"),
	"fenix_helm": Color("#ff8a3a"), "fenix_armor": Color("#ff8a3a"), "fenix_legs": Color("#ff8a3a"), "fenix_gloves": Color("#ff8a3a"), "fenix_boots": Color("#ff8a3a"),
	"ceifador_helm": Color("#ac8dff"), "ceifador_armor": Color("#ac8dff"), "ceifador_legs": Color("#ac8dff"), "ceifador_gloves": Color("#ac8dff"), "ceifador_boots": Color("#ac8dff"),
	"falcao_helm": Color("#5fae62"), "falcao_armor": Color("#5fae62"), "falcao_legs": Color("#5fae62"), "falcao_gloves": Color("#5fae62"), "falcao_boots": Color("#5fae62"),
	"serpe_helm": Color("#38b8ad"), "serpe_armor": Color("#38b8ad"), "serpe_legs": Color("#38b8ad"), "serpe_gloves": Color("#38b8ad"), "serpe_boots": Color("#38b8ad"),
	"raizes_helm": Color("#7cc24a"), "raizes_armor": Color("#7cc24a"), "raizes_legs": Color("#7cc24a"), "raizes_gloves": Color("#7cc24a"), "raizes_boots": Color("#7cc24a"),
	"lunar_helm": Color("#a565d6"), "lunar_armor": Color("#a565d6"), "lunar_legs": Color("#a565d6"), "lunar_gloves": Color("#a565d6"), "lunar_boots": Color("#a565d6"),
	"urso_helm": Color("#c98a34"), "urso_armor": Color("#c98a34"), "urso_legs": Color("#c98a34"), "urso_gloves": Color("#c98a34"), "urso_boots": Color("#c98a34"),
	"tigre_helm": Color("#e07b22"), "tigre_armor": Color("#e07b22"), "tigre_legs": Color("#e07b22"), "tigre_gloves": Color("#e07b22"), "tigre_boots": Color("#e07b22"),
	"aguia_helm": Color("#c9a24a"), "aguia_armor": Color("#c9a24a"), "aguia_legs": Color("#c9a24a"), "aguia_gloves": Color("#c9a24a"), "aguia_boots": Color("#c9a24a"),
	"golfinho_helm": Color("#3f8fd6"), "golfinho_armor": Color("#3f8fd6"), "golfinho_legs": Color("#3f8fd6"), "golfinho_gloves": Color("#3f8fd6"), "golfinho_boots": Color("#3f8fd6"),
	"escafandro_helm": Color("#5cf2da"), "escafandro_armor": Color("#5cf2da"), "escafandro_legs": Color("#5cf2da"), "escafandro_gloves": Color("#5cf2da"), "escafandro_boots": Color("#5cf2da"),
	"jarl_gelo_helm": Color("#63e4ff"), "jarl_gelo_armor": Color("#63e4ff"), "jarl_gelo_legs": Color("#63e4ff"), "jarl_gelo_gloves": Color("#63e4ff"), "jarl_gelo_boots": Color("#63e4ff"),
	"medico_cobre_helm": Color("#9ee05a"), "medico_cobre_armor": Color("#9ee05a"), "medico_cobre_legs": Color("#9ee05a"), "medico_cobre_gloves": Color("#9ee05a"), "medico_cobre_boots": Color("#9ee05a"),
	"lobo_boreal_helm": Color("#7fd4ef"), "lobo_boreal_armor": Color("#7fd4ef"), "lobo_boreal_legs": Color("#7fd4ef"), "lobo_boreal_gloves": Color("#7fd4ef"), "lobo_boreal_boots": Color("#7fd4ef"),
	"oraculo_violeta_helm": Color("#c08aff"), "oraculo_violeta_armor": Color("#c08aff"), "oraculo_violeta_legs": Color("#c08aff"), "oraculo_violeta_gloves": Color("#c08aff"), "oraculo_violeta_boots": Color("#c08aff"),
	"oni_rubro_helm": Color("#ff5a4a"), "oni_rubro_armor": Color("#ff5a4a"), "oni_rubro_legs": Color("#ff5a4a"), "oni_rubro_gloves": Color("#ff5a4a"), "oni_rubro_boots": Color("#ff5a4a"),
	"colosso_magma_helm": Color("#ff7a2e"), "colosso_magma_armor": Color("#ff7a2e"), "colosso_magma_legs": Color("#ff7a2e"), "colosso_magma_gloves": Color("#ff7a2e"), "colosso_magma_boots": Color("#ff7a2e"),
	"jade_lendario_helm": Color("#3fd69a"), "jade_lendario_armor": Color("#3fd69a"), "jade_lendario_legs": Color("#3fd69a"), "jade_lendario_gloves": Color("#3fd69a"), "jade_lendario_boots": Color("#3fd69a"),
	"mare_lendaria_helm": Color("#3fb6ff"), "mare_lendaria_armor": Color("#3fb6ff"), "mare_lendaria_legs": Color("#3fb6ff"), "mare_lendaria_gloves": Color("#3fb6ff"), "mare_lendaria_boots": Color("#3fb6ff"),
	"onix_lendario_helm": Color("#ffb52e"), "onix_lendario_armor": Color("#ffb52e"), "onix_lendario_legs": Color("#ffb52e"), "onix_lendario_gloves": Color("#ffb52e"), "onix_lendario_boots": Color("#ffb52e"),
	"noturno_helm": Color("#43589e"), "noturno_armor": Color("#43589e"), "noturno_legs": Color("#43589e"), "noturno_gloves": Color("#43589e"), "noturno_boots": Color("#43589e"),
	"carmesim_helm": Color("#c93838"), "carmesim_armor": Color("#c93838"), "carmesim_legs": Color("#c93838"), "carmesim_gloves": Color("#c93838"), "carmesim_boots": Color("#c93838"),
	"vigia_helm": Color("#c93838"), "vigia_armor": Color("#c93838"), "vigia_legs": Color("#c93838"), "vigia_gloves": Color("#c93838"), "vigia_boots": Color("#c93838"),
	"real_helm": Color("#e8c04a"), "real_armor": Color("#e8c04a"), "real_legs": Color("#e8c04a"), "real_gloves": Color("#e8c04a"), "real_boots": Color("#e8c04a"),
	"tide_blade": Color("#38d6c4"),
	"tide_staff": Color("#38d6c4"),
	"tide_bow": Color("#38d6c4"),
	"jade_blade": Color("#5fe0a0"),
	"jade_staff": Color("#5fe0a0"),
	"jade_bow": Color("#5fe0a0"),
	"phoenix_blade": Color("#ff8a3a"),
	"phoenix_staff": Color("#ff8a3a"),
	"phoenix_bow": Color("#ff8a3a"),
	"onyx_blade": Color("#ffc04a"),
	"onyx_staff": Color("#ffc04a"),
	"onyx_bow": Color("#ffc04a"),
	"eclipse_blade": Color("#a98bff"),
	"eclipse_staff": Color("#a98bff"),
	"eclipse_bow": Color("#a98bff"),
	"planks": Color("#b88856"),
	"blocks": Color("#8e949c"),
	"tanned_leather": Color("#9a623c"),
	"fishing_rod": Color("#b88856"),
}


static func rarity_color(item_id: String) -> Color:
	return RARITY.get(item_id, UiTheme.GOLD)


## True when the item has a painted 128 px icon (assets/ui/icons). Painted
## icons want smooth filtering; the procedural 32 px ones stay crisp.
static func painted(item_id: String) -> bool:
	return ResourceLoader.exists(PAINTED % item_id)


static func filter_for(item_id: String) -> CanvasItem.TextureFilter:
	return CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if painted(item_id) or painted(STAND_IN.get(item_id, "")) else CanvasItem.TEXTURE_FILTER_NEAREST


static func texture_for(item_id: String) -> Texture2D:
	if _cache.has(item_id):
		return _cache[item_id] as Texture2D
	if not painted(item_id) and painted(STAND_IN.get(item_id, "")):
		_cache[item_id] = load(PAINTED % STAND_IN[item_id])
		return _cache[item_id] as Texture2D
	if painted(item_id):
		_cache[item_id] = load(PAINTED % item_id)
		return _cache[item_id] as Texture2D
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	match item_id:
		"ramp":
			for i in 6:
				_rect(img, 4 + i * 4, 25 - i * 3, 4, 3, Color("#c4925e"))
				_rect(img, 5 + i * 4, 28 - i * 3, 2, i * 3, Color("#755238"))
		"clothes":
			_draw_tunic(img, Color("#567a45"), Color("#dfd0b4"), Color("#6b4228"))
		"leather_armor":
			_draw_armor(img, Color("#7c4b2c"), Color("#a66d42"), Color("#d8a84e"), false)
		"iron_armor":
			_draw_armor(img, Color("#8899a8"), Color("#c3d2df"), Color("#4d5a66"), false)
		"runic_armor":
			_draw_armor(img, Color("#3a4654"), Color("#607285"), Color("#64ead8"), true)
		"sharp_axe":
			_draw_axe(img, Color("#7a5132"), Color("#c8d6e0"), Color("#eef6fa"))
		"stone_pick":
			_draw_pick(img, Color("#7a5132"), Color("#868c94"), Color("#aeb4bc"))
		"copper_pick":
			_draw_pick(img, Color("#7a5132"), Color("#c26f39"), Color("#e89a5c"))
		"iron_pick":
			_draw_pick(img, Color("#6b462b"), Color("#9ab0c4"), Color("#d6e6f5"))
		"class_weapon":
			_draw_sword(img, Color("#6b4a30"), Color("#8f969c"), Color("#b4bbc0"))
		"no_pick":
			_draw_pick(img, Color("#4a4440"), Color("#4f5357"), Color("#5d6166"))
		"tempered_weapon":
			_draw_sword(img, Color("#d4a448"), Color("#cad7e2"), Color("#f2f8fc"))
		"strength_potion":
			_draw_potion(img, Color("#e2701e"), Color("#ffb45a"), Color("#c89b6a"))
		"defense_potion":
			_draw_potion(img, Color("#2f6fd8"), Color("#7fb0ff"), Color("#c89b6a"))
		"health_potion":
			_draw_potion(img, Color("#d83848"), Color("#ff7c88"), Color("#c89b6a"))
		"mana_potion":
			_draw_potion(img, Color("#2470e8"), Color("#78c4ff"), Color("#c89b6a"))
		"fruit":
			_draw_fruit(img, Color("#cf4236"), Color("#f07c64"), Color("#56963e"))
		"planks":
			_draw_planks(img, Color("#9e6e42"), Color("#c4925e"))
		"blocks":
			_draw_blocks(img, Color("#7a808a"), Color("#a3aab4"))
		"tanned_leather":
			_draw_leather_roll(img, Color("#8c5534"), Color("#b87b4e"))
		_:
			_draw_tunic(img, Color("#6b7d65"), Color("#d8c8a8"), Color("#5e3e28"))
	var tex := ImageTexture.create_from_image(img)
	_cache[item_id] = tex
	return tex


static func _px(img: Image, x: int, y: int, col: Color) -> void:
	if x >= 0 and x < 32 and y >= 0 and y < 32:
		img.set_pixel(x, y, col)


static func _rect(img: Image, x0: int, y0: int, w: int, h: int, col: Color) -> void:
	for y in range(y0, y0 + h):
		for x in range(x0, x0 + w):
			_px(img, x, y, col)


static func _circle(img: Image, cx: float, cy: float, r: float, col: Color) -> void:
	var r2 := r * r
	for y in range(maxi(0, int(cy - r - 1)), mini(32, int(cy + r + 2))):
		for x in range(maxi(0, int(cx - r - 1)), mini(32, int(cx + r + 2))):
			var dx := float(x) - cx
			var dy := float(y) - cy
			if dx * dx + dy * dy <= r2:
				_px(img, x, y, col)


static func _line(img: Image, x0: int, y0: int, x1: int, y1: int, thickness: int, col: Color) -> void:
	var steps := maxi(absi(x1 - x0), absi(y1 - y0))
	if steps == 0:
		_circle(img, float(x0), float(y0), float(thickness) * 0.5, col)
		return
	for i in steps + 1:
		var t := float(i) / float(steps)
		var x := lerpf(float(x0), float(x1), t)
		var y := lerpf(float(y0), float(y1), t)
		_circle(img, x, y, float(thickness) * 0.5, col)


static func _outline(img: Image, col := Color(0.06, 0.08, 0.08, 0.92)) -> void:
	var copy := img.duplicate() as Image
	for y in 32:
		for x in 32:
			if copy.get_pixel(x, y).a > 0.1:
				continue
			var hit := false
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx := x + d.x
				var ny := y + d.y
				if nx >= 0 and nx < 32 and ny >= 0 and ny < 32 and copy.get_pixel(nx, ny).a > 0.1:
					hit = true
					break
			if hit:
				img.set_pixel(x, y, col)


static func _draw_tunic(img: Image, base: Color, trim: Color, belt: Color) -> void:
	_rect(img, 9, 7, 14, 19, base)
	_rect(img, 5, 8, 5, 8, base.darkened(0.08))
	_rect(img, 22, 8, 5, 8, base.darkened(0.08))
	_rect(img, 10, 7, 12, 3, base.lightened(0.14))
	# Cream V-neck
	_rect(img, 13, 7, 6, 3, trim)
	_rect(img, 14, 10, 4, 3, trim)
	_rect(img, 15, 13, 2, 2, trim)
	# Belt + buckle
	_rect(img, 9, 18, 14, 3, belt)
	_rect(img, 14, 18, 4, 3, Color("#d4b46c"))
	_rect(img, 15, 19, 2, 1, belt)
	_outline(img)


static func _draw_armor(img: Image, main: Color, hi: Color, accent: Color, runic: bool) -> void:
	# Shoulder pauldrons
	_circle(img, 8.0, 11.0, 4.6, hi)
	_circle(img, 23.0, 11.0, 4.6, hi)
	_circle(img, 8.0, 12.0, 3.6, main)
	_circle(img, 23.0, 12.0, 3.6, main)
	# Cuirass torso
	_rect(img, 9, 8, 14, 15, main)
	_rect(img, 10, 9, 12, 5, hi)
	_rect(img, 11, 22, 10, 4, main.darkened(0.16))
	# Collar rim
	_rect(img, 12, 7, 8, 2, accent)
	# Center diamond emblem / rune
	for dy in range(-3, 4):
		var span := 3 - absi(dy)
		_rect(img, 16 - span, 14 + dy, span * 2, 1, accent)
	if runic:
		_rect(img, 6, 6, 2, 3, accent)
		_rect(img, 24, 6, 2, 3, accent)
	_outline(img)


static func _draw_axe(img: Image, handle: Color, blade: Color, edge: Color) -> void:
	_line(img, 7, 25, 22, 10, 3, handle)
	_line(img, 8, 24, 21, 11, 1, handle.lightened(0.2))
	# Axe head
	_circle(img, 20.0, 10.0, 5.2, blade)
	_circle(img, 23.5, 12.0, 4.4, blade)
	_circle(img, 17.5, 14.0, 3.4, Color(0, 0, 0, 0))
	_line(img, 22, 6, 26, 14, 2, edge)
	_outline(img)


static func _draw_pick(img: Image, handle: Color, head: Color, edge: Color) -> void:
	_line(img, 7, 25, 21, 11, 3, handle)
	_line(img, 12, 7, 22, 9, 3, head)
	_line(img, 22, 9, 25, 19, 3, head)
	_line(img, 10, 8, 13, 7, 2, edge)
	_line(img, 24, 18, 25, 21, 2, edge)
	_outline(img)


static func _draw_sword(img: Image, guard: Color, blade: Color, edge: Color) -> void:
	_line(img, 11, 21, 25, 7, 4, blade)
	_line(img, 12, 20, 25, 7, 2, edge)
	_line(img, 7, 17, 15, 25, 3, guard)
	_line(img, 6, 26, 11, 21, 3, Color("#6b4428"))
	_circle(img, 6.0, 26.0, 2.2, guard)
	_outline(img)


static func _draw_potion(img: Image, liquid: Color, glow: Color, cork: Color) -> void:
	_circle(img, 16.0, 20.0, 7.5, liquid)
	_circle(img, 13.5, 18.0, 2.4, glow)
	_rect(img, 13, 9, 6, 5, Color("#cfe4ee"))
	_rect(img, 14, 6, 4, 4, cork)
	_rect(img, 12, 9, 8, 2, Color("#e4f4fa"))
	_outline(img)


static func _draw_fruit(img: Image, body: Color, hi: Color, leaf: Color) -> void:
	_circle(img, 16.0, 18.0, 7.5, body)
	_circle(img, 13.5, 15.5, 2.5, hi)
	_line(img, 16, 11, 17, 7, 2, Color("#5f4028"))
	_circle(img, 20.5, 9.5, 3.0, leaf)
	_outline(img)


static func _draw_planks(img: Image, wood: Color, hi: Color) -> void:
	_rect(img, 5, 18, 22, 6, wood)
	_rect(img, 6, 19, 20, 2, hi)
	_rect(img, 7, 11, 20, 6, wood.lightened(0.08))
	_rect(img, 8, 12, 18, 2, hi)
	_outline(img)


static func _draw_blocks(img: Image, stone: Color, hi: Color) -> void:
	_rect(img, 6, 16, 11, 9, stone)
	_rect(img, 7, 17, 9, 2, hi)
	_rect(img, 15, 16, 11, 9, stone.darkened(0.1))
	_rect(img, 10, 8, 12, 9, stone.lightened(0.08))
	_rect(img, 11, 9, 10, 2, hi)
	_outline(img)


static func _draw_leather_roll(img: Image, main: Color, hi: Color) -> void:
	_rect(img, 7, 11, 18, 12, main)
	_rect(img, 8, 12, 16, 3, hi)
	_circle(img, 8.0, 17.0, 5.5, main.darkened(0.12))
	_circle(img, 24.0, 17.0, 5.5, hi)
	_circle(img, 24.0, 17.0, 2.5, main.darkened(0.3))
	_rect(img, 14, 10, 4, 14, Color("#d4b06a"))
	_outline(img)

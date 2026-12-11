extends RefCounted
## Procedural crisp RPG item icons (32x32 ImageTextures) + rarity colors for
## every craftable item, armor tier, tool and consumable in Ecos do Ermo.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")

static var _cache: Dictionary = {}
const PAINTED := "res://assets/ui/icons/%s.png"
## Items drawn with another item's painting until they get their own.
const STAND_IN := {"alchemy": "health_potion", "hearth": "campfire", "honey": "honeycomb", "meat": "roasted_meat"}

const RARITY := {
	"clothes": Color("#8b9485"),
	"fruit": Color("#c85a48"),
	"health_potion": Color("#dc4b58"),
	"strength_potion": Color("#f08a36"),
	"defense_potion": Color("#4f8ff0"),
	"bandage": Color("#d8cfb4"),
	"antidote": Color("#6fcf6a"),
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
	"leather_armor": Color("#b47a49"),
	"iron_armor": Color("#9db4c8"),
	"runic_armor": Color("#5ad8c8"),
	"planks": Color("#b88856"),
	"blocks": Color("#8e949c"),
	"tanned_leather": Color("#9a623c"),
	"fishing_rod": Color("#b88856"),
	"grilled_fish": Color("#d98a4a"),
	"roasted_meat": Color("#c4574f"),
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

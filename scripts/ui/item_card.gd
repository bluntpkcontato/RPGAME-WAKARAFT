extends PanelContainer
## Cartão do item sob o mouse, igual no baú e na loja do Elfo: o herói vestindo a peça em 3D, o que ela
## dá, a diferença para a que está em uso, quanto vale e o cadeado. Fica no último item visto.

const Data = preload("res://scripts/game/game_data.gd")
const Trade = preload("res://scripts/game/gear_trade.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const ItemIcons = preload("res://scripts/ui/item_icons.gd")
const CreatedHero = preload("res://scripts/player/created_hero_visual.gd")
const WIDTH := 250.0
## Vestir a peça custa: só depois de o mouse parar um instante nela.
const TRY_ON_WAIT := 0.12

var _director: Node
var _player: Node3D
var _item := ""
var _wait := -1.0
var _doll: Node3D
var _doll_key := ""
var _icon: TextureRect
var _mark: CenterContainer
var _name: Label
var _kind: Label
var _info: Label
var _set: Label
var _compare: VBoxContainer
var _value: Label
var _lock: Button


func _init() -> void:
	custom_minimum_size.x = WIDTH
	add_theme_stylebox_override("panel", Kit.card_style("normal"))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", UiTheme.SPACE_XS)
	add_child(body)
	_build_doll(body)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", UiTheme.SPACE_S)
	body.add_child(head)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(44, 44)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(_icon)
	_mark = CenterContainer.new()
	_mark.custom_minimum_size = Vector2(44, 44)
	head.add_child(_mark)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	head.add_child(titles)
	_name = _line(titles, UiTheme.FONT_BODY, UiTheme.TEXT, true)
	_kind = _line(titles, UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM)
	_info = _line(body, UiTheme.FONT_SMALL, UiTheme.TEXT)
	_set = _line(body, UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM)
	_compare = VBoxContainer.new()
	_compare.name = "Compare"
	_compare.add_theme_constant_override("separation", 0)
	body.add_child(_compare)
	_value = _line(body, UiTheme.FONT_SMALL, UiTheme.GOLD)
	_lock = Kit.button("", "secondary")
	_lock.name = "Lock"
	_lock.pressed.connect(func() -> void:
		var peer := int(_player.call("peer_id"))
		var trade: Node = _director.get("gear_trade")
		trade.rpc_id(1, "request_lock", _item, not trade.call("locked", peer, _item)))
	body.add_child(_lock)


func _line(parent: Container, size: int, color: Color, title := false) -> Label:
	var label := Kit.label("", size, color, title)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _build_doll(parent: Container) -> void:
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.custom_minimum_size = Vector2(WIDTH - 24.0, 110)   # cresce com a sobra: o texto muda, a janela não
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(holder)
	var view := SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	holder.add_child(view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.52, 0.5)
	view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32, 150, 0)
	view.add_child(sun)
	var camera := Camera3D.new()
	camera.fov = 26.0
	camera.position = Vector3(0.0, 1.15, -4.6)
	camera.rotation = Vector3(-0.0435, PI, 0.0)
	view.add_child(camera)
	_doll = CreatedHero.new()
	_doll.set("in_world", false)
	view.add_child(_doll)


func setup(director: Node, player: Node3D) -> void:
	_director = director
	_player = player
	_item = ""
	_doll_key = ""
	show_item("")


func item() -> String:
	return _item


## Mostra `id` ("" = só o herói como está).
func show_item(id: String) -> void:
	if not is_instance_valid(_player):
		return
	_item = id
	_wait = TRY_ON_WAIT if is_inside_tree() else -1.0
	refresh()


func refresh() -> void:
	if not is_instance_valid(_player):
		return
	var peer := int(_player.call("peer_id"))
	var recipe: Dictionary = Data.RECIPES.get(_item, {})
	var piece := Trade.is_piece(_item)
	for child in _compare.get_children() + _mark.get_children():
		child.get_parent().remove_child(child)
		child.queue_free()
	_icon.visible = not recipe.is_empty()
	_mark.visible = Data.RESOURCES.has(_item)
	_set.visible = piece and Data.SETS.has(recipe.get("set", ""))
	_lock.visible = piece and bool(_director.call("owns_gear", peer, _item))
	_value.text = ""
	if _item.is_empty():
		_name.text = "Passe o mouse num item / Hover an item"
		_name.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
		_kind.text = ""
		_info.text = ""
		return
	_name.add_theme_color_override("font_color", ItemIcons.rarity_color(_item) if piece else UiTheme.TEXT)
	var price := Data.elf_sell_price(_item)
	if Data.RESOURCES.has(_item):
		_mark.add_child(Kit.resource_mark(_item, 26.0))
		_name.text = str(Data.RESOURCES[_item]["name"])
		_kind.text = "Material"
		_info.text = str(Data.SOURCES.get(_item, ""))
	else:
		_icon.texture = ItemIcons.texture_for(_item)
		_icon.texture_filter = ItemIcons.filter_for(_item)
		_name.text = name_of(_director, peer, _item)
		_info.text = str(recipe.get("info", ""))
		_kind.text = "Consumível / Consumable"
	if piece:
		price = int(_director.get("gear_trade").call("value_of", peer, _item))
		var level := Data.gear_level(_item)
		var slot := str(Data.SLOT_INFO[recipe["slot"]]["name"]).split(" / ")
		_kind.text = "%s · nível %d / %s · level %d" % [slot[0], level, slot[-1], level]
		if not Data.weapon_usable(_item, str(_player.get("class_id"))):
			_kind.text = "%s · nível %d · outra classe / %s · level %d · another class" % [slot[0], level, slot[-1], level]
		if _set.visible:
			var set_id := str(recipe["set"])
			var names := str(Data.SETS[set_id]["name"]).split(" / ")
			var worn := int((_director.call("set_pieces", peer) as Dictionary).get(set_id, 0))
			var full := int(Data.SETS[set_id].get("full", Data.SET_FULL))
			_set.text = "Set %s: %d de %d vestidas / %s set: %d of %d worn" % [names[0], worn, full, names[-1], worn, full]
		_fill_compare(peer)
		_lock.text = "Tirar cadeado / Unlock" if _director.get("gear_trade").call("locked", peer, _item) else "Proteger com cadeado / Lock"
	_value.text = "Vale %d de ouro no Elfo / Worth %d gold at the Elf" % [price, price] if price > 0 else "Não tem venda / Cannot be sold"


## Diferença para a peça em uso, linha por linha: verde ganha, vermelho perde.
func _fill_compare(peer: int) -> void:
	var slot := str(Data.RECIPES[_item]["slot"])
	var now := str(_director.call("equipped_item", peer, slot))
	if now == _item:
		_compare.add_child(Kit.label("Em uso / In use", UiTheme.FONT_SMALL, UiTheme.OK))
		return
	var head := "nada / nothing" if now.is_empty() else name_of(_director, peer, now)
	_compare.add_child(Kit.label("Trocando por: %s / Replacing: %s" % [head.get_slice(" / ", 0), head.get_slice(" / ", 1)], UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM))
	(_compare.get_child(0) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var lines := differences(_director, peer, _item, now)
	if lines.is_empty():
		_compare.add_child(Kit.label("Igual à que você usa / Same as yours", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM))
	for line: Array in lines:
		_compare.add_child(Kit.label(line[0], UiTheme.FONT_SMALL, UiTheme.OK if line[1] else UiTheme.DANGER))


## O que a peça dá com as melhorias dela.
static func stats(director: Node, peer: int, id: String) -> Dictionary:
	var recipe: Dictionary = Data.RECIPES.get(id, {})
	var up := int(director.call("item_upgrade", peer, id)) if not id.is_empty() else 0
	var slot := str(recipe.get("slot", ""))
	var enchant: Dictionary = Data.ENCHANTS.get(str(director.call("item_enchant", peer, id)) if not id.is_empty() else "", {})
	var out := {
		"damage": ((float(recipe.get("damage_mult", 1.0)) + (Data.UPGRADE_WEAPON_DAMAGE * up if slot == "weapon" else 0.0)) * float(enchant.get("damage_mult", 1.0)) - 1.0) * 100.0,
		"health": float(recipe.get("health_bonus", 0.0)) + (Data.UPGRADE_ARMOR_HEALTH * up if Data.ARMOR_FIELDS.has(slot) else 0.0),
		"mana": float(recipe.get("mana_bonus", 0.0)) + float(enchant.get("mana_bonus", 0.0)),
		"regen": float(recipe.get("mana_regen", 0.0)) + float(enchant.get("mana_regen", 0.0)),
		"crit": (float(recipe.get("crit_chance", 0.0)) + float(enchant.get("crit_chance", 0.0))) * 100.0,
		"block": 0.0,
	}
	if slot == "shield" or id.is_empty():
		out["block"] = (float(Data.SHIELD_BLOCK[int(recipe.get("tier", 0))]) + Data.UPGRADE_SHIELD_BLOCK * up) * 100.0
	return out


## [["▲ +12 vida / ▲ +12 health", melhorou], ...] de `id` contra `now`.
static func differences(director: Node, peer: int, id: String, now: String) -> Array:
	var a := stats(director, peer, id)
	var b := stats(director, peer, now)
	if str(Data.RECIPES[id]["slot"]) != "shield":
		a["block"] = 0.0
		b["block"] = 0.0
	var out := []
	for row: Array in [["damage", "%d%% de dano / %d%% damage"], ["health", "%d de vida / %d health"], ["mana", "%d de mana / %d mana"],
			["regen", "%.1f de mana por segundo / %.1f mana per second"], ["crit", "%d%% de crítico / %d%% crit"], ["block", "%d%% de bloqueio / %d%% block"]]:
		var gap := float(a[row[0]]) - float(b[row[0]])
		if absf(gap) < (0.05 if row[0] == "regen" else 0.5):
			continue
		var amount: Variant = absf(gap) if row[0] == "regen" else roundi(absf(gap))
		var sign_text := "▲ +" if gap > 0.0 else "▼ -"
		var words := (str(row[1]) % [amount, amount]).split(" / ")
		out.append(["%s%s / %s%s" % [sign_text, words[0], sign_text, words[1]], gap > 0.0])
	return out


## A peça ganha em tudo que mudou em relação à que está em uso?
static func better(director: Node, peer: int, id: String) -> bool:
	var now := str(director.call("equipped_item", peer, str(Data.RECIPES[id]["slot"])))
	if now == id:
		return false
	var lines := differences(director, peer, id, now)
	return not lines.is_empty() and lines.all(func(line: Array) -> bool: return line[1])


static func name_of(director: Node, peer: int, id: String) -> String:
	var names := str(Data.RECIPES.get(id, {}).get("name", id)).split(" / ")
	var up := int(director.call("item_upgrade", peer, id))
	var tail := " +%d" % up if up > 0 else ""
	return "%s%s / %s%s" % [names[0], tail, names[-1], tail]


func _process(delta: float) -> void:
	if _wait < 0.0 or not is_visible_in_tree():
		return
	_wait -= delta
	if _wait < 0.0:
		_try_on()


func _try_on() -> void:
	if not is_instance_valid(_player) or _player.get("avatar") == null:
		return
	var peer := int(_player.call("peer_id"))
	var worn := {}
	for slot: String in Data.GEAR_SLOTS:
		worn[slot] = str(_director.call("equipped_item", peer, slot))
	if Trade.is_piece(_item):
		worn[str(Data.RECIPES[_item]["slot"])] = _item
	var profile: Dictionary = (_player.get("avatar").get("profile") as Dictionary).duplicate()
	if profile.has("appearance"):
		profile["appearance"] = Data.worn_look(profile["appearance"], worn)
	var key := str(profile.get("class", "")) + str(profile.get("appearance", {}))
	if key != _doll_key:
		_doll_key = key
		_doll.call("apply_profile", profile)
	_doll.call("set_weapon_skin", str(worn["weapon"]))
	_doll.call("set_shield_skin", str(worn["shield"]))

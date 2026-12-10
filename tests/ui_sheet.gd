extends SceneTree
## Ermo UI approval sheets. Renders the design tokens and every component from
## ui_kit.gd, then the proposed HUD and menus over the real game, and saves:
##   docs/ui/01_tokens.png      colors, type, spacing
##   docs/ui/02_components.png  windows, cards, buttons, tabs, meters, slots...
##   docs/ui/03_hud.png         the always-on HUD in context
##   docs/ui/04_room_menu.png   one Esc window with tabs (replaces two panels)
##   docs/ui/05_crafting.png    workbench window grouped by station
## Needs a window (not --headless):
##   godot --path . --script res://tests/ui_sheet.gd -- docs/ui

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const Minimap = preload("res://scripts/ui/minimap.gd")
const MAIN_SCENE := "res://scenes/world/main.tscn"
const ICON_DIR := "res://assets/third_party/tabler/"

var _out := ""
var _layer: CanvasLayer


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = ProjectSettings.globalize_path("res://docs/ui") if args.is_empty() else args[0]
	if not _out.is_absolute_path():
		_out = ProjectSettings.globalize_path("res://").path_join(_out)
	await _run()
	print("UI SHEET DONE -> ", _out)
	quit(0)


func _icon(name: String) -> Texture2D:
	return load(ICON_DIR + name + ".svg")


func _run() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 50
	root.add_child(_layer)
	await _sheet_tokens()
	await _sheet_components()
	await _in_game()


# --- Sheet 1: tokens ----------------------------------------------------------------

func _page(title: String, subtitle: String) -> VBoxContainer:
	for child in _layer.get_children():
		child.queue_free()
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.06, 0.06)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	_layer.add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	margin.add_child(page)
	var head := HBoxContainer.new()
	page.add_child(head)
	head.add_child(Kit.heading(title, UiTheme.FONT_TITLE))
	var grow := Control.new()
	grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(grow)
	var sub := Kit.label(subtitle, UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	sub.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(sub)
	return page


func _section(parent: Control, title: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	parent.add_child(box)
	box.add_child(Kit.label(title.to_upper(), UiTheme.FONT_CAPTION, UiTheme.GOLD))
	return box


func _swatches(parent: Control, entries: Array) -> void:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	parent.add_child(grid)
	for entry: Array in entries:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 6)
		cell.custom_minimum_size.x = 132
		var chip := Panel.new()
		chip.custom_minimum_size = Vector2(26, 26)
		var style := StyleBoxFlat.new()
		style.bg_color = entry[1]
		style.border_color = UiTheme.LINE_FAINT
		style.set_border_width_all(1)
		style.set_corner_radius_all(UiTheme.RADIUS_S)
		chip.add_theme_stylebox_override("panel", style)
		cell.add_child(chip)
		var lbl := Kit.label(entry[0], UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM)
		lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cell.add_child(lbl)
		grid.add_child(cell)


func _sheet_tokens() -> void:
	var page := _page("Ermo UI — Tokens", "Uma linguagem para lobby, HUD, menus e textos no mundo")
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 34)
	page.add_child(cols)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 12)
	cols.add_child(left)
	_swatches(_section(left, "Superfícies"), [["Fundo", UiTheme.SURFACE_DEEP], ["HUD", UiTheme.SURFACE_HUD], ["Janela", UiTheme.SURFACE], ["Cartão", UiTheme.SURFACE_RAISED], ["Madeira", UiTheme.WOOD]])
	_swatches(_section(left, "Linhas e texto"), [["Ouro", UiTheme.LINE], ["Ouro suave", UiTheme.LINE_SOFT], ["Ouro fraco", UiTheme.LINE_FAINT], ["Texto", UiTheme.TEXT], ["Texto 2", UiTheme.TEXT_DIM], ["Apagado", UiTheme.TEXT_MUTED]])
	_swatches(_section(left, "Estados"), [["Ok", UiTheme.OK], ["Atenção", UiTheme.WARN], ["Perigo", UiTheme.DANGER], ["Info", UiTheme.INFO], ["Essência", UiTheme.ESSENCE]])
	_swatches(_section(left, "Barras"), [["Vida", UiTheme.HEALTH], ["Vida baixa", UiTheme.HEALTH_LOW], ["Fome", UiTheme.HUNGER], ["Chefe", UiTheme.BOSS], ["Progresso", UiTheme.PROGRESS]])
	var classes := []
	for id: String in UiTheme.CLASS_COLORS:
		classes.append([{"guardian": "Guardião", "arcanist": "Arcanista", "ranger": "Patrulheiro", "druid": "Druida"}[id], UiTheme.CLASS_COLORS[id]])
	_swatches(_section(left, "Classes (só a classe usa a sua cor)"), classes)
	var res := []
	for id: String in GameData.RESOURCES:
		res.append([Kit.resource_name(id), Kit.resource_color(id)])
	_swatches(_section(left, "Recursos (cor vem de GameData.RESOURCES)"), res)

	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 12)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	var type := _section(right, "Tipografia")
	for entry: Array in [[UiTheme.FONT_DISPLAY, "Display 40 · A noite chegou", true], [UiTheme.FONT_TITLE, "Título 28 · Ecos do Ermo", true], [UiTheme.FONT_HEADING, "Cabeçalho 20 · Bancada", true], [UiTheme.FONT_BODY, "Corpo 16 · Segure E para fabricar", false], [UiTheme.FONT_SMALL, "Pequeno 14 · +1 madeira por golpe", false], [UiTheme.FONT_CAPTION, "Legenda 12 · Arrancada · Shift", false]]:
		type.add_child(Kit.label(entry[1], entry[0], UiTheme.GOLD if entry[2] else UiTheme.TEXT, entry[2]))
	type.add_child(Kit.label("Serifada (Cinzel/Georgia) só para títulos e nomes. Corpo em Segoe UI. Nada abaixo de 12.", UiTheme.FONT_CAPTION, UiTheme.TEXT_MUTED))
	var spacing := _section(right, "Espaço e forma")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	spacing.add_child(row)
	for s: int in [UiTheme.SPACE_XS, UiTheme.SPACE_S, UiTheme.SPACE_M, UiTheme.SPACE_L, UiTheme.SPACE_XL]:
		var col := VBoxContainer.new()
		var block := ColorRect.new()
		block.color = Color(UiTheme.GOLD, 0.6)
		block.custom_minimum_size = Vector2(s, s)
		block.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(block)
		col.add_child(Kit.label(str(s), UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM))
		row.add_child(col)
	var shapes := HBoxContainer.new()
	shapes.add_theme_constant_override("separation", 14)
	spacing.add_child(shapes)
	for entry: Array in [["Raio 4 · cartão, slot, barra", "normal"], ["Raio 8 · janela, moldura", "frame"]]:
		var c: PanelContainer = Kit.card() if entry[1] == "normal" else Kit.hud_frame()
		c.custom_minimum_size = Vector2(190, 44)
		c.add_child(Kit.label(entry[0], UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM))
		shapes.add_child(c)
	var rules := _section(right, "Regras")
	for line: String in [
		"• Janela (com rebites e divisor) = menu que você abre. Moldura leve = o que fica na tela.",
		"• Ouro marca o que importa e o que está selecionado. Vermelho só quando falta algo.",
		"• Vermelho e roxo no MUNDO são dos inimigos (avisos no chão, fendas).",
		"• Cada classe tem uma cor: habilidade, destaque do slot e árvore usam só ela.",
		"• Toda espera é recarga circular no ícone, com segundos e um brilho quando volta.",
		"• Custos sempre com o losango da cor do recurso; vermelho quando falta.",
	]:
		rules.add_child(Kit.label(line, UiTheme.FONT_SMALL, UiTheme.TEXT))
	await _shot("01_tokens")


# --- Sheet 2: components ------------------------------------------------------------

func _sheet_components() -> void:
	var page := _page("Ermo UI — Componentes", "scripts/ui/ui_kit.gd")
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 22)
	page.add_child(cols)

	# Column 1: window with tabs and cards.
	var win: Dictionary = Kit.window("Janela", "subtítulo / estado")
	var wroot: PanelContainer = win["root"]
	wroot.custom_minimum_size = Vector2(420, 0)
	cols.add_child(wroot)
	var body: VBoxContainer = win["body"]
	body.add_child(Kit.tabs(["Aba ativa", "Outra", "Mais uma"], 0))
	var stash := {"wood": 6, "stone": 5, "essence": 1, "hide": 0}
	for entry: Array in [["normal", "Cartão normal", "Pode fabricar", {"wood": 4, "stone": 5}], ["selected", "Selecionado", "Contorno ouro 2 px", {"wood": 6}], ["done", "Feito", "Já fabricado", {"wood": 6, "stone": 2}], ["locked", "Bloqueado", "Precisa da forja", {"iron": 8, "hide": 2}]]:
		var c := Kit.card(entry[0])
		var inner := VBoxContainer.new()
		inner.add_theme_constant_override("separation", 2)
		c.add_child(inner)
		var top := HBoxContainer.new()
		inner.add_child(top)
		top.add_child(Kit.label(entry[1], UiTheme.FONT_BODY, UiTheme.TEXT if entry[0] != "locked" else UiTheme.TEXT_MUTED, true))
		var grow := Control.new()
		grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(grow)
		if entry[0] == "done":
			top.add_child(Kit.tag("✓ Fabricado", UiTheme.OK))
		elif entry[0] == "locked":
			top.add_child(Kit.tag("Forja", UiTheme.TEXT_MUTED))
		inner.add_child(Kit.label(entry[2], UiTheme.FONT_SMALL, UiTheme.TEXT_DIM))
		inner.add_child(Kit.cost_line(entry[3], stash))
		body.add_child(c)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	body.add_child(buttons)
	for kind: String in ["primary", "secondary", "accent", "danger"]:
		buttons.add_child(Kit.button({"primary": "Fabricar", "secondary": "Voltar", "accent": "Entrar", "danger": "Sair"}[kind], kind))

	# Column 2: HUD pieces.
	var hud := VBoxContainer.new()
	hud.add_theme_constant_override("separation", 12)
	hud.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(hud)
	var frame_box := _section(hud, "Moldura do HUD · barras")
	var frame := Kit.hud_frame()
	frame.custom_minimum_size.x = 300
	frame.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	frame_box.add_child(frame)
	var fb := VBoxContainer.new()
	fb.add_theme_constant_override("separation", 6)
	frame.add_child(fb)
	fb.add_child(Kit.meter(UiTheme.HEALTH, 16, 0.78, "117 / 150"))
	fb.add_child(Kit.meter(UiTheme.HEALTH_LOW, 16, 0.22, "33 / 150"))
	fb.add_child(Kit.meter(UiTheme.HUNGER, 8, 0.64))
	fb.add_child(Kit.meter(UiTheme.PROGRESS, 6, 0.4))

	var slots_box := _section(hud, "Slot de habilidade · recarga circular, cargas, ativo, indisponível")
	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", 6)
	slots_box.add_child(slots)
	var ready := Kit.ability_slot(_icon("swords"), "J", "Pronto", UiTheme.GOLD)
	var cd := Kit.ability_slot(_icon("shield"), "Q", "Recarga", UiTheme.CLASS_COLORS["guardian"])
	cd.set_cooldown(6.3, 10.0)
	var short := Kit.ability_slot(_icon("sparkles"), "Q", "Arcanista", UiTheme.CLASS_COLORS["arcanist"])
	short.set_cooldown(0.6, 8.0)
	var charges := Kit.ability_slot(_icon("bolt"), "Shift", "2 cargas", UiTheme.INFO)
	charges.set_charges(1, 2)
	charges.set_cooldown(1.4, 2.5)
	var on := Kit.ability_slot(_icon("hammer"), "B", "Ativo", UiTheme.GOLD)
	on.active = true
	var off := Kit.ability_slot(_icon("hand-grab"), "E", "Sem alvo", UiTheme.GOLD)
	off.disabled = true
	for s: Control in [ready, cd, short, charges, on, off]:
		slots.add_child(s)

	var res_box := _section(hud, "Recursos · custo · etiquetas · teclas")
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 14)
	res_box.add_child(chips)
	chips.add_child(Kit.resource_chip("wood", 12, 70))
	chips.add_child(Kit.resource_chip("stone", 70, 70))
	chips.add_child(Kit.resource_chip("essence", 4))
	chips.add_child(Kit.resource_chip("copper", 3, -1, true))
	res_box.add_child(Kit.cost_line({"wood": 4, "stone": 8, "essence": 2}, {"wood": 12, "stone": 5, "essence": 4}))
	var tags := HBoxContainer.new()
	tags.add_theme_constant_override("separation", 6)
	res_box.add_child(tags)
	tags.add_child(Kit.tag("Guardião", UiTheme.CLASS_COLORS["guardian"]))
	tags.add_child(Kit.tag("Arcanista", UiTheme.CLASS_COLORS["arcanist"]))
	tags.add_child(Kit.tag("Patrulheiro", UiTheme.CLASS_COLORS["ranger"]))
	tags.add_child(Kit.tag("Druida", UiTheme.CLASS_COLORS["druid"]))
	tags.add_child(Kit.tag("Nível 3", UiTheme.INFO))
	for k: String in ["E", "B", "Esc", "Shift"]:
		tags.add_child(Kit.key_badge(k))

	var fb2 := _section(hud, "Aviso de interação · notificações")
	var p: Dictionary = Kit.prompt("E", "Cortar árvore", 0.45)
	(p["root"] as Control).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	(p["root"] as Control).custom_minimum_size.x = 260
	fb2.add_child(p["root"])
	var toasts := HBoxContainer.new()
	toasts.add_theme_constant_override("separation", 8)
	fb2.add_child(toasts)
	toasts.add_child(Kit.toast("Bancada construída", "ok"))
	toasts.add_child(Kit.toast("Estoque cheio", "warn"))
	toasts.add_child(Kit.toast("A fogueira está caindo!", "danger"))
	await _shot("02_components")


# --- Sheets 3-5: in the game ---------------------------------------------------------

func _in_game() -> void:
	for child in _layer.get_children():
		child.queue_free()
	change_scene_to_file(MAIN_SCENE)
	await scene_changed
	await _frames(5)
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud.name_input.text = "Aventureiro"
	hud.port_input.text = "57491"
	hud.start_host()
	var players_root := current_scene.get_node("Players")
	var deadline := Time.get_ticks_msec() + 10000
	while players_root.get_child_count() == 0 and Time.get_ticks_msec() < deadline:
		await create_timer(0.05).timeout
	var player: Node3D = players_root.get_child(0)
	var director: Node = current_scene.get_node("GameDirector")
	await _frames(10)
	director.get("stash")["wood"] = 60
	director.get("stash")["stone"] = 30
	player.global_position = Vector3(-4.5, 0.1, -2.5)
	await _frames(2)
	for entry: Array in [["tent", Vector3(-6.5, 0, -4.0), 340.0], ["wall", Vector3(-6.6, 0, -0.6), 90.0], ["wall", Vector3(-6.6, 0, 1.8), 90.0], ["torch", Vector3(-1.0, 0, -2.5), 0.0], ["workbench", Vector3(-2.4, 0, -4.6), 0.0]]:
		director.rpc_id(1, "request_place", entry[0], entry[1], entry[2])
	director.get("stash")["wood"] = 12
	director.get("stash")["stone"] = 7
	director.get("stash")["essence"] = 4
	director.call("_enter_phase", "day")
	director.set("phase_time", director.get("phase_length") * 0.45)
	player.global_position = Vector3(-3.6, 0.05, 2.6)
	player.get_node("VisualRoot").rotation.y = deg_to_rad(35.0)
	player.reset_physics_interpolation()
	var game_hud: Control = current_scene.find_child("GameHud", true, false)
	await create_timer(2.5).timeout
	game_hud.visible = false
	game_hud.process_mode = Node.PROCESS_MODE_DISABLED

	var layer := CanvasLayer.new()
	layer.layer = 40
	current_scene.add_child(layer)
	var overlay := Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(overlay)
	_build_hud(overlay)
	await create_timer(0.4).timeout
	await _shot("03_hud")

	var dim := ColorRect.new()
	dim.color = Color(0, 0.02, 0.02, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var menu := _room_menu(director)
	overlay.add_child(menu)
	await _frames(3)
	menu.position = (Vector2(1280, 720) - menu.size) * 0.5
	await _shot("04_room_menu")
	menu.queue_free()
	var craft := _craft_window(director)
	overlay.add_child(craft)
	await _frames(3)
	craft.position = (Vector2(1280, 720) - craft.size) * 0.5
	await _shot("05_crafting")
	hud.leave_button.pressed.emit()
	await _frames(3)


func _anchor(node: Control, parent: Control, preset: Control.LayoutPreset, offset: Vector2) -> void:
	parent.add_child(node)
	node.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE)
	node.position += offset


func _build_hud(overlay: Control) -> void:
	# Top left: current objective, in a small frame instead of loose text.
	var goal := Kit.hud_frame(UiTheme.SPACE_S)
	var grow := HBoxContainer.new()
	grow.add_theme_constant_override("separation", 8)
	goal.add_child(grow)
	grow.add_child(Kit.tag("Objetivo", UiTheme.GOLD))
	grow.add_child(Kit.label("Construa sua cabana", UiTheme.FONT_SMALL))
	grow.add_child(Kit.label("0/1", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM))
	_anchor(goal, overlay, Control.PRESET_TOP_LEFT, Vector2(16, 14))

	# Top center: toast.
	var t := Kit.toast("Bancada construída por Aventureiro", "ok")
	_anchor(t, overlay, Control.PRESET_CENTER_TOP, Vector2(0, 14))

	# Top right: minimap + day pill.
	var mini := Minimap.new()
	overlay.add_child(mini)
	mini.anchor_left = 1.0
	mini.anchor_right = 1.0
	mini.offset_left = -184
	mini.offset_right = -16
	mini.offset_top = 12
	mini.offset_bottom = 180
	var day := Kit.hud_frame(UiTheme.SPACE_S)
	day.custom_minimum_size.x = 168
	var dbox := VBoxContainer.new()
	dbox.add_theme_constant_override("separation", 4)
	day.add_child(dbox)
	var drow := HBoxContainer.new()
	drow.alignment = BoxContainer.ALIGNMENT_CENTER
	drow.add_theme_constant_override("separation", 6)
	dbox.add_child(drow)
	var sun := TextureRect.new()
	sun.texture = _icon("sun")
	sun.custom_minimum_size = Vector2(18, 18)
	sun.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sun.modulate = UiTheme.WARN
	drow.add_child(sun)
	drow.add_child(Kit.label("Dia 1 · Manhã", UiTheme.FONT_BODY, UiTheme.GOLD, true))
	dbox.add_child(Kit.meter(UiTheme.WARN, 6, 0.55))
	var hint := Kit.label("3:32 até anoitecer", UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dbox.add_child(hint)
	overlay.add_child(day)
	day.anchor_left = 1.0
	day.anchor_right = 1.0
	day.offset_left = -184
	day.offset_right = -16
	day.offset_top = 190

	# Left middle: one ally.
	var ally := Kit.hud_frame(UiTheme.SPACE_S)
	ally.custom_minimum_size.x = 190
	var abox := VBoxContainer.new()
	abox.add_theme_constant_override("separation", 3)
	ally.add_child(abox)
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 6)
	abox.add_child(arow)
	arow.add_child(Kit.label("J2 · Lyra", UiTheme.FONT_SMALL, UiTheme.PARTY_COLORS[1], true))
	var ag := Control.new()
	ag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arow.add_child(ag)
	arow.add_child(Kit.tag("Patrulheiro", UiTheme.CLASS_COLORS["ranger"]))
	abox.add_child(Kit.meter(UiTheme.HEALTH, 8, 0.62))
	_anchor(ally, overlay, Control.PRESET_CENTER_LEFT, Vector2(16, 0))

	# Bottom left: player frame.
	var frame := Kit.hud_frame()
	frame.custom_minimum_size.x = 300
	var fbox := VBoxContainer.new()
	fbox.add_theme_constant_override("separation", 6)
	frame.add_child(fbox)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 6)
	fbox.add_child(name_row)
	name_row.add_child(Kit.label("Aventureiro", UiTheme.FONT_HEADING, UiTheme.TEXT, true))
	var ng := Control.new()
	ng.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(ng)
	name_row.add_child(Kit.tag("Nv 3", UiTheme.INFO))
	name_row.add_child(Kit.tag("Guardião", UiTheme.CLASS_COLORS["guardian"]))
	fbox.add_child(Kit.meter(UiTheme.HEALTH, 16, 0.86, "129 / 150"))
	var hunger := HBoxContainer.new()
	hunger.add_theme_constant_override("separation", 6)
	fbox.add_child(hunger)
	hunger.add_child(Kit.label("Fome", UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM))
	hunger.add_child(Kit.meter(UiTheme.HUNGER, 7, 0.82))
	var quick := HBoxContainer.new()
	quick.add_theme_constant_override("separation", 6)
	fbox.add_child(quick)
	quick.add_child(Kit.key_badge("H"))
	quick.add_child(Kit.label("Poção 0", UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM))
	quick.add_child(Kit.key_badge("G"))
	quick.add_child(Kit.label("Fruta 2", UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM))
	quick.add_child(Kit.key_badge("Tab"))
	quick.add_child(Kit.label("Mochila", UiTheme.FONT_CAPTION, UiTheme.TEXT_DIM))
	_anchor(frame, overlay, Control.PRESET_BOTTOM_LEFT, Vector2(16, -14))

	# Bottom center: prompt above the ability bar.
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	var accent: Color = UiTheme.CLASS_COLORS["guardian"]
	var slots := [
		Kit.ability_slot(_icon("swords"), "J", "Atacar", UiTheme.GOLD),
		Kit.ability_slot(_icon("arrow-big-up"), "Espaço", "Pular", UiTheme.GOLD),
		Kit.ability_slot(_icon("bolt"), "Shift", "Arrancada", UiTheme.GOLD),
		Kit.ability_slot(_icon("shield"), "Q", "Brado", accent),
		Kit.ability_slot(_icon("hand-grab"), "E", "Interagir", UiTheme.GOLD),
		Kit.ability_slot(_icon("hammer"), "B", "Construir", UiTheme.GOLD),
	]
	(slots[2] as Kit.AbilitySlot).set_charges(1, 2)
	(slots[2] as Kit.AbilitySlot).set_cooldown(1.2, 2.5)
	(slots[3] as Kit.AbilitySlot).set_cooldown(5.4, 10.0)
	(slots[4] as Kit.AbilitySlot).active = true
	for s: Control in slots:
		bar.add_child(s)
	_anchor(bar, overlay, Control.PRESET_CENTER_BOTTOM, Vector2(0, -12))
	var p: Dictionary = Kit.prompt("E", "Cortar árvore", 0.45)
	(p["root"] as Control).custom_minimum_size.x = 250
	_anchor(p["root"], overlay, Control.PRESET_CENTER_BOTTOM, Vector2(0, -104))


func _room_menu(director: Node) -> Control:
	var win: Dictionary = Kit.window("Dia 1 — Exploração", "Host :57491 · 1/4")
	var root: PanelContainer = win["root"]
	root.custom_minimum_size = Vector2(560, 0)
	var body: VBoxContainer = win["body"]
	body.add_child(Kit.tabs(["Objetivos", "Estoque", "Sala"], 0))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	body.add_child(list)
	for entry: Array in [[true, "Monte uma bancada onde quiser", "1/1"], [false, "Construa sua cabana", "0/1"], [false, "Fabrique uma picareta de pedra", ""], [false, "Construa uma forja para fundir minério", "0/1"], [false, "Traga ferro da caverna", ""]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var mark := Kit.Swatch.new(UiTheme.OK if entry[0] else UiTheme.SURFACE_DEEP, 12.0)
		row.add_child(mark)
		var text := Kit.label(entry[1], UiTheme.FONT_BODY, UiTheme.TEXT_MUTED if entry[0] else UiTheme.TEXT)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		row.add_child(Kit.label(entry[2], UiTheme.FONT_SMALL, UiTheme.OK if entry[0] else UiTheme.TEXT_DIM))
		list.add_child(row)
	body.add_child(Kit.label("ESTOQUE DO GRUPO", UiTheme.FONT_CAPTION, UiTheme.GOLD))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 18)
	body.add_child(grid)
	var stash: Dictionary = director.get("stash")
	var cap := int(director.call("stash_cap"))
	for res: String in GameData.RESOURCES:
		grid.add_child(Kit.resource_chip(res, int(stash.get(res, 0)), -1 if res == "essence" else cap, true))
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 8)
	body.add_child(actions)
	actions.add_child(Kit.button("Salvar mundo", "secondary"))
	actions.add_child(Kit.button("Sair da sala", "danger"))
	var foot := Kit.label("Esc fechar · Q/E trocar aba", UiTheme.FONT_CAPTION, UiTheme.TEXT_MUTED)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(foot)
	return root


func _craft_window(director: Node) -> Control:
	var stash: Dictionary = director.get("stash")
	var win: Dictionary = Kit.window("Bancada", "Equipamento pessoal · pago pelo estoque do grupo")
	var root: PanelContainer = win["root"]
	root.custom_minimum_size = Vector2(700, 0)
	var body: VBoxContainer = win["body"]
	body.add_child(Kit.tabs(["Na mão", "Bancada", "Forja 🔒", "Mesa arcana 🔒"], 1))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	body.add_child(grid)
	var entries := [
		["done", "Machado Afiado", "+1 madeira por golpe", {"wood": 6, "stone": 2}, ""],
		["selected", "Picareta de Pedra", "Extrai cobre", {"wood": 4, "stone": 5}, ""],
		["normal", "Arma Temperada", "+20% de dano", {"wood": 4, "stone": 8, "essence": 2}, ""],
		["normal", "Armadura de Couro", "+25 de vida máxima", {"fiber": 3, "hide": 4}, ""],
		["normal", "Poção de Cura", "Restaura 42 de vida", {"fiber": 2, "essence": 1}, "Druida +1"],
		["locked", "Cabana", "Construção · desbloqueia o Refúgio", {"wood": 20, "stone": 8}, "Nível 2"],
	]
	for entry: Array in entries:
		var c := Kit.card(entry[0], Vector2(330, 0))
		var inner := VBoxContainer.new()
		inner.add_theme_constant_override("separation", 3)
		c.add_child(inner)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 6)
		inner.add_child(top)
		top.add_child(Kit.label(entry[1], UiTheme.FONT_BODY + 1, UiTheme.TEXT_MUTED if entry[0] in ["done", "locked"] else UiTheme.TEXT, true))
		var g := Control.new()
		g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(g)
		if entry[0] == "done":
			top.add_child(Kit.tag("✓ Fabricado", UiTheme.OK))
		elif entry[0] == "locked":
			top.add_child(Kit.tag(entry[4], UiTheme.TEXT_MUTED))
		elif not str(entry[4]).is_empty():
			top.add_child(Kit.tag(entry[4], UiTheme.CLASS_COLORS["druid"]))
		inner.add_child(Kit.label(entry[2], UiTheme.FONT_SMALL, UiTheme.TEXT_DIM))
		inner.add_child(Kit.cost_line(entry[3], stash if entry[0] != "done" else {}))
		grid.add_child(c)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	body.add_child(foot)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 12)
	chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(chips)
	var cap := int(director.call("stash_cap"))
	for res: String in ["wood", "stone", "fiber", "hide"]:
		chips.add_child(Kit.resource_chip(res, int(stash.get(res, 0)), cap))
	chips.add_child(Kit.resource_chip("essence", int(stash.get("essence", 0))))
	foot.add_child(Kit.button("Fabricar", "primary"))
	var hint := Kit.label("1-6 escolher · J fabricar · Q/E trocar estação · Esc fechar", UiTheme.FONT_CAPTION, UiTheme.TEXT_MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(hint)
	return root


# --- Helpers ---------------------------------------------------------------------------

func _shot(shot_name: String) -> void:
	await _frames(3)
	var image := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(_out)
	image.save_png(_out.path_join(shot_name + ".png"))


func _frames(count: int) -> void:
	for i in count:
		await process_frame

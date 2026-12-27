extends Control
## Primeira tela: aparece na hora e segura o lugar enquanto o mundo é montado.
## O servidor sem janela passa por aqui direto.
const WorldBuild = preload("res://scripts/core/world_build.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const WoodlandArt = preload("res://scripts/ui/woodland_art.gd")
const WORLD := "res://scenes/world/main.tscn"
const BACKDROP_PATH := "res://assets/ui/art/loading_backdrop.png"

var _line: Label
var _bar: ProgressBar


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	var base := ColorRect.new()
	base.color = UiTheme.CHARCOAL
	base.set_anchors_preset(PRESET_FULL_RECT)
	add_child(base)

	var backdrop := TextureRect.new()
	backdrop.texture = load(BACKDROP_PATH)
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.set_anchors_preset(PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	# Vinheta discreta + gradiente suave apenas na base (a arte já traz o logo pintado no céu).
	add_child(_vignette_overlay())
	add_child(_gradient_band(false, Color(0.071, 0.055, 0.047, 0.0), Color(0.071, 0.055, 0.047, 0.86), 0.30))

	# Rodapé de carregamento no estilo Woodland (brasões, barra dourada e dica).
	var dock := MarginContainer.new()
	dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 0)
	dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dock.add_theme_constant_override("margin_bottom", 24)
	dock.add_theme_constant_override("margin_left", 32)
	dock.add_theme_constant_override("margin_right", 32)
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dock)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 10)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.add_child(column)

	# Linha ornamental com os 4 brasões de classe.
	var crests := HBoxContainer.new()
	crests.alignment = BoxContainer.ALIGNMENT_CENTER
	crests.add_theme_constant_override("separation", 14)
	crests.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(crests)
	crests.add_child(_hairline(110))
	for class_id: String in ["guardian", "ranger", "arcanist", "druid", "necromancer"]:
		var crest := TextureRect.new()
		crest.texture = WoodlandArt.class_crest(class_id)
		crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		crest.custom_minimum_size = Vector2(28, 28)
		crest.modulate = Color(1.0, 0.96, 0.88, 0.92)
		crests.add_child(crest)
	crests.add_child(_hairline(110))

	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(head)

	var star := TextureRect.new()
	star.texture = WoodlandArt.four_star_icon(14, UiTheme.PARCHMENT, UiTheme.CHARCOAL)
	star.custom_minimum_size = Vector2(14, 14)
	star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(star)

	_line = _text("Preparando o Ermo…", 20, UiTheme.TEXT, true)
	head.add_child(_line)

	var bar_wrap := HBoxContainer.new()
	bar_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	bar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(bar_wrap)

	_bar = _gold_bar()
	_bar.custom_minimum_size = Vector2(420, 7)
	_bar.value = 18.0
	bar_wrap.add_child(_bar)

	column.add_child(_text(
		"O restante do mundo é montado enquanto você escolhe seu herói.",
		13,
		UiTheme.TEXT_DIM,
		false
	))
	_open()


func _text(what: String, size: int, color: Color, is_title: bool) -> Label:
	var label := Label.new()
	label.text = what
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.05, 0.03, 0.02, 0.85))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_font_override("font", UiTheme.title_font() if is_title else UiTheme.body_font())
	return label


func _hairline(width: float) -> Control:
	var holder := CenterContainer.new()
	holder.custom_minimum_size = Vector2(width, 28)
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(width, 1)
	line.color = Color(UiTheme.PARCHMENT.r, UiTheme.PARCHMENT.g, UiTheme.PARCHMENT.b, 0.45)
	holder.add_child(line)
	return holder


func _gold_bar() -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 100.0
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.07, 0.055, 0.047, 0.88)
	track.border_color = UiTheme.IRON_LIGHT
	track.set_border_width_all(1)
	track.set_corner_radius_all(2)
	var fill := StyleBoxFlat.new()
	fill.bg_color = UiTheme.PARCHMENT
	fill.set_corner_radius_all(1)
	fill.set_content_margin_all(0)
	bar.add_theme_stylebox_override("background", track)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func _gradient_band(from_top: bool, start_color: Color, end_color: Color, height_ratio: float) -> TextureRect:
	var grad := Gradient.new()
	grad.set_color(0, start_color)
	grad.set_color(1, end_color)
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_from = Vector2(0.5, 0.0)
	tex.fill_to = Vector2(0.5, 1.0)
	tex.width = 4
	tex.height = 128
	var rect := TextureRect.new()
	rect.texture = tex
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.anchor_left = 0.0
	rect.anchor_right = 1.0
	if from_top:
		rect.anchor_top = 0.0
		rect.anchor_bottom = height_ratio
	else:
		rect.anchor_top = 1.0 - height_ratio
		rect.anchor_bottom = 1.0
	return rect


func _vignette_overlay() -> ColorRect:
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
void fragment() {
	vec2 uv = UV - vec2(0.5);
	float dist = length(uv * vec2(1.05, 1.15));
	float alpha = smoothstep(0.38, 0.92, dist) * 0.34;
	COLOR = vec4(0.071, 0.055, 0.047, alpha);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var rect := ColorRect.new()
	rect.material = mat
	rect.set_anchors_preset(PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## Carrega no fio principal de propósito: em segundo plano, com a placa de vídeo compilando os
## efeitos ao mesmo tempo, o jogo exportado travava aqui.
func _open() -> void:
	for i in 3:      # a tela aparece antes de o carregamento segurar a janela
		await get_tree().process_frame
	_line.text = "Despertando os caminhos e mares…"
	_bar.value = 38.0
	for i in 2:
		await get_tree().process_frame
	var packed := load(WORLD) as PackedScene
	_line.text = "Abrindo os portões do Ermo…"
	_bar.value = 92.0
	for i in 2:
		await get_tree().process_frame
	if DisplayServer.get_name() == "headless" or NetworkManager.dedicated:
		get_tree().change_scene_to_packed(packed)
		return
	# As telas entram já; o mundo é montado em fatias atrás delas (world_manager.gd).
	WorldBuild.sliced = true
	var world := packed.instantiate()
	world.call("hold_back")
	var tree := get_tree()
	tree.root.add_child(world)
	tree.current_scene = world
	queue_free()

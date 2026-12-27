extends Node
## Gerenciador global de tela, vídeo e qualidade gráfica (autoload RenderQuality).
## Controla: modo de tela (Janela / Tela Cheia / Exclusiva), atalho F11 / Alt+Enter,
## qualidade gráfica (Baixo / Médio / Alto), V-Sync, limite de FPS, supersampling
## e contador discreto de FPS. Persiste em user://display_settings.cfg.

signal settings_changed

const SETTINGS_PATH := "user://display_settings.cfg"
const TARGET_HEIGHT := 1620.0
const MAX_SCALE := 2.0
const FORWARD_TARGET_HEIGHT := 1080.0
const FORWARD_MAX_SCALE := 1.0

var display_mode := "windowed"     # "windowed", "fullscreen", "exclusive"
var quality := "high"              # "low", "medium", "high"
var vsync := true
var fps_cap := 0                   # 0 = auto, ou 30 / 60 / 90 / 120
var show_fps := false
var screen_shake := true           # tremor, tranco e pulso de zoom da câmera

var _fps_layer: CanvasLayer
var _fps_label: Label
var _fps_timer := 0.0
var _last_window_size := Vector2i(1280, 720)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_fps_overlay()
	_load_settings()
	get_window().size_changed.connect(_apply_render_scale)
	apply_all(false)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.keycode == KEY_F11 or (k.keycode == KEY_ENTER and k.alt_pressed):
			toggle_fullscreen()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _fps_label == null or not _fps_label.visible:
		return
	_fps_timer += delta
	if _fps_timer >= 0.25:
		_fps_timer = 0.0
		_fps_label.text = "%d FPS" % Engine.get_frames_per_second()


func is_fullscreen() -> bool:
	var m := DisplayServer.window_get_mode()
	return m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func toggle_fullscreen() -> void:
	set_display_mode("windowed" if is_fullscreen() else "fullscreen")


func set_display_mode(mode: String, persist := true) -> void:
	if not mode in ["windowed", "fullscreen", "exclusive"]:
		mode = "windowed"
	display_mode = mode
	if DisplayServer.get_name() != "headless":
		if mode == "windowed":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			if _last_window_size.x >= 800 and _last_window_size.y >= 600:
				DisplayServer.window_set_size(_last_window_size)
		elif mode == "exclusive":
			if not is_fullscreen():
				_last_window_size = DisplayServer.window_get_size()
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		else:
			if not is_fullscreen():
				_last_window_size = DisplayServer.window_get_size()
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_apply_render_scale()
	if persist:
		_save_settings()
	settings_changed.emit()


func set_quality(level: String, persist := true) -> void:
	if not level in ["low", "medium", "high"]:
		level = "high"
	quality = level
	_apply_quality()
	_apply_render_scale()
	if persist:
		_save_settings()
	settings_changed.emit()


func set_vsync(enabled: bool, persist := true) -> void:
	vsync = enabled
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	if persist:
		_save_settings()
	settings_changed.emit()


func set_fps_cap(cap: int, persist := true) -> void:
	fps_cap = cap if cap in [0, 30, 60, 90, 120] else 0
	_cap_frames(get_window())
	if persist:
		_save_settings()
	settings_changed.emit()


func set_show_fps(enabled: bool, persist := true) -> void:
	show_fps = enabled
	if _fps_label != null:
		_fps_label.visible = show_fps
	if persist:
		_save_settings()
	settings_changed.emit()


func set_screen_shake(enabled: bool) -> void:
	screen_shake = enabled
	_save_settings()
	settings_changed.emit()


func apply_all(persist := false) -> void:
	set_display_mode(display_mode, false)
	set_vsync(vsync, false)
	set_fps_cap(fps_cap, false)
	set_quality(quality, false)
	set_show_fps(show_fps, false)
	if persist:
		_save_settings()


func _apply_quality() -> void:
	var vp := get_viewport()
	if vp != null:
		match quality:
			"low":
				vp.msaa_3d = Viewport.MSAA_DISABLED
			"medium":
				vp.msaa_3d = Viewport.MSAA_2X
			_:
				vp.msaa_3d = Viewport.MSAA_2X
		# FXAA por cima do MSAA borrava a tela inteira: o contorno dos personagens e o
		# detalhe miúdo viravam mancha. Só o Baixo (sem MSAA) fica com ele.
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if quality == "low" else Viewport.SCREEN_SPACE_AA_DISABLED
	var scene := get_tree().current_scene
	if scene != null:
		var we := scene.find_child("WorldEnvironment", true, false) as WorldEnvironment
		if we != null and we.environment != null:
			var env := we.environment
			# SSAO refazia a cena inteira num passe extra (3,3 ms na vila) e, comparando as
			# fotos lado a lado, a diferença mal aparece no cel shading: desligado até no Alto.
			env.ssao_enabled = false
			# SSIL (luz indireta) custava ~1,3 ms na vila e quase não aparece no cel shading:
			# desligado até no Alto para a vila segurar 60 FPS
			env.ssil_enabled = false
			env.volumetric_fog_enabled = quality == "high"
			env.glow_enabled = true      # sem o brilho, golpe e fogo ficavam chapados; custa pouco
		var sun := scene.find_child("Sun", true, false) as DirectionalLight3D
		if sun != null:
			# Sombra fica em todas: sem ela o Baixo virava um tapete chapado, e poupava menos de 1 ms.
			sun.shadow_enabled = true
			# No Alto a sombra tem o dobro de definição e a borda menos borrada.
			sun.shadow_blur = 1.15 if quality == "high" else 1.65
			RenderingServer.directional_shadow_atlas_set_size(4096 if quality == "high" else 2048, true)


func _apply_render_scale() -> void:
	var window := get_window()
	if window == null:
		return
	_cap_frames(window)
	var method := str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "forward_plus"))
	var target_h := FORWARD_TARGET_HEIGHT if method == "forward_plus" else TARGET_HEIGHT
	var max_s := FORWARD_MAX_SCALE if method == "forward_plus" else MAX_SCALE
	var scale := clampf(target_h / maxf(1.0, window.size.y), 1.0, max_s)
	if quality == "low":
		scale = 0.82
	elif quality == "medium":
		scale = 0.88
	# Abaixo do tamanho da tela, o FSR devolve o contorno que a ampliação comum borrava.
	var sharp := method == "forward_plus" and scale < 1.0
	window.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if sharp else Viewport.SCALING_3D_MODE_BILINEAR
	window.fsr_sharpness = 0.4
	window.scaling_3d_scale = scale
	RenderingServer.global_shader_parameter_set("render_scale", scale)


func _cap_frames(window: Window) -> void:
	if fps_cap > 0:
		Engine.max_fps = fps_cap
		return
	var hz := DisplayServer.screen_get_refresh_rate(window.current_screen)
	# Automático = 60 firmes: soltar até os 144 da tela esquentava o PC e fazia o ritmo oscilar na
	# luta. Quem quiser mais escolhe 90 ou 120 nas opções.
	Engine.max_fps = mini(roundi(hz), 60) if hz >= 30.0 else 60


func _build_fps_overlay() -> void:
	_fps_layer = CanvasLayer.new()
	_fps_layer.name = "FpsOverlay"
	_fps_layer.layer = 120
	add_child(_fps_layer)
	_fps_label = Label.new()
	_fps_label.text = "60 FPS"
	_fps_layer.add_child(_fps_label)
	# Keep the debug readout outside the quest tracker at the top left.
	_fps_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_fps_label.offset_left = 14
	_fps_label.offset_top = -28
	_fps_label.offset_bottom = -8
	_fps_label.add_theme_font_size_override("font_size", 13)
	_fps_label.add_theme_color_override("font_color", Color("#d8f0c8"))
	_fps_label.add_theme_constant_override("outline_size", 4)
	_fps_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps_label.visible = false


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "mode", display_mode)
	cfg.set_value("display", "quality", quality)
	cfg.set_value("display", "vsync", vsync)
	cfg.set_value("display", "fps_cap", fps_cap)
	cfg.set_value("display", "show_fps", show_fps)
	cfg.set_value("display", "screen_shake", screen_shake)
	cfg.save(SETTINGS_PATH)


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	display_mode = str(cfg.get_value("display", "mode", "windowed"))
	quality = str(cfg.get_value("display", "quality", "high"))
	vsync = bool(cfg.get_value("display", "vsync", true))
	fps_cap = int(cfg.get_value("display", "fps_cap", 0))
	show_fps = bool(cfg.get_value("display", "show_fps", false))
	screen_shake = bool(cfg.get_value("display", "screen_shake", true))

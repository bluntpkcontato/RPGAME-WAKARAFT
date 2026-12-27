extends PanelContainer
## Retrato do herói no painel de baixo: o próprio modelo 3D, de cabeça e ombros, num
## mundo à parte (SubViewport). Segue a aparência e a classe do jogador local.

const CreatedHero := preload("res://scripts/player/created_hero_visual.gd")
const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const WoodlandArt = preload("res://scripts/ui/woodland_art.gd")
const EDGE := 76
## O retrato só re-renderiza quando a aparência/classe mudam (3 quadros para estabilizar),
## poupando um segundo mundo 3D + esqueleto rodando o tempo todo durante a partida.
var _hero: Node3D
var _key := ""
var _view: SubViewport
var _frames_left := 3


func _process(_delta: float) -> void:
	if _view == null or not is_visible_in_tree():
		return
	if _frames_left > 0:
		_frames_left -= 1
		if _hero != null and _hero.process_mode != Node.PROCESS_MODE_INHERIT:
			_hero.process_mode = Node.PROCESS_MODE_INHERIT
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
		return
	if _hero != null and _hero.process_mode != Node.PROCESS_MODE_DISABLED:
		_hero.process_mode = Node.PROCESS_MODE_DISABLED
	set_process(false)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(EDGE, EDGE)
	var frame := WoodlandArt.frame(WoodlandArt.VITALS_FRAME, 9, 8)
	add_theme_stylebox_override("panel", frame)
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(holder)
	var view := SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_2X
	view.size = Vector2i(EDGE, EDGE)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_view = view
	holder.add_child(view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.48, 0.45)
	view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.0
	sun.rotation_degrees = Vector3(-30, 150, 0)     # luz vindo da frente do rosto
	view.add_child(sun)
	var camera := Camera3D.new()
	camera.fov = 26.0
	view.add_child(camera)
	camera.look_at_from_position(Vector3(0.0, 1.56, -2.35), Vector3(0.0, 1.50, 0.0))
	_hero = CreatedHero.new()
	_hero.set("in_world", false)
	view.add_child(_hero)
	_hero.rotation.y = deg_to_rad(-12.0)


## Atualiza quando a classe ou a aparência mudam.
func show_profile(profile: Dictionary) -> void:
	var key := str(profile.get("class", "")) + "|" + str(profile.get("appearance", {}))
	if key == _key or _hero == null:
		return
	_key = key
	_hero.process_mode = Node.PROCESS_MODE_INHERIT
	_hero.call("apply_profile", profile)
	_frames_left = 3
	set_process(true)
	if _view != null:
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE

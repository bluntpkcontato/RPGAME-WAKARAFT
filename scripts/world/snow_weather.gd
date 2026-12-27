extends GPUParticles3D
## Neve caindo só em alguns lugares das Terras Nevadas. Um emissor só, que segue a câmera;
## fora dos lugares ele some e não custa nada para a placa.

const SnowMap = preload("res://scripts/world/snow_map.gd")

## Lugar (posição local), raio com neve cheia, raio onde ela acaba, força (0 a 1), vento.
const PLACES := [
	[Vector2(8, -122), 34.0, 58.0, 1.0, 1.0],       # Picos de Gelo e Altar do Inverno: nevasca
	[SnowMap.CASTLE, 20.0, 40.0, 0.55, 0.45],       # Forte Caído
	[SnowMap.CABIN, 16.0, 34.0, 0.65, 0.25],        # Cabana Soterrada
	[SnowMap.MURAL, 14.0, 28.0, 0.35, 0.0],         # Paredão do Cervo: flocos calmos
]
const FLAKES := 1500
const LIFE := 3.4
const FADE := 0.35      # quanto a força muda por segundo

## Tempo fechado onde está nevando; day_night_lighting.gd escurece um pouco o dia por ele.
static var gloom := 0.0

var force := 0.0
var _idle := LIFE
var _wind := -1.0
var _process_mat: ParticleProcessMaterial


## Força da neve (x) e do vento (y) num ponto do mundo.
static func at(flat: Vector2) -> Vector2:
	var best := Vector2.ZERO
	for place: Array in PLACES:
		var k := 1.0 - smoothstep(float(place[1]), float(place[2]), (flat - SnowMap.CENTER).distance_to(place[0]))
		if k * float(place[3]) > best.x:
			best = Vector2(k * float(place[3]), float(place[4]))
	return best


func _init() -> void:
	name = "Snowfall"
	amount = FLAKES
	lifetime = LIFE
	visibility_aabb = AABB(Vector3(-40, -30, -40), Vector3(80, 60, 80))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	emitting = false
	amount_ratio = 0.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(17, 8, 17)
	pm.spread = 12.0
	pm.gravity = Vector3(0.12, -0.10, 0.04)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.5
	pm.turbulence_noise_scale = 5.0
	pm.turbulence_influence_min = 0.03
	pm.turbulence_influence_max = 0.09
	pm.scale_min = 0.45
	pm.scale_max = 1.5
	pm.color_ramp = _ramp([0.0, 0.12, 0.85, 1.0], [Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
	process_material = pm
	_process_mat = pm
	_blow(0.0)
	var soft := GradientTexture2D.new()
	soft.width = 32
	soft.height = 32
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.gradient = (_ramp([0.0, 0.50, 0.66, 1.0], [Color.WHITE, Color.WHITE, Color(0.50, 0.68, 0.92, 0.75), Color(0.42, 0.60, 0.88, 0)]) as GradientTexture1D).gradient
	var dot := StandardMaterial3D.new()
	dot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dot.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dot.vertex_color_use_as_albedo = true
	dot.albedo_texture = soft
	var quad := QuadMesh.new()
	quad.size = Vector2(0.21, 0.21)
	quad.material = dot
	draw_pass_1 = quad


func _ramp(offsets: Array, colors: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	var tex := GradientTexture1D.new()
	tex.gradient = g
	return tex


## Sem vento o floco cai devagar e quase reto; na nevasca corre de lado.
func _blow(wind: float) -> void:
	if is_equal_approx(wind, _wind):
		return
	_wind = wind
	_process_mat.direction = Vector3(lerpf(0.35, 2.4, wind), -1.0, lerpf(0.10, 0.8, wind))
	_process_mat.initial_velocity_min = lerpf(1.7, 4.6, wind)
	_process_mat.initial_velocity_max = lerpf(2.8, 7.0, wind)


## Distância da câmera até o chão que ela olha: muda com o zoom.
func _reach(eye: Vector3, ahead: Vector3) -> float:
	var floor_y := SnowMap.height_at(eye.x + ahead.x * 24.0, eye.z + ahead.z * 24.0)
	return clampf((eye.y - floor_y) / maxf(-ahead.y, 0.2), 8.0, 60.0)


func _exit_tree() -> void:
	gloom = 0.0


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var ahead := -camera.global_basis.z
	var here := SnowMap.holds(eye.z) and eye.y < 90.0      # a foto do mapa, tirada do alto, sai sem neve
	var want := Vector2.ZERO
	if here:
		var look := eye + ahead * _reach(eye, ahead)
		want = at(Vector2(look.x, look.z))
	else:
		force = 0.0      # saiu do mapa: some na hora
		_idle = LIFE
	force = move_toward(force, want.x, FADE * delta)
	gloom = force
	_idle = 0.0 if force > 0.01 else _idle + delta
	# os últimos flocos terminam de cair antes de desligar
	var on := _idle < LIFE
	if visible != on:
		visible = on
	if emitting != (force > 0.01):
		emitting = force > 0.01
	if not on:
		return
	amount_ratio = clampf(force, 0.02, 1.0)
	if want.x > 0.0:
		_blow(want.y)
	var drift: Vector3 = _process_mat.direction.normalized() * _process_mat.initial_velocity_max * LIFE * 0.4
	global_position = eye + ahead * _reach(eye, ahead) * 0.72 - drift

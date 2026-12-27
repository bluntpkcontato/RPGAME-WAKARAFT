extends RefCounted
## Gerenciador central de VFX com Effekseer (.efkefc) + GPUParticles3D (texturas CC0 Kenney).
## Todos os efeitos .efkefc listados aqui são 100% centrados na origem (sem offsets de câmera
## JRPG e sem modelos 3D flutuantes), com ajuste automático de terreno (WorldTerrain),
## orientação Godot (-Z forward), physics_interpolation desativada (sem arrasto de pool) e
## pré-aquecimento (warmup) de shaders no carregamento da fase.

const WorldBuild = preload("res://scripts/core/world_build.gd")
const ShaderKeep = preload("res://scripts/core/shader_keep.gd")
const GameVfx = preload("res://scripts/combat/game_vfx.gd")
const VfxPool = preload("res://scripts/combat/vfx_pool.gd")
const PowerModels = preload("res://scripts/combat/power_models.gd")
const EFK_ROOT := "res://assets/vfx/effekseer/"
const CC0_ROOT := "res://assets/vfx/cc0_textures/"

## Catálogo verificado de efeitos .efkefc centrados na origem (0,0,0).
## pitch/yaw corrigem eixos internos do arquivo (ex: anéis XY deitados no chão XZ).
const EFFECTS := {
	# Patrulheiro (Arqueiro)
	"wind_burst": {
		"path": "tktk01/tktk01/Wind1.efkefc",
		"pitch": 0.0, "yaw": 0.0, "ground": false, "y": 0.0,
	},
	"fire_blast": {
		"path": "tktk01/tktk01/Fire4.efkefc",
		"pitch": -PI * 0.5, "yaw": 0.0, "ground": true, "y": 0.22,
	},
	# Guerreiro (Guardião)
	"slash_arc_1": {
		"path": "MAGICALxSPIRAL/MAGICALxSPIRAL/Attack1.efkefc",
		"pitch": 0.0, "yaw": PI * 0.5, "ground": true, "y": 0.1,
	},
	"slash_arc_2": {
		"path": "MAGICALxSPIRAL/MAGICALxSPIRAL/Attack2.efkefc",
		"pitch": 0.0, "yaw": PI * 0.5, "ground": true, "y": 0.1,
	},
	"slash_impact": {
		"path": "MAGICALxSPIRAL/MAGICALxSPIRAL/Attack_Impact.efkefc",
		"pitch": -PI * 0.5, "yaw": 0.0, "ground": true, "y": 0.2,
	},
	"shield_aura": {
		"path": "MAGICALxSPIRAL/MAGICALxSPIRAL/Gohlem_Shield1.efkefc",
		"pitch": 0.0, "yaw": 0.0, "ground": false, "y": 0.0,
	},
	"warcry_roar": {
		"path": "Pierre01/Pierre01/MonsterRoar.efkefc",
		"pitch": -PI * 0.5, "yaw": 0.0, "ground": true, "y": 0.2,
	},
	"holy_judgment": {
		"path": "MAGICALxSPIRAL/MAGICALxSPIRAL/Holy2.efkefc",
		"pitch": 0.0, "yaw": 0.0, "ground": true, "y": 0.16,
	},
	# Maga (Arcanista)
	"magic_circle": {
		"path": "MAGICALxSPIRAL/MAGICALxSPIRAL/MagicArea.efkefc",
		"pitch": 0.0, "yaw": 0.0, "ground": true, "y": 0.14,
	},
	"magic_burst_ice": {
		"path": "MAGICALxSPIRAL/MAGICALxSPIRAL/Magic2_water.efkefc",
		"pitch": 0.0, "yaw": 0.0, "ground": true, "y": 0.18,
	},
	"icicle_spike": {
		"path": "MAGICALxSPIRAL/MAGICALxSPIRAL/Icicle1.efkefc",
		"pitch": 0.0, "yaw": 0.0, "ground": true, "y": 0.05,
	},
	"arcane_barrier": {
		"path": "tktk01/tktk01/Light2.efkefc",
		"pitch": 0.0, "yaw": 0.0, "ground": false, "y": 0.0,
	},
}

const MAX_EFK_POOL := 28
const MAX_GPU_POOL := 28

static var _efk_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}
static var _efk_pool: Array = []
static var _gpu_pool: Array = []
static var _pool_host: Node3D = null
static var _warmed_up := false


static func has_effekseer() -> bool:
	return ClassDB.class_exists(&"EffekseerEmitter3D")


## Converte direção horizontal do mundo para yaw padrão do Godot (-Z forward).
static func yaw_from_aim(aim: Vector3) -> float:
	if aim.x * aim.x + aim.z * aim.z < 0.0001:
		return 0.0
	return atan2(-aim.x, -aim.z)


## Alinha uma posição ao relevo do mapa (igual a PowerFx._mark).
static func snap_ground(at: Vector3, y_offset := 0.15) -> Vector3:
	var ground := WorldTerrain.height_at(at.x, at.z)
	var base_y := ground if absf(at.y - ground) < 2.2 else at.y
	return Vector3(at.x, base_y + y_offset, at.z)


static func _get_pool_host(context: Node) -> Node3D:
	if is_instance_valid(_pool_host) and _pool_host.is_inside_tree():
		return _pool_host
	if context == null or not context.is_inside_tree():
		return null
	_efk_pool.clear()
	_gpu_pool.clear()
	var tree := context.get_tree()
	var root_node: Node = tree.current_scene if tree.current_scene != null else tree.root
	_pool_host = Node3D.new()
	_pool_host.name = "EffekseerVfxPool"
	_pool_host.top_level = true
	_pool_host.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root_node.add_child(_pool_host)
	return _pool_host


static func get_effect(key: String) -> Resource:
	if _efk_cache.has(key):
		return _efk_cache[key]
	var spec: Dictionary = EFFECTS.get(key, {})
	if spec.is_empty():
		return null
	var full := EFK_ROOT + str(spec["path"])
	if not ResourceLoader.exists(full):
		return null
	var res := ResourceLoader.load(full)
	if res != null:
		_efk_cache[key] = res
	return res


static func get_texture(tex_name: String) -> Texture2D:
	if _tex_cache.has(tex_name):
		return _tex_cache[tex_name]
	var full := CC0_ROOT + tex_name + ("" if tex_name.ends_with(".png") else ".png")
	if not ResourceLoader.exists(full):
		return null
	var tex := ResourceLoader.load(full) as Texture2D
	if tex != null:
		_tex_cache[tex_name] = tex
	return tex


## Pré-carrega efeitos/texturas e compila shaders (GPUParticles3D + Effekseer) fora da câmera.
static func warmup(host: Node) -> void:
	if _warmed_up or host == null or not host.is_inside_tree():
		return
	_warmed_up = true
	var pool_host := _get_pool_host(host)
	if pool_host == null:
		return
	GameVfx.warm_up(pool_host)
	await WorldBuild.breathe()
	await PowerModels.warmup()
	for key: String in EFFECTS.keys():
		get_effect(key)
		await WorldBuild.breathe()
	for tex: String in [
		"spark_01", "spark_04", "trace_01", "dirt_01", "magic_03",
		"slash_01", "circle_05", "star_07", "fire_01", "smoke_01",
	]:
		get_texture(tex)
		await WorldBuild.breathe()
		if not is_instance_valid(pool_host):
			return
	var hidden_pos := Vector3(0.0, -120.0, 0.0)
	burst_cc0(pool_host, "spark_01", hidden_pos, Color(1, 1, 1, 0.01), {
		"amount": 2, "lifetime": 0.1, "scale": 0.05, "additive": true,
	})
	burst_cc0(pool_host, "smoke_01", hidden_pos, Color(1, 1, 1, 0.01), {
		"amount": 2, "lifetime": 0.1, "scale": 0.05, "additive": false,
	})
	if has_effekseer():
		play_efk(pool_host, "slash_arc_1", hidden_pos, 0.01, 0.0, 0.0, 2.0, 0.15)


## Reproduz um efeito .efkefc centrado no ponto exato do mapa (com snap de terreno automático).
static func play_efk(
	context: Node,
	effect_key: String,
	at: Vector3,
	scale_val := 0.26,
	yaw := 0.0,
	pitch := 0.0,
	speed := 1.0,
	max_life := 2.4,
	color_tint := Color(1, 1, 1, 1)
) -> Node3D:
	if not has_effekseer() or context == null or not context.is_inside_tree():
		return null
	var spec: Dictionary = EFFECTS.get(effect_key, {})
	if spec.is_empty():
		return null
	var effect := get_effect(effect_key)
	if effect == null:
		return null
	var pool_host := _get_pool_host(context)
	if pool_host == null:
		return null

	var emitter: Node3D = _acquire_efk(pool_host)
	var pos := snap_ground(at, float(spec.get("y", 0.15))) if bool(spec.get("ground", false)) else (at + Vector3(0.0, float(spec.get("y", 0.0)), 0.0))
	var final_pitch := pitch + float(spec.get("pitch", 0.0))
	var final_yaw := yaw + float(spec.get("yaw", 0.0))

	emitter.set(&"effect", effect)
	emitter.set(&"speed", speed)
	emitter.set(&"color", color_tint)
	emitter.set(&"autoplay", false)
	emitter.global_position = pos
	emitter.rotation = Vector3(final_pitch, final_yaw, 0.0)
	emitter.scale = Vector3.ONE * scale_val
	emitter.reset_physics_interpolation()
	emitter.visible = true

	var token := int(emitter.get_meta(&"pool_token", 0)) + 1
	emitter.set_meta(&"pool_token", token)
	emitter.call(&"play")

	if max_life > 0.0:
		var tree := pool_host.get_tree()
		if tree != null:
			tree.create_timer(max_life).timeout.connect(func() -> void:
				if is_instance_valid(emitter) and int(emitter.get_meta(&"pool_token", -1)) == token:
					_release_efk(emitter)
			)
	return emitter


## Anexa um EffekseerEmitter3D centrado em um personagem/nó (ex: escudo ou barreira).
static func attach_efk(
	target: Node3D,
	effect_key: String,
	local_offset := Vector3.ZERO,
	scale_val := 0.24,
	speed := 1.0,
	color_tint := Color(1, 1, 1, 1),
	duration := 0.0
) -> Node3D:
	if not has_effekseer() or not is_instance_valid(target) or not target.is_inside_tree():
		return null
	var spec: Dictionary = EFFECTS.get(effect_key, {})
	var effect := get_effect(effect_key)
	if effect == null:
		return null
	var emitter := ClassDB.instantiate(&"EffekseerEmitter3D") as Node3D
	if emitter == null:
		return null
	emitter.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	emitter.set(&"effect", effect)
	emitter.set(&"speed", speed)
	emitter.set(&"color", color_tint)
	emitter.set(&"autoplay", false)
	target.add_child(emitter)
	emitter.position = local_offset
	emitter.rotation = Vector3(float(spec.get("pitch", 0.0)), float(spec.get("yaw", 0.0)), 0.0)
	emitter.scale = Vector3.ONE * scale_val
	emitter.call(&"play")
	if emitter.has_signal(&"finished"):
		emitter.connect(&"finished", emitter.queue_free, CONNECT_ONE_SHOT)
	if duration > 0.0:
		var tween := emitter.create_tween()
		tween.tween_interval(duration)
		tween.tween_callback(func() -> void:
			if is_instance_valid(emitter):
				if emitter.has_method(&"stop"):
					emitter.call(&"stop")
				emitter.queue_free()
		)
	return emitter


static func _acquire_efk(pool_host: Node3D) -> Node3D:
	while not _efk_pool.is_empty():
		var cached: Variant = _efk_pool.pop_back()
		if is_instance_valid(cached) and (cached as Node3D).is_inside_tree():
			return cached as Node3D
	var emitter := ClassDB.instantiate(&"EffekseerEmitter3D") as Node3D
	emitter.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	emitter.set(&"autoplay", false)
	pool_host.add_child(emitter)
	if emitter.has_signal(&"finished"):
		emitter.connect(&"finished", func() -> void: _release_efk(emitter))
	return emitter


static func _release_efk(emitter: Node3D) -> void:
	if not is_instance_valid(emitter):
		return
	if emitter.has_method(&"stop"):
		emitter.call(&"stop")
	emitter.visible = false
	emitter.global_position = Vector3(0.0, -200.0, 0.0)
	emitter.reset_physics_interpolation()
	if _efk_pool.size() < MAX_EFK_POOL:
		if not _efk_pool.has(emitter):
			_efk_pool.append(emitter)
	else:
		emitter.queue_free()


## Burst único (one_shot) com GPUParticles3D + textura PNG CC0 (Kenney) + Blend Add / Billboard.
static func burst_cc0(
	context: Node,
	tex_name: String,
	at: Vector3,
	color: Color,
	opts := {}
) -> GPUParticles3D:
	if context == null or not context.is_inside_tree():
		return null
	var family := tex_name.get_slice("_", 0)
	if family in ["smoke", "dirt", "flame", "fire"]:
		_lowpoly_burst(context, family, at, color, opts)
		return null
	var pool_host := _get_pool_host(context)
	if pool_host == null:
		return null
	var tex := get_texture(tex_name)
	if tex == null:
		return null

	var p := _acquire_gpu(pool_host)
	var amount: int = int(opts.get("amount", 12))
	var lifetime: float = float(opts.get("lifetime", 0.4))
	var speed_min: float = float(opts.get("speed_min", 2.0))
	var speed_max: float = float(opts.get("speed_max", 5.5))
	var spread: float = float(opts.get("spread", 45.0))
	var dir: Vector3 = opts.get("direction", Vector3.UP)
	if dir.length_squared() < 0.0001:
		dir = Vector3.UP
	dir = dir.normalized()
	var gravity: Vector3 = opts.get("gravity", Vector3(0.0, -4.5, 0.0))
	var scale_val: float = float(opts.get("scale", 0.38))
	var additive: bool = bool(opts.get("additive", true))
	var explosiveness: float = float(opts.get("explosiveness", 0.9))
	var emission_radius: float = float(opts.get("emission_radius", 0.1))
	var pos := snap_ground(at, float(opts.get("ground_offset", 0.2))) if bool(opts.get("ground", false)) else at

	var proc := ShaderKeep.particles(&"effekseer_vfx.burst_cc0")
	proc.direction = dir
	proc.spread = spread
	proc.initial_velocity_min = speed_min
	proc.initial_velocity_max = speed_max
	proc.gravity = gravity
	proc.damping_min = float(opts.get("damping", 1.8))
	proc.damping_max = float(opts.get("damping", 3.2))
	proc.scale_min = scale_val * 0.65
	proc.scale_max = scale_val * 1.2
	proc.angle_min = -180.0
	proc.angle_max = 180.0
	proc.angular_velocity_min = float(opts.get("spin_min", -120.0))
	proc.angular_velocity_max = float(opts.get("spin_max", 120.0))
	if emission_radius > 0.01:
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		proc.emission_sphere_radius = emission_radius

	var grad := Gradient.new()
	grad.set_color(0, Color(color.r, color.g, color.b, color.a))
	grad.set_color(1, Color(color.r, color.g, color.b, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	proc.color_ramp = ramp

	var mat := ShaderKeep.standard(&"effekseer_vfx.burst_cc02")
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = bool(opts.get("no_depth_test", false))

	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = mat

	p.one_shot = true
	p.local_coords = false
	p.amount = maxi(amount, 1)
	p.lifetime = maxf(lifetime, 0.08)
	p.explosiveness = explosiveness
	p.process_material = proc
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.global_position = pos
	p.reset_physics_interpolation()
	p.visible = true

	var token := int(p.get_meta(&"pool_token", 0)) + 1
	p.set_meta(&"pool_token", token)
	p.restart()
	p.emitting = true

	var tree := pool_host.get_tree()
	if tree != null:
		tree.create_timer(lifetime + 0.35).timeout.connect(func() -> void:
			if is_instance_valid(p) and int(p.get_meta(&"pool_token", -1)) == token:
				_release_gpu(p)
		)
	return p


## Fumaça, terra e chama em bolas facetadas (vfx_pool.gd) no lugar das texturas.
static func _lowpoly_burst(context: Node, family: String, at: Vector3, color: Color, opts: Dictionary) -> void:
	var pool: Node3D = VfxPool.get_pool(context)
	if pool == null:
		return
	var pos := snap_ground(at, float(opts.get("ground_offset", 0.2))) if bool(opts.get("ground", false)) else at
	var dir: Vector3 = (opts.get("direction", Vector3.UP) as Vector3).normalized()
	var spread := deg_to_rad(float(opts.get("spread", 45.0)))
	var life := float(opts.get("lifetime", 0.4)) * 1.15
	var size := float(opts.get("scale", 0.38)) * 0.6
	var layer: int = VfxPool.FIRE if family in ["flame", "fire"] else VfxPool.DUST
	var lift := (opts.get("gravity", Vector3(0, 0.4, 0)) as Vector3).y if family != "dirt" else -1.5
	for i in int(opts.get("amount", 12)):
		var side := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized().rotated(dir, randf() * TAU)
		var way := dir.rotated(side, spread * sqrt(randf()))
		var speed := randf_range(float(opts.get("speed_min", 2.0)), float(opts.get("speed_max", 5.5)))
		var tone := Color.WHITE if layer == VfxPool.FIRE else Color(color.lerp(color.lightened(0.15), randf()), 1.0)
		pool.emit(layer, pos + way * randf() * 0.15, way * speed, life * randf_range(0.7, 1.15), size * randf_range(0.6, 1.15), tone, lift, 2.6, 1.5)


## Trilha contínua de partículas CC0 presa a um projétil (flecha, seta explosiva, raio arcano).
static func trail_cc0(
	target: Node3D,
	tex_name: String,
	color: Color,
	opts := {}
) -> GPUParticles3D:
	if not is_instance_valid(target) or not target.is_inside_tree():
		return null
	var tex := get_texture(tex_name)
	if tex == null:
		return null

	var proc := ShaderKeep.particles(&"effekseer_vfx.trail_cc0")
	proc.direction = Vector3(0.0, 0.0, 1.0)
	proc.spread = float(opts.get("spread", 18.0))
	proc.initial_velocity_min = float(opts.get("speed_min", 0.4))
	proc.initial_velocity_max = float(opts.get("speed_max", 1.4))
	proc.gravity = opts.get("gravity", Vector3.ZERO)
	var scale_val: float = float(opts.get("scale", 0.24))
	proc.scale_min = scale_val * 0.65
	proc.scale_max = scale_val * 1.15
	proc.angle_min = -180.0
	proc.angle_max = 180.0

	var grad := Gradient.new()
	grad.set_color(0, Color(color.r, color.g, color.b, color.a))
	grad.set_color(1, Color(color.r, color.g, color.b, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	proc.color_ramp = ramp

	var mat := ShaderKeep.standard(&"effekseer_vfx.trail_cc02")
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = mat

	var p := GPUParticles3D.new()
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	p.local_coords = false
	p.one_shot = false
	p.amount = int(opts.get("amount", 14))
	p.lifetime = float(opts.get("lifetime", 0.22))
	p.process_material = proc
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	target.add_child(p)
	p.position = opts.get("offset", Vector3(0.0, 0.0, 0.2))
	p.emitting = true
	return p


## Emissor circular descendente alinhado ao terreno (Chuva de Flechas do Patrulheiro).
static func area_rain_cc0(
	context: Node,
	at: Vector3,
	radius: float,
	duration: float,
	color: Color,
	tex_name := "trace_01"
) -> GPUParticles3D:
	if context == null or not context.is_inside_tree():
		return null
	var pool_host := _get_pool_host(context)
	var tex := get_texture(tex_name)
	if pool_host == null or tex == null:
		return null

	var p := _acquire_gpu(pool_host)
	var proc := ShaderKeep.particles(&"effekseer_vfx.area_rain_cc0")
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	proc.emission_ring_axis = Vector3.UP
	proc.emission_ring_height = 0.5
	proc.emission_ring_radius = radius
	proc.emission_ring_inner_radius = 0.05
	proc.direction = Vector3(0.14, -1.0, 0.08).normalized()
	proc.spread = 3.0
	proc.initial_velocity_min = 14.0
	proc.initial_velocity_max = 18.0
	proc.gravity = Vector3(0.0, -9.8, 0.0)
	proc.scale_min = 0.4
	proc.scale_max = 0.7

	var grad := Gradient.new()
	grad.set_color(0, Color(color.r, color.g, color.b, 0.9))
	grad.set_color(1, Color(color.r, color.g, color.b, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	proc.color_ramp = ramp

	var mat := ShaderKeep.standard(&"effekseer_vfx.area_rain_cc02")
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var quad := QuadMesh.new()
	quad.size = Vector2(0.28, 1.15)
	quad.material = mat

	p.one_shot = false
	p.local_coords = false
	p.amount = 34
	p.lifetime = 0.4
	p.explosiveness = 0.0
	p.process_material = proc
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.global_position = snap_ground(at, 6.2)
	p.reset_physics_interpolation()
	p.visible = true

	var token := int(p.get_meta(&"pool_token", 0)) + 1
	p.set_meta(&"pool_token", token)
	p.restart()
	p.emitting = true

	var tree := pool_host.get_tree()
	if tree != null:
		tree.create_timer(maxf(duration, 0.2)).timeout.connect(func() -> void:
			if is_instance_valid(p) and int(p.get_meta(&"pool_token", -1)) == token:
				p.emitting = false
		)
		tree.create_timer(maxf(duration, 0.2) + 0.55).timeout.connect(func() -> void:
			if is_instance_valid(p) and int(p.get_meta(&"pool_token", -1)) == token:
				_release_gpu(p)
		)
	return p


## Círculo / aura giratória rente ao terreno (ou presa ao personagem).
static func spinning_ring_cc0(
	parent: Node,
	tex_name: String,
	at: Vector3,
	color: Color,
	radius := 1.35,
	duration := 0.85,
	spin_speed := 3.0,
	follow_target: Node3D = null,
	y_offset := 0.16,
	start_yaw := 0.0
) -> MeshInstance3D:
	if parent == null or not parent.is_inside_tree():
		return null
	var tex := get_texture(tex_name)
	if tex == null:
		return null

	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.0
	var mat := ShaderKeep.standard(&"effekseer_vfx.spinning_ring_cc0")
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = tex
	mat.albedo_color = color

	var node := MeshInstance3D.new()
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.mesh = plane
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var host: Node = follow_target if is_instance_valid(follow_target) else parent
	host.add_child(node)
	if is_instance_valid(follow_target):
		node.position = Vector3(0.0, y_offset, 0.0)
	else:
		node.global_position = snap_ground(at, y_offset)
	node.rotation.y = start_yaw
	node.scale = Vector3.ONE * 0.18

	var tween := node.create_tween()
	tween.set_parallel(true)
	tween.tween_property(node, "scale", Vector3.ONE, minf(0.16, duration * 0.35)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "rotation:y", start_yaw + spin_speed * duration, duration)
	tween.tween_property(mat, "albedo_color:a", 0.0, minf(0.3, duration * 0.45)).set_delay(maxf(duration - 0.3, 0.05))
	tween.chain().tween_callback(node.queue_free)
	return node


static func _acquire_gpu(pool_host: Node3D) -> GPUParticles3D:
	while not _gpu_pool.is_empty():
		var cached: Variant = _gpu_pool.pop_back()
		if is_instance_valid(cached) and (cached as GPUParticles3D).is_inside_tree():
			return cached as GPUParticles3D
	var p := GPUParticles3D.new()
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	p.emitting = false
	pool_host.add_child(p)
	p.finished.connect(func() -> void:
		if p.one_shot:
			_release_gpu(p)
	)
	return p


static func _release_gpu(p: GPUParticles3D) -> void:
	if not is_instance_valid(p):
		return
	p.emitting = false
	p.visible = false
	p.global_position = Vector3(0.0, -200.0, 0.0)
	p.reset_physics_interpolation()
	if _gpu_pool.size() < MAX_GPU_POOL:
		if not _gpu_pool.has(p):
			_gpu_pool.append(p)
	else:
		p.queue_free()

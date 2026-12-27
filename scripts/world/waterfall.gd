extends Node3D
## Cachoeira da Nascente: a água sai do rio de cima, cai em arco numa laje de pedra,
## espirra, escorre por ela e despenca de novo no poço. Atrás da segunda queda
## fica a passagem seca do tesouro (z = -182).

const Falling = preload("res://shaders/waterfall.gdshader")
const Plunge = preload("res://shaders/plunge_pool.gdshader")
const ROCKS := "res://assets/third_party/quaternius-nature/Rock_Medium_%d.gltf"
const X := -45.0
const TOP := 12.07
const GRAVITY := 9.8
const LEDGE_Y := 6.55     # topo da laje
const LEDGE_END := -181.2
const POOL_Y := 0.08

var _path: Array[Dictionary] = []   # {z, y, t, half, foam, tear, alpha}
var _splash_z := 0.0
var _pool_z := 0.0


func _ready() -> void:
	_trace()
	_sheet("WaterfallCurtain0", 0.0, 1.0, 0.0, 1.0)
	_sheet("WaterfallVeil", 0.30, 0.72, 5.3, 0.96)
	_rocks()
	_pool()
	_spray(Vector3(X, LEDGE_Y + 0.35, _splash_z), 4.0, 26, 1.5, 2.6)
	_spray(Vector3(X, 0.35, _pool_z), 4.8, 54, 2.4, 3.6)
	_drops(Vector3(X, LEDGE_Y + 0.2, _splash_z), 4.0, 46, 2.6)
	_drops(Vector3(X, 0.15, _pool_z), 4.8, 90, 3.8)


func _mark(z: float, y: float, t: float, half: float, foam: float, tear: float, alpha := 1.0) -> void:
	_path.append({"z": z, "y": y, "t": t, "half": half, "foam": foam, "tear": tear, "alpha": alpha})


## O caminho da água com o tempo real de cada trecho (queda livre de verdade).
func _trace() -> void:
	var t := 0.0
	for i in 7:   # o rio chega e dobra na beirada
		var k := i / 6.0
		_mark(lerpf(-192.4, -190.3, k), TOP - 0.10 * k * k, t, 4.35, 0.0, 0.05 * k, smoothstep(0.0, 0.6, k))
		t += 0.12
	var speed := 5.0
	var drop := TOP - 0.10 - LEDGE_Y - 0.12
	var long := sqrt(2.0 * drop / GRAVITY)
	for i in range(1, 19):
		var k := i / 18.0
		var s := k * long
		_mark(-190.3 + speed * s, TOP - 0.10 - 0.5 * GRAVITY * s * s, t + s, lerpf(4.35, 4.7, k), smoothstep(0.82, 1.0, k), k * 0.62)
	t += long
	_splash_z = -190.3 + speed * long
	for i in range(1, 9):   # escorre sobre a laje
		var k := i / 8.0
		_mark(lerpf(_splash_z, LEDGE_END, k), LEDGE_Y + 0.12 - 0.16 * k * k, t + k * 0.7, lerpf(4.7, 5.0, k), 1.0 - smoothstep(0.0, 0.75, k), lerpf(0.5, 0.35, k))
	t += 0.7
	var from := LEDGE_Y - 0.04
	long = sqrt(2.0 * (from - POOL_Y) / GRAVITY)
	for i in range(1, 21):
		var k := i / 20.0
		var s := k * long
		_mark(LEDGE_END + 2.9 * s, from - 0.5 * GRAVITY * s * s, t + s, lerpf(5.0, 5.3, k), smoothstep(0.78, 1.0, k), lerpf(0.4, 1.0, k))
	_pool_z = LEDGE_END + 2.9 * long


func _sheet(title: String, lift: float, body: float, seed_by: float, narrow: float) -> void:
	const COLS := 44
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in _path.size():
		var p: Dictionary = _path[r]
		var before: Dictionary = _path[maxi(r - 1, 0)]
		var after: Dictionary = _path[mini(r + 1, _path.size() - 1)]
		var along := Vector3(0, after.y - before.y, after.z - before.z).normalized()
		var out := along.cross(Vector3.RIGHT).normalized()
		if out.y + out.z < 0.0:
			out = -out
		for c in COLS + 1:
			var u := float(c) / COLS * 2.0 - 1.0
			var x: float = u * float(p.half) * narrow
			# Volume: a água vem em cordas grossas, não numa folha lisa.
			var rope := (sin(x * 1.9 + seed_by) * 0.5 + sin(x * 3.7 + seed_by * 2.1 + float(p.t) * 1.2) * 0.3 + sin(x * 6.1) * 0.2)
			var bulge: float = (0.38 * rope + 0.30 * (1.0 - u * u)) * float(p.tear) + lift * smoothstep(0.02, 0.3, p.tear)
			var at := Vector3(X + x, p.y, p.z) + out * bulge
			at.y = maxf(at.y, POOL_Y - 0.05)
			st.set_normal((out + Vector3(cos(x * 1.9 + seed_by) * -0.45 * float(p.tear), 0, 0)).normalized())
			st.set_uv(Vector2(x, p.t))
			st.set_color(Color(p.foam, p.tear, 1.0 - absf(u), p.alpha))
			st.add_vertex(at)
	for r in _path.size() - 1:
		for c in COLS:
			var a := r * (COLS + 1) + c
			for i: int in [a, a + 1, a + COLS + 1, a + 1, a + COLS + 2, a + COLS + 1]:
				st.add_index(i)
	var mat := ShaderMaterial.new()
	mat.shader = Falling
	mat.set_shader_parameter("body", body)
	mat.set_shader_parameter("seed", seed_by)
	var sheet := MeshInstance3D.new()
	sheet.name = title
	sheet.mesh = st.commit()
	sheet.material_override = mat
	sheet.sorting_offset = lift * 10.0
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sheet)


## [modelo, lugar, escala, giro]: laje, ombreiras e as pedras onde a água se parte.
func _rocks() -> void:
	var wet := {}
	for r: Array in [
		[1, Vector3(-49.2, 3.6, -184.2), Vector3(1.75, 1.35, 1.55), 0.4],
		[3, Vector3(-45.0, 3.7, -184.4), Vector3(1.8, 1.28, 1.35), 2.0],
		[2, Vector3(-40.9, 3.9, -184.1), Vector3(1.75, 1.45, 1.7), 4.1],
		[2, Vector3(-51.3, 0.2, -182.6), Vector3(1.0, 2.1, 1.35), 1.2],
		[1, Vector3(-51.7, 5.0, -187.9), Vector3(1.5, 2.3, 1.5), 2.6],
		[3, Vector3(-38.6, 5.2, -188.4), Vector3(1.4, 2.0, 1.3), 5.2],
		[2, Vector3(-50.6, 10.2, -191.9), Vector3(0.8, 1.35, 0.9), 0.7],
		[1, Vector3(-39.5, 10.2, -191.9), Vector3(0.75, 1.25, 0.8), 3.3],
		[2, Vector3(-46.9, 6.1, -182.9), Vector3(0.42, 0.65, 0.42), 1.9],
		[1, Vector3(-42.6, 6.1, -182.5), Vector3(0.36, 0.55, 0.40), 0.2],
		[3, Vector3(-51.2, -0.6, -177.4), Vector3(0.62, 0.75, 0.6), 2.9],
		[1, Vector3(-38.6, -0.7, -176.6), Vector3(0.65, 0.7, 0.6), 1.0],
		[2, Vector3(-47.9, -0.7, -175.4), Vector3(0.40, 0.55, 0.42), 4.4],
		[2, Vector3(-53.4, -0.5, -171.0), Vector3(0.55, 0.6, 0.6), 0.9],
		[3, Vector3(-36.4, -0.5, -170.0), Vector3(0.5, 0.6, 0.5), 5.0],
	]:
		var rock := (load(ROCKS % r[0]) as PackedScene).instantiate() as Node3D
		rock.position = r[1]
		rock.scale = r[2]
		rock.rotation.y = r[3]
		add_child(rock)
		for mi: MeshInstance3D in rock.find_children("*", "MeshInstance3D", true, false):
			for i in mi.mesh.get_surface_count():
				var src := mi.mesh.surface_get_material(i) as BaseMaterial3D
				if src == null:
					continue
				if not wet.has(src):
					var mat := src.duplicate() as BaseMaterial3D
					mat.albedo_color = src.albedo_color * Color(0.95, 0.95, 1.0)
					mat.roughness = 0.42
					wet[src] = mat
				mi.set_surface_override_material(i, wet[src])
	for box: Array in [
		[Vector3(X, 4.9, -184.0), Vector3(12, 2.6, 5.4)],
		[Vector3(-50.9, 2.1, -182), Vector3(1.6, 3.9, 4.6)],
	]:
		var body := StaticBody3D.new()
		body.collision_mask = 0
		body.position = box[0]
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		(shape.shape as BoxShape3D).size = box[1]
		body.add_child(shape)
		add_child(body)


func _pool() -> void:
	var foam := MeshInstance3D.new()
	foam.name = "WaterfallFoam"
	var plane := PlaneMesh.new()
	plane.size = Vector2(25, 34)
	plane.subdivide_width = 60
	plane.subdivide_depth = 80
	foam.mesh = plane
	foam.position = Vector3(X, 0.13, -168.0)
	var mat := ShaderMaterial.new()
	mat.shader = Plunge
	mat.set_shader_parameter("hit", Vector3(X, _pool_z, 4.9))
	foam.material_override = mat
	foam.sorting_offset = -4.0
	foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(foam)


func _emitter(at: Vector3, half: float, amount: int, life: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.position = at
	p.visibility_aabb = AABB(Vector3(-9, -3, -6), Vector3(18, 12, 14))
	p.visibility_range_end = 90.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(half, 0.1, 0.45)
	p.process_material = pm
	add_child(p)
	return p


## Névoa fina que sobe do choque.
func _spray(at: Vector3, half: float, amount: int, life: float, size: float) -> void:
	var p := _emitter(at, half, amount, life)
	var pm := p.process_material as ParticleProcessMaterial
	pm.direction = Vector3(0, 1, 0.8)
	pm.spread = 35.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.7
	pm.gravity = Vector3(0, -0.25, 0.2)
	pm.scale_min = 0.55
	pm.scale_max = 1.2
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 1.0))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	pm.scale_curve = grow_tex
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.26), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	var puff := GradientTexture2D.new()
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(0.5, 0.0)
	puff.gradient = Gradient.new()
	puff.gradient.colors = PackedColorArray([Color(0.92, 0.97, 1.0, 1.0), Color(0.92, 0.97, 1.0, 0.0)])
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = puff
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size * 0.8)
	quad.material = mat
	p.draw_pass_1 = quad
	p.sorting_offset = 8.0


## Gotas que saltam do choque e caem de volta.
func _drops(at: Vector3, half: float, amount: int, power: float) -> void:
	var p := _emitter(at, half, amount, 0.8)
	var pm := p.process_material as ParticleProcessMaterial
	pm.direction = Vector3(0, 1, 0.55)
	pm.spread = 38.0
	pm.initial_velocity_min = power * 0.45
	pm.initial_velocity_max = power
	pm.gravity = Vector3(0, -GRAVITY, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	var drop := SphereMesh.new()
	drop.radius = 0.045
	drop.height = 0.11
	drop.radial_segments = 6
	drop.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#e8f6fd")
	mat.roughness = 0.2
	mat.emission_enabled = true
	mat.emission = Color("#5d7d8a")
	mat.emission_energy_multiplier = 0.4
	drop.material = mat
	p.draw_pass_1 = drop

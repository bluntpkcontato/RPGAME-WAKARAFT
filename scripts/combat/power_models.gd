extends RefCounted
## Construtos 3D modelados no Blender (assets/vfx/models/*.glb) para os poderes dos heróis.
## Extrai e faz cache do Mesh de cada GLB uma única vez e monta coreografias com shader
## espiritual facetado (power_construct.gdshader), aura aditiva Fresnel (power_aura.gdshader)
## e sólidos facetados (power_construct_solid.gdshader).

const POWER_INK := true # Disable here or launch with -- --no-power-ink
const INK_MODELS := [
	"judgment_sword", "aegis_shield", "war_crest", "phantom_blade", "slash_crescent",
	"ice_comet", "ice_spire", "fire_meteor", "magma_fang", "thunder_spear",
	"pierce_lance", "blast_arrow", "spirit_roots", "grove_bloom", "hunter_trap", "shadow_vortex",
	"arcane_ward", "arcane_sigil",
]
static var ink_enabled := POWER_INK and not OS.get_cmdline_user_args().has("--no-power-ink")

const MODEL_ROOT := "res://assets/vfx/models/"
const WorldBuild = preload("res://scripts/core/world_build.gd")
const PowerInk = preload("res://scripts/combat/power_ink.gd")
const CONSTRUCT_SHADER := preload("res://shaders/power_construct.gdshader")
const AURA_SHADER := preload("res://shaders/power_aura.gdshader")
const SOLID_SHADER := preload("res://shaders/power_construct_solid.gdshader")
const SPIRIT_SPHERE_SHADER := preload("res://shaders/power_spirit_sphere.gdshader")
const CRATER_SHADER := preload("res://shaders/crater_rock.gdshader")
const MAGMA_SHADER := preload("res://shaders/magma_rock.gdshader")

const MODELS := [
	"judgment_sword", "celestial_halo", "aegis_shield", "war_crest", "crater_ring",
	"phantom_blade", "slash_crescent", "ice_comet", "ice_spire", "arcane_ward",
	"arcane_sigil", "fire_meteor", "magma_fang", "thunder_spear", "pierce_lance",
	"blast_arrow", "gun_blast", "spirit_sphere", "spirit_roots", "grove_bloom",
	"hunter_trap", "shadow_vortex",
]

static var _mesh_cache: Dictionary = {}
static var _warmed := false


# Only the ink reads vertex normals. Faceted lighting still uses screen derivatives.
# Build once during warmup and leave imported meshes and the additive aura untouched.
static var _ink_meshes := {}


static func _ink_mesh(id: String, source: Mesh) -> Mesh:
	if _ink_meshes.has(id):
		return _ink_meshes[id]
	if not source is ArrayMesh or source.get_surface_count() != 1 or source.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
		return source
	var arrays := source.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	if normals.size() != points.size():
		return source
	var sums := {}
	for i in points.size():
		var key := points[i].snapped(Vector3.ONE * 0.0001)
		sums[key] = sums.get(key, Vector3.ZERO) + normals[i]
	for i in points.size():
		var n: Vector3 = sums[points[i].snapped(Vector3.ONE * 0.0001)]
		if n.length_squared() > 0.0001:
			normals[i] = n.normalized()
	arrays[Mesh.ARRAY_NORMAL] = normals
	var result := ArrayMesh.new()
	# Keep imported LOD thresholds and triangles. Godot packs small mesh indices as uint16.
	var lods := {}
	var surface := RenderingServer.mesh_get_surface(source.get_rid(), 0)
	for lod: Dictionary in surface.get("lods", []):
		var bytes: PackedByteArray = lod["index_data"]
		var indices := PackedInt32Array()
		if points.size() < 65536:
			indices.resize(bytes.size() / 2)
			for i in indices.size():
				indices[i] = bytes.decode_u16(i * 2)
		else:
			indices = bytes.to_int32_array()
		lods[lod["edge_length"]] = indices
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
	_ink_meshes[id] = result
	return result


static func warmup() -> void:
	if _warmed:
		return
	_warmed = true
	for name: String in MODELS:
		var source := get_mesh(name)
		if ink_enabled and source != null and name in INK_MODELS:
			_ink_mesh(name, source)
		await WorldBuild.breathe()


static func get_mesh(name: String) -> Mesh:
	if _mesh_cache.has(name):
		return _mesh_cache[name] as Mesh
	var full := MODEL_ROOT + name + ".glb"
	if not ResourceLoader.exists(full):
		return null
	var packed := ResourceLoader.load(full) as PackedScene
	if packed == null:
		return null
	var root := packed.instantiate()
	var found := _find_mesh(root)
	root.free()
	if found != null:
		_mesh_cache[name] = found
	return found


static func _find_mesh(node: Node) -> Mesh:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return (node as MeshInstance3D).mesh
	for child: Node in node.get_children():
		var m := _find_mesh(child)
		if m != null:
			return m
	return null


static func _snap_y(at: Vector3) -> Vector3:
	var ground := WorldTerrain.height_at(at.x, at.z)
	return Vector3(at.x, ground if absf(at.y - ground) < 2.4 else at.y, at.z)


static func spiritual_material(core: Color, rim: Color, opts := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = CONSTRUCT_SHADER
	m.set_shader_parameter("core_color", core)
	m.set_shader_parameter("rim_color", rim)
	m.set_shader_parameter("glow", float(opts.get("glow", 1.65)))
	m.set_shader_parameter("flow_speed", float(opts.get("flow_speed", 2.4)))
	m.set_shader_parameter("rim_power", float(opts.get("rim_power", 1.85)))
	m.set_shader_parameter("pulse", float(opts.get("pulse", 0.12)))
	m.set_shader_parameter("dissolve", float(opts.get("dissolve", 0.0)))
	m.set_shader_parameter("alpha_mult", float(opts.get("alpha_mult", 1.0)))
	return m


static func aura_material(color: Color, opts := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = AURA_SHADER
	m.set_shader_parameter("aura_color", color)
	m.set_shader_parameter("rim_power", float(opts.get("rim_power", 1.6)))
	m.set_shader_parameter("flow_speed", float(opts.get("flow_speed", 3.2)))
	m.set_shader_parameter("intensity", float(opts.get("intensity", 1.35)))
	m.set_shader_parameter("alpha_mult", float(opts.get("alpha_mult", 1.0)))
	return m


static func solid_material(base: Color, glow: Color, opts := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SOLID_SHADER
	m.set_shader_parameter("base_color", base)
	m.set_shader_parameter("glow_color", glow)
	m.set_shader_parameter("emission_strength", float(opts.get("emission", 1.2)))
	m.set_shader_parameter("rim_strength", float(opts.get("rim", 1.1)))
	m.set_shader_parameter("roughness_val", float(opts.get("roughness", 0.25)))
	m.set_shader_parameter("flow_speed", float(opts.get("flow_speed", 1.6)))
	m.set_shader_parameter("vein_amount", float(opts.get("vein", 0.45)))
	return m


## Cria um Node3D com malha Blender + casca externa de aura Fresnel opcional.
static func spawn(
	parent: Node,
	model_name: String,
	mat: Material,
	aura_color := Color(0, 0, 0, 0),
	aura_scale := Vector3(1.12, 1.02, 1.28)
) -> Node3D:
	if parent == null or not parent.is_inside_tree():
		return null
	var mesh := get_mesh(model_name)
	if mesh == null:
		return null
	var root := Node3D.new()
	root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(root)
	var core := MeshInstance3D.new()
	core.name = "Core"
	core.mesh = mesh
	core.material_override = mat
	if ink_enabled and model_name in INK_MODELS and mat is ShaderMaterial:
		core.mesh = _ink_mesh(model_name, mesh)
		(mat as ShaderMaterial).set_shader_parameter("power_ink", true)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)
	if aura_color.a > 0.01:
		var aura := MeshInstance3D.new()
		aura.name = "Aura"
		aura.mesh = mesh
		aura.material_override = aura_material(aura_color)
		aura.scale = aura_scale
		aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(aura)
	return root


static func _set_dissolve(root: Node3D, amount: float) -> void:
	var core := root.get_node_or_null("Core") as MeshInstance3D
	if core != null and core.material_override is ShaderMaterial:
		(core.material_override as ShaderMaterial).set_shader_parameter("dissolve", amount)
	var aura := root.get_node_or_null("Aura") as MeshInstance3D
	if aura != null and aura.material_override is ShaderMaterial:
		(aura.material_override as ShaderMaterial).set_shader_parameter("alpha_mult", clampf(1.0 - amount * 1.15, 0.0, 1.0))


static func _set_alpha(root: Node3D, alpha: float) -> void:
	var core := root.get_node_or_null("Core") as MeshInstance3D
	if core != null and core.material_override is ShaderMaterial:
		(core.material_override as ShaderMaterial).set_shader_parameter("alpha_mult", alpha)
	var aura := root.get_node_or_null("Aura") as MeshInstance3D
	if aura != null and aura.material_override is ShaderMaterial:
		(aura.material_override as ShaderMaterial).set_shader_parameter("alpha_mult", alpha)


static func _dissolve_and_free(root: Node3D, hold: float, fade_time: float) -> void:
	var tw := root.create_tween()
	if hold > 0.001:
		tw.tween_interval(hold)
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(root):
			_set_dissolve(root, v), 0.0, 1.0, fade_time).set_ease(Tween.EASE_IN)
	tw.tween_callback(root.queue_free)


# ======================================================================================
# GUARDIÃO (ESCUDO) — ULT: ESPADA GIGANTE ESPIRITUAL AMARELA (JULGAMENTO)
# ======================================================================================

## Espada monumental espiritual amarela que se materializa nos céus dentro de um halo solar,
## cai com peso absurdo cravando no chão, vibra no impacto e se dissolve em luz dourada.
static func judgment_sword_drop(host: Node, spot: Vector3, delay: float, radius: float) -> void:
	if host == null or not host.is_inside_tree():
		return
	var ground := _snap_y(spot)
	var sword_core := Color(1.0, 0.72, 0.04, 0.95)
	var sword_rim := Color(1.0, 0.94, 0.32, 1.0)
	var mat := spiritual_material(sword_core, sword_rim, {
		"glow": 1.38, "flow_speed": 3.0, "rim_power": 1.85, "pulse": 0.12, "dissolve": 0.85,
	})
	var sword := spawn(host, "judgment_sword", mat, Color(1.0, 0.78, 0.08, 0.58), Vector3(1.14, 1.02, 1.42))
	if sword == null:
		return

	# Altura visível no enquadramento isométrico: a espada inteira aparece pairando no ar antes de cravar!
	var sky_y := 5.2
	var hover_y := 3.8
	var plant_pos := ground + Vector3(0.0, -0.52, 0.0)
	var yaw := 0.35
	var tilt_z := 0.07
	var tilt_x := 0.05
	sword.global_position = ground + Vector3(0.0, sky_y, 0.0)
	sword.rotation = Vector3(tilt_x, yaw, tilt_z)
	sword.scale = Vector3(0.85, 1.02, 0.85) * 1.28

	# Halo solar 3D girando no céu ao redor da guarda durante a invocação
	var sky_halo_mat := spiritual_material(Color(1.0, 0.76, 0.08, 0.85), Color(1.0, 0.96, 0.45, 1.0), {
		"glow": 1.35, "flow_speed": 3.8, "rim_power": 1.5,
	})
	var sky_halo := spawn(host, "celestial_halo", sky_halo_mat, Color(1.0, 0.78, 0.1, 0.45), Vector3(1.06, 1.15, 1.06))
	if sky_halo != null:
		sky_halo.global_position = ground + Vector3(0.0, hover_y + 4.3, 0.0)
		sky_halo.scale = Vector3.ONE * 0.2
		var htw := sky_halo.create_tween()
		htw.tween_property(sky_halo, "scale", Vector3.ONE * (radius * 0.62), delay * 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		htw.parallel().tween_property(sky_halo, "rotation:y", TAU * 1.2, delay + 0.35)
		htw.tween_method(func(v: float) -> void:
			if is_instance_valid(sky_halo):
				_set_dissolve(sky_halo, v), 0.0, 1.0, 0.32)
		htw.tween_callback(sky_halo.queue_free)

	# Fase 1: Materialização + flutuação carregando energia (sequencial por padrão!)
	var charge_time := maxf(delay * 0.68, 0.16)
	var plunge_time := maxf(delay - charge_time, 0.14)
	var tw := sword.create_tween()
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(sword):
			_set_dissolve(sword, v), 0.85, 0.0, charge_time * 0.65).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(sword, "global_position", ground + Vector3(0.0, hover_y, 0.0), charge_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(sword, "scale", Vector3.ONE * 1.28, charge_time * 0.75).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(sword, "rotation:y", yaw + 0.55, charge_time).set_ease(Tween.EASE_IN_OUT)

	# Fase 2: QUEDA BRUTAL cravando no solo exatamente no tempo do impacto!
	tw.tween_property(sword, "global_position", plant_pos, plunge_time).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(sword, "scale", Vector3(1.16, 1.48, 1.16), plunge_time).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)

	# Fase 3: Impacto no solo — squash/rebound + tremor da espada cravada + halo no chão
	tw.tween_callback(func() -> void:
		if not is_instance_valid(host) or not host.is_inside_tree():
			return
		# Halo solar 3D se expandindo no chão ao redor da lâmina cravada
		var g_mat := spiritual_material(Color(1.0, 0.76, 0.08, 0.84), Color(1.0, 0.96, 0.42, 1.0), {
			"glow": 1.35, "flow_speed": 4.0, "rim_power": 1.4,
		})
		var g_halo := spawn(host, "celestial_halo", g_mat, Color(1.0, 0.78, 0.08, 0.48), Vector3(1.05, 1.18, 1.05))
		if g_halo != null:
			g_halo.global_position = ground + Vector3(0.0, 0.22, 0.0)
			g_halo.scale = Vector3.ONE * 0.45
			var gtw := g_halo.create_tween()
			gtw.tween_property(g_halo, "scale", Vector3.ONE * (radius * 0.88), 0.28).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
			gtw.parallel().tween_property(g_halo, "rotation:y", TAU * 0.85, 1.15)
			gtw.tween_method(func(v: float) -> void:
				if is_instance_valid(g_halo):
					_set_dissolve(g_halo, v), 0.0, 1.0, 0.45)
			gtw.tween_callback(g_halo.queue_free)
		# Placas de cratera se erguendo com brilho dourado nas fendas
		crater_burst(host, ground, radius * 0.68, Color("#7e7362"), Color(1.0, 0.76, 0.12), 1.15))

	# Rebound + vibração da lâmina fincada no chão
	tw.tween_property(sword, "scale", Vector3(1.38, 1.18, 1.38), 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(sword, "scale", Vector3.ONE * 1.28, 0.14).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	for k in 4:
		var amp := 0.055 * (1.0 - float(k) / 4.0)
		tw.tween_property(sword, "rotation:z", tilt_z + (amp if k % 2 == 0 else -amp), 0.045)
	tw.tween_property(sword, "rotation:z", tilt_z, 0.05)

	# Fase 4: Permanece cravada brilhando no chão e depois se dissolve subindo em luz espiritual
	tw.tween_interval(1.05)
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(sword):
			_set_dissolve(sword, v), 0.0, 1.0, 0.55).set_ease(Tween.EASE_IN)
	tw.tween_callback(sword.queue_free)


## Espada espiritual amarela menor que cai sobre cada inimigo atingido pelo Julgamento (pillar).
static func judgment_mini_sword(host: Node, at: Vector3) -> void:
	if host == null or not host.is_inside_tree():
		return
	var ground := _snap_y(at)
	var mat := spiritual_material(Color(1.0, 0.74, 0.06, 0.9), Color(1.0, 0.95, 0.36, 1.0), {
		"glow": 1.36, "flow_speed": 3.6, "rim_power": 1.7,
	})
	var sword := spawn(host, "judgment_sword", mat, Color(1.0, 0.78, 0.08, 0.5), Vector3(1.14, 1.02, 1.4))
	if sword == null:
		return
	sword.global_position = ground + Vector3(0.0, 5.4, 0.0)
	sword.rotation = Vector3(randf_range(-0.08, 0.08), randf() * TAU, randf_range(-0.1, 0.1))
	sword.scale = Vector3.ONE * 0.56
	var tw := sword.create_tween()
	tw.tween_property(sword, "global_position", ground + Vector3(0.0, -0.22, 0.0), 0.13).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.tween_property(sword, "scale", Vector3(0.65, 0.5, 0.65), 0.05)
	tw.tween_property(sword, "scale", Vector3.ONE * 0.56, 0.10)
	tw.tween_interval(0.55)
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(sword):
			_set_dissolve(sword, v), 0.0, 1.0, 0.32)
	tw.tween_callback(sword.queue_free)


## Escudo espectral Aegis 3D projetado à frente do Guardião durante a Investida do Escudo.
static func aegis_charge(player: Node3D, aim: Vector3, seconds: float) -> void:
	if player == null or not player.is_inside_tree():
		return
	var mat := spiritual_material(Color(1.0, 0.6, 0.06, 0.2), Color(1.0, 0.93, 0.5, 1.0), {
		"glow": 1.3, "flow_speed": 5.0, "rim_power": 1.1,
	})
	var shield := spawn(player, "aegis_shield", mat, Color(1.0, 0.7, 0.12, 0.26), Vector3(1.08, 1.05, 1.2))
	if shield == null:
		return
	shield.position = Vector3.ZERO
	shield.rotation.y = atan2(-aim.x, -aim.z)
	shield.scale = Vector3.ONE * 0.25
	var tw := shield.create_tween()
	tw.tween_property(shield, "scale", Vector3.ONE * 1.18, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(seconds - 0.05, 0.08))
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(shield):
			_set_dissolve(shield, v), 0.0, 1.0, 0.22)
	tw.tween_callback(shield.queue_free)


## Coroa de Guerra 3D + Halo expandindo no Grito de Guerra.
static func war_crest_burst(host: Node, at: Vector3, radius: float) -> void:
	if host == null or not host.is_inside_tree():
		return
	var ground := _snap_y(at)
	var mat := spiritual_material(Color(1.0, 0.52, 0.1, 0.9), Color(1.0, 0.92, 0.38, 1.0), {
		"glow": 1.4, "flow_speed": 3.4, "rim_power": 1.6,
	})
	var crest := spawn(host, "war_crest", mat, Color(1.0, 0.58, 0.1, 0.52), Vector3(1.1, 1.08, 1.1))
	if crest != null:
		crest.global_position = ground + Vector3(0.0, 1.35, 0.0)
		crest.scale = Vector3.ONE * 0.35
		var tw := crest.create_tween()
		tw.tween_property(crest, "scale", Vector3.ONE * 1.5, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(crest, "global_position:y", ground.y + 2.55, 0.85).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(crest, "rotation:y", PI * 1.4, 0.85)
		tw.tween_method(func(v: float) -> void:
			if is_instance_valid(crest):
				_set_dissolve(crest, v), 0.0, 1.0, 0.35)
		tw.tween_callback(crest.queue_free)

	var h_mat := spiritual_material(Color(1.0, 0.68, 0.1, 0.76), Color(1.0, 0.94, 0.45, 1.0), {
		"glow": 1.35, "flow_speed": 4.2,
	})
	var halo := spawn(host, "celestial_halo", h_mat, Color(1.0, 0.62, 0.12, 0.42), Vector3(1.05, 1.08, 1.05))
	if halo != null:
		halo.global_position = ground + Vector3(0.0, 0.32, 0.0)
		halo.scale = Vector3.ONE * 0.4
		var htw := halo.create_tween()
		htw.tween_property(halo, "scale", Vector3.ONE * minf(radius * 0.5, 2.7), 0.4).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		htw.parallel().tween_property(halo, "rotation:y", -TAU * 0.7, 0.75)
		htw.tween_method(func(v: float) -> void:
			if is_instance_valid(halo):
				_set_dissolve(halo, v), 0.0, 1.0, 0.3)
		htw.tween_callback(halo.queue_free)


## Coroa de Guerra menor girando sobre o herói/aliado enquanto o buff (might) durar.
static func war_crest_buff(player: Node3D, seconds: float) -> void:
	if player == null or not player.is_inside_tree():
		return
	var mat := spiritual_material(Color(1.0, 0.62, 0.18, 0.78), Color(1.0, 0.96, 0.65, 1.0), {
		"glow": 1.55, "flow_speed": 2.2,
	})
	var crown := spawn(player, "war_crest", mat, Color(1.0, 0.68, 0.18, 0.45), Vector3(1.1, 1.1, 1.1))
	if crown == null:
		return
	crown.position = Vector3(0.0, 2.35, 0.0)
	crown.scale = Vector3.ONE * 0.08
	var tw := crown.create_tween()
	tw.tween_property(crown, "scale", Vector3.ONE * 0.52, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var spin := crown.create_tween().set_loops()
	spin.tween_property(crown, "rotation:y", TAU, 2.2).as_relative()
	tw.tween_interval(maxf(seconds - 0.55, 0.2))
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(crown):
			_set_dissolve(crown, v), 0.0, 1.0, 0.35)
	tw.tween_callback(crown.queue_free)


## Anel de placas/lascas de cratera 3D irrompendo do chão e afundando (Salto / Cometa / Meteoro).
static func crater_burst(host: Node, at: Vector3, radius: float, rock_col: Color, glow_col: Color, hold := 1.0) -> void:
	if host == null or not host.is_inside_tree():
		return
	var ground := _snap_y(at)
	var mat := ShaderMaterial.new()
	mat.shader = CRATER_SHADER
	mat.set_shader_parameter("rock", rock_col)
	mat.set_shader_parameter("hot", glow_col)
	var ring := spawn(host, "crater_ring", mat)
	if ring == null:
		return
	PowerInk.outline(ring)
	ring.global_position = ground + Vector3(0.0, -0.04, 0.0)
	ring.rotation.y = randf() * TAU
	var full := Vector3(radius, clampf(radius * 0.52, 0.7, 1.65), radius)
	ring.scale = Vector3(full.x * 0.65, 0.04, full.z * 0.65)
	var tw := ring.create_tween()
	tw.tween_property(ring, "scale", full, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "scale:y", full.y * 0.62, hold)      # as placas assentam
	tw.parallel().tween_method(func(v: float) -> void: mat.set_shader_parameter("heat", v), 1.0, 0.0, hold)
	tw.tween_callback(func() -> void: (ring.get_node("Core") as MeshInstance3D).material_overlay = null)      # o casco não se esfarela
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("crumble", v), 0.0, 1.0, 0.55)
	tw.parallel().tween_property(ring, "position:y", ring.position.y - 0.12, 0.55)
	tw.tween_callback(ring.queue_free)


## Arco crescente de energia 3D volumétrico (Redemoinho / Ciclone / Corte Cruzado / Rompante).
static func crescent_slash(
	host: Node,
	at: Vector3,
	yaw: float,
	radius: float,
	core_col: Color,
	rim_col: Color,
	flip := false,
	tilt := 0.24,
	duration := 0.24
) -> void:
	if host == null or not host.is_inside_tree():
		return
	core_col.a = minf(core_col.a, 0.34)      # lâmina de luz: quase vidro, com o fio aceso
	var mat := spiritual_material(core_col, rim_col, {
		"glow": 1.2, "flow_speed": 6.5, "rim_power": 1.2,
	})
	var arc := spawn(host, "slash_crescent", mat, Color(core_col.r, core_col.g, core_col.b, 0.22), Vector3(1.05, 1.3, 1.05))
	if arc == null:
		return
	arc.global_position = at + Vector3(0.0, 0.98, 0.0)
	var sign_dir := -1.0 if flip else 1.0
	arc.rotation = Vector3(tilt * sign_dir, yaw - sign_dir * 0.95, tilt * 0.55)
	arc.scale = Vector3(radius * 0.55, radius * 0.45, radius * 0.55)
	var tw := arc.create_tween().set_parallel(true)
	tw.tween_property(arc, "scale", Vector3(radius * 1.06, radius * 0.72, radius * 1.06), duration * 0.55).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(arc, "rotation:y", yaw + sign_dir * 1.65, duration).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(arc):
			_set_dissolve(arc, v), 0.0, 1.0, duration * 0.6).set_delay(duration * 0.4)
	tw.chain().tween_callback(arc.queue_free)


# ======================================================================================
# GUARDIÃO (DUAS ESPADAS) — LÂMINAS ESPECTRAIS RÚNICAS
# ======================================================================================

## Anel de 5 lâminas espectrais azul-aço orbitando o Guardião na Dança das Lâminas.
static func phantom_blade_orbit(host: Node, player: Node3D, at: Vector3, duration := 1.1) -> void:
	var parent: Node = player if is_instance_valid(player) else host
	if parent == null or not parent.is_inside_tree():
		return
	var pivot := Node3D.new()
	pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(pivot)
	if is_instance_valid(player):
		pivot.position = Vector3(0.0, 1.3, 0.0)
	else:
		pivot.global_position = _snap_y(at) + Vector3(0.0, 1.3, 0.0)
	var blades: Array[Node3D] = []
	for i in 5:
		var ang := TAU * i / 5.0
		var mat := spiritual_material(Color(0.55, 0.82, 1.0, 0.88), Color(0.96, 0.99, 1.0, 1.0), {
			"glow": 1.85, "flow_speed": 4.2, "rim_power": 1.5,
		})
		var b := spawn(pivot, "phantom_blade", mat, Color(0.5, 0.84, 1.0, 0.68), Vector3(1.3, 1.04, 1.25))
		if b == null:
			continue
		b.position = Vector3(cos(ang) * 1.45, 0.35 + 0.12 * sin(ang * 2.0), sin(ang) * 1.45)
		b.rotation = Vector3(0.32, -ang + PI * 0.5, 0.25)
		b.scale = Vector3.ONE * 0.08
		b.create_tween().tween_property(b, "scale", Vector3.ONE * 0.72, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		blades.append(b)
	var tw := pivot.create_tween()
	tw.tween_property(pivot, "rotation:y", TAU * 2.2, duration).as_relative()
	tw.tween_callback(func() -> void:
		for b: Node3D in blades:
			if is_instance_valid(b):
				_dissolve_and_free(b, 0.0, 0.22))
	tw.tween_interval(0.24)
	tw.tween_callback(pivot.queue_free)


## Duas grandes lâminas espectrais cruzadas em X que cortam e se dissolvem (Corte Cruzado / Dança).
static func phantom_cross_slash(host: Node, at: Vector3, aim: Vector3, scale_val := 1.15) -> void:
	if host == null or not host.is_inside_tree():
		return
	var ground := _snap_y(at)
	var yaw := atan2(-aim.x, -aim.z) if aim.length_squared() > 0.001 else 0.0
	for sign_x: float in [-1.0, 1.0]:
		var mat := spiritual_material(Color(0.58, 0.84, 1.0, 0.9), Color(0.98, 1.0, 1.0, 1.0), {
			"glow": 2.0, "flow_speed": 5.0, "rim_power": 1.4,
		})
		var blade := spawn(host, "phantom_blade", mat, Color(0.55, 0.85, 1.0, 0.72), Vector3(1.32, 1.04, 1.32))
		if blade == null:
			continue
		blade.global_position = ground + Vector3(0.0, 0.25, 0.0)
		blade.rotation = Vector3(0.18, yaw, sign_x * 0.68)
		blade.scale = Vector3(scale_val * 0.35, scale_val * 1.15, scale_val * 0.35)
		var tw := blade.create_tween()
		tw.tween_property(blade, "scale", Vector3.ONE * scale_val, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(blade, "global_position", ground + Vector3(0.0, -0.15, 0.0), 0.12).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.22)
		tw.tween_method(func(v: float) -> void:
			if is_instance_valid(blade):
				_set_dissolve(blade, v), 0.0, 1.0, 0.26)
		tw.tween_callback(blade.queue_free)


# ======================================================================================
# ARCANISTA (GELO) — COMETA GLACIAL, OBELISCOS, BARREIRA E SELO 3D
# ======================================================================================

## Monta o Cometa Glacial esculpido no Blender dentro de `holder`.
static func attach_ice_comet(holder: Node3D, scale_val := 1.15) -> Node3D:
	var mat := solid_material(Color(0.62, 0.9, 1.0), Color(0.28, 0.78, 1.0), {
		"emission": 1.45, "rim": 1.45, "roughness": 0.14, "vein": 0.55, "flow_speed": 2.6,
	})
	var comet := spawn(holder, "ice_comet", mat, Color(0.45, 0.88, 1.0, 0.52), Vector3(1.12, 1.12, 1.12))
	if comet != null:
		comet.scale = Vector3.ONE * scale_val
	return comet


## Obelisco Glacial triplo irrompendo do chão (Espinhos de Gelo / Congelado / Cometa).
static func ice_spire_burst(host: Node, at: Vector3, size := 1.0, hold := 1.0) -> void:
	if host == null or not host.is_inside_tree():
		return
	var ground := _snap_y(at)
	var mat := solid_material(Color(0.68, 0.93, 1.0), Color(0.26, 0.76, 1.0), {
		"emission": 1.35, "rim": 1.5, "roughness": 0.12, "vein": 0.5, "flow_speed": 2.0,
	})
	var spire := spawn(host, "ice_spire", mat, Color(0.48, 0.88, 1.0, 0.42), Vector3(1.1, 1.04, 1.1))
	if spire == null:
		return
	spire.global_position = ground
	spire.rotation = Vector3(randf_range(-0.08, 0.08), randf() * TAU, randf_range(-0.08, 0.08))
	spire.scale = Vector3(size * 0.6, 0.03, size * 0.6)
	var tw := spire.create_tween()
	tw.tween_property(spire, "scale", Vector3.ONE * size, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(hold)
	tw.tween_property(spire, "scale", Vector3(size * 0.7, 0.01, size * 0.7), 0.32).set_ease(Tween.EASE_IN)
	tw.tween_callback(spire.queue_free)


## Pilares rúnicos + anéis cristalinos orbitando o Arcanista na Barreira Arcana.
static func arcane_ward_orbit(player: Node3D, seconds: float) -> void:
	if player == null or not player.is_inside_tree():
		return
	var mat := spiritual_material(Color(0.55, 0.52, 1.0, 0.84), Color(0.75, 0.96, 1.0, 1.0), {
		"glow": 1.75, "flow_speed": 2.4, "rim_power": 1.5,
	})
	var ward := spawn(player, "arcane_ward", mat, Color(0.45, 0.78, 1.0, 0.58), Vector3(1.06, 1.06, 1.06))
	if ward == null:
		return
	ward.position = Vector3(0.0, 1.02, 0.0)
	ward.scale = Vector3.ONE * 0.2
	var tw := ward.create_tween()
	tw.tween_property(ward, "scale", Vector3.ONE * 1.08, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var spin := ward.create_tween().set_loops()
	spin.tween_property(ward, "rotation:y", TAU, 2.4).as_relative()
	tw.tween_interval(maxf(seconds - 0.5, 0.2))
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(ward):
			_set_dissolve(ward, v), 0.0, 1.0, 0.32)
	tw.tween_callback(ward.queue_free)


## Selo Arcano 3D (octagrama): vertical como lente do Raio Glacial ou horizontal na Onda Arcana.
static func arcane_sigil_lens(host: Node, at: Vector3, aim: Vector3, radius: float, seconds: float, color: Color, vertical := true) -> void:
	if host == null or not host.is_inside_tree():
		return
	var mat := spiritual_material(Color(color.r, color.g, color.b, 0.88), Color(0.92, 0.98, 1.0, 1.0), {
		"glow": 1.9, "flow_speed": 4.2, "rim_power": 1.35,
	})
	var sigil := spawn(host, "arcane_sigil", mat, Color(color.r, color.g, color.b, 0.6), Vector3(1.05, 1.25, 1.05))
	if sigil == null:
		return
	if vertical:
		sigil.global_position = at
		var dir := aim.normalized() if aim.length_squared() > 0.0001 else Vector3.FORWARD
		var up := Vector3.UP if absf(dir.y) < 0.96 else Vector3.RIGHT
		var side := up.cross(dir).normalized()
		var real_up := dir.cross(side).normalized()
		# Eixo local Y do selo aponta ao longo de `dir` (fica perpendicular ao feixe!)
		sigil.global_basis = Basis(side, dir, real_up)
		sigil.scale = Vector3.ONE * 0.15
		var tw := sigil.create_tween()
		tw.tween_property(sigil, "scale", Vector3.ONE * radius, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_method(func(a: float) -> void:
			if is_instance_valid(sigil):
				sigil.global_basis = Basis(side, dir, real_up).rotated(dir, a), 0.0, TAU * 1.8, seconds + 0.25)
		tw.tween_method(func(v: float) -> void:
			if is_instance_valid(sigil):
				_set_dissolve(sigil, v), 0.0, 1.0, 0.22)
		tw.tween_callback(sigil.queue_free)
	else:
		sigil.global_position = _snap_y(at) + Vector3(0.0, 0.26, 0.0)
		sigil.scale = Vector3.ONE * 0.3
		var tw := sigil.create_tween().set_parallel(true)
		tw.tween_property(sigil, "scale", Vector3.ONE * radius, seconds * 0.55).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tw.tween_property(sigil, "rotation:y", TAU * 0.85, seconds)
		tw.tween_method(func(v: float) -> void:
			if is_instance_valid(sigil):
				_set_dissolve(sigil, v), 0.0, 1.0, seconds * 0.45).set_delay(seconds * 0.55)
		tw.chain().tween_callback(sigil.queue_free)


# ======================================================================================
# ARCANISTA (FOGO) — METEORO VULCÂNICO E PRESAS DE MAGMA
# ======================================================================================

## Monta o Meteoro Vulcânico esculpido no Blender dentro de `holder`.
static func attach_fire_meteor(holder: Node3D, scale_val := 1.3) -> Node3D:
	var mat := ShaderMaterial.new()
	mat.shader = MAGMA_SHADER
	var meteor := spawn(holder, "fire_meteor", mat, Color(1.0, 0.46, 0.08, 0.65), Vector3(1.14, 1.14, 1.14))
	if meteor != null:
		meteor.scale = Vector3.ONE * scale_val
	return meteor


## Anel de presas vulcânicas de magma irrompendo em volta (Anel de Fogo / Combustão / Manto).
static func magma_fang_ring(host: Node, at: Vector3, radius: float, count := 8, hold := 0.85, scale_val := 1.0) -> void:
	if host == null or not host.is_inside_tree():
		return
	var turn := randf() * TAU
	for i in count:
		var ang := turn + TAU * i / float(count)
		var pos := _snap_y(at + Vector3(cos(ang), 0.0, sin(ang)) * radius)
		_spawn_magma_fang(host, pos, -ang + PI * 0.5, scale_val * randf_range(0.82, 1.18), hold, 0.025 * i)


## Fileira de presas vulcânicas formando a Muralha de Fogo.
static func magma_fang_line(host: Node, a: Vector3, b: Vector3, count := 7, hold := 4.6) -> void:
	if host == null or not host.is_inside_tree():
		return
	var yaw := atan2(-(b.x - a.x), -(b.z - a.z))
	for i in count:
		var t := (float(i) + 0.5) / float(count)
		var pos := _snap_y(a.lerp(b, t))
		_spawn_magma_fang(host, pos, yaw + randf_range(-0.35, 0.35), randf_range(0.95, 1.32), hold, 0.03 * i)


static func _spawn_magma_fang(host: Node, ground: Vector3, yaw: float, scale_val: float, hold: float, delay_in: float) -> void:
	var mat := solid_material(Color(0.24, 0.14, 0.12), Color(1.0, 0.48, 0.08), {
		"emission": 2.0, "rim": 1.5, "roughness": 0.55, "vein": 0.72, "flow_speed": 3.0,
	})
	var fang := spawn(host, "magma_fang", mat, Color(1.0, 0.45, 0.08, 0.48), Vector3(1.12, 1.04, 1.12))
	if fang == null:
		return
	fang.global_position = ground
	fang.rotation.y = yaw
	fang.scale = Vector3(scale_val * 0.6, 0.02, scale_val * 0.6)
	var tw := fang.create_tween()
	if delay_in > 0.001:
		tw.tween_interval(delay_in)
	tw.tween_property(fang, "scale", Vector3.ONE * scale_val, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(hold - 0.35, 0.15))
	tw.tween_property(fang, "scale", Vector3(scale_val * 0.7, 0.01, scale_val * 0.7), 0.32).set_ease(Tween.EASE_IN)
	tw.tween_callback(fang.queue_free)


# ======================================================================================
# ARCANISTA (RAIO) — LANÇA DO RELÂMPAGO
# ======================================================================================

## Lança do Relâmpago esculpida no Blender caindo dos céus no ponto do Trovão/Tempestade.
static func thunder_spear_drop(host: Node, spot: Vector3, scale_val := 1.15, hold := 0.42) -> void:
	if host == null or not host.is_inside_tree():
		return
	var ground := _snap_y(spot)
	var mat := spiritual_material(Color(1.0, 0.88, 0.24, 0.92), Color(1.0, 1.0, 0.92, 1.0), {
		"glow": 2.2, "flow_speed": 6.5, "rim_power": 1.35, "pulse": 0.22,
	})
	var spear := spawn(host, "thunder_spear", mat, Color(1.0, 0.86, 0.2, 0.8), Vector3(1.24, 1.04, 1.24))
	if spear == null:
		return
	spear.global_position = ground + Vector3(randf_range(-0.5, 0.5), 9.5, randf_range(-0.5, 0.5))
	spear.rotation = Vector3(randf_range(-0.08, 0.08), randf() * TAU, randf_range(-0.1, 0.1))
	spear.scale = Vector3(scale_val * 0.75, scale_val * 1.25, scale_val * 0.75)
	var tw := spear.create_tween()
	tw.tween_property(spear, "global_position", ground + Vector3(0.0, -0.35, 0.0), 0.09).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.tween_property(spear, "scale", Vector3(scale_val * 1.22, scale_val * 0.92, scale_val * 1.22), 0.05)
	tw.tween_property(spear, "scale", Vector3.ONE * scale_val, 0.09)
	tw.tween_interval(hold)
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(spear):
			_set_dissolve(spear, v), 0.0, 1.0, 0.24)
	tw.tween_callback(spear.queue_free)


## Três lanças elétricas menores orbitando o Arcanista no Campo Estático.
static func thunder_static_orbit(player: Node3D, radius: float, seconds: float) -> void:
	if player == null or not player.is_inside_tree():
		return
	var pivot := Node3D.new()
	pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	player.add_child(pivot)
	pivot.position = Vector3(0.0, 1.15, 0.0)
	var spears: Array[Node3D] = []
	for i in 3:
		var ang := TAU * i / 3.0
		var mat := spiritual_material(Color(1.0, 0.88, 0.28, 0.85), Color(1.0, 1.0, 0.92, 1.0), {
			"glow": 1.95, "flow_speed": 5.5,
		})
		var sp := spawn(pivot, "thunder_spear", mat, Color(1.0, 0.86, 0.22, 0.6), Vector3(1.22, 1.03, 1.22))
		if sp == null:
			continue
		sp.position = Vector3(cos(ang) * minf(radius * 0.42, 1.45), -0.45, sin(ang) * minf(radius * 0.42, 1.45))
		sp.rotation = Vector3(0.28, -ang, 0.18)
		sp.scale = Vector3.ONE * 0.34
		spears.append(sp)
	var spin := pivot.create_tween().set_loops()
	spin.tween_property(pivot, "rotation:y", TAU, 1.35).as_relative()
	var life := pivot.create_tween()
	life.tween_interval(maxf(seconds - 0.3, 0.2))
	life.tween_callback(func() -> void:
		for sp: Node3D in spears:
			if is_instance_valid(sp):
				_dissolve_and_free(sp, 0.0, 0.28))
	life.tween_interval(0.32)
	life.tween_callback(pivot.queue_free)


# ======================================================================================
# PATRULHEIRO (ARCO & ARMAS DUPLAS) — LANÇA PERFURANTE, FLECHA EXPLOSIVA, RAJADA 3D
# ======================================================================================

## Lança-flecha espiritual dourada com espirais de vento (Flecha Perfurante).
static func spawn_pierce_lance(parent: Node, size := 1.25) -> Node3D:
	var mat := spiritual_material(Color(1.0, 0.84, 0.22, 0.92), Color(1.0, 1.0, 0.86, 1.0), {
		"glow": 2.0, "flow_speed": 6.0, "rim_power": 1.4,
	})
	var lance := spawn(parent, "pierce_lance", mat, Color(1.0, 0.84, 0.2, 0.72), Vector3(1.25, 1.25, 1.05))
	if lance != null:
		lance.scale = Vector3.ONE * size
	return lance


## Flecha esculpida no Blender (ogiva de fogo para Explosiva ou esmeralda para Chuva/Leque).
static func spawn_blast_arrow(parent: Node, size := 1.0, core := Color(1.0, 0.52, 0.12, 0.95), rim := Color(1.0, 0.94, 0.65, 1.0)) -> Node3D:
	var mat := spiritual_material(core, rim, {
		"glow": 1.75, "flow_speed": 4.2, "rim_power": 1.6,
	})
	var arrow := spawn(parent, "blast_arrow", mat, Color(core.r, core.g, core.b, 0.58), Vector3(1.24, 1.24, 1.04))
	if arrow != null:
		arrow.scale = Vector3.ONE * size
	return arrow


## Cone estrelado 3D de explosão balística (Tiro de Quebra / Giro da Morte).
static func gun_blast_cone(host: Node, at: Vector3, aim: Vector3, scale_val := 1.5, duration := 0.22) -> void:
	if host == null or not host.is_inside_tree():
		return
	var mat := spiritual_material(Color(1.0, 0.72, 0.14, 0.9), Color(1.0, 0.96, 0.52, 1.0), {
		"glow": 1.48, "flow_speed": 6.5, "rim_power": 1.5,
	})
	var cone := spawn(host, "gun_blast", mat, Color(1.0, 0.7, 0.16, 0.5), Vector3(1.12, 1.12, 1.06))
	if cone == null:
		return
	cone.global_position = at
	var dir := aim.normalized() if aim.length_squared() > 0.0001 else Vector3.FORWARD
	cone.look_at(at + dir, Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT)
	var s := scale_val * 0.78
	cone.scale = Vector3(s * 0.4, s * 0.4, s * 0.25)
	var tw := cone.create_tween()
	tw.tween_property(cone, "scale", Vector3(s * 1.12, s * 1.12, s * 1.32), duration * 0.45).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(cone):
			_set_dissolve(cone, v), 0.0, 1.0, duration * 0.55)
	tw.tween_callback(cone.queue_free)


## Anel giratório de latão/fogo + flares 3D em volta do pistoleiro durante o Giro da Morte.
static func gun_deathspin_ring(player: Node3D, duration := 1.05) -> void:
	if player == null or not player.is_inside_tree():
		return
	var mat := spiritual_material(Color(1.0, 0.74, 0.16, 0.85), Color(1.0, 0.96, 0.52, 1.0), {
		"glow": 1.38, "flow_speed": 5.2,
	})
	var halo := spawn(player, "celestial_halo", mat, Color(1.0, 0.74, 0.18, 0.42), Vector3(1.05, 1.12, 1.05))
	if halo == null:
		return
	halo.position = Vector3(0.0, 0.95, 0.0)
	halo.scale = Vector3.ONE * 0.3
	var tw := halo.create_tween()
	tw.tween_property(halo, "scale", Vector3.ONE * 1.55, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(halo, "rotation:y", TAU * 3.0, duration + 0.15)
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(halo):
			_set_dissolve(halo, v), 0.0, 1.0, 0.22)
	tw.tween_callback(halo.queue_free)


# ======================================================================================
# ESFERA ESPIRITUAL TURBULENTA (REFERÊNCIA HIRA) + ESPECIAIS (Q), TÉCNICAS (T) E SUBCLASSES
# ======================================================================================

static func spirit_sphere_material(core: Color, mid: Color, rim: Color, opts := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SPIRIT_SPHERE_SHADER
	m.set_shader_parameter("core_color", core)
	m.set_shader_parameter("mid_color", mid)
	m.set_shader_parameter("rim_color", rim)
	m.set_shader_parameter("glow", float(opts.get("glow", 1.48)))
	m.set_shader_parameter("swirl_speed", float(opts.get("swirl_speed", 2.6)))
	m.set_shader_parameter("wobble", float(opts.get("wobble", 0.032)))
	m.set_shader_parameter("dissolve", float(opts.get("dissolve", 0.0)))
	m.set_shader_parameter("alpha_mult", float(opts.get("alpha_mult", 1.0)))
	return m


## Constrói a Esfera Espiritual turbulenta esculpida no Blender (gelo, fogo ou raio),
## com casca de aura Fresnel e rotação viva (usada no Cometa, Nova Glacial e Orbes de combo).
static func attach_spirit_sphere(
	parent: Node,
	element := "ice",
	scale_val := 1.0,
	swirl_speed := 2.8
) -> Node3D:
	var core := Color(0.08, 0.56, 1.0, 0.94)
	var mid := Color(0.32, 0.88, 1.0, 0.96)
	var rim := Color(0.92, 0.99, 1.0, 1.0)
	var aura := Color(0.32, 0.86, 1.0, 0.62)
	if element == "fire":
		core = Color(0.92, 0.24, 0.04, 0.94)
		mid = Color(1.0, 0.58, 0.12, 0.96)
		rim = Color(1.0, 0.95, 0.62, 1.0)
		aura = Color(1.0, 0.5, 0.1, 0.58)
	elif element == "thunder":
		core = Color(0.96, 0.72, 0.08, 0.94)
		mid = Color(1.0, 0.9, 0.34, 0.96)
		rim = Color(1.0, 1.0, 0.92, 1.0)
		aura = Color(1.0, 0.86, 0.24, 0.58)
	elif element == "arcane":
		core = Color(0.38, 0.22, 0.95, 0.94)
		mid = Color(0.66, 0.48, 1.0, 0.96)
		rim = Color(0.94, 0.9, 1.0, 1.0)
		aura = Color(0.58, 0.42, 1.0, 0.58)
	var mat := spirit_sphere_material(core, mid, rim, {"swirl_speed": swirl_speed, "glow": 1.46})
	if ink_enabled:
		mat.set_shader_parameter("power_ink", true)
	var orb := spawn(parent, "spirit_sphere", mat, aura, Vector3(1.16, 1.14, 1.16))
	if orb == null:
		return null
	orb.scale = Vector3.ONE * scale_val
	var spin := orb.create_tween().set_loops()
	spin.tween_property(orb, "rotation:y", TAU, 1.4).as_relative()
	return orb


## Nova Glacial (Q do Arcanista + subclasse Elementalista / Tempestade Elemental):
## esfera espiritual ciano surge pulsando acima do herói e estoura em coroa de obeliscos de gelo!
static func frost_nova_sphere(host: Node, at: Vector3, radius: float) -> void:
	if host == null or not host.is_inside_tree():
		return
	var ground := _snap_y(at)
	var orb := attach_spirit_sphere(host, "ice", 0.3, 3.8)
	if orb != null:
		orb.global_position = ground + Vector3(0.0, 2.65, 0.0)
		var tw := orb.create_tween()
		tw.tween_property(orb, "scale", Vector3.ONE * clampf(radius * 0.46, 1.35, 2.25), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.28)
		tw.tween_property(orb, "scale", Vector3.ONE * clampf(radius * 0.65, 1.8, 2.8), 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_method(func(v: float) -> void:
			if is_instance_valid(orb):
				_set_dissolve(orb, v), 0.0, 1.0, 0.26)
		tw.tween_callback(orb.queue_free)
	# Selo arcano 3D expandindo no chão + 6 obeliscos de gelo em coroa
	arcane_sigil_lens(host, ground, Vector3.FORWARD, radius * 0.92, 0.62, Color(0.32, 0.86, 1.0), false)
	for i in 6:
		var ang := TAU * i / 6.0 + 0.25
		ice_spire_burst(host, ground + Vector3(cos(ang), 0.0, sin(ang)) * (radius * 0.72), 0.88, 0.85)


## Bastião (Técnica T do Guardião): escudo Aegis erguido + halo protetor no chão.
static func aegis_bastion(host: Node, at: Vector3, aim: Vector3, radius: float) -> void:
	if host == null or not host.is_inside_tree():
		return
	var ground := _snap_y(at)
	var mat := spiritual_material(Color(1.0, 0.76, 0.1, 0.88), Color(1.0, 0.96, 0.5, 1.0), {
		"glow": 1.38, "flow_speed": 3.4,
	})
	var shield := spawn(host, "aegis_shield", mat, Color(1.0, 0.78, 0.14, 0.52), Vector3(1.12, 1.08, 1.24))
	if shield != null:
		shield.global_position = ground + Vector3(0.0, 0.15, 0.0)
		shield.rotation.y = atan2(-aim.x, -aim.z) if aim.length_squared() > 0.001 else 0.0
		shield.scale = Vector3.ONE * 0.25
		var tw := shield.create_tween()
		tw.tween_property(shield, "scale", Vector3.ONE * 1.45, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(1.2)
		tw.tween_method(func(v: float) -> void:
			if is_instance_valid(shield):
				_set_dissolve(shield, v), 0.0, 1.0, 0.38)
		tw.tween_callback(shield.queue_free)
	var h_mat := spiritual_material(Color(1.0, 0.78, 0.14, 0.76), Color(1.0, 0.96, 0.5, 1.0), {"glow": 1.35})
	var halo := spawn(host, "celestial_halo", h_mat, Color(1.0, 0.76, 0.14, 0.42), Vector3(1.05, 1.12, 1.05))
	if halo != null:
		halo.global_position = ground + Vector3(0.0, 0.22, 0.0)
		halo.scale = Vector3.ONE * 0.35
		var htw := halo.create_tween()
		htw.tween_property(halo, "scale", Vector3.ONE * (radius * 0.65), 0.32).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		htw.parallel().tween_property(halo, "rotation:y", TAU * 0.7, 1.2)
		htw.tween_method(func(v: float) -> void:
			if is_instance_valid(halo):
				_set_dissolve(halo, v), 0.0, 1.0, 0.35)
		htw.tween_callback(halo.queue_free)


## Bosque Vital / Raízes Protetoras (Druida Q/T + subclasses Curandeiro / Invocador / Metamorfo).
static func druid_grove_fx(host: Node, at: Vector3, radius: float, duration: float) -> void:
	if host == null or not host.is_inside_tree():
		return
	var ground := _snap_y(at)
	var root_mat := solid_material(Color(0.24, 0.52, 0.22), Color(0.38, 0.96, 0.34), {
		"emission": 1.25, "rim": 1.2, "roughness": 0.62, "vein": 0.55,
	})
	var roots := spawn(host, "spirit_roots", root_mat, Color(0.36, 0.92, 0.34, 0.36), Vector3(1.06, 1.03, 1.06))
	if roots != null:
		roots.global_position = ground
		var full := Vector3(radius * 0.92, clampf(radius * 0.38, 1.0, 1.8), radius * 0.92)
		roots.scale = Vector3(full.x * 0.65, 0.03, full.z * 0.65)
		var rtw := roots.create_tween()
		rtw.tween_property(roots, "scale", full, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		rtw.tween_interval(maxf(duration - 0.65, 0.3))
		rtw.tween_property(roots, "scale", Vector3(full.x * 0.88, 0.01, full.z * 0.88), 0.4).set_ease(Tween.EASE_IN)
		rtw.tween_callback(roots.queue_free)

	var bloom_mat := spiritual_material(Color(0.36, 0.92, 0.38, 0.88), Color(0.86, 1.0, 0.72, 1.0), {
		"glow": 1.42, "flow_speed": 2.0,
	})
	var bloom := spawn(host, "grove_bloom", bloom_mat, Color(0.4, 0.96, 0.42, 0.45), Vector3(1.1, 1.08, 1.1))
	if bloom != null:
		bloom.global_position = ground + Vector3(0.0, 0.06, 0.0)
		bloom.scale = Vector3.ONE * 0.12
		var btw := bloom.create_tween()
		btw.tween_property(bloom, "scale", Vector3.ONE * clampf(radius * 0.42, 1.1, 2.0), 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var spin := bloom.create_tween().set_loops()
		spin.tween_property(bloom, "rotation:y", TAU, 4.5).as_relative()
		btw.tween_interval(maxf(duration - 0.7, 0.3))
		btw.tween_method(func(v: float) -> void:
			if is_instance_valid(bloom):
				_set_dissolve(bloom, v), 0.0, 1.0, 0.4)
		btw.tween_callback(bloom.queue_free)


## Rugido / Forma de Urso (subclasse Metamorfo do Druida).
static func druid_bear_burst(host: Node, at: Vector3) -> void:
	if host == null or not host.is_inside_tree():
		return
	var ground := _snap_y(at)
	var mat := spiritual_material(Color(0.85, 0.52, 0.16, 0.88), Color(0.92, 1.0, 0.62, 1.0), {"glow": 1.45, "flow_speed": 3.4})
	var crest := spawn(host, "war_crest", mat, Color(0.55, 0.92, 0.32, 0.5), Vector3(1.12, 1.1, 1.12))
	if crest != null:
		crest.global_position = ground + Vector3(0.0, 1.1, 0.0)
		crest.scale = Vector3.ONE * 0.3
		var tw := crest.create_tween()
		tw.tween_property(crest, "scale", Vector3.ONE * 1.65, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(crest, "rotation:y", PI * 1.5, 0.75)
		tw.tween_method(func(v: float) -> void:
			if is_instance_valid(crest):
				_set_dissolve(crest, v), 0.0, 1.0, 0.32)
		tw.tween_callback(crest.queue_free)


## Armadilha 3D de Mandíbulas Rúnicas (Patrulheiro Q + subclasse Caçador / Campo Minado).
static func attach_hunter_trap(parent: Node3D) -> Node3D:
	var mat := solid_material(Color(0.32, 0.34, 0.38), Color(1.0, 0.78, 0.22), {
		"emission": 0.95, "rim": 1.25, "roughness": 0.42, "vein": 0.45,
	})
	var trap := spawn(parent, "hunter_trap", mat, Color(1.0, 0.76, 0.2, 0.32), Vector3(1.08, 1.08, 1.08))
	if trap != null:
		trap.scale = Vector3.ONE * 1.15
	return trap


## Disparo explosivo da Armadilha do Caçador (mandíbulas fechando + onda dourada).
static func hunter_trap_snap(host: Node, at: Vector3, radius := 2.4) -> void:
	if host == null or not host.is_inside_tree():
		return
	var ground := _snap_y(at)
	var mat := spiritual_material(Color(1.0, 0.74, 0.16, 0.92), Color(1.0, 0.98, 0.65, 1.0), {"glow": 1.55, "flow_speed": 5.0})
	var jaws := spawn(host, "hunter_trap", mat, Color(1.0, 0.76, 0.18, 0.6), Vector3(1.12, 1.2, 1.12))
	if jaws != null:
		jaws.global_position = ground + Vector3(0.0, 0.08, 0.0)
		jaws.scale = Vector3(1.5, 0.45, 1.5)
		var tw := jaws.create_tween()
		tw.tween_property(jaws, "scale", Vector3(0.85, 2.4, 0.85), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.18)
		tw.tween_method(func(v: float) -> void:
			if is_instance_valid(jaws):
				_set_dissolve(jaws, v), 0.0, 1.0, 0.28)
		tw.tween_callback(jaws.queue_free)
	crater_burst(host, ground, minf(radius * 0.55, 1.8), Color("#7a6e5d"), Color(1.0, 0.78, 0.24), 0.65)


## Vórtice de Sombras & Lâminas (Patrulheiro subclasse Assassino: Fumaça / Guardião Duas Espadas: Passo Cortante).
static func shadow_vortex_burst(
	host: Node,
	at: Vector3,
	core_col := Color(0.28, 0.34, 0.52, 0.9),
	rim_col := Color(0.66, 0.9, 1.0, 1.0),
	scale_val := 1.15,
	duration := 0.55
) -> void:
	if host == null or not host.is_inside_tree():
		return
	var ground := _snap_y(at)
	core_col.a = minf(core_col.a, 0.34)      # lâmina de luz: quase vidro, com o fio aceso
	var mat := spiritual_material(core_col, rim_col, {"glow": 1.48, "flow_speed": 5.4, "rim_power": 1.4})
	var vortex := spawn(host, "shadow_vortex", mat, Color(rim_col.r, rim_col.g, rim_col.b, 0.46), Vector3(1.1, 1.04, 1.1))
	if vortex == null:
		return
	vortex.global_position = ground
	vortex.scale = Vector3(scale_val * 0.3, scale_val * 0.2, scale_val * 0.3)
	var tw := vortex.create_tween()
	tw.tween_property(vortex, "scale", Vector3.ONE * scale_val, duration * 0.35).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(vortex, "rotation:y", TAU * 1.4, duration)
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(vortex):
			_set_dissolve(vortex, v), 0.0, 1.0, duration * 0.45)
	tw.tween_callback(vortex.queue_free)


## Anel orbital de 4 Presas de Magma girando com o Arcanista de Fogo (Manto de Brasas).
static func magma_mantle_orbit(player: Node3D, radius: float, seconds: float) -> void:
	if player == null or not player.is_inside_tree():
		return
	var pivot := Node3D.new()
	pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	player.add_child(pivot)
	pivot.position = Vector3(0.0, 0.35, 0.0)
	var fangs: Array[Node3D] = []
	for i in 4:
		var ang := TAU * i / 4.0
		var mat := solid_material(Color(0.24, 0.14, 0.12), Color(1.0, 0.48, 0.08), {
			"emission": 2.0, "rim": 1.5, "roughness": 0.55, "vein": 0.72, "flow_speed": 3.0,
		})
		var f := spawn(pivot, "magma_fang", mat, Color(1.0, 0.48, 0.1, 0.46), Vector3(1.12, 1.04, 1.12))
		if f == null:
			continue
		f.position = Vector3(cos(ang) * minf(radius * 0.5, 1.35), 0.0, sin(ang) * minf(radius * 0.5, 1.35))
		f.rotation = Vector3(0.18, -ang, 0.15)
		f.scale = Vector3.ONE * 0.58
		fangs.append(f)
	var spin := pivot.create_tween().set_loops()
	spin.tween_property(pivot, "rotation:y", TAU, 1.65).as_relative()
	var life := pivot.create_tween()
	life.tween_interval(maxf(seconds - 0.35, 0.2))
	life.tween_property(pivot, "scale", Vector3(0.6, 0.02, 0.6), 0.32).set_ease(Tween.EASE_IN)
	life.tween_callback(pivot.queue_free)

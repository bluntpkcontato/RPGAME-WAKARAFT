extends Node3D
## Corpo passageiro de um inimigo abatido: adota a malha/sprite do inimigo antes
## que o nó autoritativo desapareça, aplica clarão de impacto, queda com peso
## (ou esmagamento na gosma / queda no olho alado), poeira no chão e dissipação.
## Corre localmente em cada máquina a partir do evento de morte do servidor.

const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const CreatureFx = preload("res://scripts/combat/creature_fx.gd")

const FLASH_TIME := 0.09
const MOB_FALL_TIME := 0.34
const BOSS_FALL_TIME := 0.56
const MOB_HOLD_TIME := 0.20
const BOSS_HOLD_TIME := 0.42
const MOB_FADE_TIME := 0.34
const BOSS_FADE_TIME := 0.52

var _pivot: Node3D
var _meshes: Array[MeshInstance3D] = []
var _mats: Array[StandardMaterial3D] = []
var _sprites: Array[Sprite3D] = []
var _base_colors: Array[Color] = []
var _sprite_colors: Array[Color] = []
var _elapsed := 0.0
var _fall_time := MOB_FALL_TIME
var _hold_time := MOB_HOLD_TIME
var _fade_time := MOB_FADE_TIME
var _dissolving := false
var _landed := false
var _is_boss := false
var _base_kind := "wolf"
var _look := {}   # cores da espécie (CreatureFx)
var _start_pos := Vector3.ZERO
var _ground_y := 0.0
var _slide_vec := Vector3.ZERO
var _fall_axis := Vector3.RIGHT
var _fall_angle := 0.0
## Golem das runas: em vez de tombar, treme, racha e desmorona em pedras.
const CRUMBLE_SHAKE := 0.55
const CRUMBLE_TOTAL := 3.1
var _crumble := false
var _pieces: Array = []   # [MeshInstance3D, velocidade, giro (eixo*ângulo/s), pousou]
var _burst := false
var _orig_glow: Array = []   # por material: [brilhava, cor, energia]


static func spawn(parent: Node, enemy: Node3D, base_kind: String, blow_dir: Vector3, is_boss: bool) -> Node3D:
	if parent == null or not parent.is_inside_tree() or enemy == null or not is_instance_valid(enemy):
		return null
	var model: Node3D = enemy.get("_model_root") as Node3D
	if model == null or not is_instance_valid(model) or model.get_parent() != enemy:
		return null
	var script: GDScript = load("res://scripts/combat/enemy_corpse.gd")
	var corpse: Node3D = script.new()
	parent.add_child(corpse)
	corpse.call("_adopt", enemy, model, base_kind, blow_dir, is_boss)
	return corpse


func _adopt(enemy: Node3D, model: Node3D, base_kind: String, blow_dir: Vector3, is_boss: bool) -> void:
	add_to_group("enemy_corpses")
	_base_kind = base_kind
	_look = CreatureFx.look(enemy, base_kind)
	_is_boss = is_boss
	_fall_time = BOSS_FALL_TIME if is_boss else MOB_FALL_TIME
	_hold_time = BOSS_HOLD_TIME if is_boss else MOB_HOLD_TIME
	_fade_time = BOSS_FADE_TIME if is_boss else MOB_FADE_TIME

	var pos := enemy.global_position
	var yaw := enemy.rotation.y
	var sv: Variant = enemy.get("_sprite_visual")
	if sv is Node and is_instance_valid(sv):
		(sv as Node).set_process(false)
		(sv as Node).set_physics_process(false)
	for anim: Node in model.find_children("*", "AnimationPlayer", true, false):
		if anim is AnimationPlayer:
			(anim as AnimationPlayer).stop()
	# Desvincula do nó de rede antes do queue_free() para evitar qualquer acesso no _process.
	enemy.set("_model_root", null)
	enemy.set("_sprite_visual", null)
	enemy.remove_child(model)

	global_position = pos
	rotation = Vector3(0.0, yaw, 0.0)
	_start_pos = pos
	_ground_y = WorldTerrain.height_at(pos.x, pos.z)

	_pivot = Node3D.new()
	_pivot.name = "CorpsePivot"
	add_child(_pivot)
	_pivot.add_child(model)

	# Direção do empurrão final em coordenadas do mundo e eixo local de tombamento.
	var push := Vector3(blow_dir.x, 0.0, blow_dir.z)
	if push.length_squared() < 0.001:
		push = Vector3(sin(yaw), 0.0, cos(yaw))
	else:
		push = push.normalized()
	_slide_vec = push * (0.45 if is_boss else 0.72)

	var local_push := global_basis.orthonormalized().inverse() * push
	local_push.y = 0.0
	if local_push.length_squared() < 0.001:
		local_push = Vector3.BACK
	else:
		local_push = local_push.normalized()
	_fall_axis = Vector3.UP.cross(local_push).normalized()
	if _fall_axis.length_squared() < 0.001:
		_fall_axis = Vector3.RIGHT
	_fall_angle = deg_to_rad(80.0 if is_boss else 84.0)

	_clone_materials(model)
	_apply_flash(1.0)
	if base_kind == "waystone_sentinel":
		_start_crumble()


func _start_crumble() -> void:
	_crumble = true
	var center := global_position + Vector3.UP * 1.6
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name) ^ int(global_position.x * 13.0)
	for mesh: MeshInstance3D in _meshes:
		if mesh.has_meta("ink_hull"):   # a linha não vira pedra: some quando o corpo estoura
			continue
		var frame := mesh.global_transform
		var out := frame.origin - center
		out.y = 0.0
		out = out.normalized() if out.length() > 0.05 else Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
		var vel := out * rng.randf_range(1.2, 3.6) + Vector3.UP * rng.randf_range(1.5, 4.2)
		var axis := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		_pieces.append([mesh, vel, axis * rng.randf_range(2.0, 7.0), false, frame])


func _clone_materials(root_node: Node) -> void:
	# Duplica apenas os materiais deste corpo para nunca alterar o cache compartilhado
	# (MobModelVisual._toons) dos inimigos ainda vivos.
	for node: Node in root_node.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh == null:
			continue
		_meshes.append(mesh)
		var src: Material = mesh.material_override
		if src == null and mesh.mesh != null and mesh.mesh.get_surface_count() > 0:
			src = mesh.get_active_material(0)
		if src is StandardMaterial3D:
			var dup := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
			mesh.material_override = dup
			_mats.append(dup)
			# O clarão de golpe é branco; brilho de verdade (runas) tem cor.
			var glows := dup.emission_enabled and not dup.emission.is_equal_approx(Color(1, 1, 1))
			_orig_glow.append([glows, dup.emission, dup.emission_energy_multiplier])
			_base_colors.append(dup.albedo_color)
	for node: Node in root_node.find_children("*", "Sprite3D", true, false):
		var sp := node as Sprite3D
		if sp == null:
			continue
		_sprites.append(sp)
		_sprite_colors.append(sp.modulate)


func _apply_flash(strength: float) -> void:
	for mat: StandardMaterial3D in _mats:
		mat.emission_enabled = strength > 0.01
		mat.emission = Color(1.0, 0.96, 0.9)
		mat.emission_energy_multiplier = strength * (2.0 if _is_boss else 1.55)
	for i in _sprites.size():
		_sprites[i].modulate = _sprite_colors[i].lerp(Color(1.0, 1.0, 1.0, _sprite_colors[i].a), strength * 0.85)


func _begin_dissolve() -> void:
	if _dissolving:
		return
	_dissolving = true
	for mesh: MeshInstance3D in _meshes:
		if is_instance_valid(mesh):
			mesh.material_overlay = null
			if mesh.material_override is ShaderMaterial:
				mesh.visible = false   # rosto desenhado não aceita alpha neste renderizador
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mat: StandardMaterial3D in _mats:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


func _on_land() -> void:
	if _landed:
		return
	_landed = true
	var parent := get_parent()
	if parent != null and OrganicFx.enabled:
		var prof := _look
		var dust_col := OrganicFx._c(str(prof.get("dust", "a89578")))
		var count := 9 if _is_boss else 4
		var spread := 1.4 if _is_boss else 0.7
		OrganicFx.dust(parent, global_position + Vector3(0.0, 0.08, 0.0), count, spread, dust_col, 1.15 if _is_boss else 0.8, 1.1 if _is_boss else 0.75)
	if _is_boss:
		get_tree().call_group("game_camera", "shake", 0.24)


func _process(delta: float) -> void:
	_elapsed += delta
	if _crumble:
		_process_crumble(delta)
		return
	var total := _fall_time + _hold_time + _fade_time
	if _elapsed >= total:
		queue_free()
		return

	# 1. Clarão branco rápido no impacto final.
	var flash_t := 1.0 - clampf(_elapsed / FLASH_TIME, 0.0, 1.0)
	_apply_flash(flash_t)

	# 2. Fase de queda / esmagamento com aceleração natural e deslize no sentido do golpe.
	var fall_u := clampf(_elapsed / _fall_time, 0.0, 1.0)
	var slide_ease := 1.0 - pow(1.0 - fall_u, 2.5)
	var xz := _start_pos + _slide_vec * slide_ease
	var ground := WorldTerrain.height_at(xz.x, xz.z)

	var fade_start := _fall_time + _hold_time
	var fade_u := clampf((_elapsed - fade_start) / _fade_time, 0.0, 1.0) if _elapsed >= fade_start else 0.0
	var sink := (0.42 if _is_boss else 0.28) * fade_u * fade_u
	var shrink := lerpf(1.0, 0.82, fade_u)

	if _base_kind == "slime":
		# Gosma achata em poça com leve rebote elástico.
		var splat := 1.0 - pow(1.0 - fall_u, 3.0)
		var wide := lerpf(1.0, 1.55, splat) * shrink
		var flat := lerpf(1.0, 0.16, splat) * shrink
		_pivot.scale = Vector3(wide, flat, wide)
		global_position = Vector3(xz.x, ground - sink * 0.5, xz.z)
	elif _base_kind in ["zoifly", "frost_owl", "frost_elemental"]:
		# Olho alado perde sustentação e despenca girando até o chão.
		var drop := fall_u * fall_u
		var y := lerpf(_start_pos.y, ground, drop) - sink
		global_position = Vector3(xz.x, y, xz.z)
		_pivot.basis = Basis(_fall_axis, _fall_angle * drop) * Basis(Vector3.UP, fall_u * 1.4)
		var squash := 1.0 + 0.14 * sin(fall_u * PI)
		_pivot.scale = Vector3(squash, 1.0 / squash, squash) * shrink
	else:
		# Tombamento acelerado (gravidade) com pequeno quique ao bater no chão.
		var tilt_u: float
		if fall_u < 0.82:
			var k := fall_u / 0.82
			tilt_u = k * k
		else:
			var b := (fall_u - 0.82) / 0.18
			tilt_u = 1.0 - sin(b * PI) * 0.07
		_pivot.basis = Basis(_fall_axis, _fall_angle * tilt_u)
		var pop := 1.0 + 0.10 * flash_t
		_pivot.scale = Vector3(pop, 1.0 / pop, pop) * shrink
		global_position = Vector3(xz.x, lerpf(_start_pos.y, ground, fall_u) - sink, xz.z)

	if fall_u >= 0.85:
		_on_land()

	# 3. Dissipação: afunda suavemente no terreno e some em alpha.
	if _elapsed >= fade_start:
		_begin_dissolve()
		var alpha := 1.0 - fade_u * fade_u
		for i in _mats.size():
			var col := _base_colors[i]
			_mats[i].albedo_color = Color(col.r, col.g, col.b, col.a * alpha)
		for i in _sprites.size():
			var sc := _sprite_colors[i]
			_sprites[i].modulate = Color(sc.r, sc.g, sc.b, sc.a * alpha)


## Treme com as runas piscando, estoura em pedras que caem com peso e quicam,
## e então as pedras afundam e somem.
func _process_crumble(delta: float) -> void:
	if _elapsed >= CRUMBLE_TOTAL:
		queue_free()
		return
	if _elapsed < CRUMBLE_SHAKE:
		var u := _elapsed / CRUMBLE_SHAKE
		_pivot.position = Vector3(sin(_elapsed * 70.0), 0.0, cos(_elapsed * 61.0)) * 0.06 * u
		_pivot.rotation.x = -0.12 * u
		var pulse := absf(sin(_elapsed * 28.0)) * u
		for i in _mats.size():
			var glow: Array = _orig_glow[i]
			if bool(glow[0]):
				_mats[i].emission_enabled = true
				_mats[i].emission = glow[1]
				_mats[i].emission_energy_multiplier = float(glow[2]) * (1.5 + 3.0 * pulse)
			else:
				_mats[i].emission_enabled = pulse > 0.3
				_mats[i].emission = Color(1.0, 0.7, 0.4)
				_mats[i].emission_energy_multiplier = pulse * 0.6
		return
	if not _burst:
		_burst = true
		for mesh: MeshInstance3D in _meshes:
			if is_instance_valid(mesh) and mesh.has_meta("ink_hull"):
				mesh.visible = false
		for extra: Node in _pivot.find_children("Heart*", "", true, false):   # luz e fagulhas do coração
			extra.queue_free()
		for i in _mats.size():
			_mats[i].emission_enabled = bool(_orig_glow[i][0])
		for piece: Array in _pieces:
			var mesh: MeshInstance3D = piece[0]
			if not is_instance_valid(mesh):
				continue
			var frame := mesh.global_transform
			mesh.get_parent().remove_child(mesh)
			add_child(mesh)
			mesh.global_transform = frame
		var parent := get_parent()
		if parent != null and OrganicFx.enabled:
			var mid := global_position + Vector3.UP * 1.4
			OrganicFx.shards(parent, mid, Vector3.UP, Color("5b6563"), 14, 4.2, 1.3)
			OrganicFx.dust(parent, global_position + Vector3(0, 0.1, 0), 18, 2.6, Color("9a9480"), 1.8, 1.5)
			OrganicFx.embers(parent, mid, Color("ffb760"), 20, 2.0, 1.4, 1.1)
		get_tree().call_group("game_camera", "shake", 0.35)
	var fade_u := clampf((_elapsed - (CRUMBLE_TOTAL - 0.8)) / 0.8, 0.0, 1.0)
	for piece: Array in _pieces:
		var mesh: MeshInstance3D = piece[0]
		if not is_instance_valid(mesh):
			continue
		var pos := mesh.global_position
		if not bool(piece[3]):
			var vel: Vector3 = piece[1]
			vel.y -= 16.0 * delta
			pos += vel * delta
			var spin: Vector3 = piece[2]
			if spin.length() > 0.01:
				mesh.global_basis = Basis(spin.normalized(), spin.length() * delta) * mesh.global_basis
			var floor_y := WorldTerrain.height_at(pos.x, pos.z) + 0.08
			if pos.y < floor_y:
				pos.y = floor_y
				if vel.y < -2.5:
					vel = Vector3(vel.x * 0.45, -vel.y * 0.3, vel.z * 0.45)
					piece[2] = spin * 0.5
				else:
					piece[3] = true
			piece[1] = vel
		pos.y -= 0.6 * fade_u * delta
		mesh.global_position = pos
	# Runas apagando aos poucos; depois tudo some.
	var dim := clampf(1.0 - (_elapsed - CRUMBLE_SHAKE) / 1.4, 0.0, 1.0)
	for i in _mats.size():
		if bool(_orig_glow[i][0]):
			_mats[i].emission = _orig_glow[i][1]
			_mats[i].emission_energy_multiplier = float(_orig_glow[i][2]) * (0.2 + 1.8 * dim)
	if fade_u > 0.0:
		_begin_dissolve()
		var alpha := 1.0 - fade_u * fade_u
		for i in _mats.size():
			var col := _base_colors[i]
			_mats[i].albedo_color = Color(col.r, col.g, col.b, col.a * alpha)

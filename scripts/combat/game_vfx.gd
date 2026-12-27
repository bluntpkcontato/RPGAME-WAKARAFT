extends RefCounted
## Efeitos próprios do jogo em peças low poly (vfx/*.vfx.json, feitos por
## tools/vfx/make_specs.py e tocados pelo motor addons/maneki_vfx). Cada máquina toca os seus a
## partir dos eventos de combate que já recebe: nada disso passa pela rede.
##
## `play` escolhe o efeito pelo nome; `emit` traduz os tipos antigos de acerto, esquiva e coleta.

const Vfx = preload("res://addons/maneki_vfx/maneki_vfx.gd")
const VfxPool = preload("res://scripts/combat/vfx_pool.gd")
const FlameBed = preload("res://scripts/combat/flame_bed.gd")
const FOLDER := "res://vfx/"
const MAX_ALIVE := 40

## fx: arquivo em vfx/. ground: nasce no chão e acompanha a ladeira. near: metros puxados para a
## câmera, para o acerto não ficar escondido dentro do corpo atingido.
const KINDS := {
	"impact": {"fx": "steel_hit", "near": 0.7},
	"impact_big": {"fx": "steel_crit", "near": 0.8},
	"block": {"fx": "block", "near": 0.5},
	"hurt": {"fx": "hurt", "near": 0.7},
	"arrow_hit": {"fx": "arrow_hit", "near": 0.6},
	"thorn_hit": {"fx": "thorn_hit", "near": 0.6},
	"spell_hit": {"fx": "ice_hit", "near": 0.6},
	"fire_hit": {"fx": "fire_hit", "near": 0.6},
	"thunder_hit": {"fx": "volt_hit", "near": 0.6},
	"cast_spark": {"fx": "ice_spark"},
	"fire_spark": {"fx": "fire_spark"},
	"thunder_spark": {"fx": "volt_spark"},
	"blink": {"fx": "ice_blink", "ground": true},
	"fire_blink": {"fx": "fire_blink", "ground": true},
	"thunder_blink": {"fx": "volt_blink", "ground": true},
	"frost_nova": {"fx": "ice_crown", "ground": true},
	"fire_ring": {"fx": "fire_hit", "scale": 1.6, "near": 0.6},
	"frost": {"fx": "ice_hit", "scale": 1.3, "near": 0.6},
	"shatter": {"fx": "steel_crit", "near": 0.7},
	"collect": {"fx": "collect"},
	"food": {"fx": "collect", "scale": 0.8},
	"water": {"fx": "water"},
	"enemy_death": {"fx": "death", "near": 0.4},
	"boss_death": {"fx": "death", "scale": 3.0, "near": 1.0},
}

## Efeitos que já tocaram, escondidos e prontos para tocar de novo: montar um do zero custa
## alguns milissegundos, e um grupo lutando pede dezenas por segundo.
const KEEP := 8
static var _warm := false
static var _rested := {}      # nome -> Array de efeitos parados
static var _played := 0


static func has_kind(kind: String) -> bool:
	return KINDS.has(kind)


static func emit(parent: Node, at: Vector3, kind: String, facing := Vector3.ZERO) -> Node3D:
	var row: Dictionary = KINDS[kind]
	return play(parent, str(row["fx"]), at, float(row.get("scale", 1.0)), {
		"way": facing, "ground": row.get("ground", false), "near": row.get("near", 0.0)})


## Toca vfx/<name>.vfx.json em `at`. opts: way (direção do golpe), ground, near, seconds (estica
## para durar esse tempo).
static func play(parent: Node, name: String, at: Vector3, scale := 1.0, opts := {}) -> Node3D:
	if parent == null or not parent.is_inside_tree():
		return null
	if parent.get_tree().get_nodes_in_group("game_vfx").size() >= MAX_ALIVE:
		return null
	var basis := Basis.IDENTITY
	var way: Vector3 = opts.get("way", Vector3.ZERO)
	way.y = 0.0
	if way.length_squared() > 0.0001:
		basis = Basis.looking_at(way.normalized(), Vector3.UP)
	if opts.get("ground", false):
		var place := floor_at(at)
		at = place.origin
		basis = place.basis * basis
	elif opts.has("near"):
		var camera := parent.get_viewport().get_camera_3d()
		if camera != null:
			at += camera.global_basis.z.normalized() * float(opts["near"])
	var fx := _wake(parent, name)
	if fx == null:
		fx = Vfx.spawn(FOLDER + name + ".vfx.json", parent, null)
		if fx == null:
			return null
		fx.set("autofree", false)
		fx.connect("finished", _rest.bind(fx, name))
	if name.begins_with("fire_"):
		_fire(parent, name, at, scale)
	fx.add_to_group("game_vfx")
	fx.add_to_group("pixel_fx")
	fx.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fx.global_transform = Transform3D(basis.scaled(Vector3.ONE * scale), at)
	if opts.has("seconds"):
		fx.set("speed", float(fx.call("spec")["duration"]) / maxf(float(opts["seconds"]), 0.1))
	return fx


## Um efeito parado deste nome, já tocando do começo; null quando não há.
static func _wake(parent: Node, name: String) -> Node3D:
	var waiting: Array = _rested.get(name, [])
	for i in range(waiting.size() - 1, -1, -1):
		if not is_instance_valid(waiting[i]) or (waiting[i] as Node).is_queued_for_deletion():
			waiting.remove_at(i)
		elif (waiting[i] as Node).get_parent() == parent:
			var fx: Node3D = waiting[i]
			waiting.remove_at(i)
			_played += 1
			fx.set_meta("mvfx_seed", _played)      # cada vez sai um pouco diferente
			fx.set("speed", 1.0)
			fx.visible = true
			fx.set_process(true)
			fx.call("play")
			return fx
	return null


static func _rest(fx: Node3D, name: String) -> void:
	var waiting: Array = _rested.get_or_add(name, [])
	if waiting.size() >= KEEP:
		fx.queue_free()
		return
	fx.remove_from_group("game_vfx")
	fx.remove_from_group("pixel_fx")
	fx.visible = false
	fx.set_process(false)
	waiting.append(fx)


## Corpo do fogo: bolas que borbulham (VfxPool), línguas (FlameBed), halo e brasas.
static func _fire(parent: Node, name: String, at: Vector3, scale: float) -> void:
	var pool: Node3D = VfxPool.get_pool(parent)
	if pool == null:
		return
	var glow := Color(1.0, 0.36, 0.04, 0.26)
	match name:
		"fire_burst":
			# Miolo que sobe em cogumelo, saia que corre rente ao chão e línguas em volta.
			for i in 16:
				var way := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(0.0, 1.0) + Vector3.UP * randf_range(0.5, 1.5)
				pool.emit(VfxPool.FIRE, at + way * 0.45 * scale, way * randf_range(1.6, 3.8) * scale, randf_range(0.5, 1.0),
						randf_range(0.7, 1.25) * scale, Color.WHITE, 3.0, 3.6, 1.35)
			for i in 18:
				var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + randf()) / 18.0)
				pool.emit(VfxPool.FIRE, at + way * 0.5 * scale + Vector3(0, 0.25, 0), way * randf_range(5.0, 9.0) * scale + Vector3.UP * randf_range(0.2, 1.2),
						randf_range(0.32, 0.65), randf_range(0.4, 0.8) * scale, Color.WHITE, 2.4, 4.6, 1.3)
			FlameBed.area(parent, at, 1.9 * scale, 0.95, 2.3 * scale)
			for i in 16:
				var way := Vector3.UP.rotated(Vector3.RIGHT, randf_range(-0.9, 0.9)).rotated(Vector3.UP, randf() * TAU)
				pool.emit(VfxPool.EMBER, at + Vector3(0, 0.5, 0), way * randf_range(3.0, 7.0), randf_range(0.7, 1.5), randf_range(0.06, 0.13), Color("ffae3a"), 0.8, 2.2, 0.4)
			pool.emit(VfxPool.EMBER, at + Vector3(0, 0.9 * scale, 0), Vector3.UP, 0.55, 5.5 * scale, glow, 0.0, 0.0, 1.25)
			# A fumaça escura só aparece quando a chama já abriu.
			parent.get_tree().create_timer(0.3, false).timeout.connect(func() -> void:
				if not is_instance_valid(pool):
					return
				for i in 9:
					var way := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * sqrt(randf())
					pool.emit(VfxPool.DUST, at + way * 1.2 * scale + Vector3(0, randf_range(0.6, 1.6) * scale, 0), way * 0.8 + Vector3.UP * randf_range(1.0, 2.2),
							randf_range(0.8, 1.4), randf_range(0.7, 1.2) * scale, Color("4a3f3a"), 0.5, 1.2, 1.7))
		"fire_hit":
			for i in 7:
				var way := Vector3(randf_range(-1, 1), randf_range(-0.2, 1.2), randf_range(-1, 1))
				pool.emit(VfxPool.FIRE, at + way * 0.12 * scale, way * randf_range(1.0, 2.8) * scale, randf_range(0.26, 0.5),
						randf_range(0.26, 0.5) * scale, Color.WHITE, 2.6, 4.5, 1.4)
			pool.emit(VfxPool.EMBER, at, Vector3.ZERO, 0.3, 1.8 * scale, glow, 0.0, 0.0, 1.2)
		"fire_blink":
			FlameBed.ring(parent, at, 0.55 * scale, 0.6, 1.0 * scale)
			for i in 9:
				var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + randf()) / 9.0)
				pool.emit(VfxPool.FIRE, at + way * 0.3 * scale + Vector3(0, 0.2, 0), way * randf_range(1.6, 3.2) * scale + Vector3.UP * 0.8,
						randf_range(0.3, 0.55), randf_range(0.28, 0.5) * scale, Color.WHITE, 2.4, 4.2, 1.3)
			pool.emit(VfxPool.EMBER, at + Vector3(0, 0.6, 0), Vector3.ZERO, 0.4, 2.8 * scale, glow, 0.0, 0.0, 1.2)


## Ponto no chão, inclinado como a ladeira. Numa ponte ou plataforma vale a altura do golpe.
static func floor_at(at: Vector3) -> Transform3D:
	var ground := WorldTerrain.height_at(at.x, at.z)
	if absf(ground - at.y) > 1.5:
		return Transform3D(Basis.IDENTITY, at)
	var normal := WorldTerrain.normal_at(at.x, at.z)
	return Transform3D(Basis(Quaternion(Vector3.UP, normal)) if normal.y > 0.5 else Basis.IDENTITY, Vector3(at.x, ground + 0.06, at.z))


## Malha deitada que segue o relevo, para marcas e ondas não cortarem a ladeira. Plana quando o
## chão é plano. `turn` gira o desenho (o UV), nunca as alturas.
static func ground_sheet(at: Vector3, size: float, turn := 0.0) -> Mesh:
	var base := WorldTerrain.height_at(at.x, at.z)
	var cells := clampi(ceili(size / 0.9), 2, 14)
	var heights := PackedFloat32Array()
	var bumpy := false
	if absf(at.y - base) < 1.5:
		for z in cells + 1:
			for x in cells + 1:
				var h := WorldTerrain.height_at(at.x + (float(x) / cells - 0.5) * size, at.z + (float(z) / cells - 0.5) * size) - base
				h = clampf(h, -2.5, 2.5)
				bumpy = bumpy or absf(h) > 0.03
				heights.append(h)
	if not bumpy:
		cells = 1
		heights = PackedFloat32Array([0, 0, 0, 0])
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var row := cells + 1
	for z in row:
		for x in row:
			var uv := Vector2(float(x) / cells, float(z) / cells)
			points.append(Vector3((uv.x - 0.5) * size, heights[z * row + x], (uv.y - 0.5) * size))
			uvs.append((uv - Vector2.ONE * 0.5).rotated(turn) + Vector2.ONE * 0.5)
			if x < cells and z < cells:
				var i := z * row + x
				indices.append_array(PackedInt32Array([i, i + 1, i + row, i + 1, i + row + 1, i + row]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Compila os shaders no carregamento, para o primeiro golpe não engasgar.
static func warm_up(host: Node) -> void:
	if _warm or host == null or not host.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	_warm = true
	for listed in ResourceLoader.list_directory(FOLDER):
		if not listed.ends_with(".vfx.json"):
			continue
		var file := listed.trim_suffix(".vfx.json")
		if not is_instance_valid(host) or not host.is_inside_tree():
			return
		Vfx.warm_up(FOLDER + file + ".vfx.json", host)
		await host.get_tree().process_frame

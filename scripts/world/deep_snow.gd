extends MeshInstance3D
## Neve funda das Terras Nevadas: um tapete de malha fina que acompanha a câmera, com a
## altura de snow_map.depth_at. Quem anda abre uma vala com pegadas; o vento a fecha.
## Só visual: a colisão continua sendo o chão.

const SnowMap = preload("res://scripts/world/snow_map.gd")
const SPAN := 56.32
const PX := 512
const METER := PX / SPAN          # pixels do rastro por metro
const STEP := 0.22                # malha; o tapete anda de passo em passo para não tremer
const FILL_TIME := 80.0           # s até o rastro sumir
const ROWS := 3                   # linhas do rastro envelhecidas por quadro

var _data := PackedByteArray()
var _used := PackedByteArray()    # linhas com alguma marca
var _tex: ImageTexture
var _mat: ShaderMaterial
var _corner := Vector2i(1 << 28, 0)
var _row := 0
var _sweep := 0.0
var _fade := 0
var _dirty := false
var _last := {}                   # id: [último ponto, distância andada, lado do pé]


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	var plane := PlaneMesh.new()
	plane.size = Vector2(SPAN, SPAN)
	plane.subdivide_width = 255
	plane.subdivide_depth = 255
	mesh = plane
	custom_aabb = AABB(Vector3(-SPAN * 0.5, -5, -SPAN * 0.5), Vector3(SPAN, 60, SPAN))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_data.resize(PX * PX)
	_used.resize(PX)
	_tex = ImageTexture.create_from_image(_image())
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/snow_deep.gdshader")
	_mat.set_shader_parameter("field", SnowMap.field_texture())
	_mat.set_shader_parameter("field_origin", SnowMap.CENTER - SnowMap.HALF)
	_mat.set_shader_parameter("field_cell", SnowMap.CELL)
	_mat.set_shader_parameter("snow_crust", preload("res://assets/third_party/ambientcg_snow010a/crust.png"))
	_mat.set_shader_parameter("pressed", _tex)
	_mat.render_priority = -100
	material_override = _mat
	visible = false


func _image() -> Image:
	return Image.create_from_data(PX, PX, false, Image.FORMAT_R8, _data)


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	visible = SnowMap.holds(camera.global_position.z)
	if not visible:
		_last.clear()
		return
	# Centro do quadro no chão.
	var ahead := -camera.global_basis.z
	var reach := clampf((camera.global_position.y - 2.0) / maxf(-ahead.y, 0.2), 0.0, 60.0)
	var mid := camera.global_position + ahead * reach
	var center := Vector2(snappedf(mid.x, STEP), snappedf(mid.z, STEP))
	global_position = Vector3(center.x, 0, center.y)
	_mat.set_shader_parameter("patch_center", center)
	_scroll(Vector2i(floori((center.x - SPAN * 0.5) * METER), floori((center.y - SPAN * 0.5) * METER)))
	for group: String in ["players", "enemies"]:
		for node: Node in get_tree().get_nodes_in_group(group):
			if node is Node3D and (node as Node3D).is_visible_in_tree():
				_walk(node as Node3D, center, 1.0 if group == "players" else 1.25)
	_age(delta)
	if _dirty:
		_dirty = false
		_tex.update(_image())


## O rastro mora em mundo módulo SPAN: o que entra pela borda começa limpo.
func _scroll(corner: Vector2i) -> void:
	var move := corner - _corner
	if move == Vector2i.ZERO:
		return
	if absi(move.x) >= PX or absi(move.y) >= PX:
		_data.fill(0)
		_used.fill(0)
	else:
		for k in absi(move.x):
			var x := posmod(_corner.x + PX + k if move.x > 0 else _corner.x - 1 - k, PX)
			for y in PX:
				if _used[y] > 0:
					_data[y * PX + x] = 0
		for k in absi(move.y):
			var y := posmod(_corner.y + PX + k if move.y > 0 else _corner.y - 1 - k, PX)
			if _used[y] > 0:
				for x in PX:
					_data[y * PX + x] = 0
				_used[y] = 0
	_corner = corner
	_dirty = true


func _walk(who: Node3D, center: Vector2, size: float) -> void:
	var at := who.global_position
	var flat := Vector2(at.x, at.z)
	var id := who.get_instance_id()
	var off := (flat - center).abs()
	if maxf(off.x, off.y) > SPAN * 0.5 - 1.0 or at.y - SnowMap.height_at(at.x, at.z) > 0.35:
		_last.erase(id)
		return
	if not _last.has(id):
		_last[id] = [flat, 0.0, 1.0]
		_press(flat, flat, 0.30 * size, 0.56 * size, 0.95)
		return
	var was: Array = _last[id]
	var gone := flat.distance_to(was[0])
	if gone < 0.07:
		return
	if gone > 3.0:   # teleporte: abre a cova onde caiu
		was[0] = flat
		_press(flat, flat, 0.30 * size, 0.56 * size, 0.95)
		return
	# O corpo abre a vala; os pés, alternados, chegam ao fundo.
	_press(was[0], flat, 0.20 * size, 0.48 * size, 0.72)
	was[1] = float(was[1]) + gone
	if float(was[1]) > 0.62 * size:
		was[1] = 0.0
		was[2] = -float(was[2])
		var way := (flat - (was[0] as Vector2)).normalized()
		var foot := flat + way.orthogonal() * float(was[2]) * 0.17 * size
		_press(foot - way * 0.12, foot + way * 0.12, 0.10 * size, 0.24 * size, 1.0)
	was[0] = flat


func _press(a: Vector2, b: Vector2, inner: float, outer: float, force: float) -> void:
	var pa := a * METER
	var ab := b * METER - pa
	var span := maxf(ab.length_squared(), 0.0001)
	var r0 := inner * METER
	var r1 := outer * METER
	var lo := pa.min(pa + ab) - Vector2(r1, r1)
	var hi := pa.max(pa + ab) + Vector2(r1, r1)
	for y in range(floori(lo.y), ceili(hi.y) + 1):
		var wy := posmod(y, PX)
		_used[wy] = 1
		for x in range(floori(lo.x), ceili(hi.x) + 1):
			var p := Vector2(x + 0.5, y + 0.5) - pa
			var d := (p - ab * clampf(p.dot(ab) / span, 0.0, 1.0)).length()
			if d >= r1:
				continue
			var i := wy * PX + posmod(x, PX)
			var v := int((1.0 - smoothstep(r0, r1, d)) * force * 255.0)
			if v > _data[i]:
				_data[i] = v
	_dirty = true


func _age(delta: float) -> void:
	_sweep += delta
	for k in ROWS:
		if _used[_row] > 0 and _fade > 0:
			var any := 0
			for i in range(_row * PX, (_row + 1) * PX):
				var v := _data[i]
				if v > 0:
					v = maxi(v - _fade, 0)
					_data[i] = v
					any |= v
			_used[_row] = 1 if any > 0 else 0
			_dirty = true
		_row += 1
		if _row >= PX:
			_row = 0
			_fade = maxi(1, roundi(255.0 * _sweep / FILL_TIME))
			_sweep = 0.0

extends RefCounted
## Mapa das trilhas de terra: um ponto a cada 0,5 m guarda a distância até a borda da trilha
## mais perto. Cada DirtTrail carimba a sua aqui e o terreno (ground.gdshader) pinta a terra
## no próprio relevo; onde duas se encontram, a união suave faz a curva.

const CELL := 0.5
const FROM := Vector2(-300.0, -270.0)      # os mesmos números de shaders/trail_zone.gdshaderinc
const WIDE := 1120
const DEEP := 1640
const BLEND := 1.3        # raio do arredondamento nas junções
const REACH := 1.5        # até onde fora da borda a distância é guardada

static var _field := PackedByteArray()
static var _texture: ImageTexture
static var _dirty := false


## Começa vazio (sem trilha em lugar nenhum). O chão chama antes de aparecer.
static func publish() -> void:
	if _field.is_empty():
		_field.resize(WIDE * DEEP)
		_field.fill(255)
	_upload()


static func clear() -> void:
	_field = PackedByteArray()
	publish()


## Distância até a borda, em metros (negativa dentro da trilha; 2 = longe).
static func edge(at: Vector3) -> float:
	var ix := roundi((at.x - FROM.x) / CELL - 0.5)
	var iz := roundi((at.z - FROM.y) / CELL - 0.5)
	if _field.is_empty() or ix < 0 or iz < 0 or ix >= WIDE or iz >= DEEP:
		return 2.0
	return (_field[iz * WIDE + ix] / 255.0 - 0.5) * 4.0


static func stamp(points: PackedVector3Array, widths: PackedFloat32Array) -> void:
	if _field.is_empty():
		publish()
	var own := {}
	for i in points.size() - 1:
		var a := Vector2(points[i].x, points[i].z)
		var b := Vector2(points[i + 1].x, points[i + 1].z)
		var wa := widths[i]
		var wb := widths[i + 1]
		var ab := b - a
		var len_sq := maxf(ab.length_squared(), 0.000001)
		var reach := maxf(wa, wb) + REACH
		var x0 := clampi(int((minf(a.x, b.x) - reach - FROM.x) / CELL), 0, WIDE - 1)
		var x1 := clampi(int((maxf(a.x, b.x) + reach - FROM.x) / CELL) + 1, 0, WIDE - 1)
		var z0 := clampi(int((minf(a.y, b.y) - reach - FROM.y) / CELL), 0, DEEP - 1)
		var z1 := clampi(int((maxf(a.y, b.y) + reach - FROM.y) / CELL) + 1, 0, DEEP - 1)
		for iz in range(z0, z1 + 1):
			for ix in range(x0, x1 + 1):
				var p := FROM + Vector2(ix + 0.5, iz + 0.5) * CELL
				var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
				var d := p.distance_to(a + ab * t) - lerpf(wa, wb, t)
				if d < REACH:
					var at := iz * WIDE + ix
					if d < float(own.get(at, 9.0)):
						own[at] = d
	for at: int in own:
		var here := (_field[at] / 255.0 - 0.5) * 4.0
		var d: float = own[at]
		if here < REACH:
			var h := clampf(0.5 + 0.5 * (d - here) / BLEND, 0.0, 1.0)
			d = lerpf(d, here, h) - BLEND * h * (1.0 - h)
		_field[at] = int(clampf(0.5 + d / 4.0, 0.0, 1.0) * 255.0)
	if not _dirty:
		_dirty = true
		_upload.call_deferred()


static func _upload() -> void:
	_dirty = false
	if DisplayServer.get_name() == "headless":
		return
	var image := Image.create_from_data(WIDE, DEEP, false, Image.FORMAT_R8, _field)
	if _texture == null:
		_texture = ImageTexture.create_from_image(image)
	else:
		_texture.update(image)
	RenderingServer.global_shader_parameter_set(&"trail_mask", _texture)

extends RefCounted
## Calçamento da vila num piso só. Praça, ruas e estradas viram formas numa
## máscara (união suave): onde se cruzam, fundem em curva, sem nenhuma camada
## por cima da outra. A malha acompanha o relevo e o shader desenha as pedras,
## o meio-fio e os anéis da praça.

const RES := 0.2          # metros por ponto da máscara
const BLEND := 0.9        # raio do arredondamento nas junções
const SPAN := 4.0         # faixa de distância guardada na máscara, em metros
const TEX := "res://assets/world/vila/calcada_"
const CODE := """
shader_type spatial;
render_mode cull_back;
uniform sampler2D mask : filter_linear, repeat_disable;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 region_min;
uniform vec2 region_size;
uniform vec2 plaza_center;
uniform float plaza_radius = 11.0;
varying vec2 wp;

void vertex() {
	wp = VERTEX.xz;
}

float ring(float r, float at, float half_width) {
	return 1.0 - smoothstep(half_width - 0.03, half_width + 0.03, abs(r - at));
}

void fragment() {
	float d = (0.5 - texture(mask, (wp - region_min) / region_size).r) * 4.0;
	vec3 tex = texture(albedo_tex, wp * 0.25).rgb * 0.70;
	float grain = texture(albedo_tex, wp * 1.3 + vec2(0.37)).r;
	if (d + (grain - 0.35) * 0.3 > 0.0) {
		discard;   // borda de pedras soltas
	}
	float r = distance(wp, plaza_center);
	vec3 col = tex * vec3(0.90, 0.83, 0.74);
	col = mix(col, tex * vec3(1.08, 1.0, 0.88), 1.0 - step(plaza_radius, r));
	float bands = max(ring(r, plaza_radius, 0.2), max(ring(r, 6.0, 0.14), ring(r, 2.85, 0.16)));
	col = mix(col, tex * vec3(0.55, 0.46, 0.40), bands);
	col = mix(col, tex * vec3(0.60, 0.53, 0.45), smoothstep(-0.34, -0.22, d));
	ALBEDO = col;
	ROUGHNESS = 0.93;
	NORMAL_MAP_DEPTH = 0.8;
	NORMAL_MAP = texture(normal_tex, wp * 0.25).rgb;
}
"""


static func _smin(a: float, b: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / BLEND, 0.0, 1.0)
	return lerpf(b, a, h) - BLEND * h * (1.0 - h)


## Cantos arredondados (Chaikin), mantendo as pontas.
static func smooth(points: PackedVector3Array, passes := 3) -> PackedVector3Array:
	var out := points
	for k in passes:
		if out.size() < 3:
			return out
		var next := PackedVector3Array([out[0]])
		for i in out.size() - 1:
			next.append(out[i].lerp(out[i + 1], 0.25))
			next.append(out[i].lerp(out[i + 1], 0.75))
		next.append(out[out.size() - 1])
		out = next
	return out


## `paths`: [[PackedVector3Array, meia_largura]], `discs`: [[centro, raio]].
## `lift` devolve a altura local do piso em (x, z).
static func build(parent: Node3D, paths: Array, discs: Array, plaza: Vector3, plaza_radius: float, lift: Callable) -> MeshInstance3D:
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for path: Array in paths:
		for p: Vector3 in path[0]:
			low = low.min(Vector2(p.x, p.z) - Vector2.ONE * (float(path[1]) + 2.0))
			high = high.max(Vector2(p.x, p.z) + Vector2.ONE * (float(path[1]) + 2.0))
	for disc: Array in discs:
		var c := Vector2(disc[0].x, disc[0].z)
		low = low.min(c - Vector2.ONE * (float(disc[1]) + 2.0))
		high = high.max(c + Vector2.ONE * (float(disc[1]) + 2.0))
	low = low.floor()
	high = high.ceil()
	var w := int((high.x - low.x) / RES) + 1
	var h := int((high.y - low.y) / RES) + 1
	var field := PackedFloat32Array()
	field.resize(w * h)
	field.fill(SPAN)

	var shapes: Array = []
	for path: Array in paths:
		shapes.append([path[0], float(path[1])])
	for disc: Array in discs:
		shapes.append([PackedVector3Array([disc[0], disc[0]]), float(disc[1])])
	var own := PackedFloat32Array()
	own.resize(w * h)
	for shape: Array in shapes:
		var points: PackedVector3Array = shape[0]
		var radius: float = shape[1]
		var reach := radius + SPAN * 0.5
		own.fill(SPAN)
		var from := Vector2i(w, h)
		var to := Vector2i.ZERO
		for i in points.size() - 1:
			var a := Vector2(points[i].x, points[i].z)
			var b := Vector2(points[i + 1].x, points[i + 1].z)
			var ab := b - a
			var len_sq := maxf(ab.length_squared(), 0.000001)
			var x0 := clampi(int((minf(a.x, b.x) - reach - low.x) / RES), 0, w - 1)
			var x1 := clampi(int((maxf(a.x, b.x) + reach - low.x) / RES) + 1, 0, w - 1)
			var z0 := clampi(int((minf(a.y, b.y) - reach - low.y) / RES), 0, h - 1)
			var z1 := clampi(int((maxf(a.y, b.y) + reach - low.y) / RES) + 1, 0, h - 1)
			from = from.min(Vector2i(x0, z0))
			to = to.max(Vector2i(x1, z1))
			for iz in range(z0, z1 + 1):
				var pz := low.y + iz * RES
				for ix in range(x0, x1 + 1):
					var p := Vector2(low.x + ix * RES, pz)
					var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
					var d := p.distance_to(a + ab * t) - radius
					var at := iz * w + ix
					if d < own[at]:
						own[at] = d
		for iz in range(from.y, to.y + 1):
			for ix in range(from.x, to.x + 1):
				var at := iz * w + ix
				if own[at] < SPAN:
					field[at] = _smin(field[at], own[at])

	var bytes := PackedByteArray()
	bytes.resize(w * h)
	for i in w * h:
		bytes[i] = int(clampf(0.5 - field[i] / SPAN, 0.0, 1.0) * 255.0)
	var mask := ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_R8, bytes))

	# Malha em quadrados de 1 m, só onde há calçamento.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := int(1.0 / RES)
	var heights := {}
	var corner := func(ix: int, iz: int) -> Vector3:
		var key := Vector2i(ix, iz)
		if not heights.has(key):
			var x := low.x + ix * RES
			var z := low.y + iz * RES
			heights[key] = Vector3(x, float(lift.call(x, z)), z)
		return heights[key]
	for iz in range(0, h - step, step):
		for ix in range(0, w - step, step):
			var near := false
			for oz in step + 1:
				for ox in step + 1:
					if field[(iz + oz) * w + ix + ox] < 0.35:
						near = true
						break
				if near:
					break
			if not near:
				continue
			for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				st.set_normal(Vector3.UP)
				st.set_tangent(Plane(1, 0, 0, 1))
				var v: Vector3 = corner.call(ix + o.x * step, iz + o.y * step)
				st.set_uv(Vector2(v.x, v.z))
				st.add_vertex(v)

	var shader := Shader.new()
	shader.code = CODE
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("mask", mask)
	material.set_shader_parameter("albedo_tex", load(TEX + "cor.png"))
	material.set_shader_parameter("normal_tex", load(TEX + "nor.png"))
	material.set_shader_parameter("region_min", low - Vector2.ONE * RES * 0.5)
	material.set_shader_parameter("region_size", Vector2(w, h) * RES)
	material.set_shader_parameter("plaza_center", Vector2(plaza.x, plaza.z))
	material.set_shader_parameter("plaza_radius", plaza_radius)
	var mi := MeshInstance3D.new()
	mi.name = "Paving"
	mi.mesh = st.commit()
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Pedra não guarda pegada (footprints.gd pergunta aqui).
	mi.add_to_group("paved_floor")
	mi.set_meta("paved_at", func(at: Vector3) -> bool:
		var ix := roundi((at.x - low.x) / RES)
		var iz := roundi((at.z - low.y) / RES)
		return ix >= 0 and iz >= 0 and ix < w and iz < h and bytes[iz * w + ix] > 127)
	parent.add_child(mi)
	return mi

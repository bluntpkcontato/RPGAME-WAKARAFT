extends RefCounted
## Procedural low-poly creatures. Every model faces -Z and returns the parts the
## enemy script animates: "legs" (Array of [Node3D, phase]), "body", "head",
## "arms" and "materials" (for the hit flash).

const LowPoly = preload("res://scripts/core/low_poly.gd")
const AnimeInk = preload("res://scripts/combat/anime_ink.gd")
const LINE_PX := 4.0
const GolemFinish = preload("res://scripts/enemies/golem_finish.gd")
static var _baked := {}   # malhas prontas do golem: só o primeiro da partida paga a conta


## Deixa prontas as malhas do golem no carregamento (0,2 s que travariam a chegada dele).
static func warm() -> void:
	if _baked.is_empty():
		var spare := Node3D.new()
		_waystone_sentinel(spare)
		spare.free()


static func build(kind: String, root: Node3D) -> Dictionary:
	match kind:
		"goblin":
			return _goblin(root)
		"spider":
			return _spider(root)
		"troll":
			return _troll(root)
		"waystone_sentinel":
			return _waystone_sentinel(root)
		_:
			return _wolf(root)


static func _mats(colors: Dictionary) -> Dictionary:
	var out := {}
	for key: String in colors:
		out[key] = LowPoly.material(colors[key])
	return out


static func _waystone_sentinel(root: Node3D) -> Dictionary:
	# Golem das runas: basalto rachado, placas de bronze, cristais âmbar nas costas,
	# glifos acesos pelo corpo e quatro pedras rúnicas orbitando a cabeça.
	var m := {
		"basalt": GolemFinish.material("stone", "5a645f", "adb3a6", 0.72),
		"edge": GolemFinish.material("stone", "868a76", "c8c8b2", 0.82),
		"joint": GolemFinish.material("stone", "2f3634", "707a74", 0.7),
		"steel": GolemFinish.material("stone", "7b8280", "eef0ea", 0.42, 1.3),
		"bronze": GolemFinish.material("stone", "8d6237", "e8b36a", 0.42, 1.6),
		"moss": GolemFinish.material("moss", "74894c", "92a566", 0.95, 1.5),
		"lichen": GolemFinish.material("moss", "68803c", "97ad5a", 0.95, 2.0),
	}
	var heart := GolemFinish.amber("ffb760", 1.1)
	var crystal := GolemFinish.amber("f2a54e", 0.55)
	crystal.set_meta("tones", [Color("f0b070"), Color("fff2d0")])
	crystal.roughness = 0.2
	var body := LowPoly.group("Body", root, Vector3.UP * 1.16)
	LowPoly.loft(body, m["joint"], [Vector4(-0.18, 0.56, 0.36, 0), Vector4(0.36, 0.62, 0.40, 0), Vector4(0.68, 0.75, 0.43, 0)], 6, PI / 6)
	LowPoly.loft(body, m["basalt"], [Vector4(0.28, 0.50, 0.36, 0), Vector4(0.58, 0.83, 0.53, 0), Vector4(1.0, 0.98, 0.58, 0.03), Vector4(1.25, 0.96, 0.55, 0.04), Vector4(1.43, 0.59, 0.38, 0.03)], 8, PI / 8)
	# Cinto de bronze e placa peitoral em gomos.
	LowPoly.loft(body, m["bronze"], [Vector4(0.30, 0.56, 0.41, 0), Vector4(0.40, 0.60, 0.44, 0)], 8, PI / 8)
	for side: float in [-1.0, 1.0]:
		LowPoly.box(body, m["edge"], Vector3(0.62, 0.42, 0.14), Vector3(side * 0.38, 1.06, -0.5), Vector3(-8, side * 14.0, side * 6.0))
		LowPoly.box(body, m["joint"], Vector3(0.5, 0.05, 0.15), Vector3(side * 0.38, 0.88, -0.52), Vector3(-8, side * 14.0, side * 6.0))
	for j in 8:
		var a := TAU * j / 8.0
		LowPoly.box(body, m["steel"], Vector3(0.05, 0.05, 0.04), Vector3(sin(a) * 0.545, 0.35, -cos(a) * 0.40), Vector3(0, -rad_to_deg(a), 45))
	var seal := LowPoly.group("Core", body, Vector3(0, 0.97, -0.6))
	LowPoly.box(seal, m["bronze"], Vector3(0.50, 0.50, 0.13), Vector3.ZERO, Vector3(0, 0, 45))
	LowPoly.box(seal, m["joint"], Vector3(0.38, 0.38, 0.13), Vector3(0, 0, -0.04), Vector3(0, 0, 45))
	LowPoly.box(seal, heart, Vector3(0.27, 0.27, 0.13), Vector3(0, 0, -0.10), Vector3(0, 0, 45))
	# Círculo de runas em volta do coração.
	for i in 8:
		var a := TAU * i / 8.0
		LowPoly.box(seal, heart, Vector3(0.035, 0.11 if i % 2 == 0 else 0.07, 0.04), Vector3(cos(a) * 0.42, sin(a) * 0.42, -0.07), Vector3(0, 0, rad_to_deg(a) + 90.0))
	# Glifos nas costelas (traço + duas pernas, como runas antigas).
	for side: float in [-1.0, 1.0]:
		var glyph := Vector3(side * 0.86, 0.72, -0.12)
		LowPoly.box(body, heart, Vector3(0.04, 0.36, 0.05), glyph, Vector3(0, side * 70.0, 0))
		LowPoly.box(body, heart, Vector3(0.035, 0.2, 0.05), glyph + Vector3(0, 0.08, side * 0.0) + Vector3(side * 0.01, 0, -0.07), Vector3(32, side * 70.0, 0))
		LowPoly.box(body, heart, Vector3(0.035, 0.16, 0.05), glyph + Vector3(side * 0.01, -0.09, -0.06), Vector3(-30, side * 70.0, 0))
	# Espinha de placas e cristais âmbar rompendo as costas.
	for i in 4:
		LowPoly.box(body, m["edge"], Vector3(0.34 - i * 0.04, 0.12, 0.3), Vector3(0, 1.36 - i * 0.24, 0.5 + i * 0.03), Vector3(-30 - i * 6, 0, 0))
	for c: Array in [[Vector3(-0.32, 1.25, 0.4), Vector3(-0.62, 2.05, 0.95), 0.13], [Vector3(0.05, 1.32, 0.42), Vector3(0.08, 2.25, 1.05), 0.16], [Vector3(0.36, 1.2, 0.38), Vector3(0.7, 1.9, 0.85), 0.12],
			[Vector3(-0.12, 0.9, 0.5), Vector3(-0.25, 1.35, 1.0), 0.08], [Vector3(0.24, 0.84, 0.5), Vector3(0.45, 1.25, 0.95), 0.07]]:
		LowPoly.limb(body, crystal, c[0], c[1], c[2], 0.0, 5)
	var head := LowPoly.group("Head", body, Vector3(0, 1.38, -0.14))
	LowPoly.loft(head, m["edge"], [Vector4(0, 0.27, 0.28, -0.07), Vector4(0.23, 0.40, 0.32, 0), Vector4(0.63, 0.39, 0.37, 0.02), Vector4(0.72, 0.24, 0.31, 0.045)], 6, PI / 6)
	# Sobrancelha pesada que faz sombra nos olhos, e a mandíbula que abre no rugido.
	LowPoly.box(head, m["joint"], Vector3(0.62, 0.16, 0.2), Vector3(0, 0.47, -0.3), Vector3(-18, 0, 0))
	LowPoly.box(head, m["basalt"], Vector3(0.7, 0.1, 0.24), Vector3(0, 0.56, -0.26), Vector3(-26, 0, 0))
	LowPoly.box(head, heart, Vector3(0.05, 0.24, 0.04), Vector3(0, 0.66, -0.31), Vector3(-26, 0, 0))
	LowPoly.box(head, m["joint"], Vector3(0.54, 0.17, 0.08), Vector3(0, 0.37, -0.335))
	for side: float in [-1.0, 1.0]:   # abas do elmo
		LowPoly.box(head, m["basalt"], Vector3(0.1, 0.36, 0.3), Vector3(side * 0.36, 0.42, -0.14), Vector3(0, 0, side * -6.0))
	var jaw := LowPoly.group("Jaw", head, Vector3(0, 0.12, -0.1))
	LowPoly.box(jaw, m["basalt"], Vector3(0.5, 0.18, 0.36), Vector3(0, -0.02, -0.16), Vector3(8, 0, 0))
	for k in 4:
		LowPoly.box(jaw, m["edge"], Vector3(0.085, 0.15, 0.08), Vector3(-0.17 + k * 0.113, 0.11, -0.32), Vector3(0, 0, 0))
		LowPoly.box(jaw, m["joint"], Vector3(0.03, 0.09, 0.03), Vector3(-0.17 + k * 0.113, -0.02, -0.345), Vector3(8, 0, 0))
	for side: float in [-1.0, 1.0]:   # respiro redondo na lateral
		LowPoly.limb(jaw, m["steel"], Vector3(side * 0.24, -0.02, -0.12), Vector3(side * 0.275, -0.02, -0.12), 0.075, 0.075, 8)
		LowPoly.limb(jaw, m["joint"], Vector3(side * 0.24, -0.02, -0.12), Vector3(side * 0.285, -0.02, -0.12), 0.05, 0.05, 8)
	LowPoly.box(head, heart, Vector3(0.36, 0.05, 0.04), Vector3(0, 0.15, -0.36))  # brasa da boca
	var arms: Array = []
	var fists: Array = []
	var fores: Array = []
	var shins: Array = []
	var soles: Array = []
	var legs: Array = []
	for side: float in [-1.0, 1.0]:
		LowPoly.box(head, heart, Vector3(0.17, 0.05, 0.085), Vector3(side * 0.13, 0.37, -0.373), Vector3(0, 0, side * 12.0))
		# Chifres de pedra para trás.
		LowPoly.limb(head, m["edge"], Vector3(side * 0.22, 0.6, -0.05), Vector3(side * 0.42, 0.88, 0.22), 0.09, 0.05, 5)
		LowPoly.limb(head, m["basalt"], Vector3(side * 0.42, 0.88, 0.22), Vector3(side * 0.47, 0.98, 0.52), 0.05, 0.0, 5)
		var arm := LowPoly.group("Arm", body, Vector3(side * 0.94, 1.17, 0.04))
		LowPoly.loft(arm, m["edge"], [Vector4(-0.55, 0.21, 0.25, 0.03), Vector4(-0.12, 0.48, 0.47, 0), Vector4(0.26, 0.51, 0.49, 0.04), Vector4(0.52, 0.34, 0.35, 0.08)], 6, PI / 12)
		# Ombreira: rocha com cravos e musgo por cima.
		LowPoly.loft(arm, m["basalt"], [Vector4(0.2, 0.58, 0.56, 0.04), Vector4(0.5, 0.55, 0.52, 0.06), Vector4(0.72, 0.3, 0.3, 0.1)], 7, PI / 7)
		for k in 3:
			var at := Vector3(side * (0.18 + k * 0.12), 0.62 - k * 0.04, -0.12 + k * 0.16)
			LowPoly.limb(arm, m["steel"], at, at + Vector3(side * 0.24, 0.36 - k * 0.06, 0.06), 0.095, 0.0, 7)
		LowPoly.loft(arm, m["steel"], [Vector4(0.42, 0.578, 0.553, 0.052), Vector4(0.51, 0.568, 0.538, 0.06)], 7, PI / 7)
		for j in 7:
			var a := TAU * j / 7.0
			var rune := LowPoly.group("Rune", arm, Vector3(sin(a) * 0.525, 0.31, 0.045 - cos(a) * 0.505))
			rune.rotation.y = -a
			for bar: Array in ([[-1, 1], [1, 1], [-1, -1], [1, -1]] if j % 2 == 0 else [[-1, 1], [1, 1], [1, -1]]):
				LowPoly.box(rune, m["joint"], Vector3(0.022, 0.095, 0.02), Vector3(bar[0] * 0.031, bar[1] * 0.031, 0), Vector3(0, 0, -45.0 * bar[0] * bar[1]))
		# Musgo assentado no topo da ombreira: domo, tufos na beirada e fios de folha pendendo.
		LowPoly.loft(arm, m["moss"], [Vector4(0.5, 0.52, 0.50, 0.06), Vector4(0.66, 0.42, 0.40, 0.08), Vector4(0.78, 0.2, 0.2, 0.1)], 7, PI / 7)
		for j in 13:
			var a := TAU * j / 13.0 + sin(j * 5.1) * 0.12
			var big := 0.075 + 0.035 * sin(j * 2.7)
			var tuft := Vector3(sin(a) * 0.5, 0.515 + 0.02 * sin(j * 3.3), 0.06 - cos(a) * 0.48)
			LowPoly.box(arm, m["lichen"], Vector3(big * 1.7, big * 0.7, big), tuft, Vector3(sin(j * 1.9) * 16.0, -rad_to_deg(a), sin(j * 4.4) * 14.0))
		for k in 4:
			var a := -0.75 + k * 0.42 + side * 0.25
			var long := 3 + (k * 2 + 1) % 4
			for j in long:
				var size := 0.072 * (1.0 - 0.6 * j / long)
				LowPoly.box(arm, m["lichen"], Vector3(size, size * 1.15, 0.03), Vector3(sin(a) * 0.545 + sin(j * 2.4 + k) * 0.012, 0.49 - j * 0.066, 0.045 - cos(a) * 0.55), Vector3(0, -rad_to_deg(a), 45.0 + sin(j * 1.7) * 12.0))
		LowPoly.limb(arm, m["joint"], Vector3(0, -0.46, 0), Vector3(side * 0.08, -0.72, 0.03), 0.22, 0.25, 6)
		# Cotovelo: daqui para baixo tudo dobra junto ("Hold" devolve a origem do ombro às peças).
		var fore := LowPoly.group("Fore", arm, Vector3(side * 0.08, -0.68, 0.03))
		var hold := LowPoly.group("Hold", fore, -fore.position)
		LowPoly.limb(hold, m["joint"], Vector3(side * 0.08, -0.60, 0.03), Vector3(side * 0.13, -0.84, 0.03), 0.23, 0.26, 6)
		LowPoly.loft(hold, m["basalt"], [Vector4(-1.55, 0.25, 0.33, -0.10), Vector4(-1.34, 0.42, 0.42, -0.06), Vector4(-0.85, 0.38, 0.37, 0.0), Vector4(-0.69, 0.24, 0.29, 0.0)], 6, PI / 9)
		# Lâminas de pedra no antebraço, para fora.
		for k in 2:
			LowPoly.limb(hold, m["steel"], Vector3(side * 0.3, -0.95 - k * 0.22, 0.05), Vector3(side * 0.6, -0.85 - k * 0.24, 0.22), 0.08, 0.0, 4)
		LowPoly.box(hold, m["joint"], Vector3(0.34, 0.34, 0.1), Vector3(side * 0.24, -0.66, 0.16), Vector3(-14, side * 62.0, 0))
		LowPoly.box(hold, m["basalt"], Vector3(0.24, 0.24, 0.13), Vector3(side * 0.24, -0.66, 0.16), Vector3(-14, side * 62.0, 0))
		# Pulseira de runas.
		for k in 6:
			var a := TAU * k / 6.0
			LowPoly.box(hold, heart, Vector3(0.05, 0.1, 0.05), Vector3(sin(a) * 0.43, -1.2, -0.06 - cos(a) * 0.43), Vector3(0, rad_to_deg(a), 0))
		var fist := LowPoly.group("Fist", fore, Vector3(0, -1.5, -0.1) - fore.position)
		LowPoly.box(fist, m["basalt"], Vector3(0.62, 0.42, 0.56), Vector3(0, -0.12, 0), Vector3(0, 0, side * 4.0))
		for k in 4:
			LowPoly.box(fist, m["edge"], Vector3(0.14, 0.16, 0.16), Vector3(-0.22 + k * 0.146, -0.24, -0.27), Vector3(8, 0, 0))
		LowPoly.box(fist, heart, Vector3(0.36, 0.045, 0.05), Vector3(0, -0.02, -0.29))
		arms.append(arm)
		fists.append(fist)
		fores.append(fore)
		var leg := LowPoly.group("Leg", body, Vector3(side * 0.39, 0.0, 0.03))
		LowPoly.limb(leg, m["joint"], Vector3(0, 0.06, 0), Vector3(0, -0.6, 0), 0.25, 0.23, 6)
		# Joelho e tornozelo (sentinel_motion.gd dobra a perna até o pé cravado no chão).
		var shin := LowPoly.group("Shin", leg, Vector3(0, -0.52, 0))
		LowPoly.loft(shin, m["basalt"], [Vector4(-0.50, 0.26, 0.29, -0.03), Vector4(0.01, 0.31, 0.29, -0.02), Vector4(0.15, 0.23, 0.25, 0.03)], 6, PI / 6)
		LowPoly.box(shin, m["basalt"], Vector3(0.36, 0.3, 0.16), Vector3(side * 0.04, 0.02, -0.26), Vector3(-12, 0, 0))  # joelheira
		LowPoly.box(shin, heart, Vector3(0.04, 0.24, 0.04), Vector3(side * 0.04, -0.28, -0.31), Vector3(-2, 0, 0))
		var sole := LowPoly.group("Sole", shin, Vector3(0, -0.48, 0))
		LowPoly.loft(sole, m["basalt"], [Vector4(-0.15, 0.33, 0.45, -0.15), Vector4(0.01, 0.35, 0.46, -0.16), Vector4(0.17, 0.27, 0.31, -0.05)], 6, PI / 6)
		for k in 3:
			LowPoly.box(sole, m["basalt"], Vector3(0.15, 0.12, 0.2), Vector3(side * 0.04 + (k - 1) * 0.17, -0.1, -0.62), Vector3(10, 0, 0))
		shins.append(shin)
		soles.append(sole)
		legs.append([leg, PI if side > 0 else 0.0])
	# Pedras rúnicas que flutuam em volta (giram mais rápido na fúria).
	var orbit := LowPoly.group("Orbit", body, Vector3(0, 1.55, 0.05))
	for i in 4:
		var a := TAU * i / 4.0
		var stone := LowPoly.group("RuneStone", orbit, Vector3(cos(a) * 1.3, sin(a * 2.0) * 0.12, sin(a) * 1.3))
		stone.rotation.y = -a
		LowPoly.box(stone, m["basalt"], Vector3(0.22, 0.34, 0.12), Vector3.ZERO, Vector3(0, 0, 8))
		LowPoly.box(stone, heart, Vector3(0.04, 0.22, 0.13), Vector3.ZERO, Vector3(0, 0, 8))
		LowPoly.box(stone, heart, Vector3(0.12, 0.035, 0.13), Vector3(0.02, 0.05, 0), Vector3(0, 0, 38))
	# Junta as peças de cada parte animada por material: o golem detalhado custa
	# quase as mesmas chamadas de desenho que o antigo.
	var parts: Array = [body, seal, head, jaw, orbit]
	parts.append_array(arms)
	parts.append_array(fists)
	parts.append_array(fores)
	parts.append_array(shins)
	parts.append_array(soles)
	for entry: Array in legs:
		parts.append(entry[0])
	for stone: Node in orbit.get_children():
		parts.append(stone)
	for i in parts.size():
		_bake_part(parts[i], parts, "golem%d" % i)
		_ink_part(parts[i], parts, "golem%d" % i)
	GolemFinish.hearth(seal)
	return {"body": body, "head": head, "jaw": jaw, "arms": arms, "fists": fists, "fores": fores, "shins": shins, "soles": soles, "legs": legs, "orbit": orbit, "core": seal,
		"materials": m.values(), "heart": heart, "crystal": crystal, "runes": true, "bar": 3.7}


## Une os MeshInstance3D de uma parte (sem descer em outras partes animadas)
## em uma malha por material.
static func _bake_part(part: Node3D, groups: Array, key := "") -> void:
	var by_mat := {}
	var trash: Array[Node] = []
	_gather(part, part, Transform3D.IDENTITY, groups, by_mat, trash)
	for node: Node in trash:
		node.get_parent().remove_child(node)
		node.queue_free()
	var nth := 0
	for mat: Material in by_mat:
		nth += 1
		var name := "%s/%d" % [key, nth]
		if not key.is_empty() and _baked.has(name):
			_piece(part, _baked[name][0], _baked[name][1], mat)
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Origem no centro da peça: ao desmoronar ela gira e assenta pelo próprio meio.
		var box := AABB()
		for i in (by_mat[mat] as Array).size():
			var pair: Array = by_mat[mat][i]
			var bounds: AABB = pair[1] * (pair[0] as Mesh).get_aabb()
			box = bounds if i == 0 else box.merge(bounds)
		var center := box.get_center()
		var mesh: ArrayMesh
		if mat.has_meta("tones"):
			var moved: Array = []
			for pair: Array in by_mat[mat]:
				moved.append([pair[0], Transform3D(Basis.IDENTITY, -center) * (pair[1] as Transform3D)])
			mesh = GolemFinish.chamfer(moved, mat.get_meta("tones"), not (mat as StandardMaterial3D).emission_enabled)
		else:
			for pair: Array in by_mat[mat]:
				st.append_from(pair[0], 0, Transform3D(Basis.IDENTITY, -center) * (pair[1] as Transform3D))
			mesh = st.commit()
		if not key.is_empty():
			_baked[name] = [mesh, center]
		_piece(part, mesh, center, mat)


static func _piece(part: Node3D, mesh: Mesh, center: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.position = center
	mi.mesh = mesh
	mi.material_override = mat
	part.add_child(mi)


## Contorno preto dos outros monstros para peças de quina viva: um casco só para a linha,
## com as normais somadas em cada canto (senão a linha abriria nas quinas das caixas).
static func _ink_part(part: Node3D, groups: Array, key := "") -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	for child: Node in part.get_children():
		if not child is MeshInstance3D or child in groups:
			continue
		var mi := child as MeshInstance3D
		var paint := mi.material_override as BaseMaterial3D
		if paint != null:   # o mesmo material continua servindo ao clarão e às runas
			paint.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
			paint.stencil_flags = BaseMaterial3D.STENCIL_FLAG_WRITE
			paint.stencil_reference = AnimeInk.MOB
		if _baked.has(key + "/hull"):
			continue
		var faces := mi.mesh.get_faces()
		var sum := {}
		for i in range(0, faces.size(), 3):
			var flat := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).normalized()
			for k in 3:
				var spot := faces[i + k].snapped(Vector3.ONE * 0.002)
				var seen: Dictionary = sum.get_or_add(spot, {})
				seen[flat.snapped(Vector3.ONE * 0.05)] = flat   # cada lado conta uma vez
		for point: Vector3 in faces:
			var total := Vector3.ZERO
			for flat: Vector3 in (sum[point.snapped(Vector3.ONE * 0.002)] as Dictionary).values():
				total += flat
			points.append(mi.transform * point)
			normals.append((mi.transform.basis * total).normalized() if total.length() > 0.01 else Vector3.UP)
	if points.is_empty() and not _baked.has(key + "/hull"):
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	var hull: ArrayMesh = _baked.get(key + "/hull")
	if hull == null:
		hull = ArrayMesh.new()
		hull.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if not key.is_empty():
			_baked[key + "/hull"] = hull
	var line := MeshInstance3D.new()
	line.name = "InkHull"
	line.set_meta("ink_hull", true)
	line.mesh = hull
	line.material_override = AnimeInk.line(AnimeInk.MOB, LINE_PX)
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.add_child(line)


static func _gather(node: Node, part: Node3D, frame: Transform3D, groups: Array, by_mat: Dictionary, trash: Array[Node]) -> void:
	for child: Node in node.get_children():
		if child in groups:
			continue
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if not by_mat.has(mi.material_override):
				by_mat[mi.material_override] = []
			(by_mat[mi.material_override] as Array).append([mi.mesh, frame * mi.transform])
			if node == part:
				trash.append(child)
		elif child is Node3D:
			_gather(child, part, frame * (child as Node3D).transform, groups, by_mat, trash)
			if node == part:
				trash.append(child)


static func _eyes(parent: Node3D, color: Color, points: Array, size: float) -> void:
	var mat := LowPoly.material(color, 0.0, 4.0)
	for p: Vector3 in points:
		LowPoly.box(parent, mat, Vector3.ONE * size, p)


static func _wolf(root: Node3D) -> Dictionary:
	var m := _mats({"fur": "#5d6169", "dark": "#383b41", "belly": "#8c9096", "nose": "#1b1b1e", "fang": "#e9e3d3"})
	var body := LowPoly.group("Body", root, Vector3(0, 0.6, 0))
	LowPoly.box(body, m["fur"], Vector3(0.44, 0.42, 0.92), Vector3(0, 0.05, 0.05))
	LowPoly.box(body, m["dark"], Vector3(0.5, 0.48, 0.4), Vector3(0, 0.12, -0.3), Vector3(-8, 0, 0))
	LowPoly.box(body, m["belly"], Vector3(0.34, 0.12, 0.7), Vector3(0, -0.15, 0.05))
	# Spiky mane along the back.
	for i in 5:
		LowPoly.box(body, m["dark"], Vector3(0.1, 0.16, 0.12), Vector3(0, 0.31 - i * 0.015, -0.3 + i * 0.16), Vector3(-25, 0, 0))
	var head := LowPoly.group("Head", body, Vector3(0, 0.28, -0.55))
	LowPoly.box(head, m["fur"], Vector3(0.34, 0.3, 0.34), Vector3(0, 0, 0))
	LowPoly.box(head, m["belly"], Vector3(0.2, 0.16, 0.3), Vector3(0, -0.06, -0.27))
	LowPoly.box(head, m["nose"], Vector3(0.08, 0.06, 0.06), Vector3(0, -0.0, -0.43))
	for side: float in [-1.0, 1.0]:
		LowPoly.limb(head, m["dark"], Vector3(side * 0.1, 0.13, 0.05), Vector3(side * 0.13, 0.33, 0.1), 0.06, 0.01, 4)
		LowPoly.box(head, m["fang"], Vector3(0.025, 0.06, 0.025), Vector3(side * 0.06, -0.16, -0.36))
	_eyes(head, Color(1.0, 0.82, 0.2), [Vector3(-0.09, 0.05, -0.17), Vector3(0.09, 0.05, -0.17)], 0.05)
	LowPoly.limb(body, m["fur"], Vector3(0, 0.15, 0.48), Vector3(0, -0.05, 0.95), 0.08, 0.03, 5)
	var legs: Array = []
	var spots := [Vector3(-0.15, -0.05, -0.3), Vector3(0.15, -0.05, -0.3), Vector3(-0.15, -0.05, 0.38), Vector3(0.15, -0.05, 0.38)]
	var phases := [0.0, PI, PI, 0.0]
	for i in 4:
		var leg := LowPoly.group("Leg%d" % i, body, spots[i])
		LowPoly.limb(leg, m["fur"], Vector3.ZERO, Vector3(0, -0.52, 0.02), 0.075, 0.05, 5)
		LowPoly.box(leg, m["dark"], Vector3(0.1, 0.06, 0.14), Vector3(0, -0.53, -0.03))
		legs.append([leg, phases[i]])
	return {"legs": legs, "body": body, "head": head, "arms": [], "materials": m.values(), "bar": 1.45}


static func _goblin(root: Node3D) -> Dictionary:
	var m := _mats({"skin": "#6f9140", "vest": "#5b3b2a", "cloth": "#8a6d3b", "dark": "#2c2621", "club": "#6b4a2b", "metal": "#7d8a90"})
	var body := LowPoly.group("Body", root, Vector3(0, 0.42, 0))
	LowPoly.loft(body, m["vest"], [
		Vector4(0.0, 0.2, 0.16, 0.02), Vector4(0.22, 0.22, 0.18, 0.0), Vector4(0.42, 0.2, 0.15, -0.03), Vector4(0.5, 0.1, 0.09, -0.04),
	], 7)
	LowPoly.loft(body, m["cloth"], [Vector4(-0.08, 0.23, 0.19, 0.02), Vector4(0.06, 0.21, 0.18, 0.02)], 7)
	var head := LowPoly.group("Head", body, Vector3(0, 0.5, -0.06))
	LowPoly.loft(head, m["skin"], [
		Vector4(0.0, 0.12, 0.13, -0.02), Vector4(0.12, 0.2, 0.19, -0.02), Vector4(0.28, 0.17, 0.17, 0.0), Vector4(0.36, 0.06, 0.07, 0.02),
	], 8)
	LowPoly.limb(head, m["skin"], Vector3(0, 0.14, -0.16), Vector3(0, 0.08, -0.3), 0.05, 0.02, 4)
	for side: float in [-1.0, 1.0]:
		var ear := LowPoly.limb(head, m["skin"], Vector3(side * 0.17, 0.17, 0.0), Vector3(side * 0.5, 0.26, 0.08), 0.06, 0.01, 4)
		ear.scale = Vector3(1, 1, 0.4)
	_eyes(head, Color(1.0, 0.9, 0.25), [Vector3(-0.08, 0.17, -0.17), Vector3(0.08, 0.17, -0.17)], 0.045)
	var arms: Array = []
	for side: float in [-1.0, 1.0]:
		var arm := LowPoly.group("Arm", body, Vector3(side * 0.24, 0.4, 0))
		LowPoly.limb(arm, m["skin"], Vector3.ZERO, Vector3(side * 0.04, -0.38, -0.04), 0.055, 0.045, 5)
		arms.append(arm)
	var club := LowPoly.group("Club", arms[1], Vector3(0.04, -0.4, -0.06))
	club.rotation_degrees.x = 70.0
	LowPoly.limb(club, m["club"], Vector3(0, -0.05, 0), Vector3(0, 0.55, 0), 0.035, 0.09, 6)
	for i in 3:
		LowPoly.box(club, m["metal"], Vector3(0.04, 0.04, 0.04), Vector3(sin(i * 2.1) * 0.09, 0.4 + i * 0.05, cos(i * 2.1) * 0.09))
	var legs: Array = []
	for side: float in [-1.0, 1.0]:
		var leg := LowPoly.group("Leg", body, Vector3(side * 0.1, 0.0, 0))
		LowPoly.limb(leg, m["skin"], Vector3.ZERO, Vector3(0, -0.4, 0), 0.06, 0.05, 5)
		LowPoly.box(leg, m["dark"], Vector3(0.11, 0.06, 0.18), Vector3(0, -0.41, -0.04))
		legs.append([leg, 0.0 if side < 0 else PI])
	return {"legs": legs, "body": body, "head": head, "arms": arms, "materials": m.values(), "bar": 1.55}


static func _spider(root: Node3D) -> Dictionary:
	var m := _mats({"shell": "#25202d", "dark": "#15121a", "joint": "#3e334a", "belly": "#2e3d28"})
	var venom := LowPoly.material(Color("#54f06c"), 0.0, 2.8)
	var glow := LowPoly.material(Color("#8c44ff"), 0.0, 2.2)
	var body := LowPoly.group("Body", root, Vector3(0, 0.58, 0))
	# Abdômen alongado com cristas de quitina e bolsas de veneno luminosas
	var abdomen := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.46
	sphere.height = 0.92
	sphere.radial_segments = 10
	sphere.rings = 6
	abdomen.mesh = sphere
	abdomen.material_override = m["shell"]
	abdomen.position = Vector3(0, 0.14, 0.50)
	abdomen.scale = Vector3(1.06, 0.84, 1.38)
	body.add_child(abdomen)
	# Placas dorsais e sacos venenosos
	for i in 3:
		LowPoly.box(body, m["dark"], Vector3(0.48 - i * 0.09, 0.06, 0.14), Vector3(0, 0.48 - i * 0.05, 0.30 + i * 0.22), Vector3(-16 - i * 10, 0, 0))
		LowPoly.box(body, venom if i != 1 else glow, Vector3(0.28 - i * 0.06, 0.04, 0.08), Vector3(0, 0.52 - i * 0.05, 0.30 + i * 0.22), Vector3(-16 - i * 10, 0, 0))
	for side: float in [-1.0, 1.0]:
		var sac := MeshInstance3D.new()
		var sac_m := SphereMesh.new()
		sac_m.radius = 0.13
		sac_m.height = 0.26
		sac.mesh = sac_m
		sac.material_override = venom
		sac.position = Vector3(side * 0.34, 0.14, 0.58)
		body.add_child(sac)
	# Cefalotórax (cabeça) com 6 olhos vermelhos, pedipalpos e quelíceras venenosas
	var head := LowPoly.group("Head", body, Vector3(0, -0.02, -0.18))
	var thorax := MeshInstance3D.new()
	var thorax_mesh := SphereMesh.new()
	thorax_mesh.radius = 0.30
	thorax_mesh.height = 0.54
	thorax_mesh.radial_segments = 10
	thorax_mesh.rings = 5
	thorax.mesh = thorax_mesh
	thorax.material_override = m["dark"]
	thorax.scale = Vector3(1.08, 0.88, 1.12)
	head.add_child(thorax)
	_eyes(head, Color(1.0, 0.18, 0.16), [
		Vector3(-0.07, 0.10, -0.28), Vector3(0.07, 0.10, -0.28),
	], 0.055)
	_eyes(head, Color(1.0, 0.35, 0.2), [
		Vector3(-0.15, 0.08, -0.23), Vector3(0.15, 0.08, -0.23),
		Vector3(-0.19, 0.03, -0.17), Vector3(0.19, 0.03, -0.17),
	], 0.036)
	for side: float in [-1.0, 1.0]:
		# Quelíceras curvas com ponta brilhante de veneno
		LowPoly.limb(head, m["joint"], Vector3(side * 0.09, -0.06, -0.26), Vector3(side * 0.06, -0.24, -0.40), 0.055, 0.028, 5)
		LowPoly.limb(head, venom, Vector3(side * 0.06, -0.24, -0.40), Vector3(side * 0.03, -0.34, -0.36), 0.026, 0.008, 4)
		# Pedipalpos laterais
		LowPoly.limb(head, m["shell"], Vector3(side * 0.22, -0.04, -0.20), Vector3(side * 0.32, -0.14, -0.38), 0.035, 0.018, 4)
	# 8 patas articuladas em 3 segmentos (coxa -> joelho alto -> garra pontuda)
	var legs: Array = []
	for i in 4:
		for side: float in [-1.0, 1.0]:
			var z := -0.26 + i * 0.18
			var leg := LowPoly.group("Leg", body, Vector3(side * 0.20, 0.0, z))
			var knee := Vector3(side * 0.56, 0.44, (z - 0.04) * 0.55)
			var mid := Vector3(side * 0.92, 0.06, (z - 0.04) * 1.15)
			var foot := Vector3(side * 1.06, -0.58, (z - 0.04) * 1.85)
			LowPoly.limb(leg, m["shell"], Vector3.ZERO, knee, 0.062, 0.046, 5)
			LowPoly.limb(leg, m["joint"], knee, mid, 0.046, 0.032, 5)
			LowPoly.limb(leg, m["dark"], mid, foot, 0.032, 0.010, 5)
			LowPoly.box(leg, venom, Vector3(0.05, 0.05, 0.05), knee)
			legs.append([leg, (i % 2) * PI + (PI if side > 0 else 0.0)])
	var mats: Array = m.values()
	return {"legs": legs, "body": body, "head": head, "arms": [], "materials": mats, "bar": 1.48, "spider": true}


static func _troll(root: Node3D) -> Dictionary:
	var m := _mats({"skin": "#6b7d86", "dark": "#47555c", "cloth": "#5a4332", "nail": "#d8cdb4", "hair": "#2e3233"})
	var crystal := LowPoly.material(Color(0.72, 0.35, 1.0), 0.0, 3.0)
	var body := LowPoly.group("Body", root, Vector3(0, 1.05, 0))
	LowPoly.loft(body, m["skin"], [
		Vector4(-0.05, 0.55, 0.42, 0.05), Vector4(0.35, 0.68, 0.5, 0.0),
		Vector4(0.85, 0.85, 0.55, -0.12), Vector4(1.2, 0.7, 0.45, -0.25), Vector4(1.32, 0.35, 0.3, -0.3),
	], 9)
	LowPoly.loft(body, m["cloth"], [Vector4(-0.25, 0.6, 0.46, 0.05), Vector4(0.12, 0.62, 0.48, 0.05)], 9)
	# Rift crystals growing out of the back.
	var shards := [Vector3(0.0, 1.15, 0.25), Vector3(-0.35, 1.0, 0.3), Vector3(0.38, 0.95, 0.28), Vector3(0.12, 0.75, 0.42)]
	for i in shards.size():
		var tip: Vector3 = shards[i] + Vector3(0, 0.45 - i * 0.07, 0.25)
		LowPoly.limb(body, crystal, shards[i], tip, 0.13 - i * 0.015, 0.0, 4)
	var head := LowPoly.group("Head", body, Vector3(0, 1.3, -0.45))
	LowPoly.loft(head, m["skin"], [
		Vector4(-0.1, 0.2, 0.22, -0.05), Vector4(0.12, 0.28, 0.26, -0.02), Vector4(0.32, 0.22, 0.2, 0.02), Vector4(0.4, 0.08, 0.08, 0.04),
	], 8)
	LowPoly.box(head, m["dark"], Vector3(0.46, 0.1, 0.14), Vector3(0, 0.22, -0.2), Vector3(-15, 0, 0))
	LowPoly.limb(head, m["skin"], Vector3(0, 0.12, -0.22), Vector3(0, 0.0, -0.38), 0.09, 0.04, 5)
	for side: float in [-1.0, 1.0]:
		LowPoly.limb(head, m["nail"], Vector3(side * 0.12, -0.05, -0.2), Vector3(side * 0.16, 0.12, -0.3), 0.04, 0.008, 4)
	_eyes(head, Color(0.85, 0.5, 1.0), [Vector3(-0.1, 0.16, -0.27), Vector3(0.1, 0.16, -0.27)], 0.07)
	var arms: Array = []
	for side: float in [-1.0, 1.0]:
		var arm := LowPoly.group("Arm", body, Vector3(side * 0.78, 1.05, -0.15))
		LowPoly.limb(arm, m["skin"], Vector3.ZERO, Vector3(side * 0.15, -0.75, -0.1), 0.22, 0.17, 7)
		LowPoly.limb(arm, m["skin"], Vector3(side * 0.15, -0.75, -0.1), Vector3(side * 0.2, -1.45, -0.25), 0.18, 0.2, 7)
		LowPoly.box(arm, m["dark"], Vector3(0.42, 0.36, 0.42), Vector3(side * 0.2, -1.6, -0.28))
		arms.append(arm)
	var legs: Array = []
	for side: float in [-1.0, 1.0]:
		var leg := LowPoly.group("Leg", body, Vector3(side * 0.35, -0.05, 0.05))
		LowPoly.limb(leg, m["skin"], Vector3.ZERO, Vector3(side * 0.05, -0.95, 0), 0.24, 0.2, 7)
		LowPoly.box(leg, m["dark"], Vector3(0.42, 0.18, 0.55), Vector3(side * 0.05, -0.98, -0.1))
		legs.append([leg, 0.0 if side < 0 else PI])
	return {"legs": legs, "body": body, "head": head, "arms": arms, "materials": m.values(), "bar": 3.6}

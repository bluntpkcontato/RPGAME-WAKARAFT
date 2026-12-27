extends RefCounted
## Lona de barraca com caimento: cumeeira que cede, panos que afundam entre as varas, barra
## ondulada, frente aberta em duas abas presas e fundo fechado. Frente em +Z.

const Craft = preload("res://scripts/world/village_craft.gd")


## Ponto do pano. `u` vai da cumeeira (0) à barra (1); `v`, do fundo (0) à frente (1).
static func _at(side: float, u: float, v: float, w: float, h: float, d: float, lift := 0.0) -> Vector3:
	var hollow := sin(PI * u) * (0.35 + 0.65 * absf(sin(TAU * v))) * 0.13
	var x := side * (w * 0.5 * u - hollow * h * 0.55 + u * u * 0.12)
	var y := h * (1.0 - u) - hollow * w * 0.3 - sin(PI * v) * 0.09 * (1.0 - u) + 0.03 + 0.05 * absf(sin(v * PI * 4.0)) * u
	var out := Vector3(side * h, w * 0.5, 0).normalized()
	return Vector3(x, y, (v - 0.5) * d) + out * lift


static func _sheet(root: Node3D, mat: Material, side: float, w: float, h: float, d: float, from: float, to: float, lift: float, wavy := 0.0) -> void:
	var rows: Array = []
	for i in 9:
		var row: Array = []
		for k in 17:
			var v := k / 16.0
			var end := to + sin(v * 11.0 + side) * wavy
			var u := lerpf(from, end, i / 8.0)
			# A camada de neve afina até encostar no pano nas bordas.
			var body := lift if wavy == 0.0 else lift * sqrt(maxf(sin(PI * clampf(i / 8.0 * 0.5 + 0.5, 0.0, 1.0)), 0.0))
			row.append(_at(side, u, lerpf(0.02, 0.98, v) if wavy > 0.0 else v, w, h, d, body))
		if side < 0.0:
			row.reverse()
		rows.append(row)
	Craft.cloth(root, mat, rows)


static func canvas(root: Node3D, w: float, h: float, d: float, main: Material, band: Material, inside: Material, wood: Material, snow: Material = null) -> void:
	for side: float in [-1.0, 1.0]:
		_sheet(root, main, side, w, h, d, 0.0, 1.0, 0.0)
		_sheet(root, band, side, w, h, d, 0.66, 0.82, 0.015)
		if snow != null:
			_sheet(root, snow, side, w, h, d, 0.0, 0.42, 0.11, 0.06)
		# Costuras de reforço, seguindo o caimento do pano.
		for v: float in [0.02, 0.5, 0.98]:
			var seam: Array = []
			for i in 9:
				seam.append(_at(side, i / 8.0, v, w, h, d, 0.015))
			Craft.tube(root, band, seam, 0.022, 5)
		# Aba da frente, puxada para o lado e franzida.
		var rows: Array = []
		for i in 8:
			var t := i / 7.0
			var outer := _at(side, t, 1.0, w, h, d)
			var inner := Vector3(side * w * 0.27 * sin(t * PI * 0.62), h * (1.0 - t) + 0.03, d * 0.5)
			var row: Array = []
			for k in 7:
				var f := k / 6.0
				row.append(inner.lerp(outer, f) + Vector3(0, 0, sin(f * PI * 3.0) * 0.05 * t))
			if side < 0.0:
				row.reverse()
			rows.append(row)
		Craft.cloth(root, main, rows)
		# Cordas e estacas.
		for v: float in [0.08, 0.92]:
			var hem := _at(side, 0.8, v, w, h, d)
			var stake := Vector3(side * (w * 0.5 + 0.62), 0.0, (v - 0.5) * d * 1.12)
			Craft.tube(root, Craft.mat("cloth", "#cdb98c"), [hem, stake + Vector3(0, 0.16, 0)], 0.014, 4)
			Craft.tube(root, wood, [stake + Vector3(-side * 0.05, -0.12, 0), stake + Vector3(side * 0.05, 0.26, 0)], [0.022, 0.035], 5)
	# Fundo fechado e o chão escuro de dentro.
	var back := PackedVector2Array([Vector2(-w * 0.5, 0.0), Vector2(w * 0.5, 0.0), Vector2(0.0, h - 0.02)])
	Craft.slab(root, inside, back, 0.05, Vector3(0, 0, -d * 0.49))
	Craft.block(root, inside, Vector3(w * 0.86, 0.05, d * 0.92), Vector3(0, 0.03, 0), Vector3.ZERO, 0.02)

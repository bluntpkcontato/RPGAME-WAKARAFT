extends RefCounted
## Azhar de fora: a parte nova do deserto, em volta da antiga. Usa sorteio próprio para que nada do
## que já existia mude de lugar. `w` é o desert_lands, que empresta palmeira, mesa, cacto e obelisco.
const Map = preload("res://scripts/world/desert_map.gd")
const Art = preload("res://scripts/world/desert_mesh.gd")
const Goods = preload("res://scripts/world/desert_goods.gd")
const Homes = preload("res://scripts/world/desert_homes.gd")
const PLANK := ["8a5a34", "9c6a3e", "7a4c2c"]
const GLASS := ["7fe0d2", "58b8c4", "b08fe0", "d8fff4"]
var w: Node3D


func _init(owner: Node3D) -> void:
	w = owner


## Dentro do deserto antigo?
static func old(p: Vector2) -> bool:
	return absf(p.x) <= 109. and absf(p.y) <= 97.


static func roomy(p: Vector2, gap: float, road := .12) -> bool:
	if Map.pool_distance(p) < 1.6 or Map._road(p) > road:
		return false
	for site: Array in Map.FLATS:
		if p.distance_to(site[0]) < float(site[1]) + gap:
			return false
	return true


## Pedras, moitas, cactos e flores de um pedaço de 24 m; e a serra que fecha o mapa.
func dress(land: Node3D, x: int, z: int) -> void:
	var rng: RandomNumberGenerator = w.rng
	rng.seed = 911007 + x * 977 + z * 31
	for i in 58:
		var flat := Vector2(x + rng.randf() * 24., z + rng.randf() * 24.)
		if old(flat):
			continue
		var p: Vector3 = w._pos(flat.x, flat.y)
		var edge := maxf(absf(flat.x) - Map.PLAY.x, absf(flat.y) - Map.PLAY.y)
		if edge > 1.:
			if i < 7:
				var r := rng.randf_range(3.5, 7.5)
				var h := rng.randf_range(5., 14.) * (.45 if flat.y > Map.PLAY.y else 1.)
				w._mesa(land, w._pos(flat.x + signf(flat.x) * r * float(absf(flat.x) > Map.PLAY.x), flat.y + signf(flat.y) * r * float(absf(flat.y) > Map.PLAY.y)), r, h, false)
			continue
		if not roomy(flat, 1., .3):
			continue
		if i < 2:
			w._cactus(p, rng.randf_range(.6, 1.3))
		elif i < 13:
			w._tuft(p, rng.randf_range(.16, .5), "c69036" if i % 3 else "928437")
		elif i == 13:
			w._wildflower(p, 1.1, ["f0589a", "ffb52e", "f4f1e6", "e2574c"][posmod(x / 24 + z / 24, 4)], [7, 1., .4, 2, "#ffd86a"])
		else:
			var s := rng.randf_range(.04, .32)
			w.art.taper(p - Vector3.UP * s * .42, Vector2(s * 1.35, s), Vector2(s * .78, s * .57), s * .91, ["b86339", "ecaa59", "f5bb70", "de8847"][i % 4], 5, s * 9)


## Mesas soltas pelo meio das dunas novas: marcos para se guiar e abrigo da tempestade.
func rocks(land: Node3D) -> void:
	var rng: RandomNumberGenerator = w.rng
	rng.seed = 920411
	var put: Array[Vector3] = []
	for i in 900:
		if put.size() >= 34:
			return
		var p := Vector2(rng.randf_range(-Map.PLAY.x, Map.PLAY.x), rng.randf_range(-Map.PLAY.y, Map.PLAY.y))
		var r := rng.randf_range(3., 6.5)
		if old(p) or not roomy(p, r + 7., .0) or p.distance_to(Map.ZAHRA) < 52.:
			continue
		var free := true
		for k in 8:
			free = free and Map._road(p + Vector2.from_angle(k * PI / 4) * (r + 3.)) < .05
		for other in put:
			free = free and Vector2(other.x, other.y).distance_to(p) > other.z + r + 12.
		if not free:
			continue
		put.append(Vector3(p.x, p.y, r))
		w._mesa(land, w._pos(p.x, p.y), r, rng.randf_range(4., 9.5))


# --- Tamar: a aldeia das tamareiras ------------------------------------------------------
func tamar(land: Node3D) -> void:
	var c := Map.TAMAR
	var homes := Homes.new(land, w.art)
	homes.domed(w._pos(c.x - 11, c.y - 8), 7., 4.3, "rosa")
	homes.storeyed(w._pos(c.x - 1, c.y - 13), 7.4, 5.4, "cal")
	homes.breezy(w._pos(c.x + 9, c.y - 11), 6., 4., "barro")
	homes.breezy(w._pos(c.x - 14, c.y + 4), 5.6, 3.9, "mel", 1)
	homes.domed(w._pos(c.x - 8, c.y + 14), 5.6, 3.8, "areia", 1)
	var a: Art = w.art
	var mid: Vector3 = w._pos(c.x, c.y)
	for i in 14:      # poço de pedra, com cobertura e balde
		var t := TAU * i / 14.
		a.box(mid + Vector3(cos(t) * 1.15, .42, sin(t) * 1.15), Vector3(.52, .84, .34), ["c98a58", "e0a870", "b87848"][i % 3], PI / 2 - t)
		a.box(mid + Vector3(cos(t) * 1.15, .88, sin(t) * 1.15), Vector3(.56, .12, .42), "fbe6bd", PI / 2 - t)
	a.taper(mid + Vector3.UP * .3, Vector2.ONE * 1.0, Vector2.ONE * 1.0, .04, "1c6f86", 14)
	for s: float in [-1, 1]:
		a.rod(mid + Vector3(s * 1.2, 0, 0), mid + Vector3(s * 1.2, 2.5, 0), .10, .085, "7a4526")
	a.rod(mid + Vector3(-1.3, 2.3, 0), mid + Vector3(1.3, 2.3, 0), .08, .08, "5a321e")
	a.rod(mid + Vector3(.1, 2.3, 0), mid + Vector3(.1, 1.25, 0), .02, .02, "e3c99a", 4)
	a.taper(mid + Vector3(.1, .95, 0), Vector2.ONE * .15, Vector2.ONE * .20, .32, "8a5a34", 8)
	a.taper(mid + Vector3.UP * 2.45, Vector2(1.9, 1.3), Vector2(.2, .1), .75, "c8452f", 4, PI / 4)
	Art.solid(land, mid + Vector3.UP * .5, Vector3(2.4, 1.2, 2.4))
	for p: Vector2 in [Vector2(3, 11), Vector2(8, 15), Vector2(1, 17), Vector2(-1, 9.4), Vector2(-3, -7), Vector2(-17, -2), Vector2(14.5, -7)]:
		w._palm(land, w._pos(c.x + p.x, c.y + p.y), w.rng.randf_range(4.2, 6.6))
	for i in 9:      # horta: canteiros com melancia, irrigados por uma valeta
		var at: Vector3 = w._pos(c.x + 6.4 + (i % 3) * 1.7, c.y + 3.6 + (i / 3) * 1.5)
		a.box(at + Vector3.UP * .05, Vector3(1.4, .18, 1.1), "7a4a2e")
		for k in 3:
			var o := at + Vector3((k - 1) * .42, .16, .2 * sin(i + k))
			Goods.sprig(a, o, Vector3(cos(i + k), .5, sin(i * 2. + k)), .38)
			Goods.sprig(a, o, Vector3(-cos(i + k), .6, sin(i + k)), .34)
		if i % 2 == 0:
			Goods.melon(a, at + Vector3(.12, .30, .05), .21)
	a.box(w._pos(c.x + 8.1, c.y + 2.55) + Vector3.UP * .02, Vector3(5.2, .08, .34), "2f9fb4")
	for i in 3:
		var line: Vector3 = w._pos(c.x - 5. + i * .9, c.y + 3.4)
		Goods.jug(a, line, .5 + .12 * i, ["b8603a", "1f7fa6", "d9a671"][i], ["fbe6bd"])
	Art.solid(land, w._pos(c.x - 4.1, c.y + 3.4, .3), Vector3(2.4, .8, .6))


# --- Cemitério de Navios ----------------------------------------------------------------
func ships(land: Node3D) -> void:
	var c := Map.SHIPS
	_wreck(land, w._pos(c.x - 3, c.y - 6), 17., .35, .20, true)
	_wreck(land, w._pos(c.x + 9, c.y + 7), 11., 2.2, -.30, false)
	var a: Art = w.art
	for i in 7:      # carga derramada
		var p: Vector3 = w._pos(c.x - 8. + i * 2.1, c.y + 3.2 + 1.8 * sin(i * 2.1))
		if i % 2:
			a.rod(p - Vector3.UP * .1, p + Vector3.UP * .85, .34, .34, "9c6a3e", 9)
			for y: float in [.15, .62]:
				a.rod(p + Vector3.UP * y, p + Vector3.UP * (y + .08), .37, .37, "4a4048", 9)
			Art.solid(land, p + Vector3.UP * .4, Vector3(.7, .9, .7))
		else:
			a.box(p + Vector3.UP * .32, Vector3(.9, .8, .8), PLANK[i % 3], i * .7, .12)
			Art.solid(land, p + Vector3.UP * .32, Vector3(.95, .8, .85), i * .7)
	# âncora
	var o: Vector3 = w._pos(c.x + 1.5, c.y + 11.)
	a.rod(o + Vector3(0, -.2, 0), o + Vector3(.7, 2.5, 0), .13, .11, "4d5560", 6)
	a.rod(o + Vector3(.1, 2.05, 0), o + Vector3(1.1, 1.75, 0), .08, .08, "7a4526", 6)
	for s: float in [-1, 1]:
		for k in 4:
			var u := s * k * .32
			var v := s * (k + 1) * .32
			a.rod(o + Vector3(sin(u) * 1.3, 1.0 - cos(u) * 1.05, 0), o + Vector3(sin(v) * 1.3, 1.0 - cos(v) * 1.05, 0), .13, .11, "4d5560", 6)
	Art.solid(land, o + Vector3(.2, .8, 0), Vector3(1.9, 2., .5))


func _wreck(land: Node3D, at: Vector3, long: float, yaw: float, lean: float, sail: bool) -> void:
	var a: Art = w.art
	var rot := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, .07) * Basis(Vector3.RIGHT, lean)
	a.transform = Transform3D(rot, at - Vector3.UP * .5)
	var wide := long * .17
	var tall := long * .20
	var hull := func(t: float, side: float, v: float) -> Vector3:      # t: popa 0, proa 1; v: quilha 0, borda 1
		var body := pow(sin(PI * clampf(.16 + t * .84, 0., 1.)), .62)
		return Vector3((t - .5) * long, tall * v * (1. + .9 * pow(absf(t - .45) * 2., 2.6) * .55), side * wide * body * pow(v, .55))
	for side: float in [-1, 1]:
		for i in 14:
			var t := i / 14.
			var gap := side > 0. and i in [4, 5, 6, 9]      # rombo do casco, virado para a câmera
			for j in 6:
				if gap and j in [2, 3, 4]:
					continue
				var p: Vector3 = hull.call(t, side, j / 6.)
				var q: Vector3 = hull.call(t + 1 / 14., side, j / 6.)
				var r: Vector3 = hull.call(t + 1 / 14., side, (j + .92) / 6.)
				var s: Vector3 = hull.call(t, side, (j + .92) / 6.)
				a.quad(p, q, r, s, PLANK[(i / 2 + j) % 3] if j != 4 else "a83a32")
		for i in 8:      # cavernas do casco
			var t := .06 + i * .125
			for j in 5:
				a.rod(hull.call(t, side * .96, j / 5.), hull.call(t, side * .96, (j + 1) / 5. + (.12 if j == 4 else 0.)), .11, .10, "5a3822", 5)
		for i in 13:
			a.rod(hull.call(i / 14., side, 1.02), hull.call((i + 1) / 14., side, 1.02), .11, .11, "5a3822", 5)
	for i in 9:      # convés com tábuas faltando
		if i in [3, 6]:
			continue
		var t := .12 + i * .09
		var half: float = hull.call(t, 1., .74).z * .94
		a.box(Vector3((t - .5) * long, tall * .74, 0), Vector3(long * .082, .10, half * 2.), PLANK[i % 3])
	a.rod(hull.call(1., 0., .2), hull.call(1., 0., 1.) + Vector3(long * .14, tall * .55, 0), .16, .10, "5a3822", 6)
	a.gem(hull.call(1., 0., 1.) + Vector3(long * .15, tall * .62, 0), Vector3(.34, .40, .26), "efb843", 8)
	var foot := Vector3(-long * .05, tall * .4, 0)
	if sail:
		var top := foot + Vector3(-.6, long * .52, .4)
		a.rod(foot, top, .23, .13, "6b4228", 8)
		var arm := top - Vector3(-.1, long * .12, 0)
		a.rod(arm + Vector3(-.4, .3, -long * .20), arm + Vector3(.4, -.3, long * .20), .11, .09, "6b4228", 6)
		for i in 7:      # vela rasgada
			var z0 := -long * .18 + i * long * .052
			var drop := long * (.20 + .06 * sin(i * 2.3))
			var x := .25 * sin(i * 1.1)
			a.quad(arm + Vector3(0, 0, z0), arm + Vector3(0, 0, z0 + long * .050), arm + Vector3(x + .5, -drop, z0 + long * .046), arm + Vector3(x + .3, -drop * .86, z0 + .05), "f3e2bd" if i % 2 else "d8543c")
	else:
		a.rod(foot, foot + Vector3(.5, long * .20, .2), .2, .14, "6b4228", 8)
	a.transform = Transform3D.IDENTITY
	Art.solid(land, at + Vector3.UP * tall * .4, Vector3(long * .86, tall * 1.5, wide * 1.7), yaw)


# --- Campo de Vidro: onde o raio cozinhou a areia ---------------------------------------
func glass(land: Node3D) -> void:
	var a: Art = w.art
	var c := Map.GLASS
	var rng: RandomNumberGenerator = w.rng
	rng.seed = 930077
	for i in 13:
		var t := i * 2.4
		var far := 3.5 + 10. * sqrt(i / 13.)
		var p: Vector3 = w._pos(c.x + cos(t) * far, c.y + sin(t) * far)
		var size := rng.randf_range(.8, 1.7)
		for k in 9:      # poça vitrificada
			var u := TAU * k / 9.
			var v := TAU * (k + 1) / 9.
			var r0 := size * (1.5 + .35 * sin(k * 2.7))
			var r1 := size * (1.5 + .35 * sin((k + 1) % 9 * 2.7))
			a.tri(p + Vector3.UP * .05, p + Vector3(cos(u) * r0, .035, sin(u) * r0), p + Vector3(cos(v) * r1, .035, sin(v) * r1), "3c7f8c" if k % 2 else "2f6a80")
		for k in 6:
			var u := k * 1.05 + i
			var root := p + Vector3(cos(u), 0, sin(u)) * size * (.55 if k else 0.)
			var tall := size * (2.5 if k == 0 else rng.randf_range(.8, 1.7))
			var lean := Basis(Vector3(sin(u), 0, -cos(u)), 0. if k == 0 else rng.randf_range(.25, .6))
			a.taper(root - Vector3.UP * .2, Vector2.ONE * size * .22, Vector2.ONE * size * .30, tall * .62, GLASS[(k + i) % 3], 5, u, lean)
			a.taper(root - Vector3.UP * .2 + lean.y * tall * .62, Vector2.ONE * size * .30, Vector2.ONE * .015, tall * .5, GLASS[3 if k % 3 == 0 else (k + i + 1) % 3], 5, u, lean)
		Art.solid(land, p + Vector3.UP * size * .8, Vector3(size * 1.5, size * 2., size * 1.5))


# --- O Colosso Caído: Malrik sem rosto --------------------------------------------------
func colossus(land: Node3D) -> void:
	var a: Art = w.art
	var c := Map.COLOSSUS
	var stone := "e0a463"
	var dark := "b8743f"
	# pedestal com os pés que ficaram
	var base: Vector3 = w._pos(c.x - 5, c.y - 8)
	for j in 3:
		a.box(base + Vector3.UP * (.35 + j * .7), Vector3(8. - j * .7, .74, 5. - j * .7), [dark, stone, "f3c78e"][j])
	Art.solid(land, base + Vector3.UP * 1., Vector3(8, 2.2, 5))
	for i in 9:
		a.box(base + Vector3((i - 4) * .72, .35, 2.53), Vector3(.40, .30, .06), "12384d" if i % 3 else "efb843", 0, .3 * sin(i * 3.))
	for s: float in [-1, 1]:
		var foot := base + Vector3(s * 1.5, 2.1, .1)
		a.box(foot + Vector3(0, .4, .3), Vector3(1.4, .8, 2.7), stone)
		for i in 4:
			a.box(foot + Vector3((i - 1.5) * .33, .28, 1.75), Vector3(.28, .5, .4), "f3c78e")
		a.rod(foot + Vector3(0, .6, -.5), foot + Vector3(0, 2.2 + s * .7, -.5), .62, .58, stone, 9)
		a.rod(foot + Vector3(0, 1.2, -.5), foot + Vector3(0, 1.45, -.5), .72, .72, "efb843", 9)
	Art.solid(land, base + Vector3.UP * 3.2, Vector3(4.6, 2.4, 2.6))
	# cabeça tombada, meio enterrada, olhando para a câmera; o rosto foi raspado
	var head: Vector3 = w._pos(c.x + 4.5, c.y + 4)
	a.transform = Transform3D((Basis(Vector3.UP, .62) * Basis(Vector3.RIGHT, -.34) * Basis(Vector3.BACK, .24)).scaled(Vector3.ONE * 1.35), head + Vector3.UP * 1.5)
	a.taper(Vector3(0, -1.9, 0), Vector2(1.15, 1.25), Vector2(1.55, 1.6), 1.3, stone, 10, PI / 10)
	a.taper(Vector3(0, -.6, 0), Vector2(1.55, 1.6), Vector2(1.6, 1.65), 1.7, stone, 10, PI / 10)
	for s: float in [-1, 1]:      # toucado listrado dos reis de Azhar: cai dos dois lados até o ombro
		for i in 8:
			var y := 1.35 - i * .42
			var out := 1.55 + .13 * i
			a.box(Vector3(s * out, y, .35 - .03 * i), Vector3(.55 + .04 * i, .43, 1.75), "1f5fa0" if i % 2 else "efb843", s * -.22)
	for i in 6:
		a.taper(Vector3(0, 1.1 + i * .17, -.12), Vector2.ONE * (2.0 - i * .22), Vector2.ONE * (1.86 - i * .24), .18, "1f5fa0" if i % 2 else "efb843", 12)
	a.box(Vector3(0, 1.18, 1.62), Vector3(2.9, .34, .5), "efb843")
	a.taper(Vector3(0, 1.2, 1.9), Vector2(.20, .16), Vector2(.36, .14), .75, "11868b", 6)
	a.gem(Vector3(0, 2.02, 2.0), Vector3(.24, .26, .22), "efb843", 8)
	a.box(Vector3(0, .08, 1.55), Vector3(2.2, 2.1, .34), "f8dfae")      # rosto alisado a talhadeira
	for i in 22:
		var u := fmod(i * .618, 1.) - .5
		var v := fmod(i * .377 + .1, 1.) - .5
		a.box(Vector3(u * 1.7, .08 + v * 1.75, 1.74), Vector3(.55, .075, .05), dark if i % 3 else "8a4f2c", 0, .8 if i % 4 else -.7)
	for s: float in [-1, 1]:      # só sobrou a sombra dos olhos
		a.box(Vector3(s * .50, .42, 1.735), Vector3(.52, .17, .04), "8a4f2c", 0, s * -.10)
		a.gem(Vector3(s * 1.28, .1, 1.05), Vector3(.24, .42, .3), stone, 8)
	a.taper(Vector3(0, -1.95, 1.42), Vector2(.20, .16), Vector2(.36, .22), 1.0, "1f5fa0", 6)
	a.transform = Transform3D.IDENTITY
	Art.solid(land, head + Vector3.UP * 1.6, Vector3(6.2, 4.8, 5.4))
	# mão aberta, palma para o céu, como quem pede
	var hand: Vector3 = w._pos(c.x - 7, c.y + 6)
	a.taper(hand - Vector3.UP * .6, Vector2(.95, .8), Vector2(.8, .6), 2.0, stone, 8, .3)
	a.rod(hand + Vector3.UP * .9, hand + Vector3.UP * 1.3, 1.0, .95, "efb843", 9)
	var hold := Basis(Vector3.UP, .5) * Basis(Vector3.RIGHT, .55)
	a.transform = Transform3D(hold, hand + Vector3.UP * 1.3)
	a.taper(Vector3.ZERO, Vector2(1.0, .62), Vector2(1.35, .62), 1.7, stone, 4, PI / 4)
	for i in 4:
		var x := (i - 1.5) * .47
		var long: float = [.95, 1.15, 1.2, .8][i]
		var knuckle := Vector3(x, 1.65, 0)
		var joint := knuckle + Vector3(x * .22, long * .55, .10)
		a.rod(knuckle, joint, .23, .21, "f3c78e", 7)
		a.rod(joint, joint + Vector3(x * .10, long * .42, .34), .21, .15, stone, 7)
	a.rod(Vector3(-.85, .45, .1), Vector3(-1.45, 1.05, .35), .27, .23, "f3c78e", 7)
	a.rod(Vector3(-1.45, 1.05, .35), Vector3(-1.6, 1.6, .55), .23, .16, stone, 7)
	a.transform = Transform3D.IDENTITY
	Art.solid(land, hand + Vector3.UP * 1.6, Vector3(2.4, 4.2, 2.4))
	# blocos do tronco
	for i in 6:
		var p: Vector3 = w._pos(c.x + 2. + i * 1.9 - 4. * float(i > 3), c.y - 5.5 + 3. * sin(i * 1.7) + 12. * float(i > 3))
		var s := 1.5 - i * .12
		a.box(p + Vector3.UP * s * .35, Vector3(s * 1.5, s, s * 1.1), stone if i % 2 else dark, i * .8, .16)
		Art.solid(land, p + Vector3.UP * s * .4, Vector3(s * 1.4, s, s), i * .8)


# --- Acampamento da moça de capuz -------------------------------------------------------
func camp(land: Node3D) -> void:
	var a: Art = w.art
	var c := Map.CAMP
	var p: Vector3 = w._pos(c.x - 2.2, c.y - 2.4)
	for s: float in [-1, 1]:      # barraca de duas águas, com um lado solto ao vento
		for i in 5:
			var x0 := -1.7 + i * .68
			var low := .06 if s < 0. or i < 3 else .55 + .25 * i
			a.quad(p + Vector3(x0, 2.05, 0), p + Vector3(x0 + .68, 2.05, 0), p + Vector3(x0 + .68, low, s * 1.55), p + Vector3(x0, .06 if s < 0. or i < 3 else low, s * 1.55), "3c5a8c" if i % 2 else "e9d8b4")
	for x: float in [-1.7, 1.7]:
		a.rod(p + Vector3(x, 0, 0), p + Vector3(x, 2.3, 0), .06, .05, "7a4526", 6)
	a.box(p + Vector3(0, .08, -.35), Vector3(2.4, .12, .95), "7a3f8c")
	a.box(p + Vector3(-.95, .20, -.35), Vector3(.5, .16, .7), "f4ead6")
	Art.solid(land, p + Vector3(0, 1., -.3), Vector3(3.4, 2., 2.4))
	var fire: Vector3 = w._pos(c.x + 1.8, c.y + 1.2)
	for i in 8:
		var t := TAU * i / 8.
		a.gem(fire + Vector3(cos(t) * .62, .08, sin(t) * .62), Vector3(.19, .16, .19), "8d5136" if i % 2 else "a8653f", 6)
	for i in 3:
		var d := Vector3.RIGHT.rotated(Vector3.UP, i * 1.1)
		a.rod(fire + d * .45 + Vector3.UP * .06, fire - d * .4 + Vector3.UP * .16, .07, .05, "2a211f", 6)
	# capa pendurada e a caixa do espelho, vazia
	var pole: Vector3 = w._pos(c.x + 3.6, c.y - 2.6)
	a.rod(pole, pole + Vector3.UP * 2.3, .06, .05, "7a4526", 6)
	a.rod(pole + Vector3(-.5, 2.05, 0), pole + Vector3(.5, 2.05, 0), .04, .04, "7a4526", 5)
	a.taper(pole + Vector3.UP * .75, Vector2(.62, .22), Vector2(.36, .15), 1.3, "5b3a8c", 9)
	a.gem(pole + Vector3.UP * 2.18, Vector3(.27, .30, .24), "5b3a8c", 9)
	a.gem(pole + Vector3(0, 2.14, .13), Vector3(.17, .21, .13), "241a38", 8)
	Art.solid(land, pole + Vector3.UP * 1.1, Vector3(1.1, 2.2, .5))
	var case: Vector3 = w._pos(c.x + .2, c.y + 3.)
	a.box(case + Vector3.UP * .14, Vector3(.62, .26, .46), "7a4526", .4)
	a.box(case + Vector3.UP * .28, Vector3(.50, .03, .34), "a32940", .4)
	a.box(case + Vector3(-.1, .48, -.22), Vector3(.62, .46, .06), "8a5230", .4)
	for i in 5:      # pegadas de salto fino, rumo a leste
		a.gem(w._pos(c.x + 5. + i * 1.1, c.y + .4 * float(i % 2) - i * .1, .03), Vector3(.17, .02, .08), "b8743f", 6)


# --- Avenida dos Reis -------------------------------------------------------------------
func avenue(land: Node3D) -> void:
	var a: Art = w.art
	var c := Map.AVENUE
	for i in 4:
		for s: float in [-1, 1]:
			var p: Vector3 = w._pos(c.x - 13.5 + i * 9., c.y + s * 6.2)
			if i == 2 and s > 0.:      # um deles tombou
				a.box(p + Vector3(.6, .55, .4), Vector3(5.2, 1.05, 1.05), "ffce82", .35, .06)
				a.box(p + Vector3(-2.4, .5, 1.3), Vector3(1.4, 1., 1.2), "a95132", .8)
				Art.solid(land, p + Vector3(.3, .6, .5), Vector3(6.2, 1.4, 1.6), .35)
				continue
			w._obelisk(land, p, 6.4 - .3 * i)
	for i in 26:      # calçada comida pela areia
		if i % 7 == 3:
			continue
		for j in 3:
			a.box(w._pos(c.x - 17.5 + i * 1.4, c.y + (j - 1) * 1.35, .02), Vector3(1.3, .10, 1.25), ["f3c78e", "e0a463", "d08f58"][(i + j) % 3], .04 * sin(i * j + 1.))


func all() -> Array[Callable]:
	return [tamar, ships, glass, colossus, camp, avenue, rocks]

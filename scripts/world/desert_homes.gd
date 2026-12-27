extends RefCounted
## Casas de Azhar: adobe de paredes inclinadas, porta em ferradura, muxarabi, terraço vivido e cúpula azulejada.
## Tudo em coordenadas da casa (frente = +Z); `turn` gira de quarto em quarto de volta.
const Art = preload("res://scripts/world/desert_mesh.gd")
const Goods = preload("res://scripts/world/desert_goods.gd")
const WOOD := "7a4526"
const DARK := "4a2a1c"
const CREAM := "fbe6bd"
const GOLD := "efb843"
const NIGHT := "2a2438"
const STONE := "c98a58"
const GLASS := "ffd27a"
## parede, sombra do rodapé, cor da casa, segunda cor
const LOOKS := {
	"mel": ["f3c78e","d08f58","168c8c","f0b03c"],
	"rosa": ["eeb596","c07c60","23589a","f4dca6"],
	"cal": ["fbe9cb","d9a671","1f7fa6","c8452f"],
	"barro": ["dc9562","a8603c","1a8f7d","f3cf7a"],
	"areia": ["f0cf9f","c89158","8a3f6e","efb843"],
}
var art: Art
var land: Node3D
var _at := Vector3.ZERO
var _turn := 0
var _look: Array


func _init(to: Node3D, brush: Art) -> void:
	land = to
	art = brush


func begin(at: Vector3, turn: int, look: String) -> void:
	_at = at
	_turn = turn
	_look = LOOKS[look]
	art.transform = Transform3D(Basis(Vector3.UP, turn * PI / 2), at)


func done() -> void:
	art.transform = Transform3D.IDENTITY


func solid(c: Vector3, size: Vector3) -> void:
	Art.solid(land, _at + c.rotated(Vector3.UP, _turn * PI / 2), size if _turn % 2 == 0 else Vector3(size.z, size.y, size.x))


# --- Peças ------------------------------------------------------------------------------

## Bloco de adobe: {c = centro da base, s = tamanho, k = quanto afina em cima}.
func block(c: Vector3, s: Vector3, k := .95, tone := "") -> Dictionary:
	var b := {"c": c, "s": s, "k": k}
	var half := Vector2(s.x, s.z) * .70711
	art.taper(c - Vector3.UP * .5, half * 1.03, half, .5, _look[1], 4, PI / 4)
	art.taper(c, half, half * k, s.y, tone if tone != "" else _look[0], 4, PI / 4)
	solid(c + Vector3.UP * (s.y * .5 - .2), Vector3(s.x * .97, s.y + .4, s.z * .97))
	return b


## Ponto na parede: lado 0 = frente, 1 = direita, 2 = fundo, 3 = esquerda; u = deslocamento de lado.
func on(b: Dictionary, side: int, u: float, y: float, out := 0.) -> Vector3:
	var way := Vector3.BACK.rotated(Vector3.UP, side * PI / 2)
	var right := Vector3.RIGHT.rotated(Vector3.UP, side * PI / 2)
	var deep: float = (b.s.z if side % 2 == 0 else b.s.x) * .5
	var k := lerpf(1., b.k, y / b.s.y)
	return b.c + way * (deep * k + out) + right * u * k + Vector3.UP * y


func span(b: Dictionary, side: int) -> float:
	return b.s.x if side % 2 == 0 else b.s.z


## Contorno em ferradura: ponta, ombros e pés. Fundo cheio e moldura por fora.
func arch(at: Vector3, w: float, h: float, yaw: float, back: String, frame: Array, thick: float) -> void:
	var rot := Basis(Vector3.UP, yaw)
	var r := w * .56
	var pts := [Vector3(-w * .46, 0, 0)]
	for i in 11:
		var t := lerpf(PI * 1.16, -PI * .16, i / 10.)
		pts.append(Vector3(cos(t) * r, h - r * 1.2 + sin(t) * r * (1. + .2 * pow(sin(clampf(t, 0., PI)), 6.)), 0))
	pts.append(Vector3(w * .46, 0, 0))
	var mid := at + rot * Vector3(0, h * .42, 0)
	art.tri(mid, at + rot * pts[-1], at + rot * pts[0], back)
	for i in pts.size() - 1:
		var p: Vector3 = at + rot * pts[i]
		var q: Vector3 = at + rot * pts[i + 1]
		art.tri(mid, p, q, back)
		art.rod(p + rot.z * .04, q + rot.z * .04, thick, thick, frame[i % frame.size()], 5)


func door(b: Dictionary, side: int, u: float, w := 1.25, h := 2.35) -> void:
	var yaw := side * PI / 2
	var rot := Basis(Vector3.UP, yaw)
	var at := on(b, side, u, 0.)
	# portada de azulejo: pano claro com fileira de losangos
	art.box(at + Vector3.UP * (h * .5 + .22), Vector3(w + .95, h + .5, .30), CREAM, yaw)
	art.box(at + Vector3.UP * (h + .52), Vector3(w + 1.15, .16, .44), _look[3], yaw)
	for s: float in [-1, 1]:
		for i in 6:
			art.box(at + rot * Vector3(s * (w * .5 + .32), .3 + i * h / 6., .16), Vector3(.17, .17, .05), _look[2] if i % 2 else _look[3], yaw, PI / 4)
	arch(at + rot.z * .17, w, h, yaw, _look[2], [CREAM, _look[2]], .085)
	for i in 5:      # tábuas e cravos
		var x := (i - 2) * w * .185
		var top := h * (.90 if i == 2 else (.82 if i in [1, 3] else .66))
		art.box(at + rot * Vector3(x, top * .5, .20), Vector3(.030, top, .03), DARK, yaw)
	for y: float in [.55, 1.25]:
		for i in 4:
			art.gem(at + rot * Vector3((i - 1.5) * w * .2, y, .205), Vector3(.035, .035, .03), GOLD, 5)
	art.box(at + rot * Vector3(0, .05, .36), Vector3(w + .5, .20, .52), STONE, yaw)
	for s: float in [-1, 1]:      # lanternas
		var o := at + rot * Vector3(s * (w * .5 + .32), h * .93, .34)
		art.rod(o + rot * Vector3(0, .22, -.2), o + Vector3.UP * .22, .02, .02, DARK, 4)
		art.taper(o - Vector3.UP * .14, Vector2.ONE * .06, Vector2.ONE * .11, .20, GLASS, 6)
		art.taper(o + Vector3.UP * .06, Vector2.ONE * .13, Vector2.ONE * .01, .15, WOOD, 6)


## Janela em arco com venezianas abertas e um peitoril.
func window(b: Dictionary, side: int, u: float, y: float, w := .62, h := 1.05) -> void:
	var yaw := side * PI / 2
	var rot := Basis(Vector3.UP, yaw)
	var at := on(b, side, u, y)
	arch(at + rot.z * .03, w, h, yaw, NIGHT, [CREAM], .065)
	art.box(at + rot.z * .06 - Vector3.UP * .05, Vector3(w + .42, .11, .26), CREAM, yaw)
	for i in 2:
		art.box(at + rot * Vector3((i - .5) * w * .3, h * .42, .05), Vector3(.03, h * .8, .03), WOOD, yaw)
	for s: float in [-1, 1]:
		var leaf := at + rot * Vector3(s * (w * .5 + .19), h * .42, .07)
		art.box(leaf, Vector3(.28, h * .84, .05), _look[2], yaw)
		for i in 3:
			art.box(leaf + rot * Vector3(0, (i - 1) * h * .25, .035), Vector3(.20, .05, .02), _look[3], yaw)


## Muxarabi: caixa de madeira rendada, para fora da parede, com telhadinho.
func lattice(b: Dictionary, side: int, u: float, y: float, w := 1.3, h := 1.35) -> void:
	var yaw := side * PI / 2
	var rot := Basis(Vector3.UP, yaw)
	var at := on(b, side, u, y, .16)
	art.box(at + Vector3.UP * h * .5, Vector3(w, h, .62), NIGHT, yaw)
	for z: float in [.0, h * .36, h]:
		art.box(at + Vector3.UP * z, Vector3(w + .14, .11, .76), WOOD, yaw)
	for x: float in [-1, 0, 1]:
		art.box(at + rot * Vector3(x * w * .48, h * .5, .32), Vector3(.09, h, .07), WOOD, yaw)
	for i in 6:      # renda em X
		var x := (i - 2.5) * w * .16
		for tilt: float in [-.62, .62]:
			art.box(at + rot * Vector3(x, h * .68, .325), Vector3(.035, h * .62, .03), "b5763f", yaw, tilt)
	for i in 5:
		art.box(at + rot * Vector3((i - 2) * w * .19, h * .18, .325), Vector3(.14, .30, .04), _look[2] if i % 2 else _look[3], yaw)
	for s: float in [-1, 1]:      # mão-francesa
		var o := at + rot * Vector3(s * w * .38, 0, 0)
		art.rod(o + rot * Vector3(0, -.52, -.16), o + rot * Vector3(0, 0, .26), .05, .07, WOOD, 5)
	art.taper(at + Vector3.UP * (h + .05), Vector2(w + .3, .92) * .7071, Vector2(w * .55, .2) * .7071, .34, _look[2], 4, PI / 4, rot)


## Pontas das vigas do teto, faixa pintada e parapeito com ameias em degrau.
func crown(b: Dictionary, high := .52, band := true) -> void:
	var y: float = b.s.y
	var x: float = b.s.x * b.k
	var z: float = b.s.z * b.k
	for side in 4:
		var wide := span(b, side)
		var n := maxi(3, int(wide / .85))
		for i in n:
			var o := on(b, side, (i - (n - 1) * .5) * wide / n, y - .42)
			var way := Vector3.BACK.rotated(Vector3.UP, side * PI / 2)
			art.rod(o - way * .1, o + way * .34, .085, .075, WOOD if i % 2 else DARK, 6)
		if band:
			art.box(on(b, side, 0, y - .13, .0), Vector3(wide * b.k + .06, .17, .09), _look[2], side * PI / 2)
			for i in n * 2:
				art.box(on(b, side, (i - n + .5) * wide / (n * 2.), y - .13, .05), Vector3(.13, .13, .05), _look[3], side * PI / 2, PI / 4)
	var top: Vector3 = b.c + Vector3.UP * y
	art.box(top + Vector3.UP * .03, Vector3(x - .2, .08, z - .2), "e6b27c")
	for s: float in [-1, 1]:
		art.box(top + Vector3(s * (x * .5 - .11), high * .5, 0), Vector3(.24, high, z + .06), _look[0])
		art.box(top + Vector3(0, high * .5, s * (z * .5 - .11)), Vector3(x + .06, high, .24), _look[0])
		art.box(top + Vector3(s * (x * .5 - .11), high + .03, 0), Vector3(.32, .08, z + .14), CREAM)
		art.box(top + Vector3(0, high + .03, s * (z * .5 - .11)), Vector3(x + .14, .08, .32), CREAM)
		for t: float in [-1, 1]:      # só os cantos sobem: vista de cima fica limpa
			var o := top + Vector3(s * (x * .5 - .11), high, t * (z * .5 - .11))
			art.box(o + Vector3.UP * .18, Vector3(.46, .36, .46), _look[0])
			art.box(o + Vector3.UP * .46, Vector3(.28, .24, .28), CREAM)


## Tapete posto para tomar sol no parapeito.
func rug(b: Dictionary, side: int, u: float, dye: String, drop := 1.15) -> void:
	var yaw := side * PI / 2
	var at := on(b, side, u, b.s.y + .56)
	var rot := Basis(Vector3.UP, yaw)
	art.box(at + rot * Vector3(0, .05, -.1), Vector3(.95, .05, .46), dye, yaw)
	for i in 7:
		var hex: String = [dye, GOLD, dye, CREAM, dye, GOLD, dye][i]
		art.box(at + rot * Vector3(0, -(i + .5) * drop / 7. + .05, .14 + .012 * i), Vector3(.95, drop / 7. + .01, .045), hex, yaw)
	for i in 7:
		art.rod(at + rot * Vector3((i - 3) * .15, -drop + .05, .22), at + rot * Vector3((i - 3) * .15, -drop - .10, .22), .02, .012, CREAM, 3)


## Cúpula azulejada: escamas em duas cores, friso no tambor e a lua na ponta.
func dome(at: Vector3, r: float) -> void:
	art.rod(at, at + Vector3.UP * r * .42, r * 1.04, r * 1.0, _look[0], 16)
	for i in 8:
		var a := TAU * i / 8. + PI / 8
		arch(at + Vector3(sin(a) * r * 1.02, r * .06, cos(a) * r * 1.02), r * .26, r * .32, a, NIGHT, [CREAM], r * .03)
	art.rod(at + Vector3.UP * r * .42, at + Vector3.UP * r * .52, r * 1.12, r * 1.10, GOLD, 16)
	var pale := Color(_look[2]).lightened(.16).to_html(false)
	var line := [Vector2(.98, .52), Vector2(1.05, .72), Vector2(1.0, .98), Vector2(.84, 1.22), Vector2(.58, 1.43), Vector2(.28, 1.60), Vector2(.07, 1.72)]
	for i in line.size():
		line[i] = line[i] * r
	Goods.lathe(art, at, line, [[_look[2], pale], [pale, _look[2]], [_look[2], _look[2], _look[3], _look[2]], [pale, _look[2]], [_look[2], pale], GOLD], 16)
	var tip := at + Vector3.UP * r * 1.70
	art.rod(tip, tip + Vector3.UP * r * .42, r * .05, r * .015, GOLD, 6)
	art.gem(tip + Vector3.UP * r * .13, Vector3.ONE * r * .09, GOLD, 8)
	for i in 8:
		var t := lerpf(-2.3, 2.3, i / 8.) - PI * .5
		var u := lerpf(-2.3, 2.3, (i + 1) / 8.) - PI * .5
		var moon := tip + Vector3.UP * r * .56
		art.rod(moon + Vector3(cos(t), sin(t), 0) * r * .15, moon + Vector3(cos(u), sin(u), 0) * r * .15, r * (.012 + .045 * sin(PI * i / 8.)), r * (.012 + .045 * sin(PI * (i + 1) / 8.)), GOLD, 4)


## Sombra de pano sobre quatro varas, com almofadas e chá embaixo.
func shade(at: Vector3, w: float, d: float, a: String, b: String) -> void:
	for s: float in [-1, 1]:
		for t: float in [-1, 1]:
			art.rod(at + Vector3(s * w * .5, 0, t * d * .5), at + Vector3(s * w * .5, 1.95 + .22 * float(t < 0), t * d * .5), .05, .04, WOOD, 5)
	for i in 6:
		var u := -w * .54 + w * .18 * i
		var v := u + w * .18
		var sag := [0., .10, .17, .19, .17, .10, 0.]
		for j in 4:
			var z := -d * .56 + d * .28 * j
			var fall := .055 * j
			var dip := .12 * sin(PI * j / 4.)
			var dip2 := .12 * sin(PI * (j + 1) / 4.)
			art.quad(at + Vector3(u, 2.17 - sag[i] - fall - dip, z), at + Vector3(v, 2.17 - sag[i + 1] - fall - dip, z),
				at + Vector3(v, 2.115 - sag[i + 1] - fall - dip2, z + d * .28), at + Vector3(u, 2.115 - sag[i] - fall - dip2, z + d * .28), a if i % 2 else b)
	art.box(at + Vector3.UP * .05, Vector3(w * .8, .05, d * .8), a)
	art.box(at + Vector3.UP * .07, Vector3(w * .6, .05, d * .6), b)
	for i in 3:
		art.box(at + Vector3((i - 1) * w * .27, .18, -d * .28), Vector3(.42, .20, .36), [GOLD, a, "7a3f8c"][i], .1 * i)


## Torre de vento: chaminé alta de fendas que puxa o ar para dentro da casa.
func wind(at: Vector3, w: float, h: float) -> void:
	art.taper(at, Vector2.ONE * w * .7071, Vector2.ONE * w * .66, h, _look[0], 4, PI / 4)
	for side in 4:
		var yaw := side * PI / 2
		var rot := Basis(Vector3.UP, yaw)
		for i in 3:
			art.box(at + rot * Vector3((i - 1) * w * .27, h * .70, w * .475), Vector3(w * .14, h * .40, .06), NIGHT, yaw)
		art.box(at + rot * Vector3(0, h * .44, w * .49), Vector3(w * .92, .12, .07), _look[2], yaw)
	art.box(at + Vector3.UP * (h + .05), Vector3(w + .22, .16, w + .22), CREAM)
	art.taper(at + Vector3.UP * (h + .13), Vector2.ONE * w * .62, Vector2.ONE * .04, .42, _look[2], 4, PI / 4)
	for t: float in [.30, .92]:
		for s: float in [-1, 1]:
			art.rod(at + Vector3(s * .2 - w * .75 * float(t > .5) * 0., h * t, -w * .72), at + Vector3(s * .2, h * t, w * .72), .045, .045, WOOD, 5)


## Vasos e jarros encostados na parede; têm corpo próprio, ninguém passa por dentro.
func jars(b: Dictionary, side: int, u: float) -> void:
	var at := on(b, side, u, 0., .42)
	Goods.jug(art, at, .82, "b8603a", [CREAM])
	var right := Vector3.RIGHT.rotated(Vector3.UP, side * PI / 2)
	Goods.jug(art, at + right * .52, .56, _look[2], [GOLD])
	solid(at + right * .22 + Vector3.UP * .3, Vector3(1.0, .9, .5) if side % 2 == 0 else Vector3(.5, .9, 1.0))


## Remendo onde o reboco caiu e o tijolo de barro aparece.
func brick(b: Dictionary, side: int, u: float, y: float) -> void:
	for j in 4:
		for i in [2, 3, 3, 1][j]:
			var o := on(b, side, u + (i - 1) * .36 + (.18 if j % 2 else 0.), y + j * .17, .008)
			art.box(o, Vector3(.33, .14, .05), ["b9724a", "a8623e", "c68256"][(i + j) % 3], side * PI / 2)


## Escada de mão até o terraço.
func ladder(from: Vector3, to: Vector3, wide: Vector3) -> void:
	for s: float in [-1, 1]:
		art.rod(from + wide * s, to + wide * s, .045, .04, WOOD, 5)
	var n := int(from.distance_to(to) / .34)
	for i in range(1, n):
		var o := from.lerp(to, float(i) / n)
		art.rod(o - wide * 1.15, o + wide * 1.15, .03, .03, "a5673a", 4)


# --- Casas ------------------------------------------------------------------------------

## Casa de um andar com cúpula ao fundo e varanda de pano na frente do terraço.
func domed(at: Vector3, w: float, h: float, look: String, turn := 0) -> void:
	begin(at, turn, look)
	var b := block(Vector3.ZERO, Vector3(w, h, w))
	crown(b)
	door(b, 0, -w * .12)
	lattice(b, 0, w * .30, h * .47, minf(1.3, w * .24), 1.25)
	window(b, 0, -w * .39, h * .5, .5, .95)
	lattice(b, 1, -w * .14, h * .47, minf(1.5, w * .26), 1.3)
	window(b, 1, w * .27, h * .48)
	for side: int in [2, 3]:
		window(b, side, -w * .24, h * .5)
		window(b, side, w * .24, h * .5)
	brick(b, 0, w * .22, .35)
	brick(b, 1, w * .30, .5)
	jars(b, 1, w * .30)
	var top := Vector3.UP * (h + .06)
	dome(top + Vector3(-w * .16, 0, -w * .16), w * .265)
	shade(top + Vector3(w * .16, 0, w * .27), w * .48, w * .27, _look[3], CREAM)
	rug(b, 1, -w * .2, "b8323a")
	rug(b, 0, w * .12, _look[2], .95)
	done()


## Sobrado: andar de baixo largo, andar de cima recuado e terraço com escada.
func storeyed(at: Vector3, w: float, h: float, look: String, turn := 0) -> void:
	begin(at, turn, look)
	var low := block(Vector3.ZERO, Vector3(w, h * .56, w))
	crown(low, .46)
	var up := block(Vector3(-w * .14, h * .56, -w * .17), Vector3(w * .62, h * .5, w * .56), .97, Color(_look[0]).lightened(.10).to_html(false))
	crown(up, .40)
	door(low, 0, w * .14, 1.2, 2.2)
	window(low, 0, -w * .28, h * .19, .6, 1.0)
	lattice(low, 1, w * .02, h * .20, minf(1.7, w * .3), 1.3)
	window(low, 1, w * .33, h * .2, .5, .95)
	for side: int in [2, 3]:
		window(low, side, w * .2, h * .2)
		window(up, side, 0., h * .14, .55, .95)
	arch(on(up, 0, w * .10, 0., .04), .95, 1.85, 0, _look[2], [CREAM, _look[3]], .07)
	window(up, 0, -w * .17, h * .13, .5, .9)
	window(up, 1, 0., h * .14, .55, .95)
	brick(low, 0, -w * .36, .25)
	jars(low, 0, -w * .33)
	var top := Vector3.UP * (h * .56 + .06)
	shade(top + Vector3(w * .10, 0, w * .285), w * .56, w * .24, "c8452f", CREAM)
	ladder(top + Vector3(w * .33, 0, -w * .02), Vector3(w * .15, h * 1.06 + .5, -w * .14), Vector3(0, 0, .2))
	Goods.jug(art, top + Vector3(w * .36, 0, -w * .34), .7, "b8603a", [CREAM])
	Goods.jug(art, top + Vector3(w * .27, 0, -w * .37), .5, _look[2], [GOLD])
	rug(low, 1, w * .2, "7a3f8c")
	rug(up, 0, -w * .18, "d9862f", .8)
	dome(Vector3(-w * .14, h * 1.06 + .04, -w * .17), w * .17)
	done()


## Casa com torre de vento e pátio de sombra no telhado.
func breezy(at: Vector3, w: float, h: float, look: String, turn := 0) -> void:
	begin(at, turn, look)
	var b := block(Vector3.ZERO, Vector3(w, h, w))
	crown(b)
	door(b, 0, 0., 1.2, 2.3)
	for s: float in [-1, 1]:
		window(b, 0, s * w * .33, h * .45, .5, .95)
	window(b, 1, -w * .26, h * .46)
	door(b, 1, w * .16, 1.0, 2.05)
	for side: int in [2, 3]:
		lattice(b, side, 0., h * .46, 1.2, 1.2)
	brick(b, 1, -w * .3, .3)
	var top := Vector3.UP * (h + .06)
	wind(top + Vector3(-w * .25, -.02, -w * .22), w * .30, 2.9)
	shade(top + Vector3(w * .15, 0, w * .10), w * .52, w * .48, _look[2], CREAM)
	Goods.basket(art, top + Vector3(-w * .28, 0, w * .26), .3, .3)
	for i in 5:
		Goods.orange(art, top + Vector3(-w * .28 + .12 * cos(i * 1.3), .33, w * .26 + .12 * sin(i * 1.3)), .10, Basis(Vector3.UP, i))
	rug(b, 0, -w * .2, "c8452f")
	rug(b, 1, w * .28, _look[3], .9)
	done()


## Torre da guarda: faixas de azulejo, sacada em toda a volta e a lanterna acesa sob a cúpula.
func tower(at: Vector3, w: float, h: float, look: String, turn := 0) -> void:
	begin(at, turn, look)
	var b := block(Vector3.ZERO, Vector3(w, h, w), .82)
	door(b, 0, 0., 1.1, 2.2)
	for side in 4:
		for j in 2:
			if side == 0 and j == 0:
				continue
			window(b, side, 0., h * (.30 + .30 * j), .55, 1.1)
		for y: float in [h * .22, h * .52, h * .82]:
			art.box(on(b, side, 0, y, -.02), Vector3(w * lerpf(1., .82, y / h) + .08, .30, .10), _look[2], side * PI / 2)
			for i in 6:
				art.box(on(b, side, (i - 2.5) * w * .155, y, .04), Vector3(.17, .17, .05), _look[3] if i % 2 else CREAM, side * PI / 2, PI / 4)
	brick(b, 1, -w * .2, .5)
	var top := Vector3.UP * h
	for j in 3:
		art.box(top + Vector3.UP * (-.34 + j * .17), Vector3.ONE * Vector3(w * (.86 + .13 * j), .18, w * (.86 + .13 * j)), [_look[1], _look[0], CREAM][j])
	var r := w * .54
	for side in 4:
		var rot := Basis(Vector3.UP, side * PI / 2)
		art.box(top + rot * Vector3(0, .72, r), Vector3(r * 2. + .1, .09, .11), WOOD, side * PI / 2)
		for i in 7:
			art.rod(top + rot * Vector3((i - 3) * r / 3., .06, r), top + rot * Vector3((i - 3) * r / 3., .72, r), .04, .035, "a5673a", 5)
	var core := w * .27
	art.rod(top, top + Vector3.UP * 1.7, core * .72, core * .72, GLASS, 8)
	for i in 8:
		var a := TAU * i / 8.
		var o := top + Vector3(cos(a), 0, sin(a)) * core * 1.15
		art.rod(o, o + Vector3.UP * 1.75, .09, .08, CREAM, 6)
	art.rod(top + Vector3.UP * 1.7, top + Vector3.UP * 1.9, core * 1.45, core * 1.4, GOLD, 12)
	dome(top + Vector3.UP * 1.86, core * 1.22)
	done()

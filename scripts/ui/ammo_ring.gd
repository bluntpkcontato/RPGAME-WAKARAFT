extends Control
## Munição das armas de mão em volta da mira: um traço por tiro. Na recarga, um ponteiro corre o
## anel; apertar o botão direito na faixa clara termina na hora e carrega os próximos tiros.

const GameData = preload("res://scripts/game/game_data.gd")
const RADIUS := 25.0
const INK := Color(0.04, 0.03, 0.02, 0.85)
const LIT := Color("#f6ecd6")
const HOT := Color("#ffb443")
const EMPTY := Color(0.62, 0.58, 0.5, 0.4)
const TOP := -PI * 0.5

var _player: Node
var _glow := 0.0        # brilho do acerto
var _fade := 1.0
var _seen := ""


func _init() -> void:
	name = "AmmoRing"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## Chamado todo quadro pelo HUD. `at` = ponto da mira na tela.
func follow(player: Node, at: Vector2, unit: float, delta: float) -> void:
	_player = player
	visible = true
	scale = Vector2.ONE * unit
	position = at
	if bool(player.get("reload_hit")):
		player.set("reload_hit", false)
		_glow = 1.0
	_glow = maxf(0.0, _glow - delta * 2.2)
	var busy: bool = float(player.get("reload_left")) > 0.0 or int(player.get("ammo")) < int(player.get("ammo_max")) or int(player.get("hot_shots")) > 0
	_fade = move_toward(_fade, 1.0 if busy else 0.45, delta * 2.0)
	modulate.a = _fade
	var now := "%d/%d/%d/%.3f/%.2f/%s" % [player.get("ammo"), player.get("ammo_max"), player.get("hot_shots"), player.get("reload_left"), _glow, player.get("reload_missed")]
	if now != _seen:
		_seen = now
		queue_redraw()


func _arc(a: float, b: float, width: float, color: Color, radius := RADIUS) -> void:
	draw_arc(Vector2.ZERO, radius, a, b, maxi(4, int(absf(b - a) * 14.0)), color, width, true)


func _draw() -> void:
	if not is_instance_valid(_player):
		return
	var left: float = _player.get("reload_left")
	if left > 0.0:
		var done := 1.0 - left / GameData.RELOAD_SECONDS
		var missed: bool = _player.get("reload_missed")
		_arc(0.0, TAU, 8.0, INK)
		_arc(0.0, TAU, 4.0, Color(EMPTY, 0.55))
		_arc(TOP, TOP + TAU * done, 4.0, Color(LIT, 0.55))
		_arc(TOP + TAU * GameData.RELOAD_ZONE[0], TOP + TAU * GameData.RELOAD_ZONE[1], 8.0, EMPTY if missed else HOT)
		var way := Vector2.from_angle(TOP + TAU * done)
		draw_line(way * (RADIUS - 9.0), way * (RADIUS + 9.0), INK, 6.5, true)
		draw_line(way * (RADIUS - 8.0), way * (RADIUS + 8.0), Color.WHITE, 3.0, true)
		return
	var most: int = maxi(int(_player.get("ammo_max")), 1)
	var ammo: int = _player.get("ammo")
	var hot: int = _player.get("hot_shots")
	var slice := TAU / most
	for i in most:
		var a := TOP + slice * i + 0.07
		var b := TOP + slice * (i + 1) - 0.07
		var full := i < ammo
		_arc(a - 0.03, b + 0.03, 7.0, INK if full else Color(INK, 0.4))
		# os carregados são os próximos a sair
		_arc(a, b, 4.0, EMPTY if not full else HOT if i >= ammo - hot else LIT)
	if _glow > 0.0:
		_arc(0.0, TAU, 3.0, Color(HOT, _glow), RADIUS + 10.0 * (1.0 - _glow) + 4.0)

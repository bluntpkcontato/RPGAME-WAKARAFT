extends Control
## Mapa do mundo (tecla M): a vista de satélite de onde o herói está (Ermo, Terras
## Nevadas ou Azhar), norte para cima, com os lugares, as missões e os jogadores.
## Roda do mouse aproxima, arrastar move, clicar numa missão do painel leva até ela,
## Espaço volta ao herói, M ou Esc fecha. As fotos: tests/bake_satellite_map.gd.

const CaveMaps = preload("res://scripts/world/cave_maps.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Territories = preload("res://scripts/game/territories.gd")
const FastTravel = preload("res://scripts/game/fast_travel.gd")
const SatMap = preload("res://scripts/ui/satellite_map.gd")
const Icons = preload("res://scripts/ui/map_icons.gd")

const ZOOM_MIN := 1.0
const ZOOM_MAX := 6.0
const REDRAW_INTERVAL := 0.05
const SIDE := 244.0          # largura do painel
const GAP := 22.0
const PLAYER_COLORS: Array[Color] = [
	Color(0.24, 0.65, 1.0), Color(0.26, 0.85, 0.52), Color(0.98, 0.64, 0.22), Color(0.88, 0.38, 0.78),
]
const INK := Color(0.05, 0.04, 0.035, 0.92)
const GOLD := Color("#ffd24a")
const ELF := Color("#3ce89e")
const HELD := Color("#f2604c")
const WON := Color("#7fd07c")
const RIFT := Color("#c98bff")
## Um marco de viagem a menos disto de um lugar vira só a marquinha azul dele.
const SAME_PLACE := 32.0

var _player: Node3D
var _director: Node
var _zoom := 1.0
var _pan := Vector2.ZERO          # deslocamento em metros do centro do mundo
var _dragging := false
# Moldura deste desenho: retângulo do mapa na tela e pixels por metro.
var _frame := Rect2()
var _ppm := 1.0
# Mapa aberto: o Ermo ou as Terras Nevadas (onde o herói estiver).
var _snow := false
var _desert := false
var _lo := GameData.WORLD_MIN
var _hi := GameData.WORLD_MAX
var _title_font: Font
var _label_font: Font
var _wood_frame: StyleBoxTexture
var _taken: Array[Rect2] = []      # espaço já ocupado por ícones e nomes neste desenho
var _marks: Array[Dictionary] = [] # lugares deste desenho, do mais ao menos importante
var _hover := Vector2.INF
var _redraw_timer := 0.0
var _buttons: Array = []           # [retângulo, ação] do painel e dos botões de zoom


func _ready() -> void:
	name = "WorldMap"
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # relevo suave ao aproximar
	_title_font = UiTheme.title_font()
	_label_font = UiTheme.label_font()
	_wood_frame = UiTheme.woodland_panel()


## `focus`: abre centrado neste ponto do mundo em vez de no herói.
func open_for(player: Node3D, director: Node, focus := Vector3.INF) -> void:
	_player = player
	_director = director
	_snow = GameData.SnowMap.holds(focus.z if focus.is_finite() else player.global_position.z)
	_desert = GameData.Desert.holds(focus.x if focus.is_finite() else player.global_position.x)
	var area: Rect2 = GameData.Desert.AREA if _desert else (SatMap.SNOW_AREA if _snow else SatMap.AREA)
	_lo = area.position
	_hi = area.end
	_fit_screen()
	# Abre com o mundo enchendo a janela de lado a lado, centrado no herói.
	_zoom = 1.0
	_update_frame()
	_zoom = clampf(_frame.size.x / (area.size.x * _ppm), 1.0, 2.6)
	_center_on(focus if focus.is_finite() else CaveMaps.surface_proxy(player.global_position))
	_player.set("inventory_open", true)
	show()
	_clamp_pan()
	queue_redraw()


func close_map() -> void:
	if is_instance_valid(_player):
		_player.set("inventory_open", false)
	_player = null
	_dragging = false
	_hover = Vector2.INF
	hide()


func _process(delta: float) -> void:
	if not visible:
		return
	if not is_instance_valid(_player) or _director == null or not bool(_director.call("is_running")):
		close_map()
		return
	_fit_screen()
	# Parado, 20 desenhos por segundo bastam; mouse e zoom redesenham na hora.
	_redraw_timer -= delta
	if _redraw_timer <= 0.0:
		_redraw_timer = REDRAW_INTERVAL
		queue_redraw()


## O HUD não tem tamanho próprio: o mapa ocupa a tela inteira sozinho.
func _fit_screen() -> void:
	var screen := get_viewport_rect().size
	if size != screen or global_position != Vector2.ZERO:
		global_position = Vector2.ZERO
		size = screen


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("map") or event.is_action_pressed("room_menu") or event.is_action_pressed("inventory"):
		close_map()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_SPACE and is_instance_valid(_player):
		_center_on(CaveMaps.surface_proxy(_player.global_position))
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	_redraw_timer = 0.0
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and mb.pressed:
			_zoom_at(mb.position, 1.18 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.18)
			accept_event()
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				for entry: Array in _buttons:
					if (entry[0] as Rect2).has_point(mb.position):
						(entry[1] as Callable).call()
						accept_event()
						return
			_dragging = mb.pressed and _frame.has_point(mb.position)
			accept_event()
	elif event is InputEventMouseMotion:
		_hover = (event as InputEventMouseMotion).position
		if not _dragging:
			return
		_pan -= (event as InputEventMouseMotion).relative / _ppm
		_clamp_pan()
		accept_event()


## Aproxima mantendo o ponto sob `at` no lugar.
func _zoom_at(at: Vector2, by: float) -> void:
	var before := _to_world(at)
	_zoom = clampf(_zoom * by, ZOOM_MIN, ZOOM_MAX)
	_update_frame()
	_pan += before - _to_world(at)
	_clamp_pan()


func _center_on(pos: Vector3) -> void:
	_pan = Vector2(pos.x, pos.z) - (_lo + _hi) * 0.5
	_redraw_timer = 0.0
	_update_frame()
	_clamp_pan()


# --- Projeção -------------------------------------------------------------------------

func _world_size() -> Vector2:
	return _hi - _lo


## Janela do mapa, ao lado do painel. Zoom 1 = o mundo inteiro cabe nela.
func _update_frame() -> void:
	var left := GAP + SIDE + GAP
	_frame = Rect2(left, GAP, maxf(size.x - left - GAP, 64.0), maxf(size.y - GAP * 2.0, 64.0))
	var ws := _world_size()
	_ppm = minf(_frame.size.x / ws.x, _frame.size.y / ws.y) * _zoom


func _to_screen(pos: Vector3) -> Vector2:
	var world_mid := (_lo + _hi) * 0.5
	return _frame.get_center() + (Vector2(pos.x, pos.z) - world_mid - _pan) * _ppm


func _to_world(screen: Vector2) -> Vector2:
	var world_mid := (_lo + _hi) * 0.5
	return (screen - _frame.get_center()) / _ppm + world_mid + _pan


func _clamp_pan() -> void:
	# Com zoom, o mapa pode andar até a borda do mundo ficar na borda da moldura.
	var half_view := _frame.size / maxf(_ppm, 0.0001) * 0.5
	var half_world := _world_size() * 0.5
	var room := (half_world - half_view).max(Vector2.ZERO)
	_pan = _pan.clamp(-room, room)


# --- Desenho --------------------------------------------------------------------------

func _draw() -> void:
	_update_frame()
	_clamp_pan()
	_taken.clear()
	_marks.clear()
	_buttons.clear()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.018, 0.88))
	if _wood_frame != null:
		draw_style_box(_wood_frame, _frame.grow(13))
	draw_rect(_frame, Color("#141c22"))
	_draw_ground()
	_collect_places()
	if not _desert and not _snow:
		_collect_ermo()
	_draw_marks()
	_draw_rifts()
	_draw_quests()
	_draw_players()
	_draw_names()
	_draw_glass()
	_draw_compass()
	_draw_scale()
	_draw_zoom_buttons()
	_draw_panel()


## A foto, só dentro da janela.
func _draw_ground() -> void:
	var sat := SatMap.texture(_snow, _desert)
	var full := Rect2(_to_screen(Vector3(_lo.x, 0, _lo.y)), _world_size() * _ppm)
	var seen := full.intersection(_frame)
	if sat == null or not seen.has_area():
		return
	var k := sat.get_size() / full.size
	draw_texture_rect_region(sat, seen, Rect2((seen.position - full.position) * k, seen.size * k))


## Sombra por dentro da moldura.
func _draw_glass() -> void:
	var dark := Color(0, 0, 0, 0.42)
	var none := Color(0, 0, 0, 0)
	var a := _frame.position
	var b := _frame.end
	var w := 34.0
	draw_polygon([a, Vector2(b.x, a.y), Vector2(b.x, a.y + w), Vector2(a.x, a.y + w)], [dark, dark, none, none])
	draw_polygon([Vector2(a.x, b.y), b, Vector2(b.x, b.y - w), Vector2(a.x, b.y - w)], [dark, dark, none, none])
	draw_polygon([a, Vector2(a.x, b.y), Vector2(a.x + w, b.y), Vector2(a.x + w, a.y)], [dark, dark, none, none])
	draw_polygon([Vector2(b.x, a.y), b, Vector2(b.x - w, b.y), Vector2(b.x - w, a.y)], [dark, dark, none, none])
	draw_rect(_frame, Color(UiTheme.PARCHMENT, 0.5), false, 1.0)


func _inside(p: Vector2, margin := 0.0) -> bool:
	return _frame.grow(-margin).has_point(p)


# --- Lugares --------------------------------------------------------------------------

## `rank`: 3 vila, 2 lugar, 1 detalhe (o nome só aparece de perto).
func _mark(pos: Vector3, icon: String, color: Color, rank: int, text: String, tint := UiTheme.BONE) -> void:
	_marks.append({"pos": pos, "icon": icon, "color": color, "rank": rank, "text": text, "tint": tint, "stone": Color.TRANSPARENT})


func _collect_places() -> void:
	var list: Dictionary = GameData.Desert.PLACES if _desert else (GameData.SnowMap.PLACES if _snow else GameData.MAP_LANDMARKS)
	for place: String in list:
		var look := Icons.of(place)
		if int(look[2]) == 0:
			continue
		var text := place.get_slice(" / ", 0)
		var color: Color = look[1]
		if text.begins_with("Portão do Sol") and not _desert:
			text = "Portão do Sol · Azhar"
		elif text.begins_with("Passagem"):
			var open := _director != null and (bool(_director.call("is_north_pass_open")) or _is_gm())
			color = Icons.ICE if open else Color("#ff7242")
			text += " (aberta)" if open else " (selada)"
		_mark(list[place], look[0], color, look[2], text, Color("#ffe2a0") if int(look[2]) == 3 else UiTheme.BONE)
	# Marcos de viagem: azul descoberto, cinza por descobrir.
	var travel := get_tree().get_first_node_in_group("fast_travel")
	for id: String in FastTravel.POINTS:
		var at: Vector3 = FastTravel.POINTS[id]["pos"]
		if at.x < _lo.x or at.x > _hi.x or at.z < _lo.y or at.z > _hi.y:
			continue
		var stone := Icons.TRAVEL if _is_gm() or (travel != null and (travel.get("unlocked") as Dictionary).has(id)) else Color("#9aa0a4")
		var host := {}
		var best := SAME_PLACE
		for mark in _marks:
			var away := Vector2(mark["pos"].x - at.x, mark["pos"].z - at.z).length()
			if away < best:
				best = away
				host = mark
		if host.is_empty():
			var text := str(FastTravel.POINTS[id]["name"]).get_slice(" / ", 0)
			var look := Icons.of(text)
			_mark(at, look[0], look[1], look[2], text, Color("#ffe2a0") if int(look[2]) == 3 else UiTheme.BONE)
			host = _marks[-1]
		host["stone"] = stone


func _is_gm() -> bool:
	return _director != null and multiplayer.has_multiplayer_peer() and bool(_director.call("is_gm_account", multiplayer.get_unique_id()))


## Só no Ermo: fogueira, formações de escalar, territórios e o elfo viajante.
func _collect_ermo() -> void:
	_mark(GameData.HEARTH_POS, "fire", Color("#ffa63d"), 3, "Acampamento", Color("#ffd9a0"))
	for climb: Dictionary in WorldTerrain.CLIMB_FORMATIONS:
		_mark(Vector3(climb["center"].x, 0, climb["center"].y), "peaks", UiTheme.ASH, 1, str(climb["name_pt"]), UiTheme.TEXT_DIM)
	for elf: Node3D in get_tree().get_nodes_in_group("traveling_elf"):
		_mark(elf.global_position, "bag", ELF, 3, str(elf.get("display_name")).get_slice(" / ", 0).get_slice(",", 0), Color("#a8f7d0"))
	var terr: Node = _director.get("territories") if _director != null else null
	if terr == null:
		return
	var quests: Node = _director.get("quests")
	var rescuing: bool = quests != null and int(quests.get("captain")) == 1
	for id: String in Territories.CAMPS:
		var camp: Dictionary = Territories.CAMPS[id]
		var st := str(terr.call("status", id))
		var color := HELD if st == "held" else WON if st == "cleared" else UiTheme.ASH
		var text := "%s · nv %d" % [camp["name"], int(camp["level"])]
		var cages := (camp.get("cages", []) as Array).size()
		if rescuing and cages > 0:
			var freed := 0
			for i in cages:
				if bool(terr.call("is_freed", id, i)):
					freed += 1
			text += " · jaulas %d/%d" % [freed, cages]
		_mark(camp["pos"], "swords" if st == "held" else "flag", color, 2, text, color.lerp(Color.WHITE, 0.45))


## Do mais ao menos importante: quem ficaria por cima de outro ícone espera o zoom.
func _draw_marks() -> void:
	_marks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["rank"] > b["rank"])
	var shown: Array[Dictionary] = []
	for mark in _marks:
		var at := _to_screen(mark["pos"])
		var r: float = [0.0, 9.0, 11.5, 14.0][mark["rank"]]
		if not _inside(at, r + 2.0) or shown.any(func(o: Dictionary) -> bool: return (o["at"] as Vector2).distance_to(at) < (float(o["r"]) + r) * 0.86):
			continue
		mark["at"] = at
		mark["r"] = r
		shown.append(mark)
	_marks = shown
	for i in range(_marks.size() - 1, -1, -1):
		var mark := _marks[i]
		var at: Vector2 = mark["at"]
		var r: float = mark["r"]
		Icons.medal(self, at, mark["icon"], r, mark["color"], _is_hovered(mark))
		var stone: Color = mark["stone"]
		if stone.a > 0.0:
			_diamond(at + Vector2(r, r) * 0.74, 5.0, stone)
		_taken.append(Rect2(at - Vector2.ONE * r, Vector2.ONE * r * 2.0))


func _is_hovered(mark: Dictionary) -> bool:
	return not _dragging and _hover.distance_to(mark["at"]) <= float(mark["r"]) + 3.0


## Nomes por último, os importantes primeiro. O que está sob o mouse sempre aparece.
func _draw_names() -> void:
	var hovered := {}
	for mark in _marks:
		if _is_hovered(mark):
			hovered = mark
			continue
		if mark["rank"] == 1 and _ppm < 2.6:
			continue
		var big: bool = mark["rank"] == 3
		_name_near(mark["at"], mark["r"], mark["text"], 16 if big else 13, mark["tint"], big)
	if hovered.is_empty():
		return
	var text: String = hovered["text"]
	var w := _label_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 20.0
	var at: Vector2 = hovered["at"] + Vector2(-w * 0.5, float(hovered["r"]) + 7.0)
	at.x = clampf(at.x, _frame.position.x + 4.0, _frame.end.x - w - 4.0)
	if at.y + 26.0 > _frame.end.y:
		at.y = hovered["at"].y - float(hovered["r"]) - 33.0
	draw_style_box(UiTheme.panel(Color(UiTheme.CHARCOAL, 0.96), Color(hovered["color"], 0.8)), Rect2(at, Vector2(w, 26)))
	draw_string(_label_font, at + Vector2(10, 18), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiTheme.BONE)


## Procura um canto livre em volta do ícone; sem lugar, o nome espera o zoom.
func _name_near(at: Vector2, r: float, text: String, font_size: int, color: Color, title := false) -> bool:
	var font := _title_font if title else _label_font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var h := font_size * 0.78
	for spot: Vector2 in [Vector2(-w * 0.5, r + 5.0 + h), Vector2(-w * 0.5, -r - 7.0), Vector2(r + 6.0, h * 0.5), Vector2(-r - 6.0 - w, h * 0.5)]:
		var pos := at + spot
		var bounds := Rect2(pos - Vector2(2, h + 2), Vector2(w + 4, h + 6))
		if not _frame.grow(-3).encloses(bounds) or _taken.any(func(o: Rect2) -> bool: return bounds.intersects(o)):
			continue
		_taken.append(bounds)
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color(0.03, 0.03, 0.025, 0.88))
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		return true
	return false


func _draw_rifts() -> void:
	if _director == null or _snow or _desert or not str(_director.get("phase")) in ["dusk", "night"]:
		return
	for pos: Vector3 in _director.call("rift_positions"):
		var at := _to_screen(pos)
		if _inside(at, 8.0):
			draw_circle(at, 11.0 + _pulse() * 2.5, Color(RIFT, 0.28), true, -1.0, true)
			_diamond(at, 6.5, RIFT)


# --- Missões e jogadores --------------------------------------------------------------

func _quests() -> Array:
	var journal := get_tree().get_first_node_in_group("journal")
	if journal == null:
		return []
	var out := []
	var now: Dictionary = journal.get("followed")
	if (now.get("pos", Vector3.INF) as Vector3).is_finite():
		out.append([now, GOLD])
	for other: Dictionary in journal.get("others"):
		if (other["pos"] as Vector3).is_finite():
			out.append([other, WON if other["stage"] == 2 else Color("#d8d3c4")])
	return out


## Alfinetes com a ponta no lugar certo; a missão seguida é a maior e pulsa.
func _draw_quests() -> void:
	var list := _quests()
	for i in range(list.size() - 1, -1, -1):
		var quest: Dictionary = list[i][0]
		var color: Color = list[i][1]
		var tip := _to_screen(quest["pos"])
		if not _inside(tip, 3.0):
			continue
		var k := 1.3 if color == GOLD else 0.9
		var top := tip - Vector2(0, 21.0 * k)
		if color == GOLD:
			draw_arc(tip, 7.0 + _pulse() * 7.0, 0.0, TAU, 32, Color(GOLD, 0.85 - _pulse() * 0.6), 2.0, true)
		_pin(tip, k, INK, 1.8)
		_pin(tip, k, color, 0.0)
		draw_rect(Rect2(top + Vector2(-1.4, -6.0) * k, Vector2(2.8, 7.6) * k), INK)
		draw_circle(top + Vector2(0, 5.0) * k, 1.7 * k, INK, true, -1.0, true)
		_taken.append(Rect2(top - Vector2.ONE * 10.0 * k, Vector2(20.0, 31.0) * k))
		if i == 0 and color == GOLD:
			_name_near(top, 10.0 * k, str(quest["title"]), 15, GOLD)


func _pin(tip: Vector2, k: float, color: Color, grow: float) -> void:
	var top := tip - Vector2(0, 21.0 * k)
	draw_circle(top, 10.0 * k + grow, color, true, -1.0, true)
	draw_colored_polygon(PackedVector2Array([top + Vector2(-8.6 * k - grow, 5.0 * k), top + Vector2(8.6 * k + grow, 5.0 * k), tip + Vector2(0, grow * 1.6)]), color)


func _draw_players() -> void:
	var list := get_tree().get_nodes_in_group("players")
	list.sort_custom(func(a: Node, b: Node) -> bool: return not a.is_multiplayer_authority() and b.is_multiplayer_authority())
	for player: Node in list:
		if not (player is Node3D):
			continue
		var color := PLAYER_COLORS[clampi(int(player.get("player_slot")), 0, PLAYER_COLORS.size() - 1)]
		var p := _to_screen(CaveMaps.surface_proxy((player as Node3D).global_position))
		if not _inside(p, 2.0):
			continue
		var facing := Vector3.FORWARD
		if player.has_method("_facing"):
			facing = player.call("_facing")
		var dir := Vector2(facing.x, facing.z)
		dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.UP
		var side := dir.orthogonal()
		var me := player.is_multiplayer_authority()
		var s := 1.9 if me else 1.45
		if me:
			draw_circle(p, 17.0 + _pulse() * 5.0, Color(color, 0.30 - _pulse() * 0.16), true, -1.0, true)
		var arrow := PackedVector2Array([p + dir * 7.6 * s, p - dir * 5.0 * s + side * 5.4 * s, p - dir * 2.2 * s, p - dir * 5.0 * s - side * 5.4 * s])
		var line := arrow.duplicate()
		line.append(arrow[0])
		draw_polyline(line, INK, 6.0, true)
		draw_colored_polygon(arrow, color)
		draw_polyline(line, Color.WHITE, 2.0, true)
		_taken.append(Rect2(p - Vector2.ONE * 12.0, Vector2.ONE * 24.0))
		_name_near(p, 13.0, "Você" if me else str(player.get("display_name")), 14, color.lerp(Color.WHITE, 0.6))


# --- Moldura e painel -----------------------------------------------------------------

func _draw_compass() -> void:
	var c := Vector2(_frame.end.x - 42, _frame.position.y + 44)
	draw_circle(c, 27.0, Color(UiTheme.CHARCOAL, 0.86), true, -1.0, true)
	draw_arc(c, 26.0, 0.0, TAU, 48, Color(UiTheme.PARCHMENT, 0.75), 1.4, true)
	for i in 8:
		var way := Vector2.UP.rotated(TAU * i / 8.0)
		draw_line(c + way * 22.0, c + way * (24.5 if i % 2 else 26.0), Color(UiTheme.PARCHMENT, 0.7), 1.2, true)
	for i in 4:
		var way := Vector2.UP.rotated(TAU * i / 4.0)
		var side := way.orthogonal() * 4.2
		var long := 12.0 if i == 0 else 16.0
		draw_colored_polygon(PackedVector2Array([c, c + way * 4.2 + side, c + way * long]), UiTheme.DANGER if i == 0 else UiTheme.BONE)
		draw_colored_polygon(PackedVector2Array([c, c + way * long, c + way * 4.2 - side]), (UiTheme.DANGER if i == 0 else UiTheme.BONE).darkened(0.38))
	_text(c + Vector2(0, -17.0), "N", 12, UiTheme.BONE)


func _draw_scale() -> void:
	var metres := 200.0
	for step: float in [100.0, 50.0, 20.0, 10.0]:
		if metres * _ppm > 170.0:
			metres = step
	var a := Vector2(_frame.position.x + 18, _frame.end.y - 18)
	var b := a + Vector2(metres * _ppm, 0)
	for pass_i in 2:
		var color := INK if pass_i == 0 else UiTheme.BONE
		var w := 5.0 if pass_i == 0 else 2.0
		draw_line(a, b, color, w)
		draw_line(a - Vector2(0, 5), a + Vector2(0, 1), color, w)
		draw_line(b - Vector2(0, 5), b + Vector2(0, 1), color, w)
	_text((a + b) * 0.5 - Vector2(0, 11), "%d m" % int(metres), 12, UiTheme.BONE)


func _draw_zoom_buttons() -> void:
	var at := Vector2(_frame.end.x - 48, _frame.end.y - 126)
	var middle := _frame.get_center()
	for entry: Array in [["+", _zoom_at.bind(middle, 1.4)], ["-", _zoom_at.bind(middle, 1.0 / 1.4)], ["o", func() -> void: _center_on(CaveMaps.surface_proxy(_player.global_position))]]:
		var box := Rect2(at, Vector2(34, 34))
		var lit := box.has_point(_hover)
		draw_style_box(UiTheme.panel(UiTheme.GRAPHITE_RAISED if lit else Color(UiTheme.CHARCOAL, 0.92), Color(UiTheme.PARCHMENT, 0.8 if lit else 0.45)), box)
		var c := box.get_center()
		if entry[0] == "o":
			draw_arc(c, 7.0, 0.0, TAU, 28, UiTheme.BONE, 1.8, true)
			draw_circle(c, 2.4, UiTheme.BONE, true, -1.0, true)
			for i in 4:
				var way := Vector2.UP.rotated(TAU * i / 4.0)
				draw_line(c + way * 6.0, c + way * 11.0, UiTheme.BONE, 1.8, true)
		else:
			draw_rect(Rect2(c - Vector2(7, 1.1), Vector2(14, 2.2)), UiTheme.BONE)
			if entry[0] == "+":
				draw_rect(Rect2(c - Vector2(1.1, 7), Vector2(2.2, 14)), UiTheme.BONE)
		_buttons.append([box, entry[1]])
		at.y += 38.0


func _draw_panel() -> void:
	var box := Rect2(GAP, GAP, SIDE, _frame.size.y)
	if _wood_frame != null:
		draw_style_box(_wood_frame, box.grow(13))
	var x := box.position.x + 14.0
	var right := box.end.x - 14.0
	var y := box.position.y + 40.0
	var heading := "Deserto de Azhar" if _desert else ("Terras Nevadas" if _snow else "Ermo")
	var big := 27
	while big > 16 and _title_font.get_string_size(heading, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > right - x:
		big -= 1
	draw_string(_title_font, Vector2(x, y), heading, HORIZONTAL_ALIGNMENT_LEFT, -1, big, UiTheme.BONE)
	y += 14.0
	draw_rect(Rect2(x, y, right - x, 1.0), Color(UiTheme.PARCHMENT, 0.45))
	y += 26.0
	var here := CaveMaps.surface_proxy(_player.global_position) if is_instance_valid(_player) else Vector3.ZERO
	var list := _quests()
	y = _section("MISSÕES", x, y)
	if list.is_empty():
		draw_string(_label_font, Vector2(x, y), "Nenhuma missão com lugar marcado", HORIZONTAL_ALIGNMENT_LEFT, right - x, 13, UiTheme.TEXT_MUTED)
		y += 24.0
	for entry: Array in list.slice(0, 6):
		var quest: Dictionary = entry[0]
		var row := Rect2(x - 6, y - 16, right - x + 12, 25)
		var there := _to_screen(quest["pos"])
		if row.has_point(_hover):
			draw_rect(row, Color(UiTheme.PARCHMENT, 0.13))
			if _inside(there):
				draw_arc(there, 16.0, 0.0, TAU, 32, entry[1], 2.0, true)
		_diamond(Vector2(x + 5, y - 4), 5.0, entry[1])
		var far := "%d m" % roundi(Vector2(quest["pos"].x - here.x, quest["pos"].z - here.z).length())
		var fw := _label_font.get_string_size(far, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		draw_string(_label_font, Vector2(right - fw, y), far, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UiTheme.TEXT_MUTED)
		var room := right - x - fw - 26.0
		draw_string(_label_font, Vector2(x + 18, y), _shorten(str(quest["title"]), room, 14), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, entry[1])
		_buttons.append([row, _center_on.bind(quest["pos"])])
		y += 26.0
	y = _section("LEGENDA", x, y + 12.0)
	var legend := [["village", Icons.TOWN, "Vila ou povoado"], ["cave", Icons.DANGER, "Lugar perigoso"], ["ruins", Icons.WILD, "Lugar para explorar"]]
	if not _snow and not _desert:
		legend.append_array([["swords", HELD, "Território inimigo"], ["flag", WON, "Conquistado"], ["fire", Color("#ffa63d"), "Acampamento"], ["bag", ELF, "Elfo viajante"]])
	for item: Array in legend:
		Icons.medal(self, Vector2(x + 10, y - 4), item[0], 10.0, item[1])
		draw_string(_label_font, Vector2(x + 30, y), item[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiTheme.TEXT_DIM)
		y += 27.0
	if not _desert:
		var stones := [[Icons.TRAVEL, "Marco de viagem ativo"], [Color("#9aa0a4"), "Marco por descobrir"]]
		if not _snow and _director != null and str(_director.get("phase")) in ["dusk", "night"]:
			stones.append([RIFT, "Fenda aberta"])
		for item: Array in stones:
			_diamond(Vector2(x + 10, y - 4), 6.0, item[0])
			draw_string(_label_font, Vector2(x + 30, y), item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiTheme.TEXT_DIM)
			y += 24.0
	y = box.end.y - 66.0
	draw_rect(Rect2(x, y - 20, right - x, 1.0), Color(UiTheme.PARCHMENT, 0.25))
	for line: Array in [["Roda", "zoom"], ["Arrastar", "mover"], ["Espaço", "voltar a você"], ["M / Esc", "fechar"]]:
		draw_string(_label_font, Vector2(x, y), line[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiTheme.PARCHMENT)
		draw_string(_label_font, Vector2(x + 78, y), line[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiTheme.TEXT_MUTED)
		y += 18.0


func _section(title: String, x: float, y: float) -> float:
	draw_string(_label_font, Vector2(x, y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UiTheme.OCHRE)
	return y + 25.0


func _shorten(text: String, room: float, font_size: int) -> String:
	if _label_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= room:
		return text
	while text.length() > 1 and _label_font.get_string_size(text + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > room:
		text = text.left(-1)
	return text.strip_edges() + "…"


# --- Peças ----------------------------------------------------------------------------

func _pulse() -> float:
	return 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.005)


func _diamond(at: Vector2, r: float, color: Color) -> void:
	for step: Array in [[r + 1.9, INK], [r, color]]:
		var k: float = step[0]
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, -k), at + Vector2(k, 0), at + Vector2(0, k), at + Vector2(-k, 0)]), step[1])


func _text(at: Vector2, text: String, font_size: int, color: Color) -> void:
	var w := _label_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pos := at + Vector2(-w * 0.5, (_label_font.get_ascent(font_size) - _label_font.get_descent(font_size)) * 0.5)
	draw_string_outline(_label_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, INK)
	draw_string(_label_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

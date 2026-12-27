extends Control
class_name Minimap
## Minimapa redondo, centrado no herói e girado com a câmera: para cima no mapa
## é para cima na tela. O fundo é a foto do mundo (shaders/minimap_ground).
## Por cima vai só o que ajuda a decidir: missão, inimigos, grupo, fogueira,
## marcos de viagem e minério raro. O nome do lugar fica na plaquinha de baixo;
## o que está longe vira uma ficha na borda, apontando a direção.

const GameData = preload("res://scripts/game/game_data.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const CaveMaps = preload("res://scripts/world/cave_maps.gd")
const SatMap = preload("res://scripts/ui/satellite_map.gd")
const FastTravel = preload("res://scripts/game/fast_travel.gd")
const Icons = preload("res://scripts/ui/map_icons.gd")
const GROUND_SHADER = preload("res://shaders/minimap_ground.gdshader")

## Metros do herói até a borda (na caverna, mais perto).
const VIEW_RADIUS := 52.0
const CAVE_RADIUS := 28.0
const SCAN_INTERVAL := 0.35
## Os marcadores são redesenhados 20 vezes por segundo; o fundo (só um shader)
## acompanha o herói a cada quadro.
const REDRAW_INTERVAL := 0.05
## Distância para o nome do lugar aparecer na plaquinha.
const PLACE_REACH := 42.0
const PLAYER_COLORS: Array[Color] = [
	Color(0.24, 0.65, 1.0, 1.0),
	Color(0.26, 0.85, 0.52, 1.0),
	Color(0.98, 0.64, 0.22, 1.0),
	Color(0.88, 0.38, 0.78, 1.0),
]
const INK := Color(0.05, 0.04, 0.035, 0.92)
const QUEST := Color("#ffd24a")
const FIRE := Color("#ffa63d")
const ENEMY := Color("#f2453d")
const BOSS := Color("#e04df0")
const RIFT := Color("#c98bff")
const ELF := Color("#3ce89e")
const TRAVEL := Color("#5bd6e7")
const ICE := Color("#74e4ff")
const ORE_COLORS := {"copper": Color("#e58a4a"), "iron": Color("#a9c3dc"), "crystal": Color("#8ce8ff")}
const NIGHT_BY_PHASE := {"day": 0.0, "dusk": 0.45, "night": 0.85, "dawn": 0.35}

static var _cave_plans := {}

var _director: Node
var _ground: ColorRect
var _ground_mat: ShaderMaterial
var _night := 0.0
var _scan_timer := 0.0
var _redraw_timer := 0.0
var _ores: Array = []   # [[Vector3, String], ...]
var _place := ""
var _badges: Array = []   # fichas da borda deste desenho: [posição no mapa, cor, ícone]
# Quadro deste desenho: centro e raio em pixels, pixels por metro, posição do
# herói e as direções da câmera no chão.
var _center := Vector2.ZERO
var _radius := 0.0
var _scale := 1.0
var _focus := Vector2.ZERO
var _right := Vector2(1, -1).normalized()
var _forward := Vector2(-1, -1).normalized()
var _cave := ""
var _last_ground_tex: Texture2D
var _last_ground_area := Vector4.INF
var _last_ground_void := Color(-1, -1, -1, -1)
var _last_ground_soften := -1.0
var _last_ground_rect := Rect2()


func _ready() -> void:
	custom_minimum_size = Vector2(168, 168)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # figuras pequenas sem serrilhado
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ground_mat = ShaderMaterial.new()
	_ground_mat.shader = GROUND_SHADER
	_ground = ColorRect.new()
	_ground.material = _ground_mat
	_ground.show_behind_parent = true
	_ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ground)


func _process(delta: float) -> void:
	if not visible:
		return
	if _director == null:
		_director = get_tree().get_first_node_in_group("director")
	_update_frame()
	_update_ground(delta)
	_scan_timer -= delta
	if _scan_timer <= 0.0:
		_scan_timer = SCAN_INTERVAL
		_scan()
	_redraw_timer -= delta
	if _redraw_timer <= 0.0:
		_redraw_timer = REDRAW_INTERVAL
		queue_redraw()


## Map point of a world position (may fall outside the circle).
func _to_map(pos: Vector3) -> Vector2:
	var rel := Vector2(pos.x, pos.z) - _focus
	return _center + Vector2(rel.dot(_right), -rel.dot(_forward)) * _scale


func _inside(p: Vector2, margin := 0.0) -> bool:
	return p.distance_to(_center) <= _radius - margin


func _update_frame() -> void:
	_center = size * 0.5
	_radius = minf(size.x, size.y) * 0.5 - 10.0
	var me := _local_player()
	if me != null:
		_focus = Vector2(me.global_position.x, me.global_position.z)
	_cave = CaveMaps.cave_at(Vector3(_focus.x, 0, _focus.y))
	_scale = _radius / _reach()
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var r := Vector2(cam.global_basis.x.x, cam.global_basis.x.z)
		var f := Vector2(-cam.global_basis.z.x, -cam.global_basis.z.z)
		if r.length_squared() > 0.0001 and f.length_squared() > 0.0001:
			_right = r.normalized()
			_forward = f.normalized()


func _reach() -> float:
	return VIEW_RADIUS if _cave.is_empty() else CAVE_RADIUS


# --- Fundo ----------------------------------------------------------------------------

func _update_ground(delta: float) -> void:
	var want_rect := Rect2(_center - Vector2.ONE * _radius, Vector2.ONE * _radius * 2.0)
	if want_rect != _last_ground_rect:
		_last_ground_rect = want_rect
		_ground.position = want_rect.position
		_ground.size = want_rect.size
	var snow := GameData.SnowMap.holds(_focus.y)
	var tex: Texture2D
	var area: Rect2
	var empty := Color("#a9c3d6") if snow else Color("#2b3529")
	var night_goal := 0.0
	if _cave.is_empty():
		var desert := GameData.Desert.holds(_focus.x)
		tex = SatMap.texture(snow,desert)
		area = GameData.Desert.AREA if desert else (SatMap.SNOW_AREA if snow else SatMap.AREA)
		if _director != null:
			night_goal = NIGHT_BY_PHASE.get(str(_director.get("phase")), 0.0)
	else:
		tex = _cave_plan(_cave)
		var cells := Vector2(CaveMaps.cols(_cave), CaveMaps.rows(_cave)) * CaveMaps.CELL
		var origin: Vector3 = CaveMaps.CAVES[_cave]["origin"]
		area = Rect2(Vector2(origin.x, origin.z) - cells * 0.5, cells)
		empty = Color("#0d0c10")
	_night = move_toward(_night, night_goal, delta * 0.4)
	if tex != _last_ground_tex:
		_last_ground_tex = tex
		_ground_mat.set_shader_parameter("ground", tex)
	var area_v := Vector4(area.position.x, area.position.y, area.size.x, area.size.y) if tex != null else Vector4(1e6, 1e6, 1.0, 1.0)
	if area_v != _last_ground_area:
		_last_ground_area = area_v
		_ground_mat.set_shader_parameter("area", area_v)
	_ground_mat.set_shader_parameter("focus", _focus)
	_ground_mat.set_shader_parameter("right_dir", _right)
	_ground_mat.set_shader_parameter("forward_dir", _forward)
	_ground_mat.set_shader_parameter("reach", _reach())
	if empty != _last_ground_void:
		_last_ground_void = empty
		_ground_mat.set_shader_parameter("void_color", empty)
	var soft := -0.35 if _cave.is_empty() else 0.0
	if soft != _last_ground_soften:
		_last_ground_soften = soft
		_ground_mat.set_shader_parameter("soften", soft)
	_ground_mat.set_shader_parameter("night", _night if _cave.is_empty() else 0.0)


## Planta da galeria: chão e água com um fio claro no pé das paredes.
static func _cave_plan(id: String) -> Texture2D:
	if _cave_plans.has(id):
		return _cave_plans[id]
	var px := 12
	var ice: bool = CaveMaps.CAVES[id].get("ice", false)
	var floor_col := Color("#7d93b8") if ice else Color("#74675a")
	var water_col := Color("#1d5c88") if ice else Color("#2f6d86")
	var edge_col := Color("#d3e4f5") if ice else Color("#c9b592")
	var img := Image.create(CaveMaps.cols(id) * px, CaveMaps.rows(id) * px, false, Image.FORMAT_RGB8)
	img.fill(Color("#0d0c10"))
	for row in CaveMaps.rows(id):
		for col in CaveMaps.cols(id):
			var mark := CaveMaps.tile(id, col, row)
			if mark == "#":
				continue
			var at := Vector2i(col, row) * px
			img.fill_rect(Rect2i(at, Vector2i(px, px)), water_col if mark == "~" else floor_col)
			for side: Array in [[-1, 0, Rect2i(0, 0, 3, px)], [1, 0, Rect2i(px - 3, 0, 3, px)], [0, -1, Rect2i(0, 0, px, 3)], [0, 1, Rect2i(0, px - 3, px, 3)]]:
				if CaveMaps.tile(id, col + int(side[0]), row + int(side[1])) == "#":
					var strip: Rect2i = side[2]
					img.fill_rect(Rect2i(at + strip.position, strip.size), edge_col)
	img.generate_mipmaps()
	_cave_plans[id] = ImageTexture.create_from_image(img)
	return _cave_plans[id]


# --- Marcadores -----------------------------------------------------------------------

func _draw() -> void:
	_update_frame()
	if _radius <= 8.0:
		return
	_badges.clear()
	_draw_rim()
	# Do menos para o mais importante; na borda, a missão escolhe o lugar primeiro.
	_quest_badge()
	if _cave.is_empty():
		_draw_places()
		_draw_ores()
		_draw_danger_zones()
		_draw_home()
		_draw_elf()
		_draw_services()
	else:
		_draw_cave_marks()
	_draw_quests()
	_draw_enemies()
	_draw_players()
	_draw_badges()
	_draw_north()
	_draw_place_name()


func _draw_rim() -> void:
	# Sombra solta e um aro de bronze: fio escuro, metal com luz em cima, fio dourado por dentro.
	for i in 4:
		draw_arc(_center + Vector2(0, 1.5), _radius + 8.0 + i * 1.3, 0.0, TAU, 96, Color(0, 0, 0, 0.24 - i * 0.055), 1.6, true)
	draw_arc(_center, _radius + 3.6, 0.0, TAU, 128, UiTheme.CHARCOAL, 8.6, true)
	var ring := PackedVector2Array()
	var metal := PackedColorArray()
	for i in 97:
		var way := Vector2.from_angle(TAU * i / 96.0)
		ring.append(_center + way * (_radius + 4.0))
		metal.append(Color("#5a4326").lerp(Color("#d9b271"), clampf(0.42 - way.y * 0.5 - way.x * 0.18, 0.0, 1.0)))
	draw_polyline_colors(ring, metal, 4.2, true)
	draw_arc(_center, _radius + 0.4, 0.0, TAU, 128, Color(UiTheme.PARCHMENT, 0.55), 1.0, true)
	# Marcas dos pontos cardeais, girando com o mapa.
	for i in range(1, 4):
		var way := _north().rotated(TAU * i / 4.0)
		draw_line(_center + way * (_radius + 1.5), _center + way * (_radius + 6.5), UiTheme.CHARCOAL, 2.6, true)


func _north() -> Vector2:
	return Vector2(-_right.y, _forward.y).normalized()


func _draw_north() -> void:
	var at := _center + _north() * (_radius + 2.0)
	draw_circle(at, 8.8, UiTheme.CHARCOAL, true, -1.0, true)
	draw_arc(at, 8.2, 0.0, TAU, 28, Color("#d9b271"), 1.4, true)
	_text(at, "N", 11, Color("#ff8a70"))


func _draw_place_name() -> void:
	if _place.is_empty():
		return
	var w := _text_width(_place, 12) + 22.0
	var plate := Rect2(_center + Vector2(-w * 0.5, _radius - 7.0), Vector2(w, 19.0))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(UiTheme.CHARCOAL, 0.95)
	box.border_color = Color("#b08d55")
	box.set_border_width_all(1)
	box.set_corner_radius_all(9)
	draw_style_box(box, plate)
	_text(plate.get_center(), _place, 12, UiTheme.BONE)


## Lugares, com a mesma figura do mapa M; a pontinha azul é marco de viagem (cinza: por descobrir).
func _draw_places() -> void:
	var spots: Array = []   # [ponto, nome, cor do marco]
	for landmark: String in _landmarks():
		spots.append([_to_map(_landmarks()[landmark]), landmark, Color.TRANSPARENT])
	var travel := get_tree().get_first_node_in_group("fast_travel")
	for id: String in FastTravel.POINTS:
		var at := _to_map(FastTravel.POINTS[id]["pos"])
		if not _inside(at, 7.0):
			continue
		var active: bool = travel != null and (travel.get("unlocked") as Dictionary).has(id)
		var col := TRAVEL if active else Color("#a9adb0")
		_diamond(at, 4.2, col)
		var host := spots.filter(func(s: Array) -> bool: return s[2] == Color.TRANSPARENT and (s[0] as Vector2).distance_to(at) < 32.0 * _scale)
		if host.is_empty() and Icons.of(FastTravel.POINTS[id]["name"])[0] != "waystone":
			spots.append([at + Vector2(0, -11), str(FastTravel.POINTS[id]["name"]), col])
	for spot: Array in spots:
		var look := Icons.of(spot[1])
		# Em cima do herói a medalha só atrapalha: o nome já está na plaquinha.
		if int(look[2]) > 0 and _inside(spot[0], 9.0) and (spot[0] as Vector2).distance_to(_center) > 20.0:
			Icons.medal(self, spot[0], look[0], 8.4 if int(look[2]) > 1 else 7.2, look[1])
	for climb: Dictionary in WorldTerrain.CLIMB_FORMATIONS:
		var at := _to_map(Vector3(climb["center"].x, 0, climb["center"].y))
		if _inside(at, 8.0):
			Icons.medal(self, at, "peaks", 7.2, UiTheme.ASH)


func _draw_ores() -> void:
	for entry: Array in _ores:
		var at := _to_map(entry[0])
		if _inside(at, 5.0):
			_diamond(at, 2.3, ORE_COLORS[entry[1]])


## Territórios (bandeirinha: vermelha do inimigo, verde conquistada, cinza saqueada) e fendas.
func _draw_danger_zones() -> void:
	if _director == null:
		return
	var terr: Node = _director.get("territories")
	if terr != null:
		for id: String in terr.CAMPS:
			var at := _to_map(terr.CAMPS[id]["pos"])
			if not _inside(at, 8.0):
				continue
			var st := str(terr.call("status", id))
			var col := ENEMY if st == "held" else Color("#6cc46a") if st == "cleared" else Color("#9a9fa3")
			Icons.medal(self, at, "swords" if st == "held" else "flag", 8.4, col)
	var phase := str(_director.get("phase"))
	var open: bool = phase in ["dusk", "night"] and (not _director.get("expedition") or not str(_director.get("raid_target")).is_empty())
	if not open and not bool(_local_perks().get("rift_sense", false)):
		return
	for pos: Vector3 in _director.call("rift_positions"):
		var at := _to_map(pos)
		if not _inside(at, 6.0):
			if open:
				_badge(at, RIFT, _diamond.bind(3.0, RIFT))
		elif open:
			draw_circle(at, 6.5 + _pulse() * 1.5, Color(RIFT, 0.28), true, -1.0, true)
			_dot(at, 3.2, RIFT)
		else:
			draw_arc(at, 4.2, 0.0, TAU, 18, Color(RIFT, 0.65), 1.4, true)


## Fogueiras, a do acampamento e, de longe, o caminho de casa.
func _draw_home() -> void:
	if _director != null:
		var fires: Dictionary = _director.get("structures")
		for id: String in fires:
			if id != "hearth" and _inside(_to_map(fires[id]["pos"]), 5.0):
				_flame(_to_map(fires[id]["pos"]), 0.75)
	if GameData.Desert.holds(_focus.x):
		var gold := Color("ffca49")
		_mark_or_badge(_to_map(GameData.Desert.GATE),gold,_exit_mark.bind(gold))
		return
	if GameData.SnowMap.holds(_focus.y):
		# Na neve, o caminho de casa é o portão.
		var gate := _to_map(GameData.SnowMap.PLACES["Portão do Degelo / Thaw Gate"])
		_mark_or_badge(gate, ICE, _exit_mark.bind(ICE))
		return
	var hearth := _to_map(GameData.HEARTH_POS)
	if _inside(hearth, 7.0):
		draw_circle(hearth, 9.0, Color(FIRE, 0.25), true, -1.0, true)
		_flame(hearth, 1.1)
	else:
		_badge(hearth, FIRE, _flame.bind(0.8))


func _draw_services() -> void:
	for npc: Node3D in get_tree().get_nodes_in_group("village_npcs"):
		var at := _to_map(npc.global_position)
		if not _inside(at, 5.0):
			continue
		match npc.get_meta("contact", ""):
			"keeper":
				Icons.medal(self, at, "chest", 7.0, Color("#ffcb58"))
			"blacksmith", "local_blacksmith":
				Icons.medal(self, at, "hammer", 7.0, Color("#ff9944"))
			"merchant", "local_merchant":
				Icons.medal(self, at, "bag", 7.0, Color("#ff7f9f"))


func _draw_elf() -> void:
	var elf: Node3D = preload("res://scripts/world/traveling_elf.gd").nearest(get_tree(), Vector3(_focus.x, 0, _focus.y))
	if elf == null:
		return
	var at := _to_map(elf.global_position)
	if _inside(at, 6.0):
		draw_circle(at, 6.0 + _pulse() * 1.6, Color(ELF, 0.25), true, -1.0, true)
		_dot(at, 3.4, ELF)
	else:
		_badge(at, ELF, _dot.bind(2.8, ELF))


## Na caverna: a saída e o baú, sempre à vista.
func _draw_cave_marks() -> void:
	var gold := Color(1.0, 0.78, 0.25)
	_mark_or_badge(_to_map(CaveMaps.spot(_cave, "C")), gold, _chest.bind(gold))
	_mark_or_badge(_to_map(CaveMaps.spot(_cave, "U")), UiTheme.BONE, _exit_mark.bind(UiTheme.BONE))


func _followed_pos() -> Vector3:
	var journal := get_tree().get_first_node_in_group("journal")
	return journal.get("followed").get("pos", Vector3.INF) if journal != null else Vector3.INF


## Missão seguida fora do mapa: ficha dourada na borda, com a distância.
func _quest_badge() -> void:
	var pos := _followed_pos()
	if not pos.is_finite() or _inside(_to_map(pos), 8.0):
		return
	_badge(_to_map(pos), QUEST, _quest_icon.bind(pos))


func _quest_icon(at: Vector2, pos: Vector3) -> void:
	_diamond(at, 3.6, QUEST)
	# Só na superfície: da caverna, a distância em linha reta não diz nada.
	if _cave.is_empty():
		var metres := "%d m" % roundi(Vector2(pos.x, pos.z).distance_to(_focus))
		var inward := (_center - at).normalized()
		_text(at + inward * (14.0 + absf(inward.x) * _text_width(metres, 11) * 0.5), metres, 11, QUEST)


## Missão seguida em dourado; as outras ativas são pontos (verde: pronta para entregar).
func _draw_quests() -> void:
	var journal := get_tree().get_first_node_in_group("journal")
	if journal == null:
		return
	for other: Dictionary in journal.get("others"):
		if (other["pos"] as Vector3).is_finite() and _inside(_to_map(other["pos"]), 6.0):
			_diamond(_to_map(other["pos"]), 3.2, UiTheme.OK.lightened(0.2) if other["stage"] == 2 else Color("#d8d3c4"))
	var pos := _followed_pos()
	if pos.is_finite() and _inside(_to_map(pos), 8.0):
		var at := _to_map(pos)
		draw_arc(at, 8.0 + _pulse() * 2.5, 0.0, TAU, 28, Color(QUEST, 0.6 - _pulse() * 0.4), 1.4, true)
		_diamond(at, 5.0, QUEST)


func _draw_enemies() -> void:
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		if not (enemy is Node3D) or not bool(enemy.call("is_alive")):
			continue
		var at := _to_map((enemy as Node3D).global_position)
		if not _inside(at, 4.0):
			continue
		if str(enemy.get("kind")) in ["troll", "cave_troll", "red_dragon", "frost_dragon", "frost_yeti"]:
			draw_arc(at, 6.6, 0.0, TAU, 24, Color(BOSS, 0.55), 1.3, true)
			_dot(at, 4.0, BOSS)
		else:
			_dot(at, 2.3, ENEMY)
		if _tracked(enemy as Node3D):
			# O patrulheiro fareja a presa por perto: anel claro que pulsa.
			draw_arc(at, 5.0 + _pulse() * 1.5, 0.0, TAU, 20, Color(0.78, 1.0, 0.62, 0.5 + _pulse() * 0.4), 1.3, true)


## Aliados na cor de cada um (longe, na borda); o herói é a seta do centro.
func _draw_players() -> void:
	var me: Node3D = null
	for player: Node in get_tree().get_nodes_in_group("players"):
		if not (player is Node3D):
			continue
		if player.is_multiplayer_authority():
			me = player as Node3D
			continue
		var pos := (player as Node3D).global_position
		# Quem está em outro lado da escada aparece na boca da caverna.
		if CaveMaps.cave_at(pos) != _cave:
			if not _cave.is_empty():
				continue
			pos = CaveMaps.surface_proxy(pos)
		var col := _player_color(player)
		var at := _to_map(pos)
		if _inside(at, 6.0):
			draw_circle(at, 5.0, INK, true, -1.0, true)
			draw_circle(at, 4.1, Color.WHITE, true, -1.0, true)
			draw_circle(at, 3.1, col, true, -1.0, true)
		else:
			_badge(at, col, _dot.bind(3.2, col))
	if me != null:
		_draw_hero(me)


func _player_color(player: Node) -> Color:
	return PLAYER_COLORS[clampi(int(player.get("player_slot")), 0, PLAYER_COLORS.size() - 1)]


## Seta para onde o herói olha, com um facho de luz que se apaga à frente.
func _draw_hero(player: Node3D) -> void:
	var facing := Vector3.FORWARD
	if player.has_method("_facing"):
		facing = player.call("_facing")
	var f := Vector2(facing.x, facing.z)
	var dir := Vector2(f.dot(_right), -f.dot(_forward))
	dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.UP
	var fan := PackedVector2Array([_center])
	var glow := PackedColorArray([Color(1, 1, 1, 0.42)])
	for i in 9:
		fan.append(_center + dir.rotated(lerpf(-0.5, 0.5, i / 8.0)) * 32.0)
		glow.append(Color(1, 1, 1, 0.0))
	draw_polygon(fan, glow)
	var side := dir.orthogonal()
	var arrow := PackedVector2Array([dir * 7.4, -dir * 5.0 + side * 5.2, -dir * 2.3, -dir * 5.0 - side * 5.2])
	for i in arrow.size():
		arrow[i] += _center
	var outline := arrow.duplicate()
	outline.append(arrow[0])
	draw_polyline(outline, INK, 4.6, true)
	draw_colored_polygon(arrow, _player_color(player))
	draw_polyline(outline, Color.WHITE, 1.5, true)


# --- Peças ----------------------------------------------------------------------------

func _pulse() -> float:
	return 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.005)


func _dot(at: Vector2, r: float, color: Color) -> void:
	draw_circle(at, r + 1.2, INK, true, -1.0, true)
	draw_circle(at, r, color, true, -1.0, true)


func _shape(at: Vector2, points: Array, color: Color) -> void:
	var pts := PackedVector2Array()
	for p: Vector2 in points:
		pts.append(at + p)
	var line := pts.duplicate()
	line.append(pts[0])
	draw_polyline(line, INK, 2.8, true)
	draw_colored_polygon(pts, color)


func _diamond(at: Vector2, r: float, color: Color) -> void:
	_shape(at, [Vector2(0, -r), Vector2(r, 0), Vector2(0, r), Vector2(-r, 0)], color)


func _flame(at: Vector2, k: float) -> void:
	_shape(at, [Vector2(0.4, -5.6) * k, Vector2(3.6, -0.6) * k, Vector2(3.4, 2.6) * k, Vector2(0, 4.6) * k,
		Vector2(-3.4, 2.6) * k, Vector2(-3.6, -0.4) * k, Vector2(-1.5, -2.0) * k], FIRE)
	draw_circle(at + Vector2(0, 1.9) * k, 1.6 * k, Color("#fff0b8"), true, -1.0, true)


## Porta em arco: saída da caverna, portão da neve.
func _exit_mark(at: Vector2, color: Color) -> void:
	_shape(at, [Vector2(-3.4, 4), Vector2(-3.4, -1.4), Vector2(-1.9, -3.8), Vector2(1.9, -3.8), Vector2(3.4, -1.4), Vector2(3.4, 4)], color)
	draw_rect(Rect2(at + Vector2(-1.3, -0.8), Vector2(2.6, 4.8)), INK)


func _chest(at: Vector2, color: Color) -> void:
	_shape(at, [Vector2(-4, -3), Vector2(4, -3), Vector2(4, 3), Vector2(-4, 3)], color)
	draw_line(at + Vector2(-3.6, -0.4), at + Vector2(3.6, -0.4), INK, 1.0)


## `icon` recebe o ponto onde desenhar.
func _mark_or_badge(p: Vector2, color: Color, icon: Callable) -> void:
	if _inside(p, 8.0):
		icon.call(p)
	else:
		_badge(p, color, icon)


## Pede uma ficha na borda para algo fora do mapa.
func _badge(p: Vector2, color: Color, icon: Callable) -> void:
	_badges.append([p, color, icon])


## Fichas por cima de tudo, com a pontinha para fora. Cada uma se afasta das
## anteriores (e do N) para não encavalar.
func _draw_badges() -> void:
	var dist := _radius - 14.0
	var gap := 19.0 / dist
	var taken: Array[float] = [_north().angle()]
	for entry: Array in _badges:
		var color: Color = entry[1]
		var wanted := ((entry[0] as Vector2) - _center).angle()
		var angle := wanted
		var best := INF
		# O lugar livre mais perto da direção certa: nela mesma ou encostado em outra ficha.
		var spots: Array[float] = [wanted]
		for t in taken:
			spots.append_array([t - gap, t + gap])
		for spot in spots:
			var off := absf(angle_difference(wanted, spot))
			if off < best and taken.all(func(t: float) -> bool: return absf(angle_difference(t, spot)) >= gap * 0.99):
				best = off
				angle = spot
		taken.append(angle)
		var dir := Vector2.from_angle(angle)
		var side := dir.orthogonal()
		var at := _center + dir * dist
		draw_colored_polygon(PackedVector2Array([at + dir * 12.5, at + dir * 6.0 + side * 5.0, at + dir * 6.0 - side * 5.0]), color)
		draw_circle(at, 8.0, Color(UiTheme.CHARCOAL, 0.94), true, -1.0, true)
		draw_arc(at, 7.8, 0.0, TAU, 28, color, 1.2, true)
		(entry[2] as Callable).call(at)


func _text_width(text: String, font_size: int) -> float:
	return UiTheme.label_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## Texto centrado em `at`, com contorno.
func _text(at: Vector2, text: String, font_size: int, color: Color) -> void:
	var font := UiTheme.label_font()
	var pos := at + Vector2(-_text_width(text, font_size) * 0.5, (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, INK)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


# --- Consultas ------------------------------------------------------------------------

func _local_player() -> Node3D:
	for player: Node in get_tree().get_nodes_in_group("players"):
		if player.is_multiplayer_authority():
			return player as Node3D
	return null


func _local_perks() -> Dictionary:
	var me := _local_player()
	return GameData.class_perks(str(me.get("class_id"))) if me != null else {}


func _tracked(enemy: Node3D) -> bool:
	var me := _local_player()
	if me == null:
		return false
	var reach := float(GameData.class_perks(str(me.get("class_id"))).get("track_radius", 0.0))
	return reach > 0.0 and enemy.global_position.distance_to(me.global_position) <= reach


func _landmarks() -> Dictionary:
	if GameData.Desert.holds(_focus.x):
		return GameData.Desert.PLACES
	return GameData.SnowMap.PLACES if GameData.SnowMap.holds(_focus.y) else GameData.MAP_LANDMARKS


## De tempos em tempos: minério raro por perto e o nome do lugar.
func _scan() -> void:
	_ores.clear()
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		var rn := node as Node3D
		if rn == null or bool(rn.get("depleted")) or not ORE_COLORS.has(str(rn.get("resource"))):
			continue
		if Vector2(rn.global_position.x, rn.global_position.z).distance_to(_focus) <= VIEW_RADIUS + 4.0:
			_ores.append([rn.global_position, str(rn.get("resource"))])
	_place = _place_name()


func _place_name() -> String:
	if not _cave.is_empty():
		return str(CaveMaps.CAVES[_cave]["name"])
	var best := "Deserto de Azhar" if GameData.Desert.holds(_focus.x) else ("Terras Nevadas" if GameData.SnowMap.holds(_focus.y) else "Ermo")
	var nearest := PLACE_REACH
	var spots := {}
	for id: String in FastTravel.POINTS:
		spots[FastTravel.POINTS[id]["name"]] = FastTravel.POINTS[id]["pos"]
	spots.merge(_landmarks())
	for title: String in spots:
		var pos: Vector3 = spots[title]
		var away := Vector2(pos.x, pos.z).distance_to(_focus)
		if away < nearest:
			nearest = away
			best = title.get_slice(" / ", 0).get_slice(" (", 0)
	return best

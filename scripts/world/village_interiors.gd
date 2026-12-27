extends Node3D
## Melhoria da Vila do Ermo: Igreja do Ermo (totalmente entrável, com sino,
## vitrais, bancos, altar interativo que cura vida/mana e padre) + interiores
## entráveis para Taverna, Casa do Ancião, Quartel e Mercado/Boticário.
##
## Usa o mesmo sistema de "Casca" do Castelo (village_castle.gd): por fora cada
## prédio tem telhado, fachada e janelas; quando o jogador local entra pela
## porta aberta, a Casca some e revela o interior mobiliado e iluminado.
##
## Tudo em coordenadas locais da Village (pai direto = Village).

const WorldBuild = preload("res://scripts/core/world_build.gd")
const Craft = preload("res://scripts/world/village_craft.gd")
const SnowKit = preload("res://scripts/world/snow_kit.gd")
const Props = preload("res://scripts/world/prop_models.gd")
const NightLamp = preload("res://scripts/world/night_lamp.gd")
const Resident = preload("res://scripts/world/route_villager.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const Kit = preload("res://scripts/world/castle_kit.gd")

const CUT := 0.92          # altura do rodapé das paredes da frente com você dentro
const CHURCH_AT := Vector3(-27.0, 0.0, 28.0)
const CHURCH_HALF := Vector2(6.0, 4.8)    # 12 m x 9.6 m, porta aberta a leste (+X)

var _buildings: Array[Dictionary] = []    # [{center, half, top, shell, inside}]
var _stone_wall: StandardMaterial3D
var _stone_trim: StandardMaterial3D
var _slate: StandardMaterial3D
var _plaster: StandardMaterial3D
var _brick: StandardMaterial3D
var _terracotta: StandardMaterial3D
var _wood: StandardMaterial3D
var _wood_dark: StandardMaterial3D
var _plank: StandardMaterial3D
var _gold: StandardMaterial3D
var _iron: StandardMaterial3D
var _red: StandardMaterial3D
var _teal: StandardMaterial3D
var _linen: StandardMaterial3D


func _ready() -> void:
	WorldBuild.begin(self)
	name = "VillageInteriors"
	_init_materials()
	await WorldBuild.breathe()
	_build_church()
	await WorldBuild.breathe()
	_build_tavern()
	await WorldBuild.breathe()
	_build_elder_library()
	await WorldBuild.breathe()
	_build_barracks()
	await WorldBuild.breathe()
	_build_apothecary()
	await WorldBuild.breathe()
	_village_upgrades()
	await WorldBuild.breathe()
	await _build_interior_npcs()
	WorldBuild.done(self)


func _init_materials() -> void:
	_stone_wall = Kit.surface("pedra", "#cfbf9f")
	_stone_trim = Kit.trim()
	_slate = Craft.mat("stone", "#4667b4")
	_plaster = Craft.mat("stone", "#e5dcc8")
	_brick = Kit.surface("pedra", "#d08a68", false, false, 2.4)
	_terracotta = Craft.mat("stone", "#b3553a")
	_wood = Craft.mat("wood", "#7d5230")
	_wood_dark = Craft.mat("wood", "#4c311b")
	_plank = Craft.mat("wood", "#9c6e43")
	_gold = Craft.mat("iron", "#e0b348")
	_iron = Craft.mat("iron", "#373a42")
	_red = Craft.mat("cloth", "#9f2c34")
	_teal = Craft.mat("cloth", "#1f6c72")
	_linen = Craft.mat("cloth", "#f0e8d6")


var _players_root: Node
var _last_player_at := Vector3.INF


func _process(_delta: float) -> void:
	if _players_root == null or not is_instance_valid(_players_root):
		var scene := get_tree().current_scene
		_players_root = scene.get_node_or_null("Players") if scene != null else null
	if _players_root == null:
		return
	var local_player: Node3D = null
	for p: Node3D in _players_root.get_children():
		if p.is_multiplayer_authority():
			local_player = p
			break
	if local_player == null:
		return
	var at := to_local(local_player.global_position)
	if at.distance_squared_to(_last_player_at) < 0.0025:
		return
	_last_player_at = at
	for b: Dictionary in _buildings:
		var c: Vector3 = b["center"]
		var h: Vector2 = b["half"]
		var top: float = b["top"]
		var rel := at - c
		var inside := absf(rel.x) < h.x + 0.15 and absf(rel.z) < h.y + 0.15 and rel.y >= -0.5 and rel.y < top
		if inside != bool(b["inside"]):
			b["inside"] = inside
			(b["shell"] as Node3D).visible = not inside


func _bake_furnishings(furn: Node3D) -> void:
	for found: Node in furn.find_children("*", "MeshInstance3D", true, false):
		(found as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Craft.bake(furn)
	for found: Node in furn.find_children("*", "MeshInstance3D", true, false):
		var mi := found as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 52.0


# --- Auxiliares de construção com Casca ---------------------------------------

func _box(parent: Node3D, mat: Material, low: Vector3, high: Vector3, collide := false, bevel := 0.03) -> void:
	var sz := high - low
	var mid := (low + high) * 0.5
	Craft.block(parent, mat, sz, mid, Vector3.ZERO, bevel)
	if collide:
		Craft.solid(parent, mid, sz)


func _light(parent: Node3D, at: Vector3, energy: float, reach: float, color := Color("#ffc47a")) -> void:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 34.0
	l.distance_fade_length = 12.0
	parent.add_child(l)


## Acabamento de cada casa: cor das venezianas, floreira e madeirame à vista ("" = sem veneziana).
const FINISH := {
	"Taverna_Enterable": {"shutter": "#3f7a55", "bloom": ["#e8485a", "#f4c848"], "timber": true},
	"ElderLibrary": {"shutter": "#3d5f96", "bloom": ["#b48ae0", "#f4f0e4"], "timber": true},
	"Mercado_Enterable": {"shutter": "#a8503a", "bloom": ["#f08a3c", "#f7e08a"], "timber": true},
	"Quartel_Enterable": {"shutter": "#7a2c30", "bloom": [], "timber": false},
}
var _finish := {}


## O que faz a caixa virar casa: pedras na base, mãos-francesas, pontas de viga e caibros no beiral.
func _exterior(root: Node3D, shell: Node3D, hw: float, hd: float, t: float, wall_h: float, door_side: String, dh: float) -> void:
	var timber := bool(_finish.get("timber", false))
	var south := hd + t
	var east := hw + t
	var rng := RandomNumberGenerator.new()
	rng.seed = int(hw * 71.0 + wall_h * 13.0) + hash(door_side)
	# Base de pedras desencontradas, com cada bloco num tamanho.
	for side: int in 2:
		var from := -hw + 0.1 if side == 0 else -hd + 0.1
		var to := hw - 0.05 if side == 0 else hd - 0.05
		var door := door_side == ("south" if side == 0 else "east")
		var x := from
		while x < to - 0.15:
			var w := minf(rng.randf_range(0.36, 0.72), to - x)
			var mid := x + w * 0.5
			x += w
			if door and absf(mid) < dh + 0.32 + w * 0.5:
				continue
			var h := rng.randf_range(0.30, 0.46)
			var out := rng.randf_range(0.16, 0.24)
			var at := Vector3(mid, h * 0.5 - 0.03, south) if side == 0 else Vector3(east, h * 0.5 - 0.03, mid)
			Craft.block(root, _stone_wall, Vector3(w - 0.025, h, out) if side == 0 else Vector3(out, h, w - 0.025), at, Vector3.ZERO, 0.05)
	# Pontas das vigas do forro furando a parede, logo abaixo do frechal.
	var y := wall_h - 0.17
	var beams := int(hw * 2.0 / 0.95)
	for i in beams:
		var at := -hw + (i + 0.5) * hw * 2.0 / beams
		Craft.block(shell, _wood_dark if timber else _stone_trim, Vector3(0.17, 0.2, 0.3), Vector3(at, y, south + 0.08), Vector3.ZERO, 0.03)
	beams = int(hd * 2.0 / 0.95)
	for i in beams:
		var at := -hd + (i + 0.5) * hd * 2.0 / beams
		Craft.block(shell, _wood_dark if timber else _stone_trim, Vector3(0.3, 0.2, 0.17), Vector3(east + 0.08, y, at), Vector3.ZERO, 0.03)
	if not timber:
		# Pedra: cunhais alternados nas três quinas à vista.
		for corner: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)]:
			for i in 7:
				var long := 0.62 if i % 2 == 0 else 0.44
				var up := 0.24 + i * 0.5
				if up > wall_h - 0.2:
					break
				var part := root if up < CUT - 0.1 else shell
				Craft.block(part, _stone_trim, Vector3(long, 0.42, 1.02 - long), Vector3(corner.x * (hw + t * 0.5), up, corner.y * (hd + t * 0.5)), Vector3.ZERO, 0.05)
		return
	# Madeirame: travessa à meia altura e mãos-francesas curvas nas quinas.
	for sx: float in [-1.0, 1.0]:
		var foot := Vector3(sx * (hw + 0.04), wall_h - 1.15, south + 0.05)
		Craft.tube(shell, _wood_dark, Craft.arc_points(foot, foot + Vector3(-sx * 0.22, 0.72, 0), foot + Vector3(-sx * 0.95, 1.12, 0), 6), 0.085, 6)
	for sz: float in [-1.0, 1.0]:
		var foot := Vector3(east + 0.05, wall_h - 1.15, sz * (hd + 0.04))
		Craft.tube(shell, _wood_dark, Craft.arc_points(foot, foot + Vector3(0, 0.72, -sz * 0.22), foot + Vector3(0, 1.12, -sz * 0.95), 6), 0.085, 6)
	if door_side != "east":
		for z: float in [-hd * 0.36, hd * 0.36]:      # montantes ao lado da janela da empena
			_box(shell, _wood_dark, Vector3(east - 0.02, CUT + 0.08, z - 0.085), Vector3(east + 0.07, wall_h - 0.02, z + 0.085), false, 0.02)
		_box(shell, _wood_dark, Vector3(east - 0.02, 2.78, -hd), Vector3(east + 0.06, 2.92, hd), false, 0.02)
	_box(shell, _wood_dark, Vector3(-hw, 2.86, south - 0.02), Vector3(hw, 2.98, south + 0.055), false, 0.02)


## Monta a estrutura entrável base + Casca (telhado e paredes altas de sul/leste somem ao entrar).
## `door_side`: "south" (+Z), "north" (-Z) ou "east" (+X).
func _start_room(room_name: String, center: Vector3, half: Vector2, wall_h: float, wall_mat: Material, trim_mat: Material, floor_mat: Material, roof_mat: Material, door_side: String, door_w := 2.2) -> Dictionary:
	var root := Craft.node(self, center)
	root.name = room_name
	var shell := Node3D.new()
	shell.name = "Casca"
	shell.set_meta("live", true)
	root.add_child(shell)
	var furn := Node3D.new()
	furn.name = "Furnishings"
	furn.set_meta("live", true)
	root.add_child(furn)

	_finish = FINISH.get(room_name, {})
	var t := 0.36   # espessura das paredes
	var hw := half.x
	var hd := half.y
	var dh := door_w * 0.5

	# Piso interior + soleira na porta.
	_box(root, floor_mat, Vector3(-hw, -0.06, -hd), Vector3(hw, 0.05, hd), false, 0.0)
	match door_side:
		"south":
			_box(root, trim_mat, Vector3(-dh - 0.2, -0.04, hd - 0.1), Vector3(dh + 0.2, 0.07, hd + 0.7), false, 0.02)
		"north":
			_box(root, trim_mat, Vector3(-dh - 0.2, -0.04, -hd - 0.7), Vector3(dh + 0.2, 0.07, -hd + 0.1), false, 0.02)
		"east":
			_box(root, trim_mat, Vector3(hw - 0.1, -0.04, -dh - 0.2), Vector3(hw + 0.8, 0.07, dh + 0.2), false, 0.02)

	# Parede NORTE (-Z): sempre inteira (atrás da câmera SE).
	if door_side == "north":
		_box(root, wall_mat, Vector3(-hw - t, 0, -hd - t), Vector3(-dh, wall_h, -hd), true, 0.04)
		_box(root, wall_mat, Vector3(dh, 0, -hd - t), Vector3(hw + t, wall_h, -hd), true, 0.04)
		_box(root, wall_mat, Vector3(-dh, 2.55, -hd - t), Vector3(dh, wall_h, -hd), false, 0.04)
		_door_frame(root, Vector3(0, 0, -hd - t * 0.5), 0.0, door_w, 2.55, trim_mat)
	else:
		_box(root, wall_mat, Vector3(-hw - t, 0, -hd - t), Vector3(hw + t, wall_h, -hd), true, 0.04)
	_box(root, trim_mat, Vector3(-hw - t - 0.08, wall_h, -hd - t - 0.08), Vector3(hw + t + 0.08, wall_h + 0.16, -hd + 0.05), false, 0.03)

	# Parede OESTE (-X): sempre inteira (atrás da câmera SE).
	_box(root, wall_mat, Vector3(-hw - t, 0, -hd), Vector3(-hw, wall_h, hd + t), true, 0.04)
	_box(root, trim_mat, Vector3(-hw - t - 0.08, wall_h, -hd - 0.08), Vector3(-hw + 0.05, wall_h + 0.16, hd + t + 0.08), false, 0.03)

	# Parede SUL (+Z): rodapé fica sempre; parte alta vai na Casca!
	if door_side == "south":
		for seg: Array in [[-hw, -dh], [dh, hw + t]]:
			_box(root, wall_mat, Vector3(seg[0], 0, hd), Vector3(seg[1], CUT, hd + t), false, 0.04)
			_box(root, trim_mat, Vector3(seg[0], CUT, hd - 0.04), Vector3(seg[1], CUT + 0.08, hd + t + 0.04), false, 0.02)
			Craft.solid(root, Vector3((seg[0] + seg[1]) * 0.5, wall_h * 0.5, hd + t * 0.5), Vector3(seg[1] - seg[0], wall_h, t))
			_box(shell, wall_mat, Vector3(seg[0], CUT + 0.08, hd), Vector3(seg[1], wall_h, hd + t), false, 0.04)
		_box(shell, wall_mat, Vector3(-dh, 2.55, hd), Vector3(dh, wall_h, hd + t), false, 0.04)
		_door_frame(shell, Vector3(0, 0, hd + t * 0.5), 0.0, door_w, 2.55, trim_mat)
		for sx: float in [-dh - 0.12, dh + 0.12]:
			Craft.block(root, trim_mat, Vector3(0.24, CUT + 0.1, 0.44), Vector3(sx, (CUT + 0.1) * 0.5, hd + t * 0.5), Vector3.ZERO, 0.03)
	else:
		_box(root, wall_mat, Vector3(-hw, 0, hd), Vector3(hw + t, CUT, hd + t), false, 0.04)
		_box(root, trim_mat, Vector3(-hw, CUT, hd - 0.04), Vector3(hw + t, CUT + 0.08, hd + t + 0.04), false, 0.02)
		Craft.solid(root, Vector3(0, wall_h * 0.5, hd + t * 0.5), Vector3(hw * 2.0 + t, wall_h, t))
		_box(shell, wall_mat, Vector3(-hw, CUT + 0.08, hd), Vector3(hw + t, wall_h, hd + t), false, 0.04)
	_box(shell, trim_mat, Vector3(-hw - t - 0.08, wall_h, hd - 0.05), Vector3(hw + t + 0.08, wall_h + 0.16, hd + t + 0.08), false, 0.03)

	# Parede LESTE (+X): rodapé fica sempre; parte alta vai na Casca!
	if door_side == "east":
		for seg: Array in [[-hd, -dh], [dh, hd]]:
			_box(root, wall_mat, Vector3(hw, 0, seg[0]), Vector3(hw + t, CUT, seg[1]), false, 0.04)
			_box(root, trim_mat, Vector3(hw - 0.04, CUT, seg[0]), Vector3(hw + t + 0.04, CUT + 0.08, seg[1]), false, 0.02)
			Craft.solid(root, Vector3(hw + t * 0.5, wall_h * 0.5, (seg[0] + seg[1]) * 0.5), Vector3(t, wall_h, seg[1] - seg[0]))
			_box(shell, wall_mat, Vector3(hw, CUT + 0.08, seg[0]), Vector3(hw + t, wall_h, seg[1]), false, 0.04)
		_box(shell, wall_mat, Vector3(hw, 2.75, -dh), Vector3(hw + t, wall_h, dh), false, 0.04)
		_door_frame(shell, Vector3(hw + t * 0.5, 0, 0), PI * 0.5, door_w, 2.75, trim_mat)
		for sz: float in [-dh - 0.14, dh + 0.14]:
			Craft.block(root, trim_mat, Vector3(0.46, CUT + 0.1, 0.28), Vector3(hw + t * 0.5, (CUT + 0.1) * 0.5, sz), Vector3.ZERO, 0.03)
	else:
		_box(root, wall_mat, Vector3(hw, 0, -hd), Vector3(hw + t, CUT, hd), false, 0.04)
		_box(root, trim_mat, Vector3(hw - 0.04, CUT, -hd), Vector3(hw + t + 0.04, CUT + 0.08, hd), false, 0.02)
		Craft.solid(root, Vector3(hw + t * 0.5, wall_h * 0.5, 0), Vector3(t, wall_h, hd * 2.0))
		_box(shell, wall_mat, Vector3(hw, CUT + 0.08, -hd), Vector3(hw + t, wall_h, hd), false, 0.04)
	_box(shell, trim_mat, Vector3(hw - 0.05, wall_h, -hd - t - 0.08), Vector3(hw + t + 0.08, wall_h + 0.16, hd + t + 0.08), false, 0.03)

	# Pilares de canto em madeira/pedra.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var cx := sx * (hw + t * 0.5)
			var cz := sz * (hd + t * 0.5)
			var front := sx > 0.0 or sz > 0.0
			_box(root, trim_mat, Vector3(cx - 0.22, 0, cz - 0.22), Vector3(cx + 0.22, CUT + 0.08 if front else wall_h + 0.12, cz + 0.22), false, 0.04)
			if front:
				_box(shell, trim_mat, Vector3(cx - 0.22, CUT + 0.08, cz - 0.22), Vector3(cx + 0.22, wall_h + 0.12, cz + 0.22), false, 0.04)

	if not _finish.is_empty():
		_exterior(root, shell, hw, hd, t, wall_h, door_side, dh)
	# Telhado de duas águas na Casca.
	_pitched_roof(shell, hw + t + 0.55, hd + t + 0.55, wall_h + 0.12, 2.5 if hw >= 5.0 else 2.0, roof_mat, wall_mat, hw >= hd)

	var rec := {"root": root, "shell": shell, "furn": furn, "center": center, "half": half, "top": wall_h + 0.6, "inside": false}
	_buildings.append(rec)
	return rec


func _door_frame(parent: Node3D, at: Vector3, yaw: float, w: float, h: float, mat: Material) -> void:
	var n := Craft.node(parent, at, yaw)
	for sx: float in [-1.0, 1.0]:
		Craft.block(n, mat, Vector3(0.24, h, 0.48), Vector3(sx * (w * 0.5 + 0.1), h * 0.5, 0), Vector3.ZERO, 0.03)
	Craft.block(n, mat, Vector3(w + 0.5, 0.28, 0.52), Vector3(0, h + 0.1, 0), Vector3.ZERO, 0.04)
	# Folhas da porta escancaradas para dentro.
	for sx: float in [-1.0, 1.0]:
		Craft.block(n, _wood_dark, Vector3(0.1, h - 0.12, w * 0.44), Vector3(sx * (w * 0.5 - 0.06), (h - 0.12) * 0.5, -w * 0.24), Vector3.ZERO, 0.02)


func _pitched_roof(parent: Node3D, hw: float, hd: float, eave_y: float, peak_h: float, roof_mat: Material, gable_mat: Material, ridge_along_x: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var m := roof_mat.duplicate() as StandardMaterial3D
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if ridge_along_x:
		var a := Vector3(-hw, eave_y, -hd)
		var b := Vector3(hw, eave_y, -hd)
		var c := Vector3(hw, eave_y, hd)
		var d := Vector3(-hw, eave_y, hd)
		var r0 := Vector3(-hw, eave_y + peak_h, 0)
		var r1 := Vector3(hw, eave_y + peak_h, 0)
		for tri: Array in [[d, c, r1], [d, r1, r0], [b, a, r0], [b, r0, r1]]:
			var nrm: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
			for v: Vector3 in tri:
				st.set_normal(nrm); st.add_vertex(v)
		Craft.tube(parent, _wood_dark, [r0, r1], 0.15, 7)
		_gable(parent, gable_mat, Vector3(-hw + 0.45, eave_y, 0), hd - 0.45, peak_h, PI * 0.5)
		_gable(parent, gable_mat, Vector3(hw - 0.45, eave_y, 0), hd - 0.45, peak_h, -PI * 0.5)
	else:
		var a := Vector3(-hw, eave_y, -hd)
		var b := Vector3(hw, eave_y, -hd)
		var c := Vector3(hw, eave_y, hd)
		var d := Vector3(-hw, eave_y, hd)
		var r0 := Vector3(0, eave_y + peak_h, -hd)
		var r1 := Vector3(0, eave_y + peak_h, hd)
		for tri: Array in [[a, d, r1], [a, r1, r0], [c, b, r0], [c, r0, r1]]:
			var nrm: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
			for v: Vector3 in tri:
				st.set_normal(nrm); st.add_vertex(v)
		Craft.tube(parent, _wood_dark, [r0, r1], 0.15, 7)
		_gable(parent, gable_mat, Vector3(0, eave_y, -hd + 0.45), hw - 0.45, peak_h, 0.0)
		_gable(parent, gable_mat, Vector3(0, eave_y, hd - 0.45), hw - 0.45, peak_h, PI)
	if not _finish.is_empty():
		_rafters(parent, hw, hd, eave_y, peak_h, ridge_along_x)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	parent.add_child(mi)
	var tiles := SurfaceTool.new()
	tiles.begin(Mesh.PRIMITIVE_TRIANGLES)
	var clay := m.duplicate() as StandardMaterial3D
	clay.vertex_color_use_as_albedo = true
	clay.albedo_color = m.albedo_color.lightened(0.06)
	for side: float in [-1.0, 1.0]:
		if ridge_along_x:
			_tile_side(tiles, Vector3(-hw, eave_y, side * hd), Vector3(hw, eave_y, side * hd), Vector3(0, peak_h, -side * hd))
		else:
			_tile_side(tiles, Vector3(side * hw, eave_y, -hd), Vector3(side * hw, eave_y, hd), Vector3(-side * hw, peak_h, 0))
	var cover := MeshInstance3D.new()
	cover.mesh = tiles.commit()
	cover.material_override = clay
	cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(cover)
	# Cumeeira de telhas canoa e testeira de madeira no beiral.
	var along := Vector3.RIGHT if ridge_along_x else Vector3.BACK
	var reach := hw if ridge_along_x else hd
	var caps := int(reach * 2.0 / 0.42)
	for i in caps:
		var c := along * (-reach + (i + 0.5) * reach * 2.0 / caps) + Vector3(0, eave_y + peak_h + 0.07, 0)
		Craft.tube(parent, m, [c - along * 0.25, c + along * 0.25], [0.19, 0.155], 9)


## Uma água do telhado em fiadas de telha curva: cada fiada cobre a de baixo e cada telha tem o seu tom.
func _tile_side(st: SurfaceTool, eave_a: Vector3, eave_b: Vector3, rise: Vector3) -> void:
	var across := eave_b - eave_a
	var out := across.cross(rise).normalized()
	if out.y < 0.0:
		out = -out
	var columns := int(across.length() / 0.3)
	var courses := int(rise.length() / 0.4)
	var steps := 2
	for r in courses:
		var low := rise * (float(r) / courses)
		var high := rise * minf((r + 1.18) / courses, 1.0)
		for c in columns:
			var tone := 0.74 + 0.26 * fposmod(sin(c * 12.9898 + r * 78.233) * 43758.5453, 1.0)
			var tint := Color(tone, tone * 0.985, tone * 0.96)
			for k in steps:
				var u0 := (c + float(k) / steps) / columns
				var u1 := (c + float(k + 1) / steps) / columns
				var h0 := out * (0.02 + 0.085 * sin(PI * k / steps))
				var h1 := out * (0.02 + 0.085 * sin(PI * (k + 1) / steps))
				var a := eave_a + across * u0 + low + h0 + out * 0.055
				var b := eave_a + across * u1 + low + h1 + out * 0.055
				var d := eave_a + across * u0 + high + h0 * 0.8
				var e := eave_a + across * u1 + high + h1 * 0.8
				SnowKit.tri(st, a, b, e, tint, tint, tint, out)
				SnowKit.tri(st, a, e, d, tint, tint, tint, out)
				var shade := tint.darkened(0.35)
				SnowKit.tri(st, a, b, b - out * 0.1, tint, tint, shade, -rise)
				SnowKit.tri(st, a, b - out * 0.1, a - out * 0.1, tint, shade, shade, -rise)


func _gable(parent: Node3D, mat: Material, at: Vector3, half_base: float, height: float, yaw: float) -> void:
	var n := Craft.node(parent, at, yaw)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var m := mat.duplicate() as StandardMaterial3D
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	for v: Vector3 in [Vector3(-half_base, 0, 0), Vector3(half_base, 0, 0), Vector3(0, height, 0)]:
		st.set_normal(Vector3.BACK); st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	n.add_child(mi)
	if _finish.is_empty():
		return
	# Do lado de fora (-Z): tábuas acompanhando a queda, tirante, pendural e óculo iluminado.
	var wide := half_base + 0.45
	var slope := atan2(height, wide)
	var run := sqrt(wide * wide + height * height)
	for s: float in [-1.0, 1.0]:
		var mid := Vector3(s * wide * 0.5, height * 0.5 - 0.1, -0.47)
		Craft.block(n, _wood_dark, Vector3(run + 0.1, 0.27, 0.09), mid, Vector3(0, 0, -s * rad_to_deg(slope)), 0.03)
		Craft.block(n, _wood, Vector3(run + 0.02, 0.08, 0.13), mid + Vector3(0, 0.13, 0), Vector3(0, 0, -s * rad_to_deg(slope)), 0.02)
		Craft.tube(n, _wood_dark, Craft.arc_points(Vector3(s * half_base * 0.62, 0.1, -0.06), Vector3(s * half_base * 0.40, height * 0.22, -0.06), Vector3(s * 0.12, height * 0.36, -0.06), 6), 0.07, 6)
		for k in 3:      # terças saindo da empena até a tábua
			var u := 0.2 + k * 0.3
			Craft.block(n, _wood_dark, Vector3(0.14, 0.14, 0.44), Vector3(s * wide * (1.0 - u), height * u - 0.24, -0.24), Vector3.ZERO, 0.02)
	Craft.block(n, _wood_dark, Vector3(half_base * 2.0, 0.2, 0.12), Vector3(0, 0.1, -0.05), Vector3.ZERO, 0.03)
	Craft.block(n, _wood_dark, Vector3(0.17, height * 0.3, 0.12), Vector3(0, height * 0.82, -0.05), Vector3.ZERO, 0.03)
	Craft.ball(n, _gold, Vector3(0, height + 0.16, -0.5), 0.11)
	Craft.lathe(n, _wood_dark, [Vector2(0.0, -0.62), Vector2(0.07, -0.5), Vector2(0.05, -0.3), Vector2(0.09, 0.0), Vector2(0.06, 0.2), Vector2(0.0, 0.24)], Vector3(0, height, -0.5), 8)
	var eye := Vector3(0, height * 0.50, -0.05)
	var ring: Array = []
	for i in 17:
		ring.append(eye + Vector3(cos(TAU * i / 16.0), sin(TAU * i / 16.0), 0) * 0.3)
	Craft.tube(n, _stone_trim, ring, 0.075, 6)
	Craft.ball(n, Craft.mat("glow", "#ffd98c", 0.55), eye, 0.28, Vector3(1, 1, 0.18))
	for a: Vector3 in [Vector3(0.28, 0, 0), Vector3(0, 0.28, 0)]:
		Craft.tube(n, _iron, [eye - a - Vector3(0, 0, 0.055), eye + a - Vector3(0, 0, 0.055)], 0.022, 5)


## Caibros à vista e testeira fechando o beiral.
func _rafters(parent: Node3D, hw: float, hd: float, eave_y: float, peak_h: float, ridge_along_x: bool) -> void:
	var reach := hw if ridge_along_x else hd
	var deep := hd if ridge_along_x else hw
	var tilt := rad_to_deg(atan2(peak_h, deep))
	var count := int(reach * 2.0 / 0.62)
	for side: float in [-1.0, 1.0]:
		for i in count:
			var u := -reach + (i + 0.5) * reach * 2.0 / count
			var d := side * (deep - 0.3)
			var y := eave_y + peak_h * 0.3 / deep - 0.1
			if ridge_along_x:
				Craft.block(parent, _wood_dark, Vector3(0.11, 0.13, 0.66), Vector3(u, y, d), Vector3(side * tilt, 0, 0), 0.02)
			else:
				Craft.block(parent, _wood_dark, Vector3(0.66, 0.13, 0.11), Vector3(d, y, u), Vector3(0, 0, -side * tilt), 0.02)
		var at := Vector3(0, eave_y - 0.02, side * (deep - 0.02)) if ridge_along_x else Vector3(side * (deep - 0.02), eave_y - 0.02, 0)
		Craft.block(parent, _wood, Vector3(reach * 2.0, 0.13, 0.07) if ridge_along_x else Vector3(0.07, 0.13, reach * 2.0), at, Vector3.ZERO, 0.02)


## Chaminé de pedra: fuste, cinta, coroa, dois canos de barro e fumaça.
func _chimney(parent: Node3D, at: Vector3, w: float, h: float) -> void:
	Craft.block(parent, _stone_wall, Vector3(w, h, w), at, Vector3.ZERO, 0.07)
	var top := at.y + h * 0.5
	Craft.block(parent, _stone_trim, Vector3(w + 0.14, 0.14, w + 0.14), Vector3(at.x, top - 0.42, at.z), Vector3.ZERO, 0.04)
	Craft.block(parent, _stone_wall, Vector3(w + 0.1, 0.22, w + 0.1), Vector3(at.x, top + 0.04, at.z), Vector3.ZERO, 0.05)
	Craft.block(parent, _stone_trim, Vector3(w + 0.3, 0.16, w + 0.3), Vector3(at.x, top + 0.2, at.z), Vector3.ZERO, 0.05)
	for s: float in [-1.0, 1.0]:
		Craft.lathe(parent, _terracotta, [Vector2(0.17, 0.0), Vector2(0.13, 0.12), Vector2(0.12, 0.42), Vector2(0.17, 0.48), Vector2(0.17, 0.55), Vector2(0.1, 0.55), Vector2(0.08, 0.3)], Vector3(at.x + s * w * 0.24, top + 0.27, at.z), 12)
	if DisplayServer.get_name() != "headless":
		var smoke := Craft._puffs(parent, Vector3(at.x - w * 0.24, top + 0.95, at.z), Color(0.86, 0.84, 0.82, 0.34), 10, 0.17, 0.7, 4.2)
		smoke.visibility_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 6, 4))


func _window(parent: Node3D, at: Vector3, yaw: float, w: float, h: float, stained := false) -> void:
	var n := Craft.node(parent, at, yaw)
	if stained:
		var cols := ["#3a6fc4", "#d9a02f", "#b9343f", "#2f8f6b", "#6a4fb0"]
		var pw := w / 5.0
		for i in 5:
			var u := (float(i) + 0.5) / 5.0 * 2.0 - 1.0
			var top := h * 0.5 + sqrt(maxf(0.0, 1.0 - u * u)) * w * 0.38
			Craft.block(n, Craft.mat("glass", cols[i]), Vector3(pw - 0.03, top + h * 0.5, 0.05),
				Vector3(u * w * 0.5, (top - h * 0.5) * 0.5, 0.02), Vector3.ZERO, 0.01)
		Craft.tube(n, _stone_trim, Craft.arc_points(Vector3(-w * 0.52, h * 0.5, 0.06), Vector3(0, h * 0.5 + w * 0.55, 0.06), Vector3(w * 0.52, h * 0.5, 0.06), 12), 0.075, 6)
	else:
		# Vidro fundo numa moldura grossa, com verga em arco, pinázios finos e peitoril de pedra.
		Craft.block(n, Craft.mat("glow", "#ffd58a", 0.42), Vector3(w, h, 0.05), Vector3(0, 0, 0.0), Vector3.ZERO, 0.01)
		for s: float in [-1.0, 1.0]:
			Craft.block(n, _wood_dark, Vector3(0.13, h + 0.1, 0.2), Vector3(s * (w * 0.5 + 0.03), 0, 0.06), Vector3.ZERO, 0.03)
		Craft.tube(n, _wood_dark, Craft.arc_points(Vector3(-w * 0.5 - 0.14, h * 0.5, 0.08), Vector3(0, h * 0.5 + 0.2, 0.08), Vector3(w * 0.5 + 0.14, h * 0.5, 0.08), 8), 0.105, 6)
		Craft.block(n, _wood_dark, Vector3(w, 0.12, 0.14), Vector3(0, h * 0.5 - 0.02, 0.05), Vector3.ZERO, 0.02)
		Craft.block(n, _stone_trim, Vector3(w + 0.44, 0.13, 0.32), Vector3(0, -h * 0.5 - 0.05, 0.1), Vector3.ZERO, 0.04)
		Craft.block(n, _wood_dark, Vector3(0.075, h, 0.09), Vector3(0, 0, 0.045), Vector3.ZERO, 0.02)
		for k: float in [-0.17, 0.17]:
			Craft.block(n, _wood_dark, Vector3(w, 0.05, 0.075), Vector3(0, k * h, 0.045), Vector3.ZERO, 0.015)
		for k: float in [-0.25, 0.25]:
			Craft.block(n, _wood_dark, Vector3(0.04, h, 0.065), Vector3(k * w, 0, 0.04), Vector3.ZERO, 0.01)
		if _finish.is_empty():
			return
		# Venezianas entreabertas, com ripas e ferragem.
		var paint := Craft.mat("wood", str(_finish["shutter"]))
		var leaf_w := w * 0.46
		for s: float in [-1.0, 1.0]:
			var leaf := Craft.node(n, Vector3(s * (w * 0.5 + 0.11), 0, 0.15), -s * 0.22)
			var cx := s * leaf_w * 0.5
			for e: float in [-1.0, 1.0]:
				Craft.block(leaf, paint, Vector3(0.075, h + 0.04, 0.07), Vector3(cx + e * (leaf_w * 0.5 - 0.037), 0, 0), Vector3.ZERO, 0.015)
				Craft.block(leaf, paint, Vector3(leaf_w, 0.085, 0.07), Vector3(cx, e * h * 0.48, 0), Vector3.ZERO, 0.015)
				Craft.block(leaf, _iron, Vector3(leaf_w * 0.7, 0.045, 0.02), Vector3(cx - s * leaf_w * 0.12, e * h * 0.36, 0.045), Vector3.ZERO, 0.0)
			for k in 7:
				Craft.block(leaf, paint, Vector3(leaf_w - 0.1, 0.1, 0.025), Vector3(cx, (k - 3) * h * 0.125, 0), Vector3(32, 0, 0), 0.0)
		var blooms: Array = _finish["bloom"]
		if blooms.is_empty():
			return
		# Floreira cheia, com a folhagem caindo pela frente.
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(at)
		var y := -h * 0.5 - 0.2
		Craft.block(n, _wood, Vector3(w + 0.16, 0.2, 0.26), Vector3(0, y, 0.24), Vector3.ZERO, 0.03)
		for s: float in [-0.36, 0.36]:
			Craft.block(n, _iron, Vector3(0.05, 0.26, 0.2), Vector3(s * w, y - 0.12, 0.14), Vector3(28, 0, 0), 0.01)
		for i in 9:
			var x := lerpf(-w * 0.5, w * 0.5, (i + 0.5) / 9.0)
			Craft.ball(n, Craft.mat("", ["#3f7d36", "#569645", "#2f6630"][i % 3]), Vector3(x, y + rng.randf_range(0.08, 0.15), 0.25 + rng.randf_range(-0.05, 0.08)), rng.randf_range(0.09, 0.13), Vector3(1.1, 0.85, 1.0))
			if i % 2 == 1:
				Craft.ball(n, Craft.mat("", "#4d8c3e"), Vector3(x, y - 0.06, 0.38), 0.07, Vector3(0.9, 1.7, 0.6))
			for k in 2:
				Craft.ball(n, Craft.mat("", blooms[(i + k) % blooms.size()]), Vector3(x + rng.randf_range(-0.06, 0.06), y + rng.randf_range(0.17, 0.27), 0.26 + rng.randf_range(-0.04, 0.13)), rng.randf_range(0.038, 0.055))


func _hanging_sign(parent: Node3D, at: Vector3, yaw: float, label_text: String) -> void:
	var n := Craft.node(parent, at, yaw)
	# Braço de ferro com voluta, duas correntes e tábua emoldurada.
	Craft.tube(n, _iron, [Vector3(0, 0.42, 0.0), Vector3(0, 0.42, 1.08)], 0.028, 6)
	Craft.tube(n, _iron, Craft.arc_points(Vector3(0, -0.12, 0.02), Vector3(0, 0.02, 0.34), Vector3(0, 0.4, 0.46), 8), 0.022, 6)
	Craft.ball(n, _gold, Vector3(0, 0.42, 1.12), 0.055)
	for z: float in [0.2, 0.84]:
		Craft.tube(n, _iron, [Vector3(0, 0.42, z), Vector3(0, 0.24, z)], 0.014, 5)
	Craft.block(n, _wood_dark, Vector3(0.08, 0.5, 0.95), Vector3(0, 0.0, 0.52), Vector3.ZERO, 0.02)
	for y: float in [-0.25, 0.25]:
		Craft.block(n, _gold, Vector3(0.105, 0.045, 1.0), Vector3(0, y, 0.52), Vector3.ZERO, 0.015)
	for z: float in [0.04, 1.0]:
		Craft.block(n, _gold, Vector3(0.105, 0.5, 0.045), Vector3(0, 0, z), Vector3.ZERO, 0.015)
	for side: float in [-1.0, 1.0]:
		var t := Label3D.new()
		t.text = label_text
		t.font_size = 38
		t.outline_size = 6
		t.pixel_size = 0.0046
		t.modulate = Color("#f2e6c8")
		t.outline_modulate = Color(0.1, 0.06, 0.03)
		t.position = Vector3(side * 0.06, 0.0, 0.52)
		t.rotation.y = side * PI * 0.5
		n.add_child(t)


func _door_lantern(parent: Node3D, at: Vector3) -> void:
	Craft.block(parent, _iron, Vector3(0.24, 0.06, 0.24), at + Vector3(0, 0.17, 0))
	Craft.block(parent, Craft.mat("glow", "#ffd58a", 1.5), Vector3(0.16, 0.24, 0.16), at)
	Craft.block(parent, _iron, Vector3(0.22, 0.05, 0.22), at - Vector3(0, 0.14, 0))
	var lamp := OmniLight3D.new()
	lamp.set_script(NightLamp)
	lamp.light_color = Color("#ffbf70")
	lamp.light_energy = 0.0
	lamp.omni_range = 4.6
	lamp.shadow_enabled = false
	lamp.position = at
	lamp.add_to_group("night_lights")
	parent.add_child(lamp)


# ==============================================================================
# 1. IGREJA DO ERMO / ERMO CHURCH (Sudoeste da Vila, -27, 28 — entrável!)
# ==============================================================================

func _build_church() -> void:
	var b := _start_room("ErmoChurch", CHURCH_AT, CHURCH_HALF, 4.4, _stone_wall, _stone_trim,
		Kit.surface("pedra", "#a89c8a"), _slate, "east", 2.6)
	var root: Node3D = b["root"]
	var shell: Node3D = b["shell"]
	var furn: Node3D = b["furn"]

	# Piso quadriculado na nave + tapete vermelho e dourado até o altar.
	var tiles := [Craft.mat("", "#cfc5b0"), Craft.mat("", "#aba08c")]
	for ix in 8:
		for iz in 6:
			Craft.block(furn, tiles[(ix + iz) % 2], Vector3(1.44, 0.05, 1.52),
				Vector3(-5.25 + float(ix) * 1.5, 0.04, -3.9 + float(iz) * 1.56), Vector3.ZERO, 0.01)
	_box(furn, _red, Vector3(-3.8, 0.06, -0.85), Vector3(5.9, 0.09, 0.85), false, 0.0)
	for sz: float in [-0.74, 0.68]:
		_box(furn, _gold, Vector3(-3.8, 0.08, sz), Vector3(5.9, 0.098, sz + 0.06), false, 0.0)

	# Estrado do altar (lado oeste, x = -5.9..-3.3) com rampa suave.
	_box(furn, _stone_trim, Vector3(-5.9, 0.04, -3.4), Vector3(-3.4, 0.28, 3.4), false, 0.04)
	Craft.solid(root, Vector3(-4.65, 0.14, 0.0), Vector3(2.5, 0.28, 6.8))

	# Grande Vitral Rosácea na parede do altar (oeste) + vitrais nas paredes norte e sul.
	var rose := Craft.node(furn, Vector3(-5.92, 2.75, 0.0), PI * 0.5)
	Craft.tube(rose, _stone_trim, Craft.circle_points(Vector3.ZERO, 1.35, 0.0, TAU, 24).map(func(p: Vector3) -> Vector3: return Vector3(p.x, p.z, 0.05)), 0.12, 8)
	var rose_cols := ["#3a6fc4", "#d9a02f", "#b9343f", "#2f8f6b", "#7a58c4", "#e88a38"]
	for i in 12:
		var a := TAU * float(i) / 12.0
		Craft.ball(rose, Craft.mat("glass", rose_cols[i % 6]), Vector3(cos(a) * 0.72, sin(a) * 0.72, 0.04), 0.34, Vector3(1.0, 1.0, 0.18))
		Craft.tube(rose, _iron, [Vector3(0, 0, 0.06), Vector3(cos(a) * 1.3, sin(a) * 1.3, 0.06)], 0.025, 4)
	Craft.ball(rose, Craft.mat("glow", "#ffe28a", 1.1), Vector3(0, 0, 0.06), 0.36, Vector3(1.0, 1.0, 0.22))

	for x: float in [-2.6, 0.8, 3.8]:
		_window(furn, Vector3(x, 2.4, -4.74), 0.0, 1.05, 1.5, true)
		_window(shell, Vector3(x, 2.4, 5.18), 0.0, 1.05, 1.5, true)
		# Contrafortes externos na parede norte e sul.
		_box(root, _stone_trim, Vector3(x - 0.32, 0, -5.5), Vector3(x + 0.32, 3.6, -5.12), true, 0.05)
		_box(shell, _stone_trim, Vector3(x - 0.32, CUT + 0.08, 5.16), Vector3(x + 0.32, 3.6, 5.54), false, 0.05)

	# Altar Sagrado no centro do estrado (cruz dourada, pano branco, candelabros e interação de bênção!).
	var alt_at := Vector3(-4.5, 0.28, 0.0)
	Craft.block(furn, _stone_trim, Vector3(1.25, 0.95, 2.6), alt_at + Vector3(0, 0.47, 0), Vector3.ZERO, 0.05)
	Craft.block(furn, _linen, Vector3(1.32, 0.16, 2.72), alt_at + Vector3(0, 0.96, 0), Vector3.ZERO, 0.02)
	Craft.block(furn, _gold, Vector3(0.06, 0.5, 0.85), alt_at + Vector3(0.65, 0.72, 0), Vector3.ZERO, 0.01)
	# Cruz dourada alta sobre o altar.
	Craft.block(furn, _gold, Vector3(0.12, 1.35, 0.12), alt_at + Vector3(-0.2, 1.65, 0), Vector3.ZERO, 0.02)
	Craft.block(furn, _gold, Vector3(0.12, 0.12, 0.82), alt_at + Vector3(-0.2, 1.95, 0), Vector3.ZERO, 0.02)
	Craft.solid(root, alt_at + Vector3(0, 0.6, 0), Vector3(1.35, 1.2, 2.7))
	# Candelabros laterais acesos.
	for sz: float in [-2.1, 2.1]:
		var cp := alt_at + Vector3(-0.35, 0.0, sz)
		Craft.lathe(furn, _gold, [Vector2(0.24, 0), Vector2(0.06, 0.1), Vector2(0.04, 1.45), Vector2(0.2, 1.54), Vector2(0.18, 1.58)], cp, 12)
		for dz: float in [-0.12, 0.0, 0.12]:
			Craft.tube(furn, _linen, [cp + Vector3(0, 1.56, dz), cp + Vector3(0, 1.82, dz)], 0.032, 6)
			Craft.ball(furn, Craft.mat("glow", "#ffd66a", 2.6), cp + Vector3(0, 1.88, dz), 0.045, Vector3(1, 1.7, 1))
	# Nó interativo do altar (rezar restaura vida e mana!).
	var shrine := ChurchAltar.new()
	shrine.name = "ChurchAltar"
	shrine.position = alt_at + Vector3(0.4, 0.0, 0.0)
	root.add_child(shrine)

	# 6 bancos de madeira em duas fileiras (3 ao norte e 3 ao sul do tapete).
	for side: float in [-1.0, 1.0]:
		for i in 3:
			var px := -1.6 + float(i) * 2.15
			var pz := side * 2.55
			Craft.block(furn, _wood, Vector3(0.52, 0.1, 2.6), Vector3(px, 0.48, pz), Vector3.ZERO, 0.02)
			Craft.block(furn, _wood_dark, Vector3(0.1, 0.56, 2.6), Vector3(px + 0.24, 0.72, pz), Vector3(0, 0, -8), 0.02)
			for ez: float in [-1.2, 1.2]:
				Craft.block(furn, _wood_dark, Vector3(0.56, 0.52, 0.12), Vector3(px, 0.26, pz + ez), Vector3.ZERO, 0.02)
			Craft.solid(root, Vector3(px, 0.45, pz), Vector3(0.62, 0.9, 2.65))

	# Pia batismal de pedra no canto nordeste.
	var font_p := Vector3(4.3, 0.05, -3.5)
	Craft.lathe(furn, _stone_trim, [Vector2(0.0, 0.0), Vector2(0.45, 0.0), Vector2(0.22, 0.25), Vector2(0.2, 0.72), Vector2(0.62, 0.95), Vector2(0.64, 1.08), Vector2(0.48, 1.08), Vector2(0.42, 0.85), Vector2(0.0, 0.85)], font_p, 14)
	Craft.lathe(furn, Craft.mat("glass", "#4dbbe0"), [Vector2(0.0, 0.98), Vector2(0.46, 0.98), Vector2(0.46, 0.94)], font_p, 14)
	Craft.solid(root, font_p + Vector3(0, 0.55, 0), Vector3(1.1, 1.1, 1.1))

	# Campanário (Torre do Sino) na fachada leste — dentro da Casca para sumir ao entrar!
	var belfry := Craft.node(shell, Vector3(4.8, 0.0, 0.0))
	_box(belfry, _stone_wall, Vector3(-1.45, 4.3, -1.55), Vector3(1.45, 8.6, 1.55), false, 0.06)
	_box(belfry, _stone_trim, Vector3(-1.6, 8.6, -1.7), Vector3(1.6, 8.85, 1.7), false, 0.05)
	# Quatro pilares abertos do campanário mostrando o sino de bronze pendurado!
	for sx: float in [-1.15, 1.15]:
		for sz: float in [-1.25, 1.25]:
			_box(belfry, _stone_trim, Vector3(sx - 0.26, 8.85, sz - 0.26), Vector3(sx + 0.26, 10.6, sz + 0.26), false, 0.04)
	Craft.tube(belfry, _wood_dark, [Vector3(0, 10.35, -1.1), Vector3(0, 10.35, 1.1)], 0.1, 6)
	Craft.lathe(belfry, _gold, [Vector2(0.0, 9.15), Vector2(0.55, 9.15), Vector2(0.44, 9.4), Vector2(0.32, 9.95), Vector2(0.14, 10.22), Vector2(0.0, 10.28)], Vector3.ZERO, 14)
	# Telhado piramidal do campanário + cruz dourada no topo.
	Craft.lathe(belfry, _slate, [Vector2(1.9, 10.6), Vector2(1.1, 12.1), Vector2(0.28, 13.7), Vector2(0.02, 14.2)], Vector3.ZERO, 4)
	Craft.block(belfry, _gold, Vector3(0.14, 1.45, 0.14), Vector3(0, 14.85, 0), Vector3.ZERO, 0.02)
	Craft.block(belfry, _gold, Vector3(0.14, 0.14, 0.85), Vector3(0, 15.1, 0), Vector3.ZERO, 0.02)
	# Arco esculpido, placa e lanternas na porta leste.
	Craft.tube(shell, _stone_trim, Craft.arc_points(Vector3(6.38, 2.0, -1.35), Vector3(6.38, 3.65, 0.0), Vector3(6.38, 2.0, 1.35), 14), 0.14, 8)
	_hanging_sign(shell, Vector3(6.42, 2.9, 2.1), PI * 0.5, "Igreja")
	_door_lantern(shell, Vector3(6.55, 2.25, -1.75))
	_door_lantern(shell, Vector3(6.55, 2.25, 1.75))

	# Luzes internas acolhedoras.
	_light(root, Vector3(-3.2, 3.3, 0.0), 1.35, 9.5, Color("#ffd488"))
	_light(root, Vector3(2.5, 3.3, 0.0), 0.95, 8.5, Color("#ffe0a8"))

	# Adro & jardim ao lado oeste da igreja (bancos, cruz de pedra e canteiros).
	var yard := Craft.node(self, CHURCH_AT + Vector3(-9.2, 0.0, 0.0))
	yard.name = "Churchyard"
	Craft.block(yard, _stone_trim, Vector3(1.2, 0.35, 1.2), Vector3(0, 0.17, 0), Vector3.ZERO, 0.05)
	Craft.block(yard, _stone_wall, Vector3(0.32, 2.3, 0.32), Vector3(0, 1.35, 0), Vector3.ZERO, 0.04)
	Craft.block(yard, _stone_wall, Vector3(0.32, 0.32, 1.35), Vector3(0, 1.85, 0), Vector3.ZERO, 0.04)
	Craft.solid(yard, Vector3(0, 1.1, 0), Vector3(1.2, 2.2, 1.2))
	for sz: float in [-3.2, 3.2]:
		Craft.block(yard, _wood, Vector3(1.7, 0.1, 0.5), Vector3(0.6, 0.48, sz), Vector3.ZERO, 0.02)
		for lx: float in [-0.05, 1.25]:
			Craft.block(yard, _wood_dark, Vector3(0.12, 0.48, 0.42), Vector3(lx, 0.24, sz))
		Craft.solid(yard, Vector3(0.6, 0.3, sz), Vector3(1.75, 0.6, 0.55))
	Craft.lamp_post(yard, Vector3(1.8, 0.0, -4.4), Vector3.ZERO)
	Craft.lamp_post(yard, Vector3(1.8, 0.0, 4.4), Vector3.ZERO)

	Craft.bake(root)
	_bake_furnishings(furn)
	Craft.bake(shell)
	Craft.bake(yard)


# ==============================================================================
# 2. TAVERNA / GOLDEN BOAR TAVERN (0, -16 — 8 m x 6 m — entrável!)
# ==============================================================================

func _build_tavern() -> void:
	var b := _start_room("Taverna_Enterable", Vector3(0.0, 0.0, -16.0), Vector2(4.0, 3.0), 3.6,
		_brick, _wood_dark, _plank, _terracotta, "south", 2.4)
	var root: Node3D = b["root"]
	var shell: Node3D = b["shell"]
	var furn: Node3D = b["furn"]

	# Lareira grande acesa na parede norte.
	var fp := Vector3(0.6, 0.0, -2.7)
	Craft.block(furn, _stone_wall, Vector3(2.2, 1.45, 0.72), fp + Vector3(0, 0.72, 0), Vector3.ZERO, 0.06)
	Craft.block(furn, _stone_trim, Vector3(2.45, 0.22, 0.84), fp + Vector3(0, 1.52, 0), Vector3.ZERO, 0.04)
	Craft.block(furn, _stone_wall, Vector3(1.25, 2.3, 0.55), fp + Vector3(0, 2.6, -0.05), Vector3.ZERO, 0.05)
	Craft.block(furn, _iron, Vector3(1.25, 0.95, 0.14), fp + Vector3(0, 0.48, 0.28))
	Craft.ball(furn, Craft.mat("glow", "#ff8428", 2.4), fp + Vector3(0, 0.36, 0.42), 0.28, Vector3(1.3, 1.45, 0.9))
	Craft.solid(root, fp + Vector3(0, 0.8, 0), Vector3(2.3, 1.6, 0.85))
	# Chaminé no telhado (Casca).
	_chimney(shell, Vector3(0.6, 5.0, -2.3), 1.0, 2.8)

	# Balcão de madeira em L no lado oeste + barris de cerveja atrás!
	Craft.block(furn, _wood, Vector3(0.75, 1.02, 3.4), Vector3(-2.05, 0.51, -0.4), Vector3.ZERO, 0.03)
	Craft.block(furn, _plank, Vector3(0.92, 0.1, 3.55), Vector3(-2.05, 1.05, -0.4), Vector3.ZERO, 0.02)
	Craft.block(furn, _wood, Vector3(1.9, 1.02, 0.7), Vector3(-2.95, 0.51, -1.85), Vector3.ZERO, 0.03)
	Craft.solid(root, Vector3(-2.05, 0.55, -0.4), Vector3(0.85, 1.1, 3.5))
	for i in 3:
		var mug_at := Vector3(-2.0, 1.18, -1.4 + float(i) * 0.9)
		Craft.lathe(furn, _gold, [Vector2(0.0, 0.0), Vector2(0.08, 0.0), Vector2(0.09, 0.18), Vector2(0.07, 0.18)], mug_at, 10)
	for i in 3:
		Craft.barrel(furn, Vector3(-3.35, 0.04, -1.2 + float(i) * 1.15), 0.92)
		Craft.solid(root, Vector3(-3.35, 0.48, -1.2 + float(i) * 1.15), Vector3(0.75, 0.9, 0.75))

	# Duas mesas de taverna com bancos, velas e pratos no lado leste.
	for tz: float in [-0.9, 1.45]:
		Craft.tavern_table(furn, Vector3(2.2, 0.04, tz))
		Craft.solid(root, Vector3(2.2, 0.42, tz), Vector3(1.15, 0.85, 1.15))
		Craft.ball(furn, Craft.mat("glow", "#ffd468", 2.2), Vector3(2.2, 0.96, tz), 0.055)

	# Janelas, placa e lanternas da fachada (Casca).
	_window(shell, Vector3(-2.6, 2.05, 3.38), 0.0, 1.2, 1.1)
	_window(shell, Vector3(2.6, 2.05, 3.38), 0.0, 1.2, 1.1)
	_window(shell, Vector3(4.38, 2.05, 0.0), PI * 0.5, 1.2, 1.1)
	_hanging_sign(shell, Vector3(1.8, 2.65, 3.38), 0.0, "Taverna")
	_door_lantern(shell, Vector3(-1.45, 2.25, 3.52))
	_door_lantern(shell, Vector3(1.45, 2.25, 3.52))
	_light(root, Vector3(0.5, 2.8, -0.3), 1.4, 9.0, Color("#ffb664"))

	Craft.bake(root)
	_bake_furnishings(furn)
	Craft.bake(shell)


# ==============================================================================
# 3. CASA & BIBLIOTECA DO ANCIÃO (-13, -12 — 6 m x 6 m — entrável!)
# ==============================================================================

func _build_elder_library() -> void:
	var b := _start_room("ElderLibrary", Vector3(-13.0, 0.0, -12.0), Vector2(3.0, 3.0), 3.4,
		_plaster, _wood_dark, _plank, _terracotta, "south", 2.2)
	var root: Node3D = b["root"]
	var shell: Node3D = b["shell"]
	var furn: Node3D = b["furn"]

	# Tapete central azul-petróleo com borda dourada.
	_box(furn, _gold, Vector3(-1.6, 0.04, -1.4), Vector3(1.6, 0.07, 1.5), false, 0.0)
	_box(furn, _teal, Vector3(-1.46, 0.06, -1.26), Vector3(1.46, 0.085, 1.36), false, 0.0)

	# 3 estantes cheias de livros coloridos nas paredes norte e oeste.
	_bookshelf(furn, Vector3(-1.3, 0.04, -2.62), 0.0)
	_bookshelf(furn, Vector3(1.3, 0.04, -2.62), 0.0)
	_bookshelf(furn, Vector3(-2.62, 0.04, 0.1), PI * 0.5)

	# Escrivaninha do Ancião com globo/astrolábio brilhante e pergaminho.
	var desk := Vector3(1.45, 0.04, -0.6)
	Craft.block(furn, _wood, Vector3(1.7, 0.1, 0.95), desk + Vector3(0, 0.78, 0), Vector3.ZERO, 0.02)
	for lx: float in [-0.72, 0.72]:
		Craft.block(furn, _wood_dark, Vector3(0.14, 0.78, 0.82), desk + Vector3(lx, 0.39, 0))
	Craft.block(furn, _linen, Vector3(0.65, 0.02, 0.45), desk + Vector3(-0.25, 0.85, 0.05), Vector3(0, 12, 0), 0.005)
	Craft.lathe(furn, _gold, [Vector2(0.0, 0.84), Vector2(0.16, 0.84), Vector2(0.05, 0.95), Vector2(0.05, 1.12)], desk + Vector3(0.45, 0, -0.1), 10)
	Craft.ball(furn, Craft.mat("glow", "#6ad8ff", 1.3), desk + Vector3(0.45, 1.24, -0.1), 0.17)
	Craft.solid(root, desk + Vector3(0, 0.45, 0), Vector3(1.75, 0.9, 1.0))

	# Baú de relíquias decorativo e cadeira.
	var c_n := Craft.node(furn, Vector3(-2.1, 0.04, 1.9), PI * 0.5)
	Props.chest(c_n, true)
	Craft.solid(root, Vector3(-2.1, 0.4, 1.9), Vector3(0.8, 0.8, 1.1))

	_window(shell, Vector3(-2.0, 1.95, 3.38), 0.0, 1.05, 1.0)
	_window(shell, Vector3(2.0, 1.95, 3.38), 0.0, 1.05, 1.0)
	_window(shell, Vector3(3.38, 1.95, 0.0), PI * 0.5, 1.1, 1.0)
	_hanging_sign(shell, Vector3(1.65, 2.55, 3.38), 0.0, "Ancião")
	_door_lantern(shell, Vector3(-1.35, 2.15, 3.52))
	_light(root, Vector3(0.0, 2.75, -0.2), 1.2, 8.0, Color("#ffd594"))

	Craft.bake(root)
	_bake_furnishings(furn)
	Craft.bake(shell)


func _bookshelf(parent: Node3D, at: Vector3, yaw: float) -> void:
	var n := Craft.node(parent, at, yaw)
	_box(n, _wood_dark, Vector3(-0.95, 0, -0.24), Vector3(0.95, 2.0, -0.16))
	for sx: float in [-0.95, 0.89]:
		_box(n, _wood, Vector3(sx, 0, -0.24), Vector3(sx + 0.06, 2.0, 0.22))
	var cols := ["#8e2430", "#2f5d70", "#4a5a3c", "#b8892a", "#6b4f9a"]
	for lvl in 4:
		var y := 0.1 + float(lvl) * 0.46
		_box(n, _wood, Vector3(-0.95, y - 0.05, -0.22), Vector3(0.95, y, 0.22))
		for k in 9:
			var bx := -0.82 + float(k) * 0.19
			_box(n, Craft.mat("cloth", cols[(k + lvl * 2) % 5]), Vector3(bx, y, -0.14), Vector3(bx + 0.13, y + 0.28 + float((k + lvl) % 3) * 0.04, 0.14), false, 0.01)
	_box(n, _wood, Vector3(-1.02, 2.0, -0.28), Vector3(1.02, 2.08, 0.26))
	Craft.solid(n, Vector3(0, 1.0, 0), Vector3(1.95, 2.05, 0.5))


# ==============================================================================
# 4. QUARTEL DA GUARDA (0, -27 — 8 m x 6 m — entrável!)
# ==============================================================================

func _build_barracks() -> void:
	var b := _start_room("Quartel_Enterable", Vector3(0.0, 0.0, -27.0), Vector2(4.0, 3.0), 3.6,
		_stone_wall, _stone_trim, Kit.surface("pedra", "#978b7a"), _slate, "south", 2.4)
	var root: Node3D = b["root"]
	var shell: Node3D = b["shell"]
	var furn: Node3D = b["furn"]

	# Mesa tática central com mapa do Ermo e peças de campanha!
	Craft.block(furn, _wood, Vector3(2.4, 0.12, 1.45), Vector3(0.2, 0.84, -0.35), Vector3.ZERO, 0.03)
	for sx: float in [-0.95, 0.95]:
		Craft.block(furn, _wood_dark, Vector3(0.16, 0.84, 1.15), Vector3(0.2 + sx, 0.42, -0.35))
	Craft.block(furn, _linen, Vector3(1.85, 0.02, 1.05), Vector3(0.2, 0.92, -0.35), Vector3.ZERO, 0.005)
	for pin: Array in [[Vector3(-0.3, 0.98, -0.5), "#c93b34"], [Vector3(0.4, 0.98, -0.1), "#2b789a"], [Vector3(0.8, 0.98, -0.6), "#e0b348"]]:
		Craft.ball(furn, Craft.mat("", pin[1]), pin[0], 0.07, Vector3(1, 1.8, 1))
	Craft.solid(root, Vector3(0.2, 0.48, -0.35), Vector3(2.45, 0.96, 1.5))

	# Dois suportes de armas e escudos na parede norte.
	for rx: float in [-1.4, 1.8]:
		var rack := Craft.node(furn, Vector3(rx, 0.04, -2.55))
		for sx: float in [-0.95, 0.95]:
			Craft.tube(rack, _wood_dark, [Vector3(sx, 0, 0), Vector3(sx, 1.4, 0)], 0.06, 7)
		Craft.tube(rack, _wood, [Vector3(-1.0, 1.2, 0), Vector3(1.0, 1.2, 0)], 0.045, 7)
		for k in 3:
			var x := -0.6 + float(k) * 0.4
			Craft.tube(rack, _wood, [Vector3(x, 0.05, 0.14), Vector3(x, 1.9, -0.05)], 0.028, 6)
			Craft.lathe(rack, _iron, [Vector2(0.05, 1.88), Vector2(0.09, 2.0), Vector2(0.0, 2.25)], Vector3(x, 0, -0.05), 8)
		Craft.ball(rack, _teal, Vector3(0.62, 0.72, 0.12), 0.36, Vector3(1.0, 1.15, 0.2))
		Craft.ball(rack, _gold, Vector3(0.62, 0.72, 0.2), 0.11)
		Craft.solid(rack, Vector3(0, 0.65, 0), Vector3(2.0, 1.3, 0.5))

	# Duas camas dos guardas no lado oeste.
	for bz: float in [-1.5, 1.1]:
		var bed := Craft.node(furn, Vector3(-2.75, 0.04, bz), PI * 0.5)
		Craft.block(bed, _wood, Vector3(1.05, 0.35, 2.05), Vector3(0, 0.22, 0), Vector3.ZERO, 0.04)
		Craft.block(bed, _linen, Vector3(0.95, 0.18, 1.9), Vector3(0, 0.46, 0), Vector3.ZERO, 0.05)
		Craft.block(bed, _teal, Vector3(0.98, 0.2, 1.3), Vector3(0, 0.49, 0.28), Vector3.ZERO, 0.05)
		Craft.solid(bed, Vector3(0, 0.35, 0), Vector3(1.1, 0.7, 2.1))

	_window(shell, Vector3(-2.5, 2.05, 3.38), 0.0, 1.0, 1.1)
	_window(shell, Vector3(2.5, 2.05, 3.38), 0.0, 1.0, 1.1)
	_hanging_sign(shell, Vector3(1.8, 2.65, 3.38), 0.0, "Quartel")
	_door_lantern(shell, Vector3(-1.45, 2.25, 3.52))
	_door_lantern(shell, Vector3(1.45, 2.25, 3.52))
	_light(root, Vector3(0.2, 2.8, -0.3), 1.25, 9.0, Color("#ffd698"))

	Craft.bake(root)
	_bake_furnishings(furn)
	Craft.bake(shell)


# ==============================================================================
# 5. EMPÓRIO & BOTICÁRIO / MERCADO (14, 13 — 6 m x 6 m, porta norte — entrável!)
# ==============================================================================

func _build_apothecary() -> void:
	var b := _start_room("Mercado_Enterable", Vector3(14.0, 0.0, 13.0), Vector2(3.0, 3.0), 3.4,
		_plaster, _wood_dark, _plank, _terracotta, "north", 2.2)
	var root: Node3D = b["root"]
	var shell: Node3D = b["shell"]
	var furn: Node3D = b["furn"]

	# Tapete carmesim + balcão de boticário no fundo sul/oeste com poções brilhantes!
	_box(furn, _red, Vector3(-1.2, 0.04, -1.6), Vector3(1.6, 0.075, 1.0), false, 0.0)
	Craft.block(furn, _wood, Vector3(3.2, 1.0, 0.78), Vector3(-0.2, 0.5, 1.6), Vector3.ZERO, 0.03)
	Craft.block(furn, _plank, Vector3(3.35, 0.1, 0.92), Vector3(-0.2, 1.04, 1.6), Vector3.ZERO, 0.02)
	Craft.solid(root, Vector3(-0.2, 0.55, 1.6), Vector3(3.3, 1.1, 0.9))

	# Prateleiras de poções brilhantes na parede oeste (-X).
	var shelf := Craft.node(furn, Vector3(-2.6, 0.04, -0.2), PI * 0.5)
	_box(shelf, _wood_dark, Vector3(-1.5, 0, -0.22), Vector3(1.5, 2.0, -0.14))
	var pot_cols := ["#3cc8f0", "#e64a52", "#52d67a", "#f0b840", "#b068eb"]
	for lvl in 3:
		var y := 0.35 + float(lvl) * 0.55
		_box(shelf, _wood, Vector3(-1.5, y - 0.05, -0.2), Vector3(1.5, y, 0.24))
		for k in 7:
			var px := -1.2 + float(k) * 0.4
			Craft.ball(shelf, Craft.mat("glow", pot_cols[(k + lvl) % 5], 0.85), Vector3(px, y + 0.14, 0.02), 0.11, Vector3(0.9, 1.2, 0.9))
	Craft.solid(shelf, Vector3(0, 1.0, 0), Vector3(3.0, 2.0, 0.48))

	# Frascos no balcão + caixotes de mercadoria a leste.
	for i in 4:
		Craft.ball(furn, Craft.mat("glow", pot_cols[i % 5], 0.95), Vector3(-1.2 + float(i) * 0.65, 1.2, 1.55), 0.1, Vector3(0.85, 1.25, 0.85))
	for z: float in [-1.1, 0.2]:
		Craft.block(furn, _wood, Vector3(0.85, 0.72, 0.85), Vector3(2.2, 0.4, z), Vector3(0, 12, 0), 0.03)
		for k in 4:
			Craft.ball(furn, Craft.mat("", ["#e86a32", "#d94234", "#e8c43a"][(k + int(z)) % 3]),
				Vector3(2.05 + float(k % 2) * 0.28, 0.82, z - 0.14 + float(k / 2) * 0.28), 0.11)
		Craft.solid(root, Vector3(2.2, 0.4, z), Vector3(0.9, 0.8, 0.9))

	# Toldo listrado sobre a porta norte + placa + lanternas.
	Craft.block(root, _teal, Vector3(2.9, 0.1, 1.15), Vector3(0, 2.68, -3.72), Vector3(-18, 0, 0), 0.02)
	_hanging_sign(root, Vector3(-1.75, 2.55, -3.38), PI, "Mercado")
	_door_lantern(root, Vector3(1.4, 2.15, -3.52))
	_window(shell, Vector3(0.0, 1.95, 3.38), 0.0, 1.3, 1.05)
	_window(shell, Vector3(3.38, 1.95, 0.0), PI * 0.5, 1.2, 1.05)
	_light(root, Vector3(0.0, 2.75, 0.0), 1.25, 8.5, Color("#ffe0a6"))

	Craft.bake(root)
	_bake_furnishings(furn)
	Craft.bake(shell)


# ==============================================================================
# 6. MELHORIAS VISUAIS NA VILA (Jardins, Pérgola, Placas de Direção)
# ==============================================================================

func _village_upgrades() -> void:
	var root := Craft.node(self)
	root.name = "VillagePolish"

	# Pérgola florida com bancos no canto livre sudeste da vila (21.5, 25.0).
	var perg := Craft.node(root, Vector3(21.5, 0.0, 25.0), -0.3)
	for sx: float in [-2.2, 2.2]:
		for sz: float in [-1.5, 1.5]:
			Craft.block(perg, _stone_trim, Vector3(0.42, 0.32, 0.42), Vector3(sx, 0.16, sz), Vector3.ZERO, 0.04)
			Craft.tube(perg, _wood_dark, [Vector3(sx, 0.3, sz), Vector3(sx, 2.65, sz)], 0.095, 7)
			Craft.solid(perg, Vector3(sx, 1.2, sz), Vector3(0.35, 2.4, 0.35))
	for sz: float in [-1.5, 1.5]:
		Craft.block(perg, _wood, Vector3(5.0, 0.14, 0.14), Vector3(0, 2.68, sz), Vector3.ZERO, 0.02)
	for i in 6:
		Craft.block(perg, _wood, Vector3(0.12, 0.12, 3.6), Vector3(-2.1 + float(i) * 0.84, 2.8, 0), Vector3.ZERO, 0.02)
	var leaf := Craft.mat("", "#468238")
	for i in 10:
		var vx := -2.0 + float(i) * 0.44
		Craft.ball(perg, leaf, Vector3(vx, 2.92, sin(float(i) * 1.5) * 0.9), 0.34, Vector3(1.2, 0.42, 1.2))
		if i % 2 == 0:
			Craft.ball(perg, Craft.mat("", ["#e87898", "#f2c84a", "#f4f0e4"][i % 3]), Vector3(vx, 3.04, sin(float(i) * 1.5) * 0.8), 0.14)
	for sz: float in [-0.75, 0.75]:
		Craft.block(perg, _plank, Vector3(2.2, 0.1, 0.5), Vector3(0, 0.48, sz), Vector3.ZERO, 0.02)
		Craft.solid(perg, Vector3(0, 0.35, sz), Vector3(2.2, 0.7, 0.55))
	Craft.lamp_post(perg, Vector3(2.9, 0.0, 1.9), Vector3.ZERO)

	# Canteiros de pedra florida emoldurando a rua da praça para o castelo e para o adro da igreja.
	for at: Vector3 in [Vector3(-3.8, 0, -12.0), Vector3(-8.2, 0, 4.4), Vector3(-16.5, 0, 22.5), Vector3(-16.5, 0, 32.5)]:
		Craft.lathe(root, _stone_trim, [Vector2(0.0, 0.0), Vector2(0.72, 0.0), Vector2(0.76, 0.42), Vector2(0.64, 0.46), Vector2(0.0, 0.4)], at, 10)
		Craft.lathe(root, _stone_trim, [Vector2(0.80, 0.36), Vector2(0.86, 0.42), Vector2(0.86, 0.50), Vector2(0.70, 0.52), Vector2(0.68, 0.40)], at, 20)
		# Folhagem em tufos e flores miúdas espalhadas, em vez de uma bola só.
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(at)
		for k in 26:
			var a := k * 2.39996
			var r := 0.62 * sqrt((k + 0.5) / 26.0)
			var y := 0.50 + 0.26 * (1.0 - r / 0.68)
			Craft.ball(root, Craft.mat("", ["#3f7d36", "#569645", "#2f6630"][k % 3]), at + Vector3(cos(a) * r, y, sin(a) * r), rng.randf_range(0.12, 0.17), Vector3(1.0, 0.8, 1.0))
			if k % 3 != 0:
				var bloom := Craft.mat("", ["#e65a78", "#f4c848", "#f4f0e4"][(k + int(at.z)) % 3])
				Craft.ball(root, bloom, at + Vector3(cos(a + 0.2) * r, y + 0.14, sin(a + 0.2) * r), rng.randf_range(0.045, 0.065), Vector3(1.1, 0.7, 1.1))
		Craft.solid(root, at + Vector3(0, 0.4, 0), Vector3(1.2, 0.8, 1.2))

	# Poste direcional na praça apontando os principais pontos entráveis.
	var sign_p := Vector3(-8.6, 0.0, 7.6)
	Craft.tube(root, _wood_dark, [sign_p, sign_p + Vector3(0, 2.3, 0)], [0.09, 0.075], 7)
	Craft.block(root, _wood, Vector3(1.25, 0.24, 0.08), sign_p + Vector3(-0.4, 2.02, 0.06), Vector3(0, 32, 0), 0.02)
	Craft.block(root, _wood, Vector3(1.25, 0.24, 0.08), sign_p + Vector3(0.35, 1.68, 0.06), Vector3(0, -18, 0), 0.02)
	Craft.solid(root, sign_p + Vector3(0, 1.0, 0), Vector3(0.35, 2.0, 0.35))
	var dir_lbl := Label3D.new()
	dir_lbl.text = "↙ Igreja  ·  ↑ Taverna & Castelo"
	dir_lbl.font_size = 28
	dir_lbl.outline_size = 6
	dir_lbl.pixel_size = 0.0042
	dir_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	dir_lbl.modulate = Color("#f3e6c4")
	dir_lbl.position = sign_p + Vector3(0, 2.55, 0)
	dir_lbl.visibility_range_end = 36.0
	root.add_child(dir_lbl)
	Craft.bake(root)


# ==============================================================================
# 7. MORADORES DENTRO DOS PRÉDIOS (Padre, Taverneira, Ancião e Boticária)
# ==============================================================================

func _build_interior_npcs() -> void:
	for spec: Array in [
		["PadreMateus", "Padre Mateus / Father Mateus", CHURCH_AT + Vector3(-3.0, 0.08, -1.6),
			"mage", Color("#58467a"), {"skin": "oliva", "hair": "careca", "beard": "media", "hair_color": "grisalho", "feet": "sapatos"}, -PI * 0.5,
			"Que a luz guarde seus passos no Ermo. Aproxime-se do altar para rezar e recuperar suas forças. / May light watch your steps. Approach the altar to pray and restore your strength."],
		["TaverneiraMarta", "Marta, taverneira / Innkeeper Marta", Vector3(-2.75, 0.06, -16.2),
			"merchant", Color("#9a3d34"), {"skin": "clara", "body_type": "feminino", "hair": "medio", "hair_color": "ruivo", "feet": "botas"}, -PI * 0.5,
			"Entre e se aqueça perto da lareira! O ensopado está no fogo e os barris estão cheios. / Come in and warm up by the hearth! Stew is simmering and the kegs are full."],
		["AnciaoOswaldo", "Ancião Oswaldo / Elder Oswaldo", Vector3(-11.55, 0.06, -13.6),
			"mage", Color("#2a5d66"), {"skin": "morena", "hair": "medio", "beard": "longa", "hair_color": "grisalho", "feet": "sapatos"}, 0.25,
			"Estes livros guardam a memória do Ermo desde antes da Mina Desabada. Sinta-se em casa na biblioteca. / These books keep Ermo's memory from before the mine collapsed. Make yourself at home."],
		["BoticariaBeatriz", "Beatriz, boticária / Apothecary Beatriz", Vector3(13.8, 0.06, 15.45),
			"merchant", Color("#3c7a62"), {"skin": "pessego", "body_type": "feminino", "hair": "medio", "hair_color": "preto", "feet": "sapatos"}, PI,
			"Frascos recém-destilados! Se precisar preparar poções para a estrada, fale com o mercador na banca lá fora. / Freshly brewed flasks! To craft potions for the road, see the merchant at the stalls outside."],
	]:
		var who := Resident.new()
		who.name = spec[0]
		who.display_name = spec[1]
		var world_spot := to_global(spec[2] as Vector3)
		who.stops.append(world_spot)
		who.uniform = [spec[3], spec[4]]
		who.appearance = spec[5]
		who.deck_yaw = spec[6]
		who.story = spec[7]
		if spec[0] == "BoticariaBeatriz":   # ela entrega a armadura do Médico de Cobre
			who.set_meta("contact", "apothecary")
			who.add_to_group("journal_contacts")
			who.add_child(preload("res://scripts/world/quest_mark.gd").new())
		add_child(who)
		await WorldBuild.breathe()


# ==============================================================================
# ALTAR INTERATIVO DA IGREJA (Restaura Vida e Mana com bênção dourada!)
# ==============================================================================

class ChurchAltar extends Node3D:
	func _ready() -> void:
		add_to_group("interactable")

	func distance_to(point: Vector3) -> float:
		return Vector2(point.x - global_position.x, point.z - global_position.z).length()

	func interaction_radius() -> float:
		return 2.6

	func interaction_info(_player: Node) -> Dictionary:
		var director := get_tree().get_first_node_in_group("director")
		if director == null or not bool(director.call("is_running")):
			return {}
		return {"kind": "church_altar", "priority": 3, "hold": 0.65, "ok": true,
			"text": "Rezar no altar · restaurar vida e mana / Pray at the altar · restore health & mana"}

	@rpc("any_peer", "call_local", "reliable")
	func request_use() -> void:
		if not multiplayer.is_server():
			return
		var director := get_tree().get_first_node_in_group("director")
		if director == null or not bool(director.call("is_running")):
			return
		var peer := maxi(multiplayer.get_remote_sender_id(), 1)
		var player: Node3D = director.call("player_for_peer", peer)
		if player == null or player.global_position.distance_to(global_position) > 4.2:
			return
		var max_hp: float = float(player.get("max_health"))
		var max_mp: float = float(player.get("max_mana"))
		if player.has_method("heal_from_server"):
			player.call("heal_from_server", max_hp)
		else:
			player.set("health", max_hp)
		if player.has_method("restore_mana_from_server"):
			player.call("restore_mana_from_server", max_mp)
		else:
			player.set("mana", max_mp)
		_blessed.rpc(player.global_position)
		director.rpc_id(peer, "_rpc_event", "victory", "Bênção do Ermo: vida e mana restauradas! / Blessing of Ermo: health and mana restored!")

	@rpc("authority", "call_local", "reliable")
	func _blessed(at: Vector3) -> void:
		var scene := get_tree().current_scene
		if scene != null:
			PixelFx.emit(scene, at + Vector3(0, 1.0, 0), "collect")
			Fx.floating_text(scene, at + Vector3(0, 2.4, 0), "Abençoado!", Color("#ffe07a"), 28)

extends RefCounted
## Veste os NPCs manequins (o mesmo corpo modificável do jogador). Cada papel é uma roupa
## inteira costurada em volta do corpo por tools/alfaiate/npcs.py: manga e calça são a própria
## pele inflada (nada de ombro ou braço de fora), placa é presa inteira a um osso e o pano
## solto balança (cloth_motion.gd). A roupa acompanha peso, músculo e corpo feminino.
## Mudou um molde? Rode: python tools/alfaiate/npcs.py [papel]

const DIR := "res://assets/characters/hero/uniforms/%s.glb"
const Sculpt = preload("res://scripts/player/body_sculpt.gd")
const ClothMotion = preload("res://scripts/player/cloth_motion.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")
## Libré da vila: verde-azulado e dourado. Nenhum jogador usa essas cores juntas,
## então o NPC se separa de longe. O capitão troca o verde pelo carmesim.
const TEAL := Color("#1d6a70")
const TEAL_DEEP := Color("#134a4f")
const GOLD := Color("#f2c14e")
const CRIMSON := Color("#9c2b2b")

const FILES := {"guard": "guarda", "knight": "cavaleiro", "captain": "capitao", "royal": "capitao", "king": "rei",
		"smith": "ferreiro", "merchant": "mercador", "mage": "mago", "sailor": "marinheiro", "fisher": "pescador"}
## Regiões do corpo que a roupa cobre por inteiro (ver toon_character.gdshader): tronco, pelve,
## braço, coxa, canela e pé. Antebraço e mão ficam: a manga acaba no punho.
const COVERED := [3, 4, 5, 8, 9, 10]
const SHOWN := {"smith": [3, 5]}                 # manga curta e gola aberta: essa pele aparece
const NO_HAIR := ["knight", "captain", "royal"]  # elmo: o cabelo não cabe embaixo
## altura da boca do chapéu: acima dela o cabelo é cortado (ver assenta() em tools/alfaiate/npcs.py)
const HAT_LINE := {"guard": 1.738, "king": 1.738, "mage": 1.738, "sailor": 1.738, "fisher": 1.738}
## material da peça -> [superfície do shader, metal, tinge com a cor do morador]
const STUFF := {
	"Mat_Pano": [2, 0.0, false], "Mat_PanoTinto": [2, 0.0, true], "Mat_Couro": [4, 0.0, false],
	"Mat_Metal": [5, 1.0, false], "Mat_Malha": [5, 0.55, false], "Mat_Brilho": [4, 0.0, false],
}

static var _mats := {}
static var _scenes := {}


## role: uma chave de FILES; color: cor da facção ou do morador.
static func dress(visual: Node3D, role: String, color: Color) -> void:
	var model: Node3D = visual.get("model")
	if model == null or not FILES.has(role):
		return
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	var sk: Skeleton3D = found[0]
	# NPC não precisa da silhueta atrás do cenário: a própria roupa a acionaria.
	visual.call("disable_xray")
	var look: Dictionary = visual.get("appearance")
	_strip(visual, model, role)
	if HAT_LINE.has(role):
		visual.call("_fit_hair_under_hat", HAT_LINE[role], 0.6)
	if not _scenes.has(role):
		_scenes[role] = load(DIR % FILES[role])
	var packed := _scenes[role] as PackedScene
	if packed == null:
		push_warning("Roupa de NPC não encontrada: " + role)
		return
	var shapes := Appearance.blend_shapes(look)
	var piece := packed.instantiate()
	var worn: Array = []
	for mi: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		mi.get_parent().remove_child(mi)
		mi.owner = null
		sk.add_child(mi)
		mi.skeleton = NodePath("..")
		if Appearance.is_feminine(look):
			mi.mesh = Sculpt.garment(mi.mesh as ArrayMesh, mi.skin, sk)
		for i in mi.mesh.get_blend_shape_count():
			mi.set_blend_shape_value(i, float(shapes.get(str(mi.mesh.get_blend_shape_name(i)), 0.0)))
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, _material(visual, mi.mesh.surface_get_material(s).resource_name, color))
		if visual.is_in_group("npc_bodies"):
			mi.lod_bias = 1.5
			mi.visibility_range_end = 95.0
		worn.append(mi)
	piece.free()
	ClothMotion.ensure(sk, worn)
	visual.set_meta("uniform", role)


## Tira a roupa de base e esconde a pele que fica coberta.
static func _strip(visual: Node3D, model: Node3D, role: String) -> void:
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var kind := str(mi.name).get_slice("__", 0)
		if kind in ["top", "bottom", "feet", "gloves"] or (kind == "hair" and role in NO_HAIR):
			mi.visible = false
		elif role in NO_HAIR and str(mi.name) == "Body":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hidden := 0
	for region: int in COVERED:
		if not region in SHOWN.get(role, []):
			hidden |= 1 << region
	for m: ShaderMaterial in visual.get("_toon"):
		if int(m.get_shader_parameter("sculpt_surface") if m.get_shader_parameter("sculpt_surface") != null else 0) != 1:
			continue
		m.set_shader_parameter("hidden_regions", hidden | int(m.get_shader_parameter("hidden_regions")))
		m.set_shader_parameter("neck_seam_fill", true)
		if m.next_pass is ShaderMaterial:
			m.next_pass.set_shader_parameter("hidden_regions", hidden | int(m.next_pass.get_shader_parameter("hidden_regions")))


## Um material por tecido e cor, repartido entre todos os moradores.
static func _material(visual: Node3D, kind: String, color: Color) -> ShaderMaterial:
	var spec: Array = STUFF.get(kind, STUFF["Mat_Pano"])
	var dye := color if spec[2] else Color.WHITE
	var in_world: bool = visual.get("in_world")
	var key := "%s:%s:%s" % [kind, dye.to_html(), in_world]
	if _mats.has(key):
		return _mats[key]
	var reference := color if spec[2] else {4: Color("#6a452c"), 5: Color("#8b909a")}.get(spec[0], Color("#a89a80")) as Color
	var m: ShaderMaterial = visual.call("_sculpt_mat", reference, spec[0])
	(visual.get("_toon") as Array).erase(m)      # é de todos: o piscar de um não acende os outros
	m.set_shader_parameter("use_vertex_color", true)
	m.set_shader_parameter("dye", dye)
	if spec[1] > 0.0:
		m.set_shader_parameter("metal", spec[1])
		m.set_shader_parameter("metal_detail", visual.get("METAL_DETAIL"))
		m.set_shader_parameter("metal_normal", visual.get("METAL_NORMAL"))
		m.set_shader_parameter("metal_detail_strength", 0.10)
		m.set_shader_parameter("metal_normal_strength", 0.035)
		m.set_shader_parameter("paint_variation", 0.0)
	if kind == "Mat_Brilho":
		m.set_shader_parameter("self_light", 0.45)
	_mats[key] = m
	return m

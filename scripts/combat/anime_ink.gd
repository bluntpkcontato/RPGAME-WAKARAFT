extends RefCounted
## Contorno de anime para qualquer modelo 3D (armas, roupas de NPC, monstros): marca o
## modelo no stencil e desenha a linha só por fora da silhueta. O corpo do herói usa o
## mesmo shader como next_pass (created_hero_visual.gd).

const OUTLINE := preload("res://shaders/toon_outline.gdshader")
const OUTLINE_MOB := preload("res://shaders/toon_outline_mob.gdshader")
const INNER_HERO := preload("res://shaders/ink_inner_hero.gdshader")
const INNER_MOB := preload("res://shaders/ink_inner_mob.gdshader")
## Liga/desliga as linhas internas (passada de tela, uma por viewport).
static var inner_lines := true
const HERO := 1
const MOB := 2

static var _lines := {}
static var _marked := {}


static func line(stencil := HERO, px := 4.2) -> ShaderMaterial:
	var key := "%d:%.1f" % [stencil, px]
	if not _lines.has(key):
		var m := ShaderMaterial.new()
		m.shader = OUTLINE_MOB if stencil == MOB else OUTLINE
		m.set_shader_parameter("outline_px", px)
		m.render_priority = 1
		_lines[key] = m
	return _lines[key]


## Faz um material gravar o número do personagem no stencil (copia, sem mexer no original).
static func mark(material: Material, stencil := HERO) -> Material:
	if not material is BaseMaterial3D:
		return material
	var key := "%d:%d" % [material.get_instance_id(), stencil]
	if not _marked.has(key):
		var copy := material.duplicate() as BaseMaterial3D
		copy.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
		copy.stencil_flags = BaseMaterial3D.STENCIL_FLAG_WRITE
		copy.stencil_reference = stencil
		var old := copy.next_pass as BaseMaterial3D
		if old != null and old.grow:   # o casco antigo sai: entra o contorno novo
			copy.next_pass = null
		_marked[key] = copy
	return _marked[key]


## Contorna todas as malhas de `root` (arma, escudo, peça de roupa...).
static func ink(root: Node, stencil := HERO, px := 4.2) -> void:
	if root == null:
		return
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null or mi.has_meta("no_ink"):
			continue
		if mi.material_override != null:
			mi.material_override = mark(mi.material_override, stencil)
		else:
			for i in mi.mesh.get_surface_count():
				var source := mi.get_surface_override_material(i)
				if source == null:
					source = mi.mesh.surface_get_material(i)
				if source != null:
					mi.set_surface_override_material(i, mark(source, stencil))
		mi.material_overlay = line(stencil, px)


## Linhas internas: um quadro de tela por viewport (não por personagem), que traça as quinas e
## dobras só onde o stencil marca herói/NPC (1) ou monstro (2). Chame de quem é desenhado.
static func ensure_inner_lines(from: Node) -> void:
	if not inner_lines or from == null or not from.is_inside_tree():
		return
	var vp := from.get_viewport()
	if vp == null or vp.has_meta("ink_inner"):
		return
	var quad := MeshInstance3D.new()
	quad.name = "InkInner"
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	quad.mesh = qm
	quad.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))   # nunca some por corte
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hero := ShaderMaterial.new()
	hero.shader = INNER_HERO
	hero.render_priority = 2
	# a malha do herói (escultura reduzida) tem vincos miúdos: com a dobra no padrão eles
	# viravam riscos na pele; no herói fica só o traço de quina (braço sobre o tronco, placas)
	hero.set_shader_parameter("crease_strength", 0.0)
	var mob := ShaderMaterial.new()
	mob.shader = INNER_MOB
	mob.render_priority = 2
	hero.next_pass = mob
	quad.material_override = hero
	vp.set_meta("ink_inner", quad)
	vp.add_child.call_deferred(quad)

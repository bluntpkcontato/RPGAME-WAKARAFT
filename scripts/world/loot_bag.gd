extends Node3D
## A sacolinha no chão: pano amarrado, com brilho dourado quando tem item raro.
## O conteúdo fica em scripts/game/loot.gd.

const Ink = preload("res://scripts/combat/anime_ink.gd")
const Low = preload("res://scripts/core/low_poly.gd")
static var _pouch: ArrayMesh
static var _cloths := {}      # cor -> material: um novo por sacolinha recompilava o shader (20 ms)
const CLOTH := Color("#8a5a34")
const CLOTH_RARE := Color("#a8742c")
const TIE := Color("#e8c66a")

var id := 0
var rare := false
var _body: Node3D
var _glint: OmniLight3D


func _ready() -> void:
	add_to_group("interactable")
	_body = Node3D.new()
	add_child(_body)
	var cloth := CLOTH_RARE if rare else CLOTH
	# Bolsa de couro facetada, franzida sob a corda. Uma malha compartilhada.
	if _pouch == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)
		var rings := [Vector2(0.0, 0.0), Vector2(0.18, 0.0), Vector2(0.265, 0.105),
			Vector2(0.245, 0.24), Vector2(0.095, 0.375), Vector2(0.155, 0.48), Vector2(0.0, 0.44)]
		for i in 10:
			for j in rings.size() - 1:
				var a := _vertex(rings[j], i)
				var b := _vertex(rings[j], i+1)
				var c := _vertex(rings[j+1], i)
				var e := _vertex(rings[j+1], i+1)
				if j > 0:
					for v: Vector3 in [a, b, c]:
						st.add_vertex(v)
				if j < rings.size() - 2:
					for v: Vector3 in [b, e, c]:
						st.add_vertex(v)
		st.generate_normals()
		_pouch = st.commit()
	_part(_pouch, cloth, Vector3.ZERO)
	var cord := Low.material(TIE, 0.24, 0.18)
	Low.limb(_body, cord, Vector3.UP * 0.345, Vector3.UP * 0.397, 0.139, 0.12, 10)
	for side: float in [-1.0, 1.0]:
		Low.limb(_body, cord, Vector3(0, 0.37, 0.1), Vector3(side * 0.08, 0.22, 0.22), 0.019, 0.013, 5)
	Low.box(_body, cord, Vector3(0.085, 0.085, 0.05), Vector3(0, 0.31, 0.16), Vector3(0, 0, 45))
	Ink.ink(_body, Ink.HERO, 2.4)
	if rare:
		_glint = OmniLight3D.new()
		_glint.light_color = TIE
		_glint.omni_range = 2.6
		_glint.position.y = 0.9
		add_child(_glint)
	# cai do corpo com um pulinho
	_body.scale = Vector3.ONE * 0.2
	var tween := create_tween()
	_body.position.y = 0.0
	_body.rotation.y = 0.35
	tween.tween_property(_body, "position:y", 0.32, 0.18).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(_body, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK)
	tween.tween_property(_body, "position:y", 0.0, 0.2).set_ease(Tween.EASE_IN)


func _vertex(ring: Vector2, i: int) -> Vector3:
	var a := TAU * i / 10.0
	var r := ring.x * (1.0 + (0.08 if i % 2 == 0 else -0.08))
	return Vector3(cos(a) * r, ring.y, sin(a) * r * 0.84)


func _part(mesh: Mesh, color: Color, at: Vector3) -> void:
	var node := MeshInstance3D.new()
	var material: StandardMaterial3D = _cloths.get(color)
	if material == null:
		material = _cloth(color)
		_cloths[color] = material
	node.mesh = mesh
	node.material_override = material
	node.position = at
	_body.add_child(node)


static func _cloth(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	material.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 0.2
	return material


func _process(_delta: float) -> void:
	if _glint != null:
		_glint.light_energy = 1.1 + sin(Time.get_ticks_msec() / 220.0) * 0.6


func distance_to(point: Vector3) -> float:
	return point.distance_to(global_position)


func interaction_radius() -> float:
	return 1.8


func interaction_info(_player: Node) -> Dictionary:
	return {"kind": "loot", "priority": 5, "hold": 0.01, "ok": true,
		"text": "Pegar tudo  ·  [V] Examinar / Take all  ·  [V] Inspect"}

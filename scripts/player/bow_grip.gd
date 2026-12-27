extends SkeletonModifier3D
## Arco do Patrulheiro na mão esquerda: mantém o arco em pé, desenha a corda (que segue a
## mão direita enquanto puxa) e a flecha armada. Os ossos não guardam o giro do punho do
## Mixamo, então a mão é orientada aqui.

## Origem e eixos do arco no espaço do osso hand.l: +Y do arco = lado do polegar,
## +X (lado da corda) = contrário aos dedos.
const HOLD := Transform3D(Basis(Vector3.DOWN, Vector3.RIGHT, Vector3.BACK), Vector3(-0.005, 0.072, -0.012))
const NOCK_TOP := Vector3(0.278, 0.505, 0.0)      # amarras da corda (ranger_bow_relief.py)
const NOCK_BOTTOM := Vector3(0.278, -0.482, 0.0)
const NOCK_REST := Vector3(0.278, 0.012, 0.0)
const REACH := 0.66            # do punho à ponta do arco
const PINCH := Vector3(0.0, 0.07, -0.012)         # onde a mão direita prende a corda (hand.r)
const ARROW := 0.92  # shaft extends beyond the grip at full draw

## Cada arco pode ter as amarras em outro lugar (GameData.WEAPON_RIG); sem isso, as do arco de classe.
var nock_top := NOCK_TOP
var nock_bottom := NOCK_BOTTOM
var nock_rest := NOCK_REST
var reach := REACH
var fingers: Array[int] = []   # raízes dos dedos esculpidos da mão esquerda
var hand := -1
var lower := -1
var draw_hand := -1
var cant := 0.1                # quanto o alto do arco abre para o lado
var lean := 0.5                # quanto o alto do arco cai para a frente
var pulling := false
var aiming := false
var _cant_now := 0.1
var _lean_now := 0.5
var _strings: Array[MeshInstance3D] = []
var _arrow: Node3D


func apply_rig(rig: Dictionary) -> void:
	nock_top = rig.get("nock_top", NOCK_TOP)
	nock_bottom = rig.get("nock_bottom", NOCK_BOTTOM)
	nock_rest = rig.get("nock_rest", NOCK_REST)
	reach = float(rig.get("reach", REACH))


## Cria a corda e a flecha como filhas do arco.
func setup(bow: Node3D) -> void:
	var cord := _material(Color("#d9b77a"))
	for i in 2:
		_strings.append(_cylinder(bow, 0.006, 0.006, cord))
	_arrow = Node3D.new()
	bow.add_child(_arrow)
	# a flecha é montada no próprio eixo (+Y = ponta), da corda em direção ao alvo
	var shaft := _cylinder(_arrow, 0.008, 0.008, _material(Color("#8a5a33")))
	_span(shaft, Vector3.ZERO, Vector3(0, ARROW, 0))
	var head := _cylinder(_arrow, 0.0, 0.028, _material(Color("#c9ced6")))
	_span(head, Vector3(0, ARROW, 0), Vector3(0, ARROW + 0.08, 0))
	var feather := _material(Color("#c9452f"))
	for turn: float in [0.0, PI * 0.5]:
		var vane := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.05, 0.11, 0.004)
		vane.mesh = box
		vane.material_override = feather
		vane.position = Vector3(0, 0.08, 0)
		vane.rotation.y = turn
		_arrow.add_child(vane)
	_arrow.visible = false
	_string_to(nock_rest)


func _material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.7
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 0.25
	return m


func _cylinder(parent: Node3D, top: float, bottom: float, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = 1.0
	mesh.radial_segments = 6
	mesh.rings = 1
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	parent.add_child(node)
	return node


## Estica um cilindro de 1 m entre dois pontos.
func _span(node: Node3D, a: Vector3, b: Vector3) -> void:
	var along := b - a
	var side := along.cross(Vector3.BACK)
	if side.length_squared() < 0.000001:
		side = along.cross(Vector3.RIGHT)
	side = side.normalized()
	node.transform = Transform3D(Basis(side, along, side.cross(along.normalized())), (a + b) * 0.5)


func _string_to(nock: Vector3) -> void:
	_span(_strings[0], nock_top, nock)
	_span(_strings[1], nock, nock_bottom)


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	for bone in fingers:
		skeleton.set_bone_pose_scale(bone, Vector3.ONE * 0.01)
	_cant_now = move_toward(_cant_now, cant, delta * 6.0)
	_lean_now = move_toward(_lean_now, lean, delta * 8.0)
	# arco em pé; o punho segue a linha do antebraço. Se a ponta fosse entrar no chão
	# (agachado, caído), o arco deita mais para a frente.
	var pinch := skeleton.get_bone_global_pose(draw_hand) * PINCH
	var tipped := _lean_now
	for i in 6:
		_turn_hand(skeleton, Vector3(_cant_now, 1.0, tipped).normalized(), pinch)
		var bow := skeleton.get_bone_global_pose(hand) * HOLD
		if minf((bow * Vector3(0, -reach, 0)).y, (bow * nock_bottom).y) >= 0.02:
			break
		tipped += 0.6
	if _strings.is_empty():
		return
	var nock := nock_rest
	if pulling:
		var local := (skeleton.get_bone_global_pose(hand) * HOLD).affine_inverse() * pinch
		if local.x > nock_rest.x - 0.03 and absf(local.y) < 0.55 and absf(local.z) < 0.35:
			nock = local
	_string_to(nock)
	var drawn := nock != nock_rest
	_arrow.visible = drawn
	if drawn:
		var aim := (Vector3(0.0, 0.03, 0.035) - nock).normalized()
		_arrow.transform = Transform3D(Basis(Quaternion(Vector3.UP, aim)), nock)


func _turn_hand(skeleton: Skeleton3D, up: Vector3, pinch: Vector3) -> void:
	var at := skeleton.get_bone_global_pose(hand)
	var forearm := (at.origin - skeleton.get_bone_global_pose(lower).origin).normalized()
	var toward := forearm + Vector3(0, 0, 0.3)
	# Align the side of the bow that carries the string with the draw hand.
	# Run-cycle forearm rotation alone can turn the string away from the fingers.
	if aiming:
		var draw_axis := at.origin - pinch
		if draw_axis.length_squared() > 0.01:
			toward = draw_axis.normalized()
	toward = (toward - up * toward.dot(up)).normalized()
	var wanted := Basis(up, toward, up.cross(toward))
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(hand))
	skeleton.set_bone_pose_rotation(hand, (parent.basis.orthonormalized().inverse() * wanted).get_rotation_quaternion())

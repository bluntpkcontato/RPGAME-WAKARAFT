extends SkeletonModifier3D
## Duas espadas: as lâminas nunca se atravessam. Roda por último; quando elas chegam perto,
## cada punho gira um pouco para lados opostos, e volta sozinho quando se afastam.
const GAP := 0.20            # distância mínima entre os eixos das duas lâminas (m)
const NEAR := 0.34           # daqui para dentro o lado de cada uma fica decidido
const TURN_MAX := 38.0       # graus que cada punho pode girar
const SPEED := 40.0

var hands: Array[int] = []   # direita, esquerda
var blades := []             # [guarda, ponta] de cada uma, no espaço da mão
var _side := Vector3.ZERO    # para onde vai a direita; não muda enquanto estão perto
var _push := 0.0


## Lâmina ao longo de Y do modelo; a ponta é o lado mais longe do cabo.
static func blade_of(item: Node3D) -> Array:
	var box := AABB()
	var first := true
	for m: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		var at := m.transform
		var up := m.get_parent()
		while up != item:
			at = (up as Node3D).transform * at
			up = up.get_parent()
		var b := at * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var mid := box.get_center()
	var low := Vector3(mid.x, box.position.y, mid.z)
	var high := Vector3(mid.x, box.end.y, mid.z)
	var tip := low if absf(low.y) > absf(high.y) else high
	var butt := high if tip == low else low
	return [item.transform * butt.lerp(tip, 0.35), item.transform * tip]


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if hands.size() < 2 or blades.size() < 2:
		return
	var at := [sk.get_bone_global_pose(hands[0]), sk.get_bone_global_pose(hands[1])]
	var p := _closest(at)
	var apart: Vector3 = p[0] - p[1]
	if apart.length() > NEAR:
		_side = Vector3.ZERO
	elif _side == Vector3.ZERO:
		_side = apart.normalized() if apart.length() > 0.01 else Vector3.LEFT
	var want := maxf(GAP - apart.dot(_side), 0.0) if _side != Vector3.ZERO else 0.0
	_push = lerpf(_push, want, 1.0 - exp(-SPEED * delta))
	if _push < 0.002 or _side == Vector3.ZERO:
		return
	# o punho gira pouco por vez: a cada passada o ponto mais próximo anda na lâmina
	var spent := [0.0, 0.0]
	for pass_no in 4:
		p = _closest(at)
		var miss := minf(_push, want) - (p[0] - p[1]).dot(_side) + apart.dot(_side) if pass_no > 0 else minf(_push, want)
		if miss < 0.004:
			break
		for i in 2:
			var reach: Vector3 = p[i] - (at[i] as Transform3D).origin
			var axis := reach.cross(_side * (1.0 if i == 0 else -1.0))
			if axis.length() < 0.02:
				continue
			var angle := minf(miss * 0.5 / maxf(axis.length(), 0.15), deg_to_rad(TURN_MAX) - spent[i])
			spent[i] += angle
			at[i] = Transform3D(Basis(axis.normalized(), angle) * (at[i] as Transform3D).basis, (at[i] as Transform3D).origin)
	for i in 2:
		var parent := sk.get_bone_global_pose(sk.get_bone_parent(hands[i])).basis
		sk.set_bone_pose_rotation(hands[i], (parent.inverse() * (at[i] as Transform3D).basis).orthonormalized().get_rotation_quaternion())


func _closest(at: Array) -> PackedVector3Array:
	return Geometry3D.get_closest_points_between_segments(at[0] * (blades[0][0] as Vector3), at[0] * (blades[0][1] as Vector3),
			at[1] * (blades[1][0] as Vector3), at[1] * (blades[1][1] as Vector3))

extends SkeletonModifier3D
## Pano que balança. As roupas do alfaiate (tools/alfaiate) trazem ossos "pano_saia*" (saia,
## aba de casaco, tabardo) e "pano_capa*" (capa) na própria malha. ensure() põe esses ossos no
## esqueleto do boneco e este modificador os move: o pano cai na vertical, o joelho e o
## calcanhar o empurram para fora (nunca furam), e a corrida o deixa para trás com inércia.
## Metal, couro duro e chapéu não têm esses ossos e continuam rígidos.
##
## Enfeite solto: "pano_pena-<osso>-<nome>_0" (pena, barbatana, cogumelo: fica de pé e verga) e
## "pano_pende-<osso>-<nome>_0" (brinco, colar, fio de pérola: cai com o peso). O elo _1 só marca
## a ponta. Cada um é uma mola no mundo: anda atrás do corpo, balança e assenta.
##
## Não usa SpringBoneSimulator3D: a colisão dele empurrava o elo para o LADO do joelho.

const PREFIX := "pano_"
const NODE := "PanoSolto"
const TIP := 0.26              # comprimento do último elo, da junta à barra
const KNEE := 0.235            # raio que o pano contorna no joelho (perna + calça + folga)
const HEEL := 0.150
const THIGH := 0.184          # meio da coxa
const STIFF := 95.0
const DAMP := 9.0
const LAG := 0.050             # quanto o pano fica para trás, por m/s

const FREE := {"pena": [230.0, 13.0, 0.36], "pende": [120.0, 7.0, 0.62]}   # rigidez, freio, quanto pode virar (rad)
const FREE_PULL := 15.0        # quanto mais curto, mais depressa balança (como um pêndulo)
const FREE_WIND := 0.16        # parte da velocidade do corpo que o ar segura

class Loose:
	var bone := -1
	var parent := -1
	var root := Transform3D.IDENTITY
	var tip := Vector3.ZERO                # ponta no descanso, a partir da raiz
	var hangs := false
	var name := ""
	var at := Vector3.INF                  # raiz e ponta no mundo, no quadro anterior
	var end := Vector3.ZERO
	var speed := Vector3.ZERO

class Chain:
	var bones := PackedInt32Array()
	var parent := -1
	var root := Transform3D.IDENTITY       # descanso da primeira junta, no osso pai
	var rest := PackedVector3Array()       # vetor de cada elo no descanso
	var out := Vector3.FORWARD             # para onde o pano abre
	var side := Vector3.RIGHT
	var cape := false
	var angle := PackedFloat32Array()
	var speed := PackedFloat32Array()
	var phase := 0.0

var _chains: Array[Chain] = []
var _loose: Array[Loose] = []
var _worn := {}                # ossos que as roupas de agora usam
var _legs := PackedInt32Array()
var _thighs := PackedInt32Array()
var _hips := -1
var _at := Vector3.INF
var _yaw := 0.0
var _sway := Vector3.ZERO
var _sway_speed := Vector3.ZERO
var _clock := 0.0
## Onde cada tira de pano está agora (espaço do esqueleto): começo, ponta, começo, ponta...
var reach := PackedVector3Array()


## Chame depois de pôr as peças no esqueleto. Só cria o que as malhas pedirem.
static func ensure(sk: Skeleton3D, meshes: Array) -> void:
	var wanted := {}
	for mi: MeshInstance3D in meshes:
		if mi.skin == null:
			continue
		for i in mi.skin.get_bind_count():
			var bone := str(mi.skin.get_bind_name(i))
			if bone.begins_with(PREFIX):
				wanted[bone] = mi.skin.get_bind_pose(i).affine_inverse()
	var node := sk.get_node_or_null(NODE) as SkeletonModifier3D
	if node != null:
		node.active = not wanted.is_empty()
	if wanted.is_empty():
		return
	var fresh := node == null
	var names := wanted.keys()
	names.sort()       # pano_capa0_0, pano_capa0_1...: o pai vem sempre antes
	for bone: String in names:
		if sk.find_bone(bone) >= 0:
			continue
		var link := int(bone.get_slice("_", 2))
		var chain := bone.get_slice("_", 1)
		var above := "%s%s_%d" % [PREFIX, chain, link - 1]
		if link == 0:
			above = chain.get_slice("-", 1) if chain.contains("-") else ("chest" if chain.begins_with("capa") else "hips")
		var up := sk.find_bone(above)
		if up < 0:
			continue
		var at := sk.add_bone(bone)
		sk.set_bone_parent(at, up)
		sk.set_bone_rest(at, sk.get_bone_global_rest(up).affine_inverse() * (wanted[bone] as Transform3D))
		sk.reset_bone_pose(at)
		fresh = true
	if node == null:
		node = new()
		node.name = NODE
		sk.add_child(node)
	node.set("_worn", wanted)
	if fresh:
		node.call("_gather", sk)


func _gather(sk: Skeleton3D) -> void:
	_chains.clear()
	_loose.clear()
	_hips = sk.find_bone("hips")
	_legs = PackedInt32Array()
	for bone: String in ["lowerleg.l", "lowerleg.r", "foot.l", "foot.r"]:
		_legs.append(sk.find_bone(bone))
	_thighs = PackedInt32Array([sk.find_bone("upperleg.l"), sk.find_bone("upperleg.r")])
	for i in sk.get_bone_count():
		var bone := sk.get_bone_name(i)
		if not bone.begins_with(PREFIX) or not bone.ends_with("_0"):
			continue
		if bone.contains("-"):
			_gather_loose(sk, i, bone)
			continue
		var c := Chain.new()
		var stem := bone.trim_suffix("0")
		c.cape = bone.begins_with(PREFIX + "capa")
		c.parent = sk.get_bone_parent(i)
		c.root = sk.get_bone_rest(i)
		var points := PackedVector3Array()
		var link := 0
		while sk.find_bone(stem + str(link)) >= 0:
			var id := sk.find_bone(stem + str(link))
			c.bones.append(id)
			points.append(sk.get_bone_global_rest(id).origin)
			link += 1
		for k in link:
			var step := points[k + 1] - points[k] if k + 1 < link else (points[k] - points[k - 1]).normalized() * TIP if k > 0 else Vector3.DOWN * TIP
			c.rest.append(step)
		c.out = Vector3(0, 0, -1) if c.cape else Vector3(points[0].x, 0, points[0].z + 0.015).normalized()
		c.side = Vector3.UP.cross(c.out)
		c.phase = float(_chains.size()) * 0.9
		c.angle.resize(link)
		c.speed.resize(link)
		for k in link:
			c.angle[k] = atan2(c.rest[k].dot(c.out), -c.rest[k].y)
		_chains.append(c)


func _gather_loose(sk: Skeleton3D, id: int, bone: String) -> void:
	var end := sk.find_bone(bone.trim_suffix("0") + "1")
	if end < 0:
		return
	var l := Loose.new()
	l.bone = id
	l.name = bone
	l.parent = sk.get_bone_parent(id)
	l.root = sk.get_bone_rest(id)
	l.tip = sk.get_bone_rest(end).origin
	l.hangs = bone.begins_with(PREFIX + "pende")
	_loose.append(l)


## Mola no mundo presa na raiz. A ponta persegue o descanso (ou o prumo, se pende), o ar a segura
## na corrida, e ela nunca entra no corpo: só gira para os lados e para fora.
func _swing_loose(sk: Skeleton3D, delta: float) -> void:
	var world := sk.global_transform
	var back := world.affine_inverse()
	var dt := clampf(delta, 0.0, 0.04)
	for l in _loose:
		if not _worn.has(l.name):
			l.at = Vector3.INF
			continue
		var parent := sk.get_bone_global_pose(l.parent)
		var rest := parent * l.root
		var stand := rest.basis * l.tip
		var reach_now := stand.length()
		var goal := stand
		var out := rest.origin - parent.origin
		out.y = 0.0
		out = out.normalized()
		if l.hangs:
			goal = Vector3.DOWN * reach_now
			var inward := goal.dot(out) - stand.dot(out)
			goal = goal - out * minf(inward, 0.0)
		var root_at := world * rest.origin
		var target := world * (rest.origin + goal)
		if not l.at.is_finite() or delta > 0.2 or root_at.distance_to(l.at) > 1.5:
			l.end = target
			l.speed = Vector3.ZERO
		elif dt > 0.0:
			var ride := (root_at - l.at) / delta * (1.0 - FREE_WIND)
			var spring: Array = FREE["pende" if l.hangs else "pena"]
			l.speed += ((target - l.end) * maxf(float(spring[0]), FREE_PULL / reach_now) - (l.speed - ride) * float(spring[1])) * dt
			l.end += l.speed * dt
		l.at = root_at
		var way := (back * l.end - rest.origin).normalized()
		var base := goal.normalized()
		var limit := float(FREE["pende" if l.hangs else "pena"][2])
		var off := base.angle_to(way)
		if off > limit:
			way = base.slerp(way, limit / off).normalized()
		var sink := (way - base).dot(out)
		if sink < 0.0:                         # para dentro do corpo, não
			way = (way - out * sink).normalized()
		if off > limit or sink < 0.0:
			l.end = world * (rest.origin + way * reach_now)
		var turn := Basis(Quaternion(stand.normalized(), way))
		sk.set_bone_global_pose(l.bone, Transform3D(turn * rest.basis, rest.origin))


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if not _loose.is_empty():
		_swing_loose(sk, delta)
	if _hips < 0 or _chains.is_empty():
		return
	var dt := clampf(delta, 0.0, 0.05)
	_clock += dt
	_inertia(sk, delta, dt)
	var hips := sk.get_bone_global_pose(_hips)
	var centre := hips.origin
	# de pé o pano cai na vertical; deitado, nadando ou montado de bruços, acompanha o corpo
	var upright := smoothstep(0.45, 0.80, hips.basis.y.normalized().y)
	var blocks := PackedVector3Array()
	for leg in _legs:
		blocks.append(sk.get_bone_global_pose(leg).origin if leg >= 0 else Vector3(0, -9, 0))
	for side in 2:                         # a coxa também empurra, não só o joelho
		blocks.append(blocks[side].lerp(sk.get_bone_global_pose(_thighs[side]).origin, 0.45))
	var chest := Transform3D.IDENTITY
	var chest_id := -1
	reach.clear()
	for c in _chains:
		var parent := hips
		if c.parent != _hips:
			if chest_id != c.parent:
				chest_id = c.parent
				chest = sk.get_bone_global_pose(chest_id)
			parent = chest
		var p := parent * c.root.origin
		reach.append(p)
		var tilt := parent.basis.orthonormalized() * c.root.basis.orthonormalized()
		var sway_out := _sway.dot(c.out)
		var sway_side := _sway.dot(c.side)
		var origin := centre if not c.cape else Vector3(p.x, 0, centre.z)
		for k in c.bones.size():
			var rest := c.rest[k]
			var rest_angle := atan2(rest.dot(c.out), -rest.y)
			var push := -9.0
			for b in blocks.size():
				var o := blocks[b]
				var drop := p.y - o.y
				if drop < 0.0:
					continue
				var from := o - origin
				var across := from.dot(c.side)
				var wide := KNEE if b < 2 else (HEEL if b < 4 else THIGH)
				if absf(across) >= wide:
					continue
				var need := from.dot(c.out) + sqrt(wide * wide - across * across)
				var gap := need - (p - origin).dot(c.out)
				if gap > 0.0:
					push = maxf(push, atan2(gap, maxf(drop, 0.03)))
			if c.cape and p.y > centre.y:      # tronco inclinado: a capa pousa nas costas
				push = maxf(push, atan2(0.185 - (p - origin).dot(c.out), maxf(p.y - centre.y, 0.05)))
			push = minf(push, 1.45)
			var loose := float(k + 1) / c.bones.size()
			var goal := maxf(rest_angle, push) + sway_out * loose + sin(_clock * 1.3 + c.phase - k * 0.7) * 0.022 * loose
			c.speed[k] += ((goal - c.angle[k]) * STIFF - c.speed[k] * DAMP) * dt
			c.angle[k] = clampf(c.angle[k] + c.speed[k] * dt, -0.5, 1.6)
			if c.angle[k] < push:              # a mola nunca deixa a perna furar
				c.angle[k] = push
				c.speed[k] = maxf(c.speed[k], 0.0)
			var lean := rest.dot(c.side) / rest.length() + sway_side * loose * 0.8
			var way := (c.out * sin(c.angle[k]) + Vector3.DOWN * cos(c.angle[k]) + c.side * lean).normalized()
			var turn := Basis(Quaternion(rest.normalized(), way))
			if upright < 1.0:
				turn = tilt.slerp(turn, upright)
			sk.set_bone_global_pose(c.bones[k], Transform3D(turn, p))
			p += turn * rest
		reach.append(p)


## Velocidade do boneco, no espaço dele: o pano atrasa e, ao parar, passa um pouco do ponto.
func _inertia(sk: Skeleton3D, delta: float, dt: float) -> void:
	var now := sk.global_transform
	var yaw := now.basis.get_euler().y
	var goal := Vector3.ZERO
	if _at.is_finite() and delta > 0.0001:
		var move := now.origin - _at
		if move.length() < 1.5:                # teleporte não chicoteia a capa
			goal = now.basis.orthonormalized().inverse() * (move / delta) * -LAG
			goal.x += clampf(wrapf(yaw - _yaw, -PI, PI) / delta, -8.0, 8.0) * 0.03
			goal.y = 0.0
			goal = goal.limit_length(0.48)
	_at = now.origin
	_yaw = yaw
	_sway_speed += ((goal - _sway) * 60.0 - _sway_speed * 6.5) * dt
	_sway = (_sway + _sway_speed * dt).limit_length(0.7)

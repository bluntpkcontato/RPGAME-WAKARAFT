extends SkeletonModifier3D
## Vara, linha, boia e peixe. O corpo vem dos clipes de pesca do KayKit (CC0, passados
## para o herói por tools/blender/import_fishing.py), que também dizem para onde a vara
## aponta (eixo Y do handslot.r); aqui a mão fecha no cabo e a esquerda vai à manivela. Só desenho: roda igual em todos os
## jogadores (PlayerController._rpc_fish) e nos pescadores do porto.
## No esqueleto: esquerda = +X, direita = -X, frente = +Z.
## A vara vem de tools/blender/fishing_rod.py: +Y = ponta, -Z = carretilha, forma "Bend".

const LowPoly = preload("res://scripts/core/low_poly.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const AnimeInk = preload("res://scripts/combat/anime_ink.gd")
const Rod = preload("res://assets/characters/hero/tools/fishing_rod.glb")
const SCALE := 1.12
const LENGTH := 2.15         # os mesmos números do Bend no Blender
const BEND := Vector2(0.55, 0.16)
const GRIP := 0.30
const CRANK := Vector3(0.0, 0.52, -0.088)
const KNOB := 0.066
const FIST := Vector3(0.005, 0.072, -0.012)
const CAST_TIME := 1.35      # a boia toca a água
const RELEASE := 0.80        # e sai da ponta
const LAND_TIME := 2.8

## Quanto a vara enverga em cada hora.
const FLEX := {"cast": 0.16, "wait": 0.04, "bite": 0.45, "fight": 0.68, "land": 0.42, "lost": -0.14, "": 0.0}

var mode := ""               # cast, wait, bite, fight, land, lost
var water := Vector3.ZERO    # onde a boia cai, no mundo
var _time := 0.0
var _clock := 0.0
var _turns := 0.0
var _weight := 0.0
var _splashed := false
var _bend := 0.0
var _left := 0.0             # quanto a mão esquerda está na vara
var _front := Vector3.BACK
var _root: Node3D
var _rod: Node3D
var _blade: MeshInstance3D
var _crank: Node3D
var _line: Array[MeshInstance3D] = []
var _bobber: Node3D
var _fish: Node3D
var _tip := Vector3.ZERO


func _ready() -> void:
	_root = Node3D.new()
	_root.top_level = true
	add_child(_root)
	_rod = Rod.instantiate()
	_root.add_child(_rod)
	for mi: MeshInstance3D in _rod.find_children("*", "MeshInstance3D", true, false):
		if mi.get_blend_shape_count() > 0:
			_blade = mi
	_crank = _rod.find_child("Crank", true, false)
	AnimeInk.ink(_rod, AnimeInk.HERO, 2.6)
	var cord := LowPoly.unshaded(Color(0.96, 0.98, 1.0, 0.9))
	for i in 16:
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.006
		mesh.bottom_radius = 0.006
		mesh.height = 1.0
		mesh.radial_segments = 4
		mesh.rings = 1
		mesh.material = cord
		var bit := MeshInstance3D.new()
		bit.mesh = mesh
		bit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_root.add_child(bit)
		_line.append(bit)
	_bobber = LowPoly.group("Bobber", _root)
	LowPoly.loft(_bobber, LowPoly.material("#f4efe2"), [Vector4(-0.05, 0.02, 0.02, 0), Vector4(0.0, 0.1, 0.1, 0), Vector4(0.07, 0.1, 0.1, 0)], 12)
	LowPoly.loft(_bobber, LowPoly.material("#d8473a"), [Vector4(0.07, 0.1, 0.1, 0), Vector4(0.14, 0.07, 0.07, 0), Vector4(0.17, 0.018, 0.018, 0), Vector4(0.28, 0.012, 0.012, 0)], 12)
	_fish = LowPoly.group("Fish", _root)
	var fin := LowPoly.material("#e08a4a")
	LowPoly.loft(_fish, LowPoly.material("#6f9fb5"), [Vector4(-0.30, 0.018, 0.04, 0), Vector4(-0.2, 0.04, 0.075, 0), Vector4(-0.05, 0.075, 0.14, 0), Vector4(0.1, 0.072, 0.13, 0), Vector4(0.2, 0.05, 0.085, 0), Vector4(0.27, 0.015, 0.03, 0)], 12)
	for side: float in [-1.0, 1.0]:
		LowPoly.box(_fish, fin, Vector3(0.018, 0.18, 0.07), Vector3(0, -0.36, side * 0.065), Vector3(side * 32.0, 0, 0))
		LowPoly.box(_fish, fin, Vector3(0.014, 0.09, 0.05), Vector3(side * 0.08, 0.06, 0.02), Vector3(0, 0, side * -35.0))
		LowPoly.box(_fish, LowPoly.material("#f6f3e8"), Vector3(0.014, 0.05, 0.05), Vector3(side * 0.052, 0.19, 0.03))
		LowPoly.box(_fish, LowPoly.material("#14181c"), Vector3(0.018, 0.028, 0.028), Vector3(side * 0.055, 0.19, 0.032))
	LowPoly.box(_fish, fin, Vector3(0.016, 0.2, 0.08), Vector3(0, 0.0, -0.15))
	AnimeInk.ink(_fish, AnimeInk.HERO, 2.6)
	_root.hide()


func _span(node: Node3D, from: Vector3, to: Vector3) -> void:
	var way := to - from
	var length := maxf(way.length(), 0.001)
	var up := way / length
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.BACK).normalized()
	node.global_transform = Transform3D(Basis(side, up * length, side.cross(up)), (from + to) * 0.5)


func set_mode(to: String, at: Vector3) -> void:
	water = at
	mode = to
	_time = 0.0
	_splashed = false


func busy() -> bool:
	return not mode.is_empty()


func _process(delta: float) -> void:
	_clock += delta
	_time += delta
	if mode in ["fight", "land"]:
		_turns += delta * (13.0 if mode == "fight" or _time < 0.7 else 0.0)
	if mode == "cast" and not _splashed and _time >= CAST_TIME:
		_splashed = true
		mode = "wait"        # _time segue: o corpo ainda termina o gesto
		if is_visible_in_tree():
			PixelFx.emit(get_tree().current_scene, water + Vector3(0, 0.12, 0), "water")
	elif mode == "land" and _time >= LAND_TIME or mode == "lost" and _time >= 0.8:
		mode = ""
	_weight = move_toward(_weight, 1.0 if busy() else 0.0, delta * (5.0 if busy() else 3.5))
	_root.visible = _weight > 0.25 and is_visible_in_tree()


## Clipe do corpo agora: nome e velocidade.
func clip() -> Array:
	match mode:
		"cast":
			return ["FishingCast", 1.3]
		"wait":
			return ["FishingCast", 1.3] if _time < 1.46 else ["FishingIdle", 1.0]
		"bite":
			return ["FishingBite", 1.0]
		"fight":
			return ["FishingStruggling", 1.0] if fmod(_time, 5.0) < 3.4 else ["FishingReeling", 1.3]
		"land":
			return ["FishingTug", 1.6] if _time < 0.8 else ["FishingCatch", 1.0]
	return ["FishingTug", 1.6]


func _process_modification_with_delta(delta: float) -> void:
	if _weight <= 0.0:
		return
	var skeleton := get_skeleton()
	var slot := skeleton.find_bone("handslot.r")
	var right := skeleton.find_bone("hand.r")
	if slot < 0 or right < 0:
		return
	_bend = lerpf(_bend, float(FLEX.get(mode, 0.0)), 1.0 - exp(-delta * 15.0))
	var bend := _bend
	if mode == "bite":
		bend += sin(_clock * 31.0) * 0.08
	elif mode == "fight":
		bend += sin(_clock * 9.0) * 0.09
	var along := skeleton.get_bone_global_pose(slot).basis.y.normalized()
	# A mão fecha no cabo com o polegar para a ponta.
	var at := skeleton.get_bone_global_pose(right)
	var held := Basis(Quaternion((-at.basis.x).normalized(), along)) * at.basis.orthonormalized()
	_set_global(skeleton, right, Basis(at.basis.get_rotation_quaternion().slerp(held.get_rotation_quaternion(), _weight)))
	var fist := skeleton.get_bone_global_pose(right) * FIST
	# Frente da vara: para onde ela enverga, 90 graus abaixo da ponta.
	var front := Vector3(0.0, -along.z, along.y)
	front -= along * front.dot(along)
	if front.length() > 0.15:
		_front = front.normalized()
	front = (_front - along * _front.dot(along)).normalized()
	var basis := Basis(along.cross(front), along, front)
	var rod := Transform3D(basis.scaled_local(Vector3.ONE * SCALE), fist - along * GRIP * SCALE)
	# Mão esquerda: na manivela quando recolhe, apoiando o cabo no resto; solta no lançamento.
	var knob := rod * (CRANK + Vector3(0.08, sin(_turns) * KNOB, cos(_turns) * KNOB))
	var rest := rod * Vector3(0.035, 0.60, 0.03)
	_left = move_toward(_left, 0.0 if mode in ["", "lost"] or mode == "cast" and _time < RELEASE else 1.0, delta * 5.0)
	var target := knob if mode in ["fight", "land"] else rest
	_reach(skeleton, "l", target - Vector3(0.0, 0.035, 0.05), Vector3(0.75, -0.65, -0.2), _left * _weight)
	_draw(skeleton.global_transform, rod, bend)


## Dobra o braço para o punho chegar no ponto, com o cotovelo para o lado de `pole`.
func _reach(skeleton: Skeleton3D, side: String, target: Vector3, pole: Vector3, weight: float) -> void:
	var upper := skeleton.find_bone("upperarm." + side)
	var lower := skeleton.find_bone("lowerarm." + side)
	var hand := skeleton.find_bone("hand." + side)
	var a := skeleton.get_bone_global_pose(upper).origin
	var b := skeleton.get_bone_global_pose(lower).origin
	var c := skeleton.get_bone_global_pose(hand).origin
	var one := a.distance_to(b)
	var two := b.distance_to(c)
	var way := target - a
	var reach := clampf(way.length(), absf(one - two) + 0.01, (one + two) * 0.985)
	way = way.normalized()
	var bendy := (pole - way * pole.dot(way)).normalized()
	var along := (one * one - two * two + reach * reach) / (2.0 * reach)
	var elbow := a + way * along + bendy * sqrt(maxf(one * one - along * along, 0.0))
	_aim(skeleton, upper, lower, elbow - a, weight)
	_aim(skeleton, lower, hand, a + way * reach - skeleton.get_bone_global_pose(lower).origin, weight)


func _aim(skeleton: Skeleton3D, bone: int, end: int, to: Vector3, weight: float) -> void:
	var at := skeleton.get_bone_global_pose(bone)
	var from := (skeleton.get_bone_global_pose(end).origin - at.origin).normalized()
	_set_global(skeleton, bone, Basis(Quaternion.IDENTITY.slerp(Quaternion(from, to.normalized()), weight)) * at.basis)


func _set_global(skeleton: Skeleton3D, bone: int, basis: Basis) -> void:
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone))
	skeleton.set_bone_pose_rotation(bone, (parent.basis.inverse() * basis).get_rotation_quaternion())


func _draw(space: Transform3D, rod: Transform3D, bend: float) -> void:
	_rod.global_transform = space * rod
	if _blade != null:
		_blade.set_blend_shape_value(0, clampf(bend, -1.0, 1.0))
	if _crank != null:
		_crank.rotation.x = _turns
	_tip = _rod.global_transform * Vector3(0, LENGTH * (1.0 - BEND.y * bend), LENGTH * BEND.x * bend)
	var side := (space.basis * Vector3.RIGHT).normalized()
	var ahead := (space.basis * Vector3.BACK).normalized()
	var end := water
	var slack := 0.35
	_fish.hide()
	match mode:
		"cast":
			var fly := clampf((_time - RELEASE) / (CAST_TIME - RELEASE), 0.0, 1.0)
			end = (_tip - Vector3(0, 0.45, 0)).lerp(water, fly) + Vector3(0, sin(fly * PI) * 1.3, 0)
			slack = 0.05 + fly * 0.4
		"wait":
			end.y += sin(_clock * 2.6) * 0.025
		"bite":
			end += Vector3(sin(_clock * 17.0) * 0.06, -0.16 + sin(_clock * 23.0) * 0.05, 0)
			slack = 0.05
		"fight":
			end += side * sin(_clock * 2.3) * 0.75 + Vector3(0, -0.14, 0) - ahead * (0.35 + 0.3 * sin(_clock * 1.4))
			slack = 0.0
		"land":
			var fly := ease(clampf(_time / 0.75, 0.0, 1.0), 0.6)
			end = water.lerp(_tip - Vector3(0, 0.85, 0), fly) + Vector3(0, sin(fly * PI) * 0.8, 0)
			slack = 0.0
			_fish.show()
			var flop := sin(_clock * 20.0) * 0.5 * clampf(1.6 - _time, 0.15, 1.0)
			_fish.global_transform = Transform3D(Basis(ahead, flop) * Basis(Vector3.UP, 0.6), end - Vector3(0, 0.28, 0))
		"lost":
			end = water.lerp(_tip - Vector3(0, 0.45, 0), clampf(_time / 0.5, 0.0, 1.0))
		"":
			end = _tip - Vector3(0, 0.45, 0)
	_bobber.visible = mode != "land"
	_bobber.global_transform = Transform3D(Basis.IDENTITY, end)
	var knot := end + Vector3(0, 0.0 if mode == "land" else 0.26, 0)
	var last := _tip
	for i in _line.size():
		var t := (i + 1) / float(_line.size())
		var point := _tip.lerp(knot, t) - Vector3(0, sin(t * PI) * slack, 0)
		_span(_line[i], last, point)
		last = point

extends RefCounted
## Peso dos golpes na tela de quem joga: tranco da câmera no sentido do golpe, tremor, zoom e
## borda vermelha do lado de onde veio a pancada. Só aparência e só nesta máquina: nada aqui
## mexe em dano, posição ou tempo de jogo.

const HURT := preload("res://shaders/hurt_flash.gdshader")
const HEAVY_SHARE := 0.22      # golpe que tira 22% da vida já pesa o máximo

static var _tween: Tween


## Golpe dado pelo herói local.
static func dealt(tree: SceneTree, way: Vector3, big: bool, melee: bool) -> void:
	if melee:
		tree.call_group("game_camera", "kick", way, 0.2 if big else 0.08)
		tree.call_group("game_camera", "shake", 0.45 if big else 0.2)
	else:
		tree.call_group("game_camera", "kick", way, 0.12 if big else 0.03)
		tree.call_group("game_camera", "shake", 0.38 if big else 0.08)
	if big:
		tree.call_group("game_camera", "punch_zoom", 0.45)


## 0 = arranhão, 1 = pancada das grandes.
static func weight(amount: float, max_health: float) -> float:
	return clampf(amount / maxf(max_health * HEAVY_SHARE, 1.0), 0.0, 1.0)


## Golpe levado pelo herói local. `way` = para onde o golpe empurra.
static func taken(tree: SceneTree, way: Vector3, w: float) -> void:
	tree.call_group("game_camera", "kick", way, lerpf(0.12, 0.34, w))
	tree.call_group("game_camera", "shake", lerpf(0.3, 0.65, w))
	if w > 0.6:
		tree.call_group("game_camera", "punch_zoom", 0.5 * w)
	_hurt_flash(tree, way, lerpf(0.32, 0.62, w), lerpf(0.28, 0.5, w))


## Escudo ou aparada: seco e curto, sem vermelho.
static func guarded(tree: SceneTree, way: Vector3, strength: float) -> void:
	tree.call_group("game_camera", "kick", way, 0.16 * strength)
	tree.call_group("game_camera", "shake", 0.32 * strength)


static func _hurt_flash(tree: SceneTree, way: Vector3, amount: float, seconds: float) -> void:
	var layer := tree.root.get_node_or_null("HurtFlash") as CanvasLayer
	if layer == null:
		layer = CanvasLayer.new()
		layer.name = "HurtFlash"
		layer.layer = 39
		var rect := ColorRect.new()
		rect.name = "Rect"
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		var fresh := ShaderMaterial.new()
		fresh.shader = HURT
		fresh.set_shader_parameter("amount", 0.0)
		rect.material = fresh
		layer.add_child(rect)
		tree.root.add_child(layer)
	var side := Vector2.ZERO
	var camera := tree.root.get_camera_3d()
	if camera != null and way.length_squared() > 0.001:
		var back := -way
		side = Vector2(back.dot(camera.global_basis.x), -back.dot(camera.global_basis.y)).normalized()
	var paint := (layer.get_node("Rect") as ColorRect).material as ShaderMaterial
	var peak := maxf(float(paint.get_shader_parameter("amount")), amount)      # apanhar em sequência não pisca
	paint.set_shader_parameter("from_side", side)
	paint.set_shader_parameter("amount", peak)
	layer.visible = true
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = layer.create_tween()
	_tween.tween_method(func(v: float) -> void: paint.set_shader_parameter("amount", v), peak, 0.0, seconds) \
			.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_tween.tween_callback(layer.hide)

extends Node3D
## 2D camera-facing 8-direction pixel sprite for enemies (e.g. wolf) inside the 3D world.
## Mirrors the hero sprite pipeline (Sprite3D, nearest filter, hard alpha, night tint,
## depth lift) while driving enemy states: idle, walk, run, windup, bite, hit, howl.

const ATLAS_ROOT := "res://assets/enemies/sprites/"
const ACTIONS := ["idle", "walk", "run", "windup", "bite", "attack", "hit", "howl", "jump"]
## Creatures with a "jump" sheet (the slime) fly along a hop arc during a lunge.
const GameData = preload("res://scripts/game/game_data.gd")
const SpriteOutline = preload("res://scripts/combat/sprite_outline.gd")
const EnemyMotion = preload("res://scripts/enemies/enemy_motion.gd")
const HOP_HEIGHT := 0.6
## Walk/idle key alternations per metre for creatures with a single walk key.
const WALK_SWAPS_PER_M := 1.15
## Standing still this long shows the atlas's "calm" idle rows: the first one,
## then the second after CALM_DEEP (the slime softens its eyes then falls
## asleep; the mage relaxes then opens its grimoire). Any movement, attack or
## hit snaps it back to the alert idle.
const CALM_AFTER := 2.5
const CALM_DEEP := 9.0
const DIRECTIONS := 8
## Matches hero sprite scale: 68 px = 1.78 m -> 1 art pixel = 1 screen pixel at 720p.
const PIXEL_SIZE := 1.78 / 68.0
## Creatures drawn at the shared scale above but meant to tower over the heroes:
## their real height (m), reached by the drawn height_px of their atlas.
const CREATURE_HEIGHT := {"troll": 4.2, "mecawolf": 2.6}
const NIGHT_TINT := Color(0.62, 0.68, 0.9)
const DEPTH_LIFT := 0.7
const RUN_FPS := 8.5

@export var enemy_kind := "wolf"

var stride := 0.0
var ai_state := "chase"
var base_tint := Color.WHITE
## Top speed of the creature (m/s): its run frames advance with the ground covered.
var move_speed := 4.0
var _motion := EnemyMotion.new()

var _sprite: Sprite3D
var _shadow: MeshInstance3D
var _textures: Dictionary = {}
var _rows: Dictionary = {}
var _sequences: Dictionary = {}
var _cell := Vector2(132.0, 96.0)
var _baseline := 88.0
var _height_px := 46.0
var _pixel := PIXEL_SIZE
var _clock := 0.0
var _hit_left := 0.0
var _lunge_t := 0.0
var _still := 0.0
var _flash := 0.0
var _day_night: Node


static func has_sprites(kind: String) -> bool:
	return preload("res://scripts/core/art_flags.gd").SPRITES_2D and FileAccess.file_exists(ATLAS_ROOT + "%s/%s_atlas.json" % [kind, kind])


func _ready() -> void:
	_sprite = Sprite3D.new()
	_sprite.name = "EnemySprite"
	_sprite.pixel_size = _pixel
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.shaded = false
	_sprite.double_sided = true
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sprite.hframes = DIRECTIONS
	_sprite.centered = true
	# Placed in world space every frame (_place): a sudden turn of the body
	# (attack snap, replicated rotation) must not swing the card edge-on.
	_sprite.top_level = true
	SpriteOutline.apply(_sprite)
	add_child(_sprite)
	_shadow = _make_shadow()
	add_child(_shadow)
	set_enemy(enemy_kind)


func set_enemy(kind: String) -> void:
	enemy_kind = kind
	_motion.set_kind(kind)
	_textures.clear()
	_rows.clear()
	_sequences.clear()
	var meta_path := ATLAS_ROOT + "%s/%s_atlas.json" % [kind, kind]
	if FileAccess.file_exists(meta_path):
		var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
		if meta is Dictionary:
			_rows = meta.get("rows", {})
			_sequences = meta.get("sequences", {})
			var c: Array = meta.get("cell", [132.0, 96.0])
			if c.size() >= 2:
				_cell = Vector2(float(c[0]), float(c[1]))
			_baseline = float(meta.get("baseline", 88.0))
			_height_px = float(meta.get("height_px", 46.0))
	_pixel = float(CREATURE_HEIGHT[kind]) / maxf(_height_px, 1.0) if CREATURE_HEIGHT.has(kind) else PIXEL_SIZE
	for pose: String in ACTIONS:
		var path := ATLAS_ROOT + "%s/%s_%s.png" % [kind, kind, pose]
		if ResourceLoader.exists(path):
			_textures[pose] = load(path)
	if _shadow != null:
		_shadow.scale = Vector3.ONE * (_pixel / PIXEL_SIZE)
	if _sprite != null:
		_sprite.pixel_size = _pixel
		_sprite.offset = Vector2(0, _baseline - _cell.y * 0.5)
		_sprite.texture = null
		_set_pose("idle")


func bar_height() -> float:
	return _height_px * _pixel + 0.25


static var _half_width_cache: Dictionary = {}


## Half the width the creature is drawn at (metres), measured on the idle
## sheet across its 8 facings: shots aim at the drawing, so the server makes
## the body it hits about this wide. 0 when there is no sheet.
func drawn_half_width() -> float:
	if _half_width_cache.has(enemy_kind):
		return float(_half_width_cache[enemy_kind])
	var tex: Texture2D = _textures.get("idle", _textures.get("walk"))
	if tex == null:
		return 0.0
	var image := tex.get_image()
	if image == null or image.is_empty():
		return 0.0
	if image.is_compressed():
		image.decompress()
	var widths: Array[float] = []
	for direction in DIRECTIONS:
		var used := image.get_region(Rect2i(int(direction * _cell.x), 0, int(_cell.x), int(_cell.y))).get_used_rect()
		if used.has_area():
			widths.append(float(used.size.x))
	if widths.is_empty():
		return 0.0
	widths.sort()
	# Between the median and the widest facing: a side-on wolf is long, a
	# head-on one narrow, and one round body has to serve every angle.
	var half := (widths[widths.size() / 2] + widths[-1]) * 0.5 * _pixel * 0.5
	_half_width_cache[enemy_kind] = half
	return half


func trigger_hit(from_dir := Vector3.ZERO) -> void:
	_hit_left = 0.22
	_flash = 1.0
	_motion.hit(from_dir)


## The warning of the coming attack: the anticipation lasts exactly as long.
func begin_windup(duration: float, recover := 0.7, style := "") -> void:
	_motion.begin_windup(duration, recover, style)


func _process(delta: float) -> void:
	_clock += delta
	_hit_left = maxf(0.0, _hit_left - delta)
	_flash = maxf(0.0, _flash - delta * 5.0)

	var pose := "idle"
	var row := 0
	var bob := 0
	_lunge_t = _lunge_t + delta if ai_state == "lunge" else 0.0
	_still = _still + delta if ai_state == "chase" and stride <= 0.08 and _hit_left <= 0.0 else 0.0
	var procedural := EnemyMotion.enabled
	if procedural:
		_update_motion(delta)

	if _hit_left > 0.0 and _textures.has("hit"):
		pose = "hit"
	elif ai_state == "howl" and _textures.has("howl"):
		pose = "howl"
	elif ai_state == "windup":
		pose = "windup"
		if not procedural:
			bob = 1 if fmod(_clock, 0.14) < 0.07 else 0
	elif ai_state == "lunge" and _textures.has("jump"):
		pose = "jump"
	elif ai_state == "strike" or ai_state == "lunge":
		pose = "bite"
	elif stride > 0.65:
		pose = "run"
		var seq: Array = _sequences.get("run", [])
		if seq.size() > 1:
			# Frames follow the ground really covered: no running on the spot.
			var step := _motion.gait_frame(1 << 20, RUN_FPS / maxf(move_speed, 1.0)) if procedural else int(_clock * RUN_FPS)
			row = int(seq[step % seq.size()])
			bob = 0 if procedural else (1 if step % 2 == 1 else 0)
		elif not procedural:
			bob = 1 if fmod(_clock, 0.18) < 0.09 else 0
	elif stride > 0.08:
		if procedural:
			pose = "walk" if fmod(_motion.travelled * WALK_SWAPS_PER_M, 1.0) < 0.62 else "idle"
		else:
			pose = "walk" if fmod(_clock, 0.42) < 0.26 else "idle"
			bob = 1 if fmod(_clock, 0.21) < 0.105 else 0
	else:
		if not procedural:
			bob = 1 if fmod(_clock, 1.5) < 0.75 else 0
		var calm: Array = _sequences.get("calm", [])
		if not calm.is_empty() and _still >= CALM_AFTER:
			row = int(calm[mini(calm.size() - 1, 1 if _still >= CALM_DEEP else 0)])
			if _still >= CALM_DEEP and calm.size() > 1 and not procedural:
				bob = 1 if fmod(_clock, 2.6) < 1.3 else 0  # slow breathing

	_set_pose(pose)
	var clamped_row := clampi(row, 0, _sprite.vframes - 1)
	var acting := ai_state in ["windup", "strike", "lunge"]
	var column := _motion.column(_direction_angle(), delta, acting) if procedural else _direction_index()
	_sprite.frame = clamped_row * DIRECTIONS + column
	_place(bob)

	var base := base_tint.lerp(base_tint * NIGHT_TINT, _night())
	_sprite.modulate = base.lerp(Color(1.0, 0.35, 0.3) * 1.6, clampf(_flash, 0.0, 1.0) * 0.75)
	SpriteOutline.sync(_sprite, _sprite.modulate)


func _place(bob: int) -> void:
	var cam := get_viewport().get_camera_3d()
	var view := cam.global_basis.orthonormalized() if cam != null else Basis.IDENTITY
	var hop := HOP_HEIGHT * sin(PI * clampf(_lunge_t / GameData.LUNGE_TIME, 0.0, 1.0)) if _lunge_t > 0.0 and _textures.has("jump") else 0.0
	var feet := global_position + Vector3(0, bob * _pixel + hop, 0)
	var base_basis := view
	var height_comp := 1.0
	if cam != null and cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		feet += view.z * DEPTH_LIFT
	elif cam != null:
		var cam_z := Vector3(view.z.x, 0.0, view.z.z)
		cam_z = cam_z.normalized() if cam_z.length_squared() > 0.0001 else Vector3.BACK
		var cam_x := Vector3.UP.cross(cam_z).normalized()
		base_basis = Basis(cam_x, Vector3.UP, cam_z)
		var pitch_cos := clampf(absf(view.y.dot(Vector3.UP)), 0.45, 1.0)
		height_comp = clampf(1.0 / lerpf(1.0, pitch_cos, 0.72), 1.0, 1.52)
	var parent_scale: float = (get_parent() as Node3D).scale.x if get_parent() is Node3D else 1.0
	var s := maxf(parent_scale, 0.05)
	var squash := Vector2.ONE
	if EnemyMotion.enabled:
		feet += _motion.offset * s
		base_basis = base_basis.rotated(base_basis.z.normalized(), _motion.lean)
		squash = _motion.scale
	var scaled_basis := base_basis * Basis.from_scale(Vector3(s * squash.x, s * height_comp * squash.y, s))
	_sprite.global_transform = Transform3D(scaled_basis, feet)
	if _shadow != null and EnemyMotion.enabled:
		# The shadow stays on the ground and tightens when the body lifts off.
		var lift := clampf(_motion.offset.y / maxf(bar_height(), 0.5), 0.0, 0.5)
		_shadow.scale = Vector3.ONE * (_pixel / PIXEL_SIZE) * (1.0 - lift * 0.6) * Vector3(squash.x, 1.0, 1.0)


func _set_pose(pose: String) -> void:
	if not _textures.has(pose):
		if pose == "bite" and _textures.has("attack"):
			pose = "attack"
		elif pose == "run" and _textures.has("walk"):
			pose = "walk"
		elif pose == "windup" and _textures.has("walk"):
			pose = "walk"  # no windup sheet: the squashed walk pose reads as gathering itself
		else:
			pose = "idle"
	var tex: Texture2D = _textures.get(pose)
	if _sprite.texture != tex:
		_sprite.frame = 0
		_sprite.texture = tex
		_sprite.vframes = maxi(1, int(_rows.get(pose, 1)))


func _update_motion(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var right := cam.global_basis.x if cam != null else Vector3.RIGHT
	right.y = 0.0
	right = right.normalized() if right.length_squared() > 0.0001 else Vector3.RIGHT
	var facing := -global_basis.z
	_motion.update(delta, ai_state, global_position, facing, right, _height_px * _pixel)


## Facing as a fractional column (0 = toward the viewer, + toward screen-left).
func _direction_angle() -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return 0.0
	var facing := -global_basis.z
	facing.y = 0.0
	if facing.length_squared() < 0.0001:
		return 0.0
	facing = facing.normalized()
	var right := cam.global_basis.x
	right.y = 0.0
	var toward := cam.global_basis.z
	toward.y = 0.0
	return atan2(-facing.dot(right.normalized()), facing.dot(toward.normalized())) / (TAU / DIRECTIONS)


func _direction_index() -> int:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return 0
	var facing := -global_basis.z
	facing.y = 0.0
	if facing.length_squared() < 0.0001:
		return 0
	facing = facing.normalized()
	var right := cam.global_basis.x
	right.y = 0.0
	var toward := cam.global_basis.z
	toward.y = 0.0
	var sx := facing.dot(right.normalized())
	var sy := facing.dot(toward.normalized())
	var angle := atan2(-sx, sy)
	var step := int(round(angle / (TAU / DIRECTIONS)))
	return posmod(step, DIRECTIONS)


func _night() -> float:
	if _day_night == null:
		var scene := get_tree().current_scene
		_day_night = scene.get_node_or_null("DayNight") if scene != null else null
		if _day_night == null:
			return 0.0
	return float(_day_night.call("night_amount")) if _day_night.has_method("night_amount") else 0.0


func _make_shadow() -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.2, 0.7)
	quad.orientation = PlaneMesh.FACE_Y
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var d := Vector2((x + 0.5) / 8.0 - 1.0, (y + 0.5) / 8.0 - 1.0).length()
			img.set_pixel(x, y, Color(0.05, 0.06, 0.04, 0.42 if d < 0.85 else 0.0))
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var shadow := MeshInstance3D.new()
	shadow.name = "BlobShadow"
	shadow.mesh = quad
	shadow.material_override = mat
	shadow.position.y = 0.03
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return shadow

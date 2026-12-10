extends Node3D
## 2D sprite preview of a hero (Runa, Haldor, Sigrid, Bjorn) inside the 3D world: a camera-facing
## pixel sprite that picks one of 8 directions from the hero's facing and the camera.
##
## Only directional KEY POSES exist so far (one frame per action and direction,
## built by tools/sprites/build_hero_atlas.py). Motion is faked by alternating
## poses and snapping a 1-pixel bob; real in-between frames are still to be drawn.

const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const ATLAS_ROOT := "res://assets/characters/sprites/"
const ACTIONS := ["idle", "walk", "run", "jump", "attack", "dodge_blink", "dodge_roll", "build", "mine", "chop", "craft", "eat", "sit"]
## When a hero has no sheet for a pose, try these before falling back to idle
## (no axe sheet yet: chopping swings the pickaxe; without it, the work crouch).
const POSE_FALLBACK := {"chop": "mine", "mine": "build", "run": "walk"}
## Hero shown for each class (others fall back to DEFAULT_HERO).
const CLASS_HERO := {"arcanist": "runa", "guardian": "haldor", "ranger": "sigrid", "druid": "druid"}
const DEFAULT_HERO := "runa"
## Column order in every atlas: S, SW, W, NW, N, NE, E, SE in screen terms.
const DIRECTIONS := 8
## Standing height (m) of the idle pose; HEIGHT_PX matches build_hero_atlas.py so one
## art pixel is one screen pixel at 720p with the exploration camera (ortho size 19).
const HERO_HEIGHT := 1.78
const HEIGHT_PX := 68.0
const BASELINE_PX := 88.0
const CELL_H := 96.0
## Painted sprites carry their own light: keep them unshaded and only dim at night.
const NIGHT_TINT := Color(0.46, 0.52, 0.74)
## The sprite is pushed this far toward the (orthographic) camera so uneven
## ground, path and grass never clip its feet; on screen it does not move.
const DEPTH_LIFT := 0.7
## Run cycle speed (frames per second) when the hero has several run frames.
const RUN_FPS := 9.0
## Walk cycle speed when an atlas has several walk frames (the druid spirits).
const WALK_FPS := 6.0
## A dodge roll is a somersault in three phases (fractions of the dodge time):
## push-off crouch, a full turn around the middle of the curled body that follows
## the same distance curve as the movement (it rolls, it does not skate) along a
## gravity arc ROLL_HOP high, then a squash on landing with dust and a small shake.
const ROLL_HOP := 0.14
const ROLL_PUSH := 0.12
const ROLL_LAND := 0.86
## Motion blur: fading after-images of the sprite, one every GHOST_EVERY seconds.
const GHOST_EVERY := 0.026
const GHOST_LIFE := 0.2
const GHOST_ALPHA := 0.7
## After-image tint per hero (their class colour, light so it reads as speed).
const GHOST_TINT := {"sigrid": Color("d9f7b0"), "haldor": Color("ffe08a"), "druid": Color("c8eb8c")}
## Which pose sheet each avatar action uses.
const ACTION_POSE := {
	"attack": "attack", "shoot": "attack", "cast": "attack", "special": "attack", "block": "attack",
	"dodge_roll": "dodge", "dodge_dash": "dodge", "dodge_blink": "dodge",
	"build": "build", "chop": "chop", "mine": "mine", "revive": "build",
	"cheer": "craft", "craft": "craft", "eat": "eat", "hit": "idle", "jump": "jump", "land": "idle",
}

var hero := ""
var ratio := 0.0
var ground_speed := 0.0
var airborne := false
var fallen := false

var _sprite: Sprite3D
var _shadow: MeshInstance3D
var _textures: Dictionary = {}
var _rows: Dictionary = {}       # pose -> frames stacked in its atlas
var _sequences: Dictionary = {}  # pose -> row playback order (from <hero>_atlas.json)
var _row := 0
var _action := ""
var _action_left := 0.0
var _hold := 0.0
var _clock := 0.0
var _flash := 0.0
var _flash_color := Color.WHITE
var _pixel := HERO_HEIGHT / HEIGHT_PX
var _day_night: Node
var _cell := Vector2(132, 96)
var _baseline := BASELINE_PX
var _soft := false
var _action_len := 0.5
var _spin_left := 0.0
var _spin_total := 0.0
var _spin_sign := 1.0
var _landed := false
var _roll_radius := 0.0      # half the height of the curled dodge pose (m)
var _ghost_clock := 0.0
var _ghosts: Array = []      # [Sprite3D, age]
var _shadow_base := 1.0
var _roll_from := Vector3.ZERO
var _roll_turn := 0.0        # spin reached so far (rad), kept when the roll is blocked
## Dodge distance of this hero's class (m), set by the avatar: the roll turns one
## full circle over the ground it really covers.
var roll_distance := 4.5


func _ready() -> void:
	_sprite = Sprite3D.new()
	_sprite.name = "HeroSprite"
	_sprite.pixel_size = _pixel
	# Turned to the camera by hand each frame (see _place) so a roll can spin it.
	_sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.shaded = false
	_sprite.double_sided = true
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sprite.hframes = DIRECTIONS
	_sprite.centered = true
	# Put the feet baseline of the cell on the node origin.
	_sprite.offset = Vector2(0, _baseline - _cell.y * 0.5)
	add_child(_sprite)
	_shadow = _make_shadow()
	add_child(_shadow)
	set_hero(hero if not hero.is_empty() else DEFAULT_HERO)


static func hero_for_class(class_id: String) -> String:
	return CLASS_HERO.get(class_id, DEFAULT_HERO)


func set_hero(id: String) -> void:
	if id == hero and not _textures.is_empty():
		return
	hero = id
	_textures.clear()
	_rows.clear()
	_sequences.clear()
	var meta_path := ATLAS_ROOT + "%s/%s_atlas.json" % [id, id]
	if FileAccess.file_exists(meta_path):
		var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
		if meta is Dictionary:
			_rows = meta.get("rows", {})
			_sequences = meta.get("sequences", {})
			var cell: Array = meta.get("cell", [132, 96])
			_cell = Vector2(float(cell[0]), float(cell[1]))
			_baseline = float(meta.get("baseline", BASELINE_PX))
			_soft = bool(meta.get("soft", false))
	for pose: String in ACTIONS:
		var path := ATLAS_ROOT + "%s/%s_%s.png" % [id, id, pose]
		if ResourceLoader.exists(path):
			_textures[pose] = load(path)
	# One dodge sheet per hero: the Arcanist blinks, the Guardian rolls.
	for pose: String in ["dodge_roll", "dodge_blink"]:
		if _textures.has(pose):
			_textures["dodge"] = _textures[pose]
			_rows["dodge"] = _rows.get(pose, 1)
	if _sprite != null:
		_sprite.offset = Vector2(0, _baseline - _cell.y * 0.5)
		# Painted spirits keep their soft glow; pixel heroes keep a hard edge.
		_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED if _soft else SpriteBase3D.ALPHA_CUT_DISCARD
		if _shadow != null:
			_shadow_base = _cell.x / 132.0
			_shadow.scale = Vector3.ONE * _shadow_base
		_roll_radius = _curled_radius()
		_sprite.texture = null
		_set_pose("idle")


func action(name: String, _step := 0, length := 0.5) -> void:
	if not ACTION_POSE.has(name):
		return
	_action = ACTION_POSE[name]
	_action_left = maxf(length, 0.18)
	_action_len = _action_left
	# Every hero with a roll sheet rolls, the Guardian's shield dash included.
	if name == "dodge_roll" or (name == "dodge_dash" and _textures.has("dodge")):
		_spin_total = _action_left
		_spin_left = _action_left
		_roll_from = global_position
		_roll_turn = 0.0
		_spin_sign = 0.0
		_landed = false
		_ghost_clock = 0.0
	if name == "hit":
		flash(Color(1, 0.35, 0.3), 1.0)


func hit_stop(seconds: float) -> void:
	_hold = maxf(_hold, seconds)


func flash(color := Color(1, 0.2, 0.15), strength := 1.0) -> void:
	_flash_color = color
	_flash = strength


func set_party_color(_color: Color) -> void:
	pass


func _process(delta: float) -> void:
	if _hold > 0.0:
		_hold -= delta
		return
	_clock += delta
	_action_left -= delta
	var pose := "idle"
	var bob := 0
	var row := 0
	if fallen:
		pose = "sit"
	elif _action_left > 0.0:
		pose = _action
		var played: Array = _sequences.get(pose, [])
		if played.size() > 1:
			# Several frames of one action: play them once over the action.
			var t := clampf(1.0 - _action_left / maxf(_action_len, 0.01), 0.0, 0.999)
			row = int(played[int(t * played.size())])
	elif airborne:
		pose = "jump"
	elif ratio > 0.06 and _sequences.get("walk", []).size() > 1 and (ratio <= 0.72 or not _textures.has("run")):
		# Walk cycle frames (spirits, Sigrid's two strides): step through them,
		# faster when moving faster; above run speed the run pose takes over.
		pose = "walk"
		var cycle: Array = _sequences["walk"]
		var stride := int(_clock * WALK_FPS * clampf(0.6 + ratio, 0.6, 1.6))
		row = int(cycle[stride % cycle.size()])
		bob = 1 if stride % 2 == 1 else 0
	elif ratio > 0.72:
		pose = "run"
		var sequence: Array = _sequences.get("run", [])
		if sequence.size() > 1:
			# Real run cycle: RUN_FPS frames per second through the atlas rows,
			# lifting a pixel on the passing/contact frames.
			var step := int(_clock * RUN_FPS)
			row = int(sequence[step % sequence.size()])
			bob = 1 if step % 2 == 1 else 0
		else:
			# Single run key: alternate it with the walk key on each stride.
			pose = "run" if fmod(_clock, 0.34) < 0.17 else "walk"
			bob = 1 if fmod(_clock, 0.17) < 0.085 else 0
	elif ratio > 0.06:
		pose = "walk" if fmod(_clock, 0.46) < 0.23 else "idle"
		bob = 1 if fmod(_clock, 0.23) < 0.115 else 0
	else:
		bob = 1 if fmod(_clock, 1.6) < 0.8 else 0 # breathing: one pixel
	_set_pose(pose)
	_row = clampi(row, 0, _sprite.vframes - 1)
	_sprite.frame = _row * DIRECTIONS + _direction_index()
	_place(delta, bob)
	_flash = maxf(0.0, _flash - delta * 4.0)
	var base := Color.WHITE.lerp(NIGHT_TINT, _night())
	_sprite.modulate = base.lerp(_flash_color * 1.6, clampf(_flash, 0.0, 1.0) * 0.7)
	_shadow.visible = not airborne
	_update_ghosts(delta)


## Faces the sprite to the camera (a manual billboard) and plays the dodge roll:
## push-off squash, a full turn around the middle of the curled body on a gravity
## arc, then a landing squash with dust. Ghost copies trail it as motion blur.
func _place(delta: float, bob: int) -> void:
	var cam := get_viewport().get_camera_3d()
	var view := cam.global_basis.orthonormalized() if cam != null else Basis.IDENTITY
	var feet := global_position + Vector3(0, bob * _pixel, 0)
	if cam != null and cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		feet += view.z * DEPTH_LIFT
	var turned := view
	var squash := Vector2.ONE
	var hop := 0.0
	if _spin_left > 0.0:
		_spin_left -= delta
		var t := clampf(1.0 - _spin_left / maxf(_spin_total, 0.01), 0.0, 1.0)
		if _spin_sign == 0.0:
			# Clockwise on screen when moving right, counter-clockwise when moving
			# left; straight toward/away from the camera it tumbles clockwise.
			_spin_sign = -1.0 if (-global_basis.z).dot(view.x) >= 0.0 else 1.0
		var r := _roll_radius
		if t < ROLL_PUSH:
			# Push-off: crouch into the roll.
			var k := sin(t / ROLL_PUSH * PI * 0.5)
			squash = Vector2(1.0 + 0.14 * k, 1.0 - 0.2 * k)
		elif t < ROLL_LAND:
			# The body turns as far as it really travels: a free roll makes one full
			# turn, a roll stopped by a wall or a tree stops turning with it.
			var moved := Vector2(global_position.x - _roll_from.x, global_position.z - _roll_from.z).length()
			var p := clampf(moved / maxf(roll_distance * 0.93, 0.5), 0.0, 1.0)
			_roll_turn = maxf(_roll_turn, TAU * p)
			turned = view.rotated(view.z, _spin_sign * _roll_turn)
			# Gravity arc over the same progress: no hop without travel.
			hop = ROLL_HOP * 4.0 * p * (1.0 - p)
			# Rotate around the centre of the curled body, lifted by the hop.
			feet += view.y * (r + hop) - turned.y * r
			_ghost_clock -= delta
			if _ghost_clock <= 0.0 and p > 0.02 and p < 0.98:
				_ghost_clock = GHOST_EVERY
				_spawn_ghost(Transform3D(turned, feet))
		else:
			if not _landed:
				_landed = true
				_land_impact()
			# Landing: squash on contact, small overshoot, back to rest.
			var v := (t - ROLL_LAND) / (1.0 - ROLL_LAND)
			# A roll cut short settles quickly to the nearest upright angle.
			var rest := roundf(_roll_turn / TAU) * TAU
			if absf(rest - _roll_turn) > 0.01:
				var settle := view.rotated(view.z, _spin_sign * lerpf(_roll_turn, rest, smoothstep(0.0, 0.6, v)))
				var r2 := _roll_radius
				feet += view.y * r2 - settle.y * r2
				turned = settle
			var k := sin(v * PI) * (1.0 - v * 0.5)
			squash = Vector2(1.0 + 0.16 * k, 1.0 - 0.22 * k + 0.06 * sin(v * TAU) * v)
	_sprite.global_transform = Transform3D(turned * Basis.from_scale(Vector3(squash.x, squash.y, 1.0)), feet)
	if _shadow != null:
		# The shadow shrinks and fades a little while the body is in the air.
		_shadow.scale = Vector3.ONE * _shadow_base * (1.0 - 0.3 * hop / ROLL_HOP)


## Dust where the roll lands (every peer sees it; the shake is the owner's, in
## player_controller).
func _land_impact() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	PixelFx.emit(scene, global_position + Vector3(0, 0.06, 0), "land_dust")
	PixelFx.emit(scene, global_position + Vector3(0, 0.1, 0), "dodge")


## One after-image: a copy of the current frame left where the sprite is now,
## lightened with the hero's tint, fading out over GHOST_LIFE.
func _spawn_ghost(at: Transform3D) -> void:
	if _sprite.texture == null:
		return
	var ghost := Sprite3D.new()
	ghost.top_level = true
	ghost.texture = _sprite.texture
	ghost.hframes = _sprite.hframes
	ghost.vframes = _sprite.vframes
	ghost.frame = _sprite.frame
	ghost.pixel_size = _sprite.pixel_size
	ghost.offset = _sprite.offset
	ghost.centered = true
	ghost.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	ghost.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	ghost.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	ghost.shaded = false
	ghost.double_sided = true
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.render_priority = -1
	var tint: Color = GHOST_TINT.get(hero, Color(1, 0.95, 0.85))
	ghost.modulate = Color(tint.r, tint.g, tint.b, GHOST_ALPHA)
	add_child(ghost)
	# A hair behind the hero so the real sprite always draws on top.
	ghost.global_transform = Transform3D(at.basis, at.origin - at.basis.z * 0.02)
	_ghosts.append([ghost, 0.0])


func _update_ghosts(delta: float) -> void:
	for i in range(_ghosts.size() - 1, -1, -1):
		var entry: Array = _ghosts[i]
		entry[1] = float(entry[1]) + delta
		var ghost := entry[0] as Sprite3D
		var left := 1.0 - float(entry[1]) / GHOST_LIFE
		if left <= 0.0 or not is_instance_valid(ghost):
			if is_instance_valid(ghost):
				ghost.queue_free()
			_ghosts.remove_at(i)
			continue
		ghost.modulate.a = GHOST_ALPHA * left * left


## Half the height of the curled roll pose (front column), the radius it turns on.
func _curled_radius() -> float:
	var fallback := _pixel * HEIGHT_PX * 0.45
	var tex: Texture2D = _textures.get("dodge")
	if tex == null:
		return fallback
	var image := tex.get_image()
	if image == null or image.is_empty():
		return fallback
	if image.is_compressed():
		image.decompress()
	var used := image.get_region(Rect2i(0, 0, int(_cell.x), int(_cell.y))).get_used_rect()
	return fallback if used.size.y <= 0 else used.size.y * 0.5 * _pixel


func spinning() -> bool:
	return _spin_left > 0.0


func _night() -> float:
	if _day_night == null:
		var scene := get_tree().current_scene
		_day_night = scene.get_node_or_null("DayNight") if scene != null else null
		if _day_night == null:
			return 0.0
	return float(_day_night.call("night_amount")) if _day_night.has_method("night_amount") else 0.0


func _set_pose(pose: String) -> void:
	# Missing sheets fall back: run -> walk, anything -> idle -> walk (spirits have no idle).
	while not _textures.has(pose) and POSE_FALLBACK.has(pose):
		pose = POSE_FALLBACK[pose]
	if not _textures.has(pose):
		pose = "idle" if _textures.has("idle") else "walk"
	var tex: Texture2D = _textures.get(pose)
	if _sprite.texture != tex:
		_sprite.frame = 0
		_sprite.texture = tex
		_sprite.vframes = maxi(1, int(_rows.get(pose, 1)))


## Facing of the hero relative to the screen, snapped to 8 sheet columns.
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
	var toward := cam.global_basis.z # points from the scene to the viewer
	toward.y = 0.0
	var sx := facing.dot(right.normalized())
	var sy := facing.dot(toward.normalized())
	# 0 = facing the viewer (S); positive turns toward screen-left (SW, W, NW...).
	var angle := atan2(-sx, sy)
	var step := int(round(angle / (TAU / DIRECTIONS)))
	return posmod(step, DIRECTIONS)


func _make_shadow() -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.9, 0.5)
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

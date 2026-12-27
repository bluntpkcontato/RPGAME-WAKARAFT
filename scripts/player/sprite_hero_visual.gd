extends Node3D
## 2D sprite preview of a hero (Runa, Haldor, Sigrid, Bjorn) inside the 3D world: a camera-facing
## pixel sprite that picks one of 8 directions from the hero's facing and the camera.
##
## Original directional atlases plus generated temporal clips for supported
## facings. Elevated idle art is selected from the actual camera pitch.

const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const SpriteMotion = preload("res://scripts/player/sprite_motion.gd")
const ARMOR_SHADER = preload("res://shaders/sprite_hero_armor.gdshader")
const ATLAS_ROOT := "res://assets/characters/sprites/"
## Armor tier visual highlights on 2D hero sprites (0 = starter, 1 = leather, 2 = iron, 3 = runic).
const ARMOR_STYLES := {
	1: {"rim": Color("#e09b52"), "edge": Color("#543118"), "rim_strength": 0.65, "bevel": 0.45, "metal": 0.08, "pulse": 0.0},
	2: {"rim": Color("#dceaf7"), "edge": Color("#384a5e"), "rim_strength": 0.80, "bevel": 0.62, "metal": 0.24, "pulse": 1.2},
	3: {"rim": Color("#75f0d6"), "edge": Color("#1d5952"), "rim_strength": 0.95, "bevel": 0.78, "metal": 0.22, "pulse": 3.0},
}
const ACTIONS := ["idle", "walk", "run", "jump", "attack", "dodge_blink", "dodge_roll", "build", "mine", "chop", "craft", "eat", "sit"]
## When a hero has no sheet for a pose, try these before falling back to idle
## (no axe sheet yet: chopping swings the pickaxe; without it, the work crouch).
const POSE_FALLBACK := {"chop": "mine", "mine": "build", "run": "walk"}
## Hero shown for each class (others fall back to DEFAULT_HERO).
const CLASS_HERO := {"arcanist": "runa", "guardian": "haldor", "ranger": "sigrid", "druid": "druid", "necromancer": "runa"}
const DEFAULT_HERO := "runa"
## Column order in every atlas: S, SW, W, NW, N, NE, E, SE in screen terms.
const DIRECTIONS := 8
## Standing height (m) of the idle pose; HEIGHT_PX matches build_hero_atlas.py so one
## art pixel is one screen pixel at 720p with the exploration camera (ortho size 19).
const HERO_HEIGHT := 1.78
const HEIGHT_PX := 68.0
## Real standing height (m) of each hero: the men are taller than the women,
## even though their stocky sprites are drawn with shorter proportions.
const HERO_STATURE := {"haldor": 1.86, "druid": 1.84, "sigrid": 1.70, "runa": 1.66}
## Every sheet (and every direction in it) is drawn at its own size, so the
## drawn feet-to-head height is measured and scaled to the hero's stature.
## Value: share of the standing height a pose really reaches (a runner leans).
## Poses not listed (jump, roll, sit, work...) keep the scale of the idle sheet.
const POSE_STANCE := {"idle": 1.0, "walk": 0.99, "run": 0.97, "attack": 0.95}
## Measured heights per texture path: PackedFloat32Array, one per direction.
static var _stature_cache := {}
const BASELINE_PX := 88.0
const CELL_H := 96.0
## Painted sprites carry their own light: keep them unshaded and only dim at night.
const NIGHT_TINT := Color(0.62, 0.68, 0.9)
## The sprite is pushed this far toward the (orthographic) camera so uneven
## ground, path and grass never clip its feet; on screen it does not move.
const DEPTH_LIFT := 0.7
## Run cycle speed (frames per second) when the hero has several run frames.
const RUN_FPS := 9.0
const STRIDE_DUST_M := 1.3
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
var _armor_mat: ShaderMaterial
var _armor_tier := 0
var _textures: Dictionary = {}
var _rows: Dictionary = {}       # pose -> frames stacked in its atlas
var _sequences: Dictionary = {}  # pose -> row playback order (from <hero>_atlas.json)
var _generated: Dictionary = {}
var _generated_textures: Dictionary = {}
var _active_generated: Dictionary = {}
var elevated_view := false
var _using_elevated_art := false
## Elevated art only exists for standing still: while moving or acting every
## frame (the walk/idle alternation included) stays in the normal projection,
## or the hero would flicker between two camera angles on each step.
var _still := true
const ELEVATED_ENTER_DEG := 40.0
const ELEVATED_EXIT_DEG := 34.0
var _row := 0
var _action := ""
var _action_left := 0.0
var _hold := 0.0
var _clock := 0.0
var _flash := 0.0
var _flash_color := Color.WHITE
var _pixel := HERO_HEIGHT / HEIGHT_PX
var _day_night: Node
var _motion := SpriteMotion.new()
var _strides := 0
var _cell := Vector2(132, 96)
var _baseline := BASELINE_PX
var _soft := false
var _painted := false
var _generated_cell := Vector2(132, 96)
var _generated_baseline := 88.0
var _action_len := 0.5
var _spin_left := 0.0
var _spin_total := 0.0
var _spin_sign := 1.0
var _landed := false
var _roll_radius := 0.0      # half the height of the curled dodge pose (m)
var _ghost_clock := 0.0
var _ghosts: Array = []      # [Sprite3D, age]
var _shadow_base := 1.0
var _pose_name := "idle"        # pose actually shown (after fallbacks)
var _pose_profile := PackedFloat32Array()  # its drawn height per direction (px)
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
	# Placed every rendered frame from the interpolated body position.
	_sprite.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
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
	_generated.clear()
	_generated_textures.clear()
	_active_generated.clear()
	var family := ATLAS_ROOT + id + "/"
	_painted = FileAccess.file_exists(family + "painted/" + id + "_atlas.json")
	if _painted:
		family += "painted/"
	var meta_path := family + id + "_atlas.json"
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
		var path := family + "%s_%s.png" % [id, pose]
		if ResourceLoader.exists(path):
			_textures[pose] = load(path)
	var generated_path := family + "generated/manifest.json"
	if FileAccess.file_exists(generated_path):
		var generated_meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(generated_path))
		if generated_meta is Dictionary:
			var generated_size: Array = generated_meta.get("cell", [132, 96])
			_generated_cell = Vector2(float(generated_size[0]), float(generated_size[1]))
			_generated_baseline = float(generated_meta.get("baseline", 88.0))
			_generated = generated_meta.get("actions", {})
			for key: String in _generated:
				var texture_path: String = _generated[key].get("texture", "")
				if ResourceLoader.exists(texture_path):
					_generated_textures[key] = load(texture_path)
	# One dodge sheet per hero: the Arcanist blinks, the others roll.
	for pose: String in ["dodge_roll", "dodge_blink"]:
		if _textures.has(pose):
			_textures["dodge"] = _textures[pose]
			_rows["dodge"] = _rows.get(pose, 1)
			if _sequences.has(pose):
				_sequences["dodge"] = _sequences[pose]
	if _sprite != null:
		_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if _painted else BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_sprite.offset = Vector2(0, _baseline - _cell.y * 0.5)
		# Painted spirits keep their soft glow; pixel heroes keep a hard edge.
		_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED if _soft else SpriteBase3D.ALPHA_CUT_DISCARD
		if _shadow != null:
			_shadow_base = 1.0 if _painted else _cell.x / 132.0
			_shadow.scale = Vector3.ONE * _shadow_base
		_pixel = _stature() / _idle_reference(0)
		_sprite.pixel_size = _pixel
		_roll_radius = _curled_radius()
		_sprite.texture = null
		_set_pose("idle")
		_apply_armor_material()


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
		_motion.hit()
		flash(Color(1, 0.35, 0.3), 1.0)


func hit_stop(seconds: float) -> void:
	_hold = maxf(_hold, seconds)


func flash(color := Color(1, 0.2, 0.15), strength := 1.0) -> void:
	_flash_color = color
	_flash = strength


func set_party_color(_color: Color) -> void:
	pass


func set_armor_tier(tier: int) -> void:
	_armor_tier = clampi(tier, 0, 3)
	_apply_armor_material()


func uses_frame_roll() -> bool:
	return int(_rows.get("dodge", 1)) > 1 and _sequences.get("dodge", []).size() > 1


func _apply_armor_material() -> void:
	if _sprite == null:
		return
	var has_armor := _armor_tier > 0 and ARMOR_STYLES.has(_armor_tier)
	# Painted sprites always use the shader so their camera-facing quad writes
	# upright vertical depth (no clipping into bridge railings/walls behind them).
	# Every hero sprite uses it (also for the light ink outline), except the
	# soft glowing spirit forms, whose blended edges cannot take a hard line.
	if _soft:
		_sprite.material_override = null
		return
	if _armor_mat == null:
		_armor_mat = ShaderMaterial.new()
		_armor_mat.shader = ARMOR_SHADER
	if has_armor:
		var style: Dictionary = ARMOR_STYLES[_armor_tier]
		_armor_mat.set_shader_parameter("rim_color", style["rim"])
		_armor_mat.set_shader_parameter("edge_color", style["edge"])
		_armor_mat.set_shader_parameter("rim_strength", float(style["rim_strength"]))
		_armor_mat.set_shader_parameter("bevel_strength", float(style["bevel"]))
		_armor_mat.set_shader_parameter("metallic_contrast", float(style["metal"]))
		_armor_mat.set_shader_parameter("pulse_speed", float(style["pulse"]))
	else:
		_armor_mat.set_shader_parameter("rim_strength", 0.0)
		_armor_mat.set_shader_parameter("bevel_strength", 0.0)
		_armor_mat.set_shader_parameter("metallic_contrast", 0.0)
		_armor_mat.set_shader_parameter("pulse_speed", 0.0)
	_armor_mat.set_shader_parameter("art_texel_scale", _cell.y / CELL_H)
	_armor_mat.set_shader_parameter("upright_depth", 1.0 if _painted else 0.0)
	_sprite.material_override = _armor_mat
	_sync_armor_uniforms(_sprite.modulate)


func _sync_armor_uniforms(tint: Color) -> void:
	if _sprite == null or _sprite.material_override != _armor_mat or _armor_mat == null or _sprite.texture == null:
		return
	var col := _sprite.frame % DIRECTIONS
	var vrows := maxi(1, _sprite.vframes)
	var r_idx := clampi(_sprite.frame / DIRECTIONS, 0, vrows - 1)
	_armor_mat.set_shader_parameter("albedo_tex", _sprite.texture)
	_armor_mat.set_shader_parameter("tint", tint)
	_armor_mat.set_shader_parameter("cell_uv_min", Vector2(float(col) / DIRECTIONS, float(r_idx) / vrows))
	_armor_mat.set_shader_parameter("cell_uv_max", Vector2(float(col + 1) / DIRECTIONS, float(r_idx + 1) / vrows))
	_armor_mat.set_shader_parameter("upright_depth", 1.0 if _painted and _spin_left <= 0.0 else 0.0)


func _process(delta: float) -> void:
	_update_camera_view()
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
	elif ratio > 0.06 and _sequences.get("walk", []).size() > 1:
		# The painted walk cycle (both legs, five frames) is the hero's normal
		# locomotion at every speed: frames follow the distance walked, so the
		# legs cycle faster when moving faster and never slide. The run pose
		# is left for heroes without a walk cycle.
		pose = "walk"
		var cycle: Array = _sequences["walk"]
		var stride := int(_motion.travelled * SpriteMotion.WALK_FRAMES_PER_M) if _motion.stepping() else int(_clock * WALK_FPS * clampf(0.6 + ratio, 0.6, 1.6))
		row = int(cycle[stride % cycle.size()])
		bob = 1 if stride % 2 == 1 else 0
	elif ratio > 0.72:
		pose = "run"
		var sequence: Array = _sequences.get("run", [])
		if sequence.size() > 1 or not _generated_key("run", _direction_index()).is_empty():
			# Real run cycle: RUN_FPS frames per second through the atlas rows,
			# lifting a pixel on the passing/contact frames.
			var step := int(_motion.travelled * SpriteMotion.RUN_FRAMES_PER_M) if _motion.stepping() else int(_clock * RUN_FPS)
			row = int(sequence[step % sequence.size()]) if not sequence.is_empty() else 0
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
	_still = pose == "idle" and ratio <= 0.06 and _action_left <= 0.0 and not airborne and not fallen
	_set_pose(pose)
	_update_motion(delta)
	_footstep_dust()
	var direction := _motion.column(_direction_angle(), delta, _action_left > 0.0 or _spin_left > 0.0)
	if not _active_generated.is_empty():
		var count := int(_active_generated.frames[direction])
		if _action_left > 0.0:
			var phase := clampf(1.0 - _action_left / maxf(_action_len, 0.01), 0.0, 0.999)
			row = int(phase * count)
		else:
			var fps := RUN_FPS if ratio > 0.72 else (WALK_FPS if ratio > 0.06 else 2.0)
			row = int(_clock * fps) % maxi(count, 1)
			if _motion.stepping() and ratio > 0.06:
				var per_metre := SpriteMotion.RUN_FRAMES_PER_M if ratio > 0.72 else SpriteMotion.WALK_FRAMES_PER_M
				row = int(_motion.travelled * per_metre) % maxi(count, 1)
	_row = clampi(row, 0, _sprite.vframes - 1)
	_sprite.frame = _row * DIRECTIONS + direction
	_update_scale(direction)
	_place(delta, bob)
	_flash = maxf(0.0, _flash - delta * 4.0)
	var base := Color.WHITE.lerp(NIGHT_TINT, _night())
	var tint := base.lerp(_flash_color * 1.6, clampf(_flash, 0.0, 1.0) * 0.7)
	_sprite.modulate = tint
	_sync_armor_uniforms(tint)
	_shadow.visible = not airborne
	_update_ghosts(delta)


## Faces the sprite to the camera (a manual billboard) and plays the dodge roll:
## push-off squash, a full turn around the middle of the curled body on a gravity
## arc, then a landing squash with dust. Ghost copies trail it as motion blur.
func _place(delta: float, bob: int) -> void:
	var cam := get_viewport().get_camera_3d()
	var view := cam.global_basis.orthonormalized() if cam != null else Basis.IDENTITY
	# Painted animation already contains vertical motion. Translating the whole
	# card for "breathing" made planted boots float above the selection ring.
	var feet := global_position + Vector3(0, 0 if _painted else bob * _pixel, 0)
	if SpriteMotion.enabled:
		feet = get_global_transform_interpolated().origin + _motion.offset
	var base_basis := view
	var height_comp := 1.0
	if cam != null and _painted:
		# Both painted view families already contain perspective. A second
		# projection plus vertical compensation made thin, stretched silhouettes.
		# Keep the drawing's aspect ratio and its feet pivot at every camera angle.
		pass
	elif cam != null and cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		feet += view.z * DEPTH_LIFT
	elif cam != null:
		# Upright Y-axis billboard in perspective view: feet-to-head stays strictly
		# inside the vertical collision capsule so the sprite never tilts backward
		# through bridge railings, walls, fences or cliffs.
		var cam_z := Vector3(view.z.x, 0.0, view.z.z)
		cam_z = cam_z.normalized() if cam_z.length_squared() > 0.0001 else Vector3.BACK
		var cam_x := Vector3.UP.cross(cam_z).normalized()
		base_basis = Basis(cam_x, Vector3.UP, cam_z)
		height_comp = _height_comp(_view_cos())
	var turned := base_basis
	var squash := Vector2.ONE
	var hop := 0.0
	if _spin_left > 0.0:
		_spin_left -= delta
		var t := clampf(1.0 - _spin_left / maxf(_spin_total, 0.01), 0.0, 1.0)
		if _spin_sign == 0.0:
			# Clockwise on screen when moving right, counter-clockwise when moving
			# left; straight toward/away from the camera it tumbles clockwise.
			_spin_sign = -1.0 if (-global_basis.z).dot(base_basis.x) >= 0.0 else 1.0
		var r := _roll_radius * height_comp
		if t < ROLL_PUSH:
			# Push-off: crouch into the roll.
			var k := sin(t / ROLL_PUSH * PI * 0.5)
			squash = Vector2(1.0 + 0.14 * k, 1.0 - 0.2 * k)
		elif t < ROLL_LAND:
			var moved := Vector2(global_position.x - _roll_from.x, global_position.z - _roll_from.z).length()
			var p := clampf(moved / maxf(roll_distance * 0.93, 0.5), 0.0, 1.0)
			if uses_frame_roll():
				# Real multi-frame roll animation: hop cleanly along travel progress
				# with a subtle forward lean instead of spinning the sprite upside-down.
				hop = ROLL_HOP * 4.0 * p * (1.0 - p)
				var lean := deg_to_rad(8.0) * sin(p * PI)
				turned = base_basis.rotated(base_basis.z, _spin_sign * lean)
				feet += base_basis.y * hop
			else:
				# Single-frame roll fallback: turn one full circle over real travel.
				_roll_turn = maxf(_roll_turn, TAU * p)
				turned = base_basis.rotated(base_basis.z, _spin_sign * _roll_turn)
				hop = ROLL_HOP * 4.0 * p * (1.0 - p)
				feet += base_basis.y * (r + hop) - turned.y * r
			_ghost_clock -= delta
			if _ghost_clock <= 0.0 and p > 0.02 and p < 0.98:
				_ghost_clock = GHOST_EVERY
				_spawn_ghost(Transform3D(turned * Basis.from_scale(Vector3(1.0, height_comp, 1.0)), feet))
		else:
			if not _landed:
				_landed = true
				_land_impact()
			# Landing: squash on contact, small overshoot, back to rest.
			var v := (t - ROLL_LAND) / (1.0 - ROLL_LAND)
			if not uses_frame_roll():
				# A roll cut short settles quickly to the nearest upright angle.
				var rest := roundf(_roll_turn / TAU) * TAU
				if absf(rest - _roll_turn) > 0.01:
					var settle := base_basis.rotated(base_basis.z, _spin_sign * lerpf(_roll_turn, rest, smoothstep(0.0, 0.6, v)))
					var r2 := _roll_radius * height_comp
					feet += base_basis.y * r2 - settle.y * r2
					turned = settle
			var k := sin(v * PI) * (1.0 - v * 0.5)
			squash = Vector2(1.0 + 0.16 * k, 1.0 - 0.22 * k + 0.06 * sin(v * TAU) * v)
	if SpriteMotion.enabled and _spin_left <= 0.0:
		turned = base_basis.rotated(base_basis.z.normalized(), _motion.lean)
		squash *= _motion.scale
	_sprite.global_transform = Transform3D(turned * Basis.from_scale(Vector3(squash.x, squash.y * height_comp, 1.0)), feet)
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
	ghost.texture_filter = _sprite.texture_filter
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


func _stature() -> float:
	return float(HERO_STATURE.get(hero, HERO_HEIGHT))


## Drawn feet-to-head height of the hero's idle sheet in one direction (px):
## the scale reference for poses that are not standing (jump, roll, work...).
func _idle_reference(direction: int) -> float:
	if not HERO_STATURE.has(hero):
		return HEIGHT_PX
	var tex: Texture2D = _textures.get("idle", _textures.get("walk"))
	var profile := _stature_profile(tex, _cell, _baseline)
	var h := profile[direction] if direction < profile.size() else 0.0
	if h <= 0.0:
		for v: float in profile:
			h = maxf(h, v)
	return h if h > HEIGHT_PX * 0.6 else HEIGHT_PX


## Per direction (column), the median height from the feet line to the top of
## the drawing over every non-empty frame of the sheet. Cached per texture.
static func _stature_profile(tex: Texture2D, cell: Vector2, baseline: float) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	result.resize(DIRECTIONS)
	if tex == null:
		return result
	var cache_key := "%s|%d" % [tex.resource_path if not tex.resource_path.is_empty() else str(tex.get_instance_id()), int(cell.y)]
	if _stature_cache.has(cache_key):
		return _stature_cache[cache_key]
	var image := tex.get_image()
	if image != null and not image.is_empty():
		if image.is_compressed():
			image.decompress()
		var cw := int(cell.x)
		var ch := int(cell.y)
		var rows := image.get_height() / maxi(ch, 1)
		for column in mini(DIRECTIONS, image.get_width() / maxi(cw, 1)):
			var heights: Array[float] = []
			for r in rows:
				var used := image.get_region(Rect2i(column * cw, r * ch, cw, ch)).get_used_rect()
				if used.size.y > 4:
					heights.append(baseline - float(used.position.y))
			if not heights.is_empty():
				heights.sort()
				result[column] = heights[heights.size() / 2]
	_stature_cache[cache_key] = result
	return result


## How tall an upright sprite looks on screen relative to its real height under
## the current camera (perspective foreshortening times the stretch in _place).
## Cosine of the angle the camera looks down at the hero's chest from: the
## line of sight, not the camera's own tilt (the shoulder camera sees the hero
## off-centre, from a lower angle than it is pointed at).
func _view_cos() -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return 1.0
	var eye := cam.global_position - (global_position + Vector3(0, 0.9, 0))
	if cam.projection == Camera3D.PROJECTION_ORTHOGONAL or eye.length_squared() < 0.01:
		eye = cam.global_basis.z
	return clampf(Vector2(eye.x, eye.z).length() / maxf(eye.length(), 0.001), 0.0, 1.0)


## How long the hero looks on screen as an upright sprite (with the stretch
## _place gives it), as a share of the length a camera-facing drawing needs
## to look the same, measured through the camera.
func _upright_vs_facing() -> float:
	var view_cos := _view_cos()
	var fallback := maxf(view_cos * _height_comp(view_cos), 0.35)
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.projection == Camera3D.PROJECTION_ORTHOGONAL or cam.is_position_behind(global_position):
		return fallback
	# Whole-body lengths, not one metre: a near camera's perspective is not
	# linear over the figure. Second pass with the facing length it implies.
	var feet := cam.unproject_position(global_position)
	var tall := _stature()
	var up := cam.global_basis.orthonormalized().y
	var upright := feet.distance_to(cam.unproject_position(global_position + Vector3.UP * tall * _height_comp(view_cos)))
	var ratio := fallback
	for i in 2:
		var facing := feet.distance_to(cam.unproject_position(global_position + up * tall * ratio))
		if facing < 0.5:
			return fallback
		ratio = clampf(ratio * upright / facing, 0.35, 1.2)
	return ratio


static func _height_comp(pitch_cos: float) -> float:
	return clampf(1.0 / lerpf(1.0, clampf(pitch_cos, 0.45, 1.0), 0.72), 1.0, 1.52)


## World size of one art pixel for the frame shown now, so the hero keeps one
## stature whatever sheet, direction or camera view is on screen.
func _update_scale(direction: int) -> void:
	if not HERO_STATURE.has(hero):
		return
	if _painted:
		var measured := _pose_profile[direction] if direction < _pose_profile.size() else 0.0
		var reference := _idle_reference(direction)
		# Uniform size only: never stretch one axis to make an image meet a
		# collision capsule. Lower poses retain their authored crouch/jump.
		var drawn := measured if measured > 0.0 and POSE_STANCE.has(_pose_name) else reference
		var stance := float(POSE_STANCE.get(_pose_name, 1.0))
		var pitch := rad_to_deg(acos(_view_cos()))
		var projection := lerpf(1.0, 0.78, smoothstep(15.0, 50.0, pitch))
		_pixel = _stature() * stance * projection / maxf(drawn, 1.0)
		_sprite.pixel_size = _pixel
		return
	var reference := _idle_reference(direction)
	var drawn := reference
	var measured := _pose_profile[direction] if direction < _pose_profile.size() else 0.0
	if measured > 0.0:
		if _using_elevated_art:
			# Elevated drawings already carry the camera's foreshortening and face
			# the camera: size them like an upright sprite seen from this pitch.
			var screen := _upright_vs_facing()
			drawn = clampf(measured / screen, reference * 0.8, reference * 1.3)
		elif POSE_STANCE.has(_pose_name):
			drawn = clampf(measured / float(POSE_STANCE[_pose_name]), reference * 0.85, reference * 1.2)
	_pixel = _stature() / drawn
	_sprite.pixel_size = _pixel


func spinning() -> bool:
	return _spin_left > 0.0


func _night() -> float:
	if _day_night == null:
		var scene := get_tree().current_scene
		_day_night = scene.get_node_or_null("DayNight") if scene != null else null
		if _day_night == null:
			return 0.0
	return float(_day_night.call("night_amount")) if _day_night.has_method("night_amount") else 0.0


func _update_camera_view() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	# How steeply the camera looks down at the hero itself (line of sight to
	# the chest), so the shoulder camera switches only when it is really above.
	var pitch := rad_to_deg(acos(_view_cos()))
	if cam.projection != Camera3D.PROJECTION_ORTHOGONAL and cam.global_position.y < global_position.y + 0.9:
		pitch = -pitch
	if elevated_view:
		elevated_view = pitch > ELEVATED_EXIT_DEG
	else:
		elevated_view = pitch >= ELEVATED_ENTER_DEG


func _generated_key(pose: String, direction: int) -> String:
	# The "seen from above" sheets (topdown/*) were dropped by the user: they
	# read worse than the normal art under the isometric camera. Only the
	# normal view is used, at every camera angle.
	var views: Array = ["normal"]
	for view: String in views:
		var key := view + "/" + pose
		if not _generated_textures.has(key):
			continue
		var frames: Array = _generated[key].get("frames", [])
		if direction >= 0 and direction < frames.size() and int(frames[direction]) > 0:
			return key
	return ""


func _set_pose(pose: String) -> void:
	# Missing sheets fall back: run -> walk, anything -> idle -> walk (spirits have no idle).
	while not _textures.has(pose) and POSE_FALLBACK.has(pose):
		pose = POSE_FALLBACK[pose]
	if not _textures.has(pose):
		pose = "idle" if _textures.has("idle") else "walk"
	var tex: Texture2D = _textures.get(pose)
	var frames := maxi(1, int(_rows.get(pose, 1)))
	var key := _generated_key(pose, _direction_index())
	_using_elevated_art = key.begins_with("topdown/")
	_active_generated = {}
	_pose_name = pose
	if not key.is_empty():
		_active_generated = _generated[key]
		tex = _generated_textures[key]
		frames = maxi(1, tex.get_height() / int(_generated_cell.y))
		_sprite.offset = Vector2(0, _generated_baseline - _generated_cell.y * 0.5)
		_pose_profile = _stature_profile(tex, _generated_cell, _generated_baseline)
	else:
		_sprite.offset = Vector2(0, _baseline - _cell.y * 0.5)
		_pose_profile = _stature_profile(tex, _cell, _baseline)
	if _sprite.texture != tex:
		_sprite.frame = 0
		_sprite.texture = tex
		_sprite.vframes = frames


## Facing of the hero relative to the screen, snapped to 8 sheet columns.
func _direction_index() -> int:
	return posmod(int(round(_direction_angle())), DIRECTIONS)


## The same facing before snapping, in column units.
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
	var toward := cam.global_basis.z # points from the scene to the viewer
	toward.y = 0.0
	var sx := facing.dot(right.normalized())
	var sy := facing.dot(toward.normalized())
	# 0 = facing the viewer (S); positive turns toward screen-left (SW, W, NW...).
	return atan2(-sx, sy) / (TAU / DIRECTIONS)


## A small puff behind the heels every other stride while running.
func _footstep_dust() -> void:
	if not _motion.stepping() or ratio <= 0.72 or airborne or _spin_left > 0.0:
		return
	var strides := int(_motion.travelled / STRIDE_DUST_M)
	if strides == _strides:
		return
	_strides = strides
	var scene := get_tree().current_scene
	if scene != null:
		PixelFx.emit(scene, global_position + global_basis.z * 0.25 + Vector3(0, 0.08, 0), "step_dust")


func _update_motion(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if not SpriteMotion.enabled or cam == null:
		return
	var facing := -global_basis.z
	facing.y = 0.0
	var right := cam.global_basis.x
	right.y = 0.0
	var attack := -1.0
	if _action == "attack" and _action_left > 0.0:
		attack = clampf(1.0 - _action_left / maxf(_action_len, 0.01), 0.0, 1.0)
	_motion.update(delta, hero, get_global_transform_interpolated().origin, facing.normalized(), right.normalized(),
			airborne, _still, attack)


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

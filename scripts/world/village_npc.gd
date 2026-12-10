extends Node3D
## Villager drawn as a camera-facing 8-direction pixel sprite (same pipeline as
## the wolf sprite: Sprite3D, hard alpha, night tint). Atlases live in
## assets/npcs/sprites/<sheet>.png + .json, columns ordered S,SE,E,NE,N,NW,W,SW
## (as seen from the camera), rows = walk frames.
##
## A villager with `stations` works as that crafting station for anyone who
## talks to them (the director treats the "npc_station" group like built
## stations), so the village smith forges and the peddler brews potions.

const ATLAS_ROOT := "res://assets/npcs/sprites/"
const Fx = preload("res://scripts/combat/fx.gd")
const NIGHT_TINT := Color(0.46, 0.52, 0.74)
const DIRECTIONS := 8
const TALK_RADIUS := 2.6

const ROLES := {
	"blacksmith": {"sheet": "blacksmith", "height": 1.8, "name": "Bruno, o Ferreiro / Bruno the Smith",
		"stations": ["forge", "workbench"], "open": "forge",
		"verb": "Pedir ao ferreiro: forja e bancada / Ask the smith: forge and bench",
		"lines": ["O fogo tá no ponto. / The fire's just right.", "Traz minério que eu bato. / Bring ore, I'll hammer it.", "Machado cego não corta nada. / A dull axe cuts nothing."]},
	"merchant": {"sheet": "shopkeeper", "height": 1.55, "name": "Tico, o Mascate / Tico the Peddler",
		"stations": ["alchemy"], "open": "alchemy",
		"verb": "Ver as poções do Tico / See Tico's potions",
		"lines": ["Poções frescas, quase sem efeito colateral! / Fresh potions, hardly any side effects!", "Li num livro que isso funciona. / I read in a book this works.", "Essência dos rasgos vira cura. / Rift essence becomes healing."]},
	"dog": {"sheet": "dog", "height": 0.8, "name": "Caramelo / Caramelo"},
}

@export var role := "blacksmith"
## Yaw the villager turns back to when nobody is around.
@export var rest_yaw := 0.0

var stations: Array = []
var display_name := ""
var _info: Dictionary = {}
var _sprite: Sprite3D
var _label: Label3D
var _cell := Vector2(84, 140)
var _baseline := 138.0
var _frames := 1
var _pixel := 0.013
var _clock := 0.0
var _talk_cooldown := 0.0
var _day_night: Node
var _director: Node


func _ready() -> void:
	_info = ROLES.get(role, {})
	stations = _info.get("stations", [])
	display_name = str(_info.get("name", role))
	add_to_group("interactable")
	add_to_group("village_npcs")
	if not stations.is_empty():
		add_to_group("npc_station")
	rotation.y = rest_yaw
	_build_sprite(str(_info.get("sheet", role)), float(_info.get("height", 1.7)))
	_label = Label3D.new()
	_label.text = display_name.get_slice(" / ", 0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.fixed_size = true
	_label.pixel_size = 0.0011
	_label.font_size = 22
	_label.outline_size = 6
	_label.modulate = Color("#f4e7c6")
	_label.position.y = float(_info.get("height", 1.7)) + 0.35
	_label.visible = false
	add_child(_label)


func _build_sprite(sheet: String, height: float) -> void:
	var meta_path := ATLAS_ROOT + sheet + ".json"
	if FileAccess.file_exists(meta_path):
		var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
		if meta is Dictionary:
			_cell = Vector2(meta["cell"][0], meta["cell"][1])
			_baseline = float(meta.get("baseline", _cell.y))
			_frames = int(meta.get("frames", 1))
			_pixel = height / maxf(float(meta.get("height_px", _cell.y)), 1.0)
	_sprite = Sprite3D.new()
	_sprite.name = "Sprite"
	if ResourceLoader.exists(ATLAS_ROOT + sheet + ".png"):
		_sprite.texture = load(ATLAS_ROOT + sheet + ".png")
	_sprite.hframes = DIRECTIONS
	_sprite.vframes = _frames
	_sprite.pixel_size = _pixel
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.shaded = false
	_sprite.double_sided = true
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sprite.offset = Vector2(0, _baseline - _cell.y * 0.5)
	add_child(_sprite)
	add_child(_make_shadow(height))


# --- Interaction --------------------------------------------------------------

func interaction_radius() -> float:
	return TALK_RADIUS


func distance_to(at: Vector3) -> float:
	return Vector2(global_position.x - at.x, global_position.z - at.z).length()


func interaction_info(_player: Node) -> Dictionary:
	if stations.is_empty() or _get_director() == null or not bool(_director.call("is_running")):
		return {}
	return {"kind": "craft", "priority": 2, "hold": 0.25, "text": str(_info.get("verb", "Falar / Talk")), "ok": true, "station": str(_info.get("open", ""))}


# --- Frame update ---------------------------------------------------------------

func _process(delta: float) -> void:
	_clock += delta
	_talk_cooldown = maxf(0.0, _talk_cooldown - delta)
	var near := _nearest_player(7.0)
	var want := rest_yaw
	if near != null:
		var to := near.global_position - global_position
		want = atan2(-to.x, -to.z)
		_label.visible = true
		if _talk_cooldown <= 0.0 and distance_to(near.global_position) < 4.2:
			_say()
	else:
		_label.visible = _nearest_player(11.0) != null
	rotation.y = lerp_angle(rotation.y, want, minf(1.0, delta * 5.0))
	_draw(0, 1 if fmod(_clock, 1.4) < 0.7 else 0)


func _say() -> void:
	var lines: Array = _info.get("lines", [])
	if lines.is_empty():
		return
	_talk_cooldown = 18.0
	var scene := get_tree().current_scene
	if scene != null:
		Fx.floating_text(scene, global_position + Vector3(0, float(_info.get("height", 1.7)) + 0.6, 0), str(lines[randi() % lines.size()]).get_slice(" / ", 0), Color("#f4e7c6"), 26)


## Picks the frame for this row and the current camera, and billboards it.
func _draw(row: int, bob: int) -> void:
	if _sprite == null:
		return
	_sprite.frame = clampi(row, 0, _frames - 1) * DIRECTIONS + _direction_index()
	var cam := get_viewport().get_camera_3d()
	var view := cam.global_basis.orthonormalized() if cam != null else Basis.IDENTITY
	_sprite.global_transform = Transform3D(view, global_position + Vector3(0, bob * _pixel, 0))
	_sprite.modulate = Color.WHITE.lerp(NIGHT_TINT, _night())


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
	# Sheet order S, SE, E, NE, N, ... : clockwise on screen from "facing us".
	var angle := atan2(facing.dot(right.normalized()), facing.dot(toward.normalized()))
	return posmod(int(round(angle / (TAU / DIRECTIONS))), DIRECTIONS)


func _nearest_player(radius: float) -> Node3D:
	var best: Node3D = null
	var best_d := radius
	for p: Node in get_tree().get_nodes_in_group("players"):
		var d := distance_to((p as Node3D).global_position)
		if d < best_d:
			best_d = d
			best = p
	return best


func _get_director() -> Node:
	if _director == null or not is_instance_valid(_director):
		_director = get_tree().get_first_node_in_group("director")
	return _director


func _night() -> float:
	if _day_night == null:
		var scene := get_tree().current_scene
		_day_night = scene.get_node_or_null("DayNight") if scene != null else null
		if _day_night == null:
			return 0.0
	return float(_day_night.call("night_amount")) if _day_night.has_method("night_amount") else 0.0


func _make_shadow(height: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.55, 0.32) * clampf(height / 1.0, 0.7, 1.8)
	quad.orientation = PlaneMesh.FACE_Y
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var d := Vector2((x + 0.5) / 8.0 - 1.0, (y + 0.5) / 8.0 - 1.0).length()
			img.set_pixel(x, y, Color(0.05, 0.06, 0.04, 0.4 if d < 0.85 else 0.0))
	mat.albedo_texture = ImageTexture.create_from_image(img)
	var shadow := MeshInstance3D.new()
	shadow.name = "BlobShadow"
	shadow.mesh = quad
	shadow.material_override = mat
	shadow.position.y = 0.03
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return shadow

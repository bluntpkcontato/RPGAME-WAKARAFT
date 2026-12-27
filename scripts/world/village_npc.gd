extends Node3D
## Villager drawn as a camera-facing 8-direction pixel sprite (same pipeline as
## the wolf sprite: Sprite3D, hard alpha, night tint). Atlases live in
## assets/npcs/sprites/<sheet>.png + .json, columns ordered S,SE,E,NE,N,NW,W,SW
## (as seen from the camera), rows = walk frames.
##
## A villager with `stations` works as that crafting station for anyone who
## talks to them (the director treats the "npc_station" group like built
## stations), so the village smith forges and the peddler brews potions.

const GameData = preload("res://scripts/game/game_data.gd")
const ATLAS_ROOT := "res://assets/npcs/sprites/"
const Fx = preload("res://scripts/combat/fx.gd")
const SpriteOutline = preload("res://scripts/combat/sprite_outline.gd")
const ArtFlags = preload("res://scripts/core/art_flags.gd")
const CreatedHeroVisual = preload("res://scripts/player/created_hero_visual.gd")
const HeroAppearance = preload("res://scripts/player/hero_appearance.gd")
const NpcUniform = preload("res://scripts/player/npc_uniform.gd")
const Craft = preload("res://scripts/world/village_craft.gd")
const AnimeInk = preload("res://scripts/combat/anime_ink.gd")
const NIGHT_TINT := Color(0.46, 0.52, 0.74)
const DIRECTIONS := 8
const TALK_RADIUS := 2.6

const ROLES := {
	"blacksmith": {"sheet": "blacksmith", "height": 1.8, "name": "Bruno, o Ferreiro / Bruno the Smith",
		"stations": ["forge", "workbench", "smith"], "open": "forge",
		"look": {"top": "colete", "feet": "botas", "hair": "medio", "skin": "morena"},
		"verb": "Missões do ferreiro e forja / Smith quests and forge",
		"lines": ["O fogo tá no ponto. / The fire's just right.", "Traz minério que eu bato. / Bring ore, I'll hammer it.", "Machado cego não corta nada. / A dull axe cuts nothing."]},
	"merchant": {"sheet": "shopkeeper", "height": 1.55, "name": "Tico, o Mascate / Tico the Peddler",
		"stations": ["alchemy"], "open": "alchemy",
		"look": {"top": "tunica", "feet": "sapatos", "skin": "pessego"},
		"verb": "Ver as poções do Tico / See Tico's potions",
		"lines": ["Poções frescas, quase sem efeito colateral! / Fresh potions, hardly any side effects!", "Li num livro que isso funciona. / I read in a book this works.", "Essência dos rasgos vira cura. / Rift essence becomes healing."]},
	"keeper": {"sheet": "shopkeeper", "height": 1.76, "name": "Ivo, Guardião do Baú / Ivo, Chest Keeper",
		"verb": "Abrir baú / Open chest",
		"lines": ["O que você guarda aqui, eu entrego em qualquer posto. / What you store here, I hand over at any post."]},
	"scout": {"sheet": "shopkeeper", "height": 1.72, "name": "Batedora Sigrid / Scout Sigrid",
		"look": {"top": "tunica", "feet": "botas", "hair": "medio", "skin": "morena"},
		"lines": ["A trilha muda depois da ponte. / The trail changes after the bridge.", "Olhe para os sinais, não só para os monstros. / Watch the signs, not only the monsters."]},
	"dog": {"sheet": "dog", "height": 0.8, "name": "Caramelo / Caramelo"},
}

@export var role := "blacksmith"
## Yaw the villager turns back to when nobody is around.
@export var rest_yaw := 0.0
## Corpo pronto em assets/world/incoming_tripo; vazio = herói vestido em código.
@export var model_id := ""
## Roupa e aparência próprias: ["sailor", cor, {aparência}].
var outfit: Array = []

var stations: Array = []
## Ferreiro de fora da vila: a bancada só dele (GameData.REGIONAL_SMITHS).
var post := ""
## Posto do guardião: a tampa do baú abre junto com a janela.
var chest_post: Node3D
var _chest_menu: Node
## "!" sobre o ferreiro quando há uma peça pronta para forjar.
var _mark: Label3D
var display_name := ""
var _info: Dictionary = {}
var _sprite: Sprite3D
var _label: Label3D
var _cell := Vector2(84, 140)
var _baseline := 138.0
var _frames := 1
var _pixel := 0.013
var _clock := 0.0
var activity := "work"
var _work_left := 0.0
var _motion := preload("res://scripts/world/resident_motion.gd").new()
var _talk_cooldown := 0.0
var _day_night: Node
var _director: Node


## `yaw`: para onde ele olha (0 = +Z, como as bancas).
static func place_service(parent: Node3D, job: String, at: Vector3, title := "", station := "", yaw := 0.0) -> void:
	var npc := new()
	npc.name = "Npc_" + job
	npc.role = job
	npc.display_name = title
	npc.post = station
	npc.position = at
	npc.rest_yaw = PI + yaw
	if job == "keeper":
		npc.outfit = ["merchant", Color("#564185"), {"hair": "medio", "hair_color": "grisalho", "feet": "botas"}]
		# Separado do NPC para o baú não girar junto com ele.
		npc.chest_post = Craft.chest_post(parent, at, yaw)
		npc.position = at + Craft.KEEPER_AT.rotated(Vector3.UP, yaw)
	elif job == "merchant":
		npc.outfit = ["merchant", Color("#227979"), {"hair": "medio", "hair_color": "ruivo", "feet": "botas"}]
	parent.add_child(npc)


func _ready() -> void:
	_info = ROLES.get(role, {})
	stations = (_info.get("stations", []) as Array).duplicate()
	if not post.is_empty():
		stations.append(post)
		set_meta("post", post)
	var regional := not display_name.is_empty()
	if regional:
		_info = _info.duplicate()
		_info["verb"] = "Usar a forja / Use forge" if role == "blacksmith" else "Ver poções / See potions"
		_info["name"] = display_name
	if not regional and role in ["blacksmith", "merchant"] or not post.is_empty():
		_mark = Label3D.new()
		_mark.text = "!"
		_mark.font_size = 96
		_mark.outline_size = 24
		_mark.modulate = Color("#ffd24a")
		_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_mark.no_depth_test = true
		_mark.position.y = float(_info.get("height", 1.8)) + 1.0
		_mark.visible = false
		add_child(_mark)
	display_name = str(_info.get("name", role))
	add_to_group("interactable")
	add_to_group("journal_contacts")
	set_meta("contact", "local_" + role if regional else role)
	add_to_group("village_npcs")
	if not stations.is_empty():
		add_to_group("npc_station")
	rotation.y = rest_yaw
	if role != "dog":
		_motion.setup(self)
	if ArtFlags.SPRITES_2D:
		_build_sprite(str(_info.get("sheet", role)), float(_info.get("height", 1.7)))
	else:
		_build_model(float(_info.get("height", 1.7)))
	_label = Label3D.new()
	_label.text = display_name.get_slice(" / ", 0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.fixed_size = true
	_label.pixel_size = 0.00082
	_label.font_size = 22
	_label.outline_size = 6
	_label.modulate = NpcUniform.GOLD
	_label.position.y = float(_info.get("height", 1.7)) + 0.35
	_label.visible = false
	add_child(_label)


## Aldeões usam o herói 3D com outra roupa; o Caramelo é modelado em código.
func _build_model(height: float) -> void:
	if role == "dog":
		var pet: Node3D = Craft.dog(self)
		pet.name = "Model"
		AnimeInk.ink(pet, AnimeInk.HERO, 2.6)
		return
	if role == "blacksmith" or not model_id.is_empty():
		var smith := preload("res://scripts/world/tripo_npc_visual.gd").new()
		smith.name = "Model"
		smith.model_id = model_id if not model_id.is_empty() else "smith"
		add_child(smith)
		return
	var hero: Node3D = CreatedHeroVisual.new()
	hero.name = "Model"
	hero.scale = Vector3.ONE * (height / 1.8)
	var look: Dictionary = HeroAppearance.defaults()
	look.merge(outfit[2] if not outfit.is_empty() else _info.get("look", {}), true)
	add_child(hero)
	hero.call("apply_appearance", look)
	hero.call("set_class_gear_enabled", false)   # ofício, não guerreiro
	if not outfit.is_empty():
		NpcUniform.dress(hero, outfit[0], outfit[1])
		return
	NpcUniform.dress(hero, "smith" if role == "blacksmith" else "merchant", Color("#3f6b4a"))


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
	SpriteOutline.apply(_sprite, true)
	add_child(_sprite)
	add_child(_make_shadow(height))


# --- Interaction --------------------------------------------------------------

func interaction_radius() -> float:
	return TALK_RADIUS


func distance_to(at: Vector3) -> float:
	return Vector2(global_position.x - at.x, global_position.z - at.z).length()


func interaction_info(_player: Node) -> Dictionary:
	if (stations.is_empty() and role != "keeper") or _get_director() == null or not bool(_director.call("is_running")):
		return {}
	return {"kind": "craft", "priority": 2, "hold": 0.25, "text": str(_info.get("verb", "Falar / Talk")), "ok": true, "station": str(_info.get("open", ""))}


# --- Frame update ---------------------------------------------------------------

func _process(delta: float) -> void:
	_clock += delta
	_talk_cooldown = maxf(0.0, _talk_cooldown - delta)
	if _mark != null and Engine.get_process_frames() % 20 == 0:
		_mark.visible = post.is_empty() and _has_mask_quest() or _has_ready_piece() if role == "blacksmith" else _has_first_mount()
	if chest_post != null and Engine.get_process_frames() % 6 == 0:
		if not is_instance_valid(_chest_menu):
			_chest_menu = get_tree().get_first_node_in_group("chest_menu")
		preload("res://scripts/world/prop_models.gd").set_chest_open(chest_post, _chest_menu != null and bool(_chest_menu.get("active")) and _nearest_player(5.0) != null)
	if _motion.talking(self, delta):
		activity = "talk"
		return
	var resting: bool = _get_director() != null and _director.get("phase") == "night"
	activity = "rest" if resting else "work"
	_work_left -= delta
	if _work_left <= 0 and not resting and role in ["blacksmith", "merchant"] and has_node("Model"):
		_work_left = 1.85 if role == "blacksmith" else 7.0
		get_node("Model").call("action", "build" if role == "blacksmith" else "cheer", 0, 0.65)
		if role == "blacksmith":
			preload("res://scripts/combat/organic_fx.gd").sparks(self, global_position + Vector3(0.55, 0.9, -0.25), Vector3.UP, Color("#ffac46"), 4, 1.8)
	var near := _nearest_player(2.0)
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


## Tico: a missão da primeira montaria para pegar (dourado) ou entregar (verde).
func _has_first_mount() -> bool:
	var director := _get_director()
	if director == null or not bool(director.call("is_running")):
		return false
	var stage := int(director.get("quests").call("stage_of", "first_mount", director))
	_mark.modulate = Color("#7cf29c") if stage == 2 else Color("#ffd24a")
	return stage in [0, 2]


## Bruno: a armadura do Colosso para pegar (dourado) ou entregar (verde).
func _has_mask_quest() -> bool:
	var director := _get_director()
	if director == null or not bool(director.call("is_running")):
		return false
	var state: String = preload("res://scripts/game/mask_quests.gd").mark("blacksmith", director)
	_mark.modulate = Color("#7cf29c") if state == "ready" else Color("#ffd24a")
	return not state.is_empty()


func _has_ready_piece() -> bool:
	var director := _get_director()
	if director == null or not bool(director.call("is_running")):
		return false
	var peer := multiplayer.get_unique_id()
	var mine := "smith" if post.is_empty() else post      # cada um avisa só das peças dele
	if not post.is_empty():
		_mark.modulate = Color("#ffd24a")
	for item: String in GameData.RECIPES:
		var recipe: Dictionary = GameData.RECIPES[item]
		if recipe.has("set") and str(recipe.get("station", "")) == mine and str(director.call("set_lock", str(recipe["set"]))).is_empty() and not director.call("owns_gear", peer, item) and director.call("can_afford", recipe["cost"]) \
				and int(director.call("level_of", peer)) >= int(recipe.get("level", 1)):
			return true
	return false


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
	SpriteOutline.sync(_sprite, _sprite.modulate)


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

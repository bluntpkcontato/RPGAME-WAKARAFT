extends Node3D
## Modular Blender 5.2 rigged hero (built on the KayKit CC0 skeleton + 76 clips).
## Supports runtime facial customization (eyes, eye_color, ears, nose, mouth),
## hair/beard, race proportions, class gear, weapons, gathering tools, and 3
## fitted armor tiers (Leather, Iron, Runic) sharing the exact same rig.
## Toggle: Project Settings > ecos_do_ermo/visual/modular_hero, `--no-modular-hero`, or F7.

const MODEL = preload("res://assets/characters/modular_hero.glb")
const PALETTE_SHADER = preload("res://shaders/character_palette.gdshader")
const Catalog = preload("res://scripts/player/character_catalog.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")

const COMBO := [
	"1H_Melee_Attack_Slice_Horizontal",
	"1H_Melee_Attack_Slice_Diagonal",
	"1H_Melee_Attack_Chop",
]

const CLIP_CANDIDATES := {
	"idle": ["Idle"],
	"walk": ["Walking_A"],
	"run": ["Running_A"],
	"attack": ["1H_Melee_Attack_Slice_Horizontal"],
	"charged": ["1H_Melee_Attack_Chop"],
	"shoot": ["2H_Ranged_Shoot", "1H_Ranged_Shoot", "Throw", "Spellcast_Shoot", "1H_Melee_Attack_Slice_Horizontal"],
	"cast": ["Spellcast_Shoot", "Spellcast_Raise", "Spellcasting", "Cheer", "1H_Melee_Attack_Chop"],
	"block": ["Blocking"],
	"hit": ["Hit_A"],
	"special": ["Spellcast_Raise", "Cheer", "1H_Melee_Attack_Chop"],
	"cheer": ["Cheer"],
	"dodge_dash": ["Dodge_Forward"],
	"dodge_roll": ["Dodge_Forward"],
	"dodge_blink": ["Dodge_Backward", "Dodge_Forward"],
	"chop": ["1H_Melee_Attack_Chop"],
	"mine": ["1H_Melee_Attack_Chop"],
	"build": ["Interact"],
	"revive": ["Interact"],
	"death": ["Death_A_Pose"],
}

const LOOPING := ["idle", "walk", "run", "block"]

const EAR_MESHES := {
	"human": "Ear_Human",
	"pointed": "Ear_Pointed",
	"long": "Ear_Long",
}
const NOSE_MESHES := {
	"straight": "Nose_Straight",
	"broad": "Nose_Broad",
	"pointed": "Nose_Pointed",
}
const EYE_MESHES := {
	"standard": "Eyes_Standard",
	"fierce": "Eyes_Fierce",
	"bright": "Eyes_Bright",
	"wise": "Eyes_Wise",
}
const MOUTH_MESHES := {
	"neutral": "Mouth_Neutral",
	"smile": "Mouth_Smile",
	"stern": "Mouth_Stern",
	"fangs": "Mouth_Fangs",
}
const HAIR_MESHES := {
	"short": "Hair_Short",
	"tied": "Hair_Tied",
	"long": "Hair_Long",
}
const BEARD_MESHES := {
	"trimmed": "Beard_Trimmed",
	"long": "Beard_Long",
}
const ARMOR_MESHES := [
	"Armor_Leather",
	"Armor_Iron",
	"Armor_Runic",
]

@export var model_scale := 0.85
@export var walk_clip_speed := 0.67
@export var run_clip_speed := 2.3
@export_range(0.0, 0.6, 0.01) var run_threshold := 0.3

@export_group("Race Proportions / Proporções por Raça")
@export var dwarf_proportions := Vector3(1.14, 0.84, 1.10)
@export var elf_proportions := Vector3(0.94, 1.06, 0.94)
@export var orc_proportions := Vector3(1.14, 1.06, 1.12)

var player: AnimationPlayer
var tree: AnimationTree
var playback: AnimationNodeStateMachinePlayback
var ratio := 0.0
var ground_speed := 0.0
var remaining := 0.0
var fallen := false
var model: Node3D
var action_speed := 1.0

var right_hand_root: BoneAttachment3D
var left_hand_root: BoneAttachment3D
var axe: Node3D
var pickaxe: Node3D
var hammer: Node3D
var arcanist_staff: Node3D
var druid_staff: Node3D
var ranger_bow: Node3D

var _resolved_clips: Dictionary = {}
var _parts: Dictionary = {}
var _slot_materials: Dictionary = {}
var _hold := 0.0
var _flash := 0.0
var _flash_color := Color(1.0, 0.25, 0.2)
var _party_color := Color("#cc9a62")
var _profile: Dictionary = {}
var _armor_tier := 0
var _active_tool := ""
var _base_scale := Vector3.ONE
var _dodge_anim := ""
var _dodge_elapsed := 0.0
var _dodge_len := 0.26


func _ready() -> void:
	model = MODEL.instantiate()
	model.name = "Model"
	add_child(model)
	model.scale = Vector3.ONE * model_scale
	# KayKit faces +Z in glTF, the controller faces -Z.
	model.rotation.y = PI
	player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_index_meshes_and_materials(model)
	_build_attachments()
	_build_tree()
	if not _profile.is_empty():
		apply_profile(_profile)
	set_armor_tier(_armor_tier)


func _index_meshes_and_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		_parts[mi.name] = mi
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var src_mat := mi.mesh.surface_get_material(s)
				if src_mat == null:
					continue
				# Keep textured KayKit weapons as-is; replace untextured palette slots with our stylized shader.
				if src_mat is BaseMaterial3D and (src_mat as BaseMaterial3D).albedo_texture != null:
					continue
				var base_name := src_mat.resource_name.split(".")[0]
				if base_name.is_empty():
					continue
				var shader_mat: ShaderMaterial = _slot_materials.get(base_name)
				if shader_mat == null:
					shader_mat = _create_palette_material(base_name, src_mat)
					_slot_materials[base_name] = shader_mat
				mi.set_surface_override_material(s, shader_mat)
	for child in node.get_children():
		_index_meshes_and_materials(child)


func _create_palette_material(slot_name: String, src_mat: Material) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = PALETTE_SHADER
	var color := Color.WHITE
	var rough := 0.90
	var metal := 0.0
	if src_mat is BaseMaterial3D:
		var bm := src_mat as BaseMaterial3D
		color = bm.albedo_color
		rough = bm.roughness
		metal = bm.metallic
	mat.set_shader_parameter("albedo_tint", color)
	mat.set_shader_parameter("roughness_value", rough)
	mat.set_shader_parameter("metallic_value", metal)
	mat.set_shader_parameter("rim_strength", 0.04 if slot_name != "Mat_EyeWhite" else 0.0)
	if slot_name == "Mat_Rune":
		mat.set_shader_parameter("emission_tint", Color("#58d6be"))
		mat.set_shader_parameter("emission_strength", 1.1)
	return mat


func _build_attachments() -> void:
	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null:
		return

	right_hand_root = BoneAttachment3D.new()
	right_hand_root.name = "RightHandSlot"
	skeleton.add_child(right_hand_root)
	right_hand_root.bone_name = "handslot.r"

	left_hand_root = BoneAttachment3D.new()
	left_hand_root.name = "LeftHandSlot"
	skeleton.add_child(left_hand_root)
	left_hand_root.bone_name = "handslot.l"

	axe = preload("res://assets/third_party/kenney/survival-kit/tool-axe.glb").instantiate()
	pickaxe = preload("res://assets/third_party/kenney/survival-kit/tool-pickaxe.glb").instantiate()
	hammer = Node3D.new()
	hammer.name = "ToolHammer"
	LowPoly.box(hammer, LowPoly.material("#62442e"), Vector3(0.06, 0.5, 0.06), Vector3(0, 0.1, 0))
	LowPoly.box(hammer, LowPoly.material("#81909a"), Vector3(0.28, 0.13, 0.13), Vector3(0, 0.34, 0))

	# Arcanist crystal staff (upright in handslot.r during Idle)
	arcanist_staff = Node3D.new()
	arcanist_staff.name = "ArcanistStaff"
	arcanist_staff.rotation_degrees = Vector3(0.0, 0.0, 82.0)
	LowPoly.limb(arcanist_staff, LowPoly.material("#5e3f28"), Vector3(0, -0.55, 0), Vector3(0, 0.95, 0), 0.032, 0.036, 6)
	LowPoly.box(arcanist_staff, LowPoly.material("#c99d4b", 0.25), Vector3(0.11, 0.09, 0.11), Vector3(0, 0.95, 0))
	var crystal_mat := LowPoly.material("#6fd8cf", 0.15, 0.9)
	LowPoly.limb(arcanist_staff, crystal_mat, Vector3(0, 0.98, 0), Vector3(0, 1.24, 0), 0.085, 0.012, 5)
	LowPoly.limb(arcanist_staff, crystal_mat, Vector3(0, 0.98, 0), Vector3(0, 0.86, 0), 0.085, 0.02, 5)

	# Druid living wood staff (upright in handslot.r during Idle)
	druid_staff = Node3D.new()
	druid_staff.name = "DruidStaff"
	druid_staff.rotation_degrees = Vector3(0.0, 0.0, 82.0)
	var wood_mat := LowPoly.material("#69472c")
	LowPoly.limb(druid_staff, wood_mat, Vector3(0, -0.55, 0), Vector3(0.03, 0.45, 0), 0.034, 0.030, 6)
	LowPoly.limb(druid_staff, wood_mat, Vector3(0.03, 0.45, 0), Vector3(-0.06, 0.96, 0.02), 0.030, 0.024, 6)
	LowPoly.limb(druid_staff, wood_mat, Vector3(-0.06, 0.96, 0.02), Vector3(0.10, 1.12, 0), 0.022, 0.010, 5)
	LowPoly.limb(druid_staff, wood_mat, Vector3(-0.06, 0.96, 0.02), Vector3(-0.16, 1.14, 0), 0.022, 0.010, 5)
	var seed_mat := LowPoly.material("#8be263", 0.0, 1.0)
	var seed_sphere := SphereMesh.new()
	seed_sphere.radius = 0.085
	seed_sphere.height = 0.17
	seed_sphere.radial_segments = 6
	seed_sphere.rings = 3
	var seed_mi := MeshInstance3D.new()
	seed_mi.mesh = seed_sphere
	seed_mi.material_override = seed_mat
	seed_mi.position = Vector3(-0.03, 1.06, 0.02)
	druid_staff.add_child(seed_mi)

	# Ranger recurve bow (held in left hand)
	ranger_bow = Node3D.new()
	ranger_bow.name = "RangerBow"
	ranger_bow.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	var bow_points: Array[Vector3] = [
		Vector3(0, -0.58, 0.14), Vector3(0, -0.30, 0.03), Vector3(0, 0, 0),
		Vector3(0, 0.30, 0.03), Vector3(0, 0.58, 0.14),
	]
	for i in bow_points.size() - 1:
		var r0 := 0.032 if i in [1, 2] else 0.022
		var r1 := 0.032 if i in [0, 1] else 0.022
		LowPoly.limb(ranger_bow, wood_mat, bow_points[i], bow_points[i + 1], r0, r1, 5)
	LowPoly.limb(ranger_bow, LowPoly.material("#cbb892"), bow_points[0], bow_points[4], 0.008, 0.008, 3)
	LowPoly.box(ranger_bow, LowPoly.material("#503427"), Vector3(0.06, 0.14, 0.07), Vector3.ZERO)

	for item: Node3D in [axe, pickaxe, hammer, arcanist_staff, druid_staff]:
		right_hand_root.add_child(item)
		item.hide()
	left_hand_root.add_child(ranger_bow)
	ranger_bow.hide()


func _build_tree() -> void:
	if player == null:
		return
	var machine := AnimationNodeStateMachine.new()
	var names: Array[String] = []
	for key: String in CLIP_CANDIDATES:
		var clip := _pick_clip(CLIP_CANDIDATES[key])
		if clip.is_empty():
			continue
		_resolved_clips[key] = clip
		_add_state(machine, key, clip)
		names.append(key)
	for i in COMBO.size():
		var clip := _pick_clip([COMBO[i], "1H_Melee_Attack_Slice_Horizontal", "Idle"])
		if not clip.is_empty():
			_resolved_clips["combo%d" % i] = clip
			_add_state(machine, "combo%d" % i, clip)
			names.append("combo%d" % i)
	for a: String in names:
		for b: String in names:
			if a != b:
				var transition := AnimationNodeStateMachineTransition.new()
				transition.xfade_time = 0.08
				machine.add_transition(a, b, transition)
	tree = AnimationTree.new()
	add_child(tree)
	tree.anim_player = tree.get_path_to(player)
	tree.tree_root = machine
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.active = true
	playback = tree.get("parameters/playback")
	if _resolved_clips.has("idle"):
		playback.start("idle")


func _pick_clip(candidates: Array) -> String:
	for candidate in candidates:
		var clip := str(candidate)
		if player.has_animation(clip):
			return clip
	var all := player.get_animation_list()
	return all[0] if not all.is_empty() else ""


func _add_state(machine: AnimationNodeStateMachine, key: String, clip: String) -> void:
	var animation := player.get_animation(clip)
	for track in range(animation.get_track_count() - 1, -1, -1):
		if animation.track_get_type(track) == Animation.TYPE_POSITION_3D and str(animation.track_get_path(track)).ends_with(":root"):
			animation.remove_track(track)
	if key in LOOPING:
		animation.loop_mode = Animation.LOOP_LINEAR
	var node := AnimationNodeAnimation.new()
	node.animation = clip
	machine.add_node(key, node)


func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 4.0)
		for mat: ShaderMaterial in _slot_materials.values():
			mat.set_shader_parameter("flash_amount", _flash)
			mat.set_shader_parameter("flash_color", _flash_color)

	if playback == null:
		return
	if _hold > 0.0:
		_hold -= delta
		return
	remaining = maxf(remaining - delta, 0.0)
	_update_dodge_motion(delta)
	var speed := action_speed
	if fallen:
		if _resolved_clips.has("death"):
			playback.travel("death")
		speed = 1.0
	elif remaining <= 0.0:
		if not _active_tool.is_empty():
			_set_tools("")
		speed = _locomotion()
	tree.advance(delta * speed)


func _update_dodge_motion(delta: float) -> void:
	if model == null:
		return
	var target_rot_x := 0.0
	var target_pos_y := 0.0
	var target_scale := _base_scale
	if not _dodge_anim.is_empty():
		_dodge_elapsed += delta
		var t := clampf(_dodge_elapsed / maxf(_dodge_len, 0.01), 0.0, 1.0)
		var arc := sin(t * PI)
		match _dodge_anim:
			"dodge_dash":
				# Aggressive forward lunge + stretch along movement axis.
				target_rot_x = -0.34 * arc
				target_pos_y = 0.06 * arc
				target_scale = Vector3(_base_scale.x * (1.0 - 0.10 * arc), _base_scale.y * (1.0 - 0.08 * arc), _base_scale.z * (1.0 + 0.18 * arc))
			"dodge_roll":
				# Crisp tucked forward somersault.
				target_rot_x = -TAU * (1.0 - pow(1.0 - t, 2.2))
				target_pos_y = 0.32 * arc
				target_scale = Vector3(_base_scale.x * (1.0 + 0.08 * arc), _base_scale.y * (1.0 - 0.14 * arc), _base_scale.z * (1.0 + 0.08 * arc))
			"dodge_blink":
				# Arcane phase pinch out & pop back in!
				var pinch := absf(cos(t * PI))
				target_scale = Vector3(_base_scale.x * lerpf(0.28, 1.0, pinch), _base_scale.y * lerpf(1.35, 1.0, pinch), _base_scale.z * lerpf(0.28, 1.0, pinch))
		if t >= 1.0:
			_dodge_anim = ""
		model.rotation.x = target_rot_x
		model.position.y = target_pos_y
		model.scale = target_scale
	else:
		var k := 1.0 - exp(-delta * 16.0)
		model.rotation.x = lerp_angle(model.rotation.x, 0.0, k)
		model.position.y = lerpf(model.position.y, 0.0, k)
		model.scale = model.scale.lerp(_base_scale, k)


func _locomotion() -> float:
	if ratio < 0.04:
		playback.travel("idle")
		return 1.0
	var running := ratio >= run_threshold
	playback.travel("run" if running else "walk")
	var clip_speed := (run_clip_speed if running else walk_clip_speed) * model_scale
	return clampf(ground_speed / maxf(clip_speed, 0.01), 0.4, 3.0)


func apply_profile(profile: Dictionary) -> void:
	_profile = Catalog.normalize(profile)
	if model == null:
		return

	var race: String = _profile["race"]
	var class_id: String = _profile["class"]
	var race_scale := Vector3.ONE
	match race:
		"dwarf":
			race_scale = dwarf_proportions
		"elf":
			race_scale = elf_proportions
		"orc":
			race_scale = orc_proportions
	_base_scale = race_scale * model_scale
	model.scale = _base_scale

	# Colors
	var skin := Catalog.skin_color(_profile)
	var iris := Catalog.eye_color(_profile)
	var hair_col: Color = Catalog.HAIR_COLORS.get(_profile["hair_color"], Color("#48312a"))
	var cloth_primary: Color = Catalog.OUTFIT_COLORS.get(_profile["outfit"], Color("#3c7660"))
	var cloth_secondary := cloth_primary.darkened(0.36)
	var cloth_trim := cloth_primary.lightened(0.35)

	_set_slot_color("Mat_Skin", skin)
	_set_slot_color("Mat_EyeIris", iris)
	_set_slot_color("Mat_Hair", hair_col)
	_set_slot_color("Mat_Brow", hair_col.darkened(0.22))
	_set_slot_color("Mat_Mouth", skin.darkened(0.45))
	_set_slot_color("Mat_ClothPrimary", cloth_primary)
	_set_slot_color("Mat_ClothSecondary", cloth_secondary)
	_set_slot_color("Mat_ClothTrim", cloth_trim)
	_set_slot_color("Mat_Crimson", _party_color if class_id == "guardian" else cloth_primary.darkened(0.18))

	# Facial features
	var ear_key := Catalog.resolved_ears(_profile)
	_select_exclusive(EAR_MESHES, ear_key)
	_select_exclusive(NOSE_MESHES, _profile["nose"])
	_select_exclusive(EYE_MESHES, _profile["eyes"])
	_select_exclusive(MOUTH_MESHES, _profile["mouth"])

	# Hair & Beard (respecting headwear so hair doesn't poke through hoods/hats)
	var hair_key: String = _profile["hair"]
	var hooded := class_id == "ranger"
	var hatted := class_id == "arcanist"
	for opt: String in HAIR_MESHES:
		var show := opt == hair_key
		if hooded and opt != "long":
			show = false
		if hatted and opt == "short":
			show = false
		_set_part_visible(HAIR_MESHES[opt], show)

	_select_exclusive(BEARD_MESHES, _profile["beard"])

	# Class garments & headgear
	_set_part_visible("Base_RobeSkirt", class_id == "arcanist" or class_id == "druid")
	_set_part_visible("Gear_WizardHat", class_id == "arcanist")
	_set_part_visible("Gear_RangerHood", class_id == "ranger")
	_set_part_visible("Gear_HeroCape", class_id == "guardian")
	_set_part_visible("Gear_DruidCrown", class_id == "druid")

	_refresh_weapons()


func set_armor_tier(tier: int) -> void:
	_armor_tier = clampi(tier, 0, ARMOR_MESHES.size())
	if model == null:
		return
	for i in ARMOR_MESHES.size():
		_set_part_visible(ARMOR_MESHES[i], i + 1 == _armor_tier)


func set_party_color(color: Color) -> void:
	_party_color = color
	if _profile.get("class") == "guardian":
		_set_slot_color("Mat_Crimson", _party_color)


func flash(color := Color(1.0, 0.25, 0.2), strength := 1.0) -> void:
	_flash_color = color
	_flash = clampf(strength, 0.0, 1.0)
	for mat: ShaderMaterial in _slot_materials.values():
		mat.set_shader_parameter("flash_amount", _flash)
		mat.set_shader_parameter("flash_color", _flash_color)


func hit_stop(seconds: float) -> void:
	_hold = maxf(_hold, seconds)


func action(kind: String, step: int, duration: float) -> void:
	if playback == null:
		return
	var state: String = "combo%d" % (step % COMBO.size()) if kind == "attack" else kind
	if not _resolved_clips.has(state):
		return
	var clip: String = _resolved_clips[state]
	remaining = maxf(duration, 0.2)
	if kind in ["dodge_dash", "dodge_roll", "dodge_blink"]:
		_dodge_anim = kind
		_dodge_elapsed = 0.0
		_dodge_len = remaining
	else:
		_dodge_anim = ""
	_set_tools(kind)
	playback.start(state, true)
	tree.set_meta("last_action", kind)
	action_speed = maxf(player.get_animation(clip).length / remaining, 0.25)


func _set_tools(kind: String) -> void:
	_active_tool = kind
	if right_hand_root == null:
		return
	axe.visible = kind == "chop"
	pickaxe.visible = kind == "mine"
	hammer.visible = kind == "build"
	_refresh_weapons()


func _refresh_weapons() -> void:
	var working := _active_tool in ["chop", "mine", "build", "revive"]
	var class_id: String = _profile.get("class", "guardian")
	_set_part_visible("1H_Sword", not working and class_id == "guardian")
	_set_part_visible("Badge_Shield", not working and class_id == "guardian")
	if arcanist_staff != null:
		arcanist_staff.visible = not working and class_id == "arcanist"
	if druid_staff != null:
		druid_staff.visible = not working and class_id == "druid"
	if ranger_bow != null:
		ranger_bow.visible = not working and class_id == "ranger"


func _select_exclusive(map: Dictionary, selected_key: String) -> void:
	for opt: String in map:
		_set_part_visible(map[opt], opt == selected_key)


func _set_part_visible(part_name: String, show: bool) -> void:
	var node: Node3D = _parts.get(part_name)
	if node != null:
		node.visible = show


func _set_slot_color(slot_name: String, color: Color) -> void:
	var mat: ShaderMaterial = _slot_materials.get(slot_name)
	if mat != null:
		mat.set_shader_parameter("albedo_tint", color)


func get_part(part_name: String) -> Node3D:
	return _parts.get(part_name)


func get_slot_material(slot_name: String) -> ShaderMaterial:
	return _slot_materials.get(slot_name)

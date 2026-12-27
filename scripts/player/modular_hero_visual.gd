extends Node3D
class_name CharacterVisual
## Modular stylized character visual (shared by Players, NPCs, and Humanoid Enemies).
## Supports:
##   - External Blender GLBs per base/slot (assets/characters/*) with graceful
##     fallback to the built-in modular_hero.glb until external sculpts arrive.
##   - Runtime Blend Shapes (Shape Keys) for face & body sliders + fallback scaling.
##   - Body Region Masking (Body_Torso, Body_UpperArms, etc.) to eliminate clipping.
##   - Dynamic skeleton rebinding for skinned clothing/armor + BoneAttachment sockets.
##   - Class-independent equipment slots alongside legacy class/armor-tier progression.

const DEFAULT_MODEL = preload("res://assets/characters/modular_hero.glb")
const PALETTE_SHADER = preload("res://shaders/character_palette.gdshader")
const Catalog = preload("res://scripts/player/character_catalog.gd")
const Assets = preload("res://scripts/player/character_assets.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const HeadLift = preload("res://scripts/player/head_lift.gd")

const COMBO := [
	"1H_Melee_Attack_Slice_Horizontal",
	"1H_Melee_Attack_Slice_Diagonal",
	"1H_Melee_Attack_Chop",
]

const CLIP_CANDIDATES := {
	"idle": ["Idle"],
	"walk": ["Walking_A"],
	"run": ["Running_A"],
	"backward": ["Walking_Backwards"],
	"strafe_left": ["Running_Strafe_Left"],
	"strafe_right": ["Running_Strafe_Right"],
	"attack": ["1H_Melee_Attack_Slice_Horizontal"],
	"charged": ["1H_Melee_Attack_Chop"],
	"shoot": ["2H_Ranged_Shoot", "1H_Ranged_Shoot", "Throw", "Spellcast_Shoot", "1H_Melee_Attack_Slice_Horizontal"],
	"cast": ["Spellcast_Shoot", "Spellcast_Raise", "Spellcasting", "Cheer", "1H_Melee_Attack_Chop"],
	"block": ["Blocking"],
	"hit": ["Hit_A"],
	"special": ["Spellcast_Raise", "Cheer", "1H_Melee_Attack_Chop"],
	"cheer": ["Cheer"],
	"dodge_dash": ["Dodge_Forward"],
	"dodge_roll": ["Trail_Roll", "Dodge_Forward"],
	"dodge_blink": ["Dodge_Backward", "Dodge_Forward"],
	"chop": ["1H_Melee_Attack_Chop"],
	"mine": ["1H_Melee_Attack_Chop"],
	"build": ["Interact"],
	"revive": ["Interact"],
	"jump": ["Jump_Start", "Jump_Full_Short"],
	"air": ["Jump_Idle", "Jump_Start"],
	"land": ["Jump_Land"],
	"death": ["Death_A_Pose"],
}

const GROUND_CLIPS := ["idle", "walk", "run"]
const LOOPING := ["idle", "walk", "run", "block", "air", "backward", "strafe_left", "strafe_right"]
const GROUND_BLEND := "parameters/locomotion/blend_position"
const WALK_BLEND_AT := 0.36

static var _shared_graph: AnimationNodeStateMachine
static var _shared_clips := {}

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

@export_group("Race Proportions / Proporções por Raça")
@export var dwarf_proportions := Vector3(1.14, 0.84, 1.10)
@export var elf_proportions := Vector3(0.94, 1.06, 0.94)
@export var orc_proportions := Vector3(1.14, 1.06, 1.12)

var player: AnimationPlayer
var tree: AnimationTree
var playback: AnimationNodeStateMachinePlayback
var skeleton: Skeleton3D
var _head_lift: HeadLift
var ratio := 0.0
var ground_speed := 0.0
var airborne := false
var turn_lean := 0.0
## Movement relative to facing (+1 forward / -1 back; side +1 = right).
var move_forward := 1.0
var move_side := 0.0
var remaining := 0.0
var fallen := false
var model: Node3D
var action_speed := 1.0

var head_socket: BoneAttachment3D
var back_socket: BoneAttachment3D
var right_hand_root: BoneAttachment3D
var left_hand_root: BoneAttachment3D
var axe: Node3D
var pickaxe: Node3D
var hammer: Node3D
var arcanist_staff: Node3D
var druid_staff: Node3D
var ranger_bow: Node3D

var _base_glb_path := ""
var _resolved_clips: Dictionary = {}
var _parts: Dictionary = {}
var _all_meshes: Array[MeshInstance3D] = []
var _slot_materials: Dictionary = {}
var _equipped_nodes: Dictionary = {}   # slot -> Array[Node]
var _equipment_ids: Dictionary = {}    # slot -> item_id
var _masked_regions: Dictionary = {}   # region_key -> bool
var _hides_hair_by_slot := false
var _use_class_gear := true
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
var _ground_blend := 0.0


func _ready() -> void:
	_load_base_model(Assets.FALLBACK_BASE_GLB)
	if not _profile.is_empty():
		apply_profile(_profile)
	set_armor_tier(_armor_tier)


func _load_base_model(glb_path: String) -> void:
	if _base_glb_path == glb_path and model != null:
		return
	_clear_base_model()
	_base_glb_path = glb_path
	var scene := _get_packed_scene(glb_path)
	if scene == null:
		scene = DEFAULT_MODEL
		_base_glb_path = Assets.FALLBACK_BASE_GLB
	model = scene.instantiate() as Node3D
	model.name = "Model"
	add_child(model)
	model.scale = Vector3.ONE * model_scale
	# KayKit / GLTF characters face +Z; controller faces -Z.
	model.rotation.y = PI
	player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton != null:
		_head_lift = HeadLift.new()
		_head_lift.name = "HeadLift"
		_head_lift.lift_degrees = HeadLift.HERO_LIFT_DEGREES
		skeleton.add_child(_head_lift)
	_index_meshes_and_materials(model, true)
	_build_attachments()
	_build_tree()


func _clear_base_model() -> void:
	_clear_all_equipped_nodes()
	if tree != null:
		tree.queue_free()
		tree = null
	playback = null
	if model != null:
		model.queue_free()
		model = null
	skeleton = null
	_head_lift = null
	player = null
	head_socket = null
	back_socket = null
	right_hand_root = null
	left_hand_root = null
	axe = null
	pickaxe = null
	hammer = null
	arcanist_staff = null
	druid_staff = null
	ranger_bow = null
	_parts.clear()
	_all_meshes.clear()
	_slot_materials.clear()


func _get_packed_scene(glb_path: String) -> PackedScene:
	if glb_path.is_empty() or glb_path == Assets.FALLBACK_BASE_GLB:
		return DEFAULT_MODEL
	if ResourceLoader.exists(glb_path):
		return ResourceLoader.load(glb_path) as PackedScene
	return null


func _index_meshes_and_materials(node: Node, register_parts := false) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if register_parts:
			_parts[mi.name] = mi
		if not _all_meshes.has(mi):
			_all_meshes.append(mi)
		_bind_palette_materials(mi)
	for child in node.get_children():
		_index_meshes_and_materials(child, register_parts)


func _bind_palette_materials(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		var src_mat := mi.mesh.surface_get_material(s)
		if src_mat == null:
			continue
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


func _find_bone_name(candidates: PackedStringArray) -> String:
	if skeleton == null:
		return ""
	for candidate: String in candidates:
		if skeleton.find_bone(candidate) >= 0:
			return candidate
	return ""


func _make_socket(socket_name: String, candidates: PackedStringArray) -> BoneAttachment3D:
	if skeleton == null:
		return null
	var bone := _find_bone_name(candidates)
	if bone.is_empty():
		return null
	var attachment := BoneAttachment3D.new()
	attachment.name = socket_name
	skeleton.add_child(attachment)
	attachment.bone_name = bone
	return attachment


func _build_attachments() -> void:
	if skeleton == null:
		return

	head_socket = _make_socket("HeadSocket", PackedStringArray(["head", "Head"]))
	back_socket = _make_socket("BackSocket", PackedStringArray(["chest", "UpperChest", "Chest", "spine", "Spine"]))
	right_hand_root = _make_socket("RightHandSlot", PackedStringArray(["handslot.r", "RightHand", "hand.r"]))
	left_hand_root = _make_socket("LeftHandSlot", PackedStringArray(["handslot.l", "LeftHand", "hand.l"]))

	if right_hand_root == null:
		return

	axe = preload("res://assets/third_party/kenney/survival-kit/tool-axe.glb").instantiate()
	pickaxe = preload("res://assets/third_party/kenney/survival-kit/tool-pickaxe.glb").instantiate()
	hammer = Node3D.new()
	hammer.name = "ToolHammer"
	LowPoly.box(hammer, LowPoly.material("#62442e"), Vector3(0.06, 0.5, 0.06), Vector3(0, 0.1, 0))
	LowPoly.box(hammer, LowPoly.material("#81909a"), Vector3(0.28, 0.13, 0.13), Vector3(0, 0.34, 0))

	# Arcanist crystal staff (fallback until Wep_Staff_Arcane.glb is provided)
	arcanist_staff = Node3D.new()
	arcanist_staff.name = "ArcanistStaff"
	arcanist_staff.rotation_degrees = Vector3(0.0, 0.0, 82.0)
	LowPoly.limb(arcanist_staff, LowPoly.material("#5e3f28"), Vector3(0, -0.55, 0), Vector3(0, 0.95, 0), 0.032, 0.036, 6)
	LowPoly.box(arcanist_staff, LowPoly.material("#c99d4b", 0.25), Vector3(0.11, 0.09, 0.11), Vector3(0, 0.95, 0))
	var crystal_mat := LowPoly.material("#6fd8cf", 0.15, 0.9)
	LowPoly.limb(arcanist_staff, crystal_mat, Vector3(0, 0.98, 0), Vector3(0, 1.24, 0), 0.085, 0.012, 5)
	LowPoly.limb(arcanist_staff, crystal_mat, Vector3(0, 0.98, 0), Vector3(0, 0.86, 0), 0.085, 0.02, 5)

	# Druid living wood staff (fallback until Wep_Staff_Druid.glb is provided)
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

	# Ranger recurve bow (fallback until Wep_Bow_01.glb is provided)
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
	if left_hand_root != null:
		left_hand_root.add_child(ranger_bow)
		ranger_bow.hide()


func _build_tree() -> void:
	if player == null:
		return
	if _base_glb_path == Assets.FALLBACK_BASE_GLB:
		if _shared_graph == null:
			_shared_graph = _build_graph(player)
		_resolved_clips = _shared_clips.duplicate()
		tree = AnimationTree.new()
		add_child(tree)
		tree.anim_player = tree.get_path_to(player)
		tree.tree_root = _shared_graph
	else:
		_resolved_clips.clear()
		var custom_graph := _build_graph(player, _resolved_clips)
		tree = AnimationTree.new()
		add_child(tree)
		tree.anim_player = tree.get_path_to(player)
		tree.tree_root = custom_graph
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.active = true
	playback = tree.get("parameters/playback")
	playback.start("locomotion")


func _build_graph(anim_player: AnimationPlayer, target_clips: Dictionary = _shared_clips) -> AnimationNodeStateMachine:
	var machine := AnimationNodeStateMachine.new()
	var names: Array[String] = ["locomotion"]
	var locomotion := AnimationNodeBlendSpace1D.new()
	locomotion.min_space = 0.0
	locomotion.max_space = 1.0
	locomotion.sync_mode = AnimationNodeBlendSpace1D.SYNC_MODE_CYCLIC_MUTABLE
	for key: String in CLIP_CANDIDATES:
		# Directional clips are optional: never fall back to an unrelated clip.
		if key in ["backward", "strafe_left", "strafe_right"] and not anim_player.has_animation(str(CLIP_CANDIDATES[key][0])):
			continue
		var clip := _pick_clip(anim_player, CLIP_CANDIDATES[key])
		if clip.is_empty():
			continue
		target_clips[key] = clip
		var animation := _animation_node(anim_player, key, clip)
		if key in GROUND_CLIPS:
			var point := {"idle": 0.0, "walk": WALK_BLEND_AT, "run": 1.0}
			locomotion.add_blend_point(animation, point[key], -1, key)
		else:
			machine.add_node(key, animation)
			names.append(key)
	machine.add_node("locomotion", locomotion)
	for i in COMBO.size():
		var clip := _pick_clip(anim_player, [COMBO[i], "1H_Melee_Attack_Slice_Horizontal", "Idle"])
		if not clip.is_empty():
			var state_name := "combo%d" % i
			target_clips[state_name] = clip
			machine.add_node(state_name, _animation_node(anim_player, state_name, clip))
			names.append(state_name)
	for a: String in names:
		for b: String in names:
			if a != b:
				var transition := AnimationNodeStateMachineTransition.new()
				transition.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
				transition.xfade_time = 0.13 if b == "locomotion" else 0.06 if b in ["land", "air", "jump"] else 0.075
				machine.add_transition(a, b, transition)
	return machine


func _pick_clip(anim_player: AnimationPlayer, candidates: Array) -> String:
	for candidate in candidates:
		var clip := str(candidate)
		if anim_player.has_animation(clip):
			return clip
	var all := anim_player.get_animation_list()
	return all[0] if not all.is_empty() else ""


func _animation_node(anim_player: AnimationPlayer, key: String, clip: String) -> AnimationNodeAnimation:
	var animation := anim_player.get_animation(clip)
	for track in range(animation.get_track_count() - 1, -1, -1):
		if animation.track_get_type(track) == Animation.TYPE_POSITION_3D and str(animation.track_get_path(track)).ends_with(":root"):
			animation.remove_track(track)
	if key in LOOPING:
		animation.loop_mode = Animation.LOOP_LINEAR
	var node := AnimationNodeAnimation.new()
	node.animation = clip
	return node


func _process(delta: float) -> void:
	if _head_lift != null:
		_head_lift.wanted = not fallen and not airborne and remaining <= 0.0 and _dodge_anim.is_empty()
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 4.0)
		for mat: ShaderMaterial in _slot_materials.values():
			mat.set_shader_parameter("flash_amount", _flash)
			mat.set_shader_parameter("flash_color", _flash_color)

	if playback == null or not is_visible_in_tree():
		return
	if _hold > 0.0:
		_hold -= delta
		return
	remaining = maxf(remaining - delta, 0.0)
	_update_dodge_motion(delta)
	var blend_target := clampf(ratio, 0.0, 1.0)
	_ground_blend = lerpf(_ground_blend, blend_target, 1.0 - exp(-delta * (18.0 if blend_target < _ground_blend else 14.0)))
	tree.set(GROUND_BLEND, _ground_blend)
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
	var bank := 0.0 if airborne or fallen or not _dodge_anim.is_empty() else turn_lean * clampf(_ground_blend, 0.0, 1.0) * 0.13
	model.rotation.z = lerpf(model.rotation.z, bank, 1.0 - exp(-delta * 12.0))
	var target_rot_x := 0.0
	var target_pos_y := 0.0
	var target_scale := _base_scale
	if not _dodge_anim.is_empty():
		_dodge_elapsed += delta
		var t := clampf(_dodge_elapsed / maxf(_dodge_len, 0.01), 0.0, 1.0)
		var arc := sin(t * PI)
		match _dodge_anim:
			"dodge_dash":
				target_rot_x = -0.34 * arc
				target_pos_y = 0.06 * arc
				target_scale = Vector3(_base_scale.x * (1.0 - 0.10 * arc), _base_scale.y * (1.0 - 0.08 * arc), _base_scale.z * (1.0 + 0.18 * arc))
			"dodge_roll":
				target_pos_y = 0.08 * arc
			"dodge_blink":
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


## Backpedal / strafe clip while the hero walks away from where it looks.
func _directional_clip() -> String:
	if _ground_blend < 0.12:
		return ""
	if move_forward < -0.45 and _resolved_clips.has("backward"):
		return "backward"
	if absf(move_side) > 0.8 and move_forward < 0.45:
		var side := "strafe_right" if move_side > 0.0 else "strafe_left"
		if _resolved_clips.has(side):
			return side
	return ""


func _locomotion() -> float:
	if airborne and _resolved_clips.has("air"):
		if playback.get_current_node() != &"air":
			playback.travel("air")
		return 1.0
	var directional := _directional_clip()
	if not directional.is_empty():
		if playback.get_current_node() != StringName(directional):
			playback.travel(directional)
		var clip_pace := (1.0 if directional == "backward" else 3.2) * _base_scale.z
		return clampf(ground_speed / maxf(clip_pace, 0.01), 0.55, 2.4)
	if playback.get_current_node() != &"locomotion":
		playback.travel("locomotion")
	if _ground_blend < 0.045:
		return 1.0
	var running_weight := inverse_lerp(WALK_BLEND_AT, 1.0, maxf(_ground_blend, WALK_BLEND_AT))
	var walk_speed := 1.12 if is_using_external_base() else walk_clip_speed
	var run_speed := 3.60 if is_using_external_base() else run_clip_speed
	var clip_speed := lerpf(walk_speed, run_speed, running_weight) * _base_scale.z
	var paced := clampf(ground_speed / maxf(clip_speed, 0.01), 0.46, 2.9)
	return lerpf(1.0, paced, smoothstep(0.045, 0.22, _ground_blend))


func apply_profile(profile: Dictionary) -> void:
	_profile = Catalog.normalize(profile)
	var race: String = _profile["race"]
	var body_type: String = _profile["body_type"]
	var desired_glb := Assets.resolve_base_glb(race, body_type)
	if desired_glb != _base_glb_path:
		_load_base_model(desired_glb)
	if model == null:
		return

	var class_id: String = _profile["class"]
	var morphs: Dictionary = _profile["morphs"]
	var race_scale := Vector3.ONE
	if not Assets.has_external_base(race, body_type):
		match race:
			"dwarf":
				race_scale = dwarf_proportions
			"elf":
				race_scale = elf_proportions
			"orc":
				race_scale = orc_proportions
		if body_type == "female":
			race_scale *= Vector3(0.93, 0.98, 0.93)

	# Morph proportions (also scale skeleton root cleanly even without body Blend Shapes)
	var h_scale := float(morphs.get("height_scale", 1.0))
	var muscular := float(morphs.get("body_muscular", 0.2))
	var heavy := float(morphs.get("body_heavy", 0.0))
	var shoulders := float(morphs.get("shoulders_wide", 0.0))
	var width_mult := 1.0 + heavy * 0.14 + muscular * 0.06 + shoulders * 0.12
	var depth_mult := 1.0 + heavy * 0.14 + muscular * 0.04
	var active_scale := 0.95 if is_using_external_base() else model_scale
	_base_scale = Vector3(race_scale.x * width_mult, race_scale.y * h_scale, race_scale.z * depth_mult) * active_scale
	model.scale = _base_scale

	# Colors
	var skin := Catalog.skin_color(_profile)
	var iris := Catalog.eye_color(_profile)
	var hair_col: Color = Catalog.HAIR_COLORS.get(_profile["hair_color"], Color("#48312a"))
	var cloth_primary: Color = Catalog.OUTFIT_COLORS.get(_profile["outfit"], Color("#3c7660"))
	var cloth_secondary := cloth_primary.darkened(0.36)
	var cloth_trim := Color("#dfd0b4").lerp(cloth_primary.lightened(0.35), 0.22)

	_set_slot_color("Mat_Skin", skin)
	_set_slot_color("Mat_EyeIris", iris)
	_set_slot_color("Mat_Hair", hair_col)
	_set_slot_color("Mat_Brow", hair_col.darkened(0.22))
	_set_slot_color("Mat_Mouth", skin.darkened(0.45))
	_set_slot_color("Mat_ClothPrimary", cloth_primary)
	_set_slot_color("Mat_ClothSecondary", cloth_secondary)
	_set_slot_color("Mat_ClothTrim", cloth_trim)
	_set_slot_color("Mat_Crimson", _party_color if class_id == "guardian" else cloth_primary.darkened(0.18))

	# Facial discrete parts (on modular fallback mesh or external parts)
	var ear_key := Catalog.resolved_ears(_profile)
	_select_exclusive(EAR_MESHES, ear_key)
	_select_exclusive(NOSE_MESHES, _profile["nose"])
	_select_exclusive(EYE_MESHES, _profile["eyes"])
	_select_exclusive(MOUTH_MESHES, _profile["mouth"])
	_select_exclusive(BEARD_MESHES, _profile["beard"])

	# Hair + external starter clothing & class gear
	_sync_profile_slots()
	_apply_morphs(morphs)
	_refresh_weapons()


## Decouples clothing/armor/weapons from class when desired (e.g. Peasant mode or inventory gear).
func set_class_gear_enabled(enabled: bool) -> void:
	_use_class_gear = enabled
	if model != null and not _profile.is_empty():
		_sync_profile_slots()
		_refresh_weapons()


## Dynamically equips or unequips modular pieces on any slot at runtime (supports external .glbs).
func set_equipment(equipment: Dictionary) -> void:
	for slot: String in equipment:
		_equip_slot(slot, str(equipment[slot]))
	_apply_body_masks()
	_refresh_hair_visibility()


func set_armor_tier(tier: int) -> void:
	_armor_tier = clampi(tier, 0, ARMOR_MESHES.size())
	if model == null:
		return
	var tier_ids := ["none", "leather", "iron", "runic"]
	_equip_slot("armor_chest", tier_ids[_armor_tier])
	_apply_body_masks()


func _sync_profile_slots() -> void:
	if _profile.is_empty():
		return
	var class_id: String = _profile["class"]
	_equip_slot("hair", str(_profile.get("hair", "short")))
	_equip_slot("beard", str(_profile.get("beard", "none")))
	_equip_slot("starter_shirt", str(_profile.get("starter_shirt", "peasant_tunic")))
	_equip_slot("starter_pants", str(_profile.get("starter_pants", "linen_trousers")))
	_equip_slot("starter_boots", str(_profile.get("starter_boots", "leather_boots")))
	# Eyes and brows come from the base head until external pieces exist.
	for face_slot: String in ["eyes", "eyebrows"]:
		var face_item := Assets.resolve_item(face_slot, str(_profile.get(face_slot, "standard")))
		if bool(face_item.get("external_available", false)):
			_equip_slot(face_slot, str(_profile.get(face_slot, "standard")))
			if face_slot == "eyes":
				for mesh_name: String in EYE_MESHES.values():
					_set_part_visible(mesh_name, false)
		else:
			_clear_slot_nodes(face_slot)

	if _use_class_gear:
		var head_for_class := "wizard_hat" if class_id == "arcanist" else "ranger_hood" if class_id == "ranger" else "druid_crown" if class_id == "druid" else "none"
		_equip_slot("armor_head", head_for_class)
		_equip_slot("cape", "hero_cape" if class_id == "guardian" else "none")
		# Keep fallback acolyte robe skirt visible for arcanist & druid unless overwritten
		_set_part_visible("Base_RobeSkirt", class_id in ["arcanist", "druid", "necromancer"] or _profile.get("starter_shirt") == "acolyte_robe")
	else:
		_equip_slot("armor_head", "none")
		_equip_slot("cape", "none")
		_set_part_visible("Base_RobeSkirt", _profile.get("starter_shirt") == "acolyte_robe")

	_apply_body_masks()
	_refresh_hair_visibility()


func _equip_slot(slot: String, item_id: String) -> void:
	_equipment_ids[slot] = item_id
	_clear_slot_nodes(slot)

	var item := Assets.resolve_item(slot, item_id)
	var fallback := str(item.get("fallback", ""))
	var slot_table: Dictionary = Assets.items(slot)
	# First toggle built-in fallback parts belonging to this slot
	for other_id: String in slot_table:
		var other_fb := str(slot_table[other_id].get("fallback", ""))
		if not other_fb.is_empty() and other_fb != fallback:
			_set_part_visible(other_fb, false)

	if item.get("external_available", false):
		var ext_scene := _get_packed_scene(str(item["glb"]))
		if ext_scene != null:
			_attach_external_item(slot, ext_scene.instantiate(), str(item.get("attach", "skinned")))
			return

	# Fallback to built-in modular_hero mesh (skip hair visibility here; handled centrally)
	if slot != "hair" and not fallback.is_empty():
		_set_part_visible(fallback, true)


func _attach_external_item(slot: String, instance: Node, attach_mode: String) -> void:
	var attached: Array = []
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(instance, meshes)

	if attach_mode == "skinned" and skeleton != null:
		for mi: MeshInstance3D in meshes:
			if mi.get_parent() != null:
				mi.get_parent().remove_child(mi)
			skeleton.add_child(mi)
			mi.skeleton = NodePath("..")
			_bind_palette_materials(mi)
			if not _all_meshes.has(mi):
				_all_meshes.append(mi)
			attached.append(mi)
		instance.queue_free()
	else:
		var target: Node3D = model
		match attach_mode:
			"socket_head":
				target = head_socket if head_socket != null else model
			"socket_hand_r":
				target = right_hand_root if right_hand_root != null else model
			"socket_hand_l":
				target = left_hand_root if left_hand_root != null else model
			"socket_back":
				target = back_socket if back_socket != null else model
		target.add_child(instance)
		for mi: MeshInstance3D in meshes:
			_bind_palette_materials(mi)
			if not _all_meshes.has(mi):
				_all_meshes.append(mi)
		attached.append(instance)

	_equipped_nodes[slot] = attached
	if not _profile.is_empty():
		_apply_morphs(_profile["morphs"])


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, out)


func _clear_slot_nodes(slot: String) -> void:
	if not _equipped_nodes.has(slot):
		return
	for node: Variant in _equipped_nodes[slot]:
		if node is Node and is_instance_valid(node):
			var removed_meshes: Array[MeshInstance3D] = []
			_collect_meshes(node as Node, removed_meshes)
			for mi in removed_meshes:
				_all_meshes.erase(mi)
			(node as Node).queue_free()
	_equipped_nodes.erase(slot)


func _clear_all_equipped_nodes() -> void:
	for slot: String in _equipped_nodes.keys():
		_clear_slot_nodes(slot)


func _apply_body_masks() -> void:
	_masked_regions.clear()
	_hides_hair_by_slot = false
	for slot: String in _equipment_ids:
		var item_id := str(_equipment_ids[slot])
		var item := Assets.resolve_item(slot, item_id)
		if item.is_empty():
			continue
		if bool(item.get("hides_hair", false)):
			_hides_hair_by_slot = true
		# Mask what is really worn: while the final GLB is missing, the
		# placeholder mesh only covers the regions of its own item.
		var mask: Array = item.get("mask", [])
		if not bool(item.get("external_available", false)):
			mask = Assets.fallback_mask(slot, str(item.get("fallback", "")))
		for region: String in mask:
			_masked_regions[region] = true
	for region: String in Assets.BODY_MASK_NODES:
		var node_name: String = Assets.BODY_MASK_NODES[region]
		var part := get_part(node_name)
		if part != null:
			part.visible = not _masked_regions.has(region)


func _refresh_hair_visibility() -> void:
	if _profile.is_empty():
		return
	var hair_key: String = _profile["hair"]
	var head_item := str(_equipment_ids.get("armor_head", "none"))
	var hooded := head_item == "ranger_hood"
	var hatted := head_item == "wizard_hat"
	var hide_all := _hides_hair_by_slot or hair_key == "bald"

	if _equipped_nodes.has("hair"):
		var show_ext := not hide_all
		for node: Variant in _equipped_nodes["hair"]:
			if node is Node3D and is_instance_valid(node):
				(node as Node3D).visible = show_ext
		for opt: String in HAIR_MESHES:
			_set_part_visible(HAIR_MESHES[opt], false)
		return

	for opt: String in HAIR_MESHES:
		var show := (not hide_all) and (opt == hair_key)
		if hooded and opt != "long":
			show = false
		if hatted and opt == "short":
			show = false
		_set_part_visible(HAIR_MESHES[opt], show)


## Applies slider values across all matching GLB Blend Shapes (including split pos/neg pairs).
func _apply_morphs(morphs: Dictionary) -> void:
	for mi: MeshInstance3D in _all_meshes:
		if not is_instance_valid(mi) or mi.mesh == null:
			continue
		for key: String in morphs:
			var val := float(morphs[key])
			var exact := mi.find_blend_shape_by_name(key)
			if exact >= 0:
				mi.set_blend_shape_value(exact, val)
				continue
			var pos := mi.find_blend_shape_by_name(key + "_pos")
			var neg := mi.find_blend_shape_by_name(key + "_neg")
			if pos >= 0:
				mi.set_blend_shape_value(pos, maxf(val, 0.0))
			if neg >= 0:
				mi.set_blend_shape_value(neg, maxf(-val, 0.0))


func set_blend_shape_override(shape_name: String, value: float) -> void:
	for mi: MeshInstance3D in _all_meshes:
		if not is_instance_valid(mi) or mi.mesh == null:
			continue
		var idx := mi.find_blend_shape_by_name(shape_name)
		if idx >= 0:
			mi.set_blend_shape_value(idx, value)


func get_available_blend_shapes() -> PackedStringArray:
	var seen := {}
	var out := PackedStringArray()
	for mi: MeshInstance3D in _all_meshes:
		if not is_instance_valid(mi) or mi.mesh == null:
			continue
		for i in mi.get_blend_shape_count():
			var sname := str(mi.mesh.get_blend_shape_name(i))
			if not seen.has(sname):
				seen[sname] = true
				out.append(sname)
	return out


func get_masked_regions() -> PackedStringArray:
	var out := PackedStringArray()
	for region: String in _masked_regions:
		out.append(region)
	return out


func is_using_external_base() -> bool:
	return _base_glb_path != Assets.FALLBACK_BASE_GLB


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
	remaining = maxf(duration, 0.12)
	if kind in ["dodge_dash", "dodge_roll", "dodge_blink"]:
		_dodge_anim = kind
		_dodge_elapsed = 0.0
		_dodge_len = remaining
	else:
		_dodge_anim = ""
	_set_tools(kind)
	if playback.get_current_node() == StringName(state):
		playback.start(state, true)
	else:
		playback.travel(state)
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
	if not _use_class_gear:
		_set_part_visible("1H_Sword", false)
		_set_part_visible("Badge_Shield", false)
		if arcanist_staff != null:
			arcanist_staff.visible = false
		if druid_staff != null:
			druid_staff.visible = false
		if ranger_bow != null:
			ranger_bow.visible = false
		return

	var class_id: String = _profile.get("class", "guardian")
	_set_part_visible("1H_Sword", not working and class_id == "guardian")
	_set_part_visible("Badge_Shield", not working and class_id == "guardian")
	if arcanist_staff != null:
		arcanist_staff.visible = not working and class_id in ["arcanist", "necromancer"]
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

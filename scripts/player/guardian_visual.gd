extends Node3D
## Experimental KayKit 1.0 Guardian (rigged). Purely visual: movement, damage and
## networking stay in PlayerController; every peer plays these clips locally.
## Toggle: Project Settings > ecos_do_ermo/visual/guardian_pilot, `-- --guardian-pilot`, or F6.

const MODEL = preload("res://assets/third_party/kaykit/guardian/Knight.glb")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const COMBO := ["1H_Melee_Attack_Slice_Horizontal", "1H_Melee_Attack_Slice_Diagonal", "1H_Melee_Attack_Chop"]
const CLIPS := {
	"idle": "Idle", "walk": "Walking_A", "run": "Running_A",
	"attack": "1H_Melee_Attack_Slice_Horizontal", "charged": "1H_Melee_Attack_Chop",
	"block": "Blocking", "hit": "Hit_A", "special": "Cheer", "cheer": "Cheer",
	"dodge_dash": "Dodge_Forward", "dodge_roll": "Dodge_Forward",
	"chop": "1H_Melee_Attack_Chop", "mine": "1H_Melee_Attack_Chop",
	"build": "Interact", "revive": "Interact", "death": "Death_A_Pose",
	"jump": "Jump_Full_Short", "land": "Jump_Land",
}
const LOOPING := ["idle", "walk", "run", "block"]

@export var model_scale := 0.85
## Ground speed (m/s at scale 1) that each clip's planted foot moves at.
## Locomotion playback is scaled so feet do not slide at the controller's speed.
@export var walk_clip_speed := 0.67
@export var run_clip_speed := 2.3
@export_range(0.0, 0.6, 0.01) var run_threshold := 0.3

var player: AnimationPlayer
var tree: AnimationTree
var playback: AnimationNodeStateMachinePlayback
var ratio := 0.0
## Horizontal speed in m/s, fed by CharacterAvatar.
var ground_speed := 0.0
var remaining := 0.0
var fallen := false
var model: Node3D
var action_speed := 1.0
var tool_root: BoneAttachment3D
var axe: Node3D
var pickaxe: Node3D
var hammer: Node3D
var _hold := 0.0
var _sword: Node3D
var _shield: Node3D


func _ready() -> void:
	model = MODEL.instantiate()
	model.name = "Model"
	add_child(model)
	model.scale = Vector3.ONE * model_scale
	# KayKit faces +Z, the controller faces -Z.
	model.rotation.y = PI
	player = model.find_child("AnimationPlayer", true, false)
	_sword = model.find_child("1H_Sword", true, false)
	_shield = model.find_child("Badge_Shield", true, false)
	for item in ["1H_Sword_Offhand", "2H_Sword", "Rectangle_Shield", "Round_Shield", "Spike_Shield"]:
		var part := model.find_child(item, true, false) as Node3D
		if part != null:
			part.hide()
	_build_tools()
	_build_tree()


func _build_tools() -> void:
	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null:
		return
	tool_root = BoneAttachment3D.new()
	skeleton.add_child(tool_root)
	tool_root.bone_name = "handslot.r"
	axe = preload("res://assets/third_party/kenney/survival-kit/tool-axe.glb").instantiate()
	pickaxe = preload("res://assets/third_party/kenney/survival-kit/tool-pickaxe.glb").instantiate()
	hammer = Node3D.new()
	LowPoly.box(hammer, LowPoly.material("#62442e"), Vector3(0.06, 0.5, 0.06), Vector3(0, 0.1, 0))
	LowPoly.box(hammer, LowPoly.material("#81909a"), Vector3(0.28, 0.13, 0.13), Vector3(0, 0.34, 0))
	for tool in [axe, pickaxe, hammer]:
		tool_root.add_child(tool)
		tool.hide()


func _build_tree() -> void:
	var machine := AnimationNodeStateMachine.new()
	var names: Array[String] = []
	for key: String in CLIPS:
		_add_state(machine, key, CLIPS[key])
		names.append(key)
	for i in 3:
		_add_state(machine, "combo%d" % i, COMBO[i])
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
	playback.start("idle")


func _add_state(machine: AnimationNodeStateMachine, key: String, clip: String) -> void:
	assert(player.has_animation(clip), "Missing KayKit clip: " + clip)
	var animation := player.get_animation(clip)
	# Root translation is stripped only from the rig root, never from limbs.
	for track in range(animation.get_track_count() - 1, -1, -1):
		if animation.track_get_type(track) == Animation.TYPE_POSITION_3D and str(animation.track_get_path(track)).ends_with(":root"):
			animation.remove_track(track)
	if key in LOOPING:
		animation.loop_mode = Animation.LOOP_LINEAR
	var node := AnimationNodeAnimation.new()
	node.animation = clip
	machine.add_node(key, node)


func _process(delta: float) -> void:
	if playback == null:
		return
	if _hold > 0.0:
		# Hit-stop: only this model pauses; game time and the network never do.
		_hold -= delta
		return
	remaining = maxf(remaining - delta, 0.0)
	var speed := action_speed
	if fallen:
		playback.travel("death")
		speed = 1.0
	elif remaining <= 0.0:
		_set_tools("")
		speed = _locomotion()
	tree.advance(delta * speed)


## Picks idle / walk / run and returns the playback rate that keeps feet planted.
func _locomotion() -> float:
	if ratio < 0.04:
		playback.travel("idle")
		return 1.0
	var running := ratio >= run_threshold
	playback.travel("run" if running else "walk")
	var clip_speed := (run_clip_speed if running else walk_clip_speed) * model_scale
	return clampf(ground_speed / maxf(clip_speed, 0.01), 0.4, 3.0)


func _set_tools(kind: String) -> void:
	if tool_root == null:
		return
	axe.visible = kind == "chop"
	pickaxe.visible = kind == "mine"
	hammer.visible = kind == "build"
	var working := kind in ["chop", "mine", "build", "revive"]
	if _sword != null:
		_sword.visible = not working
	if _shield != null:
		_shield.visible = not working


## Freezes the pose for a few frames on impact (visual only).
func hit_stop(seconds: float) -> void:
	_hold = maxf(_hold, seconds)


func action(kind: String, step: int, duration: float) -> void:
	if not CLIPS.has(kind):
		return
	var state: String = "combo%d" % (step % 3) if kind == "attack" else kind
	var clip: String = COMBO[step % 3] if kind == "attack" else CLIPS[kind]
	remaining = maxf(duration, 0.2)
	_set_tools(kind)
	playback.start(state, true)
	tree.set_meta("last_action", kind)
	# Fit authored clips to the existing action windows, without changing network time.
	action_speed = player.get_animation(clip).length / remaining

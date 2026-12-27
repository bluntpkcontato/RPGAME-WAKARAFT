extends Node3D
## Corpo de um bichinho (assets/creatures/<id>.glb), usado como pet, montaria e selvagem.
## Quem cria informa a velocidade no chão; aqui só se escolhe o clipe e o ritmo do passo.

const MobVisual = preload("res://scripts/enemies/mob_model_visual.gd")
const AnimeInk = preload("res://scripts/combat/anime_ink.gd")
const Poof = preload("res://scripts/combat/poof.gd")
const ROOT := "res://assets/creatures/"
## m/s que o passo de cada clipe cobre sem o pé escorregar (tools/blender/creature_rig.py).
const WALK := {"umbralisk": 2.12, "vulpixor": 2.02, "aeralon": 1.39, "terragorn": 0.95, "aquorim": 0.83, "lumira": 1.83, "floragon": 2.01, "voltzir": 1.96}
const RUN := {"umbralisk": 7.07, "vulpixor": 6.52, "aeralon": 7.5, "terragorn": 5.48, "aquorim": 3.70, "lumira": 6.19, "floragon": 6.80, "voltzir": 7.14}
## Quanto o sol do jogo clareia a pintura de cada um.
const GAIN := {"umbralisk": Color(0.50, 0.44, 0.52)}
const COMMON_GAIN := Color(0.80, 0.76, 0.76)

var id := ""
var size := 1.0
var ground_speed := 0.0
var mode := ""      # "air" voando, "water" nadando
var airborne := false
var galloping := false
var wing_flapping := false
var _flap := 0.0
var skeleton: Skeleton3D
var _anim: AnimationPlayer


func setup(creature: String, scale_by: float) -> void:
	id = creature
	size = scale_by
	var model := (load(ROOT + id + ".glb") as PackedScene).instantiate() as Node3D
	model.rotation.y = PI      # o GLB olha para +Z; no jogo a frente é -Z
	model.scale = Vector3.ONE * size
	add_child(model)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var paint := mesh.mesh.surface_get_material(0) as BaseMaterial3D
		mesh.material_override = MobVisual._textured(paint.albedo_texture, Color.WHITE, GAIN.get(id, COMMON_GAIN))
		mesh.material_overlay = AnimeInk.line(AnimeInk.MOB, 3.0 if size < 0.6 else 4.0)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	_anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	for clip: String in _anim.get_animation_list():
		_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_anim.play("idle")
	_anim.seek(randf() * 4.0, true)


func _ready() -> void:
	AnimeInk.ensure_inner_lines(self)


func _process(delta: float) -> void:
	if _anim == null:
		return
	var walk := float(WALK[id]) * size
	var run := float(RUN[id]) * size
	var clip := "idle"
	var rate := 1.0
	var blend := 0.18
	wing_flapping = false
	if mode == "air":
		# bate as asas, plana um pouco, bate de novo; parado, paira
		_flap = fmod(_flap + delta * (1.25 if galloping else 1.0), 4.6)
		clip = "hover" if ground_speed < 1.5 else ("run" if _flap < 2.4 else "glide")
		wing_flapping = clip != "glide"
		rate = (1.32 if galloping else 1.1) if clip == "run" else 1.0
		blend = 0.32
	elif mode == "water":
		clip = "swim"
		rate = clampf(0.5 + ground_speed / 7.0, 0.5, 1.95)
	elif airborne:
		# no salto: mantém a passada estendida mais lenta em vez de pedalar freneticamente no ar
		clip = "run" if ground_speed > 0.6 else "idle"
		rate = 0.55 if clip == "run" else 0.85
		blend = 0.14
	elif ground_speed > 0.25:
		var running := galloping or ground_speed > walk * (1.45 if _anim.assigned_animation == "run" else 1.75)
		clip = "run" if running else "walk"
		rate = clampf(ground_speed / (run if running else walk), 0.6, 2.25 if galloping else 2.1)
		blend = 0.12 if galloping else 0.18
	if _anim.assigned_animation != clip:
		_anim.play(clip, blend)
	_anim.speed_scale = rate


## Ponto preso a um osso, no espaço global. `at` é medido no bicho em repouso (metros, frente +Z).
func bone_point(bone: String, at: Vector3) -> Vector3:
	var i := skeleton.find_bone(bone)
	var held := skeleton.get_bone_global_pose(i) * (skeleton.get_bone_global_rest(i).affine_inverse() * at)
	return skeleton.global_transform * held


## A fumaça da troca: névoa que encobre o corpo.
static func smoke(parent: Node, at: Vector3, color: Color, big := true) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	Poof.puff(parent, at, color, 2.3 if big else 1.0)

extends Node3D
## Pegadas douradas da missão da primeira montaria. Só a do passo atual aparece;
## examinar aponta o caminho da próxima.

const GOLD := Color(1.0, 0.78, 0.28)
const FarQuests = preload("res://scripts/game/far_quests.gd")
const LIFT := 0.13      # acima da grama rala, como as outras marcas de chão

var step := 0
var way := Vector3.FORWARD      # para onde as pegadas vão
var _pets: Node
var _mark: Label3D
var _clock := 0.0


func setup(pets: Node, index: int, at: Vector3, toward: Vector3) -> void:
	_pets = pets
	step = index
	position = WorldTerrain.snap(at)
	way = ((toward - at) * Vector3(1, 0, 1)).normalized()


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = GOLD
	var pad := CylinderMesh.new()
	pad.top_radius = 0.13
	pad.bottom_radius = 0.13
	pad.height = 0.012
	pad.radial_segments = 14
	pad.material = ink
	var side := way.cross(Vector3.UP)
	for i in 6:
		var foot := way * (i * 0.62 - 1.5) + side * (0.22 if i % 2 == 0 else -0.22)
		_dab(pad, foot, Vector3(1.0, 1.0, 1.15))
		for toe: float in [-0.13, 0.0, 0.13]:
			_dab(pad, foot + way * (0.22 - absf(toe) * 0.35) + side * toe, Vector3(0.42, 1.0, 0.5))
	var glow := OmniLight3D.new()
	glow.light_color = GOLD
	glow.light_energy = 1.1
	glow.omni_range = 4.0
	glow.position.y = 0.9
	add_child(glow)
	_mark = Label3D.new()
	_mark.text = "?"
	_mark.font_size = 72
	_mark.outline_size = 16
	_mark.modulate = Color("#ffd96a")
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.no_depth_test = true
	add_child(_mark)
	add_to_group("interactable")
	visible = false


func _dab(mesh: Mesh, at: Vector3, size: Vector3) -> void:
	var dot := MeshInstance3D.new()
	dot.mesh = mesh
	dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dot)
	var spot := position + at
	dot.position = Vector3(at.x, WorldTerrain.height_at(spot.x, spot.z) + LIFT - position.y, at.z)
	dot.rotation.y = atan2(-way.x, -way.z)
	dot.scale = size


func _process(delta: float) -> void:
	_clock += delta
	_mark.position.y = 1.5 + sin(_clock * 3.0) * 0.08
	visible = int(_pets.call("quest_step")) == step
	_mark.visible = visible and FarQuests.close_by(self)


func distance_to(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


func interaction_radius() -> float:
	return 2.6


func interaction_info(_player: Node) -> Dictionary:
	if not visible:
		return {}
	return {"kind": "waystone", "priority": 4, "hold": 0.8, "text": "Examinar as pegadas / Inspect the tracks", "ok": true}


@rpc("any_peer", "call_local", "reliable")
func request_use() -> void:
	if not multiplayer.is_server():
		return
	var peer := maxi(multiplayer.get_remote_sender_id(), 1)
	for player: Node3D in get_tree().get_nodes_in_group("players"):
		if int(player.call("peer_id")) == peer and distance_to(player.global_position) < interaction_radius() + 1.0:
			_pets.call("found_track", step)
			return

extends RefCounted
## Efeitos do mago de fogo (regras em scripts/game/class_powers.gd). Mesmas camadas do
## power_fx.gd, com labaredas 3D low poly (flame_bed.gd) e explosões do GameVfx.
## Laranja e dourado: vermelho e roxo são só dos inimigos.

const P = preload("res://scripts/combat/power_fx.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const EffekseerVfx = preload("res://scripts/combat/effekseer_vfx.gd")
const FlameBed = preload("res://scripts/combat/flame_bed.gd")
const PowerModels = preload("res://scripts/combat/power_models.gd")
const MAGMA := preload("res://shaders/magma_rock.gdshader")

const FIRE := Color(1.0, 0.52, 0.12)
const GLOW := Color(1.0, 0.72, 0.28)
const ASH := Color("#a08a70")
const STONE := Color("#7d6a58")

const KINDS := ["cast_meteor", "meteor", "cast_breath", "breath", "breath_end", "cast_mantle", "mantle", "cast_flamering", "flamering",
		"cast_firewall", "firewall", "combustion", "ember_blast", "burning_ground"]


static func handles(what: String) -> bool:
	return what in KINDS


static func play(host: Node, what: String, data: Dictionary) -> void:
	if host == null or not host.is_inside_tree():
		return
	var at: Vector3 = data.get("at", Vector3.ZERO)
	var sm := host.get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("power", what, at)
	match what:
		"cast_meteor":
			var power: Dictionary = data["power"]
			_cast(host, at)
			_meteor(host, data["spot"], float(power["delay"]), float(power["radius"]))
		"meteor":
			_ground_flames(host, at, float(data["radius"]) * 0.85, float(data["seconds"]))
		"cast_breath":
			_cast(host, at)
			OrganicFx.converge(host, at + (data["aim"] as Vector3) * 0.75 + Vector3(0, 1.2, 0), FIRE, 26, 1.3, 0.26)
		"breath":
			_breath(host, data)
		"cast_mantle":
			_cast(host, at)
			OrganicFx.converge(host, at + Vector3(0, 0.8, 0), FIRE, 30, 1.8, 0.32)
		"mantle":
			_mantle(host, data)
		"cast_flamering":
			P._mark(host, at, 1.2, P.Mark.RUNE, FIRE, 0.3, 0.15, 0.2, 4.0)
			OrganicFx.converge(host, at + Vector3(0, 0.8, 0), FIRE, 40, 2.4, float((data["power"] as Dictionary)["delay"]))
		"flamering":
			PowerModels.magma_fang_ring(host, at, float(data["radius"]) * 0.82, 9, 0.95, 1.05)
			FlameBed.ring(host, at, float(data["radius"]), 0.75, 1.5, 0.5)
			FlameBed.ring(host, at, float(data["radius"]) * 0.8, 0.65, 1.0, 0.4)
			P._burst(host, at, "fire_blink", 1.5)
			OrganicFx.shockwave(host, at, float(data["radius"]), GLOW, {"time": 0.45, "thickness": 0.14, "scorch": 0.3})
			P._mark(host, at, float(data["radius"]), P.Mark.PATCH, Color(FIRE, 0.7), 0.25, 0.4, 0.6)
			P._shake(host, 0.45)
		"cast_firewall":
			_cast(host, at)
			OrganicFx.beam(host, at + Vector3(0, 0.25, 0), data["aim"], maxf(at.distance_to(data["spot"]), 1.0), Color.WHITE, FIRE, 0.16)
		"firewall":
			_wall(host, data["a"], data["b"], float(data["seconds"]))
		"combustion":
			var radius := float(data["radius"])
			PowerModels.magma_fang_ring(host, at, radius * 0.74, 7, 0.85, 0.95)
			P._burst(host, at, "fire_burst", radius / 2.6)
			FlameBed.ring(host, at, radius, 0.6, 1.4, 0.6)
			OrganicFx.shockwave(host, at, radius, GLOW, {"time": 0.4, "thickness": 0.14, "scorch": 0.2})
			P._mark(host, at, radius * 0.9, P.Mark.CRACK, FIRE, 0.1, 0.9, 0.7, 0.0)
			P._light(host, at + Vector3(0, 1.2, 0), FIRE, 4.5, radius + 3.5, 0.5)
		"ember_blast":
			var radius := float(data["radius"])
			P._burst(host, at, "fire_burst", radius / 2.8)
			OrganicFx.shockwave(host, at, radius, GLOW, {"time": 0.35, "thickness": 0.12, "scorch": 0.2})
			P._light(host, at + Vector3(0, 1.0, 0), FIRE, 3.5, radius + 2.5, 0.4)
			P._shake(host, 0.3)
		"burning_ground":
			_ground_flames(host, at, float(data["radius"]) * 0.9, float(data["seconds"]))


# --- Fogo que fica -----------------------------------------------------------------

static func _wall(host: Node, a: Vector3, b: Vector3, seconds: float) -> void:
	FlameBed.line(host, a, b, seconds, 2.1)
	PowerModels.magma_fang_line(host, a, b, 7, seconds)
	var steps := 5
	for i in steps:
		var spot := WorldTerrain.snap(a.lerp(b, (i + 0.5) / steps))
		P._mark(host, spot, 1.05, P.Mark.PATCH, Color(FIRE, 0.7), 0.2, seconds - 0.4, 0.6)
		OrganicFx.sparks(host, spot + Vector3(0, 0.3, 0), Vector3.UP, GLOW, 8, 7.0, 0.35)
		for pulse in int(seconds / 0.6):
			P._after(host, 0.6 * pulse + 0.1 * i, func() -> void:
				OrganicFx.embers(host, spot, GLOW, 5, 2.6, 0.6))
	_hold_light(host, a.lerp(b, 0.5) + Vector3(0, 1.4, 0), 3.0, 6.5, seconds)
	P._shake(host, 0.3)


## Fogo baixo e espalhado numa área, com o chão chamuscado.
static func _ground_flames(host: Node, at: Vector3, radius: float, seconds: float) -> void:
	P._mark(host, at, radius * 1.05, P.Mark.PATCH, Color(FIRE, 0.8), 0.2, seconds - 0.3, 0.6)
	FlameBed.area(host, at, radius, seconds, 1.15)
	for pulse in int(seconds / 0.5):
		P._after(host, 0.5 * pulse, func() -> void: OrganicFx.embers(host, at, GLOW, 8, 2.0, radius * 0.7))
	_hold_light(host, at + Vector3(0, 0.9, 0), 2.0, radius + 2.5, seconds)


static func _hold_light(parent: Node, at: Vector3, energy: float, reach: float, seconds: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = FIRE
	light.light_energy = energy
	light.omni_range = reach
	parent.add_child(light)
	light.global_position = at
	var tween := light.create_tween()
	for i in int(seconds / 0.12):
		tween.tween_property(light, "light_energy", energy * randf_range(0.7, 1.1), 0.12)
	tween.tween_property(light, "light_energy", 0.0, 0.4)
	tween.tween_callback(light.queue_free)


# --- Golpes -----------------------------------------------------------------------

static func _cast(host: Node, at: Vector3) -> void:
	P._mark(host, at, 1.15, P.Mark.RUNE, FIRE, 0.3, 0.35, 0.3, 2.2)
	EffekseerVfx.spinning_ring_cc0(host, "circle_05", at, Color(FIRE, 0.85), 1.2, 0.7, 2.8, null, 0.16)
	OrganicFx.embers(host, at + Vector3(0, 0.1, 0), GLOW, 14, 2.2, 0.7)


static func _meteor(host: Node, spot: Vector3, delay: float, radius: float) -> void:
	P._mark(host, spot, radius, P.Mark.TARGET, FIRE, 0.3, delay - 0.35, 0.15, 1.8)
	var holder := Node3D.new()
	host.add_child(holder)
	holder.global_position = spot + Vector3(-3.6, 10.0, -3.0)
	holder.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var core: Node3D = PowerModels.attach_fire_meteor(holder, 1.38)
	if core == null:
		var rock := ShaderMaterial.new()
		rock.shader = MAGMA
		core = P._mesh(holder, P.ROCK, rock)
		core.scale = Vector3.ONE * 1.7
		for i in 6:
			var piece := P._mesh(core, P.ROCK, rock)
			piece.position = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * 0.34
			piece.rotation = Vector3(randf(), randf(), randf()) * TAU
			piece.scale = Vector3.ONE * randf_range(0.35, 0.6)
	OrganicFx.trail(host, holder, "fire_orb")
	P._shed(host, holder, Color(0, 0, 0, 0), 1.0)
	var fall := holder.create_tween().set_parallel()
	fall.tween_property(holder, "global_position", spot + Vector3(0, 0.4, 0), delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	fall.tween_property(core, "rotation", Vector3(5.0, 3.0, 2.0), delay)
	fall.chain().tween_callback(func() -> void:
		holder.queue_free()
		P._burst(host, spot, "fire_burst", radius / 2.4)
		PowerModels.crater_burst(host, spot, radius * 0.85, STONE, FIRE, 1.3)
		PowerModels.magma_fang_ring(host, spot, radius * 0.72, 6, 1.25, 0.95)
		FlameBed.ring(host, spot, radius, 0.55, 1.1, 0.5)
		OrganicFx.slam(host, spot, radius, GLOW, STONE, ASH, 1.5)
		P._mark(host, spot, radius * 0.95, P.Mark.CRACK, FIRE, 0.1, 1.8, 0.8, 0.0)
		OrganicFx.shards(host, spot + Vector3(0, 0.4, 0), Vector3.UP, STONE, 16, 6.0, 1.2)
		P._light(host, spot + Vector3(0, 1.2, 0), FIRE, 5.0, radius + 4.0, 0.5)
		P._shake(host, 0.75))


## Um sopro do cone (o servidor manda um por golpe, com a posição da hora).
static func _breath(host: Node, data: Dictionary) -> void:
	var aim: Vector3 = data["aim"]
	var from := (data["at"] as Vector3) + aim * 0.7 + Vector3(0, 1.15, 0)
	var reach := float(data["reach"])
	FlameBed.jet(host, from, aim, reach, deg_to_rad(float(data["arc"])), 0.26, 46, clampf(reach * 0.19, 0.7, 1.3))
	OrganicFx.sparks(host, from, aim, GLOW, 10, 11.0, 0.35, -2.0)
	P._mark(host, (data["at"] as Vector3) + aim * reach * randf_range(0.4, 0.8), 1.1, P.Mark.PATCH, Color(FIRE, 0.6), 0.1, 0.3, 0.5)
	P._light(host, from + aim * reach * 0.4, FIRE, 3.0, reach, 0.3)
	P._shake(host, 0.08)


## Coroa de chamas que anda com o herói.
static func _mantle(host: Node, data: Dictionary) -> void:
	var player := host.get_node_or_null(data["player"]) as Node3D
	if player == null:
		return
	var seconds := float(data["seconds"])
	var radius := float(data["radius"])
	var crown: Node3D = FlameBed.ring(player, player.global_position, radius * 0.5, seconds, 1.15)
	if crown != null:      # anda junto com o corpo, que é interpolado
		crown.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	PowerModels.magma_mantle_orbit(player, radius, seconds)
	P._mark(player, player.global_position, radius * 0.75, P.Mark.PATCH, Color(FIRE, 0.45), 0.3, seconds - 0.7, 0.5)
	for i in int(seconds / 0.35):
		P._later_on(player, 0.35 * i, func() -> void:
			OrganicFx.embers(host, player.global_position + Vector3(0, 0.2, 0), GLOW, 5, 2.0, radius * 0.5))
	P._light(player, player.global_position + Vector3(0, 1.1, 0), FIRE, 2.4, radius + 2.0, seconds)

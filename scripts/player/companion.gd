extends Node
## Bichinho de um herói: anda pequeno atrás dele e, quando o herói monta, vira a montaria.
## Só visual, em cada máquina: quem tem o quê vem do anfitrião (pets.gd) e quem está montado,
## do próprio herói (PlayerController.mount, replicado).

const Pets = preload("res://scripts/game/pets.gd")
const CreatureVisual = preload("res://scripts/player/creature_visual.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const TRAIL_STEP := 0.35     # distância entre as migalhas
const HEEL := 1.7            # o quanto ele fica atrás
const LABEL_RISE := 0.95
const DIP_STIFF := 185.0
const DIP_DAMP := 18.0
const REAR_STIFF := 130.0
const REAR_DAMP := 14.5

var player: CharacterBody3D
var follower: Node3D
var steed: Node3D
var _trail: Array[Vector3] = []
var _pace := 0.0
var _splash := 0.0
var _label_y := 0.0
var _bar_y := 0.0
var _prev_yaw := 0.0
var _smooth_vel := Vector3.ZERO
var _pitch := 0.0
var _roll := 0.0
var _dip := 0.0
var _dip_vel := 0.0
var _rear := 0.0
var _rear_vel := 0.0
var _float_phase := 0.0
var _step_dist := 0.0
var _wing_timer := 0.0
var _gallop_fx_timer := 0.0
var _gallop_left := 0.0
var _swim_snd_timer := 0.0


func _ready() -> void:
	player = get_parent()
	_label_y = (player.get("name_label") as Node3D).position.y
	var bar := player.get_node_or_null("HealthBar") as Node3D
	_bar_y = bar.position.y if bar != null else 0.0


## Chamado pelo herói quando `mount` muda.
func ride(id: String) -> void:
	var avatar: Node3D = player.get("avatar")
	var riding := Pets.LIST.has(id)
	if steed != null:
		CreatureVisual.smoke(player.get_parent(), player.global_position, Pets.LIST[steed.get("id")]["smoke"])
		steed.queue_free()
		steed = null
	_drop_follower(false)
	avatar.call("set_riding", riding)
	avatar.position = Vector3.ZERO
	avatar.rotation = Vector3.ZERO
	_reset_steed_motion()
	if riding:
		steed = CreatureVisual.new()
		steed.name = "Steed"
		steed.call("setup", id, 1.0)
		(player.get("visual_root") as Node3D).add_child(steed)
		CreatureVisual.smoke(player.get_parent(), player.global_position, Pets.LIST[id]["smoke"])
		_seat(avatar)
	var rise := LABEL_RISE if riding else 0.0
	(player.get("name_label") as Node3D).position.y = _label_y + rise
	var bar := player.get_node_or_null("HealthBar") as Node3D
	if bar != null:
		bar.position.y = _bar_y + rise


func _reset_steed_motion() -> void:
	var visual_root := player.get("visual_root") as Node3D
	_prev_yaw = visual_root.rotation.y if visual_root != null else 0.0
	_smooth_vel = Vector3(player.velocity.x, 0.0, player.velocity.z) if player != null else Vector3.ZERO
	_pitch = 0.0
	_roll = 0.0
	_dip = 0.0
	_dip_vel = 0.0
	_rear = 0.0
	_rear_vel = 0.0
	_float_phase = 0.0
	_step_dist = 0.0
	_wing_timer = 0.0
	_gallop_fx_timer = 0.0
	_gallop_left = 0.0
	_swim_snd_timer = 0.0


## Eventos replicados da montaria: arrancada de galope, salto, pouso e decolagem.
func on_mount_event(kind: String, value := 0) -> void:
	if steed == null or not player.is_inside_tree():
		return
	var id := str(steed.get("id"))
	var data: Dictionary = Pets.LIST.get(id, {})
	var motion := Pets.motion(id)
	var weight := float(motion["weight"])
	var smoke_color: Color = data.get("smoke", Color("c9b48f"))
	var parent := player.get_parent()
	var sm := get_node_or_null("/root/SoundManager")
	var visual_root := player.get("visual_root") as Node3D
	var back := visual_root.global_basis.z if visual_root != null else Vector3.BACK
	match kind:
		"mount_gallop":
			_gallop_left = Pets.GALLOP_TIME
			_rear_vel += deg_to_rad(68.0)
			_dip_vel += 0.9 * weight
			if bool(player.get("flying")):
				if sm != null:
					sm.call("play_3d", "wing", player.global_position, 24.0, 1.5)
					sm.call("play_3d", "gale", player.global_position, 22.0, -4.0)
				if OrganicFx.enabled:
					var ribbon: Node = OrganicFx.trail(parent, player, "gale", Vector3(0, 0.7, 0))
					if ribbon != null:
						ribbon.set("max_time", 0.9)
			else:
				if sm != null:
					sm.call("play_3d", "dash", player.global_position, 22.0, -2.0)
					sm.call("step", player.global_position, 1.85 * weight, 2.0)
				PixelFx.emit(parent, player.global_position + Vector3(0, 0.12, 0), "dodge")
				if OrganicFx.enabled:
					OrganicFx.dust(parent, player.global_position + back * 0.6 + Vector3(0, 0.12, 0), int(4 + 3 * weight), 0.7, Color("c9b48f"), 2.0, 0.85)
					_emit_mount_accent(parent, player.global_position + back * 0.4 + Vector3(0, 0.55, 0), back, smoke_color, str(motion["fx"]), 6)
					var ribbon: Node = OrganicFx.trail(parent, player, "dash", Vector3(0, 0.08, 0))
					if ribbon != null:
						ribbon.set("max_time", 0.65)
		"mount_jump":
			_rear_vel += deg_to_rad(80.0)
			if sm != null:
				sm.call("play_3d", "jump", player.global_position, 18.0, -1.0)
				sm.call("step", player.global_position, 1.65 * weight, 1.0)
			PixelFx.emit(parent, player.global_position + Vector3(0, 0.08, 0), "jump_dust")
		"mount_land":
			var impact := clampf(float(value) / 100.0, 0.25, 1.4)
			_dip_vel += (2.4 + 2.2 * impact) * clampf(weight, 0.8, 1.5)
			_rear_vel -= deg_to_rad(36.0 * impact)
			if sm != null:
				sm.call("play_3d", "land", player.global_position, 20.0, 1.0 if weight > 1.2 else -1.0)
				sm.call("step", player.global_position, 1.9 * weight, 2.0)
			PixelFx.emit(parent, player.global_position + Vector3(0, 0.08, 0), "land_dust")
			if OrganicFx.enabled and weight > 1.2:
				OrganicFx.dust(parent, player.global_position + Vector3(0, 0.1, 0), 5, 0.9, Color("c9b48f"), 2.4, 1.05)
			if player.is_multiplayer_authority() and (weight > 1.15 or impact > 0.7):
				get_tree().call_group("game_camera", "shake", clampf(0.09 * weight * impact, 0.05, 0.22))
		"mount_takeoff":
			_rear_vel += deg_to_rad(95.0)
			if sm != null:
				sm.call("play_3d", "wing", player.global_position, 24.0, 1.5)
			PixelFx.emit(parent, player.global_position + Vector3(0, 0.1, 0), "jump_dust")
			if OrganicFx.enabled:
				OrganicFx.dust(parent, player.global_position + Vector3(0, 0.15, 0), 6, 1.0, smoke_color.lerp(Color("d8d4cc"), 0.55), 2.4, 0.9)


func _process(delta: float) -> void:
	if steed != null:
		_update_steed(delta)
		return
	var director := get_tree().get_first_node_in_group("director")
	var pets: Node = director.get("pets") if director != null else null
	var id := str(pets.call("active", player.call("peer_id"))) if pets != null else ""
	if id.is_empty() or (bool(player.get("swimming")) and Pets.can(id, "swim") <= 0.0 and Pets.can(id, "fly") <= 0.0):
		_drop_follower(true)
		return
	if follower == null or str(follower.get("id")) != id:
		_drop_follower(false)
		_call_follower(id)
	_follow(delta)


func _update_steed(delta: float) -> void:
	var dt := clampf(delta, 0.001, 0.05)
	var id := str(steed.get("id"))
	var motion := Pets.motion(id)
	var flying := bool(player.get("flying"))
	var swimming := bool(player.get("swimming"))
	var airborne := bool(player.get("airborne"))
	var flat_vel := Vector3(player.velocity.x, 0.0, player.velocity.z)
	var speed := flat_vel.length()
	_gallop_left = maxf(0.0, _gallop_left - dt)
	var galloping := _gallop_left > 0.0 or float(player.get("mount_gallop")) > 0.15
	steed.set("ground_speed", speed)
	steed.set("mode", "air" if flying else ("water" if swimming else ""))
	steed.set("airborne", airborne)
	steed.set("galloping", galloping)

	var visual_root := player.get("visual_root") as Node3D
	var yaw := visual_root.rotation.y if visual_root != null else 0.0
	var yaw_rate := clampf(angle_difference(_prev_yaw, yaw) / dt, -5.0, 5.0)
	_prev_yaw = yaw

	# Embalo longitudinal (arrancada/freada) no espaço local da montaria (frente = -Z).
	_smooth_vel = _smooth_vel.lerp(flat_vel, 1.0 - exp(-dt * 5.2))
	var accel_world := flat_vel - _smooth_vel
	var forward_world := -visual_root.global_basis.z if visual_root != null else Vector3.FORWARD
	var accel_fwd := accel_world.dot(forward_world)

	var target_pitch := 0.0
	var target_roll := 0.0
	var bob_y := 0.0
	var bank_deg := float(motion["bank"])
	var speed_ratio := clampf(speed / 9.5, 0.0, 1.35)

	if flying:
		# Voo: nariz acompanha subida/descida, asas deitam firme nas curvas e pairar tem flutuação suave.
		_float_phase += dt * (2.6 if speed < 1.5 else 1.8)
		target_pitch = clampf(deg_to_rad(player.velocity.y * 3.8 + accel_fwd * 1.4), deg_to_rad(-24.0), deg_to_rad(26.0))
		target_roll = clampf(yaw_rate * deg_to_rad(bank_deg) * (0.35 + 0.65 * speed_ratio), deg_to_rad(-bank_deg), deg_to_rad(bank_deg))
		bob_y = sin(_float_phase) * (0.09 if speed < 1.5 else 0.04)
	elif swimming:
		# Nado: balanço calmo na superfície e leve inclinação nas curvas/arrancada.
		_float_phase += dt * (2.4 + speed * 0.25)
		target_pitch = clampf(deg_to_rad(accel_fwd * 2.2) + sin(_float_phase) * 0.04, deg_to_rad(-12.0), deg_to_rad(14.0))
		target_roll = clampf(yaw_rate * deg_to_rad(bank_deg) * speed_ratio * 0.6 + cos(_float_phase * 0.7) * 0.03, deg_to_rad(-12.0), deg_to_rad(12.0))
		bob_y = sin(_float_phase) * 0.05
	elif airborne:
		# Salto: acompanha o arco vertical em vez de ficar plano no ar.
		target_pitch = clampf(deg_to_rad(player.velocity.y * 3.0), deg_to_rad(-20.0), deg_to_rad(22.0))
		target_roll = clampf(yaw_rate * deg_to_rad(bank_deg) * speed_ratio * 0.35, deg_to_rad(-10.0), deg_to_rad(10.0))
	else:
		# Chão: lê a inclinação real do relevo + banking nas curvas + empinar leve na arrancada.
		var n_world := WorldTerrain.normal_at(player.global_position.x, player.global_position.z, 0.9)
		var n_local := (visual_root.global_basis.inverse() * n_world).normalized() if visual_root != null else Vector3.UP
		var slope_pitch := clampf(atan2(n_local.z, maxf(n_local.y, 0.2)), deg_to_rad(-26.0), deg_to_rad(26.0))
		var slope_roll := clampf(atan2(-n_local.x, maxf(n_local.y, 0.2)), deg_to_rad(-15.0), deg_to_rad(15.0))
		var surge_pitch := clampf(deg_to_rad(accel_fwd * 2.1), deg_to_rad(-7.0), deg_to_rad(9.0))
		var ground_bank := bank_deg * (0.45 if id == "aeralon" else 1.0)
		var turn_roll := clampf(yaw_rate * deg_to_rad(ground_bank) * speed_ratio * 0.55, deg_to_rad(-ground_bank), deg_to_rad(ground_bank))
		target_pitch = slope_pitch + surge_pitch
		target_roll = slope_roll * 0.65 + turn_roll

	# Molas de pouso (dip) e arrancada/empinar (rear).
	_dip_vel += (-_dip * DIP_STIFF - _dip_vel * DIP_DAMP) * dt
	_dip = clampf(_dip + _dip_vel * dt, -0.06, 0.28)
	_rear_vel += (-_rear * REAR_STIFF - _rear_vel * REAR_DAMP) * dt
	_rear = clampf(_rear + _rear_vel * dt, deg_to_rad(-14.0), deg_to_rad(18.0))

	var pitch_rate := 8.5 if flying else 10.5
	var roll_rate := 7.0 if flying else 9.5
	_pitch = lerpf(_pitch, target_pitch, 1.0 - exp(-dt * pitch_rate))
	_roll = lerpf(_roll, target_roll, 1.0 - exp(-dt * roll_rate))
	steed.rotation = Vector3(_pitch + _rear, 0.0, _roll)
	steed.position = Vector3(0.0, bob_y - _dip, 0.0)

	var avatar := player.get("avatar") as Node3D
	if avatar != null:
		avatar.rotation = Vector3((_pitch + _rear * 0.6) * 0.45, 0.0, _roll * 0.55)
		_seat(avatar)

	_tick_steed_feedback(dt, id, motion, speed, flying, swimming, airborne, galloping)
	_wake(dt)


func _tick_steed_feedback(dt: float, id: String, motion: Dictionary, speed: float, flying: bool, swimming: bool, airborne: bool, galloping: bool) -> void:
	var sm := get_node_or_null("/root/SoundManager")
	var parent := player.get_parent()
	var weight := float(motion["weight"])
	var smoke_color: Color = (Pets.LIST[id] as Dictionary).get("smoke", Color("c9b48f"))
	var visual_root := player.get("visual_root") as Node3D
	var back := visual_root.global_basis.z if visual_root != null else Vector3.BACK

	if flying:
		if bool(steed.get("wing_flapping")):
			_wing_timer -= dt
			if _wing_timer <= 0.0:
				_wing_timer = 0.52 if galloping else (0.64 if speed > 1.5 else 0.78)
				if sm != null:
					sm.call("play_3d", "wing", player.global_position, 22.0, -3.5 if speed < 1.5 else -1.5)
		else:
			_wing_timer = minf(_wing_timer, 0.12)
	elif swimming:
		if speed > 1.2:
			_swim_snd_timer -= dt
			if _swim_snd_timer <= 0.0:
				_swim_snd_timer = clampf(0.75 - speed * 0.04, 0.34, 0.65)
				if sm != null:
					sm.call("play_3d", "swim_stroke", player.global_position, 18.0, -4.0)
	elif not airborne and speed > 0.6:
		var stride := float(motion["stride"]) * (0.76 if galloping else 1.0)
		_step_dist += speed * dt
		if _step_dist >= stride:
			_step_dist -= stride
			if sm != null:
				sm.call("step", player.global_position, 1.55 * weight, -1.5 if not galloping else 1.0)
			if galloping or weight > 1.25 or speed > 7.5:
				PixelFx.emit(parent, player.global_position + back * 0.45 + Vector3(0, 0.08, 0), "step_dust")
	else:
		_step_dist = 0.0

	if galloping and speed > 3.0 and OrganicFx.enabled:
		_gallop_fx_timer -= dt
		if _gallop_fx_timer <= 0.0:
			_gallop_fx_timer = 0.14 if flying else 0.11
			var origin := player.global_position + back * 0.6 + Vector3(0, 0.45 if flying else 0.25, 0)
			_emit_mount_accent(parent, origin, back, smoke_color, str(motion["fx"]), 2)


func _emit_mount_accent(parent: Node, at: Vector3, back: Vector3, color: Color, style: String, count: int) -> void:
	match style:
		"sparks":
			OrganicFx.sparks(parent, at, back + Vector3(0, 0.25, 0), color, count, 3.8, 0.85)
		"embers":
			OrganicFx.embers(parent, at, color, count, 1.2, 0.65, 0.9)
		_:
			OrganicFx.dust(parent, at - Vector3(0, 0.15, 0), count, 0.4, color.lerp(Color("c9b48f"), 0.55), 1.4, 0.75)


## Quadril do herói no lombo: acompanha o osso, então sobe e desce com o galope.
func _seat(avatar: Node3D) -> void:
	var data: Dictionary = Pets.LIST[steed.get("id")]
	var at: Vector3 = steed.call("bone_point", data["seat_bone"], data["seat"])
	var spot := (avatar.get_parent() as Node3D).global_transform.affine_inverse() * at
	avatar.position = spot - avatar.basis * Vector3(0, float(avatar.call("hips_height")), 0)


## Espuma atrás de quem nada montado.
func _wake(delta: float) -> void:
	_splash -= delta
	if _splash > 0.0 or not bool(player.get("swimming")) or Vector2(player.velocity.x, player.velocity.z).length() < 2.0:
		return
	var dashing := float(player.get("_swim_dash")) > 0.0
	_splash = 0.22 if dashing else 0.42
	var at := player.global_position
	PixelFx.emit(player.get_parent(), Vector3(at.x, WorldTerrain.water_surface_at(at), at.z), "water")


# --- Atrás do herói -----------------------------------------------------------------

func _call_follower(id: String) -> void:
	follower = CreatureVisual.new()
	follower.name = "Pet"
	follower.top_level = true
	follower.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	follower.call("setup", id, float(Pets.LIST[id]["pet_scale"]))
	player.add_child(follower)
	var yaw := (player.get("visual_root") as Node3D).global_rotation.y
	var back := Vector3(sin(yaw), 0, cos(yaw))
	follower.global_position = _floor(player.global_position + back * 1.3 + back.cross(Vector3.UP) * 0.5)
	follower.rotation.y = yaw
	_trail = [player.global_position]
	_pace = 0.0
	CreatureVisual.smoke(player.get_parent(), follower.global_position, Pets.LIST[id]["smoke"], false)


func _drop_follower(puff: bool) -> void:
	if follower == null:
		return
	if puff:
		CreatureVisual.smoke(player.get_parent(), follower.global_position, Pets.LIST[follower.get("id")]["smoke"], false)
	follower.queue_free()
	follower = null


## Segue as migalhas do caminho do herói: passa por onde ele passou, sem atravessar parede.
func _follow(delta: float) -> void:
	var lead := player.global_position
	if _trail.is_empty() or _flat(lead - _trail[-1]).length() > TRAIL_STEP:
		_trail.append(lead)
	var at := follower.global_position
	var gap := _flat(lead - at).length()
	if gap > 18.0 or absf(lead.y - at.y) > 7.0:      # viagem rápida, caverna, queda
		var id := str(follower.get("id"))
		_drop_follower(false)
		_call_follower(id)
		return
	while _trail.size() > 1 and _flat(_trail[0] - at).length() < TRAIL_STEP:
		_trail.pop_front()
	var way := _flat(_trail[0] - at)
	var wanted := 0.0
	if gap > HEEL + (0.0 if _pace > 0.3 else 0.7):
		wanted = clampf((gap - HEEL) * 3.2, 1.0, 9.5)
	_pace = lerpf(_pace, wanted, 1.0 - exp(-delta * 7.0))
	if _pace > 0.05 and way.length() > 0.02 and wanted > 0.0:
		at += way.normalized() * minf(_pace * delta, way.length())
		follower.rotation.y = lerp_angle(follower.rotation.y, atan2(-way.x, -way.z), 1.0 - exp(-delta * 9.0))
	elif wanted <= 0.0:
		_pace = move_toward(_pace, 0.0, delta * 12.0)
	var ground := _floor(at)
	at.y = lerpf(at.y, ground.y, 1.0 - exp(-delta * 16.0))
	follower.global_position = at
	follower.set("ground_speed", _pace)


func _floor(at: Vector3) -> Vector3:
	var from := Vector3(at.x, maxf(at.y, player.global_position.y) + 1.2, at.z)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 6.0, 1)
	query.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	var y: float = hit["position"].y if not hit.is_empty() else WorldTerrain.height_at(at.x, at.z)
	# água funda: o Aquorim boia e o Aeralon passa voando
	var mode := ""
	var id := str(follower.get("id"))
	var surface := WorldTerrain.water_surface_at(at)
	if not is_nan(surface):
		if Pets.can(id, "swim") > 0.0 and y < surface - Pets.DRAFT * float(follower.get("size")):
			y = surface - Pets.DRAFT * float(follower.get("size"))
			mode = "water"
		elif Pets.can(id, "fly") > 0.0 and y < surface - 0.3:
			y = surface + 0.35
			mode = "air"
	follower.set("mode", mode)
	return Vector3(at.x, y, at.z)


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

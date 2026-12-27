extends RefCounted
## Procedural body language for creatures, on top of their sprites or low-poly
## models: breathing, gait bounce matched to the ground really covered, lean
## into turns and speed changes, attack anticipation (windup), a snappy
## execution, a weighted recovery and a recoil when hit. It only offsets, leans
## and squashes the drawing: position, collisions, AI and timings are never
## touched, and every peer derives it from the replicated state.
##
## Each anatomy moves differently; the creature picks its anatomy in KIND_ANATOMY.

## Off = creatures move as before (VFX lab compare).
static var enabled := true

## bob: gait bounce (share of body height). gait: bounces per metre. sway: lean
## (rad) at full sideways speed. stiffness: lean spring. breath: idle period (s).
## crouch: windup squash (negative = rises / stretches tall). rear: windup pull
## back (share of height). rise: windup lift (share of height). lunge: strike
## push (share of height). stretch: strike stretch. recoil: hit push (share of
## height). settle: recovery share of the recover time. hover: constant float
## (share of height) and hover_hz. jiggle: blob wobble. tremble: shake when
## the windup is about to release (share of height).
const PROFILES := {
	"quadruped": {"bob": 0.05, "gait": 1.5, "sway": 0.09, "stiffness": 170.0, "breath": 1.3,
		"crouch": 0.18, "rear": 0.12, "rise": 0.0, "lunge": 0.3, "stretch": 0.14, "recoil": 0.14, "settle": 0.55, "tremble": 0.012},
	"quadruped_heavy": {"bob": 0.035, "gait": 1.15, "sway": 0.07, "stiffness": 120.0, "breath": 1.7,
		"crouch": 0.13, "rear": 0.16, "rise": 0.02, "lunge": 0.32, "stretch": 0.1, "recoil": 0.09, "settle": 0.7, "tremble": 0.01},
	"biped": {"bob": 0.06, "gait": 2.1, "sway": 0.11, "stiffness": 190.0, "breath": 1.5,
		"crouch": -0.07, "rear": 0.16, "rise": 0.04, "lunge": 0.28, "stretch": 0.1, "recoil": 0.15, "settle": 0.5, "tremble": 0.01},
	"blob": {"bob": 0.0, "gait": 1.4, "sway": 0.05, "stiffness": 140.0, "breath": 1.1, "jiggle": 0.09,
		"crouch": 0.28, "rear": 0.05, "rise": 0.0, "lunge": 0.2, "stretch": 0.2, "recoil": 0.12, "settle": 0.6, "tremble": 0.008},
	"caster": {"bob": 0.012, "gait": 1.6, "sway": 0.06, "stiffness": 120.0, "breath": 2.0, "hover": 0.035, "hover_hz": 0.7,
		"crouch": -0.09, "rear": 0.06, "rise": 0.06, "lunge": -0.12, "stretch": 0.05, "recoil": 0.12, "settle": 0.6, "tremble": 0.006},
	"flyer": {"bob": 0.0, "gait": 1.0, "sway": 0.22, "stiffness": 90.0, "breath": 1.0, "hover": 0.14, "hover_hz": 1.6,
		"crouch": -0.05, "rear": 0.2, "rise": 0.16, "lunge": 0.35, "stretch": 0.08, "recoil": 0.2, "settle": 0.55, "tremble": 0.01},
	"spider": {"bob": 0.02, "gait": 3.0, "sway": 0.06, "stiffness": 200.0, "breath": 0.9,
		"crouch": 0.16, "rear": 0.1, "rise": 0.0, "lunge": 0.3, "stretch": 0.1, "recoil": 0.12, "settle": 0.5, "tremble": 0.015},
	"heavy": {"bob": 0.02, "gait": 0.75, "sway": 0.045, "stiffness": 60.0, "breath": 2.6,
		"crouch": 0.08, "rear": 0.1, "rise": 0.07, "lunge": 0.16, "stretch": 0.05, "recoil": 0.055, "settle": 0.85, "tremble": 0.006},
	"golem": {"bob": 0.015, "gait": 0.8, "sway": 0.03, "stiffness": 55.0, "breath": 3.2,
		"crouch": 0.06, "rear": 0.07, "rise": 0.05, "lunge": 0.12, "stretch": 0.04, "recoil": 0.04, "settle": 0.9, "tremble": 0.008},
}
const KIND_ANATOMY := {
	"wolf": "quadruped", "tiger": "quadruped", "boar": "quadruped_heavy", "scorpion_fox": "quadruped", "mecawolf": "quadruped_heavy",
	"goblin": "biped", "slime": "blob", "skeleton_mage": "caster", "zoifly": "flyer",
	"hood_raider": "biped",
	"spider": "spider", "troll": "heavy", "waystone_sentinel": "golem", "crystal_golem": "golem", "marsh_toad": "blob", "red_dragon": "heavy",
	"frost_walrus": "quadruped_heavy", "frost_owl": "flyer", "frost_elemental": "flyer", "frost_bear": "quadruped_heavy",
}
## Seconds between neighbouring sprite columns while a creature turns.
const TURN_STEP := 0.045

var offset := Vector3.ZERO      # world-space offset of the drawing
var lean := 0.0                 # radians around the view axis
var scale := Vector2.ONE        # x across the screen, y up
## O modelo tem clipes completos: aqui fica só o tranco para a frente e para trás;
## quique, respiro, flutuar e esmagar saem (o pé tem de ficar no chão).
var rigged := false
var travelled := 0.0            # metres covered (drives gait frames)

var _profile: Dictionary = PROFILES["quadruped"]
var _state := ""
var _state_t := 0.0
var _windup := 0.7
var _recover := 0.7
var _last := Vector3.INF
var _speed := 0.0
var _accel := 0.0
var _side := 0.0
var _lean_v := 0.0
var _clock := 0.0
var _hit_t := 1.0
var _hit_dir := Vector3.ZERO
var _hit_power := 1.0       # golpe pesado empurra e amassa mais
var _column := -1
var _turn_left := 0.0
var _strike_amount := 0.0


func set_kind(kind: String) -> void:
	_profile = PROFILES.get(KIND_ANATOMY.get(kind, "quadruped"), PROFILES["quadruped"])
	_clock = randf() * 10.0


func anatomy_of(kind: String) -> String:
	return str(KIND_ANATOMY.get(kind, "quadruped"))


## Called with the warning duration so the anticipation peaks on the release.
func begin_windup(duration: float, recover := 0.7, style := "") -> void:
	_windup = maxf(duration, 0.1)
	_recover = maxf(recover, 0.2)
	_style = style


## Attack body language other than the creature's default ("" ), e.g. "slam":
## rise with the arm overhead, hang, crush down, stay stuck low while panting.
var _style := ""


func hit(from_dir := Vector3.ZERO, power := 1.0) -> void:
	# a queda da vida avisa de novo, sem direção, logo depois do golpe: vale a primeira
	if from_dir == Vector3.ZERO and _hit_t < 0.12:
		return
	_hit_t = 0.0
	_hit_dir = from_dir
	_hit_power = power * 1.35


func update(delta: float, state: String, position: Vector3, facing: Vector3, cam_right: Vector3, height: float) -> void:
	var p := _profile
	_clock += delta
	if state != _state:
		_state = state
		_state_t = 0.0
	else:
		_state_t += delta
	var moved := Vector3.ZERO if _last == Vector3.INF else position - _last
	moved.y = 0.0
	if moved.length() > 3.0:
		moved = Vector3.ZERO
	_last = position
	travelled += moved.length()
	var step := maxf(delta, 0.0001)
	var speed_now := moved.length() / step
	var prev := _speed
	_speed = lerpf(_speed, speed_now, 1.0 - exp(-delta * 12.0))
	_accel = lerpf(_accel, (_speed - prev) / step, 1.0 - exp(-delta * 6.0))
	_side = lerpf(_side, clampf(moved.dot(cam_right) / step / 5.0, -1.0, 1.0), 1.0 - exp(-delta * 9.0))
	facing.y = 0.0
	facing = facing.normalized() if facing.length_squared() > 0.0001 else Vector3.FORWARD
	var face_side := facing.dot(cam_right)        # -1..1, how sideways on screen
	var sideways := absf(face_side)

	offset = Vector3.ZERO
	scale = Vector2.ONE
	var lean_target := -_side * float(p["sway"])
	var h := maxf(height, 0.3)

	# Gait: one bounce per footfall, from the ground really covered.
	var moving := clampf(_speed / 1.2, 0.0, 1.0)
	var phase := travelled * float(p["gait"])
	if moving > 0.04 and state == "chase":
		if p.has("jiggle"):
			# Blobs travel in little hops: up, squash on landing.
			var hop := absf(sin(phase * PI))
			offset.y += hop * 0.12 * h * moving
			var land := 1.0 - smoothstep(0.0, 0.35, hop)
			scale *= Vector2(1.0 + 0.16 * land * moving, 1.0 - 0.18 * land * moving + 0.08 * hop * moving)
		else:
			var bounce := absf(sin(phase * PI))
			offset.y += bounce * float(p["bob"]) * h * moving
			var contact := 1.0 - smoothstep(0.0, 0.3, bounce)
			scale *= Vector2(1.0 + 0.03 * contact * moving, 1.0 - 0.04 * contact * moving)
	else:
		var breath := sin(_clock * TAU / float(p["breath"]))
		scale *= Vector2(1.0 - breath * 0.008, 1.0 + breath * 0.016)
		if p.has("jiggle"):
			var wob := sin(_clock * 7.0) * float(p["jiggle"]) * 0.35
			scale *= Vector2(1.0 - wob, 1.0 + wob)
	# Speed changes: stretch when bursting off, squash and rock back when braking.
	var surge := clampf(_accel / 25.0, -1.0, 1.0)
	scale *= Vector2(1.0 - surge * 0.03, 1.0 + surge * 0.04)
	offset -= facing * clampf(-_accel / 40.0, 0.0, 1.0) * 0.06 * h
	if p.has("hover"):
		offset.y += float(p["hover"]) * h * (1.0 + 0.45 * sin(_clock * TAU * float(p["hover_hz"])))

	# Attack phases.
	if _style in ["slam", "quake"] and state in ["windup", "strike", "recover"]:
		lean_target += _slam_pose(state, facing, face_side, h)
		state = "_styled"
	elif state == "windup" and _style in ["charge", "sweep"]:
		lean_target += _coil_pose(facing, face_side, h)
	match state:
		"windup":
			var w := clampf(_state_t / _windup, 0.0, 1.0)
			var a := smoothstep(0.0, 0.78, w)
			var crouch := float(p["crouch"]) * a
			scale *= Vector2(1.0 + crouch * 0.6, 1.0 - crouch)
			offset -= facing * float(p["rear"]) * h * a
			offset.y += float(p["rise"]) * h * a
			lean_target += face_side * 0.16 * a
			if w > 0.62:
				var shake := float(p["tremble"]) * h * smoothstep(0.62, 1.0, w)
				offset += Vector3(sin(_clock * 71.0), 0.0, cos(_clock * 63.0)) * shake
			_strike_amount = 0.0
		"lunge":
			_strike_amount = 1.0
			scale *= Vector2(1.0 + float(p["stretch"]) * (0.4 + sideways * 0.8), 1.0 - float(p["stretch"]) * 0.5)
			lean_target -= face_side * 0.22
		"strike", "recover":
			# Snap into the blow, hold a beat, then a weighted return.
			var hit_in := 1.0 - exp(-_state_t * 38.0)
			var back := smoothstep(0.08, maxf(_recover * float(p["settle"]), 0.15), _state_t)
			var e := hit_in * (1.0 - back)
			_strike_amount = e
			offset += facing * float(p["lunge"]) * h * e
			var st := float(p["stretch"]) * e
			scale *= Vector2(1.0 + st * (0.3 + sideways * 0.7), 1.0 - st * 0.6 + st * (1.0 - sideways) * 0.4)
			lean_target -= face_side * 0.2 * e
			# Overshoot on the way back: the body rocks past rest once.
			if back > 0.0 and back < 1.0:
				offset -= facing * sin(back * PI) * float(p["lunge"]) * 0.18 * h
		"_styled":
			pass
		_:
			_strike_amount = 0.0

	if rigged:
		offset = Vector3(offset.x * 0.45, 0.0, offset.z * 0.45)
		scale = Vector2.ONE.lerp(scale, 0.22)
		lean_target *= 0.4

	# Hit reaction: a quick shove away and a squash, springing back.
	if _hit_t < 1.0:
		_hit_t += delta / 0.3
		var k := sin(clampf(_hit_t, 0.0, 1.0) * PI) * (1.0 - _hit_t * 0.4) * _hit_power
		var away := -facing if _hit_dir.length_squared() < 0.001 else _hit_dir.normalized()
		away.y = 0.0
		offset += away * float(p["recoil"]) * h * k
		scale *= Vector2(1.0 + 0.07 * k, 1.0 - 0.09 * k)
		lean_target += clampf(away.dot(cam_right), -1.0, 1.0) * 0.12 * k

	var stiffness := float(p["stiffness"])
	var dt := minf(delta, 1.0 / 30.0)
	_lean_v += ((lean_target - lean) * stiffness - _lean_v * sqrt(stiffness) * 1.3) * dt
	lean += _lean_v * dt
	lean = clampf(lean, -0.45, 0.45)


## Overhead crush, timed on the real windup and recovery. Writes offset/scale,
## returns the lean to add. Phases of the windup: rise (0-0.55), hang with a
## growing tremble (0.55-0.9), last hitch up (0.9-1). Strike: slammed down and
## forward in a few hundredths. Recovery: stuck low and panting for 60% of it
## (the opening to punish), then heaves itself back up.
func _slam_pose(state: String, facing: Vector3, face_side: float, h: float) -> float:
	if state == "windup":
		var w := clampf(_state_t / _windup, 0.0, 1.0)
		var up := smoothstep(0.0, 0.55, w)
		var hitch := smoothstep(0.88, 1.0, w)
		scale *= Vector2(1.0 - 0.05 * up - 0.02 * hitch, 1.0 + 0.09 * up + 0.04 * hitch)
		offset -= facing * 0.12 * h * up
		offset.y += 0.05 * h * up + 0.03 * h * hitch
		if w > 0.5:
			var shake := 0.012 * h * smoothstep(0.5, 0.95, w)
			offset += Vector3(sin(_clock * 67.0), 0.0, cos(_clock * 59.0)) * shake
		_strike_amount = 0.0
		return -face_side * 0.1 * up
	# strike / recover share the timeline from the moment the blow lands.
	var hit_in := 1.0 - exp(-_state_t * 45.0)
	var stuck := _recover * 0.6
	var rise := smoothstep(stuck, _recover, _state_t)
	var down := hit_in * (1.0 - rise)
	_strike_amount = down
	scale *= Vector2(1.0 + 0.12 * down, 1.0 - 0.14 * down)
	offset += facing * 0.22 * h * down
	offset.y -= 0.03 * h * down
	if _state_t > 0.12 and rise < 1.0:
		# Heavy breathing while stuck: the visible "now!" for the players.
		var pant := sin(_clock * TAU * 2.4) * (1.0 - rise)
		scale *= Vector2(1.0 + 0.015 * pant, 1.0 + 0.03 * pant)
	return face_side * 0.18 * down


## On top of the anatomy's own windup: a charge digs in low and paws the
## ground (the run will go where the body points); a sweep twists away from
## the side the blow will come from, so the swing reads before it starts.
func _coil_pose(facing: Vector3, face_side: float, h: float) -> float:
	var w := clampf(_state_t / _windup, 0.0, 1.0)
	var a := smoothstep(0.0, 0.7, w)
	if _style == "charge":
		scale *= Vector2(1.0 + 0.05 * a, 1.0 - 0.07 * a)
		offset -= facing * 0.08 * h * a
		offset.y -= 0.02 * h * a
		# Pawing: short scrapes speeding up toward the release.
		var paw := maxf(sin(_clock * TAU * lerpf(2.5, 6.0, w)), 0.0) * a
		offset += facing * 0.025 * h * paw
		return -face_side * 0.05 * a
	offset -= facing * 0.05 * h * a
	return face_side * 0.14 * a


## Frame index for a gait cycle of `frames` rows, from the ground covered.
func gait_frame(frames: int, frames_per_metre: float) -> int:
	return int(travelled * frames_per_metre) % maxi(frames, 1)


## Sprite column to draw (of 8): ignores jitter on the border and passes
## through the columns in between on a turn; attacks snap at once.
func column(wanted: float, delta: float, snap: bool) -> int:
	var nearest := posmod(int(round(wanted)), 8)
	if _column < 0 or snap or not enabled:
		_column = nearest
		return _column
	_turn_left -= delta
	var away := wrapf(wanted - _column, -4.0, 4.0)
	while absf(away) > 0.62 and _turn_left <= 0.0:
		_column = posmod(_column + (1 if away > 0.0 else -1), 8)
		_turn_left += TURN_STEP
		away = wrapf(wanted - _column, -4.0, 4.0)
	_turn_left = maxf(_turn_left, 0.0)
	return _column

extends RefCounted
## Procedural movement on top of the hero sprites. It only offsets, leans and
## very slightly scales the drawing around its feet: the body's position,
## collisions, combat timing and network state are never touched. Every peer
## derives it from the transform and actions it already has.

## Off = the sprites move as they did before (used to compare the two).
static var enabled := true

## Weight of each hero: how much it sways and how quickly it settles.
const FEEL := {
	"haldor": {"sway": 0.8, "stiffness": 130.0, "breath": 2.6},
	"druid": {"sway": 0.9, "stiffness": 150.0, "breath": 2.4},
	"sigrid": {"sway": 1.15, "stiffness": 210.0, "breath": 2.0},
	"runa": {"sway": 1.0, "stiffness": 180.0, "breath": 2.2},
}
## Animation frames advanced per metre really travelled.
const WALK_FRAMES_PER_M := 2.2
const RUN_FRAMES_PER_M := 1.6
## Frames per stride (one foot fall) in those cycles.
const FRAMES_PER_STEP := 2.0
const BREATH := 0.012          # share of the height
const WALK_LIFT := 0.028       # m
const RUN_LIFT := 0.05         # m
const LEAN := deg_to_rad(4.0)  # at full run, sideways on screen
const LUNGE := 0.2             # m, attack
const RECOIL := 0.14           # m, being hit
const LAND_TIME := 0.16
## Seconds between neighbouring columns while turning outside an action.
const TURN_STEP := 0.04

## Metres walked so far; drives the walk and run frames.
var travelled := 0.0
## Results for this frame.
var offset := Vector3.ZERO
var lean := 0.0
var scale := Vector2.ONE

var _last := Vector3.INF
var _speed := 0.0
var _accel := 0.0      # smoothed change of speed (m/s²): weight on starts and stops
var _side := 0.0       # smoothed screen-sideways velocity, -1..1
var _lean_speed := 0.0
var _breath_clock := 0.0
var _was_airborne := false
var _land_left := 0.0
var _hit_left := 0.0
var _column := -1
var _turn_left := 0.0


## True while the body really covers ground; a walk played on the spot
## (previews, a pose held by code) keeps its own clock.
func stepping() -> bool:
	return enabled and _speed > 0.2


func hit() -> void:
	_hit_left = 0.2


## `attack` is the progress (0..1) of an attack being played, or -1.
func update(delta: float, hero: String, position: Vector3, facing: Vector3, camera_right: Vector3,
		airborne: bool, resting: bool, attack: float) -> void:
	var feel: Dictionary = FEEL.get(hero, FEEL["runa"])
	var moved := Vector3.ZERO if _last == Vector3.INF else position - _last
	moved.y = 0.0
	if moved.length() > 2.0:  # spawn or teleport
		moved = Vector3.ZERO
	_last = position
	travelled += moved.length()
	var step := maxf(delta, 0.0001)
	var previous_speed := _speed
	_speed = lerpf(_speed, moved.length() / step, 1.0 - exp(-delta * 14.0))
	_accel = lerpf(_accel, (_speed - previous_speed) / step, 1.0 - exp(-delta * 8.0))
	_side = lerpf(_side, clampf(moved.dot(camera_right) / step / 5.5, -1.0, 1.0), 1.0 - exp(-delta * 10.0))

	offset = Vector3.ZERO
	scale = Vector2.ONE
	# A damped spring: the body trails the start of a run and rocks past upright
	# when it stops, which also carries the weapon and pack along.
	var target := -_side * LEAN * float(feel["sway"])
	var stiffness := float(feel["stiffness"])
	var dt := minf(delta, 1.0 / 30.0)
	_lean_speed += ((target - lean) * stiffness - _lean_speed * sqrt(stiffness) * 1.25) * dt
	lean += _lean_speed * dt

	var moving := clampf(_speed / 1.5, 0.0, 1.0)
	if moving > 0.05 and not airborne:
		var running := clampf((_speed - 3.0) / 2.0, 0.0, 1.0)
		var per_metre := lerpf(WALK_FRAMES_PER_M, RUN_FRAMES_PER_M, running)
		var phase := travelled * per_metre / FRAMES_PER_STEP
		offset.y = absf(sin(phase * PI)) * lerpf(WALK_LIFT, RUN_LIFT, running) * moving
	elif resting:
		_breath_clock += delta
		var breath := sin(_breath_clock * TAU / float(feel["breath"])) * BREATH
		scale = Vector2(1.0 - breath * 0.4, 1.0 + breath)

	if _was_airborne and not airborne:
		_land_left = LAND_TIME
	_was_airborne = airborne
	if _land_left > 0.0:
		_land_left -= delta
		var k := sin(clampf(_land_left / LAND_TIME, 0.0, 1.0) * PI)
		scale *= Vector2(1.0 + 0.04 * k, 1.0 - 0.05 * k)

	# Weight: a slight stretch bursting into a run, a squash and a rock back on
	# the heels when braking (heavier heroes settle slower via their stiffness).
	var surge := clampf(_accel / 30.0, -1.0, 1.0) * float(feel["sway"])
	if not airborne and attack < 0.0:
		scale *= Vector2(1.0 - surge * 0.025, 1.0 + surge * 0.035)
		offset -= facing * clampf(-_accel / 45.0, 0.0, 1.0) * 0.05

	if attack >= 0.0:
		offset += facing * _strike(attack) * LUNGE
		# The blow lands: compress for a beat, then the follow-through.
		var contact := smoothstep(0.08, 0.16, attack) * (1.0 - smoothstep(0.2, 0.42, attack))
		scale *= Vector2(1.0 + 0.05 * contact, 1.0 - 0.06 * contact)
	if _hit_left > 0.0:
		_hit_left -= delta
		offset -= facing * sin(clampf(_hit_left / 0.2, 0.0, 1.0) * PI * 0.5) * RECOIL


## Damage lands when the button is pressed, so the wind-up is only a blink:
## a small pull back, a fast step in, then a slow return.
static func _strike(t: float) -> float:
	if t < 0.08:
		return -0.35 * sin(t / 0.08 * PI * 0.5)
	if t < 0.24:
		return lerpf(-0.35, 1.0, smoothstep(0.08, 0.24, t))
	return 1.0 - smoothstep(0.35, 0.95, t)


## Which of the 8 columns to draw: ignores jitter on the border between two
## and passes through the ones in between on a turn. Actions snap at once.
func column(wanted: float, delta: float, snap: bool) -> int:
	var nearest := posmod(int(round(wanted)), 8)
	if _column < 0 or snap or not enabled:
		_column = nearest
		return _column
	_turn_left -= delta
	var away := wrapf(wanted - _column, -4.0, 4.0)
	# A long frame takes several columns at once: the turn lasts the same at any
	# frame rate.
	while absf(away) > 0.62 and _turn_left <= 0.0:
		_column = posmod(_column + (1 if away > 0.0 else -1), 8)
		_turn_left += TURN_STEP
		away = wrapf(wanted - _column, -4.0, 4.0)
	_turn_left = maxf(_turn_left, 0.0)
	return _column

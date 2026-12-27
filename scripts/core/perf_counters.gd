extends RefCounted
## Opt-in benchmark counters. Measures GDScript visual controller time only,
## not native AnimationMixer, Skeleton3D or GPU skinning time.
static var enabled := false
static var usec := 0
static var calls := 0

static func record(start: int) -> void:
	usec += Time.get_ticks_usec() - start
	calls += 1

static func reset() -> void:
	usec = 0
	calls = 0

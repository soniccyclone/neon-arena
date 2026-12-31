class_name Perf
extends RefCounted
## Where the time goes. The one place that times things; `PerfRecorder` runs it, the reports, the display and the trace read it.
##
## A zone in a script is two lines around the work, and costs one question while nobody looks:
##     if Perf.on: Perf.core.enter(PerfZones.Id.SENSE)
##     ...
##     if Perf.on: Perf.core.leave()
## A question to the physics or navigation engine:
##     if Perf.counting: Perf.core.ask(PerfZones.Id.ASK_SIGHT)
##     var hit := space.intersect_ray(query)
##     if Perf.asks: Perf.core.leave()
## Something to count: `if Perf.recording: Perf.core.count(PerfZones.Count.SHOTS, 1)`.
##
## Nothing in the game may ask it for anything: measuring must not change a match. `tests/test_perf_match.gd` plays the same match with and without.

## What can be switched on besides the coarse level, each by itself (`--perf-levels=NAME,...`, `perf_level NAME 1` in the console).
enum Switch {
	DETAIL = 1, ## Zones inside zones.
	QUERIES = 2, ## Every question to the engine by itself: which place in the code asks how often, and what it takes.
	SLOW = 4, ## Keeps the frames that take too long, and those before them, with all their zones.
	TABLE = 8, ## All zones of every single frame, as a table.
	TRACE = 16, ## A file for a trace viewer.
}

const SWITCH_NAMES: Dictionary[String, Switch] = {"detail": Switch.DETAIL, "queries": Switch.QUERIES, "slow": Switch.SLOW, "frames": Switch.TABLE, "trace": Switch.TRACE}
## Without a switch, zones are timed and questions counted in one tick and one frame of so many. Not a multiple of how often bots look about, or it would always meet the same ones.
const EVERY: int = 17
## Slow by itself: a frame of more than three pictures of a 60 Hz screen would have shown, a tick of more than half its time.
const SLOW_FRAME_MS: float = 33.3
const SLOW_TICK_MS: float = 8.0
## Of a trace. About 95 bytes each in the file.
const TRACE_ZONES: int = 600000
const TRACE_SEC: float = 10.0

## Written by `PerfRecorder` only, between two ticks or frames.
static var recording: bool = false
static var counting: bool = false
static var on: bool = false
static var deep: bool = false
static var asks: bool = false
## `NeonPerf` (native/src/neon_perf.cpp) or, without the library, `PerfCore`.
static var core: RefCounted = null

## Switches that hold from the next frame on.
static var switches: int = 0
static var slow_frame_ms: float = SLOW_FRAME_MS
static var slow_tick_ms: float = SLOW_TICK_MS
## The stretch of a match that goes into the trace, seconds.
static var trace_from: float = 0.0
static var trace_sec: float = TRACE_SEC
## `--perf-label`: what the player calls this machine or this run. The reports never say what machine it is by themselves.
static var label: String = ""
## `--no-perf`: not even the coarse level.
static var disabled: bool = false
## Nanoseconds for an empty zone, measured once: in a script, in C++.
static var script_zone_ns: float = 0.0
static var native_zone_ns: float = 0.0


## Makes the core and finds out what a zone costs here.
static func prepare() -> void:
	if core != null:
		return
	core = Native.make(&"NeonPerf")
	if core == null:
		core = PerfCore.new()
	core.setup(PerfZones.get_names(), PerfZones.get_column(2, 0), PerfZones.get_column(3, 0), PerfZones.get_column(4, -1), PerfZones.get_counter_scopes())
	_measure()


## The ring, and with it slow frames, the table and the trace, is in C++ only.
static func has_ring() -> bool:
	return core != null and not core is PerfCore


static func has(which: Switch) -> bool:
	return switches & which != 0


static func turn(which: Switch, wanted: bool) -> void:
	switches = switches | which if wanted else switches & ~which


static func get_switch_names() -> PackedStringArray:
	var names: PackedStringArray = []
	for name: String in SWITCH_NAMES:
		if has(SWITCH_NAMES[name]):
			names.append(name)
	return names


## From the command line. Returns what it did not understand.
static func read(args: Dictionary[String, String]) -> PackedStringArray:
	var unknown: PackedStringArray = []
	disabled = args.has("no-perf")
	label = args.get("perf-label", "").left(40).strip_edges()
	for name: String in args.get("perf-levels", "").split(",", false):
		if name == "all":
			for which: Switch in SWITCH_NAMES.values():
				turn(which, true)
		elif SWITCH_NAMES.has(name):
			turn(SWITCH_NAMES[name], true)
		else:
			unknown.append(name)
	slow_frame_ms = maxf(0.0, args.get("perf-slow-ms", str(SLOW_FRAME_MS)).to_float())
	slow_tick_ms = maxf(0.0, args.get("perf-slow-tick-ms", str(SLOW_TICK_MS)).to_float())
	if args.has("perf-trace"): # SECONDS or SECONDS@FROM
		turn(Switch.TRACE, true)
		var spec: String = args["perf-trace"]
		trace_sec = spec.get_slice("@", 0).to_float() if spec.to_float() > 0.0 else TRACE_SEC
		trace_from = spec.get_slice("@", 1).to_float() if spec.contains("@") else 0.0
	return unknown


## One message of a net match. `counter`: MESSAGES_IN or MESSAGES_OUT; its bytes are the counter after it.
static func count_net(counter: PerfZones.Count, bytes: int) -> void:
	core.count(counter, 1)
	core.count(counter + 1, bytes)


static func _measure() -> void:
	native_zone_ns = core.measure_zone_ns() if has_ring() else 0.0
	core.start()
	core.set_sampled(true, false, false)
	on = true
	script_zone_ns = INF
	for i: int in 5:
		var began: int = Time.get_ticks_usec()
		for n: int in 1000:
			if on: core.enter(PerfZones.Id.MOVE)
			if on: core.leave()
		var middle: int = Time.get_ticks_usec()
		for n: int in 1000:
			pass
		script_zone_ns = minf(script_zone_ns, float(middle - began - (Time.get_ticks_usec() - middle)))
	on = false
	core.stop()

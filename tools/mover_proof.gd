extends SceneTree
## Whether the mover in C++ (`PerfSwitches.native_mover`) feels like the engine's: the same inputs played twice, with it and without it, for as many
## runs of 90 s as asked for (`tests/moves_run.gd`), on the greybox of the tests and from the spawn points of both maps, and everything a player could notice
## set side by side.
##   godot --headless --path . -s tools/mover_proof.gd -- [--runs=10] [--test=native_mover,..] [--base=NAME,..]    switches that are on only the second time, or both times
##       [--nudge=0.001]    the second time every stretch begins this many metres beside the first, usually with --test= : how much of a difference the engine's own
##                          mover makes of next to nothing. That is what the numbers for a switch are to be held against
## A run starts from a fixed place every six seconds, a "stretch". In one a difference of a hair can grow: a wall hit at another angle, a ledge just made or
## just missed. So besides the sums there is how many stretches had the very same events in the very same ticks.

const DT: float = 1.0 / 64.0
const STRETCH: int = 64 * 6
const TICKS: int = 64 * 90
const LEVELS: Dictionary[String, String] = {"greybox": "res://game/levels/greybox.tscn", "arena": "res://game/maps/arena/arena.tscn",
		"rooftops": "res://game/maps/rooftops/rooftops.tscn"}

var _c: Node
var _tick: int = 0
## [tick, what, a number]
var _events: Array[Array] = []
var _air: PackedByteArray = []
var _view: float = 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args: Dictionary = root.get_node("CmdArgs").extra
	var switches: GDScript = load("res://game/perf/perf_switches.gd")
	var tested: PackedStringArray = (args.get("test", "native_mover") as String).split(",", false)
	for name: String in (args.get("base", "") as String).split(",", false):
		switches.turn(name, true)
	for level: String in LEVELS:
		var scene: Node = (load(LEVELS[level]) as PackedScene).instantiate()
		root.add_child(scene)
		for i: int in 4:
			await physics_frame
		var sums: Dictionary[String, float] = {}
		var offs: PackedFloat64Array = []
		var highs: PackedFloat64Array = []
		var steps: PackedFloat64Array = []
		for number: int in args.get("runs", "10").to_int():
			var results: Array[Array] = []
			for on: bool in [false, true]:
				for name: String in tested:
					switches.turn(name, on)
				results.append(_play(scene, level, 64 + number, args.get("nudge", "0").to_float() if on else 0.0))
			_compare(results[0], results[1], sums, offs, highs, steps)
		_print(level, sums, offs, highs, steps)
		scene.free()
		await process_frame
	quit()


## [places and speeds, events, in the air or not]
func _play(scene: Node, level: String, seed_value: int, nudge: float) -> Array:
	var moves: GDScript = load("res://tests/moves_run.gd")
	var starts: Array[Vector3] = []
	starts.assign(moves.STARTS)
	if level != "greybox":
		starts.clear()
		for i: int in 8:
			for team: int in 2:
				starts.append((get_nodes_in_group("spawn_team%d" % team)[i] as Node3D).global_position)
	for i: int in starts.size():
		starts[i] += Vector3(nudge, 0.0, 0.0)
	_c = (load("res://game/character/character.tscn") as PackedScene).instantiate()
	scene.add_child(_c)
	_c.set_physics_process(false)
	_events = []
	_air = []
	_tick = -1
	_view = 0.0
	_c.jumped.connect(func() -> void: _note("jump", _c.get_horizontal_speed()))
	_c.landed.connect(func(speed: float) -> void: _note("landing", speed))
	_c.footstep.connect(func() -> void: _note("footstep", 0.0))
	_c.slide_changed.connect(func(on: bool) -> void: _note("slide" if on else "slide end", _c.get_horizontal_speed()))
	_c.dodge_changed.connect(func(on: bool) -> void: _note("roll" if on else "roll end", 0.0))
	var began: int = Time.get_ticks_usec()
	var way: PackedVector3Array = moves.play(_c, DT, starts, seed_value, _after)
	var spent: float = float(Time.get_ticks_usec() - began) / TICKS
	_c.free()
	return [way, _events, _air, spent]


func _note(what: String, number: float) -> void:
	if _tick >= 0:
		_events.append([_tick, what, number])


func _after(tick: int) -> void:
	_tick = tick + 1
	_air.append(int(not _c.is_on_floor()))
	# The view is held back by what a step raises or lowers the body in one tick.
	if absf(_c.view_step_offset) > absf(_view) + 0.02:
		_events.append([tick, "step up" if _c.view_step_offset < _view else "step down", absf(_c.view_step_offset - _view)])
	_view = _c.view_step_offset


func _add(sums: Dictionary[String, float], what: String, value: float) -> void:
	sums[what] = sums.get(what, 0.0) + value


func _compare(a: Array, b: Array, sums: Dictionary[String, float], offs: PackedFloat64Array, highs: PackedFloat64Array, steps: PackedFloat64Array) -> void:
	_add(sums, "usec a", a[3])
	_add(sums, "usec b", b[3])
	_add(sums, "runs", 1.0)
	for i: int in 2:
		var one: Array = [a, b][i]
		var side: String = " a" if i == 0 else " b"
		for event: Array in one[1]:
			_add(sums, event[1] + side, 1.0)
			_add(sums, event[1] + " sum" + side, event[2])
		for tick: int in TICKS:
			_add(sums, "air" + side, one[2][tick])
			_add(sums, "speed" + side, Vector2(one[0][tick * 2 + 1].x, one[0][tick * 2 + 1].z).length() / TICKS)
			_add(sums, "far down" + side, float(tick % STRETCH == STRETCH - 1 and one[0][tick * 2].y < -30.0))
	for stretch: int in TICKS / STRETCH:
		var from: int = stretch * STRETCH
		var off: float = 0.0
		var high: float = 0.0
		var step: float = 0.0
		var before: Vector2 = Vector2.ZERO
		for tick: int in range(from, from + STRETCH):
			var apart: Vector3 = b[0][tick * 2] - a[0][tick * 2]
			var flat: Vector2 = Vector2(apart.x, apart.z)
			off = maxf(off, flat.length())
			high = maxf(high, absf(apart.y))
			if off < 0.05: # As long as both are at the same place: what one tick makes of it.
				step = maxf(step, (flat - before).length())
			before = flat
		offs.append(off)
		highs.append(high)
		steps.append(step)
		_add(sums, "stretches", 1.0)
		_add(sums, "same events", float(_in(a[1], from) == _in(b[1], from)))


## Which events in which ticks of a stretch. Footsteps go by the way covered, and may be a tick off.
func _in(events: Array[Array], from: int) -> Array:
	return events.filter(func(e: Array) -> bool: return e[0] >= from and e[0] < from + STRETCH and e[1] != "footstep").map(func(e: Array) -> Array: return [e[0], e[1]])


func _print(level: String, sums: Dictionary[String, float], offs: PackedFloat64Array, highs: PackedFloat64Array, steps: PackedFloat64Array) -> void:
	var runs: float = sums["runs"]
	print("\n%s: %d stretches of 6 s; %.1f -> %.1f us a tick" % [level, sums["stretches"], sums["usec a"] / runs, sums["usec b"] / runs])
	print("  the same jumps, landings, steps, rolls and slides in the same ticks: %d of %d" % [sums["same events"], sums["stretches"]])
	for row: Array in [["largest distance over the ground", offs], ["largest difference in height", highs], ["added in one tick, while together", steps]]:
		var list: PackedFloat64Array = row[1]
		list.sort()
		var over: PackedStringArray = []
		for limit: float in [0.002, 0.01, 0.05, 0.5]:
			over.append("%d over %s" % [Array(list).filter(func(v: float) -> bool: return v > limit).size(), "%.0f mm" % (limit * 1000.0)])
		print("  %-36s median %.5f m, 90%% %.5f, worst %.4f; %s" % [row[0], list[list.size() / 2], list[int(list.size() * 0.9)], list[-1], ", ".join(over)])
	print("  %-28s %10s %10s" % ["", "before", "now"])
	print("  %-28s %10.4f %10.4f" % ["mean speed, m/s", sums["speed a"] / runs, sums["speed b"] / runs])
	print("  %-28s %10.3f %10.3f" % ["share of ticks in the air", sums["air a"] / runs / TICKS, sums["air b"] / runs / TICKS])
	print("  %-28s %10d %10d" % ["stretches that ended far down", sums["far down a"], sums["far down b"]])
	for what: String in ["jump", "landing", "step up", "step down", "roll", "slide", "footstep"]:
		var n: Array[float] = [sums.get(what + " a", 0.0), sums.get(what + " b", 0.0)]
		var unit: String = {"jump": "mean speed", "landing": "mean fall speed", "step up": "mean height", "step down": "mean height", "slide": "mean speed at the start"}.get(what, "")
		print("  %-28s %10d %10d   %s" % [what, n[0], n[1], "" if unit == "" else "%s %.4f and %.4f" % [unit, sums.get(what + " sum a", 0.0) / maxf(n[0], 1.0),
				sums.get(what + " sum b", 0.0) / maxf(n[1], 1.0)]])

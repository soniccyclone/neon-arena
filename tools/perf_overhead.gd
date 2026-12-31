extends SceneTree
## What measuring costs, seen from outside: the same seeded match of 16 bots again and again, without any measuring, with the coarse level, and with each of the
## closer ones, in turns. The same tick of the same match is compared, and of its repetitions the middle one counts.
##   godot --headless --path . --fixed-fps 64 -s tools/perf_overhead.gd -- [--map=arena] [--seed=1] [--seconds=20] [--rounds=5] [--only=coarse,detail]
## "off" is played twice as often as two rows of their own: how far those are apart is what this can tell at best.

const MAPS: Dictionary[String, String] = {"arena": "res://game/maps/arena/arena.tscn", "rooftops": "res://game/maps/rooftops/rooftops.tscn"}
const OFF: Array[String] = ["off", "off again"]
## Ticks that do not count: the bots are finding out where they are.
const LEAVE_OUT: int = 64


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args: Dictionary = root.get_node("CmdArgs").extra
	var perf: GDScript = load("res://game/perf/perf.gd")
	perf.prepare()
	var map: String = args.get("map", "arena")
	var ticks: int = int(args.get("seconds", "20").to_float() * 64.0)
	var rounds: int = maxi(1, args.get("rounds", "5").to_int())
	var levels: Array[String] = ["coarse"]
	for name: String in perf.SWITCH_NAMES:
		levels.append(name)
	levels.append("all")
	if args.has("only"):
		levels.assign((args.only as String).split(","))
	var plan: Array[String] = [OFF[0]]
	plan.append_array(levels)
	plan.append(OFF[1])
	print("%s, seed %s, %d ticks, %d rounds of %d, C++ part %s, %s build" % [map, args.get("seed", "1"), ticks, rounds, plan.size(), "on" if perf.is_available() else "off",
			"debug" if OS.is_debug_build() else "release"])
	var taken: Dictionary[String, Array] = {}
	var plays: Dictionary[String, PackedStringArray] = {}
	for number: int in rounds:
		for i: int in plan.size():
			var level: String = plan[(i + number * 3) % plan.size()] # Another one first each time: whatever a machine does as it warms up must not meet the same one.
			var result: Array = await _match(map, args.get("seed", "1").to_int(), ticks, level, perf)
			if not taken.has(level):
				taken[level] = []
			taken[level].append(result[0])
			var same: PackedStringArray = plays.get(result[1], PackedStringArray())
			same.append("%s in round %d" % [level, number + 1])
			plays[result[1]] = same
	print("the same match every time: %s" % ("yes" if plays.size() == 1 else "NO, %d different ones" % plays.size()))
	if plays.size() > 1:
		for same: PackedStringArray in plays.values():
			print("    %d times: %s" % [same.size(), ", ".join(same.slice(0, 6))])
	var base: PackedFloat64Array = _get_middle(taken[OFF[0]] + taken[OFF[1]])
	var base_ms: float = _mean(base)
	print("%-12s %10s %12s %8s %22s" % ["level", "ms a tick", "more, us", "more", "single rounds, us"])
	for level: String in plan:
		var more: float = (_mean(_get_middle(taken[level])) - base_ms) * 1000.0
		var singles: Array = taken[level].map(func(one: PackedFloat64Array) -> float: return (_mean(one) - base_ms) * 1000.0)
		print("%-12s %10.4f %12.1f %7.2f%% %10.1f to %.1f" % [level, base_ms + more * 0.001, more, 100.0 * more * 0.001 / base_ms, singles.min(), singles.max()])
	quit()


## [ms by tick, fingerprint]. A tick here is one turn of the main loop: tick, scripts of the frame, no picture.
func _match(map: String, seed_value: int, ticks: int, level: String, perf: GDScript) -> Array:
	var game: Node = root.get_node("Game")
	game.config.time_limit_sec = 0.0
	game.config.kill_limit = 0
	var scene: Node = (load(MAPS[map]) as PackedScene).instantiate()
	root.add_child(scene)
	var sim: Node3D = (load("res://game/bots/debug/bot_sim.gd") as GDScript).new()
	root.add_child(sim)
	await sim.wait_for_navigation(self)
	var world: RefCounted = await sim.wait_for_chart(self)
	sim.base_seed = seed_value
	sim.start(8)
	world = null
	perf.switches = 0
	perf.trace_sec = 1.0e6
	var recorder: Node = null
	if not level in OFF:
		for name: String in perf.SWITCH_NAMES:
			perf.turn(perf.SWITCH_NAMES[name], level == "all" or level == name)
		recorder = (load("res://game/debug/perf_recorder.gd") as GDScript).new()
		root.add_child(recorder)
		recorder.start(null)
	var taken: PackedFloat64Array = []
	taken.resize(ticks)
	for i: int in LEAVE_OUT:
		await process_frame
	var began: int = Time.get_ticks_usec()
	for i: int in ticks:
		await process_frame
		var now: int = Time.get_ticks_usec()
		taken[i] = (now - began) * 0.001
		began = now
	var state: int = 0
	for c: Node in game.characters:
		state = hash([state, c.global_position, c.velocity, c.yaw, c.pitch, c.health, c.kills, c.deaths])
	if recorder != null:
		recorder.stop()
		recorder.free()
	perf.switches = 0
	game.reset_match()
	sim.free()
	scene.free()
	for i: int in 3:
		await process_frame
	return [taken, "%08x" % (state & 0xffffffff)]


## Tick by tick the middle one of all the repetitions.
static func _get_middle(runs: Array) -> PackedFloat64Array:
	var middle: PackedFloat64Array = []
	middle.resize(runs[0].size())
	for i: int in middle.size():
		var same: Array = runs.map(func(run: PackedFloat64Array) -> float: return run[i])
		same.sort()
		@warning_ignore("integer_division")
		middle[i] = same[same.size() / 2]
	return middle


static func _mean(values: PackedFloat64Array) -> float:
	var sum: float = 0.0
	for value: float in values:
		sum += value
	return sum / values.size()

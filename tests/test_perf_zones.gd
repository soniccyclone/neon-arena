extends TestBase
## The facility that times everything (`Perf`): the tree and its sums, percentiles, counts, in C++ and in its script twin alike. Time is told by hand here, so
## every number is known.

var _now: int = 0


func _cores() -> Array[RefCounted]:
	var cores: Array[RefCounted] = [PerfCore.new()]
	var native: RefCounted = Native.make(&"NeonPerf")
	if native != null:
		cores.append(native)
	for core: RefCounted in cores:
		core.setup(PerfZones.get_names(), PerfZones.get_column(2, 0), PerfZones.get_column(3, 0), PerfZones.get_column(4, -1), PerfZones.get_counter_scopes())
	return cores


## The core is one for all in C++: afterwards it has to be as `Perf` made it.
func _give_back(core: RefCounted) -> void:
	core.stop()
	core.set_clock(-1)


func _wait(core: RefCounted, usec: int) -> void:
	_now += usec * 1000
	core.set_clock(_now)


## One frame of 1000 us: effects 100, then a tick with two bots (30 and 50 us, each with 10 us of sense in it), 20 us of bots without a name, world 200, and the rest.
func _play_frame(core: RefCounted, extra_usec: int = 0) -> PackedFloat64Array:
	core.set_sampled(true, false, false)
	core.cut(1, PerfZones.Id.EFFECTS)
	_wait(core, 100)
	core.cut(1, PerfZones.Id.OUTSIDE)
	_wait(core, 600)
	core.begin_tick(PerfZones.Id.T_BOTS)
	core.set_sampled(true, false, false)
	for usec: int in [30, 50]:
		core.enter_for(PerfZones.Id.BOT, usec)
		_wait(core, usec - 10)
		core.enter(PerfZones.Id.SENSE)
		core.ask(PerfZones.Id.ASK_SIGHT)
		_wait(core, 10)
		core.leave()
		core.leave()
	_wait(core, 20)
	core.count(PerfZones.Count.SHOTS, 3)
	core.cut(2, PerfZones.Id.T_WORLD)
	_wait(core, 200 + extra_usec)
	return core.end_frame(false)


func _begin(core: RefCounted) -> void:
	_now = 1000000
	core.set_clock(_now)
	core.start()


func test_a_tree_that_adds_up() -> void:
	for core: RefCounted in _cores():
		var who: String = core.get_class() if core is not PerfCore else "PerfCore"
		_begin(core)
		var told: PackedFloat64Array
		for i: int in 10:
			told = _play_frame(core)
		check_near(told[0], 1.0, 0.0001, who + " says at once how long the frame was, ms")
		check_near(told[6], 0.1, 0.0001, who + " and the bots")
		var tree: PerfTree = PerfTree.new(core)
		check(tree.frames == 10 and tree.ticks == 10, "%s counts frames and ticks: %d %d" % [who, tree.frames, tree.ticks])
		var expected: Dictionary[String, float] = {"frame": 1.0, "frame/effects": 0.1, "frame/tick": 0.3, "frame/tick/bots": 0.1, "frame/tick/bots/bot": 0.08,
				"frame/tick/bots/bot/sense": 0.02, "frame/tick/bots/bot/no name": 0.06, "frame/tick/bots/no name": 0.02, "frame/tick/world": 0.2, "frame/outside": 0.6}
		for path: String in expected:
			check_near(tree.find(path).get("ms", -1.0), expected[path], 0.0001, "%s %s" % [who, path])
		check_near(tree.find("frame/tick/bots/bot").calls, 2.0, 0.001, who + " times a tick")
		check_near(tree.find("frame/tick/bots").share_tick, 1.0 / 3.0, 0.001, who + " share of the tick")
		check_near(tree.find("frame/tick").share_frame, 0.3, 0.001, who + " share of the frame")
		check_near(tree.find("frame/tick/bots/bot/sense").asked[2], 2.0, 0.001, who + " knows which zone asks")
		check_near(tree.tick_unnamed, 0.08 / 0.3, 0.001, who + " what has no name, of a tick")
		var sum: float = 0.0
		for row: Dictionary in tree.rows:
			if row.depth == 2 and row.path.begins_with("frame/tick/"):
				sum += row.ms
		check_near(sum, 0.3, 0.0001, who + " the parts of a tick make up the tick")
		var counters: PackedFloat64Array = core.get_counters()
		check(counters[2 * PerfZones.Count.SHOTS] == 30.0 and counters[2 * PerfZones.Count.SHOTS + 1] == 3.0, who + " counts")
		check(counters[2 * 2] == 20.0, "%s counts rays: %s" % [who, counters[4]])
		_give_back(core)


func test_percentiles_and_a_fresh_start() -> void:
	for core: RefCounted in _cores():
		_begin(core)
		for i: int in 200:
			_play_frame(core, 1000 if i % 20 == 0 else (3000 if i == 77 else 0)) # 5 % of 1200 us, one of 3200, the rest 200.
		var row: Dictionary = PerfTree.new(core).find("frame/tick/world")
		check_near(row.p95, 1.2, 0.05, "95th")
		check_near(row.p99, 1.2, 0.05, "99th")
		check_near(row.worst, 3.2, 0.0001, "worst, exactly")
		core.clear_stats()
		_play_frame(core)
		var tree: PerfTree = PerfTree.new(core)
		check(tree.ticks == 1, "forgets the opening")
		check_near(tree.find("frame/tick/world").worst, 0.2, 0.0001, "and its worst")
		_give_back(core)


## Zones that a script leaves open, or closes twice, may spoil a line but never the sums.
func test_mistakes_do_no_harm() -> void:
	for core: RefCounted in _cores():
		_begin(core)
		for i: int in 3:
			core.set_sampled(true, false, false)
			core.cut(1, PerfZones.Id.EFFECTS)
			core.enter(PerfZones.Id.FX)
			_wait(core, 50)
			core.leave()
			core.leave()
			core.leave()
			core.enter(PerfZones.Id.FX) # Never left.
			_wait(core, 50)
			core.begin_tick(PerfZones.Id.T_NET)
			_wait(core, 100)
			core.end_frame(false)
		var tree: PerfTree = PerfTree.new(core)
		check_near(tree.find("frame").ms, 0.2, 0.0001, "the frame")
		check_near(tree.find("frame/effects/fx").ms, 0.1, 0.0001, "closed by the next mark")
		check_near(tree.find("frame/tick").ms, 0.1, 0.0001, "and the tick is whole")
		core.stop()
		core.enter(PerfZones.Id.FX)
		core.leave()
		core.leave() # The match has ended in the middle of a zone.
		_give_back(core)


func test_paused_frames_do_not_count() -> void:
	for core: RefCounted in _cores():
		_begin(core)
		_play_frame(core)
		core.cut(1, PerfZones.Id.EFFECTS)
		_wait(core, 90000)
		core.end_frame(true)
		_play_frame(core)
		var tree: PerfTree = PerfTree.new(core)
		check(tree.frames == 2, "two frames: %d" % tree.frames)
		check_near(tree.find("frame").worst, 1.0, 0.0001, "none of them long")
		_give_back(core)


func test_the_table_of_zones() -> void:
	var names: Dictionary[String, bool] = {}
	var numbers: Dictionary[int, bool] = {}
	for row: Array in PerfZones.TABLE:
		check(not names.has(row[1]) and not numbers.has(row[0]), "%s is there once" % row[1])
		names[row[1]] = true
		numbers[row[0]] = true
	check(numbers.size() == PerfZones.Id.size(), "every number has a name: %d of %d" % [numbers.size(), PerfZones.Id.size()])
	check(PerfZones.COUNTERS.size() == PerfZones.Count.PRIMITIVES + 1, "every counter too")
	if Native.is_available():
		var core: RefCounted = Native.make(&"NeonPerf")
		check(core.get_own_zones().size() > 20, "C++ has some of them")
		for entry: String in core.get_own_zones():
			check(PerfZones.Id.get(entry.get_slice("=", 0), -1) == entry.get_slice("=", 1).to_int(), "the same number in both: " + entry)


func test_switches_from_the_command_line() -> void:
	var before: int = Perf.switches
	var label: String = Perf.label
	Perf.switches = 0
	var unknown: PackedStringArray = Perf.read({"perf-levels": "detail,slow,nonsense", "perf-label": "laptop-battery", "perf-slow-ms": "25"})
	check(unknown == PackedStringArray(["nonsense"]), "says what there is not: %s" % [unknown])
	check(Perf.has(Perf.Switch.DETAIL) and Perf.has(Perf.Switch.SLOW) and not Perf.has(Perf.Switch.TRACE), "%s" % [Perf.get_switch_names()])
	check(Perf.label == "laptop-battery" and Perf.slow_frame_ms == 25.0, "label and limit")
	Perf.switches = 0
	Perf.read({"perf-trace": "5@20"})
	check(Perf.has(Perf.Switch.TRACE) and Perf.trace_sec == 5.0 and Perf.trace_from == 20.0, "a stretch for the trace")
	Perf.read({})
	Perf.switches = before
	Perf.label = label


func test_objects_made_are_counted() -> void:
	var before: int = PerfRecorder._count_made()
	var made: Array[RefCounted] = []
	for i: int in 1000:
		made.append(RefCounted.new())
	check_near(PerfRecorder._count_made() - before, 1001, 5, "objects made")


## Real time and real frames: whatever happens in a match, its parts come to the whole.
func test_in_a_match() -> void:
	Perf.prepare()
	var recorder: PerfRecorder = PerfRecorder.new()
	add_child(recorder)
	recorder.start(null)
	for i: int in 60:
		await get_tree().process_frame
	var tree: PerfTree = PerfTree.new(Perf.core)
	recorder.stop()
	check(not Perf.on and not Perf.recording and not Perf.counting and not Perf.asks and not Perf.deep, "nothing is measured afterwards")
	recorder.free()
	var sum: float = 0.0
	for row: Dictionary in tree.rows:
		if row.depth == 1:
			sum += row.share_frame
	check_near(sum, 1.0, 0.001, "shares of a frame")
	check(tree.rows.size() > 8, "there are zones: %d" % tree.rows.size())

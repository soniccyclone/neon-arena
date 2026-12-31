class_name PerfCosts
extends RefCounted
## What was counted, and what the measuring itself took.


## [{name, per_tick, mean, worst, per_sec}] by `PerfZones.COUNTERS`, without what never happened.
static func get_counters(tree: PerfTree, tick_rate: float) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var sums: PackedFloat64Array = Perf.core.get_counters()
	var seconds: float = maxf(0.001, tree.ticks / tick_rate)
	for i: int in PerfZones.COUNTERS.size():
		if sums[i * 2 + 1] <= 0.0:
			continue
		var per_tick: bool = PerfZones.COUNTERS[i][1]
		var all: int = tree.ticks if per_tick else tree.frames
		var looked_at: int = all if PerfZones.COUNTERS[i][2] else (tree.sampled_ticks if per_tick else tree.sampled_frames)
		var mean: float = sums[i * 2] / maxi(1, looked_at)
		rows.append({"name": PerfZones.COUNTERS[i][0], "per_tick": per_tick, "mean": mean, "worst": sums[i * 2 + 1], "per_sec": mean * all / seconds})
	return rows


## Zones by what an empty one took on this machine, in ticks and in frames. The marks are called by the engine, which takes some time too that is not in
## here: `tools/perf_overhead.gd` measures all of it, from outside.
static func get_overhead(tree: PerfTree, told: Dictionary) -> Dictionary:
	var native: Dictionary[int, bool] = {}
	for entry: String in Perf.core.get_own_zones():
		native[entry.get_slice("=", 1).to_int()] = true
	var ns: Array[float] = [0.0, 0.0]
	var zones: Array[float] = [0.0, 0.0]
	for row: Dictionary in tree.rows:
		if row.has("calls"):
			var timed: float = tree.sampled_ticks / maxf(1.0, tree.ticks) if row.of_tick else tree.sampled_frames / maxf(1.0, tree.frames)
			# Zones that were timed now and then cost now and then.
			var calls: float = row.calls * (1.0 if row.level == PerfZones.Level.MARK else timed)
			zones[int(row.of_tick)] += calls
			ns[int(row.of_tick)] += calls * (Perf.native_zone_ns if native.has(row.id) else Perf.script_zone_ns)
	var seconds: float = maxf(0.001, told.recorded_sec)
	var tick_ms: float = tree.find("frame/tick").get("ms", 0.0)
	return {"script_zone_ns": Perf.script_zone_ns, "native_zone_ns": Perf.native_zone_ns, "tick_zones": zones[1], "frame_zones": zones[0], "tick_usec": ns[1] * 0.001,
			"frame_usec": ns[0] * 0.001, "recorder_usec": tree.find("frame/measuring").get("ms", 0.0) * 1000.0, "helper_ms_per_sec": told.helper_sec * 1000.0 / seconds, "records_per_sec": told.records / seconds, "dropped": told.dropped, "cut_frames": told.gaps,
			"tick_share": ns[1] * 1e-6 / tick_ms if tick_ms > 0.0 else 0.0}

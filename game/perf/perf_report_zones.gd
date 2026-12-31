class_name PerfReportZones
extends RefCounted
## The parts of a performance report that come from the zones of `Perf`: the tree, the counts, what measuring took, and the slow frames.

const SLOW_SHOWN: int = 5
## Of a slow frame, zones under this many ms are left out.
const SLOW_LEAST_MS: float = 0.2


static func get_zone_lines(data: Dictionary) -> PackedStringArray:
	var lines: PackedStringArray = PerfTree.get_lines(data.zones)
	lines.append("")
	lines.append("  %-24s %.1f %% of a tick and %.1f %% of a frame are in no zone" % ["no name", 100.0 * data.tick_unnamed, 100.0 * data.frame_unnamed])
	lines.append("  %-24s zones in %d of %d ticks and %d of %d frames, the first two levels in all" % ["looked at", data.zone_scopes.sampled_ticks, data.zone_scopes.ticks,
			data.zone_scopes.sampled_frames, data.zone_scopes.frames])
	return lines


static func get_count_lines(data: Dictionary) -> PackedStringArray:
	var lines: PackedStringArray = ["  %-40s %10s %8s %10s" % ["", "average", "most", "a second"]]
	for per_tick: bool in [true, false]:
		for row: Dictionary in data.counters:
			if row.per_tick == per_tick:
				lines.append("  %-40s %10.2f %8.0f %10.0f" % [row.name + (", per tick" if per_tick else ", per frame"), row.mean, row.worst, row.per_sec])
	lines.append("  %-40s %10s %8s %10.0f" % ["objects of the engine made", "", "", data.objects_made_per_sec])
	lines.append("  %-40s %10.0f   %+d since the start" % ["objects of the engine there are", data.object_count, data.objects_grown])
	var askers: PackedStringArray = PerfTree.get_askers(data.zones)
	if not askers.is_empty():
		lines.append("  who asks the engine (per tick; by zone, by place in the code with the switch `queries`):")
		lines.append_array(askers)
	return lines


static func get_overhead_lines(data: Dictionary) -> PackedStringArray:
	var cost: Dictionary = data.overhead
	return ["  %-24s %s" % ["levels on", data.run.levels],
			"  %-24s %.0f ns in a script, %s" % ["an empty zone takes", cost.script_zone_ns, "%.0f ns in C++" % cost.native_zone_ns],
			"  %-24s %.1f zones and marks, %.1f us, %.2f %% of a tick" % ["in a tick", cost.tick_zones, cost.tick_usec, 100.0 * cost.tick_share],
			"  %-24s %.1f zones and marks, %.1f us" % ["in the rest of a frame", cost.frame_zones, cost.frame_usec],
			"  %-24s %.1f us a frame, the zone `measuring`" % ["ending a frame", cost.get("recorder_usec", 0.0)],
			"  %-24s %.1f ms of another core for every second of the match; %.0f records a second" % ["the helper thread", cost.helper_ms_per_sec, cost.records_per_sec],
			"  %-24s %s" % ["records dropped", "none" if cost.dropped == 0 else "%d, AND WITH THEM THE REST OF %d FRAMES: the helper did not get its turn" % [cost.dropped, cost.cut_frames]]]


static func get_slow_lines(data: Dictionary) -> PackedStringArray:
	if data.slow.is_empty():
		return ["  none" if "slow" in data.run.levels else "  not kept: the switch `slow` was off"]
	var lines: PackedStringArray = []
	for one: Dictionary in data.slow.slice(0, SLOW_SHOWN):
		lines.append("  at %.1f s: %.1f ms, longest tick %.1f ms, graphics card %s, %d draw calls. Just before: %s" % [one.at, one.ms, one.worst_tick_ms,
				"%.1f ms" % one.gpu if one.gpu > 0.0 else PerfHardware.NOT_AVAILABLE, one.draw_calls, PerfEvents.describe(one.bits, one.firsts)])
		for i: int in one.frames.size() - 1:
			var before: Dictionary = one.frames[i]
			lines.append("      %d before: %.1f ms, %d ticks" % [one.frames.size() - 1 - i, before.ms, before.ticks])
		for place: Dictionary in one.frames[-1].places:
			if place.ms >= SLOW_LEAST_MS:
				var most: String = ""
				if place.calls > 1:
					most = "%d times, longest %.2f ms%s" % [place.calls, place.longest, " (number %d)" % place.who if place.who > 0 else ""]
				lines.append("      %-44s %8.2f ms   %s" % ["  ".repeat(place.depth) + place.name, place.ms, most])
	if data.slow.size() > SLOW_SHOWN:
		lines.append("  and %d more in the .json" % (data.slow.size() - SLOW_SHOWN))
	return lines


## The places of one frame out of `NeonPerf.get_slow` as rows in the order of a tree, the dearest first. `nodes`: `get_nodes` of the same core.
static func to_tree(places: Array, nodes: Array) -> Array[Dictionary]:
	var names: PackedStringArray = PerfZones.get_names()
	var found: Dictionary[int, Dictionary] = {}
	var children: Dictionary[int, Array] = {}
	for place: Array in places:
		found[place[0]] = {"name": names[nodes[place[0]][0]], "ms": place[1] * 0.001, "calls": place[2], "longest": place[3] * 0.001, "who": place[4]}
		children.get_or_add(nodes[place[0]][1], []).append(place[0])
	var rows: Array[Dictionary] = []
	_walk(-1, 0, "", found, children, rows)
	return rows


static func _walk(parent: int, depth: int, path: String, found: Dictionary[int, Dictionary], children: Dictionary[int, Array], rows: Array[Dictionary]) -> void:
	var here: Array = children.get(parent, [])
	here.sort_custom(func(a: int, b: int) -> bool: return found[a].ms > found[b].ms)
	for at: int in here:
		var row: Dictionary = found[at]
		row["depth"] = depth
		row["path"] = path + row.name
		rows.append(row)
		_walk(at, depth + 1, row.path + "/", found, children, rows)

class_name PerfTree
extends RefCounted
## What `Perf.core` has added up, as rows for a report: a tree, the dearest first, in which every group has a line for what is in no zone. So the parts of a
## tick come to the tick, and the parts of a frame to the frame.

const NO_NAME: String = "no name"

## [{id, path, name, note, depth, of_tick, level, ms, p95, p99, worst, calls, share_tick, share_frame, asked}] Times in ms: per tick inside `frame/tick`, per
## frame elsewhere. share_tick is -1 outside ticks. asked: questions to the engine per tick or frame, by Kind. "no name" rows only have ms and shares.
var rows: Array[Dictionary] = []
## Shares, 0..1, of what is in no zone.
var tick_unnamed: float = 0.0
var frame_unnamed: float = 0.0
var ticks: int = 0
var frames: int = 0
## Ticks and frames in which zones were timed, and not only the marks.
var sampled_ticks: int = 0
var sampled_frames: int = 0

var _nodes: Array = []
var _children: Array[Array] = []
var _notes: Dictionary[int, String] = {}
var _levels: Dictionary[int, int] = {}
var _names: PackedStringArray = []
var _ticks_per_frame: float = 0.0
var _frame_ms: float = 0.0
var _tick_ms: float = 0.0


func _init(core: RefCounted) -> void:
	_nodes = core.get_nodes()
	var scopes: PackedInt64Array = core.get_scopes()
	ticks = scopes[PerfZones.Level.MARK]
	sampled_ticks = scopes[PerfZones.Level.ZONE]
	frames = scopes[4 + PerfZones.Level.MARK]
	sampled_frames = scopes[4 + PerfZones.Level.ZONE]
	_ticks_per_frame = float(ticks) / maxi(1, frames)
	_names = PerfZones.get_names()
	for row: Array in PerfZones.TABLE:
		_notes[row[0]] = row[5]
		_levels[row[0]] = row[2]
	for i: int in _nodes.size():
		_children.append([])
	for i: int in _nodes.size():
		if _nodes[i][1] >= 0:
			_children[_nodes[i][1]].append(i)
		if _nodes[i][0] == PerfZones.Id.TICK:
			_tick_ms = _get_ms(i)
	if not _nodes.is_empty():
		_frame_ms = _get_ms(0)
		_add(0, "", 0)


## Milliseconds per tick or frame.
func _get_ms(at: int) -> float:
	return _nodes[at][4] * 0.001 / maxi(1, _nodes[at][3])


## Milliseconds in the unit of its parent: a tick counts for the frame as often as there are ticks in one.
func _get_ms_for_parent(at: int) -> float:
	return _get_ms(at) * (_ticks_per_frame if _nodes[at][0] == PerfZones.Id.TICK else 1.0)


func _add(at: int, parent: String, depth: int) -> void:
	var node: Array = _nodes[at]
	var scopes: float = maxi(1, node[3])
	var ms: float = _get_ms(at)
	var path: String = parent + ("/" if not parent.is_empty() else "") + _names[node[0]]
	rows.append({"id": node[0], "path": path, "name": _names[node[0]], "note": _notes[node[0]], "depth": depth, "of_tick": node[2], "level": _levels[node[0]], "ms": ms,
			"p95": node[6] * 0.001, "p99": node[7] * 0.001, "worst": node[8] * 0.001, "calls": node[5] / scopes,
			"share_tick": _get_tick_share(ms, node[2]), "share_frame": _get_frame_share(ms, node[2]), "asked": _get_asked(node, scopes)})
	var children: Array = _children[at].filter(func(child: int) -> bool: return _nodes[child][5] > 0)
	children.sort_custom(func(a: int, b: int) -> bool: return _get_ms_for_parent(a) > _get_ms_for_parent(b))
	var own: float = ms
	for child: int in children:
		_add(child, path, depth + 1)
		own -= _get_ms_for_parent(child)
	if children.is_empty():
		return
	own = maxf(0.0, own)
	var is_group: bool = PerfZones.GROUPS.has(node[0])
	rows.append({"path": path + "/" + (NO_NAME if is_group else "itself"), "name": NO_NAME if is_group else "itself", "note": "", "depth": depth + 1, "of_tick": node[2],
			"level": _levels[node[0]], "ms": own, "share_tick": _get_tick_share(own, node[2]), "share_frame": _get_frame_share(own, node[2])})
	if is_group:
		frame_unnamed += _get_frame_share(own, node[2])
		if node[2]:
			tick_unnamed += _get_tick_share(own, true)


func _get_tick_share(ms: float, of_tick: bool) -> float:
	return ms / _tick_ms if of_tick and _tick_ms > 0.0 else (0.0 if of_tick else -1.0)


func _get_frame_share(ms: float, of_tick: bool) -> float:
	return ms * (_ticks_per_frame if of_tick else 1.0) / _frame_ms if _frame_ms > 0.0 else 0.0


static func _get_asked(node: Array, scopes: float) -> Array[float]:
	var asked: Array[float] = []
	for kind: int in 4:
		asked.append(node[9 + kind] / scopes)
	return asked


## The row with this path, or an empty one.
func find(path: String) -> Dictionary:
	for row: Dictionary in rows:
		if row.path == path:
			return row
	return {}


## Text, one line for each row that is worth it: `least` is the share of a frame below which a zone (never a mark) is left out, with what is in it.
static func get_lines(rows: Array, least: float = 0.0002) -> PackedStringArray:
	var lines: PackedStringArray = ["  %-34s %9s %9s %9s %9s %8s %6s %6s" % ["ms per tick (*) or per frame", "average", "95%", "99%", "worst", "times", "tick", "frame"]]
	var left_out: int = 0
	for row: Dictionary in rows:
		if row.share_frame < least and row.depth > 1 and not (row.level == PerfZones.Level.MARK and row.has("p95")):
			left_out += 1
			continue
		var label: String = "  ".repeat(row.depth) + row.name + (" *" if row.name == "tick" else "")
		var tick_share: String = "%5.1f%%" % (100.0 * row.share_tick) if row.share_tick >= 0.0 else ""
		if row.has("p95"):
			lines.append("  %-34s %9.4f %9.4f %9.4f %9.3f %8.1f %6s %5.1f%%" % [label, row.ms, row.p95, row.p99, row.worst, row.calls, tick_share, 100.0 * row.share_frame])
		else:
			lines.append("  %-34s %9.4f %9s %9s %9s %8s %6s %5.1f%%" % [label, row.ms, "", "", "", "", tick_share, 100.0 * row.share_frame])
	if left_out > 0:
		lines.append("  (%d lines under %.2f %% of a frame left out; the .json has them)" % [left_out, 100.0 * least])
	return lines


## Which zones ask the engine, by Kind, the busiest first: "bot/sense: 12.3 rays". Per tick, or per frame outside ticks.
static func get_askers(rows: Array) -> PackedStringArray:
	var lines: PackedStringArray = []
	for kind: int in 4:
		var askers: Array[Array] = []
		for row: Dictionary in rows:
			if row.has("asked") and row.asked[kind] >= 0.005:
				askers.append([row.asked[kind], "%s %.2f%s" % [row.path.trim_prefix("frame/tick/").trim_prefix("frame/"), row.asked[kind], "" if row.of_tick else " a frame"]])
		askers.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		if not askers.is_empty():
			lines.append("  %-24s %s" % [["body moves", "shape tests", "rays", "navigation"][kind], "   ".join(askers.slice(0, 8).map(func(a: Array) -> String: return a[1]))])
	return lines

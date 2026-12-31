class_name PerfLive
extends RefCounted
## The zones of the last moments, for the display on the screen: means that settle within a second, and the highest of the last two seconds.

## How fast a mean follows, per look.
const FOLLOW: float = 0.35
## Looks that a peak stays.
const PEAKS: int = 8
const TICK_GROUPS: Array[Array] = [["bots", [PerfZones.Id.T_BOTS]], ["characters, pickups", [PerfZones.Id.T_WORLD]],
		["physics engine", [PerfZones.Id.T_PHYSICS, PerfZones.Id.T_NAVIGATION]], ["net, sound, sparks", [PerfZones.Id.T_NET, PerfZones.Id.T_SEND, PerfZones.Id.T_POOLS]]]
const FRAME_GROUPS: Array[Array] = [["ticks", [PerfZones.Id.TICK]], ["player, HUD", [PerfZones.Id.PLAYER, PerfZones.Id.HUD]],
		["characters' looks", [PerfZones.Id.AVATARS, PerfZones.Id.ANIMATION]], ["poses, HUD drawing", [PerfZones.Id.DEFERRED, PerfZones.Id.SETTLE]],
		["effects, map, rest", [PerfZones.Id.EFFECTS, PerfZones.Id.OTHERS, PerfZones.Id.RECORDER, PerfZones.Id.OUTSIDE]], ["drawing", [PerfZones.Id.DRAW]]]


## One line of the display, in ms.
class Bar:
	var name: String
	var ms: float = 0.0
	var peak: float = 0.0
	## Not work: it is there to make up the whole.
	var idle: bool = false


## In ms per tick, and per frame. The parts add up; what is in no zone is a bar of its own and in none of the others.
var tick_bars: Array[Bar] = []
var frame_bars: Array[Bar] = []
var tick_ms: float = 0.0
var frame_ms: float = 0.0
## What this display itself takes in a frame.
var own_ms: float = 0.0

## [zone, parent, whether it is of a tick] by place.
var _nodes: Array[Array] = []
var _means: PackedFloat64Array = []
var _peaks: Array[PackedFloat64Array] = []
var _looks: int = 0
var _ticks_per_frame: float = 0.0
var _levels: PackedInt32Array = PerfZones.get_column(2, 0)
var _names: PackedStringArray = PerfZones.get_names()


func clear() -> void:
	_nodes.clear()
	_means.clear()
	_peaks.clear()
	_looks = 0


## A few times a second. The helper thread has laid it out; nothing new yet, nothing changes.
func look(core: RefCounted) -> void:
	var laid_out: Array = core.take_live()
	if laid_out.is_empty():
		return
	var told: PackedFloat64Array = laid_out[0]
	@warning_ignore("integer_division")
	var places: int = laid_out[1].size() / 3
	if places != _nodes.size(): # Seldom: only when a zone is met at a new place.
		_nodes.clear()
		for i: int in places:
			_nodes.append([laid_out[1][i * 3], laid_out[1][i * 3 + 1], laid_out[1][i * 3 + 2] != 0])
		_means.resize(places)
		while _peaks.size() < places:
			var peaks: PackedFloat64Array = []
			peaks.resize(PEAKS)
			_peaks.append(peaks)
	if told[4] <= 0.0:
		return
	_ticks_per_frame = told[0] / told[4] if _looks == 0 else lerpf(_ticks_per_frame, told[0] / told[4], FOLLOW)
	for i: int in places:
		var node: Array = _nodes[i]
		var scopes: float = told[(0 if node[2] else 4) + _levels[node[0]]]
		_peaks[i][_looks % PEAKS] = told[8 + i * 2 + 1] * 0.001
		if scopes > 0.0:
			var ms: float = told[8 + i * 2] * 0.001 / scopes
			_means[i] = ms if _looks == 0 else lerpf(_means[i], ms, FOLLOW)
	_looks += 1
	_sum_up()


func _sum_up() -> void:
	var own: PackedFloat64Array = _means.duplicate()
	var tick: int = -1
	own_ms = 0.0
	for i: int in _nodes.size():
		if _nodes[i][0] == PerfZones.Id.TICK:
			tick = i
		if _nodes[i][0] == PerfZones.Id.DISPLAY:
			own_ms += _means[i]
		if _nodes[i][1] >= 0:
			own[_nodes[i][1]] -= _means[i] * (_ticks_per_frame if _nodes[i][0] == PerfZones.Id.TICK else 1.0)
	frame_ms = _means[0]
	tick_ms = _means[tick] if tick >= 0 else 0.0
	tick_bars = _make_bars(TICK_GROUPS, tick, own)
	frame_bars = _make_bars(FRAME_GROUPS, 0, own)


## `own`: what each place took without what is inside it.
func _make_bars(groups: Array[Array], parent: int, own: PackedFloat64Array) -> Array[Bar]:
	var bars: Array[Bar] = []
	var no_name: Bar = Bar.new()
	no_name.name = PerfTree.NO_NAME
	var waiting: Bar = Bar.new()
	waiting.name = "waiting"
	waiting.idle = true
	for group: Array in groups:
		var bar: Bar = Bar.new()
		bar.name = group[0]
		bars.append(bar)
		for i: int in _nodes.size():
			if _nodes[i][1] == parent and parent >= 0 and group[1].has(_nodes[i][0]):
				bar.ms += _means[i] * (_ticks_per_frame if _nodes[i][0] == PerfZones.Id.TICK else 1.0)
				bar.peak += Array(_peaks[i]).max()
	for i: int in _nodes.size():
		var under: int = _find_group(groups, parent, i)
		if under < 0 and i != parent:
			continue
		if _nodes[i][0] == PerfZones.Id.WAITING:
			waiting.ms += _means[i]
			bars[under].ms -= _means[i]
			bars[under].peak = maxf(0.0, bars[under].peak - _means[i])
		elif PerfZones.GROUPS.has(_nodes[i][0]) and _has_children(i) and not (parent == 0 and _nodes[i][2]):
			var ms: float = maxf(0.0, own[i])
			no_name.ms += ms
			if under >= 0:
				bars[under].ms -= ms
	no_name.peak = no_name.ms
	bars.append(no_name)
	if parent == 0:
		waiting.peak = waiting.ms
		bars.append(waiting)
	for bar: Bar in bars:
		bar.ms = maxf(0.0, bar.ms)
	return bars


## Which of the groups a place is in, itself or under one of its places. -1: none.
func _find_group(groups: Array[Array], parent: int, at: int) -> int:
	while at >= 0 and _nodes[at][1] != parent:
		at = _nodes[at][1]
	if at < 0:
		return -1
	for i: int in groups.size():
		if groups[i][1].has(_nodes[at][0]):
			return i
	return -1


func _has_children(at: int) -> bool:
	for node: Array in _nodes:
		if node[1] == at:
			return true
	return false


## The dearest zones that are no mark, by what they take in a frame: "bots/bot/act 0.12".
func get_top(count: int) -> PackedStringArray:
	var found: Array[Array] = []
	for i: int in _nodes.size():
		if _levels[_nodes[i][0]] == PerfZones.Level.ZONE and _means[i] > 0.0:
			found.append([_means[i] * (_ticks_per_frame if _nodes[i][2] else 1.0), i])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var lines: PackedStringArray = []
	for one: Array in found.slice(0, count):
		var node: Array = _nodes[one[1]]
		lines.append("%s %.2f" % [_names[_nodes[node[1]][0]] + "/" + _names[node[0]], one[0]])
	return lines

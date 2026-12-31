class_name PerfCore
extends RefCounted
## `NeonPerf` (native/src/neon_perf.cpp) without the C++ library: the same tree and the same sums, slower, and without the ring: no slow frames, no table of
## frames, no trace. Change one, change the other. What is what is written in perf.gd and there.

const FRAME: int = 0
const TICK: int = 1
const KINDS: int = 4
const BUCKETS: int = 416


class Place:
	var zone: int
	var parent: int
	var of_tick: bool
	var open_usec: float = 0.0
	var open_calls: int = 0
	var total: float = 0.0
	var calls: int = 0
	var worst: float = 0.0
	var hits: int = 0
	var asked: PackedInt64Array = [0, 0, 0, 0]
	var buckets: PackedInt32Array = []
	var live: float = 0.0
	var live_peak: float = 0.0
	var children: Dictionary[int, int] = {}


var _names: PackedStringArray = []
var _levels: PackedInt32Array = []
var _kinds: PackedInt32Array = []
var _channels: PackedInt32Array = []
var _counter_is_tick: PackedInt32Array = []
var _channel_ms: PackedFloat64Array = []

var _running: bool = false
## A frame has just begun: its first mark goes back to there, because closing the last one took this script a while.
var _fresh: bool = false
var _counted: Array[bool] = [true, false, false, false]
var _frame_counted: Array[bool] = [true, false, false, false]
var _clock: float = -1.0
var _origin: float = 0.0
var _stack: PackedInt32Array = []
var _began: PackedFloat64Array = []
var _places: Array[Place] = []
## Places with time in the frame and in the tick that runs.
var _touched: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
var _ticks: PackedInt64Array = [0, 0, 0, 0]
var _frames: PackedInt64Array = [0, 0, 0, 0]
var _live_scopes: PackedInt64Array = [0, 0, 0, 0, 0, 0, 0, 0]
var _open_counts: PackedInt64Array = []
var _totals: PackedFloat64Array = []
var _script_zones: int = 0
var _marks: int = 0


func setup(names: PackedStringArray, levels: PackedInt32Array, kinds: PackedInt32Array, channels: PackedInt32Array, counter_is_tick: PackedInt32Array) -> void:
	_names = names
	_levels = levels
	_kinds = kinds
	_channels = channels
	_counter_is_tick = counter_is_tick
	_channel_ms.resize(Array(channels).max() + 1)
	_open_counts.resize(counter_is_tick.size())
	_totals.resize(counter_is_tick.size() * 2)
	stop()


func set_switches(_switches: int, _frame_limit_ms: float, _tick_limit_ms: float) -> void:
	pass


func start() -> void:
	_places.clear()
	_stack.clear()
	_began.clear()
	for list: int in 2:
		_touched[list].clear()
	_live_scopes.fill(0)
	_open_counts.fill(0)
	_channel_ms.fill(0.0)
	clear_stats()
	_origin = _read_clock()
	_running = true
	_fresh = false
	_open(FRAME, _origin)


func stop() -> void:
	_running = false
	set_sampled(false, false, false)
	_stack.clear()
	_began.clear()


func clear_stats() -> void:
	for place: Place in _places:
		place.total = 0.0
		place.calls = 0
		place.worst = 0.0
		place.hits = 0
		place.asked.fill(0)
		place.buckets.fill(0)
	_ticks.fill(0)
	_frames.fill(0)
	_totals.fill(0.0)
	_script_zones = 0
	_marks = 0


func set_sampled(on: bool, deep: bool, asks: bool) -> void:
	_counted = [true, on, deep, asks]
	if _stack.size() < 2 or _places[_stack[1]].zone != TICK:
		_frame_counted = [true, on, deep, asks]


func enter(zone: int) -> void:
	_script_zones += 1
	_open(zone, _read_clock())


func enter_for(zone: int, _who: int) -> void:
	enter(zone)


func leave() -> void:
	if not _stack.is_empty() and _levels[_places[_stack[-1]].zone] != PerfZones.Level.MARK:
		_close(_read_clock())


func ask(zone: int) -> void:
	if _stack.is_empty():
		return
	var place: Place = _places[_stack[-1]]
	var kind: int = _kinds[zone] - 1
	_open_counts[kind if place.of_tick else KINDS + kind] += 1
	if _counted[1]:
		place.asked[kind] += 1
	if _counted[3]:
		enter(zone)


func count(counter: int, amount: int) -> void:
	_open_counts[counter] += amount


func cut(depth: int, zone: int) -> void:
	if not _running or _stack.size() < depth:
		return
	var now: float = _began[0] if _fresh else _read_clock()
	_fresh = false
	_marks += 1
	while _stack.size() > depth:
		_close(now)
	_open(zone, now)


func begin_tick(zone: int) -> void:
	if _running:
		cut(1, TICK)
		_open(zone, _began[-1])


func end_tick() -> void:
	var now: float = _read_clock()
	while _stack.size() > 1:
		_close(now)


func end_frame(drop: bool) -> PackedFloat64Array:
	if not _running:
		return _channel_ms.duplicate()
	var now: float = _read_clock()
	_marks += 1
	while not _stack.is_empty():
		_close(now)
	if drop:
		for i: int in _touched[0]:
			_places[i].open_usec = 0.0
			_places[i].open_calls = 0
		_touched[0].clear()
	else:
		_settle(false)
		for level: int in 4:
			_frames[level] += int(_frame_counted[level])
			_live_scopes[4 + level] += int(_frame_counted[level])
	var told: PackedFloat64Array = _channel_ms.duplicate()
	_channel_ms.fill(0.0)
	_open(FRAME, now)
	_fresh = true
	return told


func put(parent_zone: int, zone: int, usec: float) -> void:
	if _running and usec > 0.0:
		_add(_find(_find(0, parent_zone), zone), usec)


## How long a thread has really worked only C++ can ask.
func work_from_here() -> void:
	pass


func waited(_parent_zone: int, _zone: int) -> void:
	pass


func end_trace() -> void:
	pass


func take_slow() -> int:
	return -1


func get_now() -> float:
	return _read_clock() - _origin


func set_clock(ns: int) -> void:
	_clock = ns * 0.001 if ns >= 0 else -1.0


# --- Numbers ------------------------------------------------------------------------------------

func get_nodes() -> Array:
	var rows: Array = []
	for place: Place in _places:
		var scopes: int = (_ticks if place.of_tick else _frames)[_levels[place.zone]]
		var row: Array = [place.zone, place.parent, place.of_tick, scopes, place.total, place.calls, _get_percentile(place, 0.95, scopes),
				_get_percentile(place, 0.99, scopes), place.worst]
		row.append_array(Array(place.asked))
		rows.append(row)
	return rows


func get_scopes() -> PackedInt64Array:
	return _ticks + _frames


func get_counters() -> PackedFloat64Array:
	return _totals.duplicate()


func take_live() -> PackedFloat64Array:
	var all: PackedFloat64Array = PackedFloat64Array(Array(_live_scopes))
	_live_scopes.fill(0)
	for place: Place in _places:
		all.append(place.live)
		all.append(place.live_peak)
		place.live = 0.0
		place.live_peak = 0.0
	return all


func get_costs() -> PackedFloat64Array:
	return [0.0, _script_zones, _marks]


# --- Internals ----------------------------------------------------------------------------------

func _read_clock() -> float:
	return _clock if _clock >= 0.0 else float(Time.get_ticks_usec())


func _find(parent: int, zone: int) -> int:
	if parent >= 0 and _places[parent].children.has(zone):
		return _places[parent].children[zone]
	var place: Place = Place.new()
	place.zone = zone
	place.parent = parent
	place.of_tick = zone == TICK or (parent >= 0 and _places[parent].of_tick)
	place.buckets.resize(BUCKETS)
	_places.append(place)
	if parent >= 0:
		_places[parent].children[zone] = _places.size() - 1
	return _places.size() - 1


func _open(zone: int, now: float) -> void:
	_stack.append((0 if not _places.is_empty() else _find(-1, FRAME)) if _stack.is_empty() else _find(_stack[-1], zone))
	_began.append(now)


func _close(now: float) -> void:
	var at: int = _stack[-1]
	_add(at, now - _began[-1])
	_stack.resize(_stack.size() - 1)
	_began.resize(_began.size() - 1)
	if _places[at].zone == TICK:
		_settle(true)
		for level: int in 4:
			_ticks[level] += int(_counted[level])
			_live_scopes[level] += int(_counted[level])


func _add(at: int, usec: float) -> void:
	var place: Place = _places[at]
	if place.open_calls == 0:
		_touched[int(place.of_tick)].append(at)
	place.open_calls += 1
	place.open_usec += usec


func _settle(of_tick: bool) -> void:
	var list: int = int(of_tick)
	for at: int in _touched[list]:
		var place: Place = _places[at]
		place.total += place.open_usec
		place.calls += place.open_calls
		place.worst = maxf(place.worst, place.open_usec)
		place.hits += 1
		place.live += place.open_usec
		place.live_peak = maxf(place.live_peak, place.open_usec)
		place.buckets[_get_bucket(roundi(place.open_usec * 1000.0))] += 1
		if _channels[place.zone] >= 0:
			_channel_ms[_channels[place.zone]] += place.open_usec * 0.001
		place.open_usec = 0.0
		place.open_calls = 0
	_touched[list].clear()
	for i: int in _open_counts.size():
		if _counter_is_tick[i] == list:
			_totals[i * 2] += _open_counts[i]
			_totals[i * 2 + 1] = maxf(_totals[i * 2 + 1], _open_counts[i])
			_open_counts[i] = 0


static func _get_bucket(ns: int) -> int:
	if ns < 16:
		return maxi(ns, 0)
	var power: int = 0
	while ns >> (power + 5) > 0:
		power += 1
	return mini(BUCKETS - 1, (power + 1) * 16 + ((ns >> power) & 15))


static func _get_middle(bucket: int) -> float:
	@warning_ignore("integer_division")
	return float(bucket) if bucket < 16 else (16.5 + bucket % 16) * (1 << (bucket / 16 - 1))


func _get_percentile(place: Place, share: float, scopes: int) -> float:
	var wanted: int = maxi(1, ceili(scopes * share - 0.000001))
	var seen: int = scopes - place.hits
	if seen >= wanted:
		return 0.0
	for i: int in BUCKETS:
		seen += place.buckets[i]
		if seen >= wanted:
			return minf(_get_middle(i) * 0.001, place.worst)
	return place.worst

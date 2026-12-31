class_name FpsWindow
extends RefCounted
## The frame times of the last `SPAN_MS`, for the 1 % low of the FPS counter (`PerfOverlay`). Adding a frame allocates nothing.

const SPAN_MS: float = 5000.0
## Enough for 3000 frames a second; faster than that, the window covers less time.
const CAPACITY: int = 16384
const LOW_SHARE: float = 0.01

var count: int = 0
var _times: PackedFloat64Array = []
## Where the next frame goes.
var _next: int = 0
var _sum: float = 0.0


func _init() -> void:
	_times.resize(CAPACITY)


func clear() -> void:
	count = 0
	_next = 0
	_sum = 0.0


## The oldest frames go as soon as the others fill the span without them.
func add(ms: float) -> void:
	if count == CAPACITY:
		_drop_oldest()
	_times[_next] = ms
	_next = (_next + 1) % CAPACITY
	count += 1
	_sum += ms
	while count > 1 and _sum - _times[_first()] >= SPAN_MS:
		_drop_oldest()


## The frame rate of the slowest 1 % of the frames held (their mean time, at least one frame), as in the performance report. 0 = no frames.
## It sorts a copy, so ask a few times a second and no more.
func get_low_fps() -> float:
	if count == 0:
		return 0.0
	var first: int = _first()
	var held: PackedFloat64Array = _times.slice(first, mini(first + count, CAPACITY))
	if first + count > CAPACITY:
		held.append_array(_times.slice(0, first + count - CAPACITY))
	held.sort()
	var wanted: int = maxi(1, int(count * LOW_SHARE))
	var slowest: float = 0.0
	for i: int in wanted:
		slowest += held[count - 1 - i]
	return 1000.0 * wanted / slowest if slowest > 0.0 else 0.0


func _first() -> int:
	return (_next - count + CAPACITY) % CAPACITY


func _drop_oldest() -> void:
	_sum -= _times[_first()]
	count -= 1

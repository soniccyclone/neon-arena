class_name PerfStats
extends RefCounted
## Sums and histograms of several numbers per frame (milliseconds). Everything is reserved when it is made: adding a frame allocates
## nothing, however long the match. A percentile is exact to the width of a bucket: 0.05 ms below 50 ms, 1 ms above.

const FINE_MS: float = 50.0
const FINE_PER_MS: float = 20.0
const FINE_BUCKETS: int = 1000
const COARSE_BUCKETS: int = 1000
const BUCKETS: int = FINE_BUCKETS + COARSE_BUCKETS

var frames: int = 0
var _channels: int
var _counts: PackedInt32Array = []
var _sums: PackedFloat64Array = []
var _worst: PackedFloat64Array = []


func _init(channels: int) -> void:
	_channels = channels
	_counts.resize(channels * BUCKETS)
	_sums.resize(channels)
	_worst.resize(channels)


## What `NeonPerfTally` has counted, in the same buckets: [frames, counts, sums, worst].
static func from_table(channels: int, table: Array) -> PerfStats:
	var stats: PerfStats = PerfStats.new(0)
	stats._channels = channels
	stats.frames = table[0]
	stats._counts = table[1]
	stats._sums = table[2]
	stats._worst = table[3]
	return stats


func to_table() -> Array:
	return [frames, _counts, _sums, _worst]


func clear() -> void:
	frames = 0
	_counts.fill(0)
	_sums.fill(0.0)
	_worst.fill(0.0)


## One frame: a value for each channel.
func add(values: PackedFloat64Array) -> void:
	frames += 1
	for i: int in _channels:
		var ms: float = values[i]
		_sums[i] += ms
		if ms > _worst[i]:
			_worst[i] = ms
		var bucket: int = int(ms * FINE_PER_MS) if ms < FINE_MS else mini(FINE_BUCKETS + int(ms - FINE_MS), BUCKETS - 1)
		_counts[i * BUCKETS + maxi(bucket, 0)] += 1


func get_sum(channel: int) -> float:
	return _sums[channel]


func get_mean(channel: int) -> float:
	return _sums[channel] / frames if frames > 0 else 0.0


func get_worst(channel: int) -> float:
	return _worst[channel]


## The time that `share` (0..1) of the frames stay within.
func get_percentile(channel: int, share: float) -> float:
	var wanted: int = maxi(1, ceili(frames * share))
	var seen: int = 0
	for bucket: int in BUCKETS:
		seen += _counts[channel * BUCKETS + bucket]
		if seen >= wanted:
			return minf(_middle_of(bucket), _worst[channel])
	return _worst[channel]


## Average of the slowest `share` of the frames, at least one.
func get_slowest_mean(channel: int, share: float) -> float:
	if frames == 0:
		return 0.0
	var wanted: int = maxi(1, int(frames * share))
	var left: int = wanted
	var sum: float = 0.0
	for bucket: int in range(BUCKETS - 1, -1, -1):
		var taken: int = mini(left, _counts[channel * BUCKETS + bucket])
		sum += taken * minf(_middle_of(bucket), _worst[channel])
		left -= taken
		if left == 0:
			break
	return sum / wanted


## Frames that took longer than this.
func count_above(channel: int, ms: float) -> int:
	var count: int = 0
	for bucket: int in BUCKETS:
		if _middle_of(bucket) > ms:
			count += _counts[channel * BUCKETS + bucket]
	return count


static func _middle_of(bucket: int) -> float:
	return (bucket + 0.5) / FINE_PER_MS if bucket < FINE_BUCKETS else FINE_MS + bucket - FINE_BUCKETS + 0.5

class_name PerfBasic
extends RefCounted
## The little that can be measured in a build without the instrumentation: how long each frame took, how many ticks were in it, and what the engine says about
## drawing. One look at the clock a frame, and only while somebody asked for a report. `get_match` has the shape of `NeonPerf.get_match`, with nothing in what is
## not known here.

var _viewport: RID
var _banks: Array[PerfStats] = [PerfStats.new(PerfRecorder.CHANNELS), PerfStats.new(PerfRecorder.CHANNELS)]
var _values: PackedFloat64Array = []
var _steps: PackedInt32Array = []
var _ticks: PackedInt32Array = [0, 0]
var _view_sums: PackedFloat64Array = [0.0, 0.0, 0.0]
var _view_peaks: PackedFloat64Array = [0.0, 0.0, 0.0]
var _paused: int = 0
var _drawn: int = 0
var _max_step_hits: int = 0
var _seconds: float = 0.0
## 0: the frame before does not count.
var _looked_usec: int = 0
var _ticks_before: int = 0
var _drawn_before: int = 0


func _init(viewport: RID) -> void:
	_viewport = viewport
	_values.resize(PerfRecorder.CHANNELS)
	_steps.resize(PerfRecorder.MAX_STEPS + 1)


## The frame that ends now. Returns its milliseconds, 0 if it does not count.
func add_frame(paused: bool, opening: bool) -> float:
	var now: int = Time.get_ticks_usec()
	var ticks: int = Engine.get_physics_frames() - _ticks_before
	var drawn: int = Engine.get_frames_drawn()
	var ms: float = (now - _looked_usec) * 0.001 if _looked_usec > 0 and not paused else 0.0
	if ms > 0.0:
		var bank: int = 0 if opening else 1
		_values[PerfRecorder.Channel.FRAME] = ms
		_values[PerfRecorder.Channel.DRAW_SETUP] = RenderingServer.get_frame_setup_time_cpu()
		_values[PerfRecorder.Channel.DRAW_CPU] = RenderingServer.viewport_get_measured_render_time_cpu(_viewport)
		_values[PerfRecorder.Channel.GPU] = RenderingServer.viewport_get_measured_render_time_gpu(_viewport)
		_banks[bank].add(_values)
		_ticks[bank] += ticks
		_steps[mini(ticks, PerfRecorder.MAX_STEPS)] += 1
		_max_step_hits += int(ticks >= Engine.max_physics_steps_per_frame)
		_drawn += int(drawn > _drawn_before and DisplayServer.get_name() != "headless")
		_seconds += ms * 0.001
		for i: int in 3:
			var seen: float = Performance.get_monitor([Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME, Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME,
					Performance.RENDER_TOTAL_OBJECTS_IN_FRAME][i])
			_view_sums[i] += seen
			_view_peaks[i] = maxf(_view_peaks[i], seen)
	_paused += int(paused)
	_looked_usec = 0 if paused else now
	_ticks_before = Engine.get_physics_frames()
	_drawn_before = drawn
	return ms


func get_match() -> Dictionary:
	var nothing: PackedFloat64Array = []
	nothing.resize(maxi(PerfRecorder.LOAD_ROWS * 3, PerfRecorder.KEPT[1] * PerfRecorder.MOMENT_FIELDS.size()))
	return {"banks": _banks.map(func(bank: PerfStats) -> Array: return bank.to_table()), "moments": [nothing, nothing], "recorded_sec": _seconds, "paused_frames": _paused,
			"unfocused_frames": 0, "unwatched_frames": 0, "drawn_frames": _drawn, "max_step_hits": _max_step_hits, "step_counts": _steps, "tick_counts": _ticks,
			"load_frames": PackedInt32Array(Array(nothing)), "load_sums": nothing, "slices": _get_no_slices(), "view_sums": _view_sums, "view_peaks": _view_peaks,
			"clock": nothing, "clock_samples": 0, "plugged": PackedInt32Array()}


static func _get_no_slices() -> PackedFloat64Array:
	var slices: PackedFloat64Array = []
	slices.resize(PerfRecorder.MAX_SLICES * PerfRecorder.SLICE_FIELDS.size())
	return slices

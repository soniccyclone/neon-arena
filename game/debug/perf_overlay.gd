class_name PerfOverlay
extends CanvasLayer
## What can be read off the running game at the left edge, during a match, in the sandbox and in a net match:
## - the FPS counter in the top left corner (`UserSettings.fps_counter`, `fps 1` in the console or `--fps`): the frame rate over the last
##   half second and the 1 % low of the last 5 s (`FpsWindow`);
## - live numbers, in levels (`UserSettings.perf_overlay`, `perf 0..3` or `--perf-overlay=N`): 1 a few lines and the dearest zones; 2 also a bar for each
##   group against its budget (`PerfPanel`); 3 also the strip of the last frames. With the counter on they are under it.
## The live numbers are those of the `PerfRecorder`, which runs while they are on, as its helper thread lays them out (`NeonPerf.take_frames`, `take_live`): a few
## milliseconds old, and nobody waits for them. The counter does without all that: it looks at the clock once a frame. In a build without the instrumentation
## the live numbers are the time of a frame and a line that says so.
## What this display takes itself is in its last line.

const INTERVAL_SEC: float = 0.25
const COUNTER_INTERVAL_MS: float = 500.0
const FONT_SIZE: int = 15
const COUNTER_PLACE: Vector2 = Vector2(16, 10)
const LEVELS: int = 3
const LEVEL_NAMES: Array[String] = ["OFF", "NUMBERS", "BARS", "BARS, GRAPH"]
## Zones listed at each level. With the bars there is less room above the health panel.
const TOP: Array[int] = [0, 8, 6, 6]
## The live numbers without the counter.
const PLACE: Vector2 = Vector2(16, 80)
const SHOWN: Array[Array] = [["scripts", [PerfRecorder.Channel.OWN_SCRIPTS, PerfRecorder.Channel.OTHER_SCRIPTS, PerfRecorder.Channel.DEFERRED]],
		["ticks", [PerfRecorder.Channel.PHYSICS]], ["draw", [PerfRecorder.Channel.DRAW]], ["gpu", [PerfRecorder.Channel.GPU]]]

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

var _recorder: PerfRecorder
var _counter: Label = Label.new()
var _label: Label = Label.new()
var _live: PerfLive = PerfLive.new()
var _panel: PerfPanel = PerfPanel.new(_live)
var _level: int = 0
var _next: float = 0.0
var _sums: PackedFloat64Array = []
var _frames: int = 0
var _window: FpsWindow = FpsWindow.new()
## A match was being recorded when we last looked.
var _recording: bool = false
var in_match: bool = false
## When the counter looked last, 0 = not in the frame before.
var _looked_usec: int = 0
var _span_ms: float = 0.0
var _span_frames: int = 0
## [frame rate, 1 % low] as written.
var _written: Vector2i = -Vector2i.ONE


func _init(recorder: PerfRecorder) -> void:
	_recorder = recorder
	layer = 7 # Over the HUD, under the menus.


func _ready() -> void:
	for label: Label in [_counter, _label]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_override("font", HudStyle.FONT)
		label.add_theme_font_size_override("font_size", FONT_SIZE)
		label.add_theme_color_override("font_color", HudStyle.TEXT)
		label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		label.add_theme_constant_override("outline_size", 4)
		label.visible = false
		add_child(label)
	_counter.name = "FpsCounter"
	_label.name = "LiveNumbers"
	_counter.position = COUNTER_PLACE
	_sums.resize(PerfRecorder.CHANNELS)
	_panel.name = "Budget"
	_panel.visible = false
	add_child(_panel)


func _exit_tree() -> void:
	HudStyle.corner_taken = 0.0


## What is wanted now, 0..LEVELS.
static func get_level() -> int:
	if CmdArgs.extra.has("perf-overlay"):
		var asked: String = CmdArgs.extra["perf-overlay"]
		return clampi(asked.to_int(), 0, LEVELS) if asked.is_valid_int() else 1
	return clampi(UserSettings.perf_overlay, 0, LEVELS)


func _process(delta: float) -> void:
	if perf_on: perf_core.enter(PerfZones.Id.DISPLAY)
	_update(delta)
	if perf_on: perf_core.leave()


func _update(delta: float) -> void:
	var counter: bool = in_match and (UserSettings.fps_counter or CmdArgs.extra.has("fps"))
	var recording: bool = _recorder.recording and not _recorder.is_basic
	var level: int = get_level() if recording or (in_match and not Perf.is_available()) else 0
	visible = counter or level > 0
	if counter != _counter.visible or level != _level:
		_show(counter, level)
	if not visible:
		HudStyle.corner_taken = 0.0
		_looked_usec = 0
		return
	_look_at_clock(counter, level > 0 and not recording)
	if recording and not _recording: # Another match.
		_live.clear()
		_panel.clear()
	_recording = recording
	if level > 0 and recording:
		_take_frames(level >= 3)
	if level > 0:
		_add_live(delta)
	HudStyle.corner_taken = 0.0
	if counter: # Without it the corner itself is free: `PLACE`.
		var last: Control = _panel if _panel.visible else (_label if level > 0 else _counter)
		HudStyle.corner_taken = last.position.y + last.get_combined_minimum_size().y if last is Label else last.position.y + last.size.y


## One look a frame. Paused ones do not count. `alone`: there is nothing else to tell how long a frame is.
func _look_at_clock(counter: bool, alone: bool) -> void:
	if not counter and not alone:
		_looked_usec = 0
		return
	var now: int = Time.get_ticks_usec()
	if get_tree().paused:
		now = 0
	elif _looked_usec > 0:
		var ms: float = (now - _looked_usec) * 0.001
		if counter:
			count_frame(ms)
		if alone:
			_sums[PerfRecorder.Channel.FRAME] += ms
			_frames += 1
	_looked_usec = now


## What has been recorded since the last look.
func _take_frames(strip: bool) -> void:
	var told: PackedFloat64Array = Perf.core.take_frames()
	for at: int in range(0, told.size(), PerfRecorder.CHANNELS):
		for channel: int in PerfRecorder.CHANNELS:
			_sums[channel] += told[at + channel]
		_frames += 1
		if strip:
			_panel.add_frame(told[at + PerfRecorder.Channel.FRAME], told[at + PerfRecorder.Channel.PHYSICS])
	if strip and not told.is_empty():
		_panel.queue_redraw()


## Starts afresh with what is on now.
func _show(counter: bool, level: int) -> void:
	if Perf.core != null:
		Perf.core.set_shown(level > 0)
	if counter and not _counter.visible:
		_window.clear()
		_span_ms = 0.0
		_span_frames = 0
		_written = -Vector2i.ONE
		_counter.text = "-- fps"
	_counter.visible = counter
	if level > 0 and _level == 0:
		_live.clear()
		_panel.clear()
	_level = level
	_label.visible = level > 0
	_panel.visible = level >= 2 and Perf.is_available()
	_panel.level = level
	var rate: float = PerfHardware.get_refresh_rate()
	_panel.frame_budget = 1000.0 / (rate if rate > 0.0 else 60.0)
	_label.position = COUNTER_PLACE + Vector2(0, _counter.get_minimum_size().y) if counter else PLACE
	_label.text = ""
	_next = 0.0
	_sums.fill(0.0)
	_frames = 0


## One frame of this many milliseconds. The text changes at most every half second, and only if a number has.
func count_frame(ms: float) -> void:
	_window.add(ms)
	_span_ms += ms
	_span_frames += 1
	if _span_ms < COUNTER_INTERVAL_MS:
		return
	var now: Vector2i = Vector2i(roundi(1000.0 * _span_frames / _span_ms), roundi(_window.get_low_fps()))
	_span_ms = 0.0
	_span_frames = 0
	if now != _written:
		_written = now
		_counter.text = get_counter_text(now.x, now.y)


static func get_counter_text(fps: int, low: int) -> String:
	return "%d fps   1%% low %d" % [fps, low]


func _add_live(delta: float) -> void:
	_next -= delta
	if _next > 0.0 or _frames == 0:
		return
	_next = INTERVAL_SEC
	_label.text = get_text(_sums, _frames, not _counter.visible)
	if _panel.visible: # The bars say the rest.
		_label.text = _label.text.get_slice("\n", 0)
	if not Perf.is_available():
		_label.text += "\n" + Perf.why_not()
	elif Perf.recording:
		_live.look(Perf.core)
		for line: String in _live.get_top(TOP[_level]):
			_label.text += "\n" + line
		_label.text += "\nthis display %.2f" % _live.own_ms
		if Perf.core.get_dropped() > 0:
			_label.text += "\n%d records dropped" % Perf.core.get_dropped()
	if _panel.visible:
		_panel.gpu_ms = _sums[PerfRecorder.Channel.GPU] / maxi(1, _frames)
		_panel.position = _label.position + Vector2(-4.0, _label.get_minimum_size().y + 6.0)
		_panel.size = _panel.get_wanted_size()
		_panel.queue_redraw()
	_sums.fill(0.0)
	_frames = 0


## `with_rate`: the first line gives the frame rate too, not under the counter, which has it.
static func get_text(sums: PackedFloat64Array, frames: int, with_rate: bool = true) -> String:
	var frame: float = sums[PerfRecorder.Channel.FRAME] / maxi(1, frames)
	var lines: PackedStringArray = ["%.0f fps   %.1f ms" % [1000.0 / maxf(0.001, frame), frame] if with_rate else "frame %.1f ms" % frame]
	for row: Array in SHOWN:
		var ms: float = 0.0
		for channel: int in row[1]:
			ms += sums[channel] / maxi(1, frames)
		if ms > 0.0:
			lines.append("%s %.1f" % [row[0], ms])
	return "\n".join(lines)

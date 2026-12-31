class_name PerfOverlay
extends CanvasLayer
## What can be read off the running game at the left edge, during a match, in the sandbox and in a net match:
## - the FPS counter in the top left corner (`UserSettings.fps_counter`, `fps 1` in the console or `--fps`): the frame rate over the last
##   half second and the 1 % low of the last 5 s (`FpsWindow`);
## - live numbers, in levels (`UserSettings.perf_overlay`, `perf 0..3` or `--perf-overlay=N`): 1 a few lines and the dearest zones; 2 also a bar for each
##   group against its budget (`PerfPanel`); 3 also the strip of the last frames. With the counter on they are under it.
## Both take their numbers from the `PerfRecorder`. What this display takes itself is in its last line.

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
## Frames recorded when we last looked: a paused frame is not recorded, and `values` still holds the one before.
var _recorded: int = 0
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
	if Perf.on: Perf.core.enter(PerfZones.Id.DISPLAY)
	_update(delta)
	if Perf.on: Perf.core.leave()


func _update(delta: float) -> void:
	var counter: bool = _recorder.recording and (UserSettings.fps_counter or CmdArgs.extra.has("fps"))
	var level: int = get_level() if _recorder.recording else 0
	visible = counter or level > 0
	if counter != _counter.visible or level != _level:
		_show(counter, level)
	if not visible:
		HudStyle.corner_taken = 0.0
		return
	var fresh: bool = _get_recorded() != _recorded
	if fresh:
		if _get_recorded() < _recorded: # Another match.
			_window.clear()
			_live.clear()
			_panel.clear()
			_span_ms = 0.0
			_span_frames = 0
		_recorded = _get_recorded()
		if counter and _recorded > 0:
			count_frame(_recorder.values[PerfRecorder.Channel.FRAME])
		if level >= 3:
			_panel.add_frame(_recorder.values[PerfRecorder.Channel.FRAME], _recorder.values[PerfRecorder.Channel.PHYSICS])
			_panel.queue_redraw()
	if level > 0:
		_add_live(delta)
	HudStyle.corner_taken = 0.0
	if counter: # Without it the corner itself is free: `PLACE`.
		var last: Control = _panel if level >= 2 else (_label if level > 0 else _counter)
		HudStyle.corner_taken = last.position.y + last.get_combined_minimum_size().y if last is Label else last.position.y + last.size.y


## Starts afresh with what is on now.
func _show(counter: bool, level: int) -> void:
	_recorded = _get_recorded()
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
	_panel.visible = level >= 2
	_panel.level = level
	var rate: float = PerfHardware.get_refresh_rate()
	_panel.frame_budget = 1000.0 / (rate if rate > 0.0 else 60.0)
	_label.position = COUNTER_PLACE + Vector2(0, _counter.get_minimum_size().y) if counter else PLACE
	_label.text = ""
	_next = 0.0
	_sums.fill(0.0)
	_frames = 0


func _get_recorded() -> int:
	return _recorder.recorded_frames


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
	for channel: int in PerfRecorder.CHANNELS:
		_sums[channel] += _recorder.values[channel]
	_frames += 1
	_next -= delta
	if _next > 0.0:
		return
	_next = INTERVAL_SEC
	_label.text = get_text(_sums, _frames, not _counter.visible)
	if _level >= 2: # The bars say the rest.
		_label.text = _label.text.get_slice("\n", 0)
	if Perf.recording:
		_live.look(Perf.core)
		for line: String in _live.get_top(TOP[_level]):
			_label.text += "\n" + line
		_label.text += "\nthis display %.2f" % _live.own_ms
	if _level >= 2:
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

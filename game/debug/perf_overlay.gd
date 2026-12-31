class_name PerfOverlay
extends CanvasLayer
## What can be read off the running game at the left edge, during a match, in the sandbox and in a net match:
## - the FPS counter in the top left corner (`UserSettings.fps_counter`, `fps 1` in the console or `--fps`): the frame rate over the last
##   half second and the 1 % low of the last 5 s (`FpsWindow`);
## - a few live numbers (`UserSettings.perf_overlay`, `perf 1` or `--perf-overlay`). With the counter on they are the lines under it.
## Both take their frame times from the `PerfRecorder`.

const INTERVAL_SEC: float = 0.25
const COUNTER_INTERVAL_MS: float = 500.0
const FONT_SIZE: int = 15
const COUNTER_PLACE: Vector2 = Vector2(16, 10)
## The live numbers without the counter.
const PLACE: Vector2 = Vector2(16, 80)
const SHOWN: Array[Array] = [["scripts", [PerfRecorder.Channel.OWN_SCRIPTS, PerfRecorder.Channel.OTHER_SCRIPTS, PerfRecorder.Channel.DEFERRED]],
		["ticks", [PerfRecorder.Channel.PHYSICS]], ["draw", [PerfRecorder.Channel.DRAW]], ["gpu", [PerfRecorder.Channel.GPU]]]

var _recorder: PerfRecorder
var _counter: Label = Label.new()
var _label: Label = Label.new()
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


func _exit_tree() -> void:
	HudStyle.corner_taken = 0.0


func _process(delta: float) -> void:
	var counter: bool = _recorder.recording and (UserSettings.fps_counter or CmdArgs.extra.has("fps"))
	var live: bool = _recorder.recording and (UserSettings.perf_overlay or CmdArgs.extra.has("perf-overlay"))
	visible = counter or live
	if counter != _counter.visible or live != _label.visible:
		_show(counter, live)
	if counter:
		_count()
	if live:
		_add_live(delta)
	HudStyle.corner_taken = 0.0
	if counter:
		var last: Label = _label if live else _counter
		HudStyle.corner_taken = last.position.y + last.get_minimum_size().y


## Starts afresh with what is on now.
func _show(counter: bool, live: bool) -> void:
	if counter and not _counter.visible:
		_window.clear()
		_recorded = _get_recorded()
		_span_ms = 0.0
		_span_frames = 0
		_written = -Vector2i.ONE
		_counter.text = "-- fps"
	_counter.visible = counter
	_label.visible = live
	_label.position = COUNTER_PLACE + Vector2(0, _counter.get_minimum_size().y) if counter else PLACE
	_label.text = ""
	_next = 0.0
	_sums.fill(0.0)
	_frames = 0


func _get_recorded() -> int:
	return _recorder.banks[0].frames + _recorder.banks[1].frames


func _count() -> void:
	var recorded: int = _get_recorded()
	if recorded == _recorded:
		return
	if recorded < _recorded: # Another match.
		_window.clear()
		_span_ms = 0.0
		_span_frames = 0
	_recorded = recorded
	if recorded > 0:
		count_frame(_recorder.values[PerfRecorder.Channel.FRAME])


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

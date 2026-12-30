class_name PerfOverlay
extends CanvasLayer
## A few live numbers at the left edge of a match. `UserSettings.perf_overlay`, `perf 1` in the console or `--perf-overlay`.

const INTERVAL_SEC: float = 0.25
const FONT_SIZE: int = 15
const PLACE: Vector2 = Vector2(16, 80)
const SHOWN: Array[Array] = [["scripts", [PerfRecorder.Channel.OWN_SCRIPTS, PerfRecorder.Channel.OTHER_SCRIPTS, PerfRecorder.Channel.DEFERRED]],
		["ticks", [PerfRecorder.Channel.PHYSICS]], ["draw", [PerfRecorder.Channel.DRAW]], ["gpu", [PerfRecorder.Channel.GPU]]]

var _recorder: PerfRecorder
var _label: Label = Label.new()
var _next: float = 0.0
var _sums: PackedFloat64Array = []
var _frames: int = 0


func _init(recorder: PerfRecorder) -> void:
	_recorder = recorder
	layer = 7 # Over the HUD, under the menus.


func _ready() -> void:
	_label.position = PLACE
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_override("font", HudStyle.FONT)
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.add_theme_color_override("font_color", HudStyle.TEXT)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_label.add_theme_constant_override("outline_size", 4)
	add_child(_label)
	_sums.resize(PerfRecorder.CHANNELS)


func _process(delta: float) -> void:
	visible = _recorder.recording and (UserSettings.perf_overlay or CmdArgs.extra.has("perf-overlay"))
	if not visible:
		return
	for channel: int in PerfRecorder.CHANNELS:
		_sums[channel] += _recorder.values[channel]
	_frames += 1
	_next -= delta
	if _next > 0.0:
		return
	_next = INTERVAL_SEC
	_label.text = get_text(_sums, _frames)
	_sums.fill(0.0)
	_frames = 0


static func get_text(sums: PackedFloat64Array, frames: int) -> String:
	var frame: float = sums[PerfRecorder.Channel.FRAME] / maxi(1, frames)
	var lines: PackedStringArray = ["%.0f fps   %.1f ms" % [1000.0 / maxf(0.001, frame), frame]]
	for row: Array in SHOWN:
		var ms: float = 0.0
		for channel: int in row[1]:
			ms += sums[channel] / maxi(1, frames)
		if ms > 0.0:
			lines.append("%s %.1f" % [row[0], ms])
	return "\n".join(lines)

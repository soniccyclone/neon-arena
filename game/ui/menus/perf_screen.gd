class_name PerfScreen
extends MenuScreen
## The performance report of the match now running, or of the last one: its main numbers, and the ways to pass it on.

## Null when there is nothing to report yet.
var report: PerfReport
## The whole report as text, also of an earlier start of the game.
var text: String = ""
var _path: String = ""
var _over_game: bool
## Measuring has begun with opening this.
var _begun: bool
var _said: Label


func _init(of: PerfReport, over_game: bool, begun: bool = false) -> void:
	_begun = begun
	report = of
	_over_game = over_game
	if report != null:
		text = report.text
		_path = report.file_path


func _add_background() -> void:
	if not _over_game:
		super()
		return
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(MenuStyle.BACKGROUND, 0.95)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)


func _build() -> void:
	add_heading("PERFORMANCE REPORT", 40)
	if not Perf.is_available():
		_line("ONLY FRAME TIMES HERE", Perf.why_not())
	if report == null:
		_open_last()
	if text.is_empty():
		if not _begun:
			_line("NOTHING MEASURED YET", "Switch MEASURE EVERY MATCH on, or open this during a match, and play.")
	else:
		_line("FRAME RATE", _find("frame rate"))
		_line("LIMITED BY", _find("limited by"))
		_line("BIGGEST COST", _find("biggest cost"))
		_line("MACHINE", "%s\n%s, clock %s" % [_find("label"), _find("processor"), _find("clock while playing").get_slice(" (", 0)])
		if not _path.is_empty():
			_line("SAVED AS", ProjectSettings.globalize_path(_path))
	if _begun:
		_line("MEASURING THIS MATCH FROM NOW ON", "Play for a minute, then open this again. What is above, if anything, is from before.")
	_said = MenuStyle.label("Nothing in it names you or your computer.", 18, HudStyle.DIM)
	body.add_child(_said)
	if not text.is_empty():
		var actions: HBoxContainer = MenuStyle.row(16)
		body.add_child(actions)
		first_focus = _add(actions, "COPY", _copy)
		if OS.has_feature("pc"):
			_add(actions, "OPEN FOLDER", _open_folder)
	var last: HBoxContainer = MenuStyle.row(16)
	body.add_child(last)
	last.add_child(make_overlay_button(420.0))
	last.add_child(_make_measure_button(400.0))
	add_button("BACK", &"back", last, 200.0, &"back")


func _add(line: HBoxContainer, title: String, on_press: Callable) -> Button:
	var node: Button = MenuStyle.button(title, on_press if on_press.is_valid() else func() -> void: pass, 240.0)
	line.add_child(node)
	return node


## Goes through what the screen shows during a match (`PerfOverlay`).
static func make_overlay_button(width: float) -> Button:
	var node: Button = MenuStyle.button(_get_overlay_text(), func() -> void: pass, width)
	node.pressed.connect(func() -> void:
		UserSettings.set_value(&"perf_overlay", (UserSettings.perf_overlay + 1) % (PerfOverlay.LEVELS + 1))
		UserSettings.save_settings()
		node.text = _get_overlay_text())
	return node


static func _make_measure_button(width: float) -> Button:
	var node: Button = MenuStyle.button(_get_measure_text(), func() -> void: pass, width)
	node.pressed.connect(func() -> void:
		UserSettings.set_value(&"measure_matches", not UserSettings.measure_matches)
		UserSettings.save_settings()
		node.text = _get_measure_text())
	return node


static func _get_measure_text() -> String:
	return "MEASURE EVERY MATCH: %s" % ("ON" if UserSettings.measure_matches else "OFF")


static func _get_overlay_text() -> String:
	return "TIMING ON SCREEN: %s" % PerfOverlay.LEVEL_NAMES[clampi(UserSettings.perf_overlay, 0, PerfOverlay.LEVELS)]


func _line(title: String, value: String) -> void:
	body.add_child(MenuStyle.label(title, 15, MenuStyle.AMBER))
	var label: Label = MenuStyle.label(value, 19)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 900
	body.add_child(label)


## The value of a row of the report.
func _find(label: String) -> String:
	for line: String in text.split("\n"):
		if line.begins_with("  %-24s " % label):
			return line.substr(27)
	return ""


func _open_last() -> void:
	var files: PackedStringArray = PerfReport.list()
	if not files.is_empty():
		_path = PerfReport.FOLDER.path_join(files[-1])
		text = FileAccess.get_file_as_string(_path)


func _copy() -> void:
	DisplayServer.clipboard_set(text)
	_said.text = "COPIED: paste it where you want to send it"


func _open_folder() -> void:
	OS.shell_open(ProjectSettings.globalize_path(PerfReport.FOLDER))

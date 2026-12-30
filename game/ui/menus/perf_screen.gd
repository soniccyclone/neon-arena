class_name PerfScreen
extends MenuScreen
## The performance report of the match now running, or of the last one: its main numbers, and the ways to pass it on.

## Null when there is nothing to report yet.
var report: PerfReport
## The whole report as text, also of an earlier start of the game.
var text: String = ""
var _path: String = ""
var _over_game: bool
var _said: Label


func _init(of: PerfReport, over_game: bool) -> void:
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
	if report == null:
		_open_last()
	if text.is_empty():
		_line("NOTHING MEASURED YET", "Play a match. Every match is measured, and its report is saved when it ends.")
	else:
		_line("FRAME RATE", _find("frame rate"))
		_line("LIMITED BY", _find("limited by"))
		_line("BIGGEST COST", _find("biggest cost"))
		_line("HARDWARE", "%s\n%s" % [_find("processor"), _find("graphics card")])
		if not _path.is_empty() and not OS.has_feature("web"):
			_line("SAVED AS", ProjectSettings.globalize_path(_path))
	_said = MenuStyle.label("Nothing in it names you or your computer.", 18, HudStyle.DIM)
	body.add_child(_said)
	if not text.is_empty():
		var actions: HBoxContainer = MenuStyle.row(16)
		body.add_child(actions)
		first_focus = _add(actions, "COPY", _copy)
		if OS.has_feature("web"):
			_add(actions, "DOWNLOAD", _download)
		elif OS.has_feature("pc"):
			_add(actions, "OPEN FOLDER", _open_folder)
	var last: HBoxContainer = MenuStyle.row(16)
	body.add_child(last)
	var overlay: Button = _add(last, "", Callable())
	overlay.toggle_mode = true
	overlay.button_pressed = UserSettings.perf_overlay
	overlay.text = _get_overlay_text()
	overlay.toggled.connect(func(on: bool) -> void:
		UserSettings.set_value(&"perf_overlay", on)
		UserSettings.save_settings()
		overlay.text = _get_overlay_text())
	add_button("BACK", &"back", last, 240.0, &"back")


func _add(line: HBoxContainer, title: String, on_press: Callable) -> Button:
	var node: Button = MenuStyle.button(title, on_press if on_press.is_valid() else func() -> void: pass, 240.0)
	line.add_child(node)
	return node


static func _get_overlay_text() -> String:
	return "LIVE NUMBERS: %s" % ("ON" if UserSettings.perf_overlay else "OFF")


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


func _download() -> void:
	JavaScriptBridge.download_buffer(text.to_utf8_buffer(), _path.get_file() if not _path.is_empty() else "neon-arena-performance.txt", "text/plain")
	_said.text = "Your browser saves it with your downloads"


func _open_folder() -> void:
	OS.shell_open(ProjectSettings.globalize_path(PerfReport.FOLDER))

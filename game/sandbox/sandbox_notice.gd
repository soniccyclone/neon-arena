class_name SandboxNotice
extends CanvasLayer
## Title and notes of a recipe at the top of the screen. They go after a while, and come and go with the scoreboard key (Tab), which has
## nothing else to do in the sandbox, or with the command `notes`.

const SHOW_SEC: float = 10.0
const ERROR_SEC: float = 25.0
const TOP: float = 66.0
const MAX_WIDTH: float = 860.0
const NOTE_SIZE: int = 17
const TITLE_SIZE: int = 22

var session: MatchSession
## Switched on by hand it stays until it is switched off.
var shown: bool = false: set = set_shown

## Everything left of this belongs to the developer menu.
var left_edge: float = 0.0: set = set_left_edge

var _lines: PackedStringArray = []
var _panel: PanelContainer = PanelContainer.new()
var _title: Label = MenuStyle.label("", TITLE_SIZE)
var _notes: Label = MenuStyle.label("", NOTE_SIZE)
var _keys: Label = MenuStyle.label("", 13, HudStyle.DIM)
var _left: float = 0.0


func _init(of: MatchSession) -> void:
	session = of


func _ready() -> void:
	layer = 7
	process_mode = Node.PROCESS_MODE_ALWAYS # A recipe may start frozen.
	_panel.theme = DevStyle.theme()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.offset_top = TOP
	_panel.add_theme_stylebox_override("panel", MenuStyle.box(HudStyle.PANEL_BRIGHT, Color(MenuStyle.CYAN, 0.5), 1))
	add_child(_panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	_panel.add_child(column)
	for label: Label in [_title, _notes, _keys]:
		column.add_child(label)
	for node: Control in [_panel, column, _title, _notes, _keys]:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	InputDevice.changed.connect(_update_keys)
	_update_keys()
	visible = false


func _update_keys() -> void:
	_keys.text = "%s  hide or show this      %s  developer menu      %s  console" % [
			InputDevice.get_prompt(&"scoreboard"), InputDevice.get_prompt(&"dev_menu"), InputDevice.get_prompt(&"dev_console")]
	_lay_out() # The notes name keys too.


func display(title: String, lines: PackedStringArray, is_error: bool = false) -> void:
	_title.text = title
	_title.add_theme_color_override("font_color", HudStyle.HEADSHOT if is_error else MenuStyle.CYAN)
	_lines = lines
	_notes.visible = not lines.is_empty()
	shown = true
	_left = ERROR_SEC if is_error else SHOW_SEC


## Nothing has been announced yet.
func is_empty() -> bool:
	return _title.text.is_empty()


func get_text() -> String:
	return "\n".join(PackedStringArray([_title.text]) + _get_filled()) if visible else ""


func _get_filled() -> PackedStringArray:
	return PackedStringArray(Array(_lines).map(InputDevice.fill_keys))


func get_rect() -> Rect2:
	return _panel.get_rect()


func set_shown(on: bool) -> void:
	shown = on and not is_empty()
	visible = shown
	_left = INF
	_lay_out()


func set_left_edge(x: float) -> void:
	left_edge = x
	_lay_out()


func _lay_out() -> void:
	if not is_node_ready():
		return
	var room: float = minf(MAX_WIDTH, _panel.get_viewport_rect().size.x - left_edge - 80.0)
	var wrapped: PackedStringArray = []
	for line: String in _get_filled():
		wrapped.append_array(_wrap(line, room))
	_notes.text = "\n".join(wrapped)
	_panel.reset_size()
	var middle: float = left_edge * 0.5
	_panel.offset_left = middle - _panel.size.x * 0.5
	_panel.offset_right = middle + _panel.size.x * 0.5


static func _wrap(line: String, width: float) -> PackedStringArray:
	var rows: PackedStringArray = [""]
	for word: String in line.split(" "):
		var longer: String = word if rows[-1].is_empty() else rows[-1] + " " + word
		if rows[-1].is_empty() or HudStyle.text_width(longer, NOTE_SIZE) <= width:
			rows[-1] = longer
		else:
			rows.append(word)
	return rows


func _process(delta: float) -> void:
	if not shown:
		return
	_left -= delta / maxf(Engine.time_scale, 0.001)
	if _left <= 0.0:
		shown = false


func _unhandled_input(event: InputEvent) -> void:
	if session is SandboxSession and event.is_action_pressed(&"scoreboard") \
			and (session.controller.input_enabled or MouseCapture.is_captured()):
		shown = not shown

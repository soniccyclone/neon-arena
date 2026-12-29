class_name ConsoleScreen
extends PanelContainer
## The drop-down console: what was run and what came of it, and a line to type in. It shows every line that goes through
## `DevConsole.execute`, also those of the developer menu and of recipes.

## Share of the screen height; ends above the crosshair.
const HEIGHT: float = 0.45
const MAX_PARAGRAPHS: int = 600
const MAX_HISTORY: int = 100
const MAX_CANDIDATES: int = 14
const PROMPT: String = "] "

var console: DevConsole
var output: RichTextLabel = RichTextLabel.new()
var input: LineEdit = LineEdit.new()
## Below the input: what the word being typed can become, and how the command is used.
var hint: Label
## Lines typed here, oldest first.
var history: PackedStringArray = []

var _history_at: int = 0
var _draft: String = ""
var _clearing: bool = false


func _init(of: DevConsole) -> void:
	console = of
	console.executed.connect(_on_executed)
	console.clear_requested.connect(func() -> void: _clearing = true)


func _ready() -> void:
	theme = DevStyle.theme()
	add_theme_stylebox_override("panel", DevStyle.panel())
	anchor_right = 1.0
	anchor_bottom = HEIGHT
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	output.size_flags_vertical = Control.SIZE_EXPAND_FILL
	output.scroll_following = true
	output.selection_enabled = true
	output.context_menu_enabled = true
	output.focus_mode = Control.FOCUS_CLICK
	column.add_child(output)
	input.placeholder_text = "a command, for example: help"
	input.context_menu_enabled = false
	input.keep_editing_on_text_submit = true
	input.caret_blink = true
	input.text_submitted.connect(submit)
	input.text_changed.connect(func(_text: String) -> void: _update_hint())
	input.gui_input.connect(_on_input_key)
	column.add_child(input)
	hint = MenuStyle.label("", 14, HudStyle.DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hint.clip_text = true
	column.add_child(hint)
	_write("Neon Arena developer console. Tab completes, Up and Down bring back earlier lines, Page Up and Down scroll.\n", HudStyle.DIM)
	_update_hint()


func set_open(open: bool) -> void:
	visible = open
	if open:
		_history_at = history.size()
		_focus_input()
		_update_hint()


## Everything shown, without colours.
func get_text() -> String:
	return output.get_parsed_text()


func submit(line: String) -> void:
	line = line.strip_edges()
	input.clear()
	if not line.is_empty():
		if history.is_empty() or history[-1] != line:
			history.append(line)
		if history.size() > MAX_HISTORY:
			history.remove_at(0)
		console.execute(line)
	_history_at = history.size()
	_scroll_to_end()
	_update_hint()


## The line before (-1) or after (1) the one shown. Below the last one is what was being typed.
func step_history(direction: int) -> void:
	if _history_at == history.size():
		_draft = input.text
	_history_at = clampi(_history_at + direction, 0, history.size())
	_set_line(history[_history_at] if _history_at < history.size() else _draft)


## Completes the last word, or lists what it could become.
func complete() -> void:
	var before: String = input.text.left(input.caret_column)
	var after: String = input.text.substr(input.caret_column)
	var done: String = console.complete_line(before)
	if done != before:
		_set_line(done + after)
		input.caret_column = done.length()
		return
	var found: PackedStringArray = console.complete(before)
	if found.size() > 1:
		_write(PROMPT + before + "\n", HudStyle.DIM)
		_write("    " + "   ".join(found) + "\n", HudStyle.TEXT)
		_scroll_to_end()


## Typing goes on in the input line after text was marked with the mouse.
func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if visible and key != null and key.pressed and output.has_focus() and key.unicode >= 32 and not key.is_command_or_control_pressed():
		_focus_input()


func _on_input_key(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.pressed and button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_scroll(-60.0 if button.button_index == MOUSE_BUTTON_WHEEL_UP else 60.0)
		input.accept_event()
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed:
		return
	match key.keycode:
		KEY_UP: step_history(-1)
		KEY_DOWN: step_history(1)
		KEY_TAB: complete()
		KEY_PAGEUP: _scroll(-output.size.y * 0.8)
		KEY_PAGEDOWN: _scroll(output.size.y * 0.8)
		_: return
	input.accept_event()


func _on_executed(line: String, result: DevConsole.Result) -> void:
	if _clearing:
		_clearing = false
		output.clear()
		return
	_write(PROMPT + line + "\n", DevStyle.ECHO)
	if not result.text.is_empty():
		_write(result.done, HudStyle.TEXT)
		_write(result.text.substr(result.done.length()) + "\n", HudStyle.TEXT if result.ok else DevStyle.ERROR)


func _write(text: String, color: Color) -> void:
	output.push_color(color)
	output.add_text(text)
	output.pop()
	while output.get_paragraph_count() > MAX_PARAGRAPHS:
		output.remove_paragraph(0)


func _scroll(by: float) -> void:
	output.get_v_scroll_bar().value += by


func _scroll_to_end() -> void:
	output.scroll_to_line(maxi(0, output.get_line_count() - 1))


func _focus_input() -> void:
	if is_inside_tree():
		input.grab_focus()
		input.edit()
		input.caret_column = input.text.length()


func _set_line(text: String) -> void:
	input.text = text
	input.caret_column = text.length()
	_update_hint()


func _update_hint() -> void:
	var line: String = input.text
	if line.strip_edges().is_empty():
		hint.text = "Copy text: mark it with the mouse, then Ctrl+C"
		return
	var parts: PackedStringArray = []
	var words: PackedStringArray = line.get_slice(";", line.get_slice_count(";") - 1).strip_edges(true, false).split(" ", false)
	if words.size() > 0 and console.commands.has(words[0].to_lower()):
		parts.append(console.commands[words[0].to_lower()].get_usage())
	var found: PackedStringArray = console.complete(line)
	if not found.is_empty():
		parts.append("  ".join(found.slice(0, MAX_CANDIDATES)) + ("  ... %d more" % (found.size() - MAX_CANDIDATES) if found.size() > MAX_CANDIDATES else ""))
	hint.text = "     ".join(parts)

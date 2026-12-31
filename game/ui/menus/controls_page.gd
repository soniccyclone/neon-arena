class_name ControlsPage
extends VBoxContainer
## What every key and button does, and where to change it: press a binding, then the new key or button. A key that is taken asks
## whether to swap, replace or cancel. The bindings themselves are in `Bindings` and `UserSettings`.

## Title, action on the keyboard, action on the pad. A plain text cannot be changed.
const ROWS: Array[Array] = [
	["LOOK", "MOUSE", "LOOK STICK"],
	["MOVE FORWARD", &"move_forward", "MOVE STICK"],
	["MOVE LEFT", &"move_left", "MOVE STICK"],
	["MOVE BACK", &"move_back", "MOVE STICK"],
	["MOVE RIGHT", &"move_right", "MOVE STICK"],
	["JUMP", &"jump", &"jump"],
	["SPRINT", &"sprint", &"pad_sprint"],
	["CROUCH ON/OFF, SLIDE", &"crouch_toggle", &"crouch_toggle"],
	["CROUCH (HOLD), SLIDE", &"crouch", &"crouch"],
	["DODGE ROLL", &"dodge", &"dodge"],
	["FIRE", &"fire", &"fire"],
	["IRON SIGHTS, SCOPE", &"aim", &"aim"],
	["THIRD-PERSON VIEW", &"toggle_third_person", &"toggle_third_person"],
	["RELOAD + TAKE", "-", &"pad_use_or_reload"],
	["RELOAD", &"reload", &"reload"],
	["TAKE A WEAPON", &"use", &"use"],
	["LAST WEAPON", &"last_weapon", &"last_weapon"],
	["NEXT WEAPON", &"weapon_next", &"pad_next_weapon"],
	["PREVIOUS WEAPON", &"weapon_prev", &"weapon_prev"],
	["PRIMARY WEAPON", &"slot_1", &"pad_slot_1"],
	["SECONDARY WEAPON", &"slot_2", &"pad_slot_2"],
	["MELEE WEAPON", &"slot_3", &"pad_slot_3"],
	["SCOREBOARD", &"scoreboard", &"scoreboard"],
	["DEVELOPER CONSOLE", &"dev_console", "-"],
	["DEVELOPER MENU", &"dev_menu", "-"],
	["PAUSE", "ESC", "START"],
]
## Rows of the left half; the others stand beside them.
const HALF: int = 13
const FONT_SIZE: int = 15
const ROW_HEIGHT: float = 28.0
const TITLE_WIDTH: float = 186.0
const CELL_WIDTH: float = 118.0
const HINT: String = "PRESS A BINDING TO CHANGE IT.  FIXED: ESC AND START, F11 FULL SCREEN, AND WHAT WORKS THE MENUS (ARROWS, ENTER, SPACE, D-PAD, A, B)"
const NOTHING: String = "-"

## The buttons with the bindings, per device: action -> button.
var cells: Array[Dictionary] = [{}, {}]
var message: Label = MenuStyle.label("", 14, HudStyle.DIM)
var reset_all: Button
## The answers to a question.
var swap: Button
var replace: Button
var cancel: Button

var _heads: Array[Label] = []
var _sticks: Array[Label] = []
var _lines: Array[HBoxContainer] = []
## Waiting for a key for this one, or asking about it.
var _device: int = 0
var _action: StringName = &""
var _capturing: bool = false
## Pressed as the new binding. It counts when it is let go, so that no action is left hanging with a key held that is no longer its own.
var _held: String = ""
var _on_swap: Callable
var _on_replace: Callable
## Defaults still to be put back: [device, action].
var _queue: Array[Array] = []
var _return_to: Control


func _ready() -> void:
	add_theme_constant_override("separation", 3)
	theme = _small_buttons()
	_lines.append(_row())
	for i: int in 2:
		_add_head(_lines[0], i)
	for i: int in HALF:
		var line: HBoxContainer = _row()
		_add_half(line, ROWS[i])
		_add_gap(line)
		_add_half(line, ROWS[i + HALF])
		_lines.append(line)
	add_child(message)
	var footer: HBoxContainer = _row()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	reset_all = _button(footer, "RESET EVERYTHING", _ask_reset_all, 190.0)
	swap = _button(footer, "SWAP", func() -> void: _answer(_on_swap), 150.0)
	replace = _button(footer, "REPLACE", func() -> void: _answer(_on_replace), 150.0)
	cancel = _button(footer, "CANCEL", stop, 150.0)
	InputDevice.changed.connect(_update)
	UserSettings.changed.connect(_update)
	visibility_changed.connect(_on_visibility_changed)
	_idle(HINT)


func _exit_tree() -> void:
	_set_capturing(false)


## Up from the first row leads to the open tab.
func link_top(tab: Control) -> void:
	for column: int in _lines[1].get_child_count():
		for line: HBoxContainer in [_lines[1], _lines[2]]:
			var button: Button = line.get_child(column) as Button
			if button != null:
				button.focus_neighbor_top = button.get_path_to(tab)
				break


## What the list says for the row with this title, on the device used last.
func get_shown(title: String) -> String:
	for row: Array in ROWS:
		if row[0] == title:
			var what: Variant = row[2 if InputDevice.using_pad else 1]
			return _get_text(int(InputDevice.using_pad), what) if what is StringName else _get_fixed(what)
	return ""


func is_asking() -> bool:
	return cancel.visible


# --- Changing a binding -------------------------------------------------------------------------

func start(device: int, action: StringName) -> void:
	stop()
	_device = device
	_action = action
	_return_to = cells[device][action]
	_set_capturing(true)
	_say(_get_request(), true)
	_update()


## Gives up on whatever is being asked or waited for.
func stop() -> void:
	_queue.clear()
	if _capturing or is_asking():
		_idle("NOTHING CHANGED")


func _input(event: InputEvent) -> void:
	if not _capturing:
		if is_asking() and event.is_action_pressed(&"ui_cancel"):
			stop()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion or event is InputEventAction:
		return
	var pressed: bool = event.is_pressed()
	var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
	if motion != null and PadLayout.TRIGGER_NAMES.has(motion.axis):
		pressed = motion.axis_value >= InputDevice.tuning.trigger_press
		if not pressed and motion.axis_value >= InputDevice.tuning.trigger_release:
			return
	else:
		get_viewport().set_input_as_handled() # Triggers go on to `InputDevice`, which keeps count of them.
		if motion != null:
			return
	var code: String = Bindings.get_code(event)
	if not pressed:
		if code == _held and not code.is_empty():
			_set_capturing(false)
			_request(_device, _action, code)
	elif not event.is_echo() and code != _held:
		_press(event, code)


func _press(event: InputEvent, code: String) -> void:
	var of_pad: bool = event is InputEventJoypadButton or event is InputEventJoypadMotion
	if event.is_action_pressed(&"pause") or (of_pad and _device == Bindings.KEYS and event.is_action_pressed(&"ui_cancel")) \
			or (event is InputEventMouseButton and _device == Bindings.PAD):
		stop()
	elif of_pad != (_device == Bindings.PAD):
		return
	elif code.is_empty():
		_say("THIS ONE CANNOT BE USED.  " + _get_request(), true)
	else:
		var reason: String = Bindings.why_not(_action, code)
		if not reason.is_empty():
			_say("%s.  %s" % [reason, _get_request()], true)
			return
		_held = code
		_get_cell().text = Bindings.get_label(code)


func _get_request() -> String:
	return "PRESS %s FOR %s.  ESC OR START CANCELS" % ["A KEY OR MOUSE BUTTON" if _device == Bindings.KEYS else "A BUTTON OR TRIGGER", get_title(_device, _action)]


## Binds it, or asks first if something else has it.
func _request(device: int, action: StringName, code: String) -> void:
	_device = device
	_action = action
	var other: StringName = Bindings.find_owner(device, code, action)
	if other.is_empty():
		_bind({action: code}, "")
		return
	var old: String = Bindings.get_bound(device, action)
	_on_swap = _bind.bind({action: code, other: old}, "")
	_on_replace = _bind.bind({action: code, other: ""}, other)
	_ask("%s IS %s.  REPLACE LEAVES THAT WITHOUT A %s" % [Bindings.get_label(code), get_title(device, other), "KEY" if device == Bindings.KEYS else "BUTTON"],
			"REPLACE", not old.is_empty() and Bindings.why_not(other, old).is_empty())


func _bind(changes: Dictionary, robbed: StringName) -> void:
	var key: StringName = &"key_bindings" if _device == Bindings.KEYS else &"pad_bindings"
	UserSettings.set_value(key, Bindings.with_changes(_device, UserSettings.get(key), changes))
	var parts: PackedStringArray = []
	for action: StringName in changes:
		var label: String = Bindings.get_label(changes[action])
		parts.append("%s: %s" % [get_title(_device, action), label if not label.is_empty() else InputDevice.NO_BINDING])
	_idle("     ".join(parts), not robbed.is_empty())
	_reset_next()


# --- Defaults -----------------------------------------------------------------------------------

func _reset_row(row: Array) -> void:
	stop()
	_return_to = get_viewport().gui_get_focus_owner()
	for device: int in 2:
		var action: Variant = row[device + 1]
		if action is StringName and Bindings.get_bound(device, action) != Bindings.get_default(device, action):
			_queue.append([device, action])
	if _queue.is_empty():
		_idle("%s IS AS IT COMES" % row[0])
	_reset_next()


func _reset_next() -> void:
	if not _queue.is_empty():
		var next: Array = _queue.pop_front()
		_request(next[0], next[1], Bindings.get_default(next[0], next[1]))


func _ask_reset_all() -> void:
	stop()
	_return_to = reset_all
	_on_replace = func() -> void:
		UserSettings.set_value(&"key_bindings", {})
		UserSettings.set_value(&"pad_bindings", {})
		_idle("EVERY KEY AND BUTTON IS AS IT COMES")
	_ask("PUT BACK EVERY KEY AND BUTTON, ON BOTH DEVICES?", "RESET", false)


# --- Showing ------------------------------------------------------------------------------------

func get_title(device: int, action: StringName) -> String:
	for row: Array in ROWS:
		if row[device + 1] is StringName and row[device + 1] == action:
			return row[0]
	return ""


func _ask(question: String, yes: String, can_swap: bool) -> void:
	_say(question, true)
	reset_all.visible = false
	swap.visible = can_swap
	replace.text = yes
	replace.visible = true
	cancel.visible = true
	_update()
	(swap if can_swap else cancel).grab_focus()


func _answer(with: Callable) -> void:
	with.call()


func _idle(text: String, warn: bool = false) -> void:
	var asked: bool = is_asking()
	_set_capturing(false)
	reset_all.visible = true
	for button: Button in [swap, replace, cancel]:
		button.visible = false
	_action = &""
	_say(text, warn)
	_update()
	if asked and _return_to != null and is_visible_in_tree():
		_return_to.grab_focus()


func _set_capturing(on: bool) -> void:
	if _capturing or on:
		Bindings.capturing = on
	_capturing = on
	_held = ""


func _say(text: String, important: bool = false) -> void:
	message.text = text
	message.add_theme_color_override("font_color", MenuStyle.AMBER if important else HudStyle.DIM)


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		stop()
		_say(HINT)


func _update() -> void:
	for device: int in 2:
		for i: int in range(device, _heads.size(), 2):
			_heads[i].add_theme_color_override("font_color", MenuStyle.AMBER if int(InputDevice.using_pad) == device else HudStyle.DIM)
		for action: StringName in cells[device]:
			var cell: Button = cells[device][action]
			var now: bool = action == _action and device == _device
			if not (now and not _held.is_empty()):
				cell.text = "..." if now else _get_text(device, action)
			var warn: bool = now or cell.text == InputDevice.NO_BINDING \
					or not Bindings.find_owner(device, Bindings.get_bound(device, action), action).is_empty()
			for state: String in ["font_color", "font_focus_color", "font_hover_color"]:
				cell.add_theme_color_override(state, MenuStyle.AMBER if warn else HudStyle.TEXT)
	for label: Label in _sticks:
		label.text = _get_fixed(label.get_meta(&"what"))


## "-" for what never had a binding, NONE for what lost it. A button that also does this stands in brackets.
func _get_text(device: int, action: StringName) -> String:
	var label: String = Bindings.get_label(Bindings.get_bound(device, action))
	if not label.is_empty():
		return label
	if device == Bindings.PAD and action in [&"use", &"reload"]:
		var shared: String = PadLayout.get_label(action)
		return "(%s)" % shared if not shared.is_empty() else InputDevice.NO_BINDING
	if action == &"pad_use_or_reload" or Bindings.get_default(device, action).is_empty():
		return NOTHING
	return InputDevice.NO_BINDING


static func _get_fixed(what: String) -> String:
	match what:
		"LOOK STICK": return "LEFT STICK" if UserSettings.pad_southpaw else "RIGHT STICK"
		"MOVE STICK": return "RIGHT STICK" if UserSettings.pad_southpaw else "LEFT STICK"
	return what


func _get_cell() -> Button:
	return cells[_device][_action]


# --- Building -----------------------------------------------------------------------------------

func _row() -> HBoxContainer:
	var line: HBoxContainer = MenuStyle.row(8)
	line.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(line)
	return line


func _label(line: HBoxContainer, text: String, width: float, size_of_font: int = FONT_SIZE) -> Label:
	var label: Label = MenuStyle.label(text, size_of_font, HudStyle.DIM)
	label.custom_minimum_size.x = width
	line.add_child(label)
	return label


func _button(line: HBoxContainer, text: String, on_press: Callable, width: float) -> Button:
	var button: Button = MenuStyle.button(text, on_press, width)
	button.custom_minimum_size.y = ROW_HEIGHT
	button.clip_text = true
	line.add_child(button)
	return button


func _add_head(line: HBoxContainer, half: int) -> void:
	if half > 0:
		_add_gap(line)
	_label(line, "", TITLE_WIDTH, 13)
	_heads.append(_label(line, "KEYBOARD, MOUSE", CELL_WIDTH, 13))
	_heads.append(_label(line, "CONTROLLER", CELL_WIDTH, 13))
	_label(line, "", 64.0, 13)


func _add_half(line: HBoxContainer, row: Array) -> void:
	_label(line, row[0], TITLE_WIDTH).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var changeable: bool = false
	for device: int in 2:
		var what: Variant = row[device + 1]
		if what is StringName:
			cells[device][what] = _button(line, "", start.bind(device, what), CELL_WIDTH)
			changeable = true
		else:
			var label: Label = _label(line, _get_fixed(what), CELL_WIDTH)
			label.set_meta(&"what", what)
			_sticks.append(label)
	if changeable:
		_button(line, "RESET", _reset_row.bind(row), 64.0)
	else:
		_label(line, "", 64.0)


func _add_gap(line: HBoxContainer) -> void:
	_label(line, "", 14.0)


## The buttons of the menus, low enough for all rows.
static func _small_buttons() -> Theme:
	var small: Theme = Theme.new()
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var style: StyleBoxFlat = MenuStyle.theme().get_stylebox(state, "Button").duplicate()
		style.set_content_margin_all(3.0)
		style.set_expand_margin_all(1.0 if state == "focus" else 0.0)
		small.set_stylebox(state, "Button", style)
	small.set_font_size("font_size", "Button", FONT_SIZE)
	return small

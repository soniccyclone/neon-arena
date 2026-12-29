class_name ControllerTestBase
extends SandboxTestBase
## A gamepad made of real input events. Every test ends with `_done()`, which lets go of everything.

const STICKS: Array[JoyAxis] = [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]

var _settings: Dictionary[StringName, Variant] = {}


func setup() -> void:
	await super()
	for key: StringName in UserSettings.KEYS:
		_settings[key] = UserSettings.get(key)
	InputDevice.using_pad = false


func _done() -> void:
	_let_go()
	for key: StringName in _settings:
		UserSettings.set_value(key, _settings[key])
	await _ticks(2)
	if app != null:
		await _close()
	InputDevice.using_pad = false


func _let_go() -> void:
	for axis: JoyAxis in STICKS + ([JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] as Array[JoyAxis]):
		_axis(axis, 0.0)


func _axis(axis: JoyAxis, value: float) -> void:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)


## x right, y up, as a thumb feels it.
func _left(x: float, y: float) -> void:
	_axis(JOY_AXIS_LEFT_X, x)
	_axis(JOY_AXIS_LEFT_Y, -y)


func _right(x: float, y: float) -> void:
	_axis(JOY_AXIS_RIGHT_X, x)
	_axis(JOY_AXIS_RIGHT_Y, -y)


func _button(index: JoyButton, down: bool) -> void:
	Input.parse_input_event(_button_event(index, down))


func _button_event(index: JoyButton, down: bool) -> InputEventJoypadButton:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = down
	return event


func _tap(index: JoyButton) -> void:
	_button(index, true)
	await _frames()
	_button(index, false)
	await _frames()


func _frames(count: int = 2) -> void:
	for i: int in count:
		await get_tree().process_frame
		await get_tree().physics_frame


func _key(code: Key, down: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func _mouse(counts: Vector2) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.relative = counts
	event.screen_relative = counts
	event.position = Vector2(5, 5)
	Input.parse_input_event(event)

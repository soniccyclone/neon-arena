extends Node
## Autoload `InputDevice`: knows whether the player last used the gamepad or keyboard and mouse. Prompts, the list of controls,
## the focus of the menus and vibration follow it; both devices work at any time. Also turns the triggers into presses.

## Another device was used than before, or a binding became another: prompts have to be read again.
signal changed()
## The pad in use was unplugged or its battery ran out.
signal pad_lost()
## A vibration was started.
signal rumbled(weak: float, strong: float, sec: float)

## A stick must be tilted this far to count as used, so that a drifting one never takes over.
const STICK_WAKE: float = 0.4
## The mouse must travel this many counts within MOUSE_WINDOW_MS, so that a nudge of the table does not count.
const MOUSE_WAKE: float = 12.0
const MOUSE_WINDOW_MS: int = 300
## In place of a key, for an action that has none.
const NO_BINDING: String = "NONE"

var tuning: PadTuning = preload("res://game/tuning/pad.tres")
var using_pad: bool = false: set = set_using_pad
## The pad used last. Its sticks steer.
var pad_id: int = 0

## Triggers that are pulled, and the action each one pressed ("" for none).
var _pulled: Dictionary[JoyAxis, StringName] = {}
var _mouse_travel: float = 0.0
var _mouse_since: int = 0
var _mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
var _rumble_until: int = 0
var _rumble_power: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	PadLayout.install()
	Bindings.read_defaults()
	_apply_bindings()
	UserSettings.changed.connect(_apply_bindings)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)


func _apply_bindings() -> void:
	if Bindings.apply(UserSettings.key_bindings, UserSettings.pad_bindings):
		changed.emit()


func set_using_pad(on: bool) -> void:
	if using_pad == on:
		return
	using_pad = on
	_mouse_travel = 0.0
	changed.emit()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		if event.is_pressed():
			_use_pad(event.device)
	elif event is InputEventJoypadMotion:
		var motion: InputEventJoypadMotion = event
		if motion.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
			_pull(motion)
		elif absf(motion.axis_value) > STICK_WAKE:
			_use_pad(motion.device)
	elif event is InputEventKey or event is InputEventMouseButton:
		if event.is_pressed():
			using_pad = false
	elif event is InputEventMouseMotion and using_pad:
		_count_mouse((event as InputEventMouseMotion).screen_relative.length())


## The stick as the pad reports it: x right, y down, -1 to 1 each.
func get_stick(x: JoyAxis, y: JoyAxis) -> Vector2:
	return Vector2(Input.get_joy_axis(pad_id, x), Input.get_joy_axis(pad_id, y))


## What to press for an action, on the device used last: "E" or "X".
func get_prompt(action: StringName) -> String:
	var label: String = PadLayout.get_label(action) if using_pad else ""
	if label.is_empty():
		label = get_key_name(action)
	return label if not label.is_empty() else NO_BINDING


## The label of the key or mouse button of an action, "" for none.
static func get_key_name(action: StringName) -> String:
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventKey or event is InputEventMouseButton:
			return Bindings.get_label(Bindings.get_code(event))
	return ""


## Texts that tell what to press: "{dodge}" becomes the player's own key or button for it, "{pad:dodge}" always the button.
func fill_keys(text: String) -> String:
	for part: String in text.split("{").slice(1):
		var word: String = part.get_slice("}", 0)
		var action: String = word.trim_prefix("pad:")
		if not part.contains("}") or not InputMap.has_action(action):
			continue
		var label: String = PadLayout.get_label(action) if word != action else get_prompt(action)
		text = text.replace("{%s}" % word, label if not label.is_empty() else NO_BINDING)
	return text


## Vibrates the pad if it is the device in use and the player wants that. 0 to 1 for the light and the heavy motor.
## A weaker request does not cut a stronger one short.
func rumble(weak: float, strong: float, sec: float) -> void:
	if not using_pad or not UserSettings.pad_vibration:
		return
	var now: int = Time.get_ticks_msec()
	var power: float = maxf(weak, strong)
	if now < _rumble_until and power < _rumble_power:
		return
	_rumble_until = now + int(sec * 1000.0)
	_rumble_power = power
	Input.start_joy_vibration(pad_id, weak, strong, sec)
	rumbled.emit(weak, strong, sec)


func _use_pad(id: int) -> void:
	pad_id = id
	using_pad = true


## A trigger sends a stream of positions. Only crossing the threshold is a press, which goes on as an event of the action, within the
## same tick, so that everything else handles it like a mouse button.
func _pull(motion: InputEventJoypadMotion) -> void:
	var was: bool = _pulled.has(motion.axis)
	if not was and motion.axis_value >= tuning.trigger_press:
		_use_pad(motion.device)
		_pulled[motion.axis] = Bindings.triggers.get(motion.axis, &"")
		_send(_pulled[motion.axis], true)
	elif was and motion.axis_value < tuning.trigger_release:
		var action: StringName = _pulled[motion.axis] # It may have been rebound meanwhile.
		_pulled.erase(motion.axis)
		_send(action, false)


func _send(action: StringName, pressed: bool) -> void:
	if action.is_empty():
		return
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = pressed
	event.device = pad_id
	Input.parse_input_event(event)


func _count_mouse(counts: float) -> void:
	var now: int = Time.get_ticks_msec()
	# Taking or freeing the mouse moves it to the middle of the window; nobody did that.
	if Input.mouse_mode != _mouse_mode:
		_mouse_mode = Input.mouse_mode
		_mouse_since = now
		_mouse_travel = -INF
	if now - _mouse_since > MOUSE_WINDOW_MS:
		_mouse_since = now
		_mouse_travel = 0.0
	_mouse_travel += counts
	if _mouse_travel >= MOUSE_WAKE:
		using_pad = false


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected or device != pad_id:
		return
	for action: StringName in _pulled.values():
		_send(action, false)
	_pulled.clear()
	if using_pad:
		pad_lost.emit()
